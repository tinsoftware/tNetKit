{ tNetKit – Máy này › Nguồn & đánh thức (lõi tnk_power):
  · TPwPlansPanel – Hẹn giờ: danh sách hẹn giờ ngủ / ngủ đông + dậy, Thêm…, NGỦ NGAY & DẬY LÚC…, Bật / tắt, Xoá, nhật ký ngủ / dậy.
  · TPwCheckPanel – Kiểm tra: điều kiện hẹn giờ đánh thức + Wake-on-LAN cho máy này, nút Sửa (qua tnk_admin – hỏi lại, hiện lệnh).
  · TPwWakersPanel – Ai đánh thức máy?: lần dậy gần đây + nguồn, thiết bị được phép đánh thức (Không cho đánh thức…), hẹn giờ
    đánh thức đang có.
  · TWolSchedPanel – Công cụ › Wake-on-LAN › Lịch: gửi magic packet tới máy khác theo giờ (PRO pfPowerSched).
  Đọc thông tin nguồn ở luồng nền (powercfg / wevtutil chậm vài giây). }
unit tnk_powerview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils, Menus,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_menu, tnk_host, tnk_admin, tnk_power;

type
  TRunActEvent2 = procedure(const A: TAdminAction) of object;
  THostFunc = function: THostInfo of object;
  THostFuncStr = function: string of object;

  TPwReadThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Info: TPowerInfo;
    Done: Boolean;
  end;

  TPwPlansPanel = class(TPanel)
  private
    FDemo: Boolean;
    FPlans: TPowerPlanArray;
    Lv: TListView;
    MLog: TMemo;
    LblInfo: TLabel;
    FCountdown: Integer;
    FCdMode: TPowerMode;
    FTimer: TTimer;
    procedure Fill;
    procedure AddClick(Sender: TObject);
    procedure NowClick(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    function SelIndex: Integer;
    function EditPlan(var P: TPowerPlan; const Title: string): Boolean;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    OnRunAct: TRunActEvent2;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    procedure Reload;
  end;

  TPwCheckPanel = class(TPanel)
  private
    FDemo: Boolean;
    FChecks: TPowerCheckArray;
    Lv: TListView;
    MDet: TMemo;
    BtnFix: TTnkButton;
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure FixClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
  public
    OnRunAct: TRunActEvent2;
    OnRefresh: TNotifyEvent;
    GetHost: THostFunc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    procedure SetInfo(const P: TPowerInfo; H: THostInfo);
  end;

  TPwWakersPanel = class(TPanel)
  private
    FInfo: TPowerInfo;
    LvWake, LvDev: TListView;
    MTimers: TMemo;
    procedure DevOffClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
  public
    OnRunAct: TRunActEvent2;
    OnRefresh: TNotifyEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    procedure SetInfo(const P: TPowerInfo);
  end;

  TWolSchedPanel = class(TPanel)
  private
    FDemo: Boolean;
    FJobs: TWolJobArray;
    Lv: TListView;
    FTimer: TTimer;
    LblInfo: TLabel;
    procedure Fill;
    procedure AddClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure TimerTick(Sender: TObject);
  public
    OnLog: TEmitProc;
    GetMac, GetBcast: THostFuncStr;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
  end;

implementation

uses
  DateUtils, tnk_i18n, tnk_sys, tnk_brand, tnk_model, tnk_pro, tnk_proform, tnk_panels, tnk_formkit, tnk_net, tnk_oui;

{ ---------- luồng đọc ---------- }

procedure TPwReadThread.Execute;
begin
  try
    Info := ReadPowerInfo(True);
  except
    Info := Default(TPowerInfo);
  end;
  Done := True;
end;

function BarPanel(AOwner: TComponent; P: TWinControl): TPanel;
begin
  Result := TPanel.Create(AOwner);
  Result.Parent := P;
  Result.Align := alTop;
  Result.Height := S(50);
  Result.BevelOuter := bvNone;
  Result.Color := ClrBg;
end;

function Right_(C: TControl): Integer;
begin
  Result := C.Left + C.Width + S(6);
end;

function MkMemo(AOwner: TComponent; P: TWinControl): TMemo;
begin
  Result := TMemo.Create(AOwner);
  Result.Parent := P;
  Result.Align := alClient;
  Result.ReadOnly := True;
  Result.WordWrap := True;
  Result.ScrollBars := ssAutoVertical;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.BorderSpacing.Around := S(6);
end;

function BottomBox(AOwner: TComponent; P: TWinControl; H: Integer): TPanel;
var
  sp: TSplitter;
begin
  Result := TPanel.Create(AOwner);
  Result.Parent := P;
  Result.Align := alBottom;
  Result.Height := H;
  Result.BevelOuter := bvNone;
  Result.Color := ClrBg;
  sp := TSplitter.Create(AOwner);
  sp.Parent := P;
  sp.Align := alBottom;
end;

{ ---------- Hẹn giờ ---------- }

constructor TPwPlansPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bot: TPanel;
  b: TTnkButton;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  bar := BarPanel(Self, Self);
  b := MkBtn(Self, bar, _('Thêm hẹn giờ…'), 'calendar-plus', bkPrimary, S(12), @AddClick);
  b := MkBtn(Self, bar, _('Ngủ ngay, dậy lúc…'), 'power', bkLight, Right_(b), @NowClick);
  b.Hint := _('Cho máy ngủ đông / ngủ ngay bây giờ và tự bật lại lúc bạn chọn.');
  b.ShowHint := True;
  b := MkBtn(Self, bar, _('Bật / tắt'), 'check', bkLight, Right_(b), @ToggleClick);
  b := MkBtn(Self, bar, _('Xoá'), 'trash-2', bkLight, Right_(b), @DelClick);
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.ShowAccelChar := False;
  LblInfo.Font.Color := ClrMuted;
  LblInfo.SetBounds(Right_(b) + S(8), S(17), S(700), S(20));
  bot := BottomBox(Self, Self, S(190));
  MLog := MkMemo(Self, bot);
  Lv := MkLv(Self, Self, [_('Tên'), _('Ngủ'), _('Dậy lúc'), _('Lặp lại'), _('Lần tới'), _('Khi dậy'), _('Trạng thái')],
    [200, 150, 80, 160, 120, 110, 100]);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 1000;
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;
  Reload;
end;

procedure TPwPlansPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TPwPlansPanel.Reload;
var
  sl: TStringList;
begin
  if FDemo then
  begin
    SetLength(FPlans, 2);
    FPlans[0] := Default(TPowerPlan);
    FPlans[0].Id := 'p1';  {noi18n}
    FPlans[0].Name := _('Máy văn phòng');
    FPlans[0].SleepAt := '22:30';  {noi18n}
    FPlans[0].WakeAt := '07:30';  {noi18n}
    FPlans[0].Days := $1F;
    FPlans[0].OpenApp := True;
    FPlans[0].Enabled := True;
    FPlans[1] := Default(TPowerPlan);
    FPlans[1].Id := 'p2';  {noi18n}
    FPlans[1].Name := _('Tải bản cập nhật cuối tuần');
    FPlans[1].Mode := pmSleep;
    FPlans[1].WakeAt := '02:00';  {noi18n}
    FPlans[1].Days := $60;
    FPlans[1].Enabled := False;
  end
  else
    FPlans := LoadPlans;
  Fill;
  sl := PowerLogLines(30);
  try
    MLog.Lines.Text := _('Nhật ký ngủ / dậy của tNetKit (mới nhất trước):') + LineEnding + sl.Text +
      LineEnding + _('Lưu ý: máy đã Tắt (Shut down) thì không tự bật được – dùng Wake-on-LAN từ máy khác hoặc "Power On By RTC" trong BIOS.') +
      LineEnding + _('Hẹn giờ nằm trong Task Scheduler (thư mục tinsoftware) nên tắt tNetKit vẫn chạy.');
  finally
    sl.Free;
  end;
end;

procedure TPwPlansPanel.Fill;
var
  i: Integer;
  it: TListItem;
  nx: TDateTime;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FPlans) do
      with FPlans[i] do
      begin
        it := Lv.Items.Add;
        it.Caption := Name;
        it.SubItems.Add(IfThen(SleepAt <> '', ModeText(Mode) + ' ' + SleepAt, '—'));
        it.SubItems.Add(WakeAt);
        it.SubItems.Add(DaysText(Days) + IfThen(Days = 0, ' ' + Date, ''));
        nx := NextWake(FPlans[i], Now);
        if Enabled and (nx > 0) then
          it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', nx))  {noi18n}
        else
          it.SubItems.Add('—');
        it.SubItems.Add(IfThen(OpenApp, _('Mở tNetKit'), '—'));
        it.SubItems.Add(IfThen(Enabled, _('Đang bật'), _('Đang tắt')));
      end;
  finally
    Lv.Items.EndUpdate;
  end;
  LblInfo.Caption := Format(_('%d hẹn giờ'), [Length(FPlans)]);
