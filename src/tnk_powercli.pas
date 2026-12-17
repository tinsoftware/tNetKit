{ tNetKit – dòng lệnh & MCP cho Máy này › Nguồn & đánh thức (tnk_power): --power, --power-plans, --power-add, --power-remove,
  --power-sleep (tác vụ hẹn giờ gọi), --power-woke (tác vụ đánh thức gọi), --wake-log, lịch Wake-on-LAN --wol-schedule*.
  Không phụ thuộc LCL. }
unit tnk_powercli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function PowerCliMode: Boolean;
function RunPowerCli: Integer;
procedure PowerHelp;

implementation

uses
  StrUtils, Math, DateUtils, fpjson, tnk_sys, tnk_i18n, tnk_model, tnk_mcp, tnk_pro, tnk_power, tnk_net, tnk_oui;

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

function PowerCliMode: Boolean;
begin
  Result := HasOpt('--power') or HasOpt('--power-plans') or HasOpt('--power-add') or HasOpt('--power-remove') or  {noi18n}
    HasOpt('--power-sleep') or HasOpt('--power-woke') or HasOpt('--wake-log') or HasOpt('--wol-schedule') or  {noi18n}
    HasOpt('--wol-schedule-add') or HasOpt('--wol-schedule-remove') or HasOpt('--wol-run-due');  {noi18n}
end;

procedure PowerHelp;
begin
  WriteLn;
  WriteLn(_('Nguồn & đánh thức (máy này):'));
  WriteLn('  --power [--json]                                 ' + _('điều kiện hẹn giờ đánh thức, lần dậy gần đây, thiết bị đánh thức máy'));  {noi18n}
  WriteLn('  --power-plans                                    ' + _('các hẹn giờ ngủ / dậy đã đặt'));  {noi18n}
  WriteLn('  --power-add --wake HH:MM [--sleep HH:MM] [--days daily|weekdays|mon,tue…|once] [--date yyyy-mm-dd]');  {noi18n}
  WriteLn('              [--mode hibernate|sleep] [--open] [--name <tên>]   ' + _('hẹn giờ (Windows; lặp lại = PRO)'));  {noi18n}
  WriteLn('  --power-remove <id>                              ' + _('xoá hẹn giờ'));  {noi18n}
  WriteLn('  --power-sleep hibernate|sleep                    ' + _('ngủ đông / ngủ ngay (tác vụ hẹn giờ gọi)'));  {noi18n}
  WriteLn('  --wake-log                                       ' + _('nhật ký ngủ / dậy của tNetKit'));  {noi18n}
  WriteLn('  --wol-schedule | --wol-schedule-add <tên> <MAC> HH:MM [--days …] [--bcast <ip>] | --wol-schedule-remove <id>');  {noi18n}
  WriteLn('                                                   ' + _('lịch Wake-on-LAN gửi tới máy khác (chạy khi app / --agent đang chạy; PRO)'));  {noi18n}
end;

function PowerNow: TPowerInfo;
begin
  if EnvUtf8('TNK_DEMO') = '1' then  {noi18n}
    Result := DemoPowerInfo
  else
    Result := ReadPowerInfo(True);
end;

function PlansText(const A: TPowerPlanArray): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
    Result := Result + Format('%-4s %-24s %s%s', [A[i].Id, A[i].Name, PlanText(A[i]),  {noi18n}
      IfThen(A[i].Enabled, '', ' · ' + _('đang tắt'))]) + LineEnding;
  if Result = '' then
    Result := _('Chưa có hẹn giờ nào.') + LineEnding;
end;

function CmdPowerAdd: Integer;
var
  a: TPowerPlanArray;
  p: TPowerPlan;
  err: string;
