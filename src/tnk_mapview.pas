{ tNetKit – thẻ Sơ đồ mạng: vẽ tay hoặc tự dựng từ lần quét (lõi ở tnk_netmap).
  · Cập nhật từ lần quét: thêm thiết bị mới (nối vào router), tô trạng thái đang bật / không thấy, giữ vị trí & dây đã vẽ.
  · Thêm thiết bị tự vẽ (switch, Wi-Fi, tường lửa, đám mây…), kéo thả, nối dây (LAN / Wi-Fi / WAN / VPN), sửa, xoá, hoàn tác.
  · Lăn chuột phóng to / thu nhỏ quanh con trỏ, kéo nền để di chuyển khung nhìn, Vừa khung.
  · Nhiều sơ đồ: cột trái liệt kê sơ đồ đã lưu (<dữ liệu>/maps/, tnk_maplib) – mở, đổi tên, nhân bản, xoá;
    Sơ đồ mới: trống · từ lần quét · 10 mẫu phổ biến từ đơn giản đến phức tạp (hộp chọn có ảnh xem trước).
  · Tự lưu; xuất PNG / SVG / HTML / JSON, nhập JSON thành sơ đồ mới (cùng định dạng bản web). }
unit tnk_mapview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Menus, Dialogs, LCLIntf, LCLType, Math,
  tnk_types, tnk_ui, tnk_menu, tnk_scan, tnk_netmap, tnk_maplib, tnk_swports;

type
  TDevsGet = function(out Target: string): TDeviceArray of object;
  { đường đi dò lúc quét (cùng lần quét với GetDevs) }
  TRoutesGet = function: TScanRoutes of object;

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
    FFile: string;           // tệp sơ đồ đang mở
    FMaps: TMapInfoArray;    // danh sách ở cột trái
    FSide, FBody: TPanel;
    FList: TListBox;
    ListMenu: TTnkPopup;
    BtnLink: TTnkButton;
    LblHint: TLabel;
    XAuto: TCheckBox;
    AddMenu, ExpMenu, NodeMenu, LinkMenu, BgMenu: TTnkPopup;
    procedure ListDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
    procedure ListClick(Sender: TObject);
    procedure ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure LRename(Sender: TObject);
    procedure LDuplicate(Sender: TObject);
    procedure LDelete(Sender: TObject);
    procedure LFolder(Sender: TObject);
    procedure LoadMapFile(const FN: string);
    procedure SaveNow;
    procedure StartNew(const Title: string);
    procedure UpdateClick(Sender: TObject);
    procedure RebuildClick(Sender: TObject);
    function CurRoutes: TScanRoutes;
    procedure SaveRole(const Ip, Role: string);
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
    procedure SaveTimerTick(Sender: TObject);
    procedure MEdit(Sender: TObject);
    procedure MLinkFrom(Sender: TObject);
    procedure MOpenWeb(Sender: TObject);
    procedure MLabels(Sender: TObject);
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
    GetRoutes: TRoutesGet;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    { gọi khi một lần quét xong (bật "Tự cập nhật khi quét") }
    procedure ScanDone(const Devs: TDeviceArray; const Routes: TScanRoutes = nil);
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
    { danh sách sơ đồ ở cột trái (đọc lại maps/) }
    procedure RefreshList;
    procedure OpenMap(const FN: string);
    { Switch & cổng: nối thiết bị vào đúng cổng switch (nhãn dây = tên cổng), switch ↔ switch theo LLDP }
    function ApplySwitchPorts(Book: TSwitchBook): Integer;
    { nối dây theo cổng switch đã đọc (Kho thiết bị › Switch & cổng) – tự gọi sau mỗi lần dựng / cập nhật từ lần quét;
      bản miễn phí: 1 switch, PRO (pfSwitchAll): mọi switch }
    function WireSwitches: Integer;
    { dữ liệu mẫu (TNK_DEMO + TNK_DATA): lưu sơ đồ đang có + thêm vài sơ đồ từ mẫu cho danh sách }
    procedure DemoList;
    { Sơ đồ mới (hộp chọn trống / từ lần quét / mẫu) }
    procedure NewClick(Sender: TObject);
    procedure StructClick(Sender: TObject);
    property MapFileName: string read FFile;
    property Map: TNetMap read FMap;
    property SelNode: string read FSelNode write FSelNode;
    property SelLink: Integer read FSelLink write FSelLink;
    property Zoom: Double read FZoom;
    property PanX: Double read FPanX write FPanX;
    property PanY: Double read FPanY write FPanY;
  end;

implementation

uses
  StrUtils, Clipbrd, tnk_i18n, tnk_model, tnk_dialogs, tnk_brand, tnk_reportview, tnk_net, tnk_netplan, tnk_netplanview, tnk_labels, tnk_labelform, tnk_pro,
  tnk_services;

