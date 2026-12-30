{ tNetKit – trang "Switch & cổng" (thẻ Kho thiết bị): danh sách switch (đọc qua SNMP, chỉ đọc) bên trái; cổng của switch
  đang chọn bên phải – trạng thái, tốc độ, vai trò (truy nhập / nối lên), mô tả cổng, thiết bị cắm vào (tên trong Kho
  thiết bị, MAC), hàng xóm LLDP. Đọc một switch miễn phí; đọc mọi switch một lượt & nối dây trên sơ đồ là Pro. }
unit tnk_swview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_swports;

type
  TSwReadThread = class(TThread)
  public
    Items: array of TSwitch;    // bản sao để đọc (giao diện chép lại kết quả khi xong)
    Comm: string;
    Ok, Bad: Integer;
    CountersOnly: Boolean;      // chỉ đọc bộ đếm lưu lượng
    procedure Execute; override;
    destructor Destroy; override;
  end;

  TSwitchPanel = class(TPanel)
  private
    FTh: TSwReadThread;
    FDemo: Boolean;
    BtnAdd, BtnRead, BtnAll, BtnMap, BtnDel, BtnTraffic: TTnkButton;
    FTraffic: Boolean;
    FNextTraffic: QWord;
    LvSw, LvPort: TListView;
    LblInfo: TLabel;
    procedure AddClick(Sender: TObject);
    procedure ReadClick(Sender: TObject);
    procedure AllClick(Sender: TObject);
    procedure MapClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure TrafficClick(Sender: TObject);
    procedure SwSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure PortDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure StartRead(const Which: array of TSwitch; CountersOnly: Boolean = False);
    procedure FillSw;
    procedure FillPorts;
    function SelSw: TSwitch;
    procedure SaveBook;
  public
    Book: TSwitchBook;          // của cửa sổ chính (dùng chung cột "Cổng switch", khung chi tiết)
    OnStatus: TEmitProc;
    OnApplyMap: TNotifyEvent;   // nối dây trên sơ đồ (cửa sổ chính gọi TMapPanel.ApplySwitchPorts)
    OnChanged: TNotifyEvent;    // đọc xong → cập nhật cột Cổng switch
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ABook: TSwitchBook; ADemo: Boolean);
    destructor Destroy; override;
    procedure Tick;
    procedure Refresh_;
  end;

{ tên + IP của thiết bị theo MAC từ Kho thiết bị ('' nếu chưa biết) }
function KnownNameOfMac(const Mac: string; out Ip: string): string;

implementation

uses
  tnk_i18n, tnk_net, tnk_model, tnk_pro, tnk_proform, tnk_panels;

function KnownNameOfMac(const Mac: string; out Ip: string): string;
var
  k: TKnown;
begin
  Result := '';
  Ip := '';
  Store.Lock;
  try
    k := Store.FindKnown(Mac);
    if k <> nil then
    begin
      Result := IfThen(k.Name <> '', k.Name, k.LastName);
      Ip := k.LastIp;
    end;
  finally
    Store.Unlock;
  end;
end;

{ ---------------------------------------------------------------- luồng đọc }

procedure TSwReadThread.Execute;
var
  i: Integer;
begin
  for i := 0 to High(Items) do
  begin
    if Terminated then
      Break;
    // một switch trả gói SNMP lạ không dừng cả lượt đọc (Ok + Bad vẫn đủ số switch)
    try
      if (CountersOnly and ReadSwitchCounters(Items[i], Comm, 1500)) or
        (not CountersOnly and ReadSwitch(Items[i], Comm, 1500)) then
        Inc(Ok)
      else
        Inc(Bad);
    except
      Inc(Bad);
    end;
  end;
end;

destructor TSwReadThread.Destroy;
var
  i: Integer;
begin
  for i := 0 to High(Items) do
    Items[i].Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------- trang }