end;

function TPwPlansPanel.SelIndex: Integer;
begin
  if Lv.Selected = nil then
    Result := -1
  else
    Result := Lv.Selected.Index;
end;

function TPwPlansPanel.EditPlan(var P: TPowerPlan; const Title: string): Boolean;
var
  d: TKitDlg;
  eName, eSleep, eWake, eDate: TEdit;
  cMode, cRep: TTnkCombo;
  xSleep, xOpen: TCheckBox;
  rep: Integer;
begin
  Result := False;
  d := TKitDlg.Make(Self, Title, 560);
  try
    d.Lbl(_('Windows tạo tác vụ "Wake the computer to run this task" – đến giờ máy tự dậy, kể cả khi đã tắt tNetKit.'), True);
    eName := d.Edit(_('Tên'), '', P.Name);
    cMode := d.Combo(_('Chế độ'), [_('Ngủ đông (Hibernate) – an toàn khi mất điện'), _('Ngủ (Sleep) – dậy nhanh')], Ord(P.Mode));
    xSleep := d.Chk(_('Tự cho máy ngủ lúc'), P.SleepAt <> '');
    eSleep := d.Edit(_('Giờ ngủ (HH:MM)'), '', IfThen(P.SleepAt <> '', P.SleepAt, '22:30'));  {noi18n}
    eWake := d.Edit(_('Giờ dậy (HH:MM)'), '', IfThen(P.WakeAt <> '', P.WakeAt, '07:30'));  {noi18n}
    if P.Days = 0 then
      rep := 0
    else if P.Days and $7F = $7F then
      rep := 1
    else if P.Days and $7F = $1F then
      rep := 2
    else if P.Days and $7F = $60 then
      rep := 3
    else
      rep := 1;
    cRep := d.Combo(_('Lặp lại'), [_('Một lần'), _('Hằng ngày') + ProSuffix, _('Thứ Hai – Thứ Sáu') + ProSuffix,
      _('Thứ Bảy, Chủ nhật') + ProSuffix], rep);
    eDate := d.Edit(_('Ngày dậy (một lần)'), 'yyyy-mm-dd', IfThen(P.Date <> '', P.Date,  {noi18n}
      FormatDateTime('yyyy-mm-dd', Date + 1)));  {noi18n}
    xOpen := d.Chk(_('Dậy xong mở tNetKit'), P.OpenApp);
    if not d.Run(_('Lưu'), 'check') then
      Exit;
    if not ValidHM(Trim(eWake.Text)) or (xSleep.Checked and not ValidHM(Trim(eSleep.Text))) then
    begin
      MessageDlg(AppName, _('Giờ phải dạng HH:MM (VD 07:30).'), mtWarning, [mbOK], 0);
      Exit;
    end;
    P.Name := Trim(eName.Text);
    P.Mode := TPowerMode(cMode.ItemIndex);
    P.SleepAt := IfThen(xSleep.Checked, Trim(eSleep.Text), '');
    P.WakeAt := Trim(eWake.Text);
    case cRep.ItemIndex of
      1: P.Days := $7F;
      2: P.Days := $1F;
      3: P.Days := $60;
    else
      P.Days := 0;
    end;
    P.Date := Trim(eDate.Text);
    P.OpenApp := xOpen.Checked;
    if (P.Days <> 0) and not ProAllowed(pfPowerSched) then
    begin
      ProLockedDlg(pfPowerSched);
      Exit;
    end;
    Result := True;
  finally
    d.Free;
  end;
