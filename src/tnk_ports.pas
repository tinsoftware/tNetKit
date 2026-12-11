{ tNetKit – bảng cổng / dịch vụ TCP thường gặp, bộ cổng quét sẵn (Nhanh · Phổ biến · Tất cả), đọc chuỗi cổng
  "22,80,443,8000-8100", mức lưu ý của dịch vụ (giao thức cũ không mã hóa, dịch vụ quản trị từ xa).
  Không phụ thuộc LCL. }
unit tnk_ports;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TPortArray = array of Word;
  { mức lưu ý: 0 thường · 1 quản trị từ xa (chỉ nên mở trong mạng nội bộ) · 2 giao thức cũ, không mã hóa }
  TPortRisk = 0..2;

  TPortSet = (pkQuick, pkCommon, pkAll, pkCustom);

const
  { cổng thăm dò khi máy không trả lời ping (tường lửa chặn ICMP) – ít, nhanh }
  DISCOVERY_PORTS: array[0..7] of Word = (80, 443, 22, 445, 139, 3389, 8080, 53);

function ServiceName(Port: Word): string;
function ServiceDesc(Port: Word): string;
function PortRisk(Port: Word): TPortRisk;
{ Spec: 'quick' | 'common' | 'all' | danh sách "22,80,443,8000-8100" }
function ParsePorts(const Spec: string; out Ports: TPortArray; out Err: string): Boolean;
function PortSetSpec(K: TPortSet): string;
{ gửi gì trước khi đọc banner ('' = chỉ đọc dòng chào) }
function BannerProbe(Port: Word): string;
{ cổng web (mở trang quản trị) }
function IsWebPort(Port: Word; out Https: Boolean): Boolean;
function PortsToStr(const P: TPortArray; MaxShow: Integer = 12): string;

implementation

uses
  tnk_i18n;

type
  TSvc = record
    Port: Word;
    Name: string;
    Desc: string;
    Risk: TPortRisk;
  end;

