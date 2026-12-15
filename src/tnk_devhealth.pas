{ tNetKit – tình trạng máy in & UPS qua SNMP v2c CHỈ ĐỌC (community người dùng nhập, không đoán, không SetRequest).
  Máy in: Printer MIB v2 (RFC 3805) – vật tư (prtMarkerSuppliesTable: mực / trống / hộp mực thải, mức %), số trang
  (prtMarkerLifeCount), cảnh báo đang có (prtAlertTable), khay giấy (prtInputTable); HOST-RESOURCES-MIB (RFC 2790) –
  hrPrinterStatus, hrPrinterDetectedErrorState (hết giấy, kẹt giấy, mở nắp…).
  UPS: UPS-MIB (RFC 1628) – nguồn đang cấp (điện lưới / pin / bypass), % pin, phút còn lại, tải %, điện áp vào, nhiệt độ,
  số báo động; APC PowerNet-MIB làm dự phòng cho UPS APC không bật RFC 1628 (dung lượng pin, thời gian còn lại, cần thay pin).
  Sổ thiết bị theo dõi: devhealth.json. Không LCL. }
unit tnk_devhealth;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, DateUtils, fpjson, jsonparser, tnk_net, tnk_snmpwalk, tnk_watch;

type
  THealthKind = (hkUnknown, hkPrinter, hkUps);

  TSupply = record
    Name: string;
    Kind: Integer;               // prtMarkerSuppliesType: 3 mực bột · 4 hộp mực thải · 5 mực nước · 6 hộp mực nước · 9 trống …
    Level, Max: Integer;         // Level: -1 khác · -2 không rõ · -3 còn (không đo được)
    Pct: Integer;                // -1 không rõ
  end;
  TSupplies = array of TSupply;

  THealthIssue = record
    Level: Integer;              // 1 cần chú ý · 2 nghiêm trọng
    Text: string;
  end;
  THealthIssues = array of THealthIssue;

  TDevHealth = record
    Ip, Name, Model: string;
    Kind: THealthKind;
    Ok: Boolean;
    Err: string;
    When: TDateTime;
    // máy in
    Status: string;
    Pages: Int64;
    Supplies: TSupplies;
    // UPS
    Source: string;              // điện lưới · pin · bypass …
    OnBattery: Boolean;
    ChargePct, MinutesLeft, LoadPct, InputV, TempC: Integer;   // -1 = không rõ
    SecondsOnBattery: Integer;
    ReplaceBattery: Boolean;
    Issues: THealthIssues;
  end;

  THealthDev = record
    Ip, Name, Community: string;  // Community '' = community chung ở Cài đặt › Quét
    Kind: THealthKind;
    Port: Word;                   // 0 = 161
    Last: TDevHealth;
    Alerted: string;              // mã cảnh báo đã gửi (chống lặp)
  end;
  THealthDevs = array of THealthDev;

const
  HEALTH_LOW_PCT = 15;           // vật tư dưới mức này = sắp hết
  UPS_LOW_MIN = 10;              // thời gian pin còn lại dưới mức này = nghiêm trọng

function HealthFile: string;
function LoadHealthDevs: THealthDevs;
procedure SaveHealthDevs(const D: THealthDevs);
function KindLabel(K: THealthKind): string;
{ đọc qua SNMP; Want = hkUnknown → tự nhận (máy in trước, rồi UPS) }
function ReadDevHealth(Ip: TIPv4; const Community: string; Want: THealthKind; TimeoutMs: Integer; out H: TDevHealth;
  Port: Word = 161): Boolean;
{ mức tệ nhất (0 tốt · 1 chú ý · 2 nghiêm trọng) }
function HealthLevel(const H: TDevHealth): Integer;
function HealthSummary(const H: TDevHealth): string;
function HealthText(const H: TDevHealth): string;
function HealthJson(const D: THealthDevs): string;
{ cảnh báo khi trạng thái xấu đi (so với Alerted – cập nhật Alerted) }
function BuildHealthAlerts(var D: THealthDevs): TAlertArray;
function DemoHealthDevs: THealthDevs;

implementation

uses
  tnk_i18n, tnk_sys, tnk_model;

function HealthFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'devhealth.json';  {noi18n}
end;

function KindLabel(K: THealthKind): string;
begin
  case K of
    hkPrinter: Result := _('Máy in');
    hkUps: Result := 'UPS';  {noi18n}
  else
    Result := _('Chưa rõ');
  end;
end;

