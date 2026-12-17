{ tNetKit – kiểm kê máy trạm (agent): thu thập thông tin CHỈ ĐỌC của chính máy đang chạy (phần cứng, hệ điều hành, ổ đĩa,
  card mạng, phần mềm đã cài, bản vá, tình trạng bảo vệ: diệt virus / tường lửa / BitLocker / UAC, nhóm quản trị, thư mục
  chia sẻ) rồi gửi về máy nhận tNetKit trong mạng nội bộ.
  - Windows: một script PowerShell (CIM / registry) chạy dưới tài khoản dịch vụ; Linux: /proc, /sys, dpkg / rpm.
  - KHÔNG thu: lịch sử duyệt web, nội dung tệp, phím gõ, ảnh màn hình, mật khẩu.
  - Gói gửi: JSON nén zlib → AES-128-CFB (IV ngẫu nhiên) + HMAC-SHA256, khoá suy từ mã đăng ký (InvToken) – máy nhận
    kiểm MAC, thời gian (±15 phút) và chống phát lại; mã đăng ký chỉ cho phép GỬI báo cáo, không đọc được gì.
  - Cấu hình agent: tham số dòng lệnh › HKLM\SOFTWARE\Policies\tinsoftware\tNetKit\Agent (GPO / ADMX) ›
    HKLM\SOFTWARE\tinsoftware\tNetKit\Agent (MSI) › agent.json (ProgramData / /etc/tnetkit / cạnh exe).
  Không phụ thuộc LCL. }
unit tnk_inv;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_model, tnk_watch;

const
  INV_KIND = 'tnk-inventory';   {noi18n}
  INV_DEF_INTERVAL = 240;       // phút giữa hai lần gửi
  INV_MAX_BODY = 8 * 1024 * 1024;

type
  TAgentCfg = record
    Server, Token, Site: string;
    Interval: Integer;          // phút
    Source: string;             // nơi lấy cấu hình (để hiển thị)
  end;

  { tóm tắt một máy trạm (danh sách / web / MCP) }
  TEndpoint = record
    Id, Name, Site, Domain, User, Os, OsBuild, Ip, Mac, Maker, Model, Serial, Cpu: string;
    RamGB: Double;
    DiskMinPct: Integer;        // % trống thấp nhất trong các ổ (-1 = không rõ)
    LastPatch: TDateTime;       // bản vá / cập nhật gần nhất (0 = không rõ)
    Av: string;                 // tên phần mềm diệt virus đang bật
    SwCount: Integer;
    Recv: TDateTime;            // lúc máy nhận được báo cáo (giờ máy nhận)
    FromIp, AgentVer, Platform: string;
    Issues: TStringList;        // mỗi dòng "mức|mã|nội dung"
    Level: Integer;             // mức cao nhất trong Issues (-1 = không có)
    Offline: Boolean;
  end;
  TEndpointArray = array of TEndpoint;

  TInvChange = record
    Level: Integer;             // 0 thông tin · 1 chú ý · 2 nghiêm trọng
    Code, Text: string;
  end;
  TInvChangeArray = array of TInvChange;

{ mã máy ổn định (băm MachineGuid / machine-id) – không lộ giá trị gốc }
function MachineId: string;
{ thư mục dữ liệu của agent (ProgramData\tinsoftware\tNetKit Agent · /var/lib/tnetkit-agent · DataDir) }
function AgentDataDir: string;
function AgentCfgFile: string;
{ đọc cấu hình agent theo thứ tự ưu tiên (chưa tính tham số dòng lệnh) }
function LoadAgentCfg: TAgentCfg;
procedure SaveAgentCfgFile(const Fn: string; const C: TAgentCfg);
procedure AgentLog(const Msg: string);
{ thu thập kiểm kê máy này (người gọi giải phóng) }
function CollectInventory(const Site: string): TJSONObject;
{ agent (vòng --inv-agent / dịch vụ): bắt đầu đo băng thông theo ứng dụng để báo "ứng dụng dùng mạng nhiều" trong mỗi gói
  (chỉ tên ứng dụng + số byte – không có địa chỉ đích). TNK_NO_NETAPPS=1 tắt. }
procedure AgentNetStart;
procedure AgentNetStop;

{ mật mã }
function RandomBytes(N: Integer): RawByteString;
function NewInvToken: string;
function TokenKid(const Token: string): string;
function SealReport(const Token: string; Report: TJSONObject): string;
{ mở gói; Kid/Id/Site/Ts lấy từ vỏ (Id/Site chưa tin được cho tới khi MAC đúng) }
function PeekEnvelope(const Body: string; out Kid, Id, Site: string; out Ts: Int64): Boolean;
function OpenReport(const Token, Body: string; out Report: TJSONObject; out Err: string): Boolean;
function UnixNow: Int64;

