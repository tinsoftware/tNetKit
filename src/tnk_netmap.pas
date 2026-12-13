(* tNetKit – sơ đồ mạng vẽ được (lõi, không phụ thuộc LCL):
  · TNetMap: các nút (thiết bị) + dây nối, lưu trong <dữ liệu>/maps/ (nhiều sơ đồ – tnk_maplib).
  · Định dạng JSON chung với bản web tnetkit.tinsoftware.net (nhập / xuất qua lại được):
      {"app":"tNetKit","kind":"netmap","v":1,"title":"…","nodes":[{"id","type","label","ip","mac","vendor","note","x","y"}],
       "links":[{"a","b","kind":"lan|wifi|wan|vpn","label"}]}
    app máy tính ghi thêm "key" (khoá kho thiết bị) để nhận lại thiết bị khi cập nhật từ lần quét – bản web bỏ qua.
  · MergeScan: thêm / cập nhật nút từ một lần quét, giữ vị trí & dây người dùng đã vẽ. Có đường đi đã dò (TScanRoute)
    thì vẽ theo tầng mạng (L3) chuẩn: Internet → router biên (NAT) → router / cổng VPN trên đường đi → mạng con
    (nút "subnet", nhãn CIDR) → thiết bị; dây qua đường hầm (card VPN, độ trễ nhảy ≥ VPN_JUMP_MS) là "vpn".
    Không có đường đi (lần quét cũ) thì như trước: Internet → gateway → thiết bị.
  · AutoLayout: xếp dạng cây từ Internet / router xuống. SvgOf: ảnh SVG độc lập (xuất, in). *)
unit tnk_netmap;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, tnk_scan;

const
  NODE_TYPES: array[0..16] of string = ('internet', 'router', 'switch', 'ap', 'firewall', 'server', 'pc', 'printer',
    'camera', 'nas', 'phone', 'iot', 'network', 'vm', 'cloud', 'subnet', 'unknown');   {noi18n}
  { chênh lệch độ trễ giữa 2 router nội bộ liền nhau từ mức này trở lên → coi là đi qua đường hầm VPN / WAN
    (router cùng toà nhà chênh dưới 1–2 ms; qua Internet sang chi nhánh thường ≥ 10 ms) }
  VPN_JUMP_MS = 8;   // = TOPO_VPN_JUMP_MS (tnk_netplan)
  LINK_KINDS: array[0..3] of string = ('lan', 'wifi', 'wan', 'vpn');        {noi18n}
  NODE_W = 150;      // kích thước nút (px logic) – tâm ở (X, Y)
  NODE_H = 56;

type
  TMapNode = class
  public
    Id, Typ, Lbl, Ip, Mac, Vendor, Note, Key: string;
    X, Y: Double;
    { trạng thái theo lần quét gần nhất (không lưu): 0 chưa biết (nút tự vẽ) · 1 đang bật · 2 không thấy }
    State: Integer;
  end;

  TMapLink = record
    A, B, Kind, Lbl: string;
  end;
  TMapLinkArray = array of TMapLink;

  TNetMap = class
  private
    FNodes: TObjectList;
    function GetNode(I: Integer): TMapNode;
    function GetCount: Integer;
  public
    Title: string;
    Links: TMapLinkArray;
    Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    property Count: Integer read GetCount;
    property Nodes[I: Integer]: TMapNode read GetNode; default;
    function IndexOf(const Id: string): Integer;
    function Find(const Id: string): TMapNode;
    function FindKey(const Key: string): TMapNode;
    function FindIp(const Ip: string): TMapNode;
    function NewId: string;
    function AddNode(const ATyp, ALbl: string; AX, AY: Double): TMapNode;
    procedure DeleteNode(const Id: string);
    function LinkIndex(const A, B: string): Integer;
    function AddLink(const A, B: string; const AKind: string = 'lan'): Boolean;
    procedure DeleteLink(I: Integer);
    function Degree(const Id: string): Integer;
    function ToJson: string;
    function FromJson(const S: string; out Err: string): Boolean;
    procedure SaveToFile(const FileName: string);
    function LoadFromFile(const FileName: string; out Err: string): Boolean;
    { thêm / cập nhật từ lần quét; trả về số nút mới }
    { Dns: máy chủ DNS máy này đang dùng (CurrentDnsServers) – máy chủ ngoài mạng nội bộ thành nút "DNS · nhà cung cấp"
      nối Internet, máy chủ nội bộ không nằm trong lần quét thành nút Máy chủ nối router; nil = bỏ qua (sơ đồ từ lần quét cũ) }
    { Routes: đường đi dò lúc quét (nil = cách cũ). Rebuild: xoá dây giữa các nút tự tạo rồi nối & xếp lại theo cấu trúc mới }
    function MergeScan(const Devs: TDeviceArray; const Dns: TStringArray = nil; const Routes: TScanRoutes = nil;
      Rebuild: Boolean = False): Integer;
    { xếp dạng cây; OnlyNew = chỉ đặt chỗ cho nút chưa có vị trí (X = -1) }
    procedure AutoLayout(OnlyNew: Boolean = False);
    procedure Bounds(out X1, Y1, X2, Y2: Double);
    function SvgOf: string;
    function HtmlOf: string;
  end;

function NormType(const T: string): string;
function NormLinkKind(const K: string): string;
function TypeOfKind(K: TDevKind): string;
function TypeName(const T: string): string;
function TypeIcon(const T: string): string;
function TypeColor(const T: string): string;
function LinkKindName(const K: string): string;

implementation

uses
  Math, StrUtils, fpjson, jsonparser, tnk_sys, tnk_net, tnk_i18n, tnk_model, tnk_brand, tnk_netinfo, tnk_netplan;

function NormType(const T: string): string;
var
  i: Integer;
begin
  Result := LowerCase(Trim(T));
  for i := 0 to High(NODE_TYPES) do
    if Result = NODE_TYPES[i] then
      Exit;
  Result := 'unknown';
end;

function NormLinkKind(const K: string): string;
var
  i: Integer;
begin
  Result := LowerCase(Trim(K));
  for i := 0 to High(LINK_KINDS) do
    if Result = LINK_KINDS[i] then
      Exit;
  Result := 'lan';
end;

function TypeOfKind(K: TDevKind): string;
begin
  case K of
    dkRouter: Result := 'router';
    dkPc: Result := 'pc';
    dkServer: Result := 'server';
    dkPrinter: Result := 'printer';
    dkCamera: Result := 'camera';
    dkNas: Result := 'nas';
    dkPhone: Result := 'phone';
    dkIot: Result := 'iot';
    dkNetwork: Result := 'network';
    dkVm: Result := 'vm';
  else
    Result := 'unknown';
  end;
end;

