{ tNetKit – hệ thống: thư mục dữ liệu (cài đặt / portable), chạy tiến trình con đọc từng dòng,
  dừng cả cây tiến trình (yt-dlp → ffmpeg), tìm công cụ đi kèm (yt-dlp, ffmpeg, deno).
  Không phụ thuộc LCL – dùng chung cho bản giao diện và bản dòng lệnh. }
unit tnk_sys;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Process;

type
  TLineEvent = procedure(const Line: string) of object;

  { TLineProcess – chạy chương trình, trả về từng dòng đầu ra (stdout + stderr gộp) }

  TLineProcess = class
  private
    FProc: TProcess;
    FBuf: string;
    FOnLine: TLineEvent;
    FAborted: Boolean;
    procedure Emit(const S: string);
  public
    constructor Create(const Exe: string; Args: TStrings);
    destructor Destroy; override;
    procedure Start;
    { đọc hết dữ liệu đang có; trả về False khi tiến trình đã kết thúc và đọc xong }
    function Pump: Boolean;
    { dừng nhẹ (Ctrl+C / SIGINT) để yt-dlp/ffmpeg kịp đóng file, quá Grace ms thì dừng hẳn cả cây }
    procedure Stop(GraceMs: Integer = 4000);
    function ExitCode: Integer;
    function Pid: Integer;
    { gửi chữ vào đầu vào chuẩn (VD trả lời câu hỏi của rclone) / đóng đầu vào }
    procedure SendInput(const S: string);
    procedure CloseInput;
    property OnLine: TLineEvent read FOnLine write FOnLine;
    property Aborted: Boolean read FAborted;
  end;

{ chạy đồng bộ, gom toàn bộ đầu ra; TimeoutMs = 0 → không giới hạn }
function RunCapture(const Exe: string; const Args: array of string; out Output: string;
  TimeoutMs: Integer = 60000): Integer;

function ExeDir: string;
{ biến môi trường dạng UTF-8 (Windows: đọc bản Unicode – đường dẫn có dấu không hỏng) }
function EnvUtf8(const Name: string): string;
{ tham số dòng lệnh dạng UTF-8 (Windows: ParamStr là bảng mã ANSI → "Kênh thử" thành "K?nh th?") }
function ArgCount: Integer;
function Arg(I: Integer): string;
function DataDir: string;          // cấu hình, lịch sử, danh sách đã tải
function IsPortable: boolean;
function ExeName(const Base: string): string;   // thêm .exe trên Windows
{ tìm công cụ: cạnh exe → PATH; '' nếu không có }
function FindTool(const Base: string): string;
function OSName: string;           // 'windows' | 'macos' | 'linux'
function NowStamp: string;         // 2026-12-03 21:05:09
function SafeFileName(const S: string; MaxLen: Integer = 120): string;
function HumanBytes(B: Int64): string;
function HumanDuration(Sec: Int64): string;
function FileSizeOf(const FN: string): Int64;
{ so sánh mã bí mật (token) theo thời gian hằng – không lộ độ dài phần khớp qua thời gian trả lời; chuỗi rỗng không khớp gì }
function SecretEq(const A, B: string): Boolean;
{ ghi danh sách dòng (UTF-8, không BOM) an toàn: ghi FN.tmp rồi mới thay tệp cũ – mất điện / ổ đầy giữa chừng không mất tệp cũ }
procedure SaveListAtomic(L: TStrings; const FN: string);
procedure OpenInShell(const PathOrUrl: string);
{ chỉ cho một phiên tNetKit dùng một thư mục dữ liệu (giao diện hoặc --watch) – False nếu đã có phiên khác }
function AcquireInstanceLock: Boolean;
{ nhả khóa 1 phiên (trước khi mở lại app) }
procedure ReleaseInstanceLock;
{ chạy lại chính app (đổi ngôn ngữ / cỡ chữ / sau khi cập nhật) – phiên mới chờ phiên này thoát }
procedure RelaunchSelf;
{ đang chạy với quyền quản trị (Windows: token elevated; Unix: root) }
function IsElevated: Boolean;
{ mở lại app với quyền quản trị – CHỈ khi người dùng bấm nút (Windows UAC "runas"); False nếu bị huỷ / không chạy được.
  Phiên mới (--relaunch) chờ phiên này thoát (khoá 1 phiên) rồi mới chạy. Unix: không hỗ trợ (False). }
