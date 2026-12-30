{ tNetKit – Kho thiết bị › Sao lưu cấu hình (TCfgPanel): máy nhận TFTP / HTTP (lõi tnk_cfgbak), danh sách thiết bị đã gửi,
  phiên bản theo thời gian, xem thay đổi giữa 2 bản / nội dung (mặc định che mật khẩu), nhập tệp tay, lưu một bản ra tệp,
  lệnh mẫu cho thiết bị tự gửi, mở cổng tường lửa. Cấu hình đổi → cảnh báo akConfig qua OnAlerts.
  Chấm điểm theo chuẩn (tnk_cfgaudit): cột Điểm ở danh sách thiết bị / phiên bản, chế độ xem "Chấm điểm theo chuẩn". }
unit tnk_cfgview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_admin, tnk_watch, tnk_panels, tnk_cfgbak, tnk_cfgaudit;

type
  TCfgPanel = class(TPanel)
  private
    FDemo: Boolean;
    FCfg: TCfgCfg;
    FSrv: TCfgServer;
    FDevs: TCfgDevs;
    FVer: Integer;
    FPick: Boolean;        // bản mẫu: chọn dòng đầu khi đã hiện
    FAdmin: TAdminJob;
    FTimer: TTimer;
    FScores: TStringList;
    FVerBox: TPanel;       // khung Phiên bản (cao theo chỗ trống – màn hình thấp)  // điểm đã tính theo tệp phiên bản (khoá = tệp / thiết bị + chỉ số)
    BtnOn: TTnkButton;
    LblInfo: TLabel;
    LvDev, LvVer: TListView;
    CView: TTnkCombo;
    ChkMask: tnk_field.TCheckBox;
    MView: TMemo;
    procedure OnClick_(Sender: TObject);
    procedure SettingsClick(Sender: TObject);
    procedure FwClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure HowClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure RenameClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure DevSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure VerSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ViewChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure StartServer;
    procedure StopServer;
    procedure UpdateBtn;
    procedure Reload;
    procedure FillDevs;
    procedure FillVers;
    procedure ShowView;
    function CurDev: Integer;
    function CurVer: Integer;
    function VerScore(var D: TCfgDev; V: Integer): string;
    procedure Say(const Msg: string);
  protected
    procedure Resize; override;
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_pro, tnk_proform, tnk_formkit, tnk_hostview, tnk_services;

