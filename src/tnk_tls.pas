{ tNetKit – kiểm tra TLS / chứng chỉ tự viết (KHÔNG cần OpenSSL, CHỈ ĐỌC):
  - gửi ClientHello TLS 1.2 (không có supported_versions) → máy chủ gửi ServerHello + Certificate dạng KHÔNG mã hoá →
    đọc chuỗi chứng chỉ, phân tích X.509 DER (chủ thể, nơi cấp, hạn dùng, SAN, thuật toán chữ ký, loại khoá);
  - dò phiên bản: bắt tay riêng TLS 1.0 / 1.1 / 1.2 (giới hạn phiên bản tối đa) và TLS 1.3 (supported_versions 0x0304 +
    key_share x25519 ngẫu nhiên) – chỉ đọc tới ServerHello rồi đóng, không hoàn tất bắt tay, không gửi dữ liệu;
  - máy chủ chỉ có TLS 1.3 (chứng chỉ đã mã hoá): thử `curl -vI` để đọc ngày hết hạn / chủ thể / nơi cấp.
  Mọi thao tác mạng có giới hạn thời gian. Không phụ thuộc LCL. }
unit tnk_tls;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_types, tnk_net;

type
  TTlsInfo = record
    Ok: Boolean;               // đọc được thông tin (ít nhất bắt tay được một phiên bản)
    Err: string;
    Version, Cipher: string;   // phiên bản cao nhất máy chủ chọn, bộ mã tương ứng
    V10, V11, V12, V13: Boolean;
    Subject, SubjectOrg, Issuer, IssuerOrg: string;
    NotBefore, NotAfter: TDateTime;   // UTC; 0 = không rõ
    SANs: string;              // "a.example.com, *.example.com, 192.168.1.1"
    SigAlg, KeyInfo: string;   // "sha256WithRSAEncryption", "RSA 2048 bit" / "EC P-256"
    SelfSigned: Boolean;
    ChainLen: Integer;         // số chứng chỉ máy chủ gửi (0 = không đọc được)
    DaysLeft: Integer;         // số ngày còn lại tới NotAfter (âm = đã hết hạn)
    HostMatch: Boolean;        // Host khớp SAN / CN (kể cả *.miền)
  end;

{ bắt tay với Ip:Port (Host dùng cho SNI và kiểm tra tên – để '' hoặc IP nếu không có tên).
  ProbeVersions = dò thêm từng phiên bản 1.0 / 1.1 / 1.3 (thêm 3 kết nối). True nếu R.Ok }
function TlsProbe(const Host: string; Ip: TIPv4; Port: Word; TimeoutMs: Integer; out R: TTlsInfo;
  ProbeVersions: Boolean = True): Boolean;
{ Target: "host", "host:port", "https://host[:port]/…" → in kết quả dễ đọc (dòng lệnh / thẻ Công cụ) }
procedure RunTlsCheck(const Target: string; Emit: TEmitProc);
{ tên bộ mã TLS từ mã 2 byte (VD $C02F → ECDHE-RSA-AES128-GCM-SHA256) }
function CipherName(Code: Word): string;
{ có khớp tên máy với mẫu chứng chỉ (hỗ trợ "*.miền" một nhãn) }
function TlsNameMatch(const Host, Pattern: string): Boolean;
{ tóm tắt các phiên bản hỗ trợ: "TLS 1.2, TLS 1.3" }
function TlsVersionsText(const R: TTlsInfo): string;

implementation

uses
  Math, StrUtils, DateUtils, tnk_sock, tnk_i18n, tnk_sys;

const
  VER_10 = $0301;
  VER_11 = $0302;
  VER_12 = $0303;
  VER_13 = $0304;
  { ServerHello với random này là HelloRetryRequest (RFC 8446 4.1.3) – vẫn nghĩa là máy chủ chọn TLS 1.3 }
  HRR_RANDOM: array[0..31] of Byte = ($CF, $21, $AD, $74, $E5, $9A, $61, $11, $BE, $1D, $8C, $02, $1E, $65, $B8, $91,
    $C2, $A2, $11, $16, $7A, $BB, $8C, $5E, $07, $9E, $09, $E2, $C8, $A8, $33, $9C);
  { bộ mã chào: TLS 1.3, ECDHE GCM / ChaCha20, ECDHE CBC, RSA GCM / CBC (cho máy cũ), 3DES cuối cùng }
  SUITES: array[0..20] of Word = ($1301, $1302, $1303, $C02B, $C02F, $C02C, $C030, $CCA9, $CCA8, $C009, $C013,
    $C00A, $C014, $C023, $C027, $009C, $009D, $002F, $0035, $000A, $00FF);

type
  TCipherRec = record
    Code: Word;
    Name: string;
  end;

