{ tNetKit – một lần quét trọn gói, dùng chung cho dòng lệnh, lịch quét trong app, chế độ agent, máy chủ MCP và bảng
  điều khiển web: kiểm tra dải & phạm vi được phép → nhật ký kiểm toán → quét → so với lần trước cùng dải → ghi kho
  thiết bị + lịch sử → dựng cảnh báo (tnk_watch). Gửi cảnh báo do bên gọi quyết định. Không phụ thuộc LCL. }
unit tnk_jobs;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_types, tnk_scan, tnk_model, tnk_watch;

type
  TScanJob = record
    Target, PortSpec: string;
    AllowPublic: Boolean;      // bỏ qua kiểm tra phạm vi (người dùng đã xác nhận được phép)
    MaxHosts: Integer;         // 0 = theo MAX_SCAN_HOSTS
    Source: string;            // ghi vào nhật ký kiểm toán: cli / schedule / mcp / web / agent
    Save: Boolean;             // ghi kho + lịch sử
    Threads, TimeoutMs: Integer;
    Banners: Boolean;
  end;

  TScanResult = record
    Code: Integer;             // 0 xong · 1 đã dừng · 2 dải / cổng sai · 3 ngoài phạm vi được phép
    Err: string;
    Devs: TDeviceArray;
    Routes: TScanRoutes;      // đường đi đã dò (Settings.TraceRoutes)
    Diff: TDiffArray;
    HasPrev: Boolean;
    NewCount: Integer;
    Alerts: TAlertArray;
    When: TDateTime;
  end;

function DefaultScanJob(const Target: string): TScanJob;
{ chạy đồng bộ (gọi từ luồng nền / dòng lệnh); Progress nhận dòng tiến độ (có thể nil). Bên gọi FreeDevices(R.Devs). }
function RunScanJob(const J: TScanJob; Progress: TEmitProc; Stop: PBoolean): TScanResult;
{ lần quét gần nhất của dải (Target = '' → lần gần nhất bất kỳ); nil nếu chưa có }
function LoadLastScan(const Target: string; out RealTarget: string; out When: TDateTime): TDeviceArray;

{ luồng quét theo lịch (giao diện): chạy RunScanJob rồi gửi cảnh báo }
type
  TJobThread = class(TThread)
  private
    FJob: TScanJob;
    FStop: Boolean;
    FSendErr: string;
  protected
    procedure Execute; override;
  public
    Res: TScanResult;
    Done: Boolean;
    constructor Create(const J: TScanJob);
    procedure Cancel;
    property SendErr: string read FSendErr;
  end;

implementation

uses
  Math, tnk_net, tnk_i18n, tnk_brand;

function DefaultScanJob(const Target: string): TScanJob;
begin
  Result := Default(TScanJob);
  Result.Target := Target;
  Result.PortSpec := Store.Settings.PortSpec;
  Result.Save := True;
  Result.Threads := Store.Settings.Threads;
  Result.TimeoutMs := Store.Settings.TimeoutMs;
  Result.Banners := Store.Settings.Banners;
  Result.Source := 'cli';
end;

function LoadLastScan(const Target: string; out RealTarget: string; out When: TDateTime): TDeviceArray;
var
  hist: THistArray;
  i: Integer;
begin
  Result := nil;
  RealTarget := '';
  When := 0;
  hist := ListHistory;
  for i := 0 to High(hist) do
    if (Target = '') or (hist[i].Target = Target) then
      Exit(LoadScan(hist[i].FileName, RealTarget, When));
end;

function RunScanJob(const J: TScanJob; Progress: TEmitProc; Stop: PBoolean): TScanResult;
var
  opt: TScanOptions;
  sc: TScanner;
  n, lastPct: Integer;
  err, blocked, t: string;
  old: TDeviceArray;
  w: TDateTime;
  before: TStringList;
