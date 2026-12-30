{ tNetKit – Sức khoẻ cổng switch & PoE (Kho thiết bị › Switch & cổng), đọc qua SNMP v2c CHỈ ĐỌC như phần Switch & cổng:
    • IF-MIB (RFC 2863): ifInErrors / ifOutErrors / ifInDiscards, ifLastChange (cổng nhảy), ifOperStatus, ifHighSpeed, số gói
      ifHCInUcastPkts (không có thì ifInUcastPkts) để tính tỉ lệ lỗi;
    • EtherLike-MIB (RFC 3635): dot3StatsAlignmentErrors / FCSErrors / LateCollisions, dot3StatsDuplexStatus (dot3StatsIndex = ifIndex);
    • POWER-ETHERNET-MIB (RFC 3621): pethPsePortAdminEnable / DetectionStatus / PowerClassifications, pethMainPsePower /
      OperStatus / ConsumptionPower / UsageThreshold (ngân sách PoE). Thiết bị không có MIB nào thì phần đó ẩn.
  Mỗi lần đọc so với lần trước (swhealth.json) → số lỗi TĂNG giữa 2 lần đọc, tỉ lệ trên số gói. Ngưỡng có căn cứ:
    • IEEE 802.3 yêu cầu tỉ lệ lỗi bit ≤ 10⁻¹⁰ (10BASE-T / 100BASE-TX / 1000BASE-T) → khung 1518 byte (12 144 bit) ≈ 1,2 × 10⁻⁶
      khung lỗi: tỉ lệ khung lỗi ≥ 10⁻⁶ là đường truyền không đạt chuẩn (SWH_FRAME_ERR);
    • mất ≥ 0,1 % gói làm thông lượng TCP giảm rõ (Mathis và cộng sự 1997: thông lượng ∝ 1 / √p) → mức nghiêm trọng (SWH_ERR_HIGH);
    • va chạm muộn trên cổng song công toàn phần là không thể theo IEEE 802.3 → có là lệch song công / cáp quá dài;
    • 1000BASE-T dùng cả 4 đôi dây, 100BASE-TX chỉ 2 đôi → cổng gigabit chạy 100 Mb/s thường là cáp thiếu đôi;
    • ngân sách PoE: ngưỡng pethMainPseUsageThreshold của thiết bị nếu có, không thì 90 %.
  Không đăng nhập thiết bị, không gửi SetRequest. Không phụ thuộc LCL. }
unit tnk_swhealth;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_swports, tnk_watch;

const
  SWH_FRAME_ERR = 1e-6;    // tỉ lệ khung lỗi ứng với BER 10⁻¹⁰ của IEEE 802.3 (khung 1518 byte)
  SWH_ERR_HIGH = 1e-3;     // 0,1 % – TCP giảm thông lượng rõ (Mathis 1997)
  SWH_ERR_MIN = 10;        // tối thiểu 10 lỗi giữa 2 lần đọc mới báo (bỏ khung lỗi lẻ do cắm / rút dây)
  SWH_POE_BUDGET = 90;     // % ngân sách PoE khi thiết bị không đặt pethMainPseUsageThreshold
  SWH_FLAP_HOURS = 24;     // đếm số lần cổng đổi trạng thái trong cửa sổ này
  SWH_AUTO_MIN = 15;       // giao diện tự đọc lại sức khoẻ mỗi ngần này phút (switch đã đọc)

type
  TSwhKind = (shErrors, shFcs, shOutErrors, shLate, shHalf, shSlow, shFlap, shDiscards, shPoeFault, shPoeBudget, shPseFault);

  TSwhIssue = record
    Kind: TSwhKind;
    Level: Integer;        // 0 thông tin · 1 chú ý · 2 nghiêm trọng
    IfIndex: Integer;      // 0 = cả switch (nguồn PoE)
    Port: string;
    Title, Cause, Fix, Ref: string;
  end;
  TSwhIssues = array of TSwhIssue;

  TPortHealth = record
    IfIndex: Integer;
    Name: string;
    Oper: Integer;              // 1 up · 2 down
    SpeedMbps, PrevSpeed: Int64;
    InErr, OutErr, InDisc, Fcs, Align, Late, Pkts: Int64;          // bộ đếm (-1 không đọc được)
    DInErr, DOutErr, DInDisc, DFcs, DAlign, DLate, DPkts: Int64;   // tăng so với lần đọc trước (-1 chưa có)
    Duplex: Integer;            // dot3StatsDuplexStatus: 1 chưa rõ · 2 half · 3 full · 0 không có
    LastChange: Int64;          // ifLastChange (TimeTicks, 1/100 giây kể từ khi tác tử SNMP khởi động)
    ChangedAt: TDateTime;
    Flaps: Integer;             // số lần đổi trạng thái trong SWH_FLAP_HOURS
    FlapSince: TDateTime;
    PoeGroup, PoeIndex: Integer; // 0 = không phải cổng PoE
    PoeAdmin, PoeStatus, PoeClass: Integer;
    Level: Integer;             // -1 tốt · 0..2 như TSwhIssue
  end;
  TPortHealths = array of TPortHealth;

  TPoeBudget = record
    Group: Integer;
    PowerW, UsedW: Integer;     // pethMainPsePower / pethMainPseConsumptionPower (W)
    Oper: Integer;              // 1 on · 2 off · 3 faulty
    Threshold: Integer;         // pethMainPseUsageThreshold (%), 0 = không đặt
  end;
  TPoeBudgets = array of TPoeBudget;

  TSwHealth = record
    Ip, Name: string;
    At, PrevAt: TDateTime;
    Uptime: Int64;              // sysUpTime (TimeTicks)
    Ports: TPortHealths;
    Poe: TPoeBudgets;
    HasEther, HasPoe, HasPkts: Boolean;
    Issues: TSwhIssues;
    Err: string;
    Alerted: string;            // mã vấn đề đã cảnh báo (không báo lại khi không đổi)
  end;
  TSwHealths = array of TSwHealth;

function SwHealthFile: string;
function LoadSwHealth: TSwHealths;
procedure SaveSwHealth(const H: TSwHealths);
function FindSwHealth(const H: TSwHealths; const Ip: string): Integer;
{ đặt / thay bản ghi cùng IP }
procedure PutSwHealth(var H: TSwHealths; const One: TSwHealth);
{ đọc sức khoẻ một switch (đã có danh sách cổng – chưa có thì đọc switch trước). Prev = lần đọc trước (Ip '' nếu chưa có) }
function ReadSwHealth(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer; const Prev: TSwHealth;
  out H: TSwHealth): Boolean;
{ tính vấn đề + mức từng cổng (gọi sẵn trong ReadSwHealth) }
procedure AnalyzeSwHealth(var H: TSwHealth);
function SwhWorst(const H: TSwHealth): Integer;
function PortHealthIdx(const H: TSwHealth; IfIndex: Integer): Integer;
{ chữ ngắn cho cột "Sức khoẻ" / "PoE" của bảng cổng }
function PortHealthShort(const H: TSwHealth; IfIndex: Integer; out Level: Integer): string;
function PortPoeShort(const P: TPortHealth): string;
function PoeStatusName(S: Integer): string;
function PoeBudgetText(const B: TPoeBudget): string;
function SwHealthText(const H: TSwHealth): string;
function SwHealthJson(const H: TSwHealths): string;
{ cảnh báo akSwitchPort khi tập vấn đề (mức ≥ 1) đổi; cập nhật H.Alerted }
function BuildSwHealthAlerts(var H: TSwHealth): TAlertArray;
{ bản mẫu TNK_DEMO – khớp DemoSwitches }
function DemoSwHealth: TSwHealths;

implementation

uses
  StrUtils, Math, DateUtils, fpjson, jsonparser, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_snmpwalk, tnk_discover;

