{ tNetKit – giữ dịch vụ nền khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ áp dụng ngay, không mở lại app).

  Cửa sổ chính dựng lại giao diện trong cùng tiến trình (TMainForm.RebuildUI): huỷ mọi panel rồi tạo lại theo ngôn ngữ /
  cỡ chữ mới. Panel nào đang sở hữu "dịch vụ" (luồng nhận nhật ký, máy nhận kiểm kê / lưu lượng / cấu hình, máy chủ đo
  băng thông, lần đo đường truyền, luồng kiểm tra định kỳ…) thì KHÔNG dừng nó:
    - destructor: nếu SvcRebuilding → gói dịch vụ + trạng thái cần giữ vào một đối tượng, SvcPark(khoá, đối tượng), gán nil;
    - constructor: SvcTake(khoá) <> nil → nhận lại (không mở cổng / tạo luồng mới).
  Đối tượng gói tự giải phóng dịch vụ trong destructor của nó – nếu panel mới không nhận (lỗi giữa chừng),
  SvcDropAll cuối lượt dựng lại dừng dịch vụ đúng cách, không rò.
  Lõi không phụ thuộc LCL (tnkcli build được). }
unit tnk_services;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  { gói dùng chung cho panel kiểm tra định kỳ: luồng đang chạy (nếu có) + mốc tự kiểm tra kế tiếp (GetTickCount64).
    Không được nhận lại → dừng luồng (Terminate + WaitFor) rồi giải phóng }
  TSvcThreadPark = class
    Th: TThread;
    NextAuto: QWord;
    destructor Destroy; override;
  end;

var
  { đang dựng lại cửa sổ chính: panel cất dịch vụ (SvcPark) thay vì dừng; dịch vụ dùng chung (NaSampler…) không dừng }
  SvcRebuilding: Boolean = False;

{ cất Obj dưới khoá Key (đã có thì giải phóng bản cũ) – Obj = nil thì bỏ qua }
procedure SvcPark(const Key: string; Obj: TObject);
{ lấy lại (và gỡ khỏi kho) – không có thì nil }
function SvcTake(const Key: string): TObject;
{ số đối tượng đang cất (kiểm tra) }
function SvcParkedCount: Integer;
{ giải phóng mọi đối tượng chưa được nhận – cuối lượt dựng lại; trả về số đã giải phóng }
function SvcDropAll: Integer;

implementation

var
  GPark: TStringList = nil;

destructor TSvcThreadPark.Destroy;
begin
  if Th <> nil then
  begin
    Th.Terminate;
    Th.WaitFor;
    FreeAndNil(Th);
  end;
  inherited Destroy;
end;

procedure SvcPark(const Key: string; Obj: TObject);
var
  i: Integer;
begin
  if Obj = nil then
    Exit;
  if GPark = nil then
  begin
    GPark := TStringList.Create;
    GPark.Sorted := True;
    GPark.CaseSensitive := True;
  end;
  i := GPark.IndexOf(Key);
  if i >= 0 then
  begin
    GPark.Objects[i].Free;
    GPark.Objects[i] := Obj;
  end
  else
    GPark.AddObject(Key, Obj);
end;

function SvcTake(const Key: string): TObject;
var
  i: Integer;
begin
  Result := nil;
  if GPark = nil then
    Exit;
  i := GPark.IndexOf(Key);
  if i < 0 then
    Exit;
  Result := GPark.Objects[i];
  GPark.Delete(i);
end;

function SvcParkedCount: Integer;
begin
  if GPark = nil then
    Result := 0
  else
    Result := GPark.Count;
end;

function SvcDropAll: Integer;
var
  i: Integer;
begin
  Result := 0;
  if GPark = nil then
    Exit;
  for i := GPark.Count - 1 downto 0 do
  begin
    try
      GPark.Objects[i].Free;
    except
    end;
    Inc(Result);
  end;
  GPark.Clear;
end;

finalization
  SvcDropAll;
  FreeAndNil(GPark);
end.
