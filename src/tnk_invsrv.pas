{ tNetKit – máy nhận kiểm kê máy trạm (collector): nghe HTTP trên InvPort (mặc định 8770), nhận gói agent gửi lên.
  - Chỉ hai đường dẫn: GET /api/inv/ping (agent thử kết nối) · POST /api/inv/report (vỏ mã hoá – tnk_inv.SealReport).
  - Chặn: nguồn ngoài InvAllow (mặc định IP nội bộ) → 403 · quá 20 lần / phút / IP → 429 · thân > 8 MB → 413 ·
    sai mã đăng ký / sai MAC → 401 · lệch giờ > 15 phút hoặc gói cũ hơn gói đã nhận (phát lại) → 409.
  - Lưu endpoints/<id>.json (báo cáo mới nhất + _recv, _from); thay đổi giữa hai lần → endpoints/changes.jsonl;
    tình trạng (ổ đầy, bản vá cũ, diệt virus tắt, tường lửa tắt, mất liên lạc…) + thay đổi đáng chú ý → cảnh báo (akEndpoint).
  - Chi nhánh: InvUpstream đặt → mỗi báo cáo nhận được xếp vào endpoints/outbox/ và chuyển tiếp lên máy nhận trung tâm
    (đóng gói lại bằng InvUpstreamToken, site = chi nhánh của máy trạm hoặc InvSiteName); mất mạng thì giữ lại gửi sau.
  Luồng nền không gọi vào giao diện: giao diện hỏi Version / Snapshot. Không phụ thuộc LCL. }
unit tnk_invsrv;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, tnk_net, tnk_sock, tnk_model, tnk_watch, tnk_inv, tnk_logrecv;

type
  TInvStats = record
    Reports, Rejected, Relayed: Integer;
    Started: TDateTime;
  end;

  TInvSendThread = class(TThread)
  private
    FAlerts: TAlertArray;
  protected
    procedure Execute; override;
  public
    constructor Create(const A: TAlertArray);
  end;

  TInvServer = class(TThread)
  private
    FCs: TCriticalSection;
    FStoreCs: TCriticalSection;    // chống phát lại + ghi endpoints/<id>.json, changes.jsonl, outbox (thứ tự khoá: FStoreCs → FCs)
    FActive: Integer;              // số luồng kết nối đang chạy (FCs)
    FRelay: TThread;               // luồng chuyển tiếp lên máy nhận trung tâm
    FDemo: Boolean;
    FList: TEndpointArray;
    FDemoReports: TJSONArray;
    FVersion: Integer;
    FListen, FError, FRelayErr: string;
    FStats: TInvStats;
    FLsn: TSock;
    FPort: Integer;
    FAllow: TAllowList;
    FToken, FKid, FUpUrl, FUpToken, FSiteName: string;
    FSet: TSettings;               // bản sao ngưỡng (đĩa, bản vá, mất liên lạc)
    FAlertOn, FAlertSw: Boolean;
    FLimitNoted: Boolean;          // đã ghi một lần "đủ máy trạm bản miễn phí"
    FRate: TStringList;
    FRateMin: QWord;
    FLastTs: TStringList;          // id=ts gói gần nhất (chống phát lại)
    FOffAlerted: TStringList;
    FSender: TInvSendThread;
    FPendAlerts: TAlertArray;
    FLog: TStringList;             // dòng sự kiện mới cho CLI (--collector)
    procedure LoadAll;
    function IndexOf(const Id: string): Integer;
    procedure Handle(Sk: TSock; Ip: TIPv4);
    function HandleReport(const Body: string; Ip: TIPv4; out Msg: string): Integer;
    procedure StoreReport(R: TJSONObject; Ip: TIPv4);
    procedure CheckOffline;
    procedure PumpRelay;
    procedure PumpAlerts;
    procedure QueueAlert(Kind: TAlertKind; Level: Integer; const Key, Ip, Title, Detail: string);
    procedure Note(const Msg: string);
    procedure ConnDone;
  protected
    procedure Execute; override;
  public
    constructor Create(S: TSettings; ADemo: Boolean);
    destructor Destroy; override;
    function Version: Integer;
    { bản sao danh sách (người gọi FreeEndpoints) }
    function Snapshot: TEndpointArray;
    function Stats: TInvStats;
    function ListenText: string;
    function ErrorText: string;
    function RelayError: string;
    { báo cáo đầy đủ của một máy (người gọi giải phóng; nil nếu không có) }
    function Report(const Id: string): TJSONObject;
    procedure DeleteEndpoint(const Id: string);
    { lấy các dòng sự kiện mới (CLI in ra) }
    function TakeLog: string;
  end;

function EndpointDir: string;
{ đọc danh sách đã lưu không cần chạy máy nhận (CLI / web / MCP) }
function LoadEndpoints(S: TSettings): TEndpointArray;
function LoadEndpointReport(const Id: string): TJSONObject;
{ xoá báo cáo đã lưu của một máy (khi máy nhận không chạy) }
procedure DeleteEndpointFile(const Id: string);
{ thay đổi gần đây (mới nhất trước); Id = '' → mọi máy }
function ReadChanges(const Id: string; Max: Integer): TStringList;
function EndpointsJson(const A: TEndpointArray): TJSONArray;
function EndpointsCsv(const A: TEndpointArray): string;
function FindEndpoint(const A: TEndpointArray; const Key: string): Integer;

