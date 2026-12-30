{ tNetKit – trang "Switch & cổng" (thẻ Kho thiết bị): danh sách switch (đọc qua SNMP, chỉ đọc) bên trái; cổng của switch
  đang chọn bên phải – trạng thái, tốc độ, vai trò (truy nhập / nối lên), mô tả cổng, thiết bị cắm vào (tên trong Kho
  thiết bị, MAC), hàng xóm LLDP. Đọc một switch miễn phí; đọc mọi switch một lượt & nối dây trên sơ đồ là Pro.
  Sức khoẻ cổng & PoE (tnk_swhealth): cột Sức khoẻ / PoE + khung Vấn đề (nguyên nhân, cách xử lý, căn cứ) – đọc cùng lúc Đọc switch,
  tự đọc lại mỗi SWH_AUTO_MIN phút (1 switch miễn phí, mọi switch = pfSwitchAll); vấn đề mới → cảnh báo akSwitchPort qua OnAlerts. }
unit tnk_swview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_watch, tnk_panels, tnk_swports, tnk_swhealth;

type
  TSwReadThread = class(TThread)
  public
    Items: array of TSwitch;    // bản sao để đọc (giao diện chép lại kết quả khi xong)
    Comm: string;
    Ok, Bad: Integer;
    CountersOnly: Boolean;      // chỉ đọc bộ đếm lưu lượng
    HealthOnly: Boolean;        // chỉ đọc sức khoẻ cổng (tự đọc lại định kỳ)
    Prev: TSwHealths;           // lần đọc sức khoẻ trước (bản sao)
    Health: TSwHealths;         // kết quả sức khoẻ, cùng chỉ số Items (Ip '' = không đọc được)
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
    FHealth: TSwHealths;
    FNextHealth: QWord;
    LvSw, LvPort, LvIssue: TListView;
    LblInfo, LblPoe: TLabel;
    MIssue: TMemo;
    FIssue: TPanel;
    procedure AddClick(Sender: TObject);
    procedure ReadClick(Sender: TObject);
    procedure AllClick(Sender: TObject);
    procedure MapClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure TrafficClick(Sender: TObject);
    procedure SwSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure IssueSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure FillIssues;
    function SelHealth: Integer;
    procedure AutoHealth;
    procedure PortDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure StartRead(const Which: array of TSwitch; CountersOnly: Boolean = False; HealthOnly: Boolean = False);
    procedure FillSw;
    procedure FillPorts;
    function SelSw: TSwitch;
    procedure SaveBook;
  protected
    procedure Resize; override;
  public
    Book: TSwitchBook;          // của cửa sổ chính (dùng chung cột "Cổng switch", khung chi tiết)
    OnStatus: TEmitProc;
    OnApplyMap: TNotifyEvent;   // nối dây trên sơ đồ (cửa sổ chính gọi TMapPanel.ApplySwitchPorts)
    OnChanged: TNotifyEvent;    // đọc xong → cập nhật cột Cổng switch
    OnAlerts: TAlertsEvent;     // sức khoẻ cổng: vấn đề mới (akSwitchPort)
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ABook: TSwitchBook; ADemo: Boolean);
    destructor Destroy; override;
    procedure Tick;
    procedure Refresh_;
  end;

{ tên + IP của thiết bị theo MAC từ Kho thiết bị ('' nếu chưa biết) }
function KnownNameOfMac(const Mac: string; out Ip: string): string;

implementation

uses
  tnk_i18n, tnk_net, tnk_model, tnk_pro, tnk_proform;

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
  i, j: Integer;
  pv, h: TSwHealth;
