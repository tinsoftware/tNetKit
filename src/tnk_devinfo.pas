{ tNetKit – khung "Chi tiết thiết bị" bên phải thẻ Quét mạng: mọi điều biết về thiết bị đang chọn (trạng thái, hệ điều hành
  ước đoán, IP / MAC / nhà sản xuất, NetBIOS, người dùng, vai trò, dữ liệu trong kho thiết bị) + dịch vụ trên cổng mở và
  thư mục chia sẻ – nhấp đúp để mở. Dùng chung DevServiceRows cho dòng con (mở rộng) trong bảng kết quả. }
unit tnk_devinfo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Clipbrd, Math, StrUtils,
  tnk_types, tnk_ui, tnk_scan, tnk_model;

type
  { một dịch vụ / thư mục chia sẻ của thiết bị: nhãn · chi tiết · thao tác khi mở
    (Act: 'url:<địa chỉ>' · 'rdp' · 'ssh' · 'smb:<tên chia sẻ>' ('smb:' = cả máy) · '' không mở được) }
  TDevService = record
    Lbl, Detail, Act: string;
  end;
  TDevServices = array of TDevService;

  TDevActionProc = procedure(D: TDevice; const Act: string) of object;

  TDevInfoPanel = class(TPanel)
  private
    Lbl: TLabel;
    BtnCopy, BtnClose: TTnkButton;
    Lv: TListView;
    FDev: TDevice;          // bản sao của thiết bị đang xem
    FActs: TStringList;     // thao tác theo chỉ số dòng
    procedure CopyClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure LvDbl(Sender: TObject);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
  public
    OnClose: TNotifyEvent;
    OnAction: TDevActionProc;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    { D = nil: trống. NetName: mạng chứa thiết bị khi quét nhiều dải ('' = không hiện) }
    procedure ShowDevice(D: TDevice; const NetName: string);
    function AsText: string;
  end;

{ dịch vụ (cổng mở, kèm dòng chào) + thư mục chia sẻ của thiết bị }
function DevServiceRows(D: TDevice): TDevServices;

implementation

uses
  tnk_i18n, tnk_ports, tnk_panels, tnk_swports, tnk_cve;

const
  ROW_SECTION = 1;
  ROW_ACT = 2;

function DevServiceRows(D: TDevice): TDevServices;
var
  i: Integer;
  p: Word;
  https: Boolean;
  r: TDevService;
begin
  Result := nil;
  if D = nil then
    Exit;
  for i := 0 to High(D.Ports) do
  begin
    p := D.Ports[i].Port;
    r.Lbl := ServiceName(p) + ' (' + IntToStr(p) + ')';
    r.Detail := Trim(D.Ports[i].Banner);
    if r.Detail = '' then
      r.Detail := ServiceDesc(p);
    r.Act := '';
    if IsWebPort(p, https) then
      r.Act := 'url:' + IfThen(https, 'https://', 'http://') + D.IpText +
        IfThen((p = 80) or (p = 443), '', ':' + IntToStr(p)) + '/'
    else if p = 3389 then
      r.Act := 'rdp'
    else if p = 22 then
      r.Act := 'ssh'
    else if p = 21 then
      r.Act := 'url:ftp://' + D.IpText + '/'
    else if p = 445 then
      r.Act := 'smb:';
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := r;
  end;
  for i := 0 to High(D.Shares) do
  begin
    r.Lbl := '\\' + D.IpText + '\' + D.Shares[i];
    r.Detail := _('Thư mục chia sẻ (SMB)');
    r.Act := 'smb:' + D.Shares[i];
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := r;
  end;
end;

{ TDevInfoPanel }

