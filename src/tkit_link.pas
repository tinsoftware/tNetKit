{ tKit Link – liên kết giữa các app máy tính tinsoftware (tFolderAudit, tNetKit, tVideoAuto…).
  BẢN GỐC: tinsoftware/tFolderAudit (src/tkit_link.pas) – chép NGUYÊN VĂN sang app tKit khác; quy ước ở skill tkit-link
  (.claude/skills/tkit-link/SKILL.md). Sửa thì sửa bản gốc trước rồi chép sang các app.

  1. Ghi danh: mỗi lần mở, app ghi đường dẫn exe + phiên bản + khả năng của mình (KitRegisterSelf)
     • Windows: HKCU\Software\tinsoftware\Apps\<Tên app>  (không cần quyền quản trị; app portable dời chỗ tự cập nhật)
     • Linux / macOS: ~/.config/tinsoftware/apps.ini – mục [<Tên app>]
  2. Tìm app khác (KitFind): đường dẫn tự chọn → ghi danh (exe còn tồn tại) → cạnh / cùng thư mục cha → chỗ cài quen thuộc.
  3. Chưa có: tự cài từ GitHub Release chính thức (KitInstall – HTTPS, SHA-256 bắt buộc, không cần quyền quản trị) hoặc mở trang tải.
  4. Chạy: KitLaunch(app, tham số) – tham số theo hợp đồng từng app (skill tkit-link).
  Chỉ phụ thuộc RTL / FCL; tải HTTP và SHA-256 do app nối vào (KitHttpGet, KitSha256File). Không LCL. }
unit tkit_link;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TKitAppDef = record
    Key: string;        // tfa · tnk · tva
    Name: string;       // tên thật = tên mục ghi danh
    Exe: string;        // tên exe giao diện (không đuôi)
    Cli: string;        // tên exe dòng lệnh Windows (không đuôi) – '' nếu không có
    CliUnix: string;    // tên lệnh dòng lệnh Linux / macOS
    Repo: string;       // kho GitHub chứa Release chính thức
    Page: string;       // trang giới thiệu / tải
  end;

  TKitFound = record
    Ok: Boolean;
    Path: string;       // exe giao diện
    Cli: string;        // exe dòng lệnh ('' nếu không có)
    Version: string;    // '' nếu không rõ (tìm thấy theo vị trí, chưa từng chạy)
    Caps: string;       // khả năng, ngăn cách "," – VD "page,source-file,source-set,mcp"
    Source: string;     // manual · registry · sibling · known
  end;

  TKitHttpGet = function(const Url: string; Dest: TStream; out Err: string): Boolean;
  TKitSha256File = function(const FileName: string): string;
  TKitProgress = procedure(const Msg: string) of object;
  TKitTranslate = function(const S: string): string;

const
  KIT_APPS: array[0..6] of TKitAppDef = (
    (Key: 'tfa'; Name: 'tFolderAudit'; Exe: 'tFolderAudit'; Cli: 'tFolderAudit-cli'; CliUnix: 'tfolderaudit-cli';
     Repo: 'tinsoftware/tFolderAudit-releases'; Page: 'https://tinsoftware.net/app/tfolderaudit'),
    (Key: 'tnk'; Name: 'tNetKit'; Exe: 'tNetKit'; Cli: 'tNetKit-cli'; CliUnix: 'tnkcli';
     Repo: 'tinsoftware/tNetKit'; Page: 'https://tinsoftware.net/app/tnetkit'),
    (Key: 'tva'; Name: 'tVideoAuto'; Exe: 'tVideoAuto'; Cli: 'tVideoAuto-cli'; CliUnix: 'tVideoAuto-cli';
     Repo: 'tinsoftware/tVideoAuto-releases'; Page: 'https://tinsoftware.net/app/tvideoauto'),
    (Key: 'tck'; Name: 'tCleanKit'; Exe: 'tCleanKit'; Cli: 'tCleanKit-cli'; CliUnix: 'tcleankit-cli';
     Repo: 'tinsoftware/tCleanKit-releases'; Page: 'https://tinsoftware.net/app/tcleankit'),
    (Key: 'tmk'; Name: 'tMediaKit'; Exe: 'tMediaKit'; Cli: 'tMediaKit-cli'; CliUnix: 'tMediaKit-cli';
     Repo: 'tinsoftware/tMediaKit-releases'; Page: 'https://tinsoftware.net/app/tmediakit'),
    (Key: 'tdk'; Name: 'tDesKit'; Exe: 'tDesKit'; Cli: 'tDesKit-cli'; CliUnix: 'tDesKit-cli';
     Repo: 'tinsoftware/tDesKit-releases'; Page: 'https://tinsoftware.net/app/tdeskit'),
    (Key: 'tcc'; Name: 'tCamKit'; Exe: 'tCamKit'; Cli: 'tCamKit-cli'; CliUnix: 'tCamKit-cli';
     Repo: 'tinsoftware/tCamKit-releases'; Page: 'https://tinsoftware.net/app/tcamkit'));

var
  KitHttpGet: TKitHttpGet = nil;      // app nối hàm tải HTTPS của mình (bắt buộc cho KitInstall)
  KitSha256File: TKitSha256File = nil; // app nối hàm SHA-256 (bắt buộc cho KitInstall)
  KitTranslate: TKitTranslate = nil;   // app nối hàm dịch giao diện (chữ trong unit viết tiếng Việt, bọc _())

function KitApp(const Key: string): Integer;
{ ghi danh app đang chạy (gọi lúc khởi động, cả bản giao diện lẫn dòng lệnh) }
procedure KitRegisterSelf(const Key, Version, Caps: string);
{ tìm app khác trên máy }
function KitFind(const Key: string): TKitFound;
{ đường dẫn người dùng tự chọn ('' = bỏ) }
procedure KitSetManualPath(const Key, ExePath: string);
function KitManualPath(const Key: string): string;
{ app có khả năng Cap không (theo ghi danh) – app chưa từng chạy (Caps rỗng) coi như KHÔNG có }
function KitHasCap(const F: TKitFound; const Cap: string): Boolean;
{ chạy app (không chờ); Args đã có dấu ngoặc kép nếu cần (dùng KitQuote) }
function KitLaunch(const F: TKitFound; const Args: array of string): Boolean;
function KitQuote(const S: string): string;
{ thư mục cài mặc định khi tự cài (không cần quyền quản trị) }
function KitInstallDir(const Key: string): string;
{ tự cài bản mới nhất từ Release chính thức: tải gói đúng nền tảng, kiểm SHA-256, giải nén vào KitInstallDir.
  Windows & macOS: gói .zip. Linux: trả lỗi (dùng gói .deb / .tar.gz của app – mở trang tải). }
function KitInstall(const Key: string; Progress: TKitProgress; out Found: TKitFound; out Err: string): Boolean;
{ ---- Thư mục cài & di chuyển (skill tkit-link mục 6c) ---- }
type
  TKitDirKind = (kdEmpty, kdSameApp, kdOther);   // thư mục trống / chưa có · đã có app này · có file khác
  TKitMovedProc = procedure(const OldDir, NewDir: string);
var
  { app gán: sửa đường dẫn riêng của app sau khi thư mục cài đổi chỗ (menu Explorer, lịch, MCP, khởi động cùng máy…) –
    gọi bởi KitHandleMoved lúc exe ở chỗ mới mở lần đầu }
  KitOnMoved: TKitMovedProc = nil;
{ thư mục gợi ý khi cài: cạnh các app tKit đã có (VD E:\SOFTWARE\tFolderAudit → E:\SOFTWARE\tNetKit), không có thì
  %LOCALAPPDATA%\tinsoftware\<Tên> · ~/.local/opt/tinsoftware/<tên> }
