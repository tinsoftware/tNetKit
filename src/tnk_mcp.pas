{ tNetKit – máy chủ MCP (Model Context Protocol) qua stdio: `tNetKit-cli --mcp`. Cho trợ lý AI (Claude Desktop,
  Claude Code, ứng dụng hỗ trợ MCP khác) đọc kho thiết bị, lần quét, cảnh báo, giám sát và chạy công cụ mạng của
  tNetKit NGAY TRÊN MÁY NGƯỜI DÙNG – tNetKit không gửi dữ liệu đi đâu; trợ lý AI nhận gì là do ứng dụng AI đó.
  An toàn:
    - mọi công cụ chỉ đọc / chỉ thăm dò; không có công cụ thay đổi thiết bị, đăng nhập, dò mật khẩu;
    - quét & quét cổng theo PHẠM VI ĐƯỢC PHÉP (CheckScope – mặc định chỉ dải nội bộ), tối đa 1.024 địa chỉ mỗi lần,
      tắt được ở Cài đặt (McpScan); mọi lần quét ghi nhật ký kiểm toán với nguồn "mcp";
    - ứng dụng AI vẫn hỏi người dùng trước khi gọi công cụ (theo cài đặt của ứng dụng đó).
  Giao thức: JSON-RPC 2.0, mỗi thông điệp một dòng trên stdin / stdout; nhật ký ra stderr. }
unit tnk_mcp;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson;

type
  TMcpHandler = function(Args: TJSONObject; out IsError: Boolean): string;
  TMcpTool = record
    Name, Title, Desc, Schema: string;   // Schema: JSON Schema của tham số
    ReadOnly: Boolean;
    Handler: TMcpHandler;
  end;

{ đăng ký thêm công cụ (unit khác gọi ở initialization) }
procedure McpRegister(const Name, Title, Desc, Schema: string; ReadOnly: Boolean; Handler: TMcpHandler);
{ vòng lặp stdio – trả về mã thoát }
function RunMcpServer: Integer;
{ xử lý một thông điệp (dùng cho kiểm thử); '' nếu là thông báo không cần trả lời }
function McpHandleLine(const Line: string): string;
{ đoạn cấu hình mẫu cho Claude Desktop (claude_desktop_config.json) }
{ đường dẫn bản dòng lệnh để trợ lý AI chạy --mcp: tNetKit-cli cạnh exe (bản phát hành) → tnkcli → chính exe này }
function McpCliExe: string;
function McpConfigSnippet: string;

{ tiện ích cho handler }
function ArgStr(Args: TJSONObject; const Name: string; const Def: string = ''): string;
function ArgInt(Args: TJSONObject; const Name: string; Def: Integer): Integer;
function ArgBool(Args: TJSONObject; const Name: string; Def: Boolean): Boolean;

implementation

uses
  StrUtils, Math, jsonparser, tnk_brand, tnk_sys, tnk_i18n, tnk_net, tnk_sock, tnk_ports, tnk_scan, tnk_model,
  tnk_oui, tnk_watch, tnk_monitor, tnk_jobs, tnk_types;

var
  Tools: array of TMcpTool;

procedure McpRegister(const Name, Title, Desc, Schema: string; ReadOnly: Boolean; Handler: TMcpHandler);
begin
  SetLength(Tools, Length(Tools) + 1);
  Tools[High(Tools)].Name := Name;
  Tools[High(Tools)].Title := Title;
  Tools[High(Tools)].Desc := Desc;
  Tools[High(Tools)].Schema := Schema;
  Tools[High(Tools)].ReadOnly := ReadOnly;
  Tools[High(Tools)].Handler := Handler;
end;

function ArgStr(Args: TJSONObject; const Name: string; const Def: string): string;
var
  d: TJSONData;
begin
  Result := Def;
  if Args = nil then
    Exit;
  d := Args.Find(Name);
  if (d <> nil) and not (d.JSONType in [jtNull, jtArray, jtObject]) then
    Result := d.AsString;
