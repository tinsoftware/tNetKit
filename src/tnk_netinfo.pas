{ tNetKit – Tổng quan mạng sau khi quét: mạng cục bộ (subnet), card mạng, router / gateway, DHCP, DNS, Internet & NAT
  (UPnP IGD → NAT một lớp / NAT kép / CGNAT), VPN, proxy, tường lửa & hồ sơ mạng, IPv6, dịch vụ trong mạng, phát hiện kèm
  khuyến nghị. Chỉ đọc. Phần Internet (IP công cộng) chỉ chạy khi người dùng bấm. Không phụ thuộc LCL. }
unit tnk_netinfo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_net, tnk_scan, tnk_host;

type
  TNiLevel = (nlOk, nlInfo, nlWarn, nlRisk);

  TNiRow = record
    Key, Value: string;
    Level: TNiLevel;
    Mono: Boolean;            // IP / MAC – chữ đều
  end;

  TNiSection = record
    Code, Title, Icon: string;
    Rows: array of TNiRow;
  end;

  TNiFinding = record
    Level: TNiLevel;
    Title, Advice: string;
  end;

  TIgdMap = record
    ExtPort, IntPort: Integer;
    Proto, Client, Desc: string;
  end;

  { router hỗ trợ UPnP Internet Gateway Device (IGD) }
  TIgdInfo = record
    Found: Boolean;
    Model, Maker, ConnType, Status, WanIp, Error: string;
    Maps: array of TIgdMap;   // cổng router đang mở qua UPnP (đọc, không sửa)
    MapsKnown: Boolean;
  end;

  TNetSummary = class
  public
    When: TDateTime;
    Sections: array of TNiSection;
    Findings: array of TNiFinding;
    Subnet, Gateway, WanIp, PublicIp, NatType, NatNote: string;
    Online: Boolean;          // đã kiểm tra phần Internet (IP công cộng)
    function ToText: string;
    function ToJson: TJSONObject;
  end;

{ hỏi router qua UPnP IGD (SSDP + SOAP GetExternalIPAddress + danh sách cổng UPnP) – chỉ trong mạng nội bộ }
function QueryIgd(Gw: TIPv4; Stop: PBoolean): TIgdInfo;
{ dựng tổng quan từ thông tin máy + kết quả quét (Devs có thể rỗng) + IGD + IP công cộng ('' = chưa kiểm tra) }
function BuildNetSummary(H: THostInfo; const Devs: TDeviceArray; const Igd: TIgdInfo; const PubIp: string): TNetSummary;
{ thu thập đủ (luồng nền): IGD luôn hỏi (nội bộ); IP công cộng chỉ khi Online }
function CollectNetSummary(H: THostInfo; const Devs: TDeviceArray; Online: Boolean; Stop: PBoolean): TNetSummary;
function DemoIgd: TIgdInfo;
function NiLevelText(L: TNiLevel): string;
{ phân loại NAT theo IP của máy, IP WAN của router, IP công cộng }
function ClassifyNat(const LocalIp, WanIp, PubIp: string; out Note: string): string;
{ nhà cung cấp DNS công cộng quen thuộc ('' nếu không nhận ra) }
function DnsProvider(const Ip: string): string;
{ đệm phải theo số ký tự UTF-8 – cột thẳng hàng khi có chữ tiếng Việt }
function PadU(const V: string; W: Integer): string;

implementation

uses
  StrUtils, Math, tnk_i18n, tnk_sock, tnk_discover, tnk_webtools, tnk_ports, tnk_oui;

{ ---------- tiện ích ---------- }

function PadU(const V: string; W: Integer): string;
var
  i, n: Integer;
begin
  n := 0;
  for i := 1 to Length(V) do
    if (Ord(V[i]) and $C0) <> $80 then
      Inc(n);
  Result := V;
  if n < W then
    Result := Result + StringOfChar(' ', W - n);
end;

function NiLevelText(L: TNiLevel): string;
begin
  case L of
    nlOk: Result := _('Tốt');
    nlInfo: Result := _('Thông tin');
    nlWarn: Result := _('Cần chú ý');
  else
    Result := _('Rủi ro');
  end;
end;

function IsCgnat(A: TIPv4): Boolean;
begin
  // 100.64.0.0/10 – RFC 6598 (Carrier-Grade NAT)
  Result := (A shr 22) = ((100 shl 2) or 1);
end;

function DnsProvider(const Ip: string): string;
const
  P: array[0..17, 0..1] of string = (  {noi18n}
    ('1.1.1.1', 'Cloudflare'), ('1.0.0.1', 'Cloudflare'), ('1.1.1.3', 'Cloudflare Family'), ('1.0.0.3', 'Cloudflare Family'),  {noi18n}
    ('8.8.8.8', 'Google'), ('8.8.4.4', 'Google'), ('9.9.9.9', 'Quad9'), ('149.112.112.112', 'Quad9'),  {noi18n}
    ('94.140.14.14', 'AdGuard'), ('94.140.15.15', 'AdGuard'), ('208.67.222.222', 'OpenDNS'), ('208.67.220.220', 'OpenDNS'),  {noi18n}
    ('2606:4700:4700::1111', 'Cloudflare'), ('2001:4860:4860::8888', 'Google'), ('2001:4860:4860::8844', 'Google'),  {noi18n}
    ('76.76.2.0', 'Control D'), ('185.228.168.9', 'CleanBrowsing'), ('4.2.2.2', 'Level3'));  {noi18n}
var
  i: Integer;
begin
  for i := 0 to High(P) do
    if SameText(P[i, 0], Ip) then
      Exit(P[i, 1]);
  Result := '';
end;

function ClassifyNat(const LocalIp, WanIp, PubIp: string; out Note: string): string;
var
  l, w, p: TIPv4;
  hasL, hasW, hasP: Boolean;
