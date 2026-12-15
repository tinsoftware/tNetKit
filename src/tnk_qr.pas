{ tNetKit – mã QR (ISO/IEC 18004, Model 2): chế độ byte (UTF-8), mức sửa lỗi M (~15%), phiên bản 1–20 tự chọn,
  chọn mặt nạ theo điểm phạt. Dùng cho nhãn thiết bị / nhãn cáp (in nhãn). Tự viết theo đặc tả – không thư viện ngoài.
  Không LCL. }
unit tnk_qr;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  TQrMatrix = record
    Size: Integer;                     // 0 = không mã hoá được (dữ liệu quá dài)
    Dark: array of array of Boolean;   // [y][x]
  end;

const
  QR_MAX_VER = 20;

function QrEncode(const Text: string): TQrMatrix;
{ SVG (viewBox theo module, có viền trắng 4 module) – vẽ bằng một path }
function QrSvg(const Q: TQrMatrix; const SizeCss: string = '100%'): string;

implementation

const
  // mức M – số byte sửa lỗi mỗi khối / số khối (bảng ISO 18004, chỉ số = phiên bản)
  ECC_PER_BLOCK: array[1..40] of Integer = (10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26,
    26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28);
  NUM_BLOCKS: array[1..40] of Integer = (1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16,
    17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49);
  ECL_M_BITS = 0;

type
  TBytes = array of Byte;

  TQrBuild = class
    Ver, Size: Integer;
    M, Fn: array of array of Boolean;
    procedure SetFn(X, Y: Integer; D: Boolean);
    procedure DrawFunction;
    procedure DrawFinder(X, Y: Integer);
    procedure DrawAlign(X, Y: Integer);
    procedure DrawFormat(Mask: Integer);
    procedure DrawVersion;
    procedure DrawCodewords(const Data: TBytes);
    procedure ApplyMask(Mask: Integer);
    function Penalty: Integer;
  end;

function RawModules(Ver: Integer): Integer;
var
  na: Integer;
begin
  Result := (16 * Ver + 128) * Ver + 64;
  if Ver >= 2 then
  begin
    na := Ver div 7 + 2;
    Dec(Result, (25 * na - 10) * na - 55);
    if Ver >= 7 then
      Dec(Result, 36);
  end;
end;

function DataCodewords(Ver: Integer): Integer;
begin
  Result := RawModules(Ver) div 8 - ECC_PER_BLOCK[Ver] * NUM_BLOCKS[Ver];
end;

