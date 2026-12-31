{ tNetKit – trang Bảo mật › DHCP & AP lạ (TRoguePanel): kiểm tra THỤ ĐỘNG máy chủ DHCP lạ và điểm phát Wi-Fi lạ /
  mạng giả (lõi tnk_rogue). Đọc ở luồng nền (CollectHost + ScanWifi), tự kiểm tra lại mỗi 15 phút khi app đang mở,
  cảnh báo qua OnAlerts (akRogue). }
unit tnk_rogueview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_watch, tnk_panels, tnk_wifi, tnk_rogue;

type
  TRogueThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Obs: TDhcpObsArray;
    Aps: TWifiAps;
    WifiErr: string;
  end;

  TRoguePanel = class(TPanel)
  private
    FCfg: TRogueCfg;
    FDemo: Boolean;
    FObs: TDhcpObsArray;
    FAps: TWifiAps;
    FFind: TRogueFindings;
    FWifiErr: string;
    FChecked: Boolean;
    FThread: TRogueThread;
    FTimer: TTimer;
    FNextAuto: QWord;
    BtnCheck: TTnkButton;
    LblInfo: TLabel;
    LvF, LvAp: TListView;
    MInfo: TMemo;
    procedure CheckClick(Sender: TObject);
    procedure ApproveAllClick(Sender: TObject);
    procedure ApproveApClick(Sender: TObject);
    procedure WatchClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure LvFSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvFDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure LvApDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure TimerTick(Sender: TObject);
    procedure StartCheck;
    procedure Recheck(SendAlerts: Boolean);
    procedure Fill;
    procedure SaveCfg;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_sys, tnk_model, tnk_host, tnk_formkit, tnk_services;

procedure TRogueThread.Execute;
var
  h: THostInfo;
begin
  h := CollectHost;
  try
    Obs := DhcpObsOf(h);
  finally
    h.Free;
  end;
  if Terminated then
    Exit;
  if not ScanWifi(Aps, WifiErr) then
    Aps := nil;
end;

constructor TRoguePanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp, mid: TPanel;
  pk: TSvcThreadPark;
  x: Integer;
  b: TTnkButton;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FCfg := TRogueCfg.Create;
  FCfg.Load(RogueFile);
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnCheck := MkBtn(Self, bar, _('Kiểm tra'), 'shield-check', bkPrimary, S(12), @CheckClick);
  BtnCheck.Upper := True;
  BtnCheck.FitWidth;
  x := BtnCheck.Left + BtnCheck.Width + S(6);
  b := MkBtn(Self, bar, _('Duyệt tất cả'), 'check', bkLight, x, @ApproveAllClick);
  b.Hint := _('Coi máy chủ DHCP và mọi điểm phát đang thấy với tên mạng theo dõi là của bạn (làm lần đầu, ở mạng đang bình thường).');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Duyệt điểm phát'), 'wifi', bkLight, x, @ApproveApClick);
  b.Hint := _('Duyệt điểm phát đang chọn ở bảng dưới (AP mới của bạn).');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Theo dõi…'), 'list-checks', bkLight, x, @WatchClick);
  b.Hint := _('Tên mạng Wi-Fi của bạn, máy chủ DHCP hợp lệ, điểm phát đã duyệt.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép kết quả');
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
  rp.Width := S(330);
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  MInfo := TMemo.Create(Self);
  MInfo.Parent := rp;
  MInfo.Align := alClient;
  MInfo.ReadOnly := True;
  MInfo.WordWrap := True;
  MInfo.ScrollBars := ssAutoVertical;
  MInfo.Font.Name := UIFontBody;
  MInfo.Font.Size := FS(9);
  MInfo.BorderSpacing.Around := S(8);
  mid := TPanel.Create(Self);
  mid.Parent := Self;
  mid.Align := alBottom;
  mid.Height := S(260);
  mid.BevelOuter := bvNone;
  mid.Color := ClrBg;
  l := TLabel.Create(Self);
  l.Parent := mid;
  l.Align := alTop;
  l.Caption := _('Điểm phát với tên mạng theo dõi');
  l.Font.Style := [fsBold];
  l.BorderSpacing.Left := S(12);
  l.BorderSpacing.Top := S(6);
  LvAp := MkLv(Self, mid, [_('Tên mạng'), 'BSSID', _('Kênh'), _('Tín hiệu'), _('Bảo mật'), _('Trạng thái')],  {noi18n}
    [140, 150, 60, 80, 130, 110]);
  LvAp.OnCustomDrawSubItem := @LvApDraw;
  LvF := MkLv(Self, Self, [_('Mức'), _('Phát hiện'), _('Chi tiết')], [110, 250, 400]);
  LvF.OnSelectItem := @LvFSelect;
  LvF.OnCustomDrawSubItem := @LvFDraw;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 500;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextAuto := GetTickCount64 + 40000;   // kiểm tra tự động lần đầu sau khi mở app 40 giây
  pk := TSvcThreadPark(SvcTake('rogueview'));  {noi18n}
  if pk <> nil then
  begin
    FThread := TRogueThread(pk.Th);   // luồng kiểm tra vẫn chạy từ cửa sổ trước (tnk_services)
    FNextAuto := pk.NextAuto;
    pk.Th := nil;
    pk.Free;
    if FThread <> nil then
    begin
      BtnCheck.Enabled := False;
      LblInfo.Caption := _('Đang đọc DHCP của máy này và khảo sát Wi-Fi…');
    end;
  end;
  if FDemo then
  begin
    DemoRogue(FCfg, FObs, FAps);
    FChecked := True;
    FFind := CheckRogue(FCfg, FObs, FAps);
  end;
  Fill;