begin
  SetLength(Health, Length(Items));
  for i := 0 to High(Items) do
  begin
    Health[i] := Default(TSwHealth);
    if Terminated then
      Break;
    // một switch trả gói SNMP lạ không dừng cả lượt đọc (Ok + Bad vẫn đủ số switch)
    try
      if CountersOnly then
      begin
        if ReadSwitchCounters(Items[i], Comm, 1500) then
          Inc(Ok)
        else
          Inc(Bad);
        Continue;
      end;
      if not HealthOnly and not ReadSwitch(Items[i], Comm, 1500) then
      begin
        Inc(Bad);
        Continue;
      end;
      pv := Default(TSwHealth);
      j := FindSwHealth(Prev, Items[i].Ip);
      if j >= 0 then
        pv := Prev[j];
      if ReadSwHealth(Items[i], Comm, 1500, pv, h) then
      begin
        Health[i] := h;
        Inc(Ok);
      end
      else if HealthOnly then
        Inc(Bad)
      else
        Inc(Ok);   // đọc switch được, chỉ phần sức khoẻ lỗi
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
  bar, lp, ip, hb: TPanel;
  sp: TSplitter;
  x: Integer;
  l: TLabel;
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
  { khung Vấn đề (sức khoẻ cổng & PoE) }
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  sp.Height := S(5);
  ip := TPanel.Create(Self);
  ip.Parent := Self;
  ip.Align := alBottom;
  ip.Height := S(176);
  FIssue := ip;
  ip.BevelOuter := bvNone;
  ip.Color := ClrBg;
  hb := TPanel.Create(Self);
  hb.Parent := ip;
  hb.Align := alTop;
  hb.Height := S(28);
  hb.BevelOuter := bvNone;
  hb.Color := ClrBg;
  l := TLabel.Create(Self);
  l.Parent := hb;
  l.Left := S(12);
  l.Top := S(6);
  l.Caption := _('Vấn đề – sức khoẻ cổng & PoE');
  l.Font.Style := [fsBold];
  l.ShowAccelChar := False;
  LblPoe := TLabel.Create(Self);
  LblPoe.Parent := hb;
  LblPoe.Left := l.Left + l.Canvas.TextWidth(l.Caption) + S(40);
  LblPoe.Top := S(6);
  LblPoe.Font.Color := ClrMuted;
  LblPoe.ShowAccelChar := False;
  MIssue := TMemo.Create(Self);
  MIssue.Parent := ip;
  MIssue.Align := alRight;
  MIssue.Width := S(470);
  MIssue.ReadOnly := True;
  MIssue.WordWrap := True;
  MIssue.ScrollBars := ssAutoVertical;
  MIssue.BorderSpacing.Left := S(6);
  MIssue.BorderSpacing.Right := S(8);
  MIssue.BorderSpacing.Bottom := S(4);
  MIssue.Color := ClrSoft;
  MIssue.BorderStyle := bsNone;
  LvIssue := MkLv(Self, ip, [_('Mức'), _('Cổng'), _('Vấn đề')], [96, 92, 560]);  {noi18n}
  LvIssue.Parent.BorderSpacing.Left := S(8);
  LvIssue.Parent.BorderSpacing.Bottom := S(4);
  LvIssue.OnSelectItem := @IssueSelect;
  LvIssue.OnCustomDrawSubItem := @PortDraw;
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
  if FDemo then
    FHealth := DemoSwHealth
  else
    FHealth := LoadSwHealth;
  FNextHealth := GetTickCount64 + SWH_AUTO_MIN * 60000;
  { thứ tự từ dưới lên: chú thích · khung Vấn đề · thanh kéo (alBottom xếp theo Top) }
  LblInfo.Top := 30000;
  ip.Top := 20000;
  sp.Top := 10000;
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
  LvPort := MkLv(Self, Self, [_('Cổng'), _('Trạng thái'), _('Sức khoẻ'), _('Tốc độ'), 'PoE', _('Vào / ra'), _('Vai trò'), _('Mô tả cổng'),  {noi18n}
    _('Thiết bị'), 'MAC'], [80, 80, 116, 66, 92, 150, 178, 100, 220, 260]);  {noi18n}
  LvPort.OnCustomDrawSubItem := @PortDraw;
  FillSw;
  { chụp ảnh bản mẫu: TNK_SWSEL=<chỉ số switch> }
  if FDemo and (StrToIntDef(GetEnvironmentVariable('TNK_SWSEL'), -1) >= 0) and  {noi18n}
    (StrToIntDef(GetEnvironmentVariable('TNK_SWSEL'), -1) < LvSw.Items.Count) then  {noi18n}
    LvSw.Selected := LvSw.Items[StrToIntDef(GetEnvironmentVariable('TNK_SWSEL'), 0)];  {noi18n}
end;

{ màn hình thấp (1280×620): ẩn dòng chú thích, khung Vấn đề thấp lại để bảng cổng còn chỗ }
procedure TSwitchPanel.Resize;
begin
  inherited Resize;
  if (FIssue = nil) or (LblInfo = nil) then
    Exit;
  LblInfo.Visible := Height >= S(600);
  FIssue.Height := EnsureRange(Height div 3, S(112), S(176));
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

