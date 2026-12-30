{ tNetKit – Chấm điểm cấu hình theo chuẩn (Kho thiết bị › Sao lưu cấu hình): phân tích BẢN SAO LƯU ĐÃ CÓ – không kết nối thiết bị.
  Tự nhận dạng họ cấu hình: Cisco IOS / IOS-XE và cú pháp giống IOS · MikroTik RouterOS (/export) · HPE / Aruba ProCurve
  (ArubaOS-Switch) · Juniper Junos dạng "set" (show configuration | display set). Họ khác (FortiOS, Junos phân cấp…) → "chưa hỗ trợ".
  Mỗi quy tắc: mức (cao / trung bình / thấp / thông tin), tham chiếu – CIS Benchmark (chỉ ghi tên nhóm mục, không chép văn bản CIS;
  họ không có CIS Benchmark thì ghi tài liệu bảo mật của hãng) + NIST SP 800-53 Rev. 5 (control), bằng chứng là dòng cấu hình đã
  che mật khẩu / community (MaskSecrets), cách sửa mẫu (địa chỉ ví dụ dải tài liệu 192.0.2.0/24 – RFC 5737).
  Điểm 0–100 = tỉ lệ trọng số quy tắc đạt (cao 10 · trung bình 5 · thấp 2 · thông tin 0); còn mục mức cao chưa đạt thì tối đa 74
  (hạng C). Hạng theo GradeOf của Kiểm tra bảo mật. Một số giá trị mặc định của hãng KHÔNG hiện trong bản sao lưu (VD RouterOS /export
  chỉ ghi giá trị khác mặc định, ProCurve bật Telnet mặc định) – quy tắc dựa trên mặc định đó và ghi rõ trong bằng chứng. Không LCL. }
unit tnk_cfgaudit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_cfgbak;

type
  TCfgFamily = (cfUnknown, cfIos, cfRouterOs, cfProCurve, cfJunos);
  TCfgSev = (csInfo, csLow, csMed, csHigh);

  TCfgCheck = record
    Id: string;
    Sev: TCfgSev;
    Pass: Boolean;
    Title: string;          // tên quy tắc (điều cần đạt)
    Why: string;            // vì sao quan trọng / phát hiện được gì
    Evidence: string;       // dòng cấu hình đã che, mỗi dòng "  12: …"
    Fix: string;            // lệnh mẫu
    Cis, Nist: string;
  end;
  TCfgChecks = array of TCfgCheck;

  TCfgAudit = record
    Family: TCfgFamily;
    Note: string;           // chưa hỗ trợ: lý do / gợi ý
    Score: Integer;         // -1 = chưa hỗ trợ
    Grade: string;
    Checks: TCfgChecks;
    Fails: array[TCfgSev] of Integer;
  end;

  TCfgScorePoint = record
    When: TDateTime;
    Score: Integer;
    Grade: string;
  end;
  TCfgScorePoints = array of TCfgScorePoint;

function DetectCfgFamily(const Text: string; out Hint: string): TCfgFamily;
function AuditConfig(const Text: string): TCfgAudit;
function CfgFamilyName(F: TCfgFamily): string;
function CfgSevName(S: TCfgSev): string;
{ điểm theo phiên bản (mới nhất trước), tối đa MaxVers bản – đọc nội dung từng bản }
function CfgScoreHistory(var D: TCfgDev; MaxVers: Integer): TCfgScorePoints;
function CfgScoreHistoryText(const P: TCfgScorePoints): string;
{ báo cáo chữ; ShowPass = liệt kê cả quy tắc đạt }
function CfgAuditText(const A: TCfgAudit; const Title: string; ShowPass: Boolean): string;
function CfgAuditObj(const A: TCfgAudit): TJSONObject;
function CfgAuditSummary(const A: TCfgAudit): string;

implementation

uses
  StrUtils, Math, tnk_i18n, tnk_secaudit;

const
  SEV_W: array[TCfgSev] of Integer = (0, 2, 5, 10);
  HIGH_CAP = 74;

  NIST_PLAIN = 'AC-17(2), SC-8';      {noi18n}
  NIST_SNMPDEF = 'IA-5, CM-6';        {noi18n}
  NIST_RW = 'AC-3, AC-6';             {noi18n}
  NIST_ACL = 'AC-3, SC-7';            {noi18n}
  NIST_NTP = 'AU-8, SC-45';           {noi18n}
  NIST_LOG = 'AU-6, AU-9(2)';         {noi18n}
  NIST_PW = 'IA-5(1)';                {noi18n}
  NIST_BANNER = 'AC-8';               {noi18n}
  NIST_TMO = 'AC-12, SC-10';          {noi18n}
  NIST_MGMT = 'AC-17, SC-7';          {noi18n}
  NIST_AAA = 'AC-2, IA-2';            {noi18n}
  NIST_SVC = 'CM-7';                  {noi18n}

  CIS_IOS = 'CIS Cisco IOS Benchmark – ';  {noi18n}
  CIS_JN = 'CIS Juniper OS Benchmark – ';  {noi18n}

function CisRos: string;
begin
  Result := _('Không có CIS Benchmark cho RouterOS – tài liệu hãng: MikroTik "Securing your router"');
end;

function CisPc: string;
begin
  Result := _('Không có CIS Benchmark cho ProCurve – tài liệu hãng: HPE ArubaOS-Switch Access Security Guide');
end;

function CfgFamilyName(F: TCfgFamily): string;
begin
  case F of
    cfIos: Result := 'Cisco IOS / IOS-XE (IOS-like)';  {noi18n}
    cfRouterOs: Result := 'MikroTik RouterOS (/export)';  {noi18n}
    cfProCurve: Result := 'HPE / Aruba ProCurve (ArubaOS-Switch)';  {noi18n}
    cfJunos: Result := 'Juniper Junos (set)';  {noi18n}
  else
    Result := _('chưa hỗ trợ');
  end;
end;

function CfgSevName(S: TCfgSev): string;
begin
  case S of
    csHigh: Result := _('Cao');
    csMed: Result := _('Trung bình');
    csLow: Result := _('Thấp');
  else
    Result := _('Thông tin');
  end;
end;

{ ---------------------------------------------------------------- nhận dạng }

function DetectCfgFamily(const Text: string; out Hint: string): TCfgFamily;
var
  L: TStringList;
  i, slash, sets, ios, pc, brace, n: Integer;
  t, lo: string;
begin
  Result := cfUnknown;
  Hint := '';
  L := TStringList.Create;
  try
    L.Text := Text;
    slash := 0;
    sets := 0;
    ios := 0;
    pc := 0;
    brace := 0;
    n := 0;
    for i := 0 to L.Count - 1 do
    begin
      t := Trim(L[i]);
      if t = '' then
        Continue;
      lo := LowerCase(t);
      if (Pos('by routeros', lo) > 0) and StartsStr('#', lo) then
        Inc(slash, 50);
      if (lo[1] = '#') or (lo[1] = '!') or (lo[1] = ';') then
      begin
        if StartsStr('#config-version=', lo) then  {noi18n}
          Hint := _('FortiGate (FortiOS) – chưa hỗ trợ chấm điểm.');
        if (lo[1] = ';') and (Pos('configuration editor', lo) > 0) then  {noi18n}
          Inc(pc, 50);
        Continue;
      end;
      Inc(n);
      if (lo[1] = '/') and (Length(lo) > 1) and (lo[2] in ['a'..'z']) then
        Inc(slash);
      if StartsStr('set ', lo) then
        Inc(sets);
      if StartsStr('line vty', lo) or StartsStr('line con', lo) or StartsStr('ip ssh ', lo) or StartsStr('service ', lo) or  {noi18n}
        StartsStr('enable secret', lo) or StartsStr('interface gigabitethernet', lo) or StartsStr('interface fastethernet', lo) or  {noi18n}
        StartsStr('ip http ', lo) or StartsStr('no ip http', lo) or StartsStr('version 1', lo) then  {noi18n}
        Inc(ios);
      if StartsStr('untagged ', lo) or StartsStr('tagged ', lo) or StartsStr('no telnet-server', lo) or  {noi18n}
        StartsStr('ip authorized-managers', lo) or StartsStr('password manager', lo) or StartsStr('trunk ', lo) or  {noi18n}
        StartsStr('timesync ', lo) or StartsStr('web-management', lo) or StartsStr('no web-management', lo) then  {noi18n}
        Inc(pc);
      if (lo[Length(lo)] = '{') or (lo = '}') then
        Inc(brace);
      if StartsStr('config system ', lo) or StartsStr('config firewall ', lo) then  {noi18n}
        Hint := _('FortiGate (FortiOS) – chưa hỗ trợ chấm điểm.');
    end;
    if n = 0 then
    begin
      Hint := _('Tệp rỗng.');
      Exit;
    end;
    if slash >= 3 then
      Result := cfRouterOs
    else if (sets * 2 > n) and (Hint = '') then
      Result := cfJunos
    else if (pc >= 2) and (pc >= ios) then
      Result := cfProCurve
    else if ios >= 2 then
      Result := cfIos
    else if (brace >= 4) and (Hint = '') then
      Hint := _('Junos dạng phân cấp { } – chưa hỗ trợ. Xuất lại bằng "show configuration | display set" rồi nhập tệp.')
    else if Hint = '' then
      Hint := _('Không nhận ra họ cấu hình. Hỗ trợ: Cisco IOS / IOS-like, MikroTik RouterOS (/export), HPE / Aruba ProCurve, Juniper (display set).');
  finally
    L.Free;
  end;
