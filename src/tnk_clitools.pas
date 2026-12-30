{ tNetKit – nối các công cụ chẩn đoán (DNS, traceroute / MTR, SSL/TLS, tiêu đề HTTP, WHOIS, IP công cộng, nhận diện
  mDNS / SSDP / SNMP, kiểm tra bảo mật) vào dòng lệnh và máy chủ MCP. Không phụ thuộc LCL. }
unit tnk_clitools;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function ExtraCliMode: Boolean;
function RunExtraCli: Integer;
procedure ExtraHelp;

implementation

uses
  StrUtils, Math, fpjson, tnk_types, tnk_sys, tnk_i18n, tnk_net, tnk_scan, tnk_model, tnk_jobs, tnk_mcp, tnk_dns, tnk_discover,
  tnk_trace, tnk_tls, tnk_secaudit, tnk_webtools;

type
  TCollect = class
    Lines: TStringList;
    Echo: Boolean;
    constructor Create(AEcho: Boolean);
    destructor Destroy; override;
    procedure Emit(const S: string);
  end;

constructor TCollect.Create(AEcho: Boolean);
begin
  Lines := TStringList.Create;
  Echo := AEcho;
end;

destructor TCollect.Destroy;
begin
  Lines.Free;
  inherited Destroy;
end;

var
  EmitLock: TRTLCriticalSection;

{ Emit có thể được gọi từ luồng nền (kiểm tra bảo mật chạy song song) }
procedure TCollect.Emit(const S: string);
begin
  EnterCriticalSection(EmitLock);
  try
    if Echo then
    begin
      WriteLn(S);
      Flush(Output);
    end
    else
      Lines.Add(S);
  finally
    LeaveCriticalSection(EmitLock);
  end;
end;

