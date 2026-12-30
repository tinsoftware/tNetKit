{ tNetKit – chế độ dòng lệnh (không mở cửa sổ): quét theo lịch (Task Scheduler / cron), máy chủ, thử nhanh.
  Cùng lõi với giao diện (tnk_scan, tnk_model) – kết quả lưu chung lịch sử & kho thiết bị. }
unit tnk_cli;

{$mode objfpc}{$H+}

interface

function IsCliMode: Boolean;
function RunCli: Integer;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF} Classes, SysUtils, StrUtils, Math, tnk_brand, tnk_sys, tnk_i18n, tnk_types, tnk_net,
  tnk_sock, tnk_ports, tnk_scan, tnk_model, tnk_oui, tnk_update, tnk_watch, tnk_jobs, tnk_monitor, tnk_topo, tnk_mcp,
  tnk_serve, tnk_clitools, tnk_hostcli, tnk_logcli, tnk_logrecv, tnk_invcli, tnk_invsrv, tnk_report, tnk_maplib, tnk_license, tnk_pro, tkit_link, tnk_kitlink, tnk_mcpclients, tkit_browser, tnk_fieldcli, tnk_opscli, tnk_powercli, tnk_power, tnk_infracli, tnk_diagcli, tnk_ntp, tnk_pubcli;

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
    HasOpt('--wol') or HasOpt('--vendor') or HasOpt('--mac-info') or HasOpt('--map-templates') or HasOpt('--history') or HasOpt('--diff') or HasOpt('--inventory') or
    HasOpt('--version') or HasOpt('--help') or HasOpt('-h') or HasOpt('--check-update') or HasOpt('--mcp') or
    HasOpt('--mcp-config') or HasOpt('--test-alert') or HasOpt('--monitor') or HasOpt('--agent') or HasOpt('--serve') or
    HasOpt('--topology') or HasOpt('--export-inventory') or HasOpt('--import-inventory') or HasOpt('--serve-token') or
    HasOpt('--alerts') or HasOpt('--license') or HasOpt('--machine-id') or HasOpt('--activate') or HasOpt('--deactivate') or
    HasOpt('--capabilities') or HasOpt('--find-app') or HasOpt('--mcp-clients') or HasOpt('--mcp-install') or
    HasOpt('--mcp-uninstall') or HasOpt('--browser-status') or HasOpt('--browser-install') or HasOpt('--browser-uninstall') or
    ExtraCliMode or HostCliMode or PowerCliMode or LogCliMode or InvCliMode or FieldCliMode or OpsCliMode or InfraCliMode or DiagCliMode or PubCliMode;
end;

