{ tNetKit – dòng lệnh & MCP cho nhật ký thiết bị (syslog / SNMP trap):
  --logserver (chạy bộ nhận, in sự kiện), --logs (đọc nhật ký đã lưu), --send-syslog / --send-trap (gửi thử để kiểm tra
  cấu hình thiết bị / tường lửa). MCP: device_logs (chỉ đọc). Không phụ thuộc LCL. }
unit tnk_logcli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function LogCliMode: Boolean;
function RunLogCli: Integer;
procedure LogHelp;
{ bộ lọc từ tham số dòng lệnh; nhật ký đã lưu dạng chữ (dùng chung CLI / MCP) }
function LogsText(const Text, Src: string; MinLevel, Days, Max: Integer): string;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_mcp, tnk_logrecv;

var
  Stop: Boolean = False;

{$IFDEF UNIX}
procedure OnSig(Sig: cint); cdecl;
begin
  Stop := True;
end;
{$ENDIF}

function HasOpt(const Name: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to ArgCount do
    if SameText(Arg(i), Name) then
      Exit(True);
  Result := False;
end;

function OptVal(const Name: string; const Def: string = ''): string;
var
  i: Integer;
begin
  for i := 1 to ArgCount - 1 do
    if SameText(Arg(i), Name) then
      Exit(Arg(i + 1));
  Result := Def;
end;

function LogCliMode: Boolean;
begin
  Result := HasOpt('--logserver') or HasOpt('--logs') or HasOpt('--send-syslog') or HasOpt('--send-trap');  {noi18n}
end;

procedure LogHelp;
begin
  WriteLn;
  WriteLn(_('Nhật ký thiết bị (syslog / SNMP trap):'));
  WriteLn('  --logserver [--syslog-port n] [--trap-port n] [--bind ip] [--no-tcp]  ' + _('nhận syslog & trap, in sự kiện; Ctrl+C dừng'));  {noi18n}
  WriteLn('  --logs [n] [--grep chữ] [--src ip] [--level 1|2] [--days 7] [--json]  ' + _('đọc nhật ký đã nhận'));  {noi18n}
  WriteLn('  --send-syslog <máy[:cổng]> [--tcp] [--msg chữ]                       ' + _('gửi một dòng syslog thử'));  {noi18n}
  WriteLn('  --send-trap <máy[:cổng]> [--community c] [--msg chữ]                 ' + _('gửi một SNMP trap v2c thử'));  {noi18n}
end;

function LogsText(const Text, Src: string; MinLevel, Days, Max: Integer): string;
var
  f: TLogFilter;
  ev: TLogEventArray;
  i: Integer;
  sl: TStringList;
begin
  f := DefaultFilter;
  f.Text := Text;
  f.Src := Src;
  f.MinLevel := MinLevel;
  f.Days := Days;
  f.Max := Max;
  ev := ReadLogs(f);
  sl := TStringList.Create;
  try
    if Length(ev) = 0 then
      sl.Add(_('Chưa có nhật ký thiết bị phù hợp.'))
    else
      for i := High(ev) downto 0 do
        sl.Add(EventLine(ev[i]) + IfThen(ev[i].DevName <> '', '  (' + ev[i].DevName + ')', ''));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function HostPort(const Spec: string; DefPort: Integer; out Ip: TIPv4; out Port: Word): Boolean;
var
  h: string;
  p: Integer;
begin
  h := Spec;
  Port := DefPort;
  p := RPos(':', h);
  if p > 0 then
  begin
    Port := StrToIntDef(Copy(h, p + 1, 5), DefPort);
    h := Copy(h, 1, p - 1);
  end;
  Result := ResolveHost(h, Ip);
end;

function CmdLogServer: Integer;
var
  srv: TLogServer;
  ev: TLogEventArray;
  last: Int64;
  i: Integer;
  st: TLogStats;
  bind: string;
begin
  {$IFDEF UNIX}
  FpSignal(SIGINT, @OnSig);
  FpSignal(SIGTERM, @OnSig);
  {$ENDIF}
  { tham số chỉ dùng cho lần chạy này – không ghi vào cài đặt }
  Store.Settings.LogSyslogPort := StrToIntDef(OptVal('--syslog-port'), Store.Settings.LogSyslogPort);
  Store.Settings.LogTrapPort := StrToIntDef(OptVal('--trap-port'), Store.Settings.LogTrapPort);
  bind := OptVal('--bind', Store.Settings.LogBind);
  Store.Settings.LogBind := bind;
  if HasOpt('--no-tcp') then
    Store.Settings.LogTcpOn := False;
  Store.Settings.LogSyslogOn := True;
  Store.Settings.LogTrapOn := True;
  srv := TLogServer.Create(Store.Settings);
  try
    if srv.ListenText = '' then
    begin
      WriteLn(_('Không mở được cổng nào:'));
      WriteLn(srv.ErrorText);
      Exit(1);
    end;
    AuditLog('log-server', srv.ListenText + ' (cli)');   {noi18n}
    WriteLn(_('Đang nhận nhật ký thiết bị: ') + srv.ListenText + IfThen(bind <> '0.0.0.0', ' @' + bind, '') + '. ' +
      _('Ctrl+C để dừng.'));
    if srv.ErrorText <> '' then
      WriteLn(srv.ErrorText);
    WriteLn(_('Nguồn được phép: ') + IfThen(Trim(Store.Settings.LogAllow) = '', _('mọi IP nội bộ'),
      Store.Settings.LogAllow) + ' · ' + _('lưu tại ') + LogDir);
    last := 0;
    while not Stop do
    begin
      Sleep(300);
      ev := srv.Snapshot(last, 0);
      for i := 0 to High(ev) do
      begin
        WriteLn(EventLine(ev[i]));
        last := ev[i].Id;
      end;
      Flush(Output);
    end;
    st := srv.Stats;
    WriteLn(Format(_('Đã nhận: %d syslog · %d trap · bỏ (nguồn không được phép): %d · lỗi / từ chối: %d'),
      [st.Syslog, st.Traps, st.Dropped, st.Bad]));
    AuditLog('log-server', 'stop (cli)');   {noi18n}
  finally
    srv.Free;
  end;
  Result := 0;
end;

function CmdLogs: Integer;
var
  f: TLogFilter;
  ev: TLogEventArray;
  i, n: Integer;
  a: TJSONArray;
  d: TJSONData;
begin
  n := 50;
  for i := 1 to ArgCount - 1 do
    if SameText(Arg(i), '--logs') then
      n := StrToIntDef(Arg(i + 1), 50);
  f := DefaultFilter;
  f.Text := OptVal('--grep');
  f.Src := OptVal('--src');
  f.MinLevel := EnsureRange(StrToIntDef(OptVal('--level'), 0), 0, 2);
  f.Days := Max(1, StrToIntDef(OptVal('--days'), 7));
  f.Max := Max(1, n);
  ev := ReadLogs(f);
  if HasOpt('--json') then
  begin
    a := TJSONArray.Create;
    try
      for i := High(ev) downto 0 do
      begin
        d := GetJSON(EventToJson(ev[i]));
        a.Add(d);
      end;
      WriteLn(a.FormatJSON);
    finally
      a.Free;
    end;
  end
  else
    Write(LogsText(f.Text, f.Src, f.MinLevel, f.Days, f.Max));
  Result := 0;
end;

function CmdSend(Trap: Boolean): Integer;
var
  spec, err, blocked, msg: string;
  ip: TIPv4;
  port: Word;
  ok: Boolean;
begin
  if Trap then
    spec := OptVal('--send-trap')
  else
    spec := OptVal('--send-syslog');
  if (spec = '') or (spec[1] = '-') or not HostPort(spec, IfThen(Trap, 162, 514), ip, port) then
  begin
    WriteLn(_('Không tìm thấy máy: ') + spec);
    Exit(2);
  end;
  if not CheckScope(IpToStr(ip), Store.Settings, blocked) then
  begin
    WriteLn(_('Ngoài phạm vi được phép: ') + blocked);
    Exit(3);
  end;
  msg := OptVal('--msg', _('Tin thử từ tNetKit'));
  AuditLog(IfThen(Trap, 'send-trap', 'send-syslog'), IpToStr(ip) + ':' + IntToStr(port) + ' (cli)');   {noi18n}
  if Trap then
    ok := SendTestTrap(ip, port, OptVal('--community', 'public'), msg, err)   {noi18n}
  else
    ok := SendTestSyslog(ip, port, HasOpt('--tcp'), msg, err);
  if ok then
  begin
    WriteLn(Format(_('Đã gửi tới %s:%d. Kiểm tra bên nhận có thấy không.'), [IpToStr(ip), port]));
    Result := 0;
  end
  else
  begin
    WriteLn(_('Lỗi: ') + err);
    Result := 1;
  end;
end;

function RunLogCli: Integer;
begin
  if HasOpt('--logserver') then
    Result := CmdLogServer
  else if HasOpt('--logs') then
    Result := CmdLogs
  else if HasOpt('--send-trap') then
    Result := CmdSend(True)
  else
    Result := CmdSend(False);
end;

{ ---------- MCP ---------- }

function TDeviceLogs(Args: TJSONObject; out IsError: Boolean): string;
begin
  IsError := False;
  Result := LogsText(ArgStr(Args, 'text'), ArgStr(Args, 'source_ip'), EnsureRange(ArgInt(Args, 'min_level', 0), 0, 2),
    EnsureRange(ArgInt(Args, 'days', 2), 1, 90), EnsureRange(ArgInt(Args, 'max', 200), 1, 2000));
end;

initialization
  McpRegister('device_logs', 'Device logs (syslog / SNMP trap)',
    'Nhật ký thiết bị mạng mà tNetKit đã nhận (syslog, SNMP trap), mới nhất sau cùng, kèm quy tắc khớp (linkdown, restart, authfail, loop, hardware, dhcp, vpn…) và mức (0 thông tin · 1 chú ý · 2 nghiêm trọng). Lọc theo chữ, IP nguồn, mức, số ngày. Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{"text":{"type":"string"},"source_ip":{"type":"string"},"min_level":{"type":"integer","default":0},"days":{"type":"integer","default":2},"max":{"type":"integer","default":200}}}',  {noi18n}
    True, @TDeviceLogs);

end.