type
  { giữ máy nhận sao lưu cấu hình khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TCfgPark = class
    Srv: TCfgServer;
    Admin: TAdminJob;
    Ver: Integer;
    destructor Destroy; override;
  end;

const
  PARK_CFG = 'cfgview';  {noi18n}

destructor TCfgPark.Destroy;
begin
  if Admin <> nil then
  begin
    Admin.WaitFor;
    Admin.Free;
  end;
  if Srv <> nil then
  begin
    Srv.Terminate;
    Srv.WaitFor;
    Srv.Free;
  end;
  inherited Destroy;
end;

function MonoName: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Consolas';  {noi18n}
  {$ELSE}
  Result := 'DejaVu Sans Mono';  {noi18n}
  {$ENDIF}
end;

function SmallBtn(AOwner: TComponent; P: TWinControl; const AIcon, AHint: string; X: Integer; Ev: TNotifyEvent): TTnkButton;
begin
  Result := MkBtn(AOwner, P, '', AIcon, bkLight, X, Ev);
  Result.IconOnly := True;
  Result.Width := S(36);
  Result.Hint := AHint;
  Result.ShowHint := True;
end;

constructor TCfgPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, lp, vb, rp: TPanel;
  pk: TCfgPark;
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
  FCfg := LoadCfgCfg;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnOn := MkBtn(Self, bar, _('Bật nhận'), 'play', bkPrimary, S(12), @OnClick_);
  BtnOn.Upper := True;
  BtnOn.FitWidth;
  x := BtnOn.Left + BtnOn.Width + S(6);
  b := MkBtn(Self, bar, _('Cách gửi từ thiết bị'), 'circle-help', bkLight, x, @HowClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Nhập tệp…'), 'upload', bkLight, x, @ImportClick);
  b.Hint := _('Nhập bản sao lưu tải từ giao diện web của thiết bị (pfSense, OpenWrt, router gia đình…).');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'settings-2', _('Cài đặt máy nhận'), x, @SettingsClick);
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'brick-wall', _('Mở cổng tường lửa'), x, @FwClick);
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'save', _('Lưu bản đang chọn ra tệp (nội dung gốc)'), x, @SaveClick);
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'pencil', _('Đặt tên thiết bị'), x, @RenameClick);
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'trash-2', _('Xoá mọi bản sao lưu của thiết bị'), x, @DelClick);
  x := b.Left + b.Width + S(6);
  b := SmallBtn(Self, bar, 'copy', _('Sao chép phần đang xem'), x, @CopyClick);
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := b.Left + b.Width + S(14);
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  // trái: thiết bị + phiên bản
  lp := TPanel.Create(Self);
  lp.Parent := Self;
  lp.Align := alLeft;
  lp.Width := S(480);
  lp.BevelOuter := bvNone;
  lp.Color := ClrBg;
  vb := TPanel.Create(Self);
  vb.Parent := lp;
  vb.Align := alBottom;
  vb.Height := S(240);
  vb.BevelOuter := bvNone;
  vb.Color := ClrBg;
  FVerBox := vb;
  l := TLabel.Create(Self);
  l.Parent := vb;
  l.Align := alTop;
  l.Caption := _('Phiên bản (mới nhất trên cùng)');
  l.Font.Style := [fsBold];
  l.BorderSpacing.Left := S(12);
  l.BorderSpacing.Top := S(6);
  l.ShowAccelChar := False;
  LvVer := MkLv(Self, vb, [_('Lúc'), _('Nhận qua'), _('Kích thước'), _('Thay đổi'), _('Điểm')], [116, 76, 80, 90, 64]);
  LvVer.Parent.BorderSpacing.Around := S(8);
  LvVer.OnSelectItem := @VerSelect;
  LvDev := MkLv(Self, lp, [_('Thiết bị'), _('IP'), _('Bản'), _('Đổi lần cuối'), _('Nhận lần cuối'), _('Điểm')], [98, 90, 34, 86, 86, 64]);
  LvDev.Parent.BorderSpacing.Around := S(8);
  LvDev.OnSelectItem := @DevSelect;
  // phải: xem
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alClient;
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  vb := TPanel.Create(Self);
  vb.Parent := rp;
  vb.Align := alTop;
  vb.Height := S(44);
  vb.BevelOuter := bvNone;
  vb.Color := ClrBg;
  CView := TTnkCombo.Create(Self);
  CView.Parent := vb;
  CView.Items.Add(_('Thay đổi so với bản trước'));
  CView.Items.Add(_('Nội dung bản này'));
  CView.Items.Add(_('Chấm điểm theo chuẩn'));
  CView.ItemIndex := 0;
  CView.SetBounds(S(8), S(6), S(240), S(30));
  CView.OnChange := @ViewChange;
  ChkMask := tnk_field.TCheckBox.Create(Self);
  ChkMask.Parent := vb;
  ChkMask.Caption := _('Che mật khẩu / khoá');
  ChkMask.Hint := _('Che mật khẩu, community SNMP, khoá chia sẻ trước khi hiện – tệp gốc không đổi.');
  ChkMask.ShowHint := True;
  ChkMask.Checked := True;
  ChkMask.SetBounds(S(262), S(11), S(220), S(24));
  ChkMask.OnChange := @ViewChange;
  MView := TMemo.Create(Self);
  MView.Parent := rp;
  MView.Align := alClient;
  MView.ReadOnly := True;
  MView.WordWrap := False;
  MView.ScrollBars := ssAutoBoth;
  MView.Font.Name := MonoName;
  MView.Font.Size := FS(9);
  MView.BorderSpacing.Around := S(8);
  FScores := TStringList.Create;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 500;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  Reload;
  pk := TCfgPark(SvcTake(PARK_CFG));
  if pk <> nil then
  begin
    FSrv := pk.Srv;   // máy nhận vẫn chạy từ cửa sổ trước – StartServer bên dưới bỏ qua
    FAdmin := pk.Admin;
    FVer := pk.Ver;
    pk.Srv := nil;
    pk.Admin := nil;
    pk.Free;
  end;
  if FCfg.On and not FDemo then
    StartServer;
  UpdateBtn;
  FPick := FDemo;
  { chụp ảnh bản mẫu: TNK_CFGVIEW=0..2 (2 = Chấm điểm theo chuẩn) }
  if FDemo and (StrToIntDef(GetEnvironmentVariable('TNK_CFGVIEW'), -1) in [0..2]) then  {noi18n}
    CView.ItemIndex := StrToIntDef(GetEnvironmentVariable('TNK_CFGVIEW'), 0);  {noi18n}
