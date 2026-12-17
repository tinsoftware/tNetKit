{ tNetKit – mật mã cho SNMPv3 USM (RFC 3414, RFC 3826, RFC 7860): băm SHA-1 / SHA-256 dạng byte, HMAC,
  khoá từ mật khẩu (password-to-key + localize theo engineID), AES-128 (FIPS-197, chỉ chiều mã hoá – đủ cho CFB128).
  Không dùng thư viện SSL ngoài. Không phụ thuộc LCL. }
unit tnk_snmpsec;

{$mode objfpc}{$H+}
{$R-}{$Q-}

interface

uses
  Classes, SysUtils;

type
  TAuthProto = (apNone, apSha1, apSha256);   // HMAC-SHA-96 · HMAC-192-SHA-256 (MD5 cũ: không hỗ trợ)
  TPrivProto = (ppNone, ppAes128);           // AES-128-CFB (DES cũ: không hỗ trợ)

function Sha1Raw(const Data: RawByteString): RawByteString;
function Sha256Raw(const Data: RawByteString): RawByteString;
function HashRaw(P: TAuthProto; const Data: RawByteString): RawByteString;
function Hmac(P: TAuthProto; const Key, Data: RawByteString): RawByteString;
{ độ dài mã xác thực trong gói: 12 (SHA-1) · 24 (SHA-256) }
function AuthLen(P: TAuthProto): Integer;
{ RFC 3414 A.2: Ku = băm 1 MB mật khẩu lặp lại; Kul = băm(Ku · engineID · Ku) }
function PasswordToKey(P: TAuthProto; const Password: string): RawByteString;
function LocalizeKey(P: TAuthProto; const Ku, EngineId: RawByteString): RawByteString;
{ AES-128 CFB128 (RFC 3826): Key 16 byte, IV 16 byte }
function AesCfbDecrypt(const Key, IV, Data: RawByteString): RawByteString;
function AesCfbEncrypt(const Key, IV, Data: RawByteString): RawByteString;
{ mã hoá một khối 16 byte (để kiểm thử theo FIPS-197) }
function AesEncryptBlock(const Key, Block: RawByteString): RawByteString;
function AuthProtoName(P: TAuthProto): string;
function PrivProtoName(P: TPrivProto): string;
function ParseAuthProto(const S: string; out P: TAuthProto): Boolean;
function ParsePrivProto(const S: string; out P: TPrivProto): Boolean;
function HexOf(const B: RawByteString): string;
function HexToRaw(const H: string): RawByteString;

implementation

uses
  sha1, tkit_sha256;

function HexOf(const B: RawByteString): string;
const
  HX: array[0..15] of Char = '0123456789abcdef';
var
  i: Integer;
begin
  SetLength(Result, Length(B) * 2);
  for i := 1 to Length(B) do
  begin
    Result[i * 2 - 1] := HX[Ord(B[i]) shr 4];
    Result[i * 2] := HX[Ord(B[i]) and 15];
  end;
end;

function HexToRaw(const H: string): RawByteString;
var
  i: Integer;
begin
  SetLength(Result, Length(H) div 2);
  for i := 1 to Length(Result) do
    Result[i] := AnsiChar(StrToInt('$' + Copy(H, i * 2 - 1, 2)));
end;

function Sha1Raw(const Data: RawByteString): RawByteString;
var
  d: TSHA1Digest;
begin
  if Data = '' then
    d := SHA1String('')
  else
    d := SHA1Buffer(Data[1], Length(Data));
  SetLength(Result, SizeOf(d));
  Move(d, Result[1], SizeOf(d));
end;

function Sha256Raw(const Data: RawByteString): RawByteString;
var
  c: TSha256Ctx;
begin
  c.Init;
  if Data <> '' then
    c.Update(Data[1], Length(Data));
  Result := HexToRaw(c.Final);
end;

function HashRaw(P: TAuthProto; const Data: RawByteString): RawByteString;
begin
  if P = apSha256 then
    Result := Sha256Raw(Data)
  else
    Result := Sha1Raw(Data);
end;

function Hmac(P: TAuthProto; const Key, Data: RawByteString): RawByteString;
var
  k, ip, op: RawByteString;
  i: Integer;
