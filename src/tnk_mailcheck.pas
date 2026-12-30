{ tNetKit – Kiểm tra email tên miền (lõi, không LCL): đọc bản ghi DNS bằng bộ tra sẵn có (tnk_dns) và chấm từng mục
  theo chuẩn công khai, kèm cách sửa / bản ghi gợi ý:
  · MX      – RFC 5321 §5.1 (MX ngầm = A), RFC 7505 (Null MX "0 ."), RFC 2181 §10.3 (MX không được trỏ CNAME),
              MX là địa chỉ IP = sai chuẩn (RFC 1035 §3.3.9 – MX phải là tên miền).
  · SPF     – RFC 7208: đúng một bản ghi v=spf1 (§4.5), cú pháp, tối đa 10 lần tra DNS gồm include lồng nhau (§4.6.4),
              tối đa 2 lần tra "rỗng" – void lookup (§4.6.4), +all / ?all / thiếu all, ptr không khuyến nghị (§5.5),
              bản ghi nên dưới 450 byte (§3.4).
  · DKIM    – RFC 6376 (khoá công khai ở <selector>._domainkey), RFC 8301 §3.2 (RSA < 1024 bit không hợp lệ, nên ≥ 2048).
              Selector không đọc được từ DNS → thử selector người nhập + danh sách phổ biến.
  · DMARC   – RFC 7489: p=none / quarantine / reject, pct, rua / ruf (+ bản ghi cho phép gửi báo cáo sang tên miền khác §7.1),
              sp, căn chỉnh adkim / aspf; tên miền con không có thì xét tên miền tổ chức (§6.6.3).
  · MTA-STS – RFC 8461: TXT _mta-sts (v=STSv1; id=…) + tải chính sách https://mta-sts.<tên miền>/.well-known/mta-sts.txt
              qua curl (chỉ https, không theo chuyển hướng §3.3, ≤ 64 KB), mode / mx / max_age, MX thật khớp chính sách.
  · TLS-RPT – RFC 8460: TXT _smtp._tls (v=TLSRPTv1; rua=…).
  · BIMI    – mức thông tin (default._bimi, cần DMARC quarantine / reject).
  Chỉ tra DNS công khai của tên miền người dùng nhập + một yêu cầu HTTPS tới mta-sts.<tên miền>; không gửi thư, không dò hộp thư. }
unit tnk_mailcheck;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, tnk_types, tnk_dns;

type
  TMailArea = (maMx, maSpf, maDkim, maDmarc, maMtaSts, maTlsRpt, maBimi);

  TMailFinding = record
    Area: TMailArea;
    Level: Integer;            // 0 tốt · 1 thông tin · 2 nên sửa · 3 lỗi
    Title: string;
    Detail: string;
    Fix: string;               // cách sửa / bản ghi gợi ý ('' = không cần)
  end;
  TMailFindings = array of TMailFinding;

  TDkimKey = record
    Selector: string;
    Rec: string;
    KeyType: string;           // rsa / ed25519
    Bits: Integer;             // 0 = không đọc được / thu hồi
  end;

  TMailCheck = record
    Domain: string;
    Server: string;            // máy chủ DNS đã dùng
    Ok: Boolean;               // tra được (tên miền tồn tại)
    Err: string;
    NullMx: Boolean;           // tên miền tuyên bố không nhận thư
    Mx: TStringArray;          // "ưu tiên tên"
    Spf: string;
    SpfLookups, SpfVoid: Integer;
    Dkim: array of TDkimKey;
    DkimTried: Integer;
    Dmarc: string;
    DmarcFrom: string;         // tên miền nơi đọc DMARC (tên miền tổ chức khi kế thừa)
    MtaStsTxt, MtaStsPolicy, MtaStsMode: string;
    TlsRpt: string;
    Bimi: string;
    Findings: TMailFindings;
    AreaScore: array[TMailArea] of Integer;   // -1 = không áp dụng
    Score: Integer;            // 0–100
    Grade: string;             // A–F
  end;

const
  { selector DKIM hay gặp (Google Workspace, Microsoft 365, cPanel, Mailchimp, Zoho, Fastmail, Proton, Amazon SES…) }
  DKIM_SELECTORS: array[0..19] of string = ('google', 'selector1', 'selector2', 'default', 'k1', 'k2', 'k3', 'mail',  {noi18n}
    'dkim', 's1', 's2', 'smtp', 'mx', 'zoho', 'zmail', 'protonmail', 'fm1', 'fm2', 'mandrill', 'mxvault');  {noi18n}
  SPF_MAX_LOOKUPS = 10;       // RFC 7208 §4.6.4
  SPF_MAX_VOID = 2;           // RFC 7208 §4.6.4
  DKIM_MIN_BITS = 1024;       // RFC 8301 §3.2
  DKIM_GOOD_BITS = 2048;      // RFC 8301 §3.2 (SHOULD)

function MailAreaName(A: TMailArea): string;
function MailLevelName(L: Integer): string;
{ tên miền từ chữ bất kỳ: địa chỉ email (lấy phần sau @), URL, "mailto:"; '' nếu không hợp lệ }
function MailDomainOf(const S: string): string;
{ kiểm tra đủ các mục; Server '' = DNS của hệ thống (có thể "ip:cổng"); DkimSel = selector người nhập (có thể nhiều, dấu phẩy) }
function MailCheck(const Domain, DkimSel, Server: string): TMailCheck;
function MailText(const C: TMailCheck): string;
function MailJson(const C: TMailCheck): string;
{ mức nặng nhất (0–3) }
function MailWorst(const C: TMailCheck): Integer;
{ ---- phần tách riêng để kiểm thử ---- }
{ số bit khoá RSA từ p= (base64 của SubjectPublicKeyInfo hoặc RSAPublicKey); 0 nếu không đọc được }
function DkimRsaBits(const B64: string): Integer;
{ thẻ "a=b; c=d" → Names=Values (tên viết thường) }
function MailTags(const Rec: string): TStringList;
{ khớp tên MX với mẫu trong chính sách MTA-STS ("*.example.com" khớp đúng một nhãn – RFC 8461 §4.1) }
function MtaStsMatch(const Pattern, Host: string): Boolean;
{ bản mẫu TNK_DEMO }
function DemoMailCheck: TMailCheck;

implementation

uses
  base64, tnk_i18n, tnk_net, tnk_webtools;

function MailAreaName(A: TMailArea): string;
begin
  case A of
    maMx: Result := 'MX';  {noi18n}
    maSpf: Result := 'SPF';  {noi18n}
    maDkim: Result := 'DKIM';  {noi18n}
    maDmarc: Result := 'DMARC';  {noi18n}
    maMtaSts: Result := 'MTA-STS';  {noi18n}
    maTlsRpt: Result := 'TLS-RPT';  {noi18n}
  else
    Result := 'BIMI';  {noi18n}
  end;
end;

function MailLevelName(L: Integer): string;
begin
  case L of
    0: Result := _('Tốt');
    1: Result := _('Thông tin');
    2: Result := _('Nên sửa');
  else
    Result := _('Lỗi');
  end;
end;

function MailDomainOf(const S: string): string;
var
  t: string;
  p, i: Integer;
begin
  t := Trim(S);
  if AnsiStartsText('mailto:', t) then
    Delete(t, 1, 7);
  p := Pos('://', t);
  if p > 0 then
    Delete(t, 1, p + 2);
  p := Pos('/', t);
  if p > 0 then
    t := Copy(t, 1, p - 1);
  p := Pos('?', t);
  if p > 0 then
    t := Copy(t, 1, p - 1);
  p := RPos('@', t);
  if p > 0 then
    Delete(t, 1, p);
  p := Pos(':', t);
  if p > 0 then
    t := Copy(t, 1, p - 1);
  t := LowerCase(Trim(t));
  while (t <> '') and (t[Length(t)] = '.') do
    SetLength(t, Length(t) - 1);
  Result := '';
  if (t = '') or (Length(t) > 253) or (Pos('.', t) = 0) or IsIpText(t) then
    Exit;
  for i := 1 to Length(t) do
    if not (t[i] in ['a'..'z', '0'..'9', '-', '.', '_']) then
      Exit;
  if (Pos('..', t) > 0) or (t[1] = '.') or (t[1] = '-') then
    Exit;
  Result := t;
end;

{ ---------------------------------------------------------------- DNS }

type
  { kết quả một câu hỏi: 0 có trả lời · 1 không có bản ghi (NOERROR rỗng) · 2 NXDOMAIN · 3 lỗi (hết giờ, SERVFAIL…) }
  TQRes = record
    St: Integer;
    Recs: TDnsRecords;     // chỉ bản ghi đúng loại đã hỏi
    Alias: string;         // tên gặp CNAME (khi tên hỏi là bí danh)
    Err: string;
  end;

  TResolver = class
    Server: string;
    Port: Word;
    Cache: TStringList;
    Count: Integer;
    constructor Create(const AServer: string);
    destructor Destroy; override;
    function Q(const Name: string; T: Word): TQRes;
    function Txt(const Name: string; out St: Integer): TStringArray;
  end;

  PQRes = ^TQRes;