begin
  Result := Default(TScanResult);
  Result.When := Now;
  opt := DefaultScanOptions;
  opt.Targets := Trim(J.Target);
  opt.Threads := IfThen(J.Threads > 0, J.Threads, opt.Threads);
  opt.TimeoutMs := IfThen(J.TimeoutMs > 0, J.TimeoutMs, opt.TimeoutMs);
  opt.PortSpec := J.PortSpec;
  if SameText(opt.PortSpec, 'none') then
    opt.PortSpec := '';
  opt.Resolve := Store.Settings.Resolve;
  opt.NetBios := Store.Settings.NetBios;
  opt.Shares := Store.Settings.NetBios;
  opt.Mdns := Store.Settings.DeepIdentify;
  opt.Routes := Store.Settings.TraceRoutes;
  opt.Banners := J.Banners;
  if not TScanner.Validate(opt, n, err) then
  begin
    Result.Code := 2;
    if err = 'too-many' then
      Result.Err := Format(_('Dải quá lớn – tối đa %d địa chỉ mỗi lần quét.'), [MAX_SCAN_HOSTS])
    else
      Result.Err := _('Không hiểu dải / cổng: ') + err;
    Exit;
  end;
  if (J.MaxHosts > 0) and (n > J.MaxHosts) then
  begin
    Result.Code := 2;
    Result.Err := Format(_('Dải quá lớn – tối đa %d địa chỉ mỗi lần quét.'), [J.MaxHosts]);
    Exit;
  end;
  if not J.AllowPublic and not CheckScope(opt.Targets, Store.Settings, blocked) then
  begin
    Result.Code := 3;
    Result.Err := Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + ' ' + _(ScopeNote);
    Exit;
  end;
  AuditLog('scan', opt.Targets + ' ports=' + opt.PortSpec + ' (' + J.Source + ')');
  if Assigned(Progress) then
    Progress(Format(_('Đang quét %d địa chỉ (%s)…'), [n, opt.Targets]));
  sc := TScanner.Create(opt);
  try
    lastPct := -1;
    while not sc.Finished do
    begin
      Sleep(200);
      if (Stop <> nil) and Stop^ then
        sc.Cancel;
      if Assigned(Progress) and (sc.Total > 0) and (sc.DoneCount * 10 div sc.Total <> lastPct) then
      begin
        lastPct := sc.DoneCount * 10 div sc.Total;
        Progress(Format('  %d / %d · %s: %d', [sc.DoneCount, sc.Total, _('đang bật'), sc.AliveCount]));
      end;
    end;
    if sc.Error <> '' then
    begin
      Result.Code := 2;
      Result.Err := sc.Error;
      Exit;
    end;
    Result.Devs := sc.Snapshot;
    Result.Routes := sc.Routes;
    if sc.Cancelled then
    begin
      Result.Code := 1;
      Exit;
    end;
  finally
    sc.Free;
  end;
  Result.When := Now;
  old := LoadLastScan(opt.Targets, t, w);
  Result.HasPrev := old <> nil;
  if Result.HasPrev then
    Result.Diff := DiffScans(old, Result.Devs);
  FreeDevices(old);
  before := KnownKeysSnapshot;
  try
    if J.Save then
    begin
      Result.NewCount := Store.MergeScan(Result.Devs, Result.When);
      Store.SaveInventory;
      if Store.Settings.SaveHistory then
        SaveScan(opt.Targets, Result.When, Result.Devs, Result.Routes);
    end;
    Result.Alerts := BuildScanAlerts(Result.Devs, Result.Diff, before, Store.Settings);
    Store.Save;   // MAC router đã thấy (GatewayMacs)
  finally
    before.Free;
  end;
end;

{ ---------- TJobThread ---------- }

constructor TJobThread.Create(const J: TScanJob);
begin
  FJob := J;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TJobThread.Cancel;
begin
  FStop := True;
end;

procedure TJobThread.Execute;
begin
  try
    Res := RunScanJob(FJob, nil, @FStop);
    if (Res.Code = 0) and (Length(Res.Alerts) > 0) then
      SendAlerts(Res.Alerts, FJob.Target, Store.Settings, FSendErr);
  except
    on E: Exception do
    begin
      Res.Code := 2;
      Res.Err := E.Message;
    end;
  end;
  Done := True;
end;

end.