end;

function ArgInt(Args: TJSONObject; const Name: string; Def: Integer): Integer;
begin
  Result := StrToIntDef(ArgStr(Args, Name, IntToStr(Def)), Def);
end;

function ArgBool(Args: TJSONObject; const Name: string; Def: Boolean): Boolean;
var
  v: string;
begin
  v := LowerCase(ArgStr(Args, Name, ''));
  if v = '' then
    Result := Def
  else
    Result := (v = 'true') or (v = '1');
end;

function Pad(const S: string; W: Integer): string;
begin
  Result := S;
  while Length(UTF8Decode(Result)) < W do
    Result := Result + ' ';
end;

{ bảng thiết bị dạng markdown – gọn cho trợ lý AI đọc }
function DevicesMd(const Devs: TDeviceArray): string;
var
  i: Integer;
  d: TDevice;
  k: TKnown;
  nm: string;
begin
  Result := '| IP | ' + _('Tên') + ' | MAC | ' + _('Nhà sản xuất') + ' | ' + _('Loại') + ' | ' + _('Cổng mở') + ' | ' +
    _('Trong kho') + ' |' + LineEnding + '|---|---|---|---|---|---|---|' + LineEnding;
  for i := 0 to High(Devs) do
  begin
    d := Devs[i];
    if not d.Alive then
      Continue;
    k := Store.FindKnown(DevKey(d));
    nm := d.DisplayName;
    if (k <> nil) and (k.Name <> '') then
      nm := k.Name;
    Result := Result + '| ' + d.IpText + IfThen(d.IsGateway, ' (router)', '') + IfThen(d.IsSelf, ' (' + _('máy này') + ')', '') +
      ' | ' + nm + ' | ' + d.Mac + ' | ' + d.Vendor + ' | ' + KindName(d.Kind) + ' | ' + d.PortsText(30) + ' | ' +
      ApprText(k) + ' |' + LineEnding;
  end;
end;

{ ---------- công cụ lõi ---------- }

function TNetworkInfo(Args: TJSONObject; out IsError: Boolean): string;
var
  ifs: TNetIfaceArray;
  i: Integer;
begin
  IsError := False;
  ifs := ListIfaces;
  Result := '';
  for i := 0 to High(ifs) do
    Result := Result + '- ' + ifs[i].Name + IfThen(ifs[i].Desc <> '', ' (' + ifs[i].Desc + ')', '') + ': IPv4 ' +
      IpToStr(ifs[i].Ip) + '/' + IntToStr(MaskToPrefix(ifs[i].Mask)) + ', ' + _('dải quét') + ' ' + IfaceSubnet(ifs[i]) +
      IfThen(ifs[i].Gateway <> 0, ', gateway ' + IpToStr(ifs[i].Gateway), '') +
      IfThen(ifs[i].Mac <> '', ', MAC ' + ifs[i].Mac, '') + LineEnding;
  if Result = '' then
    Result := _('Không tìm thấy card mạng có địa chỉ IPv4.');
  Result := Result + LineEnding + _(ScopeNote);
end;

function TListDevices(Args: TJSONObject; out IsError: Boolean): string;
var
  i, n: Integer;
  k: TKnown;
  q: string;
  onlyNew: Boolean;
