(* tNetKit – cấu trúc mạng (lõi, không phụ thuộc LCL):
  · Nhận dạng TÌNH HUỐNG mạng theo chuẩn chung từ bằng chứng thu được lúc quét (bảng định tuyến của card, traceroute ra
    Internet & tới từng mạng, card VPN / card thứ hai) – không vá riêng từng trường hợp:
      một router · nhiều tầng router (NAT kép / router lõi / L3 switch) · CGNAT · VPN toàn phần / tách luồng · cổng VPN /
      router phụ nằm trong LAN · gateway của máy không phải router chính · máy nhiều card · nhiều mạng con / VLAN qua router ·
      VPN site-to-site (độ trễ nhảy) · hop ẩn (không trả lời traceroute) · chưa dò được đường.
  · THIẾT LẬP của người dùng (networks.json trong thư mục dữ liệu) – ưu tiên hơn tự nhận:
      từng mạng: CIDR, tên, loại (LAN / VLAN / mạng ở xa / khách / DMZ / máy chủ / quản trị / VPN site / VPN client / bỏ qua),
      router (cổng L3 của mạng), đi qua (cổng / router trung gian – VD cổng VPN site-to-site trong LAN);
      từng thiết bị (theo IP): vai trò router biên · modem nhà mạng · router · L3 switch · tường lửa · cổng VPN · không phải router.
  · TNetMap.MergeScan dùng EffectiveRoutes + NetPlan để vẽ sơ đồ; hộp "Cấu trúc mạng" (tnk_netplanview) xem & sửa;
    dòng lệnh --net-structure in báo cáo. *)
unit tnk_netplan;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net, tnk_scan;

const
  { chênh lệch độ trễ giữa 2 router nội bộ liền nhau từ mức này trở lên → coi là đi qua đường hầm VPN / WAN
    (router cùng toà nhà chênh dưới 1–2 ms; qua Internet sang chi nhánh thường ≥ 10 ms) }
  TOPO_VPN_JUMP_MS = 8;
  NET_KINDS: array[0..10] of string = ('auto', 'lan', 'vlan', 'remote', 'guest', 'dmz', 'server', 'mgmt', 'vpnsite',
    'vpnclient', 'ignore');   {noi18n}
  DEV_ROLES: array[0..7] of string = ('auto', 'edge', 'modem', 'router', 'l3switch', 'firewall', 'vpn', 'host');   {noi18n}

type
  { thiết lập một mạng (rỗng = tự nhận) }
  TNetDef = record
    Cidr, Name, Kind, Router, Via, Note: string;
  end;
  TNetDefs = array of TNetDef;
  TRoleDef = record
    Ip, Role: string;
  end;
  TRoleDefs = array of TRoleDef;

  TNetPlan = class
  public
    Nets: TNetDefs;
    Roles: TRoleDefs;
    procedure Clear;
    procedure Assign(Src: TNetPlan);
    function IsEmpty: Boolean;
    function NetIndex(const Cidr: string): Integer;
    { thiết lập của mạng chứa Ip (mạng hẹp nhất); -1 nếu không có }
    function NetFor(Ip: TIPv4): Integer;
    function RoleOf(const Ip: string): string;
    procedure SetRole(const Ip, Role: string);
    { thêm / thay; mọi trường rỗng & loại "auto" → bỏ thiết lập mạng đó }
    procedure SetNet(const D: TNetDef);
    procedure DelNet(const Cidr: string);
    { IP đầu tiên có vai trò R ('' nếu không có) }
    function RoleIp(const R: string): string;
    function ToJson: string;
    function FromJson(const Txt: string; out Err: string): Boolean;
    procedure Load;
    procedure Save;
  end;

  TSituation = (siSingle, siMultiTier, siCgNat, siVpnFull, siVpnSplit, siVpnLanGw, siSecondaryGw, siMultiHomed,
    siRoutedNets, siSiteVpn, siHiddenHops, siNoTrace, siManual);

  TTopoNet = record
    Cidr, Kind, Name, Router, Via, Evidence: string;
    Attached, Vpn, Manual, Scanned: Boolean;
    Conf: Integer;        // độ tin cậy 0–100 (thiết lập tay = 100)
    Devices: Integer;     // số thiết bị đang bật trong mạng
  end;
  TTopoNets = array of TTopoNet;
  TTopoFinding = record
    Sit: TSituation;
    Evidence: string;
  end;
  TTopoReport = record
    Nets: TTopoNets;
    Found: array of TTopoFinding;
    Gateway, Edge, Modem: string;   // IP
    Path: string;                   // đường ra Internet "192.168.1.1 (1 ms) → …"
  end;

function NetKindName(const K: string): string;
function NetKindIndex(const K: string): Integer;
function DevRoleName(const R: string): string;
function DevRoleIndex(const R: string): Integer;
{ ghi chú trên sơ đồ cho thiết bị có vai trò R }
function DevRoleNote(const R: string): string;
{ loại nút sơ đồ ứng với vai trò ('' = giữ nguyên) }
function DevRoleType(const R: string): string;
function SituationTitle(S: TSituation): string;
{ giải thích + cách thiết lập cho đúng }
function SituationAdvice(S: TSituation): string;
{ địa chỉ RFC 1918 (không gồm CGNAT 100.64/10, link-local) – router "của mình" }
function IsRfc1918(A: TIPv4): Boolean;
function IsCgNatIp(A: TIPv4): Boolean;

