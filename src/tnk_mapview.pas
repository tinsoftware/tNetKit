{ tNetKit – thẻ Sơ đồ mạng: vẽ tay hoặc tự dựng từ lần quét (lõi ở tnk_netmap).
  · Cập nhật từ lần quét: thêm thiết bị mới (nối vào router), tô trạng thái đang bật / không thấy, giữ vị trí & dây đã vẽ.
  · Thêm thiết bị tự vẽ (switch, Wi-Fi, tường lửa, đám mây…), kéo thả, nối dây (LAN / Wi-Fi / WAN / VPN), sửa, xoá, hoàn tác.
  · Lăn chuột phóng to / thu nhỏ quanh con trỏ, kéo nền để di chuyển khung nhìn, Vừa khung.
  · Tự lưu netmap.json (thư mục dữ liệu); xuất PNG / SVG / HTML / JSON, nhập JSON (cùng định dạng bản web). }
unit tnk_mapview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Menus, Dialogs, LCLIntf, LCLType, Math,
  tnk_types, tnk_ui, tnk_menu, tnk_scan, tnk_netmap;

type
  TDevsGet = function(out Target: string): TDeviceArray of object;

  TMapPanel = class;

  TMapCanvas = class(TCustomControl)
  private
    FOwnerPanel: TMapPanel;
    FDragNode: TMapNode;
    FDragDX, FDragDY: Double;
    FPanning, FMoved: Boolean;
    FDownX, FDownY, FLastX, FLastY: Integer;
    FHoverX, FHoverY: Integer;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TMapPanel = class(TPanel)
  private
    FMap: TNetMap;
    FCanvas: TMapCanvas;
    FZoom, FPanX, FPanY: Double;
    FSelNode: string;
    FSelLink: Integer;
    FLinkFrom: string;       // chế độ nối dây: nút bắt đầu
    FLinkMode: Boolean;
    FUndo: TStringList;
    FSaveTimer: TTimer;
    FFitDone: Boolean;
    FCtxX, FCtxY: Double;    // toạ độ thế giới chỗ bấm chuột phải
    BtnLink: TTnkButton;
    LblHint: TLabel;
    XAuto: TCheckBox;
    AddMenu, ExpMenu, NodeMenu, LinkMenu, BgMenu: TTnkPopup;
    procedure UpdateClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure AddTypeClick(Sender: TObject);
    procedure LinkClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure LayoutClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure FitClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure ExportItemClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure SaveTimerTick(Sender: TObject);
    procedure MEdit(Sender: TObject);
    procedure MLinkFrom(Sender: TObject);
    procedure MOpenWeb(Sender: TObject);
    procedure MDelNode(Sender: TObject);
    procedure MLinkKind(Sender: TObject);
    procedure MDelLink(Sender: TObject);
    procedure MAddHere(Sender: TObject);
    procedure XAutoChange(Sender: TObject);
    function MkMenu(const Caps: array of string; const Icons: array of string; Ev: TNotifyEvent): TTnkPopup;
    procedure SetLinkMode(On: Boolean);
    procedure UpdateHint;
  public
    GetDevs: TDevsGet;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    { gọi khi một lần quét xong (bật "Tự cập nhật khi quét") }
    procedure ScanDone(const Devs: TDeviceArray);
    procedure Changed(Snap: Boolean = True);
    procedure Snapshot;
    procedure Undo;
    function W2S(WX, WY: Double): TPoint;
    procedure S2W(SX, SY: Integer; out WX, WY: Double);
    function NodeAt(SX, SY: Integer): TMapNode;
    function LinkAt(SX, SY: Integer): Integer;
    procedure Fit;
    { sau khi thay cả sơ đồ từ ngoài (VD sơ đồ mẫu): vừa khung lần vẽ tới, cập nhật dòng gợi ý }
    procedure Reload;
    procedure ZoomAt(F: Double; SX, SY: Integer);
    procedure EditNode(Nd: TMapNode);
    procedure AddNodeAt(const Typ: string; WX, WY: Double; Ask: Boolean);
    procedure DeleteSelected;
    procedure ClickNode(Nd: TMapNode);
    procedure PaintTo(Cv: TCanvas; W, H: Integer; Z, PX, PY: Double; ForExport: Boolean);
    procedure ExportPng(const FileName: string);
    property Map: TNetMap read FMap;
    property SelNode: string read FSelNode write FSelNode;
    property SelLink: Integer read FSelLink write FSelLink;
    property Zoom: Double read FZoom;
    property PanX: Double read FPanX write FPanX;
    property PanY: Double read FPanY write FPanY;
  end;

implementation

uses
  StrUtils, Clipbrd, tnk_i18n, tnk_model, tnk_dialogs, tnk_brand;

const
  AUTO_FILE = 'netmap-auto.txt';   {noi18n}

function AutoPath: string;
begin
  Result := ExtractFilePath(MapFile) + AUTO_FILE;
end;

{ ---------- TMapCanvas ---------- }

constructor TMapCanvas.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Color := clWhite;
end;

procedure TMapCanvas.Paint;
begin
  if (not FOwnerPanel.FFitDone) and (ClientWidth > 200) and (ClientHeight > 150) then
  begin
    FOwnerPanel.FFitDone := True;
    if FOwnerPanel.Map.Count > 0 then
      FOwnerPanel.Fit;
  end;
  FOwnerPanel.PaintTo(Canvas, ClientWidth, ClientHeight, FOwnerPanel.Zoom, FOwnerPanel.PanX, FOwnerPanel.PanY, False);