const
  OID_SYSUPTIME = '1.3.6.1.2.1.1.3';                 {noi18n}
  OID_IFOPER = '1.3.6.1.2.1.2.2.1.8';                {noi18n}
  OID_IFLASTCHANGE = '1.3.6.1.2.1.2.2.1.9';          {noi18n}
  OID_IFINUCAST = '1.3.6.1.2.1.2.2.1.11';            {noi18n}
  OID_IFINDISC = '1.3.6.1.2.1.2.2.1.13';             {noi18n}
  OID_IFINERR = '1.3.6.1.2.1.2.2.1.14';              {noi18n}
  OID_IFOUTERR = '1.3.6.1.2.1.2.2.1.20';             {noi18n}
  OID_IFHCINUCAST = '1.3.6.1.2.1.31.1.1.1.7';        {noi18n}
  OID_IFHSPEED = '1.3.6.1.2.1.31.1.1.1.15';          {noi18n}
  OID_D3_ALIGN = '1.3.6.1.2.1.10.7.2.1.2';           {noi18n}
  OID_D3_FCS = '1.3.6.1.2.1.10.7.2.1.3';             {noi18n}
  OID_D3_LATE = '1.3.6.1.2.1.10.7.2.1.8';            {noi18n}
  OID_D3_DUPLEX = '1.3.6.1.2.1.10.7.2.1.19';         {noi18n}
  OID_PETH_ADMIN = '1.3.6.1.2.1.105.1.1.1.3';        {noi18n}
  OID_PETH_DETECT = '1.3.6.1.2.1.105.1.1.1.6';       {noi18n}
  OID_PETH_CLASS = '1.3.6.1.2.1.105.1.1.1.10';       {noi18n}
  OID_PETH_POWER = '1.3.6.1.2.1.105.1.3.1.1.2';      {noi18n}
  OID_PETH_OPER = '1.3.6.1.2.1.105.1.3.1.1.3';       {noi18n}
  OID_PETH_USED = '1.3.6.1.2.1.105.1.3.1.1.4';       {noi18n}
  OID_PETH_THRESH = '1.3.6.1.2.1.105.1.3.1.1.5';     {noi18n}

  REF_ERR = 'IEEE 802.3 (BER ≤ 10⁻¹⁰) · RFC 3635 dot3StatsFCSErrors · RFC 2863 ifInErrors';  {noi18n}
  REF_POE = 'RFC 3621 POWER-ETHERNET-MIB · IEEE 802.3af / 802.3at / 802.3bt';  {noi18n}

function RefDuplex: string;
begin
  Result := _('IEEE 802.3 mục 28 (tự thương lượng, parallel detection)') + ' · RFC 3635 dot3StatsDuplexStatus / LateCollisions';  {noi18n}
end;

function RefSpeed: string;
begin
  Result := _('IEEE 802.3 mục 40 (1000BASE-T) / mục 25 (100BASE-TX)');
end;

function SwHealthFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'swhealth.json';  {noi18n}
end;

function IsoStr(D: TDateTime): string;
begin
  if D <= 0 then
    Result := ''
  else
    Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D);  {noi18n}
end;

function IsoDt(const S: string): TDateTime;
begin
  Result := 0;
  if S <> '' then
    TryISO8601ToDate(S, Result, False);
end;

function EmptyPort: TPortHealth;
begin
  Result := Default(TPortHealth);
  Result.InErr := -1;
  Result.OutErr := -1;
  Result.InDisc := -1;
  Result.Fcs := -1;
  Result.Align := -1;
  Result.Late := -1;
  Result.Pkts := -1;
  Result.DInErr := -1;
  Result.DOutErr := -1;
  Result.DInDisc := -1;
  Result.DFcs := -1;
  Result.DAlign := -1;
  Result.DLate := -1;
  Result.DPkts := -1;
  Result.Level := -1;
end;

{ ---------------------------------------------------------------- lưu / đọc }

function LoadSwHealth: TSwHealths;
var
  d: TJSONData;
  a, pa, ba: TJSONArray;
  o, po, bo: TJSONObject;
  i, k: Integer;
  h: TSwHealth;
  p: TPortHealth;
begin
  Result := nil;
  d := nil;
  try
    try
      d := GetJSON(ReadText(SwHealthFile));
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtObject) then
      Exit;
    a := TJSONObject(d).Get('switches', TJSONArray(nil));  {noi18n}
    if a = nil then
      Exit;
    for i := 0 to a.Count - 1 do
    begin
      if a.Items[i].JSONType <> jtObject then
        Continue;
      o := a.Objects[i];
      h := Default(TSwHealth);
      h.Ip := o.Get('ip', '');  {noi18n}
      h.Name := o.Get('name', '');  {noi18n}
      h.At := IsoDt(o.Get('at', ''));  {noi18n}
      h.PrevAt := IsoDt(o.Get('prevAt', ''));  {noi18n}
      h.Uptime := o.Get('uptime', Int64(0));  {noi18n}
      h.HasEther := o.Get('ether', False);  {noi18n}
      h.HasPoe := o.Get('poe', False);  {noi18n}
      h.HasPkts := o.Get('pkts', False);  {noi18n}
      h.Err := o.Get('err', '');  {noi18n}
      h.Alerted := o.Get('alerted', '');  {noi18n}
      pa := o.Get('ports', TJSONArray(nil));  {noi18n}
      if pa <> nil then
        for k := 0 to pa.Count - 1 do
        begin
          if pa.Items[k].JSONType <> jtObject then
            Continue;
          po := pa.Objects[k];
          p := EmptyPort;
          p.IfIndex := po.Get('if', 0);  {noi18n}
          p.Name := po.Get('name', '');  {noi18n}
          p.Oper := po.Get('oper', 0);  {noi18n}
          p.SpeedMbps := po.Get('speed', Int64(0));  {noi18n}
          p.PrevSpeed := po.Get('prevSpeed', Int64(0));  {noi18n}
          p.InErr := po.Get('inErr', Int64(-1));  {noi18n}
          p.OutErr := po.Get('outErr', Int64(-1));  {noi18n}
          p.InDisc := po.Get('inDisc', Int64(-1));  {noi18n}
          p.Fcs := po.Get('fcs', Int64(-1));  {noi18n}
          p.Align := po.Get('align', Int64(-1));  {noi18n}
          p.Late := po.Get('late', Int64(-1));  {noi18n}
          p.Pkts := po.Get('pkts', Int64(-1));  {noi18n}
          p.DInErr := po.Get('dInErr', Int64(-1));  {noi18n}
          p.DOutErr := po.Get('dOutErr', Int64(-1));  {noi18n}
          p.DInDisc := po.Get('dInDisc', Int64(-1));  {noi18n}
          p.DFcs := po.Get('dFcs', Int64(-1));  {noi18n}
          p.DAlign := po.Get('dAlign', Int64(-1));  {noi18n}
          p.DLate := po.Get('dLate', Int64(-1));  {noi18n}
          p.DPkts := po.Get('dPkts', Int64(-1));  {noi18n}
          p.Duplex := po.Get('duplex', 0);  {noi18n}
          p.LastChange := po.Get('lastChange', Int64(0));  {noi18n}
          p.ChangedAt := IsoDt(po.Get('changedAt', ''));  {noi18n}
          p.Flaps := po.Get('flaps', 0);  {noi18n}
          p.FlapSince := IsoDt(po.Get('flapSince', ''));  {noi18n}
          p.PoeGroup := po.Get('poeGroup', 0);  {noi18n}
          p.PoeIndex := po.Get('poeIndex', 0);  {noi18n}
          p.PoeAdmin := po.Get('poeAdmin', 0);  {noi18n}
          p.PoeStatus := po.Get('poeStatus', 0);  {noi18n}
          p.PoeClass := po.Get('poeClass', 0);  {noi18n}
          SetLength(h.Ports, Length(h.Ports) + 1);
          h.Ports[High(h.Ports)] := p;
        end;
      ba := o.Get('budgets', TJSONArray(nil));  {noi18n}
      if ba <> nil then
        for k := 0 to ba.Count - 1 do
        begin
          if ba.Items[k].JSONType <> jtObject then
            Continue;
          bo := ba.Objects[k];
          SetLength(h.Poe, Length(h.Poe) + 1);
          h.Poe[High(h.Poe)].Group := bo.Get('group', 1);  {noi18n}
          h.Poe[High(h.Poe)].PowerW := bo.Get('power', 0);  {noi18n}
          h.Poe[High(h.Poe)].UsedW := bo.Get('used', 0);  {noi18n}
          h.Poe[High(h.Poe)].Oper := bo.Get('oper', 0);  {noi18n}
          h.Poe[High(h.Poe)].Threshold := bo.Get('threshold', 0);  {noi18n}
        end;
      AnalyzeSwHealth(h);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := h;
    end;
  finally
    d.Free;
  end;
