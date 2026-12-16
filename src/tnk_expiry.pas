{ tNetKit – hạn dùng (expiry tracking): chứng chỉ TLS (đọc NotAfter khi bắt tay – tnk_tls), tên miền (ngày hết hạn qua
  RDAP – sự kiện "expiration", RFC 9083; tên miền .vn chưa có RDAP công khai → nhập tay), và mục nhập tay (bảo hành
  thiết bị, giấy phép phần mềm, thuê bao Internet / tên miền / hosting…). Lưu `expiry.json`, cảnh báo trước N ngày
  (akExpiry), xuất lịch iCalendar `.ics` (RFC 5545 – mở bằng tVietCalendar, Google Calendar, Outlook). Không LCL. }
unit tnk_expiry;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, DateUtils, fpjson, jsonparser, tnk_watch;

type
  TExpKind = (ekTls, ekDomain, ekManual);

  TExpItem = record
    Id: string;
    Kind: TExpKind;
    Name: string;                // tên gợi nhớ (ghi chú người dùng)
    Target: string;              // TLS: host[:cổng] · tên miền · thủ công: '' hoặc mã tài sản / số hợp đồng
    Category: string;            // thủ công: bảo hành / giấy phép / thuê bao / khác
    Note: string;
    Expires: TDateTime;          // giờ máy; 0 = chưa biết
    Info: string;                // TLS: nơi cấp; tên miền: nhà đăng ký
    Checked: TDateTime;          // lần kiểm tra gần nhất (0 = chưa)
    Err: string;
    Alerted: TDateTime;          // ngày đã gửi cảnh báo gần nhất
  end;
  TExpItems = array of TExpItem;

  TExpBook = class
  public
    Items: TExpItems;
    WarnDays: Integer;
    constructor Create;
    procedure Load(const FN: string);
    procedure Save(const FN: string);
    function IndexOf(const Id: string): Integer;
    function Add(const It: TExpItem): Integer;
    procedure Delete(I: Integer);
    function Count: Integer;
  end;

const
  EXP_DEF_WARN = 30;

function ExpiryFile: string;
function KindName(K: TExpKind): string;
function NewExpId: string;
{ số ngày còn lại (âm = đã hết hạn); MaxInt khi chưa biết }
function DaysLeft(const It: TExpItem): Integer;
{ -1 chưa biết · 0 còn xa · 1 sắp hết hạn (≤ Warn) · 2 gấp (≤ 7 ngày) · 3 đã hết hạn }
function ExpState(const It: TExpItem; Warn: Integer): Integer;
function ExpStateName(St: Integer): string;
{ kiểm tra qua mạng (TLS / RDAP); mục thủ công giữ nguyên. True khi đọc được ngày hết hạn }
function CheckExpItem(var It: TExpItem): Boolean;
{ cảnh báo các mục sắp / đã hết hạn – mỗi mục tối đa 1 lần / ngày ở mốc Warn, 14, 7, 3, 1, 0 ngày và mỗi tuần khi đã quá hạn;
  đánh dấu Alerted trong Book }
function BuildExpiryAlerts(Book: TExpBook): TAlertArray;
{ lịch iCalendar (RFC 5545): mỗi mục một sự kiện cả ngày vào ngày hết hạn + nhắc trước Warn và 7 ngày }
function ExpiryIcs(Book: TExpBook): string;
function ExpiryText(Book: TExpBook): string;
function ExpiryJson(Book: TExpBook): string;
{ đọc chuỗi ngày dd/mm/yyyy, yyyy-mm-dd; 0 nếu sai }
{ một ô nhập "tên miền / địa chỉ" → mục cần theo dõi: TlsTarget = máy[:cổng] (bỏ :443), Domain = tên miền đăng ký
  (VD vpn.congty.com.vn → congty.com.vn; IP → ''). DomainNote: lý do không tạo mục tên miền (VD .vn chưa có RDAP). }