function KitSuggestDir(const Key: string): string;
{ chỗ MỚI cho app Key (bỏ qua chỗ đang cài – dùng khi di chuyển) }
function KitSuggestNewDir(const Key: string): string;
{ thư mục Dir trống / đã có app Key / có file khác }
function KitDirKind(const Key, Dir: string): TKitDirKind;
{ như KitInstall nhưng cài THẲNG vào Dir (gói có một thư mục gốc thì bỏ cấp đó – không lồng thêm thư mục con) }
function KitInstallTo(const Key, Dir: string; Progress: TKitProgress; out Found: TKitFound; out Err: string): Boolean;
{ thư mục đang cài app Key ('' = chưa có) }
function KitInstalledDir(const Key: string): string;
{ app Key có đang chạy không (Windows: exe bị khoá) }
function KitAppRunning(const Key: string): Boolean;
{ chép cả cây thư mục (ghi đè; tệp đang khoá thì đổi tên .old rồi chép) }
function KitCopyTree(const Src, Dst: string; out Files: Integer; out Bytes: Int64; out Err: string): Boolean;
function KitDeleteTree(const Dir: string): Boolean;
{ sửa lối tắt (.lnk) Desktop / Start menu đang trỏ vào thư mục cũ – Windows, trả số lối tắt đã sửa }
function KitFixShortcuts(const OldDir, NewDir: string): Integer;
{ di chuyển thư mục cài của app KHÁC (đang không chạy): chép → kiểm tra → xoá chỗ cũ → sửa ghi danh, đường dẫn tự chọn,
  lối tắt; app đó tự sửa phần riêng khi mở lần đầu ở chỗ mới (MovedFrom) }
function KitMoveApp(const Key, NewDir: string; Progress: TKitProgress; out Err: string): Boolean;
{ di chuyển CHÍNH app đang chạy – bước 1: chép sang NewDir, đánh dấu MovedFrom, trả exe mới. Nơi gọi chạy exe mới với
  --moved-from "<thư mục cũ>" rồi thoát; exe mới gọi KitHandleMoved }
function KitMoveSelfPrepare(const Key, NewDir: string; Progress: TKitProgress; out NewExe, Err: string): Boolean;
{ gọi lúc khởi động: có đánh dấu MovedFrom (hoặc --moved-from) → chờ bản cũ thoát, xoá thư mục cũ, sửa lối tắt, gọi KitOnMoved.
  Trả thư mục cũ ('' = không có việc gì) }
function KitHandleMoved(const Key: string): string;

{ JSON cho tham số --capabilities: {"app":…,"key":…,"version":…,"caps":[…],"exe":…} }
function KitCapabilitiesJson(const Key, Version, Caps: string): string;
{ tên menu con của app trong menu chuột phải Explorer (QUY TẮC CHUNG tKit): các chữ cách nhau 1 dấu cách –
  "tFolderAudit" → "t F o l d e r A u d i t" (dễ nhận ra giữa menu của app khác, giống nhau mọi app tKit) }
function KitMenuTitle(const AppName: string): string;
{ so phiên bản 1.0.10 > 1.0.9 (từng phần số) }
function KitCompareVersions(const A, B: string): Integer;

{ ---- Giao diện chung – trang Cài đặt › Ứng dụng liên kết & hộp thoại "chưa có" (GIỐNG HỆT ở mọi app, skill tkit-link mục 6) ---- }
type
  TKitAction = (kaOpen, kaInstall, kaChoose, kaMove, kaAbout);   // thứ tự nút trên mỗi app (kaMove chỉ hiện khi đã có)
const
  KIT_LINK_ICON = 'link';                                  // biểu tượng Lucide của trang
  KIT_ACTION_ICON: array[TKitAction] of string = ('play', 'file-down', 'folder-open', 'folder-input', 'info');
{ tên trang "Ứng dụng liên kết" }
function KitLinkTitle: string;
{ đoạn giới thiệu đầu trang }
function KitLinkIntro: string;
{ một câu "app này làm gì" – hiện dưới tên app trên trang & trong hộp thoại chưa có }
function KitAppDesc(const Key: string): string;
{ dòng trạng thái: "Đã có · phiên bản 1.0.11 · C:\…\tNetKit.exe" / "Chưa có trên máy này." }
function KitStatusText(const Key: string): string;
{ chữ trên nút }
function KitActionCaption(A: TKitAction): string;
{ nội dung hộp thoại khi app chưa có (Purpose = câu riêng của nơi gọi, '' = dùng KitAppDesc) }
function KitNotFoundText(const Key, Purpose: string): string;
{ chữ nút hộp thoại: 0 Tải & cài tự động · 1 Chọn đường dẫn… · 2 Mở trang tải · 3 Đóng · 4 Tải & cài lại (app đã có) – đã viết "&&" sẵn cho nút
  hộp thoại chuẩn (QuestionDlg / TButton); nút tự vẽ chữ thì đổi "&&" về "&" }
function KitDlgCaption(I: Integer): string;
{ ô giới thiệu app khác (thanh trạng thái): NameOrKey = tên ("tNetKit") hoặc khoá ("tnk").
  Đã có trên máy → mở app, True; chưa có / không mở được → False (nơi gọi mở trang giới thiệu). }
function KitLaunchIfInstalled(const NameOrKey: string): Boolean;
{ chú thích dòng 2 của ô giới thiệu – cùng một câu ở mọi app }
function KitPromoHint: string;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry, ShellApi, Process, base64,{$ENDIF}
  {$IFDEF UNIX}BaseUnix, Unix,{$ENDIF}
  IniFiles, StrUtils, DateUtils, Math, fpjson, jsonparser, zipper;

function _(const S: string): string;
begin
  if Assigned(KitTranslate) then
    Result := KitTranslate(S)
  else
    Result := S;
end;

const
  REG_BASE = 'Software\tinsoftware\Apps\';
  REG_MANUAL = 'Software\tinsoftware\AppsManual';

function KitApp(const Key: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(KIT_APPS) do
    if SameText(KIT_APPS[i].Key, Key) then
      Exit(i);
  Result := -1;
end;

function ExeExt: string;
begin
  {$IFDEF WINDOWS}
  Result := '.exe';
  {$ELSE}
  Result := '';
  {$ENDIF}
end;

function SelfExe: string;
begin
  Result := ExpandFileName(ParamStr(0));
  {$IFDEF LINUX}
  Result := fpReadLink('/proc/self/exe');
  if Result = '' then
    Result := ExpandFileName(ParamStr(0));
  {$ENDIF}
end;

{$IFNDEF WINDOWS}
function IniFile: string;
var
  d: string;
begin
  d := SysUtils.GetEnvironmentVariable('XDG_CONFIG_HOME');
  if d = '' then
    d := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('HOME')) + '.config';
  Result := IncludeTrailingPathDelimiter(d) + 'tinsoftware' + PathDelim + 'apps.ini';
end;
{$ENDIF}

{ đọc / ghi bảng ghi danh (Windows: HKCU – các nền tảng khác: apps.ini); TKIT_APPS_INI = tệp ini riêng (kiểm thử) }
function TestIni: string;
begin
  Result := SysUtils.GetEnvironmentVariable('TKIT_APPS_INI');
end;