end;

{ ---------------------------------------------------------------- khung kiểm tra chung }

type
  TAud = class
    L, Lo: TStringList;     // dòng gốc / dòng đã bỏ khoảng trắng đầu cuối + chữ thường
    A: TCfgAudit;
    constructor Create(const Text: string);
    destructor Destroy; override;
    function Find(const Prefix: string; From: Integer = 0): Integer;
    function Has(const Prefix: string): Boolean;
    function Ev(I: Integer): string;
    function EvAll(const Prefix: string; Max: Integer = 4): string;
    procedure Add(const Id: string; Sev: TCfgSev; Pass: Boolean; const Title, Why, Evid, Fix, Cis, Nist: string);
    { khối con (dòng thụt vào) sau dòng I: [I+1 .. Result] }
    function BlockEnd(I: Integer): Integer;
  end;

constructor TAud.Create(const Text: string);
var
  i: Integer;
begin
  L := TStringList.Create;
  Lo := TStringList.Create;
  L.Text := Text;
  for i := 0 to L.Count - 1 do
    Lo.Add(LowerCase(Trim(L[i])));
  A := Default(TCfgAudit);
end;

destructor TAud.Destroy;
begin
  L.Free;
  Lo.Free;
  inherited Destroy;
end;

function TAud.Find(const Prefix: string; From: Integer): Integer;
var
  i: Integer;
begin
  for i := From to Lo.Count - 1 do
    if StartsStr(Prefix, Lo[i]) then
      Exit(i);
  Result := -1;
end;

function TAud.Has(const Prefix: string): Boolean;
begin
  Result := Find(Prefix) >= 0;
end;

function TAud.Ev(I: Integer): string;
begin
  Result := Format('%5d: %s', [I + 1, TrimRight(Trim(MaskSecrets(L[I])))]);  {noi18n}
end;

function TAud.EvAll(const Prefix: string; Max: Integer): string;
var
  i, n: Integer;
begin
  Result := '';
  n := 0;
  i := Find(Prefix);
  while i >= 0 do
  begin
    Inc(n);
    if n <= Max then
      Result := Result + IfThen(Result <> '', LineEnding) + Ev(i);
    i := Find(Prefix, i + 1);
  end;
  if n > Max then
    Result := Result + LineEnding + Format(_('       … và %d dòng khác'), [n - Max]);
end;

