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
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_mcp, tnk_report, tnk_pro, tnk_linequal, tnk_swports, tnk_ipam, tnk_wifi, tnk_labels, tnk_scan, tnk_jobs, tnk_handover;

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
  Result := HasOpt('--line-quality') or HasOpt('--switch-ports') or HasOpt('--ip-plan') or HasOpt('--wifi') or HasOpt('--labels') or HasOpt('--handover');  {noi18n}
end;

procedure FieldHelp;
begin
  WriteLn;
  WriteLn(_('Bộ công cụ hiện trường:'));
  WriteLn('  --line-quality [--duration 60] [--interval 1]     ' + _('chất lượng đường truyền 3 chặng: mạng nội bộ · nhà mạng · Internet'));  {noi18n}
  WriteLn('      [--lan <ip>] [--isp <ip>] [--internet <ip[:cổng]>] [--label <ghi chú>] [--json] [--report <file.html>] [--clean]');  {noi18n}
  WriteLn('                                                    ' + Format(_('đo trên %d phút / liên tục (--duration 0) là PRO'), [LQ_FREE_SEC div 60]));  {noi18n}
  WriteLn('  --switch-ports [<ip switch>] [--community x] [--traffic [giây]]   ' + _('đọc switch qua SNMP: cổng, MAC từng cổng (FDB), LLDP, access / uplink; --traffic: lưu lượng vào / ra từng cổng'));  {noi18n}
  WriteLn('      [--mac <MAC>] [--all] [--add <ip>] [--del <ip>] [--json]   ' + _('--mac: thiết bị cắm cổng nào · --all: đọc mọi switch (PRO)'));  {noi18n}
  WriteLn('  --ip-plan [<mạng/CIDR>] [--name x]               ' + _('địa chỉ IP: đang dùng, offline, vùng DHCP, giữ chỗ, xung đột IP'));  {noi18n}
  WriteLn('      [--free [5]] [--near <ip>]                   ' + _('IP trống đề xuất, đã thử lại bằng ping + ARP'));  {noi18n}
  WriteLn('      [--dhcp <từ-đến>] [--reserve <ip> --note x] [--unreserve <ip>]   ' + _('khai báo vùng DHCP, giữ chỗ (từ mạng thứ 2: PRO)'));  {noi18n}
  WriteLn('  --labels --out <file.html> [--sheet tape|a4|wrap] [--tag TS-] [--no-qr] [--ip <ip,ip…>]   ' + _('nhãn thiết bị (lần quét gần nhất)'));  {noi18n}
  WriteLn('      [--cable R1-PP1 --range 1-24 [--site T2] [--one-end]] [--clean]   ' + _('nhãn cáp TIA-606 · --clean: không ghi tNetKit (PRO)'));  {noi18n}
  WriteLn('  --wifi [--json] [--room <tên phòng>] [--survey-clear]   ' + _('Wi-Fi xung quanh: kênh, độ rộng, dBm, nhiễu, gợi ý kênh; --room: ghi khảo sát phòng này'));  {noi18n}
  WriteLn('  --handover <file.html> [--target <dải>] [--title x] [--org x] [--author x] [--clean]   ' + _('hồ sơ mạng bàn giao từ lần quét gần nhất, không chứa mật khẩu (PRO)'));  {noi18n}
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

{ ---------------------------------------------------------------- switch & cổng }