const
  CIPHERS: array[0..26] of TCipherRec = (
    (Code: $1301; Name: 'TLS_AES_128_GCM_SHA256'),
    (Code: $1302; Name: 'TLS_AES_256_GCM_SHA384'),
    (Code: $1303; Name: 'TLS_CHACHA20_POLY1305_SHA256'),
    (Code: $C02B; Name: 'ECDHE-ECDSA-AES128-GCM-SHA256'),
    (Code: $C02F; Name: 'ECDHE-RSA-AES128-GCM-SHA256'),
    (Code: $C02C; Name: 'ECDHE-ECDSA-AES256-GCM-SHA384'),
    (Code: $C030; Name: 'ECDHE-RSA-AES256-GCM-SHA384'),
    (Code: $CCA9; Name: 'ECDHE-ECDSA-CHACHA20-POLY1305'),
    (Code: $CCA8; Name: 'ECDHE-RSA-CHACHA20-POLY1305'),
    (Code: $C009; Name: 'ECDHE-ECDSA-AES128-SHA'),
    (Code: $C013; Name: 'ECDHE-RSA-AES128-SHA'),
    (Code: $C00A; Name: 'ECDHE-ECDSA-AES256-SHA'),
    (Code: $C014; Name: 'ECDHE-RSA-AES256-SHA'),
    (Code: $C023; Name: 'ECDHE-ECDSA-AES128-SHA256'),
    (Code: $C027; Name: 'ECDHE-RSA-AES128-SHA256'),
    (Code: $009C; Name: 'AES128-GCM-SHA256'),
    (Code: $009D; Name: 'AES256-GCM-SHA384'),
    (Code: $002F; Name: 'AES128-SHA'),
    (Code: $0035; Name: 'AES256-SHA'),
    (Code: $000A; Name: 'DES-CBC3-SHA'),
    (Code: $0005; Name: 'RC4-SHA'),
    (Code: $0004; Name: 'RC4-MD5'),
    (Code: $003C; Name: 'AES128-SHA256'),
    (Code: $003D; Name: 'AES256-SHA256'),
    (Code: $C024; Name: 'ECDHE-ECDSA-AES256-SHA384'),
    (Code: $C028; Name: 'ECDHE-RSA-AES256-SHA384'),
    (Code: $0033; Name: 'DHE-RSA-AES128-SHA'));

function CipherName(Code: Word): string;
var
  i: Integer;
begin
  for i := 0 to High(CIPHERS) do
    if CIPHERS[i].Code = Code then
      Exit(CIPHERS[i].Name);
  Result := '0x' + IntToHex(Code, 4);
end;

function VerName(V: Word): string;
begin
  case V of
    $0300: Result := 'SSL 3.0';   {noi18n}
    VER_10: Result := 'TLS 1.0';  {noi18n}
    VER_11: Result := 'TLS 1.1';  {noi18n}
    VER_12: Result := 'TLS 1.2';  {noi18n}
    VER_13: Result := 'TLS 1.3';  {noi18n}
  else
    Result := '0x' + IntToHex(V, 4);
  end;
end;

{ ---------- ghép byte ---------- }

function B1(V: Integer): RawByteString;
begin
  Result := AnsiChar(V and $FF);
end;

function B2(V: Integer): RawByteString;
begin
  Result := AnsiChar((V shr 8) and $FF) + AnsiChar(V and $FF);
end;

function B3(V: Integer): RawByteString;
begin
  Result := AnsiChar((V shr 16) and $FF) + AnsiChar((V shr 8) and $FF) + AnsiChar(V and $FF);
end;

function RandBytes(N: Integer): RawByteString;
var
  i: Integer;
begin
  SetLength(Result, N);
  for i := 1 to N do
    Result[i] := AnsiChar(Random(256));
end;

function Ext(Typ: Integer; const Body: RawByteString): RawByteString;
begin
  Result := B2(Typ) + B2(Length(Body)) + Body;
end;

function GetU16(const D: RawByteString; P: Integer): Integer;
begin
  if P + 1 > Length(D) then
    Exit(-1);
  Result := (Ord(D[P]) shl 8) or Ord(D[P + 1]);
end;

function GetU24(const D: RawByteString; P: Integer): Integer;
begin
  if P + 2 > Length(D) then
    Exit(-1);
  Result := (Ord(D[P]) shl 16) or (Ord(D[P + 1]) shl 8) or Ord(D[P + 2]);
end;

{ ClientHello: MaxVer = phiên bản tối đa (1.0 / 1.1 / 1.2); Tls13 = chỉ chào TLS 1.3 (supported_versions + key_share) }
function BuildHello(const Host: string; MaxVer: Word; Tls13: Boolean): RawByteString;
var
  body, exts, cs, sni: RawByteString;
  i: Integer;
begin
  cs := '';
  for i := 0 to High(SUITES) do
    if Tls13 or (SUITES[i] shr 8 <> $13) then
      cs := cs + B2(SUITES[i]);
  exts := '';
  sni := Trim(Host);
  if (sni <> '') and not IsIpText(sni) then
    exts := exts + Ext(0, B2(Length(sni) + 3) + B1(0) + B2(Length(sni)) + sni);
  // supported_groups: x25519, P-256, P-384, P-521
  exts := exts + Ext(10, B2(8) + B2($001D) + B2($0017) + B2($0018) + B2($0019));
  // ec_point_formats: uncompressed
  exts := exts + Ext(11, B1(1) + B1(0));
  // signature_algorithms
  exts := exts + Ext(13, B2(22) + B2($0403) + B2($0503) + B2($0603) + B2($0804) + B2($0805) + B2($0806) +
    B2($0401) + B2($0501) + B2($0601) + B2($0201) + B2($0203));
  exts := exts + Ext(23, '');                 // extended_master_secret
  exts := exts + Ext($FF01, B1(0));           // renegotiation_info (rỗng)
  if Tls13 then
  begin
    exts := exts + Ext(43, B1(2) + B2(VER_13));                         // supported_versions: chỉ TLS 1.3
    exts := exts + Ext(45, B1(1) + B1(1));                              // psk_key_exchange_modes: psk_dhe_ke
    exts := exts + Ext(51, B2(36) + B2($001D) + B2(32) + RandBytes(32)); // key_share x25519 (khoá ngẫu nhiên)
  end;
  body := B2(IfThen(Tls13, VER_12, MaxVer)) + RandBytes(32) +
    B1(32) + RandBytes(32) +                  // session_id 32 byte (tương thích middlebox)
    B2(Length(cs)) + cs + B1(1) + B1(0) + B2(Length(exts)) + exts;
  body := B1(1) + B3(Length(body)) + body;    // Handshake: ClientHello
  Result := B1(22) + B2(VER_10) + B2(Length(body)) + body;