function TAud.BlockEnd(I: Integer): Integer;
begin
  Result := I;
  while (Result + 1 < L.Count) and (Length(L[Result + 1]) > 0) and (L[Result + 1][1] in [' ', #9]) do
    Inc(Result);
end;

procedure TAud.Add(const Id: string; Sev: TCfgSev; Pass: Boolean; const Title, Why, Evid, Fix, Cis, Nist: string);
var
  c: TCfgCheck;
begin
  c.Id := Id;
  c.Sev := Sev;
  c.Pass := Pass;
  c.Title := Title;
  c.Why := Why;
  c.Evidence := Evid;
  c.Fix := Fix;
  c.Cis := Cis;
  c.Nist := Nist;
  SetLength(A.Checks, Length(A.Checks) + 1);
  A.Checks[High(A.Checks)] := c;
end;

function Words(const S: string): TStringArray;
begin
  Result := StringReplace(StringReplace(S, '"', ' ', [rfReplaceAll]), #9, ' ', [rfReplaceAll]).Split([' '],
    TStringSplitOptions.ExcludeEmpty);
end;

function NoLine: string;
begin
  Result := _('(không có dòng nào)');
end;

{ ---------------------------------------------------------------- Cisco IOS }

procedure AuditIos(X: TAud);
var
  i, j, e, n: Integer;
  w: TStringArray;
  ev, ev2, ev3: string;
  bad, bad2, acl, extOk: Boolean;
  m, sec: Integer;
begin
  { vty: Telnet, ACL, thời gian chờ }
  ev := '';
  ev2 := '';
  bad := False;
  bad2 := False;
  n := 0;
  i := X.Find('line vty');  {noi18n}
  while i >= 0 do
  begin
    Inc(n);
    e := X.BlockEnd(i);
    j := -1;
    acl := False;
    for m := i + 1 to e do
    begin
      if StartsStr('transport input', X.Lo[m]) then  {noi18n}
        j := m;
      if StartsStr('access-class', X.Lo[m]) then  {noi18n}
        acl := True;
    end;
    if j < 0 then
    begin
      bad := True;
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i) + '   ' + _('(không có "transport input" – IOS cũ mặc định cho Telnet)');
    end
    else if (Pos('telnet', X.Lo[j]) > 0) or (Pos(' all', X.Lo[j]) > 0) then  {noi18n}
    begin
      bad := True;
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i) + LineEnding + X.Ev(j);
    end;
    if not acl then
    begin
      bad2 := True;
      ev2 := ev2 + IfThen(ev2 <> '', LineEnding) + X.Ev(i);
    end;
    i := X.Find('line vty', e + 1);  {noi18n}
  end;
  if n > 0 then
  begin
    X.Add('ios-telnet', csHigh, not bad, _('Chỉ cho SSH vào line vty (tắt Telnet)'),
      _('Telnet gửi tài khoản & lệnh dạng chữ thường – ai bắt gói trên đường đi đều đọc được.'),
      IfThen(bad, ev, X.EvAll('transport input')), 'line vty 0 15' + LineEnding + ' transport input ssh',  {noi18n}
      CIS_IOS + 'Management Plane › Access Rules', NIST_PLAIN);  {noi18n}
    X.Add('ios-vty-acl', csMed, not bad2, _('Giới hạn IP được quản trị (access-class trên line vty)'),
      _('Không có access-class thì mọi máy thấy được thiết bị đều thử đăng nhập được.'),
      IfThen(bad2, ev2, X.EvAll('access-class')),
      'ip access-list standard MGMT' + LineEnding + ' permit 192.0.2.0 0.0.0.255' + LineEnding + 'line vty 0 15' + LineEnding +  {noi18n}
      ' access-class MGMT in', CIS_IOS + 'Management Plane › Access Rules', NIST_MGMT);  {noi18n}
  end;
  { thời gian chờ phiên: mặc định IOS 10 phút; "exec-timeout 0 0" = không bao giờ ngắt }
  ev3 := '';
  for i := 0 to X.Lo.Count - 1 do
    if StartsStr('exec-timeout', X.Lo[i]) then  {noi18n}
    begin
      w := Words(X.Lo[i]);
      m := 10;
      sec := 0;
      if Length(w) > 1 then
        m := StrToIntDef(w[1], 10);
      if Length(w) > 2 then
        sec := StrToIntDef(w[2], 0);
      if ((m = 0) and (sec = 0)) or (m * 60 + sec > 600) then
        ev3 := ev3 + IfThen(ev3 <> '', LineEnding) + X.Ev(i);
    end;
  X.Add('ios-timeout', csMed, ev3 = '', _('Tự ngắt phiên quản trị bỏ quên (≤ 10 phút)'),
    _('Phiên console / SSH bỏ ngỏ không bao giờ hết hạn là cửa cho người khác dùng tiếp quyền quản trị.'),
    IfThen(ev3 <> '', ev3, IfThen(X.Has('exec-timeout'), X.EvAll('exec-timeout'), _('(không đặt – mặc định IOS 10 phút)'))),  {noi18n}
    'line vty 0 15' + LineEnding + ' exec-timeout 10 0' + LineEnding + 'line con 0' + LineEnding + ' exec-timeout 10 0',  {noi18n}
    CIS_IOS + 'Management Plane › Access Rules', NIST_TMO);  {noi18n}
  { HTTP quản trị, SSH v2 }
  X.Add('ios-http', csMed, not X.Has('ip http server'), _('Tắt giao diện web quản trị HTTP (ip http server)'),
    _('HTTP không mã hoá: mật khẩu quản trị đi dạng chữ thường; dịch vụ thừa cũng tăng bề mặt tấn công.'),
    IfThen(X.Has('ip http server'), X.EvAll('ip http server'), X.EvAll('no ip http server')),  {noi18n}
    'no ip http server' + LineEnding + _('! cần giao diện web thì chỉ dùng: ip http secure-server'),  {noi18n}
    CIS_IOS + 'Control Plane › Global Service Rules', NIST_PLAIN);  {noi18n}
  X.Add('ios-sshv2', csMed, X.Has('ip ssh version 2'), _('Chỉ cho SSH phiên bản 2 (ip ssh version 2)'),
    _('SSH v1 có lỗ hổng thiết kế đã biết; không ghi rõ phiên bản thì IOS có thể nhận cả v1 (1.99).'),
    IfThen(X.Has('ip ssh version'), X.EvAll('ip ssh version'), NoLine),  {noi18n}
    'ip ssh version 2', CIS_IOS + 'Control Plane › Global Service Rules', 'SC-8, SC-13');  {noi18n}
  { SNMP }
  ev := '';
  ev2 := '';
  ev3 := '';
  n := 0;
  i := X.Find('snmp-server community ');  {noi18n}
  while i >= 0 do
  begin
    Inc(n);
    w := Words(X.Lo[i]);
    if (Length(w) > 2) and ((w[2] = 'public') or (w[2] = 'private')) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i) + '   ' + _('(community mặc định public / private)');
    acl := False;
    bad := False;
    j := 3;
    while j <= High(w) do
    begin
      if w[j] = 'view' then  {noi18n}
        Inc(j)
      else if w[j] = 'rw' then  {noi18n}
        bad := True
      else if (w[j] <> 'ro') and (w[j] <> 'ipv6') then  {noi18n}
        acl := True;
      Inc(j);
    end;
    if bad then
      ev2 := ev2 + IfThen(ev2 <> '', LineEnding) + X.Ev(i) + '   (RW)';  {noi18n}
    if not acl then
      ev3 := ev3 + IfThen(ev3 <> '', LineEnding) + X.Ev(i);
    i := X.Find('snmp-server community ', i + 1);  {noi18n}
  end;
  X.Add('ios-snmp-default', csHigh, ev = '', _('Không dùng community SNMP mặc định public / private'),
    _('Community mặc định là thứ đầu tiên kẻ dò mạng thử – đọc được toàn bộ cấu hình, bảng MAC / ARP.'),
    IfThen(ev <> '', ev, IfThen(n > 0, X.EvAll('snmp-server community '), NoLine)),  {noi18n}
    'no snmp-server community public' + LineEnding + 'snmp-server community <long-random-string> RO MGMT',  {noi18n}
    CIS_IOS + 'Management Plane › SNMP Rules', NIST_SNMPDEF);  {noi18n}
  X.Add('ios-snmp-rw', csHigh, ev2 = '', _('Không có community SNMP quyền ghi (RW)'),
    _('Community RW cho phép đổi cấu hình qua SNMP (SetRequest) – lộ chuỗi là mất quyền điều khiển thiết bị.'),
    IfThen(ev2 <> '', ev2, NoLine), 'no snmp-server community <name> RW' + LineEnding +  {noi18n}
    _('! cần quản lý qua SNMP thì dùng SNMPv3 authPriv: snmp-server group ADM v3 priv'),
    CIS_IOS + 'Management Plane › SNMP Rules', NIST_RW);  {noi18n}
  X.Add('ios-snmp-acl', csMed, ev3 = '', _('SNMP v1 / v2c chỉ nhận từ máy quản lý (ACL trên community)'),
    _('SNMP v1 / v2c gửi community dạng chữ thường; không gắn ACL thì mọi IP đều hỏi được.'),
    IfThen(ev3 <> '', ev3, IfThen(n > 0, X.EvAll('snmp-server community '), _('(không dùng SNMP v1 / v2c)'))),  {noi18n}
    'access-list 10 permit 192.0.2.10' + LineEnding + 'snmp-server community <string> RO 10',  {noi18n}
    CIS_IOS + 'Management Plane › SNMP Rules', NIST_ACL);  {noi18n}
  { mật khẩu }
  X.Add('ios-enable-secret', csHigh, not X.Has('enable password'), _('Dùng "enable secret", không dùng "enable password"'),
    _('"enable password" lưu dạng chữ thường hoặc type 7 – giải ngược được trong vài giây.'),
    IfThen(X.Has('enable password'), X.EvAll('enable password'), X.EvAll('enable secret')),  {noi18n}
    'no enable password' + LineEnding + 'enable algorithm-type scrypt secret <password>',  {noi18n}
    CIS_IOS + 'Management Plane › Password Rules', NIST_PW);  {noi18n}
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
    if (StartsStr('username ', X.Lo[i]) and (Pos(' password ', X.Lo[i]) > 0)) or StartsStr('password 7 ', X.Lo[i]) or  {noi18n}
      StartsStr('password 0 ', X.Lo[i]) or ((X.Lo[i] <> '') and StartsStr('password ', X.Lo[i]) and (i > 0) and  {noi18n}
      (X.L[i] <> '') and (X.L[i][1] = ' ')) or (Pos(' key 7 ', X.Lo[i]) > 0) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  X.Add('ios-weak-pw', csHigh, ev = '', _('Không lưu mật khẩu dạng thường / type 7'),
    _('Type 7 chỉ là mã hoá đảo ngược được (công cụ giải có sẵn) – tương đương lưu mật khẩu thường.'),
    IfThen(ev <> '', ev, NoLine), 'username admin privilege 15 algorithm-type scrypt secret <password>' + LineEnding +  {noi18n}
    'no username admin password', CIS_IOS + 'Management Plane › Password Rules', NIST_PW);  {noi18n}
  X.Add('ios-md5', csLow, not X.Has('enable secret 5') and (Pos(' secret 5 ', X.L.Text) = 0),
    _('Băm mật khẩu bằng type 8 / 9 (PBKDF2 / scrypt), không dùng type 5 (MD5)'),
    _('Type 5 là MD5 – bẻ được bằng máy tính thường nếu mật khẩu ngắn.'),
    IfThen(X.Has('enable secret 5'), X.EvAll('enable secret 5'), NoLine),  {noi18n}
    'enable algorithm-type scrypt secret <password>', CIS_IOS + 'Management Plane › Password Rules', 'IA-5(1), SC-13');  {noi18n}
  X.Add('ios-pw-enc', csLow, X.Has('service password-encryption'), _('Bật service password-encryption'),
    _('Ít nhất che mật khẩu còn sót dạng thường khỏi người nhìn màn hình / bản in (không thay được secret type 8 / 9).'),
    IfThen(X.Has('service password-encryption'), X.EvAll('service password-encryption'), NoLine),  {noi18n}
    'service password-encryption', CIS_IOS + 'Management Plane › Password Rules', NIST_PW);  {noi18n}
  X.Add('ios-aaa', csMed, X.Has('aaa new-model'), _('Bật AAA (aaa new-model) – tài khoản riêng từng người'),
    _('Không có AAA thì dễ dùng chung một mật khẩu line / enable, không biết ai đã đăng nhập & đổi gì.'),
    IfThen(X.Has('aaa new-model'), X.EvAll('aaa new-model'), NoLine),  {noi18n}
    'aaa new-model' + LineEnding + 'aaa authentication login default local' + LineEnding + 'aaa authorization exec default local',  {noi18n}
    CIS_IOS + 'Management Plane › Local AAA Rules', NIST_AAA);  {noi18n}
  { NTP, syslog, dấu thời gian, banner }
  X.Add('ios-ntp', csMed, X.Has('ntp server') or X.Has('ntp peer') or X.Has('sntp server'), _('Đồng bộ giờ NTP'),
    _('Sai giờ thì nhật ký không đối chiếu được giữa các thiết bị, chứng chỉ / Kerberos có thể lỗi.'),
    IfThen(X.Has('ntp server'), X.EvAll('ntp server'), NoLine), 'ntp server 192.0.2.10',  {noi18n}
    CIS_IOS + 'Control Plane › NTP Rules', NIST_NTP);  {noi18n}
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
  begin
    w := Words(X.Lo[i]);
    if (Length(w) >= 2) and (w[0] = 'logging') and ((w[1] = 'host') or (w[1] = 'server') or (w[1][1] in ['0'..'9'])) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  end;
  X.Add('ios-syslog', csMed, ev <> '', _('Gửi nhật ký về máy chủ syslog'),
    _('Nhật ký chỉ nằm trong bộ nhớ thiết bị sẽ mất khi khởi động lại / bị xoá – không truy vết được sự cố.'),
    IfThen(ev <> '', ev, NoLine), 'logging host 192.0.2.10' + LineEnding + 'logging trap informational' + LineEnding +  {noi18n}
    _('! tNetKit nhận syslog: Giám sát › Nhật ký thiết bị'), CIS_IOS + 'Control Plane › Logging Rules', NIST_LOG);  {noi18n}
  X.Add('ios-timestamps', csLow, X.Has('service timestamps log datetime'), _('Ghi ngày giờ vào nhật ký (service timestamps)'),
    _('Không có ngày giờ thì nhật ký chỉ ghi thời gian từ lúc khởi động – khó đối chiếu sự cố.'),
    IfThen(X.Has('service timestamps'), X.EvAll('service timestamps'), NoLine),  {noi18n}
    'service timestamps log datetime msec localtime show-timezone' + LineEnding +  {noi18n}
    'service timestamps debug datetime msec localtime show-timezone', CIS_IOS + 'Control Plane › Logging Rules', 'AU-8');  {noi18n}
  X.Add('ios-banner', csLow, X.Has('banner login') or X.Has('banner motd'), _('Có banner cảnh báo khi đăng nhập'),
    _('Banner thông báo truy cập trái phép bị cấm & có giám sát – căn cứ pháp lý khi xử lý vi phạm.'),
    IfThen(X.Has('banner '), X.EvAll('banner '), NoLine),  {noi18n}
    'banner login ^' + LineEnding + _('Chỉ người được cấp quyền mới được truy cập. Mọi thao tác đều được ghi lại.') + LineEnding + '^',  {noi18n}
    CIS_IOS + 'Management Plane › Banner Rules', NIST_BANNER);  {noi18n}
  { dịch vụ thừa }
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
    if StartsStr('service tcp-small-servers', X.Lo[i]) or StartsStr('service udp-small-servers', X.Lo[i]) or  {noi18n}
      StartsStr('ip finger', X.Lo[i]) or StartsStr('service finger', X.Lo[i]) or StartsStr('service config', X.Lo[i]) or  {noi18n}
      StartsStr('ip bootp server', X.Lo[i]) or StartsStr('service pad', X.Lo[i]) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  X.Add('ios-services', csMed, ev = '', _('Không bật dịch vụ thừa (small-servers, finger, PAD, BOOTP, service config)'),
    _('Dịch vụ cũ không cần thiết – lộ thông tin (finger) hoặc bị lợi dụng khuếch đại / từ chối dịch vụ.'),
    IfThen(ev <> '', ev, NoLine), 'no service tcp-small-servers' + LineEnding + 'no service udp-small-servers' + LineEnding +  {noi18n}
    'no ip finger' + LineEnding + 'no service pad' + LineEnding + 'no ip bootp server', CIS_IOS + 'Control Plane › Global Service Rules', NIST_SVC);  {noi18n}
  { CDP / LLDP trên cổng ra ngoài (thông tin) }
  ev := '';
  extOk := True;
  if not X.Has('no cdp run') or X.Has('lldp run') then  {noi18n}
  begin
    i := X.Find('interface ');  {noi18n}
    while i >= 0 do
    begin
      e := X.BlockEnd(i);
      bad := False;
      acl := False;   // đã tắt CDP / LLDP trên cổng
      for m := i + 1 to e do
      begin
        if (StartsStr('description', X.Lo[m]) and ((Pos('wan', X.Lo[m]) > 0) or (Pos('isp', X.Lo[m]) > 0) or  {noi18n}
          (Pos('internet', X.Lo[m]) > 0) or (Pos('outside', X.Lo[m]) > 0))) or StartsStr('ip nat outside', X.Lo[m]) or  {noi18n}
          StartsStr('ip address dhcp', X.Lo[m]) then  {noi18n}
          bad := True;
        if StartsStr('no cdp enable', X.Lo[m]) or StartsStr('no lldp transmit', X.Lo[m]) then  {noi18n}
          acl := True;
      end;
      if bad and not acl then
      begin
        extOk := False;
        ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
      end;
      i := X.Find('interface ', e + 1);  {noi18n}
    end;
  end;
  X.Add('ios-cdp-ext', csInfo, extOk, _('Tắt CDP / LLDP trên cổng ra ngoài (WAN / nhà mạng)'),
    _('CDP / LLDP quảng bá tên, model, phiên bản phần mềm, IP quản trị cho thiết bị đầu kia – không nên gửi sang mạng nhà mạng. tNetKit nhận cổng ra ngoài theo mô tả WAN / ISP / Internet, ip nat outside, ip address dhcp.'),
    IfThen(ev <> '', ev, IfThen(X.Has('no cdp run'), X.EvAll('no cdp run'), _('(không thấy cổng ra ngoài chưa tắt CDP / LLDP)'))),  {noi18n}
    'interface GigabitEthernet0/0' + LineEnding + ' no cdp enable' + LineEnding + ' no lldp transmit',  {noi18n}
    CIS_IOS + 'Control Plane › Global Service Rules', NIST_SVC);  {noi18n}
