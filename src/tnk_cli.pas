{ tNetKit – chế độ dòng lệnh (không mở cửa sổ): quét theo lịch (Task Scheduler / cron), máy chủ, thử nhanh.
  Cùng lõi với giao diện (tnk_scan, tnk_model) – kết quả lưu chung lịch sử & kho thiết bị. }
unit tnk_cli;

{$mode objfpc}{$H+}

interface

function IsCliMode: Boolean;
function RunCli: Integer;

implementation

uses
  Classes, SysUtils, StrUtils, Math, tnk_brand, tnk_sys, tnk_i18n, tnk_net, tnk_sock, tnk_ports, tnk_scan,
  tnk_model, tnk_oui, tnk_update;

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

function IsCliMode: Boolean;
begin
  Result := HasOpt('--scan') or HasOpt('--ports') or HasOpt('--ping') or HasOpt('--ifaces') or HasOpt('--subnet') or
    HasOpt('--wol') or HasOpt('--vendor') or HasOpt('--history') or HasOpt('--diff') or HasOpt('--inventory') or
    HasOpt('--version') or HasOpt('--help') or HasOpt('-h') or HasOpt('--check-update');
end;

procedure Help;
begin
  WriteLn(AppName + ' ' + AppVersion + ' – ' + _(AppTagline));
  WriteLn;
  WriteLn(_('Cách dùng:'));
  WriteLn('  tNetKit-cli --ifaces                                  ' + _('card mạng & dải mạng của máy này'));  {noi18n}
  WriteLn('  tNetKit-cli --scan <dải> [tùy chọn]                    ' + _('quét thiết bị (192.168.1.0/24, 10.0.0.1-50…)'));  {noi18n}
  WriteLn('  tNetKit-cli --ports <máy> [--port-list <cổng>]         ' + _('quét cổng một máy'));  {noi18n}
  WriteLn('  tNetKit-cli --ping <máy> [-n 4]                        ' + _('ping (ICMP, tự dùng TCP nếu bị chặn)'));  {noi18n}
  WriteLn('  tNetKit-cli --subnet 192.168.1.10/24                   ' + _('máy tính subnet'));  {noi18n}
  WriteLn('  tNetKit-cli --wol AA:BB:CC:DD:EE:FF [--bcast <ip>]     ' + _('gửi gói Wake-on-LAN'));  {noi18n}
  WriteLn('  tNetKit-cli --vendor AA:BB:CC:DD:EE:FF                 ' + _('tra nhà sản xuất theo MAC'));  {noi18n}
  WriteLn('  tNetKit-cli --history | --diff | --inventory           ' + _('lịch sử quét, so sánh 2 lần gần nhất, kho thiết bị'));  {noi18n}
  WriteLn;
  WriteLn(_('Tùy chọn khi quét:'));
  WriteLn('  --port-list quick|common|all|22,80,443   ' + _('cổng cần quét (mặc định quick; none = không quét cổng)'));  {noi18n}
  WriteLn('  --threads 64  --timeout 700               ' + _('số luồng, thời gian chờ mỗi lần thăm dò (ms)'));  {noi18n}
  WriteLn('  --no-dns  --no-netbios  --banners         ' + _('bỏ tra tên / đọc dòng chào dịch vụ'));  {noi18n}
  WriteLn('  --csv <file>  --json <file>  --html <file> ' + _('xuất kết quả'));  {noi18n}
  WriteLn('  --no-save                                 ' + _('không lưu lịch sử & kho thiết bị'));  {noi18n}
  WriteLn('  --allow-public                            ' + _('cho quét IP công cộng (chỉ khi đã được phép)'));  {noi18n}
  WriteLn('  --lang vi|en                              ' + _('ngôn ngữ'));  {noi18n}
  WriteLn;
  WriteLn(_(ScopeNote));
end;

function Pad(const S: string; W: Integer): string;
begin
  Result := S;
  while Length(UTF8Decode(Result)) < W do
    Result := Result + ' ';
end;

procedure PrintDevices(const Devs: TDeviceArray);
var
  i: Integer;
  d: TDevice;
  k: TKnown;
  nm: string;
begin
  WriteLn(Pad(_('Địa chỉ IP'), 16) + Pad(_('Tên'), 22) + Pad('MAC', 19) + Pad(_('Nhà sản xuất'), 24) +
    Pad(_('Độ trễ'), 8) + _('Cổng mở'));
  for i := 0 to High(Devs) do
  begin
    d := Devs[i];
    if not d.Alive then
      Continue;
    nm := d.DisplayName;
    k := Store.FindKnown(DevKey(d));
    if (k <> nil) and (k.Name <> '') then
      nm := k.Name;
    if d.IsSelf then
      nm := nm + IfThen(nm <> '', ' ', '') + _('(máy này)');
    WriteLn(Pad(d.IpText, 16) + Pad(Copy(nm, 1, 21), 22) + Pad(d.Mac, 19) + Pad(Copy(d.Vendor, 1, 23), 24) +
      Pad(IfThen(d.RttMs >= 0, IntToStr(d.RttMs) + ' ms', '–'), 8) + d.PortsText(16));
  end;
