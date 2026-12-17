{ tNetKit – thẻ con bên trong một thẻ chính (chép từ tFolderAudit tfa_subnav – tGKIT; VD Cài đặt › Chung · Tải xuống…).
  Ngang: thanh trên, gạch chân thẻ đang chọn. Dọc (thẻ Cài đặt): cột trái, viền nhấn bên trái.
  Mỗi thẻ con là một TPanel (alClient) trong vùng nội dung; chỉ thẻ đang chọn hiện. Có nhãn phụ (số đếm, PRO). }
unit tnk_subnav;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, Types;

type
  TSubItem = record
    Caption: string;
    Icon: string;
    Badge: string;      // VD "3", "PRO"
    BadgeWarn: Boolean; // nhãn màu cảnh báo (số lỗi > 0) / PRO
    Hint: string;
    Page: TPanel;
    R: TRect;
    Group: string;   // tiêu đề nhóm vẽ phía trên mục (chỉ thanh dọc) – SetGroup
    GR: TRect;
  end;

  TTnkSubNav = class;

  TSubBar = class(TCustomControl)
  private
    FNav: TTnkSubNav;
    FHot: Integer;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { TTnkSubNav }

  TTnkSubNav = class(TPanel)
  private
    FVertical: Boolean;
    FItems: array of TSubItem;
    FOrd: array of Integer;   // thứ tự hiển thị (chỉ số FItems) – SetOrder; PageAt vẫn theo thứ tự tạo
    FActive: Integer;
    FBar: TSubBar;
    FHost: TPanel;
    FOnChange: TNotifyEvent;
    procedure Measure;
    function IndexOfPage(P: TPanel): Integer;
    function GetActivePage: TPanel;
    procedure SetActivePage(P: TPanel);
  protected
    procedure Resize; override;
  public
    constructor CreateNav(AOwner: TComponent; AParent: TWinControl; AVertical: Boolean);
    function AddPage(const ACaption, AIcon: string): TPanel;
    procedure SetCaption(P: TPanel; const ACaption: string);
    function GetCaption(P: TPanel): string;
    procedure SetBadge(P: TPanel; const ABadge: string; AWarn: Boolean);
    procedure SetHint(P: TPanel; const AHint: string);
    procedure SetGroup(P: TPanel; const AGroup: string);
    procedure SetOrder(const APages: array of TPanel);
    function HasPage(P: TWinControl): Boolean;
    function Count: Integer;
    function PageAt(I: Integer): TPanel;
    property ActivePage: TPanel read GetActivePage write SetActivePage;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

uses
  Math, tnk_ui;

{ TSubBar }

constructor TSubBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHot := -1;
  DoubleBuffered := True;
  ShowHint := True;
end;

procedure TSubBar.Paint;
var
  i, ip, x, y, tw, bw: Integer;
  r, br: TRect;
  act, hot: Boolean;
  it: TSubItem;
