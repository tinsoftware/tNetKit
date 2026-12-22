{ tNetKit – tiện ích giao diện: màu thương hiệu, co giãn theo DPI, phông nhúng (Chakra Petch + Exo 2),
  biểu tượng Lucide (PNG nhúng), nút / thanh đầu / thanh dung lượng vẽ theo nhận diện tinsoftware. }
unit tnk_ui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, ImgList, Forms, Menus, LCLType, LCLIntf, Types, LazUTF8;

type
  TBtnKind = (bkPrimary, bkLight, bkDark, bkGhost, bkWarn, bkOk, bkErr);

  { TTnkButton }

  TTnkButton = class(TCustomControl)
  private
    FKind: TBtnKind;
    FIcon: string;
    FHover, FDown: Boolean;
    FUpper: Boolean;
    FIconOnly: Boolean;
    procedure SetKind(AValue: TBtnKind);
    procedure SetIcon(const AValue: string);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure TextChanged; override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure FitWidth;
    property Kind: TBtnKind read FKind write SetKind;
    property Icon: string read FIcon write SetIcon;
    property Upper: Boolean read FUpper write FUpper;
    property IconOnly: Boolean read FIconOnly write FIconOnly;
    property Caption;
    property OnClick;
    property Hint;
    property ShowHint;
  end;

  { TTnkHeader – thanh đầu nền tối: logo + "tNetKit" (t vàng, phần còn lại xanh) }

  TTnkHeader = class(TCustomControl)
  private
    FSub: string;
    FLogoW: Integer;           // bề rộng vùng logo + tên + câu giới thiệu (tính lúc vẽ)
    FOnLogoClick: TNotifyEvent;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    property SubTitle: string read FSub write FSub;
    { tGKIT mục 5 (Chuẩn tKit 12/2026): bấm logo / tên app (góc trái) = mở Giới thiệu }
    property OnLogoClick: TNotifyEvent read FOnLogoClick write FOnLogoClick;
    property LogoWidth: Integer read FLogoW;
    property Hint;
    property ShowHint;
  end;

  { TTnkPromo – ô giới thiệu app khác của tinsoftware ở góc phải thanh trạng thái (quy ước chung app PC – TS-SKILL,
    kiểu 1 dòng như TPromoSlot của tFolderAudit): vạch ngăn · logo 16 · tên (t đỏ, còn lại xanh) · câu giới thiệu mờ · ↗.
    Rê chuột: nền đậm hơn + gạch chân câu giới thiệu. Chuột phải → Ẩn ô giới thiệu app (OnHideRequest). }

  TTnkPromo = class(TCustomControl)
  private
    FLogoRes, FName, FTag, FLine, FUrl: string;
    FHot, FWarn: Boolean;
    FLogo: TPortableNetworkGraphic;
    FOnHide: TNotifyEvent;
    procedure HideClick(Sender: TObject);
    procedure UpdateHint;
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { tên thật (VD tFolderAudit), câu giới thiệu, link trang giới thiệu; logo từ tài nguyên LogoRes }
    procedure Setup(const ALogoRes, AName, ATag, AUrl: string);
    { ổ lưu sắp đầy → dòng 2 đổi sang câu cảnh báo (chữ cam) }
    procedure SetWarn(AValue: Boolean; const ALine: string);
    { bề rộng vừa nội dung (tối đa MaxW – câu giới thiệu được cắt) }
    function PreferredWidth(MaxW: Integer): Integer;
    property Url: string read FUrl;
    property OnHideRequest: TNotifyEvent read FOnHide write FOnHide;
  end;

  { TTnkUsageBar – thanh dung lượng ổ đĩa }

  TTnkUsageBar = class(TCustomControl)
  private
    FPct: Double;
    FWarn: Integer;
    FText: string;
    FHasData: Boolean;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetData(APct: Double; const AText: string; AWarn: Integer);
    procedure ClearData(const AText: string);
    { bề rộng vừa nội dung một dòng: chữ · thanh · số % }
    function PreferredWidth: Integer;
  end;