constructor TResolver.Create(const AServer: string);
var
  sv: TStringArray;
  p: Integer;
begin
  Cache := TStringList.Create;
  Cache.Sorted := True;
  Server := Trim(AServer);
  Port := 53;
  p := Pos(':', Server);
  if p > 0 then
  begin
    Port := StrToIntDef(Copy(Server, p + 1, 6), 53);
    Server := Copy(Server, 1, p - 1);
  end;
  if Server = '' then
  begin
    sv := SystemDnsServers;
    if Length(sv) > 0 then
      Server := sv[0];
  end;
end;

destructor TResolver.Destroy;
var
  i: Integer;
begin
  for i := 0 to Cache.Count - 1 do
    Dispose(PQRes(Cache.Objects[i]));
  Cache.Free;
  inherited Destroy;
end;

function TResolver.Q(const Name: string; T: Word): TQRes;
var
  k, i: Integer;
  all: TDnsRecords;
  err: string;
  p: PQRes;
begin
  k := Cache.IndexOf(IntToStr(T) + '|' + LowerCase(Name));
  if k >= 0 then
    Exit(PQRes(Cache.Objects[k])^);
  Result := Default(TQRes);
  Inc(Count);
  if Server = '' then
  begin
    Result.St := 3;
    Result.Err := _('Máy này chưa có máy chủ DNS.');
  end
  else if not DnsQuery(Name, T, Server, 3000, all, err, Port) then
  begin
    Result.St := 3;
    Result.Err := err;
  end
  else if err <> '' then
    Result.St := 2      // NXDOMAIN
  else
  begin
    for i := 0 to High(all) do
      if all[i].RType = T then
      begin
        SetLength(Result.Recs, Length(Result.Recs) + 1);
        Result.Recs[High(Result.Recs)] := all[i];
      end
      else if (all[i].RType = DNS_CNAME) and SameText(all[i].Name, Name) then
        Result.Alias := all[i].Data;
    if Length(Result.Recs) = 0 then
      Result.St := 1;
  end;
  New(p);
  p^ := Result;
  Cache.AddObject(IntToStr(T) + '|' + LowerCase(Name), TObject(p));
end;

function TResolver.Txt(const Name: string; out St: Integer): TStringArray;
var
  r: TQRes;
  i: Integer;
begin
  r := Q(Name, DNS_TXT);
  St := r.St;
  SetLength(Result, Length(r.Recs));
  for i := 0 to High(r.Recs) do
    Result[i] := r.Recs[i].Data;
end;

{ ---------------------------------------------------------------- tiện ích }

function MailTags(const Rec: string): TStringList;
var
  i, p: Integer;
  parts: TStringArray;
  k, v: string;
begin
  Result := TStringList.Create;
  parts := Rec.Split([';']);
  for i := 0 to High(parts) do
  begin
    p := Pos('=', parts[i]);
    if p = 0 then
      Continue;
    k := LowerCase(Trim(Copy(parts[i], 1, p - 1)));
    v := Trim(Copy(parts[i], p + 1, MaxInt));
    // RFC 6376 §3.6.1: khoảng trắng trong p= bỏ qua
    if k = 'p' then  {noi18n}
      v := DelSpace(v);
    if (k <> '') and (Result.IndexOfName(k) < 0) then
      Result.Add(k + '=' + v);
  end;
end;

function StartsTag(const Rec, Tag: string): Boolean;
var
  t: string;
begin
  t := LowerCase(DelSpace(Rec));
  Result := AnsiStartsStr(LowerCase(Tag), t) and ((Length(t) = Length(Tag)) or (t[Length(Tag) + 1] = ';'));
end;

{ ---- ASN.1 DER tối thiểu để đọc mô-đun RSA ---- }
function DerLen(const D: RawByteString; var P: Integer; out L: Integer): Boolean;
var
  n, i: Integer;
begin
  Result := False;
  if P > Length(D) then
    Exit;
  L := Ord(D[P]);
  Inc(P);
  if L and $80 <> 0 then
  begin
    n := L and $7F;
    if (n = 0) or (n > 3) or (P + n - 1 > Length(D)) then
      Exit;
    L := 0;
    for i := 1 to n do
    begin
      L := (L shl 8) or Ord(D[P]);
      Inc(P);
    end;
  end;
  Result := P + L - 1 <= Length(D);
end;

{ tìm INTEGER lớn đầu tiên (mô-đun n) trong khoảng [P, E] }
function FindModulus(const D: RawByteString; P, E, Depth: Integer): Integer;
var
  tag, l, st, i, lead, b: Integer;
begin
  Result := 0;
  while (P <= E) and (Depth < 6) do
  begin
    tag := Ord(D[P]);
    Inc(P);
    if not DerLen(D, P, l) then
      Exit;
    st := P;
    case tag of
      $30:
        begin
          Result := FindModulus(D, st, st + l - 1, Depth + 1);
          if Result > 0 then
            Exit;
        end;
      $03:
        begin
          // BIT STRING: byte đầu = số bit thừa
          Result := FindModulus(D, st + 1, st + l - 1, Depth + 1);
          if Result > 0 then
            Exit;
        end;
      $02:
        if l > 32 then
        begin
          i := st;
          while (i < st + l - 1) and (Ord(D[i]) = 0) do
            Inc(i);
          lead := Ord(D[i]);
          b := 0;
          while lead > 0 do
          begin
            Inc(b);
            lead := lead shr 1;
          end;
          Exit((st + l - 1 - i) * 8 + b);
        end;
    end;
    P := st + l;
  end;
end;

function DkimRsaBits(const B64: string): Integer;
var
  d: RawByteString;
begin
  Result := 0;
  if B64 = '' then
    Exit;
  try
    d := DecodeStringBase64(B64, True);
  except
    Exit;
  end;
  if Length(d) < 40 then
    Exit;
  Result := FindModulus(d, 1, Length(d), 0);
end;

function MtaStsMatch(const Pattern, Host: string): Boolean;
var
  p, h: string;
  k: Integer;
begin
  p := LowerCase(Trim(Pattern));
  h := LowerCase(Trim(Host));
  while (h <> '') and (h[Length(h)] = '.') do
    SetLength(h, Length(h) - 1);
  if AnsiStartsStr('*.', p) then
  begin
    k := Pos('.', h);
    Result := (k > 1) and SameText(Copy(h, k + 1, MaxInt), Copy(p, 3, MaxInt));
  end
  else
    Result := p = h;
end;

{ ---------------------------------------------------------------- chấm điểm }

procedure Add(var C: TMailCheck; A: TMailArea; Lv: Integer; const Title, Detail: string; const Fix: string = '');
begin
  SetLength(C.Findings, Length(C.Findings) + 1);
  C.Findings[High(C.Findings)].Area := A;
  C.Findings[High(C.Findings)].Level := Lv;
  C.Findings[High(C.Findings)].Title := Title;
  C.Findings[High(C.Findings)].Detail := Detail;
  C.Findings[High(C.Findings)].Fix := Fix;
end;

function HostOk(Rv: TResolver; const Host: string; out Alias: string; out St: Integer): Boolean;
var
  r: TQRes;
begin
  r := Rv.Q(Host, DNS_A);
  Alias := r.Alias;
  St := r.St;
  if r.St = 0 then
    Exit(True);
  r := Rv.Q(Host, DNS_AAAA);
  if Alias = '' then
    Alias := r.Alias;
  if r.St = 0 then
    St := 0;
  Result := r.St = 0;
end;

procedure CheckMx(Rv: TResolver; var C: TMailCheck);
var
  r: TQRes;
  i, st: Integer;
  host, alias, list: string;
  sp: TStringArray;