procedure RegWrite(const Section: string; const Names, Values: array of string);
var
  i: Integer;
  ini: TIniFile;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  {$IFDEF WINDOWS}
  if TestIni = '' then
  begin
    r := TRegistry.Create(KEY_WRITE);
    try
      r.RootKey := HKEY_CURRENT_USER;
      if r.OpenKey(REG_BASE + Section, True) then
      begin
        for i := 0 to High(Names) do
          r.WriteString(Names[i], Values[i]);
        r.CloseKey;
      end;
    except
      // không ghi được registry (chính sách nhóm) – bỏ qua
    end;
    r.Free;
    Exit;
  end;
  {$ENDIF}
  try
    if TestIni <> '' then
      ini := TIniFile.Create(TestIni)
    else
    begin
      {$IFNDEF WINDOWS}
      ForceDirectories(ExtractFileDir(IniFile));
      ini := TIniFile.Create(IniFile);
      {$ELSE}
      Exit;
      {$ENDIF}
    end;
    try
      for i := 0 to High(Names) do
        ini.WriteString(Section, Names[i], Values[i]);
    finally
      ini.Free;
    end;
  except
    // thư mục cấu hình không ghi được – bỏ qua
  end;
end;

function RegRead(const Section, Name: string): string;
var
  ini: TIniFile;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  Result := '';
  {$IFDEF WINDOWS}
  if TestIni = '' then
  begin
    r := TRegistry.Create(KEY_READ);
    try
      r.RootKey := HKEY_CURRENT_USER;
      if r.OpenKeyReadOnly(REG_BASE + Section) then
      begin
        if r.ValueExists(Name) then
          Result := r.ReadString(Name);
        r.CloseKey;
      end;
    except
    end;
    r.Free;
    Exit;
  end;
  {$ENDIF}
  try
    if TestIni <> '' then
      ini := TIniFile.Create(TestIni)
    else
    begin
      {$IFNDEF WINDOWS}
      if not FileExists(IniFile) then
        Exit;
      ini := TIniFile.Create(IniFile);
      {$ELSE}
      Exit;
      {$ENDIF}
    end;
    try
      Result := ini.ReadString(Section, Name, '');
    finally
      ini.Free;
    end;
  except
  end;
end;

procedure KitRegisterSelf(const Key, Version, Caps: string);
var
  i: Integer;
  exe, cli, dir: string;
begin
  i := KitApp(Key);
  if i < 0 then
    Exit;
  exe := SelfExe;
  dir := ExtractFilePath(exe);
  // bản giao diện & dòng lệnh nằm cùng thư mục: ghi cả hai, dù đang chạy bản nào
  {$IFDEF WINDOWS}
  if KIT_APPS[i].Cli <> '' then
    cli := dir + KIT_APPS[i].Cli + '.exe'
  else
    cli := '';
  if FileExists(dir + KIT_APPS[i].Exe + '.exe') then
    exe := dir + KIT_APPS[i].Exe + '.exe';
  {$ELSE}
  if KIT_APPS[i].CliUnix <> '' then
  begin
    cli := dir + KIT_APPS[i].CliUnix;
    if not FileExists(cli) then
      cli := dir + KIT_APPS[i].Cli;
  end
  else
    cli := '';
  if FileExists(dir + KIT_APPS[i].Exe) then
    exe := dir + KIT_APPS[i].Exe;
  {$ENDIF}
  if (cli <> '') and not FileExists(cli) then
    cli := '';
  // chỉ có bản dòng lệnh (Docker / NAS / máy chủ): Path để trống – app khác không mở nhầm như app giao diện
  if (cli <> '') and SameText(exe, cli) then
    exe := '';
  if (exe = '') and (cli = '') then
    Exit;
  RegWrite(KIT_APPS[i].Name, ['Path', 'Cli', 'Version', 'Caps', 'LastRun'],
    [exe, cli, Version, Caps, FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
end;

procedure KitSetManualPath(const Key, ExePath: string);
var
  i: Integer;
begin
  i := KitApp(Key);
  if i >= 0 then
    RegWrite(KIT_APPS[i].Name, ['ManualPath'], [ExePath]);
end;

function KitManualPath(const Key: string): string;
var
  i: Integer;
begin
  i := KitApp(Key);
  if i < 0 then
    Exit('');
  Result := RegRead(KIT_APPS[i].Name, 'ManualPath');
end;

function KitInstallDir(const Key: string): string;
var
  i: Integer;
  base: string;
begin
  i := KitApp(Key);
  {$IFDEF WINDOWS}
  base := SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  if base = '' then
    base := SysUtils.GetEnvironmentVariable('APPDATA');
  Result := IncludeTrailingPathDelimiter(base) + 'tinsoftware' + PathDelim + KIT_APPS[Max(0, i)].Name + PathDelim;
  {$ELSE}
  Result := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('HOME')) + '.local' + PathDelim + 'opt' + PathDelim +
    'tinsoftware' + PathDelim + LowerCase(KIT_APPS[Max(0, i)].Name) + PathDelim;
  {$ENDIF}
end;

{ exe giao diện + dòng lệnh trong thư mục D (nếu có) }
function ProbeDir(I: Integer; const D: string; out F: TKitFound): Boolean;
var
  dd, p: string;
begin
  F := Default(TKitFound);
  dd := IncludeTrailingPathDelimiter(D);
  p := dd + KIT_APPS[I].Exe + ExeExt;
  Result := FileExists(p);
  if not Result then
    Exit;
  F.Ok := True;
  F.Path := p;
  {$IFDEF WINDOWS}
  if (KIT_APPS[I].Cli <> '') and FileExists(dd + KIT_APPS[I].Cli + '.exe') then
    F.Cli := dd + KIT_APPS[I].Cli + '.exe';
  {$ELSE}
  if (KIT_APPS[I].CliUnix <> '') and FileExists(dd + KIT_APPS[I].CliUnix) then
    F.Cli := dd + KIT_APPS[I].CliUnix
  else if (KIT_APPS[I].Cli <> '') and FileExists(dd + KIT_APPS[I].Cli) then
    F.Cli := dd + KIT_APPS[I].Cli;
  {$ENDIF}
end;

function KitFind(const Key: string): TKitFound;
var
  i: Integer;
  p, self_, parent, nm: string;
  cands: TStringList;
  c: string;
begin
  Result := Default(TKitFound);
  i := KitApp(Key);
  if i < 0 then
    Exit;
  nm := KIT_APPS[i].Name;
  // 1. người dùng tự chọn
  p := KitManualPath(Key);
  if (p <> '') and FileExists(p) and ProbeDir(i, ExtractFilePath(p), Result) then
  begin
    Result.Path := p;
    Result.Source := 'manual';
  end
  // 2. ghi danh (app đã từng chạy trên máy)
  else
  begin
    p := RegRead(nm, 'Path');
    if (p <> '') and FileExists(p) then
    begin
      Result.Ok := True;
      Result.Path := p;
      Result.Cli := RegRead(nm, 'Cli');
      if (Result.Cli <> '') and not FileExists(Result.Cli) then
        Result.Cli := '';
      Result.Source := 'registry';
    end;
  end;
  if not Result.Ok then
  begin
    // 3. cùng thư mục / thư mục bên cạnh (VD D:\Tools\tNetKit ↔ D:\Tools\tFolderAudit) · 4. chỗ cài quen thuộc
    self_ := ExtractFilePath(SelfExe);
    parent := ExtractFilePath(ExcludeTrailingPathDelimiter(self_));
    cands := TStringList.Create;
    try
      cands.Add(self_);
      cands.Add(parent + nm);
      cands.Add(parent + LowerCase(nm));
      cands.Add(parent + nm + '-win64');
      cands.Add(parent + nm + '-linux-x86_64');
      cands.Add(KitInstallDir(Key));
      p := RegRead(nm, 'InstallDir');
      if p <> '' then
        cands.Add(p);
      {$IFNDEF WINDOWS}
      cands.Add(IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('HOME')) + '.local' + PathDelim + 'opt' + PathDelim +
        LowerCase(nm));   // chỗ tự cài của bản cũ
      {$ENDIF}
      {$IFDEF WINDOWS}
      cands.Add(IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('LOCALAPPDATA')) + 'Programs' + PathDelim + nm);
      cands.Add(IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('ProgramFiles')) + nm);
      cands.Add(IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('ProgramFiles')) + 'tinsoftware' + PathDelim + nm);
      {$ELSE}
      cands.Add('/opt/' + LowerCase(nm));
      cands.Add('/usr/local/bin');
      cands.Add('/usr/bin');
      cands.Add('/Applications/' + nm + '.app/Contents/MacOS');
      {$ENDIF}
      for c in cands do
        if ProbeDir(i, c, Result) then
        begin
          Result.Source := IfThen(c = KitInstallDir(Key), 'installed', IfThen(Pos(parent, c) = 1, 'sibling', 'known'));
          Break;
        end;
    finally
      cands.Free;
    end;
  end;
  if Result.Ok then
  begin
    // phiên bản & khả năng chỉ tin khi ghi danh trỏ đúng exe này
    if SameText(RegRead(nm, 'Path'), Result.Path) then
    begin
      Result.Version := RegRead(nm, 'Version');
      Result.Caps := RegRead(nm, 'Caps');
    end;
  end;
