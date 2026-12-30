{ tNetKit – trang Giám sát › Máy in & UPS (THealthPanel): đọc tình trạng qua SNMP CHỈ ĐỌC (lõi tnk_devhealth) –
  vật tư máy in (thanh %), số trang, lỗi (kẹt / hết giấy…), UPS: nguồn cấp, % pin, phút còn lại, tải. Tự đọc lại mỗi 10 phút
  khi app đang mở, cảnh báo qua OnAlerts (akDevHealth). Community: riêng từng thiết bị hoặc community chung ở Cài đặt › Quét. }
unit tnk_healthview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_scan, tnk_watch, tnk_panels, tnk_expview, tnk_devhealth;

type
  THealthThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Devs: THealthDevs;
    DefComm: string;
    Only: Integer;              // -1 = mọi thiết bị
  end;

  THealthPanel = class(TPanel)
  private
    FDevs: THealthDevs;
    FDemo: Boolean;
    FThread: THealthThread;
    FTimer: TTimer;
    FNextAuto: QWord;
    BtnRead: TTnkButton;
    LblInfo: TLabel;
    Lv: TListView;
    PbBars: TPaintBox;
    MInfo: TMemo;
    procedure AddClick(Sender: TObject);
    procedure ScanAddClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure ReadClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDblClick(Sender: TObject);
    procedure LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure BarsPaint(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    function EditDev(var D: THealthDev; IsNew: Boolean): Boolean;
    procedure StartRead(OnlyIdx: Integer);
    procedure Fill;
    procedure FillDetail;
    function Sel: Integer;
    procedure SaveDevs;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    GetDevs: TGetDevsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_formkit, tnk_services;

const
  UPS_VENDORS: array[0..11] of string = ('APC', 'American Power', 'Schneider', 'Eaton', 'Vertiv', 'Liebert',  {noi18n}
    'CyberPower', 'Riello', 'Socomec', 'Santak', 'Delta Electronics', 'Legrand');  {noi18n}

procedure THealthThread.Execute;
var
  i: Integer;
  ip: TIPv4;
  comm: string;
begin
  for i := 0 to High(Devs) do
  begin
    if Terminated then
      Break;
    if (Only >= 0) and (i <> Only) then
      Continue;
    if not StrToIp(Devs[i].Ip, ip) then
      Continue;
    comm := IfThen(Devs[i].Community <> '', Devs[i].Community, DefComm);
    // một thiết bị trả gói SNMP lạ không dừng cả lượt đọc
    try
      ReadDevHealth(ip, comm, Devs[i].Kind, 3000, Devs[i].Last, IfThen(Devs[i].Port > 0, Devs[i].Port, 161));
      if Devs[i].Last.Ok then
        Devs[i].Kind := Devs[i].Last.Kind;
    except
    end;
  end;
end;

constructor THealthPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp: TPanel;
  pk: TSvcThreadPark;
  x: Integer;
  b: TTnkButton;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FDevs := LoadHealthDevs;
  if (Length(FDevs) = 0) and FDemo then
    FDevs := DemoHealthDevs;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  b := MkBtn(Self, bar, _('Thêm'), 'plus', bkPrimary, S(12), @AddClick);
  b.Upper := True;
  b.FitWidth;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Từ lần quét'), 'radar', bkLight, x, @ScanAddClick);
  b.Hint := _('Thêm máy in và UPS (APC, Eaton, Vertiv, CyberPower…) tìm thấy trong lần quét gần nhất.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  BtnRead := MkBtn(Self, bar, _('Đọc ngay'), 'refresh-cw', bkLight, x, @ReadClick);
  x := BtnRead.Left + BtnRead.Width + S(6);
  b := MkBtn(Self, bar, '', 'pencil', bkLight, x, @EditClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sửa');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @DelClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Xoá');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép danh sách');
  b.ShowHint := True;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := b.Left + b.Width + S(14);
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(320);
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  bar := TPanel.Create(Self);
  bar.Parent := rp;
  bar.Align := alTop;
  bar.Height := S(200);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  bar.BorderSpacing.Around := S(8);
  PbBars := TPaintBox.Create(Self);
  PbBars.Parent := bar;
  PbBars.Align := alClient;
  PbBars.OnPaint := @BarsPaint;
  MInfo := TMemo.Create(Self);
  MInfo.Parent := rp;
  MInfo.Align := alClient;
  MInfo.ReadOnly := True;
  MInfo.WordWrap := True;
  MInfo.ScrollBars := ssAutoVertical;
  MInfo.Font.Name := UIFontBody;
  MInfo.Font.Size := FS(9);
  MInfo.BorderSpacing.Around := S(8);
  Lv := MkLv(Self, Self, [_('Tên'), _('IP'), _('Loại'), _('Model'), _('Tình trạng'), _('Lần đọc')],
    [140, 100, 60, 130, 230, 76]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnDblClick := @LvDblClick;
  Lv.OnCustomDrawSubItem := @LvDrawSub;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 500;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextAuto := GetTickCount64 + 25000;   // đọc tự động lần đầu sau khi mở app 25 giây
  pk := TSvcThreadPark(SvcTake('healthview'));  {noi18n}
  if pk <> nil then
  begin
    FThread := THealthThread(pk.Th);   // luồng kiểm tra vẫn chạy từ cửa sổ trước (tnk_services)
    FNextAuto := pk.NextAuto;
    pk.Th := nil;
    pk.Free;
    if FThread <> nil then
    begin
      BtnRead.Enabled := False;
      LblInfo.Caption := _('Đang đọc SNMP…');
    end;
  end;
  Fill;
end;

destructor THealthPanel.Destroy;
var
  pk: TSvcThreadPark;
begin
  if SvcRebuilding then
  begin
    pk := TSvcThreadPark.Create;   // dựng lại cửa sổ: giữ luồng & lịch tự kiểm tra cho panel mới
    pk.Th := FThread;
    pk.NextAuto := FNextAuto;
    FThread := nil;
    SvcPark('healthview', pk);  {noi18n}
  end;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  inherited Destroy;
end;

procedure THealthPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure THealthPanel.SaveDevs;
begin
  if not FDemo then
    SaveHealthDevs(FDevs);
end;

function THealthPanel.Sel: Integer;
begin
  Result := -1;
  if Lv.Selected <> nil then
    Result := Integer(PtrUInt(Lv.Selected.Data)) - 1;
  if Result > High(FDevs) then
    Result := -1;
end;

procedure THealthPanel.Fill;
var
  i, bad, keep: Integer;
  it: TListItem;
begin
  keep := Sel;
  bad := 0;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FDevs) do
    begin
      if HealthLevel(FDevs[i].Last) >= 1 then
        Inc(bad);
      it := Lv.Items.Add;
      it.Caption := IfThen(FDevs[i].Name <> '', FDevs[i].Name, IfThen(FDevs[i].Last.Name <> '', FDevs[i].Last.Name, FDevs[i].Ip));
      it.SubItems.Add(FDevs[i].Ip);
      it.SubItems.Add(KindLabel(FDevs[i].Kind));
      it.SubItems.Add(FDevs[i].Last.Model);
      if FDevs[i].Last.When = 0 then
        it.SubItems.Add(_('Chưa đọc'))
      else
        it.SubItems.Add(HealthSummary(FDevs[i].Last));
      it.SubItems.Add(IfThen(FDevs[i].Last.When > 0, FormatDateTime('dd"/"mm hh:nn', FDevs[i].Last.When), '–'));  {noi18n}
      it.Data := Pointer(PtrUInt(i + 1));
      if i = keep then
        it.Selected := True;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if FThread = nil then
    LblInfo.Caption := Format(_('%d thiết bị · %d cần chú ý'), [Length(FDevs), bad]);
  FillDetail;
end;

procedure THealthPanel.LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  i: Integer;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (i < 0) or (i > High(FDevs)) or (SubItem <> 5) or (FDevs[i].Last.When = 0) then
    Exit;
  case HealthLevel(FDevs[i].Last) of
    0: Sender.Canvas.Font.Color := ClrOk;
    1: Sender.Canvas.Font.Color := ClrWarn;
  else
    Sender.Canvas.Font.Color := ClrDanger;
  end;
end;

procedure THealthPanel.BarsPaint(Sender: TObject);
var
  c: TCanvas;
  i, y, w, pct, rowH, lw: Integer;
  h: TDevHealth;
  r: TRect;
  col: TColor;

  procedure Bar(const Cap: string; P: Integer; Lo: Integer; const Right: string);
  begin
    c.Brush.Style := bsClear;
    c.Font.Color := ClrText;
    c.TextRect(Rect(0, y, lw - S(6), y + rowH), 0, y, Cap);
    r := Rect(lw, y + S(2), w - S(52), y + rowH - S(8));
    c.Brush.Style := bsSolid;
    c.Brush.Color := ClrSoft;
    c.Pen.Color := ClrLine;
    c.Rectangle(r);
    if P >= 0 then
    begin
      if P <= Lo div 2 then
        col := ClrDanger
      else if P <= Lo then
        col := ClrWarn
      else
        col := ClrOk;
      c.Brush.Color := col;
      c.Pen.Color := col;
      c.Rectangle(r.Left + 1, r.Top + 1, r.Left + 1 + Round((r.Right - r.Left - 2) * Min(P, 100) / 100), r.Bottom - 1);
    end;
    c.Brush.Style := bsClear;
    c.Font.Color := ClrMuted;
    c.TextOut(w - S(46), y, Right);
    c.Brush.Style := bsSolid;
    Inc(y, rowH);
  end;

begin
  c := PbBars.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(PbBars.ClientRect);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(9);
  w := PbBars.ClientWidth;
  rowH := S(26);
  lw := S(120);
  y := 0;
  i := Sel;
  if i < 0 then
    Exit;
  h := FDevs[i].Last;
  c.Font.Style := [fsBold];
  c.Font.Color := ClrText;
  c.TextOut(0, y, IfThen(FDevs[i].Name <> '', FDevs[i].Name, FDevs[i].Ip));
  c.Font.Style := [];
  Inc(y, S(26));
  if not h.Ok then
  begin
    c.Font.Color := ClrMuted;
    c.TextOut(0, y, IfThen(h.When = 0, _('Chưa đọc – bấm Đọc ngay.'), _('Không đọc được – xem bên dưới.')));
    Exit;
  end;
  if h.Kind = hkPrinter then
  begin
    for pct := 0 to Min(High(h.Supplies), 5) do
      Bar(h.Supplies[pct].Name, h.Supplies[pct].Pct, IfThen(h.Supplies[pct].Kind = 4, -1, HEALTH_LOW_PCT),
        IfThen(h.Supplies[pct].Pct >= 0, IntToStr(h.Supplies[pct].Pct) + '%',  {noi18n}
          IfThen(h.Supplies[pct].Level = -3, _('còn'), '?')));
  end
  else if h.Kind = hkUps then
  begin
    Bar(_('Pin'), h.ChargePct, 30, IfThen(h.ChargePct >= 0, IntToStr(h.ChargePct) + '%', '?'));  {noi18n}
    if h.LoadPct >= 0 then
      Bar(_('Tải'), 100 - h.LoadPct, 20, IntToStr(h.LoadPct) + '%');  {noi18n}
    c.Brush.Style := bsClear;
    c.Font.Color := IfThen(h.OnBattery, ClrDanger, ClrOk);
    c.TextOut(0, y, _('Nguồn cấp: ') + h.Source);
    Inc(y, rowH);
    if h.MinutesLeft >= 0 then
    begin
      c.Font.Color := IfThen(h.MinutesLeft < UPS_LOW_MIN, ClrDanger, ClrText);
      c.TextOut(0, y, Format(_('Thời gian pin còn lại: %d phút'), [h.MinutesLeft]));
    end;
  end;
end;

procedure THealthPanel.FillDetail;
var
  i: Integer;
begin
  PbBars.Invalidate;
  i := Sel;
  if i < 0 then
  begin
    MInfo.Text := _('Theo dõi máy in (mực, trống, kẹt / hết giấy, số trang) và UPS (đang chạy pin, % pin, phút còn lại, tải) qua SNMP chỉ đọc.') +
      LineEnding + LineEnding + _('Bật SNMP v2c trên thiết bị (chỉ đọc), nhập community của thiết bị hoặc dùng community chung ở Cài đặt › Quét. tNetKit không đoán community.') +
      LineEnding + LineEnding + _('Khi app đang mở, tNetKit đọc lại mỗi 10 phút và cảnh báo khi mực sắp hết, máy in lỗi hoặc UPS chuyển sang pin.');
    Exit;
  end;
  if FDevs[i].Last.When = 0 then
  begin
    MInfo.Text := FDevs[i].Ip + ' · ' + KindLabel(FDevs[i].Kind) + LineEnding + LineEnding + _('Chưa đọc – bấm Đọc ngay.');
    Exit;
  end;
  MInfo.Text := IfThen(FDevs[i].Name <> '', '# ' + FDevs[i].Name + LineEnding, '') + HealthText(FDevs[i].Last) + LineEnding +
    IfThen(FDevs[i].Kind = hkUps, _('UPS chạy pin: kiểm tra điện lưới / CB; còn dưới 10 phút thì tắt máy chủ đúng cách. Cần thay pin: pin UPS thường 3–5 năm.'),
      _('Mực / trống sắp hết: đặt hàng trước khi dưới 5%. Kẹt giấy / mở nắp: xử lý tại máy; lỗi lặp lại nhiều lần thì gọi bảo trì.'));
end;

procedure THealthPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillDetail;
end;

procedure THealthPanel.LvDblClick(Sender: TObject);
begin
  EditClick(Sender);
end;

type
  THealthDlgHelper = class
    EIp: TEdit;
    function Validate(out Err: string): Boolean;
  end;

function THealthDlgHelper.Validate(out Err: string): Boolean;
var
  ip: TIPv4;
begin
  Err := '';
  if not StrToIp(Trim(EIp.Text), ip) then
    Err := _('Nhập địa chỉ IPv4 của máy in / UPS, VD 192.168.1.50.')
  else if not CheckScope(Trim(EIp.Text), Store.Settings, Err) then
    ;
  Result := Err = '';
end;

function THealthPanel.EditDev(var D: THealthDev; IsNew: Boolean): Boolean;
var
  f: TKitDlg;
  h: THealthDlgHelper;
  eName, eComm: TEdit;
  cKind: TTnkCombo;
  sPort: TTnkSpin;
begin
  h := THealthDlgHelper.Create;
  f := TKitDlg.Make(Self, IfThen(IsNew, _('Thêm máy in / UPS'), _('Sửa máy in / UPS')), 560);
  try
    h.EIp := f.Edit(_('Địa chỉ IP'), _('VD 192.168.1.50'), D.Ip);
    eName := f.Edit(_('Tên gợi nhớ'), _('VD Máy in tầng 2, UPS tủ mạng'), D.Name);
    cKind := f.Combo(_('Loại'), [_('Tự nhận'), _('Máy in'), 'UPS'], Ord(D.Kind));  {noi18n}
    eComm := f.Edit(_('Community'), _('để trống = community chung ở Cài đặt › Quét'), D.Community);
    sPort := f.Spin(_('Cổng SNMP'), 1, 65535, IfThen(D.Port > 0, D.Port, 161));
    f.Lbl(_('Chỉ đọc (SNMP v2c GET / GETNEXT) – không thay đổi gì trên thiết bị. Community được lưu mã hoá trên máy này.'), True);
    f.OnValidate := @h.Validate;
    Result := f.Run(IfThen(IsNew, _('Thêm'), _('Lưu')), IfThen(IsNew, 'plus', 'save'));
    if Result then
    begin
      D.Ip := Trim(h.EIp.Text);
      D.Name := Trim(eName.Text);
      D.Kind := THealthKind(EnsureRange(cKind.ItemIndex, 0, 2));
      D.Community := Trim(eComm.Text);
      D.Port := IfThen(sPort.Value = 161, 0, sPort.Value);
    end;
  finally
    f.Free;
    h.Free;
  end;
end;

procedure THealthPanel.AddClick(Sender: TObject);
var
  d: THealthDev;
begin
  d := Default(THealthDev);
  if not EditDev(d, True) then
    Exit;
  SetLength(FDevs, Length(FDevs) + 1);
  FDevs[High(FDevs)] := d;
  SaveDevs;
  AuditLog('device-health', 'add ' + d.Ip);  {noi18n}
  Fill;
  StartRead(High(FDevs));
end;

procedure THealthPanel.ScanAddClick(Sender: TObject);
var
  devs: TDeviceArray;
  tg, ipS: string;
  i, j, n: Integer;
  isUps, exists: Boolean;
begin
  if not Assigned(GetDevs) then
    Exit;
  devs := GetDevs(tg);
  n := 0;
  for i := 0 to High(devs) do
  begin
    isUps := False;
    for j := 0 to High(UPS_VENDORS) do
      if Pos(LowerCase(UPS_VENDORS[j]), LowerCase(devs[i].Vendor)) > 0 then
        isUps := True;
    if (devs[i].Kind <> dkPrinter) and not isUps then
      Continue;
    ipS := IpToStr(devs[i].Ip);
    exists := False;
    for j := 0 to High(FDevs) do
      if FDevs[j].Ip = ipS then
        exists := True;
    if exists then
      Continue;
    SetLength(FDevs, Length(FDevs) + 1);
    FDevs[High(FDevs)] := Default(THealthDev);
    FDevs[High(FDevs)].Ip := ipS;
    FDevs[High(FDevs)].Name := devs[i].DisplayName;
    if devs[i].Kind = dkPrinter then
      FDevs[High(FDevs)].Kind := hkPrinter
    else
      FDevs[High(FDevs)].Kind := hkUps;
    Inc(n);
  end;
  if n = 0 then
  begin
    Say(_('Lần quét gần nhất không có máy in / UPS mới.'));
    Exit;
  end;
  SaveDevs;
  AuditLog('device-health', Format('add-from-scan %d', [n]));  {noi18n}
  Say(Format(_('Đã thêm %d thiết bị từ lần quét – đang đọc SNMP…'), [n]));
  Fill;
  StartRead(-1);
end;

procedure THealthPanel.EditClick(Sender: TObject);
var
  i: Integer;
  d: THealthDev;
begin
  i := Sel;
  if i < 0 then
    Exit;
  d := FDevs[i];
  if not EditDev(d, False) then
    Exit;
  FDevs[i] := d;
  SaveDevs;
  Fill;
  StartRead(i);
end;

procedure THealthPanel.DelClick(Sender: TObject);
var
  i, j: Integer;
begin
  i := Sel;
  if i < 0 then
    Exit;
  if MessageDlg(Format(_('Bỏ theo dõi "%s"?'), [Lv.Selected.Caption]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  AuditLog('device-health', 'delete ' + FDevs[i].Ip);  {noi18n}
  for j := i to High(FDevs) - 1 do
    FDevs[j] := FDevs[j + 1];
  SetLength(FDevs, Length(FDevs) - 1);
  SaveDevs;
  Fill;
end;

procedure THealthPanel.StartRead(OnlyIdx: Integer);
begin
  if (FThread <> nil) or FDemo then
  begin
    if FDemo then
      Say(_('Bản mẫu: không đọc SNMP qua mạng.'));
    Exit;
  end;
  if Length(FDevs) = 0 then
    Exit;
  FThread := THealthThread.Create(True);
  FThread.Devs := Copy(FDevs);
  FThread.DefComm := Store.Settings.SnmpCommunity;
  FThread.Only := OnlyIdx;
  FThread.FreeOnTerminate := False;
  BtnRead.Enabled := False;
  LblInfo.Caption := _('Đang đọc SNMP…');
  AuditLog('device-health', IfThen(OnlyIdx < 0, 'all', FDevs[OnlyIdx].Ip));  {noi18n}
  FThread.Start;
end;

procedure THealthPanel.ReadClick(Sender: TObject);
begin
  StartRead(-1);
end;

procedure THealthPanel.TimerTick(Sender: TObject);
var
  i, k: Integer;
  al: TAlertArray;
begin
  if FDemo and (Lv.Selected = nil) and (Lv.Items.Count > 0) and Lv.HandleAllocated and Lv.IsVisible then
    Lv.Items[0].Selected := True;
  if (FThread <> nil) and FThread.Finished then
  begin
    // ghép theo IP (người dùng có thể đã sửa / xoá trong lúc chờ)
    for i := 0 to High(FThread.Devs) do
      for k := 0 to High(FDevs) do
        if (FDevs[k].Ip = FThread.Devs[i].Ip) and (FThread.Devs[i].Last.When > FDevs[k].Last.When) then
        begin
          FDevs[k].Last := FThread.Devs[i].Last;
          if FThread.Devs[i].Last.Ok then
            FDevs[k].Kind := FThread.Devs[i].Kind;
        end;
    FreeAndNil(FThread);
    BtnRead.Enabled := True;
    al := BuildHealthAlerts(FDevs);
    SaveDevs;
    Fill;
    if (Length(al) > 0) and Assigned(OnAlerts) then
      OnAlerts(al, _('Máy in & UPS'));
  end;
  if (FThread = nil) and (GetTickCount64 >= FNextAuto) and not FDemo then
  begin
    FNextAuto := GetTickCount64 + 10 * 60 * 1000;
    StartRead(-1);
  end;
end;

procedure THealthPanel.CopyClick(Sender: TObject);
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    for i := 0 to High(FDevs) do
    begin
      if FDevs[i].Name <> '' then
        sl.Add('# ' + FDevs[i].Name);  {noi18n}
      sl.Add(HealthText(FDevs[i].Last));
    end;
    Clipboard.AsText := sl.Text;
  finally
    sl.Free;
  end;
  Say(_('Đã sao chép tình trạng máy in & UPS.'));
end;

end.
