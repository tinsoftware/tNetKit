{ tNetKit – hộp thoại "Kích hoạt Pro" (cùng cách tFolderAudit / tVideoAuto, mẫu hộp thoại tGKIT):
  tình trạng (dùng thử / đã kích hoạt / hết hạn), mã máy, kích hoạt online bằng mã ngắn TNK-…, offline bằng mã dài TNK1-… /
  file .lic, kích hoạt qua trình duyệt (máy không vào được máy chủ bản quyền), gỡ mã, danh sách tính năng PRO. }
unit tnk_proform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, tnk_pro;

procedure ShowProActivate(AOwner: TComponent);
{ thông báo tính năng PRO bị khoá + nút "Kích hoạt Pro…" }
procedure ProLockedDlg(F: TProFeat);
{ màu chữ theo tình trạng Pro (xanh lá: đã kích hoạt · xanh: dùng thử · đỏ: khoá) }
function ProStateColor: TColor;

implementation

uses
  Math, Dialogs, Clipbrd, LCLIntf, tnk_ui, tnk_i18n, tnk_license, tnk_brand, tnk_dialogs, tnk_model;

type
  TProForm = class(TForm)
  private
    LblState, LblInfo, LblMid, LblMsg: TLabel;
    Memo: TMemo;
    procedure RefreshState;
    procedure Msg(const Txt: string; C: TColor);
    procedure ActivateClick(Sender: TObject);
    procedure FileClick(Sender: TObject);
    procedure PasteClick(Sender: TObject);
    procedure CopyMidClick(Sender: TObject);
    procedure WebClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure BuyClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
  public
    constructor CreateDlg(AOwner: TComponent);
  end;

function ProStateColor: TColor;
begin
  case ProState of
    psLicensed: Result := ClrOk;
    psTrial: Result := ClrPrimary;
  else
    Result := ClrDanger;
  end;
end;

constructor TProForm.CreateDlg(AOwner: TComponent);
var
  hd: TTnkHeader;
  sb: TScrollBox;
  ft: TPanel;
  b: TTnkButton;
  x0, w, y, bx: Integer;
  lb: TLabel;
  f: TProFeat;

  function Lbl(const Cap: string; H: Integer; Clr: TColor): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := sb;
    Result.ShowAccelChar := False;
    Result.AutoSize := False;
    Result.WordWrap := True;
    Result.Caption := Cap;
    Result.Font.Color := Clr;
    Result.SetBounds(x0, y, w, Max(H, WrapH(Cap, Result.Font, w)));
    Inc(y, Result.Height + S(6));
  end;

  function Btn(const Cap, Ic: string; X: Integer; Ev: TNotifyEvent; K: TBtnKind = bkLight): TTnkButton;
  begin
    Result := TTnkButton.Create(Self);
    Result.Parent := sb;
    Result.Kind := K;
    Result.Icon := Ic;
    Result.Caption := Cap;
    Result.Height := S(32);
    Result.FitWidth;
    Result.SetBounds(X, y, Result.Width, S(32));
    Result.OnClick := Ev;
  end;