begin
  r := Rv.Q(C.Domain, DNS_MX);
  if r.St = 3 then
  begin
    Add(C, maMx, 3, _('Không tra được MX'), r.Err, '');
    Exit;
  end;
  if r.St = 1 then
  begin
    // RFC 5321 §5.1: không có MX thì máy gửi dùng bản ghi A / AAAA của tên miền (MX ngầm)
    if HostOk(Rv, C.Domain, alias, st) then
      Add(C, maMx, 2, _('Không có bản ghi MX – thư đi theo bản ghi A (MX ngầm)'),
        _('RFC 5321 §5.1: máy gửi thử giao thư tới địa chỉ A / AAAA của tên miền. Nên khai báo MX rõ ràng.'),
        Format('%s.  MX  10  mail.%s.', [C.Domain, C.Domain]))  {noi18n}
    else
      Add(C, maMx, 2, _('Tên miền không nhận thư (không có MX, không có A)'),
        _('Nếu tên miền không dùng email, nên công bố Null MX (RFC 7505) và SPF "-all" để kẻ gian không giả mạo.'),
        Format('%s.  MX  0  .', [C.Domain]) + LineEnding + Format('%s.  TXT  "v=spf1 -all"', [C.Domain]));  {noi18n}
    Exit;
  end;
  for i := 0 to High(r.Recs) do
  begin
    SetLength(C.Mx, Length(C.Mx) + 1);
    C.Mx[High(C.Mx)] := r.Recs[i].Data;
  end;
  // Null MX: đúng một bản ghi "0 ."
  if (Length(r.Recs) = 1) and ((Trim(r.Recs[0].Data) = '0 .') or (Trim(r.Recs[0].Data) = '0 ')) then
  begin
    C.NullMx := True;
    Add(C, maMx, 0, _('Null MX – tên miền tuyên bố không nhận thư (RFC 7505)'),
      _('Đúng chuẩn cho tên miền không dùng email. Nên có thêm SPF "v=spf1 -all" và DMARC p=reject.'));
    Exit;
  end;
  list := '';
  for i := 0 to High(r.Recs) do
  begin
    sp := r.Recs[i].Data.Split([' ']);
    if Length(sp) >= 2 then
      list := list + IfThen(list <> '', ', ', '') + Format('%s (%s)', [sp[1].TrimRight(['.']), sp[0]]);
  end;
  Add(C, maMx, 0, Format(_('%d máy chủ nhận thư'), [Length(r.Recs)]), list);
  for i := 0 to High(r.Recs) do
  begin
    sp := r.Recs[i].Data.Split([' ']);
    if Length(sp) < 2 then
      Continue;
    host := sp[1];
    while (host <> '') and (host[Length(host)] = '.') do
      SetLength(host, Length(host) - 1);
    if (host = '') then
      Add(C, maMx, 3, _('MX rỗng lẫn với MX khác'), _('"0 ." chỉ dùng khi đó là bản ghi MX duy nhất (RFC 7505 §3).'))
    else if IsIpText(host) then
      Add(C, maMx, 3, Format(_('MX là địa chỉ IP: %s'), [host]),
        _('Sai chuẩn: MX phải là tên máy (RFC 1035 §3.3.9, RFC 5321 §5.1) – nhiều máy gửi sẽ không giao được thư.'),
        Format(_('Tạo bản ghi A mail.%0:s → %1:s rồi đặt MX 10 mail.%0:s.'), [C.Domain, host]))
    else if i < 10 then
    begin
      if not HostOk(Rv, host, alias, st) then
        Add(C, maMx, 3, Format(_('MX %s không có địa chỉ IP'), [host]),
          _('Máy chủ thư trong MX không phân giải được (không có A / AAAA) – thư gửi tới sẽ lỗi.'),
          _('Sửa tên MX cho đúng hoặc thêm bản ghi A cho máy chủ thư.'))
      else if alias <> '' then
        Add(C, maMx, 2, Format(_('MX %s trỏ vào CNAME'), [host]),
          Format(_('RFC 2181 §10.3: tên trong MX không được là bí danh (CNAME → %s). Đa số máy gửi vẫn giao được nhưng không đảm bảo.'), [alias]),
          Format(_('Đặt MX trỏ thẳng tới %s.'), [alias]));
    end;
  end;
  if Length(r.Recs) = 1 then
    Add(C, maMx, 1, _('Chỉ có một MX'), _('Không có máy chủ dự phòng – nếu máy chủ thư hỏng, máy gửi sẽ thử lại trong nhiều giờ (không mất thư ngay).'));
end;

type
  TSpfCtx = record
    Lookups, Void, Depth: Integer;
    Seen: string;
    Errors, Warns: TStringList;
  end;

function SpfOf(const Recs: TStringArray; out N: Integer): string;
var
  i: Integer;
begin
  Result := '';
  N := 0;
  for i := 0 to High(Recs) do
    if AnsiStartsText('v=spf1', Trim(Recs[i])) and ((Length(Trim(Recs[i])) = 6) or (Trim(Recs[i])[7] = ' ')) then  {noi18n}
    begin
      Inc(N);
      if Result = '' then
        Result := Trim(Recs[i]);
    end;
end;

function ValidCidr(const S: string; V6: Boolean): Boolean;
var
  a, m: string;
  ip: TIPv4;
  p, n: Integer;
begin
  p := Pos('/', S);
  if p > 0 then
  begin
    a := Copy(S, 1, p - 1);
    m := Copy(S, p + 1, 4);
    n := StrToIntDef(m, -1);
    if (n < 0) or (n > IfThen(V6, 128, 32)) then
      Exit(False);
  end
  else
    a := S;
  if V6 then
    Result := (Pos(':', a) > 0) and (Length(a) >= 2)
  else
    Result := StrToIp(a, ip);
end;

procedure SpfWalk(Rv: TResolver; const Dom, Rec: string; var X: TSpfCtx; Top: Boolean; var Allq: string);
var
  terms: TStringArray;
  i, st, n, p: Integer;
  t, q, mech, arg, sub, redirect: string;
  recs: TStringArray;
  r: TQRes;
  afterAll: Boolean;

  function Target: string;
  begin
    if arg = '' then
      Result := Dom
    else
      Result := arg;
    p := Pos('/', Result);
    if p > 0 then
      Result := Copy(Result, 1, p - 1);
  end;

  procedure Lookup(T: Word);
  begin
    r := Default(TQRes);
    Inc(X.Lookups);
    if Pos('%', Target) > 0 then
      Exit;   // macro – không mở rộng được khi không có thư thật
    r := Rv.Q(Target, T);
    if r.St in [1, 2] then
    begin
      Inc(X.Void);
      X.Warns.Add(Format(_('%s: "%s" không có bản ghi (void lookup)'), [mech, Target]));
    end;
  end;

begin
  terms := Rec.Split([' '], TStringSplitOptions.ExcludeEmpty);
  redirect := '';
  afterAll := False;
  for i := 1 to High(terms) do
  begin
    t := terms[i];
    if afterAll then
    begin
      X.Warns.Add(Format(_('"%s" đứng sau "all" – bị bỏ qua (RFC 7208 §5.1)'), [t]));
      Continue;
    end;
    q := '+';
    if t[1] in ['+', '-', '~', '?'] then
    begin
      q := t[1];
      Delete(t, 1, 1);
    end;
    p := Pos('=', t);
    if (p > 0) and ((Pos(':', t) = 0) or (p < Pos(':', t))) then
    begin
      // modifier
      mech := LowerCase(Copy(t, 1, p - 1));
      arg := Copy(t, p + 1, MaxInt);
      if mech = 'redirect' then  {noi18n}
        redirect := arg
      else if mech <> 'exp' then  {noi18n}
        ; // modifier lạ: bỏ qua theo RFC 7208 §6
      Continue;
    end;
    p := Pos(':', t);
    if p > 0 then
    begin
      mech := LowerCase(Copy(t, 1, p - 1));
      arg := Copy(t, p + 1, MaxInt);
    end
    else
    begin
      sub := t;
      p := Pos('/', sub);
      if p > 0 then
        sub := Copy(sub, 1, p - 1);
      mech := LowerCase(sub);
      arg := '';
    end;
    case mech of
      'all':  {noi18n}
        begin
          if Top then
            Allq := q;
          afterAll := True;
        end;
      'include':  {noi18n}
        begin
          Inc(X.Lookups);
          if arg = '' then
          begin
            X.Errors.Add(_('include thiếu tên miền'));
            Continue;
          end;
          if Pos('%', arg) > 0 then
            Continue;
          if Pos('|' + LowerCase(arg) + '|', X.Seen) > 0 then
          begin
            X.Errors.Add(Format(_('include vòng lặp: %s'), [arg]));
            Continue;
          end;
          recs := Rv.Txt(arg, st);
          sub := SpfOf(recs, n);
          if st in [1, 2] then
            Inc(X.Void);
          if st = 3 then
            X.Warns.Add(Format(_('include:%s – không tra được (lỗi DNS tạm thời)'), [arg]))
          else if n = 0 then
            X.Errors.Add(Format(_('include:%s không có bản ghi SPF (PermError, RFC 7208 §5.2)'), [arg]))
          else if n > 1 then
            X.Errors.Add(Format(_('include:%s có %d bản ghi SPF'), [arg, n]))
          else if X.Depth < 10 then
          begin
            Inc(X.Depth);
            X.Seen := X.Seen + '|' + LowerCase(arg) + '|';
            SpfWalk(Rv, arg, sub, X, False, Allq);
            Dec(X.Depth);
          end;
        end;
      'a':  {noi18n}
        Lookup(DNS_A);
      'mx':  {noi18n}
        begin
          Lookup(DNS_MX);
          if (r.St = 0) and (Length(r.Recs) > 10) then
            X.Errors.Add(Format(_('mx: %s có %d MX – quá 10 (RFC 7208 §4.6.4)'), [Target, Length(r.Recs)]));
        end;
      'ptr':  {noi18n}
        begin
          Inc(X.Lookups);
          X.Warns.Add(_('Dùng "ptr" – không khuyến nghị (chậm, không tin cậy – RFC 7208 §5.5)'));
        end;
      'exists':  {noi18n}
        begin
          if arg = '' then
            X.Errors.Add(_('exists thiếu tên miền'))
          else
            Lookup(DNS_A);
        end;
      'ip4':  {noi18n}
        if not ValidCidr(arg, False) then
          X.Errors.Add(Format(_('ip4 sai cú pháp: "%s"'), [t]));
      'ip6':  {noi18n}
        if not ValidCidr(arg, True) then
          X.Errors.Add(Format(_('ip6 sai cú pháp: "%s"'), [t]));
    else
      X.Errors.Add(Format(_('Cơ chế lạ: "%s" (PermError)'), [t]));
    end;
  end;
  if (redirect <> '') and not afterAll then
  begin
    Inc(X.Lookups);
    if (Pos('%', redirect) = 0) and (Pos('|' + LowerCase(redirect) + '|', X.Seen) = 0) and (X.Depth < 10) then
    begin
      recs := Rv.Txt(redirect, st);
      sub := SpfOf(recs, n);
      if n <> 1 then
        X.Errors.Add(Format(_('redirect=%s không có đúng một bản ghi SPF'), [redirect]))
      else
      begin
        Inc(X.Depth);
        X.Seen := X.Seen + '|' + LowerCase(redirect) + '|';
        SpfWalk(Rv, redirect, sub, X, Top, Allq);
        Dec(X.Depth);
      end;
    end;
  end;
