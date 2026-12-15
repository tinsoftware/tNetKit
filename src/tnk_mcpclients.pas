{ tNetKit – tự thêm / gỡ máy chủ MCP "tnetkit" vào cấu hình các trợ lý AI trên máy:
  Claude Desktop (cả bản Microsoft Store – thư mục ảo hoá Packages\Claude_*\LocalCache), Claude Code, Cursor, Windsurf,
  Antigravity, Gemini CLI, VS Code (Copilot), Cline, Codex (OpenAI), LM Studio.
  • Ghi vào MỌI tệp cấu hình của app đó tìm thấy trên máy (Claude Desktop có thể có 2–3 bản – app chỉ đọc một).
  • Trước khi sửa: sao lưu <tệp>.bak-tnk-<thời gian>. Giữ nguyên mọi mục khác; chỉ đặt mcpServers.tnetkit.
  • Tệp hỏng vì dán thêm khối { } thứ hai (lỗi "Unexpected non-whitespace character after JSON"): tự gộp các khối lại.
  • Tệp hỏng kiểu khác: không đụng, báo lỗi rõ dòng nào.
  Không LCL. }
unit tnk_mcpclients;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TMcpFmt = (mfMcpServers, mfVsCode, mfCodexToml, mfClaudeCode);

  TMcpClientDef = record
    Key, Name: string;
    Fmt: TMcpFmt;
  end;

  TMcpClientState = record
    Installed: Boolean;     // tìm thấy app / thư mục cấu hình
    Configured: Boolean;    // đã có tnetkit đúng chỗ (mcpServers ở gốc) trong ít nhất một tệp
    Broken: Boolean;        // có tệp lỗi cú pháp / đặt sai chỗ – bấm Thêm để sửa
    Files: TStringArray;    // tệp cấu hình sẽ ghi
  end;

const
  MCP_CLIENTS: array[0..9] of TMcpClientDef = (
    (Key: 'claude-desktop'; Name: 'Claude Desktop'; Fmt: mfMcpServers),
    (Key: 'claude-code'; Name: 'Claude Code'; Fmt: mfClaudeCode),
    (Key: 'cursor'; Name: 'Cursor'; Fmt: mfMcpServers),
    (Key: 'windsurf'; Name: 'Windsurf'; Fmt: mfMcpServers),
    (Key: 'antigravity'; Name: 'Antigravity'; Fmt: mfMcpServers),
    (Key: 'gemini-cli'; Name: 'Gemini CLI'; Fmt: mfMcpServers),
    (Key: 'vscode'; Name: 'VS Code (Copilot)'; Fmt: mfVsCode),
    (Key: 'cline'; Name: 'Cline (VS Code)'; Fmt: mfMcpServers),
    (Key: 'codex'; Name: 'Codex (OpenAI)'; Fmt: mfCodexToml),
    (Key: 'lmstudio'; Name: 'LM Studio'; Fmt: mfMcpServers));
  MCP_SERVER_NAME = 'tnetkit';

function McpClientIndex(const Key: string): Integer;
function McpClientState(I: Integer): TMcpClientState;
{ thêm / cập nhật (Exe = đường dẫn tnkcli, Args thêm sau --mcp). Msg: mô tả tệp đã ghi / lỗi }
function McpClientInstall(I: Integer; const Exe: string; const Extra: array of string; out Msg: string): Boolean;
function McpClientUninstall(I: Integer; out Msg: string): Boolean;
{ gộp nhiều khối JSON đứng liền nhau thành một (sửa lỗi dán thêm khối) – trả '' nếu không gộp được }
function McpRepairJson(const Txt: string): string;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  StrUtils, fpjson, jsonparser, Process, tnk_i18n;

function HomeDir: string;
begin
  {$IFDEF WINDOWS}
  Result := GetEnvironmentVariable('USERPROFILE');
  {$ELSE}
  Result := GetEnvironmentVariable('HOME');
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(Result);
end;

{ %APPDATA% · ~/Library/Application Support · ~/.config }
function AppDataDir: string;
begin
  {$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('APPDATA'));
  {$ELSE}
  {$IFDEF DARWIN}
  Result := HomeDir + 'Library/Application Support/';
  {$ELSE}
  Result := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Result = '' then
    Result := HomeDir + '.config';
  Result := IncludeTrailingPathDelimiter(Result);
  {$ENDIF}
  {$ENDIF}
