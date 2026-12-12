{ tNetKit – Chẩn đoán mạng của máy này (lõi, không phụ thuộc LCL, không cần quyền quản trị).
  Theo phương pháp "từ dưới lên" của mô hình OSI (cách xử lý sự cố chuẩn trong giáo trình mạng – CompTIA Network+, Cisco):
    1 Card & cáp (Vật lý / Liên kết)  → 2 Địa chỉ IP (DHCP, APIPA, trùng IP, mặt nạ)  → 3 Gateway (router)
    → 4 DNS  → 5 Internet (TCP 443, trang đăng nhập Wi-Fi – captive portal, IP công cộng)
    → 6 Chất lượng (độ trễ / độ dao động – jitter / mất gói: mạng nội bộ so với Internet)
    → 7 Cấu hình (hồ sơ Public / Private, tường lửa, proxy, VPN, tuyến mặc định, MTU).
  Bước lỗi đầu tiên là nơi cần sửa; mỗi bước có giải thích dễ hiểu + cách xử lý + nút sửa (tnk_admin).
  Kết quả ghi dần vào TDocResult (có khóa) để giao diện vẽ từng bước khi đang chạy. }
unit tnk_doctor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net, tnk_host, tnk_report;

type
  TDocStatus = (dsWait, dsRun, dsOk, dsInfo, dsWarn, dsFail, dsSkip);
  TDocFix = (dfNone, dfRenew, dfFlushDns, dfDnsPublic, dfProfilePrivate, dfEnableNic, dfRestartNic, dfResetStack,
    dfOpenCaptive, dfDriver, dfNicPage);

  TDocStep = record
    Code, Title, Layer: string;
    Status: TDocStatus;
    Summary: string;
    Details, Advice: TStringArray;
    Fix: TDocFix;
    FixLabel, FixArg: string;
    Ms: Double;               // độ trễ đo được (sơ đồ đường đi); -1 không có
  end;

  TDocResult = record
    Steps: array[0..6] of TDocStep;
    Running: Boolean;
    When: TDateTime;
    AdapterName, Gateway, PublicIp, Verdict: string;
    AdapterIdx: Integer;
    VerdictStatus: TDocStatus;
  end;

  TDoctorJob = class(TThread)
  private
    FLock: TRTLCriticalSection;
    FRes: TDocResult;
    FOwnHost: Boolean;
  protected
    procedure Execute; override;
  public
    Host: THostInfo;          // nil → tự thu thập; bản demo truyền sẵn
    Online, Demo, Stop: Boolean;
    constructor Create(AHost: THostInfo; AOnline: Boolean; ADemo: Boolean = False);
    destructor Destroy; override;
    function Snapshot: TDocResult;
    function TakeHost: THostInfo;   // lấy ảnh chụp thông tin máy (giao diện giữ; job không giải phóng nữa)
  end;

function DocStatusText(S: TDocStatus): string;
function NewDocResult: TDocResult;
{ chạy đồng bộ (dòng lệnh / MCP) }
function RunDoctorSync(Online: Boolean; out H: THostInfo): TDocResult;
function DoctorText(const R: TDocResult): string;
function DoctorReport(const R: TDocResult; H: THostInfo): TReportDoc;
function DemoDoctor: TDocResult;

implementation

uses
  StrUtils, Math, tnk_sys, tnk_i18n, tnk_sock, tnk_dns, tnk_webtools, tnk_oui;

const
  TEST_NAME = 'example.com';  {noi18n}
  CAPTIVE_URL = 'http://connectivitycheck.gstatic.com/generate_204';  {noi18n}

function DocStatusText(S: TDocStatus): string;
begin
  case S of
    dsWait: Result := _('Chờ');
    dsRun: Result := _('Đang kiểm tra…');
    dsOk: Result := _('Tốt');
    dsInfo: Result := _('Thông tin');
    dsWarn: Result := _('Cần chú ý');
    dsFail: Result := _('Lỗi');
  else
    Result := _('Bỏ qua');
  end;
end;

function NewDocResult: TDocResult;
const
  CODES: array[0..6] of string = ('link', 'ip', 'gateway', 'dns', 'internet', 'quality', 'config');  {noi18n}
var
  i: Integer;
begin
  Result := Default(TDocResult);
  Result.AdapterIdx := -1;
  for i := 0 to 6 do
  begin
    Result.Steps[i].Code := CODES[i];
    Result.Steps[i].Status := dsWait;
    Result.Steps[i].Ms := -1;
  end;
  Result.Steps[0].Title := _('Card mạng & cáp');
  Result.Steps[0].Layer := _('Lớp 1–2 · Vật lý / Liên kết');
  Result.Steps[1].Title := _('Địa chỉ IP');
  Result.Steps[1].Layer := _('Lớp 3 · Địa chỉ');
  Result.Steps[2].Title := _('Gateway (router)');
  Result.Steps[2].Layer := _('Lớp 3 · Mạng nội bộ');
  Result.Steps[3].Title := 'DNS';  {noi18n}
  Result.Steps[3].Layer := _('Lớp 7 · Phân giải tên');
  Result.Steps[4].Title := 'Internet';  {noi18n}
  Result.Steps[4].Layer := _('Lớp 3–7 · Ra ngoài');
  Result.Steps[5].Title := _('Chất lượng đường truyền');
  Result.Steps[5].Layer := _('Độ trễ · dao động · mất gói');
  Result.Steps[6].Title := _('Cấu hình máy');
  Result.Steps[6].Layer := _('Hồ sơ mạng · tường lửa · proxy · VPN');
end;

procedure AddS(var A: TStringArray; const S: string);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

{ ---------- đo đạc ---------- }

type
  TReach = record
    Sent, Got: Integer;
    Avg, Jitter, MinMs, MaxMs: Double;
    ViaTcp: Boolean;
  end;

function Loss(const R: TReach): Double;
begin
  if R.Sent = 0 then
    Result := 100
  else
    Result := 100 * (R.Sent - R.Got) / R.Sent;
end;

{ ping N lần; hệ thống không cho ICMP (Linux không có ping_group_range) → đo bắt tay TCP tới các cổng thường mở }
function Measure(Ip: TIPv4; N: Integer; Stop: PBoolean): TReach;
const
  TCP_PORTS: array[0..3] of Word = (443, 80, 53, 22);
var
  i, ms, ttl, r, k, last: Integer;
  sum, jsum: Double;
  st: TPortState;
  port: Word;