function S(V: Integer): Integer;
function FS(Pt: Integer): Integer;
function HexToColor(const Hex: string): TColor;
function IconRes(const Name: string; C: Char; Px: Integer): string;
function LoadIcon(const Name: string; C: Char; Px: Integer): TPortableNetworkGraphic;
procedure DrawIcon(Cv: TCanvas; const Name: string; C: Char; X, Y, Px: Integer);
function AddIconToList(IL: TCustomImageList; const Name: string; C: Char): Integer;
function MakeImageList(AOwner: TComponent; Px: Integer): TImageList;
procedure RegisterBrandFonts;
{ nút / tiêu đề hộp thoại của LCL (Yes/No/OK, Information…) theo ngôn ngữ app – gọi sau I18nInit }
procedure TranslateLclStrings;
function BrandFontsOk: Boolean;
function UIFontBody: string;
function UIFontHead: string;
{ phông ký hiệu của hệ điều hành (✓ ● ⚠ mũi tên…) – Exo 2 / Chakra Petch không có, vẽ thành ô vuông (tGKIT mục 4) }
function SymFont: string;
{ chữ sắp vẽ bằng phông thương hiệu: đổi mũi tên → ← ↔ sang › ‹ – (phông có) để không thành ô vuông }
function SafeSym(const T: string): string;

const
  UI_ZOOMS: array[0..6] of Integer = (90, 100, 110, 120, 135, 150, 175);
  UI_ZOOM_DEFAULT = 110;

var
  UiZoom: Integer = UI_ZOOM_DEFAULT;   // cỡ chữ & giao diện (%) – đặt trước khi dựng cửa sổ
  ClrNavy, ClrNavy2, ClrInk, ClrText, ClrMuted, ClrLine, ClrSoft, ClrPrimary, ClrWarn, ClrDanger, ClrOk,
  ClrTDark, ClrBlue, ClrBg, ClrAccentFile: TColor;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Math, StrUtils, tnk_brand, tnk_assets, tnk_i18n;

function LclStr(Name, Value: AnsiString; Hash: LongInt; Arg: Pointer): AnsiString;
var
  k: string;
begin
  k := LowerCase(Name);
  if Pos('.', k) > 0 then
    k := Copy(k, Pos('.', k) + 1, MaxInt);
  case k of
    'rsmbyes': Result := _('&Có');
    'rsmbno': Result := _('&Không');
    'rsmbok': Result := _('&OK');
    'rsmbcancel': Result := _('Hủy');
    'rsmbabort': Result := _('Dừng');
    'rsmbretry': Result := _('Thử lại');
    'rsmbignore': Result := _('&Bỏ qua');
    'rsmball': Result := _('Tất cả');
    'rsmbnotoall': Result := _('Không với tất cả');
    'rsmbyestoall': Result := _('Có với tất cả');
    'rsmbhelp': Result := _('Trợ giúp');
    'rsmbclose': Result := _('Đóng');
    'rsmtwarning': Result := _('Cảnh báo');
    'rsmterror': Result := _('Lỗi');
    'rsmtinformation': Result := _('Thông tin');
    'rsmtconfirmation': Result := _('Xác nhận');
  else
    Result := Value;
  end;
end;

procedure TranslateLclStrings;
begin
  SetUnitResourceStrings('lclstrconsts', @LclStr, nil);
end;

var
  GFontsOk: Boolean = False;
  GIconCache: TStringList = nil;

function S(V: Integer): Integer;
begin
  Result := MulDiv(V, Screen.PixelsPerInch * UiZoom, 9600);
end;

function FS(Pt: Integer): Integer;
begin
  Result := Max(6, Round((Pt + 1) * UiZoom / 100));   // +1: chữ mặc định to hơn một cỡ
end;

function HexToColor(const Hex: string): TColor;
var
  h: string;
  v: LongInt;
begin
  h := Hex;
  if (h <> '') and (h[1] = '#') then
    Delete(h, 1, 1);
  v := StrToIntDef('$' + h, 0);
  Result := RGBToColor((v shr 16) and $FF, (v shr 8) and $FF, v and $FF);
end;