function TypeName(const T: string): string;
begin
  case NormType(T) of
    'internet': Result := _('Internet');
    'router': Result := _('Router / cổng mạng');
    'switch': Result := _('Switch');
    'ap': Result := _('Điểm phát Wi-Fi');
    'firewall': Result := _('Tường lửa');
    'server': Result := _('Máy chủ');
    'pc': Result := _('Máy tính');
    'printer': Result := _('Máy in');
    'camera': Result := _('Camera / đầu ghi');
    'nas': Result := _('NAS');
    'phone': Result := _('Điện thoại / máy tính bảng');
    'iot': Result := _('Thiết bị IoT');
    'network': Result := _('Thiết bị mạng');
    'vm': Result := _('Máy ảo');
    'cloud': Result := _('Đám mây / chi nhánh');
    'subnet': Result := _('Mạng con (subnet)');
  else
    Result := _('Chưa rõ');
  end;
end;

function TypeIcon(const T: string): string;
begin
  case NormType(T) of
    'internet': Result := 'globe';
    'router': Result := 'router';
    'switch': Result := 'network';
    'ap': Result := 'wifi';
    'firewall': Result := 'brick-wall';
    'server': Result := 'server';
    'pc': Result := 'monitor';
    'printer': Result := 'printer';
    'camera': Result := 'cctv';
    'nas': Result := 'hard-drive';
    'phone': Result := 'smartphone';
    'iot': Result := 'cpu';
    'network': Result := 'network';
    'vm': Result := 'box';
    'cloud': Result := 'cloud';
    'subnet': Result := 'waypoints';
  else
    Result := 'circle-help';
  end;
end;

function TypeColor(const T: string): string;
begin
  case NormType(T) of
    'internet': Result := '#0ea5e9';
    'router': Result := '#f59e0b';
    'switch': Result := '#0d9488';
    'ap': Result := '#06b6d4';
    'firewall': Result := '#dc2626';
    'server': Result := '#6366f1';
    'pc': Result := '#3b82f6';
    'printer': Result := '#10b981';
    'camera': Result := '#ef4444';
    'nas': Result := '#8b5cf6';
    'phone': Result := '#ec4899';
    'iot': Result := '#14b8a6';
    'network': Result := '#0f766e';
    'vm': Result := '#f97316';
    'cloud': Result := '#64748b';
    'subnet': Result := '#475569';
  else
    Result := '#64748b';
  end;
end;

function LinkKindName(const K: string): string;
begin
  case NormLinkKind(K) of
    'wifi': Result := _('Wi-Fi');
    'wan': Result := _('Internet (WAN)');
    'vpn': Result := _('VPN');
  else
    Result := _('Dây mạng (LAN)');
  end;
end;

{ ---------- TNetMap ---------- }

constructor TNetMap.Create;
begin
  FNodes := TObjectList.Create(True);
  Title := _('Sơ đồ mạng');
end;

destructor TNetMap.Destroy;
begin
  FNodes.Free;
  inherited Destroy;
end;

procedure TNetMap.Clear;
begin
  FNodes.Clear;
  Links := nil;
  Modified := True;
end;

function TNetMap.GetNode(I: Integer): TMapNode;
begin
  Result := TMapNode(FNodes[I]);
end;

function TNetMap.GetCount: Integer;
begin
  Result := FNodes.Count;
end;

function TNetMap.IndexOf(const Id: string): Integer;
begin
  for Result := 0 to FNodes.Count - 1 do
    if Nodes[Result].Id = Id then
      Exit;
  Result := -1;
end;

function TNetMap.Find(const Id: string): TMapNode;
var
  i: Integer;
begin
  i := IndexOf(Id);
  if i >= 0 then
    Result := Nodes[i]
  else
    Result := nil;
end;

function TNetMap.FindKey(const Key: string): TMapNode;
var
  i: Integer;
begin
  Result := nil;
  if Key = '' then
    Exit;
  for i := 0 to Count - 1 do
    if Nodes[i].Key = Key then
      Exit(Nodes[i]);
end;

function TNetMap.FindIp(const Ip: string): TMapNode;
var
  i: Integer;
begin
  Result := nil;
  if Ip = '' then
    Exit;
  for i := 0 to Count - 1 do
    if Nodes[i].Ip = Ip then
      Exit(Nodes[i]);
end;

function TNetMap.NewId: string;
var
  n: Integer;
begin
  n := Count + 1;
  repeat
    Result := 'n' + IntToStr(n);
    Inc(n);
  until IndexOf(Result) < 0;
end;

function TNetMap.AddNode(const ATyp, ALbl: string; AX, AY: Double): TMapNode;
begin
  Result := TMapNode.Create;
  Result.Id := NewId;
  Result.Typ := NormType(ATyp);
  Result.Lbl := ALbl;
  Result.X := AX;
  Result.Y := AY;
  FNodes.Add(Result);
  Modified := True;
end;

procedure TNetMap.DeleteNode(const Id: string);
var
  i: Integer;
begin
  for i := High(Links) downto 0 do
    if (Links[i].A = Id) or (Links[i].B = Id) then
      DeleteLink(i);
  i := IndexOf(Id);
  if i >= 0 then
    FNodes.Delete(i);
  Modified := True;
end;

function TNetMap.LinkIndex(const A, B: string): Integer;
begin
  for Result := 0 to High(Links) do
    if ((Links[Result].A = A) and (Links[Result].B = B)) or ((Links[Result].A = B) and (Links[Result].B = A)) then
      Exit;
  Result := -1;
end;

function TNetMap.AddLink(const A, B: string; const AKind: string): Boolean;
var
  n: Integer;
begin
  Result := (A <> B) and (IndexOf(A) >= 0) and (IndexOf(B) >= 0) and (LinkIndex(A, B) < 0);
  if not Result then
    Exit;
  n := Length(Links);
  SetLength(Links, n + 1);
  Links[n].A := A;
  Links[n].B := B;
  Links[n].Kind := NormLinkKind(AKind);
  Links[n].Lbl := '';
  Modified := True;
end;

procedure TNetMap.DeleteLink(I: Integer);
var
  j: Integer;
begin
  if (I < 0) or (I > High(Links)) then
    Exit;
  for j := I to High(Links) - 1 do
    Links[j] := Links[j + 1];
  SetLength(Links, Length(Links) - 1);
  Modified := True;
end;

function TNetMap.Degree(const Id: string): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(Links) do
    if (Links[i].A = Id) or (Links[i].B = Id) then
      Inc(Result);
end;

function TNetMap.ToJson: string;
var
  o, jn, jl: TJSONObject;
  an, al: TJSONArray;
  i: Integer;
  nd: TMapNode;
begin
  o := TJSONObject.Create;
  try
    o.Add('app', 'tNetKit');
    o.Add('kind', 'netmap');
    o.Add('v', 1);
    o.Add('title', Title);
    an := TJSONArray.Create;
    for i := 0 to Count - 1 do
    begin
      nd := Nodes[i];
      jn := TJSONObject.Create;
      jn.Add('id', nd.Id);
      jn.Add('type', nd.Typ);
      jn.Add('label', nd.Lbl);
      jn.Add('ip', nd.Ip);
      jn.Add('mac', nd.Mac);
      jn.Add('vendor', nd.Vendor);
      jn.Add('note', nd.Note);
      jn.Add('x', Round(nd.X));
      jn.Add('y', Round(nd.Y));
      if nd.Key <> '' then
        jn.Add('key', nd.Key);
      an.Add(jn);
    end;
    o.Add('nodes', an);
    al := TJSONArray.Create;
    for i := 0 to High(Links) do
    begin
      jl := TJSONObject.Create;
      jl.Add('a', Links[i].A);
      jl.Add('b', Links[i].B);
      jl.Add('kind', Links[i].Kind);
      jl.Add('label', Links[i].Lbl);
      al.Add(jl);
    end;
    o.Add('links', al);
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