begin
  Result := Default(TReach);
  Result.MinMs := 1e9;
  sum := 0;
  jsum := 0;
  last := -1;
  port := 0;
  for i := 1 to N do
  begin
    if (Stop <> nil) and Stop^ then
      Break;
    r := -1;
    if not Result.ViaTcp then
      r := IcmpPing(Ip, 1000, ms, ttl);
    if r < 0 then
    begin
      Result.ViaTcp := True;
      if port = 0 then
        for k := 0 to High(TCP_PORTS) do
        begin
          st := TcpProbe(Ip, TCP_PORTS[k], 800, ms);
          if st in [psOpen, psClosed] then
          begin
            port := TCP_PORTS[k];
            Break;
          end;
        end;
      if port = 0 then
      begin
        Inc(Result.Sent);
        Continue;
      end;
      st := TcpProbe(Ip, port, 1000, ms);
      r := Ord(st in [psOpen, psClosed]);
    end;
    Inc(Result.Sent);
    if r = 1 then
    begin
      Inc(Result.Got);
      sum := sum + ms;
      Result.MinMs := Min(Result.MinMs, ms);
      Result.MaxMs := Max(Result.MaxMs, ms);
      if last >= 0 then
        jsum := jsum + Abs(ms - last);
      last := ms;
    end;
    if i < N then
      Sleep(150);
  end;
  if Result.Got > 0 then
  begin
    Result.Avg := sum / Result.Got;
    if Result.Got > 1 then
      Result.Jitter := jsum / (Result.Got - 1);
  end
  else
    Result.MinMs := 0;
end;

function MsText(V: Double): string;
begin
  if V < 1 then
    Result := '< 1 ms'  {noi18n}
  else
    Result := FormatFloat('0', V) + ' ms';  {noi18n}
end;

function ReachText(const R: TReach): string;
begin
  if R.Got = 0 then
    Result := _('không trả lời')
  else
    Result := Format(_('trung bình %s · dao động %s · mất %s%%'), [MsText(R.Avg), MsText(R.Jitter),
      FormatFloat('0', Loss(R))]);
  if R.ViaTcp then
    Result := Result + ' ' + _('(đo bằng kết nối TCP)');
end;

function DnsTime(const Server: string; out Ms: Integer; out Err: string; out Replied: Boolean): Boolean;
var
  recs: TDnsRecords;
  t0: QWord;
begin
  t0 := GetTickCount64;
  Replied := DnsQuery(TEST_NAME, 1, Server, 2000, recs, Err);
  Result := Replied and (Length(recs) > 0);
  Ms := GetTickCount64 - t0;
  if not Result and (Err = '') then
    Err := _('không có trả lời');
end;

{ ---------- TDoctorJob ---------- }

constructor TDoctorJob.Create(AHost: THostInfo; AOnline: Boolean; ADemo: Boolean);
begin
  InitCriticalSection(FLock);
  Host := AHost;
  FOwnHost := AHost = nil;
  Online := AOnline;
  Demo := ADemo;
  FRes := NewDocResult;
  FRes.Running := True;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TDoctorJob.Destroy;
begin
  if FOwnHost then
    Host.Free;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

function TDoctorJob.Snapshot: TDocResult;
begin
  EnterCriticalSection(FLock);
  try
    Result := FRes;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TDoctorJob.TakeHost: THostInfo;
begin
  Result := nil;
  if Finished then
  begin
    Result := Host;
    FOwnHost := False;
  end;
end;

procedure RunSteps(H: THostInfo; Online: Boolean; var R: TDocResult; Lock: PRTLCriticalSection; Stop: PBoolean); forward;

procedure TDoctorJob.Execute;
var
  d: TDocResult;
begin
  try
    if Demo then
    begin
      Sleep(600);
      d := DemoDoctor;
      EnterCriticalSection(FLock);
      FRes := d;
      LeaveCriticalSection(FLock);
      Exit;
    end;
    if Host = nil then
    begin
      EnterCriticalSection(FLock);
      FRes.Steps[0].Status := dsRun;
      LeaveCriticalSection(FLock);
      Host := CollectHost;
    end;
    RunSteps(Host, Online, FRes, @FLock, @Stop);
  except
    on E: Exception do
    begin
      EnterCriticalSection(FLock);
      FRes.Verdict := _('Lỗi: ') + E.Message;
      FRes.VerdictStatus := dsFail;
      LeaveCriticalSection(FLock);
    end;
  end;
  EnterCriticalSection(FLock);
  FRes.Running := False;
  LeaveCriticalSection(FLock);
end;

{ ---------- các bước ---------- }

type
  TCtx = class
    H: THostInfo;
    A: THostAdapter;
    Online: Boolean;
    Lock: PRTLCriticalSection;
    Stop: PBoolean;
    Res: ^TDocResult;
    St: TDocStep;
    Ip, Gw: TIPv4;
    Prefix: Integer;
    GwR, NetR: TReach;
    GwOk, DnsOk, NetOk: Boolean;
    procedure Start(I: Integer);
    procedure Done(I: Integer);
    procedure Worse(S: TDocStatus);
    procedure Det(const S: string);
    procedure Adv(const S: string);
    procedure SetFix(F: TDocFix; const Lbl: string; const Arg: string = '');
    function Stopped: Boolean;
    procedure SkipFrom(From: Integer; const Why: string);
  end;

procedure TCtx.Start(I: Integer);
begin
  EnterCriticalSection(Lock^);
  Res^.Steps[I].Status := dsRun;
  St := Res^.Steps[I];
  LeaveCriticalSection(Lock^);
  St.Details := nil;
  St.Advice := nil;
  St.Fix := dfNone;
  St.FixLabel := '';
  St.FixArg := '';
  St.Summary := '';
  St.Status := dsOk;
end;

procedure TCtx.Done(I: Integer);
begin
  EnterCriticalSection(Lock^);
  Res^.Steps[I] := St;
  LeaveCriticalSection(Lock^);
end;

procedure TCtx.Worse(S: TDocStatus);
begin
  if Ord(S) > Ord(St.Status) then
    St.Status := S;
end;

procedure TCtx.Det(const S: string);
begin
  AddS(St.Details, S);
end;

procedure TCtx.Adv(const S: string);
begin
  AddS(St.Advice, S);
end;

procedure TCtx.SetFix(F: TDocFix; const Lbl: string; const Arg: string);
begin
  if St.Fix = dfNone then
  begin
    St.Fix := F;
    St.FixLabel := Lbl;
    St.FixArg := Arg;
  end;
end;

function TCtx.Stopped: Boolean;
begin
  Result := (Stop <> nil) and Stop^;
end;

procedure TCtx.SkipFrom(From: Integer; const Why: string);
var
  k: Integer;
begin
  EnterCriticalSection(Lock^);
  for k := From to 5 do
    if Res^.Steps[k].Status in [dsWait, dsRun] then
    begin
      Res^.Steps[k].Status := dsSkip;
      Res^.Steps[k].Summary := Why;
    end;
  LeaveCriticalSection(Lock^);
