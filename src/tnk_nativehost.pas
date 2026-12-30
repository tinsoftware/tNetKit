{ tNetKit – chương trình nhận của extension trình duyệt "tKit tinsoftware" (Native Messaging, tkit_browser).
  Trình duyệt chạy tNetKit-cli với tham số chrome-extension://… → NativeHostRun. Lệnh tnk.* gọi lõi sẵn có, cùng luật với dòng lệnh:
  quét cổng theo CheckScope + audit.log; không trả mật khẩu / khoá; không tự nâng quyền. Hợp đồng: PROTOCOL.md (repo tKit-extension).
  Đợt 2: tnk.local (mạng của máy này) · tnk.scan (quét LAN chỉ dải nội bộ ≤ /22, cho popup và bản web tnetkit.tinsoftware.net).
  tnk.swhealth: sức khoẻ cổng switch lần đọc gần nhất (swhealth.json) cho IP đang chọn / trang quản trị switch – không gửi SNMP. }
unit tnk_nativehost;

{$mode objfpc}{$H+}

interface

{ chạy vòng phục vụ tới khi trình duyệt đóng cổng nối }
procedure NativeHostRun;

implementation

uses
  Classes, SysUtils, StrUtils, Math, fpjson, tnk_brand, tnk_i18n, tnk_types, tnk_net, tnk_sock, tnk_ports, tnk_scan,
  tnk_model, tnk_oui, tnk_dns, tnk_webtools, tnk_swports, tnk_swhealth, tnk_watch, tnk_license, tkit_link, tkit_browser, tnk_kitlink, tnk_mailcheck, tnk_speed, tnk_cve;

type
  { gom dòng chữ của các lệnh Run…(Emit) có sẵn }
  TLineSink = class
    Lines: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Emit(const S: string);
  end;

constructor TLineSink.Create;
begin
  Lines := TStringList.Create;
end;

destructor TLineSink.Destroy;
begin
  Lines.Free;
  inherited Destroy;
end;

procedure TLineSink.Emit(const S: string);
begin
  Lines.Add(S);
end;

{ chữ giao diện theo ngôn ngữ extension gửi (vi / en), không thì theo cài đặt app }
procedure UseLang;
begin
  if (KitNativeLang = 'vi') or (KitNativeLang = 'en') then
    I18nInit(KitNativeLang)
  else
    I18nInit(Store.Settings.Lang);
end;

{ "https://router.local:8443/a" → "router.local"; "192.168.1.1/24" → "192.168.1.1"; "https://site.com/@ten" → "site.com";
  bỏ khoảng trắng }
function HostOf(const V: string): string;
var
  p: Integer;
begin
  Result := Trim(V);
  p := Pos('://', Result);
  if p > 0 then
    Delete(Result, 1, p + 2);
  // bỏ đường dẫn TRƯỚC rồi mới bỏ "user@" – URL kiểu https://medium.com/@ten không thành "ten"
  p := Pos('/', Result);
  if p > 0 then
    Result := Copy(Result, 1, p - 1);
  p := RPos('@', Result);
  if p > 0 then
    Delete(Result, 1, p);
  if (Pos('[', Result) = 0) and (Length(Result) - Length(StringReplace(Result, ':', '', [rfReplaceAll])) = 1) then
    Result := Copy(Result, 1, Pos(':', Result) - 1);   // tên:cổng (IPv4 / tên máy)
end;

function NeedHost(P: TJSONObject; out H: string; out ErrCode, ErrMsg: string): Boolean;
var
  i: Integer;