type
  { giữ sơ đồ đang mở (kể cả bước hoàn tác, khung nhìn) khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TMapPark = class
    Map: TNetMap;
    Undo: TStringList;
    FileName, Sel: string;
    Zoom, PanX, PanY: Double;
    destructor Destroy; override;
  end;

const
  PARK_MAP = 'mapview';  {noi18n}

destructor TMapPark.Destroy;
begin
  Map.Free;
  Undo.Free;
  inherited Destroy;
end;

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
  bar, pb: TPanel;
  x: Integer;
  caps, icons: array of string;
  i: Integer;
  mi: TMenuItem;
  pk: TMapPark;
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
  FFile := MapFile;
  pk := TMapPark(SvcTake(PARK_MAP));
  if pk <> nil then
  begin
    // dựng lại cửa sổ: nhận sơ đồ đang mở từ panel cũ (không đọc lại tệp, giữ hoàn tác & khung nhìn)
    FMap.Free;
    FUndo.Free;
    FMap := pk.Map;
    FUndo := pk.Undo;
    FFile := pk.FileName;
    FSelNode := pk.Sel;
    FZoom := pk.Zoom;
    FPanX := pk.PanX;
    FPanY := pk.PanY;
    FFitDone := True;
    pk.Map := nil;
    pk.Undo := nil;
    pk.Free;
  end
  else
  begin
    if FileExists(FFile) then
      FMap.LoadFromFile(FFile, err);
    FMap.Modified := False;
    Snapshot;
  end;

  // cột trái: danh sách sơ đồ
  FSide := TPanel.Create(Self);
  FSide.Parent := Self;
  FSide.Align := alLeft;
  FSide.Width := S(250);
  FSide.BevelOuter := bvNone;
  FSide.Color := ClrSoft;
  FSide.ParentColor := False;
  with TPanel.Create(Self) do
  begin
    Parent := Self;
    Align := alLeft;
    Left := FSide.Width + 1;
    Width := 1;
    BevelOuter := bvNone;
    Color := ClrLine;
    ParentColor := False;
  end;
  bar := TPanel.Create(Self);
  bar.Parent := FSide;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.ParentColor := True;
  with TLabel.Create(Self) do
  begin
    Parent := bar;
    ShowAccelChar := False;
    Caption := _('Sơ đồ đã lưu');
    Font.Name := UIFontHead;
    Font.Style := [fsBold];
    Font.Color := ClrInk;
    SetBounds(S(14), S(15), S(130), S(22));
  end;
  with TTnkButton.Create(Self) do
  begin
    Parent := bar;
    Kind := bkPrimary;
    Icon := 'plus';
    Caption := _('Mới');
    Height := S(32);
    FitWidth;
    SetBounds(FSide.Width - S(12) - Width, S(9), Width, S(32));
    Hint := _('Sơ đồ mới: trống, từ lần quét hoặc từ mẫu');
    ShowHint := True;
    OnClick := @NewClick;
  end;
  FList := TListBox.Create(Self);
  FList.Parent := FSide;
  FList.Align := alClient;
  FList.BorderStyle := bsNone;
  FList.Color := ClrSoft;
  FList.Style := lbOwnerDrawFixed;
  FList.ItemHeight := S(54);
  FList.OnDrawItem := @ListDraw;
  FList.OnClick := @ListClick;
  FList.OnMouseUp := @ListMouseUp;
  ListMenu := MkMenu([_('Đổi tên…'), _('Nhân bản'), _('Mở thư mục sơ đồ'), '-', _('Xóa sơ đồ')],
    ['pencil', 'copy', 'folder-open', '', 'trash-2'], nil);
  ListMenu.Items[0].OnClick := @LRename;
  ListMenu.Items[1].OnClick := @LDuplicate;
  ListMenu.Items[2].OnClick := @LFolder;
  ListMenu.Items[4].OnClick := @LDelete;

  FBody := TPanel.Create(Self);
  FBody.Parent := Self;
  FBody.Align := alClient;
  FBody.BevelOuter := bvNone;
  FBody.Color := clWhite;
  FBody.ParentColor := False;

  bar := TPanel.Create(Self);
  bar.Parent := FBody;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  x := S(14);
  Btn(_('Cập nhật từ lần quét'), 'refresh-cw', bkPrimary, @UpdateClick);
  Btn(_('Vẽ lại theo cấu trúc mạng (Internet → router → VPN → mạng con → thiết bị)'), 'route', bkLight,
    @RebuildClick, True);
  Btn(_('Cấu trúc mạng – tình huống nhận ra, loại mạng, router, vai trò thiết bị'), 'network', bkLight,
    @StructClick, True);
  Btn(_('Thêm thiết bị'), 'plus', bkLight, @AddClick);
  BtnLink := Btn(_('Nối dây'), 'cable', bkLight, @LinkClick);
  Btn(_('Xóa'), 'trash-2', bkLight, @DelClick, True);
  Btn(_('Tự sắp xếp'), 'layout-grid', bkLight, @LayoutClick, True);
  Btn(_('Thu nhỏ'), 'zoom-out', bkLight, @ZoomOutClick, True);
  Btn(_('Phóng to'), 'zoom-in', bkLight, @ZoomInClick, True);
  Btn(_('Vừa khung'), 'maximize', bkLight, @FitClick, True);
  Btn(_('Xuất'), 'download', bkLight, @ExportClick);
  Btn(_('Nhập JSON'), 'upload', bkLight, @ImportClick, True);
  // ô tự cập nhật ở đáy cột trái (thanh công cụ đủ chỗ ở 1280px)
  pb := TPanel.Create(Self);
  pb.Parent := FSide;
  pb.Align := alBottom;
  pb.Height := S(44);
  pb.BevelOuter := bvNone;
  pb.ParentColor := True;
  XAuto := TCheckBox.Create(Self);
  XAuto.Parent := pb;
  XAuto.Caption := _('Tự cập nhật khi quét');
  XAuto.Hint := _('Mỗi lần quét xong, thêm thiết bị mới vào sơ đồ đang mở');
  XAuto.ShowHint := True;
  XAuto.Checked := not FileExists(AutoPath);
  XAuto.SetBounds(S(14), S(10), FSide.Width - S(24), S(24));
  XAuto.OnChange := @XAutoChange;

  LblHint := TLabel.Create(Self);
  LblHint.Parent := FBody;
  LblHint.Align := alBottom;
  LblHint.BorderSpacing.Around := S(6);
  LblHint.ShowAccelChar := False;
  LblHint.Font.Color := ClrMuted;
  LblHint.Font.Size := FS(9);

  FCanvas := TMapCanvas.Create(Self);
  FCanvas.FOwnerPanel := Self;
  FCanvas.Parent := FBody;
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
    _('Xóa (Delete)'), _('In nhãn…')], ['pencil', 'cable', 'globe', '', 'trash-2', 'tag'], nil);
  NodeMenu.Items[5].OnClick := @MLabels;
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
  RefreshList;