end;

{ màn hình thấp (1280×620): chia đôi chỗ cho danh sách thiết bị và phiên bản }
procedure TCfgPanel.Resize;
begin
  inherited Resize;
  if FVerBox <> nil then
    FVerBox.Height := EnsureRange((Height - S(50)) div 2, S(120), S(240));
end;

destructor TCfgPanel.Destroy;
var
  pk: TCfgPark;
begin
  if SvcRebuilding then
  begin
    pk := TCfgPark.Create;
    pk.Srv := FSrv;
    pk.Admin := FAdmin;
    pk.Ver := FVer;
    FSrv := nil;
    FAdmin := nil;
    SvcPark(PARK_CFG, pk);
  end;
  FScores.Free;
  StopServer;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

procedure TCfgPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

function TCfgPanel.CurDev: Integer;
begin
  if (LvDev.Selected = nil) then
    Result := -1
  else
    Result := PtrInt(LvDev.Selected.Data);
  if Result > High(FDevs) then
    Result := -1;
end;

function TCfgPanel.CurVer: Integer;
begin
  if LvVer.Selected = nil then
    Result := 0
  else
    Result := LvVer.Selected.Index;
end;

{ "75 · B" – điểm chấm cấu hình của bản V (nhớ theo tệp: bản đã lưu không đổi) }
function TCfgPanel.VerScore(var D: TCfgDev; V: Integer): string;
var
  key: string;
  a: TCfgAudit;
begin
  key := IfThen(D.Vers[V].FileName <> '', D.Vers[V].FileName, D.Key + '#' + IntToStr(V));
  Result := FScores.Values[key];
  if Result <> '' then
    Exit;
  LoadVer(D.Vers[V]);
  a := AuditConfig(D.Vers[V].Data);
  if a.Score < 0 then
    Result := '–'
  else
    Result := IntToStr(a.Score) + ' · ' + a.Grade;
  FScores.Values[key] := Result;
end;

procedure TCfgPanel.Reload;
begin
  FDevs := LoadCfgDevs;
  if (Length(FDevs) = 0) and FDemo then
    FDevs := DemoCfgDevs;
  FillDevs;
end;

procedure TCfgPanel.FillDevs;
var
  i, keep: Integer;
  it: TListItem;
  key: string;
begin
  key := '';
  if CurDev >= 0 then
    key := FDevs[CurDev].Key;
  keep := -1;
  LvDev.Items.BeginUpdate;
  try
    LvDev.Items.Clear;
    for i := 0 to High(FDevs) do
    begin
      it := LvDev.Items.Add;
      it.Caption := IfThen(FDevs[i].Name <> '', FDevs[i].Name, '–');
      it.SubItems.Add(FDevs[i].Ip);
      it.SubItems.Add(IntToStr(Length(FDevs[i].Vers)));
      it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', FDevs[i].LastChange));  {noi18n}
      it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', FDevs[i].LastSeen));  {noi18n}
      if Length(FDevs[i].Vers) > 0 then
        it.SubItems.Add(VerScore(FDevs[i], 0))
      else
        it.SubItems.Add('');
      it.Data := Pointer(PtrInt(i));
      if (key <> '') and (FDevs[i].Key = key) then
        keep := i;
    end;
  finally
    LvDev.Items.EndUpdate;
  end;
  if keep >= 0 then
    LvDev.Items[keep].Selected := True
  else
    FillVers;
end;

procedure TCfgPanel.FillVers;
var
  d, i: Integer;
  it: TListItem;
