{ tNetKit – dòng lệnh & MCP cho nhóm vận hành: Wi-Fi đã lưu (--wifi-profiles, --wifi-card). Các lệnh khác của nhóm
  (hạn dùng, máy in & UPS, DHCP & AP lạ, lưu lượng, băng thông LAN, sao lưu cấu hình) đăng ký thêm ở đây.
  Mật khẩu Wi-Fi KHÔNG bao giờ in ra màn hình / JSON / MCP – chỉ ghi vào tệp thẻ Wi-Fi khi người dùng yêu cầu. Không LCL. }
unit tnk_opscli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function OpsCliMode: Boolean;
function RunOpsCli: Integer;
procedure OpsHelp;

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_host, tnk_wifi, tnk_rogue, tnk_model, tnk_mcp, tnk_pro, tnk_watch, tnk_wifiprof, tnk_expiry, tnk_net, tnk_devhealth, tnk_sock, tnk_flow, tnk_bw, tnk_cfgbak;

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

function Demo: Boolean;
begin
  Result := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
end;

const
  OPS_CMDS: array[0..14] of string = ('--wifi-profiles', '--wifi-card', '--expiry', '--device-health', '--rogue', '--flow-collector', '--send-flow', '--bw-server', '--bw-client',
    '--cfg-server', '--cfg-list', '--cfg-diff', '--cfg-import', '--send-cfg', '--cfg-howto');  {noi18n}

function OpsCliMode: Boolean;
var
  c: string;
begin
  for c in OPS_CMDS do
    if HasOpt(c) then
      Exit(True);
  Result := False;
end;

procedure OpsHelp;
begin
  WriteLn;
  WriteLn(_('Vận hành:'));
  WriteLn('  --wifi-profiles [--json]                          ' + _('hồ sơ Wi-Fi đã lưu trên máy này: bảo mật, lịch sử kết nối, đánh giá (không in mật khẩu)'));  {noi18n}
  WriteLn('  --wifi-card <tên mạng> --out <file.html> [--kind card|tent|a4] [--title x] [--clean]   ' + _('in thẻ Wi-Fi khách có mã QR (mật khẩu chỉ ghi vào tệp)'));  {noi18n}
  WriteLn('  --expiry [--check] [--json] [--warn 30] [--ics <file.ics>] [--alert]   ' + _('hạn dùng: chứng chỉ TLS, tên miền, bảo hành / giấy phép; --check: kiểm tra lại qua mạng, mã thoát 6 khi có mục sắp / đã hết hạn'));  {noi18n}
  WriteLn('      [--add <tên miền|địa chỉ>] [--add-tls <máy[:cổng]>] [--add-domain <tên miền>] [--add-manual <tên> --date <dd/mm/yyyy>] [--name x] [--category x] [--del <id>]');  {noi18n}
  WriteLn('  --device-health [<ip[:cổng]>] [--community x] [--kind printer|ups] [--add] [--del] [--json] [--alert]   ' + _('máy in (mực, kẹt giấy, số trang) & UPS (pin, phút còn lại, tải) qua SNMP chỉ đọc; không IP = đọc mọi thiết bị đã thêm'));  {noi18n}
  WriteLn('  --rogue [--approve] [--approve-ap <bssid>] [--ssid <tên mạng>] [--no-wifi] [--json] [--alert]   ' + _('máy chủ DHCP lạ & điểm phát Wi-Fi lạ / mạng giả (thụ động); mã thoát 6 khi có phát hiện nghiêm trọng'));  {noi18n}
  WriteLn('  --flow-collector [--seconds 60] [--netflow-port 2055] [--sflow-port 6343] [--json]   ' + _('nhận NetFlow v5 / v9, IPFIX, sFlow từ router / switch trong N giây rồi in máy / ứng dụng dùng nhiều nhất'));  {noi18n}
  WriteLn('  --send-flow <ip[:cổng]>                           ' + _('gửi một gói NetFlow v5 thử tới máy nhận'));  {noi18n}
  WriteLn('  --bw-server [--port 8771] [--seconds N]           ' + _('bật máy chủ đo băng thông LAN (TCP 8771) – máy khác chạy --bw-client tới máy này'));  {noi18n}
  WriteLn('  --bw-client <ip[:cổng]> [--seconds 10] [--mode up|down|both] [--json]   ' + _('đo băng thông LAN tới máy đang bật máy chủ đo (Mb/s)'));  {noi18n}
  WriteLn('  --cfg-server [--tftp-port 69] [--http-port 8772] [--seconds N]   ' + _('bật máy nhận sao lưu cấu hình: thiết bị tự gửi qua TFTP / HTTP PUT, lưu từng phiên bản khi nội dung đổi'));  {noi18n}
  WriteLn('  --cfg-list [--json] [--changes]                   ' + _('thiết bị đã có bản sao lưu cấu hình, số phiên bản, lần đổi gần nhất'));  {noi18n}
  WriteLn('  --cfg-diff <ip|tên> [--from n] [--to m]           ' + _('so sánh 2 phiên bản (mặc định bản trước → bản mới nhất), luôn che mật khẩu / community / khoá'));  {noi18n}
  WriteLn('  --cfg-import <ip|tên> <tệp> [--name x]           ' + _('nhập tay một bản sao lưu (tải từ giao diện web của thiết bị)'));  {noi18n}
  WriteLn('  --send-cfg <ip[:cổng]> <tệp> [--name x]           ' + _('gửi một tệp cấu hình tới máy nhận bằng TFTP (thử)'));  {noi18n}
  WriteLn('  --cfg-howto [ip máy nhận]                         ' + _('lệnh mẫu để router / switch tự gửi cấu hình về'));  {noi18n}