end;

{ 1. Card & cáp }
procedure StepLink(C: TCtx);
var
  i, nUp: Integer;
  b, a: THostAdapter;
begin
  C.Start(0);
  a := C.A;
  nUp := 0;
  for i := 0 to High(C.H.Adapters) do
  begin
    b := C.H.Adapters[i];
    if (b.State = asUp) and (b.Kind in [akEthernet, akWifi, akCellular]) then
      Inc(nUp);
    if b.Problem > 0 then
    begin
      if b.Kind in [akEthernet, akWifi] then
        C.Worse(dsFail)
      else
        C.Worse(dsWarn);
      C.Det(b.Name + ': ' + ProblemText(b.Problem));
      C.Adv(ProblemFix(b.Problem));
      if b.Problem = 22 then
        C.SetFix(dfEnableNic, _('Bật card'), b.Name)
      else
        C.SetFix(dfDriver, _('Mở trang Driver'), b.Name);
    end;
  end;
  if a = nil then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Không có card mạng nào đang kết nối.');
    if nUp = 0 then
    begin
      C.Adv(_('Cáp mạng: kiểm tra đầu cắm, đèn ở cổng mạng của máy và của switch / router; thử dây hoặc cổng khác.'));
      C.Adv(_('Wi-Fi: bật Wi-Fi (phím tắt / chế độ máy bay), chọn đúng mạng và nhập lại mật khẩu.'));
    end;
    for i := 0 to High(C.H.Adapters) do
      if (C.H.Adapters[i].State = asDisabled) and (C.H.Adapters[i].Kind in [akEthernet, akWifi]) then
      begin
        C.Det(Format(_('Card "%s" đang bị tắt.'), [C.H.Adapters[i].Name]));
        C.SetFix(dfEnableNic, _('Bật card'), C.H.Adapters[i].Name);
      end;
    C.Done(0);
    Exit;
  end;
  C.Res^.AdapterName := a.Name;
  C.Res^.AdapterIdx := a.Index;
  C.Det(Format(_('Card đang dùng: %s (%s)'), [a.Name, a.KindText]) + IfThen(a.Desc <> '', ' – ' + a.Desc, ''));
  if a.Kind = akWifi then
  begin
    if a.Ssid <> '' then
      C.Det(Format(_('Wi-Fi "%s" · tín hiệu %d%% · kênh %d (%s) · %s · %s'), [a.Ssid, a.Signal, a.Channel,
        WifiBand(a.Channel), a.WifiStd, a.WifiAuth]));
    if (a.Signal >= 0) and (a.Signal < 40) then
    begin
      C.Worse(dsWarn);
      C.St.Summary := Format(_('Sóng Wi-Fi yếu (%d%%).'), [a.Signal]);
      C.Adv(_('Lại gần điểm phát Wi-Fi hơn, bỏ vật cản (tường bê tông, tủ kim loại) hoặc thêm điểm phát / Mesh.'));
    end
    else if (a.Signal >= 0) and (a.Signal < 60) then
    begin
      C.Worse(dsInfo);
      C.St.Summary := Format(_('Sóng Wi-Fi trung bình (%d%%).'), [a.Signal]);
    end;
    if (a.Channel > 0) and (a.Channel <= 14) then
      C.Adv(_('Đang dùng băng tần 2.4 GHz (dễ nhiễu, chậm hơn) – nếu router hỗ trợ, ưu tiên mạng 5 GHz.'));
    if (a.WifiAuth = 'WEP') or (Pos(_('Mở'), a.WifiAuth) = 1) or (Pos('WPA-', a.WifiAuth) = 1) then  {noi18n}
    begin
      C.Worse(dsWarn);
      C.Adv(_('Bảo mật Wi-Fi yếu / không mã hóa – đổi router sang WPA2-AES hoặc WPA3.'));
    end;
  end
  else if a.SpeedBps > 0 then
  begin
    C.Det(_('Tốc độ liên kết: ') + SpeedText(a.SpeedBps) + IfThen(a.Duplex = 1, ' · ' + _('song công (full duplex)'),
      IfThen(a.Duplex = 0, ' · ' + _('bán song công (half duplex)'), '')));
    if (a.Kind = akEthernet) and (a.SpeedBps <= 10000000) then
    begin
      C.Worse(dsWarn);
      C.St.Summary := _('Cáp chỉ chạy 10 Mbps.');
      C.Adv(_('Thay dây Cat5e / Cat6, kiểm tra đầu bấm; thử cổng switch khác.'));
    end
    else if (a.Kind = akEthernet) and (a.SpeedBps <= 100000000) then
    begin
      C.Worse(dsInfo);
      C.St.Summary := _('Cáp chạy 100 Mbps (chưa đạt 1 Gbps).');
      C.Adv(_('Nếu switch / router hỗ trợ 1 Gbps: dây có thể chỉ nối 4 sợi hoặc đầu bấm lỗi – thay dây Cat5e / Cat6.'));
    end;
    if a.Duplex = 0 then
    begin
      C.Worse(dsWarn);
      C.Adv(_('Bán song công thường do lệch cấu hình tốc độ – đặt "Tốc độ & song công" về Tự động ở cả hai đầu.'));
    end;
  end;
  if (a.RxErr + a.TxErr > 1000) then
  begin
    C.Worse(dsWarn);
    C.Det(Format(_('Gói lỗi: nhận %d · gửi %d (từ lúc khởi động)'), [a.RxErr, a.TxErr]));
    C.Adv(_('Nhiều gói lỗi: thường do dây / đầu bấm hỏng, nhiễu điện từ hoặc cổng switch lỗi.'));
  end;
  if C.St.Summary = '' then
    if C.St.Status = dsOk then
      C.St.Summary := Format(_('%s đang kết nối bình thường.'), [a.Name])
    else
      C.St.Summary := _('Có vấn đề với card mạng.');
  C.Done(0);
end;

{ 2. Địa chỉ IP }
procedure StepIp(C: TCtx);
var
  a: THostAdapter;
  m: TIPv4;
