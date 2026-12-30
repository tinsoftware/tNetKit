{ tNetKit – Công cụ › Lệch giờ & NTP (TNtpPanel, nhóm Mạng nội bộ, TNK_TOOL=14): đo lệch giờ của MÁY NÀY so với nguồn tham
  chiếu công cộng và của thiết bị (IP / tên / dải trong phạm vi cho phép) bằng gói NTP client (lõi tnk_ntp); nút
  "Thiết bị trong lần quét" thăm dò UDP 123 các máy của lần quét gần nhất → bảng thiết bị trả lời NTP. Giám sát định kỳ
  (PRO pfSchedule – cùng luật lịch quét) → cảnh báo akNtp qua OnAlerts khi lệch ≥ ngưỡng / chưa đồng bộ. }
unit tnk_ntpview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_watch, tnk_ntp;

type
  TNtpThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Refs, Targets, Source: string;
    Port: Word;
    Threshold: Double;
    Stop: Boolean;
    Run: TNtpRun;
    Blocked, Err: string;
  end;

  TNtpPanel = class(TPanel)
  private
    FCfg: TNtpCfg;
    FTh: TNtpThread;
    FRun: TNtpRun;
    FHave, FDemo, FAuto: Boolean;
    FNextAuto: QWord;
    FTimer: TTimer;
    FBottom: TPanel;
    ETargets, ERefs: TEdit;
    SThr, SAuto: TTnkSpin;
    XAuto: TCheckBox;
    BtnRun, BtnScan: TTnkButton;
    LblLocal, LblAuto: TLabel;
    Lv: TListView;
    MNote: StdCtrls.TMemo;     // không dùng lớp chèn tnk_field (ô căn alClient)
    procedure RunClick(Sender: TObject);
    procedure ScanClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure AutoClick(Sender: TObject);
    procedure CfgChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure Start(const Targets, Source: string; IsAuto: Boolean);
    procedure Fill;
    procedure SaveCfg;
    procedure UpdateAutoLbl;
    procedure Say(const Msg: string);
    function ResOf(Item: TListItem): TNtpResult;
  protected
    procedure Resize; override;
  public
    OnStatus: TEmitProc;
    OnAlerts: procedure(const A: TAlertArray; const Context: string) of object;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_net, tnk_scan, tnk_model, tnk_jobs, tnk_pro, tnk_proform, tnk_panels;

procedure TNtpThread.Execute;
begin
  try
    Run := NtpRunCheck(Refs, Targets, Port, Threshold, Source, Blocked, Err, @Stop);
  except
    on E: Exception do
      Err := E.Message;
  end;
end;