procedure AddIssue(var H: TDevHealth; Lv: Integer; const T: string);
begin
  SetLength(H.Issues, Length(H.Issues) + 1);
  H.Issues[High(H.Issues)].Level := Lv;
  H.Issues[High(H.Issues)].Text := T;
end;

function VarsGet(const V: TSnmpVars; const Root, Suffix: string; out X: TSnmpVar): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(V) do
    if V[i].Oid = Root + '.' + Suffix then
    begin
      X := V[i];
      Exit(True);
    end;
  Result := False;
end;

function Walk(Ip: TIPv4; const Comm, Root: string; Tm: Integer; Port: Word; out V: TSnmpVars): Boolean;
begin
  Result := SnmpWalk(Ip, Comm, Root, Tm, V, 2000, Port) and (Length(V) > 0);
end;

{ giá trị đầu tiên dưới Root (bảng một dòng / biến .0) }
function FirstInt(const V: TSnmpVars; const Root: string; Def: Int64 = -1): Int64;
var
  i: Integer;
begin
  for i := 0 to High(V) do
    if AnsiStartsStr(Root + '.', V[i].Oid) then
      Exit(V[i].Int);
  Result := Def;
end;

function FirstStr(const V: TSnmpVars; const Root: string): string;
var
  i: Integer;
begin
  for i := 0 to High(V) do
    if AnsiStartsStr(Root + '.', V[i].Oid) then
      Exit(Trim(SnmpText(V[i])));
  Result := '';
end;

const
  OID_SYS = '1.3.6.1.2.1.1';                         {noi18n}
  OID_SYSDESCR = '1.3.6.1.2.1.1.1';                  {noi18n}
  OID_SYSNAME = '1.3.6.1.2.1.1.5';                   {noi18n}
  OID_SUP = '1.3.6.1.2.1.43.11.1.1';                 {noi18n}  // prtMarkerSuppliesEntry
  OID_LIFE = '1.3.6.1.2.1.43.10.2.1.4';              {noi18n}  // prtMarkerLifeCount
  OID_ALERT_DESCR = '1.3.6.1.2.1.43.18.1.1.8';       {noi18n}  // prtAlertDescription
  OID_ALERT_SEV = '1.3.6.1.2.1.43.18.1.1.2';         {noi18n}  // prtAlertSeverityLevel
  OID_HRDESCR = '1.3.6.1.2.1.25.3.2.1.3';            {noi18n}  // hrDeviceDescr
  OID_HRPSTATUS = '1.3.6.1.2.1.25.3.5.1.1';          {noi18n}  // hrPrinterStatus
  OID_HRPERR = '1.3.6.1.2.1.25.3.5.1.2';             {noi18n}  // hrPrinterDetectedErrorState
  OID_INPUT = '1.3.6.1.2.1.43.8.2.1';                {noi18n}  // prtInputEntry
  OID_UPS = '1.3.6.1.2.1.33.1';                      {noi18n}
  OID_APC = '1.3.6.1.4.1.318.1.1.1';                 {noi18n}

function PrinterStatusName(V: Integer): string;
begin
  case V of
    3: Result := _('Sẵn sàng');
    4: Result := _('Đang in');
    5: Result := _('Đang khởi động');
  else
    Result := _('Khác');
  end;
end;

{ hrPrinterDetectedErrorState – BITS, bit 0 là bit cao nhất của byte đầu (RFC 2790 / RFC 3805) }
procedure PrinterErrors(const Raw: RawByteString; var H: TDevHealth);
var
  bit, lv: Integer;
  t: string;

  function IsSet(B: Integer): Boolean;
  begin
    Result := (B div 8 < Length(Raw)) and ((Ord(Raw[B div 8 + 1]) and ($80 shr (B mod 8))) <> 0);
  end;

begin
  for bit := 0 to 15 do
    if IsSet(bit) then
    begin
      lv := 1;
      case bit of
        0: t := _('Sắp hết giấy');
        1: begin t := _('Hết giấy'); lv := 2; end;
        2: t := _('Sắp hết mực');
        3: begin t := _('Hết mực'); lv := 2; end;
        4: begin t := _('Đang mở nắp'); lv := 2; end;
        5: begin t := _('Kẹt giấy'); lv := 2; end;
        6: begin t := _('Ngoại tuyến (offline)'); lv := 2; end;
        7: t := _('Cần bảo trì / gọi kỹ thuật');
        8: t := _('Thiếu khay giấy vào');
        9: t := _('Thiếu khay giấy ra');
        10: begin t := _('Thiếu hộp mực'); lv := 2; end;
        11: t := _('Khay giấy ra sắp đầy');
        12: begin t := _('Khay giấy ra đầy'); lv := 2; end;
        13: t := _('Khay giấy vào trống');
        14: t := _('Quá hạn bảo trì định kỳ');
      else
        Continue;
      end;
      AddIssue(H, lv, t);
    end;
