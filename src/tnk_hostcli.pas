{ tNetKit – dòng lệnh & MCP cho "Máy này": thông tin mạng của máy (--host-info), chẩn đoán 7 bước (--doctor),
  kết nối đang mở (--connections), tổng quan mạng (--net-summary). Chỉ đọc – thao tác cần quyền quản trị chỉ có ở giao diện.
  Không phụ thuộc LCL. }
unit tnk_hostcli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function HostCliMode: Boolean;
function RunHostCli: Integer;
procedure HostHelp;
{ thông tin mạng của máy dạng chữ (dùng chung dòng lệnh / MCP / giao diện sao chép) }
function HostInfoText(H: TObject): string;

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_scan, tnk_model, tnk_jobs, tnk_mcp, tnk_host, tnk_doctor,
  tnk_netinfo, tnk_report, tnk_netplan;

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

function HostCliMode: Boolean;
begin
  Result := HasOpt('--host-info') or HasOpt('--doctor') or HasOpt('--connections') or HasOpt('--net-summary') or  {noi18n}
    HasOpt('--net-structure');  {noi18n}
end;

procedure HostHelp;
begin
  WriteLn;
  WriteLn(_('Máy này (chỉ đọc):'));
  WriteLn('  --host-info [--json]                             ' + _('card mạng, IP, DNS, route, tường lửa, proxy, VPN, chia sẻ'));  {noi18n}
  WriteLn('  --doctor [--offline] [--report <file.html>]      ' + _('chẩn đoán mạng 7 bước (card → IP → router → DNS → Internet)'));  {noi18n}
  WriteLn('  --connections [--all]                            ' + _('kết nối TCP / UDP đang mở và tiến trình'));  {noi18n}
  WriteLn('  --net-summary [--online] [--json]                ' + _('tổng quan mạng: subnet, router, DNS, NAT / CGNAT, tường lửa…'));  {noi18n}
  WriteLn('  --net-structure [--json]                         ' + _('cấu trúc mạng: tình huống nhận ra (NAT kép, VPN…), các mạng, router'));  {noi18n}
end;

function J(const A: TStringArray): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
  begin
    if i > 0 then
      Result := Result + ', ';
    Result := Result + A[i];
  end;
end;

function HostInfoText(H: TObject): string;
var
  hi: THostInfo;
  sl: TStringList;
  i: Integer;
  a, pa: THostAdapter;
  t: string;

  procedure KV(const K, V: string);
  begin
    if V <> '' then
      sl.Add('    ' + PadU(K, 24) + V);
  end;

begin
  hi := H as THostInfo;
  sl := TStringList.Create;
  try
    sl.Add(Format('%s · %s', [hi.HostName, hi.OS]));  {noi18n}
    if hi.Domain <> '' then
      sl.Add(_('Miền (domain): ') + hi.Domain);
    pa := hi.Primary;
    for i := 0 to High(hi.Adapters) do
    begin
      a := hi.Adapters[i];
      if a.Kind = akLoopback then
        Continue;
      sl.Add('');
      t := a.Name + '  [' + a.KindText + ' · ' + a.StateLabel + ']';
      if a = pa then
        t := t + '  ← ' + _('đang ra Internet');
      sl.Add(t);
      KV(_('Phần cứng'), a.Desc);
      KV('MAC', a.Mac);  {noi18n}
      if a.SpeedBps > 0 then
        KV(_('Tốc độ'), SpeedText(a.SpeedBps));
      KV('IPv4', J(a.Ipv4));  {noi18n}
      KV('IPv6', J(a.Ipv6));  {noi18n}
      KV('Gateway', J(a.Gateways));  {noi18n}
      KV('DNS', J(a.Dns));  {noi18n}
      if a.Dhcp = 1 then
        KV(_('Cấp địa chỉ'), 'DHCP ' + a.DhcpServer)  {noi18n}
      else if a.Dhcp = 0 then
        KV(_('Cấp địa chỉ'), _('IP tĩnh'));
      if a.Profile <> '' then
        KV(_('Hồ sơ mạng'), a.ProfileName + ' · ' + a.Profile);
      if a.Kind = akWifi then
      begin
        KV('SSID', a.Ssid);  {noi18n}
        if a.Signal >= 0 then
          KV(_('Sóng'), Format('%d%% · %s %d · %s', [a.Signal, _('kênh'), a.Channel, a.WifiAuth]));  {noi18n}
      end;
      if a.DrvVersion <> '' then
        KV('Driver', Trim(a.DrvProvider + ' ' + a.DrvVersion + ' ' + a.DrvDate));  {noi18n}
      if a.Problem > 0 then
        KV(_('Lỗi thiết bị'), ProblemText(a.Problem));
    end;
    if Length(hi.Routes) > 0 then
    begin
      sl.Add('');
      sl.Add(_('Bảng định tuyến (route mặc định):'));
      for i := 0 to High(hi.Routes) do
        sl.Add(Format('    %-18s → %-16s %-12s metric %d', [hi.Routes[i].Dest, hi.Routes[i].NextHop, hi.Routes[i].IfName,  {noi18n}
          hi.Routes[i].Metric]));
    end;
    if Length(hi.Firewall) > 0 then
    begin
      sl.Add('');
      sl.Add(_('Tường lửa:'));
      for i := 0 to High(hi.Firewall) do
        sl.Add(Format('    %-10s %s', [hi.Firewall[i].Name, hi.Firewall[i].Enabled]));  {noi18n}
    end;
    if hi.FwService <> '' then
      sl.Add(_('Tường lửa: ') + hi.FwService);
    if hi.Proxy <> '' then
      sl.Add('Proxy: ' + hi.Proxy);  {noi18n}
    for i := 0 to High(hi.Vpns) do
      sl.Add('VPN: ' + hi.Vpns[i].Name + ' · ' + hi.Vpns[i].Status + ' · ' + hi.Vpns[i].Server);  {noi18n}
    if Length(hi.Shares) > 0 then
    begin
      sl.Add('');
      sl.Add(_('Thư mục chia sẻ:'));
      for i := 0 to High(hi.Shares) do
        sl.Add(Format('    %-12s %-24s %s', [hi.Shares[i].Name, hi.Shares[i].Path, hi.Shares[i].Access]));  {noi18n}
    end;
    if hi.Smb1 <> '' then
      sl.Add('SMBv1: ' + hi.Smb1);  {noi18n}
    for i := 0 to hi.Notes.Count - 1 do
      sl.Add('! ' + hi.Notes[i]);  {noi18n}
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function ConnText(All: Boolean): string;
var
  rows: TConnArray;
  sl: TStringList;
  i, n: Integer;
  r, l: string;