function HasOpt(const Name: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to ArgCount do
    if SameText(Arg(i), Name) then
      Exit(True);
  Result := False;
end;

function OptVal(const Name: string; const Def: string = ''): string;
var
  i: Integer;
begin
  for i := 1 to ArgCount - 1 do
    if SameText(Arg(i), Name) then
      Exit(Arg(i + 1));
  Result := Def;
end;

const
  EXTRA: array[0..10] of string = ('--dns', '--trace', '--mtr', '--tls', '--http', '--whois', '--public-ip', '--discover',
    '--snmp', '--audit', '--identify');  {noi18n}

function ExtraCliMode: Boolean;
var
  i: Integer;
begin
  for i := 0 to High(EXTRA) do
    if HasOpt(EXTRA[i]) then
      Exit(True);
  Result := False;
end;

procedure ExtraHelp;
begin
  WriteLn;
  WriteLn(_('Công cụ chẩn đoán:'));
  WriteLn('  --dns <tên> [--type A,MX|all] [--server <ip>]   ' + _('tra DNS (IP → tên ngược)'));  {noi18n}
  WriteLn('  --trace <máy> [--hops 30]  |  --mtr <máy> [--rounds 10]  ' + _('dò đường đi / đo mất gói từng chặng'));  {noi18n}
  WriteLn('  --tls <máy[:cổng]>                               ' + _('kiểm tra SSL/TLS & chứng chỉ'));  {noi18n}
  WriteLn('  --http <url>                                     ' + _('tiêu đề HTTP, chuyển hướng, tiêu đề bảo mật'));  {noi18n}
  WriteLn('  --whois <ip|tên miền|AS>  |  --public-ip         ' + _('tra RDAP / IP công cộng (cần Internet)'));  {noi18n}
  WriteLn('  --discover [--wait 3000]                         ' + _('nhận diện thiết bị qua mDNS & SSDP/UPnP'));  {noi18n}
  WriteLn('  --snmp <máy> [--community public]                ' + _('đọc thông tin hệ thống qua SNMP v2c'));  {noi18n}
  WriteLn('  --audit [--target <dải>]                         ' + _('kiểm tra bảo mật (chỉ đọc) trên lần quét gần nhất'));  {noi18n}
end;

function RunExtraCli: Integer;
var
  c: TCollect;
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
  stop: Boolean;
begin
  Result := 0;
  stop := False;
  c := TCollect.Create(True);
  try
    if HasOpt('--dns') then
      RunDnsLookup(OptVal('--dns'), OptVal('--type'), OptVal('--server'), @c.Emit)
    else if HasOpt('--trace') then
      RunTraceroute(OptVal('--trace'), StrToIntDef(OptVal('--hops'), 30), @c.Emit, @stop)
    else if HasOpt('--mtr') then
      RunMtr(OptVal('--mtr'), StrToIntDef(OptVal('--rounds'), 10), @c.Emit, @stop)
    else if HasOpt('--tls') then
      RunTlsCheck(OptVal('--tls'), @c.Emit)
    else if HasOpt('--http') then
      RunHttpHeaders(OptVal('--http'), @c.Emit)
    else if HasOpt('--whois') then
      RunWhois(OptVal('--whois'), @c.Emit)
    else if HasOpt('--public-ip') then
      RunPublicIp(@c.Emit)
    else if HasOpt('--discover') then
    begin
      AuditLog('discover', 'mdns+ssdp (cli)');
      RunDiscovery(StrToIntDef(OptVal('--wait'), 3000), @c.Emit, @stop);
    end
    else if HasOpt('--snmp') then
    begin
      AuditLog('snmp', OptVal('--snmp') + ' (cli)');
      RunSnmp(OptVal('--snmp'), OptVal('--community', IfThen(Store.Settings.SnmpCommunity <> '',
        Store.Settings.SnmpCommunity, 'public')), @c.Emit);
    end
    else if HasOpt('--audit') then
    begin
      devs := LoadLastScan(OptVal('--target'), t, w);
      if devs = nil then
      begin
        WriteLn(_('Chưa có lần quét nào được lưu.'));
        Exit(1);
      end;
      try
        AuditLog('audit', t + ' (cli)');
        WriteLn(Format(_('Kiểm tra bảo mật lần quét %s (%s)…'), [t, FormatDateTime('dd"/"mm"/"yyyy hh:nn', w)]));
        RunAudit(devs, @c.Emit, @stop);
      finally
        FreeDevices(devs);
      end;
    end;
  finally
    c.Free;
  end;
end;

{ ---------- công cụ MCP ---------- }

function Collect: TCollect;
begin
  Result := TCollect.Create(False);
end;

function Done(C: TCollect): string;
begin
  Result := C.Lines.Text;
  C.Free;
end;

function TDns(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
begin
  IsError := ArgStr(Args, 'name') = '';
  if IsError then
    Exit('name?');
  c := Collect;
  RunDnsLookup(ArgStr(Args, 'name'), ArgStr(Args, 'type'), ArgStr(Args, 'server'), @c.Emit);
  Result := Done(c);
end;

function TTrace(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
  stop: Boolean;
begin
  IsError := ArgStr(Args, 'host') = '';
  if IsError then
    Exit('host?');
  stop := False;
  c := Collect;
  if ArgInt(Args, 'rounds', 0) > 0 then
    RunMtr(ArgStr(Args, 'host'), EnsureRange(ArgInt(Args, 'rounds', 5), 1, 20), @c.Emit, @stop)
  else
    RunTraceroute(ArgStr(Args, 'host'), EnsureRange(ArgInt(Args, 'max_hops', 30), 1, 40), @c.Emit, @stop);
  Result := Done(c);
end;

function TTls(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
begin
  IsError := ArgStr(Args, 'target') = '';
  if IsError then
    Exit('target?');
  c := Collect;
  RunTlsCheck(ArgStr(Args, 'target'), @c.Emit);
  Result := Done(c);
end;

function THttp(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
begin
  IsError := ArgStr(Args, 'url') = '';
  if IsError then
    Exit('url?');
  c := Collect;
  RunHttpHeaders(ArgStr(Args, 'url'), @c.Emit);
  Result := Done(c);
end;

function TWhois(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
begin
  IsError := ArgStr(Args, 'query') = '';
  if IsError then
    Exit('query?');
  c := Collect;
  RunWhois(ArgStr(Args, 'query'), @c.Emit);
  Result := Done(c);
end;

function TPublicIp(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
begin
  IsError := False;
  c := Collect;
  RunPublicIp(@c.Emit);
  Result := Done(c);
end;

function TDiscover(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
  stop: Boolean;
begin
  IsError := False;
  stop := False;
  AuditLog('discover', 'mdns+ssdp (mcp)');
  c := Collect;
  RunDiscovery(EnsureRange(ArgInt(Args, 'wait_ms', 3000), 1000, 10000), @c.Emit, @stop);
  Result := Done(c);
end;

function TSnmp(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
  blocked, h, nm, pt: string;
  ip: TIPv4;
begin
  h := Trim(ArgStr(Args, 'host'));
  IsError := h = '';
  if IsError then
    Exit('host?');
  nm := Copy(h, 1, IfThen(Pos(':', h) > 0, Pos(':', h) - 1, Length(h)));
  pt := Copy(h, Length(nm) + 1, 7);
  // CheckScope bỏ qua chuỗi không phải IP – phân giải tên trước rồi kiểm tra IP thật (tên trỏ ra Internet không lọt phạm vi)
  if not ResolveHost(nm, ip) then
  begin
    IsError := True;
    Exit(_('Không tìm thấy máy: ') + nm);
  end;
  if not CheckScope(IpToStr(ip), Store.Settings, blocked) then
  begin
    IsError := True;
    Exit(Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]));
  end;
  h := IpToStr(ip) + pt;
  AuditLog('snmp', h + ' (mcp)');
  c := Collect;
  RunSnmp(h, ArgStr(Args, 'community', IfThen(Store.Settings.SnmpCommunity <> '', Store.Settings.SnmpCommunity,
    'public')), @c.Emit);
  Result := Done(c);
end;

function TAudit(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TCollect;
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
  stop: Boolean;
begin
  IsError := False;
  stop := False;
  devs := LoadLastScan(ArgStr(Args, 'target'), t, w);
  if devs = nil then
    Exit(_('Chưa có lần quét nào được lưu.'));
  c := Collect;
  try
    AuditLog('audit', t + ' (mcp)');
    c.Emit(Format(_('Kiểm tra bảo mật lần quét %s (%s)…'), [t, FormatDateTime('dd"/"mm"/"yyyy hh:nn', w)]));
    RunAudit(devs, @c.Emit, @stop);
  finally
    FreeDevices(devs);
  end;
  Result := Done(c);
end;

initialization
  InitCriticalSection(EmitLock);
  McpRegister('dns_lookup', 'DNS lookup',
    'Tra DNS: A, AAAA, CNAME, MX, NS, TXT, SOA, CAA (type = all hoặc danh sách); IP → tên ngược (PTR). server bỏ trống = DNS của hệ thống.',  {noi18n}
    '{"type":"object","properties":{"name":{"type":"string"},"type":{"type":"string"},"server":{"type":"string"}},"required":["name"]}',  {noi18n}
    True, @TDns);
  McpRegister('traceroute', 'Traceroute / MTR',
    'Dò đường đi tới một máy (từng chặng, độ trễ). rounds > 0 = chế độ MTR đo mất gói từng chặng.',  {noi18n}
    '{"type":"object","properties":{"host":{"type":"string"},"max_hops":{"type":"integer","default":30},"rounds":{"type":"integer","default":0}},"required":["host"]}',  {noi18n}
    True, @TTrace);
  McpRegister('tls_check', 'SSL/TLS check',
    'Kiểm tra SSL/TLS: phiên bản hỗ trợ, bộ mã, chứng chỉ (tên, nơi cấp, hạn dùng, tự ký, khớp tên). target = host[:port] hoặc https://…',  {noi18n}
    '{"type":"object","properties":{"target":{"type":"string"}},"required":["target"]}', True, @TTls);  {noi18n}
  McpRegister('http_headers', 'HTTP headers',
    'Đọc tiêu đề HTTP, chuỗi chuyển hướng và các tiêu đề bảo mật còn thiếu của một địa chỉ web.',  {noi18n}
    '{"type":"object","properties":{"url":{"type":"string"}},"required":["url"]}', True, @THttp);  {noi18n}
  McpRegister('whois', 'WHOIS (RDAP)', 'Tra chủ sở hữu tên miền / dải IP / số AS qua RDAP.',  {noi18n}
    '{"type":"object","properties":{"query":{"type":"string"}},"required":["query"]}', True, @TWhois);  {noi18n}
  McpRegister('public_ip', 'Public IP', 'IP công cộng (Internet) của mạng đang dùng.', '{"type":"object","properties":{}}',  {noi18n}
    True, @TPublicIp);
  McpRegister('discover_devices', 'Identify devices (mDNS / SSDP)',
    'Nhận diện thiết bị trong mạng nội bộ qua mDNS (Bonjour) và SSDP/UPnP: tên, hãng, model, dịch vụ (máy in, TV, camera, router…).',  {noi18n}
    '{"type":"object","properties":{"wait_ms":{"type":"integer","default":3000}}}', True, @TDiscover);  {noi18n}
  McpRegister('snmp_get', 'SNMP system info', 'Đọc thông tin hệ thống của thiết bị qua SNMP v2c (sysName, sysDescr, uptime…).',  {noi18n}
    '{"type":"object","properties":{"host":{"type":"string"},"community":{"type":"string"}},"required":["host"]}', True, @TSnmp);  {noi18n}
  McpRegister('security_audit', 'Security audit (read-only)',
    'Kiểm tra bảo mật chỉ đọc trên lần quét gần nhất: dịch vụ cũ không mã hóa, quản trị từ xa mở, SMBv1, chứng chỉ hết hạn / tự ký, UPnP… kèm cách khắc phục. Không dò mật khẩu, không khai thác.',  {noi18n}
    '{"type":"object","properties":{"target":{"type":"string"}}}', True, @TAudit);  {noi18n}

finalization
  DoneCriticalSection(EmitLock);

end.
