{ tNetKit – cửa sổ Hướng dẫn trong app (kiểu tFolderAudit): Hướng dẫn sử dụng + Dòng lệnh, tiếng Việt / tiếng Anh.
  Mục lục bên trái (nhấp là nhảy tới mục, tự đánh dấu mục đang đọc), ô tìm (không phân biệt dấu), nội dung tự vẽ bằng màu & phông
  tinsoftware (Chakra Petch tiêu đề, Exo 2 nội dung), khối lệnh có nút Sao chép, link bấm được (#mục, trang khác, web).
  Nội dung = bản khối GDOC_VI / GDOC_EN / GDOC_CLI (assets/tnk_guide.res) do scripts/gen_guide.py sinh từ docs/*.md
  (mỗi dòng một khối, trường cách bằng TAB). "Mở trong trình duyệt (in)" mở bản HTML cùng gói (tnk_guide.GuideFile). }
unit tnk_guideform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Math, Types, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, LCLType, LCLIntf, Clipbrd,
  LazUTF8, tnk_field;

type
  TGuideKind = (gkUser, gkCli);

  { TGuideView – vùng nội dung tự vẽ (bản khối của docs/*.md), cuộn dọc; dùng chung cửa sổ Hướng dẫn và Công cụ › Tra cứu }
  TGFont = (gfBody, gfBold, gfItal, gfCode, gfH1, gfH2, gfH3, gfPre, gfCap, gfTh, gfLink, gfSym);
  TOpKind = (okText, okFill, okBox, okLine, okCopy, okImg);

  TGOp = record
    K: TOpKind;
    R: TRect;
    S: string;
    F: TGFont;
    C: TColor;
    N: Integer;      // okCopy: chỉ số khối lệnh
    L: string;       // okText: đích link ('#id', 'file.md#id', 'https://…')
  end;

  { hình (dòng IMG – PNG nhúng GIMG_…): ảnh gốc + bản đã thu nhỏ đúng cỡ đang vẽ }
  TGImg = class
    Src: TPortableNetworkGraphic;
    Bmp: TBitmap;
    destructor Destroy; override;
  end;

  TGSection = record
    Id, Title: string;
    Level, Y: Integer;
  end;

  TTok = record
    S: string;
    F: TGFont;
    Sp: Boolean;     // có dấu cách sau
    L: string;       // link
  end;
  TToks = array of TTok;

  TSecEvent = procedure(Index: Integer) of object;
  TLinkEvent = procedure(const Target: string) of object;

  { TGuideView – vùng nội dung tự vẽ, cuộn dọc }

  TGuideView = class(TCustomControl)
  private
    FDoc: string;
    FOps: array of TGOp;
    FN: Integer;
    FSecs: array of TGSection;
    FCodes: TStringList;
    FImgs: TStringList;   // tên tài nguyên → TGImg
    FTop, FDocH, FLayW: Integer;
    FBar: TScrollBar;
    FHit, FCopied, FCurSec, FHotCopy, FHotLink: Integer;
    FTimer: TTimer;
    FMeas: TBitmap;
    FFH: array[TGFont] of Integer;
    FOnSec: TSecEvent;
    FOnLink: TLinkEvent;
    procedure SetF(Cv: TCanvas; F: TGFont);
    function TW(F: TGFont; const S: string): Integer;
    procedure Add(K: TOpKind; const R: TRect; const S: string; F: TGFont; C: TColor; N: Integer = 0; const L: string = '');
    procedure Flow(const Txt: string; X0, XR: Integer; var Y: Integer; Base: TGFont; Clr: TColor);
    procedure Layout;
    procedure BarChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure CheckSec;
    function LineH: Integer;
    function OpAt(X, Y: Integer; K: TOpKind; Link: Boolean = False): Integer;
    function ImgFor(const ResName: string; W, H: Integer): TBitmap;
  protected
    procedure Paint; override;
    procedure Resize; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetDoc(const Doc: string);
    procedure ScrollTo(Y: Integer);
    procedure GoSection(I: Integer);
    function SectionOf(const Id: string): Integer;
    function FindNext(const Q: string): Boolean;
    property OnSection: TSecEvent read FOnSec write FOnSec;
    property OnLink: TLinkEvent read FOnLink write FOnLink;
    { mục lục (dùng ở trang Tra cứu – tnk_refview) }
    function SecCount: Integer;
    function SecTitle(I: Integer): string;
    function SecLevel(I: Integer): Integer;
    function SecId(I: Integer): string;
  end;


{ mở cửa sổ hướng dẫn (đang có hộp thoại thì mở dạng hộp thoại); Anchor = id mục hoặc số mục ('4' = mục 4. …) – '' = đầu trang.
  Exe thiếu tài nguyên hướng dẫn → mở bản trực tuyến. }
procedure ShowGuide(Kind: TGuideKind = gkUser; const Anchor: string = '');

implementation

uses
  IntfGraphics, LazCanvas, FPCanvas, GraphType, tnk_brand, tnk_ui, tnk_i18n, tnk_guide, tnk_combo, tnk_assets;

type
  { TGuideForm }

  TGuideForm = class(TForm)
  private
    FKind: TGuideKind;
    FVi, FSync: Boolean;
    FHd: TTnkHeader;
    FLeft: TPanel;
    FBtnUser, FBtnYt, FBtnWeb: TTnkButton;
    FFind: TEdit;
    FFindMsg: TLabel;
    FToc: TTreeView;
    FLang: TTnkCombo;
    FView: TGuideView;
    procedure Load;
    procedure TocSel(Sender: TObject);
    procedure TocDraw(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ViewSec(Index: Integer);
    procedure FindKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure KindClick(Sender: TObject);
    procedure LangChange(Sender: TObject);
    procedure WebClick(Sender: TObject);
    procedure ViewLink(const Target: string);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DoFind;
  public
    constructor CreateGuide(AOwner: TComponent);
    procedure Open(Kind: TGuideKind; const Anchor: string);
  end;

var
  GuideWin: TGuideForm = nil;

function MonoFont: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Consolas';
  {$ELSE}
  Result := 'DejaVu Sans Mono';
  {$ENDIF}
end;

{ ký tự ở T[I] là ký hiệu phông thương hiệu không có (mũi tên, hình học, ⓘ, emoji…): số byte UTF-8, 0 nếu không }
function SymLen(const T: string; I: Integer): Integer;
begin
  Result := 0;
  if (T[I] = #$E2) and (I + 2 <= Length(T)) and (Ord(T[I + 1]) >= $86) then  {noi18n}
    Result := 3
  else if (T[I] = #$F0) and (I + 3 <= Length(T)) then
    Result := 4;
end;

const
  VN_LO = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ'; {noi18n}
  VN_BASE = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

{ chữ thường, bỏ dấu tiếng Việt – tìm "tai video" khớp "Tải video" }
function SearchFold(const S: string): string;
var
  u, lo: UnicodeString;
  i, k: Integer;
begin
  u := UTF8Decode(UTF8LowerCase(S));
  lo := UTF8Decode(VN_LO);
  for i := 1 to Length(u) do
    if Ord(u[i]) > 127 then
    begin
      k := Pos(u[i], lo);
      if k > 0 then
        u[i] := WideChar(VN_BASE[k]);
    end;
  Result := UTF8Encode(u);
end;

{ đổi **đậm**, *nghiêng*, `mã` thành chữ thường (đo cột bảng, mục lục, tìm) }
function Plain(const S: string): string;
var
  i, j, k: Integer;
begin
  Result := StringReplace(S, '**', '', [rfReplaceAll]);
  Result := StringReplace(Result, '`', '', [rfReplaceAll]);
  // [nhãn](đích) → nhãn
  i := Pos('](', Result);
  while i > 0 do
  begin
    j := RPosEx('[', Result, i);
    k := PosEx(')', Result, i);
    if (j = 0) or (k = 0) then
      Break;
    Result := Copy(Result, 1, j - 1) + Copy(Result, j + 1, i - j - 1) + Copy(Result, k + 1, MaxInt);
    i := Pos('](', Result);
  end;
end;

{ tách đoạn chữ thành các từ kèm kiểu chữ; [nhãn](đích) và https://… thành link }
function Tokenize(const T: string; Base: TGFont): TToks;
var
  i, j, k, n: Integer;
  w, lab, dst: string;
  bold, ital: Boolean;
  p: TStringArray;

  function CurF: TGFont;
  begin
    if Base <> gfBody then
      Result := Base
    else if bold then
      Result := gfBold
    else if ital then
      Result := gfItal
    else
      Result := gfBody;
  end;

  procedure Push(const S: string; F: TGFont; Sp: Boolean; const L: string = '');
  var
    q: Integer;
  begin
    if S = '' then
    begin
      if Sp and (n > 0) then
        Result[n - 1].Sp := True;
      Exit;
    end;
    // từ là địa chỉ web → link (dấu câu cuối không thuộc link)
    if (L = '') and (F in [gfBody, gfBold, gfItal, gfTh]) and (StartsText('https://', S) or StartsText('http://', S)) then
    begin
      q := Length(S);
      while (q > 0) and (S[q] in ['.', ',', ';', ':', ')']) do
        Dec(q);
      Push(Copy(S, 1, q), gfLink, (q = Length(S)) and Sp, Copy(S, 1, q));
      if q < Length(S) then
        Push(Copy(S, q + 1, MaxInt), F, Sp);
      Exit;
    end;
    if n >= Length(Result) then
      SetLength(Result, n * 2 + 16);
    Result[n].S := S;
    Result[n].F := F;
    Result[n].Sp := Sp;
    Result[n].L := L;
    Inc(n);
  end;

  procedure PushCode(const C: string; SpAfter: Boolean);
  var
    k2: Integer;
  begin
    if Base in [gfH1, gfH2, gfH3, gfCap] then
    begin
      Push(C, Base, SpAfter);
      Exit;
    end;
    // mã ngắn không ngắt dòng (giữ nguyên "--tham-số"); mã dài ngắt ở dấu cách
    if UTF8Length(C) <= 42 then
      Push(C, gfCode, SpAfter)
    else
    begin
      p := C.Split([' ']);
      for k2 := 0 to High(p) do
        Push(p[k2], gfCode, (k2 < High(p)) or SpAfter);
    end;
  end;

begin
  Result := nil;
  n := 0;
  w := '';
  bold := False;
  ital := False;
  i := 1;
  while i <= Length(T) do
  begin
    if T[i] = '`' then
    begin
      j := PosEx('`', T, i + 1);
      if j > 0 then
      begin
        Push(w, CurF, False);
        w := '';
        PushCode(Copy(T, i + 1, j - i - 1), (j < Length(T)) and (T[j + 1] = ' '));
        i := j + 1;
        if (i <= Length(T)) and (T[i] = ' ') then
          Inc(i);
        Continue;
      end;
    end;
    if (T[i] = '[') and (Base in [gfBody, gfTh]) then
    begin
      j := PosEx('](', T, i + 1);
      if j > 0 then
        k := PosEx(')', T, j + 2)
      else
        k := 0;
      if (k > 0) and not ((PosEx('[', T, i + 1) > 0) and (PosEx('[', T, i + 1) < j)) then
      begin
        Push(w, CurF, False);
        w := '';
        lab := StringReplace(Copy(T, i + 1, j - i - 1), '`', '', [rfReplaceAll]);
        dst := Copy(T, j + 2, k - j - 2);
        p := lab.Split([' ']);
        for j := 0 to High(p) do
          Push(p[j], gfLink, (j < High(p)) or ((k < Length(T)) and (T[k + 1] = ' ')), dst);
        i := k + 1;
        if (i <= Length(T)) and (T[i] = ' ') then
          Inc(i);
        Continue;
      end;
    end;
    if (T[i] = '*') and (i < Length(T)) and (T[i + 1] = '*') then
    begin
      Push(w, CurF, False);
      w := '';
      bold := not bold;
      Inc(i, 2);
      Continue;
    end;
    if (T[i] = '*') and (ital or ((i < Length(T)) and (T[i + 1] <> ' '))) then
    begin
      Push(w, CurF, False);
      w := '';
      ital := not ital;
      Inc(i);
      Continue;
    end;
    j := SymLen(T, i);
    if (j > 0) and (Base in [gfBody, gfTh, gfCap]) then
    begin
      Push(w, CurF, False);
      w := '';
      Push(Copy(T, i, j), gfSym, (i + j <= Length(T)) and (T[i + j] = ' '));
      Inc(i, j);
      if (i <= Length(T)) and (T[i] = ' ') then
        Inc(i);
      Continue;
    end;
    if T[i] = ' ' then
    begin
      Push(w, CurF, True);
      w := '';
    end
    else
      w := w + T[i];
    Inc(i);
  end;
  Push(w, CurF, False);
  SetLength(Result, n);
end;

{ ---------------- TGuideView ---------------- }

constructor TGuideView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := clWhite;
  FCodes := TStringList.Create;
  FImgs := TStringList.Create;
  FImgs.OwnsObjects := True;
  FMeas := TBitmap.Create;
  FMeas.SetSize(4, 4);
  FHit := -1;
  FCopied := -1;
  FHotCopy := -1;
  FHotLink := -1;
  FCurSec := -1;
  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Align := alRight;
  FBar.Parent := Self;
  FBar.TabStop := False;
  FBar.OnChange := @BarChange;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 1600;
  FTimer.OnTimer := @TimerTick;
end;

destructor TGuideView.Destroy;
begin
  FCodes.Free;
  FImgs.Free;
  FMeas.Free;
  inherited Destroy;
end;

destructor TGImg.Destroy;
begin
  Src.Free;
  Bmp.Free;
  inherited Destroy;
end;

{ ảnh PNG nhúng, thu nhỏ mịn (Mitchell) đúng W × H một lần rồi giữ lại; thiếu tài nguyên → nil }
function TGuideView.ImgFor(const ResName: string; W, H: Integer): TBitmap;
var
  k: Integer;
  it: TGImg;
  rs: TStream;
  src, dst: TLazIntfImage;
  cv: TLazCanvas;
  ip: TMitchelInterpolation;
begin
  Result := nil;
  k := FImgs.IndexOf(ResName);
  if k < 0 then
  begin
    it := TGImg.Create;
    FImgs.AddObject(ResName, it);
    rs := ResStream(ResName);
    if rs <> nil then
      try
        it.Src := TPortableNetworkGraphic.Create;
        try
          it.Src.LoadFromStream(rs);
        except
          FreeAndNil(it.Src);
        end;
      finally
        rs.Free;
      end;
  end
  else
    it := TGImg(FImgs.Objects[k]);
  if (it.Src = nil) or (W < 4) or (H < 4) then
    Exit;
  if (it.Bmp <> nil) and (it.Bmp.Width = W) and (it.Bmp.Height = H) then
    Exit(it.Bmp);
  FreeAndNil(it.Bmp);
  it.Bmp := TBitmap.Create;
  src := it.Src.CreateIntfImage;
  dst := TLazIntfImage.Create(0, 0, [riqfRGB, riqfAlpha]);
  try
    dst.DataDescription := GetDescriptionFromDevice(0, W, H);
    cv := TLazCanvas.Create(dst);
    ip := TMitchelInterpolation.Create;
    try
      cv.Interpolation := ip;
      cv.StretchDraw(0, 0, W, H, src);
    finally
      cv.Free;
      ip.Free;
    end;
    it.Bmp.LoadFromIntfImage(dst);
  finally
    src.Free;
    dst.Free;
  end;
  Result := it.Bmp;
end;

procedure TGuideView.SetF(Cv: TCanvas; F: TGFont);
begin
  Cv.Font.Style := [];
  Cv.Font.Name := UIFontBody;
  Cv.Font.Size := FS(10);
  case F of
    gfBold: Cv.Font.Style := [fsBold];
    gfItal: Cv.Font.Style := [fsItalic];
    gfCode, gfPre:
      begin
        Cv.Font.Name := MonoFont;
        Cv.Font.Size := FS(9);
      end;
    gfH1:
      begin
        Cv.Font.Name := UIFontHead;
        Cv.Font.Size := FS(19);
        Cv.Font.Style := [fsBold];
      end;
    gfH2:
      begin
        Cv.Font.Name := UIFontHead;
        Cv.Font.Size := FS(14);
        Cv.Font.Style := [fsBold];
      end;
    gfH3:
      begin
        Cv.Font.Name := UIFontHead;
        Cv.Font.Size := FS(11);
        Cv.Font.Style := [fsBold];
      end;
    gfCap: Cv.Font.Size := FS(9);
    gfTh: Cv.Font.Style := [fsBold];
    gfSym: Cv.Font.Name := SymFont;
  end;
end;

function TGuideView.TW(F: TGFont; const S: string): Integer;
begin
  SetF(FMeas.Canvas, F);
  Result := FMeas.Canvas.TextWidth(S);
end;

function TGuideView.LineH: Integer;
begin
  Result := Round(FFH[gfBody] * 1.32);
end;

procedure TGuideView.Add(K: TOpKind; const R: TRect; const S: string; F: TGFont; C: TColor; N: Integer; const L: string);
begin
  if FN >= Length(FOps) then
    SetLength(FOps, FN * 2 + 256);
  FOps[FN].K := K;
  FOps[FN].R := R;
  FOps[FN].S := S;
  FOps[FN].F := F;
  FOps[FN].C := C;
  FOps[FN].N := N;
  FOps[FN].L := L;
  Inc(FN);
end;

{ dàn chữ có kiểu (đậm, nghiêng, mã) trong khoảng X0..XR, ngắt dòng theo từ; Y = đỉnh dòng đầu → sau dòng cuối }
procedure TGuideView.Flow(const Txt: string; X0, XR: Integer; var Y: Integer; Base: TGFont; Clr: TColor);
var
  toks, wide: TToks;
  i, x, w, lh, sp, last, ty, n, k: Integer;
  lastSp: Boolean;
  rest: string;
begin
  toks := Tokenize(Txt, Base);
  // từ dài hơn cả dòng (địa chỉ web trong ô bảng hẹp): ngắt theo ký tự
  wide := nil;
  n := 0;
  for i := 0 to High(toks) do
  begin
    rest := toks[i].S;
    repeat
      k := UTF8Length(rest);
      while (k > 1) and (TW(toks[i].F, UTF8Copy(rest, 1, k)) + S(6) > XR - X0) do
        k := k * 9 div 10;
      SetLength(wide, n + 1);
      wide[n] := toks[i];
      wide[n].S := UTF8Copy(rest, 1, k);
      rest := UTF8Copy(rest, k + 1, MaxInt);
      wide[n].Sp := (rest = '') and toks[i].Sp;
      Inc(n);
    until rest = '';
  end;
  toks := wide;
  if Base in [gfH1, gfH2, gfH3] then
    lh := Round(FFH[Base] * 1.2)
  else
    lh := Round(FFH[Base] * 1.32);
  x := X0;
  last := -1;
  lastSp := False;
  for i := 0 to High(toks) do
  begin
    w := TW(toks[i].F, toks[i].S);
    if toks[i].F = gfCode then
      Inc(w, S(6));
    if (x > X0) and (x + w > XR) then
    begin
      Inc(Y, lh);
      x := X0;
      last := -1;
    end;
    ty := Y + (lh - FFH[toks[i].F]) div 2;
    if toks[i].F = gfCode then
    begin
      Add(okFill, Rect(x, ty - S(1), x + w, ty + FFH[gfCode] + S(1)), '', gfCode, ClrSoft);
      Add(okText, Rect(x + S(3), ty, x + w - S(3), ty + FFH[gfCode]), toks[i].S, gfCode, HexToColor('#0F4C81'));
      last := -1;
    end
    else if (last >= 0) and (last = FN - 1) and (FOps[last].F = toks[i].F) and (FOps[last].R.Top = ty)
      and (FOps[last].L = toks[i].L) then
    begin
      // nối vào đoạn chữ trước cùng kiểu, cùng dòng (ít lệnh vẽ, tìm được cả cụm từ)
      if lastSp then
        FOps[last].S := FOps[last].S + ' ';
      FOps[last].S := FOps[last].S + toks[i].S;
      FOps[last].R.Right := x + w;
    end
    else
    begin
      if toks[i].L <> '' then
        Add(okText, Rect(x, ty, x + w, ty + FFH[toks[i].F]), toks[i].S, toks[i].F, ClrPrimary, 0, toks[i].L)
      else
        Add(okText, Rect(x, ty, x + w, ty + FFH[toks[i].F]), toks[i].S, toks[i].F, Clr);
      last := FN - 1;
    end;
    Inc(x, w);
    lastSp := toks[i].Sp;
    if lastSp then
    begin
      sp := TW(toks[i].F, ' ');
      Inc(x, sp);
    end;
  end;
  Inc(Y, lh);
end;

procedure TGuideView.Layout;
var
  lines, f, cells: TStringArray;
  i, k, c, y, x0, xr, y0, ln, w, pad, lh, bw, cols, tot, avail, rowY, rowB, cx, yc, bg: Integer;
  prev, code: string;
  first: Boolean;
  nat, cw, mw: array of Integer;
  wd: TStringArray;
  q: Integer;
  rows: array of TStringArray;
  part: string;

  procedure Sec(const Id, Title: string; Lv, Yy: Integer);
  var
    n: Integer;
  begin
    n := Length(FSecs);
    SetLength(FSecs, n + 1);
    FSecs[n].Id := Id;
    FSecs[n].Title := Plain(Title);
    FSecs[n].Level := Lv;
    FSecs[n].Y := Yy;
  end;

  function Fld(Idx: Integer): string;
  begin
    if Idx <= High(f) then
      Result := f[Idx]
    else
      Result := '';
  end;

begin
  FN := 0;
  FSecs := nil;
  FCodes.Clear;
  for c := Ord(Low(TGFont)) to Ord(High(TGFont)) do
  begin
    SetF(FMeas.Canvas, TGFont(c));
    FFH[TGFont(c)] := FMeas.Canvas.TextHeight('ÁgỹQ|');  {noi18n}
  end;
  FLayW := ClientWidth;
  x0 := S(30);
  xr := Min(ClientWidth - FBar.Width - S(30), x0 + S(920));
  if xr < x0 + S(200) then
    xr := x0 + S(200);
  y := S(18);
  prev := '';
  lines := FDoc.Split([#10]);
  i := 0;
  while i <= High(lines) do
  begin
    f := lines[i].Split([#9]);
    if Length(f) = 0 then
    begin
      Inc(i);
      Continue;
    end;
    // khoảng cách sau một danh sách
    if ((prev = 'LI') or (prev = 'LI2') or (prev = 'OL')) and (f[0] <> 'LI') and (f[0] <> 'LI2') and (f[0] <> 'OL') then
      Inc(y, S(6));
    if f[0] = 'H1' then
    begin
      Flow(Fld(1), x0, xr, y, gfH1, ClrInk);
      Add(okFill, Rect(x0, y + S(2), x0 + S(56), y + S(6)), '', gfBody, HexToColor(HexTLight));
      Inc(y, S(20));
    end
    else if f[0] = 'H2' then
    begin
      Inc(y, S(14));
      Sec(Fld(1), Fld(2), 0, y);
      Add(okFill, Rect(x0, y, xr, y + S(2)), '', gfBody, ClrLine);
      Inc(y, S(12));
      Flow(Fld(2), x0, xr, y, gfH2, ClrInk);
      Inc(y, S(6));
    end
    else if f[0] = 'H3' then
    begin
      Inc(y, S(8));
      Sec(Fld(1), Fld(2), 1, y);
      Flow(Fld(2), x0, xr, y, gfH3, ClrNavy2);
      Inc(y, S(2));
    end
    else if f[0] = 'P' then
    begin
      Flow(Fld(1), x0, xr, y, gfBody, ClrText);
      Inc(y, S(8));
    end
    else if f[0] = 'LI' then
    begin
      Add(okFill, Rect(x0 + S(8), y + LineH div 2 - S(3), x0 + S(14), y + LineH div 2 + S(3)), '', gfBody, ClrPrimary);
      Flow(Fld(1), x0 + S(24), xr, y, gfBody, ClrText);
      Inc(y, S(3));
    end
    else if f[0] = 'OL' then
    begin
      w := TW(gfBold, Fld(1));
      Add(okText, Rect(x0 + S(20) - w, y + (LineH - FFH[gfBold]) div 2, x0 + S(20), y + (LineH + FFH[gfBold]) div 2),
        Fld(1), gfBold, ClrPrimary);
      Flow(Fld(2), x0 + S(28), xr, y, gfBody, ClrText);
      Inc(y, S(3));
    end
    else if f[0] = 'C' then
    begin
      // khối lệnh: nền tối, chữ đơn cách, dòng "rem" / "#" là chú thích; nút Sao chép góc phải
      pad := S(12);
      lh := Round(FFH[gfPre] * 1.4);
      y0 := y;
      Add(okBox, Rect(x0, y, xr, y), '', gfPre, ClrNavy);
      bg := FN - 1;
      y := y + pad;
      code := '';
      bw := Max(TW(gfCap, _('Sao chép')), TW(gfCap, _('Đã sao chép'))) + S(16);
      first := True;
      while (i <= High(lines)) and (Copy(lines[i], 1, 2) = 'C' + #9) do
      begin
        part := Copy(lines[i], 3, MaxInt);
        if code <> '' then
          code := code + LineEnding;
        code := code + part;
        c := IfThen((Copy(TrimLeft(part), 1, 4) = 'rem ') or (Copy(TrimLeft(part), 1, 1) = '#'),
          HexToColor('#94A3B8'), HexToColor('#E2E8F0'));
        repeat
          // dòng dài: ngắt theo ký tự cho vừa khung
          ln := UTF8Length(part);
          // dòng đầu chừa chỗ cho nút Sao chép ở góc phải
          while (ln > 1) and (TW(gfPre, UTF8Copy(part, 1, ln)) > xr - x0 - pad * 2 - IfThen(first, bw + S(4), 0)) do
            ln := ln * 9 div 10;
          first := False;
          Add(okText, Rect(x0 + pad, y, xr - pad, y + FFH[gfPre]), UTF8Copy(part, 1, ln), gfPre, c);
          part := UTF8Copy(part, ln + 1, MaxInt);
          if part <> '' then
            part := '  ' + part;
          Inc(y, lh);
        until part = '';
        Inc(i);
      end;
      FCodes.Add(code);
      Inc(y, pad - (lh - FFH[gfPre]));
      FOps[bg].R.Bottom := y;
      Add(okCopy, Rect(xr - S(6) - bw, y0 + S(6), xr - S(6), y0 + S(6) + FFH[gfCap] + S(6)), '', gfCap, 0,
        FCodes.Count - 1);
      Inc(y, S(10));
      prev := 'C';
      if (i <= High(lines)) and (lines[i] = '/C') then
        Inc(i);
      Continue;
    end
    else if f[0] = 'IMG' then
    begin
      // hình: rộng theo thiết kế (Fld 2 × Fld 3, px ở 100 %), không quá khung; chú thích nhỏ bên dưới
      cols := Max(1, StrToIntDef(Fld(2), 860));
      tot := Max(1, StrToIntDef(Fld(3), 400));
      bw := Min(xr - x0, S(cols));
      Inc(y, S(4));
      Add(okImg, Rect(x0, y, x0 + bw, y + Round(bw * tot / cols)), Fld(1), gfBody, ClrLine);
      Inc(y, Round(bw * tot / cols) + S(6));
      if Fld(4) <> '' then
        Flow(Fld(4), x0, x0 + bw, y, gfCap, ClrMuted);
      Inc(y, S(12));
    end
    else if f[0] = 'LI2' then
    begin
      // mục con: chấm rỗng, thụt thêm một bậc
      Add(okBox, Rect(x0 + S(30), y + LineH div 2 - S(3), x0 + S(36), y + LineH div 2 + S(3)), '', gfBody, ClrMuted);
      Flow(Fld(1), x0 + S(46), xr, y, gfBody, ClrText);
      Inc(y, S(3));
    end
    else if f[0] = 'Q' then
    begin
      // khung ghi chú (> …): vạch màu bên trái; w = cảnh báo (vàng cam), còn lại = thông tin (xanh)
      if prev = 'Q' then
        Dec(y, S(8));
      y0 := y;
      Add(okFill, Rect(x0, y, xr, y), '', gfBody, IfThen(Fld(1) = 'w', HexToColor('#FFFBEB'), HexToColor('#EFF6FF')));
      bg := FN - 1;
      Add(okFill, Rect(x0, y, x0 + S(4), y), '', gfBody, IfThen(Fld(1) = 'w', HexToColor('#D97706'), ClrPrimary));
      Inc(y, S(10));
      Flow(Fld(2), x0 + S(18), xr - S(14), y, gfBody, ClrText);
      Inc(y, S(10));
      FOps[bg].R.Bottom := y;
      FOps[bg + 1].R.Bottom := y;
      Inc(y, S(12));
    end
    else if f[0] = 'TR' then
    begin
      // bảng: các dòng TR liên tiếp tới /T, dòng đầu là tiêu đề
      rows := nil;
      while (i <= High(lines)) and (Copy(lines[i], 1, 3) = 'TR' + #9) do
      begin
        cells := Copy(lines[i], 4, MaxInt).Split([#9]);
        SetLength(rows, Length(rows) + 1);
        rows[High(rows)] := cells;
        Inc(i);
      end;
      cols := 0;
      for k := 0 to High(rows) do
        cols := Max(cols, Length(rows[k]));
      SetLength(nat, cols);
      SetLength(cw, cols);
      SetLength(mw, cols);
      for c := 0 to cols - 1 do
      begin
        nat[c] := S(40);
        mw[c] := S(40);
      end;
      for k := 0 to High(rows) do
        for c := 0 to High(rows[k]) do
        begin
          nat[c] := Max(nat[c], TW(gfBody, Plain(rows[k][c])) + S(20));
          // từ dài nhất (đo chữ đậm) – cột không được hẹp hơn, tránh ngắt giữa từ
          wd := Plain(rows[k][c]).Split([' ']);
          for q := 0 to High(wd) do
            mw[c] := Max(mw[c], TW(gfBold, wd[q]) + S(22));
        end;
      tot := 0;
      for c := 0 to cols - 1 do
        Inc(tot, nat[c]);
      avail := xr - x0;
      for c := 0 to cols - 1 do
        cw[c] := Max(S(60), avail * nat[c] div Max(tot, 1));
      // cột ngắn giữ đủ rộng, phần còn lại chia theo độ dài chữ
      if tot <= avail then
        for c := 0 to cols - 1 do
          cw[c] := nat[c] + (avail - tot) * nat[c] div Max(tot, 1);
      // mỗi cột đủ rộng cho từ dài nhất (địa chỉ web dài thì tối đa 1/3 bảng – phần còn lại ngắt theo ký tự)
      for c := 0 to cols - 1 do
        cw[c] := Max(cw[c], Min(mw[c], avail div 3));
      // cột hẹp được nâng lên → bớt phần dư ở cột rộng nhất cho bảng không tràn khung
      k := 0;
      tot := 0;
      for c := 0 to cols - 1 do
      begin
        Inc(tot, cw[c]);
        if cw[c] > cw[k] then
          k := c;
      end;
      if tot > avail then
        cw[k] := Max(S(60), cw[k] - (tot - avail));
      Inc(y, S(4));
      for k := 0 to High(rows) do
      begin
        rowY := y;
        Add(okFill, Rect(x0, rowY, xr, rowY), '', gfBody, IfThen(k = 0, ClrSoft, clWhite));
        bg := FN - 1;
        rowB := rowY;
        cx := x0;
        for c := 0 to cols - 1 do
        begin
          yc := rowY + S(6);
          if c <= High(rows[k]) then
            if k = 0 then
              Flow(rows[k][c], cx + S(10), cx + cw[c] - S(10), yc, gfTh, ClrInk)
            else
              Flow(rows[k][c], cx + S(10), cx + cw[c] - S(10), yc, gfBody, ClrText);
          rowB := Max(rowB, yc + S(6));
          Inc(cx, cw[c]);
        end;
        FOps[bg].R.Bottom := rowB;
        Add(okFill, Rect(x0, rowB - S(1), xr, rowB), '', gfBody, ClrLine);
        if k = 0 then
          Add(okFill, Rect(x0, rowY, xr, rowY + S(1)), '', gfBody, ClrLine);
        y := rowB;
      end;
      Inc(y, S(10));
      prev := 'TR';
      if (i <= High(lines)) and (lines[i] = '/T') then
        Inc(i);
      Continue;
    end;
    prev := f[0];
    Inc(i);
  end;
  FDocH := y + S(40);
  FBar.SetParams(EnsureRange(FTop, 0, Max(0, FDocH - ClientHeight)), 0, Max(0, FDocH - 1));
  FBar.PageSize := Max(1, ClientHeight);
  FBar.LargeChange := Max(1, ClientHeight - LineH);
  FBar.SmallChange := LineH;
  FBar.Visible := FDocH > ClientHeight;
end;

procedure TGuideView.SetDoc(const Doc: string);
begin
  FDoc := Doc;
  FTop := 0;
  FHit := -1;
  FCurSec := -1;
  Layout;
  ScrollTo(0);
end;

procedure TGuideView.Resize;
var
  frac: Double;
  sec, off: Integer;
begin
  inherited Resize;
  if FDoc = '' then
    Exit;
  if FLayW <> ClientWidth then
  begin
    // giữ đúng mục đang đọc (hình đổi chiều cao theo bề rộng nên tỉ lệ cuộn không còn đúng)
    sec := FCurSec;
    if (sec >= 0) and (sec <= High(FSecs)) then
      off := FTop - FSecs[sec].Y
    else
      off := 0;
    if FDocH > 0 then
      frac := FTop / FDocH
    else
      frac := 0;
    Layout;
    if (sec >= 0) and (sec <= High(FSecs)) then
    begin
      ScrollTo(FSecs[sec].Y + off);
      FCurSec := sec;
    end
    else
      ScrollTo(Round(frac * FDocH));
  end
  else
  begin
    FBar.PageSize := Max(1, ClientHeight);
    FBar.Visible := FDocH > ClientHeight;
    ScrollTo(FTop);
  end;
end;

procedure TGuideView.ScrollTo(Y: Integer);
begin
  FTop := EnsureRange(Y, 0, Max(0, FDocH - ClientHeight));
  if FBar.Position <> FTop then
    FBar.Position := FTop;
  Invalidate;
  CheckSec;
end;

procedure TGuideView.BarChange(Sender: TObject);
begin
  if FBar.Position <> FTop then
  begin
    FTop := FBar.Position;
    Invalidate;
    CheckSec;
  end;
end;

procedure TGuideView.CheckSec;
var
  i, n: Integer;
begin
  n := -1;
  for i := 0 to High(FSecs) do
    if FSecs[i].Y <= FTop + S(40) then
      n := i
    else
      Break;
  // cuộn tới cuối trang: mục cuối cùng đang thấy
  if (FTop >= FDocH - ClientHeight - 2) and (Length(FSecs) > 0) and (FDocH > ClientHeight) then
    for i := 0 to High(FSecs) do
      if FSecs[i].Y < FTop + ClientHeight div 2 then
        n := Max(n, i);
  if n <> FCurSec then
  begin
    FCurSec := n;
    if Assigned(FOnSec) then
      FOnSec(n);
  end;
end;

procedure TGuideView.GoSection(I: Integer);
begin
  if (I < 0) or (I > High(FSecs)) then
    Exit;
  ScrollTo(FSecs[I].Y - S(6));
  // mục ngắn ở cuối trang không cuộn lên đầu được – vẫn đánh dấu đúng mục được chọn
  FCurSec := I;
end;

function TGuideView.SecCount: Integer;
begin
  Result := Length(FSecs);
end;

function TGuideView.SecTitle(I: Integer): string;
begin
  Result := FSecs[I].Title;
end;

function TGuideView.SecLevel(I: Integer): Integer;
begin
  Result := FSecs[I].Level;
end;

function TGuideView.SecId(I: Integer): string;
begin
  Result := FSecs[I].Id;
end;

function TGuideView.SectionOf(const Id: string): Integer;
begin
  for Result := 0 to High(FSecs) do
    if SameText(FSecs[Result].Id, Id) then
      Exit;
  // số mục ('4' → '4-hàng-đợi' / '4-queue') – dùng được cho cả hai ngôn ngữ
  for Result := 0 to High(FSecs) do
    if (FSecs[Result].Level = 0) and StartsText(Id + '-', FSecs[Result].Id) then
      Exit;
  Result := -1;
end;

function TGuideView.FindNext(const Q: string): Boolean;
var
  i, k: Integer;
  fq: string;
begin
  Result := False;
  fq := SearchFold(Trim(Q));
  if fq = '' then
  begin
    FHit := -1;
    Invalidate;
    Exit;
  end;
  for k := 1 to FN do
  begin
    i := (FHit + k) mod FN;
    if i < 0 then
      Continue;
    if (FOps[i].K = okText) and (Pos(fq, SearchFold(FOps[i].S)) > 0) then
    begin
      FHit := i;
      if (FOps[i].R.Top < FTop + S(20)) or (FOps[i].R.Bottom > FTop + ClientHeight - S(20)) then
        ScrollTo(FOps[i].R.Top - ClientHeight div 3)
      else
        Invalidate;
      Exit(True);
    end;
  end;
  FHit := -1;
  Invalidate;
end;

procedure TGuideView.Paint;
var
  bmp: TBitmap;
  i, bt: Integer;
  r: TRect;
  t: string;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clWhite;
  Canvas.FillRect(ClientRect);
  for i := 0 to FN - 1 do
  begin
    r := FOps[i].R;
    if (r.Bottom < FTop) or (r.Top > FTop + ClientHeight) then
      Continue;
    Types.OffsetRect(r, 0, -FTop);
    case FOps[i].K of
      okFill:
        begin
          Canvas.Brush.Style := bsSolid;
          Canvas.Brush.Color := FOps[i].C;
          Canvas.FillRect(r);
        end;
      okBox:
        begin
          Canvas.Brush.Style := bsSolid;
          Canvas.Brush.Color := FOps[i].C;
          Canvas.Pen.Color := FOps[i].C;
          Canvas.RoundRect(r, S(10), S(10));
        end;
      okText:
        begin
          SetF(Canvas, FOps[i].F);
          if i = FHit then
          begin
            Canvas.Brush.Style := bsSolid;
            Canvas.Brush.Color := HexToColor(HexTDark);
            Canvas.FillRect(Rect(r.Left - S(2), r.Top - S(1), r.Left + Canvas.TextWidth(FOps[i].S) + S(2), r.Bottom + S(1)));
            Canvas.Font.Color := ClrInk;
          end
          else
            Canvas.Font.Color := FOps[i].C;
          if (FHotLink >= 0) and (FOps[i].L <> '') and (FOps[i].L = FOps[FHotLink].L)
            and (Abs(FOps[i].R.Top - FOps[FHotLink].R.Top) < S(60)) then
            Canvas.Font.Style := Canvas.Font.Style + [fsUnderline];
          Canvas.Brush.Style := bsClear;
          Canvas.TextOut(r.Left, r.Top, FOps[i].S);
        end;
      okImg:
        begin
          bmp := ImgFor(FOps[i].S, r.Right - r.Left, r.Bottom - r.Top);
          if bmp <> nil then
            Canvas.Draw(r.Left, r.Top, bmp)
          else
          begin
            Canvas.Brush.Style := bsSolid;
            Canvas.Brush.Color := HexToColor('#F1F5F9');
            Canvas.FillRect(r);
          end;
          Canvas.Brush.Style := bsClear;
          Canvas.Pen.Color := FOps[i].C;
          Canvas.RoundRect(r, S(10), S(10));
        end;
      okCopy:
        begin
          Canvas.Brush.Style := bsSolid;
          Canvas.Brush.Color := IfThen(FOps[i].N = FCopied, ClrOk, IfThen(i = FHotCopy, ClrPrimary, HexToColor('#334155')));
          Canvas.Pen.Color := Canvas.Brush.Color;
          Canvas.RoundRect(r, S(6), S(6));
          SetF(Canvas, gfCap);
          Canvas.Font.Color := clWhite;
          Canvas.Brush.Style := bsClear;
          if FOps[i].N = FCopied then
            t := _('Đã sao chép')
          else
            t := _('Sao chép');
          bt := Canvas.TextWidth(t);
          Canvas.TextOut((r.Left + r.Right - bt) div 2, r.Top + (r.Bottom - r.Top - Canvas.TextHeight(t)) div 2, t);
        end;
    end;
  end;
  Canvas.Brush.Style := bsSolid;
end;

function TGuideView.OpAt(X, Y: Integer; K: TOpKind; Link: Boolean): Integer;
var
  i: Integer;
begin
  for i := 0 to FN - 1 do
    if (FOps[i].K = K) and (not Link or (FOps[i].L <> '')) and PtInRect(FOps[i].R, Point(X, Y + FTop)) then
      Exit(i);
  Result := -1;
end;

function TGuideView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  ScrollTo(FTop - WheelDelta * LineH * 3 div 120);
  Result := True;
end;

procedure TGuideView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP: ScrollTo(FTop - LineH);
    VK_DOWN: ScrollTo(FTop + LineH);
    VK_PRIOR: ScrollTo(FTop - ClientHeight + LineH);
    VK_NEXT, VK_SPACE: ScrollTo(FTop + ClientHeight - LineH);
    VK_HOME: ScrollTo(0);
    VK_END: ScrollTo(FDocH);
  else
    inherited KeyDown(Key, Shift);
    Exit;
  end;
  Key := 0;
end;

procedure TGuideView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then
    SetFocus;
end;

procedure TGuideView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  h, k: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  h := OpAt(X, Y, okCopy);
  k := OpAt(X, Y, okText, True);
  if (h <> FHotCopy) or (k <> FHotLink) then
  begin
    FHotCopy := h;
    FHotLink := k;
    if (h >= 0) or (k >= 0) then
      Cursor := crHandPoint
    else
      Cursor := crDefault;
    Invalidate;
  end;
end;

procedure TGuideView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  h: Integer;
  t: string;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then
    Exit;
  h := OpAt(X, Y, okText, True);
  if h >= 0 then
  begin
    t := FOps[h].L;
    if (t <> '') and (t[1] = '#') then
    begin
      // link trong trang: nhảy tới mục
      h := SectionOf(Copy(t, 2, MaxInt));
      if h >= 0 then
      begin
        GoSection(h);
        if Assigned(FOnSec) then
          FOnSec(h);
      end;
    end
    else if Assigned(FOnLink) then
      FOnLink(t);
    Exit;
  end;
  h := OpAt(X, Y, okCopy);
  if h < 0 then
    Exit;
  Clipboard.AsText := FCodes[FOps[h].N];
  FCopied := FOps[h].N;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
  Invalidate;
end;

procedure TGuideView.TimerTick(Sender: TObject);
begin
  FTimer.Enabled := False;
  FCopied := -1;
  Invalidate;
end;

{ ---------------- TGuideForm ---------------- }

constructor TGuideForm.CreateGuide(AOwner: TComponent);
var
  y: Integer;
  lb: TLabel;
  pn: TPanel;

  function Btn(const Cap, AIcon: string; ATag: Integer): TTnkButton;
  begin
    Result := TTnkButton.Create(Self);
    Result.Parent := pn;
    Result.Caption := Cap;
    Result.Icon := AIcon;
    Result.Tag := ATag;
    Result.OnClick := @KindClick;
  end;

begin
  inherited CreateNew(AOwner, 1);
  FVi := IsVi;
  Font.Name := UIFontBody;
  Font.Size := FS(9);
  Color := clWhite;
  KeyPreview := True;
  OnKeyDown := @FormKey;
  Position := poScreenCenter;
  Width := Min(S(1180), Screen.WorkAreaWidth - S(40));
  Height := Min(S(800), Screen.WorkAreaHeight - S(40));
  Constraints.MinWidth := S(640);
  Constraints.MinHeight := S(420);

  FHd := TTnkHeader.Create(Self);
  FHd.Parent := Self;
  FHd.Align := alTop;
  FHd.Height := S(60);

  FLeft := TPanel.Create(Self);
  FLeft.Parent := Self;
  FLeft.Align := alLeft;
  FLeft.Width := S(290);
  FLeft.BevelOuter := bvNone;
  FLeft.Color := ClrSoft;
  FLeft.ParentColor := False;

  // hai hướng dẫn: giao diện / dòng lệnh
  pn := TPanel.Create(Self);
  pn.Parent := FLeft;
  pn.Align := alTop;
  pn.BevelOuter := bvNone;
  pn.ParentColor := True;
  y := S(12);
  FBtnUser := Btn(_('Sử dụng'), 'book-open', 0);
  FBtnYt := Btn(_('Dòng lệnh'), 'terminal', 1);
  FBtnYt.Hint := _('Chạy quét mạng bằng dòng lệnh, Task Scheduler, cron');
  FBtnYt.ShowHint := True;
  FBtnUser.SetBounds(S(12), y, (FLeft.Width - S(30)) div 2, S(34));
  FBtnYt.SetBounds(FBtnUser.Left + FBtnUser.Width + S(6), y, FBtnUser.Width, S(34));
  Inc(y, S(34) + S(10));
  FFind := TEdit.Create(Self);
  FFind.Parent := pn;
  FFind.SetBounds(S(12), y, FLeft.Width - S(24), S(30));   // tnk_field: khung ngoài bo tròn
  FFind.TextHint := _('Tìm trong hướng dẫn… (Enter: kết quả kế)');
  FFind.OnKeyDown := @FindKeyDown;
  Inc(y, S(32));
  FFindMsg := TLabel.Create(Self);
  FFindMsg.Parent := pn;
  FFindMsg.AutoSize := False;
  FFindMsg.SetBounds(S(14), y, FLeft.Width - S(28), S(18));
  FFindMsg.Font.Color := ClrMuted;
  FFindMsg.Font.Size := FS(8);
  Inc(y, S(20));
  lb := TLabel.Create(Self);
  lb.Parent := pn;
  lb.Caption := _('Mục lục');
  lb.Font.Name := UIFontHead;
  lb.Font.Style := [fsBold];
  lb.Font.Color := ClrMuted;
  lb.Font.Size := FS(8);
  lb.SetBounds(S(14), y, S(200), S(18));
  Inc(y, S(22));
  pn.Height := y;

  // chân: ngôn ngữ hướng dẫn + mở trong trình duyệt (để in)
  pn := TPanel.Create(Self);
  pn.Parent := FLeft;
  pn.Align := alBottom;
  pn.BevelOuter := bvNone;
  pn.ParentColor := True;
  lb := TLabel.Create(Self);
  lb.Parent := pn;
  lb.Caption := _('Ngôn ngữ hướng dẫn');
  lb.Font.Color := ClrMuted;
  lb.SetBounds(S(14), S(10), S(200), S(18));
  FLang := TTnkCombo.Create(Self);
  FLang.Parent := pn;
  FLang.Items.Add('Tiếng Việt');  {noi18n}
  FLang.Items.Add('English');
  FLang.SetBounds(S(12), S(30), FLeft.Width - S(24), S(28));
  FLang.OnChange := @LangChange;
  FBtnWeb := TTnkButton.Create(Self);
  FBtnWeb.Parent := pn;
  FBtnWeb.Kind := bkLight;
  FBtnWeb.Icon := 'external-link';
  FBtnWeb.Caption := _('Mở trong trình duyệt (in)');
  FBtnWeb.SetBounds(S(12), S(66), FLeft.Width - S(24), S(32));
  FBtnWeb.OnClick := @WebClick;
  pn.Height := S(108);

  FToc := TTreeView.Create(Self);
  FToc.Parent := FLeft;
  FToc.Align := alClient;
  FToc.BorderStyle := bsNone;
  FToc.BorderSpacing.Left := S(4);
  FToc.Color := ClrSoft;
  FToc.Font.Name := UIFontBody;
  FToc.Font.Size := FS(9);
  FToc.Font.Color := ClrText;
  FToc.ReadOnly := True;
  FToc.ShowButtons := False;
  FToc.ShowRoot := False;
  FToc.ShowLines := False;
  FToc.HideSelection := False;
  FToc.RowSelect := True;
  FToc.Indent := S(14);
  FToc.DefaultItemHeight := S(26);
  FToc.Options := FToc.Options - [tvoThemedDraw, tvoShowButtons, tvoShowRoot, tvoShowLines] + [tvoRowSelect, tvoHotTrack];
  FToc.SelectionColor := ClrPrimary;
  FToc.SelectionFontColor := clWhite;
  FToc.SelectionFontColorUsed := True;
  FToc.TabStop := True;
  FToc.ScrollBars := ssAutoVertical;
  FToc.ToolTips := True;   // mục dài bị cắt: rê chuột xem đủ tên
  FToc.OnSelectionChanged := @TocSel;
  FToc.OnCustomDrawItem := @TocDraw;

  FView := TGuideView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.OnSection := @ViewSec;
  FView.OnLink := @ViewLink;
end;

procedure TGuideForm.Load;
var
  i: Integer;
  par, nd: TTreeNode;
begin
  if FKind = gkUser then
  begin
    Caption := IfThen(FVi, 'Hướng dẫn sử dụng – ', 'User guide – ') + AppName;  {noi18n} // theo ngôn ngữ hướng dẫn
    FView.SetDoc(GuideDoc(UserPage(FVi)));
  end
  else
  begin
    // hướng dẫn dòng lệnh chỉ có bản tiếng Việt (tóm tắt tiếng Anh ở cuối trang)
    Caption := IfThen(FVi, 'Dòng lệnh – ', 'Command line – ') + AppName;  {noi18n}
    FView.SetDoc(GuideDoc(gpCli));
  end;
  FHd.SubTitle := Copy(Caption, 1, Pos(' – ', Caption) - 1);
  FHd.Invalidate;
  if FKind = gkUser then
  begin
    FBtnUser.Kind := bkPrimary;
    FBtnYt.Kind := bkLight;
  end
  else
  begin
    FBtnUser.Kind := bkLight;
    FBtnYt.Kind := bkPrimary;
  end;
  FBtnWeb.Visible := True;
  FLang.ItemIndex := IfThen(FVi, 0, 1);
  FView.ScrollTo(0);
  FSync := True;
  FToc.Items.BeginUpdate;
  try
    FToc.Items.Clear;
    par := nil;
    for i := 0 to High(FView.FSecs) do
    begin
      if (FView.FSecs[i].Level = 0) or (par = nil) then
      begin
        nd := FToc.Items.Add(nil, FView.FSecs[i].Title);
        par := nd;
      end
      else
        nd := FToc.Items.AddChild(par, FView.FSecs[i].Title);
      nd.Data := Pointer(PtrInt(i));
    end;
    FToc.FullExpand;
  finally
    FToc.Items.EndUpdate;
    FSync := False;
  end;
  FFindMsg.Caption := '';
  // giao diện tiếng Anh: trang Dòng lệnh mở ngay phần English summary
  if (FKind = gkCli) and not FVi and (FView.SectionOf('english-summary') >= 0) then
  begin
    FView.GoSection(FView.SectionOf('english-summary'));
    ViewSec(FView.SectionOf('english-summary'));
  end;
end;

procedure TGuideForm.Open(Kind: TGuideKind; const Anchor: string);
var
  i: Integer;
begin
  if (Kind <> FKind) or (FToc.Items.Count = 0) then
  begin
    FKind := Kind;
    Load;
  end;
  if Anchor <> '' then
  begin
    i := FView.SectionOf(Anchor);
    if i >= 0 then
    begin
      FView.GoSection(i);
      ViewSec(i);
    end;
  end;
end;

procedure TGuideForm.TocSel(Sender: TObject);
begin
  if FSync or (FToc.Selected = nil) then
    Exit;
  FSync := True;
  try
    FView.GoSection(PtrInt(FToc.Selected.Data));
  finally
    FSync := False;
  end;
end;

procedure TGuideForm.TocDraw(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  if Node.Level = 0 then
    Sender.Canvas.Font.Style := [fsBold]
  else
    Sender.Canvas.Font.Style := [];
  DefaultDraw := True;
end;

procedure TGuideForm.ViewSec(Index: Integer);
var
  nd: TTreeNode;
begin
  if FSync then
    Exit;
  FSync := True;
  try
    nd := FToc.Items.GetFirstNode;
    while nd <> nil do
    begin
      if PtrUInt(nd.Data) = PtrUInt(Index) then
      begin
        nd.Selected := True;
        nd.MakeVisible;
        Exit;
      end;
      nd := nd.GetNext;
    end;
    FToc.Selected := nil;
  finally
    FSync := False;
  end;
end;

procedure TGuideForm.DoFind;
begin
  if FView.FindNext(FFind.Text) then
  begin
    FFindMsg.Font.Color := ClrMuted;
    FFindMsg.Caption := _('Enter / F3: kết quả kế');
  end
  else if Trim(FFind.Text) <> '' then
  begin
    FFindMsg.Font.Color := ClrDanger;
    FFindMsg.Caption := _('Không tìm thấy.');
  end
  else
    FFindMsg.Caption := '';
end;

procedure TGuideForm.FindKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    DoFind;
  end;
end;

procedure TGuideForm.KindClick(Sender: TObject);
begin
  if TGuideKind(TComponent(Sender).Tag) <> FKind then
    Open(TGuideKind(TComponent(Sender).Tag), '');
end;

procedure TGuideForm.LangChange(Sender: TObject);
begin
  if (FLang.ItemIndex = 0) <> FVi then
  begin
    FVi := FLang.ItemIndex = 0;
    Load;
  end;
end;

procedure TGuideForm.WebClick(Sender: TObject);
var
  f: string;
begin
  if FKind = gkCli then
    f := GuideFile(gpCli)
  else
    f := GuideFile(UserPage(FVi));
  if f <> '' then
    OpenDocument(f);
end;

{ link sang trang hướng dẫn khác (huong-dan-dong-lenh.md, user-guide.md#…) hoặc trang web }
procedure TGuideForm.ViewLink(const Target: string);
var
  fn, anc: string;
  k: Integer;
begin
  if StartsText('http://', Target) or StartsText('https://', Target) or StartsText('mailto:', Target) then
  begin
    OpenURL(Target);
    Exit;
  end;
  k := Pos('#', Target);
  if k > 0 then
  begin
    fn := Copy(Target, 1, k - 1);
    anc := Copy(Target, k + 1, MaxInt);
  end
  else
  begin
    fn := Target;
    anc := '';
  end;
  fn := LowerCase(ExtractFileName(fn));
  if fn = 'huong-dan-dong-lenh.md' then
    Open(gkCli, anc)
  else if (fn = 'huong-dan-su-dung.md') or (fn = 'user-guide.md') then
  begin
    if (fn = 'huong-dan-su-dung.md') <> FVi then
    begin
      FVi := fn = 'huong-dan-su-dung.md';
      FToc.Items.Clear;   // Open nạp lại theo ngôn ngữ mới
    end;
    Open(gkUser, anc);
  end;
end;

procedure TGuideForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    Close;
  end
  else if (Key = VK_F) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    FFind.SetFocus;
    FFind.SelectAll;
  end
  else if (Key = VK_F3) and (Shift = []) then
  begin
    Key := 0;
    DoFind;
  end
  else if (Key = VK_F1) and (Shift = []) then
    Key := 0;
end;

procedure ShowGuide(Kind: TGuideKind; const Anchor: string);
var
  f: TGuideForm;
begin
  if GuideDoc(gpVi) = '' then
  begin
    // exe thiếu tài nguyên hướng dẫn (bản dựng thử) → bản trực tuyến
    OpenURL(IfThen(IsVi, GuideUrlVi, GuideUrlEn));
    Exit;
  end;
  if Application.ModalLevel > 0 then
  begin
    // đang mở hộp thoại (VD Giới thiệu, Hướng dẫn dòng lệnh): mở dạng hộp thoại để không bị che / khóa
    f := TGuideForm.CreateGuide(Application);
    try
      f.Open(Kind, Anchor);
      f.ShowModal;
    finally
      f.Free;
    end;
    Exit;
  end;
  if GuideWin = nil then
    GuideWin := TGuideForm.CreateGuide(Application);
  GuideWin.Show;
  GuideWin.Open(Kind, Anchor);
  GuideWin.BringToFront;
  // kiểm thử / ảnh chụp: TNK_GUIDE_FIND=<chữ> tìm sẵn
  if GetEnvironmentVariable('TNK_GUIDE_FIND') <> '' then
  begin
    GuideWin.FFind.Text := GetEnvironmentVariable('TNK_GUIDE_FIND');
    GuideWin.DoFind;
  end;
end;

end.