end;

function P(const S: string): string;
begin
  Result := StringReplace(S, '/', PathDelim, [rfReplaceAll]);
end;

function McpClientIndex(const Key: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(MCP_CLIENTS) do
    if SameText(MCP_CLIENTS[i].Key, Key) then
      Exit(i);
  Result := -1;
end;

procedure AddUnique(var A: TStringArray; const S: string);
var
  x: string;
begin
  for x in A do
    if SameText(x, S) then
      Exit;
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

{ thư mục con khớp mẫu (VD Packages\Claude_*) }
procedure GlobDirs(const Base, Mask, Tail: string; var A: TStringArray; MustExist: Boolean);
var
  sr: TSearchRec;
begin
  if not DirectoryExists(Base) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Base) + Mask, faDirectory, sr) = 0 then
  try
    repeat
      if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
        if not MustExist or FileExists(IncludeTrailingPathDelimiter(Base) + sr.Name + PathDelim + Tail) or
          DirectoryExists(ExtractFileDir(IncludeTrailingPathDelimiter(Base) + sr.Name + PathDelim + Tail)) then
          AddUnique(A, IncludeTrailingPathDelimiter(Base) + sr.Name + PathDelim + P(Tail));
    until FindNext(sr) <> 0;
  finally
    SysUtils.FindClose(sr);
  end;
end;

function FindOnPath(const Exe: string): string;
var
  dirs: TStringArray;
  d, e: string;
begin
  Result := '';
  dirs := GetEnvironmentVariable('PATH').Split([PathSeparator]);
  for d in dirs do
  begin
    if d = '' then
      Continue;
    e := IncludeTrailingPathDelimiter(d) + Exe;
    {$IFDEF WINDOWS}
    if FileExists(e + '.exe') then Exit(e + '.exe');
    if FileExists(e + '.cmd') then Exit(e + '.cmd');
    {$ELSE}
    if FileExists(e) then Exit(e);
    {$ENDIF}
  end;
  {$IFDEF WINDOWS}
  e := HomeDir + '.local\bin\claude.exe';
  if SameText(Exe, 'claude') and FileExists(e) then
    Exit(e);
  {$ELSE}
  e := HomeDir + '.local/bin/claude';
  if SameText(Exe, 'claude') and FileExists(e) then
    Exit(e);
  {$ENDIF}
end;

{ tệp cấu hình của app + app có trên máy không }
procedure Locate(I: Integer; out Files: TStringArray; out Installed: Boolean);
var
  la: string;