end;

{ ---------------------------------------------------------------- MikroTik RouterOS }

type
  TRosCmd = record
    Sec, Cmd: string;     // "/ip service" · "set telnet disabled=yes" (chữ thường)
    Line: Integer;
  end;

{ /snmp community: giá trị name= chính là community – che như mật khẩu }
function MaskRosName(const S: string): string;
var
  p, q: Integer;
begin
  Result := S;
  p := Pos('name=', LowerCase(Result));  {noi18n}
  if p = 0 then
    Exit;
  q := p + 5;
  while (q <= Length(Result)) and (Result[q] <> ' ') do
    Inc(q);
  Result := Copy(Result, 1, p + 4) + '••••••' + Copy(Result, q, MaxInt);  {noi18n}
end;

procedure AuditRos(X: TAud);
var
  cmds: array of TRosCmd;
  i, j: Integer;
  sec, cur, t: string;
  first: Integer;
  ev: string;
  inputDrop, snmpOn, renamed, ok: Boolean;

  procedure Push(const S, C: string; Ln: Integer);
  begin
    SetLength(cmds, Length(cmds) + 1);
    cmds[High(cmds)].Sec := S;
    cmds[High(cmds)].Cmd := C;
    cmds[High(cmds)].Line := Ln;
  end;

  function HasWord(const C, W: string): Boolean;
  var
    ws: TStringArray;
    k: Integer;
  begin
    ws := StringReplace(StringReplace(C, '[', ' ', [rfReplaceAll]), ']', ' ', [rfReplaceAll]).Split([' '], TStringSplitOptions.ExcludeEmpty);
    for k := 0 to High(ws) do
      if (ws[k] = W) or (ws[k] = 'name=' + W) then  {noi18n}
        Exit(True);
    Result := False;
  end;

  function SvcOff(const Svc: string; out Evid: string): Boolean;
  var
    k: Integer;
  begin
    Evid := '';
    for k := 0 to High(cmds) do
      if (cmds[k].Sec = '/ip service') and HasWord(cmds[k].Cmd, Svc) then  {noi18n}
      begin
        Evid := X.Ev(cmds[k].Line);
        if Pos('disabled=yes', cmds[k].Cmd) > 0 then  {noi18n}
          Exit(True);
      end;
    if Evid = '' then
      Evid := Format(_('(không có dòng tắt %s trong /ip service – RouterOS mặc định bật)'), [Svc]);
    Result := False;
  end;

  function Any(const S, Pat: string; out Evid: string): Boolean;
  var
    k: Integer;
  begin
    Evid := '';
    Result := False;
    for k := 0 to High(cmds) do
      if (cmds[k].Sec = S) and ((Pat = '') or (Pos(Pat, cmds[k].Cmd) > 0)) then
      begin
        Evid := Evid + IfThen(Evid <> '', LineEnding) + X.Ev(cmds[k].Line);
        Result := True;
      end;
  end;

