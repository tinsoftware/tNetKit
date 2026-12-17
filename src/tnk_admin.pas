{ tNetKit – thao tác CẦN QUYỀN QUẢN TRỊ trên máy này (lõi, không phụ thuộc LCL).
  Nguyên tắc (tNetKit vẫn chạy KHÔNG cần quyền quản trị):
  · mỗi thao tác hiện trước lệnh sẽ chạy (Preview) và hỏi quyền từng lần: Windows – hộp UAC của hệ thống (ShellExecuteEx "runas");
    Linux – pkexec (polkit). Không lưu mật khẩu, không chạy ngầm, không cài dịch vụ.
  · Windows: lệnh PowerShell truyền bằng -EncodedCommand (không ghi tệp .ps1 → không ai tráo được nội dung lúc chờ UAC).
  · Đổi IP / DNS theo kiểu "commit confirmed" (như Cisco / Juniper): áp dụng → chờ người dùng bấm GIỮ THAY ĐỔI trong N giây
    → không bấm (mất kết nối, cấu hình sai) thì TỰ HOÀN TÁC về cấu hình cũ. Việc hoàn tác chạy trong chính tiến trình đã có quyền.
  · Mọi thao tác ghi audit.log (AuditLog). Giá trị người dùng nhập được kiểm tra (IP, số) trước khi ghép vào lệnh. }
unit tnk_admin;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net, tnk_host;

type
  TIpConfig = record
    Dhcp: Boolean;
    Ip: string;
    Prefix: Integer;
    Gateway: string;
    DnsAuto: Boolean;
    Dns: TStringArray;
  end;

  TNetProfile = record
    Name: string;
    Cfg: TIpConfig;
  end;
  TNetProfileArray = array of TNetProfile;

  TAdminAction = record
    Id, Title: string;
    Preview: string;        // lệnh hiển thị cho người dùng (đọc được)
    Script: string;         // nội dung thực thi (PowerShell / sh)
    NeedAdmin: Boolean;
    ConfirmSecs: Integer;   // > 0: commit confirmed
    Supported: Boolean;
    Note: string;           // lưu ý (cần khởi động lại…)
  end;

  TAdminPhase = (apRunning, apApplied, apDone);

  { chạy một thao tác ở luồng nền; giao diện hỏi Phase / Ok / Output theo đồng hồ }
  TAdminJob = class(TThread)
  private
    FAct: TAdminAction;
    FTag, FDir: string;
    function ResFile: string;
    function AppliedFile: string;
    function OkFile: string;
    function NoFile: string;
    procedure LineOut(const Line: string);
  protected
    procedure Execute; override;
  public
    Phase: TAdminPhase;
    Ok, Cancelled: Boolean;
    Kept: string;           // kept / reverted (commit confirmed)
    Output: string;
    AppliedAt: TDateTime;
    constructor Create(const A: TAdminAction);
    procedure Confirm;      // GIỮ THAY ĐỔI
    procedure Revert;       // hoàn tác ngay
    property Action: TAdminAction read FAct;
  end;

const
  DNS_PRESETS: array[0..5, 0..2] of string = (  {noi18n}
    ('Cloudflare', '1.1.1.1', '1.0.0.1'),  {noi18n}
    ('Google', '8.8.8.8', '8.8.4.4'),  {noi18n}
    ('Quad9', '9.9.9.9', '149.112.112.112'),  {noi18n}
    ('AdGuard', '94.140.14.14', '94.140.15.15'),  {noi18n}
    ('Cloudflare Family', '1.1.1.3', '1.0.0.3'),  {noi18n}
    ('OpenDNS', '208.67.222.222', '208.67.220.220'));  {noi18n}

{ "192.168.1.50/24" · "192.168.1.50 255.255.255.0" · "192.168.1.50" (→ /24) }
function ParseIpInput(const Txt: string; out Ip: TIPv4; out Prefix: Integer): Boolean;
function ValidIpList(const Txt: string; out L: TStringArray; out Bad: string): Boolean;
function CheckIpConfig(const C: TIpConfig; out Err: string): Boolean;
{ IP đã có máy dùng? (ping + ARP, không cần quyền) – Mac = MAC của máy đang giữ IP nếu biết }
function IpInUse(const Ip: string; out Mac: string): Boolean;

function ActSetIp(A: THostAdapter; const C: TIpConfig; ConfirmSecs: Integer): TAdminAction;
function ActEnable(A: THostAdapter; Enable: Boolean): TAdminAction;
function ActRestart(A: THostAdapter): TAdminAction;
function ActRenew(A: THostAdapter): TAdminAction;
function ActFlushDns: TAdminAction;
function ActResetStack: TAdminAction;
function ActProfile(A: THostAdapter; MakePrivate: Boolean): TAdminAction;
function ActDiscovery(Enable: Boolean): TAdminAction;
function ActAdvSet(A: THostAdapter; const Keyword, RegValue, Display: string): TAdminAction;
function ActSmbSessions: TAdminAction;
function ActRescan: TAdminAction;
function ActWuSearch: TAdminAction;
function ActWuInstall(const Ids: TStringArray): TAdminAction;
{ mở cổng tường lửa cho bộ nhận syslog / SNMP trap (chỉ hồ sơ Domain + Private, chỉ cho chương trình tNetKit) }
function ActLogPorts(SyslogPort, TrapPort: Integer; Tcp: Boolean): TAdminAction;
{ mở cổng TCP cho máy nhận kiểm kê từ agent (chỉ Domain + Private, chỉ cho chương trình tNetKit) }
function ActInvPort(Port: Integer): TAdminAction;
{ mở cổng tường lửa chung (chỉ Domain + Private, chỉ cho chương trình tNetKit): Proto 'UDP' / 'TCP' }
function ActFwPorts(const Id, Rule, Title, Proto: string; const Ports: array of Integer): TAdminAction;
{ máy nhận lưu lượng NetFlow / IPFIX + sFlow (UDP) }
function ActFlowPorts(NfPort, SfPort: Integer): TAdminAction;
{ máy nhận sao lưu cấu hình: TFTP (UDP) + HTTP (TCP); cổng 0 = bỏ }
function ActCfgPorts(TftpPort, HttpPort: Integer): TAdminAction;
{ quên một hồ sơ Wi-Fi đã lưu (AllUsers: hồ sơ dùng chung mọi người dùng – Windows cần quyền quản trị) }
function ActWifiForget(const Name: string; AllUsers: Boolean): TAdminAction;
{ đọc khoá Wi-Fi khi Windows / NetworkManager chỉ cho quản trị viên – đầu ra có dòng "KEY=<khoá>" (không ghi nhật ký) }
function ActWifiKey(const Name: string): TAdminAction;
{ chặn / bỏ chặn một chương trình ra mạng bằng tường lửa Windows (quy tắc Outbound + Inbound "tNetKit – chặn <tên>") }
function ActBlockApp(const ExePath: string): TAdminAction;
function ActUnblockApp(const ExePath: string): TAdminAction;
{ Nguồn & đánh thức: hibernate-on · waketimers-on · waketimers-dc-on · faststartup-off · wake-on:<thiết bị> · wake-off:<thiết bị> }
function ActPowerFix(const Fix: string): TAdminAction;
{ Linux (rtcwake) / macOS (pmset): ngủ ngay, dậy lúc WakeAt (giờ máy) }
function ActSleepUntil(Hibernate: Boolean; WakeAt: TDateTime): TAdminAction;

procedure LoadProfiles(out L: TNetProfileArray);
procedure SaveProfiles(const L: TNetProfileArray);
function ProfileText(const C: TIpConfig): string;

implementation

uses
  StrUtils, Math, DateUtils, fpjson, jsonparser, tnk_sys, tnk_i18n, tnk_sock, tnk_model
  {$IFDEF WINDOWS}, Windows, ShellApi, ActiveX{$ENDIF}
  {$IFDEF UNIX}, BaseUnix{$ENDIF};

{ ---------- kiểm tra dữ liệu nhập ---------- }

function ParseIpInput(const Txt: string; out Ip: TIPv4; out Prefix: Integer): Boolean;
var
  t: string;
  p: Integer;
  m: TIPv4;
