{ tNetKit – Máy này › Nguồn & đánh thức (lõi, không phụ thuộc LCL):
  · Hẹn giờ ngủ / ngủ đông và đánh thức máy (wake timer): Windows tạo tác vụ Task Scheduler "\tinsoftware\tNetKit-wake-<id>" có
    WakeToRun (Windows đặt hẹn giờ đánh thức trên đồng hồ hệ thống – RTC) + tác vụ "\tinsoftware\tNetKit-sleep-<id>" gọi
    `tNetKit-cli --power-sleep` lúc đi ngủ; tác vụ nằm trong Windows nên tắt app vẫn chạy. Linux `rtcwake`, macOS `pmset`
    (cần quyền quản trị – qua tnk_admin, chỉ "ngủ ngay, dậy lúc …").
  · Kiểm tra điều kiện (PowerChecks): ngủ đông có bật, Allow wake timers (cắm sạc / pin), đồng hồ hệ thống đánh thức được tới
    trạng thái nào (GetPwrCapabilities.RtcWake), Modern Standby, Fast Startup, đang chạy pin, BitLocker đòi PIN lúc khởi động.
  · "Ai đánh thức máy?": lần dậy gần nhất + nguồn đánh thức (nhật ký Power-Troubleshooter, sự kiện 1 – XML không phụ thuộc ngôn ngữ),
    thiết bị được phép đánh thức (powercfg /devicequery wake_armed), hẹn giờ đánh thức đang có (powercfg /waketimers – cần quyền
    quản trị).
  · Wake-on-LAN cho máy này (WolChecks: Wake on Magic Packet, Wake on pattern match, Fast Startup) và LỊCH Wake-on-LAN gửi tới máy
    khác (`wolsched.json`, chạy khi app / khay / --agent đang chạy).
  Chỉ đọc; thao tác đổi cấu hình (bật ngủ đông, wake timers, tắt Fast Startup, thiết bị đánh thức) đi qua tnk_admin. }
unit tnk_power;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_host;

type
  TPowerMode = (pmHibernate, pmSleep);

  TPowerPlan = record
    Id: string;              // p1, p2…
    Name: string;
    Mode: TPowerMode;
    SleepAt: string;         // 'HH:MM' – tự ngủ lúc này ('' = không tự ngủ, chỉ hẹn giờ dậy)
    WakeAt: string;          // 'HH:MM'
    Days: Integer;           // bit 0 = Thứ Hai … bit 6 = Chủ nhật; 0 = một lần
    Date: string;            // một lần: ngày thức dậy yyyy-mm-dd
    OpenApp: Boolean;        // dậy xong mở tNetKit
    Enabled: Boolean;
  end;
  TPowerPlanArray = array of TPowerPlan;

  TWakeEvent = record
    SleepTime, WakeTime: TDateTime;   // giờ máy (local)
    Source: string;
  end;
  TWakeEventArray = array of TWakeEvent;

  TPowerInfo = record
    Ok: Boolean;                       // đọc được (Windows)
    S3, S4, HiberFile, AoAc, WakeAlarm, Batteries: Boolean;
    RtcWake: Integer;                  // trạng thái sâu nhất đồng hồ hệ thống đánh thức được: 4 = S3 · 5 = S4 · 0 = không rõ
    WakeTimersAC, WakeTimersDC: Integer;   // 0 tắt · 1 bật · 2 chỉ hẹn giờ quan trọng · -1 không rõ
    FastStartup: Integer;              // 1 bật · 0 tắt · -1 không rõ
    OnBattery: Boolean;
    BitLockerPin: Integer;             // 1 đòi PIN · 0 không · -1 không rõ (cần quyền quản trị)
    WakeArmed: TStringArray;           // thiết bị được phép đánh thức máy
    WakeTimers: TStringArray;          // dòng powercfg /waketimers (cần quyền quản trị)
    WakeTimersErr: string;
    Wakes: TWakeEventArray;            // mới nhất trước
  end;

  TPowerCheck = record
    Key, Title, Detail: string;
    Level: Integer;                    // 0 tốt · 1 lưu ý · 2 chặn · -1 không rõ / thông tin
    Fix: string;                       // mã thao tác sửa (PowerFixAction) – '' = không có
  end;
  TPowerCheckArray = array of TPowerCheck;

  TWolJob = record
    Id, Name, Mac, Bcast: string;
    At: string;                        // 'HH:MM'
    Days: Integer;                     // bit 0 = Thứ Hai … 6 = Chủ nhật (0 = mọi ngày)
    Enabled: Boolean;
    LastSent: string;                  // 'yyyy-mm-dd HH:MM' lần gửi gần nhất
  end;
  TWolJobArray = array of TWolJob;

function ReadPowerInfo(Full: Boolean): TPowerInfo;
function DemoPowerInfo: TPowerInfo;
function PowerChecks(const P: TPowerInfo): TPowerCheckArray;
{ Wake-on-LAN cho máy này theo card có dây đang chạy (H có thể nil) }
function WolChecks(H: THostInfo; const P: TPowerInfo): TPowerCheckArray;
function CheckLevelText(L: Integer): string;
function WakeTimerText(V: Integer): string;
function RtcText(V: Integer): string;

{ ---- kế hoạch ---- }
function PowerPlanFile: string;
function LoadPlans: TPowerPlanArray;
procedure SavePlans(const A: TPowerPlanArray);
function NewPlanId(const A: TPowerPlanArray): string;
function DaysText(Days: Integer): string;
function ParseDays(const S: string; out Days: Integer): Boolean;
function PlanText(const P: TPowerPlan): string;
function ModeText(M: TPowerMode): string;
function ValidHM(const S: string): Boolean;
{ lần dậy kế tiếp (0 = không có) }
function NextWake(const P: TPowerPlan; From: TDateTime): TDateTime;
{ đăng ký / gỡ tác vụ trong hệ điều hành (Windows Task Scheduler); TNK_POWER_NOAPPLY=1 bỏ qua (kiểm thử) }
function ApplyPlan(const P: TPowerPlan; out Err: string): Boolean;
function RemovePlanTasks(const Id: string; out Err: string): Boolean;
function PlanTaskName(const Id: string; Wake: Boolean): string;
function WakeTaskXml(const P: TPowerPlan; const Exe: string): string;
function SleepTaskXml(const P: TPowerPlan; const Exe: string): string;
{ ngủ / ngủ đông ngay (Windows SetSuspendState) – '' = đã gửi lệnh }
function SleepNow(Mode: TPowerMode): string;
procedure PowerLog(const Event, Plan, Detail: string);
function PowerLogLines(Max: Integer): TStringList;
function PowerCliExe: string;

{ ---- lịch Wake-on-LAN ---- }
function WolSchedFile: string;
function LoadWolJobs: TWolJobArray;
procedure SaveWolJobs(const A: TWolJobArray);
{ gửi gói WoL cho mục tới giờ (gọi mỗi 20–30 giây); trả số gói đã gửi, ghi nhật ký vào Log }
function RunDueWol(var A: TWolJobArray; NowT: TDateTime; Log: TStrings): Integer;

function PowerInfoJson(const P: TPowerInfo; const C: TPowerCheckArray): TJSONObject;
function PowerInfoText(const P: TPowerInfo; const C: TPowerCheckArray): string;

