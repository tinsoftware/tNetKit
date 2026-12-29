{ tKit – cầu nối extension trình duyệt "tKit tinsoftware" ↔ app tKit (Native Messaging).
  BẢN GỐC ở tFolderAudit (src/tkit_browser.pas) – chép Y NGUYÊN sang mọi app tKit; sửa ở đây rồi chép.
  Hợp đồng giao thức: PROTOCOL.md của repo tinsoftware/tKit-extension · phương án: docs/tkit-extension.md.

  • Đăng ký chương trình nhận net.tinsoftware.<key> cho Chrome / Edge / Chromium / Brave / Cốc Cốc / Firefox (chỉ của người dùng hiện tại –
    HKCU / thư mục home, không cần quyền quản trị). Người dùng bấm mới đăng ký (giống "Thêm vào mọi trợ lý AI").
  • Vòng phục vụ: trình duyệt chạy bản dòng lệnh của app với tham số chrome-extension://<id>/ (hoặc <tệp khai báo> tkit@tinsoftware.net
    với Firefox) → KitIsNativeHostLaunch → KitNativeHostRun. Khung tin: 4 byte độ dài little-endian + JSON UTF-8.
  • Lệnh chung: tkit.hello · tkit.open · tkit.status – lệnh riêng của app qua Handler.
  Không LCL. }
unit tkit_browser;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tkit_link;

const
  TKIT_EXT_PROTOCOL = 1;
  TKIT_EXT_DEV_ID = 'nijjajgpikhdjfnophlofihfamkgcmfd';   // bản dev (khoá "key" trong manifest.json của extension)
  // ID được phép gọi (Chromium). Thêm ID Chrome Web Store / Edge Add-ons khi có – sửa ở bản gốc rồi chép.
  TKIT_EXT_IDS: array[0..0] of string = (TKIT_EXT_DEV_ID);
  TKIT_EXT_FIREFOX_ID = 'tkit@tinsoftware.net';
  TKIT_EXT_MAX_OUT = 1024 * 1024 - 64;                    // trình duyệt nhận tối đa 1 MB / tin

type
  TKitBrowser = (kbChrome, kbEdge, kbChromium, kbBrave, kbCocCoc, kbFirefox);
  TKitBrowserState = record
    Present: Boolean;      // trình duyệt có trên máy (thấy thư mục dữ liệu)
    Registered: Boolean;   // đã đăng ký chương trình nhận của app này, trỏ đúng tệp
    Detail: string;        // tệp khai báo / khoá registry
  end;

const
  KIT_BROWSER_NAMES: array[TKitBrowser] of string = ('Google Chrome', 'Microsoft Edge', 'Chromium', 'Brave', 'Cốc Cốc', 'Firefox');