end;

{ ---------------------------------------------------------------- Wi-Fi đã lưu }

function LoadProfs(out P: TWifiProfiles; out Err: string): Boolean;
var
  s: TWifiSessions;
  e2: string;
begin
  if Demo then
  begin
    P := DemoWifiProfiles;
    MergeSessions(P, DemoWifiSessions);
    Err := '';
    Exit(True);
  end;
  Result := ListWifiProfiles(P, Err, True);
  if Result and ListWifiSessions(s, e2) then
    MergeSessions(P, s);
end;

function CmdWifiProfiles: Integer;
var
  p: TWifiProfiles;
  err: string;
begin
  if not LoadProfs(p, err) then
  begin
    WriteLn(StdErr, err);
    Exit(1);
  end;
  AuditLog('wifi-profiles', Format('cli %d', [Length(p)]));  {noi18n}
  if HasOpt('--json') then  {noi18n}
    WriteLn(WifiProfilesJson(p))
  else
    Write(WifiProfilesText(p));
  Result := 0;
end;

function CmdWifiCard: Integer;
var
  p: TWifiProfiles;
  err, nm, key, f, k: string;
  i, idx: Integer;
  kind: TWifiCardKind;
  needAdm, clean: Boolean;
begin
  nm := OptVal('--wifi-card');  {noi18n}
  f := OptVal('--out');  {noi18n}
  if (nm = '') or (f = '') then
  begin
    WriteLn(StdErr, _('Cần tên mạng và --out <file.html>.'));
    Exit(1);
  end;
  if not LoadProfs(p, err) then
  begin
    WriteLn(StdErr, err);
    Exit(1);
  end;
  idx := -1;
  for i := 0 to High(p) do
    if (p[i].Ssid = nm) or SameText(p[i].Name, nm) then
    begin
      idx := i;
      Break;
    end;
  if idx < 0 then
  begin
    WriteLn(StdErr, Format(_('Máy này không có hồ sơ Wi-Fi "%s".'), [nm]));
    Exit(2);
  end;
  if QrAuthType(p[idx].Auth) = '' then
  begin
    WriteLn(StdErr, _('Mạng 802.1X (đăng nhập bằng tài khoản) không có mật khẩu chung – không tạo thẻ.'));
    Exit(2);
  end;
  key := '';
  if QrAuthType(p[idx].Auth) <> 'nopass' then  {noi18n}
  begin
    if Demo then
      key := DemoKey(p[idx].Name)
    else if not ProfileKey(p[idx].Name, key, needAdm, err) then
    begin
      WriteLn(StdErr, err);
      if needAdm then
        WriteLn(StdErr, _('Chạy lại trong cửa sổ dòng lệnh có quyền quản trị.'));
      Exit(5);
    end;
  end;
  k := LowerCase(OptVal('--kind', 'card'));  {noi18n}
  if k = 'a4' then  {noi18n}
    kind := wcA4
  else if k = 'tent' then  {noi18n}
    kind := wcTent
  else
    kind := wcCard;
  clean := False;
  if HasOpt('--clean') then  {noi18n}
  begin
    if not ProAllowed(pfCleanReport) then
    begin
      WriteLn(ProLockedMsg(pfCleanReport));
      Exit(4);
    end;
    clean := True;
  end;
  WriteText(f, WifiCardHtml(p[idx].Ssid, p[idx].Auth, key, p[idx].Hidden, True, kind,
    OptVal('--title', _('Wi-Fi miễn phí')), '', clean));  {noi18n}
  key := '';
  AuditLog('wifi-card', p[idx].Ssid);  {noi18n}
  WriteLn(_('Đã ghi thẻ Wi-Fi: ') + f);
  Result := 0;
end;

{ ---------------------------------------------------------------- hạn dùng }

function CmdExpiry: Integer;
var
  b: TExpBook;
  it: TExpItem;
  i, k, kk, soon: Integer;
  tlsT, domT, note, tg: string;
  al: TAlertArray;
  err: string;
  add: Boolean;