constructor TDevInfoPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  hd: TPanel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  BevelOuter := bvNone;
  Color := clWhite;
  FActs := TStringList.Create;
  hd := TPanel.Create(Self);
  hd.Parent := Self;
  hd.Align := alTop;
  hd.Height := S(50);
  hd.BevelOuter := bvNone;
  hd.Color := clWhite;
  Lbl := TLabel.Create(Self);
  Lbl.Parent := hd;
  Lbl.ShowAccelChar := False;
  Lbl.Font.Name := UIFontHead;
  Lbl.Font.Size := FS(11);
  Lbl.Font.Style := [fsBold];
  Lbl.Font.Color := ClrInk;
  Lbl.Caption := _('Chi tiết thiết bị');
  Lbl.AutoSize := False;
  Lbl.Anchors := [akLeft, akTop, akRight];
  Lbl.SetBounds(S(12), S(14), hd.ClientWidth - S(100), S(24));
  BtnClose := MkBtn(Self, hd, '', 'x', bkLight, 0, @CloseClick);
  BtnClose.Hint := _('Ẩn khung chi tiết');
  BtnClose.ShowHint := True;
  BtnClose.Width := S(34);
  BtnClose.Anchors := [akTop, akRight];
  BtnClose.Left := hd.ClientWidth - S(40);
  BtnCopy := MkBtn(Self, hd, '', 'copy', bkLight, 0, @CopyClick);
  BtnCopy.Hint := _('Sao chép toàn bộ chi tiết');
  BtnCopy.ShowHint := True;
  BtnCopy.Width := S(34);
  BtnCopy.Anchors := [akTop, akRight];
  BtnCopy.Left := hd.ClientWidth - S(78);
  Lv := MkLv(Self, Self, [_('Mục'), _('Giá trị')], [150, 260]);
  Lv.OnDblClick := @LvDbl;
  Lv.OnCustomDrawItem := @LvDrawItem;
  Lv.OnCustomDrawSubItem := @LvDraw;
  Lv.Hint := _('Nhấp đúp vào dịch vụ / thư mục chia sẻ để mở');
  Lv.ShowHint := True;
  ShowDevice(nil, '');
end;

destructor TDevInfoPanel.Destroy;
begin
  FDev.Free;
  FActs.Free;
  inherited Destroy;
end;

procedure TDevInfoPanel.ShowDevice(D: TDevice; const NetName: string);
var
  k: TKnown;
  sv: TDevServices;
  i: Integer;
  t: string;

  procedure Add(const A, B: string; Tag: Integer = 0; const Act: string = '');
  var
    it: TListItem;
  begin
    it := Lv.Items.Add;
    it.Caption := A;
    it.SubItems.Add(B);
    it.Data := Pointer(PtrInt(Tag));
    FActs.Add(Act);
  end;

  procedure Row(const A, B: string);
  begin
    if Trim(B) <> '' then
      Add(A, B);
  end;

  procedure Section(const A: string);
  begin
    Add(A, '', ROW_SECTION);
  end;