end;

procedure CheckSpf(Rv: TResolver; var C: TMailCheck);
var
  recs: TStringArray;
  st, n, i: Integer;
  x: TSpfCtx;
  allq, sug: string;
begin
  recs := Rv.Txt(C.Domain, st);
  if st = 3 then
  begin
    Add(C, maSpf, 3, _('Không tra được TXT'), '');
    Exit;
  end;
  C.Spf := SpfOf(recs, n);
  if C.NullMx then
    sug := 'v=spf1 -all'  {noi18n}
  else if Length(C.Mx) > 0 then
    sug := 'v=spf1 mx ~all'  {noi18n}
  else
    sug := 'v=spf1 a mx ~all';  {noi18n}
  if n = 0 then
  begin
    Add(C, maSpf, 3, _('Chưa có SPF'),
      _('Không khai báo máy chủ nào được gửi thư thay tên miền – dễ bị giả mạo, thư hay vào Spam (Gmail / Yahoo yêu cầu SPF hoặc DKIM từ 02/2024).'),
      Format('%s.  TXT  "%s"', [C.Domain, sug]) + LineEnding +  {noi18n}
      _('Thêm include của dịch vụ gửi thư bạn dùng (VD include:_spf.google.com, include:spf.protection.outlook.com).'));
    Exit;
  end;
  if n > 1 then
    Add(C, maSpf, 3, Format(_('Có %d bản ghi SPF'), [n]),
      _('RFC 7208 §4.5: nhiều bản ghi v=spf1 → PermError, máy nhận coi như không có SPF.'),
      _('Gộp tất cả vào MỘT bản ghi TXT duy nhất.'));
  x := Default(TSpfCtx);
  x.Errors := TStringList.Create;
  x.Warns := TStringList.Create;
  try
    x.Seen := '|' + C.Domain + '|';
    allq := '';
    SpfWalk(Rv, C.Domain, C.Spf, x, True, allq);
    C.SpfLookups := x.Lookups;
    C.SpfVoid := x.Void;
    Add(C, maSpf, 0, _('Có SPF'), C.Spf);
    for i := 0 to x.Errors.Count - 1 do
      Add(C, maSpf, 3, x.Errors[i], _('Lỗi cú pháp làm SPF bị PermError – máy nhận bỏ qua cả bản ghi.'));
    if x.Lookups > SPF_MAX_LOOKUPS then
      Add(C, maSpf, 3, Format(_('%d lần tra DNS – vượt giới hạn 10'), [x.Lookups]),
        _('RFC 7208 §4.6.4: tính cả include lồng nhau, a, mx, ptr, exists, redirect. Quá 10 → PermError.'),
        _('Bỏ include không còn dùng, thay a / mx bằng ip4: / ip6:, hoặc dùng dịch vụ "SPF flattening".'))
    else
      Add(C, maSpf, IfThen(x.Lookups >= 8, 2, 0), Format(_('%d / 10 lần tra DNS'), [x.Lookups]),
        IfThen(x.Lookups >= 8, _('Gần giới hạn 10 của RFC 7208 – thêm một dịch vụ gửi thư nữa là vượt.'), ''));
    if x.Void > SPF_MAX_VOID then
      Add(C, maSpf, 3, Format(_('%d lần tra rỗng (void lookup) – vượt giới hạn 2'), [x.Void]),
        _('RFC 7208 §4.6.4: quá 2 lần tra DNS không ra bản ghi → PermError.'), _('Bỏ các include / a / mx trỏ vào tên không tồn tại.'));
    for i := 0 to x.Warns.Count - 1 do
      Add(C, maSpf, 2, x.Warns[i], '');
    if allq = '+' then
      Add(C, maSpf, 3, _('"+all" – cho MỌI máy chủ gửi thư thay tên miền'), _('Vô hiệu hoá SPF, kẻ gian giả mạo dễ dàng.'),
        StringReplace(C.Spf, '+all', '~all', [rfIgnoreCase]))
    else if allq = '?' then
      Add(C, maSpf, 2, _('"?all" – trung lập, không bảo vệ'), _('Máy nhận không phân biệt thư thật / giả.'),
        StringReplace(C.Spf, '?all', '~all', [rfIgnoreCase]))
    else if allq = '' then
      Add(C, maSpf, 2, _('Thiếu "all" ở cuối'), _('Không có all / redirect thì kết quả mặc định là trung lập (RFC 7208 §4.7).'),
        C.Spf + ' ~all')  {noi18n}
    else if allq = '~' then
      Add(C, maSpf, 0, _('"~all" – thư lạ bị đánh dấu (softfail)'), _('Phù hợp khi dùng kèm DMARC; chuyển "-all" khi đã chắc đủ nguồn gửi.'))
    else
      Add(C, maSpf, 0, _('"-all" – từ chối máy chủ lạ'), '');
    if Length(C.Spf) > 450 then
      Add(C, maSpf, 2, Format(_('Bản ghi dài %d byte'), [Length(C.Spf)]), _('RFC 7208 §3.4: nên dưới 450 byte để trả lời DNS vừa một gói UDP.'));
  finally
    x.Errors.Free;
    x.Warns.Free;
  end;
end;

procedure CheckDkim(Rv: TResolver; var C: TMailCheck; const UserSel: string);
var
  sels: TStringList;
  i, st, j: Integer;
  recs: TStringArray;
  tg: TStringList;
  k: TDkimKey;
  rec, nm: string;
  usr: TStringArray;
  userFound: Boolean;