end;

procedure TPwPlansPanel.AddClick(Sender: TObject);
var
  p: TPowerPlan;
  err: string;
begin
  p := Default(TPowerPlan);
  p.Enabled := True;
  if not EditPlan(p, _('Thêm hẹn giờ ngủ / dậy')) then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  p.Id := NewPlanId(FPlans);
  if p.Name = '' then
    p.Name := p.Id;
  if not ApplyPlan(p, err) then
  begin
    MessageDlg(AppName, _('Không đặt được hẹn giờ: ') + err, mtWarning, [mbOK], 0);
    Exit;
  end;
  SetLength(FPlans, Length(FPlans) + 1);
  FPlans[High(FPlans)] := p;
  SavePlans(FPlans);
  AuditLog('power-plan', p.Id + ' ' + PlanText(p));  {noi18n}
  Say(_('Đã đặt hẹn giờ: ') + PlanText(p));
  Reload;
end;

procedure TPwPlansPanel.NowClick(Sender: TObject);
var
  d: TKitDlg;
  eWake: TEdit;
  cMode: TTnkCombo;
  p: TPowerPlan;
  t: TDateTime;
  err: string;
begin
  d := TKitDlg.Make(Self, _('Ngủ ngay, dậy lúc…'), 520);
  try
    d.Lbl(_('Lưu việc đang làm trước. Máy sẽ ngủ sau 15 giây đếm ngược (bấm lại nút để huỷ).'), True);
    cMode := d.Combo(_('Chế độ'), [_('Ngủ đông (Hibernate)'), _('Ngủ (Sleep)')], 0);
    eWake := d.Edit(_('Dậy lúc (HH:MM)'), '', FormatDateTime('hh:nn', IncHour(Now, 1)));  {noi18n}
    if not d.Run(_('Ngủ ngay'), 'power') then
      Exit;
    if not ValidHM(Trim(eWake.Text)) then
    begin
      MessageDlg(AppName, _('Giờ phải dạng HH:MM (VD 07:30).'), mtWarning, [mbOK], 0);
      Exit;
    end;
    t := Date + EncodeTime(StrToInt(Copy(Trim(eWake.Text), 1, 2)), StrToInt(Copy(Trim(eWake.Text), 4, 2)), 0, 0);
    if t <= IncMinute(Now, 1) then
      t := t + 1;
    if FDemo then
    begin
      Say(_('Bản mẫu: không thực hiện thao tác.'));
      Exit;
    end;
    {$IFDEF WINDOWS}
    p := Default(TPowerPlan);
    p.Id := 'now';  {noi18n}
    p.Name := _('Ngủ ngay');
    p.WakeAt := FormatDateTime('hh:nn', t);  {noi18n}
    p.Date := FormatDateTime('yyyy-mm-dd', t);  {noi18n}
    p.Enabled := True;
    if not ApplyPlan(p, err) then
    begin
      MessageDlg(AppName, _('Không đặt được hẹn giờ: ') + err, mtWarning, [mbOK], 0);
      Exit;
    end;
    FCdMode := TPowerMode(cMode.ItemIndex);
    FCountdown := 15;
    FTimer.Enabled := True;
    Say(Format(_('Máy sẽ %s sau %d giây, tự dậy lúc %s.'), [LowerCase(ModeText(FCdMode)), FCountdown,
      FormatDateTime('hh:nn dd"/"mm', t)]));  {noi18n}
    {$ELSE}
    if Assigned(OnRunAct) then
      OnRunAct(ActSleepUntil(cMode.ItemIndex = 0, t));
    {$ENDIF}
    if err <> '' then;
  finally
    d.Free;
  end;