end;

procedure TMapCanvas.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  nd: TMapNode;
  li: Integer;
  wx, wy: Double;
  pt: TPoint;
  P: TMapPanel;
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocus;
  P := FOwnerPanel;
  FDownX := X;
  FDownY := Y;
  FLastX := X;
  FLastY := Y;
  FMoved := False;
  nd := P.NodeAt(X, Y);
  li := -1;
  if nd = nil then
    li := P.LinkAt(X, Y);
  P.S2W(X, Y, wx, wy);
  if Button = mbRight then
  begin
    pt := ClientToScreen(Point(X, Y));
    if nd <> nil then
    begin
      P.SelNode := nd.Id;
      P.SelLink := -1;
      Invalidate;
      P.NodeMenu.PopUp(pt.X, pt.Y);
    end
    else if li >= 0 then
    begin
      P.SelNode := '';
      P.SelLink := li;
      Invalidate;
      P.LinkMenu.PopUp(pt.X, pt.Y);
    end
    else
    begin
      P.FCtxX := wx;
      P.FCtxY := wy;
      P.BgMenu.PopUp(pt.X, pt.Y);
    end;
    Exit;
  end;
  if Button <> mbLeft then
    Exit;
  if nd <> nil then
  begin
    if P.FLinkMode then
    begin
      P.ClickNode(nd);
      Exit;
    end;
    P.SelNode := nd.Id;
    P.SelLink := -1;
    FDragNode := nd;
    FDragDX := wx - nd.X;
    FDragDY := wy - nd.Y;
  end
  else if li >= 0 then
  begin
    P.SelNode := '';
    P.SelLink := li;
  end
  else
  begin
    P.SelNode := '';
    P.SelLink := -1;
    FPanning := True;
    Cursor := crSizeAll;
  end;
  P.UpdateHint;
  Invalidate;
end;

procedure TMapCanvas.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  wx, wy: Double;
  P: TMapPanel;
begin
  inherited MouseMove(Shift, X, Y);
  P := FOwnerPanel;
  FHoverX := X;
  FHoverY := Y;
  if (Abs(X - FDownX) > 3) or (Abs(Y - FDownY) > 3) then
    FMoved := True;
  if FDragNode <> nil then
  begin
    if not FMoved then
      Exit;
    P.S2W(X, Y, wx, wy);
    FDragNode.X := wx - FDragDX;
    FDragNode.Y := wy - FDragDY;
    if not (ssShift in Shift) then
    begin
      { bắt lưới 10 px }
      FDragNode.X := Round(FDragNode.X / 10) * 10;
      FDragNode.Y := Round(FDragNode.Y / 10) * 10;
    end;
    Invalidate;
  end
  else if FPanning then
  begin
    P.PanX := P.PanX + (X - FLastX);
    P.PanY := P.PanY + (Y - FLastY);
    Invalidate;
  end
  else if P.FLinkMode and (P.FLinkFrom <> '') then
    Invalidate;
  FLastX := X;
  FLastY := Y;
end;

procedure TMapCanvas.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (FDragNode <> nil) and FMoved then
    FOwnerPanel.Changed(True);
  FDragNode := nil;
  FPanning := False;
  Cursor := crDefault;
end;

function TMapCanvas.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  pt: TPoint;
begin
  Result := True;
  pt := MousePos;
  if (pt.X < 0) or (pt.Y < 0) or (pt.X > ClientWidth) or (pt.Y > ClientHeight) then
    pt := ScreenToClient(MousePos);
  if WheelDelta > 0 then
    FOwnerPanel.ZoomAt(1.15, pt.X, pt.Y)
  else
    FOwnerPanel.ZoomAt(1 / 1.15, pt.X, pt.Y);
end;

procedure TMapCanvas.DblClick;
var
  nd: TMapNode;
  wx, wy: Double;
begin
  inherited DblClick;
  FDragNode := nil;
  FPanning := False;
  nd := FOwnerPanel.NodeAt(FDownX, FDownY);
  if nd <> nil then
    FOwnerPanel.EditNode(nd)
  else if FOwnerPanel.LinkAt(FDownX, FDownY) < 0 then
  begin
    FOwnerPanel.S2W(FDownX, FDownY, wx, wy);
    FOwnerPanel.AddNodeAt('switch', wx, wy, True);
  end;
end;

procedure TMapCanvas.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_DELETE) or (Key = VK_BACK) then
  begin
    FOwnerPanel.DeleteSelected;
    Key := 0;
  end
  else if (Key = VK_Z) and (ssCtrl in Shift) then
  begin
    FOwnerPanel.Undo;
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    FOwnerPanel.SetLinkMode(False);
    Key := 0;
  end
  else if (Key = VK_L) and (ssCtrl in Shift) then
  begin
    FOwnerPanel.SetLinkMode(not FOwnerPanel.FLinkMode);
    Key := 0;
  end;
end;

{ ---------- TMapPanel ---------- }

function TMapPanel.MkMenu(const Caps: array of string; const Icons: array of string; Ev: TNotifyEvent): TTnkPopup;
var
  i: Integer;
  mi: TMenuItem;
begin
  Result := TTnkPopup.Create(Self);
  for i := 0 to High(Caps) do
  begin
    mi := TMenuItem.Create(Result);
    mi.Caption := Caps[i];
    mi.Tag := i;
    if Caps[i] <> '-' then
      mi.OnClick := Ev;
    Result.Items.Add(mi);
  end;
  Result.SetIcons(Icons);
end;

