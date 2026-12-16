{ tNetKit – hộp thoại Xuất báo cáo có xem trước (cùng cách làm của tFolderAudit):
  trái = tuỳ chọn (định dạng, tiêu đề, đơn vị, người lập, nội dung), phải = xem trước từng trang A4 (tnk_reportview),
  đổi tuỳ chọn thì xem trước cập nhật sau 250 ms. Bản xem trước và tệp xuất dựng từ cùng một tài liệu (tnk_report). }
unit tnk_exportform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, tnk_scan, tnk_model, tnk_secaudit;

const
  EF_HTML = 0;
  EF_CSV = 1;
  EF_JSON = 2;
  EF_MAP = 3;
  EF_AI = 4;
  EF_HANDOVER = 5;   // Hồ sơ mạng bàn giao (PRO – pfHandover)

{ MapJson = sơ đồ đã vẽ ở thẻ Sơ đồ mạng ('' → sơ đồ tự động); AiText = tóm tắt cho trợ lý AI (định dạng EF_AI).
  Trả về True khi đã xuất; Msg = câu báo ở thanh trạng thái. }
function ShowExportDialog(AOwner: TComponent; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const Findings: TFindingArray; const MapJson, AiText: string; const Routes: TScanRoutes;
  out Msg: string; StartFormat: Integer = EF_HTML): Boolean;

implementation

uses
  Math, Controls, Graphics, StdCtrls, ExtCtrls, Dialogs, Clipbrd, LCLIntf, tnk_ui, tnk_field, tnk_combo, tnk_i18n,
  tnk_dialogs, tnk_report, tnk_reportview, tnk_pro, tnk_proform, tnk_handover;

type

  { TExportForm }

  TExportForm = class(TForm)
  private
    FTarget, FMapJson, FAi: string;
    FWhen: TDateTime;
    FDevs: TDeviceArray;
    FDiff: TDiffArray;
    FFind: TFindingArray;
    FRoutes: TScanRoutes;
    FTimer: TTimer;
    CFmt: TTnkCombo;
    ETitle, EOrg, EAuthor: TEdit;
    XParts: array[0..5] of TCheckBox;
    XOpen, XClean: TCheckBox;
    LFmtNote: TLabel;
    BtnGo: TTnkButton;
    View: TReportPreview;
    FMsg: string;
    function Opts: TReportOpts;
    procedure Changed(Sender: TObject);
    procedure TimerFire(Sender: TObject);
    procedure Rebuild;
    procedure GoClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    function DoExport: Boolean;
  end;

const
  PART_BITS: array[0..5] of Integer = (RP_OVERVIEW, RP_CHANGES, RP_DEVICES, RP_MACVENDOR, RP_SECURITY, RP_MAP);

function DefaultTitle: string;
begin
  Result := _('Báo cáo quét mạng');
end;

function TExportForm.Opts: TReportOpts;
var
  i: Integer;
begin
  Result := DefaultReportOpts;
  Result.Title := Trim(ETitle.Text);
  if Result.Title = '' then
    if CFmt.ItemIndex = EF_HANDOVER then
      Result.Title := HandoverTitle
    else
      Result.Title := DefaultTitle;
  Result.Org := Trim(EOrg.Text);
  Result.Author := Trim(EAuthor.Text);
  Result.Clean := XClean.Checked;
  Result.Parts := 0;
  for i := 0 to High(XParts) do
    if XParts[i].Checked then
      Result.Parts := Result.Parts or PART_BITS[i];
  if CFmt.ItemIndex = EF_MAP then
    Result.Parts := RP_MAP;
end;

procedure TExportForm.Changed(Sender: TObject);
var
  i, k: Integer;