procedure Help;
begin
  WriteLn(AppName + ' ' + AppVersion + ' – ' + _(AppTagline));
  WriteLn;
  WriteLn(_('Cách dùng:'));
  WriteLn('  tNetKit-cli --ifaces                                  ' + _('card mạng & dải mạng của máy này'));  {noi18n}
  WriteLn('  tNetKit-cli --scan <dải> [tùy chọn]                    ' + _('quét thiết bị (192.168.1.0/24, 10.0.0.1-50, @local = mọi mạng của máy này…)'));  {noi18n}
  WriteLn('  tNetKit-cli --ports <máy> [--port-list <cổng>]         ' + _('quét cổng một máy'));  {noi18n}
  WriteLn('  tNetKit-cli --ping <máy> [-n 4]                        ' + _('ping (ICMP, tự dùng TCP nếu bị chặn)'));  {noi18n}
  WriteLn('  tNetKit-cli --subnet 192.168.1.10/24                   ' + _('máy tính subnet'));  {noi18n}
  WriteLn('  tNetKit-cli --wol AA:BB:CC:DD:EE:FF [--bcast <ip>]     ' + _('gửi gói Wake-on-LAN'));  {noi18n}
  WriteLn('  tNetKit-cli --vendor AA:BB:CC:DD:EE:FF                 ' + _('tra nhà sản xuất theo MAC'));  {noi18n}
  WriteLn('  tNetKit-cli --mac-info "<MAC, tiền tố, bảng arp -a…>"  ' + _('tra MAC chi tiết: hãng, loại địa chỉ, có trong kho / lần quét không'));  {noi18n}
  WriteLn('  tNetKit-cli --history | --diff | --inventory           ' + _('lịch sử quét, so sánh 2 lần gần nhất, kho thiết bị'));  {noi18n}
  WriteLn;
  WriteLn(_('Cảnh báo, giám sát, máy chủ:'));
  WriteLn('  --scan <dải> --alert                       ' + _('quét rồi gửi cảnh báo (Telegram / email / webhook)'));  {noi18n}
  WriteLn('  --test-alert telegram|email|webhook       ' + _('gửi thử một kênh cảnh báo'));  {noi18n}
  WriteLn('  --alerts [30]                             ' + _('các cảnh báo gần đây'));  {noi18n}
  WriteLn('  --monitor list|check|add <mục tiêu>|del <mã> [--name x] [--every 60]');  {noi18n}
  WriteLn('                                            ' + _('giám sát ping / cổng TCP / web'));  {noi18n}
  WriteLn('  --agent [--target <dải>] [--every 60]     ' + _('chạy nền: lịch quét + giám sát + cảnh báo'));  {noi18n}
  WriteLn('          [--with-collector] [--with-logs]   ' + _('bật máy nhận kiểm kê / bộ nhận nhật ký cho lần chạy này (Docker, NAS)'));  {noi18n}
  WriteLn('  --serve [--port 8765] [--bind 127.0.0.1]  ' + _('bảng điều khiển web chỉ xem (kèm --agent được)'));  {noi18n}
  WriteLn('  --serve-token                             ' + _('mã truy cập khi mở bảng điều khiển ra mạng'));  {noi18n}
  WriteLn('  --mcp  |  --mcp-config                    ' + _('máy chủ MCP cho trợ lý AI (stdio) / cấu hình mẫu'));  {noi18n}
  WriteLn('  --mcp-clients                           ' + _('liệt kê trợ lý AI trên máy (Claude Desktop, Claude Code, Cursor, Windsurf, Antigravity, Gemini CLI, VS Code…)'));  {noi18n}
  WriteLn('  --mcp-install <key|all>                 ' + _('tự thêm tnetkit vào cấu hình trợ lý AI (sao lưu tệp cũ)'));  {noi18n}
  WriteLn('  --mcp-uninstall <key|all>               ' + _('gỡ tnetkit khỏi cấu hình trợ lý AI'));  {noi18n}
  WriteLn('  --topology <file.html> [--target <dải>]   ' + _('sơ đồ mạng từ lần quét gần nhất'));  {noi18n}
  WriteLn('  --export-inventory <file.csv> | --import-inventory <file.csv>  ' + _('xuất / nhập kho thiết bị'));  {noi18n}
  ExtraHelp;
  DiagHelp;
  HostHelp;
  PowerHelp;
  FieldHelp;
  OpsHelp;
  InfraHelp;
  PubHelp;
  LogHelp;
  InvHelp;
  WriteLn;
  WriteLn(_('Ứng dụng liên kết (tKit Link – app tinsoftware trên máy này):'));
  WriteLn('  --capabilities                            ' + _('khả năng tNetKit nhận khi app khác gọi (JSON)'));  {noi18n}
  WriteLn('  --find-app tfa|tva                        ' + _('tìm app tinsoftware khác: đường dẫn, phiên bản, nguồn (mã thoát 1 = chưa có)'));  {noi18n}
  WriteLn('  tNetKit --page shares|scan|map|…          ' + _('(bản giao diện) mở thẳng thẻ / trang – app khác gọi sang'));  {noi18n}
  WriteLn;
  WriteLn(_('Bản quyền Pro (dùng thử 30 ngày; mã thoát 4 = tính năng PRO đang khoá):'));
  WriteLn('  --license | --machine-id                  ' + _('tình trạng Pro, tính năng PRO, mã máy'));  {noi18n}
  WriteLn('  --activate <mã | file.lic>                ' + _('mã ngắn TNK-XXXX-… (online) hoặc mã dài TNK1-… / file .lic'));  {noi18n}
  WriteLn('  --deactivate                              ' + _('gỡ mã khỏi máy này (mã online: trả lại 1 chỗ máy)'));  {noi18n}
  WriteLn;
  WriteLn(_('Tùy chọn khi quét:'));
  WriteLn('  --port-list quick|common|all|22,80,443   ' + _('cổng cần quét (mặc định quick; none = không quét cổng)'));  {noi18n}
  WriteLn('  --threads 64  --timeout 700               ' + _('số luồng, thời gian chờ mỗi lần thăm dò (ms)'));  {noi18n}
  WriteLn('  --no-dns  --no-netbios  --banners         ' + _('bỏ tra tên / đọc dòng chào dịch vụ'));  {noi18n}
  WriteLn('  --no-trace                                ' + _('không dò đường (traceroute) tới Internet & mạng ở xa'));  {noi18n}
  WriteLn('  --csv <file>  --json <file>  --html <file> ' + _('xuất kết quả'));  {noi18n}
  WriteLn('  --clean       ' + _('báo cáo HTML sạch: không ghi tên, logo, chân trang tNetKit (PRO)'));  {noi18n}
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
    WriteLn(ifs[i].Name + IfThen(ifs[i].Desc <> '', ' – ' + ifs[i].Desc, '') +
      IfThen(IfaceIsVirtual(ifs[i]), '  [' + _('card ảo / VPN – không quét mặc định') + ']', ''));
    WriteLn('  IPv4     ' + IpToStr(ifs[i].Ip) + ' / ' + IpToStr(ifs[i].Mask) + '   ' + _('dải quét') + ': ' +
      IfaceSubnet(ifs[i]));
    if ifs[i].Gateway <> 0 then
      WriteLn('  Gateway  ' + IpToStr(ifs[i].Gateway));  {noi18n}
    if ifs[i].Mac <> '' then
      WriteLn('  MAC      ' + ifs[i].Mac + '  ' + VendorOf(ifs[i].Mac));  {noi18n}
  end;
  WriteLn;
  WriteLn(_('Mạng của máy này') + ' (@local): ' + String.Join(', ', LocalSubnets(0)));
  WriteLn(_('Mạng /24 của từng card') + ' (@local24): ' + String.Join(', ', LocalSubnets(1)));
  WriteLn(_('Máy chủ DNS đang dùng') + ': ' + String.Join(', ', CurrentDnsServers));
  Result := 0;