{ đường đi dùng để vẽ sơ đồ: bỏ mục Info và mạng "bỏ qua", thêm mạng người dùng tự khai báo mà lần quét không có
  (Attached khi máy này có IP trong mạng đó); nil khi không có gì → sơ đồ vẽ cách cũ }
function EffectiveRoutes(const Routes: TScanRoutes; const Devs: TDeviceArray; Plan: TNetPlan): TScanRoutes;
function AnalyzeTopology(const Routes: TScanRoutes; const Devs: TDeviceArray; Plan: TNetPlan): TTopoReport;
function TopoReportText(const R: TTopoReport): string;
function TopoReportJson(const R: TTopoReport): string;

function NetPlanFile: string;
{ thiết lập đang dùng (nạp từ networks.json lần đầu gọi) }
function NetPlan: TNetPlan;
procedure ReloadNetPlan;

implementation

uses
  Math, StrUtils, fpjson, jsonparser, tnk_sys, tnk_i18n;

var
  GPlan: TNetPlan = nil;

function IsRfc1918(A: TIPv4): Boolean;
begin
  Result := (A shr 24 = 10) or ((A and $FFF00000) = $AC100000) or ((A and $FFFF0000) = $C0A80000);
end;

function IsCgNatIp(A: TIPv4): Boolean;
begin
  Result := (A and $FFC00000) = $64400000;
end;