begin
  p := Default(TPowerPlan);
  p.WakeAt := OptVal('--wake');  {noi18n}
  p.SleepAt := OptVal('--sleep');  {noi18n}
  if not ValidHM(p.WakeAt) or ((p.SleepAt <> '') and not ValidHM(p.SleepAt)) then
  begin
    WriteLn(_('Giờ phải dạng HH:MM (VD 07:30).'));
    Exit(2);
  end;
  if not ParseDays(OptVal('--days'), p.Days) then  {noi18n}
  begin
    WriteLn(_('--days: daily · weekdays · once · hoặc mon,tue,wed,thu,fri,sat,sun'));
    Exit(2);
  end;
  if (p.Days <> 0) and not ProAllowed(pfPowerSched) then
  begin
    WriteLn(ProLockedMsg(pfPowerSched));
    Exit(4);
  end;
  p.Date := OptVal('--date');  {noi18n}
  if (p.Days = 0) and (p.Date = '') then
  begin
    // một lần: hôm nay nếu giờ dậy còn ở phía trước, không thì ngày mai
    if Frac(Now) < Frac(StrToTime(p.WakeAt + ':00')) then
      p.Date := FormatDateTime('yyyy-mm-dd', Date)  {noi18n}
    else
      p.Date := FormatDateTime('yyyy-mm-dd', Date + 1);  {noi18n}
  end;
  if SameText(OptVal('--mode'), 'sleep') then  {noi18n}
    p.Mode := pmSleep
  else
    p.Mode := pmHibernate;
  p.OpenApp := HasOpt('--open');  {noi18n}
  p.Enabled := True;
  a := LoadPlans;
  p.Id := NewPlanId(a);
  p.Name := OptVal('--name', p.Id);  {noi18n}
  if not ApplyPlan(p, err) then
  begin
    WriteLn(_('Không đặt được hẹn giờ: ') + err);
    Exit(1);
  end;
  SetLength(a, Length(a) + 1);
  a[High(a)] := p;
  SavePlans(a);
  AuditLog('power-plan', p.Id + ' ' + PlanText(p));  {noi18n}
  WriteLn(_('Đã đặt hẹn giờ: ') + p.Id + ' · ' + PlanText(p));
  Result := 0;
end;

function CmdPowerRemove: Integer;
var
  a: TPowerPlanArray;
  i, k: Integer;
  id, err: string;
begin
  id := OptVal('--power-remove');  {noi18n}
  a := LoadPlans;
  k := -1;
  for i := 0 to High(a) do
    if a[i].Id = id then
      k := i;
  if k < 0 then
  begin
    WriteLn(_('Không có hẹn giờ ') + id);
    Exit(1);
  end;
  RemovePlanTasks(id, err);
  Delete(a, k, 1);
  SavePlans(a);
  AuditLog('power-plan-remove', id);  {noi18n}
  WriteLn(_('Đã xoá hẹn giờ ') + id);
  Result := 0;
end;

{ tác vụ đánh thức gọi: ghi nhật ký, một lần thì tắt hẹn giờ, mở tNetKit nếu chọn }
function CmdPowerWoke: Integer;
var
  a: TPowerPlanArray;
  i: Integer;
  id, gui, err: string;
begin
  id := OptVal('--power-woke');  {noi18n}
  PowerLog('woke', id, '');  {noi18n}
  a := LoadPlans;
  for i := 0 to High(a) do
    if a[i].Id = id then
    begin
      if a[i].Days = 0 then
      begin
        a[i].Enabled := False;
        RemovePlanTasks(id, err);
        SavePlans(a);
      end;
      if a[i].OpenApp then
      begin
        gui := ExeDir + ExeName('tNetKit');
        if FileExists(gui) then
          ExecuteProcess(gui, '', []);
      end;
    end;
  Result := 0;
end;

function CmdWolAdd: Integer;
var
  a: TWolJobArray;
  j: TWolJob;
  i, n: Integer;
  used: Boolean;
begin
  if not ProAllowed(pfPowerSched) then
  begin
    WriteLn(ProLockedMsg(pfPowerSched));
    Exit(4);
  end;
  j := Default(TWolJob);
  for i := 1 to ArgCount - 3 do
    if SameText(Arg(i), '--wol-schedule-add') then  {noi18n}
    begin
      j.Name := Arg(i + 1);
      j.Mac := NormMac(Arg(i + 2));
      j.At := Arg(i + 3);
    end;
  if (j.Mac = '') or not ValidHM(j.At) then
  begin
    WriteLn(_('Dùng: --wol-schedule-add <tên> <MAC> HH:MM [--days …] [--bcast <ip>]'));
    Exit(2);
  end;
  if not ParseDays(OptVal('--days', 'daily'), j.Days) then  {noi18n}
    Exit(2);
  j.Bcast := OptVal('--bcast');  {noi18n}
  j.Enabled := True;
  a := LoadWolJobs;
  n := 1;
  repeat
    j.Id := 'w' + IntToStr(n);
    used := False;
    for i := 0 to High(a) do
      if a[i].Id = j.Id then
        used := True;
    Inc(n);
  until not used;
  SetLength(a, Length(a) + 1);
  a[High(a)] := j;
  SaveWolJobs(a);
  AuditLog('wol-schedule', j.Id + ' ' + j.Mac + ' ' + j.At);  {noi18n}
  WriteLn(Format(_('Đã thêm lịch Wake-on-LAN %s: %s (%s) lúc %s · %s'), [j.Id, j.Name, j.Mac, j.At, DaysText(j.Days)]));
  Result := 0;