begin
  Files := nil;
  Installed := False;
  case MCP_CLIENTS[I].Key of
    'claude-desktop':
      begin
        {$IFDEF WINDOWS}
        la := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA'));
        // bản Microsoft Store (MSIX): app đọc bản ảo hoá trong Packages\Claude_*\LocalCache\Roaming\Claude
        GlobDirs(la + 'Packages', 'Claude_*', 'LocalCache/Roaming/Claude/claude_desktop_config.json', Files, False);
        GlobDirs(la + 'Claude-Data', '*', 'claude_desktop_config.json', Files, True);
        {$ENDIF}
        if DirectoryExists(AppDataDir + 'Claude') or (Length(Files) = 0) then
          AddUnique(Files, AppDataDir + 'Claude' + PathDelim + 'claude_desktop_config.json');
        Installed := DirectoryExists(AppDataDir + 'Claude') or (Length(Files) > 1)
          {$IFDEF WINDOWS} or FileExists(la + 'AnthropicClaude\claude.exe') or DirectoryExists(la + 'AnthropicClaude'){$ENDIF};
      end;
    'claude-code':
      begin
        AddUnique(Files, HomeDir + '.claude.json');
        Installed := FileExists(HomeDir + '.claude.json') or DirectoryExists(HomeDir + '.claude') or (FindOnPath('claude') <> '');
      end;
    'cursor':
      begin
        AddUnique(Files, HomeDir + P('.cursor/mcp.json'));
        Installed := DirectoryExists(HomeDir + '.cursor');
      end;
    'windsurf':
      begin
        AddUnique(Files, HomeDir + P('.codeium/windsurf/mcp_config.json'));
        Installed := DirectoryExists(HomeDir + P('.codeium/windsurf'));
      end;
    'antigravity':
      begin
        AddUnique(Files, HomeDir + P('.gemini/config/mcp_config.json'));
        if FileExists(HomeDir + P('.gemini/antigravity/mcp_config.json')) then
          AddUnique(Files, HomeDir + P('.gemini/antigravity/mcp_config.json'));   // bản cũ
        Installed := DirectoryExists(HomeDir + P('.gemini/antigravity')) or DirectoryExists(HomeDir + P('.gemini/config')) or
          DirectoryExists(HomeDir + P('.antigravity'));
      end;
    'gemini-cli':
      begin
        AddUnique(Files, HomeDir + P('.gemini/settings.json'));
        Installed := FileExists(HomeDir + P('.gemini/settings.json')) or (FindOnPath('gemini') <> '');
      end;
    'vscode':
      begin
        AddUnique(Files, AppDataDir + P('Code/User/mcp.json'));
        Installed := DirectoryExists(AppDataDir + P('Code/User'));
      end;
    'cline':
      begin
        AddUnique(Files, AppDataDir + P('Code/User/globalStorage/saoudrizwan.claude-dev/settings/cline_mcp_settings.json'));
        Installed := DirectoryExists(AppDataDir + P('Code/User/globalStorage/saoudrizwan.claude-dev'));
      end;
    'codex':
      begin
        AddUnique(Files, HomeDir + P('.codex/config.toml'));
        Installed := DirectoryExists(HomeDir + '.codex') or (FindOnPath('codex') <> '');
      end;
    'lmstudio':
      begin
        AddUnique(Files, HomeDir + P('.lmstudio/mcp.json'));
        Installed := DirectoryExists(HomeDir + '.lmstudio');
      end;
  end;
end;

function ReadText(const F: string): string;
var
  l: TStringList;
begin
  Result := '';
  if not FileExists(F) then
    Exit;
  l := TStringList.Create;
  try
    l.LoadFromFile(F);
    Result := l.Text;
  finally
    l.Free;
  end;
  if Copy(Result, 1, 3) = #$EF#$BB#$BF then
    Delete(Result, 1, 3);
end;

procedure WriteText(const F, S: string);
var
  fs: TFileStream;
begin
  ForceDirectories(ExtractFileDir(F));
  fs := TFileStream.Create(F, fmCreate);
  try
    if S <> '' then
      fs.WriteBuffer(S[1], Length(S));
  finally
    fs.Free;
  end;
end;

function Backup(const F: string): string;
begin
  Result := '';
  if not FileExists(F) then
    Exit;
  Result := F + '.bak-tnk-' + FormatDateTime('yyyymmdd-hhnnss', Now);
  WriteText(Result, ReadText(F));
end;

{ ---------- JSON: đọc (kể cả tệp có nhiều khối), ghi (giữ số thực đúng dạng) ---------- }

function McpRepairJson(const Txt: string): string;
var
  i, depth, start: Integer;
  inStr, esc: Boolean;
  parts: TStringList;
  merged, o: TJSONObject;
  d: TJSONData;
  k, j: Integer;
begin
  Result := '';
  parts := TStringList.Create;
  try
    depth := 0;
    inStr := False;
    esc := False;
    start := 0;
    for i := 1 to Length(Txt) do
    begin
      if inStr then
      begin
        if esc then
          esc := False
        else if Txt[i] = '\' then
          esc := True
        else if Txt[i] = '"' then
          inStr := False;
        Continue;
      end;
      case Txt[i] of
        '"': inStr := True;
        '{':
          begin
            if depth = 0 then
              start := i;
            Inc(depth);
          end;
        '}':
          begin
            Dec(depth);
            if depth = 0 then
              parts.Add(Copy(Txt, start, i - start + 1))
            else if depth < 0 then
              Exit;
          end;
      end;
    end;
    if (depth <> 0) or (parts.Count < 2) then
      Exit;
    merged := TJSONObject.Create;
    try
      for k := 0 to parts.Count - 1 do
      begin
        try
          d := GetJSON(parts[k], False);
        except
          Exit;
        end;
        if not (d is TJSONObject) then
        begin
          d.Free;
          Exit;
        end;
        o := TJSONObject(d);
        for j := 0 to o.Count - 1 do
        begin
          if merged.IndexOfName(o.Names[j]) >= 0 then
            merged.Delete(o.Names[j]);
          merged.Add(o.Names[j], o.Items[j].Clone);
        end;
        o.Free;
      end;
      Result := merged.AsJSON;
    finally
      merged.Free;
    end;
  finally
    parts.Free;
  end;