end;

function SupplyKindName(K: Integer): string;
begin
  case K of
    3: Result := _('Mực');
    4: Result := _('Hộp mực thải');
    5, 6: Result := _('Mực nước');
    9: Result := _('Trống (drum)');
    10: Result := _('Bộ nhiệt (fuser)');
  else
    Result := _('Vật tư');
  end;
end;

function ReadPrinter(Ip: TIPv4; const Comm: string; Tm: Integer; Port: Word; var H: TDevHealth): Boolean;
var
  v, v2: TSnmpVars;
  i: Integer;
  idx, root: string;
  x: TSnmpVar;
  s: TSupply;
  hasAlerts: Boolean;
begin
  Result := Walk(Ip, Comm, OID_SUP, Tm, Port, v);
  if not Result then
    Exit;
  H.Kind := hkPrinter;
  root := OID_SUP + '.6';   // prtMarkerSuppliesDescription → lấy chỉ số dòng
  for i := 0 to High(v) do
    if AnsiStartsStr(root + '.', v[i].Oid) then
    begin
      idx := OidSuffix(v[i].Oid, root);
      s := Default(TSupply);
      s.Name := Trim(SnmpText(v[i]));
      if VarsGet(v, OID_SUP + '.5', idx, x) then
        s.Kind := x.Int;
      s.Level := -2;
      if VarsGet(v, OID_SUP + '.9', idx, x) then
        s.Level := x.Int;
      s.Max := -2;
      if VarsGet(v, OID_SUP + '.8', idx, x) then
        s.Max := x.Int;
      s.Pct := -1;
      if (s.Level >= 0) and (s.Max > 0) then
        s.Pct := EnsureRange(Round(s.Level * 100 / s.Max), 0, 100);
      if s.Name = '' then
        s.Name := SupplyKindName(s.Kind);
      SetLength(H.Supplies, Length(H.Supplies) + 1);
      H.Supplies[High(H.Supplies)] := s;
      if s.Kind = 4 then
      begin
        // hộp mực thải: mức là phần CÒN TRỐNG – gần 0 nghĩa là sắp đầy
        if (s.Pct >= 0) and (s.Pct <= HEALTH_LOW_PCT) then
          AddIssue(H, IfThen(s.Pct <= 2, 2, 1), Format(_('%s sắp đầy'), [s.Name]));
      end
      else if (s.Pct >= 0) and (s.Pct <= HEALTH_LOW_PCT) then
        AddIssue(H, IfThen(s.Pct <= 2, 2, 1), Format(_('%s còn %d%%'), [s.Name, s.Pct]));
    end;
  if Walk(Ip, Comm, OID_LIFE, Tm, Port, v2) then
    H.Pages := FirstInt(v2, OID_LIFE, 0);
  if Walk(Ip, Comm, OID_HRDESCR, Tm, Port, v2) then
    H.Model := FirstStr(v2, OID_HRDESCR);
  if Walk(Ip, Comm, OID_HRPSTATUS, Tm, Port, v2) then
    H.Status := PrinterStatusName(FirstInt(v2, OID_HRPSTATUS, 1));
  if Walk(Ip, Comm, OID_HRPERR, Tm, Port, v2) then
    for i := 0 to High(v2) do
      if AnsiStartsStr(OID_HRPERR + '.', v2[i].Oid) then
      begin
        PrinterErrors(v2[i].Raw, H);
        Break;
      end;
  // khay giấy: prtInputCurrentLevel = 0 (−3 = còn, −2 không rõ)
  if Walk(Ip, Comm, OID_INPUT + '.9', Tm, Port, v2) then
    for i := 0 to High(v2) do
      if v2[i].Int = 0 then
      begin
        AddIssue(H, 1, _('Có khay giấy trống'));
        Break;
      end;
  // cảnh báo đang có trên máy in (prtAlertTable) – chỉ lấy mô tả, bỏ trùng với lỗi đã có
  hasAlerts := Walk(Ip, Comm, OID_ALERT_DESCR, Tm, Port, v2);
  if hasAlerts then
    for i := 0 to Min(High(v2), 5) do
      if Trim(SnmpText(v2[i])) <> '' then
        AddIssue(H, 1, Trim(SnmpText(v2[i])));