begin
  C.Start(1);
  a := C.A;
  if not a.FirstIp4(C.Ip, C.Prefix) then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Card chưa có địa chỉ IPv4.');
    C.Adv(_('Kiểm tra router / máy chủ DHCP còn hoạt động; thử xin lại IP.'));
    C.SetFix(dfRenew, _('Xin lại IP'), a.Name);
    C.Done(1);
    Exit;
  end;
  C.Det(Format(_('IPv4: %s/%d · %s'), [IpToStr(C.Ip), C.Prefix, IfThen(a.Dhcp = 1, _('tự động (DHCP)'),
    IfThen(a.Dhcp = 0, _('đặt tĩnh'), ''))]));
  if a.DhcpServer <> '' then
    C.Det(_('Máy chủ DHCP: ') + a.DhcpServer + IfThen(a.LeaseExpires <> '', ' · ' + _('hết hạn thuê ') + a.LeaseExpires, ''));
  if Length(a.Ipv6) > 0 then
    C.Det('IPv6: ' + a.Ipv6[0]);  {noi18n}
  if (C.Ip shr 16) = $A9FE then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Địa chỉ 169.254.x.x (APIPA) – không nhận được IP từ DHCP.');
    C.Adv(_('Router / máy chủ DHCP không trả lời hoặc đã hết địa chỉ cấp phát; kiểm tra dây và router, rồi xin lại IP.'));
    C.SetFix(dfRenew, _('Xin lại IP'), a.Name);
  end
  else if SameText(a.Ip4State, 'Duplicate') then  {noi18n}
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Trùng địa chỉ IP với một máy khác trong mạng.');
    C.Adv(_('Đổi sang IP tự động (DHCP) hoặc chọn IP tĩnh khác (dùng nút "Kiểm tra IP trùng" trong hộp Đặt IP).'));
    C.SetFix(dfNicPage, _('Cấu hình IP…'), a.Name);
  end
  else if (C.Prefix < 8) or (C.Prefix > 30) then
  begin
    C.Worse(dsWarn);
    C.St.Summary := Format(_('Mặt nạ mạng bất thường (/%d).'), [C.Prefix]);
    C.Adv(_('Mạng văn phòng thường dùng /24 (255.255.255.0).'));
  end;
  if (Length(a.Gateways) > 0) and StrToIp(a.Gateways[0], C.Gw) then
  begin
    m := PrefixToMask(C.Prefix);
    if (C.Gw and m) <> (C.Ip and m) then
    begin
      C.Worse(dsFail);
      C.St.Summary := _('Gateway không cùng mạng con với địa chỉ IP.');
      C.Adv(_('Sai mặt nạ mạng hoặc sai gateway khi đặt IP tĩnh – sửa lại cấu hình IP.'));
      C.SetFix(dfNicPage, _('Cấu hình IP…'), a.Name);
    end;
  end;
  if C.St.Summary = '' then
    C.St.Summary := Format(_('%s/%d – hợp lệ.'), [IpToStr(C.Ip), C.Prefix]);
  C.Done(1);
end;
{ 3. Gateway }
procedure StepGateway(C: TCtx);
var
  a: THostAdapter;
  mac: string;
  sl: TStringList;
begin
  C.Start(2);
  a := C.A;
  if C.Gw = 0 then
    if (Length(a.Gateways) = 0) or not StrToIp(a.Gateways[0], C.Gw) then
      C.Gw := 0;
  if C.Gw = 0 then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Không có gateway (cổng mặc định) – máy không ra được mạng ngoài.');
    C.Adv(_('IP tĩnh: điền gateway (thường là địa chỉ của router, VD .1). DHCP: router không cấp gateway – kiểm tra router.'));
    C.SetFix(dfNicPage, _('Cấu hình IP…'), a.Name);
    C.Done(2);
    Exit;
  end;
  C.Res^.Gateway := IpToStr(C.Gw);
  C.GwR := Measure(C.Gw, 4, C.Stop);
  C.St.Ms := IfThen(C.GwR.Got > 0, C.GwR.Avg, -1.0);
  {$IFDEF WINDOWS}
  mac := ArpLookup(C.Gw);
  {$ELSE}
  sl := TStringList.Create;
  try
    ReadArpTable(sl);
    mac := sl.Values[IpToStr(C.Gw)];
  finally
    sl.Free;
  end;
  {$ENDIF}
  C.Det(Format(_('Gateway %s: %s'), [IpToStr(C.Gw), ReachText(C.GwR)]));
  if mac <> '' then
    C.Det('MAC: ' + mac + '  ' + VendorOf(mac));  {noi18n}
  C.GwOk := (C.GwR.Got > 0) or (mac <> '');
  if C.GwR.Got = 0 then
  begin
    if mac <> '' then
    begin
      C.Worse(dsInfo);
      C.St.Summary := _('Router có mặt (ARP) nhưng chặn ping – bình thường với nhiều router.');
    end
    else
    begin
      C.Worse(dsFail);
      C.St.Summary := _('Không liên lạc được với router.');
      C.Adv(_('Kiểm tra router còn bật, dây nối từ máy / switch tới router; khởi động lại router nếu cần.'));
      C.Adv(_('Wi-Fi: có thể đang nối vào mạng khách cách ly (client isolation).'));
    end;
  end
  else if Loss(C.GwR) > 0 then
  begin
    C.Worse(dsWarn);
    C.St.Summary := Format(_('Mất %s%% gói tới router – mạng nội bộ không ổn định.'), [FormatFloat('0', Loss(C.GwR))]);
  end
  else
    C.St.Summary := Format(_('Router %s trả lời (%s).'), [IpToStr(C.Gw), MsText(C.GwR.Avg)]);
  C.Done(2);
end;

{ 4. DNS }
procedure StepDns(C: TCtx);
var
  a: THostAdapter;
  servers: TStringArray;
  i, ms, okN, nxN: Integer;
  err: string;
  pubOk, rep: Boolean;