begin
  { gom dòng nối "\" rồi tách mục "/…" và lệnh }
  sec := '';
  i := 0;
  while i < X.L.Count do
  begin
    first := i;
    cur := Trim(X.L[i]);
    while EndsStr('\', cur) and (i + 1 < X.L.Count) do
    begin
      Inc(i);
      cur := Copy(cur, 1, Length(cur) - 1) + Trim(X.L[i]);
    end;
    t := LowerCase(cur);
    Inc(i);
    if (t = '') or (t[1] = '#') then
      Continue;
    if t[1] = '/' then
    begin
      { "/ip service set telnet disabled=yes" – mục và lệnh trên cùng một dòng }
      j := Pos(' set ', t);
      if (Pos(' add ', t) > 0) and ((j = 0) or (Pos(' add ', t) < j)) then
        j := Pos(' add ', t);
      if j > 0 then
      begin
        sec := Trim(Copy(t, 1, j - 1));
        Push(sec, Trim(Copy(t, j + 1, MaxInt)), first);
      end
      else
        sec := t;
      Continue;
    end;
    Push(sec, t, first);
  end;
  ok := SvcOff('telnet', ev);  {noi18n}
  X.Add('ros-telnet', csHigh, ok, _('Tắt dịch vụ Telnet (/ip service)'),
    _('Telnet gửi tài khoản & lệnh dạng chữ thường.'), ev, '/ip service set telnet disabled=yes', CisRos, NIST_PLAIN);  {noi18n}
  ok := SvcOff('ftp', ev);  {noi18n}
  X.Add('ros-ftp', csMed, ok, _('Tắt dịch vụ FTP (/ip service)'),
    _('FTP truyền mật khẩu dạng chữ thường; hiếm khi cần trên router.'), ev, '/ip service set ftp disabled=yes', CisRos, NIST_PLAIN);  {noi18n}
  ok := SvcOff('www', ev);  {noi18n}
  X.Add('ros-www', csMed, ok, _('Tắt WebFig qua HTTP (www) – dùng www-ssl nếu cần'),
    _('HTTP không mã hoá: mật khẩu quản trị đi dạng chữ thường.'), ev, '/ip service set www disabled=yes', CisRos, NIST_PLAIN);  {noi18n}
  ok := SvcOff('api', ev);  {noi18n}
  X.Add('ros-api', csLow, ok, _('Tắt API không mã hoá (api) khi không dùng'),
    _('API cổng 8728 không mã hoá, hay bị dò mật khẩu từ Internet.'), ev, '/ip service set api disabled=yes', CisRos, NIST_SVC);  {noi18n}
  ok := Any('/tool mac-server', 'allowed-interface-list=', ev) and not Any('/tool mac-server', 'allowed-interface-list=all', t);  {noi18n}
  if not ok then
    ok := Any('/tool mac-server', 'disabled=yes', ev);  {noi18n}
  X.Add('ros-macserver', csMed, ok, _('Giới hạn MAC-Telnet / MAC-Winbox về cổng LAN'),
    _('MAC server mặc định nhận trên mọi cổng – ai cùng lớp 2 (kể cả phía nhà mạng) đều thử đăng nhập được.'),
    IfThen(ev <> '', ev, NoLine), '/tool mac-server set allowed-interface-list=LAN' + LineEnding +  {noi18n}
    '/tool mac-server mac-winbox set allowed-interface-list=LAN', CisRos, NIST_MGMT);  {noi18n}
  inputDrop := False;
  for i := 0 to High(cmds) do
    if (cmds[i].Sec = '/ip firewall filter') and (Pos('chain=input', cmds[i].Cmd) > 0) and (Pos('action=drop', cmds[i].Cmd) > 0) then  {noi18n}
      inputDrop := True;
  Any('/ip firewall filter', 'chain=input', ev);  {noi18n}
  X.Add('ros-input-fw', csHigh, inputDrop, _('Có quy tắc chặn (drop) ở chain input'),
    _('Không chặn chain input thì mọi dịch vụ của router (Winbox, SSH, DNS…) mở ra cả phía Internet.'),
    IfThen(ev <> '', ev, NoLine),
    '/ip firewall filter' + LineEnding + 'add chain=input action=accept connection-state=established,related' + LineEnding +  {noi18n}
    'add chain=input action=accept in-interface-list=LAN' + LineEnding + 'add chain=input action=drop', CisRos, 'SC-7');  {noi18n}
  ok := not Any('/ip dns', 'allow-remote-requests=yes', ev) or inputDrop;  {noi18n}
  X.Add('ros-dns', csMed, ok, _('Không mở DNS cho Internet (allow-remote-requests khi chưa chặn input)'),
    _('Router trả lời DNS cho mọi IP thành máy chủ DNS mở – bị lợi dụng khuếch đại tấn công từ chối dịch vụ.'),
    IfThen(ev <> '', ev, NoLine), '/ip dns set allow-remote-requests=no' + LineEnding + _('# hoặc chặn UDP/TCP 53 từ WAN ở chain input'),  {noi18n}
    CisRos, 'SC-7, CM-7');  {noi18n}
  ev := '';
  for i := 0 to High(cmds) do
    if ((cmds[i].Sec = '/ip proxy') or (cmds[i].Sec = '/ip socks') or (cmds[i].Sec = '/ip upnp')) and  {noi18n}
      (Pos('enabled=yes', cmds[i].Cmd) > 0) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(cmds[i].Line);
  X.Add('ros-extras', csMed, ev = '', _('Không bật proxy / SOCKS / UPnP khi không cần'),
    _('Proxy / SOCKS mở dễ bị dùng làm trạm trung chuyển; UPnP cho máy trong mạng tự mở cổng ra Internet.'),
    IfThen(ev <> '', ev, NoLine), '/ip proxy set enabled=no' + LineEnding + '/ip socks set enabled=no' + LineEnding +  {noi18n}
    '/ip upnp set enabled=no', CisRos, NIST_SVC);  {noi18n}
  { SNMP: mặc định tắt; bật mà community mặc định "public" chưa đổi tên → lộ }
  snmpOn := Any('/snmp', 'enabled=yes', ev);  {noi18n}
  renamed := False;
  t := '';
  for i := 0 to High(cmds) do
    if cmds[i].Sec = '/snmp community' then  {noi18n}
    begin
      t := t + IfThen(t <> '', LineEnding) + MaskRosName(X.Ev(cmds[i].Line));
      if (Pos('default=yes', cmds[i].Cmd) > 0) and (Pos('name=', cmds[i].Cmd) > 0) and (Pos('name=public', cmds[i].Cmd) = 0) then  {noi18n}
        renamed := True;
      if Pos('name=public', cmds[i].Cmd) > 0 then  {noi18n}
        renamed := False;
    end;
  X.Add('ros-snmp-default', csHigh, not snmpOn or renamed, _('SNMP bật thì không giữ community mặc định "public"'),
    _('Community mặc định là thứ đầu tiên kẻ dò mạng thử.'),
    IfThen(snmpOn, ev + IfThen(t <> '', LineEnding + t, LineEnding + _('(community mặc định chưa đổi tên)')), _('(SNMP tắt – mặc định)')),
    '/snmp community set [ find default=yes ] name=<long-random-string> addresses=192.0.2.10/32', CisRos, NIST_SNMPDEF);  {noi18n}
  ok := True;
  if snmpOn then
    for i := 0 to High(cmds) do
      if (cmds[i].Sec = '/snmp community') and (Pos('addresses=', cmds[i].Cmd) = 0) then  {noi18n}
        ok := False;
  if snmpOn and (t = '') then
    ok := False;
  X.Add('ros-snmp-addr', csMed, ok, _('Community SNMP chỉ nhận từ máy quản lý (addresses=)'),
    _('Mặc định community nhận từ mọi địa chỉ (0.0.0.0/0).'), IfThen(t <> '', t, IfThen(snmpOn, NoLine, _('(SNMP tắt – mặc định)'))),
    '/snmp community set [ find ] addresses=192.0.2.10/32', CisRos, NIST_ACL);  {noi18n}
  ok := Any('/system ntp client', 'enabled=yes', ev);  {noi18n}
  X.Add('ros-ntp', csMed, ok, _('Đồng bộ giờ NTP (/system ntp client)'),
    _('Sai giờ thì nhật ký không đối chiếu được, chứng chỉ / VPN có thể lỗi.'), IfThen(ev <> '', ev, NoLine),
    '/system ntp client set enabled=yes' + LineEnding + '/system ntp client servers add address=192.0.2.10', CisRos, NIST_NTP);  {noi18n}
  ok := Any('/system logging action', 'target=remote', ev) and (Pos('remote=', LowerCase(ev)) > 0);  {noi18n}
  X.Add('ros-syslog', csMed, ok, _('Gửi nhật ký về máy chủ syslog'),
    _('Nhật ký trong bộ nhớ mất khi khởi động lại – không truy vết được sự cố.'), IfThen(ev <> '', ev, NoLine),
    '/system logging action add name=remote target=remote remote=192.0.2.10' + LineEnding +  {noi18n}
    '/system logging add topics=info action=remote', CisRos, NIST_LOG);  {noi18n}
  ok := Any('/ip ssh', 'strong-crypto=yes', ev);  {noi18n}
  X.Add('ros-ssh', csLow, ok, _('SSH chỉ dùng mã hoá mạnh (strong-crypto)'),
    _('Tắt thuật toán cũ (SHA-1, khoá ngắn) cho SSH.'), IfThen(ev <> '', ev, NoLine), '/ip ssh set strong-crypto=yes', CisRos, 'SC-8, SC-13');  {noi18n}
  ok := Any('/system note', 'note=', ev);  {noi18n}
  X.Add('ros-banner', csLow, ok, _('Có thông báo khi đăng nhập (/system note)'),
    _('Thông báo truy cập trái phép bị cấm & có giám sát.'), IfThen(ev <> '', ev, NoLine),
    '/system note set show-at-login=yes note="' + _('Chỉ người được cấp quyền mới được truy cập.') + '"', CisRos, NIST_BANNER);  {noi18n}
  ok := Any('/ip neighbor discovery-settings', 'discover-interface-list=', ev) and
    not Any('/ip neighbor discovery-settings', 'discover-interface-list=all', t);  {noi18n}
  X.Add('ros-neighbor', csInfo, ok, _('Giới hạn neighbor discovery (MNDP / CDP / LLDP) về cổng LAN'),
    _('Quảng bá tên, model, phiên bản RouterOS cho thiết bị đầu kia – không nên gửi sang mạng nhà mạng.'),
    IfThen(ev <> '', ev, _('(dùng cài đặt mặc định)')), '/ip neighbor discovery-settings set discover-interface-list=LAN', CisRos, NIST_SVC);  {noi18n}
end;

{ ---------------------------------------------------------------- HPE / Aruba ProCurve }

procedure AuditProCurve(X: TAud);
var
  i: Integer;
  w: TStringArray;
  ev, ev2: string;
  ok: Boolean;
begin
  X.Add('pc-telnet', csHigh, X.Has('no telnet-server'), _('Tắt Telnet (no telnet-server)'),
    _('ProCurve bật Telnet mặc định – tài khoản & lệnh đi dạng chữ thường.'),
    IfThen(X.Has('no telnet-server'), X.EvAll('no telnet-server'), _('(không có "no telnet-server" – mặc định bật)')),  {noi18n}
    'no telnet-server' + LineEnding + 'ip ssh', CisPc, NIST_PLAIN);  {noi18n}
  ok := X.Has('no web-management') ;  {noi18n}
  X.Add('pc-web', csMed, ok, _('Tắt giao diện web HTTP (chỉ dùng HTTPS)'),
    _('HTTP không mã hoá: mật khẩu quản trị đi dạng chữ thường.'),
    IfThen(X.Has('web-management') or X.Has('no web-management'), X.EvAll('web-management') + IfThen(X.Has('no web-management'),  {noi18n}
      IfThen(X.Has('web-management'), LineEnding) + X.EvAll('no web-management'), ''), _('(mặc định bật HTTP)')),  {noi18n}
    'web-management ssl' + LineEnding + 'no web-management plaintext', CisPc, NIST_PLAIN);  {noi18n}
  ev := '';
  ev2 := '';
  i := X.Find('snmp-server community ');  {noi18n}
  while i >= 0 do
  begin
    w := Words(X.Lo[i]);
    if (Length(w) > 2) and ((w[2] = 'public') or (w[2] = 'private')) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i) + '   ' + _('(community mặc định public / private)');
    if Pos('unrestricted', X.Lo[i]) > 0 then  {noi18n}
      ev2 := ev2 + IfThen(ev2 <> '', LineEnding) + X.Ev(i) + '   (unrestricted = ' + _('quyền ghi') + ')';  {noi18n}
    i := X.Find('snmp-server community ', i + 1);  {noi18n}
  end;
  X.Add('pc-snmp-default', csHigh, ev = '', _('Không dùng community SNMP mặc định public / private'),
    _('ProCurve xuất xưởng có community "public" quyền ghi – phải đổi / xoá.'),
    IfThen(ev <> '', ev, IfThen(X.Has('snmp-server community'), X.EvAll('snmp-server community'), NoLine)),  {noi18n}
    'no snmp-server community public' + LineEnding + 'snmp-server community "<long-random-string>" operator restricted', CisPc, NIST_SNMPDEF);  {noi18n}
  X.Add('pc-snmp-rw', csHigh, ev2 = '', _('Không có community SNMP quyền ghi (unrestricted)'),
    _('Community unrestricted cho phép đổi cấu hình qua SNMP.'), IfThen(ev2 <> '', ev2, NoLine),
    'snmp-server community "<string>" operator restricted', CisPc, NIST_RW);  {noi18n}
  X.Add('pc-mgr', csMed, X.Has('ip authorized-managers'), _('Giới hạn IP được quản trị (ip authorized-managers)'),
    _('Không giới hạn thì mọi máy thấy được switch đều thử đăng nhập / hỏi SNMP được.'),
    IfThen(X.Has('ip authorized-managers'), X.EvAll('ip authorized-managers'), NoLine),  {noi18n}
    'ip authorized-managers 192.0.2.0 255.255.255.0 access manager', CisPc, NIST_MGMT);  {noi18n}
  X.Add('pc-ntp', csMed, X.Has('sntp server') or X.Has('ntp server'), _('Đồng bộ giờ (SNTP / NTP)'),
    _('Sai giờ thì nhật ký không đối chiếu được giữa các thiết bị.'),
    IfThen(X.Has('sntp server'), X.EvAll('sntp server'), IfThen(X.Has('ntp server'), X.EvAll('ntp server'), NoLine)),  {noi18n}
    'timesync sntp' + LineEnding + 'sntp unicast' + LineEnding + 'sntp server priority 1 192.0.2.10', CisPc, NIST_NTP);  {noi18n}
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
  begin
    w := Words(X.Lo[i]);
    if (Length(w) >= 2) and (w[0] = 'logging') and (w[1][1] in ['0'..'9']) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  end;
  X.Add('pc-syslog', csMed, ev <> '', _('Gửi nhật ký về máy chủ syslog'),
    _('Nhật ký trong bộ nhớ mất khi khởi động lại.'), IfThen(ev <> '', ev, NoLine), 'logging 192.0.2.10', CisPc, NIST_LOG);  {noi18n}
  ok := False;
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
    if StartsStr('console idle-timeout', X.Lo[i]) or StartsStr('console inactivity-timer', X.Lo[i]) then  {noi18n}
    begin
      w := Words(X.Lo[i]);
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
      if (Length(w) >= 3) and (StrToIntDef(w[High(w)], 0) > 0) then
        ok := True;
    end;
  X.Add('pc-timeout', csMed, ok, _('Tự ngắt phiên quản trị bỏ quên'),
    _('ProCurve mặc định không ngắt phiên console / Telnet / SSH bỏ ngỏ (0 = không bao giờ).'),
    IfThen(ev <> '', ev, _('(không đặt – mặc định 0 = không ngắt)')), 'console idle-timeout 600', CisPc, NIST_TMO);  {noi18n}
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
    if (Pos('password', X.Lo[i]) > 0) and (Pos('plaintext', X.Lo[i]) > 0) then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  X.Add('pc-pw', csHigh, ev = '', _('Không lưu mật khẩu dạng thường (plaintext) trong cấu hình'),
    _('Bản sao lưu lộ ra là lộ mật khẩu quản trị.'), IfThen(ev <> '', ev, NoLine),
    'password manager user-name admin sha256 <hash>' + LineEnding + _('# hoặc đặt lại mật khẩu: password manager'), CisPc, NIST_PW);  {noi18n}
  X.Add('pc-aaa', csLow, X.Has('aaa authentication') and ((Pos('radius', X.L.Text) > 0) or (Pos('tacacs', X.L.Text) > 0)),  {noi18n}
    _('Đăng nhập qua RADIUS / TACACS+ (tài khoản riêng từng người)'),
    _('Dùng chung tài khoản manager thì không biết ai đã đăng nhập & đổi gì.'),
    IfThen(X.Has('aaa authentication'), X.EvAll('aaa authentication'), NoLine),  {noi18n}
    'radius-server host 192.0.2.20 key <key>' + LineEnding + 'aaa authentication ssh login radius local', CisPc, NIST_AAA);  {noi18n}
  X.Add('pc-banner', csLow, X.Has('banner motd') or X.Has('banner exec'), _('Có banner cảnh báo khi đăng nhập'),
    _('Banner thông báo truy cập trái phép bị cấm & có giám sát.'), IfThen(X.Has('banner'), X.EvAll('banner'), NoLine),  {noi18n}
    'banner motd "' + _('Chỉ người được cấp quyền mới được truy cập.') + '"', CisPc, NIST_BANNER);  {noi18n}
  X.Add('pc-lldp', csInfo, X.Has('no lldp run') or X.Has('lldp admin-status'), _('Giới hạn LLDP trên cổng ra ngoài'),
    _('LLDP bật mặc định trên mọi cổng – quảng bá tên, model, IP quản trị cho thiết bị đầu kia.'),
    IfThen(X.Has('lldp '), X.EvAll('lldp '), _('(mặc định bật mọi cổng)')), 'lldp admin-status <wan-port> disable', CisPc, NIST_SVC);  {noi18n}
end;

{ ---------------------------------------------------------------- Juniper Junos (set) }

procedure AuditJunos(X: TAud);
var
  i, j: Integer;
  w: TStringArray;
  ev, ev2, ev3: string;
  comms: TStringList;
begin
  X.Add('jn-telnet', csHigh, not X.Has('set system services telnet'), _('Tắt Telnet (system services telnet)'),
    _('Telnet gửi tài khoản & lệnh dạng chữ thường.'),
    IfThen(X.Has('set system services telnet'), X.EvAll('set system services telnet'), NoLine),  {noi18n}
    'delete system services telnet', CIS_JN + _('phần System Services'), NIST_PLAIN);  {noi18n}
  ev := '';
  for i := 0 to X.Lo.Count - 1 do
  begin
    w := Words(X.Lo[i]);
    if (Length(w) >= 5) and (w[0] = 'set') and (w[1] = 'system') and (w[2] = 'services') and (w[3] = 'web-management') and  {noi18n}
      (w[4] = 'http') then  {noi18n}
      ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i);
  end;
  X.Add('jn-http', csMed, ev = '', _('Tắt J-Web qua HTTP (chỉ HTTPS)'),
    _('HTTP không mã hoá: mật khẩu quản trị đi dạng chữ thường.'), IfThen(ev <> '', ev, NoLine),
    'delete system services web-management http' + LineEnding + 'set system services web-management https system-generated-certificate',  {noi18n}
    CIS_JN + _('phần System Services'), NIST_PLAIN);  {noi18n}
  X.Add('jn-sshv1', csHigh, not X.Has('set system services ssh protocol-version v1'), _('Chỉ cho SSH phiên bản 2'),
    _('SSH v1 có lỗ hổng thiết kế đã biết.'),
    IfThen(X.Has('set system services ssh protocol-version'), X.EvAll('set system services ssh protocol-version'), NoLine),  {noi18n}
    'set system services ssh protocol-version v2', CIS_JN + _('phần System Services'), 'SC-8, SC-13');  {noi18n}
  X.Add('jn-root-ssh', csMed, not X.Has('set system services ssh root-login allow'), _('Không cho root đăng nhập qua SSH'),
    _('Đăng nhập thẳng bằng root không truy vết được người thao tác, dễ bị dò mật khẩu.'),
    IfThen(X.Has('set system services ssh root-login'), X.EvAll('set system services ssh root-login'), NoLine),  {noi18n}
    'set system services ssh root-login deny', CIS_JN + _('phần System Services'), 'AC-6(2), IA-2');  {noi18n}
  ev := X.EvAll('set system services ftp') + IfThen(X.Has('set system services ftp') and X.Has('set system services finger'), LineEnding) +  {noi18n}
    X.EvAll('set system services finger');  {noi18n}
  X.Add('jn-services', csMed, Trim(ev) = '', _('Không bật dịch vụ thừa (FTP, finger)'),
    _('FTP truyền mật khẩu dạng chữ thường; finger lộ thông tin tài khoản.'), IfThen(Trim(ev) <> '', ev, NoLine),
    'delete system services ftp' + LineEnding + 'delete system services finger', CIS_JN + _('phần System Services'), NIST_SVC);  {noi18n}
  comms := TStringList.Create;
  try
    ev := '';
    ev2 := '';
    for i := 0 to X.Lo.Count - 1 do
    begin
      w := Words(X.Lo[i]);
      if (Length(w) >= 4) and (w[0] = 'set') and (w[1] = 'snmp') and (w[2] = 'community') then  {noi18n}
      begin
        if comms.IndexOf(w[3]) < 0 then
          comms.AddObject(w[3], TObject(PtrInt(i)));
        if ((w[3] = 'public') or (w[3] = 'private')) and (Pos(X.Ev(i), ev) = 0) then  {noi18n}
          ev := ev + IfThen(ev <> '', LineEnding) + X.Ev(i) + '   ' + _('(community mặc định public / private)');
        if (Length(w) >= 6) and (w[4] = 'authorization') and (w[5] = 'read-write') then  {noi18n}
          ev2 := ev2 + IfThen(ev2 <> '', LineEnding) + X.Ev(i);
      end;
    end;
    ev3 := '';
    for j := 0 to comms.Count - 1 do
      if not X.Has('set snmp community ' + comms[j] + ' clients') and not X.Has('set snmp community "' + comms[j] + '" clients') then  {noi18n}
        ev3 := ev3 + IfThen(ev3 <> '', LineEnding) + X.Ev(PtrInt(comms.Objects[j]));
    X.Add('jn-snmp-default', csHigh, ev = '', _('Không dùng community SNMP mặc định public / private'),
      _('Community mặc định là thứ đầu tiên kẻ dò mạng thử.'),
      IfThen(ev <> '', ev, IfThen(comms.Count > 0, X.EvAll('set snmp community'), NoLine)),  {noi18n}
      'delete snmp community public' + LineEnding + 'set snmp community <long-random-string> authorization read-only', CIS_JN + _('phần SNMP'), NIST_SNMPDEF);  {noi18n}
    X.Add('jn-snmp-rw', csHigh, ev2 = '', _('Không có community SNMP quyền ghi (read-write)'),
      _('Community read-write cho phép đổi cấu hình qua SNMP.'), IfThen(ev2 <> '', ev2, NoLine),
      'set snmp community <string> authorization read-only', CIS_JN + _('phần SNMP'), NIST_RW);  {noi18n}
    X.Add('jn-snmp-clients', csMed, ev3 = '', _('Community SNMP chỉ nhận từ máy quản lý (clients)'),
      _('Không khai báo clients thì mọi IP đều hỏi được.'),
      IfThen(ev3 <> '', ev3, IfThen(comms.Count > 0, X.EvAll('set snmp community'), _('(không dùng SNMP v1 / v2c)'))),  {noi18n}
      'set snmp community <string> clients 192.0.2.10/32', CIS_JN + _('phần SNMP'), NIST_ACL);  {noi18n}
  finally
    comms.Free;
  end;
  X.Add('jn-ntp', csMed, X.Has('set system ntp server'), _('Đồng bộ giờ NTP'),
    _('Sai giờ thì nhật ký không đối chiếu được giữa các thiết bị.'),
    IfThen(X.Has('set system ntp'), X.EvAll('set system ntp'), NoLine), 'set system ntp server 192.0.2.10', CIS_JN + 'NTP', NIST_NTP);  {noi18n}
  X.Add('jn-syslog', csMed, X.Has('set system syslog host'), _('Gửi nhật ký về máy chủ syslog'),
    _('Nhật ký chỉ trong thiết bị mất khi xoá / hỏng – không truy vết được sự cố.'),
    IfThen(X.Has('set system syslog host'), X.EvAll('set system syslog host'), NoLine),  {noi18n}
    'set system syslog host 192.0.2.10 any info', CIS_JN + 'Syslog', NIST_LOG);  {noi18n}
  X.Add('jn-md5', csLow, Pos('encrypted-password "$1$', X.L.Text) = 0, _('Băm mật khẩu bằng SHA-512 ($6$), không dùng MD5 ($1$)'),
    _('Băm MD5 bẻ được bằng máy tính thường nếu mật khẩu ngắn.'),
    IfThen(Pos('encrypted-password "$1$', X.L.Text) > 0, X.EvAll('set system root-authentication') , NoLine),  {noi18n}
    'set system login password format sha512' + LineEnding + _('# rồi đặt lại mật khẩu các tài khoản'), CIS_JN + _('phần Login / Authentication'), 'IA-5(1), SC-13');  {noi18n}
  X.Add('jn-timeout', csMed, Pos(' idle-timeout ', X.Lo.Text) > 0, _('Tự ngắt phiên quản trị bỏ quên (idle-timeout)'),
    _('Junos mặc định không ngắt phiên bỏ ngỏ.'),
    IfThen(Pos(' idle-timeout ', X.Lo.Text) > 0, X.EvAll('set system login class'), NoLine),  {noi18n}
    'set system login class ADMIN idle-timeout 10', CIS_JN + _('phần Login / Authentication'), NIST_TMO);  {noi18n}
  X.Add('jn-banner', csLow, X.Has('set system login message') or X.Has('set system login announcement'),
    _('Có banner cảnh báo khi đăng nhập'), _('Banner thông báo truy cập trái phép bị cấm & có giám sát.'),
    IfThen(X.Has('set system login message'), X.EvAll('set system login message'), NoLine),  {noi18n}
    'set system login message "' + _('Chỉ người được cấp quyền mới được truy cập.') + '"', CIS_JN + _('phần Login / Authentication'), NIST_BANNER);  {noi18n}
  X.Add('jn-aaa', csLow, X.Has('set system radius-server') or X.Has('set system tacplus-server'),
    _('Đăng nhập qua RADIUS / TACACS+ (tài khoản riêng từng người)'),
    _('Dùng chung tài khoản thì không biết ai đã đăng nhập & đổi gì.'),
    IfThen(X.Has('set system authentication-order'), X.EvAll('set system authentication-order'), NoLine),  {noi18n}
    'set system tacplus-server 192.0.2.20 secret <key>' + LineEnding + 'set system authentication-order [ tacplus password ]',  {noi18n}
    CIS_JN + _('phần Login / Authentication'), NIST_AAA);  {noi18n}
  X.Add('jn-lldp', csInfo, not X.Has('set protocols lldp interface all') or X.Has('set protocols lldp interface ge-0/0/0 disable'),
    _('Giới hạn LLDP trên cổng ra ngoài'),
    _('LLDP trên mọi cổng quảng bá tên, model, phiên bản Junos cho thiết bị đầu kia.'),
    IfThen(X.Has('set protocols lldp'), X.EvAll('set protocols lldp'), NoLine),  {noi18n}
    'set protocols lldp interface <wan-port> disable', CIS_JN + _('phần System Services'), NIST_SVC);  {noi18n}
