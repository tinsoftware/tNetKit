{ tNetKit – nhận diện thiết bị trong mạng nội bộ, CHỈ ĐỌC (không đổi cấu hình, không dò mật khẩu):
  - SSDP / UPnP: M-SEARCH tới 239.255.255.250:1900, đọc XML mô tả thiết bị (tên, hãng, model);
  - mDNS / DNS-SD (Bonjour, Avahi): câu hỏi kiểu "legacy unicast" (cổng nguồn ngẫu nhiên, không chiếm 5353) tới 224.0.0.251:5353;
  - SNMP v2c: GET 6 OID nhóm system – chỉ dùng community người dùng nhập, KHÔNG thử community mặc định.
  Chỉ nhận trả lời từ địa chỉ nội bộ (IsPrivateIp). Mọi hàm chặn có giới hạn thời gian, hỏi Stop giữa các bước.
  Không phụ thuộc LCL. }
unit tnk_discover;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_types, tnk_net, tnk_dns;

type
  TSsdpDevice = record
    Ip: TIPv4;
    Location, Server, FriendlyName, Manufacturer, ModelName, ModelNumber, DeviceType: string;
    Services: string;     // loại thiết bị / dịch vụ rút gọn từ ST, VD "WANIPConnection:1, dial:1"
  end;
  TSsdpArray = array of TSsdpDevice;

  TMdnsDevice = record
    Ip: TIPv4;
    HostName, Services, Model: string;   // "may-in.local" · "_ipp._tcp, _http._tcp" · "HP LaserJet M404"
  end;
  TMdnsArray = array of TMdnsDevice;

  TSnmpSystem = record
    Descr, ObjectId, UpTime, Contact, Name, Location: string;
    UpTicks: Int64;       // sysUpTime gốc (1/100 giây); -1 nếu không có
  end;