begin
  Result := 0;
  b := TExpBook.Create;
  try
    b.Load(ExpiryFile);
    if (b.Count = 0) and Demo then
      DemoExpiry(b);
    if OptVal('--warn') <> '' then  {noi18n}
      b.WarnDays := EnsureRange(StrToIntDef(OptVal('--warn'), b.WarnDays), 1, 365);  {noi18n}
    it := Default(TExpItem);
    add := False;
    if OptVal('--add') <> '' then  {noi18n}
    begin
      // một ô: tên miền / địa chỉ → chứng chỉ TLS + đăng ký tên miền (nếu là tên miền có RDAP)
      SplitWatchTarget(OptVal('--add'), tlsT, domT, note);  {noi18n}
      if note <> '' then
        WriteLn(StdErr, note);
      for kk := 0 to 1 do
      begin
        if kk = 0 then
          tg := tlsT
        else
          tg := domT;
        if (tg = '') or ExpHasTarget(b, TExpKind(kk), tg) then
          Continue;
        if (b.Count >= FREE_EXPIRY) and not ProAllowed(pfExpiry) then
        begin
          WriteLn(ProLockedMsg(pfExpiry));
          if not Demo then
            b.Save(ExpiryFile);
          Exit(4);
        end;
        it := Default(TExpItem);
        it.Kind := TExpKind(kk);
        it.Target := tg;
        it.Name := OptVal('--name');  {noi18n}
        k := b.Add(it);
        CheckExpItem(b.Items[k]);
        AuditLog('expiry', 'add ' + KindName(it.Kind) + ' ' + it.Target);  {noi18n}
        WriteLn(Format(_('Đã thêm: %s (id %s)'), [KindName(it.Kind) + ' ' + it.Target, b.Items[k].Id]));
        if b.Items[k].Err <> '' then
          WriteLn(StdErr, _('lỗi: ') + b.Items[k].Err);
      end;
      it := Default(TExpItem);
    end
    else if OptVal('--add-tls') <> '' then  {noi18n}
    begin
      it.Kind := ekTls;
      it.Target := OptVal('--add-tls');  {noi18n}
      add := True;
    end
    else if OptVal('--add-domain') <> '' then  {noi18n}
    begin
      it.Kind := ekDomain;
      it.Target := OptVal('--add-domain');  {noi18n}
      add := True;
    end
    else if OptVal('--add-manual') <> '' then  {noi18n}
    begin
      it.Kind := ekManual;
      it.Name := OptVal('--add-manual');  {noi18n}
      it.Expires := ParseDay(OptVal('--date'));  {noi18n}
      if it.Expires = 0 then
      begin
        WriteLn(StdErr, _('Nhập ngày hết hạn dạng ngày/tháng/năm, VD 31/12/2027.'));
        Exit(1);
      end;
      add := True;
    end;
    if add then
    begin
      if (b.Count >= FREE_EXPIRY) and not ProAllowed(pfExpiry) then
      begin
        WriteLn(ProLockedMsg(pfExpiry));
        Exit(4);
      end;
      if OptVal('--name') <> '' then  {noi18n}
        it.Name := OptVal('--name');  {noi18n}
      it.Category := OptVal('--category');  {noi18n}
      k := b.Add(it);
      if it.Kind <> ekManual then
        CheckExpItem(b.Items[k]);
      AuditLog('expiry', 'add ' + KindName(it.Kind) + ' ' + it.Target);  {noi18n}
      WriteLn(Format(_('Đã thêm: %s (id %s)'), [IfThen(it.Name <> '', it.Name, it.Target), b.Items[k].Id]));
      if b.Items[k].Err <> '' then
        WriteLn(StdErr, _('lỗi: ') + b.Items[k].Err);
    end;
    if OptVal('--del') <> '' then  {noi18n}
    begin
      k := b.IndexOf(OptVal('--del'));  {noi18n}
      if k < 0 then
      begin
        WriteLn(StdErr, _('Không có mục này.'));
        Exit(2);
      end;
      AuditLog('expiry', 'delete ' + b.Items[k].Target);  {noi18n}
      b.Delete(k);
    end;
    if HasOpt('--check') and not Demo then  {noi18n}
    begin
      AuditLog('expiry', 'check');  {noi18n}
      for i := 0 to b.Count - 1 do
        if b.Items[i].Kind <> ekManual then
          CheckExpItem(b.Items[i]);
    end;
    if HasOpt('--alert') then  {noi18n}
    begin
      al := BuildExpiryAlerts(b);
      if Length(al) > 0 then
        if not SendAlerts(al, _('Hạn dùng'), Store.Settings, err) then
          WriteLn(StdErr, err);
    end;
    if not Demo then
      b.Save(ExpiryFile);
    if OptVal('--ics') <> '' then  {noi18n}
    begin
      WriteText(OptVal('--ics'), ExpiryIcs(b));  {noi18n}
      WriteLn(_('Đã xuất lịch: ') + OptVal('--ics'));  {noi18n}
    end;
    if HasOpt('--json') then  {noi18n}
      WriteLn(ExpiryJson(b))
    else
      Write(ExpiryText(b));
    soon := 0;
    for i := 0 to b.Count - 1 do
      if ExpState(b.Items[i], b.WarnDays) >= 1 then
        Inc(soon);
    if HasOpt('--check') and (soon > 0) then  {noi18n}
      Result := 6;
  finally
    b.Free;
  end;
end;

{ ---------------------------------------------------------------- máy in & UPS }

function CmdDeviceHealth: Integer;
var
  d: THealthDevs;
  ipS, comm, k, err: string;
  ip: TIPv4;
  i, idx, worst: Integer;
  want: THealthKind;
  h: TDevHealth;
  al: TAlertArray;
  port: Word;
