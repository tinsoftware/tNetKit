{ tNetKit – kiểm thử tnk_dns / tnk_discover / tnk_trace (bản console, không cần mạng ngoài).
  Phần phân tích dùng gói mẫu tổng hợp; phần mạng dùng dịch vụ giả trên 127.0.0.1 (tests/protocols_fake.py):
    python3 tests/protocols_fake.py &
    fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/test -FEbin tests/protocols.lpr && ./bin/protocols
  Tham số: --no-fake = bỏ phần cần dịch vụ giả; --live = thử thêm DNS hệ thống, SSDP / mDNS thật, traceroute 127.0.0.1.
  Mã thoát 0 = mọi kiểm tra đạt. Dữ liệu mẫu: dải tài liệu 192.0.2.0/24, 2001:db8::/32 – không có dữ liệu thật. }
program protocols;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Classes, SysUtils, StrUtils, tnk_types, tnk_net, tnk_sock, tnk_dns, tnk_discover, tnk_trace;

type
  TOut = class
    Lines: TStringList;
    Quiet: Boolean;
    constructor Create;
    procedure Emit(const S: string);
    function Has(const Sub: string): Boolean;
  end;

var
  Fails: Integer = 0;
  Passed: Integer = 0;
  O: TOut;

constructor TOut.Create;
begin
  Lines := TStringList.Create;
end;

procedure TOut.Emit(const S: string);
begin
  Lines.Add(S);
  if not Quiet then
    WriteLn('  | ', S);
end;

function TOut.Has(const Sub: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to Lines.Count - 1 do
    if Pos(Sub, Lines[i]) > 0 then
      Exit(True);
  Result := False;
end;

procedure Check(Ok: Boolean; const Name: string; const Got: string = '');
begin
  if Ok then
  begin
    Inc(Passed);
    WriteLn('ok   ', Name);
  end
  else
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name, IfThen(Got <> '', '  → ' + Got, ''));
  end;
end;