end;

type
  THelloResult = record
    Got: Boolean;          // có ServerHello
    Alert: Boolean;
    Version: Word;         // phiên bản máy chủ chọn
    Cipher: Word;
    Hrr: Boolean;
    Certs: array of RawByteString;
  end;

{ gửi ClientHello, đọc bản ghi handshake tới ServerHelloDone (TLS ≤ 1.2) hoặc ngay sau ServerHello (TLS 1.3) }
function DoHello(const Host: string; Ip: TIPv4; Port: Word; TimeoutMs: Integer; MaxVer: Word; Tls13: Boolean;
  WantCerts: Boolean; out H: THelloResult): Boolean;
var
  sk: TSock;
  hdr, rec, hs: RawByteString;
  t0: QWord;
  typ, rlen, p, mtype, mlen, q, e, elen, etype, clen, k, sidLen: Integer;
  done: Boolean;
  left: Integer;
begin
  Result := False;
  H.Got := False;
  H.Alert := False;
  H.Version := 0;
  H.Cipher := 0;
  H.Hrr := False;
  SetLength(H.Certs, 0);
  sk := SockConnect(Ip, Port, TimeoutMs);
  if sk = BAD_SOCK then
    Exit;
  try
    if not SockSendAll(sk, BuildHello(Host, MaxVer, Tls13)) then
      Exit;
    t0 := GetTickCount64;
    hs := '';
    done := False;
    while not done do
    begin
      left := TimeoutMs - Integer(GetTickCount64 - t0);
      if left <= 0 then
        Break;
      if not SockRecvExact(sk, 5, left, hdr) then
        Break;
      typ := Ord(hdr[1]);
      rlen := GetU16(hdr, 4);
      if (rlen <= 0) or (rlen > 18432) then
        Break;
      left := TimeoutMs - Integer(GetTickCount64 - t0);
      if (left <= 0) or not SockRecvExact(sk, rlen, left, rec) then
        Break;
      if typ = 21 then
      begin
        H.Alert := True;   // cảnh báo – thường là protocol_version / handshake_failure
        Break;
      end;
      if typ <> 22 then
        Break;             // ChangeCipherSpec / dữ liệu mã hoá (TLS 1.3) – không cần đọc tiếp
      hs := hs + rec;
      // tách các thông điệp handshake đã đủ
      p := 1;
      while (p + 3 <= Length(hs)) do
      begin
        mtype := Ord(hs[p]);
        mlen := GetU24(hs, p + 1);
        if p + 3 + mlen > Length(hs) then
          Break;           // chưa đủ – đọc thêm bản ghi
        q := p + 4;
        case mtype of
          2: begin         // ServerHello
               H.Got := True;
               H.Version := GetU16(hs, q);
               H.Hrr := CompareByte(hs[q + 2], HRR_RANDOM[0], 32) = 0;
               sidLen := Ord(hs[q + 34]);
               k := q + 35 + sidLen;
               H.Cipher := GetU16(hs, k);
               e := k + 3;   // bỏ cipher (2) + compression (1) → độ dài phần mở rộng
               elen := GetU16(hs, e);
               if elen > 0 then
               begin
                 e := e + 2;
                 while e + 3 < p + 4 + mlen do
                 begin
                   etype := GetU16(hs, e);
                   clen := GetU16(hs, e + 2);
                   if (etype = 43) and (clen = 2) then
                     H.Version := GetU16(hs, e + 4);   // supported_versions → phiên bản thật (TLS 1.3)
                   e := e + 4 + clen;
                 end;
               end;
               if (H.Version = VER_13) or not WantCerts then
                 done := True;
             end;
          11: begin        // Certificate (TLS ≤ 1.2: không mã hoá)
                clen := GetU24(hs, q);
                k := q + 3;
                while (k + 2 < q + 3 + clen) and (Length(H.Certs) < 10) do
                begin
                  e := GetU24(hs, k);
                  if (e <= 0) or (k + 3 + e > Length(hs) + 1) then
                    Break;
                  SetLength(H.Certs, Length(H.Certs) + 1);
                  H.Certs[High(H.Certs)] := Copy(hs, k + 3, e);
                  k := k + 3 + e;
                end;
              end;
          14: done := True;   // ServerHelloDone
        end;
        p := p + 4 + mlen;
        if done then
          Break;
      end;
      if p > 1 then
        Delete(hs, 1, p - 1);
    end;
    Result := H.Got;
  finally
    SockClose(sk);
  end;
end;

{ ================= ASN.1 / X.509 ================= }

type
  TTlv = record
    Tag: Byte;
    P: Integer;      // vị trí bắt đầu nội dung (1-based)
    Len: Integer;
    Next: Integer;   // vị trí ngay sau phần tử
  end;

function ReadTlv(const D: RawByteString; At, Limit: Integer; out T: TTlv): Boolean;
var
  n, i, l: Integer;
begin
  Result := False;
  if At + 1 > Limit then
    Exit;
  T.Tag := Ord(D[At]);
  l := Ord(D[At + 1]);
  T.P := At + 2;
  if l >= $80 then
  begin
    n := l and $7F;
    if (n = 0) or (n > 3) or (At + 1 + n > Limit) then
      Exit;
    l := 0;
    for i := 1 to n do
      l := (l shl 8) or Ord(D[At + 1 + i]);
    T.P := At + 2 + n;
  end;
  T.Len := l;
  T.Next := T.P + l;
  Result := T.Next <= Limit + 1;
