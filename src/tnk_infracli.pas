{ tNetKit – dòng lệnh & MCP cho sức khoẻ hạ tầng: sức khoẻ cổng switch & PoE (--switch-health, MCP switch_health) và chấm điểm
  cấu hình theo chuẩn (--cfg-audit, MCP config_audit). MCP chỉ đọc kết quả đã lưu / bản sao lưu đã có – không gửi SNMP, không kết
  nối thiết bị. Mã thoát 6 = có vấn đề cần xử lý (cùng cách nhóm vận hành). Không phụ thuộc LCL. }
unit tnk_infracli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function InfraCliMode: Boolean;
function RunInfraCli: Integer;
procedure InfraHelp;

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_mcp, tnk_pro, tnk_watch, tnk_swports, tnk_swhealth,
  tnk_cfgbak, tnk_cfgaudit;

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

function Demo: Boolean;
begin
  Result := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
end;

function InfraCliMode: Boolean;
begin
  Result := HasOpt('--switch-health') or HasOpt('--cfg-audit');  {noi18n}
end;

procedure InfraHelp;
begin
  WriteLn;
  WriteLn(_('Sức khoẻ hạ tầng:'));
  WriteLn('  --switch-health [<ip switch>] [--community x] [--interval giây] [--all] [--json] [--alert]   ' +  {noi18n}
    _('lỗi CRC / FCS, va chạm muộn, song công, cổng nhảy, tốc độ tụt, PoE & ngân sách PoE (SNMP chỉ đọc)'));
  WriteLn('      ' + _('so với lần đọc trước (swhealth.json); --interval: đọc 2 lần cách N giây · không IP = kết quả đã lưu · --all: đọc mọi switch (PRO)'));  {noi18n}
  WriteLn('  --cfg-audit [<ip|tên|tệp>] [--versions 10] [--pass] [--json]   ' +  {noi18n}
    _('chấm điểm cấu hình theo chuẩn (CIS / NIST SP 800-53) từ bản sao lưu đã có – không kết nối thiết bị'));
  WriteLn('      ' + _('Cisco IOS / IOS-like, MikroTik RouterOS, HPE / Aruba ProCurve, Juniper (display set); --versions: điểm theo phiên bản · --pass: cả mục đạt'));  {noi18n}
end;

{ ---------------------------------------------------------------- sức khoẻ cổng switch }

function LoadSwBook: TSwitchBook;
begin
  Result := TSwitchBook.Create;
  Result.Load(SwitchesFile);
  if (Result.Count = 0) and Demo then
    DemoSwitches(Result);
end;

function LoadHealth: TSwHealths;
begin
  Result := LoadSwHealth;
  if (Length(Result) = 0) and Demo then
    Result := DemoSwHealth;
end;

function ReadOne(Bk: TSwitchBook; var All: TSwHealths; Sw: TSwitch; const Comm: string; Interval: Integer;
  out H: TSwHealth): Boolean;
var
  i: Integer;
  prev: TSwHealth;
begin
  prev := Default(TSwHealth);
  i := FindSwHealth(All, Sw.Ip);
  if i >= 0 then
    prev := All[i];
  Result := ReadSwHealth(Sw, Comm, 1500, prev, H);
  if Result and (Interval > 0) then
  begin
    Sleep(1000 * Interval);
    prev := H;
    Result := ReadSwHealth(Sw, Comm, 1500, prev, H);
  end;
  if Result then
    PutSwHealth(All, H);
end;

function CmdSwitchHealth: Integer;
var
  bk: TSwitchBook;
  all, shown: TSwHealths;
  ip, comm, host, err: string;
  sw: TSwitch;
  h: TSwHealth;
  i, worst, iv: Integer;
  al, a1: TAlertArray;