begin
  LvVer.Items.BeginUpdate;
  try
    LvVer.Items.Clear;
    d := CurDev;
    if d >= 0 then
      for i := 0 to High(FDevs[d].Vers) do
      begin
        it := LvVer.Items.Add;
        it.Caption := FormatDateTime('dd"/"mm"/"yyyy hh:nn', FDevs[d].Vers[i].When);  {noi18n}
        it.SubItems.Add(UpperCase(FDevs[d].Vers[i].Via));
        { cỡ theo tệp, +/− từ meta.json – không đọc nội dung mọi bản (bản mẫu: Data có sẵn) }
        if FDevs[d].Vers[i].FileName <> '' then
          it.SubItems.Add(FormatFloat('#,##0', FDevs[d].Vers[i].Size) + ' B')  {noi18n}
        else
          it.SubItems.Add(FormatFloat('#,##0', Length(FDevs[d].Vers[i].Data)) + ' B');  {noi18n}
        if i < High(FDevs[d].Vers) then
        begin
          EnsureVerDiff(FDevs[d], i);   // bản cũ chưa có trong meta: tính một lần rồi ghi lại
          it.SubItems.Add(Format('+%d / −%d', [FDevs[d].Vers[i].Added, FDevs[d].Vers[i].Removed]));  {noi18n}
        end
        else
          it.SubItems.Add(_('bản đầu tiên'));
        it.SubItems.Add(VerScore(FDevs[d], i));
      end;
  finally
    LvVer.Items.EndUpdate;
  end;
  if LvVer.Items.Count > 0 then
    LvVer.Items[0].Selected := True
  else
    ShowView;
end;

procedure TCfgPanel.ShowView;
var
  d, v, ad, rm: Integer;
  txt: string;
  pts: TCfgScorePoints;
begin
  d := CurDev;
  if d < 0 then
  begin
    MView.Lines.Text := IfThen(Length(FDevs) = 0,
      _('Chưa có bản sao lưu nào. Bấm BẬT NHẬN rồi cấu hình router / switch tự gửi cấu hình về máy này (nút Cách gửi từ thiết bị), hoặc Nhập tệp….') + LineEnding + LineEnding +
      _('tNetKit không đăng nhập vào thiết bị và không lưu mật khẩu thiết bị. Mỗi lần nội dung đổi được giữ thành một phiên bản – xem lại ai đổi gì, khôi phục khi thiết bị hỏng.'), '');
    Exit;
  end;
  v := CurVer;
  if v > High(FDevs[d].Vers) then
    Exit;
  LoadVer(FDevs[d].Vers[v]);
  { chấm điểm: chữ dài → xuống dòng; thay đổi / nội dung: giữ nguyên dòng cấu hình }
  MView.WordWrap := CView.ItemIndex = 2;
  if MView.WordWrap then
    MView.ScrollBars := ssAutoVertical
  else
    MView.ScrollBars := ssAutoBoth;
  if CView.ItemIndex = 2 then
  begin
    { chấm điểm theo chuẩn – chỉ phân tích bản đã lưu, bằng chứng luôn che mật khẩu }
    txt := CfgAuditText(AuditConfig(FDevs[d].Vers[v].Data), Format(_('Chấm điểm cấu hình – %s · bản %s'),
      [IfThen(FDevs[d].Name <> '', FDevs[d].Name, FDevs[d].Ip), FormatDateTime('dd"/"mm"/"yyyy hh:nn', FDevs[d].Vers[v].When)]), False);  {noi18n}
    pts := CfgScoreHistory(FDevs[d], 20);
    if Length(pts) > 1 then
      txt := txt + LineEnding + _('Điểm theo phiên bản (mới nhất trước): ') + CfgScoreHistoryText(pts);
    MView.Lines.Text := txt;
    MView.SelStart := 0;
    Exit;
  end;
  if (CView.ItemIndex = 0) and (v < High(FDevs[d].Vers)) then
  begin
    LoadVer(FDevs[d].Vers[v + 1]);
    txt := CfgDiff(FDevs[d].Vers[v + 1].Data, FDevs[d].Vers[v].Data, ChkMask.Checked, ad, rm);
    txt := FormatDateTime('dd"/"mm"/"yyyy hh:nn', FDevs[d].Vers[v + 1].When) + ' → ' +  {noi18n}
      FormatDateTime('dd"/"mm"/"yyyy hh:nn', FDevs[d].Vers[v].When) + LineEnding +  {noi18n}
      Format(_('thêm %d dòng, bỏ %d dòng (dòng tự đổi theo giờ không tính).'), [ad, rm]) + LineEnding + LineEnding +
      IfThen(txt <> '', txt, _('Không có khác biệt.'));
  end
  else
  begin
    txt := FDevs[d].Vers[v].Data;
    if ChkMask.Checked then
      txt := MaskSecrets(txt);
    if (CView.ItemIndex = 0) then
      txt := _('Bản đầu tiên – chưa có gì để so sánh. Nội dung:') + LineEnding + LineEnding + txt;
  end;
  MView.Lines.Text := txt;
  MView.SelStart := 0;
