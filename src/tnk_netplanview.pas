{ tNetKit – hộp "Cấu trúc mạng" (thẻ Sơ đồ mạng): xem tình huống tNetKit nhận ra từ lần quét (bằng chứng + cách xử lý),
  danh sách mạng (loại, router, đi qua, độ tin cậy) và vai trò thiết bị; sửa thiết lập (networks.json – tnk_netplan) rồi
  LƯU & VẼ LẠI. Theo mẫu tGKIT: thanh đầu · nội dung cuộn · chân cố định. }
unit tnk_netplanview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, tnk_scan, tnk_netmap;

{ True = đã lưu thiết lập (người gọi vẽ lại sơ đồ). Map: để lấy tên thiết bị theo IP (có thể nil) }
function ShowNetStructure(AOwner: TComponent; const Devs: TDeviceArray; const Routes: TScanRoutes;
  Map: TNetMap): Boolean;

implementation

uses
  Math, StrUtils, tnk_ui, tnk_field, tnk_combo, tnk_dialogs, tnk_i18n, tnk_net, tnk_model, tnk_netplan;

type
  TPlanForm = class(TForm)
  public
    Plan: TNetPlan;
    Devs: TDeviceArray;
    Routes: TScanRoutes;
    Map: TNetMap;
    LvNet, LvRole: TListView;
    LEvid: TLabel;
    Evid: TStringList;
    ECidr, EName, ERouter, EVia, ERoleIp: TEdit;
    CKind, CRole: TTnkCombo;
    procedure Fill;
    function NameOf(const Ip: string): string;
    procedure NetSel(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure RoleSel(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure NetApply(Sender: TObject);
    procedure NetReset(Sender: TObject);
    procedure NetNew(Sender: TObject);
    procedure RoleApply(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  end;

function TPlanForm.NameOf(const Ip: string): string;
var
  nd: TMapNode;
  i: Integer;
begin
  Result := '';
  if Map <> nil then
  begin
    nd := Map.FindIp(Ip);
    if nd <> nil then
      Exit(nd.Lbl);
  end;
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and (Devs[i].IpText = Ip) then
      Exit(IfThen(Devs[i].DisplayName <> '', Devs[i].DisplayName, Devs[i].Vendor));
end;

procedure TPlanForm.Fill;
var
  rep: TTopoReport;
  i, k, selN, selR: Integer;
  it: TListItem;
  ips: TStringList;
  ip: TIPv4;

  procedure AddIp(const A, Why: string);
  begin
    if (A <> '') and StrToIp(A, ip) and (ips.IndexOfName(A) < 0) then
      ips.Add(A + '=' + Why);
  end;

begin
  selN := LvNet.ItemIndex;
  selR := LvRole.ItemIndex;
  rep := AnalyzeTopology(Routes, Devs, Plan);
  LvNet.Items.BeginUpdate;
  try
    LvNet.Items.Clear;
    Evid.Clear;
    for i := 0 to High(rep.Nets) do
    begin
      it := LvNet.Items.Add;
      it.Caption := rep.Nets[i].Cidr;
      it.SubItems.Add(rep.Nets[i].Name);
      it.SubItems.Add(NetKindName(rep.Nets[i].Kind));
      it.SubItems.Add(rep.Nets[i].Router);
      it.SubItems.Add(rep.Nets[i].Via);
      it.SubItems.Add(IntToStr(rep.Nets[i].Devices));
      if rep.Nets[i].Manual then
        it.SubItems.Add(_('Bạn đặt'))
      else
        it.SubItems.Add(Format(_('Tự nhận · %d%%'), [rep.Nets[i].Conf]));
      Evid.Add(rep.Nets[i].Evidence);
    end;
  finally
    LvNet.Items.EndUpdate;
  end;
  { thiết bị có vai trò trong cấu trúc: router biên, gateway, router / cổng của từng mạng + vai trò đã đặt }
  ips := TStringList.Create;
  try
    AddIp(rep.Edge, 'edge');   {noi18n}
    AddIp(rep.Modem, 'modem');   {noi18n}
    AddIp(rep.Gateway, 'router');   {noi18n}
    for i := 0 to High(rep.Nets) do
    begin
      AddIp(rep.Nets[i].Router, 'router');   {noi18n}
      AddIp(rep.Nets[i].Via, IfThen(rep.Nets[i].Kind = 'vpnsite', 'vpn', 'router'));   {noi18n}
    end;
    for i := 0 to High(Plan.Roles) do
      AddIp(Plan.Roles[i].Ip, Plan.Roles[i].Role);
    LvRole.Items.BeginUpdate;
    try
      LvRole.Items.Clear;
      for k := 0 to ips.Count - 1 do
      begin
        it := LvRole.Items.Add;
        it.Caption := ips.Names[k];
        it.SubItems.Add(NameOf(ips.Names[k]));
        if Plan.RoleOf(ips.Names[k]) <> '' then
        begin
          it.SubItems.Add(DevRoleName(Plan.RoleOf(ips.Names[k])));
          it.SubItems.Add(_('Bạn đặt'));
        end
        else
        begin
          it.SubItems.Add(DevRoleName(ips.ValueFromIndex[k]));
          it.SubItems.Add(_('Tự nhận'));
        end;
      end;
    finally
      LvRole.Items.EndUpdate;
    end;
  finally
    ips.Free;
  end;
  if (selN >= 0) and (selN < LvNet.Items.Count) then
    LvNet.ItemIndex := selN;
  if (selR >= 0) and (selR < LvRole.Items.Count) then
    LvRole.ItemIndex := selR;
end;

procedure TPlanForm.NetSel(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  k: Integer;
begin
  if not Selected or (Item = nil) then
    Exit;
  ECidr.Text := Item.Caption;
  if Item.Index < Evid.Count then
    LEvid.Caption := Format(_('Bằng chứng: %s'), [Evid[Item.Index]]);
  k := Plan.NetIndex(Item.Caption);
  if k >= 0 then
  begin
    EName.Text := Plan.Nets[k].Name;
    CKind.ItemIndex := NetKindIndex(Plan.Nets[k].Kind);
    ERouter.Text := Plan.Nets[k].Router;
    EVia.Text := Plan.Nets[k].Via;
  end
  else
  begin
    EName.Text := '';
    CKind.ItemIndex := 0;
    ERouter.Text := '';
    EVia.Text := '';
    ERouter.TextHint := Item.SubItems[2];   // giá trị tự nhận – để trống là giữ tự nhận
    EVia.TextHint := Item.SubItems[3];
  end;
end;

procedure TPlanForm.RoleSel(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not Selected or (Item = nil) then
    Exit;
  ERoleIp.Text := Item.Caption;
  CRole.ItemIndex := DevRoleIndex(Plan.RoleOf(Item.Caption));
end;

procedure TPlanForm.NetApply(Sender: TObject);
var
  d: TNetDef;
  n: TTargetNets;
  a: TIPv4;
begin
  d := Default(TNetDef);
  d.Cidr := Trim(ECidr.Text);
  n := TargetNets(d.Cidr);
  if (Length(n) = 0) or (Pos('/', d.Cidr) = 0) then
  begin
    MessageDlg(_('Nhập mạng dạng CIDR, VD 192.168.1.0/24.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  d.Name := Copy(Trim(EName.Text), 1, 80);
  if CKind.ItemIndex >= 0 then
    d.Kind := NET_KINDS[CKind.ItemIndex];
  d.Router := Trim(ERouter.Text);
  d.Via := Trim(EVia.Text);
  if (d.Router <> '') and not StrToIp(d.Router, a) or (d.Via <> '') and not StrToIp(d.Via, a) then
  begin
    MessageDlg(_('Router / Đi qua phải là địa chỉ IPv4 (hoặc để trống = tự nhận).'), mtWarning, [mbOK], 0);
    Exit;
  end;
  if Plan.NetIndex(d.Cidr) >= 0 then
    d.Note := Plan.Nets[Plan.NetIndex(d.Cidr)].Note;
  Plan.SetNet(d);
  Fill;
end;

procedure TPlanForm.NetReset(Sender: TObject);
begin
  Plan.DelNet(Trim(ECidr.Text));
  EName.Text := '';
  CKind.ItemIndex := 0;
  ERouter.Text := '';
  EVia.Text := '';
  Fill;
end;

procedure TPlanForm.NetNew(Sender: TObject);
begin
  LvNet.ItemIndex := -1;
  ECidr.Text := '';
  EName.Text := '';
  CKind.ItemIndex := 0;
  ERouter.Text := '';
  EVia.Text := '';
  ERouter.TextHint := '';
  EVia.TextHint := '';
  ECidr.SetFocus;
end;

procedure TPlanForm.RoleApply(Sender: TObject);
var
  a: TIPv4;
begin
  if not StrToIp(Trim(ERoleIp.Text), a) then
  begin
    MessageDlg(_('Nhập địa chỉ IPv4 của thiết bị.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  if CRole.ItemIndex >= 0 then
    Plan.SetRole(IpToStr(a), DEV_ROLES[CRole.ItemIndex]);
  Fill;
end;

procedure TPlanForm.SaveClick(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TPlanForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function ShowNetStructure(AOwner: TComponent; const Devs: TDeviceArray; const Routes: TScanRoutes;
  Map: TNetMap): Boolean;
var
  f: TPlanForm;
  hd: TTnkHeader;
  sb: TScrollBox;
  ft, box: TPanel;
  w, y, cw, i, h, x: Integer;
  rep: TTopoReport;
  lb: TLabel;
  btn: TTnkButton;

  function Lbl(const T: string; X, Y, W: Integer; Bold: Boolean; Clr: TColor; Wrap: Boolean = False): TLabel;
  begin
    Result := TLabel.Create(f);
    Result.Parent := sb;
    Result.ShowAccelChar := False;
    Result.Caption := T;
    Result.Font.Color := Clr;
    if Bold then
      Result.Font.Style := [fsBold];
    Result.WordWrap := Wrap;
    Result.AutoSize := False;
    if Wrap then
      Result.SetBounds(X, Y, W, WrapH(T, Result.Font, W) + S(2))
    else
      Result.SetBounds(X, Y, W, S(20));
  end;

  procedure Head(const T: string);
  begin
    lb := Lbl(T, S(24), y, cw, True, ClrBlue);
    lb.Font.Name := UIFontHead;
    Inc(y, S(26));
  end;

  function Lv(const Cols: array of string; const Ws: array of Integer; HH: Integer): TListView;
  var
    k: Integer;
    c: TListColumn;
  begin
    box := TPanel.Create(f);
    box.Parent := sb;
    box.BevelOuter := bvNone;
    box.Color := clWhite;
    box.SetBounds(S(24), y, cw, HH);
    Result := TListView.Create(f);
    Result.Parent := box;
    Result.Align := alClient;
    Result.ViewStyle := vsReport;
    Result.ReadOnly := True;
    Result.RowSelect := True;
    Result.HideSelection := False;
    Result.BorderStyle := bsNone;
    for k := 0 to High(Cols) do
    begin
      c := Result.Columns.Add;
      c.Caption := Cols[k];
      c.Width := S(Ws[k]);
    end;
    WrapBox(Result);
    Inc(y, HH + S(10));
  end;

  function Ed(X, W: Integer; const HintT: string): TEdit;
  begin
    Result := TEdit.Create(f);
    Result.Parent := sb;
    Result.SetBounds(X, y + S(18), W, S(28));
    lb := Lbl(HintT, X, y, W, False, ClrMuted);
  end;

  function SmallBtn(const Cap, Ico: string; K: TBtnKind; X: Integer; Ev: TNotifyEvent): TTnkButton;
  begin
    Result := TTnkButton.Create(f);
    Result.Parent := sb;
    Result.Kind := K;
    Result.Icon := Ico;
    Result.Caption := Cap;
    Result.Height := S(30);
    Result.FitWidth;
    Result.SetBounds(X, y, Result.Width, S(30));
    Result.OnClick := Ev;
  end;

begin
  f := TPlanForm.CreateNew(AOwner, 1);
  try
    f.Plan := TNetPlan.Create;
    f.Evid := TStringList.Create;
    f.Plan.Assign(NetPlan);
    f.Devs := Devs;
    f.Routes := Routes;
    f.Map := Map;
    f.Caption := _('Cấu trúc mạng');
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    w := Min(S(920), Screen.WorkAreaWidth - S(40));
    cw := w - S(48) - S(16);
    f.ClientWidth := w;
    hd := TTnkHeader.Create(f);
    hd.Parent := f;
    hd.Align := alTop;
    hd.Height := S(60);
    hd.SubTitle := _('Cấu trúc mạng – tình huống nhận ra & thiết lập');
    ft := MakeFooter(f, w);
    DlgButton(f, ft, _('Hủy'), '', bkLight, S(24), @f.CancelClick);
    btn := DlgButton(f, ft, _('Lưu & vẽ lại'), 'check', bkPrimary, 0, @f.SaveClick);
    btn.Upper := True;
    btn.FitWidth;
    btn.Left := w - S(24) - btn.Width;
    btn.Tag := 1;
    sb := TScrollBox.Create(f);
    sb.Parent := f;
    sb.Align := alClient;
    sb.BorderStyle := bsNone;
    sb.Color := clWhite;
    sb.HorzScrollBar.Visible := False;
    sb.VertScrollBar.Tracking := True;
    sb.VertScrollBar.Increment := S(24);
    y := S(14);
    rep := AnalyzeTopology(Routes, Devs, f.Plan);
    if rep.Path <> '' then
    begin
      Lbl(Format(_('Đường ra Internet: %s'), [rep.Path]), S(24), y, cw, False, ClrText);
      Inc(y, S(22));
    end;
    Lbl(Format(_('Gateway của máy này: %s · Router biên (NAT): %s'), [IfThen(rep.Gateway <> '', rep.Gateway, '–'),
      IfThen(rep.Edge <> '', rep.Edge, '–')]), S(24), y, cw, False, ClrText);
    Inc(y, S(30));
    { 1. tình huống }
    Head(_('Tình huống nhận ra'));
    for i := 0 to High(rep.Found) do
    begin
      lb := Lbl('• ' + SituationTitle(rep.Found[i].Sit), S(24), y, cw, True, ClrInk, True);   {noi18n}
      Inc(y, lb.Height + S(2));
      if rep.Found[i].Evidence <> '' then
      begin
        lb := Lbl(Format(_('Bằng chứng: %s'), [rep.Found[i].Evidence]), S(40), y, cw - S(16), False, ClrMuted, True);
        Inc(y, lb.Height + S(2));
      end;
      lb := Lbl(SituationAdvice(rep.Found[i].Sit), S(40), y, cw - S(16), False, ClrText, True);
      Inc(y, lb.Height + S(10));
    end;
    Inc(y, S(6));
    { 2. các mạng }
    Head(_('Các mạng'));
    f.LvNet := Lv([_('Mạng'), _('Tên'), _('Loại'), _('Router'), _('Đi qua'), _('Thiết bị'), _('Nguồn')],
      [120, 105, 200, 100, 100, 55, 105], S(150));
    f.LvNet.OnSelectItem := @f.NetSel;
    Dec(y, S(4));
    f.LEvid := Lbl('', S(24), y, cw, False, ClrMuted);
    Inc(y, S(26));
    x := S(24);
    h := (cw - S(4 * 8)) div 5;
    f.ECidr := Ed(x, h, _('Mạng (CIDR)'));
    Inc(x, h + S(8));
    f.EName := Ed(x, h, _('Tên (VD Trụ sở, Kho)'));
    Inc(x, h + S(8));
    lb := Lbl(_('Loại'), x, y, h, False, ClrMuted);
    f.CKind := TTnkCombo.Create(f);
    f.CKind.Parent := sb;
    f.CKind.Style := csDropDownList;
    for i := 0 to High(NET_KINDS) do
      f.CKind.Items.Add(NetKindName(NET_KINDS[i]));
    f.CKind.ItemIndex := 0;
    f.CKind.SetBounds(x, y + S(18), h, S(28));
    Inc(x, h + S(8));
    f.ERouter := Ed(x, h, _('Router của mạng'));
    Inc(x, h + S(8));
    f.EVia := Ed(x, h, _('Đi qua (cổng / VPN)'));
    Inc(y, S(56));
    x := S(24);
    btn := SmallBtn(_('Áp dụng cho mạng này'), 'check', bkPrimary, x, @f.NetApply);
    Inc(x, btn.Width + S(8));
    btn := SmallBtn(_('Về tự nhận'), 'rotate-ccw', bkLight, x, @f.NetReset);
    Inc(x, btn.Width + S(8));
    SmallBtn(_('Thêm mạng'), 'plus', bkLight, x, @f.NetNew);
    Inc(y, S(38));
    lb := Lbl(_('Router = cổng L3 của mạng (nút mạng con nối vào đây). Đi qua = thiết bị trung gian để tới mạng ở xa, VD router VPN site-to-site trong LAN. Loại "Bỏ qua" = không vẽ.'),
      S(24), y, cw, False, ClrMuted, True);
    Inc(y, lb.Height + S(16));
    { 3. vai trò thiết bị }
    Head(_('Vai trò thiết bị'));
    f.LvRole := Lv([_('Địa chỉ IP'), _('Thiết bị'), _('Vai trò'), _('Nguồn')], [130, 220, 300, 120], S(150));
    f.LvRole.OnSelectItem := @f.RoleSel;
    x := S(24);
    f.ERoleIp := Ed(x, S(160), _('Địa chỉ IP'));
    Inc(x, S(168));
    lb := Lbl(_('Vai trò'), x, y, S(300), False, ClrMuted);
    f.CRole := TTnkCombo.Create(f);
    f.CRole.Parent := sb;
    f.CRole.Style := csDropDownList;
    for i := 0 to High(DEV_ROLES) do
      f.CRole.Items.Add(DevRoleName(DEV_ROLES[i]));
    f.CRole.ItemIndex := 0;
    f.CRole.SetBounds(x, y + S(18), S(300), S(28));
    Inc(x, S(308));
    i := y;
    y := y + S(17);
    SmallBtn(_('Đặt vai trò'), 'check', bkPrimary, x, @f.RoleApply);
    y := i + S(60);
    lb := Lbl(_('Thiết lập lưu ở networks.json trong thư mục dữ liệu, ưu tiên hơn tự nhận và dùng khi vẽ lại sơ đồ. Vai trò cũng đặt được khi sửa thiết bị trên sơ đồ.'),
      S(24), y, cw, False, ClrMuted, True);
    Inc(y, lb.Height + S(16));
    f.Fill;
    f.ClientHeight := Min(hd.Height + y + ft.Height, Screen.WorkAreaHeight * 85 div 100 - S(40));
    Result := f.ShowModal = mrOk;
    if Result then
    begin
      NetPlan.Assign(f.Plan);
      NetPlan.Save;
      AuditLog('net-structure', Format('save: %d nets, %d roles', [Length(NetPlan.Nets), Length(NetPlan.Roles)]));   {noi18n}
    end;
  finally
    f.Plan.Free;
    f.Evid.Free;
    f.Free;
  end;
end;

end.