begin
  C.Start(3);
  nxN := 0;
  a := C.A;
  servers := a.Dns;
  if Length(servers) = 0 then
    servers := SystemDnsServers;
  okN := 0;
  if Length(servers) = 0 then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Chưa có máy chủ DNS – không mở được trang web theo tên.');
    C.Adv(_('Đặt DNS tự động (DHCP) hoặc nhập DNS công cộng như 1.1.1.1 / 8.8.8.8.'));
    C.SetFix(dfDnsPublic, _('Dùng DNS 1.1.1.1'), a.Name);
    C.Done(3);
    Exit;
  end;
  for i := 0 to Min(High(servers), 3) do
  begin
    if C.Stopped then
      Break;
    if Pos(':', servers[i]) > 0 then
    begin
      C.Det(servers[i] + ' – IPv6 (bỏ qua)');  {noi18n}
      Continue;
    end;
    if DnsTime(servers[i], ms, err, rep) then
    begin
      Inc(okN);
      C.Det(Format(_('%s trả lời %s'), [servers[i], MsText(ms)]));
      if (C.St.Ms < 0) or (ms < C.St.Ms) then
        C.St.Ms := ms;
      if ms > 300 then
        C.Worse(dsWarn);
    end
    else if rep then
    begin
      Inc(nxN);
      C.Det(Format(_('%s có trả lời nhưng báo lỗi: %s'), [servers[i], err]));
    end
    else
      C.Det(Format(_('%s KHÔNG trả lời (%s)'), [servers[i], err]));
  end;
  C.DnsOk := okN > 0;
  if okN = 0 then
  begin
    pubOk := C.Online and DnsTime('1.1.1.1', ms, err, rep);  {noi18n}
    if nxN > 0 then
    begin
      C.Worse(dsFail);
      C.St.Summary := _('Máy chủ DNS có trả lời nhưng không phân giải được tên miền.');
      C.Adv(_('DNS có thể đang lọc / chặn tên miền, hoặc máy chủ DNS lỗi – thử đổi sang DNS công cộng 1.1.1.1.'));
      C.SetFix(dfDnsPublic, _('Dùng DNS 1.1.1.1'), a.Name);
    end
    else if pubOk then
    begin
      C.Worse(dsFail);
      C.St.Summary := _('DNS đang dùng không trả lời, nhưng DNS công cộng (1.1.1.1) vẫn chạy.');
      C.Adv(_('Đổi DNS sang 1.1.1.1 / 8.8.8.8, hoặc khởi động lại router (nếu router làm DNS).'));
      C.SetFix(dfDnsPublic, _('Dùng DNS 1.1.1.1'), a.Name);
      C.DnsOk := False;
    end
    else
    begin
      C.Worse(dsFail);
      C.St.Summary := _('Không máy chủ DNS nào trả lời.');
      C.Adv(_('Thường do mất Internet hoặc tường lửa chặn cổng 53 – xem bước Internet.'));
      C.SetFix(dfFlushDns, _('Xóa bộ nhớ đệm DNS'));
    end;
  end
  else if okN < Length(servers) then
  begin
    C.Worse(dsWarn);
    C.St.Summary := Format(_('%d/%d máy chủ DNS trả lời.'), [okN, Length(servers)]);
    C.Adv(_('Bỏ máy chủ DNS không trả lời khỏi cấu hình để tránh chậm khi phân giải tên.'));
  end
  else if C.St.Status = dsWarn then
    C.St.Summary := _('DNS trả lời chậm (trên 300 ms).')
  else
    C.St.Summary := Format(_('DNS hoạt động (%s).'), [MsText(C.St.Ms)]);
  C.Done(3);
end;

{ 5. Internet }
procedure StepInternet(C: TCtx);
const
  TARGETS: array[0..1] of string = ('1.1.1.1', '8.8.8.8');  {noi18n}
var
  i, ms, okN, best: Integer;
  v: TIPv4;
  outp, code, redir, pub, err: string;
begin
  C.Start(4);
  if not C.Online then
  begin
    C.St.Status := dsSkip;
    C.St.Summary := _('Bỏ qua (chỉ kiểm tra mạng nội bộ).');
    C.Done(4);
    Exit;
  end;
  okN := 0;
  best := MaxInt;
  for i := 0 to High(TARGETS) do
  begin
    StrToIp(TARGETS[i], v);
    if TcpProbe(v, 443, 2500, ms) in [psOpen, psClosed] then
    begin
      Inc(okN);
      best := Min(best, ms);
      C.Det(Format(_('Kết nối TCP %s:443 – %s'), [TARGETS[i], MsText(ms)]));
    end
    else
      C.Det(Format(_('Kết nối TCP %s:443 – không được'), [TARGETS[i]]));
  end;
  if okN > 0 then
    C.St.Ms := best;
  // trang đăng nhập Wi-Fi (captive portal): máy chủ phải trả 204, nhận 200 / 30x = bị chặn lại
  if (CurlExe <> '') and (RunCapture(CurlExe, ['-s', '-o', {$IFDEF WINDOWS}'NUL'{$ELSE}'/dev/null'{$ENDIF}, '-m', '6', '-w', '%{http_code} %{redirect_url}',  {noi18n}
    CAPTIVE_URL], outp, 9000) = 0) then
  begin
    code := Trim(ExtractDelimited(1, Trim(outp), [' ']));
    redir := Trim(Copy(Trim(outp), Length(code) + 2, MaxInt));
    if code = '204' then  {noi18n}
      C.Det(_('Kiểm tra trang đăng nhập Wi-Fi: không có (204).'))
    else if (code <> '') and (code <> '000') then  {noi18n}
    begin
      C.Worse(dsWarn);
      C.St.Summary := _('Mạng yêu cầu đăng nhập (captive portal) – mở trình duyệt để đăng nhập.');
      C.Det(Format(_('Trả về mã %s %s'), [code, redir]));
      C.SetFix(dfOpenCaptive, _('Mở trang đăng nhập'), IfThen(redir <> '', redir, 'http://neverssl.com'));  {noi18n}
    end;
  end;
  if PublicIp(pub, err) then
  begin
    C.Res^.PublicIp := pub;
    C.Det(_('IP công cộng: ') + pub);
  end;
  C.NetOk := (okN > 0) or (C.Res^.PublicIp <> '');
  if not C.NetOk then
  begin
    C.Worse(dsFail);
    C.St.Summary := _('Không ra được Internet.');
    if C.GwOk then
    begin
      C.Adv(_('Router trả lời nhưng không ra Internet: kiểm tra đèn WAN / Internet trên modem, cáp quang, khởi động lại modem.'));
      C.Adv(_('Vẫn lỗi: gọi tổng đài nhà mạng, cung cấp kết quả chẩn đoán này (Xuất báo cáo).'));
    end
    else
      C.Adv(_('Sửa các bước trước (card, IP, router) trước.'));
    if (C.H.Proxy <> '') or (C.H.ProxyPac <> '') then
      C.Adv(_('Máy đang dùng proxy – trình duyệt có thể vẫn vào được qua proxy dù kết nối trực tiếp bị chặn.'));
  end
  else if C.St.Summary = '' then
    C.St.Summary := _('Ra Internet bình thường.') + IfThen(C.Res^.PublicIp <> '', ' IP ' + C.Res^.PublicIp, '');  {noi18n}
  C.Done(4);
end;

{ 6. Chất lượng: so sánh router (mạng nội bộ) với Internet → xác định lỗi ở đâu }
procedure StepQuality(C: TCtx);
var
  v: TIPv4;
  lanBad, netBad: Boolean;
  wifi: Boolean;