end;

procedure TCfgPanel.DevSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillVers;
end;

procedure TCfgPanel.VerSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    ShowView;
end;

procedure TCfgPanel.ViewChange(Sender: TObject);
begin
  ShowView;
end;

procedure TCfgPanel.StartServer;
begin
  if FSrv <> nil then
    Exit;
  FSrv := TCfgServer.Create(FCfg);
  FSrv.Start;
  FVer := 0;
  if FSrv.Err <> '' then
    Say(_('Máy nhận sao lưu cấu hình: ') + FSrv.Err);
  AuditLog('cfg-backup', Format('on tftp %d http %d', [FCfg.TftpPort, FCfg.HttpPort]));  {noi18n}
end;

procedure TCfgPanel.StopServer;
begin
  if FSrv = nil then
    Exit;
  FSrv.Terminate;
  FSrv.WaitFor;
  FreeAndNil(FSrv);
  AuditLog('cfg-backup', 'off');  {noi18n}
end;

procedure TCfgPanel.UpdateBtn;
var
  ips: string;
  ifs: TNetIfaceArray;
  i: Integer;
begin
  if (FSrv <> nil) or FDemo then
  begin
    BtnOn.Caption := _('Tắt nhận');
    BtnOn.Kind := bkLight;
    ips := '';
    if FDemo then
      ips := '192.168.1.10'  {noi18n}
    else
    begin
      ifs := ListIfaces;
      for i := 0 to High(ifs) do
        if (ifs[i].Ip <> 0) and IsPrivateIp(ifs[i].Ip) then
          ips := ips + IfThen(ips <> '', ', ', '') + IpToStr(ifs[i].Ip);
    end;
    LblInfo.Caption := Format(_('Đang nhận tại %s'), [ips]);
    LblInfo.Hint := Format('TFTP UDP %d · HTTP TCP %d', [FCfg.TftpPort, FCfg.HttpPort]);  {noi18n}
    LblInfo.ShowHint := True;
    LblInfo.Font.Color := ClrMuted;
    if (FSrv <> nil) and (FSrv.Err <> '') then
    begin
      LblInfo.Caption := LblInfo.Caption + ' · ' + FSrv.Err;
      LblInfo.Font.Color := ClrWarn;
    end;
  end
  else
  begin
    BtnOn.Caption := _('Bật nhận');
    BtnOn.Kind := bkPrimary;
    LblInfo.Caption := _('Máy nhận đang tắt.') + IfThen(not ProAllowed(pfConfigBackup),
      ' ' + Format(_('Miễn phí %d thiết bị.'), [FREE_CFGDEVS]), '');
    LblInfo.Font.Color := ClrMuted;
  end;
  BtnOn.FitWidth;
end;

procedure TCfgPanel.OnClick_(Sender: TObject);
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  if FSrv = nil then
    StartServer
  else
    StopServer;
  FCfg.On := FSrv <> nil;
  SaveCfgCfg(FCfg);
  UpdateBtn;
end;

procedure TCfgPanel.SettingsClick(Sender: TObject);
var
  f: TKitDlg;
  sT, sH: TTnkSpin;
  eTok: TEdit;
  was: Boolean;