end;

function KitHasCap(const F: TKitFound; const Cap: string): Boolean;
begin
  Result := Pos(',' + LowerCase(Cap) + ',', ',' + LowerCase(StringReplace(F.Caps, ' ', '', [rfReplaceAll])) + ',') > 0;
end;

function KitQuote(const S: string): string;
{$IFNDEF WINDOWS}
var
  i: Integer;
  safe: Boolean;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  if (S <> '') and (Pos(' ', S) = 0) and (Pos('"', S) = 0) then
    Exit(S);
  {$ELSE}
  // shell Unix: chỉ để trần khi toàn ký tự an toàn – ; & $ ` ' ( ) | < > … luôn bọc '…'
  safe := S <> '';
  for i := 1 to Length(S) do
    if not (S[i] in ['A'..'Z', 'a'..'z', '0'..'9', '/', '.', '_', '-', '+', '=', ':', ',', '@', '%']) then
    begin
      safe := False;
      Break;
    end;
  if safe then
    Exit(S);
  {$ENDIF}
  {$IFDEF WINDOWS}
  // dấu \ cuối trước dấu " đóng phải nhân đôi (\\máy\chia sẻ\ → "\\máy\chia sẻ\\")
  if (S <> '') and (S[Length(S)] = '\') then
    Result := '"' + S + '\"'
  else
    Result := '"' + S + '"';
  {$ELSE}
  Result := '''' + StringReplace(S, '''', '''\''''', [rfReplaceAll]) + '''';
  {$ENDIF}
end;

function KitLaunch(const F: TKitFound; const Args: array of string): Boolean;
var
  a, s: string;
  {$IFDEF WINDOWS}
  wa, wp, wd: UnicodeString;
  {$ENDIF}
begin
  Result := False;
  if not F.Ok or not FileExists(F.Path) then
    Exit;
  a := '';
  for s in Args do
    a := a + IfThen(a <> '', ' ', '') + s;
  {$IFDEF WINDOWS}
  wp := UnicodeString(F.Path);
  wa := UnicodeString(a);
  wd := UnicodeString(ExtractFilePath(F.Path));
  Result := ShellExecuteW(0, 'open', PWideChar(wp), PWideChar(wa), PWideChar(wd), SW_SHOWNORMAL) > 32;
  {$ELSE}
  Result := fpSystem('setsid ' + KitQuote(F.Path) + ' ' + a + ' >/dev/null 2>&1 </dev/null &') <> -1;
  {$ENDIF}
end;

function KitCompareVersions(const A, B: string): Integer;
var
  pa, pb: TStringArray;
  i, x, y: Integer;
begin
  pa := A.TrimLeft(['v', 'V']).Split(['.', '-']);
  pb := B.TrimLeft(['v', 'V']).Split(['.', '-']);
  for i := 0 to Max(Length(pa), Length(pb)) - 1 do
  begin
    x := 0;
    y := 0;
    if i < Length(pa) then x := StrToIntDef(pa[i], 0);
    if i < Length(pb) then y := StrToIntDef(pb[i], 0);
    if x <> y then
      Exit(Sign(x - y));
  end;
  Result := 0;
end;

function JsonEsc(const S: string): string;
begin
  Result := TJSONString.Create(S).AsJSON;
end;

function KitLinkTitle: string;
begin
  Result := _('Ứng dụng liên kết');
end;

function KitLinkIntro: string;
begin
  // 2 câu _() riêng: chuỗi > 255 byte làm hỏng bảng dịch nhúng của tVideoAuto / tNetKit
  Result := _('Các app máy tính của tinsoftware tự tìm thấy nhau trên máy này (mỗi app tự ghi danh khi mở – không cần cài đặt, không cần quyền quản trị) để gửi việc qua lại.') +
    ' ' + _('App chưa có thì cài tự động từ trang phát hành chính thức (kiểm tra SHA-256).');
end;

function KitAppDesc(const Key: string): string;
begin
  if SameText(Key, 'tfa') then
    Result := _('Kiểm kê dung lượng & phân quyền thư mục, file trùng lặp, báo cáo cho IT.')
  else if SameText(Key, 'tnk') then
    Result := _('Quét mạng nội bộ, kho thiết bị, giám sát – tìm thư mục chia sẻ rồi gửi sang tFolderAudit kiểm kê.')
  else if SameText(Key, 'tva') then
    Result := _('Tải video / playlist theo quy tắc, quản lý thư viện video và xử lý hàng loạt (cắt, đổi khung, tốc độ…).')
  else if SameText(Key, 'tck') then
    Result := _('Dọn rác hệ thống, trình duyệt, Zalo, cache AI & lập trình an toàn – xem trước, cách ly, hoàn tác.')
  else if SameText(Key, 'tmk') then
    Result := _('Dựng video, làm karaoke, sửa audio và ảnh trong một app – xử lý hết trên máy.')
  else if SameText(Key, 'tdk') then
    Result := _('Điều khiển máy tính từ xa trong mạng nội bộ / VPN (mã hóa đầu cuối, không tài khoản), truyền tệp, trình chiếu và quay màn hình.')
  else if SameText(Key, 'tcc') then
    Result := _('Xem, tìm, ghi hình camera mọi hãng trên một màn hình (ONVIF / RTSP), sức khoẻ camera & đầu ghi.')
  else
    Result := '';
end;

function KitStatusText(const Key: string): string;
var
  f: TKitFound;
  p: string;
begin
  f := KitFind(Key);
  if not f.Ok then
    Exit(_('Chưa có trên máy này.'));
  p := f.Path;
  if p = '' then
    p := f.Cli;
  if f.Version <> '' then
    Result := Format(_('Đã có · phiên bản %s · %s'), [f.Version, p])
  else
    Result := Format(_('Đã có · %s'), [p]);
  if f.Source = 'manual' then
    Result := Result + ' ' + _('(đường dẫn tự chọn)');
end;

function KitActionCaption(A: TKitAction): string;
begin
  case A of
    kaOpen: Result := _('Mở');
    kaInstall: Result := _('Cài / cài lại…');
    kaChoose: Result := _('Chọn đường dẫn…');
    kaMove: Result := _('Di chuyển…');
  else
    Result := _('Giới thiệu');
  end;
end;

function KitNotFoundText(const Key, Purpose: string): string;
var
  i: Integer;
  p: string;
  f: TKitFound;
begin
  i := KitApp(Key);
  if i < 0 then
    Exit('');
  p := Purpose;
  if p = '' then
    p := KitAppDesc(Key);
  f := KitFind(Key);
  if f.Ok then
  begin
    // nút Cài / cài lại… khi app đã có: không báo "chưa có"
    if f.Version <> '' then
      Result := Format(_('%s đã có trên máy này (phiên bản %s).'), [KIT_APPS[i].Name, f.Version])
    else
      Result := Format(_('%s đã có trên máy này.'), [KIT_APPS[i].Name]);
    Result := Result + LineEnding + KitInstalledDir(Key);
    {$IFNDEF LINUX}
    Result := Result + LineEnding + LineEnding + Format(_('Tải & cài lại: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256) và cài đè vào %s – giữ nguyên cấu hình, không cần quyền quản trị. Đóng %s trước khi cài lại.'),
      [KitInstalledDir(Key), KIT_APPS[i].Name]);
    {$ELSE}
    Result := Result + LineEnding + LineEnding + _('Linux: cài gói .deb hoặc .tar.gz ở trang tải, rồi mở lại.');
    {$ENDIF}
    Exit;
  end;
  Result := Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]);
  if p <> '' then
    Result := Result + LineEnding + LineEnding + p;
  {$IFDEF LINUX}
  Result := Result + LineEnding + LineEnding + _('Linux: cài gói .deb hoặc .tar.gz ở trang tải, rồi mở lại.');
  {$ELSE}
  Result := Result + LineEnding + LineEnding + Format(_('Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào %s – không cần quyền quản trị.'),
    [ExcludeTrailingPathDelimiter(KitSuggestDir(Key))]) + LineEnding + _('Bấm Tải & cài tự động để chọn thư mục khác.');
  {$ENDIF}