begin
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  // đường kẻ ngăn với vùng nội dung
  Canvas.Pen.Color := ClrLine;
  if FNav.FVertical then
    Canvas.Line(Width - 1, 0, Width - 1, Height)
  else
    Canvas.Line(0, Height - 1, Width, Height - 1);
  FNav.Measure;
  ip := S(16);
  for i := 0 to High(FNav.FItems) do
  begin
    it := FNav.FItems[i];
    r := it.R;
    act := i = FNav.FActive;
    hot := (i = FHot) and not act;
    if FNav.FVertical then
    begin
      if act then
      begin
        Canvas.Brush.Color := HexToColor('#EFF6FF');
        Canvas.FillRect(Rect(r.Left, r.Top, r.Right - 1, r.Bottom));
        Canvas.Brush.Color := ClrPrimary;
        Canvas.FillRect(Rect(r.Left, r.Top + S(4), r.Left + S(3), r.Bottom - S(4)));
      end
      else if hot then
      begin
        Canvas.Brush.Color := ClrSoft;
        Canvas.FillRect(Rect(r.Left, r.Top, r.Right - 1, r.Bottom));
      end;
    end
    else
    begin
      if hot then
      begin
        Canvas.Brush.Color := ClrSoft;
        Canvas.FillRect(Rect(r.Left, r.Top + S(3), r.Right, r.Bottom - S(3)));
      end;
      if act then
      begin
        Canvas.Brush.Color := ClrPrimary;
        Canvas.FillRect(Rect(r.Left + S(4), r.Bottom - S(3), r.Right - S(4), r.Bottom));
      end;
    end;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Name := UIFontBody;
    Canvas.Font.Size := FS(9);
    if act then
    begin
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := ClrPrimary;
    end
    else
    begin
      Canvas.Font.Style := [];
      Canvas.Font.Color := ClrText;
    end;
    x := r.Left + S(12);
    if it.Icon <> '' then
    begin
      if act then
        DrawIcon(Canvas, it.Icon, 'B', x, r.Top + (r.Bottom - r.Top - ip) div 2, ip)
      else
        DrawIcon(Canvas, it.Icon, 'D', x, r.Top + (r.Bottom - r.Top - ip) div 2, ip);
      Inc(x, ip + S(8));
    end;
    y := r.Top + (r.Bottom - r.Top - Canvas.TextHeight('Ag')) div 2;
    Canvas.TextOut(x, y, it.Caption);
    tw := Canvas.TextWidth(it.Caption);
    if it.Badge <> '' then
    begin
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Size := FS(7);
      bw := Canvas.TextWidth(it.Badge) + S(10);
      if FNav.FVertical then
        br := Rect(r.Right - S(10) - bw, r.Top + (r.Bottom - r.Top - S(16)) div 2, r.Right - S(10), 0)
      else
        br := Rect(x + tw + S(6), r.Top + (r.Bottom - r.Top - S(16)) div 2, x + tw + S(6) + bw, 0);
      br.Bottom := br.Top + S(16);
      Canvas.Brush.Style := bsSolid;
      if it.BadgeWarn then
      begin
        Canvas.Brush.Color := HexToColor('#FEF3C7');
        Canvas.Pen.Color := HexToColor('#F59E0B');
        Canvas.Font.Color := HexToColor('#92400E');
      end
      else
      begin
        Canvas.Brush.Color := HexToColor('#E2E8F0');
        Canvas.Pen.Color := HexToColor('#E2E8F0');
        Canvas.Font.Color := ClrText;
      end;
      Canvas.RoundRect(br.Left, br.Top, br.Right, br.Bottom, S(8), S(8));
      Canvas.Brush.Style := bsClear;
      Canvas.TextOut(br.Left + S(5), br.Top + (S(16) - Canvas.TextHeight('A')) div 2, it.Badge);
    end;
    Canvas.Brush.Style := bsSolid;
    if (it.Group <> '') and FNav.FVertical then
    begin
      Canvas.Brush.Style := bsClear;
      Canvas.Font.Name := UIFontBody;
      Canvas.Font.Size := FS(7);
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := ClrMuted;
      Canvas.TextOut(it.GR.Left + S(12), it.GR.Bottom - Canvas.TextHeight('Ag') - S(2), it.Group);
      Canvas.Brush.Style := bsSolid;
    end;
  end;
end;

procedure TSubBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  i, h: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  h := -1;
  for i := 0 to High(FNav.FItems) do
    if PtInRect(FNav.FItems[i].R, Point(X, Y)) then
      h := i;
  if h <> FHot then
  begin
    FHot := h;
    if h >= 0 then
    begin
      Hint := FNav.FItems[h].Hint;
      Cursor := crHandPoint;
    end
    else
    begin
      Hint := '';
      Cursor := crDefault;
    end;
    Invalidate;
  end;
end;

procedure TSubBar.MouseLeave;
begin
  inherited MouseLeave;
  FHot := -1;
  Invalidate;
end;

procedure TSubBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then
    Exit;
  for i := 0 to High(FNav.FItems) do
    if PtInRect(FNav.FItems[i].R, Point(X, Y)) then
    begin
      FNav.ActivePage := FNav.FItems[i].Page;
      Exit;
    end;
end;

{ TTnkSubNav }

constructor TTnkSubNav.CreateNav(AOwner: TComponent; AParent: TWinControl; AVertical: Boolean);
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Caption := '';
  Color := clWhite;
  FVertical := AVertical;
  FActive := -1;
  FBar := TSubBar.Create(Self);
  FBar.FNav := Self;
  FBar.Parent := Self;
  FBar.Color := clWhite;
  if AVertical then
  begin
    FBar.Align := alLeft;
    FBar.Width := S(210);
  end
  else
  begin
    FBar.Align := alTop;
    FBar.Height := S(36);
  end;
  FHost := TPanel.Create(Self);
  FHost.Parent := Self;
  FHost.Align := alClient;
  FHost.BevelOuter := bvNone;
  FHost.Caption := '';
  FHost.Color := clWhite;
end;

procedure TTnkSubNav.Measure;
var
  i, k, ng, x, y, w, ip, rh: Integer;
  cv: TCanvas;