begin
  if not ListConnections(rows) then
    Exit(_('Không đọc được bảng kết nối.'));
  sl := TStringList.Create;
  try
    sl.Add(PadU('', 6) + PadU(_('Cục bộ'), 23) + PadU(_('Từ xa'), 23) + PadU(_('Trạng thái'), 13) + _('Tiến trình'));
    n := 0;
    for i := 0 to High(rows) do
    begin
      if not All and (rows[i].Proto = 'TCP') and (rows[i].State <> 'ESTABLISHED') and (rows[i].State <> 'LISTEN') then  {noi18n}
        Continue;
      l := IpToStr(rows[i].LocalIp) + ':' + IntToStr(rows[i].LocalPort);
      if rows[i].RemotePort > 0 then
        r := IpToStr(rows[i].RemoteIp) + ':' + IntToStr(rows[i].RemotePort)
      else
        r := '*';
      sl.Add(Format('%-5s %-22s %-22s %-12s %s', [rows[i].Proto, l, r, rows[i].State,  {noi18n}
        Trim(rows[i].Process + ' ' + IfThen(rows[i].Pid > 0, '(' + IntToStr(rows[i].Pid) + ')', ''))]));  {noi18n}
      Inc(n);
    end;
    sl.Add(Format(_('%d kết nối'), [n]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function SummaryFor(Online: Boolean): TNetSummary;
var
  h: THostInfo;
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
begin
  h := CollectHost;
  try
    devs := LoadLastScan('', t, w);
    try
      Result := CollectNetSummary(h, devs, Online, nil);
    finally
      FreeDevices(devs);
    end;
  finally
    h.Free;
  end;
end;

{ cấu trúc mạng theo lần quét gần nhất (đường đi đã dò + thiết lập networks.json) }
function StructureFor: TTopoReport;
var
  hist: THistArray;
  devs: TDeviceArray;
  routes: TScanRoutes;
  t: string;
  w: TDateTime;
begin
  devs := nil;
  routes := nil;
  if EnvUtf8('TNK_DEMO') = '1' then   {noi18n}
    routes := DemoRoutes;
  hist := ListHistory;
  if Length(hist) > 0 then
  begin
    devs := LoadScan(hist[0].FileName, t, w);
    routes := LoadScanRoutes(hist[0].FileName);
  end;
  try
    Result := AnalyzeTopology(routes, devs, NetPlan);
  finally
    FreeDevices(devs);
  end;
end;

function RunHostCli: Integer;
var
  h: THostInfo;
  r: TDocResult;
  ns: TNetSummary;
  jo: TJSONObject;
  f: string;
  sl: TStringList;
begin
  Result := 0;
  if HasOpt('--host-info') then
  begin
    h := CollectHost;
    try
      if HasOpt('--json') then
      begin
        jo := h.ToJson;
        WriteLn(jo.FormatJSON);
        jo.Free;
      end
      else
        Write(HostInfoText(h));
    finally
      h.Free;
    end;
  end
  else if HasOpt('--doctor') then
  begin
    AuditLog('doctor', IfThen(HasOpt('--offline'), 'offline', 'online') + ' (cli)');  {noi18n}
    r := RunDoctorSync(not HasOpt('--offline'), h);
    try
      Write(DoctorText(r));
      f := OptVal('--report');
      if f <> '' then
      begin
        sl := TStringList.Create;
        try
          sl.Text := ReportHtml(DoctorReport(r, h));
          sl.WriteBOM := False;
          sl.SaveToFile(f, TEncoding.UTF8);
        finally
          sl.Free;
        end;
        WriteLn(_('Đã lưu báo cáo: ') + f);
      end;
      if r.VerdictStatus = dsFail then
        Result := 2;
    finally
      h.Free;
    end;
  end
  else if HasOpt('--connections') then
    Write(ConnText(HasOpt('--all')))
  else if HasOpt('--net-structure') then
  begin
    if HasOpt('--json') then
      WriteLn(TopoReportJson(StructureFor))
    else
      Write(TopoReportText(StructureFor));
  end
  else if HasOpt('--net-summary') then
  begin
    AuditLog('net-summary', IfThen(HasOpt('--online'), 'online', 'local') + ' (cli)');  {noi18n}
    ns := SummaryFor(HasOpt('--online'));
    try
      if HasOpt('--json') then
      begin
        jo := ns.ToJson;
        WriteLn(jo.FormatJSON);
        jo.Free;
      end
      else
        Write(ns.ToText);
    finally
      ns.Free;
    end;
  end;
end;

{ ---------- MCP (chỉ đọc) ---------- }

function THostInfoTool(Args: TJSONObject; out IsError: Boolean): string;
var
  h: THostInfo;
  jo: TJSONObject;
begin
  IsError := False;
  h := CollectHost;
  try
    jo := h.ToJson;
    Result := jo.FormatJSON;
    jo.Free;
  finally
    h.Free;
  end;
end;

function TDiagnose(Args: TJSONObject; out IsError: Boolean): string;
var
  h: THostInfo;
  r: TDocResult;
begin
  IsError := False;
  AuditLog('doctor', 'mcp');  {noi18n}
  r := RunDoctorSync(ArgBool(Args, 'online', True), h);
  h.Free;
  Result := DoctorText(r);
end;

function TConns(Args: TJSONObject; out IsError: Boolean): string;
begin
  IsError := False;
  Result := ConnText(ArgBool(Args, 'all', False));
end;

function TNetSum(Args: TJSONObject; out IsError: Boolean): string;
var
  ns: TNetSummary;
begin
  IsError := False;
  AuditLog('net-summary', 'mcp');  {noi18n}
  ns := SummaryFor(ArgBool(Args, 'online', False));
  try
    Result := ns.ToText;
  finally
    ns.Free;
  end;
end;

function TNetStruct(Args: TJSONObject; out IsError: Boolean): string;
begin
  IsError := False;
  Result := TopoReportText(StructureFor);
end;

initialization
  McpRegister('net_structure', 'Network structure',
    'Cấu trúc mạng theo lần quét gần nhất: tình huống nhận ra (một router, NAT kép, CGNAT, VPN toàn phần / tách luồng, cổng VPN trong LAN, nhiều card, nhiều mạng con, VPN site-to-site, hop ẩn) kèm bằng chứng & cách thiết lập; các mạng (loại, router, đi qua, độ tin cậy). Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TNetStruct);  {noi18n}
  McpRegister('host_info', 'This computer – network info',
    'Thông tin mạng của máy chạy tNetKit: card mạng (loại, trạng thái, tốc độ, MAC, IP, gateway, DNS, DHCP, Wi-Fi, driver), route, tường lửa, proxy, VPN, thư mục chia sẻ. Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{}}', True, @THostInfoTool);  {noi18n}
  McpRegister('diagnose_network', 'Network troubleshooter',
    'Chẩn đoán mạng 7 bước theo mô hình OSI: card & cáp → IP → gateway → DNS → Internet → chất lượng (trễ, dao động, mất gói) → cấu hình (hồ sơ mạng, tường lửa, proxy, VPN); kèm khuyến nghị. online=false: không liên hệ máy ngoài mạng nội bộ.',  {noi18n}
    '{"type":"object","properties":{"online":{"type":"boolean","default":true}}}', True, @TDiagnose);  {noi18n}
  McpRegister('connections', 'Active connections',
    'Kết nối TCP / UDP đang mở trên máy này kèm tiến trình (như netstat -ano). all=true: gồm cả TIME_WAIT…',  {noi18n}
    '{"type":"object","properties":{"all":{"type":"boolean","default":false}}}', True, @TConns);  {noi18n}
  McpRegister('net_summary', 'Network summary',
    'Tổng quan mạng hiện tại: subnet, card mạng, router (MAC, hãng, cổng mở, UPnP), DHCP, DNS, IP WAN / IP công cộng, kiểu NAT (một lớp / NAT kép / CGNAT), tường lửa, VPN, IPv6, dịch vụ trong mạng (từ lần quét gần nhất) + phát hiện & khuyến nghị. online=true mới hỏi IP công cộng.',  {noi18n}
    '{"type":"object","properties":{"online":{"type":"boolean","default":false}}}', True, @TNetSum);  {noi18n}

end.