begin
  Note := '';
  hasL := StrToIp(LocalIp, l);
  hasW := StrToIp(WanIp, w);
  hasP := StrToIp(PubIp, p);
  if hasL and not IsPrivateIp(l) and not IsCgnat(l) then
  begin
    Note := _('Máy này có IP công cộng trực tiếp – mọi cổng mở đều lộ ra Internet, cần tường lửa chặt.');
    Exit(_('Không NAT (IP công cộng trên máy)'));
  end;
  if hasW then
  begin
    if IsCgnat(w) then
    begin
      Note := _('Nhà mạng dùng NAT dùng chung (RFC 6598, 100.64.0.0/10): không mở cổng (port forwarding) từ Internet vào được – cần IP tĩnh / IP công cộng từ nhà mạng, hoặc dùng VPN / tunnel.');
      Exit('CGNAT');  {noi18n}
    end;
    if IsPrivateIp(w) then
    begin
      Note := _('Router này nằm sau một router / modem khác (IP WAN là IP nội bộ): mở cổng phải làm ở cả hai, nên chuyển modem nhà mạng sang chế độ bridge.');
      Exit(_('NAT kép (double NAT)'));
    end;
    if hasP and (w <> p) then
    begin
      Note := _('IP WAN của router khác IP công cộng – nhà mạng còn một lớp NAT phía trên (CGNAT) hoặc có proxy / VPN.');
      Exit(_('NAT nhiều lớp (phía nhà mạng)'));
    end;
    Note := _('Router giữ IP công cộng – mở cổng (port forwarding) thực hiện được trên router này.');
    Exit(_('NAT một lớp'));
  end;
  if hasP then
  begin
    Note := _('Router không trả lời UPnP nên chưa biết có NAT kép / CGNAT hay không – xem IP WAN trong trang quản trị router.');
    Exit(_('NAT (chưa rõ số lớp)'));
  end;
  Note := _('Chưa đủ dữ liệu – bật kiểm tra Internet hoặc UPnP trên router để biết.');
  Result := _('Chưa xác định');
end;

{ ---------- UPnP IGD ---------- }

function ResolveUrl(const Base, Rel: string): string;
var
  k: Integer;
begin
  if StartsText('http://', Rel) then
    Exit(Rel);
  k := PosEx('/', Base, 8);
  if k = 0 then
    k := Length(Base) + 1;
  if (Rel <> '') and (Rel[1] = '/') then
    Result := Copy(Base, 1, k - 1) + Rel
  else
    Result := Copy(Base, 1, k - 1) + '/' + Rel;
end;

{ tìm <service> có serviceType chứa Kind, trả controlURL + serviceType đầy đủ }
function FindService(const Xml, Kind: string; out Ctrl, SType: string): Boolean;
var
  low, blk: string;
  p, e: Integer;
begin
  Result := False;
  low := LowerCase(Xml);
  p := 1;
  while True do
  begin
    p := PosEx('<service>', low, p);
    if p = 0 then
      Exit;
    e := PosEx('</service>', low, p);
    if e = 0 then
      Exit;
    blk := Copy(Xml, p, e - p + 10);
    SType := XmlTag(blk, LowerCase(blk), 'serviceType');
    if Pos(LowerCase(Kind), LowerCase(SType)) > 0 then
    begin
      Ctrl := XmlTag(blk, LowerCase(blk), 'controlURL');
      Exit(Ctrl <> '');
    end;
    p := e + 10;
  end;
end;

{ gọi một hành động SOAP (không tham số hoặc tham số dạng XML sẵn); trả thân trả lời, '' nếu lỗi }
function SoapCall(const Url, SType, Action, ArgsXml: string; out Fault: string): string;
var
  ip: TIPv4;
  port: Word;
  hp, path, body, req, resp: string;
  sk: TSock;
  k: Integer;