end;

function KitDlgCaption(I: Integer): string;
begin
  case I of
    0: Result := StringReplace(_('Tải & cài tự động'), '&', '&&', [rfReplaceAll]);   // nút hộp thoại Windows: "&&" = hiện dấu &
    1: Result := _('Chọn đường dẫn…');
    2: Result := _('Mở trang tải');
    4: Result := StringReplace(_('Tải & cài lại'), '&', '&&', [rfReplaceAll]);
  else
    Result := _('Đóng');
  end;
end;

function KitMenuTitle(const AppName: string): string;
var
  u: UnicodeString;
  i: Integer;
begin
  u := UnicodeString(AppName);
  Result := '';
  for i := 1 to Length(u) do
    if u[i] <> ' ' then
      Result := Result + IfThen(Result <> '', ' ', '') + UTF8Encode(UnicodeString(u[i]));
end;

function KitCapabilitiesJson(const Key, Version, Caps: string): string;
var
  o: TJSONObject;
  a: TJSONArray;
  c: string;
  i: Integer;
begin
  i := KitApp(Key);
  o := TJSONObject.Create;
  try
    if i >= 0 then
      o.Add('app', KIT_APPS[i].Name);
    o.Add('key', Key);
    o.Add('version', Version);
    a := TJSONArray.Create;
    for c in Caps.Split([','], TStringSplitOptions.ExcludeEmpty) do
      a.Add(Trim(c));
    o.Add('caps', a);
    o.Add('exe', SelfExe);
    o.Add('protocol', 1);
    Result := o.AsJSON;
  finally
    o.Free;
  end;
end;

{ ---------- thư mục cài & di chuyển ---------- }

{$IFDEF WINDOWS}
{ chạy một đoạn PowerShell (-EncodedCommand – không lo dấu ngoặc), cửa sổ ẩn }
function RunPowerShell(const Script: string; out OutText: string): Boolean;
var
  u: UnicodeString;
  b: RawByteString;
begin
  u := UTF8Decode(Script);
  SetLength(b, Length(u) * 2);
  if Length(u) > 0 then
    Move(u[1], b[1], Length(b));
  Result := RunCommand('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
    '-EncodedCommand', EncodeStringBase64(b)], OutText, [poNoConsole], swoHide);
end;
{$ENDIF}

{ thư mục con duy nhất của D (không có tệp nào ở gốc) – '' nếu không phải }
function SingleSubDir(const D: string): string;
var
  sr: TSearchRec;
  n: Integer;
  sub: string;
begin
  Result := '';
  n := 0;
  sub := '';
  if FindFirst(IncludeTrailingPathDelimiter(D) + '*', faAnyFile, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then
        Continue;
      Inc(n);
      if (sr.Attr and faDirectory) <> 0 then
        sub := IncludeTrailingPathDelimiter(D) + sr.Name + PathDelim
      else
        Exit('');
    until FindNext(sr) <> 0;
  finally
    SysUtils.FindClose(sr);
  end;
  if n = 1 then
    Result := sub;
end;

{ thư mục chứa exe có phải "thư mục riêng của một app tKit" (tên = tên app, có thể kèm -win64…) – trả thư mục cha }
function AppFolderParent(const ExeDir: string; out Parent: string): Boolean;
var
  nm: string;
  j: Integer;
begin
  Result := False;
  Parent := '';
  nm := LowerCase(ExtractFileName(ExcludeTrailingPathDelimiter(ExeDir)));
  if nm = '' then
    Exit;
  for j := 0 to High(KIT_APPS) do
    if (nm = LowerCase(KIT_APPS[j].Name)) or (Pos(LowerCase(KIT_APPS[j].Name) + '-', nm) = 1) then
    begin
      Parent := ExtractFilePath(ExcludeTrailingPathDelimiter(ExeDir));
      Exit(Parent <> '');
    end;
end;

function KitSuggestNewDir(const Key: string): string;
var
  i, j: Integer;
  par, p, first: string;

  function IsTs(const D: string): Boolean;
  begin
    Result := SameText(ExtractFileName(ExcludeTrailingPathDelimiter(D)), 'tinsoftware');
  end;

begin
  i := KitApp(Key);
  if i < 0 then
    Exit(KitInstallDir(Key));
  // 1. cạnh app tKit đã có (app đang chạy / đã ghi danh) nằm trong thư mục riêng mang tên app; ưu tiên thư mục cha tên "tinsoftware"
  first := '';
  if AppFolderParent(ExtractFilePath(SelfExe), par) then
  begin
    if IsTs(par) then
      Exit(IncludeTrailingPathDelimiter(par + KIT_APPS[i].Name));
    first := par;
  end;
  for j := 0 to High(KIT_APPS) do
    if j <> i then
    begin
      p := KitInstalledDir(KIT_APPS[j].Key);   // ghi danh, đường dẫn tự chọn, cạnh nhau…
      if (p <> '') and AppFolderParent(p, par) then
      begin
        if IsTs(par) then
          Exit(IncludeTrailingPathDelimiter(par + KIT_APPS[i].Name));
        if first = '' then
          first := par;
      end;
    end;
  if first <> '' then
    Exit(IncludeTrailingPathDelimiter(first + KIT_APPS[i].Name));
  // 2. thư mục cha "tinsoftware" rồi tới thư mục từng app
  Result := KitInstallDir(Key);
end;

function KitSuggestDir(const Key: string): string;
var
  p: string;
begin
  // app đã có → cài lại đúng chỗ đang cài
  p := KitInstalledDir(Key);
  if p <> '' then
    Result := IncludeTrailingPathDelimiter(p)
  else
    Result := KitSuggestNewDir(Key);
end;

function KitDirKind(const Key, Dir: string): TKitDirKind;
var
  sr: TSearchRec;
  f: TKitFound;
  i: Integer;
  any: Boolean;
begin
  Result := kdEmpty;
  i := KitApp(Key);
  if (Dir = '') or not DirectoryExists(Dir) then
    Exit;
  if (i >= 0) and ProbeDir(i, Dir, f) then
    Exit(kdSameApp);
  any := False;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, sr) = 0 then
  try
    repeat
      if (sr.Name <> '.') and (sr.Name <> '..') then
        any := True;
    until any or (FindNext(sr) <> 0);
  finally
    SysUtils.FindClose(sr);
  end;
  if any then
    Result := kdOther;