begin
  k := CFmt.ItemIndex;
  // đổi sang / khỏi Hồ sơ bàn giao: tiêu đề mặc định đi theo (tiêu đề người dùng tự gõ thì giữ)
  if (k = EF_HANDOVER) and ((ETitle.Text = DefaultTitle) or (Trim(ETitle.Text) = '')) then
    ETitle.Text := HandoverTitle
  else if (k <> EF_HANDOVER) and (ETitle.Text = HandoverTitle) then
    ETitle.Text := DefaultTitle;
  for i := 0 to High(XParts) do
    XParts[i].Enabled := k = EF_HTML;
  XParts[3].Enabled := (k = EF_HTML) and XParts[2].Checked;
  ETitle.Enabled := k in [EF_HTML, EF_MAP, EF_HANDOVER];
  EOrg.Enabled := k in [EF_HTML, EF_MAP, EF_HANDOVER];
  EAuthor.Enabled := k in [EF_HTML, EF_MAP, EF_HANDOVER];
  XOpen.Enabled := k in [EF_HTML, EF_MAP, EF_HANDOVER];
  XClean.Enabled := k in [EF_HTML, EF_MAP, EF_HANDOVER];
  // báo cáo sạch là tính năng PRO: chưa được dùng thì báo rồi bỏ chọn
  if (Sender = XClean) and XClean.Checked and not ProAllowed(pfCleanReport) then
  begin
    XClean.Checked := False;
    ProLockedDlg(pfCleanReport);
  end;
  case k of
    EF_HTML: LFmtNote.Caption := _('Mở bằng trình duyệt rồi In → Lưu thành PDF (khổ A4). Bản xem trước giống bản in.');
    EF_CSV: LFmtNote.Caption := _('Danh sách thiết bị, mở bằng Excel (UTF-8 có BOM).');
    EF_JSON: LFmtNote.Caption := _('Dữ liệu đầy đủ cho phần mềm khác hoặc tNetKit bản web.');
    EF_MAP: LFmtNote.Caption := _('Trang HTML chỉ có sơ đồ mạng (sơ đồ đã vẽ, nếu chưa vẽ thì tự dựng từ lần quét).');
    EF_HANDOVER: LFmtNote.Caption := _('Đủ mọi phần + cấu trúc mạng, địa chỉ IP, switch, Wi-Fi, đường truyền, lịch sử và danh mục bàn giao. Không chứa mật khẩu.');
  else
    LFmtNote.Caption := _('Không lưu tệp: sao chép vào bộ nhớ tạm để dán vào trợ lý AI (Claude, ChatGPT…).');
  end;
  if k = EF_AI then
  begin
    BtnGo.Caption := _('Sao chép');
    BtnGo.Icon := 'copy';
  end
  else
  begin
    BtnGo.Caption := _('Xuất báo cáo');
    BtnGo.Icon := 'file-down';
  end;
  BtnGo.FitWidth;
  BtnGo.Width := Max(S(150), BtnGo.Width);
  if Assigned(BtnGo.Parent) then
    BtnGo.Left := BtnGo.Parent.ClientWidth - S(24) - BtnGo.Width;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TExportForm.TimerFire(Sender: TObject);
begin
  FTimer.Enabled := False;
  Rebuild;
end;

procedure TExportForm.Rebuild;
var
  o: TReportOpts;
begin
  case CFmt.ItemIndex of
    EF_CSV: View.SetText('CSV', CsvText(FDevs));  {noi18n}
    EF_JSON: View.SetText('JSON', JsonText(FTarget, FWhen, FDevs));  {noi18n}
    EF_AI: View.SetText(_('Tóm tắt cho trợ lý AI'), FAi);
    EF_HANDOVER: View.SetDoc(BuildHandover(Opts, FTarget, FWhen, FDevs, FDiff, FFind, FMapJson, FRoutes));
  else
    o := Opts;
    if o.Parts = 0 then
      View.SetMessage(_('Chọn ít nhất một phần nội dung.'))
    else
      View.SetDoc(BuildReport(o, FTarget, FWhen, FDevs, FDiff, FFind, FMapJson));
  end;
end;

function TExportForm.DoExport: Boolean;
var
  dlg: TSaveDialog;
  base: string;
  o: TReportOpts;