function BestSize(Px: Integer): Integer;
const
  Sizes: array[0..4] of Integer = (16, 20, 24, 32, 40);
var
  i: Integer;
begin
  for i := 0 to High(Sizes) do
    if Sizes[i] >= Px then
      Exit(Sizes[i]);
  Result := 40;
end;

function IconRes(const Name: string; C: Char; Px: Integer): string;
begin
  Result := 'I_' + UpperCase(StringReplace(Name, '-', '_', [rfReplaceAll])) + '_' + UpCase(C) + '_' +
    IntToStr(BestSize(Px));
end;

function LoadIcon(const Name: string; C: Char; Px: Integer): TPortableNetworkGraphic;
var
  key: string;
  i: Integer;
  rs: TStream;
begin
  Result := nil;
  key := IconRes(Name, C, Px);
  if GIconCache = nil then
  begin
    GIconCache := TStringList.Create;
    GIconCache.Sorted := True;
    GIconCache.OwnsObjects := True;
  end;
  i := GIconCache.IndexOf(key);
  if i >= 0 then
    Exit(TPortableNetworkGraphic(GIconCache.Objects[i]));
  rs := ResStream(key);
  if rs = nil then
    Exit;
  try
    Result := TPortableNetworkGraphic.Create;
    try
      Result.LoadFromStream(rs);
    except
      FreeAndNil(Result);
    end;
  finally
    rs.Free;
  end;
  if Result <> nil then
    GIconCache.AddObject(key, Result);
end;

procedure DrawIcon(Cv: TCanvas; const Name: string; C: Char; X, Y, Px: Integer);
var
  png: TPortableNetworkGraphic;
begin
  png := LoadIcon(Name, C, Px);
  if png = nil then
    Exit;
  if png.Width = Px then
    Cv.Draw(X, Y, png)
  else
    Cv.StretchDraw(Types.Rect(X, Y, X + Px, Y + Px), png);
end;

function AddIconToList(IL: TCustomImageList; const Name: string; C: Char): Integer;
var
  png: TPortableNetworkGraphic;
  bmp: Graphics.TBitmap;
begin
  Result := -1;
  png := LoadIcon(Name, C, IL.Width);
  if png = nil then
    Exit;
  if png.Width = IL.Width then
    Result := IL.Add(png, nil)
  else
  begin
    bmp := Graphics.TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(IL.Width, IL.Height);
      bmp.Transparent := True;
      bmp.Canvas.Brush.Color := clFuchsia;
      bmp.Canvas.FillRect(0, 0, IL.Width, IL.Height);
      bmp.Canvas.StretchDraw(Types.Rect(0, 0, IL.Width, IL.Height), png);
      Result := IL.AddMasked(bmp, clFuchsia);
    finally
      bmp.Free;
    end;
  end;
end;

function MakeImageList(AOwner: TComponent; Px: Integer): TImageList;
begin
  Result := TImageList.Create(AOwner);
  Result.Width := BestSize(Px);
  Result.Height := BestSize(Px);
end;

procedure RegisterBrandFonts;
{$IFDEF WINDOWS}
type
  TAddFontMemResourceEx = function(pbFont: Pointer; cbFont: DWORD; pdv: Pointer; pcFonts: PDWORD): THandle; stdcall;
const
  Names: array[0..3] of string = (ResFontBody, ResFontBodyBold, ResFontHead, ResFontHeadBold);
var
  i: Integer;
  hr: HRSRC;
  hg: HGLOBAL;
  p: Pointer;
  sz, cnt: DWORD;
  f: TAddFontMemResourceEx;
  ok: Integer;
begin
  Pointer(f) := GetProcAddress(GetModuleHandle('gdi32.dll'), 'AddFontMemResourceEx');
  if f = nil then
    Exit;
  ok := 0;
  for i := 0 to High(Names) do
  begin
    hr := FindResource(HInstance, PChar(Names[i]), PChar(10));
    if hr = 0 then
      Continue;
    hg := LoadResource(HInstance, hr);
    p := LockResource(hg);
    sz := SizeofResource(HInstance, hr);
    cnt := 0;
    if (p <> nil) and (f(p, sz, nil, @cnt) <> 0) and (cnt > 0) then
      Inc(ok);
  end;
  GFontsOk := ok = Length(Names);
