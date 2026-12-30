{ tNetKit – trang Giám sát › Hạn dùng (TExpiryPanel): chứng chỉ TLS, tên miền, bảo hành / giấy phép / thuê bao nhập tay.
  Tự kiểm tra lại mỗi 12 giờ khi app đang mở, cảnh báo qua OnAlerts (akExpiry – gửi ra ngoài vẫn theo Pro như mọi cảnh báo),
  xuất lịch .ics. Trên FREE_EXPIRY mục là PRO (pfExpiry). Lõi: tnk_expiry. }
unit tnk_expview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_scan, tnk_watch, tnk_panels, tnk_expiry;

type
  TExpThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Items: TExpItems;
    Only: string;               // '' = mọi mục mạng; Id = một mục
    Done: Integer;
  end;

  TGetDevsEvent = function(out Target: string): TDeviceArray of object;
  { mở công cụ chi tiết: Kind = ekTls → Công cụ › SSL/TLS, ekDomain → Công cụ › WHOIS }
  TExpToolEvent = procedure(Kind: TExpKind; const Target: string) of object;

  TExpiryPanel = class(TPanel)
  private
    FBook: TExpBook;
    FDemo: Boolean;
    FThread: TExpThread;
    FTimer: TTimer;
    FNextAuto: QWord;
    BtnCheck: TTnkButton;
    SWarn: TTnkSpin;
    LblInfo: TLabel;
    Lv: TListView;
    MInfo: TMemo;
    procedure AddClick(Sender: TObject);
    procedure ManualClick(Sender: TObject);
    procedure DetailClick(Sender: TObject);
    procedure ScanAddClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure IcsClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure WarnChange(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDblClick(Sender: TObject);
    procedure LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure TimerTick(Sender: TObject);
    function EditItem(var It: TExpItem; IsNew: Boolean): Boolean;
    function CanAdd(N: Integer): Boolean;
    procedure StartCheck(const OnlyId: string);
    procedure Fill;
    procedure FillDetail;
    function Sel: Integer;
    procedure SaveBook;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    GetDevs: TGetDevsEvent;
    OnOpenTool: TExpToolEvent;
    { thêm theo dõi từ một ô "tên miền / địa chỉ" (dùng cho nút Thêm và nút "Theo dõi hạn dùng" ở Công cụ);
      trả số mục đã thêm, Note = lý do bỏ qua (nếu có) }
    function AddWatch(const Input, AName: string; WantTls, WantDomain: Boolean; out Note: string): Integer;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  LCLIntf, Clipbrd, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_pro, tnk_proform, tnk_formkit, tnk_services;

procedure TExpThread.Execute;
var
  i: Integer;
begin
  for i := 0 to High(Items) do
  begin
    if Terminated then
      Break;
    if Items[i].Kind = ekManual then
      Continue;
    if (Only <> '') and (Items[i].Id <> Only) then
      Continue;
    // một tên miền / máy chủ lỗi lạ không dừng cả lượt (luồng chết im – các mục sau không được kiểm tra)
    try
      CheckExpItem(Items[i]);
    except
    end;
    Inc(Done);
  end;
end;

constructor TExpiryPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp: TPanel;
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
  FBook := TExpBook.Create;
  FBook.Load(ExpiryFile);
  if (FBook.Count = 0) and FDemo then
    DemoExpiry(FBook);
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  b := MkBtn(Self, bar, _('Thêm'), 'plus', bkPrimary, S(12), @AddClick);
  b.Upper := True;
  b.FitWidth;
  b.Hint := _('Nhập tên miền hoặc địa chỉ – tNetKit tự đọc ngày hết hạn chứng chỉ và tên miền.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Nhập tay…'), 'sticky-note', bkLight, x, @ManualClick);
  b.Hint := _('Bảo hành, giấy phép, thuê bao, tên miền .vn – tự nhập ngày hết hạn.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Từ lần quét'), 'radar', bkLight, x, @ScanAddClick);
  b.Hint := _('Thêm chứng chỉ TLS của mọi thiết bị mở cổng HTTPS (443 / 8443) trong lần quét gần nhất.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  BtnCheck := MkBtn(Self, bar, _('Kiểm tra ngay'), 'refresh-cw', bkLight, x, @CheckClick);
  x := BtnCheck.Left + BtnCheck.Width + S(6);
  b := MkBtn(Self, bar, '', 'search', bkLight, x, @DetailClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Xem chi tiết (Công cụ › SSL/TLS hoặc WHOIS)');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'pencil', bkLight, x, @EditClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sửa');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @DelClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Xoá');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Xuất lịch .ics'), 'calendar-plus', bkLight, x, @IcsClick);
  b.Hint := _('Lịch iCalendar (RFC 5545): mở bằng tVietCalendar, Google Calendar, Outlook – có nhắc trước.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép danh sách');
  b.ShowHint := True;
  x := b.Left + b.Width + S(14);
  l := TLabel.Create(Self);
  l.Parent := bar;
  l.Caption := _('Cảnh báo trước (ngày)');
  l.SetBounds(x, S(17), S(150), S(22));
  l.AutoSize := True;
  x := l.Left + l.Width + S(8);
  SWarn := TTnkSpin.Create(Self);
  SWarn.Parent := bar;
  SWarn.MinValue := 1;
  SWarn.MaxValue := 365;
  SWarn.Value := FBook.WarnDays;
  SWarn.SetBounds(x, S(10), S(100), S(30));
  SWarn.OnChange := @WarnChange;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := x + S(112);
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(300);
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
  Lv := MkLv(Self, Self, [_('Tên'), _('Loại'), _('Đối tượng'), _('Hết hạn'), _('Còn'), _('Trạng thái'), _('Nơi cấp / nhà đăng ký')],
    [170, 110, 150, 86, 66, 100, 150]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnDblClick := @LvDblClick;
  Lv.OnCustomDrawSubItem := @LvDrawSub;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 500;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextAuto := GetTickCount64 + 20000;   // kiểm tra tự động lần đầu sau khi mở app 20 giây
  pk := TSvcThreadPark(SvcTake('expview'));  {noi18n}
  if pk <> nil then
  begin
    FThread := TExpThread(pk.Th);   // luồng kiểm tra vẫn chạy từ cửa sổ trước (tnk_services)
    FNextAuto := pk.NextAuto;
    pk.Th := nil;
    pk.Free;
    if FThread <> nil then
    begin
      BtnCheck.Enabled := False;
      LblInfo.Caption := _('Đang kiểm tra chứng chỉ / tên miền…');
    end;
  end;
  Fill;
end;

destructor TExpiryPanel.Destroy;
var
  pk: TSvcThreadPark;
begin
  if SvcRebuilding then
  begin
    pk := TSvcThreadPark.Create;   // dựng lại cửa sổ: giữ luồng & lịch tự kiểm tra cho panel mới
    pk.Th := FThread;
    pk.NextAuto := FNextAuto;
    FThread := nil;
    SvcPark('expview', pk);  {noi18n}
  end;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  FBook.Free;
  inherited Destroy;
end;

procedure TExpiryPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TExpiryPanel.SaveBook;
begin
  if not FDemo then
    FBook.Save(ExpiryFile);
end;

function TExpiryPanel.Sel: Integer;
begin
  Result := -1;
  if Lv.Selected <> nil then
    Result := Integer(PtrUInt(Lv.Selected.Data)) - 1;
  if Result > FBook.Count - 1 then
    Result := -1;
end;

function TExpiryPanel.CanAdd(N: Integer): Boolean;
begin
  Result := (FBook.Count + N <= FREE_EXPIRY) or ProAllowed(pfExpiry);
  if not Result then
    ProLockedDlg(pfExpiry);
end;

procedure TExpiryPanel.Fill;
var
  i, j, t, st, warn, soon: Integer;
  it: TListItem;
  ord_: array of Integer;
  d: Integer;
  keep: string;
begin
  keep := '';
  if Sel >= 0 then
    keep := FBook.Items[Sel].Id;
  // sắp theo ngày còn lại (chưa biết xuống cuối)
  SetLength(ord_, FBook.Count);
  for i := 0 to High(ord_) do
    ord_[i] := i;
  for i := 1 to High(ord_) do
  begin
    t := ord_[i];
    j := i - 1;
    while (j >= 0) and (DaysLeft(FBook.Items[t]) < DaysLeft(FBook.Items[ord_[j]])) do
    begin
      ord_[j + 1] := ord_[j];
      Dec(j);
    end;
    ord_[j + 1] := t;
  end;
  warn := FBook.WarnDays;
  soon := 0;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for j := 0 to High(ord_) do
    begin
      i := ord_[j];
      st := ExpState(FBook.Items[i], warn);
      if st >= 1 then
        Inc(soon);
      d := DaysLeft(FBook.Items[i]);
      it := Lv.Items.Add;
      it.Caption := IfThen(FBook.Items[i].Name <> '', FBook.Items[i].Name, FBook.Items[i].Target);
      it.SubItems.Add(IfThen(FBook.Items[i].Category <> '', FBook.Items[i].Category, KindName(FBook.Items[i].Kind)));
      it.SubItems.Add(FBook.Items[i].Target);
      it.SubItems.Add(DayText(FBook.Items[i].Expires));
      if d = MaxInt then
        it.SubItems.Add('–')
      else if d >= 0 then
        it.SubItems.Add(Format(_('%d ngày'), [d]))
      else
        it.SubItems.Add(Format(_('-%d ngày'), [-d]));
      it.SubItems.Add(IfThen(FBook.Items[i].Err <> '', _('Lỗi kiểm tra'), ExpStateName(st)));
      it.SubItems.Add(FBook.Items[i].Info);
      it.Data := Pointer(PtrUInt(i + 1));
      if FBook.Items[i].Id = keep then
        it.Selected := True;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if FThread = nil then
    LblInfo.Caption := Format(_('%d mục · %d sắp / đã hết hạn'), [FBook.Count, soon]) +
      IfThen(not ProAllowed(pfExpiry), ' · ' + Format(_('miễn phí %d mục'), [FREE_EXPIRY]), '');
  FillDetail;
end;

procedure TExpiryPanel.LvDrawSub(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  i: Integer;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (i < 0) or (i >= FBook.Count) or not (SubItem in [4, 5]) then
    Exit;
  if FBook.Items[i].Err <> '' then
    Sender.Canvas.Font.Color := ClrWarn
  else
    case ExpState(FBook.Items[i], FBook.WarnDays) of
      0: Sender.Canvas.Font.Color := ClrOk;
      1: Sender.Canvas.Font.Color := ClrWarn;
      2, 3: Sender.Canvas.Font.Color := ClrDanger;
    else
      Sender.Canvas.Font.Color := ClrMuted;
    end;
end;

procedure TExpiryPanel.FillDetail;
var
  i: Integer;
  it: TExpItem;
  sl: TStringList;
begin
  i := Sel;
  if i < 0 then
  begin
    MInfo.Text := _('Theo dõi ngày hết hạn của chứng chỉ TLS (web, VPN, NAS, camera…), tên miền, bảo hành thiết bị, giấy phép phần mềm, thuê bao đường truyền.') +
      LineEnding + LineEnding + _('Chứng chỉ TLS và tên miền (RDAP) được kiểm tra lại tự động mỗi 12 giờ khi app đang mở; mục nhập tay chỉ nhắc theo ngày bạn nhập.') +
      LineEnding + LineEnding + _('Xuất lịch .ics để có nhắc việc trong lịch điện thoại / máy tính.');
    Exit;
  end;
  it := FBook.Items[i];
  sl := TStringList.Create;
  try
    sl.Add(IfThen(it.Name <> '', it.Name, it.Target));
    sl.Add('');
    sl.Add(_('Loại: ') + KindName(it.Kind) + IfThen(it.Category <> '', ' · ' + it.Category, ''));
    if it.Target <> '' then
      sl.Add(_('Đối tượng: ') + it.Target);
    sl.Add(_('Hết hạn: ') + DayText(it.Expires) + ' – ' + ExpStateName(ExpState(it, FBook.WarnDays)));
    if it.Info <> '' then
      sl.Add(IfThen(it.Kind = ekDomain, _('Nhà đăng ký: '), _('Nơi cấp: ')) + it.Info);
    if it.Kind <> ekManual then
      sl.Add(_('Kiểm tra lúc: ') + IfThen(it.Checked > 0, FormatDateTime('dd"/"mm hh:nn', it.Checked), '–'));  {noi18n}
    if it.Err <> '' then
      sl.Add(_('Lỗi: ') + it.Err);
    if it.Note <> '' then
    begin
      sl.Add('');
      sl.Add(it.Note);
    end;
    sl.Add('');
    case it.Kind of
      ekTls: sl.Add(_('Gia hạn: Let''s Encrypt / ACME thường tự gia hạn trước 30 ngày – còn dưới 30 ngày nghĩa là tự gia hạn đang lỗi. Chứng chỉ mua: đặt lại với nơi cấp rồi cài lên thiết bị.'));
      ekDomain: sl.Add(_('Gia hạn tại nhà đăng ký. Tên miền hết hạn thường có 30–45 ngày chuộc lại (redemption) với phí cao – đừng để quá hạn.'));
    else
      sl.Add(_('Mục nhập tay: tNetKit chỉ nhắc theo ngày bạn nhập.'));
    end;
    MInfo.Text := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TExpiryPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected then
    FillDetail;
end;

procedure TExpiryPanel.LvDblClick(Sender: TObject);
begin
  EditClick(Sender);
end;

type
  TExpDlgHelper = class
    K: TTnkCombo;
    T, D: TEdit;
    function Validate(out Err: string): Boolean;
  end;

function TExpDlgHelper.Validate(out Err: string): Boolean;
begin
  Err := '';
  if (K.ItemIndex <> Ord(ekManual)) and (Trim(T.Text) = '') then
    Err := _('Nhập máy / địa chỉ (TLS) hoặc tên miền.')
  else if (K.ItemIndex = Ord(ekManual)) and (ParseDay(D.Text) = 0) then
    Err := _('Nhập ngày hết hạn dạng ngày/tháng/năm, VD 31/12/2027.');
  Result := Err = '';
end;

function TExpiryPanel.EditItem(var It: TExpItem; IsNew: Boolean): Boolean;
var
  f: TKitDlg;
  h: TExpDlgHelper;
  eName, eCat, eNote: TEdit;
begin
  h := TExpDlgHelper.Create;
  f := TKitDlg.Make(Self, IfThen(IsNew, _('Thêm mục hạn dùng'), _('Sửa mục hạn dùng')), 600);
  try
    h.K := f.Combo(_('Loại'), [KindName(ekTls), KindName(ekDomain), KindName(ekManual)], Ord(It.Kind));
    h.T := f.Edit(_('Đối tượng'), _('TLS: máy[:cổng], VD vpn.congty.vn:443 · tên miền: congty.vn · nhập tay: mã tài sản / số hợp đồng'), It.Target);
    eName := f.Edit(_('Tên gợi nhớ'), _('VD Cổng VPN, Switch lõi – bảo hành'), It.Name);
    eCat := f.Edit(_('Nhóm'), _('Bảo hành / Giấy phép / Thuê bao / Khác'), It.Category);
    h.D := f.Edit(_('Ngày hết hạn'), _('ngày/tháng/năm – chỉ cần cho mục nhập tay'), IfThen(It.Expires > 0, DayText(It.Expires), ''));
    eNote := f.Edit(_('Ghi chú'), _('VD liên hệ nhà cung cấp, số hợp đồng'), It.Note);
    f.Lbl(_('Chứng chỉ TLS: tNetKit bắt tay TLS và đọc ngày hết hạn (không đăng nhập). Tên miền: tra RDAP (.vn chưa có RDAP công khai – chọn Nhập tay). Nhập tay: chỉ nhắc theo ngày.'), True);
    f.OnValidate := @h.Validate;
    Result := f.Run(IfThen(IsNew, _('Thêm'), _('Lưu')), IfThen(IsNew, 'plus', 'save'));
    if Result then
    begin
      It.Kind := TExpKind(EnsureRange(h.K.ItemIndex, 0, 2));
      It.Target := Trim(h.T.Text);
      It.Name := Trim(eName.Text);
      It.Category := Trim(eCat.Text);
      It.Note := Trim(eNote.Text);
      if (It.Kind = ekManual) or (ParseDay(h.D.Text) > 0) then
        It.Expires := ParseDay(h.D.Text);
    end;
  finally
    f.Free;
    h.Free;
  end;
end;

function TExpiryPanel.AddWatch(const Input, AName: string; WantTls, WantDomain: Boolean; out Note: string): Integer;
var
  tls, dom: string;
  it: TExpItem;
  ids: array of string;

  procedure Put(K: TExpKind; const T: string);
  var
    k2: Integer;
  begin
    if ExpHasTarget(FBook, K, T) then
    begin
      if Note <> '' then
        Note := Note + LineEnding;
      Note := Note + Format(_('Đã có: %s'), [T]);
      Exit;
    end;
    if not CanAdd(1) then
      Exit;
    it := Default(TExpItem);
    it.Kind := K;
    it.Target := T;
    it.Name := AName;
    k2 := FBook.Add(it);
    SetLength(ids, Length(ids) + 1);
    ids[High(ids)] := FBook.Items[k2].Id;
    AuditLog('expiry', 'add ' + KindName(K) + ' ' + T);  {noi18n}
  end;

begin
  Result := 0;
  ids := nil;
  SplitWatchTarget(Input, tls, dom, Note);
  if not WantDomain then
    Note := '';
  if WantTls and (tls <> '') then
    Put(ekTls, tls);
  if WantDomain and (dom <> '') then
    Put(ekDomain, dom);
  Result := Length(ids);
  if Result = 0 then
    Exit;
  SaveBook;
  Fill;
  if Result = 1 then
    StartCheck(ids[0])
  else
    StartCheck('');
end;

type
  TAddDlgHelper = class
    T: TEdit;
    function Validate(out Err: string): Boolean;
  end;

function TAddDlgHelper.Validate(out Err: string): Boolean;
begin
  Err := '';
  if Trim(T.Text) = '' then
    Err := _('Nhập tên miền hoặc địa chỉ, VD congty.com, vpn.congty.vn, 192.168.1.1:8443.');
  Result := Err = '';
end;

procedure TExpiryPanel.AddClick(Sender: TObject);
var
  f: TKitDlg;
  h: TAddDlgHelper;
  eName: TEdit;
  cTls, cDom: TCheckBox;
  n: Integer;
  note: string;
begin
  if not CanAdd(1) then
    Exit;
  h := TAddDlgHelper.Create;
  f := TKitDlg.Make(Self, _('Thêm theo dõi hạn dùng'), 600);
  try
    h.T := f.Edit(_('Tên miền / địa chỉ'), _('VD congty.com, vpn.congty.vn:443, https://192.168.1.1'));
    eName := f.Edit(_('Tên gợi nhớ'), _('VD Web công ty, Cổng VPN'));
    cTls := f.Chk(_('Chứng chỉ TLS (trang web, VPN, thiết bị HTTPS) – tự đọc ngày hết hạn'), True);
    cDom := f.Chk(_('Đăng ký tên miền (tra RDAP) – tự đọc ngày hết hạn'), True);
    f.Lbl(_('Ví dụ nhập vpn.congty.com → theo dõi chứng chỉ của vpn.congty.com và tên miền congty.com. Địa chỉ IP chỉ có chứng chỉ.'), True);
    f.Lbl(_('Bảo hành, giấy phép, thuê bao, tên miền .vn: bấm Nhập tay…'), True);
    f.OnValidate := @h.Validate;
    if not f.Run(_('Thêm'), 'plus') then
      Exit;
    n := AddWatch(h.T.Text, Trim(eName.Text), cTls.Checked, cDom.Checked, note);
    if note <> '' then
      MessageDlg(note, mtInformation, [mbOK], 0);
    if n > 0 then
      Say(Format(_('Đã thêm %d mục – đang đọc ngày hết hạn…'), [n]));
  finally
    f.Free;
    h.Free;
  end;
end;

procedure TExpiryPanel.ManualClick(Sender: TObject);
var
  it: TExpItem;
  i: Integer;
begin
  if not CanAdd(1) then
    Exit;
  it := Default(TExpItem);
  it.Kind := ekManual;
  if not EditItem(it, True) then
    Exit;
  i := FBook.Add(it);
  SaveBook;
  AuditLog('expiry', 'add ' + KindName(it.Kind) + ' ' + it.Target);  {noi18n}
  Fill;
  if it.Kind <> ekManual then
    StartCheck(FBook.Items[i].Id);
end;

procedure TExpiryPanel.DetailClick(Sender: TObject);
var
  i: Integer;
begin
  i := Sel;
  if i < 0 then
    Exit;
  if FBook.Items[i].Kind = ekManual then
  begin
    EditClick(nil);
    Exit;
  end;
  if Assigned(OnOpenTool) then
    OnOpenTool(FBook.Items[i].Kind, FBook.Items[i].Target);
end;

procedure TExpiryPanel.ScanAddClick(Sender: TObject);
var
  devs: TDeviceArray;
  tg, t: string;
  i, j, n: Integer;
  it: TExpItem;
  exists: Boolean;
begin
  if not Assigned(GetDevs) then
    Exit;
  devs := GetDevs(tg);
  n := 0;
  for i := 0 to High(devs) do
    for j := 0 to High(devs[i].Ports) do
      if (devs[i].Ports[j].Port = 443) or (devs[i].Ports[j].Port = 8443) then
      begin
        t := IpToStr(devs[i].Ip) + IfThen(devs[i].Ports[j].Port = 443, '', ':8443');  {noi18n}
        exists := False;
        for it in FBook.Items do
          if SameText(it.Target, t) or SameText(it.Target, t + ':443') then  {noi18n}
            exists := True;
        if exists then
          Continue;
        if not CanAdd(1) then
          Break;
        it := Default(TExpItem);
        it.Kind := ekTls;
        it.Target := t;
        it.Name := devs[i].DisplayName;
        FBook.Add(it);
        Inc(n);
      end;
  if n = 0 then
  begin
    Say(_('Lần quét gần nhất không có thiết bị mới mở cổng HTTPS (443 / 8443).'));
    Exit;
  end;
  SaveBook;
  AuditLog('expiry', Format('add-from-scan %d', [n]));  {noi18n}
  Say(Format(_('Đã thêm %d chứng chỉ từ lần quét – đang kiểm tra…'), [n]));
  Fill;
  StartCheck('');
end;

procedure TExpiryPanel.EditClick(Sender: TObject);
var
  i: Integer;
  it: TExpItem;
  oldTarget: string;
  oldKind: TExpKind;
begin
  i := Sel;
  if i < 0 then
    Exit;
  it := FBook.Items[i];
  oldTarget := it.Target;
  oldKind := it.Kind;
  if not EditItem(it, False) then
    Exit;
  if (it.Target <> oldTarget) or (it.Kind <> oldKind) then
  begin
    it.Err := '';
    it.Info := '';
    if it.Kind <> ekManual then
      it.Expires := 0;
  end;
  FBook.Items[i] := it;
  SaveBook;
  Fill;
  if (it.Kind <> ekManual) and ((it.Target <> oldTarget) or (it.Kind <> oldKind)) then
    StartCheck(it.Id);
end;

procedure TExpiryPanel.DelClick(Sender: TObject);
var
  i: Integer;
begin
  i := Sel;
  if i < 0 then
    Exit;
  if MessageDlg(Format(_('Xoá "%s" khỏi danh sách hạn dùng?'), [Lv.Selected.Caption]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  AuditLog('expiry', 'delete ' + FBook.Items[i].Target);  {noi18n}
  FBook.Delete(i);
  SaveBook;
  Fill;
end;

procedure TExpiryPanel.StartCheck(const OnlyId: string);
begin
  if (FThread <> nil) or FDemo then
  begin
    if FDemo then
      Say(_('Bản mẫu: không kiểm tra qua mạng.'));
    Exit;
  end;
  FThread := TExpThread.Create(True);
  FThread.Items := Copy(FBook.Items);
  FThread.Only := OnlyId;
  FThread.FreeOnTerminate := False;
  BtnCheck.Enabled := False;
  LblInfo.Caption := _('Đang kiểm tra chứng chỉ / tên miền…');
  AuditLog('expiry', 'check ' + IfThen(OnlyId = '', 'all', OnlyId));  {noi18n}
  FThread.Start;
end;

procedure TExpiryPanel.CheckClick(Sender: TObject);
begin
  StartCheck('');
end;

procedure TExpiryPanel.TimerTick(Sender: TObject);
var
  i, k: Integer;
  al: TAlertArray;
  due: Boolean;
begin
  if (FThread <> nil) and FThread.Finished then
  begin
    // ghép kết quả theo Id (người dùng có thể đã sửa / xoá trong lúc chờ)
    for i := 0 to High(FThread.Items) do
    begin
      k := FBook.IndexOf(FThread.Items[i].Id);
      if (k >= 0) and (FThread.Items[i].Kind <> ekManual) and (FThread.Items[i].Checked > FBook.Items[k].Checked) then
      begin
        FBook.Items[k].Expires := FThread.Items[i].Expires;
        FBook.Items[k].Info := FThread.Items[i].Info;
        FBook.Items[k].Err := FThread.Items[i].Err;
        FBook.Items[k].Checked := FThread.Items[i].Checked;
      end;
    end;
    FreeAndNil(FThread);
    BtnCheck.Enabled := True;
    al := BuildExpiryAlerts(FBook);
    SaveBook;
    Fill;
    if (Length(al) > 0) and Assigned(OnAlerts) then
      OnAlerts(al, _('Hạn dùng'));
  end;
  // tự kiểm tra: mục mạng chưa kiểm tra 12 giờ; mục nhập tay chỉ cần cảnh báo theo ngày
  if (FThread = nil) and (GetTickCount64 >= FNextAuto) and not FDemo then
  begin
    FNextAuto := GetTickCount64 + 15 * 60 * 1000;
    due := False;
    for i := 0 to FBook.Count - 1 do
      if (FBook.Items[i].Kind <> ekManual) and (Now - FBook.Items[i].Checked > 0.5) then
        due := True;
    if due then
      StartCheck('')
    else
    begin
      al := BuildExpiryAlerts(FBook);
      if Length(al) > 0 then
      begin
        SaveBook;
        if Assigned(OnAlerts) then
          OnAlerts(al, _('Hạn dùng'));
      end;
    end;
  end;
end;

procedure TExpiryPanel.WarnChange(Sender: TObject);
begin
  FBook.WarnDays := SWarn.Value;
  SaveBook;
  Fill;
end;

procedure TExpiryPanel.IcsClick(Sender: TObject);
var
  dlg: TSaveDialog;
begin
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Filter := 'iCalendar (*.ics)|*.ics';  {noi18n}
    dlg.DefaultExt := 'ics';  {noi18n}
    dlg.FileName := _('han-dung') + '.ics';  {noi18n}
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    if not dlg.Execute then
      Exit;
    WriteText(dlg.FileName, ExpiryIcs(FBook));
    AuditLog('expiry', 'ics');  {noi18n}
    Say(_('Đã xuất lịch: ') + dlg.FileName);
  finally
    dlg.Free;
  end;
end;

procedure TExpiryPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := ExpiryText(FBook);
  Say(_('Đã sao chép danh sách hạn dùng.'));
end;

end.