end;

procedure TPwPlansPanel.TimerTick(Sender: TObject);
var
  e: string;
begin
  Dec(FCountdown);
  if FCountdown > 0 then
  begin
    Say(Format(_('Máy sẽ %s sau %d giây…'), [LowerCase(ModeText(FCdMode)), FCountdown]));
    Exit;
  end;
  FTimer.Enabled := False;
  AuditLog('power-sleep', ModeText(FCdMode));  {noi18n}
  PowerLog('sleep', 'now', ModeText(FCdMode));  {noi18n}
  e := SleepNow(FCdMode);
  if e <> '' then
    MessageDlg(AppName, _('Không cho máy ngủ được: ') + e, mtWarning, [mbOK], 0);
end;

procedure TPwPlansPanel.ToggleClick(Sender: TObject);
var
  i: Integer;
  err: string;
begin
  if FTimer.Enabled then
  begin
    FTimer.Enabled := False;
    Say(_('Đã huỷ ngủ ngay.'));
    Exit;
  end;
  i := SelIndex;
  if (i < 0) or FDemo then
    Exit;
  FPlans[i].Enabled := not FPlans[i].Enabled;
  if FPlans[i].Enabled then
    ApplyPlan(FPlans[i], err)
  else
    RemovePlanTasks(FPlans[i].Id, err);
  SavePlans(FPlans);
  Reload;
