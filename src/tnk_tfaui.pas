{ tNetKit – giao diện tích hợp tFolderAudit: tìm / hỏi đường dẫn tFolderAudit, mở chia sẻ, xuất danh sách chia sẻ.
  Lõi ở tnk_tfa (không LCL). }
unit tnk_tfaui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, tnk_tfa;

{ đường dẫn tFolderAudit; không tìm thấy → hỏi: Tải tFolderAudit · Chọn tệp… · Đóng ('' nếu người dùng bỏ qua) }
function TfaExeOrAsk: string;
{ mở \\máy\chia sẻ (hoặc ổ / thư mục) bằng tFolderAudit; Page = perm | files | … }
procedure TfaOpen(const Target, Page: string);
{ quét nhiều chia sẻ thành một cây (bộ nguồn "tNetKit") }
procedure TfaOpenShares(const A: TShareArray; const Page: string);
{ lưu CSV danh sách chia sẻ (tFolderAudit › --import-sources / --source-file) rồi hỏi mở luôn }
procedure TfaExportShares(AOwner: TComponent; const A: TShareArray);

implementation

uses
  Controls, Dialogs, tnk_i18n, tnk_brand, tnk_sys, tnk_model;

function TfaExeOrAsk: string;
var
  dlg: TOpenDialog;
  r: TModalResult;
begin
  Result := FindTfa(Store.Settings.TfaPath);
  if Result <> '' then
    Exit;
  r := QuestionDlg(AppName, _('Chưa tìm thấy tFolderAudit trên máy này.') + LineEnding + LineEnding +
    _('tFolderAudit (cũng của tinsoftware) kiểm kê dung lượng & phân quyền thư mục chia sẻ. Đã có thì chọn tệp tFolderAudit.exe; chưa có thì tải về (bản portable, không cần cài).'),
    mtInformation, [mrYes, _('Tải tFolderAudit'), mrRetry, _('Chọn tệp…'), mrCancel, _('Đóng')], 0);
  if r = mrYes then
    OpenInShell(TFA_URL)
  else if r = mrRetry then
  begin
    dlg := TOpenDialog.Create(nil);
    try
      dlg.Title := _('Chọn tFolderAudit');
      {$IFDEF WINDOWS}
      dlg.Filter := 'tFolderAudit.exe|tFolderAudit*.exe|*.exe|*.exe';  {noi18n}
      {$ENDIF}
      if dlg.Execute and FileExists(dlg.FileName) then
      begin
        Store.Lock;
        try
          Store.Settings.TfaPath := dlg.FileName;
        finally
          Store.Unlock;
        end;
        Store.Save;
        Result := dlg.FileName;
      end;
    finally
      dlg.Free;
    end;
  end;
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