function TNetMap.FromJson(const S: string; out Err: string): Boolean;
var
  d: TJSONData;
  o, jn: TJSONObject;
  an, al: TJSONArray;
  i: Integer;
  nd: TMapNode;
begin
  Result := False;
  Err := '';
  try
    d := GetJSON(S);
  except
    on E: Exception do
    begin
      Err := _('Tệp không phải JSON hợp lệ');
      Exit;
    end;
  end;
  try
    if not (d is TJSONObject) then
    begin
      Err := _('Tệp không phải sơ đồ mạng tNetKit');
      Exit;
    end;
    o := TJSONObject(d);
    if (o.Get('kind', '') <> 'netmap') or (o.Find('nodes') = nil) or not (o.Find('nodes') is TJSONArray) then
    begin
      Err := _('Tệp không phải sơ đồ mạng tNetKit');
      Exit;
    end;
    FNodes.Clear;
    Links := nil;
    Title := Copy(o.Get('title', _('Sơ đồ mạng')), 1, 200);
    an := TJSONArray(o.Find('nodes'));
    for i := 0 to Min(an.Count, 5000) - 1 do
      if an[i] is TJSONObject then
      begin
        jn := TJSONObject(an[i]);
        nd := TMapNode.Create;
        nd.Id := Copy(jn.Get('id', ''), 1, 64);
        if (nd.Id = '') or (IndexOf(nd.Id) >= 0) then
          nd.Id := NewId;
        nd.Typ := NormType(jn.Get('type', ''));
        nd.Lbl := Copy(jn.Get('label', ''), 1, 200);
        nd.Ip := Copy(jn.Get('ip', ''), 1, 100);
        nd.Mac := Copy(jn.Get('mac', ''), 1, 40);
        nd.Vendor := Copy(jn.Get('vendor', ''), 1, 200);
        nd.Note := Copy(jn.Get('note', ''), 1, 2000);
        nd.Key := Copy(jn.Get('key', ''), 1, 100);
        if jn.Find('x') is TJSONNumber then nd.X := jn.Floats['x'] else nd.X := 0;
        if jn.Find('y') is TJSONNumber then nd.Y := jn.Floats['y'] else nd.Y := 0;
        FNodes.Add(nd);
      end;
    if o.Find('links') is TJSONArray then
    begin
      al := TJSONArray(o.Find('links'));
      for i := 0 to Min(al.Count, 20000) - 1 do
        if al[i] is TJSONObject then
          with TJSONObject(al[i]) do
            if AddLink(Get('a', ''), Get('b', ''), Get('kind', 'lan')) then
              Links[High(Links)].Lbl := Copy(Get('label', ''), 1, 200);
    end;
    Modified := False;
    Result := True;
  finally
    d.Free;
  end;
end;

procedure TNetMap.SaveToFile(const FileName: string);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Text := ToJson;
    sl.WriteBOM := False;
    sl.SaveToFile(FileName);
    Modified := False;
  finally
    sl.Free;
  end;
end;

function TNetMap.LoadFromFile(const FileName: string; out Err: string): Boolean;
var
  sl: TStringList;
begin
  Err := '';
  if not FileExists(FileName) then
  begin
    Err := _('Không tìm thấy tệp');
    Exit(False);
  end;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FileName);
    except
      Err := _('Không đọc được tệp');
      Exit(False);
    end;
    Result := FromJson(sl.Text, Err);
  finally
    sl.Free;
  end;
end;

function DevLabel(D: TDevice): string;
var
  k: TKnown;
begin
  k := Store.FindKnown(DevKey(D));
  if (k <> nil) and (k.Name <> '') then
    Result := k.Name
  else if D.DisplayName <> '' then
    Result := D.DisplayName
  else if D.Vendor <> '' then
    Result := D.Vendor
  else
    Result := D.IpText;
end;

{ nhãn nút mạng con theo loại (tự nhận hoặc người dùng đặt) }
function SegLabel(const Kind: string; Attached, Vpn: Boolean): string;
begin
  case Kind of
    'lan': Result := _('Mạng nội bộ');
    'vlan': Result := 'VLAN';   {noi18n}
    'remote': Result := _('Mạng ở xa');
    'guest': Result := _('Mạng khách');
    'dmz': Result := 'DMZ';   {noi18n}
    'server': Result := _('Mạng máy chủ');
    'mgmt': Result := _('Mạng quản trị');
    'vpnsite': Result := _('Chi nhánh (VPN)');
    'vpnclient': Result := _('Mạng qua VPN');
  else
    if Vpn then
      Result := _('Mạng qua VPN')
    else if Attached then
      Result := _('Mạng nội bộ')
    else
      Result := _('Mạng ở xa');
  end;
end;

{ nhãn do app đặt (đổi được khi vẽ lại) – nhãn người dùng tự gõ thì giữ }
function IsAutoSegLabel(const L: string): Boolean;
var
  k: Integer;
begin
  Result := L = '';
  for k := 0 to High(NET_KINDS) do
    if (L = SegLabel(NET_KINDS[k], False, False)) or (L = SegLabel(NET_KINDS[k], True, False)) or
      (L = SegLabel(NET_KINDS[k], False, True)) then
      Exit(True);
  for k := 0 to High(NetPlan.Nets) do
    if L = NetPlan.Nets[k].Name then
      Exit(True);
end;

function TNetMap.MergeScan(const Devs: TDeviceArray; const Dns: TStringArray; const Routes: TScanRoutes;
  Rebuild: Boolean): Integer;
