{ tNetKit – trang "Nhật ký thiết bị" (thẻ Giám sát): bật / tắt bộ nhận syslog & SNMP trap (tnk_logrecv), danh sách sự
  kiện mới nhất trên cùng (lọc chữ / mức / loại), chi tiết + cách xử lý theo quy tắc, hộp Cài đặt nhận nhật ký
  (cổng, nguồn được phép, community, người dùng SNMPv3, lưu trữ, cảnh báo, từ khoá), mở cổng tường lửa (xin quyền từng lần),
  gửi thử. Dữ liệu chỉ lưu trên máy này. }
unit tnk_logview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Clipbrd, Math, StrUtils,
  Menus, tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_menu, tnk_logrecv, tnk_admin;

type
  TDevLogPanel = class(TPanel)
  private
    FSrv: TLogServer;
    FAll: TLogEventArray;
    FShown: array of Integer;     // chỉ số trong FAll của từng dòng đang hiện
    FLastId: Int64;
    FVer: Integer;
    FDirty: Boolean;
    FAdmin: TAdminJob;
    FAdopted: Boolean;            // nhận lại bộ nhận đang chạy khi dựng lại cửa sổ (tnk_services)
    Dot: TPaintBox;
    LblState, LblStats: TLabel;
    BtnToggle, BtnCfg, BtnFw, BtnTest, BtnMore: TTnkButton;
    EFilter: TEdit;
    CLevel, CKind: TTnkCombo;
    Lv: TListView;
    MDetail: TMemo;
    MoreMenu: TTnkPopup;
    FBot: TPanel;
    procedure PanelResize(Sender: TObject);
    procedure DotPaint(Sender: TObject);
    procedure ToggleClick(Sender: TObject);
    procedure CfgClick(Sender: TObject);
    procedure FwClick(Sender: TObject);
    procedure TestClick(Sender: TObject);
    procedure MoreClick(Sender: TObject);
    procedure MoreFolder(Sender: TObject);
    procedure MoreCsv(Sender: TObject);
    procedure MoreCopy(Sender: TObject);
    procedure MoreReload(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure LoadHistory;
    procedure Fill;
    procedure UpdateState;
    procedure Say(const Msg: string);
    procedure StopServer;
  public
    Demo: Boolean;
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    { mở app: bật bộ nhận nếu đã bật trong cài đặt (hoặc bản mẫu) }
    procedure StartIfEnabled;
    procedure StartServer;
    procedure Tick;
    function Running: Boolean;
    function ShowConfig: Boolean;
  end;

implementation

uses
  tnk_brand, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_watch, tnk_dialogs, tnk_panels, tnk_hostview, tnk_services;

type
  { giữ bộ nhận + sự kiện đang hiện khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TLogPark = class
    Srv: TLogServer;
    Admin: TAdminJob;
    All: TLogEventArray;
    LastId: Int64;
    destructor Destroy; override;
  end;

const
  PARK_LOG = 'logview';  {noi18n}

destructor TLogPark.Destroy;
begin
  if Admin <> nil then
  begin
    Admin.WaitFor;
    Admin.Free;
  end;
  Srv.Free;
  inherited Destroy;
end;

{ ---------- hộp Cài đặt nhận nhật ký ---------- }

type
  TLogCfgDlg = class(TForm)
  public
    Hd: TTnkHeader;
    Ft: TPanel;
    Box: TScrollBox;
    W, Y: Integer;
    XSys, XTcp, XTrap, XAlert: TCheckBox;
    SSys, STrap, SKeep, SMax, SDedup: TTnkSpin;
    EBind, EAllow, EComm: TEdit;
    MUsers, MWatch, MMute: TMemo;
    CAlertLvl: TTnkCombo;
    function Lbl(const Txt: string; Muted: Boolean = False; Bold: Boolean = False): TLabel;
    function Chk(const Cap: string; X: Integer): TCheckBox;
    function Spin(X, AMin, AMax: Integer): TTnkSpin;
    function Edit(const AHint: string; X, AW: Integer): TEdit;
    function Memo(AH: Integer): TMemo;
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  end;

function TLogCfgDlg.Lbl(const Txt: string; Muted: Boolean; Bold: Boolean): TLabel;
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

function TLogCfgDlg.Chk(const Cap: string; X: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Parent := Box;
  Result.Caption := Cap;
  Result.SetBounds(X, Y + S(3), S(240), S(24));
end;

function TLogCfgDlg.Spin(X, AMin, AMax: Integer): TTnkSpin;
begin
  Result := TTnkSpin.Create(Self);
  Result.Parent := Box;
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.SetBounds(X, Y, S(130), S(28));
end;

function TLogCfgDlg.Edit(const AHint: string; X, AW: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Box;
  Result.TextHint := AHint;
  Result.SetBounds(X, Y, AW, S(28));
end;

function TLogCfgDlg.Memo(AH: Integer): TMemo;
begin
  Result := TMemo.Create(Self);
  Result.Parent := Box;
  Result.ScrollBars := ssAutoBoth;
  Result.WordWrap := False;
  Result.SetBounds(S(24), Y, W - S(60), AH);
  Inc(Y, AH + S(8));
end;

procedure TLogCfgDlg.OkClick(Sender: TObject);
var
  err: string;
begin
  if Trim(MUsers.Text) <> '' then
  begin
    ParseV3Users(MUsers.Text, err);
    if err <> '' then
    begin
      MessageDlg(AppName, err, mtWarning, [mbOK], 0);
      Exit;
    end;
  end;
  if (XSys.Checked and XTrap.Checked) and (SSys.Value = STrap.Value) then
  begin
    MessageDlg(AppName, _('Cổng syslog và cổng SNMP trap phải khác nhau.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  ModalResult := mrOk;
end;

procedure TLogCfgDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function EditLogConfig(AOwner: TComponent; St: TSettings): Boolean;
var
  f: TLogCfgDlg;
  x2, maxH: Integer;
  b: TTnkButton;
  l: TLabel;
begin
  f := TLogCfgDlg.CreateNew(AOwner, 1);
  try
    f.Caption := _('Cài đặt nhận nhật ký thiết bị');
    f.BorderStyle := bsDialog;
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    f.W := S(640);
    f.ClientWidth := f.W;
    f.Hd := TTnkHeader.Create(f);
    f.Hd.Parent := f;
    f.Hd.Align := alTop;
    f.Hd.Height := S(60);
    f.Hd.SubTitle := f.Caption;
    f.Ft := MakeFooter(f, f.W);
    f.Box := TScrollBox.Create(f);
    f.Box.Parent := f;
    f.Box.Align := alClient;
    f.Box.BorderStyle := bsNone;
    f.Box.Color := clWhite;
    f.Box.HorzScrollBar.Visible := False;
    f.Box.VertScrollBar.Tracking := True;
    f.Box.VertScrollBar.Increment := S(24);
    f.Y := S(14);
    x2 := S(270);
    f.Lbl(_('Cổng nhận'), False, True);
    f.XSys := f.Chk(_('Syslog – cổng'), S(24));
    f.SSys := f.Spin(S(170), 1, 65535);
    f.XTcp := f.Chk(_('nhận cả TCP'), S(316));
    Inc(f.Y, S(36));
    f.XTrap := f.Chk(_('SNMP trap – cổng'), S(24));
    f.STrap := f.Spin(S(170), 1, 65535);
    Inc(f.Y, S(36));
    l := f.Lbl(_('Địa chỉ nghe (0.0.0.0 = mọi card mạng)'), True);
    f.EBind := f.Edit('0.0.0.0', S(24), S(200));
    Inc(f.Y, S(34));
    f.Lbl(_('Cổng chuẩn: syslog 514, SNMP trap 162. Trên Linux / macOS cổng dưới 1024 cần quyền root – dùng 1514 / 1162 rồi cấu hình thiết bị gửi tới cổng đó.'), True);
    f.Lbl(_('Nguồn được phép'), False, True);
    f.EAllow := f.Edit(_('Trống = mọi IP nội bộ. VD 192.168.1.0/24, 10.0.0.1-10.0.0.50'), S(24), f.W - S(60));
    Inc(f.Y, S(34));
    f.Lbl(_('Gói từ địa chỉ khác bị bỏ, không lưu. Mỗi nguồn tối đa 300 gói / giây (chống ngập).'), True);
    f.Lbl(_('SNMP'), False, True);
    f.Lbl(_('Community v2c / v1 được chấp nhận (cách nhau dấu phẩy). Trống = nhận mọi community từ nguồn được phép. Nên đặt chuỗi riêng, không dùng "public".'), True);
    f.EComm := f.Edit(_('VD tnk-trap-2026'), S(24), f.W - S(60));
    Inc(f.Y, S(36));
    f.Lbl(_('Người dùng SNMPv3 (khuyên dùng – có xác thực và mã hoá). Mỗi dòng: tên;SHA|SHA-256;mật khẩu xác thực;AES|none;mật khẩu mã hoá'), True);
    f.MUsers := f.Memo(S(66));
    f.Lbl(_('Lưu trữ'), False, True);
    l := f.Lbl(_('Giữ (ngày)'));
    l.Width := S(140);
    f.Y := l.Top;
    f.SKeep := f.Spin(S(170), 1, 3650);
    l := TLabel.Create(f);
    l.Parent := f.Box;
    l.Caption := _('Tối đa (MB)');
    l.SetBounds(S(330), f.Y + S(4), S(100), S(22));
    f.SMax := f.Spin(S(440), 10, 100000);
    Inc(f.Y, S(40));
    f.Lbl(_('Cảnh báo'), False, True);
    f.XAlert := f.Chk(_('Gửi cảnh báo qua kênh đã cài (Telegram / email / webhook)'), S(24));
    f.XAlert.Width := f.W - S(60);
    Inc(f.Y, S(32));
    l := f.Lbl(_('Mức gửi'));
    l.Width := S(140);
    f.Y := l.Top;
    f.CAlertLvl := TTnkCombo.Create(f);
    f.CAlertLvl.Parent := f.Box;
    f.CAlertLvl.Style := csDropDownList;
    f.CAlertLvl.Items.Add(_('Chú ý trở lên'));
    f.CAlertLvl.Items.Add(_('Chỉ Nghiêm trọng'));
    f.CAlertLvl.SetBounds(S(170), f.Y, S(200), S(28));
    l := TLabel.Create(f);
    l.Parent := f.Box;
    l.Caption := _('Chống lặp (phút)');
    l.SetBounds(S(390), f.Y + S(4), S(120), S(22));
    f.SDedup := f.Spin(S(510), 0, 1440);
    f.SDedup.Width := S(100);
    Inc(f.Y, S(40));
    f.Lbl(_('Từ khoá cảnh báo thêm (mỗi dòng một từ; /biểu thức/ = regex):'), True);
    f.MWatch := f.Memo(S(52));
    f.Lbl(_('Bỏ qua – không cảnh báo (vẫn lưu):'), True);
    f.MMute := f.Memo(S(52));
    { khoảng đệm cuối để thanh cuộn tính đúng chiều cao nội dung }
    with TPanel.Create(f) do
    begin
      Parent := f.Box;
      BevelOuter := bvNone;
      ParentColor := True;
      SetBounds(0, f.Y, S(10), S(10));
    end;
    { cao vừa nội dung, tối đa 85% màn hình }
    maxH := Round(Screen.WorkAreaHeight * 0.85);
    f.ClientHeight := Min(f.Y + S(10) + f.Hd.Height + f.Ft.Height, maxH);
    // giá trị
    f.XSys.Checked := St.LogSyslogOn;
    f.XTcp.Checked := St.LogTcpOn;
    f.XTrap.Checked := St.LogTrapOn;
    f.SSys.Value := St.LogSyslogPort;
    f.STrap.Value := St.LogTrapPort;
    f.EBind.Text := St.LogBind;
    f.EAllow.Text := St.LogAllow;
    f.EComm.Text := Unprotect(St.LogCommunities);
    f.MUsers.Text := StringReplace(Unprotect(St.LogV3Users), '|', LineEnding, [rfReplaceAll]);
    f.SKeep.Value := St.LogKeepDays;
    f.SMax.Value := St.LogMaxMB;
    f.XAlert.Checked := St.LogAlertOn;
    f.CAlertLvl.ItemIndex := IfThen(St.LogAlertLevel >= 2, 1, 0);
    f.SDedup.Value := St.LogDedupMin;
    f.MWatch.Text := St.LogWatch;
    f.MMute.Text := St.LogMute;
    if x2 = 0 then;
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
        St.LogSyslogOn := f.XSys.Checked;
        St.LogTcpOn := f.XTcp.Checked;
        St.LogTrapOn := f.XTrap.Checked;
        St.LogSyslogPort := f.SSys.Value;
        St.LogTrapPort := f.STrap.Value;
        St.LogBind := IfThen(Trim(f.EBind.Text) = '', '0.0.0.0', Trim(f.EBind.Text));
        St.LogAllow := Trim(f.EAllow.Text);
        St.LogCommunities := Protect(Trim(f.EComm.Text));
        St.LogV3Users := Protect(Trim(f.MUsers.Text));
        St.LogKeepDays := f.SKeep.Value;
        St.LogMaxMB := f.SMax.Value;
        St.LogAlertOn := f.XAlert.Checked;
        St.LogAlertLevel := f.CAlertLvl.ItemIndex + 1;
        St.LogDedupMin := f.SDedup.Value;
        St.LogWatch := Trim(f.MWatch.Text);
        St.LogMute := Trim(f.MMute.Text);
      finally
        Store.Unlock;
      end;
      Store.Save;
      AuditLog('log-config', Format('syslog=%d trap=%d allow=%s', [St.LogSyslogPort, St.LogTrapPort, St.LogAllow]));  {noi18n}
    end;
  finally
    f.Free;
  end;
end;

{ ---------- trang ---------- }

const
  C_TIME = 0;

constructor TDevLogPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  pk: TLogPark;
  bar, fb, bt: TPanel;
  sp: TSplitter;
  x: Integer;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  { thanh trên: trạng thái + nút }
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
  BtnFw := MkBtn(Self, bar, _('Mở cổng tường lửa'), 'shield-check', bkLight, x, @FwClick);
  BtnFw.Hint := _('Cho phép thiết bị gửi tới cổng nhận (xin quyền quản trị một lần, chỉ mạng Domain / Riêng tư).');
  BtnFw.ShowHint := True;
  x := BtnFw.Left + BtnFw.Width + S(6);
  BtnTest := MkBtn(Self, bar, _('Gửi thử'), 'send', bkLight, x, @TestClick);
  BtnTest.Hint := _('Gửi một dòng syslog và một SNMP trap tới chính máy này để kiểm tra bộ nhận.');
  BtnTest.ShowHint := True;
  x := BtnTest.Left + BtnTest.Width + S(6);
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
  MoreMenu.Items.Add(NewItem(_('Mở thư mục nhật ký'), 0, False, True, @MoreFolder, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Xuất CSV (đang lọc)…'), 0, False, True, @MoreCsv, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Sao chép dòng đang chọn'), 0, False, True, @MoreCopy, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Đọc lại 7 ngày gần nhất'), 0, False, True, @MoreReload, 0, ''));
  MoreMenu.SetIcons(['folder-open', 'file-down', 'copy', '', 'refresh-cw']);
  { thanh lọc }
  fb := TPanel.Create(Self);
  fb.Parent := Self;
  fb.Align := alTop;
  fb.Height := S(44);
  fb.BevelOuter := bvNone;
  fb.Color := ClrBg;
  fb.Top := bar.Top + bar.Height + 1;
  EFilter := TEdit.Create(Self);
  EFilter.Parent := fb;
  EFilter.TextHint := _('Lọc: IP, tên thiết bị, nội dung, quy tắc…');
  EFilter.SetBounds(S(12), S(8), S(240), S(28));
  EFilter.OnChange := @FilterChange;
  CLevel := TTnkCombo.Create(Self);
  CLevel.Parent := fb;
  CLevel.Style := csDropDownList;
  CLevel.Items.Add(_('Mọi mức'));
  CLevel.Items.Add(_('Chú ý trở lên'));
  CLevel.Items.Add(_('Chỉ Nghiêm trọng'));
  CLevel.ItemIndex := 0;
  CLevel.SetBounds(S(262), S(6), S(160), S(30));
  CLevel.OnChange := @FilterChange;
  CKind := TTnkCombo.Create(Self);
  CKind.Parent := fb;
  CKind.Style := csDropDownList;
  CKind.Items.Add(_('Syslog & SNMP trap'));
  CKind.Items.Add(_('Chỉ syslog'));
  CKind.Items.Add(_('Chỉ SNMP trap'));
  CKind.ItemIndex := 0;
  CKind.SetBounds(S(432), S(6), S(176), S(30));
  CKind.OnChange := @FilterChange;
  LblStats := TLabel.Create(Self);
  LblStats.Parent := fb;
  LblStats.ShowAccelChar := False;
  LblStats.AutoSize := False;
  LblStats.Anchors := [akLeft, akTop, akRight];
  LblStats.SetBounds(S(622), S(6), fb.ClientWidth - S(632), S(30));
  LblStats.Layout := tlCenter;
  LblStats.Font.Color := ClrMuted;
  { chi tiết dưới cùng }
  bt := TPanel.Create(Self);
  bt.Parent := Self;
  bt.Align := alBottom;
  bt.Height := S(130);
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
  MDetail.Text := _('Bộ nhận syslog / SNMP trap: cấu hình router, switch, tường lửa, NAS, UPS, máy in… gửi nhật ký về IP máy này.') + ' ' +
    _('tNetKit phân loại sự kiện (cổng down, khởi động lại, đăng nhập sai, vòng lặp, nguồn / quạt, DHCP cạn…), gợi ý cách xử lý và gửi cảnh báo.');
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  sp.Height := S(5);
  sp.Top := bt.Top - 1;
  Lv := MkLv(Self, Self, [_('Thời gian'), _('Thiết bị'), _('Loại'), _('Mức'), _('Quy tắc'), _('Nội dung')],
    [140, 200, 90, 100, 220, 560]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
  Lv.OnCustomDrawItem := @LvDrawItem;
  l := nil;
  if l = nil then;
  pk := TLogPark(SvcTake(PARK_LOG));
  if pk <> nil then
  begin
    FSrv := pk.Srv;
    FAdmin := pk.Admin;
    FAll := pk.All;
    FLastId := pk.LastId;
    pk.Srv := nil;
    pk.Admin := nil;
    pk.Free;
    FAdopted := True;
    FVer := -1;
    FDirty := True;
  end;
  UpdateState;
end;

destructor TDevLogPanel.Destroy;
var
  pk: TLogPark;
begin
  if SvcRebuilding then
  begin
    pk := TLogPark.Create;
    pk.Srv := FSrv;
    pk.Admin := FAdmin;
    pk.All := FAll;
    pk.LastId := FLastId;
    FSrv := nil;
    FAdmin := nil;
    SvcPark(PARK_LOG, pk);
  end;
  StopServer;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

{ màn hình thấp: ô chi tiết nhỏ lại để danh sách còn chỗ }
procedure TDevLogPanel.PanelResize(Sender: TObject);
begin
  if FBot <> nil then
    FBot.Height := Max(S(64), Min(S(130), ClientHeight div 5));
end;

procedure TDevLogPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

function TDevLogPanel.Running: Boolean;
begin
  Result := (FSrv <> nil) and (FSrv.ListenText <> '');
end;

procedure TDevLogPanel.StopServer;
begin
  if FSrv <> nil then
  begin
    FreeAndNil(FSrv);
    if not Demo then
      AuditLog('log-server', 'stop');   {noi18n}
  end;
end;

procedure TDevLogPanel.LoadHistory;
var
  f: TLogFilter;
  ev: TLogEventArray;
  i: Integer;
begin
  if Demo then
    Exit;
  f := DefaultFilter;
  f.Days := 7;
  f.Max := 3000;
  ev := ReadLogs(f);
  SetLength(FAll, Length(ev));
  for i := 0 to High(ev) do
    FAll[High(ev) - i] := ev[i];    // cũ trước, mới sau
  FDirty := True;
end;

procedure TDevLogPanel.StartServer;
begin
  StopServer;
  FLastId := 0;
  FVer := -1;
  if Demo then
    FAll := nil;
  FSrv := TLogServer.Create(Store.Settings, Demo);
  if not Demo then
  begin
    if FSrv.ListenText <> '' then
    begin
      AuditLog('log-server', FSrv.ListenText);   {noi18n}
      Say(_('Đang nhận nhật ký thiết bị: ') + FSrv.ListenText);
    end
    else
      Say(_('Không mở được cổng nhận nhật ký: ') + FSrv.ErrorText);
  end;
  UpdateState;
end;

procedure TDevLogPanel.StartIfEnabled;
begin
  if FAdopted then
  begin
    FAdopted := False;   // bộ nhận vẫn chạy từ cửa sổ trước – không mở lại cổng, không đọc lại tệp
    Fill;
    Exit;
  end;
  LoadHistory;
  if Demo or Store.Settings.LogOn then
    StartServer
  else
    Fill;
end;

procedure TDevLogPanel.ToggleClick(Sender: TObject);
begin
  if FSrv <> nil then
  begin
    StopServer;
    Store.Settings.LogOn := False;
    Store.Save;
    Say(_('Đã tắt nhận nhật ký thiết bị.'));
  end
  else
  begin
    Store.Settings.LogOn := True;
    Store.Save;
    StartServer;
  end;
  UpdateState;
end;

function TDevLogPanel.ShowConfig: Boolean;
begin
  Result := EditLogConfig(Self, Store.Settings);
  if Result and (FSrv <> nil) then
    StartServer;     // áp dụng cổng / quy tắc mới
  UpdateState;
end;

procedure TDevLogPanel.CfgClick(Sender: TObject);
begin
  ShowConfig;
end;

procedure TDevLogPanel.FwClick(Sender: TObject);
var
  a: TAdminAction;
begin
  if FAdmin <> nil then
    Exit;
  a := ActLogPorts(Store.Settings.LogSyslogPort, Store.Settings.LogTrapPort, Store.Settings.LogTcpOn);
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

procedure TDevLogPanel.TestClick(Sender: TObject);
var
  err, comm: string;
  ok1, ok2: Boolean;
  sl: TStringList;
begin
  if not Running then
  begin
    MessageDlg(AppName, _('Bộ nhận chưa chạy – bấm BẬT NHẬN trước.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  if Demo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  comm := 'public';   {noi18n}
  sl := TStringList.Create;
  try
    ExtractStrings([',', ';', ' '], [], PChar(Unprotect(Store.Settings.LogCommunities)), sl);
    if sl.Count > 0 then
      comm := sl[0];
  finally
    sl.Free;
  end;
  ok1 := (not Store.Settings.LogSyslogOn) or
    SendTestSyslog($7F000001, Store.Settings.LogSyslogPort, False, _('Tin thử từ tNetKit'), err);
  ok2 := (not Store.Settings.LogTrapOn) or
    SendTestTrap($7F000001, Store.Settings.LogTrapPort, comm, _('Tin thử từ tNetKit'), err);
  if ok1 and ok2 then
    Say(_('Đã gửi thử tới 127.0.0.1 – dòng "Tin thử từ tNetKit" sẽ hiện trong danh sách.'))
  else
    Say(_('Gửi thử lỗi: ') + err);
end;

procedure TDevLogPanel.MoreClick(Sender: TObject);
var
  p: TPoint;
begin
  p := BtnMore.ClientToScreen(Point(0, BtnMore.Height));
  MoreMenu.PopUp(p.X, p.Y);
end;

procedure TDevLogPanel.MoreFolder(Sender: TObject);
begin
  ForceDirectories(LogDir);
  OpenDocument(LogDir);
end;

function CsvQ(const V: string): string;
begin
  Result := '"' + StringReplace(V, '"', '""', [rfReplaceAll]) + '"';
end;

procedure TDevLogPanel.MoreCsv(Sender: TObject);
var
  dlg: TSaveDialog;
  sl: TStringList;
  i: Integer;
  e: TLogEvent;
begin
  dlg := TSaveDialog.Create(Self);
  try
    dlg.DefaultExt := 'csv';  {noi18n}
    dlg.Filter := 'CSV (*.csv)|*.csv';  {noi18n}
    dlg.FileName := 'tnetkit-device-logs-' + FormatDateTime('yyyymmdd-hhnn', Now) + '.csv';  {noi18n}
    if not dlg.Execute then
      Exit;
    sl := TStringList.Create;
    try
      sl.Add('time,source,device,type,severity,rule,level,host,app,trap,message');  {noi18n}
      for i := 0 to High(FShown) do
      begin
        e := FAll[FShown[i]];
        sl.Add(CsvQ(FormatDateTime('yyyy"-"mm"-"dd hh":"nn":"ss', e.When)) + ',' + CsvQ(e.Src) + ',' + CsvQ(e.DevName) + ',' +
          CsvQ(IfThen(e.Kind = lkTrap, 'trap ' + e.Ver, 'syslog')) + ',' + CsvQ(SevName(e.Severity)) + ',' +  {noi18n}
          CsvQ(e.Rule) + ',' + IntToStr(e.Level) + ',' + CsvQ(e.Host) + ',' + CsvQ(e.App) + ',' + CsvQ(e.TrapName) + ',' +
          CsvQ(e.Msg));
      end;
      sl.WriteBOM := True;
      sl.SaveToFile(dlg.FileName, TEncoding.UTF8);
      Say(_('Đã xuất: ') + dlg.FileName);
    finally
      sl.Free;
    end;
  finally
    dlg.Free;
  end;
end;

procedure TDevLogPanel.MoreCopy(Sender: TObject);
var
  i: Integer;
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    for i := 0 to Lv.Items.Count - 1 do
      if Lv.Items[i].Selected and (i <= High(FShown)) then
        sl.Add(EventLine(FAll[FShown[i]]));
    if sl.Count > 0 then
    begin
      Clipboard.AsText := sl.Text;
      Say(_('Đã sao chép.'));
    end;
  finally
    sl.Free;
  end;
end;

procedure TDevLogPanel.MoreReload(Sender: TObject);
var
  keep: TLogEventArray;
begin
  if Demo then
    Exit;
  LoadHistory;
  if FSrv <> nil then
  begin
    keep := FSrv.Snapshot(0, 1);
    if Length(keep) > 0 then
      FLastId := keep[0].Id;
  end;
  Fill;
end;

procedure TDevLogPanel.FilterChange(Sender: TObject);
begin
  Fill;
end;

procedure TDevLogPanel.DotPaint(Sender: TObject);
var
  c: TColor;
begin
  if Running and (FSrv.ErrorText = '') then
    c := $0050AF4C
  else if Running then
    c := $0000A5FF
  else if (FSrv <> nil) then
    c := $004040E0
  else
    c := $00B0B0B0;
  Dot.Canvas.Brush.Color := ClrBg;
  Dot.Canvas.FillRect(Dot.ClientRect);
  Dot.Canvas.Brush.Color := c;
  Dot.Canvas.Pen.Color := c;
  Dot.Canvas.Ellipse(0, 0, Dot.Width, Dot.Height);
end;

procedure TDevLogPanel.UpdateState;
var
  st: TLogStats;
begin
  if FSrv = nil then
  begin
    LblState.Caption := _('Chưa bật – bấm BẬT NHẬN để nhận syslog / SNMP trap từ thiết bị.');
    BtnToggle.Caption := _('Bật nhận');
    BtnToggle.Icon := 'play';
    BtnToggle.Kind := bkPrimary;
  end
  else
  begin
    if FSrv.ListenText <> '' then
      LblState.Caption := _('Đang nhận: ') + FSrv.ListenText + IfThen(FSrv.ErrorText <> '', '  ·  ' + FSrv.ErrorText, '')
    else
      LblState.Caption := _('Không mở được cổng: ') + FSrv.ErrorText;
    BtnToggle.Caption := _('Tắt nhận');
    BtnToggle.Icon := 'square';
    BtnToggle.Kind := bkLight;
    st := FSrv.Stats;
    LblStats.Caption := Format(_('%d syslog · %d trap · %d cảnh báo · %d bị chặn / từ chối'),
      [st.Syslog, st.Traps, st.Alerts, st.Dropped + st.Bad]);
  end;
  BtnToggle.FitWidth;
  LblState.Hint := LblState.Caption;
  LblState.ShowHint := True;
  Dot.Invalidate;
end;

function KindText(const E: TLogEvent): string;
begin
  if E.Kind = lkTrap then
    Result := 'Trap ' + E.Ver   {noi18n}
  else
    Result := 'Syslog';         {noi18n}
end;

procedure TDevLogPanel.Fill;
var
  f: TLogFilter;
  i, n, selId: Integer;
  e: TLogEvent;
  it: TListItem;
  who, txt: string;
begin
  f := DefaultFilter;
  f.Text := Trim(EFilter.Text);
  f.MinLevel := CLevel.ItemIndex;
  f.Kind := CKind.ItemIndex - 1;
  selId := -1;
  if (Lv.Selected <> nil) and (Lv.Selected.Index <= High(FShown)) then
    selId := FAll[FShown[Lv.Selected.Index]].Id;
  SetLength(FShown, Length(FAll));
  n := 0;
  for i := High(FAll) downto 0 do
    if EventMatches(FAll[i], f) then
    begin
      FShown[n] := i;
      Inc(n);
      if n >= 2000 then
        Break;
    end;
  SetLength(FShown, n);
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to n - 1 do
    begin
      e := FAll[FShown[i]];
      it := Lv.Items.Add;
      if Trunc(e.When) = Date then
        it.Caption := FormatDateTime('hh":"nn":"ss', e.When)
      else
        it.Caption := FormatDateTime('dd"/"mm hh":"nn":"ss', e.When);
      who := e.Src;
      if e.DevName <> '' then
        who := who + ' · ' + e.DevName
      else if e.Host <> '' then
        who := who + ' · ' + e.Host;
      it.SubItems.Add(who);
      it.SubItems.Add(KindText(e));
      if e.Severity >= 0 then
        it.SubItems.Add(SevName(e.Severity))
      else
        it.SubItems.Add('');
      if e.Rule <> '' then
        it.SubItems.Add(RuleName(e.Rule))
      else
        it.SubItems.Add('');
      if e.Kind = lkTrap then
        txt := e.TrapName + IfThen(e.Msg <> '', '  ' + e.Msg, '')
      else
        txt := IfThen(e.App <> '', e.App + ': ', '') + e.Msg;
      it.SubItems.Add(Copy(txt, 1, 400));
      it.Data := Pointer(PtrUInt(e.Level));
      if e.Id = selId then
        it.Selected := True;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  FDirty := False;
  if FSrv = nil then
    LblStats.Caption := Format(_('%d sự kiện đã lưu (7 ngày)'), [Length(FAll)]);
end;

procedure TDevLogPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  e: TLogEvent;
  sl: TStringList;
  adv: string;
begin
  if not Selected or (Item = nil) or (Item.Index > High(FShown)) then
    Exit;
  e := FAll[FShown[Item.Index]];
  sl := TStringList.Create;
  try
    sl.Add(FormatDateTime('yyyy"-"mm"-"dd hh":"nn":"ss', e.When) + '  ·  ' + e.Src +
      IfThen(e.DevName <> '', ' (' + e.DevName + ')', '') + '  ·  ' + KindText(e) +
      IfThen(e.Severity >= 0, '  ·  ' + SevName(e.Severity) + ' (' + SevText(e.Severity) + ')', '') +
      IfThen(e.Facility >= 0, '  ·  ' + FacilityName(e.Facility), '') + '  ·  ' + LevelText(e.Level));
    if e.Rule <> '' then
      sl.Add(_('Quy tắc: ') + RuleName(e.Rule));
    if e.Kind = lkTrap then
      sl.Add('Trap: ' + e.TrapName + IfThen(e.TrapOid <> '', ' (' + e.TrapOid + ')', ''))   {noi18n}
    else if (e.Host <> '') or (e.App <> '') or (e.DevTime <> '') then
      sl.Add(_('Thiết bị ghi: ') + Trim(e.DevTime + ' ' + e.Host + ' ' + e.App));
    sl.Add(e.Msg);
    adv := RuleAdvice(e.Rule);
    if adv <> '' then
    begin
      sl.Add('');
      sl.Add(_('Cách xử lý: ') + adv);
    end;
    MDetail.Text := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TDevLogPanel.LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  case PtrUInt(Item.Data) of
    2: Sender.Canvas.Font.Color := $002020C0;
    1: Sender.Canvas.Font.Color := $00006CB0;
  else
    Sender.Canvas.Font.Color := ClrInk;
  end;
end;

procedure TDevLogPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  LvDrawItem(Sender, Item, State, DefaultDraw);
end;

procedure TDevLogPanel.Tick;
var
  ev: TLogEventArray;
  i, n: Integer;
  ok: Boolean;
  outp: string;
begin
  if (FAdmin <> nil) and FAdmin.Finished then
  begin
    FAdmin.WaitFor;
    ok := FAdmin.Ok;
    outp := Trim(FAdmin.Output);
    FreeAndNil(FAdmin);
    if ok then
      Say(_('Đã mở cổng tường lửa cho nhận nhật ký thiết bị.'))
    else
      Say(_('Không mở được cổng tường lửa: ') + Copy(outp, 1, 200));
  end;
  if FSrv = nil then
    Exit;
  if FSrv.Version <> FVer then
  begin
    FVer := FSrv.Version;
    ev := FSrv.Snapshot(FLastId, 0);
    if Length(ev) > 0 then
    begin
      n := Length(FAll);
      SetLength(FAll, n + Length(ev));
      for i := 0 to High(ev) do
      begin
        FAll[n + i] := ev[i];
        if (ev[i].Level >= 2) and not ev[i].Muted and not Demo then
          Say(Format(_('Nhật ký thiết bị: %s – %s'), [ev[i].Src, RuleName(ev[i].Rule)]));
      end;
      FLastId := ev[High(ev)].Id;
      { giữ tối đa 5000 sự kiện trong bộ nhớ – đầy đủ vẫn ở tệp }
      if Length(FAll) > 5000 then
        FAll := Copy(FAll, Length(FAll) - 4000, 4000);
      FDirty := True;
    end;
    UpdateState;
  end;
  if FDirty and IsVisible then
    Fill;
end;

end.
