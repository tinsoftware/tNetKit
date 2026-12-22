{ tNetKit – phần giao diện của tKit Link (tkit_link – bản gốc ở tFolderAudit, chép nguyên văn): khởi tạo (nối tải HTTP /
  SHA-256 / dịch, ghi danh tNetKit), mở app tinsoftware khác (tFolderAudit, tVideoAuto…) và hộp thoại khi app đó chưa có
  trên máy: Tải & cài tự động · Chọn đường dẫn… · Mở trang tải · Đóng. Quy ước chung: skill tkit-link
  (.claude/skills/tkit-link/SKILL.md). Mẫu: tfa_kitlink của tFolderAudit. }
unit tnk_kitlink;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tkit_link;

const
  { khả năng tNetKit nhận khi được app khác gọi (ghi danh + --capabilities) – thêm tham số mới thì thêm ở đây & bảng
    hợp đồng của skill tkit-link (bản gốc ở tFolderAudit) }
  TNK_CAPS = 'page,net-structure,shares,mcp,capabilities,find-app';   {noi18n}
  { giá trị --page tNetKit hiểu (bản giao diện) }
  TNK_PAGES: array[0..17] of string = ('scan', 'shares', 'inventory', 'endpoints', 'map', 'monitor', 'logs', 'security',
    'host', 'host-shares', 'net-apps', 'connections', 'listening', 'net-usage', 'power', 'tools', 'history', 'settings');   {noi18n}

{ gọi sớm lúc khởi động (giao diện & dòng lệnh) }
procedure KitLinkInit;
{ mở app Key với tham số; chưa có → hộp thoại cài. Purpose: câu ngắn "để làm gì" hiện trong hộp thoại. }
function KitOpenApp(const Key: string; const Args: array of string; const Purpose: string): Boolean;
{ hộp thoại cài / chọn đường dẫn (không chạy app) – True nếu sau đó đã có app }
function KitInstallDialog(const Key, Purpose: string; out F: TKitFound): Boolean;
function KitChooseExe(const Key: string; out F: TKitFound): Boolean;
{ chọn thư mục để cài / chuyển app Key tới (skill tkit-link mục 6c): gợi ý Suggest, cho chọn thư mục khác; thư mục có file khác
  → hỏi cài vào thư mục con <chọn>\<Tên>. '' = huỷ }
function KitPickDir(const Key, Suggest, Title: string; AskFirst: Boolean): string;
{ Cài đặt › Ứng dụng liên kết › Di chuyển… – chuyển thư mục cài của app khác }
function KitMoveDialog(const Key: string): Boolean;
{ --find-app <key>: chẩn đoán (đường dẫn, phiên bản, nguồn) – mã thoát 0 có / 1 chưa có / 2 sai khoá }
function KitFindAppText(const Key: string; out Code: Integer): string;

implementation

uses
  {$IFNDEF TNK_CONSOLE}Forms, Controls, Dialogs, LCLIntf,{$ENDIF}
  StrUtils, tnk_i18n, tnk_brand, tnk_update, tnk_model;

function Tr(const S: string): string;
begin
  Result := _(S);
end;

function Http(const Url: string; Dest: TStream; out Err: string): Boolean;
begin
  Result := HttpGetStream(Url, Dest, Err);
end;

function Sha(const FileName: string): string;
begin
  Result := LowerCase(Sha256File(FileName));
end;

procedure KitLinkInit;
begin
  KitHttpGet := @Http;
  KitSha256File := @Sha;
  KitTranslate := @Tr;
  KitRegisterSelf('tnk', AppVersion, TNK_CAPS);   {noi18n}
  { đường dẫn tFolderAudit người dùng đã chọn ở bản cũ (Cài đặt TfaPath) → đường dẫn tự chọn của tKit Link }
  if (Store <> nil) and (Store.Settings.TfaPath <> '') and FileExists(Store.Settings.TfaPath) and
    (KitManualPath('tfa') = '') then   {noi18n}
    KitSetManualPath('tfa', Store.Settings.TfaPath);   {noi18n}
end;

function KitFindAppText(const Key: string; out Code: Integer): string;
var
  f: TKitFound;
  i, k: Integer;
  keys: string;
begin
  i := KitApp(Key);
  if i < 0 then
  begin
    keys := '';
    for k := 0 to High(KIT_APPS) do
      keys := keys + IfThen(keys <> '', ', ', '') + KIT_APPS[k].Key;
    Code := 2;
    Exit(Format(_('Không biết app "%s" – dùng một trong: %s.'), [Key, keys]));
  end;
  f := KitFind(Key);
  if not f.Ok then
  begin
    Code := 1;
    Exit(Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]) + ' ' + KIT_APPS[i].Page);
  end;
  Code := 0;
  Result := KIT_APPS[i].Name + LineEnding +
    'path=' + f.Path + LineEnding +   {noi18n}
    'cli=' + f.Cli + LineEnding +   {noi18n}
    'version=' + f.Version + LineEnding +   {noi18n}
    'caps=' + f.Caps + LineEnding +   {noi18n}
    'source=' + f.Source;   {noi18n}