end;

destructor TMapPanel.Destroy;
var
  pk: TMapPark;
begin
  if FMap <> nil then
    try
      SaveNow;
    except
    end;
  if SvcRebuilding and (FMap <> nil) then
  begin
    pk := TMapPark.Create;
    pk.Map := FMap;
    pk.Undo := FUndo;
    pk.FileName := FFile;
    pk.Sel := FSelNode;
    pk.Zoom := FZoom;
    pk.PanX := FPanX;
    pk.PanY := FPanY;
    FMap := nil;
    FUndo := nil;
    SvcPark(PARK_MAP, pk);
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
  try
    SaveNow;
    RefreshList;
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

procedure TMapPanel.ScanDone(const Devs: TDeviceArray; const Routes: TScanRoutes);
var
  n: Integer;
  fresh: Boolean;
begin
  if not XAuto.Checked or (Length(Devs) = 0) then
    Exit;
  fresh := FMap.Count = 0;
  n := FMap.MergeScan(Devs, CurrentDnsServers, Routes);
  if WireSwitches > 0 then
    n := Max(n, 1);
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
    n := FMap.MergeScan(devs, CurrentDnsServers, CurRoutes);
    WireSwitches;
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

function TMapPanel.WireSwitches: Integer;
begin
  Result := 0;
  if (SwBook = nil) or (SwitchesForMap(SwBook) = 0) then
    Exit;
  Result := ApplyPortsToMap(FMap, SwBook, IfThen(ProAllowed(pfSwitchAll), 0, 1));
end;

function TMapPanel.ApplySwitchPorts(Book: TSwitchBook): Integer;
begin
  if FUndo.Count = 0 then
    Snapshot;
  Result := ApplyPortsToMap(FMap, Book, IfThen(ProAllowed(pfSwitchAll), 0, 1));
  Changed(True);
  if Result > 0 then
    Fit;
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

{ lưu vai trò thiết bị vào thiết lập cấu trúc mạng (networks.json) – chỉ khi IP hợp lệ }
procedure TMapPanel.SaveRole(const Ip, Role: string);
var
  a: TIPv4;
begin
  if not StrToIp(Ip, a) or (NetPlan.RoleOf(Ip) = IfThen(Role = 'auto', '', Role)) then   {noi18n}
    Exit;
  NetPlan.SetRole(Ip, Role);
  NetPlan.Save;
  AuditLog('net-structure', Format('role %s = %s', [Ip, Role]));   {noi18n}
end;

procedure TMapPanel.AddNodeAt(const Typ: string; WX, WY: Double; Ask: Boolean);
var
  nd: TMapNode;
  lb, tp, ip, nt, rl: string;
begin
  lb := TypeName(Typ);
  tp := Typ;
  ip := '';
  nt := '';
  rl := '';
  if Ask and not EditMapNode(Self, lb, tp, ip, nt, rl) then
    Exit;
  SaveRole(ip, rl);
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
  lb, tp, ip, nt, rl: string;