end;

function UpsSourceName(V: Integer): string;
begin
  case V of
    3: Result := _('Điện lưới');
    4: Result := _('Bypass (không qua UPS)');
    5: Result := _('Pin');
    6: Result := _('Điện lưới – đang tăng áp');
    7: Result := _('Điện lưới – đang giảm áp');
    2: Result := _('Không cấp điện');
  else
    Result := _('Khác');
  end;
end;

function ReadUps(Ip: TIPv4; const Comm: string; Tm: Integer; Port: Word; var H: TDevHealth): Boolean;
var
  v: TSnmpVars;
  bs, src, alarms: Int64;
begin
  Result := Walk(Ip, Comm, OID_UPS, Tm, Port, v);
  if Result then
  begin
    H.Kind := hkUps;
    H.Model := Trim(FirstStr(v, OID_UPS + '.1.1') + ' ' + FirstStr(v, OID_UPS + '.1.2'));   // upsIdentManufacturer + Model
    bs := FirstInt(v, OID_UPS + '.2.1');                  // upsBatteryStatus
    H.SecondsOnBattery := FirstInt(v, OID_UPS + '.2.2', 0);
    H.MinutesLeft := FirstInt(v, OID_UPS + '.2.3');
    H.ChargePct := FirstInt(v, OID_UPS + '.2.4');
    H.TempC := FirstInt(v, OID_UPS + '.2.7');
    H.InputV := FirstInt(v, OID_UPS + '.3.3.1.3');       // upsInputVoltage (dòng 1)
    src := FirstInt(v, OID_UPS + '.4.1');                 // upsOutputSource
    H.LoadPct := FirstInt(v, OID_UPS + '.4.4.1.5');      // upsOutputPercentLoad
    alarms := FirstInt(v, OID_UPS + '.6.1', 0);           // upsAlarmsPresent
    H.Source := UpsSourceName(src);
    H.OnBattery := src = 5;
    if H.OnBattery then
      AddIssue(H, 2, Format(_('Đang chạy pin (%s)'), [IfThen(H.MinutesLeft >= 0, Format(_('còn %d phút'), [H.MinutesLeft]), _('không rõ thời gian còn lại'))]));
    if src = 4 then
      AddIssue(H, 1, _('UPS đang bypass – thiết bị không được bảo vệ khi mất điện'));
    if bs = 3 then
      AddIssue(H, 2, _('Pin yếu'))
    else if bs = 4 then
      AddIssue(H, 2, _('Pin cạn'));
    if (H.MinutesLeft >= 0) and (H.MinutesLeft < UPS_LOW_MIN) then
      AddIssue(H, 2, Format(_('Thời gian pin chỉ còn %d phút'), [H.MinutesLeft]));
    if H.LoadPct >= 90 then
      AddIssue(H, 2, Format(_('Tải %d%% – gần quá tải'), [H.LoadPct]))
    else if H.LoadPct >= 80 then
      AddIssue(H, 1, Format(_('Tải %d%% – nên giảm tải'), [H.LoadPct]));
    if H.TempC >= 40 then
      AddIssue(H, 1, Format(_('Nhiệt độ pin %d °C – pin nhanh chai'), [H.TempC]));
    if alarms > 0 then
      AddIssue(H, 1, Format(_('UPS đang báo %d báo động'), [alarms]));
    Exit;
  end;
  // APC PowerNet-MIB (dự phòng)
  Result := Walk(Ip, Comm, OID_APC + '.2.2', Tm, Port, v);
  if not Result then
    Exit;
  H.Kind := hkUps;
  H.ChargePct := FirstInt(v, OID_APC + '.2.2.1');         // upsAdvBatteryCapacity
  bs := FirstInt(v, OID_APC + '.2.2.3');                  // upsAdvBatteryRunTimeRemaining (TimeTicks)
  if bs >= 0 then
    H.MinutesLeft := bs div 6000;
  H.TempC := FirstInt(v, OID_APC + '.2.2.2');
  H.ReplaceBattery := FirstInt(v, OID_APC + '.2.2.4') = 2;
  if Walk(Ip, Comm, OID_APC + '.4.1.1', Tm, Port, v) then
  begin
    src := FirstInt(v, OID_APC + '.4.1.1');               // upsBasicOutputStatus: 2 onLine · 3 onBattery · 9 bypass
    H.OnBattery := src = 3;
    case src of
      2: H.Source := _('Điện lưới');
      3: H.Source := _('Pin');
      9: H.Source := _('Bypass (không qua UPS)');
    else
      H.Source := _('Khác');
    end;
  end;
  if Walk(Ip, Comm, OID_APC + '.4.2.3', Tm, Port, v) then
    H.LoadPct := FirstInt(v, OID_APC + '.4.2.3');         // upsAdvOutputLoad
  if Walk(Ip, Comm, OID_APC + '.1.1.1', Tm, Port, v) then
    H.Model := 'APC ' + FirstStr(v, OID_APC + '.1.1.1');  {noi18n}
  if H.OnBattery then
    AddIssue(H, 2, _('Đang chạy pin'));
  if H.ReplaceBattery then
    AddIssue(H, 2, _('UPS báo cần thay pin'));
  if (H.MinutesLeft >= 0) and (H.MinutesLeft < UPS_LOW_MIN) then
    AddIssue(H, 2, Format(_('Thời gian pin chỉ còn %d phút'), [H.MinutesLeft]));
  if H.LoadPct >= 80 then
    AddIssue(H, IfThen(H.LoadPct >= 90, 2, 1), Format(_('Tải %d%%'), [H.LoadPct]));