end;

{$IFDEF TNK_CONSOLE}
function KitPickDir(const Key, Suggest, Title: string; AskFirst: Boolean): string;
begin
  Result := Suggest;
end;

function KitMoveDialog(const Key: string): Boolean;
begin
  Result := False;
end;

function KitChooseExe(const Key: string; out F: TKitFound): Boolean;
begin
  F := Default(TKitFound);
  Result := False;
end;

function KitInstallDialog(const Key, Purpose: string; out F: TKitFound): Boolean;
begin
  F := KitFind(Key);
  Result := F.Ok;
end;

function KitOpenApp(const Key: string; const Args: array of string; const Purpose: string): Boolean;
var
  f: TKitFound;
begin
  f := KitFind(Key);
  Result := f.Ok and KitLaunch(f, Args);
end;
{$ELSE}

type
  TSay = class
    procedure Say(const M: string);
  end;

procedure TSay.Say(const M: string);
begin
  Screen.Cursor := crHourGlass;
  Application.ProcessMessages;
end;

function KitChooseExe(const Key: string; out F: TKitFound): Boolean;
var
  d: TOpenDialog;
  i: Integer;
begin
  Result := False;
  F := Default(TKitFound);
  i := KitApp(Key);
  if i < 0 then
    Exit;
  d := TOpenDialog.Create(nil);
  try
    d.Title := Format(_('Chọn %s'), [KIT_APPS[i].Name]);
    {$IFDEF WINDOWS}
    d.Filter := KIT_APPS[i].Exe + '.exe|' + KIT_APPS[i].Exe + '.exe|' + _('Chương trình') + '|*.exe';   {noi18n}
    {$ENDIF}
    if not d.Execute then
      Exit;
    if not SameText(ChangeFileExt(ExtractFileName(d.FileName), ''), KIT_APPS[i].Exe) then
    begin
      MessageDlg(Format(_('Cần chọn %s – tệp đã chọn: %s'), [KIT_APPS[i].Exe {$IFDEF WINDOWS} + '.exe'{$ENDIF},
        ExtractFileName(d.FileName)]), mtWarning, [mbOK], 0);
      Exit;
    end;
    KitSetManualPath(Key, d.FileName);
    F := KitFind(Key);
    Result := F.Ok;
  finally
    d.Free;
  end;
end;

function KitPickDir(const Key, Suggest, Title: string; AskFirst: Boolean): string;
var
  i: Integer;
  r: TModalResult;
  d: TSelectDirectoryDialog;
  dir: string;
begin
  Result := '';
  i := KitApp(Key);
  if i < 0 then
    Exit;
  dir := ExcludeTrailingPathDelimiter(Suggest);
  r := mrRetry;
  if AskFirst then
    r := QuestionDlg(KIT_APPS[i].Name, Format(_('%s – thư mục:'), [Title]) + LineEnding + LineEnding + dir, mtConfirmation,
      [mrOk, _('Dùng thư mục này'), mrRetry, _('Chọn thư mục khác…'), mrCancel, _('Huỷ')], 0);
  if r = mrCancel then
    Exit;
  if r = mrRetry then
  begin
    d := TSelectDirectoryDialog.Create(nil);
    try
      d.Title := Format(_('%s – chọn thư mục (cài thẳng vào thư mục này, không tạo thêm thư mục con)'), [Title]);
      d.InitialDir := ExtractFilePath(dir);
      d.Options := d.Options + [ofCreatePrompt];
      if not d.Execute then
        Exit;
      dir := ExcludeTrailingPathDelimiter(d.FileName);
    finally
      d.Free;
    end;
  end;
  // thư mục có file của thứ khác → đề nghị thư mục con mang tên app (tránh trộn file)
  if KitDirKind(Key, dir) = kdOther then
  begin
    r := QuestionDlg(KIT_APPS[i].Name, Format(_('Thư mục %s đã có tệp khác (không phải %s).'), [dir, KIT_APPS[i].Name]) +
      LineEnding + LineEnding + Format(_('Cài vào thư mục con %s?'), [IncludeTrailingPathDelimiter(dir) + KIT_APPS[i].Name]),
      mtConfirmation, [mrYes, Format(_('Dùng %s'), [KIT_APPS[i].Name + PathDelim]), mrNo, _('Cài thẳng vào đây'), mrCancel, _('Huỷ')], 0);
    case r of
      mrYes: dir := IncludeTrailingPathDelimiter(dir) + KIT_APPS[i].Name;
      mrNo: ;
    else
      Exit;
    end;
  end;
  Result := dir;
end;

function KitMoveDialog(const Key: string): Boolean;
var
  i: Integer;
  old, dst, err: string;
  sy: TSay;
  ok: Boolean;