begin
  Result := 0;
  d := LoadHealthDevs;
  if (Length(d) = 0) and Demo then
    d := DemoHealthDevs;
  ipS := OptVal('--device-health');  {noi18n}
  if AnsiStartsStr('--', ipS) then
    ipS := '';
  k := LowerCase(OptVal('--kind'));  {noi18n}
  want := hkUnknown;
  if k = 'printer' then  {noi18n}
    want := hkPrinter
  else if k = 'ups' then  {noi18n}
    want := hkUps;
  port := StrToIntDef(OptVal('--port', '161'), 161);  {noi18n}
  if Pos(':', ipS) > 0 then
  begin
    port := StrToIntDef(Copy(ipS, Pos(':', ipS) + 1, 5), port);
    ipS := Copy(ipS, 1, Pos(':', ipS) - 1);
  end;
  idx := -1;
  if ipS <> '' then
  begin
    if not StrToIp(ipS, ip) then
    begin
      WriteLn(StdErr, Format(_('Không hiểu địa chỉ IP: %s'), [ipS]));
      Exit(1);
    end;
    if not CheckScope(ipS, Store.Settings, err) then
    begin
      WriteLn(StdErr, err);
      Exit(3);
    end;
    for i := 0 to High(d) do
      if d[i].Ip = ipS then
        idx := i;
    if HasOpt('--del') then  {noi18n}
    begin
      if idx >= 0 then
      begin
        for i := idx to High(d) - 1 do
          d[i] := d[i + 1];
        SetLength(d, Length(d) - 1);
        if not Demo then
          SaveHealthDevs(d);
        AuditLog('device-health', 'delete ' + ipS);  {noi18n}
      end;
      WriteLn(_('Đã xoá.'));
      Exit;
    end;
    comm := OptVal('--community');  {noi18n}
    if (comm = '') and (idx >= 0) then
      comm := d[idx].Community;
    if comm = '' then
      comm := Store.Settings.SnmpCommunity;
    if comm = '' then
    begin
      WriteLn(StdErr, _('Cần community SNMP chỉ đọc (--community hoặc Cài đặt › Quét). tNetKit không đoán community.'));
      Exit(1);
    end;
    AuditLog('device-health', ipS);  {noi18n}
    if not ReadDevHealth(ip, comm, want, 3000, h, port) then
    begin
      Write(HealthText(h));
      Exit(2);
    end;
    if HasOpt('--add') and (idx < 0) then  {noi18n}
    begin
      SetLength(d, Length(d) + 1);
      idx := High(d);
      d[idx].Ip := ipS;
      if OptVal('--community') <> '' then  {noi18n}
        d[idx].Community := OptVal('--community');  {noi18n}
      d[idx].Name := OptVal('--name');  {noi18n}
      d[idx].Port := port;
    end;
    if idx >= 0 then
    begin
      d[idx].Kind := h.Kind;
      d[idx].Last := h;
    end;
    if HasOpt('--json') then  {noi18n}
    begin
      SetLength(d, Length(d) + 1);
      d[High(d)].Ip := ipS;
      d[High(d)].Last := h;
      WriteLn(HealthJson(Copy(d, High(d), 1)));
      SetLength(d, Length(d) - 1);
    end
    else
      Write(HealthText(h));
    worst := HealthLevel(h);
  end
  else
  begin
    worst := 0;
    for i := 0 to High(d) do
    begin
      if not Demo and StrToIp(d[i].Ip, ip) then
      begin
        comm := IfThen(d[i].Community <> '', d[i].Community, Store.Settings.SnmpCommunity);
        ReadDevHealth(ip, comm, d[i].Kind, 3000, d[i].Last, IfThen(d[i].Port > 0, d[i].Port, port));
      end;
      worst := Max(worst, HealthLevel(d[i].Last));
    end;
    AuditLog('device-health', Format('all %d', [Length(d)]));  {noi18n}
    if HasOpt('--json') then  {noi18n}
      WriteLn(HealthJson(d))
    else
      for i := 0 to High(d) do
      begin
        if d[i].Name <> '' then
          WriteLn('# ' + d[i].Name);
        Write(HealthText(d[i].Last));
        WriteLn;
      end;
  end;
  if HasOpt('--alert') then  {noi18n}
  begin
    al := BuildHealthAlerts(d);
    if Length(al) > 0 then
      if not SendAlerts(al, _('Máy in & UPS'), Store.Settings, err) then
        WriteLn(StdErr, err);
  end;
  if not Demo then
    SaveHealthDevs(d);
  if worst >= 2 then
    Result := 6;
end;

{ ---------------------------------------------------------------- DHCP & AP lạ }

function CmdRogue: Integer;
var
  cfg: TRogueCfg;
  h: THostInfo;
  obs: TDhcpObsArray;
  aps: TWifiAps;
  f: TRogueFindings;
  al: TAlertArray;
  err: string;
begin
  Result := 0;
  cfg := TRogueCfg.Create;
  try
    cfg.Load(RogueFile);
    aps := nil;
    if Demo then
      DemoRogue(cfg, obs, aps)
    else
    begin
      h := CollectHost;
      try
        obs := DhcpObsOf(h);
      finally
        h.Free;
      end;
      if not HasOpt('--no-wifi') then  {noi18n}
        if not ScanWifi(aps, err) then
        begin
          aps := nil;
          WriteLn(StdErr, _('Wi-Fi: ') + err);
        end;
    end;
    if OptVal('--ssid') <> '' then  {noi18n}
      if cfg.Ssids.IndexOf(OptVal('--ssid')) < 0 then  {noi18n}
        cfg.Ssids.Add(OptVal('--ssid'));  {noi18n}
    if OptVal('--approve-ap') <> '' then  {noi18n}
      cfg.ApproveAp(OptVal('--approve-ap'));  {noi18n}
    if HasOpt('--approve') then  {noi18n}
      cfg.ApproveAll(obs, aps);
    cfg.NoteDhcp(obs);
    cfg.LastCheck := Now;
    f := CheckRogue(cfg, obs, aps);
    AuditLog('rogue', Format('dhcp %d ap %d findings %d', [Length(obs), Length(aps), Length(f)]));  {noi18n}
    if HasOpt('--json') then  {noi18n}
      WriteLn(RogueJson(cfg, obs, f))
    else
      Write(RogueText(cfg, obs, aps, f));
    al := BuildRogueAlerts(cfg, f);
    if HasOpt('--alert') and (Length(al) > 0) then  {noi18n}
      if not SendAlerts(al, _('DHCP & AP lạ'), Store.Settings, err) then
        WriteLn(StdErr, err);
    if not Demo then
      cfg.Save(RogueFile);
    if RogueLevel(f) >= 2 then
      Result := 6;
  finally
    cfg.Free;
  end;