end;

{ ---------------------------------------------------------------- điểm }

function AuditConfig(const Text: string): TCfgAudit;
var
  x: TAud;
  hint: string;
  i, tot, got: Integer;
  s: TCfgSev;
  highFail: Boolean;
begin
  x := TAud.Create(Text);
  try
    x.A.Family := DetectCfgFamily(Text, hint);
    x.A.Note := hint;
    x.A.Score := -1;
    x.A.Grade := '';
    case x.A.Family of
      cfIos: AuditIos(x);
      cfRouterOs: AuditRos(x);
      cfProCurve: AuditProCurve(x);
      cfJunos: AuditJunos(x);
    end;
    for s := Low(TCfgSev) to High(TCfgSev) do
      x.A.Fails[s] := 0;
    if Length(x.A.Checks) > 0 then
    begin
      tot := 0;
      got := 0;
      highFail := False;
      for i := 0 to High(x.A.Checks) do
      begin
        Inc(tot, SEV_W[x.A.Checks[i].Sev]);
        if x.A.Checks[i].Pass then
          Inc(got, SEV_W[x.A.Checks[i].Sev])
        else
        begin
          Inc(x.A.Fails[x.A.Checks[i].Sev]);
          if x.A.Checks[i].Sev = csHigh then
            highFail := True;
        end;
      end;
      x.A.Score := IfThen(tot > 0, Round(100 * got / tot), 100);
      if highFail then
        x.A.Score := Min(x.A.Score, HIGH_CAP);
      x.A.Grade := GradeOf(x.A.Score);
    end;
    Result := x.A;
  finally
    x.Free;
  end;