constructor TSwitchPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ABook: TSwitchBook; ADemo: Boolean);
var
  bar, lp: TPanel;
  sp: TSplitter;
  x: Integer;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  Book := ABook;
  FDemo := ADemo;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnAdd := MkBtn(Self, bar, _('Thêm switch…'), 'plus', bkLight, S(12), @AddClick);
  x := BtnAdd.Left + BtnAdd.Width + S(6);
  BtnRead := MkBtn(Self, bar, _('Đọc switch'), 'refresh-cw', bkPrimary, x, @ReadClick);
  BtnRead.Upper := True;
  BtnRead.FitWidth;
  BtnRead.Hint := _('Đọc switch đang chọn qua SNMP (chỉ đọc): cổng, MAC thấy trên từng cổng, hàng xóm LLDP.');
  BtnRead.ShowHint := True;
  x := BtnRead.Left + BtnRead.Width + S(6);
  BtnAll := MkBtn(Self, bar, _('Đọc mọi switch') + ProSuffix, 'refresh-cw', bkLight, x, @AllClick);
  x := BtnAll.Left + BtnAll.Width + S(6);
  BtnMap := MkBtn(Self, bar, _('Nối dây trên sơ đồ'), 'cable', bkLight, x, @MapClick);
  BtnMap.Hint := _('Sơ đồ mạng: nối từng thiết bị vào đúng cổng switch (nhãn dây = tên cổng), nối switch với nhau theo LLDP.') + LineEnding +
    _('Cổng có nhiều MAC → switch không quản lý. Tự làm khi cập nhật sơ đồ từ lần quét. Miễn phí 1 switch.');
  BtnMap.ShowHint := True;
  x := BtnMap.Left + BtnMap.Width + S(6);
  BtnTraffic := MkBtn(Self, bar, _('Lưu lượng'), 'activity', bkLight, x, @TrafficClick);
  BtnTraffic.Hint := _('Theo dõi lưu lượng vào / ra từng cổng của switch đang chọn (đọc bộ đếm IF-MIB mỗi 10 giây). Bấm lần nữa để dừng.');
  BtnTraffic.ShowHint := True;
  x := BtnTraffic.Left + BtnTraffic.Width + S(6);
  BtnDel := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @DelClick);
  BtnDel.IconOnly := True;
  BtnDel.Width := S(36);
  BtnDel.Hint := _('Bỏ switch khỏi danh sách');
  BtnDel.ShowHint := True;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := Self;
  LblInfo.Align := alBottom;
  LblInfo.AutoSize := False;
  LblInfo.WordWrap := True;
  LblInfo.ShowAccelChar := False;
  LblInfo.Height := S(44);
  LblInfo.BorderSpacing.Around := S(8);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.Caption := _('Cần bật SNMP v2c (chỉ đọc) trên switch và nhập community ở Cài đặt › Quét (hoặc riêng từng switch). ') +
    _('Cổng truy nhập = thiết bị cắm trực tiếp; cổng nối lên = thấy nhiều MAC / có switch hàng xóm (LLDP) – thiết bị phía sau nằm ở switch khác.');
  lp := TPanel.Create(Self);
  lp.Parent := Self;
  lp.Align := alLeft;
  lp.Width := S(330);
  lp.BevelOuter := bvNone;
  lp.Color := ClrBg;
  LvSw := MkLv(Self, lp, [_('Switch'), 'IP', _('Cổng'), 'MAC', _('Đọc lúc')], [110, 100, 48, 48, 100]);  {noi18n}
  LvSw.OnSelectItem := @SwSelect;
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alLeft;
  sp.Left := lp.Left + lp.Width + 1;
  sp.Width := S(5);
  LvPort := MkLv(Self, Self, [_('Cổng'), _('Trạng thái'), _('Tốc độ'), _('Vào / ra'), _('Vai trò'), _('Mô tả cổng'), _('Thiết bị'), 'MAC'],  {noi18n}
    [80, 70, 66, 170, 178, 100, 220, 260]);
  LvPort.OnCustomDrawSubItem := @PortDraw;
  FillSw;
end;

destructor TSwitchPanel.Destroy;
begin
  if FTh <> nil then
  begin
    FTh.Terminate;
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  inherited Destroy;
end;

