{ tNetKit – thẻ "Máy này": mạng của chính máy đang chạy tNetKit.
  Trang con: Tổng quan & chẩn đoán (7 bước theo OSI + sơ đồ đường đi + nút xử lý) · Card mạng (thông tin đầy đủ, lưu lượng
  trực tiếp, đổi IP / DNS có tự hoàn tác, bật / tắt / khởi động lại, thuộc tính nâng cao) · Luồng mạng (sơ đồ dòng chảy
  tiến trình → đích + bảng kết nối) · Chia sẻ (thư mục chia sẻ, ổ mạng, SMB, network discovery) · Hồ sơ IP (lưu / áp dụng
  cấu hình IP) · Driver (mã lỗi thiết bị, trang hãng, Windows Update).
  Mặc định chỉ đọc; thao tác cần quyền quản trị chạy riêng từng lần qua hộp xác nhận (UAC / pkexec) và ghi audit.log.
  Luồng nền không gọi ngược giao diện: cửa sổ chính gọi Tick() theo đồng hồ 300 ms. }
unit tnk_hostview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Clipbrd, Math, StrUtils,
  Menus, tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_menu, tnk_subnav, tnk_net, tnk_host, tnk_doctor, tnk_admin, tnk_wifiview, tnk_wifiprofview,
  tnk_watch, tnk_netact, tnk_netactview, tnk_panels, tnk_power, tnk_powerview;