end;

function HealthObj(const H: TSwHealth; Full: Boolean): TJSONObject;
var
  pa, ba, ia: TJSONArray;
  po, bo, io: TJSONObject;
  k: Integer;
  p: TPortHealth;

  procedure Cnt(const N: string; V: Int64);
  begin
    if V >= 0 then
      po.Add(N, V);
  end;

begin
  Result := TJSONObject.Create;
  Result.Add('ip', H.Ip);  {noi18n}
  Result.Add('name', H.Name);  {noi18n}
  Result.Add('at', IsoStr(H.At));  {noi18n}
  if H.PrevAt > 0 then
    Result.Add('prevAt', IsoStr(H.PrevAt));  {noi18n}
  Result.Add('uptime', H.Uptime);  {noi18n}
  Result.Add('ether', H.HasEther);  {noi18n}
  Result.Add('poe', H.HasPoe);  {noi18n}
  Result.Add('pkts', H.HasPkts);  {noi18n}
  if H.Err <> '' then
    Result.Add('err', H.Err);  {noi18n}
  if Full and (H.Alerted <> '') then
    Result.Add('alerted', H.Alerted);  {noi18n}
  pa := TJSONArray.Create;
  for k := 0 to High(H.Ports) do
  begin
    p := H.Ports[k];
    po := TJSONObject.Create;
    po.Add('if', p.IfIndex);  {noi18n}
    po.Add('name', p.Name);  {noi18n}
    po.Add('oper', p.Oper);  {noi18n}
    po.Add('speed', p.SpeedMbps);  {noi18n}
    if p.PrevSpeed > 0 then
      po.Add('prevSpeed', p.PrevSpeed);  {noi18n}
    Cnt('inErr', p.InErr);  {noi18n}
    Cnt('outErr', p.OutErr);  {noi18n}
    Cnt('inDisc', p.InDisc);  {noi18n}
    Cnt('fcs', p.Fcs);  {noi18n}
    Cnt('align', p.Align);  {noi18n}
    Cnt('late', p.Late);  {noi18n}
    Cnt('pkts', p.Pkts);  {noi18n}
    Cnt('dInErr', p.DInErr);  {noi18n}
    Cnt('dOutErr', p.DOutErr);  {noi18n}
    Cnt('dInDisc', p.DInDisc);  {noi18n}
    Cnt('dFcs', p.DFcs);  {noi18n}
    Cnt('dAlign', p.DAlign);  {noi18n}
    Cnt('dLate', p.DLate);  {noi18n}
    Cnt('dPkts', p.DPkts);  {noi18n}
    if p.Duplex > 0 then
      po.Add('duplex', p.Duplex);  {noi18n}
    po.Add('lastChange', p.LastChange);  {noi18n}
    if p.ChangedAt > 0 then
      po.Add('changedAt', IsoStr(p.ChangedAt));  {noi18n}
    if p.Flaps > 0 then
    begin
      po.Add('flaps', p.Flaps);  {noi18n}
      po.Add('flapSince', IsoStr(p.FlapSince));  {noi18n}
    end;
    if p.PoeIndex > 0 then
    begin
      po.Add('poeGroup', p.PoeGroup);  {noi18n}
      po.Add('poeIndex', p.PoeIndex);  {noi18n}
      po.Add('poeAdmin', p.PoeAdmin);  {noi18n}
      po.Add('poeStatus', p.PoeStatus);  {noi18n}
      po.Add('poeClass', p.PoeClass);  {noi18n}
    end;
    if not Full then
      po.Add('level', p.Level);  {noi18n}
    pa.Add(po);
  end;
  Result.Add('ports', pa);  {noi18n}
  ba := TJSONArray.Create;
  for k := 0 to High(H.Poe) do
  begin
    bo := TJSONObject.Create;
    bo.Add('group', H.Poe[k].Group);  {noi18n}
    bo.Add('power', H.Poe[k].PowerW);  {noi18n}
    bo.Add('used', H.Poe[k].UsedW);  {noi18n}
    bo.Add('oper', H.Poe[k].Oper);  {noi18n}
    bo.Add('threshold', H.Poe[k].Threshold);  {noi18n}
    ba.Add(bo);
  end;
  Result.Add('budgets', ba);  {noi18n}
  if not Full then
  begin
    ia := TJSONArray.Create;
    for k := 0 to High(H.Issues) do
    begin
      io := TJSONObject.Create;
      io.Add('level', H.Issues[k].Level);  {noi18n}
      io.Add('port', H.Issues[k].Port);  {noi18n}
      io.Add('if', H.Issues[k].IfIndex);  {noi18n}
      io.Add('title', H.Issues[k].Title);  {noi18n}
      io.Add('cause', H.Issues[k].Cause);  {noi18n}
      io.Add('fix', H.Issues[k].Fix);  {noi18n}
      io.Add('ref', H.Issues[k].Ref);  {noi18n}
      ia.Add(io);
    end;
    Result.Add('issues', ia);  {noi18n}
  end;
end;

procedure SaveSwHealth(const H: TSwHealths);
var
  r: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  r := TJSONObject.Create;
  try
    a := TJSONArray.Create;
    for i := 0 to High(H) do
      a.Add(HealthObj(H[i], True));
    r.Add('switches', a);  {noi18n}
    ForceDirectories(DataDir);
    WriteText(SwHealthFile, r.FormatJSON);
  finally
    r.Free;
  end;
end;

function SwHealthJson(const H: TSwHealths): string;
var
  a: TJSONArray;
  i: Integer;
begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(H) do
      a.Add(HealthObj(H[i], False));
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function FindSwHealth(const H: TSwHealths; const Ip: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(H) do
    if H[i].Ip = Ip then
      Exit(i);
  Result := -1;
end;

procedure PutSwHealth(var H: TSwHealths; const One: TSwHealth);
var
  i: Integer;
begin
  i := FindSwHealth(H, One.Ip);
  if i < 0 then
  begin
    SetLength(H, Length(H) + 1);
    i := High(H);
  end;
  H[i] := One;
end;

function PortHealthIdx(const H: TSwHealth; IfIndex: Integer): Integer;
var
  i: Integer;
begin
  for i := 0 to High(H.Ports) do
    if H.Ports[i].IfIndex = IfIndex then
      Exit(i);
  Result := -1;
end;

{ ---------------------------------------------------------------- đọc qua SNMP }

function ReadSwHealth(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer; const Prev: TSwHealth;
  out H: TSwHealth): Boolean;
var
  comm, host: string;
  port: Word;
  ip: TIPv4;
  v: TSnmpVars;
  i, k, q, g, pi, nEth, best, before: Integer;
  reboot: Boolean;
  pp: TPortHealth;
  info: TSnmpSystem;
  sp: TStringArray;
  oneGroup: Boolean;

  function Walk(const Root: string): Boolean;
  begin
    Result := SnmpWalk(ip, comm, Root, TimeoutMs, v, 20000, port) and (Length(v) > 0);
  end;

  procedure Take(const Root: string; Which: Integer);
  var
    j, kk: Integer;
  begin
    for j := 0 to High(v) do
    begin
      kk := PortHealthIdx(H, StrToIntDef(OidSuffix(v[j].Oid, Root), 0));
      if kk < 0 then
        Continue;
      case Which of
        0: H.Ports[kk].Oper := v[j].Int;
        1: H.Ports[kk].SpeedMbps := v[j].Int;
        2: H.Ports[kk].LastChange := v[j].Int;
        3: H.Ports[kk].InDisc := v[j].Int;
        4: H.Ports[kk].InErr := v[j].Int;
        5: H.Ports[kk].OutErr := v[j].Int;
        6: H.Ports[kk].Pkts := v[j].Int;
        7: H.Ports[kk].Align := v[j].Int;
        8: H.Ports[kk].Fcs := v[j].Int;
        9: H.Ports[kk].Late := v[j].Int;
        10: H.Ports[kk].Duplex := v[j].Int;
      end;
    end;
  end;

  { tăng giữa 2 lần đọc; -1 khi chưa có lần trước / bộ đếm quay vòng / thiết bị khởi động lại }
  function Delta(Cur, Old: Int64): Int64;
  begin
    if reboot or (Cur < 0) or (Old < 0) or (Cur < Old) then
      Result := -1
    else
      Result := Cur - Old;
  end;

  function PoeAt(G, Idx: Integer): Integer;
  var
    j: Integer;
  begin
    for j := 0 to High(H.Ports) do
      if (H.Ports[j].PoeGroup = G) and (H.Ports[j].PoeIndex = Idx) then
        Exit(j);
    Result := -1;
  end;

begin
  Result := False;
  H := Default(TSwHealth);
  H.Ip := Sw.Ip;
  if Length(Sw.Ports) = 0 then
    if not ReadSwitch(Sw, DefCommunity, TimeoutMs) then
    begin
      H.Err := Sw.Err;
      Exit;
    end;
  H.Name := Sw.Name;
  comm := IfThen(Sw.Community <> '', Sw.Community, DefCommunity);
  if comm = '' then
  begin
    H.Err := _('Chưa nhập community SNMP (Cài đặt › Quét) – tNetKit không đoán community.');
    Exit;
  end;
  host := Sw.Ip;
  port := 161;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), 161);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) and not ResolveHost(host, ip) then
  begin
    H.Err := _('Không hiểu địa chỉ switch.');
    Exit;
  end;
  if not Walk(OID_SYSUPTIME) then
  begin
    { không trả lời: thăm dò lại để báo đúng nguyên nhân (cổng đóng ≠ im lặng) }
    H.Err := SnmpProbeAdvice(SnmpProbeSystem(ip, comm, Max(TimeoutMs, 3000), info, port));
    Exit;
  end;
  H.Uptime := v[0].Int;
  H.At := Now;
  for k := 0 to High(Sw.Ports) do
  begin
    pp := EmptyPort;
    pp.IfIndex := Sw.Ports[k].IfIndex;
    pp.Name := Sw.Ports[k].Name;
    pp.Oper := Sw.Ports[k].Oper;
    pp.SpeedMbps := Sw.Ports[k].SpeedMbps;
    SetLength(H.Ports, Length(H.Ports) + 1);
    H.Ports[High(H.Ports)] := pp;
  end;
  if Walk(OID_IFOPER) then Take(OID_IFOPER, 0);
  if Walk(OID_IFHSPEED) then Take(OID_IFHSPEED, 1);
  if Walk(OID_IFLASTCHANGE) then Take(OID_IFLASTCHANGE, 2);
  if Walk(OID_IFINDISC) then Take(OID_IFINDISC, 3);
  if Walk(OID_IFINERR) then Take(OID_IFINERR, 4);
  if Walk(OID_IFOUTERR) then Take(OID_IFOUTERR, 5);
  { số gói nhận (unicast – mẫu số của tỉ lệ lỗi; bỏ multicast / broadcast nên tỉ lệ hơi cao hơn thực – thiên về an toàn) }
  if Walk(OID_IFHCINUCAST) then
  begin
    Take(OID_IFHCINUCAST, 6);
    H.HasPkts := True;
  end
  else if Walk(OID_IFINUCAST) then
  begin
    Take(OID_IFINUCAST, 6);
    H.HasPkts := True;
  end;
  { EtherLike-MIB: dot3StatsIndex = ifIndex (RFC 3635) }
  if Walk(OID_D3_FCS) then
  begin
    H.HasEther := True;
    Take(OID_D3_FCS, 8);
    if Walk(OID_D3_ALIGN) then Take(OID_D3_ALIGN, 7);
    if Walk(OID_D3_LATE) then Take(OID_D3_LATE, 9);
    if Walk(OID_D3_DUPLEX) then Take(OID_D3_DUPLEX, 10);
  end;
  { POWER-ETHERNET-MIB: chỉ số pethPsePortGroupIndex.pethPsePortIndex – RFC 3621 không quy định ánh xạ sang ifIndex.
    Cách hãng hay dùng: số cổng = ifIndex (1 nhóm), hoặc số thứ tự cổng Ethernet trong nhóm (khung / thành viên stack). }
  if Walk(OID_PETH_DETECT) then
  begin
    H.HasPoe := True;
    oneGroup := True;
    for i := 0 to High(v) do
    begin
      sp := OidSuffix(v[i].Oid, OID_PETH_DETECT).Split(['.']);
      if (Length(sp) = 2) and (sp[0] <> '1') then
        oneGroup := False;
    end;
    for i := 0 to High(v) do
    begin
      sp := OidSuffix(v[i].Oid, OID_PETH_DETECT).Split(['.']);
      if Length(sp) <> 2 then
        Continue;
      g := StrToIntDef(sp[0], 0);
      pi := StrToIntDef(sp[1], 0);
      k := -1;
      if oneGroup then
        k := PortHealthIdx(H, pi);
      if k < 0 then
      begin
        { cổng thứ pi (đếm từ 1) trong các cổng Ethernet thường (bỏ LAG) – nhóm g chiếm khối cổng thứ g }
        before := 0;
        for q := 0 to High(v) do
          if StrToIntDef(Copy(OidSuffix(v[q].Oid, OID_PETH_DETECT), 1,
            Pos('.', OidSuffix(v[q].Oid, OID_PETH_DETECT)) - 1), 0) < g then
            Inc(before);
        nEth := 0;
        best := -1;
        for q := 0 to High(Sw.Ports) do
          if not StartsText('Po', Sw.Ports[q].Name) and not StartsText('Trk', Sw.Ports[q].Name) and  {noi18n}
            not StartsText('ae', Sw.Ports[q].Name) then  {noi18n}
          begin
            Inc(nEth);
            if nEth = before + pi then
              best := q;
          end;
        if best >= 0 then
          k := PortHealthIdx(H, Sw.Ports[best].IfIndex);
      end;
      if (k < 0) or (H.Ports[k].PoeIndex > 0) then
        Continue;
      H.Ports[k].PoeGroup := g;
      H.Ports[k].PoeIndex := pi;
      H.Ports[k].PoeStatus := v[i].Int;
    end;
    if Walk(OID_PETH_ADMIN) then
      for i := 0 to High(v) do
      begin
        sp := OidSuffix(v[i].Oid, OID_PETH_ADMIN).Split(['.']);
        if Length(sp) = 2 then
        begin
          k := PoeAt(StrToIntDef(sp[0], 0), StrToIntDef(sp[1], 0));
          if k >= 0 then
            H.Ports[k].PoeAdmin := v[i].Int;
        end;
      end;
    if Walk(OID_PETH_CLASS) then
      for i := 0 to High(v) do
      begin
        sp := OidSuffix(v[i].Oid, OID_PETH_CLASS).Split(['.']);
        if Length(sp) = 2 then
        begin
          k := PoeAt(StrToIntDef(sp[0], 0), StrToIntDef(sp[1], 0));
          if k >= 0 then
            H.Ports[k].PoeClass := v[i].Int;
        end;
      end;
    if Walk(OID_PETH_POWER) then
      for i := 0 to High(v) do
      begin
        SetLength(H.Poe, Length(H.Poe) + 1);
        H.Poe[High(H.Poe)] := Default(TPoeBudget);
        H.Poe[High(H.Poe)].Group := StrToIntDef(OidSuffix(v[i].Oid, OID_PETH_POWER), 1);
        H.Poe[High(H.Poe)].PowerW := v[i].Int;
      end;
    for q := 0 to 2 do
      if Walk(IfThen(q = 0, OID_PETH_OPER, IfThen(q = 1, OID_PETH_USED, OID_PETH_THRESH))) then
        for i := 0 to High(v) do
        begin
          g := StrToIntDef(OidSuffix(v[i].Oid, IfThen(q = 0, OID_PETH_OPER, IfThen(q = 1, OID_PETH_USED, OID_PETH_THRESH))), 1);
          for k := 0 to High(H.Poe) do
            if H.Poe[k].Group = g then
              case q of
                0: H.Poe[k].Oper := v[i].Int;
                1: H.Poe[k].UsedW := v[i].Int;
                2: H.Poe[k].Threshold := v[i].Int;
              end;
        end;
  end;
  { so với lần đọc trước }
  reboot := (Prev.Ip = '') or (Prev.At <= 0) or (Prev.Uptime <= 0) or (H.Uptime < Prev.Uptime);
  if not reboot then
    H.PrevAt := Prev.At;
  H.Alerted := Prev.Alerted;
  for k := 0 to High(H.Ports) do
  begin
    if H.Uptime >= H.Ports[k].LastChange then
      H.Ports[k].ChangedAt := H.At - (H.Uptime - H.Ports[k].LastChange) / 100 / 86400;
    q := PortHealthIdx(Prev, H.Ports[k].IfIndex);
    if q < 0 then
      Continue;
    pp := Prev.Ports[q];
    H.Ports[k].PrevSpeed := IfThen(pp.SpeedMbps > 0, pp.SpeedMbps, pp.PrevSpeed);
    H.Ports[k].DInErr := Delta(H.Ports[k].InErr, pp.InErr);
    H.Ports[k].DOutErr := Delta(H.Ports[k].OutErr, pp.OutErr);
    H.Ports[k].DInDisc := Delta(H.Ports[k].InDisc, pp.InDisc);
    H.Ports[k].DFcs := Delta(H.Ports[k].Fcs, pp.Fcs);
    H.Ports[k].DAlign := Delta(H.Ports[k].Align, pp.Align);
    H.Ports[k].DLate := Delta(H.Ports[k].Late, pp.Late);
    H.Ports[k].DPkts := Delta(H.Ports[k].Pkts, pp.Pkts);
    { cổng nhảy: ifLastChange đổi giữa 2 lần đọc (nhiều lần đổi trong khoảng đó chỉ thấy 1 – RFC 2863 chỉ giữ lần gần nhất) }
    H.Ports[k].Flaps := pp.Flaps;
    H.Ports[k].FlapSince := pp.FlapSince;
    if (H.Ports[k].FlapSince > 0) and (H.At - H.Ports[k].FlapSince > SWH_FLAP_HOURS / 24) then
    begin
      H.Ports[k].Flaps := 0;
      H.Ports[k].FlapSince := 0;
    end;
    if not reboot and (H.Ports[k].LastChange <> pp.LastChange) then
    begin
      if H.Ports[k].Flaps = 0 then
        H.Ports[k].FlapSince := H.At;
      Inc(H.Ports[k].Flaps);
    end;
  end;
  AnalyzeSwHealth(H);
  Result := True;