begin
  inherited CreateNew(AOwner, 1);
  Caption := _('Kích hoạt Pro') + ' – ' + AppName;
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Font.Name := UIFontBody;
  Font.Size := FS(9);
  Color := clWhite;
  x0 := S(24);
  w := S(600);
  ClientWidth := w + 2 * x0 + S(16);
  hd := TTnkHeader.Create(Self);
  hd.Parent := Self;
  hd.Align := alTop;
  hd.Height := S(60);
  hd.SubTitle := _('Kích hoạt Pro');

  ft := MakeFooter(Self, ClientWidth);
  DlgButton(Self, ft, _('Mua / gia hạn Pro'), 'shopping-cart', bkOk, S(24), @BuyClick);
  b := DlgButton(Self, ft, _('Đóng'), '', bkPrimary, 0, @CloseClick);
  b.Upper := True;
  b.Width := S(110);
  b.Tag := 1;   // lề phải – TFooterPanel.Resize

  sb := TScrollBox.Create(Self);
  sb.Parent := Self;
  sb.Align := alClient;
  sb.BorderStyle := bsNone;
  sb.Color := clWhite;
  sb.HorzScrollBar.Visible := False;
  sb.VertScrollBar.Tracking := True;
  sb.VertScrollBar.Increment := S(24);

  y := S(14);
  LblState := Lbl(' ', S(24), ClrInk);
  LblState.Font.Name := UIFontHead;
  LblState.Font.Style := [fsBold];
  LblState.Font.Size := FS(11);
  { dòng tình trạng có thể dài (hết dùng thử / mã quá hạn): tính lại chiều cao theo phông đậm }
  LblState.Height := Max(S(24), WrapH(ProStatusText, LblState.Font, w));
  y := LblState.Top + LblState.Height + S(6);
  LblInfo := Lbl(' ', S(40), ClrMuted);
  LblMid := TLabel.Create(Self);
  LblMid.Parent := sb;
  LblMid.ShowAccelChar := False;
  LblMid.AutoSize := False;
  LblMid.SetBounds(x0, y + S(6), w - S(170), S(22));
  b := Btn(_('Chép mã máy'), 'copy', 0, @CopyMidClick);
  b.Left := x0 + w - b.Width;
  Inc(y, S(42));
  lb := Lbl(_('Nhập mã ngắn TNK-XXXX-XXXX-XXXX-XXXX để kích hoạt online (máy chủ đếm số máy), hoặc dán mã dài TNK1-… / mở file .lic để kích hoạt không cần mạng.'),
    S(40), ClrInk);
  Memo := TMemo.Create(Self);
  Memo.Parent := sb;
  Memo.SetBounds(x0, y, w, S(72));
  Memo.ScrollBars := ssAutoVertical;
  Memo.WordWrap := True;
  {$IFDEF WINDOWS}
  Memo.Font.Name := 'Consolas';   {noi18n}
  {$ELSE}
  Memo.Font.Name := 'DejaVu Sans Mono';   {noi18n}
  {$ENDIF}
  Inc(y, S(80));
  bx := x0;
  bx := Btn(_('Kích hoạt'), 'key', bx, @ActivateClick, bkPrimary).BoundsRect.Right + S(8);
  bx := Btn(_('Mở file .lic…'), 'folder-open', bx, @FileClick).BoundsRect.Right + S(8);
  bx := Btn(_('Dán'), 'clipboard-paste', bx, @PasteClick).BoundsRect.Right + S(8);
  Btn(_('Gỡ mã khỏi máy này'), 'trash-2', bx, @RemoveClick);
  Inc(y, S(40));
  LblMsg := Lbl(' ', S(22), ClrMuted);
  lb := Lbl(_('Máy không vào được Internet? Mở trang kích hoạt trên máy khác (kèm mã máy này) để nhận mã dài / file .lic.'),
    S(20), ClrPrimary);
  lb.Font.Style := [fsUnderline];
  lb.Cursor := crHandPoint;
  lb.OnClick := @WebClick;
  Inc(y, S(6));
  lb := Lbl(_('Tính năng PRO'), S(20), ClrInk);
  lb.Font.Name := UIFontHead;
  lb.Font.Style := [fsBold];
  for f := Low(TProFeat) to High(TProFeat) do
  begin
    Lbl('• ' + ProFeatName(f), S(18), ClrText);
    Dec(y, S(4));
  end;
  Inc(y, S(6));
  Lbl(_('Luôn miễn phí: quét mạng, kho thiết bị, sơ đồ mạng, công cụ chẩn đoán, Tra MAC, Máy này, kiểm tra an toàn, nhật ký thiết bị, MCP cho trợ lý AI, báo cáo.'),
    S(20), ClrMuted);
  Inc(y, S(4));
  ClientHeight := Min(hd.Height + y + ft.Height, Screen.WorkAreaHeight * 85 div 100 - S(40));
  RefreshState;
end;

procedure TProForm.Msg(const Txt: string; C: TColor);
begin
  LblMsg.Font.Color := C;
  LblMsg.Caption := Txt;
end;

procedure TProForm.RefreshState;
var
  lic: TLicense;
  t: string;
begin
  LblState.Caption := ProStatusText;
  LblState.Font.Color := ProStateColor;
  if CurrentLicense(lic) then
  begin
    t := Format(_('Số mã %s · cấp ngày %s · %s'), [lic.Id, FormatDateTime('dd"/"mm"/"yyyy', lic.Issued), PlanName(lic.Plan)]);
    if lic.Updates > 0 then
      t := t + ' · ' + Format(_('cập nhật tới %s'), [FormatDateTime('dd"/"mm"/"yyyy', lic.Updates)]);
    if lic.Mid <> '' then
      t := t + LineEnding + _('Đã kích hoạt online cho máy này.')
    else
      t := t + LineEnding + _('Mã offline – dùng theo số máy đã mua (không gắn máy cụ thể).');
    LblInfo.Caption := t;
  end
  else
    LblInfo.Caption := Format(_('Chưa có mã kích hoạt. Dùng thử Pro %d ngày tính từ lần chạy đầu; sau đó các tính năng PRO khoá lại, phần miễn phí vẫn dùng bình thường.'),
      [TRIAL_DAYS]);
  LblMid.Caption := _('Mã máy này:') + ' ' + MachineId + '   (' + MachineName + ')';