begin
  cv := FBar.Canvas;
  cv.Font.Name := UIFontBody;
  ip := S(16);
  x := S(4);
  y := S(6);
  ng := 0;
  for k := 0 to High(FItems) do
    if FItems[k].Group <> '' then
      Inc(ng);
  for k := 0 to High(FItems) do
  begin
    i := k;
    if Length(FOrd) = Length(FItems) then
      i := FOrd[k];
    if FVertical then
    begin
      // cửa sổ thấp: co bớt chiều cao mỗi mục để vẫn thấy đủ các nhóm (khác bản tfa_subnav – đã báo để chép ngược)
      rh := Max(S(28), Min(S(40), (FBar.Height - S(8) - ng * S(24)) div Max(1, Length(FItems))));
      if FItems[i].Group <> '' then
      begin
        if k > 0 then
          Inc(y, S(6));
        FItems[i].GR := Rect(0, y, FBar.Width, y + S(18));
        Inc(y, S(18));
      end;
      FItems[i].R := Rect(0, y, FBar.Width, y + rh - S(2));
      Inc(y, rh);
    end
    else
    begin
      cv.Font.Size := FS(9);
      cv.Font.Style := [fsBold];   // đo theo chữ đậm để thẻ không nhảy khi chọn
      w := S(24) + cv.TextWidth(FItems[i].Caption);
      if FItems[i].Icon <> '' then
        Inc(w, ip + S(8));
      if FItems[i].Badge <> '' then
      begin
        cv.Font.Size := FS(7);
        Inc(w, cv.TextWidth(FItems[i].Badge) + S(18));
      end;
      FItems[i].R := Rect(x, 0, x + w, FBar.Height);
      Inc(x, w + S(4));
    end;
  end;
end;

procedure TTnkSubNav.Resize;
begin
  inherited Resize;
  if FBar <> nil then
    FBar.Invalidate;
end;

function TTnkSubNav.AddPage(const ACaption, AIcon: string): TPanel;
var
  n: Integer;
begin
  Result := TPanel.Create(Self);
  Result.Parent := FHost;
  Result.Align := alClient;
  Result.BevelOuter := bvNone;
  Result.Caption := '';
  Result.Color := clWhite;
  Result.Visible := False;
  n := Length(FItems);
  SetLength(FItems, n + 1);
  FItems[n] := Default(TSubItem);
  FItems[n].Caption := ACaption;
  FItems[n].Icon := AIcon;
  FItems[n].Page := Result;
  if FActive < 0 then
  begin
    FActive := 0;
    Result.Visible := True;
  end;
  FBar.Invalidate;
end;

function TTnkSubNav.IndexOfPage(P: TPanel): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FItems) do
    if FItems[i].Page = P then
      Exit(i);
  Result := -1;
end;

procedure TTnkSubNav.SetCaption(P: TPanel; const ACaption: string);
var
  i: Integer;
begin
  i := IndexOfPage(P);
  if (i >= 0) and (FItems[i].Caption <> ACaption) then
  begin
    FItems[i].Caption := ACaption;
    FBar.Invalidate;
  end;
end;

function TTnkSubNav.GetCaption(P: TPanel): string;
var
  i: Integer;
begin
  i := IndexOfPage(P);
  if i >= 0 then
    Result := FItems[i].Caption
  else
    Result := '';
end;

procedure TTnkSubNav.SetBadge(P: TPanel; const ABadge: string; AWarn: Boolean);
var
  i: Integer;
begin
  i := IndexOfPage(P);
  if i >= 0 then
  begin
    FItems[i].Badge := ABadge;
    FItems[i].BadgeWarn := AWarn;
    FBar.Invalidate;
  end;
end;

procedure TTnkSubNav.SetGroup(P: TPanel; const AGroup: string);
var
  i: Integer;
begin
  i := IndexOfPage(P);
  if i >= 0 then
    FItems[i].Group := AGroup;
  FBar.Invalidate;
end;

procedure TTnkSubNav.SetOrder(const APages: array of TPanel);
var
  i, j, n: Integer;
  used: array of Boolean;
begin
  SetLength(used, Length(FItems));
  SetLength(FOrd, Length(FItems));
  n := 0;
  for i := 0 to High(APages) do
  begin
    j := IndexOfPage(APages[i]);
    if (j >= 0) and not used[j] then
    begin
      FOrd[n] := j;
      used[j] := True;
      Inc(n);
    end;
  end;
  for j := 0 to High(FItems) do
    if not used[j] then
    begin
      FOrd[n] := j;
      Inc(n);
    end;
  FBar.Invalidate;
end;

procedure TTnkSubNav.SetHint(P: TPanel; const AHint: string);
var
  i: Integer;
begin
  i := IndexOfPage(P);
  if i >= 0 then
    FItems[i].Hint := AHint;
end;

function TTnkSubNav.HasPage(P: TWinControl): Boolean;
begin
  Result := (P is TPanel) and (IndexOfPage(TPanel(P)) >= 0);
end;

function TTnkSubNav.Count: Integer;
begin
  Result := Length(FItems);
end;

function TTnkSubNav.PageAt(I: Integer): TPanel;
begin
  Result := FItems[I].Page;
end;

function TTnkSubNav.GetActivePage: TPanel;
begin
  if (FActive >= 0) and (FActive <= High(FItems)) then
    Result := FItems[FActive].Page
  else
    Result := nil;
end;

procedure TTnkSubNav.SetActivePage(P: TPanel);
var
  i, k: Integer;
begin
  k := IndexOfPage(P);
  if (k < 0) or (k = FActive) then
    Exit;
  FActive := k;
  for i := 0 to High(FItems) do
    FItems[i].Page.Visible := i = k;
  FBar.Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

end.
