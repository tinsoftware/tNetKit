{ tNetKit – các khối giao diện bản 0.2 → 0.6 (tách khỏi tnk_main cho gọn):
  · TBgTask      – việc nền ghi từng dòng (công cụ chẩn đoán, kiểm tra bảo mật, gửi cảnh báo)
  · TToolPages   – trang Công cụ: Traceroute / MTR · DNS · SSL/TLS · Kiểm tra web (HTTP) · WHOIS & IP công cộng · Nhận diện thiết bị
  · TMonitorPanel – thẻ Giám sát (ping / cổng TCP / web, tỉ lệ hoạt động, cảnh báo mất kết nối)
  · TAuditPanel  – thẻ Bảo mật (kiểm tra chỉ đọc trên kết quả quét, điểm A–F, cách khắc phục)
  · AiSummary    – tóm tắt markdown để dán cho trợ lý AI
  Luồng nền không gọi ngược vào giao diện: cửa sổ chính gọi Tick() theo đồng hồ 300 ms. }
unit tnk_panels;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Clipbrd, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_subnav, tnk_scan, tnk_model, tnk_watch, tnk_monitor, tnk_secaudit;

type
  TBgKind = (tbTrace, tbMtr, tbDns, tbTls, tbHttp, tbWhois, tbPublicIp, tbDiscover, tbSnmp, tbAudit, tbSend, tbCheck);

  TBgTask = class(TThread)
  private
    FLock: TRTLCriticalSection;
    FLines: TStringList;
  protected
    procedure Execute; override;
  public
    Kind: TBgKind;
    A1, A2, A3: string;
    N: Integer;
    Stop: Boolean;
    Devs: TDeviceArray;          // tbAudit: bản sao, task tự giải phóng
    Opt: TAuditOptions;
    Findings: TFindingArray;
    Alerts: TAlertArray;         // tbSend
    Err: string;
    Ids: TStringList;            // tbCheck
    constructor Create(AKind: TBgKind);
    destructor Destroy; override;
    procedure Emit(const S: string);
    function Take: string;
  end;

  TAlertsEvent = procedure(const A: TAlertArray; const Context: string) of object;
  TDevsFunc = function(out Target: string): TDeviceArray of object;
  { nút "Theo dõi hạn dùng" ở Công cụ › SSL/TLS (IsDomain = False) và WHOIS (True) → Giám sát › Hạn dùng }
  TWatchExpiryEvent = procedure(IsDomain: Boolean; const Target: string) of object;

  { trang Công cụ mới, thêm vào thanh trang con có sẵn }
  TToolPages = class(TComponent)
  private
    FTask: TBgTask;
    FOut: TMemo;
    FBtn: TTnkButton;
    FBtnCap, FBtnIcon: string;
    ETrace, EDnsName, EDnsType, EDnsServer, ETls, EHttp, EWhois, ESnmpHost, ESnmpComm: TEdit;
    CTraceMode: TTnkCombo;
    MTrace, MDns, MTls, MHttp, MWhois, MDisc: TMemo;
    BTrace, BDns, BTls, BHttp, BWhois, BPubIp, BDisc, BSnmp: TTnkButton;
    FUsed: Integer;   // bit theo MemoAt: ô kết quả đã có kết quả công cụ (giữ khi dựng lại cửa sổ)
    function MemoAt(I: Integer): TMemo;
    function BtnAt(I: Integer): TTnkButton;
    function Bar(P: TWinControl): TPanel;
    function Ed(P: TWinControl; const AHint: string; X, W: Integer): TEdit;
    function Btn(P: TWinControl; const Cap, AIcon: string; X: Integer; Ev: TNotifyEvent; Primary: Boolean = True): TTnkButton;
    function OutBox(P: TWinControl): TMemo;
    procedure Run(K: TBgKind; Memo: TMemo; B: TTnkButton; const X1, X2, X3: string; AN: Integer = 0);
    procedure TraceClick(Sender: TObject);
    procedure DnsClick(Sender: TObject);
    procedure TlsClick(Sender: TObject);
    procedure HttpClick(Sender: TObject);
    procedure WhoisClick(Sender: TObject);
    procedure PubIpClick(Sender: TObject);
    procedure DiscClick(Sender: TObject);
    procedure SnmpClick(Sender: TObject);
    procedure WatchTlsClick(Sender: TObject);
    procedure WatchWhoisClick(Sender: TObject);
    procedure ResetBtn;
  public
    PgTrace, PgDns, PgTls, PgHttp, PgWhois, PgDisc: TPanel;
    OnWatchExpiry: TWatchExpiryEvent;
    constructor CreatePages(AOwner: TComponent; Nav: TTnkSubNav);
    destructor Destroy; override;
    procedure Tick;
    procedure StopAll;
    { mở trang & điền sẵn máy (từ menu chuột phải ở thẻ Quét mạng) }
    procedure OpenTls(Nav: TTnkSubNav; const Target: string);
    procedure OpenTrace(Nav: TTnkSubNav; const Host: string);
    procedure OpenWhois(Nav: TTnkSubNav; const Target: string);
  end;

  { thẻ Giám sát }
  TMonitorPanel = class(TPanel)
  private
    ETarget, EName: TEdit;
    SEvery: TTnkSpin;
    LblSum: TLabel;
    Lv: TListView;
    FVer: Integer;
    FSumAt: QWord;
    FCheck: TBgTask;
    procedure AddClick(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
  public
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    procedure RefreshList;
    procedure Tick;
    procedure AddTarget(const Target, AName: string);
  end;

  { thẻ Bảo mật }
  TAuditPanel = class(TPanel)
  private
    BtnRun: TTnkButton;
    XActive: TCheckBox;
    LblSum: TLabel;
    Lv: TListView;
    MDetail: TMemo;
    FTask: TBgTask;
    FTarget: string;
    FWhen: TDateTime;
    procedure RunClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
  public
    Findings: TFindingArray;
    GetDevs: TDevsFunc;
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    procedure Tick;
    procedure Start;
    function Running: Boolean;
    { vẽ lại bảng từ Findings }
    procedure Fill;
  end;

{ nút trên thanh công cụ (cao 34, top 8) · bảng dạng báo cáo (alClient, khung viền) – dùng chung cho thẻ khác }
function MkBtn(AOwner: TComponent; P: TWinControl; const Cap, AIcon: string; K: TBtnKind; X: Integer;
  Ev: TNotifyEvent): TTnkButton;
function MkLv(AOwner: TComponent; P: TWinControl; const Cols: array of string; const W: array of Integer): TListView;

{ markdown gọn về lần quét (+ thay đổi, phát hiện an toàn) để dán cho trợ lý AI }
function AiSummary(const Devs: TDeviceArray; const Diff: TDiffArray; const F: TFindingArray; const Target: string;
  When: TDateTime): string;

implementation

uses
  tnk_brand, tnk_i18n, tnk_net, tnk_dns, tnk_discover, tnk_trace, tnk_tls, tnk_webtools, tnk_report, tnk_pro, tnk_proform,
  tnk_services;

type
  { giữ việc đang chạy + ô kết quả của trang Công cụ khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TToolPark = class
    Task: TBgTask;
    OutIdx, BtnIdx, Used: Integer;
    Texts: array[0..5] of string;
    destructor Destroy; override;
  end;

  { giữ lần kiểm tra bảo mật đang chạy + kết quả đang xem }
  TAuditPark = class
    Task: TBgTask;
    Findings: TFindingArray;
    Target: string;
    When: TDateTime;
    Active, Has: Boolean;
    destructor Destroy; override;
  end;

const
  PARK_TOOLS = 'toolpages';  {noi18n}
  PARK_AUDIT = 'auditpanel';  {noi18n}

destructor TAuditPark.Destroy;
begin
  Task.Free;
  inherited Destroy;
end;

destructor TToolPark.Destroy;
begin
  if Task <> nil then
  begin
    Task.Stop := True;
    Task.Free;
  end;
  inherited Destroy;
end;

{ ---------- TBgTask ---------- }

constructor TBgTask.Create(AKind: TBgKind);
begin
  Kind := AKind;
  InitCriticalSection(FLock);
  FLines := TStringList.Create;
  FreeOnTerminate := False;
  inherited Create(True);
end;

destructor TBgTask.Destroy;
begin
  Stop := True;
  WaitFor;
  FreeDevices(Devs);
  FLines.Free;
  Ids.Free;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TBgTask.Emit(const S: string);
begin
  EnterCriticalSection(FLock);
  try
    FLines.Add(S);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TBgTask.Take: string;
begin
  EnterCriticalSection(FLock);
  try
    if FLines.Count = 0 then
      Result := ''
    else
    begin
      Result := TrimRight(FLines.Text);
      FLines.Clear;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TBgTask.Execute;
var
  i: Integer;
begin
  try
    case Kind of
      tbTrace: RunTraceroute(A1, 30, @Emit, @Stop);
      tbMtr: RunMtr(A1, Max(1, N), @Emit, @Stop);
      tbDns: RunDnsLookup(A1, A2, A3, @Emit);
      tbTls: RunTlsCheck(A1, @Emit);
      tbHttp: RunHttpHeaders(A1, @Emit);
      tbWhois: RunWhois(A1, @Emit);
      tbPublicIp: RunPublicIp(@Emit);
      tbDiscover: RunDiscovery(3000, @Emit, @Stop);
      tbSnmp: RunSnmp(A1, A2, @Emit);
      tbAudit: Findings := AuditDevices(Devs, Opt, @Emit, @Stop);
      tbSend: SendAlerts(Alerts, A1, Store.Settings, Err);
      tbCheck:
        for i := 0 to Ids.Count - 1 do
          if not Stop then
            Monitors.CheckNow(Ids[i]);
    end;
  except
    on E: Exception do
    begin
      Err := E.Message;
      Emit(_('Lỗi: ') + E.Message);
    end;
  end;
end;

{ ---------- TToolPages ---------- }

function TToolPages.Bar(P: TWinControl): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := P;
  Result.Align := alTop;
  Result.Height := S(52);
  Result.BevelOuter := bvNone;
  Result.Color := clWhite;
end;

function TToolPages.Ed(P: TWinControl; const AHint: string; X, W: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := P;
  Result.SetBounds(X, S(12), W, S(28));
  Result.TextHint := AHint;
end;

function TToolPages.Btn(P: TWinControl; const Cap, AIcon: string; X: Integer; Ev: TNotifyEvent;
  Primary: Boolean): TTnkButton;
begin
  Result := TTnkButton.Create(Self);
  Result.Parent := P;
  if Primary then
    Result.Kind := bkPrimary
  else
    Result.Kind := bkLight;
  Result.Icon := AIcon;
  Result.Caption := Cap;
  Result.Upper := Primary;
  Result.Height := S(34);
  Result.FitWidth;
  Result.SetBounds(X, S(9), Max(S(110), Result.Width), S(34));
  Result.OnClick := Ev;
end;

function TToolPages.OutBox(P: TWinControl): TMemo;
var
  box: TPanel;
begin
  box := TPanel.Create(Self);
  box.Parent := P;
  box.Align := alClient;
  box.BevelOuter := bvNone;
  box.Color := clWhite;
  box.BorderSpacing.Around := S(10);
  Result := TMemo.Create(Self);
  Result.Parent := box;
  Result.Align := alClient;
  Result.ReadOnly := True;
  Result.ScrollBars := ssAutoBoth;
  Result.WordWrap := False;
  {$IFDEF WINDOWS}
  Result.Font.Name := 'Consolas';   {noi18n}
  {$ELSE}
  Result.Font.Name := 'DejaVu Sans Mono';   {noi18n}
  {$ENDIF}
  Result.Font.Size := FS(9);
  Result.Color := clWhite;
end;

constructor TToolPages.CreatePages(AOwner: TComponent; Nav: TTnkSubNav);
var
  b: TPanel;
  x, i: Integer;
  pk: TToolPark;
begin
  inherited Create(AOwner);
  // Traceroute / MTR
  PgTrace := Nav.AddPage(_('Traceroute / MTR'), 'route');
  b := Bar(PgTrace);
  ETrace := Ed(b, _('Máy hoặc tên miền, VD 8.8.8.8, google.com'), S(14), S(300));
  CTraceMode := TTnkCombo.Create(Self);
  CTraceMode.Parent := b;
  CTraceMode.Style := csDropDownList;
  CTraceMode.Items.Add(_('Dò đường (traceroute)'));
  CTraceMode.Items.Add(_('Đo mất gói từng chặng (MTR, 10 vòng)'));
  CTraceMode.ItemIndex := 0;
  CTraceMode.SetBounds(ETrace.Left + ETrace.Width + S(8), S(12), S(260), S(28));
  BTrace := Btn(b, _('Chạy'), 'play', CTraceMode.Left + CTraceMode.Width + S(10), @TraceClick);
  MTrace := OutBox(PgTrace);
  MTrace.Lines.Text := _('Đường đi của gói tin qua từng router tới đích. MTR lặp nhiều vòng để thấy chặng nào mất gói / trễ.');

  // DNS
  PgDns := Nav.AddPage(_('Tra DNS'), 'network');
  b := Bar(PgDns);
  EDnsName := Ed(b, _('Tên miền hoặc IP, VD tinsoftware.net'), S(14), S(240));
  EDnsType := Ed(b, _('Loại: all · A,MX,TXT…'), EDnsName.Left + EDnsName.Width + S(8), S(150));
  EDnsServer := Ed(b, _('Máy chủ DNS (trống = của máy)'), EDnsType.Left + EDnsType.Width + S(8), S(200));
  BDns := Btn(b, _('Tra'), 'search', EDnsServer.Left + EDnsServer.Width + S(10), @DnsClick);
  MDns := OutBox(PgDns);

  // SSL/TLS
  PgTls := Nav.AddPage(_('SSL/TLS'), 'lock');
  b := Bar(PgTls);
  ETls := Ed(b, _('Máy[:cổng] hoặc https://…, VD 192.168.1.1:443'), S(14), S(340));
  BTls := Btn(b, _('Kiểm tra'), 'lock', ETls.Left + ETls.Width + S(10), @TlsClick);
  with Btn(b, _('Theo dõi hạn dùng'), 'calendar-clock', BTls.Left + BTls.Width + S(8), @WatchTlsClick, False) do
  begin
    Hint := _('Thêm chứng chỉ này vào Giám sát › Hạn dùng – tự kiểm tra lại và cảnh báo trước khi hết hạn.');
    ShowHint := True;
  end;
  MTls := OutBox(PgTls);
  MTls.Lines.Text := _('Phiên bản TLS hỗ trợ, bộ mã, chứng chỉ: tên, nơi cấp, hạn dùng, tự ký, có khớp tên máy không.');

  // HTTP
  PgHttp := Nav.AddPage(_('Kiểm tra web (HTTP)'), 'globe');
  b := Bar(PgHttp);
  EHttp := Ed(b, _('Địa chỉ web, VD https://192.168.1.10'), S(14), S(380));
  BHttp := Btn(b, _('Đọc'), 'globe', EHttp.Left + EHttp.Width + S(10), @HttpClick);
  MHttp := OutBox(PgHttp);

  // WHOIS & IP công cộng
  PgWhois := Nav.AddPage(_('WHOIS · IP công cộng'), 'search');
  b := Bar(PgWhois);
  EWhois := Ed(b, _('IP, tên miền hoặc AS, VD 1.1.1.1'), S(14), S(280));
  BWhois := Btn(b, _('Tra'), 'search', EWhois.Left + EWhois.Width + S(10), @WhoisClick);
  BPubIp := Btn(b, _('IP công cộng của tôi'), 'globe', BWhois.Left + BWhois.Width + S(8), @PubIpClick, False);
  with Btn(b, _('Theo dõi hạn dùng'), 'calendar-clock', BPubIp.Left + BPubIp.Width + S(8), @WatchWhoisClick, False) do
  begin
    Hint := _('Thêm tên miền này vào Giám sát › Hạn dùng – tự tra lại ngày hết hạn đăng ký và cảnh báo trước.');
    ShowHint := True;
  end;
  MWhois := OutBox(PgWhois);
  MWhois.Lines.Text := _('Tra qua RDAP (rdap.org) – cần Internet; chỉ gửi đúng địa chỉ / tên miền bạn nhập.');

  // Nhận diện thiết bị
  PgDisc := Nav.AddPage(_('Nhận diện thiết bị'), 'fingerprint');
  b := Bar(PgDisc);
  BDisc := Btn(b, _('Tìm (mDNS · SSDP)'), 'scan-search', S(14), @DiscClick);
  x := BDisc.Left + BDisc.Width + S(24);
  ESnmpHost := Ed(b, _('Máy SNMP, VD 192.168.1.1'), x, S(190));
  ESnmpComm := Ed(b, 'community', ESnmpHost.Left + ESnmpHost.Width + S(8), S(120));  {noi18n}
  ESnmpComm.Text := IfThen(Store.Settings.SnmpCommunity <> '', Store.Settings.SnmpCommunity, 'public');  {noi18n}
  BSnmp := Btn(b, _('SNMP'), 'server', ESnmpComm.Left + ESnmpComm.Width + S(10), @SnmpClick, False);
  MDisc := OutBox(PgDisc);
  MDisc.Lines.Text := _('Máy in, TV, camera, router, NAS… tự giới thiệu qua mDNS (Bonjour) và SSDP/UPnP: tên, hãng, model, dịch vụ.') +
    LineEnding + _('SNMP (chỉ đọc): tên, mô tả, thời gian chạy của switch / router / máy in đã bật SNMP v2c.');
  pk := TToolPark(SvcTake(PARK_TOOLS));
  if pk <> nil then
  begin
    // dựng lại cửa sổ: nhận việc đang chạy (traceroute, DNS…) và kết quả đã có
    FUsed := pk.Used;
    for i := 0 to 5 do
      if (FUsed and (1 shl i)) <> 0 then
        MemoAt(i).Text := pk.Texts[i];
    FTask := pk.Task;
    pk.Task := nil;
    if pk.OutIdx >= 0 then
      FOut := MemoAt(pk.OutIdx);
    if (FTask <> nil) and (FOut = nil) then
      FOut := MTrace;
    if (FTask <> nil) and (pk.BtnIdx >= 0) then
    begin
      FBtn := BtnAt(pk.BtnIdx);
      FBtnCap := FBtn.Caption;
      FBtnIcon := FBtn.Icon;
      if FTask.Kind in [tbTrace, tbMtr, tbDiscover] then
      begin
        FBtn.Caption := _('Dừng');
        FBtn.Icon := 'square';
        FBtn.Kind := bkWarn;
      end;
    end;
    pk.Free;
  end;
end;

function TToolPages.MemoAt(I: Integer): TMemo;
begin
  case I of
    0: Result := MTrace;
    1: Result := MDns;
    2: Result := MTls;
    3: Result := MHttp;
    4: Result := MWhois;
    5: Result := MDisc;
  else
    Result := nil;
  end;
end;

function TToolPages.BtnAt(I: Integer): TTnkButton;
begin
  case I of
    0: Result := BTrace;
    1: Result := BDns;
    2: Result := BTls;
    3: Result := BHttp;
    4: Result := BWhois;
    5: Result := BPubIp;
    6: Result := BDisc;
    7: Result := BSnmp;
  else
    Result := nil;
  end;
end;

destructor TToolPages.Destroy;
var
  pk: TToolPark;
  i: Integer;
begin
  if SvcRebuilding then
  begin
    pk := TToolPark.Create;
    pk.Task := FTask;
    pk.OutIdx := -1;
    pk.BtnIdx := -1;
    pk.Used := FUsed;
    for i := 0 to 5 do
    begin
      if MemoAt(i) = FOut then
        pk.OutIdx := i;
      if (FUsed and (1 shl i)) <> 0 then
        pk.Texts[i] := MemoAt(i).Text;
    end;
    for i := 0 to 7 do
      if (FBtn <> nil) and (BtnAt(i) = FBtn) then
        pk.BtnIdx := i;
    FTask := nil;
    FBtn := nil;
    SvcPark(PARK_TOOLS, pk);
  end;
  StopAll;
  inherited Destroy;
end;

procedure TToolPages.ResetBtn;
begin
  if FBtn <> nil then
  begin
    FBtn.Caption := FBtnCap;
    FBtn.Icon := FBtnIcon;
    FBtn.Kind := bkPrimary;
    FBtn := nil;
  end;
end;

procedure TToolPages.StopAll;
begin
  if FTask <> nil then
  begin
    FTask.Stop := True;
    FreeAndNil(FTask);
  end;
  ResetBtn;
end;

procedure TToolPages.Run(K: TBgKind; Memo: TMemo; B: TTnkButton; const X1, X2, X3: string; AN: Integer);
var
  i: Integer;
begin
  if (FTask <> nil) and (FBtn = B) and not FTask.Finished then
  begin
    FTask.Stop := True;    // bấm lần nữa = dừng
    Exit;
  end;
  StopAll;
  FOut := Memo;
  Memo.Clear;
  for i := 0 to 5 do
    if MemoAt(i) = Memo then
      FUsed := FUsed or (1 shl i);
  FBtn := B;
  FBtnCap := B.Caption;
  FBtnIcon := B.Icon;
  if K in [tbTrace, tbMtr, tbDiscover] then
  begin
    B.Caption := _('Dừng');
    B.Icon := 'square';
    B.Kind := bkWarn;
  end;
  FTask := TBgTask.Create(K);
  FTask.A1 := X1;
  FTask.A2 := X2;
  FTask.A3 := X3;
  FTask.N := AN;
  FTask.Start;
end;

procedure TToolPages.Tick;
var
  t: string;
begin
  if FTask = nil then
    Exit;
  t := FTask.Take;
  if t <> '' then
  begin
    FOut.Lines.Add(t);
    FOut.SelStart := Length(FOut.Text);
  end;
  if FTask.Finished and (t = '') then
  begin
    FreeAndNil(FTask);
    ResetBtn;
  end;
end;

procedure TToolPages.TraceClick(Sender: TObject);
begin
  if Trim(ETrace.Text) = '' then
    Exit;
  if CTraceMode.ItemIndex = 1 then
    Run(tbMtr, MTrace, BTrace, Trim(ETrace.Text), '', '', 10)
  else
    Run(tbTrace, MTrace, BTrace, Trim(ETrace.Text), '', '');
end;

procedure TToolPages.DnsClick(Sender: TObject);
begin
  if Trim(EDnsName.Text) <> '' then
    Run(tbDns, MDns, BDns, Trim(EDnsName.Text), Trim(EDnsType.Text), Trim(EDnsServer.Text));
end;

procedure TToolPages.TlsClick(Sender: TObject);
begin
  if Trim(ETls.Text) <> '' then
    Run(tbTls, MTls, BTls, Trim(ETls.Text), '', '');
end;

procedure TToolPages.HttpClick(Sender: TObject);
begin
  if Trim(EHttp.Text) <> '' then
    Run(tbHttp, MHttp, BHttp, Trim(EHttp.Text), '', '');
end;

procedure TToolPages.WhoisClick(Sender: TObject);
begin
  if Trim(EWhois.Text) <> '' then
    Run(tbWhois, MWhois, BWhois, Trim(EWhois.Text), '', '');
end;

procedure TToolPages.PubIpClick(Sender: TObject);
begin
  Run(tbPublicIp, MWhois, BPubIp, '', '', '');
end;

procedure TToolPages.DiscClick(Sender: TObject);
begin
  AuditLog('discover', 'mdns+ssdp');
  Run(tbDiscover, MDisc, BDisc, '', '', '');
end;

procedure TToolPages.SnmpClick(Sender: TObject);
var
  blocked, h: string;
begin
  h := Trim(ESnmpHost.Text);
  if h = '' then
    Exit;
  if not CheckScope(Copy(h, 1, IfThen(Pos(':', h) > 0, Pos(':', h) - 1, Length(h))), Store.Settings, blocked) then
  begin
    MessageDlg(AppName, Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + LineEnding + LineEnding +
      _(ScopeNote), mtWarning, [mbOK], 0);
    Exit;
  end;
  AuditLog('snmp', h);
  Run(tbSnmp, MDisc, BSnmp, h, Trim(ESnmpComm.Text), '');
end;

procedure TToolPages.WatchTlsClick(Sender: TObject);
begin
  if Trim(ETls.Text) = '' then
  begin
    MessageDlg(AppName, _('Nhập máy / địa chỉ cần theo dõi trước.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  if Assigned(OnWatchExpiry) then
    OnWatchExpiry(False, Trim(ETls.Text));
end;

procedure TToolPages.WatchWhoisClick(Sender: TObject);
var
  t: string;
  i: Integer;
  dom: Boolean;
begin
  t := Trim(EWhois.Text);
  dom := (t <> '') and (Pos('.', t) > 0);
  for i := 1 to Length(t) do   // IP / AS không có ngày hết hạn đăng ký
    if not (t[i] in ['0'..'9', '.', ':']) then
      Break
    else if i = Length(t) then
      dom := False;
  if not dom then
  begin
    MessageDlg(AppName, _('Chỉ theo dõi được hạn của tên miền (VD congty.com) – địa chỉ IP / AS không có ngày hết hạn đăng ký.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  if Assigned(OnWatchExpiry) then
    OnWatchExpiry(True, t);
end;

procedure TToolPages.OpenWhois(Nav: TTnkSubNav; const Target: string);
begin
  Nav.ActivePage := PgWhois;
  EWhois.Text := Target;
  WhoisClick(nil);
end;

procedure TToolPages.OpenTls(Nav: TTnkSubNav; const Target: string);
begin
  Nav.ActivePage := PgTls;
  ETls.Text := Target;
  TlsClick(nil);
end;

procedure TToolPages.OpenTrace(Nav: TTnkSubNav; const Host: string);
begin
  Nav.ActivePage := PgTrace;
  ETrace.Text := Host;
end;

{ ---------- TMonitorPanel ---------- }

function MkBtn(AOwner: TComponent; P: TWinControl; const Cap, AIcon: string; K: TBtnKind; X: Integer;
  Ev: TNotifyEvent): TTnkButton;
begin
  Result := TTnkButton.Create(AOwner);
  Result.Parent := P;
  Result.Kind := K;
  Result.Icon := AIcon;
  Result.Caption := Cap;
  Result.Height := S(34);
  Result.FitWidth;
  Result.SetBounds(X, S(8), Result.Width, S(34));
  Result.OnClick := Ev;
end;

function MkLv(AOwner: TComponent; P: TWinControl; const Cols: array of string; const W: array of Integer): TListView;
var
  i: Integer;
  c: TListColumn;
begin
  Result := TListView.Create(AOwner);
  Result.Parent := P;
  Result.Align := alClient;
  Result.ViewStyle := vsReport;
  Result.ReadOnly := True;
  Result.RowSelect := True;
  Result.HideSelection := False;
  Result.BorderStyle := bsNone;
  Result.DoubleBuffered := True;
  for i := 0 to High(Cols) do
  begin
    c := Result.Columns.Add;
    c.Caption := Cols[i];
    c.Width := S(W[i]);
  end;
  WrapBox(Result);
end;

constructor TMonitorPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  bar, bar2: TPanel;
  b: TTnkButton;
  x: Integer;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  ETarget := TEdit.Create(Self);
  ETarget.Parent := bar;
  ETarget.SetBounds(S(14), S(11), S(300), S(28));
  ETarget.TextHint := _('192.168.1.1 · máy:cổng (TCP) · https://địa-chỉ-web');
  ETarget.Hint := _('Ping: tên máy / IP · Cổng TCP: máy:cổng, VD 192.168.1.10:3389 · Web: http(s)://…');
  ETarget.ShowHint := True;
  EName := TEdit.Create(Self);
  EName.Parent := bar;
  EName.SetBounds(ETarget.Left + ETarget.Width + S(8), S(11), S(180), S(28));
  EName.TextHint := _('Tên (tùy chọn)');
  SEvery := TTnkSpin.Create(Self);
  SEvery.Parent := bar;
  SEvery.MinValue := 10;
  SEvery.MaxValue := 3600;
  SEvery.Increment := 10;
  SEvery.Value := 60;
  SEvery.SetBounds(EName.Left + EName.Width + S(8), S(11), S(110), S(28));
  SEvery.Hint := _('Kiểm tra mỗi … giây');
  SEvery.ShowHint := True;
  b := MkBtn(Self, bar, _('Thêm'), 'plus', bkPrimary, SEvery.Left + SEvery.Width + S(10), @AddClick);
  b.Upper := True;
  bar2 := TPanel.Create(Self);
  bar2.Parent := Self;
  bar2.Align := alTop;
  bar2.Top := bar.Height + 1;
  bar2.Height := S(50);
  bar2.BevelOuter := bvNone;
  bar2.Color := clWhite;
  x := S(14);
  b := MkBtn(Self, bar2, _('Kiểm tra ngay'), 'refresh-cw', bkLight, x, @CheckClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar2, _('Tạm dừng / chạy'), 'square', bkLight, x, @ToggleClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar2, _('Xóa'), 'trash-2', bkLight, x, @DelClick);
  x := b.Left + b.Width + S(16);
  LblSum := TLabel.Create(Self);
  LblSum.Parent := bar2;
  LblSum.ShowAccelChar := False;
  LblSum.Font.Color := ClrMuted;
  LblSum.SetBounds(x, S(16), S(900), S(20));
  Lv := MkLv(Self, Self, [_('Tên'), _('Mục tiêu'), _('Loại'), _('Trạng thái'), _('Độ trễ'), _('Trễ trung bình'),
    _('Hoạt động'), _('Kiểm tra lúc'), _('Ghi chú')], [170, 240, 90, 110, 70, 120, 90, 110, 240]);
  Lv.OnCustomDrawSubItem := @LvDraw;
  FVer := -1;
end;

destructor TMonitorPanel.Destroy;
begin
  FreeAndNil(FCheck);
  inherited Destroy;
end;

procedure TMonitorPanel.RefreshList;
var
  i, up, down, selIdx: Integer;
  t: TMonTarget;
  it: TListItem;
  sel: string;
begin
  sel := '';
  if Lv.Selected <> nil then
    sel := TStringList(Lv.Selected.Data).Text;
  Lv.Items.BeginUpdate;
  try
    for i := 0 to Lv.Items.Count - 1 do
      TObject(Lv.Items[i].Data).Free;
    Lv.Items.Clear;
    up := 0;
    down := 0;
    selIdx := -1;
    Monitors.Lock;
    try
      for i := 0 to Monitors.Count - 1 do
      begin
        t := Monitors[i];
        it := Lv.Items.Add;
        it.Data := TStringList.Create;
        TStringList(it.Data).Text := t.Id;
        if TStringList(it.Data).Text = sel then
          selIdx := i;
        it.Caption := IfThen(t.Name <> '', t.Name, t.TargetText);
        it.SubItems.Add(t.TargetText);
        it.SubItems.Add(t.KindText);
        it.SubItems.Add(IfThen(t.Enabled, MonStateName(t.State), MonStateName(msPaused)));
        it.SubItems.Add(IfThen(t.LastMs >= 0, IntToStr(t.LastMs) + ' ms', '–'));
        it.SubItems.Add(IfThen(t.AvgMs >= 0, IntToStr(t.AvgMs) + ' ms', '–'));
        it.SubItems.Add(IfThen(t.Checks > 0, FormatFloat('0.0', t.UptimePct) + '%', '–'));
        it.SubItems.Add(IfThen(t.LastCheck > 0, FormatDateTime('hh:nn:ss', t.LastCheck), '–'));
        it.SubItems.Add(t.LastErr);
        if t.State = msUp then
          Inc(up)
        else if t.State = msDown then
          Inc(down);
      end;
    finally
      Monitors.Unlock;
    end;
    if selIdx >= 0 then
      Lv.Items[selIdx].Selected := True;
  finally
    Lv.Items.EndUpdate;
  end;
  if Lv.Items.Count = 0 then
    LblSum.Caption := _('Thêm máy chủ, router, camera, trang web… cần theo dõi. Mất kết nối sẽ có cảnh báo.')
  else
    LblSum.Caption := Format(_('%d mục · %d hoạt động · %d mất kết nối'), [Lv.Items.Count, up, down]) +
      ' · ' + Monitors.StatusText;
end;

procedure TMonitorPanel.AddTarget(const Target, AName: string);
var
  k: TMonKind;
  h, u: string;
  p: Word;
  t: TMonTarget;
begin
  if not ParseMonTarget(Target, k, h, p, u) then
  begin
    MessageDlg(AppName, _('Mục tiêu: tên máy / IP (ping), máy:cổng (TCP) hoặc http(s)://…'), mtWarning, [mbOK], 0);
    Exit;
  end;
  if MonitorLimitReached then
  begin
    ProLockedDlg(pfMonitors);
    Exit;
  end;
  t := TMonTarget.Create;
  t.Name := IfThen(Trim(AName) <> '', Trim(AName), Target);
  t.Host := h;
  t.Kind := k;
  t.Port := p;
  t.Url := u;
  t.Interval := SEvery.Value;
  t.Enabled := True;
  Monitors.Add(t);
  Monitors.Save;
  Monitors.Start;
  AuditLog('monitor-add', Target);
  RefreshList;
end;

procedure TMonitorPanel.AddClick(Sender: TObject);
begin
  if Trim(ETarget.Text) = '' then
    Exit;
  AddTarget(Trim(ETarget.Text), EName.Text);
  ETarget.Clear;
  EName.Clear;
end;

procedure TMonitorPanel.CheckClick(Sender: TObject);
var
  i: Integer;
begin
  if (FCheck <> nil) and not FCheck.Finished then
    Exit;
  FreeAndNil(FCheck);
  FCheck := TBgTask.Create(tbCheck);
  FCheck.Ids := TStringList.Create;
  if Lv.Selected <> nil then
    FCheck.Ids.Add(Trim(TStringList(Lv.Selected.Data).Text))
  else
  begin
    Monitors.Lock;
    try
      for i := 0 to Monitors.Count - 1 do
        FCheck.Ids.Add(Monitors[i].Id);
    finally
      Monitors.Unlock;
    end;
  end;
  FCheck.Start;
  LblSum.Caption := _('Đang kiểm tra…');
end;

procedure TMonitorPanel.ToggleClick(Sender: TObject);
var
  t: TMonTarget;
begin
  if Lv.Selected = nil then
    Exit;
  Monitors.Lock;
  try
    t := Monitors.Find(Trim(TStringList(Lv.Selected.Data).Text));
    if t <> nil then
    begin
      t.Enabled := not t.Enabled;
      t.NextDue := 0;
    end;
  finally
    Monitors.Unlock;
  end;
  Monitors.Save;
  RefreshList;
end;

procedure TMonitorPanel.DelClick(Sender: TObject);
begin
  if Lv.Selected = nil then
    Exit;
  if MessageDlg(AppName, Format(_('Xóa mục giám sát "%s"?'), [Lv.Selected.Caption]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  Monitors.Delete(Trim(TStringList(Lv.Selected.Data).Text));
  Monitors.Save;
  RefreshList;
end;

procedure TMonitorPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  if SubItem = 3 then
  begin
    Sender.Canvas.Font.Style := [fsBold];
    if Item.SubItems[2] = MonStateName(msUp) then
      Sender.Canvas.Font.Color := ClrOk
    else if Item.SubItems[2] = MonStateName(msDown) then
      Sender.Canvas.Font.Color := ClrDanger
    else
      Sender.Canvas.Font.Color := ClrMuted;
  end
  else if SubItem = 8 then
    Sender.Canvas.Font.Color := ClrMuted;
end;

procedure TMonitorPanel.Tick;
var
  ev: TMonEventArray;
  al: TAlertArray;
  i: Integer;
begin
  if (FCheck <> nil) and FCheck.Finished then
  begin
    FreeAndNil(FCheck);
    Monitors.Save;
    FVer := -1;
  end;
  // làm mới cả khi không có thay đổi (~15 giây) để dòng trạng thái giám sát luôn đúng giờ
  if (Monitors.Version <> FVer) or (GetTickCount64 - FSumAt > 15000) then
  begin
    FVer := Monitors.Version;
    FSumAt := GetTickCount64;
    RefreshList;
  end;
  ev := Monitors.TakeEvents;
  if Length(ev) = 0 then
    Exit;
  al := nil;
  for i := 0 to High(ev) do
    if ev[i].Up then
      AddAlert(al, akMonitorUp, 0, ev[i].Id, ev[i].Target, Format(_('%s đã hoạt động lại'), [ev[i].Name]), ev[i].Detail)
    else
      AddAlert(al, akMonitorDown, 2, ev[i].Id, ev[i].Target, Format(_('%s mất kết nối'), [ev[i].Name]), ev[i].Detail);
  Monitors.Save;
  if Assigned(OnAlerts) then
    OnAlerts(al, _('Giám sát'));
end;

{ ---------- TAuditPanel ---------- }

constructor TAuditPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  bar, bottom: TPanel;
  b: TTnkButton;
  sp: TSplitter;
  pk: TAuditPark;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  BtnRun := MkBtn(Self, bar, _('Kiểm tra bảo mật'), 'shield-check', bkPrimary, S(14), @RunClick);
  BtnRun.Upper := True;
  BtnRun.FitWidth;
  BtnRun.Hint := _('Kiểm tra chỉ đọc trên kết quả quét đang xem: dịch vụ cũ không mã hóa, quản trị từ xa mở, SMBv1, chứng chỉ…');
  BtnRun.ShowHint := True;
  b := MkBtn(Self, bar, _('Báo cáo HTML'), 'file-text', bkLight, BtnRun.Left + BtnRun.Width + S(6), @ReportClick);
  XActive := TCheckBox.Create(Self);
  XActive.Parent := bar;
  XActive.Caption := _('Thăm dò xác nhận');
  XActive.Hint := _('Gửi gói thăm dò vô hại để xác nhận (VD Redis không mật khẩu, SMBv1). Tắt = chỉ suy ra từ cổng / banner.');
  XActive.ShowHint := True;
  XActive.Checked := True;
  XActive.SetBounds(b.Left + b.Width + S(14), S(15), S(170), S(24));
  LblSum := TLabel.Create(Self);
  LblSum.Parent := bar;
  LblSum.ShowAccelChar := False;
  LblSum.Font.Name := UIFontHead;
  LblSum.Font.Style := [fsBold];
  LblSum.Font.Color := ClrInk;
  LblSum.SetBounds(XActive.Left + XActive.Width + S(12), S(16), S(600), S(20));
  LblSum.Caption := _('Quét mạng (có quét cổng) rồi bấm KIỂM TRA AN TOÀN. Không dò mật khẩu, không khai thác lỗ hổng.');
  LblSum.Font.Style := [];
  LblSum.Font.Color := ClrMuted;
  bottom := TPanel.Create(Self);
  bottom.Parent := Self;
  bottom.Align := alBottom;
  bottom.Height := S(130);
  bottom.BevelOuter := bvNone;
  bottom.Color := ClrBg;
  bottom.BorderSpacing.Around := S(8);
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  MDetail := TMemo.Create(Self);
  MDetail.Parent := bottom;
  MDetail.Align := alClient;
  MDetail.ReadOnly := True;
  MDetail.ScrollBars := ssAutoVertical;
  MDetail.WordWrap := True;
  MDetail.Color := clWhite;
  Lv := MkLv(Self, Self, [_('Mức'), _('Địa chỉ IP'), _('Cổng'), _('Vấn đề'), _('Xác nhận'), _('Cách khắc phục')],
    [110, 120, 60, 320, 110, 420]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
  pk := TAuditPark(SvcTake(PARK_AUDIT));
  if pk <> nil then
  begin
    // dựng lại cửa sổ: nhận lần kiểm tra đang chạy / kết quả đang xem
    FTask := pk.Task;
    pk.Task := nil;
    Findings := pk.Findings;
    FTarget := pk.Target;
    FWhen := pk.When;
    XActive.Checked := pk.Active;
    if FTask <> nil then
    begin
      BtnRun.Caption := _('Dừng');
      BtnRun.Icon := 'square';
      BtnRun.Kind := bkWarn;
      LblSum.Font.Style := [];
      LblSum.Font.Color := ClrMuted;
      LblSum.Caption := _('Đang kiểm tra…');
    end
    else if pk.Has then
      Fill;
    pk.Free;
  end;
end;

destructor TAuditPanel.Destroy;
var
  pk: TAuditPark;
begin
  if SvcRebuilding then
  begin
    pk := TAuditPark.Create;
    pk.Task := FTask;
    pk.Findings := Findings;
    pk.Target := FTarget;
    pk.When := FWhen;
    pk.Active := XActive.Checked;
    pk.Has := (Length(Findings) > 0) or (FWhen > 0);
    FTask := nil;
    SvcPark(PARK_AUDIT, pk);
  end;
  FreeAndNil(FTask);
  inherited Destroy;
end;

function TAuditPanel.Running: Boolean;
begin
  Result := FTask <> nil;
end;

procedure TAuditPanel.RunClick(Sender: TObject);
begin
  if FTask <> nil then
  begin
    FTask.Stop := True;
    Exit;
  end;
  Start;
end;

procedure TAuditPanel.Start;
var
  devs: TDeviceArray;
begin
  if (FTask <> nil) or not Assigned(GetDevs) then
    Exit;
  devs := GetDevs(FTarget);
  if Length(devs) = 0 then
  begin
    MessageDlg(AppName, _('Chưa có kết quả quét. Quét mạng (nên chọn Cổng phổ biến) rồi kiểm tra.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  FWhen := Now;
  AuditLog('audit', FTarget);
  FTask := TBgTask.Create(tbAudit);
  FTask.Devs := devs;
  FTask.Opt := DefaultAuditOptions;
  FTask.Opt.ActiveProbes := XActive.Checked;
  FTask.Start;
  BtnRun.Caption := _('Dừng');
  BtnRun.Icon := 'square';
  BtnRun.Kind := bkWarn;
  LblSum.Font.Style := [];
  LblSum.Font.Color := ClrMuted;
  LblSum.Caption := Format(_('Đang kiểm tra %d thiết bị…'), [Length(devs)]);
end;

procedure TAuditPanel.Tick;
var
  t: string;
  al: TAlertArray;
  i, hi: Integer;
begin
  if FTask = nil then
    Exit;
  t := FTask.Take;
  if (t <> '') and Assigned(OnStatus) then
    OnStatus(Copy(Trim(Copy(t, RPos(LineEnding, t) + 1, MaxInt)), 1, 160));
  if not FTask.Finished then
    Exit;
  Findings := FTask.Findings;
  SortFindings(Findings);
  FreeAndNil(FTask);
  BtnRun.Caption := _('Kiểm tra bảo mật');
  BtnRun.Icon := 'shield-check';
  BtnRun.Kind := bkPrimary;
  Fill;
  // phát hiện mức Cao → cảnh báo
  al := nil;
  hi := 0;
  for i := 0 to High(Findings) do
    if Findings[i].Severity = svHigh then
    begin
      Inc(hi);
      AddAlert(al, akSecurity, 2, Findings[i].Ip + ':' + IntToStr(Findings[i].Port), Findings[i].Ip,
        Findings[i].Title, Findings[i].Ip + IfThen(Findings[i].Port > 0, ':' + IntToStr(Findings[i].Port), ''));
    end;
  if (hi > 0) and Assigned(OnAlerts) then
    OnAlerts(al, _('Kiểm tra bảo mật') + ' ' + FTarget);
end;

procedure TAuditPanel.Fill;
var
  i, hi, med, lo: Integer;
  f: TFinding;
  it: TListItem;
  ips: TStringList;
  worst: Integer;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    hi := 0;
    med := 0;
    lo := 0;
    ips := TStringList.Create;
    ips.Sorted := True;
    ips.Duplicates := dupIgnore;
    try
      for i := 0 to High(Findings) do
      begin
        f := Findings[i];
        it := Lv.Items.Add;
        it.Data := Pointer(PtrInt(i));
        it.Caption := SeverityName(f.Severity);
        it.SubItems.Add(f.Ip);
        it.SubItems.Add(IfThen(f.Port > 0, IntToStr(f.Port), '–'));
        it.SubItems.Add(f.Title);
        it.SubItems.Add(IfThen(f.Verified, _('Đã xác nhận'), _('Nghi ngờ')));
        it.SubItems.Add(f.Fix);
        case f.Severity of
          svHigh: Inc(hi);
          svMedium: Inc(med);
          svLow: Inc(lo);
        end;
        ips.Add(f.Ip);
      end;
      worst := 100;
      for i := 0 to ips.Count - 1 do
        worst := Min(worst, DeviceScore(Findings, ips[i]));
    finally
      ips.Free;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  LblSum.Font.Style := [fsBold];
  LblSum.Font.Color := IfThen(hi > 0, ClrDanger, IfThen(med > 0, ClrWarn, ClrOk));
  if Length(Findings) = 0 then
    LblSum.Caption := _('Không phát hiện vấn đề nào trong các thiết bị đã quét.')
  else
    LblSum.Caption := Format(_('%d phát hiện · Cao %d · Trung bình %d · Thấp %d · thiết bị yếu nhất: %s'),
      [Length(Findings), hi, med, lo, GradeOf(worst)]);
  MDetail.Clear;
end;

procedure TAuditPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  f: TFinding;
begin
  if not Selected or (Item = nil) then
    Exit;
  f := Findings[PtrInt(Item.Data)];
  MDetail.Lines.Text := f.Title + ' – ' + f.Ip + IfThen(f.Port > 0, ':' + IntToStr(f.Port), '') +
    IfThen(f.Host <> '', ' (' + f.Host + ')', '') + LineEnding + f.Detail + LineEnding + LineEnding +
    _('Cách khắc phục') + ': ' + f.Fix;
end;

procedure TAuditPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  f: TFinding;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  if SubItem = 4 then
  begin
    f := Findings[PtrInt(Item.Data)];
    Sender.Canvas.Font.Color := IfThen(f.Verified, ClrInk, ClrMuted);
  end
  else if SubItem = 5 then
    Sender.Canvas.Font.Color := ClrMuted;
end;

procedure TAuditPanel.ReportClick(Sender: TObject);
var
  dlg: TSaveDialog;
  devs: TDeviceArray;
  t: string;
  o: TReportOpts;
begin
  if not Assigned(GetDevs) then
    Exit;
  devs := GetDevs(t);
  if Length(devs) = 0 then
    Exit;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Filter := 'HTML (*.html)|*.html';  {noi18n}
    dlg.DefaultExt := 'html';  {noi18n}
    dlg.FileName := 'tNetKit-' + _('an-toan') + '-' + FormatDateTime('yyyymmdd-hhnn', Now) + '.html';  {noi18n}
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    if not dlg.Execute then
      Exit;
    o := DefaultReportOpts;
    o.Title := _('Báo cáo kiểm tra bảo mật');
    o.Parts := RP_OVERVIEW or RP_SECURITY;
    WriteText(dlg.FileName, ReportHtml(BuildReport(o, t, IfThen(FWhen > 0, FWhen, Now), devs, nil, Findings, '')));
    OpenDocument(dlg.FileName);
  finally
    dlg.Free;
    FreeDevices(devs);
  end;
end;

{ ---------- tiện ích ---------- }

function AiSummary(const Devs: TDeviceArray; const Diff: TDiffArray; const F: TFindingArray; const Target: string;
  When: TDateTime): string;
var
  i: Integer;
  d: TDevice;
  k: TKnown;
  nm: string;
begin
  Result := '# ' + Format(_('Kết quả quét mạng %s lúc %s'), [Target, FormatDateTime('dd"/"mm"/"yyyy hh:nn', When)]) +
    LineEnding + LineEnding + '| IP | ' + _('Tên') + ' | MAC | ' + _('Nhà sản xuất') + ' | ' + _('Loại') + ' | ' +
    _('Cổng mở') + ' | ' + _('Trong kho') + ' |' + LineEnding + '|---|---|---|---|---|---|---|' + LineEnding;
  for i := 0 to High(Devs) do
  begin
    d := Devs[i];
    if not d.Alive then
      Continue;
    k := Store.FindKnown(DevKey(d));
    nm := d.DisplayName;
    if (k <> nil) and (k.Name <> '') then
      nm := k.Name;
    Result := Result + '| ' + d.IpText + IfThen(d.IsGateway, ' (router)', '') + ' | ' + nm + ' | ' + d.Mac + ' | ' +
      d.Vendor + ' | ' + KindName(d.Kind) + ' | ' + d.PortsText(30) + ' | ' + ApprText(k) + ' |' + LineEnding;
  end;
  if Length(Diff) > 0 then
  begin
    Result := Result + LineEnding + '## ' + _('Thay đổi so với lần quét trước') + LineEnding;
    for i := 0 to High(Diff) do
      Result := Result + '- ' + DiffKindName(Diff[i].Kind) + ': ' + Diff[i].Ip + ' ' + Diff[i].Name + ' ' +
        Diff[i].Detail + LineEnding;
  end;
  if Length(F) > 0 then
  begin
    Result := Result + LineEnding + '## ' + _('Phát hiện an toàn') + LineEnding;
    for i := 0 to High(F) do
      Result := Result + '- [' + SeverityName(F[i].Severity) + '] ' + F[i].Ip +
        IfThen(F[i].Port > 0, ':' + IntToStr(F[i].Port), '') + ' – ' + F[i].Title + '. ' + F[i].Detail + LineEnding;
  end;
  Result := Result + LineEnding + _('Hãy phân tích mạng này: thiết bị nào đáng ngờ, rủi ro nào cần xử lý trước, cách khắc phục cụ thể.') +
    LineEnding;
end;

end.