procedure SplitWatchTarget(const Input: string; out TlsTarget, Domain, DomainNote: string);
{ tên miền đăng ký của một tên máy (heuristic: 2 nhãn cuối, 3 nhãn khi nhãn áp chót là com / net / org / edu / gov / co / ac…) }
function RegDomainOf(const Host: string): string;
{ đã có mục cùng loại & đối tượng chưa }
function ExpHasTarget(Book: TExpBook; K: TExpKind; const Target: string): Boolean;
function ParseDay(const S: string): TDateTime;
function DayText(D: TDateTime): string;
procedure DemoExpiry(Book: TExpBook);

implementation

uses
  tnk_i18n, tnk_sys, tnk_model, tnk_net, tnk_tls, tnk_webtools;

function ExpiryFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'expiry.json';  {noi18n}
end;

function KindName(K: TExpKind): string;
begin
  case K of
    ekTls: Result := _('Chứng chỉ TLS');
    ekDomain: Result := _('Tên miền');
  else
    Result := _('Nhập tay');
  end;
end;

function NewExpId: string;
var
  g: TGUID;
begin
  CreateGUID(g);
  Result := LowerCase(Copy(StringReplace(GUIDToString(g), '-', '', [rfReplaceAll]), 2, 12));
end;

function DaysLeft(const It: TExpItem): Integer;
begin
  if It.Expires <= 0 then
    Result := MaxInt
  else
    Result := Trunc(It.Expires) - Trunc(Now);
end;

function ExpState(const It: TExpItem; Warn: Integer): Integer;
var
  d: Integer;
begin
  d := DaysLeft(It);
  if d = MaxInt then
    Result := -1
  else if d < 0 then
    Result := 3
  else if d <= 7 then
    Result := 2
  else if d <= Warn then
    Result := 1
  else
    Result := 0;
end;

function ExpStateName(St: Integer): string;
begin
  case St of
    0: Result := _('Còn hạn');
    1: Result := _('Sắp hết hạn');
    2: Result := _('Gấp');
    3: Result := _('Đã hết hạn');
  else
    Result := _('Chưa rõ');
  end;
end;

function RegDomainOf(const Host: string): string;
const
  SLD: array[0..13] of string = ('com', 'net', 'org', 'edu', 'gov', 'co', 'ac', 'info', 'biz', 'name', 'pro', 'int', 'health', 'or');  {noi18n}
var
  parts: TStringArray;
  h: string;
  n, i: Integer;
  ip: Boolean;
begin
  Result := '';
  h := LowerCase(Trim(Host));
  if AnsiStartsText('www.', h) then  {noi18n}
    h := Copy(h, 5, MaxInt);
  if (h = '') or (Pos('.', h) = 0) then
    Exit;
  ip := True;
  for i := 1 to Length(h) do
    if not (h[i] in ['0'..'9', '.']) then
      ip := False;
  if ip or (Pos(':', h) > 0) then
    Exit;
  parts := h.Split(['.']);
  n := Length(parts);
  if n < 2 then
    Exit;
  Result := parts[n - 2] + '.' + parts[n - 1];
  if (n >= 3) and (Length(parts[n - 1]) = 2) then
    for i := 0 to High(SLD) do
      if parts[n - 2] = SLD[i] then
        Exit(parts[n - 3] + '.' + Result);
end;

procedure SplitWatchTarget(const Input: string; out TlsTarget, Domain, DomainNote: string);
var
  t, host, port: string;
  p: Integer;
begin
  TlsTarget := '';
  Domain := '';
  DomainNote := '';
  t := Trim(Input);
  p := Pos('://', t);
  if p > 0 then
    t := Copy(t, p + 3, MaxInt);
  p := Pos('/', t);
  if p > 0 then
    t := Copy(t, 1, p - 1);
  p := Pos('@', t);
  if p > 0 then
    t := Copy(t, p + 1, MaxInt);
  t := LowerCase(t);
  if t = '' then
    Exit;
  host := t;
  port := '';
  p := Pos(':', t);
  if p > 0 then
  begin
    host := Copy(t, 1, p - 1);
    port := Copy(t, p + 1, 5);
  end;
  if (port = '') or (port = '443') then
    TlsTarget := host
  else
    TlsTarget := host + ':' + port;
  Domain := RegDomainOf(host);
  if (Domain <> '') and AnsiEndsText('.vn', Domain) then  {noi18n}
  begin
    DomainNote := Format(_('Tên miền %s: .vn chưa có RDAP công khai – xem ngày hết hạn ở VNNIC rồi thêm mục Nhập tay.'), [Domain]);
    Domain := '';
  end;