constructor TNtpPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bar2, bottom: TPanel;
  b: TTnkButton;
  x: Integer;
  l: TLabel;
  sp: TSplitter;

  { đo chữ thật (AutoSize chưa tính lúc control chưa hiện – control đặt sau sẽ đè lên nhãn) }
  function TextW(const Cap: string): Integer;
  var
    bmp: TBitmap;
  begin
    bmp := TBitmap.Create;
    try
      bmp.Canvas.Font.Name := UIFontBody;
      bmp.Canvas.Font.Size := Font.Size;
      Result := bmp.Canvas.TextWidth(Cap);
    finally
      bmp.Free;
    end;
  end;

  function Lbl(P: TWinControl; const Cap: string; X: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := P;
    Result.Caption := Cap;
    Result.AutoSize := False;
    Result.ShowAccelChar := False;
    Result.SetBounds(X, S(16), TextW(Cap) + S(8), S(22));
  end;

begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FCfg := TNtpCfg.Create;
  if not FDemo then
    FCfg.Load(NtpFile);
  // hàng 1: đích + ĐO + thiết bị trong lần quét
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(52);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  ETargets := TEdit.Create(Self);
  ETargets.Parent := bar;
  ETargets.SetBounds(S(14), S(12), S(330), S(28));
  ETargets.TextHint := _('Router, máy chủ, camera… VD 192.168.1.1, 192.168.1.0/24');
  ETargets.Hint := _('IP, tên máy hoặc dải trong phạm vi cho phép, cách nhau dấu phẩy. Bỏ trống: chỉ đo máy này.');
  ETargets.ShowHint := True;
  ETargets.Text := FCfg.Targets;
  ETargets.OnChange := @CfgChange;
  x := ETargets.Left + ETargets.Width + S(10);
  BtnRun := MkBtn(Self, bar, _('Đo'), 'clock', bkPrimary, x, @RunClick);
  BtnRun.Upper := True;
  BtnRun.FitWidth;
  BtnRun.Top := S(9);
  x := BtnRun.Left + BtnRun.Width + S(6);
  BtnScan := MkBtn(Self, bar, _('Thiết bị trong lần quét'), 'radar', bkLight, x, @ScanClick);
  BtnScan.Top := S(9);
  BtnScan.Hint := _('Gửi một gói NTP (UDP 123) tới các máy của lần quét gần nhất – liệt kê máy nào trả lời giờ và lệch bao nhiêu.');
  BtnScan.ShowHint := True;
  x := BtnScan.Left + BtnScan.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Top := S(9);
  b.Hint := _('Sao chép kết quả');
  b.ShowHint := True;
  // hàng 2: nguồn tham chiếu · ngưỡng · giám sát định kỳ
  bar2 := TPanel.Create(Self);
  bar2.Parent := Self;
  bar2.Align := alTop;
  bar2.Top := bar.Top + bar.Height + 1;
  bar2.Height := S(50);
  bar2.BevelOuter := bvNone;
  bar2.Color := ClrBg;
  l := Lbl(bar2, _('Nguồn tham chiếu'), S(14));
  ERefs := TEdit.Create(Self);
  ERefs.Parent := bar2;
  ERefs.SetBounds(l.Left + l.Width + S(8), S(11), S(200), S(28));
  ERefs.Text := FCfg.Refs;
  ERefs.Hint := _('Máy chủ giờ công cộng để biết giờ chuẩn (mặc định pool.ntp.org, time.cloudflare.com) – đổi sang máy chủ giờ nội bộ nếu mạng chặn UDP 123 ra ngoài.');
  ERefs.ShowHint := True;
  ERefs.OnChange := @CfgChange;
  l := Lbl(bar2, _('Ngưỡng (s)'), ERefs.Left + ERefs.Width + S(14));
  SThr := TTnkSpin.Create(Self);
  SThr.Parent := bar2;
  SThr.MinValue := 1;
  SThr.MaxValue := 3600;
  SThr.Value := Max(1, Round(FCfg.Threshold));
  SThr.SetBounds(l.Left + l.Width + S(6), S(10), S(90), S(30));
  SThr.Hint := _('Lệch từ mức này trở lên là Nghiêm trọng và gửi cảnh báo. 30 s = bước mã OTP (RFC 6238); Kerberos chỉ chịu 5 phút (300 s).');
  SThr.ShowHint := True;
  SThr.OnChange := @CfgChange;
  XAuto := TCheckBox.Create(Self);
  XAuto.Parent := bar2;
  XAuto.Caption := _('Tự đo mỗi (phút)') + ProSuffix;
  XAuto.Hint := _('Đo lại định kỳ các đích ở ô trên (bỏ trống = chỉ máy này) và gửi cảnh báo khi lệch vượt ngưỡng / thiết bị chưa đồng bộ.');
  XAuto.ShowHint := True;
  XAuto.SetBounds(SThr.Left + SThr.Width + S(14), S(14), TextW(XAuto.Caption) + S(34), S(24));
  XAuto.Checked := FCfg.AutoMin > 0;
  XAuto.OnChange := @AutoClick;
  SAuto := TTnkSpin.Create(Self);
  SAuto.Parent := bar2;
  SAuto.MinValue := 5;
  SAuto.MaxValue := 1440;
  SAuto.Increment := 5;
  SAuto.Value := IfThen(FCfg.AutoMin > 0, FCfg.AutoMin, 60);
  SAuto.SetBounds(XAuto.Left + XAuto.Width + S(2), S(10), S(90), S(30));
  SAuto.OnChange := @CfgChange;
  LblAuto := Lbl(bar2, '', SAuto.Left + SAuto.Width + S(10));
  LblAuto.AutoSize := True;
  LblAuto.Font.Color := ClrMuted;
  // máy này
  LblLocal := TLabel.Create(Self);
  LblLocal.Parent := Self;
  LblLocal.Align := alTop;
  LblLocal.Top := bar2.Top + bar2.Height + 1;
  LblLocal.BorderSpacing.Left := S(14);
  LblLocal.BorderSpacing.Top := S(6);
  LblLocal.BorderSpacing.Bottom := S(6);
  LblLocal.Font.Name := UIFontHead;
  LblLocal.Font.Size := FS(12);
  LblLocal.Font.Style := [fsBold];
  LblLocal.Font.Color := ClrInk;
  LblLocal.ShowAccelChar := False;
  LblLocal.Caption := _('Bấm ĐO để xem máy này và các thiết bị lệch giờ bao nhiêu.');
  // ghi chú dưới
  bottom := TPanel.Create(Self);
  bottom.Parent := Self;
  bottom.Align := alBottom;
  bottom.Height := S(110);
  FBottom := bottom;
  bottom.BevelOuter := bvNone;
  bottom.Color := ClrBg;
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  sp.Top := bottom.Top - 1;
  MNote := StdCtrls.TMemo.Create(Self);
  MNote.Parent := bottom;
  MNote.Align := alClient;
  MNote.BorderSpacing.Around := S(12);
  MNote.ReadOnly := True;
  MNote.WordWrap := True;
  MNote.ScrollBars := ssAutoVertical;
  MNote.Font.Name := UIFontBody;
  MNote.Font.Size := FS(9);
  MNote.Color := clWhite;
  MNote.Lines.Text := _('Đo bằng gói NTP client (RFC 5905, UDP 123): offset, độ trễ, stratum, nguồn (refid), leap, root dispersion.') + LineEnding +
    _('Mốc: 128 ms – NTP bắt đầu nhảy đồng hồ (RFC 5905) · 30 s – mã OTP báo sai (RFC 6238) · 5 phút – Kerberos / đăng nhập domain lỗi (RFC 4120) · stratum 16 = chưa đồng bộ.') + LineEnding +
    _('Chỉ đo thiết bị trong phạm vi cho phép (Cài đặt › Phạm vi), mỗi lần đo ghi audit.log.');
  Lv := MkLv(Self, Self, [_('Đích'), _('Địa chỉ IP'), _('Lệch giờ chuẩn'), _('Mức'), 'Stratum', 'Refid', 'Leap', 'Offset',  {noi18n}
    _('Trễ'), _('Root disp.'), _('Nhận xét')], [160, 110, 115, 105, 65, 110, 105, 95, 70, 80, 380]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
  Lv.Parent.BorderSpacing.Left := S(12);
  Lv.Parent.BorderSpacing.Right := S(12);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 300;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextAuto := GetTickCount64 + 60 * 1000;
  if FDemo then
  begin
    ETargets.Text := '192.168.1.0/24';  {noi18n}
    FRun := DemoNtpRun;
    FHave := True;
    XAuto.Checked := True;
    SAuto.Value := 60;
    Fill;
  end
  else if FCfg.Last.When > 0 then
  begin
    FRun := FCfg.Last;
    FHave := True;
    Fill;
  end;
  UpdateAutoLbl;
end;

destructor TNtpPanel.Destroy;
begin
  if FTh <> nil then
  begin
    FTh.Stop := True;
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  FCfg.Free;
  inherited Destroy;
end;

procedure TNtpPanel.Resize;
begin
  inherited Resize;
  // màn thấp (1280×620): khung ghi chú nhỏ lại để bảng còn chỗ
  if FBottom <> nil then
    FBottom.Height := EnsureRange(ClientHeight div 5, S(56), S(150));
end;

procedure TNtpPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TNtpPanel.SaveCfg;
begin
  if FDemo then
    Exit;
  FCfg.Save(NtpFile);
end;

procedure TNtpPanel.CfgChange(Sender: TObject);
begin
  FCfg.Targets := Trim(ETargets.Text);
  FCfg.Refs := Trim(ERefs.Text);
  if FCfg.Refs = '' then
    FCfg.Refs := NTP_DEF_REFS;
  FCfg.Threshold := SThr.Value;
  if XAuto.Checked then
    FCfg.AutoMin := SAuto.Value;
  SaveCfg;
  UpdateAutoLbl;
end;

procedure TNtpPanel.AutoClick(Sender: TObject);
begin
  if XAuto.Checked and not NtpAutoAllowed then
  begin
    XAuto.Checked := False;
    ProLockedDlg(pfSchedule);
    Exit;
  end;
  if XAuto.Checked then
    FCfg.AutoMin := SAuto.Value
  else
    FCfg.AutoMin := 0;
  FNextAuto := GetTickCount64 + 5000;
  SaveCfg;
  UpdateAutoLbl;
end;

procedure TNtpPanel.UpdateAutoLbl;
begin
  if FCfg.AutoMin <= 0 then
    LblAuto.Caption := ''
  else if Trim(ETargets.Text) = '' then
    LblAuto.Caption := _('Theo dõi máy này')
  else
    LblAuto.Caption := Format(_('Theo dõi: %s'), [Trim(ETargets.Text)]);
end;

procedure TNtpPanel.Start(const Targets, Source: string; IsAuto: Boolean);
begin
  if FTh <> nil then
    Exit;
  FTh := TNtpThread.Create(True);
  FTh.FreeOnTerminate := False;
  FTh.Refs := FCfg.Refs;
  FTh.Targets := Targets;
  FTh.Port := FCfg.Port;
  FTh.Threshold := SThr.Value;
  FTh.Source := Source;
  FAuto := IsAuto;
  BtnRun.Enabled := False;
  BtnScan.Enabled := False;
  if not IsAuto then
    Say(_('Đang đo lệch giờ…'));
  FTh.Start;
end;

procedure TNtpPanel.RunClick(Sender: TObject);
var
  blocked: string;
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  CfgChange(nil);
  // báo phạm vi trước (lõi cũng chặn)
  if (Trim(ETargets.Text) <> '') and (Pos('/', ETargets.Text) + Pos('-', ETargets.Text) > 0) and
    not CheckScope(ETargets.Text, Store.Settings, blocked) then
  begin
    Say(Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]));
    Exit;
  end;
  Start(Trim(ETargets.Text), 'app', False);  {noi18n}