end;

function OidText(const D: RawByteString; P, Len: Integer): string;
var
  i: Integer;
  v: QWord;
begin
  Result := '';
  if Len <= 0 then
    Exit;
  Result := IntToStr(Ord(D[P]) div 40) + '.' + IntToStr(Ord(D[P]) mod 40);
  v := 0;
  for i := P + 1 to P + Len - 1 do
  begin
    v := (v shl 7) or (Ord(D[i]) and $7F);
    if Ord(D[i]) and $80 = 0 then
    begin
      Result := Result + '.' + IntToStr(v);
      v := 0;
    end;
  end;
end;

function OidName(const Oid: string): string;
begin
  case Oid of
    '1.2.840.113549.1.1.1': Result := 'RSA';                          {noi18n}
    '1.2.840.113549.1.1.4': Result := 'md5WithRSAEncryption';         {noi18n}
    '1.2.840.113549.1.1.5': Result := 'sha1WithRSAEncryption';        {noi18n}
    '1.2.840.113549.1.1.10': Result := 'RSASSA-PSS';                  {noi18n}
    '1.2.840.113549.1.1.11': Result := 'sha256WithRSAEncryption';     {noi18n}
    '1.2.840.113549.1.1.12': Result := 'sha384WithRSAEncryption';     {noi18n}
    '1.2.840.113549.1.1.13': Result := 'sha512WithRSAEncryption';     {noi18n}
    '1.2.840.10045.2.1': Result := 'EC';                              {noi18n}
    '1.2.840.10045.4.1': Result := 'ecdsa-with-SHA1';                 {noi18n}
    '1.2.840.10045.4.3.2': Result := 'ecdsa-with-SHA256';             {noi18n}
    '1.2.840.10045.4.3.3': Result := 'ecdsa-with-SHA384';             {noi18n}
    '1.2.840.10045.4.3.4': Result := 'ecdsa-with-SHA512';             {noi18n}
    '1.2.840.10045.3.1.7': Result := 'P-256';                         {noi18n}
    '1.3.132.0.34': Result := 'P-384';                                {noi18n}
    '1.3.132.0.35': Result := 'P-521';                                {noi18n}
    '1.3.101.112': Result := 'Ed25519';                               {noi18n}
    '1.3.101.113': Result := 'Ed448';                                 {noi18n}
    '1.2.840.10040.4.1': Result := 'DSA';                             {noi18n}
    '1.2.840.10040.4.3': Result := 'dsa-with-SHA1';                   {noi18n}
  else
    Result := Oid;
  end;
end;

// Name: SEQUENCE OF SET OF SEQUENCE (OID, giá trị) → CN, O
procedure ParseName(const D: RawByteString; P, Len: Integer; out CN, O: string);
var
  st, sq, oid, val: TTlv;
  at, at2, lim: Integer;
  id: string;
begin
  CN := '';
  O := '';
  at := P;
  lim := P + Len - 1;
  while (at <= lim) and ReadTlv(D, at, lim, st) do
  begin
    at2 := st.P;
    while (at2 < st.Next) and ReadTlv(D, at2, st.Next - 1, sq) do
    begin
      if ReadTlv(D, sq.P, sq.Next - 1, oid) and (oid.Tag = 6) and ReadTlv(D, oid.Next, sq.Next - 1, val) then
      begin
        id := OidText(D, oid.P, oid.Len);
        if (id = '2.5.4.3') and (CN = '') then
          CN := Copy(D, val.P, val.Len)
        else if (id = '2.5.4.10') and (O = '') then
          O := Copy(D, val.P, val.Len);
      end;
      at2 := sq.Next;
    end;
    at := st.Next;
  end;
end;

function DerTime(const D: RawByteString; const T: TTlv): TDateTime;
var
  v: string;
  y, mo, dd, hh, mi, ss: Integer;
begin
  Result := 0;
  v := Copy(D, T.P, T.Len);
  if (T.Tag = $17) and (Length(v) >= 12) then
  begin
    y := StrToIntDef(Copy(v, 1, 2), 0);
    if y < 50 then
      y := y + 2000
    else
      y := y + 1900;
    Delete(v, 1, 2);
  end
  else if (T.Tag = $18) and (Length(v) >= 14) then
  begin
    y := StrToIntDef(Copy(v, 1, 4), 0);
    Delete(v, 1, 4);
  end
  else
    Exit;
  mo := StrToIntDef(Copy(v, 1, 2), 0);
  dd := StrToIntDef(Copy(v, 3, 2), 0);
  hh := StrToIntDef(Copy(v, 5, 2), 0);
  mi := StrToIntDef(Copy(v, 7, 2), 0);
  ss := StrToIntDef(Copy(v, 9, 2), 0);
  if not TryEncodeDateTime(y, mo, dd, hh, mi, ss, 0, Result) then
    Result := 0;
end;

{ số bit của số nguyên lớn (bỏ byte 0 dẫn đầu) }
function IntBits(const D: RawByteString; P, Len: Integer): Integer;
var
  b: Byte;