end;
{$ELSE}
begin
  GFontsOk := (Screen.Fonts.IndexOf(FontBody) >= 0) and (Screen.Fonts.IndexOf(FontHead) >= 0);
end;
{$ENDIF}

function BrandFontsOk: Boolean;
begin
  Result := GFontsOk;
end;

function UIFontBody: string;
begin
  if GFontsOk then
    {$IFDEF LCLGTK2}
    Result := FontBody + ',' // Pango đọc "Exo 2" thành phông "Exo" cỡ 2 – thêm dấu phẩy để giữ nguyên tên
    {$ELSE}
    Result := FontBody
    {$ENDIF}
  else
    Result := 'default';
end;

function SafeSym(const T: string): string;
begin
  Result := T;
  if Pos(#$E2#$86, Result) = 0 then  {noi18n}
    Exit;
  Result := StringReplace(Result, '→', '›', [rfReplaceAll]);
  Result := StringReplace(Result, '←', '‹', [rfReplaceAll]);
  Result := StringReplace(Result, '↔', '–', [rfReplaceAll]);
end;

function SymFont: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Segoe UI Symbol';
  {$ELSE}
  Result := 'DejaVu Sans';
  {$ENDIF}
end;

function UIFontHead: string;
begin
  if GFontsOk then
    Result := FontHead
  else
    Result := 'default';
end;

{ TTnkButton }

constructor TTnkButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents, csCaptureMouse] - [csDoubleClicks];
  FKind := bkLight;
  Height := S(34);
  Width := S(100);
  TabStop := False;
  Cursor := crHandPoint;
  DoubleBuffered := True;
end;

procedure TTnkButton.SetKind(AValue: TBtnKind);
begin
  FKind := AValue;
  Invalidate;
end;

procedure TTnkButton.SetIcon(const AValue: string);
begin
  FIcon := AValue;
  Invalidate;
end;

procedure TTnkButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TTnkButton.EnabledChanged;
begin
  inherited EnabledChanged;
  Invalidate;
end;

procedure TTnkButton.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TTnkButton.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  FDown := False;
  Invalidate;
end;

procedure TTnkButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FDown := True;
    Invalidate;
  end;
end;

procedure TTnkButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDown := False;
  Invalidate;
  inherited MouseUp(Button, Shift, X, Y);
end;

{ viết HOA có dấu tiếng Việt: UTF8UpperCase chưa đổi khối U+1EA0–U+1EF9 (ạ ả ấ … ỹ – chữ thường là mã lẻ) }
function VnUpper(const S: string): string;
var
  u: UnicodeString;
  i: Integer;
begin
  u := UTF8Decode(UTF8UpperCase(S));
  for i := 1 to Length(u) do
    if (Ord(u[i]) >= $1EA1) and (Ord(u[i]) <= $1EF9) and Odd(Ord(u[i])) then
      u[i] := WideChar(Ord(u[i]) - 1);
  Result := UTF8Encode(u);
end;

function BtnText(B: TTnkButton): string;
begin
  if B.Upper then
    Result := VnUpper(B.Caption)
  else
    Result := B.Caption;
end;

procedure SetBtnFont(B: TTnkButton; Cv: TCanvas);
begin
  if B.Kind = bkPrimary then
  begin
    Cv.Font.Name := UIFontHead;
    Cv.Font.Style := [fsBold];
  end
  else
  begin
    Cv.Font.Name := UIFontBody;
    Cv.Font.Style := [];
    if B.Kind in [bkWarn, bkOk, bkErr, bkGhost] then
      Cv.Font.Style := [fsBold];
  end;
  Cv.Font.Size := FS(9);
end;

procedure TTnkButton.FitWidth;
var
  w, ip: Integer;