procedure TSwitchPanel.SaveBook;
begin
  if not FDemo then
    Book.Save(SwitchesFile);
end;

function TSwitchPanel.SelSw: TSwitch;
begin
  Result := nil;
  if (LvSw.Selected <> nil) and (LvSw.Selected.Index < Book.Count) then
    Result := Book[LvSw.Selected.Index];
end;

procedure TSwitchPanel.Refresh_;
begin
  FillSw;
end;

procedure TSwitchPanel.FillSw;
var
  i, keep: Integer;
  it: TListItem;
  sw: TSwitch;
begin
  keep := 0;
  if LvSw.Selected <> nil then
    keep := LvSw.Selected.Index;
  LvSw.Items.BeginUpdate;
  try
    LvSw.Items.Clear;
    for i := 0 to Book.Count - 1 do
    begin
      sw := Book[i];
      it := LvSw.Items.Add;
      it.Caption := IfThen(sw.Name <> '', sw.Name, '–');
      it.SubItems.Add(sw.Ip);
      it.SubItems.Add(IntToStr(Length(sw.Ports)));
      it.SubItems.Add(IntToStr(sw.MacCount));
      if sw.Err <> '' then
        it.SubItems.Add(_('lỗi'))
      else if sw.ReadAt > 0 then
        it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', sw.ReadAt))
      else
        it.SubItems.Add(_('chưa đọc'));
    end;
  finally
    LvSw.Items.EndUpdate;
  end;
  if LvSw.Items.Count > 0 then
    LvSw.Selected := LvSw.Items[Min(keep, LvSw.Items.Count - 1)];
  FillPorts;
end;

procedure TSwitchPanel.SwSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillPorts;
end;

procedure TSwitchPanel.FillPorts;
var
  sw: TSwitch;
  k, m: Integer;
  it: TListItem;
  p: TSwPort;
  nm, ip, names: string;
begin
  LvPort.Items.BeginUpdate;
  try
    LvPort.Items.Clear;
    sw := SelSw;
    if sw = nil then
      Exit;
    if sw.Err <> '' then
    begin
      it := LvPort.Items.Add;
      it.Caption := '';
      it.SubItems.Add('');
      it.SubItems.Add('');
      it.SubItems.Add('');
      it.SubItems.Add(sw.Err);
      Exit;
    end;
    for k := 0 to High(sw.Ports) do
    begin
      p := sw.Ports[k];
      it := LvPort.Items.Add;
      it.Caption := p.Name;
      it.Data := Pointer(PtrInt(Ord(sw.Role(k))));
      it.SubItems.Add(IfThen(p.Oper = 1, 'up', IfThen(p.Oper = 2, 'down', '')));  {noi18n}
      if p.SpeedMbps >= 1000 then
        it.SubItems.Add(FormatFloat('0.#', p.SpeedMbps / 1000) + ' Gb/s')  {noi18n}
      else if p.SpeedMbps > 0 then
        it.SubItems.Add(IntToStr(p.SpeedMbps) + ' Mb/s')  {noi18n}
      else
        it.SubItems.Add('');
      if p.InBps >= 0 then
        it.SubItems.Add(RateText(p.InBps) + ' / ' + RateText(p.OutBps) +
          IfThen(PortUtil(p) >= 10, Format(' · %d%%', [PortUtil(p)]), ''))  {noi18n}
      else
        it.SubItems.Add('');
      it.SubItems.Add(RoleName(sw.Role(k)));
      it.SubItems.Add(p.Alias);
      if p.LldpName <> '' then
        it.SubItems.Add('LLDP: ' + p.LldpName + IfThen(p.LldpPort <> '', ' · ' + p.LldpPort))  {noi18n}
      else if Length(p.Macs) >= UPLINK_MACS then
        it.SubItems.Add(Format(_('%d MAC (thiết bị phía sau)'), [Length(p.Macs)]))
      else
      begin
        names := '';
        for m := 0 to High(p.Macs) do
        begin
          nm := KnownNameOfMac(p.Macs[m], ip);
          if (nm <> '') or (ip <> '') then
            names := names + IfThen(names <> '', ', ') + Trim(nm + IfThen(ip <> '', ' ' + ip));
        end;
        it.SubItems.Add(names);
      end;
      if Length(p.Macs) < UPLINK_MACS then
        it.SubItems.Add(string.Join(', ', p.Macs))
      else
        it.SubItems.Add(p.Macs[0] + ', …');
    end;
  finally
    LvPort.Items.EndUpdate;
  end;