end;

{ ---------------------------------------------------------------- lưu lượng (flow) }

function CmdFlow: Integer;
var
  cfg: TFlowCfg;
  c: TFlowCollector;
  snap: TFlowSnapshot;
  secs: Integer;
  t0: QWord;
  pro: Boolean;
begin
  Result := 0;
  if Demo then
  begin
    snap := DemoFlow;
    if HasOpt('--json') then  {noi18n}
      WriteLn(FlowJson(snap))
    else
      Write(FlowText(snap));
    Exit;
  end;
  cfg := LoadFlowCfg;
  cfg.NfPort := StrToIntDef(OptVal('--netflow-port'), cfg.NfPort);  {noi18n}
  cfg.SfPort := StrToIntDef(OptVal('--sflow-port'), cfg.SfPort);  {noi18n}
  secs := EnsureRange(StrToIntDef(OptVal('--seconds'), 60), 1, 86400);  {noi18n}
  pro := ProAllowed(pfFlow);
  c := TFlowCollector.Create(cfg, pro, pro);
  try
    snap := c.Snapshot;
    if snap.Listening = '' then
    begin
      WriteLn(StdErr, snap.Errors);
      Exit(2);
    end;
    WriteLn(StdErr, _('Đang nghe: ') + snap.Listening + Format(_(' – %d giây'), [secs]));
    if not pro then
      WriteLn(StdErr, ProLockedMsg(pfFlow));
    AuditLog('flow-collector', snap.Listening);  {noi18n}
    c.Start;
    t0 := GetTickCount64;
    while GetTickCount64 - t0 < QWord(secs) * 1000 do
      Sleep(200);
    snap := c.Snapshot;
    c.Terminate;
    c.WaitFor;
  finally
    c.Free;
  end;
  if HasOpt('--json') then  {noi18n}
    WriteLn(FlowJson(snap))
  else
    Write(FlowText(snap));
end;

function CmdSendFlow: Integer;
var
  host: string;
  port: Word;
  ip: TIPv4;
  r: TFlowRecs;
  sk: TSock;
begin
  host := OptVal('--send-flow');  {noi18n}
  port := FLOW_NF_PORT;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), FLOW_NF_PORT);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) then
  begin
    WriteLn(StdErr, _('Địa chỉ không hợp lệ.'));
    Exit(1);
  end;
  SetLength(r, 3);
  StrToIp('192.168.1.60', r[0].Src);  {noi18n}
  StrToIp('203.0.113.10', r[0].Dst);  {noi18n}
  r[0].SPort := 51000; r[0].DPort := 443; r[0].Proto := 6; r[0].Bytes := 5000000; r[0].Pkts := 4000;
  StrToIp('192.168.1.10', r[1].Src);  {noi18n}
  StrToIp('198.51.100.7', r[1].Dst);  {noi18n}
  r[1].SPort := 53211; r[1].DPort := 53; r[1].Proto := 17; r[1].Bytes := 12000; r[1].Pkts := 100;
  StrToIp('192.168.1.32', r[2].Src);  {noi18n}
  StrToIp('192.168.1.10', r[2].Dst);  {noi18n}
  r[2].SPort := 49800; r[2].DPort := 445; r[2].Proto := 6; r[2].Bytes := 2000000; r[2].Pkts := 1500;
  sk := UdpOpen;
  try
    if not UdpSendTo(sk, ip, port, BuildNf5(r)) then
      Exit(1);
  finally
    SockClose(sk);
  end;
  AuditLog('send-flow', IpToStr(ip) + ':' + IntToStr(port));  {noi18n}
  WriteLn(_('Đã gửi gói NetFlow v5 thử (3 bản ghi).'));
  Result := 0;
end;

{ ---------------------------------------------------------------- băng thông LAN }

function CmdBwServer: Integer;
var
  srv: TBwServer;
  secs: Integer;
  t0: QWord;
begin
  Result := 0;
  srv := TBwServer.Create(StrToIntDef(OptVal('--port'), BW_PORT));  {noi18n}
  try
    if srv.Err <> '' then
    begin
      WriteLn(StdErr, srv.Err);
      Exit(2);
    end;
    secs := StrToIntDef(OptVal('--seconds'), 0);  {noi18n}
    WriteLn(Format(_('Máy chủ đo băng thông đang nghe TCP %d – Ctrl+C để dừng.'), [srv.Port]));
    Flush(Output);   // cổng đã mở – script / người chờ dòng này biết là đo được ngay
    AuditLog('bw-server', 'on ' + IntToStr(srv.Port));  {noi18n}
    srv.Start;
    t0 := GetTickCount64;
    while (secs <= 0) or (GetTickCount64 - t0 < QWord(secs) * 1000) do
      Sleep(200);
    srv.Terminate;
    srv.WaitFor;
    WriteLn(Format(_('%d phiên đo.'), [srv.Sessions]) + IfThen(srv.Last <> '', ' ' + srv.Last, ''));
  finally
    srv.Free;
  end;