end;

function ExpHasTarget(Book: TExpBook; K: TExpKind; const Target: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to Book.Count - 1 do
    if (Book.Items[i].Kind = K) and (SameText(Book.Items[i].Target, Target) or
      SameText(Book.Items[i].Target, Target + ':443') or SameText(Book.Items[i].Target + ':443', Target)) then  {noi18n}
      Exit(True);
  Result := False;
end;

function ParseDay(const S: string): TDateTime;
var
  t: string;
  p: TStringArray;
  y, m, d: Integer;
begin
  Result := 0;
  t := Trim(S);
  if t = '' then
    Exit;
  t := StringReplace(StringReplace(t, '.', '/', [rfReplaceAll]), '-', '/', [rfReplaceAll]);
  p := t.Split(['/']);
  if Length(p) <> 3 then
    Exit;
  if Length(p[0]) = 4 then
  begin
    y := StrToIntDef(p[0], 0);
    m := StrToIntDef(p[1], 0);
    d := StrToIntDef(Copy(p[2], 1, 2), 0);
  end
  else
  begin
    d := StrToIntDef(p[0], 0);
    m := StrToIntDef(p[1], 0);
    y := StrToIntDef(Copy(p[2], 1, 4), 0);
  end;
  if (y < 1990) or (y > 2200) or not IsValidDate(y, m, d) then
    Exit;
  Result := EncodeDate(y, m, d);
end;

function DayText(D: TDateTime): string;
begin
  if D <= 0 then
    Result := '–'
  else
    Result := FormatDateTime('dd"/"mm"/"yyyy', D);  {noi18n}
end;

{ ---------------- sổ hạn dùng ---------------- }

constructor TExpBook.Create;
begin
  inherited Create;
  WarnDays := EXP_DEF_WARN;
end;

function TExpBook.Count: Integer;
begin
  Result := Length(Items);
end;

function TExpBook.IndexOf(const Id: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Items) do
    if Items[i].Id = Id then
      Exit(i);
  Result := -1;
end;

function TExpBook.Add(const It: TExpItem): Integer;
begin
  SetLength(Items, Length(Items) + 1);
  Result := High(Items);
  Items[Result] := It;
  if Items[Result].Id = '' then
    Items[Result].Id := NewExpId;
end;

procedure TExpBook.Delete(I: Integer);
var
  k: Integer;
begin
  if (I < 0) or (I > High(Items)) then
    Exit;
  for k := I to High(Items) - 1 do
    Items[k] := Items[k + 1];
  SetLength(Items, Length(Items) - 1);
end;

function DtIso(D: TDateTime): string;
begin
  if D <= 0 then
    Result := ''
  else
    Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', D);  {noi18n}
end;

function IsoDt(const S: string): TDateTime;
begin
  Result := 0;
  if S = '' then
    Exit;
  if not TryISO8601ToDate(S, Result, False) then
    Result := ParseDay(Copy(S, 1, 10));
end;

procedure TExpBook.Load(const FN: string);
var
  d: TJSONData;
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
  it: TExpItem;
  sl: TStringList;
begin
  Items := nil;
  if not FileExists(FN) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(FN);
      d := GetJSON(sl.Text);
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtObject) then
      Exit;
    o := TJSONObject(d);
    WarnDays := EnsureRange(o.Get('warnDays', EXP_DEF_WARN), 1, 365);  {noi18n}
    if o.Find('items', a) then  {noi18n}
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          e := a.Objects[i];
          it := Default(TExpItem);
          it.Id := e.Get('id', '');  {noi18n}
          case e.Get('kind', '') of  {noi18n}
            'tls': it.Kind := ekTls;  {noi18n}
            'domain': it.Kind := ekDomain;  {noi18n}
          else
            it.Kind := ekManual;
          end;
          it.Name := e.Get('name', '');  {noi18n}
          it.Target := e.Get('target', '');  {noi18n}
          it.Category := e.Get('category', '');  {noi18n}
          it.Note := e.Get('note', '');  {noi18n}
          it.Expires := IsoDt(e.Get('expires', ''));  {noi18n}
          it.Info := e.Get('info', '');  {noi18n}
          it.Checked := IsoDt(e.Get('checked', ''));  {noi18n}
          it.Err := e.Get('error', '');  {noi18n}
          it.Alerted := IsoDt(e.Get('alerted', ''));  {noi18n}
          Add(it);
        end;
  finally
    d.Free;
    sl.Free;
  end;