const
  SVCS: array[0..63] of TSvc = (
    (Port: 20; Name: 'ftp-data'; Desc: 'FTP data'; Risk: 2),
    (Port: 21; Name: 'FTP'; Desc: 'File Transfer Protocol'; Risk: 2),
    (Port: 22; Name: 'SSH'; Desc: 'Secure Shell'; Risk: 1),
    (Port: 23; Name: 'Telnet'; Desc: 'Telnet'; Risk: 2),
    (Port: 25; Name: 'SMTP'; Desc: 'Mail (SMTP)'; Risk: 0),
    (Port: 53; Name: 'DNS'; Desc: 'Domain Name System'; Risk: 0),
    (Port: 67; Name: 'DHCP'; Desc: 'DHCP server'; Risk: 0),
    (Port: 69; Name: 'TFTP'; Desc: 'Trivial FTP'; Risk: 2),
    (Port: 80; Name: 'HTTP'; Desc: 'Web (HTTP)'; Risk: 0),
    (Port: 81; Name: 'HTTP'; Desc: 'Web (HTTP)'; Risk: 0),
    (Port: 88; Name: 'Kerberos'; Desc: 'Kerberos'; Risk: 0),
    (Port: 110; Name: 'POP3'; Desc: 'Mail (POP3)'; Risk: 2),
    (Port: 111; Name: 'RPC'; Desc: 'ONC RPC (portmapper)'; Risk: 1),
    (Port: 119; Name: 'NNTP'; Desc: 'Usenet'; Risk: 0),
    (Port: 123; Name: 'NTP'; Desc: 'Network Time'; Risk: 0),
    (Port: 135; Name: 'MSRPC'; Desc: 'Microsoft RPC'; Risk: 1),
    (Port: 139; Name: 'NetBIOS'; Desc: 'NetBIOS Session (SMB cũ)'; Risk: 1),
    (Port: 143; Name: 'IMAP'; Desc: 'Mail (IMAP)'; Risk: 2),
    (Port: 161; Name: 'SNMP'; Desc: 'SNMP'; Risk: 1),
    (Port: 389; Name: 'LDAP'; Desc: 'LDAP'; Risk: 1),
    (Port: 443; Name: 'HTTPS'; Desc: 'Web (HTTPS)'; Risk: 0),
    (Port: 445; Name: 'SMB'; Desc: 'Chia sẻ file Windows (SMB)'; Risk: 1),
    (Port: 465; Name: 'SMTPS'; Desc: 'Mail (SMTP over TLS)'; Risk: 0),
    (Port: 500; Name: 'IKE'; Desc: 'VPN IPsec'; Risk: 0),
    (Port: 514; Name: 'Syslog'; Desc: 'Syslog / rsh'; Risk: 1),
    (Port: 515; Name: 'LPD'; Desc: 'Máy in (LPD)'; Risk: 0),
    (Port: 548; Name: 'AFP'; Desc: 'Apple File Protocol'; Risk: 1),
    (Port: 554; Name: 'RTSP'; Desc: 'Luồng camera (RTSP)'; Risk: 1),
    (Port: 587; Name: 'Submission'; Desc: 'Mail (gửi thư)'; Risk: 0),
    (Port: 631; Name: 'IPP'; Desc: 'Máy in (IPP / CUPS)'; Risk: 0),
    (Port: 636; Name: 'LDAPS'; Desc: 'LDAP over TLS'; Risk: 0),
    (Port: 873; Name: 'rsync'; Desc: 'rsync'; Risk: 1),
    (Port: 993; Name: 'IMAPS'; Desc: 'Mail (IMAP over TLS)'; Risk: 0),
    (Port: 995; Name: 'POP3S'; Desc: 'Mail (POP3 over TLS)'; Risk: 0),
    (Port: 1080; Name: 'SOCKS'; Desc: 'Proxy SOCKS'; Risk: 1),
    (Port: 1433; Name: 'MSSQL'; Desc: 'Microsoft SQL Server'; Risk: 1),
    (Port: 1521; Name: 'Oracle'; Desc: 'Oracle DB'; Risk: 1),
    (Port: 1723; Name: 'PPTP'; Desc: 'VPN PPTP (cũ)'; Risk: 2),
    (Port: 1883; Name: 'MQTT'; Desc: 'MQTT (IoT)'; Risk: 1),
    (Port: 2049; Name: 'NFS'; Desc: 'NFS'; Risk: 1),
    (Port: 2375; Name: 'Docker'; Desc: 'Docker API (không mã hóa)'; Risk: 2),
    (Port: 3000; Name: 'HTTP'; Desc: 'Web (ứng dụng)'; Risk: 0),
    (Port: 3128; Name: 'Proxy'; Desc: 'Proxy HTTP (Squid)'; Risk: 1),
    (Port: 3306; Name: 'MySQL'; Desc: 'MySQL / MariaDB'; Risk: 1),
    (Port: 3389; Name: 'RDP'; Desc: 'Remote Desktop'; Risk: 1),
    (Port: 5000; Name: 'HTTP'; Desc: 'Web (NAS / ứng dụng)'; Risk: 0),
    (Port: 5001; Name: 'HTTPS'; Desc: 'Web (NAS)'; Risk: 0),
    (Port: 5060; Name: 'SIP'; Desc: 'Điện thoại IP (SIP)'; Risk: 1),
    (Port: 5432; Name: 'PostgreSQL'; Desc: 'PostgreSQL'; Risk: 1),
    (Port: 5900; Name: 'VNC'; Desc: 'VNC Remote Desktop'; Risk: 1),
    (Port: 5985; Name: 'WinRM'; Desc: 'PowerShell Remoting (HTTP)'; Risk: 1),
    (Port: 5986; Name: 'WinRM-S'; Desc: 'PowerShell Remoting (HTTPS)'; Risk: 1),
    (Port: 6379; Name: 'Redis'; Desc: 'Redis'; Risk: 1),
    (Port: 8000; Name: 'HTTP'; Desc: 'Web (ứng dụng)'; Risk: 0),
    (Port: 8006; Name: 'HTTPS'; Desc: 'Proxmox VE'; Risk: 0),
    (Port: 8080; Name: 'HTTP-alt'; Desc: 'Web (proxy / ứng dụng)'; Risk: 0),
    (Port: 8291; Name: 'Winbox'; Desc: 'MikroTik Winbox'; Risk: 1),
    (Port: 8443; Name: 'HTTPS-alt'; Desc: 'Web (HTTPS)'; Risk: 0),
    (Port: 8728; Name: 'RouterOS'; Desc: 'MikroTik API'; Risk: 1),
    (Port: 9100; Name: 'JetDirect'; Desc: 'Máy in (RAW 9100)'; Risk: 0),
    (Port: 9200; Name: 'Elastic'; Desc: 'Elasticsearch'; Risk: 1),
    (Port: 10000; Name: 'Webmin'; Desc: 'Webmin'; Risk: 1),
    (Port: 27017; Name: 'MongoDB'; Desc: 'MongoDB'; Risk: 1),
    (Port: 37777; Name: 'Dahua'; Desc: 'Đầu ghi camera Dahua'; Risk: 1)
  );

  QUICK = '21,22,23,25,53,80,135,139,443,445,554,3389,5900,8080,8443,9100';