begin
  FreeAndNil(FDev);
  FActs.Clear;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    if D = nil then
    begin
      Lbl.Caption := _('Chi tiết thiết bị');
      Add('', _('Chọn một thiết bị trong bảng để xem chi tiết.'));
      Exit;
    end;
    FDev := D.Clone;
    k := Store.FindKnown(DevKey(D));
    if (k <> nil) and (k.Name <> '') then
      Lbl.Caption := k.Name
    else if D.DisplayName <> '' then
      Lbl.Caption := D.DisplayName
    else
      Lbl.Caption := D.IpText;
    Section(_('Thông tin chung'));
    if D.Alive then
      t := _('Đang bật')
    else
    begin
      // Offline: có trong kho thiết bị, lần quét này không trả lời
      t := 'Offline';  {noi18n}
      if (k <> nil) and (k.LastSeen > 0) then
        t := t + ' · ' + _('lần cuối thấy') + ' ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', k.LastSeen);
    end;
    if D.Method <> '' then
      t := t + ' · ' + D.Method;
    if D.RttMs >= 0 then
      t := t + ' · ' + IntToStr(D.RttMs) + ' ms';
    if D.Ttl > 0 then
      t := t + ' · TTL ' + IntToStr(D.Ttl);   {noi18n}
    Row(_('Trạng thái'), t);
    Row(_('Hệ điều hành (ước đoán)'), D.OsGuess);
    Row(_('Loại thiết bị'), KindName(D.Kind));
    t := '';
    if D.IsSelf then
      t := _('máy này');
    if D.IsGateway then
      t := t + IfThen(t <> '', ' · ') + _('Cổng mặc định (gateway)');
    if D.IsDns then
      t := t + IfThen(t <> '', ' · ') + _('Máy chủ DNS đang dùng');
    Row(_('Vai trò'), t);
    Row(_('Địa chỉ IP'), D.IpText);
    Row(_('Mạng'), NetName);
    Row('MAC', D.Mac);   {noi18n}
    Row(_('Vị trí kết nối'), SwPortOf(D.Mac));
    Row(_('Nhà sản xuất'), D.Vendor);
    Row(_('Tên máy (DNS)'), D.HostName);
    if D.NbName <> '' then
      Row('NetBIOS', IfThen(D.NbGroup <> '', D.NbGroup + '\', '') + D.NbName)   {noi18n}
    else
      Row(_('Nhóm NetBIOS'), D.NbGroup);
    Row(_('Người dùng (NetBIOS)'), D.NbUser);
    if k <> nil then
    begin
      Section(_('Kho thiết bị'));
      Row(_('Tên'), k.Name);
      Row(_('Nhóm'), k.Group);
      Row(_('Ghi chú'), k.Note);
      Row(_('Yêu thích'), IfThen(k.Fav, _('Có'), ''));
      Row(_('Đã duyệt'), IfThen(k.Approved, _('Có'), _('Chưa – thiết bị lạ')));
      if k.FirstSeen > 0 then
        Row(_('Lần đầu thấy'), FormatDateTime('dd/mm/yyyy hh:nn', k.FirstSeen));
      if k.LastSeen > 0 then
        Row(_('Lần cuối thấy'), FormatDateTime('dd/mm/yyyy hh:nn', k.LastSeen));
    end;
    { lỗ hổng đã công bố (Bảo mật › Lỗ hổng đã công bố) – bấm đúp mở trang đó }
    t := CveLineFor(CveShared, DevKey(D), D.IpText);
    Section(_('Lỗ hổng đã công bố'));
    if t <> '' then
      Add(_('CVE / KEV'), t, ROW_ACT, 'cve')  {noi18n}
    else
      Add(_('Chưa đối chiếu'), _('Khai báo hãng / model / firmware để tra CVE'), ROW_ACT, 'cve');
    sv := DevServiceRows(D);
    if Length(sv) > 0 then
    begin
      Section(Format(_('Dịch vụ & chia sẻ (%d)'), [Length(sv)]));
      for i := 0 to High(sv) do
        Add(sv[i].Lbl, sv[i].Detail, IfThen(sv[i].Act <> '', ROW_ACT, 0), sv[i].Act);
    end
    else if D.PortsScanned then
    begin
      Section(_('Dịch vụ & chia sẻ'));
      Add(_('Không thấy cổng mở trong bộ cổng đã quét.'), '');
    end;
  finally
    Lv.Items.EndUpdate;
  end;
end;

function TDevInfoPanel.AsText: string;
var
  i: Integer;
  it: TListItem;
begin
  Result := Lbl.Caption + LineEnding;
  for i := 0 to Lv.Items.Count - 1 do
  begin
    it := Lv.Items[i];
    if PtrUInt(it.Data) = ROW_SECTION then
      Result := Result + LineEnding + '## ' + it.Caption + LineEnding
    else if it.SubItems.Count > 0 then
      Result := Result + it.Caption + ': ' + it.SubItems[0] + LineEnding
    else
      Result := Result + it.Caption + LineEnding;
  end;
end;

procedure TDevInfoPanel.CopyClick(Sender: TObject);
begin
  if FDev = nil then
    Exit;
  Clipboard.AsText := AsText;
  if Assigned(OnStatus) then
    OnStatus(_('Đã sao chép chi tiết thiết bị.'));
end;

procedure TDevInfoPanel.CloseClick(Sender: TObject);
begin
  if Assigned(OnClose) then
    OnClose(Self);
end;

procedure TDevInfoPanel.LvDbl(Sender: TObject);
var
  i: Integer;
begin
  if (FDev = nil) or (Lv.Selected = nil) then
    Exit;
  i := Lv.Selected.Index;
  if (i < FActs.Count) and (FActs[i] <> '') and Assigned(OnAction) then
    OnAction(FDev, FActs[i]);
end;

procedure TDevInfoPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrInk;
  case PtrUInt(Item.Data) of
    ROW_SECTION:
      begin
        Sender.Canvas.Font.Style := [fsBold];
        Sender.Canvas.Font.Color := ClrPrimary;
      end;
    ROW_ACT:
      if SubItem = 0 then
        Sender.Canvas.Font.Color := ClrPrimary;
  end;
end;

procedure TDevInfoPanel.LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  LvDraw(Sender, Item, 0, State, DefaultDraw);
end;

end.