end;

function CmdIfaces: Integer;
var
  ifs: TNetIfaceArray;
  i: Integer;
begin
  ifs := ListIfaces;
  if Length(ifs) = 0 then
  begin
    WriteLn(_('Không tìm thấy card mạng có địa chỉ IPv4.'));
    Exit(1);
  end;
  for i := 0 to High(ifs) do
  begin
    WriteLn(ifs[i].Name + IfThen(ifs[i].Desc <> '', ' – ' + ifs[i].Desc, ''));
    WriteLn('  IPv4     ' + IpToStr(ifs[i].Ip) + ' / ' + IpToStr(ifs[i].Mask) + '   ' + _('dải quét') + ': ' +
      IfaceSubnet(ifs[i]));
    if ifs[i].Gateway <> 0 then
      WriteLn('  Gateway  ' + IpToStr(ifs[i].Gateway));  {noi18n}
    if ifs[i].Mac <> '' then
      WriteLn('  MAC      ' + ifs[i].Mac + '  ' + VendorOf(ifs[i].Mac));  {noi18n}
  end;
  Result := 0;
end;

function CmdScan: Integer;
var
  opt: TScanOptions;
  sc: TScanner;
  devs, old: TDeviceArray;
  n, lastPct, newCnt: Integer;
  err, blocked, f, oldTarget: string;
  hist: THistArray;
  oldWhen: TDateTime;
  diff: TDiffArray;
  i: Integer;
begin
  opt := DefaultScanOptions;
  opt.Targets := OptVal('--scan');
  opt.Threads := StrToIntDef(OptVal('--threads'), Store.Settings.Threads);
  opt.TimeoutMs := StrToIntDef(OptVal('--timeout'), Store.Settings.TimeoutMs);
  opt.PortSpec := OptVal('--port-list', 'quick');
  if SameText(opt.PortSpec, 'none') then
    opt.PortSpec := '';
  opt.Resolve := not HasOpt('--no-dns');
  opt.NetBios := not HasOpt('--no-netbios');
  opt.Banners := HasOpt('--banners');
  if not TScanner.Validate(opt, n, err) then
  begin
    if err = 'too-many' then
      WriteLn(Format(_('Dải quá lớn – tối đa %d địa chỉ mỗi lần quét.'), [MAX_SCAN_HOSTS]))
    else
      WriteLn(_('Không hiểu dải / cổng: ') + err);
    Exit(2);
  end;
  if not HasOpt('--allow-public') and not CheckScope(opt.Targets, Store.Settings, blocked) then
  begin
    WriteLn(Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]));
    WriteLn(_(ScopeNote));
    WriteLn(_('Nếu đã được phép, thêm --allow-public.'));
    Exit(3);
  end;
  AuditLog('scan', opt.Targets + ' ports=' + opt.PortSpec + ' (cli)');
  WriteLn(Format(_('Đang quét %d địa chỉ (%s)…'), [n, opt.Targets]));
  sc := TScanner.Create(opt);
  try
    lastPct := -1;
    while not sc.Finished do
    begin
      Sleep(250);
      if (sc.Total > 0) and (sc.DoneCount * 10 div sc.Total <> lastPct) then
      begin
        lastPct := sc.DoneCount * 10 div sc.Total;
        Write(Format(#13'  %d / %d · %s: %d   ', [sc.DoneCount, sc.Total, _('đang bật'), sc.AliveCount]));
      end;
    end;
    WriteLn;
    if sc.Error <> '' then
    begin
      WriteLn(sc.Error);
      Exit(2);
    end;
    devs := sc.Snapshot;
  finally
    sc.Free;
  end;
  try
    WriteLn;
    PrintDevices(devs);
    WriteLn;
    WriteLn(Format(_('%d thiết bị đang bật.'), [Length(devs)]));
    // so sánh với lần quét gần nhất cùng dải
    hist := ListHistory;
    old := nil;
    for i := 0 to High(hist) do
      if hist[i].Target = opt.Targets then
      begin
        old := LoadScan(hist[i].FileName, oldTarget, oldWhen);
        Break;
      end;
    diff := nil;
    if Length(hist) > 0 then
    begin
      diff := DiffScans(old, devs);
      if old <> nil then
        for i := 0 to High(diff) do
          WriteLn('  ' + Pad(DiffKindName(diff[i].Kind), 18) + Pad(diff[i].Ip, 16) + diff[i].Name + '  ' + diff[i].Detail);
    end;
    FreeDevices(old);
    if not HasOpt('--no-save') then
    begin
      newCnt := Store.MergeScan(devs, Now);
      Store.SaveInventory;
      if Store.Settings.SaveHistory then
        SaveScan(opt.Targets, Now, devs);
      if newCnt > 0 then
        WriteLn(Format(_('%d thiết bị lần đầu thấy (đã thêm vào kho thiết bị).'), [newCnt]));
    end;
    f := OptVal('--csv');
    if f <> '' then
      ExportCsv(f, devs);
    f := OptVal('--json');
    if f <> '' then
      ExportJson(f, opt.Targets, Now, devs);
    f := OptVal('--html');
    if f <> '' then
      ExportHtml(f, opt.Targets, Now, devs, diff);
  finally
    FreeDevices(devs);
  end;
  Result := 0;
end;

function CmdPorts: Integer;
var
  ip: TIPv4;
  ports: TPortArray;
  err, blocked: string;
  res: TOpenPorts;
  i: Integer;
  t0: QWord;
begin
  if not ResolveHost(OptVal('--ports'), ip) then
  begin
    WriteLn(_('Không tìm thấy máy: ') + OptVal('--ports'));
    Exit(2);
  end;
  if not ParsePorts(OptVal('--port-list', 'common'), ports, err) then
  begin
    WriteLn(_('Không hiểu dải / cổng: ') + err);
    Exit(2);
  end;
  if not HasOpt('--allow-public') and not CheckScope(IpToStr(ip), Store.Settings, blocked) then
  begin
    WriteLn(Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]));
    WriteLn(_('Nếu đã được phép, thêm --allow-public.'));
    Exit(3);
  end;
  AuditLog('ports', IpToStr(ip) + ' ' + OptVal('--port-list', 'common') + ' (cli)');
  WriteLn(Format(_('Quét %d cổng TCP trên %s…'), [Length(ports), IpToStr(ip)]));
  t0 := GetTickCount64;
  res := ScanHostPorts(ip, ports, StrToIntDef(OptVal('--timeout'), 800), HasOpt('--banners'));
  for i := 0 to High(res) do
    WriteLn(Pad(IntToStr(res[i].Port) + '/tcp', 10) + Pad(ServiceName(res[i].Port), 12) + Pad(ServiceDesc(res[i].Port), 30) +
      res[i].Banner);
  WriteLn(Format(_('%d cổng mở · %.1f giây'), [Length(res), (GetTickCount64 - t0) / 1000]));
  Result := 0;