{ HTTP POST (http:// tự gửi; https:// qua curl) }
function HttpPost(const Url, Body: string; TimeoutMs: Integer; out Status: Integer; out Resp, Err: string): Boolean;
{ thu thập + gửi một lần; NextMin = chu kỳ máy nhận đề nghị (0 = giữ nguyên) }
function PushOnce(const Cfg: TAgentCfg; out NextMin: Integer; out Err: string): Boolean;
function ReportUrl(const Server: string): string;

{ phân tích }
function EndpointOf(R: TJSONObject): TEndpoint;
procedure FreeEndpoints(var A: TEndpointArray);
procedure ComputeIssues(var E: TEndpoint; R: TJSONObject; S: TSettings);
function DiffReports(OldR, NewR: TJSONObject): TInvChangeArray;
function InventoryText(R: TJSONObject): string;
function IssueText(const Line: string; out Level: Integer; out Code: string): string;
function PlatformName(const P: string): string;
function IsoToDt(const S: string): TDateTime;

{ dữ liệu mẫu (TNK_DEMO=1): 9 máy giả trên 192.168.1.x }
function DemoReports: TJSONArray;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  StrUtils, Math, DateUtils, base64, zstream, jsonparser, tnk_sys, tnk_i18n, tnk_brand, tnk_net, tnk_sock,
  tnk_snmpsec, tnk_host, tkit_smart, tnk_netact, tnk_power;

function DtIso(D: TDateTime): string; forward;

var
  GNetSampler: TNetActSampler = nil;
  GNetPrev: TStringList = nil;        // ứng dụng → "gửi|nhận" ở lần báo trước
  GNetPrevT: TDateTime = 0;

procedure AgentNetStart;
begin
  if (GNetSampler <> nil) or (SysUtils.GetEnvironmentVariable('TNK_NO_NETAPPS') = '1') then   {noi18n}
    Exit;
  GNetSampler := TNetActSampler.Create(False, False);
  GNetPrev := TStringList.Create;
  GNetPrevT := Now;
end;

procedure AgentNetStop;
begin
  FreeAndNil(GNetSampler);
  FreeAndNil(GNetPrev);
end;

{ "power": ngủ đông, hẹn giờ đánh thức, Fast Startup, lần dậy gần nhất (Windows; TNK_NO_POWER=1 tắt) }
procedure AddPower(r: TJSONObject);
var
  p: TPowerInfo;
  o: TJSONObject;
begin
  if SysUtils.GetEnvironmentVariable('TNK_NO_POWER') = '1' then   {noi18n}
    Exit;
  try
    p := ReadPowerInfo(True);
  except
    Exit;
  end;
  if not p.Ok then
    Exit;
  o := TJSONObject.Create;
  o.Add('hibernate', p.S4 and p.HiberFile);   {noi18n}
  o.Add('modernStandby', p.AoAc);   {noi18n}
  o.Add('wakeTimersAC', p.WakeTimersAC);   {noi18n}
  o.Add('fastStartup', p.FastStartup);   {noi18n}
  o.Add('rtcWake', p.RtcWake);   {noi18n}
  if Length(p.Wakes) > 0 then
  begin
    o.Add('lastWake', DtIso(p.Wakes[0].WakeTime));   {noi18n}
    o.Add('lastWakeSource', p.Wakes[0].Source);   {noi18n}
  end;
  r.Add('power', o);   {noi18n}
end;

{ "netapps": 10 ứng dụng trao đổi nhiều nhất kể từ lần báo trước + "netSince"; lỗi đo → "netErr" }
procedure AddNetApps(r: TJSONObject);
var
  snap: TNaSnapshot;
  a: TJSONArray;
  o: TJSONObject;
  i, j, k, n: Integer;
  ds, dr: QWord;
  v: string;
  apps: array of record
    App: string;
    S, R: QWord;
  end;
  tmpS: string;
  tmpA, tmpB: QWord;
begin
  if GNetSampler = nil then
    Exit;
  snap := GNetSampler.Snapshot;
  if snap.Err <> '' then
  begin
    r.Add('netErr', snap.Err);   {noi18n}
    Exit;
  end;
  apps := nil;
  for i := 0 to High(snap.Apps) do
  begin
    v := GNetPrev.Values[LowerCase(snap.Apps[i].App)];
    ds := snap.Apps[i].SendTotal;
    dr := snap.Apps[i].RecvTotal;
    if v <> '' then
    begin
      k := Pos('|', v);
      ds := ds - Min(ds, StrToQWordDef(Copy(v, 1, k - 1), 0));
      dr := dr - Min(dr, StrToQWordDef(Copy(v, k + 1, 30), 0));
    end;
    GNetPrev.Values[LowerCase(snap.Apps[i].App)] := IntToStr(snap.Apps[i].SendTotal) + '|' + IntToStr(snap.Apps[i].RecvTotal);
    if ds + dr = 0 then
      Continue;
    SetLength(apps, Length(apps) + 1);
    apps[High(apps)].App := snap.Apps[i].App;
    apps[High(apps)].S := ds;
    apps[High(apps)].R := dr;
  end;
  // sắp xếp theo tổng giảm dần
  for i := 1 to High(apps) do
  begin
    tmpS := apps[i].App;
    tmpA := apps[i].S;
    tmpB := apps[i].R;
    j := i - 1;
    while (j >= 0) and (apps[j].S + apps[j].R < tmpA + tmpB) do
    begin
      apps[j + 1] := apps[j];
      Dec(j);
    end;
    apps[j + 1].App := tmpS;
    apps[j + 1].S := tmpA;
    apps[j + 1].R := tmpB;
  end;
  a := TJSONArray.Create;
  n := Min(Length(apps), 10);
  for i := 0 to n - 1 do
  begin
    o := TJSONObject.Create;
    o.Add('app', apps[i].App);   {noi18n}
    o.Add('sent', apps[i].S);   {noi18n}
    o.Add('recv', apps[i].R);   {noi18n}
    a.Add(o);
  end;
  r.Add('netapps', a);   {noi18n}
  r.Add('netSince', DtIso(GNetPrevT));   {noi18n}
  GNetPrevT := Now;
end;

{$IFDEF WINDOWS}
const
  PS_INV =
    '$ErrorActionPreference = ''SilentlyContinue''' + #10 +
    'function D($x) { if ($x) { try { ([datetime]$x).ToString(''s'') } catch { '''' } } else { '''' } }' + #10 +
    '$cs = Get-CimInstance Win32_ComputerSystem' + #10 +
    '$os = Get-CimInstance Win32_OperatingSystem' + #10 +
    '$bios = Get-CimInstance Win32_BIOS' + #10 +
    '$cpu = @(Get-CimInstance Win32_Processor)' + #10 +
    '$cv = Get-ItemProperty ''HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion''' + #10 +
    '$r = [ordered]@{}' + #10 +
    '$r.host = [ordered]@{ name = $env:COMPUTERNAME; domain = "$($cs.Domain)"; inDomain = [bool]$cs.PartOfDomain; user = "$($cs.UserName)";' + #10 +
    '  manufacturer = "$($cs.Manufacturer)".Trim(); model = "$($cs.Model)".Trim(); serial = "$($bios.SerialNumber)".Trim(); bios = "$($bios.SMBIOSBIOSVersion)";' + #10 +
    '  cpu = "$($cpu[0].Name)".Trim(); cores = [int](($cpu | Measure-Object NumberOfCores -Sum).Sum); threads = [int](($cpu | Measure-Object NumberOfLogicalProcessors -Sum).Sum);' + #10 +
    '  ramGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1); chassis = [int](@((Get-CimInstance Win32_SystemEnclosure).ChassisTypes)[0]) }' + #10 +
    '$r.os = [ordered]@{ platform = ''windows''; name = "$($os.Caption)".Trim(); version = "$($os.Version)"; display = "$($cv.DisplayVersion)";' + #10 +
    '  build = "$($os.BuildNumber).$($cv.UBR)"; arch = "$($os.OSArchitecture)"; installed = (D $os.InstallDate); boot = (D $os.LastBootUpTime) }' + #10 +
    '$r.disks = @(Get-CimInstance Win32_LogicalDisk -Filter ''DriveType=3'' | ForEach-Object { [ordered]@{ drive = $_.DeviceID; fs = "$($_.FileSystem)";' + #10 +
    '  sizeGB = [math]::Round($_.Size / 1GB, 1); freeGB = [math]::Round($_.FreeSpace / 1GB, 1) } })' + #10 +
    '$r.net = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter ''IPEnabled=True'' | ForEach-Object { [ordered]@{ name = "$($_.Description)";' + #10 +
    '  mac = "$($_.MACAddress)"; ip = @($_.IPAddress | Where-Object { $_ -match ''^\d+\.'' }); gw = @($_.DefaultIPGateway | Where-Object { $_ -match ''^\d+\.'' });' + #10 +
    '  dns = @($_.DNSServerSearchOrder); dhcp = [bool]$_.DHCPEnabled } })' + #10 +
    '$keys = ''HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'', ''HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*''' + #10 +
    '$r.software = @(Get-ItemProperty $keys | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName } |' + #10 +
    '  ForEach-Object { [pscustomobject]@{ name = "$($_.DisplayName)".Trim(); version = "$($_.DisplayVersion)"; publisher = "$($_.Publisher)".Trim(); installed = "$($_.InstallDate)" } } |' + #10 +
    '  Sort-Object name -Unique)' + #10 +
    '$r.hotfixes = @(Get-HotFix | ForEach-Object { [ordered]@{ id = "$($_.HotFixID)"; date = (D $_.InstalledOn) } })' + #10 +
    '$sec = [ordered]@{}' + #10 +
    '$sec.av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | ForEach-Object { $st = [int]$_.productState;' + #10 +
    '  [ordered]@{ name = "$($_.displayName)"; on = ((($st -shr 12) -band 0xF) -eq 1); upToDate = ((($st -shr 4) -band 0xF) -eq 0) } })' + #10 +
    '$mp = Get-MpComputerStatus' + #10 +
    'if ($mp) { $sec.defender = [ordered]@{ on = [bool]$mp.RealTimeProtectionEnabled; service = [bool]$mp.AMServiceEnabled; sig = (D $mp.AntivirusSignatureLastUpdated) } }' + #10 +
    '$sec.firewall = [ordered]@{}' + #10 +
    'Get-NetFirewallProfile | ForEach-Object { $sec.firewall["$($_.Name)"] = [bool]$_.Enabled }' + #10 +
    '$bl = Get-BitLockerVolume -MountPoint $env:SystemDrive' + #10 +
    'if ($bl) { $sec.bitlocker = "$($bl.ProtectionStatus)" }' + #10 +
    '$sec.uac = ((Get-ItemProperty ''HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'').EnableLUA -ne 0)' + #10 +
    '$sec.rdp = ((Get-ItemProperty ''HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'').fDenyTSConnections -eq 0)' + #10 +
    '$smb = Get-SmbServerConfiguration' + #10 +
    'if ($smb) { $sec.smb1 = [bool]$smb.EnableSMB1Protocol }' + #10 +
    '$sec.rebootPending = (Test-Path ''HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'') -or' + #10 +
    '  (Test-Path ''HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'')' + #10 +
    '$r.security = $sec' + #10 +
    '$adm = @()' + #10 +
    'try { $g = [ADSI]''WinNT://./Administrators,group''; $adm = @($g.Invoke(''Members'') | ForEach-Object { $p = $_.GetType().InvokeMember(''ADsPath'', ''GetProperty'', $null, $_, $null); ($p -replace ''^WinNT://'', '''') -replace ''/'', ''\'' }) } catch { }' + #10 +
    'if (-not $adm) { $adm = @(Get-LocalGroupMember -SID ''S-1-5-32-544'' | ForEach-Object { "$($_.Name)" }) }' + #10 +
    '$r.admins = @($adm | Sort-Object -Unique)' + #10 +
    '$r.localUsers = @(Get-LocalUser | Where-Object { $_.Enabled } | ForEach-Object { "$($_.Name)" })' + #10 +
    '$sh = @(Get-SmbShare -ErrorAction SilentlyContinue); if (-not $sh) { $sh = @(Get-CimInstance Win32_Share) }' + #10 +
    '$r.shares = @($sh | Where-Object { $_.Name -notmatch ''\$$'' } | ForEach-Object { [ordered]@{ name = "$($_.Name)"; path = "$($_.Path)" } })' + #10 +
    '$r | ConvertTo-Json -Depth 5 -Compress';
{$ENDIF}

{ ---------- tiện ích ---------- }

function UnixNow: Int64;
begin
  Result := DateTimeToUnix(LocalTimeToUniversal(Now));
end;

function IsoToDt(const S: string): TDateTime;
var
  y, m, d, h, n, sec: Integer;
begin
  Result := 0;
  if Length(S) = 8 then   // 20261201 (ngày cài phần mềm trong registry)
  begin
    if TryStrToInt(Copy(S, 1, 4), y) and TryStrToInt(Copy(S, 5, 2), m) and TryStrToInt(Copy(S, 7, 2), d) then
      TryEncodeDate(y, m, d, Result);
    Exit;
  end;
  if (Length(S) < 10) or (S[5] <> '-') then
    Exit;
  y := StrToIntDef(Copy(S, 1, 4), 0);
  m := StrToIntDef(Copy(S, 6, 2), 0);
  d := StrToIntDef(Copy(S, 9, 2), 0);
  h := 0; n := 0; sec := 0;
  if Length(S) >= 19 then
  begin
    h := StrToIntDef(Copy(S, 12, 2), 0);
    n := StrToIntDef(Copy(S, 15, 2), 0);
    sec := StrToIntDef(Copy(S, 18, 2), 0);
  end;
  if not TryEncodeDateTime(y, m, d, h, n, sec, 0, Result) then
    Result := 0;
end;

function DtIso(D: TDateTime): string;
begin
  if D = 0 then
    Result := ''
  else
    Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D);
end;

function JStr(O: TJSONObject; const Path: string): string;
var
  d: TJSONData;
begin
  Result := '';
  if O = nil then
    Exit;
  d := O.FindPath(Path);
  if (d is TJSONFloatNumber) then
    Result := FormatFloat('0.##', d.AsFloat, DefaultFormatSettings)   {noi18n}
  else if (d <> nil) and not (d.JSONType in [jtNull, jtObject, jtArray]) then
    Result := d.AsString;
end;

function JNum(O: TJSONObject; const Path: string): Double;
var
  d: TJSONData;
begin
  Result := 0;
  if O = nil then
    Exit;
  d := O.FindPath(Path);
  if (d <> nil) and (d.JSONType = jtNumber) then
    Result := d.AsFloat;
end;

{ -1 = không có · 0 sai · 1 đúng }
function JBool(O: TJSONObject; const Path: string): Integer;
var
  d: TJSONData;
begin
  Result := -1;
  if O = nil then
    Exit;
  d := O.FindPath(Path);
  if (d <> nil) and (d.JSONType = jtBoolean) then
    Result := Ord(d.AsBoolean);
end;

function JArr(O: TJSONObject; const Path: string): TJSONArray;
var
  d: TJSONData;
begin
  Result := nil;
  if O = nil then
    Exit;
  d := O.FindPath(Path);
  if (d <> nil) and (d.JSONType = jtArray) then
    Result := TJSONArray(d);
end;

function ReadSmall(const Fn: string): string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(Fn) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(Fn);
      Result := Trim(sl.Text);
    except
    end;
  finally
    sl.Free;
  end;
end;

{ ---------- mã máy & cấu hình ---------- }

function MachineId: string;
var
  raw: string;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  raw := '';
  {$IFDEF WINDOWS}
  r := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if r.OpenKeyReadOnly('SOFTWARE\Microsoft\Cryptography') then   {noi18n}
      raw := r.ReadString('MachineGuid');   {noi18n}
  finally
    r.Free;
  end;
  {$ELSE}
  raw := ReadSmall('/etc/machine-id');   {noi18n}
  if raw = '' then
    raw := ReadSmall('/var/lib/dbus/machine-id');   {noi18n}
  {$ENDIF}
  if raw = '' then
    raw := SysUtils.GetEnvironmentVariable('COMPUTERNAME') + SysUtils.GetEnvironmentVariable('HOSTNAME');   {noi18n}
  Result := Copy(HexOf(Sha256Raw('tnk-machine:' + LowerCase(Trim(raw)))), 1, 24);   {noi18n}
end;

function AgentDataDir: string;
begin
  if EnvUtf8('TNK_DATA') <> '' then
    Exit(IncludeTrailingPathDelimiter(DataDir) + 'agent');   {noi18n}
  {$IFDEF WINDOWS}
  Result := EnvUtf8('ProgramData');   {noi18n}
  if Result = '' then
    Result := 'C:\ProgramData';   {noi18n}
  Result := IncludeTrailingPathDelimiter(Result) + 'tinsoftware\tNetKit Agent';   {noi18n}
  {$ELSE}
  if fpGetUID = 0 then
    Result := '/var/lib/tnetkit-agent'   {noi18n}
  else
    Result := IncludeTrailingPathDelimiter(DataDir) + 'agent';   {noi18n}
  {$ENDIF}
end;

function AgentCfgFile: string;
begin
  {$IFDEF UNIX}
  if (EnvUtf8('TNK_DATA') = '') and FileExists('/etc/tnetkit/agent.json') then   {noi18n}
    Exit('/etc/tnetkit/agent.json');   {noi18n}
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(AgentDataDir) + 'agent.json';   {noi18n}
end;

procedure MergeCfg(var C: TAgentCfg; const Server, Token, Site: string; Interval: Integer; const Src: string);
var
  used: Boolean;
begin
  used := False;
  if (C.Server = '') and (Trim(Server) <> '') then
  begin
    C.Server := Trim(Server);
    used := True;
  end;
  if (C.Token = '') and (Trim(Token) <> '') then
  begin
    C.Token := Trim(Token);
    used := True;
  end;
  if (C.Site = '') and (Trim(Site) <> '') then
  begin
    C.Site := Trim(Site);
    used := True;
  end;
  if (C.Interval = 0) and (Interval > 0) then
  begin
    C.Interval := Interval;
    used := True;
  end;
  if used then
    C.Source := C.Source + IfThen(C.Source <> '', ' + ', '') + Src;
end;

{$IFDEF WINDOWS}
procedure MergeReg(var C: TAgentCfg; const Key, Src: string);
var
  r: TRegistry;
  iv: Integer;
begin
  r := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if not r.OpenKeyReadOnly(Key) then
      Exit;
    iv := 0;
    try
      if r.ValueExists('Interval') then   {noi18n}
        iv := r.ReadInteger('Interval');   {noi18n}
    except
      iv := StrToIntDef(r.ReadString('Interval'), 0);   {noi18n}
    end;
    MergeCfg(C, IfThen(r.ValueExists('Server'), r.ReadString('Server'), ''),   {noi18n}
      IfThen(r.ValueExists('Token'), r.ReadString('Token'), ''),   {noi18n}
      IfThen(r.ValueExists('Site'), r.ReadString('Site'), ''), iv, Src);   {noi18n}
  finally
    r.Free;
  end;
end;
{$ENDIF}

function LoadAgentCfg: TAgentCfg;
var
  d: TJSONData;
  o: TJSONObject;
  fn: string;
begin
  Result.Server := '';
  Result.Token := '';
  Result.Site := '';
  Result.Interval := 0;
  Result.Source := '';
  {$IFDEF WINDOWS}
  MergeReg(Result, 'SOFTWARE\Policies\tinsoftware\tNetKit\Agent', 'GPO');   {noi18n}
  MergeReg(Result, 'SOFTWARE\tinsoftware\tNetKit\Agent', 'MSI');   {noi18n}
  {$ENDIF}
  fn := AgentCfgFile;
  if not FileExists(fn) then
    fn := IncludeTrailingPathDelimiter(ExeDir) + 'agent.json';   {noi18n}
  if FileExists(fn) then
  begin
    d := nil;
    try
      d := GetJSON(ReadText(fn));
      if d is TJSONObject then
      begin
        o := TJSONObject(d);
        MergeCfg(Result, o.Get('server', ''), o.Get('token', ''), o.Get('site', ''), o.Get('interval', 0),   {noi18n}
          ExtractFileName(fn));
      end;
    except
    end;
    d.Free;
  end;
  if Result.Interval <= 0 then
    Result.Interval := INV_DEF_INTERVAL;
  Result.Interval := EnsureRange(Result.Interval, 15, 7 * 24 * 60);
end;

procedure SaveAgentCfgFile(const Fn: string; const C: TAgentCfg);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('server', C.Server);   {noi18n}
    o.Add('token', C.Token);   {noi18n}
    o.Add('site', C.Site);   {noi18n}
    o.Add('interval', C.Interval);   {noi18n}
    ForceDirectories(ExtractFileDir(Fn));
    WriteText(Fn, o.FormatJSON);
  finally
    o.Free;
  end;
end;

procedure AgentLog(const Msg: string);
var
  fn: string;
  f: TextFile;
begin
  try
    ForceDirectories(AgentDataDir);
    fn := IncludeTrailingPathDelimiter(AgentDataDir) + 'agent.log';   {noi18n}
    if FileSizeOf(fn) > 1024 * 1024 then
    begin
      SysUtils.DeleteFile(fn + '.1');
      RenameFile(fn, fn + '.1');
    end;
    AssignFile(f, fn);
    if FileExists(fn) then
      Append(f)
    else
      Rewrite(f);
    try
      WriteLn(f, NowStamp + '  ' + Msg);
    finally
      CloseFile(f);
    end;
  except
  end;
end;

{ ---------- thu thập ---------- }

{$IFDEF WINDOWS}
function CollectWindows: TJSONObject;
var
  outp, js: string;
  a, b: Integer;
  d: TJSONData;
begin
  Result := nil;
  RunPowerShell(PS_INV, outp, 180000);
  a := Pos('{', outp);
  b := RPos('}', outp);
  if (a = 0) or (b < a) then
    Exit;
  js := Copy(outp, a, b - a + 1);
  try
    d := GetJSON(js);
    if d is TJSONObject then
      Result := TJSONObject(d)
    else
      d.Free;
  except
    Result := nil;
  end;
end;
{$ELSE}
function KbOf(const Line: string): Int64;
var
  i: Integer;
  num: string;
begin
  num := '';
  for i := 1 to Length(Line) do
    if Line[i] in ['0'..'9'] then
      num := num + Line[i]
    else if num <> '' then
      Break;
  Result := StrToInt64Def(num, 0);
end;

function KeyVal(const Text, Key: string): string;
var
  sl: TStringList;
  i: Integer;
begin
  Result := '';
  sl := TStringList.Create;
  try
    sl.Text := Text;
    for i := 0 to sl.Count - 1 do
      if AnsiStartsStr(Key, sl[i]) then
      begin
        Result := Trim(Copy(sl[i], Pos(':', sl[i]) + 1, MaxInt));
        if Pos('=', Key) > 0 then
          Result := AnsiDequotedStr(Trim(Copy(sl[i], Length(Key) + 1, MaxInt)), '"');
        Exit;
      end;
  finally
    sl.Free;
  end;
end;

function CollectUnix: TJSONObject;
var
  h, os, sec, fw: TJSONObject;
  arr, ips, gws, dnss: TJSONArray;
  txt, outp, ln, nm, osr: string;
  sl, parts, grp: TStringList;
  i, j, threads: Integer;
  ifs: TNetIfaceArray;
  up: Double;
  dsk: TJSONObject;
  sz, fr: Int64;
  sr: TSearchRec;
  newest: TDateTime;
begin
  Result := TJSONObject.Create;
  h := TJSONObject.Create;
  Result.Add('host', h);
  nm := ReadSmall('/proc/sys/kernel/hostname');   {noi18n}
  h.Add('name', nm);   {noi18n}
  txt := ReadSmall('/proc/sys/kernel/domainname');   {noi18n}
  if txt = '(none)' then   {noi18n}
    txt := '';
  h.Add('domain', txt);   {noi18n}
  h.Add('inDomain', FileExists('/etc/sssd/sssd.conf') or FileExists('/etc/krb5.keytab'));   {noi18n}
  outp := '';
  if FindTool('who') <> '' then   {noi18n}
    RunCapture(FindTool('who'), [], outp, 5000);   {noi18n}
  ln := Trim(outp);
  if Pos(' ', ln) > 0 then
    ln := Copy(ln, 1, Pos(' ', ln) - 1);
  h.Add('user', ln);   {noi18n}
  h.Add('manufacturer', ReadSmall('/sys/class/dmi/id/sys_vendor'));   {noi18n}
  h.Add('model', ReadSmall('/sys/class/dmi/id/product_name'));   {noi18n}
  h.Add('serial', ReadSmall('/sys/class/dmi/id/product_serial'));   {noi18n}
  h.Add('bios', ReadSmall('/sys/class/dmi/id/bios_version'));   {noi18n}
  txt := ReadSmall('/proc/cpuinfo');   {noi18n}
  h.Add('cpu', KeyVal(txt, 'model name'));   {noi18n}
  threads := 0;
  sl := TStringList.Create;
  try
    sl.Text := txt;
    for i := 0 to sl.Count - 1 do
      if AnsiStartsStr('processor', sl[i]) then   {noi18n}
        Inc(threads);
  finally
    sl.Free;
  end;
  h.Add('cores', StrToIntDef(KeyVal(txt, 'cpu cores'), threads));   {noi18n}
  h.Add('threads', threads);   {noi18n}
  h.Add('ramGB', RoundTo(KbOf(KeyVal(ReadSmall('/proc/meminfo'), 'MemTotal')) / 1024 / 1024, -1));   {noi18n}
  h.Add('chassis', StrToIntDef(ReadSmall('/sys/class/dmi/id/chassis_type'), 0));   {noi18n}

  os := TJSONObject.Create;
  Result.Add('os', os);
  osr := ReadSmall('/etc/os-release');   {noi18n}
  os.Add('platform', OSName);   {noi18n}
  os.Add('name', KeyVal(osr, 'PRETTY_NAME='));   {noi18n}
  os.Add('version', KeyVal(osr, 'VERSION_ID='));   {noi18n}
  os.Add('display', '');   {noi18n}
  os.Add('build', ReadSmall('/proc/sys/kernel/osrelease'));   {noi18n}
  outp := '';
  RunCapture('uname', ['-m'], outp, 3000);   {noi18n}
  os.Add('arch', Trim(outp));   {noi18n}
  os.Add('installed', '');   {noi18n}
  txt := ReadSmall('/proc/uptime');   {noi18n}
  up := StrToFloatDef(Copy(txt, 1, Pos(' ', txt + ' ') - 1), 0, DefaultFormatSettings);
  if Pos('.', txt) > 0 then
    up := StrToIntDef(Copy(txt, 1, Pos('.', txt) - 1), 0);
  os.Add('boot', DtIso(IncSecond(Now, -Round(up))));   {noi18n}

  { ổ đĩa }
  arr := TJSONArray.Create;
  Result.Add('disks', arr);
  outp := '';
  RunCapture('df', ['-P', '-k', '-T', '-x', 'tmpfs', '-x', 'devtmpfs', '-x', 'squashfs', '-x', 'overlay',   {noi18n}
    '-x', 'efivarfs'], outp, 8000);   {noi18n}
  sl := TStringList.Create;
  parts := TStringList.Create;
  try
    sl.Text := outp;
    for i := 1 to sl.Count - 1 do
    begin
      parts.Clear;
      ExtractStrings([' ', #9], [], PChar(sl[i]), parts);
      if parts.Count < 7 then
        Continue;
      sz := StrToInt64Def(parts[2], 0);
      fr := StrToInt64Def(parts[4], 0);
      if sz < 1024 * 1024 then   // < 1 GB: bỏ (boot / efi)
        Continue;
      dsk := TJSONObject.Create;
      dsk.Add('drive', parts[6]);   {noi18n}
      dsk.Add('fs', parts[1]);   {noi18n}
      dsk.Add('sizeGB', RoundTo(sz / 1024 / 1024, -1));   {noi18n}
      dsk.Add('freeGB', RoundTo(fr / 1024 / 1024, -1));   {noi18n}
      arr.Add(dsk);
    end;
  finally
    sl.Free;
    parts.Free;
  end;

  { card mạng }
  arr := TJSONArray.Create;
  Result.Add('net', arr);
  dnss := TJSONArray.Create;
  sl := TStringList.Create;
  try
    sl.Text := ReadSmall('/etc/resolv.conf');   {noi18n}
    for i := 0 to sl.Count - 1 do
      if AnsiStartsStr('nameserver', Trim(sl[i])) then   {noi18n}
        dnss.Add(Trim(Copy(Trim(sl[i]), 11, MaxInt)));
  finally
    sl.Free;
  end;
  ifs := ListIfaces;
  for i := 0 to High(ifs) do
  begin
    if (ifs[i].Ip shr 24) = 127 then
      Continue;
    dsk := TJSONObject.Create;
    dsk.Add('name', ifs[i].Name);   {noi18n}
    dsk.Add('mac', ifs[i].Mac);   {noi18n}
    ips := TJSONArray.Create;
    ips.Add(IpToStr(ifs[i].Ip));
    dsk.Add('ip', ips);   {noi18n}
    gws := TJSONArray.Create;
    if ifs[i].Gateway <> 0 then
      gws.Add(IpToStr(ifs[i].Gateway));
    dsk.Add('gw', gws);   {noi18n}
    dsk.Add('dns', dnss.Clone);   {noi18n}
    dsk.Add('dhcp', False);   {noi18n}
    arr.Add(dsk);
  end;
  dnss.Free;

  { phần mềm }
  arr := TJSONArray.Create;
  Result.Add('software', arr);
  outp := '';
  newest := 0;
  if FindTool('dpkg-query') <> '' then   {noi18n}
  begin
    RunCapture(FindTool('dpkg-query'), ['-W', '-f', '${binary:Package}\t${Version}\t${Maintainer}\n'], outp, 30000);   {noi18n}
    if FileExists('/var/lib/dpkg/status') then   {noi18n}
      newest := FileDateToDateTime(FileAge('/var/lib/dpkg/status'));   {noi18n}
  end
  else if FindTool('rpm') <> '' then   {noi18n}
  begin
    RunCapture(FindTool('rpm'), ['-qa', '--qf', '%{NAME}\t%{VERSION}-%{RELEASE}\t%{VENDOR}\n'], outp, 30000);   {noi18n}
    if FindFirst('/var/lib/rpm/*', faAnyFile, sr) = 0 then   {noi18n}
    begin
      repeat
        if FileDateToDateTime(sr.Time) > newest then
          newest := FileDateToDateTime(sr.Time);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
  end;
  sl := TStringList.Create;
  parts := TStringList.Create;
  try
    sl.Text := outp;
    sl.Sort;
    for i := 0 to sl.Count - 1 do
    begin
      parts.Clear;
      parts.StrictDelimiter := True;
      parts.Delimiter := #9;
      parts.DelimitedText := sl[i];
      if (parts.Count < 2) or (Trim(parts[0]) = '') then
        Continue;
      dsk := TJSONObject.Create;
      dsk.Add('name', parts[0]);   {noi18n}
      dsk.Add('version', parts[1]);   {noi18n}
      if parts.Count > 2 then
        dsk.Add('publisher', parts[2])   {noi18n}
      else
        dsk.Add('publisher', '');   {noi18n}
      dsk.Add('installed', '');   {noi18n}
      arr.Add(dsk);
    end;
  finally
    sl.Free;
    parts.Free;
  end;
  Result.Add('hotfixes', TJSONArray.Create);   {noi18n}
  Result.Add('lastUpdate', DtIso(newest));   {noi18n}

  { bảo vệ }
  sec := TJSONObject.Create;
  Result.Add('security', sec);
  sec.Add('av', TJSONArray.Create);   {noi18n}
  fw := TJSONObject.Create;
  outp := '';
  if (fpGetUID = 0) and (FindTool('ufw') <> '') then   {noi18n}
  begin
    RunCapture(FindTool('ufw'), ['status'], outp, 5000);   {noi18n}
    if Pos('Status:', outp) > 0 then   {noi18n}
      fw.Add('ufw', Pos('Status: active', outp) > 0);   {noi18n}
  end;
  if (fw.Count = 0) and (FindTool('firewall-cmd') <> '') then   {noi18n}
  begin
    RunCapture(FindTool('firewall-cmd'), ['--state'], outp, 5000);   {noi18n}
    fw.Add('firewalld', Trim(outp) = 'running');   {noi18n}
  end;
  sec.Add('firewall', fw);   {noi18n}
  sec.Add('rebootPending', FileExists('/var/run/reboot-required'));   {noi18n}

  { nhóm quản trị: sudo / wheel / admin }
  arr := TJSONArray.Create;
  Result.Add('admins', arr);
  sl := TStringList.Create;
  parts := TStringList.Create;
  grp := TStringList.Create;
  try
    grp.Sorted := True;
    grp.Duplicates := dupIgnore;
    sl.Text := ReadSmall('/etc/group');   {noi18n}
    for i := 0 to sl.Count - 1 do
      if AnsiStartsStr('sudo:', sl[i]) or AnsiStartsStr('wheel:', sl[i]) or AnsiStartsStr('admin:', sl[i]) then   {noi18n}
      begin
        parts.Clear;
        ExtractStrings([','], [], PChar(Copy(sl[i], RPos(':', sl[i]) + 1, MaxInt)), parts);
        for j := 0 to parts.Count - 1 do
          if Trim(parts[j]) <> '' then
            grp.Add(Trim(parts[j]));
      end;
    for i := 0 to grp.Count - 1 do
      arr.Add(grp[i]);
    { người dùng đăng nhập được }
    arr := TJSONArray.Create;
    Result.Add('localUsers', arr);
    sl.Text := ReadSmall('/etc/passwd');   {noi18n}
    for i := 0 to sl.Count - 1 do
    begin
      parts.Clear;
      parts.StrictDelimiter := True;
      parts.Delimiter := ':';
      parts.DelimitedText := sl[i];
      if (parts.Count >= 7) and (StrToIntDef(parts[2], 0) >= 1000) and (StrToIntDef(parts[2], 0) < 60000) and
        (Pos('nologin', parts[6]) = 0) and (Pos('/false', parts[6]) = 0) then   {noi18n}
        arr.Add(parts[0]);
    end;
  finally
    sl.Free;
    parts.Free;
    grp.Free;
  end;
  Result.Add('shares', TJSONArray.Create);   {noi18n}
end;
{$ENDIF}

function SmartTr(const S: string): string;
begin
  Result := _(S);
end;

{ ổ cứng: S.M.A.R.T. qua tkit_smart (chép y nguyên từ tFolderAudit) – CHỈ ĐỌC; agent chạy dịch vụ (SYSTEM / root) nên đọc
  được; thiếu quyền / thiếu smartctl thì chỉ có tên ổ + "smartErr". Bỏ bảng thuộc tính cho gói gọn. TNK_NO_SMART=1 tắt. }
function SmartArray(const A: TDiskHealthArray; out FirstErr: string): TJSONArray;
var
  js: TJSONData;
  i: Integer;
  o: TJSONObject;
begin
  Result := TJSONArray.Create;
  FirstErr := '';
  js := GetJSON(SmartJson(A));
  try
    if (js is TJSONObject) and (TJSONObject(js).Find('disks') is TJSONArray) then   {noi18n}
      for i := 0 to TJSONObject(js).Arrays['disks'].Count - 1 do   {noi18n}
        if TJSONObject(js).Arrays['disks'][i] is TJSONObject then   {noi18n}
        begin
          o := TJSONObject(TJSONObject(js).Arrays['disks'][i]);   {noi18n}
          { ổ không đọc được S.M.A.R.T. (thiếu quyền, ổ ảo, thẻ nhớ) – không gửi, chỉ giữ lỗi đầu tiên }
          if not o.Get('smart_ok', False) and (o.Get('status', '') = 'unknown') then   {noi18n}
          begin
            if FirstErr = '' then
              FirstErr := o.Get('error', '');   {noi18n}
            Continue;
          end;
          o.Delete('attributes');   {noi18n}
          Result.Add(o.Clone);
        end;
  finally
    js.Free;
  end;
end;

procedure AddSmart(r: TJSONObject);
var
  err, err1: string;
  a: TJSONArray;
begin
  if SysUtils.GetEnvironmentVariable('TNK_NO_SMART') = '1' then   {noi18n}
    Exit;
  try
    a := SmartArray(SmartReadAll(err), err1);
    r.Add('smart', a);   {noi18n}
    if (err = '') and (a.Count = 0) then
      err := err1;
    if err <> '' then
      r.Add('smartErr', err);   {noi18n}
  except
    on E: Exception do
      r.Add('smartErr', E.Message);   {noi18n}
  end;
end;

function CollectInventory(const Site: string): TJSONObject;
var
  r: TJSONObject;
begin
  {$IFDEF WINDOWS}
  r := CollectWindows;
  {$ELSE}
  r := CollectUnix;
  {$ENDIF}
  if r = nil then
    r := TJSONObject.Create;
  r.Add('kind', INV_KIND);   {noi18n}
  r.Add('v', 1);   {noi18n}
  r.Add('id', MachineId);   {noi18n}
  r.Add('site', Site);   {noi18n}
  r.Add('agent', AppVersion);   {noi18n}
  r.Add('collected', DtIso(Now));   {noi18n}
  AddSmart(r);
  AddNetApps(r);
  {$IFDEF WINDOWS}
  AddPower(r);
  {$ENDIF}
  Result := r;
end;

{ ---------- mật mã ---------- }

{$IFDEF WINDOWS}
function RtlGenRandom(Buf: Pointer; Len: ULONG): ByteBool; stdcall; external 'advapi32.dll' name 'SystemFunction036';
{$ENDIF}

function RandomBytes(N: Integer): RawByteString;
{$IFDEF UNIX}
var
  fd: cint;
  got: Integer;
{$ENDIF}
var
  i: Integer;
begin
  SetLength(Result, N);
  if N = 0 then
    Exit;
  {$IFDEF WINDOWS}
  if RtlGenRandom(@Result[1], N) then
    Exit;
  {$ELSE}
  fd := fpOpen('/dev/urandom', O_RDONLY);   {noi18n}
  if fd >= 0 then
  begin
    got := fpRead(fd, Result[1], N);
    fpClose(fd);
    if got = N then
      Exit;
  end;
  {$ENDIF}
  raise Exception.Create('no secure random source');   {noi18n}
  for i := 1 to N do   // không tới đây
    Result[i] := #0;
end;

function NewInvToken: string;
const
  ALPHA = 'abcdefghjkmnpqrstuvwxyz23456789';  {noi18n}
var
  b: RawByteString;
  i: Integer;
begin
  b := RandomBytes(32);
  Result := '';
  for i := 1 to 32 do
  begin
    Result := Result + ALPHA[1 + Ord(b[i]) mod Length(ALPHA)];
    if (i mod 8 = 0) and (i < 32) then
      Result := Result + '-';
  end;
end;

function TokenKid(const Token: string): string;
begin
  Result := Copy(HexOf(Sha256Raw('tnk-kid:' + Trim(Token))), 1, 8);   {noi18n}
end;

procedure DeriveKeys(const Token: string; out EncKey, MacKey: RawByteString);
var
  k: RawByteString;
begin
  k := Hmac(apSha256, Trim(Token), 'tnk-inv-1');   {noi18n}
  EncKey := Copy(Hmac(apSha256, k, 'enc'), 1, 16);   {noi18n}
  MacKey := Hmac(apSha256, k, 'mac');   {noi18n}
end;

function Deflate(const S: RawByteString): RawByteString;
var
  dst: TStringStream;
  z: TCompressionStream;
begin
  dst := TStringStream.Create('');
  try
    z := TCompressionStream.Create(clDefault, dst);
    try
      if S <> '' then
        z.WriteBuffer(S[1], Length(S));
    finally
      z.Free;
    end;
    Result := dst.DataString;
  finally
    dst.Free;
  end;
end;

function Inflate(const S: RawByteString; MaxLen: Integer; out Ok: Boolean): RawByteString;
var
  src: TStringStream;
  z: TDecompressionStream;
  buf: array[0..65535] of Byte;
  n, total: Integer;
begin
  Result := '';
  Ok := False;
  src := TStringStream.Create(S);
  try
    z := TDecompressionStream.Create(src);
    try
      total := 0;
      repeat
        n := z.Read(buf, SizeOf(buf));
        if n > 0 then
        begin
          if total + n > MaxLen then
            Exit;
          SetLength(Result, total + n);
          Move(buf[0], Result[total + 1], n);
          Inc(total, n);
        end;
      until n <= 0;
      Ok := True;
    finally
      z.Free;
    end;
  except
    Ok := False;
  end;
  src.Free;
end;

function MacInput(const Kid, Id, Site: string; Ts: Int64; const Iv, Ct: RawByteString): RawByteString;
begin
  Result := 'v1|' + Kid + '|' + Id + '|' + Site + '|' + IntToStr(Ts) + '|' + Iv + Ct;   {noi18n}
end;

function SealReport(const Token: string; Report: TJSONObject): string;
var
  ek, mk, iv, ct: RawByteString;
  o: TJSONObject;
  id, site, kid: string;
  ts: Int64;
begin
  DeriveKeys(Token, ek, mk);
  iv := RandomBytes(16);
  ct := AesCfbEncrypt(ek, iv, Deflate(Report.AsJSON));
  id := Report.Get('id', '');   {noi18n}
  site := Report.Get('site', '');   {noi18n}
  kid := TokenKid(Token);
  ts := UnixNow;
  o := TJSONObject.Create;
  try
    o.Add('kind', 'tnk-inv-envelope');   {noi18n}
    o.Add('v', 1);   {noi18n}
    o.Add('kid', kid);   {noi18n}
    o.Add('id', id);   {noi18n}
    o.Add('site', site);   {noi18n}
    o.Add('ts', ts);   {noi18n}
    o.Add('iv', HexOf(iv));   {noi18n}
    o.Add('ct', EncodeStringBase64(ct));   {noi18n}
    o.Add('mac', HexOf(Hmac(apSha256, mk, MacInput(kid, id, site, ts, iv, ct))));   {noi18n}
    Result := o.AsJSON;
  finally
    o.Free;
  end;
end;

function PeekEnvelope(const Body: string; out Kid, Id, Site: string; out Ts: Int64): Boolean;
var
  d: TJSONData;
  o: TJSONObject;
begin
  Result := False;
  Kid := '';
  Id := '';
  Site := '';
  Ts := 0;
  d := nil;
  try
    d := GetJSON(Body);
    if d is TJSONObject then
    begin
      o := TJSONObject(d);
      Kid := o.Get('kid', '');   {noi18n}
      Id := o.Get('id', '');   {noi18n}
      Site := o.Get('site', '');   {noi18n}
      Ts := o.Get('ts', Int64(0));   {noi18n}
      Result := (o.Get('v', 0) = 1) and (Id <> '');   {noi18n}
    end;
  except
    Result := False;
  end;
  d.Free;
end;

function SameMac(const A, B: string): Boolean;
var
  i: Integer;
  x: Byte;
begin
  Result := Length(A) = Length(B);
  if not Result then
    Exit;
  x := 0;
  for i := 1 to Length(A) do
    x := x or (Ord(A[i]) xor Ord(B[i]));
  Result := x = 0;
end;

function OpenReport(const Token, Body: string; out Report: TJSONObject; out Err: string): Boolean;
var
  d, rd: TJSONData;
  o: TJSONObject;
  ek, mk, iv, ct, pt: RawByteString;
  ok: Boolean;
  kid, id, site: string;
  ts: Int64;
begin
  Result := False;
  Report := nil;
  Err := '';
  d := nil;
  try
    try
      d := GetJSON(Body);
    except
      Err := 'bad json';   {noi18n}
      Exit;
    end;
    if not (d is TJSONObject) then
    begin
      Err := 'bad envelope';   {noi18n}
      Exit;
    end;
    o := TJSONObject(d);
    kid := o.Get('kid', '');   {noi18n}
    id := o.Get('id', '');   {noi18n}
    site := o.Get('site', '');   {noi18n}
    ts := o.Get('ts', Int64(0));   {noi18n}
    iv := HexToRaw(o.Get('iv', ''));   {noi18n}
    ct := DecodeStringBase64(o.Get('ct', ''));   {noi18n}
    if (Length(iv) <> 16) or (ct = '') or (id = '') then
    begin
      Err := 'bad envelope';   {noi18n}
      Exit;
    end;
    DeriveKeys(Token, ek, mk);
    if not SameMac(LowerCase(o.Get('mac', '')), HexOf(Hmac(apSha256, mk, MacInput(kid, id, site, ts, iv, ct)))) then   {noi18n}
    begin
      Err := 'auth';   {noi18n}
      Exit;
    end;
    pt := Inflate(AesCfbDecrypt(ek, iv, ct), 32 * 1024 * 1024, ok);
    if not ok then
    begin
      Err := 'decompress';   {noi18n}
      Exit;
    end;
    try
      rd := GetJSON(pt);
    except
      rd := nil;
    end;
    if not (rd is TJSONObject) then
    begin
      rd.Free;
      Err := 'bad report';   {noi18n}
      Exit;
    end;
    Report := TJSONObject(rd);
    if (Report.Get('kind', '') <> INV_KIND) or (Report.Get('id', '') <> id) then   {noi18n}
    begin
      FreeAndNil(Report);
      Err := 'bad report';   {noi18n}
      Exit;
    end;
    { site trong vỏ đã được MAC bảo vệ – ghi đè cho thống nhất }
    Report.Strings['site'] := site;   {noi18n}
    Result := True;
  finally
    d.Free;
  end;
end;

{ ---------- gửi ---------- }

function ReportUrl(const Server: string): string;
begin
  Result := Trim(Server);
  if Result = '' then
    Exit;
  if Pos('://', Result) = 0 then
    Result := 'http://' + Result;   {noi18n}
  { chỉ có host[:cổng] → thêm cổng mặc định và đường dẫn }
  if Pos('/', Copy(Result, Pos('://', Result) + 3, MaxInt)) = 0 then
  begin
    if Pos(':', Copy(Result, Pos('://', Result) + 3, MaxInt)) = 0 then
      Result := Result + ':8770';   {noi18n}
    Result := Result + '/api/inv/report';   {noi18n}
  end;
end;

function HttpPostPlain(const Url, Body: string; TimeoutMs: Integer; out Status: Integer; out Resp, Err: string): Boolean;
var
  rest, hostport, path, host, req, data, chunk: string;
  port, p: Integer;
  ip: TIPv4;
  sk: TSock;
  closed: Boolean;
  t0: QWord;
begin
  Result := False;
  Status := 0;
  Resp := '';
  Err := '';
  rest := Copy(Url, 8, MaxInt);   // sau http://
  p := Pos('/', rest);
  if p = 0 then
  begin
    hostport := rest;
    path := '/';
  end
  else
  begin
    hostport := Copy(rest, 1, p - 1);
    path := Copy(rest, p, MaxInt);
  end;
  port := 80;
  host := hostport;
  if Pos(':', hostport) > 0 then
  begin
    host := Copy(hostport, 1, Pos(':', hostport) - 1);
    port := StrToIntDef(Copy(hostport, Pos(':', hostport) + 1, 6), 0);
  end;
  if (host = '') or (port <= 0) or (port > 65535) then
  begin
    Err := _('Địa chỉ máy nhận không hợp lệ');
    Exit;
  end;
  if not ResolveHost(host, ip) then
  begin
    Err := Format(_('Không phân giải được tên %s'), [host]);
    Exit;
  end;
  SockInit;
  sk := SockConnect(ip, port, Min(TimeoutMs, 10000));
  if sk = BAD_SOCK then
  begin
    Err := Format(_('Không kết nối được %s:%d (máy nhận chưa chạy / tường lửa chặn)'), [IpToStr(ip), port]);
    Exit;
  end;
  try
    req := 'POST ' + path + ' HTTP/1.1'#13#10 +   {noi18n}
      'Host: ' + hostport + #13#10 +   {noi18n}
      'User-Agent: tNetKit-agent/' + AppVersion + #13#10 +   {noi18n}
      'Content-Type: application/json'#13#10 +   {noi18n}
      'Content-Length: ' + IntToStr(Length(Body)) + #13#10 +   {noi18n}
      'Connection: close'#13#10#13#10;   {noi18n}
    if not SockSendAll(sk, req + Body) then
    begin
      Err := _('Gửi không được');
      Exit;
    end;
    data := '';
    t0 := GetTickCount64;
    repeat
      chunk := SockRecvAvail(sk, 1000, closed);
      data := data + chunk;
    until closed or (Length(data) > 1024 * 1024) or (GetTickCount64 - t0 > QWord(TimeoutMs));
    p := Pos(#13#10#13#10, data);
    if (Copy(data, 1, 5) <> 'HTTP/') or (p = 0) then   {noi18n}
    begin
      Err := _('Máy nhận trả lời không đúng');
      Exit;
    end;
    Status := StrToIntDef(Copy(data, 10, 3), 0);
    Resp := Copy(data, p + 4, MaxInt);
    Result := True;
  finally
    SockClose(sk);
  end;
end;

function HttpPost(const Url, Body: string; TimeoutMs: Integer; out Status: Integer; out Resp, Err: string): Boolean;
var
  curl, tmp, outp: string;
  p: Integer;
begin
  if AnsiStartsText('http://', Url) then   {noi18n}
    Exit(HttpPostPlain(Url, Body, TimeoutMs, Status, Resp, Err));
  Result := False;
  Status := 0;
  Resp := '';
  Err := '';
  if not AnsiStartsText('https://', Url) then   {noi18n}
  begin
    Err := _('Địa chỉ máy nhận không hợp lệ');
    Exit;
  end;
  curl := CurlExe;
  if curl = '' then
  begin
    Err := _('Cần curl để gửi qua HTTPS');
    Exit;
  end;
  tmp := SysUtils.GetTempFileName(GetTempDir(False), 'tnkinv');   {noi18n}
  try
    WriteText(tmp, Body);
    RunCapture(curl, ['-sS', '-m', IntToStr(Max(5, TimeoutMs div 1000)), '-H', 'Content-Type: application/json',   {noi18n}
      '--data-binary', '@' + tmp, '-w', #10'%{http_code}', Url], outp, TimeoutMs + 5000);   {noi18n}
  finally
    SysUtils.DeleteFile(tmp);
  end;
  outp := TrimRight(outp);
  p := RPos(#10, outp);
  Status := StrToIntDef(Copy(outp, p + 1, 3), 0);
  Resp := Copy(outp, 1, Max(0, p - 1));
  Result := Status > 0;
  if not Result then
    Err := Trim(outp);
end;

function PushOnce(const Cfg: TAgentCfg; out NextMin: Integer; out Err: string): Boolean;
var
  r: TJSONObject;
  body, resp, e2: string;
  st: Integer;
  d: TJSONData;
begin
  Result := False;
  NextMin := 0;
  Err := '';
  if (Trim(Cfg.Server) = '') or (Trim(Cfg.Token) = '') then
  begin
    Err := _('Chưa cấu hình máy nhận (server) và mã đăng ký (token)');
    Exit;
  end;
  r := CollectInventory(Cfg.Site);
  try
    body := SealReport(Cfg.Token, r);
  finally
    r.Free;
  end;
  if not HttpPost(ReportUrl(Cfg.Server), body, 30000, st, resp, e2) then
  begin
    Err := e2;
    Exit;
  end;
  case st of
    200:
      begin
        Result := True;
        try
          d := GetJSON(resp);
          if d is TJSONObject then
            NextMin := TJSONObject(d).Get('interval', 0);   {noi18n}
          d.Free;
        except
        end;
      end;
    401, 403: Err := _('Máy nhận từ chối: sai mã đăng ký hoặc máy này không được phép');
    409: Err := _('Máy nhận từ chối: đồng hồ máy này lệch quá 15 phút / gói gửi lại');
    402: Err := _('Máy nhận đã đủ số máy trạm của bản miễn phí – cần kích hoạt Pro trên máy nhận');
    413: Err := _('Báo cáo quá lớn');
    429: Err := _('Máy nhận đang bận (gửi quá nhiều) – thử lại sau');
  else
    Err := Format(_('Máy nhận trả lỗi HTTP %d'), [st]);
  end;
end;

{ ---------- phân tích ---------- }

function PlatformName(const P: string): string;
begin
  if P = 'windows' then   {noi18n}
    Result := 'Windows'   {noi18n}
  else if P = 'linux' then   {noi18n}
    Result := 'Linux'   {noi18n}
  else if P = 'macos' then   {noi18n}
    Result := 'macOS'   {noi18n}
  else
    Result := P;
end;

function LastPatchOf(R: TJSONObject): TDateTime;
var
  a: TJSONArray;
  i: Integer;
  d: TDateTime;
begin
  Result := IsoToDt(JStr(R, 'lastUpdate'));   {noi18n}
  a := JArr(R, 'hotfixes');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        d := IsoToDt(JStr(TJSONObject(a[i]), 'date'));   {noi18n}
        if d > Result then
          Result := d;
      end;
end;

function EndpointOf(R: TJSONObject): TEndpoint;
var
  a, ips: TJSONArray;
  i: Integer;
  o: TJSONObject;
  pct: Integer;
  osn, disp: string;
begin
  Result := Default(TEndpoint);
  Result.Issues := TStringList.Create;
  Result.Level := -1;
  Result.DiskMinPct := -1;
  Result.Id := JStr(R, 'id');   {noi18n}
  Result.Site := JStr(R, 'site');   {noi18n}
  Result.Name := JStr(R, 'host.name');   {noi18n}
  Result.Domain := JStr(R, 'host.domain');   {noi18n}
  Result.User := JStr(R, 'host.user');   {noi18n}
  Result.Maker := JStr(R, 'host.manufacturer');   {noi18n}
  Result.Model := JStr(R, 'host.model');   {noi18n}
  Result.Serial := JStr(R, 'host.serial');   {noi18n}
  Result.Cpu := JStr(R, 'host.cpu');   {noi18n}
  Result.RamGB := JNum(R, 'host.ramGB');   {noi18n}
  osn := JStr(R, 'os.name');   {noi18n}
  disp := JStr(R, 'os.display');   {noi18n}
  Result.Os := osn + IfThen(disp <> '', ' ' + disp, '');
  Result.OsBuild := JStr(R, 'os.build');   {noi18n}
  Result.Platform := JStr(R, 'os.platform');   {noi18n}
  Result.AgentVer := JStr(R, 'agent');   {noi18n}
  Result.FromIp := JStr(R, '_from');   {noi18n}
  Result.Recv := IsoToDt(JStr(R, '_recv'));   {noi18n}
  a := JArr(R, 'net');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        o := TJSONObject(a[i]);
        ips := JArr(o, 'ip');   {noi18n}
        if (Result.Ip = '') and (ips <> nil) and (ips.Count > 0) then
        begin
          Result.Ip := ips[0].AsString;
          Result.Mac := NormMac(JStr(o, 'mac'));   {noi18n}
        end;
      end;
  a := JArr(R, 'disks');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if (a[i] is TJSONObject) and (JNum(TJSONObject(a[i]), 'sizeGB') > 0) then   {noi18n}
      begin
        o := TJSONObject(a[i]);
        pct := Round(JNum(o, 'freeGB') * 100 / JNum(o, 'sizeGB'));   {noi18n}
        if (Result.DiskMinPct < 0) or (pct < Result.DiskMinPct) then
          Result.DiskMinPct := pct;
      end;
  Result.LastPatch := LastPatchOf(R);
  a := JArr(R, 'security.av');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if (a[i] is TJSONObject) and (JBool(TJSONObject(a[i]), 'on') = 1) then   {noi18n}
        Result.Av := Result.Av + IfThen(Result.Av <> '', ', ', '') + JStr(TJSONObject(a[i]), 'name');   {noi18n}
  if (Result.Av = '') and (JBool(R, 'security.defender.on') = 1) then   {noi18n}
    Result.Av := 'Microsoft Defender';   {noi18n}
  a := JArr(R, 'software');   {noi18n}
  if a <> nil then
    Result.SwCount := a.Count;
end;

procedure FreeEndpoints(var A: TEndpointArray);
var
  i: Integer;
begin
  for i := 0 to High(A) do
    A[i].Issues.Free;
  A := nil;
end;

procedure AddIssue(var E: TEndpoint; Level: Integer; const Code, Txt: string);
begin
  E.Issues.Add(IntToStr(Level) + '|' + Code + '|' + Txt);
  if Level > E.Level then
    E.Level := Level;
end;

function IssueText(const Line: string; out Level: Integer; out Code: string): string;
var
  p1, p2: Integer;
begin
  p1 := Pos('|', Line);
  p2 := PosEx('|', Line, p1 + 1);
  Level := StrToIntDef(Copy(Line, 1, p1 - 1), 0);
  Code := Copy(Line, p1 + 1, p2 - p1 - 1);
  Result := Copy(Line, p2 + 1, MaxInt);
end;

function IsPortable(Chassis: Integer): Boolean;
begin
  Result := (Chassis in [8, 9, 10, 14, 30, 31, 32]);
end;

{ câu ngắn cho một ổ: phát hiện nặng nhất, không có thì câu kết luận }
function SmartIssueText(o: TJSONObject): string;
var
  f: TJSONArray;
  k, best: Integer;
  lv: string;
begin
  Result := JStr(o, 'verdict');   {noi18n}
  f := JArr(o, 'findings');   {noi18n}
  best := 0;
  if f <> nil then
    for k := 0 to f.Count - 1 do
      if f[k] is TJSONObject then
      begin
        lv := JStr(TJSONObject(f[k]), 'level');   {noi18n}
        if (lv = 'bad') and (best < 2) then   {noi18n}
        begin
          best := 2;
          Result := JStr(TJSONObject(f[k]), 'text');   {noi18n}
        end
        else if (lv = 'caution') and (best < 1) then   {noi18n}
        begin
          best := 1;
          Result := JStr(TJSONObject(f[k]), 'text');   {noi18n}
        end;
      end;
  if Result = '' then
    Result := JStr(o, 'status_text');   {noi18n}
end;

procedure ComputeIssues(var E: TEndpoint; R: TJSONObject; S: TSettings);
var
  a: TJSONArray;
  i, pct, avAny, avOn, avOld: Integer;
  o, fw: TJSONObject;
  d: TJSONData;
  off: string;
  sig: TDateTime;
begin
  E.Issues.Clear;
  E.Level := -1;
  { mất liên lạc }
  if (S.InvOfflineHours > 0) and (E.Recv > 0) and (HoursBetween(Now, E.Recv) >= S.InvOfflineHours) then
  begin
    E.Offline := True;
    AddIssue(E, 1, 'offline', Format(_('Mất liên lạc: không gửi báo cáo từ %s'), [FormatDateTime('dd"/"mm hh:nn', E.Recv)]));   {noi18n}
  end;
  { ổ đĩa }
  a := JArr(R, 'disks');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if (a[i] is TJSONObject) and (JNum(TJSONObject(a[i]), 'sizeGB') > 0) then   {noi18n}
      begin
        o := TJSONObject(a[i]);
        pct := Round(JNum(o, 'freeGB') * 100 / JNum(o, 'sizeGB'));   {noi18n}
        if (S.InvDiskPct > 0) and (pct < S.InvDiskPct) then
          AddIssue(E, IfThen(pct < 5, 2, 1), 'disk', Format(_('Ổ %s sắp đầy: còn %s GB (%d%%)'),   {noi18n}
            [JStr(o, 'drive'), FormatFloat('0.#', JNum(o, 'freeGB')), pct]));   {noi18n}
      end;
  { sức khoẻ ổ cứng (S.M.A.R.T.) }
  a := JArr(R, 'smart');   {noi18n}
  if a <> nil then
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        o := TJSONObject(a[i]);
        pct := IfThen(JStr(o, 'status') = 'bad', 2, IfThen(JStr(o, 'status') = 'caution', 1, -1));   {noi18n}
        if pct >= 0 then
          AddIssue(E, pct, 'smart-' + IfThen(JStr(o, 'serial') <> '', JStr(o, 'serial'), JStr(o, 'model')),   {noi18n}
            Format(_('Ổ cứng %s: %s'), [Trim(JStr(o, 'model')), SmartIssueText(o)]));   {noi18n}
      end;
  { bản vá }
  if (S.InvPatchDays > 0) and (E.LastPatch > 0) and (DaysBetween(Now, E.LastPatch) > S.InvPatchDays) then
    AddIssue(E, 1, 'patch', Format(_('Chưa cập nhật bản vá %d ngày (lần cuối %s)'),   {noi18n}
      [DaysBetween(Now, E.LastPatch), FormatDateTime('dd"/"mm"/"yyyy', E.LastPatch)]));
  if JBool(R, 'security.rebootPending') = 1 then   {noi18n}
    AddIssue(E, 0, 'reboot', _('Đang chờ khởi động lại để hoàn tất cập nhật'));   {noi18n}
  { diệt virus (chỉ Windows báo được) }
  if E.Platform = 'windows' then   {noi18n}
  begin
    avAny := 0;
    avOn := 0;
    avOld := 0;
    a := JArr(R, 'security.av');   {noi18n}
    if a <> nil then
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          Inc(avAny);
          if JBool(TJSONObject(a[i]), 'on') = 1 then   {noi18n}
          begin
            Inc(avOn);
            if JBool(TJSONObject(a[i]), 'upToDate') = 0 then   {noi18n}
              Inc(avOld);
          end;
        end;
    if (avAny = 0) and (JBool(R, 'security.defender.on') >= 0) then   {noi18n}
    begin
      avAny := 1;
      avOn := Max(0, JBool(R, 'security.defender.on'));   {noi18n}
      sig := IsoToDt(JStr(R, 'security.defender.sig'));   {noi18n}
      if (avOn = 1) and (sig > 0) and (DaysBetween(Now, sig) > 7) then
        avOld := 1;
    end;
    if (avAny > 0) and (avOn = 0) then
      AddIssue(E, 2, 'av-off', _('Phần mềm diệt virus đang tắt'))   {noi18n}
    else if avOld > 0 then
      AddIssue(E, 1, 'av-old', _('Mẫu nhận diện virus đã cũ'));   {noi18n}
    if JBool(R, 'security.uac') = 0 then   {noi18n}
      AddIssue(E, 1, 'uac', _('UAC (kiểm soát tài khoản) đang tắt'));   {noi18n}
    if JBool(R, 'security.smb1') = 1 then   {noi18n}
      AddIssue(E, 1, 'smb1', _('SMBv1 (giao thức cũ, không an toàn) đang bật'));   {noi18n}
    if IsPortable(Round(JNum(R, 'host.chassis'))) and (JStr(R, 'security.bitlocker') = 'Off') then   {noi18n}
      AddIssue(E, 1, 'bitlocker', _('Máy xách tay chưa mã hoá ổ đĩa (BitLocker)'));   {noi18n}
  end;
  { tường lửa }
  d := R.FindPath('security.firewall');   {noi18n}
  if (d <> nil) and (d.JSONType = jtObject) then
  begin
    fw := TJSONObject(d);
    off := '';
    for i := 0 to fw.Count - 1 do
      if (fw.Items[i].JSONType = jtBoolean) and not fw.Items[i].AsBoolean then
        off := off + IfThen(off <> '', ', ', '') + fw.Names[i];
    if off <> '' then
      AddIssue(E, 1, 'fw-off', Format(_('Tường lửa đang tắt: %s'), [off]));   {noi18n}
  end;
end;

function SoftKey(O: TJSONObject): string;
begin
  Result := LowerCase(JStr(O, 'name'));   {noi18n}
end;

procedure AddChange(var A: TInvChangeArray; Level: Integer; const Code, Txt: string);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)].Level := Level;
  A[High(A)].Code := Code;
  A[High(A)].Text := Txt;
end;

procedure CollectNames(Arr: TJSONArray; L: TStringList; AsObj: Boolean);
var
  i: Integer;
begin
  L.Sorted := True;
  L.Duplicates := dupIgnore;
  if Arr = nil then
    Exit;
  for i := 0 to Arr.Count - 1 do
    if AsObj and (Arr[i] is TJSONObject) then
      L.Values[SoftKey(TJSONObject(Arr[i]))] := JStr(TJSONObject(Arr[i]), 'name') + #9 +   {noi18n}
        JStr(TJSONObject(Arr[i]), 'version')   {noi18n}
    else if not AsObj and not (Arr[i].JSONType in [jtObject, jtArray, jtNull]) then
      L.Add(Arr[i].AsString);
end;

function DiffReports(OldR, NewR: TJSONObject): TInvChangeArray;
var
  so, sn: TStringList;
  i, upd: Integer;
  k, v, nm: string;

  procedure Field(const Path, Lbl, Code: string; Level: Integer);
  var
    a, b: string;
  begin
    a := JStr(OldR, Path);
    b := JStr(NewR, Path);
    if (a <> '') and (b <> '') and (a <> b) then
      AddChange(Result, Level, Code, Format('%s: %s → %s', [Lbl, a, b]));   {noi18n}
  end;

begin
  Result := nil;
  if (OldR = nil) or (NewR = nil) then
    Exit;
  Field('host.name', _('Tên máy'), 'name', 1);   {noi18n}
  Field('host.serial', _('Số sê-ri'), 'hw', 1);   {noi18n}
  Field('host.model', _('Model'), 'hw', 1);   {noi18n}
  Field('host.cpu', 'CPU', 'hw', 1);   {noi18n}
  Field('host.ramGB', 'RAM (GB)', 'hw', 1);   {noi18n}
  Field('os.name', _('Hệ điều hành'), 'os', 0);   {noi18n}
  Field('os.build', _('Bản dựng hệ điều hành'), 'os', 0);   {noi18n}
  so := TStringList.Create;
  sn := TStringList.Create;
  try
    { nhóm quản trị }
    CollectNames(JArr(OldR, 'admins'), so, False);   {noi18n}
    CollectNames(JArr(NewR, 'admins'), sn, False);   {noi18n}
    if so.Count > 0 then
    begin
      for i := 0 to sn.Count - 1 do
        if so.IndexOf(sn[i]) < 0 then
          AddChange(Result, 2, 'admin+', Format(_('Thêm vào nhóm quản trị: %s'), [sn[i]]));   {noi18n}
      for i := 0 to so.Count - 1 do
        if sn.IndexOf(so[i]) < 0 then
          AddChange(Result, 0, 'admin-', Format(_('Rời nhóm quản trị: %s'), [so[i]]));   {noi18n}
    end;
    { ổ đĩa }
    so.Clear;
    sn.Clear;
    so.Sorted := False;
    sn.Sorted := False;
    { phần mềm }
    so.Clear;
    sn.Clear;
    CollectNames(JArr(OldR, 'software'), so, True);   {noi18n}
    CollectNames(JArr(NewR, 'software'), sn, True);   {noi18n}
    upd := 0;
    if so.Count > 0 then
    begin
      for i := 0 to sn.Count - 1 do
      begin
        k := sn.Names[i];
        v := sn.ValueFromIndex[i];
        nm := Copy(v, 1, Pos(#9, v) - 1);
        if so.IndexOfName(k) < 0 then
          AddChange(Result, 0, 'sw+', Format(_('Cài mới: %s %s'), [nm, Copy(v, Pos(#9, v) + 1, MaxInt)]))   {noi18n}
        else if so.Values[k] <> v then
          Inc(upd);
      end;
      for i := 0 to so.Count - 1 do
        if sn.IndexOfName(so.Names[i]) < 0 then
        begin
          v := so.ValueFromIndex[i];
          AddChange(Result, 0, 'sw-', Format(_('Gỡ bỏ: %s'), [Copy(v, 1, Pos(#9, v) - 1)]));   {noi18n}
        end;
      if upd > 0 then
        AddChange(Result, 0, 'sw~', Format(_('Cập nhật phiên bản %d phần mềm'), [upd]));   {noi18n}
    end;
  finally
    so.Free;
    sn.Free;
  end;
end;

function GbText(V: Double): string;
begin
  Result := FormatFloat('0.#', V) + ' GB';   {noi18n}
end;

function InventoryText(R: TJSONObject): string;
var
  sl: TStringList;
  a, b: TJSONArray;
  i, j: Integer;
  o: TJSONObject;
  ln: string;
  d: TJSONData;

  procedure Kv(const K, V: string);
  begin
    if Trim(V) <> '' then
      sl.Add('  ' + K + ': ' + V);
  end;

  function Join(Arr: TJSONArray): string;
  var
    x: Integer;
  begin
    Result := '';
    if Arr <> nil then
      for x := 0 to Arr.Count - 1 do
        if not (Arr[x].JSONType in [jtObject, jtArray, jtNull]) then
          Result := Result + IfThen(Result <> '', ', ', '') + Arr[x].AsString;
  end;

begin
  sl := TStringList.Create;
  try
    sl.Add(_('MÁY'));
    Kv(_('Tên máy'), JStr(R, 'host.name'));   {noi18n}
    Kv(_('Miền / nhóm'), JStr(R, 'host.domain'));   {noi18n}
    Kv(_('Người đang đăng nhập'), JStr(R, 'host.user'));   {noi18n}
    Kv(_('Hãng / model'), Trim(JStr(R, 'host.manufacturer') + ' ' + JStr(R, 'host.model')));   {noi18n}
    Kv(_('Số sê-ri'), JStr(R, 'host.serial'));   {noi18n}
    Kv('BIOS', JStr(R, 'host.bios'));   {noi18n}
    Kv('CPU', Format('%s (%s/%s)', [JStr(R, 'host.cpu'), JStr(R, 'host.cores'), JStr(R, 'host.threads')]));   {noi18n}
    Kv('RAM', GbText(JNum(R, 'host.ramGB')));   {noi18n}
    Kv(_('Hệ điều hành'), Trim(JStr(R, 'os.name') + ' ' + JStr(R, 'os.display')) + ' · ' + JStr(R, 'os.build') + ' · ' +   {noi18n}
      JStr(R, 'os.arch'));   {noi18n}
    Kv(_('Cài đặt lúc'), JStr(R, 'os.installed'));   {noi18n}
    Kv(_('Khởi động lúc'), JStr(R, 'os.boot'));   {noi18n}
    Kv(_('Chi nhánh'), JStr(R, 'site'));   {noi18n}
    Kv(_('Phiên bản agent'), JStr(R, 'agent'));   {noi18n}
    Kv(_('Gửi từ IP'), JStr(R, '_from'));   {noi18n}
    a := JArr(R, 'disks');   {noi18n}
    if (a <> nil) and (a.Count > 0) then
    begin
      sl.Add('');
      sl.Add(_('Ổ ĐĨA'));
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          o := TJSONObject(a[i]);
          sl.Add(Format('  %s  %s  ' + _('trống %s / %s'), [JStr(o, 'drive'), JStr(o, 'fs'),   {noi18n}
            GbText(JNum(o, 'freeGB')), GbText(JNum(o, 'sizeGB'))]));   {noi18n}
        end;
    end;
    a := JArr(R, 'smart');   {noi18n}
    if ((a <> nil) and (a.Count > 0)) or (JStr(R, 'smartErr') <> '') then   {noi18n}
    begin
      sl.Add('');
      sl.Add(_('SỨC KHOẺ Ổ CỨNG (S.M.A.R.T.)'));
      if a <> nil then
        for i := 0 to a.Count - 1 do
          if a[i] is TJSONObject then
          begin
            o := TJSONObject(a[i]);
            sl.Add(Format('  %s · %s · %s · %s', [Trim(JStr(o, 'model')), JStr(o, 'type'),   {noi18n}
              SmartFmtBytes(Round(JNum(o, 'size_bytes'))), JStr(o, 'status_text')]) +   {noi18n}
              IfThen(JNum(o, 'temperature_c') > 0, Format(' · %.0f °C', [JNum(o, 'temperature_c')]), '') +   {noi18n}
              IfThen(JNum(o, 'power_on_hours') > 0, ' · ' + SmartFmtHours(Round(JNum(o, 'power_on_hours'))), '') +   {noi18n}
              IfThen(JNum(o, 'life_left_pct') > 0, Format(' · ' + _('còn %.0f%% tuổi thọ'), [JNum(o, 'life_left_pct')]), ''));   {noi18n}
            if JStr(o, 'verdict') <> '' then   {noi18n}
              sl.Add('    ' + JStr(o, 'verdict'));   {noi18n}
          end;
      if JStr(R, 'smartErr') <> '' then   {noi18n}
        sl.Add('  ' + JStr(R, 'smartErr'));   {noi18n}
    end;
    if R.Find('power') is TJSONObject then   {noi18n}
    begin
      o := TJSONObject(R.Find('power'));   {noi18n}
      sl.Add('');
      sl.Add(_('NGUỒN & ĐÁNH THỨC'));
      sl.Add('  ' + Format(_('Ngủ đông: %s · Hẹn giờ đánh thức (cắm sạc): %s · Fast Startup: %s'),
        [IfThen(o.Get('hibernate', False), _('Bật'), _('Tắt')), WakeTimerText(o.Get('wakeTimersAC', -1)),   {noi18n}
         IfThen(o.Get('fastStartup', -1) = 1, _('Bật'), IfThen(o.Get('fastStartup', -1) = 0, _('Tắt'), _('Không rõ')))]));   {noi18n}
      if JStr(o, 'lastWake') <> '' then   {noi18n}
        sl.Add('  ' + Format(_('Lần dậy gần nhất: %s – %s'), [FormatDateTime('dd"/"mm hh:nn', IsoToDt(JStr(o, 'lastWake'))),   {noi18n}
          JStr(o, 'lastWakeSource')]));   {noi18n}
    end;
    a := JArr(R, 'netapps');   {noi18n}
    if ((a <> nil) and (a.Count > 0)) or (JStr(R, 'netErr') <> '') then   {noi18n}
    begin
      sl.Add('');
      sl.Add(Format(_('ỨNG DỤNG DÙNG MẠNG NHIỀU (từ %s)'), [FormatDateTime('dd"/"mm hh:nn', IsoToDt(JStr(R, 'netSince')))]));   {noi18n}
      if a <> nil then
        for i := 0 to a.Count - 1 do
          if a[i] is TJSONObject then
          begin
            o := TJSONObject(a[i]);
            sl.Add(Format('  %-28s ' + _('gửi %s · nhận %s'), [JStr(o, 'app'), HumanBytes(Round(JNum(o, 'sent'))),   {noi18n}
              HumanBytes(Round(JNum(o, 'recv')))]));   {noi18n}
          end;
      if JStr(R, 'netErr') <> '' then   {noi18n}
        sl.Add('  ' + JStr(R, 'netErr'));   {noi18n}
    end;
    a := JArr(R, 'net');   {noi18n}
    if (a <> nil) and (a.Count > 0) then
    begin
      sl.Add('');
      sl.Add(_('CARD MẠNG'));
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          o := TJSONObject(a[i]);
          sl.Add(Format('  %s · %s · IP %s · GW %s · DNS %s%s', [JStr(o, 'name'), NormMac(JStr(o, 'mac')),   {noi18n}
            Join(JArr(o, 'ip')), Join(JArr(o, 'gw')), Join(JArr(o, 'dns')),   {noi18n}
            IfThen(JBool(o, 'dhcp') = 1, ' · DHCP', '')]));   {noi18n}
        end;
    end;
    sl.Add('');
    sl.Add(_('BẢO VỆ'));
    a := JArr(R, 'security.av');   {noi18n}
    if a <> nil then
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
          Kv(_('Diệt virus'), JStr(TJSONObject(a[i]), 'name') + ' – ' +   {noi18n}
            IfThen(JBool(TJSONObject(a[i]), 'on') = 1, _('đang bật'), _('đang tắt')) +   {noi18n}
            IfThen(JBool(TJSONObject(a[i]), 'upToDate') = 0, ' · ' + _('mẫu nhận diện cũ'), ''));   {noi18n}
    if JBool(R, 'security.defender.on') >= 0 then   {noi18n}
      Kv('Microsoft Defender', IfThen(JBool(R, 'security.defender.on') = 1, _('đang bật'), _('đang tắt')) +   {noi18n}
        ' · ' + _('mẫu nhận diện') + ' ' + JStr(R, 'security.defender.sig'));   {noi18n}
    d := R.FindPath('security.firewall');   {noi18n}
    if (d <> nil) and (d.JSONType = jtObject) then
    begin
      ln := '';
      for i := 0 to TJSONObject(d).Count - 1 do
        ln := ln + IfThen(ln <> '', ' · ', '') + TJSONObject(d).Names[i] + ' ' +
          IfThen(TJSONObject(d).Items[i].AsBoolean, _('bật'), _('tắt'));
      Kv(_('Tường lửa'), ln);
    end;
    Kv('BitLocker', JStr(R, 'security.bitlocker'));   {noi18n}
    if JBool(R, 'security.uac') >= 0 then   {noi18n}
      Kv('UAC', IfThen(JBool(R, 'security.uac') = 1, _('bật'), _('tắt')));   {noi18n}
    if JBool(R, 'security.rdp') >= 0 then   {noi18n}
      Kv(_('Remote Desktop'), IfThen(JBool(R, 'security.rdp') = 1, _('bật'), _('tắt')));   {noi18n}
    if JBool(R, 'security.smb1') >= 0 then   {noi18n}
      Kv('SMBv1', IfThen(JBool(R, 'security.smb1') = 1, _('bật'), _('tắt')));   {noi18n}
    if LastPatchOf(R) > 0 then
      Kv(_('Cập nhật gần nhất'), FormatDateTime('dd"/"mm"/"yyyy', LastPatchOf(R)));
    Kv(_('Nhóm quản trị máy'), Join(JArr(R, 'admins')));   {noi18n}
    Kv(_('Tài khoản cục bộ'), Join(JArr(R, 'localUsers')));   {noi18n}
    a := JArr(R, 'shares');   {noi18n}
    if (a <> nil) and (a.Count > 0) then
    begin
      sl.Add('');
      sl.Add(_('THƯ MỤC CHIA SẺ'));
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
          sl.Add(Format('  \\%s\%s  →  %s', [JStr(R, 'host.name'), JStr(TJSONObject(a[i]), 'name'),   {noi18n}
            JStr(TJSONObject(a[i]), 'path')]));   {noi18n}
    end;
    a := JArr(R, 'hotfixes');   {noi18n}
    if (a <> nil) and (a.Count > 0) then
    begin
      sl.Add('');
      sl.Add(Format(_('BẢN VÁ (%d)'), [a.Count]));
      ln := '';
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
          ln := ln + IfThen(ln <> '', ', ', '') + JStr(TJSONObject(a[i]), 'id');   {noi18n}
      sl.Add('  ' + ln);
    end;
    b := JArr(R, 'software');   {noi18n}
    if b <> nil then
    begin
      sl.Add('');
      sl.Add(Format(_('PHẦN MỀM (%d)'), [b.Count]));
      for j := 0 to b.Count - 1 do
        if b[j] is TJSONObject then
        begin
          o := TJSONObject(b[j]);
          sl.Add('  ' + JStr(o, 'name') + '  ' + JStr(o, 'version') +   {noi18n}
            IfThen(JStr(o, 'publisher') <> '', '  · ' + JStr(o, 'publisher'), ''));   {noi18n}
        end;
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

{ ---------- dữ liệu mẫu ---------- }

function DemoReports: TJSONArray;
const
  NAMES: array[0..8] of string = ('PC-KETOAN-01', 'PC-KETOAN-02', 'LT-GIAMDOC', 'PC-LETAN', 'SRV-FILE01',   {noi18n}
    'PC-KYTHUAT-03', 'LT-SALE-05', 'PC-KHO-01', 'SRV-BACKUP');   {noi18n}
  USERS: array[0..8] of string = ('CONGTY\ketoan1', 'CONGTY\ketoan2', 'CONGTY\giamdoc', 'CONGTY\letan', '',   {noi18n}
    'CONGTY\kythuat3', 'CONGTY\sale5', 'CONGTY\kho', '');   {noi18n}
  SITES: array[0..8] of string = ('HQ', 'HQ', 'HQ', 'HQ', 'HQ', 'HQ', 'BR-DN', 'BR-DN', 'BR-DN');   {noi18n}
  MODELS: array[0..8] of string = ('OptiPlex 7010', 'OptiPlex 7010', 'ThinkPad X1 Carbon', 'ProDesk 400 G7',   {noi18n}
    'PowerEdge T150', 'OptiPlex 5090', 'Latitude 5440', 'ProDesk 400 G7', 'Ubuntu Server');   {noi18n}
  SW: array[0..9] of string = ('Microsoft 365 Apps', 'Google Chrome', 'Mozilla Firefox', '7-Zip', 'Zalo',   {noi18n}
    'Foxit PDF Reader', 'MISA SME', 'UltraViewer', 'TeamViewer', 'Notepad++');   {noi18n}
var
  i, k: Integer;
  r, h, os, sec, o, fw: TJSONObject;
  a, ips: TJSONArray;
  sd: TDiskHealthArray;
  err1: string;
begin
  Result := TJSONArray.Create;
  sd := SmartDemo;
  for i := 0 to 8 do
  begin
    r := TJSONObject.Create;
    r.Add('kind', INV_KIND);   {noi18n}
    r.Add('v', 1);   {noi18n}
    r.Add('id', Format('demo%.2d', [i]));   {noi18n}
    r.Add('site', SITES[i]);   {noi18n}
    r.Add('agent', AppVersion);   {noi18n}
    r.Add('collected', DtIso(IncMinute(Now, -i * 23)));   {noi18n}
    h := TJSONObject.Create;
    h.Add('name', NAMES[i]);   {noi18n}
    h.Add('domain', IfThen(i = 8, '', 'congty.local'));   {noi18n}
    h.Add('inDomain', i <> 8);   {noi18n}
    h.Add('user', USERS[i]);   {noi18n}
    h.Add('manufacturer', IfThen(Pos('ThinkPad', MODELS[i]) > 0, 'Lenovo',   {noi18n}
      IfThen(Pos('ProDesk', MODELS[i]) > 0, 'HP', 'Dell Inc.')));   {noi18n}
    h.Add('model', MODELS[i]);   {noi18n}
    h.Add('serial', Format('DEMO%.4d', [1000 + i * 7]));   {noi18n}
    h.Add('bios', '1.' + IntToStr(10 + i) + '.0');   {noi18n}
    h.Add('cpu', IfThen(i in [4, 8], 'Intel(R) Xeon(R) E-2314 CPU @ 2.80GHz', 'Intel(R) Core(TM) i5-12500'));   {noi18n}
    h.Add('cores', IfThen(i in [4, 8], 4, 6));   {noi18n}
    h.Add('threads', IfThen(i in [4, 8], 4, 12));   {noi18n}
    h.Add('ramGB', IfThen(i in [4, 8], 32.0, IfThen(i = 2, 16.0, 8.0)));   {noi18n}
    h.Add('chassis', IfThen(i in [2, 6], 10, 3));   {noi18n}
    r.Add('host', h);   {noi18n}
    os := TJSONObject.Create;
    if i = 8 then
    begin
      os.Add('platform', 'linux');   {noi18n}
      os.Add('name', 'Ubuntu 24.04.1 LTS');   {noi18n}
      os.Add('build', '6.8.0-45-generic');   {noi18n}
    end
    else
    begin
      os.Add('platform', 'windows');   {noi18n}
      os.Add('name', IfThen(i = 4, 'Microsoft Windows Server 2022 Standard', IfThen(i = 7, 'Microsoft Windows 10 Pro',   {noi18n}
        'Microsoft Windows 11 Pro')));   {noi18n}
      os.Add('display', IfThen(i = 7, '22H2', IfThen(i = 4, '', '24H2')));   {noi18n}
      os.Add('build', IfThen(i = 7, '19045.5131', IfThen(i = 4, '20348.2849', '26100.2454')));   {noi18n}
    end;
    os.Add('arch', '64-bit');   {noi18n}
    os.Add('installed', DtIso(IncDay(Now, -400 - i * 30)));   {noi18n}
    os.Add('boot', DtIso(IncHour(Now, -5 - i * 11)));   {noi18n}
    r.Add('os', os);   {noi18n}
    a := TJSONArray.Create;
    o := TJSONObject.Create;
    o.Add('drive', IfThen(i = 8, '/', 'C:'));   {noi18n}
    o.Add('fs', IfThen(i = 8, 'ext4', 'NTFS'));   {noi18n}
    o.Add('sizeGB', IfThen(i in [4, 8], 930.0, 237.5));   {noi18n}
    o.Add('freeGB', IfThen(i = 1, 9.8, IfThen(i = 4, 61.2, 96.4 - i * 4)));   {noi18n}
    a.Add(o);
    r.Add('disks', a);   {noi18n}
    a := TJSONArray.Create;
    o := TJSONObject.Create;
    o.Add('name', IfThen(i in [2, 6], 'Intel(R) Wi-Fi 6E AX211', 'Realtek PCIe GbE Family Controller'));   {noi18n}
    o.Add('mac', Format('00:00:5E:00:53:%.2X', [$20 + i]));   {noi18n}
    ips := TJSONArray.Create;
    ips.Add(Format('192.168.1.%d', [20 + i * 3]));   {noi18n}
    o.Add('ip', ips);   {noi18n}
    ips := TJSONArray.Create;
    ips.Add('192.168.1.1');   {noi18n}
    o.Add('gw', ips);   {noi18n}
    ips := TJSONArray.Create;
    ips.Add('192.168.1.5');   {noi18n}
    o.Add('dns', ips);   {noi18n}
    o.Add('dhcp', not (i in [4, 8]));   {noi18n}
    a.Add(o);
    r.Add('net', a);   {noi18n}
    a := TJSONArray.Create;
    for k := 0 to 9 do
      if (i = 8) or ((k + i) mod 4 <> 3) then
      begin
        o := TJSONObject.Create;
        o.Add('name', SW[k]);   {noi18n}
        o.Add('version', Format('%d.%d', [k + 1, i]));   {noi18n}
        o.Add('publisher', '');   {noi18n}
        o.Add('installed', '');   {noi18n}
        a.Add(o);
      end;
    r.Add('software', a);   {noi18n}
    a := TJSONArray.Create;
    if i <> 8 then
    begin
      o := TJSONObject.Create;
      o.Add('id', 'KB5048667');   {noi18n}
      o.Add('date', DtIso(IncDay(Now, IfThen(i = 7, -80, -6 - i))));   {noi18n}
      a.Add(o);
    end;
    r.Add('hotfixes', a);   {noi18n}
    if i = 8 then
      r.Add('lastUpdate', DtIso(IncDay(Now, -3)));   {noi18n}
    sec := TJSONObject.Create;
    a := TJSONArray.Create;
    if i <> 8 then
    begin
      o := TJSONObject.Create;
      o.Add('name', 'Windows Defender');   {noi18n}
      o.Add('on', i <> 5);   {noi18n}
      o.Add('upToDate', True);   {noi18n}
      a.Add(o);
    end;
    sec.Add('av', a);   {noi18n}
    fw := TJSONObject.Create;
    if i = 8 then
      fw.Add('ufw', True)   {noi18n}
    else
    begin
      fw.Add('Domain', True);   {noi18n}
      fw.Add('Private', i <> 3);   {noi18n}
      fw.Add('Public', True);   {noi18n}
    end;
    sec.Add('firewall', fw);   {noi18n}
    if i <> 8 then
    begin
      sec.Add('bitlocker', IfThen(i = 6, 'Off', 'On'));   {noi18n}
      sec.Add('uac', True);   {noi18n}
      sec.Add('rdp', i in [4, 5]);   {noi18n}
      sec.Add('smb1', False);   {noi18n}
    end;
    sec.Add('rebootPending', i = 0);   {noi18n}
    r.Add('security', sec);   {noi18n}
    a := TJSONArray.Create;
    a.Add(IfThen(i = 8, 'admin', NAMES[i] + '\Administrator'));   {noi18n}
    if i <> 8 then
      a.Add('CONGTY\Domain Admins');   {noi18n}
    r.Add('admins', a);   {noi18n}
    r.Add('localUsers', TJSONArray.Create);   {noi18n}
    a := TJSONArray.Create;
    if i = 4 then
    begin
      o := TJSONObject.Create;
      o.Add('name', 'KeToan');   {noi18n}
      o.Add('path', 'D:\Share\KeToan');   {noi18n}
      a.Add(o);
      o := TJSONObject.Create;
      o.Add('name', 'Chung');   {noi18n}
      o.Add('path', 'D:\Share\Chung');   {noi18n}
      a.Add(o);
    end;
    r.Add('shares', a);   {noi18n}
    if Length(sd) > 0 then
    begin
      a := SmartArray(Copy(sd, i mod Length(sd), 1), err1);
      r.Add('smart', a);   {noi18n}
    end;
    o := TJSONObject.Create;
    o.Add('hibernate', i <> 3);   {noi18n}
    o.Add('modernStandby', i mod 2 = 0);   {noi18n}
    o.Add('wakeTimersAC', IfThen(i = 4, 0, 1));   {noi18n}
    o.Add('fastStartup', IfThen(i < 5, 1, 0));   {noi18n}
    o.Add('rtcWake', 5);   {noi18n}
    o.Add('lastWake', DtIso(IncHour(Now, -8 - i)));   {noi18n}
    o.Add('lastWakeSource', IfThen(i = 1, 'Device -Intel(R) Ethernet Connection I219-V', 'Power Button'));   {noi18n}
    r.Add('power', o);   {noi18n}
    if i < 6 then
    begin
      a := TJSONArray.Create;
      o := TJSONObject.Create;
      o.Add('app', IfThen(i = 2, 'steam.exe', 'chrome.exe'));   {noi18n}
      o.Add('sent', 40000000 + i * 7000000);   {noi18n}
      o.Add('recv', IfThen(i = 2, 9600000000, 820000000 + i * 90000000));   {noi18n}
      a.Add(o);
      o := TJSONObject.Create;
      o.Add('app', 'OneDrive.exe');   {noi18n}
      o.Add('sent', 310000000 + i * 25000000);   {noi18n}
      o.Add('recv', 12000000);   {noi18n}
      a.Add(o);
      o := TJSONObject.Create;
      o.Add('app', 'Teams.exe');   {noi18n}
      o.Add('sent', 95000000);   {noi18n}
      o.Add('recv', 140000000);   {noi18n}
      a.Add(o);
      r.Add('netapps', a);   {noi18n}
      r.Add('netSince', DtIso(IncHour(Now, -1)));   {noi18n}
    end;
    r.Add('_recv', DtIso(IfThen(i = 7, IncHour(Now, -90), IncMinute(Now, -i * 23))));   {noi18n}
    r.Add('_from', Format('192.168.1.%d', [20 + i * 3]));   {noi18n}
    Result.Add(r);
  end;
end;

initialization
  SmartTranslate := @SmartTr;

end.