begin
  Result := False;
  i := KitApp(Key);
  if i < 0 then
    Exit;
  old := KitInstalledDir(Key);
  if old = '' then
  begin
    MessageDlg(Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]), mtInformation, [mbOK], 0);
    Exit;
  end;
  dst := KitPickDir(Key, KitSuggestDir(Key), Format(_('Di chuyển %s'), [KIT_APPS[i].Name]), False);
  if dst = '' then
    Exit;
  if KitDirKind(Key, dst) <> kdEmpty then
    dst := IncludeTrailingPathDelimiter(dst) + KIT_APPS[i].Name;
  if MessageDlg(Format(_('Di chuyển %s'), [KIT_APPS[i].Name]),
    Format(_('Từ: %s'), [old]) + LineEnding + Format(_('Tới: %s'), [dst]) + LineEnding + LineEnding +
    _('Chép cả thư mục (giữ cấu hình), kiểm tra đủ tệp rồi mới xoá chỗ cũ; sửa lối tắt Desktop / Start menu. Lần mở đầu ở chỗ mới, app đó tự sửa menu Explorer, lịch chạy, trợ lý AI.'),
    mtConfirmation, [mbOK, mbCancel], 0) <> mrOK then
    Exit;
  sy := TSay.Create;
  try
    Screen.Cursor := crHourGlass;
    try
      ok := KitMoveApp(Key, dst, @sy.Say, err);
    finally
      Screen.Cursor := crDefault;
    end;
  finally
    sy.Free;
  end;
  if not ok then
  begin
    MessageDlg(Format(_('Không chuyển được %s: %s'), [KIT_APPS[i].Name, err]), mtError, [mbOK], 0);
    Exit;
  end;
  if err <> '' then
    MessageDlg(err, mtWarning, [mbOK], 0)
  else
    MessageDlg(Format(_('Đã chuyển %s tới %s.'), [KIT_APPS[i].Name, dst]), mtInformation, [mbOK], 0);
  Result := True;
end;

function KitInstallDialog(const Key, Purpose: string; out F: TKitFound): Boolean;
var
  i: Integer;
  r: TModalResult;
  msg, err, dir: string;
  sy: TSay;
  ok: Boolean;
begin
  Result := False;
  F := Default(TKitFound);
  i := KitApp(Key);
  if i < 0 then
    Exit;
  msg := KitNotFoundText(Key, Purpose);
  {$IFDEF LINUX}
  r := QuestionDlg(KIT_APPS[i].Name, msg, mtInformation,
    [mrRetry, KitDlgCaption(1), mrAll, KitDlgCaption(2), mrCancel, KitDlgCaption(3)], 0);
  {$ELSE}
  r := QuestionDlg(KIT_APPS[i].Name, msg, mtInformation,
    [mrYes, KitDlgCaption(0), mrRetry, KitDlgCaption(1), mrAll, KitDlgCaption(2), mrCancel, KitDlgCaption(3)], 0);
  {$ENDIF}
  case r of
    mrYes:
      begin
        dir := KitPickDir(Key, KitSuggestDir(Key), Format(_('Cài %s'), [KIT_APPS[i].Name]), True);
        if dir = '' then
          Exit;
        sy := TSay.Create;
        try
          Screen.Cursor := crHourGlass;
          try
            ok := KitInstallTo(Key, dir, @sy.Say, F, err);
          finally
            Screen.Cursor := crDefault;
          end;
        finally
          sy.Free;
        end;
        if not ok then
        begin
          MessageDlg(Format(_('Không cài được %s: %s'), [KIT_APPS[i].Name, err]) + LineEnding + LineEnding +
            _('Có thể tải tay ở trang tải.'), mtError, [mbOK], 0);
          Exit;
        end;
        AuditLog('kit-install', KIT_APPS[i].Name + ' ' + F.Path);   {noi18n}
        Result := True;
      end;
    mrRetry:
      Result := KitChooseExe(Key, F);
    mrAll:
      OpenURL(KIT_APPS[i].Page);
  end;
end;

function KitOpenApp(const Key: string; const Args: array of string; const Purpose: string): Boolean;
var
  f: TKitFound;
  i: Integer;
begin
  Result := False;
  i := KitApp(Key);
  if i < 0 then
    Exit;
  f := KitFind(Key);
  if not f.Ok and not KitInstallDialog(Key, Purpose, f) then
    Exit;
  // app chưa khai khả năng (bản cũ / chưa từng chạy): mở thường, không truyền tham số mới
  if (Length(Args) > 0) and (f.Caps = '') then
    Result := KitLaunch(f, [])
  else
    Result := KitLaunch(f, Args);
  if not Result then
    MessageDlg(Format(_('Không mở được %s (%s).'), [KIT_APPS[i].Name, f.Path]), mtError, [mbOK], 0);
end;
{$ENDIF}

end.