end;

function KitInstalledDir(const Key: string): string;
var
  f: TKitFound;
begin
  f := KitFind(Key);
  if not f.Ok then
    Exit('');
  if f.Path <> '' then
    Result := ExtractFilePath(f.Path)
  else
    Result := ExtractFilePath(f.Cli);
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function FileLocked(const F: string): Boolean;
{$IFDEF WINDOWS}
var
  h: THandle;
{$ENDIF}
begin
  Result := False;
  {$IFDEF WINDOWS}
  if not FileExists(F) then
    Exit;
  h := FileOpen(F, fmOpenReadWrite or fmShareExclusive);
  if h = THandle(-1) then
    Exit(True);
  FileClose(h);
  {$ENDIF}
end;

function KitAppRunning(const Key: string): Boolean;
var
  f: TKitFound;
begin
  f := KitFind(Key);
  Result := f.Ok and (FileLocked(f.Path) or FileLocked(f.Cli));
end;

function KitCopyTree(const Src, Dst: string; out Files: Integer; out Bytes: Int64; out Err: string): Boolean;

  function CopyOne(const A, B: string): Boolean;
  var
    fi, fo: TFileStream;
  begin
    Result := False;
    try
      fi := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
      try
        try
          fo := TFileStream.Create(B, fmCreate);
        except
          // tệp đích đang chạy / bị khoá: đổi tên .old rồi tạo lại (như tự cập nhật)
          SysUtils.DeleteFile(B + '.old');
          if not RenameFile(B, B + '.old') then
            raise;
          fo := TFileStream.Create(B, fmCreate);
        end;
        try
          fo.CopyFrom(fi, 0);
        finally
          fo.Free;
        end;
        Inc(Bytes, fi.Size);
      finally
        fi.Free;
      end;
      FileSetDate(B, FileAge(A));
      Inc(Files);
      Result := True;
    except
      on E: Exception do
        Err := Format(_('Không chép được %s: %s'), [A, E.Message]);
    end;
  end;

  function Walk(const S, D: string): Boolean;
  var
    sr: TSearchRec;
  begin
    Result := ForceDirectories(D);
    if not Result then
    begin
      Err := Format(_('Không tạo được thư mục %s (cần quyền quản trị?)'), [D]);
      Exit;
    end;
    if FindFirst(S + '*', faAnyFile or faSymLink{%H-}, sr) = 0 then
    try
      repeat
        // thư mục liên kết (junction / symlink): không đi theo – không chép nội dung chỗ khác vào thư mục cài
        if (sr.Name = '.') or (sr.Name = '..') or
          (((sr.Attr and faSymLink{%H-}) <> 0) and ((sr.Attr and faDirectory) <> 0)) then
          Continue;
        if (sr.Attr and faDirectory) <> 0 then
        begin
          if not Walk(S + sr.Name + PathDelim, D + sr.Name + PathDelim) then
            Exit(False);
        end
        else if not CopyOne(S + sr.Name, D + sr.Name) then
          Exit(False);
      until FindNext(sr) <> 0;
    finally
      SysUtils.FindClose(sr);
    end;
  end;

begin
  Files := 0;
  Bytes := 0;
  Err := '';
  Result := Walk(IncludeTrailingPathDelimiter(Src), IncludeTrailingPathDelimiter(Dst));
end;

function KitDeleteTree(const Dir: string): Boolean;
var
  sr: TSearchRec;
  d: string;