begin
  IsError := False;
  q := LowerCase(ArgStr(Args, 'query'));
  onlyNew := ArgBool(Args, 'unapproved_only', False);
  Result := '| IP | MAC | ' + _('Tên') + ' | ' + _('Tên máy') + ' | ' + _('Nhà sản xuất') + ' | ' + _('Nhóm') + ' | ' +
    _('Ghi chú') + ' | ' + _('Duyệt') + ' | ' + _('Lần cuối thấy') + ' |' + LineEnding + '|---|---|---|---|---|---|---|---|---|' + LineEnding;
  n := 0;
  Store.Lock;
  try
    for i := 0 to Store.KnownCount - 1 do
    begin
      k := Store.KnownAt(i);
      if onlyNew and k.Approved then
        Continue;
      if (q <> '') and (Pos(q, LowerCase(k.LastIp + ' ' + k.Mac + ' ' + k.Name + ' ' + k.LastName + ' ' + k.LastVendor +
        ' ' + k.Group + ' ' + k.Note)) = 0) then
        Continue;
      Inc(n);
      Result := Result + '| ' + k.LastIp + ' | ' + k.Mac + ' | ' + k.Name + ' | ' + k.LastName + ' | ' + k.LastVendor +
        ' | ' + k.Group + ' | ' + StringReplace(k.Note, LineEnding, ' ', [rfReplaceAll]) + ' | ' +
        IfThen(k.Approved, '✓', '') + ' | ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', k.LastSeen) + ' |' + LineEnding;
    end;
  finally
    Store.Unlock;
  end;
  Result := Format(_('%d thiết bị trong kho.'), [n]) + LineEnding + LineEnding + Result;
end;

function TLastScan(Args: TJSONObject; out IsError: Boolean): string;
var
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
  n, i: Integer;
begin
  IsError := False;
  devs := LoadLastScan(ArgStr(Args, 'target'), t, w);
  try
    if devs = nil then
      Exit(_('Chưa có lần quét nào được lưu.'));
    n := 0;
    for i := 0 to High(devs) do
      if devs[i].Alive then
        Inc(n);
    Result := Format(_('Lần quét %s lúc %s: %d thiết bị đang bật.'), [t, FormatDateTime('dd"/"mm"/"yyyy hh:nn', w), n]) +
      LineEnding + LineEnding + DevicesMd(devs);
  finally
    FreeDevices(devs);
  end;
end;

function TListHistory(Args: TJSONObject; out IsError: Boolean): string;
var
  h: THistArray;
  i: Integer;
begin
  IsError := False;
  h := ListHistory;
  Result := '';
  for i := 0 to Min(High(h), 29) do
    Result := Result + '- ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', h[i].When) + ' · ' + h[i].Target + ' · ' +
      Format(_('%d thiết bị'), [h[i].Alive]) + LineEnding;
  if Result = '' then
    Result := _('Chưa có lần quét nào được lưu.');
end;

function TDiff(Args: TJSONObject; out IsError: Boolean): string;
var
  h: THistArray;
  i, a, b: Integer;
  target, t1, t2: string;
  w1, w2: TDateTime;
  d1, d2: TDeviceArray;
  df: TDiffArray;
begin
  IsError := False;
  target := ArgStr(Args, 'target');
  h := ListHistory;
  a := -1;
  b := -1;
  for i := 0 to High(h) do
    if (target = '') or (h[i].Target = target) then
    begin
      if target = '' then
        target := h[i].Target;
      if h[i].Target <> target then
        Continue;
      if a < 0 then
        a := i
      else if b < 0 then
      begin
        b := i;
        Break;
      end;
    end;
  if b < 0 then
    Exit(_('Cần ít nhất 2 lần quét cùng dải để so sánh.'));
  d1 := LoadScan(h[b].FileName, t1, w1);
  d2 := LoadScan(h[a].FileName, t2, w2);
  try
    df := DiffScans(d1, d2);
    Result := Format(_('So sánh %s: %s → %s'), [target, FormatDateTime('dd"/"mm"/"yyyy hh:nn', w1),
      FormatDateTime('dd"/"mm"/"yyyy hh:nn', w2)]) + LineEnding;
    if Length(df) = 0 then
      Result := Result + _('Không có thay đổi.')
    else
      for i := 0 to High(df) do
        Result := Result + '- ' + DiffKindName(df[i].Kind) + ': ' + df[i].Ip + IfThen(df[i].Name <> '', ' (' + df[i].Name + ')', '') +
          IfThen(df[i].Detail <> '', ' – ' + df[i].Detail, '') + LineEnding;
  finally
    FreeDevices(d1);
    FreeDevices(d2);
  end;
