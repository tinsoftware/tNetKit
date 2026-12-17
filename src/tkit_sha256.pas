{ tKit – SHA-256 (FIPS 180-4), thuần Pascal, dùng để kiểm tra gói cập nhật tải về. Unit CHUNG các app máy tính tinsoftware:
  bản gốc ở tFolderAudit, chép y nguyên sang tNetKit… (sửa ở đây rồi chép). }
unit tkit_sha256;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
{$R-}{$Q-}

interface

uses
  Classes, SysUtils;

{ băm cả luồng / file → chuỗi hex 64 ký tự thường }
function Sha256Stream(Src: TStream): string;
function Sha256File(const FileName: string): string;
function Sha256String(const S: string): string;

type
  { băm từng phần (đọc file theo khối lớn) }
  TSha256Ctx = record
    H: array[0..7] of LongWord;
    Buf: array[0..63] of Byte;
    BufLen: Integer;
    Total: QWord;
    procedure Init;
    procedure Update(const Data; Len: SizeInt);
    function Final: string;
  end;

implementation

const
  K: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2);

type
  TBlock = array[0..63] of Byte;
  PBlock = ^TBlock;
  TState = array[0..7] of LongWord;

function Ror(X: LongWord; N: Integer): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure Compress(var H: TState; const B: TBlock);
var
  w: array[0..63] of LongWord;
  a, bb, c, d, e, f, g, hh, t1, t2: LongWord;
  i: Integer;
begin
  for i := 0 to 15 do
    w[i] := (LongWord(B[i * 4]) shl 24) or (LongWord(B[i * 4 + 1]) shl 16) or
      (LongWord(B[i * 4 + 2]) shl 8) or LongWord(B[i * 4 + 3]);
  for i := 16 to 63 do
    w[i] := (Ror(w[i - 2], 17) xor Ror(w[i - 2], 19) xor (w[i - 2] shr 10)) + w[i - 7] +
      (Ror(w[i - 15], 7) xor Ror(w[i - 15], 18) xor (w[i - 15] shr 3)) + w[i - 16];
  a := H[0]; bb := H[1]; c := H[2]; d := H[3]; e := H[4]; f := H[5]; g := H[6]; hh := H[7];
  for i := 0 to 63 do
  begin
    t1 := hh + (Ror(e, 6) xor Ror(e, 11) xor Ror(e, 25)) + ((e and f) xor ((not e) and g)) + K[i] + w[i];
    t2 := (Ror(a, 2) xor Ror(a, 13) xor Ror(a, 22)) + ((a and bb) xor (a and c) xor (bb and c));
    hh := g; g := f; f := e; e := d + t1; d := c; c := bb; bb := a; a := t1 + t2;
  end;
  Inc(H[0], a); Inc(H[1], bb); Inc(H[2], c); Inc(H[3], d);
  Inc(H[4], e); Inc(H[5], f); Inc(H[6], g); Inc(H[7], hh);
end;

procedure TSha256Ctx.Init;
begin
  H[0] := $6a09e667; H[1] := $bb67ae85; H[2] := $3c6ef372; H[3] := $a54ff53a;
  H[4] := $510e527f; H[5] := $9b05688c; H[6] := $1f83d9ab; H[7] := $5be0cd19;
  BufLen := 0;
  Total := 0;
end;

procedure TSha256Ctx.Update(const Data; Len: SizeInt);
var
  p: PByte;
  n: SizeInt;
begin
  p := @Data;
  Inc(Total, Len);
  if BufLen > 0 then
  begin
    n := 64 - BufLen;
    if n > Len then
      n := Len;
    Move(p^, Buf[BufLen], n);
    Inc(BufLen, n);
    Inc(p, n);
    Dec(Len, n);
    if BufLen = 64 then
    begin
      Compress(TState(H), TBlock(Buf));
      BufLen := 0;
    end;
  end;
  while Len >= 64 do
  begin
    Compress(TState(H), PBlock(p)^);
    Inc(p, 64);
    Dec(Len, 64);
  end;
  if Len > 0 then
  begin
    Move(p^, Buf[0], Len);
    BufLen := Len;
  end;
end;

function TSha256Ctx.Final: string;
var
  i: Integer;
  bits: QWord;
begin
  bits := Total * 8;
  Buf[BufLen] := $80;
  for i := BufLen + 1 to 63 do
    Buf[i] := 0;
  if BufLen >= 56 then
  begin
    Compress(TState(H), TBlock(Buf));
    FillChar(Buf, SizeOf(Buf), 0);
  end;
  for i := 0 to 7 do
    Buf[63 - i] := Byte(bits shr (i * 8));
  Compress(TState(H), TBlock(Buf));
  Result := '';
  for i := 0 to 7 do
    Result := Result + LowerCase(IntToHex(H[i], 8));
end;

function Sha256Stream(Src: TStream): string;
var
  h: TState;
  blk: TBlock;
  n, i: Integer;
  total: QWord;
begin
  h[0] := $6a09e667; h[1] := $bb67ae85; h[2] := $3c6ef372; h[3] := $a54ff53a;
  h[4] := $510e527f; h[5] := $9b05688c; h[6] := $1f83d9ab; h[7] := $5be0cd19;
  total := 0;
  repeat
    n := Src.Read(blk, 64);
    Inc(total, n);
    if n = 64 then
      Compress(h, blk);
  until n < 64;
  // đệm: 0x80, các byte 0, độ dài (bit) 8 byte big-endian
  blk[n] := $80;
  for i := n + 1 to 63 do
    blk[i] := 0;
  if n >= 56 then
  begin
    Compress(h, blk);
    FillChar(blk, SizeOf(blk), 0);
  end;
  total := total * 8;
  for i := 0 to 7 do
    blk[63 - i] := Byte(total shr (i * 8));
  Compress(h, blk);
  Result := '';
  for i := 0 to 7 do
    Result := Result + LowerCase(IntToHex(h[i], 8));
end;

function Sha256File(const FileName: string): string;
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := Sha256Stream(fs);
  finally
    fs.Free;
  end;
end;

function Sha256String(const S: string): string;
var
  ms: TStringStream;
begin
  ms := TStringStream.Create(S);
  try
    Result := Sha256Stream(ms);
  finally
    ms.Free;
  end;
end;

end.
