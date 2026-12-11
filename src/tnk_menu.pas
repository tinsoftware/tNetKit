{ tNetKit – menu bật lên tự vẽ (TTnkPopup) thay menu của hệ điều hành: nền trắng, viền mảnh, chữ cỡ như giao diện,
  biểu tượng Lucide bên trái, rê chuột tô nền xanh nhạt, mục đang bật có dấu ✓. Giống nhau trên Windows / macOS / Linux.
  Vẫn là TPopupMenu (gán vào PopupMenu của control, Items / OnClick / Checked / Enabled / Visible như cũ) – chỉ thay PopUp.
  Không hỗ trợ menu con. Menu khay hệ thống giữ menu gốc (cửa sổ app có thể đang ẩn). }
unit tnk_menu;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, Forms, Menus, LCLType, LCLIntf, Types;

type
  TTnkPopup = class;

  TMenuDrop = class(TCustomControl)
  private
    FMenu: TTnkPopup;
    FHover: Integer;
    FDown: Boolean;
    FRows: array of Integer;   // chỉ số mục trong Items (đã bỏ mục ẩn)
    function RowH(I: Integer): Integer;
    function RowAt(Y: Integer): Integer;
    function Selectable(R: Integer): Boolean;
    procedure MoveHover(D: Integer);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  end;

  TTnkPopup = class(TPopupMenu)
  private
    FForm: TForm;
    FDrop: TMenuDrop;
    FIcons: TStringList;
    procedure FormDeactivate(Sender: TObject);
    procedure Fire(Data: PtrInt);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure PopUp(X, Y: Integer); override;
    procedure CloseMenu;
    { biểu tượng Lucide theo vị trí mục ('' = không có) }
    procedure SetIcons(const Names: array of string);
    function IconOf(I: Integer): string;
  end;

implementation

uses
  tnk_ui;

{ TMenuDrop }

function TMenuDrop.RowH(I: Integer): Integer;
begin
  if FMenu.Items[FRows[I]].IsLine then
    Result := S(9)
  else
    Result := S(32);
end;

function TMenuDrop.RowAt(Y: Integer): Integer;
var
  i, t: Integer;
begin
  Result := -1;
  t := S(5);
  for i := 0 to High(FRows) do
  begin
    if (Y >= t) and (Y < t + RowH(i)) then
      Exit(i);
    Inc(t, RowH(i));
  end;
end;

function TMenuDrop.Selectable(R: Integer): Boolean;
begin
  Result := (R >= 0) and (R <= High(FRows)) and not FMenu.Items[FRows[R]].IsLine and FMenu.Items[FRows[R]].Enabled;
end;

procedure TMenuDrop.MoveHover(D: Integer);
var
  i, n: Integer;
begin
  n := Length(FRows);
  if n = 0 then
    Exit;
  i := FHover;
  repeat
    if i < 0 then
      i := IfThen(D > 0, 0, n - 1)
    else
      i := (i + D + n) mod n;
  until Selectable(i) or (i = FHover);
  FHover := i;
  Invalidate;
end;

procedure TMenuDrop.Paint;
var
  cv: TCanvas;
  i, y, h: Integer;
  mi: TMenuItem;
  r: TRect;
  ic: string;
  ts: TTextStyle;
begin
  cv := Canvas;
  cv.Font := Font;
  cv.Brush.Color := clWhite;
  cv.Pen.Color := ClrLine;
  cv.Rectangle(0, 0, ClientWidth, ClientHeight);
  ts := cv.TextStyle;
  ts.Layout := tlCenter;
  ts.SingleLine := True;
  ts.EndEllipsis := True;
  ts.Clipping := True;
  y := S(5);
  for i := 0 to High(FRows) do
  begin
    mi := FMenu.Items[FRows[i]];
    h := RowH(i);
    if mi.IsLine then
    begin
      cv.Pen.Color := ClrLine;
      cv.Line(S(10), y + h div 2, ClientWidth - S(10), y + h div 2);
    end
    else
    begin
      r := Rect(S(5), y, ClientWidth - S(5), y + h);
      if (i = FHover) and mi.Enabled then
      begin
        cv.Brush.Color := RGBToColor($EE, $F4, $FF);
        cv.Pen.Color := cv.Brush.Color;
        cv.RoundRect(r.Left, r.Top, r.Right, r.Bottom, S(6), S(6));
      end;
      ic := FMenu.IconOf(FRows[i]);
      if mi.Checked then
        DrawIcon(cv, 'check', 'B', r.Left + S(8), r.Top + (h - S(16)) div 2, S(16))
      else if ic <> '' then
        DrawIcon(cv, ic, 'D', r.Left + S(8), r.Top + (h - S(16)) div 2, S(16));
      cv.Brush.Style := bsClear;
      if not mi.Enabled then
        cv.Font.Color := ClrMuted
      else if mi.Checked then
        cv.Font.Color := ClrPrimary
      else
        cv.Font.Color := ClrInk;
      cv.Font.Style := [];
      if mi.Checked then
        cv.Font.Style := [fsBold];
      cv.TextRect(Rect(r.Left + S(34), r.Top, r.Right - S(10), r.Bottom), r.Left + S(34), r.Top,
        SafeSym(StringReplace(mi.Caption, '&', '', [rfReplaceAll])), ts);
      cv.Brush.Style := bsSolid;
    end;
    Inc(y, h);
  end;
end;

procedure TMenuDrop.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  FDown := True;
end;