function HasArg(const A: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to ParamCount do
    if ParamStr(i) = A then
      Exit(True);
  Result := False;
end;

function HexToRaw(const H: string): RawByteString;
var
  i: Integer;
begin
  SetLength(Result, Length(H) div 2);
  for i := 1 to Length(Result) do
    Result[i] := AnsiChar(StrToInt('$' + Copy(H, i * 2 - 1, 2)));
end;

function Ip(const S: string): TIPv4;
begin
  if not StrToIp(S, Result) then
    Result := 0;
end;

procedure Section(const S: string);
begin
  WriteLn;
  WriteLn('== ', S);
end;

{ ---------------------------------------------------------------- DNS – bộ phân tích }

procedure TestDnsParser;
var
  b: array[0..15] of Byte;
  e: RawByteString;
  pkt: RawByteString;
  id, fl: Word;
  recs: TDnsRecords;
  err: string;
  ok: Boolean;
  q: RawByteString;

  function Six(const S: string): string;
  var
    a: TStringArray;
    i: Integer;
    v: Integer;
  begin
    a := S.Split([':']);
    for i := 0 to 7 do
    begin
      v := StrToInt('$' + a[i]);
      b[i * 2] := v shr 8;
      b[i * 2 + 1] := v and $FF;
    end;
    Result := Ip6ToStr(@b[0]);
  end;

begin
  Section('DNS – phân tích gói');
  Check(Six('2001:db8:0:0:0:0:0:1') = '2001:db8::1', 'IPv6 rút gọn 2001:db8::1', Six('2001:db8:0:0:0:0:0:1'));
  Check(Six('2001:db8:0:0:1:0:0:1') = '2001:db8::1:0:0:1', 'IPv6 hai dãy 0 bằng nhau → dãy đầu',
    Six('2001:db8:0:0:1:0:0:1'));
  Check(Six('0:0:0:0:0:0:0:1') = '::1', 'IPv6 ::1', Six('0:0:0:0:0:0:0:1'));
  Check(Six('0:0:0:0:0:0:0:0') = '::', 'IPv6 ::', Six('0:0:0:0:0:0:0:0'));
  Check(Six('fe80:0:0:0:0:0:0:0') = 'fe80::', 'IPv6 fe80::', Six('fe80:0:0:0:0:0:0:0'));
  Check(Six('1:0:1:0:1:0:1:0') = '1:0:1:0:1:0:1:0', 'IPv6 không rút gọn số 0 đơn', Six('1:0:1:0:1:0:1:0'));
  Check(Six('2001:DB8:AA:0:0:0:BB:CC') = '2001:db8:aa::bb:cc', 'IPv6 chữ thường', Six('2001:DB8:AA:0:0:0:BB:CC'));
  Check((DnsTypeOf('mx') = 15) and (DnsTypeOf('TYPE65') = 65) and (DnsTypeOf('caa') = 257) and (DnsTypeOf('xx') = 0),
    'DnsTypeOf');
  Check((DnsTypeName(65) = 'HTTPS') and (DnsTypeName(999) = 'TYPE999'), 'DnsTypeName');
  Check(DnsReverseName(Ip('192.0.2.10')) = '10.2.0.192.in-addr.arpa', 'DnsReverseName');
  Check(not DnsEncodeName(StringOfChar('a', 64) + '.test', e), 'nhãn > 63 ký tự bị từ chối');
  Check(not DnsEncodeName('a..b', e), 'nhãn rỗng bị từ chối');
  Check(DnsEncodeName('example.com.', e) and (e = #7'example'#3'com'#0), 'mã hóa tên có dấu chấm cuối');
  q := DnsBuildQuery($1234, ['a.b', 'c.d'], [1, 28], True);
  Check((Length(q) = 12 + 2 * (5 + 4)) and (Ord(q[3]) = 1) and (Ord(q[6]) = 2), 'gói hỏi 2 câu');

  // con trỏ tự trỏ vào chính nó
  pkt := #$12#$34#$81#$80#0#0#0#1#0#0#0#0 + #$C0#$0C + #0#1#0#1#0#0#0#60#0#4#192#0#2#99;
  ok := DnsParse(pkt, id, fl, recs, err);
  Check((not ok) and (Length(recs) = 0) and (err <> ''), 'con trỏ vòng lặp → báo lỗi, không treo', err);
  // con trỏ trỏ tới phía sau
  pkt := #$12#$34#$81#$80#0#0#0#1#0#0#0#0 + #$C0#$0E + #0#1#0#1#0#0#0#60#0#4#192#0#2#99;
  ok := DnsParse(pkt, id, fl, recs, err);
  Check(not ok, 'con trỏ trỏ tới phía sau bị từ chối');
  // hai con trỏ trỏ qua lại: tên A → B → A
  pkt := #$12#$34#$81#$80#0#0#0#1#0#0#0#0 + #1'x'#$C0#$0C + #0#1#0#1#0#0#0#60#0#4#192#0#2#99;
  ok := DnsParse(pkt, id, fl, recs, err);
  Check(not ok, 'vòng lặp nhãn + con trỏ bị chặn');
  // gói ngắn
  Check(not DnsParse(#1#2#3, id, fl, recs, err), 'gói quá ngắn');
  // dữ liệu bản ghi bị cắt
  pkt := #$12#$34#$81#$80#0#0#0#1#0#0#0#0 + #1'a'#0 + #0#1#0#1#0#0#0#60#0#4#192#0;
  Check(not DnsParse(pkt, id, fl, recs, err), 'bản ghi bị cắt', err);
  // A bình thường, tên nén trỏ vào câu hỏi
  pkt := #$12#$34#$81#$80#0#1#0#1#0#0#0#0 + #4'demo'#4'test'#0#0#1#0#1 + #$C0#$0C#0#1#0#1#0#0#$0E#$10#0#4#192#0#2#10;
  ok := DnsParse(pkt, id, fl, recs, err);
  Check(ok and (Length(recs) = 1) and (recs[0].Name = 'demo.test') and (recs[0].Data = '192.0.2.10') and
    (recs[0].Ttl = 3600) and (id = $1234), 'bản ghi A nén tên');
end;

{ ---------------------------------------------------------------- DNS – máy chủ giả 127.0.0.1:5300 }

function Q1(const Name: string; T: Word; out Recs: TDnsRecords; out Err: string): Boolean;
begin
  Result := DnsQuery(Name, T, '127.0.0.1', 2000, Recs, Err, 5300);
end;

procedure TestDnsFake;
var
  recs: TDnsRecords;
  err: string;
  ok: Boolean;
  t0: QWord;
begin
  Section('DNS – máy chủ giả 127.0.0.1:5300');
  ok := Q1('demo.test', DNS_A, recs, err);
  Check(ok and (Length(recs) = 2) and (recs[0].Data = '192.0.2.10') and (recs[1].Data = '192.0.2.11'), 'A', err);
  ok := Q1('demo.test', DNS_AAAA, recs, err);
  Check(ok and (Length(recs) = 2) and (recs[0].Data = '2001:db8::1') and (recs[1].Data = '2001:db8::1:0:0:1'), 'AAAA');
  ok := Q1('demo.test', DNS_MX, recs, err);
  Check(ok and (Length(recs) = 2) and (recs[0].Data = '10 mail.demo.test'), 'MX (tên nén)',
    IfThen(Length(recs) > 0, recs[0].Data, err));
  ok := Q1('demo.test', DNS_NS, recs, err);
  Check(ok and (Length(recs) = 2) and (recs[1].Data = 'ns2.demo.test'), 'NS');
  ok := Q1('demo.test', DNS_SOA, recs, err);
  Check(ok and (Length(recs) = 1) and
    (recs[0].Data = 'ns1.demo.test hostmaster.demo.test 2026121101 3600 600 1209600 300'), 'SOA',
    IfThen(Length(recs) > 0, recs[0].Data, err));
  ok := Q1('demo.test', DNS_CAA, recs, err);
  Check(ok and (Length(recs) = 1) and (recs[0].Data = '0 issue "letsencrypt.org"'), 'CAA',
    IfThen(Length(recs) > 0, recs[0].Data, err));
  ok := Q1('_sip._tcp.demo.test', DNS_SRV, recs, err);
  Check(ok and (Length(recs) = 1) and (recs[0].Data = '10 60 5060 sip.demo.test'), 'SRV',
    IfThen(Length(recs) > 0, recs[0].Data, err));
  ok := Q1('www.demo.test', DNS_A, recs, err);
  Check(ok and (Length(recs) = 2) and (recs[0].RType = DNS_CNAME) and (recs[0].Data = 'demo.test') and
    (recs[1].Name = 'demo.test'), 'CNAME + A');
  ok := Q1('demo.test', DNS_TXT, recs, err);
  Check(ok and (Length(recs) = 2) and StartsStr('v=spf1 include:_spf00.demo.test aaaa', recs[0].Data) and
    (Length(recs[0].Data) = 32 + 250 + 200), 'TXT: UDP bị cắt (TC) → hỏi lại qua TCP, nối các đoạn',
    IfThen(Length(recs) > 0, IntToStr(Length(recs[0].Data)), err));
  ok := Q1('10.2.0.192.in-addr.arpa', DNS_PTR, recs, err);
  Check(ok and (Length(recs) = 1) and (recs[0].Data = 'demo.test'), 'PTR');
  ok := Q1('nx.demo.test', DNS_A, recs, err);
  Check(ok and (Length(recs) = 0) and StartsStr('NXDOMAIN', err), 'NXDOMAIN', err);
  ok := Q1('loop.demo.test', DNS_A, recs, err);
  Check((not ok) and (err <> ''), 'máy chủ trả con trỏ vòng lặp → lỗi', err);
  t0 := GetTickCount64;
  ok := DnsQuery('demo.test', DNS_A, '127.0.0.1', 800, recs, err, 5399);
  Check((not ok) and (GetTickCount64 - t0 < 2000), 'cổng không có máy chủ → hết giờ có giới hạn', err);

  WriteLn('-- RunDnsLookup demo.test ALL @127.0.0.1:5300');
  O.Lines.Clear;
  RunDnsLookup('demo.test', 'ALL', '127.0.0.1:5300', @O.Emit);
  Check(O.Has('192.0.2.11') and O.Has('2001:db8::1') and O.Has('letsencrypt.org') and O.Has('hostmaster'),
    'RunDnsLookup ALL');
  WriteLn('-- RunDnsLookup 192.0.2.10 (PTR)');
  O.Lines.Clear;
  RunDnsLookup('192.0.2.10', '', '127.0.0.1:5300', @O.Emit);
  Check(O.Has('PTR') and O.Has('demo.test'), 'RunDnsLookup IP → PTR');
  WriteLn('-- RunDnsLookup nx.demo.test');
  O.Lines.Clear;
  RunDnsLookup('nx.demo.test', 'A,MX', '127.0.0.1:5300', @O.Emit);
  Check(O.Has('NXDOMAIN'), 'RunDnsLookup NXDOMAIN');
end;

procedure TestDnsLive;
var
  sv: TStringArray;
  i: Integer;
begin
  Section('DNS – máy chủ của hệ thống (thông tin, không tính lỗi)');
  sv := SystemDnsServers;
  for i := 0 to High(sv) do
    WriteLn('  máy chủ: ', sv[i]);
  O.Lines.Clear;
  RunDnsLookup('example.com', 'A', '', @O.Emit);
end;

{ ---------------------------------------------------------------- SNMP }

procedure TestSnmp(Fake: Boolean);
var
  info: TSnmpSystem;
  ok: Boolean;
  q: RawByteString;
  t0: QWord;
begin
  Section('SNMP');
  Check(UptimeText(123456789) = '14 ngày 06:56', 'UptimeText', UptimeText(123456789));
  q := SnmpBuildGet(1, 'x');
  // 30 len 02 01 01 04 01 'x' A0 ...
  Check((Ord(q[1]) = $30) and (Copy(q, 3, 6) = #2#1#1#4#1'x') and (Ord(q[9]) = $A0), 'BER GetRequest v2c');
  Check(not SnmpGetSystem(Ip('127.0.0.1'), '', 500, info, 16161), 'community rỗng → không gửi');
  if not Fake then
    Exit;
  ok := SnmpGetSystem(Ip('127.0.0.1'), 'demo-ro', 2000, info, 16161);
  Check(ok and (info.Name = 'sw-demo-01') and (info.Location = 'Rack A, Floor 2') and
    (info.ObjectId = '1.3.6.1.4.1.99999.1.24') and (info.UpTicks = 123456789) and
    (info.Descr = 'Demo Switch 24G, firmware 1.2.3 build 2026') and (info.Contact = 'Phòng IT <it@example.com>'),
    'SnmpGetSystem (agent giả)', info.Name + ' | ' + info.Descr + ' | ' + info.ObjectId + ' | ' + info.Contact);
  t0 := GetTickCount64;
  ok := SnmpGetSystem(Ip('127.0.0.1'), 'sai', 800, info, 16161);
  Check((not ok) and (GetTickCount64 - t0 < 1500), 'community sai → hết giờ');
  WriteLn('-- RunSnmp');
  O.Lines.Clear;
  RunSnmp('127.0.0.1:16161', 'demo-ro', @O.Emit);
  Check(O.Has('sw-demo-01') and O.Has('14 ngày'), 'RunSnmp');
  O.Lines.Clear;
  RunSnmp('127.0.0.1:16161', '', @O.Emit);
  Check(O.Has('community'), 'RunSnmp không có community → từ chối');
end;

{ ---------------------------------------------------------------- SSDP / mDNS }

const
  SSDP1 = 'HTTP/1.1 200 OK'#13#10'CACHE-CONTROL: max-age=1800'#13#10'EXT:'#13#10 +
    'LOCATION: http://127.0.0.1:18080/desc.xml'#13#10'SERVER: Linux/5.10 UPnP/1.0 DemoCast/1.0'#13#10 +
    'ST: urn:schemas-upnp-org:service:AVTransport:1'#13#10 +
    'USN: uuid:00000000-0000-0000-0000-000000000001::urn:schemas-upnp-org:service:AVTransport:1'#13#10#13#10;
  SSDP2 = 'HTTP/1.1 200 OK'#13#10'location: http://127.0.0.1:18080/desc.xml'#13#10 +
    'st: urn:dial-multiscreen-org:service:dial:1'#13#10'usn: uuid:x::urn:dial-multiscreen-org:service:dial:1'#13#10#13#10;
  SSDP_BAD = 'HTTP/1.1 404 Not Found'#13#10'LOCATION: http://x/'#13#10#13#10;
  XML_NS = '<?xml version="1.0"?><root xmlns:d="urn:x"><d:device><d:deviceType>' +
    'urn:schemas-upnp-org:device:InternetGatewayDevice:1</d:deviceType><d:friendlyName>Demo &lt;Router&gt; &#7841;' +
    '</d:friendlyName><d:manufacturer>Demo</d:manufacturer><d:modelNameX>sai</d:modelNameX>' +
    '<d:modelName>R-1</d:modelName></d:device></root>';
  MDNS_HEX = '000084000000000300000003095f7365727669636573075f646e732d7364045f756470056c6f63616c00000c00010000119400' +
    '0c045f697070045f746370c023c00c000c0001000011940008055f68747470c039c034000c000100001194000f0c44656d6f20' +
    '5072696e746572c034c060002180010000007800150000000002770c64656d6f2d7072696e746572c023c06000108001000011' +
    '94004709747874766572733d311474793d44656d6f204c617365724a6574203430300c7573625f4d46473d44656d6f14757362' +
    '5f4d444c3d4c617365724a657420343030056e6f74653dc08100018001000000780004c0000214';

procedure TestDiscoverParse(Fake: Boolean);
var
  loc, srv, st, usn: string;
  list: TSsdpArray;
  d: TSsdpDevice;
  md: TMdnsArray;
  types: TStringList;
  nm: string;
begin
  Section('SSDP / UPnP / mDNS – phân tích gói mẫu');
  Check(SsdpParseReply(SSDP1, loc, srv, st, usn) and (loc = 'http://127.0.0.1:18080/desc.xml') and
    (srv = 'Linux/5.10 UPnP/1.0 DemoCast/1.0') and (st = 'urn:schemas-upnp-org:service:AVTransport:1') and
    StartsStr('uuid:', usn), 'SsdpParseReply');
  Check(not SsdpParseReply(SSDP_BAD, loc, srv, st, usn), 'SSDP 404 bị bỏ');
  list := nil;
  SsdpMerge(list, Ip('192.0.2.30'), SSDP1);
  SsdpMerge(list, Ip('192.0.2.30'), SSDP2);
  SsdpMerge(list, Ip('192.0.2.31'), SSDP2);
  Check((Length(list) = 2) and (list[0].Services = 'AVTransport:1, dial:1'), 'SsdpMerge gom theo IP',
    IntToStr(Length(list)) + ' ' + IfThen(Length(list) > 0, list[0].Services, ''));
  d := Default(TSsdpDevice);
  UpnpParseXml(XML_NS, d);
  Check((d.FriendlyName = 'Demo <Router> ạ') and (d.Manufacturer = 'Demo') and (d.ModelName = 'R-1') and
    (d.DeviceType = 'InternetGatewayDevice:1'), 'UpnpParseXml (namespace, thực thể &#…;)',
    d.FriendlyName + ' | ' + d.ModelName + ' | ' + d.DeviceType);
  if Fake then
  begin
    // địa chỉ 127.0.0.1 nội bộ → được phép đọc XML
    SsdpFetchDetails(list, nil);
    Check((list[0].FriendlyName = 'Demo TV & Speaker') and (list[0].ModelNumber = 'DC-100') and
      (list[0].DeviceType = 'MediaRenderer:1'), 'SsdpFetchDetails (HTTP/1.0 tự viết)', list[0].FriendlyName);
  end;

  md := nil;
  types := TStringList.Create;
  try
    Check(MdnsMerge(md, Ip('192.0.2.20'), HexToRaw(MDNS_HEX), types), 'MdnsMerge đọc được gói');
    Check((Length(md) = 1) and (md[0].HostName = 'demo-printer.local') and (md[0].Model = 'Demo LaserJet 400') and
      (Pos('_ipp._tcp', md[0].Services) > 0) and (Pos('_http._tcp', md[0].Services) > 0),
      'mDNS: tên máy, model (TXT ty=), dịch vụ', IfThen(Length(md) > 0, md[0].HostName + ' | ' + md[0].Model + ' | ' +
      md[0].Services, ''));
    Check((types.IndexOf('_ipp._tcp.local') >= 0) and (types.IndexOf('_http._tcp.local') >= 0),
      'mDNS: gom loại dịch vụ để hỏi tiếp', types.CommaText);
    Check(not MdnsMerge(md, Ip('192.0.2.21'), #0#0#0, types), 'mDNS gói hỏng bị bỏ');
  finally
    types.Free;
  end;
  if Fake then
  begin
    nm := MdnsHostName(Ip('127.0.0.1'), 1500);
    Check(nm = 'demo-printer.local', 'MdnsHostName (unicast tới ip:5353)', nm);
  end;
end;

procedure TestDiscoverLive;
var
  t0: QWord;
  stop: Boolean;
begin
  Section('SSDP + mDNS thật (thông tin)');
  stop := False;
  t0 := GetTickCount64;
  O.Lines.Clear;
  RunDiscovery(1000, @O.Emit, @stop);
  Check(GetTickCount64 - t0 < 1000 * 2 + 1500, 'RunDiscovery kết thúc đúng hạn', IntToStr(GetTickCount64 - t0));
end;

{ ---------------------------------------------------------------- traceroute }

procedure TestTrace(Live: Boolean);
var
  hop: Integer;
  pr: TTraceProbes;
  hip: TIPv4;
  ms: Integer;
  r, ok: Boolean;
  stop: Boolean;
begin
  Section('traceroute / MTR');
  Check(ParseTraceLine(' 1  192.168.1.1  0.512 ms  0.401 ms  0.389 ms', hop, pr) and (hop = 1) and (Length(pr) = 3)
    and (pr[2].Ip = Ip('192.168.1.1')) and (pr[0].Ms = 1), 'traceroute: 3 lần thử');
  Check(ParseTraceLine(' 3  10.0.0.1  5.1 ms 10.0.0.2  6.2 ms *', hop, pr) and (hop = 3) and (Length(pr) = 3) and
    (pr[0].Ip = Ip('10.0.0.1')) and (pr[1].Ip = Ip('10.0.0.2')) and (pr[1].Ms = 6) and (pr[2].Ms = -1),
    'traceroute: nhiều địa chỉ + *');
  Check(ParseTraceLine(' 7  * * *', hop, pr) and (hop = 7) and (Length(pr) = 3) and (pr[0].Ip = 0), 'traceroute: * * *');
  Check(ParseTraceLine(' 9  192.0.2.1  12.3 ms !H  12.1 ms !H  11.9 ms !H', hop, pr) and (Length(pr) = 3),
    'traceroute: !H');
  Check(ParseTraceLine(' 2:  192.168.1.1                                           0.555ms asymm  3', hop, pr) and
    (hop = 2) and (Length(pr) = 1) and (pr[0].Ip = Ip('192.168.1.1')), 'tracepath: hop');
  Check(ParseTraceLine(' 4:  no reply', hop, pr) and (hop = 4) and (pr[0].Ms = -1), 'tracepath: no reply');
  Check(ParseTraceLine(' 5:  198.51.100.7   20.1ms reached', hop, pr) and (pr[0].Ip = Ip('198.51.100.7')),
    'tracepath: reached');
  Check(not ParseTraceLine(' 1?: [LOCALHOST]                      pmtu 1500', hop, pr), 'tracepath: dòng LOCALHOST');
  Check(not ParseTraceLine('traceroute to 1.1.1.1 (1.1.1.1), 30 hops max, 60 byte packets', hop, pr),
    'traceroute: dòng tiêu đề');
  Check(not ParseTraceLine('     Resume: pmtu 1500 hops 3 back 3', hop, pr), 'tracepath: dòng tổng kết');
  if not Live then
    Exit;
  ok := TraceHop(Ip('127.0.0.1'), 1, 1000, hip, ms, r);
  WriteLn('  TraceHop(127.0.0.1, ttl 1): ', ok, ' hop=', IpToStr(hip), ' ms=', ms, ' tới đích=', r);
  if ok then
    Check(r and (hip = Ip('127.0.0.1')), 'TraceHop tới 127.0.0.1');
  stop := False;
  O.Lines.Clear;
  RunTraceroute('127.0.0.1', 5, @O.Emit, @stop);
  Check(O.Has('127.0.0.1') and (O.Has('1 hop') or O.Has('Không tìm thấy traceroute') or O.Has('traceroute / tracepath')),
    'RunTraceroute 127.0.0.1');
  O.Lines.Clear;
  RunMtr('127.0.0.1', 3, @O.Emit, @stop);
  Check(O.Has('127.0.0.1'), 'RunMtr 127.0.0.1');
end;

var
  fake, live: Boolean;
begin
  SetMultiByteConversionCodePage(CP_UTF8);
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  SockInit;
  O := TOut.Create;
  fake := not HasArg('--no-fake');
  live := HasArg('--live');
  TestDnsParser;
  if fake then
    TestDnsFake;
  if live then
    TestDnsLive;
  TestSnmp(fake);
  TestDiscoverParse(fake);
  if live then
    TestDiscoverLive;
  TestTrace(live);
  WriteLn;
  WriteLn(Format('%d đạt, %d lỗi', [Passed, Fails]));
  if Fails > 0 then
    ExitCode := 1;
end.