implementation

uses
  StrUtils, Math, DateUtils, jsonparser, tnk_i18n, tnk_sys, tnk_net, tnk_sock
  {$IFDEF WINDOWS}, Windows, Registry{$ENDIF};

const
  DAY_EN: array[0..6] of string = ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday');  {noi18n}

function CheckLevelText(L: Integer): string;
begin
  case L of
    0: Result := _('Tốt');
    1: Result := _('Lưu ý');
    2: Result := _('Chưa được');
  else
    Result := _('Thông tin');
  end;
end;

function WakeTimerText(V: Integer): string;
begin
  case V of
    0: Result := _('Tắt');
    1: Result := _('Bật');
    2: Result := _('Chỉ hẹn giờ quan trọng');
  else
    Result := _('Không rõ');
  end;
end;

function RtcText(V: Integer): string;
begin
  case V of
    5: Result := _('Ngủ đông (S4)');
    4: Result := _('Ngủ (S3)');
    6: Result := _('Tắt máy (S5)');
  else
    Result := _('Không rõ');
  end;
end;

function ModeText(M: TPowerMode): string;
begin
  if M = pmSleep then
    Result := _('Ngủ')
  else
    Result := _('Ngủ đông');
end;

{ ---------- đọc thông tin nguồn ---------- }

function ReadFileStr(const FN: string): string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(FN) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
      Result := sl.Text;
    except
    end;
  finally
    sl.Free;
  end;
end;

function XmlData(const Ev, Name: string): string;
var
  p, q: Integer;
