{ tNetKit – kiểm tra an toàn CHỈ ĐỌC trên kết quả quét (chỉ dùng cho mạng người dùng quản lý / được phép):
  - suy ra từ cổng mở + banner đã có (giao thức không mã hoá, dịch vụ quản trị lộ, CSDL lộ cổng, phần mềm cũ…);
  - ActiveProbes: gửi thêm gói thăm dò VÔ HẠI để xác nhận – SMB1 NEGOTIATE, lời chào VNC (đọc danh sách kiểu xác thực,
    KHÔNG chọn kiểu nào), Redis PING, Docker GET /version, Elasticsearch GET /, Memcached "version", SSDP M-SEARCH;
  - TlsCheck: bắt tay TLS (tnk_tls) đọc chứng chỉ / phiên bản trên 443, 8443, 993, 995, 465, 636.
  KHÔNG đăng nhập, KHÔNG gửi / đoán mật khẩu (kể cả community SNMP mặc định), KHÔNG khai thác lỗ hổng, KHÔNG thay đổi gì.
  Phần mềm cũ theo banner chỉ ghi "Nghi ngờ – cần kiểm tra bản vá" (banner có thể đã được vá ngược / sửa), không khẳng định CVE.
  Mọi thao tác mạng có giới hạn thời gian; chạy vài luồng, hỏi cờ Stop giữa các bước. Không phụ thuộc LCL. }
unit tnk_secaudit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_types, tnk_net, tnk_scan;

type
  TSeverity = (svInfo, svLow, svMedium, svHigh);

  TFinding = record
    Ip, Host: string;
    Port: Word;              // 0 = cả thiết bị
    Severity: TSeverity;
    Verified: Boolean;       // True = đã xác nhận bằng thăm dò; False = nghi ngờ (suy ra từ cổng / banner)
    Code, Title, Detail, Fix: string;
  end;
  TFindingArray = array of TFinding;

  TAuditOptions = record
    TimeoutMs: Integer;      // chờ mỗi lần thăm dò
    ActiveProbes: Boolean;   // gửi gói thăm dò xác nhận (và thử nhanh các cổng liên quan nếu thiết bị chưa quét cổng)
    TlsCheck: Boolean;       // kiểm tra TLS / chứng chỉ trên cổng TLS đang mở
  end;

function DefaultAuditOptions: TAuditOptions;
{ chạy kiểm tra cho mọi thiết bị đang bật; Emit nhận dòng tiến độ (có thể nil, gọi từ luồng nền); Stop có thể nil }
function AuditDevices(const Devs: TDeviceArray; const Opt: TAuditOptions; Emit: TEmitProc; Stop: PBoolean): TFindingArray;
function SeverityName(S: TSeverity): string;
{ điểm an toàn của một địa chỉ: 100 = không có phát hiện nào }
function DeviceScore(const F: TFindingArray; const Ip: string): Integer;
{ A (≥ 90) · B (≥ 75) · C (≥ 60) · D (≥ 40) · F }
function GradeOf(Score: Integer): string;
{ đoạn HTML (CSS nội tuyến, lớp .tnk-audit) – chèn vào báo cáo HTML }
function FindingsHtml(const F: TFindingArray): string;
{ sắp xếp: mức cao trước, rồi theo IP, cổng }
procedure SortFindings(var F: TFindingArray);
{ bản dòng lệnh: chạy với tuỳ chọn mặc định rồi in bảng kết quả gọn }
procedure RunAudit(const Devs: TDeviceArray; Emit: TEmitProc; Stop: PBoolean);

implementation

uses
  Math, StrUtils, tnk_sock, tnk_ports, tnk_tls, tnk_i18n;

const
  { cổng thử nhanh khi thiết bị chưa quét cổng (ActiveProbes) }
  AUDIT_PORTS: array[0..29] of Word = (21, 22, 23, 80, 161, 443, 445, 465, 512, 513, 514, 636, 993, 995, 1433, 1900,
    2375, 3306, 3389, 5432, 5900, 5901, 5902, 6379, 8080, 8443, 9200, 11211, 27017, 8000);
  TLS_PORTS: array[0..5] of Word = (443, 8443, 993, 995, 465, 636);
  BANNER_PORTS: array[0..6] of Word = (21, 22, 25, 80, 8080, 8000, 8888);

function DefaultAuditOptions: TAuditOptions;
begin
  Result.TimeoutMs := 1500;
  Result.ActiveProbes := True;
  Result.TlsCheck := True;
end;

function SeverityName(S: TSeverity): string;
begin
  case S of
    svHigh: Result := _('Cao');
    svMedium: Result := _('Trung bình');
    svLow: Result := _('Thấp');
  else
    Result := _('Thông tin');
  end;
end;

function InList(P: Word; const L: array of Word): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(L) do
    if L[i] = P then
      Exit(True);
  Result := False;
end;

function FmtDate(D: TDateTime): string;
begin
  Result := FormatDateTime('dd"/"mm"/"yyyy', D);
end;

{ chỉ giữ chữ in được, rút gọn }
function Clean(const V: string; MaxLen: Integer = 120): string;
var
  i: Integer;