constructor TMapPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  bar: TPanel;
  x: Integer;
  caps, icons: array of string;
  i: Integer;
  mi: TMenuItem;
  err: string;

  function Btn(const Cap, AIcon: string; K: TBtnKind; Ev: TNotifyEvent; IconOnly: Boolean = False): TTnkButton;
  begin
    Result := TTnkButton.Create(Self);
    Result.Parent := bar;
    Result.Kind := K;
    Result.Icon := AIcon;
    Result.Caption := Cap;
    Result.Height := S(34);
    if IconOnly then
    begin
      Result.IconOnly := True;
      Result.Hint := Cap;
      Result.ShowHint := True;
      Result.Width := S(36);
    end
    else
      Result.FitWidth;
    Result.SetBounds(x, S(8), Result.Width, S(34));
    Result.OnClick := Ev;
    Inc(x, Result.Width + S(6));
  end;

begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := clWhite;
  FMap := TNetMap.Create;
  FUndo := TStringList.Create;
  FZoom := 1;
  FPanX := 0;
  FPanY := 0;
  FSelLink := -1;
  if FileExists(MapFile) then
    FMap.LoadFromFile(MapFile, err);
  Snapshot;

  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  x := S(14);
  Btn(_('Cập nhật từ lần quét'), 'refresh-cw', bkPrimary, @UpdateClick);
  Btn(_('Thêm thiết bị'), 'plus', bkLight, @AddClick);
  BtnLink := Btn(_('Nối dây'), 'cable', bkLight, @LinkClick);
  Btn(_('Xóa'), 'trash-2', bkLight, @DelClick, True);
  Btn(_('Tự sắp xếp'), 'layout-grid', bkLight, @LayoutClick, True);
  Btn(_('Thu nhỏ'), 'zoom-out', bkLight, @ZoomOutClick, True);
  Btn(_('Phóng to'), 'zoom-in', bkLight, @ZoomInClick, True);
  Btn(_('Vừa khung'), 'maximize', bkLight, @FitClick, True);
  Btn(_('Xuất'), 'download', bkLight, @ExportClick);
  Btn(_('Nhập JSON'), 'upload', bkLight, @ImportClick, True);
  Btn(_('Sơ đồ mới'), 'file-text', bkLight, @NewClick, True);
  XAuto := TCheckBox.Create(Self);
  XAuto.Parent := bar;
  XAuto.Caption := _('Tự cập nhật khi quét');
  XAuto.Checked := not FileExists(AutoPath);
  XAuto.SetBounds(x + S(6), S(15), S(220), S(22));
  XAuto.OnChange := @XAutoChange;

  LblHint := TLabel.Create(Self);
  LblHint.Parent := Self;
  LblHint.Align := alBottom;
  LblHint.BorderSpacing.Around := S(6);
  LblHint.ShowAccelChar := False;
  LblHint.Font.Color := ClrMuted;
  LblHint.Font.Size := FS(9);

  FCanvas := TMapCanvas.Create(Self);
  FCanvas.FOwnerPanel := Self;
  FCanvas.Parent := Self;
  FCanvas.Align := alClient;

  SetLength(caps, Length(NODE_TYPES));
  SetLength(icons, Length(NODE_TYPES));
  for i := 0 to High(NODE_TYPES) do
  begin
    caps[i] := TypeName(NODE_TYPES[i]);
    icons[i] := TypeIcon(NODE_TYPES[i]);
  end;
  AddMenu := MkMenu(caps, icons, @AddTypeClick);
  ExpMenu := MkMenu([_('Ảnh PNG…'), _('Ảnh SVG…'), _('Trang HTML (in / PDF)…'), _('Tệp JSON (mở bằng bản web)…'),
    _('Sao chép JSON')], ['file-down', 'file-down', 'file-text', 'download', 'copy'], @ExportItemClick);
  NodeMenu := MkMenu([_('Sửa… (nhấp đúp)'), _('Nối dây từ thiết bị này'), _('Mở trang quản trị (web)'), '-',
    _('Xóa (Delete)')], ['pencil', 'cable', 'globe', '', 'trash-2'], nil);
  NodeMenu.Items[0].OnClick := @MEdit;
  NodeMenu.Items[1].OnClick := @MLinkFrom;
  NodeMenu.Items[2].OnClick := @MOpenWeb;
  NodeMenu.Items[4].OnClick := @MDelNode;
  LinkMenu := MkMenu([LinkKindName('lan'), LinkKindName('wifi'), LinkKindName('wan'), LinkKindName('vpn'), '-',
    _('Xóa dây')], ['cable', 'wifi', 'globe', 'lock', '', 'trash-2'], @MLinkKind);
  LinkMenu.Items[5].OnClick := @MDelLink;
  BgMenu := TTnkPopup.Create(Self);
  mi := TMenuItem.Create(BgMenu);
  mi.Caption := _('Thêm thiết bị ở đây…');
  mi.OnClick := @MAddHere;
  BgMenu.Items.Add(mi);
  mi := TMenuItem.Create(BgMenu);
  mi.Caption := _('Vừa khung');
  mi.OnClick := @FitClick;
  BgMenu.Items.Add(mi);
  BgMenu.SetIcons(['plus', 'maximize']);

  FSaveTimer := TTimer.Create(Self);
  FSaveTimer.Enabled := False;
  FSaveTimer.Interval := 800;
  FSaveTimer.OnTimer := @SaveTimerTick;
  UpdateHint;
end;

