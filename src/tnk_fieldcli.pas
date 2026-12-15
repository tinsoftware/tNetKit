{ tNetKit – dòng lệnh & MCP cho bộ công cụ hiện trường: chất lượng đường truyền (--line-quality), switch & cổng
  (--switch-ports), địa chỉ IP (--ip-plan), Wi-Fi (--wifi), in nhãn (--labels), hồ sơ mạng bàn giao (--handover).
  Không phụ thuộc LCL. }
unit tnk_fieldcli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function FieldCliMode: Boolean;
function RunFieldCli: Integer;
procedure FieldHelp;

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_mcp, tnk_report, tnk_pro, tnk_linequal;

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

type
  TOut = class
    procedure Say(const S: string);
  end;

procedure TOut.Say(const S: string);
begin
  WriteLn(S);
end;

var
  GOut: TOut;

function FieldCliMode: Boolean;
begin
  Result := HasOpt('--line-quality');  {noi18n}
end;

procedure FieldHelp;
begin
  WriteLn;
  WriteLn(_('Bộ công cụ hiện trường:'));
  WriteLn('  --line-quality [--duration 60] [--interval 1]     ' + _('chất lượng đường truyền 3 chặng: mạng nội bộ · nhà mạng · Internet'));  {noi18n}
  WriteLn('      [--lan <ip>] [--isp <ip>] [--internet <ip[:cổng]>] [--label <ghi chú>] [--json] [--report <file.html>] [--clean]');  {noi18n}
  WriteLn('                                                    ' + Format(_('đo trên %d phút / liên tục (--duration 0) là PRO'), [LQ_FREE_SEC div 60]));  {noi18n}
end;

{ ---------------------------------------------------------------- chất lượng đường truyền }

function CmdLineQuality: Integer;
var
  q: TLineQual;
  dur, iv: Integer;
  t: TLqTarget;
  f: string;
  sg: TLqSeg;
const
  OPTS: array[TLqSeg] of string = ('--lan', '--isp', '--internet');  {noi18n}
begin
  dur := StrToIntDef(OptVal('--duration', '60'), 60);  {noi18n}
  iv := Max(1, StrToIntDef(OptVal('--interval', '1'), 1));  {noi18n}
  if not LqDurationAllowed(dur) then
  begin
    WriteLn(ProLockedMsg(pfLineLong));
    Exit(4);
  end;
  if dur <= 0 then
    dur := MaxInt div 1000;
  q := TLineQual.Create;
  try
    q.IntervalMs := iv * 1000;
    q.Label_ := OptVal('--label');  {noi18n}
    for sg := Low(TLqSeg) to High(TLqSeg) do
      if OptVal(OPTS[sg]) <> '' then
      begin
        if not ParseLqTarget(OptVal(OPTS[sg]), t) then
        begin
          WriteLn(Format(_('Không hiểu đích: %s'), [OptVal(OPTS[sg])]));
          Exit(1);
        end;
        t.Note := _('nhập tay');
        q.Targets[sg] := t;
      end;
    AuditLog('line-quality', Format('%ds', [dur]));  {noi18n}
    if not RunLineQualSync(q, dur, @GOut.Say, nil) then
    begin
      WriteLn(_('Không tìm thấy đích nào để đo (không có gateway, không ra Internet).'));
      Exit(1);
    end;
    if HasOpt('--json') then
      WriteLn(q.ToJson)
    else
    begin
      WriteLn;
      Write(q.ToText);
    end;
    f := OptVal('--report');  {noi18n}
    if f <> '' then
    begin
      WriteText(f, ReportHtml(q.ReportDoc(HasOpt('--clean'))));  {noi18n}
      WriteLn(_('Đã ghi báo cáo: ') + f);
    end;
    ForceDirectories(LineQualDir);
    WriteText(IncludeTrailingPathDelimiter(LineQualDir) + 'lq-' + FormatDateTime('yyyymmdd"-"hhnnss', q.Started) + '.json', q.ToJson);  {noi18n}
    Result := 0;
  finally
    q.Free;
  end;
end;

function RunFieldCli: Integer;
begin
  Result := 0;
  if HasOpt('--line-quality') then  {noi18n}
    Result := CmdLineQuality;
end;

{ ---------------------------------------------------------------- MCP }

function TLineQualTool(Args: TJSONObject; out IsError: Boolean): string;
var
  q: TLineQual;
  sec: Integer;
  t: TLqTarget;
begin
  IsError := False;
  sec := EnsureRange(ArgInt(Args, 'seconds', 20), 5, 120);  {noi18n}
  q := TLineQual.Create;
  try
    if ArgStr(Args, 'internet') <> '' then  {noi18n}
      if ParseLqTarget(ArgStr(Args, 'internet'), t) then  {noi18n}
        q.Targets[lsNet] := t;
    AuditLog('line-quality', Format('mcp %ds', [sec]));  {noi18n}
    if not RunLineQualSync(q, sec, nil, nil) then
    begin
      IsError := True;
      Exit(_('Không tìm thấy đích nào để đo (không có gateway, không ra Internet).'));
    end;
    Result := q.ToText;
  finally
    q.Free;
  end;
end;

initialization
  GOut := TOut.Create;
  McpRegister('line_quality', 'Connection quality',
    'Đo chất lượng đường truyền 3 chặng cùng lúc: mạng nội bộ (tới router) · đường truy nhập nhà mạng (hop đầu của nhà mạng) · Internet (1.1.1.1 hoặc internet=<ip>): độ trễ, jitter (RFC 3550), mất gói, khoanh vùng lỗi theo thời gian + khuyến nghị. seconds 5–120 (mặc định 20). Chỉ ping / bắt tay TCP.',  {noi18n}
    '{"type":"object","properties":{"seconds":{"type":"integer","default":20,"minimum":5,"maximum":120},"internet":{"type":"string","description":"đích Internet, VD 8.8.8.8"}}}', True, @TLineQualTool);  {noi18n}

finalization
  GOut.Free;

end.