end;

destructor TRoguePanel.Destroy;
var
  pk: TSvcThreadPark;
begin
  if SvcRebuilding then
  begin
    pk := TSvcThreadPark.Create;   // dựng lại cửa sổ: giữ luồng & lịch tự kiểm tra cho panel mới
    pk.Th := FThread;
    pk.NextAuto := FNextAuto;
    FThread := nil;
    SvcPark('rogueview', pk);  {noi18n}
  end;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  FCfg.Free;
  inherited Destroy;
end;

procedure TRoguePanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TRoguePanel.SaveCfg;
begin
  if not FDemo then
    FCfg.Save(RogueFile);
end;

function LevelName(Lv: Integer): string;
begin
  case Lv of
    0: Result := _('Thông tin');
    1: Result := _('Chú ý');
  else
    Result := _('Nghiêm trọng');
  end;
end;

procedure TRoguePanel.Fill;
var
  i: Integer;
  it: TListItem;
begin
  LvF.Items.BeginUpdate;
  try
    LvF.Items.Clear;
    for i := 0 to High(FFind) do
    begin
      it := LvF.Items.Add;
      it.Caption := LevelName(FFind[i].Level);
      it.SubItems.Add(FFind[i].Title);
      it.SubItems.Add(FFind[i].Detail);
      it.Data := Pointer(PtrUInt(i + 1));
    end;
  finally
    LvF.Items.EndUpdate;
  end;
  LvAp.Items.BeginUpdate;
  try
    LvAp.Items.Clear;
    for i := 0 to High(FAps) do
    begin
      if (FAps[i].Ssid = '') or (FCfg.Ssids.IndexOf(FAps[i].Ssid) < 0) then
        Continue;
      it := LvAp.Items.Add;
      it.Caption := FAps[i].Ssid;
      it.SubItems.Add(FAps[i].Bssid);
      it.SubItems.Add(IntToStr(FAps[i].Channel));
      it.SubItems.Add(IntToStr(FAps[i].Rssi) + ' dBm');  {noi18n}
      it.SubItems.Add(FAps[i].Security);
      if FCfg.ApOk.IndexOf(LowerCase(FAps[i].Bssid)) >= 0 then
        it.SubItems.Add(_('Đã duyệt'))
      else if SecRank(FAps[i].Security) = 0 then
        it.SubItems.Add(_('Nghi mạng giả'))
      else
        it.SubItems.Add(_('Chưa duyệt'));
      it.Data := Pointer(PtrUInt(i + 1));
    end;
  finally
    LvAp.Items.EndUpdate;
  end;
  if FThread = nil then
  begin
    if not FChecked then
      LblInfo.Caption := _('Chưa kiểm tra – bấm KIỂM TRA.')
    else if Length(FFind) = 0 then
      LblInfo.Caption := _('Không thấy DHCP lạ hay điểm phát lạ.')
    else
      LblInfo.Caption := Format(_('%d phát hiện'), [Length(FFind)]);
  end;
  if FChecked then
    MInfo.Text := RogueText(FCfg, FObs, FAps, FFind) + IfThen(FWifiErr <> '', LineEnding + _('Wi-Fi: ') + FWifiErr, '')
  else
    MInfo.Text := _('Kiểm tra thụ động, không cần quyền quản trị, không gửi gói lạ ra mạng:') + LineEnding + LineEnding +
      _('• Máy chủ DHCP: so máy chủ đã cấp IP cho máy này với danh sách đã duyệt – phát hiện router / modem cắm nhầm cổng LAN, máy ảo bật NAT, DHCP giả mạo.') + LineEnding +
      _('• Wi-Fi: điểm phát chưa duyệt đang phát tên mạng của bạn; cùng tên nhưng mạng mở / bảo mật yếu hơn = nghi mạng giả (evil twin).') + LineEnding + LineEnding +
      _('Lần đầu: kiểm tra ở lúc mạng bình thường rồi bấm DUYỆT TẤT CẢ.');
end;

procedure TRoguePanel.LvFSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  i: Integer;
begin
  if not Selected then
    Exit;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (i < 0) or (i > High(FFind)) then
    Exit;
  MInfo.Text := FFind[i].Title + LineEnding + LineEnding + FFind[i].Detail + LineEnding + LineEnding + FFind[i].Advice;
end;