begin
  Result := False;
  Prefix := 24;
  t := Trim(Txt);
  p := Pos('/', t);
  if p > 0 then
  begin
    Prefix := StrToIntDef(Trim(Copy(t, p + 1, 3)), -1);
    if (Prefix < 1) or (Prefix > 32) then
      Exit;
    t := Trim(Copy(t, 1, p - 1));
  end
  else
  begin
    p := Pos(' ', t);
    if p > 0 then
    begin
      if not StrToIp(Trim(Copy(t, p + 1, MaxInt)), m) then
        Exit;
      Prefix := MaskToPrefix(m);
      if Prefix < 1 then
        Exit;
      t := Trim(Copy(t, 1, p - 1));
    end;
  end;
  Result := StrToIp(t, Ip) and (Ip <> 0);
end;

function IsIp6Text(const S: string): Boolean;
var
  i: Integer;
begin
  Result := (Pos(':', S) > 0) and (Length(S) <= 45);
  for i := 1 to Length(S) do
    if not (S[i] in ['0'..'9', 'a'..'f', 'A'..'F', ':', '.']) then
      Exit(False);
end;

function ValidIpList(const Txt: string; out L: TStringArray; out Bad: string): Boolean;
var
  parts: TStringArray;
  i: Integer;
  v: TIPv4;
  t: string;