type
  THostTask = class(TThread)
  protected
    procedure Execute; override;
  public
    Host: THostInfo;
    Done: Boolean;
    constructor Create;
  end;

  TRateHist = record
    Key: string;
    Rx, Tx: array of Double;     // bit/giây, mới nhất ở cuối
  end;

  THostPanel = class(TPanel)
  private
    Nav: TTnkSubNav;
    FHost: THostInfo;
    FHostTask: THostTask;
    FDoc: TDoctorJob;
    FRes: TDocResult;
    FHasRes: Boolean;
    FAdmin: TAdminJob;
    FInModal: Boolean;
    FConfirmShown: Boolean;
    FLastCnt: TIfCounterArray;
    FLastCntT: QWord;
    FRates: array of TRateHist;
    FTicks: Integer;
    FConns: TConnArray;
    FConnT: QWord;
    FProfiles: TNetProfileArray;
    FUpd: TStringList;            // id|class|hãng|model|ngày|tên
    FDemoT: Integer;
    FNaAlert: TNaAlertState;
    FPwRead: TPwReadThread;
    FPwLoaded: Boolean;
    FPwInfo: TPowerInfo;
    FNaVer: Integer;
    LblTopApps: TLabel;
    // Tổng quan & chẩn đoán
    BtnDiag, BtnFix: TTnkButton;
    XOnline: TCheckBox;
    LblVerdict: TLabel;
    PbPath: TPaintBox;
    LvSteps: TListView;
    MStep: TMemo;
    // Card mạng
    LvNic: TListView;
    LvInfo: TListView;
    PbRate: TPaintBox;
    FRateBox: TPanel;
    BtnIp, BtnToggle, BtnMore: TTnkButton;
    MoreMenu: TTnkPopup;
    // Luồng mạng
    PbFlow: TPaintBox;
    LvConn: TListView;
    XAuto: TCheckBox;
    LblFlow: TLabel;
    // Chia sẻ
    LvShare: TListView;
    ShareMenu: TTnkPopup;
    MShare: TMemo;
    // Hồ sơ
    LvProf: TListView;
    // Driver
    LvDrv, LvUpd: TListView;
    MDrv: TMemo;
    BtnWuInstall: TTnkButton;
    function Bar(P: TWinControl): TPanel;
    function Btn(P: TWinControl; const Cap, AIcon: string; K: TBtnKind; X: Integer; Ev: TNotifyEvent): TTnkButton;
    function Memo(P: TWinControl): TMemo;
    procedure BuildDiag(P: TPanel);
    procedure BuildNic(P: TPanel);
    procedure BuildFlow(P: TPanel);
    procedure BuildShare(P: TPanel);
    procedure BuildProf(P: TPanel);
    procedure BuildDrv(P: TPanel);
    procedure SetHost(H: THostInfo);
    procedure FillAll;
    procedure FillSteps;
    procedure FillNic;
    procedure FillNicDetail;
    procedure FillShare;
    procedure FillProf;
    procedure FillDrv;
    procedure FillDrvDetail;
    procedure FillUpd;
    procedure FillConns;
    procedure PollRates;
    procedure PwRefresh(Sender: TObject);
    function HostOf: THostInfo;
    procedure NetActTick;
    procedure TopAppsClick(Sender: TObject);
    function SelAdapter: THostAdapter;
    function DrvAdapter: THostAdapter;
    function AdapterKey(A: THostAdapter): string;
    function RateOf(const Key: string): Integer;
    procedure RunAct(const A: TAdminAction);
    procedure AdminDone;
    procedure Say(const Msg: string);
    // sự kiện
    procedure DiagClick(Sender: TObject);
    procedure FixClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure StepSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure StepDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure PathPaint(Sender: TObject);
    procedure NicSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure NicDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure RatePaint(Sender: TObject);
    procedure NicBoxResize(Sender: TObject);
    procedure IpClick(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure MoreClick(Sender: TObject);
    procedure MoreRestart(Sender: TObject);
    procedure MoreRenew(Sender: TObject);
    procedure MoreFlush(Sender: TObject);
    procedure MoreProfile(Sender: TObject);
    procedure MoreAdv(Sender: TObject);
    procedure MoreReset(Sender: TObject);
    procedure MoreCopy(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure FlowPaint(Sender: TObject);
    procedure ConnRefreshClick(Sender: TObject);
    procedure DiscoveryClick(Sender: TObject);
    procedure SessionsClick(Sender: TObject);
    procedure ShareTfaClick(Sender: TObject);
    procedure ShareTfaFilesClick(Sender: TObject);
    function SelSharePath: string;
    procedure ProfSaveClick(Sender: TObject);
    procedure ProfApplyClick(Sender: TObject);
    procedure ProfDelClick(Sender: TObject);
    procedure DrvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure VendorClick(Sender: TObject);
    procedure WuSearchClick(Sender: TObject);
    procedure WuInstallClick(Sender: TObject);
    procedure RescanClick(Sender: TObject);
    procedure DevMgrClick(Sender: TObject);
    procedure LongClick(Sender: TObject);
  public
    Demo: Boolean;
    OnStatus: TEmitProc;
    OnLineQuality: TNotifyEvent;   // "Đo dài hạn…" → thẻ Giám sát › Đường truyền
    PgDiag, PgNic, PgFlow, PgShare, PgProf, PgDrv, PgWifi, PgWifiProf: TPanel;
    PgNicTop, PgWifiTop: TPanel;      // trang chính Card mạng / Wi-Fi – bên trong có thanh ngang NicNav / WifiNav
    NicNav, WifiNav: TTnkSubNav;
    { Hoạt động mạng: Ứng dụng · Kết nối (PgFlow) · Cổng đang nghe · Mức dùng dữ liệu }
    PgActTop, PgActApps, PgListen, PgUsage: TPanel;
    ActNav: TTnkSubNav;
    AppsPanel: TNaAppsPanel;
    ListenPanel: TNaListenPanel;
    UsagePanel: TNaUsagePanel;
    OnAlerts: TAlertsEvent;
    OnRunAdmin: TNotifyEvent;
    { Nguồn & đánh thức: Hẹn giờ · Kiểm tra · Ai đánh thức máy? }
    PgPowerTop, PgPwPlans, PgPwCheck, PgPwWake: TPanel;
    PowerNav: TTnkSubNav;
    PwPlans: TPwPlansPanel;
    PwCheck: TPwCheckPanel;
    PwWake: TPwWakersPanel;
    WifiPanel: TWifiPanel;
    WifiProfPanel: TWifiProfPanel;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    procedure Tick;
    { đọc lại thông tin máy (luồng nền) }
    procedure RefreshHost;
    procedure StartDiagnose;
    function OnPage(P: TPanel): Boolean;
    procedure ShowPage(I: Integer);
    function IsWifiPage: Boolean;
    function IsWifiProfPage: Boolean;
    function Busy: Boolean;
    property Host: THostInfo read FHost;
    { thao tác cần quyền (hỏi lại, hiện lệnh) – dùng cho trang Hoạt động mạng }
    procedure RunAction(const A: TAdminAction);
  end;

{ hộp đặt IP / DNS (True = ÁP DỤNG); ConfirmSecs > 0 = tự hoàn tác nếu không xác nhận }
function ShowIpDialog(AOwner: TComponent; A: THostAdapter; var C: TIpConfig; out ConfirmSecs: Integer): Boolean;
{ cấu hình IP hiện tại của card → TIpConfig }
function AdapterConfig(A: THostAdapter): TIpConfig;
{ xác nhận một thao tác cần quyền: nêu việc sẽ làm, lệnh sẽ chạy (dùng chung trang Nhật ký thiết bị) }
function ConfirmAction(AOwner: TComponent; const A: TAdminAction): Boolean;

implementation

uses
  tnk_brand, tnk_i18n, tnk_sys, tnk_model, tnk_oui, tnk_report, tnk_dialogs, tnk_netinfo, tnk_tfaui, tnk_ipamview, tnk_pro,
  tnk_services;

type
  { giữ thông tin máy đã đọc / đang đọc + trạng thái cảnh báo Hoạt động mạng khi dựng lại cửa sổ chính – tnk_services.
    Bộ đo Hoạt động mạng (NaSampler) là toàn cục, không dừng khi SvcRebuilding. }
  THostPark = class
    Host: THostInfo;
    Task: THostTask;
    NaAlert: TNaAlertState;
    destructor Destroy; override;
  end;

const
  PARK_HOST = 'hostview';  {noi18n}

destructor THostPark.Destroy;
begin
  if Task <> nil then
  begin
    Task.WaitFor;
    Task.Host.Free;
    Task.Free;
  end;
  Host.Free;
  NaAlertFree(NaAlert);
  inherited Destroy;
end;

{ ---------- luồng đọc thông tin máy ---------- }

constructor THostTask.Create;
begin
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure THostTask.Execute;
begin
  try
    Host := CollectHost;
  except
    Host := nil;
  end;
  Done := True;
end;

{ ---------- tiện ích ---------- }

function AdapterConfig(A: THostAdapter): TIpConfig;
var
  ip: TIPv4;
  pre: Integer;
begin
  Result := Default(TIpConfig);
  Result.Dhcp := A.Dhcp <> 0;
  Result.Prefix := 24;
  if A.FirstIp4(ip, pre) then
  begin
    Result.Ip := IpToStr(ip);
    Result.Prefix := pre;
  end;
  if A.HasGateway then
    Result.Gateway := A.Gateways[0];
  Result.DnsAuto := Result.Dhcp;
  Result.Dns := Copy(A.Dns, 0, Length(A.Dns));
end;

function StatusColor(S: TDocStatus): TColor;
begin
  case S of
    dsOk: Result := ClrOk;
    dsInfo: Result := ClrBlue;
    dsWarn: Result := ClrWarn;
    dsFail: Result := ClrDanger;
    dsRun: Result := ClrPrimary;
  else
    Result := ClrMuted;
  end;
end;

function JoinS(const A: TStringArray; const Sep: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
  begin
    if i > 0 then
      Result := Result + Sep;
    Result := Result + A[i];
  end;
end;

function RateText(Bps: Double): string;
begin
  if Bps >= 1e9 then
    Result := FormatFloat('0.0', Bps / 1e9) + ' Gbps'  {noi18n}
  else if Bps >= 1e6 then
    Result := FormatFloat('0.0', Bps / 1e6) + ' Mbps'  {noi18n}
  else if Bps >= 1e3 then
    Result := FormatFloat('0', Bps / 1e3) + ' kbps'  {noi18n}
  else
    Result := FormatFloat('0', Bps) + ' bps';  {noi18n}
end;

function BytesText(B: Int64): string;
begin
  if B >= Int64(1) shl 30 then
    Result := FormatFloat('0.0', B / (1 shl 30)) + ' GB'  {noi18n}
  else if B >= 1 shl 20 then
    Result := FormatFloat('0.0', B / (1 shl 20)) + ' MB'  {noi18n}
  else if B >= 1024 then
    Result := FormatFloat('0', B / 1024) + ' KB'  {noi18n}
  else
    Result := IntToStr(B) + ' B';  {noi18n}
end;

function MonoFont: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Consolas';  {noi18n}
  {$ELSE}
  Result := 'DejaVu Sans Mono';  {noi18n}
  {$ENDIF}
end;

{ ---------- hộp thoại chung (mẫu tGKIT: thanh đầu · nội dung · chân cố định) ---------- }

type
  TDlg = class(TForm)
  public
    Ft: TPanel;
    Hd: TTnkHeader;
    W, Y: Integer;
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    function Lbl(const Txt: string; Muted: Boolean = False; Bold: Boolean = False): TLabel;
    function Edit(const AHint: string; X, AW: Integer): TEdit;
  end;

procedure TDlg.OkClick(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function TDlg.Lbl(const Txt: string; Muted: Boolean; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False;
  if Muted then
    Result.Font.Color := ClrMuted
  else
    Result.Font.Color := ClrInk;
  if Bold then
  begin
    Result.Font.Style := [fsBold];
    Result.Font.Name := UIFontHead;
  end;
  Result.Caption := Txt;
  Result.SetBounds(S(24), Y, W - S(48), WrapH(Txt, Result.Font, W - S(48)) + S(2));
  Inc(Y, Result.Height + S(6));
end;

function TDlg.Edit(const AHint: string; X, AW: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Self;
  Result.TextHint := AHint;
  Result.SetBounds(X, Y, AW, S(28));
end;

function NewDlg(AOwner: TComponent; const Title: string; AW: Integer): TDlg;
begin
  Result := TDlg.CreateNew(AOwner, 1);
  Result.Caption := Title;
  Result.BorderStyle := bsDialog;
  Result.Position := poOwnerFormCenter;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.Color := clWhite;
  Result.W := AW;
  Result.ClientWidth := AW;
  Result.Hd := TTnkHeader.Create(Result);
  Result.Hd.Parent := Result;
  Result.Hd.Align := alTop;
  Result.Hd.Height := S(60);
  Result.Hd.SubTitle := Title;
  Result.Ft := MakeFooter(Result, AW);
  Result.Y := S(60) + S(16);
end;

{ nút Hủy (trái) + nút chính (phải) }
function DlgButtons(F: TDlg; const OkCap, OkIcon: string; OkKind: TBtnKind): TTnkButton;
begin
  DlgButton(F, F.Ft, _('Hủy'), '', bkLight, S(24), @F.CancelClick);
  Result := DlgButton(F, F.Ft, OkCap, OkIcon, OkKind, 0, @F.OkClick);
  Result.Upper := True;
  Result.FitWidth;
  Result.Left := F.W - S(24) - Result.Width;
  Result.Tag := 1;
end;

{ xác nhận một thao tác: nêu việc sẽ làm, lệnh sẽ chạy, có cần quyền quản trị không }
function ConfirmAction(AOwner: TComponent; const A: TAdminAction): Boolean;
var
  f: TDlg;
  m: TMemo;
  b: TTnkButton;
begin
  f := NewDlg(AOwner, A.Title, S(620));
  try
    if A.NeedAdmin then
      f.Lbl({$IFDEF WINDOWS}_('Thao tác này cần quyền quản trị: Windows sẽ hỏi (UAC) – tNetKit chỉ chạy đúng lệnh bên dưới, một lần, rồi trở lại bình thường.')
        {$ELSE}_('Thao tác này cần quyền quản trị: hệ thống sẽ hỏi mật khẩu (pkexec) – tNetKit chỉ chạy đúng lệnh bên dưới, một lần.'){$ENDIF})
    else
      f.Lbl(_('Thao tác này không cần quyền quản trị.'));
    if A.ConfirmSecs > 0 then
      f.Lbl(Format(_('An toàn: sau khi áp dụng, bạn có %d giây để bấm GIỮ THAY ĐỔI. Nếu mất mạng / không bấm, cấu hình cũ tự được khôi phục.'),
        [A.ConfirmSecs]), False, True);
    if A.Note <> '' then
      f.Lbl(A.Note, True);
    f.Lbl(_('Lệnh sẽ chạy:'), True);
    m := TMemo.Create(f);
    m.Parent := f;
    m.ReadOnly := True;
    m.WordWrap := True;
    m.ScrollBars := ssAutoVertical;
    m.Font.Name := MonoFont;
    m.Font.Size := FS(8);
    m.Text := A.Preview;
    m.SetBounds(S(24), f.Y, f.W - S(48), S(110));
    f.ClientHeight := m.Top + m.Height + S(20) + f.Ft.Height;
    if A.NeedAdmin then
      b := DlgButtons(f, _('Thực hiện'), 'shield-check', bkPrimary)
    else
      b := DlgButtons(f, _('Thực hiện'), 'play', bkPrimary);
    f.ActiveControl := b;
    Result := f.ShowModal = mrOk;
  finally
    f.Free;
  end;
end;

{ ---------- xác nhận giữ thay đổi (commit-confirmed) ---------- }

type
  TKeepDlg = class(TDlg)
  public
    Job: TAdminJob;
    Left_: Integer;
    Info: TLabel;
    Tmr: TTimer;
    procedure TickT(Sender: TObject);
    procedure KeepClick(Sender: TObject);
    procedure RevertClick(Sender: TObject);
    procedure UpdateText;
  end;

procedure TKeepDlg.UpdateText;
begin
  Info.Caption := Format(_('Đã áp dụng cấu hình mới. Kiểm tra mạng (mở một trang web, máy in, ổ chia sẻ). Còn %d giây – không bấm GIỮ THAY ĐỔI thì cấu hình cũ tự được khôi phục.'),
    [Left_]);
end;

procedure TKeepDlg.TickT(Sender: TObject);
begin
  Dec(Left_);
  if (Job = nil) or (Job.Phase = apDone) then
  begin
    ModalResult := mrAbort;
    Exit;
  end;
  if Left_ <= 0 then
  begin
    Job.Revert;
    ModalResult := mrCancel;
    Exit;
  end;
  UpdateText;
end;

procedure TKeepDlg.KeepClick(Sender: TObject);
begin
  Job.Confirm;
  ModalResult := mrOk;
end;

procedure TKeepDlg.RevertClick(Sender: TObject);
begin
  Job.Revert;
  ModalResult := mrCancel;
end;

procedure ShowKeepDialog(AOwner: TComponent; Job: TAdminJob);
var
  f: TKeepDlg;
  b: TTnkButton;
  el: Integer;
begin
  f := TKeepDlg.CreateNew(AOwner, 1);
  try
    f.Caption := _('Giữ cấu hình mạng mới?');
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    f.FormStyle := fsStayOnTop;
    f.W := S(560);
    f.ClientWidth := f.W;
    f.Hd := TTnkHeader.Create(f);
    f.Hd.Parent := f;
    f.Hd.Align := alTop;
    f.Hd.Height := S(60);
    f.Hd.SubTitle := f.Caption;
    f.Ft := MakeFooter(f, f.W);
    f.Y := S(76);
    f.Job := Job;
    el := Round((Now - Job.AppliedAt) * 86400);
    f.Left_ := Max(5, Job.Action.ConfirmSecs - el - 2);
    f.Info := f.Lbl(StringOfChar('x', 200));
    f.UpdateText;
    DlgButton(f, f.Ft, _('Hoàn tác ngay'), 'undo-2', bkLight, S(24), @f.RevertClick);
    b := DlgButton(f, f.Ft, _('Giữ thay đổi'), 'check', bkPrimary, 0, @f.KeepClick);
    b.Upper := True;
    b.FitWidth;
    b.Left := f.W - S(24) - b.Width;
    b.Tag := 1;
    f.ClientHeight := f.Y + S(14) + f.Ft.Height;
    f.Tmr := TTimer.Create(f);
    f.Tmr.Interval := 1000;
    f.Tmr.OnTimer := @f.TickT;
    f.Tmr.Enabled := True;
    f.ActiveControl := b;
    f.ShowModal;
  finally
    f.Free;
  end;
end;

{ ---------- hộp đặt IP / DNS ---------- }

type
  TIpDlg = class(TDlg)
  public
    RDhcp, RStatic, RDnsAuto, RDnsMan: TRadioButton;
    EIp, EGw, EDns: TEdit;
    CPreset: TTnkCombo;
    XConfirm: TCheckBox;
    LblChk: TLabel;
    procedure ModeChange(Sender: TObject);
    procedure PresetChange(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure PickClick(Sender: TObject);
    procedure ApplyClick(Sender: TObject);
    function Collect(out C: TIpConfig; out Err: string): Boolean;
  end;

procedure TIpDlg.ModeChange(Sender: TObject);
begin
  EIp.Enabled := RStatic.Checked;
  EGw.Enabled := RStatic.Checked;
  if RStatic.Checked and RDnsAuto.Checked then
    RDnsMan.Checked := True;
  RDnsAuto.Enabled := RDhcp.Checked;
  EDns.Enabled := RDnsMan.Checked;
  CPreset.Enabled := RDnsMan.Checked;
end;

procedure TIpDlg.PresetChange(Sender: TObject);
var
  i: Integer;
begin
  i := CPreset.ItemIndex - 1;
  if (i >= 0) and (i <= High(DNS_PRESETS)) then
  begin
    EDns.Text := DNS_PRESETS[i, 1] + ', ' + DNS_PRESETS[i, 2];
    RDnsMan.Checked := True;
  end;
end;

function TIpDlg.Collect(out C: TIpConfig; out Err: string): Boolean;
var
  ip: TIPv4;
  pre: Integer;
  bad: string;
begin
  C := Default(TIpConfig);
  C.Dhcp := RDhcp.Checked;
  C.DnsAuto := RDnsAuto.Checked and RDhcp.Checked;
  if not C.Dhcp then
  begin
    if not ParseIpInput(EIp.Text, ip, pre) then
    begin
      Err := _('Địa chỉ IP không hợp lệ. Nhập dạng 192.168.1.50/24 hoặc 192.168.1.50 255.255.255.0.');
      Exit(False);
    end;
    C.Ip := IpToStr(ip);
    C.Prefix := pre;
    C.Gateway := Trim(EGw.Text);
  end;
  if not C.DnsAuto then
    if not ValidIpList(EDns.Text, C.Dns, bad) then
    begin
      Err := _('DNS không hợp lệ: ') + bad;
      Exit(False);
    end;
  Result := CheckIpConfig(C, Err);
end;

procedure TIpDlg.CheckClick(Sender: TObject);
var
  ip: TIPv4;
  pre: Integer;
  mac: string;
begin
  if not ParseIpInput(EIp.Text, ip, pre) then
  begin
    LblChk.Font.Color := ClrDanger;
    LblChk.Caption := _('Nhập địa chỉ IP trước.');
    Exit;
  end;
  Screen.Cursor := crHourGlass;
  try
    if IpInUse(IpToStr(ip), mac) then
    begin
      LblChk.Font.Color := ClrDanger;
      LblChk.Caption := Format(_('%s đã có máy dùng %s – chọn địa chỉ khác để tránh trùng IP.'), [IpToStr(ip), mac]);
    end
    else
    begin
      LblChk.Font.Color := ClrOk;
      LblChk.Caption := Format(_('%s đang trống (không có máy trả lời).'), [IpToStr(ip)]);
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

{ gợi ý IP trống (ngoài vùng DHCP, chưa giữ chỗ, đã thử ping + ARP) gần IP đang nhập / gateway }
procedure TIpDlg.PickClick(Sender: TObject);
var
  ip: TIPv4;
  pre: Integer;
  nr, v: string;
begin
  nr := EGw.Text;
  pre := 24;
  if ParseIpInput(EIp.Text, ip, pre) then
    nr := IpToStr(ip);
  v := PickFreeIp(Self, Trim(nr), GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  if v = '' then
    Exit;
  RStatic.Checked := True;
  EIp.Text := v + '/' + IntToStr(pre);
  LblChk.Font.Color := ClrOk;
  LblChk.Caption := Format(_('%s đang trống (không có máy trả lời).'), [v]);
end;

procedure TIpDlg.ApplyClick(Sender: TObject);
var
  c: TIpConfig;
  err: string;
begin
  if not Collect(c, err) then
  begin
    MessageDlg(AppName, err, mtWarning, [mbOK], 0);
    Exit;
  end;
  ModalResult := mrOk;
end;

function ShowIpDialog(AOwner: TComponent; A: THostAdapter; var C: TIpConfig; out ConfirmSecs: Integer): Boolean;
var
  f: TIpDlg;
  b: TTnkButton;
  i, x: Integer;
  err: string;
  sec: TLabel;

  function Radio(const Cap: string; G: TWinControl; X_: Integer): TRadioButton;
  begin
    Result := TRadioButton.Create(f);
    Result.Parent := G;
    Result.Caption := Cap;
    Result.SetBounds(X_, f.Y, S(250), S(24));
    Result.OnChange := @f.ModeChange;
  end;

  function Group: TPanel;
  begin
    Result := TPanel.Create(f);
    Result.Parent := f;
    Result.BevelOuter := bvNone;
    Result.Color := clWhite;
    Result.SetBounds(0, 0, f.W, S(30));
  end;

var
  g1, g2: TPanel;
begin
  ConfirmSecs := 0;
  f := TIpDlg.CreateNew(AOwner, 1);
  try
    f.Caption := Format(_('Cấu hình IP – %s'), [A.Name]);
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    f.W := S(600);
    f.ClientWidth := f.W;
    f.Hd := TTnkHeader.Create(f);
    f.Hd.Parent := f;
    f.Hd.Align := alTop;
    f.Hd.Height := S(60);
    f.Hd.SubTitle := f.Caption;
    f.Ft := MakeFooter(f, f.W);
    f.Y := S(76);
    f.Lbl(Format(_('Hiện tại: %s'), [ProfileText(AdapterConfig(A))]), True);
    sec := f.Lbl(_('Địa chỉ IPv4'), False, True);
    sec.Height := S(20);
    g1 := Group;
    g1.Top := f.Y;
    f.Y := 0;
    f.RDhcp := Radio(_('Tự động (DHCP)'), g1, S(24));
    f.RStatic := Radio(_('Đặt IP tĩnh'), g1, S(250));
    f.Y := g1.Top + g1.Height + S(4);
    x := S(24);
    f.EIp := f.Edit(_('IP/prefix, VD 192.168.1.50/24'), x, S(260));
    f.EGw := f.Edit(_('Gateway, VD 192.168.1.1'), x + S(270), S(200));
    Inc(f.Y, S(36));
    b := DlgButton(f, f, _('Kiểm tra IP trùng'), 'search', bkLight, x, @f.CheckClick);
    b.Top := f.Y;
    b.Height := S(30);
    b := DlgButton(f, f, _('Chọn IP trống…'), 'layout-grid', bkLight, b.Left + b.Width + S(6), @f.PickClick);
    b.Top := f.Y;
    b.Height := S(30);
    b.Hint := _('Gợi ý IP chưa ai dùng, ngoài vùng DHCP, chưa giữ chỗ (Kho thiết bị › Địa chỉ IP).');
    b.ShowHint := True;
    f.LblChk := TLabel.Create(f);
    f.LblChk.Parent := f;
    f.LblChk.ShowAccelChar := False;
    f.LblChk.AutoSize := False;
    f.LblChk.WordWrap := True;
    f.LblChk.SetBounds(b.Left + b.Width + S(10), f.Y - S(2), f.W - b.Left - b.Width - S(34), S(40));
    f.LblChk.Font.Color := ClrMuted;
    f.LblChk.Caption := _('Chọn IP ngoài dải cấp phát DHCP của router để tránh trùng.');
    Inc(f.Y, S(44));
    sec := f.Lbl(_('Máy chủ DNS'), False, True);
    sec.Height := S(20);
    g2 := Group;
    g2.Top := f.Y;
    f.Y := 0;
    f.RDnsAuto := Radio(_('Tự động (theo DHCP)'), g2, S(24));
    f.RDnsMan := Radio(_('Nhập DNS'), g2, S(250));
    f.Y := g2.Top + g2.Height + S(4);
    f.CPreset := TTnkCombo.Create(f);
    f.CPreset.Parent := f;
    f.CPreset.Style := csDropDownList;
    f.CPreset.Items.Add(_('Chọn nhanh…'));
    for i := 0 to High(DNS_PRESETS) do
      f.CPreset.Items.Add(DNS_PRESETS[i, 0] + '  (' + DNS_PRESETS[i, 1] + ')');
    f.CPreset.ItemIndex := 0;
    f.CPreset.SetBounds(x, f.Y, S(200), S(28));
    f.CPreset.OnChange := @f.PresetChange;
    f.EDns := f.Edit(_('VD 1.1.1.1, 8.8.8.8'), x + S(210), S(320));
    Inc(f.Y, S(40));
    f.XConfirm := TCheckBox.Create(f);
    f.XConfirm.Parent := f;
    f.XConfirm.Caption := _('Tự hoàn tác sau 60 giây nếu tôi không xác nhận (khuyên dùng)');
    f.XConfirm.Checked := True;
    f.XConfirm.SetBounds(x, f.Y, f.W - S(48), S(24));
    Inc(f.Y, S(30));
    f.ClientHeight := f.Y + S(10) + f.Ft.Height;
    // điền giá trị
    f.RDhcp.Checked := C.Dhcp;
    f.RStatic.Checked := not C.Dhcp;
    if C.Ip <> '' then
      f.EIp.Text := C.Ip + '/' + IntToStr(C.Prefix);
    f.EGw.Text := C.Gateway;
    f.RDnsAuto.Checked := C.DnsAuto;
    f.RDnsMan.Checked := not C.DnsAuto;
    f.EDns.Text := JoinS(C.Dns, ', ');
    f.ModeChange(nil);
    DlgButton(f, f.Ft, _('Hủy'), '', bkLight, S(24), @f.CancelClick);
    b := DlgButton(f, f.Ft, _('Áp dụng'), 'shield-check', bkPrimary, 0, @f.ApplyClick);
    b.Upper := True;
    b.FitWidth;
    b.Left := f.W - S(24) - b.Width;
    b.Tag := 1;
    Result := f.ShowModal = mrOk;
    if Result then
    begin
      f.Collect(C, err);
      if f.XConfirm.Checked then
        ConfirmSecs := 60;
    end;
  finally
    f.Free;
  end;
end;

{ ---------- hộp thuộc tính nâng cao ---------- }

type
  TAdvDlg = class(TDlg)
  public
    Ad: THostAdapter;
    CProp, CVal: TTnkCombo;
    EVal: TEdit;
    procedure PropChange(Sender: TObject);
  end;

procedure TAdvDlg.PropChange(Sender: TObject);
var
  i, k: Integer;
begin
  k := CProp.ItemIndex;
  if (k < 0) or (k > High(Ad.Adv)) then
    Exit;
  CVal.Items.Clear;
  for i := 0 to High(Ad.Adv[k].Choices) do
    CVal.Items.Add(Ad.Adv[k].Choices[i]);
  if CVal.Items.Count > 0 then
    CVal.ItemIndex := Max(0, CVal.Items.IndexOf(Ad.Adv[k].Value));
  EVal.Text := Ad.Adv[k].RegValue;
  EVal.Visible := CVal.Items.Count = 0;
  CVal.Visible := CVal.Items.Count > 0;
end;

function ShowAdvDialog(AOwner: TComponent; A: THostAdapter; out Keyword, RegValue, Display: string): Boolean;
var
  f: TAdvDlg;
  i, k: Integer;
begin
  Result := False;
  if Length(A.Adv) = 0 then
  begin
    MessageDlg(AppName, _('Không đọc được thuộc tính nâng cao của card này (chỉ có trên Windows, card vật lý).'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  f := TAdvDlg.CreateNew(AOwner, 1);
  try
    f.Caption := Format(_('Thuộc tính nâng cao – %s'), [A.Name]);
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    f.W := S(560);
    f.ClientWidth := f.W;
    f.Hd := TTnkHeader.Create(f);
    f.Hd.Parent := f;
    f.Hd.Align := alTop;
    f.Hd.Height := S(60);
    f.Hd.SubTitle := f.Caption;
    f.Ft := MakeFooter(f, f.W);
    f.Y := S(76);
    f.Ad := A;
    f.Lbl(_('Thuộc tính của driver (như tab Advanced trong Device Manager). Đổi xong card sẽ kết nối lại vài giây.'), True);
    f.CProp := TTnkCombo.Create(f);
    f.CProp.Parent := f;
    f.CProp.Style := csDropDownList;
    for i := 0 to High(A.Adv) do
      f.CProp.Items.Add(A.Adv[i].Name + '  =  ' + A.Adv[i].Value);
    f.CProp.SetBounds(S(24), f.Y, f.W - S(48), S(28));
    Inc(f.Y, S(40));
    f.Lbl(_('Giá trị mới:'), True);
    f.CVal := TTnkCombo.Create(f);
    f.CVal.Parent := f;
    f.CVal.Style := csDropDownList;
    f.CVal.SetBounds(S(24), f.Y, S(300), S(28));
    f.EVal := f.Edit('', S(24), S(300));
    Inc(f.Y, S(40));
    f.ClientHeight := f.Y + S(10) + f.Ft.Height;
    DlgButtons(f, _('Đổi'), 'shield-check', bkPrimary);
    f.CProp.ItemIndex := 0;
    f.CProp.OnChange := @f.PropChange;
    f.PropChange(nil);
    if f.ShowModal <> mrOk then
      Exit;
    k := f.CProp.ItemIndex;
    Keyword := A.Adv[k].Keyword;
    if f.CVal.Items.Count > 0 then
    begin
      Display := f.CVal.Items[f.CVal.ItemIndex];
      if f.CVal.ItemIndex <= High(A.Adv[k].RegChoices) then
        RegValue := A.Adv[k].RegChoices[f.CVal.ItemIndex]
      else
        RegValue := Display;
    end
    else
    begin
      RegValue := Trim(f.EVal.Text);
      Display := RegValue;
    end;
    Result := (Keyword <> '') and (RegValue <> '');
  finally
    f.Free;
  end;
end;


{ ---------- THostPanel: dựng giao diện ---------- }

function THostPanel.Bar(P: TWinControl): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := P;
  Result.Align := alTop;
  Result.Height := S(50);
  Result.BevelOuter := bvNone;
  Result.Color := clWhite;
end;

function THostPanel.Btn(P: TWinControl; const Cap, AIcon: string; K: TBtnKind; X: Integer; Ev: TNotifyEvent): TTnkButton;
begin
  Result := MkBtn(Self, P, Cap, AIcon, K, X, Ev);
  if K = bkPrimary then
  begin
    Result.Upper := True;
    Result.FitWidth;
  end;
end;

function THostPanel.Memo(P: TWinControl): TMemo;
begin
  Result := TMemo.Create(Self);
  Result.Parent := P;
  Result.Align := alClient;
  Result.ReadOnly := True;
  Result.ScrollBars := ssAutoBoth;
  Result.WordWrap := False;
  Result.Font.Name := MonoFont;
  Result.Font.Size := FS(9);
  Result.Color := clWhite;
end;

function RightOf(C: TControl): Integer;
begin
  Result := C.Left + C.Width + S(6);
end;

function Box(AOwner: TComponent; P: TWinControl; AAlign: TAlign; H: Integer): TPanel;
begin
  Result := TPanel.Create(AOwner);
  Result.Parent := P;
  Result.Align := AAlign;
  if AAlign in [alTop, alBottom] then
    Result.Height := H
  else
    Result.Width := H;
  Result.BevelOuter := bvNone;
  Result.Color := ClrBg;
  Result.BorderSpacing.Around := S(8);
end;

constructor THostPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  pk: THostPark;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FUpd := TStringList.Create;
  FRes := NewDocResult;
  Nav := TTnkSubNav.CreateNav(Self, Self, True);
  PgDiag := Nav.AddPage(_('Tổng quan & chẩn đoán'), 'stethoscope');
  PgNicTop := Nav.AddPage(_('Card mạng'), 'ethernet-port');
  PgWifiTop := Nav.AddPage('Wi-Fi', 'wifi');  {noi18n}
  PgActTop := Nav.AddPage(_('Hoạt động mạng'), 'activity');
  PgShare := Nav.AddPage(_('Chia sẻ'), 'share-2');
  PgPowerTop := Nav.AddPage(_('Nguồn & đánh thức'), 'power');
  Nav.SetHint(PgDiag, _('Kiểm tra 7 bước: card & cáp → IP → router → DNS → Internet → chất lượng → cấu hình; kèm nút xử lý.'));
  Nav.SetHint(PgNicTop, _('Mọi card mạng: thông tin & lưu lượng · cấu hình IP / DNS và hồ sơ IP · driver.'));
  Nav.SetHint(PgWifiTop, _('Wi-Fi xung quanh (kênh, tín hiệu, khảo sát theo phòng) và mạng Wi-Fi máy này đã lưu.'));
  Nav.SetHint(PgActTop, _('Ứng dụng nào đang dùng mạng (băng thông thời gian thực), kết nối, cổng đang nghe, mức dùng dữ liệu – như Resource Monitor › Network.'));
  Nav.SetHint(PgPowerTop, _('Hẹn giờ ngủ đông / ngủ rồi tự bật lại, kiểm tra điều kiện & Wake-on-LAN, ai đánh thức máy.'));
  PowerNav := TTnkSubNav.CreateNav(Self, PgPowerTop, False);
  PgPwPlans := PowerNav.AddPage(_('Hẹn giờ'), 'calendar-clock');
  PgPwCheck := PowerNav.AddPage(_('Kiểm tra & Wake-on-LAN'), 'list-checks');
  PgPwWake := PowerNav.AddPage(_('Ai đánh thức máy?'), 'scroll-text');
  PowerNav.SetHint(PgPwPlans, _('Cho máy ngủ đông / ngủ và tự bật lại đúng giờ (một lần hoặc theo lịch).'));
  PowerNav.SetHint(PgPwCheck, _('Máy có đủ điều kiện tự dậy / nhận Wake-on-LAN không – kèm nút sửa.'));
  PowerNav.SetHint(PgPwWake, _('Lần dậy gần đây do đâu, thiết bị và hẹn giờ được phép đánh thức máy.'));
  { Hoạt động mạng › Ứng dụng · Kết nối · Cổng đang nghe · Mức dùng dữ liệu }
  ActNav := TTnkSubNav.CreateNav(Self, PgActTop, False);
  PgActApps := ActNav.AddPage(_('Ứng dụng'), 'app-window');
  PgFlow := ActNav.AddPage(_('Kết nối'), 'arrow-left-right');
  PgListen := ActNav.AddPage(_('Cổng đang nghe'), 'radio-tower');
  PgUsage := ActNav.AddPage(_('Mức dùng dữ liệu'), 'chart-column');
  ActNav.SetHint(PgActApps, _('Băng thông theo ứng dụng: gửi / nhận mỗi giây, đã trao đổi, kết nối, nơi nhiều nhất (như cột Network của Task Manager).'));
  ActNav.SetHint(PgFlow, _('Tiến trình nào đang kết nối đi đâu (như netstat / Resource Monitor).'));
  ActNav.SetHint(PgListen, _('Chương trình đang chờ kết nối tới: mở ra mạng hay chỉ máy này, tường lửa, dịch vụ cần lưu ý.'));
  ActNav.SetHint(PgUsage, _('Mỗi ứng dụng đã dùng bao nhiêu dữ liệu theo ngày / tháng, theo mạng (PRO).'));
  Nav.SetHint(PgShare, _('Thư mục chia sẻ của máy này, ổ mạng đã ánh xạ, SMB, network discovery.'));
  { Card mạng › Thông tin · Cấu hình IP · Driver }
  NicNav := TTnkSubNav.CreateNav(Self, PgNicTop, False);
  PgNic := NicNav.AddPage(_('Thông tin'), 'info');
  PgProf := NicNav.AddPage(_('Cấu hình IP'), 'bookmark');
  PgDrv := NicNav.AddPage(_('Driver'), 'hard-drive-download');
  NicNav.SetHint(PgNic, _('Mọi card mạng: trạng thái, tốc độ, IP, DNS, Wi-Fi, lưu lượng; đổi IP / DNS có tự hoàn tác.'));
  NicNav.SetHint(PgProf, _('Lưu nhiều cấu hình IP (công ty / nhà / thiết bị) và đổi nhanh.'));
  NicNav.SetHint(PgDrv, _('Driver card mạng: phiên bản, lỗi thiết bị, trang hãng, Windows Update.'));
  { Wi-Fi › Xung quanh · Đã lưu }
  WifiNav := TTnkSubNav.CreateNav(Self, PgWifiTop, False);
  PgWifi := WifiNav.AddPage(_('Xung quanh'), 'radar');
  PgWifiProf := WifiNav.AddPage(_('Đã lưu'), 'key-round');
  WifiNav.SetHint(PgWifi, _('Mạng Wi-Fi xung quanh: kênh, độ rộng, tín hiệu dBm, nhiễu cùng kênh, gợi ý kênh, khảo sát theo phòng.'));
  WifiNav.SetHint(PgWifiProf, _('Mạng Wi-Fi máy này đã lưu: bảo mật, lịch sử kết nối, xem / chép mật khẩu, mã QR, in thẻ Wi-Fi khách.'));
  BuildDiag(PgDiag);
  BuildNic(PgNic);
  BuildFlow(PgFlow);
  BuildShare(PgShare);
  BuildProf(PgProf);
  BuildDrv(PgDrv);
  AppsPanel := TNaAppsPanel.CreatePanel(Self, PgActApps, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  AppsPanel.OnRunAct := @RunAction;
  ListenPanel := TNaListenPanel.CreatePanel(Self, PgListen, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  UsagePanel := TNaUsagePanel.CreatePanel(Self, PgUsage, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  NaAlertInit(FNaAlert);
  PwPlans := TPwPlansPanel.CreatePanel(Self, PgPwPlans, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  PwPlans.OnRunAct := @RunAction;
  PwCheck := TPwCheckPanel.CreatePanel(Self, PgPwCheck, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  PwCheck.OnRunAct := @RunAction;
  PwCheck.OnRefresh := @PwRefresh;
  PwCheck.GetHost := @HostOf;
  PwWake := TPwWakersPanel.CreatePanel(Self, PgPwWake);
  PwWake.OnRunAct := @RunAction;
  PwWake.OnRefresh := @PwRefresh;
  FNaVer := -1;
  WifiPanel := TWifiPanel.CreatePanel(Self, PgWifi, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  WifiProfPanel := TWifiProfPanel.CreatePanel(Self, PgWifiProf, GetEnvironmentVariable('TNK_DEMO') <> '');  {noi18n}
  pk := THostPark(SvcTake(PARK_HOST));
  if pk <> nil then
  begin
    NaAlertFree(FNaAlert);
    FNaAlert := pk.NaAlert;
    NaAlertInit(pk.NaAlert);
    FHostTask := pk.Task;
    pk.Task := nil;
    FHost := pk.Host;
    pk.Host := nil;
    pk.Free;
    if FHost <> nil then
      FillAll;
  end;
end;

destructor THostPanel.Destroy;
var
  pk: THostPark;
begin
  if SvcRebuilding then
  begin
    pk := THostPark.Create;
    pk.Host := FHost;
    pk.Task := FHostTask;
    pk.NaAlert := FNaAlert;
    NaAlertInit(FNaAlert);   // bản ghi đã chuyển sang pk – panel cũ giữ bản rỗng để NaAlertFree bên dưới không đụng
    FHost := nil;
    FHostTask := nil;
    SvcPark(PARK_HOST, pk);
  end;
  if FPwRead <> nil then
  begin
    FPwRead.WaitFor;
    FreeAndNil(FPwRead);
  end;
  if not SvcRebuilding then
    NaStopSampler;
  NaAlertFree(FNaAlert);
  if FDoc <> nil then
  begin
    FDoc.Stop := True;
    FDoc.WaitFor;
    FreeAndNil(FDoc);
  end;
  if FHostTask <> nil then
  begin
    FHostTask.WaitFor;
    FHostTask.Host.Free;
    FreeAndNil(FHostTask);
  end;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  FHost.Free;
  FUpd.Free;
  inherited Destroy;
end;

procedure THostPanel.LongClick(Sender: TObject);
begin
  if Assigned(OnLineQuality) then
    OnLineQuality(Self);
end;

procedure THostPanel.BuildDiag(P: TPanel);
var
  b: TPanel;
  bt: TTnkButton;
  tp, bottom, fixBar: TPanel;
  sp: TSplitter;
begin
  b := Bar(P);
  BtnDiag := Btn(b, _('Chẩn đoán mạng'), 'stethoscope', bkPrimary, S(14), @DiagClick);
  XOnline := TCheckBox.Create(Self);
  XOnline.Parent := b;
  XOnline.Caption := _('Kiểm tra cả Internet');
  XOnline.Hint := _('Bật: thử kết nối 1.1.1.1 / 8.8.8.8, trang kiểm tra Wi-Fi đăng nhập (captive portal) và IP công cộng. Tắt: chỉ kiểm tra trong mạng nội bộ.');
  XOnline.ShowHint := True;
  XOnline.Checked := True;
  XOnline.SetBounds(RightOf(BtnDiag) + S(8), S(15), S(190), S(24));
  bt := Btn(b, _('Báo cáo'), 'file-text', bkLight, XOnline.Left + XOnline.Width + S(6), @ReportClick);
  bt := Btn(b, _('Sao chép'), 'copy', bkLight, RightOf(bt), @CopyClick);
  bt := Btn(b, _('Đo dài hạn…'), 'activity', bkLight, RightOf(bt), @LongClick);
  bt.Hint := _('Mạng chập chờn lúc có lúc không? Đo liên tục tới router, nhà mạng và Internet để biết lỗi nằm ở đâu (Giám sát › Đường truyền).');
  bt.ShowHint := True;
  tp := Box(Self, P, alTop, S(168));
  tp.Top := b.Top + b.Height + 1;
  tp.Color := clWhite;
  LblVerdict := TLabel.Create(Self);
  LblVerdict.Parent := tp;
  LblVerdict.Align := alTop;
  LblVerdict.ShowAccelChar := False;
  LblVerdict.Font.Name := UIFontHead;
  LblVerdict.Font.Size := FS(11);
  LblVerdict.Font.Style := [fsBold];
  LblVerdict.BorderSpacing.Left := S(12);
  LblVerdict.BorderSpacing.Top := S(8);
  LblVerdict.Caption := _('Bấm CHẨN ĐOÁN MẠNG để kiểm tra từng lớp từ card mạng đến Internet.');
  LblTopApps := TLabel.Create(Self);
  LblTopApps.Parent := tp;
  LblTopApps.Align := alBottom;
  LblTopApps.ShowAccelChar := False;
  LblTopApps.Font.Color := ClrPrimary;
  LblTopApps.Cursor := crHandPoint;
  LblTopApps.BorderSpacing.Left := S(12);
  LblTopApps.BorderSpacing.Bottom := S(6);
  LblTopApps.Caption := _('Ứng dụng nào đang dùng mạng? Xem Hoạt động mạng ›');
  LblTopApps.OnClick := @TopAppsClick;
  PbPath := TPaintBox.Create(Self);
  PbPath.Parent := tp;
  PbPath.Align := alClient;
  PbPath.OnPaint := @PathPaint;
  bottom := Box(Self, P, alBottom, S(170));
  bottom.Color := clWhite;
  fixBar := TPanel.Create(Self);
  fixBar.Parent := bottom;
  fixBar.Align := alBottom;
  fixBar.Height := S(48);
  fixBar.BevelOuter := bvNone;
  fixBar.Color := clWhite;
  BtnFix := Btn(fixBar, _('Xử lý'), 'wrench', bkPrimary, S(8), @FixClick);
  BtnFix.Top := S(6);
  BtnFix.Visible := False;
  MStep := Memo(bottom);
  MStep.WordWrap := True;
  MStep.ScrollBars := ssAutoVertical;
  MStep.Font.Name := UIFontBody;
  sp := TSplitter.Create(Self);
  sp.Parent := P;
  sp.Align := alBottom;
  LvSteps := MkLv(Self, P, [_('Bước'), _('Lớp OSI'), _('Kết quả'), _('Tóm tắt')], [210, 220, 110, 560]);
  LvSteps.OnSelectItem := @StepSelect;
  LvSteps.OnCustomDrawSubItem := @StepDraw;
  FillSteps;
end;

procedure THostPanel.BuildNic(P: TPanel);
var
  b, rp, gr: TPanel;
  bt: TTnkButton;
  sp: TSplitter;
begin
  b := Bar(P);
  bt := Btn(b, _('Làm mới'), 'refresh-cw', bkLight, S(14), @RefreshClick);
  BtnIp := Btn(b, _('Đặt IP / DNS…'), 'settings-2', bkPrimary, RightOf(bt) + S(8), @IpClick);
  BtnToggle := Btn(b, _('Tắt card'), 'power', bkLight, RightOf(BtnIp), @ToggleClick);
  BtnMore := Btn(b, _('Thao tác khác'), 'list', bkLight, RightOf(BtnToggle), @MoreClick);
  MoreMenu := TTnkPopup.Create(Self);
  MoreMenu.Items.Add(NewItem(_('Khởi động lại card'), 0, False, True, @MoreRestart, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Xin lại địa chỉ IP (DHCP renew)'), 0, False, True, @MoreRenew, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Xóa bộ nhớ đệm DNS'), 0, False, True, @MoreFlush, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Đổi hồ sơ mạng Công cộng ↔ Riêng tư'), 0, False, True, @MoreProfile, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Thuộc tính nâng cao (driver)…'), 0, False, True, @MoreAdv, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Sao chép thông tin card'), 0, False, True, @MoreCopy, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Đặt lại TCP/IP & Winsock (cần khởi động lại máy)'), 0, False, True, @MoreReset, 0, ''));
  MoreMenu.SetIcons(['rotate-ccw', 'refresh-cw', 'trash-2', 'shield-check', 'sliders-horizontal', '', 'copy', '', 'triangle-alert']);
  rp := Box(Self, P, alRight, S(470));
  rp.Color := clWhite;
  gr := TPanel.Create(Self);
  gr.Parent := rp;
  gr.Align := alBottom;
  gr.Height := S(150);
  FRateBox := gr;
  rp.OnResize := @NicBoxResize;
  gr.BevelOuter := bvNone;
  gr.Color := clWhite;
  PbRate := TPaintBox.Create(Self);
  PbRate.Parent := gr;
  PbRate.Align := alClient;
  PbRate.OnPaint := @RatePaint;
  LvInfo := MkLv(Self, rp, [_('Thuộc tính'), _('Giá trị')], [160, 290]);
  sp := TSplitter.Create(Self);
  sp.Parent := P;
  sp.Align := alRight;
  LvNic := MkLv(Self, P, [_('Card mạng'), _('Loại'), _('Trạng thái'), _('Địa chỉ IPv4'), _('Tốc độ'), _('Nhận / gửi')],
    [150, 110, 110, 130, 80, 170]);
  LvNic.OnSelectItem := @NicSelect;
  LvNic.OnCustomDrawSubItem := @NicDraw;
end;

procedure THostPanel.BuildFlow(P: TPanel);
var
  b, tp: TPanel;
  bt: TTnkButton;
  sp: TSplitter;
begin
  b := Bar(P);
  bt := Btn(b, _('Làm mới'), 'refresh-cw', bkLight, S(14), @ConnRefreshClick);
  XAuto := TCheckBox.Create(Self);
  XAuto.Parent := b;
  XAuto.Caption := _('Tự làm mới (3 giây)');
  XAuto.Checked := True;
  XAuto.SetBounds(RightOf(bt) + S(8), S(15), S(180), S(24));
  LblFlow := TLabel.Create(Self);
  LblFlow.Parent := b;
  LblFlow.ShowAccelChar := False;
  LblFlow.Font.Color := ClrMuted;
  LblFlow.SetBounds(XAuto.Left + XAuto.Width + S(10), S(17), S(700), S(20));
  tp := Box(Self, P, alTop, S(300));
  tp.Top := b.Top + b.Height + 1;
  tp.Color := clWhite;
  PbFlow := TPaintBox.Create(Self);
  PbFlow.Parent := tp;
  PbFlow.Align := alClient;
  PbFlow.OnPaint := @FlowPaint;
  sp := TSplitter.Create(Self);
  sp.Parent := P;
  sp.Align := alTop;
  sp.Top := tp.Top + tp.Height + 1;
  LvConn := MkLv(Self, P, [_('Giao thức'), _('Tiến trình'), _('Cục bộ'), _('Từ xa'), _('Trạng thái'), _('Hướng'),
    _('Đã gửi / nhận')], [70, 180, 180, 200, 110, 110, 160]);
end;

procedure THostPanel.BuildShare(P: TPanel);
var
  b, bt: TPanel;
  x: TTnkButton;
  sp: TSplitter;
begin
  b := Bar(P);
  x := Btn(b, _('Làm mới'), 'refresh-cw', bkLight, S(14), @RefreshClick);
  x := Btn(b, _('Bật tìm thiết bị & chia sẻ'), 'shield-check', bkLight, RightOf(x) + S(8), @DiscoveryClick);
  x.Hint := _('Bật Network Discovery và File and Printer Sharing cho hồ sơ Riêng tư (Private) – cần quyền quản trị.');
  x.ShowHint := True;
  x := Btn(b, _('Ai đang mở tệp chia sẻ?'), 'list', bkLight, RightOf(x), @SessionsClick);
  x.Hint := _('Mở tFolderAudit › Ổ đĩa & chia sẻ: phiên kết nối và tệp đang mở qua chia sẻ (phần quản lý thư mục do tFolderAudit làm).');
  x.Hint := _('Danh sách phiên SMB và tệp đang mở trên máy này (Get-SmbSession / Get-SmbOpenFile) – cần quyền quản trị.');
  x.ShowHint := True;
  bt := Box(Self, P, alBottom, S(230));
  bt.Color := clWhite;
  MShare := Memo(bt);
  MShare.Font.Name := UIFontBody;
  sp := TSplitter.Create(Self);
  sp.Parent := P;
  sp.Align := alBottom;
  LvShare := MkLv(Self, P, [_('Tên chia sẻ'), _('Đường dẫn'), _('Quyền chia sẻ'), _('Mô tả')], [160, 260, 330, 220]);
  x := Btn(b, _('Mở bằng tFolderAudit'), 'folder-search', bkLight, RightOf(x), @ShareTfaClick);
  x.Hint := _('Quét thư mục chia sẻ đang chọn bằng tFolderAudit (app kiểm kê dung lượng & phân quyền thư mục của tinsoftware), mở thẻ Phân quyền.');
  x.ShowHint := True;
  ShareMenu := TTnkPopup.Create(Self);
  ShareMenu.Items.Add(NewItem(_('Mở bằng tFolderAudit (phân quyền)'), 0, False, True, @ShareTfaClick, 0, ''));
  ShareMenu.Items.Add(NewItem(_('Tìm file lớn nhất bằng tFolderAudit'), 0, False, True, @ShareTfaFilesClick, 0, ''));
  ShareMenu.SetIcons(['folder-search', 'hard-drive']);
  LvShare.PopupMenu := ShareMenu;
end;

{ đường dẫn trên máy này của chia sẻ đang chọn ('' nếu chưa chọn) }
function THostPanel.SelSharePath: string;
begin
  Result := '';
  if (LvShare.Selected <> nil) and (LvShare.Selected.SubItems.Count > 0) then
    Result := LvShare.Selected.SubItems[0];
  if Result = '' then
    MessageDlg(AppName, _('Chọn một thư mục chia sẻ trong danh sách trước.'), mtInformation, [mbOK], 0);
end;

procedure THostPanel.ShareTfaClick(Sender: TObject);
var
  p: string;
begin
  p := SelSharePath;
  if p <> '' then
    TfaOpen(p, 'perm');  {noi18n}
end;

procedure THostPanel.ShareTfaFilesClick(Sender: TObject);
var
  p: string;
begin
  p := SelSharePath;
  if p <> '' then
    TfaOpen(p, 'files');  {noi18n}
end;

procedure THostPanel.BuildProf(P: TPanel);
var
  b: TPanel;
  x: TTnkButton;
  lb: TLabel;
begin
  b := Bar(P);
  x := Btn(b, _('Lưu cấu hình hiện tại…'), 'save', bkLight, S(14), @ProfSaveClick);
  x := Btn(b, _('Áp dụng'), 'play', bkPrimary, RightOf(x) + S(8), @ProfApplyClick);
  x := Btn(b, _('Xóa'), 'trash-2', bkLight, RightOf(x), @ProfDelClick);
  lb := TLabel.Create(Self);
  lb.Parent := b;
  lb.ShowAccelChar := False;
  lb.Font.Color := ClrMuted;
  lb.SetBounds(RightOf(x) + S(10), S(17), S(700), S(20));
  lb.Caption := _('Áp dụng cho card đang chọn ở trang Card mạng (mặc định: card đang ra Internet); tự hoàn tác sau 60 giây nếu không xác nhận.');
  LvProf := MkLv(Self, P, [_('Tên hồ sơ'), _('Cấu hình')], [220, 700]);
end;

procedure THostPanel.BuildDrv(P: TPanel);
var
  b, bt, up: TPanel;
  x: TTnkButton;
  sp, sp2: TSplitter;
begin
  b := Bar(P);
  x := Btn(b, _('Trang hỗ trợ của hãng'), 'external-link', bkLight, S(14), @VendorClick);
  x := Btn(b, _('Tìm trên Windows Update'), 'search', bkPrimary, RightOf(x) + S(8), @WuSearchClick);
  BtnWuInstall := Btn(b, _('Cài bản đã chọn'), 'download', bkLight, RightOf(x), @WuInstallClick);
  BtnWuInstall.Enabled := False;
  x := Btn(b, _('Quét lại phần cứng'), 'refresh-cw', bkLight, RightOf(BtnWuInstall), @RescanClick);
  x.Hint := _('pnputil /scan-devices – như "Scan for hardware changes" trong Device Manager (cần quyền quản trị).');
  x.ShowHint := True;
  Btn(b, _('Device Manager'), 'external-link', bkLight, RightOf(x), @DevMgrClick);
  bt := Box(Self, P, alBottom, S(170));
  bt.Color := clWhite;
  MDrv := Memo(bt);
  MDrv.Font.Name := UIFontBody;
  MDrv.WordWrap := True;
  sp := TSplitter.Create(Self);
  sp.Parent := P;
  sp.Align := alBottom;
  up := Box(Self, P, alBottom, S(150));
  up.Color := clWhite;
  LvUpd := MkLv(Self, up, [_('Driver trên Windows Update'), _('Hãng'), _('Model'), _('Ngày')], [430, 150, 240, 100]);
  LvUpd.Checkboxes := True;
  sp2 := TSplitter.Create(Self);
  sp2.Parent := P;
  sp2.Align := alBottom;
  LvDrv := MkLv(Self, P, [_('Card mạng'), _('Phần cứng'), _('Hãng driver'), _('Phiên bản'), _('Ngày'), _('Tình trạng')],
    [150, 280, 140, 130, 100, 200]);
  LvDrv.OnSelectItem := @DrvSelect;
end;

{ ---------- THostPanel: dữ liệu & đồng hồ ---------- }

procedure THostPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

function THostPanel.Busy: Boolean;
begin
  Result := (FDoc <> nil) or (FAdmin <> nil);
end;

function THostPanel.OnPage(P: TPanel): Boolean;
begin
  if (P = PgNic) or (P = PgProf) or (P = PgDrv) then
    Result := (Nav.ActivePage = PgNicTop) and (NicNav.ActivePage = P)
  else if (P = PgPwPlans) or (P = PgPwCheck) or (P = PgPwWake) then
    Result := (Nav.ActivePage = PgPowerTop) and (PowerNav.ActivePage = P)
  else if (P = PgActApps) or (P = PgFlow) or (P = PgListen) or (P = PgUsage) then
    Result := (Nav.ActivePage = PgActTop) and (ActNav.ActivePage = P)
  else if (P = PgWifi) or (P = PgWifiProf) then
    Result := (Nav.ActivePage = PgWifiTop) and (WifiNav.ActivePage = P)
  else
    Result := Nav.ActivePage = P;
end;

function THostPanel.IsWifiPage: Boolean;
begin
  Result := OnPage(PgWifi);
end;

function THostPanel.IsWifiProfPage: Boolean;
begin
  Result := OnPage(PgWifiProf);
end;

{ I giữ số trang cũ (TNK_HOSTPAGE, --page, Tra cứu): 0 Tổng quan · 1 Card mạng · 2 Hoạt động mạng › Ứng dụng · 3 Chia sẻ ·
  4 Cấu hình IP · 5 Driver · 6 Wi-Fi xung quanh · 7 Wi-Fi đã lưu · 8 Hoạt động mạng › Kết nối · 9 › Cổng đang nghe ·
  10 › Mức dùng dữ liệu · 11 Nguồn & đánh thức › Hẹn giờ · 12 › Kiểm tra & Wake-on-LAN · 13 › Ai đánh thức máy? }
procedure THostPanel.ShowPage(I: Integer);
begin
  case I of
    0: Nav.ActivePage := PgDiag;
    1, 4, 5:
      begin
        Nav.ActivePage := PgNicTop;
        case I of
          4: NicNav.ActivePage := PgProf;
          5: NicNav.ActivePage := PgDrv;
        else
          NicNav.ActivePage := PgNic;
        end;
      end;
    2, 8, 9, 10:
      begin
        Nav.ActivePage := PgActTop;
        case I of
          8: ActNav.ActivePage := PgFlow;
          9: ActNav.ActivePage := PgListen;
          10: ActNav.ActivePage := PgUsage;
        else
          ActNav.ActivePage := PgActApps;
        end;
      end;
    3: Nav.ActivePage := PgShare;
    11, 12, 13:
      begin
        Nav.ActivePage := PgPowerTop;
        case I of
          12: PowerNav.ActivePage := PgPwCheck;
          13: PowerNav.ActivePage := PgPwWake;
        else
          PowerNav.ActivePage := PgPwPlans;
        end;
      end;
    6, 7:
      begin
        Nav.ActivePage := PgWifiTop;
        if I = 7 then
          WifiNav.ActivePage := PgWifiProf
        else
          WifiNav.ActivePage := PgWifi;
      end;
  end;
end;

procedure THostPanel.RefreshHost;
begin
  if Demo then
  begin
    SetHost(DemoHost);
    Exit;
  end;
  if FHostTask <> nil then
    Exit;
  FHostTask := THostTask.Create;
  Say(_('Đang đọc thông tin mạng của máy…'));
end;

procedure THostPanel.RefreshClick(Sender: TObject);
begin
  RefreshHost;
end;

procedure THostPanel.SetHost(H: THostInfo);
begin
  if H = nil then
    Exit;
  FHost.Free;
  FHost := H;
  FillAll;
  if FPwLoaded and (FPwRead = nil) then
    PwCheck.SetInfo(FPwInfo, FHost);
end;

procedure THostPanel.FillAll;
begin
  FillNic;
  FillShare;
  FillProf;
  FillDrv;
  FillConns;
  PbPath.Invalidate;
end;

procedure THostPanel.StartDiagnose;
begin
  if FDoc <> nil then
    Exit;
  if Demo then
  begin
    FRes := DemoDoctor;
    FHasRes := True;
    if FHost = nil then
      SetHost(DemoHost);
    FillSteps;
    Exit;
  end;
  AuditLog('doctor', IfThen(XOnline.Checked, 'online', 'offline'));  {noi18n}
  FDoc := TDoctorJob.Create(nil, XOnline.Checked);
  FRes := NewDocResult;
  FRes.Running := True;
  FHasRes := True;
  BtnDiag.Caption := _('Dừng');
  BtnDiag.Icon := 'square';
  BtnDiag.Kind := bkWarn;
  BtnFix.Visible := False;
  MStep.Clear;
  FillSteps;
  Say(_('Đang chẩn đoán mạng…'));
end;

procedure THostPanel.DiagClick(Sender: TObject);
begin
  if FDoc <> nil then
    FDoc.Stop := True
  else
    StartDiagnose;
end;

procedure THostPanel.Tick;
var
  h: THostInfo;
begin
  if (WifiPanel <> nil) and OnPage(PgWifi) and IsVisible then
  begin
    WifiPanel.OnStatus := OnStatus;
    WifiPanel.EnsureScanned;
  end;
  if (WifiProfPanel <> nil) and OnPage(PgWifiProf) and IsVisible then
  begin
    WifiProfPanel.OnStatus := OnStatus;
    WifiProfPanel.EnsureLoaded;
  end;
  if (FHostTask <> nil) and FHostTask.Done then
  begin
    FHostTask.WaitFor;
    h := FHostTask.Host;
    FreeAndNil(FHostTask);
    SetHost(h);
    Say(_('Đã đọc thông tin mạng của máy.'));
  end;
  if FDoc <> nil then
  begin
    FRes := FDoc.Snapshot;
    FillSteps;
    if not FRes.Running then
    begin
      FDoc.WaitFor;
      h := FDoc.TakeHost;
      FreeAndNil(FDoc);
      SetHost(h);
      BtnDiag.Caption := _('Chẩn đoán mạng');
      BtnDiag.Icon := 'stethoscope';
      BtnDiag.Kind := bkPrimary;
      FillSteps;
      Say(FRes.Verdict);
    end;
  end;
  if (FAdmin <> nil) and not FInModal then
  begin
    if (FAdmin.Phase = apApplied) and (FAdmin.Action.ConfirmSecs > 0) and not FConfirmShown then
    begin
      FConfirmShown := True;
      FInModal := True;
      try
        ShowKeepDialog(Self, FAdmin);
      finally
        FInModal := False;
      end;
    end
    else if FAdmin.Phase = apDone then
      AdminDone;
  end;
  Inc(FTicks);
  if FTicks mod 3 = 0 then
  begin
    PollRates;
    NetActTick;
  end;
  if (FTicks mod 10 = 0) and XAuto.Checked and OnPage(PgFlow) and IsVisible then
    FillConns;
end;

{ ---------- chẩn đoán ---------- }

function Worst(A, B: TDocStatus): TDocStatus;
const
  RANK: array[TDocStatus] of Integer = (0, 1, 2, 3, 4, 5, 0);
begin
  if RANK[B] > RANK[A] then
    Result := B
  else
    Result := A;
end;

procedure THostPanel.FillSteps;
var
  i, sel: Integer;
  it: TListItem;
  st: TDocStep;
begin
  sel := -1;
  if LvSteps.Selected <> nil then
    sel := LvSteps.Selected.Index;
  LvSteps.Items.BeginUpdate;
  try
    LvSteps.Items.Clear;
    for i := 0 to 6 do
    begin
      st := FRes.Steps[i];
      it := LvSteps.Items.Add;
      it.Caption := IntToStr(i + 1) + '. ' + st.Title;
      it.SubItems.Add(st.Layer);
      if FHasRes then
        it.SubItems.Add(DocStatusText(st.Status))
      else
        it.SubItems.Add('');
      it.SubItems.Add(st.Summary);
    end;
  finally
    LvSteps.Items.EndUpdate;
  end;
  if FHasRes and not FRes.Running then
  begin
    LblVerdict.Caption := FRes.Verdict;
    LblVerdict.Font.Color := StatusColor(FRes.VerdictStatus);
    if sel < 0 then
      for i := 0 to 6 do
        if FRes.Steps[i].Status in [dsFail, dsWarn] then
        begin
          sel := i;
          Break;
        end;
  end
  else if FHasRes then
  begin
    LblVerdict.Caption := _('Đang kiểm tra…');
    LblVerdict.Font.Color := ClrPrimary;
  end;
  if (sel >= 0) and (sel < LvSteps.Items.Count) then
  begin
    LvSteps.Items[sel].Selected := True;
    StepSelect(LvSteps, LvSteps.Items[sel], True);
  end;
  PbPath.Invalidate;
end;

procedure THostPanel.StepDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  if SubItem = 2 then
  begin
    Sender.Canvas.Font.Color := StatusColor(FRes.Steps[Item.Index].Status);
    Sender.Canvas.Font.Style := [fsBold];
  end
  else
  begin
    Sender.Canvas.Font.Color := ClrInk;
    Sender.Canvas.Font.Style := [];
  end;
end;

procedure THostPanel.StepSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  st: TDocStep;
  i: Integer;
begin
  if not Selected or (Item = nil) then
    Exit;
  st := FRes.Steps[Item.Index];
  MStep.Lines.BeginUpdate;
  try
    MStep.Clear;
    MStep.Lines.Add(st.Title + ' – ' + st.Layer);
    if st.Summary <> '' then
      MStep.Lines.Add(st.Summary);
    for i := 0 to High(st.Details) do
      MStep.Lines.Add('  • ' + st.Details[i]);
    if Length(st.Advice) > 0 then
    begin
      MStep.Lines.Add('');
      MStep.Lines.Add(_('Cách xử lý:'));
      for i := 0 to High(st.Advice) do
        MStep.Lines.Add('  → ' + st.Advice[i]);
    end;
  finally
    MStep.Lines.EndUpdate;
  end;
  BtnFix.Visible := (st.Fix <> dfNone) and not FRes.Running;
  if BtnFix.Visible then
  begin
    BtnFix.Caption := st.FixLabel;
    BtnFix.FitWidth;
    BtnFix.Tag := Item.Index;
  end;
end;

procedure THostPanel.FixClick(Sender: TObject);
var
  st: TDocStep;
  a: THostAdapter;
  c: TIpConfig;
  secs: Integer;
begin
  st := FRes.Steps[BtnFix.Tag];
  a := nil;
  if FHost <> nil then
  begin
    if st.FixArg <> '' then
      a := FHost.ByName(st.FixArg);
    if a = nil then
      a := FHost.Primary;
  end;
  case st.Fix of
    dfFlushDns: RunAct(ActFlushDns);
    dfResetStack: RunAct(ActResetStack);
    dfOpenCaptive: OpenURL('http://neverssl.com');  {noi18n}
    dfDriver:
      ShowPage(5);
    dfNicPage:
      ShowPage(1);
  else
    if a = nil then
    begin
      MessageDlg(AppName, _('Chưa đọc được thông tin card mạng – bấm Làm mới ở trang Card mạng.'), mtInformation, [mbOK], 0);
      Exit;
    end;
    case st.Fix of
      dfRenew: RunAct(ActRenew(a));
      dfProfilePrivate: RunAct(ActProfile(a, True));
      dfEnableNic: RunAct(ActEnable(a, True));
      dfRestartNic: RunAct(ActRestart(a));
      dfDnsPublic:
        begin
          c := AdapterConfig(a);
          c.DnsAuto := False;
          c.Dns := [DNS_PRESETS[0, 1], DNS_PRESETS[0, 2]];
          if ShowIpDialog(Self, a, c, secs) then
            RunAct(ActSetIp(a, c, secs));
        end;
    end;
  end;
end;

procedure THostPanel.ReportClick(Sender: TObject);
var
  sd: TSaveDialog;
  sl: TStringList;
begin
  if not FHasRes or FRes.Running then
  begin
    MessageDlg(AppName, _('Chạy CHẨN ĐOÁN MẠNG trước rồi xuất báo cáo.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  sd := TSaveDialog.Create(nil);
  try
    sd.Filter := 'HTML|*.html';  {noi18n}
    sd.DefaultExt := 'html';  {noi18n}
    sd.FileName := 'tNetKit-chan-doan-' + FormatDateTime('yyyymmdd-hhnn', Now) + '.html';  {noi18n}
    if not sd.Execute then
      Exit;
    sl := TStringList.Create;
    try
      sl.Text := ReportHtml(DoctorReport(FRes, FHost));
      sl.WriteBOM := False;
      sl.SaveToFile(sd.FileName, TEncoding.UTF8);
    finally
      sl.Free;
    end;
    Say(_('Đã lưu báo cáo: ') + sd.FileName);
    OpenDocument(sd.FileName);
  finally
    sd.Free;
  end;
end;

procedure THostPanel.CopyClick(Sender: TObject);
begin
  if FHasRes then
  begin
    Clipboard.AsText := DoctorText(FRes);
    Say(_('Đã sao chép kết quả chẩn đoán.'));
  end;
end;

{ sơ đồ đường đi: Máy này → card → router → DNS → Internet, mỗi nút tô theo kết quả bước tương ứng }
procedure THostPanel.PathPaint(Sender: TObject);
const
  N = 5;
var
  cv: TCanvas;
  st: array[0..N - 1] of TDocStatus;
  ic, cap, sub: array[0..N - 1] of string;
  i, x0, gap, cy, r, cx, tw: Integer;
  a: THostAdapter;
  ms: string;
begin
  cv := PbPath.Canvas;
  cv.Brush.Color := clWhite;
  cv.FillRect(PbPath.ClientRect);
  a := nil;
  if FHost <> nil then
    a := FHost.Primary;
  st[0] := dsOk;
  st[1] := Worst(FRes.Steps[0].Status, FRes.Steps[1].Status);
  st[2] := FRes.Steps[2].Status;
  st[3] := FRes.Steps[3].Status;
  st[4] := FRes.Steps[4].Status;
  if not FHasRes then
    st[0] := dsWait;
  ic[0] := 'laptop';
  ic[1] := 'ethernet-port';
  if (a <> nil) and (a.Kind = akWifi) then
    ic[1] := 'wifi';
  ic[2] := 'router';
  ic[3] := 'globe';
  ic[4] := 'cloud';
  cap[0] := _('Máy này');
  cap[1] := _('Card mạng');
  cap[2] := 'Router';  {noi18n}
  cap[3] := 'DNS';  {noi18n}
  cap[4] := 'Internet';  {noi18n}
  for i := 0 to N - 1 do
    sub[i] := '';
  if FHost <> nil then
    sub[0] := FHost.HostName;
  if FRes.AdapterName <> '' then
    sub[1] := FRes.AdapterName
  else if a <> nil then
    sub[1] := a.Name;
  if FRes.Gateway <> '' then
    sub[2] := FRes.Gateway
  else if (a <> nil) and a.HasGateway then
    sub[2] := a.Gateways[0];
  if (a <> nil) and (Length(a.Dns) > 0) then
    sub[3] := a.Dns[0];
  sub[4] := FRes.PublicIp;
  r := S(22);
  cy := S(36);
  x0 := S(70);
  gap := (PbPath.Width - 2 * x0) div (N - 1);
  // dây nối
  for i := 0 to N - 2 do
  begin
    if (st[i + 1] = dsFail) then
      cv.Pen.Color := ClrDanger
    else if st[i + 1] in [dsWait, dsSkip, dsRun] then
      cv.Pen.Color := ClrLine
    else
      cv.Pen.Color := StatusColor(st[i + 1]);
    cv.Pen.Width := S(3);
    if st[i + 1] = dsFail then
      cv.Pen.Style := psDash
    else
      cv.Pen.Style := psSolid;
    cv.Line(x0 + i * gap + r, cy, x0 + (i + 1) * gap - r, cy);
    // độ trễ trên dây
    ms := '';
    if (i + 1 = 2) and (FRes.Steps[2].Ms >= 0) then
      ms := FormatFloat('0', FRes.Steps[2].Ms) + ' ms'  {noi18n}
    else if (i + 1 = 3) and (FRes.Steps[3].Ms >= 0) then
      ms := FormatFloat('0', FRes.Steps[3].Ms) + ' ms'  {noi18n}
    else if (i + 1 = 4) and (FRes.Steps[4].Ms >= 0) then
      ms := FormatFloat('0', FRes.Steps[4].Ms) + ' ms';  {noi18n}
    if ms <> '' then
    begin
      cv.Font.Name := UIFontBody;
      cv.Font.Size := FS(8);
      cv.Font.Color := ClrMuted;
      cv.Font.Style := [];
      cv.Brush.Style := bsClear;
      tw := cv.TextWidth(ms);
      cv.TextOut(x0 + i * gap + gap div 2 - tw div 2, cy - S(20), ms);
      cv.Brush.Style := bsSolid;
    end;
  end;
  cv.Pen.Style := psSolid;
  cv.Pen.Width := 1;
  for i := 0 to N - 1 do
  begin
    cx := x0 + i * gap;
    if st[i] in [dsWait, dsSkip] then
      cv.Brush.Color := HexToColor('#CBD5E1')
    else
      cv.Brush.Color := StatusColor(st[i]);
    cv.Pen.Color := cv.Brush.Color;
    cv.Ellipse(cx - r, cy - r, cx + r, cy + r);
    DrawIcon(cv, ic[i], 'W', cx - S(10), cy - S(10), S(20));
    cv.Brush.Style := bsClear;
    cv.Font.Name := UIFontHead;
    cv.Font.Size := FS(9);
    cv.Font.Style := [fsBold];
    cv.Font.Color := ClrInk;
    tw := cv.TextWidth(cap[i]);
    cv.TextOut(cx - tw div 2, cy + r + S(6), cap[i]);
    if sub[i] <> '' then
    begin
      cv.Font.Name := UIFontBody;
      cv.Font.Size := FS(8);
      cv.Font.Style := [];
      cv.Font.Color := ClrMuted;
      tw := cv.TextWidth(sub[i]);
      cv.TextOut(cx - tw div 2, cy + r + S(24), sub[i]);
    end;
    cv.Brush.Style := bsSolid;
  end;
end;

{ ---------- card mạng ---------- }

function THostPanel.AdapterKey(A: THostAdapter): string;
begin
  {$IFDEF WINDOWS}
  if not Demo then
    Exit(IntToStr(A.Index));
  {$ENDIF}
  Result := A.Name;
end;

function THostPanel.RateOf(const Key: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FRates) do
    if FRates[i].Key = Key then
      Exit(i);
  SetLength(FRates, Length(FRates) + 1);
  Result := High(FRates);
  FRates[Result].Key := Key;
end;

procedure PushRate(var A: array of Double; V: Double);
var
  i: Integer;
begin
  for i := 0 to High(A) - 1 do
    A[i] := A[i + 1];
  A[High(A)] := V;
end;

procedure THostPanel.PollRates;
const
  HIST = 90;
var
  cur: TIfCounterArray;
  now_: QWord;
  dt, rx, tx: Double;
  i, j, k: Integer;
  it: TListItem;
  a: THostAdapter;
begin
  now_ := GetTickCount64;
  if Demo then
  begin
    Inc(FDemoT);
    SetLength(cur, 0);
    if FHost <> nil then
      for i := 0 to High(FHost.Adapters) do
        if FHost.Adapters[i].State = asUp then
        begin
          k := RateOf(AdapterKey(FHost.Adapters[i]));
          if Length(FRates[k].Rx) = 0 then
          begin
            SetLength(FRates[k].Rx, HIST);
            SetLength(FRates[k].Tx, HIST);
            for j := 0 to HIST - 1 do
            begin
              PushRate(FRates[k].Rx, (18 + 14 * Sin((j + i * 7) / 6) + 6 * Sin(j / 2.3)) * 1e6 / (i + 1));
              PushRate(FRates[k].Tx, (3 + 2 * Sin((j + i * 5) / 4)) * 1e6 / (i + 1));
            end;
          end;
          PushRate(FRates[k].Rx, (18 + 14 * Sin((FDemoT + HIST + i * 7) / 6) + 6 * Sin((FDemoT + HIST) / 2.3)) * 1e6 / (i + 1));
          PushRate(FRates[k].Tx, (3 + 2 * Sin((FDemoT + HIST + i * 5) / 4)) * 1e6 / (i + 1));
        end;
  end
  else
  begin
    if not ReadIfCounters(cur) then
      Exit;
    dt := (now_ - FLastCntT) / 1000;
    if (FLastCntT > 0) and (dt > 0.2) then
      for i := 0 to High(cur) do
        for j := 0 to High(FLastCnt) do
          if FLastCnt[j].Key = cur[i].Key then
          begin
            k := RateOf(cur[i].Key);
            if Length(FRates[k].Rx) = 0 then
            begin
              SetLength(FRates[k].Rx, HIST);
              SetLength(FRates[k].Tx, HIST);
            end;
            if cur[i].Rx >= FLastCnt[j].Rx then
              rx := (cur[i].Rx - FLastCnt[j].Rx) * 8 / dt
            else
              rx := 0;
            if cur[i].Tx >= FLastCnt[j].Tx then
              tx := (cur[i].Tx - FLastCnt[j].Tx) * 8 / dt
            else
              tx := 0;
            PushRate(FRates[k].Rx, rx);
            PushRate(FRates[k].Tx, tx);
            Break;
          end;
    FLastCnt := cur;
    FLastCntT := now_;
  end;
  // cột Nhận / gửi
  for i := 0 to LvNic.Items.Count - 1 do
  begin
    it := LvNic.Items[i];
    a := THostAdapter(it.Data);
    if (a = nil) or (it.SubItems.Count < 5) then
      Continue;
    k := RateOf(AdapterKey(a));
    if Length(FRates[k].Rx) > 0 then
      it.SubItems[4] := '↓ ' + RateText(FRates[k].Rx[High(FRates[k].Rx)]) + '  ↑ ' + RateText(FRates[k].Tx[High(FRates[k].Tx)]);
  end;
  if OnPage(PgNic) then
    PbRate.Invalidate;
end;

procedure THostPanel.FillNic;
var
  i, sel: Integer;
  it: TListItem;
  a, pa: THostAdapter;
  selName: string;
begin
  selName := '';
  if (LvNic.Selected <> nil) and (LvNic.Selected.Data <> nil) then
    selName := THostAdapter(LvNic.Selected.Data).Name;
  sel := -1;
  if FHost = nil then
    Exit;
  pa := FHost.Primary;
  LvNic.Items.BeginUpdate;
  try
    LvNic.Items.Clear;
    for i := 0 to High(FHost.Adapters) do
    begin
      a := FHost.Adapters[i];
      if (a.Kind = akLoopback) or a.Hidden then
        Continue;
      it := LvNic.Items.Add;
      it.Data := a;
      if a = pa then
        it.Caption := a.Name + '  ★'
      else
        it.Caption := a.Name;
      it.SubItems.Add(a.KindText);
      it.SubItems.Add(a.StateLabel);
      it.SubItems.Add(JoinS(a.Ipv4, ', '));
      if a.SpeedBps > 0 then
        it.SubItems.Add(SpeedText(a.SpeedBps))
      else
        it.SubItems.Add('');
      it.SubItems.Add('');
      if (selName <> '') and (a.Name = selName) then
        sel := it.Index
      else if (selName = '') and (a = pa) then
        sel := it.Index;
    end;
  finally
    LvNic.Items.EndUpdate;
  end;
  if (sel < 0) and (LvNic.Items.Count > 0) then
    sel := 0;
  if sel >= 0 then
    LvNic.Items[sel].Selected := True;
  FillNicDetail;
end;

procedure THostPanel.NicDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  a: THostAdapter;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrInk;
  a := THostAdapter(Item.Data);
  if (a = nil) or (SubItem <> 2) then
    Exit;
  if a.Problem > 0 then
    Sender.Canvas.Font.Color := ClrDanger
  else
    case a.State of
      asUp: Sender.Canvas.Font.Color := ClrOk;
      asDown: Sender.Canvas.Font.Color := ClrWarn;
    else
      Sender.Canvas.Font.Color := ClrMuted;
    end;
end;

function THostPanel.SelAdapter: THostAdapter;
begin
  Result := nil;
  if (LvNic.Selected <> nil) and (LvNic.Selected.Data <> nil) then
    Result := THostAdapter(LvNic.Selected.Data)
  else if FHost <> nil then
    Result := FHost.Primary;
end;

procedure THostPanel.NicSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillNicDetail;
end;

procedure THostPanel.FillNicDetail;
var
  a: THostAdapter;
  L: TStrings;
  i: Integer;

  procedure KV(const K, V: string);
  begin
    if V <> '' then
      L.Add(K + #9 + V);
  end;

var
  it: TListItem;
  k: Integer;
begin
  a := SelAdapter;
  L := TStringList.Create;
  try
    if a = nil then
      Exit;
    L.Add(a.Name + ' – ' + a.KindText);
    KV(_('Phần cứng'), a.Desc);
    KV(_('Trạng thái'), a.StateLabel + IfThen(a.StateText <> '', ' (' + a.StateText + ')', ''));
    KV('MAC', a.Mac + IfThen(a.Mac <> '', '  ' + VendorOf(a.Mac), ''));  {noi18n}
    if a.SpeedBps > 0 then
      KV(_('Tốc độ liên kết'), SpeedText(a.SpeedBps) + IfThen(a.Duplex = 1, ' · full duplex', IfThen(a.Duplex = 0, ' · half duplex', '')));  {noi18n}
    if a.Mtu > 0 then
      KV('MTU', IntToStr(a.Mtu));  {noi18n}
    L.Add('');
    if a.Dhcp = 1 then
      KV(_('Cấp địa chỉ'), 'DHCP' + IfThen(a.DhcpServer <> '', ' · ' + a.DhcpServer, ''))  {noi18n}
    else if a.Dhcp = 0 then
      KV(_('Cấp địa chỉ'), _('IP tĩnh'));
    KV(_('Hết hạn thuê'), a.LeaseExpires);
    KV('IPv4', JoinS(a.Ipv4, ', '));  {noi18n}
    for i := 0 to High(a.Ipv6) do
      KV(IfThen(i = 0, 'IPv6', ''), a.Ipv6[i]);  {noi18n}
    KV('Gateway', JoinS(a.Gateways, ', '));  {noi18n}
    KV('DNS', JoinS(a.Dns, ', '));  {noi18n}
    KV(_('Hậu tố DNS'), a.DnsSuffix);
    if a.Metric > 0 then
      KV(_('Độ ưu tiên (metric)'), IntToStr(a.Metric));
    if a.Profile <> '' then
      KV(_('Hồ sơ mạng'), a.ProfileName + ' · ' + a.Profile);
    KV(_('Kết nối'), a.Connectivity);
    if a.Kind = akWifi then
    begin
      L.Add('');
      KV('SSID', a.Ssid);  {noi18n}
      KV('BSSID', a.Bssid);  {noi18n}
      if a.Signal >= 0 then
        KV(_('Cường độ sóng'), IntToStr(a.Signal) + '%');
      if a.Channel > 0 then
        KV(_('Kênh · băng tần'), IntToStr(a.Channel) + ' · ' + WifiBand(a.Channel));
      KV(_('Chuẩn'), a.WifiStd);
      KV(_('Bảo mật'), Trim(a.WifiAuth + ' ' + a.WifiCipher));
      if a.RxMbps > 0 then
        KV(_('Tốc độ nhận / gửi'), FormatFloat('0', a.RxMbps) + ' / ' + FormatFloat('0', a.TxMbps) + ' Mbps');  {noi18n}
    end;
    L.Add('');
    KV(_('Đã nhận'), BytesText(a.RxBytes) + IfThen(a.RxErr + a.RxDrop > 0, Format(_(' · lỗi %d · bỏ %d'), [a.RxErr, a.RxDrop]), ''));
    KV(_('Đã gửi'), BytesText(a.TxBytes) + IfThen(a.TxErr + a.TxDrop > 0, Format(_(' · lỗi %d · bỏ %d'), [a.TxErr, a.TxDrop]), ''));
    if a.DrvVersion <> '' then
      KV('Driver', Trim(a.DrvProvider + ' ' + a.DrvVersion + ' (' + a.DrvDate + ')'));  {noi18n}
    if a.Problem > 0 then
    begin
      L.Add('');
      L.Add('! ' + ProblemText(a.Problem));
      L.Add('→ ' + ProblemFix(a.Problem));
    end;
    LvInfo.Items.BeginUpdate;
    try
      LvInfo.Items.Clear;
      for i := 0 to L.Count - 1 do
      begin
        it := LvInfo.Items.Add;
        k := Pos(#9, L[i]);
        if k > 0 then
        begin
          it.Caption := Copy(L[i], 1, k - 1);
          it.SubItems.Add(Copy(L[i], k + 1, MaxInt));
        end
        else
          it.Caption := L[i];
      end;
    finally
      LvInfo.Items.EndUpdate;
    end;
  finally
    L.Free;
  end;
  if a = nil then
    Exit;
  if a.State = asDisabled then
  begin
    BtnToggle.Caption := _('Bật card');
    BtnToggle.Icon := 'power';
  end
  else
  begin
    BtnToggle.Caption := _('Tắt card');
    BtnToggle.Icon := 'power';
  end;
  BtnToggle.FitWidth;
  BtnMore.Left := BtnToggle.Left + BtnToggle.Width + S(6);
  PbRate.Invalidate;
end;

{ màn hình thấp: biểu đồ lưu lượng nhỏ lại để bảng thuộc tính còn chỗ }
procedure THostPanel.NicBoxResize(Sender: TObject);
begin
  if (FRateBox <> nil) and (Sender is TControl) then
    FRateBox.Height := Max(S(90), Min(S(150), TControl(Sender).Height div 3));
end;

procedure THostPanel.RatePaint(Sender: TObject);
var
  cv: TCanvas;
  a: THostAdapter;
  k, i, n, x0, y0, w, h, px, py: Integer;
  mx: Double;
  t: string;

  procedure Plot(const V: array of Double; C: TColor);
  var
    j: Integer;
  begin
    cv.Pen.Color := C;
    cv.Pen.Width := S(2);
    for j := 0 to High(V) do
    begin
      px := x0 + Round(j * w / Max(1, High(V)));
      py := y0 + h - Round(V[j] / mx * h);
      if j = 0 then
        cv.MoveTo(px, py)
      else
        cv.LineTo(px, py);
    end;
    cv.Pen.Width := 1;
  end;

begin
  cv := PbRate.Canvas;
  cv.Brush.Color := clWhite;
  cv.FillRect(PbRate.ClientRect);
  a := SelAdapter;
  x0 := S(10);
  y0 := S(28);
  w := PbRate.Width - S(20);
  h := PbRate.Height - y0 - S(10);
  cv.Font.Name := UIFontBody;
  cv.Font.Size := FS(8);
  cv.Font.Color := ClrMuted;
  cv.Brush.Style := bsClear;
  if a = nil then
    Exit;
  k := RateOf(AdapterKey(a));
  n := Length(FRates[k].Rx);
  if n = 0 then
  begin
    cv.TextOut(x0, S(6), _('Lưu lượng: đang đo…'));
    Exit;
  end;
  mx := 1e5;
  for i := 0 to n - 1 do
    mx := Max(mx, Max(FRates[k].Rx[i], FRates[k].Tx[i]));
  mx := mx * 1.15;
  cv.Pen.Color := ClrLine;
  for i := 0 to 3 do
    cv.Line(x0, y0 + i * h div 3, x0 + w, y0 + i * h div 3);
  Plot(FRates[k].Rx, ClrPrimary);
  Plot(FRates[k].Tx, ClrWarn);
  t := Format(_('Lưu lượng %s (%d giây)'), [a.Name, n]);
  cv.Font.Color := ClrInk;
  cv.TextOut(x0, S(6), t);
  i := x0 + cv.TextWidth(t) + S(14);
  cv.Font.Color := ClrPrimary;
  t := '↓ ' + RateText(FRates[k].Rx[n - 1]);
  cv.TextOut(i, S(6), t);
  i := i + cv.TextWidth(t) + S(12);
  cv.Font.Color := ClrWarn;
  cv.TextOut(i, S(6), '↑ ' + RateText(FRates[k].Tx[n - 1]));
  cv.Font.Color := ClrMuted;
  t := RateText(mx);
  cv.TextOut(x0 + w - cv.TextWidth(t), y0 - S(14), t);
  cv.Brush.Style := bsSolid;
end;

procedure THostPanel.IpClick(Sender: TObject);
var
  a: THostAdapter;
  c: TIpConfig;
  secs: Integer;
begin
  a := SelAdapter;
  if a = nil then
    Exit;
  c := AdapterConfig(a);
  if ShowIpDialog(Self, a, c, secs) then
    RunAct(ActSetIp(a, c, secs));
end;

procedure THostPanel.ToggleClick(Sender: TObject);
var
  a: THostAdapter;
begin
  a := SelAdapter;
  if a = nil then
    Exit;
  if a.State = asDisabled then
    RunAct(ActEnable(a, True))
  else
  begin
    if (FHost <> nil) and (a = FHost.Primary) and
      (MessageDlg(AppName, Format(_('"%s" là card đang ra Internet – tắt sẽ mất mạng (cả điều khiển từ xa nếu đang dùng). Vẫn tắt?'), [a.Name]),
      mtWarning, [mbYes, mbNo], 0) <> mrYes) then
      Exit;
    RunAct(ActEnable(a, False));
  end;
end;

procedure THostPanel.MoreClick(Sender: TObject);
var
  p: TPoint;
begin
  p := BtnMore.ClientToScreen(Point(0, BtnMore.Height));
  MoreMenu.PopUp(p.X, p.Y);
end;

procedure THostPanel.MoreRestart(Sender: TObject);
begin
  if SelAdapter <> nil then
    RunAct(ActRestart(SelAdapter));
end;

procedure THostPanel.MoreRenew(Sender: TObject);
begin
  if SelAdapter <> nil then
    RunAct(ActRenew(SelAdapter));
end;

procedure THostPanel.MoreFlush(Sender: TObject);
begin
  RunAct(ActFlushDns);
end;

procedure THostPanel.MoreProfile(Sender: TObject);
var
  a: THostAdapter;
begin
  a := SelAdapter;
  if a = nil then
    Exit;
  RunAct(ActProfile(a, not SameText(a.Profile, 'Private')));  {noi18n}
end;

procedure THostPanel.MoreAdv(Sender: TObject);
var
  a: THostAdapter;
  kw, rv, disp: string;
begin
  a := SelAdapter;
  if (a <> nil) and ShowAdvDialog(Self, a, kw, rv, disp) then
    RunAct(ActAdvSet(a, kw, rv, disp));
end;

procedure THostPanel.MoreReset(Sender: TObject);
begin
  RunAct(ActResetStack);
end;

procedure THostPanel.MoreCopy(Sender: TObject);
var
  t: string;
  i: Integer;
begin
  t := '';
  for i := 0 to LvInfo.Items.Count - 1 do
  begin
    t := t + LvInfo.Items[i].Caption;
    if LvInfo.Items[i].SubItems.Count > 0 then
      t := t + ': ' + LvInfo.Items[i].SubItems[0];
    t := t + LineEnding;
  end;
  Clipboard.AsText := t;
  Say(_('Đã sao chép thông tin card.'));
end;

{ ---------- luồng mạng ---------- }

function IsLan6(const A: string): Boolean;
var
  l: string;
begin
  l := LowerCase(A);
  Result := StartsStr('fe8', l) or StartsStr('fe9', l) or StartsStr('fea', l) or StartsStr('feb', l) or
    StartsStr('fc', l) or StartsStr('fd', l);
end;

function DirText(const R: TConnRow): string;
begin
  if R.State = 'LISTEN' then  {noi18n}
    Result := _('Đang lắng nghe')
  else if R.V6 then
  begin
    if (R.RemotePort = 0) or (R.RemoteAddr = '::') then  {noi18n}
      Result := _('Đang mở (UDP)')
    else if R.RemoteAddr = '::1' then  {noi18n}
      Result := _('Trong máy')
    else if IsLan6(R.RemoteAddr) then
      Result := _('Mạng nội bộ')
    else
      Result := 'Internet';  {noi18n}
  end
  else if (R.RemoteIp = 0) or (R.RemotePort = 0) then
    Result := _('Đang mở (UDP)')
  else if (R.RemoteIp shr 24) = 127 then
    Result := _('Trong máy')
  else if IsPrivateIp(R.RemoteIp) then
    Result := _('Mạng nội bộ')
  else
    Result := 'Internet';  {noi18n}
end;

procedure THostPanel.FillConns;
var
  i, est, lis: Integer;
  it: TListItem;
  procs: TStringList;
  a: THostAdapter;
  k: Integer;
  t: string;
begin
  if Demo then
    FConns := DemoConnections
  else if not ListConnections(FConns) then
    FConns := nil;
  FConnT := GetTickCount64;
  est := 0;
  lis := 0;
  procs := TStringList.Create;
  procs.Sorted := True;
  procs.Duplicates := dupIgnore;
  LvConn.Items.BeginUpdate;
  try
    LvConn.Items.Clear;
    for i := 0 to High(FConns) do
    begin
      if (FConns[i].Proto = 'TCP') and (FConns[i].State <> 'ESTABLISHED') and (FConns[i].State <> 'LISTEN') then  {noi18n}
        Continue;
      if FConns[i].State = 'LISTEN' then  {noi18n}
        Inc(lis)
      else if FConns[i].Proto = 'TCP' then  {noi18n}
        Inc(est);
      if FConns[i].Process <> '' then
        procs.Add(FConns[i].Process);
      it := LvConn.Items.Add;
      it.Caption := FConns[i].Proto;
      it.SubItems.Add(Trim(FConns[i].Process + IfThen(FConns[i].Pid > 0, ' (' + IntToStr(FConns[i].Pid) + ')', '')));
      it.SubItems.Add(AddrPort(FConns[i].LocalAddr, FConns[i].LocalPort, FConns[i].V6));
      if FConns[i].RemotePort > 0 then
        it.SubItems.Add(AddrPort(FConns[i].RemoteAddr, FConns[i].RemotePort, FConns[i].V6))
      else
        it.SubItems.Add('*');
      it.SubItems.Add(FConns[i].State);
      it.SubItems.Add(DirText(FConns[i]));
      it.SubItems.Add(NaConnBytesText(FConns[i]));
    end;
  finally
    LvConn.Items.EndUpdate;
  end;
  t := Format(_('%d kết nối TCP đang mở · %d cổng đang lắng nghe · %d tiến trình'), [est, lis, procs.Count]);
  procs.Free;
  if FHost <> nil then
  begin
    a := FHost.Primary;
    if a <> nil then
    begin
      k := RateOf(AdapterKey(a));
      if Length(FRates[k].Rx) > 0 then
        t := t + Format(_(' · %s: ↓ %s ↑ %s'), [a.Name, RateText(FRates[k].Rx[High(FRates[k].Rx)]),
          RateText(FRates[k].Tx[High(FRates[k].Tx)])]);
    end;
  end;
  LblFlow.Caption := t;
  PbFlow.Invalidate;
end;

procedure THostPanel.ConnRefreshClick(Sender: TObject);
begin
  FillConns;
end;

type
  TFlowNode = record
    Name: string;
    N: Integer;
    Y, H: Integer;
    Used: Integer;    // phần dải đã vẽ (từ trên xuống)
  end;

{ sơ đồ dòng chảy (Sankey): tiến trình (trái) → đích (phải); độ dày dải = số kết nối }
procedure THostPanel.FlowPaint(Sender: TObject);
const
  MAXN = 7;
  PAL: array[0..7] of string = ('#2563EB', '#16A34A', '#D97706', '#9333EA', '#0891B2', '#DC2626', '#4F46E5', '#64748B');  {noi18n}
var
  cv: TCanvas;
  L, R: array of TFlowNode;
  links: array of array of Integer;
  i, j, total, li, ri, xl, xr, bw, avail, gapY, y, hh, tw, k: Integer;
  dst, pname: string;
  pts: array of TPoint;
  c: TColor;

  function FindOrAdd(var A: array of TFlowNode; var Cnt: Integer; const Nm: string): Integer;
  var
    q: Integer;
  begin
    for q := 0 to Cnt - 1 do
      if A[q].Name = Nm then
        Exit(q);
    A[Cnt].Name := Nm;
    A[Cnt].N := 0;
    Result := Cnt;
    Inc(Cnt);
  end;

  procedure SortNodes(var A: array of TFlowNode; Cnt: Integer);
  var
    p, q: Integer;
    tmp: TFlowNode;
  begin
    for p := 0 to Cnt - 2 do
      for q := p + 1 to Cnt - 1 do
        if A[q].N > A[p].N then
        begin
          tmp := A[p];
          A[p] := A[q];
          A[q] := tmp;
        end;
  end;

  function DestOf(const Row: TConnRow): string;
  begin
    if Row.V6 then
    begin
      if Row.RemoteAddr = '::1' then  {noi18n}
        Result := _('Trong máy (127.0.0.1)')
      else if IsLan6(Row.RemoteAddr) then
        Result := Row.RemoteAddr + '  (LAN)'  {noi18n}
      else
        Result := AddrPort(Row.RemoteAddr, Row.RemotePort, True);
    end
    else if (Row.RemoteIp shr 24) = 127 then
      Result := _('Trong máy (127.0.0.1)')
    else if IsPrivateIp(Row.RemoteIp) then
      Result := IpToStr(Row.RemoteIp) + '  (LAN)'  {noi18n}
    else
      Result := IpToStr(Row.RemoteIp) + ':' + IntToStr(Row.RemotePort);
  end;

  function Bez(T: Double; A, B, C_, D: Double): Double;
  begin
    Result := Power(1 - T, 3) * A + 3 * Sqr(1 - T) * T * B + 3 * (1 - T) * Sqr(T) * C_ + Power(T, 3) * D;
  end;

var
  allL, allR: array of TFlowNode;
  nL, nR, s_, si: Integer;
  y1a, y1b, y2a, y2b: Integer;
begin
  cv := PbFlow.Canvas;
  cv.Brush.Color := clWhite;
  cv.FillRect(PbFlow.ClientRect);
  cv.Font.Name := UIFontBody;
  cv.Font.Size := FS(8);
  // gom kết nối đang hoạt động (TCP ESTABLISHED có đích)
  SetLength(allL, Length(FConns) + 1);
  SetLength(allR, Length(FConns) + 1);
  nL := 0;
  nR := 0;
  total := 0;
  for i := 0 to High(FConns) do
    if (FConns[i].Proto = 'TCP') and (FConns[i].State = 'ESTABLISHED') and (FConns[i].RemotePort > 0) then  {noi18n}
    begin
      pname := FConns[i].Process;
      if pname = '' then
        pname := _('(không rõ)');
      Inc(allL[FindOrAdd(allL, nL, pname)].N);
      Inc(allR[FindOrAdd(allR, nR, DestOf(FConns[i]))].N);
      Inc(total);
    end;
  if total = 0 then
  begin
    cv.Font.Color := ClrMuted;
    cv.TextOut(S(16), S(16), _('Chưa có kết nối TCP nào đang mở (hoặc chưa đọc được – bấm Làm mới).'));
    Exit;
  end;
  SortNodes(allL, nL);
  SortNodes(allR, nR);
  // giữ MAXN nút lớn nhất mỗi bên + "Khác"
  SetLength(L, Min(nL, MAXN) + 1);
  SetLength(R, Min(nR, MAXN) + 1);
  for i := 0 to Min(nL, MAXN) - 1 do
    L[i] := allL[i];
  for i := 0 to Min(nR, MAXN) - 1 do
    R[i] := allR[i];
  li := Min(nL, MAXN);
  ri := Min(nR, MAXN);
  L[li].Name := Format(_('Khác (%d)'), [nL - li]);
  L[li].N := 0;
  for i := li to nL - 1 do
    Inc(L[li].N, allL[i].N);
  R[ri].Name := Format(_('Khác (%d)'), [nR - ri]);
  R[ri].N := 0;
  for i := ri to nR - 1 do
    Inc(R[ri].N, allR[i].N);
  if L[li].N = 0 then
    SetLength(L, li)
  else
    Inc(li);
  if R[ri].N = 0 then
    SetLength(R, ri)
  else
    Inc(ri);
  // ma trận liên kết
  SetLength(links, li, ri);
  for i := 0 to High(FConns) do
    if (FConns[i].Proto = 'TCP') and (FConns[i].State = 'ESTABLISHED') and (FConns[i].RemotePort > 0) then  {noi18n}
    begin
      pname := FConns[i].Process;
      if pname = '' then
        pname := _('(không rõ)');
      dst := DestOf(FConns[i]);
      s_ := li - 1;
      for j := 0 to li - 1 do
        if L[j].Name = pname then
        begin
          s_ := j;
          Break;
        end;
      si := ri - 1;
      for j := 0 to ri - 1 do
        if R[j].Name = dst then
        begin
          si := j;
          Break;
        end;
      Inc(links[s_][si]);
    end;
  // bố cục
  bw := S(12);
  xl := S(200);
  xr := PbFlow.Width - S(250);
  gapY := S(6);
  avail := PbFlow.Height - S(36) - gapY * (Max(li, ri) - 1);
  y := S(10);
  for i := 0 to li - 1 do
  begin
    L[i].H := Max(S(3), Round(L[i].N / total * avail));
    L[i].Y := y;
    L[i].Used := 0;
    Inc(y, L[i].H + gapY);
  end;
  y := S(10);
  for i := 0 to ri - 1 do
  begin
    R[i].H := Max(S(3), Round(R[i].N / total * avail));
    R[i].Y := y;
    R[i].Used := 0;
    Inc(y, R[i].H + gapY);
  end;
  // dải
  SetLength(pts, 42);
  for i := 0 to li - 1 do
  begin
    c := HexToColor(PAL[i mod Length(PAL)]);
    // màu nhạt (pha trắng 65%)
    c := RGBToColor(Red(c) + (255 - Red(c)) * 65 div 100, Green(c) + (255 - Green(c)) * 65 div 100,
      Blue(c) + (255 - Blue(c)) * 65 div 100);
    for j := 0 to ri - 1 do
    begin
      if links[i][j] = 0 then
        Continue;
      hh := Max(1, Round(links[i][j] / L[i].N * L[i].H));
      y1a := L[i].Y + L[i].Used;
      y1b := y1a + hh;
      Inc(L[i].Used, hh);
      hh := Max(1, Round(links[i][j] / R[j].N * R[j].H));
      y2a := R[j].Y + R[j].Used;
      y2b := y2a + hh;
      Inc(R[j].Used, hh);
      for k := 0 to 20 do
      begin
        pts[k].X := Round(Bez(k / 20, xl + bw, (xl + xr) / 2, (xl + xr) / 2, xr));
        pts[k].Y := Round(Bez(k / 20, y1a, y1a, y2a, y2a));
        pts[41 - k].X := pts[k].X;
        pts[41 - k].Y := Round(Bez(k / 20, y1b, y1b, y2b, y2b));
      end;
      cv.Brush.Color := c;
      cv.Pen.Color := c;
      cv.Polygon(pts);
    end;
  end;
  // cột nút + nhãn
  cv.Brush.Style := bsSolid;
  for i := 0 to li - 1 do
  begin
    cv.Brush.Color := HexToColor(PAL[i mod Length(PAL)]);
    cv.Pen.Color := cv.Brush.Color;
    cv.Rectangle(xl, L[i].Y, xl + bw, L[i].Y + L[i].H);
    cv.Brush.Style := bsClear;
    cv.Font.Color := ClrInk;
    dst := L[i].Name + '  ' + IntToStr(L[i].N);
    tw := cv.TextWidth(dst);
    cv.TextOut(xl - S(8) - tw, L[i].Y + L[i].H div 2 - cv.TextHeight('Ag') div 2, dst);  {noi18n}
    cv.Brush.Style := bsSolid;
  end;
  for i := 0 to ri - 1 do
  begin
    cv.Brush.Color := ClrNavy2;
    cv.Pen.Color := cv.Brush.Color;
    cv.Rectangle(xr, R[i].Y, xr + bw, R[i].Y + R[i].H);
    cv.Brush.Style := bsClear;
    cv.Font.Color := ClrInk;
    dst := R[i].Name + '  ' + IntToStr(R[i].N);
    cv.TextOut(xr + bw + S(8), R[i].Y + R[i].H div 2 - cv.TextHeight('Ag') div 2, dst);  {noi18n}
    cv.Brush.Style := bsSolid;
  end;
  cv.Font.Color := ClrMuted;
  cv.Brush.Style := bsClear;
  cv.TextOut(S(8), PbFlow.Height - S(16), _('Độ dày dải = số kết nối (băng thông từng ứng dụng: trang Ứng dụng)'));
  cv.Brush.Style := bsSolid;
end;

{ ---------- chia sẻ ---------- }

function OnOff(const V: string): string;
begin
  if V = 'on' then  {noi18n}
    Result := _('bật')
  else if V = 'off' then  {noi18n}
    Result := _('tắt')
  else if V = 'partial' then  {noi18n}
    Result := _('bật một phần')
  else
    Result := '–';
end;

function TrueFalse(const V: string): string;
begin
  if SameText(V, 'True') then  {noi18n}
    Result := _('bật')
  else if SameText(V, 'False') then  {noi18n}
    Result := _('tắt')
  else
    Result := _('không rõ');
end;

procedure THostPanel.FillShare;
const
  PROFS: array[0..2] of string = ('Domain', 'Private', 'Public');  {noi18n}
var
  i, warnN: Integer;
  it: TListItem;
  L: TStrings;
begin
  LvShare.Items.BeginUpdate;
  try
    LvShare.Items.Clear;
    if FHost <> nil then
      for i := 0 to High(FHost.Shares) do
      begin
        it := LvShare.Items.Add;
        it.Caption := FHost.Shares[i].Name;
        it.SubItems.Add(FHost.Shares[i].Path);
        it.SubItems.Add(FHost.Shares[i].Access);
        if FHost.Shares[i].Special then
          it.SubItems.Add(_('Chia sẻ quản trị (mặc định của Windows)') + IfThen(FHost.Shares[i].Desc <> '', ' – ' + FHost.Shares[i].Desc, ''))
        else
          it.SubItems.Add(FHost.Shares[i].Desc);
      end;
  finally
    LvShare.Items.EndUpdate;
  end;
  MShare.Lines.BeginUpdate;
  try
    MShare.Clear;
    if FHost = nil then
      Exit;
    L := MShare.Lines;
    warnN := 0;
    for i := 0 to High(FHost.Shares) do
      if not FHost.Shares[i].Special and (Pos('everyone', LowerCase(FHost.Shares[i].Access)) > 0) and
        (Pos('full', LowerCase(FHost.Shares[i].Access)) > 0) then
      begin
        Inc(warnN);
        L.Add(Format(_('! "%s" cho Everyone toàn quyền (Full) – ai trong mạng cũng sửa / xóa được. Nên giới hạn theo nhóm người dùng, quyền Change hoặc Read.'),
          [FHost.Shares[i].Name]));
      end;
    if warnN > 0 then
      L.Add('');
    L.Add(_('Ổ mạng đã ánh xạ:'));
    if Length(FHost.Mapped) = 0 then
      L.Add('  –');
    for i := 0 to High(FHost.Mapped) do
      L.Add('  ' + FHost.Mapped[i].Local + '  ' + FHost.Mapped[i].Remote + '  (' + FHost.Mapped[i].Status + ')');
    L.Add('');
    L.Add(_('Máy chủ SMB của máy này:'));
    L.Add('  SMBv1 (' + _('giao thức cũ, nên tắt') + '): ' + TrueFalse(FHost.Smb1));  {noi18n}
    L.Add('  ' + _('Ký số SMB (SMB signing)') + ': ' + TrueFalse(FHost.SmbSign));
    L.Add('  ' + _('Mã hóa SMB') + ': ' + TrueFalse(FHost.SmbEncrypt));
    L.Add('');
    L.Add(_('Theo hồ sơ mạng (Tên miền · Riêng tư · Công cộng):'));
    for i := 0 to High(PROFS) do
      L.Add(Format('  %-8s  %s: %-12s %s: %s', [PROFS[i], _('Tìm thiết bị'), OnOff(FHost.Discovery.Values[PROFS[i]]),  {noi18n}
        _('Chia sẻ tệp & máy in'), OnOff(FHost.FileSharing.Values[PROFS[i]])]));
  finally
    MShare.Lines.EndUpdate;
  end;
end;

procedure THostPanel.DiscoveryClick(Sender: TObject);
begin
  RunAct(ActDiscovery(True));
end;

procedure THostPanel.SessionsClick(Sender: TObject);
var
  drv: string;
begin
  { tệp đang mở / phiên SMB thuộc phạm vi tFolderAudit (Ổ đĩa & chia sẻ) – tNetKit chỉ giữ phần cấu hình mạng của chia sẻ }
  {$IFDEF WINDOWS}
  drv := GetEnvironmentVariable('SystemDrive') + '\';   {noi18n}
  {$ELSE}
  drv := '/';   {noi18n}
  {$ENDIF}
  TfaOpen(drv, 'volume');   {noi18n}
end;

{ ---------- hồ sơ mạng ---------- }

procedure THostPanel.FillProf;
var
  i: Integer;
  it: TListItem;
begin
  if Demo then
  begin
    if Length(FProfiles) = 0 then
    begin
      SetLength(FProfiles, 3);
      FProfiles[0].Name := _('Công ty (IP tĩnh)');
      FProfiles[0].Cfg.Ip := '192.168.1.25';  {noi18n}
      FProfiles[0].Cfg.Prefix := 24;
      FProfiles[0].Cfg.Gateway := '192.168.1.1';  {noi18n}
      FProfiles[0].Cfg.Dns := ['192.168.1.5', '1.1.1.1'];  {noi18n}
      FProfiles[1].Name := _('Nhà / quán cà phê (DHCP)');
      FProfiles[1].Cfg.Dhcp := True;
      FProfiles[1].Cfg.DnsAuto := True;
      FProfiles[2].Name := _('Cấu hình camera mới (192.168.0.x)');
      FProfiles[2].Cfg.Ip := '192.168.0.200';  {noi18n}
      FProfiles[2].Cfg.Prefix := 24;
      FProfiles[2].Cfg.Dns := ['1.1.1.1'];  {noi18n}
    end;
  end
  else
    LoadProfiles(FProfiles);
  LvProf.Items.BeginUpdate;
  try
    LvProf.Items.Clear;
    for i := 0 to High(FProfiles) do
    begin
      it := LvProf.Items.Add;
      it.Caption := FProfiles[i].Name;
      it.SubItems.Add(ProfileText(FProfiles[i].Cfg));
    end;
  finally
    LvProf.Items.EndUpdate;
  end;
end;

procedure THostPanel.ProfSaveClick(Sender: TObject);
var
  a: THostAdapter;
  nm: string;
begin
  a := SelAdapter;
  if a = nil then
    Exit;
  nm := a.Name + ' – ' + FormatDateTime('dd"/"mm"/"yyyy', Now);
  if not InputQuery(AppName, Format(_('Tên hồ sơ cho cấu hình hiện tại của "%s":'), [a.Name]), nm) or (Trim(nm) = '') then
    Exit;
  SetLength(FProfiles, Length(FProfiles) + 1);
  FProfiles[High(FProfiles)].Name := Trim(nm);
  FProfiles[High(FProfiles)].Cfg := AdapterConfig(a);
  if not Demo then
    SaveProfiles(FProfiles);
  FillProf;
end;

procedure THostPanel.ProfApplyClick(Sender: TObject);
var
  a: THostAdapter;
  i: Integer;
begin
  if LvProf.Selected = nil then
  begin
    MessageDlg(AppName, _('Chọn một hồ sơ trong danh sách.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  i := LvProf.Selected.Index;
  a := SelAdapter;
  if a = nil then
    Exit;
  RunAct(ActSetIp(a, FProfiles[i].Cfg, 60));
end;

procedure THostPanel.ProfDelClick(Sender: TObject);
var
  i, j: Integer;
begin
  if LvProf.Selected = nil then
    Exit;
  i := LvProf.Selected.Index;
  if MessageDlg(AppName, Format(_('Xóa hồ sơ "%s"?'), [FProfiles[i].Name]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  for j := i to High(FProfiles) - 1 do
    FProfiles[j] := FProfiles[j + 1];
  SetLength(FProfiles, Length(FProfiles) - 1);
  if not Demo then
    SaveProfiles(FProfiles);
  FillProf;
end;

{ ---------- driver ---------- }

procedure THostPanel.FillDrv;
var
  i: Integer;
  it: TListItem;
  a: THostAdapter;
begin
  LvDrv.Items.BeginUpdate;
  try
    LvDrv.Items.Clear;
    if FHost <> nil then
      for i := 0 to High(FHost.Adapters) do
      begin
        a := FHost.Adapters[i];
        if (a.Kind = akLoopback) or a.Hidden then
          Continue;
        it := LvDrv.Items.Add;
        it.Data := a;
        it.Caption := a.Name;
        it.SubItems.Add(a.Desc);
        it.SubItems.Add(a.DrvProvider);
        it.SubItems.Add(a.DrvVersion);
        it.SubItems.Add(a.DrvDate);
        if a.Problem > 0 then
          it.SubItems.Add(Format(_('Lỗi mã %d'), [a.Problem]))
        else if a.Problem = 0 then
          it.SubItems.Add(_('Bình thường'))
        else
          it.SubItems.Add('–');
      end;
  finally
    LvDrv.Items.EndUpdate;
  end;
  if LvDrv.Items.Count > 0 then
    LvDrv.Items[0].Selected := True;
  FillDrvDetail;
end;

function THostPanel.DrvAdapter: THostAdapter;
begin
  Result := nil;
  if (LvDrv.Selected <> nil) and (LvDrv.Selected.Data <> nil) then
    Result := THostAdapter(LvDrv.Selected.Data);
end;

procedure THostPanel.DrvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillDrvDetail;
end;

procedure THostPanel.FillDrvDetail;
var
  a: THostAdapter;
  u: string;
begin
  MDrv.Clear;
  a := DrvAdapter;
  if a = nil then
    Exit;
  MDrv.Lines.Add(a.Name + ' – ' + a.Desc);
  if a.HwId <> '' then
    MDrv.Lines.Add(_('Mã phần cứng: ') + a.HwId);
  if a.PnpId <> '' then
    MDrv.Lines.Add(_('Mã thiết bị: ') + a.PnpId);
  if a.DrvFile <> '' then
    MDrv.Lines.Add(_('Tệp driver: ') + a.DrvFile);
  if a.Problem > 0 then
  begin
    MDrv.Lines.Add('');
    MDrv.Lines.Add('! ' + ProblemText(a.Problem));
    MDrv.Lines.Add('→ ' + ProblemFix(a.Problem));
  end;
  u := DriverVendorUrl(a.HwId, a.Desc);
  MDrv.Lines.Add('');
  if u <> '' then
    MDrv.Lines.Add(_('Trang driver của hãng: ') + u)
  else
    MDrv.Lines.Add(_('Không nhận ra hãng – tìm driver theo tên thiết bị trên trang của hãng máy tính / bo mạch chủ.'));
  MDrv.Lines.Add(_('Thứ tự nên làm: Windows Update → trang hãng máy (laptop / bo mạch chủ) → trang hãng chip mạng. Không tải driver từ trang lạ.'));
end;

procedure THostPanel.FillUpd;
var
  i: Integer;
  p: TStringArray;
  it: TListItem;
begin
  LvUpd.Items.BeginUpdate;
  try
    LvUpd.Items.Clear;
    for i := 0 to FUpd.Count - 1 do
    begin
      p := FUpd[i].Split(['|']);
      if Length(p) < 6 then
        Continue;
      it := LvUpd.Items.Add;
      it.Caption := p[5];
      it.SubItems.Add(p[2]);
      it.SubItems.Add(p[3]);
      it.SubItems.Add(p[4]);
      it.Data := Pointer(PtrInt(i));
      it.Checked := Pos('net', LowerCase(p[1])) > 0;
    end;
  finally
    LvUpd.Items.EndUpdate;
  end;
  BtnWuInstall.Enabled := LvUpd.Items.Count > 0;
end;

procedure THostPanel.VendorClick(Sender: TObject);
var
  a: THostAdapter;
  u: string;
begin
  a := DrvAdapter;
  if a = nil then
    Exit;
  u := DriverVendorUrl(a.HwId, a.Desc);
  if u = '' then
    MessageDlg(AppName, _('Không nhận ra hãng của card này. Tìm driver theo tên thiết bị trên trang của hãng máy tính / bo mạch chủ.'),
      mtInformation, [mbOK], 0)
  else
    OpenURL(u);
end;

procedure THostPanel.WuSearchClick(Sender: TObject);
begin
  if Demo then
  begin
    FUpd.Clear;
    FUpd.Add('a1b2c3d4-0000-4000-8000-000000000001|Networking|Intel|Intel(R) Ethernet Connection I219-V|2024-09-12|Intel - Net - 12.19.2.62');  {noi18n}
    FUpd.Add('a1b2c3d4-0000-4000-8000-000000000002|Networking|Realtek|Realtek USB GbE Family Controller|2024-05-20|Realtek - Net - 10.68.815.2024');  {noi18n}
    FillUpd;
    Exit;
  end;
  RunAct(ActWuSearch);
end;

procedure THostPanel.WuInstallClick(Sender: TObject);
var
  ids: TStringArray;
  i: Integer;
  p: TStringArray;
begin
  ids := nil;
  for i := 0 to LvUpd.Items.Count - 1 do
    if LvUpd.Items[i].Checked then
    begin
      p := FUpd[PtrInt(LvUpd.Items[i].Data)].Split(['|']);
      SetLength(ids, Length(ids) + 1);
      ids[High(ids)] := p[0];
    end;
  if Length(ids) = 0 then
  begin
    MessageDlg(AppName, _('Tích chọn ít nhất một driver trong danh sách.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  RunAct(ActWuInstall(ids));
end;

procedure THostPanel.RescanClick(Sender: TObject);
begin
  RunAct(ActRescan);
end;

procedure THostPanel.DevMgrClick(Sender: TObject);
begin
  {$IFDEF WINDOWS}
  OpenDocument('devmgmt.msc');  {noi18n}
  {$ELSE}
  MessageDlg(AppName, _('Device Manager chỉ có trên Windows. Linux: dùng lệnh lspci -k / lsusb và ip link.'), mtInformation, [mbOK], 0);
  {$ENDIF}
end;

{ ---------- chạy thao tác ---------- }

procedure THostPanel.RunAction(const A: TAdminAction);
begin
  RunAct(A);
end;

function THostPanel.HostOf: THostInfo;
begin
  Result := FHost;
end;

procedure THostPanel.PwRefresh(Sender: TObject);
begin
  if Demo then
  begin
    FPwInfo := DemoPowerInfo;
    PwCheck.SetInfo(FPwInfo, FHost);
    PwWake.SetInfo(FPwInfo);
    FPwLoaded := True;
    Exit;
  end;
  if FPwRead <> nil then
    Exit;
  FPwLoaded := True;
  FPwRead := TPwReadThread.Create(False);
  Say(_('Đang đọc thông tin nguồn của máy…'));
end;

procedure THostPanel.TopAppsClick(Sender: TObject);
begin
  ShowPage(2);
end;

procedure THostPanel.NetActTick;
var
  sn: TNaSnapshot;
  al: TAlertArray;
  st: TSettings;
  v: Integer;
  t: string;
begin
  PwPlans.OnStatus := OnStatus;
  if IsVisible and (Nav.ActivePage = PgPowerTop) and not FPwLoaded then
    PwRefresh(nil);
  if (FPwRead <> nil) and FPwRead.Done then
  begin
    FPwRead.WaitFor;
    FPwInfo := FPwRead.Info;
    FreeAndNil(FPwRead);
    PwCheck.SetInfo(FPwInfo, FHost);
    PwWake.SetInfo(FPwInfo);
    Say(_('Đã đọc thông tin nguồn.'));
  end;
  NaEnsureSampler(Demo, False);
  AppsPanel.OnStatus := OnStatus;
  AppsPanel.OnRunAdmin := OnRunAdmin;
  ListenPanel.OnStatus := OnStatus;
  UsagePanel.OnStatus := OnStatus;
  if IsVisible then
  begin
    if OnPage(PgActApps) then
      AppsPanel.Tick
    else if OnPage(PgListen) then
      ListenPanel.EnsureLoaded
    else if OnPage(PgUsage) then
      UsagePanel.EnsureLoaded;
    ListenPanel.Tick;
  end;
  if NaSampler = nil then
    Exit;
  v := NaSampler.Version;
  if v = FNaVer then
    Exit;
  FNaVer := v;
  sn := NaSampler.Snapshot;
  if (FTicks mod 9 = 0) and (sn.Err = '') then
  begin
    t := NaTopAppsLine;
    if t <> '' then
      LblTopApps.Caption := _('Đang dùng mạng: ') + t + '   ›';
  end;
  st := Store.Settings;
  if ProAllowed(pfNetUsage) and (sn.Err = '') and ((st.NetAlertMbps > 0) or st.NetAlertNew) then
  begin
    al := BuildNetAppAlerts(sn, FNaAlert, st.NetAlertMbps, st.NetAlertMin, st.NetAlertNew);
    if (Length(al) > 0) and Assigned(OnAlerts) then
      OnAlerts(al, _('Hoạt động mạng'));
  end;
end;

procedure THostPanel.RunAct(const A: TAdminAction);
begin
  if FAdmin <> nil then
  begin
    MessageDlg(AppName, _('Đang chạy một thao tác khác – đợi xong rồi thử lại.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  if not A.Supported then
  begin
    MessageDlg(AppName, A.Title + LineEnding + A.Note, mtInformation, [mbOK], 0);
    Exit;
  end;
  if not ConfirmAction(Self, A) then
    Exit;
  if Demo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  FConfirmShown := False;
  FAdmin := TAdminJob.Create(A);
  Say(Format(_('Đang thực hiện: %s…'), [A.Title]));
end;

procedure THostPanel.AdminDone;
var
  act: TAdminAction;
  ok, canc: Boolean;
  outp, kept, msg: string;
  sl: TStringList;
  i: Integer;
begin
  FAdmin.WaitFor;
  act := FAdmin.Action;
  ok := FAdmin.Ok;
  canc := FAdmin.Cancelled;
  outp := Trim(FAdmin.Output);
  kept := FAdmin.Kept;
  FreeAndNil(FAdmin);
  if canc then
  begin
    Say(outp);
    Exit;
  end;
  if act.Id = 'wu_search' then  {noi18n}
  begin
    FUpd.Clear;
    sl := TStringList.Create;
    try
      sl.Text := outp;
      for i := 0 to sl.Count - 1 do
        if StartsStr('UPD|', sl[i]) then  {noi18n}
          FUpd.Add(Copy(sl[i], 5, MaxInt));
    finally
      sl.Free;
    end;
    FillUpd;
    if ok then
      Say(Format(_('Windows Update: %d driver có bản mới.'), [FUpd.Count]))
    else
      Say(_('Không tìm được trên Windows Update: ') + outp);
    Exit;
  end;
  if act.Id = 'smb_sessions' then  {noi18n}
  begin
    MShare.Lines.Add('');
    MShare.Lines.Add(_('Phiên SMB & tệp đang mở:'));
    MShare.Lines.Add(outp);
    Exit;
  end;
  if kept = 'reverted' then  {noi18n}
    msg := _('Đã khôi phục cấu hình cũ (không xác nhận giữ thay đổi).')
  else if ok then
    msg := Format(_('Xong: %s.'), [act.Title])
  else
    msg := Format(_('Không thành công: %s.'), [act.Title]);
  Say(msg);
  if outp <> '' then
    msg := msg + LineEnding + LineEnding + Copy(outp, 1, 1500);
  if not ok then
    MessageDlg(AppName, msg, mtWarning, [mbOK], 0)
  else if outp <> '' then
    MessageDlg(AppName, msg, mtInformation, [mbOK], 0);
  RefreshHost;
end;

end.
