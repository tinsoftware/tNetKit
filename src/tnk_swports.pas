{ tNetKit – Switch & cổng: đọc qua SNMP (chỉ đọc) bảng địa chỉ MAC của switch – forwarding database / FDB
  (Q-BRIDGE-MIB dot1qTpFdbPort, không có thì BRIDGE-MIB dot1dTpFdbPort), số cổng bridge → ifIndex (dot1dBasePortIfIndex),
  tên cổng (IF-MIB ifName / ifDescr / ifAlias, ifOperStatus, ifHighSpeed), hàng xóm LLDP (IEEE 802.1AB, LLDP-MIB).
  → thiết bị nào cắm cổng nào; phân biệt cổng truy nhập (access / edge – 1 vài MAC) với cổng nối lên (uplink / trunk –
  nhiều MAC hoặc có switch hàng xóm qua LLDP). Danh sách switch + kết quả đọc gần nhất: switches.json.
  Tra một thiết bị miễn phí; đọc mọi switch một lượt & nối dây đúng cổng trên sơ đồ là Pro (pfSwitchAll). Không phụ thuộc LCL. }
unit tnk_swports;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, tnk_net, tnk_netmap;

const
  UPLINK_MACS = 4;   // cổng thấy từ ngần này MAC trở lên coi là cổng nối lên (uplink / trunk)

type
  TPortRole = (prEmpty, prAccess, prUplink);

  TSwPort = record
    IfIndex, BridgePort: Integer;
    Name, Alias: string;
    Oper: Integer;              // 1 up · 2 down · 0 chưa rõ
    SpeedMbps: Int64;
    Macs: TStringArray;
    LldpName, LldpPort: string; // switch / AP hàng xóm (LLDP)
    // lưu lượng (IF-MIB ifHCInOctets / ifHCOutOctets – Counter64; không có thì ifInOctets / ifOutOctets)
    InOct, OutOct, InErr: Int64;   // bộ đếm lần đọc gần nhất (-1 không đọc được)
    InBps, OutBps: Int64;          // bit/giây giữa 2 lần đọc (-1 chưa đủ 2 lần đọc)
  end;
  TSwPorts = array of TSwPort;

  TSwitch = class
  public
    Ip, Community: string;      // Community '' = dùng community chung trong Cài đặt
    Name, Descr: string;
    ReadAt: TDateTime;
    Err: string;
    Ports: TSwPorts;
    CntAt: TDateTime;           // lúc đọc bộ đếm lưu lượng
    IsRouter: Boolean;          // không có bảng MAC của switch (BRIDGE-MIB) → router / tường lửa: MAC lấy từ bảng ARP theo cổng
    function Role(I: Integer): TPortRole;
    function MacCount: Integer;
    function Title: string;
  end;

  TSwLoc = record
    Sw: TSwitch;
    Port: Integer;              // chỉ số trong Sw.Ports; -1 nếu không thấy
  end;

  TSwitchBook = class
  private
    FList: TObjectList;
    function GetItem(I: Integer): TSwitch;
  public
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    property Items[I: Integer]: TSwitch read GetItem; default;
    function Find(const Ip: string): TSwitch;
    function Add(const Ip: string): TSwitch;
    procedure Delete(I: Integer);
    procedure Load(const FileName: string);
    procedure Save(const FileName: string);
    { cổng của MAC: ưu tiên cổng truy nhập (ít MAC nhất) – cổng nối lên thấy MAC của cả tầng dưới }
    function Locate(const Mac: string): TSwLoc;
    function LocText(const Mac: string): string;
    function ToText(Only: TSwitch = nil): string;
    function ToJsonText: string;
  end;

var
  { danh sách switch dùng chung trong app (cửa sổ chính tạo) – cột "Cổng switch", khung chi tiết; nil ở dòng lệnh }
  SwBook: TSwitchBook = nil;

{ "SW-TANG1 · Gi1/0/12" theo bảng MAC đã đọc ('' nếu chưa biết / chưa có SwBook) }
function SwPortOf(const Mac: string): string;
function RoleName(R: TPortRole): string;
function SwitchesFile: string;
{ đọc một switch (cổng, FDB, LLDP). False + Sw.Err khi không đọc được }
function ReadSwitch(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer): Boolean;
{ chỉ đọc bộ đếm lưu lượng (nhanh – 2 bảng) rồi tính bit/giây so với lần đọc trước }
function ReadSwitchCounters(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer): Boolean;
{ "12.3 Mb/s" }
function RateText(Bps: Int64): string;
{ % dùng của cổng (lớn hơn trong vào / ra), -1 không rõ }
function PortUtil(const P: TSwPort): Integer;
{ nối dây đúng cổng trên sơ đồ: nút switch (khoá sw:<ip>), thiết bị ở cổng truy nhập → dây nhãn tên cổng, switch ↔ switch
  theo LLDP. Trả số dây đã thêm / sửa. }
function ApplyPortsToMap(Map: TNetMap; Book: TSwitchBook; MaxSwitches: Integer = 0): Integer;
{ số switch (không tính router) đã đọc – để báo giới hạn bản miễn phí (1 switch) }
function SwitchesForMap(Book: TSwitchBook): Integer;
{ bản mẫu TNK_DEMO: 2 switch khớp thiết bị mẫu }
procedure DemoSwitches(Book: TSwitchBook);

implementation

uses
  StrUtils, Math, DateUtils, fpjson, jsonparser, tnk_sys, tnk_i18n, tnk_model, tnk_snmpwalk, tnk_discover, tnk_watch;

