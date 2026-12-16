{ tKit – xác minh chữ ký Ed25519 (RFC 8032) + SHA-512, thuần Pascal.
  Dùng để kiểm tra mã kích hoạt Pro (chỉ XÁC MINH – app không bao giờ giữ khoá bí mật).
  Unit CHUNG các app máy tính tinsoftware: bản gốc ở tFolderAudit, chép y nguyên sang tNetKit… (sửa ở đây rồi chép).
  Số học trường mod 2^255-19 theo cách biểu diễn 16 × 16 bit (kiểu TweetNaCl, miền công cộng). }
unit tkit_ed25519;

{$mode objfpc}{$H+}
{$R-}{$Q-}

interface

uses
  SysUtils;

type
  TBytes32 = array[0..31] of Byte;
  TBytes64 = array[0..63] of Byte;

function Sha512(const Data: RawByteString): TBytes64;
{ Chữ ký Sig (64 byte) của thông điệp Msg có khớp khoá công khai Pk (32 byte) không. }
function Ed25519Verify(const Msg: RawByteString; const Sig: TBytes64; const Pk: TBytes32): Boolean;

implementation

{ ---------------- SHA-512 (FIPS 180-4) ---------------- }

const
  K512: array[0..79] of QWord = (
    QWord($428a2f98d728ae22), QWord($7137449123ef65cd), QWord($b5c0fbcfec4d3b2f), QWord($e9b5dba58189dbbc),
    QWord($3956c25bf348b538), QWord($59f111f1b605d019), QWord($923f82a4af194f9b), QWord($ab1c5ed5da6d8118),
    QWord($d807aa98a3030242), QWord($12835b0145706fbe), QWord($243185be4ee4b28c), QWord($550c7dc3d5ffb4e2),
    QWord($72be5d74f27b896f), QWord($80deb1fe3b1696b1), QWord($9bdc06a725c71235), QWord($c19bf174cf692694),
    QWord($e49b69c19ef14ad2), QWord($efbe4786384f25e3), QWord($0fc19dc68b8cd5b5), QWord($240ca1cc77ac9c65),
    QWord($2de92c6f592b0275), QWord($4a7484aa6ea6e483), QWord($5cb0a9dcbd41fbd4), QWord($76f988da831153b5),
    QWord($983e5152ee66dfab), QWord($a831c66d2db43210), QWord($b00327c898fb213f), QWord($bf597fc7beef0ee4),
    QWord($c6e00bf33da88fc2), QWord($d5a79147930aa725), QWord($06ca6351e003826f), QWord($142929670a0e6e70),
    QWord($27b70a8546d22ffc), QWord($2e1b21385c26c926), QWord($4d2c6dfc5ac42aed), QWord($53380d139d95b3df),
    QWord($650a73548baf63de), QWord($766a0abb3c77b2a8), QWord($81c2c92e47edaee6), QWord($92722c851482353b),
    QWord($a2bfe8a14cf10364), QWord($a81a664bbc423001), QWord($c24b8b70d0f89791), QWord($c76c51a30654be30),
    QWord($d192e819d6ef5218), QWord($d69906245565a910), QWord($f40e35855771202a), QWord($106aa07032bbd1b8),
    QWord($19a4c116b8d2d0c8), QWord($1e376c085141ab53), QWord($2748774cdf8eeb99), QWord($34b0bcb5e19b48a8),
    QWord($391c0cb3c5c95a63), QWord($4ed8aa4ae3418acb), QWord($5b9cca4f7763e373), QWord($682e6ff3d6b2b8a3),
    QWord($748f82ee5defb2fc), QWord($78a5636f43172f60), QWord($84c87814a1f0ab72), QWord($8cc702081a6439ec),
    QWord($90befffa23631e28), QWord($a4506cebde82bde9), QWord($bef9a3f7b2c67915), QWord($c67178f2e372532b),
    QWord($ca273eceea26619c), QWord($d186b8c721c0c207), QWord($eada7dd6cde0eb1e), QWord($f57d4f7fee6ed178),
    QWord($06f067aa72176fba), QWord($0a637dc5a2c898a6), QWord($113f9804bef90dae), QWord($1b710b35131c471b),
    QWord($28db77f523047d84), QWord($32caab7b40c72493), QWord($3c9ebe0a15c9bebc), QWord($431d67c49c100d4c),
    QWord($4cc5d4becb3e42b6), QWord($597f299cfc657e2a), QWord($5fcb6fab3ad6faec), QWord($6c44198c4a475817));