function NetKindIndex(const K: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(NET_KINDS) do
    if NET_KINDS[i] = K then
      Exit(i);
  Result := 0;
end;

function DevRoleIndex(const R: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(DEV_ROLES) do
    if DEV_ROLES[i] = R then
      Exit(i);
  Result := 0;
end;

function NetKindName(const K: string): string;
begin
  case K of
    'lan': Result := _('LAN (mạng nội bộ)');
    'vlan': Result := _('VLAN / mạng con cùng nơi');
    'remote': Result := _('Mạng ở xa (qua router / WAN)');
    'guest': Result := _('Mạng khách (cách ly)');
    'dmz': Result := _('DMZ (máy chủ mở ra Internet)');
    'server': Result := _('Mạng máy chủ');
    'mgmt': Result := _('Mạng quản trị thiết bị');
    'vpnsite': Result := _('Chi nhánh qua VPN site-to-site');
    'vpnclient': Result := _('Mạng qua VPN của máy này');
    'ignore': Result := _('Bỏ qua (không vẽ)');
  else
    Result := _('Tự nhận');
  end;
end;

function DevRoleName(const R: string): string;
begin
  case R of
    'edge': Result := _('Router biên (ra Internet, NAT)');
    'modem': Result := _('Modem / router nhà mạng');
    'router': Result := _('Router nội bộ');
    'l3switch': Result := _('Switch tầng 3 (định tuyến VLAN)');
    'firewall': Result := _('Tường lửa');
    'vpn': Result := _('Cổng VPN (site-to-site / truy cập từ xa)');
    'host': Result := _('Không phải router');
  else
    Result := _('Tự nhận');
  end;
end;

function DevRoleNote(const R: string): string;
begin
  case R of
    'edge': Result := _('Router biên – ra Internet (NAT) · bạn đã đặt');
    'modem': Result := _('Modem / router nhà mạng – trước router biên (NAT kép) · bạn đã đặt');
    'router': Result := _('Router nội bộ · bạn đã đặt');
    'l3switch': Result := _('Switch tầng 3 – định tuyến giữa các VLAN · bạn đã đặt');
    'firewall': Result := _('Tường lửa · bạn đã đặt');
    'vpn': Result := _('Cổng VPN – nối chi nhánh / người dùng từ xa · bạn đã đặt');
  else
    Result := '';
  end;
end;

function DevRoleType(const R: string): string;
begin
  case R of
    'edge', 'modem', 'router', 'vpn': Result := 'router';   {noi18n}
    'l3switch': Result := 'switch';   {noi18n}
    'firewall': Result := 'firewall';   {noi18n}
  else
    Result := '';
  end;
end;

function SituationTitle(S: TSituation): string;
begin
  case S of
    siSingle: Result := _('Một router – gateway của máy cũng là router ra Internet');
    siMultiTier: Result := _('Nhiều tầng router trước khi ra Internet (NAT kép hoặc router lõi / L3 switch)');
    siCgNat: Result := _('Nhà mạng dùng CGNAT (100.64.0.0/10) – IP WAN của router không phải IP công cộng');
    siVpnFull: Result := _('VPN toàn phần – mọi kết nối Internet của máy này đi qua đường hầm VPN');
    siVpnSplit: Result := _('VPN tách luồng – chỉ một số mạng đi qua VPN, Internet đi đường thường');
    siVpnLanGw: Result := _('Cổng VPN / router phụ nằm trong LAN (đường tĩnh tới mạng khác)');
    siSecondaryGw: Result := _('Gateway của một card không phải router chính của mạng');
    siMultiHomed: Result := _('Máy này nhiều card có gateway (LAN + Wi-Fi, hai đường Internet)');
    siRoutedNets: Result := _('Nhiều mạng con / VLAN – một số mạng đi qua router');
    siSiteVpn: Result := _('Mạng ở xa qua VPN / WAN (độ trễ tăng mạnh giữa hai router)');
    siHiddenHops: Result := _('Có router không trả lời traceroute (hop ẩn)');
    siNoTrace: Result := _('Chưa dò được đường đi – cấu trúc chỉ dựa vào gateway');
    siManual: Result := _('Đang áp dụng thiết lập cấu trúc mạng của bạn');
  end;
end;

function SituationAdvice(S: TSituation): string;
begin
  case S of
    siSingle: Result := _('Mô hình chuẩn của văn phòng nhỏ: Internet → router → switch / Wi-Fi → thiết bị. Không cần thiết lập thêm.');
    siMultiTier: Result := _('Nếu thiết bị đầu là modem nhà mạng: đặt vai trò Modem nhà mạng (NAT kép – nên bật bridge). Nếu là L3 switch / router lõi: đặt vai trò cho đúng.');
    siCgNat: Result := _('Không mở cổng / VPN vào từ ngoài được bằng IP WAN. Cần IP tĩnh từ nhà mạng hoặc VPN đi ra (máy chủ trung gian).');
    siVpnFull: Result := _('Router thấy được qua traceroute là của mạng bên kia VPN. Ngắt VPN rồi quét lại nếu muốn vẽ mạng tại chỗ.');
    siVpnSplit: Result := _('Mạng sau VPN được vẽ nối từ Internet bằng dây VPN. Đặt loại "Mạng qua VPN của máy này" nếu tự nhận sai.');
    siVpnLanGw: Result := _('Thiết bị này chuyển tiếp sang mạng khác (thường là router VPN site-to-site). Đặt vai trò Cổng VPN và khai báo mạng bên kia với "Đi qua" = IP này.');
    siSecondaryGw: Result := _('Router chính lấy theo đường ra Internet. Nếu sai, khai báo Router cho mạng đó hoặc đặt vai trò Router biên.');
    siMultiHomed: Result := _('Windows chọn đường theo metric – card có metric nhỏ hơn được dùng ra Internet. Quét từng mạng để thấy đủ.');
    siRoutedNets: Result := _('Mỗi mạng ở xa là một nút mạng con nối sau router dò được. Đặt loại VLAN (cùng nơi) hoặc Mạng ở xa (chi nhánh) cho đúng.');
    siSiteVpn: Result := _('Dây giữa hai router vẽ là VPN / WAN. Nếu là đường cùng toà nhà chậm, đặt loại VLAN cho mạng đó.');
    siHiddenHops: Result := _('Router / tường lửa chặn ICMP nên không hiện trên đường đi. Khai báo Router / Đi qua cho mạng đó để vẽ đúng.');
    siNoTrace: Result := _('Bật "Dò đường" ở Cài đặt › Quét rồi quét lại; nếu mạng chặn traceroute thì khai báo mạng & vai trò thiết bị tại đây.');
    siManual: Result := _('Thiết lập của bạn ưu tiên hơn tự nhận. Bỏ thiết lập để quay về tự nhận.');
  end;
end;

{ ---------- TNetPlan ---------- }

procedure TNetPlan.Clear;
begin
  Nets := nil;
  Roles := nil;
end;

procedure TNetPlan.Assign(Src: TNetPlan);
begin
  Nets := Copy(Src.Nets);
  Roles := Copy(Src.Roles);
end;

function TNetPlan.IsEmpty: Boolean;
begin
  Result := (Length(Nets) = 0) and (Length(Roles) = 0);
end;

function TNetPlan.NetIndex(const Cidr: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Nets) do
    if SameText(Nets[i].Cidr, Trim(Cidr)) then
      Exit(i);
  Result := -1;
end;

function TNetPlan.NetFor(Ip: TIPv4): Integer;
var
  i: Integer;
  n: TTargetNets;
  best: Int64;
begin
  Result := -1;
  best := High(Int64);
  for i := 0 to High(Nets) do
  begin
    n := TargetNets(Nets[i].Cidr);
    if (Length(n) > 0) and (Ip >= n[0].Lo) and (Ip <= n[0].Hi) and (Int64(n[0].Hi) - n[0].Lo < best) then
    begin
      best := Int64(n[0].Hi) - n[0].Lo;
      Result := i;
    end;
  end;
end;

function TNetPlan.RoleOf(const Ip: string): string;
var
  i: Integer;
begin
  Result := '';
  if Ip = '' then
    Exit;
  for i := 0 to High(Roles) do
    if Roles[i].Ip = Ip then
      Exit(Roles[i].Role);
end;

procedure TNetPlan.SetRole(const Ip, Role: string);
var
  i, k: Integer;
begin
  k := -1;
  for i := 0 to High(Roles) do
    if Roles[i].Ip = Ip then
      k := i;
  if (Role = '') or (Role = 'auto') then   {noi18n}
  begin
    if k >= 0 then
    begin
      for i := k to High(Roles) - 1 do
        Roles[i] := Roles[i + 1];
      SetLength(Roles, Length(Roles) - 1);
    end;
    Exit;
  end;
  { chỉ một router biên / một modem nhà mạng }
  if (Role = 'edge') or (Role = 'modem') then   {noi18n}
    for i := High(Roles) downto 0 do
      if (Roles[i].Role = Role) and (Roles[i].Ip <> Ip) then
      begin
        SetRole(Roles[i].Ip, '');
        if (k > i) then
          Dec(k);
      end;
  if k < 0 then
  begin
    SetLength(Roles, Length(Roles) + 1);
    k := High(Roles);
    Roles[k].Ip := Ip;
  end;
  Roles[k].Role := Role;
end;

procedure TNetPlan.SetNet(const D: TNetDef);
var
  k: Integer;
begin
  k := NetIndex(D.Cidr);
  if (D.Name = '') and ((D.Kind = '') or (D.Kind = 'auto')) and (D.Router = '') and (D.Via = '') and   {noi18n}
    (D.Note = '') then
  begin
    DelNet(D.Cidr);
    Exit;
  end;
  if k < 0 then
  begin
    SetLength(Nets, Length(Nets) + 1);
    k := High(Nets);
  end;
  Nets[k] := D;
  Nets[k].Cidr := Trim(D.Cidr);
end;

procedure TNetPlan.DelNet(const Cidr: string);
var
  i, k: Integer;
begin
  k := NetIndex(Cidr);
  if k < 0 then
    Exit;
  for i := k to High(Nets) - 1 do
    Nets[i] := Nets[i + 1];
  SetLength(Nets, Length(Nets) - 1);
end;

function TNetPlan.RoleIp(const R: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Roles) do
    if Roles[i].Role = R then
      Exit(Roles[i].Ip);
end;

function TNetPlan.ToJson: string;
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('app', 'tNetKit');   {noi18n}
    o.Add('kind', 'networks');   {noi18n}
    o.Add('v', 1);
    a := TJSONArray.Create;
    for i := 0 to High(Nets) do
    begin
      e := TJSONObject.Create;
      e.Add('cidr', Nets[i].Cidr);
      if Nets[i].Name <> '' then
        e.Add('name', Nets[i].Name);
      if (Nets[i].Kind <> '') and (Nets[i].Kind <> 'auto') then   {noi18n}
        e.Add('kind', Nets[i].Kind);
      if Nets[i].Router <> '' then
        e.Add('router', Nets[i].Router);
      if Nets[i].Via <> '' then
        e.Add('via', Nets[i].Via);
      if Nets[i].Note <> '' then
        e.Add('note', Nets[i].Note);
      a.Add(e);
    end;
    o.Add('nets', a);
    a := TJSONArray.Create;
    for i := 0 to High(Roles) do
    begin
      e := TJSONObject.Create;
      e.Add('ip', Roles[i].Ip);
      e.Add('role', Roles[i].Role);
      a.Add(e);
    end;
    o.Add('roles', a);
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

function TNetPlan.FromJson(const Txt: string; out Err: string): Boolean;
var
  dt: TJSONData;
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
  d: TNetDef;
  ip: TIPv4;
begin
  Result := False;
  Err := '';
  Clear;
  try
    dt := GetJSON(Txt);
  except
    on E2: Exception do
    begin
      Err := E2.Message;
      Exit;
    end;
  end;
  try
    if not (dt is TJSONObject) then
    begin
      Err := 'not an object';   {noi18n}
      Exit;
    end;
    o := TJSONObject(dt);
    if o.Find('nets') is TJSONArray then
    begin
      a := TJSONArray(o.Find('nets'));
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          e := TJSONObject(a[i]);
          d := Default(TNetDef);
          d.Cidr := Trim(e.Get('cidr', ''));
          if Length(TargetNets(d.Cidr)) = 0 then
            Continue;
          d.Name := Copy(e.Get('name', ''), 1, 80);
          d.Kind := NET_KINDS[NetKindIndex(e.Get('kind', 'auto'))];   {noi18n}
          d.Router := Trim(e.Get('router', ''));
          if not StrToIp(d.Router, ip) then
            d.Router := '';
          d.Via := Trim(e.Get('via', ''));
          if not StrToIp(d.Via, ip) then
            d.Via := '';
          d.Note := Copy(e.Get('note', ''), 1, 500);
          SetNet(d);
        end;
    end;
    if o.Find('roles') is TJSONArray then
    begin
      a := TJSONArray(o.Find('roles'));
      for i := 0 to a.Count - 1 do
        if (a[i] is TJSONObject) and StrToIp(TJSONObject(a[i]).Get('ip', ''), ip) then
          SetRole(IpToStr(ip), DEV_ROLES[DevRoleIndex(TJSONObject(a[i]).Get('role', ''))]);
    end;
    Result := True;
  finally
    dt.Free;
  end;
end;

function NetPlanFile: string;
begin
  Result := DataDir + 'networks.json';   {noi18n}
end;

procedure TNetPlan.Load;
var
  sl: TStringList;
  err: string;
begin
  Clear;
  if not FileExists(NetPlanFile) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(NetPlanFile);
      FromJson(sl.Text, err);
    except
      Clear;
    end;
  finally
    sl.Free;
  end;
end;

procedure TNetPlan.Save;
var
  sl: TStringList;
begin
  ForceDirectories(ExtractFileDir(NetPlanFile));
  if IsEmpty then
  begin
    if FileExists(NetPlanFile) then
      DeleteFile(NetPlanFile);
    Exit;
  end;
  sl := TStringList.Create;
  try
    sl.Text := ToJson;
    sl.SaveToFile(NetPlanFile);
  finally
    sl.Free;
  end;
end;

function NetPlan: TNetPlan;
begin
  if GPlan = nil then
  begin
    GPlan := TNetPlan.Create;
    GPlan.Load;
  end;
  Result := GPlan;
end;

procedure ReloadNetPlan;
begin
  NetPlan.Load;
end;

{ ---------- phân tích ---------- }

function InNet(Ip: TIPv4; const Cidr: string): Boolean;
var
  n: TTargetNets;
begin
  n := TargetNets(Cidr);
  Result := (Length(n) > 0) and (Ip >= n[0].Lo) and (Ip <= n[0].Hi);
end;

function SelfIn(const Devs: TDeviceArray; const Cidr: string): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and Devs[i].IsSelf and InNet(Devs[i].Ip, Cidr) then
      Exit(True);
end;

function EffectiveRoutes(const Routes: TScanRoutes; const Devs: TDeviceArray; Plan: TNetPlan): TScanRoutes;
var
  i, k, n: Integer;
  found: Boolean;
  r: TScanRoute;
  ip: TIPv4;
begin
  Result := nil;
  n := 0;
  for i := 0 to High(Routes) do
  begin
    if Routes[i].Info then
      Continue;
    if (Plan <> nil) and (Routes[i].Dest <> 'internet') then   {noi18n}
    begin
      k := Plan.NetIndex(Routes[i].Dest);
      if (k >= 0) and (Plan.Nets[k].Kind = 'ignore') then   {noi18n}
        Continue;
    end;
    SetLength(Result, n + 1);
    Result[n] := Routes[i];
    Inc(n);
  end;
  if Plan = nil then
    Exit;
  for k := 0 to High(Plan.Nets) do
  begin
    if Plan.Nets[k].Kind = 'ignore' then   {noi18n}
      Continue;
    found := False;
    for i := 0 to High(Result) do
      if SameText(Result[i].Dest, Plan.Nets[k].Cidr) then
        found := True;
    if found then
      Continue;
    r := Default(TScanRoute);
    r.Dest := Plan.Nets[k].Cidr;
    r.Attached := SelfIn(Devs, r.Dest) or (Plan.Nets[k].Kind = 'vpnclient');   {noi18n}
    r.Vpn := Plan.Nets[k].Kind = 'vpnclient';   {noi18n}
    if StrToIp(Plan.Nets[k].Router, ip) then
      r.Gw := ip;
    SetLength(Result, n + 1);
    Result[n] := r;
    Inc(n);
  end;
end;

function HopText(const H: TRouteHops): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(H) do
  begin
    if Result <> '' then
      Result := Result + ' → ';
    if H[i].Ip = 0 then
      Result := Result + '*'
    else if H[i].Ms >= 0 then
      Result := Result + Format('%s (%d ms)', [IpToStr(H[i].Ip), H[i].Ms])   {noi18n}
    else
      Result := Result + IpToStr(H[i].Ip);
  end;
end;

function AnalyzeTopology(const Routes: TScanRoutes; const Devs: TDeviceArray; Plan: TNetPlan): TTopoReport;
var
  i, k, h, gwCnt, firstIn, prevMs, jumpAt: Integer;
  inet: TRouteHops;
  inetIdx: Integer;
  att: TTargetNets;
  rtr: array of TIPv4 = nil;
  priv: array of TIPv4;
  tn: TTopoNet;
  nets: TTargetNets;
  hid, anyRemote, anyTunnel: Boolean;
  ip: TIPv4;
  tun: string;

  procedure AddF(S: TSituation; const Ev: string);
  var
    j: Integer;
  begin
    for j := 0 to High(Result.Found) do
      if Result.Found[j].Sit = S then
      begin
        if (Ev <> '') and (Pos(Ev, Result.Found[j].Evidence) = 0) then
          Result.Found[j].Evidence := Result.Found[j].Evidence + '; ' + Ev;
        Exit;
      end;
    SetLength(Result.Found, Length(Result.Found) + 1);
    Result.Found[High(Result.Found)].Sit := S;
    Result.Found[High(Result.Found)].Evidence := Ev;
  end;

  function AttIdx(A: TIPv4): Integer;
  var
    j: Integer;
  begin
    for j := 0 to High(att) do
      if (A >= att[j].Lo) and (A <= att[j].Hi) then
        Exit(j);
    Result := -1;
  end;

  function CountDevs(const Cidr: string): Integer;
  var
    j: Integer;
  begin
    Result := 0;
    for j := 0 to High(Devs) do
      if (Devs[j] <> nil) and Devs[j].Alive and InNet(Devs[j].Ip, Cidr) then
        Inc(Result);
  end;

  procedure AddNet(const T: TTopoNet);
  begin
    SetLength(Result.Nets, Length(Result.Nets) + 1);
    Result.Nets[High(Result.Nets)] := T;
  end;

begin
  Result := Default(TTopoReport);
  inet := nil;
  inetIdx := -1;
  att := nil;
  hid := False;
  anyRemote := False;
  anyTunnel := False;
  tun := '';
  for i := 0 to High(Routes) do
    if Routes[i].Dest = 'internet' then   {noi18n}
    begin
      inet := Routes[i].Hops;
      inetIdx := i;
    end
    else if Routes[i].Attached and not Routes[i].Info then
    begin
      nets := TargetNets(Routes[i].Dest);
      if Length(nets) > 0 then
      begin
        SetLength(att, Length(att) + 1);
        att[High(att)] := nets[0];
      end;
    end;
  { router chính của từng mạng gắn trực tiếp: hop cuối còn trong mạng đó trên đường ra Internet }
  SetLength(rtr, Length(att));
  for k := 0 to High(att) do
  begin
    rtr[k] := 0;
    for h := 0 to High(inet) do
      if (inet[h].Ip >= att[k].Lo) and (inet[h].Ip <= att[k].Hi) then
        rtr[k] := inet[h].Ip;
  end;
  { ---- đường ra Internet ---- }
  Result.Path := HopText(inet);
  priv := nil;
  for h := 0 to High(inet) do
  begin
    if inet[h].Ip = 0 then
    begin
      hid := True;
      Continue;
    end;
    if (Result.Gateway = '') and (h = 0) then
      Result.Gateway := IpToStr(inet[h].Ip);
    if IsCgNatIp(inet[h].Ip) then
      AddF(siCgNat, IpToStr(inet[h].Ip));
    if IsRfc1918(inet[h].Ip) then
    begin
      { hop liền trước cùng một mạng LAN của máy → hop đó chỉ là gateway phụ, không phải một tầng router }
      if (Length(priv) > 0) and (AttIdx(inet[h].Ip) >= 0) and (AttIdx(inet[h].Ip) = AttIdx(priv[High(priv)])) then
        priv[High(priv)] := inet[h].Ip
      else
      begin
        SetLength(priv, Length(priv) + 1);
        priv[High(priv)] := inet[h].Ip;
      end;
    end;
  end;
  if Length(priv) > 0 then
    Result.Edge := IpToStr(priv[High(priv)]);
  if Length(priv) >= 2 then
    AddF(siMultiTier, Result.Path)
  else if Length(priv) = 1 then
    AddF(siSingle, Result.Path);
  if (inetIdx >= 0) and Routes[inetIdx].Vpn then
    AddF(siVpnFull, Format(_('hop đầu %s là cổng của card VPN'), [Result.Gateway]));
  { ---- từng mạng ---- }
  gwCnt := 0;
  for i := 0 to High(Routes) do
  begin
    if Routes[i].Dest = 'internet' then   {noi18n}
      Continue;
    for h := 0 to High(Routes[i].Hops) do
      if Routes[i].Hops[h].Ip = 0 then
        hid := True;
    if Routes[i].Vpn then
    begin
      anyTunnel := True;
      tun := tun + IfThen(tun <> '', ', ') + Routes[i].Dest;
    end;
    if Routes[i].Attached and not Routes[i].Vpn and (Routes[i].Gw <> 0) then
      Inc(gwCnt);
    if Routes[i].Info then
      Continue;
    tn := Default(TTopoNet);
    tn.Cidr := Routes[i].Dest;
    tn.Attached := Routes[i].Attached;
    tn.Vpn := Routes[i].Vpn;
    tn.Scanned := True;
    tn.Devices := CountDevs(tn.Cidr);
    if Routes[i].Attached then
    begin
      tn.Kind := IfThen(Routes[i].Vpn, 'vpnclient', 'lan');   {noi18n}
      nets := TargetNets(tn.Cidr);
      k := -1;
      if Length(nets) > 0 then
        k := AttIdx(nets[0].Lo);
      if (k >= 0) and (rtr[k] <> 0) then
      begin
        tn.Router := IpToStr(rtr[k]);
        tn.Conf := 90;
        tn.Evidence := _('router = hop cuối trong mạng này trên đường ra Internet');
        if (Routes[i].Gw <> 0) and (Routes[i].Gw <> rtr[k]) then
        begin
          tn.Evidence := tn.Evidence + Format(_('; gateway của card là %s'), [IpToStr(Routes[i].Gw)]);
          if Routes[i].Vpn then
            AddF(siVpnLanGw, Format(_('%s (gateway card VPN, cùng dải %s)'), [IpToStr(Routes[i].Gw), tn.Cidr]))
          else
            AddF(siSecondaryGw, Format(_('%s: gateway card %s, router ra Internet %s'),
              [tn.Cidr, IpToStr(Routes[i].Gw), tn.Router]));
        end;
      end
      else if Routes[i].Gw <> 0 then
      begin
        tn.Router := IpToStr(Routes[i].Gw);
        tn.Conf := IfThen(Length(inet) > 0, 70, 50);
        tn.Evidence := _('router = gateway của card mạng (bảng định tuyến)');
      end
      else
      begin
        tn.Conf := 40;
        tn.Evidence := _('mạng gắn trực tiếp, card không có gateway');
      end;
    end
    else
    begin
      anyRemote := True;
      tn.Kind := 'remote';   {noi18n}
      if Routes[i].Gw <> 0 then
        tn.Router := IpToStr(Routes[i].Gw);
      tn.Conf := IfThen(Length(Routes[i].Hops) > 0, 80, 40);
      tn.Evidence := Format(_('dò đường: %s'), [HopText(Routes[i].Hops)]);
      { hop nằm trong LAN của máy mà không phải router chính của LAN đó → cổng / router phụ trong LAN }
      firstIn := -1;
      for h := 0 to High(Routes[i].Hops) do
      begin
        ip := Routes[i].Hops[h].Ip;
        k := AttIdx(ip);
        if (ip <> 0) and (k >= 0) and (rtr[k] <> 0) and (ip <> rtr[k]) and (ip <> Routes[i].Gw) then
          firstIn := h;
      end;
      if firstIn >= 0 then
      begin
        tn.Via := IpToStr(Routes[i].Hops[firstIn].Ip);
        AddF(siVpnLanGw, tn.Via + ' → ' + tn.Cidr);   {noi18n}
      end;
      { độ trễ nhảy → VPN / WAN }
      prevMs := -1;
      jumpAt := -1;
      for h := 0 to High(Routes[i].Hops) do
        if (Routes[i].Hops[h].Ip <> 0) and (Routes[i].Hops[h].Ms >= 0) then
        begin
          if (prevMs >= 0) and (Routes[i].Hops[h].Ms - prevMs >= TOPO_VPN_JUMP_MS) and (jumpAt < 0) then
            jumpAt := h;
          prevMs := Routes[i].Hops[h].Ms;
        end;
      if jumpAt > 0 then
      begin
        tn.Kind := 'vpnsite';   {noi18n}
        ip := 0;
        for h := jumpAt - 1 downto 0 do
          if Routes[i].Hops[h].Ip <> 0 then
          begin
            ip := Routes[i].Hops[h].Ip;
            Break;
          end;
        { cổng trước đoạn VPN là "Đi qua" khi nó không phải router chính của LAN (đã là gốc của nhánh) }
        if (tn.Via = '') and (ip <> 0) and (IpToStr(ip) <> Result.Gateway) and (IpToStr(ip) <> Result.Edge) then
          tn.Via := IpToStr(ip);
        AddF(siSiteVpn, Format(_('%s: +%d ms sau %s'), [tn.Cidr,
          Routes[i].Hops[jumpAt].Ms - Routes[i].Hops[jumpAt - 1].Ms, IpToStr(ip)]));
      end;
      if Routes[i].Vpn then
        tn.Kind := 'vpnclient';   {noi18n}
    end;
    AddNet(tn);
  end;
  if anyRemote then
    AddF(siRoutedNets, '');
  if gwCnt >= 2 then
    AddF(siMultiHomed, Format(_('%d card có gateway'), [gwCnt]));
  if anyTunnel and not ((inetIdx >= 0) and Routes[inetIdx].Vpn) then
    AddF(siVpnSplit, Format(_('card VPN: %s'), [tun]));
  if hid then
    AddF(siHiddenHops, '');
  if Length(inet) = 0 then
  begin
    Result.Path := '';
    AddF(siNoTrace, '');
  end;
  { ---- thiết lập của người dùng ---- }
  if (Plan <> nil) and not Plan.IsEmpty then
  begin
    AddF(siManual, Format(_('%d mạng, %d thiết bị'), [Length(Plan.Nets), Length(Plan.Roles)]));
    if Plan.RoleIp('edge') <> '' then   {noi18n}
      Result.Edge := Plan.RoleIp('edge');   {noi18n}
    if Plan.RoleIp('modem') <> '' then   {noi18n}
      Result.Modem := Plan.RoleIp('modem')   {noi18n}
    else if Plan.RoleIp('edge') <> '' then   {noi18n}
      Result.Modem := '';
    for k := 0 to High(Plan.Nets) do
    begin
      i := -1;
      for h := 0 to High(Result.Nets) do
        if SameText(Result.Nets[h].Cidr, Plan.Nets[k].Cidr) then
          i := h;
      if i < 0 then
      begin
        tn := Default(TTopoNet);
        tn.Cidr := Plan.Nets[k].Cidr;
        tn.Attached := SelfIn(Devs, tn.Cidr);
        tn.Kind := 'lan';   {noi18n}
        tn.Devices := CountDevs(tn.Cidr);
        tn.Evidence := _('bạn tự khai báo');
        AddNet(tn);
        i := High(Result.Nets);
      end;
      Result.Nets[i].Manual := True;
      Result.Nets[i].Conf := 100;
      Result.Nets[i].Name := Plan.Nets[k].Name;
      if (Plan.Nets[k].Kind <> '') and (Plan.Nets[k].Kind <> 'auto') then   {noi18n}
        Result.Nets[i].Kind := Plan.Nets[k].Kind;
      if Plan.Nets[k].Router <> '' then
        Result.Nets[i].Router := Plan.Nets[k].Router;
      if Plan.Nets[k].Via <> '' then
        Result.Nets[i].Via := Plan.Nets[k].Via;
    end;
  end;
  if Result.Modem = Result.Edge then
    Result.Modem := '';
end;

function TopoReportText(const R: TTopoReport): string;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('CẤU TRÚC MẠNG'));
    if R.Path <> '' then
      sl.Add(Format(_('Đường ra Internet: %s'), [R.Path]));
    if R.Gateway <> '' then
      sl.Add(Format(_('Gateway của máy này: %s'), [R.Gateway]));
    if R.Edge <> '' then
      sl.Add(Format(_('Router biên (NAT): %s'), [R.Edge]));
    if R.Modem <> '' then
      sl.Add(Format(_('Modem / router phía trước: %s'), [R.Modem]));
    sl.Add('');
    sl.Add(_('Tình huống nhận ra:'));
    for i := 0 to High(R.Found) do
    begin
      sl.Add('  · ' + SituationTitle(R.Found[i].Sit));   {noi18n}
      if R.Found[i].Evidence <> '' then
        sl.Add('      ' + Format(_('Bằng chứng: %s'), [R.Found[i].Evidence]));   {noi18n}
      sl.Add('      ' + SituationAdvice(R.Found[i].Sit));   {noi18n}
    end;
    sl.Add('');
    sl.Add(_('Các mạng:'));
    for i := 0 to High(R.Nets) do
    begin
      sl.Add(Format('  %-18s %s%s', [R.Nets[i].Cidr, NetKindName(R.Nets[i].Kind),   {noi18n}
        IfThen(R.Nets[i].Name <> '', ' · ' + R.Nets[i].Name)]));
      sl.Add('      ' + Format(_('Router: %s · Đi qua: %s · Thiết bị: %d · Tin cậy: %d%%%s'),   {noi18n}
        [IfThen(R.Nets[i].Router <> '', R.Nets[i].Router, '–'), IfThen(R.Nets[i].Via <> '', R.Nets[i].Via, '–'),
        R.Nets[i].Devices, R.Nets[i].Conf, IfThen(R.Nets[i].Manual, ' · ' + _('bạn đã đặt'))]));
      if (R.Nets[i].Evidence <> '') and not R.Nets[i].Manual then
        sl.Add('      ' + R.Nets[i].Evidence);   {noi18n}
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

const
  SIT_KEYS: array[TSituation] of string = ('single', 'multi-tier', 'cgnat', 'vpn-full', 'vpn-split', 'vpn-lan-gw',
    'secondary-gw', 'multi-homed', 'routed-nets', 'site-vpn', 'hidden-hops', 'no-trace', 'manual');   {noi18n}

function TopoReportJson(const R: TTopoReport): string;
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('gateway', R.Gateway);
    o.Add('edge', R.Edge);
    o.Add('modem', R.Modem);
    o.Add('path', R.Path);
    a := TJSONArray.Create;
    for i := 0 to High(R.Found) do
    begin
      e := TJSONObject.Create;
      e.Add('id', SIT_KEYS[R.Found[i].Sit]);
      e.Add('title', SituationTitle(R.Found[i].Sit));
      e.Add('evidence', R.Found[i].Evidence);
      e.Add('advice', SituationAdvice(R.Found[i].Sit));
      a.Add(e);
    end;
    o.Add('situations', a);
    a := TJSONArray.Create;
    for i := 0 to High(R.Nets) do
    begin
      e := TJSONObject.Create;
      e.Add('cidr', R.Nets[i].Cidr);
      e.Add('kind', R.Nets[i].Kind);
      e.Add('name', R.Nets[i].Name);
      e.Add('router', R.Nets[i].Router);
      e.Add('via', R.Nets[i].Via);
      e.Add('attached', R.Nets[i].Attached);
      e.Add('devices', R.Nets[i].Devices);
      e.Add('confidence', R.Nets[i].Conf);
      e.Add('manual', R.Nets[i].Manual);
      e.Add('evidence', R.Nets[i].Evidence);
      a.Add(e);
    end;
    o.Add('nets', a);
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

finalization
  FreeAndNil(GPlan);
end.
