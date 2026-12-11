{ tNetKit – khởi động cùng máy (chỉ cho người dùng hiện tại, không cần quyền quản trị).
  Windows: khóa HKCU\Software\Microsoft\Windows\CurrentVersion\Run · macOS: ~/Library/LaunchAgents/*.plist ·
  Linux: ~/.config/autostart/*.desktop. App được mở với tham số --tray: chạy ẩn ở khay hệ thống, theo dõi kênh theo lịch.
  Không phụ thuộc LCL (bản dòng lệnh dùng được: --startup on|off). }
unit tnk_startup;

{$mode objfpc}{$H+}

interface

const
  TRAY_ARG = '--tray';

{ đường dẫn bản giao diện (gọi từ tNetKit-cli → tìm tNetKit cạnh nó) }
function StartupExe: string;
function StartupEnabled: Boolean;
{ bật / tắt; bật lại cũng cập nhật đường dẫn (bản portable bị chuyển thư mục) }
function SetStartup(On: Boolean; out Err: string): Boolean;
{ nơi ghi mục khởi động – để hiện cho người dùng }
function StartupWhere: string;
{ app được mở bằng mục khởi động cùng máy (tham số --tray) }
function StartedFromTray: Boolean;

implementation

uses
  Classes, SysUtils, StrUtils, tnk_brand, tnk_i18n
  {$IFDEF WINDOWS}, Registry{$ENDIF};

const
  RUN_KEY = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RUN_NAME = 'tNetKit';
  MAC_ID = 'net.tinsoftware.tvideoauto';

function StartupExe: string;
var
  dir, nm: string;
begin
  Result := ExpandFileName(ParamStr(0));
  nm := LowerCase(ChangeFileExt(ExtractFileName(Result), ''));
  if (Pos('cli', nm) > 0) then
  begin
    dir := ExtractFilePath(Result);
    {$IFDEF WINDOWS}
    Result := dir + 'tNetKit.exe';
    {$ELSE}
    Result := dir + 'tNetKit';
    {$ENDIF}
  end;
end;

{$IFNDEF WINDOWS}
function StartupFile: string;
begin
  {$IFDEF DARWIN}
  Result := IncludeTrailingPathDelimiter(GetUserDir) + 'Library/LaunchAgents/' + MAC_ID + '.plist';
  {$ELSE}
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Result = '' then
    Result := IncludeTrailingPathDelimiter(GetUserDir) + '.config';
  Result := IncludeTrailingPathDelimiter(Result) + 'autostart/tvideoauto.desktop';
  {$ENDIF}
end;

function XmlEsc(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]),
    '>', '&gt;', [rfReplaceAll]);
end;
{$ENDIF}

function StartedFromTray: Boolean;
var
  i: Integer;
begin
  for i := 1 to ParamCount do
    if ParamStr(i) = TRAY_ARG then
      Exit(True);
  Result := False;
end;

function StartupWhere: string;
begin
  {$IFDEF WINDOWS}
  Result := 'HKCU\' + RUN_KEY + '\' + RUN_NAME;
  {$ELSE}
  Result := StartupFile;
  {$ENDIF}
end;

function StartupEnabled: Boolean;
{$IFDEF WINDOWS}
var
  r: TRegistry;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Result := False;
  r := TRegistry.Create(KEY_READ);
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKeyReadOnly(RUN_KEY) then
      Result := r.ValueExists(RUN_NAME);
  finally
    r.Free;
  end;
  {$ELSE}
  Result := FileExists(StartupFile);
  {$ENDIF}
end;

function SetStartup(On: Boolean; out Err: string): Boolean;
var
  exe: string;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ELSE}
  fn: string;
  sl: TStringList;
  {$ENDIF}
begin
  Err := '';
  exe := StartupExe;
  if On and not FileExists(exe) then
  begin
    Err := _('Không tìm thấy file chạy: ') + exe;
    Exit(False);
  end;
  try
    {$IFDEF WINDOWS}
    r := TRegistry.Create(KEY_READ or KEY_WRITE);
    try
      r.RootKey := HKEY_CURRENT_USER;
      if not r.OpenKey(RUN_KEY, True) then
        raise Exception.Create('HKCU\' + RUN_KEY);
      if On then
        r.WriteString(RUN_NAME, '"' + exe + '" ' + TRAY_ARG)
      else if r.ValueExists(RUN_NAME) then
        r.DeleteValue(RUN_NAME);
    finally
      r.Free;
    end;
    {$ELSE}
    fn := StartupFile;
    if not On then
    begin
      if FileExists(fn) and not DeleteFile(fn) then
        raise Exception.Create(fn);
    end
    else
    begin
      ForceDirectories(ExtractFilePath(fn));
      sl := TStringList.Create;
      try
        {$IFDEF DARWIN}
        sl.Add('<?xml version="1.0" encoding="UTF-8"?>');
        sl.Add('<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">');
        sl.Add('<plist version="1.0"><dict>');
        sl.Add('  <key>Label</key><string>' + MAC_ID + '</string>');
        sl.Add('  <key>ProgramArguments</key><array><string>' + XmlEsc(exe) + '</string><string>' + TRAY_ARG +
          '</string></array>');
        sl.Add('  <key>RunAtLoad</key><true/>');
        sl.Add('  <key>ProcessType</key><string>Interactive</string>');
        sl.Add('</dict></plist>');
        {$ELSE}
        sl.Add('[Desktop Entry]');
        sl.Add('Type=Application');
        sl.Add('Name=' + AppName);
        sl.Add('Exec="' + exe + '" ' + TRAY_ARG);
        sl.Add('X-GNOME-Autostart-enabled=true');
        sl.Add('Terminal=false');
        {$ENDIF}
        sl.SaveToFile(fn);
      finally
        sl.Free;
      end;
    end;
    {$ENDIF}
    Result := True;
  except
    on E: Exception do
    begin
      Err := _('Không ghi được mục khởi động cùng máy: ') + E.Message;
      Result := False;
    end;
  end;
end;

end.