destructor TMapPanel.Destroy;
begin
  if (FMap <> nil) and FMap.Modified and (GetEnvironmentVariable('TNK_DEMO') = '') then
    try
      FMap.SaveToFile(MapFile);
    except
    end;
  FMap.Free;
  FUndo.Free;
  inherited Destroy;
end;

procedure TMapPanel.UpdateHint;
var
  nd: TMapNode;
begin
  if FLinkMode then
  begin
    if FLinkFrom = '' then
      LblHint.Caption := _('Nối dây: bấm thiết bị thứ nhất rồi thiết bị thứ hai. Esc để thôi.')
    else
      LblHint.Caption := _('Nối dây: bấm thiết bị thứ hai. Esc để thôi.');
    Exit;
  end;
  nd := FMap.Find(FSelNode);
  if nd <> nil then
    LblHint.Caption := Trim(TypeName(nd.Typ) + IfThen(nd.Ip <> '', ' · ' + nd.Ip) + IfThen(nd.Mac <> '', ' · ' + nd.Mac) +
      IfThen(nd.Vendor <> '', ' · ' + nd.Vendor) + IfThen(nd.Note <> '', ' · ' + nd.Note))
  else if FMap.Count = 0 then
    LblHint.Caption := _('Sơ đồ trống: bấm Cập nhật từ lần quét để tự dựng, hoặc Thêm thiết bị để tự vẽ.')
  else
    LblHint.Caption := Format(_('%d thiết bị · %d dây · kéo để di chuyển (Shift: bỏ bắt lưới) · lăn chuột để phóng to · nhấp đúp nền để thêm · chuột phải để sửa / nối / xóa'),
      [FMap.Count, Length(FMap.Links)]);
end;

procedure TMapPanel.Snapshot;
begin
  FUndo.Add(FMap.ToJson);
  while FUndo.Count > 50 do
    FUndo.Delete(0);
end;

procedure TMapPanel.Undo;
var
  err: string;
begin
  if FUndo.Count = 0 then
    Exit;
  { phần tử cuối = trạng thái hiện tại → bỏ, lấy trạng thái trước đó }
  if FUndo.Count >= 2 then
  begin
    FUndo.Delete(FUndo.Count - 1);
    FMap.FromJson(FUndo[FUndo.Count - 1], err);
  end;
  FMap.Modified := True;
  FSelNode := '';
  FSelLink := -1;
  FSaveTimer.Enabled := False;
  FSaveTimer.Enabled := True;
  UpdateHint;
  FCanvas.Invalidate;
end;

procedure TMapPanel.Changed(Snap: Boolean);
begin
  FMap.Modified := True;
  if Snap then
    Snapshot;
  FSaveTimer.Enabled := False;
  FSaveTimer.Enabled := True;
  UpdateHint;
  FCanvas.Invalidate;
end;

procedure TMapPanel.SaveTimerTick(Sender: TObject);
begin
  FSaveTimer.Enabled := False;
  if GetEnvironmentVariable('TNK_DEMO') <> '' then
    Exit;
  try
    FMap.SaveToFile(MapFile);
  except
    on E: Exception do
      if Assigned(OnStatus) then
        OnStatus(_('Không lưu được sơ đồ mạng') + ': ' + E.Message);
  end;
end;

function TMapPanel.W2S(WX, WY: Double): TPoint;
begin
  Result.X := Round(WX * FZoom + FPanX);
  Result.Y := Round(WY * FZoom + FPanY);
end;

procedure TMapPanel.S2W(SX, SY: Integer; out WX, WY: Double);
begin
  WX := (SX - FPanX) / FZoom;
  WY := (SY - FPanY) / FZoom;
end;

function TMapPanel.NodeAt(SX, SY: Integer): TMapNode;
var
  i: Integer;
  wx, wy: Double;
begin
  S2W(SX, SY, wx, wy);
  for i := FMap.Count - 1 downto 0 do
    if (Abs(wx - FMap[i].X) <= NODE_W / 2) and (Abs(wy - FMap[i].Y) <= NODE_H / 2) then
      Exit(FMap[i]);
  Result := nil;
end;

function TMapPanel.LinkAt(SX, SY: Integer): Integer;
var
  i: Integer;
  a, b: TMapNode;
  pa, pb: TPoint;
  dx, dy, t, d, len2: Double;
begin
  for i := 0 to High(FMap.Links) do
  begin
    a := FMap.Find(FMap.Links[i].A);
    b := FMap.Find(FMap.Links[i].B);
    if (a = nil) or (b = nil) then
      Continue;
    pa := W2S(a.X, a.Y);
    pb := W2S(b.X, b.Y);
    dx := pb.X - pa.X;
    dy := pb.Y - pa.Y;
    len2 := dx * dx + dy * dy;
    if len2 < 1 then
      Continue;
    t := EnsureRange(((SX - pa.X) * dx + (SY - pa.Y) * dy) / len2, 0, 1);
    d := Hypot(pa.X + t * dx - SX, pa.Y + t * dy - SY);
    if d <= S(6) then
      Exit(i);
  end;
  Result := -1;
end;

procedure TMapPanel.Fit;
var
  x1, y1, x2, y2: Double;
  w, h: Integer;
begin
  w := Max(FCanvas.ClientWidth, 200);
  h := Max(FCanvas.ClientHeight, 200);
  FMap.Bounds(x1, y1, x2, y2);
  FZoom := EnsureRange(Min((w - 40) / Max(x2 - x1, 1), (h - 40) / Max(y2 - y1, 1)), 0.25, 1.6 * S(100) / 100);
  FPanX := (w - (x2 - x1) * FZoom) / 2 - x1 * FZoom;
  FPanY := (h - (y2 - y1) * FZoom) / 2 - y1 * FZoom;
  FCanvas.Invalidate;