begin
  lb := Nd.Lbl;
  tp := Nd.Typ;
  ip := Nd.Ip;
  nt := Nd.Note;
  rl := NetPlan.RoleOf(ip);
  if not EditMapNode(Self, lb, tp, ip, nt, rl) then
    Exit;
  SaveRole(ip, rl);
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

function TMapPanel.CurRoutes: TScanRoutes;
begin
  Result := nil;
  if Assigned(GetRoutes) then
    Result := GetRoutes();
end;

procedure TMapPanel.RebuildClick(Sender: TObject);
var
  devs: TDeviceArray;
  routes: TScanRoutes;
  tg: string;
  i: Integer;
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
    routes := CurRoutes;
    if MessageDlg(_('Vẽ lại sơ đồ theo cấu trúc mạng'),
      IfThen(Length(routes) > 0,
        _('Nối lại dây theo đường đi đã dò lúc quét: Internet → router biên → router / cổng VPN → mạng con → thiết bị.'),
        _('Lần quét này chưa dò đường (traceroute) – chỉ nối được Internet → gateway → thiết bị. Bật "Dò đường" ở Cài đặt › Quét rồi quét lại để có router / VPN / mạng con.'))
      + LineEnding + LineEnding +
      _('Dây giữa các thiết bị quét được sẽ vẽ lại và xếp lại vị trí; tên, ghi chú và nút / dây bạn tự thêm vẫn giữ. Hoàn tác bằng Ctrl+Z.'),
      mtConfirmation, [mbOK, mbCancel], 0) <> mrOK then
      Exit;
    if FUndo.Count = 0 then
      Snapshot;
    FMap.MergeScan(devs, CurrentDnsServers, routes, True);
    WireSwitches;
    Changed(True);
    Fit;
  finally
    for i := 0 to High(devs) do
      devs[i].Free;
  end;
end;

procedure TMapPanel.StructClick(Sender: TObject);
var
  devs: TDeviceArray;
  routes: TScanRoutes;
  tg: string;
  i: Integer;
begin
  devs := nil;
  if Assigned(GetDevs) then
    devs := GetDevs(tg);
  try
    routes := CurRoutes;
    if not ShowNetStructure(Self, devs, routes, FMap) then
      Exit;
    if Length(devs) = 0 then
      Exit;
    if FUndo.Count = 0 then
      Snapshot;
    FMap.MergeScan(devs, CurrentDnsServers, routes, True);
    WireSwitches;
    Changed(True);
    Fit;
  finally
    for i := 0 to High(devs) do
      devs[i].Free;
  end;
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

{ ---------- hộp "Sơ đồ mới": trống · từ lần quét · mẫu (ảnh xem trước) ---------- }

