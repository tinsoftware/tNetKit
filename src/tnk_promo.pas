{ tNetKit (chép từ tFolderAudit tfa_promo) – ô giới thiệu app khác của tinsoftware ở góc phải thanh trạng thái (quy ước chung app PC – TS-SKILL).
  Logo + tên app (chữ "t" đỏ, phần còn lại xanh) + câu giới thiệu ngắn; bấm = mở trang của app trên trình duyệt.
  Nhiều app thì xoay vòng; chuột phải ẩn / hiện (ghi nhớ trong cài đặt). Không gửi dữ liệu gì – chỉ mở liên kết khi bấm.
  Thêm app: thêm dòng vào SISTER_APPS + logo assets/brand/apps/<khóa>.svg (scripts/build-assets.sh). }
unit tnk_promo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, Menus;

type
  TSisterApp = record
    Key: string;        // khóa logo: tài nguyên APP_<KEY>_<cỡ>
    Name: string;       // tên thật, VD tVideoAuto
    TagVi, TagEn: string;
    Url: string;        // trang giới thiệu / tải về
  end;

const
  SISTER_APPS: array[0..3] of TSisterApp = (
    (Key: 'TFOLDERAUDIT'; Name: 'tFolderAudit';
     TagVi: 'Dung lượng & phân quyền thư mục';
     TagEn: 'Folder size & permission audit';
     Url: 'https://tinsoftware.net/app/tfolderaudit'),
    (Key: 'TVIDEOAUTO'; Name: 'tVideoAuto';
     TagVi: 'Tải video HD & tự ghi livestream';
     TagEn: 'HD video downloader & auto livestream recorder';
     Url: 'https://tinsoftware.net/app/tvideoauto'),
    (Key: 'TCLEANKIT'; Name: 'tCleanKit';
     TagVi: 'Dọn rác máy tính, rác AI & ứng dụng an toàn';
     TagEn: 'Safe cleanup of PC, AI & app junk';
     Url: 'https://tinsoftware.net/app/tcleankit'),
    (Key: 'TMEDIAKIT'; Name: 'tMediaKit';
     TagVi: 'Dựng video, karaoke, audio & ảnh';
     TagEn: 'Video editing, karaoke, audio & photo';
     Url: 'https://tinsoftware.net/app/tmediakit')
  );

type
  { TPromoSlot }
  TPromoSlot = class(TCustomControl)
  private
    FIdx: Integer;
    FLines: Integer;
    FHover: Boolean;
    FLogo: TPicture;
    FTimer: TTimer;
    FOnHide: TNotifyEvent;
    FMenu: TPopupMenu;
    procedure LoadLogo;
    procedure Tick(Sender: TObject);
    procedure HideClick(Sender: TObject);
    function Tagline: string;
    function LogoSize: Integer;
  protected
    procedure Paint; override;
    procedure PaintOneLine;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure Click; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { bề rộng vừa nội dung (tối đa MaxW – câu giới thiệu được cắt) }
    function PreferredWidth(MaxW: Integer): Integer;
    function HasApps: Boolean;
    { 1 = một dòng (thanh trạng thái ít thông tin, cao ~28px: logo 16 · tên · câu giới thiệu · ↗)
      2 = hai dòng (thanh trạng thái nhiều thông tin trên 2 dòng, cao ~44px: logo 28 · tên / câu giới thiệu – như tVideoAuto) }
    procedure SetLines(AValue: Integer);
    property Lines: Integer read FLines write SetLines;
    property OnHideRequest: TNotifyEvent read FOnHide write FOnHide;
  end;

implementation

uses
  LCLIntf, Types, Math, StrUtils, LCLType, tnk_ui, tnk_brand, tnk_assets, tnk_sys, tnk_i18n, tkit_link;

function AppAllowed(I: Integer): Boolean;
begin
  Result := not SameText(SISTER_APPS[I].Name, AppName);   // không tự giới thiệu chính mình
end;

constructor TPromoSlot.Create(AOwner: TComponent);
var
  mi: TMenuItem;
  i, n: Integer;
begin
  inherited Create(AOwner);
  FLogo := TPicture.Create;
  FIdx := -1;
  FLines := 1;
  for i := 0 to High(SISTER_APPS) do
    if AppAllowed(i) then
    begin
      FIdx := i;
      Break;
    end;
  Cursor := crHandPoint;
  ShowHint := True;
  FMenu := TPopupMenu.Create(Self);
  FMenu.Images := MakeImageList(Self, S(16));
  mi := TMenuItem.Create(FMenu);
  mi.Caption := _('Ẩn ô giới thiệu app');
  mi.ImageIndex := AddIconToList(FMenu.Images, 'eye-off', 'D');
  mi.OnClick := @HideClick;
  FMenu.Items.Add(mi);
  PopupMenu := FMenu;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 30000;   // nhiều app: đổi sau mỗi 30 giây
  FTimer.OnTimer := @Tick;
  n := 0;
  for i := 0 to High(SISTER_APPS) do
    if AppAllowed(i) then
      Inc(n);
  FTimer.Enabled := n > 1;
  LoadLogo;
