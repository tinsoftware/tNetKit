{ tNetKit – công cụ cần Internet, gọi qua curl (có sẵn trên Windows 10+, macOS, Linux; đi qua proxy của hệ thống / cài đặt):
  · Tiêu đề HTTP (HEAD/GET, chuỗi chuyển hướng, tiêu đề bảo mật còn thiếu)
  · WHOIS qua RDAP (rdap.org → máy chủ RDAP của cơ quan quản lý tên miền / dải IP)
  · IP công cộng của mạng này (api.ipify.org, dự phòng icanhazip.com)
  Chỉ gửi đúng địa chỉ / tên miền người dùng nhập – ghi trong Chính sách quyền riêng tư. Không phụ thuộc LCL. }
unit tnk_webtools;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_types;

type
  THttpHead = record
    Ok: Boolean;
    Err: string;
    Status: Integer;
    Hops: TStringList;       // "301 http://… → https://…"
    Headers: TStringList;    // tiêu đề của trang cuối (Tên: giá trị)
    Missing: TStringList;    // tiêu đề bảo mật nên có mà chưa có
    TimeMs: Integer;
  end;

function HttpHeaders(const Url: string; out R: THttpHead): Boolean;
procedure FreeHttpHead(var R: THttpHead);
procedure RunHttpHeaders(const Url: string; Emit: TEmitProc);

function PublicIp(out Ip, Err: string): Boolean;
procedure RunPublicIp(Emit: TEmitProc);

{ Query: IPv4 / IPv6 / tên miền / ASxxxx }
procedure RunWhois(const Query: string; Emit: TEmitProc);
{ phân tích JSON RDAP thành các dòng "Nhãn: giá trị" (tách riêng để kiểm thử) }
function RdapSummary(const Json: string): TStringList;
{ tên người / tổ chức từ vcardArray của một entity RDAP }
function VcardName(E: TJSONObject): string;
{ chạy curl (thêm -sS, giới hạn thời gian) – 0 khi được }
function Curl(const Args: array of string; out Output: string; TimeoutMs: Integer = 20000): Integer;

implementation

uses
  StrUtils, Math, jsonparser, tnk_sys, tnk_i18n, tnk_net, tnk_model;

function Curl(const Args: array of string; out Output: string; TimeoutMs: Integer): Integer;
var
  c: string;
  a: array of string;
  i: Integer;

  procedure Push(const V: string);
  begin
    SetLength(a, Length(a) + 1);
    a[High(a)] := V;
  end;

begin
  c := CurlExe;
  if c = '' then
  begin
    Output := _('Không tìm thấy curl (Windows 10 trở lên, macOS, Linux đều có sẵn).');
    Exit(-1);
  end;
  a := nil;
  Push('-sS');
  Push('--max-time');
  Push(IntToStr(Max(3, TimeoutMs div 1000)));
  if Store.Settings.Proxy <> '' then
  begin
    Push('--proxy');
    Push(Store.Settings.Proxy);
  end;
  for i := 0 to High(Args) do
    Push(Args[i]);
  Result := RunCapture(c, a, Output, TimeoutMs + 3000);
end;

{ ---------- Tiêu đề HTTP ---------- }

const
  SEC_HEADERS: array[0..5] of string = ('strict-transport-security', 'content-security-policy', 'x-content-type-options',
    'x-frame-options', 'referrer-policy', 'permissions-policy');  {noi18n}

procedure FreeHttpHead(var R: THttpHead);
begin
  FreeAndNil(R.Hops);
  FreeAndNil(R.Headers);
  FreeAndNil(R.Missing);
end;

function HttpHeaders(const Url: string; out R: THttpHead): Boolean;
var
  outp, u, line, loc, lastStatus: string;
  sl: TStringList;
  i, p, code, rc: Integer;
  t0: QWord;
  hasCsp: Boolean;