type
  TTplCard = class(TCustomControl)
  public
    TplId, Title, Desc, Badge: string;
    Level: Integer;
    Map: TNetMap;          // nil = thẻ không có ảnh (trống / từ lần quét)
    IconName: string;
    Selected, Hot: Boolean;
    destructor Destroy; override;
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
  end;

  TNewMapForm = class(TForm)
  public
    Cards: array of TTplCard;
    Sel: Integer;
    EName: TEdit;
    NameTouched, Setting: Boolean;
    procedure CardClick(Sender: TObject);
    procedure CardDbl(Sender: TObject);
    procedure NameChange(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure Pick(I: Integer);
  end;

destructor TTplCard.Destroy;
begin
  Map.Free;
  inherited Destroy;
end;

procedure TTplCard.MouseEnter;
begin
  inherited MouseEnter;
  Hot := True;
  Invalidate;
end;

procedure TTplCard.MouseLeave;
begin
  inherited MouseLeave;
  Hot := False;
  Invalidate;
end;

procedure TTplCard.Paint;
var
  r, tr: TRect;
  th, y, bw, lh, nl: Integer;
  c: TColor;
  ts: TTextStyle;
begin
  Canvas.Brush.Color := Parent.Color;
  Canvas.FillRect(ClientRect);
  r := Rect(1, 1, Width - 1, Height - 1);
  Canvas.Brush.Color := clWhite;
  if Selected then
  begin
    Canvas.Pen.Color := ClrPrimary;
    Canvas.Pen.Width := 2;
  end
  else
  begin
    Canvas.Pen.Color := IfThen(Hot, ClrMuted, ClrLine);
    Canvas.Pen.Width := 1;
  end;
  Canvas.RoundRect(r, S(12), S(12));
  Canvas.Pen.Width := 1;
  th := S(118);
  tr := Rect(S(8), S(8), Width - S(8), S(8) + th);
  Canvas.Brush.Color := HexToColor('#F8FAFC');
  Canvas.Pen.Color := HexToColor('#F1F5F9');
  Canvas.RoundRect(tr, S(8), S(8));
  if Map <> nil then
    DrawMapThumb(Canvas, Map, tr.Left + S(4), tr.Top + S(4), tr.Width - S(8), tr.Height - S(8))
  else
    DrawIcon(Canvas, IconName, 'D', (tr.Left + tr.Right) div 2 - S(20), (tr.Top + tr.Bottom) div 2 - S(20), 40);
  Canvas.Brush.Style := bsClear;
  y := tr.Bottom + S(8);
  ts := Canvas.TextStyle;
  ts.Wordbreak := True;
  ts.SingleLine := False;
  ts.Clipping := True;
  Canvas.Font.Name := UIFontHead;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Size := FS(9);
  Canvas.Font.Color := ClrInk;
  lh := Canvas.TextHeight('ÁgQ');   {noi18n}
  nl := IfThen(Canvas.TextWidth(Title) > Width - S(24), 2, 1);
  r := Rect(S(12), y, Width - S(12), y + nl * lh + S(2));
  Canvas.TextRect(r, r.Left, r.Top, Title, ts);
  Canvas.Font.Name := UIFontBody;
  Canvas.Font.Style := [];
  Canvas.Font.Size := FS(8);
  Canvas.Font.Color := ClrMuted;
  r := Rect(S(12), y + nl * lh + S(4), Width - S(12), Height - S(8));
  Canvas.TextRect(r, r.Left, r.Top, Desc, ts);
  if Badge <> '' then
  begin
    Canvas.Font.Name := UIFontHead;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Size := FS(7);
    bw := Canvas.TextWidth(Badge) + S(14);
    case Level of
      1: c := HexToColor('#3E8C66');
      2: c := HexToColor('#D97706');
      3: c := HexToColor('#DC2626');
    else
      c := ClrMuted;
    end;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := c;
    Canvas.Pen.Color := c;
    Canvas.RoundRect(Width - S(14) - bw, S(14), Width - S(14), S(14) + S(20), S(10), S(10));
    Canvas.Font.Color := clWhite;
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(Width - S(14) - bw + S(7), S(14) + (S(20) - Canvas.TextHeight('Ag')) div 2, Badge);
  end;
  Canvas.Brush.Style := bsSolid;
end;

procedure TNewMapForm.Pick(I: Integer);
var
  k: Integer;
begin
  Sel := I;
  for k := 0 to High(Cards) do
  begin
    Cards[k].Selected := k = I;
    Cards[k].Invalidate;
  end;
  if not NameTouched then
  begin
    Setting := True;
    EName.Text := Cards[I].Title;
    Setting := False;
  end;
end;

procedure TNewMapForm.CardClick(Sender: TObject);
var
  k: Integer;
begin
  for k := 0 to High(Cards) do
    if Cards[k] = Sender then
      Pick(k);
end;

procedure TNewMapForm.CardDbl(Sender: TObject);
begin
  CardClick(Sender);
  OkClick(nil);
end;

procedure TNewMapForm.NameChange(Sender: TObject);
begin
  if not Setting then
    NameTouched := True;
end;

procedure TNewMapForm.OkClick(Sender: TObject);
begin
  if Sel >= 0 then
    ModalResult := mrOk;
end;

procedure TNewMapForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ Kind: '' trống · '@scan' từ lần quét · id mẫu }
function ShowNewMapDialog(AOwner: TComponent; HasScan: Boolean; out Kind, Title: string): Boolean;
var
  f: TNewMapForm;
  hd: TTnkHeader;
  ft: TPanel;
  sb: TScrollBox;
  b: TTnkButton;
  np: TPanel;
  lb: TLabel;
  w, cw, ch, cols, i, n, x, y: Integer;

  function Add(const AId, ATitle, ADesc, AIcon: string; ALevel: Integer; WithMap: Boolean): TTplCard;
  begin
    Result := TTplCard.Create(f);
    Result.Parent := sb;
    Result.TplId := AId;
    Result.Title := ATitle;
    Result.Desc := ADesc;
    Result.IconName := AIcon;
    Result.Level := ALevel;
    if ALevel > 0 then
      Result.Badge := LevelName(ALevel);
    if WithMap then
    begin
      Result.Map := TNetMap.Create;
      BuildTemplate(AId, Result.Map);
    end;
    Result.OnClick := @f.CardClick;
    Result.OnDblClick := @f.CardDbl;
    SetLength(f.Cards, Length(f.Cards) + 1);
    f.Cards[High(f.Cards)] := Result;
  end;