function LoadBook: TSwitchBook;
begin
  Result := TSwitchBook.Create;
  Result.Load(SwitchesFile);
  if (Result.Count = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    DemoSwitches(Result);
end;

function CmdSwitchPorts: Integer;
var
  bk: TSwitchBook;
  sw: TSwitch;
  ip, comm, mac: string;
  i, bad: Integer;
  l: TSwLoc;
  demo: Boolean;
begin
  Result := 0;
  demo := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
  bk := LoadBook;
  try
    comm := OptVal('--community', Store.Settings.SnmpCommunity);  {noi18n}
    if OptVal('--add') <> '' then  {noi18n}
    begin
      bk.Add(OptVal('--add'));  {noi18n}
      if HasOpt('--community') then  {noi18n}
        bk.Find(OptVal('--add')).Community := OptVal('--community');  {noi18n}
      if not demo then
        bk.Save(SwitchesFile);
      WriteLn(_('Đã thêm switch: ') + OptVal('--add'));  {noi18n}
      Exit;
    end;
    if OptVal('--del') <> '' then  {noi18n}
    begin
      for i := bk.Count - 1 downto 0 do
        if bk[i].Ip = OptVal('--del') then  {noi18n}
          bk.Delete(i);
      if not demo then
        bk.Save(SwitchesFile);
      Exit;
    end;
    ip := OptVal('--switch-ports');  {noi18n}
    if StartsStr('--', ip) then
      ip := '';
    mac := NormMac(OptVal('--mac'));  {noi18n}
    if (OptVal('--mac') <> '') and (mac = '') then  {noi18n}
    begin
      WriteLn(Format(_('MAC không hợp lệ: %s'), [OptVal('--mac')]));  {noi18n}
      Exit(1);
    end;
    if ip <> '' then
    begin
      { đọc một switch – miễn phí }
      sw := bk.Add(ip);
      if HasOpt('--community') then  {noi18n}
        sw.Community := OptVal('--community');  {noi18n}
      AuditLog('switch-ports', ip);  {noi18n}
      if not ReadSwitch(sw, comm, 1500) then
      begin
        WriteLn(sw.Err);
        if not demo then
          bk.Save(SwitchesFile);
        Exit(1);
      end;
      { --traffic [giây]: đọc bộ đếm lần 2 sau N giây → tốc độ vào / ra từng cổng }
      if HasOpt('--traffic') then  {noi18n}
      begin
        Sleep(1000 * EnsureRange(StrToIntDef(OptVal('--traffic', '5'), 5), 1, 300));  {noi18n}
        ReadSwitchCounters(sw, comm, 1500);
      end;
      if not demo then
        bk.Save(SwitchesFile);
    end
    else if HasOpt('--all') or ((mac <> '') and HasOpt('--refresh')) then  {noi18n}
    begin
      if HasOpt('--all') and not ProAllowed(pfSwitchAll) then  {noi18n}
      begin
        WriteLn(ProLockedMsg(pfSwitchAll));
        Exit(4);
      end;
      AuditLog('switch-ports', 'all');  {noi18n}
      bad := 0;
      if not demo then
        for i := 0 to bk.Count - 1 do
          if not ReadSwitch(bk[i], comm, 1500) then
            Inc(bad);
      if not demo then
        bk.Save(SwitchesFile);
      if bad > 0 then
        Result := 1;
    end;
    if bk.Count = 0 then
    begin
      WriteLn(_('Chưa có switch nào. Thêm: --switch-ports <ip switch> --community <chuỗi đọc>.'));
      Exit(1);
    end;
    if mac <> '' then
    begin
      l := bk.Locate(mac);
      if l.Sw = nil then
      begin
        WriteLn(Format(_('Không thấy %s trong bảng MAC của switch nào (thiết bị tắt lâu, cắm qua Wi-Fi / switch không quản lý, hoặc chưa đọc switch).'), [mac]));
        Exit(2);
      end;
      WriteLn(mac + ' → ' + bk.LocText(mac));
      WriteLn('  ' + RoleName(l.Sw.Role(l.Port)) + IfThen(l.Sw.Ports[l.Port].Alias <> '', ' · "' + l.Sw.Ports[l.Port].Alias + '"'));
      Exit;
    end;
    if HasOpt('--json') then  {noi18n}
      WriteLn(bk.ToJsonText)
    else if ip <> '' then
      Write(bk.ToText(bk.Find(ip)))
    else
      Write(bk.ToText);
  finally
    bk.Free;
  end;
end;

{ ---------------------------------------------------------------- địa chỉ IP }

function CmdIpPlan: Integer;
var
  plan: TIpPlan;
  n: TIpNet;
  f: TIpFacts;
  cidr, err, v: string;
  demo, changed: Boolean;
  a, b, nearIp: TIPv4;
  fr: TIpArray;
  i, cnt: Integer;
  nets: TStringArray;
begin
  Result := 0;
  demo := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
  plan := TIpPlan.Create;
  f := TIpFacts.Create;
  try
    plan.Load(IpPlanFile);
    if (plan.Count = 0) and demo then
      DemoIpPlan(plan);
    cidr := OptVal('--ip-plan');  {noi18n}
    if StartsStr('--', cidr) then
      cidr := '';
    if cidr = '' then
    begin
      if plan.Count > 0 then
        cidr := plan[0].Cidr
      else
      begin
        nets := LocalSubnets(0);
        if Length(nets) = 0 then
        begin
          WriteLn(_('Không tìm thấy mạng của máy này – ghi rõ: --ip-plan 192.168.1.0/24'));
          Exit(1);
        end;
        cidr := nets[0];
      end;
    end;
    n := nil;
    if StrToIp(Copy(cidr, 1, Pos('/', cidr + '/') - 1), a) then
      n := plan.NetOf(a);
    if (n <> nil) and (Pos('/', cidr) > 0) and (n.Cidr <> cidr) then
      n := nil;
    changed := False;
    if n = nil then
    begin
      if not IpamMultiAllowed(plan.Count) then
      begin
        WriteLn(ProLockedMsg(pfIpamMulti));
        Exit(4);
      end;
      n := plan.Add(cidr, err);
      if n = nil then
      begin
        WriteLn(err);
        Exit(1);
      end;
      changed := True;
    end;
    if HasOpt('--name') then  {noi18n}
    begin
      n.Name := OptVal('--name');  {noi18n}
      changed := True;
    end;
    v := OptVal('--dhcp');  {noi18n}
    if v <> '' then
    begin
      if not StrToIp(Copy(v, 1, Pos('-', v) - 1), a) or not StrToIp(Copy(v, Pos('-', v) + 1, 99), b) or
        not n.Contains(a) or not n.Contains(b) then
      begin
        WriteLn(Format(_('Vùng DHCP không hợp lệ: %s (VD 192.168.1.100-192.168.1.199, trong mạng %s)'), [v, n.Cidr]));
        Exit(1);
      end;
      SetLength(n.Dhcp, 1);
      n.Dhcp[0].Lo := Min(a, b);
      n.Dhcp[0].Hi := Max(a, b);
      changed := True;
    end;
    v := OptVal('--reserve');  {noi18n}
    if v <> '' then
    begin
      if not StrToIp(v, a) or not n.Contains(a) then
      begin
        WriteLn(Format(_('IP không thuộc mạng %s: %s'), [n.Cidr, v]));
        Exit(1);
      end;
      n.SetReserve(a, IfThen(OptVal('--note') <> '', OptVal('--note'), _('giữ chỗ')));  {noi18n}
      changed := True;
    end;
    v := OptVal('--unreserve');  {noi18n}
    if (v <> '') and StrToIp(v, a) then
    begin
      n.SetReserve(a, '');
      changed := True;
    end;
    if changed and not demo then
      plan.Save(IpPlanFile);
    f.Collect(nil);
    if HasOpt('--free') then  {noi18n}
    begin
      cnt := StrToIntDef(OptVal('--free', '5'), 5);  {noi18n}
      if cnt < 1 then
        cnt := 5;
      nearIp := 0;
      if OptVal('--near') <> '' then  {noi18n}
        StrToIp(OptVal('--near'), nearIp);  {noi18n}
      AuditLog('ip-plan', 'free ' + n.Cidr);  {noi18n}
      fr := SuggestFree(n, f, nearIp, cnt, not demo);
      if Length(fr) = 0 then
      begin
        WriteLn(_('Không còn IP trống ngoài vùng DHCP.'));
        Exit(2);
      end;
      WriteLn(Format(_('IP trống trong %s (đã thử ping + ARP, ngoài vùng DHCP, chưa giữ chỗ, chưa từng thấy):'), [n.Cidr]));
      for i := 0 to High(fr) do
        WriteLn('  ' + IpToStr(fr[i]));
      Exit;
    end;
    Write(PlanText(n, f));
  finally
    f.Free;
    plan.Free;
  end;
end;

{ ---------------------------------------------------------------- Wi-Fi }

function CmdWifi: Integer;
var
  aps: TWifiAps;
  rooms: TWifiRooms;
  room: TWifiRoom;
  err, nm: string;
  demo: Boolean;
begin
  Result := 0;
  demo := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
  rooms := LoadRooms;
  if (Length(rooms) = 0) and demo then
    rooms := DemoRooms;
  if HasOpt('--survey-clear') then  {noi18n}
  begin
    rooms := nil;
    if not demo then
      SaveRooms(rooms);
    WriteLn(_('Đã xoá dữ liệu khảo sát theo phòng.'));
    Exit;
  end;
  if demo then
    aps := DemoWifi
  else if not ScanWifi(aps, err) then
  begin
    WriteLn(StdErr, err);
    Exit(1);
  end;
  AuditLog('wifi', Format('scan %d', [Length(aps)]));  {noi18n}
  nm := OptVal('--room');  {noi18n}
  if nm <> '' then
  begin
    if not MakeRoom(nm, aps, ConnectedSsid(aps), room) then
    begin
      WriteLn(StdErr, _('Máy này chưa kết nối Wi-Fi – kết nối vào mạng cần khảo sát rồi ghi lại.'));
      Exit(2);
    end;
    SetLength(rooms, Length(rooms) + 1);
    rooms[High(rooms)] := room;
    if not demo then
      SaveRooms(rooms);
  end;
  if HasOpt('--json') then  {noi18n}
    WriteLn(WifiJson(aps, rooms))
  else
    Write(WifiText(aps, rooms));
end;

{ ---------------------------------------------------------------- in nhãn }

function CmdLabels: Integer;
var
  o: TLabelOpts;
  devs: TDeviceArray;
  ld: TLabelDevs;
  tg, fn, v, cab: string;
  when: TDateTime;
  i, k: Integer;
  ips: TStringList;
  items: TLabelItems;
begin
  Result := 0;
  o := DefaultLabelOpts;
  fn := OptVal('--out');  {noi18n}
  if fn = '' then
  begin
    WriteLn(StdErr, _('Thiếu --out <tệp.html>.'));
    Exit(2);
  end;
  v := LowerCase(OptVal('--sheet', 'tape'));  {noi18n}
  if v = 'a4' then  {noi18n}
    o.Sheet := lsA4
  else if v = 'wrap' then  {noi18n}
    o.Sheet := lsWrap;
  o.ShowQr := not HasOpt('--no-qr');  {noi18n}
  o.TagPrefix := OptVal('--tag');  {noi18n}
  if HasOpt('--clean') then  {noi18n}
  begin
    if not ProAllowed(pfCleanReport) then
    begin
      WriteLn(StdErr, ProLockedMsg(pfCleanReport));
      Exit(4);
    end;
    o.Clean := True;
  end;
  cab := OptVal('--cable');  {noi18n}
  ld := nil;
  if HasOpt('--cable') then  {noi18n}
  begin
    o.Kind := lkCable;
    k := Pos('-', cab);
    if k > 0 then
    begin
      o.Rack := Copy(cab, 1, k - 1);
      o.Panel := Copy(cab, k + 1, 50);
    end
    else
    begin
      o.Rack := cab;
      o.Panel := '';
    end;
    o.Site := OptVal('--site');  {noi18n}
    v := OptVal('--range', '1-24');  {noi18n}
    k := Pos('-', v);
    if k > 0 then
    begin
      o.PortFrom := StrToIntDef(Copy(v, 1, k - 1), 1);
      o.PortTo := StrToIntDef(Copy(v, k + 1, 9), o.PortFrom);
    end
    else
    begin
      o.PortFrom := StrToIntDef(v, 1);
      o.PortTo := o.PortFrom;
    end;
    o.PortTo := Min(o.PortTo, o.PortFrom + 575);
    o.BothEnds := not HasOpt('--one-end');  {noi18n}
  end
  else if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
    ld := DemoLabelDevs
  else
  begin
    devs := LoadLastScan('', tg, when);
    if Length(devs) = 0 then
    begin
      WriteLn(StdErr, _('Chưa có lần quét nào – quét trước (--scan) rồi in nhãn.'));
      Exit(2);
    end;
    ips := TStringList.Create;
    try
      ips.Delimiter := ',';
      ips.StrictDelimiter := True;
      ips.DelimitedText := OptVal('--ip');  {noi18n}
      for i := 0 to High(devs) do
        if (ips.Count = 0) or (ips.IndexOf(IpToStr(devs[i].Ip)) >= 0) then
        begin
          SetLength(ld, Length(ld) + 1);
          ld[High(ld)] := LabelDevOf(devs[i]);
        end;
    finally
      ips.Free;
      for i := 0 to High(devs) do
        devs[i].Free;
    end;
  end;
  items := BuildLabels(o, ld);
  if Length(items) = 0 then
  begin
    WriteLn(StdErr, _('Không có nhãn nào để in.'));
    Exit(2);
  end;
  WriteText(fn, LabelsHtml(o, items));
  AuditLog('labels', Format('%d -> %s', [Length(items), ExtractFileName(fn)]));  {noi18n}
  WriteLn(Format(_('Đã ghi %d nhãn: %s'), [Length(items), fn]));
end;

{ ---------------------------------------------------------------- hồ sơ mạng bàn giao }

function CmdHandover: Integer;
var
  fn, tg, t2: string;
  hist: THistArray;
  devs, prev: TDeviceArray;
  diff: TDiffArray;
  when, w2: TDateTime;
  routes: TScanRoutes;
  o: TReportOpts;
  i: Integer;
begin
  fn := OptVal('--handover');  {noi18n}
  if (fn = '') or (Copy(fn, 1, 2) = '--') then
  begin
    WriteLn(StdErr, _('Thiếu tệp: --handover <tệp.html>.'));
    Exit(2);
  end;
  if not ProAllowed(pfHandover) then
  begin
    WriteLn(StdErr, ProLockedMsg(pfHandover));
    Exit(4);
  end;
  if HasOpt('--clean') and not ProAllowed(pfCleanReport) then  {noi18n}
  begin
    WriteLn(StdErr, ProLockedMsg(pfCleanReport));
    Exit(4);
  end;
  tg := OptVal('--target');  {noi18n}
  hist := ListHistory;
  devs := nil;
  routes := nil;
  diff := nil;
  for i := 0 to High(hist) do
    if (tg = '') or (hist[i].Target = tg) then
    begin
      devs := LoadScan(hist[i].FileName, tg, when);
      routes := LoadScanRoutes(hist[i].FileName);
      // so với lần quét trước cùng dải (nếu có) để có phần Thay đổi
      if i < High(hist) then
      begin
        prev := LoadScan(hist[i + 1].FileName, t2, w2);
        if t2 = tg then
          diff := DiffScans(prev, devs);
      end;
      Break;
    end;
  if devs = nil then
  begin
    WriteLn(StdErr, _('Chưa có lần quét nào – chạy --scan trước.'));
    Exit(2);
  end;
  o := DefaultReportOpts;
  o.Title := OptVal('--title');  {noi18n}
  o.Org := OptVal('--org', Store.Settings.ReportOrg);  {noi18n}
  o.Author := OptVal('--author', Store.Settings.ReportAuthor);  {noi18n}
  o.Clean := HasOpt('--clean');  {noi18n}
  WriteText(fn, ReportHtml(BuildHandover(o, tg, when, devs, diff, nil, '', routes)));
  AuditLog('handover', fn);  {noi18n}
  WriteLn(_('Đã ghi hồ sơ mạng bàn giao: ') + fn);
  Result := 0;
end;

function RunFieldCli: Integer;
begin
  Result := 0;
  if HasOpt('--line-quality') then  {noi18n}
    Result := CmdLineQuality
  else if HasOpt('--switch-ports') then  {noi18n}
    Result := CmdSwitchPorts
  else if HasOpt('--ip-plan') then  {noi18n}
    Result := CmdIpPlan
  else if HasOpt('--wifi') then  {noi18n}
    Result := CmdWifi
  else if HasOpt('--labels') then  {noi18n}
    Result := CmdLabels
  else if HasOpt('--handover') then  {noi18n}
    Result := CmdHandover;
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

function TSwitchTool(Args: TJSONObject; out IsError: Boolean): string;
var
  bk: TSwitchBook;
  mac: string;
begin
  IsError := False;
  bk := LoadBook;
  try
    mac := NormMac(ArgStr(Args, 'mac'));  {noi18n}
    if bk.Count = 0 then
      Exit(_('Chưa có switch nào. Thêm: --switch-ports <ip switch> --community <chuỗi đọc>.'));
    if mac <> '' then
    begin
      if bk.LocText(mac) = '' then
        Result := Format(_('Không thấy %s trong bảng MAC của switch nào (thiết bị tắt lâu, cắm qua Wi-Fi / switch không quản lý, hoặc chưa đọc switch).'), [mac])
      else
        Result := mac + ' → ' + bk.LocText(mac);
    end
    else
      Result := bk.ToText;
  finally
    bk.Free;
  end;
end;

function TIpPlanTool(Args: TJSONObject; out IsError: Boolean): string;
var
  plan: TIpPlan;
  f: TIpFacts;
  n: TIpNet;
  a: TIPv4;
  cidr: string;
  nets: TStringArray;
  err: string;
begin
  IsError := False;
  plan := TIpPlan.Create;
  f := TIpFacts.Create;
  try
    plan.Load(IpPlanFile);
    if (plan.Count = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
      DemoIpPlan(plan);
    cidr := ArgStr(Args, 'network');  {noi18n}
    n := nil;
    if (cidr <> '') and StrToIp(Copy(cidr, 1, Pos('/', cidr + '/') - 1), a) then
      n := plan.NetOf(a)
    else if plan.Count > 0 then
      n := plan[0];
    if n = nil then
    begin
      if cidr = '' then
      begin
        nets := LocalSubnets(0);
        if Length(nets) > 0 then
          cidr := nets[0];
      end;
      n := plan.Add(cidr, err);
      if n = nil then
      begin
        IsError := True;
        Exit(err);
      end;
    end;
    f.Collect(nil);
    Result := PlanText(n, f);
  finally
    f.Free;
    plan.Free;
  end;
end;

function TWifiTool(Args: TJSONObject; out IsError: Boolean): string;
var
  aps: TWifiAps;
  rooms: TWifiRooms;
  err: string;
begin
  IsError := False;
  rooms := LoadRooms;
  if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
  begin
    aps := DemoWifi;
    if Length(rooms) = 0 then
      rooms := DemoRooms;
  end
  else if not ScanWifi(aps, err) then
  begin
    IsError := True;
    Exit(err);
  end;
  AuditLog('wifi', 'mcp');  {noi18n}
  Result := WifiText(aps, rooms);
end;

initialization
  GOut := TOut.Create;
  McpRegister('wifi_scan', 'Wi-Fi networks',
    'Mạng Wi-Fi xung quanh máy này (chỉ đọc): SSID, BSSID, kênh, băng tần, độ rộng kênh, tín hiệu dBm, bảo mật; phân tích nhiễu cùng kênh / chồng lấn, gợi ý kênh (2.4 GHz: 1/6/11; 5 GHz: 36–48, 149–161) và kết quả khảo sát theo phòng đã ghi.',  {noi18n}
    '{"type":"object","properties":{}}', True, @TWifiTool);  {noi18n}
  McpRegister('ip_plan', 'IP addresses',
    'Bảng địa chỉ IP của một mạng (IPAM): đang dùng, offline (đã biết), vùng cấp phát DHCP, giữ chỗ (ghi chú người dùng), xung đột IP (cùng IP, MAC khác qua các lần quét), IP trống đề xuất ngoài vùng DHCP. network=<CIDR>, mặc định mạng đầu tiên. Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{"network":{"type":"string","description":"VD 192.168.1.0/24"}}}', True, @TIpPlanTool);  {noi18n}
  McpRegister('switch_ports', 'Switches & ports',
    'Kết quả đọc switch gần nhất (SNMP, chỉ đọc): từng cổng (tên, up/down, tốc độ, mô tả), MAC thấy trên cổng (bảng FDB – BRIDGE-MIB / Q-BRIDGE-MIB), hàng xóm LLDP, cổng truy nhập (access) hay nối lên (uplink / trunk). mac=<MAC>: thiết bị đó cắm switch nào, cổng nào.',  {noi18n}
    '{"type":"object","properties":{"mac":{"type":"string","description":"MAC thiết bị cần tìm cổng"}}}', True, @TSwitchTool);  {noi18n}
  McpRegister('line_quality', 'Connection quality',
    'Đo chất lượng đường truyền 3 chặng cùng lúc: mạng nội bộ (tới router) · đường truy nhập nhà mạng (hop đầu của nhà mạng) · Internet (1.1.1.1 hoặc internet=<ip>): độ trễ, jitter (RFC 3550), mất gói, khoanh vùng lỗi theo thời gian + khuyến nghị. seconds 5–120 (mặc định 20). Chỉ ping / bắt tay TCP.',  {noi18n}
    '{"type":"object","properties":{"seconds":{"type":"integer","default":20,"minimum":5,"maximum":120},"internet":{"type":"string","description":"đích Internet, VD 8.8.8.8"}}}', True, @TLineQualTool);  {noi18n}

finalization
  GOut.Free;

end.