begin
  Result := '';
  Fault := '';
  if not ParseHttpUrl(Url, ip, port, hp, path) or not IsPrivateIp(ip) then
    Exit;
  body := '<?xml version="1.0"?>' +  {noi18n}
    '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">' +  {noi18n}
    '<s:Body><u:' + Action + ' xmlns:u="' + SType + '">' + ArgsXml + '</u:' + Action + '></s:Body></s:Envelope>';  {noi18n}
  req := 'POST ' + path + ' HTTP/1.0'#13#10 + 'Host: ' + hp + #13#10 +  {noi18n}
    'Content-Type: text/xml; charset="utf-8"'#13#10 +  {noi18n}
    'SOAPAction: "' + SType + '#' + Action + '"'#13#10 +  {noi18n}
    'User-Agent: tNetKit UPnP/1.1'#13#10 + 'Content-Length: ' + IntToStr(Length(body)) + #13#10 +  {noi18n}
    'Connection: close'#13#10#13#10 + body;  {noi18n}
  sk := SockConnect(ip, port, 1500);
  if sk = BAD_SOCK then
    Exit;
  try
    if not SockSendAll(sk, req) then
      Exit;
    resp := SockRecv(sk, 2500, 64 * 1024);
  finally
    SockClose(sk);
  end;
  k := Pos(#13#10#13#10, resp);
  if k = 0 then
    Exit;
  if Pos(' 200', Copy(resp, 1, Pos(#10, resp))) = 0 then
  begin
    Fault := XmlTag(resp, LowerCase(resp), 'errorDescription');
    if Fault = '' then
      Fault := Trim(Copy(resp, 1, Pos(#10, resp)));
    Exit;
  end;
  Result := Copy(resp, k + 4, MaxInt);
end;

function QueryIgd(Gw: TIPv4; Stop: PBoolean): TIgdInfo;
var
  list: TSsdpArray;
  i, n: Integer;
  loc, xml, ctrl, stype, r, fault, low: string;
  m: TIgdMap;
begin
  Result := Default(TIgdInfo);
  list := SsdpDiscover(2000, Stop);
  loc := '';
  for i := 0 to High(list) do
    if (list[i].Ip = Gw) and (list[i].Location <> '') then
    begin
      if (loc = '') or (Pos('InternetGateway', list[i].Services) > 0) or (Pos('WAN', list[i].Services) > 0) then  {noi18n}
      begin
        loc := list[i].Location;
        Result.Model := Trim(list[i].ModelName + ' ' + list[i].ModelNumber);
        Result.Maker := list[i].Manufacturer;
        if Result.Model = '' then
          Result.Model := list[i].FriendlyName;
      end;
    end;
  if loc = '' then
  begin
    Result.Error := _('Router không trả lời UPnP (đã tắt hoặc không hỗ trợ).');
    Exit;
  end;
  xml := HttpGet(loc, 2500);
  if xml = '' then
  begin
    Result.Error := _('Không đọc được mô tả UPnP của router.');
    Exit;
  end;
  if not FindService(xml, 'WANIPConnection', ctrl, stype) and not FindService(xml, 'WANPPPConnection', ctrl, stype) then  {noi18n}
  begin
    Result.Error := _('Router có UPnP nhưng không có dịch vụ WAN (không phải Internet Gateway).');
    Exit;
  end;
  Result.Found := True;
  if Pos('PPP', stype) > 0 then  {noi18n}
    Result.ConnType := 'PPPoE'  {noi18n}
  else
    Result.ConnType := 'IP';  {noi18n}
  ctrl := ResolveUrl(loc, ctrl);
  r := SoapCall(ctrl, stype, 'GetExternalIPAddress', '', fault);  {noi18n}
  if r <> '' then
    Result.WanIp := XmlTag(r, LowerCase(r), 'NewExternalIPAddress')  {noi18n}
  else
    Result.Error := fault;
  r := SoapCall(ctrl, stype, 'GetStatusInfo', '', fault);  {noi18n}
  if r <> '' then
    Result.Status := XmlTag(r, LowerCase(r), 'NewConnectionStatus');  {noi18n}
  // danh sách cổng mở qua UPnP (tối đa 64 mục)
  n := 0;
  while n < 64 do
  begin
    if (Stop <> nil) and Stop^ then
      Break;
    r := SoapCall(ctrl, stype, 'GetGenericPortMappingEntry',  {noi18n}
      '<NewPortMappingIndex>' + IntToStr(n) + '</NewPortMappingIndex>', fault);  {noi18n}
    if r = '' then
    begin
      Result.MapsKnown := (n > 0) or (fault <> '');
      Break;
    end;
    low := LowerCase(r);
    m.ExtPort := StrToIntDef(XmlTag(r, low, 'NewExternalPort'), 0);  {noi18n}
    m.IntPort := StrToIntDef(XmlTag(r, low, 'NewInternalPort'), 0);  {noi18n}
    m.Proto := XmlTag(r, low, 'NewProtocol');  {noi18n}
    m.Client := XmlTag(r, low, 'NewInternalClient');  {noi18n}
    m.Desc := XmlTag(r, low, 'NewPortMappingDescription');  {noi18n}
    SetLength(Result.Maps, Length(Result.Maps) + 1);
    Result.Maps[High(Result.Maps)] := m;
    Inc(n);
    Result.MapsKnown := True;
  end;
end;

function DemoIgd: TIgdInfo;
begin
  Result := Default(TIgdInfo);
  Result.Found := True;
  Result.Model := 'Archer AX55';  {noi18n}
  Result.Maker := 'TP-Link';  {noi18n}
  Result.ConnType := 'PPPoE';  {noi18n}
  Result.Status := 'Connected';  {noi18n}
  Result.WanIp := '100.71.12.34';  {noi18n}
  Result.MapsKnown := True;
  SetLength(Result.Maps, 2);
  Result.Maps[0].ExtPort := 37777;
  Result.Maps[0].IntPort := 37777;
  Result.Maps[0].Proto := 'TCP';  {noi18n}
  Result.Maps[0].Client := '192.168.1.32';  {noi18n}
  Result.Maps[0].Desc := 'DVR';  {noi18n}
  Result.Maps[1].ExtPort := 3074;
  Result.Maps[1].IntPort := 3074;
  Result.Maps[1].Proto := 'UDP';  {noi18n}
  Result.Maps[1].Client := '192.168.1.77';  {noi18n}
  Result.Maps[1].Desc := 'Xbox';  {noi18n}
end;

{ ---------- dựng tổng quan ---------- }

type
  TBuilder = class
    S: TNetSummary;
    Cur: Integer;
    procedure Sec(const Code, Title, Icon: string);
    procedure Row(const K, V: string; L: TNiLevel = nlInfo; Mono: Boolean = False);
    procedure Find(L: TNiLevel; const T, A: string);
  end;

procedure TBuilder.Sec(const Code, Title, Icon: string);
begin
  SetLength(S.Sections, Length(S.Sections) + 1);
  Cur := High(S.Sections);
  S.Sections[Cur].Code := Code;
  S.Sections[Cur].Title := Title;
  S.Sections[Cur].Icon := Icon;
end;

procedure TBuilder.Row(const K, V: string; L: TNiLevel; Mono: Boolean);
var
  n: Integer;
begin
  if V = '' then
    Exit;
  n := Length(S.Sections[Cur].Rows);
  SetLength(S.Sections[Cur].Rows, n + 1);
  S.Sections[Cur].Rows[n].Key := K;
  S.Sections[Cur].Rows[n].Value := V;
  S.Sections[Cur].Rows[n].Level := L;
  S.Sections[Cur].Rows[n].Mono := Mono;
end;

procedure TBuilder.Find(L: TNiLevel; const T, A: string);
var
  n: Integer;
begin
  n := Length(S.Findings);
  SetLength(S.Findings, n + 1);
  S.Findings[n].Level := L;
  S.Findings[n].Title := T;
  S.Findings[n].Advice := A;
end;

function JoinA(const A: TStringArray; const Sep: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
  begin
    if i > 0 then
      Result := Result + Sep;
    Result := Result + A[i];
  end;
end;

function FindDev(const Devs: TDeviceArray; Ip: TIPv4): TDevice;
var
  i: Integer;
begin
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and (Devs[i].Ip = Ip) then
      Exit(Devs[i]);
  Result := nil;
end;

procedure AddLan(B: TBuilder; A: THostAdapter; const Devs: TDeviceArray);
var
  ip: TIPv4;
  pre, alive, i: Integer;
  info: TSubnetInfo;
  err, kindTxt: string;
  lv: TNiLevel;
begin
  B.Sec('lan', _('Mạng cục bộ (LAN)'), 'network');  {noi18n}
  if (A = nil) or not A.FirstIp4(ip, pre) then
  begin
    B.Row(_('Trạng thái'), _('Máy chưa có địa chỉ IPv4.'), nlRisk);
    Exit;
  end;
  if not CalcSubnet(IpToStr(ip) + '/' + IntToStr(pre), info, err) then
    Exit;
  B.S.Subnet := IpToStr(info.Network) + '/' + IntToStr(info.Prefix);
  B.Row(_('Dải mạng (subnet)'), B.S.Subnet, nlInfo, True);
  B.Row(_('Mặt nạ mạng'), IpToStr(info.Mask), nlInfo, True);
  B.Row(_('Địa chỉ dùng được'), Format('%s – %s (%d)', [IpToStr(info.First), IpToStr(info.Last), info.Hosts]), nlInfo, True);  {noi18n}
  B.Row(_('Địa chỉ quảng bá'), IpToStr(info.Broadcast), nlInfo, True);
  lv := nlInfo;
  if IsCgnat(ip) then
    kindTxt := _('Dải NAT nhà mạng (RFC 6598)')
  else if IsPrivateIp(ip) then
    kindTxt := _('Dải riêng (RFC 1918)')
  else
  begin
    kindTxt := _('Dải công cộng – lộ ra Internet');
    lv := nlWarn;
  end;
  B.Row(_('Loại dải'), kindTxt, lv);
  B.Row(_('Máy này'), IpToStr(ip), nlInfo, True);
  if Length(Devs) > 0 then
  begin
    alive := 0;
    for i := 0 to High(Devs) do
      if (Devs[i] <> nil) and Devs[i].Alive then
        Inc(alive);
    B.Row(_('Thiết bị đang bật'), Format(_('%d / %d địa chỉ'), [alive, info.Hosts]));
    if (info.Hosts > 0) and (alive * 100 div Max(1, info.Hosts) >= 80) then
      B.Find(nlWarn, Format(_('Dải %s sắp hết địa chỉ (%d%% đang dùng).'), [B.S.Subnet, alive * 100 div info.Hosts]),
        _('Mở rộng dải (VD /23), rút ngắn thời gian thuê DHCP, hoặc tách khách / IoT sang VLAN riêng.'));
  end;
end;

procedure AddNic(B: TBuilder; A: THostAdapter);
var
  t: string;
  lv: TNiLevel;
begin
  B.Sec('nic', _('Card mạng đang dùng'), 'ethernet-port');  {noi18n}
  if A = nil then
  begin
    B.Row(_('Trạng thái'), _('Không có card mạng nào ra được mạng.'), nlRisk);
    Exit;
  end;
  B.Row(_('Tên'), A.Name + ' · ' + A.KindText);
  B.Row(_('Phần cứng'), A.Desc);
  B.Row('MAC', A.Mac, nlInfo, True);  {noi18n}
  t := SpeedText(A.SpeedBps);
  if A.Duplex = 1 then
    t := t + ' · ' + _('song công (full duplex)')
  else if A.Duplex = 0 then
    t := t + ' · ' + _('bán song công (half duplex)');
  lv := nlInfo;
  if (A.Kind = akEthernet) and (A.SpeedBps > 0) and (A.SpeedBps < 1000000000) then
  begin
    lv := nlWarn;
    B.Find(nlWarn, Format(_('Card %s chỉ chạy %s.'), [A.Name, SpeedText(A.SpeedBps)]),
      _('Card và switch hỗ trợ 1 Gbps thì kiểm tra dây (Cat5e / Cat6, đủ 8 sợi), đầu bấm, cổng switch.'));
  end;
  if A.Duplex = 0 then
  begin
    lv := nlWarn;
    B.Find(nlWarn, _('Card mạng đang chạy bán song công (half duplex).'),
      _('Thường do lệch cấu hình tốc độ / song công với switch – để cả hai bên tự động (Auto negotiation).'));
  end;
  B.Row(_('Tốc độ liên kết'), t, lv);
  if A.Mtu > 0 then
    B.Row('MTU', IntToStr(A.Mtu));  {noi18n}
  if A.Dhcp = 1 then
  begin
    B.Row(_('Cấp địa chỉ'), _('Tự động (DHCP)'));
    B.Row(_('Máy chủ DHCP'), A.DhcpServer, nlInfo, True);
    B.Row(_('Hết hạn thuê'), A.LeaseExpires);
  end
  else if A.Dhcp = 0 then
    B.Row(_('Cấp địa chỉ'), _('IP tĩnh (đặt tay)'));
  if A.Kind = akWifi then
  begin
    B.Row('SSID', A.Ssid);  {noi18n}
    if A.Channel > 0 then
      B.Row(_('Kênh · băng tần'), Format('%d · %s', [A.Channel, WifiBand(A.Channel)]));  {noi18n}
    if A.Signal >= 0 then
    begin
      lv := nlOk;
      if A.Signal < 40 then
      begin
        lv := nlWarn;
        B.Find(nlWarn, Format(_('Sóng Wi-Fi yếu (%d%%).'), [A.Signal]),
          _('Đến gần bộ phát, bỏ vật cản, thêm bộ phát Mesh / Access Point, hoặc dùng băng 5 GHz ở gần.'));
      end;
      B.Row(_('Cường độ sóng'), IntToStr(A.Signal) + '%', lv);
    end;
    if A.WifiStd <> '' then
      B.Row(_('Chuẩn Wi-Fi'), A.WifiStd);
    if A.WifiAuth <> '' then
    begin
      lv := nlOk;
      t := LowerCase(A.WifiAuth);
      if (Pos('open', t) > 0) or (Pos('wep', t) > 0) or (t = 'none') then  {noi18n}
      begin
        lv := nlRisk;
        B.Find(nlRisk, Format(_('Wi-Fi "%s" không mã hóa / mã hóa WEP.'), [A.Ssid]),
          _('Đổi sang WPA2-AES hoặc WPA3 trên bộ phát; không dùng mạng mở cho dữ liệu công ty.'));
      end
      else if (Pos('wpa3', t) = 0) and (Pos('wpa2', t) = 0) then  {noi18n}
      begin
        lv := nlWarn;
        B.Find(nlWarn, Format(_('Wi-Fi "%s" dùng chuẩn bảo mật cũ (%s).'), [A.Ssid, A.WifiAuth]),
          _('Chuyển sang WPA2-AES hoặc WPA3; tắt TKIP và WPS trên bộ phát.'));
      end;
      B.Row(_('Bảo mật Wi-Fi'), Trim(A.WifiAuth + ' ' + A.WifiCipher), lv);
    end;
  end;
  if A.Problem > 0 then
  begin
    B.Row(_('Lỗi thiết bị'), ProblemText(A.Problem), nlRisk);
    B.Find(nlRisk, Format(_('Card %s báo lỗi thiết bị.'), [A.Name]), ProblemFix(A.Problem));
  end;
end;

procedure AddRouter(B: TBuilder; A: THostAdapter; const Devs: TDeviceArray; const Igd: TIgdInfo);
var
  gw: TIPv4;
  d: TDevice;
  i, routers: Integer;
  t: string;
begin
  B.Sec('router', _('Router / gateway'), 'router');  {noi18n}
  if (A = nil) or not A.HasGateway or not StrToIp(A.Gateways[0], gw) then
  begin
    B.Row(_('Gateway'), _('Chưa có – máy không ra được mạng khác / Internet.'), nlRisk);
    B.Find(nlRisk, _('Card mạng chưa có gateway mặc định.'),
      _('Kiểm tra DHCP trên router, hoặc nhập gateway khi đặt IP tĩnh (thường là .1 hoặc .254 của dải).'));
    Exit;
  end;
  B.S.Gateway := IpToStr(gw);
  B.Row(_('Địa chỉ'), B.S.Gateway, nlInfo, True);
  if Length(A.Gateways) > 1 then
    B.Row(_('Gateway khác'), JoinA(Copy(A.Gateways, 1, MaxInt), ', '), nlWarn, True);
  d := FindDev(Devs, gw);
  if d <> nil then
  begin
    if d.Mac <> '' then
    begin
      t := d.Mac;
      if d.Vendor <> '' then
        t := t + '  ' + d.Vendor;
      B.Row('MAC', t, nlInfo, True);  {noi18n}
    end;
    B.Row(_('Tên'), d.DisplayName);
    if Length(d.Ports) > 0 then
      B.Row(_('Cổng mở'), d.PortsText(16), nlInfo, True);
    if d.HasPort(23) then
      B.Find(nlRisk, _('Router mở Telnet (cổng 23) – mật khẩu đi dạng chữ thường.'),
        _('Tắt Telnet trong trang quản trị router, dùng SSH hoặc giao diện web HTTPS.'));
    if d.HasPort(80) and not d.HasPort(443) then
      B.Find(nlWarn, _('Trang quản trị router chỉ có HTTP (không mã hóa).'),
        _('Bật HTTPS cho trang quản trị nếu router hỗ trợ; đổi mật khẩu mặc định; tắt quản trị từ WAN.'));
  end;
  if Igd.Found then
  begin
    B.Row(_('Model (UPnP)'), Trim(Igd.Maker + ' ' + Igd.Model));
    B.Row(_('Kết nối WAN'), Trim(Igd.ConnType + ' · ' + Igd.Status));
  end;
  routers := 0;
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and Devs[i].Alive and (Devs[i].Kind = dkRouter) and (Devs[i].Ip <> gw) then
      Inc(routers);
  if routers > 0 then
  begin
    B.Row(_('Router / bộ phát khác'), IntToStr(routers), nlWarn);
    B.Find(nlInfo, Format(_('Có thêm %d router / bộ phát trong dải ngoài gateway.'), [routers]),
      _('Nếu là bộ phát Wi-Fi phụ: đặt chế độ Access Point / Bridge (tắt DHCP) để tránh NAT kép và hai máy chủ DHCP.'));
  end;
end;

procedure AddDns(B: TBuilder; A: THostAdapter; H: THostInfo);
var
  i: Integer;
  t, prov: string;
  v: TIPv4;
  dns: TStringArray;
begin
  B.Sec('dns', 'DNS', 'globe');  {noi18n}
  if A <> nil then
    dns := A.Dns
  else
    dns := nil;
  if Length(dns) = 0 then
  begin
    B.Row(_('Máy chủ DNS'), _('Không có'), nlRisk);
    B.Find(nlRisk, _('Không có máy chủ DNS – không mở được trang web theo tên.'),
      _('Để DNS tự động (DHCP) hoặc nhập DNS công cộng (1.1.1.1, 8.8.8.8).'));
    Exit;
  end;
  for i := 0 to High(dns) do
  begin
    prov := DnsProvider(dns[i]);
    if prov <> '' then
      t := prov + ' ' + _('(DNS công cộng)')
    else if (A <> nil) and (Length(A.Gateways) > 0) and (dns[i] = A.Gateways[0]) then
      t := _('router (chuyển tiếp DNS)')
    else if StrToIp(dns[i], v) and IsPrivateIp(v) then
      t := _('máy chủ DNS nội bộ')
    else
      t := _('nhà mạng / khác');
    B.Row(Format(_('DNS %d'), [i + 1]), dns[i] + '  ·  ' + t, nlInfo, True);
  end;
  if (A <> nil) and (A.DnsSuffix <> '') then
    B.Row(_('Hậu tố DNS'), A.DnsSuffix);
  if (H <> nil) and (H.Domain <> '') then
    B.Row(_('Miền (domain)'), H.Domain);
  if Length(dns) = 1 then
    B.Find(nlInfo, _('Chỉ có 1 máy chủ DNS.'),
      _('Thêm DNS dự phòng để không mất phân giải tên khi máy chủ đầu lỗi.'));
end;

procedure AddInternet(B: TBuilder; A: THostAdapter; const Igd: TIgdInfo; const PubIp: string);
var
  ip: TIPv4;
  pre, i: Integer;
  note, nat, t: string;
  lv: TNiLevel;
begin
  B.Sec('wan', _('Internet & NAT'), 'cloud');  {noi18n}
  if (A <> nil) and A.FirstIp4(ip, pre) then
    t := IpToStr(ip)
  else
    t := '';
  B.S.WanIp := Igd.WanIp;
  B.S.PublicIp := PubIp;
  if (A <> nil) and (A.Connectivity <> '') then
    B.Row(_('Kết nối (Windows)'), A.Connectivity);
  if Igd.WanIp <> '' then
    B.Row(_('IP WAN của router'), Igd.WanIp, nlInfo, True);
  if PubIp <> '' then
    B.Row(_('IP công cộng'), PubIp, nlInfo, True)
  else
    B.Row(_('IP công cộng'), _('chưa kiểm tra (bấm Kiểm tra Internet)'));
  nat := ClassifyNat(t, Igd.WanIp, PubIp, note);
  B.S.NatType := nat;
  B.S.NatNote := note;
  lv := nlInfo;
  if (nat = 'CGNAT') or (Pos(_('NAT kép'), nat) > 0) then  {noi18n}
    lv := nlWarn;
  B.Row(_('Kiểu NAT'), nat, lv);
  if lv = nlWarn then
    B.Find(nlWarn, Format(_('Mạng đang qua %s.'), [nat]), note);
  if Igd.Found then
  begin
    B.Row('UPnP', _('Đang bật trên router'), nlWarn);  {noi18n}
    if Igd.MapsKnown then
    begin
      if Length(Igd.Maps) > 0 then
        lv := nlWarn
      else
        lv := nlOk;
      B.Row(_('Cổng mở qua UPnP'), IntToStr(Length(Igd.Maps)), lv);
      for i := 0 to Min(High(Igd.Maps), 9) do
        B.Row('  ' + Igd.Maps[i].Proto + ' ' + IntToStr(Igd.Maps[i].ExtPort),
          Format('→ %s:%d  %s', [Igd.Maps[i].Client, Igd.Maps[i].IntPort, Igd.Maps[i].Desc]), nlWarn, True);  {noi18n}
    end;
    if Length(Igd.Maps) > 0 then
      B.Find(nlWarn, Format(_('Router đang mở %d cổng ra Internet qua UPnP.'), [Length(Igd.Maps)]),
        _('Ứng dụng / thiết bị (camera, đầu ghi, máy chơi game) tự mở cổng – xem danh sách, tắt UPnP nếu không cần, đổi mật khẩu thiết bị được mở.'))
    else
      B.Find(nlInfo, _('UPnP đang bật trên router.'),
        _('Tiện cho game / gọi video nhưng cho phép thiết bị tự mở cổng ra Internet – tắt nếu mạng công ty không cần.'));
  end
  else if Igd.Error <> '' then
    B.Row('UPnP', Igd.Error);  {noi18n}
end;

function IfThenLevel(Ok: Boolean): TNiLevel;
begin
  if Ok then
    Result := nlOk
  else
    Result := nlRisk;
end;

procedure AddSecurity(B: TBuilder; A: THostAdapter; H: THostInfo);
var
  i, offN: Integer;
  t, prof: string;
  lv: TNiLevel;
begin
  B.Sec('sec', _('Tường lửa & cấu hình'), 'shield');  {noi18n}
  if H = nil then
    Exit;
  if (A <> nil) and (A.Profile <> '') then
  begin
    prof := A.Profile;
    lv := nlInfo;
    if SameText(prof, 'Public') then  {noi18n}
    begin
      t := _('Công cộng (Public) – chặn chia sẻ & tìm thiết bị');
      if (A.Kind = akEthernet) or (A.Dhcp = 0) then
      begin
        lv := nlWarn;
        B.Find(nlWarn, Format(_('Mạng "%s" đang để hồ sơ Công cộng (Public).'), [A.ProfileName]),
          _('Mạng công ty / gia đình tin cậy: đổi sang Riêng tư (Private) để thấy máy in, ổ chia sẻ. Wi-Fi quán cà phê / khách sạn: giữ Công cộng.'));
      end;
    end
    else if SameText(prof, 'Private') then  {noi18n}
      t := _('Riêng tư (Private)')
    else if Pos('Domain', prof) > 0 then  {noi18n}
      t := _('Miền (Domain) – do quản trị công ty đặt')
    else
      t := prof;
    B.Row(_('Hồ sơ mạng'), Trim(A.ProfileName + ' · ' + t), lv);
  end;
  offN := 0;
  for i := 0 to High(H.Firewall) do
  begin
    if SameText(H.Firewall[i].Enabled, 'True') then  {noi18n}
      t := _('bật')
    else
    begin
      t := _('TẮT');
      Inc(offN);
    end;
    B.Row(_('Tường lửa') + ' ' + H.Firewall[i].Name, t, IfThenLevel(SameText(H.Firewall[i].Enabled, 'True')));  {noi18n}
  end;
  if offN > 0 then
    B.Find(nlRisk, Format(_('Tường lửa Windows tắt ở %d hồ sơ.'), [offN]),
      _('Bật lại tường lửa (trừ khi đã có tường lửa khác quản lý tập trung).'));
  B.Row(_('Phần mềm bảo vệ'), H.FwProducts);
  if H.FwService <> '' then
    B.Row(_('Tường lửa (Linux)'), H.FwService);
  if SameText(H.Smb1, 'True') then  {noi18n}
  begin
    B.Row('SMBv1', _('BẬT'), nlRisk);  {noi18n}
    B.Find(nlRisk, _('Giao thức SMBv1 đang bật (lỗ hổng WannaCry / EternalBlue).'),
      _('Tắt SMBv1: Windows Features › bỏ chọn "SMB 1.0/CIFS File Sharing Support".'));
  end
  else if SameText(H.Smb1, 'False') then  {noi18n}
    B.Row('SMBv1', _('tắt'), nlOk);  {noi18n}
  if H.Proxy <> '' then
    B.Row('Proxy', H.Proxy, nlInfo, True);  {noi18n}
  if H.ProxyPac <> '' then
    B.Row(_('Proxy tự động (PAC)'), H.ProxyPac, nlInfo, True);
  for i := 0 to High(H.Vpns) do
    B.Row('VPN ' + H.Vpns[i].Name, Trim(H.Vpns[i].Status + ' · ' + H.Vpns[i].Server), nlInfo);  {noi18n}
  for i := 0 to High(H.Adapters) do
    if (H.Adapters[i].Kind = akVpn) and (H.Adapters[i].State = asUp) then
    begin
      B.Row(_('Card VPN đang kết nối'), H.Adapters[i].Name + ' · ' + JoinA(H.Adapters[i].Ipv4, ', '), nlInfo);
      if H.Adapters[i].HasGateway then
        B.Find(nlInfo, Format(_('VPN "%s" đang kết nối và có gateway riêng.'), [H.Adapters[i].Name]),
          _('Có thể toàn bộ lưu lượng đi qua VPN (full tunnel) – kết quả đo tốc độ / IP công cộng là của VPN.'));
    end;
end;

procedure AddIpv6(B: TBuilder; A: THostAdapter);
var
  i, glob: Integer;
  t: string;
begin
  B.Sec('ipv6', 'IPv6', 'binary');  {noi18n}
  if (A = nil) or (Length(A.Ipv6) = 0) then
  begin
    B.Row(_('Trạng thái'), _('Không có địa chỉ IPv6'));
    Exit;
  end;
  glob := 0;
  for i := 0 to High(A.Ipv6) do
  begin
    t := LowerCase(A.Ipv6[i]);
    if StartsStr('fe80', t) then
      B.Row(_('Liên kết nội bộ'), A.Ipv6[i], nlInfo, True)
    else if StartsStr('fd', t) or StartsStr('fc', t) then
      B.Row(_('Nội bộ (ULA)'), A.Ipv6[i], nlInfo, True)
    else
    begin
      Inc(glob);
      B.Row(_('Toàn cầu'), A.Ipv6[i], nlInfo, True);
    end;
  end;
  if Length(A.Gateways6) > 0 then
    B.Row('Gateway IPv6', A.Gateways6[0], nlInfo, True);  {noi18n}
  if glob > 0 then
    B.Find(nlInfo, _('Máy có IPv6 toàn cầu – kết nối IPv6 không qua NAT.'),
      _('Tường lửa máy / router phải chặn kết nối IPv6 chiều vào; quét cổng chỉ IPv4 sẽ không thấy dịch vụ mở qua IPv6.'));
end;

procedure AddServices(B: TBuilder; const Devs: TDeviceArray);
const
  WATCH: array[0..11] of Word = (21, 22, 23, 80, 443, 445, 3389, 5900, 1433, 3306, 9100, 554);
var
  cnt: array[TDevKind] of Integer;
  k: TDevKind;
  i, j, n, alive: Integer;
  t: string;
  lv: TNiLevel;
begin
  if Length(Devs) = 0 then
    Exit;
  B.Sec('svc', _('Thiết bị & dịch vụ trong mạng'), 'server');  {noi18n}
  for k := Low(TDevKind) to High(TDevKind) do
    cnt[k] := 0;
  alive := 0;
  for i := 0 to High(Devs) do
    if (Devs[i] <> nil) and Devs[i].Alive then
    begin
      Inc(cnt[Devs[i].Kind]);
      Inc(alive);
    end;
  t := '';
  for k := Low(TDevKind) to High(TDevKind) do
    if cnt[k] > 0 then
    begin
      if t <> '' then
        t := t + ' · ';
      if tnk_scan.KindName(k) <> '' then
        t := t + tnk_scan.KindName(k) + ' ' + IntToStr(cnt[k])
      else
        t := t + _('chưa rõ loại') + ' ' + IntToStr(cnt[k]);
    end;
  B.Row(_('Thiết bị'), Format('%d  (%s)', [alive, t]));  {noi18n}
  for j := 0 to High(WATCH) do
  begin
    n := 0;
    for i := 0 to High(Devs) do
      if (Devs[i] <> nil) and Devs[i].Alive and Devs[i].HasPort(WATCH[j]) then
        Inc(n);
    if n = 0 then
      Continue;
    lv := nlInfo;
    if PortRisk(WATCH[j]) = 2 then
      lv := nlRisk
    else if PortRisk(WATCH[j]) = 1 then
      lv := nlWarn;
    B.Row(Format('%s (%d)', [ServiceName(WATCH[j]), WATCH[j]]), Format(_('%d máy'), [n]), lv);  {noi18n}
    if WATCH[j] = 23 then
      B.Find(nlRisk, Format(_('%d máy mở Telnet (23).'), [n]),
        _('Telnet không mã hóa – tắt trên thiết bị, dùng SSH. Xem chi tiết ở thẻ An toàn.'))
    else if WATCH[j] = 21 then
      B.Find(nlWarn, Format(_('%d máy mở FTP (21).'), [n]),
        _('FTP gửi mật khẩu không mã hóa – chuyển sang SFTP / FTPS.'));
  end;
end;

function BuildNetSummary(H: THostInfo; const Devs: TDeviceArray; const Igd: TIgdInfo; const PubIp: string): TNetSummary;
var
  B: TBuilder;
  A: THostAdapter;
begin
  Result := TNetSummary.Create;
  Result.When := Now;
  Result.Online := PubIp <> '';
  B := TBuilder.Create;
  try
    B.S := Result;
    if H <> nil then
      A := H.Primary
    else
      A := nil;
    AddLan(B, A, Devs);
    AddNic(B, A);
    AddRouter(B, A, Devs, Igd);
    AddDns(B, A, H);
    AddInternet(B, A, Igd, PubIp);
    AddSecurity(B, A, H);
    AddIpv6(B, A);
    AddServices(B, Devs);
  finally
    B.Free;
  end;
end;

function CollectNetSummary(H: THostInfo; const Devs: TDeviceArray; Online: Boolean; Stop: PBoolean): TNetSummary;
var
  A: THostAdapter;
  gw: TIPv4;
  igd: TIgdInfo;
  pub, err: string;
begin
  igd := Default(TIgdInfo);
  A := H.Primary;
  if (A <> nil) and A.HasGateway and StrToIp(A.Gateways[0], gw) and IsPrivateIp(gw) then
    igd := QueryIgd(gw, Stop);
  pub := '';
  if Online and not PublicIp(pub, err) then
    pub := '';
  Result := BuildNetSummary(H, Devs, igd, pub);
  Result.Online := Online;
end;

{ ---------- xuất ---------- }

function TNetSummary.ToText: string;
const
  MARK: array[TNiLevel] of string = ('[OK]  ', '      ', '[!]   ', '[!!]  ');  {noi18n}
var
  sl: TStringList;
  i, j: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Tổng quan mạng') + ' · ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', When));  {noi18n}
    for i := 0 to High(Sections) do
    begin
      sl.Add('');
      sl.Add('== ' + Sections[i].Title + ' ==');  {noi18n}
      for j := 0 to High(Sections[i].Rows) do
        sl.Add(MARK[Sections[i].Rows[j].Level] + PadU(Sections[i].Rows[j].Key, 26) + Sections[i].Rows[j].Value);
    end;
    if Length(Findings) > 0 then
    begin
      sl.Add('');
      sl.Add('== ' + _('Phát hiện & khuyến nghị') + ' ==');  {noi18n}
      for i := 0 to High(Findings) do
      begin
        sl.Add('[' + NiLevelText(Findings[i].Level) + '] ' + Findings[i].Title);
        if Findings[i].Advice <> '' then
          sl.Add('      → ' + Findings[i].Advice);  {noi18n}
      end;
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function LevelCode(L: TNiLevel): string;
begin
  case L of
    nlOk: Result := 'ok';  {noi18n}
    nlInfo: Result := 'info';  {noi18n}
    nlWarn: Result := 'warn';  {noi18n}
  else
    Result := 'risk';  {noi18n}
  end;
end;

function TNetSummary.ToJson: TJSONObject;
var
  secs, rows, fs: TJSONArray;
  so, ro: TJSONObject;
  i, j: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('when', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', When));  {noi18n}
  Result.Add('subnet', Subnet);  {noi18n}
  Result.Add('gateway', Gateway);  {noi18n}
  Result.Add('wan_ip', WanIp);  {noi18n}
  Result.Add('public_ip', PublicIp);  {noi18n}
  Result.Add('nat', NatType);  {noi18n}
  Result.Add('nat_note', NatNote);  {noi18n}
  secs := TJSONArray.Create;
  for i := 0 to High(Sections) do
  begin
    so := TJSONObject.Create;
    so.Add('id', Sections[i].Code);  {noi18n}
    so.Add('title', Sections[i].Title);  {noi18n}
    rows := TJSONArray.Create;
    for j := 0 to High(Sections[i].Rows) do
    begin
      ro := TJSONObject.Create;
      ro.Add('key', Sections[i].Rows[j].Key);  {noi18n}
      ro.Add('value', Sections[i].Rows[j].Value);  {noi18n}
      ro.Add('level', LevelCode(Sections[i].Rows[j].Level));  {noi18n}
      rows.Add(ro);
    end;
    so.Add('rows', rows);  {noi18n}
    secs.Add(so);
  end;
  Result.Add('sections', secs);  {noi18n}
  fs := TJSONArray.Create;
  for i := 0 to High(Findings) do
  begin
    ro := TJSONObject.Create;
    ro.Add('level', LevelCode(Findings[i].Level));  {noi18n}
    ro.Add('title', Findings[i].Title);  {noi18n}
    ro.Add('advice', Findings[i].Advice);  {noi18n}
    fs.Add(ro);
  end;
  Result.Add('findings', fs);  {noi18n}
end;

end.