function FindSvc(Port: Word): Integer;
var
  i: Integer;
begin
  for i := 0 to High(SVCS) do
    if SVCS[i].Port = Port then
      Exit(i);
  Result := -1;
end;

function ServiceName(Port: Word): string;
var
  i: Integer;
begin
  i := FindSvc(Port);
  if i >= 0 then
    Result := SVCS[i].Name
  else
    Result := '';
end;

function ServiceDesc(Port: Word): string;
var
  i: Integer;
begin
  i := FindSvc(Port);
  if i >= 0 then
    Result := _(SVCS[i].Desc)
  else
    Result := '';
end;

function PortRisk(Port: Word): TPortRisk;
var
  i: Integer;
begin
  i := FindSvc(Port);
  if i >= 0 then
    Result := SVCS[i].Risk
  else
    Result := 0;
end;

function PortSetSpec(K: TPortSet): string;
var
  i: Integer;
begin
  case K of
    pkQuick: Result := QUICK;
    pkAll: Result := '1-65535';
  else
    begin
      Result := '';
      for i := 0 to High(SVCS) do
      begin
        if Result <> '' then
          Result := Result + ',';
        Result := Result + IntToStr(SVCS[i].Port);
      end;
    end;
  end;
end;

function ParsePorts(const Spec: string; out Ports: TPortArray; out Err: string): Boolean;
var
  t: string;
  parts: TStringArray;
  i, a, b, k, n: Integer;
  seen: array of Boolean;
begin
  Result := False;
  Err := '';
  Ports := nil;
  t := LowerCase(Trim(Spec));
  if (t = 'quick') or (t = '') then
    t := PortSetSpec(pkQuick)
  else if t = 'common' then
    t := PortSetSpec(pkCommon)
  else if t = 'all' then
    t := PortSetSpec(pkAll);
  SetLength(seen, 65536);
  n := 0;
  parts := t.Replace(' ', ',').Replace(';', ',').Split([','], TStringSplitOptions.ExcludeEmpty);
  for i := 0 to High(parts) do
  begin
    k := Pos('-', parts[i]);
    if k > 0 then
    begin
      if not TryStrToInt(Copy(parts[i], 1, k - 1), a) or not TryStrToInt(Copy(parts[i], k + 1, 9), b) then
      begin
        Err := parts[i];
        Exit;
      end;
    end
    else if TryStrToInt(parts[i], a) then
      b := a
    else
    begin
      Err := parts[i];
      Exit;
    end;
    if (a < 1) or (b > 65535) or (b < a) then
    begin
      Err := parts[i];
      Exit;
    end;
    for k := a to b do
      if not seen[k] then
      begin
        seen[k] := True;
        Inc(n);
      end;
  end;
  SetLength(Ports, n);
  n := 0;
  for k := 1 to 65535 do
    if seen[k] then
    begin
      Ports[n] := k;
      Inc(n);
    end;
  Result := n > 0;
  if not Result then
    Err := 'empty';
end;

function BannerProbe(Port: Word): string;
begin
  case Port of
    80, 81, 3000, 5000, 8000, 8080, 10000:
      Result := 'HEAD / HTTP/1.0'#13#10'User-Agent: tNetKit'#13#10#13#10;
  else
    Result := '';
  end;
end;

function IsWebPort(Port: Word; out Https: Boolean): Boolean;
begin
  Https := (Port = 443) or (Port = 5001) or (Port = 8006) or (Port = 8443);
  Result := Https or (Port = 80) or (Port = 81) or (Port = 3000) or (Port = 5000) or (Port = 8000) or
    (Port = 8080) or (Port = 10000);
end;

function PortsToStr(const P: TPortArray; MaxShow: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(P) do
  begin
    if i >= MaxShow then
    begin
      Result := Result + ', …';
      Break;
    end;
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + IntToStr(P[i]);
  end;
end;

end.