end;

function ReadDevHealth(Ip: TIPv4; const Community: string; Want: THealthKind; TimeoutMs: Integer; out H: TDevHealth;
  Port: Word): Boolean;
var
  v: TSnmpVars;
begin
  H := Default(TDevHealth);
  H.Ip := IpToStr(Ip);
  H.When := Now;
  H.ChargePct := -1;
  H.MinutesLeft := -1;
  H.LoadPct := -1;
  H.InputV := -1;
  H.TempC := -1;
  if not Walk(Ip, Community, OID_SYS, TimeoutMs, Port, v) then
  begin
    H.Err := _('Không có trả lời SNMP (sai community, SNMP tắt hoặc bị chặn).');
    Exit(False);
  end;
  H.Name := FirstStr(v, OID_SYSNAME);
  H.Model := FirstStr(v, OID_SYSDESCR);
  Result := False;
  if Want in [hkUnknown, hkPrinter] then
    Result := ReadPrinter(Ip, Community, TimeoutMs, Port, H);
  if not Result and (Want in [hkUnknown, hkUps]) then
    Result := ReadUps(Ip, Community, TimeoutMs, Port, H);
  if not Result then
    H.Err := _('Thiết bị trả lời SNMP nhưng không có Printer MIB / UPS MIB.');
  H.Ok := Result;
end;

function HealthLevel(const H: TDevHealth): Integer;
var
  i: Integer;
begin
  Result := 0;
  if not H.Ok then
    Exit(1);
  for i := 0 to High(H.Issues) do
    Result := Max(Result, H.Issues[i].Level);
end;

function HealthSummary(const H: TDevHealth): string;
var
  i, mn: Integer;
begin
  if not H.Ok then
    Exit(H.Err);
  if H.Kind = hkPrinter then
  begin
    mn := 101;
    for i := 0 to High(H.Supplies) do
      if (H.Supplies[i].Kind <> 4) and (H.Supplies[i].Pct >= 0) then
        mn := Min(mn, H.Supplies[i].Pct);
    Result := H.Status;
    if mn <= 100 then
      Result := Result + ' · ' + Format(_('mực thấp nhất %d%%'), [mn]);
    if H.Pages > 0 then
      Result := Result + ' · ' + Format(_('%d trang'), [H.Pages]);
  end
  else
  begin
    Result := H.Source;
    if H.ChargePct >= 0 then
      Result := Result + ' · ' + Format(_('pin %d%%'), [H.ChargePct]);
    if H.MinutesLeft >= 0 then
      Result := Result + ' · ' + Format(_('%d phút'), [H.MinutesLeft]);
    if H.LoadPct >= 0 then
      Result := Result + ' · ' + Format(_('tải %d%%'), [H.LoadPct]);
  end;
  if Length(H.Issues) > 0 then
    Result := Result + ' · ' + H.Issues[0].Text;
end;

function HealthText(const H: TDevHealth): string;
var
  i: Integer;