end;

function TScanNetwork(Args: TJSONObject; out IsError: Boolean): string;
var
  j: TScanJob;
  r: TScanResult;
  i: Integer;
begin
  IsError := True;
  if not Store.Settings.McpScan then
    Exit(_('Quét qua trợ lý AI đang tắt (tNetKit › Cài đặt › Trợ lý AI & MCP).'));
  j := DefaultScanJob(ArgStr(Args, 'target'));
  if j.Target = '' then
    Exit(_('Thiếu tham số target (VD 192.168.1.0/24).'));
  j.PortSpec := ArgStr(Args, 'ports', 'quick');
  j.MaxHosts := 1024;
  j.Source := 'mcp';
  j.Save := ArgBool(Args, 'save', True);
  r := RunScanJob(j, nil, nil);
  try
    if r.Code >= 2 then
      Exit(r.Err);
    IsError := False;
    Result := Format(_('%d thiết bị đang bật.'), [Length(r.Devs)]) + IfThen(r.NewCount > 0, ' ' +
      Format(_('%d thiết bị lần đầu thấy (đã thêm vào kho thiết bị).'), [r.NewCount]), '') + LineEnding + LineEnding +
      DevicesMd(r.Devs);
    if r.HasPrev and (Length(r.Diff) > 0) then
    begin
      Result := Result + LineEnding + _('Thay đổi so với lần quét trước:') + LineEnding;
      for i := 0 to High(r.Diff) do
        Result := Result + '- ' + DiffKindName(r.Diff[i].Kind) + ': ' + r.Diff[i].Ip + ' ' + r.Diff[i].Detail + LineEnding;
    end;
    if Length(r.Alerts) > 0 then
      Result := Result + LineEnding + AlertsText(r.Alerts, j.Target);
  finally
    FreeDevices(r.Devs);
  end;
end;

function TPortScan(Args: TJSONObject; out IsError: Boolean): string;
var
  ip: TIPv4;
  ports: TPortArray;
  err, blocked, host: string;
  res: TOpenPorts;
  i: Integer;
begin
  IsError := True;
  host := ArgStr(Args, 'host');
  if not Store.Settings.McpScan then
    Exit(_('Quét qua trợ lý AI đang tắt (tNetKit › Cài đặt › Trợ lý AI & MCP).'));
  if not ResolveHost(host, ip) then
    Exit(_('Không tìm thấy máy: ') + host);
  if not ParsePorts(ArgStr(Args, 'ports', 'common'), ports, err) then
    Exit(_('Không hiểu dải / cổng: ') + err);
  if not CheckScope(IpToStr(ip), Store.Settings, blocked) then
    Exit(Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + ' ' + _(ScopeNote));
  AuditLog('ports', IpToStr(ip) + ' ' + ArgStr(Args, 'ports', 'common') + ' (mcp)');
  res := ScanHostPorts(ip, ports, 800, True);
  IsError := False;
  Result := Format(_('%d cổng mở · %s'), [Length(res), IpToStr(ip)]) + LineEnding;
  for i := 0 to High(res) do
    Result := Result + '- ' + IntToStr(res[i].Port) + '/tcp ' + ServiceName(res[i].Port) + ' – ' + ServiceDesc(res[i].Port) +
      IfThen(res[i].Banner <> '', ' · banner: ' + res[i].Banner, '') + LineEnding;
end;

function TPing(Args: TJSONObject; out IsError: Boolean): string;
var
  ip: TIPv4;
  i, n, r, ms, ttl, ok: Integer;
  st: TPortStates;