begin
  sels := TStringList.Create;
  try
    usr := UserSel.Split([',', ' ', ';'], TStringSplitOptions.ExcludeEmpty);
    for i := 0 to High(usr) do
      if sels.IndexOf(LowerCase(Trim(usr[i]))) < 0 then
        sels.Add(LowerCase(Trim(usr[i])));
    for i := 0 to High(DKIM_SELECTORS) do
      if sels.IndexOf(DKIM_SELECTORS[i]) < 0 then
        sels.Add(DKIM_SELECTORS[i]);
    C.DkimTried := sels.Count;
    userFound := False;
    for i := 0 to sels.Count - 1 do
    begin
      nm := sels[i] + '._domainkey.' + C.Domain;  {noi18n}
      recs := Rv.Txt(nm, st);
      rec := '';
      for j := 0 to High(recs) do
        if (Pos('p=', LowerCase(DelSpace(recs[j]))) > 0) or StartsTag(recs[j], 'v=DKIM1') then  {noi18n}
          rec := recs[j];
      if rec = '' then
        Continue;
      if i < Length(usr) then
        userFound := True;
      k := Default(TDkimKey);
      k.Selector := sels[i];
      k.Rec := rec;
      tg := MailTags(rec);
      try
        k.KeyType := LowerCase(tg.Values['k']);
        if k.KeyType = '' then
          k.KeyType := 'rsa';  {noi18n}
        if tg.IndexOfName('p') < 0 then
          Add(C, maDkim, 3, Format(_('DKIM %s: thiếu thẻ p='), [k.Selector]), _('Thẻ p= (khoá công khai) bắt buộc – RFC 6376 §3.6.1.'))
        else if tg.Values['p'] = '' then
          Add(C, maDkim, 1, Format(_('DKIM %s: khoá đã thu hồi (p= rỗng)'), [k.Selector]), _('RFC 6376 §3.6.1: p rỗng = khoá bị thu hồi.'))
        else if k.KeyType = 'ed25519' then  {noi18n}
        begin
          k.Bits := 256;
          Add(C, maDkim, 0, Format(_('DKIM %s: khoá Ed25519'), [k.Selector]), _('RFC 8463 – nên ký kèm thêm một khoá RSA cho máy nhận cũ.'));
        end
        else if k.KeyType <> 'rsa' then  {noi18n}
          Add(C, maDkim, 2, Format(_('DKIM %s: loại khoá lạ k=%s'), [k.Selector, k.KeyType]), '')
        else
        begin
          k.Bits := DkimRsaBits(tg.Values['p']);
          if k.Bits = 0 then
            Add(C, maDkim, 3, Format(_('DKIM %s: không đọc được khoá p='), [k.Selector]),
              _('Base64 hỏng hoặc bị cắt (bản ghi TXT dài phải chia nhiều chuỗi ≤ 255 ký tự, không xuống dòng).'))
          else if k.Bits < DKIM_MIN_BITS then
            Add(C, maDkim, 3, Format(_('DKIM %s: khoá RSA %d bit – quá yếu'), [k.Selector, k.Bits]),
              _('RFC 8301 §3.2: máy nhận không được coi chữ ký RSA dưới 1024 bit là hợp lệ.'), _('Tạo khoá RSA 2048 bit mới ở dịch vụ gửi thư và thay bản ghi.'))
          else if k.Bits < DKIM_GOOD_BITS then
            Add(C, maDkim, 2, Format(_('DKIM %s: khoá RSA %d bit'), [k.Selector, k.Bits]),
              _('RFC 8301 §3.2 khuyến nghị khoá ít nhất 2048 bit.'), _('Đổi sang khoá RSA 2048 bit (đa số dịch vụ có nút "xoay khoá").'))
          else
            Add(C, maDkim, 0, Format(_('DKIM %s: khoá RSA %d bit'), [k.Selector, k.Bits]), '');
        end;
        if Pos('y', LowerCase(tg.Values['t'])) > 0 then
          Add(C, maDkim, 1, Format(_('DKIM %s: đang ở chế độ thử (t=y)'), [k.Selector]),
            _('Máy nhận có thể bỏ qua kết quả DKIM – bỏ t=y khi đã chạy ổn.'));
        if (tg.IndexOfName('v') >= 0) and not StartsTag(rec, 'v=DKIM1') then  {noi18n}
          Add(C, maDkim, 2, Format(_('DKIM %s: thẻ v= phải là "DKIM1" và đứng đầu'), [k.Selector]), 'RFC 6376 §3.6.1');  {noi18n}
      finally
        tg.Free;
      end;
      SetLength(C.Dkim, Length(C.Dkim) + 1);
      C.Dkim[High(C.Dkim)] := k;
    end;
    if (Length(usr) > 0) and not userFound then
      Add(C, maDkim, IfThen(Length(C.Dkim) > 0, 2, 3), Format(_('Không thấy DKIM ở selector "%s"'), [UserSel]),
        Format(_('Không có TXT tại %s._domainkey.%s – kiểm tra lại selector (thẻ s= trong tiêu đề DKIM-Signature của thư đã gửi).'), [usr[0], C.Domain]));
    if Length(C.Dkim) = 0 then
      Add(C, maDkim, 2, Format(_('Không tìm thấy DKIM ở %d selector phổ biến'), [sels.Count]),
        _('Selector do dịch vụ gửi thư đặt và không liệt kê được qua DNS. Mở một thư đã gửi → xem tiêu đề DKIM-Signature → thẻ s= là selector, rồi nhập vào ô Selector.'),
        _('Bật DKIM ở dịch vụ gửi thư (Google Workspace, Microsoft 365, máy chủ riêng…) và thêm bản ghi TXT / CNAME họ cung cấp.'));
  finally
    sels.Free;
  end;
end;

function OrgDomain(const D: string): string;
var
  parts: TStringArray;
  n: Integer;
  sl2: string;
begin
  parts := D.Split(['.']);
  n := Length(parts);
  if n <= 2 then
    Exit(D);
  sl2 := parts[n - 2];
  // heuristic (như tnk_expiry.RegDomainOf): com.vn, co.uk, edu.vn… giữ 3 nhãn
  if (Length(parts[n - 1]) = 2) and ((sl2 = 'com') or (sl2 = 'net') or (sl2 = 'org') or (sl2 = 'edu') or (sl2 = 'gov') or  {noi18n}
    (sl2 = 'co') or (sl2 = 'ac') or (sl2 = 'info') or (sl2 = 'biz') or (sl2 = 'name') or (sl2 = 'pro') or (sl2 = 'health')) then  {noi18n}
    Result := parts[n - 3] + '.' + sl2 + '.' + parts[n - 1]
  else
    Result := sl2 + '.' + parts[n - 1];
end;

function DmarcOf(const Recs: TStringArray; out N: Integer): string;
var
  i: Integer;
begin
  Result := '';
  N := 0;
  for i := 0 to High(Recs) do
    if StartsTag(Recs[i], 'v=DMARC1') then  {noi18n}
    begin
      Inc(N);
      if Result = '' then
        Result := Trim(Recs[i]);
    end;
end;

procedure CheckDmarc(Rv: TResolver; var C: TMailCheck);
var
  recs, uris: TStringArray;
  st, n, pct, i, p: Integer;
  tg: TStringList;
  pol, sug, org, rd, a: string;
  rua: string;
