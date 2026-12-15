{ tNetKit – dòng lệnh & MCP cho nhóm vận hành: Wi-Fi đã lưu (--wifi-profiles, --wifi-card). Các lệnh khác của nhóm
  (hạn dùng, máy in & UPS, DHCP & điểm phát lạ, lưu lượng, băng thông LAN, sao lưu cấu hình) đăng ký thêm ở đây.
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
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_model, tnk_mcp, tnk_pro, tnk_watch, tnk_wifiprof, tnk_expiry;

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
  OPS_CMDS: array[0..2] of string = ('--wifi-profiles', '--wifi-card', '--expiry');  {noi18n}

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
  WriteLn('      [--add-tls <máy[:cổng]>] [--add-domain <tên miền>] [--add-manual <tên> --date <dd/mm/yyyy>] [--name x] [--category x] [--del <id>]');  {noi18n}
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
  i, k, soon: Integer;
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
    if OptVal('--add-tls') <> '' then  {noi18n}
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

function RunOpsCli: Integer;
begin
  Result := 0;
  if HasOpt('--wifi-profiles') then  {noi18n}
    Result := CmdWifiProfiles
  else if HasOpt('--wifi-card') then  {noi18n}
    Result := CmdWifiCard
  else if HasOpt('--expiry') then  {noi18n}
    Result := CmdExpiry;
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

initialization
  McpRegister('wifi_profiles', 'Saved Wi-Fi networks',
    'Hồ sơ Wi-Fi đã lưu trên máy này (chỉ đọc, KHÔNG có mật khẩu): tên mạng, kiểu bảo mật (WPA2/WPA3-Personal, 802.1X, mở, WEP), tự kết nối, mạng ẩn, MAC ngẫu nhiên, ngày lưu, lần cuối kết nối, số lần / tổng thời gian kết nối, đánh giá an toàn.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TWifiProfTool);  {noi18n}
  McpRegister('expiry_list', 'Expiry dates',
    'Danh sách hạn dùng đang theo dõi (chỉ đọc): chứng chỉ TLS, tên miền, bảo hành / giấy phép / thuê bao nhập tay – ngày hết hạn, số ngày còn lại, trạng thái (còn hạn / sắp / gấp / đã hết hạn), nơi cấp / nhà đăng ký, lỗi kiểm tra gần nhất.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TExpiryTool);  {noi18n}

end.
