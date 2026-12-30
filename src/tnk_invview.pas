{ tNetKit – trang "Máy trạm (agent)" (thẻ Kho thiết bị): bật / tắt máy nhận kiểm kê (tnk_invsrv), danh sách máy trạm
  (lọc chữ / chi nhánh / tình trạng), chi tiết (tình trạng + kiểm kê + thay đổi gần đây), hộp Cài đặt máy nhận
  (cổng, nguồn được phép, mã đăng ký, ngưỡng cảnh báo, chi nhánh / máy nhận trung tâm), hộp Bộ cài agent (MSI / GPO /
  PowerShell / Linux), mở cổng tường lửa (xin quyền từng lần). Agent chỉ gửi thông tin cấu hình máy – không thu phím gõ,
  ảnh màn hình, nội dung tệp, lịch sử duyệt web hay mật khẩu. }
unit tnk_invview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Clipbrd, Math, StrUtils,
  Menus, fpjson, tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_menu, tnk_inv, tnk_invsrv, tnk_admin, tnk_tfa;

type
  TEndpointPanel = class(TPanel)
  private
    FSrv: TInvServer;
    FList: TEndpointArray;
    FShown: array of Integer;
    FVer: Integer;
    FDirty: Boolean;
    FSelId: string;
    FAdmin: TAdminJob;
    FAdopted: Boolean;   // nhận lại máy nhận đang chạy khi dựng lại cửa sổ (tnk_services)
    Dot: TPaintBox;
    LblState, LblStats: TLabel;
    BtnToggle, BtnCfg, BtnKit, BtnFw, BtnMore: TTnkButton;
    EFilter: TEdit;
    CSite, CStat: TTnkCombo;
    Lv: TListView;
    MDetail: TMemo;
    MoreMenu: TTnkPopup;
    FBot: TPanel;
    procedure PanelResize(Sender: TObject);
    procedure DotPaint(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure CfgClick(Sender: TObject);
    procedure KitClick(Sender: TObject);
    procedure FwClick(Sender: TObject);
    procedure MoreClick(Sender: TObject);
    procedure MoreCsv(Sender: TObject);
    procedure MoreDelete(Sender: TObject);
    procedure MoreFolder(Sender: TObject);
    procedure MoreCopy(Sender: TObject);
    procedure MoreReload(Sender: TObject);
    procedure TfaSelClick(Sender: TObject);
    procedure TfaDiskClick(Sender: TObject);
    procedure WakeClick(Sender: TObject);
    procedure TfaAllClick(Sender: TObject);
    procedure TfaExportClick(Sender: TObject);
    function SelReport: TJSONObject;
    function ShownShares: TShareArray;
    procedure FilterChange(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure Reload;
    procedure Fill;
    procedure FillSites;
    procedure ShowDetail(const Id: string);
    procedure UpdateState;
    procedure Say(const Msg: string);
    procedure StopServer;
  public
    Demo: Boolean;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    procedure StartIfEnabled;
    procedure StartServer;
    procedure Tick;
    function Running: Boolean;
    function ShowConfig: Boolean;
    procedure ShowKit;
  end;

{ tạo mã đăng ký nếu chưa có (lưu dạng Protect) }
function EnsureInvToken: string;

implementation

uses
  tnk_brand, tnk_i18n, tnk_sys, tnk_net, tnk_sock, tnk_model, tnk_watch, tnk_dialogs, tnk_panels, tnk_hostview, tnk_invkit, tnk_pro,
  tnk_proform, tnk_tfaui, tnk_services;

type
  { giữ máy nhận kiểm kê khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TInvPark = class
    Srv: TInvServer;
    Admin: TAdminJob;
    SelId: string;
    destructor Destroy; override;
  end;

const
  PARK_INV = 'invview';  {noi18n}

destructor TInvPark.Destroy;
begin
  if Admin <> nil then
  begin
    Admin.WaitFor;
    Admin.Free;
  end;
  Srv.Free;
  inherited Destroy;
end;

function EnsureInvToken: string;
begin
  Result := Trim(Unprotect(Store.Settings.InvToken));
  if Result = '' then
  begin
    Result := NewInvToken;
    Store.Lock;
    try
      Store.Settings.InvToken := Protect(Result);
    finally
      Store.Unlock;
    end;
    Store.Save;
    AuditLog('inv-token', 'new');   {noi18n}
  end;
end;

{ IP các card mạng của máy này (gợi ý địa chỉ máy nhận cho agent) }
function LocalIps: TStringList;
var
  a: TNetIfaceArray;
  i: Integer;
begin
  Result := TStringList.Create;
  a := ListIfaces;
  for i := 0 to High(a) do
    if (a[i].Ip <> 0) and ((a[i].Ip shr 24) <> 127) then
      Result.Add(IpToStr(a[i].Ip));
end;

{ ---------- khung hộp thoại dùng chung (thanh đầu · nội dung cuộn · chân) ---------- }

type
  TInvDlg = class(TForm)
  public
    Hd: TTnkHeader;
    Ft: TPanel;
    Box: TScrollBox;
    W, Y: Integer;
    XOn, XAlert, XSw: TCheckBox;
    SPort, SDisk, SPatch, SOff, SInt: TTnkSpin;
    EBind, EAllow, EToken, ESite, EUp, EUpTok, EServer: TEdit;
    CServer: TTnkCombo;
    MCmd: TMemo;
    Token: string;
    procedure Init(const Cap: string; AW: Integer);
    procedure Finish;
    function Lbl(const Txt: string; Muted: Boolean = False; Bold: Boolean = False): TLabel;
    function Chk(const Cap: string; X: Integer): TCheckBox;
    function Spin(X, AMin, AMax: Integer): TTnkSpin;
    function Edit(const AHint: string; X, AW: Integer): TEdit;
    function Btn(const Cap, Ico: string; X: Integer; Ev: TNotifyEvent): TTnkButton;
    function LblAt(const Txt: string; X, AW: Integer): TLabel;
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure NewTokClick(Sender: TObject);
    procedure CopyTokClick(Sender: TObject);
    procedure ShowTokClick(Sender: TObject);
    procedure CopyCmdClick(Sender: TObject);
    procedure KitChange(Sender: TObject);
    procedure SaveKitClick(Sender: TObject);
    function ServerText: string;
  end;

procedure TInvDlg.Init(const Cap: string; AW: Integer);
begin
  Caption := Cap;
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Font.Name := UIFontBody;
  Font.Size := FS(9);
  Color := clWhite;
  W := AW;
  ClientWidth := W;
  Hd := TTnkHeader.Create(Self);
  Hd.Parent := Self;
  Hd.Align := alTop;
  Hd.Height := S(60);
  Hd.SubTitle := Cap;
  Ft := MakeFooter(Self, W);
  Box := TScrollBox.Create(Self);
  Box.Parent := Self;
  Box.Align := alClient;
  Box.BorderStyle := bsNone;
  Box.Color := clWhite;
  Box.HorzScrollBar.Visible := False;
  Box.VertScrollBar.Tracking := True;
  Box.VertScrollBar.Increment := S(24);
  Y := S(14);
end;

procedure TInvDlg.Finish;
begin
  { khoảng đệm cuối để thanh cuộn tính đúng chiều cao nội dung; cao vừa nội dung, tối đa 85% màn hình }
  with TPanel.Create(Self) do
  begin
    Parent := Box;
    BevelOuter := bvNone;
    ParentColor := True;
    SetBounds(0, Y, S(10), S(10));
  end;
  ClientHeight := Min(Y + S(10) + Hd.Height + Ft.Height, Round(Screen.WorkAreaHeight * 0.85));
end;

function TInvDlg.Lbl(const Txt: string; Muted: Boolean; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Box;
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
    Inc(Y, S(6));
  end;
  Result.Caption := Txt;
  Result.SetBounds(S(24), Y, W - S(60), WrapH(Txt, Result.Font, W - S(60)) + S(2));
  Inc(Y, Result.Height + S(6));
end;

function TInvDlg.LblAt(const Txt: string; X, AW: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Box;
  Result.ShowAccelChar := False;
  Result.Caption := Txt;
  Result.Font.Color := ClrInk;
  Result.SetBounds(X, Y + S(4), AW, S(22));
end;

function TInvDlg.Chk(const Cap: string; X: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Parent := Box;
  Result.Caption := Cap;
  Result.SetBounds(X, Y + S(3), W - X - S(36), S(24));
end;

function TInvDlg.Spin(X, AMin, AMax: Integer): TTnkSpin;
begin
  Result := TTnkSpin.Create(Self);
  Result.Parent := Box;
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.SetBounds(X, Y, S(120), S(28));
end;

function TInvDlg.Edit(const AHint: string; X, AW: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Box;
  Result.TextHint := AHint;
  Result.SetBounds(X, Y, AW, S(28));
end;

function TInvDlg.Btn(const Cap, Ico: string; X: Integer; Ev: TNotifyEvent): TTnkButton;
begin
  Result := MkBtn(Self, Box, Cap, Ico, bkLight, X, Ev);
  Result.Top := Y - S(1);
end;

procedure TInvDlg.OkClick(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TInvDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TInvDlg.NewTokClick(Sender: TObject);
begin
  if (Token <> '') and (MessageDlg(AppName, _('Tạo mã đăng ký mới? Các agent đang dùng mã cũ sẽ bị từ chối (lỗi 401) cho tới khi được cài lại với mã mới.'),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    Exit;
  Token := NewInvToken;
  EToken.Text := Token;
  EToken.PasswordChar := #0;
end;

procedure TInvDlg.CopyTokClick(Sender: TObject);
begin
  Clipboard.AsText := Token;
end;

procedure TInvDlg.ShowTokClick(Sender: TObject);
begin
  if EToken.PasswordChar = #0 then
    EToken.PasswordChar := '*'
  else
    EToken.PasswordChar := #0;
end;

function TInvDlg.ServerText: string;
begin
  Result := Trim(CServer.Text);
  if (Result <> '') and (Pos(':', Result) = 0) and (Store.Settings.InvPort <> 8770) then
    Result := Result + ':' + IntToStr(Store.Settings.InvPort);
end;

procedure TInvDlg.KitChange(Sender: TObject);
var
  site: string;
begin
  if MCmd = nil then
    Exit;
  site := Trim(ESite.Text);
  MCmd.Text := 'powershell -ExecutionPolicy Bypass -File install-agent.ps1 -Server ' + ServerText + ' -Token ' + Token +  {noi18n}
    IfThen(site <> '', ' -Site "' + site + '"', '') + ' -Interval ' + IntToStr(SInt.Value) + LineEnding +  {noi18n}
    'msiexec /i tNetKit-agent.msi /qn SERVER=' + ServerText + ' TOKEN=' + Token +  {noi18n}
    IfThen(site <> '', ' SITE="' + site + '"', '') + ' INTERVAL=' + IntToStr(SInt.Value);  {noi18n}
end;

procedure TInvDlg.CopyCmdClick(Sender: TObject);
begin
  Clipboard.AsText := MCmd.Text;
end;

procedure TInvDlg.SaveKitClick(Sender: TObject);
var
  dlg: TSelectDirectoryDialog;
  dir, exe, err: string;
begin
  if ServerText = '' then
  begin
    MessageDlg(AppName, _('Nhập địa chỉ máy nhận (IP hoặc tên máy này trong mạng nội bộ).'), mtWarning, [mbOK], 0);
    Exit;
  end;
  dlg := TSelectDirectoryDialog.Create(Self);
  try
    dlg.Title := _('Chọn thư mục lưu bộ cài agent');
    if not dlg.Execute then
      Exit;
    dir := IncludeTrailingPathDelimiter(dlg.FileName) + 'tNetKit-agent';   {noi18n}
  finally
    dlg.Free;
  end;
  exe := FindAgentExe;
  {$IFNDEF WINDOWS}
  exe := '';   // bản Linux không chép được tNetKit-agent.exe – chép tay tNetKit-cli.exe bản Windows vào thư mục
  {$ENDIF}
  if not WriteAgentKit(dir, exe, ServerText, Token, Trim(ESite.Text), SInt.Value, err) then
  begin
    MessageDlg(AppName, _('Không lưu được bộ cài: ') + err, mtError, [mbOK], 0);
    Exit;
  end;
  AuditLog('inv-kit', dir);   {noi18n}
  if exe = '' then
    MessageDlg(AppName, Format(_('Đã lưu bộ cài vào %s.'), [dir]) + LineEnding + LineEnding +
      _('Chưa có tệp tNetKit-agent.exe: chép tNetKit-cli.exe (bản Windows) vào thư mục đó và đổi tên thành tNetKit-agent.exe trước khi tạo MSI.'),
      mtInformation, [mbOK], 0)
  else
    MessageDlg(AppName, Format(_('Đã lưu bộ cài vào %s.'), [dir]) + LineEnding + LineEnding +
      _('Xem README.txt: tạo MSI (build-msi.cmd / build-msi.sh), cài qua GPO hoặc chạy install-agent.ps1.'),
      mtInformation, [mbOK], 0);
  OpenDocument(dir);
end;

{ ---------- hộp Cài đặt máy nhận ---------- }

function EditInvConfig(AOwner: TComponent; St: TSettings): Boolean;
var
  f: TInvDlg;
  b: TTnkButton;
  x: Integer;
begin
  f := TInvDlg.CreateNew(AOwner, 1);
  try
    f.Init(_('Cài đặt máy nhận kiểm kê'), S(660));
    f.Lbl(_('Máy nhận'), False, True);
    f.LblAt(_('Cổng TCP'), S(24), S(130));
    f.SPort := f.Spin(S(160), 1, 65535);
    f.LblAt(_('Địa chỉ nghe'), S(300), S(110));
    f.EBind := f.Edit('0.0.0.0', S(420), S(160));
    Inc(f.Y, S(38));
    f.Lbl(_('Nguồn được phép'), True);
    f.EAllow := f.Edit(_('Trống = mọi IP nội bộ. VD 192.168.1.0/24, 10.0.0.0/8'), S(24), f.W - S(60));
    Inc(f.Y, S(36));
    f.Lbl(_('Mã đăng ký'), False, True);
    f.Lbl(_('Agent dùng mã này để mã hoá (AES) và ký (HMAC) báo cáo. Ai không có mã thì không gửi được. Đổi mã thì phải cài lại agent với mã mới.'), True);
    f.EToken := f.Edit('', S(24), S(330));
    f.EToken.ReadOnly := True;
    f.EToken.PasswordChar := '*';
    x := S(364);
    b := f.Btn('', 'eye-off', x, @f.ShowTokClick);
    b.IconOnly := True;
    b.Width := S(36);
    b.Hint := _('Hiện / ẩn');
    b.ShowHint := True;
    b := f.Btn(_('Sao chép'), 'copy', b.Left + b.Width + S(6), @f.CopyTokClick);
    f.Btn(_('Tạo mã mới'), 'refresh-cw', b.Left + b.Width + S(6), @f.NewTokClick);
    Inc(f.Y, S(40));
    f.Lbl(_('Cảnh báo'), False, True);
    f.XAlert := f.Chk(_('Gửi cảnh báo qua kênh đã cài (Telegram / email / webhook)'), S(24));
    Inc(f.Y, S(30));
    f.XSw := f.Chk(_('Báo cả khi cài / gỡ phần mềm (nhiều tin – mặc định chỉ ghi lại)'), S(24));
    Inc(f.Y, S(34));
    f.LblAt(_('Ổ đĩa trống dưới (%)'), S(24), S(210));
    f.SDisk := f.Spin(S(240), 0, 50);
    Inc(f.Y, S(36));
    f.LblAt(_('Không cập nhật quá (ngày)'), S(24), S(210));
    f.SPatch := f.Spin(S(240), 0, 365);
    Inc(f.Y, S(36));
    f.LblAt(_('Mất liên lạc sau (giờ)'), S(24), S(210));
    f.SOff := f.Spin(S(240), 0, 1440);
    Inc(f.Y, S(36));
    f.Lbl(_('0 = không kiểm tra mục đó.'), True);
    f.Lbl(_('Nhiều chi nhánh') + ProSuffix, False, True);
    f.Lbl(_('Máy nhận ở chi nhánh có thể chuyển tiếp mọi báo cáo lên máy nhận trung tâm (cùng gói mã hoá, giữ lại gửi sau khi mất mạng).'), True);
    f.LblAt(_('Tên chi nhánh'), S(24), S(130));
    f.ESite := f.Edit(_('VD BR-DN'), S(160), S(200));
    Inc(f.Y, S(38));
    f.LblAt(_('Máy nhận trung tâm'), S(24), S(130));
    f.EUp := f.Edit(_('Trống = không chuyển tiếp. VD 10.0.0.5:8770'), S(160), f.W - S(196));
    Inc(f.Y, S(38));
    f.LblAt(_('Mã của trung tâm'), S(24), S(130));
    f.EUpTok := f.Edit(_('mã đăng ký của máy nhận trung tâm'), S(160), f.W - S(196));
    f.EUpTok.PasswordChar := '*';
    Inc(f.Y, S(40));
    f.Finish;
    f.SPort.Value := St.InvPort;
    f.EBind.Text := St.InvBind;
    f.EAllow.Text := St.InvAllow;
    f.Token := Trim(Unprotect(St.InvToken));
    if f.Token = '' then
      f.Token := NewInvToken;
    f.EToken.Text := f.Token;
    f.XAlert.Checked := St.InvAlertOn;
    f.XSw.Checked := St.InvAlertSoftware;
    f.SDisk.Value := St.InvDiskPct;
    f.SPatch.Value := St.InvPatchDays;
    f.SOff.Value := St.InvOfflineHours;
    f.ESite.Text := St.InvSiteName;
    f.EUp.Text := St.InvUpstream;
    f.EUpTok.Text := Unprotect(St.InvUpstreamToken);
    DlgButton(f, f.Ft, _('Hủy'), '', bkLight, S(24), @f.CancelClick);
    b := DlgButton(f, f.Ft, _('Lưu'), 'save', bkPrimary, 0, @f.OkClick);
    b.Upper := True;
    b.FitWidth;
    b.Left := f.W - S(24) - b.Width;
    b.Tag := 1;
    Result := f.ShowModal = mrOk;
    if Result then
    begin
      Store.Lock;
      try
        St.InvPort := f.SPort.Value;
        St.InvBind := IfThen(Trim(f.EBind.Text) = '', '0.0.0.0', Trim(f.EBind.Text));
        St.InvAllow := Trim(f.EAllow.Text);
        if f.Token <> Trim(Unprotect(St.InvToken)) then
        begin
          St.InvToken := Protect(f.Token);
          AuditLog('inv-token', 'new');   {noi18n}
        end;
        St.InvAlertOn := f.XAlert.Checked;
        St.InvAlertSoftware := f.XSw.Checked;
        St.InvDiskPct := f.SDisk.Value;
        St.InvPatchDays := f.SPatch.Value;
        St.InvOfflineHours := f.SOff.Value;
        St.InvSiteName := Trim(f.ESite.Text);
        St.InvUpstream := Trim(f.EUp.Text);
        St.InvUpstreamToken := Protect(Trim(f.EUpTok.Text));
      finally
        Store.Unlock;
      end;
      Store.Save;
      AuditLog('inv-config', Format('port=%d allow=%s upstream=%s', [St.InvPort, St.InvAllow, St.InvUpstream]));  {noi18n}
      if (St.InvUpstream <> '') and not ProAllowed(pfMultiSite) then
        ProLockedDlg(pfMultiSite);
    end;
  finally
    f.Free;
  end;
end;

{ ---------- hộp Bộ cài agent ---------- }

procedure ShowAgentKit(AOwner: TComponent);
var
  f: TInvDlg;
  b: TTnkButton;
  ips: TStringList;
begin
  f := TInvDlg.CreateNew(AOwner, 1);
  ips := LocalIps;
  try
    f.Init(_('Bộ cài agent cho máy trạm'), S(700));
    f.Token := EnsureInvToken;
    f.Lbl(_('Agent là dịch vụ nhỏ chạy ngầm trên máy trạm (Windows / Linux), mỗi vài giờ gửi kiểm kê về máy nhận này:') + ' ' +
      _('phần cứng, hệ điều hành, phần mềm đã cài, bản vá, diệt virus, tường lửa, nhóm quản trị, thư mục chia sẻ.'), True);
    f.Lbl(_('Agent KHÔNG thu phím gõ, ảnh màn hình, nội dung tệp, lịch sử duyệt web hay mật khẩu. Hãy thông báo cho nhân viên trước khi triển khai (Nghị định 13/2023/NĐ-CP, GDPR).'), True);
    f.Lbl(_('Thông số'), False, True);
    f.LblAt(_('Máy nhận'), S(24), S(130));
    f.CServer := TTnkCombo.Create(f);
    f.CServer.Parent := f.Box;
    f.CServer.Items.Assign(ips);
    f.CServer.SetBounds(S(160), f.Y, S(260), S(28));
    if ips.Count > 0 then
      f.CServer.Text := ips[0];
    f.CServer.OnChange := @f.KitChange;
    f.LblAt(Format(_('cổng %d'), [Store.Settings.InvPort]), S(430), S(120)).Font.Color := ClrMuted;
    Inc(f.Y, S(38));
    f.LblAt(_('Chi nhánh'), S(24), S(130));
    f.ESite := f.Edit(_('VD HQ, BR-DN (để trống được)'), S(160), S(260));
    f.ESite.Text := Store.Settings.InvSiteName;
    f.ESite.OnChange := @f.KitChange;
    Inc(f.Y, S(38));
    f.LblAt(_('Gửi mỗi (phút)'), S(24), S(130));
    f.SInt := f.Spin(S(160), 15, 10080);
    f.SInt.Value := 240;
    f.SInt.OnChange := @f.KitChange;
    Inc(f.Y, S(40));
    f.Lbl(_('Lệnh cài một máy (quyền quản trị)'), False, True);
    f.MCmd := TMemo.Create(f);
    f.MCmd.Parent := f.Box;
    f.MCmd.ReadOnly := True;
    f.MCmd.WordWrap := True;
    f.MCmd.ScrollBars := ssAutoVertical;
    {$IFDEF WINDOWS}
    f.MCmd.Font.Name := 'Consolas';   {noi18n}
    {$ELSE}
    f.MCmd.Font.Name := 'DejaVu Sans Mono';   {noi18n}
    {$ENDIF}
    f.MCmd.SetBounds(S(24), f.Y, f.W - S(60), S(86));
    Inc(f.Y, S(94));
    f.Btn(_('Sao chép lệnh'), 'copy', S(24), @f.CopyCmdClick);
    Inc(f.Y, S(44));
    f.Lbl(_('Triển khai cả miền (domain)'), False, True);
    f.Lbl(_('1. LƯU BỘ CÀI ra một thư mục, tạo tNetKit-agent.msi (build-msi.cmd cần WiX Toolset 3, hoặc build-msi.sh với wixl).'), True);
    f.Lbl(_('2. Chép gpo\tNetKit.admx và thư mục ngôn ngữ vào \\<miền>\SYSVOL\<miền>\Policies\PolicyDefinitions.'), True);
    f.Lbl(_('3. Group Policy: Computer Configuration › Policies › Software Settings › Software installation › New › Package (đường dẫn UNC tới MSI).'), True);
    f.Lbl(_('4. Administrative Templates › tinsoftware › tNetKit Agent: đặt máy nhận, mã đăng ký, chi nhánh cho từng OU.'), True);
    f.Lbl(_('Mã đăng ký ghi trong registry HKLM chỉ quản trị viên và SYSTEM đọc được khi cài bằng install-agent.ps1; cài bằng MSI / GPO thì người dùng trên máy đó đọc được – chỉ nên dùng trong miền tin cậy.'), True);
    f.Finish;
    f.KitChange(nil);
    DlgButton(f, f.Ft, _('Đóng'), '', bkLight, S(24), @f.CancelClick);
    b := DlgButton(f, f.Ft, _('Lưu bộ cài…'), 'download', bkPrimary, 0, @f.SaveKitClick);
    b.Upper := True;
    b.FitWidth;
    b.Left := f.W - S(24) - b.Width;
    b.Tag := 1;
    f.ShowModal;
  finally
    ips.Free;
    f.Free;
  end;
end;

{ ---------- trang ---------- }

constructor TEndpointPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  pk: TInvPark;
  bar, fb, bt: TPanel;
  sp: TSplitter;
  x: Integer;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FVer := -1;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnToggle := MkBtn(Self, bar, _('Bật nhận'), 'play', bkPrimary, S(12), @ToggleClick);
  BtnToggle.Upper := True;
  BtnToggle.FitWidth;
  x := BtnToggle.Left + BtnToggle.Width + S(8);
  BtnCfg := MkBtn(Self, bar, _('Cài đặt…'), 'settings-2', bkLight, x, @CfgClick);
  x := BtnCfg.Left + BtnCfg.Width + S(6);
  BtnKit := MkBtn(Self, bar, _('Bộ cài agent…'), 'box', bkLight, x, @KitClick);
  BtnKit.Hint := _('Lệnh cài, MSI, mẫu GPO (ADMX) và bản Linux để cài agent lên các máy trạm.');
  BtnKit.ShowHint := True;
  x := BtnKit.Left + BtnKit.Width + S(6);
  BtnFw := MkBtn(Self, bar, _('Mở cổng tường lửa'), 'shield-check', bkLight, x, @FwClick);
  BtnFw.Hint := _('Cho phép agent gửi tới cổng nhận (xin quyền quản trị một lần, chỉ mạng Domain / Riêng tư).');
  BtnFw.ShowHint := True;
  x := BtnFw.Left + BtnFw.Width + S(6);
  BtnMore := MkBtn(Self, bar, '', 'list', bkLight, x, @MoreClick);
  BtnMore.IconOnly := True;
  BtnMore.Width := S(36);
  BtnMore.Hint := _('Thao tác khác');
  BtnMore.ShowHint := True;
  x := BtnMore.Left + BtnMore.Width + S(14);
  Dot := TPaintBox.Create(Self);
  Dot.Parent := bar;
  Dot.SetBounds(x, S(19), S(12), S(12));
  Dot.OnPaint := @DotPaint;
  LblState := TLabel.Create(Self);
  LblState.Parent := bar;
  LblState.ShowAccelChar := False;
  LblState.AutoSize := False;
  LblState.Anchors := [akLeft, akTop, akRight];
  LblState.SetBounds(x + S(18), S(8), bar.ClientWidth - x - S(30), S(36));
  LblState.Layout := tlCenter;
  LblState.Font.Style := [fsBold];
  LblState.Font.Color := ClrInk;
  MoreMenu := TTnkPopup.Create(Self);
  MoreMenu.Items.Add(NewItem(_('Xuất CSV…'), 0, False, True, @MoreCsv, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Sao chép chi tiết máy đang chọn'), 0, False, True, @MoreCopy, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Xoá máy đang chọn khỏi danh sách'), 0, False, True, @MoreDelete, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Đánh thức máy đang chọn (Wake-on-LAN)'), 0, False, True, @WakeClick, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Mở chia sẻ máy này bằng tFolderAudit (phân quyền)'), 0, False, True, @TfaSelClick, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Tìm thư mục lớn trên ổ sắp đầy (tFolderAudit)'), 0, False, True, @TfaDiskClick, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Quét mọi chia sẻ đang hiện bằng tFolderAudit'), 0, False, True, @TfaAllClick, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Xuất chia sẻ cho tFolderAudit…'), 0, False, True, @TfaExportClick, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Mở thư mục dữ liệu'), 0, False, True, @MoreFolder, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Đọc lại'), 0, False, True, @MoreReload, 0, ''));
  MoreMenu.SetIcons(['file-down', 'copy', 'trash-2', 'power', '', 'folder-search', 'hard-drive', 'folder-tree', 'share-2', '', 'folder-open', 'refresh-cw']);
  fb := TPanel.Create(Self);
  fb.Parent := Self;
  fb.Align := alTop;
  fb.Height := S(44);
  fb.BevelOuter := bvNone;
  fb.Color := ClrBg;
  fb.Top := bar.Top + bar.Height + 1;
  EFilter := TEdit.Create(Self);
  EFilter.Parent := fb;
  EFilter.TextHint := _('Lọc: tên máy, người dùng, IP, phần mềm…');
  EFilter.SetBounds(S(12), S(8), S(240), S(28));
  EFilter.OnChange := @FilterChange;
  CSite := TTnkCombo.Create(Self);
  CSite.Parent := fb;
  CSite.Style := csDropDownList;
  CSite.Items.Add(_('Mọi chi nhánh'));
  CSite.ItemIndex := 0;
  CSite.SetBounds(S(262), S(6), S(160), S(30));
  CSite.OnChange := @FilterChange;
  CStat := TTnkCombo.Create(Self);
  CStat.Parent := fb;
  CStat.Style := csDropDownList;
  CStat.Items.Add(_('Mọi tình trạng'));
  CStat.Items.Add(_('Cần chú ý trở lên'));
  CStat.Items.Add(_('Nghiêm trọng'));
  CStat.Items.Add(_('Mất liên lạc'));
  CStat.ItemIndex := 0;
  CStat.SetBounds(S(432), S(6), S(176), S(30));
  CStat.OnChange := @FilterChange;
  LblStats := TLabel.Create(Self);
  LblStats.Parent := fb;
  LblStats.ShowAccelChar := False;
  LblStats.AutoSize := False;
  LblStats.Anchors := [akLeft, akTop, akRight];
  LblStats.SetBounds(S(622), S(6), fb.ClientWidth - S(632), S(30));
  LblStats.Layout := tlCenter;
  LblStats.Font.Color := ClrMuted;
  bt := TPanel.Create(Self);
  bt.Parent := Self;
  bt.Align := alBottom;
  bt.Height := S(220);
  bt.BevelOuter := bvNone;
  bt.Color := clWhite;
  bt.BorderSpacing.Around := S(6);
  FBot := bt;
  OnResize := @PanelResize;
  MDetail := TMemo.Create(Self);
  MDetail.Parent := bt;
  MDetail.Align := alClient;
  MDetail.ReadOnly := True;
  MDetail.WordWrap := True;
  MDetail.ScrollBars := ssAutoVertical;
  MDetail.Color := clWhite;
  MDetail.Text := _('Máy trạm (agent): cài agent lên các máy Windows / Linux trong miền – mỗi máy tự gửi kiểm kê về đây (phần cứng, phần mềm, bản vá, diệt virus, tường lửa, nhóm quản trị).') + ' ' +
    _('tNetKit báo khi có thay đổi: phần mềm mới / gỡ, ổ sắp đầy, lâu không cập nhật, diệt virus / tường lửa tắt, thêm quản trị viên, đổi phần cứng, máy mất liên lạc.');
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  sp.Height := S(5);
  sp.Top := bt.Top - 1;
  Lv := MkLv(Self, Self, [_('Tên máy'), _('Chi nhánh'), _('Người dùng'), _('Hệ điều hành'), 'IP', _('Báo cáo lần cuối'),
    _('Tình trạng')], [140, 80, 150, 190, 110, 100, 440]);
  Lv.OnSelectItem := @LvSelect;
  Lv.PopupMenu := MoreMenu;
  Lv.OnCustomDrawSubItem := @LvDraw;
  Lv.OnCustomDrawItem := @LvDrawItem;
  pk := TInvPark(SvcTake(PARK_INV));
  if pk <> nil then
  begin
    FSrv := pk.Srv;
    FAdmin := pk.Admin;
    FSelId := pk.SelId;
    pk.Srv := nil;
    pk.Admin := nil;
    pk.Free;
    FAdopted := True;
    FVer := -1;
  end;
  UpdateState;
end;

destructor TEndpointPanel.Destroy;
var
  pk: TInvPark;
begin
  if SvcRebuilding then
  begin
    pk := TInvPark.Create;
    pk.Srv := FSrv;
    pk.Admin := FAdmin;
    pk.SelId := FSelId;
    FSrv := nil;
    FAdmin := nil;
    SvcPark(PARK_INV, pk);
  end;
  StopServer;
  FreeEndpoints(FList);
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

procedure TEndpointPanel.PanelResize(Sender: TObject);
begin
  if FBot <> nil then
    FBot.Height := Max(S(70), Min(S(260), ClientHeight div 4));
end;

procedure TEndpointPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

function TEndpointPanel.Running: Boolean;
begin
  Result := (FSrv <> nil) and (FSrv.ListenText <> '');
end;

procedure TEndpointPanel.StopServer;
begin
  if FSrv <> nil then
  begin
    FreeAndNil(FSrv);
    if not Demo then
      AuditLog('inv-collector', 'stop');   {noi18n}
  end;
end;

procedure TEndpointPanel.StartServer;
begin
  StopServer;
  FVer := -1;
  if not Demo then
    EnsureInvToken;
  FSrv := TInvServer.Create(Store.Settings, Demo);
  if not Demo then
  begin
    if FSrv.ListenText <> '' then
    begin
      AuditLog('inv-collector', FSrv.ListenText);   {noi18n}
      Say(_('Đang nhận kiểm kê máy trạm: ') + FSrv.ListenText);
    end
    else
      Say(_('Không mở được cổng nhận kiểm kê: ') + FSrv.ErrorText);
  end;
  UpdateState;
end;

procedure TEndpointPanel.StartIfEnabled;
begin
  if FAdopted then
  begin
    FAdopted := False;   // máy nhận vẫn chạy từ cửa sổ trước – không mở lại cổng
    Reload;
    Exit;
  end;
  if Demo or Store.Settings.InvOn then
    StartServer
  else
    Reload;
end;

procedure TEndpointPanel.ToggleClick(Sender: TObject);
begin
  if FSrv <> nil then
  begin
    StopServer;
    Store.Settings.InvOn := False;
    Store.Save;
    Say(_('Đã tắt máy nhận kiểm kê.'));
    Reload;
  end
  else
  begin
    Store.Settings.InvOn := True;
    Store.Save;
    StartServer;
  end;
  UpdateState;
end;

function TEndpointPanel.ShowConfig: Boolean;
begin
  Result := EditInvConfig(Self, Store.Settings);
  if Result and (FSrv <> nil) then
    StartServer;
  UpdateState;
end;

procedure TEndpointPanel.ShowKit;
begin
  ShowAgentKit(Self);
end;

procedure TEndpointPanel.CfgClick(Sender: TObject);
begin
  ShowConfig;
end;

procedure TEndpointPanel.KitClick(Sender: TObject);
begin
  ShowKit;
end;

procedure TEndpointPanel.FwClick(Sender: TObject);
var
  a: TAdminAction;
begin
  if FAdmin <> nil then
    Exit;
  a := ActInvPort(Store.Settings.InvPort);
  if not a.Supported then
  begin
    MessageDlg(AppName, a.Title + LineEnding + a.Note, mtInformation, [mbOK], 0);
    Exit;
  end;
  if not ConfirmAction(Self, a) then
    Exit;
  if Demo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  FAdmin := TAdminJob.Create(a);
  Say(Format(_('Đang thực hiện: %s…'), [a.Title]));
end;

procedure TEndpointPanel.MoreClick(Sender: TObject);
var
  p: TPoint;
begin
  p := BtnMore.ClientToScreen(Point(0, BtnMore.Height));
  MoreMenu.PopUp(p.X, p.Y);
end;

procedure TEndpointPanel.MoreCsv(Sender: TObject);
var
  dlg: TSaveDialog;
  sub: TEndpointArray;
  i: Integer;
begin
  dlg := TSaveDialog.Create(Self);
  try
    dlg.DefaultExt := 'csv';  {noi18n}
    dlg.Filter := 'CSV (*.csv)|*.csv';  {noi18n}
    dlg.FileName := 'tnetkit-endpoints-' + FormatDateTime('yyyymmdd-hhnn', Now) + '.csv';  {noi18n}
    if not dlg.Execute then
      Exit;
    SetLength(sub, Length(FShown));
    for i := 0 to High(FShown) do
      sub[i] := FList[FShown[i]];     // bản nông – không giải phóng
    try
      WriteText(dlg.FileName, #$EF#$BB#$BF + EndpointsCsv(sub));
      Say(_('Đã xuất: ') + dlg.FileName);
    except
      on E: Exception do
        MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
    end;
  finally
    dlg.Free;
  end;
end;

procedure TEndpointPanel.MoreDelete(Sender: TObject);
var
  i: Integer;
begin
  if (Lv.Selected = nil) or (Lv.Selected.Index > High(FShown)) then
    Exit;
  i := FShown[Lv.Selected.Index];
  if MessageDlg(AppName, Format(_('Xoá %s khỏi danh sách? Nếu agent trên máy đó còn chạy, máy sẽ hiện lại ở lần gửi sau.'),
    [FList[i].Name]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if FSrv <> nil then
    FSrv.DeleteEndpoint(FList[i].Id)
  else if not Demo then
    DeleteEndpointFile(FList[i].Id);
  if not Demo then
    AuditLog('inv-delete', FList[i].Name + ' ' + FList[i].Id);   {noi18n}
  FSelId := '';
  if FSrv = nil then
    Reload;
end;

{ báo cáo đầy đủ của máy đang chọn (người gọi giải phóng); nil nếu chưa chọn }
function TEndpointPanel.SelReport: TJSONObject;
var
  i: Integer;
begin
  Result := nil;
  if (Lv.Selected = nil) or (Lv.Selected.Index > High(FShown)) then
    Exit;
  i := FShown[Lv.Selected.Index];
  if FSrv <> nil then
    Result := FSrv.Report(FList[i].Id)
  else if not Demo then
    Result := LoadEndpointReport(FList[i].Id);
end;

function TEndpointPanel.ShownShares: TShareArray;
var
  i: Integer;
  r: TJSONObject;
begin
  Result := nil;
  for i := 0 to High(FShown) do
  begin
    if FSrv <> nil then
      r := FSrv.Report(FList[FShown[i]].Id)
    else if Demo then
      r := nil
    else
      r := LoadEndpointReport(FList[FShown[i]].Id);
    try
      AddShares(Result, r);
    finally
      r.Free;
    end;
  end;
end;

procedure TEndpointPanel.WakeClick(Sender: TObject);
var
  i: Integer;
  mac: string;
begin
  if (Lv.Selected = nil) or (Lv.Selected.Index > High(FShown)) then
  begin
    Say(_('Chọn một máy trong danh sách trước.'));
    Exit;
  end;
  i := FShown[Lv.Selected.Index];
  mac := FList[i].Mac;
  if mac = '' then
  begin
    MessageDlg(AppName, _('Agent chưa báo MAC của máy này.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  if Demo or SendWol(mac) then
  begin
    AuditLog('wol', mac + ' (' + FList[i].Name + ')');  {noi18n}
    Say(Format(_('Đã gửi Wake-on-LAN tới %s (%s). Máy ở mạng khác thì cần router chuyển tiếp broadcast hoặc gửi từ máy cùng mạng.'),
      [FList[i].Name, mac]));
  end
  else
    Say(_('MAC không hợp lệ hoặc không gửi được.'));
end;

procedure TEndpointPanel.TfaSelClick(Sender: TObject);
var
  r: TJSONObject;
  sh: TShareArray;
begin
  r := SelReport;
  if r = nil then
  begin
    Say(_('Chọn một máy trong danh sách trước.'));
    Exit;
  end;
  try
    sh := SharesOf(r);
    if Length(sh) = 0 then
    begin
      MessageDlg(AppName, _('Máy này không báo thư mục chia sẻ nào (agent Windows gửi danh sách chia sẻ SMB, bỏ chia sẻ ẩn có $).'),
        mtInformation, [mbOK], 0);
      Exit;
    end;
    TfaOpenShares(sh, 'perm');  {noi18n}
  finally
    r.Free;
  end;
end;

procedure TEndpointPanel.TfaDiskClick(Sender: TObject);
var
  r: TJSONObject;
  low: TStringArray;
  host, u: string;
begin
  r := SelReport;
  if r = nil then
  begin
    Say(_('Chọn một máy trong danh sách trước.'));
    Exit;
  end;
  try
    low := LowDisks(r, Max(Store.Settings.InvDiskPct, 1));
    host := '';
    if r.FindPath('host.name') <> nil then  {noi18n}
      host := r.FindPath('host.name').AsString;  {noi18n}
    if Length(low) = 0 then
    begin
      MessageDlg(AppName, Format(_('Không có ổ nào dưới ngưỡng %d%% trống trên máy này.'), [Store.Settings.InvDiskPct]),
        mtInformation, [mbOK], 0);
      Exit;
    end;
    u := DiskUnc(host, low[0]);
    if u = '' then
    begin
      MessageDlg(AppName, _('Ổ của máy Linux / macOS không mở qua mạng được – chạy tFolderAudit ngay trên máy đó.'),
        mtInformation, [mbOK], 0);
      Exit;
    end;
    if MessageDlg(AppName, Format(_('Mở %s bằng tFolderAudit, xem file và thư mục lớn nhất?'), [u]) + LineEnding + LineEnding +
      _('Chia sẻ quản trị (C$, D$…) cần tài khoản quản trị trên máy đó; Windows hỏi đăng nhập nếu cần.'),
      mtConfirmation, [mbYes, mbNo], 0) = mrYes then
      TfaOpen(u, 'files');  {noi18n}
  finally
    r.Free;
  end;
end;

procedure TEndpointPanel.TfaAllClick(Sender: TObject);
begin
  TfaOpenShares(ShownShares, 'perm');  {noi18n}
end;

procedure TEndpointPanel.TfaExportClick(Sender: TObject);
begin
  TfaExportShares(Self, ShownShares);
end;

procedure TEndpointPanel.MoreFolder(Sender: TObject);
begin
  ForceDirectories(EndpointDir);
  OpenDocument(EndpointDir);
end;

procedure TEndpointPanel.MoreCopy(Sender: TObject);
begin
  if MDetail.Text <> '' then
  begin
    Clipboard.AsText := MDetail.Text;
    Say(_('Đã sao chép.'));
  end;
end;

procedure TEndpointPanel.MoreReload(Sender: TObject);
begin
  if FSrv = nil then
    Reload
  else
    FVer := -1;
end;

procedure TEndpointPanel.FilterChange(Sender: TObject);
begin
  Fill;
end;

procedure TEndpointPanel.DotPaint(Sender: TObject);
var
  c: TColor;
begin
  if Running and (FSrv.ErrorText = '') and (FSrv.RelayError = '') then
    c := $0050AF4C
  else if Running then
    c := $0000A5FF
  else if FSrv <> nil then
    c := $004040E0
  else
    c := $00B0B0B0;
  Dot.Canvas.Brush.Color := ClrBg;
  Dot.Canvas.FillRect(Dot.ClientRect);
  Dot.Canvas.Brush.Color := c;
  Dot.Canvas.Pen.Color := c;
  Dot.Canvas.Ellipse(0, 0, Dot.Width, Dot.Height);
end;

procedure TEndpointPanel.UpdateState;
var
  st: TInvStats;
  n2, nOff, i: Integer;
begin
  if FSrv = nil then
  begin
    LblState.Caption := _('Chưa bật – bấm BẬT NHẬN để nhận kiểm kê từ agent trên các máy trạm.');
    BtnToggle.Caption := _('Bật nhận');
    BtnToggle.Icon := 'play';
    BtnToggle.Kind := bkPrimary;
  end
  else
  begin
    if FSrv.ListenText <> '' then
      LblState.Caption := _('Đang nhận: ') + FSrv.ListenText +
        IfThen(Store.Settings.InvUpstream <> '', '  ·  ' + _('chuyển tiếp lên ') + Store.Settings.InvUpstream, '') +
        IfThen(FSrv.RelayError <> '', '  ·  ' + FSrv.RelayError, '') +
        IfThen(not ProAllowed(pfEndpoints), '  ·  ' + Format(_('bản miễn phí: tối đa %d máy trạm'), [FREE_ENDPOINTS]), '')
    else
      LblState.Caption := _('Không mở được cổng: ') + FSrv.ErrorText;
    BtnToggle.Caption := _('Tắt nhận');
    BtnToggle.Icon := 'square';
    BtnToggle.Kind := bkLight;
  end;
  n2 := 0;
  nOff := 0;
  for i := 0 to High(FList) do
    if FList[i].Offline then
      Inc(nOff)
    else if FList[i].Level >= 2 then
      Inc(n2);
  if FSrv <> nil then
  begin
    st := FSrv.Stats;
    LblStats.Caption := Format(_('%d máy · %d cần xử lý · %d mất liên lạc · %d báo cáo · %d bị từ chối'),
      [Length(FList), n2, nOff, st.Reports, st.Rejected]);
  end
  else
    LblStats.Caption := Format(_('%d máy · %d cần xử lý · %d mất liên lạc'), [Length(FList), n2, nOff]);
  BtnToggle.FitWidth;
  LblState.Hint := LblState.Caption;
  LblState.ShowHint := True;
  Dot.Invalidate;
end;

procedure TEndpointPanel.Reload;
begin
  FreeEndpoints(FList);
  if FSrv <> nil then
    FList := FSrv.Snapshot
  else if not Demo then
    FList := LoadEndpoints(Store.Settings);
  FillSites;
  FDirty := True;
  UpdateState;
  Fill;
end;

procedure TEndpointPanel.FillSites;
var
  sl: TStringList;
  i: Integer;
  cur: string;
  same: Boolean;
begin
  sl := TStringList.Create;
  try
    sl.Sorted := True;
    sl.Duplicates := dupIgnore;
    for i := 0 to High(FList) do
      if FList[i].Site <> '' then
        sl.Add(FList[i].Site);
    { danh sách chi nhánh không đổi thì giữ nguyên ô chọn }
    if CSite.Items.Count = sl.Count + 1 then
    begin
      same := True;
      for i := 0 to sl.Count - 1 do
        if CSite.Items[i + 1] <> sl[i] then
          same := False;
      if same then
        Exit;
    end;
    cur := '';
    if CSite.ItemIndex > 0 then
      cur := CSite.Items[CSite.ItemIndex];
    CSite.Items.BeginUpdate;
    try
      while CSite.Items.Count > 1 do
        CSite.Items.Delete(1);
      CSite.Items.AddStrings(sl);
    finally
      CSite.Items.EndUpdate;
    end;
    CSite.ItemIndex := Max(0, CSite.Items.IndexOf(cur));
  finally
    sl.Free;
  end;
end;

function FirstIssue(const E: TEndpoint): string;
var
  i, lv, best: Integer;
  code, txt: string;
begin
  Result := '';
  best := -1;
  for i := 0 to E.Issues.Count - 1 do
  begin
    txt := IssueText(E.Issues[i], lv, code);
    if lv > best then
    begin
      best := lv;
      Result := txt;
    end;
  end;
  if Result = '' then
    Result := _('Ổn')
  else if E.Issues.Count > 1 then
    Result := Result + Format(_(' (+%d mục)'), [E.Issues.Count - 1]);
end;

procedure TEndpointPanel.Fill;
var
  i, n, lvl: Integer;
  e: TEndpoint;
  it: TListItem;
  flt, site, hay: string;
  sel: TListItem;
begin
  flt := LowerCase(Trim(EFilter.Text));
  site := '';
  if CSite.ItemIndex > 0 then
    site := CSite.Items[CSite.ItemIndex];
  SetLength(FShown, Length(FList));
  n := 0;
  for i := 0 to High(FList) do
  begin
    e := FList[i];
    if (site <> '') and (e.Site <> site) then
      Continue;
    case CStat.ItemIndex of
      1: if (e.Level < 1) and not e.Offline then Continue;
      2: if e.Level < 2 then Continue;
      3: if not e.Offline then Continue;
    end;
    if flt <> '' then
    begin
      hay := LowerCase(e.Name + ' ' + e.User + ' ' + e.Ip + ' ' + e.Mac + ' ' + e.Os + ' ' + e.Domain + ' ' + e.Site + ' ' +
        e.Maker + ' ' + e.Model + ' ' + e.Serial + ' ' + e.Av + ' ' + e.Issues.Text);
      if Pos(flt, hay) = 0 then
        Continue;
    end;
    FShown[n] := i;
    Inc(n);
  end;
  SetLength(FShown, n);
  { bản mẫu: chọn sẵn một máy có thay đổi để thấy ô chi tiết }
  if Demo and (FSelId = '') then
    for i := 0 to n - 1 do
      if FList[FShown[i]].Name = 'PC-KETOAN-02' then   {noi18n}
        FSelId := FList[FShown[i]].Id;
  sel := nil;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to n - 1 do
    begin
      e := FList[FShown[i]];
      it := Lv.Items.Add;
      it.Caption := e.Name;
      it.SubItems.Add(e.Site);
      it.SubItems.Add(e.User);
      it.SubItems.Add(Trim(StringReplace(e.Os, 'Microsoft ', '', [])));   {noi18n}
      it.SubItems.Add(e.Ip);
      if e.Recv > 0 then
        it.SubItems.Add(FormatDateTime('dd"/"mm hh":"nn', e.Recv))
      else
        it.SubItems.Add('');
      it.SubItems.Add(FirstIssue(e));
      lvl := e.Level;
      if e.Offline then
        lvl := 3;
      it.Data := Pointer(PtrUInt(lvl + 1));
      if (FSelId <> '') and (e.Id = FSelId) then
        sel := it;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if sel <> nil then
    sel.Selected := True;
  FDirty := False;
end;

{ thay đổi mẫu cho bản TNK_DEMO }
function DemoChanges(const Name: string): TStringList;
begin
  Result := TStringList.Create;
  if Name = 'PC-KETOAN-02' then   {noi18n}
  begin
    Result.Add('!! ' + _('Thêm vào nhóm quản trị: ') + 'PC-KETOAN-02\tamthoi');   {noi18n}
    Result.Add('·  ' + _('Cài mới: ') + 'AnyDesk 8.1');   {noi18n}
  end
  else if Name = 'LT-SALE-05' then   {noi18n}
    Result.Add('!  RAM (GB): 8 → 16');   {noi18n}
end;

procedure TEndpointPanel.ShowDetail(const Id: string);
var
  r: TJSONObject;
  sl, ch: TStringList;
  i, j, lev: Integer;
  code, txt: string;
  d: TJSONData;
  o: TJSONObject;
begin
  sl := TStringList.Create;
  r := nil;
  try
    i := -1;
    for j := 0 to High(FList) do
      if FList[j].Id = Id then
        i := j;
    if i < 0 then
      Exit;
    sl.Add(FList[i].Name + IfThen(FList[i].Domain <> '', ' (' + FList[i].Domain + ')', '') + '  ·  ' +
      PlatformName(FList[i].Platform) + IfThen(FList[i].AgentVer <> '', '  ·  agent ' + FList[i].AgentVer, '') +   {noi18n}
      IfThen(FList[i].FromIp <> '', '  ·  ' + _('gửi từ ') + FList[i].FromIp, ''));
    if FList[i].Issues.Count > 0 then
    begin
      sl.Add('');
      sl.Add(_('Tình trạng:'));
      for j := 0 to FList[i].Issues.Count - 1 do
      begin
        txt := IssueText(FList[i].Issues[j], lev, code);
        sl.Add(IfThen(lev >= 2, '!! ', IfThen(lev = 1, '!  ', '·  ')) + txt);   {noi18n}
        if code = 'disk' then   {noi18n}
          sl.Add('   → ' + _('Tìm thư mục lớn: chuột phải › Tìm thư mục lớn trên ổ sắp đầy (tFolderAudit)'));   {noi18n}
      end;
    end;
    if FSrv <> nil then
      r := FSrv.Report(Id)
    else if not Demo then
      r := LoadEndpointReport(Id);
    if r <> nil then
    begin
      sl.Add('');
      sl.Add(InventoryText(r));
    end;
    if Demo then
      ch := DemoChanges(FList[i].Name)
    else
    begin
      ch := TStringList.Create;
      with ReadChanges(Id, 15) do
      try
        for j := 0 to Count - 1 do
        begin
          try
            d := GetJSON(Strings[j]);
          except
            d := nil;
          end;
          if d is TJSONObject then
          begin
            o := TJSONObject(d);
            lev := o.Get('level', 0);   {noi18n}
            ch.Add(Copy(StringReplace(o.Get('t', ''), 'T', ' ', []), 1, 16) + '  ' +   {noi18n}
              IfThen(lev >= 2, '!! ', IfThen(lev = 1, '!  ', '·  ')) + o.Get('text', ''));   {noi18n}
          end;
          d.Free;
        end;
      finally
        Free;
      end;
    end;
    try
      if ch.Count > 0 then
      begin
        sl.Add('');
        sl.Add(_('Thay đổi gần đây:'));
        sl.AddStrings(ch);
      end;
    finally
      ch.Free;
    end;
    MDetail.Text := sl.Text;
    MDetail.SelStart := 0;
  finally
    r.Free;
    sl.Free;
  end;
end;

procedure TEndpointPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not Selected or (Item = nil) or (Item.Index > High(FShown)) then
    Exit;
  FSelId := FList[FShown[Item.Index]].Id;
  ShowDetail(FSelId);
end;

procedure TEndpointPanel.LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  case PtrUInt(Item.Data) of
    3: Sender.Canvas.Font.Color := $002020C0;     // nghiêm trọng
    2: Sender.Canvas.Font.Color := $00006CB0;     // chú ý
    4: Sender.Canvas.Font.Color := ClrMuted;      // mất liên lạc
  else
    Sender.Canvas.Font.Color := ClrInk;
  end;
end;

procedure TEndpointPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  LvDrawItem(Sender, Item, State, DefaultDraw);
end;

procedure TEndpointPanel.Tick;
var
  ok: Boolean;
  outp, lg: string;
begin
  if (FAdmin <> nil) and FAdmin.Finished then
  begin
    FAdmin.WaitFor;
    ok := FAdmin.Ok;
    outp := Trim(FAdmin.Output);
    FreeAndNil(FAdmin);
    if ok then
      Say(_('Đã mở cổng tường lửa cho máy nhận kiểm kê.'))
    else
      Say(_('Không mở được cổng tường lửa: ') + Copy(outp, 1, 200));
  end;
  if FSrv = nil then
    Exit;
  lg := Trim(FSrv.TakeLog);
  if (lg <> '') and not Demo then
    Say(Copy(lg, RPos(LineEnding, lg) + Length(LineEnding), 300));
  if FSrv.Version <> FVer then
  begin
    FVer := FSrv.Version;
    Reload;
    if FSelId <> '' then
      ShowDetail(FSelId);
  end;
  if FDirty and IsVisible then
    Fill;
end;

end.