begin
  while (Len > 0) and (D[P] = #0) do
  begin
    Inc(P);
    Dec(Len);
  end;
  if Len = 0 then
    Exit(0);
  Result := (Len - 1) * 8;
  b := Ord(D[P]);
  while b <> 0 do
  begin
    Inc(Result);
    b := b shr 1;
  end;
end;

function IpBytesText(const D: RawByteString; P, Len: Integer): string;
var
  i: Integer;
begin
  Result := '';
  if Len = 4 then
    Result := Format('%d.%d.%d.%d', [Ord(D[P]), Ord(D[P + 1]), Ord(D[P + 2]), Ord(D[P + 3])])
  else if Len = 16 then
    for i := 0 to 7 do
      Result := Result + IfThen(i > 0, ':', '') + LowerCase(IntToHex(GetU16(D, P + i * 2), 1));
end;

{ phân tích chứng chỉ lá; False nếu không đọc được cấu trúc }
function ParseCert(const D: RawByteString; var R: TTlsInfo): Boolean;
var
  cert, tbs, el, alg, oid, v1, v2, spki, bits, inner, ex, exs, eoid, eval, gn: TTlv;
  at, lim, at2: Integer;
  keyAlg, s1, s2: string;
  sub, iss: RawByteString;
begin
  Result := False;
  if not ReadTlv(D, 1, Length(D), cert) or (cert.Tag <> $30) then
    Exit;
  if not ReadTlv(D, cert.P, cert.Next - 1, tbs) or (tbs.Tag <> $30) then
    Exit;
  // thuật toán chữ ký (ngoài tbs)
  if ReadTlv(D, tbs.Next, cert.Next - 1, alg) and ReadTlv(D, alg.P, alg.Next - 1, oid) and (oid.Tag = 6) then
    R.SigAlg := OidName(OidText(D, oid.P, oid.Len));
  lim := tbs.Next - 1;
  at := tbs.P;
  if not ReadTlv(D, at, lim, el) then
    Exit;
  if el.Tag = $A0 then        // [0] version
  begin
    at := el.Next;
    if not ReadTlv(D, at, lim, el) then
      Exit;
  end;
  at := el.Next;              // bỏ serialNumber
  if not ReadTlv(D, at, lim, el) then   // signature AlgorithmIdentifier
    Exit;
  at := el.Next;
  if not ReadTlv(D, at, lim, el) then   // issuer
    Exit;
  ParseName(D, el.P, el.Len, s1, s2);
  R.Issuer := s1;
  R.IssuerOrg := s2;
  iss := Copy(D, el.P, el.Len);
  at := el.Next;
  if not ReadTlv(D, at, lim, el) then   // validity
    Exit;
  if ReadTlv(D, el.P, el.Next - 1, v1) and ReadTlv(D, v1.Next, el.Next - 1, v2) then
  begin
    R.NotBefore := DerTime(D, v1);
    R.NotAfter := DerTime(D, v2);
  end;
  at := el.Next;
  if not ReadTlv(D, at, lim, el) then   // subject
    Exit;
  ParseName(D, el.P, el.Len, s1, s2);
  R.Subject := s1;
  R.SubjectOrg := s2;
  sub := Copy(D, el.P, el.Len);
  R.SelfSigned := sub = iss;
  at := el.Next;
  // SubjectPublicKeyInfo
  if ReadTlv(D, at, lim, spki) and ReadTlv(D, spki.P, spki.Next - 1, alg) and
    ReadTlv(D, alg.P, alg.Next - 1, oid) then
  begin
    keyAlg := OidName(OidText(D, oid.P, oid.Len));
    R.KeyInfo := keyAlg;
    if (keyAlg = 'RSA') and ReadTlv(D, alg.Next, spki.Next - 1, bits) and (bits.Tag = 3) and
      ReadTlv(D, bits.P + 1, bits.Next - 1, inner) and ReadTlv(D, inner.P, inner.Next - 1, el) then
      R.KeyInfo := Format('RSA %d bit', [IntBits(D, el.P, el.Len)])   {noi18n}
    else if (keyAlg = 'EC') and ReadTlv(D, oid.Next, alg.Next - 1, el) and (el.Tag = 6) then
      R.KeyInfo := 'EC ' + OidName(OidText(D, el.P, el.Len));
    at := spki.Next;
  end;
  // phần mở rộng [3] → SAN
  R.SANs := '';
  while (at <= lim) and ReadTlv(D, at, lim, el) do
  begin
    if (el.Tag = $A3) and ReadTlv(D, el.P, el.Next - 1, exs) then
    begin
      at2 := exs.P;
      while (at2 < exs.Next) and ReadTlv(D, at2, exs.Next - 1, ex) do
      begin
        if ReadTlv(D, ex.P, ex.Next - 1, eoid) and (OidText(D, eoid.P, eoid.Len) = '2.5.29.17') then
        begin
          eval := eoid;
          // bỏ qua cờ critical (BOOLEAN) nếu có
          while ReadTlv(D, eval.Next, ex.Next - 1, eval) and (eval.Tag <> 4) do ;
          if (eval.Tag = 4) and ReadTlv(D, eval.P, eval.Next - 1, inner) then
          begin
            at := inner.P;
            while (at < inner.Next) and ReadTlv(D, at, inner.Next - 1, gn) do
            begin
              if gn.Tag = $82 then
                R.SANs := R.SANs + IfThen(R.SANs <> '', ', ', '') + Copy(D, gn.P, gn.Len)
              else if gn.Tag = $87 then
                R.SANs := R.SANs + IfThen(R.SANs <> '', ', ', '') + IpBytesText(D, gn.P, gn.Len);
              at := gn.Next;
            end;
          end;
        end;
        at2 := ex.Next;
      end;
    end;
    at := el.Next;
  end;
  Result := True;
end;

{ ================= tên máy ================= }

function TlsNameMatch(const Host, Pattern: string): Boolean;
var
  h, p, rest: string;
  k: Integer;
begin
  h := LowerCase(Trim(Host));
  p := LowerCase(Trim(Pattern));
  if (h = '') or (p = '') then
    Exit(False);
  if h = p then
    Exit(True);
  if (Copy(p, 1, 2) = '*.') and not IsIpText(h) then
  begin
    k := Pos('.', h);
    if k <= 1 then
      Exit(False);
    rest := Copy(h, k + 1, MaxInt);
    Result := (rest = Copy(p, 3, MaxInt)) and (Pos('.', rest) > 0);
  end
  else
    Result := False;
end;

function CheckHost(const Host: string; const R: TTlsInfo): Boolean;
var
  parts: TStringArray;
  i: Integer;
begin
  Result := False;
  if Trim(Host) = '' then
    Exit;
  if R.SANs <> '' then
  begin
    parts := R.SANs.Split([',']);
    for i := 0 to High(parts) do
      if TlsNameMatch(Host, parts[i]) then
        Exit(True);
  end
  else
    Result := TlsNameMatch(Host, R.Subject);   // chứng chỉ cũ không có SAN
end;

function UtcNow: TDateTime;
begin
  Result := LocalTimeToUniversal(Now);
end;

function TlsVersionsText(const R: TTlsInfo): string;
begin
  Result := '';
  if R.V10 then
    Result := Result + 'TLS 1.0, ';   {noi18n}
  if R.V11 then
    Result := Result + 'TLS 1.1, ';   {noi18n}
  if R.V12 then
    Result := Result + 'TLS 1.2, ';   {noi18n}
  if R.V13 then
    Result := Result + 'TLS 1.3, ';   {noi18n}
  if Result <> '' then
    SetLength(Result, Length(Result) - 2);
end;

{ ================= curl (máy chủ chỉ có TLS 1.3) ================= }

function MonthNo(const M: string): Integer;
const
  MS = 'janfebmaraprmayjunjulaugsepoctnovdec';   {noi18n}
begin
  Result := (Pos(LowerCase(Copy(M, 1, 3)), MS) + 2) div 3;
end;

{ "Dec 11 08:00:00 2027 GMT" → TDateTime UTC }
function CurlDate(const V: string): TDateTime;
var
  parts: TStringArray;
  tm: TStringArray;
  mo: Integer;
begin
  Result := 0;
  parts := DelSpace1(Trim(V)).Split([' ']);
  if Length(parts) < 4 then
    Exit;
  mo := MonthNo(parts[0]);
  tm := parts[2].Split([':']);
  if (mo < 1) or (Length(tm) < 3) then
    Exit;
  if not TryEncodeDateTime(StrToIntDef(parts[3], 0), mo, StrToIntDef(parts[1], 0), StrToIntDef(tm[0], 0),
    StrToIntDef(tm[1], 0), StrToIntDef(tm[2], 0), 0, Result) then
    Result := 0;
end;

{ lấy giá trị trường "CN=" / "O=" từ dòng subject của curl: "CN=example.com; O=Ví dụ" hoặc "/CN=…" }
function DnField(const Dn, Key: string): string;
var
  parts: TStringArray;
  i: Integer;
  v: string;
begin
  Result := '';
  parts := StringReplace(Dn, '/', ';', [rfReplaceAll]).Split([';', ',']);
  for i := 0 to High(parts) do
  begin
    v := Trim(parts[i]);
    if SameText(Copy(v, 1, Length(Key) + 1), Key + '=') then
      Exit(Trim(Copy(v, Length(Key) + 2, MaxInt)));
  end;
end;

function CurlCertInfo(const Host: string; Ip: TIPv4; Port: Word; var R: TTlsInfo): Boolean;
var
  exe, outp, ln, h, val: string;
  sl: TStringList;
  i, k: Integer;
begin
  Result := False;
  exe := FindTool('curl');
  if exe = '' then
    Exit;
  h := Trim(Host);
  if h = '' then
    h := IpToStr(Ip);
  try
    // -k: chỉ đọc thông tin chứng chỉ (chứng chỉ tự ký vẫn đọc được); --resolve: đúng địa chỉ đã chọn, giữ SNI;
    // --noproxy: nối thẳng tới máy trong mạng (không qua proxy của hệ thống)
    RunCapture(exe, ['-vkI', '--max-time', '8', '--noproxy', '*', '--resolve', h + ':' + IntToStr(Port) + ':' + IpToStr(Ip),
      'https://' + h + ':' + IntToStr(Port) + '/'], outp, 10000);   {noi18n}
  except
    Exit;
  end;
  sl := TStringList.Create;
  try
    sl.Text := outp;
    for i := 0 to sl.Count - 1 do
    begin
      ln := Trim(sl[i]);
      if (ln = '') or (ln[1] <> '*') then
        Continue;
      ln := Trim(Copy(ln, 2, MaxInt));
      k := Pos(':', ln);
      if k <= 0 then
        Continue;
      val := Trim(Copy(ln, k + 1, MaxInt));
      case LowerCase(Copy(ln, 1, k - 1)) of
        'subject': begin
                     R.Subject := DnField(val, 'CN');
                     R.SubjectOrg := DnField(val, 'O');
                     Result := True;
                   end;
        'issuer': begin
                    R.Issuer := DnField(val, 'CN');
                    R.IssuerOrg := DnField(val, 'O');
                  end;
        'start date': R.NotBefore := CurlDate(val);
        'expire date': begin
                         R.NotAfter := CurlDate(val);
                         Result := True;
                       end;
        'subjectaltname': ;   // curl chỉ in "host matched" – không có danh sách
      end;
      if Pos('subjectaltname: host', LowerCase(ln)) = 1 then
        R.HostMatch := Pos('matched', LowerCase(ln)) > 0;
    end;
  finally
    sl.Free;
  end;
  if Result then
    R.SelfSigned := (R.Subject <> '') and (R.Subject = R.Issuer) and (R.SubjectOrg = R.IssuerOrg);
end;

{ ================= thăm dò ================= }

function TlsProbe(const Host: string; Ip: TIPv4; Port: Word; TimeoutMs: Integer; out R: TTlsInfo;
  ProbeVersions: Boolean): Boolean;
var
  h12, hx: THelloResult;
  i: Integer;
  best: Word;
  bestCipher: Word;
  certRead: Boolean;
begin
  SockInit;
  Finalize(R);
  FillChar(R, SizeOf(R), 0);
  best := 0;
  bestCipher := 0;
  certRead := False;
  // 1) TLS ≤ 1.2: đọc chứng chỉ (không mã hoá)
  if DoHello(Host, Ip, Port, TimeoutMs, VER_12, False, True, h12) then
  begin
    case h12.Version of
      VER_10: R.V10 := True;
      VER_11: R.V11 := True;
      VER_12: R.V12 := True;
    end;
    best := h12.Version;
    bestCipher := h12.Cipher;
    R.ChainLen := Length(h12.Certs);
    if (Length(h12.Certs) > 0) and ParseCert(h12.Certs[0], R) then
      certRead := True;
    // chuỗi 1 chứng chỉ mà nơi cấp khác chủ thể – vẫn ghi đúng là không tự ký
  end;
  // 2) TLS 1.3
  if (ProbeVersions or (best = 0)) and DoHello(Host, Ip, Port, TimeoutMs, VER_13, True, False, hx) and
    (hx.Version = VER_13) then
  begin
    R.V13 := True;
    best := VER_13;
    bestCipher := hx.Cipher;
  end;
  // 3) TLS 1.0 / 1.1 (giới hạn phiên bản tối đa)
  if ProbeVersions and (best <> 0) then
    for i := 0 to 1 do
    begin
      if (i = 0) and R.V11 then
        Continue;
      if (i = 1) and R.V10 then
        Continue;
      if DoHello(Host, Ip, Port, TimeoutMs, IfThen(i = 0, VER_11, VER_10), False, False, hx) then
        case hx.Version of
          VER_10: R.V10 := True;
          VER_11: R.V11 := True;
        end;
    end;
  if best = 0 then
  begin
    R.Err := _('Không bắt tay TLS được (cổng không phải TLS, máy chủ từ chối hoặc hết thời gian)');
    Exit(False);
  end;
  R.Ok := True;
  R.Version := VerName(best);
  R.Cipher := CipherName(bestCipher);
  if certRead then
    R.HostMatch := CheckHost(Host, R)
  else if R.V13 then
  begin
    // chứng chỉ TLS 1.3 đã mã hoá → nhờ curl (nếu có)
    if not CurlCertInfo(Host, Ip, Port, R) then
      R.Err := _('Máy chủ chỉ dùng TLS 1.3 – chứng chỉ được mã hoá, không đọc được (máy không có curl hoặc curl không in thông tin chứng chỉ)')
    else
      R.Err := _('Thông tin chứng chỉ đọc qua curl (TLS 1.3) – không có danh sách SAN, thuật toán, khoá');
  end;
  if R.NotAfter > 0 then
    R.DaysLeft := Floor(R.NotAfter - UtcNow)
  else
    R.DaysLeft := 0;
  Result := True;
end;

{ ================= in kết quả ================= }

procedure RunTlsCheck(const Target: string; Emit: TEmitProc);
var
  t, host: string;
  port: Word;
  ip: TIPv4;
  r: TTlsInfo;
  k: Integer;
  notes: TStringList;

  procedure Line(const V: string);
  begin
    if Assigned(Emit) then
      Emit(V);
  end;

  function Yes(B: Boolean): string;
  begin
    Result := IfThen(B, _('có'), _('không'));
  end;

begin
  t := Trim(Target);
  port := 443;
  if Pos('://', t) > 0 then
    t := Copy(t, Pos('://', t) + 3, MaxInt);
  k := Pos('/', t);
  if k > 0 then
    t := Copy(t, 1, k - 1);
  k := Pos('@', t);
  if k > 0 then
    t := Copy(t, k + 1, MaxInt);
  host := t;
  k := RPos(':', t);
  if k > 0 then
  begin
    port := StrToIntDef(Copy(t, k + 1, MaxInt), 0);
    host := Copy(t, 1, k - 1);
  end;
  if (host = '') or (port = 0) then
  begin
    Line(_('Địa chỉ không hợp lệ – dùng dạng tên-máy, tên-máy:cổng hoặc https://tên-máy/'));
    Exit;
  end;
  if SameText(host, 'localhost') then
    ip := $7F000001
  else if not ResolveHost(host, ip) then
  begin
    Line(Format(_('Không phân giải được tên %s'), [host]));
    Exit;
  end;
  Line(Format(_('Kiểm tra TLS %s:%d (%s)…'), [host, port, IpToStr(ip)]));
  if not TlsProbe(host, ip, port, 4000, r, True) then
  begin
    Line('  ' + r.Err);
    Exit;
  end;
  notes := TStringList.Create;
  try
    Line('');
    Line(_('Phiên bản hỗ trợ') + ':');
    Line('  TLS 1.0  ' + IfThen(r.V10, _('BẬT – cũ, nên tắt'), _('tắt')));   {noi18n}
    Line('  TLS 1.1  ' + IfThen(r.V11, _('BẬT – cũ, nên tắt'), _('tắt')));   {noi18n}
    Line('  TLS 1.2  ' + IfThen(r.V12, _('bật'), _('tắt')));                 {noi18n}
    Line('  TLS 1.3  ' + IfThen(r.V13, _('bật'), _('tắt')));                 {noi18n}
    Line(Format(_('Bắt tay tốt nhất: %s · %s'), [r.Version, r.Cipher]));
    Line('');
    Line(_('Chứng chỉ') + ':');
    if r.Subject <> '' then
      Line('  ' + _('Chủ thể') + ': ' + r.Subject + IfThen(r.SubjectOrg <> '', ' (' + r.SubjectOrg + ')', ''));
    if r.Issuer <> '' then
      Line('  ' + _('Nơi cấp') + ': ' + r.Issuer + IfThen(r.IssuerOrg <> '', ' (' + r.IssuerOrg + ')', ''));
    if r.NotBefore > 0 then
      Line('  ' + _('Hiệu lực từ') + ': ' + FormatDateTime('dd"/"mm"/"yyyy', r.NotBefore));
    if r.NotAfter > 0 then
    begin
      if r.DaysLeft < 0 then
        Line('  ' + _('Hết hạn') + ': ' + FormatDateTime('dd"/"mm"/"yyyy', r.NotAfter) + ' – ' +
          Format(_('ĐÃ HẾT HẠN %d ngày'), [-r.DaysLeft]))
      else
        Line('  ' + _('Hết hạn') + ': ' + FormatDateTime('dd"/"mm"/"yyyy', r.NotAfter) + ' – ' +
          Format(_('còn %d ngày'), [r.DaysLeft]));
    end;
    if r.SANs <> '' then
      Line('  SAN: ' + r.SANs);   {noi18n}
    if r.SigAlg <> '' then
      Line('  ' + _('Thuật toán chữ ký') + ': ' + r.SigAlg);
    if r.KeyInfo <> '' then
      Line('  ' + _('Khoá công khai') + ': ' + r.KeyInfo);
    if r.ChainLen > 0 then
      Line('  ' + _('Số chứng chỉ trong chuỗi') + ': ' + IntToStr(r.ChainLen));
    if (r.Subject <> '') or (r.SANs <> '') then
    begin
      Line('  ' + _('Tự ký') + ': ' + Yes(r.SelfSigned));
      if r.ChainLen > 0 then   // thông tin từ curl (TLS 1.3) không có SAN – không kết luận
        Line('  ' + Format(_('Tên %s khớp chứng chỉ'), [host]) + ': ' + Yes(r.HostMatch));
    end;
    if r.Err <> '' then
      Line('  ' + r.Err);
    // nhận xét / khuyến nghị
    if r.V10 or r.V11 then
      notes.Add(_('Tắt TLS 1.0 / 1.1 (lỗi thời, trình duyệt đã bỏ) – chỉ giữ TLS 1.2 và 1.3.'));
    if not r.V13 then
      notes.Add(_('Nên bật TLS 1.3 (nhanh và an toàn hơn) nếu phần mềm máy chủ hỗ trợ.'));
    if r.NotAfter > 0 then
    begin
      if r.DaysLeft < 0 then
        notes.Add(_('Chứng chỉ đã hết hạn – gia hạn / cấp lại ngay.'))
      else if r.DaysLeft < 30 then
        notes.Add(_('Chứng chỉ sắp hết hạn (dưới 30 ngày) – lên lịch gia hạn, nên tự động hoá (VD ACME / Let''s Encrypt).'));
    end;
    if r.SelfSigned then
      notes.Add(_('Chứng chỉ tự ký – trình duyệt sẽ cảnh báo; dùng chứng chỉ của CA nội bộ hoặc CA công cộng.'));
    if (r.ChainLen > 0) and not r.HostMatch and not IsIpText(host) then
      notes.Add(_('Tên máy không khớp chứng chỉ – cấp lại chứng chỉ có đúng tên trong SAN.'));
    if Pos('sha1', LowerCase(r.SigAlg)) > 0 then
      notes.Add(_('Chữ ký SHA-1 đã yếu – cấp lại chứng chỉ dùng SHA-256 trở lên.'));
    if (Pos('md5', LowerCase(r.SigAlg)) > 0) then
      notes.Add(_('Chữ ký MD5 không an toàn – cấp lại chứng chỉ ngay.'));
    if (Copy(r.KeyInfo, 1, 4) = 'RSA ') and (StrToIntDef(Copy(r.KeyInfo, 5, Pos(' bit', r.KeyInfo) - 5), 4096) < 2048) then
      notes.Add(_('Khoá RSA dưới 2048 bit – tạo khoá mới ít nhất 2048 bit.'));
    if Pos('CBC3', r.Cipher) + Pos('RC4', r.Cipher) > 0 then
      notes.Add(_('Bộ mã cũ (3DES / RC4) đang được chọn – ưu tiên AES-GCM / ChaCha20.'));
    Line('');
    Line(_('Nhận xét') + ':');
    if notes.Count = 0 then
      Line('  ' + _('Không thấy vấn đề – cấu hình TLS ổn.'))
    else
      for k := 0 to notes.Count - 1 do
        Line('  - ' + notes[k]);
  finally
    notes.Free;
  end;
end;

initialization
  Randomize;
end.