const
  OID_IFDESCR = '1.3.6.1.2.1.2.2.1.2';                 {noi18n}
  OID_IFOPER = '1.3.6.1.2.1.2.2.1.8';                  {noi18n}
  OID_IFTYPE = '1.3.6.1.2.1.2.2.1.3';                  {noi18n}
  OID_IFNAME = '1.3.6.1.2.1.31.1.1.1.1';               {noi18n}
  OID_IFHSPEED = '1.3.6.1.2.1.31.1.1.1.15';            {noi18n}
  OID_IFALIAS = '1.3.6.1.2.1.31.1.1.1.18';             {noi18n}
  OID_BASEPORT = '1.3.6.1.2.1.17.1.4.1.2';             {noi18n}
  OID_QFDB_PORT = '1.3.6.1.2.1.17.7.1.2.2.1.2';        {noi18n}
  OID_FDB_PORT = '1.3.6.1.2.1.17.4.3.1.2';             {noi18n}
  OID_LLDP_REM_PORTID = '1.0.8802.1.1.2.1.4.1.1.7';    {noi18n}
  OID_LLDP_REM_PORTDESC = '1.0.8802.1.1.2.1.4.1.1.8';  {noi18n}
  OID_LLDP_REM_SYSNAME = '1.0.8802.1.1.2.1.4.1.1.9';   {noi18n}
  OID_LLDP_LOC_PORTID = '1.0.8802.1.1.2.1.3.7.1.3';    {noi18n}
  OID_IFHCIN = '1.3.6.1.2.1.31.1.1.1.6';               {noi18n}
  OID_IFHCOUT = '1.3.6.1.2.1.31.1.1.1.10';             {noi18n}
  OID_IFIN = '1.3.6.1.2.1.2.2.1.10';                   {noi18n}
  OID_IFOUT = '1.3.6.1.2.1.2.2.1.16';                  {noi18n}
  OID_IFINERR = '1.3.6.1.2.1.2.2.1.14';                {noi18n}
  OID_ARP_MAC = '1.3.6.1.2.1.4.22.1.2';                {noi18n}  // ipNetToMediaPhysAddress.<ifIndex>.<ip>

function RateText(Bps: Int64): string;
begin
  if Bps < 0 then
    Result := '–'
  else if Bps >= 1000000000 then
    Result := FormatFloat('0.0#', Bps / 1e9) + ' Gb/s'  {noi18n}
  else if Bps >= 1000000 then
    Result := FormatFloat('0.#', Bps / 1e6) + ' Mb/s'  {noi18n}
  else
    Result := FormatFloat('0', Bps / 1e3) + ' kb/s';  {noi18n}
end;

function PortUtil(const P: TSwPort): Integer;
begin
  if (P.SpeedMbps <= 0) or (P.InBps < 0) then
    Exit(-1);
  Result := Round(100 * Max(P.InBps, P.OutBps) / (P.SpeedMbps * 1e6));
end;

function RoleName(R: TPortRole): string;
begin
  case R of
    prAccess: Result := _('Cổng truy nhập (access)');
    prUplink: Result := _('Cổng nối lên (uplink / trunk)');
  else
    Result := _('Chưa thấy thiết bị');
  end;
end;

function SwPortOf(const Mac: string): string;
begin
  if (SwBook = nil) or (Mac = '') then
    Result := ''
  else
    Result := SwBook.LocText(Mac);
end;

function SwitchesFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'switches.json';  {noi18n}
end;

{ ---------------------------------------------------------------- TSwitch }

function TSwitch.Role(I: Integer): TPortRole;
begin
  if (Ports[I].LldpName <> '') or (Length(Ports[I].Macs) >= UPLINK_MACS) then
    Result := prUplink
  else if Length(Ports[I].Macs) > 0 then
    Result := prAccess
  else
    Result := prEmpty;
end;

function TSwitch.MacCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(Ports) do
    Inc(Result, Length(Ports[i].Macs));
end;

function TSwitch.Title: string;
begin
  if Name <> '' then
    Result := Name + ' (' + Ip + ')'
  else if IsRouter then
    Result := 'Router (' + Ip + ')'  {noi18n}
  else
    Result := Ip;
end;

{ ---------------------------------------------------------------- TSwitchBook }

constructor TSwitchBook.Create;
begin
  FList := TObjectList.Create(True);
end;

destructor TSwitchBook.Destroy;
begin
  FList.Free;
  inherited Destroy;
end;

function TSwitchBook.GetItem(I: Integer): TSwitch;
begin
  Result := TSwitch(FList[I]);
end;

function TSwitchBook.Count: Integer;
begin
  Result := FList.Count;
end;

function TSwitchBook.Find(const Ip: string): TSwitch;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Items[i].Ip = Ip then
      Exit(Items[i]);
  Result := nil;
end;

function TSwitchBook.Add(const Ip: string): TSwitch;
begin
  Result := Find(Ip);
  if Result <> nil then
    Exit;
  Result := TSwitch.Create;
  Result.Ip := Ip;
  FList.Add(Result);
end;

procedure TSwitchBook.Delete(I: Integer);
begin
  FList.Delete(I);
end;

procedure TSwitchBook.Load(const FileName: string);
var
  sl: TStringList;
  d: TJSONData;
  ja, jp, jm: TJSONArray;
  jo, po: TJSONObject;
  i, k, m: Integer;
  sw: TSwitch;