end;

destructor TPromoSlot.Destroy;
begin
  FLogo.Free;
  inherited Destroy;
end;

function TPromoSlot.HasApps: Boolean;
begin
  Result := FIdx >= 0;
end;

procedure TPromoSlot.LoadLogo;
var
  rs: TStream;
begin
  FLogo.Clear;
  if FIdx < 0 then
    Exit;
  rs := ResStream('APP_' + SISTER_APPS[FIdx].Key + '_' + IntToStr(IfThen(LogoSize > 32, 40, IfThen(LogoSize > 24, 32, IfThen(LogoSize > 20, 24, IfThen(LogoSize > 16, 20, 16))))));
  if rs = nil then
    Exit;
  try
    try
      FLogo.LoadFromStreamWithFileExt(rs, 'png');
    except
      FLogo.Clear;
    end;
  finally
    rs.Free;
  end;
  Hint := Format(_('%s – %s'), [SISTER_APPS[FIdx].Name, Tagline]) + LineEnding +
    KitPromoHint + LineEnding + SISTER_APPS[FIdx].Url;
end;

function TPromoSlot.Tagline: string;
begin
  if FIdx < 0 then
    Exit('');
  if IsVi then
    Result := SISTER_APPS[FIdx].TagVi
  else
    Result := SISTER_APPS[FIdx].TagEn;
end;

procedure TPromoSlot.Tick(Sender: TObject);
var
  n: Integer;
begin
  n := 0;
  repeat
    FIdx := (FIdx + 1) mod Length(SISTER_APPS);
    Inc(n);
  until AppAllowed(FIdx) or (n > Length(SISTER_APPS));
  LoadLogo;
  Invalidate;
end;

procedure TPromoSlot.HideClick(Sender: TObject);
begin
  if Assigned(FOnHide) then
    FOnHide(Self);
end;

function TPromoSlot.PreferredWidth(MaxW: Integer): Integer;
var
  bmp: TBitmap;
  w1, w2: Integer;
begin
  if FIdx < 0 then
    Exit(0);
  bmp := TBitmap.Create;   // đo trên bitmap riêng: chạy được cả khi ô chưa hiện
  try
    bmp.SetSize(4, 4);
    bmp.Canvas.Font.Name := UIFontHead;
    bmp.Canvas.Font.Style := [fsBold];
    bmp.Canvas.Font.Size := FS(10);
    w1 := bmp.Canvas.TextWidth(SISTER_APPS[FIdx].Name);
    bmp.Canvas.Font.Name := UIFontBody;
    bmp.Canvas.Font.Style := [fsUnderline];
    bmp.Canvas.Font.Size := FS(8);
    w2 := bmp.Canvas.TextWidth(Tagline);
  finally
    bmp.Free;
  end;
  if FLines >= 2 then
    Result := S(12) + LogoSize + S(10) + Max(w1, w2) + S(14)
  else
  begin
    bmp := TBitmap.Create;
    try
      bmp.SetSize(4, 4);
      bmp.Canvas.Font.Name := UIFontHead;
      bmp.Canvas.Font.Style := [fsBold];
      bmp.Canvas.Font.Size := FS(9);
      w1 := bmp.Canvas.TextWidth(SISTER_APPS[FIdx].Name);
      bmp.Canvas.Font.Name := UIFontBody;
      bmp.Canvas.Font.Style := [fsUnderline];
      bmp.Canvas.Font.Size := FS(8);
      w2 := bmp.Canvas.TextWidth(' · ' + Tagline);
    finally
      bmp.Free;
    end;
    Result := S(10) + LogoSize + S(6) + w1 + w2 + S(8) + S(14) + S(14);
  end;
  if Result > MaxW then
    Result := MaxW;
end;

function TPromoSlot.LogoSize: Integer;
begin
  if FLines >= 2 then
    Result := S(28)
  else
    Result := S(16);
end;

procedure TPromoSlot.SetLines(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 1, 2);
  if AValue = FLines then
    Exit;
  FLines := AValue;
  LoadLogo;
  Invalidate;
end;

{ Một dòng: vạch ngăn · logo 16 · tên (t đỏ, còn lại xanh) · " · câu giới thiệu" (cắt …) · biểu tượng mở link }
procedure TPromoSlot.PaintOneLine;
var
  x, ty, lg, rx: Integer;
  nm, tg: string;
  u: UnicodeString;