procedure TMenuDrop.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  r: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  r := RowAt(Y);
  if not Selectable(r) then
    r := -1;
  if r <> FHover then
  begin
    FHover := r;
    Invalidate;
  end;
end;

procedure TMenuDrop.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  r: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  // nhả chuột phải ngay sau khi menu hiện (chưa bấm trong menu) → bỏ qua
  if not FDown then
    Exit;
  FDown := False;
  r := RowAt(Y);
  if Selectable(r) then
  begin
    FMenu.CloseMenu;
    Application.QueueAsyncCall(@FMenu.Fire, FRows[r]);
  end;
end;

procedure TMenuDrop.MouseLeave;
begin
  inherited MouseLeave;
  if FHover >= 0 then
  begin
    FHover := -1;
    Invalidate;
  end;
end;

procedure TMenuDrop.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_DOWN: MoveHover(1);
    VK_UP: MoveHover(-1);
    VK_ESCAPE: FMenu.CloseMenu;
    VK_RETURN, VK_SPACE:
      if Selectable(FHover) then
      begin
        FMenu.CloseMenu;
        Application.QueueAsyncCall(@FMenu.Fire, FRows[FHover]);
      end;
  else
    inherited KeyDown(Key, Shift);
    Exit;
  end;
  Key := 0;
end;

{ TTnkPopup }

constructor TTnkPopup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIcons := TStringList.Create;
end;

destructor TTnkPopup.Destroy;
begin
  FIcons.Free;
  FForm.Free;
  inherited Destroy;
end;

procedure TTnkPopup.SetIcons(const Names: array of string);
var
  i: Integer;
begin
  FIcons.Clear;
  for i := 0 to High(Names) do
    FIcons.Add(Names[i]);
end;

function TTnkPopup.IconOf(I: Integer): string;
begin
  if (I >= 0) and (I < FIcons.Count) then
    Result := FIcons[I]
  else
    Result := '';
end;

procedure TTnkPopup.Fire(Data: PtrInt);
begin
  if (Data >= 0) and (Data < Items.Count) then
    Items[Data].Click;
end;

procedure TTnkPopup.FormDeactivate(Sender: TObject);
begin
  CloseMenu;
end;

procedure TTnkPopup.CloseMenu;
begin
  if (FForm <> nil) and FForm.Visible then
    FForm.Hide;
  Close;
end;

procedure TTnkPopup.PopUp(X, Y: Integer);
var
  i, n, w, h, tw: Integer;
  wa: TRect;
  bmp: TBitmap;
  par: TCustomForm;
begin
  if (ActivePopupMenu <> nil) and (ActivePopupMenu <> Self) then
    ActivePopupMenu.Close;
  CloseMenu;
  DoPopup(Self);
  if Items.Count = 0 then
    Exit;
  if FForm = nil then
  begin
    FForm := TForm.CreateNew(nil);
    FForm.BorderStyle := bsNone;
    FForm.ShowInTaskBar := stNever;
    FForm.OnDeactivate := @FormDeactivate;
    FDrop := TMenuDrop.Create(FForm);
    FDrop.FMenu := Self;
    FDrop.Align := alClient;
    FDrop.TabStop := True;
    FDrop.Parent := FForm;
  end;
  FDrop.Font.Name := UIFontBody;
  FDrop.Font.Size := FS(10);
  // các mục hiện, bỏ gạch ngang thừa ở đầu / cuối / liền nhau
  SetLength(FDrop.FRows, 0);
  for i := 0 to Items.Count - 1 do
    if Items[i].Visible then
    begin
      n := Length(FDrop.FRows);
      if Items[i].IsLine and ((n = 0) or Items[FDrop.FRows[n - 1]].IsLine) then
        Continue;
      SetLength(FDrop.FRows, n + 1);
      FDrop.FRows[n] := i;
    end;
  n := Length(FDrop.FRows);
  if (n > 0) and Items[FDrop.FRows[n - 1]].IsLine then
    SetLength(FDrop.FRows, n - 1);
  if Length(FDrop.FRows) = 0 then
    Exit;
  bmp := TBitmap.Create;
  try
    bmp.Canvas.Font := FDrop.Font;
    bmp.Canvas.Font.Style := [fsBold];
    tw := 0;
    for i := 0 to High(FDrop.FRows) do
      tw := Max(tw, bmp.Canvas.TextWidth(StringReplace(Items[FDrop.FRows[i]].Caption, '&', '', [rfReplaceAll])));
  finally
    bmp.Free;
  end;
  w := Max(S(180), tw + S(34) + S(28));
  h := S(10);
  for i := 0 to High(FDrop.FRows) do
    Inc(h, FDrop.RowH(i));
  wa := Screen.MonitorFromPoint(Point(X, Y)).WorkareaRect;
  if X + w > wa.Right then
    X := Max(wa.Left, wa.Right - w);
  if Y + h > wa.Bottom then
    if Y - h >= wa.Top then
      Y := Y - h
    else
      Y := Max(wa.Top, wa.Bottom - h);
  par := nil;
  if PopupComponent is TControl then
    par := GetParentForm(TControl(PopupComponent));
  if par = nil then
    par := Screen.ActiveCustomForm;
  if par <> nil then
  begin
    FForm.PopupMode := pmExplicit;
    FForm.PopupParent := par;
  end;
  FDrop.FHover := -1;
  FDrop.FDown := False;
  FForm.SetBounds(X, Y, w, h);
  ActivePopupMenu := Self;
  FForm.Show;
  FDrop.SetFocus;
end;

end.