var
  i, j, k: Integer;
  d: TDevice;
  nd, inet, gw, edge, seg, gwn: TMapNode;
  key, prov: string;
  seen: TStringList;
  dip: TIPv4;
  nets: TTargetNets;
  isAuto: array of Boolean;
  extra: Integer;
  att: TTargetNets;          // các mạng gắn trực tiếp vào máy này
  inetHops: TRouteHops;      // đường ra Internet (để biết router thật của mạng nội bộ)
  rs, eip: TIPv4;
  plan: TNetPlan;
  rts: TScanRoutes;          // đường đi dùng để vẽ (EffectiveRoutes: bỏ mục Info / mạng bỏ qua, thêm mạng tự khai báo)
  attSeg: array of TMapNode; // nút mạng con của từng mạng gắn trực tiếp (song song att)
  pass, di: Integer;
  kind, segLk, lk: string;
  vN, rN, pN: TMapNode;
  cg: Boolean;

  procedure NeedInet;
  begin
    if inet = nil then
    begin
      inet := AddNode('internet', 'Internet', -1, -1);   {noi18n}
      Inc(Result);
    end;
  end;

  procedure LinkOnce(A, B: TMapNode; const AKind, ALbl: string);
  begin
    if (A = nil) or (B = nil) or (A = B) then
      Exit;
    if AddLink(A.Id, B.Id, AKind) then
      Links[High(Links)].Lbl := ALbl;
  end;

  procedure SetNote(N: TMapNode; const ANote: string);
  begin
    if (N <> nil) and ((N.Note = '') or (N.Key <> '') and (Copy(N.Key, 1, 3) = 'rt:') and Rebuild) then
      N.Note := ANote;
  end;

  { nút router theo IP: thiết bị đã có trong lần quét thì dùng luôn (đổi loại "chưa rõ" thành router) }
  function RouterNode(Ip: TIPv4): TMapNode;
  var
    t: string;
  begin
    t := IpToStr(Ip);
    Result := FindIp(t);
    if Result = nil then
      Result := FindKey('rt:' + t);   {noi18n}
    if Result = nil then
    begin
      Result := AddNode('router', 'Router', -1, -1);   {noi18n}
      Result.Key := 'rt:' + t;   {noi18n}
      Result.Ip := t;
      Inc(extra);
    end
    else if ((Result.Typ = 'unknown') or (Result.Typ = 'network')) and (plan.RoleOf(t) <> 'host') then   {noi18n}
      Result.Typ := 'router';
    if DevRoleType(plan.RoleOf(t)) <> '' then
      Result.Typ := DevRoleType(plan.RoleOf(t));
    Result.State := 1;
  end;

  { mạng gắn trực tiếp chứa cả A lẫn B (2 hop liền nhau cùng một mạng LAN – VD gateway của máy chuyển tiếp sang router chính) }
  function SameAttached(A, B: TIPv4): Boolean;
  var
    t: Integer;
  begin
    Result := False;
    for t := 0 to High(att) do
      if (A >= att[t].Lo) and (A <= att[t].Hi) and (B >= att[t].Lo) and (B <= att[t].Hi) then
        Exit(True);
  end;

  { router thật của mạng gắn trực tiếp: hop cuối cùng nằm trong mạng đó trên đường ra Internet (nơi gói tin rời mạng);
    0 nếu đường ra Internet không đi qua mạng này }
  function RouterOfNet(const N: TTargetNet): TIPv4;
  var
    h: Integer;
  begin
    Result := 0;
    for h := 0 to High(inetHops) do
      if (inetHops[h].Ip >= N.Lo) and (inetHops[h].Ip <= N.Hi) then
        Result := inetHops[h].Ip;
  end;

  { nối các router trên đường đi; trả về router cuối (nil nếu không có hop nào trả lời).
    Nhiều hop liền nhau trong cùng một mạng LAN của máy này chỉ lấy hop cuối (router chính) – hop trước là thiết bị
    trong mạng đó (gateway phụ / cổng VPN), được nối vào nút mạng con chứ không xếp thành chuỗi router }
  function Chain(const R: TScanRoute; OnlyPrivate: Boolean): TMapNode;
  var
    h, t, prevMs: Integer;
    n: TMapNode;
    first, jump: Boolean;
    keep: array of Integer;
  begin
    Result := nil;
    keep := nil;
    for h := 0 to High(R.Hops) do
      if (R.Hops[h].Ip <> 0) and not (OnlyPrivate and not IsRfc1918(R.Hops[h].Ip)) and
        (plan.RoleOf(IpToStr(R.Hops[h].Ip)) <> 'host') then   {noi18n}
      begin
        SetLength(keep, Length(keep) + 1);
        keep[High(keep)] := h;
      end;
    prevMs := -1;
    first := True;
    for t := 0 to High(keep) do
    begin
      h := keep[t];
      if (t < High(keep)) and SameAttached(R.Hops[h].Ip, R.Hops[keep[t + 1]].Ip) then
        Continue;
      n := RouterNode(R.Hops[h].Ip);
      if first and R.Vpn then
      begin
        { card VPN của máy này: đường hầm đi qua Internet tới cổng VPN }
        NeedInet;
        LinkOnce(inet, n, 'vpn', _('VPN (máy này)'));
        SetNote(n, _('Cổng VPN – máy này kết nối VPN tới đây'));
      end;
      if Result <> nil then
      begin
        jump := (prevMs >= 0) and (R.Hops[h].Ms >= 0) and (R.Hops[h].Ms - prevMs >= VPN_JUMP_MS);
        if plan.RoleOf(Result.Ip) = 'vpn' then   {noi18n}
          LinkOnce(Result, n, 'vpn', _('VPN site-to-site'))
        else if jump then
        begin
          LinkOnce(Result, n, 'vpn', Format(_('VPN / WAN · +%d ms'), [R.Hops[h].Ms - prevMs]));
          SetNote(Result, _('Cổng VPN / WAN (độ trễ tăng mạnh sau router này)'));
        end
        else
          LinkOnce(Result, n, 'lan', '');
      end;
      Result := n;
      if R.Hops[h].Ms >= 0 then
        prevMs := R.Hops[h].Ms;
      first := False;
    end;
  end;

  function IsRouterHop(Ip: TIPv4): Boolean;
  var
    r, h: Integer;
  begin
    Result := False;
    for r := 0 to High(rts) do
    begin
      if rts[r].Gw = Ip then
        Exit(True);
      for h := 0 to High(rts[r].Hops) do
        if rts[r].Hops[h].Ip = Ip then
          Exit(True);
    end;
    for r := 0 to High(plan.Nets) do
      if (plan.Nets[r].Via = IpToStr(Ip)) or (plan.Nets[r].Router = IpToStr(Ip)) then
        Exit(True);
    if DevRoleType(plan.RoleOf(IpToStr(Ip))) <> '' then
      Exit(True);
  end;

  procedure LinkDev(Parent, Dev: TMapNode);
  begin
    if (Dev.Typ = 'phone') then
      LinkOnce(Parent, Dev, 'wifi', '')
    else
      LinkOnce(Parent, Dev, 'lan', '');
  end;