end;

{ ---------------------------------------------------------------- phân tích }

function DurText(Sec: Double): string;
begin
  if Sec < 90 then
    Result := Format(_('%d giây'), [Round(Sec)])
  else if Sec < 5400 then
    Result := Format(_('%d phút'), [Round(Sec / 60)])
  else if Sec < 2 * 86400 then
    Result := Format(_('%d giờ'), [Round(Sec / 3600)])
  else
    Result := Format(_('%d ngày'), [Round(Sec / 86400)]);
end;

function PctText(R: Double): string;
begin
  if R >= 0.01 then
    Result := FormatFloat('0.#', R * 100) + ' %'  {noi18n}
  else if R >= 0.0001 then
    Result := FormatFloat('0.###', R * 100) + ' %'  {noi18n}
  else
    Result := FormatFloat('0.0######', R * 100) + ' %';  {noi18n}
end;

{ cổng gigabit theo tên (Cisco Gi / Te, Juniper ge- / xe- / mge-, HPE / Aruba không ghi tốc độ trong tên) }
function GigName(const N: string): Boolean;
var
  l: string;
begin
  l := LowerCase(N);
  Result := StartsStr('gi', l) or StartsStr('te', l) or StartsStr('ge-', l) or StartsStr('xe-', l) or StartsStr('mge-', l) or
    StartsStr('et-', l) or StartsStr('tw', l) or StartsStr('fo', l) or (Pos('gigabit', l) > 0);
end;

procedure AnalyzeSwHealth(var H: TSwHealth);
var
  k, up, gig, pct, lim: Integer;
  p: TPortHealth;
  derr: Int64;
  ratio, sec: Double;
  ether: Boolean;
  iss: TSwhIssue;

  procedure Add(Kind: TSwhKind; Level: Integer; const Title, Cause, Fix, Ref: string);
  begin
    iss := Default(TSwhIssue);
    iss.Kind := Kind;
    iss.Level := Level;
    iss.IfIndex := p.IfIndex;
    iss.Port := p.Name;
    iss.Title := Title;
    iss.Cause := Cause;
    iss.Fix := Fix;
    iss.Ref := Ref;
    SetLength(H.Issues, Length(H.Issues) + 1);
    H.Issues[High(H.Issues)] := iss;
    if Level > H.Ports[k].Level then
      H.Ports[k].Level := Level;
  end;

