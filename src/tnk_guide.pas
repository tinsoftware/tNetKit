{ tNetKit – Hướng dẫn sử dụng nhúng trong app (không cần mạng, luôn khớp phiên bản đang dùng).
  scripts/build-guide.sh: docs/*.md → assets/guide/*.html + *.txt → assets/tnk_guide.res
  (GUIDE_VI / GUIDE_EN / GUIDE_CLI / GUIDE_REFVI / GUIDE_REFEN = trang HTML, GDOC_… = bản khối cho cửa sổ tự vẽ tnk_guideform).
  GuideDoc: nội dung bản khối. GuideFile: giải nén các trang HTML + phông thương hiệu ra thư mục tạm của phiên bản (AssetDir)
  và trả về đường dẫn trang cần mở (nút "Mở trong trình duyệt (in)"). }
unit tnk_guide;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TGuidePage = (gpVi, gpEn, gpCli, gpRefVi, gpRefEn);   // gpRef… = Công cụ › Tra cứu (docs/tra-cuu.md, docs/reference.md)

function UserPage(Vi: Boolean): TGuidePage;
{ bản khối của trang (UTF-8, mỗi dòng một khối); '' nếu exe không có tài nguyên hướng dẫn }
function GuideDoc(Page: TGuidePage): string;
{ đường dẫn trang HTML; '' nếu exe không có tài nguyên hướng dẫn }
function GuideFile(Page: TGuidePage): string;

implementation

uses
  tnk_assets;

const
  Pages: array[0..4] of array[0..1] of string = (
    ('GUIDE_VI', 'huong-dan-su-dung.html'),
    ('GUIDE_EN', 'user-guide.html'),
    ('GUIDE_CLI', 'huong-dan-dong-lenh.html'),
    ('GUIDE_REFVI', 'tra-cuu.html'),
    ('GUIDE_REFEN', 'reference.html'));

{ ghi đè mỗi lần mở (vài chục KB) – bản dựng thử cùng số phiên bản vẫn luôn đúng nội dung mới }
function WritePage(const Res, FileName: string): Boolean;
var
  rs: TStream;
  fs: TFileStream;
begin
  Result := False;
  rs := ResStream(Res);
  if rs = nil then
    Exit;
  try
    try
      fs := TFileStream.Create(AssetDir + FileName, fmCreate);
      try
        fs.CopyFrom(rs, 0);
        Result := True;
      finally
        fs.Free;
      end;
    except
      Result := FileExists(AssetDir + FileName);   // đang mở ở cửa sổ khác (khóa file) → dùng bản đã có
    end;
  finally
    rs.Free;
  end;
end;

function UserPage(Vi: Boolean): TGuidePage;
begin
  if Vi then
    Result := gpVi
  else
    Result := gpEn;
end;

function GuideDoc(Page: TGuidePage): string;
const
  Docs: array[TGuidePage] of string = ('GDOC_VI', 'GDOC_EN', 'GDOC_CLI', 'GDOC_REFVI', 'GDOC_REFEN');
var
  rs: TStream;
begin
  Result := '';
  rs := ResStream(Docs[Page]);
  if rs = nil then
    Exit;
  try
    SetLength(Result, rs.Size);
    if rs.Size > 0 then
      rs.ReadBuffer(Result[1], rs.Size);
  finally
    rs.Free;
  end;
end;

function GuideFile(Page: TGuidePage): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Pages) do
    if not WritePage(Pages[i][0], Pages[i][1]) then
      Exit;
  // phông thương hiệu cạnh trang (trang tham chiếu url('Exo2-Regular.ttf')…) – thiếu thì trang dùng phông hệ thống
  AssetFile(ResFontBody, 'Exo2-Regular.ttf');
  AssetFile(ResFontBodyBold, 'Exo2-Bold.ttf');
  AssetFile(ResFontHead, 'ChakraPetch-SemiBold.ttf');
  AssetFile(ResFontHeadBold, 'ChakraPetch-Bold.ttf');
  Result := AssetDir + Pages[Ord(Page)][1];
end;

end.