begin
  Result := Format('%s  %s  [%s]', [H.Ip, IfThen(H.Name <> '', H.Name, '–'), KindLabel(H.Kind)]) + LineEnding;  {noi18n}
  if H.Model <> '' then
    Result := Result + '  ' + _('Thiết bị: ') + H.Model + LineEnding;
  if not H.Ok then
    Exit(Result + '  ' + H.Err + LineEnding);
  if H.Kind = hkPrinter then
  begin
    Result := Result + '  ' + _('Trạng thái: ') + H.Status + IfThen(H.Pages > 0, ' · ' + Format(_('%d trang'), [H.Pages]), '') + LineEnding;
    for i := 0 to High(H.Supplies) do
      Result := Result + '  - ' + H.Supplies[i].Name + ': ' +
        IfThen(H.Supplies[i].Pct >= 0, IntToStr(H.Supplies[i].Pct) + '%', IfThen(H.Supplies[i].Level = -3, _('còn'), '?')) + LineEnding;
  end
  else
  begin
    Result := Result + '  ' + _('Nguồn cấp: ') + H.Source + LineEnding;
    if H.ChargePct >= 0 then
      Result := Result + '  ' + Format(_('Pin: %d%%'), [H.ChargePct]) + LineEnding;
    if H.MinutesLeft >= 0 then
      Result := Result + '  ' + Format(_('Thời gian pin còn lại: %d phút'), [H.MinutesLeft]) + LineEnding;
    if H.LoadPct >= 0 then
      Result := Result + '  ' + Format(_('Tải: %d%%'), [H.LoadPct]) + LineEnding;
    if H.InputV >= 0 then
      Result := Result + '  ' + Format(_('Điện áp vào: %d V'), [H.InputV]) + LineEnding;
    if H.TempC >= 0 then
      Result := Result + '  ' + Format(_('Nhiệt độ pin: %d °C'), [H.TempC]) + LineEnding;
  end;
  for i := 0 to High(H.Issues) do
    Result := Result + '  ' + IfThen(H.Issues[i].Level >= 2, '[!] ', '[?] ') + H.Issues[i].Text + LineEnding;  {noi18n}
end;

{ ---------------- lưu ---------------- }

const
  KIND_KEY: array[THealthKind] of string = ('', 'printer', 'ups');  {noi18n}

function KindOfKey(const K: string): THealthKind;
begin
  if K = 'printer' then  {noi18n}
    Result := hkPrinter
  else if K = 'ups' then  {noi18n}
    Result := hkUps
  else
    Result := hkUnknown;
end;