begin
  Kind := '';
  Title := '';
  f := TNewMapForm.CreateNew(AOwner, 1);
  try
    f.Caption := _('Sơ đồ mới');
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    cols := 3;
    cw := S(272);
    ch := S(232);
    w := cols * cw + (cols + 1) * S(14) + S(20);
    f.ClientWidth := w;
    hd := TTnkHeader.Create(f);
    hd.Parent := f;
    hd.Align := alTop;
    hd.Height := S(60);
    hd.SubTitle := _('Sơ đồ mới');
    ft := MakeFooter(f, w);
    b := TTnkButton.Create(f);
    b.Parent := ft;
    b.Caption := _('Hủy');
    b.Kind := bkLight;
    b.Height := S(36);
    b.FitWidth;
    b.SetBounds(S(24), S(12), b.Width, S(36));
    b.OnClick := @f.CancelClick;
    b := TTnkButton.Create(f);
    b.Parent := ft;
    b.Kind := bkPrimary;
    b.Upper := True;
    b.Icon := 'plus';
    b.Caption := _('Tạo sơ đồ');
    b.Height := S(36);
    b.FitWidth;
    b.SetBounds(w - S(24) - Max(S(140), b.Width), S(12), Max(S(140), b.Width), S(36));
    b.Tag := 1;
    b.OnClick := @f.OkClick;
    // tên sơ đồ
    np := TPanel.Create(f);
    np.Parent := f;
    np.Align := alTop;
    np.Top := hd.Height;
    np.Height := S(52);
    np.BevelOuter := bvNone;
    np.Color := clWhite;
    np.ParentColor := False;
    lb := TLabel.Create(f);
    lb.Parent := np;
    lb.ShowAccelChar := False;
    lb.Caption := _('Tên sơ đồ');
    lb.Font.Color := ClrText;
    lb.SetBounds(S(24), S(17), S(110), S(22));
    f.EName := TEdit.Create(f);
    f.EName.Parent := np;
    f.EName.SetBounds(S(140), S(12), w - S(164), S(28));
    f.EName.OnChange := @f.NameChange;
    sb := TScrollBox.Create(f);
    sb.Parent := f;
    sb.Align := alClient;
    sb.BorderStyle := bsNone;
    sb.Color := ClrSoft;
    sb.HorzScrollBar.Visible := False;
    sb.VertScrollBar.Tracking := True;
    sb.VertScrollBar.Increment := S(40);
    Add('', _('Sơ đồ trống'), _('Tự vẽ từ đầu: thêm thiết bị, kéo thả, nối dây.'), 'file-text', 0, False);
    if HasScan then
      Add('@scan', _('Từ lần quét gần nhất'), _('Tự dựng Internet → router → thiết bị theo kết quả quét, rồi chỉnh tiếp.'),
        'radar', 0, False);
    for i := 0 to High(MAP_TEMPLATES) do
      Add(MAP_TEMPLATES[i].Id, TemplateName(MAP_TEMPLATES[i].Id), TemplateDesc(MAP_TEMPLATES[i].Id), '',
        MAP_TEMPLATES[i].Level, True);
    n := Length(f.Cards);
    for i := 0 to n - 1 do
    begin
      x := S(14) + (i mod cols) * (cw + S(14));
      y := S(14) + (i div cols) * (ch + S(14));
      f.Cards[i].SetBounds(x, y, cw, ch);
    end;
    f.ClientHeight := Min(S(60) + S(52) + ((n + cols - 1) div cols) * (ch + S(14)) + S(14) + ft.Height,
      Screen.WorkAreaHeight * 85 div 100 - S(40));
    f.Pick(IfThen(HasScan, 1, 0));
    Result := f.ShowModal = mrOk;
    if Result then
    begin
      Kind := f.Cards[f.Sel].TplId;
      Title := Trim(f.EName.Text);
      if Title = '' then
        Title := f.Cards[f.Sel].Title;
    end;
  finally
    f.Free;
  end;
end;

{ ---------- nhiều sơ đồ ---------- }

function CanSave: Boolean;
begin
  // dữ liệu mẫu chỉ lưu khi chạy với thư mục dữ liệu riêng (TNK_DATA) – không ghi đè sơ đồ thật
  Result := (GetEnvironmentVariable('TNK_DEMO') = '') or (GetEnvironmentVariable('TNK_DATA') <> '');
end;

procedure TMapPanel.SaveNow;
begin
  if FMap.Modified and CanSave then
  begin
    ForceDirectories(ExtractFilePath(FFile));
    FMap.SaveToFile(FFile);
  end;
end;

procedure TMapPanel.RefreshList;
var
  i, cur: Integer;
  found: Boolean;
  inf: TMapInfo;
begin
  FMaps := ListMaps;
  found := False;
  for i := 0 to High(FMaps) do
    if SameFileName(FMaps[i].FileName, FFile) then
    begin
      found := True;
      FMaps[i].Title := FMap.Title;
      FMaps[i].Nodes := FMap.Count;
    end;
  if not found then
  begin
    // sơ đồ đang mở chưa lưu (trống / dữ liệu mẫu) – vẫn hiện ở đầu danh sách
    inf := Default(TMapInfo);
    inf.FileName := FFile;
    inf.Title := FMap.Title;
    inf.Nodes := FMap.Count;
    inf.When := Now;
    Insert(inf, FMaps, 0);
  end;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    cur := -1;
    for i := 0 to High(FMaps) do
    begin
      FList.Items.Add(FMaps[i].Title);
      if SameFileName(FMaps[i].FileName, FFile) then
        cur := i;
    end;
    FList.ItemIndex := cur;
  finally
    FList.Items.EndUpdate;
  end;
