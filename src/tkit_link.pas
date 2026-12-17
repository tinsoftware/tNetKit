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
  KIT_APPS: array[0..4] of TKitAppDef = (
    (Key: 'tfa'; Name: 'tFolderAudit'; Exe: 'tFolderAudit'; Cli: 'tFolderAudit-cli'; CliUnix: 'tfolderaudit-cli';
     Repo: 'tinsoftware/tFolderAudit-releases'; Page: 'https://tinsoftware.net/app/tfolderaudit'),
    (Key: 'tnk'; Name: 'tNetKit'; Exe: 'tNetKit'; Cli: 'tNetKit-cli'; CliUnix: 'tnkcli';
     Repo: 'tinsoftware/tNetKit'; Page: 'https://tinsoftware.net/app/tnetkit'),
    (Key: 'tva'; Name: 'tVideoAuto'; Exe: 'tVideoAuto'; Cli: 'tVideoAuto-cli'; CliUnix: 'tVideoAuto-cli';
     Repo: 'tinsoftware/tVideoAuto-releases'; Page: 'https://tinsoftware.net/app/tvideoauto'),
    (Key: 'tck'; Name: 'tCleanKit'; Exe: 'tCleanKit'; Cli: 'tCleanKit-cli'; CliUnix: 'tcleankit-cli';
     Repo: 'tinsoftware/tCleanKit-releases'; Page: 'https://tinsoftware.net/app/tcleankit'),
    (Key: 'tmk'; Name: 'tMediaKit'; Exe: 'tMediaKit'; Cli: 'tMediaKit-cli'; CliUnix: 'tMediaKit-cli';
     Repo: 'tinsoftware/tMediaKit-releases'; Page: 'https://tinsoftware.net/app/tmediakit'));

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
{ JSON cho tham số --capabilities: {"app":…,"key":…,"version":…,"caps":[…],"exe":…} }
function KitCapabilitiesJson(const Key, Version, Caps: string): string;
{ tên menu con của app trong menu chuột phải Explorer (QUY TẮC CHUNG tKit): các chữ cách nhau 1 dấu cách –
  "tFolderAudit" → "t F o l d e r A u d i t" (dễ nhận ra giữa menu của app khác, giống nhau mọi app tKit) }
function KitMenuTitle(const AppName: string): string;
{ so phiên bản 1.0.10 > 1.0.9 (từng phần số) }
function KitCompareVersions(const A, B: string): Integer;

{ ---- Giao diện chung – trang Cài đặt › Ứng dụng liên kết & hộp thoại "chưa có" (GIỐNG HỆT ở mọi app, skill tkit-link mục 6) ---- }
type
  TKitAction = (kaOpen, kaInstall, kaChoose, kaAbout);   // thứ tự nút trên mỗi app
const
  KIT_LINK_ICON = 'link';                                  // biểu tượng Lucide của trang
  KIT_ACTION_ICON: array[TKitAction] of string = ('play', 'file-down', 'folder-open', 'info');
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
{ chữ 4 nút hộp thoại: 0 Tải & cài tự động · 1 Chọn đường dẫn… · 2 Mở trang tải · 3 Đóng }
function KitDlgCaption(I: Integer): string;
{ ô giới thiệu app khác (thanh trạng thái): NameOrKey = tên ("tNetKit") hoặc khoá ("tnk").
  Đã có trên máy → mở app, True; chưa có / không mở được → False (nơi gọi mở trang giới thiệu). }
function KitLaunchIfInstalled(const NameOrKey: string): Boolean;
{ chú thích dòng 2 của ô giới thiệu – cùng một câu ở mọi app }
function KitPromoHint: string;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry, ShellApi,{$ENDIF}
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
    LowerCase(KIT_APPS[Max(0, i)].Name) + PathDelim;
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
begin
  if (S <> '') and (Pos(' ', S) = 0) and (Pos('"', S) = 0) then
    Exit(S);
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
  else
    Result := _('Giới thiệu');
  end;
end;

function KitNotFoundText(const Key, Purpose: string): string;
var
  i: Integer;
  p: string;
begin
  i := KitApp(Key);
  if i < 0 then
    Exit('');
  p := Purpose;
  if p = '' then
    p := KitAppDesc(Key);
  Result := Format(_('%s chưa có trên máy này.'), [KIT_APPS[i].Name]);
  if p <> '' then
    Result := Result + LineEnding + LineEnding + p;
  {$IFDEF LINUX}
  Result := Result + LineEnding + LineEnding + _('Linux: cài gói .deb hoặc .tar.gz ở trang tải, rồi mở lại.');
  {$ELSE}
  Result := Result + LineEnding + LineEnding + Format(_('Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào %s – không cần quyền quản trị.'),
    [KitInstallDir(Key)]);
  {$ENDIF}
end;

function KitDlgCaption(I: Integer): string;
begin
  case I of
    0: Result := _('Tải & cài tự động');
    1: Result := _('Chọn đường dẫn…');
    2: Result := _('Mở trang tải');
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

function KitInstall(const Key: string; Progress: TKitProgress; out Found: TKitFound; out Err: string): Boolean;
var
  i, k: Integer;
  js: TStringStream;
  d: TJSONData;
  assets: TJSONArray;
  asset, url, shaUrl, want, digest, tmp, zipFile, dest, ver: string;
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
  dest := KitInstallDir(Key);
  Say(Format(_('Đang giải nén vào %s…'), [dest]));
  ForceDirectories(dest);
  uz := TUnZipper.Create;
  try
    uz.FileName := zipFile;
    uz.OutputPath := dest;
    try
      uz.UnZipAllFiles;
    except
      on E: Exception do
      begin
        Err := _('Giải nén: ') + E.Message;
        Exit;
      end;
    end;
  finally
    uz.Free;
    SysUtils.DeleteFile(zipFile);
    RemoveDir(tmp);
  end;
  // gói có thể đặt exe trong một thư mục con cùng tên
  if not ProbeDir(i, dest, Found) then
    ProbeDir(i, dest + KIT_APPS[i].Name, Found);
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
  end;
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