end;

function CmdBwClient: Integer;
var
  host, err: string;
  port: Integer;
  ip: TIPv4;
  m: string;
  r: array of TBwResult;
begin
  host := OptVal('--bw-client');  {noi18n}
  port := BW_PORT;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), BW_PORT);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) and not ResolveHost(host, ip) then
  begin
    WriteLn(StdErr, _('Địa chỉ không hợp lệ.'));
    Exit(1);
  end;
  if not CheckScope(IpToStr(ip), Store.Settings, err) then
  begin
    WriteLn(StdErr, err);
    Exit(3);
  end;
  m := LowerCase(OptVal('--mode', 'both'));  {noi18n}
  r := nil;
  if Demo then
    r := DemoBw
  else
  begin
    if (m = 'up') or (m = 'both') then  {noi18n}
    begin
      SetLength(r, Length(r) + 1);
      r[High(r)] := BwMeasure(ip, port, bmUp, StrToIntDef(OptVal('--seconds'), 10));  {noi18n}
    end;
    if (m = 'down') or (m = 'both') then  {noi18n}
    begin
      SetLength(r, Length(r) + 1);
      r[High(r)] := BwMeasure(ip, port, bmDown, StrToIntDef(OptVal('--seconds'), 10));  {noi18n}
    end;
  end;
  Result := 0;
  if HasOpt('--json') then  {noi18n}
    WriteLn(BwJson(r))
  else
    for port := 0 to High(r) do
      Write(BwText(r[port]));
  for port := 0 to High(r) do
    if not r[port].Ok then
      Result := 2;
end;

{ ---------------------------------------------------------------- sao lưu cấu hình }

function CfgDevsOrDemo: TCfgDevs;
begin
  Result := LoadCfgDevs;
  if (Length(Result) = 0) and Demo then
    Result := DemoCfgDevs;
end;

{ đối số thứ N sau cờ (VD --cfg-import <ip> <tệp>) }
function ArgAfter(const Flag: string; N: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to ParamCount - N do
    if ParamStr(i) = Flag then
      Exit(ParamStr(i + N));
end;

function CmdCfgServer: Integer;
var
  srv: TCfgServer;
  c: TCfgCfg;
  secs, ver, i: Integer;
  t0: QWord;
  ev: TCfgEvents;
begin
  Result := 0;
  c := LoadCfgCfg;
  if OptVal('--tftp-port') <> '' then  {noi18n}
    c.TftpPort := StrToIntDef(OptVal('--tftp-port'), CFG_TFTP_PORT);  {noi18n}
  if OptVal('--http-port') <> '' then  {noi18n}
    c.HttpPort := StrToIntDef(OptVal('--http-port'), CFG_HTTP_PORT);  {noi18n}
  srv := TCfgServer.Create(c);
  try
    if srv.Err <> '' then
    begin
      WriteLn(StdErr, srv.Err);
      if ((c.TftpPort > 0) and (c.HttpPort > 0)) = False then
        Exit(2);
    end;
    secs := StrToIntDef(OptVal('--seconds'), 0);  {noi18n}
    WriteLn(Format(_('Máy nhận sao lưu cấu hình: TFTP UDP %d · HTTP TCP %d – Ctrl+C để dừng.'), [c.TftpPort, c.HttpPort]));
    AuditLog('cfg-backup', Format('cli on tftp %d http %d', [c.TftpPort, c.HttpPort]));  {noi18n}
    srv.Start;
    t0 := GetTickCount64;
    ver := 0;
    while (secs <= 0) or (GetTickCount64 - t0 < QWord(secs) * 1000) do
    begin
      Sleep(200);
      if srv.Version <> ver then
      begin
        ev := srv.Events;
        for i := Min(High(ev), srv.Version - ver - 1) downto 0 do
          WriteLn(Format('%s  %-15s %-5s %-20s %7d B  %s', [FormatDateTime('hh:nn:ss', ev[i].When), ev[i].Ip,  {noi18n}
            UpperCase(ev[i].Via), ev[i].Name, ev[i].Bytes, ev[i].Note]));
        ver := srv.Version;
      end;
    end;
    srv.Terminate;
    srv.WaitFor;
  finally
    srv.Free;
  end;
end;

function CmdCfgList: Integer;
var
  d: TCfgDevs;
begin
  d := CfgDevsOrDemo;
  if HasOpt('--json') then  {noi18n}
    WriteLn(CfgJson(d, HasOpt('--changes')))  {noi18n}
  else
    Write(CfgListText(d));
  Result := 0;
end;

function CmdCfgDiff: Integer;
var
  d: TCfgDevs;
  k, a, b, ad, rm: Integer;
begin
  d := CfgDevsOrDemo;
  k := FindCfgDev(d, OptVal('--cfg-diff'));  {noi18n}
  if k < 0 then
  begin
    WriteLn(StdErr, _('Không thấy thiết bị này trong bản sao lưu cấu hình.'));
    Exit(1);
  end;
  // phiên bản: 1 = mới nhất
  b := StrToIntDef(OptVal('--to'), 1) - 1;  {noi18n}
  a := StrToIntDef(OptVal('--from'), b + 2) - 1;  {noi18n}
  if (a < 0) or (b < 0) or (a > High(d[k].Vers)) or (b > High(d[k].Vers)) then
  begin
    WriteLn(StdErr, Format(_('Thiết bị có %d phiên bản – chọn --from / --to trong khoảng 1..%d (1 = mới nhất).'),
      [Length(d[k].Vers), Length(d[k].Vers)]));
    Exit(1);
  end;
  LoadVer(d[k].Vers[a]);
  LoadVer(d[k].Vers[b]);
  WriteLn(Format('%s (%s): %s → %s', [d[k].Name, d[k].Ip, FormatDateTime('yyyy-mm-dd hh:nn', d[k].Vers[a].When),  {noi18n}
    FormatDateTime('yyyy-mm-dd hh:nn', d[k].Vers[b].When)]));  {noi18n}
  Write(CfgDiff(d[k].Vers[a].Data, d[k].Vers[b].Data, True, ad, rm));
  WriteLn(Format('+%d / −%d', [ad, rm]));  {noi18n}
  Result := 0;
end;

function CmdCfgImport: Integer;
var
  dev, fn, msg: string;
  ad, rm: Integer;
  r: TCfgStore;
begin
  dev := ArgAfter('--cfg-import', 1);  {noi18n}
  fn := ArgAfter('--cfg-import', 2);  {noi18n}
  if (dev = '') or not FileExists(fn) then
  begin
    WriteLn(StdErr, _('Cần: --cfg-import <ip|tên> <tệp>'));
    Exit(1);
  end;
  r := StoreConfig(dev, OptVal('--name'), 'file', ReadText(fn), ad, rm, msg);  {noi18n}
  AuditLog('cfg-backup', 'import ' + dev + ' ' + ExtractFileName(fn) + ': ' + CfgStoreName(r));  {noi18n}
  WriteLn(msg);
  if r = csRefused then
    Result := 4
  else
    Result := 0;
end;

function CmdSendCfg: Integer;
var
  host, fn, err: string;
  port: Integer;
  ip: TIPv4;
begin
  host := ArgAfter('--send-cfg', 1);  {noi18n}
  fn := ArgAfter('--send-cfg', 2);  {noi18n}
  port := CFG_TFTP_PORT;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), CFG_TFTP_PORT);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) or not FileExists(fn) then
  begin
    WriteLn(StdErr, _('Cần: --send-cfg <ip[:cổng]> <tệp>'));
    Exit(1);
  end;
  if not TftpPut(ip, port, OptVal('--name', ExtractFileName(fn)), ReadText(fn), err) then  {noi18n}
  begin
    WriteLn(StdErr, _('Gửi TFTP lỗi: ') + err);
    Exit(2);
  end;
  AuditLog('send-cfg', IpToStr(ip) + ':' + IntToStr(port));  {noi18n}
  WriteLn(_('Đã gửi cấu hình qua TFTP.'));
  Result := 0;