end;

procedure TSwitchPanel.PortDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  case TPortRole(PtrUInt(Item.Data)) of
    prUplink: Sender.Canvas.Font.Color := ClrPrimary;
    prEmpty: Sender.Canvas.Font.Color := ClrMuted;
  else
    Sender.Canvas.Font.Color := ClrInk;
  end;
  if (SubItem = 6) and (TPortRole(PtrUInt(Item.Data)) = prAccess) then
    Sender.Canvas.Font.Color := HexToColor('#3E8C66');   // tên người dùng đặt – xanh lá  {noi18n}
end;

procedure TSwitchPanel.AddClick(Sender: TObject);
var
  ip, comm: string;
  a: TIPv4;
begin
  ip := '';
  if not InputQuery(_('Thêm switch'), _('Địa chỉ IP quản trị của switch (VD 192.168.1.3):'), ip) then
    Exit;
  ip := Trim(ip);
  if not StrToIp(Copy(ip, 1, IfThen(Pos(':', ip) > 0, Pos(':', ip) - 1, Length(ip))), a) then
  begin
    MessageDlg(_('Không hiểu địa chỉ switch.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  comm := '';
  if not InputQuery(_('Thêm switch'), _('Community SNMP chỉ đọc (để trống = dùng community chung ở Cài đặt › Quét):'), comm) then
    Exit;
  Book.Add(ip).Community := Trim(comm);
  SaveBook;
  FillSw;
  LvSw.Selected := LvSw.Items[LvSw.Items.Count - 1];
  StartRead([Book[Book.Count - 1]]);
end;

procedure TSwitchPanel.DelClick(Sender: TObject);
var
  sw: TSwitch;
  i: Integer;
begin
  sw := SelSw;
  if (sw = nil) or (FTh <> nil) then
    Exit;
  if MessageDlg(Format(_('Bỏ switch %s khỏi danh sách?'), [sw.Title]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  for i := 0 to Book.Count - 1 do
    if Book[i] = sw then
    begin
      Book.Delete(i);
      Break;
    end;
  SaveBook;
  FillSw;
end;

procedure TSwitchPanel.StartRead(const Which: array of TSwitch; CountersOnly: Boolean);
var
  i: Integer;
begin
  if (FTh <> nil) or (Length(Which) = 0) then
    Exit;
  if FDemo then
  begin
    if Assigned(OnStatus) then
      OnStatus(_('Bản mẫu: không đọc switch thật.'));
    Exit;
  end;
  FTh := TSwReadThread.Create(True);
  FTh.FreeOnTerminate := False;
  FTh.Comm := Store.Settings.SnmpCommunity;
  SetLength(FTh.Items, Length(Which));
  for i := 0 to High(Which) do
  begin
    FTh.Items[i] := TSwitch.Create;
    FTh.Items[i].Ip := Which[i].Ip;
    FTh.Items[i].Community := Which[i].Community;
    FTh.Items[i].Ports := Copy(Which[i].Ports);
    FTh.Items[i].CntAt := Which[i].CntAt;
  end;
  FTh.CountersOnly := CountersOnly;
  if not CountersOnly then
  begin
    AuditLog('switch-ports', IntToStr(Length(Which)));  {noi18n}
    BtnRead.Enabled := False;
    BtnAll.Enabled := False;
    if Assigned(OnStatus) then
      OnStatus(Format(_('Đang đọc %d switch qua SNMP…'), [Length(Which)]));
  end;
  FTh.Start;
end;

procedure TSwitchPanel.ReadClick(Sender: TObject);
var
  sw: TSwitch;
begin
  sw := SelSw;
  if sw = nil then
  begin
    AddClick(nil);
    Exit;
  end;
  StartRead([sw]);
end;

procedure TSwitchPanel.AllClick(Sender: TObject);
var
  a: array of TSwitch;
  i: Integer;
begin
  if not ProAllowed(pfSwitchAll) then
  begin
    ProLockedDlg(pfSwitchAll);
    Exit;
  end;
  SetLength(a, Book.Count);
  for i := 0 to Book.Count - 1 do
    a[i] := Book[i];
  StartRead(a);
end;

procedure TSwitchPanel.TrafficClick(Sender: TObject);
begin
  if FDemo then
  begin
    if Assigned(OnStatus) then
      OnStatus(_('Bản mẫu: số liệu lưu lượng minh hoạ.'));
    Exit;
  end;
  if not FTraffic and ((SelSw = nil) or (Length(SelSw.Ports) = 0)) then
  begin
    if Assigned(OnStatus) then
      OnStatus(_('Chọn một switch đã đọc trước.'));
    Exit;
  end;
  FTraffic := not FTraffic;
  FNextTraffic := 0;
  if FTraffic then
    BtnTraffic.Kind := bkPrimary
  else
    BtnTraffic.Kind := bkLight;
  BtnTraffic.Caption := IfThen(FTraffic, _('Dừng theo dõi'), _('Lưu lượng'));
  if FTraffic then
    AuditLog('switch-traffic', SelSw.Ip);  {noi18n}
end;

procedure TSwitchPanel.MapClick(Sender: TObject);
begin
  if Assigned(OnApplyMap) then
    OnApplyMap(Self);
  { bản miễn phí nối dây theo 1 switch; nhiều switch là PRO (cùng "Đọc mọi switch") }
  if (SwitchesForMap(SwBook) > 1) and not ProAllowed(pfSwitchAll) then
    ProLockedDlg(pfSwitchAll);
end;

procedure TSwitchPanel.Tick;
var
  i: Integer;
  sw: TSwitch;
begin
  if FTraffic and (FTh = nil) and (GetTickCount64 >= FNextTraffic) then
  begin
    FNextTraffic := GetTickCount64 + 10000;
    sw := SelSw;
    if (sw <> nil) and (Length(sw.Ports) > 0) then
      StartRead([sw], True);
  end;
  if (FTh = nil) or not FTh.Finished then
    Exit;
  if FTh.CountersOnly then
  begin
    for i := 0 to High(FTh.Items) do
    begin
      sw := Book.Find(FTh.Items[i].Ip);
      if (sw <> nil) and (FTh.Items[i].Err = '') and (Length(FTh.Items[i].Ports) = Length(sw.Ports)) then
      begin
        sw.Ports := FTh.Items[i].Ports;
        sw.CntAt := FTh.Items[i].CntAt;
      end
      else if (sw <> nil) and Assigned(OnStatus) then
        OnStatus(FTh.Items[i].Err);
    end;
    FreeAndNil(FTh);
    FillPorts;
    Exit;
  end;
  for i := 0 to High(FTh.Items) do
  begin
    sw := Book.Find(FTh.Items[i].Ip);
    if sw = nil then
      Continue;
    sw.Name := FTh.Items[i].Name;
    sw.Descr := FTh.Items[i].Descr;
    sw.Err := FTh.Items[i].Err;
    if sw.Err = '' then
    begin
      sw.Ports := FTh.Items[i].Ports;
      sw.ReadAt := FTh.Items[i].ReadAt;
      sw.CntAt := FTh.Items[i].CntAt;
    end;
  end;
  if Assigned(OnStatus) then
    OnStatus(Format(_('Đọc switch xong: %d được, %d lỗi.'), [FTh.Ok, FTh.Bad]));
  FreeAndNil(FTh);
  BtnRead.Enabled := True;
  BtnAll.Enabled := True;
  SaveBook;
  FillSw;
  if Assigned(OnChanged) then
    OnChanged(Self);
end;

end.