begin
  FList.Clear;
  if not FileExists(FileName) then
    Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FileName);
    try
      d := GetJSON(sl.Text);
    except
      Exit;
    end;
  finally
    sl.Free;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    ja := TJSONObject(d).Get('switches', TJSONArray(nil));  {noi18n}
    if ja = nil then
      Exit;
    for i := 0 to ja.Count - 1 do
    begin
      jo := ja.Objects[i];
      sw := Add(jo.Get('ip', ''));  {noi18n}
      sw.Community := Unprotect(jo.Get('community', ''));  {noi18n}
      sw.Name := jo.Get('name', '');  {noi18n}
      sw.Descr := jo.Get('descr', '');  {noi18n}
      sw.Err := jo.Get('err', '');  {noi18n}
      sw.IsRouter := jo.Get('router', False);  {noi18n}
      sw.ReadAt := 0;
      if jo.Get('readAt', '') <> '' then  {noi18n}
        sw.ReadAt := ScanDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', jo.Get('readAt', ''));  {noi18n}
      if jo.Get('cntAt', '') <> '' then  {noi18n}
        sw.CntAt := ScanDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', jo.Get('cntAt', ''));  {noi18n}
      jp := jo.Get('ports', TJSONArray(nil));  {noi18n}
      if jp = nil then
        Continue;
      SetLength(sw.Ports, jp.Count);
      for k := 0 to jp.Count - 1 do
      begin
        po := jp.Objects[k];
        sw.Ports[k] := Default(TSwPort);
        sw.Ports[k].IfIndex := po.Get('if', 0);  {noi18n}
        sw.Ports[k].BridgePort := po.Get('bp', 0);  {noi18n}
        sw.Ports[k].Name := po.Get('name', '');  {noi18n}
        sw.Ports[k].Alias := po.Get('alias', '');  {noi18n}
        sw.Ports[k].Oper := po.Get('oper', 0);  {noi18n}
        sw.Ports[k].SpeedMbps := po.Get('speed', Int64(0));  {noi18n}
        sw.Ports[k].LldpName := po.Get('lldp', '');  {noi18n}
        sw.Ports[k].LldpPort := po.Get('lldpPort', '');  {noi18n}
        sw.Ports[k].InOct := po.Get('inOct', Int64(-1));  {noi18n}
        sw.Ports[k].OutOct := po.Get('outOct', Int64(-1));  {noi18n}
        sw.Ports[k].InErr := po.Get('inErr', Int64(-1));  {noi18n}
        sw.Ports[k].InBps := po.Get('inBps', Int64(-1));  {noi18n}
        sw.Ports[k].OutBps := po.Get('outBps', Int64(-1));  {noi18n}
        jm := po.Get('macs', TJSONArray(nil));  {noi18n}
        if jm <> nil then
        begin
          SetLength(sw.Ports[k].Macs, jm.Count);
          for m := 0 to jm.Count - 1 do
            sw.Ports[k].Macs[m] := jm.Strings[m];
        end;
      end;
    end;
  finally
    d.Free;
  end;
end;

function TSwitchBook.ToJsonText: string;
var
  jo, so, po: TJSONObject;
  ja, jp, jm: TJSONArray;
  i, k, m: Integer;
  sw: TSwitch;