end;

function NumText(D: TJSONData): string;
var
  fs: TFormatSettings;
begin
  if D is TJSONFloatNumber then
  begin
    fs := DefaultFormatSettings;
    fs.DecimalSeparator := '.';
    Result := FloatToStrF(D.AsFloat, ffGeneral, 15, 0, fs);
    if (Pos('.', Result) = 0) and (Pos('E', Result) = 0) then
      Result := Result + '.0';
  end
  else
    Result := D.AsString;
end;

procedure Dump(D: TJSONData; Ind: Integer; SB: TStringBuilder);
var
  i: Integer;
  pad, pad2: string;
begin
  pad := StringOfChar(' ', Ind);
  pad2 := StringOfChar(' ', Ind + 2);
  case D.JSONType of
    jtObject:
      begin
        if D.Count = 0 then
        begin
          SB.Append('{}');
          Exit;
        end;
        SB.Append('{' + LineEnding);
        for i := 0 to D.Count - 1 do
        begin
          SB.Append(pad2 + '"' + StringToJSONString(TJSONObject(D).Names[i], False) + '": ');
          Dump(D.Items[i], Ind + 2, SB);
          if i < D.Count - 1 then
            SB.Append(',');
          SB.Append(LineEnding);
        end;
        SB.Append(pad + '}');
      end;
    jtArray:
      begin
        if D.Count = 0 then
        begin
          SB.Append('[]');
          Exit;
        end;
        SB.Append('[' + LineEnding);
        for i := 0 to D.Count - 1 do
        begin
          SB.Append(pad2);
          Dump(D.Items[i], Ind + 2, SB);
          if i < D.Count - 1 then
            SB.Append(',');
          SB.Append(LineEnding);
        end;
        SB.Append(pad + ']');
      end;
    jtString: SB.Append('"' + StringToJSONString(D.AsString, False) + '"');
    jtNumber: SB.Append(NumText(D));
    jtBoolean: SB.Append(IfThen(D.AsBoolean, 'true', 'false'));
  else
    SB.Append('null');
  end;
end;

function JsonText(D: TJSONData): string;
var
  sb: TStringBuilder;
begin
  sb := TStringBuilder.Create;
  try
    Dump(D, 0, sb);
    sb.Append(LineEnding);
    Result := sb.ToString;
  finally
    sb.Free;
  end;
end;

{ đọc tệp JSON thành object; tệp trống / chưa có = {}; Repaired = đã gộp nhiều khối }
function LoadObj(const F: string; out Obj: TJSONObject; out Repaired: Boolean; out Err: string): Boolean;
var
  t, fixed: string;
  d: TJSONData;
begin
  Obj := nil;
  Repaired := False;
  Err := '';
  t := Trim(ReadText(F));
  if t = '' then
  begin
    Obj := TJSONObject.Create;
    Exit(True);
  end;
  // nhiều khối { } đứng liền nhau: fpjson chỉ đọc khối đầu và bỏ qua phần sau – phải gộp trước
  fixed := McpRepairJson(t);
  if fixed <> '' then
  begin
    t := fixed;
    Repaired := True;
  end;
  try
    d := GetJSON(t, False);
  except
    on E: Exception do
    begin
      Err := Format(_('%s đang lỗi cú pháp JSON (%s) – sửa hoặc xoá tệp rồi thử lại'), [F, E.Message]);
      Exit(False);
    end;
  end;
  if not (d is TJSONObject) then
  begin
    d.Free;
    Err := Format(_('%s không phải object JSON'), [F]);
    Exit(False);
  end;
  Obj := TJSONObject(d);
  Result := True;
end;

function ServerObj(const Exe: string; const Extra: array of string; VsCode: Boolean): TJSONObject;
var
  a: TJSONArray;
  s: string;
