{ tNetKit – giao diện tích hợp tFolderAudit: tìm / hỏi đường dẫn tFolderAudit, mở chia sẻ, xuất danh sách chia sẻ.
  Lõi ở tnk_tfa (không LCL). }
unit tnk_tfaui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, tnk_tfa;

{ đường dẫn tFolderAudit; không tìm thấy → hộp tKit Link: Tải & cài tự động · Chọn đường dẫn… · Mở trang tải · Đóng ('' nếu bỏ qua) }
function TfaExeOrAsk: string;
{ mở \\máy\chia sẻ (hoặc ổ / thư mục) bằng tFolderAudit; Page = perm | files | … }
procedure TfaOpen(const Target, Page: string);
{ quét nhiều chia sẻ thành một cây (bộ nguồn "tNetKit") }
procedure TfaOpenShares(const A: TShareArray; const Page: string);
{ lưu CSV danh sách chia sẻ (tFolderAudit › --import-sources / --source-file) rồi hỏi mở luôn }
procedure TfaExportShares(AOwner: TComponent; const A: TShareArray);

implementation

uses
  Controls, Dialogs, tnk_i18n, tnk_brand, tnk_sys, tnk_model, tkit_link, tnk_kitlink;

function TfaExeOrAsk: string;
var
  f: TKitFound;
begin
  Result := FindTfa(Store.Settings.TfaPath);
  if Result <> '' then
    Exit;
  { tKit Link: hộp Tải & cài tự động · Chọn đường dẫn… · Mở trang tải · Đóng }
  if KitInstallDialog('tfa', _('tFolderAudit (cũng của tinsoftware) kiểm kê dung lượng & phân quyền thư mục chia sẻ mà tNetKit tìm thấy.'), f) then   {noi18n}
    Result := f.Path;
end;

procedure TfaOpen(const Target, Page: string);
var
  exe, err: string;
begin
  exe := TfaExeOrAsk;
  if exe = '' then
    Exit;
  if not OpenInTfa(exe, Target, Page, err) then
    MessageDlg(AppName, err, mtError, [mbOK], 0)
  else
    AuditLog('tfa-open', Target + ' ' + Page);  {noi18n}
end;

procedure TfaOpenShares(const A: TShareArray; const Page: string);
var
  exe, err: string;
begin
  if Length(A) = 0 then
  begin
    MessageDlg(AppName, _('Không có thư mục chia sẻ nào.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  exe := TfaExeOrAsk;
  if exe = '' then
    Exit;
  if not OpenSharesInTfa(exe, A, TFA_SET_NAME, Page, err) then
    MessageDlg(AppName, err, mtError, [mbOK], 0)
  else
    AuditLog('tfa-open', Format('%d shares %s', [Length(A), Page]));  {noi18n}
end;

procedure TfaExportShares(AOwner: TComponent; const A: TShareArray);
var
  dlg: TSaveDialog;
begin
  if Length(A) = 0 then
  begin
    MessageDlg(AppName, _('Các máy trạm đang hiện chưa báo thư mục chia sẻ nào (agent trên Windows gửi danh sách chia sẻ SMB, bỏ chia sẻ ẩn có $).'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  dlg := TSaveDialog.Create(AOwner);
  try
    dlg.DefaultExt := 'csv';  {noi18n}
    dlg.Filter := 'CSV (*.csv)|*.csv';  {noi18n}
    dlg.FileName := 'tnetkit-shares-' + FormatDateTime('yyyymmdd', Now) + '.csv';  {noi18n}
    if not dlg.Execute then
      Exit;
    try
      WriteText(dlg.FileName, #$EF#$BB#$BF + SharesCsv(A));
    except
      on E: Exception do
      begin
        MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
    if QuestionDlg(AppName, Format(_('Đã xuất %d thư mục chia sẻ: %s'), [Length(A), dlg.FileName]) + LineEnding + LineEnding +
      _('Mở tFolderAudit quét các chia sẻ này thành một cây ngay? (Dòng lệnh: tFolderAudit-cli --import-sources <tệp>)'),
      mtInformation, [mrYes, _('Quét bằng tFolderAudit'), mrCancel, _('Đóng')], 0) = mrYes then
      TfaOpenShares(A, '');
  finally
    dlg.Free;
  end;
end;

end.