end;

procedure TMapPanel.Reload;
begin
  FFitDone := False;
  FSelNode := '';
  FSelLink := -1;
  UpdateHint;
  FCanvas.Invalidate;
end;

procedure TMapPanel.ZoomAt(F: Double; SX, SY: Integer);
var
  wx, wy, nz: Double;
begin
  S2W(SX, SY, wx, wy);
  nz := EnsureRange(FZoom * F, 0.2, 4);
  FZoom := nz;
  FPanX := SX - wx * FZoom;
  FPanY := SY - wy * FZoom;
  FCanvas.Invalidate;
end;

procedure TMapPanel.ScanDone(const Devs: TDeviceArray);
var
  n: Integer;
  fresh: Boolean;
begin
  if not XAuto.Checked or (Length(Devs) = 0) then
    Exit;
  fresh := FMap.Count = 0;
  n := FMap.MergeScan(Devs);
  if n > 0 then
    Changed(True)
  else
    FCanvas.Invalidate;
  if fresh then
    Fit;
end;

procedure TMapPanel.UpdateClick(Sender: TObject);
var
  devs: TDeviceArray;
  tg: string;
  n, i: Integer;
  fresh: Boolean;
begin
  devs := nil;
  if Assigned(GetDevs) then
    devs := GetDevs(tg);
  try
    if Length(devs) = 0 then
    begin
      MessageDlg(_('Chưa có kết quả quét. Quét mạng ở thẻ Quét mạng trước.'), mtInformation, [mbOK], 0);
      Exit;
    end;
    if FUndo.Count = 0 then
      Snapshot;
    fresh := FMap.Count = 0;
    n := FMap.MergeScan(devs);
    Changed(True);
    if fresh or (n > 0) then
      Fit;
    if Assigned(OnStatus) then
      OnStatus(Format(_('Sơ đồ mạng: %d thiết bị mới, %d thiết bị tổng'), [n, FMap.Count]));
  finally
    for i := 0 to High(devs) do
      devs[i].Free;
  end;
end;

procedure TMapPanel.AddClick(Sender: TObject);
var
  pt: TPoint;
begin
  pt := TControl(Sender).ClientToScreen(Point(0, TControl(Sender).Height));
  AddMenu.PopUp(pt.X, pt.Y);
end;

procedure TMapPanel.AddTypeClick(Sender: TObject);
var
  wx, wy: Double;
begin
  S2W(FCanvas.ClientWidth div 2, FCanvas.ClientHeight div 2, wx, wy);
  AddNodeAt(NODE_TYPES[TMenuItem(Sender).Tag], wx, wy, True);
end;

procedure TMapPanel.AddNodeAt(const Typ: string; WX, WY: Double; Ask: Boolean);
var
  nd: TMapNode;
  lb, tp, ip, nt: string;
begin
  lb := TypeName(Typ);
  tp := Typ;
  ip := '';
  nt := '';
  if Ask and not EditMapNode(Self, lb, tp, ip, nt) then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  nd := FMap.AddNode(tp, lb, Round(WX / 10) * 10, Round(WY / 10) * 10);
  nd.Ip := ip;
  nd.Note := nt;
  { đang chọn một thiết bị → nối luôn vào thiết bị đó }
  if (FSelNode <> '') and (FMap.Find(FSelNode) <> nil) then
    FMap.AddLink(FSelNode, nd.Id, IfThen((tp = 'phone') or (FMap.Find(FSelNode).Typ = 'ap'), 'wifi', 'lan'));
  FSelNode := nd.Id;
  FSelLink := -1;
  Changed(True);
end;

procedure TMapPanel.EditNode(Nd: TMapNode);
var
  lb, tp, ip, nt: string;
begin
  lb := Nd.Lbl;
  tp := Nd.Typ;
  ip := Nd.Ip;
  nt := Nd.Note;
  if not EditMapNode(Self, lb, tp, ip, nt) then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  Nd.Lbl := lb;
  Nd.Typ := NormType(tp);
  Nd.Ip := ip;
  Nd.Note := nt;
  Changed(True);
end;

procedure TMapPanel.SetLinkMode(On: Boolean);
begin
  FLinkMode := On;
  FLinkFrom := '';
  if On then
  begin
    BtnLink.Kind := bkPrimary;
    if FSelNode <> '' then
      FLinkFrom := FSelNode;
  end
  else
    BtnLink.Kind := bkLight;
  BtnLink.Invalidate;
  UpdateHint;
  FCanvas.Invalidate;
end;

procedure TMapPanel.ClickNode(Nd: TMapNode);
var
  k: string;
  a: TMapNode;
begin
  if FLinkFrom = '' then
  begin
    FLinkFrom := Nd.Id;
    FSelNode := Nd.Id;
  end
  else if FLinkFrom <> Nd.Id then
  begin
    a := FMap.Find(FLinkFrom);
    k := 'lan';
    if (a <> nil) and ((a.Typ = 'ap') or (Nd.Typ = 'ap') or (Nd.Typ = 'phone')) then
      k := 'wifi'
    else if (a <> nil) and ((a.Typ = 'internet') or (Nd.Typ = 'internet') or (a.Typ = 'cloud') or (Nd.Typ = 'cloud')) then
      k := 'wan';
    if FUndo.Count = 0 then
      Snapshot;
    if FMap.AddLink(FLinkFrom, Nd.Id, k) then
      Changed(True);
    FLinkFrom := Nd.Id;   // nối tiếp từ thiết bị vừa bấm (bấm Esc để thôi)
    FSelNode := Nd.Id;
  end;
  UpdateHint;
  FCanvas.Invalidate;