begin
  Result := TJSONObject.Create;
  if VsCode then
    Result.Add('type', 'stdio');
  Result.Add('command', Exe);
  a := TJSONArray.Create;
  a.Add('--mcp');
  for s in Extra do
    a.Add(s);
  Result.Add('args', a);
end;

function SetJson(const F, Exe: string; const Extra: array of string; VsCode, Remove: Boolean; out Msg: string): Boolean;
var
  o, srv: TJSONObject;
  rep: Boolean;
  key, err: string;
begin
  Result := False;
  if Remove and not FileExists(F) then
  begin
    Msg := '';
    Exit(True);
  end;
  if not LoadObj(F, o, rep, err) then
  begin
    Msg := err;
    Exit;
  end;
  try
    key := IfThen(VsCode, 'servers', 'mcpServers');
    if (o.IndexOfName(key) >= 0) and not (o.Elements[key] is TJSONObject) then
      o.Delete(key);
    if o.IndexOfName(key) < 0 then
    begin
      if Remove then
      begin
        Msg := '';
        Exit(True);
      end;
      o.Add(key, TJSONObject.Create);
    end;
    srv := TJSONObject(o.Elements[key]);
    // dán nhầm vào trong "preferences" (hay mục con khác) – app chỉ đọc mcpServers ở gốc: bỏ bản đặt sai chỗ
    for key in ['preferences'] do
      if (o.IndexOfName(key) >= 0) and (o.Elements[key] is TJSONObject) and
        (TJSONObject(o.Elements[key]).IndexOfName('mcpServers') >= 0) then
        TJSONObject(o.Elements[key]).Delete('mcpServers');
    if srv.IndexOfName(MCP_SERVER_NAME) >= 0 then
      srv.Delete(MCP_SERVER_NAME);
    if not Remove then
      srv.Add(MCP_SERVER_NAME, ServerObj(Exe, Extra, VsCode));
    Backup(F);
    try
      WriteText(F, JsonText(o));
    except
      on E: Exception do
      begin
        Msg := F + ': ' + E.Message;
        Exit;
      end;
    end;
    Msg := F + IfThen(rep, ' ' + _('(đã sửa lỗi tệp có hai khối { })'), '');
    Result := True;
  finally
    o.Free;
  end;
end;

{ Codex: ~/.codex/config.toml – mục [mcp_servers.tnetkit] }
function SetToml(const F, Exe: string; const Extra: array of string; Remove: Boolean; out Msg: string): Boolean;
var
  l: TStringList;
  i, a, b: Integer;
  args, s: string;