begin
  Result := False;
  if CFmt.ItemIndex = EF_AI then
  begin
    Clipboard.AsText := FAi;
    FMsg := _('Đã sao chép tóm tắt – dán vào trợ lý AI (Claude, ChatGPT…) để hỏi.');
    Exit(True);
  end;
  if (CFmt.ItemIndex = EF_HANDOVER) and not ProAllowed(pfHandover) then
  begin
    ProLockedDlg(pfHandover);
    Exit;
  end;
  o := Opts;
  if (CFmt.ItemIndex = EF_HTML) and (o.Parts = 0) then
    Exit;
  base := 'tNetKit-' + FormatDateTime('yyyymmdd-hhnn', FWhen);  {noi18n}
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    case CFmt.ItemIndex of
      EF_CSV: begin dlg.Filter := 'CSV (*.csv)|*.csv'; dlg.DefaultExt := 'csv'; end;  {noi18n}
      EF_JSON: begin dlg.Filter := 'JSON (*.json)|*.json'; dlg.DefaultExt := 'json'; end;  {noi18n}
      EF_MAP: begin dlg.Filter := 'HTML (*.html)|*.html'; dlg.DefaultExt := 'html'; base := base + '-' + _('so-do'); end;  {noi18n}
      EF_HANDOVER:
      begin
        dlg.Filter := 'HTML (*.html)|*.html';  {noi18n}
        dlg.DefaultExt := 'html';  {noi18n}
        base := base + '-' + _('ho-so-ban-giao');
      end;
    else
      begin dlg.Filter := 'HTML (*.html)|*.html'; dlg.DefaultExt := 'html'; end;  {noi18n}
    end;
    dlg.FileName := base + '.' + dlg.DefaultExt;
    if not dlg.Execute then
      Exit;
    case CFmt.ItemIndex of
      EF_CSV: ExportCsv(dlg.FileName, FDevs);
      EF_JSON: ExportJson(dlg.FileName, FTarget, FWhen, FDevs);
      EF_HANDOVER:
      begin
        WriteText(dlg.FileName, ReportHtml(BuildHandover(o, FTarget, FWhen, FDevs, FDiff, FFind, FMapJson, FRoutes)));
        AuditLog('handover', dlg.FileName);  {noi18n}
      end;
    else
      WriteText(dlg.FileName, ReportHtml(BuildReport(o, FTarget, FWhen, FDevs, FDiff, FFind, FMapJson)));
    end;
    FMsg := _('Đã xuất: ') + dlg.FileName;
    if (CFmt.ItemIndex in [EF_HTML, EF_MAP, EF_HANDOVER]) and XOpen.Checked then
      OpenDocument(dlg.FileName);
    Result := True;
  finally
    dlg.Free;
  end;
end;

procedure TExportForm.GoClick(Sender: TObject);
begin
  if DoExport then
    ModalResult := mrOk;
end;

procedure TExportForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function ShowExportDialog(AOwner: TComponent; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const Findings: TFindingArray; const MapJson, AiText: string; const Routes: TScanRoutes;
  out Msg: string; StartFormat: Integer): Boolean;
var
  f: TExportForm;
  hd: TTnkHeader;
  ft, left, ln: TPanel;
  sb: TScrollBox;
  b: TTnkButton;
  w, h, lw, x, y, cw, i, parts: Integer;
  caps: array[0..5] of string;

  procedure Lbl(const T: string; Bold: Boolean = False);
  begin
    with TLabel.Create(f) do
    begin
      Parent := sb;
      ShowAccelChar := False;
      Caption := T;
      if Bold then
      begin
        Font.Name := UIFontHead;
        Font.Style := [fsBold];
        Font.Color := ClrInk;
      end
      else
        Font.Color := ClrText;
      SetBounds(x, y, cw, S(20));
    end;
    Inc(y, S(24));
  end;

  function Ed(const V, Hint_: string): TEdit;
  begin
    Result := TEdit.Create(f);
    Result.Parent := sb;
    Result.SetBounds(x, y, cw, S(28));
    Result.Text := V;
    Result.TextHint := Hint_;
    Result.OnChange := @f.Changed;
    Inc(y, S(38));
  end;

  function Cb(const T: string; Checked_: Boolean; Indent: Integer = 0): TCheckBox;
  begin
    Result := TCheckBox.Create(f);
    Result.Parent := sb;
    Result.Caption := T;
    Result.Checked := Checked_;
    Result.SetBounds(x + Indent, y, cw - Indent, S(24));
    Result.OnChange := @f.Changed;
    Inc(y, S(28));
  end;