end;

function MapTitleOr(const T: string): string;
begin
  Result := T;
  if Result = '' then
    Result := _('Sơ đồ mạng');
end;

procedure TMapPanel.ListDraw(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  cv: TCanvas;
  cur: Boolean;
  r: TRect;
  sub: string;
begin
  cv := FList.Canvas;
  cur := (Index <= High(FMaps)) and SameFileName(FMaps[Index].FileName, FFile);
  if cur then
    cv.Brush.Color := clWhite
  else if odSelected in State then
    cv.Brush.Color := HexToColor('#E2E8F0')
  else
    cv.Brush.Color := ClrSoft;
  cv.FillRect(ARect);
  if cur then
  begin
    cv.Brush.Color := ClrPrimary;
    cv.FillRect(Rect(ARect.Left, ARect.Top + S(6), ARect.Left + S(3), ARect.Bottom - S(6)));
  end;
  if Index > High(FMaps) then
    Exit;
  DrawIcon(cv, 'network', 'D', ARect.Left + S(14), ARect.Top + (ARect.Height - S(20)) div 2, 20);
  cv.Brush.Style := bsClear;
  r := Rect(ARect.Left + S(44), ARect.Top + S(8), ARect.Right - S(8), ARect.Top + S(28));
  cv.Font.Name := UIFontHead;
  cv.Font.Style := [fsBold];
  cv.Font.Size := FS(9);
  cv.Font.Color := IfThen(cur, ClrPrimary, ClrInk);
  cv.TextRect(r, r.Left, r.Top, MapTitleOr(FMaps[Index].Title));
  cv.Font.Name := UIFontBody;
  cv.Font.Style := [];
  cv.Font.Size := FS(8);
  cv.Font.Color := ClrMuted;
  sub := Format(_('%d thiết bị'), [FMaps[Index].Nodes]);
  if FMaps[Index].When > 0 then
    sub := sub + ' · ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', FMaps[Index].When);
  r := Rect(ARect.Left + S(44), ARect.Top + S(29), ARect.Right - S(8), ARect.Bottom - S(4));
  cv.TextRect(r, r.Left, r.Top, sub);
  cv.Brush.Style := bsSolid;
end;

procedure TMapPanel.LoadMapFile(const FN: string);
var
  err: string;
begin
  FMap.Clear;
  if FileExists(FN) then
    FMap.LoadFromFile(FN, err);
  FMap.Modified := False;
  FFile := FN;
  SetCurrentMap(FN);
  FUndo.Clear;
  Snapshot;
  FSelNode := '';
  FSelLink := -1;
  SetLinkMode(False);
  Reload;
  Fit;
end;

procedure TMapPanel.OpenMap(const FN: string);
begin
  if SameFileName(FN, FFile) then
    Exit;
  FSaveTimer.Enabled := False;
  SaveNow;
  LoadMapFile(FN);
  RefreshList;
  if Assigned(OnStatus) then
    OnStatus(Format(_('Đã mở sơ đồ: %s'), [MapTitleOr(FMap.Title)]));
end;

procedure TMapPanel.ListClick(Sender: TObject);
begin
  if (FList.ItemIndex >= 0) and (FList.ItemIndex <= High(FMaps)) then
    OpenMap(FMaps[FList.ItemIndex].FileName);
end;

procedure TMapPanel.ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  pt: TPoint;
begin
  if Button <> mbRight then
    Exit;
  i := FList.ItemAtPos(Point(X, Y), True);
  if (i < 0) or (i > High(FMaps)) then
    Exit;
  OpenMap(FMaps[i].FileName);
  pt := FList.ClientToScreen(Point(X, Y));
  ListMenu.PopUp(pt.X, pt.Y);
end;

procedure TMapPanel.StartNew(const Title: string);
begin
  FSaveTimer.Enabled := False;
  SaveNow;
  FFile := NewMapFile;
  SetCurrentMap(FFile);
  FMap.Clear;
  FMap.Title := UniqueMapTitle(Title);
  FUndo.Clear;
  Snapshot;
  FSelNode := '';
  FSelLink := -1;
  SetLinkMode(False);
end;

procedure TMapPanel.NewClick(Sender: TObject);
var
  kind, title, tg: string;
  devs: TDeviceArray;
  i: Integer;
begin
  devs := nil;
  if Assigned(GetDevs) then
    devs := GetDevs(tg);
  try
    if not ShowNewMapDialog(GetParentForm(Self), Length(devs) > 0, kind, title) then
      Exit;
    StartNew(title);
    if kind = '@scan' then
      FMap.MergeScan(devs, CurrentDnsServers, CurRoutes)
    else if kind <> '' then
    begin
      BuildTemplate(kind, FMap);
      FMap.Title := UniqueMapTitle(title);
    end;
    FMap.Modified := True;
    SaveNow;
    Reload;
    Fit;
    RefreshList;
    UpdateHint;
    if Assigned(OnStatus) then
      OnStatus(Format(_('Đã tạo sơ đồ: %s'), [FMap.Title]));
  finally
    for i := 0 to High(devs) do
      devs[i].Free;
  end;
