{ tNetKit – trang Wi-Fi (thẻ Máy này): biểu đồ kênh (mỗi điểm phát một hình thang theo dải tần chiếm, cao theo dBm),
  bảng mạng xung quanh, phân tích nhiễu + gợi ý kênh, khảo sát thụ động theo phòng (ghi tín hiệu mạng đang kết nối tại
  từng phòng). Quét ở luồng nền (Windows cần ~4 giây sau WlanScan). Lõi: tnk_wifi. }
unit tnk_wifiview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Clipbrd, Math, StrUtils,
  tnk_types, tnk_ui, tnk_combo, tnk_wifi;

type
  TWifiThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Aps: TWifiAps;
    Err: string;
    Ok: Boolean;
  end;

  TWifiPanel = class(TPanel)
  private
    FAps: TWifiAps;
    FRooms: TWifiRooms;
    FDemo: Boolean;
    FThread: TWifiThread;
    FRoomName: string;          // đang chờ quét để ghi phòng
    FRoomBw: string;            // máy chủ đo băng thông cho phòng đang ghi ('' = không đo)
    FBwTh: TThread;             // đo băng thông tại phòng (tải xuống rồi tải lên, 5 giây mỗi chiều)
    FBwIdx: Integer;
    FScanned: Boolean;
    FTimer: TTimer;
    BtnScan: TTnkButton;
    CBand: TTnkCombo;
    LblInfo: TLabel;
    Pb: TPaintBox;
    LvAp, LvRoom: TListView;
    FCp, FRp: TPanel;
    MAdv: TMemo;
    procedure ScanClick(Sender: TObject);
    procedure RoomClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure BandChange(Sender: TObject);
    procedure PanelResize(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure ChartPaint(Sender: TObject);
    procedure StartScan;
    procedure FillAll;
    procedure FillRooms;
    procedure StartRoomBw(Idx: Integer);
    function Band: TWifiBand;
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    { quét lần đầu khi trang được mở }
    procedure EnsureScanned;
  end;

implementation

uses
  tnk_i18n, tnk_net, tnk_model, tnk_panels, tnk_field, tnk_formkit, tnk_bw;

type
  TRoomBwThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Ip: TIPv4;
    Port: Integer;
    Down, Up: TBwResult;
  end;

procedure TRoomBwThread.Execute;
begin
  Down := BwMeasure(Ip, Port, bmDown, 5);
  if Down.Ok and not Terminated then
    Up := BwMeasure(Ip, Port, bmUp, 5);
end;

const
  PALETTE: array[0..7] of string = ('#F59E0B', '#8B5CF6', '#EC4899', '#14B8A6', '#64748B', '#EF4444', '#0EA5E9', '#84CC16');  {noi18n}

procedure TWifiThread.Execute;
begin
  try
    Ok := ScanWifi(Aps, Err);
  except
    on E: Exception do
    begin
      Ok := False;
      Err := E.Message;
    end;
  end;
end;

constructor TWifiPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp, cp: TPanel;
  b: TTnkButton;
  x: Integer;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnScan := MkBtn(Self, bar, _('Quét Wi-Fi'), 'wifi', bkPrimary, S(12), @ScanClick);
  BtnScan.Upper := True;
  BtnScan.FitWidth;
  x := BtnScan.Left + BtnScan.Width + S(6);
  b := MkBtn(Self, bar, _('Ghi phòng này…'), 'map-pin', bkLight, x, @RoomClick);
  b.Hint := _('Khảo sát theo phòng: mang máy tới từng phòng, bấm để ghi tín hiệu mạng đang kết nối tại đó.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Sao chép'), 'copy', bkLight, x, @CopyClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @ClearClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Xoá dữ liệu khảo sát theo phòng');
  b.ShowHint := True;
  x := b.Left + b.Width + S(14);
  CBand := TTnkCombo.Create(Self);
  CBand.Parent := bar;
  CBand.Style := csDropDownList;
  CBand.Items.Add('2.4 GHz');  {noi18n}
  CBand.Items.Add('5 GHz');  {noi18n}
  CBand.Items.Add('6 GHz');  {noi18n}
  CBand.ItemIndex := 0;
  CBand.SetBounds(x, S(11), S(110), S(30));
  CBand.OnChange := @BandChange;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := x + S(122);
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  { phải: phân tích + khảo sát theo phòng }
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(400);
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  LvRoom := MkLv(Self, rp, [_('Phòng'), 'dBm', _('Đánh giá'), 'Mb/s ↓/↑', _('Mạng / kênh'), _('Lúc')], [106, 44, 62, 78, 118, 80]);  {noi18n}
  LvRoom.Parent.Align := alBottom;
  LvRoom.Parent.Height := S(230);
  l := TLabel.Create(Self);
  l.Parent := rp;
  l.Align := alBottom;
  l.Caption := _('Khảo sát theo phòng');
  l.Font.Name := UIFontHead;
  l.Font.Style := [fsBold];
  l.BorderSpacing.Left := S(8);
  l.BorderSpacing.Top := S(6);
  MAdv := TMemo.Create(Self);
  MAdv.Parent := rp;
  MAdv.Align := alClient;
  MAdv.ReadOnly := True;
  MAdv.WordWrap := True;
  MAdv.ScrollBars := ssAutoVertical;
  MAdv.Font.Name := UIFontBody;
  MAdv.Font.Size := FS(9);
  MAdv.BorderSpacing.Around := S(8);
  { giữa: biểu đồ kênh + bảng }
  cp := TPanel.Create(Self);
  cp.Parent := Self;
  cp.Align := alClient;
  cp.BevelOuter := bvNone;
  cp.Color := ClrBg;
  Pb := TPaintBox.Create(Self);
  Pb.Parent := cp;
  Pb.Align := alTop;
  Pb.Height := S(250);
  Pb.OnPaint := @ChartPaint;
  LvAp := MkLv(Self, cp, ['SSID', 'BSSID', _('Kênh'), _('Băng tần'), _('Độ rộng'), 'dBm', _('Bảo mật'), _('Chuẩn')],  {noi18n}
    [150, 130, 50, 70, 64, 54, 120, 80]);
  FCp := cp;
  FRp := rp;
  OnResize := @PanelResize;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 300;
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;
  FRooms := LoadRooms;
  if (Length(FRooms) = 0) and FDemo then
    FRooms := DemoRooms;
  if FDemo then
  begin
    FAps := DemoWifi;
    FScanned := True;
    FillAll;
  end
  else
    FillRooms;
end;

destructor TWifiPanel.Destroy;
begin
  if FBwTh <> nil then
  begin
    FBwTh.Terminate;
    FBwTh.WaitFor;
    FreeAndNil(FBwTh);
  end;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  inherited Destroy;
end;

function TWifiPanel.Band: TWifiBand;
begin
  Result := TWifiBand(EnsureRange(CBand.ItemIndex, 0, 2));
end;

procedure TWifiPanel.EnsureScanned;
begin
  if not FScanned then
    StartScan;
end;

procedure TWifiPanel.StartScan;
begin
  if FThread <> nil then
    Exit;
  FScanned := True;
  if FDemo then
  begin
    FAps := DemoWifi;
    TimerTick(nil);
    Exit;
  end;
  AuditLog('wifi', 'scan');  {noi18n}
  BtnScan.Enabled := False;
  LblInfo.Caption := _('Đang quét Wi-Fi…');
  FThread := TWifiThread.Create(False);
  FTimer.Enabled := True;
end;

procedure TWifiPanel.TimerTick(Sender: TObject);
var
  room: TWifiRoom;
  bt: TRoomBwThread;
begin
  if (FBwTh <> nil) and FBwTh.Finished then
  begin
    bt := TRoomBwThread(FBwTh);
    FBwTh := nil;
    if (FBwIdx <= High(FRooms)) and bt.Down.Ok then
    begin
      FRooms[FBwIdx].DownMbps := bt.Down.Mbps;
      FRooms[FBwIdx].UpMbps := bt.Up.Mbps;
      SaveRooms(FRooms);
      if Assigned(OnStatus) then
        OnStatus(Format(_('Băng thông tại %s: ↓ %.0f / ↑ %.0f Mb/s.'), [FRooms[FBwIdx].Name, bt.Down.Mbps, bt.Up.Mbps]));
    end
    else if Assigned(OnStatus) then
      OnStatus(bt.Down.Err);
    bt.Free;
    FillRooms;
  end;
  if (Sender = FTimer) and (FThread = nil) and (FRoomName = '') then
  begin
    if FBwTh = nil then
      FTimer.Enabled := False;
    Exit;
  end;
  if FThread <> nil then
  begin
    if not FThread.Finished then
      Exit;
    FTimer.Enabled := FBwTh <> nil;
    BtnScan.Enabled := True;
    if FThread.Ok then
      FAps := FThread.Aps
    else
    begin
      FAps := nil;
      LblInfo.Caption := FThread.Err;
    end;
    FreeAndNil(FThread);
  end;
  if FRoomName <> '' then
  begin
    if MakeRoom(FRoomName, FAps, ConnectedSsid(FAps), room) then
    begin
      SetLength(FRooms, Length(FRooms) + 1);
      FRooms[High(FRooms)] := room;
      if not FDemo then
        SaveRooms(FRooms);
      if Assigned(OnStatus) then
        OnStatus(Format(_('Đã ghi %s: %d dBm (%s).'), [FRoomName, room.Rssi, RssiGradeName(room.Rssi)]));
      StartRoomBw(High(FRooms));
      if FBwTh <> nil then
        FTimer.Enabled := True;
    end
    else
      MessageDlg(_('Máy này chưa kết nối Wi-Fi – kết nối vào mạng cần khảo sát rồi ghi lại.'), mtWarning, [mbOK], 0);
    FRoomName := '';
  end;
  FillAll;
end;

procedure TWifiPanel.FillRooms;
var
  i: Integer;
  it: TListItem;
begin
  LvRoom.Items.BeginUpdate;
  try
    LvRoom.Items.Clear;
    for i := 0 to High(FRooms) do
    begin
      it := LvRoom.Items.Add;
      it.Caption := FRooms[i].Name;
      it.SubItems.Add(IntToStr(FRooms[i].Rssi));
      it.SubItems.Add(RssiGradeName(FRooms[i].Rssi));
      if FRooms[i].DownMbps > 0 then
        it.SubItems.Add(Format('%.0f / %.0f', [FRooms[i].DownMbps, FRooms[i].UpMbps]))  {noi18n}
      else if (FBwTh <> nil) and (i = FBwIdx) then
        it.SubItems.Add(_('đang đo…'))
      else
        it.SubItems.Add('');
      it.SubItems.Add(FRooms[i].Ssid + ' · ' + IntToStr(FRooms[i].Channel));
      it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', FRooms[i].When));
    end;
  finally
    LvRoom.Items.EndUpdate;
  end;
end;

procedure TWifiPanel.FillAll;
var
  i, n: Integer;
  it: TListItem;
  iss: TWifiIssues;
  sl: TStringList;
  own: string;
const
  LV: array[0..2] of string = ('·', '!', '!!');  {noi18n}
begin
  own := ConnectedSsid(FAps);
  n := 0;
  LvAp.Items.BeginUpdate;
  try
    LvAp.Items.Clear;
    for i := 0 to High(FAps) do
    begin
      if FAps[i].Band <> Band then
        Continue;
      Inc(n);
      it := LvAp.Items.Add;
      it.Caption := IfThen(FAps[i].Connected, '» ', '') + IfThen(FAps[i].Ssid = '', _('(ẩn tên)'), FAps[i].Ssid);
      it.SubItems.Add(FAps[i].Bssid);
      it.SubItems.Add(IntToStr(FAps[i].Channel));
      it.SubItems.Add(BandName(FAps[i].Band));
      it.SubItems.Add(IntToStr(EffWidth(FAps[i])) + ' MHz');  {noi18n}
      it.SubItems.Add(IfThen(FAps[i].RssiEst, '~', '') + IntToStr(FAps[i].Rssi));
      it.SubItems.Add(FAps[i].Security);
      it.SubItems.Add(FAps[i].Std);
    end;
  finally
    LvAp.Items.EndUpdate;
  end;
  if FThread = nil then
    LblInfo.Caption := Format(_('%d điểm phát ở %s'), [n, BandName(Band)]) +
      IfThen(own <> '', ' · ' + _('đang kết nối: ') + own);
  sl := TStringList.Create;
  try
    if FScanned then
    begin
      iss := AnalyzeWifi(FAps, own);
      for i := 0 to High(iss) do
      begin
        sl.Add(LV[iss[i].Level] + ' ' + iss[i].Title);
        if iss[i].Advice <> '' then
          sl.Add('   → ' + iss[i].Advice);
        sl.Add('');
      end;
      if Length(FAps) > 0 then
        sl.Add(Format(_('Kênh ít nhiễu nhất lúc này: 2.4 GHz kênh %d · 5 GHz kênh %d.'), [BestChannel(FAps, wb24, own),
          BestChannel(FAps, wb5, own)]));
      if (Length(FAps) > 0) and FAps[0].RssiEst then
        sl.Add(_('~ dBm ước tính từ % tín hiệu của NetworkManager.'));
    end;
    MAdv.Text := sl.Text;
  finally
    sl.Free;
  end;
  FillRooms;
  Pb.Invalidate;
end;

procedure TWifiPanel.ChartPaint(Sender: TObject);
var
  c: TCanvas;
  fLo, fHi, x0, x1, y0, y1, i, k, lo, hi, xl, xh, yt, ch, f, tw: Integer;
  b: TWifiBand;
  pts: array[0..3] of TPoint;
  used: array of TRect;
  rr: TRect;
  j: Integer;
  moved: Boolean;
  col: TColor;
  nm: string;

  function XF(Fr: Double): Integer;
  begin
    Result := x0 + Round((Fr - fLo) / (fHi - fLo) * (x1 - x0));
  end;

  function YD(Dbm: Integer): Integer;
  begin
    Result := y1 - Round((EnsureRange(Dbm, -100, -30) + 100) / 70 * (y1 - y0));
  end;

begin
  c := Pb.Canvas;
  c.Brush.Color := clWhite;
  c.FillRect(0, 0, Pb.Width, Pb.Height);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(8);
  b := Band;
  case b of
    wb24: begin fLo := 2397; fHi := 2497; end;
    wb5: begin fLo := 5160; fHi := 5845; end;
  else
    begin fLo := 5935; fHi := 6435; end;
  end;
  x0 := S(46);
  x1 := Pb.Width - S(14);
  y0 := S(14);
  y1 := Pb.Height - S(30);
  { lưới dBm }
  c.Pen.Color := ClrLine;
  c.Font.Color := ClrMuted;
  k := -30;
  while k >= -90 do
  begin
    c.Line(x0, YD(k), x1, YD(k));
    c.TextOut(S(6), YD(k) - c.TextHeight('0') div 2, IntToStr(k));
    Dec(k, 10);
  end;
  { vạch -67 dBm (ngưỡng tốt cho thoại / video) }
  c.Pen.Color := HexToColor('#86EFAC');  {noi18n}
  c.Pen.Style := psDash;
  c.Line(x0, YD(RSSI_GOOD), x1, YD(RSSI_GOOD));
  c.Pen.Style := psSolid;
  c.Font.Color := HexToColor('#16A34A');  {noi18n}
  nm := Format(_('%d dBm – đủ cho gọi video'), [RSSI_GOOD]);
  c.TextOut(x1 - c.TextWidth(nm), YD(RSSI_GOOD) + S(1), nm);
  { trục kênh }
  c.Pen.Color := ClrMuted;
  c.Line(x0, y1, x1, y1);
  c.Font.Color := ClrInk;
  if b = wb24 then
  begin
    for ch := 1 to 13 do
    begin
      f := 2407 + ch * 5;
      if ch in [1, 6, 11] then
        c.Font.Style := [fsBold]
      else
        c.Font.Style := [];
      c.TextOut(XF(f) - c.TextWidth(IntToStr(ch)) div 2, y1 + S(6), IntToStr(ch));
    end;
    c.Font.Style := [];
  end
  else
  begin
    ch := IfThen(b = wb5, 36, 1);
    while (ch <= IfThen(b = wb5, 165, 93)) do
    begin
      if b = wb5 then
        f := 5000 + ch * 5
      else
        f := 5950 + ch * 5;
      if (f >= fLo) and (f <= fHi) and ((b <> wb5) or (ch <= 64) or (ch >= 100)) then
        c.TextOut(XF(f) - c.TextWidth(IntToStr(ch)) div 2, y1 + S(6), IntToStr(ch));
      Inc(ch, IfThen(b = wb5, 4, 8));
      if (b = wb5) and (ch = 68) then
        ch := 100;
      if (b = wb5) and (ch = 148) then
        ch := 149;
    end;
  end;
  { điểm phát – yếu vẽ trước, mạnh vẽ sau }
  k := 0;
  used := nil;
  for i := 0 to High(FAps) do
  begin
    if FAps[i].Band <> b then
      Continue;
    WifiSpan(FAps[i], lo, hi);
    xl := XF(lo);
    xh := XF(hi);
    yt := YD(FAps[i].Rssi);
    pts[0] := Point(xl, y1);
    pts[1] := Point(xl + (xh - xl) div 6, yt);
    pts[2] := Point(xh - (xh - xl) div 6, yt);
    pts[3] := Point(xh, y1);
    if (ConnectedSsid(FAps) <> '') and (FAps[i].Ssid = ConnectedSsid(FAps)) then
      col := ClrPrimary
    else
    begin
      col := HexToColor(PALETTE[k mod Length(PALETTE)]);
      Inc(k);
    end;
    c.Pen.Color := col;
    c.Pen.Width := IfThen(FAps[i].Connected, S(3), S(2));
    c.Brush.Style := bsClear;
    c.Polyline(pts);
    nm := IfThen(FAps[i].Ssid = '', _('(ẩn tên)'), FAps[i].Ssid);
    c.Font.Color := col;
    if FAps[i].Connected then
      c.Font.Style := [fsBold];
    tw := c.TextWidth(nm);
    rr := Rect((xl + xh - tw) div 2, Max(0, yt - c.TextHeight(nm) - S(1)), 0, 0);
    rr.Right := rr.Left + tw;
    rr.Bottom := rr.Top + c.TextHeight(nm);
    // tránh đè nhãn đã vẽ: dịch xuống dưới đỉnh hình thang
    repeat
      moved := False;
      for j := 0 to High(used) do
        if (rr.Left < used[j].Right) and (used[j].Left < rr.Right) and (rr.Top < used[j].Bottom) and (used[j].Top < rr.Bottom) then
        begin
          rr := Rect(rr.Left, used[j].Bottom + 1, rr.Right, used[j].Bottom + 1 + (rr.Bottom - rr.Top));
          moved := True;
        end;
    until not moved or (rr.Top > y1);
    SetLength(used, Length(used) + 1);
    used[High(used)] := rr;
    c.TextOut(rr.Left, rr.Top, nm);
    c.Font.Style := [];
    c.Brush.Style := bsSolid;
  end;
  c.Pen.Width := 1;
  if Length(FAps) = 0 then
  begin
    c.Font.Color := ClrMuted;
    c.Font.Size := FS(10);
    c.TextOut(x0 + S(12), y0 + S(10), _('Bấm QUÉT WI-FI để xem mạng xung quanh.'));
  end;
end;

procedure TWifiPanel.ScanClick(Sender: TObject);
begin
  StartScan;
end;

procedure TWifiPanel.StartRoomBw(Idx: Integer);
var
  th: TRoomBwThread;
  host: string;
  port: Integer;
  ip: TIPv4;
begin
  host := FRoomBw;
  FRoomBw := '';
  if (host = '') or (FBwTh <> nil) then
    Exit;
  if FDemo then
  begin
    FRooms[Idx].DownMbps := 287;
    FRooms[Idx].UpMbps := 214;
    Exit;
  end;
  port := BW_PORT;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), BW_PORT);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) then
    Exit;
  th := TRoomBwThread.Create(True);
  th.FreeOnTerminate := False;
  th.Ip := ip;
  th.Port := port;
  FBwTh := th;
  FBwIdx := Idx;
  FTimer.Enabled := True;
  th.Start;