function TSwitchPanel.SelHealth: Integer;
begin
  Result := -1;
  if SelSw <> nil then
    Result := FindSwHealth(FHealth, SelSw.Ip);
end;

procedure TSwitchPanel.FillPorts;
var
  sw: TSwitch;
  k, m, hi, ph, lv: Integer;
  it: TListItem;
  p: TSwPort;
  nm, ip, names: string;
begin
  hi := SelHealth;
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
      lv := -1;
      it.SubItems.Add(IfThen(p.Oper = 1, 'up', IfThen(p.Oper = 2, 'down', '')));  {noi18n}
      if hi >= 0 then
        it.SubItems.Add(PortHealthShort(FHealth[hi], p.IfIndex, lv))
      else
        it.SubItems.Add('');
      { Data: vai trò (4 bit thấp) + mức sức khoẻ + 2 (bit 4..) – PortDraw tô màu }
      it.Data := Pointer(PtrInt(Ord(sw.Role(k)) or ((lv + 2) shl 4)));
      ph := -1;
      if hi >= 0 then
        ph := PortHealthIdx(FHealth[hi], p.IfIndex);
      if (ph >= 0) and (FHealth[hi].Ports[ph].SpeedMbps > 0) then
        p.SpeedMbps := FHealth[hi].Ports[ph].SpeedMbps;   // lần đọc sức khoẻ mới hơn
      if p.SpeedMbps >= 1000 then
        it.SubItems.Add(FormatFloat('0.#', p.SpeedMbps / 1000) + ' Gb/s')  {noi18n}
      else if p.SpeedMbps > 0 then
        it.SubItems.Add(IntToStr(p.SpeedMbps) + ' Mb/s')  {noi18n}
      else
        it.SubItems.Add('');
      if ph >= 0 then
        it.SubItems.Add(PortPoeShort(FHealth[hi].Ports[ph]))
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
  FillIssues;
end;

procedure TSwitchPanel.FillIssues;
var
  hi, i: Integer;
  it: TListItem;
  t: string;
begin
  hi := SelHealth;
  LvIssue.Items.BeginUpdate;
  try
    LvIssue.Items.Clear;
    MIssue.Lines.Clear;
    if hi < 0 then
    begin
      LblPoe.Caption := _('Chưa đọc sức khoẻ cổng – bấm ĐỌC SWITCH.');
      Exit;
    end;
    t := '';
    for i := 0 to High(FHealth[hi].Poe) do
      if FHealth[hi].Poe[i].PowerW > 0 then
        t := t + IfThen(t <> '', ' · ') + PoeBudgetText(FHealth[hi].Poe[i]);
    if FHealth[hi].Err <> '' then
      t := FHealth[hi].Err
    else if t = '' then
      t := Format(_('Đọc lúc %s'), [FormatDateTime('dd"/"mm hh:nn', FHealth[hi].At)]) +
        IfThen(not FHealth[hi].HasPoe, ' · ' + _('không có PoE (RFC 3621)'), '');
    LblPoe.Caption := t + ' · ' + Format(_('tự đọc lại mỗi %d phút'), [SWH_AUTO_MIN]);
    for i := 0 to High(FHealth[hi].Issues) do
    begin
      it := LvIssue.Items.Add;
      it.Caption := LevelName(FHealth[hi].Issues[i].Level);
      it.SubItems.Add(FHealth[hi].Issues[i].Port);
      it.SubItems.Add(FHealth[hi].Issues[i].Title);
      it.Data := Pointer(PtrInt(Ord(prAccess) or ((FHealth[hi].Issues[i].Level + 2) shl 4) or $100));
    end;
    if Length(FHealth[hi].Issues) = 0 then
      MIssue.Lines.Text := IfThen(FHealth[hi].PrevAt > 0, _('Không thấy vấn đề: lỗi không tăng, song công / tốc độ bình thường, PoE ổn.'),
        _('Không thấy vấn đề. Đây là lần đọc đầu – tNetKit so với lần đọc sau để biết lỗi có đang tăng.'));
  finally
    LvIssue.Items.EndUpdate;
  end;
  if LvIssue.Items.Count > 0 then
    LvIssue.Items[0].Selected := True;
end;

