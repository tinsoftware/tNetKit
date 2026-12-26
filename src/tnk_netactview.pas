{ tNetKit – Máy này › Hoạt động mạng (lõi tnk_netact):
  · TNaAppsPanel – Ứng dụng: băng thông theo ứng dụng thời gian thực (gửi / nhận, đã trao đổi, kết nối, nơi nhiều nhất, biểu đồ 60 giây),
    chi tiết + kết nối của ứng dụng đang chọn, gợi ý cách giảm; chuột phải: mở vị trí tệp, chặn / bỏ chặn ra mạng (tường lửa Windows),
    kết thúc tiến trình. Windows chưa chạy quyền quản trị → nút Chạy quyền quản trị (app không tự nâng quyền).
  · TNaListenPanel – Cổng đang nghe: phạm vi, tiến trình, dịch vụ, tường lửa (đọc ở luồng nền), đánh giá & lời khuyên.
  · TNaUsagePanel – Mức dùng dữ liệu (PRO): khoảng thời gian, mạng, biểu đồ theo ngày, bảng theo ứng dụng, xuất CSV.
  Bộ đo dùng chung một phiên (NaSampler) – chạy tiếp khi rời trang để ghi sổ / cảnh báo. }
unit tnk_netactview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils, Menus,
  tnk_types, tnk_ui, tnk_combo, tnk_menu, tnk_watch, tnk_host, tnk_admin, tnk_netact;

