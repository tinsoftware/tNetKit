{ tNetKit – bảng điều khiển web CHỈ ĐỌC (`tNetKit-cli --serve [--port 8765] [--bind 0.0.0.0]`, thường chạy cùng
  `--agent` trên máy chủ / máy luôn bật): xem kho thiết bị, lần quét gần nhất, cảnh báo, giám sát từ trình duyệt.
  Mặc định chỉ nghe 127.0.0.1 (chính máy này). Mở ra mạng (--bind) thì BẮT BUỘC mã truy cập (Settings.ServeToken, tự
  tạo nếu trống) – gửi bằng ?token=… (lần đầu, đặt cookie) hoặc tiêu đề "Authorization: Bearer …".
  Không có thao tác thay đổi nào qua web. Không phụ thuộc LCL. }
unit tnk_serve;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TServeThread = class(TThread)
  private
    FPort: Word;
    FBind: string;
    FErr: string;
  protected
    procedure Execute; override;
  public
    constructor Create(APort: Word; const ABind: string);
    property Err: string read FErr;
  end;

{ mã truy cập hiện tại (tạo mới & lưu nếu trống) }
function ServeToken: string;
{ dựng trang / API theo đường dẫn (dùng cho kiểm thử): trả mã HTTP, kiểu nội dung, nội dung }
function ServeRoute(const Path: string; out ContentType: string): string;

implementation

uses
  StrUtils, Math, fpjson, fphttpserver, httpdefs, tnk_brand, tnk_sys, tnk_i18n, tnk_net, tnk_scan, tnk_model,
  tnk_watch, tnk_monitor, tnk_jobs, tnk_topo, tnk_inv, tnk_invsrv;