begin
  Result := 0;
  extra := 0;
  seen := TStringList.Create;
  try
    if Rebuild then
    begin
      { bỏ dây giữa các nút tự tạo (thiết bị quét được, router, mạng con, Internet); dây tới nút tự vẽ giữ nguyên }
      SetLength(isAuto, Count);
      for i := 0 to Count - 1 do
        isAuto[i] := (Nodes[i].Key <> '') or (Nodes[i].Typ = 'internet');
      for i := High(Links) downto 0 do
        if (IndexOf(Links[i].A) >= 0) and (IndexOf(Links[i].B) >= 0) and isAuto[IndexOf(Links[i].A)] and
          isAuto[IndexOf(Links[i].B)] then
          DeleteLink(i);
      for i := Count - 1 downto 0 do
        if (Copy(Nodes[i].Key, 1, 3) = 'rt:') and (Degree(Nodes[i].Id) = 0) then
          DeleteNode(Nodes[i].Id);
    end;
    for i := 0 to Count - 1 do
      if Nodes[i].Key <> '' then
        Nodes[i].State := 2
      else
        Nodes[i].State := 0;
    inet := nil;
    for i := 0 to Count - 1 do
      if Nodes[i].Typ = 'internet' then
      begin
        inet := Nodes[i];
        Break;
      end;
    gw := nil;
    for i := 0 to High(Devs) do
    begin
      d := Devs[i];
      if (d = nil) or not d.Alive then
        Continue;
      key := DevKey(d);
      nd := FindKey(key);
      if nd = nil then
        nd := FindIp(d.IpText);
      if nd = nil then
      begin
        nd := AddNode(TypeOfKind(d.Kind), DevLabel(d), -1, -1);
        Inc(Result);
      end
      else if (nd.Key = '') and (nd.Lbl = '') then
        nd.Lbl := DevLabel(d);
      nd.Key := key;
      nd.Ip := d.IpText;
      if d.Mac <> '' then
        nd.Mac := d.Mac;
      if d.Vendor <> '' then
        nd.Vendor := d.Vendor;
      nd.State := 1;
      if d.IsDns and (nd.Note = '') then
        nd.Note := _('Máy chủ DNS đang dùng');
      seen.Add(nd.Id);
      if d.IsGateway and (gw = nil) then
      begin
        gw := nd;
        if nd.Typ = 'unknown' then
          nd.Typ := 'router';
      end;
    end;
    plan := NetPlan;
    rts := EffectiveRoutes(Routes, Devs, plan);
    if Length(rts) > 0 then
    begin
      { ---- theo đường đi đã dò (L3) + thiết lập cấu trúc mạng của người dùng (tnk_netplan) ---- }
      gw := nil;
      edge := nil;
      att := nil;
      attSeg := nil;
      inetHops := nil;
      for k := 0 to High(rts) do
        if rts[k].Attached then
        begin
          nets := TargetNets(rts[k].Dest);
          if Length(nets) > 0 then
          begin
            SetLength(att, Length(att) + 1);
            att[High(att)] := nets[0];
          end;
        end
        else if rts[k].Dest = 'internet' then   {noi18n}
          inetHops := rts[k].Hops;
      SetLength(attSeg, Length(att));
      for k := 0 to High(attSeg) do
        attSeg[k] := nil;
      { gateway máy này đang dùng = hop đầu tiên trên đường ra Internet; không dò được thì gateway của card không phải VPN }
      for k := 0 to High(inetHops) do
        if inetHops[k].Ip <> 0 then
        begin
          if k = 0 then
            gw := RouterNode(inetHops[k].Ip);
          Break;
        end;
      if gw = nil then
        for k := 0 to High(rts) do
          if rts[k].Attached and not rts[k].Vpn and (rts[k].Gw <> 0) then
          begin
            gw := RouterNode(rts[k].Gw);
            Break;
          end;
      { 1. đường ra Internet: router biên do người dùng đặt; không thì router nội bộ (RFC 1918) cuối cùng trên đường đi }
      eip := 0;
      if StrToIp(plan.RoleIp('edge'), eip) then   {noi18n}
      begin
        edge := RouterNode(eip);
        if (gw <> nil) and (gw <> edge) and not (StrToIp(gw.Ip, dip) and SameAttached(dip, eip)) then
          LinkOnce(gw, edge, 'lan', '');
      end
      else
        for k := 0 to High(rts) do
          if rts[k].Dest = 'internet' then   {noi18n}
          begin
            edge := Chain(rts[k], True);
            Break;
          end;
      if edge = nil then
        edge := gw;
      if edge <> nil then
      begin
        NeedInet;
        if StrToIp(plan.RoleIp('modem'), dip) and (RouterNode(dip) <> edge) then   {noi18n}
        begin
          nd := RouterNode(dip);
          LinkOnce(edge, nd, 'wan', '');
          LinkOnce(nd, inet, 'wan', '');
        end
        else
          LinkOnce(edge, inet, 'wan', '');
        cg := False;
        for k := 0 to High(inetHops) do
          if IsCgNatIp(inetHops[k].Ip) then
            cg := True;
        if cg then
          SetNote(edge, _('Router biên – ra Internet qua CGNAT của nhà mạng (IP WAN không phải IP công cộng)'))
        else
          SetNote(edge, _('Router biên – ra Internet (NAT)'));
      end;
      if (gw <> nil) and (gw <> edge) then
        SetNote(gw, _('Cổng mặc định (gateway) của máy này'));
      { 2. từng mạng: mạng gắn trực tiếp trước (để mạng ở xa nối được vào cổng nằm trong LAN), rồi mạng ở xa }
      for pass := 0 to 1 do
        for k := 0 to High(rts) do
        begin
          if (rts[k].Dest = 'internet') or (rts[k].Attached <> (pass = 0)) then   {noi18n}
            Continue;
          nets := TargetNets(rts[k].Dest);
          if Length(nets) = 0 then
            Continue;
          di := plan.NetIndex(rts[k].Dest);
          kind := '';
          if (di >= 0) and (plan.Nets[di].Kind <> 'auto') then   {noi18n}
            kind := plan.Nets[di].Kind;
          segLk := 'lan';   {noi18n}
          nd := nil;   // gateway của card mạng khác router chính – thiết bị trong mạng con
          if rts[k].Attached then
          begin
            gwn := nil;
            rs := 0;
            if (di >= 0) and StrToIp(plan.Nets[di].Router, dip) then
              rs := dip
            else if (eip <> 0) and (eip >= nets[0].Lo) and (eip <= nets[0].Hi) then
              rs := eip
            else
              rs := RouterOfNet(nets[0]);
            if rs = 0 then
              rs := rts[k].Gw;
            if rs <> 0 then
              gwn := RouterNode(rs);
            if (rts[k].Gw <> 0) and (rts[k].Gw <> rs) then
            begin
              nd := RouterNode(rts[k].Gw);
              if rts[k].Vpn then
                SetNote(nd, _('Cổng VPN – máy này kết nối VPN tới đây'))
              else if (gw <> nil) and (nd = gw) then
                SetNote(nd, _('Cổng mặc định của máy này – chuyển tiếp sang router chính của mạng'))
              else
                SetNote(nd, _('Gateway của card mạng khác (VPN / mạng phụ) – không phải router chính'));
            end;
            if rts[k].Vpn and (rts[k].Gw <> 0) then
            begin
              NeedInet;
              LinkOnce(inet, RouterNode(rts[k].Gw), 'vpn', _('VPN (máy này)'));
              SetNote(RouterNode(rts[k].Gw), _('Cổng VPN – máy này kết nối VPN tới đây'));
            end;
          end
          else
          begin
            { mạng ở xa: "Đi qua" (cổng trong LAN, VD router VPN site-to-site) → "Router" của mạng → mạng con }
            vN := nil;
            rN := nil;
            if (di >= 0) and StrToIp(plan.Nets[di].Via, dip) then
            begin
              vN := RouterNode(dip);
              pN := nil;
              for i := 0 to High(att) do
                if (dip >= att[i].Lo) and (dip <= att[i].Hi) then
                  pN := attSeg[i];
              if pN = nil then
                if gw <> nil then
                  pN := gw
                else
                  pN := edge;
              if pN <> vN then
                LinkOnce(pN, vN, 'lan', '');
            end;
            if (di >= 0) and StrToIp(plan.Nets[di].Router, dip) then
              rN := RouterNode(dip);
            if kind = 'vpnsite' then   {noi18n}
              lk := 'vpn'   {noi18n}
            else
              lk := 'lan';   {noi18n}
            if (vN = nil) and (rN = nil) then
            begin
              gwn := Chain(rts[k], False);
              if kind = 'vpnsite' then   {noi18n}
                segLk := 'vpn';   {noi18n}
            end
            else if vN <> nil then
            begin
              gwn := vN;
              if rN <> nil then
              begin
                LinkOnce(vN, rN, lk, IfThen(lk = 'vpn', _('VPN site-to-site'), ''));   {noi18n}
                gwn := rN;
              end
              else
                segLk := lk;
            end
            else
            begin
              gwn := Chain(rts[k], False);
              if gwn = nil then
                if gw <> nil then
                  gwn := gw
                else
                  gwn := edge;
              if gwn <> rN then
                LinkOnce(gwn, rN, lk, IfThen(lk = 'vpn', _('VPN site-to-site'), ''));   {noi18n}
              gwn := rN;
            end;
            if gwn = nil then
              if gw <> nil then
                gwn := gw
              else
                gwn := edge;
            if (kind = 'vpnsite') and (vN <> nil) then   {noi18n}
              SetNote(vN, _('Cổng VPN – nối chi nhánh / người dùng từ xa'))
            else if (kind = 'vpnsite') and (gwn <> nil) then   {noi18n}
              SetNote(gwn, _('Cổng VPN – nối chi nhánh / người dùng từ xa'));
          end;
          key := 'net:' + rts[k].Dest;   {noi18n}
          seg := FindKey(key);
          if (seg = nil) or Rebuild and IsAutoSegLabel(seg.Lbl) then
          begin
            if seg = nil then
            begin
              seg := AddNode('subnet', '', -1, -1);   {noi18n}
              seg.Key := key;
              Inc(Result);
            end;
            if (di >= 0) and (plan.Nets[di].Name <> '') then
              seg.Lbl := plan.Nets[di].Name
            else
              seg.Lbl := SegLabel(kind, rts[k].Attached, rts[k].Vpn);
            seg.Ip := rts[k].Dest;
            if (di >= 0) and (plan.Nets[di].Note <> '') then
              seg.Note := plan.Nets[di].Note
            else if kind <> '' then
              seg.Note := NetKindName(kind)
            else if rts[k].Vpn then
              seg.Note := _('Mạng máy này vào qua card VPN')
            else if rts[k].Attached then
              seg.Note := _('Mạng gắn trực tiếp vào máy này')
            else
              seg.Note := _('Mạng ở xa – đi qua router');
          end;
          seg.State := 1;
          if rts[k].Attached then
            for i := 0 to High(att) do
              if (att[i].Lo = nets[0].Lo) and (att[i].Hi = nets[0].Hi) then
                attSeg[i] := seg;
          LinkOnce(gwn, seg, segLk, '');
          if nd <> nil then
            LinkOnce(seg, nd, 'lan', '');
          for j := 0 to Count - 1 do
          begin
            nd := Nodes[j];
            if (nd = gwn) or (nd = seg) or (nd.State <> 1) or not StrToIp(nd.Ip, dip) or (dip < nets[0].Lo) or
              (dip > nets[0].Hi) then
              Continue;
            { thiết bị chưa nối; router dò được / cổng khai báo nằm trong mạng này (cổng VPN, gateway phụ) cũng là thành viên }
            if (Degree(nd.Id) = 0) or IsRouterHop(dip) and (LinkIndex(seg.Id, nd.Id) < 0) and
              ((nd.Key = '') or (Copy(nd.Key, 1, 4) <> 'net:')) then
              LinkDev(seg, nd);
          end;
        end;
      if gw = nil then
        gw := edge;
      for i := 0 to Count - 1 do
        if (Copy(Nodes[i].Key, 1, 3) = 'rt:') and (Nodes[i].Note = '') then
          Nodes[i].Note := _('Router trên đường đi (dò đường lúc quét)');
    end
    else
    begin
      { ---- cách cũ (không có đường đi): Internet → gateway → thiết bị ---- }
      if (gw = nil) then
        for i := 0 to Count - 1 do
          if Nodes[i].Typ = 'router' then
          begin
            gw := Nodes[i];
            Break;
          end;
      if (inet = nil) and (gw <> nil) then
        NeedInet;
      if (inet <> nil) and (gw <> nil) and (Degree(inet.Id) = 0) then
        AddLink(inet.Id, gw.Id, 'wan');
    end;
    { vai trò người dùng đặt cho thiết bị (router biên, tường lửa, cổng VPN…) – loại nút & ghi chú }
    for i := 0 to Count - 1 do
      if (Nodes[i].State = 1) and (plan.RoleOf(Nodes[i].Ip) <> '') then
      begin
        if DevRoleType(plan.RoleOf(Nodes[i].Ip)) <> '' then
          Nodes[i].Typ := DevRoleType(plan.RoleOf(Nodes[i].Ip));
        if (DevRoleNote(plan.RoleOf(Nodes[i].Ip)) <> '') and ((Nodes[i].Note = '') or
          (Copy(Nodes[i].Key, 1, 3) = 'rt:') or Rebuild and (Pos(_('bạn đã đặt'), Nodes[i].Note) > 0)) then
          Nodes[i].Note := DevRoleNote(plan.RoleOf(Nodes[i].Ip));
      end;
    { máy chủ DNS không có trong lần quét: ngoài Internet (8.8.8.8…) → nút đám mây nối Internet;
      nội bộ mạng khác (máy chủ miền ở VLAN khác…) → nút máy chủ nối router }
    for j := 0 to High(Dns) do
    begin
      if not StrToIp(Dns[j], dip) or ((dip shr 24) = 127) or (FindIp(Dns[j]) <> nil) then
        Continue;
      key := 'dns:' + Dns[j];   {noi18n}
      nd := FindKey(key);
      if nd = nil then
      begin
        if IsPrivateIp(dip) then
          nd := AddNode('server', 'DNS', -1, -1)   {noi18n}
        else
        begin
          prov := DnsProvider(Dns[j]);
          nd := AddNode('cloud', 'DNS' + IfThen(prov <> '', ' · ' + prov), -1, -1);   {noi18n}
        end;
        nd.Key := key;
        nd.Ip := Dns[j];
        nd.Note := _('Máy chủ DNS đang dùng');
        Inc(Result);
      end;
      nd.State := 1;
      if Degree(nd.Id) = 0 then
        if (nd.Typ = 'cloud') and (inet <> nil) then
          AddLink(inet.Id, nd.Id, 'wan')
        else if gw <> nil then
          AddLink(gw.Id, nd.Id, 'lan');
    end;
    Inc(Result, extra);
    { thiết bị chưa nối dây nào → nối vào router (người dùng kéo sang switch / Wi-Fi sau) }
    if gw <> nil then
      for j := 0 to seen.Count - 1 do
        if (seen[j] <> gw.Id) and (Degree(seen[j]) = 0) then
        begin
          nd := Find(seen[j]);
          if nd <> nil then
            LinkDev(gw, nd);
        end;
    if Rebuild then
      AutoLayout(False)
    else if Result > 0 then
      AutoLayout(True);
    Modified := Modified or (Result > 0) or Rebuild;
  finally
    seen.Free;
  end;