begin
  Msg := '';
  f := TExportForm.CreateNew(AOwner, 1);
  try
    f.FTarget := Target;
    f.FWhen := When;
    f.FDevs := Devs;
    f.FDiff := Diff;
    f.FFind := Findings;
    f.FMapJson := MapJson;
    f.FAi := AiText;
    f.FRoutes := Routes;
    f.Caption := _('Xuất báo cáo');
    f.BorderStyle := bsSizeable;
    f.BorderIcons := [biSystemMenu, biMaximize];
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    w := Min(S(1240), Screen.WorkAreaWidth * 92 div 100);
    h := Min(S(860), Screen.WorkAreaHeight * 85 div 100);
    f.SetBounds(0, 0, w, h);
    f.Constraints.MinWidth := Min(w, S(820));
    f.Constraints.MinHeight := Min(h, S(480));
    f.FTimer := TTimer.Create(f);
    f.FTimer.Enabled := False;
    f.FTimer.Interval := 250;
    f.FTimer.OnTimer := @f.TimerFire;

    hd := TTnkHeader.Create(f);
    hd.Parent := f;
    hd.Align := alTop;
    hd.Height := S(60);
    hd.SubTitle := _('Xuất báo cáo');

    ft := MakeFooter(f, w);
    b := TTnkButton.Create(f);
    b.Parent := ft;
    b.Caption := _('Hủy');
    b.Kind := bkLight;
    b.Height := S(36);
    b.FitWidth;
    b.SetBounds(S(24), S(12), b.Width, S(36));
    b.OnClick := @f.CancelClick;
    f.BtnGo := TTnkButton.Create(f);
    f.BtnGo.Parent := ft;
    f.BtnGo.Kind := bkPrimary;
    f.BtnGo.Upper := True;
    f.BtnGo.Icon := 'file-down';
    f.BtnGo.Caption := _('Xuất báo cáo');
    f.BtnGo.Height := S(36);
    f.BtnGo.FitWidth;
    f.BtnGo.SetBounds(w - S(24) - Max(S(150), f.BtnGo.Width), S(12), Max(S(150), f.BtnGo.Width), S(36));
    f.BtnGo.Tag := 1;
    f.BtnGo.OnClick := @f.GoClick;

    lw := S(330);
    left := TPanel.Create(f);
    left.Parent := f;
    left.Align := alLeft;
    left.Width := lw;
    left.BevelOuter := bvNone;
    left.Color := clWhite;
    left.ParentColor := False;
    ln := TPanel.Create(f);
    ln.Parent := f;
    ln.Align := alLeft;
    ln.Left := lw + 1;
    ln.Width := 1;
    ln.BevelOuter := bvNone;
    ln.Color := ClrLine;
    ln.ParentColor := False;
    sb := TScrollBox.Create(f);
    sb.Parent := left;
    sb.Align := alClient;
    sb.BorderStyle := bsNone;
    sb.Color := clWhite;
    sb.HorzScrollBar.Visible := False;
    sb.VertScrollBar.Tracking := True;
    sb.VertScrollBar.Increment := S(24);

    f.View := TReportPreview.Create(f);
    f.View.Parent := f;
    f.View.Align := alClient;

    x := S(20);
    cw := lw - S(44);
    y := S(16);
    Lbl(_('Định dạng'), True);
    f.CFmt := TTnkCombo.Create(f);
    f.CFmt.Parent := sb;
    f.CFmt.Style := csDropDownList;
    f.CFmt.Items.Add(_('Báo cáo HTML (in / lưu PDF)'));
    f.CFmt.Items.Add(_('Bảng CSV (Excel)'));
    f.CFmt.Items.Add('JSON');  {noi18n}
    f.CFmt.Items.Add(_('Sơ đồ mạng (HTML)'));
    f.CFmt.Items.Add(_('Tóm tắt cho trợ lý AI (sao chép)'));
    f.CFmt.Items.Add(_('Hồ sơ mạng bàn giao (HTML)') + ProSuffix);
    f.CFmt.ItemIndex := EnsureRange(StartFormat, 0, EF_HANDOVER);
    f.CFmt.SetBounds(x, y, cw, S(30));
    f.CFmt.OnChange := @f.Changed;
    Inc(y, S(36));
    f.LFmtNote := TLabel.Create(f);
    f.LFmtNote.Parent := sb;
    f.LFmtNote.ShowAccelChar := False;
    f.LFmtNote.WordWrap := True;
    f.LFmtNote.AutoSize := False;
    f.LFmtNote.Font.Color := ClrMuted;
    f.LFmtNote.Font.Size := FS(8);
    f.LFmtNote.SetBounds(x, y, cw, S(52));
    Inc(y, S(60));

    Lbl(_('Tiêu đề'), True);
    f.ETitle := Ed('', DefaultTitle);
    Lbl(_('Đơn vị'));
    f.EOrg := Ed(Store.Settings.ReportOrg, _('VD Công ty ABC – Phòng IT'));
    Lbl(_('Người lập'));
    f.EAuthor := Ed(Store.Settings.ReportAuthor, _('Không bắt buộc'));

    Inc(y, S(4));
    Lbl(_('Nội dung'), True);
    caps[0] := _('Tổng quan (số liệu chính)');
    caps[1] := _('Thay đổi so với lần trước');
    caps[2] := _('Danh sách thiết bị');
    caps[3] := _('Cột MAC & nhà sản xuất');
    caps[4] := _('Kiểm tra bảo mật');
    caps[5] := _('Sơ đồ mạng');
    parts := Store.Settings.ReportParts;
    if parts = 0 then
      parts := DefaultReportOpts.Parts;
    for i := 0 to 5 do
      f.XParts[i] := Cb(caps[i], parts and PART_BITS[i] <> 0, IfThen(i = 3, S(26), 0));
    if Length(Findings) = 0 then
    begin
      with TLabel.Create(f) do
      begin
        Parent := sb;
        ShowAccelChar := False;
        WordWrap := True;
        AutoSize := False;
        Font.Color := ClrMuted;
        Font.Size := FS(8);
        Caption := _('Chưa chạy kiểm tra bảo mật: phần này chỉ có ghi chú. Chạy ở thẻ Bảo mật rồi xuất lại.');
        SetBounds(x, y, cw, S(36));
      end;
      Inc(y, S(42));
    end;
    Inc(y, S(8));
    f.XClean := Cb(_('Báo cáo sạch') + ProSuffix, ProClean(Store.Settings.ReportClean));
    f.XClean.Hint := _('Bỏ tên, logo và chân trang "Tạo bởi tNetKit" – chỉ giữ tên đơn vị của bạn.');
    f.XClean.ShowHint := True;
    with TLabel.Create(f) do
    begin
      Parent := sb;
      ShowAccelChar := False;
      WordWrap := True;
      AutoSize := False;
      Font.Color := ClrMuted;
      Font.Size := FS(8);
      Caption := _('Không ghi tên, logo, chân trang tNetKit – chỉ giữ tên đơn vị của bạn.');
      SetBounds(x + S(26), y - S(4), cw - S(26), S(36));
    end;
    Inc(y, S(36));
    f.XOpen := Cb(_('Mở sau khi xuất'), True);

    f.Changed(nil);
    f.FTimer.Enabled := False;
    f.Rebuild;
    f.ActiveControl := f.CFmt;
    Result := f.ShowModal = mrOk;
    if Result then
    begin
      Msg := f.FMsg;
      Store.Lock;
      try
        Store.Settings.ReportOrg := Copy(Trim(f.EOrg.Text), 1, 200);
        Store.Settings.ReportAuthor := Copy(Trim(f.EAuthor.Text), 1, 200);
        Store.Settings.ReportClean := f.XClean.Checked;
        parts := 0;
        for i := 0 to 5 do
          if f.XParts[i].Checked then
            parts := parts or PART_BITS[i];
        if parts <> 0 then
          Store.Settings.ReportParts := parts;
      finally
        Store.Unlock;
      end;
      Store.Save;
    end;
  finally
    f.Free;
  end;
end;

end.