procedure TSwitchPanel.IssueSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  hi: Integer;
begin
  if not Selected or (Item = nil) then
    Exit;
  hi := SelHealth;
  if (hi < 0) or (Item.Index > High(FHealth[hi].Issues)) then
    Exit;
  with FHealth[hi].Issues[Item.Index] do
    MIssue.Lines.Text := Port + ' – ' + Title + LineEnding + LineEnding + _('Nguyên nhân: ') + Cause + LineEnding + LineEnding +
      _('Cách xử lý: ') + Fix + LineEnding + LineEnding + _('Căn cứ: ') + Ref;
end;

procedure TSwitchPanel.PortDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  role: TPortRole;
  lv: Integer;
begin
  DefaultDraw := True;
  role := TPortRole(PtrUInt(Item.Data) and $0F);
  lv := Integer((PtrUInt(Item.Data) shr 4) and $0F) - 2;
  case role of
    prUplink: Sender.Canvas.Font.Color := ClrPrimary;
    prEmpty: Sender.Canvas.Font.Color := ClrMuted;
  else
    Sender.Canvas.Font.Color := ClrInk;
  end;
  if (PtrUInt(Item.Data) and $100) <> 0 then
  begin
    // bảng Vấn đề: cột Mức theo màu mức
    if SubItem = 0 then
      case lv of
        2: Sender.Canvas.Font.Color := ClrDanger;
        1: Sender.Canvas.Font.Color := ClrWarn;
      else
        Sender.Canvas.Font.Color := ClrMuted;
      end;
    Exit;
  end;
  if SubItem = 2 then
    case lv of
      2: Sender.Canvas.Font.Color := ClrDanger;
      1: Sender.Canvas.Font.Color := ClrWarn;
      0: Sender.Canvas.Font.Color := ClrMuted;
      -1: Sender.Canvas.Font.Color := ClrOk;
    end;
  if (SubItem = 8) and (role = prAccess) then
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

procedure TSwitchPanel.StartRead(const Which: array of TSwitch; CountersOnly: Boolean; HealthOnly: Boolean);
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
  FTh.HealthOnly := HealthOnly;
  FTh.Prev := Copy(FHealth);
  if HealthOnly then
  begin
    AuditLog('switch-health', IntToStr(Length(Which)));  {noi18n}
    if Assigned(OnStatus) then
      OnStatus(Format(_('Đang đọc sức khoẻ cổng %d switch…'), [Length(Which)]));
  end
  else if not CountersOnly then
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

procedure TSwitchPanel.AutoHealth;
var
  a: array of TSwitch;
  i: Integer;
begin
  a := nil;
  for i := 0 to Book.Count - 1 do
    if (Book[i].ReadAt > 0) and (Book[i].Err = '') and (Length(Book[i].Ports) > 0) then
    begin
      { 1 switch miễn phí (đang chọn nếu được), mọi switch = PRO như Đọc mọi switch }
      if not ProAllowed(pfSwitchAll) and (Length(a) > 0) then
      begin
        if Book[i] = SelSw then
          a[0] := Book[i];
        Continue;
      end;
      SetLength(a, Length(a) + 1);
      a[High(a)] := Book[i];
    end;
  if Length(a) > 0 then
    StartRead(a, False, True);
end;

procedure TSwitchPanel.Tick;
var
  i: Integer;
  sw: TSwitch;
  al: TAlertArray;
  got: Boolean;
begin
  if not FDemo and not FTraffic and (FTh = nil) and (GetTickCount64 >= FNextHealth) then
  begin
    FNextHealth := GetTickCount64 + SWH_AUTO_MIN * 60000;
    AutoHealth;
  end;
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
  { sức khoẻ cổng: cập nhật, cảnh báo khi tập vấn đề đổi, lưu }
  got := False;
  for i := 0 to High(FTh.Health) do
    if FTh.Health[i].Ip <> '' then
    begin
      al := BuildSwHealthAlerts(FTh.Health[i]);
      PutSwHealth(FHealth, FTh.Health[i]);
      got := True;
      if (Length(al) > 0) and Assigned(OnAlerts) then
        OnAlerts(al, _('Sức khoẻ cổng switch'));
    end;
  if got then
    SaveSwHealth(FHealth);
  if FTh.HealthOnly then
  begin
    if Assigned(OnStatus) then
      OnStatus(Format(_('Đọc sức khoẻ cổng xong: %d được, %d lỗi.'), [FTh.Ok, FTh.Bad]));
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