end;

procedure TNetMap.AutoLayout(OnlyNew: Boolean);
const
  GX = 168;   // khoảng cách ngang giữa 2 nút lá
  GY = 130;   // khoảng cách giữa 2 tầng
  MAXROW = 6; // tầng có quá nhiều con thì xuống nhiều hàng
var
  level, parent, order: array of Integer;
  q: array of Integer;
  qh, qt, i, j, k, r, root, idx, kids, rows: Integer;
  nx: Double;
  placed: array of Boolean;
  cursorX: Double;
  maxY: Double;

  function Prio(const T: string): Integer;
  begin
    case T of
      'internet': Result := 0;
      'cloud': Result := 1;
      'firewall': Result := 2;
      'router': Result := 3;
      'switch', 'network': Result := 4;
      'ap': Result := 5;
      'subnet': Result := 6;
    else
      Result := 9;
    end;
  end;

  function Neigh(N, L: Integer): Integer;
  begin
    if IndexOf(Links[L].A) = N then
      Result := IndexOf(Links[L].B)
    else if IndexOf(Links[L].B) = N then
      Result := IndexOf(Links[L].A)
    else
      Result := -1;
  end;

  function ChildCount(N: Integer): Integer;
  var
    c: Integer;
  begin
    Result := 0;
    for c := 0 to Count - 1 do
      if parent[c] = N then
        Inc(Result);
  end;

  { độ rộng (số cột lá) của cây con }
  function Width(N: Integer): Integer;
  var
    c, n0: Integer;
  begin
    n0 := ChildCount(N);
    if n0 = 0 then
      Exit(1);
    Result := 0;
    if (n0 > MAXROW) then
    begin
      { nhiều lá: xếp thành lưới MAXROW cột }
      for c := 0 to Count - 1 do
        if (parent[c] = N) and (ChildCount(c) > 0) then
          Inc(Result, Width(c));
      Result := Result + Min(n0, MAXROW);
      Exit;
    end;
    for c := 0 to Count - 1 do
      if parent[c] = N then
        Inc(Result, Width(c));
  end;

  procedure Place(N: Integer; X0, Y0: Double);
  var
    c, w, n0, leafI: Integer;
    x, wTot: Double;
  begin
    w := Width(N);
    if not (OnlyNew and placed[N]) then
    begin
      Nodes[N].X := X0 + (w * GX) / 2;
      Nodes[N].Y := Y0;
    end;
    maxY := Max(maxY, Y0);
    n0 := ChildCount(N);
    x := X0;
    if n0 > MAXROW then
    begin
      { nút con có cây riêng trước, lá xếp lưới sau }
      for c := 0 to Count - 1 do
        if (parent[c] = N) and (ChildCount(c) > 0) then
        begin
          Place(c, x, Y0 + GY);
          x := x + Width(c) * GX;
        end;
      leafI := 0;
      for c := 0 to Count - 1 do
        if (parent[c] = N) and (ChildCount(c) = 0) then
        begin
          if not (OnlyNew and placed[c]) then
          begin
            Nodes[c].X := x + (leafI mod MAXROW) * GX + GX / 2;
            Nodes[c].Y := Y0 + GY + (leafI div MAXROW) * (NODE_H + 30);
            maxY := Max(maxY, Nodes[c].Y);
          end;
          Inc(leafI);
        end;
      Exit;
    end;
    wTot := 0;
    for c := 0 to Count - 1 do
      if parent[c] = N then
      begin
        Place(c, x + wTot, Y0 + GY);
        wTot := wTot + Width(c) * GX;
      end;
  end;