begin
  f := TKitDlg.Make(Self, _('Máy nhận sao lưu cấu hình'), 600);
  try
    sT := f.Spin(_('Cổng TFTP (UDP)'), 0, 65535, FCfg.TftpPort);
    sH := f.Spin(_('Cổng HTTP (TCP)'), 0, 65535, FCfg.HttpPort);
    eTok := f.Edit(_('Mã X-Tnk-Token'), _('Thiết bị gửi qua HTTP phải kèm mã này'), FCfg.Token);
    f.Lbl(_('TFTP chuẩn dùng cổng 69 – hầu hết router / switch không đổi được cổng đích.') + ' ' +
      _('Trên Linux / macOS cổng dưới 1024 cần quyền quản trị: đặt cổng khác (VD 6969) rồi chuyển cổng, hoặc chỉ dùng HTTP. Đặt 0 để tắt một kiểu nhận.'), True);
    f.Lbl(_('TFTP không mã hoá, không xác thực – chỉ bật trong mạng quản trị tin cậy. Máy nhận chỉ nhận ghi, không bao giờ phát tệp ra, và chỉ nhận từ địa chỉ trong phạm vi cho phép.'), True);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    FCfg.TftpPort := sT.Value;
    FCfg.HttpPort := sH.Value;
    if Trim(eTok.Text) <> '' then
      FCfg.Token := Trim(eTok.Text);
    if not FDemo then
      SaveCfgCfg(FCfg);
    was := FSrv <> nil;
    if was then
    begin
      StopServer;
      StartServer;
    end;
    UpdateBtn;
  finally
    f.Free;
  end;
end;

procedure TCfgPanel.FwClick(Sender: TObject);
var
  a: TAdminAction;
begin
  if FAdmin <> nil then
    Exit;
  a := ActCfgPorts(FCfg.TftpPort, FCfg.HttpPort);
  if not a.Supported then
  begin
    MessageDlg(a.Title + LineEnding + a.Note, mtInformation, [mbOK], 0);
    Exit;
  end;
  if not ConfirmAction(Self, a) then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  FAdmin := TAdminJob.Create(a);
  Say(Format(_('Đang thực hiện: %s…'), [a.Title]));
end;

procedure TCfgPanel.HowClick(Sender: TObject);
var
  f: TKitDlg;
  ips: string;
  ifs: TNetIfaceArray;
  i: Integer;
  m: TMemo;
begin
  ips := '';
  if not FDemo then
  begin
    ifs := ListIfaces;
    for i := 0 to High(ifs) do
      if (ips = '') and (ifs[i].Ip <> 0) and IsPrivateIp(ifs[i].Ip) then
        ips := IpToStr(ifs[i].Ip);
  end;
  f := TKitDlg.Make(Self, _('Cách gửi cấu hình từ thiết bị'), 760);
  try
    m := f.Memo('', S(440), CfgHowTo(ips, FCfg));
    m.Font.Name := MonoName;
    m.Font.Size := FS(9);
    m.WordWrap := False;
    m.ScrollBars := ssAutoBoth;
    f.Run(_('Đóng'), 'check');
  finally
    f.Free;
  end;
end;

procedure TCfgPanel.ImportClick(Sender: TObject);
var
  od: TOpenDialog;
  dev, nm, msg: string;
  f: TKitDlg;
  eIp, eName: TEdit;
  ad, rm: Integer;
  r: TCfgStore;
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  od := TOpenDialog.Create(Self);
  try
    od.Title := _('Chọn tệp sao lưu cấu hình');
    if not od.Execute then
      Exit;
    dev := '';
    nm := ChangeFileExt(ExtractFileName(od.FileName), '');
    if CurDev >= 0 then
    begin
      dev := FDevs[CurDev].Ip;
      nm := FDevs[CurDev].Name;
    end;
    f := TKitDlg.Make(Self, _('Nhập tệp sao lưu'), 520);
    try
      eIp := f.Edit(_('IP thiết bị'), '192.168.1.1', dev);  {noi18n}
      eName := f.Edit(_('Tên thiết bị'), '', nm);
      f.Lbl(ExtractFileName(od.FileName), True);
      if not f.Run(_('Nhập'), 'upload') then
        Exit;
      dev := Trim(eIp.Text);
      nm := Trim(eName.Text);
    finally
      f.Free;
    end;
    if dev = '' then
      dev := nm;
    if dev = '' then
      Exit;
    r := StoreConfig(dev, nm, 'file', ReadText(od.FileName), ad, rm, msg);  {noi18n}
    AuditLog('cfg-backup', 'import ' + dev + ' ' + ExtractFileName(od.FileName) + ': ' + CfgStoreName(r));  {noi18n}
    if r = csRefused then
    begin
      if not ProAllowed(pfConfigBackup) then
        ProLockedDlg(pfConfigBackup)
      else
        MessageDlg(msg, mtWarning, [mbOK], 0);
      Exit;
    end;
    Say(msg);
    Reload;
  finally
    od.Free;
  end;