begin
  H.Issues := nil;
  sec := 0;
  if H.PrevAt > 0 then
    sec := (H.At - H.PrevAt) * 86400;
  { switch "gigabit": quá nửa cổng đang chạy chạy ≥ 1 Gb/s }
  up := 0;
  gig := 0;
  for k := 0 to High(H.Ports) do
    if H.Ports[k].Oper = 1 then
    begin
      Inc(up);
      if H.Ports[k].SpeedMbps >= 1000 then
        Inc(gig);
    end;
  for k := 0 to High(H.Ports) do
  begin
    H.Ports[k].Level := -1;
    p := H.Ports[k];
    { lỗi nhận: EtherLike (FCS + căn chỉnh) nếu có, không thì ifInErrors }
    ether := (p.DFcs >= 0);
    if ether then
      derr := p.DFcs + Max(0, p.DAlign)
    else
      derr := p.DInErr;
    if derr >= SWH_ERR_MIN then
    begin
      ratio := -1;
      if p.DPkts > 0 then
        ratio := derr / (p.DPkts + derr);
      if (ratio < 0) or (ratio >= SWH_FRAME_ERR) then
        Add(TSwhKind(IfThen(ether, Ord(shFcs), Ord(shErrors))),
          IfThen((ratio >= SWH_ERR_HIGH) or ((ratio < 0) and (derr >= 1000)), 2, 1),
          Format(IfThen(ether, _('Lỗi CRC / FCS tăng %d trong %s'), _('Lỗi nhận tăng %d trong %s')), [derr, DurText(sec)]) +
            IfThen(ratio >= 0, Format(' (%s ' + _('số khung') + ')', [PctText(ratio)]), ''),
          _('Khung hỏng trên đường dây: cáp kém hoặc dài quá 100 m, đầu bấm RJ45 lỏng / sai sơ đồ T568A–B, nhiễu điện từ, cổng hay card mạng hỏng. Lệch song công cũng làm tăng lỗi FCS ở đầu song công toàn phần.'),
          _('Thay dây nhảy, bấm lại đầu RJ45, đo cáp bằng máy test (sơ đồ dây, chiều dài); đổi sang cổng khác để khoanh vùng; đặt cả hai đầu ở chế độ tự thương lượng (Auto).'),
          REF_ERR);
    end
    else if (p.DFcs < 0) and (p.DInErr < 0) and (Max(p.InErr, p.Fcs) > 0) and (p.Oper = 1) then
      Add(shErrors, 0, Format(_('%d lỗi nhận từ khi switch khởi động'), [Max(p.InErr, p.Fcs)]),
        _('Bộ đếm tích luỹ – chưa biết lỗi còn tăng hay không.'),
        _('Đọc lại sau vài phút: tNetKit so với lần đọc này để biết lỗi có đang tăng.'), REF_ERR);
    if p.DOutErr >= SWH_ERR_MIN then
      Add(shOutErrors, 1, Format(_('Lỗi gửi tăng %d trong %s'), [p.DOutErr, DurText(sec)]),
        _('Switch không gửi được khung: va chạm quá mức khi chạy bán song công / lệch song công, hoặc cổng hỏng.'),
        _('Kiểm tra song công hai đầu (đều Auto), thử cổng khác.'), 'RFC 2863 ifOutErrors');  {noi18n}
    { va chạm muộn: không thể có trên đường song công toàn phần }
    if p.DLate > 0 then
      Add(shLate, 2, Format(_('Va chạm muộn tăng %d'), [p.DLate]),
        _('Va chạm muộn chỉ xảy ra ở bán song công: lệch song công (một đầu ép tốc độ / song công, đầu kia tự thương lượng rơi về half) hoặc cáp quá dài.'),
        _('Đặt cả hai đầu Auto, hoặc cùng ép một tốc độ và Full ở cả hai đầu; kiểm tra chiều dài cáp ≤ 100 m.'), RefDuplex)
    else if (p.DLate < 0) and (p.Late > 0) and (p.Oper = 1) then
      Add(shLate, 0, Format(_('%d va chạm muộn từ khi switch khởi động'), [p.Late]),
        _('Bộ đếm tích luỹ – có lúc cổng từng lệch song công.'), _('Đọc lại sau vài phút để biết còn tăng không.'), RefDuplex);
    if (p.Oper = 1) and (p.Duplex = 2) then
      Add(shHalf, 1, _('Đang chạy bán song công (half duplex)'),
        _('Thường do đầu kia ép tốc độ: tự thương lượng gặp đầu ép tốc độ chỉ nhận ra tốc độ (parallel detection), không biết song công → mặc định half; đầu ép Full còn đầu này Half = lệch song công.'),
        _('Đặt cả hai đầu Auto (khuyến nghị) hoặc cùng ép tốc độ + Full ở cả hai đầu.'), RefDuplex);
    { tốc độ thấp bất thường }
    if (p.Oper = 1) and (p.SpeedMbps > 0) and (p.SpeedMbps <= 100) and (GigName(p.Name) or (gig * 2 > up)) then
    begin
      if p.PrevSpeed >= 1000 then
        Add(shSlow, 1, Format(_('Tụt từ %s xuống %d Mb/s'), [IfThen(p.PrevSpeed >= 1000, FormatFloat('0.#', p.PrevSpeed / 1000) + ' Gb/s',  {noi18n}
          IntToStr(p.PrevSpeed) + ' Mb/s'), p.SpeedMbps]),  {noi18n}
          _('1000BASE-T cần đủ 4 đôi dây, 100BASE-TX chỉ dùng 2 đôi: cổng vừa chạy gigabit nay tụt xuống thường là một đôi dây đứt / tiếp xúc kém (đầu bấm, ổ cắm mạng, dây bị dập).'),
          _('Đo cáp bằng máy test (đủ 8 sợi), bấm lại đầu / thay dây nhảy Cat5e hoặc Cat6.'), RefSpeed)
      else
        Add(shSlow, 0, Format(_('Chạy %d Mb/s trên switch gigabit'), [p.SpeedMbps]),
          _('Thiết bị đầu kia chỉ hỗ trợ 100 Mb/s (máy in, camera, điện thoại IP cũ…), hoặc cáp thiếu đôi dây (1000BASE-T cần đủ 4 đôi, 100BASE-TX chỉ 2), cáp Cat5 cũ, cổng bị ép tốc độ.'),
          _('Nếu thiết bị hỗ trợ gigabit: đo cáp (đủ 8 sợi), thay Cat5e / Cat6, bỏ ép tốc độ. Thiết bị chỉ 100 Mb/s thì bỏ qua.'),
          RefSpeed);
    end;
    { cổng nhảy }
    if p.Flaps > 0 then
      Add(shFlap, IfThen(p.Flaps >= 3, 2, 1),
        Format(_('Cổng đổi trạng thái %d lần trong %d giờ (lần cuối %s)'), [p.Flaps, SWH_FLAP_HOURS,
          FormatDateTime('dd"/"mm hh:nn', p.ChangedAt)]),  {noi18n}
        _('Cáp / đầu bấm lỏng, thiết bị đầu kia khởi động lại hoặc ngủ (tiết kiệm điện), nguồn PoE không đủ làm thiết bị khởi động lại, vòng lặp / spanning-tree.'),
        _('Kiểm tra cáp & đầu bấm, nhật ký thiết bị đầu kia, ngân sách PoE; xem nhật ký switch (Giám sát › Nhật ký thiết bị).'),
        'RFC 2863 ifLastChange')  {noi18n}
    else if (H.PrevAt = 0) and (p.Oper = 1) and (p.ChangedAt > 0) and (H.At - p.ChangedAt < 15 / 1440) then
      Add(shFlap, 0, Format(_('Cổng vừa đổi trạng thái lúc %s'), [FormatDateTime('hh:nn', p.ChangedAt)]),  {noi18n}
        _('Cổng vừa lên lại – có thể do cắm dây / thiết bị khởi động, hoặc cổng chập chờn.'),
        _('Đọc lại sau ít phút: nhảy tiếp thì kiểm tra cáp.'), 'RFC 2863 ifLastChange');  {noi18n}
    { gói bị bỏ (không phải lỗi đường dây) }
    if (p.DInDisc > 0) and (p.DPkts > 0) and (p.DInDisc / (p.DPkts + p.DInDisc) >= SWH_ERR_HIGH) then
      Add(shDiscards, 0, Format(_('Bỏ %d gói hợp lệ (%s)'), [p.DInDisc, PctText(p.DInDisc / (p.DPkts + p.DInDisc))]),
        _('Switch bỏ gói không lỗi: tràn bộ đệm khi lưu lượng dồn (nghẽn cổng nối lên), gói VLAN không cho phép, QoS / storm-control chặn – không phải lỗi cáp.'),
        _('Xem mức dùng cổng nối lên (nút Lưu lượng), VLAN cho phép trên trunk, cấu hình storm-control.'), 'RFC 2863 ifInDiscards');  {noi18n}
    { PoE }
    if (p.PoeIndex > 0) and ((p.PoeStatus = 4) or (p.PoeStatus = 6)) then
      Add(shPoeFault, 2, Format(_('PoE lỗi (%s)'), [PoeStatusName(p.PoeStatus)]),
        _('Thiết bị hoặc cáp chập / quá dòng, thiết bị đòi công suất vượt mức cổng, cáp kém (điện trở cao), nguồn PSE quá nhiệt hoặc hết ngân sách.'),
        _('Rút ra cắm lại, thử dây khác; so class thiết bị với công suất cổng (802.3af 15,4 W · 802.3at 30 W · 802.3bt 60–90 W tại PSE); tắt / bật PoE trên cổng.'),
        REF_POE);
  end;
  { nguồn PSE / ngân sách }
  for k := 0 to High(H.Poe) do
  begin
    if H.Poe[k].Oper = 3 then
    begin
      iss := Default(TSwhIssue);
      iss.Kind := shPseFault;
      iss.Level := 2;
      iss.Port := Format(_('PoE nhóm %d'), [H.Poe[k].Group]);
      iss.Title := _('Nguồn PoE (PSE) báo hỏng');
      iss.Cause := _('Bộ nguồn cấp PoE của switch / thành viên stack báo trạng thái faulty.');
      iss.Fix := _('Kiểm tra nguồn phụ (RPS), nhiệt độ, nhật ký switch; liên hệ hãng nếu còn bảo hành.');
      iss.Ref := 'RFC 3621 pethMainPseOperStatus';  {noi18n}
      SetLength(H.Issues, Length(H.Issues) + 1);
      H.Issues[High(H.Issues)] := iss;
    end;
    if H.Poe[k].PowerW <= 0 then
      Continue;
    pct := Round(100 * H.Poe[k].UsedW / H.Poe[k].PowerW);
    lim := IfThen((H.Poe[k].Threshold > 0) and (H.Poe[k].Threshold < 100), H.Poe[k].Threshold, SWH_POE_BUDGET);
    if pct >= lim then
    begin
      iss := Default(TSwhIssue);
      iss.Kind := shPoeBudget;
      iss.Level := IfThen(pct >= 100, 2, 1);
      iss.Port := Format(_('PoE nhóm %d'), [H.Poe[k].Group]);
      iss.Title := Format(_('Ngân sách PoE dùng %d %% (%d / %d W, ngưỡng %d %%)'), [pct, H.Poe[k].UsedW, H.Poe[k].PowerW, lim]);
      iss.Cause := _('Tổng công suất thiết bị PoE gần chạm công suất nguồn: cắm thêm thiết bị, hoặc thiết bị tăng tải (camera bật hồng ngoại, AP khởi động) sẽ bị từ chối cấp điện / ngắt cổng ưu tiên thấp.');
      iss.Fix := _('Đặt ưu tiên PoE cho thiết bị quan trọng, chuyển bớt thiết bị sang switch khác / bộ cấp nguồn PoE rời, nâng bộ nguồn PSE.');
      iss.Ref := 'RFC 3621 pethMainPsePower / ConsumptionPower / UsageThreshold';  {noi18n}
      SetLength(H.Issues, Length(H.Issues) + 1);
      H.Issues[High(H.Issues)] := iss;
    end;
  end;
  { nặng trước }
  for k := 1 to High(H.Issues) do
  begin
    iss := H.Issues[k];
    up := k - 1;
    while (up >= 0) and (H.Issues[up].Level < iss.Level) do
    begin
      H.Issues[up + 1] := H.Issues[up];
      Dec(up);
    end;
    H.Issues[up + 1] := iss;
  end;