implementation

uses
  StrUtils, Math, DateUtils, tnk_sys, tnk_i18n, tnk_brand, tnk_pro;

const
  RATE_PER_MIN = 20;
  MAX_CHANGES_MB = 5;
  MAX_CONN = 32;            // số kết nối xử lý đồng thời; quá thì trả 503 ngay
  FIRST_BYTE_MS = 5000;     // chờ byte đầu tiên
  READ_MS = 20000;          // chờ cả yêu cầu

type
  { mỗi kết nối một luồng ngắn – không chặn vòng accept }
  TInvConnThread = class(TThread)
  private
    FOwner: TInvServer;
    FSk: TSock;
    FIp: TIPv4;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TInvServer; Sk: TSock; Ip: TIPv4);
  end;

  { chuyển tiếp outbox lên máy nhận trung tâm (tối đa 10 báo cáo × 20 giây) – ngoài vòng accept }
  TInvRelayThread = class(TThread)
  private
    FOwner: TInvServer;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TInvServer);
  end;

function EndpointDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'endpoints';   {noi18n}
end;

function SafeId(const Id: string): Boolean;
var
  i: Integer;
begin
  Result := (Id <> '') and (Length(Id) <= 64);
  for i := 1 to Length(Id) do
    if not (Id[i] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Exit(False);
end;

function ReportFile(const Id: string): string;
begin
  Result := IncludeTrailingPathDelimiter(EndpointDir) + Id + '.json';   {noi18n}
end;

function LoadEndpointReport(const Id: string): TJSONObject;
var
  d: TJSONData;
begin
  Result := nil;
  if not SafeId(Id) or not FileExists(ReportFile(Id)) then
    Exit;
  try
    d := GetJSON(ReadText(ReportFile(Id)));
    if d is TJSONObject then
      Result := TJSONObject(d)
    else
      d.Free;
  except
    Result := nil;
  end;
end;

procedure DeleteEndpointFile(const Id: string);
begin
  if SafeId(Id) then
    DeleteFile(ReportFile(Id));
end;

function LoadEndpoints(S: TSettings): TEndpointArray;
var
  sr: TSearchRec;
  r: TJSONObject;
  n: Integer;
begin
  Result := nil;
  n := 0;
  if FindFirst(IncludeTrailingPathDelimiter(EndpointDir) + '*.json', faAnyFile, sr) = 0 then   {noi18n}
  begin
    repeat
      r := LoadEndpointReport(ChangeFileExt(sr.Name, ''));
      if r <> nil then
      try
        SetLength(Result, n + 1);
        Result[n] := EndpointOf(r);
        ComputeIssues(Result[n], r, S);
        Inc(n);
      finally
        r.Free;
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
end;

function ChangesFile: string;
begin
  Result := IncludeTrailingPathDelimiter(EndpointDir) + 'changes.jsonl';   {noi18n}
end;

function ReadChanges(const Id: string; Max: Integer): TStringList;
var
  sl: TStringList;
  i: Integer;
begin
  Result := TStringList.Create;
  if not FileExists(ChangesFile) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(ChangesFile);
    except
    end;
    for i := sl.Count - 1 downto 0 do
    begin
      if (Id = '') or (Pos('"id":"' + Id + '"', sl[i]) > 0) or (Pos('"id" : "' + Id + '"', sl[i]) > 0) then   {noi18n}
        Result.Add(sl[i]);
      if Result.Count >= Max then
        Break;
    end;
  finally
    sl.Free;
  end;
end;

function EndpointsJson(const A: TEndpointArray): TJSONArray;
var
  i, j, lv: Integer;
  o: TJSONObject;
  iss: TJSONArray;
  code: string;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(A) do
  begin
    o := TJSONObject.Create;
    o.Add('id', A[i].Id);   {noi18n}
    o.Add('name', A[i].Name);   {noi18n}
    o.Add('site', A[i].Site);   {noi18n}
    o.Add('domain', A[i].Domain);   {noi18n}
    o.Add('user', A[i].User);   {noi18n}
    o.Add('os', A[i].Os);   {noi18n}
    o.Add('build', A[i].OsBuild);   {noi18n}
    o.Add('ip', A[i].Ip);   {noi18n}
    o.Add('mac', A[i].Mac);   {noi18n}
    o.Add('model', Trim(A[i].Maker + ' ' + A[i].Model));   {noi18n}
    o.Add('serial', A[i].Serial);   {noi18n}
    o.Add('ramMB', Round(A[i].RamGB * 1024));   {noi18n}
    o.Add('diskMinFreePct', A[i].DiskMinPct);   {noi18n}
    if A[i].LastPatch > 0 then
      o.Add('lastPatch', FormatDateTime('yyyy"-"mm"-"dd', A[i].LastPatch))   {noi18n}
    else
      o.Add('lastPatch', '');   {noi18n}
    o.Add('antivirus', A[i].Av);   {noi18n}
    o.Add('software', A[i].SwCount);   {noi18n}
    o.Add('lastReport', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', A[i].Recv));   {noi18n}
    o.Add('offline', A[i].Offline);   {noi18n}
    o.Add('level', A[i].Level);   {noi18n}
    iss := TJSONArray.Create;
    for j := 0 to A[i].Issues.Count - 1 do
      iss.Add(IssueText(A[i].Issues[j], lv, code));
    o.Add('issues', iss);   {noi18n}
    Result.Add(o);
  end;
end;

function Csv(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

function EndpointsCsv(const A: TEndpointArray): string;
var
  sl: TStringList;
  i, j, lv: Integer;
  iss, code: string;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Tên máy') + ',' + _('Chi nhánh') + ',' + _('Miền') + ',' + _('Người dùng') + ',' + _('Hệ điều hành') + ',' +
      _('Bản dựng') + ',IP,MAC,' + _('Hãng / model') + ',' + _('Số sê-ri') + ',RAM (GB),' + _('Ổ trống thấp nhất (%)') + ',' +   {noi18n}
      _('Cập nhật gần nhất') + ',' + _('Diệt virus') + ',' + _('Số phần mềm') + ',' + _('Báo cáo lần cuối') + ',' +
      _('Tình trạng'));
    for i := 0 to High(A) do
    begin
      iss := '';
      for j := 0 to A[i].Issues.Count - 1 do
        iss := iss + IfThen(iss <> '', '; ', '') + IssueText(A[i].Issues[j], lv, code);
      sl.Add(Csv(A[i].Name) + ',' + Csv(A[i].Site) + ',' + Csv(A[i].Domain) + ',' + Csv(A[i].User) + ',' +
        Csv(A[i].Os) + ',' + Csv(A[i].OsBuild) + ',' + Csv(A[i].Ip) + ',' + Csv(A[i].Mac) + ',' +
        Csv(Trim(A[i].Maker + ' ' + A[i].Model)) + ',' + Csv(A[i].Serial) + ',' + FormatFloat('0.#', A[i].RamGB) + ',' +
        IntToStr(A[i].DiskMinPct) + ',' + IfThen(A[i].LastPatch > 0, FormatDateTime('yyyy"-"mm"-"dd', A[i].LastPatch), '') +   {noi18n}
        ',' + Csv(A[i].Av) + ',' + IntToStr(A[i].SwCount) + ',' + FormatDateTime('yyyy"-"mm"-"dd hh":"nn', A[i].Recv) + ',' +   {noi18n}
        Csv(iss));
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function FindEndpoint(const A: TEndpointArray; const Key: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(A) do
    if SameText(A[i].Id, Key) or SameText(A[i].Name, Key) or (A[i].Ip = Key) then
      Exit(i);
  Result := -1;
end;

function CopyEndpoint(const E: TEndpoint): TEndpoint;
begin
  Result := E;
  Result.Issues := TStringList.Create;
  Result.Issues.Assign(E.Issues);
end;

{ ---------- gửi cảnh báo ---------- }

constructor TInvSendThread.Create(const A: TAlertArray);
begin
  FAlerts := Copy(A);
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TInvSendThread.Execute;
var
  err: string;
begin
  try
    SendAlerts(FAlerts, _('Máy trạm'), Store.Settings, err);
  except
  end;
end;

{ ---------- luồng kết nối / chuyển tiếp ---------- }

constructor TInvConnThread.Create(AOwner: TInvServer; Sk: TSock; Ip: TIPv4);
begin
  FOwner := AOwner;
  FSk := Sk;
  FIp := Ip;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TInvConnThread.Execute;
begin
  try
    try
      FOwner.Handle(FSk, FIp);
    finally
      SockClose(FSk);
    end;
  except
    on E: Exception do
    begin
      FOwner.FCs.Enter;
      FOwner.FError := E.Message;
      FOwner.FCs.Leave;
    end;
  end;
  FOwner.ConnDone;   // việc cuối cùng: sau đó máy nhận có thể giải phóng
end;

constructor TInvRelayThread.Create(AOwner: TInvServer);
begin
  FOwner := AOwner;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TInvRelayThread.Execute;
begin
  try
    FOwner.PumpRelay;
  except
    on E: Exception do
    begin
      FOwner.FCs.Enter;
      FOwner.FRelayErr := E.Message;
      FOwner.FCs.Leave;
    end;
  end;
end;

{ ---------- máy nhận ---------- }

constructor TInvServer.Create(S: TSettings; ADemo: Boolean);
var
  err: string;
  bind: TIPv4;
begin
  FCs := TCriticalSection.Create;
  FStoreCs := TCriticalSection.Create;
  FDemo := ADemo;
  FLsn := BAD_SOCK;
  FPort := S.InvPort;
  FAllow := TAllowList.Create(S.InvAllow);
  FToken := Trim(Unprotect(S.InvToken));
  FKid := TokenKid(FToken);
  FUpUrl := Trim(S.InvUpstream);
  FUpToken := Trim(Unprotect(S.InvUpstreamToken));
  FSiteName := Trim(S.InvSiteName);
  FSet := TSettings.Create;
  FSet.InvDiskPct := S.InvDiskPct;
  FSet.InvPatchDays := S.InvPatchDays;
  FSet.InvOfflineHours := S.InvOfflineHours;
  FAlertOn := S.InvAlertOn;
  FAlertSw := S.InvAlertSoftware;
  FRate := TStringList.Create;
  FLastTs := TStringList.Create;
  FOffAlerted := TStringList.Create;
  FOffAlerted.Sorted := True;
  FLog := TStringList.Create;
  FStats.Started := Now;
  if FDemo then
  begin
    FListen := 'TCP 8770';   {noi18n}
    FDemoReports := DemoReports;
  end
  else
  begin
    if FToken = '' then
      FError := _('Chưa có mã đăng ký – mở Cài đặt máy nhận để tạo')
    else
    begin
      if not StrToIp(Trim(S.InvBind), bind) then
        bind := 0;
      SockInit;
      FLsn := TcpListen(bind, FPort, err);
      if FLsn = BAD_SOCK then
        FError := Format('TCP %d: %s', [FPort, err])   {noi18n}
      else
        FListen := Format('TCP %d', [FPort]);   {noi18n}
    end;
  end;
  LoadAll;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TInvServer.Destroy;
begin
  Terminate;
  if not Finished then
    WaitFor;   // Execute chờ các luồng kết nối + chuyển tiếp kết thúc (bên gọi có thể đã WaitFor)
  if FRelay <> nil then
  begin
    // Execute đã WaitFor luồng chuyển tiếp; TThread.Destroy tự join nếu chưa – không WaitFor lần hai (pthread_join hai lần)
    FRelay.Free;
  end;
  if FSender <> nil then
  begin
    FSender.WaitFor;
    FSender.Free;
  end;
  if FLsn <> BAD_SOCK then
    SockClose(FLsn);
  FreeEndpoints(FList);
  FDemoReports.Free;
  FAllow.Free;
  FSet.Free;
  FRate.Free;
  FLastTs.Free;
  FOffAlerted.Free;
  FLog.Free;
  FStoreCs.Free;
  FCs.Free;
  inherited Destroy;
end;

procedure TInvServer.Note(const Msg: string);
begin
  FCs.Enter;
  try
    FLog.Add(NowStamp + '  ' + Msg);
    if FLog.Count > 500 then
      FLog.Delete(0);
  finally
    FCs.Leave;
  end;
end;

procedure TInvServer.ConnDone;
begin
  FCs.Enter;
  Dec(FActive);
  FCs.Leave;
end;

function TInvServer.TakeLog: string;
begin
  FCs.Enter;
  try
    Result := FLog.Text;
    FLog.Clear;
  finally
    FCs.Leave;
  end;
end;

procedure TInvServer.LoadAll;
var
  i: Integer;
  r: TJSONObject;
begin
  FreeEndpoints(FList);
  if FDemo then
  begin
    SetLength(FList, FDemoReports.Count);
    for i := 0 to FDemoReports.Count - 1 do
    begin
      r := TJSONObject(FDemoReports[i]);
      FList[i] := EndpointOf(r);
      ComputeIssues(FList[i], r, FSet);
    end;
  end
  else
    FList := LoadEndpoints(FSet);
  { máy đã mất liên lạc từ trước khi mở: không báo lại }
  for i := 0 to High(FList) do
    if FList[i].Offline then
      FOffAlerted.Add(FList[i].Id);
  Inc(FVersion);
end;

function TInvServer.IndexOf(const Id: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FList) do
    if FList[i].Id = Id then
      Exit(i);
  Result := -1;
end;

function TInvServer.Version: Integer;
begin
  FCs.Enter;
  Result := FVersion;
  FCs.Leave;
end;

function TInvServer.Snapshot: TEndpointArray;
var
  i: Integer;
begin
  FCs.Enter;
  try
    SetLength(Result, Length(FList));
    for i := 0 to High(FList) do
      Result[i] := CopyEndpoint(FList[i]);
  finally
    FCs.Leave;
  end;
end;

function TInvServer.Stats: TInvStats;
begin
  FCs.Enter;
  Result := FStats;
  FCs.Leave;
end;

function TInvServer.ListenText: string;
begin
  Result := FListen;
end;

function TInvServer.ErrorText: string;
begin
  FCs.Enter;
  Result := FError;
  FCs.Leave;
end;

function TInvServer.RelayError: string;
begin
  FCs.Enter;
  Result := FRelayErr;
  FCs.Leave;
end;

function TInvServer.Report(const Id: string): TJSONObject;
var
  i: Integer;
begin
  Result := nil;
  if FDemo then
  begin
    FCs.Enter;
    try
      for i := 0 to FDemoReports.Count - 1 do
        if TJSONObject(FDemoReports[i]).Get('id', '') = Id then   {noi18n}
          Exit(TJSONObject(FDemoReports[i].Clone));
    finally
      FCs.Leave;
    end;
    Exit;
  end;
  Result := LoadEndpointReport(Id);
end;

procedure TInvServer.DeleteEndpoint(const Id: string);
var
  i, j: Integer;
begin
  if not SafeId(Id) then
    Exit;
  FCs.Enter;
  try
    i := IndexOf(Id);
    if i >= 0 then
    begin
      FList[i].Issues.Free;
      for j := i to High(FList) - 1 do
        FList[j] := FList[j + 1];
      SetLength(FList, Length(FList) - 1);
    end;
    Inc(FVersion);
  finally
    FCs.Leave;
  end;
  if not FDemo then
    DeleteFile(ReportFile(Id));
end;

procedure TInvServer.QueueAlert(Kind: TAlertKind; Level: Integer; const Key, Ip, Title, Detail: string);
begin
  if not FAlertOn then
    Exit;
  FCs.Enter;   // CheckOffline gọi khi đã giữ FCs – TCriticalSection cho vào lại cùng luồng
  try
    AddAlert(FPendAlerts, Kind, Level, Key, Ip, Title, Detail);
  finally
    FCs.Leave;
  end;
end;

procedure TInvServer.PumpAlerts;
var
  a: TAlertArray;
begin
  if FSender <> nil then
  begin
    if not FSender.Finished then
      Exit;
    FSender.Free;
    FSender := nil;
  end;
  FCs.Enter;
  try
    a := FPendAlerts;
    FPendAlerts := nil;
  finally
    FCs.Leave;
  end;
  if Length(a) > 0 then
    FSender := TInvSendThread.Create(a);
end;

var
  GChangeCs: TRTLCriticalSection;   // khoá lá cho changes.jsonl (gọi từ luồng kết nối và từ kiểm tra mất liên lạc)

procedure AppendChange(const Id, Name, Site: string; Level: Integer; const Code, Txt: string);
var
  o: TJSONObject;
  f: TextFile;
  fn: string;
begin
  fn := ChangesFile;
  EnterCriticalSection(GChangeCs);
  try
  try
    if FileSizeOf(fn) > MAX_CHANGES_MB * 1024 * 1024 then
    begin
      DeleteFile(fn + '.1');
      RenameFile(fn, fn + '.1');
    end;
    o := TJSONObject.Create;
    try
      o.Add('t', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));   {noi18n}
      o.Add('id', Id);   {noi18n}
      o.Add('name', Name);   {noi18n}
      o.Add('site', Site);   {noi18n}
      o.Add('level', Level);   {noi18n}
      o.Add('code', Code);   {noi18n}
      o.Add('text', Txt);   {noi18n}
      AssignFile(f, fn);
      if FileExists(fn) then
        Append(f)
      else
        Rewrite(f);
      try
        WriteLn(f, o.AsJSON);
      finally
        CloseFile(f);
      end;
    finally
      o.Free;
    end;
  except
  end;
  finally
    LeaveCriticalSection(GChangeCs);
  end;
end;

procedure TInvServer.StoreReport(R: TJSONObject; Ip: TIPv4);
var
  tries: Integer;
  old: TJSONObject;
  ch: TInvChangeArray;
  e, prev: TEndpoint;
  i, k, lv, plv: Integer;
  code, pcode, txt, who: string;
  had: Boolean;
  isNew: Boolean;
begin
  R.Add('_recv', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));   {noi18n}
  R.Add('_from', IpToStr(Ip));   {noi18n}
  old := LoadEndpointReport(R.Get('id', ''));   {noi18n}
  isNew := old = nil;
  try
    ForceDirectories(EndpointDir);
    WriteText(ReportFile(R.Get('id', '')), R.AsJSON);   {noi18n}
    e := EndpointOf(R);
    ComputeIssues(e, R, FSet);
    who := e.Name + IfThen(e.Site <> '', ' (' + e.Site + ')', '');
    if isNew then
    begin
      AppendChange(e.Id, e.Name, e.Site, 0, 'new', _('Máy trạm mới đăng ký'));   {noi18n}
      Note(Format(_('Máy trạm mới: %s · %s · %s'), [who, e.Ip, e.Os]));
    end
    else
    begin
      ch := DiffReports(old, R);
      for i := 0 to High(ch) do
      begin
        AppendChange(e.Id, e.Name, e.Site, ch[i].Level, ch[i].Code, ch[i].Text);
        Note(who + ': ' + ch[i].Text);
        if (ch[i].Level >= 1) or (FAlertSw and ((ch[i].Code = 'sw+') or (ch[i].Code = 'sw-'))) then   {noi18n}
          QueueAlert(akEndpoint, Max(ch[i].Level, 1), e.Id + '|' + ch[i].Code, e.Ip, who, ch[i].Text);
      end;
      { tình trạng mới xuất hiện }
      prev := EndpointOf(old);
      try
        ComputeIssues(prev, old, FSet);
        for i := 0 to e.Issues.Count - 1 do
        begin
          txt := IssueText(e.Issues[i], lv, code);
          if (lv < 1) or (code = 'offline') then   {noi18n}
            Continue;
          had := False;
          for k := 0 to prev.Issues.Count - 1 do
          begin
            IssueText(prev.Issues[k], plv, pcode);
            if pcode = code then
              had := True;
          end;
          if not had then
          begin
            AppendChange(e.Id, e.Name, e.Site, lv, code, txt);
            Note(who + ': ' + txt);
            if code = 'disk' then   {noi18n}
              QueueAlert(akEndpoint, lv, e.Id + '|' + code, e.Ip, who, txt + ' – ' +
                _('tìm thư mục lớn: tNetKit › Kho thiết bị › Máy trạm › chuột phải › Tìm thư mục lớn trên ổ sắp đầy (tFolderAudit)'))
            else
              QueueAlert(akEndpoint, lv, e.Id + '|' + code, e.Ip, who, txt);
          end;
        end;
      finally
        prev.Issues.Free;
      end;
    end;
    FCs.Enter;
    try
      i := IndexOf(e.Id);
      if i < 0 then
      begin
        SetLength(FList, Length(FList) + 1);
        i := High(FList);
      end
      else
        FList[i].Issues.Free;
      FList[i] := e;
      k := FOffAlerted.IndexOf(e.Id);
      if k >= 0 then
        FOffAlerted.Delete(k);
      Inc(FStats.Reports);
      Inc(FVersion);
    finally
      FCs.Leave;
    end;
    { chi nhánh: xếp hàng chuyển tiếp lên máy nhận trung tâm }
    if (FUpUrl <> '') and (FUpToken <> '') and ProAllowed(pfMultiSite) then
    begin
      ForceDirectories(IncludeTrailingPathDelimiter(EndpointDir) + 'outbox');   {noi18n}
      { ghi tệp tạm rồi đổi tên: luồng chuyển tiếp không đọc phải tệp ghi dở }
      who := IncludeTrailingPathDelimiter(EndpointDir) + 'outbox' + PathDelim + R.Get('id', '') + '.json';   {noi18n}
      WriteText(who + '.tmp', R.AsJSON);   {noi18n}
      // Windows: luồng chuyển tiếp đang mở bản cũ thì xoá / đổi tên thất bại – thử lại vài lần
      tries := 0;
      repeat
        DeleteFile(who);
        if RenameFile(who + '.tmp', who) then   {noi18n}
          Break;
        Inc(tries);
        Sleep(100);
      until tries >= 10;
    end;
  finally
    old.Free;
  end;
end;

function TInvServer.HandleReport(const Body: string; Ip: TIPv4; out Msg: string): Integer;
var
  kid, id, site, err: string;
  ts, last: Int64;
  r: TJSONObject;
  full: Boolean;
begin
  Msg := '';
  if not PeekEnvelope(Body, kid, id, site, ts) or not SafeId(id) then
  begin
    Msg := 'bad request';   {noi18n}
    Exit(400);
  end;
  if (FToken = '') or (kid <> FKid) then
  begin
    Msg := 'unknown token';   {noi18n}
    Exit(401);
  end;
  if Abs(UnixNow - ts) > 15 * 60 then
  begin
    Msg := 'clock skew';   {noi18n}
    Exit(409);
  end;
  FStoreCs.Enter;
  try
    last := StrToInt64Def(FLastTs.Values[id], 0);
  finally
    FStoreCs.Leave;
  end;
  if ts <= last then
  begin
    Msg := 'replay';   {noi18n}
    Exit(409);
  end;
  { giải mã ngoài khoá; phần kiểm tra lại + ghi giữ FStoreCs (nhiều kết nối cùng lúc) }
  if not OpenReport(FToken, Body, r, err) then
  begin
    Msg := err;
    if err = 'auth' then   {noi18n}
      Exit(401);
    Exit(400);
  end;
  FStoreCs.Enter;
  try
    { gói khác của cùng máy vừa được nhận trong lúc giải mã }
    if ts <= StrToInt64Def(FLastTs.Values[id], 0) then
    begin
      Msg := 'replay';   {noi18n}
      Exit(409);
    end;
    { bản miễn phí: nhận tối đa FREE_ENDPOINTS máy trạm (máy đã có vẫn cập nhật bình thường) }
    if not ProAllowed(pfEndpoints) then
    begin
      FCs.Enter;
      try
        full := (IndexOf(id) < 0) and (Length(FList) >= FREE_ENDPOINTS);
      finally
        FCs.Leave;
      end;
      if full then
      begin
        if not FLimitNoted then
        begin
          FLimitNoted := True;
          Note(Format(_('Từ chối máy trạm mới %s: '), [site + IfThen(site <> '', '/', '') + id]) + ProLockedMsg(pfEndpoints));
        end;
        Msg := 'pro required';   {noi18n}
        Exit(402);
      end;
    end;
    FLastTs.Values[id] := IntToStr(ts);
    StoreReport(r, Ip);
  finally
    FStoreCs.Leave;
    r.Free;
  end;
  Result := 200;
end;

function StatusText(Code: Integer): string;
begin
  case Code of
    200: Result := 'OK';   {noi18n}
    400: Result := 'Bad Request';   {noi18n}
    401: Result := 'Unauthorized';   {noi18n}
    403: Result := 'Forbidden';   {noi18n}
    404: Result := 'Not Found';   {noi18n}
    405: Result := 'Method Not Allowed';   {noi18n}
    402: Result := 'Payment Required';   {noi18n}
    409: Result := 'Conflict';   {noi18n}
    413: Result := 'Payload Too Large';   {noi18n}
    429: Result := 'Too Many Requests';   {noi18n}
  else
    Result := 'Error';   {noi18n}
  end;
end;

procedure TInvServer.Handle(Sk: TSock; Ip: TIPv4);
var
  data, chunk, head, line, meth, path, body, resp, msg: string;
  closed: Boolean;
  t0: QWord;
  p, clen, code, n, i: Integer;
  hl: TStringList;
  k: string;

  procedure Reply(C: Integer; const Json: string);
  begin
    code := C;
    resp := Json;
  end;

begin
  code := 0;
  resp := '';
  { nguồn & tần suất }
  if not FAllow.Allowed(Ip) then
    Reply(403, '{"ok":false,"error":"source not allowed"}')   {noi18n}
  else
  begin
    k := IntToStr(Ip);
    FCs.Enter;
    try
      if GetTickCount64 div 60000 <> FRateMin then
      begin
        FRate.Clear;
        FRateMin := GetTickCount64 div 60000;
      end;
      n := StrToIntDef(FRate.Values[k], 0) + 1;
      FRate.Values[k] := IntToStr(n);
    finally
      FCs.Leave;
    end;
    if n > RATE_PER_MIN then
      Reply(429, '{"ok":false,"error":"rate limit"}');   {noi18n}
  end;
  if code = 0 then
  begin
    data := '';
    t0 := GetTickCount64;
    clen := -1;
    p := 0;
    repeat
      chunk := SockRecvAvail(Sk, 500, closed);
      data := data + chunk;
      if (p = 0) then
      begin
        p := Pos(#13#10#13#10, data);
        if p > 0 then
        begin
          head := Copy(data, 1, p - 1);
          hl := TStringList.Create;
          try
            hl.Text := head;
            clen := 0;
            for i := 1 to hl.Count - 1 do
              if AnsiStartsText('content-length:', hl[i]) then   {noi18n}
                clen := StrToIntDef(Trim(Copy(hl[i], 16, MaxInt)), -2);
            line := hl[0];
          finally
            hl.Free;
          end;
          if (clen < 0) or (clen > INV_MAX_BODY) then
            Break;
        end
        else if Length(data) > 16384 then
          Break;
      end;
      if (p > 0) and (Length(data) - (p + 3) >= clen) then
        Break;
    until closed or Terminated or (GetTickCount64 - t0 > READ_MS) or
      ((data = '') and (GetTickCount64 - t0 > FIRST_BYTE_MS));
    if p = 0 then
      Reply(400, '{"ok":false,"error":"bad request"}')   {noi18n}
    else if (clen < 0) or (clen > INV_MAX_BODY) then
      Reply(413, '{"ok":false,"error":"too large"}')   {noi18n}
    else if Length(data) - (p + 3) < clen then
      Reply(400, '{"ok":false,"error":"incomplete"}')   {noi18n}
    else
    begin
      meth := Copy(line, 1, Pos(' ', line) - 1);
      path := Copy(line, Pos(' ', line) + 1, MaxInt);
      path := Copy(path, 1, Pos(' ', path + ' ') - 1);
      body := Copy(data, p + 4, clen);
      if path = '/api/inv/ping' then   {noi18n}
        Reply(200, Format('{"ok":true,"app":"%s","version":"%s"}', [AppName, AppVersion]))   {noi18n}
      else if path = '/api/inv/report' then   {noi18n}
      begin
        if meth <> 'POST' then   {noi18n}
          Reply(405, '{"ok":false}')   {noi18n}
        else
        begin
          code := HandleReport(body, Ip, msg);
          if code = 200 then
            resp := '{"ok":true}'   {noi18n}
          else
            resp := '{"ok":false,"error":"' + msg + '"}';   {noi18n}
        end;
      end
      else
        Reply(404, '{"ok":false}');   {noi18n}
    end;
  end;
  if (code <> 200) then
  begin
    FCs.Enter;
    Inc(FStats.Rejected);
    FCs.Leave;
    if code <> 404 then
      Note(Format(_('Từ chối %s: HTTP %d %s'), [IpToStr(Ip), code, resp]));
  end;
  SockSendAll(Sk, Format('HTTP/1.1 %d %s'#13#10'Content-Type: application/json'#13#10'Content-Length: %d'#13#10 +   {noi18n}
    'Connection: close'#13#10'Cache-Control: no-store'#13#10#13#10, [code, StatusText(code), Length(resp)]) + resp);   {noi18n}
end;

procedure TInvServer.CheckOffline;
var
  i: Integer;
  e: TEndpoint;
  who: string;
begin
  if FSet.InvOfflineHours <= 0 then
    Exit;
  FCs.Enter;
  try
    for i := 0 to High(FList) do
    begin
      e := FList[i];
      if (e.Recv > 0) and (HoursBetween(Now, e.Recv) >= FSet.InvOfflineHours) and (FOffAlerted.IndexOf(e.Id) < 0) then
      begin
        FOffAlerted.Add(e.Id);
        FList[i].Offline := True;
        FList[i].Issues.Insert(0, '1|offline|' + Format(_('Mất liên lạc: không gửi báo cáo từ %s'),   {noi18n}
          [FormatDateTime('dd"/"mm hh:nn', e.Recv)]));
        FList[i].Level := Max(FList[i].Level, 1);
        who := e.Name + IfThen(e.Site <> '', ' (' + e.Site + ')', '');
        AppendChange(e.Id, e.Name, e.Site, 1, 'offline', _('Mất liên lạc'));   {noi18n}
        QueueAlert(akEndpoint, 1, e.Id + '|offline', e.Ip, who,   {noi18n}
          Format(_('Không gửi báo cáo từ %s (quá %d giờ) – máy tắt, mất mạng hoặc agent bị gỡ / dừng'),
          [FormatDateTime('dd"/"mm hh:nn', e.Recv), FSet.InvOfflineHours]));
        Inc(FVersion);
      end;
    end;
  finally
    FCs.Leave;
  end;
end;

procedure TInvServer.PumpRelay;
var
  sr: TSearchRec;
  dir, fn, resp, err, orig: string;
  r: TJSONObject;
  d: TJSONData;
  st, n, i: Integer;
begin
  if (FUpUrl = '') or (FUpToken = '') then
    Exit;
  if not ProAllowed(pfMultiSite) then
  begin
    FCs.Enter;
    try
      FRelayErr := ProLockedMsg(pfMultiSite);
    finally
      FCs.Leave;
    end;
    Exit;
  end;
  dir := IncludeTrailingPathDelimiter(EndpointDir) + 'outbox' + PathDelim;   {noi18n}
  n := 0;
  if FindFirst(dir + '*.json', faAnyFile, sr) = 0 then   {noi18n}
  begin
    repeat
      if Terminated or (n >= 10) then
        Break;
      Inc(n);
      fn := dir + sr.Name;
      r := nil;
      try
        orig := ReadText(fn);
        d := GetJSON(orig);
        if d is TJSONObject then
          r := TJSONObject(d)
        else
          d.Free;
      except
        r := nil;
      end;
      if r = nil then
      begin
        // tệp hỏng: xoá dưới khoá ghi outbox – không xoá nhầm bản máy trạm vừa ghi vào đúng lúc này
        FStoreCs.Enter;
        try
          if ReadText(fn) = orig then
            DeleteFile(fn);
        finally
          FStoreCs.Leave;
        end;
        Continue;
      end;
      try
        { bỏ trường riêng của máy nhận này; chi nhánh mặc định = tên chi nhánh của máy nhận }
        for i := r.Count - 1 downto 0 do
          if AnsiStartsStr('_', r.Names[i]) then
            r.Delete(i);
        if (r.Get('site', '') = '') and (FSiteName <> '') then   {noi18n}
          r.Strings['site'] := FSiteName;   {noi18n}
        if HttpPost(ReportUrl(FUpUrl), SealReport(FUpToken, r), 20000, st, resp, err) and (st = 200) then
        begin
          { chỉ xoá khi máy trạm chưa gửi bản mới hơn trong lúc chuyển tiếp }
          FStoreCs.Enter;
          try
            if ReadText(fn) = orig then
              DeleteFile(fn);
          finally
            FStoreCs.Leave;
          end;
          Note(Format(_('Đã chuyển tiếp %s lên máy nhận trung tâm'), [r.Get('id', '')]));   {noi18n}
          FCs.Enter;
          Inc(FStats.Relayed);
          FRelayErr := '';
          FCs.Leave;
        end
        else
        begin
          FCs.Enter;
          if err = '' then
            err := Format(_('HTTP %d'), [st]);
          FRelayErr := err;
          FCs.Leave;
          Note(_('Chuyển tiếp lên máy nhận trung tâm lỗi: ') + err + ' ' + resp);
          Break;   // máy trung tâm chưa tới được: để lần sau
        end;
      finally
        r.Free;
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
end;

procedure TInvServer.Execute;
var
  sk: TSock;
  ip: TIPv4;
  lastOff, lastRelay: QWord;
  busy: Boolean;
begin
  lastOff := GetTickCount64;
  lastRelay := 0;
  while not Terminated do
  begin
    try
      if FLsn <> BAD_SOCK then
      begin
        sk := TcpAccept(FLsn, 200, ip);
        if sk <> BAD_SOCK then
        begin
          FCs.Enter;
          busy := FActive >= MAX_CONN;
          if not busy then
            Inc(FActive);
          FCs.Leave;
          if busy then
          begin
            { quá nhiều kết nối cùng lúc: trả 503 ngay, agent gửi lại sau }
            SockSendAll(sk, 'HTTP/1.1 503 Service Unavailable'#13#10'Content-Type: application/json'#13#10 +   {noi18n}
              'Content-Length: 27'#13#10'Connection: close'#13#10'Retry-After: 30'#13#10#13#10 +   {noi18n}
              '{"ok":false,"error":"busy"}');   {noi18n}
            SockClose(sk);
          end
          else
            try
              TInvConnThread.Create(Self, sk, ip);
            except
              SockClose(sk);
              ConnDone;
            end;
        end;
      end
      else
        Sleep(200);
      if GetTickCount64 - lastOff > 5 * 60 * 1000 then
      begin
        lastOff := GetTickCount64;
        if not FDemo then
          CheckOffline;
      end;
      if (not FDemo) and (GetTickCount64 - lastRelay > 60 * 1000) and
        ((FRelay = nil) or FRelay.Finished) then
      begin
        lastRelay := GetTickCount64;
        if FRelay <> nil then
          FreeAndNil(FRelay);
        if (FUpUrl <> '') and (FUpToken <> '') then
          FRelay := TInvRelayThread.Create(Self);
      end;
      PumpAlerts;
    except
      on E: Exception do
      begin
        FCs.Enter;
        FError := E.Message;
        FCs.Leave;
      end;
    end;
  end;
  { dừng: chờ các kết nối đang xử lý (đọc dở thì thoát ngay nhờ Terminated) }
  while True do
  begin
    FCs.Enter;
    busy := FActive > 0;
    FCs.Leave;
    if not busy then
      Break;
    Sleep(20);
  end;
  if FRelay <> nil then
    FRelay.WaitFor;
end;

initialization
  InitCriticalSection(GChangeCs);

finalization
  DoneCriticalSection(GChangeCs);

end.
