{ tNetKit – trang Máy này › Wi-Fi đã lưu (TWifiProfPanel): hồ sơ Wi-Fi của máy này, đánh giá an toàn, lịch sử kết nối,
  HIỆN / CHÉP mật khẩu (che sẵn, tự che lại sau 30 giây, tự xoá clipboard sau 30 giây), mã QR Wi-Fi, in thẻ Wi-Fi khách,
  quên mạng (qua tnk_admin – hỏi lại, hiện đúng lệnh). Mật khẩu không bao giờ ghi vào audit.log. Lõi: tnk_wifiprof. }
unit tnk_wifiprofview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Clipbrd, Menus, Math, StrUtils,
  LCLIntf, tnk_types, tnk_ui, tnk_menu, tnk_qr, tnk_admin, tnk_wifiprof;

type
  TWpThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Profs: TWifiProfiles;
    Sess: TWifiSessions;
    Err, SessErr: string;
    Ok: Boolean;
  end;

  TWifiProfPanel = class(TPanel)
  private
    FProfs: TWifiProfiles;
    FSess: TWifiSessions;
    FDemo, FLoaded: Boolean;
    FThread: TWpThread;
    FTimer: TTimer;
    FKey, FKeyFor: string;      // khoá đang hiện (chỉ trong bộ nhớ, xoá khi đổi dòng / hết giờ)
    FKeyAt, FClipAt: QWord;
    FClipText: string;
    FQr: TQrMatrix;
    FAdmin: TAdminJob;
    FAdminKind: Integer;        // 1 quên mạng · 2 đọc khoá
    FAdminFor: string;
    FPendingCopy: Boolean;
    BtnRefresh, BtnShow, BtnCopy, BtnCard, BtnForget: TTnkButton;
    LblInfo, LblSsid, LblKey: TLabel;
    Lv: TListView;
    Pb: TPaintBox;
    MInfo: TMemo;
    CardMenu: TTnkPopup;
    procedure RefreshClick(Sender: TObject);
    procedure ShowClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure CardClick(Sender: TObject);
    procedure CardPick(Sender: TObject);
    procedure ForgetClick(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure TimerTick(Sender: TObject);
    procedure QrPaint(Sender: TObject);
    procedure Load;
    procedure Fill;
    procedure FillDetail;
    function Sel: Integer;
    procedure SelectProf(I: Integer);
    function GetKey(I: Integer; out Key: string): Boolean;
    procedure HideKey;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    procedure EnsureLoaded;
  end;

implementation

uses
  tnk_i18n, tnk_sys, tnk_model, tnk_panels, tnk_hostview, tnk_pro, tnk_proform;

const
  KEY_SHOW_MS = 30000;
  CLIP_MS = 30000;

procedure TWpThread.Execute;
begin
  try
    Ok := ListWifiProfiles(Profs, Err, True);
    if Ok then
    begin
      ListWifiSessions(Sess, SessErr);
      MergeSessions(Profs, Sess);
    end;
  except
    on E: Exception do
    begin
      // lỗi bất ngờ: báo lỗi thay vì danh sách trống không lời giải thích
      Ok := False;
      Err := E.Message;
    end;
  end;
end;

constructor TWifiProfPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp: TPanel;
  x: Integer;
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
  BtnRefresh := MkBtn(Self, bar, '', 'refresh-cw', bkLight, S(12), @RefreshClick);
  BtnRefresh.IconOnly := True;
  BtnRefresh.Width := S(36);
  BtnRefresh.Hint := _('Đọc lại');
  BtnRefresh.ShowHint := True;
  x := BtnRefresh.Left + BtnRefresh.Width + S(6);
  BtnShow := MkBtn(Self, bar, _('Hiện mật khẩu'), 'eye', bkPrimary, x, @ShowClick);
  BtnShow.Upper := True;
  BtnShow.FitWidth;
  BtnShow.Hint := Format(_('Hiện mật khẩu của mạng đang chọn trong %d giây rồi tự che lại.'), [KEY_SHOW_MS div 1000]);
  BtnShow.ShowHint := True;
  x := BtnShow.Left + BtnShow.Width + S(6);
  BtnCopy := MkBtn(Self, bar, _('Chép mật khẩu'), 'clipboard-copy', bkLight, x, @CopyClick);
  BtnCopy.Hint := Format(_('Chép vào clipboard, tự xoá sau %d giây.'), [CLIP_MS div 1000]);
  BtnCopy.ShowHint := True;
  x := BtnCopy.Left + BtnCopy.Width + S(6);
  BtnCard := MkBtn(Self, bar, _('In thẻ Wi-Fi…'), 'printer', bkLight, x, @CardClick);
  BtnCard.Hint := _('Thẻ Wi-Fi khách: tên mạng, mật khẩu, mã QR quét bằng camera điện thoại.');
  BtnCard.ShowHint := True;
  x := BtnCard.Left + BtnCard.Width + S(6);
  BtnForget := MkBtn(Self, bar, _('Quên mạng'), 'trash-2', bkLight, x, @ForgetClick);
  x := BtnForget.Left + BtnForget.Width + S(6);
  with MkBtn(Self, bar, '', 'copy', bkLight, x, @ListClick) do
  begin
    IconOnly := True;
    Width := S(36);
    Hint := _('Sao chép danh sách (không có mật khẩu)');
    ShowHint := True;
    x := BoundsRect.Right + S(12);
  end;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := x;
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  { phải: mạng đang chọn – mật khẩu, QR, chi tiết, lịch sử }
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(360);
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  LblSsid := TLabel.Create(Self);
  LblSsid.Parent := rp;
  LblSsid.Align := alTop;
  LblSsid.Font.Name := UIFontHead;
  LblSsid.Font.Size := FS(13);
  LblSsid.Font.Style := [fsBold];
  LblSsid.Font.Color := ClrInk;
  LblSsid.ShowAccelChar := False;
  LblSsid.BorderSpacing.Left := S(10);
  LblSsid.BorderSpacing.Top := S(6);
  LblKey := TLabel.Create(Self);
  LblKey.Parent := rp;
  LblKey.Align := alTop;
  LblKey.Top := S(40);
  LblKey.Font.Name := UIFontBody;
  LblKey.Font.Size := FS(11);
  LblKey.ShowAccelChar := False;
  LblKey.BorderSpacing.Left := S(10);
  LblKey.BorderSpacing.Top := S(4);
  Pb := TPaintBox.Create(Self);
  Pb.Parent := rp;
  Pb.Align := alTop;
  Pb.Top := S(80);
  Pb.Height := S(190);
  Pb.OnPaint := @QrPaint;
  MInfo := TMemo.Create(Self);
  MInfo.Parent := rp;
  MInfo.Align := alClient;
  MInfo.ReadOnly := True;
  MInfo.WordWrap := True;
  MInfo.ScrollBars := ssAutoVertical;
  MInfo.Font.Name := UIFontBody;
  MInfo.Font.Size := FS(9);
  MInfo.BorderSpacing.Around := S(8);
  Lv := MkLv(Self, Self, [_('Tên mạng (SSID)'), _('Bảo mật'), _('Kết nối'), _('Lần cuối'), _('Số lần'), _('Tổng thời gian'), _('Đánh giá')],
    [210, 170, 74, 120, 52, 100, 260]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDrawSub;
  CardMenu := TTnkPopup.Create(Self);
  CardMenu.Items.Add(NewItem(_('Một thẻ (dán tường / quầy)'), 0, False, True, @CardPick, 0, ''));
  CardMenu.Items.Add(NewItem(_('Thẻ dựng bàn (gấp đôi)'), 0, False, True, @CardPick, 0, ''));
  CardMenu.Items.Add(NewItem(_('Tờ A4 – 4 thẻ cắt rời'), 0, False, True, @CardPick, 0, ''));
  CardMenu.Items[0].Tag := Ord(wcCard);
  CardMenu.Items[1].Tag := Ord(wcTent);
  CardMenu.Items[2].Tag := Ord(wcA4);
  CardMenu.SetIcons(['square', 'tent', 'file']);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 300;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FillDetail;
end;

destructor TWifiProfPanel.Destroy;
begin
  FKey := '';
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

procedure TWifiProfPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TWifiProfPanel.EnsureLoaded;
begin
  if not FLoaded then
    Load;
end;

procedure TWifiProfPanel.Load;
begin
  if FThread <> nil then
    Exit;
  FLoaded := True;
  HideKey;
  if FDemo then
  begin
    FProfs := DemoWifiProfiles;
    FSess := DemoWifiSessions;
    MergeSessions(FProfs, FSess);
    LblInfo.Caption := '';
    Fill;
    if EnvUtf8('TNK_WIFISHOW') <> '' then
      ShowClick(nil);
    Exit;
  end;
  AuditLog('wifi-profiles', 'list');  {noi18n}
  BtnRefresh.Enabled := False;
  LblInfo.Caption := _('Đang đọc hồ sơ Wi-Fi…');
  FThread := TWpThread.Create(False);
end;

procedure TWifiProfPanel.TimerTick(Sender: TObject);
var
  ok: Boolean;
  outp, k: string;
  i, p: Integer;
begin
  if (FThread <> nil) and FThread.Finished then
  begin
    BtnRefresh.Enabled := True;
    if FThread.Ok then
    begin
      FProfs := FThread.Profs;
      FSess := FThread.Sess;
      LblInfo.Caption := FThread.SessErr;
    end
    else
    begin
      FProfs := nil;
      FSess := nil;
      LblInfo.Caption := FThread.Err;
    end;
    FreeAndNil(FThread);
    Fill;
  end;
  if (FAdmin <> nil) and FAdmin.Finished then
  begin
    FAdmin.WaitFor;
    ok := FAdmin.Ok;
    outp := FAdmin.Output;
    FreeAndNil(FAdmin);
    if FAdminKind = 1 then
    begin
      if ok then
        Say(Format(_('Đã quên mạng %s.'), [FAdminFor]))
      else
        Say(_('Không quên được mạng: ') + Copy(Trim(outp), 1, 200));
      Load;
    end
    else if FAdminKind = 2 then
    begin
      k := '';
      p := Pos('KEY=', outp);  {noi18n}
      if p > 0 then
      begin
        k := Copy(outp, p + 4, MaxInt);
        p := Pos(#10, k);
        if p > 0 then
          k := Copy(k, 1, p - 1);
        k := TrimRight(k);
      end;
      if k = '' then
      begin
        // lý do (không bao giờ chứa khoá – chỉ đến đây khi không có KEY=)
        if Pos('NOKEY', outp) > 0 then  {noi18n}
          outp := _('Hồ sơ này không lưu khoá dùng chung (mạng mở hoặc mạng doanh nghiệp 802.1X đăng nhập bằng tài khoản).')
        else if Trim(outp) = '' then
          outp := _('Không nhận được kết quả.')
        else
          outp := Copy(Trim(outp), 1, 300);
        MessageDlg(Format(_('Không đọc được mật khẩu Wi-Fi "%s".'), [FAdminFor]) + LineEnding + LineEnding + outp,
          mtWarning, [mbOK], 0);
      end;
      outp := '';
      i := Sel;
      if (k <> '') and ((i < 0) or (FProfs[i].Name <> FAdminFor)) then
        for p := 0 to High(FProfs) do   // danh sách đã nạp lại / đổi dòng chọn – tìm lại theo tên
          if FProfs[p].Name = FAdminFor then
          begin
            SelectProf(p);
            i := p;
            Break;
          end;
      if (k <> '') and (i >= 0) and (FProfs[i].Name = FAdminFor) then
      begin
        FKey := k;
        FKeyFor := FAdminFor;
        FKeyAt := GetTickCount64;
        if FPendingCopy then
        begin
          Clipboard.AsText := FKey;
          FClipText := FKey;
          FClipAt := GetTickCount64;
          Say(Format(_('Đã chép mật khẩu – tự xoá khỏi clipboard sau %d giây.'), [CLIP_MS div 1000]));
        end;
        FillDetail;
      end
      else if k <> '' then
        Say(_('Không đọc được mật khẩu.'));
      k := '';
    end;
    FAdminKind := 0;
    FPendingCopy := False;
  end;
  // tự che mật khẩu, tự xoá clipboard
  if (FKey <> '') and (GetTickCount64 - FKeyAt > KEY_SHOW_MS) then
  begin
    HideKey;
    FillDetail;
  end;
  if (FClipText <> '') and (GetTickCount64 - FClipAt > CLIP_MS) then
  begin
    try
      if Clipboard.AsText = FClipText then
        Clipboard.AsText := '';
    except
    end;
    FClipText := '';
  end;
end;

procedure TWifiProfPanel.HideKey;
begin
  FKey := '';
  FKeyFor := '';
end;

function TWifiProfPanel.Sel: Integer;
begin
  Result := -1;
  if (Lv.Selected <> nil) then
    Result := Integer(PtrUInt(Lv.Selected.Data)) - 1;
  if (Result < 0) or (Result > High(FProfs)) then
    Result := -1;
end;

procedure TWifiProfPanel.SelectProf(I: Integer);
var
  j: Integer;
begin
  for j := 0 to Lv.Items.Count - 1 do
    if Integer(PtrUInt(Lv.Items[j].Data)) - 1 = I then
    begin
      Lv.Selected := Lv.Items[j];
      Lv.Items[j].MakeVisible(False);
      Exit;
    end;
end;

function RiskWord(Lv: Integer): string;
begin
  case Lv of
    0: Result := _('Tốt');
    1: Result := _('Cần chú ý');
  else
    Result := _('Nên sửa');
  end;
end;

function DtStr(D: TDateTime): string;
begin
  if D <= 0 then
    Result := '–'
  else if Trunc(D) = Date then
    Result := _('hôm nay') + ' ' + FormatDateTime('hh:nn', D)  {noi18n}
  else
    Result := FormatDateTime('dd"/"mm"/"yyyy hh:nn', D);  {noi18n}
end;

procedure TWifiProfPanel.Fill;
var
  i, lv_, bad: Integer;
  it: TListItem;
  why, keep: string;
  ord_: array of Integer;
  j, t: Integer;
begin
  keep := '';
  if Sel >= 0 then
    keep := FProfs[Sel].Name;
  // đang kết nối lên đầu, rồi theo lần cuối kết nối
  SetLength(ord_, Length(FProfs));
  for i := 0 to High(ord_) do
    ord_[i] := i;
  for i := 1 to High(ord_) do
  begin
    t := ord_[i];
    j := i - 1;
    while (j >= 0) and ((Ord(FProfs[t].Current) > Ord(FProfs[ord_[j]].Current)) or
      ((FProfs[t].Current = FProfs[ord_[j]].Current) and (FProfs[t].LastConn > FProfs[ord_[j]].LastConn))) do
    begin
      ord_[j + 1] := ord_[j];
      Dec(j);
    end;
    ord_[j + 1] := t;
  end;
  bad := 0;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for j := 0 to High(ord_) do
    begin
      i := ord_[j];
      lv_ := ProfileRisk(FProfs[i], why);
      if lv_ >= 2 then
        Inc(bad);
      it := Lv.Items.Add;
      it.Caption := FProfs[i].Ssid + IfThen(FProfs[i].Current, '  · ' + _('đang kết nối'), '');
      it.SubItems.Add(AuthName(FProfs[i].Auth));
      it.SubItems.Add(IfThen(FProfs[i].AutoConnect, _('tự động'), _('bằng tay')));
      it.SubItems.Add(DtStr(FProfs[i].LastConn));
      it.SubItems.Add(IfThen(FProfs[i].Connects > 0, IntToStr(FProfs[i].Connects), '–'));
      it.SubItems.Add(DurText(FProfs[i].TotalSec));
      it.SubItems.Add(RiskWord(lv_) + IfThen(why <> '', ' – ' + why, ''));
      it.Data := Pointer(PtrUInt(i + 1));
      if (keep <> '') and (FProfs[i].Name = keep) then
        it.Selected := True;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if (Lv.Selected = nil) and (Lv.Items.Count > 0) then
    Lv.Items[0].Selected := True;
  if FLoaded and (LblInfo.Caption = '') then
    LblInfo.Caption := Format(_('%d mạng đã lưu · %d nên sửa'), [Length(FProfs), bad]);
  FillDetail;
end;

procedure TWifiProfPanel.LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  i, lv_: Integer;
  why: string;
begin
  DefaultDraw := True;
  i := Integer(PtrUInt(Item.Data)) - 1;
  Sender.Canvas.Font.Color := ClrText;
  Sender.Canvas.Font.Style := [];
  if (i < 0) or (i > High(FProfs)) then
    Exit;
  if SubItem = 6 then
  begin
    lv_ := ProfileRisk(FProfs[i], why);
    case lv_ of
      0: Sender.Canvas.Font.Color := ClrOk;
      1: Sender.Canvas.Font.Color := ClrWarn;
    else
      Sender.Canvas.Font.Color := ClrDanger;
    end;
  end;
end;

procedure TWifiProfPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
  begin
    if (Sel < 0) or (FProfs[Sel].Name <> FKeyFor) then
      HideKey;
    FillDetail;
  end;
end;

procedure TWifiProfPanel.FillDetail;
var
  i, n, k, lv_: Integer;
  p: TWifiProfile;
  sl: TStringList;
  why, q, t: string;
begin
  i := Sel;
  BtnShow.Enabled := (i >= 0) and FProfs[i].HasKey;
  BtnCopy.Enabled := BtnShow.Enabled;
  BtnCard.Enabled := (i >= 0) and (QrAuthType(FProfs[i].Auth) <> '');
  BtnForget.Enabled := i >= 0;
  FQr := Default(TQrMatrix);
  if i < 0 then
  begin
    LblSsid.Caption := '';
    LblKey.Caption := '';
    if FLoaded then
      MInfo.Text := _('Chưa có hồ sơ Wi-Fi nào trên máy này.')
    else
      MInfo.Text := '';
    Pb.Invalidate;
    Exit;
  end;
  p := FProfs[i];
  LblSsid.Caption := p.Ssid;
  if p.Enterprise then
    LblKey.Caption := _('Đăng nhập bằng tài khoản (802.1X) – không có mật khẩu chung')
  else if not p.HasKey then
    LblKey.Caption := _('Mạng mở – không cần mật khẩu')
  else if (FKey <> '') and (FKeyFor = p.Name) then
    LblKey.Caption := _('Mật khẩu: ') + FKey
  else
    LblKey.Caption := _('Mật khẩu: ') + '••••••••••';  {noi18n}
  LblKey.Font.Color := IfThen((FKey <> '') and (FKeyFor = p.Name), ClrInk, ClrMuted);
  // QR: mạng mở thì tạo ngay; có khoá thì chỉ khi đang hiện mật khẩu
  q := '';
  if QrAuthType(p.Auth) = 'nopass' then  {noi18n}
    q := WifiQrText(p.Ssid, p.Auth, '', p.Hidden)
  else if (FKey <> '') and (FKeyFor = p.Name) then
    q := WifiQrText(p.Ssid, p.Auth, FKey, p.Hidden);
  if q <> '' then
    FQr := QrEncode(q);
  q := '';
  Pb.Invalidate;
  sl := TStringList.Create;
  try
    lv_ := ProfileRisk(p, why);
    sl.Add(_('Bảo mật: ') + AuthName(p.Auth) + IfThen(p.Cipher <> '', ' · ' + p.Cipher, ''));
    sl.Add(_('Kết nối: ') + IfThen(p.AutoConnect, _('tự động khi gặp mạng'), _('chỉ khi bấm kết nối')) +
      IfThen(p.Hidden, ' · ' + _('mạng ẩn'), ''));
    sl.Add(_('Địa chỉ MAC ngẫu nhiên: ') + IfThen(p.RandomMac, _('bật'), _('tắt')));
    sl.Add(_('Dùng cho: ') + IfThen(p.AllUsers, _('mọi người dùng máy này'), _('chỉ tài khoản đang đăng nhập')));
    if p.Iface <> '' then
      sl.Add(_('Card Wi-Fi: ') + p.Iface);
    sl.Add(_('Lưu lúc: ') + DtStr(p.Created));
    sl.Add(_('Lần cuối kết nối: ') + DtStr(p.LastConn));
    if p.Current and (p.Since > 0) then
      sl.Add(Format(_('Đang kết nối từ %s (%s)'), [DtStr(p.Since), DurText(Round((Now - p.Since) * 86400))]));
    sl.Add(Format(_('Trong nhật ký: %d lần kết nối · %d lần lỗi · tổng %s'), [p.Connects, p.Fails, DurText(p.TotalSec)]));
    sl.Add('');
    sl.Add(_('Đánh giá: ') + RiskWord(lv_) + IfThen(why <> '', ' – ' + why, ''));
    n := 0;
    for k := 0 to High(FSess) do
      if (FSess[k].Profile = p.Name) or ((FSess[k].Profile = '') and (FSess[k].Ssid = p.Ssid)) then
      begin
        if n = 0 then
        begin
          sl.Add('');
          sl.Add(_('Lịch sử kết nối:'));
        end;
        Inc(n);
        if n > 25 then
          Break;
        if FSess[k].Failed then
          t := _('lỗi') + IfThen(FSess[k].Reason <> '', ': ' + FSess[k].Reason, '')
        else if FSess[k].Stop > 0 then
          t := FormatDateTime('hh:nn', FSess[k].Stop) + ' (' + DurText(Round((FSess[k].Stop - FSess[k].Start) * 86400)) + ')'  {noi18n}
        else if p.Current and (k = 0) then
          t := _('đang kết nối')
        else
          t := '?';
        sl.Add('  ' + FormatDateTime('dd"/"mm hh:nn', FSess[k].Start) + ' → ' + t +  {noi18n}
          IfThen(FSess[k].Bssid <> '', '  · ' + FSess[k].Bssid, ''));
      end;
    MInfo.Text := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TWifiProfPanel.QrPaint(Sender: TObject);
var
  c: TCanvas;
  m, x0, y0, x, y, sz: Integer;
  i: Integer;
begin
  c := Pb.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(0, 0, Pb.Width, Pb.Height);
  i := Sel;
  if FQr.Size > 0 then
  begin
    sz := Min(Pb.Width, Pb.Height) - S(12);
    m := Max(1, sz div (FQr.Size + 8));
    sz := m * (FQr.Size + 8);
    x0 := (Pb.Width - sz) div 2;
    y0 := (Pb.Height - sz) div 2;
    c.Brush.Color := clWhite;
    c.FillRect(x0, y0, x0 + sz, y0 + sz);
    c.Brush.Color := clBlack;
    for y := 0 to FQr.Size - 1 do
      for x := 0 to FQr.Size - 1 do
        if FQr.Dark[y][x] then
          c.FillRect(x0 + (x + 4) * m, y0 + (y + 4) * m, x0 + (x + 5) * m, y0 + (y + 5) * m);
  end
  else if (i >= 0) and (QrAuthType(FProfs[i].Auth) <> '') then
  begin
    c.Font.Name := UIFontBody;
    c.Font.Size := FS(9);
    c.Font.Color := ClrMuted;
    c.Brush.Style := bsClear;
    c.TextOut(S(12), Pb.Height div 2 - S(8), _('Bấm HIỆN MẬT KHẨU để tạo mã QR.'));
    c.Brush.Style := bsSolid;
  end;
end;

function TWifiProfPanel.GetKey(I: Integer; out Key: string): Boolean;
var
  needAdm: Boolean;
  err: string;
  a: TAdminAction;
begin
  Key := '';
  Result := False;
  if FDemo then
  begin
    Key := DemoKey(FProfs[I].Name);
    Exit(True);
  end;
  if ProfileKey(FProfs[I].Name, Key, needAdm, err) then
    Exit(True);
  if needAdm and (FAdmin = nil) then
  begin
    a := ActWifiKey(FProfs[I].Name);
    if not ConfirmAction(Self, a) then
      Exit;
    FAdminKind := 2;
    FAdminFor := FProfs[I].Name;
    FAdmin := TAdminJob.Create(a);
    Say(_('Đang đọc mật khẩu với quyền quản trị…'));
  end
  else
    MessageDlg(err, mtWarning, [mbOK], 0);
end;

procedure TWifiProfPanel.ShowClick(Sender: TObject);
var
  i: Integer;
  k: string;
begin
  i := Sel;
  if (i < 0) or not FProfs[i].HasKey then
    Exit;
  if (FKey <> '') and (FKeyFor = FProfs[i].Name) then
  begin
    HideKey;
    FillDetail;
    Exit;
  end;
  if not GetKey(i, k) then
    Exit;
  FKey := k;
  k := '';
  FKeyFor := FProfs[i].Name;
  FKeyAt := GetTickCount64;
  AuditLog('wifi-key', 'show ' + FProfs[i].Ssid);  {noi18n}
  FillDetail;
end;

procedure TWifiProfPanel.CopyClick(Sender: TObject);
var
  i: Integer;
  k: string;
begin
  i := Sel;
  if (i < 0) or not FProfs[i].HasKey then
    Exit;
  if (FKey <> '') and (FKeyFor = FProfs[i].Name) then
    k := FKey
  else if not GetKey(i, k) then
  begin
    FPendingCopy := FAdmin <> nil;
    Exit;
  end;
  Clipboard.AsText := k;
  FClipText := k;
  FClipAt := GetTickCount64;
  k := '';
  AuditLog('wifi-key', 'copy ' + FProfs[i].Ssid);  {noi18n}
  Say(Format(_('Đã chép mật khẩu – tự xoá khỏi clipboard sau %d giây.'), [CLIP_MS div 1000]));
end;

procedure TWifiProfPanel.CardClick(Sender: TObject);
var
  p: TPoint;
begin
  if Sel < 0 then
    Exit;
  p := BtnCard.ClientToScreen(Point(0, BtnCard.Height));
  CardMenu.PopUp(p.X, p.Y);
end;

procedure TWifiProfPanel.CardPick(Sender: TObject);
var
  i: Integer;
  k, title, f: string;
  dlg: TSaveDialog;
  kind: TWifiCardKind;
  clean: Boolean;
begin
  i := Sel;
  if i < 0 then
    Exit;
  kind := TWifiCardKind((Sender as TMenuItem).Tag);
  k := '';
  if QrAuthType(FProfs[i].Auth) <> 'nopass' then  {noi18n}
  begin
    if (FKey <> '') and (FKeyFor = FProfs[i].Name) then
      k := FKey
    else if not GetKey(i, k) then
      Exit;
  end;
  title := _('Wi-Fi miễn phí');
  if not InputQuery(_('In thẻ Wi-Fi'), _('Tiêu đề trên thẻ:'), title) then
    Exit;
  clean := ProClean(Store.Settings.ReportClean);
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Filter := 'HTML|*.html';  {noi18n}
    dlg.DefaultExt := 'html';  {noi18n}
    dlg.FileName := SafeFileName(_('the-wifi') + '-' + FProfs[i].Ssid) + '.html';  {noi18n}
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    if not dlg.Execute then
      Exit;
    f := dlg.FileName;
  finally
    dlg.Free;
  end;
  WriteText(f, WifiCardHtml(FProfs[i].Ssid, FProfs[i].Auth, k, FProfs[i].Hidden, True, kind, title, '', clean));
  k := '';
  AuditLog('wifi-card', FProfs[i].Ssid);  {noi18n}
  Say(_('Đã lưu thẻ Wi-Fi: ') + f);
  OpenDocument(f);
end;

procedure TWifiProfPanel.ForgetClick(Sender: TObject);
var
  i: Integer;
  a: TAdminAction;
begin
  i := Sel;
  if (i < 0) or (FAdmin <> nil) then
    Exit;
  a := ActWifiForget(FProfs[i].Name, FProfs[i].AllUsers);
  if not ConfirmAction(Self, a) then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  FAdminKind := 1;
  FAdminFor := FProfs[i].Ssid;
  FAdmin := TAdminJob.Create(a);
  Say(Format(_('Đang thực hiện: %s…'), [a.Title]));
end;

procedure TWifiProfPanel.ListClick(Sender: TObject);
begin
  Clipboard.AsText := WifiProfilesText(FProfs);
  Say(_('Đã sao chép danh sách (không có mật khẩu).'));
end;

procedure TWifiProfPanel.RefreshClick(Sender: TObject);
begin
  Load;
end;

end.
