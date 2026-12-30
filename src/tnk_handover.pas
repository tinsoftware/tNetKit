{ tNetKit – Hồ sơ mạng bàn giao (network handover / as-built documentation): một tài liệu A4 gom đủ những gì người
  tiếp quản mạng cần – tổng quan, sơ đồ, cấu trúc mạng (NAT / CGNAT / VPN, đường ra Internet), bảng địa chỉ IP (vùng
  DHCP, giữ chỗ, xung đột), danh sách thiết bị, switch & cổng, Wi-Fi, cổng rủi ro & kiểm tra bảo mật, chất lượng đường
  truyền, lịch sử quét + danh mục thông tin cần bàn giao. KHÔNG chứa mật khẩu (chỉ nhắc nơi lưu). Tính năng PRO
  (pfHandover). Dựng trên tnk_report để xem trước và tệp xuất cùng một nguồn. Không LCL. }
unit tnk_handover;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_scan, tnk_model, tnk_secaudit, tnk_report;

function HandoverTitle: string;
function BuildHandover(const O: TReportOpts; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const F: TFindingArray; const MapJson: string; const Routes: TScanRoutes): TReportDoc;

implementation

uses
  Math, StrUtils, tnk_i18n, tnk_net, tnk_netplan, tnk_ipam, tnk_swports, tnk_wifi, tnk_linequal, tnk_swhealth, tnk_cfgbak,
  tnk_cfgaudit, tnk_watch;

function HandoverTitle: string;
begin
  Result := _('Hồ sơ mạng bàn giao');
end;

procedure SecTopology(var D: TReportDoc; const Devs: TDeviceArray; const Routes: TScanRoutes);
var
  plan: TNetPlan;
  r: TTopoReport;
  b: TRBlock;
  i: Integer;
begin
  AddHeading(D, _('Cấu trúc mạng – NAT, VPN, đường ra Internet'));
  plan := TNetPlan.Create;
  try
    plan.Load;
    r := AnalyzeTopology(Routes, Devs, plan);
  finally
    plan.Free;
  end;
  if r.Path <> '' then
    AddPara(D, _('Đường ra Internet: ') + r.Path, RS_NORMAL);
  if Length(r.Nets) > 0 then
  begin
    b := NewTable([_('Mạng'), _('Loại'), _('Tên'), _('Router'), _('Đi qua'), _('Thiết bị')], [16, 14, 18, 14, 22, 8]);
    for i := 0 to High(r.Nets) do
      AddRow(b, [Cell(r.Nets[i].Cidr, RS_MONO), Cell(NetKindName(r.Nets[i].Kind)), Cell(r.Nets[i].Name, RS_MY),
        Cell(r.Nets[i].Router, RS_MONO), Cell(r.Nets[i].Via), Cell(IntToStr(r.Nets[i].Devices))]);
    AddBlock(D, b);
  end;
  if Length(r.Found) > 0 then
  begin
    b := NewTable([_('Tình huống'), _('Bằng chứng')], [35, 65]);
    for i := 0 to High(r.Found) do
      AddRow(b, [Cell(SituationTitle(r.Found[i].Sit), RS_BOLD), Cell(r.Found[i].Evidence)]);
    AddBlock(D, b);
  end;
end;

procedure SecIpam(var D: TReportDoc; const Devs: TDeviceArray);
var
  plan: TIpPlan;
  fa: TIpFacts;
  b, br: TRBlock;
  i, j: Integer;
  cells: TIpCells;
  cnt: array[TIpState] of Integer;
  st: TIpState;
  n: TIpNet;
  conf: string;
