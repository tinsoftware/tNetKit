{ tNetKit – tra nhà sản xuất card mạng theo 3 byte đầu MAC (OUI, dữ liệu đăng ký IEEE).
  Dữ liệu nhúng trong exe: tài nguyên OUI_DB (assets/data/oui.z – scripts/gen_oui.py). Nạp một lần khi tra lần đầu.
  MAC ngẫu nhiên (bit "quản lý cục bộ" – điện thoại dùng địa chỉ riêng tư) trả về chữ "MAC ngẫu nhiên". Không phụ thuộc LCL. }
unit tnk_oui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

{ '' nếu không biết; gọi được từ nhiều luồng }
function VendorOf(const Mac: string): string;
function OuiCount: Integer;

implementation

uses
  zstream, tnk_assets, tnk_net, tnk_i18n;

var
  Keys: array of LongWord;
  Names: array of string;
  Loaded: Boolean = False;
  Lock: TRTLCriticalSection;

procedure LoadDb;
var
  rs: TStream;
  z: TDecompressionStream;
  ms: TMemoryStream;
  sl: TStringList;
  i, n, k: Integer;
  v: LongWord;
begin
  Loaded := True;
  rs := ResStream('OUI_DB');
  if rs = nil then
    Exit;
  ms := TMemoryStream.Create;
  sl := TStringList.Create;
  try
    z := TDecompressionStream.Create(rs);
    try
      ms.CopyFrom(z, 0);
    finally
      z.Free;
    end;
    ms.Position := 0;
    sl.LoadFromStream(ms, TEncoding.UTF8);
    SetLength(Keys, sl.Count);
    SetLength(Names, sl.Count);
    n := 0;
    for i := 0 to sl.Count - 1 do
    begin
      k := Pos(#9, sl[i]);
      if (k = 7) and TryStrToDWord('$' + Copy(sl[i], 1, 6), v) then
      begin
        Keys[n] := v;
        Names[n] := Copy(sl[i], 8, MaxInt);
        Inc(n);
      end;
    end;
    SetLength(Keys, n);
    SetLength(Names, n);
  finally
    sl.Free;
    ms.Free;
    rs.Free;
  end;
end;

function VendorOf(const Mac: string): string;
var
  m: string;
  v: LongWord;
  lo, hi, mid: Integer;
begin
  Result := '';
  m := NormMac(Mac);
  if m = '' then
    Exit;
  if IsLocalMac(m) then
    Exit(_('MAC ngẫu nhiên'));
  EnterCriticalSection(Lock);
  try
    if not Loaded then
      LoadDb;
  finally
    LeaveCriticalSection(Lock);
  end;
  v := StrToDWord('$' + Copy(m, 1, 2) + Copy(m, 4, 2) + Copy(m, 7, 2));
  lo := 0;
  hi := High(Keys);
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if Keys[mid] = v then
      Exit(Names[mid])
    else if Keys[mid] < v then
      lo := mid + 1
    else
      hi := mid - 1;
  end;
end;

function OuiCount: Integer;
begin
  VendorOf('00:00:00:00:00:01');
  Result := Length(Keys);
end;

initialization
  InitCriticalSection(Lock);

finalization
  DoneCriticalSection(Lock);

end.