end;

function SwhWorst(const H: TSwHealth): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(H.Issues) do
    Result := Max(Result, H.Issues[i].Level);
end;

function PoeStatusName(S: Integer): string;
begin
  case S of
    1: Result := _('tắt');
    2: Result := _('đang dò');
    3: Result := _('đang cấp');
    4: Result := 'fault';  {noi18n}
    5: Result := _('thử nghiệm');
    6: Result := 'otherFault';  {noi18n}
  else
    Result := '';
  end;
end;

function PortPoeShort(const P: TPortHealth): string;
begin
  Result := '';
  if P.PoeIndex <= 0 then
    Exit;
  case P.PoeStatus of
    3: Result := _('Cấp') + IfThen(P.PoeClass > 0, ' · class ' + IntToStr(P.PoeClass - 1), '');  {noi18n}
    4, 6: Result := _('Lỗi');
    1: Result := _('Tắt');
    2: Result := '–';
  else
    Result := PoeStatusName(P.PoeStatus);
  end;
end;

function PortHealthShort(const H: TSwHealth; IfIndex: Integer; out Level: Integer): string;
var
  i, best: Integer;
begin
  Result := '';
  Level := -1;
  i := PortHealthIdx(H, IfIndex);
  if i < 0 then
    Exit;
  best := -1;
  for i := 0 to High(H.Issues) do
    if (H.Issues[i].IfIndex = IfIndex) and ((best < 0) or (H.Issues[i].Level > H.Issues[best].Level)) then
      best := i;
  if best < 0 then
  begin
    i := PortHealthIdx(H, IfIndex);
    if H.Ports[i].Oper = 1 then
      Result := _('Tốt');
    Exit;
  end;
  Level := H.Issues[best].Level;
  case H.Issues[best].Kind of
    shErrors, shFcs: Result := _('Lỗi CRC');
    shOutErrors: Result := _('Lỗi gửi');
    shLate: Result := _('Va chạm muộn');
    shHalf: Result := 'Half duplex';  {noi18n}
    shSlow: Result := IntToStr(H.Ports[PortHealthIdx(H, IfIndex)].SpeedMbps) + ' Mb/s';  {noi18n}
    shFlap: Result := _('Cổng nhảy');
    shDiscards: Result := _('Bỏ gói');
    shPoeFault: Result := _('PoE lỗi');
  else
    Result := H.Issues[best].Title;
  end;
  if Level = 0 then
    Result := Result + ' (i)';
end;

function PoeBudgetText(const B: TPoeBudget): string;
begin
  if B.PowerW <= 0 then
    Exit('');
  Result := Format(_('Ngân sách PoE: %d / %d W (%d %%) · còn %d W'), [B.UsedW, B.PowerW, Round(100 * B.UsedW / B.PowerW),
    Max(0, B.PowerW - B.UsedW)]);
end;

function SwHealthText(const H: TSwHealth): string;
var
  sl: TStringList;
  i, poe, lv: Integer;
  st: string;