begin
  IsError := True;
  if not ResolveHost(ArgStr(Args, 'host'), ip) then
    Exit(_('Không tìm thấy máy: ') + ArgStr(Args, 'host'));
  IsError := False;
  n := EnsureRange(ArgInt(Args, 'count', 4), 1, 10);
  ok := 0;
  Result := '';
  for i := 1 to n do
  begin
    r := IcmpPing(ip, 1000, ms, ttl);
    if r < 0 then
    begin
      if TcpSweep(ip, DISCOVERY_PORTS, 1000, st, ms) then
        r := 1;
      ttl := 0;
    end;
    if r = 1 then
    begin
      Inc(ok);
      Result := Result + Format(_('Trả lời từ %s: %d ms, TTL=%d'), [IpToStr(ip), ms, ttl]) + LineEnding;
    end
    else
      Result := Result + _('Hết thời gian chờ.') + LineEnding;
  end;
  Result := Result + Format(_('Đã gửi %d · nhận %d · mất %d%%'), [n, ok, (n - ok) * 100 div n]);
end;

function TSubnet(Args: TJSONObject; out IsError: Boolean): string;
var
  info: TSubnetInfo;
  err: string;
begin
  IsError := not CalcSubnet(ArgStr(Args, 'cidr'), info, err);
  if IsError then
    Exit(err);
  Result := 'Network ' + IpToStr(info.Network) + '/' + IntToStr(info.Prefix) + LineEnding + 'Mask ' + IpToStr(info.Mask) +
    LineEnding + 'Broadcast ' + IpToStr(info.Broadcast) + LineEnding + 'Hosts ' + IpToStr(info.First) + ' – ' +
    IpToStr(info.Last) + ' (' + IntToStr(info.Hosts) + ')';  {noi18n}
end;

function TVendor(Args: TJSONObject; out IsError: Boolean): string;
begin
  IsError := False;
  Result := VendorOf(ArgStr(Args, 'mac'));
  if Result = '' then
    Result := _('Không rõ');
end;

function TAlerts(Args: TJSONObject; out IsError: Boolean): string;
var
  sl: TStringList;