begin
  k := Key;
  if Length(k) > 64 then
    k := HashRaw(P, k);
  k := k + StringOfChar(#0, 64 - Length(k));
  SetLength(ip, 64);
  SetLength(op, 64);
  for i := 1 to 64 do
  begin
    ip[i] := AnsiChar(Ord(k[i]) xor $36);
    op[i] := AnsiChar(Ord(k[i]) xor $5C);
  end;
  Result := HashRaw(P, op + HashRaw(P, ip + Data));
end;

function AuthLen(P: TAuthProto): Integer;
begin
  case P of
    apSha1: Result := 12;
    apSha256: Result := 24;
  else
    Result := 0;
  end;
end;

function PasswordToKey(P: TAuthProto; const Password: string): RawByteString;
const
  TOTAL = 1048576;
var
  buf: RawByteString;
  i, n, pl: Integer;
  c1: TSHA1Context;
  d1: TSHA1Digest;
  c2: TSha256Ctx;
begin
  Result := '';
  pl := Length(Password);
  if pl = 0 then
    Exit;
  { 1 MB = 16384 khối 64 byte lấy vòng từ mật khẩu }
  SetLength(buf, 64);
  n := 0;
  if P = apSha256 then
    c2.Init
  else
    SHA1Init(c1);
  while n < TOTAL do
  begin
    for i := 1 to 64 do
      buf[i] := Password[((n + i - 1) mod pl) + 1];
    if P = apSha256 then
      c2.Update(buf[1], 64)
    else
      SHA1Update(c1, buf[1], 64);
    Inc(n, 64);
  end;
  if P = apSha256 then
    Result := HexToRaw(c2.Final)
  else
  begin
    SHA1Final(c1, d1);
    SetLength(Result, SizeOf(d1));
    Move(d1, Result[1], SizeOf(d1));
  end;
end;

function LocalizeKey(P: TAuthProto; const Ku, EngineId: RawByteString): RawByteString;
begin
  Result := HashRaw(P, Ku + EngineId + Ku);
end;

{ ---------- AES-128 (FIPS-197) ---------- }

const
  SBOX: array[0..255] of Byte = (
    $63, $7c, $77, $7b, $f2, $6b, $6f, $c5, $30, $01, $67, $2b, $fe, $d7, $ab, $76,
    $ca, $82, $c9, $7d, $fa, $59, $47, $f0, $ad, $d4, $a2, $af, $9c, $a4, $72, $c0,
    $b7, $fd, $93, $26, $36, $3f, $f7, $cc, $34, $a5, $e5, $f1, $71, $d8, $31, $15,
    $04, $c7, $23, $c3, $18, $96, $05, $9a, $07, $12, $80, $e2, $eb, $27, $b2, $75,
    $09, $83, $2c, $1a, $1b, $6e, $5a, $a0, $52, $3b, $d6, $b3, $29, $e3, $2f, $84,
    $53, $d1, $00, $ed, $20, $fc, $b1, $5b, $6a, $cb, $be, $39, $4a, $4c, $58, $cf,
    $d0, $ef, $aa, $fb, $43, $4d, $33, $85, $45, $f9, $02, $7f, $50, $3c, $9f, $a8,
    $51, $a3, $40, $8f, $92, $9d, $38, $f5, $bc, $b6, $da, $21, $10, $ff, $f3, $d2,
    $cd, $0c, $13, $ec, $5f, $97, $44, $17, $c4, $a7, $7e, $3d, $64, $5d, $19, $73,
    $60, $81, $4f, $dc, $22, $2a, $90, $88, $46, $ee, $b8, $14, $de, $5e, $0b, $db,
    $e0, $32, $3a, $0a, $49, $06, $24, $5c, $c2, $d3, $ac, $62, $91, $95, $e4, $79,
    $e7, $c8, $37, $6d, $8d, $d5, $4e, $a9, $6c, $56, $f4, $ea, $65, $7a, $ae, $08,
    $ba, $78, $25, $2e, $1c, $a6, $b4, $c6, $e8, $dd, $74, $1f, $4b, $bd, $8b, $8a,
    $70, $3e, $b5, $66, $48, $03, $f6, $0e, $61, $35, $57, $b9, $86, $c1, $1d, $9e,
    $e1, $f8, $98, $11, $69, $d9, $8e, $94, $9b, $1e, $87, $e9, $ce, $55, $28, $df,
    $8c, $a1, $89, $0d, $bf, $e6, $42, $68, $41, $99, $2d, $0f, $b0, $54, $bb, $16);
  RCON: array[1..10] of Byte = ($01, $02, $04, $08, $10, $20, $40, $80, $1b, $36);

type
  TAesKey = array[0..175] of Byte;   // 11 khoá vòng × 16 byte
  TBlock16 = array[0..15] of Byte;

procedure ExpandKey(const Key: RawByteString; out W: TAesKey);
var
  i: Integer;
  t: array[0..3] of Byte;
  b: Byte;
begin
  for i := 0 to 15 do
    W[i] := Ord(Key[i + 1]);
  i := 16;
  while i < 176 do
  begin
    t[0] := W[i - 4];
    t[1] := W[i - 3];
    t[2] := W[i - 2];
    t[3] := W[i - 1];
    if i mod 16 = 0 then
    begin
      b := t[0];
      t[0] := SBOX[t[1]] xor RCON[i div 16];
      t[1] := SBOX[t[2]];
      t[2] := SBOX[t[3]];
      t[3] := SBOX[b];
    end;
    W[i] := W[i - 16] xor t[0];
    W[i + 1] := W[i - 15] xor t[1];
    W[i + 2] := W[i - 14] xor t[2];
    W[i + 3] := W[i - 13] xor t[3];
    Inc(i, 4);
  end;
end;

function XTime(X: Byte): Byte; inline;
begin
  if X and $80 <> 0 then
    Result := Byte((X shl 1) xor $1b)
  else
    Result := Byte(X shl 1);
end;

procedure EncBlock(const W: TAesKey; var S: TBlock16);
var
  r, c, i: Integer;
  t: TBlock16;
  a0, a1, a2, a3, x: Byte;
begin
  for i := 0 to 15 do
    S[i] := S[i] xor W[i];
  for r := 1 to 10 do
  begin
    { SubBytes + ShiftRows (trạng thái lưu theo cột: S[c*4 + hàng]) }
    for c := 0 to 3 do
      for i := 0 to 3 do
        t[c * 4 + i] := SBOX[S[((c + i) mod 4) * 4 + i]];
    { MixColumns (bỏ ở vòng cuối) }
    if r < 10 then
      for c := 0 to 3 do
      begin
        a0 := t[c * 4];
        a1 := t[c * 4 + 1];
        a2 := t[c * 4 + 2];
        a3 := t[c * 4 + 3];
        x := a0 xor a1 xor a2 xor a3;
        t[c * 4] := a0 xor x xor XTime(a0 xor a1);
        t[c * 4 + 1] := a1 xor x xor XTime(a1 xor a2);
        t[c * 4 + 2] := a2 xor x xor XTime(a2 xor a3);
        t[c * 4 + 3] := a3 xor x xor XTime(a3 xor a0);
      end;
    for i := 0 to 15 do
      S[i] := t[i] xor W[r * 16 + i];
  end;
end;

function AesEncryptBlock(const Key, Block: RawByteString): RawByteString;
var
  w: TAesKey;
  b: TBlock16;
begin
  ExpandKey(Key, w);
  Move(Block[1], b, 16);
  EncBlock(w, b);
  SetLength(Result, 16);
  Move(b, Result[1], 16);
end;

function AesCfb(const Key, IV, Data: RawByteString; Decrypt: Boolean): RawByteString;
var
  w: TAesKey;
  fb: TBlock16;
  i, j, n: Integer;
  c: Byte;
begin
  Result := '';
  if (Length(Key) < 16) or (Length(IV) < 16) then
    Exit;
  ExpandKey(Key, w);
  Move(IV[1], fb, 16);
  SetLength(Result, Length(Data));
  i := 0;
  while i < Length(Data) do
  begin
    EncBlock(w, fb);
    n := Length(Data) - i;
    if n > 16 then
      n := 16;
    for j := 0 to n - 1 do
    begin
      c := Ord(Data[i + j + 1]);
      Result[i + j + 1] := AnsiChar(c xor fb[j]);
      if Decrypt then
        fb[j] := c
      else
        fb[j] := Ord(Result[i + j + 1]);
    end;
    Inc(i, n);
  end;
end;

function AesCfbDecrypt(const Key, IV, Data: RawByteString): RawByteString;
begin
  Result := AesCfb(Key, IV, Data, True);
end;

function AesCfbEncrypt(const Key, IV, Data: RawByteString): RawByteString;
begin
  Result := AesCfb(Key, IV, Data, False);
end;

function AuthProtoName(P: TAuthProto): string;
begin
  case P of
    apSha1: Result := 'SHA';             {noi18n}
    apSha256: Result := 'SHA-256';       {noi18n}
  else
    Result := 'none';                    {noi18n}
  end;
end;

function PrivProtoName(P: TPrivProto): string;
begin
  if P = ppAes128 then
    Result := 'AES'                      {noi18n}
  else
    Result := 'none';                    {noi18n}
end;

function ParseAuthProto(const S: string; out P: TAuthProto): Boolean;
var
  u: string;
begin
  u := UpperCase(StringReplace(Trim(S), '-', '', [rfReplaceAll]));
  Result := True;
  if (u = '') or (u = 'NONE') then
    P := apNone
  else if (u = 'SHA') or (u = 'SHA1') then
    P := apSha1
  else if (u = 'SHA256') or (u = 'SHA2') then
    P := apSha256
  else
  begin
    P := apNone;
    Result := False;
  end;
end;

function ParsePrivProto(const S: string; out P: TPrivProto): Boolean;
var
  u: string;
begin
  u := UpperCase(StringReplace(Trim(S), '-', '', [rfReplaceAll]));
  Result := True;
  if (u = '') or (u = 'NONE') then
    P := ppNone
  else if (u = 'AES') or (u = 'AES128') then
    P := ppAes128
  else
  begin
    P := ppNone;
    Result := False;
  end;
end;

end.