begin
  sl := TStringList.Create;
  try
    sl.Add(Format(_('Sức khoẻ cổng – %s'), [IfThen(H.Name <> '', H.Name + ' (' + H.Ip + ')', H.Ip)]));
    if H.Err <> '' then
    begin
      sl.Add('  ' + H.Err);
      Exit(sl.Text);
    end;
    sl.Add('  ' + Format(_('đọc lúc %s · %d cổng'), [FormatDateTime('dd"/"mm"/"yyyy hh:nn', H.At), Length(H.Ports)]) +
      IfThen(H.PrevAt > 0, ' · ' + Format(_('so với lần đọc %s'), [FormatDateTime('dd"/"mm hh:nn', H.PrevAt)]),
      ' · ' + _('lần đọc đầu – đọc lại để thấy lỗi có đang tăng')) +
      ' · EtherLike-MIB ' + IfThen(H.HasEther, _('có'), _('không')) + ' · PoE ' + IfThen(H.HasPoe, _('có'), _('không')));  {noi18n}
    for i := 0 to High(H.Poe) do
      if H.Poe[i].PowerW > 0 then
        sl.Add('  ' + PoeBudgetText(H.Poe[i]) + IfThen(Length(H.Poe) > 1, Format(' (%s %d)', [_('nhóm'), H.Poe[i].Group]), ''));
    poe := 0;
    for i := 0 to High(H.Ports) do
      if H.Ports[i].PoeStatus = 3 then
        Inc(poe);
    if H.HasPoe then
      sl.Add('  ' + Format(_('%d cổng đang cấp PoE'), [poe]));
    sl.Add('');
    for i := 0 to High(H.Ports) do
    begin
      if H.Ports[i].Oper <> 1 then
        Continue;
      st := PortHealthShort(H, H.Ports[i].IfIndex, lv);
      sl.Add(Format('  %-12s %-9s %-14s %s', [H.Ports[i].Name,
        IfThen(H.Ports[i].SpeedMbps >= 1000, FormatFloat('0.#', H.Ports[i].SpeedMbps / 1000) + ' Gb/s',  {noi18n}
        IfThen(H.Ports[i].SpeedMbps > 0, IntToStr(H.Ports[i].SpeedMbps) + ' Mb/s', '')),  {noi18n}
        IfThen(H.Ports[i].Duplex = 2, 'half', IfThen(H.Ports[i].Duplex = 3, 'full', '')) +  {noi18n}
        IfThen(PortPoeShort(H.Ports[i]) <> '', ' · PoE ' + PortPoeShort(H.Ports[i]), ''), st]));  {noi18n}
    end;
    sl.Add('');
    if Length(H.Issues) = 0 then
      sl.Add(_('Không thấy vấn đề.'))
    else
    begin
      sl.Add(Format(_('Vấn đề (%d):'), [Length(H.Issues)]));
      for i := 0 to High(H.Issues) do
      begin
        sl.Add(Format('  [%s] %s – %s', [LevelName(H.Issues[i].Level), H.Issues[i].Port, H.Issues[i].Title]));  {noi18n}
        sl.Add('      ' + _('Nguyên nhân: ') + H.Issues[i].Cause);
        sl.Add('      ' + _('Cách xử lý: ') + H.Issues[i].Fix);
        sl.Add('      ' + _('Căn cứ: ') + H.Issues[i].Ref);
      end;
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function BuildSwHealthAlerts(var H: TSwHealth): TAlertArray;
var
  i, lv: Integer;
  code, det, nm: string;
begin
  Result := nil;
  code := '';
  det := '';
  lv := 0;
  for i := 0 to High(H.Issues) do
    if H.Issues[i].Level >= 1 then
    begin
      code := code + IntToStr(Ord(H.Issues[i].Kind)) + ':' + H.Issues[i].Port + '|';
      det := det + IfThen(det <> '', ' · ', '') + H.Issues[i].Port + ': ' + H.Issues[i].Title;
      lv := Max(lv, H.Issues[i].Level);
    end;
  if code = H.Alerted then
    Exit;
  H.Alerted := code;
  if code = '' then
    Exit;   // đã hết vấn đề – không báo
  nm := IfThen(H.Name <> '', H.Name, H.Ip);
  for i := 0 to High(H.Issues) do
    if H.Issues[i].Level >= 1 then
    begin
      AddAlert(Result, akSwitchPort, lv, 'swh:' + H.Ip, Copy(H.Ip, 1, Pos(':', H.Ip + ':') - 1),  {noi18n}
        Format(_('Switch %s – %s: %s'), [nm, H.Issues[i].Port, H.Issues[i].Title]), det);
      Break;
    end;
end;

{ ---------------------------------------------------------------- bản mẫu }

function DemoSwHealth: TSwHealths;
var
  h: TSwHealth;
  i: Integer;
  p: TPortHealth;
  t: TDateTime;

  procedure NewSw(const Ip, Name: string; Count: Integer);
  var
    j: Integer;
  begin
    h := Default(TSwHealth);
    h.Ip := Ip;
    h.Name := Name;
    h.At := t;
    h.PrevAt := t - 15 / 1440;
    h.Uptime := 360000000;
    h.HasEther := True;
    h.HasPkts := True;
    SetLength(h.Ports, Count);
    for j := 0 to Count - 1 do
    begin
      h.Ports[j] := EmptyPort;
      h.Ports[j].IfIndex := j + 1;
      h.Ports[j].Name := 'Gi1/0/' + IntToStr(j + 1);  {noi18n}
      h.Ports[j].Oper := 2;
      h.Ports[j].Duplex := 1;
      h.Ports[j].InErr := 0;
      h.Ports[j].OutErr := 0;
      h.Ports[j].InDisc := 0;
      h.Ports[j].Fcs := 0;
      h.Ports[j].Align := 0;
      h.Ports[j].Late := 0;
      h.Ports[j].DInErr := 0;
      h.Ports[j].DOutErr := 0;
      h.Ports[j].DInDisc := 0;
      h.Ports[j].DFcs := 0;
      h.Ports[j].DAlign := 0;
      h.Ports[j].DLate := 0;
      h.Ports[j].Pkts := 9000000 + j * 1234567;
      h.Ports[j].DPkts := 0;
    end;
  end;

  procedure Up(J: Integer; Speed: Int64; Pkts: Int64);
  begin
    h.Ports[J - 1].Oper := 1;
    h.Ports[J - 1].SpeedMbps := Speed;
    h.Ports[J - 1].PrevSpeed := Speed;
    h.Ports[J - 1].Duplex := 3;
    h.Ports[J - 1].DPkts := Pkts;
    h.Ports[J - 1].LastChange := 1000;
    h.Ports[J - 1].ChangedAt := t - 41;
  end;

begin
  Result := nil;
  t := Now;
  { SW-TANG1: cổng 5 (P.Ke toan) lỗi CRC tăng, cổng 7 lệch song công, cổng 9 chạy 100 Mb/s }
  NewSw('192.168.1.3', 'SW-TANG1', 24);  {noi18n}
  for i := 1 to 9 do
    if i <> 8 then
      Up(i, 1000, 180000 + i * 5300);
  Up(24, 1000, 2400000);
  h.Ports[4].InErr := 9132;
  h.Ports[4].Fcs := 9120;
  h.Ports[4].DInErr := 132;
  h.Ports[4].DFcs := 128;
  h.Ports[4].DAlign := 4;
  h.Ports[4].Align := 12;
  h.Ports[6].SpeedMbps := 100;
  h.Ports[6].PrevSpeed := 100;
  h.Ports[6].Duplex := 2;
  h.Ports[6].Late := 37;
  h.Ports[6].DLate := 6;
  h.Ports[8].SpeedMbps := 100;
  h.Ports[8].PrevSpeed := 1000;
  AnalyzeSwHealth(h);
  h.Alerted := '';
  SetLength(Result, 1);
  Result[0] := h;
  { SW-TANG2: PoE – camera, AP, điện thoại; cổng 2 lỗi PoE; ngân sách 92 % }
  NewSw('192.168.1.4', 'SW-TANG2', 24);  {noi18n}
  h.HasPoe := True;
  for i := 1 to 4 do
    Up(i, 1000, 90000 + i * 4100);
  Up(24, 1000, 1900000);
  for i := 0 to 7 do
  begin
    p := h.Ports[i];
    p.PoeGroup := 1;
    p.PoeIndex := i + 1;
    p.PoeAdmin := 1;
    p.PoeStatus := 2;
    h.Ports[i] := p;
  end;
  h.Ports[0].PoeStatus := 3;
  h.Ports[0].PoeClass := 4;   // class 3
  h.Ports[1].PoeStatus := 4;
  h.Ports[1].PoeClass := 1;
  h.Ports[2].PoeStatus := 3;
  h.Ports[2].PoeClass := 3;
  h.Ports[3].PoeStatus := 3;
  h.Ports[3].PoeClass := 5;   // class 4 (AP)
  h.Ports[3].Flaps := 2;
  h.Ports[3].FlapSince := t - 5 / 24;
  h.Ports[3].ChangedAt := t - 38 / 1440;
  SetLength(h.Poe, 1);
  h.Poe[0].Group := 1;
  h.Poe[0].PowerW := 65;
  h.Poe[0].UsedW := 60;
  h.Poe[0].Oper := 1;
  AnalyzeSwHealth(h);
  SetLength(Result, 2);
  Result[1] := h;
end;

end.