begin
  IsError := False;
  sl := RecentAlertLines(EnsureRange(ArgInt(Args, 'limit', 30), 1, 200));
  try
    if sl.Count = 0 then
      Result := _('Chưa có cảnh báo nào.')
    else
      Result := StringReplace(sl.Text, #9, ' | ', [rfReplaceAll]);
  finally
    sl.Free;
  end;
end;

function TMonitorStatus(Args: TJSONObject; out IsError: Boolean): string;
var
  i: Integer;
  t: TMonTarget;
begin
  IsError := False;
  Monitors.Load;
  if Monitors.Count = 0 then
    Exit(_('Chưa có mục giám sát nào.'));
  Result := '';
  Monitors.Lock;
  try
    for i := 0 to Monitors.Count - 1 do
    begin
      t := Monitors[i];
      Result := Result + '- ' + IfThen(t.Name <> '', t.Name + ' – ', '') + t.TargetText + ' (' + t.KindText + ', ' +
        Format(_('mỗi %d giây'), [t.Interval]) + ')' + IfThen(t.Checks > 0, ', ' +
        Format(_('hoạt động %.1f%%'), [t.UptimePct]), '') + LineEnding;
    end;
  finally
    Monitors.Unlock;
  end;
  Result := Result + _('(Trạng thái trực tiếp xem trong tNetKit › Giám sát; công cụ check_monitors kiểm tra ngay.)');
end;

function TCheckMonitors(Args: TJSONObject; out IsError: Boolean): string;
var
  i, ms: Integer;
  t: TMonTarget;
  err: string;
  ok: Boolean;
begin
  IsError := False;
  Monitors.Load;
  if Monitors.Count = 0 then
    Exit(_('Chưa có mục giám sát nào.'));
  Result := '';
  for i := 0 to Monitors.Count - 1 do
  begin
    t := Monitors[i];
    ok := CheckTarget(t, ms, err);
    Result := Result + '- ' + IfThen(ok, 'UP', 'DOWN') + ' ' + IfThen(t.Name <> '', t.Name + ' – ', '') + t.TargetText +  {noi18n}
      IfThen(ok, ' ' + IntToStr(ms) + ' ms', ' – ' + err) + LineEnding;
  end;
end;

const
  S_NONE = '{"type":"object","properties":{}}';  {noi18n}

procedure RegisterCore;
begin
  McpRegister('get_network_info', 'Network interfaces',
    'Card mạng, địa chỉ IPv4, dải mạng nội bộ và gateway của máy đang chạy tNetKit. Dùng trước khi quét để biết dải cần quét.',  {noi18n}
    S_NONE, True, @TNetworkInfo);
  McpRegister('list_devices', 'Device inventory',
    'Kho thiết bị đã biết (tên, nhóm, ghi chú do người dùng đặt, đã duyệt hay chưa, lần cuối thấy). Tham số: query (lọc chữ), unapproved_only.',  {noi18n}
    '{"type":"object","properties":{"query":{"type":"string"},"unapproved_only":{"type":"boolean"}}}', True, @TListDevices);  {noi18n}
  McpRegister('get_last_scan', 'Last scan result',
    'Kết quả lần quét gần nhất (hoặc của một dải target): IP, tên, MAC, hãng, loại, cổng mở.',  {noi18n}
    '{"type":"object","properties":{"target":{"type":"string","description":"VD 192.168.1.0/24; bỏ trống = lần gần nhất"}}}', True, @TLastScan);  {noi18n}
  McpRegister('list_scan_history', 'Scan history', 'Danh sách các lần quét đã lưu (30 lần gần nhất).', S_NONE, True,  {noi18n}
    @TListHistory);
  McpRegister('diff_last_scans', 'Changes between scans',
    'So sánh 2 lần quét gần nhất cùng dải: thiết bị mới, không còn thấy, đổi IP, đổi cổng.',  {noi18n}
    '{"type":"object","properties":{"target":{"type":"string"}}}', True, @TDiff);  {noi18n}
  McpRegister('scan_network', 'Scan network',
    'Quét một dải mạng nội bộ (chỉ dải được phép, tối đa 1024 địa chỉ): tìm thiết bị đang bật, MAC, hãng, cổng. Kết quả lưu vào kho & lịch sử, có cảnh báo thiết bị lạ.',  {noi18n}
    '{"type":"object","properties":{"target":{"type":"string","description":"192.168.1.0/24, 10.0.0.1-50…"},"ports":{"type":"string","description":"none | quick | common | 22,80,443","default":"quick"},"save":{"type":"boolean","default":true}},"required":["target"]}',  {noi18n}
    False, @TScanNetwork);
  McpRegister('port_scan', 'Port scan one host', 'Quét cổng TCP một máy trong phạm vi được phép, đọc banner dịch vụ.',  {noi18n}
    '{"type":"object","properties":{"host":{"type":"string"},"ports":{"type":"string","default":"common"}},"required":["host"]}',  {noi18n}
    True, @TPortScan);
  McpRegister('ping', 'Ping', 'Ping một máy (ICMP, tự dùng TCP nếu bị chặn), tối đa 10 lần.',  {noi18n}
    '{"type":"object","properties":{"host":{"type":"string"},"count":{"type":"integer","default":4}},"required":["host"]}',  {noi18n}
    True, @TPing);
  McpRegister('subnet_calc', 'Subnet calculator', 'Tính mạng, mặt nạ, broadcast, dải máy từ CIDR (VD 192.168.1.10/24).',  {noi18n}
    '{"type":"object","properties":{"cidr":{"type":"string"}},"required":["cidr"]}', True, @TSubnet);  {noi18n}
  McpRegister('lookup_vendor', 'MAC vendor', 'Tra nhà sản xuất card mạng theo địa chỉ MAC (cơ sở dữ liệu OUI có sẵn).',  {noi18n}
    '{"type":"object","properties":{"mac":{"type":"string"}},"required":["mac"]}', True, @TVendor);  {noi18n}
  McpRegister('recent_alerts', 'Recent alerts', 'Các cảnh báo gần đây (thiết bị lạ, MAC router đổi, mất kết nối…).',  {noi18n}
    '{"type":"object","properties":{"limit":{"type":"integer","default":30}}}', True, @TAlerts);  {noi18n}
  McpRegister('monitor_status', 'Monitors', 'Danh sách mục giám sát (ping / cổng / web) và tỉ lệ hoạt động.', S_NONE,  {noi18n}
    True, @TMonitorStatus);
  McpRegister('check_monitors', 'Check monitors now', 'Kiểm tra ngay mọi mục giám sát.', S_NONE, True, @TCheckMonitors);  {noi18n}
end;

{ ---------- JSON-RPC ---------- }

function Reply(Id: TJSONData; Res: TJSONData): string;
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('jsonrpc', '2.0');
    if Id <> nil then
      o.Add('id', Id.Clone)
    else
      o.Add('id', TJSONNull.Create);
    o.Add('result', Res);
    Result := o.AsJSON;
  finally
    o.Free;
  end;
end;

function ErrReply(Id: TJSONData; Code: Integer; const Msg: string): string;
var
  o, e: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('jsonrpc', '2.0');
    if Id <> nil then
      o.Add('id', Id.Clone)
    else
      o.Add('id', TJSONNull.Create);
    e := TJSONObject.Create;
    e.Add('code', Code);
    e.Add('message', Msg);
    o.Add('error', e);
    Result := o.AsJSON;
  finally
    o.Free;
  end;
end;

function ToolsList: TJSONObject;
var
  a: TJSONArray;
  t, ann: TJSONObject;
  i: Integer;
  sch: TJSONData;
begin
  a := TJSONArray.Create;
  for i := 0 to High(Tools) do
  begin
    t := TJSONObject.Create;
    t.Add('name', Tools[i].Name);
    t.Add('title', Tools[i].Title);
    t.Add('description', Tools[i].Desc);
    try
      sch := GetJSON(Tools[i].Schema);
    except
      sch := GetJSON(S_NONE);
    end;
    t.Add('inputSchema', sch);
    ann := TJSONObject.Create;
    ann.Add('readOnlyHint', Tools[i].ReadOnly);
    ann.Add('destructiveHint', False);
    ann.Add('openWorldHint', True);
    t.Add('annotations', ann);
    a.Add(t);
  end;
  Result := TJSONObject.Create;
  Result.Add('tools', a);
end;

function CallTool(Params: TJSONObject): TJSONObject;
var
  nm, txt: string;
  args: TJSONObject;
  i: Integer;
  isErr: Boolean;
  c: TJSONArray;
  item: TJSONObject;
begin
  nm := '';
  args := nil;
  if Params <> nil then
  begin
    nm := Params.Get('name', '');
    if Params.Find('arguments') is TJSONObject then
      args := TJSONObject(Params.Find('arguments'));
  end;
  isErr := True;
  txt := 'Unknown tool: ' + nm;  {noi18n}
  for i := 0 to High(Tools) do
    if Tools[i].Name = nm then
    begin
      try
        txt := Tools[i].Handler(args, isErr);
      except
        on E: Exception do
        begin
          isErr := True;
          txt := E.Message;
        end;
      end;
      Break;
    end;
  Result := TJSONObject.Create;
  c := TJSONArray.Create;
  item := TJSONObject.Create;
  item.Add('type', 'text');
  item.Add('text', txt);
  c.Add(item);
  Result.Add('content', c);
  Result.Add('isError', isErr);
end;

function McpHandleLine(const Line: string): string;
var
  j: TJSONData;
  o, res, info, caps, tl: TJSONObject;
  id: TJSONData;
  method, ver: string;
begin
  Result := '';
  if Trim(Line) = '' then
    Exit;
  try
    j := GetJSON(Line);
  except
    Exit(ErrReply(nil, -32700, 'Parse error'));  {noi18n}
  end;
  try
    if not (j is TJSONObject) then
      Exit(ErrReply(nil, -32600, 'Invalid Request'));  {noi18n}
    o := TJSONObject(j);
    id := o.Find('id');
    method := o.Get('method', '');
    if id = nil then
      Exit;   // thông báo (notifications/initialized…) – không trả lời
    if method = 'initialize' then
    begin
      ver := '2025-06-18';
      if (o.Find('params') is TJSONObject) then
        ver := TJSONObject(o.Find('params')).Get('protocolVersion', ver);
      if (ver <> '2024-11-05') and (ver <> '2025-03-26') and (ver <> '2025-06-18') then
        ver := '2025-06-18';
      res := TJSONObject.Create;
      res.Add('protocolVersion', ver);
      caps := TJSONObject.Create;
      tl := TJSONObject.Create;
      tl.Add('listChanged', False);
      caps.Add('tools', tl);
      res.Add('capabilities', caps);
      info := TJSONObject.Create;
      info.Add('name', 'tnetkit');
      info.Add('title', AppName);
      info.Add('version', AppVersion);
      res.Add('serverInfo', info);
      res.Add('instructions', 'tNetKit: network scanner & device inventory running on the user''s own computer. ' +  {noi18n}
        'Only scan networks the user manages or is authorised to scan; scans are limited to the allowed scope ' +  {noi18n}
        '(private ranges by default) and logged. Start with get_network_info, list_devices or get_last_scan.');  {noi18n}
      Exit(Reply(id, res));
    end;
    if method = 'ping' then
      Exit(Reply(id, TJSONObject.Create));
    if method = 'tools/list' then
      Exit(Reply(id, ToolsList));
    if method = 'tools/call' then
    begin
      if o.Find('params') is TJSONObject then
        Exit(Reply(id, CallTool(TJSONObject(o.Find('params')))))
      else
        Exit(Reply(id, CallTool(nil)));
    end;
    if (method = 'resources/list') then
    begin
      res := TJSONObject.Create;
      res.Add('resources', TJSONArray.Create);
      Exit(Reply(id, res));
    end;
    if (method = 'prompts/list') then
    begin
      res := TJSONObject.Create;
      res.Add('prompts', TJSONArray.Create);
      Exit(Reply(id, res));
    end;
    Result := ErrReply(id, -32601, 'Method not found: ' + method);  {noi18n}
  finally
    j.Free;
  end;
end;

function RunMcpServer: Integer;
var
  line, outp: string;
begin
  Result := 0;
  WriteLn(StdErr, AppName + ' ' + AppVersion + ' MCP server (stdio) – ' + DataDir);  {noi18n}
  Monitors.Load;
  while not EOF(Input) do
  begin
    ReadLn(Input, line);
    outp := McpHandleLine(line);
    if outp <> '' then
    begin
      WriteLn(Output, outp);
      Flush(Output);
    end;
  end;
end;

function McpCliExe: string;
begin
  Result := ExeDir + ExeName('tNetKit-cli');
  if not FileExists(Result) then
    Result := ExeDir + ExeName('tnkcli');
  if not FileExists(Result) then
    Result := ExpandFileName(ParamStr(0));
end;

function McpConfigSnippet: string;
var
  exe: string;
begin
  exe := McpCliExe;
  Result := '{' + LineEnding + '  "mcpServers": {' + LineEnding + '    "tnetkit": {' + LineEnding +
    '      "command": "' + StringReplace(exe, '\', '\\', [rfReplaceAll]) + '",' + LineEnding +
    '      "args": ["--mcp"]' + LineEnding + '    }' + LineEnding + '  }' + LineEnding + '}';  {noi18n}
end;

initialization
  RegisterCore;

end.