end;

procedure TMapPanel.ImportClick(Sender: TObject);
var
  dlg: TOpenDialog;
  m: TNetMap;
  err, t: string;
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
      // nhập thành sơ đồ mới trong danh sách (không ghi đè sơ đồ đang mở)
      t := m.Title;
      if t = '' then
        t := ChangeFileExt(ExtractFileName(dlg.FileName), '');
      StartNew(t);
      t := FMap.Title;
      FMap.FromJson(m.ToJson, err);
      FMap.Title := t;
    finally
      m.Free;
    end;
    FMap.Modified := True;
    SaveNow;
    Reload;
    Fit;
    RefreshList;
  finally
    dlg.Free;
  end;
end;

procedure TMapPanel.LRename(Sender: TObject);
var
  t: string;
begin
  t := MapTitleOr(FMap.Title);
  if not InputQuery(_('Đổi tên sơ đồ'), _('Tên sơ đồ'), t) then
    Exit;
  t := Copy(Trim(t), 1, 120);
  if (t = '') or (t = FMap.Title) then
    Exit;
  FMap.Title := t;
  Changed(False);
  SaveNow;
  RefreshList;
end;

procedure TMapPanel.LDuplicate(Sender: TObject);
var
  js, t, err: string;
begin
  js := FMap.ToJson;
  t := MapTitleOr(FMap.Title) + ' – ' + _('bản sao');
  StartNew(t);
  t := FMap.Title;
  FMap.FromJson(js, err);
  FMap.Title := t;
  FMap.Modified := True;
  SaveNow;
  Reload;
  Fit;
  RefreshList;
end;

procedure TMapPanel.LDelete(Sender: TObject);
var
  l: TMapInfoArray;
  i: Integer;
  nxt: string;
begin
  if MessageDlg(Format(_('Xóa sơ đồ "%s"? Không hoàn tác được.'), [MapTitleOr(FMap.Title)]), mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FSaveTimer.Enabled := False;
  if FileExists(FFile) then
    DeleteFile(FFile);
  l := ListMaps;
  nxt := '';
  for i := 0 to High(l) do
    if not SameFileName(l[i].FileName, FFile) then
    begin
      nxt := l[i].FileName;
      Break;
    end;
  if nxt = '' then
  begin
    // không còn sơ đồ nào → sơ đồ trống mới
    StartNew(_('Sơ đồ mạng'));
    Reload;
  end
  else
    LoadMapFile(nxt);
  RefreshList;
end;

procedure TMapPanel.LFolder(Sender: TObject);
begin
  ForceDirectories(MapsDir);
  OpenDocument(MapsDir);
end;

procedure TMapPanel.DemoList;
var
  m: TNetMap;
  ids: array[0..2] of string = ('branch', 'camera', 'home');   {noi18n}
  i: Integer;
begin
  if GetEnvironmentVariable('TNK_DATA') = '' then
    Exit;
  m := TNetMap.Create;
  try
    for i := 0 to High(ids) do
    begin
      BuildTemplate(ids[i], m);
      m.SaveToFile(NewMapFile);
    end;
  finally
    m.Free;
  end;
  FMap.Title := _('Văn phòng chính');
  FMap.Modified := True;
  SaveNow;
  RefreshList;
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

{ nhãn cho mọi thiết bị trên sơ đồ (bỏ Internet / mạng con), chọn sẵn thiết bị đang chọn }
procedure TMapPanel.MLabels(Sender: TObject);
var
  ld: TLabelDevs;
  ck: array of Boolean;
  i, n: Integer;
  nd: TMapNode;
  msg: string;
begin
  ld := nil;
  ck := nil;
  n := 0;
  for i := 0 to FMap.Count - 1 do
  begin
    nd := FMap.Nodes[i];
    if (nd.Typ = 'internet') or (nd.Typ = 'subnet') or ((nd.Ip = '') and (nd.Mac = '')) then  {noi18n}
      Continue;
    SetLength(ld, n + 1);
    SetLength(ck, n + 1);
    ld[n] := Default(TLabelDev);
    ld[n].Name := IfThen(nd.Lbl <> '', nd.Lbl, nd.Ip);
    ld[n].Ip := nd.Ip;
    ld[n].Mac := nd.Mac;
    ld[n].Vendor := nd.Vendor;
    ld[n].Location := SwPortOf(nd.Mac);
    ck[n] := nd.Id = FSelNode;
    Inc(n);
  end;
  if ShowLabelsDialog(Self, ld, ck, lkDevice, msg) and Assigned(OnStatus) then
    OnStatus(msg);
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