end;

function CmdCfgHowTo: Integer;
begin
  Write(CfgHowTo(OptVal('--cfg-howto'), LoadCfgCfg));  {noi18n}
  WriteLn;
  Result := 0;
end;

function RunOpsCli: Integer;
begin
  Result := 0;
  if HasOpt('--wifi-profiles') then  {noi18n}
    Result := CmdWifiProfiles
  else if HasOpt('--wifi-card') then  {noi18n}
    Result := CmdWifiCard
  else if HasOpt('--expiry') then  {noi18n}
    Result := CmdExpiry
  else if HasOpt('--device-health') then  {noi18n}
    Result := CmdDeviceHealth
  else if HasOpt('--rogue') then  {noi18n}
    Result := CmdRogue
  else if HasOpt('--flow-collector') then  {noi18n}
    Result := CmdFlow
  else if HasOpt('--send-flow') then  {noi18n}
    Result := CmdSendFlow
  else if HasOpt('--bw-server') then  {noi18n}
    Result := CmdBwServer
  else if HasOpt('--bw-client') then  {noi18n}
    Result := CmdBwClient
  else if HasOpt('--cfg-server') then  {noi18n}
    Result := CmdCfgServer
  else if HasOpt('--cfg-list') then  {noi18n}
    Result := CmdCfgList
  else if HasOpt('--cfg-diff') then  {noi18n}
    Result := CmdCfgDiff
  else if HasOpt('--cfg-import') then  {noi18n}
    Result := CmdCfgImport
  else if HasOpt('--send-cfg') then  {noi18n}
    Result := CmdSendCfg
  else if HasOpt('--cfg-howto') then  {noi18n}
    Result := CmdCfgHowTo;
end;

{ ---------------------------------------------------------------- MCP }

function TWifiProfTool(Args: TJSONObject; out IsError: Boolean): string;
var
  p: TWifiProfiles;
  err: string;
begin
  IsError := False;
  if not LoadProfs(p, err) then
  begin
    IsError := True;
    Exit(err);
  end;
  AuditLog('wifi-profiles', 'mcp');  {noi18n}
  Result := WifiProfilesText(p);
end;

function TExpiryTool(Args: TJSONObject; out IsError: Boolean): string;
var
  b: TExpBook;