function RelaunchAsAdmin: Boolean;
{ dung lượng trống / tổng của ổ chứa Dir (byte); -1 nếu không đọc được }
function DiskFreeOf(const Dir: string; out Total: Int64): Int64;
{ curl có sẵn (Windows 10+ / macOS / Linux) }
function CurlExe: string;

implementation

uses
  {$IFDEF WINDOWS}Windows, ShellApi,{$ENDIF}
  {$IFDEF UNIX}BaseUnix, Unix,{$ENDIF}
  tnk_brand;

{ Tiến trình con (yt-dlp là Python) phải in UTF-8 để tên video có dấu không bị lỗi.
  Windows: đặt biến cho chính tiến trình này (khởi động) → con tự kế thừa; KHÔNG chép môi trường qua TProcess vì
  GetEnvironmentString trả bảng mã ANSI (đường dẫn có dấu như C:\Users\Hùng sẽ hỏng). Unix: chép môi trường (đánh số từ 1). }
procedure CopyEnvUtf8(Env: TStrings);
{$IFNDEF WINDOWS}
var
  i: Integer;
{$ENDIF}
begin
  {$IFNDEF WINDOWS}
  for i := 1 to GetEnvironmentVariableCount do
    Env.Add(GetEnvironmentString(i));
  Env.Add('PYTHONIOENCODING=utf-8');
  Env.Add('PYTHONUTF8=1');
  {$ENDIF}
end;

{ TLineProcess }

constructor TLineProcess.Create(const Exe: string; Args: TStrings);
begin
  inherited Create;
  FProc := TProcess.Create(nil);
  FProc.Executable := Exe;
  FProc.Parameters.Assign(Args);
  FProc.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
  FProc.ShowWindow := swoHIDE;
  // yt-dlp in UTF-8 dù Windows đang dùng bảng mã khác
  FProc.Environment.Clear;
end;

destructor TLineProcess.Destroy;
begin
  if FProc.Running then
    Stop(1500);
  FProc.Free;
  inherited Destroy;
end;

procedure TLineProcess.Start;
begin
  CopyEnvUtf8(FProc.Environment);
  FProc.Execute;
end;

procedure TLineProcess.SendInput(const S: string);
begin
  if (S <> '') and FProc.Running then
  try
    FProc.Input.Write(S[1], Length(S));
  except
  end;
end;

procedure TLineProcess.CloseInput;
begin
  try
    FProc.CloseInput;
  except
  end;
end;

procedure TLineProcess.Emit(const S: string);
var
  L: string;