begin
  C.DmarcFrom := C.Domain;
  recs := Rv.Txt('_dmarc.' + C.Domain, st);  {noi18n}
  C.Dmarc := DmarcOf(recs, n);
  org := OrgDomain(C.Domain);
  if (n = 0) and (st <> 3) and not SameText(org, C.Domain) then
  begin
    recs := Rv.Txt('_dmarc.' + org, st);  {noi18n}
    C.Dmarc := DmarcOf(recs, n);
    if n > 0 then
      C.DmarcFrom := org;
  end;
  sug := Format('_dmarc.%s.  TXT  "v=DMARC1; p=none; rua=mailto:dmarc@%s; adkim=r; aspf=r"', [C.Domain, org]);  {noi18n}
  if C.NullMx then
    sug := Format('_dmarc.%s.  TXT  "v=DMARC1; p=reject"', [C.Domain]);  {noi18n}
  if st = 3 then
  begin
    Add(C, maDmarc, 3, _('Không tra được DMARC'), '');
    Exit;
  end;
  if n = 0 then
  begin
    Add(C, maDmarc, 3, _('Chưa có DMARC'),
      _('Máy nhận không biết xử lý thư giả mạo tên miền thế nào; Gmail / Yahoo yêu cầu DMARC với nơi gửi số lượng lớn (từ 02/2024).'),
      sug + LineEnding + _('Bắt đầu p=none để nhận báo cáo vài tuần, rồi nâng lên p=quarantine → p=reject.'));
    Exit;
  end;
  if n > 1 then
    Add(C, maDmarc, 3, Format(_('Có %d bản ghi DMARC'), [n]), _('RFC 7489 §6.6.3: nhiều bản ghi → coi như không có DMARC.'),
      _('Giữ đúng một bản ghi TXT tại _dmarc.'));
  if C.DmarcFrom <> C.Domain then
    Add(C, maDmarc, 1, Format(_('Dùng DMARC của tên miền tổ chức %s'), [C.DmarcFrom]),
      _('RFC 7489 §6.6.3: tên miền con không có bản ghi riêng thì áp chính sách sp= (hoặc p=) của tên miền tổ chức.'));
  tg := MailTags(C.Dmarc);
  try
    pol := LowerCase(tg.Values['p']);
    if (C.DmarcFrom <> C.Domain) and (tg.Values['sp'] <> '') then
      pol := LowerCase(tg.Values['sp']);
    Add(C, maDmarc, 0, _('Có DMARC'), C.Dmarc);
    if pol = '' then
      Add(C, maDmarc, 3, _('DMARC thiếu thẻ p='), _('p= là bắt buộc (RFC 7489 §6.3).'), sug)
    else if pol = 'none' then  {noi18n}
      Add(C, maDmarc, 2, _('p=none – chỉ theo dõi, chưa chặn giả mạo'),
        _('Thư giả mạo vẫn tới hộp thư. Đọc báo cáo rua vài tuần, khi SPF / DKIM của mọi nguồn gửi đã đạt thì nâng chính sách.'),
        StringReplace(C.Dmarc, 'p=none', 'p=quarantine', [rfIgnoreCase]))  {noi18n}
    else if pol = 'quarantine' then  {noi18n}
      Add(C, maDmarc, 0, _('p=quarantine – thư giả mạo vào Spam'), _('Mức tốt; p=reject là chặn hẳn.'))
    else if pol = 'reject' then  {noi18n}
      Add(C, maDmarc, 0, _('p=reject – thư giả mạo bị từ chối'), '')
    else
      Add(C, maDmarc, 3, Format(_('Giá trị p= không hợp lệ: "%s"'), [pol]), _('Chỉ nhận none / quarantine / reject (RFC 7489 §6.3).'), sug);
    pct := StrToIntDef(tg.Values['pct'], 100);
    if pct < 100 then
      Add(C, maDmarc, 1, Format(_('pct=%d – chính sách chỉ áp cho %d%% thư'), [pct, pct]), _('Tăng dần lên 100 khi đã ổn.'));
    rua := tg.Values['rua'];
    if (rua = '') and C.NullMx then
      // tên miền không gửi thư: báo cáo không cần thiết
    else if rua = '' then
      Add(C, maDmarc, 2, _('Không có rua= – không nhận báo cáo tổng hợp'),
        _('Không biết ai đang gửi thư nhân danh tên miền. Thêm địa chỉ nhận báo cáo.'), Format('rua=mailto:dmarc@%s', [org]))  {noi18n}
    else
    begin
      uris := rua.Split([',']);
      for i := 0 to High(uris) do
      begin
        a := Trim(uris[i]);
        if not AnsiStartsText('mailto:', a) then
        begin
          Add(C, maDmarc, 2, Format(_('rua không phải mailto: "%s"'), [a]), 'RFC 7489 §6.2');  {noi18n}
          Continue;
        end;
        rd := MailDomainOf(Copy(a, 8, MaxInt));
        p := Pos('!', rd);
        if p > 0 then
          rd := Copy(rd, 1, p - 1);
        // §7.1: báo cáo gửi sang tên miền khác cần bản ghi <tên miền>._report._dmarc.<nơi nhận> "v=DMARC1"
        if (rd <> '') and not SameText(OrgDomain(rd), org) then
        begin
          recs := Rv.Txt(C.DmarcFrom + '._report._dmarc.' + rd, st);  {noi18n}
          DmarcOf(recs, n);
          if (n = 0) and (st <> 3) then
            Add(C, maDmarc, 2, Format(_('%s chưa cho phép nhận báo cáo của tên miền này'), [rd]),
              _('RFC 7489 §7.1: thiếu bản ghi xác nhận – báo cáo có thể không được gửi.'),
              Format('%s._report._dmarc.%s.  TXT  "v=DMARC1"', [C.DmarcFrom, rd]));  {noi18n}
        end;
      end;
    end;
    if tg.Values['ruf'] <> '' then
      Add(C, maDmarc, 1, _('Có ruf= (báo cáo lỗi từng thư)'), _('Nhiều nhà cung cấp không gửi ruf vì chứa dữ liệu cá nhân – không sao nếu không nhận được.'));
    if (tg.Values['sp'] <> '') and (C.DmarcFrom = C.Domain) then
      Add(C, maDmarc, 1, Format(_('sp=%s cho tên miền con'), [tg.Values['sp']]), '');
    if (LowerCase(tg.Values['adkim']) = 's') or (LowerCase(tg.Values['aspf']) = 's') then
      Add(C, maDmarc, 1, _('Căn chỉnh nghiêm (adkim / aspf = s)'),
        _('Yêu cầu tên miền khớp tuyệt đối – thư gửi từ tên miền con / dịch vụ ngoài dễ bị coi là lỗi.'))
    else
      Add(C, maDmarc, 0, _('Căn chỉnh thoáng (adkim / aspf = r)'), _('Mặc định của RFC 7489 – tên miền con cùng tổ chức được tính là khớp.'));
  finally
    tg.Free;
  end;
end;

function FetchMtaSts(const Domain: string; out Body, Err: string): Boolean;
var
  outp, tail: string;
  rc, p, code: Integer;