begin
  Canvas.Font.Assign(Font);
  SetBtnFont(Self, Canvas);
  ip := S(18);
  if FIconOnly then
    Width := Height
  else
  begin
    w := Canvas.TextWidth(BtnText(Self)) + S(28);
    if FIcon <> '' then
      w := w + ip + S(8);
    Width := w;
  end;
end;

procedure TTnkButton.Paint;
var
  bg, fg, br: TColor;
  ic: Char;
  r: TRect;
  txt: string;
  ip, tw, x, y: Integer;
begin
  r := ClientRect;
  case FKind of
    bkPrimary: begin bg := ClrPrimary; fg := clWhite; br := bg; ic := 'W'; end;
    bkDark: begin bg := ClrNavy2; fg := clWhite; br := HexToColor('#334155'); ic := 'W'; end;
    bkGhost: begin bg := ClrNavy2; fg := HexToColor('#E2E8F0'); br := HexToColor('#475569'); ic := 'W'; end;
    bkWarn: begin bg := HexToColor('#B45309'); fg := clWhite; br := bg; ic := 'W'; end;
    bkOk: begin bg := HexToColor('#166534'); fg := clWhite; br := bg; ic := 'W'; end;
    bkErr: begin bg := HexToColor('#B91C1C'); fg := clWhite; br := bg; ic := 'W'; end;
  else
    begin bg := clWhite; fg := ClrText; br := HexToColor('#CBD5E1'); ic := 'D'; end;
  end;
  if not Enabled then
  begin
    if FKind = bkLight then
    begin
      bg := ClrSoft;
      fg := HexToColor('#94A3B8');
    end
    else
    begin
      bg := HexToColor('#94A3B8');
      br := bg;
    end;
  end
  else if FDown then
  begin
    if FKind = bkLight then bg := HexToColor('#E2E8F0')
    else bg := HexToColor('#1E3A8A');
  end
  else if FHover then
  begin
    case FKind of
      bkPrimary: bg := HexToColor('#1D4ED8');
      bkLight: begin bg := HexToColor('#F1F5F9'); br := HexToColor('#94A3B8'); end;
      bkDark, bkGhost: bg := HexToColor('#334155');
      bkWarn: bg := HexToColor('#92400E');
      bkOk: bg := HexToColor('#14532D');
      bkErr: bg := HexToColor('#991B1B');
    end;
  end;
  // nền cha (bo góc)
  Canvas.Brush.Color := Parent.Color;
  if Parent is TTnkHeader then
    Canvas.Brush.Color := ClrNavy;
  Canvas.FillRect(r);
  Canvas.Brush.Color := bg;
  Canvas.Pen.Color := br;
  Canvas.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(8), S(8));
  // chữ + biểu tượng
  Canvas.Font.Assign(Font);
  SetBtnFont(Self, Canvas);
  Canvas.Font.Color := fg;
  Canvas.Brush.Style := bsClear;
  ip := S(18);
  if FIconOnly then
  begin
    DrawIcon(Canvas, FIcon, ic, (Width - ip) div 2, (Height - ip) div 2, ip);
  end
  else
  begin
    txt := BtnText(Self);
    tw := Canvas.TextWidth(txt);
    if FIcon <> '' then
      x := (Width - (tw + ip + S(8))) div 2
    else
      x := (Width - tw) div 2;
    if FIcon <> '' then
    begin
      DrawIcon(Canvas, FIcon, ic, x, (Height - ip) div 2, ip);
      x := x + ip + S(8);
    end;
    y := (Height - Canvas.TextHeight('Ag')) div 2;
    Canvas.TextOut(x, y, txt);
  end;
  Canvas.Brush.Style := bsSolid;
  if Focused then
  begin
    Canvas.Pen.Color := HexToColor('#93C5FD');
    Canvas.Brush.Style := bsClear;
    Canvas.RoundRect(r.Left + 1, r.Top + 1, r.Right - 1, r.Bottom - 1, S(8), S(8));
    Canvas.Brush.Style := bsSolid;
  end;
end;

{ TTnkHeader }

constructor TTnkHeader.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls];
  Color := ClrNavy;
  Height := S(60);
  DoubleBuffered := True;
  FSub := _(AppTagline);
end;