end;

function RunPowerCli: Integer;
var
  p: TPowerInfo;
  jo: TJSONObject;
  a: TWolJobArray;
  i: Integer;
  sl: TStringList;
  e: string;
  m: TPowerMode;
begin
  Result := 0;
  if HasOpt('--power-woke') then
    Exit(CmdPowerWoke);
  if HasOpt('--power-sleep') then
  begin
    if SameText(OptVal('--power-sleep'), 'sleep') then  {noi18n}
      m := pmSleep
    else
      m := pmHibernate;
    PowerLog('sleep', OptVal('--plan'), ModeText(m));  {noi18n}
    e := SleepNow(m);
    if e <> '' then
    begin
      PowerLog('sleep-error', OptVal('--plan'), e);  {noi18n}
      WriteLn(e);
      Exit(1);
    end;
    Exit(0);
  end;
  if HasOpt('--power-add') then
    Exit(CmdPowerAdd);
  if HasOpt('--power-remove') then
    Exit(CmdPowerRemove);
  if HasOpt('--power-plans') then
  begin
    Write(PlansText(LoadPlans));
    Exit(0);
  end;
  if HasOpt('--wake-log') then
  begin
    sl := PowerLogLines(50);
    try
      if sl.Count = 0 then
        WriteLn(_('(chưa có)'))
      else
        Write(sl.Text);
    finally
      sl.Free;
    end;
    Exit(0);
  end;
  if HasOpt('--wol-schedule-add') then
    Exit(CmdWolAdd);
  if HasOpt('--wol-schedule-remove') then
  begin
    a := LoadWolJobs;
    for i := High(a) downto 0 do
      if a[i].Id = OptVal('--wol-schedule-remove') then  {noi18n}
        Delete(a, i, 1);
    SaveWolJobs(a);
    WriteLn(_('Đã xoá.'));
    Exit(0);
  end;
  if HasOpt('--wol-run-due') then
  begin
    a := LoadWolJobs;
    sl := TStringList.Create;
    try
      RunDueWol(a, Now, sl);
      Write(sl.Text);
    finally
      sl.Free;
    end;
    Exit(0);
  end;
  if HasOpt('--wol-schedule') then
  begin
    a := LoadWolJobs;
    for i := 0 to High(a) do
      WriteLn(Format('%-4s %-20s %s  %s · %s%s', [a[i].Id, a[i].Name, a[i].Mac, a[i].At, DaysText(a[i].Days),  {noi18n}
        IfThen(a[i].LastSent <> '', ' · ' + _('lần gửi cuối ') + a[i].LastSent, '')]));
    if Length(a) = 0 then
      WriteLn(_('Chưa có lịch Wake-on-LAN.'));
    Exit(0);
  end;
  if HasOpt('--power') then
  begin
    p := PowerNow;
    if HasOpt('--json') then
    begin
      jo := PowerInfoJson(p, PowerChecks(p));
      WriteLn(jo.FormatJSON);
      jo.Free;
    end
    else
      Write(PowerInfoText(p, PowerChecks(p)));
  end;
end;

function TPowerStatus(Args: TJSONObject; out IsError: Boolean): string;
var
  p: TPowerInfo;
  jo: TJSONObject;
begin
  IsError := False;
  p := PowerNow;
  jo := PowerInfoJson(p, PowerChecks(p));
  try
    Result := jo.FormatJSON;
  finally
    jo.Free;
  end;
end;

initialization
  McpRegister('power_status', 'Power & wake status',
    'Nguồn & đánh thức của máy này: ngủ đông có bật, cho phép hẹn giờ đánh thức (cắm sạc / pin), đồng hồ hệ thống đánh thức được tới trạng thái nào, Modern Standby, Fast Startup, lần dậy gần đây + nguồn đánh thức, thiết bị được phép đánh thức máy, hẹn giờ đánh thức đang có. Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TPowerStatus);  {noi18n}

end.