function Sha512(const Data: RawByteString): TBytes64;
var
  H: array[0..7] of QWord;
  W: array[0..79] of QWord;
  Msg: RawByteString;
  L, i, j, blk: SizeInt;
  a, b, c, d, e, f, g, hh, t1, t2: QWord;
  bits: QWord;
begin
  H[0] := QWord($6a09e667f3bcc908); H[1] := QWord($bb67ae8584caa73b);
  H[2] := QWord($3c6ef372fe94f82b); H[3] := QWord($a54ff53a5f1d36f1);
  H[4] := QWord($510e527fade682d1); H[5] := QWord($9b05688c2b3e6c1f);
  H[6] := QWord($1f83d9abfb41bd6b); H[7] := QWord($5be0cd19137e2179);
  L := Length(Data);
  bits := QWord(L) * 8;
  Msg := Data + #$80;
  while (Length(Msg) mod 128) <> 112 do
    Msg := Msg + #0;
  Msg := Msg + StringOfChar(#0, 8);   // 64 bit cao của độ dài (luôn 0)
  for i := 7 downto 0 do
    Msg := Msg + AnsiChar((bits shr (i * 8)) and $FF);
  blk := 0;
  while blk < Length(Msg) do
  begin
    for i := 0 to 15 do
    begin
      W[i] := 0;
      for j := 0 to 7 do
        W[i] := (W[i] shl 8) or Byte(Msg[blk + i * 8 + j + 1]);
    end;
    for i := 16 to 79 do
      W[i] := (RorQWord(W[i - 2], 19) xor RorQWord(W[i - 2], 61) xor (W[i - 2] shr 6)) + W[i - 7] +
        (RorQWord(W[i - 15], 1) xor RorQWord(W[i - 15], 8) xor (W[i - 15] shr 7)) + W[i - 16];
    a := H[0]; b := H[1]; c := H[2]; d := H[3]; e := H[4]; f := H[5]; g := H[6]; hh := H[7];
    for i := 0 to 79 do
    begin
      t1 := hh + (RorQWord(e, 14) xor RorQWord(e, 18) xor RorQWord(e, 41)) + ((e and f) xor ((not e) and g)) + K512[i] + W[i];
      t2 := (RorQWord(a, 28) xor RorQWord(a, 34) xor RorQWord(a, 39)) + ((a and b) xor (a and c) xor (b and c));
      hh := g; g := f; f := e; e := d + t1; d := c; c := b; b := a; a := t1 + t2;
    end;
    H[0] += a; H[1] += b; H[2] += c; H[3] += d; H[4] += e; H[5] += f; H[6] += g; H[7] += hh;
    Inc(blk, 128);
  end;
  for i := 0 to 7 do
    for j := 0 to 7 do
      Result[i * 8 + j] := Byte(H[i] shr (56 - j * 8));
end;

{ ---------------- Ed25519 ---------------- }

type
  TGf = array[0..15] of Int64;
  TPt = array[0..3] of TGf;

const
  gf0: TGf = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  gf1: TGf = (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  CD: TGf = ($78a3, $1359, $4dca, $75eb, $d8ab, $4141, $0a4d, $0070, $e898, $7779, $4079, $8cc7, $fe73, $2b6f, $6cee, $5203);
  CD2: TGf = ($f159, $26b2, $9b94, $ebd6, $b156, $8283, $149a, $00e0, $d130, $eef3, $80f2, $198e, $fce7, $56df, $d9dc, $2406);
  CX: TGf = ($d51a, $8f25, $2d60, $c956, $a7b2, $9525, $c760, $692c, $dc5c, $fdd6, $e231, $c0a4, $53fe, $cd6e, $36d3, $2169);
  CY: TGf = ($6658, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666);
  CI: TGf = ($a0b0, $4a0e, $1b27, $c4ee, $e478, $ad2f, $1806, $2f43, $d7a7, $3dfb, $0099, $2b4d, $df0b, $4fc1, $2480, $2b83);
  CL: array[0..31] of Int64 = ($ed, $d3, $f5, $5c, $1a, $63, $12, $58, $d6, $9c, $f7, $a2, $de, $f9, $de, $14,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, $10);

procedure Car(var o: TGf);
var
  i: Integer;
  c: Int64;
begin
  for i := 0 to 15 do
  begin
    o[i] := o[i] + (Int64(1) shl 16);
    c := SarInt64(o[i], 16);
    if i < 15 then
      o[i + 1] := o[i + 1] + c - 1
    else
      o[0] := o[0] + 38 * (c - 1);
    o[i] := o[i] - (c shl 16);
  end;
end;

procedure Sel(var p, q: TGf; b: Int64);
var
  i: Integer;
  t, c: Int64;
begin
  c := not (b - 1);
  for i := 0 to 15 do
  begin
    t := c and (p[i] xor q[i]);
    p[i] := p[i] xor t;
    q[i] := q[i] xor t;
  end;
end;

procedure Pack25519(out o: TBytes32; const n: TGf);
var
  i, j: Integer;
  b: Int64;
  m, t: TGf;
begin
  t := n;
  Car(t); Car(t); Car(t);
  for j := 0 to 1 do
  begin
    m[0] := t[0] - $ffed;
    for i := 1 to 14 do
    begin
      m[i] := t[i] - $ffff - (SarInt64(m[i - 1], 16) and 1);
      m[i - 1] := m[i - 1] and $ffff;
    end;
    m[15] := t[15] - $7fff - (SarInt64(m[14], 16) and 1);
    b := SarInt64(m[15], 16) and 1;
    m[14] := m[14] and $ffff;
    Sel(t, m, 1 - b);
  end;
  for i := 0 to 15 do
  begin
    o[2 * i] := Byte(t[i] and $ff);
    o[2 * i + 1] := Byte(SarInt64(t[i], 8) and $ff);
  end;
end;

function Eq32(const x, y: TBytes32): Boolean;
var
  i: Integer;
  d: Byte;
begin
  d := 0;
  for i := 0 to 31 do
    d := d or (x[i] xor y[i]);
  Result := d = 0;
end;

function Neq(const a, b: TGf): Boolean;
var
  c, d: TBytes32;
begin
  Pack25519(c, a);
  Pack25519(d, b);
  Result := not Eq32(c, d);
end;

function Par(const a: TGf): Byte;
var
  d: TBytes32;
begin
  Pack25519(d, a);
  Result := d[0] and 1;
end;

procedure Unpack25519(out o: TGf; const n: TBytes32);
var
  i: Integer;
begin
  for i := 0 to 15 do
    o[i] := n[2 * i] + (Int64(n[2 * i + 1]) shl 8);
  o[15] := o[15] and $7fff;
end;

procedure FA(out o: TGf; const a, b: TGf);
var
  i: Integer;
begin
  for i := 0 to 15 do
    o[i] := a[i] + b[i];
end;

procedure FZ(out o: TGf; const a, b: TGf);
var
  i: Integer;
begin
  for i := 0 to 15 do
    o[i] := a[i] - b[i];
end;

procedure FM(out o: TGf; const a, b: TGf);
var
  i, j: Integer;
  t: array[0..30] of Int64;
begin
  for i := 0 to 30 do
    t[i] := 0;
  for i := 0 to 15 do
    for j := 0 to 15 do
      t[i + j] := t[i + j] + a[i] * b[j];
  for i := 0 to 14 do
    t[i] := t[i] + 38 * t[i + 16];
  for i := 0 to 15 do
    o[i] := t[i];
  Car(o);
  Car(o);
end;

procedure FS(out o: TGf; const a: TGf);
begin
  FM(o, a, a);
end;

procedure Inv(out o: TGf; const i: TGf);
var
  c: TGf;
  a: Integer;
begin
  c := i;
  for a := 253 downto 0 do
  begin
    FS(c, c);
    if (a <> 2) and (a <> 4) then
      FM(c, c, i);
  end;
  o := c;
end;

procedure Pow2523(out o: TGf; const i: TGf);
var
  c: TGf;
  a: Integer;
begin
  c := i;
  for a := 250 downto 0 do
  begin
    FS(c, c);
    if a <> 1 then
      FM(c, c, i);
  end;
  o := c;
end;

procedure PAdd(var p: TPt; const q: TPt);
var
  a, b, c, d, t, e, f, g, h: TGf;
begin
  FZ(a, p[1], p[0]);
  FZ(t, q[1], q[0]);
  FM(a, a, t);
  FA(b, p[0], p[1]);
  FA(t, q[0], q[1]);
  FM(b, b, t);
  FM(c, p[3], q[3]);
  FM(c, c, CD2);
  FM(d, p[2], q[2]);
  FA(d, d, d);
  FZ(e, b, a);
  FZ(f, d, c);
  FA(g, d, c);
  FA(h, b, a);
  FM(p[0], e, f);
  FM(p[1], h, g);
  FM(p[2], g, f);
  FM(p[3], e, h);
end;

procedure CSwap(var p, q: TPt; b: Byte);
var
  i: Integer;
begin
  for i := 0 to 3 do
    Sel(p[i], q[i], b);
end;

procedure PackPt(out r: TBytes32; const p: TPt);
var
  tx, ty, zi: TGf;
begin
  Inv(zi, p[2]);
  FM(tx, p[0], zi);
  FM(ty, p[1], zi);
  Pack25519(r, ty);
  r[31] := r[31] xor (Par(tx) shl 7);
end;

procedure ScalarMult(out p: TPt; var q: TPt; const s: TBytes32);
var
  i: Integer;
  b: Byte;
  pp: TPt;
begin
  p[0] := gf0; p[1] := gf1; p[2] := gf1; p[3] := gf0;
  for i := 255 downto 0 do
  begin
    b := (s[i div 8] shr (i and 7)) and 1;
    CSwap(p, q, b);
    PAdd(q, p);
    pp := p;
    PAdd(p, pp);
    CSwap(p, q, b);
  end;
end;

procedure ScalarBase(out p: TPt; const s: TBytes32);
var
  q: TPt;
begin
  q[0] := CX; q[1] := CY; q[2] := gf1;
  FM(q[3], CX, CY);
  ScalarMult(p, q, s);
end;

procedure ModL(out r: TBytes32; var x: array of Int64);
var
  carry: Int64;
  i, j: Integer;
begin
  for i := 63 downto 32 do
  begin
    carry := 0;
    j := i - 32;
    while j < i - 12 do
    begin
      x[j] := x[j] + carry - 16 * x[i] * CL[j - (i - 32)];
      carry := SarInt64(x[j] + 128, 8);
      x[j] := x[j] - (carry shl 8);
      Inc(j);
    end;
    x[j] := x[j] + carry;
    x[i] := 0;
  end;
  carry := 0;
  for j := 0 to 31 do
  begin
    x[j] := x[j] + carry - SarInt64(x[31], 4) * CL[j];
    carry := SarInt64(x[j], 8);
    x[j] := x[j] and 255;
  end;
  for j := 0 to 31 do
    x[j] := x[j] - carry * CL[j];
  for i := 0 to 31 do
  begin
    x[i + 1] := x[i + 1] + SarInt64(x[i], 8);
    r[i] := Byte(x[i] and 255);
  end;
end;

procedure Reduce(out r: TBytes32; const h: TBytes64);
var
  x: array[0..63] of Int64;
  i: Integer;
begin
  for i := 0 to 63 do
    x[i] := h[i];
  ModL(r, x);
end;

function UnpackNeg(out r: TPt; const p: TBytes32): Boolean;
var
  t, chk, num, den, den2, den4, den6: TGf;
begin
  Result := False;
  r[2] := gf1;
  Unpack25519(r[1], p);
  FS(num, r[1]);
  FM(den, num, CD);
  FZ(num, num, r[2]);
  FA(den, r[2], den);
  FS(den2, den);
  FS(den4, den2);
  FM(den6, den4, den2);
  FM(t, den6, num);
  FM(t, t, den);
  Pow2523(t, t);
  FM(t, t, num);
  FM(t, t, den);
  FM(t, t, den);
  FM(r[0], t, den);
  FS(chk, r[0]);
  FM(chk, chk, den);
  if Neq(chk, num) then
    FM(r[0], r[0], CI);
  FS(chk, r[0]);
  FM(chk, chk, den);
  if Neq(chk, num) then
    Exit;
  if Par(r[0]) = (p[31] shr 7) then
    FZ(r[0], gf0, r[0]);
  FM(r[3], r[0], r[1]);
  Result := True;
end;

function SLessThanL(const s: TBytes32): Boolean;
var
  i: Integer;
begin
  // S phải < L (chống chữ ký biến dạng)
  for i := 31 downto 0 do
  begin
    if s[i] < CL[i] then
      Exit(True);
    if s[i] > CL[i] then
      Exit(False);
  end;
  Result := False;
end;

function Ed25519Verify(const Msg: RawByteString; const Sig: TBytes64; const Pk: TBytes32): Boolean;
var
  q, p, b: TPt;
  h: TBytes64;
  k, rr, s, t: TBytes32;
  buf: RawByteString;
begin
  Result := False;
  Move(Sig[0], rr[0], 32);
  Move(Sig[32], s[0], 32);
  if not SLessThanL(s) then
    Exit;
  if not UnpackNeg(q, Pk) then
    Exit;
  SetLength(buf, 64);
  Move(rr[0], buf[1], 32);
  Move(Pk[0], buf[33], 32);
  h := Sha512(buf + Msg);
  Reduce(k, h);
  ScalarMult(p, q, k);      // p = -A·k
  ScalarBase(b, s);         // b = B·s
  PAdd(p, b);
  PackPt(t, p);
  Result := Eq32(t, rr);
end;

end.