begin
  H := HostOf(Copy(P.Get('value', ''), 1, 2048));
  Result := H <> '';
  if not Result then
  begin
    ErrCode := 'bad_params';
    ErrMsg := _('Chưa có địa chỉ / tên máy.');
    Exit;
  end;
  // chữ chọn trên trang web: tên máy hợp lệ ≤ 253 ký tự, không khoảng trắng / ký tự điều khiển / dấu đặc biệt
  Result := Length(H) <= 253;
  for i := 1 to Length(H) do
    if (H[i] <= ' ') or (H[i] in ['"', '''', '<', '>', '\', '`', '|', ';', '&', '$', '(', ')', '{', '}', '*', '?', ',']) then
      Result := False;
  if not Result then
  begin
    ErrCode := 'bad_params';
    ErrMsg := _('Địa chỉ / tên máy không hợp lệ.');
    H := '';
  end;
end;

function DoPing(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  h: string;
  ip: TIPv4;
  i, n, ok, r, ms, ttl, sum, mn, mx: Integer;
  res: TJSONObject;
  st: TPortStates;
  viaTcp: Boolean;
begin
  Result := nil;
  viaTcp := False;
  if not NeedHost(P, h, ErrCode, ErrMsg) then
    Exit;
  if not ResolveHost(h, ip) then
  begin
    ErrCode := 'not_found';
    ErrMsg := Format(_('Không phân giải được tên %s'), [h]);
    Exit;
  end;
  n := EnsureRange(P.Get('count', 4), 1, 10);
  ok := 0;
  sum := 0;
  mn := MaxInt;
  mx := 0;
  ttl := 0;
  for i := 1 to n do
  begin
    KitNativeProgress(i - 1, n, Format('%s %d/%d', [IpToStr(ip), i, n]));
    r := IcmpPing(ip, 1000, ms, ttl);
    if r < 0 then
    begin
      // hệ thống không cho gửi ICMP (Linux thiếu ping_group_range…) – đo bằng bắt tay TCP như bản dòng lệnh
      viaTcp := True;
      if TcpSweep(ip, DISCOVERY_PORTS, 1000, st, ms) then
        r := 1
      else
        r := 0;
    end;
    if r = 1 then
    begin
      Inc(ok);
      Inc(sum, ms);
      mn := Min(mn, ms);
      mx := Max(mx, ms);
    end;
    if i < n then
      Sleep(300);
  end;
  if ok > 0 then
    res := KitResult('Ping ' + h, Format(_('%d/%d trả lời · trung bình %d ms'), [ok, n, sum div ok]), IfThen(ok = n, 'ok', 'warn'))
  else
    res := KitResult('Ping ' + h, Format(_('Không trả lời (%d lần)'), [n]), 'err');
  KitResultRow(res, _('Địa chỉ'), IpToStr(ip));
  if viaTcp then
    KitResultRow(res, _('Cách đo'), _('bắt tay TCP (máy này không cho gửi ICMP)'));
  if ok > 0 then
  begin
    KitResultRow(res, _('Độ trễ'), Format('%d / %d / %d ms (min / avg / max)', [mn, sum div ok, mx]));
    if not viaTcp then
      KitResultRow(res, 'TTL', IntToStr(ttl));
  end
  else
    KitResultText(res, _('Thiết bị có thể đang tắt, chặn ping (tường lửa) hoặc ở mạng khác. Thử Quét cổng – nhiều máy chặn ping nhưng vẫn mở cổng dịch vụ.'));
  KitResultRow(res, _('Mất gói'), Format('%d%%', [(n - ok) * 100 div n]));
  KitResultButton(res, _('Quét cổng'), 'tnk.ports', TJSONObject.Create(['value', h]));
  KitResultButton(res, _('Mở trong tNetKit'), 'tkit.open', TJSONObject.Create(['page', 'tools']));
  Result := res;
end;

function DoPorts(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  h, blocked, ol: string;
  ip: TIPv4;
  ports: TPortArray;
  w: array of Word;
  st: TPortStates;
  i, fms, nopen: Integer;
  res: TJSONObject;
begin
  Result := nil;
  if not NeedHost(P, h, ErrCode, ErrMsg) then
    Exit;
  if not ResolveHost(h, ip) then
  begin
    ErrCode := 'not_found';
    ErrMsg := Format(_('Không phân giải được tên %s'), [h]);
    Exit;
  end;
  // cùng luật dòng lệnh: chỉ dải được phép (mặc định nội bộ) – ghi nhật ký kiểm toán
  if not CheckScope(IpToStr(ip), Store.Settings, blocked) then
  begin
    ErrCode := 'scope';
    ErrMsg := Format(_('%s nằm ngoài phạm vi được phép quét (Cài đặt › Phạm vi). Chỉ quét mạng bạn quản lý hoặc được cho phép.'), [blocked]);
    Exit;
  end;
  if not ParsePorts('quick', ports, ol) then
  begin
    ErrCode := 'internal';
    ErrMsg := ol;
    Exit;
  end;
  SetLength(w, Length(ports));
  for i := 0 to High(ports) do
    w[i] := ports[i];
  AuditLog('extension-ports', IpToStr(ip) + ' quick');   {noi18n}
  KitNativeProgress(0, 1, Format(_('Đang quét %d cổng của %s…'), [Length(w), IpToStr(ip)]));
  TcpSweep(ip, w, Max(600, Store.Settings.TimeoutMs), st, fms);
  res := KitResult(Format(_('Cổng mở – %s'), [h]), '', 'ok');
  nopen := 0;
  for i := 0 to High(w) do
    if (i <= High(st)) and (st[i] = psOpen) then
    begin
      Inc(nopen);
      KitResultRow(res, IntToStr(w[i]) + ' · ' + ServiceName(w[i]), ServiceDesc(w[i]) +
        IfThen(PortRisk(w[i]) = 2, ' – ' + _('giao thức cũ, không mã hóa'), ''));
    end;
  res.Strings['summary'] := Format(_('%d / %d cổng nhanh đang mở'), [nopen, Length(w)]);
  if nopen = 0 then
    KitResultText(res, _('Không thấy cổng nào trong bộ cổng nhanh đang mở (hoặc tường lửa chặn).'));
  KitResultButton(res, _('Mở trong tNetKit'), 'tkit.open', TJSONObject.Create(['page', 'tools']));
  Result := res;
end;

function DoVendor(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  macs: TStringList;
  res: TJSONObject;
  i: Integer;
  v: string;
begin
  Result := nil;
  macs := ExtractMacs(P.Get('value', ''));
  try
    if macs.Count = 0 then
    begin
      ErrCode := 'bad_params';
      ErrMsg := _('Không thấy địa chỉ MAC trong chữ đã chọn.');
      Exit;
    end;
    res := KitResult(_('Tra MAC'), '', 'ok');
    for i := 0 to Min(macs.Count, 20) - 1 do
    begin
      v := VendorOf(macs[i]);
      KitResultRow(res, macs[i], IfThen(v <> '', v, _('Không rõ')));
    end;
    v := VendorOf(macs[0]);
    res.Strings['summary'] := IfThen(v <> '', v, _('Không rõ nhà sản xuất'));
    KitResultText(res, MacInfoText(macs[0]));
    Result := res;
  finally
    macs.Free;
  end;
end;

function RunText(const Title, Q: string; Kind: Integer): TJSONData;
var
  sk: TLineSink;
  res: TJSONObject;
begin
  sk := TLineSink.Create;
  try
    if Kind = 0 then
      RunWhois(Q, @sk.Emit)
    else
      RunDnsLookup(Q, '', '', @sk.Emit);
    res := KitResult(Title, Q, 'ok');
    KitResultText(res, sk.Lines.Text);
    Result := res;
  finally
    sk.Free;
  end;
end;

function DoWhois(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  h: string;
begin
  Result := nil;
  if not NeedHost(P, h, ErrCode, ErrMsg) then
    Exit;
  KitNativeProgress(0, 1, 'RDAP…');
  Result := RunText('WHOIS – ' + h, h, 0);
end;

function DoDns(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  h: string;
begin
  Result := nil;
  if not NeedHost(P, h, ErrCode, ErrMsg) then
    Exit;
  Result := RunText('DNS – ' + h, h, 1);
end;

{ kiểm tra email tên miền: chữ chọn / trang là tên miền, URL hoặc địa chỉ email (lấy phần sau @) – chỉ tra DNS công khai }
function DoEmail(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  d: string;
  c: TMailCheck;
  res: TJSONObject;
  a: TMailArea;
  i, lv: Integer;
  lvl: string;
begin
  Result := nil;
  d := MailDomainOf(Copy(P.Get('value', ''), 1, 2048));
  if d = '' then
  begin
    ErrCode := 'bad_params';
    ErrMsg := _('Chưa có tên miền / địa chỉ email hợp lệ.');
    Exit;
  end;
  KitNativeProgress(0, 1, 'DNS…');
  c := MailCheck(d, P.Get('dkim', ''), '');
  if not c.Ok then
  begin
    ErrCode := 'not_found';
    ErrMsg := c.Err;
    Exit;
  end;
  lv := MailWorst(c);
  case lv of
    0: lvl := 'ok';
    1: lvl := 'info';
    2: lvl := 'warn';
  else
    lvl := 'err';
  end;
  res := KitResult(_('Email tên miền') + ' – ' + d, Format(_('%d/100 – hạng %s'), [c.Score, c.Grade]), lvl);
  for a := Low(TMailArea) to High(TMailArea) do
  begin
    lv := -1;
    for i := 0 to High(c.Findings) do
      if c.Findings[i].Area = a then
        lv := Max(lv, c.Findings[i].Level);
    if lv >= 0 then
      KitResultRow(res, MailAreaName(a), MailLevelName(lv) + IfThen(c.AreaScore[a] >= 0, Format(' · %d', [c.AreaScore[a]]), ''));
  end;
  KitResultText(res, MailText(c));
  KitResultButton(res, _('Mở Công cụ'), 'tkit.open', TJSONObject.Create(['page', 'tools']));
  Result := res;
end;

{ thiết bị trong Kho thiết bị theo IP / MAC / URL trang quản trị }
function DoDevice(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  v, h, mac: string;
  macs: TStringList;
  k, found: TKnown;
  i: Integer;
  res: TJSONObject;
begin
  Result := nil;
  v := P.Get('value', '');
  macs := ExtractMacs(v);
  try
    if macs.Count > 0 then
      mac := UpperCase(macs[0])
    else
      mac := '';
  finally
    macs.Free;
  end;
  h := HostOf(v);
  found := nil;
  Store.Lock;
  try
    for i := 0 to Store.KnownCount - 1 do
    begin
      k := Store.KnownAt(i);
      if ((mac <> '') and SameText(k.Mac, mac)) or ((mac = '') and (h <> '') and SameText(k.LastIp, h)) then
      begin
        found := k;
        Break;
      end;
    end;
    if found = nil then
    begin
      ErrCode := 'not_found';
      ErrMsg := Format(_('%s chưa có trong Kho thiết bị – quét mạng bằng tNetKit trước.'), [IfThen(mac <> '', mac, h)]);
      Exit;
    end;
    res := KitResult(IfThen(found.Name <> '', found.Name, IfThen(found.LastName <> '', found.LastName, found.LastIp)),
      KindName(TDevKind(EnsureRange(found.Kind, Ord(Low(TDevKind)), Ord(High(TDevKind))))), 'info');
    KitResultRow(res, _('Địa chỉ IP'), found.LastIp);
    if found.Mac <> '' then
      KitResultRow(res, 'MAC', found.Mac);
    if found.LastVendor <> '' then
      KitResultRow(res, _('Nhà sản xuất'), found.LastVendor);
    if found.LastName <> '' then
      KitResultRow(res, _('Tên máy'), found.LastName);
    if found.Group <> '' then
      KitResultRow(res, _('Nhóm'), found.Group);
    if found.Note <> '' then
      KitResultRow(res, _('Ghi chú'), found.Note);
    if (found.Mac <> '') and (SwPortOf(found.Mac) <> '') then
      KitResultRow(res, _('Cổng switch'), SwPortOf(found.Mac));
    if found.LastSeen > 0 then
      KitResultRow(res, _('Lần cuối thấy'), FormatDateTime('dd/mm/yyyy hh:nn', found.LastSeen));
    KitResultButton(res, 'Ping', 'tnk.ping', TJSONObject.Create(['value', found.LastIp]));
    KitResultButton(res, _('Mở Kho thiết bị'), 'tkit.open', TJSONObject.Create(['page', 'inventory']));
    Result := res;
  finally
    Store.Unlock;
  end;
end;

{ ---------------------------------------------------------------- đợt 2: mạng của máy này & quét LAN (cầu nối bản web) }

const
  WEB_SCAN_MAX = 1024;   // tnk.scan tối đa /22
  KIND_IDS: array[TDevKind] of string = ('unknown', 'router', 'pc', 'server', 'printer', 'camera', 'nas', 'phone', 'iot',
    'network', 'vm');   {noi18n}

{ tnk.local – các dải nội bộ (LocalSubnets), IP máy, gateway, tên card }
function DoLocal: TJSONData;
var
  ifs: TNetIfaceArray;
  nets: TStringArray;
  na, ia: TJSONArray;
  res: TJSONObject;
  i: Integer;
  v: string;
begin
  nets := LocalSubnets(0);
  ifs := ListIfaces;
  na := TJSONArray.Create;
  for v in nets do
    na.Add(v);
  res := KitResult(_('Mạng của máy này'), IfThen(Length(nets) > 0, String.Join(', ', nets), _('Không thấy mạng nào')),
    IfThen(Length(nets) > 0, 'info', 'warn'));
  ia := TJSONArray.Create;
  for i := 0 to High(ifs) do
  begin
    if (ifs[i].Ip shr 24) = 127 then
      Continue;
    ia.Add(TJSONObject.Create(['name', ifs[i].Name, 'desc', ifs[i].Desc, 'ip', IpToStr(ifs[i].Ip),
      'prefix', MaskToPrefix(ifs[i].Mask), 'mask', IpToStr(ifs[i].Mask),
      'gateway', IfThen(ifs[i].Gateway <> 0, IpToStr(ifs[i].Gateway), ''), 'mac', ifs[i].Mac,
      'net', IfaceSubnet(ifs[i]), 'virtual', IfaceIsVirtual(ifs[i]) or IfaceIsTunnel(ifs[i])]));
    KitResultRow(res, IfThen(ifs[i].Name <> '', ifs[i].Name, '?'), Format('%s/%d', [IpToStr(ifs[i].Ip), MaskToPrefix(ifs[i].Mask)]) +
      IfThen(ifs[i].Gateway <> 0, ' · gateway ' + IpToStr(ifs[i].Gateway), '') +
      IfThen(IfaceIsVirtual(ifs[i]) or IfaceIsTunnel(ifs[i]), ' · ' + _('card ảo / VPN'), ''));
  end;
  res.Add('nets', na);
  res.Add('ifaces', ia);
  KitResultButton(res, _('Quét mạng của máy này'), 'tnk.scan', TJSONObject.Create);
  Result := res;
end;

{ tnk.scan – quét LAN cho bản web / popup: CHỈ dải nội bộ (kể cả khi Cài đặt cho phép công cộng), tối đa /22, CheckScope,
  audit.log; dùng TScanner như thẻ Quét mạng nhưng KHÔNG ghi lịch sử / Kho thiết bị / cảnh báo }
function DoScan(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  spec, err, blocked, nm: string;
  list: TIpArray;
  i, k, lastDone, alive: Integer;
  opt: TScanOptions;
  sc: TScanner;
  devs: TDeviceArray;
  d: TDevice;
  res: TJSONObject;
  cols, rows, row, dl, pa: TJSONArray;
  t0: QWord;
begin
  Result := nil;
  spec := Trim(P.Get('value', ''));
  if (spec = '') or SameText(spec, '@local') then   {noi18n}
  begin
    // mạng của máy này; rộng hơn /22 thì lấy /24 quanh địa chỉ của từng card
    spec := String.Join(' ', LocalSubnets(0));
    if not ParseTargets(spec, list, err, WEB_SCAN_MAX) then
      spec := String.Join(' ', LocalSubnets(1));
  end;
  if not ParseTargets(spec, list, err, WEB_SCAN_MAX) then
  begin
    ErrCode := 'bad_params';
    if err = 'too-many' then
      ErrMsg := Format(_('Dải quá lớn – tối đa %d địa chỉ mỗi lần quét.'), [WEB_SCAN_MAX])
    else
      ErrMsg := _('Không hiểu dải / cổng: ') + err;
    Exit;
  end;
  for i := 0 to High(list) do
    if not IsPrivateIp(list[i]) then
    begin
      ErrCode := 'scope';
      ErrMsg := Format(_('%s không thuộc mạng nội bộ – quét qua trình duyệt chỉ cho dải riêng (192.168.x.x, 10.x.x.x, 172.16–31.x.x).'),
        [IpToStr(list[i])]);
      Exit;
    end;
  if not CheckScope(spec, Store.Settings, blocked) then
  begin
    ErrCode := 'scope';
    ErrMsg := Format(_('%s nằm ngoài phạm vi được phép quét (Cài đặt › Phạm vi). Chỉ quét mạng bạn quản lý hoặc được cho phép.'), [blocked]);
    Exit;
  end;
  opt := DefaultScanOptions;
  opt.Targets := spec;
  opt.TimeoutMs := Max(300, Store.Settings.TimeoutMs);
  opt.PortSpec := 'quick';
  opt.Resolve := Store.Settings.Resolve;
  opt.NetBios := Store.Settings.NetBios;
  opt.Mdns := Store.Settings.DeepIdentify;
  opt.Routes := False;
  opt.Shares := False;
  if not TScanner.Validate(opt, k, err) then
  begin
    ErrCode := 'bad_params';
    ErrMsg := _('Không hiểu dải / cổng: ') + err;
    Exit;
  end;
  AuditLog('extension-web-scan', spec + ' ports=quick');   {noi18n}
  KitNativeProgress(0, k, Format(_('Đang quét %d địa chỉ (%s)…'), [k, spec]));
  t0 := GetTickCount64;
  sc := TScanner.Create(opt);
  try
    lastDone := -1;
    while not sc.Finished do
    begin
      Sleep(250);
      if sc.DoneCount <> lastDone then
      begin
        lastDone := sc.DoneCount;
        KitNativeProgress(lastDone, sc.Total, Format('%d / %d · %s: %d', [lastDone, sc.Total, _('đang bật'), sc.AliveCount]));
      end;
    end;
    if sc.Error <> '' then
    begin
      ErrCode := 'internal';
      ErrMsg := sc.Error;
      Exit;
    end;
    devs := sc.Snapshot;
  finally
    sc.Free;
  end;
  try
    alive := Length(devs);
    res := KitResult(Format(_('Quét mạng %s'), [spec]),
      Format(_('%d thiết bị đang bật / %d địa chỉ · %d giây'), [alive, k, (GetTickCount64 - t0 + 500) div 1000]),
      IfThen(alive > 0, 'ok', 'warn'));
    res.Add('range', spec);
    res.Add('total', k);
    cols := TJSONArray.Create(['IP', _('Tên'), 'MAC', _('Nhà sản xuất'), _('Loại'), _('Cổng mở')]);
    rows := TJSONArray.Create;
    dl := TJSONArray.Create;
    for i := 0 to High(devs) do
    begin
      d := devs[i];
      nm := d.DisplayName;
      row := TJSONArray.Create([d.IpText, nm, d.Mac, d.Vendor, KindName(d.Kind), d.PortsText(20)]);
      rows.Add(row);
      pa := TJSONArray.Create;
      for k := 0 to High(d.Ports) do
        pa.Add(Integer(d.Ports[k].Port));
      dl.Add(TJSONObject.Create(['ip', d.IpText, 'name', nm, 'mac', d.Mac, 'vendor', d.Vendor, 'kind', KindName(d.Kind),
        'kindId', KIND_IDS[d.Kind], 'ports', pa, 'self', d.IsSelf, 'gateway', d.IsGateway]));
    end;
    res.Add('table', TJSONObject.Create(['cols', cols, 'rows', rows]));
    res.Add('devices', dl);
    if alive = 0 then
      KitResultText(res, _('Không thấy thiết bị nào trả lời – thử lại, hoặc mở tNetKit để quét đầy đủ.'));
    KitResultButton(res, _('Mở trong tNetKit'), 'tkit.open', TJSONObject.Create(['page', 'scan']));
    Result := res;
  finally
    FreeDevices(devs);
  end;
end;

{ tnk.swhealth – sức khoẻ cổng switch đã lưu (Kho thiết bị › Switch & cổng); chỉ đọc tệp, không hỏi switch }
function DoSwHealth(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  h: TSwHealths;
  host: string;
  i, k, w, idx: Integer;
  res: TJSONObject;
begin
  Result := nil;
  host := HostOf(P.Get('value', ''));
  h := LoadSwHealth;
  idx := -1;
  for i := 0 to High(h) do
    if SameText(h[i].Ip, host) or SameText(Copy(h[i].Ip, 1, Pos(':', h[i].Ip + ':') - 1), host) or
      ((h[i].Name <> '') and SameText(h[i].Name, host)) then
      idx := i;
  if idx < 0 then
  begin
    ErrCode := 'not_found';
    ErrMsg := Format(_('Chưa đọc sức khoẻ switch %s – mở tNetKit › Kho thiết bị › Switch & cổng, bấm Đọc switch.'), [host]);
    Exit;
  end;
  w := SwhWorst(h[idx]);
  res := KitResult(Format(_('Sức khoẻ cổng – %s'), [IfThen(h[idx].Name <> '', h[idx].Name, h[idx].Ip)]),
    IfThen(Length(h[idx].Issues) = 0, _('Không thấy vấn đề.'), Format(_('%d vấn đề · đọc lúc %s'),
      [Length(h[idx].Issues), FormatDateTime('dd/mm hh:nn', h[idx].At)])),
    IfThen(w >= 2, 'error', IfThen(w = 1, 'warn', 'ok')));
  for k := 0 to High(h[idx].Poe) do
    if h[idx].Poe[k].PowerW > 0 then
      KitResultRow(res, 'PoE', PoeBudgetText(h[idx].Poe[k]));
  for k := 0 to Min(High(h[idx].Issues), 11) do
    KitResultRow(res, h[idx].Issues[k].Port, LevelName(h[idx].Issues[k].Level) + ' · ' + h[idx].Issues[k].Title);
  KitResultButton(res, _('Mở trong tNetKit'), 'tkit.open', TJSONObject.Create(['page', 'inventory']));
  Result := res;
end;

function DoStatus: TJSONData;
var
  lines: TJSONArray;
  h: THistArray;
  sp: TSpeedResults;
begin
  lines := TJSONArray.Create;
  h := ListHistory;
  if Length(h) > 0 then
    lines.Add(TJSONObject.Create(['icon', 'radar', 'level', 'info', 'text',
      Format(_('Lần quét gần nhất: %s · %d thiết bị'), [FormatDateTime('dd/mm hh:nn', h[0].When), h[0].Alive])]))
  else
    lines.Add(TJSONObject.Create(['icon', 'radar', 'level', 'info', 'text', _('Chưa quét mạng lần nào.')]));
  lines.Add(TJSONObject.Create(['icon', 'server', 'level', 'info', 'text', Format(_('Kho thiết bị: %d'), [Store.KnownCount])]));
  sp := SpeedLoad(7);
  if Length(sp) > 0 then
    lines.Add(TJSONObject.Create(['icon', 'gauge', 'level', 'info', 'text', Format(_('Tốc độ Internet (%s): %s / %s'),
      [FormatDateTime('dd/mm hh:nn', sp[High(sp)].When), MbpsText(sp[High(sp)].DownMbps), MbpsText(sp[High(sp)].UpMbps)])]));  {noi18n}
  Result := TJSONObject.Create(['lines', lines, 'badge', '']);
end;

{ tnk.speed (popup): đo tốc độ Internet ngay (HTTP nhiều luồng, có tiến độ), so với gói cước đã nhập, lưu vào lịch sử }
function DoSpeed: TJSONData;
var
  c: TSpeedCfg;
  th: TSpeedThread;
  pr: TSpeedProgress;
  r: TSpeedResult;
  res: TJSONObject;
  pd, pu: Double;
begin
  c := TSpeedCfg.Create;
  try
    c.Load(SpeedCfgFile);
    AuditLog('speedtest', c.ServerUrl + ' (extension)');  {noi18n}
    th := TSpeedThread.Create(c.ServerUrl, c.Streams, Min(c.Seconds, 8));
    try
      while not th.Finished do
      begin
        Sleep(300);
        pr := th.Meter.Progress;
        case pr.Phase of
          1: KitNativeProgress(5, 100, _('Đo độ trễ khi rảnh…'));
          2: KitNativeProgress(10 + pr.Pct * 45 div 100, 100, Format(_('Tải xuống… %s'), [MbpsText(pr.Mbps)]));
          3: KitNativeProgress(55 + pr.Pct * 45 div 100, 100, Format(_('Tải lên… %s'), [MbpsText(pr.Mbps)]));
        end;
      end;
      r := th.Res;
    finally
      th.Free;
    end;
    r.DownPlan := c.DownPlan;
    r.UpPlan := c.UpPlan;
    r.Via := 'ext';  {noi18n}
    if (r.DownMbps >= 0) or (r.UpMbps >= 0) then
      SpeedAppend(r);
    pd := PlanPct(r.DownMbps, r.DownPlan);
    pu := PlanPct(r.UpMbps, r.UpPlan);
    if r.Err <> '' then
      res := KitResult(_('Tốc độ Internet'), r.Err, 'warn')
    else if (r.DownPlan > 0) and not SpeedOk(r, c.OkPct) then
      res := KitResult(_('Tốc độ Internet'), Format(_('Dưới %d%% gói cước'), [c.OkPct]), 'warn')
    else
      res := KitResult(_('Tốc độ Internet'), MbpsText(r.DownMbps) + ' / ' + MbpsText(r.UpMbps), 'ok');
    KitResultRow(res, _('Tải xuống'), MbpsText(r.DownMbps) + IfThen(pd >= 0, Format(' (%.0f%%)', [pd]), ''));  {noi18n}
    KitResultRow(res, _('Tải lên'), MbpsText(r.UpMbps) + IfThen(pu >= 0, Format(' (%.0f%%)', [pu]), ''));  {noi18n}
    KitResultRow(res, _('Trễ khi rảnh'), MsText(r.IdleMs));
    KitResultRow(res, _('Trễ khi có tải'), MsText(Max(r.LoadDownMs, r.LoadUpMs)) + ' · ' + BloatText(Min(BloatGrade(r), 1)));
    if c.DownPlan <= 0 then
      KitResultText(res, _('Nhập gói cước trong tNetKit (Giám sát › Tốc độ Internet) để so với tốc độ nhà mạng cam kết.'));
    Result := res;
  finally
    c.Free;
  end;
end;

{ tnk.cve (chữ chọn): CVE-…  → có trong danh mục CISA KEV không, thiết bị nào trong sổ bị ảnh hưởng; IP / cpe:2.3 → kết quả đã đối chiếu }
function DoCve(P: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
var
  v, err: string;
  b: TCveBook;
  d: TCveDev;
  kev: TStringList;
  res: TJSONObject;
  i, j, k: Integer;
  hits: string;
begin
  Result := nil;
  v := Trim(P.Get('value', ''));
  b := TCveBook.Create;
  kev := TStringList.Create;
  try
    b.Load(CveFile);
    if StartsText('CVE-', v) then  {noi18n}
    begin
      v := UpperCase(Copy(v, 1, 20));
      while (Length(v) > 4) and not (v[Length(v)] in ['0'..'9']) do
        SetLength(v, Length(v) - 1);
      LoadKev(kev, False, err);
      k := kev.IndexOfName(v);
      hits := '';
      for i := 0 to b.Count - 1 do
        for j := 0 to High(b.Dev(i).Items) do
          if b.Dev(i).Items[j].Id = v then
            hits := hits + IfThen(hits <> '', ', ') + b.Dev(i).Title;
      if k >= 0 then
        res := KitResult(v, _('Đang bị khai thác thực tế (CISA KEV)'), 'warn')
      else
        res := KitResult(v, IfThen(kev.Count > 0, _('Không có trong danh mục CISA KEV'), _('Chưa có danh mục CISA KEV')), 'info');
      if k >= 0 then
        KitResultRow(res, _('Đưa vào KEV'), Copy(kev.ValueFromIndex[k], 1, 10));
      KitResultRow(res, _('Thiết bị của bạn'), IfThen(hits <> '', hits, _('không thiết bị nào đã đối chiếu')));
      KitResultText(res, NVD_DETAIL + v);
      KitResultButton(res, _('Mở trong tNetKit'), 'tkit.open', TJSONObject.Create(['page', 'security']));  {noi18n}
      Exit(res);
    end;
    d := b.Find(HostOf(v));
    if d = nil then
      d := b.Find(v);
    if d = nil then
    begin
      ErrCode := 'not_found';  {noi18n}
      ErrMsg := Format(_('%s chưa khai báo hãng / model / firmware – mở tNetKit › Bảo mật › Lỗ hổng đã công bố.'), [v]);
      Exit;
    end;
    if d.Checked = 0 then
      res := KitResult(d.Title, _('chưa đối chiếu'), 'info')
    else if d.KevCount > 0 then
      res := KitResult(d.Title, Format(_('%d CVE đang bị khai thác (KEV)'), [d.KevCount]), 'warn')
    else
      res := KitResult(d.Title, Format(_('%d CVE'), [Length(d.Items)]), IfThen(d.MaxSev >= 3, 'warn', 'ok'));  {noi18n}
    KitResultRow(res, 'CPE', d.EffCpe);  {noi18n}
    if d.Checked > 0 then
    begin
      KitResultRow(res, _('Nghiêm trọng / cao'), Format('%d / %d', [d.CountSev(4), d.CountSev(3)]));  {noi18n}
      for i := 0 to Min(4, High(d.Items)) do
        KitResultRow(res, d.Items[i].Id, SevName(d.Items[i].Sev) + IfThen(d.Items[i].Kev, ' · KEV', ''));  {noi18n}
    end;
    Result := res;
  finally
    kev.Free;
    b.Free;
  end;
end;

procedure Hello(H: TJSONObject);
var
  pg, ac: TJSONArray;
begin
  UseLang;
  pg := TJSONArray.Create;
  pg.Add(TJSONObject.Create(['id', 'scan', 'label', _('Quét mạng')]));
  pg.Add(TJSONObject.Create(['id', 'inventory', 'label', _('Kho thiết bị')]));
  pg.Add(TJSONObject.Create(['id', 'map', 'label', _('Sơ đồ mạng')]));
  pg.Add(TJSONObject.Create(['id', 'monitor', 'label', _('Giám sát')]));
  pg.Add(TJSONObject.Create(['id', 'host', 'label', _('Máy này')]));
  pg.Add(TJSONObject.Create(['id', 'tools', 'label', _('Công cụ')]));
  H.Add('pages', pg);
  ac := TJSONArray.Create;
  ac.Add(KitAction('tnk.ping', 'Ping', 'activity', 'selection', 'ipOrHost', 'read'));
  ac.Add(KitAction('tnk.ports', _('Quét cổng'), 'scan-search', 'selection', 'ipOrHost', 'action'));
  ac.Add(KitAction('tnk.device', _('Tra trong Kho thiết bị'), 'server', 'selection,page', 'any', 'read'));
  ac.Add(KitAction('tnk.vendor', _('Tra MAC (nhà sản xuất)'), 'fingerprint', 'selection', 'mac', 'read'));
  ac.Add(KitAction('tnk.whois', 'WHOIS', 'globe', 'selection,page', 'ipOrHost', 'read'));
  ac.Add(KitAction('tnk.dns', _('Tra DNS'), 'search', 'selection,page', 'host', 'read'));
  ac.Add(KitAction('tnk.email', _('Kiểm tra email tên miền'), 'mail-check', 'selection,page', 'host', 'read'));
  ac.Add(KitAction('tnk.swhealth', _('Sức khoẻ cổng switch'), 'cable', 'selection,page', 'ipOrHost', 'read'));
  // nút trong popup (không cần giá trị) – cũng là lệnh bản web gọi qua cầu nối
  ac.Add(KitAction('tnk.local', _('Mạng của máy này'), 'network', 'popup', 'any', 'read'));
  ac.Add(KitAction('tnk.scan', _('Quét mạng của máy này'), 'radar', 'popup', 'any', 'action'));
  ac.Add(KitAction('tnk.speed', _('Đo tốc độ Internet'), 'gauge', 'popup', 'any', 'action'));
  ac.Add(KitAction('tnk.cve', _('Tra lỗ hổng đã công bố (CVE)'), 'shield-alert', 'selection', 'any', 'read'));
  H.Add('actions', ac);
  H.Add('pro', ProState in [psTrial, psLicensed]);
  H.Add('update', IfThen(KitCompareVersions(Store.Settings.UpdLatest, AppVersion) > 0, Store.Settings.UpdLatest, ''));
  H.Add('page', AppUrl);
end;

function Handler(const Method: string; Params: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
begin
  UseLang;
  ErrCode := '';
  ErrMsg := '';
  if Method = 'tnk.ping' then
    Result := DoPing(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.ports' then
    Result := DoPorts(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.vendor' then
    Result := DoVendor(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.whois' then
    Result := DoWhois(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.dns' then
    Result := DoDns(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.email' then
    Result := DoEmail(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.device' then
    Result := DoDevice(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.local' then
    Result := DoLocal
  else if Method = 'tnk.scan' then
    Result := DoScan(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.swhealth' then
    Result := DoSwHealth(Params, ErrCode, ErrMsg)
  else if Method = 'tnk.speed' then
    Result := DoSpeed
  else if Method = 'tnk.cve' then
    Result := DoCve(Params, ErrCode, ErrMsg)
  else if Method = 'tkit.status' then
    Result := DoStatus
  else
  begin
    Result := nil;
    ErrCode := 'unknown_method';
  end;
end;

procedure NativeHostRun;
begin
  Store.Load;
  I18nInit(Store.Settings.Lang);
  SockInit;
  KitLinkInit;
  if FileExists(SwitchesFile) then
  begin
    SwBook := TSwitchBook.Create;
    SwBook.Load(SwitchesFile);
  end;
  KitNativeHostRun('tnk', AppVersion, TNK_CAPS, TNK_PAGES, @Hello, @Handler);   {noi18n}
end;

end.