end;

function CfgScoreHistory(var D: TCfgDev; MaxVers: Integer): TCfgScorePoints;
var
  i: Integer;
  a: TCfgAudit;
begin
  Result := nil;
  for i := 0 to Min(High(D.Vers), MaxVers - 1) do
  begin
    LoadVer(D.Vers[i]);
    a := AuditConfig(D.Vers[i].Data);
    if a.Score < 0 then
      Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].When := D.Vers[i].When;
    Result[High(Result)].Score := a.Score;
    Result[High(Result)].Grade := a.Grade;
  end;
end;

function CfgScoreHistoryText(const P: TCfgScorePoints): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(P) do
    Result := Result + IfThen(Result <> '', ' · ') + FormatDateTime('dd"/"mm"/"yy', P[i].When) + ' ' +  {noi18n}
      IntToStr(P[i].Score) + ' (' + P[i].Grade + ')';
end;

function CfgAuditSummary(const A: TCfgAudit): string;
begin
  if A.Score < 0 then
    Exit(CfgFamilyName(A.Family) + IfThen(A.Note <> '', ' – ' + A.Note));
  Result := Format(_('Điểm %d/100 · hạng %s · chưa đạt: %d cao · %d trung bình · %d thấp · %d thông tin'),
    [A.Score, A.Grade, A.Fails[csHigh], A.Fails[csMed], A.Fails[csLow], A.Fails[csInfo]]);