end;

procedure TProForm.ActivateClick(Sender: TObject);
var
  t, err: string;
  lic: TLicense;
  ok: Boolean;
begin
  t := Trim(Memo.Text);
  if t = '' then
  begin
    Msg(_('Hãy nhập hoặc dán mã kích hoạt.'), ClrDanger);
    Exit;
  end;
  Msg(_('Đang kích hoạt…'), ClrMuted);
  Application.ProcessMessages;
  Screen.Cursor := crHourGlass;
  try
    if IsShortKey(t) then
      ok := ActivateOnline(t, lic, err)
    else if IsLongLicense(t) then
      ok := InstallLicense(t, lic, err)
    else
    begin
      ok := False;
      err := _('Mã không đúng dạng: mã ngắn TNK-XXXX-XXXX-XXXX-XXXX hoặc mã dài bắt đầu bằng TNK1-.');
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  if ok then
  begin
    AuditLog('license-activate', lic.Id);   {noi18n}
    Memo.Clear;
    RefreshState;
    Msg(Format(_('Đã kích hoạt Pro cho %s. Cảm ơn bạn đã ủng hộ tinsoftware!'), [lic.Org]), ClrOk);
  end
  else
    Msg(err, ClrDanger);
end;

procedure TProForm.FileClick(Sender: TObject);
var
  od: TOpenDialog;
  lic: TLicense;
  err: string;
begin
  od := TOpenDialog.Create(Self);
  try
    od.Filter := _('Mã kích hoạt') + ' (*.lic;*.txt)|*.lic;*.txt|' + _('Tất cả') + '|*';   {noi18n}
    if not od.Execute then
      Exit;
    if InstallLicense(od.FileName, lic, err) then
    begin
      AuditLog('license-activate', lic.Id);   {noi18n}
      RefreshState;
      Msg(Format(_('Đã kích hoạt Pro cho %s. Cảm ơn bạn đã ủng hộ tinsoftware!'), [lic.Org]), ClrOk);
    end
    else
      Msg(err, ClrDanger);
  finally
    od.Free;
  end;
end;

procedure TProForm.PasteClick(Sender: TObject);
begin
  Memo.Text := Trim(Clipboard.AsText);
end;

procedure TProForm.CopyMidClick(Sender: TObject);
begin
  Clipboard.AsText := MachineId;
  Msg(_('Đã chép mã máy.'), ClrOk);
end;

procedure TProForm.WebClick(Sender: TObject);
var
  k: string;
begin
  k := Trim(Memo.Text);
  if not IsShortKey(k) then
    k := '';
  OpenURL(OfflineActivateUrl(k, CurLang = 'en'));   {noi18n}
end;

procedure TProForm.RemoveClick(Sender: TObject);
var
  lic: TLicense;
  m: string;
begin
  if not CurrentLicense(lic) then
  begin
    Msg(_('Máy này chưa có mã kích hoạt.'), ClrMuted);
    Exit;
  end;
  if MessageDlg(AppName, _('Gỡ mã kích hoạt Pro khỏi máy này? Các tính năng PRO sẽ khoá lại.'), mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;
  Screen.Cursor := crHourGlass;
  try
    RemoveLicense(m);
  finally
    Screen.Cursor := crDefault;
  end;
  AuditLog('license-remove', lic.Id);   {noi18n}
  RefreshState;
  if m = '' then
    m := _('Đã gỡ mã kích hoạt.');
  Msg(m, ClrMuted);
end;

procedure TProForm.BuyClick(Sender: TObject);
begin
  OpenURL(LICENSE_BUY_URL);
end;

procedure TProForm.CloseClick(Sender: TObject);
begin
  ModalResult := mrClose;
end;

procedure ShowProActivate(AOwner: TComponent);
var
  f: TProForm;
begin
  f := TProForm.CreateDlg(AOwner);
  try
    f.ShowModal;
  finally
    f.Free;
  end;
end;

procedure ProLockedDlg(F: TProFeat);
begin
  if QuestionDlg(AppName, ProLockedMsg(F), mtInformation,
    [mrYes, _('Kích hoạt Pro…'), mrCancel, _('Đóng')], 0) = mrYes then
    ShowProActivate(Application.MainForm);
end;

end.