begin
  C.Start(5);
  if (C.Gw = 0) or not C.GwOk then
  begin
    C.St.Status := dsSkip;
    C.St.Summary := _('Bỏ qua (không liên lạc được router).');
    C.Done(5);
    Exit;
  end;
  wifi := C.A.Kind = akWifi;
  C.GwR := Measure(C.Gw, 10, C.Stop);
  C.Det(_('Tới router: ') + ReachText(C.GwR));
  if C.Online and C.NetOk then
  begin
    StrToIp('1.1.1.1', v);  {noi18n}
    C.NetR := Measure(v, 10, C.Stop);
    C.Det(_('Tới Internet (1.1.1.1): ') + ReachText(C.NetR));
  end;
  lanBad := (C.GwR.Got > 0) and ((Loss(C.GwR) >= 2) or (C.GwR.Avg > IfThen(wifi, 40, 10)) or (C.GwR.Jitter > IfThen(wifi, 30, 10)));
  netBad := (C.NetR.Got > 0) and ((Loss(C.NetR) >= 2) or (C.NetR.Avg > 150) or (C.NetR.Jitter > 40));
  if lanBad then
  begin
    C.Worse(dsWarn);
    C.St.Summary := _('Mạng NỘI BỘ chậm / chập chờn (giữa máy và router).');
    if wifi then
      C.Adv(_('Wi-Fi: sóng yếu, nhiễu kênh hoặc quá nhiều thiết bị – đổi kênh / băng 5 GHz, thêm điểm phát.'))
    else
      C.Adv(_('Có dây: kiểm tra dây, switch quá tải hoặc có vòng lặp mạng (loop).'));
  end
  else if netBad then
  begin
    C.Worse(dsWarn);
    C.St.Summary := _('Mạng nội bộ tốt, đường INTERNET chậm / mất gói – thường do nhà mạng hoặc băng thông đã dùng hết.');
    C.Adv(_('Kiểm tra có máy nào đang tải nặng (camera, sao lưu, cập nhật); nếu kéo dài, báo nhà mạng kèm báo cáo này.'));
  end
  else
    C.St.Summary := _('Độ trễ và mất gói ở mức tốt.');
  if C.NetR.Got > 0 then
    C.St.Ms := C.NetR.Avg
  else
    C.St.Ms := C.GwR.Avg;
  C.Done(5);
end;
{ 7. Cấu hình máy }
procedure StepConfig(C: TCtx);
var
  a, b: THostAdapter;
  i, nDef: Integer;
  off: string;
  vpnUp: Boolean;
begin
  C.Start(6);
  a := C.A;
  // hồ sơ mạng Windows
  if (a <> nil) and SameText(a.Profile, 'Public') then  {noi18n}
  begin
    C.Worse(dsWarn);
    C.St.Summary := _('Mạng đang ở chế độ Công cộng (Public) – Windows chặn dò tìm máy khác và chia sẻ tệp / máy in.');
    C.Adv(_('Mạng văn phòng / gia đình đáng tin: chuyển sang Riêng tư (Private). Wi-Fi quán cà phê, sân bay: giữ Public.'));
    C.SetFix(dfProfilePrivate, _('Chuyển sang Riêng tư'), a.Name);
  end
  else if (a <> nil) and (a.Profile <> '') then
    C.Det(_('Hồ sơ mạng: ') + a.Profile + IfThen(a.ProfileName <> '', ' (' + a.ProfileName + ')', ''));
  // tường lửa
  off := '';
  for i := 0 to High(C.H.Firewall) do
    if SameText(C.H.Firewall[i].Enabled, 'False') then  {noi18n}
      off := off + IfThen(off <> '', ', ', '') + C.H.Firewall[i].Name;
  if off <> '' then
  begin
    C.Worse(dsWarn);
    C.Det(_('Tường lửa Windows TẮT ở hồ sơ: ') + off);
    C.Adv(_('Bật lại tường lửa (trừ khi đã có tường lửa khác quản lý tập trung).'));
  end
  else if Length(C.H.Firewall) > 0 then
    C.Det(_('Tường lửa Windows: bật ở mọi hồ sơ'));
  if C.H.FwProducts <> '' then
    C.Det(_('Phần mềm bảo vệ: ') + C.H.FwProducts);
  if C.H.FwService <> '' then
    C.Det(_('Tường lửa đang chạy: ') + C.H.FwService);
  // proxy
  if C.H.Proxy <> '' then
  begin
    C.Worse(dsInfo);
    C.Det(_('Proxy: ') + C.H.Proxy);
  end;
  if C.H.ProxyPac <> '' then
    C.Det(_('Tự cấu hình proxy (PAC): ') + C.H.ProxyPac);
  // VPN
  vpnUp := False;
  for i := 0 to High(C.H.Vpns) do
    if SameText(C.H.Vpns[i].Status, 'Connected') then  {noi18n}
    begin
      vpnUp := True;
      C.Det(Format(_('VPN đang kết nối: %s %s'), [C.H.Vpns[i].Name, C.H.Vpns[i].Server]));
    end;
  for i := 0 to High(C.H.Adapters) do
  begin
    b := C.H.Adapters[i];
    if (b.Kind = akVpn) and (b.State = asUp) then
    begin
      vpnUp := True;
      if b = a then
        C.Det(_('Mọi lưu lượng Internet đang đi qua VPN (full tunnel): ') + b.Name)
      else
        C.Det(_('Card VPN đang bật (split tunnel – chỉ một phần lưu lượng qua VPN): ') + b.Name);
    end;
  end;
  if vpnUp then
    C.Worse(dsInfo);
  // nhiều tuyến mặc định
  nDef := 0;
  for i := 0 to High(C.H.Routes) do
    if C.H.Routes[i].Dest = '0.0.0.0/0' then  {noi18n}
      Inc(nDef);
  if nDef > 1 then
  begin
    C.Worse(dsInfo);
    if a <> nil then   // không dùng IfThen(a <> nil, a.Name, …): IfThen tính cả hai nhánh → Access violation khi a = nil
      off := a.Name
    else
      off := '?';
    C.Det(Format(_('Có %d tuyến mặc định (VD vừa cắm dây vừa bật Wi-Fi) – máy dùng tuyến có metric nhỏ nhất: %s.'),
      [nDef, off]));
  end;
  if (a <> nil) and (a.Mtu > 0) and (a.Mtu < 1400) and (a.Kind <> akVpn) then
  begin
    C.Worse(dsInfo);
    C.Det(Format(_('MTU nhỏ (%d) – có thể gây lỗi mở một số trang / VPN.'), [a.Mtu]));
  end;
  if C.St.Summary = '' then
    case C.St.Status of
      dsOk: C.St.Summary := _('Cấu hình máy không có gì bất thường.');
      dsInfo: C.St.Summary := _('Có vài điểm cần biết (xem chi tiết).');
    else
      C.St.Summary := _('Có cấu hình nên xem lại.');
    end;
  C.Done(6);
end;

procedure RunSteps(H: THostInfo; Online: Boolean; var R: TDocResult; Lock: PRTLCriticalSection; Stop: PBoolean);
var
  c: TCtx;
  i, first: Integer;