end;

procedure TNtpPanel.ScanClick(Sender: TObject);
var
  devs: TDeviceArray;
  t, ips: string;
  w: TDateTime;
  i: Integer;
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  devs := LoadLastScan('', t, w);
  if devs = nil then
  begin
    Say(_('Chưa có lần quét nào được lưu.'));
    Exit;
  end;
  ips := '';
  try
    for i := 0 to High(devs) do
      if devs[i].Alive and (i < NTP_SWEEP_MAX) then
        ips := ips + IfThen(ips <> '', ',', '') + IpToStr(devs[i].Ip);
  finally
    FreeDevices(devs);
  end;
  if ips = '' then
    Exit;
  CfgChange(nil);
  Say(Format(_('Thăm dò NTP %d thiết bị của lần quét %s…'), [WordCount(ips, [',']), t]));
  // > 3 IP → NtpRunCheck thăm dò một lượt
  Start(ips, 'app-scan', False);  {noi18n}
end;

procedure TNtpPanel.TimerTick(Sender: TObject);
var
  al: TAlertArray;
begin
  if (FTh <> nil) and FTh.Finished then
  begin
    FTh.WaitFor;
    BtnRun.Enabled := True;
    BtnScan.Enabled := True;
    if FTh.Blocked <> '' then
      Say(FTh.Err)
    else
    begin
      FRun := FTh.Run;
      FHave := True;
      FCfg.Last := FRun;
      al := BuildNtpAlerts(FCfg, FRun);
      SaveCfg;
      Fill;
      if FTh.Err <> '' then
        Say(FTh.Err)
      else if not FAuto then
        Say(NtpLocalText(FRun) + ' · ' + Format(_('%d thiết bị trả lời NTP'), [Length(FRun.Targets)]));
      // cảnh báo: lượt tự động luôn gửi; lượt bấm tay chỉ báo trên màn hình (tránh gửi trùng khi đang xem)
      if FAuto and (Length(al) > 0) and Assigned(OnAlerts) then
        OnAlerts(al, _('Lệch giờ & NTP'));
    end;
    FreeAndNil(FTh);
  end;
  // giám sát định kỳ (PRO pfSchedule): chạy cả khi trang không hiện
  if (FTh = nil) and not FDemo and (FCfg.AutoMin > 0) and (GetTickCount64 >= FNextAuto) then
  begin
    FNextAuto := GetTickCount64 + QWord(FCfg.AutoMin) * 60 * 1000;
    if NtpAutoAllowed then
      Start(FCfg.Targets, 'app-auto', True);  {noi18n}
  end;