end;

function Indent(const S, Pre: string): string;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Text := S;
    for i := 0 to sl.Count - 1 do
      sl[i] := Pre + sl[i];
    Result := TrimRight(sl.Text);
  finally
    sl.Free;
  end;
end;

function CfgAuditText(const A: TCfgAudit; const Title: string; ShowPass: Boolean): string;
var
  sl: TStringList;
  i, np: Integer;
  s: TCfgSev;
  c: TCfgCheck;
  pass: string;
begin
  sl := TStringList.Create;
  try
    if Title <> '' then
      sl.Add(Title);
    sl.Add(_('Họ cấu hình: ') + CfgFamilyName(A.Family));
    if A.Score < 0 then
    begin
      sl.Add(IfThen(A.Note <> '', A.Note, _('Chưa hỗ trợ họ cấu hình này.')));
      Exit(sl.Text);
    end;
    sl.Add(CfgAuditSummary(A));
    sl.Add(_('Cách tính: tỉ lệ trọng số quy tắc đạt (cao 10 · trung bình 5 · thấp 2 · thông tin 0); còn mục mức cao chưa đạt thì tối đa 74.') + ' ' +
      _('Chỉ phân tích bản sao lưu – không kết nối thiết bị; mật khẩu / community đã che.'));
    sl.Add('');
    for s := High(TCfgSev) downto Low(TCfgSev) do
      for i := 0 to High(A.Checks) do
      begin
        c := A.Checks[i];
        if c.Pass or (c.Sev <> s) then
          Continue;
        sl.Add(Format('[%s] %s', [CfgSevName(c.Sev), c.Title]));  {noi18n}
        sl.Add('    ' + _('Vì sao: ') + c.Why);
        if c.Evidence <> '' then
        begin
          sl.Add('    ' + _('Bằng chứng:'));
          sl.Add(Indent(c.Evidence, '      '));
        end;
        sl.Add('    ' + _('Cách sửa (mẫu):'));
        sl.Add(Indent(c.Fix, '      '));
        sl.Add('    ' + _('Tham chiếu: ') + c.Cis + ' · NIST SP 800-53: ' + c.Nist);  {noi18n}
        sl.Add('');
      end;
    np := 0;
    pass := '';
    for i := 0 to High(A.Checks) do
      if A.Checks[i].Pass then
      begin
        Inc(np);
        if ShowPass then
          sl.Add(Format('[%s] %s', [_('ĐẠT'), A.Checks[i].Title]) + IfThen(A.Checks[i].Evidence <> '',  {noi18n}
            LineEnding + Indent(A.Checks[i].Evidence, '      ')))
        else
          pass := pass + IfThen(pass <> '', ' · ') + A.Checks[i].Title;
      end;
    if not ShowPass and (np > 0) then
      sl.Add(Format(_('Đạt (%d): %s'), [np, pass]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function CfgAuditObj(const A: TCfgAudit): TJSONObject;
var
  ca: TJSONArray;
  o: TJSONObject;
  i: Integer;
const
  SEV_ID: array[TCfgSev] of string = ('info', 'low', 'medium', 'high');  {noi18n}
begin
  Result := TJSONObject.Create;
  Result.Add('family', CfgFamilyName(A.Family));  {noi18n}
  Result.Add('supported', A.Score >= 0);  {noi18n}
  if A.Note <> '' then
    Result.Add('note', A.Note);  {noi18n}
  Result.Add('score', A.Score);  {noi18n}
  Result.Add('grade', A.Grade);  {noi18n}
  Result.Add('failHigh', A.Fails[csHigh]);  {noi18n}
  Result.Add('failMedium', A.Fails[csMed]);  {noi18n}
  Result.Add('failLow', A.Fails[csLow]);  {noi18n}
  Result.Add('failInfo', A.Fails[csInfo]);  {noi18n}
  ca := TJSONArray.Create;
  for i := 0 to High(A.Checks) do
  begin
    o := TJSONObject.Create;
    o.Add('id', A.Checks[i].Id);  {noi18n}
    o.Add('severity', SEV_ID[A.Checks[i].Sev]);  {noi18n}
    o.Add('pass', A.Checks[i].Pass);  {noi18n}
    o.Add('title', A.Checks[i].Title);  {noi18n}
    o.Add('why', A.Checks[i].Why);  {noi18n}
    o.Add('evidence', A.Checks[i].Evidence);  {noi18n}
    o.Add('fix', A.Checks[i].Fix);  {noi18n}
    o.Add('cis', A.Checks[i].Cis);  {noi18n}
    o.Add('nist', A.Checks[i].Nist);  {noi18n}
    ca.Add(o);
  end;
  Result.Add('checks', ca);  {noi18n}
end;

end.