begin
  jo := TJSONObject.Create;
  try
    ja := TJSONArray.Create;
    for i := 0 to Count - 1 do
    begin
      sw := Items[i];
      so := TJSONObject.Create;
      so.Add('ip', sw.Ip);  {noi18n}
      if sw.Community <> '' then
        so.Add('community', Protect(sw.Community));  {noi18n}
      so.Add('name', sw.Name);  {noi18n}
      so.Add('descr', sw.Descr);  {noi18n}
      so.Add('err', sw.Err);  {noi18n}
      if sw.IsRouter then
        so.Add('router', True);  {noi18n}
      if sw.CntAt > 0 then
        so.Add('cntAt', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', sw.CntAt));  {noi18n}
      if sw.ReadAt > 0 then
        so.Add('readAt', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', sw.ReadAt));  {noi18n}
      jp := TJSONArray.Create;
      for k := 0 to High(sw.Ports) do
      begin
        po := TJSONObject.Create;
        po.Add('if', sw.Ports[k].IfIndex);  {noi18n}
        po.Add('bp', sw.Ports[k].BridgePort);  {noi18n}
        po.Add('name', sw.Ports[k].Name);  {noi18n}
        po.Add('alias', sw.Ports[k].Alias);  {noi18n}
        po.Add('oper', sw.Ports[k].Oper);  {noi18n}
        po.Add('speed', sw.Ports[k].SpeedMbps);  {noi18n}
        po.Add('role', Ord(sw.Role(k)));  {noi18n}
        if sw.Ports[k].InOct >= 0 then
        begin
          po.Add('inOct', sw.Ports[k].InOct);  {noi18n}
          po.Add('outOct', sw.Ports[k].OutOct);  {noi18n}
          po.Add('inErr', sw.Ports[k].InErr);  {noi18n}
        end;
        if sw.Ports[k].InBps >= 0 then
        begin
          po.Add('inBps', sw.Ports[k].InBps);  {noi18n}
          po.Add('outBps', sw.Ports[k].OutBps);  {noi18n}
        end;
        if sw.Ports[k].LldpName <> '' then
        begin
          po.Add('lldp', sw.Ports[k].LldpName);  {noi18n}
          po.Add('lldpPort', sw.Ports[k].LldpPort);  {noi18n}
        end;
        jm := TJSONArray.Create;
        for m := 0 to High(sw.Ports[k].Macs) do
          jm.Add(sw.Ports[k].Macs[m]);
        po.Add('macs', jm);  {noi18n}
        jp.Add(po);
      end;
      so.Add('ports', jp);  {noi18n}
      ja.Add(so);
    end;
    jo.Add('switches', ja);  {noi18n}
    Result := jo.FormatJSON;
  finally
    jo.Free;
  end;
end;

procedure TSwitchBook.Save(const FileName: string);
begin
  ForceDirectories(ExtractFileDir(FileName));
  WriteText(FileName, ToJsonText);
end;

function TSwitchBook.Locate(const Mac: string): TSwLoc;
var
  i, k, m, best: Integer;
  nm: string;
begin
  Result.Sw := nil;
  Result.Port := -1;
  nm := NormMac(Mac);
  if nm = '' then
    Exit;
  best := MaxInt;
  for i := 0 to Count - 1 do
    for k := 0 to High(Items[i].Ports) do
      for m := 0 to High(Items[i].Ports[k].Macs) do
        if Items[i].Ports[k].Macs[m] = nm then
        begin
          if (Items[i].Ports[k].LldpName = '') and (Length(Items[i].Ports[k].Macs) < best) then
          begin
            best := Length(Items[i].Ports[k].Macs);
            Result.Sw := Items[i];
            Result.Port := k;
          end
          else if Result.Sw = nil then
          begin
            Result.Sw := Items[i];
            Result.Port := k;
          end;
          Break;
        end;
end;

function TSwitchBook.LocText(const Mac: string): string;
var
  l: TSwLoc;
begin
  l := Locate(Mac);
  if l.Sw = nil then
    Exit('');
  Result := IfThen(l.Sw.Name <> '', l.Sw.Name, l.Sw.Ip) + ' · ' + l.Sw.Ports[l.Port].Name;
  if l.Sw.Role(l.Port) = prUplink then
    Result := Result + ' (' + _('qua cổng nối lên') + ')';
end;

function SpeedText(Mbps: Int64): string;
begin
  if Mbps <= 0 then
    Result := ''
  else if Mbps >= 1000 then
    Result := FormatFloat('0.#', Mbps / 1000) + ' Gb/s'  {noi18n}
  else
    Result := IntToStr(Mbps) + ' Mb/s';  {noi18n}
end;

function TSwitchBook.ToText(Only: TSwitch): string;
var
  sl: TStringList;
  i, k: Integer;
  sw: TSwitch;
  p: TSwPort;
  ln: string;
begin
  sl := TStringList.Create;
  try
    for i := 0 to Count - 1 do
    begin
      sw := Items[i];
      if (Only <> nil) and (sw <> Only) then
        Continue;
      sl.Add(sw.Title + IfThen(sw.Descr <> '', ' – ' + Copy(sw.Descr, 1, 80)));
      if sw.Err <> '' then
      begin
        sl.Add('  ' + sw.Err);
        Continue;
      end;
      if sw.ReadAt > 0 then
        sl.Add('  ' + Format(_('đọc lúc %s · %d cổng · %d MAC'), [FormatDateTime('dd"/"mm"/"yyyy hh:nn', sw.ReadAt),
          Length(sw.Ports), sw.MacCount]));
      for k := 0 to High(sw.Ports) do
      begin
        p := sw.Ports[k];
        if (Length(p.Macs) = 0) and (p.LldpName = '') and (p.Oper <> 1) then
          Continue;
        ln := Format('  %-12s %-5s %-9s %s', [p.Name, IfThen(p.Oper = 1, 'up', IfThen(p.Oper = 2, 'down', '')),  {noi18n}
          SpeedText(p.SpeedMbps), RoleName(sw.Role(k))]);
        if p.LldpName <> '' then
          ln := ln + ' · LLDP: ' + p.LldpName + IfThen(p.LldpPort <> '', ' ' + p.LldpPort);  {noi18n}
        if p.Alias <> '' then
          ln := ln + ' · "' + p.Alias + '"';
        if p.InBps >= 0 then
          ln := ln + ' · ' + Format(_('vào %s / ra %s'), [RateText(p.InBps), RateText(p.OutBps)]) +
            IfThen(PortUtil(p) >= 0, Format(' (%d%%)', [PortUtil(p)]), '');  {noi18n}
        if p.InErr > 0 then
          ln := ln + ' · ' + Format(_('%d lỗi nhận'), [p.InErr]);
        sl.Add(ln);
        if (Length(p.Macs) > 0) and (Length(p.Macs) < UPLINK_MACS) then
          sl.Add('      ' + string.Join(', ', p.Macs))
        else if Length(p.Macs) >= UPLINK_MACS then
          sl.Add('      ' + Format(_('%d MAC (thiết bị phía sau)'), [Length(p.Macs)]));
      end;
      sl.Add('');
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

{ ---------------------------------------------------------------- đọc qua SNMP }

function SwTarget(Sw: TSwitch; const DefCommunity: string; out Ip: TIPv4; out Comm: string; out Port: Word): Boolean;
var
  host: string;
begin
  Result := False;
  Sw.Err := '';
  Comm := IfThen(Sw.Community <> '', Sw.Community, DefCommunity);
  if Comm = '' then
  begin
    Sw.Err := _('Chưa nhập community SNMP (Cài đặt › Quét) – tNetKit không đoán community.');
    Exit;
  end;
  host := Sw.Ip;
  Port := 161;
  if Pos(':', host) > 0 then
  begin
    Port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), 161);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, Ip) and not ResolveHost(host, Ip) then
  begin
    Sw.Err := _('Không hiểu địa chỉ switch.');
    Exit;
  end;
  Result := True;
end;

{ đọc bộ đếm vào Sw.Ports (đã có IfIndex); tính tốc độ so với Prev (cùng IfIndex) }
function ReadCountersInto(Sw: TSwitch; Ip: TIPv4; const Comm: string; Port: Word; TimeoutMs: Integer;
  const Prev: TSwPorts; PrevAt: TDateTime): Boolean;
var
  v: TSnmpVars;
  k, q: Integer;
  dt: Double;
  hc: Boolean;

  function PortOfIf(IfIdx: Integer): Integer;
  var
    j: Integer;
  begin
    for j := 0 to High(Sw.Ports) do
      if Sw.Ports[j].IfIndex = IfIdx then
        Exit(j);
    Result := -1;
  end;

  procedure Take(const Root: string; Which: Integer);
  var
    j, kk: Integer;
  begin
    for j := 0 to High(v) do
    begin
      kk := PortOfIf(StrToIntDef(OidSuffix(v[j].Oid, Root), 0));
      if kk < 0 then
        Continue;
      case Which of
        0: Sw.Ports[kk].InOct := v[j].Int;
        1: Sw.Ports[kk].OutOct := v[j].Int;
        2: Sw.Ports[kk].InErr := v[j].Int;
      end;
    end;
  end;