end;

function TNtpPanel.ResOf(Item: TListItem): TNtpResult;
var
  k: PtrInt;
begin
  Result := Default(TNtpResult);
  if (Item = nil) or (Item.Data = nil) then
    Exit;
  k := PtrInt(Item.Data);
  if k > 0 then
    Result := FRun.Targets[k - 1]
  else
    Result := FRun.Refs[-k - 1];
end;

procedure TNtpPanel.Fill;

  procedure AddRow(const R: TNtpResult; Key: PtrInt);
  var
    it: TListItem;
    k: Integer;
  begin
    it := Lv.Items.Add;
    it.Caption := R.Target;
    it.SubItems.Add(R.Ip);
    if R.Ok then
      it.SubItems.Add(IfThen(R.HasSkew, NtpSecText(R.Skew), '–'))
    else
      it.SubItems.Add('–');
    if R.IsRef then
      it.SubItems.Add(_('Tham chiếu'))
    else if not R.Ok then
      it.SubItems.Add(_('Không trả lời'))
    else
      it.SubItems.Add(NtpLevelName(R.Level));
    if R.Ok then
    begin
      it.SubItems.Add(IntToStr(R.Stratum));
      it.SubItems.Add(R.RefId);
      it.SubItems.Add(LeapText(R.Leap));
      it.SubItems.Add(NtpSecText(R.Offset));
      it.SubItems.Add(FormatFloat('0.0', R.Delay * 1000) + ' ms');  {noi18n}
      it.SubItems.Add(FormatFloat('0.000', R.RootDisp));
    end
    else
      for k := 1 to 6 do
        it.SubItems.Add('–');
    it.SubItems.Add(R.Note);
    it.Data := Pointer(Key);
  end;