type
  THandler = class
    Bind: string;
    procedure Handle(Sender: TObject; var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
  end;

function ServeToken: string;
var
  i: Integer;
const
  ALPHA = 'abcdefghjkmnpqrstuvwxyz23456789';  {noi18n}
var
  b: RawByteString;
begin
  // bộ sinh ngẫu nhiên của hệ điều hành (RandomBytes – như mã đăng ký máy nhận), không dùng Random gieo theo giờ
  Store.Lock;
  try
    Result := Store.Settings.ServeToken;
    if Result <> '' then
      Exit;
    b := RandomBytes(24);
    for i := 1 to 24 do
      Result := Result + ALPHA[1 + Ord(b[i]) mod Length(ALPHA)];
    Store.Settings.ServeToken := Result;
  finally
    Store.Unlock;
  end;
  Store.Save;
end;

function H(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;',
    [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

function InventoryJson: string;
var
  a: TJSONArray;
  e: TJSONObject;
  i: Integer;
  k: TKnown;
begin
  a := TJSONArray.Create;
  try
    Store.Lock;
    try
      for i := 0 to Store.KnownCount - 1 do
      begin
        k := Store.KnownAt(i);
        e := TJSONObject.Create;
        e.Add('key', k.Key);
        e.Add('mac', k.Mac);
        e.Add('ip', k.LastIp);
        e.Add('host', k.LastName);
        e.Add('vendor', k.LastVendor);
        e.Add('name', k.Name);
        e.Add('group', k.Group);
        e.Add('note', k.Note);
        e.Add('approved', k.Approved);
        e.Add('kind', KindName(TDevKind(EnsureRange(k.Kind, 0, Ord(High(TDevKind))))));
        e.Add('first', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', k.FirstSeen));
        e.Add('last', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', k.LastSeen));
        a.Add(e);
      end;
    finally
      Store.Unlock;
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function MonitorsJson: string;
var
  a: TJSONArray;
  e: TJSONObject;
  i: Integer;
  t: TMonTarget;
begin
  a := TJSONArray.Create;
  try
    Monitors.Lock;
    try
      for i := 0 to Monitors.Count - 1 do
      begin
        t := Monitors[i];
        e := TJSONObject.Create;
        e.Add('name', t.Name);
        e.Add('target', t.TargetText);
        e.Add('kind', t.KindText);
        e.Add('state', MonStateName(t.State));
        e.Add('up', t.State = msUp);
        e.Add('ms', t.LastMs);
        e.Add('uptime', RoundTo(Max(0, t.UptimePct), -2));
        e.Add('error', t.LastErr);
        a.Add(e);
      end;
    finally
      Monitors.Unlock;
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function AlertsJson: string;
var
  sl: TStringList;
  a: TJSONArray;
  i: Integer;
begin
  sl := RecentAlertLines(200);
  a := TJSONArray.Create;
  try
    for i := 0 to sl.Count - 1 do
      a.Add(sl[i]);
    Result := a.FormatJSON;
  finally
    a.Free;
    sl.Free;
  end;
end;

const
  WEB_CSS = 'body{margin:0;font:14px/1.5 "Exo 2",system-ui,sans-serif;background:#f1f5f9;' +
    'color:#0f172a}header{background:#0d1b2a;color:#fff;padding:12px 18px;display:flex;gap:12px;align-items:center;' +
    'flex-wrap:wrap}header b{font:700 20px "Chakra Petch","Exo 2",sans-serif}.t1{color:#FDE047}.t2{color:#3d9bff}' +
    'main{padding:14px;display:grid;gap:14px}.card{background:#fff;border-radius:14px;padding:14px;overflow:auto;' +
    'box-shadow:0 1px 3px rgba(0,0,0,.08)}h2{font:700 16px "Chakra Petch","Exo 2",sans-serif;margin:0 0 8px}' +
    'table{border-collapse:collapse;width:100%}td,th{padding:5px 8px;border-bottom:1px solid #e2e8f0;text-align:left;' +
    'white-space:nowrap}tr.new td{background:#fff7ed}.up{color:#16a34a;font-weight:700}.down{color:#dc2626;' +
    'font-weight:700}.warn{color:#d97706;font-weight:700}.mut{color:#64748b}a{color:#2563eb}' +
    'td.iss{white-space:normal;min-width:220px}';  {noi18n}

function PageHead(const Title: string): string;
begin
  Result := '<!DOCTYPE html><html lang="' + IfThen(IsVi, 'vi', 'en') + '"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="60">' +
    '<title>tNetKit</title><style>' + WEB_CSS + '</style></head><body><header><b><span class="t1">t</span>' +
    '<span class="t2">NetKit</span></b><span>' + H(Title) + '</span><span class="mut">' +
    H(AppVersion) + '</span></header><main>';  {noi18n}
end;

{ trang Máy trạm (agent): nhóm theo chi nhánh, mỗi máy một dòng – chỉ xem }
function EndpointsHtml: string;
var
  a: TEndpointArray;
  sites: TStringList;
  i, j, k, lv, nBad, nOff: Integer;
  e: TEndpoint;
  code, iss, cls, txt: string;
begin
  a := LoadEndpoints(Store.Settings);
  sites := TStringList.Create;
  try
    sites.Sorted := True;
    sites.Duplicates := dupIgnore;
    nBad := 0;
    nOff := 0;
    for i := 0 to High(a) do
    begin
      sites.Add(a[i].Site);
      if a[i].Offline then
        Inc(nOff)
      else if a[i].Level >= 2 then
        Inc(nBad);
    end;
    Result := PageHead(_('Máy trạm (agent)')) + '<div class="card"><h2>' + H(_('Máy trạm (agent)')) + '</h2><p class="mut">' +
      H(Format(_('%d máy · %d chi nhánh · %d cần xử lý · %d mất liên lạc'), [Length(a), sites.Count, nBad, nOff])) +
      ' · <a href="./">' + H(_('Bảng điều khiển')) + '</a> · <a href="api/endpoints">api/endpoints</a></p></div>';  {noi18n}
    if Length(a) = 0 then
      Result := Result + '<div class="card"><p class="mut">' +
        H(_('Chưa có máy trạm nào gửi báo cáo. Bật máy nhận ở thẻ Kho thiết bị › Máy trạm (agent) rồi cài agent lên các máy.')) +
        '</p></div>';
    for j := 0 to sites.Count - 1 do
    begin
      Result := Result + '<div class="card"><h2>' + H(IfThen(sites[j] <> '', sites[j], _('(chưa đặt chi nhánh)'))) +
        '</h2><table><tr><th>' + H(_('Tên máy')) + '</th><th>' + H(_('Người dùng')) + '</th><th>' +
        H(_('Hệ điều hành')) + '</th><th>IP</th><th>' + H(_('Báo cáo lần cuối')) + '</th><th>' + H(_('Tình trạng')) + '</th></tr>';
      for i := 0 to High(a) do
      begin
        e := a[i];
        if e.Site <> sites[j] then
          Continue;
        iss := '';
        for k := 0 to e.Issues.Count - 1 do
        begin
          txt := IssueText(e.Issues[k], lv, code);
          cls := IfThen(lv >= 2, 'down', IfThen(lv = 1, 'warn', 'mut'));  {noi18n}
          iss := iss + IfThen(iss <> '', '<br>', '') + '<span class="' + cls + '">' + H(txt) + '</span>';  {noi18n}
        end;
        if iss = '' then
          iss := '<span class="up">' + H(_('Ổn')) + '</span>';  {noi18n}
        Result := Result + '<tr><td>' + H(e.Name) + '</td><td>' + H(e.User) + '</td><td>' + H(Trim(e.Os + ' ' + e.OsBuild)) +
          '</td><td>' + H(e.Ip) + '</td><td>' + IfThen(e.Recv > 0, FormatDateTime('dd"/"mm"/"yyyy hh:nn', e.Recv), '–') +
          '</td><td class="iss">' + iss + '</td></tr>';
      end;
      Result := Result + '</table></div>';
    end;
    Result := Result + '</main></body></html>';
  finally
    sites.Free;
    FreeEndpoints(a);
  end;
end;

function DashboardHtml: string;
var
  devs: TDeviceArray;
  t, rows: string;
  w: TDateTime;
  i, n: Integer;
  d: TDevice;
  k: TKnown;
  sl: TStringList;
  m: TMonTarget;
begin
  devs := LoadLastScan('', t, w);
  rows := '';
  n := 0;
  try
    for i := 0 to High(devs) do
    begin
      d := devs[i];
      if not d.Alive then
        Continue;
      Inc(n);
      k := Store.FindKnown(DevKey(d));
      rows := rows + '<tr' + IfThen((k <> nil) and not k.Approved, ' class="new"', '') + '><td>' + H(d.IpText) + '</td><td>' +
        H(IfThen(UserName(d) <> '', UserName(d), d.DisplayName)) + '</td><td>' + H(d.Mac) + '</td><td>' +
        H(d.Vendor) + '</td><td>' + H(KindName(d.Kind)) + '</td><td>' + H(d.PortsText(12)) + '</td></tr>';
    end;
    Result := '<!DOCTYPE html><html lang="' + IfThen(IsVi, 'vi', 'en') + '"><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="60">' +
      '<title>tNetKit</title><style>body{margin:0;font:14px/1.5 "Exo 2",system-ui,sans-serif;background:#f1f5f9;' +
      'color:#0f172a}header{background:#0d1b2a;color:#fff;padding:12px 18px;display:flex;gap:12px;align-items:center;' +
      'flex-wrap:wrap}header b{font:700 20px "Chakra Petch","Exo 2",sans-serif}.t1{color:#FDE047}.t2{color:#3d9bff}' +
      'main{padding:14px;display:grid;gap:14px}.card{background:#fff;border-radius:14px;padding:14px;overflow:auto;' +
      'box-shadow:0 1px 3px rgba(0,0,0,.08)}h2{font:700 16px "Chakra Petch","Exo 2",sans-serif;margin:0 0 8px}' +
      'table{border-collapse:collapse;width:100%}td,th{padding:5px 8px;border-bottom:1px solid #e2e8f0;text-align:left;' +
      'white-space:nowrap}tr.new td{background:#fff7ed}.up{color:#16a34a;font-weight:700}.down{color:#dc2626;' +
      'font-weight:700}.mut{color:#64748b}a{color:#2563eb}</style></head><body><header><b><span class="t1">t</span>' +
      '<span class="t2">NetKit</span></b><span>' + H(_('Bảng điều khiển (chỉ xem)')) + '</span><span class="mut">' +
      H(AppVersion) + '</span></header><main>';
    // giám sát
    Result := Result + '<div class="card"><h2>' + H(_('Giám sát')) + '</h2>';
    if Monitors.Count = 0 then
      Result := Result + '<p class="mut">' + H(_('Chưa có mục giám sát nào.')) + '</p>'
    else
    begin
      Result := Result + '<table><tr><th>' + H(_('Tên')) + '</th><th>' + H(_('Mục tiêu')) + '</th><th>' +
        H(_('Trạng thái')) + '</th><th>ms</th><th>' + H(_('Hoạt động')) + '</th></tr>';
      Monitors.Lock;
      try
        for i := 0 to Monitors.Count - 1 do
        begin
          m := Monitors[i];
          Result := Result + '<tr><td>' + H(m.Name) + '</td><td>' + H(m.TargetText) + '</td><td class="' +
            IfThen(m.State = msUp, 'up', IfThen(m.State = msDown, 'down', 'mut')) + '">' + H(MonStateName(m.State)) +
            '</td><td>' + IfThen(m.LastMs >= 0, IntToStr(m.LastMs), '–') + '</td><td>' +
            IfThen(m.Checks > 0, FormatFloat('0.0', m.UptimePct) + '%', '–') + '</td></tr>';
        end;
      finally
        Monitors.Unlock;
      end;
      Result := Result + '</table>';
    end;
    Result := Result + '</div>';
    // cảnh báo
    sl := RecentAlertLines(15);
    try
      Result := Result + '<div class="card"><h2>' + H(_('Cảnh báo gần đây')) + '</h2>';
      if sl.Count = 0 then
        Result := Result + '<p class="mut">' + H(_('Chưa có cảnh báo nào.')) + '</p>'
      else
      begin
        Result := Result + '<table>';
        for i := 0 to sl.Count - 1 do
          Result := Result + '<tr><td>' + StringReplace(H(sl[i]), #9, '</td><td>', [rfReplaceAll]) + '</td></tr>';
        Result := Result + '</table>';
      end;
      Result := Result + '</div>';
    finally
      sl.Free;
    end;
    // lần quét gần nhất
    Result := Result + '<div class="card"><h2>' + H(_('Lần quét gần nhất')) + '</h2><p class="mut">' +
      H(IfThen(t <> '', Format(_('Lần quét %s lúc %s: %d thiết bị đang bật.'), [t, FormatDateTime('dd"/"mm"/"yyyy hh:nn', w), n]),
      _('Chưa có lần quét nào được lưu.'))) + ' · <a href="topology">' + H(_('Sơ đồ mạng')) + '</a> · <a href="endpoints">' + H(_('Máy trạm (agent)')) + '</a></p>' +
      '<table><tr><th>IP</th><th>' + H(_('Tên')) + '</th><th>MAC</th><th>' + H(_('Nhà sản xuất')) + '</th><th>' +
      H(_('Loại')) + '</th><th>' + H(_('Cổng mở')) + '</th></tr>' + rows + '</table></div>';
    Result := Result + '<p class="mut">API: <a href="api/devices">api/devices</a> · <a href="api/last-scan">api/last-scan</a> · ' +
      '<a href="api/alerts">api/alerts</a> · <a href="api/monitors">api/monitors</a> · <a href="api/endpoints">api/endpoints</a></p></main></body></html>';  {noi18n}
  finally
    FreeDevices(devs);
  end;
end;

function ServeRoute(const Path: string; out ContentType: string): string;
var
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
  o: TJSONObject;
  ea: TEndpointArray;
  ja: TJSONArray;
begin
  ContentType := 'application/json; charset=utf-8';
  if (Path = '/api/devices') then
    Result := InventoryJson
  else if Path = '/api/monitors' then
    Result := MonitorsJson
  else if Path = '/api/alerts' then
    Result := AlertsJson
  else if Path = '/api/endpoints' then
  begin
    ea := LoadEndpoints(Store.Settings);
    try
      ja := EndpointsJson(ea);
      try
        Result := ja.FormatJSON;
      finally
        ja.Free;
      end;
    finally
      FreeEndpoints(ea);
    end;
  end
  else if Path = '/endpoints' then
  begin
    ContentType := 'text/html; charset=utf-8';
    Result := EndpointsHtml;
  end
  else if Path = '/api/last-scan' then
  begin
    devs := LoadLastScan('', t, w);
    o := TJSONObject.Create;
    try
      o.Add('target', t);
      o.Add('time', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', w));
      o.Add('devices', DevicesToJson(devs));
      Result := o.FormatJSON;
    finally
      o.Free;
      FreeDevices(devs);
    end;
  end
  else if Path = '/topology' then
  begin
    ContentType := 'text/html; charset=utf-8';
    devs := LoadLastScan('', t, w);
    try
      Result := TopologyHtml(devs, t, w);
    finally
      FreeDevices(devs);
    end;
  end
  else if (Path = '/') or (Path = '') then
  begin
    ContentType := 'text/html; charset=utf-8';
    Result := DashboardHtml;
  end
  else
  begin
    ContentType := '';
    Result := '';
  end;
end;

{ Host của yêu cầu khi chỉ nghe 127.0.0.1: rỗng (HTTP/1.0) · 127.0.0.1 · localhost · [::1], có thể kèm :cổng }
function LocalHostHeader(const AHost: string): Boolean;
var
  h: string;
begin
  h := LowerCase(Trim(AHost));
  if (h <> '') and (h[1] = '[') then
    h := Copy(h, 1, Pos(']', h))
  else if Pos(':', h) > 0 then
    h := Copy(h, 1, Pos(':', h) - 1);
  Result := (h = '') or (h = '127.0.0.1') or (h = 'localhost') or (h = '[::1]');  {noi18n}
end;

procedure THandler.Handle(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
  var AResponse: TFPHTTPConnectionResponse);
var
  ct, body, tok, given, path: string;
  local: Boolean;
  c: TCookie;
begin
  path := ARequest.PathInfo;
  if path = '' then
    path := ARequest.URI;
  if Pos('?', path) > 0 then
    path := Copy(path, 1, Pos('?', path) - 1);
  local := (Bind = '127.0.0.1') or (Bind = 'localhost');
  if local and not LocalHostHeader(ARequest.Host) then
  begin
    // chỉ nghe máy này nhưng tên trong Host lạ → trang web khác đổi DNS về 127.0.0.1 (DNS rebinding) để đọc kho thiết bị
    AResponse.Code := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Forbidden host';  {noi18n}
    Exit;
  end;
  if not local then
  begin
    tok := ServeToken;
    given := ARequest.QueryFields.Values['token'];
    if given = '' then
      given := ARequest.CookieFields.Values['tnk_token'];
    if (given = '') and AnsiStartsText('Bearer ', ARequest.Authorization) then
      given := Copy(ARequest.Authorization, 8, MaxInt);
    if not SecretEq(given, tok) then
    begin
      AResponse.Code := 401;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := _('Cần mã truy cập: mở /?token=<mã> (xem mã trong tNetKit › Cài đặt hoặc lệnh --serve-token).');
      Exit;
    end;
    if ARequest.QueryFields.Values['token'] <> '' then
    begin
      c := AResponse.Cookies.Add;
      c.Name := 'tnk_token';
      c.Value := tok;
      c.HttpOnly := True;
      c.SameSite := ssStrict;
      c.Path := '/';
    end;
  end;
  if ARequest.Method <> 'GET' then
  begin
    AResponse.Code := 405;
    Exit;
  end;
  body := ServeRoute(path, ct);
  if ct = '' then
  begin
    AResponse.Code := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Not found';  {noi18n}
    Exit;
  end;
  AResponse.Code := 200;
  AResponse.ContentType := ct;
  AResponse.SetCustomHeader('X-Content-Type-Options', 'nosniff');
  AResponse.SetCustomHeader('Cache-Control', 'no-store');
  AResponse.SetCustomHeader('Content-Security-Policy', 'default-src ''none''; style-src ''unsafe-inline''; img-src data:');
  AResponse.Content := body;
end;

constructor TServeThread.Create(APort: Word; const ABind: string);
begin
  FPort := APort;
  FBind := ABind;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TServeThread.Execute;
var
  srv: TFPHttpServer;
  h: THandler;
begin
  h := THandler.Create;
  srv := TFPHttpServer.Create(nil);
  try
    try
      h.Bind := FBind;
      srv.Port := FPort;
      srv.HostName := FBind;
      srv.Threaded := True;
      srv.OnRequest := @h.Handle;
      srv.Active := True;   // chặn tới khi dừng tiến trình
    except
      on E: Exception do
        FErr := E.Message;
    end;
  finally
    srv.Free;
    h.Free;
  end;
end;

end.