{ net.tinsoftware.<key> }
function KitNativeHostName(const Key: string): string;
{ True khi tiến trình này do trình duyệt chạy làm chương trình nhận (tham số chrome-extension://… hoặc tkit@tinsoftware.net) }
function KitIsNativeHostLaunch: Boolean;

function KitBrowserState(const Key: string; B: TKitBrowser): TKitBrowserState;
{ CliExe = đường dẫn bản dòng lệnh của app (exe trình duyệt sẽ chạy) }
function KitBrowserInstall(const Key, CliExe: string; B: TKitBrowser; out Msg: string): Boolean;
function KitBrowserUninstall(const Key: string; B: TKitBrowser; out Msg: string): Boolean;
{ đăng ký cho mọi trình duyệt có trên máy – trả số trình duyệt đã đăng ký; Msg từng dòng }
function KitBrowserInstallAll(const Key, CliExe: string; out Msg: string): Integer;
{ sau khi Di chuyển… app: ghi lại đường dẫn ở những trình duyệt đã đăng ký }
procedure KitBrowserRefresh(const Key, CliExe: string);
{ "Google Chrome: đã kết nối · Firefox: chưa" – một dòng cho trang Ứng dụng liên kết / dòng lệnh }
function KitBrowserSummary(const Key: string): string;

{ ---- vòng phục vụ ---- }
type
  { trả kết quả (JSON) hoặc nil + ErrCode (unknown_method · bad_params · scope · pro · busy · not_found · internal) }
  TKitNativeHandler = function(const Method: string; Params: TJSONObject; out ErrCode, ErrMsg: string): TJSONData;
  { app thêm vào tkit.hello: pages, actions, pro, update, page }
  TKitHelloProc = procedure(Hello: TJSONObject);

var
  KitNativeLang: string = '';   // ngôn ngữ chữ trả về của lệnh đang chạy (vi / en – extension gửi; '' = theo app)

{ chạy tới khi trình duyệt đóng cổng nối. Pages = các trang tkit.open nhận (khớp --page của app) }
procedure KitNativeHostRun(const Key, Version, Caps: string; const Pages: array of string; Hello: TKitHelloProc;
  Handler: TKitNativeHandler);
{ gửi tiến độ của lệnh đang chạy (extension dùng connectNative mới thấy) }
procedure KitNativeProgress(Done, Total: Integer; const Text: string);
{ mở app (giao diện) từ chương trình nhận. Windows: trình duyệt chạy chương trình nhận trong một Job – tạo tiến trình TÁCH khỏi Job
  (CREATE_BREAKAWAY_FROM_JOB) để cửa sổ app không bị đóng theo khi cổng nối đóng, cho cửa sổ lên trước; không tách được → KitLaunch.
  Args đã KitQuote nếu cần (như KitLaunch). }
function KitNativeLaunch(const F: TKitFound; const Args: array of string): Boolean;

{ dựng kết quả dạng chung (PROTOCOL mục 4) }
function KitResult(const Title, Summary, Level: string): TJSONObject;
procedure KitResultRow(R: TJSONObject; const K, V: string);
procedure KitResultText(R: TJSONObject; const Txt: string);
procedure KitResultButton(R: TJSONObject; const Lbl, Method: string; Params: TJSONObject);
{ mục action cho tkit.hello }
function KitAction(const Id, Lbl, Icon, Contexts, Match, Kind: string): TJSONObject;
{ khung tin (dùng cho kiểm thử): mã hoá / đọc một tin từ luồng }
function KitNativeEncode(const Json: string): RawByteString;
function KitNativeRead(S: TStream; out Json: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry,{$ENDIF}
  jsonparser;

{$IFDEF WINDOWS}
const
  CREATE_BREAKAWAY_FROM_JOB_ = $01000000;
function AllowSetForegroundWindow_(dwProcessId: DWORD): BOOL; stdcall; external 'user32.dll' name 'AllowSetForegroundWindow';
{$ENDIF}

function KitNativeLaunch(const F: TKitFound; const Args: array of string): Boolean;
{$IFDEF WINDOWS}
var
  cmd, a: string;
  wc, wd: UnicodeString;
  si: TStartupInfoW;
  pi: TProcessInformation;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  cmd := KitQuote(F.Path);
  for a in Args do
    cmd := cmd + ' ' + a;
  wc := UnicodeString(cmd);
  wd := UnicodeString(ExtractFileDir(F.Path));
  FillChar(si, SizeOf(si), 0);
  si.cb := SizeOf(si);
  si.dwFlags := STARTF_USESHOWWINDOW;
  si.wShowWindow := SW_SHOWNORMAL;
  FillChar(pi, SizeOf(pi), 0);
  AllowSetForegroundWindow_(DWORD(-1));   // ASFW_ANY: cho cửa sổ app lên trước
  if CreateProcessW(nil, PWideChar(wc), nil, nil, False, CREATE_BREAKAWAY_FROM_JOB_ or CREATE_NEW_PROCESS_GROUP, nil,
    PWideChar(wd), si, pi) then
  begin
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    Exit(True);
  end;
  {$ENDIF}
  Result := KitLaunch(F, Args);
end;

function KitNativeHostName(const Key: string): string;
begin
  Result := 'net.tinsoftware.' + LowerCase(Key);
end;

function KitIsNativeHostLaunch: Boolean;
begin
  Result := ((ParamCount >= 1) and (Pos('chrome-extension://', ParamStr(1)) = 1)) or
    ((ParamCount >= 2) and SameText(ParamStr(2), TKIT_EXT_FIREFOX_ID));
end;

{ ---------------------------------------------------------------- nơi đăng ký }

{ chữ giao diện viết tiếng Việt – app nối hàm dịch qua KitTranslate (tkit_link) }
function _(const S: string): string;
begin
  if Assigned(KitTranslate) then
    Result := KitTranslate(S)
  else
    Result := S;
end;

function IfThen(C: Boolean; const A, B: string): string;
begin
  if C then
    Result := A
  else
    Result := B;
end;


{ biến môi trường chứa thư mục. Windows: đọc bằng API Unicode – bản AnsiString của SysUtils.GetEnvironmentVariable đi qua
  GetEnvironmentStringsA (bảng mã OEM) nên tên người dùng có dấu (C:\Users\Nguyễn…) thành "Nguy?n…": tệp khai báo ghi sai chỗ,
  không thấy trình duyệt nào. }
function EnvDir(const Name: string): string;
begin
  {$IFDEF WINDOWS}
  Result := string(SysUtils.GetEnvironmentVariable(UnicodeString(Name)));
  {$ELSE}
  Result := SysUtils.GetEnvironmentVariable(Name);
  {$ENDIF}
end;

function HomeDir: string;
begin
  {$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(EnvDir('USERPROFILE'));
  {$ELSE}
  Result := IncludeTrailingPathDelimiter(EnvDir('HOME'));
  {$ENDIF}
end;

{$IFDEF WINDOWS}
function LocalAppData: string;
begin
  Result := IncludeTrailingPathDelimiter(EnvDir('LOCALAPPDATA'));
end;

{ khoá HKCU\<…>\NativeMessagingHosts của từng trình duyệt }
function RegBase(B: TKitBrowser): string;
begin
  case B of
    kbChrome: Result := 'Software\Google\Chrome\NativeMessagingHosts\';
    kbEdge: Result := 'Software\Microsoft\Edge\NativeMessagingHosts\';
    kbChromium: Result := 'Software\Chromium\NativeMessagingHosts\';
    kbBrave: Result := 'Software\BraveSoftware\Brave-Browser\NativeMessagingHosts\';
    kbCocCoc: Result := 'Software\CocCoc\Browser\NativeMessagingHosts\';
  else
    Result := 'Software\Mozilla\NativeMessagingHosts\';
  end;
end;

function PresentDir(B: TKitBrowser): string;
begin
  case B of
    kbChrome: Result := LocalAppData + 'Google\Chrome\User Data';
    kbEdge: Result := LocalAppData + 'Microsoft\Edge\User Data';
    kbChromium: Result := LocalAppData + 'Chromium\User Data';
    kbBrave: Result := LocalAppData + 'BraveSoftware\Brave-Browser\User Data';
    kbCocCoc: Result := LocalAppData + 'CocCoc\Browser\User Data';
  else
    Result := IncludeTrailingPathDelimiter(EnvDir('APPDATA')) + 'Mozilla\Firefox';
  end;
end;

{ Windows: tệp khai báo nằm ở %LOCALAPPDATA%\tinsoftware\native\ – registry trỏ tới }
function ManifestFile(const Key: string; B: TKitBrowser): string;
begin
  Result := LocalAppData + 'tinsoftware\native\' + KitNativeHostName(Key) + IfThen(B = kbFirefox, '.firefox', '') + '.json';
end;
{$ELSE}
{ thư mục dữ liệu trình duyệt (có = trình duyệt đã từng chạy) }
function PresentDir(B: TKitBrowser): string;
begin
  {$IFDEF DARWIN}
  case B of
    kbChrome: Result := HomeDir + 'Library/Application Support/Google/Chrome';
    kbEdge: Result := HomeDir + 'Library/Application Support/Microsoft Edge';
    kbChromium: Result := HomeDir + 'Library/Application Support/Chromium';
    kbBrave: Result := HomeDir + 'Library/Application Support/BraveSoftware/Brave-Browser';
    kbCocCoc: Result := HomeDir + 'Library/Application Support/CocCoc/Browser';
  else
    Result := HomeDir + 'Library/Application Support/Mozilla';
  end;
  {$ELSE}
  case B of
    kbChrome: Result := HomeDir + '.config/google-chrome';
    kbEdge: Result := HomeDir + '.config/microsoft-edge';
    kbChromium: Result := HomeDir + '.config/chromium';
    kbBrave: Result := HomeDir + '.config/BraveSoftware/Brave-Browser';
    kbCocCoc: Result := HomeDir + '.config/coccoc';
  else
    Result := HomeDir + '.mozilla';
  end;
  {$ENDIF}
end;

{ Linux / macOS: tệp khai báo đặt thẳng trong thư mục NativeMessagingHosts của trình duyệt }
function ManifestFile(const Key: string; B: TKitBrowser): string;
begin
  if B = kbFirefox then
    {$IFDEF DARWIN}
    Result := PresentDir(B) + '/NativeMessagingHosts/'
    {$ELSE}
    Result := PresentDir(B) + '/native-messaging-hosts/'
    {$ENDIF}
  else
    Result := PresentDir(B) + '/NativeMessagingHosts/';
  Result := Result + KitNativeHostName(Key) + '.json';
end;
{$ENDIF}

function ReadFileText(const F: string): string;
var
  fs: TFileStream;
begin
  Result := '';
  if not FileExists(F) then
    Exit;
  try
    fs := TFileStream.Create(F, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Result, fs.Size);
      if fs.Size > 0 then
        fs.ReadBuffer(Result[1], fs.Size);
    finally
      fs.Free;
    end;
  except
    Result := '';
  end;
end;

{ đường dẫn exe ghi trong tệp khai báo ('' nếu không đọc được) }
function ManifestExe(const F: string): string;
var
  j: TJSONData;
begin
  Result := '';
  try
    j := GetJSON(ReadFileText(F));
    try
      if j is TJSONObject then
        Result := TJSONObject(j).Get('path', '');
    finally
      j.Free;
    end;
  except
    Result := '';
  end;
end;

function ManifestJson(const Key, CliExe: string; B: TKitBrowser): string;
var
  o: TJSONObject;
  a: TJSONArray;
  i, k: Integer;
  nm: string;
begin
  k := KitApp(Key);
  nm := IfThen(k >= 0, KIT_APPS[k].Name, Key);
  o := TJSONObject.Create;
  try
    o.Add('name', KitNativeHostName(Key));
    o.Add('description', nm + ' – tKit tinsoftware');
    o.Add('path', CliExe);
    o.Add('type', 'stdio');
    a := TJSONArray.Create;
    if B = kbFirefox then
    begin
      a.Add(TKIT_EXT_FIREFOX_ID);
      o.Add('allowed_extensions', a);
    end
    else
    begin
      for i := 0 to High(TKIT_EXT_IDS) do
        a.Add('chrome-extension://' + TKIT_EXT_IDS[i] + '/');
      o.Add('allowed_origins', a);
    end;
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

function KitBrowserState(const Key: string; B: TKitBrowser): TKitBrowserState;
var
  f: string;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  Result.Present := DirectoryExists(PresentDir(B));
  Result.Registered := False;
  f := ManifestFile(Key, B);
  Result.Detail := f;
  {$IFDEF WINDOWS}
  r := TRegistry.Create(KEY_READ);
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKeyReadOnly(RegBase(B) + KitNativeHostName(Key)) then
    begin
      f := r.ReadString('');
      Result.Detail := 'HKCU\' + RegBase(B) + KitNativeHostName(Key) + ' → ' + f;
    end
    else
      f := '';
  finally
    r.Free;
  end;
  {$ENDIF}
  Result.Registered := (f <> '') and FileExists(f) and FileExists(ManifestExe(f));
end;

function KitBrowserInstall(const Key, CliExe: string; B: TKitBrowser; out Msg: string): Boolean;
var
  f: string;
  sl: TStringList;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  Result := False;
  if (CliExe = '') or not FileExists(CliExe) then
  begin
    Msg := Format(_('Không thấy bản dòng lệnh của app: %s'), [CliExe]);
    Exit;
  end;
  f := ManifestFile(Key, B);
  try
    ForceDirectories(ExtractFileDir(f));
    sl := TStringList.Create;
    try
      sl.Text := ManifestJson(Key, CliExe, B);
      sl.SaveToFile(f);
    finally
      sl.Free;
    end;
    {$IFDEF WINDOWS}
    r := TRegistry.Create(KEY_WRITE);
    try
      r.RootKey := HKEY_CURRENT_USER;
      if not r.OpenKey(RegBase(B) + KitNativeHostName(Key), True) then
        raise Exception.Create(_('không ghi được registry'));
      r.WriteString('', f);
    finally
      r.Free;
    end;
    {$ENDIF}
    Msg := KIT_BROWSER_NAMES[B] + ': ' + f;
    Result := True;
  except
    on E: Exception do
      Msg := KIT_BROWSER_NAMES[B] + ': ' + E.Message;
  end;
end;

function KitBrowserUninstall(const Key: string; B: TKitBrowser; out Msg: string): Boolean;
var
  f: string;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  f := ManifestFile(Key, B);
  {$IFDEF WINDOWS}
  r := TRegistry.Create(KEY_WRITE);
  try
    r.RootKey := HKEY_CURRENT_USER;
    r.DeleteKey(RegBase(B) + KitNativeHostName(Key));
  finally
    r.Free;
  end;
  {$ENDIF}
  if FileExists(f) then
    SysUtils.DeleteFile(f);
  Result := not FileExists(f);
  Msg := KIT_BROWSER_NAMES[B] + ': ' + IfThen(Result, _('đã gỡ'), _('không xóa được ') + f);
end;

function KitBrowserInstallAll(const Key, CliExe: string; out Msg: string): Integer;
var
  b: TKitBrowser;
  m: string;
begin
  Result := 0;
  Msg := '';
  for b := Low(TKitBrowser) to High(TKitBrowser) do
  begin
    if not KitBrowserState(Key, b).Present then
      Continue;
    if KitBrowserInstall(Key, CliExe, b, m) then
      Inc(Result);
    Msg := Msg + m + LineEnding;
  end;
  if Result = 0 then
    Msg := Msg + _('Không thấy trình duyệt nào hỗ trợ (Chrome, Edge, Chromium, Brave, Cốc Cốc, Firefox).');
end;

{ đã từng đăng ký (còn tệp khai báo / khoá registry) – KỂ CẢ khi exe ghi trong đó không còn: sau Di chuyển… thư mục cũ đã bị xoá
  trước khi app gọi KitBrowserRefresh, nên KitBrowserState.Registered = False và đăng ký cũ (trỏ vào exe đã mất) không được sửa }
function WasRegistered(const Key: string; B: TKitBrowser): Boolean;
{$IFDEF WINDOWS}
var
  r: TRegistry;
{$ENDIF}
begin
  Result := FileExists(ManifestFile(Key, B));
  {$IFDEF WINDOWS}
  if Result then
    Exit;
  r := TRegistry.Create(KEY_READ);
  try
    r.RootKey := HKEY_CURRENT_USER;
    Result := r.KeyExists(RegBase(B) + KitNativeHostName(Key));
  finally
    r.Free;
  end;
  {$ENDIF}
end;

procedure KitBrowserRefresh(const Key, CliExe: string);
var
  b: TKitBrowser;
  m: string;
begin
  for b := Low(TKitBrowser) to High(TKitBrowser) do
    if WasRegistered(Key, b) then
      KitBrowserInstall(Key, CliExe, b, m);
end;

function KitBrowserSummary(const Key: string): string;
var
  b: TKitBrowser;
  st: TKitBrowserState;
begin
  Result := '';
  for b := Low(TKitBrowser) to High(TKitBrowser) do
  begin
    st := KitBrowserState(Key, b);
    if not st.Present then
      Continue;
    if Result <> '' then
      Result := Result + ' · ';
    Result := Result + KIT_BROWSER_NAMES[b] + ': ' + IfThen(st.Registered, _('đã kết nối'), _('chưa'));
  end;
  if Result = '' then
    Result := _('Không thấy trình duyệt hỗ trợ trên máy này.');
end;

{ ---------------------------------------------------------------- khung tin }

function KitNativeEncode(const Json: string): RawByteString;
var
  n: LongWord;
begin
  n := Length(Json);
  SetLength(Result, 4 + n);
  Result[1] := AnsiChar(n and $FF);
  Result[2] := AnsiChar((n shr 8) and $FF);
  Result[3] := AnsiChar((n shr 16) and $FF);
  Result[4] := AnsiChar((n shr 24) and $FF);
  if n > 0 then
    Move(Json[1], Result[5], n);
end;

function ReadAll(S: TStream; var Buf; N: Integer): Boolean;
var
  got, r: Integer;
  p: PByte;
begin
  p := @Buf;
  got := 0;
  while got < N do
  begin
    r := S.Read(p[got], N - got);
    if r <= 0 then
      Exit(False);
    Inc(got, r);
  end;
  Result := True;
end;

function KitNativeRead(S: TStream; out Json: string): Boolean;
var
  h: array[0..3] of Byte;
  n: LongWord;
begin
  Json := '';
  Result := False;
  if not ReadAll(S, h, 4) then
    Exit;
  n := h[0] or (h[1] shl 8) or (h[2] shl 16) or (LongWord(h[3]) shl 24);
  if n > 64 * 1024 * 1024 then   // trình duyệt gửi tối đa 64 MB – lớn hơn là khung hỏng
    Exit;
  SetLength(Json, n);
  if (n > 0) and not ReadAll(S, Json[1], n) then
    Exit;
  Result := True;
end;

{ ---------------------------------------------------------------- vòng phục vụ }

var
  GOut: TStream = nil;
  GCurId: TJSONData = nil;

procedure Send(O: TJSONObject);
var
  s: string;
  e: RawByteString;
begin
  if GOut = nil then
    Exit;
  s := O.AsJSON;
  if Length(s) > TKIT_EXT_MAX_OUT then
  begin
    // quá 1 MB: thay bằng lỗi rõ ràng (app nên trả trang / tóm tắt)
    O.Delete('result');
    if O.IndexOfName('error') < 0 then
      O.Add('error', TJSONObject.Create(['code', 'internal', 'message', 'result > 1 MB']));
    s := O.AsJSON;
  end;
  e := KitNativeEncode(s);
  GOut.WriteBuffer(e[1], Length(e));
end;

procedure SendId(O: TJSONObject);
begin
  if GCurId <> nil then
    O.Add('id', GCurId.Clone)
  else
    O.Add('id', TJSONNull.Create);
end;

procedure KitNativeProgress(Done, Total: Integer; const Text: string);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    SendId(o);
    o.Add('progress', TJSONObject.Create(['done', Done, 'total', Total, 'text', Text]));
    Send(o);
  finally
    o.Free;
  end;
end;

function KitResult(const Title, Summary, Level: string): TJSONObject;
begin
  Result := TJSONObject.Create(['title', Title, 'summary', Summary, 'level', Level]);
end;

procedure KitResultRow(R: TJSONObject; const K, V: string);
var
  a: TJSONArray;
begin
  if R.IndexOfName('rows') < 0 then
    R.Add('rows', TJSONArray.Create);
  a := R.Arrays['rows'];
  a.Add(TJSONArray.Create([K, V]));
end;

procedure KitResultText(R: TJSONObject; const Txt: string);
begin
  if R.IndexOfName('text') >= 0 then
    R.Delete('text');
  R.Add('text', Txt);
end;

procedure KitResultButton(R: TJSONObject; const Lbl, Method: string; Params: TJSONObject);
var
  b: TJSONObject;
begin
  if R.IndexOfName('buttons') < 0 then
    R.Add('buttons', TJSONArray.Create);
  b := TJSONObject.Create(['label', Lbl, 'method', Method]);
  if Params <> nil then
    b.Add('params', Params)
  else
    b.Add('params', TJSONObject.Create);
  R.Arrays['buttons'].Add(b);
end;

function KitAction(const Id, Lbl, Icon, Contexts, Match, Kind: string): TJSONObject;
var
  a: TJSONArray;
  c: string;
begin
  a := TJSONArray.Create;
  for c in Contexts.Split([','], TStringSplitOptions.ExcludeEmpty) do
    a.Add(Trim(c));
  Result := TJSONObject.Create(['id', Id, 'label', Lbl, 'icon', Icon, 'match', Match, 'kind', Kind]);
  Result.Add('contexts', a);
end;

procedure KitNativeHostRun(const Key, Version, Caps: string; const Pages: array of string; Hello: TKitHelloProc;
  Handler: TKitNativeHandler);
var
  inp: THandleStream;
  msg, method, code, emsg, pg: string;
  req, resp, params, h: TJSONObject;
  j, res: TJSONData;
  i: Integer;
  ok: Boolean;
  f: TKitFound;
begin
  // mọi WriteLn của mã dùng chung không được lọt vào stdout (làm hỏng khung tin) → chuyển Output sang nul
  GOut := THandleStream.Create(StdOutputHandle);
  AssignFile(Output, {$IFDEF WINDOWS}'NUL'{$ELSE}'/dev/null'{$ENDIF});
  Rewrite(Output);
  inp := THandleStream.Create(StdInputHandle);
  try
    while KitNativeRead(inp, msg) do
    begin
      req := nil;
      resp := TJSONObject.Create;
      try
        try
          j := GetJSON(msg);
        except
          j := nil;
        end;
        if not (j is TJSONObject) then
        begin
          j.Free;
          resp.Add('id', TJSONNull.Create);
          resp.Add('error', TJSONObject.Create(['code', 'bad_params', 'message', 'JSON']));
          Send(resp);
          Continue;
        end;
        req := TJSONObject(j);
        GCurId := req.Find('id');
        SendId(resp);
        // tin sai kiểu (method / lang không phải chuỗi, params là chuỗi / mảng / null) trả bad_params / unknown_method –
        // trước đây req.Get / req.Add('params') trùng tên ném ngoại lệ ngoài try → chương trình nhận sập, không trả lời
        method := '';
        if req.Find('method') is TJSONString then
          method := req.Strings['method'];
        KitNativeLang := '';
        if req.Find('lang') is TJSONString then
          KitNativeLang := req.Strings['lang'];
        if not (req.Find('params') is TJSONObject) then
        begin
          req.Delete('params');
          req.Add('params', TJSONObject.Create);
        end;
        params := req.Objects['params'];
        res := nil;
        code := '';
        emsg := '';
        try
          if method = 'tkit.hello' then
          begin
            h := TJSONObject(GetJSON(KitCapabilitiesJson(Key, Version, Caps)));
            if h.IndexOfName('protocol') >= 0 then   // KitCapabilitiesJson đã có "protocol" của tKit Link – dùng số của extension
              h.Delete('protocol');
            h.Add('protocol', TKIT_EXT_PROTOCOL);
            if Assigned(Hello) then
              Hello(h);
            res := h;
          end
          else if method = 'tkit.open' then
          begin
            pg := params.Get('page', '');
            ok := pg = '';
            for i := 0 to High(Pages) do
              if SameText(Pages[i], pg) then
                ok := True;
            if not ok then
            begin
              code := 'bad_params';
              emsg := 'page: ' + pg;
            end
            else
            begin
              f := KitFind(Key);
              // máy chỉ có bản dòng lệnh: KitFind có thể trả chính exe đang chạy (chương trình nhận) – mở lại nó vô ích
              if f.Ok and SameText(ExpandFileName(f.Path), ExpandFileName(ParamStr(0))) then
                f.Ok := False;
              if not f.Ok then
              begin
                code := 'not_found';
                emsg := _('Không thấy app trên máy này.');
              end
              else if (pg = '') and KitNativeLaunch(f, []) then
                res := TJSONObject.Create(['ok', True])
              else if (pg <> '') and KitNativeLaunch(f, ['--page', pg]) then
                res := TJSONObject.Create(['ok', True])
              else
              begin
                code := 'internal';
                emsg := _('Không mở được app.');
              end;
            end;
          end
          else if Assigned(Handler) then
          begin
            res := Handler(method, params, code, emsg);
            if (res = nil) and (code = '') then
              code := 'internal';
            if (res = nil) and (code = 'unknown_method') and (method = 'tkit.status') then
            begin
              code := '';
              res := TJSONObject.Create(['lines', TJSONArray.Create, 'badge', '']);
            end;
          end
          else
            code := 'unknown_method';
        except
          on E: Exception do
          begin
            FreeAndNil(res);
            code := 'internal';
            emsg := E.Message;
          end;
        end;
        if res <> nil then
          resp.Add('result', res)
        else
        begin
          if code = 'unknown_method' then
            emsg := method;
          resp.Add('error', TJSONObject.Create(['code', code, 'message', emsg]));
        end;
        Send(resp);
      finally
        resp.Free;
        GCurId := nil;
        req.Free;
      end;
    end;
  finally
    inp.Free;
    FreeAndNil(GOut);
  end;
end;

end.