procedure TTnkHeader.Paint;
var
  png: TPortableNetworkGraphic;
  rs: TStream;
  x, lg, ty: Integer;
begin
  Canvas.Brush.Color := ClrNavy;
  Canvas.FillRect(ClientRect);
  lg := S(40);
  x := S(14);
  rs := ResStream(ResLogo64);
  if rs <> nil then
  try
    png := TPortableNetworkGraphic.Create;
    try
      png.LoadFromStream(rs);
      Canvas.StretchDraw(Types.Rect(x, (Height - lg) div 2, x + lg, (Height - lg) div 2 + lg), png);
    finally
      png.Free;
    end;
  finally
    rs.Free;
  end;
  x := x + lg + S(12);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(15);
  ty := S(8);
  Canvas.Font.Color := ClrTDark;
  Canvas.TextOut(x, ty, 't');
  x := x + Canvas.TextWidth('t');
  Canvas.Font.Color := ClrBlue;
  Canvas.TextOut(x, ty, AppNameRest);
  FLogoW := x + Canvas.TextWidth(AppNameRest) + S(8);
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := HexToColor('#94A3B8');
  Canvas.TextOut(S(66), ty + S(27), FSub);
  if S(66) + Canvas.TextWidth(FSub) + S(8) > FLogoW then
    FLogoW := S(66) + Canvas.TextWidth(FSub) + S(8);
  Canvas.Brush.Style := bsSolid;
end;

procedure TTnkHeader.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if Assigned(FOnLogoClick) and (X < FLogoW) then
    Cursor := crHandPoint
  else
    Cursor := crDefault;
end;

procedure TTnkHeader.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button = mbLeft) and Assigned(FOnLogoClick) and (X < FLogoW) then
    FOnLogoClick(Self);
end;

{ TTnkPromo }

constructor TTnkPromo.Create(AOwner: TComponent);
var
  mi: TMenuItem;
begin
  inherited Create(AOwner);
  Cursor := crHandPoint;
  ShowHint := True;
  PopupMenu := TPopupMenu.Create(Self);
  mi := TMenuItem.Create(PopupMenu);
  mi.Caption := _('Ẩn ô giới thiệu app');
  mi.OnClick := @HideClick;
  PopupMenu.Items.Add(mi);
end;

destructor TTnkPromo.Destroy;
begin
  FLogo.Free;
  inherited Destroy;
end;

procedure TTnkPromo.HideClick(Sender: TObject);
begin
  if Assigned(FOnHide) then
    FOnHide(Self);
end;

procedure TTnkPromo.UpdateHint;
begin
  Hint := Format(_('%s – %s'), [FName, FTag]) + LineEnding +
    _('Ứng dụng khác của tinsoftware – bấm để mở trang giới thiệu') + LineEnding + FUrl;
end;

procedure TTnkPromo.Setup(const ALogoRes, AName, ATag, AUrl: string);
var
  rs: TStream;
begin
  FLogoRes := ALogoRes;
  FName := AName;
  FTag := ATag;
  FLine := ATag;
  FUrl := AUrl;
  FreeAndNil(FLogo);
  rs := ResStream(ALogoRes);
  if rs <> nil then
  try
    FLogo := TPortableNetworkGraphic.Create;
    FLogo.LoadFromStream(rs);
  finally
    rs.Free;
  end;
  UpdateHint;
  Invalidate;
end;

procedure TTnkPromo.SetWarn(AValue: Boolean; const ALine: string);
begin
  if (FWarn = AValue) and (FLine = IfThen(AValue, ALine, FTag)) then
    Exit;
  FWarn := AValue;
  FLine := IfThen(AValue, ALine, FTag);
  Invalidate;
end;

function TTnkPromo.PreferredWidth(MaxW: Integer): Integer;
var
  bmp: Graphics.TBitmap;
  w1, w2: Integer;