begin
  Result := 0;
  bk := LoadSwBook;
  all := LoadHealth;
  shown := nil;
  try
    comm := OptVal('--community', Store.Settings.SnmpCommunity);  {noi18n}
    iv := EnsureRange(StrToIntDef(OptVal('--interval', '0'), 0), 0, 600);  {noi18n}
    ip := OptVal('--switch-health');  {noi18n}
    if StartsStr('--', ip) then
      ip := '';
    if ip <> '' then
    begin
      host := Copy(ip, 1, Pos(':', ip + ':') - 1);
      if not CheckScope(host, Store.Settings, err) then
      begin
        WriteLn(StdErr, err);
        Exit(3);
      end;
      sw := bk.Add(ip);
      if HasOpt('--community') then  {noi18n}
        sw.Community := OptVal('--community');  {noi18n}
      AuditLog('switch-health', ip);  {noi18n}
      if Demo then
      begin
        i := FindSwHealth(all, ip);
        if i < 0 then
        begin
          WriteLn(_('Bản mẫu: không đọc switch thật.'));
          Exit(1);
        end;
        h := all[i];
      end
      else if not ReadOne(bk, all, sw, comm, iv, h) then
      begin
        WriteLn(IfThen(h.Err <> '', h.Err, sw.Err));
        Exit(2);
      end;
      SetLength(shown, 1);
      shown[0] := h;
      if not Demo then
        bk.Save(SwitchesFile);
    end
    else if HasOpt('--all') then  {noi18n}
    begin
      if not ProAllowed(pfSwitchAll) then
      begin
        WriteLn(ProLockedMsg(pfSwitchAll));
        Exit(4);
      end;
      AuditLog('switch-health', 'all');  {noi18n}
      for i := 0 to bk.Count - 1 do
        if not Demo then
        begin
          if not CheckScope(Copy(bk[i].Ip, 1, Pos(':', bk[i].Ip + ':') - 1), Store.Settings, err) then
            Continue;
          if not ReadOne(bk, all, bk[i], comm, 0, h) then
          begin
            h.Ip := bk[i].Ip;
            PutSwHealth(shown, h);
            Continue;
          end;
        end;
      if not Demo then
        bk.Save(SwitchesFile);
      for i := 0 to High(all) do
        PutSwHealth(shown, all[i]);
    end
    else
      shown := Copy(all);
    if Length(shown) = 0 then
    begin
      WriteLn(_('Chưa có kết quả sức khoẻ cổng. Đọc: --switch-health <ip switch> --community <chuỗi đọc>.'));
      Exit(1);
    end;
    worst := -1;
    for i := 0 to High(shown) do
      worst := Max(worst, SwhWorst(shown[i]));
    if HasOpt('--json') then  {noi18n}
      WriteLn(SwHealthJson(shown))
    else
      for i := 0 to High(shown) do
      begin
        Write(SwHealthText(shown[i]));
        WriteLn;
      end;
    if HasOpt('--alert') then  {noi18n}
    begin
      al := nil;
      for i := 0 to High(all) do
      begin
        a1 := BuildSwHealthAlerts(all[i]);
        al := Concat(al, a1);
      end;
      if Length(al) > 0 then
        if not SendAlerts(al, _('Sức khoẻ cổng switch'), Store.Settings, err) then
          WriteLn(StdErr, err);
    end;
    if not Demo then
      SaveSwHealth(all);
    if worst >= 1 then
      Result := 6;
  finally
    bk.Free;
  end;
end;

{ ---------------------------------------------------------------- chấm điểm cấu hình }

function LoadDevsAll: TCfgDevs;
begin
  Result := LoadCfgDevs;
  if (Length(Result) = 0) and Demo then
    Result := DemoCfgDevs;
end;

function DevTitle(const D: TCfgDev): string;
begin
  Result := IfThen(D.Name <> '', D.Name + ' (' + D.Ip + ')', D.Ip);
  if Length(D.Vers) > 0 then
    Result := Result + ' · ' + Format(_('bản %s'), [FormatDateTime('dd"/"mm"/"yyyy hh:nn', D.Vers[0].When)]);  {noi18n}
end;

function AuditDevText(var D: TCfgDev; Versions: Integer; ShowPass: Boolean; out A: TCfgAudit): string;
var
  pts: TCfgScorePoints;