end;

{ ---------- 0.2 → 0.6: cảnh báo, giám sát, máy chủ, MCP ---------- }

type
  TCliOut = class
    procedure Emit(const S: string);
  end;

procedure TCliOut.Emit(const S: string);
begin
  WriteLn(S);
end;

var
  CliOut: TCliOut;

function Emitter: TEmitProc;
begin
  if CliOut = nil then
    CliOut := TCliOut.Create;
  Result := @CliOut.Emit;
end;

procedure PrintAlerts(const A: TAlertArray);
var
  i: Integer;
begin
  if Length(A) = 0 then
    Exit;
  WriteLn;
  WriteLn(Format(_('%d cảnh báo:'), [Length(A)]));
  for i := 0 to High(A) do
    WriteLn('  [' + LevelName(A[i].Level) + '] ' + A[i].Title + IfThen(A[i].Detail <> '', ' – ' + A[i].Detail, ''));
end;

function CmdTestAlert: Integer;
var
  ch: Integer;
  err: string;
begin
  ch := AnsiIndexText(OptVal('--test-alert', 'telegram'), ['telegram', 'email', 'webhook']);
  if ch < 0 then
  begin
    WriteLn(_('Kênh: telegram | email | webhook'));
    Exit(2);
  end;
  if SendTestAlert(ch, Store.Settings, err) then
  begin
    WriteLn(_('Đã gửi thử.'));
    Result := 0;
  end
  else
  begin
    WriteLn(_('Gửi không được: ') + err);
    Result := 1;
  end;
end;

function CmdAlerts: Integer;
var
  sl: TStringList;
  i: Integer;