begin
  L := nil;
  Bad := '';
  parts := Txt.Split([',', ';', ' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
  for i := 0 to High(parts) do
  begin
    t := Trim(parts[i]);
    if StrToIp(t, v) or IsIp6Text(t) then
    begin
      SetLength(L, Length(L) + 1);
      L[High(L)] := t;
    end
    else
    begin
      Bad := t;
      Exit(False);
    end;
  end;
  Result := True;
end;

function CheckIpConfig(const C: TIpConfig; out Err: string): Boolean;
var
  ip, gw, m: TIPv4;
  pfx, i: Integer;
  bad: string;
  l: TStringArray;
begin
  Err := '';
  Result := False;
  if not C.Dhcp then
  begin
    if not ParseIpInput(C.Ip + '/' + IntToStr(C.Prefix), ip, pfx) then
    begin
      Err := _('Địa chỉ IP không hợp lệ.');
      Exit;
    end;
    m := PrefixToMask(pfx);
    if (pfx <= 30) and (((ip and not m) = 0) or ((ip and not m) = not m)) then
    begin
      Err := _('Không dùng được địa chỉ mạng hoặc địa chỉ broadcast cho máy.');
      Exit;
    end;
    if C.Gateway <> '' then
    begin
      if not StrToIp(C.Gateway, gw) then
      begin
        Err := _('Gateway không hợp lệ.');
        Exit;
      end;
      if (gw and m) <> (ip and m) then
      begin
        Err := _('Gateway phải nằm cùng mạng con với địa chỉ IP.');
        Exit;
      end;
      if gw = ip then
      begin
        Err := _('Gateway trùng với địa chỉ IP của máy.');
        Exit;
      end;
    end;
  end;
  if not C.DnsAuto then
  begin
    if Length(C.Dns) = 0 then
    begin
      Err := _('Nhập ít nhất một máy chủ DNS, hoặc chọn DNS tự động.');
      Exit;
    end;
    for i := 0 to High(C.Dns) do
      if not ValidIpList(C.Dns[i], l, bad) then
      begin
        Err := _('DNS không hợp lệ: ') + bad;
        Exit;
      end;
  end;
  Result := True;
end;

function IpInUse(const Ip: string; out Mac: string): Boolean;
var
  v: TIPv4;
  ms, ttl, i: Integer;
  {$IFNDEF WINDOWS}
  sl: TStringList;
  {$ENDIF}
begin
  Mac := '';
  Result := False;
  if not StrToIp(Ip, v) then
    Exit;
  for i := 1 to 2 do
    if IcmpPing(v, 600, ms, ttl) = 0 then
      Result := True;
  {$IFDEF WINDOWS}
  Mac := ArpLookup(v);
  {$ELSE}
  sl := TStringList.Create;
  try
    ReadArpTable(sl);
    Mac := sl.Values[Ip];
  finally
    sl.Free;
  end;
  {$ENDIF}
  if Mac <> '' then
    Result := True;
end;

{ ---------- khung chạy ---------- }

function NewAct(const Id, Title: string): TAdminAction;
begin
  Result := Default(TAdminAction);
  Result.Id := Id;
  Result.Title := Title;
  Result.NeedAdmin := True;
  Result.Supported := True;
end;

function Unsupported(const Id, Title: string): TAdminAction;
begin
  Result := NewAct(Id, Title);
  Result.Supported := False;
  Result.Note := _('Chưa hỗ trợ trên hệ điều hành này.');
end;

function ShQuote(const S: string): string;
begin
  Result := '''' + StringReplace(S, '''', '''"''"''', [rfReplaceAll]) + '''';
end;

function DnsJoin(const L: TStringArray; const Sep: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(L) do
    Result := Result + IfThen(i > 0, Sep, '') + L[i];
end;

function ProfileText(const C: TIpConfig): string;
begin
  if C.Dhcp then
    Result := _('IP tự động (DHCP)')
  else
    Result := C.Ip + '/' + IntToStr(C.Prefix) + IfThen(C.Gateway <> '', ' · gateway ' + C.Gateway, '');  {noi18n}
  if C.DnsAuto then
    Result := Result + ' · ' + _('DNS tự động')
  else
    Result := Result + ' · DNS ' + DnsJoin(C.Dns, ', ');  {noi18n}
end;

{$IFDEF WINDOWS}
function PsArr(const L: TStringArray): string;
var
  i: Integer;
begin
  Result := '@(';
  for i := 0 to High(L) do
    Result := Result + IfThen(i > 0, ',', '') + PsQuote(L[i]);
  Result := Result + ')';
end;
{$ENDIF}

{ ---------- các thao tác ---------- }

function ActSetIp(A: THostAdapter; const C: TIpConfig; ConfirmSecs: Integer): TAdminAction;
var
  sc, nw: string;
begin
  Result := NewAct('ip_set', Format(_('Đổi cấu hình IP của card "%s"'), [A.Name]));
  Result.ConfirmSecs := ConfirmSecs;
  {$IFDEF WINDOWS}
  if C.Dhcp then
    Result.Preview := 'Set-NetIPInterface -InterfaceIndex ' + IntToStr(A.Index) + ' -Dhcp Enabled'  {noi18n}
  else
    Result.Preview := 'New-NetIPAddress -InterfaceIndex ' + IntToStr(A.Index) + ' -IPAddress ' + C.Ip + ' -PrefixLength ' +  {noi18n}
      IntToStr(C.Prefix) + IfThen(C.Gateway <> '', ' -DefaultGateway ' + C.Gateway, '');  {noi18n}
  if C.DnsAuto then
    Result.Preview := Result.Preview + LineEnding + 'Set-DnsClientServerAddress -InterfaceIndex ' + IntToStr(A.Index) +  {noi18n}
      ' -ResetServerAddresses'  {noi18n}
  else
    Result.Preview := Result.Preview + LineEnding + 'Set-DnsClientServerAddress -InterfaceIndex ' + IntToStr(A.Index) +  {noi18n}
      ' -ServerAddresses ' + DnsJoin(C.Dns, ',');  {noi18n}
  nw := '[ordered]@{dhcp=' + IfThen(C.Dhcp, '$true', '$false') + ';ip=' + PsQuote(C.Ip) + ';p=' + IntToStr(C.Prefix) +  {noi18n}
    ';gw=' + PsQuote(C.Gateway) + ';dnsauto=' + IfThen(C.DnsAuto, '$true', '$false') + ';dns=' + PsArr(C.Dns) + '}';  {noi18n}
  sc :=
    '$i=' + IntToStr(A.Index) + LineEnding +  {noi18n}
    '$g=(Get-NetAdapter -InterfaceIndex $i).InterfaceGuid' + LineEnding +  {noi18n}
    '$ns=(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$g").NameServer' + LineEnding +  {noi18n}
    '$m=@(Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -PrefixOrigin Manual -EA SilentlyContinue)[0]' + LineEnding +  {noi18n}
    '$old=[ordered]@{dhcp=("$((Get-NetIPInterface -InterfaceIndex $i -AddressFamily IPv4).Dhcp)" -eq ''Enabled'');' +  {noi18n}
    'ip="$($m.IPAddress)";p=[int]$m.PrefixLength;gw="$(@(Get-NetRoute -InterfaceIndex $i -DestinationPrefix ''0.0.0.0/0'' -EA SilentlyContinue)[0].NextHop)";' +  {noi18n}
    'dnsauto=[string]::IsNullOrEmpty($ns);dns=@((Get-DnsClientServerAddress -InterfaceIndex $i -AddressFamily IPv4).ServerAddresses)}' + LineEnding +  {noi18n}
    'function Apply($c){' + LineEnding +  {noi18n}
    ' Remove-NetRoute -InterfaceIndex $i -DestinationPrefix ''0.0.0.0/0'' -Confirm:$false -EA SilentlyContinue' + LineEnding +  {noi18n}
    ' Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -EA SilentlyContinue | Remove-NetIPAddress -Confirm:$false -EA SilentlyContinue' + LineEnding +  {noi18n}
    ' if($c.dhcp){ Set-NetIPInterface -InterfaceIndex $i -Dhcp Enabled; ipconfig /renew "$((Get-NetAdapter -InterfaceIndex $i).Name)" | Out-Null }' + LineEnding +  {noi18n}
    ' else { Set-NetIPInterface -InterfaceIndex $i -Dhcp Disabled; if($c.gw){ New-NetIPAddress -InterfaceIndex $i -IPAddress $c.ip -PrefixLength $c.p -DefaultGateway $c.gw | Out-Null } else { New-NetIPAddress -InterfaceIndex $i -IPAddress $c.ip -PrefixLength $c.p | Out-Null } }' + LineEnding +  {noi18n}
    ' if($c.dnsauto){ Set-DnsClientServerAddress -InterfaceIndex $i -ResetServerAddresses } else { Set-DnsClientServerAddress -InterfaceIndex $i -ServerAddresses $c.dns }' + LineEnding +  {noi18n}
    '}' + LineEnding +  {noi18n}
    'L ("Cũ: " + ($old|ConvertTo-Json -Compress))' + LineEnding +  {noi18n}
    'Apply ' + nw + LineEnding +  {noi18n}
    'L "Đã áp dụng."' + LineEnding +  {noi18n}
    '$script:RESTORE={ Apply $old }';  {noi18n}
  Result.Script := sc;
  {$ELSE}
  {$IFDEF LINUX}
  if FindTool('nmcli') = '' then
  begin
    Result := Unsupported('ip_set', Result.Title);
    Result.Note := _('Cần NetworkManager (nmcli) để đổi cấu hình IP.');
    Exit;
  end;
  if C.Dhcp then
    nw := 'ipv4.method auto ipv4.addresses "" ipv4.gateway ""'  {noi18n}
  else
    nw := 'ipv4.method manual ipv4.addresses ' + ShQuote(C.Ip + '/' + IntToStr(C.Prefix)) + ' ipv4.gateway ' + ShQuote(C.Gateway);  {noi18n}
  if C.DnsAuto then
    nw := nw + ' ipv4.dns "" ipv4.ignore-auto-dns no'  {noi18n}
  else
    nw := nw + ' ipv4.dns ' + ShQuote(DnsJoin(C.Dns, ' ')) + ' ipv4.ignore-auto-dns yes';  {noi18n}
  Result.Preview := 'nmcli connection modify "<' + A.Name + '>" ' + nw + LineEnding + 'nmcli connection up "<' + A.Name + '>"';  {noi18n}
  Result.Script :=
    'DEV=' + ShQuote(A.Name) + LineEnding +  {noi18n}
    'CON=$(nmcli -g GENERAL.CONNECTION device show "$DEV")' + LineEnding +  {noi18n}
    '[ -z "$CON" ] && { echo "Không tìm thấy kết nối NetworkManager của $DEV"; exit 3; }' + LineEnding +  {noi18n}
    'OM=$(nmcli -g ipv4.method con show "$CON"); OA=$(nmcli -g ipv4.addresses con show "$CON"); OG=$(nmcli -g ipv4.gateway con show "$CON")' + LineEnding +  {noi18n}
    'OD=$(nmcli -g ipv4.dns con show "$CON" | tr "," " "); OI=$(nmcli -g ipv4.ignore-auto-dns con show "$CON")' + LineEnding +  {noi18n}
    'restore() { nmcli con mod "$CON" ipv4.method "$OM" ipv4.addresses "$OA" ipv4.gateway "$OG" ipv4.dns "$OD" ipv4.ignore-auto-dns "$OI"; nmcli con up "$CON" >/dev/null; }' + LineEnding +  {noi18n}
    'echo "Cũ: $OM $OA $OG DNS $OD"' + LineEnding +  {noi18n}
    'nmcli con mod "$CON" ' + nw + ' && nmcli con up "$CON" >/dev/null && echo "Đã áp dụng."';  {noi18n}
  {$ELSE}
  Result := Unsupported('ip_set', Result.Title);
  {$ENDIF}
  {$ENDIF}
end;

function ActEnable(A: THostAdapter; Enable: Boolean): TAdminAction;
begin
  Result := NewAct(IfThen(Enable, 'nic_on', 'nic_off'), Format(IfThen(Enable, _('Bật card "%s"'), _('Tắt card "%s"')), [A.Name]));  {noi18n}
  {$IFDEF WINDOWS}
  Result.Preview := IfThen(Enable, 'Enable-NetAdapter', 'Disable-NetAdapter') + ' -Name ' + PsQuote(A.Name) + ' -Confirm:$false';  {noi18n}
  Result.Script := Result.Preview + LineEnding + 'L "OK"';  {noi18n}
  {$ELSE}
  Result.Preview := 'ip link set dev ' + A.Name + IfThen(Enable, ' up', ' down');  {noi18n}
  Result.Script := 'ip link set dev ' + ShQuote(A.Name) + IfThen(Enable, ' up', ' down') + ' && echo OK';  {noi18n}
  {$ENDIF}
end;

function ActRestart(A: THostAdapter): TAdminAction;
begin
  Result := NewAct('nic_restart', Format(_('Khởi động lại card "%s"'), [A.Name]));
  {$IFDEF WINDOWS}
  Result.Preview := 'Restart-NetAdapter -Name ' + PsQuote(A.Name) + ' -Confirm:$false';  {noi18n}
  Result.Script := Result.Preview + LineEnding + 'L "OK"';  {noi18n}
  {$ELSE}
  Result.Preview := 'ip link set dev ' + A.Name + ' down; ip link set dev ' + A.Name + ' up';  {noi18n}
  Result.Script := 'ip link set dev ' + ShQuote(A.Name) + ' down; sleep 1; ip link set dev ' + ShQuote(A.Name) + ' up && echo OK';  {noi18n}
  {$ENDIF}
end;

function ActRenew(A: THostAdapter): TAdminAction;
begin
  Result := NewAct('dhcp_renew', Format(_('Xin lại địa chỉ IP (DHCP) cho card "%s"'), [A.Name]));
  {$IFDEF WINDOWS}
  Result.Preview := 'ipconfig /release "' + A.Name + '"' + LineEnding + 'ipconfig /renew "' + A.Name + '"';  {noi18n}
  Result.Script := 'ipconfig /release ' + PsQuote(A.Name) + ' | Out-Null' + LineEnding +  {noi18n}
    'L (ipconfig /renew ' + PsQuote(A.Name) + ' | Out-String)';  {noi18n}
  {$ELSE}
  if FindTool('nmcli') <> '' then
  begin
    Result.Preview := 'nmcli device reapply ' + A.Name;  {noi18n}
    Result.Script := 'nmcli device reapply ' + ShQuote(A.Name) + ' || nmcli device connect ' + ShQuote(A.Name);  {noi18n}
  end
  else
  begin
    Result.Preview := 'dhclient -r ' + A.Name + '; dhclient ' + A.Name;  {noi18n}
    Result.Script := 'dhclient -r ' + ShQuote(A.Name) + '; dhclient ' + ShQuote(A.Name) + ' && echo OK';  {noi18n}
  end;
  {$ENDIF}
end;

function ActFlushDns: TAdminAction;
begin
  Result := NewAct('dns_flush', _('Xóa bộ nhớ đệm DNS'));
  {$IFDEF WINDOWS}
  Result.NeedAdmin := False;
  Result.Preview := 'ipconfig /flushdns';  {noi18n}
  Result.Script := 'L (ipconfig /flushdns | Out-String)';  {noi18n}
  {$ELSE}
  Result.Preview := 'resolvectl flush-caches';  {noi18n}
  Result.Script := 'resolvectl flush-caches && echo OK';  {noi18n}
  {$ENDIF}
end;

function ActResetStack: TAdminAction;
begin
  Result := NewAct('stack_reset', _('Đặt lại Winsock và TCP/IP'));
  {$IFDEF WINDOWS}
  Result.Preview := 'netsh winsock reset' + LineEnding + 'netsh int ip reset';  {noi18n}
  Result.Script := 'L (netsh winsock reset | Out-String)' + LineEnding + 'L (netsh int ip reset | Out-String)';  {noi18n}
  Result.Note := _('Cần khởi động lại máy để hoàn tất. Cấu hình IP tĩnh có thể bị xóa – ghi lại trước khi làm.');
  {$ELSE}
  Result := Unsupported('stack_reset', Result.Title);
  {$ENDIF}
end;

function ActProfile(A: THostAdapter; MakePrivate: Boolean): TAdminAction;
begin
  Result := NewAct('net_profile', Format(IfThen(MakePrivate, _('Đặt mạng của card "%s" là Riêng tư (Private)'),
    _('Đặt mạng của card "%s" là Công cộng (Public)')), [A.Name]));
  {$IFDEF WINDOWS}
  Result.Preview := 'Set-NetConnectionProfile -InterfaceIndex ' + IntToStr(A.Index) + ' -NetworkCategory ' +  {noi18n}
    IfThen(MakePrivate, 'Private', 'Public');  {noi18n}
  Result.Script := Result.Preview + LineEnding + 'L "OK"';  {noi18n}
  {$ELSE}
  if FindTool('firewall-cmd') = '' then
    Exit(Unsupported('net_profile', Result.Title));
  Result.Preview := 'firewall-cmd --zone=' + IfThen(MakePrivate, 'home', 'public') + ' --change-interface=' + A.Name + ' --permanent';  {noi18n}
  Result.Script := 'firewall-cmd --zone=' + IfThen(MakePrivate, 'home', 'public') + ' --change-interface=' + ShQuote(A.Name) +  {noi18n}
    ' --permanent && firewall-cmd --reload && echo OK';  {noi18n}
  {$ENDIF}
end;

function ActDiscovery(Enable: Boolean): TAdminAction;
begin
  Result := NewAct('discovery', IfThen(Enable, _('Bật Network discovery và File and printer sharing cho mạng Riêng tư'),
    _('Tắt Network discovery và File and printer sharing cho mạng Riêng tư')));
  {$IFDEF WINDOWS}
  Result.Preview := 'Get-NetFirewallRule -Group "@FirewallAPI.dll,-32752","@FirewallAPI.dll,-28502" | ? Profile -match Private | ' +  {noi18n}
    IfThen(Enable, 'Enable-NetFirewallRule', 'Disable-NetFirewallRule');  {noi18n}
  Result.Script := '$r=@(Get-NetFirewallRule -Group ''@FirewallAPI.dll,-32752'',''@FirewallAPI.dll,-28502'' | ?{ "$($_.Profile)" -match ''Private|Any'' })' + LineEnding +  {noi18n}
    '$r | ' + IfThen(Enable, 'Enable-NetFirewallRule', 'Disable-NetFirewallRule') + LineEnding +  {noi18n}
    'L ("Số quy tắc: " + $r.Count)';  {noi18n}
  {$ELSE}
  Result := Unsupported('discovery', Result.Title);
  {$ENDIF}
end;

function ActAdvSet(A: THostAdapter; const Keyword, RegValue, Display: string): TAdminAction;
begin
  Result := NewAct('nic_adv', Format(_('Đổi "%s" của card "%s" thành "%s"'), [Keyword, A.Name, Display]));
  {$IFDEF WINDOWS}
  Result.Preview := 'Set-NetAdapterAdvancedProperty -Name ' + PsQuote(A.Name) + ' -RegistryKeyword ' + PsQuote(Keyword) +  {noi18n}
    ' -RegistryValue ' + PsQuote(RegValue);  {noi18n}
  Result.Script := Result.Preview + LineEnding + 'L "OK"';  {noi18n}
  Result.Note := _('Card sẽ mất kết nối vài giây khi áp dụng.');
  {$ELSE}
  Result := Unsupported('nic_adv', Result.Title);
  {$ENDIF}
end;

function ActSmbSessions: TAdminAction;
begin
  Result := NewAct('smb_sessions', _('Xem phiên kết nối và tệp đang mở qua chia sẻ'));
  {$IFDEF WINDOWS}
  Result.Preview := 'Get-SmbSession; Get-SmbOpenFile; Get-SmbShareAccess -Name <từng chia sẻ>';  {noi18n}
  Result.Script :=
    'L "== Phiên kết nối =="' + LineEnding +  {noi18n}
    'L (Get-SmbSession | Select-Object ClientComputerName,ClientUserName,NumOpens,Dialect,SecondsExists | Format-Table -AutoSize | Out-String -Width 200)' + LineEnding +  {noi18n}
    'L "== Tệp đang mở =="' + LineEnding +  {noi18n}
    'L (Get-SmbOpenFile | Select-Object ClientComputerName,ClientUserName,Path | Format-Table -AutoSize | Out-String -Width 250)' + LineEnding +  {noi18n}
    'L "== Quyền chia sẻ =="' + LineEnding +  {noi18n}
    '$sa=@(Get-CimInstance Win32_Share | ForEach-Object { Get-SmbShareAccess -Name $_.Name -ErrorAction SilentlyContinue })' + LineEnding +  {noi18n}
    'if($sa.Count){ L ($sa | Select-Object Name,AccountName,AccessControlType,AccessRight | Format-Table -AutoSize | Out-String -Width 200) } else { L "(không đọc được quyền chia sẻ nào)" }';  {noi18n}
  {$ELSE}
  if FindTool('smbstatus') = '' then
    Exit(Unsupported('smb_sessions', Result.Title));
  Result.Preview := 'smbstatus';  {noi18n}
  Result.Script := 'smbstatus';  {noi18n}
  {$ENDIF}
end;

function ActRescan: TAdminAction;
begin
  Result := NewAct('hw_rescan', _('Quét lại phần cứng (tìm thiết bị / driver mới)'));
  {$IFDEF WINDOWS}
  Result.Preview := 'pnputil /scan-devices';  {noi18n}
  Result.Script := 'L (pnputil /scan-devices | Out-String)';  {noi18n}
  {$ELSE}
  Result.Preview := 'echo 1 > /sys/bus/pci/rescan';  {noi18n}
  Result.Script := 'echo 1 > /sys/bus/pci/rescan && echo OK';  {noi18n}
  {$ENDIF}
end;

function ActWuSearch: TAdminAction;
begin
  Result := NewAct('wu_search', _('Tìm driver mới qua Windows Update'));
  {$IFDEF WINDOWS}
  Result.NeedAdmin := False;
  Result.Preview := '(New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search("IsInstalled=0 and Type=''Driver''")';  {noi18n}
  Result.Script := '$s=New-Object -ComObject Microsoft.Update.Session; $q=$s.CreateUpdateSearcher(); $q.Online=$true' + LineEnding +  {noi18n}
    '$r=$q.Search("IsInstalled=0 and Type=''Driver''")' + LineEnding +  {noi18n}
    'foreach($u in $r.Updates){ L ("UPD|" + $u.Identity.UpdateID + "|" + $u.DriverClass + "|" + $u.DriverManufacturer + "|" + $u.DriverModel + "|" + $u.DriverVerDate.ToString(''yyyy-MM-dd'') + "|" + $u.Title) }' + LineEnding +  {noi18n}
    'L ("TOTAL|" + $r.Updates.Count)';  {noi18n}
  {$ELSE}
  Result := Unsupported('wu_search', Result.Title);
  Result.Note := _('Trên Linux: cập nhật driver theo kernel / gói của bản phân phối (apt, dnf, fwupdmgr).');
  {$ENDIF}
end;

function ActWuInstall(const Ids: TStringArray): TAdminAction;
var
  i, k: Integer;
  ok: Boolean;
  lst: string;
begin
  Result := NewAct('wu_install', _('Cài driver từ Windows Update'));
  {$IFDEF WINDOWS}
  lst := '';
  for i := 0 to High(Ids) do
  begin
    ok := Length(Ids[i]) = 36;
    for k := 1 to Length(Ids[i]) do
      if not (Ids[i][k] in ['0'..'9', 'a'..'f', 'A'..'F', '-']) then
        ok := False;
    if ok then
      lst := lst + IfThen(lst <> '', ',', '') + PsQuote(Ids[i]);
  end;
  Result.Preview := 'Microsoft.Update.Session → Download → Install (' + IntToStr(Length(Ids)) + ')';  {noi18n}
  Result.Script := '$ids=@(' + lst + ')' + LineEnding +  {noi18n}
    '$s=New-Object -ComObject Microsoft.Update.Session; $q=$s.CreateUpdateSearcher(); $r=$q.Search("IsInstalled=0 and Type=''Driver''")' + LineEnding +  {noi18n}
    '$c=New-Object -ComObject Microsoft.Update.UpdateColl; foreach($u in $r.Updates){ if($ids -contains $u.Identity.UpdateID){ [void]$c.Add($u); L ("+ " + $u.Title) } }' + LineEnding +  {noi18n}
    'if($c.Count -eq 0){ L "Không còn bản cập nhật nào khớp."; return }' + LineEnding +  {noi18n}
    '$d=$s.CreateUpdateDownloader(); $d.Updates=$c; [void]$d.Download()' + LineEnding +  {noi18n}
    '$in=$s.CreateUpdateInstaller(); $in.Updates=$c; $x=$in.Install()' + LineEnding +  {noi18n}
    'L ("Kết quả: " + $x.ResultCode + " (2 = thành công) · cần khởi động lại: " + $x.RebootRequired)';  {noi18n}
  {$ELSE}
  Result := Unsupported('wu_install', Result.Title);
  {$ENDIF}
end;

{ ---------- TAdminJob ---------- }

constructor TAdminJob.Create(const A: TAdminAction);
begin
  FAct := A;
  FDir := IncludeTrailingPathDelimiter(DataDir) + 'admin' + PathDelim;  {noi18n}
  ForceDirectories(FDir);
  FTag := FormatDateTime('yyyymmddhhnnsszzz', Now);
  Phase := apRunning;
  FreeOnTerminate := False;
  inherited Create(False);
end;

function TAdminJob.ResFile: string;
begin
  Result := FDir + 'res-' + FTag + '.txt';  {noi18n}
end;

function TAdminJob.AppliedFile: string;
begin
  Result := FDir + 'applied-' + FTag;  {noi18n}
end;

function TAdminJob.OkFile: string;
begin
  Result := FDir + 'ok-' + FTag;  {noi18n}
end;

function TAdminJob.NoFile: string;
begin
  Result := FDir + 'no-' + FTag;  {noi18n}
end;

procedure TouchFile(const FN: string);
var
  f: TFileStream;
begin
  try
    f := TFileStream.Create(FN, fmCreate);
    f.Free;
  except
  end;
end;

procedure TAdminJob.LineOut(const Line: string);
begin
  Output := Output + Line + LineEnding;
end;

procedure TAdminJob.Confirm;
begin
  TouchFile(OkFile);
end;

procedure TAdminJob.Revert;
begin
  TouchFile(NoFile);
end;

function LoadUtf8(const FN: string): string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(FN) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
      Result := sl.Text;
      if (Length(Result) >= 3) and (Result[1] = #$EF) and (Result[2] = #$BB) and (Result[3] = #$BF) then
        Delete(Result, 1, 3);
    except
    end;
  finally
    sl.Free;
  end;
end;

procedure TAdminJob.Execute;
var
  body, outp, ps: string;
  {$IFDEF WINDOWS}
  sei: TShellExecuteInfoW;
  params, exe: UnicodeString;
  code: DWORD;
  {$ELSE}
  tool: string;
  rc: Integer;
  args: TStringList;
  {$ENDIF}
  t0: QWord;
begin
  Ok := False;
  try
    AuditLog('admin', FAct.Id + ': ' + StringReplace(FAct.Preview, LineEnding, ' ; ', [rfReplaceAll]));  {noi18n}
    {$IFDEF WINDOWS}
    // khung: L() gom đầu ra · RESTORE (commit confirmed) · ghi kết quả vào tệp (tiến trình nâng quyền không có stdout chung)
    body := FAct.Script;
    ps := '$ErrorActionPreference=''Stop''; $script:out=@(); $script:RESTORE=$null' + LineEnding +  {noi18n}
      'function L($m){ $script:out += [string]$m }' + LineEnding +  {noi18n}
      '$res=''done''; $ok=$true' + LineEnding +  {noi18n}
      'try {' + LineEnding + body + LineEnding + '} catch { $ok=$false; L ("LỖI: " + $_.Exception.Message) }' + LineEnding;  {noi18n}
    if FAct.ConfirmSecs > 0 then
      ps := ps +
        'if($ok){ Set-Content -LiteralPath ' + PsQuote(AppliedFile) + ' -Value 1' + LineEnding +  {noi18n}
        ' $t=0; $res=''reverted''' + LineEnding +  {noi18n}
        ' while($t -lt ' + IntToStr(FAct.ConfirmSecs + 2) + '){ if(Test-Path -LiteralPath ' + PsQuote(OkFile) + '){ $res=''kept''; break };' +  {noi18n}
        ' if(Test-Path -LiteralPath ' + PsQuote(NoFile) + '){ break }; Start-Sleep -Milliseconds 400; $t+=0.4 }' + LineEnding +  {noi18n}
        ' if($res -eq ''reverted'' -and $script:RESTORE){ try { & $script:RESTORE; L "Đã hoàn tác về cấu hình cũ." } catch { L ("LỖI hoàn tác: " + $_.Exception.Message) } } }' + LineEnding;  {noi18n}
    ps := ps + 'Set-Content -LiteralPath ' + PsQuote(ResFile) + ' -Encoding UTF8 -Value (@("OK=" + $ok, "RES=" + $res) + $script:out)';  {noi18n}
    if not FAct.NeedAdmin then
    begin
      RunPowerShell(ps, outp, 300000);
    end
    else
    begin
      exe := UnicodeString(PowerShellExe);
      params := UnicodeString('-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand ' +  {noi18n}
        PsEncode('[Console]::OutputEncoding=[Text.Encoding]::UTF8;' + ps));  {noi18n}
      CoInitializeEx(nil, COINIT_APARTMENTTHREADED or COINIT_DISABLE_OLE1DDE);   // ShellExecuteEx trong luồng nền cần COM (MSDN)
      FillChar(sei, SizeOf(sei), 0);
      sei.cbSize := SizeOf(sei);
      sei.fMask := SEE_MASK_NOCLOSEPROCESS;
      if IsElevated then
        sei.lpVerb := 'open'   // đã chạy quyền quản trị (người dùng bấm nút) – không hỏi UAC lần nữa  {noi18n}
      else
        sei.lpVerb := 'runas';  {noi18n}
      sei.lpFile := PWideChar(exe);
      sei.lpParameters := PWideChar(params);
      sei.nShow := SW_HIDE;
      if not ShellExecuteExW(@sei) then
      begin
        code := GetLastError;
        Cancelled := code = ERROR_CANCELLED;
        Output := IfThen(Cancelled, _('Bạn đã không cho phép quyền quản trị – không có gì thay đổi.'),
          _('Không chạy được với quyền quản trị: ') + SysErrorMessage(code));
        Phase := apDone;
        Exit;
      end;
      t0 := GetTickCount64;
      while WaitForSingleObject(sei.hProcess, 300) = WAIT_TIMEOUT do
      begin
        if (FAct.ConfirmSecs > 0) and (Phase = apRunning) and FileExists(AppliedFile) then
        begin
          AppliedAt := Now;
          Phase := apApplied;
        end;
        if GetTickCount64 - t0 > 600000 then
          Break;
      end;
      CloseHandle(sei.hProcess);
    end;
    if (FAct.ConfirmSecs > 0) and (Phase = apRunning) and FileExists(AppliedFile) then
      Phase := apApplied;
    outp := LoadUtf8(ResFile);
    if outp = '' then
      Output := _('Không nhận được kết quả.')
    else
    begin
      Ok := Pos('OK=True', outp) = 1;  {noi18n}
      if Pos('RES=kept', outp) > 0 then  {noi18n}
        Kept := 'kept'  {noi18n}
      else if Pos('RES=reverted', outp) > 0 then  {noi18n}
        Kept := 'reverted';  {noi18n}
      with TStringList.Create do
      try
        Text := outp;
        if Count > 0 then
          Delete(0);
        if Count > 0 then
          Delete(0);
        Output := Trim(Text);
      finally
        Free;
      end;
    end;
    {$ELSE}
    // sh: gọi pkexec (polkit hỏi mật khẩu theo cách của bản phân phối) – đã là root thì chạy thẳng
    body := FAct.Script;
    ps := 'restore() { :; }' + LineEnding + body + LineEnding + 'RC=$?' + LineEnding;  {noi18n}
    if FAct.ConfirmSecs > 0 then
      ps := ps +
        'if [ $RC -eq 0 ]; then touch ' + ShQuote(AppliedFile) + '; T=0; RES=reverted' + LineEnding +  {noi18n}
        ' while [ $T -lt ' + IntToStr((FAct.ConfirmSecs + 2) * 2) + ' ]; do [ -e ' + ShQuote(OkFile) + ' ] && { RES=kept; break; };' +  {noi18n}
        ' [ -e ' + ShQuote(NoFile) + ' ] && break; sleep 0.5; T=$((T+1)); done' + LineEnding +  {noi18n}
        ' [ "$RES" = reverted ] && { restore; echo "Đã hoàn tác về cấu hình cũ."; }; echo "RES=$RES"; fi' + LineEnding;  {noi18n}
    ps := ps + 'exit $RC';  {noi18n}
    if (not FAct.NeedAdmin) or (fpGetEUid = 0) then
      rc := RunCapture('/bin/sh', ['-c', ps], outp, 600000)  {noi18n}
    else
    begin
      tool := FindTool('pkexec');
      if tool = '' then
      begin
        Output := _('Cần pkexec (polkit) để chạy với quyền quản trị.') + LineEnding + _('Lệnh: ') + FAct.Preview;
        Phase := apDone;
        Exit;
      end;
      // theo dõi tệp "applied" trong lúc chờ
      args := TStringList.Create;
      args.Add('/bin/sh');  {noi18n}
      args.Add('-c');  {noi18n}
      args.Add(ps);
      Output := '';
      with TLineProcess.Create(tool, args) do
      try
        OnLine := @LineOut;
        Start;
        while Pump do
        begin
          if (FAct.ConfirmSecs > 0) and (Phase = apRunning) and FileExists(AppliedFile) then
          begin
            AppliedAt := Now;
            Phase := apApplied;
          end;
          Sleep(200);
        end;
        rc := ExitCode;
        outp := Output;
      finally
        Free;
        args.Free;
      end;
      // pkexec trả 126 / 127 khi người dùng hủy hoặc không xác thực được
      if (rc = 126) or (rc = 127) then
      begin
        Cancelled := True;
        Output := _('Bạn đã không cho phép quyền quản trị – không có gì thay đổi.');
        Phase := apDone;
        Exit;
      end;
    end;
    Ok := rc = 0;
    if Pos('RES=kept', outp) > 0 then  {noi18n}
      Kept := 'kept'  {noi18n}
    else if Pos('RES=reverted', outp) > 0 then  {noi18n}
      Kept := 'reverted';  {noi18n}
    Output := Trim(outp);
    if (Output = '') and Ok then
      Output := 'OK';  {noi18n}
    {$ENDIF}
  except
    on E: Exception do
      Output := _('Lỗi: ') + E.Message;
  end;
  SysUtils.DeleteFile(ResFile);
  SysUtils.DeleteFile(AppliedFile);
  SysUtils.DeleteFile(OkFile);
  SysUtils.DeleteFile(NoFile);
  AuditLog('admin', FAct.Id + ': ' + IfThen(Cancelled, 'cancelled', IfThen(Ok, 'ok', 'error')) +  {noi18n}
    IfThen(Kept <> '', ' (' + Kept + ')', ''));
  Phase := apDone;
end;

{ ---------- hồ sơ mạng ---------- }

function ProfilesFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'netprofiles.json';  {noi18n}
end;

function ActLogPorts(SyslogPort, TrapPort: Integer; Tcp: Boolean): TAdminAction;
{$IFNDEF WINDOWS}
var
  ports: string;
{$ENDIF}
begin
  Result := NewAct('fw_logports', Format(_('Mở cổng tường lửa cho nhận nhật ký thiết bị (syslog %d, SNMP trap %d)'),
    [SyslogPort, TrapPort]));
  {$IFDEF WINDOWS}
  Result.Preview := Format('New-NetFirewallRule -DisplayName "tNetKit device logs (UDP)" -Direction Inbound -Action Allow ' +  {noi18n}
    '-Protocol UDP -LocalPort %d,%d -Program "%s" -Profile Domain,Private', [SyslogPort, TrapPort, ParamStr(0)]);  {noi18n}
  if Tcp then
    Result.Preview := Result.Preview + LineEnding + Format('New-NetFirewallRule -DisplayName "tNetKit device logs (TCP)" ' +  {noi18n}
      '-Direction Inbound -Action Allow -Protocol TCP -LocalPort %d -Program "%s" -Profile Domain,Private', [SyslogPort, ParamStr(0)]);  {noi18n}
  Result.Script := 'Get-NetFirewallRule -DisplayName ''tNetKit device logs*'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule' + LineEnding +  {noi18n}
    Format('New-NetFirewallRule -DisplayName ''tNetKit device logs (UDP)'' -Direction Inbound -Action Allow -Protocol UDP -LocalPort %d,%d -Program ''%s'' -Profile Domain,Private | Out-Null',  {noi18n}
      [SyslogPort, TrapPort, ParamStr(0)]) + LineEnding;
  if Tcp then
    Result.Script := Result.Script + Format('New-NetFirewallRule -DisplayName ''tNetKit device logs (TCP)'' -Direction Inbound -Action Allow -Protocol TCP -LocalPort %d -Program ''%s'' -Profile Domain,Private | Out-Null',  {noi18n}
      [SyslogPort, ParamStr(0)]) + LineEnding;
  Result.Script := Result.Script + 'L "OK"';  {noi18n}
  Result.Note := _('Chỉ mở cho mạng Domain / Riêng tư, không mở khi máy ở mạng Công cộng.');
  {$ELSE}
  ports := Format('%d/udp %d/udp', [SyslogPort, TrapPort]);  {noi18n}
  if Tcp then
    ports := ports + Format(' %d/tcp', [SyslogPort]);  {noi18n}
  Result.Preview := 'ufw allow <port> | firewall-cmd --add-port=<port> --permanent: ' + ports;  {noi18n}
  Result.Script := 'P="' + ports + '"' + LineEnding +  {noi18n}
    'if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then for p in $P; do ufw allow $p; done' + LineEnding +  {noi18n}
    'elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then for p in $P; do firewall-cmd --add-port=$p --permanent; done; firewall-cmd --reload' + LineEnding +  {noi18n}
    'else echo "no active ufw / firewalld"; fi' + LineEnding + 'echo OK';  {noi18n}
  {$ENDIF}
end;

function BlockRuleName(const ExePath: string): string;
begin
  Result := 'tNetKit - block ' + ExtractFileName(ExePath);  {noi18n}
end;

function PsQ(const S: string): string;
begin
  Result := StringReplace(S, '''', '''''', [rfReplaceAll]);
end;

function ActBlockApp(const ExePath: string): TAdminAction;
begin
  {$IFDEF WINDOWS}
  Result := NewAct('fw_blockapp', Format(_('Chặn %s ra mạng (tường lửa Windows)'), [ExtractFileName(ExePath)]));
  Result.Preview := Format('New-NetFirewallRule -DisplayName "%s" -Direction Outbound -Action Block -Program "%s"', [BlockRuleName(ExePath), ExePath]) +  {noi18n}
    LineEnding + Format('New-NetFirewallRule -DisplayName "%s" -Direction Inbound -Action Block -Program "%s"', [BlockRuleName(ExePath), ExePath]);  {noi18n}
  Result.Script := Format('Get-NetFirewallRule -DisplayName ''%s'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule', [PsQ(BlockRuleName(ExePath))]) + LineEnding +  {noi18n}
    Format('New-NetFirewallRule -DisplayName ''%s'' -Group ''tNetKit'' -Direction Outbound -Action Block -Program ''%s'' | Out-Null', [PsQ(BlockRuleName(ExePath)), PsQ(ExePath)]) + LineEnding +  {noi18n}
    Format('New-NetFirewallRule -DisplayName ''%s'' -Group ''tNetKit'' -Direction Inbound -Action Block -Program ''%s'' | Out-Null', [PsQ(BlockRuleName(ExePath)), PsQ(ExePath)]) + LineEnding +  {noi18n}
    'L "OK"';  {noi18n}
  Result.Note := _('Gỡ chặn: chuột phải ứng dụng › Bỏ chặn, hoặc xoá quy tắc tên "tNetKit - block …" trong Windows Defender Firewall.');
  {$ELSE}
  Result := Unsupported('fw_blockapp', Format(_('Chặn %s ra mạng (tường lửa Windows)'), [ExtractFileName(ExePath)]));
  Result.Note := _('Chỉ có trên Windows (tường lửa Linux không chặn theo chương trình).');
  {$ENDIF}
end;

function ActUnblockApp(const ExePath: string): TAdminAction;
begin
  {$IFDEF WINDOWS}
  Result := NewAct('fw_unblockapp', Format(_('Bỏ chặn %s (xoá quy tắc tường lửa tNetKit)'), [ExtractFileName(ExePath)]));
  Result.Preview := Format('Remove-NetFirewallRule -DisplayName "%s"', [BlockRuleName(ExePath)]);  {noi18n}
  Result.Script := Format('Get-NetFirewallRule -DisplayName ''%s'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule', [PsQ(BlockRuleName(ExePath))]) + LineEnding +  {noi18n}
    'L "OK"';  {noi18n}
  {$ELSE}
  Result := Unsupported('fw_unblockapp', Format(_('Bỏ chặn %s (xoá quy tắc tường lửa tNetKit)'), [ExtractFileName(ExePath)]));
  {$ENDIF}
end;

function ActPowerFix(const Fix: string): TAdminAction;
var
  dev, cmd: string;
begin
  dev := '';
  if Pos(':', Fix) > 0 then
    dev := Copy(Fix, Pos(':', Fix) + 1, MaxInt);
  if Fix = 'hibernate-on' then  {noi18n}
  begin
    Result := NewAct('pw_hibernate', _('Bật ngủ đông (Hibernate)'));
    cmd := 'powercfg /hibernate on';  {noi18n}
  end
  else if Fix = 'waketimers-on' then  {noi18n}
  begin
    Result := NewAct('pw_waketimers', _('Cho phép hẹn giờ đánh thức khi cắm sạc'));
    cmd := 'powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1; powercfg /setactive SCHEME_CURRENT';  {noi18n}
  end
  else if Fix = 'waketimers-dc-on' then  {noi18n}
  begin
    Result := NewAct('pw_waketimers_dc', _('Cho phép hẹn giờ đánh thức khi chạy pin'));
    cmd := 'powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1; powercfg /setactive SCHEME_CURRENT';  {noi18n}
  end
  else if Fix = 'faststartup-off' then  {noi18n}
  begin
    Result := NewAct('pw_faststartup', _('Tắt Fast Startup (khởi động nhanh)'));
    cmd := 'reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f';  {noi18n}
    Result.Note := _('Tắt máy sẽ chậm hơn vài giây khi bật lên; Wake-on-LAN từ trạng thái Tắt máy hoạt động ổn định hơn.');
  end
  else if StartsStr('wake-on:', Fix) then  {noi18n}
  begin
    Result := NewAct('pw_wake_on', Format(_('Cho phép "%s" đánh thức máy'), [dev]));
    cmd := 'powercfg /deviceenablewake ' + PsQuote(dev);  {noi18n}
  end
  else if StartsStr('wake-off:', Fix) then  {noi18n}
  begin
    Result := NewAct('pw_wake_off', Format(_('Không cho "%s" đánh thức máy'), [dev]));
    cmd := 'powercfg /devicedisablewake ' + PsQuote(dev);  {noi18n}
  end
  else
    Exit(Unsupported('pw_unknown', Fix));
  {$IFDEF WINDOWS}
  Result.Preview := cmd;
  Result.Script := 'L (& { ' + cmd + ' } 2>&1 | Out-String)' + LineEnding + 'L "OK"';  {noi18n}
  {$ELSE}
  Result := Unsupported(Result.Id, Result.Title);
  {$ENDIF}
end;

function ActSleepUntil(Hibernate: Boolean; WakeAt: TDateTime): TAdminAction;
begin
  Result := NewAct('pw_sleep_until', Format(_('Ngủ ngay, tự dậy lúc %s'), [FormatDateTime('hh:nn dd"/"mm', WakeAt)]));  {noi18n}
  {$IF defined(DARWIN)}
  Result.Preview := 'pmset schedule wake "' + FormatDateTime('mm"/"dd"/"yy hh:nn:ss', WakeAt) + '"; pmset sleepnow';  {noi18n}
  Result.Script := Result.Preview;
  {$ELSEIF defined(UNIX)}
  Result.Preview := Format('rtcwake -m %s -t %d', [IfThen(Hibernate, 'disk', 'mem'),  {noi18n}
    DateTimeToUnix(LocalTimeToUniversal(WakeAt))]);
  Result.Script := Result.Preview;
  {$ELSE}
  Result := Unsupported('pw_sleep_until', Result.Title);
  Result.Note := _('Windows: dùng Hẹn giờ (Task Scheduler) – không cần quyền quản trị.');
  {$ENDIF}
end;

function ActInvPort(Port: Integer): TAdminAction;
begin
  Result := NewAct('fw_invport', Format(_('Mở cổng tường lửa cho máy nhận kiểm kê máy trạm (TCP %d)'), [Port]));
  {$IFDEF WINDOWS}
  Result.Preview := Format('New-NetFirewallRule -DisplayName "tNetKit inventory collector" -Direction Inbound -Action Allow ' +  {noi18n}
    '-Protocol TCP -LocalPort %d -Program "%s" -Profile Domain,Private', [Port, ParamStr(0)]);  {noi18n}
  Result.Script := 'Get-NetFirewallRule -DisplayName ''tNetKit inventory collector'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule' + LineEnding +  {noi18n}
    Format('New-NetFirewallRule -DisplayName ''tNetKit inventory collector'' -Direction Inbound -Action Allow -Protocol TCP -LocalPort %d -Program ''%s'' -Profile Domain,Private | Out-Null',  {noi18n}
      [Port, ParamStr(0)]) + LineEnding + 'L "OK"';  {noi18n}
  Result.Note := _('Chỉ mở cho mạng Domain / Riêng tư, không mở khi máy ở mạng Công cộng.');
  {$ELSE}
  Result.Preview := Format('ufw allow %d/tcp | firewall-cmd --add-port=%d/tcp --permanent', [Port, Port]);  {noi18n}
  Result.Script := Format('P="%d/tcp"', [Port]) + LineEnding +  {noi18n}
    'if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then ufw allow $P' + LineEnding +  {noi18n}
    'elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --add-port=$P --permanent; firewall-cmd --reload' + LineEnding +  {noi18n}
    'else echo "no active ufw / firewalld"; fi' + LineEnding + 'echo OK';  {noi18n}
  {$ENDIF}
end;

function ActFwPorts(const Id, Rule, Title, Proto: string; const Ports: array of Integer): TAdminAction;
var
  i: Integer;
  lst, unixp: string;
begin
  Result := NewAct(Id, Title);
  lst := '';
  unixp := '';
  for i := 0 to High(Ports) do
    if Ports[i] > 0 then
    begin
      lst := lst + IfThen(lst <> '', ',', '') + IntToStr(Ports[i]);
      unixp := unixp + IfThen(unixp <> '', ' ', '') + IntToStr(Ports[i]) + '/' + LowerCase(Proto);
    end;
  {$IFDEF WINDOWS}
  Result.Preview := Format('New-NetFirewallRule -DisplayName "%s" -Direction Inbound -Action Allow ' +  {noi18n}
    '-Protocol %s -LocalPort %s -Program "%s" -Profile Domain,Private', [Rule, Proto, lst, ParamStr(0)]);  {noi18n}
  Result.Script := Format('Get-NetFirewallRule -DisplayName ''%s'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule', [Rule]) + LineEnding +  {noi18n}
    Format('New-NetFirewallRule -DisplayName ''%s'' -Direction Inbound -Action Allow -Protocol %s -LocalPort %s -Program ''%s'' -Profile Domain,Private | Out-Null',  {noi18n}
      [Rule, Proto, lst, ParamStr(0)]) + LineEnding + 'L "OK"';  {noi18n}
  Result.Note := _('Chỉ mở cho mạng Domain / Riêng tư, không mở khi máy ở mạng Công cộng.');
  {$ELSE}
  Result.Preview := 'ufw allow <port> | firewall-cmd --add-port=<port> --permanent: ' + unixp;  {noi18n}
  Result.Script := 'P="' + unixp + '"' + LineEnding +  {noi18n}
    'if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then for p in $P; do ufw allow $p; done' + LineEnding +  {noi18n}
    'elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then for p in $P; do firewall-cmd --add-port=$p --permanent; done; firewall-cmd --reload' + LineEnding +  {noi18n}
    'else echo "no active ufw / firewalld"; fi' + LineEnding + 'echo OK';  {noi18n}
  {$ENDIF}
end;

function ActFlowPorts(NfPort, SfPort: Integer): TAdminAction;
begin
  Result := ActFwPorts('fw_flow', 'tNetKit flow collector', Format(_('Mở cổng tường lửa cho máy nhận lưu lượng (NetFlow / IPFIX %d, sFlow %d)'),  {noi18n}
    [NfPort, SfPort]), 'UDP', [NfPort, SfPort]);  {noi18n}
end;

function ActCfgPorts(TftpPort, HttpPort: Integer): TAdminAction;
var
  b: TAdminAction;
  title: string;
begin
  title := Format(_('Mở cổng tường lửa cho máy nhận sao lưu cấu hình (TFTP UDP %d, HTTP TCP %d)'), [TftpPort, HttpPort]);
  if TftpPort <= 0 then
    Exit(ActFwPorts('fw_cfg', 'tNetKit config backup HTTP', title, 'TCP', [HttpPort]));  {noi18n}
  Result := ActFwPorts('fw_cfg', 'tNetKit config backup TFTP', title, 'UDP', [TftpPort]);  {noi18n}
  if HttpPort > 0 then
  begin
    b := ActFwPorts('fw_cfg', 'tNetKit config backup HTTP', title, 'TCP', [HttpPort]);  {noi18n}
    Result.Preview := Result.Preview + LineEnding + b.Preview;
    Result.Script := Result.Script + LineEnding + b.Script;
  end;
end;

function ActWifiForget(const Name: string; AllUsers: Boolean): TAdminAction;
begin
  Result := NewAct('wifi_forget', Format(_('Quên mạng Wi-Fi "%s"'), [Name]));
  {$IFDEF WINDOWS}
  Result.NeedAdmin := AllUsers;
  Result.Preview := 'netsh wlan delete profile name="' + Name + '"';  {noi18n}
  Result.Script := 'L (netsh wlan delete profile name=' + PsQuote(Name) + ' | Out-String)';  {noi18n}
  {$ELSE}
  Result.NeedAdmin := False;
  Result.Preview := 'nmcli connection delete id "' + Name + '"';  {noi18n}
  Result.Script := 'nmcli connection delete id ' + ShQuote(Name) + ' && echo OK';  {noi18n}
  {$ENDIF}
  Result.Note := _('Máy sẽ không tự kết nối mạng này nữa; muốn dùng lại phải nhập mật khẩu.');
end;

function ActWifiKey(const Name: string): TAdminAction;
begin
  Result := NewAct('wifi_key', Format(_('Đọc mật khẩu Wi-Fi "%s"'), [Name]));
  {$IFDEF WINDOWS}
  Result.Preview := 'netsh wlan export profile name="' + Name + '" key=clear folder=<thư mục tạm>';  {noi18n}
  Result.Script := '$d = Join-Path $env:TEMP ("tnk-" + [guid]::NewGuid().ToString("N"))' + LineEnding +  {noi18n}
    'New-Item -ItemType Directory -Path $d | Out-Null' + LineEnding +  {noi18n}
    'try { netsh wlan export profile name=' + PsQuote(Name) + ' key=clear folder="$d" | Out-Null' + LineEnding +  {noi18n}
    ' $f = Get-ChildItem -LiteralPath $d -Filter *.xml | Select-Object -First 1' + LineEnding +  {noi18n}
    ' if ($f) { [xml]$x = Get-Content -LiteralPath $f.FullName -Raw; L ("KEY=" + $x.WLANProfile.MSM.security.sharedKey.keyMaterial) } else { L "NOKEY" }' + LineEnding +  {noi18n}
    '} finally { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }';  {noi18n}
  {$ELSE}
  Result.Preview := 'nmcli -s -g 802-11-wireless-security.psk connection show id "' + Name + '"';  {noi18n}
  Result.Script := 'k=$(nmcli -s -g 802-11-wireless-security.psk connection show id ' + ShQuote(Name) + ') && echo "KEY=$k"';  {noi18n}
  {$ENDIF}
  Result.Note := _('Mật khẩu chỉ hiện trên màn hình này, không ghi vào nhật ký.');
end;

procedure LoadProfiles(out L: TNetProfileArray);
var
  d: TJSONData;
  a, dn: TJSONArray;
  o: TJSONObject;
  i, j: Integer;
  sl: TStringList;
begin
  L := nil;
  if not FileExists(ProfilesFile) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(ProfilesFile);
      d := GetJSON(sl.Text);
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtArray) then
      Exit;
    a := TJSONArray(d);
    for i := 0 to a.Count - 1 do
      if a.Items[i].JSONType = jtObject then
      begin
        o := TJSONObject(a.Items[i]);
        SetLength(L, Length(L) + 1);
        with L[High(L)] do
        begin
          Name := o.Get('name', '');
          Cfg.Dhcp := o.Get('dhcp', True);
          Cfg.Ip := o.Get('ip', '');
          Cfg.Prefix := o.Get('prefix', 24);
          Cfg.Gateway := o.Get('gateway', '');
          Cfg.DnsAuto := o.Get('dns_auto', True);
          Cfg.Dns := nil;
          if (o.Find('dns') <> nil) and (o.Find('dns').JSONType = jtArray) then
          begin
            dn := TJSONArray(o.Find('dns'));
            for j := 0 to dn.Count - 1 do
            begin
              SetLength(Cfg.Dns, Length(Cfg.Dns) + 1);
              Cfg.Dns[High(Cfg.Dns)] := dn.Items[j].AsString;
            end;
          end;
        end;
      end;
  finally
    d.Free;
    sl.Free;
  end;
end;

procedure SaveProfiles(const L: TNetProfileArray);
var
  a, dn: TJSONArray;
  o: TJSONObject;
  i, j: Integer;
  sl: TStringList;
begin
  a := TJSONArray.Create;
  sl := TStringList.Create;
  try
    for i := 0 to High(L) do
    begin
      o := TJSONObject.Create;
      o.Add('name', L[i].Name);
      o.Add('dhcp', L[i].Cfg.Dhcp);
      o.Add('ip', L[i].Cfg.Ip);
      o.Add('prefix', L[i].Cfg.Prefix);
      o.Add('gateway', L[i].Cfg.Gateway);
      o.Add('dns_auto', L[i].Cfg.DnsAuto);
      dn := TJSONArray.Create;
      for j := 0 to High(L[i].Cfg.Dns) do
        dn.Add(L[i].Cfg.Dns[j]);
      o.Add('dns', dn);
      a.Add(o);
    end;
    sl.Text := a.FormatJSON;
    sl.SaveToFile(ProfilesFile);
  finally
    sl.Free;
    a.Free;
  end;
end;

end.