begin
  R := Default(THttpHead);
  R.Hops := TStringList.Create;
  R.Headers := TStringList.Create;
  R.Missing := TStringList.Create;
  u := Trim(Url);
  if (u <> '') and not AnsiStartsText('http://', u) and not AnsiStartsText('https://', u) then
    u := 'https://' + u;
  if (u = '') or (Pos(' ', u) > 0) or (Pos('"', u) > 0) then
  begin
    R.Err := _('Địa chỉ không hợp lệ.');
    Exit(False);
  end;
  t0 := GetTickCount64;
  // -D - : in tiêu đề mọi chặng; -o null: bỏ nội dung; -L theo chuyển hướng (tối đa 8)
  rc := Curl(['-L', '--max-redirs', '8', '-D', '-', '-o', {$IFDEF WINDOWS}'NUL'{$ELSE}'/dev/null'{$ENDIF},
    '-A', 'tNetKit', u], outp);
  R.TimeMs := GetTickCount64 - t0;
  if (rc <> 0) and (Pos('HTTP/', outp) = 0) then
  begin
    R.Err := Trim(outp);
    if R.Err = '' then
      R.Err := 'curl ' + IntToStr(rc);
    Exit(False);
  end;
  sl := TStringList.Create;
  try
    sl.Text := StringReplace(outp, #13, '', [rfReplaceAll]);
    lastStatus := '';
    loc := '';
    for i := 0 to sl.Count - 1 do
    begin
      line := Trim(sl[i]);
      if AnsiStartsText('HTTP/', line) then
      begin
        if lastStatus <> '' then
          R.Hops.Add(lastStatus + IfThen(loc <> '', ' → ' + loc, ''));
        p := Pos(' ', line);
        code := StrToIntDef(Copy(line, p + 1, 3), 0);
        R.Status := code;
        lastStatus := Copy(line, p + 1, MaxInt);
        loc := '';
        R.Headers.Clear;
      end
      else if (line <> '') and (Pos(':', line) > 1) then
      begin
        R.Headers.Add(line);
        if AnsiStartsText('location:', line) then
          loc := Trim(Copy(line, 10, MaxInt));
      end;
    end;
  finally
    sl.Free;
  end;
  if R.Status = 0 then
  begin
    R.Err := _('Không đọc được trả lời HTTP.');
    Exit(False);
  end;
  hasCsp := False;
  for i := 0 to High(SEC_HEADERS) do
  begin
    code := -1;
    for p := 0 to R.Headers.Count - 1 do
      if AnsiStartsText(SEC_HEADERS[i] + ':', R.Headers[p]) then
        code := p;
    if (i = 1) and (code >= 0) then
      hasCsp := True;
    // x-frame-options thay được bằng CSP frame-ancestors; HSTS chỉ có ý nghĩa với https
    if code < 0 then
      if not ((i = 3) and hasCsp) and not ((i = 0) and AnsiStartsText('http://', u) and (R.Hops.Count = 0)) then
        R.Missing.Add(SEC_HEADERS[i]);
  end;
  R.Ok := True;
  Result := True;
end;

procedure RunHttpHeaders(const Url: string; Emit: TEmitProc);
var
  r: THttpHead;
  i: Integer;
begin
  if not HttpHeaders(Url, r) then
  begin
    Emit(_('Lỗi: ') + r.Err);
    FreeHttpHead(r);
    Exit;
  end;
  try
    for i := 0 to r.Hops.Count - 1 do
      Emit(_('Chuyển hướng') + ': ' + r.Hops[i]);
    Emit(Format(_('Trạng thái %d · %d ms'), [r.Status, r.TimeMs]));
    Emit('');
    for i := 0 to r.Headers.Count - 1 do
      Emit('  ' + r.Headers[i]);
    Emit('');
    if r.Missing.Count = 0 then
      Emit(_('Đủ các tiêu đề bảo mật thường dùng.'))
    else
      Emit(_('Thiếu tiêu đề bảo mật: ') + StringReplace(Trim(r.Missing.Text), LineEnding, ', ', [rfReplaceAll]));
  finally
    FreeHttpHead(r);
  end;
end;

{ ---------- IP công cộng ---------- }

function PublicIp(out Ip, Err: string): Boolean;
const
  SRC: array[0..1] of string = ('https://api.ipify.org', 'https://icanhazip.com');  {noi18n}
var
  i: Integer;
  outp: string;
  v: TIPv4;
begin
  Ip := '';
  Err := '';
  for i := 0 to High(SRC) do
  begin
    if Curl([SRC[i]], outp, 8000) = 0 then
    begin
      outp := Trim(outp);
      if StrToIp(outp, v) or ((Pos(':', outp) > 0) and (Length(outp) <= 45)) then
      begin
        Ip := outp;
        Exit(True);
      end;
    end;
    Err := Trim(outp);
  end;
  if Err = '' then
    Err := _('Không có trả lời.');
  Result := False;
end;

procedure RunPublicIp(Emit: TEmitProc);
var
  ip, err: string;
begin
  if PublicIp(ip, err) then
  begin
    Emit(_('IP công cộng') + ': ' + ip);
    Emit(_('Tra WHOIS địa chỉ này để biết nhà mạng.'));
  end
  else
    Emit(_('Lỗi: ') + err);
end;

{ ---------- WHOIS / RDAP ---------- }

function VcardName(E: TJSONObject): string;
var
  v, a, it: TJSONData;
  i: Integer;
begin
  Result := '';
  v := E.Find('vcardArray');
  if (v = nil) or (v.JSONType <> jtArray) or (v.Count < 2) then
    Exit;
  a := TJSONArray(v).Items[1];
  if a.JSONType <> jtArray then
    Exit;
  for i := 0 to a.Count - 1 do
  begin
    it := TJSONArray(a).Items[i];
    if (it.JSONType = jtArray) and (it.Count >= 4) and SameText(TJSONArray(it).Strings[0], 'fn') then
      Exit(TJSONArray(it).Items[3].AsString);
  end;
end;

function RdapSummary(const Json: string): TStringList;
var
  d: TJSONData;
  o, e: TJSONObject;
  a: TJSONArray;
  i, j: Integer;
  roles, names: string;

  procedure Add(const Lbl, V: string);
  begin
    if Trim(V) <> '' then
      Result.Add(Lbl + ': ' + Trim(V));
  end;

begin
  Result := TStringList.Create;
  try
    d := GetJSON(Json);
  except
    Result.Add(_('Không đọc được trả lời RDAP.'));
    Exit;
  end;
  try
    if d.JSONType <> jtObject then
      Exit;
    o := TJSONObject(d);
    if o.Find('errorCode') <> nil then
    begin
      Add(_('Lỗi'), o.Get('errorCode', 0).ToString + ' ' + o.Get('title', ''));
      Exit;
    end;
    Add(_('Tên miền'), o.Get('ldhName', ''));
    Add(_('Tên'), o.Get('name', ''));
    Add('Handle', o.Get('handle', ''));  {noi18n}
    if o.Find('startAddress') <> nil then
      Add(_('Dải'), o.Get('startAddress', '') + ' – ' + o.Get('endAddress', ''));
    Add(_('Loại'), o.Get('type', ''));
    Add(_('Quốc gia'), o.Get('country', ''));
    if o.Find('status', a) then
    begin
      names := '';
      for i := 0 to a.Count - 1 do
        names := names + IfThen(names <> '', ', ', '') + a.Strings[i];
      Add(_('Trạng thái'), names);
    end;
    if o.Find('events', a) then
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          e := a.Objects[i];
          Add(_('Sự kiện') + ' ' + e.Get('eventAction', ''), Copy(e.Get('eventDate', ''), 1, 10));
        end;
    if o.Find('nameservers', a) then
    begin
      names := '';
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
          names := names + IfThen(names <> '', ', ', '') + LowerCase(a.Objects[i].Get('ldhName', ''));
      Add(_('Máy chủ tên'), names);
    end;
    if o.Find('entities', a) then
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          e := a.Objects[i];
          roles := '';
          if e.Find('roles') <> nil then
            for j := 0 to e.Arrays['roles'].Count - 1 do
              roles := roles + IfThen(roles <> '', ', ', '') + e.Arrays['roles'].Strings[j];
          Add(IfThen(roles <> '', roles, _('Liên hệ')), VcardName(e) + IfThen(e.Get('handle', '') <> '',
            ' (' + e.Get('handle', '') + ')', ''));
        end;
    if Result.Count = 0 then
      Result.Add(_('Không có thông tin.'));
  finally
    d.Free;
  end;
end;

procedure RunWhois(const Query: string; Emit: TEmitProc);
var
  q, kind, outp: string;
  v: TIPv4;
  sl: TStringList;
  i: Integer;
begin
  q := Trim(Query);
  if (q = '') or (Pos(' ', q) > 0) then
  begin
    Emit(_('Nhập địa chỉ IP, tên miền hoặc số AS.'));
    Exit;
  end;
  if StrToIp(q, v) or (Pos(':', q) > 0) then
    kind := 'ip'
  else if AnsiStartsText('AS', q) and (StrToIntDef(Copy(q, 3, 12), -1) >= 0) then
  begin
    kind := 'autnum';
    q := Copy(q, 3, 12);
  end
  else
  begin
    kind := 'domain';
    q := LowerCase(q);
    if AnsiStartsText('www.', q) then
      q := Copy(q, 5, MaxInt);
  end;
  for i := 1 to Length(q) do
    if not (q[i] in ['0'..'9', 'a'..'z', 'A'..'Z', '.', ':', '-', #128..#255]) then
    begin
      Emit(_('Nhập địa chỉ IP, tên miền hoặc số AS.'));
      Exit;
    end;
  Emit('RDAP: ' + kind + '/' + q);  {noi18n}
  if Curl(['-L', '-H', 'Accept: application/rdap+json', 'https://rdap.org/' + kind + '/' + q], outp) <> 0 then
  begin
    Emit(_('Lỗi: ') + Trim(outp));
    Exit;
  end;
  sl := RdapSummary(outp);
  try
    for i := 0 to sl.Count - 1 do
      Emit('  ' + sl[i]);
  finally
    sl.Free;
  end;
end;

end.