procedure TRoguePanel.LvFDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  i: Integer;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (i < 0) or (i > High(FFind)) or (SubItem <> 1) then
    Exit;
  case FFind[i].Level of
    0: Sender.Canvas.Font.Color := ClrMuted;
    1: Sender.Canvas.Font.Color := ClrWarn;
  else
    Sender.Canvas.Font.Color := ClrDanger;
  end;
end;

procedure TRoguePanel.LvApDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  if SubItem <> 5 then
    Exit;
  if Item.SubItems[4] = _('Đã duyệt') then
    Sender.Canvas.Font.Color := ClrOk
  else if Item.SubItems[4] = _('Nghi mạng giả') then
    Sender.Canvas.Font.Color := ClrDanger
  else
    Sender.Canvas.Font.Color := ClrWarn;
end;

procedure TRoguePanel.Recheck(SendAlerts: Boolean);
var
  al: TAlertArray;
begin
  FFind := CheckRogue(FCfg, FObs, FAps);
  al := BuildRogueAlerts(FCfg, FFind);
  SaveCfg;
  Fill;
  if SendAlerts and (Length(al) > 0) and Assigned(OnAlerts) then
    OnAlerts(al, _('DHCP & AP lạ'));
end;

procedure TRoguePanel.StartCheck;
begin
  if FThread <> nil then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: dữ liệu minh hoạ, không đọc mạng thật.'));
    Exit;
  end;
  FThread := TRogueThread.Create(True);
  FThread.FreeOnTerminate := False;
  BtnCheck.Enabled := False;
  LblInfo.Caption := _('Đang đọc DHCP của máy này và khảo sát Wi-Fi…');
  AuditLog('rogue', 'check');  {noi18n}
  FThread.Start;
end;

procedure TRoguePanel.CheckClick(Sender: TObject);
begin
  StartCheck;
end;

procedure TRoguePanel.TimerTick(Sender: TObject);
begin
  if (FThread <> nil) and FThread.Finished then
  begin
    FObs := FThread.Obs;
    FAps := FThread.Aps;
    FWifiErr := FThread.WifiErr;
    FreeAndNil(FThread);
    BtnCheck.Enabled := True;
    FChecked := True;
    FCfg.NoteDhcp(FObs);
    FCfg.LastCheck := Now;
    Recheck(True);
  end;
  if (FThread = nil) and not FDemo and (GetTickCount64 >= FNextAuto) then
  begin
    FNextAuto := GetTickCount64 + 15 * 60 * 1000;
    // tự kiểm tra chỉ khi đã thiết lập (đã duyệt ít nhất một thứ) – lần đầu để người dùng chủ động
    if (FCfg.DhcpOk.Count > 0) or (FCfg.Ssids.Count > 0) then
      StartCheck;
  end;
end;

procedure TRoguePanel.ApproveAllClick(Sender: TObject);
begin
  if not FChecked then
  begin
    Say(_('Bấm KIỂM TRA trước, rồi duyệt.'));
    Exit;
  end;
  if MessageDlg(_('Coi máy chủ DHCP đang cấp IP và mọi điểm phát đang thấy với tên mạng theo dõi là của bạn?') + LineEnding +
    _('Chỉ làm khi mạng đang bình thường.'), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FCfg.ApproveAll(FObs, FAps);
  AuditLog('rogue', 'approve-all');  {noi18n}
  Recheck(False);
end;

procedure TRoguePanel.ApproveApClick(Sender: TObject);
var
  i: Integer;
begin
  if LvAp.Selected = nil then
  begin
    Say(_('Chọn một điểm phát ở bảng dưới.'));
    Exit;
  end;
  i := Integer(PtrUInt(LvAp.Selected.Data)) - 1;
  if (i < 0) or (i > High(FAps)) then
    Exit;
  FCfg.ApproveAp(FAps[i].Bssid);
  AuditLog('rogue', 'approve-ap ' + FAps[i].Bssid);  {noi18n}
  Recheck(False);
end;

procedure TRoguePanel.WatchClick(Sender: TObject);
var
  f: TKitDlg;
  mS, mD, mA: TMemo;
begin
  f := TKitDlg.Make(Self, _('Theo dõi DHCP & Wi-Fi'), 560);
  try
    mS := f.Memo(_('Tên mạng Wi-Fi của bạn (mỗi dòng một tên)'), 70, FCfg.Ssids.Text);
    mD := f.Memo(_('Máy chủ DHCP hợp lệ (mỗi dòng một IP)'), 70, FCfg.DhcpOk.Text);
    mA := f.Memo(_('Điểm phát đã duyệt (BSSID, mỗi dòng một địa chỉ)'), 110, FCfg.ApOk.Text);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    FCfg.Ssids.Text := Trim(mS.Text);
    FCfg.DhcpOk.Text := Trim(mD.Text);
    FCfg.ApOk.Text := LowerCase(Trim(mA.Text));
    AuditLog('rogue', 'edit-watch');  {noi18n}
    Recheck(False);
  finally
    f.Free;
  end;
end;

procedure TRoguePanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := RogueText(FCfg, FObs, FAps, FFind);
  Say(_('Đã sao chép kết quả.'));
end;

end.