begin
  if Count = 0 then
    Exit;
  SetLength(level, Count);
  SetLength(parent, Count);
  SetLength(placed, Count);
  SetLength(order, Count);
  for i := 0 to Count - 1 do
  begin
    level[i] := -1;
    parent[i] := -1;
    placed[i] := not ((Nodes[i].X < 0) or (Nodes[i].Y < 0));
  end;
  cursorX := 40;
  maxY := 0;
  if OnlyNew then
  begin
    { đặt nút mới cạnh nút cha đã có vị trí: dưới cha, dàn ngang }
    SetLength(q, 0);
    for i := 0 to Count - 1 do
      if not placed[i] then
      begin
        idx := -1;
        for j := 0 to High(Links) do
        begin
          k := Neigh(i, j);
          if (k >= 0) and placed[k] then
          begin
            idx := k;
            Break;
          end;
        end;
        if idx >= 0 then
        begin
          kids := 0;
          for j := 0 to Count - 1 do
            if placed[j] and (j <> idx) and (Abs(Nodes[j].Y - (Nodes[idx].Y + GY)) < GY / 2) then
              Inc(kids);
          rows := kids div MAXROW;
          Nodes[i].X := Nodes[idx].X + ((kids mod MAXROW) - (MAXROW div 2)) * GX + GX / 2;
          Nodes[i].Y := Nodes[idx].Y + GY + rows * (NODE_H + 30);
          if Nodes[i].X < NODE_W / 2 then
            Nodes[i].X := NODE_W / 2 + 10;
          placed[i] := True;
        end;
      end;
    { còn nút chưa có chỗ (không nối ai, hoặc cả cụm mới): xếp lại cả sơ đồ cho các nút đó }
    r := 0;
    for i := 0 to Count - 1 do
      if not placed[i] then
        Inc(r);
    if r = 0 then
      Exit;
  end;
  { BFS theo thứ tự ưu tiên gốc: internet → cloud → firewall → router → switch… }
  for i := 0 to Count - 1 do
    order[i] := i;
  for i := 0 to Count - 2 do
    for j := i + 1 to Count - 1 do
      if Prio(Nodes[order[j]].Typ) < Prio(Nodes[order[i]].Typ) then
      begin
        k := order[i];
        order[i] := order[j];
        order[j] := k;
      end;
  SetLength(q, Count);
  for r := 0 to Count - 1 do
  begin
    root := order[r];
    if level[root] >= 0 then
      Continue;
    level[root] := 0;
    qh := 0;
    qt := 0;
    q[qt] := root;
    Inc(qt);
    while qh < qt do
    begin
      i := q[qh];
      Inc(qh);
      { con: theo ưu tiên loại để switch / Wi-Fi đứng trước máy lẻ }
      for k := 0 to Count - 1 do
      begin
        idx := order[k];
        if level[idx] >= 0 then
          Continue;
        for j := 0 to High(Links) do
          if Neigh(i, j) = idx then
          begin
            level[idx] := level[i] + 1;
            parent[idx] := i;
            q[qt] := idx;
            Inc(qt);
            Break;
          end;
      end;
    end;
    Place(root, cursorX, 60);
    cursorX := cursorX + Width(root) * GX + 40;
  end;
  Modified := True;