function GfMul(X, Y: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 7 downto 0 do
  begin
    Result := (Result shl 1) xor ((Result shr 7) * $11D);
    Result := Result xor (((Y shr i) and 1) * X);
  end;
  Result := Result and $FF;
end;

function RsDivisor(Degree: Integer): TBytes;
var
  i, j, root: Integer;
begin
  Result := nil;
  SetLength(Result, Degree);
  FillChar(Result[0], Degree, 0);
  Result[Degree - 1] := 1;
  root := 1;
  for i := 0 to Degree - 1 do
  begin
    for j := 0 to Degree - 1 do
    begin
      Result[j] := GfMul(Result[j], root);
      if j + 1 < Degree then
        Result[j] := Result[j] xor Result[j + 1];
    end;
    root := GfMul(root, 2);
  end;
end;

function RsRemainder(const Data: TBytes; Start, Len: Integer; const Div_: TBytes): TBytes;
var
  i, j, f, n: Integer;
begin
  n := Length(Div_);
  Result := nil;
  SetLength(Result, n);
  FillChar(Result[0], n, 0);
  for i := Start to Start + Len - 1 do
  begin
    f := Data[i] xor Result[0];
    for j := 0 to n - 2 do
      Result[j] := Result[j + 1];
    Result[n - 1] := 0;
    for j := 0 to n - 1 do
      Result[j] := Result[j] xor GfMul(Div_[j], f);
  end;
end;

function AlignPositions(Ver: Integer): TBytes;
var
  na, step, pos, i, size: Integer;
begin
  Result := nil;
  if Ver = 1 then
    Exit;
  na := Ver div 7 + 2;
  size := Ver * 4 + 17;
  step := (Ver * 8 + na * 3 + 5) div (na * 4 - 4) * 2;
  SetLength(Result, na);
  Result[0] := 6;
  pos := size - 7;
  for i := na - 1 downto 1 do
  begin
    Result[i] := pos;
    Dec(pos, step);
  end;
end;

procedure TQrBuild.SetFn(X, Y: Integer; D: Boolean);
begin
  M[Y][X] := D;
  Fn[Y][X] := True;
end;

procedure TQrBuild.DrawFinder(X, Y: Integer);
var
  dx, dy, d, xx, yy: Integer;
begin
  for dy := -4 to 4 do
    for dx := -4 to 4 do
    begin
      d := Abs(dx);
      if Abs(dy) > d then
        d := Abs(dy);
      xx := X + dx;
      yy := Y + dy;
      if (xx >= 0) and (xx < Size) and (yy >= 0) and (yy < Size) then
        SetFn(xx, yy, (d <> 2) and (d <> 4));
    end;
end;

procedure TQrBuild.DrawAlign(X, Y: Integer);
var
  dx, dy, d: Integer;
begin
  for dy := -2 to 2 do
    for dx := -2 to 2 do
    begin
      d := Abs(dx);
      if Abs(dy) > d then
        d := Abs(dy);
      SetFn(X + dx, Y + dy, d <> 1);
    end;
end;

procedure TQrBuild.DrawFormat(Mask: Integer);
var
  data, rem, bits, i: Integer;

  function B(I: Integer): Boolean;
  begin
    Result := ((bits shr I) and 1) <> 0;
  end;

begin
  data := (ECL_M_BITS shl 3) or Mask;
  rem := data;
  for i := 0 to 9 do
    rem := (rem shl 1) xor ((rem shr 9) * $537);
  bits := ((data shl 10) or (rem and $3FF)) xor $5412;
  for i := 0 to 5 do
    SetFn(8, i, B(i));
  SetFn(8, 7, B(6));
  SetFn(8, 8, B(7));
  SetFn(7, 8, B(8));
  for i := 9 to 14 do
    SetFn(14 - i, 8, B(i));
  for i := 0 to 7 do
    SetFn(Size - 1 - i, 8, B(i));
  for i := 8 to 14 do
    SetFn(8, Size - 15 + i, B(i));
  SetFn(8, Size - 8, True);   // module tối cố định
end;

procedure TQrBuild.DrawVersion;
var
  rem, bits, i, a, b: Integer;
  d: Boolean;
begin
  if Ver < 7 then
    Exit;
  rem := Ver;
  for i := 0 to 11 do
    rem := (rem shl 1) xor ((rem shr 11) * $1F25);
  bits := (Ver shl 12) or (rem and $FFF);
  for i := 0 to 17 do
  begin
    d := ((bits shr i) and 1) <> 0;
    a := Size - 11 + i mod 3;
    b := i div 3;
    SetFn(a, b, d);
    SetFn(b, a, d);
  end;
end;

procedure TQrBuild.DrawFunction;
var
  i, j, n: Integer;
  al: TBytes;
begin
  for i := 0 to Size - 1 do
  begin
    SetFn(6, i, i mod 2 = 0);
    SetFn(i, 6, i mod 2 = 0);
  end;
  DrawFinder(3, 3);
  DrawFinder(Size - 4, 3);
  DrawFinder(3, Size - 4);
  al := AlignPositions(Ver);
  n := Length(al);
  for i := 0 to n - 1 do
    for j := 0 to n - 1 do
      if not (((i = 0) and (j = 0)) or ((i = 0) and (j = n - 1)) or ((i = n - 1) and (j = 0))) then
        DrawAlign(al[i], al[j]);
  DrawFormat(0);
  DrawVersion;
end;

procedure TQrBuild.DrawCodewords(const Data: TBytes);
var
  i, right, vert, j, x, y, total: Integer;
  up: Boolean;
begin
  i := 0;
  total := Length(Data) * 8;
  right := Size - 1;
  while right >= 1 do
  begin
    if right = 6 then
      right := 5;
    for vert := 0 to Size - 1 do
      for j := 0 to 1 do
      begin
        x := right - j;
        up := ((right + 1) and 2) = 0;
        if up then
          y := Size - 1 - vert
        else
          y := vert;
        if not Fn[y][x] and (i < total) then
        begin
          M[y][x] := ((Data[i shr 3] shr (7 - (i and 7))) and 1) <> 0;
          Inc(i);
        end;
      end;
    Dec(right, 2);
  end;
end;

procedure TQrBuild.ApplyMask(Mask: Integer);
var
  x, y: Integer;
  inv: Boolean;
begin
  for y := 0 to Size - 1 do
    for x := 0 to Size - 1 do
    begin
      case Mask of
        0: inv := (x + y) mod 2 = 0;
        1: inv := y mod 2 = 0;
        2: inv := x mod 3 = 0;
        3: inv := (x + y) mod 3 = 0;
        4: inv := (x div 3 + y div 2) mod 2 = 0;
        5: inv := (x * y) mod 2 + (x * y) mod 3 = 0;
        6: inv := ((x * y) mod 2 + (x * y) mod 3) mod 2 = 0;
      else
        inv := ((x + y) mod 2 + (x * y) mod 3) mod 2 = 0;
      end;
      if inv and not Fn[y][x] then
        M[y][x] := not M[y][x];
    end;
end;

function TQrBuild.Penalty: Integer;
const
  PAT: array[0..10] of Boolean = (True, False, True, True, True, False, True, False, False, False, False);
var
  x, y, run, dark, i, k: Integer;
  prev, ok1, ok2: Boolean;

  function At(Horiz: Boolean; A, B: Integer): Boolean;
  begin
    if Horiz then
      Result := M[A][B]
    else
      Result := M[B][A];
  end;

  procedure Lines(Horiz: Boolean);
  var
    a, b, k: Integer;
  begin
    for a := 0 to Size - 1 do
    begin
      run := 0;
      prev := not At(Horiz, a, 0);
      for b := 0 to Size - 1 do
      begin
        if At(Horiz, a, b) = prev then
          Inc(run)
        else
        begin
          if run >= 5 then
            Inc(Result, run - 2);
          run := 1;
          prev := At(Horiz, a, b);
        end;
      end;
      if run >= 5 then
        Inc(Result, run - 2);
      // mẫu giống ô định vị 1:1:3:1:1 kèm 4 ô sáng
      for b := 0 to Size - 11 do
      begin
        ok1 := True;
        ok2 := True;
        for k := 0 to 10 do
        begin
          if At(Horiz, a, b + k) <> PAT[k] then
            ok1 := False;
          if At(Horiz, a, b + k) <> PAT[10 - k] then
            ok2 := False;
        end;
        if ok1 then
          Inc(Result, 40);
        if ok2 then
          Inc(Result, 40);
      end;
    end;
  end;

begin
  Result := 0;
  Lines(True);
  Lines(False);
  for y := 0 to Size - 2 do
    for x := 0 to Size - 2 do
      if (M[y][x] = M[y][x + 1]) and (M[y][x] = M[y + 1][x]) and (M[y][x] = M[y + 1][x + 1]) then
        Inc(Result, 3);
  dark := 0;
  for y := 0 to Size - 1 do
    for x := 0 to Size - 1 do
      if M[y][x] then
        Inc(dark);
  i := Size * Size;
  k := (Abs(dark * 20 - i * 10) + i - 1) div i - 1;
  if k > 0 then
    Inc(Result, k * 10);
end;

function QrEncode(const Text: string): TQrMatrix;
var
  ver, cap, nbits, i, j, k, nb, eccLen, raw, nShort, shortLen, datLen, best, bestPen, pen, cc: Integer;
  bits: array of Byte;   // 0/1
  data, dv, ecc, res: TBytes;
  blocks: array of TBytes;
  q: TQrBuild;

  procedure Put(V, N: Integer);
  var
    t: Integer;
  begin
    for t := N - 1 downto 0 do
    begin
      SetLength(bits, Length(bits) + 1);
      bits[High(bits)] := (V shr t) and 1;
    end;
  end;

begin
  Result.Size := 0;
  Result.Dark := nil;
  ver := 0;
  for i := 1 to QR_MAX_VER do
  begin
    if i <= 9 then
      cc := 8
    else
      cc := 16;
    if 4 + cc + Length(Text) * 8 <= DataCodewords(i) * 8 then
    begin
      ver := i;
      Break;
    end;
  end;
  if ver = 0 then
    Exit;
  cap := DataCodewords(ver);
  bits := nil;
  Put(4, 4);                       // chế độ byte
  Put(Length(Text), cc);
  for i := 1 to Length(Text) do
    Put(Ord(Text[i]), 8);
  nbits := cap * 8;
  k := nbits - Length(bits);
  if k > 4 then
    k := 4;
  Put(0, k);
  while Length(bits) mod 8 <> 0 do
    Put(0, 1);
  j := 0;
  while Length(bits) < nbits do
  begin
    if j mod 2 = 0 then
      Put($EC, 8)
    else
      Put($11, 8);
    Inc(j);
  end;
  data := nil;
  SetLength(data, cap);
  for i := 0 to cap - 1 do
  begin
    k := 0;
    for j := 0 to 7 do
      k := (k shl 1) or bits[i * 8 + j];
    data[i] := k;
  end;
  { chia khối + mã sửa lỗi Reed–Solomon + xen kẽ }
  nb := NUM_BLOCKS[ver];
  eccLen := ECC_PER_BLOCK[ver];
  raw := RawModules(ver) div 8;
  nShort := nb - raw mod nb;
  shortLen := raw div nb;
  dv := RsDivisor(eccLen);
  blocks := nil;
  SetLength(blocks, nb);
  k := 0;
  for i := 0 to nb - 1 do
  begin
    datLen := shortLen - eccLen + Ord(i >= nShort);
    ecc := RsRemainder(data, k, datLen, dv);
    SetLength(blocks[i], shortLen + 1);
    for j := 0 to datLen - 1 do
      blocks[i][j] := data[k + j];
    if i < nShort then
    begin
      blocks[i][datLen] := 0;
      for j := 0 to eccLen - 1 do
        blocks[i][datLen + 1 + j] := ecc[j];
    end
    else
      for j := 0 to eccLen - 1 do
        blocks[i][datLen + j] := ecc[j];
    Inc(k, datLen);
  end;
  res := nil;
  SetLength(res, raw);
  k := 0;
  for i := 0 to shortLen do
    for j := 0 to nb - 1 do
      if (i <> shortLen - eccLen) or (j >= nShort) then
      begin
        res[k] := blocks[j][i];
        Inc(k);
      end;
  { đặt module }
  q := TQrBuild.Create;
  try
    q.Ver := ver;
    q.Size := ver * 4 + 17;
    SetLength(q.M, q.Size, q.Size);
    SetLength(q.Fn, q.Size, q.Size);
    for i := 0 to q.Size - 1 do
      for j := 0 to q.Size - 1 do
      begin
        q.M[i][j] := False;
        q.Fn[i][j] := False;
      end;
    q.DrawFunction;
    q.DrawCodewords(res);
    best := 0;
    bestPen := MaxInt;
    for i := 0 to 7 do
    begin
      q.ApplyMask(i);
      q.DrawFormat(i);
      pen := q.Penalty;
      if pen < bestPen then
      begin
        bestPen := pen;
        best := i;
      end;
      q.ApplyMask(i);
    end;
    q.ApplyMask(best);
    q.DrawFormat(best);
    Result.Size := q.Size;
    SetLength(Result.Dark, q.Size, q.Size);
    for i := 0 to q.Size - 1 do
      for j := 0 to q.Size - 1 do
        Result.Dark[i][j] := q.M[i][j];
  finally
    q.Free;
  end;
end;

function QrSvg(const Q: TQrMatrix; const SizeCss: string): string;
var
  x, y, n: Integer;
  p: string;
begin
  if Q.Size = 0 then
    Exit('');
  n := Q.Size + 8;
  p := '';
  for y := 0 to Q.Size - 1 do
    for x := 0 to Q.Size - 1 do
      if Q.Dark[y][x] then
        p := p + 'M' + IntToStr(x + 4) + ',' + IntToStr(y + 4) + 'h1v1h-1z';  {noi18n}
  Result := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + IntToStr(n) + ' ' + IntToStr(n) +  {noi18n}
    '" width="' + SizeCss + '" height="' + SizeCss + '" shape-rendering="crispEdges"><rect width="100%" height="100%" fill="#fff"/>' +  {noi18n}
    '<path d="' + p + '" fill="#000"/></svg>';  {noi18n}
end;

end.