begin
  Result := V;
  for i := 1 to Length(Result) do
    if (Result[i] < ' ') or (Result[i] > #126) then
      Result[i] := ' ';
  Result := Trim(DelSpace1(Result));
  if Length(Result) > MaxLen then
    Result := Copy(Result, 1, MaxLen) + '…';
end;

{ bỏ chuỗi thương lượng Telnet: IAC (#255) + lệnh [+ tuỳ chọn] }
function StripIac(const V: RawByteString): RawByteString;
var
  i: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(V) do
  begin
    if (V[i] = #255) and (i < Length(V)) then
    begin
      if V[i + 1] in [#251..#254] then
        Inc(i, 3)
      else
        Inc(i, 2);
      Continue;
    end;
    Result := Result + V[i];
    Inc(i);
  end;
end;

{ đệm phải theo số ký tự UTF-8 (không theo byte) – cột thẳng hàng khi có chữ tiếng Việt }
function PadU(const V: string; W: Integer): string;
var
  i, n: Integer;
begin
  n := 0;
  for i := 1 to Length(V) do
    if (Ord(V[i]) and $C0) <> $80 then
      Inc(n);
  Result := V;
  if n < W then
    Result := Result + StringOfChar(' ', W - n);
end;

{ ================= thăm dò (mọi hàm có giới hạn thời gian) ================= }

{ kết nối, gửi Send (nếu có), đọc tối đa MaxLen byte }
function Exchange(Ip: TIPv4; Port: Word; TimeoutMs: Integer; const Send: RawByteString; MaxLen: Integer;
  UntilLine: Boolean = False): RawByteString;
var
  sk: TSock;
begin
  Result := '';
  sk := SockConnect(Ip, Port, TimeoutMs);
  if sk = BAD_SOCK then
    Exit;
  try
    if (Send <> '') and not SockSendAll(sk, Send) then
      Exit;
    Result := SockRecv(sk, TimeoutMs, MaxLen, UntilLine);
  finally
    SockClose(sk);
  end;
end;

function HttpGet(Ip: TIPv4; Port: Word; const Path: string; TimeoutMs: Integer): RawByteString;
begin
  Result := Exchange(Ip, Port, TimeoutMs, 'GET ' + Path + ' HTTP/1.0'#13#10'Host: ' + IpToStr(Ip) + ':' +
    IntToStr(Port) + #13#10'User-Agent: tNetKit-audit'#13#10'Accept: */*'#13#10'Connection: close'#13#10#13#10, 16384);
end;

{ SMB1 NEGOTIATE chỉ với phương ngữ "NT LM 0.12": 1 = máy trả lời SMB1 (đã chọn phương ngữ), 0 = không, -1 = không kết nối được }
function SmbV1Probe(Ip: TIPv4; TimeoutMs: Integer): Integer;
const
  DIALECT = #2'NT LM 0.12'#0;
var
  smb, pkt, resp: RawByteString;
  st: LongWord;
  sk: TSock;
  dlg: Integer;
begin
  Result := -1;
  smb := #$FF'SMB'#$72 +          // giao thức SMB1, lệnh NEGOTIATE
    #0#0#0#0 +                    // trạng thái
    #$18 + #$01#$C8 +             // Flags (canonical paths, case-insensitive), Flags2 (long names, NT status, Unicode)  {noi18n}
    #0#0 + #0#0#0#0#0#0#0#0 +     // PID high, chữ ký
    #0#0 + #0#0 + #$FF#$FE + #0#0 + #0#0 +   // reserved, TID, PID, UID, MID
    #0 +                          // WordCount
    AnsiChar(Length(DIALECT) and $FF) + AnsiChar(Length(DIALECT) shr 8) + DIALECT;
  pkt := #0 + AnsiChar(0) + AnsiChar((Length(smb) shr 8) and $FF) + AnsiChar(Length(smb) and $FF) + smb;
  sk := SockConnect(Ip, 445, TimeoutMs);
  if sk = BAD_SOCK then
    Exit;
  try
    Result := 0;
    if not SockSendAll(sk, pkt) then
      Exit;
    resp := SockRecv(sk, TimeoutMs, 1024);
  finally
    SockClose(sk);
  end;
  // NBSS (4) + tiêu đề SMB: FF 'SMB' lệnh(1) trạng thái(4) … WordCount ở byte 33, DialectIndex ở 34–35
  if (Length(resp) >= 4 + 32) and (Copy(resp, 5, 4) = #$FF'SMB') then
  begin
    st := Ord(resp[10]) or (Ord(resp[11]) shl 8) or (Ord(resp[12]) shl 16) or (LongWord(Ord(resp[13])) shl 24);
    dlg := $FFFF;
    if Length(resp) >= 4 + 35 then
      dlg := Ord(resp[4 + 34]) or (Ord(resp[4 + 35]) shl 8);
    if (st = 0) and (dlg <> $FFFF) then
      Result := 1;
  end;
end;

{ VNC: đọc "RFB 003.00x\n", gửi lại đúng phiên bản, đọc danh sách kiểu bảo mật rồi ĐÓNG (không chọn kiểu nào).
  Ver = chuỗi phiên bản; Types = các mã kiểu (1 = None, 2 = VNC Authentication…). False nếu không phải VNC }
function VncProbe(Ip: TIPv4; Port: Word; TimeoutMs: Integer; out Ver: string; out Types: TBytes): Boolean;
var
  sk: TSock;
  hello, buf: RawByteString;
  minor, n, i: Integer;
begin
  Result := False;
  Ver := '';
  SetLength(Types, 0);
  sk := SockConnect(Ip, Port, TimeoutMs);
  if sk = BAD_SOCK then
    Exit;
  try
    if not SockRecvExact(sk, 12, TimeoutMs, hello) or (Copy(hello, 1, 4) <> 'RFB ') then
      Exit;
    Ver := Trim(Copy(hello, 5, 7));
    Result := True;
    minor := StrToIntDef(Copy(hello, 9, 3), 3);
    if not SockSendAll(sk, hello) then
      Exit;
    if minor >= 7 then
    begin
      // 3.7 / 3.8: 1 byte số kiểu, rồi danh sách (0 = máy chủ từ chối, kèm lý do)
      if not SockRecvExact(sk, 1, TimeoutMs, buf) then
        Exit;
      n := Ord(buf[1]);
      if (n > 0) and SockRecvExact(sk, n, TimeoutMs, buf) then
      begin
        SetLength(Types, n);
        for i := 1 to n do
          Types[i - 1] := Ord(buf[i]);
      end;
    end
    else if SockRecvExact(sk, 4, TimeoutMs, buf) then
    begin
      // 3.3: máy chủ tự chọn một kiểu (u32)
      SetLength(Types, 1);
      Types[0] := Ord(buf[4]);
    end;
  finally
    SockClose(sk);
  end;
end;

{ SSDP M-SEARCH gửi thẳng tới thiết bị (unicast UDP 1900) – trả dòng SERVER nếu có trả lời }
function SsdpProbe(Ip: TIPv4; TimeoutMs: Integer; out Server: string): Boolean;
const
  MSEARCH = 'M-SEARCH * HTTP/1.1'#13#10'HOST: 239.255.255.250:1900'#13#10'MAN: "ssdp:discover"'#13#10 +
    'MX: 1'#13#10'ST: upnp:rootdevice'#13#10#13#10;
var
  sk: TSock;
  resp: RawByteString;
  fromIp: TIPv4;
  fromPort: Word;
  k, e: Integer;
begin
  Result := False;
  Server := '';
  sk := UdpOpen(False);
  if sk = BAD_SOCK then
    Exit;
  try
    if not UdpSendTo(sk, Ip, 1900, MSEARCH) then
      Exit;
    resp := UdpRecvFrom(sk, TimeoutMs, fromIp, fromPort);
    if (resp <> '') and (fromIp = Ip) and (Pos('HTTP/1.1 200', resp) = 1) then
    begin
      Result := True;
      k := Pos(#10'SERVER:', UpperCase(resp));
      if k > 0 then
      begin
        e := PosEx(#13, resp, k + 1);
        if e = 0 then
          e := Length(resp) + 1;
        Server := Trim(Copy(resp, k + 8, e - k - 8));
      end;
    end;
  finally
    SockClose(sk);
  end;
end;

{ ================= phần mềm cũ theo banner ================= }

{ đọc "X.Y" ngay sau Prefix trong banner; False nếu không có }
function VerAfter(const Banner, Prefix: string; out Major, Minor: Integer): Boolean;
var
  k, i: Integer;
  num: string;
  parts: TStringArray;
begin
  Result := False;
  Major := 0;
  Minor := 0;
  k := Pos(LowerCase(Prefix), LowerCase(Banner));
  if k = 0 then
    Exit;
  i := k + Length(Prefix);
  num := '';
  while (i <= Length(Banner)) and (Banner[i] in ['0'..'9', '.']) do
  begin
    num := num + Banner[i];
    Inc(i);
  end;
  parts := num.Split(['.']);
  if (Length(parts) < 1) or (parts[0] = '') then
    Exit;
  Major := StrToIntDef(parts[0], 0);
  if Length(parts) > 1 then
    Minor := StrToIntDef(parts[1], 0);
  Result := True;
end;

{ trả tên phần mềm / phiên bản cũ nhận ra trong banner ('' = không thấy) }
function OldSoftware(const Banner: string): string;
var
  mj, mn: Integer;
  b: string;

  function Has(const Pat: string): Boolean;
  begin
    Result := Pos(LowerCase(Pat), b) > 0;
  end;

begin
  Result := '';
  b := LowerCase(Banner);
  if b = '' then
    Exit;
  if VerAfter(Banner, 'OpenSSH_', mj, mn) and ((mj < 7) or ((mj = 7) and (mn < 4))) then
    Exit(Format('OpenSSH %d.%d', [mj, mn]));   {noi18n}
  if Has('apache/2.2.') or Has('apache/2.0.') or Has('apache/1.') then
    Exit(Clean(Copy(Banner, Pos('apache/', b), 14)));
  if Has('microsoft-iis/5.') or Has('microsoft-iis/6.0') or Has('microsoft-iis/7.0') or Has('microsoft-iis/7.5') then
    Exit(Clean(Copy(Banner, Pos('microsoft-iis/', b), 17)));
  if Has('vsftpd 2.3.4') then
    Exit('vsFTPd 2.3.4');   {noi18n}
  if Has('proftpd 1.3.3') or Has('proftpd 1.3.2') or Has('proftpd 1.2.') then
    Exit(Clean(Copy(Banner, Pos('proftpd ', b), 14)));
  if Has('php/5.') or Has('php/4.') then
    Exit(Clean(Copy(Banner, Pos('php/', b), 10)));
  if VerAfter(Banner, 'nginx/', mj, mn) and ((mj < 1) or ((mj = 1) and (mn < 20))) then
    Exit(Format('nginx %d.%d', [mj, mn]));   {noi18n}
  if VerAfter(Banner, 'lighttpd/', mj, mn) and (mj = 1) and (mn < 4) then
    Exit(Format('lighttpd %d.%d', [mj, mn]));   {noi18n}
end;

{ ================= kiểm tra một thiết bị ================= }

type
  TAuditCtx = class
  public
    Devs: TDeviceArray;
    Opt: TAuditOptions;
    Emit: TEmitProc;
    Stop: PBoolean;
    Lock: TRTLCriticalSection;
    Next: LongInt;          // chỉ số thiết bị tiếp theo (tăng nguyên tử)
    Done: LongInt;
    Total: Integer;
    Res: TFindingArray;
    function Stopped: Boolean;
    procedure Say(const V: string);
    procedure AddAll(const F: TFindingArray);
  end;

  TAuditWorker = class(TThread)
  private
    FCtx: TAuditCtx;
  protected
    procedure Execute; override;
  public
    constructor Create(ACtx: TAuditCtx);
  end;

function TAuditCtx.Stopped: Boolean;
begin
  Result := (Stop <> nil) and Stop^;
end;

procedure TAuditCtx.Say(const V: string);
begin
  if Assigned(Emit) then
    Emit(V);
end;

procedure TAuditCtx.AddAll(const F: TFindingArray);
var
  i, n: Integer;
begin
  EnterCriticalSection(Lock);
  try
    n := Length(Res);
    SetLength(Res, n + Length(F));
    for i := 0 to High(F) do
      Res[n + i] := F[i];
  finally
    LeaveCriticalSection(Lock);
  end;
end;

procedure AuditOne(D: TDevice; Ctx: TAuditCtx; out F: TFindingArray);
var
  ports: array of Word;
  banners: TStringList;     // cổng=banner
  ip: TIPv4;
  ipText, hostText: string;
  tmo, i, k: Integer;
  act: Boolean;
  resp, ver, srv, bn, old: string;
  types: TBytes;
  states: TPortStates;
  firstMs: Integer;
  tls: TTlsInfo;
  hasNone: Boolean;
  upSev: TSeverity;

  function Has(P: Word): Boolean;
  var
    j: Integer;
  begin
    for j := 0 to High(ports) do
      if ports[j] = P then
        Exit(True);
    Result := False;
  end;

  function Banner(P: Word): string;
  begin
    Result := banners.Values[IntToStr(P)];
  end;

  procedure Add(Sev: TSeverity; Ver_: Boolean; Port: Word; const Code, Title, Detail, Fix: string);
  var
    n: Integer;
  begin
    n := Length(F);
    SetLength(F, n + 1);
    F[n].Ip := ipText;
    F[n].Host := hostText;
    F[n].Port := Port;
    F[n].Severity := Sev;
    F[n].Verified := Ver_;
    F[n].Code := Code;
    F[n].Title := Title;
    F[n].Detail := Detail;
    F[n].Fix := Fix;
  end;

  function BannerNote(P: Word): string;
  begin
    Result := '';
    if Banner(P) <> '' then
      Result := _('Banner') + ': ' + Clean(Banner(P), 100);
  end;

begin
  SetLength(F, 0);
  ip := D.Ip;
  ipText := D.IpText;
  hostText := D.DisplayName;
  tmo := Max(300, Ctx.Opt.TimeoutMs);
  act := Ctx.Opt.ActiveProbes;
  banners := TStringList.Create;
  try
    SetLength(ports, Length(D.Ports));
    for i := 0 to High(D.Ports) do
    begin
      ports[i] := D.Ports[i].Port;
      if D.Ports[i].Banner <> '' then
        banners.Values[IntToStr(D.Ports[i].Port)] := D.Ports[i].Banner;
    end;
    // thiết bị chưa quét cổng → thử nhanh các cổng liên quan
    if act and (not D.PortsScanned) and (Length(ports) = 0) then
    begin
      TcpSweep(ip, AUDIT_PORTS, tmo, states, firstMs, Ctx.Stop);
      for i := 0 to High(states) do
        if (i <= High(AUDIT_PORTS)) and (states[i] = psOpen) then
        begin
          SetLength(ports, Length(ports) + 1);
          ports[High(ports)] := AUDIT_PORTS[i];
        end;
    end;
    if Ctx.Stopped then
      Exit;
    // banner còn thiếu (thiết bị quét không kèm banner) – SSH / FTP / SMTP / web
    if act then
      for k := 0 to High(BANNER_PORTS) do
        if Has(BANNER_PORTS[k]) and (Banner(BANNER_PORTS[k]) = '') then
        begin
          bn := TcpBanner(ip, BANNER_PORTS[k], tmo, BannerProbe(BANNER_PORTS[k]));
          if bn <> '' then
            banners.Values[IntToStr(BANNER_PORTS[k])] := bn;
        end;
    if Ctx.Stopped then
      Exit;

    // ---- giao thức không mã hoá ----
    if Has(23) then
    begin
      resp := '';
      if act and (Banner(23) = '') then
      begin
        // Telnet thường mở đầu bằng thương lượng IAC (#255) – có byte trả về là đủ xác nhận
        resp := Exchange(ip, 23, tmo, '', 512);
        if Clean(StripIac(resp)) <> '' then
          banners.Values['23'] := Clean(StripIac(resp), 100);
      end;
      Add(svHigh, (Banner(23) <> '') or (resp <> ''), 23, 'TELNET', _('Telnet đang mở – mật khẩu và dữ liệu gửi dạng chữ thường'),
        BannerNote(23), _('Tắt Telnet, dùng SSH; thiết bị không có SSH thì chỉ cho quản trị từ mạng quản lý riêng.'));
    end;
    if Has(21) then
    begin
      if act and (Banner(21) = '') then
      begin
        resp := Exchange(ip, 21, tmo, '', 512, True);
        if resp <> '' then
          banners.Values['21'] := Clean(resp, 100);
      end;
      Add(svMedium, Copy(Banner(21), 1, 3) = '220', 21, 'FTP', _('FTP không mã hoá – mật khẩu gửi dạng chữ thường'),
        BannerNote(21), _('Dùng SFTP / FTPS; nếu buộc dùng FTP thì tắt đăng nhập ẩn danh và giới hạn địa chỉ được phép.'));
    end;
    if Has(512) then
      Add(svHigh, False, 512, 'REXEC', _('rexec (512) đang mở – chạy lệnh từ xa không mã hoá'), '',
        _('Tắt dịch vụ rexec, dùng SSH.'));
    if Has(513) then
      Add(svHigh, False, 513, 'RLOGIN', _('rlogin (513) đang mở – đăng nhập từ xa không mã hoá'), '',
        _('Tắt rlogin, dùng SSH.'));
    if Has(514) then
      Add(svMedium, False, 514, 'RSH', _('Cổng 514 mở – rsh (không mã hoá) hoặc syslog qua TCP'), '',
        _('Nếu là rsh: tắt và dùng SSH. Nếu là syslog: chỉ cho phép từ máy cần gửi nhật ký.'));
    if Ctx.Stopped then
      Exit;

    // ---- SMBv1 ----
    if Has(445) and act then
      if SmbV1Probe(ip, tmo) = 1 then
        Add(svHigh, True, 445, 'SMB1', _('SMBv1 đang bật'),
          _('Máy trả lời yêu cầu SMB1 (NT LM 0.12) – giao thức cũ, từng bị mã độc tống tiền lợi dụng lây lan.'),
          _('Tắt SMB1: Windows – Bật hoặc tắt tính năng Windows › bỏ "SMB 1.0/CIFS"; Samba – server min protocol = SMB2.'));
    if Ctx.Stopped then
      Exit;

    // ---- quản trị từ xa ----
    if Has(3389) then
      Add(svLow, False, 3389, 'RDP', _('Remote Desktop (RDP) đang mở'), '',
        _('Bật NLA, tài khoản mật khẩu mạnh / khoá khi sai nhiều lần; không mở RDP ra Internet – dùng VPN.'));
    for k := 5900 to 5903 do
      if Has(k) then
      begin
        if act and VncProbe(ip, k, tmo, ver, types) then
        begin
          hasNone := False;
          for i := 0 to High(types) do
            if types[i] = 1 then
              hasNone := True;
          if hasNone then
            Add(svHigh, True, k, 'VNC_NOAUTH', _('VNC không yêu cầu mật khẩu'),
              Format(_('Máy chủ RFB %s cho phép kiểu bảo mật "None" – ai trong mạng cũng xem / điều khiển được màn hình.'), [ver]),
              _('Đặt mật khẩu VNC ngay (tốt hơn: chỉ cho kết nối qua SSH / VPN).'))
          else
            Add(svLow, True, k, 'VNC', _('VNC đang mở'),
              Format(_('Máy chủ RFB %s – có yêu cầu xác thực.'), [ver]),
              _('VNC mã hoá yếu: chỉ cho dùng trong mạng nội bộ hoặc qua SSH / VPN, đặt mật khẩu dài.'));
        end
        else
          Add(svLow, False, k, 'VNC', _('Cổng VNC đang mở'), '',
            _('VNC mã hoá yếu: chỉ cho dùng trong mạng nội bộ hoặc qua SSH / VPN, đặt mật khẩu dài.'));
      end;
    if Has(22) then
      Add(svInfo, Banner(22) <> '', 22, 'SSH', _('SSH đang mở'), BannerNote(22),
        _('Dùng khoá SSH thay mật khẩu, tắt đăng nhập root trực tiếp, cập nhật bản vá thường xuyên.'));
    if Ctx.Stopped then
      Exit;

    // ---- dịch vụ dữ liệu không xác thực ----
    if Has(6379) then
    begin
      resp := '';
      if act then
        resp := Exchange(ip, 6379, tmo, 'PING'#13#10, 256, True);
      if Copy(resp, 1, 5) = '+PONG' then
        Add(svHigh, True, 6379, 'REDIS_NOAUTH', _('Redis không yêu cầu mật khẩu'),
          _('Lệnh PING được trả lời +PONG khi chưa xác thực – ai trong mạng cũng đọc / ghi được dữ liệu.'),
          _('Đặt requirepass (hoặc ACL), bind 127.0.0.1 / mạng nội bộ, bật protected-mode.'))
      else if (Pos('NOAUTH', resp) > 0) or (Pos('-DENIED', resp) > 0) then
        Add(svInfo, True, 6379, 'REDIS', _('Redis đang mở (có yêu cầu xác thực)'), Clean(resp, 80),
          _('Chỉ cho phép máy ứng dụng kết nối tới Redis (tường lửa / bind).'))
      else
        Add(svMedium, False, 6379, 'REDIS', _('Cổng Redis đang mở'), '',
          _('Kiểm tra Redis có đặt mật khẩu; chỉ cho phép máy ứng dụng kết nối.'));
    end;
    if Has(2375) then
    begin
      resp := '';
      if act then
        resp := HttpGet(ip, 2375, '/version', tmo);
      if Pos('"ApiVersion"', resp) > 0 then
        Add(svHigh, True, 2375, 'DOCKER_API', _('Docker API mở không cần xác thực'),
          _('GET /version trả thông tin Docker qua HTTP thường – ai kết nối được là điều khiển được Docker (tương đương quyền root).'),
          _('Tắt cổng 2375 (chỉ dùng socket cục bộ) hoặc bật TLS xác thực máy khách ở cổng 2376.'))
      else
        Add(svMedium, False, 2375, 'DOCKER_API', _('Cổng Docker API (2375) đang mở'), '',
          _('Kiểm tra Docker API: không để lộ 2375 không mã hoá; dùng socket cục bộ hoặc TLS (2376).'));
    end;
    if Has(9200) then
    begin
      resp := '';
      if act then
        resp := HttpGet(ip, 9200, '/', tmo);
      if Pos('"cluster_name"', resp) > 0 then
        Add(svMedium, True, 9200, 'ELASTIC_OPEN', _('Elasticsearch trả dữ liệu không cần xác thực'),
          _('GET / trả thông tin cụm (cluster_name) – dữ liệu có thể bị đọc / xoá từ mạng.'),
          _('Bật xpack.security (người dùng + mật khẩu, TLS), chỉ cho máy ứng dụng kết nối tới 9200.'))
      else if Pos(' 401 ', Copy(resp, 1, 20)) = 0 then
        Add(svLow, False, 9200, 'ELASTIC', _('Cổng Elasticsearch (9200) đang mở'), '',
          _('Kiểm tra Elasticsearch đã bật xác thực; chỉ cho máy ứng dụng kết nối.'));
    end;
    if Has(11211) then
    begin
      resp := '';
      if act then
        resp := Exchange(ip, 11211, tmo, 'version'#13#10, 128, True);
      Add(svMedium, Copy(resp, 1, 8) = 'VERSION ', 11211, 'MEMCACHED', _('Memcached đang mở (không có xác thực)'),
        Clean(resp, 60), _('Chỉ bind Memcached vào 127.0.0.1 / mạng nội bộ, chặn cổng 11211 ở tường lửa.'));
    end;
    if Has(27017) then
      Add(svMedium, False, 27017, 'DB_EXPOSED', _('Cổng MongoDB (27017) đang mở'), '',
        _('Bật xác thực MongoDB (security.authorization), bind vào mạng nội bộ, chỉ cho máy ứng dụng kết nối.'));
    if Has(3306) then
      Add(svLow, False, 3306, 'DB_EXPOSED', _('Cổng MySQL / MariaDB (3306) đang mở'), BannerNote(3306),
        _('Chỉ cho máy ứng dụng kết nối tới CSDL (tường lửa / bind-address); không dùng tài khoản root từ xa.'));
    if Has(1433) then
      Add(svLow, False, 1433, 'DB_EXPOSED', _('Cổng Microsoft SQL Server (1433) đang mở'), '',
        _('Chỉ cho máy ứng dụng kết nối tới CSDL; tắt tài khoản sa hoặc đặt mật khẩu mạnh, bật mã hoá.'));
    if Has(5432) then
      Add(svLow, False, 5432, 'DB_EXPOSED', _('Cổng PostgreSQL (5432) đang mở'), '',
        _('Giới hạn pg_hba.conf cho đúng máy ứng dụng, dùng scram-sha-256, bật SSL.'));
    if Ctx.Stopped then
      Exit;

    // ---- web chỉ có HTTP ----
    if (Has(80) or Has(8080)) and not Has(443) and not Has(8443) then
      Add(svLow, False, IfThen(Has(80), 80, 8080), 'HTTP_ONLY', _('Giao diện web chỉ có HTTP (không mã hoá)'),
        _('Không thấy cổng HTTPS (443 / 8443) – nếu đây là trang quản trị, mật khẩu đăng nhập đi dạng chữ thường.'),
        _('Bật HTTPS trên thiết bị (nhiều router / camera có sẵn tuỳ chọn) và tắt quản trị qua HTTP.'));

    // ---- TLS / chứng chỉ ----
    if Ctx.Opt.TlsCheck then
      for k := 0 to High(TLS_PORTS) do
      begin
        if Ctx.Stopped then
          Exit;
        if not Has(TLS_PORTS[k]) then
          Continue;
        if not TlsProbe(D.HostName, ip, TLS_PORTS[k], tmo, tls, True) then
          Continue;
        if tls.NotAfter > 0 then
        begin
          if tls.DaysLeft < 0 then
            Add(svHigh, True, TLS_PORTS[k], 'TLS_EXPIRED', _('Chứng chỉ TLS đã hết hạn'),
              Format(_('Hết hạn ngày %s (%d ngày trước) – %s'), [FmtDate(tls.NotAfter), -tls.DaysLeft, tls.Subject]),
              _('Gia hạn / cấp lại chứng chỉ và cài lại trên thiết bị.'))
          else if tls.DaysLeft < 30 then
            Add(svMedium, True, TLS_PORTS[k], 'TLS_EXPIRING', _('Chứng chỉ TLS sắp hết hạn'),
              Format(_('Hết hạn ngày %s (còn %d ngày) – %s'), [FmtDate(tls.NotAfter), tls.DaysLeft, tls.Subject]),
              _('Gia hạn trước ngày hết hạn; nên tự động hoá (ACME / Let''s Encrypt hoặc CA nội bộ).'));
        end;
        if tls.SelfSigned then
          Add(svLow, True, TLS_PORTS[k], 'TLS_SELFSIGNED', _('Chứng chỉ TLS tự ký'),
            Format(_('Chủ thể: %s – trình duyệt sẽ cảnh báo, người dùng quen bỏ qua cảnh báo.'), [tls.Subject]),
            _('Dùng chứng chỉ từ CA nội bộ của tổ chức hoặc CA công cộng.'));
        if tls.V10 or tls.V11 then
          Add(svMedium, True, TLS_PORTS[k], 'TLS_OLD', _('TLS 1.0 / 1.1 còn bật'),
            _('Phiên bản hỗ trợ') + ': ' + TlsVersionsText(tls),
            _('Tắt TLS 1.0 và 1.1, chỉ giữ TLS 1.2 / 1.3 (cập nhật phần mềm hoặc firmware nếu không có tuỳ chọn).'));
        if (Pos('sha1', LowerCase(tls.SigAlg)) > 0) or (Pos('md5', LowerCase(tls.SigAlg)) > 0) then
          Add(svMedium, True, TLS_PORTS[k], 'TLS_WEAKSIG', _('Chứng chỉ dùng chữ ký yếu'),
            _('Thuật toán chữ ký') + ': ' + tls.SigAlg, _('Cấp lại chứng chỉ dùng SHA-256 trở lên.'));
        if (Copy(tls.KeyInfo, 1, 4) = 'RSA ') and
          (StrToIntDef(Copy(tls.KeyInfo, 5, Pos(' bit', tls.KeyInfo) - 5), 4096) < 2048) then
          Add(svMedium, True, TLS_PORTS[k], 'TLS_WEAKKEY', _('Khoá RSA dưới 2048 bit'),
            _('Khoá công khai') + ': ' + tls.KeyInfo, _('Tạo khoá mới ít nhất RSA 2048 bit (hoặc EC P-256) và cấp lại chứng chỉ.'));
      end;
    if Ctx.Stopped then
      Exit;

    // ---- phần mềm cũ theo banner ----
    for i := 0 to banners.Count - 1 do
    begin
      old := OldSoftware(banners.ValueFromIndex[i]);
      if old <> '' then
        Add(svMedium, False, StrToIntDef(banners.Names[i], 0), 'OLD_SW',
          Format(_('Phần mềm cũ: %s – nghi ngờ, cần kiểm tra bản vá'), [old]),
          _('Banner') + ': ' + Clean(banners.ValueFromIndex[i], 100) + ' · ' +
          _('Phiên bản theo banner có thể đã được nhà phân phối vá ngược.'),
          _('Cập nhật lên bản đang được hỗ trợ hoặc xác nhận gói đã vá với nhà cung cấp.'));
    end;

    // ---- UPnP / SNMP (thông tin) ----
    srv := '';
    upSev := svInfo;
    if D.Kind = dkRouter then
      upSev := svLow;
    if act and (Has(1900) or (D.Kind in [dkRouter, dkIot, dkCamera, dkPrinter, dkNas, dkNetwork])) and
      SsdpProbe(ip, Min(tmo, 1000), srv) then
      Add(upSev, True, 1900, 'UPNP',
        _('UPnP / SSDP đang bật'), Clean(srv, 100),
        _('Router: tắt UPnP nếu không cần (phần mềm trong mạng tự mở cổng ra Internet được). Thiết bị khác: tắt nếu không dùng.'))
    else if Has(1900) then
      Add(svInfo, False, 1900, 'UPNP', _('Cổng UPnP / SSDP (1900) đang mở'), '',
        _('Tắt UPnP nếu không cần.'));
    if Has(161) then
      Add(svInfo, False, 161, 'SNMP', _('SNMP đang mở'), _('tNetKit không thử chuỗi community (không dò mật khẩu).'),
        _('Dùng SNMPv3 có xác thực; bỏ community mặc định "public" / "private", chỉ cho máy giám sát truy vấn.'));
  finally
    banners.Free;
  end;
end;

constructor TAuditWorker.Create(ACtx: TAuditCtx);
begin
  FCtx := ACtx;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TAuditWorker.Execute;
var
  i, n: Integer;
  f: TFindingArray;
  d: TDevice;
begin
  while not FCtx.Stopped do
  begin
    i := InterLockedIncrement(FCtx.Next) - 1;
    if i > High(FCtx.Devs) then
      Break;
    d := FCtx.Devs[i];
    if (d = nil) or not d.Alive then
      Continue;
    try
      AuditOne(d, FCtx, f);
    except
      on E: Exception do
        SetLength(f, 0);
    end;
    FCtx.AddAll(f);
    n := InterLockedIncrement(FCtx.Done);
    FCtx.Say(Format(_('Đã kiểm tra %s (%d/%d) – %d phát hiện'), [d.IpText, n, FCtx.Total, Length(f)]));
  end;
end;

function SevRank(const A: TFinding): Integer;
begin
  Result := Ord(A.Severity) * 2 + Ord(A.Verified);
end;

function IpKey(const Ip: string): QWord;
var
  a: TIPv4;
begin
  if StrToIp(Ip, a) then
    Result := a
  else
    Result := High(LongWord) + QWord(1);
end;

function LessF(const A, B: TFinding): Boolean;
begin
  if SevRank(A) <> SevRank(B) then
    Exit(SevRank(A) > SevRank(B));
  if IpKey(A.Ip) <> IpKey(B.Ip) then
    Exit(IpKey(A.Ip) < IpKey(B.Ip));
  Result := A.Port < B.Port;
end;

procedure SortFindings(var F: TFindingArray);
var
  i, j: Integer;
  t: TFinding;
begin
  // chèn – vài trăm phát hiện là cùng
  for i := 1 to High(F) do
  begin
    t := F[i];
    j := i - 1;
    while (j >= 0) and LessF(t, F[j]) do
    begin
      F[j + 1] := F[j];
      Dec(j);
    end;
    F[j + 1] := t;
  end;
end;

function AuditDevices(const Devs: TDeviceArray; const Opt: TAuditOptions; Emit: TEmitProc; Stop: PBoolean): TFindingArray;
var
  ctx: TAuditCtx;
  workers: array of TAuditWorker;
  i, alive: Integer;
begin
  SockInit;
  Result := nil;
  alive := 0;
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and Devs[i].Alive then
      Inc(alive);
  if alive = 0 then
    Exit;
  ctx := TAuditCtx.Create;
  try
    InitCriticalSection(ctx.Lock);
    ctx.Devs := Devs;
    ctx.Opt := Opt;
    ctx.Emit := Emit;
    ctx.Stop := Stop;
    ctx.Next := 0;
    ctx.Done := 0;
    ctx.Total := alive;
    ctx.Say(Format(_('Kiểm tra an toàn %d thiết bị (chỉ đọc, không đăng nhập)…'), [alive]));
    SetLength(workers, Min(6, alive));
    for i := 0 to High(workers) do
      workers[i] := TAuditWorker.Create(ctx);
    for i := 0 to High(workers) do
    begin
      workers[i].WaitFor;
      workers[i].Free;
    end;
    Result := ctx.Res;
    SortFindings(Result);
    DoneCriticalSection(ctx.Lock);
  finally
    ctx.Free;
  end;
end;

{ ================= điểm ================= }

function DeviceScore(const F: TFindingArray; const Ip: string): Integer;
var
  i: Integer;
begin
  Result := 100;
  for i := 0 to High(F) do
    if F[i].Ip = Ip then
      case F[i].Severity of
        svHigh: Dec(Result, IfThen(F[i].Verified, 40, 25));
        svMedium: Dec(Result, IfThen(F[i].Verified, 15, 10));
        svLow: Dec(Result, IfThen(F[i].Verified, 5, 3));
      end;
  if Result < 0 then
    Result := 0;
end;

function GradeOf(Score: Integer): string;
begin
  if Score >= 90 then
    Result := 'A'
  else if Score >= 75 then
    Result := 'B'
  else if Score >= 60 then
    Result := 'C'
  else if Score >= 40 then
    Result := 'D'
  else
    Result := 'F';
end;

{ ================= HTML ================= }

function H(const V: string): string;
begin
  Result := StringReplace(V, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function SevClass(S: TSeverity): string;
begin
  case S of
    svHigh: Result := 'h';
    svMedium: Result := 'm';
    svLow: Result := 'l';
  else
    Result := 'i';
  end;
end;

function FindingsHtml(const F: TFindingArray): string;
var
  sb: TStringList;
  cnt: array[TSeverity] of Integer;
  sv: TSeverity;
  i, j, sc: Integer;
  ips: TStringList;
  fs: TFindingArray;
  nm: string;
begin
  fs := Copy(F);
  SortFindings(fs);
  for sv := Low(TSeverity) to High(TSeverity) do
    cnt[sv] := 0;
  for i := 0 to High(fs) do
    Inc(cnt[fs[i].Severity]);
  sb := TStringList.Create;
  ips := TStringList.Create;
  try
    sb.Add('<section class="tnk-audit"><style>' +
      '.tnk-audit .sv{display:inline-block;min-width:74px;padding:2px 8px;border-radius:6px;font:600 12px "Chakra Petch",sans-serif;text-align:center;color:#fff}' +
      '.tnk-audit .sv.h{background:#DC2626}.tnk-audit .sv.m{background:#D97706}.tnk-audit .sv.l{background:#2563EB}.tnk-audit .sv.i{background:#64748B}' +
      '.tnk-audit .ok{color:#3E8C66;font-weight:600}.tnk-audit .q{color:#64748B;font-style:italic}' +
      '.tnk-audit td small{display:block;color:#64748B;margin-top:2px}.tnk-audit .fix{color:#0F172A}' +
      '.tnk-audit .g{font:700 18px "Chakra Petch",sans-serif}.tnk-audit .gA,.tnk-audit .gB{color:#3E8C66}' +
      '.tnk-audit .gC{color:#D97706}.tnk-audit .gD,.tnk-audit .gF{color:#DC2626}' +
      '.tnk-audit p.note{color:#64748B;font-size:12px}</style>');   {noi18n}
    sb.Add('<h2>' + H(_('Kiểm tra an toàn')) + '</h2>');
    sb.Add('<div class="kpi">');
    for sv := High(TSeverity) downto Low(TSeverity) do
      sb.Add('<div><b>' + IntToStr(cnt[sv]) + '</b><span class="sv ' + SevClass(sv) + '">' + H(SeverityName(sv)) +
        '</span></div>');
    sb.Add('</div>');
    if Length(fs) = 0 then
      sb.Add('<p class="ok">' + H(_('Không có phát hiện nào.')) + '</p>')
    else
    begin
      // điểm theo thiết bị
      for i := 0 to High(fs) do
        if ips.IndexOf(fs[i].Ip) < 0 then
          ips.Add(fs[i].Ip);
      sb.Add('<table><tr><th>' + H(_('Địa chỉ IP')) + '</th><th>' + H(_('Tên')) + '</th><th>' + H(_('Điểm')) +
        '</th><th>' + H(_('Xếp loại')) + '</th></tr>');
      for i := 0 to ips.Count - 1 do
      begin
        sc := DeviceScore(fs, ips[i]);
        nm := '';
        for j := 0 to High(fs) do
          if (fs[j].Ip = ips[i]) and (fs[j].Host <> '') then
          begin
            nm := fs[j].Host;
            Break;
          end;
        sb.Add('<tr><td class="m">' + H(ips[i]) + '</td><td>' + H(nm) + '</td><td class="m">' + IntToStr(sc) +
          '/100</td><td><span class="g g' + GradeOf(sc) + '">' + GradeOf(sc) + '</span></td></tr>');
      end;
      sb.Add('</table><h2>' + H(_('Chi tiết phát hiện')) + '</h2>');
      sb.Add('<table><tr><th>' + H(_('Mức')) + '</th><th>' + H(_('Địa chỉ IP')) + '</th><th>' + H(_('Cổng')) +
        '</th><th>' + H(_('Vấn đề')) + '</th><th>' + H(_('Trạng thái')) + '</th><th>' + H(_('Khuyến nghị')) + '</th></tr>');
      for i := 0 to High(fs) do
        sb.Add('<tr><td><span class="sv ' + SevClass(fs[i].Severity) + '">' + H(SeverityName(fs[i].Severity)) +
          '</span></td><td class="m">' + H(fs[i].Ip) + IfThen(fs[i].Host <> '', '<small>' + H(fs[i].Host) + '</small>', '') +
          '</td><td class="m">' + IfThen(fs[i].Port > 0, IntToStr(fs[i].Port), '–') + '</td><td><b>' + H(fs[i].Title) +
          '</b>' + IfThen(fs[i].Detail <> '', '<small>' + H(fs[i].Detail) + '</small>', '') + '</td><td>' +
          IfThen(fs[i].Verified, '<span class="ok">' + H(_('Đã xác nhận')) + '</span>',
            '<span class="q">' + H(_('Nghi ngờ')) + '</span>') + '</td><td class="fix">' + H(fs[i].Fix) + '</td></tr>');
      sb.Add('</table>');
    end;
    sb.Add('<p class="note">' + H(_('Kiểm tra chỉ đọc: không đăng nhập, không thử mật khẩu, không thay đổi thiết bị.')) + ' ' +
      H(_('"Nghi ngờ" = suy ra từ cổng mở / banner, cần kiểm tra thêm.')) + '</p></section>');
    Result := sb.Text;
  finally
    ips.Free;
    sb.Free;
  end;
end;

{ ================= dòng lệnh ================= }

procedure RunAudit(const Devs: TDeviceArray; Emit: TEmitProc; Stop: PBoolean);
var
  f: TFindingArray;
  ips: TStringList;
  i, j, sc: Integer;
  cnt: array[TSeverity] of Integer;
  sv: TSeverity;
  line, host: string;

  procedure Say(const V: string);
  begin
    if Assigned(Emit) then
      Emit(V);
  end;

begin
  f := AuditDevices(Devs, DefaultAuditOptions, Emit, Stop);
  for sv := Low(TSeverity) to High(TSeverity) do
    cnt[sv] := 0;
  for i := 0 to High(f) do
    Inc(cnt[f[i].Severity]);
  Say('');
  Say(Format(_('Kết quả kiểm tra an toàn: %d cao · %d trung bình · %d thấp · %d thông tin'),
    [cnt[svHigh], cnt[svMedium], cnt[svLow], cnt[svInfo]]));
  if (Stop <> nil) and Stop^ then
    Say(_('(đã dừng giữa chừng – kết quả chưa đầy đủ)'));
  if Length(f) = 0 then
  begin
    Say(_('Không có phát hiện nào.'));
    Exit;
  end;
  ips := TStringList.Create;
  try
    // nhóm theo thiết bị, thiết bị điểm thấp trước
    for i := 0 to High(f) do
      if ips.IndexOf(f[i].Ip) < 0 then
        ips.AddObject(f[i].Ip, TObject(PtrInt(DeviceScore(f, f[i].Ip))));
    for i := 0 to ips.Count - 1 do
    begin
      sc := Integer(PtrInt(ips.Objects[i]));
      host := '';
      for j := 0 to High(f) do
        if (f[j].Ip = ips[i]) and (f[j].Host <> '') then
        begin
          host := ' (' + f[j].Host + ')';
          Break;
        end;
      Say('');
      Say(Format('%s%s  –  %s %d/100 · %s', [ips[i], host, _('điểm'), sc, GradeOf(sc)]));   {noi18n}
      for j := 0 to High(f) do
        if f[j].Ip = ips[i] then
        begin
          line := '  [' + PadU(SeverityName(f[j].Severity), 10) + '] ' +
            PadU(IfThen(f[j].Port > 0, IntToStr(f[j].Port), '-'), 6) + f[j].Title;
          line := line + ' – ' + IfThen(f[j].Verified, _('đã xác nhận'), _('nghi ngờ'));
          Say(line);
          if f[j].Detail <> '' then
            Say('      ' + f[j].Detail);
          Say('      → ' + f[j].Fix);
        end;
    end;
    Say('');
    Say(_('Kiểm tra chỉ đọc: không đăng nhập, không thử mật khẩu, không thay đổi thiết bị.'));
  finally
    ips.Free;
  end;
end;

end.