begin
  for k := 0 to High(Sw.Ports) do
  begin
    Sw.Ports[k].InOct := -1;
    Sw.Ports[k].OutOct := -1;
    Sw.Ports[k].InErr := -1;
    Sw.Ports[k].InBps := -1;
    Sw.Ports[k].OutBps := -1;
  end;
  hc := SnmpWalk(Ip, Comm, OID_IFHCIN, TimeoutMs, v, 20000, Port) and (Length(v) > 0);
  if hc then
  begin
    Take(OID_IFHCIN, 0);
    if SnmpWalk(Ip, Comm, OID_IFHCOUT, TimeoutMs, v, 20000, Port) then
      Take(OID_IFHCOUT, 1);
  end
  else
  begin
    if SnmpWalk(Ip, Comm, OID_IFIN, TimeoutMs, v, 20000, Port) then
      Take(OID_IFIN, 0);
    if SnmpWalk(Ip, Comm, OID_IFOUT, TimeoutMs, v, 20000, Port) then
      Take(OID_IFOUT, 1);
  end;
  if SnmpWalk(Ip, Comm, OID_IFINERR, TimeoutMs, v, 20000, Port) then
    Take(OID_IFINERR, 2);
  Result := False;
  for k := 0 to High(Sw.Ports) do
    if Sw.Ports[k].InOct >= 0 then
      Result := True;
  dt := (Now - PrevAt) * 86400;
  Sw.CntAt := Now;
  if (PrevAt = 0) or (dt < 1) or (dt > 3600) then
    Exit;
  for k := 0 to High(Sw.Ports) do
    for q := 0 to High(Prev) do
      if (Prev[q].IfIndex = Sw.Ports[k].IfIndex) and (Prev[q].InOct >= 0) and (Sw.Ports[k].InOct >= Prev[q].InOct) and
        (Sw.Ports[k].OutOct >= Prev[q].OutOct) then   // bộ đếm quay vòng / đặt lại → bỏ lần này
      begin
        Sw.Ports[k].InBps := Round((Sw.Ports[k].InOct - Prev[q].InOct) * 8 / dt);
        Sw.Ports[k].OutBps := Round((Sw.Ports[k].OutOct - Prev[q].OutOct) * 8 / dt);
      end;
end;

function ReadSwitchCounters(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer): Boolean;
var
  ip: TIPv4;
  comm: string;
  port: Word;
  prev: TSwPorts;
begin
  Result := False;
  if not SwTarget(Sw, DefCommunity, ip, comm, port) then
    Exit;
  if Length(Sw.Ports) = 0 then
  begin
    Sw.Err := _('Đọc switch trước (danh sách cổng).');
    Exit;
  end;
  prev := Copy(Sw.Ports);
  Result := ReadCountersInto(Sw, ip, comm, port, TimeoutMs, prev, Sw.CntAt);
  if not Result then
    Sw.Err := _('Switch không trả lời bộ đếm lưu lượng (IF-MIB).');
end;

function ReadSwitch(Sw: TSwitch; const DefCommunity: string; TimeoutMs: Integer): Boolean;
var
  prev: TSwPorts;
  prevAt: TDateTime;
  ip: TIPv4;
  comm, sfx, nm, host: string;
  port: Word;
  v: TSnmpVars;
  i, k, idx, bp, lp, rc: Integer;
  info: TSnmpSystem;
  bpIf: array of Integer;          // bridge port → ifIndex
  p: TSwPort;
  sp: TStringArray;

  function PortOfIf(IfIdx: Integer): Integer;
  var
    j: Integer;
  begin
    for j := 0 to High(Sw.Ports) do
      if Sw.Ports[j].IfIndex = IfIdx then
        Exit(j);
    Result := -1;
  end;

  function PortOfBp(B: Integer): Integer;
  begin
    if (B > 0) and (B <= High(bpIf)) and (bpIf[B] > 0) then
      Result := PortOfIf(bpIf[B])
    else
      Result := PortOfIf(B);   // nhiều switch rẻ: số cổng bridge = ifIndex
  end;

  procedure AddMac(J: Integer; const M: string);
  var
    q: Integer;
  begin
    if (J < 0) or (M = '') then
      Exit;
    for q := 0 to High(Sw.Ports[J].Macs) do
      if Sw.Ports[J].Macs[q] = M then
        Exit;
    SetLength(Sw.Ports[J].Macs, Length(Sw.Ports[J].Macs) + 1);
    Sw.Ports[J].Macs[High(Sw.Ports[J].Macs)] := M;
  end;