begin
  Result := '';
  p := Pos('Name=''' + Name + '''>', Ev);  {noi18n}
  if p = 0 then
    p := Pos('Name="' + Name + '">', Ev);  {noi18n}
  if p = 0 then
    Exit;
  p := PosEx('>', Ev, p) + 1;
  q := PosEx('</Data>', Ev, p);  {noi18n}
  if q > p then
    Result := Copy(Ev, p, q - p);
end;

{ "2026-12-17T07:30:01.1234567Z" (UTC) → giờ máy }
function IsoUtc(const S: string): TDateTime;
var
  y, mo, d, h, mi, se: Integer;
begin
  Result := 0;
  if Length(S) < 19 then
    Exit;
  y := StrToIntDef(Copy(S, 1, 4), 0);
  mo := StrToIntDef(Copy(S, 6, 2), 0);
  d := StrToIntDef(Copy(S, 9, 2), 0);
  h := StrToIntDef(Copy(S, 12, 2), 0);
  mi := StrToIntDef(Copy(S, 15, 2), 0);
  se := StrToIntDef(Copy(S, 18, 2), 0);
  if not TryEncodeDateTime(y, mo, d, h, mi, se, 0, Result) then
    Exit(0);
  Result := UniversalTimeToLocal(Result);
end;

function ParseWakeEvents(const Xml: string): TWakeEventArray;
var
  p, q: Integer;
  ev: string;
  w: TWakeEvent;
begin
  Result := nil;
  p := 1;
  while True do
  begin
    p := PosEx('<Event ', Xml, p);  {noi18n}
    if p = 0 then
      Break;
    q := PosEx('</Event>', Xml, p);  {noi18n}
    if q = 0 then
      q := Length(Xml);
    ev := Copy(Xml, p, q - p);
    p := q;
    w := Default(TWakeEvent);
    w.SleepTime := IsoUtc(XmlData(ev, 'SleepTime'));  {noi18n}
    w.WakeTime := IsoUtc(XmlData(ev, 'WakeTime'));  {noi18n}
    w.Source := Trim(XmlData(ev, 'WakeSourceText'));  {noi18n}
    if w.Source = '' then
      case StrToIntDef(XmlData(ev, 'WakeSourceType'), -1) of  {noi18n}
        1: w.Source := _('Nút nguồn');
        3: w.Source := _('Hẹn giờ đánh thức');
      else
        w.Source := _('Không rõ');
      end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := w;
  end;
end;

function SplitLinesNonEmpty(const S: string): TStringArray;
var
  sl: TStringList;
  i: Integer;
begin
  Result := nil;
  sl := TStringList.Create;
  try
    sl.Text := S;
    for i := 0 to sl.Count - 1 do
      if Trim(sl[i]) <> '' then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := Trim(sl[i]);
      end;
  finally
    sl.Free;
  end;
end;

{$IFDEF WINDOWS}
type
  TSysPowerStatus = record
    ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag: Byte;
    BatteryLifeTime, BatteryFullLifeTime: DWORD;
  end;

const
  GUID_SUB_SLEEP: TGUID = '{238C9FA8-0AAD-41ED-83F4-97BE242C8F20}';  {noi18n}
  GUID_RTCWAKE: TGUID = '{BD3B718A-0680-4D9D-8AB2-E1D2B4AC806D}';  {noi18n}

function GetPwrCapabilities(Caps: Pointer): ByteBool; stdcall; external 'powrprof.dll';
function PowerGetActiveScheme(UserRootPowerKey: HKEY; var ActivePolicyGuid: PGUID): DWORD; stdcall; external 'powrprof.dll';
function PowerReadACValueIndex(RootPowerKey: HKEY; SchemeGuid, SubGroupOfPowerSettingsGuid, PowerSettingGuid: PGUID;
  var AcValueIndex: DWORD): DWORD; stdcall; external 'powrprof.dll';
function PowerReadDCValueIndex(RootPowerKey: HKEY; SchemeGuid, SubGroupOfPowerSettingsGuid, PowerSettingGuid: PGUID;
  var DcValueIndex: DWORD): DWORD; stdcall; external 'powrprof.dll';
function SetSuspendState(bHibernate, bForce, bWakeupEventsDisabled: ByteBool): ByteBool; stdcall; external 'powrprof.dll';
function GetSystemPowerStatus(var S: TSysPowerStatus): BOOL; stdcall; external 'kernel32.dll';
{$ENDIF}

function ReadPowerInfo(Full: Boolean): TPowerInfo;
{$IFDEF WINDOWS}
var
  caps: array[0..127] of Byte;
  sch: PGUID;
  v: DWORD;
  sub, set_: TGUID;
  r: TRegistry;
  st: TSysPowerStatus;
  outp: string;
{$ENDIF}
begin
  Result := Default(TPowerInfo);
  Result.RtcWake := 0;
  Result.WakeTimersAC := -1;
  Result.WakeTimersDC := -1;
  Result.FastStartup := -1;
  Result.BitLockerPin := -1;
  {$IFDEF WINDOWS}
  FillChar(caps, SizeOf(caps), 0);
  if GetPwrCapabilities(@caps[0]) then
  begin
    Result.Ok := True;
    Result.S3 := caps[5] <> 0;
    Result.S4 := caps[6] <> 0;
    Result.HiberFile := caps[8] <> 0;
    Result.WakeAlarm := caps[19] <> 0;
    Result.AoAc := caps[20] <> 0;
    Result.Batteries := caps[30] <> 0;
    Result.RtcWake := PInteger(@caps[64])^;
  end;
  sch := nil;
  if PowerGetActiveScheme(0, sch) = 0 then
  begin
    sub := GUID_SUB_SLEEP;
    set_ := GUID_RTCWAKE;
    v := 0;
    if PowerReadACValueIndex(0, sch, @sub, @set_, v) = 0 then
      Result.WakeTimersAC := v;
    v := 0;
    if PowerReadDCValueIndex(0, sch, @sub, @set_, v) = 0 then
      Result.WakeTimersDC := v;
    LocalFree(HLOCAL(sch));
  end;
  r := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if r.OpenKeyReadOnly('SYSTEM\CurrentControlSet\Control\Session Manager\Power') then  {noi18n}
    begin
      if r.ValueExists('HiberbootEnabled') then  {noi18n}
        Result.FastStartup := Ord(r.ReadInteger('HiberbootEnabled') <> 0);  {noi18n}
      r.CloseKey;
    end;
  except
  end;
  r.Free;
  // Fast Startup chỉ có tác dụng khi ngủ đông đang bật
  if (Result.FastStartup = 1) and not Result.HiberFile then
    Result.FastStartup := 0;
  st := Default(TSysPowerStatus);
  if GetSystemPowerStatus(st) then
    Result.OnBattery := st.ACLineStatus = 0;
  if not Full then
    Exit;
  if RunCapture('powercfg', ['/devicequery', 'wake_armed'], outp, 15000) = 0 then  {noi18n}
  begin
    Result.WakeArmed := SplitLinesNonEmpty(outp);
    if (Length(Result.WakeArmed) = 1) and SameText(Result.WakeArmed[0], 'NONE') then  {noi18n}
      Result.WakeArmed := nil;
  end;
  if RunCapture('wevtutil', ['qe', 'System',  {noi18n}
    '/q:*[System[Provider[@Name=''Microsoft-Windows-Power-Troubleshooter''] and (EventID=1)]]', '/f:xml', '/rd:true',  {noi18n}
    '/c:10'], outp, 20000) = 0 then  {noi18n}
    Result.Wakes := ParseWakeEvents(outp);
  if IsElevated then
  begin
    if RunCapture('powercfg', ['/waketimers'], outp, 15000) = 0 then  {noi18n}
      Result.WakeTimers := SplitLinesNonEmpty(outp)
    else
      Result.WakeTimersErr := Trim(outp);
    if RunPowerShell('$v=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction SilentlyContinue; ' +  {noi18n}
      'if($v -and $v.ProtectionStatus -eq ''On''){ if(@($v.KeyProtector|?{$_.KeyProtectorType -match ''Pin''}).Count){''PIN''}else{''NOPIN''} }else{''OFF''}',  {noi18n}
      outp, 20000) = 0 then
    begin
      if Pos('NOPIN', outp) > 0 then  {noi18n}
        Result.BitLockerPin := 0
      else if Pos('PIN', outp) > 0 then  {noi18n}
        Result.BitLockerPin := 1
      else if Pos('OFF', outp) > 0 then  {noi18n}
        Result.BitLockerPin := 0;
    end;
  end
  else
    Result.WakeTimersErr := _('Cần quyền quản trị để liệt kê hẹn giờ đánh thức của các chương trình khác.');
  {$ELSE}
  Result.Ok := True;
  Result.S4 := Pos('disk', ReadFileStr('/sys/power/state')) > 0;  {noi18n}
  Result.S3 := Pos('mem', ReadFileStr('/sys/power/state')) > 0;  {noi18n}
  Result.HiberFile := Result.S4;
  Result.WakeAlarm := DirectoryExists('/sys/class/rtc/rtc0');  {noi18n}
  if Result.WakeAlarm then
    Result.RtcWake := 5;
  {$ENDIF}
end;

function DemoPowerInfo: TPowerInfo;
begin
  Result := Default(TPowerInfo);
  Result.Ok := True;
  Result.S3 := False;
  Result.AoAc := True;
  Result.S4 := True;
  Result.HiberFile := True;
  Result.WakeAlarm := True;
  Result.Batteries := True;
  Result.RtcWake := 5;
  Result.WakeTimersAC := 1;
  Result.WakeTimersDC := 0;
  Result.FastStartup := 1;
  Result.BitLockerPin := 0;
  Result.WakeArmed := ['HID-compliant mouse', 'Intel(R) Ethernet Connection I219-V', 'HID Keyboard Device'];  {noi18n}
  Result.WakeTimers := ['Timer set by [SERVICE] \Device\HarddiskVolume3\Windows\System32\svchost.exe (SystemEventsBroker) expires at 3:12:40 AM on 12/18/2026.',  {noi18n}
    '  Reason: Windows will execute ''NT TASK\Microsoft\Windows\UpdateOrchestrator\Reboot_AC'' scheduled task that requested waking the computer.'];  {noi18n}
  SetLength(Result.Wakes, 3);
  Result.Wakes[0].SleepTime := Now - 0.4;
  Result.Wakes[0].WakeTime := Now - 0.05;
  Result.Wakes[0].Source := 'Timer - Windows will execute ''NT TASK\tinsoftware\tNetKit-wake-p1''';  {noi18n}
  Result.Wakes[1].SleepTime := Now - 1.5;
  Result.Wakes[1].WakeTime := Now - 1.2;
  Result.Wakes[1].Source := 'Device -Intel(R) Ethernet Connection I219-V';  {noi18n}
  Result.Wakes[2].SleepTime := Now - 2.4;
  Result.Wakes[2].WakeTime := Now - 2.38;
  Result.Wakes[2].Source := 'Timer - Windows will execute ''NT TASK\Microsoft\Windows\UpdateOrchestrator\Reboot_AC''';  {noi18n}
end;

procedure AddCheck(var A: TPowerCheckArray; const Key, Title, Detail: string; Level: Integer; const Fix: string = '');
begin
  SetLength(A, Length(A) + 1);
  A[High(A)].Key := Key;
  A[High(A)].Title := Title;
  A[High(A)].Detail := Detail;
  A[High(A)].Level := Level;
  A[High(A)].Fix := Fix;
end;

function PowerChecks(const P: TPowerInfo): TPowerCheckArray;
begin
  Result := nil;
  if not P.Ok then
  begin
    AddCheck(Result, 'read', _('Đọc thông tin nguồn'), _('Không đọc được thông tin nguồn của máy.'), -1);
    Exit;
  end;
  {$IFDEF WINDOWS}
  if P.S4 and P.HiberFile then
    AddCheck(Result, 'hibernate', _('Ngủ đông (Hibernate)'), _('Đang bật – ngủ đông lưu phiên làm việc ra ổ đĩa, mất điện vẫn còn.'), 0)
  else if P.S4 then
    AddCheck(Result, 'hibernate', _('Ngủ đông (Hibernate)'), _('Máy hỗ trợ nhưng đang tắt (powercfg /hibernate off).'), 1, 'hibernate-on')
  else
    AddCheck(Result, 'hibernate', _('Ngủ đông (Hibernate)'), _('Máy không hỗ trợ ngủ đông – chỉ hẹn được với chế độ Ngủ.'), 1);
  if P.AoAc then
    AddCheck(Result, 'standby', _('Chế độ Ngủ'), _('Modern Standby (S0 Low Power Idle) – hẹn giờ đánh thức thường chỉ chạy khi cắm sạc.'), -1)
  else if P.S3 then
    AddCheck(Result, 'standby', _('Chế độ Ngủ'), _('Ngủ S3 – giữ phiên trong RAM, mất điện thì mất.'), -1);
  case P.WakeTimersAC of
    1: AddCheck(Result, 'waketimers', _('Cho phép hẹn giờ đánh thức (cắm sạc)'), _('Bật.'), 0);
    2: AddCheck(Result, 'waketimers', _('Cho phép hẹn giờ đánh thức (cắm sạc)'),
        _('"Chỉ hẹn giờ quan trọng" – hẹn giờ của tNetKit có thể bị bỏ qua. Nên chọn Bật.'), 1, 'waketimers-on');
    0: AddCheck(Result, 'waketimers', _('Cho phép hẹn giờ đánh thức (cắm sạc)'),
        _('Đang tắt – máy sẽ không tự dậy. Power Options › Sleep › Allow wake timers.'), 2, 'waketimers-on');
  else
    AddCheck(Result, 'waketimers', _('Cho phép hẹn giờ đánh thức (cắm sạc)'), _('Không đọc được.'), -1);
  end;
  if P.Batteries then
    case P.WakeTimersDC of
      1: AddCheck(Result, 'waketimers-dc', _('Cho phép hẹn giờ đánh thức (chạy pin)'), _('Bật.'), 0);
      0, 2: AddCheck(Result, 'waketimers-dc', _('Cho phép hẹn giờ đánh thức (chạy pin)'),
        _('Tắt khi chạy pin (mặc định của nhiều laptop) – cắm sạc thì mới tự dậy.'), 1, 'waketimers-dc-on');
    end;
  case P.RtcWake of
    5, 6: AddCheck(Result, 'rtc', _('Đồng hồ hệ thống đánh thức được từ'), RtcText(P.RtcWake) + ' – ' +
        _('dậy được cả từ ngủ đông.'), 0);
    4: AddCheck(Result, 'rtc', _('Đồng hồ hệ thống đánh thức được từ'), RtcText(P.RtcWake) + ' – ' +
        _('bo mạch chỉ đánh thức được từ chế độ Ngủ, không từ ngủ đông.'), 1);
  else
    if P.AoAc then
      AddCheck(Result, 'rtc', _('Đồng hồ hệ thống đánh thức được từ'), _('Modern Standby – Windows tự đánh thức từ Ngủ; ngủ đông tuỳ bo mạch.'), -1)
    else
      AddCheck(Result, 'rtc', _('Đồng hồ hệ thống đánh thức được từ'), _('Bo mạch không báo – thử hẹn một lần để kiểm chứng.'), -1);
  end;
  if P.OnBattery then
    AddCheck(Result, 'battery', _('Nguồn điện'), _('Đang chạy pin – cắm sạc để hẹn giờ đánh thức chắc chắn chạy.'), 1)
  else
    AddCheck(Result, 'battery', _('Nguồn điện'), _('Đang cắm điện.'), 0);
  case P.BitLockerPin of
    1: AddCheck(Result, 'bitlocker', 'BitLocker', _('Đòi mã PIN lúc khởi động – dậy từ ngủ đông máy sẽ đứng chờ nhập PIN. Dùng chế độ Ngủ hoặc bỏ PIN.'), 2);  {noi18n}
    0: AddCheck(Result, 'bitlocker', 'BitLocker', _('Không đòi PIN lúc khởi động.'), 0);  {noi18n}
  else
    AddCheck(Result, 'bitlocker', 'BitLocker', _('Chưa kiểm tra được (cần quyền quản trị). Nếu có PIN lúc khởi động, dậy từ ngủ đông sẽ đứng chờ PIN.'), -1);  {noi18n}
  end;
  {$ELSE}
  {$IFDEF DARWIN}
  AddCheck(Result, 'os', 'macOS', _('Dùng pmset: hẹn giờ dậy và ngủ ngay (cần quyền quản trị).'), -1);  {noi18n}
  {$ELSE}
  if P.S4 then
    AddCheck(Result, 'hibernate', _('Ngủ đông (Hibernate)'), _('Nhân Linux hỗ trợ (/sys/power/state có disk) – cần phân vùng swap đủ lớn.'), 0)
  else
    AddCheck(Result, 'hibernate', _('Ngủ đông (Hibernate)'), _('Không hỗ trợ – chỉ hẹn được với chế độ Ngủ.'), 1);
  if P.WakeAlarm then
    AddCheck(Result, 'rtc', _('Đồng hồ hệ thống (RTC)'), _('Có /sys/class/rtc/rtc0 – dùng rtcwake (cần quyền root).'), 0)
  else
    AddCheck(Result, 'rtc', _('Đồng hồ hệ thống (RTC)'), _('Không thấy RTC – không hẹn giờ dậy được.'), 2);
  {$ENDIF}
  {$ENDIF}
end;

function WolChecks(H: THostInfo; const P: TPowerInfo): TPowerCheckArray;
var
  i, j: Integer;
  a: THostAdapter;
  mp, pat: string;
  armed: Boolean;
begin
  Result := nil;
  a := nil;
  if H <> nil then
  begin
    for i := 0 to High(H.Adapters) do
      if (H.Adapters[i].Kind = akEthernet) and (H.Adapters[i].State = asUp) then
      begin
        a := H.Adapters[i];
        Break;
      end;
    if a = nil then
      for i := 0 to High(H.Adapters) do
        if H.Adapters[i].Kind = akEthernet then
        begin
          a := H.Adapters[i];
          Break;
        end;
  end;
  if a = nil then
  begin
    AddCheck(Result, 'wol-nic', _('Card mạng có dây'), _('Không thấy card có dây – Wake-on-LAN cần cắm dây mạng (Wi-Fi hầu như không hỗ trợ).'), 2);
    Exit;
  end;
  AddCheck(Result, 'wol-nic', _('Card mạng có dây'), a.Name + ' · ' + a.Desc + ' · MAC ' + a.Mac, 0);
  mp := '';
  pat := '';
  for j := 0 to High(a.Adv) do
    if SameText(a.Adv[j].Keyword, '*WakeOnMagicPacket') then  {noi18n}
      mp := a.Adv[j].RegValue
    else if SameText(a.Adv[j].Keyword, '*WakeOnPattern') then  {noi18n}
      pat := a.Adv[j].RegValue;
  if mp = '1' then
    AddCheck(Result, 'wol-magic', 'Wake on Magic Packet', _('Bật.'), 0)  {noi18n}
  else if mp = '0' then
    AddCheck(Result, 'wol-magic', 'Wake on Magic Packet', _('Đang tắt – máy khác không gọi dậy được.'), 2, 'nic:*WakeOnMagicPacket=1')  {noi18n}
  else
    AddCheck(Result, 'wol-magic', 'Wake on Magic Packet', _('Driver không có tuỳ chọn này hoặc chưa đọc được.'), -1);  {noi18n}
  if pat = '1' then
    AddCheck(Result, 'wol-pattern', 'Wake on pattern match', _('Bật – máy hay tự dậy khi có gói tin lạ trong mạng. Nên tắt, chỉ giữ magic packet.'), 1, 'nic:*WakeOnPattern=0')  {noi18n}
  else if pat = '0' then
    AddCheck(Result, 'wol-pattern', 'Wake on pattern match', _('Tắt – chỉ dậy khi có magic packet.'), 0);  {noi18n}
  armed := False;
  for j := 0 to High(P.WakeArmed) do
    if (Pos(LowerCase(a.Desc), LowerCase(P.WakeArmed[j])) > 0) or (Pos(LowerCase(P.WakeArmed[j]), LowerCase(a.Desc)) > 0) then
      armed := True;
  if armed then
    AddCheck(Result, 'wol-armed', _('Card được phép đánh thức máy'), _('Có (Power Management › Allow this device to wake the computer).'), 0)
  else if Length(P.WakeArmed) > 0 then
    AddCheck(Result, 'wol-armed', _('Card được phép đánh thức máy'), _('Chưa – bật ở Device Manager › card › Power Management.'), 1, 'wake-on:' + a.Desc)
  else
    AddCheck(Result, 'wol-armed', _('Card được phép đánh thức máy'), _('Chưa đọc được.'), -1);
  {$IFDEF WINDOWS}
  if P.FastStartup = 1 then
    AddCheck(Result, 'faststartup', 'Fast Startup', _('Đang bật – máy đã Tắt (Shut down) thường không nhận Wake-on-LAN. Nên tắt Fast Startup.'), 1, 'faststartup-off')  {noi18n}
  else if P.FastStartup = 0 then
    AddCheck(Result, 'faststartup', 'Fast Startup', _('Tắt.'), 0);  {noi18n}
  {$ENDIF}
  AddCheck(Result, 'wol-bios', 'BIOS / UEFI', _('Bật Wake-on-LAN / Power On By PCI-E trong BIOS (tNetKit không đọc được, tuỳ hãng máy).'), -1);  {noi18n}
end;

{ ---------- kế hoạch ---------- }

function PowerPlanFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'power.json';  {noi18n}
end;

function ValidHM(const S: string): Boolean;
var
  h, m: Integer;
begin
  Result := (Length(S) = 5) and (S[3] = ':');
  if not Result then
    Exit;
  h := StrToIntDef(Copy(S, 1, 2), -1);
  m := StrToIntDef(Copy(S, 4, 2), -1);
  Result := (h >= 0) and (h <= 23) and (m >= 0) and (m <= 59);
end;

function HMToTime(const S: string): TDateTime;
begin
  Result := EncodeTime(StrToIntDef(Copy(S, 1, 2), 0), StrToIntDef(Copy(S, 4, 2), 0), 0, 0);
end;

function LoadPlans: TPowerPlanArray;
var
  j: TJSONData;
  a: TJSONArray;
  o: TJSONObject;
  i: Integer;
  sl: TStringList;
begin
  Result := nil;
  if not FileExists(PowerPlanFile) then
    Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(PowerPlanFile, TEncoding.UTF8);
    try
      j := GetJSON(sl.Text);
    except
      Exit;
    end;
  finally
    sl.Free;
  end;
  try
    if not (j is TJSONObject) then
      Exit;
    a := TJSONObject(j).Get('plans', TJSONArray(nil));  {noi18n}
    if a = nil then
      Exit;
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        o := TJSONObject(a[i]);
        SetLength(Result, Length(Result) + 1);
        with Result[High(Result)] do
        begin
          Id := o.Get('id', '');  {noi18n}
          Name := o.Get('name', '');  {noi18n}
          if o.Get('mode', '') = 'sleep' then  {noi18n}
            Mode := pmSleep
          else
            Mode := pmHibernate;
          SleepAt := o.Get('sleepAt', '');  {noi18n}
          WakeAt := o.Get('wakeAt', '');  {noi18n}
          Days := o.Get('days', 0);  {noi18n}
          Date := o.Get('date', '');  {noi18n}
          OpenApp := o.Get('openApp', False);  {noi18n}
          Enabled := o.Get('enabled', True);  {noi18n}
        end;
      end;
  finally
    j.Free;
  end;
end;

procedure SavePlans(const A: TPowerPlanArray);
var
  root, o: TJSONObject;
  arr: TJSONArray;
  i: Integer;
  sl: TStringList;
begin
  root := TJSONObject.Create;
  arr := TJSONArray.Create;
  root.Add('plans', arr);  {noi18n}
  for i := 0 to High(A) do
  begin
    o := TJSONObject.Create;
    o.Add('id', A[i].Id);  {noi18n}
    o.Add('name', A[i].Name);  {noi18n}
    o.Add('mode', IfThen(A[i].Mode = pmSleep, 'sleep', 'hibernate'));  {noi18n}
    o.Add('sleepAt', A[i].SleepAt);  {noi18n}
    o.Add('wakeAt', A[i].WakeAt);  {noi18n}
    o.Add('days', A[i].Days);  {noi18n}
    o.Add('date', A[i].Date);  {noi18n}
    o.Add('openApp', A[i].OpenApp);  {noi18n}
    o.Add('enabled', A[i].Enabled);  {noi18n}
    arr.Add(o);
  end;
  sl := TStringList.Create;
  try
    sl.Text := root.FormatJSON;
    SaveListAtomic(sl, PowerPlanFile);   // ghi .tmp rồi đổi tên – không mất lịch khi mất điện giữa chừng
  finally
    sl.Free;
    root.Free;
  end;
end;

function NewPlanId(const A: TPowerPlanArray): string;
var
  n, i: Integer;
  used: Boolean;
begin
  n := 1;
  repeat
    Result := 'p' + IntToStr(n);
    used := False;
    for i := 0 to High(A) do
      if A[i].Id = Result then
        used := True;
    Inc(n);
  until not used;
end;

function DayShort(I: Integer): string;
begin
  case I of
    0: Result := _('T2');
    1: Result := _('T3');
    2: Result := _('T4');
    3: Result := _('T5');
    4: Result := _('T6');
    5: Result := _('T7');
  else
    Result := _('CN');
  end;
end;

function DaysText(Days: Integer): string;
var
  i: Integer;
begin
  if Days = 0 then
    Exit(_('Một lần'));
  if Days and $7F = $7F then
    Exit(_('Hằng ngày'));
  if Days and $7F = $1F then
    Exit(_('Thứ Hai – Thứ Sáu'));
  Result := '';
  for i := 0 to 6 do
    if (Days shr i) and 1 = 1 then
      Result := Result + IfThen(Result <> '', ', ', '') + DayShort(i);
end;

{ "daily" · "weekdays" · "mon,tue,…" · "once" → bit ngày }
function ParseDays(const S: string; out Days: Integer): Boolean;
const
  K: array[0..6] of string = ('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun');  {noi18n}
var
  parts: TStringArray;
  i, j: Integer;
  ok: Boolean;
begin
  Days := 0;
  Result := True;
  if (S = '') or SameText(S, 'once') then  {noi18n}
    Exit;
  if SameText(S, 'daily') then  {noi18n}
  begin
    Days := $7F;
    Exit;
  end;
  if SameText(S, 'weekdays') then  {noi18n}
  begin
    Days := $1F;
    Exit;
  end;
  parts := LowerCase(S).Split([',', ' '], TStringSplitOptions.ExcludeEmpty);
  for i := 0 to High(parts) do
  begin
    ok := False;
    for j := 0 to 6 do
      if Copy(parts[i], 1, 3) = K[j] then
      begin
        Days := Days or (1 shl j);
        ok := True;
      end;
    if not ok then
      Exit(False);
  end;
end;

function NextWake(const P: TPowerPlan; From: TDateTime): TDateTime;
var
  d: Integer;
  t: TDateTime;
  y, m, dd: Word;
begin
  Result := 0;
  if not ValidHM(P.WakeAt) then
    Exit;
  if P.Days = 0 then
  begin
    if Length(P.Date) <> 10 then
      Exit;
    y := StrToIntDef(Copy(P.Date, 1, 4), 0);
    m := StrToIntDef(Copy(P.Date, 6, 2), 0);
    dd := StrToIntDef(Copy(P.Date, 9, 2), 0);
    if not TryEncodeDate(y, m, dd, t) then
      Exit;
    t := t + HMToTime(P.WakeAt);
    if t > From then
      Result := t;
    Exit;
  end;
  for d := 0 to 7 do
  begin
    t := DateOf(From) + d + HMToTime(P.WakeAt);
    // DayOfTheWeek: 1 = Thứ Hai … 7 = Chủ nhật
    if (t > From) and ((P.Days shr (DayOfTheWeek(t) - 1)) and 1 = 1) then
      Exit(t);
  end;
end;

function PlanText(const P: TPowerPlan): string;
var
  nx: TDateTime;
begin
  Result := IfThen(P.SleepAt <> '', Format(_('%s lúc %s, '), [ModeText(P.Mode), P.SleepAt]), '') +
    Format(_('dậy lúc %s'), [P.WakeAt]) + ' · ' + DaysText(P.Days);
  nx := NextWake(P, Now);
  if nx > 0 then
    Result := Result + ' · ' + Format(_('lần tới %s'), [FormatDateTime('dd"/"mm hh:nn', nx)]);  {noi18n}
end;

function PlanTaskName(const Id: string; Wake: Boolean): string;
begin
  Result := '\tinsoftware\tNetKit-' + IfThen(Wake, 'wake-', 'sleep-') + Id;  {noi18n}
end;

function PowerCliExe: string;
begin
  Result := ExeDir + ExeName('tNetKit-cli');
  if not FileExists(Result) then
    Result := ExeDir + ExeName('tnkcli');
  if not FileExists(Result) then
    Result := ExpandFileName(ParamStr(0));
end;

function XmlEsc(const S: string): string;
begin
  Result := ReplaceStr(ReplaceStr(ReplaceStr(S, '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
end;

{ ngày (yyyy-mm-dd) của mốc HM ứng với lần dậy một lần (ngủ trước giờ dậy – qua đêm thì hôm trước) }
function OnceStart(const P: TPowerPlan; const HM: string; IsSleep: Boolean): string;
var
  y, m, dd: Word;
  t: TDateTime;
begin
  y := StrToIntDef(Copy(P.Date, 1, 4), 2000);
  m := StrToIntDef(Copy(P.Date, 6, 2), 1);
  dd := StrToIntDef(Copy(P.Date, 9, 2), 1);
  if not TryEncodeDate(y, m, dd, t) then
    t := Date;
  if IsSleep and (HMToTime(HM) > HMToTime(P.WakeAt)) then
    t := t - 1;
  Result := FormatDateTime('yyyy-mm-dd', t) + 'T' + HM + ':00';  {noi18n}
end;

function TriggerXml(const P: TPowerPlan; const HM: string; IsSleep: Boolean): string;
var
  i, days: Integer;
  d: string;
begin
  if P.Days = 0 then
    Exit('<TimeTrigger><StartBoundary>' + OnceStart(P, HM, IsSleep) + '</StartBoundary><Enabled>true</Enabled></TimeTrigger>');  {noi18n}
  days := P.Days;
  // giờ ngủ sau giờ dậy (VD ngủ 23:00, dậy 07:00 thứ 2–6) → ngủ vào hôm trước của mỗi ngày dậy
  if IsSleep and (HMToTime(HM) > HMToTime(P.WakeAt)) then
    days := ((days shr 1) or ((days and 1) shl 6)) and $7F;
  if days and $7F = $7F then
    Exit('<CalendarTrigger><StartBoundary>' + FormatDateTime('yyyy-mm-dd', Date) + 'T' + HM + ':00</StartBoundary>' +  {noi18n}
      '<Enabled>true</Enabled><ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay></CalendarTrigger>');  {noi18n}
  d := '';
  for i := 0 to 6 do
    if (days shr i) and 1 = 1 then
      d := d + '<' + DAY_EN[i] + '/>';
  Result := '<CalendarTrigger><StartBoundary>' + FormatDateTime('yyyy-mm-dd', Date) + 'T' + HM + ':00</StartBoundary>' +  {noi18n}
    '<Enabled>true</Enabled><ScheduleByWeek><DaysOfWeek>' + d + '</DaysOfWeek><WeeksInterval>1</WeeksInterval>' +  {noi18n}
    '</ScheduleByWeek></CalendarTrigger>';  {noi18n}
end;

function TaskXml(const Desc, Trigger, Exe, Args: string; Wake: Boolean): string;
begin
  Result :=
    '<?xml version="1.0" encoding="UTF-16"?>' + LineEnding +  {noi18n}
    '<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">' + LineEnding +  {noi18n}
    '  <RegistrationInfo><Author>tinsoftware</Author><Description>' + XmlEsc(Desc) + '</Description></RegistrationInfo>' + LineEnding +  {noi18n}
    '  <Triggers>' + Trigger + '</Triggers>' + LineEnding +  {noi18n}
    '  <Principals><Principal id="Author"><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>' + LineEnding +  {noi18n}
    '  <Settings>' + LineEnding +  {noi18n}
    '    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>' + LineEnding +  {noi18n}
    '    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>' + LineEnding +  {noi18n}
    '    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>' + LineEnding +  {noi18n}
    '    <StartWhenAvailable>false</StartWhenAvailable>' + LineEnding +  {noi18n}
    '    <WakeToRun>' + IfThen(Wake, 'true', 'false') + '</WakeToRun>' + LineEnding +  {noi18n}
    '    <ExecutionTimeLimit>PT10M</ExecutionTimeLimit>' + LineEnding +  {noi18n}
    '  </Settings>' + LineEnding +  {noi18n}
    '  <Actions Context="Author"><Exec><Command>' + XmlEsc(Exe) + '</Command><Arguments>' + XmlEsc(Args) +  {noi18n}
      '</Arguments></Exec></Actions>' + LineEnding +  {noi18n}
    '</Task>' + LineEnding;  {noi18n}
end;

function WakeTaskXml(const P: TPowerPlan; const Exe: string): string;
begin
  Result := TaskXml('tNetKit – ' + Format(_('đánh thức máy lúc %s'), [P.WakeAt]), TriggerXml(P, P.WakeAt, False),
    Exe, '--power-woke ' + P.Id, True);  {noi18n}
end;

function SleepTaskXml(const P: TPowerPlan; const Exe: string): string;
begin
  Result := TaskXml('tNetKit – ' + Format(_('%s lúc %s'), [ModeText(P.Mode), P.SleepAt]), TriggerXml(P, P.SleepAt, True),
    Exe, '--power-sleep ' + IfThen(P.Mode = pmSleep, 'sleep', 'hibernate') + ' --plan ' + P.Id, False);  {noi18n}
end;

procedure SaveUtf16(const FN, S: string);
var
  fs: TFileStream;
  w: UnicodeString;
  bom: Word;
begin
  ForceDirectories(ExtractFileDir(FN));
  fs := TFileStream.Create(FN, fmCreate);
  try
    bom := $FEFF;
    fs.WriteBuffer(bom, 2);
    w := UTF8Decode(S);
    if w <> '' then
      fs.WriteBuffer(w[1], Length(w) * 2);
  finally
    fs.Free;
  end;
end;

function RemovePlanTasks(const Id: string; out Err: string): Boolean;
{$IFDEF WINDOWS}
var
  o: string;
{$ENDIF}
begin
  Err := '';
  Result := True;
  if SysUtils.GetEnvironmentVariable('TNK_POWER_NOAPPLY') = '1' then  {noi18n}
    Exit;
  {$IFDEF WINDOWS}
  RunCapture('schtasks', ['/Delete', '/TN', PlanTaskName(Id, True), '/F'], o, 20000);  {noi18n}
  RunCapture('schtasks', ['/Delete', '/TN', PlanTaskName(Id, False), '/F'], o, 20000);  {noi18n}
  {$ENDIF}
end;

function ApplyPlan(const P: TPowerPlan; out Err: string): Boolean;
{$IFDEF WINDOWS}
var
  o, fn, exe: string;
{$ENDIF}
begin
  Err := '';
  Result := True;
  if SysUtils.GetEnvironmentVariable('TNK_POWER_NOAPPLY') = '1' then  {noi18n}
    Exit;
  {$IFDEF WINDOWS}
  RemovePlanTasks(P.Id, o);
  if not P.Enabled then
    Exit;
  exe := PowerCliExe;
  fn := IncludeTrailingPathDelimiter(DataDir) + 'power-task.xml';  {noi18n}
  try
    SaveUtf16(fn, WakeTaskXml(P, exe));
    if RunCapture('schtasks', ['/Create', '/TN', PlanTaskName(P.Id, True), '/XML', fn, '/F'], o, 30000) <> 0 then  {noi18n}
    begin
      Err := Trim(o);
      Exit(False);
    end;
    if P.SleepAt <> '' then
    begin
      SaveUtf16(fn, SleepTaskXml(P, exe));
      if RunCapture('schtasks', ['/Create', '/TN', PlanTaskName(P.Id, False), '/XML', fn, '/F'], o, 30000) <> 0 then  {noi18n}
      begin
        Err := Trim(o);
        // không để lại nửa kế hoạch (dậy mà không ngủ) khi tạo tác vụ ngủ lỗi
        RemovePlanTasks(P.Id, o);
        Exit(False);
      end;
    end;
  finally
    SysUtils.DeleteFile(fn);   // cả khi schtasks lỗi – không để lại power-task.xml
  end;
  {$ELSE}
  Err := _('Hẹn giờ theo lịch chỉ có trên Windows. Linux / macOS: dùng "Ngủ ngay, dậy lúc…" (rtcwake / pmset, cần quyền quản trị).');
  Result := False;
  {$ENDIF}
end;

function SleepNow(Mode: TPowerMode): string;
{$IFDEF WINDOWS}
type
  TTokPriv = record
    PrivilegeCount: DWORD;
    Luid: Int64;
    Attributes: DWORD;
  end;
var
  tok: THandle;
  tp: TTokPriv;
  prev: TTokPriv;
  rl: DWORD;
{$ENDIF}
begin
  Result := '';
  if SysUtils.GetEnvironmentVariable('TNK_POWER_NOAPPLY') = '1' then  {noi18n}
    Exit;
  {$IFDEF WINDOWS}
  // SeShutdownPrivilege – người dùng thường cũng có, chỉ cần bật trong token
  if OpenProcessToken(GetCurrentProcess, TOKEN_ADJUST_PRIVILEGES or TOKEN_QUERY, tok) then
  begin
    tp := Default(TTokPriv);
    tp.PrivilegeCount := 1;
    tp.Attributes := SE_PRIVILEGE_ENABLED;
    if LookupPrivilegeValue(nil, 'SeShutdownPrivilege', TLargeInteger(tp.Luid)) then  {noi18n}
      AdjustTokenPrivileges(tok, False, @tp, SizeOf(prev), @prev, @rl);
    CloseHandle(tok);
  end;
  if not SetSuspendState(Mode = pmHibernate, False, False) then
    Result := SysErrorMessage(GetLastError);
  {$ELSE}
  Result := _('Linux / macOS: dùng nút "Ngủ ngay, dậy lúc…" (cần quyền quản trị).');
  {$ENDIF}
end;

function PowerLogFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'power-log.csv';  {noi18n}
end;

const
  POWER_LOG_MAX = 512 * 1024;   // power-log.csv quá cỡ này thì chỉ giữ POWER_LOG_KEEP dòng mới nhất
  POWER_LOG_KEEP = 2000;

procedure PowerLog(const Event, Plan, Detail: string);
var
  f: TextFile;
  sl, keep: TStringList;
  i: Integer;
begin
  try
    ForceDirectories(DataDir);
    // máy chạy lịch ngủ / dậy nhiều năm: không để nhật ký lớn mãi (Nguồn & đánh thức chỉ hiện các dòng cuối)
    if FileSizeOf(PowerLogFile) > POWER_LOG_MAX then
    begin
      sl := TStringList.Create;
      keep := TStringList.Create;
      try
        sl.LoadFromFile(PowerLogFile);
        for i := Math.Max(0, sl.Count - POWER_LOG_KEEP) to sl.Count - 1 do
          keep.Add(sl[i]);
        SaveListAtomic(keep, PowerLogFile);
      finally
        keep.Free;
        sl.Free;
      end;
    end;
    AssignFile(f, PowerLogFile);
    if FileExists(PowerLogFile) then
      Append(f)
    else
      Rewrite(f);
    WriteLn(f, NowStamp + ';' + Event + ';' + Plan + ';' + StringReplace(Detail, ';', ',', [rfReplaceAll]));
    CloseFile(f);
  except
  end;
end;

function PowerLogLines(Max: Integer): TStringList;
var
  sl: TStringList;
  i: Integer;
begin
  Result := TStringList.Create;
  if not FileExists(PowerLogFile) then
    Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(PowerLogFile);
    for i := sl.Count - 1 downto Math.Max(0, sl.Count - Max) do
      Result.Add(sl[i]);
  finally
    sl.Free;
  end;
end;

{ ---------- lịch Wake-on-LAN ---------- }

function WolSchedFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'wolsched.json';  {noi18n}
end;

function LoadWolJobs: TWolJobArray;
var
  j: TJSONData;
  a: TJSONArray;
  o: TJSONObject;
  i: Integer;
  sl: TStringList;
begin
  Result := nil;
  if not FileExists(WolSchedFile) then
    Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(WolSchedFile, TEncoding.UTF8);
    try
      j := GetJSON(sl.Text);
    except
      Exit;
    end;
  finally
    sl.Free;
  end;
  try
    if not (j is TJSONObject) then
      Exit;
    a := TJSONObject(j).Get('jobs', TJSONArray(nil));  {noi18n}
    if a = nil then
      Exit;
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        o := TJSONObject(a[i]);
        SetLength(Result, Length(Result) + 1);
        with Result[High(Result)] do
        begin
          Id := o.Get('id', '');  {noi18n}
          Name := o.Get('name', '');  {noi18n}
          Mac := o.Get('mac', '');  {noi18n}
          Bcast := o.Get('bcast', '');  {noi18n}
          At := o.Get('at', '');  {noi18n}
          Days := o.Get('days', 0);  {noi18n}
          Enabled := o.Get('enabled', True);  {noi18n}
          LastSent := o.Get('last', '');  {noi18n}
        end;
      end;
  finally
    j.Free;
  end;
end;

procedure SaveWolJobs(const A: TWolJobArray);
var
  root, o: TJSONObject;
  arr: TJSONArray;
  i: Integer;
  sl: TStringList;
begin
  root := TJSONObject.Create;
  arr := TJSONArray.Create;
  root.Add('jobs', arr);  {noi18n}
  for i := 0 to High(A) do
  begin
    o := TJSONObject.Create;
    o.Add('id', A[i].Id);  {noi18n}
    o.Add('name', A[i].Name);  {noi18n}
    o.Add('mac', A[i].Mac);  {noi18n}
    o.Add('bcast', A[i].Bcast);  {noi18n}
    o.Add('at', A[i].At);  {noi18n}
    o.Add('days', A[i].Days);  {noi18n}
    o.Add('enabled', A[i].Enabled);  {noi18n}
    o.Add('last', A[i].LastSent);  {noi18n}
    arr.Add(o);
  end;
  sl := TStringList.Create;
  try
    sl.Text := root.FormatJSON;
    SaveListAtomic(sl, WolSchedFile);   // ghi .tmp rồi đổi tên – không mất lịch khi mất điện giữa chừng
  finally
    sl.Free;
    root.Free;
  end;
end;

function RunDueWol(var A: TWolJobArray; NowT: TDateTime; Log: TStrings): Integer;
var
  i, dow: Integer;
  stamp, hm: string;
  b: TIPv4;
  changed: Boolean;
begin
  Result := 0;
  changed := False;
  hm := FormatDateTime('hh:nn', NowT);  {noi18n}
  stamp := FormatDateTime('yyyy-mm-dd', NowT) + ' ' + hm;  {noi18n}
  dow := DayOfTheWeek(NowT) - 1;
  for i := 0 to High(A) do
  begin
    if not A[i].Enabled or (A[i].At <> hm) or (A[i].LastSent = stamp) then
      Continue;
    if (A[i].Days <> 0) and ((A[i].Days shr dow) and 1 = 0) then
      Continue;
    if (A[i].Bcast = '') or not StrToIp(A[i].Bcast, b) then
      b := $FFFFFFFF;
    A[i].LastSent := stamp;
    changed := True;
    if SendWol(A[i].Mac, b) then
    begin
      Inc(Result);
      if Log <> nil then
        Log.Add(Format(_('Đã gửi Wake-on-LAN tới %s (%s) theo lịch.'), [A[i].Name, A[i].Mac]));
    end
    else if Log <> nil then
      Log.Add(Format(_('Không gửi được Wake-on-LAN tới %s (%s).'), [A[i].Name, A[i].Mac]));
  end;
  if changed then
    SaveWolJobs(A);
end;

{ ---------- văn bản / JSON ---------- }

function PowerInfoJson(const P: TPowerInfo; const C: TPowerCheckArray): TJSONObject;
var
  arr: TJSONArray;
  o: TJSONObject;
  i: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('hibernate', P.S4 and P.HiberFile);  {noi18n}
  Result.Add('sleepS3', P.S3);  {noi18n}
  Result.Add('modernStandby', P.AoAc);  {noi18n}
  Result.Add('rtcWake', RtcText(P.RtcWake));  {noi18n}
  Result.Add('wakeTimersAC', WakeTimerText(P.WakeTimersAC));  {noi18n}
  Result.Add('wakeTimersDC', WakeTimerText(P.WakeTimersDC));  {noi18n}
  Result.Add('fastStartup', P.FastStartup);  {noi18n}
  Result.Add('onBattery', P.OnBattery);  {noi18n}
  arr := TJSONArray.Create;
  for i := 0 to High(C) do
  begin
    o := TJSONObject.Create;
    o.Add('key', C[i].Key);  {noi18n}
    o.Add('title', C[i].Title);  {noi18n}
    o.Add('level', CheckLevelText(C[i].Level));  {noi18n}
    o.Add('detail', C[i].Detail);  {noi18n}
    arr.Add(o);
  end;
  Result.Add('checks', arr);  {noi18n}
  arr := TJSONArray.Create;
  for i := 0 to High(P.Wakes) do
  begin
    o := TJSONObject.Create;
    o.Add('wake', FormatDateTime('yyyy-mm-dd hh:nn:ss', P.Wakes[i].WakeTime));  {noi18n}
    o.Add('sleep', FormatDateTime('yyyy-mm-dd hh:nn:ss', P.Wakes[i].SleepTime));  {noi18n}
    o.Add('source', P.Wakes[i].Source);  {noi18n}
    arr.Add(o);
  end;
  Result.Add('wakes', arr);  {noi18n}
  arr := TJSONArray.Create;
  for i := 0 to High(P.WakeArmed) do
    arr.Add(P.WakeArmed[i]);
  Result.Add('wakeArmedDevices', arr);  {noi18n}
  arr := TJSONArray.Create;
  for i := 0 to High(P.WakeTimers) do
    arr.Add(P.WakeTimers[i]);
  Result.Add('wakeTimers', arr);  {noi18n}
end;

function PowerInfoText(const P: TPowerInfo; const C: TPowerCheckArray): string;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('ĐIỀU KIỆN HẸN GIỜ ĐÁNH THỨC'));
    for i := 0 to High(C) do
      sl.Add(Format('  [%s] %s: %s', [CheckLevelText(C[i].Level), C[i].Title, C[i].Detail]));  {noi18n}
    sl.Add('');
    sl.Add(_('LẦN DẬY GẦN ĐÂY'));
    for i := 0 to High(P.Wakes) do
      sl.Add('  ' + FormatDateTime('dd"/"mm hh:nn', P.Wakes[i].WakeTime) + '  ' + P.Wakes[i].Source);  {noi18n}
    if Length(P.Wakes) = 0 then
      sl.Add('  ' + _('(chưa có / không đọc được)'));
    sl.Add('');
    sl.Add(_('THIẾT BỊ ĐƯỢC PHÉP ĐÁNH THỨC MÁY'));
    for i := 0 to High(P.WakeArmed) do
      sl.Add('  ' + P.WakeArmed[i]);
    if Length(P.WakeArmed) = 0 then
      sl.Add('  ' + _('(không có / không đọc được)'));
    if (Length(P.WakeTimers) > 0) or (P.WakeTimersErr <> '') then
    begin
      sl.Add('');
      sl.Add(_('HẸN GIỜ ĐÁNH THỨC ĐANG CÓ'));
      for i := 0 to High(P.WakeTimers) do
        sl.Add('  ' + P.WakeTimers[i]);
      if P.WakeTimersErr <> '' then
        sl.Add('  ' + P.WakeTimersErr);
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

end.