begin
  R.When := Now;
  c := TCtx.Create;
  try
    c.H := H;
    c.A := H.Primary;
    c.Online := Online;
    c.Lock := Lock;
    c.Stop := Stop;
    c.Res := @R;
    StepLink(c);
    if c.A = nil then
      c.SkipFrom(1, _('Bỏ qua – chưa có card mạng kết nối.'))
    else
    begin
      StepIp(c);
      if not c.Stopped then
        StepGateway(c);
      if not c.Stopped then
        StepDns(c);
      if not c.Stopped then
        StepInternet(c);
      if not c.Stopped then
        StepQuality(c);
    end;
    StepConfig(c);
    // kết luận: bước lỗi đầu tiên theo thứ tự OSI
    EnterCriticalSection(Lock^);
    try
      first := -1;
      for i := 0 to 6 do
        if R.Steps[i].Status = dsFail then
        begin
          first := i;
          Break;
        end;
      if first >= 0 then
      begin
        R.VerdictStatus := dsFail;
        R.Verdict := Format(_('Lỗi ở bước %d – %s: %s'), [first + 1, R.Steps[first].Title, R.Steps[first].Summary]);
      end
      else
      begin
        for i := 0 to 6 do
          if R.Steps[i].Status = dsWarn then
          begin
            first := i;
            Break;
          end;
        if first >= 0 then
        begin
          R.VerdictStatus := dsWarn;
          R.Verdict := Format(_('Mạng chạy được, cần chú ý bước %d – %s: %s'), [first + 1, R.Steps[first].Title,
            R.Steps[first].Summary]);
        end
        else
        begin
          R.VerdictStatus := dsOk;
          R.Verdict := _('Mạng của máy này hoạt động tốt.');
        end;
      end;
    finally
      LeaveCriticalSection(Lock^);
    end;
  finally
    c.Free;
  end;
end;

function RunDoctorSync(Online: Boolean; out H: THostInfo): TDocResult;
var
  lock: TRTLCriticalSection;
  stop: Boolean;
begin
  InitCriticalSection(lock);
  try
    stop := False;
    H := CollectHost;
    Result := NewDocResult;
    RunSteps(H, Online, Result, @lock, @stop);
  finally
    DoneCriticalSection(lock);
  end;
end;

function Mark(S: TDocStatus): string;
begin
  case S of
    dsOk: Result := '[OK]  ';  {noi18n}
    dsInfo: Result := '[i]   ';  {noi18n}
    dsWarn: Result := '[!]   ';  {noi18n}
    dsFail: Result := '[LỖI] ';  {noi18n}
    dsSkip: Result := '[--]  ';  {noi18n}
  else
    Result := '[..]  ';  {noi18n}
  end;
end;

function DoctorText(const R: TDocResult): string;
var
  sl: TStringList;
  i, j: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Chẩn đoán mạng') + ' · ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', R.When));
    sl.Add(R.Verdict);
    sl.Add('');
    for i := 0 to 6 do
    begin
      sl.Add(Format('%s%d. %s – %s', [Mark(R.Steps[i].Status), i + 1, R.Steps[i].Title, R.Steps[i].Summary]));  {noi18n}
      for j := 0 to High(R.Steps[i].Details) do
        sl.Add('        ' + R.Steps[i].Details[j]);
      for j := 0 to High(R.Steps[i].Advice) do
        sl.Add('      → ' + R.Steps[i].Advice[j]);
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function Cell(const T: string; St: Integer; const Sub: string = ''): TRCell;
begin
  Result.T := T;
  Result.St := St;
  Result.Sub := Sub;
end;

function StatusStyle(S: TDocStatus): Integer;
begin
  case S of
    dsOk: Result := RS_OK;
    dsWarn: Result := RS_WARN;
    dsFail: Result := RS_DANGER;
    dsSkip: Result := RS_MUTED;
  else
    Result := RS_NORMAL;
  end;
end;

function DoctorReport(const R: TDocResult; H: THostInfo): TReportDoc;
var
  i, j, nb: Integer;
  b: TRBlock;
  a: THostAdapter;
  det: string;

  procedure Push(const X: TRBlock);
  begin
    SetLength(Result.Blocks, Length(Result.Blocks) + 1);
    Result.Blocks[High(Result.Blocks)] := X;
  end;

  procedure Kpi(var X: TRBlock; const V, L: string; St: Integer);
  begin
    SetLength(X.Kpis, Length(X.Kpis) + 1);
    X.Kpis[High(X.Kpis)].Value := V;
    X.Kpis[High(X.Kpis)].Lbl := L;
    X.Kpis[High(X.Kpis)].St := St;
  end;

begin
  Result := Default(TReportDoc);
  Result.Title := _('Báo cáo chẩn đoán mạng');
  Result.When := R.When;
  if H <> nil then
    Result.Target := H.HostName + IfThen(H.OS <> '', ' · ' + H.OS, '');
  b := Default(TRBlock);
  b.Kind := rbPara;
  b.Text := R.Verdict;
  b.St := StatusStyle(R.VerdictStatus);
  Push(b);
  b := Default(TRBlock);
  b.Kind := rbKpis;
  nb := 0;
  for i := 0 to 6 do
    if R.Steps[i].Status = dsFail then
      Inc(nb);
  Kpi(b, IntToStr(nb), _('bước lỗi'), IfThen(nb > 0, RS_DANGER, RS_OK));
  if R.AdapterName <> '' then
    Kpi(b, R.AdapterName, _('card đang dùng'), RS_NORMAL);
  if R.Gateway <> '' then
    Kpi(b, R.Gateway, 'gateway', RS_MONO);  {noi18n}
  if R.PublicIp <> '' then
    Kpi(b, R.PublicIp, _('IP công cộng'), RS_MONO);
  Push(b);
  b := Default(TRBlock);
  b.Kind := rbHeading;
  b.Text := _('Các bước kiểm tra');
  Push(b);
  b := Default(TRBlock);
  b.Kind := rbTable;
  b.Head := [_('Bước'), _('Kết quả'), _('Chi tiết'), _('Cách xử lý')];
  b.ColW := [18, 10, 42, 30];
  for i := 0 to 6 do
  begin
    SetLength(b.Rows, Length(b.Rows) + 1);
    det := R.Steps[i].Summary;
    for j := 0 to High(R.Steps[i].Details) do
      det := det + LineEnding + R.Steps[i].Details[j];
    b.Rows[High(b.Rows)] := [Cell(Format('%d. %s', [i + 1, R.Steps[i].Title]), RS_BOLD, R.Steps[i].Layer),  {noi18n}
      Cell(DocStatusText(R.Steps[i].Status), StatusStyle(R.Steps[i].Status)), Cell(det, RS_NORMAL),
      Cell(StringReplace(string.Join(LineEnding, R.Steps[i].Advice), '', '', []), RS_NORMAL)];
  end;
  Push(b);
  if H <> nil then
  begin
    b := Default(TRBlock);
    b.Kind := rbHeading;
    b.Text := _('Card mạng');
    Push(b);
    b := Default(TRBlock);
    b.Kind := rbTable;
    b.Head := [_('Card'), _('Trạng thái'), _('IPv4 · gateway · DNS'), 'MAC · driver'];  {noi18n}
    b.ColW := [26, 14, 34, 26];
    for i := 0 to High(H.Adapters) do
    begin
      a := H.Adapters[i];
      if a.Kind = akLoopback then
        Continue;
      SetLength(b.Rows, Length(b.Rows) + 1);
      b.Rows[High(b.Rows)] := [Cell(a.Name, RS_BOLD, a.KindText + IfThen(a.Desc <> '', ' · ' + a.Desc, '')),
        Cell(a.StateLabel, IfThen(a.Problem > 0, RS_DANGER, IfThen(a.State = asUp, RS_OK, RS_MUTED)),
          IfThen(a.Problem > 0, ProblemText(a.Problem), SpeedText(a.SpeedBps))),
        Cell(string.Join(', ', a.Ipv4), RS_MONO, string.Join(', ', a.Gateways) + IfThen(Length(a.Dns) > 0, ' · DNS ' +  {noi18n}
          string.Join(', ', a.Dns), '')),
        Cell(a.Mac, RS_MONO, IfThen(a.DrvVersion <> '', a.DrvProvider + ' ' + a.DrvVersion, ''))];
    end;
    Push(b);
  end;
  Result.Footer := _('Chẩn đoán chỉ đọc – tNetKit không thay đổi cấu hình khi kiểm tra.');