begin
  Result := False;
  Sw.Err := '';
  comm := IfThen(Sw.Community <> '', Sw.Community, DefCommunity);
  if comm = '' then
  begin
    Sw.Err := _('Chưa nhập community SNMP (Cài đặt › Quét) – tNetKit không đoán community.');
    Exit;
  end;
  host := Sw.Ip;
  port := 161;
  if Pos(':', host) > 0 then   // "10.0.0.2:1161" – cổng SNMP khác (thử nghiệm, chuyển tiếp cổng)
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), 161);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) and not ResolveHost(host, ip) then
  begin
    Sw.Err := _('Không hiểu địa chỉ switch.');
    Exit;
  end;
  rc := SnmpProbeSystem(ip, comm, Max(TimeoutMs, 3000), info, port);
  if rc <> 1 then
  begin
    Sw.Err := SnmpProbeAdvice(rc);
    Exit;
  end;
  Sw.Name := info.Name;
  Sw.Descr := info.Descr;
  prev := Sw.Ports;
  prevAt := Sw.CntAt;
  Sw.Ports := nil;
  { cổng: chỉ loại Ethernet (6, 62, 69, 117) và nhóm cổng LAG (161) }
  if SnmpWalk(ip, comm, OID_IFTYPE, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
      if v[i].Int in [6, 62, 69, 117, 161] then
      begin
        p := Default(TSwPort);
        p.IfIndex := StrToIntDef(OidSuffix(v[i].Oid, OID_IFTYPE), 0);
        SetLength(Sw.Ports, Length(Sw.Ports) + 1);
        Sw.Ports[High(Sw.Ports)] := p;
      end;
  if SnmpWalk(ip, comm, OID_IFNAME, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      k := PortOfIf(StrToIntDef(OidSuffix(v[i].Oid, OID_IFNAME), 0));
      if k >= 0 then
        Sw.Ports[k].Name := SnmpText(v[i]);
    end;
  if SnmpWalk(ip, comm, OID_IFDESCR, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      k := PortOfIf(StrToIntDef(OidSuffix(v[i].Oid, OID_IFDESCR), 0));
      if (k >= 0) and (Sw.Ports[k].Name = '') then
        Sw.Ports[k].Name := SnmpText(v[i]);
    end;
  if SnmpWalk(ip, comm, OID_IFALIAS, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      k := PortOfIf(StrToIntDef(OidSuffix(v[i].Oid, OID_IFALIAS), 0));
      if k >= 0 then
        Sw.Ports[k].Alias := SnmpText(v[i]);
    end;
  if SnmpWalk(ip, comm, OID_IFOPER, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      k := PortOfIf(StrToIntDef(OidSuffix(v[i].Oid, OID_IFOPER), 0));
      if k >= 0 then
        Sw.Ports[k].Oper := v[i].Int;
    end;
  if SnmpWalk(ip, comm, OID_IFHSPEED, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      k := PortOfIf(StrToIntDef(OidSuffix(v[i].Oid, OID_IFHSPEED), 0));
      if k >= 0 then
        Sw.Ports[k].SpeedMbps := v[i].Int;
    end;
  for k := 0 to High(Sw.Ports) do
    if Sw.Ports[k].Name = '' then
      Sw.Ports[k].Name := Format(_('Cổng %d'), [Sw.Ports[k].IfIndex]);
  { bridge port → ifIndex }
  bpIf := nil;
  if SnmpWalk(ip, comm, OID_BASEPORT, TimeoutMs, v, 20000, port) then
    for i := 0 to High(v) do
    begin
      bp := StrToIntDef(OidSuffix(v[i].Oid, OID_BASEPORT), 0);
      if (bp > 0) and (bp < 100000) then
      begin
        if bp > High(bpIf) then
          SetLength(bpIf, bp + 1);
        bpIf[bp] := v[i].Int;
        k := PortOfIf(v[i].Int);
        if k >= 0 then
          Sw.Ports[k].BridgePort := bp;
      end;
    end;
  { bảng MAC: Q-BRIDGE (có VLAN) trước, không có thì BRIDGE-MIB }
  if not SnmpWalk(ip, comm, OID_QFDB_PORT, TimeoutMs, v, 20000, port) or (Length(v) = 0) then
    SnmpWalk(ip, comm, OID_FDB_PORT, TimeoutMs, v, 20000, port);
  Sw.IsRouter := (Length(v) = 0) and (Length(bpIf) = 0);
  if Sw.IsRouter then
  begin
    { router / tường lửa: không có bảng MAC theo cổng → bảng ARP (IP-MIB ipNetToMediaTable) cho biết MAC thấy trên cổng nào }
    if SnmpWalk(ip, comm, OID_ARP_MAC, TimeoutMs, v, 20000, port) then
      for i := 0 to High(v) do
      begin
        sp := OidSuffix(v[i].Oid, OID_ARP_MAC).Split(['.']);
        if Length(sp) < 5 then
          Continue;
        nm := '';
        if Length(v[i].Raw) = 6 then
          nm := Format('%.2X:%.2X:%.2X:%.2X:%.2X:%.2X', [Ord(v[i].Raw[1]), Ord(v[i].Raw[2]), Ord(v[i].Raw[3]),  {noi18n}
            Ord(v[i].Raw[4]), Ord(v[i].Raw[5]), Ord(v[i].Raw[6])]);
        if nm <> '' then
          AddMac(PortOfIf(StrToIntDef(sp[0], 0)), nm);
      end;
    v := nil;
  end;
  for i := 0 to High(v) do
  begin
    if v[i].Int <= 0 then
      Continue;   // 0 = MAC của chính switch / không rõ cổng
    sfx := OidSuffix(v[i].Oid, OID_QFDB_PORT);
    if sfx = '' then
      sfx := OidSuffix(v[i].Oid, OID_FDB_PORT);
    nm := MacFromOidTail(sfx);
    AddMac(PortOfBp(v[i].Int), nm);
  end;
  { LLDP: lldpRemSysName.<timeMark>.<localPortNum>.<index>; localPortNum ↔ ifIndex hoặc số cổng bridge (tuỳ hãng),
    lldpLocPortId thường là tên cổng → khớp theo tên trước }
  if SnmpWalk(ip, comm, OID_LLDP_REM_SYSNAME, TimeoutMs, v, 20000, port) then
  begin
    for i := 0 to High(v) do
    begin
      sp := OidSuffix(v[i].Oid, OID_LLDP_REM_SYSNAME).Split(['.']);
      if Length(sp) < 3 then
        Continue;
      lp := StrToIntDef(sp[1], 0);
      idx := PortOfBp(lp);
      if idx < 0 then
        idx := PortOfIf(lp);
      if idx >= 0 then
        Sw.Ports[idx].LldpName := SnmpText(v[i]);
    end;
    if SnmpWalk(ip, comm, OID_LLDP_REM_PORTDESC, TimeoutMs, v, 20000, port) and (Length(v) = 0) then
      SnmpWalk(ip, comm, OID_LLDP_REM_PORTID, TimeoutMs, v, 20000, port);
    for i := 0 to High(v) do
    begin
      sfx := OidSuffix(v[i].Oid, OID_LLDP_REM_PORTDESC);
      if sfx = '' then
        sfx := OidSuffix(v[i].Oid, OID_LLDP_REM_PORTID);
      sp := sfx.Split(['.']);
      if Length(sp) < 3 then
        Continue;
      lp := StrToIntDef(sp[1], 0);
      idx := PortOfBp(lp);
      if idx < 0 then
        idx := PortOfIf(lp);
      if (idx >= 0) and (Sw.Ports[idx].LldpName <> '') then
        Sw.Ports[idx].LldpPort := SnmpText(v[i]);
    end;
  end;
  ReadCountersInto(Sw, ip, comm, port, TimeoutMs, prev, prevAt);
  Sw.ReadAt := Now;
  Result := True;
end;

{ ---------------------------------------------------------------- sơ đồ }

function ApplyPortsToMap(Map: TNetMap; Book: TSwitchBook; MaxSwitches: Integer): Integer;
var
  i, k, m, j, li, done: Integer;
  sw: TSwitch;
  sn, dn, on, un: TMapNode;
  key, lbl: string;
  cnt: Integer;

  function NodeOfMac(const Mac: string): TMapNode;
  var
    q: Integer;
  begin
    for q := 0 to Map.Count - 1 do
      if NormMac(Map[q].Mac) = Mac then
        Exit(Map[q]);
    Result := nil;
  end;

  function SwNode(S: TSwitch): TMapNode;
  begin
    Result := Map.FindKey('sw:' + S.Ip);  {noi18n}
    if Result = nil then
      Result := Map.FindIp(S.Ip);
    if Result = nil then
      Result := Map.AddNode('switch', IfThen(S.Name <> '', S.Name, 'Switch'), -1, -1);  {noi18n}
    Result.Typ := 'switch';  {noi18n}
    Result.Key := 'sw:' + S.Ip;  {noi18n}
    Result.Ip := S.Ip;
    if (S.Name <> '') and ((Result.Lbl = '') or (Result.Lbl = 'Switch')) then  {noi18n}
      Result.Lbl := S.Name;
  end;

  { MAC này cắm trực tiếp vào cổng truy nhập của một switch đã đọc → thuộc về switch đó, không phải switch phía sau cổng nối lên }
  function OnAccessPort(const Mac: string): Boolean;
  var
    q, r, t: Integer;
  begin
    for q := 0 to Book.Count - 1 do
      if (Book[q].ReadAt > 0) and not Book[q].IsRouter then
        for r := 0 to High(Book[q].Ports) do
          if Book[q].Role(r) = prAccess then
            for t := 0 to High(Book[q].Ports[r].Macs) do
              if Book[q].Ports[r].Macs[t] = Mac then
                Exit(True);
    Result := False;
  end;

  function IsUpstream(N: TMapNode): Boolean;
  begin
    Result := (N.Typ = 'router') or (N.Typ = 'firewall') or (N.Typ = 'internet') or (N.Typ = 'subnet') or  {noi18n}
      (N.Typ = 'cloud') or (N.Typ = 'switch');  {noi18n}
  end;

  { gỡ dây tự tạo từ thiết bị tới mạng con / switch khác rồi nối vào Parent }
  procedure Hang(Parent, Child: TMapNode; const PortLbl: string);
  var
    q: Integer;
    o: TMapNode;
  begin
    for q := High(Map.Links) downto 0 do
      if (Map.Links[q].A = Child.Id) or (Map.Links[q].B = Child.Id) then
      begin
        if Map.Links[q].A = Child.Id then
          o := Map.Find(Map.Links[q].B)
        else
          o := Map.Find(Map.Links[q].A);
        if (o <> nil) and (o <> Parent) and ((o.Typ = 'subnet') or (o.Typ = 'switch')) then  {noi18n}
          Map.DeleteLink(q);
      end;
    if Map.LinkIndex(Parent.Id, Child.Id) < 0 then
      Map.AddLink(Parent.Id, Child.Id, 'lan');  {noi18n}
    q := Map.LinkIndex(Parent.Id, Child.Id);
    if q >= 0 then
    begin
      if PortLbl <> '' then
        Map.Links[q].Lbl := PortLbl;
      Inc(cnt);
    end;
  end;

  { cổng nối lên có router / switch đã quản lý phía sau → không phải switch không quản lý }
  function PortHasUpstream(const P: TSwPort): Boolean;
  var
    q: Integer;
    n: TMapNode;
  begin
    for q := 0 to High(P.Macs) do
    begin
      n := NodeOfMac(P.Macs[q]);
      if (n <> nil) and (n <> sn) and IsUpstream(n) then
        Exit(True);
    end;
    Result := False;
  end;

begin
  Result := 0;
  cnt := 0;
  done := 0;
  for i := 0 to Book.Count - 1 do
  begin
    sw := Book[i];
    if (sw.ReadAt = 0) or sw.IsRouter then
      Continue;   // router: MAC theo bảng ARP (lớp 3) – không phải dây cắm thật
    if (MaxSwitches > 0) and (done >= MaxSwitches) then
      Break;
    Inc(done);
    sn := SwNode(sw);
    for k := 0 to High(sw.Ports) do
    begin
      lbl := sw.Ports[k].Name;
      if sw.Role(k) = prAccess then
      begin
        for m := 0 to High(sw.Ports[k].Macs) do
        begin
          dn := NodeOfMac(sw.Ports[k].Macs[m]);
          if (dn = nil) or (dn = sn) then
            Continue;
          if IsUpstream(dn) and (dn.Typ <> 'switch') then  {noi18n}
          begin
            { cổng đi lên router: giữ router ở trên, chỉ ghi tên cổng lên dây router ↔ switch nếu có }
            li := Map.LinkIndex(sn.Id, dn.Id);
            if (li >= 0) and (Map.Links[li].Lbl = '') then
              Map.Links[li].Lbl := lbl;
            Continue;
          end;
          Hang(sn, dn, lbl);
        end;
        Continue;
      end;
      if sw.Role(k) <> prUplink then
        Continue;
      if sw.Ports[k].LldpName <> '' then
      begin
        for j := 0 to Book.Count - 1 do
          if (Book[j] <> sw) and SameText(Book[j].Name, sw.Ports[k].LldpName) and (Book[j].ReadAt > 0) then
          begin
            on := SwNode(Book[j]);
            if Map.LinkIndex(sn.Id, on.Id) < 0 then
              Map.AddLink(sn.Id, on.Id, 'lan');  {noi18n}
            li := Map.LinkIndex(sn.Id, on.Id);
            key := lbl + IfThen(sw.Ports[k].LldpPort <> '', ' – ' + sw.Ports[k].LldpPort);
            if (li >= 0) and (Map.Links[li].Lbl = '') then
            begin
              Map.Links[li].Lbl := key;
              Inc(Result);
            end;
          end;
        Continue;
      end;
      if PortHasUpstream(sw.Ports[k]) then
        Continue;   // cổng đi lên router / switch khác đã có trên sơ đồ
      { nhiều MAC sau một cổng, không có LLDP → switch không quản lý (hoặc chưa đọc SNMP) cắm ở cổng này }
      key := 'usw:' + sw.Ip + ':' + IntToStr(sw.Ports[k].IfIndex);  {noi18n}
      un := Map.FindKey(key);
      if un = nil then
      begin
        un := Map.AddNode('switch', Format(_('Switch · %s'), [IfThen(sw.Ports[k].Alias <> '', sw.Ports[k].Alias, lbl)]), -1, -1);  {noi18n}
        un.Key := key;
        un.Note := Format(_('Switch không quản lý (hoặc chưa đọc SNMP) cắm ở cổng %s của %s – tNetKit thấy %d MAC phía sau cổng này.'),
          [lbl, sw.Title, Length(sw.Ports[k].Macs)]);
      end;
      if Map.LinkIndex(sn.Id, un.Id) < 0 then
        Map.AddLink(sn.Id, un.Id, 'lan');  {noi18n}
      li := Map.LinkIndex(sn.Id, un.Id);
      if li >= 0 then
        Map.Links[li].Lbl := lbl;
      Inc(Result);
      for m := 0 to High(sw.Ports[k].Macs) do
      begin
        dn := NodeOfMac(sw.Ports[k].Macs[m]);
        if (dn = nil) or (dn = sn) or (dn = un) or IsUpstream(dn) or OnAccessPort(sw.Ports[k].Macs[m]) then
          Continue;
        Hang(un, dn, '');
      end;
    end;
  end;
  Inc(Result, cnt);
  if Result > 0 then
  begin
    Map.Modified := True;
    Map.AutoLayout(True);
  end;
end;

function SwitchesForMap(Book: TSwitchBook): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to Book.Count - 1 do
    if (Book[i].ReadAt > 0) and not Book[i].IsRouter then
      Inc(Result);
end;

{ ---------------------------------------------------------------- bản mẫu }

procedure DemoSwitches(Book: TSwitchBook);
var
  sw: TSwitch;
  n: Integer;

  procedure Port(const Macs: array of string; const Lldp: string = ''; const LPort: string = '';
    const Alias: string = '');
  var
    j: Integer;
    p: TSwPort;
  begin
    Inc(n);
    p := Default(TSwPort);
    p.IfIndex := n;
    p.BridgePort := n;
    p.Name := 'Gi1/0/' + IntToStr(n);  {noi18n}
    p.Alias := Alias;
    p.InOct := -1;
    p.OutOct := -1;
    p.InErr := -1;
    p.InBps := -1;
    p.OutBps := -1;
    if (Length(Macs) > 0) or (Lldp <> '') then
    begin
      p.Oper := 1;
      p.SpeedMbps := 1000;
      // lưu lượng minh hoạ: cổng nối lên nhiều nhất
      p.InBps := Int64((n * 37) mod 60 + 3) * 1000000 * IfThen(Lldp <> '', 6, 1) div 4;
      p.OutBps := Int64((n * 53) mod 40 + 1) * 1000000 * IfThen(Lldp <> '', 9, 1) div 4;
      p.InErr := IfThen(n = 5, 132, 0);
    end
    else
      p.Oper := 2;
    p.LldpName := Lldp;
    p.LldpPort := LPort;
    SetLength(p.Macs, Length(Macs));
    for j := 0 to High(Macs) do
      p.Macs[j] := Macs[j];
    SetLength(sw.Ports, Length(sw.Ports) + 1);
    sw.Ports[High(sw.Ports)] := p;
  end;

begin
  sw := Book.Add('192.168.1.3');  {noi18n}
  sw.Name := 'SW-TANG1';  {noi18n}
  sw.Descr := 'Managed Gigabit Switch 24-port';  {noi18n}
  sw.ReadAt := IncMinute(Now, -12);
  n := 0;
  Port(['E4:8D:8C:12:34:01'], '', '', 'Router');  {noi18n}
  Port(['00:11:32:AB:CD:02'], '', '', 'NAS');  {noi18n}
  Port(['00:15:5D:01:02:05']);  {noi18n}
  Port(['00:50:56:9A:10:10']);  {noi18n}
  Port(['30:05:5C:45:67:20'], '', '', 'P.Ke toan');  {noi18n}
  Port(['D8:BB:C1:AA:00:50']);  {noi18n}
  Port(['8C:EC:4B:AA:00:51']);  {noi18n}
  Port([]);
  Port(['B8:27:EB:00:00:60']);  {noi18n}
  while n < 23 do
    Port([]);
  Port(['BC:AD:28:11:22:31', '3C:EF:8C:11:22:32', 'F8:75:A4:AA:00:52', '24:0A:C4:12:00:88', 'DA:A1:19:3C:44:77'],  {noi18n}
    'SW-TANG2', 'Gi1/0/24');  {noi18n}
  sw := Book.Add('192.168.1.4');  {noi18n}
  sw.Name := 'SW-TANG2';  {noi18n}
  sw.Descr := 'Managed Gigabit Switch 24-port PoE';  {noi18n}
  sw.ReadAt := IncMinute(Now, -12);
  n := 0;
  Port(['BC:AD:28:11:22:31'], '', '', 'Camera cong');  {noi18n}
  Port(['3C:EF:8C:11:22:32']);  {noi18n}
  Port(['F8:75:A4:AA:00:52'], '', '', 'P.Giam doc');  {noi18n}
  Port(['24:0A:C4:12:00:88', 'DA:A1:19:3C:44:77'], '', '', 'AP tang 2');  {noi18n}
  while n < 23 do
    Port([]);
  Port(['E4:8D:8C:12:34:01', '00:11:32:AB:CD:02', '00:15:5D:01:02:05', '00:50:56:9A:10:10', 'D8:BB:C1:AA:00:50'],  {noi18n}
    'SW-TANG1', 'Gi1/0/24');  {noi18n}
end;

finalization
  FreeAndNil(SwBook);

end.