begin
  IsError := False;
  b := TExpBook.Create;
  try
    b.Load(ExpiryFile);
    if (b.Count = 0) and Demo then
      DemoExpiry(b);
    Result := ExpiryText(b);
  finally
    b.Free;
  end;
end;

function THealthTool(Args: TJSONObject; out IsError: Boolean): string;
var
  d: THealthDevs;
  i: Integer;
begin
  IsError := False;
  d := LoadHealthDevs;
  if (Length(d) = 0) and Demo then
    d := DemoHealthDevs;
  Result := '';
  for i := 0 to High(d) do
    Result := Result + IfThen(d[i].Name <> '', '# ' + d[i].Name + LineEnding, '') + HealthText(d[i].Last) + LineEnding;
  if Result = '' then
    Result := _('Chưa thêm máy in / UPS nào (Giám sát › Máy in & UPS).');
end;

function TRogueTool(Args: TJSONObject; out IsError: Boolean): string;
var
  cfg: TRogueCfg;
  h: THostInfo;
  obs: TDhcpObsArray;
  aps: TWifiAps;
  err: string;
begin
  IsError := False;
  cfg := TRogueCfg.Create;
  try
    cfg.Load(RogueFile);
    aps := nil;
    if Demo then
      DemoRogue(cfg, obs, aps)
    else
    begin
      h := CollectHost;
      try
        obs := DhcpObsOf(h);
      finally
        h.Free;
      end;
      if not ScanWifi(aps, err) then
        aps := nil;
    end;
    AuditLog('rogue', 'mcp');  {noi18n}
    Result := RogueText(cfg, obs, aps, CheckRogue(cfg, obs, aps));
  finally
    cfg.Free;
  end;
end;

function TCfgTool(Args: TJSONObject; out IsError: Boolean): string;
var
  d: TCfgDevs;
  k, ad, rm: Integer;
  dev: string;
begin
  IsError := False;
  d := CfgDevsOrDemo;
  dev := '';
  if Args <> nil then
    dev := Args.Get('device', '');  {noi18n}
  if dev = '' then
    Exit(CfgListText(d));
  k := FindCfgDev(d, dev);
  if k < 0 then
  begin
    IsError := True;
    Exit(_('Không thấy thiết bị này trong bản sao lưu cấu hình.'));
  end;
  if Length(d[k].Vers) < 2 then
    Exit(_('Thiết bị mới có một phiên bản – chưa có gì để so sánh.'));
  LoadVer(d[k].Vers[0]);
  LoadVer(d[k].Vers[1]);
  AuditLog('cfg-backup', 'mcp diff ' + dev);  {noi18n}
  Result := CfgDiff(d[k].Vers[1].Data, d[k].Vers[0].Data, True, ad, rm) + Format('+%d / −%d', [ad, rm]);  {noi18n}
end;

initialization
  McpRegister('wifi_profiles', 'Saved Wi-Fi networks',
    'Hồ sơ Wi-Fi đã lưu trên máy này (chỉ đọc, KHÔNG có mật khẩu): tên mạng, kiểu bảo mật (WPA2/WPA3-Personal, 802.1X, mở, WEP), tự kết nối, mạng ẩn, MAC ngẫu nhiên, ngày lưu, lần cuối kết nối, số lần / tổng thời gian kết nối, đánh giá an toàn.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TWifiProfTool);  {noi18n}
  McpRegister('expiry_list', 'Expiry dates',
    'Danh sách hạn dùng đang theo dõi (chỉ đọc): chứng chỉ TLS, tên miền, bảo hành / giấy phép / thuê bao nhập tay – ngày hết hạn, số ngày còn lại, trạng thái (còn hạn / sắp / gấp / đã hết hạn), nơi cấp / nhà đăng ký, lỗi kiểm tra gần nhất.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TExpiryTool);  {noi18n}
  McpRegister('device_health', 'Printers & UPS',
    'Tình trạng máy in & UPS đã thêm vào tNetKit (lần đọc SNMP gần nhất, chỉ đọc): máy in – mức mực / trống / hộp mực thải (%), số trang, lỗi (hết giấy, kẹt giấy, mở nắp…); UPS – nguồn đang cấp (điện lưới / pin / bypass), % pin, phút còn lại, tải %, điện áp vào, nhiệt độ, cần thay pin.',  {noi18n}
    '{"type":"object","properties":{}}', True, @THealthTool);  {noi18n}
  McpRegister('rogue_check', 'Rogue DHCP & Wi-Fi',
    'Kiểm tra thụ động máy chủ DHCP lạ (so máy chủ DHCP đã cấp IP cho máy này với danh sách đã duyệt) và điểm phát Wi-Fi lạ / mạng giả (evil twin: điểm phát chưa duyệt phát tên mạng của bạn, mạng mở hoặc bảo mật yếu hơn). Chỉ đọc, không duyệt / thay đổi gì.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TRogueTool);  {noi18n}
  McpRegister('config_backups', 'Device config backups',
    'Bản sao lưu cấu hình router / switch / tường lửa mà thiết bị tự gửi về tNetKit (TFTP / HTTP): danh sách thiết bị, số phiên bản, lần đổi gần nhất; có device (IP hoặc tên) thì trả phần thay đổi giữa 2 phiên bản mới nhất. Mật khẩu, community, khoá luôn được che. Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{"device":{"type":"string","description":"IP hoặc tên thiết bị"}}}', True, @TCfgTool);  {noi18n}

end.
