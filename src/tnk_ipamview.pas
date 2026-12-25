{ tNetKit – trang "Địa chỉ IP" (thẻ Kho thiết bị): danh sách mạng bên trái, lưới địa chỉ (ô màu theo trạng thái:
  đang dùng · offline · vùng DHCP · giữ chỗ · trống · xung đột) ở giữa, chi tiết ô đang chọn bên phải; khai báo vùng
  DHCP, giữ chỗ có ghi chú, tìm IP trống (thử lại ping + ARP). PickFreeIp dùng chung cho hộp Đặt IP / DNS và menu
  chuột phải ở bảng kết quả quét. Lõi: tnk_ipam. }
unit tnk_ipamview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Clipbrd, Math, StrUtils,
  tnk_types, tnk_ui, tnk_net, tnk_scan, tnk_ipam;

type
  TDevsGetFn = function(out Target: string): TDeviceArray of object;

  TIpamPanel = class(TPanel)
  private
    FPlan: TIpPlan;
    FFacts: TIpFacts;
    FCells: TIpCells;
    FSel: Integer;
    FLastIdx: Integer;
    FDemo: Boolean;
    LvNet: TListView;
    Pb: TPaintBox;
    MInfo: TMemo;
    BtnRes: TTnkButton;
    procedure AddClick(Sender: TObject);
    procedure DhcpClick(Sender: TObject);
    procedure ResClick(Sender: TObject);
    procedure FreeClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure NetSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure GridPaint(Sender: TObject);
    procedure GridDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    function CurNet: TIpNet;
    procedure Grid(out Cols, Cw, Ch, X0, Y0: Integer);
    procedure ShowInfo;
    procedure SavePlan;
    procedure FillNets;
  public
    GetDevs: TDevsGetFn;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    { đọc lại số liệu (sau khi quét xong); GetDevs trả mảng thiết bị của form (chỉ đọc, không giải phóng) }
    procedure Recalc;
    procedure SelectIp(const Ip: string);
  end;

function IpStateColor(S: TIpState): TColor;
{ tìm IP trống gần Near (đã thử ping + ARP); hỏi người dùng; '' nếu huỷ / không có }
function PickFreeIp(AOwner: TComponent; const Near: string; Demo: Boolean): string;

implementation

uses
  tnk_i18n, tnk_model, tnk_pro, tnk_proform, tnk_panels, tnk_dialogs;

function IpStateColor(S: TIpState): TColor;
begin
  case S of
    isUsed: Result := HexToColor('#2563EB');      {noi18n}
    isOffline: Result := HexToColor('#94A3B8');   {noi18n}
    isDhcp: Result := HexToColor('#BAE6FD');      {noi18n}
    isReserved: Result := HexToColor('#3E8C66');  {noi18n}
    isConflict: Result := HexToColor('#DC2626');  {noi18n}
    isSpecial: Result := HexToColor('#E2E8F0');   {noi18n}
  else
    Result := clWhite;
  end;
end;