begin
  if Length(D.Vers) = 0 then
  begin
    A := AuditConfig('');
    Exit(DevTitle(D) + LineEnding + _('Chưa có bản sao lưu.') + LineEnding);
  end;
  LoadVer(D.Vers[0]);
  A := AuditConfig(D.Vers[0].Data);
  Result := CfgAuditText(A, Format(_('Chấm điểm cấu hình – %s'), [DevTitle(D)]), ShowPass);
  if (A.Score >= 0) and (Length(D.Vers) > 1) and (Versions > 1) then
  begin
    pts := CfgScoreHistory(D, Versions);
    if Length(pts) > 1 then
      Result := Result + _('Điểm theo phiên bản (mới nhất trước): ') + CfgScoreHistoryText(pts) + LineEnding;
  end;
end;

function CmdCfgAudit: Integer;
var
  devs: TCfgDevs;
  arg, txt: string;
  i, idx, nv: Integer;
  a: TCfgAudit;
  arr: TJSONArray;
  o: TJSONObject;
  pts: TCfgScorePoints;
  hp: TJSONArray;
  bad: Boolean;
begin
  Result := 0;
  bad := False;
  arg := OptVal('--cfg-audit');  {noi18n}
  if StartsStr('--', arg) then
    arg := '';
  nv := EnsureRange(StrToIntDef(OptVal('--versions', '10'), 10), 1, 200);  {noi18n}
  { tệp cấu hình bất kỳ (không cần đã sao lưu) }
  if (arg <> '') and FileExists(arg) then
  begin
    AuditLog('cfg-audit', 'file ' + ExtractFileName(arg));  {noi18n}
    a := AuditConfig(ReadText(arg));
    if HasOpt('--json') then  {noi18n}
    begin
      o := CfgAuditObj(a);
      try
        o.Add('file', ExtractFileName(arg));  {noi18n}
        WriteLn(o.FormatJSON);
      finally
        o.Free;
      end;
    end
    else
      Write(CfgAuditText(a, Format(_('Chấm điểm cấu hình – %s'), [ExtractFileName(arg)]), HasOpt('--pass')));  {noi18n}
    if a.Score < 0 then
      Exit(2);
    if a.Fails[csHigh] > 0 then
      Result := 6;
    Exit;
  end;
  devs := LoadDevsAll;
  if arg <> '' then
  begin
    idx := FindCfgDev(devs, arg);
    if idx < 0 then
    begin
      WriteLn(StdErr, Format(_('Không thấy thiết bị / tệp: %s'), [arg]));
      Exit(1);
    end;
    devs := Copy(devs, idx, 1);
  end;
  if Length(devs) = 0 then
  begin
    WriteLn(_('Chưa có bản sao lưu cấu hình nào.'));
    Exit(1);
  end;
  AuditLog('cfg-audit', IfThen(arg <> '', arg, Format('all %d', [Length(devs)])));  {noi18n}
  if HasOpt('--json') then  {noi18n}
  begin
    arr := TJSONArray.Create;
    try
      for i := 0 to High(devs) do
      begin
        if Length(devs[i].Vers) = 0 then
          Continue;
        LoadVer(devs[i].Vers[0]);
        a := AuditConfig(devs[i].Vers[0].Data);
        o := CfgAuditObj(a);
        o.Add('ip', devs[i].Ip);  {noi18n}
        o.Add('name', devs[i].Name);  {noi18n}
        o.Add('version', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', devs[i].Vers[0].When));  {noi18n}
        if (a.Score >= 0) and (Length(devs[i].Vers) > 1) then
        begin
          pts := CfgScoreHistory(devs[i], nv);
          hp := TJSONArray.Create;
          for idx := 0 to High(pts) do
            hp.Add(TJSONObject.Create(['when', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', pts[idx].When),  {noi18n}
              'score', pts[idx].Score, 'grade', pts[idx].Grade]));  {noi18n}
          o.Add('history', hp);  {noi18n}
        end;
        if a.Fails[csHigh] > 0 then
          bad := True;
        arr.Add(o);
      end;
      WriteLn(arr.FormatJSON);
    finally
      arr.Free;
    end;
  end
  else
    for i := 0 to High(devs) do
    begin
      txt := AuditDevText(devs[i], nv, HasOpt('--pass'), a);  {noi18n}
      if a.Fails[csHigh] > 0 then
        bad := True;
      Write(txt);
      WriteLn;
    end;
  if bad then
    Result := 6;
end;

function RunInfraCli: Integer;
begin
  Result := 0;
  if HasOpt('--switch-health') then  {noi18n}
    Result := CmdSwitchHealth
  else if HasOpt('--cfg-audit') then  {noi18n}
    Result := CmdCfgAudit;
end;

{ ---------------------------------------------------------------- MCP (chỉ đọc) }

function TSwHealthTool(Args: TJSONObject; out IsError: Boolean): string;
var
  all: TSwHealths;
  ip: string;
  i: Integer;
begin
  IsError := False;
  all := LoadHealth;
  ip := ArgStr(Args, 'ip');  {noi18n}
  if Length(all) = 0 then
    Exit(_('Chưa có kết quả sức khoẻ cổng. Đọc: --switch-health <ip switch> --community <chuỗi đọc>.'));
  Result := '';
  for i := 0 to High(all) do
    if (ip = '') or (all[i].Ip = ip) or SameText(all[i].Name, ip) then
      Result := Result + SwHealthText(all[i]) + LineEnding;
  if Result = '' then
    Result := Format(_('Chưa đọc sức khoẻ switch %s.'), [ip]);
end;

function TCfgAuditTool(Args: TJSONObject; out IsError: Boolean): string;
var
  devs: TCfgDevs;
  dev: string;
  i: Integer;
  a: TCfgAudit;
begin
  IsError := False;
  devs := LoadDevsAll;
  dev := ArgStr(Args, 'device');  {noi18n}
  if Length(devs) = 0 then
    Exit(_('Chưa có bản sao lưu cấu hình nào.'));
  Result := '';
  for i := 0 to High(devs) do
    if (dev = '') or (FindCfgDev(Copy(devs, i, 1), dev) = 0) then
      Result := Result + AuditDevText(devs[i], 10, False, a) + LineEnding;
  if Result = '' then
    Result := Format(_('Không thấy thiết bị / tệp: %s'), [dev]);
end;

initialization
  McpRegister('switch_health', 'Switch port health',
    'Sức khoẻ cổng switch lần đọc gần nhất (SNMP chỉ đọc, đã lưu): lỗi CRC / FCS và lỗi nhận tăng giữa 2 lần đọc (IF-MIB RFC 2863, EtherLike-MIB RFC 3635), va chạm muộn, bán song công, cổng nhảy (ifLastChange), cổng gigabit chạy 100 Mb/s, PoE từng cổng & ngân sách PoE (RFC 3621) – kèm nguyên nhân, cách xử lý, căn cứ. ip=<IP hoặc tên switch>, bỏ trống = mọi switch.',  {noi18n}
    '{"type":"object","properties":{"ip":{"type":"string","description":"IP hoặc tên switch"}}}', True, @TSwHealthTool);  {noi18n}
  McpRegister('config_audit', 'Config audit',
    'Chấm điểm cấu hình thiết bị theo chuẩn từ bản sao lưu đã có (không kết nối thiết bị): Cisco IOS / IOS-like, MikroTik RouterOS, HPE / Aruba ProCurve, Juniper (set). Telnet / HTTP quản trị, SSH v1, SNMP public / RW / không ACL, NTP, syslog, mật khẩu yếu, banner, timeout phiên, AAA, dịch vụ thừa, CDP / LLDP. Điểm 0–100 + hạng, tham chiếu CIS / NIST SP 800-53, bằng chứng đã che mật khẩu. device=<IP hoặc tên>, bỏ trống = mọi thiết bị.',  {noi18n}
    '{"type":"object","properties":{"device":{"type":"string","description":"IP hoặc tên thiết bị đã sao lưu cấu hình"}}}', True, @TCfgAuditTool);  {noi18n}

end.