function HealthToJson(const H: TDevHealth): TJSONObject;
var
  a: TJSONArray;
  o: TJSONObject;
  i: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('ok', H.Ok);  {noi18n}
  Result.Add('error', H.Err);  {noi18n}
  Result.Add('when', FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', H.When));  {noi18n}
  Result.Add('name', H.Name);  {noi18n}
  Result.Add('model', H.Model);  {noi18n}
  Result.Add('kind', KIND_KEY[H.Kind]);  {noi18n}
  Result.Add('level', HealthLevel(H));  {noi18n}
  if H.Kind = hkPrinter then
  begin
    Result.Add('status', H.Status);  {noi18n}
    Result.Add('pages', H.Pages);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(H.Supplies) do
    begin
      o := TJSONObject.Create;
      o.Add('name', H.Supplies[i].Name);  {noi18n}
      o.Add('type', H.Supplies[i].Kind);  {noi18n}
      o.Add('level', H.Supplies[i].Level);  {noi18n}
      o.Add('max', H.Supplies[i].Max);  {noi18n}
      o.Add('percent', H.Supplies[i].Pct);  {noi18n}
      a.Add(o);
    end;
    Result.Add('supplies', a);  {noi18n}
  end
  else if H.Kind = hkUps then
  begin
    Result.Add('source', H.Source);  {noi18n}
    Result.Add('onBattery', H.OnBattery);  {noi18n}
    Result.Add('chargePercent', H.ChargePct);  {noi18n}
    Result.Add('minutesLeft', H.MinutesLeft);  {noi18n}
    Result.Add('loadPercent', H.LoadPct);  {noi18n}
    Result.Add('inputVoltage', H.InputV);  {noi18n}
    Result.Add('temperature', H.TempC);  {noi18n}
    Result.Add('replaceBattery', H.ReplaceBattery);  {noi18n}
  end;
  a := TJSONArray.Create;
  for i := 0 to High(H.Issues) do
  begin
    o := TJSONObject.Create;
    o.Add('level', H.Issues[i].Level);  {noi18n}
    o.Add('text', H.Issues[i].Text);  {noi18n}
    a.Add(o);
  end;
  Result.Add('issues', a);  {noi18n}
end;

function HealthFromJson(O: TJSONObject): TDevHealth;
var
  a: TJSONArray;
  i: Integer;
  e: TJSONObject;
begin
  Result := Default(TDevHealth);
  Result.Ok := O.Get('ok', False);  {noi18n}
  Result.Err := O.Get('error', '');  {noi18n}
  TryISO8601ToDate(O.Get('when', ''), Result.When, False);  {noi18n}
  Result.Name := O.Get('name', '');  {noi18n}
  Result.Model := O.Get('model', '');  {noi18n}
  Result.Kind := KindOfKey(O.Get('kind', ''));  {noi18n}
  Result.Status := O.Get('status', '');  {noi18n}
  Result.Pages := O.Get('pages', Int64(0));  {noi18n}
  Result.Source := O.Get('source', '');  {noi18n}
  Result.OnBattery := O.Get('onBattery', False);  {noi18n}
  Result.ChargePct := O.Get('chargePercent', -1);  {noi18n}
  Result.MinutesLeft := O.Get('minutesLeft', -1);  {noi18n}
  Result.LoadPct := O.Get('loadPercent', -1);  {noi18n}
  Result.InputV := O.Get('inputVoltage', -1);  {noi18n}
  Result.TempC := O.Get('temperature', -1);  {noi18n}
  Result.ReplaceBattery := O.Get('replaceBattery', False);  {noi18n}
  if O.Find('supplies', a) then  {noi18n}
    for i := 0 to a.Count - 1 do
      if a.Items[i].JSONType = jtObject then
      begin
        e := a.Objects[i];
        SetLength(Result.Supplies, Length(Result.Supplies) + 1);
        with Result.Supplies[High(Result.Supplies)] do
        begin
          Name := e.Get('name', '');  {noi18n}
          Kind := e.Get('type', 0);  {noi18n}
          Level := e.Get('level', -2);  {noi18n}
          Max := e.Get('max', -2);  {noi18n}
          Pct := e.Get('percent', -1);  {noi18n}
        end;
      end;
  if O.Find('issues', a) then  {noi18n}
    for i := 0 to a.Count - 1 do
      if a.Items[i].JSONType = jtObject then
      begin
        SetLength(Result.Issues, Length(Result.Issues) + 1);
        Result.Issues[High(Result.Issues)].Level := a.Objects[i].Get('level', 1);  {noi18n}
        Result.Issues[High(Result.Issues)].Text := a.Objects[i].Get('text', '');  {noi18n}
      end;
end;

function LoadHealthDevs: THealthDevs;
var
  d: TJSONData;
  a: TJSONArray;
  o: TJSONObject;
  i: Integer;
  sl: TStringList;
begin
  Result := nil;
  if not FileExists(HealthFile) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(HealthFile);
      d := GetJSON(sl.Text);
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtObject) or not TJSONObject(d).Find('devices', a) then  {noi18n}
      Exit;
    for i := 0 to a.Count - 1 do
      if a.Items[i].JSONType = jtObject then
      begin
        o := a.Objects[i];
        SetLength(Result, Length(Result) + 1);
        with Result[High(Result)] do
        begin
          Ip := o.Get('ip', '');  {noi18n}
          Name := o.Get('name', '');  {noi18n}
          Community := Unprotect(o.Get('community', ''));  {noi18n}
          Kind := KindOfKey(o.Get('kind', ''));  {noi18n}
          Port := o.Get('port', 0);  {noi18n}
          Alerted := o.Get('alerted', '');  {noi18n}
          if o.Find('last') is TJSONObject then  {noi18n}
            Last := HealthFromJson(o.Objects['last']);  {noi18n}
          Last.Ip := Ip;
        end;
      end;
  finally
    d.Free;
    sl.Free;
  end;
end;

procedure SaveHealthDevs(const D: THealthDevs);
var
  r, o: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  r := TJSONObject.Create;
  try
    r.Add('kind', 'devhealth');  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(D) do
    begin
      o := TJSONObject.Create;
      o.Add('ip', D[i].Ip);  {noi18n}
      o.Add('name', D[i].Name);  {noi18n}
      if D[i].Community <> '' then
        o.Add('community', Protect(D[i].Community));  {noi18n}
      o.Add('kind', KIND_KEY[D[i].Kind]);  {noi18n}
      if (D[i].Port <> 0) and (D[i].Port <> 161) then
        o.Add('port', D[i].Port);  {noi18n}
      o.Add('alerted', D[i].Alerted);  {noi18n}
      if D[i].Last.When > 0 then
        o.Add('last', HealthToJson(D[i].Last));  {noi18n}
      a.Add(o);
    end;
    r.Add('devices', a);  {noi18n}
    ForceDirectories(DataDir);
    WriteText(HealthFile, r.FormatJSON);
  finally
    r.Free;
  end;