begin
  Result := True;
  d := IncludeTrailingPathDelimiter(Dir);
  if (Dir = '') or not DirectoryExists(Dir) then
    Exit;
  if FindFirst(d + '*', faAnyFile or faSymLink{%H-}, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then
        Continue;
      if ((sr.Attr and faDirectory) <> 0) and ((sr.Attr and faSymLink) = 0) then
      begin
        if not KitDeleteTree(d + sr.Name) then
          Result := False;
      end
      else
      begin
        // tệp thường, hoặc liên kết (symlink / junction) – chỉ gỡ liên kết, không đụng nội dung đích
        FileSetAttr(d + sr.Name, 0);
        if not SysUtils.DeleteFile(d + sr.Name) then
          if ((sr.Attr and faSymLink{%H-}) = 0) or not RemoveDir(d + sr.Name) then
            Result := False;
      end;
    until FindNext(sr) <> 0;
  finally
    SysUtils.FindClose(sr);
  end;
  if not RemoveDir(ExcludeTrailingPathDelimiter(d)) then
    Result := False;
end;

{ số tệp & tổng dung lượng một cây thư mục }
procedure TreeStat(const Dir: string; var Files: Integer; var Bytes: Int64);
var
  sr: TSearchRec;
  d: string;
begin
  d := IncludeTrailingPathDelimiter(Dir);
  if FindFirst(d + '*', faAnyFile or faSymLink{%H-}, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') or
        (((sr.Attr and faSymLink{%H-}) <> 0) and ((sr.Attr and faDirectory) <> 0)) then
        Continue;   // cùng quy ước với KitCopyTree: thư mục liên kết không tính
      if (sr.Attr and faDirectory) <> 0 then
        TreeStat(d + sr.Name, Files, Bytes)
      else
      begin
        Inc(Files);
        Inc(Bytes, sr.Size);
      end;
    until FindNext(sr) <> 0;
  finally
    SysUtils.FindClose(sr);
  end;
end;

{$IFDEF WINDOWS}
{ chuỗi trong '…' của PowerShell: nhân đôi ' và cả ‘ ’ ‚ ‛ (PowerShell cũng coi là nháy đơn) }
function KitPsEsc(const S: string): string;
begin
  Result := StringReplace(S, '''', '''''', [rfReplaceAll]);
  // PowerShell coi cả ‘ ’ ‚ ‛ là dấu nháy đơn – nhân đôi hết để chuỗi không bị cắt
  Result := StringReplace(Result, #$E2#$80#$98, #$E2#$80#$98#$E2#$80#$98, [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, #$E2#$80#$99, #$E2#$80#$99#$E2#$80#$99, [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, #$E2#$80#$9A, #$E2#$80#$9A#$E2#$80#$9A, [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, #$E2#$80#$9B, #$E2#$80#$9B#$E2#$80#$9B, [rfReplaceAll]);  {noi18n}
end;
{$ENDIF}

function KitFixShortcuts(const OldDir, NewDir: string): Integer;
{$IFDEF WINDOWS}
var
  ps, outp, o, n: string;
{$ENDIF}
begin
  Result := 0;
  {$IFDEF WINDOWS}
  o := KitPsEsc(ExcludeTrailingPathDelimiter(OldDir));
  n := KitPsEsc(ExcludeTrailingPathDelimiter(NewDir));
  // Desktop & Start menu (người dùng + chung): .lnk có đích / thư mục làm việc nằm trong thư mục cũ → đổi sang thư mục mới
  ps := '$o=''' + o + '''; $n=''' + n + '''; $w=New-Object -ComObject WScript.Shell; $c=0; ' +
    'foreach($d in @([Environment]::GetFolderPath(''Desktop''),[Environment]::GetFolderPath(''CommonDesktopDirectory''),' +
    '[Environment]::GetFolderPath(''Programs''),[Environment]::GetFolderPath(''CommonPrograms''),[Environment]::GetFolderPath(''Startup''))){' +
    'if($d -and (Test-Path $d)){Get-ChildItem -LiteralPath $d -Filter *.lnk -Recurse -ErrorAction SilentlyContinue | ForEach-Object {' +
    'try{$s=$w.CreateShortcut($_.FullName); if($s.TargetPath -and $s.TargetPath.StartsWith($o,[StringComparison]::OrdinalIgnoreCase)){' +
    '$s.TargetPath=$n+$s.TargetPath.Substring($o.Length); if($s.WorkingDirectory -and $s.WorkingDirectory.StartsWith($o,[StringComparison]::OrdinalIgnoreCase)){' +
    '$s.WorkingDirectory=$n+$s.WorkingDirectory.Substring($o.Length)}; if($s.IconLocation -and $s.IconLocation.StartsWith($o,[StringComparison]::OrdinalIgnoreCase)){' +
    '$s.IconLocation=$n+$s.IconLocation.Substring($o.Length)}; $s.Save(); $c++}}catch{}}}}; Write-Output $c';
  if RunPowerShell(ps, outp) then
    Result := StrToIntDef(Trim(outp), 0);
  {$ENDIF}
end;

function KitMoveApp(const Key, NewDir: string; Progress: TKitProgress; out Err: string): Boolean;
var
  i, nf, nf2: Integer;
  nb, nb2: Int64;
  old, dst, man: string;
  f: TKitFound;

  procedure Say(const M: string);
  begin
    if Assigned(Progress) then
      Progress(M);
  end;

begin
  Result := False;
  Err := '';
  i := KitApp(Key);
  if i < 0 then
    Exit;
  old := KitInstalledDir(Key);
  dst := ExcludeTrailingPathDelimiter(NewDir);
  if old = '' then
  begin
    Err := Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]);
    Exit;
  end;
  if SameText(IncludeTrailingPathDelimiter(old), IncludeTrailingPathDelimiter(dst)) or
    (Pos(LowerCase(IncludeTrailingPathDelimiter(old)), LowerCase(IncludeTrailingPathDelimiter(dst))) = 1) then
  begin
    Err := _('Thư mục mới trùng hoặc nằm trong thư mục đang cài.');
    Exit;
  end;
  if KitDirKind(Key, dst) <> kdEmpty then
  begin
    Err := Format(_('Thư mục %s không trống – chọn thư mục trống hoặc chưa có.'), [dst]);
    Exit;
  end;
  if KitAppRunning(Key) then
  begin
    Err := Format(_('%s đang chạy – đóng app rồi thử lại.'), [KIT_APPS[i].Name]);
    Exit;
  end;
  Say(Format(_('Đang chép %s → %s…'), [old, dst]));
  if not KitCopyTree(old, dst, nf, nb, Err) then
  begin
    KitDeleteTree(dst);
    Exit;
  end;
  nf2 := 0;
  nb2 := 0;
  TreeStat(old, nf2, nb2);
  if (nf2 <> nf) or (nb2 <> nb) or not ProbeDir(i, dst, f) then
  begin
    Err := _('Bản chép không đủ tệp – giữ nguyên chỗ cũ.');
    KitDeleteTree(dst);
    Exit;
  end;
  Say(_('Đang xoá thư mục cũ…'));
  if not KitDeleteTree(old) then
    Err := Format(_('Đã chuyển nhưng còn sót tệp ở %s – xoá tay giúp.'), [old]);
  // ghi danh, đường dẫn tự chọn, chỗ cài trỏ sang chỗ mới; app đó tự sửa phần riêng khi mở lần đầu (MovedFrom)
  RegWrite(KIT_APPS[i].Name, ['Path', 'Cli', 'InstallDir', 'MovedFrom'], [f.Path, f.Cli, dst, old]);
  man := KitManualPath(Key);
  if (man <> '') and (Pos(LowerCase(IncludeTrailingPathDelimiter(old)), LowerCase(man)) = 1) then
    KitSetManualPath(Key, IncludeTrailingPathDelimiter(dst) + Copy(man, Length(IncludeTrailingPathDelimiter(old)) + 1, MaxInt));
  KitFixShortcuts(old, dst);
  Result := True;
end;

function KitMoveSelfPrepare(const Key, NewDir: string; Progress: TKitProgress; out NewExe, Err: string): Boolean;
var
  i, nf: Integer;
  nb: Int64;
  old, dst: string;
  f: TKitFound;
begin
  Result := False;
  NewExe := '';
  Err := '';
  i := KitApp(Key);
  if i < 0 then
    Exit;
  old := ExcludeTrailingPathDelimiter(ExtractFilePath(SelfExe));
  dst := ExcludeTrailingPathDelimiter(NewDir);
  if SameText(IncludeTrailingPathDelimiter(old), IncludeTrailingPathDelimiter(dst)) or
    (Pos(LowerCase(IncludeTrailingPathDelimiter(old)), LowerCase(IncludeTrailingPathDelimiter(dst))) = 1) then
  begin
    Err := _('Thư mục mới trùng hoặc nằm trong thư mục đang cài.');
    Exit;
  end;
  if KitDirKind(Key, dst) <> kdEmpty then
  begin
    Err := Format(_('Thư mục %s không trống – chọn thư mục trống hoặc chưa có.'), [dst]);
    Exit;
  end;
  if Assigned(Progress) then
    Progress(Format(_('Đang chép %s → %s…'), [old, dst]));
  if not KitCopyTree(old, dst, nf, nb, Err) then
  begin
    KitDeleteTree(dst);
    Exit;
  end;
  if not ProbeDir(i, dst, f) then
  begin
    Err := _('Bản chép không đủ tệp – giữ nguyên chỗ cũ.');
    KitDeleteTree(dst);
    Exit;
  end;
  RegWrite(KIT_APPS[i].Name, ['MovedFrom', 'InstallDir'], [old, dst]);
  NewExe := f.Path;
  Result := True;
end;

function KitHandleMoved(const Key: string): string;
var
  i, k, n: Integer;
  old, me: string;
begin
  Result := '';
  i := KitApp(Key);
  if i < 0 then
    Exit;
  old := '';
  for k := 1 to ParamCount - 1 do
    if SameText(ParamStr(k), '--moved-from') then
      old := ParamStr(k + 1);
  if old = '' then
    old := RegRead(KIT_APPS[i].Name, 'MovedFrom');
  if old = '' then
    Exit;
  me := ExcludeTrailingPathDelimiter(ExtractFilePath(SelfExe));
  RegWrite(KIT_APPS[i].Name, ['MovedFrom'], ['']);
  if SameText(ExcludeTrailingPathDelimiter(old), me) then
    Exit;   // vẫn chạy ở chỗ cũ (người dùng mở lối tắt cũ) – không xoá
  Result := ExcludeTrailingPathDelimiter(old);
  // bản cũ còn đang thoát: thử xoá thư mục cũ trong ≤ 10 giây (thư mục cũ đã bị xoá bởi KitMoveApp thì bỏ qua)
  if DirectoryExists(Result) then
    for n := 1 to 20 do
    begin
      if KitDeleteTree(Result) then
        Break;
      Sleep(500);
    end;
  KitFixShortcuts(Result, me);
  if Assigned(KitOnMoved) then
    KitOnMoved(Result, me);
end;

{ ---------- tự cài ---------- }

function PlatformAsset(const Name: string): string;
begin
  {$IFDEF WINDOWS}
  Result := Name + '-win64.zip';
  {$ELSE}
  {$IFDEF DARWIN}
  Result := Name + '-macos.zip';
  {$ELSE}
  Result := Name + '-linux-x86_64.tar.gz';
  {$ENDIF}
  {$ENDIF}
end;

function KitInstallTo(const Key, Dir: string; Progress: TKitProgress; out Found: TKitFound; out Err: string): Boolean;
var
  i, k: Integer;
  js: TStringStream;
  d: TJSONData;
  assets: TJSONArray;
  asset, url, shaUrl, want, digest, tmp, zipFile, dest, ver, root, one: string;
  nf: Integer;
  nb: Int64;
  fs: TFileStream;
  sh: TStringStream;
  uz: TUnZipper;
  o: TJSONObject;

  procedure Say(const M: string);
  begin
    if Assigned(Progress) then
      Progress(M);
  end;

begin
  Result := False;
  Found := Default(TKitFound);
  Err := '';
  i := KitApp(Key);
  if i < 0 then
    Exit;
  if not Assigned(KitHttpGet) or not Assigned(KitSha256File) then
  begin
    Err := 'tkit_link: KitHttpGet / KitSha256File = nil';
    Exit;
  end;
  {$IFDEF LINUX}
  Err := Format(_('Linux: cài bằng gói .deb / .tar.gz ở trang tải (%s)'), [KIT_APPS[i].Page]);
  Exit;
  {$ENDIF}
  asset := PlatformAsset(KIT_APPS[i].Name);
  Say(_('Đang hỏi bản phát hành mới nhất…'));
  js := TStringStream.Create('');
  try
    if not KitHttpGet('https://api.github.com/repos/' + KIT_APPS[i].Repo + '/releases/latest', js, Err) then
      Exit;
    try
      d := GetJSON(js.DataString);
    except
      Err := 'Release: JSON';
      Exit;
    end;
  finally
    js.Free;
  end;
  url := '';
  shaUrl := '';
  digest := '';
  ver := '';
  try
    if not (d is TJSONObject) then
    begin
      Err := 'Release: JSON';
      Exit;
    end;
    ver := TJSONObject(d).Get('tag_name', '');
    if TJSONObject(d).Find('assets') is TJSONArray then
    begin
      assets := TJSONArray(TJSONObject(d).Find('assets'));
      for k := 0 to assets.Count - 1 do
        if assets.Items[k] is TJSONObject then
        begin
          o := TJSONObject(assets.Items[k]);
          if SameText(o.Get('name', ''), asset) then
          begin
            url := o.Get('browser_download_url', '');
            digest := LowerCase(o.Get('digest', ''));   // "sha256:…" (GitHub tự tính)
          end
          else if SameText(o.Get('name', ''), asset + '.sha256') then
            shaUrl := o.Get('browser_download_url', '');
        end;
    end;
  finally
    d.Free;
  end;
  if (url = '') or (Copy(url, 1, 19) <> 'https://github.com/') then
  begin
    Err := Format(_('Bản phát hành %s không có %s'), [ver, asset]);
    Exit;
  end;
  // mã băm bắt buộc: tệp .sha256 đi kèm, không có thì mã GitHub tự tính
  want := '';
  if shaUrl <> '' then
  begin
    sh := TStringStream.Create('');
    try
      if KitHttpGet(shaUrl, sh, Err) then
      begin
        want := LowerCase(Trim(sh.DataString));
        if Pos(' ', want) > 0 then
          want := Copy(want, 1, Pos(' ', want) - 1);
      end;
    finally
      sh.Free;
    end;
  end;
  if (want = '') and (Copy(digest, 1, 7) = 'sha256:') then
    want := Copy(digest, 8, 64);
  if Length(want) <> 64 then
  begin
    Err := Format(_('Bản phát hành %s không có mã SHA-256 – không cài'), [ver]);
    Exit;
  end;
  tmp := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tkit-' + Key + '-' + IntToStr(GetProcessID) + PathDelim;
  ForceDirectories(tmp);
  zipFile := tmp + asset;
  Say(Format(_('Đang tải %s %s…'), [asset, ver]));
  fs := TFileStream.Create(zipFile, fmCreate);
  try
    if not KitHttpGet(url, fs, Err) then
      Exit;
  finally
    fs.Free;
  end;
  if LowerCase(KitSha256File(zipFile)) <> want then
  begin
    Err := _('SHA-256 không khớp – gói tải về bị hỏng hoặc bị sửa, đã huỷ');
    SysUtils.DeleteFile(zipFile);
    Exit;
  end;
  dest := IncludeTrailingPathDelimiter(Dir);
  Say(Format(_('Đang giải nén vào %s…'), [ExcludeTrailingPathDelimiter(dest)]));
  // giải nén vào thư mục tạm rồi chép THẲNG vào thư mục chọn: gói có một thư mục gốc (tNetKit\…, tNetKit-win64\…) thì bỏ cấp đó
  ForceDirectories(tmp + 'x');
  uz := TUnZipper.Create;
  try
    uz.FileName := zipFile;
    uz.OutputPath := tmp + 'x';
    try
      uz.UnZipAllFiles;
    except
      on E: Exception do
      begin
        Err := _('Giải nén: ') + E.Message;
        uz.Free;
        uz := nil;
        SysUtils.DeleteFile(zipFile);
        KitDeleteTree(tmp);
        Exit;
      end;
    end;
  finally
    uz.Free;
    SysUtils.DeleteFile(zipFile);
  end;
  root := tmp + 'x' + PathDelim;
  if not ProbeDir(i, root, Found) then
  begin
    one := SingleSubDir(root);
    if one <> '' then
      root := one;
  end;
  if not ForceDirectories(dest) then
  begin
    Err := Format(_('Không tạo được thư mục %s (cần quyền quản trị?)'), [ExcludeTrailingPathDelimiter(dest)]);
    KitDeleteTree(tmp);
    Exit;
  end;
  if not KitCopyTree(root, dest, nf, nb, Err) then
  begin
    KitDeleteTree(tmp);
    Exit;
  end;
  KitDeleteTree(tmp);
  ProbeDir(i, dest, Found);
  {$IFDEF UNIX}
  if Found.Ok then
    fpChmod(Found.Path, &755);
  {$ENDIF}
  Result := Found.Ok;
  if not Result then
    Err := Format(_('Gói %s không có %s'), [asset, KIT_APPS[i].Exe + ExeExt])
  else
  begin
    Found.Source := 'installed';
    Found.Version := ver.TrimLeft(['v']);
    RegWrite(KIT_APPS[i].Name, ['InstallDir'], [ExcludeTrailingPathDelimiter(dest)]);
  end;
end;

function KitInstall(const Key: string; Progress: TKitProgress; out Found: TKitFound; out Err: string): Boolean;
begin
  Result := KitInstallTo(Key, KitSuggestDir(Key), Progress, Found, Err);
end;

function KitLaunchIfInstalled(const NameOrKey: string): Boolean;
var
  i, k: Integer;
  f: TKitFound;
begin
  Result := False;
  k := -1;
  for i := 0 to High(KIT_APPS) do
    if SameText(KIT_APPS[i].Key, NameOrKey) or SameText(KIT_APPS[i].Name, NameOrKey) then
      k := i;
  if k < 0 then
    Exit;
  f := KitFind(KIT_APPS[k].Key);
  Result := f.Ok and KitLaunch(f, []);
end;

function KitPromoHint: string;
begin
  Result := _('Ứng dụng khác của tinsoftware – đã có trên máy thì bấm để mở, chưa có thì mở trang giới thiệu');
end;

end.