begin
  bmp := Graphics.TBitmap.Create;   // đo trên bitmap riêng: chạy được cả khi ô chưa hiện
  try
    bmp.SetSize(4, 4);
    bmp.Canvas.Font.Name := UIFontHead;
    bmp.Canvas.Font.Style := [fsBold];
    bmp.Canvas.Font.Size := FS(9);
    w1 := bmp.Canvas.TextWidth(FName);
    bmp.Canvas.Font.Name := UIFontBody;
    bmp.Canvas.Font.Style := [fsUnderline];
    bmp.Canvas.Font.Size := FS(8);
    w2 := bmp.Canvas.TextWidth(' · ' + FLine);
  finally
    bmp.Free;
  end;
  Result := Min(MaxW, S(10) + S(16) + S(6) + w1 + w2 + S(8) + S(14) + S(10));
end;

procedure TTnkPromo.MouseEnter;
begin
  inherited MouseEnter;
  FHot := True;
  Invalidate;
end;

procedure TTnkPromo.MouseLeave;
begin
  inherited MouseLeave;
  FHot := False;
  Invalidate;
end;

{ Một dòng (giống TPromoSlot.Lines = 1 của tFolderAudit): vạch ngăn · logo 16 · tên (t đỏ, còn lại xanh) ·
  " · câu giới thiệu" chữ mờ (cắt "…") · biểu tượng external-link }
procedure TTnkPromo.Paint;
var
  x, lg, rx, ty: Integer;
  nm, tg: string;
  u: UnicodeString;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := IfThen(FHot, HexToColor('#CBD5E1'), HexToColor('#E2E8F0'));
  Canvas.FillRect(ClientRect);
  Canvas.Pen.Color := HexToColor('#CBD5E1');
  Canvas.Line(0, S(8), 0, Height - S(8));
  Canvas.Brush.Style := bsClear;
  x := S(10);
  lg := S(16);
  if FLogo <> nil then
    Canvas.StretchDraw(Types.Rect(x, (Height - lg) div 2, x + lg, (Height - lg) div 2 + lg), FLogo);
  x := x + lg + S(6);
  nm := FName;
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
  if FHot then
    Canvas.Font.Style := [fsUnderline];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := IfThen(FWarn, ClrWarn, ClrMuted);   // ổ sắp đầy → câu cảnh báo chữ cam
  tg := ' · ' + FLine;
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
  Canvas.Brush.Style := bsSolid;
end;

{ TTnkUsageBar }

constructor TTnkUsageBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Height := S(24);
  DoubleBuffered := True;
  FWarn := 85;
end;

procedure TTnkUsageBar.SetData(APct: Double; const AText: string; AWarn: Integer);
begin
  FPct := APct;
  FText := AText;
  FWarn := AWarn;
  FHasData := True;
  Invalidate;
end;

procedure TTnkUsageBar.ClearData(const AText: string);
begin
  FHasData := False;
  FText := AText;
  Invalidate;
end;

{ hàng trên / dưới cùng có nét chữ (tính từ đỉnh ô chữ) – để canh giữa theo nét thật, không theo TextHeight }
procedure InkRows(F: TFont; const T: string; out ATop, ABottom: Integer);
var
  bmp: Graphics.TBitmap;
  x, y, w, h: Integer;
  row: Boolean;
begin
  ATop := 0;
  ABottom := -1;
  bmp := Graphics.TBitmap.Create;
  try
    bmp.Canvas.Font.Assign(F);
    w := bmp.Canvas.TextWidth(T) + 2;
    h := bmp.Canvas.TextHeight(T) + 2;
    bmp.SetSize(w, h);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, w, h);
    bmp.Canvas.Font.Color := clBlack;
    bmp.Canvas.TextOut(0, 0, T);
    ATop := h;
    for y := 0 to h - 1 do
    begin
      row := False;
      for x := 0 to w - 1 do
        if Red(ColorToRGB(bmp.Canvas.Pixels[x, y])) < 160 then
        begin
          row := True;
          Break;
        end;
      if row then
      begin
        if y < ATop then
          ATop := y;
        ABottom := y;
      end;
    end;
  finally
    bmp.Free;
  end;
end;

const
  USAGE_BAR_W = 110;   // độ dài thanh dung lượng (trước khi nhân DPI)