end;

procedure TPwPlansPanel.DelClick(Sender: TObject);
var
  i: Integer;
  err: string;
begin
  i := SelIndex;
  if (i < 0) or FDemo then
    Exit;
  if MessageDlg(AppName, Format(_('Xoá hẹn giờ "%s"?'), [FPlans[i].Name]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  RemovePlanTasks(FPlans[i].Id, err);
  AuditLog('power-plan-remove', FPlans[i].Id);  {noi18n}
  Delete(FPlans, i, 1);
  SavePlans(FPlans);
  Reload;
end;

{ ---------- Kiểm tra ---------- }

constructor TPwCheckPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bot: TPanel;
  b: TTnkButton;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  bar := BarPanel(Self, Self);
  b := MkBtn(Self, bar, _('Làm mới'), 'refresh-cw', bkLight, S(12), @RefreshClick);
  BtnFix := MkBtn(Self, bar, _('Sửa'), 'wrench', bkPrimary, Right_(b), @FixClick);
  BtnFix.Enabled := False;
  bot := BottomBox(Self, Self, S(140));
  MDet := MkMemo(Self, bot);
  MDet.Text := _('Chọn một dòng để xem chi tiết. Dòng có nút Sửa: tNetKit hiện đúng lệnh sẽ chạy rồi mới xin quyền quản trị.');
  Lv := MkLv(Self, Self, [_('Mục'), _('Kết quả'), _('Chi tiết')], [270, 110, 700]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
end;

procedure TPwCheckPanel.SetInfo(const P: TPowerInfo; H: THostInfo);
var
  w: TPowerCheckArray;
  i: Integer;
  it: TListItem;
begin
  FChecks := PowerChecks(P);
  w := WolChecks(H, P);
  for i := 0 to High(w) do
  begin
    SetLength(FChecks, Length(FChecks) + 1);
    FChecks[High(FChecks)] := w[i];
  end;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FChecks) do
    begin
      it := Lv.Items.Add;
      it.Caption := IfThen(Copy(FChecks[i].Key, 1, 4) = 'wol-', 'Wake-on-LAN · ', '') + FChecks[i].Title;  {noi18n}
      if FChecks[i].Key = 'faststartup' then  {noi18n}
        it.Caption := 'Wake-on-LAN · ' + FChecks[i].Title;  {noi18n}
      it.SubItems.Add(CheckLevelText(FChecks[i].Level) + IfThen(FChecks[i].Fix <> '', ' · ' + _('sửa được'), ''));
      it.SubItems.Add(FChecks[i].Detail);
    end;
  finally
    Lv.Items.EndUpdate;
  end;
end;

procedure TPwCheckPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  Sender.Canvas.Font.Color := ClrText;
  if (SubItem <> 1) or (Item.Index > High(FChecks)) then
    Exit;
  case FChecks[Item.Index].Level of
    0: Sender.Canvas.Font.Color := ClrOk;
    1: Sender.Canvas.Font.Color := ClrWarn;
    2: Sender.Canvas.Font.Color := ClrDanger;
  else
    Sender.Canvas.Font.Color := ClrMuted;
  end;
end;

procedure TPwCheckPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not Selected or (Item = nil) or (Item.Index > High(FChecks)) then
    Exit;
  MDet.Text := FChecks[Item.Index].Title + LineEnding + CheckLevelText(FChecks[Item.Index].Level) + LineEnding + LineEnding +
    FChecks[Item.Index].Detail;
  BtnFix.Enabled := FChecks[Item.Index].Fix <> '';
end;

procedure TPwCheckPanel.FixClick(Sender: TObject);
var
  f, kw, val: string;
  h: THostInfo;
  i: Integer;
  a: THostAdapter;
begin
  if (Lv.Selected = nil) or (Lv.Selected.Index > High(FChecks)) or not Assigned(OnRunAct) then
    Exit;
  f := FChecks[Lv.Selected.Index].Fix;
  if f = '' then
    Exit;
  if StartsStr('nic:', f) then  {noi18n}
  begin
    kw := Copy(f, 5, Pos('=', f) - 5);
    val := Copy(f, Pos('=', f) + 1, 10);
    h := nil;
    if Assigned(GetHost) then
      h := GetHost();
    a := nil;
    if h <> nil then
      for i := 0 to High(h.Adapters) do
        if (h.Adapters[i].Kind = akEthernet) and ((a = nil) or (h.Adapters[i].State = asUp)) then
          if (a = nil) or (a.State <> asUp) then
            a := h.Adapters[i];
    if a = nil then
      Exit;
    OnRunAct(ActAdvSet(a, kw, val, IfThen(val = '1', _('Bật'), _('Tắt'))));
  end
  else
    OnRunAct(ActPowerFix(f));
end;

procedure TPwCheckPanel.RefreshClick(Sender: TObject);
begin
  if Assigned(OnRefresh) then
    OnRefresh(Self);
end;

{ ---------- Ai đánh thức máy? ---------- }

constructor TPwWakersPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  bar, mid, bot: TPanel;
  b: TTnkButton;
  l: TLabel;

  function Head(P: TWinControl; const Cap: string): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := P;
    Result.Align := alTop;
    Result.Caption := Cap;
    Result.Font.Style := [fsBold];
    Result.BorderSpacing.Left := S(12);
    Result.BorderSpacing.Top := S(6);
  end;

begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  bar := BarPanel(Self, Self);
  b := MkBtn(Self, bar, _('Làm mới'), 'refresh-cw', bkLight, S(12), @RefreshClick);
  b := MkBtn(Self, bar, _('Không cho thiết bị này đánh thức…'), 'x', bkLight, Right_(b), @DevOffClick);
  b.Hint := _('Chọn thiết bị ở bảng giữa (VD chuột, card mạng hay làm máy tự bật).');
  b.ShowHint := True;
  bot := BottomBox(Self, Self, S(150));
  Head(bot, _('Hẹn giờ đánh thức đang có (powercfg /waketimers)'));
  MTimers := MkMemo(Self, bot);
  mid := BottomBox(Self, Self, S(170));
  Head(mid, _('Thiết bị được phép đánh thức máy'));
  LvDev := MkLv(Self, mid, [_('Thiết bị')], [600]);
  l := Head(Self, _('Lần dậy gần đây'));
  l.Top := bar.Top + bar.Height + 1;
  LvWake := MkLv(Self, Self, [_('Dậy lúc'), _('Ngủ từ'), _('Nguồn đánh thức')], [140, 140, 700]);
end;

procedure TPwWakersPanel.SetInfo(const P: TPowerInfo);
var
  i: Integer;
  it: TListItem;
begin
  FInfo := P;
  LvWake.Items.BeginUpdate;
  try
    LvWake.Items.Clear;
    for i := 0 to High(P.Wakes) do
    begin
      it := LvWake.Items.Add;
      it.Caption := FormatDateTime('dd"/"mm hh:nn', P.Wakes[i].WakeTime);  {noi18n}
      it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', P.Wakes[i].SleepTime));  {noi18n}
      it.SubItems.Add(P.Wakes[i].Source);
    end;
  finally
    LvWake.Items.EndUpdate;
  end;
  LvDev.Items.BeginUpdate;
  try
    LvDev.Items.Clear;
    for i := 0 to High(P.WakeArmed) do
      LvDev.Items.Add.Caption := P.WakeArmed[i];
  finally
    LvDev.Items.EndUpdate;
  end;
  MTimers.Lines.Clear;
  for i := 0 to High(P.WakeTimers) do
    MTimers.Lines.Add(P.WakeTimers[i]);
  if P.WakeTimersErr <> '' then
    MTimers.Lines.Add(P.WakeTimersErr);
  if (Length(P.WakeTimers) = 0) and (P.WakeTimersErr = '') then
    MTimers.Lines.Add(_('Không có hẹn giờ đánh thức nào đang chờ.'));
  MTimers.Lines.Add('');
  MTimers.Lines.Add(_('Máy hay tự bật lúc nửa đêm? Thường do Windows Update (UpdateOrchestrator) hoặc card mạng "Wake on pattern match" – xem trang Kiểm tra.'));
end;

procedure TPwWakersPanel.DevOffClick(Sender: TObject);
begin
  if LvDev.Selected = nil then
  begin
    MessageDlg(AppName, _('Chọn một thiết bị ở bảng "Thiết bị được phép đánh thức máy".'), mtInformation, [mbOK], 0);
    Exit;
  end;
  if Assigned(OnRunAct) then
    OnRunAct(ActPowerFix('wake-off:' + LvDev.Selected.Caption));  {noi18n}
end;

procedure TPwWakersPanel.RefreshClick(Sender: TObject);
begin
  if Assigned(OnRefresh) then
    OnRefresh(Self);
end;

{ ---------- Lịch Wake-on-LAN ---------- }

constructor TWolSchedPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar: TPanel;
  b: TTnkButton;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alBottom;
  Height := S(230);
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  l := TLabel.Create(Self);
  l.Parent := Self;
  l.Align := alTop;
  l.Caption := _('Lịch Wake-on-LAN') + ProSuffix;
  l.Font.Style := [fsBold];
  l.BorderSpacing.Left := S(12);
  l.BorderSpacing.Top := S(6);
  bar := BarPanel(Self, Self);
  bar.Top := l.Top + l.Height + 1;
  b := MkBtn(Self, bar, _('Thêm vào lịch…'), 'calendar-plus', bkLight, S(12), @AddClick);
  b := MkBtn(Self, bar, _('Xoá'), 'trash-2', bkLight, Right_(b), @DelClick);
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.ShowAccelChar := False;
  LblInfo.Font.Color := ClrMuted;
  LblInfo.SetBounds(Right_(b) + S(8), S(17), S(760), S(20));
  LblInfo.Caption := _('Gửi magic packet theo giờ – chạy khi tNetKit (hoặc khay, hoặc tNetKit-cli --agent) đang chạy.');
  Lv := MkLv(Self, Self, [_('Tên'), 'MAC', 'Broadcast', _('Giờ'), _('Lặp lại'), _('Lần gửi cuối')],  {noi18n}
    [170, 150, 130, 70, 170, 150]);
  if FDemo then
  begin
    SetLength(FJobs, 2);
    FJobs[0] := Default(TWolJob);
    FJobs[0].Name := _('Phòng kế toán – PC-KT01');
    FJobs[0].Mac := '00:11:22:33:44:55';  {noi18n}
    FJobs[0].At := '07:30';  {noi18n}
    FJobs[0].Days := $1F;
    FJobs[0].Enabled := True;
    FJobs[1] := Default(TWolJob);
    FJobs[1].Name := _('Máy chủ sao lưu');
    FJobs[1].Mac := '00:11:22:33:44:66';  {noi18n}
    FJobs[1].Bcast := '192.168.2.255';  {noi18n}
    FJobs[1].At := '01:00';  {noi18n}
    FJobs[1].Days := $60;
    FJobs[1].Enabled := True;
  end
  else
    FJobs := LoadWolJobs;
  Fill;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 20000;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := not FDemo;
end;

procedure TWolSchedPanel.Fill;
var
  i: Integer;
  it: TListItem;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FJobs) do
    begin
      it := Lv.Items.Add;
      it.Caption := FJobs[i].Name;
      it.SubItems.Add(FJobs[i].Mac);
      it.SubItems.Add(IfThen(FJobs[i].Bcast <> '', FJobs[i].Bcast, '255.255.255.255'));  {noi18n}
      it.SubItems.Add(FJobs[i].At);
      it.SubItems.Add(DaysText(IfThen(FJobs[i].Days = 0, $7F, FJobs[i].Days)));
      it.SubItems.Add(FJobs[i].LastSent);
    end;
  finally
    Lv.Items.EndUpdate;
  end;
end;

procedure TWolSchedPanel.AddClick(Sender: TObject);
var
  d: TKitDlg;
  eName, eMac, eB, eAt: TEdit;
  cRep: TTnkCombo;
  j: TWolJob;
  i, n: Integer;
  used: Boolean;
begin
  if not FDemo and not ProAllowed(pfPowerSched) then
  begin
    ProLockedDlg(pfPowerSched);
    Exit;
  end;
  d := TKitDlg.Make(Self, _('Thêm lịch Wake-on-LAN'), 520);
  try
    eName := d.Edit(_('Tên'), '', '');
    eMac := d.Edit('MAC', 'AA:BB:CC:DD:EE:FF', IfThen(Assigned(GetMac), GetMac(), ''));  {noi18n}
    eB := d.Edit('Broadcast', _('trống = 255.255.255.255'), IfThen(Assigned(GetBcast), GetBcast(), ''));  {noi18n}
    eAt := d.Edit(_('Giờ (HH:MM)'), '', '07:30');  {noi18n}
    cRep := d.Combo(_('Lặp lại'), [_('Hằng ngày'), _('Thứ Hai – Thứ Sáu'), _('Thứ Bảy, Chủ nhật')], 1);
    if not d.Run(_('Lưu'), 'check') then
      Exit;
    j := Default(TWolJob);
    j.Name := Trim(eName.Text);
    j.Mac := NormMac(eMac.Text);
    j.Bcast := Trim(eB.Text);
    j.At := Trim(eAt.Text);
    case cRep.ItemIndex of
      1: j.Days := $1F;
      2: j.Days := $60;
    else
      j.Days := $7F;
    end;
    j.Enabled := True;
    if (j.Mac = '') or not ValidHM(j.At) then
    begin
      MessageDlg(AppName, _('Cần MAC hợp lệ và giờ dạng HH:MM.'), mtWarning, [mbOK], 0);
      Exit;
    end;
    n := 1;
    repeat
      j.Id := 'w' + IntToStr(n);
      used := False;
      for i := 0 to High(FJobs) do
        if FJobs[i].Id = j.Id then
          used := True;
      Inc(n);
    until not used;
    if j.Name = '' then
      j.Name := j.Mac;
    SetLength(FJobs, Length(FJobs) + 1);
    FJobs[High(FJobs)] := j;
    if not FDemo then
    begin
      SaveWolJobs(FJobs);
      AuditLog('wol-schedule', j.Id + ' ' + j.Mac + ' ' + j.At);  {noi18n}
    end;
    Fill;
  finally
    d.Free;
  end;
end;

procedure TWolSchedPanel.DelClick(Sender: TObject);
begin
  if (Lv.Selected = nil) or (Lv.Selected.Index > High(FJobs)) then
    Exit;
  Delete(FJobs, Lv.Selected.Index, 1);
  if not FDemo then
    SaveWolJobs(FJobs);
  Fill;
end;

procedure TWolSchedPanel.TimerTick(Sender: TObject);
var
  sl: TStringList;
  i: Integer;
begin
  if (Length(FJobs) = 0) or not ProAllowed(pfPowerSched) then
    Exit;
  sl := TStringList.Create;
  try
    if RunDueWol(FJobs, Now, sl) > 0 then
    begin
      AuditLog('wol', 'schedule');  {noi18n}
      Fill;
    end;
    if Assigned(OnLog) then
      for i := 0 to sl.Count - 1 do
        OnLog(FormatDateTime('hh:nn:ss', Now) + '  ' + sl[i]);
  finally
    sl.Free;
  end;
end;

end.