end;

procedure TMapPanel.LinkClick(Sender: TObject);
begin
  SetLinkMode(not FLinkMode);
  FCanvas.SetFocus;
end;

procedure TMapPanel.DeleteSelected;
begin
  if (FSelNode = '') and (FSelLink < 0) then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  if FSelNode <> '' then
    FMap.DeleteNode(FSelNode)
  else
    FMap.DeleteLink(FSelLink);
  FSelNode := '';
  FSelLink := -1;
  Changed(True);
end;

procedure TMapPanel.DelClick(Sender: TObject);
begin
  DeleteSelected;
end;

procedure TMapPanel.LayoutClick(Sender: TObject);
begin
  if FMap.Count = 0 then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  FMap.AutoLayout(False);
  Changed(True);
  Fit;
end;

procedure TMapPanel.ZoomInClick(Sender: TObject);
begin
  ZoomAt(1.25, FCanvas.ClientWidth div 2, FCanvas.ClientHeight div 2);
end;

procedure TMapPanel.ZoomOutClick(Sender: TObject);
begin
  ZoomAt(1 / 1.25, FCanvas.ClientWidth div 2, FCanvas.ClientHeight div 2);
end;

procedure TMapPanel.FitClick(Sender: TObject);
begin
  Fit;
end;

procedure TMapPanel.ExportClick(Sender: TObject);
var
  pt: TPoint;
begin
  pt := TControl(Sender).ClientToScreen(Point(0, TControl(Sender).Height));
  ExpMenu.PopUp(pt.X, pt.Y);
end;

