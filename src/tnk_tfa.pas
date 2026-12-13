{ tNetKit – tích hợp tFolderAudit (app kiểm kê dung lượng & phân quyền thư mục của tinsoftware).
  tNetKit tìm thấy máy trạm + thư mục chia sẻ (agent kiểm kê, thẻ Máy này) → mở tFolderAudit quét chia sẻ đó,
  xuất danh sách chia sẻ thành bộ nguồn quét, hoặc tìm thư mục lớn trên ổ sắp đầy.
  Chỉ gọi tFolderAudit bằng tham số dòng lệnh – không đọc / ghi dữ liệu của tFolderAudit. Không phụ thuộc LCL. }
unit tnk_tfa;

{$mode objfpc}{$H+}
{$modeswitch arrayoperators}

interface

uses
  Classes, SysUtils, fpjson;

const
  TFA_URL = 'https://tinsoftware.net/app/tfolderaudit';  {noi18n}
  TFA_SET_NAME = 'tNetKit';                              {noi18n}

type
  { một thư mục chia sẻ SMB của máy trạm }
  TShareRef = record
    Host, Name, Path, Site, Id: string;   // Path = đường dẫn trên máy đó (D:\Share\KeToan)
  end;
  TShareArray = array of TShareRef;

{ đường dẫn tFolderAudit (bản giao diện): tKit Link (KitFind – đường dẫn tự chọn, ghi danh, thư mục bên cạnh, chỗ cài quen thuộc)
  → Configured → TNK_TFA → menu Explorer "Quét bằng tFolderAudit" (HKCU) → Program Files → PATH; '' nếu không có }
function FindTfa(const Configured: string = ''): string;
{ \\máy\chia sẻ }
function ShareUnc(const S: TShareRef): string;
{ ổ đĩa của máy trạm qua chia sẻ quản trị: "C:" → \\máy\C$ (cần quyền quản trị trên máy đó) }
function DiskUnc(const Host, Drive: string): string;
{ chia sẻ trong một báo cáo kiểm kê (bỏ chia sẻ ẩn có $) }
function SharesOf(R: TJSONObject): TShareArray;
{ mọi chia sẻ của danh sách báo cáo (lọc theo chi nhánh nếu Site <> '') }
procedure AddShares(var A: TShareArray; R: TJSONObject; const Site: string = '');
{ CSV (UTF-8, ;) cột đầu là \\máy\chia sẻ – tFolderAudit nhận bằng --source-file / --import-sources }
function SharesCsv(const A: TShareArray): string;
{ ổ sắp đầy trong báo cáo: danh sách "C:" có % trống < Pct }
function LowDisks(R: TJSONObject; Pct: Integer): TStringArray;
{ khả năng tFolderAudit đã khai (tKit Link) cho đúng exe này; '' = bản cũ / chưa từng chạy → chỉ mở thường, không tham số }
function TfaCaps(const Exe: string): string;
{ chạy tFolderAudit (không chờ): Target = \\máy\chia sẻ hoặc ổ đĩa; Page = perm | files | tree…; trả False + Err nếu lỗi.
  Tham số theo khả năng tFA khai (skill tkit-link mục 5) }
function OpenInTfa(const Exe, Target, Page: string; out Err: string): Boolean;
{ ghi danh sách chia sẻ ra tệp tạm rồi mở tFolderAudit quét chung một cây (bộ nguồn SetName) }
function OpenSharesInTfa(const Exe: string; const A: TShareArray; const SetName, Page: string; out Err: string): Boolean;

implementation

uses
  Process, StrUtils, tnk_sys, tnk_i18n, tnk_model, tkit_link
  {$IFDEF WINDOWS}, Registry{$ENDIF};

function JS(O: TJSONObject; const Path: string): string;
var
  d: TJSONData;
begin
  Result := '';
  if O = nil then
    Exit;
  d := O.FindPath(Path);
  if (d <> nil) and (d.JSONType in [jtString, jtNumber, jtBoolean]) then
    Result := d.AsString;
end;

function JF(O: TJSONObject; const Path: string): Double;
var
  d: TJSONData;
begin
  Result := 0;
  d := O.FindPath(Path);
  if (d <> nil) and (d.JSONType = jtNumber) then
    Result := d.AsFloat;
