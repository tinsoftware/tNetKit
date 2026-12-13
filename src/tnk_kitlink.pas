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
  TNK_PAGES: array[0..12] of string = ('scan', 'shares', 'inventory', 'endpoints', 'map', 'monitor', 'logs', 'security',
    'host', 'host-shares', 'tools', 'history', 'settings');   {noi18n}

{ gọi sớm lúc khởi động (giao diện & dòng lệnh) }
procedure KitLinkInit;
{ mở app Key với tham số; chưa có → hộp thoại cài. Purpose: câu ngắn "để làm gì" hiện trong hộp thoại. }
function KitOpenApp(const Key: string; const Args: array of string; const Purpose: string): Boolean;
{ dòng trạng thái cho trang Cài đặt › Ứng dụng liên kết }
function KitStatusText(const Key: string): string;
{ hộp thoại cài / chọn đường dẫn (không chạy app) – True nếu sau đó đã có app }
function KitInstallDialog(const Key, Purpose: string; out F: TKitFound): Boolean;
function KitChooseExe(const Key: string; out F: TKitFound): Boolean;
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

function KitStatusText(const Key: string): string;
var
  f: TKitFound;
begin
  f := KitFind(Key);
  if not f.Ok then
    Exit(_('Chưa có trên máy này.'));
  Result := f.Path;
  if f.Version <> '' then
    Result := Format(_('Phiên bản %s · %s'), [f.Version, f.Path]);
end;

function KitFindAppText(const Key: string; out Code: Integer): string;
var
  f: TKitFound;
  i: Integer;
begin
  i := KitApp(Key);
  if i < 0 then
  begin
    Code := 2;
    Exit(Format(_('Không biết app "%s" – dùng một trong: tfa, tnk, tva.'), [Key]));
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

function KitInstallDialog(const Key, Purpose: string; out F: TKitFound): Boolean;
var
  i: Integer;
  r: TModalResult;
  msg, err: string;
  sy: TSay;
  ok: Boolean;
begin
  Result := False;
  F := Default(TKitFound);
  i := KitApp(Key);
  if i < 0 then
    Exit;
  msg := Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]);
  if Purpose <> '' then
    msg := msg + LineEnding + LineEnding + Purpose;
  msg := msg + LineEnding + LineEnding + Format(_('Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào %s – không cần quyền quản trị.'),
    [KitInstallDir(Key)]);
  {$IFDEF LINUX}
  r := QuestionDlg(KIT_APPS[i].Name, Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]) +
    IfThen(Purpose <> '', LineEnding + LineEnding + Purpose, '') + LineEnding + LineEnding +
    _('Linux: cài gói .deb hoặc .tar.gz ở trang tải, rồi mở lại.'), mtInformation,
    [mrRetry, _('Chọn đường dẫn…'), mrAll, _('Mở trang tải'), mrCancel, _('Đóng')], 0);
  {$ELSE}
  r := QuestionDlg(KIT_APPS[i].Name, msg, mtInformation,
    [mrYes, _('Tải & cài tự động'), mrRetry, _('Chọn đường dẫn…'), mrAll, _('Mở trang tải'), mrCancel, _('Đóng')], 0);
  {$ENDIF}
  case r of
    mrYes:
      begin
        sy := TSay.Create;
        try
          Screen.Cursor := crHourGlass;
          try
            ok := KitInstall(Key, @sy.Say, F, err);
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