procedure SaveText(const FileName, Body: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(FileName, fmCreate);
  try
    if Body <> '' then
      fs.WriteBuffer(Body[1], Length(Body));
  finally
    fs.Free;
  end;
end;

procedure TMapPanel.ExportItemClick(Sender: TObject);
var
  dlg: TSaveDialog;
  k: Integer;
begin
  if FMap.Count = 0 then
  begin
    MessageDlg(_('Sơ đồ đang trống.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  k := TMenuItem(Sender).Tag;
  if k = 4 then
  begin
    Clipboard.AsText := FMap.ToJson;
    if Assigned(OnStatus) then
      OnStatus(_('Đã sao chép JSON sơ đồ mạng'));
    Exit;
  end;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    case k of
      0: begin dlg.Filter := 'PNG (*.png)|*.png'; dlg.DefaultExt := 'png'; dlg.FileName := 'so-do-mang.png'; end;   {noi18n}
      1: begin dlg.Filter := 'SVG (*.svg)|*.svg'; dlg.DefaultExt := 'svg'; dlg.FileName := 'so-do-mang.svg'; end;   {noi18n}
      2: begin dlg.Filter := 'HTML (*.html)|*.html'; dlg.DefaultExt := 'html'; dlg.FileName := 'so-do-mang.html'; end;   {noi18n}
    else
      begin dlg.Filter := 'JSON (*.json)|*.json'; dlg.DefaultExt := 'json'; dlg.FileName := 'so-do-mang.json'; end;   {noi18n}
    end;
    if not dlg.Execute then
      Exit;
    try
      case k of
        0: ExportPng(dlg.FileName);
        1: SaveText(dlg.FileName, '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding + FMap.SvgOf);   {noi18n}
        2: SaveText(dlg.FileName, FMap.HtmlOf);
      else
        SaveText(dlg.FileName, FMap.ToJson);
      end;
      if Assigned(OnStatus) then
        OnStatus(_('Đã xuất') + ': ' + dlg.FileName);
      if k = 2 then
        OpenDocument(dlg.FileName);
    except
      on E: Exception do
        MessageDlg(_('Không ghi được tệp') + ': ' + E.Message, mtError, [mbOK], 0);
    end;
  finally
    dlg.Free;
  end;
end;

procedure TMapPanel.ImportClick(Sender: TObject);
var
  dlg: TOpenDialog;
  m: TNetMap;
  err: string;
begin
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := _('Sơ đồ mạng') + ' (*.json)|*.json';   {noi18n}
    if not dlg.Execute then
      Exit;
    m := TNetMap.Create;
    try
      if not m.LoadFromFile(dlg.FileName, err) then
      begin
        MessageDlg(err, mtError, [mbOK], 0);
        Exit;
      end;
      if (FMap.Count > 0) and (MessageDlg(_('Thay sơ đồ hiện tại bằng sơ đồ trong tệp? (Ctrl+Z để hoàn tác)'),
        mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
        Exit;
      if FUndo.Count = 0 then
        Snapshot;
      FMap.FromJson(m.ToJson, err);
    finally
      m.Free;
    end;
    FSelNode := '';
    FSelLink := -1;
    Changed(True);
    Fit;
  finally
    dlg.Free;
  end;
end;

procedure TMapPanel.NewClick(Sender: TObject);
begin
  if (FMap.Count > 0) and (MessageDlg(_('Xóa sơ đồ hiện tại để vẽ lại từ đầu? (Ctrl+Z để hoàn tác)'), mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes) then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  FMap.Clear;
  FSelNode := '';
  FSelLink := -1;
  Changed(True);
end;

procedure TMapPanel.XAutoChange(Sender: TObject);
begin
  try
    if XAuto.Checked then
      DeleteFile(AutoPath)
    else
      SaveText(AutoPath, 'off');   {noi18n}
  except
  end;
end;

procedure TMapPanel.MEdit(Sender: TObject);
var
  nd: TMapNode;
begin
  nd := FMap.Find(FSelNode);
  if nd <> nil then
    EditNode(nd);
end;

procedure TMapPanel.MLinkFrom(Sender: TObject);
begin
  SetLinkMode(True);
  FLinkFrom := FSelNode;
  UpdateHint;
end;

procedure TMapPanel.MOpenWeb(Sender: TObject);
var
  nd: TMapNode;
begin
  nd := FMap.Find(FSelNode);
  if (nd <> nil) and (nd.Ip <> '') then
    OpenURL('http://' + nd.Ip + '/');   {noi18n}
end;

procedure TMapPanel.MDelNode(Sender: TObject);
begin
  DeleteSelected;
end;

procedure TMapPanel.MLinkKind(Sender: TObject);
begin
  if (FSelLink < 0) or (FSelLink > High(FMap.Links)) then
    Exit;
  if FUndo.Count = 0 then
    Snapshot;
  FMap.Links[FSelLink].Kind := LINK_KINDS[TMenuItem(Sender).Tag];
  Changed(True);
end;

procedure TMapPanel.MDelLink(Sender: TObject);
begin
  FSelNode := '';
  DeleteSelected;
end;

procedure TMapPanel.MAddHere(Sender: TObject);
begin
  FSelNode := '';
  AddNodeAt('switch', FCtxX, FCtxY, True);
end;

{ ---------- vẽ ---------- }

procedure TMapPanel.PaintTo(Cv: TCanvas; W, H: Integer; Z, PX, PY: Double; ForExport: Boolean);
var
  i, gx, gy, step, ix, iy, ip, r: Integer;
  a, b, nd: TMapNode;
  pa, pb: TPoint;
  rc: TRect;
  col: TColor;
  sub, lb: string;

  function P2(WX2, WY2: Double): TPoint;
  begin
    Result.X := Round(WX2 * Z + PX);
    Result.Y := Round(WY2 * Z + PY);
  end;

  function Fit2(const T: string; MaxW: Integer): string;
  var
    u: UnicodeString;
  begin
    Result := T;
    if Cv.TextWidth(Result) <= MaxW then
      Exit;
    u := UTF8Decode(T);
    while (Length(u) > 1) and (Cv.TextWidth(UTF8Encode(u) + '…') > MaxW) do
      SetLength(u, Length(u) - 1);
    Result := UTF8Encode(u) + '…';
  end;

begin
  Cv.Brush.Style := bsSolid;
  Cv.Brush.Color := clWhite;
  Cv.FillRect(0, 0, W, H);
  if not ForExport then
  begin
    { lưới chấm }
    step := Round(20 * Z);
    if step >= 8 then
    begin
      Cv.Pen.Color := HexToColor('#E2E8F0');
      gx := Round(PX) mod step;
      gy := Round(PY) mod step;
      ix := gx;
      while ix < W do
      begin
        iy := gy;
        while iy < H do
        begin
          Cv.Pixels[ix, iy] := HexToColor('#CBD5E1');
          Inc(iy, step);
        end;
        Inc(ix, step);
      end;
    end;
  end;
  { dây }
  for i := 0 to High(FMap.Links) do
  begin
    a := FMap.Find(FMap.Links[i].A);
    b := FMap.Find(FMap.Links[i].B);
    if (a = nil) or (b = nil) then
      Continue;
    pa := P2(a.X, a.Y);
    pb := P2(b.X, b.Y);
    Cv.Pen.Width := Max(1, Round(2 * Z));
    case FMap.Links[i].Kind of
      'wifi': begin Cv.Pen.Color := HexToColor('#06b6d4'); Cv.Pen.Style := psDash; end;
      'wan': begin Cv.Pen.Color := HexToColor('#0ea5e9'); Cv.Pen.Style := psSolid; end;
      'vpn': begin Cv.Pen.Color := HexToColor('#8b5cf6'); Cv.Pen.Style := psDot; end;
    else
      begin Cv.Pen.Color := HexToColor('#94a3b8'); Cv.Pen.Style := psSolid; end;
    end;
    if (not ForExport) and (i = FSelLink) then
    begin
      Cv.Pen.Color := ClrPrimary;
      Cv.Pen.Width := Max(2, Round(4 * Z));
    end;
    Cv.Line(pa, pb);
    Cv.Pen.Style := psSolid;
    if FMap.Links[i].Lbl <> '' then
    begin
      Cv.Font.Name := UIFontBody;
      Cv.Font.Size := Max(6, Round(8 * Z));
      Cv.Font.Color := ClrMuted;
      Cv.Brush.Style := bsClear;
      Cv.TextOut((pa.X + pb.X) div 2, (pa.Y + pb.Y) div 2 - Cv.TextHeight('A'), FMap.Links[i].Lbl);
      Cv.Brush.Style := bsSolid;
    end;
  end;
  { dây đang nối dở }
  if (not ForExport) and FLinkMode and (FLinkFrom <> '') then
  begin
    a := FMap.Find(FLinkFrom);
    if a <> nil then
    begin
      Cv.Pen.Color := ClrPrimary;
      Cv.Pen.Width := 2;
      Cv.Pen.Style := psDash;
      Cv.Line(P2(a.X, a.Y), Point(FCanvas.FHoverX, FCanvas.FHoverY));
      Cv.Pen.Style := psSolid;
    end;
  end;
  { nút }
  for i := 0 to FMap.Count - 1 do
  begin
    nd := FMap[i];
    pa := P2(nd.X - NODE_W / 2, nd.Y - NODE_H / 2);
    pb := P2(nd.X + NODE_W / 2, nd.Y + NODE_H / 2);
    rc := Rect(pa.X, pa.Y, pb.X, pb.Y);
    if (rc.Right < -10) or (rc.Bottom < -10) or (rc.Left > W + 10) or (rc.Top > H + 10) then
      Continue;
    col := HexToColor(TypeColor(nd.Typ));
    r := Round(10 * Z);
    Cv.Brush.Color := clWhite;
    if (not ForExport) and ((nd.Id = FSelNode) or (FLinkMode and (nd.Id = FLinkFrom))) then
    begin
      Cv.Pen.Color := ClrPrimary;
      Cv.Pen.Width := Max(2, Round(3 * Z));
    end
    else
    begin
      Cv.Pen.Color := col;
      Cv.Pen.Width := Max(1, Round(1.5 * Z));
    end;
    if nd.State = 2 then
      Cv.Brush.Color := HexToColor('#FEF2F2');
    Cv.RoundRect(rc, r, r);
    { ô biểu tượng màu theo loại }
    ip := Round(34 * Z);
    ix := rc.Left + Round(8 * Z);
    iy := (rc.Top + rc.Bottom - ip) div 2;
    Cv.Pen.Width := 1;
    Cv.Pen.Color := col;
    Cv.Brush.Color := col;
    Cv.RoundRect(ix, iy, ix + ip, iy + ip, Round(8 * Z), Round(8 * Z));
    if ip >= 14 then
      DrawIcon(Cv, TypeIcon(nd.Typ), 'W', ix + (ip - Round(20 * Z)) div 2, iy + (ip - Round(20 * Z)) div 2,
        Max(10, Round(20 * Z)));
    { chấm trạng thái }
    if nd.State > 0 then
    begin
      if nd.State = 1 then
        col := ClrOk
      else
        col := ClrDanger;
      Cv.Pen.Color := clWhite;
      Cv.Brush.Color := col;
      gx := Max(3, Round(5 * Z));
      Cv.Ellipse(rc.Right - Round(10 * Z) - gx, rc.Top + Round(8 * Z) - gx, rc.Right - Round(10 * Z) + gx,
        rc.Top + Round(8 * Z) + gx);
    end;
    { chữ }
    if Z >= 0.4 then
    begin
      Cv.Brush.Style := bsClear;
      lb := IfThen(nd.Lbl <> '', nd.Lbl, TypeName(nd.Typ));
      Cv.Font.Name := UIFontHead;
      Cv.Font.Style := [fsBold];
      Cv.Font.Size := Max(6, Round(9 * Z));
      if (nd.Key <> '') and (Store.FindKnown(nd.Key) <> nil) and (Store.FindKnown(nd.Key).Name <> '') then
        Cv.Font.Color := HexToColor(HexMy)
      else
        Cv.Font.Color := ClrInk;
      gx := ix + ip + Round(8 * Z);
      gy := rc.Right - gx - Round(14 * Z);
      lb := Fit2(lb, gy);
      Cv.TextOut(gx, (rc.Top + rc.Bottom) div 2 - Cv.TextHeight('Ag') + Round(1 * Z), lb);
      Cv.Font.Style := [];
      Cv.Font.Name := UIFontBody;
      Cv.Font.Size := Max(6, Round(8 * Z));
      if nd.State = 2 then
      begin
        Cv.Font.Color := ClrDanger;
        sub := IfThen(nd.Ip <> '', nd.Ip + ' · ', '') + _('không thấy');
      end
      else
      begin
        Cv.Font.Color := ClrMuted;
        sub := IfThen(nd.Ip <> '', nd.Ip, TypeName(nd.Typ));
      end;
      Cv.TextOut(gx, (rc.Top + rc.Bottom) div 2 + Round(2 * Z), Fit2(sub, gy));
      Cv.Brush.Style := bsSolid;
    end;
  end;
  if (not ForExport) and (FMap.Count = 0) then
  begin
    Cv.Font.Name := UIFontBody;
    Cv.Font.Size := FS(11);
    Cv.Font.Color := ClrMuted;
    Cv.Brush.Style := bsClear;
    sub := _('Sơ đồ trống – bấm Cập nhật từ lần quét để tự dựng, hoặc nhấp đúp vào đây để thêm thiết bị.');
    Cv.TextOut((W - Cv.TextWidth(sub)) div 2, H div 2 - S(10), sub);
    Cv.Brush.Style := bsSolid;
  end;
end;

procedure TMapPanel.ExportPng(const FileName: string);
const
  SC = 2.0;   // ảnh nét (2 lần)
var
  bmp: TBitmap;
  png: TPortableNetworkGraphic;
  x1, y1, x2, y2: Double;
  w, h: Integer;
begin
  FMap.Bounds(x1, y1, x2, y2);
  x1 := x1 - 30; y1 := y1 - 30; x2 := x2 + 30; y2 := y2 + 30;
  w := Min(Round((x2 - x1) * SC), 12000);
  h := Min(Round((y2 - y1) * SC), 12000);
  bmp := TBitmap.Create;
  png := TPortableNetworkGraphic.Create;
  try
    bmp.SetSize(w, h);
    PaintTo(bmp.Canvas, w, h, SC, -x1 * SC, -y1 * SC, True);
    png.Assign(bmp);
    png.SaveToFile(FileName);
  finally
    png.Free;
    bmp.Free;
  end;
end;

end.