begin
  l := TStringList.Create;
  try
    if FileExists(F) then
      l.Text := ReadText(F);
    a := -1;
    for i := 0 to l.Count - 1 do
      if Trim(l[i]) = '[mcp_servers.' + MCP_SERVER_NAME + ']' then
      begin
        a := i;
        Break;
      end;
    if a >= 0 then
    begin
      b := a + 1;
      while (b < l.Count) and not ((Trim(l[b]) <> '') and (Trim(l[b])[1] = '[')) do
        Inc(b);
      while b > a do
      begin
        l.Delete(a);
        Dec(b);
      end;
    end
    else if Remove then
    begin
      Msg := '';
      Exit(True);
    end;
    if not Remove then
    begin
      args := '"--mcp"';
      for s in Extra do
        args := args + ', ''' + s + '''';
      if (l.Count > 0) and (Trim(l[l.Count - 1]) <> '') then
        l.Add('');
      l.Add('[mcp_servers.' + MCP_SERVER_NAME + ']');
      l.Add('command = ''' + Exe + '''');     // chuỗi TOML nguyên văn: không cần thoát dấu \
      l.Add('args = [' + args + ']');
    end;
    Backup(F);
    WriteText(F, l.Text);
    Msg := F;
    Result := True;
  finally
    l.Free;
  end;
end;

{ Claude Code: ưu tiên lệnh claude mcp add --scope user (an toàn hơn sửa ~/.claude.json khi Claude Code đang chạy) }
function SetClaudeCode(const F, Exe: string; const Extra: array of string; Remove: Boolean; out Msg: string): Boolean;
var
  cli, outs: string;
  code, i: Integer;
  args: array of string;
begin
  cli := FindOnPath('claude');
  if cli <> '' then
  begin
    try
      RunCommandInDir(GetCurrentDir, cli, ['mcp', 'remove', '--scope', 'user', MCP_SERVER_NAME], outs, code, [poNoConsole]);
      if Remove then
      begin
        Msg := 'claude mcp remove --scope user ' + MCP_SERVER_NAME;
        Exit(True);
      end;
      SetLength(args, 7 + Length(Extra));
      args[0] := 'mcp';
      args[1] := 'add';
      args[2] := '--scope';
      args[3] := 'user';
      args[4] := MCP_SERVER_NAME;
      args[5] := '--';
      args[6] := Exe;
      SetLength(args, 8 + Length(Extra));
      args[7] := '--mcp';
      for i := 0 to High(Extra) do
        args[8 + i] := Extra[i];
      RunCommandInDir(GetCurrentDir, cli, args, outs, code, [poNoConsole]);
      if code = 0 then
      begin
        Msg := 'claude mcp add --scope user ' + MCP_SERVER_NAME;
        Exit(True);
      end;
    except
      on E: Exception do
        outs := E.Message;
    end;
  end;
  // không có lệnh claude (hoặc lỗi): ghi thẳng mcpServers ở gốc ~/.claude.json (máy chủ cấp người dùng)
  Result := SetJson(F, Exe, Extra, False, Remove, Msg);
end;

function McpClientState(I: Integer): TMcpClientState;
var
  f, t, key, err: string;
  o: TJSONObject;
  rep: Boolean;
begin
  Result := Default(TMcpClientState);
  if (I < 0) or (I > High(MCP_CLIENTS)) then
    Exit;
  Locate(I, Result.Files, Result.Installed);
  for f in Result.Files do
  begin
    if not FileExists(f) then
      Continue;
    if MCP_CLIENTS[I].Fmt = mfCodexToml then
    begin
      t := ReadText(f);
      if Pos('[mcp_servers.' + MCP_SERVER_NAME + ']', t) > 0 then
        Result.Configured := True;
      Continue;
    end;
    if not LoadObj(f, o, rep, err) then
    begin
      Result.Broken := True;
      Continue;
    end;
    try
      if rep then
        Result.Broken := True;
      key := IfThen(MCP_CLIENTS[I].Fmt = mfVsCode, 'servers', 'mcpServers');
      if (o.IndexOfName(key) >= 0) and (o.Elements[key] is TJSONObject) and
        (TJSONObject(o.Elements[key]).IndexOfName(MCP_SERVER_NAME) >= 0) then
      begin
        if not rep then
          Result.Configured := True;
      end
      else if Pos('"' + MCP_SERVER_NAME + '"', ReadText(f)) > 0 then
        Result.Broken := True;    // có tnetkit nhưng đặt sai chỗ (VD trong "preferences")
    finally
      o.Free;
    end;
  end;
  if Result.Configured or Result.Broken then
    Result.Installed := True;
end;

function Apply(I: Integer; const Exe: string; const Extra: array of string; Remove: Boolean; out Msg: string): Boolean;
var
  st: TMcpClientState;
  f, m: string;
  ok: Boolean;
begin
  Result := False;
  Msg := '';
  if (I < 0) or (I > High(MCP_CLIENTS)) then
    Exit;
  st := McpClientState(I);
  Result := True;
  for f in st.Files do
  begin
    case MCP_CLIENTS[I].Fmt of
      mfVsCode: ok := SetJson(f, Exe, Extra, True, Remove, m);
      mfCodexToml: ok := SetToml(f, Exe, Extra, Remove, m);
      mfClaudeCode: ok := SetClaudeCode(f, Exe, Extra, Remove, m);
    else
      ok := SetJson(f, Exe, Extra, False, Remove, m);
    end;
    Result := Result and ok;
    if m <> '' then
      Msg := Msg + IfThen(Msg <> '', LineEnding) + IfThen(ok, '✓ ', '✗ ') + m;
  end;
end;

function McpClientInstall(I: Integer; const Exe: string; const Extra: array of string; out Msg: string): Boolean;
begin
  Result := Apply(I, Exe, Extra, False, Msg);
end;

function McpClientUninstall(I: Integer; out Msg: string): Boolean;
begin
  Result := Apply(I, '', [], True, Msg);
end;

end.