begin
  Canvas.Pen.Color := HexToColor('#CBD5E1');
  Canvas.Line(0, S(5), 0, Height - S(5));
  Canvas.Brush.Style := bsClear;
  x := S(10);
  lg := LogoSize;
  if FLogo.Graphic <> nil then
    Canvas.StretchDraw(Types.Rect(x, (Height - lg) div 2, x + lg, (Height - lg) div 2 + lg), FLogo.Graphic);
  x := x + lg + S(6);
  nm := SISTER_APPS[FIdx].Name;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(9);
  ty := (Height - Canvas.TextHeight('Ag')) div 2;
  if Copy(nm, 1, 1) = 't' then
  begin
    Canvas.Font.Color := HexToColor(HexTLight);
    Canvas.TextOut(x, ty, 't');
    x := x + Canvas.TextWidth('t');
    nm := Copy(nm, 2, MaxInt);
  end;
  Canvas.Font.Color := HexToColor(HexBlue);
  Canvas.TextOut(x, ty, nm);
  x := x + Canvas.TextWidth(nm);
  rx := Width - S(10) - S(14) - S(6);
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  if FHover then
    Canvas.Font.Style := [fsUnderline];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := ClrMuted;
  tg := ' · ' + Tagline;
  if x + Canvas.TextWidth(tg) > rx then
  begin
    u := UTF8Decode(tg);
    while (Length(u) > 4) and (x + Canvas.TextWidth(UTF8Encode(u) + '…') > rx) do
      SetLength(u, Length(u) - 1);
    tg := IfThen(Length(u) > 4, UTF8Encode(u) + '…', '');
  end;
  if tg <> '' then
    Canvas.TextOut(x, (Height - Canvas.TextHeight('Ag')) div 2, tg);
  DrawIcon(Canvas, 'external-link', 'D', Width - S(10) - S(14), (Height - S(14)) div 2, S(14));
end;

{ Hai dòng (giống tVideoAuto): logo bên trái, 2 dòng – tên app (t đỏ, phần còn lại xanh) / câu giới thiệu mờ }
procedure TPromoSlot.Paint;
var
  x, lg, rx, h1, h2, ty: Integer;
  nm, tg: string;
  u: UnicodeString;
begin
  Canvas.Brush.Style := bsSolid;
  if FHover then
    Canvas.Brush.Color := HexToColor('#CBD5E1')
  else
    Canvas.Brush.Color := HexToColor('#E2E8F0');
  Canvas.FillRect(ClientRect);
  if FIdx < 0 then
    Exit;
  if FLines < 2 then
  begin
    PaintOneLine;
    Exit;
  end;
  Canvas.Brush.Style := bsClear;
  x := S(12);
  lg := LogoSize;
  if FLogo.Graphic <> nil then
    Canvas.StretchDraw(Types.Rect(x, (Height - lg) div 2, x + lg, (Height - lg) div 2 + lg), FLogo.Graphic);
  x := x + lg + S(10);
  rx := Width - S(10);
  // đo 2 dòng để canh giữa theo chiều dọc
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(10);
  h1 := Canvas.TextHeight('Ag');
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  Canvas.Font.Size := FS(8);
  h2 := Canvas.TextHeight('Ag');
  ty := (Height - h1 - h2 - S(1)) div 2;
  // dòng 1: tên app
  nm := SISTER_APPS[FIdx].Name;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(10);
  if Copy(nm, 1, 1) = 't' then
  begin
    Canvas.Font.Color := HexToColor(HexTLight);
    Canvas.TextOut(x, ty, 't');
    nm := Copy(nm, 2, MaxInt);
    Canvas.Font.Color := HexToColor(HexBlue);
    Canvas.TextOut(x + Canvas.TextWidth('t'), ty, nm);
  end
  else
  begin
    Canvas.Font.Color := HexToColor(HexBlue);
    Canvas.TextOut(x, ty, nm);
  end;
  // dòng 2: câu giới thiệu (cắt cho vừa)
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  if FHover then
    Canvas.Font.Style := [fsUnderline];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := ClrMuted;
  tg := Tagline;
  if x + Canvas.TextWidth(tg) > rx then
  begin
    u := UTF8Decode(tg);
    while (Length(u) > 4) and (x + Canvas.TextWidth(UTF8Encode(u) + '…') > rx) do
      SetLength(u, Length(u) - 1);
    tg := IfThen(Length(u) > 4, UTF8Encode(u) + '…', '');
  end;
  if tg <> '' then
    Canvas.TextOut(x, ty + h1 + S(1), tg);
end;

procedure TPromoSlot.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TPromoSlot.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  Invalidate;
end;

procedure TPromoSlot.Click;
begin
  inherited Click;
  // tKit Link mục 6b: đã có trên máy → mở app; chưa có → trang giới thiệu
  if (FIdx >= 0) and not KitLaunchIfInstalled(SISTER_APPS[FIdx].Name) then
    OpenURL(SISTER_APPS[FIdx].Url);
end;

end.