end;

function FileSafe(const S: string): string;
var
  i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] in ['\', '/', ':', '*', '?', '"', '<', '>', '|', ' '] then
      Result[i] := '_';
end;

procedure TCfgPanel.SaveClick(Sender: TObject);
var
  sd: TSaveDialog;
  d, v: Integer;
begin
  d := CurDev;
  if d < 0 then
    Exit;
  v := CurVer;
  LoadVer(FDevs[d].Vers[v]);
  sd := TSaveDialog.Create(Self);
  try
    sd.FileName := FileSafe(IfThen(FDevs[d].Name <> '', FDevs[d].Name, FDevs[d].Ip)) + FormatDateTime('"-"yyyymmdd"-"hhnn', FDevs[d].Vers[v].When) + '.cfg';  {noi18n}
    if not sd.Execute then
      Exit;
    WriteText(sd.FileName, FDevs[d].Vers[v].Data);
    AuditLog('cfg-backup', 'save ' + FDevs[d].Ip + ' → ' + sd.FileName);  {noi18n}
    Say(_('Đã lưu: ') + sd.FileName);
  finally
    sd.Free;
  end;
end;

procedure TCfgPanel.RenameClick(Sender: TObject);
var
  d: Integer;
  nm: string;
begin
  d := CurDev;
  if (d < 0) or FDemo then
    Exit;
  nm := FDevs[d].Name;
  if not InputQuery(_('Đặt tên thiết bị'), _('Tên'), nm) then
    Exit;
  RenameCfgDev(FDevs[d].Key, nm);
  Reload;
end;

procedure TCfgPanel.DelClick(Sender: TObject);
var
  d: Integer;
begin
  d := CurDev;
  if (d < 0) or FDemo then
    Exit;
  if MessageDlg(Format(_('Xoá mọi bản sao lưu cấu hình của %s (%d phiên bản)?'), [FDevs[d].Ip, Length(FDevs[d].Vers)]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  DeleteCfgDev(FDevs[d].Key);
  Reload;
end;

procedure TCfgPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := MView.Lines.Text;
  Say(_('Đã sao chép.'));
end;

procedure TCfgPanel.TimerTick(Sender: TObject);
var
  ok: Boolean;
  outp: string;
  al: TAlertArray;
  ev: TCfgEvents;
begin
  if (FAdmin <> nil) and FAdmin.Finished then
  begin
    FAdmin.WaitFor;
    ok := FAdmin.Ok;
    outp := Trim(FAdmin.Output);
    FreeAndNil(FAdmin);
    if ok then
      Say(_('Đã mở cổng tường lửa cho máy nhận sao lưu cấu hình.'))
    else
      Say(_('Không mở được cổng tường lửa: ') + Copy(outp, 1, 200));
  end;
  if FPick and IsVisible and (LvDev.Items.Count > 0) then
  begin
    FPick := False;
    LvDev.Items[0].Selected := True;
  end;
  if (FSrv = nil) or (FSrv.Version = FVer) then
    Exit;
  FVer := FSrv.Version;
  ev := FSrv.Events;
  if Length(ev) > 0 then
  begin
    Say(Format('%s %s (%s): %s', [_('Cấu hình'), IfThen(ev[0].Name <> '', ev[0].Name, ev[0].Ip), UpperCase(ev[0].Via), ev[0].Note]));  {noi18n}
    if (ev[0].Res = csRefused) and not ProAllowed(pfConfigBackup) then
      LblInfo.Caption := ProLockedMsg(pfConfigBackup);
  end;
  al := FSrv.TakeAlerts;
  if (Length(al) > 0) and Assigned(OnAlerts) then
    OnAlerts(al, _('Sao lưu cấu hình'));
  Reload;
end;

end.