begin
  Result := False;
  Body := '';
  // RFC 8461 §3.3: HTTPS, chứng chỉ hợp lệ, KHÔNG theo chuyển hướng; giới hạn 64 KB
  rc := Curl(['--proto', '=https', '--max-redirs', '0', '--max-filesize', '65536', '-A', 'tNetKit',  {noi18n}
    '-w', #10'@@TNK@@%{http_code}|%{content_type}', 'https://mta-sts.' + Domain + '/.well-known/mta-sts.txt'], outp, 12000);  {noi18n}
  p := Pos(#10'@@TNK@@', outp);
  if p = 0 then
  begin
    Err := Trim(outp);
    if Err = '' then
      Err := 'curl ' + IntToStr(rc);
    Exit;
  end;
  tail := Copy(outp, p + 9, MaxInt);
  Body := Copy(outp, 1, p - 1);
  code := StrToIntDef(Copy(tail, 1, Pos('|', tail) - 1), 0);
  if (rc <> 0) and (code = 0) then
  begin
    Err := Trim(Body);
    Body := '';
    Exit;
  end;
  if code <> 200 then
  begin
    Err := Format(_('HTTP %d (RFC 8461 yêu cầu 200, không chuyển hướng)'), [code]);
    Exit;
  end;
  if Pos('text/plain', LowerCase(tail)) = 0 then
    Err := _('Content-Type không phải text/plain');
  Result := True;
end;

procedure CheckMtaSts(Rv: TResolver; var C: TMailCheck);
var
  recs: TStringArray;
  st, n, i, j, maxAge: Integer;
  body, err, ln, k, v, mxs, host: string;
  sl, tg: TStringList;
  ok: Boolean;
  sp: TStringArray;
begin
  recs := Rv.Txt('_mta-sts.' + C.Domain, st);  {noi18n}
  n := 0;
  for i := 0 to High(recs) do
    if StartsTag(recs[i], 'v=STSv1') then  {noi18n}
    begin
      Inc(n);
      C.MtaStsTxt := Trim(recs[i]);
    end;
  if n = 0 then
  begin
    Add(C, maMtaSts, 1, _('Chưa có MTA-STS'),
      _('MTA-STS (RFC 8461) buộc máy gửi dùng TLS có chứng chỉ hợp lệ khi giao thư tới bạn – chống nghe lén / hạ cấp STARTTLS.'),
      Format('_mta-sts.%s.  TXT  "v=STSv1; id=%s"', [C.Domain, FormatDateTime('yyyymmdd', Now)]) + LineEnding +  {noi18n}
      Format(_('và tệp https://mta-sts.%s/.well-known/mta-sts.txt:'), [C.Domain]) + LineEnding +
      'version: STSv1' + LineEnding + 'mode: testing' + LineEnding +  {noi18n}
      IfThen(Length(C.Mx) > 0, 'mx: ' + Trim(Copy(C.Mx[0], Pos(' ', C.Mx[0]) + 1, MaxInt)).TrimRight(['.']), 'mx: mail.' + C.Domain) +  {noi18n}
      LineEnding + 'max_age: 604800');  {noi18n}
    Exit;
  end;
  if n > 1 then
    Add(C, maMtaSts, 3, _('Có nhiều bản ghi _mta-sts'), _('RFC 8461 §3.1: nhiều bản ghi → coi như không có MTA-STS.'));
  tg := MailTags(C.MtaStsTxt);
  try
    if tg.Values['id'] = '' then
      Add(C, maMtaSts, 3, _('_mta-sts thiếu id='), _('id= bắt buộc (1–32 chữ / số) – đổi id mỗi khi sửa chính sách (RFC 8461 §3.1).'));
  finally
    tg.Free;
  end;
  if not FetchMtaSts(C.Domain, body, err) then
  begin
    Add(C, maMtaSts, 3, _('Không tải được chính sách MTA-STS'),
      Format('https://mta-sts.%s/.well-known/mta-sts.txt – %s', [C.Domain, err]),  {noi18n}
      _('Cần máy chủ web HTTPS có chứng chỉ hợp lệ cho mta-sts.<tên miền>, trả 200 không chuyển hướng.'));
    Exit;
  end;
  if err <> '' then
    Add(C, maMtaSts, 2, err, 'RFC 8461 §3.2');  {noi18n}
  C.MtaStsPolicy := Trim(body);
  sl := TStringList.Create;
  try
    sl.Text := StringReplace(body, #13, '', [rfReplaceAll]);
    mxs := '';
    maxAge := -1;
    for i := 0 to sl.Count - 1 do
    begin
      ln := Trim(sl[i]);
      j := Pos(':', ln);
      if j = 0 then
        Continue;
      k := LowerCase(Trim(Copy(ln, 1, j - 1)));
      v := Trim(Copy(ln, j + 1, MaxInt));
      if k = 'mode' then  {noi18n}
        C.MtaStsMode := LowerCase(v)
      else if k = 'mx' then  {noi18n}
        mxs := mxs + v + ' '
      else if k = 'max_age' then  {noi18n}
        maxAge := StrToIntDef(v, -1);
    end;
    if Pos('version: stsv1', LowerCase(body)) = 0 then
      Add(C, maMtaSts, 3, _('Chính sách thiếu "version: STSv1"'), 'RFC 8461 §3.2');  {noi18n}
    if C.MtaStsMode = 'enforce' then  {noi18n}
      Add(C, maMtaSts, 0, _('MTA-STS mode: enforce'), _('Máy gửi hỗ trợ MTA-STS sẽ chỉ giao thư qua TLS hợp lệ.'))
    else if C.MtaStsMode = 'testing' then  {noi18n}
      Add(C, maMtaSts, 1, _('MTA-STS mode: testing'), _('Chỉ báo cáo (qua TLS-RPT), chưa bắt buộc – chuyển enforce khi báo cáo sạch.'))
    else if C.MtaStsMode = 'none' then  {noi18n}
      Add(C, maMtaSts, 2, _('MTA-STS mode: none'), _('Chính sách đang tắt.'))
    else
      Add(C, maMtaSts, 3, Format(_('mode không hợp lệ: "%s"'), [C.MtaStsMode]), _('Chỉ nhận enforce / testing / none.'));
    if (maxAge < 0) or (maxAge > 31557600) then
      Add(C, maMtaSts, 3, _('max_age thiếu hoặc quá 31557600'), 'RFC 8461 §3.2')  {noi18n}
    else if maxAge < 86400 then
      Add(C, maMtaSts, 2, Format(_('max_age=%d giây – quá ngắn'), [maxAge]), _('Nên ≥ 1 tuần (604800) để có tác dụng giữa các lần tải.'));
    if (Trim(mxs) = '') and (C.MtaStsMode <> 'none') then  {noi18n}
      Add(C, maMtaSts, 3, _('Chính sách không có dòng mx:'), 'RFC 8461 §3.2');  {noi18n}
    sp := Trim(mxs).Split([' '], TStringSplitOptions.ExcludeEmpty);
    for i := 0 to High(C.Mx) do
    begin
      host := Trim(Copy(C.Mx[i], Pos(' ', C.Mx[i]) + 1, MaxInt));
      ok := False;
      for j := 0 to High(sp) do
        if MtaStsMatch(sp[j], host) then
          ok := True;
      if not ok and (Length(sp) > 0) then
        Add(C, maMtaSts, 3, Format(_('MX %s không có trong chính sách MTA-STS'), [host]),
          _('Ở mode enforce máy gửi sẽ KHÔNG giao thư tới MX này.'), Format(_('Thêm dòng "mx: %s" vào chính sách và đổi id.'), [host.TrimRight(['.'])]));
    end;
  finally
    sl.Free;
  end;
end;

procedure CheckTlsRpt(Rv: TResolver; var C: TMailCheck);
var
  recs: TStringArray;
  st, i, n: Integer;
  tg: TStringList;
begin
  recs := Rv.Txt('_smtp._tls.' + C.Domain, st);  {noi18n}
  n := 0;
  for i := 0 to High(recs) do
    if AnsiStartsText('v=TLSRPTv1', DelSpace(recs[i])) then  {noi18n}
    begin
      Inc(n);
      C.TlsRpt := Trim(recs[i]);
    end;
  if n = 0 then
  begin
    Add(C, maTlsRpt, IfThen(C.MtaStsTxt <> '', 2, 1), _('Chưa có TLS-RPT'),
      _('TLS-RPT (RFC 8460) cho máy gửi báo lỗi TLS khi giao thư tới bạn – cần để theo dõi MTA-STS.'),
      Format('_smtp._tls.%s.  TXT  "v=TLSRPTv1; rua=mailto:tlsrpt@%s"', [C.Domain, OrgDomain(C.Domain)]));  {noi18n}
    Exit;
  end;
  if n > 1 then
    Add(C, maTlsRpt, 3, _('Có nhiều bản ghi TLS-RPT'), 'RFC 8460 §3');  {noi18n}
  tg := MailTags(C.TlsRpt);
  try
    if tg.Values['rua'] = '' then
      Add(C, maTlsRpt, 3, _('TLS-RPT thiếu rua='), _('rua= (mailto: hoặc https:) là bắt buộc – RFC 8460 §3.'))
    else
      Add(C, maTlsRpt, 0, _('Có TLS-RPT'), C.TlsRpt);
  finally
    tg.Free;
  end;
end;

procedure CheckBimi(Rv: TResolver; var C: TMailCheck);
var
  recs: TStringArray;
  st, i: Integer;
begin
  recs := Rv.Txt('default._bimi.' + C.Domain, st);  {noi18n}
  for i := 0 to High(recs) do
    if AnsiStartsText('v=BIMI1', DelSpace(recs[i])) then  {noi18n}
      C.Bimi := Trim(recs[i]);
  if C.Bimi = '' then
    Add(C, maBimi, 1, _('Không có BIMI (không bắt buộc)'),
      _('BIMI hiện logo thương hiệu cạnh thư ở Gmail / Yahoo / Apple Mail – cần DMARC quarantine / reject và thường cần chứng chỉ VMC / CMC.'))
  else
    Add(C, maBimi, 1, _('Có BIMI'), C.Bimi);
end;

function AreaScoreOf(const C: TMailCheck; A: TMailArea): Integer;
var
  i, w: Integer;
  any: Boolean;
begin
  w := -1;
  any := False;
  for i := 0 to High(C.Findings) do
    if C.Findings[i].Area = A then
    begin
      any := True;
      w := Max(w, C.Findings[i].Level);
    end;
  if not any then
    Exit(-1);
  case w of
    3: Result := 0;
    2: Result := 50;
    1: Result := 85;
  else
    Result := 100;
  end;
end;

procedure Finish(var C: TMailCheck);
const
  W: array[TMailArea] of Integer = (15, 25, 20, 25, 10, 5, 0);
var
  a: TMailArea;
  sum, tot: Integer;
begin
  sum := 0;
  tot := 0;
  for a := Low(TMailArea) to High(TMailArea) do
  begin
    C.AreaScore[a] := AreaScoreOf(C, a);
    // tên miền Null MX: DKIM / MTA-STS / TLS-RPT không áp dụng
    if (C.NullMx and (a in [maDkim, maMtaSts, maTlsRpt])) or (a = maBimi) then
      C.AreaScore[a] := -1;
    // MTA-STS / TLS-RPT chưa có: chỉ trừ ít (khuyến nghị, chưa phổ biến)
    if (C.AreaScore[a] >= 0) and (W[a] > 0) then
    begin
      Inc(sum, C.AreaScore[a] * W[a]);
      Inc(tot, W[a]);
    end;
  end;
  if tot > 0 then
    C.Score := Round(sum / tot)
  else
    C.Score := 0;
  if C.Score >= 90 then
    C.Grade := 'A'
  else if C.Score >= 75 then
    C.Grade := 'B'
  else if C.Score >= 60 then
    C.Grade := 'C'
  else if C.Score >= 40 then
    C.Grade := 'D'
  else
    C.Grade := 'F';
end;

function MailCheck(const Domain, DkimSel, Server: string): TMailCheck;
var
  rv: TResolver;
  r: TQRes;
  st: Integer;
  alias: string;
begin
  Result := Default(TMailCheck);
  Result.Domain := MailDomainOf(Domain);
  if Result.Domain = '' then
  begin
    Result.Err := Format(_('Tên miền không hợp lệ: %s'), [Domain]);
    Exit;
  end;
  rv := TResolver.Create(Server);
  try
    Result.Server := rv.Server + IfThen(rv.Port <> 53, ':' + IntToStr(rv.Port), '');
    // tên miền có tồn tại không (SOA / NS / MX / A – NXDOMAIN thì dừng)
    r := rv.Q(Result.Domain, DNS_MX);
    if r.St = 3 then
    begin
      Result.Err := r.Err;
      Exit;
    end;
    if r.St = 2 then
    begin
      Result.Err := Format(_('Tên miền %s không tồn tại (NXDOMAIN).'), [Result.Domain]);
      Exit;
    end;
    if (r.St = 1) and not HostOk(rv, Result.Domain, alias, st) and (rv.Q(Result.Domain, DNS_SOA).St <> 0) and
      (rv.Q(Result.Domain, DNS_TXT).St <> 0) then
    begin
      Result.Err := Format(_('Tên miền %s không có bản ghi nào.'), [Result.Domain]);
      Exit;
    end;
    Result.Ok := True;
    CheckMx(rv, Result);
    CheckSpf(rv, Result);
    if not Result.NullMx then
      CheckDkim(rv, Result, DkimSel);
    CheckDmarc(rv, Result);
    if not Result.NullMx then
    begin
      CheckMtaSts(rv, Result);
      CheckTlsRpt(rv, Result);
      CheckBimi(rv, Result);
    end;
    Finish(Result);
  finally
    rv.Free;
  end;
end;

function MailWorst(const C: TMailCheck): Integer;
var
  i: Integer;
begin
  Result := 0;
  if not C.Ok then
    Exit(3);
  for i := 0 to High(C.Findings) do
    if C.Findings[i].Area <> maBimi then
      Result := Max(Result, C.Findings[i].Level);
end;

function LevelMark(L: Integer): string;
begin
  case L of
    0: Result := '[OK]  ';  {noi18n}
    1: Result := '[i]   ';  {noi18n}
    2: Result := '[!]   ';  {noi18n}
  else
    Result := '[X]   ';  {noi18n}
  end;
end;

function MailText(const C: TMailCheck): string;
var
  a: TMailArea;
  i: Integer;
  sl: TStringList;
  ind: string;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Kiểm tra email tên miền') + ': ' + C.Domain);
    if not C.Ok then
    begin
      sl.Add(_('Lỗi: ') + C.Err);
      Exit(sl.Text);
    end;
    sl.Add(Format(_('Điểm %d/100 – hạng %s · DNS %s'), [C.Score, C.Grade, C.Server]));
    for a := Low(TMailArea) to High(TMailArea) do
    begin
      i := High(C.Findings);
      while (i >= 0) and (C.Findings[i].Area <> a) do
        Dec(i);
      if i < 0 then
        Continue;
      sl.Add('');
      if C.AreaScore[a] >= 0 then
        sl.Add(Format('== %s (%d/100) ==', [MailAreaName(a), C.AreaScore[a]]))  {noi18n}
      else
        sl.Add(Format('== %s ==', [MailAreaName(a)]));  {noi18n}
      for i := 0 to High(C.Findings) do
        if C.Findings[i].Area = a then
        begin
          sl.Add(LevelMark(C.Findings[i].Level) + C.Findings[i].Title);
          ind := '      ';
          if C.Findings[i].Detail <> '' then
            sl.Add(ind + StringReplace(C.Findings[i].Detail, LineEnding, LineEnding + ind, [rfReplaceAll]));
          if C.Findings[i].Fix <> '' then
            sl.Add(ind + _('Cách sửa: ') + StringReplace(C.Findings[i].Fix, LineEnding, LineEnding + ind + '  ', [rfReplaceAll]));
        end;
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function MailJson(const C: TMailCheck): string;
var
  o, e, sc: TJSONObject;
  a: TJSONArray;
  i: Integer;
  ar: TMailArea;
begin
  o := TJSONObject.Create;
  try
    o.Add('kind', 'email-domain-check');  {noi18n}
    o.Add('domain', C.Domain);  {noi18n}
    o.Add('ok', C.Ok);  {noi18n}
    if not C.Ok then
    begin
      o.Add('error', C.Err);  {noi18n}
      Exit(o.FormatJSON);
    end;
    o.Add('dns_server', C.Server);  {noi18n}
    o.Add('score', C.Score);  {noi18n}
    o.Add('grade', C.Grade);  {noi18n}
    o.Add('null_mx', C.NullMx);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(C.Mx) do
      a.Add(C.Mx[i]);
    o.Add('mx', a);  {noi18n}
    o.Add('spf', C.Spf);  {noi18n}
    o.Add('spf_dns_lookups', C.SpfLookups);  {noi18n}
    o.Add('spf_void_lookups', C.SpfVoid);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(C.Dkim) do
      a.Add(TJSONObject.Create(['selector', C.Dkim[i].Selector, 'key_type', C.Dkim[i].KeyType, 'bits', C.Dkim[i].Bits,  {noi18n}
        'record', C.Dkim[i].Rec]));  {noi18n}
    o.Add('dkim', a);  {noi18n}
    o.Add('dkim_selectors_tried', C.DkimTried);  {noi18n}
    o.Add('dmarc', C.Dmarc);  {noi18n}
    o.Add('dmarc_from', C.DmarcFrom);  {noi18n}
    o.Add('mta_sts_txt', C.MtaStsTxt);  {noi18n}
    o.Add('mta_sts_mode', C.MtaStsMode);  {noi18n}
    o.Add('mta_sts_policy', C.MtaStsPolicy);  {noi18n}
    o.Add('tls_rpt', C.TlsRpt);  {noi18n}
    o.Add('bimi', C.Bimi);  {noi18n}
    sc := TJSONObject.Create;
    for ar := Low(TMailArea) to High(TMailArea) do
      if C.AreaScore[ar] >= 0 then
        sc.Add(MailAreaName(ar), C.AreaScore[ar]);
    o.Add('area_scores', sc);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(C.Findings) do
    begin
      e := TJSONObject.Create(['area', MailAreaName(C.Findings[i].Area), 'level', C.Findings[i].Level,  {noi18n}
        'level_name', MailLevelName(C.Findings[i].Level), 'title', C.Findings[i].Title]);  {noi18n}
      if C.Findings[i].Detail <> '' then
        e.Add('detail', C.Findings[i].Detail);  {noi18n}
      if C.Findings[i].Fix <> '' then
        e.Add('fix', C.Findings[i].Fix);  {noi18n}
      a.Add(e);
    end;
    o.Add('findings', a);  {noi18n}
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

function DemoMailCheck: TMailCheck;
begin
  Result := Default(TMailCheck);
  Result.Domain := 'example.com';  {noi18n}
  Result.Server := '192.168.1.1';  {noi18n}
  Result.Ok := True;
  Result.Mx := ['10 mx1.example.com', '20 mx2.example.com'];  {noi18n}
  Result.Spf := 'v=spf1 mx include:_spf.example.net ?all';  {noi18n}
  Result.SpfLookups := 4;
  Result.Dmarc := 'v=DMARC1; p=none; rua=mailto:dmarc@example.com';  {noi18n}
  Result.DmarcFrom := 'example.com';  {noi18n}
  Result.DkimTried := Length(DKIM_SELECTORS);
  SetLength(Result.Dkim, 1);
  Result.Dkim[0].Selector := 'default';  {noi18n}
  Result.Dkim[0].KeyType := 'rsa';  {noi18n}
  Result.Dkim[0].Bits := 1024;
  Add(Result, maMx, 0, Format(_('%d máy chủ nhận thư'), [2]), 'mx1.example.com (10), mx2.example.com (20)');  {noi18n}
  Add(Result, maSpf, 0, _('Có SPF'), Result.Spf);
  Add(Result, maSpf, 0, Format(_('%d / 10 lần tra DNS'), [4]), '');
  Add(Result, maSpf, 2, _('"?all" – trung lập, không bảo vệ'), _('Máy nhận không phân biệt thư thật / giả.'),
    'v=spf1 mx include:_spf.example.net ~all');  {noi18n}
  Add(Result, maDkim, 2, Format(_('DKIM %s: khoá RSA %d bit'), ['default', 1024]),  {noi18n}
    _('RFC 8301 §3.2 khuyến nghị khoá ít nhất 2048 bit.'), _('Đổi sang khoá RSA 2048 bit (đa số dịch vụ có nút "xoay khoá").'));
  Add(Result, maDmarc, 0, _('Có DMARC'), Result.Dmarc);
  Add(Result, maDmarc, 2, _('p=none – chỉ theo dõi, chưa chặn giả mạo'),
    _('Thư giả mạo vẫn tới hộp thư. Đọc báo cáo rua vài tuần, khi SPF / DKIM của mọi nguồn gửi đã đạt thì nâng chính sách.'),
    'v=DMARC1; p=quarantine; rua=mailto:dmarc@example.com');  {noi18n}
  Add(Result, maDmarc, 0, _('Căn chỉnh thoáng (adkim / aspf = r)'), _('Mặc định của RFC 7489 – tên miền con cùng tổ chức được tính là khớp.'));
  Add(Result, maMtaSts, 1, _('Chưa có MTA-STS'),
    _('MTA-STS (RFC 8461) buộc máy gửi dùng TLS có chứng chỉ hợp lệ khi giao thư tới bạn – chống nghe lén / hạ cấp STARTTLS.'),
    '_mta-sts.example.com.  TXT  "v=STSv1; id=20261230"');  {noi18n}
  Add(Result, maTlsRpt, 1, _('Chưa có TLS-RPT'),
    _('TLS-RPT (RFC 8460) cho máy gửi báo lỗi TLS khi giao thư tới bạn – cần để theo dõi MTA-STS.'),
    '_smtp._tls.example.com.  TXT  "v=TLSRPTv1; rua=mailto:tlsrpt@example.com"');  {noi18n}
  Add(Result, maBimi, 1, _('Không có BIMI (không bắt buộc)'),
    _('BIMI hiện logo thương hiệu cạnh thư ở Gmail / Yahoo / Apple Mail – cần DMARC quarantine / reject và thường cần chứng chỉ VMC / CMC.'));
  Finish(Result);
end;

end.