end;

const
  KIND_KEY: array[TExpKind] of string = ('tls', 'domain', 'manual');  {noi18n}

procedure TExpBook.Save(const FN: string);
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('kind', 'expiry');  {noi18n}
    o.Add('warnDays', WarnDays);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(Items) do
    begin
      e := TJSONObject.Create;
      e.Add('id', Items[i].Id);  {noi18n}
      e.Add('kind', KIND_KEY[Items[i].Kind]);  {noi18n}
      e.Add('name', Items[i].Name);  {noi18n}
      e.Add('target', Items[i].Target);  {noi18n}
      e.Add('category', Items[i].Category);  {noi18n}
      e.Add('note', Items[i].Note);  {noi18n}
      e.Add('expires', DtIso(Items[i].Expires));  {noi18n}
      e.Add('info', Items[i].Info);  {noi18n}
      e.Add('checked', DtIso(Items[i].Checked));  {noi18n}
      e.Add('error', Items[i].Err);  {noi18n}
      e.Add('alerted', DtIso(Items[i].Alerted));  {noi18n}
      a.Add(e);
    end;
    o.Add('items', a);  {noi18n}
    ForceDirectories(ExtractFileDir(FN));
    WriteText(FN, o.FormatJSON);
  finally
    o.Free;
  end;
end;

{ ---------------- kiểm tra qua mạng ---------------- }

function CheckTls(var It: TExpItem): Boolean;
var
  host, t: string;
  port, p: Integer;
  ip: TIPv4;
  r: TTlsInfo;
begin
  Result := False;
  t := Trim(It.Target);
  if AnsiStartsText('https://', t) then  {noi18n}
    t := Copy(t, 9, MaxInt);
  p := Pos('/', t);
  if p > 0 then
    t := Copy(t, 1, p - 1);
  port := 443;
  p := RPos(':', t);
  if p > 0 then
  begin
    port := StrToIntDef(Copy(t, p + 1, 5), 443);
    t := Copy(t, 1, p - 1);
  end;
  host := t;
  if not ResolveHost(host, ip) then
  begin
    It.Err := Format(_('Không phân giải được %s'), [host]);
    Exit;
  end;
  if not TlsProbe(host, ip, port, 8000, r, False) then
  begin
    It.Err := IfThen(r.Err <> '', r.Err, _('Không bắt tay TLS được'));
    Exit;
  end;
  if r.NotAfter <= 0 then
  begin
    It.Err := _('Không đọc được ngày hết hạn của chứng chỉ');
    Exit;
  end;
  It.Expires := UniversalTimeToLocal(r.NotAfter);
  It.Info := IfThen(r.IssuerOrg <> '', r.IssuerOrg, r.Issuer);
  if r.SelfSigned then
    It.Info := It.Info + ' · ' + _('tự ký');
  if not r.HostMatch and not StrToIp(host, ip) then
    It.Info := It.Info + ' · ' + _('tên không khớp chứng chỉ');
  Result := True;
end;

function CheckDomain(var It: TExpItem): Boolean;
var
  q, outp, ev: string;
  d: TJSONData;
  o, e: TJSONObject;
  a, roles: TJSONArray;
  i, j: Integer;