constructor TIpamPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, lp, rp: TPanel;
  b: TTnkButton;
  x: Integer;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FSel := -1;
  FLastIdx := -1;
  FPlan := TIpPlan.Create;
  FPlan.Load(IpPlanFile);
  if (FPlan.Count = 0) and FDemo then
    DemoIpPlan(FPlan);
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  b := MkBtn(Self, bar, _('Tìm IP trống'), 'search', bkPrimary, S(12), @FreeClick);
  b.Upper := True;
  b.FitWidth;
  b.Hint := _('IP chưa ai dùng, ngoài vùng DHCP, chưa giữ chỗ – thử lại bằng ping + ARP trước khi đề xuất.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Thêm mạng…'), 'plus', bkLight, x, @AddClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Vùng DHCP…'), 'settings-2', bkLight, x, @DhcpClick);
  b.Hint := _('Khoảng địa chỉ router / máy chủ DHCP tự cấp (DHCP scope / pool) – xem trong trang quản trị router.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  BtnRes := MkBtn(Self, bar, _('Giữ chỗ…'), 'bookmark', bkLight, x, @ResClick);
  BtnRes.Hint := _('Đánh dấu IP dành cho thiết bị sẽ lắp / IP tĩnh, kèm ghi chú (khác "Đặt trước" trên DHCP).');
  BtnRes.ShowHint := True;
  x := BtnRes.Left + BtnRes.Width + S(6);
  b := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @DelClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Bỏ mạng khỏi danh sách');
  b.ShowHint := True;
  lp := TPanel.Create(Self);
  lp.Parent := Self;
  lp.Align := alLeft;
  lp.Width := S(250);
  lp.BevelOuter := bvNone;
  lp.Color := ClrBg;
  LvNet := MkLv(Self, lp, [_('Mạng'), _('Tên'), _('Trống')], [110, 80, 40]);
  LvNet.OnSelectItem := @NetSelect;
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(270);
  rp.BevelOuter := bvNone;
  rp.Color := clWhite;
  rp.BorderSpacing.Around := S(6);
  MInfo := TMemo.Create(Self);
  MInfo.Parent := rp;
  MInfo.Align := alClient;
  MInfo.ReadOnly := True;
  MInfo.WordWrap := True;
  MInfo.BorderStyle := bsNone;
  MInfo.Color := clWhite;
  MInfo.BorderSpacing.Around := S(10);
  MInfo.Font.Name := UIFontBody;
  MInfo.Font.Size := FS(10);
  Pb := TPaintBox.Create(Self);
  Pb.Parent := Self;
  Pb.Align := alClient;
  Pb.OnPaint := @GridPaint;
  Pb.OnMouseDown := @GridDown;
  FillNets;
end;

destructor TIpamPanel.Destroy;
begin
  FFacts.Free;
  FPlan.Free;
  inherited Destroy;
end;

procedure TIpamPanel.SavePlan;
begin
  if not FDemo then
    FPlan.Save(IpPlanFile);
end;

function TIpamPanel.CurNet: TIpNet;
begin
  Result := nil;
  if (LvNet.Selected <> nil) and (LvNet.Selected.Index < FPlan.Count) then
    Result := FPlan[LvNet.Selected.Index];
end;

procedure TIpamPanel.Recalc;
var
  devs: TDeviceArray;
  tg: string;
begin
  FreeAndNil(FFacts);
  FFacts := TIpFacts.Create;
  devs := nil;
  if Assigned(GetDevs) then
    devs := GetDevs(tg);
  FFacts.Collect(devs, IfThen(FDemo, 0, 30));
  if FDemo then
    FFacts.SeenMacs.Values['192.168.1.52'] := 'F8:75:A4:AA:00:52,00:E0:4C:68:01:52';   // xung đột mẫu  {noi18n}
  FillNets;
end;

procedure TIpamPanel.FillNets;
var
  i, j, fr, keep: Integer;
  it: TListItem;
  cells: TIpCells;
  nets: TStringArray;
  err: string;
begin
  if FFacts = nil then
  begin
    FFacts := TIpFacts.Create;
    if FPlan.Count = 0 then
    begin
      nets := LocalSubnets(0);
      if Length(nets) > 0 then
        FPlan.Add(nets[0], err);
    end;
  end;
  keep := 0;
  if LvNet.Selected <> nil then
    keep := LvNet.Selected.Index;
  LvNet.Items.BeginUpdate;
  try
    LvNet.Items.Clear;
    for i := 0 to FPlan.Count - 1 do
    begin
      cells := BuildCells(FPlan[i], FFacts);
      fr := 0;
      for j := 0 to High(cells) do
        if cells[j].State = isFree then
          Inc(fr);
      it := LvNet.Items.Add;
      it.Caption := FPlan[i].Cidr;
      it.SubItems.Add(FPlan[i].Name);
      it.SubItems.Add(IntToStr(fr));
    end;
  finally
    LvNet.Items.EndUpdate;
  end;
  if LvNet.Items.Count > 0 then
  begin
    LvNet.Selected := LvNet.Items[Min(keep, LvNet.Items.Count - 1)];
    NetSelect(LvNet, LvNet.Selected, True);
  end
  else
  begin
    FCells := nil;
    Pb.Invalidate;
  end;
end;

procedure TIpamPanel.NetSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not Selected or (CurNet = nil) then
    Exit;
  if Item.Index <> FLastIdx then
    FSel := -1;
  FLastIdx := Item.Index;
  FCells := BuildCells(CurNet, FFacts);
  ShowInfo;
  Pb.Invalidate;
end;

procedure TIpamPanel.Grid(out Cols, Cw, Ch, X0, Y0: Integer);
var
  n, rows: Integer;
begin
  n := Max(1, Length(FCells));
  if n <= 16 then
    Cols := n
  else if n <= 256 then
    Cols := 16
  else
    Cols := 32;
  rows := (n + Cols - 1) div Cols;
  X0 := S(16);
  Y0 := S(12);
  Cw := Max(S(14), (Pb.Width - X0 - S(16)) div Cols);
  Ch := Max(S(10), Min(Cw, (Pb.Height - Y0 - S(84)) div Max(1, rows)));
  Cw := Min(Cw, Ch * 2 + S(10));
end;

procedure TIpamPanel.GridPaint(Sender: TObject);
const
  LEG: array[0..5] of TIpState = (isUsed, isOffline, isDhcp, isReserved, isConflict, isFree);
var
  c: TCanvas;
  cols, cw, ch, x0, y0, i, x, y, lx: Integer;
  r: TRect;
  t: string;
begin
  c := Pb.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(0, 0, Pb.Width, Pb.Height);
  if Length(FCells) = 0 then
  begin
    c.Font.Color := ClrMuted;
    c.TextOut(S(16), S(16), _('Thêm một mạng (VD 192.168.1.0/24) để xem bảng địa chỉ.'));
    Exit;
  end;
  Grid(cols, cw, ch, x0, y0);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(Max(6, Min(9, ch div S(3))));
  for i := 0 to High(FCells) do
  begin
    x := x0 + (i mod cols) * cw;
    y := y0 + (i div cols) * ch;
    r := Rect(x + 1, y + 1, x + cw - 1, y + ch - 1);
    c.Brush.Color := IpStateColor(FCells[i].State);
    c.Pen.Color := IfThen(i = FSel, ClrInk, ClrLine);
    c.Pen.Width := IfThen(i = FSel, S(2), 1);
    c.Rectangle(r);
    if FCells[i].Reserved and (FCells[i].State <> isReserved) then
    begin
      c.Brush.Color := HexToColor('#3E8C66');  {noi18n}
      c.Pen.Color := HexToColor('#3E8C66');  {noi18n}
      c.Rectangle(r.Right - S(6), r.Top + 1, r.Right - 1, r.Top + S(6));
    end;
    if ch >= S(18) then
    begin
      t := IntToStr(FCells[i].Ip and $FF);
      c.Brush.Style := bsClear;
      if FCells[i].State in [isUsed, isReserved, isConflict, isOffline] then
        c.Font.Color := clWhite
      else
        c.Font.Color := ClrMuted;
      c.TextOut(r.Left + (r.Width - c.TextWidth(t)) div 2, r.Top + (r.Height - c.TextHeight(t)) div 2, t);
      c.Brush.Style := bsSolid;
    end;
  end;
  c.Pen.Width := 1;
  { chú thích }
  y := y0 + ((Length(FCells) + cols - 1) div cols) * ch + S(14);
  lx := x0;
  c.Font.Size := FS(9);
  for i := 0 to High(LEG) do
  begin
    c.Pen.Color := ClrLine;
    if (lx > x0) and (lx + S(34) + c.TextWidth(IpStateName(LEG[i])) > Pb.Width) then
    begin
      lx := x0;
      Inc(y, S(24));
    end;
    c.Brush.Color := IpStateColor(LEG[i]);
    c.Rectangle(lx, y + S(2), lx + S(14), y + S(16));
    c.Brush.Style := bsClear;
    c.Font.Color := ClrInk;
    c.TextOut(lx + S(20), y, IpStateName(LEG[i]));
    Inc(lx, S(34) + c.TextWidth(IpStateName(LEG[i])));
    c.Brush.Style := bsSolid;
  end;
end;

procedure TIpamPanel.GridDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  cols, cw, ch, x0, y0, i: Integer;
begin
  if Length(FCells) = 0 then
    Exit;
  Grid(cols, cw, ch, x0, y0);
  if (X < x0) or (Y < y0) or (X >= x0 + cols * cw) then
    Exit;
  i := ((Y - y0) div ch) * cols + (X - x0) div cw;
  if (i < 0) or (i > High(FCells)) then
    Exit;
  FSel := i;
  ShowInfo;
  Pb.Invalidate;
end;

procedure TIpamPanel.SelectIp(const Ip: string);
var
  a: TIPv4;
  i: Integer;
begin
  if not StrToIp(Ip, a) then
    Exit;
  for i := 0 to FPlan.Count - 1 do
    if FPlan[i].Contains(a) then
    begin
      LvNet.Selected := LvNet.Items[i];
      FSel := a - FPlan[i].Net;
      ShowInfo;
      Pb.Invalidate;
      Exit;
    end;
end;

procedure TIpamPanel.ShowInfo;
var
  n: TIpNet;
  sl: TStringList;
  cnt: array[TIpState] of Integer;
  st: TIpState;
  i: Integer;
  cl: TIpCell;
begin
  n := CurNet;
  sl := TStringList.Create;
  try
    if n = nil then
      Exit;
    if (FSel >= 0) and (FSel <= High(FCells)) then
    begin
      cl := FCells[FSel];
      sl.Add(IpToStr(cl.Ip));
      sl.Add(IpStateName(cl.State));
      if cl.Name <> '' then
        sl.Add(_('Thiết bị: ') + cl.Name);
      if cl.Mac <> '' then
        sl.Add('MAC: ' + cl.Mac);  {noi18n}
      if (cl.State = isOffline) and (cl.LastSeen > 0) then
        sl.Add(_('Lần cuối thấy: ') + FormatDateTime('dd"/"mm"/"yyyy hh:nn', cl.LastSeen));
      if cl.State = isConflict then
      begin
        sl.Add(_('Các MAC đã thấy dùng IP này: ') + cl.Macs);
        sl.Add(_('Hai thiết bị đặt trùng IP tĩnh, hoặc IP tĩnh nằm trong vùng DHCP: đổi IP một máy và giữ chỗ IP đó.'));
      end;
      if cl.InDhcp then
        sl.Add(_('Nằm trong vùng cấp phát DHCP.'));
      if cl.Reserved then
        sl.Add(_('Giữ chỗ: ') + cl.Note);
      sl.Add('');
    end;
    for st := Low(TIpState) to High(TIpState) do
      cnt[st] := 0;
    for i := 0 to High(FCells) do
      Inc(cnt[FCells[i].State]);
    sl.Add(n.Cidr + IfThen(n.Name <> '', ' – ' + n.Name));
    for st := isUsed downto isFree do
      sl.Add('  ' + IpStateName(st) + ': ' + IntToStr(cnt[st]));
    if cnt[isConflict] > 0 then
      sl.Add('  ' + IpStateName(isConflict) + ': ' + IntToStr(cnt[isConflict]));
    sl.Add(IfThen(Length(n.Dhcp) > 0, IpStateName(isDhcp) + ': ' + n.DhcpText,
      _('Chưa khai báo vùng cấp phát DHCP (xem trong trang quản trị router).')));
  finally
    MInfo.Text := sl.Text;
    sl.Free;
  end;
end;

procedure TIpamPanel.AddClick(Sender: TObject);
var
  v, err: string;
  n: TIpNet;
begin
  if not IpamMultiAllowed(FPlan.Count) then
  begin
    ProLockedDlg(pfIpamMulti);
    Exit;
  end;
  v := '';
  if not InputQuery(_('Thêm mạng'), _('Mạng (CIDR), VD 192.168.1.0/24:'), v) then
    Exit;
  n := FPlan.Add(Trim(v), err);
  if n = nil then
  begin
    MessageDlg(err, mtWarning, [mbOK], 0);
    Exit;
  end;
  v := '';
  if InputQuery(_('Thêm mạng'), _('Tên gợi nhớ (VD Văn phòng, Camera):'), v) then
    n.Name := Trim(v);
  SavePlan;
  FillNets;
  LvNet.Selected := LvNet.Items[LvNet.Items.Count - 1];
end;

procedure TIpamPanel.DhcpClick(Sender: TObject);
var
  n: TIpNet;
  v: string;
  a, b: TIPv4;
begin
  n := CurNet;
  if n = nil then
    Exit;
  v := StringReplace(n.DhcpText, ', ', ';', [rfReplaceAll]);
  if not InputQuery(_('Vùng cấp phát DHCP'), Format(_('Khoảng địa chỉ DHCP tự cấp trong %s, VD 192.168.1.100-192.168.1.199 (để trống = không có):'), [n.Cidr]), v) then
    Exit;
  v := Trim(v);
  if v = '' then
    n.Dhcp := nil
  else
  begin
    if (Pos('-', v) = 0) or not StrToIp(Trim(Copy(v, 1, Pos('-', v) - 1)), a) or not StrToIp(Trim(Copy(v, Pos('-', v) + 1, 99)), b) or
      not n.Contains(a) or not n.Contains(b) then
    begin
      MessageDlg(Format(_('Vùng DHCP không hợp lệ: %s (VD 192.168.1.100-192.168.1.199, trong mạng %s)'), [v, n.Cidr]), mtWarning, [mbOK], 0);
      Exit;
    end;
    SetLength(n.Dhcp, 1);
    n.Dhcp[0].Lo := Min(a, b);
    n.Dhcp[0].Hi := Max(a, b);
  end;
  SavePlan;
  NetSelect(nil, LvNet.Selected, True);
  FillNets;
end;

procedure TIpamPanel.ResClick(Sender: TObject);
var
  n: TIpNet;
  v, nt: string;
  a: TIPv4;
  k: Integer;
begin
  n := CurNet;
  if n = nil then
    Exit;
  v := '';
  if (FSel >= 0) and (FSel <= High(FCells)) then
    v := IpToStr(FCells[FSel].Ip);
  if not InputQuery(_('Giữ chỗ'), _('Địa chỉ IP:'), v) then
    Exit;
  if not StrToIp(Trim(v), a) or not n.Contains(a) then
  begin
    MessageDlg(Format(_('IP không thuộc mạng %s: %s'), [n.Cidr, v]), mtWarning, [mbOK], 0);
    Exit;
  end;
  k := n.ReserveOf(a);
  nt := '';
  if k >= 0 then
    nt := n.Reserved[k].Note;
  if not InputQuery(_('Giữ chỗ'), _('Ghi chú (để trống = bỏ giữ chỗ):'), nt) then
    Exit;
  n.SetReserve(a, nt);
  SavePlan;
  NetSelect(nil, LvNet.Selected, True);
  FSel := a - n.Net;
  ShowInfo;
  FillNets;
end;

procedure TIpamPanel.DelClick(Sender: TObject);
var
  n: TIpNet;
begin
  n := CurNet;
  if n = nil then
    Exit;
  if MessageDlg(Format(_('Bỏ mạng %s (vùng DHCP, giữ chỗ) khỏi danh sách?'), [n.Cidr]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FPlan.Delete(LvNet.Selected.Index);
  SavePlan;
  FillNets;
end;

procedure TIpamPanel.FreeClick(Sender: TObject);
var
  ip, nr: string;
begin
  nr := '';
  if (FSel >= 0) and (FSel <= High(FCells)) then
    nr := IpToStr(FCells[FSel].Ip)
  else if CurNet <> nil then
    nr := IpToStr(CurNet.First);
  ip := PickFreeIp(Self, nr, FDemo);
  if ip <> '' then
  begin
    SelectIp(ip);
    if Assigned(OnStatus) then
      OnStatus(Format(_('Đã chép %s – dán vào thiết bị cần đặt IP tĩnh.'), [ip]));
  end;
end;

type
  { Collect (tới 30 lần quét) + SuggestFree (ping, TCP, ARP) ở luồng nền; sở hữu Plan / Facts, tự giải phóng }
  TPickFreeThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Plan: TIpPlan;
    Facts: TIpFacts;
    Net: TIpNet;
    Near: TIPv4;
    Demo: Boolean;
    Found: TIpArray;
    destructor Destroy; override;
  end;

  { hộp nhỏ "Đang kiểm tra…" – đồng hồ hỏi Finished, không để luồng gọi ngược giao diện }
  TPickWaitDlg = class(TForm)
  private
    procedure Tick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    Th: TPickFreeThread;
  end;

var
  PickOrphans: TList;   // luồng bị Huỷ giữa chừng: chạy nốt rồi giải phóng sau

procedure TPickFreeThread.Execute;
begin
  try
    Facts.Collect(nil, IfThen(Demo, 0, 30));
    Found := SuggestFree(Net, Facts, Near, 3, not Demo);
  except
    Found := nil;
  end;
end;

destructor TPickFreeThread.Destroy;
begin
  Facts.Free;
  Plan.Free;
  inherited Destroy;
end;

procedure TPickWaitDlg.Tick(Sender: TObject);
begin
  if Th.Finished then
    ModalResult := mrOk;
end;

procedure TPickWaitDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure FreeOrphans(Wait: Boolean);
var
  i: Integer;
begin
  if PickOrphans = nil then
    Exit;
  for i := PickOrphans.Count - 1 downto 0 do
    if Wait or TPickFreeThread(PickOrphans[i]).Finished then
    begin
      TPickFreeThread(PickOrphans[i]).WaitFor;
      TPickFreeThread(PickOrphans[i]).Free;
      PickOrphans.Delete(i);
    end;
end;

{ chờ luồng xong (True) hoặc người dùng bấm Huỷ (False) }
function WaitPick(AOwner: TComponent; Th: TPickFreeThread; const Cidr: string): Boolean;
var
  f: TPickWaitDlg;
  hd: TTnkHeader;
  ft: TPanel;
  lb: TLabel;
  tm: TTimer;
  b: TTnkButton;
  w: Integer;
  txt: string;
begin
  { phần lớn xong rất nhanh (bản mẫu, ít lịch sử): khỏi hiện hộp }
  tm := nil;
  w := 0;
  while (w < 15) and not Th.Finished do
  begin
    Sleep(20);
    Inc(w);
  end;
  if Th.Finished then
    Exit(True);
  f := TPickWaitDlg.CreateNew(AOwner, 1);
  try
    f.Th := Th;
    f.Caption := _('Tìm IP trống');
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    w := S(440);
    f.ClientWidth := w;
    hd := TTnkHeader.Create(f);
    hd.Parent := f;
    hd.Align := alTop;
    hd.Height := S(60);
    hd.SubTitle := _('Tìm IP trống');
    ft := MakeFooter(f, w);
    b := DlgButton(f, ft, _('Hủy'), '', bkLight, 0, @f.CancelClick);
    b.Left := w - S(24) - b.Width;
    b.Tag := 1;
    txt := Format(_('Đang kiểm tra %s… (đọc lịch sử quét, thử ping + ARP từng IP ứng viên – vài giây)'), [Cidr]);
    lb := TLabel.Create(f);
    lb.Parent := f;
    lb.AutoSize := False;
    lb.WordWrap := True;
    lb.ShowAccelChar := False;
    lb.Font.Color := ClrInk;
    lb.Caption := txt;
    lb.SetBounds(S(24), hd.Height + S(18), w - S(48), WrapH(txt, lb.Font, w - S(48)) + S(4));
    f.ClientHeight := lb.Top + lb.Height + S(20) + ft.Height;
    tm := TTimer.Create(f);
    tm.Interval := 150;
    tm.OnTimer := @f.Tick;
    tm.Enabled := True;
    f.ActiveControl := b;
    Screen.Cursor := crDefault;
    Result := (f.ShowModal = mrOk) and Th.Finished;
    tm.Enabled := False;
  finally
    f.Free;
  end;
end;

function PickFreeIp(AOwner: TComponent; const Near: string; Demo: Boolean): string;
var
  plan: TIpPlan;
  n: TIpNet;
  a: TIPv4;
  fr: TIpArray;
  err, msg, cidr: string;
  nets: TStringArray;
  i: Integer;
  th: TPickFreeThread;
begin
  Result := '';
  FreeOrphans(False);
  plan := TIpPlan.Create;
  try
    plan.Load(IpPlanFile);
    if (plan.Count = 0) and Demo then
      DemoIpPlan(plan);
    n := nil;
    a := 0;
    if StrToIp(Near, a) then
      n := plan.NetOf(a);
    if n = nil then
    begin
      if a <> 0 then
        n := plan.Add(IpToStr(a) + '/24', err)
      else
      begin
        nets := LocalSubnets(0);
        if Length(nets) > 0 then
          n := plan.Add(nets[0], err);
      end;
    end;
    if n = nil then
    begin
      MessageDlg(_('Không tìm thấy mạng của máy này – ghi rõ: --ip-plan 192.168.1.0/24'), mtWarning, [mbOK], 0);
      plan.Free;
      Exit;
    end;
  except
    plan.Free;
    raise;
  end;
  cidr := n.Cidr;
  AuditLog('ip-plan', 'free ' + cidr);  {noi18n}
  { luồng nền nhận quyền sở hữu plan (n thuộc plan) }
  th := TPickFreeThread.Create(True);
  th.FreeOnTerminate := False;
  th.Plan := plan;
  th.Facts := TIpFacts.Create;
  th.Net := n;
  th.Near := a;
  th.Demo := Demo;
  th.Start;
  Screen.Cursor := crHourGlass;
  try
    if not WaitPick(AOwner, th, cidr) then
    begin
      { Huỷ: không chờ ping xong – luồng chạy nốt rồi được giải phóng lần sau / khi thoát }
      if PickOrphans = nil then
        PickOrphans := TList.Create;
      PickOrphans.Add(th);
      Exit;
    end;
    fr := Copy(th.Found);
    th.WaitFor;
    th.Free;
  finally
    Screen.Cursor := crDefault;
  end;
  if Length(fr) = 0 then
  begin
    MessageDlg(_('Không còn IP trống ngoài vùng DHCP.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  msg := Format(_('IP trống trong %s (đã thử ping + ARP, ngoài vùng DHCP, chưa giữ chỗ, chưa từng thấy):'), [cidr]) + LineEnding;
  for i := 0 to High(fr) do
    msg := msg + LineEnding + '  ' + IpToStr(fr[i]);
  msg := msg + LineEnding + LineEnding + Format(_('Dùng %s?'), [IpToStr(fr[0])]);
  if MessageDlg(_('Tìm IP trống'), msg, mtConfirmation, [mbOK, mbCancel], 0) = mrOk then
  begin
    Result := IpToStr(fr[0]);
    Clipboard.AsText := Result;
  end;
end;

finalization
  SuggestFreeCancel := True;   // luồng đã Hủy dừng ở ứng viên kế tiếp thay vì thử hết
  FreeOrphans(True);
  PickOrphans.Free;

end.