end;

procedure TWifiPanel.RoomClick(Sender: TObject);
var
  v: string;
  f: TKitDlg;
  eName, ePeer: TEdit;
  cBw: tnk_field.TCheckBox;
begin
  f := TKitDlg.Make(Self, _('Khảo sát theo phòng'), 560);
  try
    eName := f.Edit(_('Phòng / vị trí'), _('VD Phòng họp tầng 2'), '');
    cBw := f.Chk(_('Đo băng thông LAN tại phòng (5 giây mỗi chiều)'), LoadBwPeer <> '');
    ePeer := f.Edit(_('Máy chủ đo'), _('IP máy đang BẬT MÁY CHỦ ĐO (Công cụ › Đo tốc độ LAN), nên cắm dây'), LoadBwPeer);
    f.Lbl(_('Tín hiệu (dBm) cho biết sóng mạnh hay yếu; băng thông thật (Mb/s) cho biết mạng chạy nhanh đến đâu ở phòng này.'), True);
    if not f.Run(_('Ghi'), 'map-pin') then
      Exit;
    v := Trim(eName.Text);
    FRoomBw := '';
    if cBw.Checked and (Trim(ePeer.Text) <> '') then
    begin
      FRoomBw := Trim(ePeer.Text);
      if not FDemo then
        SaveBwPeer(FRoomBw);
    end;
  finally
    f.Free;
  end;
  if v = '' then
    Exit;
  FRoomName := v;
  if FDemo or (FThread <> nil) then
  begin
    if FThread = nil then
      TimerTick(nil);
  end
  else
    StartScan;
end;

procedure TWifiPanel.ClearClick(Sender: TObject);
begin
  if Length(FRooms) = 0 then
    Exit;
  if MessageDlg(_('Xoá dữ liệu khảo sát theo phòng?'), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FRooms := nil;
  if not FDemo then
    SaveRooms(FRooms);
  FillRooms;
end;

procedure TWifiPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := WifiText(FAps, FRooms);
  if Assigned(OnStatus) then
    OnStatus(_('Đã sao chép kết quả Wi-Fi.'));
end;

procedure TWifiPanel.PanelResize(Sender: TObject);
begin
  if FCp = nil then
    Exit;
  Pb.Height := EnsureRange(FCp.Height * 45 div 100, S(150), S(300));
  LvRoom.Parent.Height := EnsureRange(FRp.Height * 40 div 100, S(130), S(260));
end;

procedure TWifiPanel.BandChange(Sender: TObject);
begin
  FillAll;
end;

end.