begin
  Result := False;
  q := LowerCase(Trim(It.Target));
  if AnsiStartsText('www.', q) then  {noi18n}
    q := Copy(q, 5, MaxInt);
  if (q = '') or (Pos('.', q) = 0) then
  begin
    It.Err := _('Tên miền không hợp lệ');
    Exit;
  end;
  for i := 1 to Length(q) do
    if not (q[i] in ['0'..'9', 'a'..'z', '.', '-', #128..#255]) then
    begin
      It.Err := _('Tên miền không hợp lệ');
      Exit;
    end;
  if AnsiEndsText('.vn', q) then  {noi18n}
  begin
    It.Err := _('Tên miền .vn chưa có RDAP công khai – xem ngày hết hạn ở VNNIC rồi nhập tay (đổi sang mục Nhập tay).');
    Exit;
  end;
  if Curl(['-L', '-H', 'Accept: application/rdap+json', 'https://rdap.org/domain/' + q], outp) <> 0 then  {noi18n}
  begin
    It.Err := _('Không tra được RDAP: ') + Copy(Trim(outp), 1, 120);
    Exit;
  end;
  try
    d := GetJSON(outp);
  except
    It.Err := _('Không đọc được trả lời RDAP.');
    Exit;
  end;
  try
    if d.JSONType <> jtObject then
      Exit;
    o := TJSONObject(d);
    if o.Find('errorCode') <> nil then  {noi18n}
    begin
      It.Err := 'RDAP ' + o.Get('errorCode', 0).ToString + ' ' + o.Get('title', '');  {noi18n}
      Exit;
    end;
    if o.Find('events', a) then  {noi18n}
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          e := a.Objects[i];
          ev := LowerCase(e.Get('eventAction', ''));  {noi18n}
          if (ev = 'expiration') or (ev = 'registration expiration') then  {noi18n}
            It.Expires := IsoDt(Copy(e.Get('eventDate', ''), 1, 19));  {noi18n}
        end;
    It.Info := '';
    if o.Find('entities', a) then  {noi18n}
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          e := a.Objects[i];
          if e.Find('roles', roles) then  {noi18n}
            for j := 0 to roles.Count - 1 do
              if roles.Strings[j] = 'registrar' then  {noi18n}
                It.Info := VcardName(e);
        end;
    if It.Expires <= 0 then
    begin
      It.Err := _('RDAP không ghi ngày hết hạn – nhập tay.');
      Exit;
    end;
    Result := True;
  finally
    d.Free;
  end;
end;

function CheckExpItem(var It: TExpItem): Boolean;
begin
  It.Err := '';
  case It.Kind of
    ekTls: Result := CheckTls(It);
    ekDomain: Result := CheckDomain(It);
  else
    Result := It.Expires > 0;
  end;
  It.Checked := Now;
end;

{ ---------------- cảnh báo, lịch, xuất ---------------- }

function ItemTitle(const It: TExpItem): string;
begin
  Result := It.Name;
  if Result = '' then
    Result := It.Target;
  if Result = '' then
    Result := KindName(It.Kind);
end;

function BuildExpiryAlerts(Book: TExpBook): TAlertArray;
var
  i, d: Integer;
  due: Boolean;
begin
  Result := nil;
  for i := 0 to High(Book.Items) do
  begin
    d := DaysLeft(Book.Items[i]);
    if (d = MaxInt) or (d > Book.WarnDays) then
      Continue;
    if Trunc(Book.Items[i].Alerted) = Trunc(Now) then
      Continue;
    if d < 0 then
      due := (Book.Items[i].Alerted = 0) or (Trunc(Now) - Trunc(Book.Items[i].Alerted) >= 7)
    else
      due := (Book.Items[i].Alerted = 0) or (d = Book.WarnDays) or (d = 14) or (d = 7) or (d <= 3);
    if not due then
      Continue;
    if d < 0 then
      AddAlert(Result, akExpiry, 2, 'exp:' + Book.Items[i].Id, '', Format(_('Đã hết hạn: %s'), [ItemTitle(Book.Items[i])]),  {noi18n}
        Format(_('%s – hết hạn ngày %s (%d ngày trước).'), [KindName(Book.Items[i].Kind), DayText(Book.Items[i].Expires), -d]))
    else
      AddAlert(Result, akExpiry, IfThen(d <= 7, 2, 1), 'exp:' + Book.Items[i].Id, '',  {noi18n}
        Format(_('Còn %d ngày: %s'), [d, ItemTitle(Book.Items[i])]),
        Format(_('%s – hết hạn ngày %s.'), [KindName(Book.Items[i].Kind), DayText(Book.Items[i].Expires)]) +
        IfThen(Book.Items[i].Target <> '', ' ' + Book.Items[i].Target, ''));
    Book.Items[i].Alerted := Now;
  end;
end;

{ thoát chữ theo RFC 5545 §3.3.11 }
function IcsEsc(const S: string): string;
begin
  Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, ';', '\;', [rfReplaceAll]);
  Result := StringReplace(Result, ',', '\,', [rfReplaceAll]);
  Result := StringReplace(Result, #13#10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
end;

{ gập dòng > 75 byte (RFC 5545 §3.1) – không cắt giữa ký tự UTF-8 }
function IcsFold(const L: string): string;
var
  i, n: Integer;
begin
  Result := '';
  n := 0;
  i := 1;
  while i <= Length(L) do
  begin
    if (n >= 73) and ((Ord(L[i]) and $C0) <> $80) then
    begin
      Result := Result + #13#10' ';
      n := 1;
    end;
    Result := Result + L[i];
    Inc(n);
    Inc(i);
  end;
  Result := Result + #13#10;
end;

function ExpiryIcs(Book: TExpBook): string;
var
  i: Integer;
  it: TExpItem;
  stamp, desc: string;
begin
  stamp := FormatDateTime('yyyymmdd"T"hhnnss"Z"', LocalTimeToUniversal(Now));  {noi18n}
  Result := IcsFold('BEGIN:VCALENDAR') + IcsFold('VERSION:2.0') + IcsFold('PRODID:-//tinsoftware//tNetKit//VI') +  {noi18n}
    IcsFold('CALSCALE:GREGORIAN') + IcsFold('X-WR-CALNAME:' + IcsEsc(_('Hạn dùng – tNetKit')));  {noi18n}
  for i := 0 to High(Book.Items) do
  begin
    it := Book.Items[i];
    if it.Expires <= 0 then
      Continue;
    desc := KindName(it.Kind) + IfThen(it.Target <> '', ': ' + it.Target, '') +
      IfThen(it.Info <> '', ' · ' + it.Info, '') + IfThen(it.Note <> '', LineEnding + it.Note, '');
    Result := Result + IcsFold('BEGIN:VEVENT') + IcsFold('UID:' + it.Id + '@tnetkit.tinsoftware.net') +  {noi18n}
      IcsFold('DTSTAMP:' + stamp) +  {noi18n}
      IcsFold('DTSTART;VALUE=DATE:' + FormatDateTime('yyyymmdd', it.Expires)) +  {noi18n}
      IcsFold('DTEND;VALUE=DATE:' + FormatDateTime('yyyymmdd', it.Expires + 1)) +  {noi18n}
      IcsFold('SUMMARY:' + IcsEsc(Format(_('Hết hạn: %s'), [ItemTitle(it)]))) +  {noi18n}
      IcsFold('DESCRIPTION:' + IcsEsc(desc)) + IcsFold('TRANSP:TRANSPARENT') +  {noi18n}
      IcsFold('BEGIN:VALARM') + IcsFold('ACTION:DISPLAY') + IcsFold('DESCRIPTION:' + IcsEsc(ItemTitle(it))) +  {noi18n}
      IcsFold('TRIGGER:-P' + IntToStr(Book.WarnDays) + 'D') + IcsFold('END:VALARM') +  {noi18n}
      IcsFold('BEGIN:VALARM') + IcsFold('ACTION:DISPLAY') + IcsFold('DESCRIPTION:' + IcsEsc(ItemTitle(it))) +  {noi18n}
      IcsFold('TRIGGER:-P7D') + IcsFold('END:VALARM') + IcsFold('END:VEVENT');  {noi18n}
  end;
  Result := Result + IcsFold('END:VCALENDAR');  {noi18n}
end;

function ExpiryText(Book: TExpBook): string;
var
  i, d: Integer;
  it: TExpItem;
begin
  Result := Format(_('Hạn dùng: %d mục · cảnh báo trước %d ngày'), [Book.Count, Book.WarnDays]) + LineEnding;
  for i := 0 to High(Book.Items) do
  begin
    it := Book.Items[i];
    d := DaysLeft(it);
    Result := Result + LineEnding + Format('  [%s] %s', [ExpStateName(ExpState(it, Book.WarnDays)), ItemTitle(it)]) + LineEnding +  {noi18n}
      '      ' + KindName(it.Kind) + IfThen(it.Target <> '', ' · ' + it.Target, '') +
      IfThen(it.Category <> '', ' · ' + it.Category, '') + LineEnding +
      '      ' + _('hết hạn: ') + DayText(it.Expires) +
      IfThen(d <> MaxInt, ' (' + IfThen(d >= 0, Format(_('còn %d ngày'), [d]), Format(_('quá %d ngày'), [-d])) + ')', '') +
      IfThen(it.Info <> '', ' · ' + it.Info, '') + LineEnding;
    if it.Err <> '' then
      Result := Result + '      ' + _('lỗi: ') + it.Err + LineEnding;
  end;
end;

function ExpiryJson(Book: TExpBook): string;
var
  a: TJSONArray;
  o: TJSONObject;
  i, d: Integer;
begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(Book.Items) do
    begin
      d := DaysLeft(Book.Items[i]);
      o := TJSONObject.Create;
      o.Add('id', Book.Items[i].Id);  {noi18n}
      o.Add('kind', KIND_KEY[Book.Items[i].Kind]);  {noi18n}
      o.Add('name', Book.Items[i].Name);  {noi18n}
      o.Add('target', Book.Items[i].Target);  {noi18n}
      o.Add('category', Book.Items[i].Category);  {noi18n}
      o.Add('expires', Copy(DtIso(Book.Items[i].Expires), 1, 10));  {noi18n}
      if d = MaxInt then
        o.Add('daysLeft', TJSONNull.Create)  {noi18n}
      else
        o.Add('daysLeft', d);  {noi18n}
      o.Add('state', ExpState(Book.Items[i], Book.WarnDays));  {noi18n}
      o.Add('info', Book.Items[i].Info);  {noi18n}
      o.Add('error', Book.Items[i].Err);  {noi18n}
      a.Add(o);
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

procedure DemoExpiry(Book: TExpBook);

  procedure Add(K: TExpKind; const Nm, Tg, Cat, Inf: string; Days: Integer);
  var
    it: TExpItem;
  begin
    it := Default(TExpItem);
    it.Kind := K;
    it.Name := Nm;
    it.Target := Tg;
    it.Category := Cat;
    it.Info := Inf;
    it.Expires := Trunc(Now) + Days;
    it.Checked := Now - 0.2;
    Book.Add(it);
  end;

begin
  Book.Items := nil;
  Add(ekTls, 'Cổng VPN', 'vpn.example.com:443', '', 'Let''s Encrypt', 12);  {noi18n}
  Add(ekTls, 'Web nội bộ', 'intranet.example.com', '', 'Example CA', 162);  {noi18n}
  Add(ekTls, 'NAS', '192.168.1.20:5001', '', 'Synology · tự ký', -3);  {noi18n}
  Add(ekDomain, 'Tên miền công ty', 'example.com', '', 'Example Registrar, Inc.', 74);  {noi18n}
  Add(ekManual, 'Tường lửa – gói bảo mật', 'FW-01', _('Giấy phép'), '', 25);  {noi18n}
  Add(ekManual, 'Switch lõi – bảo hành', 'SN 1234-ABCD', _('Bảo hành'), '', 5);  {noi18n}
  Add(ekManual, 'Đường truyền cáp quang', 'HĐ 2025/118', _('Thuê bao'), '', 210);  {noi18n}
  Add(ekManual, 'Phần mềm diệt virus (50 máy)', '', _('Giấy phép'), '', 41);  {noi18n}
end;

end.