begin
  L := S;
  while (L <> '') and (L[Length(L)] in [#13, #10]) do
    SetLength(L, Length(L) - 1);
  if (L <> '') and Assigned(FOnLine) then
    FOnLine(L);
end;

function TLineProcess.Pump: Boolean;
var
  n, p: Integer;
  chunk: string;
  got: Boolean;
begin
  got := False;
  n := FProc.Output.NumBytesAvailable;
  while n > 0 do
  begin
    SetLength(chunk, n);
    n := FProc.Output.Read(chunk[1], n);
    if n <= 0 then
      Break;
    SetLength(chunk, n);
    FBuf := FBuf + chunk;
    got := True;
    n := FProc.Output.NumBytesAvailable;
  end;
  // tách dòng theo \n hoặc \r (thanh tiến trình của yt-dlp dùng \r khi không có --newline)
  repeat
    p := 1;
    while (p <= Length(FBuf)) and not (FBuf[p] in [#10, #13]) do
      Inc(p);
    if p > Length(FBuf) then
      Break;
    Emit(Copy(FBuf, 1, p - 1));
    Delete(FBuf, 1, p);
  until False;
  if FProc.Running then
    Exit(True);
  if (not got) and (FProc.Output.NumBytesAvailable = 0) then
  begin
    if FBuf <> '' then
      Emit(FBuf);
    FBuf := '';
    Exit(False);
  end;
  Result := True;
end;

{$IFDEF WINDOWS}
procedure KillTree(Pid: DWORD);
var
  o: string;
begin
  // taskkill /T dừng cả yt-dlp lẫn ffmpeg do nó gọi
  RunCapture('taskkill', ['/PID', IntToStr(Pid), '/T', '/F'], o, 10000);
end;
{$ENDIF}

procedure TLineProcess.Stop(GraceMs: Integer);
var
  t: QWord;
  o: string;
begin
  if not FProc.Running then
    Exit;
  FAborted := True;
  {$IFDEF UNIX}
  // SIGINT cho các tiến trình con trước (ffmpeg ghi nốt phần cuối file), rồi tới yt-dlp
  RunCapture('pkill', ['-INT', '-P', IntToStr(FProc.ProcessID)], o, 3000);
  FpKill(FProc.ProcessID, SIGINT);
  {$ENDIF}
  {$IFDEF WINDOWS}
  // không gửi được Ctrl+C cho tiến trình không có console → dừng nhẹ bằng taskkill (không /F) rồi mới /F
  RunCapture('taskkill', ['/PID', IntToStr(FProc.ProcessID), '/T'], o, 3000);
  {$ENDIF}
  t := GetTickCount64;
  while FProc.Running and (GetTickCount64 - t < QWord(GraceMs)) do
  begin
    Pump;
    Sleep(100);
  end;
  if FProc.Running then
  begin
    {$IFDEF WINDOWS}
    KillTree(FProc.ProcessID);
    {$ELSE}
    RunCapture('pkill', ['-KILL', '-P', IntToStr(FProc.ProcessID)], o, 3000);
    {$ENDIF}
    FProc.Terminate(1);
  end;
  while Pump do
    Sleep(20);
end;

function TLineProcess.ExitCode: Integer;
begin
  Result := FProc.ExitCode;
end;

function TLineProcess.Pid: Integer;
begin
  Result := FProc.ProcessID;
end;

function RunCapture(const Exe: string; const Args: array of string; out Output: string; TimeoutMs: Integer): Integer;
var
  p: TProcess;
  buf: string;
  n: Integer;
  t: QWord;
  a: string;
begin
  Output := '';
  Result := -1;
  p := TProcess.Create(nil);
  try
    p.Executable := Exe;
    for a in Args do
      p.Parameters.Add(a);
    p.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
    p.ShowWindow := swoHIDE;
    CopyEnvUtf8(p.Environment);
    try
      p.Execute;
    except
      on E: Exception do
      begin
        Output := E.Message;
        Exit(-1);
      end;
    end;
    t := GetTickCount64;
    repeat
      n := p.Output.NumBytesAvailable;
      if n > 0 then
      begin
        SetLength(buf, n);
        n := p.Output.Read(buf[1], n);
        if n > 0 then
          Output := Output + Copy(buf, 1, n);
      end
      else if p.Running then
        Sleep(15);
      if (TimeoutMs > 0) and p.Running and (GetTickCount64 - t > QWord(TimeoutMs)) then
      begin
        p.Terminate(124);
        Output := Output + LineEnding + 'timeout';
        Break;
      end;
    until (not p.Running) and (p.Output.NumBytesAvailable = 0);
    Result := p.ExitCode;
  finally
    p.Free;
  end;
end;

function ExeDir: string;
{$IFDEF WINDOWS}
var
  buf: array[0..MAX_PATH * 4] of WideChar;
  n: DWORD;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  // bản Unicode: thư mục portable có dấu (D:\Công cụ\tNetKit) không hỏng
  n := GetModuleFileNameW(0, @buf[0], Length(buf));
  if n > 0 then
    Exit(IncludeTrailingPathDelimiter(ExtractFilePath(UTF8Encode(WideString(PWideChar(@buf[0]))))));
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function IsPortable: boolean;
begin
  // bản portable: có file portable.txt (hoặc thư mục data) cạnh exe
  Result := FileExists(ExeDir + 'portable.txt') or DirectoryExists(ExeDir + 'data');
end;

{$IFDEF WINDOWS}
function CommandLineToArgvW(lpCmdLine: PWideChar; out pNumArgs: Integer): PPWideChar; stdcall; external 'shell32.dll';

var
  GArgs: array of string;
  GArgsOk: Boolean = False;

procedure LoadArgs;
var
  p: PPWideChar;
  n, i: Integer;
begin
  GArgsOk := True;
  p := CommandLineToArgvW(GetCommandLineW, n);
  if p = nil then
    Exit;
  SetLength(GArgs, n);
  for i := 0 to n - 1 do
    GArgs[i] := UTF8Encode(WideString(p[i]));
  LocalFree(HLOCAL(p));
end;
{$ENDIF}

function ArgCount: Integer;
begin
  {$IFDEF WINDOWS}
  if not GArgsOk then
    LoadArgs;
  if Length(GArgs) > 0 then
    Exit(Length(GArgs) - 1);
  {$ENDIF}
  Result := ParamCount;
end;

function Arg(I: Integer): string;
begin
  {$IFDEF WINDOWS}
  if not GArgsOk then
    LoadArgs;
  if Length(GArgs) > 0 then
  begin
    if (I >= 0) and (I < Length(GArgs)) then
      Exit(GArgs[I]);
    Exit('');
  end;
  {$ENDIF}
  Result := ParamStr(I);
end;

function EnvUtf8(const Name: string): string;
begin
  {$IFDEF WINDOWS}
  Result := UTF8Encode(SysUtils.GetEnvironmentVariable(UnicodeString(Name)));
  {$ELSE}
  Result := SysUtils.GetEnvironmentVariable(Name);
  {$ENDIF}
end;

function DataDir: string;
var
  env: string;
begin
  env := EnvUtf8('TNK_DATA');
  if env <> '' then
    Result := IncludeTrailingPathDelimiter(env)
  else if IsPortable then
    Result := ExeDir + 'data' + PathDelim
  else
  begin
    // cố định theo tên app (không theo tên exe) → tNetKit.exe và tNetKit-cli.exe dùng chung dữ liệu
    {$IF defined(WINDOWS)}
    Result := EnvUtf8('LOCALAPPDATA');
    if Result = '' then
      Result := EnvUtf8('APPDATA');
    Result := IncludeTrailingPathDelimiter(Result) + AppName + PathDelim;
    {$ELSEIF defined(DARWIN)}
    Result := EnvUtf8('HOME') + '/Library/Application Support/' + AppName + '/';
    {$ELSE}
    Result := EnvUtf8('XDG_CONFIG_HOME');
    if Result = '' then
      Result := EnvUtf8('HOME') + '/.config';
    Result := IncludeTrailingPathDelimiter(Result) + AppName + '/';
    {$ENDIF}
  end;
  ForceDirectories(Result);
end;


function ExeName(const Base: string): string;
begin
  {$IFDEF WINDOWS}
  Result := Base + '.exe';
  {$ELSE}
  Result := Base;
  {$ENDIF}
end;

function DiskFreeOf(const Dir: string; out Total: Int64): Int64;
var
  d: string;
  {$IFDEF WINDOWS}
  avail, tot, fr: QWord;
  w: UnicodeString;
  {$ELSE}
  st: TStatFs;
  {$ENDIF}
begin
  Result := -1;
  Total := 0;
  d := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  // thư mục chưa tạo → đi ngược lên thư mục cha có thật
  while (d <> '') and not DirectoryExists(d) and (ExtractFileDir(d) <> d) do
    d := ExtractFileDir(d);
  {$IFDEF WINDOWS}
  w := UnicodeString(IncludeTrailingPathDelimiter(d));
  if GetDiskFreeSpaceExW(PWideChar(w), @avail, @tot, @fr) then
  begin
    Result := Int64(avail);
    Total := Int64(tot);
  end;
  {$ELSE}
  if fpStatFS(PChar(d), @st) = 0 then
  begin
    Result := Int64(st.bavail) * Int64(st.bsize);
    Total := Int64(st.blocks) * Int64(st.bsize);
  end;
  {$ENDIF}
end;

function CurlExe: string;
begin
  Result := FindTool('curl');
  {$IFDEF WINDOWS}
  if Result = '' then
    Result := SysUtils.GetEnvironmentVariable('SystemRoot') + '\System32\curl.exe';
  {$ENDIF}
end;

function FindTool(const Base: string): string;
begin
  Result := ExeDir + ExeName(Base);
  if FileExists(Result) then
    Exit;
  Result := ExeSearch(ExeName(Base), SysUtils.GetEnvironmentVariable('PATH'));
  if Result <> '' then
    Exit;
  {$IFDEF DARWIN}
  for Result in ['/opt/homebrew/bin/' + Base, '/usr/local/bin/' + Base] do
    if FileExists(Result) then
      Exit;
  {$ENDIF}
  Result := '';
end;

function OSName: string;
begin
  {$IF defined(WINDOWS)}
  Result := 'windows';
  {$ELSEIF defined(DARWIN)}
  Result := 'macos';
  {$ELSE}
  Result := 'linux';
  {$ENDIF}
end;

function NowStamp: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

function SafeFileName(const S: string; MaxLen: Integer): string;
var
  i: Integer;
  c: Char;
begin
  Result := '';
  for i := 1 to Length(S) do
  begin
    c := S[i];
    if c in ['<', '>', ':', '"', '/', '\', '|', '?', '*', #0..#31] then
      Result := Result + '_'
    else
      Result := Result + c;
  end;
  Result := Trim(Result);
  while (Result <> '') and (Result[Length(Result)] in ['.', ' ']) do
    SetLength(Result, Length(Result) - 1);
  // cắt theo ký tự UTF-8 (không cắt giữa một chữ có dấu)
  if Length(Result) > MaxLen * 2 then
  begin
    i := MaxLen * 2;
    while (i > 1) and ((Ord(Result[i + 1]) and $C0) = $80) do
      Dec(i);
    Result := Trim(Copy(Result, 1, i));
  end;
  if Result = '' then
    Result := '_';
end;

function HumanBytes(B: Int64): string;
const
  U: array[0..4] of string = ('B', 'KB', 'MB', 'GB', 'TB');
var
  v: Double;
  i: Integer;
begin
  v := B;
  i := 0;
  while (v >= 1024) and (i < High(U)) do
  begin
    v := v / 1024;
    Inc(i);
  end;
  if i = 0 then
    Result := IntToStr(B) + ' B'
  else if (i >= 3) and (v < 10) then
    Result := FormatFloat('0.00', v) + ' ' + U[i]   // 1.96 GB – không làm tròn thành "2.0 GB" sát ngưỡng
  else
    Result := FormatFloat('0.0', v) + ' ' + U[i];
end;

function HumanDuration(Sec: Int64): string;
begin
  if Sec < 0 then
    Sec := 0;
  if Sec >= 3600 then
    Result := Format('%d:%.2d:%.2d', [Sec div 3600, (Sec div 60) mod 60, Sec mod 60])
  else
    Result := Format('%.2d:%.2d', [Sec div 60, Sec mod 60]);
end;

procedure SaveListAtomic(L: TStrings; const FN: string);
var
  tmp: string;
  bom: Boolean;
begin
  ForceDirectories(ExtractFileDir(FN));
  tmp := FN + '.tmp';  {noi18n}
  bom := L.WriteBOM;
  L.WriteBOM := False;
  try
    L.SaveToFile(tmp, TEncoding.UTF8);
  finally
    L.WriteBOM := bom;
  end;
  // Windows: RenameFile không ghi đè tệp có sẵn
  if FileExists(FN) then
    SysUtils.DeleteFile(FN);
  if not RenameFile(tmp, FN) then
    raise EInOutError.CreateFmt('Cannot write %s', [FN]);  {noi18n}
end;

function SecretEq(const A, B: string): Boolean;
var
  i: Integer;
  x: Integer;
begin
  if (A = '') or (B = '') then
    Exit(False);
  x := Length(A) xor Length(B);
  for i := 1 to Length(A) do
    x := x or (Ord(A[i]) xor Ord(B[1 + (i - 1) mod Length(B)]));
  Result := x = 0;
end;

function FileSizeOf(const FN: string): Int64;
var
  sr: TSearchRec;
begin
  Result := 0;
  if FindFirst(FN, faAnyFile, sr) = 0 then
  begin
    Result := sr.Size;
    SysUtils.FindClose(sr);
  end;
end;

var
  GLock: TFileStream = nil;

function AcquireInstanceLock: Boolean;
begin
  Result := GLock <> nil;
  if Result then
    Exit;
  try
    GLock := TFileStream.Create(DataDir + 'running.lock', fmCreate or fmShareExclusive);
    Result := True;
  except
    GLock := nil;
    Result := False;
  end;
end;

procedure ReleaseInstanceLock;
begin
  FreeAndNil(GLock);
end;

procedure RelaunchSelf;
var
  p: TProcess;
begin
  ReleaseInstanceLock;
  p := TProcess.Create(nil);
  try
    p.Executable := ParamStr(0);
    p.Parameters.Add('--relaunch');
    p.InheritHandles := False;
    p.Options := [];
    try
      p.Execute;
    except
    end;
  finally
    p.Free;
  end;
end;

function IsElevated: Boolean;
{$IFDEF WINDOWS}
type
  TTokElev = record
    TokenIsElevated: DWORD;
  end;
var
  tok: THandle;
  el: TTokElev;
  len: DWORD;
begin
  Result := False;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, tok) then
    Exit;
  try
    len := 0;
    if GetTokenInformation(tok, TTokenInformationClass(20), @el, SizeOf(el), len) then   // 20 = TokenElevation
      Result := el.TokenIsElevated <> 0;
  finally
    CloseHandle(tok);
  end;
end;
{$ELSE}
begin
  {$IFDEF UNIX}
  Result := fpgeteuid = 0;
  {$ELSE}
  Result := False;
  {$ENDIF}
end;
{$ENDIF}

function RelaunchAsAdmin: Boolean;
{$IFDEF WINDOWS}
var
  exe: UnicodeString;
begin
  exe := UnicodeString(ParamStr(0));
  Result := ShellExecuteW(0, 'runas', PWideChar(exe), '--relaunch', nil, SW_SHOWNORMAL) > 32;  {noi18n}
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

procedure OpenInShell(const PathOrUrl: string);
var
  o: string;
begin
  {$IFDEF WINDOWS}
  ShellExecuteW(0, 'open', PWideChar(UTF8Decode(PathOrUrl)), nil, nil, SW_SHOWNORMAL);
  {$ELSE}
  {$IFDEF DARWIN}
  RunCapture('open', [PathOrUrl], o, 5000);
  {$ELSE}
  RunCapture('xdg-open', [PathOrUrl], o, 5000);
  {$ENDIF}
  {$ENDIF}
end;

initialization
  {$IFDEF WINDOWS}
  SetEnvironmentVariableW('PYTHONIOENCODING', 'utf-8');
  SetEnvironmentVariableW('PYTHONUTF8', '1');
  {$ENDIF}

finalization
  GLock.Free;
end.