end;

function TfaExe: string;
begin
  {$IFDEF WINDOWS}
  Result := 'tFolderAudit.exe';  {noi18n}
  {$ELSE}
  Result := 'tFolderAudit';  {noi18n}
  {$ENDIF}
end;

{$IFDEF WINDOWS}
{ lệnh menu chuột phải Explorer do tFolderAudit tự ghi: "C:\…\tFolderAudit.exe" "%1" }
function FromExplorerMenu: string;
var
  r: TRegistry;
  v: string;
  k: Integer;
begin
  Result := '';
  r := TRegistry.Create(KEY_READ);
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKeyReadOnly('Software\Classes\Directory\shell\tFolderAudit\command') then  {noi18n}
    begin
      v := Trim(r.ReadString(''));
      if (v <> '') and (v[1] = '"') then
      begin
        k := PosEx('"', v, 2);
        if k > 2 then
          Result := Copy(v, 2, k - 2);
      end;
    end;
  except
    Result := '';
  end;
  r.Free;
end;
{$ENDIF}

function FindTfa(const Configured: string): string;
var
  c: array of string;
  p: string;
  i: Integer;
begin
  if KitFind('tfa').Ok then   {noi18n}
    Exit(KitFind('tfa').Path);   {noi18n}
  c := nil;
  if Configured <> '' then
    c := [Configured];
  if EnvUtf8('TNK_TFA') <> '' then
    c := c + [EnvUtf8('TNK_TFA')];
  c := c + [ExeDir + TfaExe,
    ExpandFileName(ExeDir + '..' + PathDelim + 'tFolderAudit' + PathDelim + TfaExe)];  {noi18n}
  {$IFDEF WINDOWS}
  c := c + [FromExplorerMenu];
  for p in [EnvUtf8('ProgramFiles'), EnvUtf8('ProgramW6432'), EnvUtf8('LOCALAPPDATA') + '\Programs'] do  {noi18n}
    if p <> '' then
      c := c + [p + '\tinsoftware\tFolderAudit\' + TfaExe, p + '\tFolderAudit\' + TfaExe];  {noi18n}
  {$ENDIF}
  for i := 0 to High(c) do
    if (c[i] <> '') and FileExists(c[i]) then
      Exit(c[i]);
  Result := ExeSearch(TfaExe, GetEnvironmentVariable('PATH'));
end;

function ShareUnc(const S: TShareRef): string;
begin
  Result := '\\' + S.Host + '\' + S.Name;
end;

function DiskUnc(const Host, Drive: string): string;
var
  d: string;
begin
  d := Trim(Drive);
  if (Length(d) >= 1) and (d[1] = '/') then
    Exit('');   // ổ Linux: không có chia sẻ quản trị
  Result := '\\' + Host + '\' + Copy(d, 1, 1) + '$';
end;

function SharesOf(R: TJSONObject): TShareArray;
begin
  Result := nil;
  AddShares(Result, R);
end;

procedure AddShares(var A: TShareArray; R: TJSONObject; const Site: string);
var
  d: TJSONData;
  arr: TJSONArray;
  i: Integer;
  sh: TShareRef;
  host: string;
begin
  if R = nil then
    Exit;
  if (Site <> '') and not SameText(JS(R, 'site'), Site) then  {noi18n}
    Exit;
  host := JS(R, 'host.name');  {noi18n}
  if host = '' then
    Exit;
  d := R.FindPath('shares');  {noi18n}
  if not (d is TJSONArray) then
    Exit;
  arr := TJSONArray(d);
  for i := 0 to arr.Count - 1 do
    if arr[i] is TJSONObject then
    begin
      sh.Host := host;
      sh.Name := JS(TJSONObject(arr[i]), 'name');  {noi18n}
      sh.Path := JS(TJSONObject(arr[i]), 'path');  {noi18n}
      sh.Site := JS(R, 'site');  {noi18n}
      sh.Id := JS(R, 'id');  {noi18n}
      if (sh.Name = '') or (Pos('$', sh.Name) > 0) then
        Continue;
      SetLength(A, Length(A) + 1);
      A[High(A)] := sh;
    end;
end;

function CsvCell(const V: string): string;
begin
  if (Pos(';', V) > 0) or (Pos('"', V) > 0) then
    Result := '"' + StringReplace(V, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := V;
end;

function SharesCsv(const A: TShareArray): string;
var
  i: Integer;
begin
  Result := 'Path;Host;Share;Local path;Site' + LineEnding;  {noi18n}
  for i := 0 to High(A) do
    Result := Result + CsvCell(ShareUnc(A[i])) + ';' + CsvCell(A[i].Host) + ';' + CsvCell(A[i].Name) + ';' +
      CsvCell(A[i].Path) + ';' + CsvCell(A[i].Site) + LineEnding;
end;

function LowDisks(R: TJSONObject; Pct: Integer): TStringArray;
var
  d: TJSONData;
  o: TJSONObject;
  i: Integer;
  sz, fr: Double;
begin
  Result := nil;
  if R = nil then
    Exit;
  d := R.FindPath('disks');  {noi18n}
  if not (d is TJSONArray) then
    Exit;
  for i := 0 to TJSONArray(d).Count - 1 do
    if TJSONArray(d)[i] is TJSONObject then
    begin
      o := TJSONObject(TJSONArray(d)[i]);
      sz := JF(o, 'sizeGB');  {noi18n}
      fr := JF(o, 'freeGB');  {noi18n}
      if (sz > 0) and (fr * 100 / sz < Pct) then
        Result := Result + [JS(o, 'drive')];  {noi18n}
    end;
end;

function Launch(const Exe: string; const Args: array of string; out Err: string): Boolean;
var
  p: TProcess;
  a: string;
begin
  Err := '';
  if (Exe = '') or not FileExists(Exe) then
  begin
    Err := _('Chưa tìm thấy tFolderAudit trên máy này.');
    Exit(False);
  end;
  p := TProcess.Create(nil);
  try
    p.Executable := Exe;
    for a in Args do
      p.Parameters.Add(a);
    p.Options := [];
    p.ShowWindow := swoShowNormal;
    try
      p.Execute;
      Result := True;
    except
      on E: Exception do
      begin
        Err := E.Message;
        Result := False;
      end;
    end;
  finally
    p.Free;   // không chờ – tFolderAudit chạy tiếp sau khi giải phóng đối tượng
  end;
end;

function TfaCaps(const Exe: string): string;
var
  f: TKitFound;
begin
  f := KitFind('tfa');   {noi18n}
  if f.Ok and SameText(f.Path, Exe) then
    Result := f.Caps
  else
    Result := '';
end;

function HasCap(const Caps, Cap: string): Boolean;
begin
  Result := Pos(',' + Cap + ',', ',' + StringReplace(Caps, ' ', '', [rfReplaceAll]) + ',') > 0;
end;

function OpenInTfa(const Exe, Target, Page: string; out Err: string): Boolean;
var
  caps: string;
begin
  caps := TfaCaps(Exe);
  if caps = '' then
    Result := Launch(Exe, [], Err)   // tFA chưa khai khả năng: mở thường
  else if (Page <> '') and HasCap(caps, 'page') then   {noi18n}
    Result := Launch(Exe, [Target, '--page', Page], Err)  {noi18n}
  else
    Result := Launch(Exe, [Target], Err);
end;

function OpenSharesInTfa(const Exe: string; const A: TShareArray; const SetName, Page: string; out Err: string): Boolean;
var
  fn: string;
  args: array of string;
begin
  if Length(A) = 0 then
  begin
    Err := _('Không có thư mục chia sẻ nào.');
    Exit(False);
  end;
  if (Length(A) = 1) or not HasCap(TfaCaps(Exe), 'source-file') then   {noi18n}
    Exit(OpenInTfa(Exe, ShareUnc(A[0]), Page, Err));
  fn := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tnetkit-shares-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '.csv';  {noi18n}
  try
    WriteText(fn, #$EF#$BB#$BF + SharesCsv(A));
  except
    on E: Exception do
    begin
      Err := E.Message;
      Exit(False);
    end;
  end;
  args := ['--source-file', fn, '--name', SetName];  {noi18n}
  if Page <> '' then
    args := args + ['--page', Page];  {noi18n}
  Result := Launch(Exe, args, Err);
end;

end.