end;

function DemoDoctor: TDocResult;
var
  R: TDocResult;

  procedure S(I: Integer; St: TDocStatus; const Sum: string; const D, A: array of string; F: TDocFix; const FL: string;
    Ms: Double);
  var
    k: Integer;
  begin
    R.Steps[I].Status := St;
    R.Steps[I].Summary := Sum;
    for k := 0 to High(D) do
      AddS(R.Steps[I].Details, D[k]);
    for k := 0 to High(A) do
      AddS(R.Steps[I].Advice, A[k]);
    R.Steps[I].Fix := F;
    R.Steps[I].FixLabel := FL;
    R.Steps[I].FixArg := 'Ethernet';  {noi18n}
    R.Steps[I].Ms := Ms;
  end;

begin
  R := NewDocResult;
  R.When := Now;
  R.AdapterName := 'Ethernet';  {noi18n}
  R.AdapterIdx := 11;
  R.Gateway := '192.168.1.1';  {noi18n}
  R.PublicIp := '203.0.113.45';  {noi18n}
  S(0, dsInfo, _('Cáp chạy 100 Mbps (chưa đạt 1 Gbps).'),
    [Format(_('Card đang dùng: %s (%s)'), ['Ethernet', KindName(akEthernet)]) + ' – Intel(R) Ethernet Connection I219-V',  {noi18n}
     _('Tốc độ liên kết: ') + '100 Mbps · ' + _('song công (full duplex)'),  {noi18n}
     'USB Ethernet: ' + ProblemText(28)],  {noi18n}
    [_('Nếu switch / router hỗ trợ 1 Gbps: dây có thể chỉ nối 4 sợi hoặc đầu bấm lỗi – thay dây Cat5e / Cat6.'), ProblemFix(28)],
    dfDriver, _('Mở trang Driver'), -1);
  S(1, dsOk, Format(_('%s/%d – hợp lệ.'), ['192.168.1.25', 24]),  {noi18n}
    [Format(_('IPv4: %s/%d · %s'), ['192.168.1.25', 24, _('tự động (DHCP)')]), _('Máy chủ DHCP: ') + '192.168.1.1'], [],  {noi18n}
    dfNone, '', -1);
  S(2, dsOk, Format(_('Router %s trả lời (%s).'), ['192.168.1.1', '1 ms']),  {noi18n}
    [Format(_('Gateway %s: %s'), ['192.168.1.1', Format(_('trung bình %s · dao động %s · mất %s%%'), ['1 ms', '< 1 ms', '0'])]),  {noi18n}
     'MAC: 02:00:5E:10:00:01  TP-Link'], [], dfNone, '', 1);  {noi18n}
  S(3, dsWarn, Format(_('%d/%d máy chủ DNS trả lời.'), [1, 2]),
    [Format(_('%s trả lời %s'), ['192.168.1.1', '18 ms']), Format(_('%s KHÔNG trả lời (%s)'), ['8.8.4.4', _('không có trả lời')])],  {noi18n}
    [_('Bỏ máy chủ DNS không trả lời khỏi cấu hình để tránh chậm khi phân giải tên.')], dfDnsPublic, _('Dùng DNS 1.1.1.1'), 18);
  S(4, dsOk, _('Ra Internet bình thường.') + ' IP 203.0.113.45',  {noi18n}
    [Format(_('Kết nối TCP %s:443 – %s'), ['1.1.1.1', '24 ms']), _('Kiểm tra trang đăng nhập Wi-Fi: không có (204).'),  {noi18n}
     _('IP công cộng: ') + '203.0.113.45'], [], dfNone, '', 24);  {noi18n}
  S(5, dsOk, _('Độ trễ và mất gói ở mức tốt.'),
    [_('Tới router: ') + Format(_('trung bình %s · dao động %s · mất %s%%'), ['1 ms', '< 1 ms', '0']),  {noi18n}
     _('Tới Internet (1.1.1.1): ') + Format(_('trung bình %s · dao động %s · mất %s%%'), ['25 ms', '3 ms', '0'])], [],  {noi18n}
    dfNone, '', 25);
  S(6, dsWarn, _('Mạng đang ở chế độ Công cộng (Public) – Windows chặn dò tìm máy khác và chia sẻ tệp / máy in.'),
    [_('Tường lửa Windows: bật ở mọi hồ sơ'), _('Phần mềm bảo vệ: ') + 'Windows Defender',  {noi18n}
     Format(_('Có %d tuyến mặc định (VD vừa cắm dây vừa bật Wi-Fi) – máy dùng tuyến có metric nhỏ nhất: %s.'), [2, 'Ethernet'])],  {noi18n}
    [_('Mạng văn phòng / gia đình đáng tin: chuyển sang Riêng tư (Private). Wi-Fi quán cà phê, sân bay: giữ Public.')],
    dfProfilePrivate, _('Chuyển sang Riêng tư'), -1);
  R.VerdictStatus := dsWarn;
  R.Verdict := Format(_('Mạng chạy được, cần chú ý bước %d – %s: %s'), [4, 'DNS', R.Steps[3].Summary]);  {noi18n}
  Result := R;
end;

end.