end;

procedure TNetMap.Bounds(out X1, Y1, X2, Y2: Double);
var
  i: Integer;
begin
  if Count = 0 then
  begin
    X1 := 0; Y1 := 0; X2 := 400; Y2 := 300;
    Exit;
  end;
  X1 := MaxDouble; Y1 := MaxDouble; X2 := -MaxDouble; Y2 := -MaxDouble;
  for i := 0 to Count - 1 do
  begin
    X1 := Min(X1, Nodes[i].X - NODE_W / 2);
    Y1 := Min(Y1, Nodes[i].Y - NODE_H / 2);
    X2 := Max(X2, Nodes[i].X + NODE_W / 2);
    Y2 := Max(Y2, Nodes[i].Y + NODE_H / 2 + 18);
  end;
end;

function Esc(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;',
    [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

function CutU(const S: string; N: Integer): string;
var
  u: UnicodeString;
begin
  u := UTF8Decode(S);
  if Length(u) > N then
    Result := UTF8Encode(Copy(u, 1, N - 1)) + '…'
  else
    Result := S;
end;

function F1(V: Double): string;
begin
  Result := IntToStr(Round(V));
end;

function TNetMap.SvgOf: string;
var
  sb: TStringList;
  x1, y1, x2, y2: Double;
  i: Integer;
  a, b, nd: TMapNode;
  dash, col, sub: string;
begin
  Bounds(x1, y1, x2, y2);
  x1 := x1 - 30; y1 := y1 - 30; x2 := x2 + 30; y2 := y2 + 30;
  sb := TStringList.Create;
  try
    sb.Add(Format('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s %s %s %s" width="%s" height="%s" ' +
      'font-family="Exo 2, Segoe UI, Arial, sans-serif">', [F1(x1), F1(y1), F1(x2 - x1), F1(y2 - y1), F1(x2 - x1),
      F1(y2 - y1)]));   {noi18n}
    sb.Add(Format('<rect x="%s" y="%s" width="%s" height="%s" fill="#ffffff"/>', [F1(x1), F1(y1), F1(x2 - x1),
      F1(y2 - y1)]));   {noi18n}
    for i := 0 to High(Links) do
    begin
      a := Find(Links[i].A);
      b := Find(Links[i].B);
      if (a = nil) or (b = nil) then
        Continue;
      case Links[i].Kind of
        'wifi': begin dash := ' stroke-dasharray="6 5"'; col := '#06b6d4'; end;   {noi18n}
        'wan': begin dash := ''; col := '#0ea5e9'; end;                            {noi18n}
        'vpn': begin dash := ' stroke-dasharray="2 4"'; col := '#8b5cf6'; end;    {noi18n}
      else
        begin dash := ''; col := '#94a3b8'; end;
      end;
      sb.Add(Format('<line x1="%s" y1="%s" x2="%s" y2="%s" stroke="%s" stroke-width="2"%s/>', [F1(a.X), F1(a.Y),
        F1(b.X), F1(b.Y), col, dash]));   {noi18n}
      if Links[i].Lbl <> '' then
        sb.Add(Format('<text x="%s" y="%s" font-size="11" fill="#475569" text-anchor="middle">%s</text>',
          [F1((a.X + b.X) / 2), F1((a.Y + b.Y) / 2 - 4), Esc(Links[i].Lbl)]));   {noi18n}
    end;
    for i := 0 to Count - 1 do
    begin
      nd := Nodes[i];
      col := TypeColor(nd.Typ);
      sb.Add(Format('<g><title>%s</title>', [Esc(Trim(TypeName(nd.Typ) + ' ' + nd.Ip + ' ' + nd.Mac + ' ' +
        nd.Vendor + ' ' + nd.Note))]));   {noi18n}
      sb.Add(Format('<rect x="%s" y="%s" width="%d" height="%d" rx="10" fill="#ffffff" stroke="%s" stroke-width="2"/>',
        [F1(nd.X - NODE_W / 2), F1(nd.Y - NODE_H / 2), NODE_W, NODE_H, col]));   {noi18n}
      sb.Add(Format('<rect x="%s" y="%s" width="8" height="%d" rx="4" fill="%s"/>', [F1(nd.X - NODE_W / 2 + 4),
        F1(nd.Y - NODE_H / 2 + 6), NODE_H - 12, col]));   {noi18n}
      if nd.State = 2 then
        sub := nd.Ip + ' · ' + _('không thấy')
      else if nd.Ip <> '' then
        sub := nd.Ip
      else
        sub := TypeName(nd.Typ);
      sb.Add(Format('<text x="%s" y="%s" font-size="13" font-weight="700" fill="#0f172a">%s</text>',
        [F1(nd.X - NODE_W / 2 + 20), F1(nd.Y - 3), Esc(CutU(IfThen(nd.Lbl <> '', nd.Lbl, TypeName(nd.Typ)), 18))]));   {noi18n}
      sb.Add(Format('<text x="%s" y="%s" font-size="11" fill="%s">%s</text></g>',
        [F1(nd.X - NODE_W / 2 + 20), F1(nd.Y + 14), IfThen(nd.State = 2, '#dc2626', '#64748b'), Esc(CutU(sub, 22))]));   {noi18n}
    end;
    sb.Add('</svg>');
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

function TNetMap.HtmlOf: string;
begin
  Result := '<!DOCTYPE html><html lang="' + IfThen(CurLang = 'en', 'en', 'vi') + '"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width,initial-scale=1"><title>' + Esc(Title) + ' – tNetKit</title>' +
    '<style>body{margin:0;font-family:"Exo 2","Segoe UI",Arial,sans-serif;background:#f1f5f9;color:#0f172a}' +
    'header{background:#0d1b2a;color:#fff;padding:12px 18px;font:700 18px "Chakra Petch","Exo 2",sans-serif}' +
    'header b{color:#FDE047}header span{color:#3d9bff}main{padding:16px;overflow:auto}' +
    'main svg{background:#fff;border-radius:12px;box-shadow:0 1px 3px rgba(0,0,0,.1);max-width:100%;height:auto}' +
    'p{color:#64748b;font-size:13px;padding:0 18px}@media print{header{background:none;color:#000}main{padding:0}}</style>' +
    '</head><body><header><b>t</b><span>NetKit</span> · ' + Esc(Title) + '</header><main>' + SvgOf + '</main><p>' +
    Esc(FormatDateTime('dd/mm/yyyy hh:nn', Now)) + ' · ' + Esc(_('Tạo bởi tNetKit')) + ' – ' + AppUrl + '</p></body></html>';   {noi18n}
end;

end.