end;

function HealthJson(const D: THealthDevs): string;
var
  a: TJSONArray;
  o: TJSONObject;
  i: Integer;
begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(D) do
    begin
      o := HealthToJson(D[i].Last);
      o.Add('ip', D[i].Ip);  {noi18n}
      if D[i].Name <> '' then
        o.Strings['name'] := D[i].Name;  {noi18n}
      a.Add(o);
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function BuildHealthAlerts(var D: THealthDevs): TAlertArray;
var
  i, k, lv: Integer;
  code, nm: string;
begin
  Result := nil;
  for i := 0 to High(D) do
  begin
    code := '';
    lv := 0;
    for k := 0 to High(D[i].Last.Issues) do
    begin
      code := code + D[i].Last.Issues[k].Text + '|';
      lv := Max(lv, D[i].Last.Issues[k].Level);
    end;
    if code = D[i].Alerted then
      Continue;
    D[i].Alerted := code;
    if code = '' then
      Continue;   // đã hết lỗi – không báo
    nm := IfThen(D[i].Name <> '', D[i].Name, IfThen(D[i].Last.Name <> '', D[i].Last.Name, D[i].Ip));
    AddAlert(Result, akDevHealth, lv, 'health:' + D[i].Ip, D[i].Ip,  {noi18n}
      Format('%s %s: %s', [KindLabel(D[i].Last.Kind), nm, D[i].Last.Issues[0].Text]),  {noi18n}
      StringReplace(Copy(code, 1, Length(code) - 1), '|', ' · ', [rfReplaceAll]));
  end;
end;

function DemoHealthDevs: THealthDevs;

  function Sup(const N: string; K, P: Integer): TSupply;
  begin
    Result.Name := N;
    Result.Kind := K;
    Result.Level := P;
    Result.Max := 100;
    Result.Pct := P;
  end;

begin
  Result := nil;
  SetLength(Result, 3);
  Result[0].Ip := '192.168.1.30';  {noi18n}
  Result[0].Name := 'Máy in tầng 2';  {noi18n}
  Result[0].Kind := hkPrinter;
  with Result[0].Last do
  begin
    Ip := '192.168.1.30';  {noi18n}
    Ok := True;
    When := Now - 0.01;
    Kind := hkPrinter;
    Name := 'PRN-T2';  {noi18n}
    Model := 'Laser MFP 4-color';  {noi18n}
    Status := _('Sẵn sàng');
    Pages := 48213;
    Supplies := [Sup('Black Toner', 3, 62), Sup('Cyan Toner', 3, 9), Sup('Magenta Toner', 3, 41), Sup('Yellow Toner', 3, 55),  {noi18n}
      Sup('Drum Unit', 9, 33), Sup('Waste Toner Box', 4, 80)];  {noi18n}
    SetLength(Issues, 1);
    Issues[0].Level := 1;
    Issues[0].Text := Format(_('%s còn %d%%'), ['Cyan Toner', 9]);  {noi18n}
  end;
  Result[1].Ip := '192.168.1.31';  {noi18n}
  Result[1].Name := 'Máy in kế toán';  {noi18n}
  Result[1].Kind := hkPrinter;
  with Result[1].Last do
  begin
    Ip := '192.168.1.31';  {noi18n}
    Ok := True;
    When := Now - 0.01;
    Kind := hkPrinter;
    Name := 'PRN-KT';  {noi18n}
    Model := 'Laser Mono';  {noi18n}
    Status := _('Khác');
    Pages := 120544;
    Supplies := [Sup('Toner Cartridge', 3, 48)];  {noi18n}
    SetLength(Issues, 1);
    Issues[0].Level := 2;
    Issues[0].Text := _('Kẹt giấy');
  end;
  Result[2].Ip := '192.168.1.5';  {noi18n}
  Result[2].Name := 'UPS tủ mạng';  {noi18n}
  Result[2].Kind := hkUps;
  with Result[2].Last do
  begin
    Ip := '192.168.1.5';  {noi18n}
    Ok := True;
    When := Now - 0.01;
    Kind := hkUps;
    Name := 'UPS-RACK';  {noi18n}
    Model := 'Example UPS 1500VA';  {noi18n}
    Source := _('Điện lưới');
    ChargePct := 100;
    MinutesLeft := 34;
    LoadPct := 41;
    InputV := 223;
    TempC := 29;
  end;
end;

end.