var
  i: Integer;
  lvl: Integer;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    if FHave then
    begin
      for i := 0 to High(FRun.Targets) do
        AddRow(FRun.Targets[i], i + 1);
      for i := 0 to High(FRun.Refs) do
        AddRow(FRun.Refs[i], -(i + 1));
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if not FHave then
    Exit;
  LblLocal.Caption := NtpLocalText(FRun);
  lvl := 0;
  if FRun.LocalOk then
  begin
    if Abs(FRun.LocalOffset) >= FRun.Threshold then
      lvl := 2
    else if Abs(FRun.LocalOffset) > NTP_STEPT then
      lvl := 1;
  end;
  case lvl of
    2: LblLocal.Font.Color := ClrDanger;
    1: LblLocal.Font.Color := ClrWarn;
  else
    LblLocal.Font.Color := ClrOk;
  end;
  if not FRun.LocalOk then
    LblLocal.Font.Color := ClrMuted;
  // chọn thiết bị nặng nhất để khung dưới giải thích ngay
  for i := 0 to Lv.Items.Count - 1 do
    if (PtrInt(Lv.Items[i].Data) > 0) and (ResOf(Lv.Items[i]).Level = NtpWorst(FRun)) and (NtpWorst(FRun) > 0) then
    begin
      Lv.Items[i].Selected := True;
      Lv.Items[i].MakeVisible(False);
      Break;
    end;
end;

procedure TNtpPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  r: TNtpResult;
  t, imp: string;
  v: Double;
begin
  if not Selected or (Item = nil) or (Item.Data = nil) then
    Exit;
  r := ResOf(Item);
  t := r.Target + IfThen(r.Ip <> '', ' (' + r.Ip + ')', '');
  if not r.Ok then
    t := t + LineEnding + r.Err
  else
  begin
    t := t + LineEnding + Format(_('Offset %s · trễ %s ms · stratum %d · refid %s · leap: %s · root delay %s s · root dispersion %s s · NTPv%d'),
      [NtpSecText(r.Offset), FormatFloat('0.0', r.Delay * 1000), r.Stratum, r.RefId, LeapText(r.Leap),
      FormatFloat('0.000', r.RootDelay), FormatFloat('0.000', r.RootDisp), r.Version]);
    if r.HasSkew then
    begin
      v := r.Skew;
      t := t + LineEnding + Format(_('So với giờ chuẩn: %s (%s)'), [NtpSecText(v), IfThen(v > 0, _('nhanh hơn'), _('chậm hơn'))]);
    end
    else
      v := r.Offset;
    t := t + LineEnding + r.Note;
    imp := NtpImpactText(Abs(v));
    if (imp <> '') and (r.Stratum < 16) then
      t := t + LineEnding + TrimRight(imp);
    if r.Level >= 1 then
      t := t + LineEnding + _('Cách sửa: đặt thiết bị lấy giờ từ một máy chủ NTP đáng tin (router / máy chủ domain / pool.ntp.org), mở UDP 123 ra ngoài cho máy chủ đó, kiểm tra múi giờ và pin CMOS / RTC.');
  end;
  MNote.Lines.Text := t;
end;

procedure TNtpPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  r: TNtpResult;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  r := ResOf(Item);
  if r.IsRef and (SubItem <> 2) then
    Sender.Canvas.Font.Color := ClrMuted
  else if (SubItem = 2) or (SubItem = 3) then
  begin
    if not r.Ok then
      Sender.Canvas.Font.Color := ClrMuted
    else
      case r.Level of
        2: Sender.Canvas.Font.Color := ClrDanger;
        1: Sender.Canvas.Font.Color := ClrWarn;
      else
        Sender.Canvas.Font.Color := ClrOk;
      end;
    if SubItem = 3 then
      Sender.Canvas.Font.Style := [fsBold];
  end;
end;

procedure TNtpPanel.CopyClick(Sender: TObject);
begin
  if not FHave then
    Exit;
  Clipboard.AsText := NtpRunText(FRun);
  Say(_('Đã sao chép kết quả.'));
end;

end.