type
  TRunActEvent = procedure(const A: TAdminAction) of object;

  TNaAppsPanel = class(TPanel)
  private
    FDemo: Boolean;
    FSnap: TNaSnapshot;
    FVer: Integer;
    FSel: string;
    FPaused: Boolean;
    LblInfo, LblErr: TLabel;
    BtnPause, BtnAdmin: TTnkButton;
    LvApps, LvAc: TListView;
    MDet: TMemo;
    Menu: TTnkPopup;
    procedure Fill;
    procedure FillDetail;
    function SelApp(out A: TNaApp): Boolean;
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure PauseClick(Sender: TObject);
    procedure AdminClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure MnOpenDir(Sender: TObject);
    procedure MnCopyPath(Sender: TObject);
    procedure MnBlock(Sender: TObject);
    procedure MnUnblock(Sender: TObject);
    procedure MnKill(Sender: TObject);
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    OnRunAdmin: TNotifyEvent;       // nút Chạy quyền quản trị (giống nút trên thanh đầu)
    OnRunAct: TRunActEvent;         // thao tác tường lửa qua tnk_admin (hỏi lại, hiện lệnh)
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    { gọi theo đồng hồ khi trang đang hiện }
    procedure Tick;
  end;

  TNaFwThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Rows: TConnArray;
    Fw: TFwInfo;
    List: TListenArray;
    Done: Boolean;
  end;

  TNaListenPanel = class(TPanel)
  private
    FDemo: Boolean;
    FList: TListenArray;
    FTh: TNaFwThread;
    FLoaded: Boolean;
    LblInfo: TLabel;
    XEphem: TCheckBox;
    Lv: TListView;
    MDet: TMemo;
    procedure Fill;
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure RefreshClick(Sender: TObject);
    procedure EphemClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    function Visible_(const R: TListenRow): Boolean;
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    procedure EnsureLoaded;
    procedure Reload;
    procedure Tick;
  end;

  TNaUsagePanel = class(TPanel)
  private
    FDemo: Boolean;
    FRows, FApps: TUsageArray;
    FDays: TStringList;
    FLoaded: Boolean;
    LblInfo, LblPro: TLabel;
    CRange, CNet: TTnkCombo;
    Pb: TPaintBox;
    Lv: TListView;
    procedure Load;
    procedure Fill;
    procedure RangeChange(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure CsvClick(Sender: TObject);
    procedure ChartPaint(Sender: TObject);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure Range(out FromDay, ToDay: string);
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    procedure EnsureLoaded;
  end;

var
  { bộ đo dùng chung (một phiên ETW cho cả app) }
  NaSampler: TNetActSampler = nil;

{ bắt đầu đo nếu chưa chạy / đã dừng vì lỗi mà nay đủ điều kiện (Force = người dùng mở trang) }
procedure NaEnsureSampler(Demo, Force: Boolean);
procedure NaStopSampler;
{ dòng tóm tắt "ứng dụng dùng mạng nhiều nhất" cho Tổng quan & chẩn đoán ('' khi chưa đo) }
function NaTopAppsLine: string;
{ chữ "đã gửi / nhận" của một kết nối (cột thêm ở trang Kết nối) }
function NaConnBytesText(const R: TConnRow): string;

implementation

uses
  Clipbrd, LCLIntf, DateUtils, tnk_i18n, tnk_sys, tnk_model, tnk_pro, tnk_proform, tnk_panels, tnk_net, tnk_ports, tnk_brand;

{ ---------- bộ đo chung ---------- }

procedure NaEnsureSampler(Demo, Force: Boolean);
var
  st: TSettings;
  rec, want: Boolean;
begin
  st := Store.Settings;
  rec := st.NetRecord and ProAllowed(pfNetUsage);
  if NaSampler <> nil then
  begin
    NaSampler.RecordUsage := rec;
    if not (NaSampler.Finished and Force) then
      Exit;
    FreeAndNil(NaSampler);
  end;
  want := Force or rec or (((st.NetAlertMbps > 0) or st.NetAlertNew) and ProAllowed(pfNetUsage));
  {$IFDEF WINDOWS}
  // không quyền quản trị: chỉ thử khi người dùng mở trang (để hiện lời nhắc), không tự chạy nền
  if not Force and not Demo and not IsElevated then
    want := False;
  {$ENDIF}
  if want then
    NaSampler := TNetActSampler.Create(Demo, rec);
end;

procedure NaStopSampler;
begin
  FreeAndNil(NaSampler);
end;

function NaTopAppsLine: string;
var
  sn: TNaSnapshot;
  i, n: Integer;
begin
  Result := '';
  if NaSampler = nil then
    Exit;
  sn := NaSampler.Snapshot;
  if sn.Err <> '' then
    Exit;
  n := 0;
  for i := 0 to High(sn.Apps) do
  begin
    if sn.Apps[i].SendBps + sn.Apps[i].RecvBps < 50e3 then
      Break;
    if Result <> '' then
      Result := Result + ' · ';
    Result := Result + sn.Apps[i].App + ' ' + BpsText(sn.Apps[i].SendBps + sn.Apps[i].RecvBps);
    Inc(n);
    if n >= 3 then
      Break;
  end;
  if Result = '' then
    Result := _('không có ứng dụng nào dùng nhiều');
end;

function NaConnBytesText(const R: TConnRow): string;
var
  sn: TNaSnapshot;
  i: Integer;
begin
  Result := '';
  if (NaSampler = nil) or (R.RemotePort = 0) then
    Exit;
  sn := NaSampler.Snapshot;
  for i := 0 to High(sn.Conns) do
    if (sn.Conns[i].Pid = R.Pid) and (sn.Conns[i].RemotePort = R.RemotePort) and (sn.Conns[i].LocalPort = R.LocalPort) and
      (sn.Conns[i].RemoteAddr = R.RemoteAddr) then
      Exit(HumanBytes(sn.Conns[i].SendTotal) + ' / ' + HumanBytes(sn.Conns[i].RecvTotal));
end;

function Lbl(AOwner: TComponent; P: TWinControl; X, Y, W: Integer; C: TColor): TLabel;
begin
  Result := TLabel.Create(AOwner);
  Result.Parent := P;
  Result.ShowAccelChar := False;
  Result.Font.Color := C;
  Result.SetBounds(X, Y, W, S(20));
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

{ ---------- Ứng dụng ---------- }

constructor TNaAppsPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bot: TPanel;
  b: TTnkButton;
  sp: TSplitter;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FVer := -1;
  bar := BarPanel(Self, Self);
  BtnPause := MkBtn(Self, bar, _('Tạm dừng'), 'pause', bkLight, S(12), @PauseClick);
  BtnPause.Hint := _('Giữ nguyên bảng để xem (vẫn đo ở nền).');
  BtnPause.ShowHint := True;
  b := MkBtn(Self, bar, '', 'copy', bkLight, Right_(BtnPause), @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép bảng');
  b.ShowHint := True;
  BtnAdmin := MkBtn(Self, bar, _('Chạy quyền quản trị'), 'shield-alert', bkWarn, Right_(b), @AdminClick);
  BtnAdmin.Visible := False;
  LblInfo := Lbl(Self, bar, Right_(b) + S(8), S(17), S(900), ClrMuted);
  LblErr := TLabel.Create(Self);
  LblErr.Parent := Self;
  LblErr.Align := alTop;
  LblErr.ShowAccelChar := False;
  LblErr.WordWrap := True;
  LblErr.AutoSize := True;
  LblErr.Font.Color := ClrDanger;
  LblErr.BorderSpacing.Left := S(14);
  LblErr.BorderSpacing.Bottom := S(6);
  LblErr.Visible := False;
  LblErr.Top := bar.Top + bar.Height + 1;
  bot := TPanel.Create(Self);
  bot.Parent := Self;
  bot.Align := alBottom;
  bot.Height := S(190);
  bot.BevelOuter := bvNone;
  bot.Color := ClrBg;
  MDet := TMemo.Create(Self);
  MDet.Parent := bot;
  MDet.Align := alLeft;
  MDet.Width := S(380);
  MDet.ReadOnly := True;
  MDet.WordWrap := True;
  MDet.ScrollBars := ssAutoVertical;
  MDet.Font.Name := UIFontBody;
  MDet.Font.Size := FS(9);
  MDet.BorderSpacing.Around := S(6);
  LvAc := MkLv(Self, bot, [_('Giao thức'), _('Cục bộ'), _('Từ xa'), _('Gửi'), _('Nhận'), _('Đã gửi'), _('Đã nhận')],
    [70, 190, 230, 90, 90, 90, 90]);
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  LvApps := MkLv(Self, Self, [_('Ứng dụng'), _('Gửi'), _('Nhận'), _('60 giây'), _('Đã gửi'), _('Đã nhận'), _('Kết nối'),
    _('Nơi trao đổi nhiều nhất')], [210, 95, 95, 130, 95, 95, 70, 230]);
  LvApps.OnSelectItem := @LvSelect;
  LvApps.OnCustomDrawSubItem := @LvDraw;
  Menu := TTnkPopup.Create(Self);
  Menu.Items.Add(NewItem(_('Mở vị trí tệp'), 0, False, True, @MnOpenDir, 0, ''));
  Menu.Items.Add(NewItem(_('Sao chép đường dẫn'), 0, False, True, @MnCopyPath, 0, ''));
  Menu.Items.Add(NewItem('-', 0, False, True, nil, 0, ''));
  Menu.Items.Add(NewItem(_('Chặn ra mạng (tường lửa)…'), 0, False, True, @MnBlock, 0, ''));
  Menu.Items.Add(NewItem(_('Bỏ chặn'), 0, False, True, @MnUnblock, 0, ''));
  Menu.Items.Add(NewItem('-', 0, False, True, nil, 0, ''));
  Menu.Items.Add(NewItem(_('Kết thúc tiến trình…'), 0, False, True, @MnKill, 0, ''));
  Menu.SetIcons(['folder-open', 'copy', '', 'shield-x', 'shield-check', '', 'x-circle']);
  LvApps.PopupMenu := Menu;
  MDet.Text := _('Chọn một ứng dụng để xem chi tiết và các kết nối của nó.');
end;

procedure TNaAppsPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TNaAppsPanel.Tick;
var
  v: Integer;
begin
  NaEnsureSampler(FDemo, False);
  if NaSampler = nil then
    NaEnsureSampler(FDemo, True);
  if NaSampler = nil then
    Exit;
  v := NaSampler.Version;
  if (v = FVer) or FPaused then
    Exit;
  FVer := v;
  FSnap := NaSampler.Snapshot;
  Fill;
end;

procedure TNaAppsPanel.Fill;
var
  i, sel: Integer;
  it: TListItem;
begin
  LblErr.Visible := FSnap.Err <> '';
  BtnAdmin.Visible := FSnap.NeedAdmin;
  if FSnap.Err <> '' then
  begin
    LblErr.Caption := FSnap.Err + IfThen(FSnap.NeedAdmin, LineEnding +
      _('Bấm Chạy quyền quản trị để mở lại tNetKit với quyền quản trị (UAC hỏi một lần). Trang Kết nối và Cổng đang nghe vẫn dùng được.'), '');
    LblInfo.Left := Right_(BtnAdmin) + S(8);
    LblInfo.Caption := '';
    Exit;
  end;
  LblInfo.Caption := Format(_('Cả máy: ↑ gửi %s · ↓ nhận %s · %d ứng dụng · đo bằng %s'),
    [BpsText(FSnap.SendBps), BpsText(FSnap.RecvBps), Length(FSnap.Apps), tnk_netact.MethodName(FSnap.Method)]) +
    IfThen(FSnap.Partial, ' · ' + _('chỉ tiến trình của bạn (chạy sudo để thấy hết)'), '');
  sel := -1;
  LvApps.Items.BeginUpdate;
  try
    while LvApps.Items.Count > Length(FSnap.Apps) do
      LvApps.Items.Delete(LvApps.Items.Count - 1);
    for i := 0 to High(FSnap.Apps) do
    begin
      if i < LvApps.Items.Count then
      begin
        it := LvApps.Items[i];
        it.SubItems.Clear;
      end
      else
        it := LvApps.Items.Add;
      with FSnap.Apps[i] do
      begin
        it.Caption := App + IfThen(Length(Pids) > 1, Format(' (%d)', [Length(Pids)]), '');
        it.SubItems.Add(BpsText(SendBps));
        it.SubItems.Add(BpsText(RecvBps));
        it.SubItems.Add('');
        it.SubItems.Add(HumanBytes(SendTotal));
        it.SubItems.Add(HumanBytes(RecvTotal));
        it.SubItems.Add(IntToStr(Conns));
        it.SubItems.Add(TopRemote);
        it.Data := Pointer(PtrInt(i));
        if SameText(App, FSel) then
          sel := i;
      end;
    end;
  finally
    LvApps.Items.EndUpdate;
  end;
  if (sel < 0) and (FSel = '') and (LvApps.Items.Count > 0) then
  begin
    FSel := FSnap.Apps[0].App;
    sel := 0;
  end;
  if (sel >= 0) and (LvApps.Selected <> LvApps.Items[sel]) then
  begin
    LvApps.OnSelectItem := nil;
    LvApps.Selected := LvApps.Items[sel];
    LvApps.OnSelectItem := @LvSelect;
  end;
  FillDetail;
end;

function TNaAppsPanel.SelApp(out A: TNaApp): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to High(FSnap.Apps) do
    if SameText(FSnap.Apps[i].App, FSel) then
    begin
      A := FSnap.Apps[i];
      Exit(True);
    end;
end;

procedure TNaAppsPanel.FillDetail;
var
  a: TNaApp;
  i: Integer;
  t, h: string;
  it: TListItem;
begin
  if not SelApp(a) then
  begin
    LvAc.Items.Clear;
    Exit;
  end;
  t := '';
  for i := 0 to High(a.Pids) do
    t := t + IfThen(t <> '', ', ', '') + IntToStr(a.Pids[i]);
  h := NetAppHint(a.App);
  MDet.Text := a.App + LineEnding + IfThen(Trim(a.Path) <> '', Trim(a.Path) + LineEnding, '') + 'PID: ' + t + LineEnding +  {noi18n}
    Format(_('Đang dùng: ↑ %s · ↓ %s'), [BpsText(a.SendBps), BpsText(a.RecvBps)]) + LineEnding +
    Format(_('Từ lúc đo: đã gửi %s · đã nhận %s'), [HumanBytes(a.SendTotal), HumanBytes(a.RecvTotal)]) +
    IfThen(h <> '', LineEnding + LineEnding + h, '');
  LvAc.Items.BeginUpdate;
  try
    LvAc.Items.Clear;
    for i := 0 to High(FSnap.Conns) do
    begin
      if FSnap.Conns[i].RemoteAddr = '' then
        Continue;
      if Pos(', ' + IntToStr(FSnap.Conns[i].Pid) + ',', ', ' + t + ',') = 0 then
        Continue;
      it := LvAc.Items.Add;
      with FSnap.Conns[i] do
      begin
        it.Caption := Proto;
        it.SubItems.Add(AddrPort(LocalAddr, LocalPort, V6));
        it.SubItems.Add(AddrPort(RemoteAddr, RemotePort, V6));
        it.SubItems.Add(BpsText(SendBps));
        it.SubItems.Add(BpsText(RecvBps));
        it.SubItems.Add(HumanBytes(SendTotal));
        it.SubItems.Add(HumanBytes(RecvTotal));
      end;
    end;
  finally
    LvAc.Items.EndUpdate;
  end;
end;

procedure TNaAppsPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected and (Item <> nil) and (PtrInt(Item.Data) <= High(FSnap.Apps)) then
  begin
    FSel := FSnap.Apps[PtrInt(Item.Data)].App;
    FillDetail;
  end;
end;

procedure TNaAppsPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  r: TRect;
  i, k, x, y: Integer;
  mx: Double;
  h: array of Double;
  pts: array of TPoint;
begin
  if (SubItem = 1) or (SubItem = 2) then
  begin
    k := PtrInt(Item.Data);
    if (k <= High(FSnap.Apps)) and (FSnap.Apps[k].SendBps + FSnap.Apps[k].RecvBps >= 1e6) then
      Sender.Canvas.Font.Color := ClrPrimary
    else
      Sender.Canvas.Font.Color := ClrText;
    Exit;
  end;
  Sender.Canvas.Font.Color := ClrText;
  if SubItem <> 3 then
    Exit;
  k := PtrInt(Item.Data);
  if k > High(FSnap.Apps) then
    Exit;
  h := FSnap.Apps[k].Hist;
  if Length(h) < 2 then
    Exit;
  r := Item.DisplayRectSubItem(SubItem, drBounds);
  DefaultDraw := False;
  if cdsSelected in State then
    Sender.Canvas.Brush.Color := ClrSoft
  else
    Sender.Canvas.Brush.Color := clWhite;
  Sender.Canvas.FillRect(r);
  mx := 1;
  for i := 0 to High(h) do
    mx := Max(mx, h[i]);
  SetLength(pts, Length(h));
  for i := 0 to High(h) do
  begin
    x := r.Left + S(4) + Round(i * (r.Width - S(8)) / (Length(h) - 1));
    y := r.Bottom - S(3) - Round(h[i] / mx * (r.Height - S(6)));
    pts[i] := Point(x, y);
  end;
  Sender.Canvas.Pen.Color := ClrPrimary;
  Sender.Canvas.Pen.Width := 1;
  Sender.Canvas.Polyline(pts);
end;

procedure TNaAppsPanel.PauseClick(Sender: TObject);
begin
  FPaused := not FPaused;
  if FPaused then
  begin
    BtnPause.Caption := _('Tiếp tục');
    BtnPause.Icon := 'play';
  end
  else
  begin
    BtnPause.Caption := _('Tạm dừng');
    BtnPause.Icon := 'pause';
    FVer := -1;
  end;
  BtnPause.FitWidth;
end;

procedure TNaAppsPanel.AdminClick(Sender: TObject);
begin
  if Assigned(OnRunAdmin) then
    OnRunAdmin(Self);
end;

procedure TNaAppsPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := SnapshotText(FSnap, 200);
  Say(_('Đã sao chép bảng hoạt động mạng.'));
end;

procedure TNaAppsPanel.MnOpenDir(Sender: TObject);
var
  a: TNaApp;
begin
  if not SelApp(a) or (Trim(a.Path) = '') then
  begin
    MessageDlg(AppName, _('Không đọc được đường dẫn tệp của tiến trình này (tiến trình hệ thống, hoặc cần quyền quản trị).'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  if FDemo then
    Exit;
  OpenDocument(ExtractFileDir(Trim(a.Path)));
end;

procedure TNaAppsPanel.MnCopyPath(Sender: TObject);
var
  a: TNaApp;
begin
  if SelApp(a) then
    Clipboard.AsText := IfThen(Trim(a.Path) <> '', Trim(a.Path), a.App);
end;

procedure TNaAppsPanel.MnBlock(Sender: TObject);
var
  a: TNaApp;
  cur: string;
begin
  if not SelApp(a) then
    Exit;
  // đọc lại đường dẫn của tiến trình đang chạy ngay lúc chặn (đường dẫn trong bảng có thể cũ)
  if (not FDemo) and (Length(a.Pids) > 0) then
  begin
    cur := ProcessPathOf(a.Pids[0]);
    if cur <> '' then
      a.Path := cur;
  end;
  if Trim(a.Path) = '' then
  begin
    MessageDlg(AppName, _('Không đọc được đường dẫn tệp của tiến trình này nên không tạo được quy tắc chặn.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  if SameText(ExtractFileName(Trim(a.Path)), 'svchost.exe') or (Pos('\windows\system32\', LowerCase(Trim(a.Path))) > 0) then  {noi18n}
    if MessageDlg(AppName, _('Đây là tiến trình của Windows – chặn có thể làm mất mạng, Windows Update hoặc chia sẻ tệp. Vẫn chặn?'),
      mtWarning, [mbYes, mbNo], 0) <> mrYes then
      Exit;
  if Assigned(OnRunAct) then
    OnRunAct(ActBlockApp(Trim(a.Path)));
end;

procedure TNaAppsPanel.MnUnblock(Sender: TObject);
var
  a: TNaApp;
begin
  if SelApp(a) and (Trim(a.Path) <> '') and Assigned(OnRunAct) then
    OnRunAct(ActUnblockApp(Trim(a.Path)));
end;

procedure TNaAppsPanel.MnKill(Sender: TObject);
var
  a: TNaApp;
  i: Integer;
  err, msg: string;
begin
  if not SelApp(a) or (Length(a.Pids) = 0) then
    Exit;
  if MessageDlg(AppName, Format(_('Kết thúc %s (%d tiến trình)? Dữ liệu chưa lưu trong ứng dụng đó sẽ mất.'),
    [a.App, Length(a.Pids)]), mtWarning, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  msg := '';
  for i := 0 to High(a.Pids) do
    if (a.Pids[i] > 4) and not KillProcess(a.Pids[i], err) then
      msg := msg + Format('PID %d: %s', [a.Pids[i], err]) + LineEnding;  {noi18n}
  AuditLog('kill-process', a.App);  {noi18n}
  if msg <> '' then
    MessageDlg(AppName, msg, mtWarning, [mbOK], 0)
  else
    Say(Format(_('Đã kết thúc %s.'), [a.App]));
end;

{ ---------- Cổng đang nghe ---------- }

procedure TNaFwThread.Execute;
begin
  // Done luôn bật (finally) – lỗi bất ngờ khi đọc tường lửa không làm trang Cổng đang nghe chờ mãi
  try
    try
      ReadFirewall(Fw);
      List := ListListening(Rows, Fw);
    except
      // giữ bảng cổng (không có cột tường lửa) như lúc vừa mở
      try
        List := ListListening(Rows, Default(TFwInfo));
      except
        List := nil;
      end;
    end;
  finally
    Done := True;
  end;
end;

constructor TNaListenPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bot: TPanel;
  b: TTnkButton;
  sp: TSplitter;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  bar := BarPanel(Self, Self);
  b := MkBtn(Self, bar, _('Làm mới'), 'refresh-cw', bkLight, S(12), @RefreshClick);
  XEphem := TCheckBox.Create(Self);
  XEphem.Parent := bar;
  XEphem.Caption := _('Ẩn cổng UDP tạm thời');
  XEphem.Hint := _('Cổng UDP số lớn của trình duyệt / ứng dụng (QUIC, DNS…) mở để nhận trả lời – không phải dịch vụ.');
  XEphem.ShowHint := True;
  XEphem.Checked := True;
  XEphem.SetBounds(Right_(b) + S(4), S(15), S(190), S(24));
  XEphem.OnClick := @EphemClick;
  b := MkBtn(Self, bar, '', 'copy', bkLight, XEphem.Left + XEphem.Width + S(6), @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép bảng');
  b.ShowHint := True;
  LblInfo := Lbl(Self, bar, Right_(b) + S(8), S(17), S(800), ClrMuted);
  bot := TPanel.Create(Self);
  bot.Parent := Self;
  bot.Align := alBottom;
  bot.Height := S(150);
  bot.BevelOuter := bvNone;
  bot.Color := ClrBg;
  MDet := TMemo.Create(Self);
  MDet.Parent := bot;
  MDet.Align := alClient;
  MDet.ReadOnly := True;
  MDet.WordWrap := True;
  MDet.ScrollBars := ssAutoVertical;
  MDet.Font.Name := UIFontBody;
  MDet.Font.Size := FS(9);
  MDet.BorderSpacing.Around := S(6);
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  Lv := MkLv(Self, Self, [_('Giao thức'), _('Địa chỉ nghe'), _('Phạm vi'), _('Tiến trình'), _('Dịch vụ'), _('Tường lửa'),
    _('Đánh giá')], [75, 180, 120, 190, 80, 140, 260]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
  MDet.Text := _('Cổng đang nghe = chương trình chờ máy khác kết nối tới. "Mọi card mạng" (0.0.0.0 / ::) nghĩa là máy khác trong mạng gọi được; "Chỉ máy này" (127.0.0.1) thì không.');
end;

destructor TNaListenPanel.Destroy;
begin
  if FTh <> nil then
  begin
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  inherited Destroy;
end;

procedure TNaListenPanel.EnsureLoaded;
begin
  if not FLoaded then
    Reload;
end;

procedure TNaListenPanel.Reload;
begin
  FLoaded := True;
  if FDemo then
  begin
    FList := ListListening(DemoConnections, DemoFirewall);
    Fill;
    Exit;
  end;
  if FTh <> nil then
    Exit;
  FTh := TNaFwThread.Create(True);
  FTh.FreeOnTerminate := False;
  ListConnections(FTh.Rows);
  // hiện ngay (chưa có tường lửa), tường lửa điền sau
  FList := ListListening(FTh.Rows, Default(TFwInfo));
  Fill;
  {$IFDEF WINDOWS}
  LblInfo.Caption := LblInfo.Caption + ' · ' + _('đang đọc tường lửa…');
  {$ENDIF}
  FTh.Start;
end;

procedure TNaListenPanel.Tick;
begin
  if (FTh <> nil) and FTh.Done then
  begin
    FTh.WaitFor;
    FList := FTh.List;
    FreeAndNil(FTh);
    Fill;
  end;
end;

function TNaListenPanel.Visible_(const R: TListenRow): Boolean;
begin
  Result := not (XEphem.Checked and (R.Proto = 'UDP') and (R.Service = '') and (R.Port >= 49152));  {noi18n}
end;

function Verdict(const R: TListenRow): string;
begin
  if R.Scope = lsLocal then
    Result := _('An toàn – chỉ máy này gọi được')
  else if R.Fw in [fwBlocked, fwDefault] then
    Result := _('Tường lửa chặn từ máy khác')
  else if R.Risk = 2 then
    Result := _('Giao thức cũ, không mã hoá – nên tắt')
  else if R.Risk = 1 then
    Result := _('Quản trị từ xa – chỉ nên mở trong LAN / VPN')
  else if R.Fw = fwOff then
    Result := _('Mở ra mạng (tường lửa tắt)')
  else
    Result := _('Mở ra mạng');
end;

procedure TNaListenPanel.Fill;
var
  i, all_, open_, risk: Integer;
  it: TListItem;
begin
  all_ := 0;
  open_ := 0;
  risk := 0;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FList) do
    begin
      if not Visible_(FList[i]) then
        Continue;
      Inc(all_);
      if (FList[i].Scope <> lsLocal) and not (FList[i].Fw in [fwBlocked, fwDefault]) then
      begin
        Inc(open_);
        if FList[i].Risk > 0 then
          Inc(risk);
      end;
      it := Lv.Items.Add;
      with FList[i] do
      begin
        it.Caption := Proto + IfThen(V6, ' v6', '');
        it.SubItems.Add(AddrPort(Addr, Port, V6));
        it.SubItems.Add(ScopeText(Scope, Addr));
        it.SubItems.Add(Trim(Process + IfThen(Pid > 0, ' (' + IntToStr(Pid) + ')', '')));
        it.SubItems.Add(Service);
        it.SubItems.Add(FwText(Fw));
        it.SubItems.Add(Verdict(FList[i]));
      end;
      it.Data := Pointer(PtrInt(i));
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  LblInfo.Caption := Format(_('%d cổng đang nghe · %d mở ra mạng · %d cần xem lại'), [all_, open_, risk]);
end;

procedure TNaListenPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  k: Integer;
begin
  Sender.Canvas.Font.Color := ClrText;
  k := PtrInt(Item.Data);
  if (k > High(FList)) or (SubItem < 2) then
    Exit;
  if SubItem = 2 then
  begin
    if FList[k].Scope = lsLocal then
      Sender.Canvas.Font.Color := ClrOk
    else
      Sender.Canvas.Font.Color := ClrText;
  end
  else if SubItem = 6 then
  begin
    if FList[k].Scope = lsLocal then
      Sender.Canvas.Font.Color := ClrOk
    else if FList[k].Fw in [fwBlocked, fwDefault] then
      Sender.Canvas.Font.Color := ClrMuted
    else if FList[k].Risk = 2 then
      Sender.Canvas.Font.Color := ClrDanger
    else if FList[k].Risk = 1 then
      Sender.Canvas.Font.Color := ClrWarn;
  end;
end;

procedure TNaListenPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  k: Integer;
  t: string;
begin
  if not Selected or (Item = nil) then
    Exit;
  k := PtrInt(Item.Data);
  if k > High(FList) then
    Exit;
  with FList[k] do
  begin
    t := Format('%s %s · %s', [Proto, AddrPort(Addr, Port, V6), ScopeText(Scope, Addr)]) + LineEnding +  {noi18n}
      Trim(Process + ' (PID ' + IntToStr(Pid) + ')') + IfThen(Path <> '', ' · ' + Path, '') + LineEnding;  {noi18n}
    if Service <> '' then
      t := t + Service + ': ' + ServiceDesc(Port) + LineEnding;
    t := t + _('Tường lửa: ') + FwText(Fw) + IfThen(FwRule <> '', ' (' + FwRule + ')', '') + LineEnding + LineEnding;
    if Scope = lsLocal then
      t := t + _('Chỉ chương trình trên máy này kết nối được – không lộ ra mạng.')
    else if Risk = 1 then
      t := t + _('Dịch vụ quản trị từ xa: chỉ nên cho phép trong mạng nội bộ / qua VPN, đặt mật khẩu mạnh, không mở cổng trên router ra Internet.')
    else if Risk = 2 then
      t := t + _('Giao thức cũ gửi dữ liệu không mã hoá: nên tắt dịch vụ, hoặc thay bằng bản có mã hoá (SSH thay Telnet, SFTP / FTPS thay FTP).')
    else if Fw = fwOff then
      t := t + _('Tường lửa đang tắt ở hồ sơ mạng hiện tại: mọi cổng đang nghe đều gọi được từ máy khác. Nên bật lại tường lửa.')
    else
      t := t + _('Không phải dịch vụ cần lưu ý. Không dùng tới thì tắt chương trình hoặc chặn bằng tường lửa.');
    if Fw = fwUnknown then
      t := t + LineEnding + _('Trạng thái tường lửa chỉ đọc được trên Windows.');
  end;
  MDet.Text := t;
end;

procedure TNaListenPanel.RefreshClick(Sender: TObject);
begin
  Reload;
end;

procedure TNaListenPanel.EphemClick(Sender: TObject);
begin
  Fill;
end;

procedure TNaListenPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := ListenText(FList);
  if Assigned(OnStatus) then
    OnStatus(_('Đã sao chép danh sách cổng đang nghe.'));
end;

{ ---------- Mức dùng dữ liệu ---------- }

constructor TNaUsagePanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, top_: TPanel;
  b: TTnkButton;
  l: TLabel;
  x: Integer;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FDays := TStringList.Create;
  bar := BarPanel(Self, Self);
  l := Lbl(Self, bar, S(14), S(17), S(70), ClrText);
  l.Caption := _('Khoảng');
  l.AutoSize := True;
  CRange := TTnkCombo.Create(Self);
  CRange.Parent := bar;
  CRange.Items.Add(_('Hôm nay'));
  CRange.Items.Add(_('7 ngày'));
  CRange.Items.Add(_('30 ngày'));
  CRange.Items.Add(_('Tháng này'));
  CRange.Items.Add(_('Tháng trước'));
  CRange.ItemIndex := 2;
  CRange.SetBounds(l.Left + l.Width + S(8), S(12), S(130), S(28));
  CRange.OnChange := @RangeChange;
  x := CRange.Left + CRange.Width + S(14);
  l := Lbl(Self, bar, x, S(17), S(70), ClrText);
  l.Caption := _('Mạng');
  l.AutoSize := True;
  CNet := TTnkCombo.Create(Self);
  CNet.Parent := bar;
  CNet.Items.Add(_('Mọi mạng'));
  CNet.ItemIndex := 0;
  CNet.SetBounds(l.Left + l.Width + S(8), S(12), S(170), S(28));
  CNet.OnChange := @RangeChange;
  b := MkBtn(Self, bar, _('Làm mới'), 'refresh-cw', bkLight, CNet.Left + CNet.Width + S(10), @RefreshClick);
  b := MkBtn(Self, bar, _('Xuất CSV'), 'download', bkLight, Right_(b), @CsvClick);
  LblInfo := Lbl(Self, bar, Right_(b) + S(8), S(17), S(600), ClrMuted);
  LblPro := TLabel.Create(Self);
  LblPro.Parent := Self;
  LblPro.Align := alTop;
  LblPro.ShowAccelChar := False;
  LblPro.WordWrap := True;
  LblPro.AutoSize := True;
  LblPro.Font.Color := ClrWarn;
  LblPro.BorderSpacing.Left := S(14);
  LblPro.BorderSpacing.Bottom := S(4);
  LblPro.Top := bar.Top + bar.Height + 1;
  top_ := TPanel.Create(Self);
  top_.Parent := Self;
  top_.Align := alTop;
  top_.Height := S(170);
  top_.BevelOuter := bvNone;
  top_.Color := clWhite;
  top_.Top := LblPro.Top + 40;
  Pb := TPaintBox.Create(Self);
  Pb.Parent := top_;
  Pb.Align := alClient;
  Pb.OnPaint := @ChartPaint;
  Lv := MkLv(Self, Self, [_('Ứng dụng'), _('Đã gửi'), _('Đã nhận'), _('Tổng'), _('Tỉ lệ')], [260, 120, 120, 120, 300]);
  Lv.OnCustomDrawSubItem := @LvDraw;
end;

destructor TNaUsagePanel.Destroy;
begin
  FDays.Free;
  inherited Destroy;
end;

procedure TNaUsagePanel.EnsureLoaded;
begin
  if not FLoaded then
    Load;
end;

procedure TNaUsagePanel.Range(out FromDay, ToDay: string);
var
  d: TDateTime;
begin
  d := Date;
  ToDay := FormatDateTime('yyyy-mm-dd', d);  {noi18n}
  case CRange.ItemIndex of
    0: FromDay := ToDay;
    1: FromDay := FormatDateTime('yyyy-mm-dd', d - 6);  {noi18n}
    3: FromDay := FormatDateTime('yyyy-mm-01', d);  {noi18n}
    4:
      begin
        FromDay := FormatDateTime('yyyy-mm-01', IncMonth(d, -1));  {noi18n}
        ToDay := FormatDateTime('yyyy-mm-dd', StartOfTheMonth(d) - 1);  {noi18n}
      end;
  else
    FromDay := FormatDateTime('yyyy-mm-dd', d - 29);  {noi18n}
  end;
end;

procedure TNaUsagePanel.Load;
var
  f, t, net: string;
  nets: TStringList;
  i, k: Integer;
begin
  FLoaded := True;
  if not ProAllowed(pfNetUsage) then
    LblPro.Caption := ProLockedMsg(pfNetUsage)
  else if not Store.Settings.NetRecord then
    LblPro.Caption := _('Đang tắt ghi mức dùng dữ liệu – bật ở Cài đặt › Cảnh báo & lịch quét › Hoạt động mạng của máy này.')
  else
  {$IFDEF WINDOWS}
  if not IsElevated and not FDemo then
    LblPro.Caption := _('Windows chỉ đo được khi tNetKit chạy quyền quản trị – lúc chạy thường không ghi thêm.')
  else
  {$ENDIF}
    LblPro.Caption := _('tNetKit ghi khi app (hoặc biểu tượng ở khay) đang chạy; tắt app thì không ghi.');
  Range(f, t);
  if FDemo then
    FRows := DemoUsage(Round(EncodeDate(StrToInt(Copy(t, 1, 4)), StrToInt(Copy(t, 6, 2)), StrToInt(Copy(t, 9, 2))) -
      EncodeDate(StrToInt(Copy(f, 1, 4)), StrToInt(Copy(f, 6, 2)), StrToInt(Copy(f, 9, 2)))) + 1)
  else if ProAllowed(pfNetUsage) then
    FRows := UsageLoad(f, t)
  else
    FRows := nil;
  net := '';
  if CNet.ItemIndex > 0 then
    net := CNet.Items[CNet.ItemIndex];
  nets := UsageNets(FRows);
  try
    CNet.OnChange := nil;
    CNet.Items.Clear;
    CNet.Items.Add(_('Mọi mạng'));
    CNet.Items.AddStrings(nets);
    k := CNet.Items.IndexOf(net);
    CNet.ItemIndex := Max(0, k);
    CNet.OnChange := @RangeChange;
  finally
    nets.Free;
  end;
  if CNet.ItemIndex > 0 then
    net := CNet.Items[CNet.ItemIndex]
  else
    net := '';
  FApps := UsageByApp(FRows, net);
  // tổng theo ngày
  FDays.Clear;
  for i := 0 to High(FRows) do
    if (net = '') or (FRows[i].Net = net) then
    begin
      k := FDays.IndexOfName(FRows[i].Day);
      if k < 0 then
        FDays.Add(FRows[i].Day + '=' + IntToStr(FRows[i].Sent + FRows[i].Recv))
      else
        FDays.ValueFromIndex[k] := IntToStr(StrToQWordDef(FDays.ValueFromIndex[k], 0) + FRows[i].Sent + FRows[i].Recv);
    end;
  Fill;
end;

procedure TNaUsagePanel.Fill;
var
  i: Integer;
  it: TListItem;
  st, rt: QWord;
begin
  st := 0;
  rt := 0;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FApps) do
    begin
      Inc(st, FApps[i].Sent);
      Inc(rt, FApps[i].Recv);
    end;
    for i := 0 to High(FApps) do
    begin
      it := Lv.Items.Add;
      it.Caption := FApps[i].App;
      it.SubItems.Add(HumanBytes(FApps[i].Sent));
      it.SubItems.Add(HumanBytes(FApps[i].Recv));
      it.SubItems.Add(HumanBytes(FApps[i].Sent + FApps[i].Recv));
      if st + rt > 0 then
        it.SubItems.Add(Format('%.1f%%', [(FApps[i].Sent + FApps[i].Recv) * 100.0 / (st + rt)]))  {noi18n}
      else
        it.SubItems.Add('');
      it.Data := Pointer(PtrInt(i));
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  LblInfo.Caption := Format(_('Tổng: ↑ %s · ↓ %s · %d ứng dụng'), [HumanBytes(st), HumanBytes(rt), Length(FApps)]);
  Pb.Invalidate;
end;

procedure TNaUsagePanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  r, rb: TRect;
  k: Integer;
  mx: QWord;
  w: Integer;
begin
  Sender.Canvas.Font.Color := ClrText;
  if SubItem <> 4 then
    Exit;
  k := PtrInt(Item.Data);
  if (k > High(FApps)) or (Length(FApps) = 0) then
    Exit;
  mx := Max(QWord(1), FApps[0].Sent + FApps[0].Recv);
  r := Item.DisplayRectSubItem(SubItem, drBounds);
  DefaultDraw := False;
  if cdsSelected in State then
    Sender.Canvas.Brush.Color := ClrSoft
  else
    Sender.Canvas.Brush.Color := clWhite;
  Sender.Canvas.FillRect(r);
  w := Round((r.Width - S(70)) * (FApps[k].Sent + FApps[k].Recv) / mx);
  rb := Rect(r.Left + S(4), r.Top + S(5), r.Left + S(4) + Max(1, w), r.Bottom - S(5));
  Sender.Canvas.Brush.Color := ClrPrimary;
  Sender.Canvas.FillRect(rb);
  Sender.Canvas.Brush.Style := bsClear;
  Sender.Canvas.TextOut(rb.Right + S(6), r.Top + (r.Height - Sender.Canvas.TextHeight('0')) div 2, Item.SubItems[3]);
  Sender.Canvas.Brush.Style := bsSolid;
end;

procedure TNaUsagePanel.ChartPaint(Sender: TObject);
var
  cv: TCanvas;
  f, t, d: string;
  n, i, x, w, h, y0, k: Integer;
  mx, v: QWord;
  dt: TDateTime;
begin
  cv := Pb.Canvas;
  cv.Brush.Color := clWhite;
  cv.FillRect(Pb.ClientRect);
  Range(f, t);
  dt := EncodeDate(StrToInt(Copy(f, 1, 4)), StrToInt(Copy(f, 6, 2)), StrToInt(Copy(f, 9, 2)));
  n := Round(EncodeDate(StrToInt(Copy(t, 1, 4)), StrToInt(Copy(t, 6, 2)), StrToInt(Copy(t, 9, 2))) - dt) + 1;
  if n < 2 then
  begin
    cv.Font.Color := ClrMuted;
    cv.TextOut(S(14), S(14), _('Chọn khoảng 7 / 30 ngày để xem biểu đồ theo ngày.'));
    Exit;
  end;
  mx := 1;
  for i := 0 to FDays.Count - 1 do
    mx := Max(mx, StrToQWordDef(FDays.ValueFromIndex[i], 0));
  h := Pb.Height - S(40);
  y0 := Pb.Height - S(24);
  w := Max(4, (Pb.Width - S(28)) div n);
  cv.Font.Size := FS(8);
  cv.Font.Color := ClrMuted;
  cv.TextOut(S(14), S(4), Format(_('Mỗi ngày (cao nhất %s)'), [HumanBytes(mx)]));
  for i := 0 to n - 1 do
  begin
    d := FormatDateTime('yyyy-mm-dd', dt + i);  {noi18n}
    k := FDays.IndexOfName(d);
    v := 0;
    if k >= 0 then
      v := StrToQWordDef(FDays.ValueFromIndex[k], 0);
    x := S(14) + i * w;
    cv.Brush.Color := ClrPrimary;
    if v > 0 then
      cv.FillRect(Rect(x + 1, y0 - Max(1, Round(v / mx * h)), x + w - 1, y0));
    if (n <= 10) or (i mod 5 = 0) or (i = n - 1) then
    begin
      cv.Brush.Style := bsClear;
      cv.TextOut(x, y0 + S(4), FormatDateTime('dd"/"mm', dt + i));  {noi18n}
      cv.Brush.Style := bsSolid;
    end;
  end;
end;

procedure TNaUsagePanel.RangeChange(Sender: TObject);
begin
  Load;
end;

procedure TNaUsagePanel.RefreshClick(Sender: TObject);
begin
  Load;
end;

procedure TNaUsagePanel.CsvClick(Sender: TObject);
var
  dlg: TSaveDialog;
  sl: TStringList;
  i: Integer;
begin
  if not FDemo and not ProAllowed(pfNetUsage) then
  begin
    ProLockedDlg(pfNetUsage);
    Exit;
  end;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.FileName := 'tNetKit-data-usage.csv';  {noi18n}
    dlg.Filter := 'CSV|*.csv';  {noi18n}
    dlg.DefaultExt := 'csv';  {noi18n}
    if not dlg.Execute then
      Exit;
    sl := TStringList.Create;
    try
      sl.Add('day,app,network,sent_bytes,recv_bytes');  {noi18n}
      for i := 0 to High(FRows) do
        sl.Add(Format('%s,"%s","%s",%d,%d', [FRows[i].Day, StringReplace(FRows[i].App, '"', '""', [rfReplaceAll]),  {noi18n}
          StringReplace(FRows[i].Net, '"', '""', [rfReplaceAll]), FRows[i].Sent, FRows[i].Recv]));
      sl.WriteBOM := True;
      sl.SaveToFile(dlg.FileName, TEncoding.UTF8);
    finally
      sl.Free;
    end;
    if Assigned(OnStatus) then
      OnStatus(_('Đã lưu: ') + dlg.FileName);
  finally
    dlg.Free;
  end;
end;

finalization
  NaStopSampler;

end.