end;

function CmdPing: Integer;
var
  ip: TIPv4;
  i, n, r, ms, ttl, ok: Integer;
  st: TPortStates;
begin
  if not ResolveHost(OptVal('--ping'), ip) then
  begin
    WriteLn(_('Không tìm thấy máy: ') + OptVal('--ping'));
    Exit(2);
  end;
  n := StrToIntDef(OptVal('-n'), 4);
  ok := 0;
  for i := 1 to n do
  begin
    r := IcmpPing(ip, 1000, ms, ttl);
    if r = 1 then
    begin
      Inc(ok);
      WriteLn(Format(_('Trả lời từ %s: %d ms, TTL=%d'), [IpToStr(ip), ms, ttl]));
    end
    else if r = 0 then
      WriteLn(_('Hết thời gian chờ.'))
    else
    begin
      // hệ thống không cho gửi ICMP – thử TCP
      if TcpSweep(ip, DISCOVERY_PORTS, 1000, st, ms) then
      begin
        Inc(ok);
        WriteLn(Format(_('TCP trả lời từ %s: %d ms'), [IpToStr(ip), ms]));
      end
      else
        WriteLn(_('Không trả lời (TCP).'));
    end;
    if i < n then
      Sleep(1000);
  end;
  WriteLn(Format(_('%d / %d lần có trả lời.'), [ok, n]));
  Result := IfThen(ok > 0, 0, 1);
end;

function CmdSubnet: Integer;
var
  inf: TSubnetInfo;
  err: string;
begin
  if not CalcSubnet(OptVal('--subnet'), inf, err) then
  begin
    WriteLn(_('Không hiểu địa chỉ / mặt nạ: ') + err);
    Exit(2);
  end;
  WriteLn(Pad(_('Địa chỉ'), 20) + IpToStr(inf.Ip));
  WriteLn(Pad(_('Mặt nạ mạng'), 20) + IpToStr(inf.Mask) + ' (/' + IntToStr(inf.Prefix) + ')');
  WriteLn(Pad('Wildcard', 20) + IpToStr(inf.Wildcard));  {noi18n}
  WriteLn(Pad(_('Địa chỉ mạng'), 20) + IpToStr(inf.Network));
  WriteLn(Pad('Broadcast', 20) + IpToStr(inf.Broadcast));  {noi18n}
  WriteLn(Pad(_('Dải máy'), 20) + IpToStr(inf.First) + ' – ' + IpToStr(inf.Last));
  WriteLn(Pad(_('Số máy'), 20) + IntToStr(inf.Hosts));
  WriteLn(Pad(_('Lớp'), 20) + inf.IpClass + IfThen(inf.IsPrivate, ' · ' + _('dải nội bộ'), ''));
  Result := 0;