begin
  sl := RecentAlertLines(StrToIntDef(OptVal('--alerts'), 30));
  try
    for i := 0 to sl.Count - 1 do
      WriteLn(StringReplace(sl[i], #9, '  ', [rfReplaceAll]));
    if sl.Count = 0 then
      WriteLn(_('Chưa có cảnh báo nào.'));
  finally
    sl.Free;
  end;
  Result := 0;
end;

function CmdTopology: Integer;
var
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
begin
  devs := LoadLastScan(OptVal('--target'), t, w);
  if devs = nil then
  begin
    WriteLn(_('Chưa có lần quét nào được lưu.'));
    Exit(1);
  end;
  try
    ExportTopology(OptVal('--topology'), devs, t, w);
    WriteLn(Format(_('Đã lưu sơ đồ mạng: %s'), [OptVal('--topology')]));
  finally
    FreeDevices(devs);
  end;
  Result := 0;
end;

function CmdInvExport: Integer;
begin
  ExportInventoryCsv(OptVal('--export-inventory'));
  WriteLn(Format(_('Đã xuất %d thiết bị: %s'), [Store.KnownCount, OptVal('--export-inventory')]));
  Result := 0;
end;

function CmdInvImport: Integer;
var
  a, u: Integer;
  err: string;
begin
  if not ImportInventoryCsv(OptVal('--import-inventory'), a, u, err) then
  begin
    WriteLn(err);
    Exit(2);
  end;
  WriteLn(Format(_('Đã nhập: %d thêm mới, %d cập nhật.'), [a, u]));
  Result := 0;
end;

procedure PrintMonitors;
var
  i: Integer;
  t: TMonTarget;
begin
  Monitors.Lock;
  try
    for i := 0 to Monitors.Count - 1 do
    begin
      t := Monitors[i];
      WriteLn(Pad(t.Id, 14) + Pad(Copy(t.Name, 1, 21), 22) + Pad(Copy(t.TargetText, 1, 35), 36) +
        Pad(MonStateName(t.State), 16) + IfThen(t.LastMs >= 0, IntToStr(t.LastMs) + ' ms', '') +
        IfThen(t.LastErr <> '', '  ' + t.LastErr, ''));
    end;
    if Monitors.Count = 0 then
      WriteLn(_('Chưa có mục giám sát nào.'));
  finally
    Monitors.Unlock;
  end;
end;

{ --monitor list | add <mục tiêu> [--name x] [--every 60] | del <mã> | check }
function CmdMonitor: Integer;
var
  sub, tgt: string;
  t: TMonTarget;
  k: TMonKind;
  h, u: string;
  p: Word;
  i, ms: Integer;
  err: string;
begin
  Result := 0;
  sub := LowerCase(OptVal('--monitor', 'list'));
  if sub = 'add' then
  begin
    tgt := OptVal('add');
    if not ParseMonTarget(tgt, k, h, p, u) then
    begin
      WriteLn(_('Mục tiêu: tên máy / IP (ping), máy:cổng (TCP) hoặc http(s)://…'));
      Exit(2);
    end;
    if MonitorLimitReached then
    begin
      WriteLn(ProLockedMsg(pfMonitors));
      Exit(4);
    end;
    t := TMonTarget.Create;
    t.Name := OptVal('--name', tgt);
    t.Host := h;
    t.Kind := k;
    t.Port := p;
    t.Url := u;
    t.Interval := StrToIntDef(OptVal('--every'), 60);
    t.Enabled := True;
    Monitors.Add(t);
    Monitors.Save;
    AuditLog('monitor-add', tgt + ' (cli)');
    WriteLn(Format(_('Đã thêm mục giám sát %s.'), [t.Id]));
  end
  else if (sub = 'del') or (sub = 'delete') then
  begin
    if Monitors.Find(OptVal(sub)) = nil then
    begin
      WriteLn(_('Không có mục giám sát này.'));
      Exit(2);
    end;
    Monitors.Delete(OptVal(sub));
    Monitors.Save;
    WriteLn(_('Đã xóa.'));
  end
  else if sub = 'check' then
  begin
    // kiểm tra trực tiếp từng mục (không chờ đủ số lần lỗi liền như khi chạy nền)
    Monitors.Lock;
    try
      for i := 0 to Monitors.Count - 1 do
      begin
        t := Monitors[i];
        if CheckTarget(t, ms, err) then
          WriteLn(Pad(t.Id, 14) + Pad(Copy(t.Name, 1, 21), 22) + Pad(Copy(t.TargetText, 1, 35), 36) +
            Pad(MonStateName(msUp), 16) + IntToStr(ms) + ' ms')
        else
        begin
          Result := 1;
          WriteLn(Pad(t.Id, 14) + Pad(Copy(t.Name, 1, 21), 22) + Pad(Copy(t.TargetText, 1, 35), 36) +
            Pad(MonStateName(msDown), 16) + err);
        end;
      end;
      if Monitors.Count = 0 then
        WriteLn(_('Chưa có mục giám sát nào.'));
    finally
      Monitors.Unlock;
    end;
  end
  else
    PrintMonitors;
end;

{ đổi sự kiện giám sát thành cảnh báo }
function MonitorAlerts: TAlertArray;
var
  ev: TMonEventArray;
  i: Integer;
begin
  Result := nil;
  ev := Monitors.TakeEvents;
  for i := 0 to High(ev) do
    if ev[i].Up then
      AddAlert(Result, akMonitorUp, 0, ev[i].Id, ev[i].Target, Format(_('%s đã hoạt động lại'), [ev[i].Name]), ev[i].Detail)
    else
      AddAlert(Result, akMonitorDown, 2, ev[i].Id, ev[i].Target, Format(_('%s mất kết nối'), [ev[i].Name]), ev[i].Detail);
end;

var
  CliStop: Boolean = False;

{$IFDEF UNIX}
procedure OnSignal(Sig: cint); cdecl;
begin
  CliStop := True;
end;
{$ENDIF}

procedure HookStop;
begin
  {$IFDEF UNIX}
  FpSignal(SIGINT, @OnSignal);
  FpSignal(SIGTERM, @OnSignal);
  {$ENDIF}
end;

function StartServe(out Th: TServeThread): Boolean;
var
  port: Integer;
  bind: string;
begin
  port := StrToIntDef(OptVal('--port'), Store.Settings.ServePort);
  bind := OptVal('--bind', '127.0.0.1');
  Th := TServeThread.Create(port, bind);
  Sleep(400);
  if Th.Err <> '' then
  begin
    WriteLn(_('Không mở được cổng web: ') + Th.Err);
    Exit(False);
  end;
  AuditLog('serve', bind + ':' + IntToStr(port) + ' (cli)');
  if (bind = '127.0.0.1') or (bind = 'localhost') then
    WriteLn(Format(_('Bảng điều khiển (chỉ xem): http://127.0.0.1:%d/'), [port]))
  else
  begin
    WriteLn(Format(_('Bảng điều khiển (chỉ xem): http://%s:%d/?token=%s'), [bind, port, ServeToken]));
    WriteLn(_('Chỉ mở cổng này trong mạng nội bộ – không đưa ra Internet.'));
  end;
  Result := True;
end;

{ --license: tình trạng Pro (mã thoát 0 = dùng được tính năng PRO, 2 = đang khoá) }
function CmdLicense: Integer;
var
  lic: TLicense;
begin
  WriteLn(ProStatusText);
  if CurrentLicense(lic) then
  begin
    WriteLn('  ' + _('Tổ chức:') + ' ' + lic.Org + ' · ' + Format(_('%d máy'), [lic.Seats]) + ' · ' + PlanName(lic.Plan) +
      ' · ' + _('số mã') + ' ' + lic.Id);
    if lic.Expires > 0 then
      WriteLn('  ' + _('Hết hạn:') + ' ' + FormatDateTime('yyyy-mm-dd', lic.Expires));   {noi18n}
    if lic.Updates > 0 then
      WriteLn('  ' + _('Cập nhật tới:') + ' ' + FormatDateTime('yyyy-mm-dd', lic.Updates));   {noi18n}
    WriteLn('  ' + IfThen(lic.Mid <> '', _('Kích hoạt online, gắn máy này'), _('Mã offline (không gắn máy)')));
  end;
  WriteLn(_('Mã máy:') + ' ' + MachineId + '  (' + MachineName + ')');
  WriteLn(_('Tính năng PRO:'));
  WriteLn(ProFeatList);
  if ProAllowed(pfAlerts) then
    Result := 0
  else
    Result := 2;
end;

function CmdActivate: Integer;
var
  v, err: string;
  lic: TLicense;
  ok: Boolean;
begin
  v := Trim(OptVal('--activate'));
  if v = '' then
  begin
    WriteLn(_('Cách dùng: --activate <mã ngắn TNK-XXXX-XXXX-XXXX-XXXX | mã dài TNK1-… | file.lic>'));
    Exit(2);
  end;
  if IsShortKey(v) then
    ok := ActivateOnline(v, lic, err)
  else
    ok := InstallLicense(v, lic, err);
  if not ok then
  begin
    WriteLn(_('Lỗi:') + ' ' + err);
    Exit(1);
  end;
  AuditLog('license-activate', lic.Id);   {noi18n}
  WriteLn(Format(_('Đã kích hoạt Pro cho %s. Cảm ơn bạn đã ủng hộ tinsoftware!'), [lic.Org]));
  WriteLn(ProStatusText);
  Result := 0;
end;

function CmdDeactivate: Integer;
var
  m: string;
  ok: Boolean;
begin
  ok := RemoveLicense(m);
  if m <> '' then
    WriteLn(m);
  AuditLog('license-remove', '');   {noi18n}
  WriteLn(ProStatusText);
  if ok then
    Result := 0
  else
    Result := 1;
end;

{ --serve: chỉ bảng điều khiển · --agent: lịch quét + giám sát + cảnh báo (+ --serve nếu kèm) }
function CmdAgent(Serve, Agent: Boolean): Integer;
var
  th: TServeThread;
  next: TDateTime;
  every: Integer;
  target, err: string;
  j: TScanJob;
  r: TScanResult;
  al: TAlertArray;
  logs: TLogServer;
  inv: TInvServer;
  lev: TLogEventArray;
  lastLog: Int64;
  i: Integer;
  wolT: QWord;
  wj: TWolJobArray;
  wl: TStringList;
  ntpT: QWord;
  ntpCfg: TNtpCfg;
begin
  wolT := 0;
  ntpT := GetTickCount64 + 30000;
  HookStop;
  th := nil;
  logs := nil;
  inv := nil;
  lastLog := 0;
  if Serve and (OptVal('--bind', '127.0.0.1') <> '127.0.0.1') and (OptVal('--bind', '') <> 'localhost') and
    not ProAllowed(pfWebShare) then
  begin
    WriteLn(ProLockedMsg(pfWebShare));
    WriteLn(_('Bỏ --bind để xem trên chính máy này (http://127.0.0.1) – miễn phí.'));
    Exit(4);
  end;
  if Serve and not StartServe(th) then
  begin
    th.Free;
    Exit(1);
  end;
  target := OptVal('--scan-every-target', OptVal('--target', Store.Settings.SchedTarget));
  every := Max(5, StrToIntDef(OptVal('--every'), Store.Settings.SchedEvery));
  if Agent and (target <> '') and not ProAllowed(pfSchedule) then
  begin
    WriteLn(ProLockedMsg(pfSchedule));
    WriteLn(_('Chạy tiếp phần miễn phí (giám sát, nhận nhật ký, máy nhận kiểm kê) – không quét định kỳ.'));
    target := '';
  end;
  next := Now;
  { chạy trong Docker / dịch vụ không có giao diện: bật bộ nhận cho lần chạy này (không ghi vào Cài đặt) }
  if Agent and HasOpt('--with-collector') then
  begin
    InvEnsureToken;   // lưu mã đăng ký (lần đầu) trước khi đổi cờ bật – cờ chỉ có hiệu lực trong bộ nhớ
    Store.Settings.InvOn := True;
    if OptVal('--inv-port') <> '' then
      Store.Settings.InvPort := StrToIntDef(OptVal('--inv-port'), Store.Settings.InvPort);
  end;
  if Agent and HasOpt('--with-logs') then
    Store.Settings.LogOn := True;
  if Agent then
  begin
    Monitors.Start;
    WriteLn(Format(_('Đang chạy nền: giám sát %d mục'), [Monitors.Count]) +
      IfThen(target <> '', Format(_(', quét %s mỗi %d phút'), [target, every]), '') + '. ' + _('Ctrl+C để dừng.'));
    AuditLog('agent', target + ' every=' + IntToStr(every) + ' (cli)');
    { nhận syslog / SNMP trap khi đã bật trong Cài đặt }
    if Store.Settings.LogOn then
    begin
      logs := TLogServer.Create(Store.Settings);
      if logs.ListenText <> '' then
      begin
        WriteLn(_('Đang nhận nhật ký thiết bị: ') + logs.ListenText);
        AuditLog('log-server', logs.ListenText + ' (agent)');   {noi18n}
      end;
      if logs.ErrorText <> '' then
        WriteLn(logs.ErrorText);
    end;
    { nhận báo cáo kiểm kê từ agent máy trạm khi đã bật }
    if Store.Settings.InvOn then
    begin
      inv := TInvServer.Create(Store.Settings, False);
      if inv.ListenText <> '' then
      begin
        WriteLn(_('Máy nhận kiểm kê đang nghe: ') + inv.ListenText);
        AuditLog('inv-collector', inv.ListenText + ' (agent)');   {noi18n}
      end;
      if inv.ErrorText <> '' then
        WriteLn(inv.ErrorText);
    end;
  end
  else
    WriteLn(_('Ctrl+C để dừng.'));
  try
    while not CliStop do
    begin
      Sleep(500);
      Flush(Output);   // Docker / systemd: đầu ra không phải terminal – đẩy nhật ký ra ngay
      if not Agent then
        Continue;
      if logs <> nil then
      begin
        { in sự kiện từ mức Chú ý (cảnh báo do bộ nhận tự gửi, đã chống lặp) }
        lev := logs.Snapshot(lastLog, 0);
        for i := 0 to High(lev) do
        begin
          if lev[i].Level >= 1 then
            WriteLn(EventLine(lev[i]));
          lastLog := lev[i].Id;
        end;
      end;
      if inv <> nil then
        Write(inv.TakeLog);
      { lịch Wake-on-LAN (PRO) – mỗi ~20 giây }
      if (GetTickCount64 - wolT > 20000) and ProAllowed(pfPowerSched) then
      begin
        wolT := GetTickCount64;
        wj := LoadWolJobs;
        wl := TStringList.Create;
        try
          if RunDueWol(wj, Now, wl) > 0 then
            AuditLog('wol', 'schedule (agent)');  {noi18n}
          for i := 0 to wl.Count - 1 do
            WriteLn(FormatDateTime('hh:nn', Now) + '  ' + wl[i]);
        finally
          wl.Free;
        end;
      end;
      { tốc độ Internet theo lịch · tự kiểm tra lỗ hổng đã công bố hằng ngày (PRO – kiểm tra trong lõi) }
      PubAgentTick(Emitter);
      al := MonitorAlerts;
      if Length(al) > 0 then
      begin
        PrintAlerts(al);
        SendAlerts(al, _('Giám sát'), Store.Settings, err);
        Monitors.Save;
      end;
      { lệch giờ & NTP định kỳ (ntp.json › autoMin, PRO pfSchedule – cùng luật lịch quét) }
      if (GetTickCount64 >= ntpT) and NtpAutoAllowed then
      begin
        ntpCfg := TNtpCfg.Create;
        try
          ntpCfg.Load(NtpFile);
          if ntpCfg.AutoMin > 0 then
          begin
            ntpT := GetTickCount64 + QWord(ntpCfg.AutoMin) * 60000;
            ntpCfg.Last := NtpRunCheck(ntpCfg.Refs, ntpCfg.Targets, ntpCfg.Port, ntpCfg.Threshold, 'agent', err, err, @CliStop);  {noi18n}
            al := BuildNtpAlerts(ntpCfg, ntpCfg.Last);
            ntpCfg.Save(NtpFile);
            if Length(al) > 0 then
            begin
              PrintAlerts(al);
              SendAlerts(al, _('Lệch giờ & NTP'), Store.Settings, err);
            end;
          end
          else
            ntpT := GetTickCount64 + 5 * 60000;   // chưa bật: xem lại cấu hình sau 5 phút
        finally
          ntpCfg.Free;
        end;
      end;
      if (target <> '') and (Now >= next) then
      begin
        next := Now + every / (24 * 60);
        j := DefaultScanJob(target);
        j.Source := 'agent';
        r := RunScanJob(j, nil, @CliStop);
        try
          if r.Code = 0 then
          begin
            WriteLn(FormatDateTime('hh:nn', Now) + '  ' + Format(_('Lần quét %s: %d thiết bị đang bật.'),
              [target, Length(r.Devs)]));
            PrintAlerts(r.Alerts);
            if Length(r.Alerts) > 0 then
              SendAlerts(r.Alerts, target, Store.Settings, err);
          end
          else if r.Code <> 1 then
          begin
            WriteLn(r.Err);
            if r.Code = 3 then
              target := '';   // ngoài phạm vi – không thử lại
          end;
        finally
          FreeDevices(r.Devs);
        end;
      end;
    end;
  finally
    if Agent then
    begin
      Monitors.Stop;
      Monitors.Save;
    end;
    logs.Free;
    inv.Free;
    if th <> nil then
    begin
      // máy chủ HTTP chặn trong Accept – kết thúc cùng tiến trình
      th.FreeOnTerminate := True;
    end;
  end;
  WriteLn(_('Đã dừng.'));
  Result := 0;
end;

function CmdScan: Integer;
var
  j: TScanJob;
  r: TScanResult;
  f, err: string;
  i: Integer;
begin
  // báo cáo sạch chưa có Pro: báo rồi bỏ qua (báo cáo vẫn xuất, có tên tNetKit) – quy tắc chung tKit
  if HasOpt('--clean') and (OptVal('--html') <> '') and not ProAllowed(pfCleanReport) then
    WriteLn(ProLockedMsg(pfCleanReport));
  j := DefaultScanJob(OptVal('--scan'));
  j.Threads := StrToIntDef(OptVal('--threads'), Store.Settings.Threads);
  j.TimeoutMs := StrToIntDef(OptVal('--timeout'), Store.Settings.TimeoutMs);
  j.PortSpec := OptVal('--port-list', 'quick');
  j.Banners := HasOpt('--banners');
  j.AllowPublic := HasOpt('--allow-public');
  j.Save := not HasOpt('--no-save');
  j.Source := 'cli';
  if HasOpt('--no-dns') then
    Store.Settings.Resolve := False;
  if HasOpt('--no-netbios') then
    Store.Settings.NetBios := False;
  if HasOpt('--no-trace') then
    Store.Settings.TraceRoutes := False;
  r := RunScanJob(j, Emitter, nil);
  try
    if r.Code <> 0 then
    begin
      WriteLn(r.Err);
      if r.Code = 3 then
        WriteLn(_('Nếu đã được phép, thêm --allow-public.'));
      Exit(r.Code);
    end;
    WriteLn;
    PrintDevices(r.Devs);
    WriteLn;
    WriteLn(Format(_('%d thiết bị đang bật.'), [Length(r.Devs)]));
    if r.HasPrev then
      for i := 0 to High(r.Diff) do
        WriteLn('  ' + Pad(DiffKindName(r.Diff[i].Kind), 18) + Pad(r.Diff[i].Ip, 16) + r.Diff[i].Name + '  ' +
          r.Diff[i].Detail);
    if r.NewCount > 0 then
      WriteLn(Format(_('%d thiết bị lần đầu thấy (đã thêm vào kho thiết bị).'), [r.NewCount]));
    PrintAlerts(r.Alerts);
    if HasOpt('--alert') and (Length(r.Alerts) > 0) then
    begin
      if SendAlerts(r.Alerts, j.Target, Store.Settings, err) and (err = '') then
        WriteLn(_('Đã gửi cảnh báo.'))
      else
        WriteLn(_('Gửi không được: ') + err);
    end;
    f := OptVal('--csv');
    if f <> '' then
      ExportCsv(f, r.Devs);
    f := OptVal('--json');
    if f <> '' then
      ExportJson(f, j.Target, r.When, r.Devs);
    f := OptVal('--html');
    if f <> '' then
      ExportReportHtml(f, j.Target, r.When, r.Devs, r.Diff, ProClean(HasOpt('--clean')), Store.Settings.ReportOrg,
        Store.Settings.ReportAuthor);
    f := OptVal('--topology');
    if f <> '' then
      ExportTopology(f, r.Devs, j.Target, r.When);
  finally
    FreeDevices(r.Devs);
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

function CmdMacInfo: Integer;
var
  macs: TStringList;
  devs: TDeviceArray;
  t, seen, src: string;
  w: TDateTime;
  i: Integer;
begin
  Result := 0;
  src := OptVal('--mac-info');
  macs := ExtractMacs(src);
  devs := LoadLastScan('', t, w);
  try
    if macs.Count = 0 then
    begin
      WriteLn(_('Không thấy địa chỉ MAC nào (VD AA:BB:CC:DD:EE:FF, aa-bb-cc-dd-ee-ff, aabb.ccdd.eeff hoặc tiền tố AA:BB:CC).'));
      Exit(2);
    end;
    for i := 0 to macs.Count - 1 do
    begin
      if i > 0 then
        WriteLn;
      WriteLn(MacInfoText(macs[i]));
      seen := MacSeenText(macs[i], devs);
      if seen <> '' then
        WriteLn(seen);
    end;
  finally
    macs.Free;
    FreeDevices(devs);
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

{ --mcp-clients · --mcp-install <tên|all> · --mcp-uninstall <tên|all> (skill tkit-link mục 7a – giống tFolderAudit) }
function CmdMcpClients: Integer;
var
  v, msg, f: string;
  i: Integer;
  st: TMcpClientState;
  remove, ok, any: Boolean;
begin
  Result := 0;
  if HasOpt('--mcp-clients') then
  begin
    for i := 0 to High(MCP_CLIENTS) do
    begin
      st := McpClientState(i);
      WriteLn(Format('%-16s %-20s %s', [MCP_CLIENTS[i].Key, MCP_CLIENTS[i].Name,
        IfThen(st.Broken, _('cấu hình lỗi / đặt sai chỗ – chạy --mcp-install để sửa'), IfThen(st.Configured, _('đã thêm'),
        IfThen(st.Installed, _('có trên máy – chưa thêm'), _('không thấy trên máy'))))]));
      if st.Installed or st.Configured then
        for f in st.Files do
          WriteLn('                 ' + f);
    end;
    Exit(0);
  end;
  remove := HasOpt('--mcp-uninstall');
  v := OptVal(IfThen(remove, '--mcp-uninstall', '--mcp-install'));
  any := False;
  for i := 0 to High(MCP_CLIENTS) do
  begin
    if SameText(v, 'all') then   {noi18n}
    begin
      st := McpClientState(i);
      if not (st.Installed or (remove and st.Configured)) then
        Continue;
    end
    else if not SameText(v, MCP_CLIENTS[i].Key) then
      Continue;
    any := True;
    if remove then
      ok := McpClientUninstall(i, msg)
    else
      ok := McpClientInstall(i, McpCliExe, [], msg);
    WriteLn(MCP_CLIENTS[i].Name + ': ' + IfThen(ok, IfThen(remove, _('đã gỡ'), _('đã thêm')), _('lỗi')));
    if msg <> '' then
      WriteLn('  ' + StringReplace(msg, LineEnding, LineEnding + '  ', [rfReplaceAll]));
    if not ok then
      Result := 1;
  end;
  if not any then
  begin
    WriteLn(_('Lỗi: cần tên trợ lý AI hoặc all – xem --mcp-clients'));
    Exit(2);
  end;
  if not remove then
    WriteLn(_('Thoát hẳn trợ lý AI (Claude Desktop: chuột phải biểu tượng ở khay hệ thống › Quit) rồi mở lại để nhận máy chủ MCP.'));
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

{ extension trình duyệt tKit tinsoftware: --browser-status · --browser-install [chrome,edge,…] · --browser-uninstall [ds] }
function CmdBrowser: Integer;
var
  b: TKitBrowser;
  st: TKitBrowserState;
  lst, m: string;
  ok: Boolean;
begin
  Result := 0;
  if HasOpt('--browser-install') then
    lst := LowerCase(OptVal('--browser-install'))
  else if HasOpt('--browser-uninstall') then
    lst := LowerCase(OptVal('--browser-uninstall'))
  else
    lst := '';
  if (lst <> '') and (lst[1] = '-') then
    lst := '';
  for b := Low(TKitBrowser) to High(TKitBrowser) do
  begin
    st := KitBrowserState('tnk', b);   {noi18n}
    if HasOpt('--browser-status') then
    begin
      WriteLn(Format('%-15s %s', [KIT_BROWSER_NAMES[b], IfThen(not st.Present, _('không có'), IfThen(st.Registered, _('đã kết nối'), _('chưa kết nối')))]));   {noi18n}
      if st.Registered then
        WriteLn('                ' + st.Detail);   {noi18n}
      Continue;
    end;
    // không ghi danh sách → mọi trình duyệt có trên máy; có danh sách → đúng các trình duyệt đó (kể cả chưa thấy thư mục)
    if lst = '' then
    begin
      if not st.Present then
        Continue;
    end
    else if Pos(LowerCase(StringReplace(StringReplace(KIT_BROWSER_NAMES[b], 'Google ', '', []), 'Microsoft ', '', [])), lst) = 0 then
      Continue;
    if HasOpt('--browser-install') then
      ok := KitBrowserInstall('tnk', McpCliExe, b, m)   {noi18n}
    else
      ok := KitBrowserUninstall('tnk', b, m);   {noi18n}
    WriteLn(m);
    if not ok then
      Result := 1;
  end;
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
  KitLinkInit;
  Monitors.Load;
  if HasOpt('--version') then
    WriteLn(AppName + ' ' + AppVersion)
  else if HasOpt('--capabilities') then
    WriteLn(KitCapabilitiesJson('tnk', AppVersion, TNK_CAPS))   {noi18n}
  else if HasOpt('--find-app') then
  begin
    WriteLn(KitFindAppText(OptVal('--find-app'), Result));
  end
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
  else if HasOpt('--map-templates') then
    // bộ mẫu sơ đồ mạng (JSON) cho bản web: scripts/gen-web-templates.sh
    WriteLn(TemplatesJson)
  else if HasOpt('--vendor') then
    WriteLn(IfThen(VendorOf(OptVal('--vendor')) <> '', VendorOf(OptVal('--vendor')), _('Không rõ')))
  else if HasOpt('--mac-info') then
    Result := CmdMacInfo
  else if HasOpt('--history') then
    Result := CmdHistory
  else if HasOpt('--diff') then
    Result := CmdDiff
  else if HasOpt('--inventory') then
    Result := CmdInventory
  else if HasOpt('--mcp-clients') or HasOpt('--mcp-install') or HasOpt('--mcp-uninstall') then
    Result := CmdMcpClients
  else if HasOpt('--browser-status') or HasOpt('--browser-install') or HasOpt('--browser-uninstall') then
    Result := CmdBrowser
  else if HasOpt('--mcp-config') then
    WriteLn(McpConfigSnippet)
  else if HasOpt('--mcp') then
    Result := RunMcpServer
  else if HasOpt('--test-alert') then
    Result := CmdTestAlert
  else if HasOpt('--monitor') then
    Result := CmdMonitor
  else if HasOpt('--agent') or HasOpt('--serve') then
    Result := CmdAgent(HasOpt('--serve'), HasOpt('--agent'))
  else if HasOpt('--serve-token') then
    WriteLn(ServeToken)
  else if HasOpt('--alerts') then
    Result := CmdAlerts
  else if HasOpt('--license') or HasOpt('--machine-id') then
    Result := CmdLicense
  else if HasOpt('--activate') then
    Result := CmdActivate
  else if HasOpt('--deactivate') then
    Result := CmdDeactivate
  else if HasOpt('--topology') then
    Result := CmdTopology
  else if HasOpt('--export-inventory') then
    Result := CmdInvExport
  else if HasOpt('--import-inventory') then
    Result := CmdInvImport
  else if ExtraCliMode then
    Result := RunExtraCli
  else if HostCliMode then
    Result := RunHostCli
  else if PowerCliMode then
    Result := RunPowerCli
  else if LogCliMode then
    Result := RunLogCli
  else if InvCliMode then
    Result := RunInvCli
  else if InfraCliMode then
    Result := RunInfraCli
  else if FieldCliMode then
    Result := RunFieldCli
  else if OpsCliMode then
    Result := RunOpsCli
  else if DiagCliMode then
    Result := RunDiagCli
  else if PubCliMode then
    Result := RunPubCli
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