begin
  plan := TIpPlan.Create;
  fa := TIpFacts.Create;
  try
    plan.Load(IpPlanFile);
    if (plan.Count = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
      DemoIpPlan(plan);
    AddHeading(D, _('Địa chỉ IP'));
    if plan.Count = 0 then
    begin
      AddPara(D, _('Chưa khai báo mạng ở Kho thiết bị › Địa chỉ IP (vùng DHCP, giữ chỗ).'));
      Exit;
    end;
    fa.Collect(Devs, IfThen(GetEnvironmentVariable('TNK_DEMO') <> '', 0, 30));  {noi18n}
    b := NewTable([_('Mạng'), _('Tên'), _('Vùng DHCP'), _('Đang dùng'), _('Offline'), _('Giữ chỗ'), _('Trống'), _('Xung đột')],
      [15, 14, 24, 9, 9, 9, 9, 11]);
    br := NewTable([_('IP giữ chỗ'), _('Ghi chú'), _('Mạng')], [18, 58, 24]);
    conf := '';
    for i := 0 to plan.Count - 1 do
    begin
      n := plan[i];
      cells := BuildCells(n, fa);
      for st := Low(TIpState) to High(TIpState) do
        cnt[st] := 0;
      for j := 0 to High(cells) do
      begin
        Inc(cnt[cells[j].State]);
        if cells[j].State = isConflict then
          conf := conf + IfThen(conf <> '', ', ', '') + IpToStr(cells[j].Ip) + ' (' + cells[j].Macs + ')';
      end;
      AddRow(b, [Cell(n.Cidr, RS_MONO), Cell(n.Name, RS_MY), Cell(IfThen(n.DhcpText <> '', n.DhcpText, '–'), RS_MONO),
        Cell(IntToStr(cnt[isUsed])), Cell(IntToStr(cnt[isOffline])), Cell(IntToStr(Length(n.Reserved))),
        Cell(IntToStr(cnt[isFree])), Cell(IntToStr(cnt[isConflict]), IfThen(cnt[isConflict] > 0, RS_DANGER, RS_NORMAL))]);
      for j := 0 to High(n.Reserved) do
        AddRow(br, [Cell(IpToStr(n.Reserved[j].Ip), RS_MONO), Cell(n.Reserved[j].Note, RS_MY), Cell(n.Cidr, RS_MONO)]);
    end;
    AddBlock(D, b);
    if Length(br.Rows) > 0 then
      AddBlock(D, br);
    if conf <> '' then
      AddPara(D, _('Xung đột IP (cùng IP, MAC khác qua các lần quét): ') + conf, RS_DANGER);
  finally
    fa.Free;
    plan.Free;
  end;
end;

procedure SecSwitchesOf(var D: TReportDoc; const Devs: TDeviceArray; Bk: TSwitchBook);
var
  b: TRBlock;
  i, j, k: Integer;
  sw: TSwitch;
  nm: string;
begin
  if Bk.Count = 0 then
    Exit;
  AddHeading(D, _('Switch & cổng'));
  b := NewTable([_('Switch'), _('Cổng'), _('Vai trò'), _('Mô tả cổng'), _('Thiết bị / hàng xóm')], [17, 10, 17, 20, 36]);
  for i := 0 to Bk.Count - 1 do
  begin
    sw := Bk[i];
    for j := 0 to High(sw.Ports) do
    begin
      if (Length(sw.Ports[j].Macs) = 0) and (sw.Ports[j].LldpName = '') then
        Continue;
      nm := '';
      if sw.Ports[j].LldpName <> '' then
        nm := 'LLDP: ' + sw.Ports[j].LldpName + ' ' + sw.Ports[j].LldpPort  {noi18n}
      else if sw.Role(j) = prAccess then
        for k := 0 to High(Devs) do
          if SameText(Devs[k].Mac, sw.Ports[j].Macs[0]) then
            nm := Devs[k].DisplayName + ' · ' + IpToStr(Devs[k].Ip);
      if nm = '' then
        nm := Format(_('%d MAC'), [Length(sw.Ports[j].Macs)]);
      AddRow(b, [Cell(sw.Title), Cell(sw.Ports[j].Name, RS_MONO), Cell(RoleName(sw.Role(j))), Cell(sw.Ports[j].Alias, RS_MY), Cell(nm)]);
    end;
  end;
  AddBlock(D, b);
end;


procedure SecSwitches(var D: TReportDoc; const Devs: TDeviceArray);
var
  bk: TSwitchBook;
begin
  bk := SwBook;
  if bk = nil then
  begin
    // dòng lệnh: chưa có sổ switch trong bộ nhớ → đọc tệp
    bk := TSwitchBook.Create;
    bk.Load(SwitchesFile);
    if (bk.Count = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
      DemoSwitches(bk);
  end;
  try
    SecSwitchesOf(D, Devs, bk);
  finally
    if bk <> SwBook then
      bk.Free;
  end;
end;

{ sức khoẻ cổng switch lần đọc gần nhất – chỉ vấn đề mức chú ý trở lên }
procedure SecSwHealth(var D: TReportDoc);
var
  h: TSwHealths;
  b: TRBlock;
  i, k: Integer;
begin
  h := LoadSwHealth;
  if (Length(h) = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    h := DemoSwHealth;
  if Length(h) = 0 then
    Exit;
  b := NewTable([_('Switch'), _('Cổng'), _('Mức'), _('Vấn đề'), _('Cách xử lý')], [16, 12, 12, 30, 30]);
  for i := 0 to High(h) do
    for k := 0 to High(h[i].Issues) do
      if h[i].Issues[k].Level >= 1 then
        AddRow(b, [Cell(IfThen(h[i].Name <> '', h[i].Name, h[i].Ip)), Cell(h[i].Issues[k].Port, RS_MONO),
          Cell(LevelName(h[i].Issues[k].Level), IfThen(h[i].Issues[k].Level >= 2, RS_DANGER, RS_WARN)), Cell(h[i].Issues[k].Title),
          Cell(h[i].Issues[k].Fix)]);
  if Length(b.Rows) = 0 then
  begin
    AddPara(D, _('Sức khoẻ cổng switch: không thấy vấn đề ở lần đọc gần nhất.'), RS_OK);
    Exit;
  end;
  AddPara(D, _('Sức khoẻ cổng & PoE (lần đọc gần nhất):'), RS_BOLD);
  AddBlock(D, b);
end;

{ chấm điểm cấu hình theo chuẩn – bản sao lưu mới nhất của từng thiết bị }
procedure SecCfgAudit(var D: TReportDoc);
var
  devs: TCfgDevs;
  b: TRBlock;
  i: Integer;
  a: TCfgAudit;
begin
  devs := LoadCfgDevs;
  if (Length(devs) = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    devs := DemoCfgDevs;
  if Length(devs) = 0 then
    Exit;
  AddHeading(D, _('Cấu hình thiết bị – chấm điểm theo chuẩn'));
  AddPara(D, _('Từ bản sao lưu mới nhất (Kho thiết bị › Sao lưu cấu hình), tham chiếu CIS Benchmark / NIST SP 800-53. Mật khẩu không có trong hồ sơ.'), RS_MUTED);
  b := NewTable([_('Thiết bị'), _('Họ cấu hình'), _('Bản sao lưu'), _('Điểm'), _('Chưa đạt: cao · TB · thấp')], [20, 28, 18, 12, 22]);
  for i := 0 to High(devs) do
  begin
    if Length(devs[i].Vers) = 0 then
      Continue;
    LoadVer(devs[i].Vers[0]);
    a := AuditConfig(devs[i].Vers[0].Data);
    AddRow(b, [Cell(IfThen(devs[i].Name <> '', devs[i].Name + ' · ', '') + devs[i].Ip), Cell(CfgFamilyName(a.Family)),
      Cell(FormatDateTime('dd"/"mm"/"yyyy', devs[i].Vers[0].When)),
      Cell(IfThen(a.Score >= 0, IntToStr(a.Score) + ' · ' + a.Grade, '–'),
        IfThen(a.Score < 0, RS_MUTED, IfThen(a.Score >= 75, RS_OK, IfThen(a.Score >= 60, RS_WARN, RS_DANGER)))),
      Cell(IfThen(a.Score >= 0, Format('%d · %d · %d', [a.Fails[csHigh], a.Fails[csMed], a.Fails[csLow]]), ''))]);  {noi18n}
  end;
  AddBlock(D, b);
end;

procedure SecWifi(var D: TReportDoc);
var
  rooms: TWifiRooms;
  b: TRBlock;
  i: Integer;
  own: string;
  iss: TWifiIssues;
  aps: TWifiAps;
begin
  rooms := LoadRooms;
  if (Length(rooms) = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    rooms := DemoRooms;
  if (Length(LastWifi) = 0) and (Length(rooms) = 0) and (GetEnvironmentVariable('TNK_DEMO') = '') then  {noi18n}
    Exit;
  AddHeading(D, 'Wi-Fi');  {noi18n}
  aps := LastWifi;
  if (Length(aps) = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    aps := DemoWifi;
  if Length(aps) > 0 then
  begin
    own := ConnectedSsid(aps);
    b := NewTable(['SSID', 'BSSID', _('Kênh'), _('Băng tần'), _('Độ rộng'), 'dBm', _('Bảo mật')], [22, 20, 8, 12, 10, 8, 20]);  {noi18n}
    for i := 0 to High(aps) do
      if (own = '') or (aps[i].Ssid = own) then
        AddRow(b, [Cell(aps[i].Ssid, IfThen(aps[i].Connected, RS_BOLD, RS_NORMAL)), Cell(aps[i].Bssid, RS_MONO),
          Cell(IntToStr(aps[i].Channel)), Cell(BandName(aps[i].Band)), Cell(IntToStr(EffWidth(aps[i])) + ' MHz'),  {noi18n}
          Cell(IntToStr(aps[i].Rssi)), Cell(aps[i].Security)]);
    AddBlock(D, b);
    iss := AnalyzeWifi(aps, own);
    for i := 0 to High(iss) do
      if iss[i].Level > 0 then
        AddPara(D, iss[i].Title + IfThen(iss[i].Advice <> '', ' → ' + iss[i].Advice), IfThen(iss[i].Level = 2, RS_DANGER, RS_WARN));
  end;
  if Length(rooms) > 0 then
  begin
    b := NewTable([_('Phòng'), _('Mạng'), _('Kênh'), 'dBm', _('Đánh giá'), _('Lúc')], [26, 22, 8, 10, 14, 20]);  {noi18n}
    for i := 0 to High(rooms) do
      AddRow(b, [Cell(rooms[i].Name, RS_MY), Cell(rooms[i].Ssid), Cell(IntToStr(rooms[i].Channel)), Cell(IntToStr(rooms[i].Rssi)),
        Cell(RssiGradeName(rooms[i].Rssi), IfThen(RssiGrade(rooms[i].Rssi) >= 2, RS_DANGER, IfThen(RssiGrade(rooms[i].Rssi) = 1, RS_WARN, RS_OK))),
        Cell(FormatDateTime('dd"/"mm"/"yyyy hh:nn', rooms[i].When))]);
    AddBlock(D, b);
  end;
end;

procedure SecLineQuality(var D: TReportDoc);
var
  sr: TSearchRec;
  best, err, adv, v: string;
  q: TLineQual;
  sl: TStringList;
begin
  best := '';
  if FindFirst(IncludeTrailingPathDelimiter(LineQualDir) + 'lq-*.json', faAnyFile, sr) = 0 then  {noi18n}
  begin
    repeat
      if sr.Name > best then
        best := sr.Name;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  q := nil;
  sl := TStringList.Create;
  try
    if best <> '' then
    begin
      q := TLineQual.Create;
      sl.LoadFromFile(IncludeTrailingPathDelimiter(LineQualDir) + best);
      if not q.FromJson(sl.Text, err) then
        Exit;
    end
    else if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
      q := DemoLineQual
    else
      Exit;
    AddHeading(D, _('Đường truyền (lần đo gần nhất)'));
    v := q.Verdict(adv);
    AddPara(D, FormatDateTime('dd"/"mm"/"yyyy hh:nn', q.Started) + ' · ' + LqDurText(q.DurationMs) + ' – ' + v, RS_BOLD);
    if adv <> '' then
      AddPara(D, adv);
  finally
    sl.Free;
    q.Free;
  end;
end;

procedure SecHistory(var D: TReportDoc);
var
  h: THistArray;
  b: TRBlock;
  i: Integer;
begin
  h := ListHistory;
  if Length(h) = 0 then
    Exit;
  AddHeading(D, _('Lịch sử quét gần đây'));
  b := NewTable([_('Thời điểm'), _('Dải quét'), _('Đang bật')], [30, 50, 20]);
  for i := 0 to Min(High(h), 11) do
    AddRow(b, [Cell(FormatDateTime('dd"/"mm"/"yyyy hh:nn', h[i].When)), Cell(h[i].Target, RS_MONO), Cell(IntToStr(h[i].Alive))]);
  AddBlock(D, b);
end;

procedure SecChecklist(var D: TReportDoc; const Gw: string);
var
  b: TRBlock;
  pw: string;
begin
  AddHeading(D, _('Thông tin cần bàn giao'));
  AddPara(D, _('Điền tay khi bàn giao. Hồ sơ này KHÔNG chứa mật khẩu: lưu tài khoản quản trị trong trình quản lý mật khẩu của đơn vị, ghi rõ ai giữ.'), RS_WARN);
  pw := _('(trình quản lý mật khẩu)');
  b := NewTable([_('Hạng mục'), _('Thông tin'), _('Ghi chú')], [30, 40, 30]);
  AddRow(b, [Cell(_('Nhà mạng · số hợp đồng · hotline')), Cell(''), Cell('')]);
  AddRow(b, [Cell(_('IP công cộng (tĩnh / động), tên miền')), Cell(''), Cell('')]);
  AddRow(b, [Cell(_('Router / tường lửa – trang quản trị')), Cell(IfThen(Gw <> '', 'http://' + Gw + '/', ''), RS_MONO), Cell(pw, RS_MUTED)]);  {noi18n}
  AddRow(b, [Cell(_('Switch, bộ phát Wi-Fi – tài khoản quản trị')), Cell(''), Cell(pw, RS_MUTED)]);
  AddRow(b, [Cell(_('Mật khẩu Wi-Fi nhân viên / khách')), Cell(''), Cell(pw, RS_MUTED)]);
  AddRow(b, [Cell(_('VPN (máy chủ, người dùng)')), Cell(''), Cell(pw, RS_MUTED)]);
  AddRow(b, [Cell(_('Bản sao lưu cấu hình thiết bị (nơi lưu, ngày)')), Cell(''), Cell('')]);
  AddRow(b, [Cell(_('Bản quyền / gia hạn (tường lửa, Wi-Fi quản lý tập trung, tên miền)')), Cell(''), Cell('')]);
  AddRow(b, [Cell(_('Người bàn giao · người nhận · ngày')), Cell(''), Cell('')]);
  AddBlock(D, b);
end;

function BuildHandover(const O: TReportOpts; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const F: TFindingArray; const MapJson: string; const Routes: TScanRoutes): TReportDoc;
var
  o2: TReportOpts;
  intro: TRBlock;
  gw: string;
  i: Integer;
  r: TScanRoutes;
begin
  o2 := O;
  o2.Parts := RP_ALL;
  if Trim(o2.Title) = '' then
    o2.Title := HandoverTitle;
  Result := BuildReport(o2, Target, When, Devs, Diff, F, MapJson);
  // lời đầu: đặt ngay sau tiêu đề
  intro := Default(TRBlock);
  intro.Kind := rbPara;
  intro.St := RS_MUTED;
  intro.Text := _('Tài liệu bàn giao hiện trạng mạng: cấu trúc, địa chỉ, thiết bị, cổng, Wi-Fi, rủi ro và việc cần làm. Không chứa mật khẩu.');
  SetLength(Result.Blocks, Length(Result.Blocks) + 1);
  for i := High(Result.Blocks) downto 1 do
    Result.Blocks[i] := Result.Blocks[i - 1];
  Result.Blocks[0] := intro;
  r := Routes;
  if (Length(r) = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    r := DemoRoutes;
  SecTopology(Result, Devs, r);
  SecIpam(Result, Devs);
  SecSwitches(Result, Devs);
  SecSwHealth(Result);
  SecCfgAudit(Result);
  SecWifi(Result);
  SecLineQuality(Result);
  SecHistory(Result);
  gw := '';
  for i := 0 to High(r) do
    if (gw = '') and (Length(r[i].Hops) > 0) and (r[i].Hops[0].Ip <> 0) then
      gw := IpToStr(r[i].Hops[0].Ip);
  SecChecklist(Result, gw);
end;

end.