end;

function CmdWol: Integer;
var
  b: TIPv4;
begin
  if not StrToIp(OptVal('--bcast', '255.255.255.255'), b) then
    b := $FFFFFFFF;
  if SendWol(OptVal('--wol'), b) then
  begin
    WriteLn(Format(_('Đã gửi gói Wake-on-LAN tới %s.'), [NormMac(OptVal('--wol'))]));
    AuditLog('wol', NormMac(OptVal('--wol')) + ' (cli)');
    Result := 0;
  end
  else
  begin
    WriteLn(_('MAC không hợp lệ hoặc không gửi được.'));
    Result := 2;
  end;
end;

function CmdHistory: Integer;
var
  h: THistArray;
  i: Integer;
begin
  h := ListHistory;
  for i := 0 to High(h) do
    WriteLn(FormatDateTime('yyyy-mm-dd hh:nn', h[i].When) + '  ' + Pad(h[i].Target, 30) +
      Format(_('%d thiết bị'), [h[i].Alive]));
  if Length(h) = 0 then
    WriteLn(_('Chưa có lần quét nào được lưu.'));
  Result := 0;
end;

function CmdDiff: Integer;
var
  h: THistArray;
  a, b: TDeviceArray;
  t: string;
  w: TDateTime;
  d: TDiffArray;
  i: Integer;
begin
  h := ListHistory;
  if Length(h) < 2 then
  begin
    WriteLn(_('Cần ít nhất 2 lần quét để so sánh.'));
    Exit(1);
  end;
  b := LoadScan(h[0].FileName, t, w);
  a := LoadScan(h[1].FileName, t, w);
  try
    d := DiffScans(a, b);
    WriteLn(FormatDateTime('yyyy-mm-dd hh:nn', h[1].When) + ' › ' + FormatDateTime('yyyy-mm-dd hh:nn', h[0].When));
    for i := 0 to High(d) do
      WriteLn('  ' + Pad(DiffKindName(d[i].Kind), 18) + Pad(d[i].Ip, 16) + d[i].Name + '  ' + d[i].Detail);
    if Length(d) = 0 then
      WriteLn(_('Không có thay đổi.'));
  finally
    FreeDevices(a);
    FreeDevices(b);
  end;
  Result := 0;
end;

function CmdInventory: Integer;
var
  i: Integer;
  k: TKnown;
begin
  for i := 0 to Store.KnownCount - 1 do
  begin
    k := Store.KnownAt(i);
    WriteLn(Pad(k.LastIp, 16) + Pad(k.Mac, 19) + Pad(IfThen(k.Name <> '', k.Name, k.LastName), 24) +
      Pad(k.LastVendor, 24) + FormatDateTime('yyyy-mm-dd', k.LastSeen));
  end;
  WriteLn(Format(_('%d thiết bị trong kho.'), [Store.KnownCount]));
  Result := 0;
end;

function RunCli: Integer;
var
  u: TUpdateInfo;
begin
  Result := 0;
  Store.Load;
  if OptVal('--lang') <> '' then
    I18nInit(OptVal('--lang'))
  else
    I18nInit(Store.Settings.Lang);
  SockInit;
  if HasOpt('--version') then
    WriteLn(AppName + ' ' + AppVersion)
  else if HasOpt('--help') or HasOpt('-h') then
    Help
  else if HasOpt('--ifaces') then
    Result := CmdIfaces
  else if HasOpt('--scan') then
    Result := CmdScan
  else if HasOpt('--ports') then
    Result := CmdPorts
  else if HasOpt('--ping') then
    Result := CmdPing
  else if HasOpt('--subnet') then
    Result := CmdSubnet
  else if HasOpt('--wol') then
    Result := CmdWol
  else if HasOpt('--vendor') then
    WriteLn(IfThen(VendorOf(OptVal('--vendor')) <> '', VendorOf(OptVal('--vendor')), _('Không rõ')))
  else if HasOpt('--history') then
    Result := CmdHistory
  else if HasOpt('--diff') then
    Result := CmdDiff
  else if HasOpt('--inventory') then
    Result := CmdInventory
  else if HasOpt('--check-update') then
  begin
    u := CheckForUpdate;
    if not u.Ok then
      WriteLn(u.Err)
    else if u.Newer then
      WriteLn(Format(_('Có bản mới %s.'), [u.Version]))
    else
      WriteLn(_('Đang dùng bản mới nhất.'));
  end;
end;

end.