{ SSDP: gửi M-SEARCH (ssdp:all) 2 lần, gom trả lời theo IP trong WaitMs, rồi đọc XML mô tả (LOCATION http:// tới IP nội bộ) }
function SsdpDiscover(WaitMs: Integer; Stop: PBoolean): TSsdpArray;
{ mDNS: hỏi _services._dns-sd._udp.local rồi hỏi tiếp các loại dịch vụ thấy được (≤ 20 loại, một gói) }
function MdnsDiscover(WaitMs: Integer; Stop: PBoolean): TMdnsArray;
{ tên .local của một máy: hỏi PTR <ip ngược>.in-addr.arpa thẳng tới ip:5353; '' nếu không trả lời }
function MdnsHostName(Ip: TIPv4; TimeoutMs: Integer): string;
{ SNMP v2c GET nhóm system (sysDescr, sysObjectID, sysUpTime, sysContact, sysName, sysLocation) }
function SnmpGetSystem(Ip: TIPv4; const Community: string; TimeoutMs: Integer; out Info: TSnmpSystem;
  Port: Word = 161): Boolean;
{ như SnmpGetSystem nhưng cho biết lý do khi lỗi: 1 = trả lời · 0 = im lặng (sai community / giới hạn IP quản lý /
  tường lửa) · -1 = cổng đóng (thiết bị báo ICMP port unreachable – chưa bật SNMP hoặc SNMP không nghe trên mạng này) }
function SnmpProbeSystem(Ip: TIPv4; const Community: string; TimeoutMs: Integer; out Info: TSnmpSystem;
  Port: Word = 161): Integer;
{ lời giải thích cho kết quả SnmpProbeSystem (0 / -1) }
function SnmpProbeAdvice(Code: Integer): string;
{ chạy SSDP + mDNS, in danh sách thiết bị theo IP }
procedure RunDiscovery(WaitMs: Integer; Emit: TEmitProc; Stop: PBoolean);
{ Host có thể ghi "ip:cổng" (mặc định 161) }
procedure RunSnmp(const Host, Community: string; Emit: TEmitProc);

{ ---- phân tích gói (tách riêng để kiểm thử bằng gói mẫu) ---- }
function SsdpParseReply(const Pkt: string; out Location, Server, St, Usn: string): Boolean;
procedure SsdpMerge(var List: TSsdpArray; FromIp: TIPv4; const Pkt: string);
procedure UpnpParseXml(const Xml: string; var D: TSsdpDevice);
{ đọc XML mô tả cho các thiết bị có LOCATION http:// tới IP nội bộ (mỗi LOCATION một lần, tối đa 48 lần, 2 giây mỗi lần) }
procedure SsdpFetchDetails(var List: TSsdpArray; Stop: PBoolean);
{ gộp một gói trả lời mDNS vào List; SvcTypes (có thể nil) nhận các loại dịch vụ mới thấy ("_ipp._tcp.local") }
function MdnsMerge(var List: TMdnsArray; FromIp: TIPv4; const Pkt: RawByteString; SvcTypes: TStrings): Boolean;
function SnmpBuildGet(ReqId: LongInt; const Community: string): RawByteString;
function SnmpParseSystem(const Pkt: RawByteString; ReqId: LongInt; out Info: TSnmpSystem; out Err: string): Boolean;
{ 1/100 giây → "x ngày hh:mm" }
function UptimeText(Ticks: Int64): string;
{ GET HTTP/1.0 tới IP nội bộ ('' nếu lỗi / không phải 200) – dùng lại cho UPnP IGD (tnk_netinfo) }
function HttpGet(const Url: string; TimeoutMs: Integer): string;
function ParseHttpUrl(const Url: string; out Ip: TIPv4; out Port: Word; out HostPort, Path: string): Boolean;
function XmlTag(const Xml, LowXml, Tag: string): string;

implementation

uses
  StrUtils, Math, tnk_sock, tnk_i18n;

const
  SSDP_IP = $EFFFFFFA;     // 239.255.255.250
  MDNS_IP = $E00000FB;     // 224.0.0.251
  MAX_XML_FETCH = 48;

function Stopped(Stop: PBoolean): Boolean; inline;
begin
  Result := (Stop <> nil) and Stop^;
end;

function Elapsed(T0: QWord): Integer; inline;
begin
  Result := Integer(GetTickCount64 - T0);
end;

{ thêm Item vào danh sách "a, b, c" nếu chưa có }
procedure AddItem(var L: string; const Item: string);
var
  parts: TStringArray;
  i: Integer;
begin
  if Item = '' then
    Exit;
  parts := L.Split([', ']);
  for i := 0 to High(parts) do
    if SameText(parts[i], Item) then
      Exit;
  if L <> '' then
    L := L + ', ';
  L := L + Item;
end;

{ bỏ ký tự điều khiển, gộp khoảng trắng }
function Clean(const S: string): string;
var
  i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] < ' ' then
      Result[i] := ' ';
  Result := Trim(DelSpace1(Result));
end;

{ ====================================================================== SSDP / UPnP }

function SsdpParseReply(const Pkt: string; out Location, Server, St, Usn: string): Boolean;
var
  sl: TStringList;
  i, k: Integer;
  first, key, val: string;
begin
  Result := False;
  Location := '';
  Server := '';
  St := '';
  Usn := '';
  sl := TStringList.Create;
  try
    sl.Text := Pkt;
    if sl.Count = 0 then
      Exit;
    first := UpperCase(Trim(sl[0]));
    // trả lời M-SEARCH ("HTTP/1.1 200 OK") hoặc thông báo NOTIFY
    if not ((StartsStr('HTTP/1.', first) and (Pos(' 200', first) > 0)) or StartsStr('NOTIFY ', first)) then
      Exit;
    for i := 1 to sl.Count - 1 do
    begin
      k := Pos(':', sl[i]);
      if k < 2 then
        Continue;
      key := UpperCase(Trim(Copy(sl[i], 1, k - 1)));
      val := Clean(Copy(sl[i], k + 1, MaxInt));
      if key = 'LOCATION' then
        Location := val
      else if key = 'SERVER' then
        Server := val
      else if (key = 'ST') or (key = 'NT') then
        St := val
      else if key = 'USN' then
        Usn := val;
    end;
    Result := (Location <> '') or (St <> '') or (Usn <> '');
  finally
    sl.Free;
  end;
end;

{ "urn:schemas-upnp-org:service:WANIPConnection:1" → "WANIPConnection:1"; IsDevice = loại thiết bị }
function ShortUrn(const St: string; out IsDevice: Boolean): string;
var
  p: TStringArray;
begin
  IsDevice := False;
  Result := '';
  if (St = '') or StartsText('uuid:', St) or SameText(St, 'upnp:rootdevice') or SameText(St, 'ssdp:all') then
    Exit;
  p := St.Split([':']);
  if StartsText('urn:', St) and (Length(p) >= 5) then
  begin
    IsDevice := SameText(p[2], 'device');
    Result := p[3] + ':' + p[4];
  end
  else
    Result := St;
end;

function FindSsdp(var List: TSsdpArray; Ip: TIPv4): Integer;
var
  i: Integer;
begin
  for i := 0 to High(List) do
    if List[i].Ip = Ip then
      Exit(i);
  SetLength(List, Length(List) + 1);
  Result := High(List);
  List[Result] := Default(TSsdpDevice);
  List[Result].Ip := Ip;
end;

procedure SsdpMerge(var List: TSsdpArray; FromIp: TIPv4; const Pkt: string);
var
  loc, srv, st, usn, sh: string;
  k: Integer;
  dev: Boolean;
begin
  if not SsdpParseReply(Pkt, loc, srv, st, usn) then
    Exit;
  k := FindSsdp(List, FromIp);
  // ưu tiên LOCATION của thiết bị gốc (rootdevice)
  if (loc <> '') and ((List[k].Location = '') or SameText(st, 'upnp:rootdevice')) then
    List[k].Location := loc;
  if (srv <> '') and (List[k].Server = '') then
    List[k].Server := srv;
  sh := ShortUrn(st, dev);
  if sh <> '' then
    if dev then
    begin
      if List[k].DeviceType = '' then
        List[k].DeviceType := sh;
    end
    else
      AddItem(List[k].Services, sh);
end;

function XmlDecode(const S: string): string;
var
  i, k, code: Integer;
  ent: string;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    if S[i] = '&' then
    begin
      k := PosEx(';', S, i);
      if (k > i) and (k - i <= 10) then
      begin
        ent := LowerCase(Copy(S, i + 1, k - i - 1));
        code := -1;
        if ent = 'amp' then code := 38
        else if ent = 'lt' then code := 60
        else if ent = 'gt' then code := 62
        else if ent = 'quot' then code := 34
        else if ent = 'apos' then code := 39
        else if StartsStr('#x', ent) then code := StrToIntDef('$' + Copy(ent, 3, 8), -1)
        else if StartsStr('#', ent) then code := StrToIntDef(Copy(ent, 2, 8), -1);
        if code >= 0 then
        begin
          // mã Unicode → UTF-8
          if code < $80 then
            Result := Result + AnsiChar(code)
          else
            Result := Result + UTF8Encode(UnicodeString(WideChar(code and $FFFF)));
          i := k + 1;
          Continue;
        end;
      end;
    end;
    Result := Result + S[i];
    Inc(i);
  end;
end;

{ nội dung thẻ đầu tiên <Tag>…</Tag> (không phân biệt hoa thường, bỏ tiền tố namespace) }
function XmlTag(const Xml, LowXml, Tag: string): string;
var
  p, q, e: Integer;
  t: string;
begin
  Result := '';
  t := LowerCase(Tag);
  p := 1;
  while True do
  begin
    p := PosEx(t, LowXml, p);
    if p = 0 then
      Exit;
    // trước tên thẻ là '<' hoặc ':' (namespace), sau là '>' hoặc khoảng trắng
    if (p > 1) and ((Xml[p - 1] = '<') or (Xml[p - 1] = ':')) and (p + Length(t) <= Length(Xml)) and
      (Xml[p + Length(t)] in ['>', ' ', #9, #10, #13]) then
    begin
      q := PosEx('>', Xml, p);
      if q = 0 then
        Exit;
      e := PosEx('</', Xml, q);
      if e = 0 then
        Exit;
      Result := Clean(XmlDecode(Copy(Xml, q + 1, e - q - 1)));
      Exit;
    end;
    Inc(p, Length(t));
  end;
end;

procedure UpnpParseXml(const Xml: string; var D: TSsdpDevice);
var
  low, v: string;
  dev: Boolean;
begin
  low := LowerCase(Xml);
  v := XmlTag(Xml, low, 'friendlyName');
  if v <> '' then
    D.FriendlyName := v;
  v := XmlTag(Xml, low, 'manufacturer');
  if v <> '' then
    D.Manufacturer := v;
  v := XmlTag(Xml, low, 'modelName');
  if v <> '' then
    D.ModelName := v;
  v := XmlTag(Xml, low, 'modelNumber');
  if v <> '' then
    D.ModelNumber := v;
  v := ShortUrn(XmlTag(Xml, low, 'deviceType'), dev);
  if v <> '' then
    D.DeviceType := v;
end;

{ tách http://ip[:cổng]/đường-dẫn – chỉ nhận IPv4 }
function ParseHttpUrl(const Url: string; out Ip: TIPv4; out Port: Word; out HostPort, Path: string): Boolean;
var
  u, h: string;
  k, v: Integer;
begin
  Result := False;
  Port := 80;
  Path := '/';
  if not StartsText('http://', Url) then
    Exit;
  u := Copy(Url, 8, MaxInt);
  k := Pos('/', u);
  if k > 0 then
  begin
    HostPort := Copy(u, 1, k - 1);
    Path := Copy(u, k, MaxInt);
  end
  else
    HostPort := u;
  h := HostPort;
  k := Pos(':', h);
  if k > 0 then
  begin
    if not TryStrToInt(Copy(h, k + 1, 6), v) or (v < 1) or (v > 65535) then
      Exit;
    Port := v;
    h := Copy(h, 1, k - 1);
  end;
  Result := StrToIp(h, Ip);
end;

{ bỏ mã hóa chunked (máy chủ UPnP đôi khi dùng cả với HTTP/1.0) }
function Dechunk(const Body: string): string;
var
  p, k, n: Integer;
  ln: string;
begin
  Result := '';
  p := 1;
  while p <= Length(Body) do
  begin
    k := PosEx(#10, Body, p);
    if k = 0 then
      Break;
    ln := Trim(Copy(Body, p, k - p));
    if Pos(';', ln) > 0 then
      ln := Copy(ln, 1, Pos(';', ln) - 1);
    n := StrToIntDef('$' + ln, -1);
    if n <= 0 then
      Break;
    Result := Result + Copy(Body, k + 1, n);
    p := k + 1 + n;
    // bỏ CRLF sau mỗi khúc
    while (p <= Length(Body)) and (Body[p] in [#13, #10]) do
      Inc(p);
  end;
end;

{ GET HTTP/1.0 tự viết; '' nếu lỗi / không phải 200 }
function HttpGet(const Url: string; TimeoutMs: Integer): string;
var
  ip: TIPv4;
  port: Word;
  hp, path, resp, head: string;
  sk: TSock;
  k: Integer;
begin
  Result := '';
  if not ParseHttpUrl(Url, ip, port, hp, path) or not IsPrivateIp(ip) then
    Exit;
  sk := SockConnect(ip, port, Min(TimeoutMs, 1500));
  if sk = BAD_SOCK then
    Exit;
  try
    if not SockSendAll(sk, 'GET ' + path + ' HTTP/1.0'#13#10'Host: ' + hp + #13#10 +
      'User-Agent: tNetKit UPnP/1.1'#13#10'Accept: text/xml, */*'#13#10'Connection: close'#13#10#13#10) then
      Exit;
    resp := SockRecv(sk, TimeoutMs, 128 * 1024);
  finally
    SockClose(sk);
  end;
  k := Pos(#13#10#13#10, resp);
  if (k = 0) or not StartsText('HTTP/1.', resp) or (Pos(' 200', Copy(resp, 1, Pos(#10, resp))) = 0) then
    Exit;
  head := LowerCase(Copy(resp, 1, k));
  Result := Copy(resp, k + 4, MaxInt);
  if Pos('transfer-encoding: chunked', head) > 0 then
    Result := Dechunk(Result);
end;

procedure SsdpFetchDetails(var List: TSsdpArray; Stop: PBoolean);
var
  i, j, fetched: Integer;
  xml: string;
  done: TStringList;
  xmls: TStringArray;
begin
  done := TStringList.Create;
  done.CaseSensitive := True;
  xmls := nil;
  try
    fetched := 0;
    for i := 0 to High(List) do
    begin
      if Stopped(Stop) or (fetched >= MAX_XML_FETCH) then
        Break;
      if List[i].Location = '' then
        Continue;
      j := done.IndexOf(List[i].Location);
      if j >= 0 then
        xml := xmls[j]
      else
      begin
        Inc(fetched);
        xml := HttpGet(List[i].Location, 2000);
        done.Add(List[i].Location);
        SetLength(xmls, done.Count);
        xmls[done.Count - 1] := xml;
      end;
      if xml <> '' then
        UpnpParseXml(xml, List[i]);
    end;
  finally
    done.Free;
  end;
end;

function SsdpDiscover(WaitMs: Integer; Stop: PBoolean): TSsdpArray;
const
  MSEARCH = 'M-SEARCH * HTTP/1.1'#13#10'HOST: 239.255.255.250:1900'#13#10'MAN: "ssdp:discover"'#13#10 +
    'MX: 2'#13#10'ST: ssdp:all'#13#10'USER-AGENT: tNetKit UPnP/1.1'#13#10#13#10;
var
  sk: TSock;
  t0: QWord;
  pkt: RawByteString;
  fip: TIPv4;
  fport: Word;
  sent2: Boolean;
begin
  Result := nil;
  SockInit;
  sk := UdpOpen;
  if sk = BAD_SOCK then
    Exit;
  try
    UdpSetMulticastTtl(sk, 2);
    UdpSendTo(sk, SSDP_IP, 1900, MSEARCH);
    sent2 := False;
    t0 := GetTickCount64;
    while (Elapsed(t0) < WaitMs) and not Stopped(Stop) do
    begin
      if not sent2 and (Elapsed(t0) >= 300) then
      begin
        UdpSendTo(sk, SSDP_IP, 1900, MSEARCH);   // gửi lần 2 – gói multicast dễ mất
        sent2 := True;
      end;
      pkt := UdpRecvFrom(sk, Max(1, Min(200, WaitMs - Elapsed(t0))), fip, fport);
      if pkt = '' then
      begin
        Sleep(2);
        Continue;
      end;
      if IsPrivateIp(fip) then
        SsdpMerge(Result, fip, pkt);
    end;
  finally
    SockClose(sk);
  end;
  SsdpFetchDetails(Result, Stop);
end;

{ ====================================================================== mDNS }

function FindMdns(var List: TMdnsArray; Ip: TIPv4): Integer;
var
  i: Integer;
begin
  for i := 0 to High(List) do
    if List[i].Ip = Ip then
      Exit(i);
  SetLength(List, Length(List) + 1);
  Result := High(List);
  List[Result] := Default(TMdnsDevice);
  List[Result].Ip := Ip;
end;

function StripLocal(const S: string): string;
begin
  Result := S;
  if EndsText('.local', Result) then
    SetLength(Result, Length(Result) - 6);
end;

{ "Máy in._ipp._tcp.local" → "_ipp._tcp" ; '' nếu không phải tên dịch vụ }
function SvcTypeOf(const Name: string): string;
var
  k: Integer;
  n: string;
begin
  Result := '';
  n := StripLocal(Name);
  if not (EndsText('._tcp', n) or EndsText('._udp', n)) then
    Exit;
  // loại dịch vụ là 2 nhãn cuối: _x._tcp
  k := RPos('._', Copy(n, 1, Length(n) - 5));
  if k > 0 then
    Result := Copy(n, k + 1, MaxInt)
  else if StartsStr('_', n) then
    Result := n;
end;

function MdnsMerge(var List: TMdnsArray; FromIp: TIPv4; const Pkt: RawByteString; SvcTypes: TStrings): Boolean;
var
  id, fl: Word;
  recs: TDnsRecords;
  err, ty, mfg, mdl, md, model, v, key: string;
  kv: TStringArray;
  i, j, k, d: Integer;
begin
  Result := False;
  if not DnsParse(Pkt, id, fl, recs, err, #1) or (fl and $8000 = 0) or (Length(recs) = 0) then
    Exit;
  Result := True;
  d := FindMdns(List, FromIp);
  ty := '';
  mfg := '';
  mdl := '';
  md := '';
  model := '';
  for i := 0 to High(recs) do
    with recs[i] do
      case RType of
        DNS_PTR:
          if SameText(Name, '_services._dns-sd._udp.local') then
          begin
            // danh sách loại dịch vụ của máy
            v := SvcTypeOf(Data);
            if v <> '' then
            begin
              AddItem(List[d].Services, v);
              if (SvcTypes <> nil) and (SvcTypes.IndexOf(v + '.local') < 0) then
                SvcTypes.Add(v + '.local');
            end;
          end
          else if EndsText('.in-addr.arpa', Name) then
          begin
            if List[d].HostName = '' then
              List[d].HostName := Data;
          end
          else if Pos('._sub.', LowerCase(Name)) = 0 then
            AddItem(List[d].Services, SvcTypeOf(Name));
        DNS_SRV:
          begin
            AddItem(List[d].Services, SvcTypeOf(Name));
            kv := Data.Split([' ']);
            if (Length(kv) = 4) and (List[d].HostName = '') then
              List[d].HostName := kv[3];
          end;
        DNS_A:
          // tên của chính máy trả lời (bản ghi A trỏ về IP nguồn) được ưu tiên
          if (Data = IpToStr(FromIp)) or (List[d].HostName = '') then
            List[d].HostName := Name;
        DNS_TXT:
          begin
            kv := Data.Split([#1]);
            for j := 0 to High(kv) do
            begin
              k := Pos('=', kv[j]);
              if k < 2 then
                Continue;
              key := LowerCase(Copy(kv[j], 1, k - 1));
              v := Clean(Copy(kv[j], k + 1, MaxInt));
              if v = '' then
                Continue;
              if (key = 'ty') and (ty = '') then ty := v
              else if (key = 'usb_mfg') and (mfg = '') then mfg := v
              else if (key = 'usb_mdl') and (mdl = '') then mdl := v
              else if (key = 'md') and (md = '') then md := v
              else if (key = 'model') and (model = '') then model := v;
            end;
          end;
      end;
  // tên model dễ đọc nhất: ty (máy in) → hãng + model USB → md → model (mã Apple, VD "J105aAP")
  if ty <> '' then
    v := ty
  else if mdl <> '' then
    v := Trim(IfThen(Pos(LowerCase(mfg), LowerCase(mdl)) = 0, mfg + ' ', '') + mdl)
  else if md <> '' then
    v := md
  else
    v := model;
  if (v <> '') and (List[d].Model = '') then
    List[d].Model := v;
end;

function MdnsDiscover(WaitMs: Integer; Stop: PBoolean): TMdnsArray;
var
  sk: TSock;
  t0: QWord;
  pkt: RawByteString;
  fip: TIPv4;
  fport, id: Word;
  types: TStringList;
  names: array of string;
  qt: array of Word;
  phase2, sent2: Boolean;
  i: Integer;
  q1: RawByteString;
begin
  Result := nil;
  SockInit;
  sk := UdpOpen;
  if sk = BAD_SOCK then
    Exit;
  types := TStringList.Create;
  try
    UdpSetMulticastTtl(sk, 255);
    id := Word(Random($FFFE) + 1);
    q1 := DnsBuildQuery(id, ['_services._dns-sd._udp.local'], [DNS_PTR], False);
    UdpSendTo(sk, MDNS_IP, 5353, q1);
    sent2 := False;
    phase2 := False;
    t0 := GetTickCount64;
    while (Elapsed(t0) < WaitMs) and not Stopped(Stop) do
    begin
      if not sent2 and (Elapsed(t0) >= 250) then
      begin
        UdpSendTo(sk, MDNS_IP, 5353, q1);
        sent2 := True;
      end;
      // sau ~40% thời gian chờ: hỏi tiếp các loại dịch vụ đã thấy (gộp một gói, tối đa 20 loại)
      if not phase2 and (Elapsed(t0) >= WaitMs * 2 div 5) and (types.Count > 0) then
      begin
        phase2 := True;
        SetLength(names, Min(20, types.Count));
        SetLength(qt, Length(names));
        for i := 0 to High(names) do
        begin
          names[i] := types[i];
          qt[i] := DNS_PTR;
        end;
        UdpSendTo(sk, MDNS_IP, 5353, DnsBuildQuery(id + 1, names, qt, False));
      end;
      pkt := UdpRecvFrom(sk, Max(1, Min(200, WaitMs - Elapsed(t0))), fip, fport);
      if pkt = '' then
      begin
        Sleep(2);
        Continue;
      end;
      if (fport = 5353) and IsPrivateIp(fip) then
        MdnsMerge(Result, fip, pkt, types);
    end;
  finally
    types.Free;
    SockClose(sk);
  end;
end;

function MdnsHostName(Ip: TIPv4; TimeoutMs: Integer): string;
var
  recs: TDnsRecords;
  err: string;
  i: Integer;
begin
  Result := '';
  if not DnsQuery(DnsReverseName(Ip), DNS_PTR, IpToStr(Ip), TimeoutMs, recs, err, 5353) then
    Exit;
  for i := 0 to High(recs) do
    if recs[i].RType = DNS_PTR then
      Exit(recs[i].Data);
end;

{ ====================================================================== SNMP v2c (BER) }

const
  SYS_OIDS: array[0..5] of string = ('1.3.6.1.2.1.1.1.0', '1.3.6.1.2.1.1.2.0', '1.3.6.1.2.1.1.3.0',
    '1.3.6.1.2.1.1.4.0', '1.3.6.1.2.1.1.5.0', '1.3.6.1.2.1.1.6.0');

function BerLen(N: Integer): RawByteString;
begin
  if N < $80 then
    Result := AnsiChar(N)
  else if N < $100 then
    Result := #$81 + AnsiChar(N)
  else
    Result := #$82 + AnsiChar(N shr 8) + AnsiChar(N and $FF);
end;

function Tlv(Tag: Byte; const Content: RawByteString): RawByteString;
begin
  Result := AnsiChar(Tag) + BerLen(Length(Content)) + Content;
end;

function BerInt(V: LongInt): RawByteString;
var
  b: array[0..3] of Byte;
  i, st: Integer;
begin
  for i := 0 to 3 do
    b[i] := (LongWord(V) shr (24 - i * 8)) and $FF;
  // bỏ byte thừa đầu (giữ đúng dấu bù 2)
  st := 0;
  while (st < 3) and (((b[st] = 0) and (b[st + 1] and $80 = 0)) or ((b[st] = $FF) and (b[st + 1] and $80 <> 0))) do
    Inc(st);
  Result := '';
  for i := st to 3 do
    Result := Result + AnsiChar(b[i]);
  Result := Tlv($02, Result);
end;

function BerOid(const Oid: string): RawByteString;
var
  p: TStringArray;
  i: Integer;
  v: LongWord;
  enc: RawByteString;
begin
  p := Oid.Split(['.']);
  Result := AnsiChar(StrToInt(p[0]) * 40 + StrToInt(p[1]));
  for i := 2 to High(p) do
  begin
    v := StrToInt(p[i]);
    enc := AnsiChar(v and $7F);
    v := v shr 7;
    while v > 0 do
    begin
      enc := AnsiChar((v and $7F) or $80) + enc;
      v := v shr 7;
    end;
    Result := Result + enc;
  end;
  Result := Tlv($06, Result);
end;

function SnmpBuildGet(ReqId: LongInt; const Community: string): RawByteString;
var
  vbs: RawByteString;
  i: Integer;
begin
  vbs := '';
  for i := 0 to High(SYS_OIDS) do
    vbs := vbs + Tlv($30, BerOid(SYS_OIDS[i]) + #$05#$00);
  Result := Tlv($30, BerInt(1 {v2c}) + Tlv($04, Community) +
    Tlv($A0 {GetRequest}, BerInt(ReqId) + BerInt(0) + BerInt(0) + Tlv($30, vbs)));
end;

type
  { đọc BER tuần tự trong [Pos, Lim) – chỉ số 1-based trên chuỗi gói }
  TBer = record
    P: RawByteString;
    Pos, Lim: Integer;
  end;

function BerNext(var R: TBer; out Tag: Byte; out VStart, VLen: Integer): Boolean;
var
  n, i: Integer;
begin
  Result := False;
  if R.Pos + 1 > R.Lim then
    Exit;
  Tag := Ord(R.P[R.Pos]);
  n := Ord(R.P[R.Pos + 1]);
  Inc(R.Pos, 2);
  if n and $80 <> 0 then
  begin
    i := n and $7F;
    if (i = 0) or (i > 3) or (R.Pos + i > R.Lim) then
      Exit;
    n := 0;
    while i > 0 do
    begin
      n := (n shl 8) or Ord(R.P[R.Pos]);
      Inc(R.Pos);
      Dec(i);
    end;
  end;
  if R.Pos + n > R.Lim then
    Exit;
  VStart := R.Pos;
  VLen := n;
  Inc(R.Pos, n);   // mặc định nhảy qua; vào trong cấu trúc thì gọi BerEnter
  Result := True;
end;

function BerEnter(const R: TBer; VStart, VLen: Integer): TBer;
begin
  Result.P := R.P;
  Result.Pos := VStart;
  Result.Lim := VStart + VLen;
end;

function BerIntVal(const P: RawByteString; VStart, VLen: Integer): Int64;
var
  i: Integer;
begin
  Result := 0;
  if VLen = 0 then
    Exit;
  if Ord(P[VStart]) and $80 <> 0 then
    Result := -1;
  for i := 0 to Min(VLen, 8) - 1 do
    Result := (Result shl 8) or Ord(P[VStart + i]);
end;

function BerUIntVal(const P: RawByteString; VStart, VLen: Integer): Int64;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to Min(VLen, 8) - 1 do
    Result := (Result shl 8) or Ord(P[VStart + i]);
end;

function BerOidText(const P: RawByteString; VStart, VLen: Integer): string;
var
  i: Integer;
  v: QWord;
  first: Boolean;
begin
  Result := '';
  v := 0;
  first := True;
  for i := VStart to VStart + VLen - 1 do
  begin
    v := (v shl 7) or (Ord(P[i]) and $7F);
    if Ord(P[i]) and $80 = 0 then
    begin
      if first then
      begin
        if v < 80 then
          Result := IntToStr(v div 40) + '.' + IntToStr(v mod 40)
        else
          Result := '2.' + IntToStr(v - 80);
        first := False;
      end
      else
        Result := Result + '.' + IntToStr(v);
      v := 0;
    end;
  end;
end;

{ chuỗi OCTET STRING: chữ in được (kể cả UTF-8) giữ nguyên, nhị phân → hex }
function OctetText(const P: RawByteString; VStart, VLen: Integer): string;
var
  i, bad: Integer;
  c: Byte;
begin
  Result := Copy(P, VStart, VLen);
  bad := 0;
  for i := 1 to Length(Result) do
  begin
    c := Ord(Result[i]);
    if (c < 32) and not (c in [9, 10, 13]) then
      Inc(bad);
  end;
  // bỏ byte 0 ở cuối (một số thiết bị gửi chuỗi kiểu C)
  while (Length(Result) > 0) and (Result[Length(Result)] = #0) do
  begin
    SetLength(Result, Length(Result) - 1);
    Dec(bad);
  end;
  if bad > 0 then
  begin
    Result := '';
    for i := 0 to VLen - 1 do
      Result := Result + IfThen(i > 0, ' ', '') + IntToHex(Ord(P[VStart + i]), 2);
  end
  else
    Result := Clean(Result);
end;

function UptimeText(Ticks: Int64): string;
var
  sec: Int64;
begin
  if Ticks < 0 then
    Exit('');
  sec := Ticks div 100;
  Result := Format(_('%d ngày %.2d:%.2d'), [sec div 86400, (sec mod 86400) div 3600, (sec mod 3600) div 60]);
end;

function SnmpParseSystem(const Pkt: RawByteString; ReqId: LongInt; out Info: TSnmpSystem; out Err: string): Boolean;
var
  r, m, pdu, vbl, vb: TBer;
  tag: Byte;
  vs, vl, es, k: Integer;
  oid, val: string;
begin
  Result := False;
  Info := Default(TSnmpSystem);
  Info.UpTicks := -1;
  Err := _('Gói SNMP hỏng');
  r.P := Pkt;
  r.Pos := 1;
  r.Lim := Length(Pkt) + 1;
  if not BerNext(r, tag, vs, vl) or (tag <> $30) then
    Exit;
  m := BerEnter(r, vs, vl);
  if not BerNext(m, tag, vs, vl) or (tag <> $02) then             // phiên bản
    Exit;
  if not BerNext(m, tag, vs, vl) or (tag <> $04) then             // community
    Exit;
  if not BerNext(m, tag, vs, vl) or (tag <> $A2) then             // GetResponse
    Exit;
  pdu := BerEnter(m, vs, vl);
  if not BerNext(pdu, tag, vs, vl) or (tag <> $02) then
    Exit;
  if BerIntVal(Pkt, vs, vl) <> ReqId then
  begin
    Err := _('Mã yêu cầu SNMP không khớp');
    Exit;
  end;
  if not BerNext(pdu, tag, vs, vl) or (tag <> $02) then
    Exit;
  es := BerIntVal(Pkt, vs, vl);
  if not BerNext(pdu, tag, vs, vl) or (tag <> $02) then
    Exit;
  if es <> 0 then
  begin
    Err := Format(_('Thiết bị báo lỗi SNMP (error-status %d)'), [es]);
    Exit;
  end;
  if not BerNext(pdu, tag, vs, vl) or (tag <> $30) then
    Exit;
  vbl := BerEnter(pdu, vs, vl);
  while BerNext(vbl, tag, vs, vl) do
  begin
    if tag <> $30 then
      Continue;
    vb := BerEnter(vbl, vs, vl);
    if not BerNext(vb, tag, vs, vl) or (tag <> $06) then
      Continue;
    oid := BerOidText(Pkt, vs, vl);
    if not BerNext(vb, tag, vs, vl) then
      Continue;
    case tag of
      $04: val := OctetText(Pkt, vs, vl);
      $06: val := BerOidText(Pkt, vs, vl);
      $02: val := IntToStr(BerIntVal(Pkt, vs, vl));
      $41, $42, $43, $46: val := IntToStr(BerUIntVal(Pkt, vs, vl));   // Counter / Gauge / TimeTicks
    else
      val := '';   // 0x80-0x82: noSuchObject / noSuchInstance / endOfMibView, NULL
    end;
    k := -1;
    if StartsStr('1.3.6.1.2.1.1.', oid) then
      k := StrToIntDef(Copy(oid, 15, Length(oid) - 16), 0);
    case k of
      1: Info.Descr := val;
      2: Info.ObjectId := val;
      3:
        if tag = $43 then
        begin
          Info.UpTicks := BerUIntVal(Pkt, vs, vl);
          Info.UpTime := UptimeText(Info.UpTicks);
        end;
      4: Info.Contact := val;
      5: Info.Name := val;
      6: Info.Location := val;
    end;
  end;
  Err := '';
  Result := True;
end;

function SnmpGetSystem(Ip: TIPv4; const Community: string; TimeoutMs: Integer; out Info: TSnmpSystem;
  Port: Word): Boolean;
var
  sk: TSock;
  q, pkt: RawByteString;
  rid: LongInt;
  t0: QWord;
  fip: TIPv4;
  fport: Word;
  sent2: Boolean;
  err: string;
begin
  Result := False;
  Info := Default(TSnmpSystem);
  Info.UpTicks := -1;
  if Community = '' then
    Exit;   // không đoán community
  SockInit;
  rid := Random($7FFFFFF0) + 1;
  q := SnmpBuildGet(rid, Community);
  sk := UdpOpen;
  if sk = BAD_SOCK then
    Exit;
  try
    if not UdpSendTo(sk, Ip, Port, q) then
      Exit;
    sent2 := False;
    t0 := GetTickCount64;
    while Elapsed(t0) < TimeoutMs do
    begin
      if not sent2 and (Elapsed(t0) >= TimeoutMs div 2) then
      begin
        UdpSendTo(sk, Ip, Port, q);
        sent2 := True;
      end;
      pkt := UdpRecvFrom(sk, Max(1, Min(TimeoutMs div 2, TimeoutMs - Elapsed(t0))), fip, fport);
      if pkt = '' then
      begin
        Sleep(5);
        Continue;
      end;
      if (fip <> Ip) or (fport <> Port) then
        Continue;
      if SnmpParseSystem(pkt, rid, Info, err) then
        Exit(True);
    end;
  finally
    SockClose(sk);
  end;
end;

function SnmpProbeSystem(Ip: TIPv4; const Community: string; TimeoutMs: Integer; out Info: TSnmpSystem;
  Port: Word): Integer;
var
  q, r: RawByteString;
  rid: LongInt;
  err: string;
begin
  Info := Default(TSnmpSystem);
  Info.UpTicks := -1;
  Result := 0;
  if Community = '' then
    Exit;
  SockInit;
  rid := Random($7FFFFFF0) + 1;
  q := SnmpBuildGet(rid, Community);
  Result := UdpProbe(Ip, Port, q, TimeoutMs, r);
  if Result = 1 then
    if not SnmpParseSystem(r, rid, Info, err) then
      Result := 0;
end;

function SnmpProbeAdvice(Code: Integer): string;
begin
  if Code < 0 then
    Result := _('Thiết bị báo cổng UDP 161 đóng: SNMP chưa bật, hoặc chỉ bật trên mạng / VLAN khác (kiểm tra mục SNMP và danh sách quản trị / Access Control của thiết bị).')
  else
    Result := _('Thiết bị không trả lời SNMP (im lặng): sai community, thiết bị chỉ cho một số IP quản lý (Manager / Host IP), tắt SNMP v2c, hoặc tường lửa chặn UDP 161.');
end;

{ ====================================================================== in kết quả }

procedure RunDiscovery(WaitMs: Integer; Emit: TEmitProc; Stop: PBoolean);
var
  ssdp: TSsdpArray;
  mdns: TMdnsArray;
  ips: array of TIPv4;
  i, j, k: Integer;
  t0: QWord;
  tmp: TIPv4;
  name, hw, ln: string;

  procedure AddIp(A: TIPv4);
  var
    x: Integer;
  begin
    for x := 0 to High(ips) do
      if ips[x] = A then
        Exit;
    SetLength(ips, Length(ips) + 1);
    ips[High(ips)] := A;
  end;

begin
  if not Assigned(Emit) then
    Exit;
  if WaitMs < 500 then
    WaitMs := 500;
  t0 := GetTickCount64;
  Emit(Format(_('Tìm thiết bị bằng SSDP / UPnP (chờ %d giây)…'), [(WaitMs + 999) div 1000]));
  ssdp := SsdpDiscover(WaitMs, Stop);
  if Stopped(Stop) then
  begin
    Emit(_('Đã dừng.'));
    Exit;
  end;
  Emit(Format(_('Tìm thiết bị bằng mDNS / Bonjour (chờ %d giây)…'), [(WaitMs + 999) div 1000]));
  mdns := MdnsDiscover(WaitMs, Stop);
  ips := nil;
  for i := 0 to High(ssdp) do
    AddIp(ssdp[i].Ip);
  for i := 0 to High(mdns) do
    AddIp(mdns[i].Ip);
  // xếp theo IP tăng dần
  for i := 1 to High(ips) do
  begin
    tmp := ips[i];
    j := i - 1;
    while (j >= 0) and (ips[j] > tmp) do
    begin
      ips[j + 1] := ips[j];
      Dec(j);
    end;
    ips[j + 1] := tmp;
  end;
  Emit('');
  for i := 0 to High(ips) do
  begin
    name := '';
    hw := '';
    for k := 0 to High(ssdp) do
      if ssdp[k].Ip = ips[i] then
      begin
        name := ssdp[k].FriendlyName;
        hw := Trim(ssdp[k].Manufacturer + ' ' + ssdp[k].ModelName);
        if (ssdp[k].ModelNumber <> '') and (Pos(ssdp[k].ModelNumber, hw) = 0) then
          hw := Trim(hw + ' ' + ssdp[k].ModelNumber);
      end;
    for k := 0 to High(mdns) do
      if mdns[k].Ip = ips[i] then
      begin
        if name = '' then
          name := StripLocal(mdns[k].HostName);
        if hw = '' then
          hw := mdns[k].Model;
      end;
    Emit(PadText(IpToStr(ips[i]), 16) + name);
    if hw <> '' then
      Emit('    ' + _('Hãng / model:') + ' ' + hw);
    for k := 0 to High(ssdp) do
      if ssdp[k].Ip = ips[i] then
      begin
        ln := ssdp[k].DeviceType;
        if ssdp[k].Services <> '' then
          ln := ln + IfThen(ln <> '', ' · ', '') + ssdp[k].Services;
        if ssdp[k].Server <> '' then
          ln := ln + IfThen(ln <> '', ' · ', '') + ssdp[k].Server;
        if ln <> '' then
          Emit('    UPnP: ' + ln);   {noi18n}
      end;
    for k := 0 to High(mdns) do
      if mdns[k].Ip = ips[i] then
      begin
        ln := mdns[k].HostName;
        if mdns[k].Services <> '' then
          ln := ln + IfThen(ln <> '', ' · ', '') + mdns[k].Services;
        if ln <> '' then
          Emit('    mDNS: ' + ln);   {noi18n}
      end;
  end;
  if Length(ips) > 0 then
    Emit('');
  if Stopped(Stop) then
    Emit(_('Đã dừng.'));
  Emit(Format(_('Tìm thấy %d thiết bị (UPnP: %d · mDNS: %d) trong %.1f giây.'),
    [Length(ips), Length(ssdp), Length(mdns), Elapsed(t0) / 1000]));
  if Length(ips) = 0 then
    Emit(_('Không thiết bị nào trả lời – máy có thể đang ở mạng khác, hoặc tường lửa chặn UDP 1900 / 5353.'));
end;

procedure RunSnmp(const Host, Community: string; Emit: TEmitProc);
var
  h: string;
  ip: TIPv4;
  port: Word;
  k, v: Integer;
  info: TSnmpSystem;
  t0: QWord;
  tbl: TTextTable;
begin
  if not Assigned(Emit) then
    Exit;
  h := Trim(Host);
  port := 161;
  k := Pos(':', h);
  if k > 0 then
  begin
    if not TryStrToInt(Copy(h, k + 1, 6), v) or (v < 1) or (v > 65535) then
    begin
      Emit(Format(_('Cổng không hợp lệ: %s'), [h]));
      Exit;
    end;
    port := v;
    h := Copy(h, 1, k - 1);
  end;
  if h = '' then
  begin
    Emit(_('Chưa nhập địa chỉ thiết bị.'));
    Exit;
  end;
  if Community = '' then
  begin
    Emit(_('Cần nhập community SNMP của thiết bị (tNetKit không tự thử community mặc định).'));
    Exit;
  end;
  if not ResolveHost(h, ip) then
  begin
    Emit(Format(_('Không tìm thấy địa chỉ của %s'), [h]));
    Exit;
  end;
  Emit(Format(_('SNMP v2c → %s (UDP %d)…'), [IpToStr(ip), port]));
  t0 := GetTickCount64;
  if not SnmpGetSystem(ip, Community, 3000, info, port) then
  begin
    Emit(_('Không có trả lời – community sai, thiết bị tắt SNMP hoặc tường lửa chặn UDP 161.'));
    Exit;
  end;
  tbl := nil;
  TableAdd(tbl, [_('Mục'), _('Giá trị')]);
  TableAdd(tbl, [_('Tên (sysName)'), info.Name]);
  TableAdd(tbl, [_('Mô tả (sysDescr)'), info.Descr]);
  TableAdd(tbl, [_('Vị trí (sysLocation)'), info.Location]);
  TableAdd(tbl, [_('Liên hệ (sysContact)'), info.Contact]);
  TableAdd(tbl, [_('Thời gian chạy (sysUpTime)'), info.UpTime]);
  TableAdd(tbl, [_('Mã loại (sysObjectID)'), info.ObjectId]);
  Emit('');
  TableEmit(tbl, Emit);
  Emit('');
  Emit(Format(_('Thời gian trả lời %d ms.'), [Elapsed(t0)]));
end;

initialization
  Randomize;

end.