function TTnkUsageBar.PreferredWidth: Integer;
var
  bmp: Graphics.TBitmap;
begin
  bmp := Graphics.TBitmap.Create;
  try
    bmp.SetSize(4, 4);
    bmp.Canvas.Font.Name := UIFontBody;
    bmp.Canvas.Font.Size := FS(8);
    Result := bmp.Canvas.TextWidth(FText);
    if FHasData then
    begin
      bmp.Canvas.Font.Name := UIFontHead;
      bmp.Canvas.Font.Style := [fsBold];
      bmp.Canvas.Font.Size := FS(9);
      Result := Result + S(10) + S(USAGE_BAR_W) + S(8) + bmp.Canvas.TextWidth('100%');
    end;
  finally
    bmp.Free;
  end;
  Inc(Result, S(2));
end;

{ Một dòng, canh giữa theo chiều dọc: "Ổ lưu: trống …" · thanh · số % (canh theo nét chữ thật – số không có phần dưới dòng) }
procedure TTnkUsageBar.Paint;
var
  r, b: TRect;
  col: TColor;
  pct: string;
  cy, it, ib, x, pw: Integer;
begin
  r := ClientRect;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(r);
  cy := r.Height div 2;
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Size := FS(8);
  Canvas.Font.Style := [];
  Canvas.Font.Color := ClrMuted;
  Canvas.Brush.Style := bsClear;
  InkRows(Canvas.Font, 'H0', it, ib);   // canh theo chiều cao chữ hoa – dấu tiếng Việt không làm lệch
  if ib > it then
    Canvas.TextOut(0, cy - (it + ib + 1) div 2, FText)
  else
    Canvas.TextOut(0, cy - Canvas.TextHeight('Ag') div 2, FText);
  x := Canvas.TextWidth(FText) + S(10);
  Canvas.Brush.Style := bsSolid;
  if not FHasData then
    Exit;
  if FPct >= FWarn then
    col := ClrDanger
  else if FPct >= FWarn - 10 then
    col := ClrWarn
  else
    col := ClrPrimary;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(9);
  pct := FormatFloat('0', FPct) + '%';
  pw := Canvas.TextWidth('100%');
  b := Types.Rect(x, cy - S(3), Max(x + S(20), r.Right - pw - S(8)), cy + S(3));
  // rãnh thanh (phần còn trống) đậm hơn nền thanh trạng thái
  Canvas.Pen.Color := HexToColor('#CBD5E1');
  Canvas.Brush.Color := HexToColor('#CBD5E1');
  Canvas.RoundRect(b.Left, b.Top, b.Right, b.Bottom, S(6), S(6));
  Canvas.Brush.Color := col;
  Canvas.Pen.Color := col;
  Canvas.RoundRect(b.Left, b.Top, b.Left + Round((b.Right - b.Left) * EnsureRange(FPct, 0, 100) / 100), b.Bottom, S(6), S(6));
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Color := col;
  InkRows(Canvas.Font, pct, it, ib);
  if ib > it then
    Canvas.TextOut(b.Right + S(8), cy - (it + ib + 1) div 2, pct)
  else
    Canvas.TextOut(b.Right + S(8), cy - Canvas.TextHeight(pct) div 2, pct);
  Canvas.Brush.Style := bsSolid;
end;

initialization
  ClrNavy := HexToColor(HexNavy);
  ClrNavy2 := HexToColor(HexNavy2);
  ClrInk := HexToColor(HexInk);
  ClrText := HexToColor(HexText);
  ClrMuted := HexToColor(HexMuted);
  ClrLine := HexToColor(HexLine);
  ClrSoft := HexToColor(HexSoft);
  ClrPrimary := HexToColor(HexPrimary);
  ClrWarn := HexToColor(HexWarn);
  ClrDanger := HexToColor(HexDanger);
  ClrOk := HexToColor(HexOk);
  ClrTDark := HexToColor(HexTDark);
  ClrBlue := HexToColor(HexBlue);
  ClrBg := HexToColor('#F8FAFC');
  ClrAccentFile := HexToColor('#64748B');

finalization
  GIconCache.Free;
end.
