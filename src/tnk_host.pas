{ tNetKit – "Máy này": thông tin mạng của chính máy đang chạy (lõi, không phụ thuộc LCL, KHÔNG cần quyền quản trị).
  · CollectHost – ảnh chụp đầy đủ: card mạng (loại, trạng thái, tốc độ, duplex, MTU, MAC, IPv4 / IPv6, gateway, DNS, DHCP,
    metric, hồ sơ mạng Public / Private, Wi-Fi, driver & mã lỗi thiết bị, bộ đếm lỗi, thuộc tính nâng cao), bảng định tuyến,
    tường lửa, proxy, VPN, thư mục chia sẻ, ổ mạng, Network discovery / File and printer sharing, cấu hình SMB.
      Windows: một lần chạy PowerShell (Get-NetAdapter, Get-NetIPConfiguration, Get-NetConnectionProfile, CIM…) xuất JSON
               + WLAN API (wlanapi.dll – SSID, BSSID, tín hiệu, kênh, chuẩn 802.11, bảo mật; không phụ thuộc ngôn ngữ Windows).
      Linux:   /sys/class/net, /proc/net, `ip -j` (iproute2), nmcli, resolvectl – thiếu công cụ nào thì bỏ qua phần đó.
      macOS:   getifaddrs + networksetup / scutil (mức cơ bản).
  · ReadIfCounters – bộ đếm byte theo card (đo lưu lượng thời gian thực): Windows GetIfTable, Unix /proc/net/dev.
  · ListConnections – kết nối TCP / UDP IPv4 + IPv6 kèm tiến trình (Windows GetExtendedTcpTable / UdpTable, Linux /proc/net/tcp(6) +
    /proc/<pid>/fd); địa chỉ dạng chữ ở LocalAddr / RemoteAddr (IPv6 viết gọn RFC 5952) – LocalIp / RemoteIp chỉ có nghĩa với IPv4.
  · ProcessNameMap – PID → tên tiến trình (Windows Toolhelp, Unix /proc/<pid>/comm).
  Chỉ ĐỌC; mọi thay đổi cấu hình nằm ở tnk_admin (hỏi quyền quản trị từng lần). }
unit tnk_host;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_net;

type
  TAdapterKind = (akEthernet, akWifi, akVpn, akVirtual, akBluetooth, akCellular, akLoopback, akOther);
  TAdapterState = (asUp, asDown, asDisabled, asNotPresent, asUnknown);

  TAdvProp = record
    Name, Value, Keyword, RegValue: string;
    Choices, RegChoices: TStringArray;   // giá trị hiển thị · giá trị registry tương ứng (rỗng = nhập tự do)
  end;

  THostAdapter = class
  public
    Index: Integer;                 // ifIndex (Windows) / ifindex (Linux)
    Name, Desc, Guid, Mac: string;  // Name: "Ethernet", "Wi-Fi", "eth0"…
    Kind: TAdapterKind;
    State: TAdapterState;
    StateText: string;              // nguyên văn từ hệ điều hành
    SpeedBps: Int64;                // 0 = không rõ
    Duplex: Integer;                // -1 không rõ · 0 bán song công · 1 song công
    Mtu: Integer;
    Hidden, IsVirtual: Boolean;
    Dhcp: Integer;                  // -1 không rõ · 0 tĩnh · 1 DHCP
    DhcpServer, LeaseExpires, DnsSuffix: string;
    Ipv4, Ipv6: TStringArray;    // "192.168.1.5/24"
    Ip4State: string;               // Preferred / Duplicate / Tentative (Windows)
    Gateways, Gateways6, Dns: TStringArray;
    Metric: Integer;                // độ ưu tiên giao diện (nhỏ = ưu tiên)
    Profile, ProfileName, Connectivity: string;   // Public / Private / DomainAuthenticated · tên mạng · Internet / LocalNetwork…
    // Wi-Fi
    Ssid, Bssid, WifiAuth, WifiCipher, WifiStd: string;
    Signal, Channel: Integer;       // % · số kênh (-1 không rõ)
    RxMbps, TxMbps: Double;
    // driver / thiết bị
    DrvProvider, DrvVersion, DrvDate, DrvFile, HwId, PnpId: string;
    Problem: Integer;               // mã lỗi thiết bị (Device Manager), 0 = bình thường, -1 không rõ
    // bộ đếm (lũy kế từ lúc khởi động)
    RxBytes, TxBytes, RxErr, TxErr, RxDrop, TxDrop: Int64;
    Adv: array of TAdvProp;
    constructor Create;
    function FirstIp4(out Ip: TIPv4; out Prefix: Integer): Boolean;
    function HasGateway: Boolean;
    function KindText: string;
    function StateLabel: string;
  end;

  TRouteRow = record
    Dest, NextHop, IfName: string;  // "0.0.0.0/0"
    IfIndex, Metric: Integer;
  end;
  TFwProfile = record
    Name, Enabled, InAction, OutAction: string;   // Domain / Private / Public · True / False
  end;
  TVpnConn = record
    Name, Server, Status, Kind: string;
  end;
  TShareRow = record
    Name, Path, Desc, Access: string;
    Typ: Integer;                   // 0 thư mục · 1 máy in · 3 IPC
    Special: Boolean;               // chia sẻ quản trị (C$, ADMIN$, IPC$)
  end;
  TMapRow = record
    Local, Remote, Status: string;
  end;

  THostInfo = class
  public
    When: TDateTime;
    HostName, Domain, OS: string;
    Adapters: array of THostAdapter;
    Routes: array of TRouteRow;
    Firewall: array of TFwProfile;
    FwProducts: string;             // tường lửa / diệt virus bên thứ ba (Security Center)
    FwService: string;              // Linux: firewalld / ufw / nftables đang chạy
    Proxy, ProxyPac, ProxyBypass: string;
    Vpns: array of TVpnConn;
    Shares: array of TShareRow;
    Mapped: array of TMapRow;
    Discovery, FileSharing: TStringList;   // Domain=on|off|partial|none
    Smb1, SmbSign, SmbEncrypt: string;     // True / False / '' (không đọc được)
    Notes: TStringList;             // ghi chú thu thập (thiếu công cụ, lỗi từng phần)
    constructor Create;
    destructor Destroy; override;
    function Primary: THostAdapter;        // card đang ra Internet (có gateway, metric nhỏ nhất, đang hoạt động)
    function ByIndex(Idx: Integer): THostAdapter;
    function ByName(const AName: string): THostAdapter;
    function ToJson: TJSONObject;
  end;

  TIfCounter = record
    Key: string;                    // Windows: ifIndex · Unix: tên card
    Rx, Tx: QWord;
  end;
  TIfCounterArray = array of TIfCounter;

  TConnRow = record
    Proto: string;                  // TCP / UDP
    LocalIp, RemoteIp: TIPv4;
    LocalPort, RemotePort: Word;
    State: string;                  // ESTABLISHED, LISTEN… (UDP: '')
    Pid: Integer;
    Process: string;
    V6: Boolean;                    // IPv6 (LocalIp / RemoteIp = 0)
    LocalAddr, RemoteAddr: string;  // địa chỉ dạng chữ (cả IPv4 / IPv6)
  end;
  TConnArray = array of TConnRow;

{ ảnh chụp thông tin mạng của máy này (chậm 1–4 giây trên Windows – gọi ở luồng nền) }
function CollectHost: THostInfo;
{ dữ liệu mẫu (TNK_DEMO / ảnh chụp giao diện) – dải tài liệu, MAC giả }
function DemoHost: THostInfo;
function ReadIfCounters(out L: TIfCounterArray): Boolean;
function ListConnections(out Rows: TConnArray): Boolean;
function DemoConnections: TConnArray;
{ IPv6 16 byte (thứ tự mạng) → chữ viết gọn RFC 5952 (::ffff:a.b.c.d cho địa chỉ IPv4 ánh xạ) }
function Ip6ToStr(const B: array of Byte): string;
{ "địa chỉ:cổng" – IPv6 trong ngoặc vuông }
function AddrPort(const Addr: string; Port: Word; V6: Boolean): string;
{ PID → tên tiến trình (Values[pid] = tên); người gọi giải phóng }
function ProcessNameMap: TStringList;
{ mã lỗi thiết bị (Device Manager / Configuration Manager) → mô tả + cách xử lý }
function ProblemText(Code: Integer): string;
function ProblemFix(Code: Integer): string;
function SpeedText(Bps: Int64): string;
function KindName(K: TAdapterKind): string;
{ trang hỗ trợ driver của hãng theo mã phần cứng (PCI\VEN_8086…) hoặc tên; '' nếu không nhận ra }
function DriverVendorUrl(const HwId, Desc: string): string;
function WifiBand(Channel: Integer): string;
{ PowerShell: chạy đoạn lệnh (truyền bằng -EncodedCommand), trả mã thoát; Out = stdout (UTF-8) }
function RunPowerShell(const Script: string; out Outp: string; TimeoutMs: Integer = 30000): Integer;
function PowerShellExe: string;
function PsEncode(const Script: string): string;
function PsQuote(const S: string): string;

implementation

uses
  StrUtils, Math, DateUtils, base64, jsonparser, tnk_sys, tnk_i18n
  {$IFDEF WINDOWS}, Windows, dynlibs{$ENDIF}
  {$IFDEF UNIX}, BaseUnix{$ENDIF};

{ ---------- tiện ích ---------- }

constructor THostAdapter.Create;
begin
  Duplex := -1;
  Dhcp := -1;
  Signal := -1;
  Channel := -1;
  Problem := -1;
  Metric := -1;
  State := asUnknown;
  Kind := akOther;
end;

function THostAdapter.FirstIp4(out Ip: TIPv4; out Prefix: Integer): Boolean;
var
  i, p: Integer;
  t: string;
begin
  Result := False;
  Ip := 0;
  Prefix := 0;
  for i := 0 to High(Ipv4) do
  begin
    t := Ipv4[i];
    p := Pos('/', t);
    if (p > 0) and StrToIp(Copy(t, 1, p - 1), Ip) then
    begin
      Prefix := StrToIntDef(Copy(t, p + 1, 3), 24);
      Exit(True);
    end
    else if (p = 0) and StrToIp(t, Ip) then
    begin
      Prefix := 24;
      Exit(True);
    end;
  end;
end;

function THostAdapter.HasGateway: Boolean;
begin
  Result := Length(Gateways) > 0;
end;

function KindName(K: TAdapterKind): string;
begin
  case K of
    akEthernet: Result := _('Có dây (Ethernet)');
    akWifi: Result := 'Wi-Fi';  {noi18n}
    akVpn: Result := 'VPN';  {noi18n}
    akVirtual: Result := _('Card ảo');
    akBluetooth: Result := 'Bluetooth';  {noi18n}
    akCellular: Result := _('Di động (4G / 5G)');
    akLoopback: Result := 'Loopback';  {noi18n}
  else
    Result := _('Khác');
  end;
end;

function THostAdapter.KindText: string;
begin
  Result := KindName(Kind);
end;

function THostAdapter.StateLabel: string;
begin
  case State of
    asUp: Result := _('Đang kết nối');
    asDown: Result := _('Không kết nối');
    asDisabled: Result := _('Đã tắt');
    asNotPresent: Result := _('Không có thiết bị');
  else
    Result := IfThen(StateText <> '', StateText, _('Không rõ'));
  end;
end;

function SpeedText(Bps: Int64): string;
begin
  if Bps <= 0 then
    Result := ''
  else if Bps >= 1000000000 then
    Result := FormatFloat('0.#', Bps / 1e9) + ' Gbps'  {noi18n}
  else if Bps >= 1000000 then
    Result := FormatFloat('0.#', Bps / 1e6) + ' Mbps'  {noi18n}
  else
    Result := FormatFloat('0', Bps / 1e3) + ' Kbps';  {noi18n}
end;

function WifiBand(Channel: Integer): string;
begin
  if Channel <= 0 then
    Result := ''
  else if Channel <= 14 then
    Result := '2.4 GHz'  {noi18n}
  else
    Result := '5 GHz';  {noi18n}
end;

function ProblemText(Code: Integer): string;
begin
  case Code of
    0: Result := _('Thiết bị hoạt động bình thường');
    1: Result := _('Mã 1 – thiết bị chưa được cấu hình đúng');
    3: Result := _('Mã 3 – driver hỏng hoặc thiếu bộ nhớ');
    10: Result := _('Mã 10 – thiết bị không khởi động được');
    12: Result := _('Mã 12 – không đủ tài nguyên (xung đột phần cứng)');
    14: Result := _('Mã 14 – cần khởi động lại máy');
    18: Result := _('Mã 18 – cần cài lại driver');
    19: Result := _('Mã 19 – cấu hình trong registry bị hỏng');
    21: Result := _('Mã 21 – Windows đang gỡ thiết bị');
    22: Result := _('Mã 22 – thiết bị đã bị tắt');
    24: Result := _('Mã 24 – thiết bị không có mặt hoặc chưa cài đủ driver');
    28: Result := _('Mã 28 – chưa cài driver');
    29: Result := _('Mã 29 – thiết bị bị tắt trong BIOS / firmware');
    31: Result := _('Mã 31 – Windows không nạp được driver');
    32: Result := _('Mã 32 – dịch vụ driver đã bị tắt');
    35, 36: Result := _('Mã ') + IntToStr(Code) + _(' – lỗi firmware / BIOS');
    37: Result := _('Mã 37 – driver trả lỗi khi khởi tạo');
    38, 39: Result := _('Mã ') + IntToStr(Code) + _(' – driver không nạp được (hỏng hoặc thiếu)');
    40: Result := _('Mã 40 – thông tin dịch vụ driver trong registry bị hỏng');
    41: Result := _('Mã 41 – driver nạp được nhưng không tìm thấy thiết bị');
    43: Result := _('Mã 43 – thiết bị báo lỗi và đã bị dừng');
    45: Result := _('Mã 45 – thiết bị hiện không gắn vào máy');
    47: Result := _('Mã 47 – thiết bị đã được "gỡ an toàn", chờ cắm lại');
    48: Result := _('Mã 48 – driver bị chặn vì không tương thích');
    52: Result := _('Mã 52 – driver chưa được ký số hợp lệ');
    -1: Result := '';
  else
    Result := Format(_('Mã lỗi thiết bị %d'), [Code]);
  end;
end;

function ProblemFix(Code: Integer): string;
begin
  case Code of
    0, -1: Result := '';
    22: Result := _('Bật lại card (nút Bật card).');
    28, 18, 24, 31, 37, 38, 39, 40, 41, 52, 3:
      Result := _('Cài / cập nhật driver: Kiểm tra Windows Update hoặc tải từ trang hãng (trang Driver).');
    10, 43: Result := _('Rút ra cắm lại (USB) hoặc khởi động lại máy; nếu còn lỗi: cài lại driver, thử cổng / card khác.');
    14: Result := _('Khởi động lại máy.');
    29: Result := _('Bật lại card mạng trong BIOS / UEFI (mục Onboard LAN / Wireless).');
    45, 47: Result := _('Cắm lại thiết bị (USB / dock).');
    48: Result := _('Gỡ driver cũ, cài bản mới tương thích với Windows đang dùng.');
  else
    Result := _('Xem chi tiết trong Device Manager; thử Quét lại phần cứng hoặc cài lại driver.');
  end;
end;

function DriverVendorUrl(const HwId, Desc: string): string;
var
  u, d: string;
begin
  u := UpperCase(HwId);
  d := LowerCase(Desc);
  if (Pos('VEN_8086', u) > 0) or (Pos('intel', d) > 0) then
    Result := 'https://www.intel.com/content/www/us/en/download-center/home.html'  {noi18n}
  else if (Pos('VEN_10EC', u) > 0) or (Pos('realtek', d) > 0) then
    Result := 'https://www.realtek.com/Download/List?cate_id=584'  {noi18n}
  else if (Pos('VEN_14E4', u) > 0) or (Pos('broadcom', d) > 0) then
    Result := 'https://www.broadcom.com/support/download-search'  {noi18n}
  else if (Pos('VEN_168C', u) > 0) or (Pos('VEN_17CB', u) > 0) or (Pos('qualcomm', d) > 0) or (Pos('killer', d) > 0) then
    Result := 'https://www.intel.com/content/www/us/en/products/details/wireless/killer-networking.html'  {noi18n}
  else if (Pos('VEN_14C3', u) > 0) or (Pos('mediatek', d) > 0) then
    Result := 'https://www.mediatek.com/products/connectivity-and-networking'  {noi18n}
  else if (Pos('VEN_1D6A', u) > 0) or (Pos('aquantia', d) > 0) or (Pos('marvell', d) > 0) then
    Result := 'https://www.marvell.com/support/downloads.html'  {noi18n}
  else if (Pos('VEN_1969', u) > 0) or (Pos('atheros', d) > 0) then
    Result := 'https://www.qualcomm.com/support'  {noi18n}
  else if (Pos('VID_0BDA', u) > 0) then
    Result := 'https://www.realtek.com/Download/List?cate_id=584'  {noi18n}
  else if (Pos('VID_0B95', u) > 0) or (Pos('asix', d) > 0) then
    Result := 'https://www.asix.com.tw/en/support/download'  {noi18n}
  else
    Result := '';
end;

function JStr(O: TJSONObject; const Key: string): string;
var
  d: TJSONData;
begin
  Result := '';
  if O = nil then
    Exit;
  d := O.Find(Key);
  if (d = nil) or (d.JSONType in [jtNull, jtObject, jtArray]) then
    Exit;
  Result := Trim(d.AsString);
end;

function JInt(O: TJSONObject; const Key: string; Def: Int64 = -1): Int64;
var
  d: TJSONData;
begin
  Result := Def;
  if O = nil then
    Exit;
  d := O.Find(Key);
  if d = nil then
    Exit;
  case d.JSONType of
    jtNumber: Result := Round(d.AsFloat);
    jtString: Result := StrToInt64Def(Trim(d.AsString), Def);
    jtBoolean: Result := Ord(d.AsBoolean);
  end;
end;

function JArr(O: TJSONObject; const Key: string): TJSONArray;
var
  d: TJSONData;
begin
  Result := nil;
  if O = nil then
    Exit;
  d := O.Find(Key);
  if (d <> nil) and (d.JSONType = jtArray) then
    Result := TJSONArray(d);
end;

{ mảng chuỗi (chấp nhận cả giá trị đơn – PowerShell đôi khi bỏ mảng 1 phần tử) }
function JStrs(O: TJSONObject; const Key: string): TStringArray;
var
  d: TJSONData;
  i: Integer;
  t: string;
begin
  Result := nil;
  if O = nil then
    Exit;
  d := O.Find(Key);
  if d = nil then
    Exit;
  if d.JSONType = jtArray then
  begin
    for i := 0 to d.Count - 1 do
      if not (d.Items[i].JSONType in [jtNull, jtObject, jtArray]) then
      begin
        t := Trim(d.Items[i].AsString);
        if t <> '' then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := t;
        end;
      end;
  end
  else if not (d.JSONType in [jtNull, jtObject]) then
  begin
    t := Trim(d.AsString);
    if t <> '' then
      Result := [t];
  end;
end;

procedure AddStr(var A: TStringArray; const V: string);
var
  i: Integer;
begin
  if V = '' then
    Exit;
  for i := 0 to High(A) do
    if A[i] = V then
      Exit;
  SetLength(A, Length(A) + 1);
  A[High(A)] := V;
end;

function ReadText(const FN: string): string;
var
  sl: TStringList;
begin
  Result := '';
  if not FileExists(FN) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
      Result := Trim(sl.Text);
    except
      Result := '';
    end;
  finally
    sl.Free;
  end;
end;

{ ---------- THostInfo ---------- }

constructor THostInfo.Create;
begin
  When := Now;
  Discovery := TStringList.Create;
  FileSharing := TStringList.Create;
  Notes := TStringList.Create;
end;

destructor THostInfo.Destroy;
var
  i: Integer;
begin
  for i := 0 to High(Adapters) do
    Adapters[i].Free;
  Discovery.Free;
  FileSharing.Free;
  Notes.Free;
  inherited Destroy;
end;

function THostInfo.ByIndex(Idx: Integer): THostAdapter;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to High(Adapters) do
    if Adapters[i].Index = Idx then
      Exit(Adapters[i]);
end;

function THostInfo.ByName(const AName: string): THostAdapter;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to High(Adapters) do
    if SameText(Adapters[i].Name, AName) then
      Exit(Adapters[i]);
end;

function THostInfo.Primary: THostAdapter;
var
  i, best, m, j: Integer;
  a: THostAdapter;
begin
  Result := nil;
  best := MaxInt;
  // 1) theo bảng định tuyến: tuyến mặc định có metric nhỏ nhất
  for i := 0 to High(Routes) do
    if (Routes[i].Dest = '0.0.0.0/0') and (Routes[i].Metric < best) then  {noi18n}
    begin
      a := ByIndex(Routes[i].IfIndex);
      if (a = nil) and (Routes[i].IfName <> '') then
        a := ByName(Routes[i].IfName);
      if (a <> nil) and (a.State in [asUp, asUnknown]) then
      begin
        best := Routes[i].Metric;
        Result := a;
      end;
    end;
  if Result <> nil then
    Exit;
  // 2) card có gateway, metric nhỏ nhất
  for i := 0 to High(Adapters) do
  begin
    a := Adapters[i];
    if (a.State = asUp) and a.HasGateway then
    begin
      m := IfThen(a.Metric >= 0, a.Metric, 9999);
      if m < best then
      begin
        best := m;
        Result := a;
      end;
    end;
  end;
  if Result <> nil then
    Exit;
  // 3) card vật lý đang kết nối có IPv4
  for j := 0 to 1 do
    for i := 0 to High(Adapters) do
    begin
      a := Adapters[i];
      if (a.State = asUp) and (Length(a.Ipv4) > 0) and (a.Kind <> akLoopback) and
        ((j = 1) or (a.Kind in [akEthernet, akWifi])) then
        Exit(a);
    end;
end;

function StrsJson(const A: array of string): TJSONArray;
var
  i: Integer;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(A) do
    Result.Add(A[i]);
end;

function THostInfo.ToJson: TJSONObject;
var
  arr, adv: TJSONArray;
  o, p: TJSONObject;
  i, j: Integer;
  a: THostAdapter;
begin
  Result := TJSONObject.Create;
  Result.Add('host', HostName);
  Result.Add('domain', Domain);
  Result.Add('os', OS);
  Result.Add('when', FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', When));
  a := Primary;
  if a <> nil then
    Result.Add('primary', a.Name);
  arr := TJSONArray.Create;
  for i := 0 to High(Adapters) do
  begin
    a := Adapters[i];
    o := TJSONObject.Create;
    o.Add('index', a.Index);
    o.Add('name', a.Name);
    o.Add('description', a.Desc);
    o.Add('kind', KindName(a.Kind));
    o.Add('state', a.StateLabel);
    o.Add('mac', a.Mac);
    if a.SpeedBps > 0 then
      o.Add('speed', SpeedText(a.SpeedBps));
    if a.Duplex >= 0 then
      o.Add('full_duplex', a.Duplex = 1);
    if a.Mtu > 0 then
      o.Add('mtu', a.Mtu);
    if a.Dhcp >= 0 then
      o.Add('dhcp', a.Dhcp = 1);
    if a.DhcpServer <> '' then
      o.Add('dhcp_server', a.DhcpServer);
    o.Add('ipv4', StrsJson(a.Ipv4));
    o.Add('ipv6', StrsJson(a.Ipv6));
    o.Add('gateway', StrsJson(a.Gateways));
    o.Add('dns', StrsJson(a.Dns));
    if a.Metric >= 0 then
      o.Add('metric', a.Metric);
    if a.Profile <> '' then
      o.Add('network_profile', a.Profile);
    if a.Ssid <> '' then
    begin
      o.Add('ssid', a.Ssid);
      o.Add('bssid', a.Bssid);
      o.Add('signal_percent', a.Signal);
      o.Add('channel', a.Channel);
      o.Add('wifi_standard', a.WifiStd);
      o.Add('wifi_security', a.WifiAuth);
    end;
    if a.DrvVersion <> '' then
    begin
      o.Add('driver_provider', a.DrvProvider);
      o.Add('driver_version', a.DrvVersion);
      o.Add('driver_date', a.DrvDate);
    end;
    if a.Problem > 0 then
      o.Add('device_problem', ProblemText(a.Problem));
    o.Add('rx_bytes', a.RxBytes);
    o.Add('tx_bytes', a.TxBytes);
    o.Add('rx_errors', a.RxErr);
    o.Add('tx_errors', a.TxErr);
    if Length(a.Adv) > 0 then
    begin
      adv := TJSONArray.Create;
      for j := 0 to High(a.Adv) do
      begin
        p := TJSONObject.Create;
        p.Add('name', a.Adv[j].Name);
        p.Add('value', a.Adv[j].Value);
        adv.Add(p);
      end;
      o.Add('advanced', adv);
    end;
    arr.Add(o);
  end;
  Result.Add('adapters', arr);
  arr := TJSONArray.Create;
  for i := 0 to High(Routes) do
  begin
    o := TJSONObject.Create;
    o.Add('dest', Routes[i].Dest);
    o.Add('next_hop', Routes[i].NextHop);
    o.Add('interface', IfThen(Routes[i].IfName <> '', Routes[i].IfName, IntToStr(Routes[i].IfIndex)));
    o.Add('metric', Routes[i].Metric);
    arr.Add(o);
  end;
  Result.Add('routes', arr);
  arr := TJSONArray.Create;
  for i := 0 to High(Firewall) do
  begin
    o := TJSONObject.Create;
    o.Add('profile', Firewall[i].Name);
    o.Add('enabled', Firewall[i].Enabled);
    o.Add('inbound', Firewall[i].InAction);
    arr.Add(o);
  end;
  Result.Add('firewall', arr);
  if FwProducts <> '' then
    Result.Add('security_products', FwProducts);
  if FwService <> '' then
    Result.Add('firewall_service', FwService);
  Result.Add('proxy', Proxy);
  if ProxyPac <> '' then
    Result.Add('proxy_pac', ProxyPac);
  arr := TJSONArray.Create;
  for i := 0 to High(Vpns) do
  begin
    o := TJSONObject.Create;
    o.Add('name', Vpns[i].Name);
    o.Add('server', Vpns[i].Server);
    o.Add('status', Vpns[i].Status);
    arr.Add(o);
  end;
  Result.Add('vpn', arr);
  arr := TJSONArray.Create;
  for i := 0 to High(Shares) do
  begin
    o := TJSONObject.Create;
    o.Add('name', Shares[i].Name);
    o.Add('path', Shares[i].Path);
    o.Add('special', Shares[i].Special);
    if Shares[i].Access <> '' then
      o.Add('access', Shares[i].Access);
    arr.Add(o);
  end;
  Result.Add('shares', arr);
  o := TJSONObject.Create;
  for i := 0 to Discovery.Count - 1 do
    o.Add(Discovery.Names[i], Discovery.ValueFromIndex[i]);
  Result.Add('network_discovery', o);
  o := TJSONObject.Create;
  for i := 0 to FileSharing.Count - 1 do
    o.Add(FileSharing.Names[i], FileSharing.ValueFromIndex[i]);
  Result.Add('file_printer_sharing', o);
  if Smb1 <> '' then
    Result.Add('smb1_enabled', Smb1);
end;

{ ---------- PowerShell ---------- }

function PowerShellExe: string;
{$IFDEF WINDOWS}
var
  sr: string;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  sr := EnvUtf8('SystemRoot');
  if sr = '' then
    sr := 'C:\Windows';  {noi18n}
  Result := IncludeTrailingPathDelimiter(sr) + 'System32\WindowsPowerShell\v1.0\powershell.exe';  {noi18n}
  if not FileExists(Result) then
    Result := 'powershell.exe';  {noi18n}
  {$ELSE}
  Result := FindTool('pwsh');
  {$ENDIF}
end;

{ -EncodedCommand: base64 của UTF-16LE – không lo dấu nháy / ký tự đặc biệt, và không ai sửa được nội dung giữa chừng }
function PsEncode(const Script: string): string;
var
  w: UnicodeString;
  b: RawByteString;
  i: Integer;
begin
  w := UTF8Decode(Script);
  SetLength(b, Length(w) * 2);
  for i := 1 to Length(w) do
  begin
    b[2 * i - 1] := AnsiChar(Ord(w[i]) and $FF);
    b[2 * i] := AnsiChar(Ord(w[i]) shr 8);
  end;
  Result := EncodeStringBase64(b);
end;

{ chuỗi trong nháy đơn của PowerShell }
function PsQuote(const S: string): string;
begin
  Result := '''' + StringReplace(S, '''', '''''', [rfReplaceAll]) + '''';
end;

function RunPowerShell(const Script: string; out Outp: string; TimeoutMs: Integer): Integer;
var
  exe: string;
begin
  Outp := '';
  exe := PowerShellExe;
  if exe = '' then
    Exit(-1);
  Result := RunCapture(exe, ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand',  {noi18n}
    PsEncode('$ProgressPreference=''SilentlyContinue'';[Console]::OutputEncoding=[Text.Encoding]::UTF8;' + Script)],  {noi18n}
    Outp, TimeoutMs);
end;

{ phần JSON trong đầu ra (bỏ BOM / dòng thừa) }
function JsonPart(const S: string): string;
var
  a, b: Integer;
begin
  a := Pos('{', S);
  b := RPos('}', S);
  if (a > 0) and (b > a) then
    Result := Copy(S, a, b - a + 1)
  else
    Result := '';
end;

function ExecRegEx(const Pat, S: string): Boolean; forward;

{$IFDEF WINDOWS}
const
  PS_HOST: array[0..48] of string = (  {noi18n}
    '$ErrorActionPreference=''SilentlyContinue''',  {noi18n}
    '$r=[ordered]@{}',  {noi18n}
    '$r.host=$env:COMPUTERNAME',  {noi18n}
    '$cs=Get-CimInstance Win32_ComputerSystem; $r.domain=$cs.Domain',  {noi18n}
    '$r.os=(Get-CimInstance Win32_OperatingSystem).Caption',  {noi18n}
    '$cfg=@{}; foreach($c in @(Get-NetIPConfiguration -All)){ $cfg[[int]$c.InterfaceIndex]=$c }',  {noi18n}
    '$prof=@{}; foreach($p in @(Get-NetConnectionProfile)){ $prof[[int]$p.InterfaceIndex]=$p }',  {noi18n}
    '$ipif=@{}; foreach($i in @(Get-NetIPInterface -AddressFamily IPv4)){ $ipif[[int]$i.InterfaceIndex]=$i }',  {noi18n}
    '$wcfg=@{}; foreach($w in @(Get-CimInstance Win32_NetworkAdapterConfiguration)){ $wcfg[[int]$w.InterfaceIndex]=$w }',  {noi18n}
    '$ipst=@{}; foreach($x in @(Get-NetIPAddress -AddressFamily IPv4)){ $ipst[[int]$x.InterfaceIndex]="$($x.AddressState)" }',  {noi18n}
    '$stat=@{}; foreach($s in @(Get-NetAdapterStatistics)){ $stat[$s.Name]=$s }',  {noi18n}
    '$pnp=@{}; foreach($d in @(Get-CimInstance Win32_PnPEntity -Filter "PNPClass=''Net''")){ $pnp[$d.PNPDeviceID]=$d }',  {noi18n}
    '$advm=@{}; foreach($v in @(Get-NetAdapterAdvancedProperty -Name *)){ if(-not $advm[$v.Name]){$advm[$v.Name]=@()}; $advm[$v.Name]+=[ordered]@{n=$v.DisplayName;v="$($v.DisplayValue)";k=$v.RegistryKeyword;rv="$($v.RegistryValue)";c=@($v.ValidDisplayValues);rc=@($v.ValidRegistryValues)} }',  {noi18n}
    '$seen=@{}; $AL=@()',  {noi18n}  // không đặt $A: PowerShell không phân biệt hoa thường, trùng biến vòng lặp $a
    'foreach($a in @(Get-NetAdapter)){',  {noi18n}
    ' $i=[int]$a.ifIndex; $c=$cfg[$i]; $w=$wcfg[$i]; $p=$prof[$i]; $ii=$ipif[$i]; $s=$stat[$a.Name]; $d=$pnp[$a.PnPDeviceID]; if($a.PnPDeviceID){ $seen[$a.PnPDeviceID]=1 }',  {noi18n}
    ' $o=[ordered]@{idx=$i;name=$a.Name;desc=$a.InterfaceDescription;guid="$($a.InterfaceGuid)";mac=$a.MacAddress;status="$($a.Status)";',  {noi18n}
    '  speed=[int64]$a.Speed;duplex="$($a.FullDuplex)";mtu=[int]$a.MtuSize;media="$($a.PhysicalMediaType)";virt="$($a.Virtual)";hw="$($a.HardwareInterface)";',  {noi18n}
    '  drvp=$a.DriverProvider;drvv=$a.DriverVersion;drvd="$($a.DriverDate)";drvf=$a.DriverFileName;comp=$a.ComponentID;pnpid=$a.PnPDeviceID}',  {noi18n}
    ' if($d){ $o.prob=[int]$d.ConfigManagerErrorCode; $o.hwid=@($d.HardwareID)[0] }',  {noi18n}
    ' if($c){ $o.ip4=@($c.IPv4Address|%{"$($_.IPAddress)/$($_.PrefixLength)"}); $o.ip6=@(@($c.IPv6Address)+@($c.IPv6LinkLocalAddress)|?{$_}|%{"$($_.IPAddress)/$($_.PrefixLength)"});',  {noi18n}
    '  $o.gw=@($c.IPv4DefaultGateway|%{$_.NextHop}); $o.gw6=@($c.IPv6DefaultGateway|%{$_.NextHop}); $o.dns=@($c.DNSServer|%{$_.ServerAddresses}) }',  {noi18n}
    ' if($ii){ $o.dhcp="$($ii.Dhcp)"; $o.metric=[int]$ii.InterfaceMetric }',  {noi18n}
    ' if($w){ $o.dhcpsrv=$w.DHCPServer; if($w.DHCPLeaseExpires){$o.lease=$w.DHCPLeaseExpires.ToString(''yyyy-MM-dd HH:mm'')}; $o.suffix=$w.DNSDomain }',  {noi18n}
    ' if($ipst[$i]){ $o.ip4st=$ipst[$i] }',  {noi18n}
    ' if($p){ $o.prof="$($p.NetworkCategory)"; $o.pname=$p.Name; $o.conn="$($p.IPv4Connectivity)" }',  {noi18n}
    ' if($s){ $o.rx=[int64]$s.ReceivedBytes; $o.tx=[int64]$s.SentBytes; $o.rxe=[int64]$s.ReceivedPacketErrors; $o.txe=[int64]$s.OutboundPacketErrors; $o.rxd=[int64]$s.ReceivedDiscardedPackets; $o.txd=[int64]$s.OutboundDiscardedPackets }',  {noi18n}
    ' if($advm[$a.Name]){ $o.adv=$advm[$a.Name] }',  {noi18n}
    ' $AL+=$o }',  {noi18n}
    'foreach($d in @(Get-CimInstance Win32_PnPEntity|?{ $_.ConfigManagerErrorCode -ne 0 -and ($_.PNPClass -eq ''Net'' -or (-not $_.PNPClass -and $_.Name -match ''Ethernet|Network|Wireless|Wi-?Fi|WLAN|LAN'')) })){',  {noi18n}
    ' if(-not $seen[$d.PNPDeviceID]){ $AL+=[ordered]@{idx=-1;name=$d.Name;desc=$d.Name;status=''Error'';prob=[int]$d.ConfigManagerErrorCode;hwid=@($d.HardwareID)[0];pnpid=$d.PNPDeviceID;drvp=$d.Manufacturer} } }',  {noi18n}
    '$r.adapters=$AL',  {noi18n}
    '$r.routes=@(Get-NetRoute -AddressFamily IPv4|?{ $_.DestinationPrefix -notmatch ''^(224\.|255\.255\.255\.255|127\.)'' -and -not ($_.DestinationPrefix -match ''/32$'' -and $_.NextHop -eq ''0.0.0.0'') }|%{ [ordered]@{d=$_.DestinationPrefix;n=$_.NextHop;i=[int]$_.InterfaceIndex;a=$_.InterfaceAlias;m=[int]($_.RouteMetric+$_.InterfaceMetric)} })',  {noi18n}
    '$r.fw=@(Get-NetFirewallProfile|%{ [ordered]@{n="$($_.Name)";e="$($_.Enabled)";i="$($_.DefaultInboundAction)";o="$($_.DefaultOutboundAction)"} })',  {noi18n}
    '$r.fwprod=(@(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct|%{$_.displayName})+@(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct|%{$_.displayName})|Select-Object -Unique) -join '', ''',  {noi18n}
    '$is=Get-ItemProperty ''HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings''',  {noi18n}
    'if($is.ProxyEnable -eq 1){ $r.proxy=$is.ProxyServer; $r.bypass=$is.ProxyOverride }; $r.pac=$is.AutoConfigURL',  {noi18n}
    '$r.vpn=@(@(Get-VpnConnection)+@(Get-VpnConnection -AllUserConnection)|%{ [ordered]@{n=$_.Name;s=$_.ServerAddress;st="$($_.ConnectionStatus)";t="$($_.TunnelType)"} })',  {noi18n}
    '$r.shares=@(Get-CimInstance Win32_Share|%{ [ordered]@{n=$_.Name;p=$_.Path;d=$_.Description;t=[int64]$_.Type} })',  {noi18n}
    '$acc=@{}; foreach($x in @($r.shares|%{ Get-SmbShareAccess -Name $_.n -ErrorAction SilentlyContinue })){ $acc[$x.Name]+=@("$($x.AccountName): $($x.AccessControlType) $($x.AccessRight)") }',  {noi18n}
    'foreach($sh in $r.shares){ if($acc[$sh.n]){ $sh.a=($acc[$sh.n] -join ''; '') } }',  {noi18n}
    '$r.mapped=@(Get-SmbMapping|%{ [ordered]@{l=$_.LocalPath;r=$_.RemotePath;s="$($_.Status)"} })',  {noi18n}
    'if($r.mapped.Count -eq 0){ $r.mapped=@(Get-CimInstance Win32_MappedLogicalDisk|%{ [ordered]@{l=$_.DeviceID;r=$_.ProviderName;s="$($_.Status)"} }) }',  {noi18n}
    'function G($g){ $o=[ordered]@{}; $rs=@(Get-NetFirewallRule -Group $g|?{ "$($_.Direction)" -eq ''Inbound'' });',  {noi18n}
    ' foreach($pf in ''Domain'',''Private'',''Public''){ $m=@($rs|?{ "$($_.Profile)" -match "$pf|Any" }); $e=@($m|?{ "$($_.Enabled)" -eq ''True'' }).Count;',  {noi18n}
    '  $o[$pf]= if($m.Count -eq 0){''none''}elseif($e -eq $m.Count){''on''}elseif($e -gt 0){''partial''}else{''off''} }; $o }',  {noi18n}
    '$r.disc=G ''@FirewallAPI.dll,-32752''; $r.fps=G ''@FirewallAPI.dll,-28502''',  {noi18n}
    '$sc=Get-SmbServerConfiguration; if($sc){ $r.smb1="$($sc.EnableSMB1Protocol)"; $r.smbsign="$($sc.RequireSecuritySignature)"; $r.smbenc="$($sc.EncryptData)" }',  {noi18n}
    '$r|ConvertTo-Json -Depth 6 -Compress');  {noi18n}  {noi18n}

{ ---- WLAN API (nạp động: máy chủ không có dịch vụ WLAN vẫn chạy) ---- }
{$PACKRECORDS C}
type
  TDot11Ssid = record
    uSSIDLength: ULONG;
    ucSSID: array[0..31] of Byte;
  end;
  TWlanAssoc = record
    dot11Ssid: TDot11Ssid;
    dot11BssType: DWORD;
    dot11Bssid: array[0..5] of Byte;
    dot11PhyType: DWORD;
    uDot11PhyIndex: ULONG;
    wlanSignalQuality: ULONG;
    ulRxRate: ULONG;
    ulTxRate: ULONG;
  end;
  TWlanSec = record
    bSecurityEnabled: BOOL;
    bOneXEnabled: BOOL;
    dot11AuthAlgorithm: DWORD;
    dot11CipherAlgorithm: DWORD;
  end;
  TWlanConn = record
    isState: DWORD;
    wlanConnectionMode: DWORD;
    strProfileName: array[0..255] of WideChar;
    assoc: TWlanAssoc;
    sec: TWlanSec;
  end;
  PWlanConn = ^TWlanConn;
  TWlanIfInfo = record
    InterfaceGuid: TGUID;
    strInterfaceDescription: array[0..255] of WideChar;
    isState: DWORD;
  end;
  PWlanIfInfo = ^TWlanIfInfo;
  TWlanIfList = record
    dwNumberOfItems: DWORD;
    dwIndex: DWORD;
    InterfaceInfo: array[0..0] of TWlanIfInfo;
  end;
  PWlanIfList = ^TWlanIfList;
{$PACKRECORDS DEFAULT}

  TWlanOpenHandle = function(dwClientVersion: DWORD; pReserved: Pointer; out pdwNegotiatedVersion: DWORD;
    out phClientHandle: THandle): DWORD; stdcall;
  TWlanCloseHandle = function(hClientHandle: THandle; pReserved: Pointer): DWORD; stdcall;
  TWlanEnumInterfaces = function(hClientHandle: THandle; pReserved: Pointer; out ppInterfaceList: PWlanIfList): DWORD; stdcall;
  TWlanQueryInterface = function(hClientHandle: THandle; const pInterfaceGuid: TGUID; OpCode: DWORD; pReserved: Pointer;
    out pdwDataSize: DWORD; out ppData: Pointer; pWlanOpcodeValueType: Pointer): DWORD; stdcall;
  TWlanFreeMemory = procedure(pMemory: Pointer); stdcall;

function PhyName(T: DWORD): string;
begin
  case T of
    4: Result := '802.11a';  {noi18n}
    5: Result := '802.11b';  {noi18n}
    6: Result := '802.11g';  {noi18n}
    7: Result := '802.11n (Wi-Fi 4)';  {noi18n}
    8: Result := '802.11ac (Wi-Fi 5)';  {noi18n}
    10: Result := '802.11ax (Wi-Fi 6/6E)';  {noi18n}
    11: Result := '802.11be (Wi-Fi 7)';  {noi18n}
  else
    Result := '';
  end;
end;

function AuthName(T: DWORD): string;
begin
  case T of
    1: Result := _('Mở (không mật khẩu)');
    2: Result := 'WEP';  {noi18n}
    3: Result := 'WPA-Enterprise';  {noi18n}
    4: Result := 'WPA-Personal';  {noi18n}
    6: Result := 'WPA2-Enterprise';  {noi18n}
    7: Result := 'WPA2-Personal';  {noi18n}
    8, 11: Result := 'WPA3-Enterprise';  {noi18n}
    9: Result := 'WPA3-Personal (SAE)';  {noi18n}
    10: Result := 'OWE (Enhanced Open)';  {noi18n}
  else
    Result := '';
  end;
end;

function CipherName(T: DWORD): string;
begin
  case T of
    0: Result := _('Không mã hóa');
    1: Result := 'WEP-40';  {noi18n}
    2: Result := 'TKIP';  {noi18n}
    4: Result := 'CCMP (AES)';  {noi18n}
    5: Result := 'WEP-104';  {noi18n}
    8: Result := 'GCMP-256';  {noi18n}
    9: Result := 'GCMP';  {noi18n}
    $100: Result := 'WPA (WEP)';  {noi18n}
    $101: Result := 'WEP';  {noi18n}
  else
    Result := '';
  end;
end;

procedure FillWifi(H: THostInfo);
var
  lib: TLibHandle;
  fOpen: TWlanOpenHandle;
  fClose: TWlanCloseHandle;
  fEnum: TWlanEnumInterfaces;
  fQuery: TWlanQueryInterface;
  fFree: TWlanFreeMemory;
  ver, sz: DWORD;
  h_: THandle;
  list: PWlanIfList;
  info: PWlanIfInfo;
  data: Pointer;
  c: PWlanConn;
  i, j, k: Integer;
  g: string;
  a: THostAdapter;
begin
  lib := LoadLibrary('wlanapi.dll');  {noi18n}
  if lib = NilHandle then
    Exit;
  try
    fOpen := TWlanOpenHandle(GetProcAddress(lib, 'WlanOpenHandle'));  {noi18n}
    fClose := TWlanCloseHandle(GetProcAddress(lib, 'WlanCloseHandle'));  {noi18n}
    fEnum := TWlanEnumInterfaces(GetProcAddress(lib, 'WlanEnumInterfaces'));  {noi18n}
    fQuery := TWlanQueryInterface(GetProcAddress(lib, 'WlanQueryInterface'));  {noi18n}
    fFree := TWlanFreeMemory(GetProcAddress(lib, 'WlanFreeMemory'));  {noi18n}
    if (fOpen = nil) or (fClose = nil) or (fEnum = nil) or (fQuery = nil) or (fFree = nil) then
      Exit;
    if fOpen(2, nil, ver, h_) <> 0 then
      Exit;
    try
      if fEnum(h_, nil, list) <> 0 then
        Exit;
      try
        for i := 0 to Integer(list^.dwNumberOfItems) - 1 do
        begin
          info := @list^.InterfaceInfo[0];
          Inc(info, i);
          g := UpperCase(GUIDToString(info^.InterfaceGuid));
          a := nil;
          for j := 0 to High(H.Adapters) do
            if UpperCase(H.Adapters[j].Guid) = g then
              a := H.Adapters[j];
          if a = nil then
            Continue;
          a.Kind := akWifi;
          data := nil;
          if fQuery(h_, info^.InterfaceGuid, 7, nil, sz, data, nil) = 0 then
          begin
            c := PWlanConn(data);
            if c^.isState = 1 then   // wlan_interface_state_connected
            begin
              SetString(a.Ssid, PAnsiChar(@c^.assoc.dot11Ssid.ucSSID[0]), Min(32, Integer(c^.assoc.dot11Ssid.uSSIDLength)));
              a.Bssid := '';
              for k := 0 to 5 do
                a.Bssid := a.Bssid + IfThen(k > 0, ':', '') + IntToHex(c^.assoc.dot11Bssid[k], 2);
              a.Signal := c^.assoc.wlanSignalQuality;
              a.RxMbps := c^.assoc.ulRxRate / 1000;
              a.TxMbps := c^.assoc.ulTxRate / 1000;
              a.WifiStd := PhyName(c^.assoc.dot11PhyType);
              a.WifiAuth := AuthName(c^.sec.dot11AuthAlgorithm);
              a.WifiCipher := CipherName(c^.sec.dot11CipherAlgorithm);
            end;
            fFree(data);
          end;
          data := nil;
          if (a.Ssid <> '') and (fQuery(h_, info^.InterfaceGuid, 8, nil, sz, data, nil) = 0) then
          begin
            if sz >= 4 then
              a.Channel := PLongWord(data)^;
            fFree(data);
          end;
        end;
      finally
        fFree(list);
      end;
    finally
      fClose(h_, nil);
    end;
  finally
    FreeLibrary(lib);
  end;
end;

function GuessKindWin(const Media, Desc, Name: string; Virt: Boolean): TAdapterKind;
var
  d: string;
begin
  d := LowerCase(Desc + ' ' + Name);
  if ExecRegEx('wireguard|openvpn|tap-windows|wintun|fortinet|forticlient|anyconnect|cisco.*vpn|pangp|globalprotect|' +  {noi18n}
    'sonicwall|juniper|pulse secure|check point|zerotier|tailscale|nordlynx|expressvpn|protonvpn|softether|wan miniport \(ike|vpn', d) then
    Exit(akVpn);
  if Pos('802.11', Media) > 0 then
    Exit(akWifi);
  if (Pos('bluetooth', LowerCase(Media)) > 0) or (Pos('bluetooth', d) > 0) then
    Exit(akBluetooth);
  if (Pos('wireless wan', LowerCase(Media)) > 0) or (Pos('mobile broadband', d) > 0) then
    Exit(akCellular);
  if (Pos('loopback', d) > 0) then
    Exit(akLoopback);
  if Virt or ExecRegEx('hyper-v|vethernet|vmware|virtualbox|vbox|npcap|docker|wsl|virtual', d) then  {noi18n}
    Exit(akVirtual);
  if (Pos('wi-fi', d) > 0) or (Pos('wireless', d) > 0) or (Pos('wlan', d) > 0) then
    Exit(akWifi);
  Result := akEthernet;
end;

procedure CollectWindows(H: THostInfo);
var
  outp: string;
  root: TJSONData;
  r, o, p: TJSONObject;
  arr, adv: TJSONArray;
  i, j: Integer;
  a: THostAdapter;
  st: string;
  sc: string;
begin
  sc := '';
  for i := 0 to High(PS_HOST) do
    if PS_HOST[i] <> '' then
      sc := sc + PS_HOST[i] + LineEnding;
  RunPowerShell(sc, outp, 40000);
  root := nil;
  try
    try
      root := GetJSON(JsonPart(outp));
    except
      root := nil;
    end;
    if (root = nil) or (root.JSONType <> jtObject) then
    begin
      H.Notes.Add(_('Không đọc được thông tin từ PowerShell: ') + Copy(Trim(outp), 1, 200));
      Exit;
    end;
    r := TJSONObject(root);
    H.HostName := JStr(r, 'host');
    H.Domain := JStr(r, 'domain');
    H.OS := JStr(r, 'os');
    arr := JArr(r, 'adapters');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          a := THostAdapter.Create;
          a.Index := JInt(o, 'idx');
          a.Name := JStr(o, 'name');
          a.Desc := JStr(o, 'desc');
          a.Guid := JStr(o, 'guid');
          a.Mac := StringReplace(JStr(o, 'mac'), '-', ':', [rfReplaceAll]);
          st := JStr(o, 'status');
          a.StateText := st;
          if SameText(st, 'Up') then  {noi18n}
            a.State := asUp
          else if SameText(st, 'Disabled') then  {noi18n}
            a.State := asDisabled
          else if SameText(st, 'Not Present') or SameText(st, 'Error') then  {noi18n}
            a.State := asNotPresent
          else if st <> '' then
            a.State := asDown;
          a.SpeedBps := JInt(o, 'speed', 0);
          if JStr(o, 'duplex') <> '' then
            a.Duplex := Ord(SameText(JStr(o, 'duplex'), 'True'));  {noi18n}
          a.Mtu := JInt(o, 'mtu', 0);
          a.IsVirtual := SameText(JStr(o, 'virt'), 'True') or SameText(JStr(o, 'hw'), 'False');  {noi18n}
          a.Kind := GuessKindWin(JStr(o, 'media'), a.Desc, a.Name, a.IsVirtual);
          a.DrvProvider := JStr(o, 'drvp');
          a.DrvVersion := JStr(o, 'drvv');
          a.DrvDate := JStr(o, 'drvd');
          a.DrvFile := JStr(o, 'drvf');
          a.HwId := JStr(o, 'hwid');
          if a.HwId = '' then
            a.HwId := JStr(o, 'comp');
          a.PnpId := JStr(o, 'pnpid');
          a.Problem := JInt(o, 'prob');
          a.Ipv4 := JStrs(o, 'ip4');
          a.Ipv6 := JStrs(o, 'ip6');
          a.Gateways := JStrs(o, 'gw');
          a.Gateways6 := JStrs(o, 'gw6');
          a.Dns := JStrs(o, 'dns');
          if JStr(o, 'dhcp') <> '' then
            a.Dhcp := Ord(SameText(JStr(o, 'dhcp'), 'Enabled'));  {noi18n}
          a.Metric := JInt(o, 'metric');
          a.DhcpServer := JStr(o, 'dhcpsrv');
          if a.DhcpServer = '255.255.255.255' then  {noi18n}
            a.DhcpServer := '';
          a.LeaseExpires := JStr(o, 'lease');
          a.DnsSuffix := JStr(o, 'suffix');
          a.Ip4State := JStr(o, 'ip4st');
          a.Profile := JStr(o, 'prof');
          a.ProfileName := JStr(o, 'pname');
          a.Connectivity := JStr(o, 'conn');
          a.RxBytes := JInt(o, 'rx', 0);
          a.TxBytes := JInt(o, 'tx', 0);
          a.RxErr := JInt(o, 'rxe', 0);
          a.TxErr := JInt(o, 'txe', 0);
          a.RxDrop := JInt(o, 'rxd', 0);
          a.TxDrop := JInt(o, 'txd', 0);
          adv := JArr(o, 'adv');
          if adv <> nil then
          begin
            SetLength(a.Adv, adv.Count);
            for j := 0 to adv.Count - 1 do
              if adv.Items[j].JSONType = jtObject then
              begin
                p := TJSONObject(adv.Items[j]);
                a.Adv[j].Name := JStr(p, 'n');
                a.Adv[j].Value := JStr(p, 'v');
                a.Adv[j].Keyword := JStr(p, 'k');
                a.Adv[j].RegValue := JStr(p, 'rv');
                a.Adv[j].Choices := JStrs(p, 'c');
                a.Adv[j].RegChoices := JStrs(p, 'rc');
              end;
          end;
          SetLength(H.Adapters, Length(H.Adapters) + 1);
          H.Adapters[High(H.Adapters)] := a;
        end;
    arr := JArr(r, 'routes');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          SetLength(H.Routes, Length(H.Routes) + 1);
          with H.Routes[High(H.Routes)] do
          begin
            Dest := JStr(o, 'd');
            NextHop := JStr(o, 'n');
            IfIndex := JInt(o, 'i');
            IfName := JStr(o, 'a');
            Metric := JInt(o, 'm', 0);
          end;
        end;
    arr := JArr(r, 'fw');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          SetLength(H.Firewall, Length(H.Firewall) + 1);
          with H.Firewall[High(H.Firewall)] do
          begin
            Name := JStr(o, 'n');
            Enabled := JStr(o, 'e');
            InAction := JStr(o, 'i');
            OutAction := JStr(o, 'o');
          end;
        end;
    H.FwProducts := JStr(r, 'fwprod');
    H.Proxy := JStr(r, 'proxy');
    H.ProxyBypass := JStr(r, 'bypass');
    H.ProxyPac := JStr(r, 'pac');
    arr := JArr(r, 'vpn');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          SetLength(H.Vpns, Length(H.Vpns) + 1);
          with H.Vpns[High(H.Vpns)] do
          begin
            Name := JStr(o, 'n');
            Server := JStr(o, 's');
            Status := JStr(o, 'st');
            Kind := JStr(o, 't');
          end;
        end;
    arr := JArr(r, 'shares');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          SetLength(H.Shares, Length(H.Shares) + 1);
          with H.Shares[High(H.Shares)] do
          begin
            Name := JStr(o, 'n');
            Path := JStr(o, 'p');
            Desc := JStr(o, 'd');
            Access := JStr(o, 'a');
            Typ := Integer(JInt(o, 't', 0) and $FF);
            Special := (JInt(o, 't', 0) and $80000000) <> 0;
          end;
        end;
    arr := JArr(r, 'mapped');
    if arr <> nil then
      for i := 0 to arr.Count - 1 do
        if arr.Items[i].JSONType = jtObject then
        begin
          o := TJSONObject(arr.Items[i]);
          SetLength(H.Mapped, Length(H.Mapped) + 1);
          with H.Mapped[High(H.Mapped)] do
          begin
            Local := JStr(o, 'l');
            Remote := JStr(o, 'r');
            Status := JStr(o, 's');
          end;
        end;
    o := nil;
    if (r.Find('disc') <> nil) and (r.Find('disc').JSONType = jtObject) then
    begin
      o := TJSONObject(r.Find('disc'));
      for i := 0 to o.Count - 1 do
        H.Discovery.Values[o.Names[i]] := o.Items[i].AsString;
    end;
    if (r.Find('fps') <> nil) and (r.Find('fps').JSONType = jtObject) then
    begin
      o := TJSONObject(r.Find('fps'));
      for i := 0 to o.Count - 1 do
        H.FileSharing.Values[o.Names[i]] := o.Items[i].AsString;
    end;
    H.Smb1 := JStr(r, 'smb1');
    H.SmbSign := JStr(r, 'smbsign');
    H.SmbEncrypt := JStr(r, 'smbenc');
  finally
    root.Free;
  end;
  try
    FillWifi(H);
  except
    on E: Exception do
      H.Notes.Add('WLAN: ' + E.Message);  {noi18n}
  end;
end;
{$ENDIF}

function ExecRegEx(const Pat, S: string): Boolean;
var
  parts: TStringArray;
  i: Integer;
  p: string;
begin
  // so khớp đơn giản: các phương án cách nhau bởi "|", ".*" = bất kỳ, "\(" = "(" – đủ cho danh sách tên hãng
  parts := Pat.Split(['|']);
  for i := 0 to High(parts) do
  begin
    p := StringReplace(parts[i], '\(', '(', [rfReplaceAll]);
    if Pos('.*', p) > 0 then
    begin
      if (Pos(Copy(p, 1, Pos('.*', p) - 1), S) > 0) and
        (Pos(Copy(p, Pos('.*', p) + 2, MaxInt), S) > Pos(Copy(p, 1, Pos('.*', p) - 1), S)) then
        Exit(True);
    end
    else if (p <> '') and (Pos(p, S) > 0) then
      Exit(True);
  end;
  Result := False;
end;

{ ---------- Unix ---------- }

{$IFDEF UNIX}
function SysNet(const Dev, Item: string): string;
begin
  Result := ReadText('/sys/class/net/' + Dev + '/' + Item);  {noi18n}
end;

function SysNetInt(const Dev, Item: string; Def: Int64 = -1): Int64;
begin
  Result := StrToInt64Def(SysNet(Dev, Item), Def);
end;

function LinkTarget(const P: string): string;
begin
  Result := fpReadLink(P);
end;

function ParseResolvectl(const Txt: string; H: THostInfo; var GlobalDns: TStringArray): Boolean;
var
  sl: TStringList;
  i, p, q: Integer;
  ln, nm, rest: string;
  parts: TStringArray;
  a: THostAdapter;
  j: Integer;
begin
  Result := False;
  sl := TStringList.Create;
  try
    sl.Text := Txt;
    for i := 0 to sl.Count - 1 do
    begin
      ln := Trim(sl[i]);
      p := Pos(':', ln);
      if p = 0 then
        Continue;
      rest := Trim(Copy(ln, p + 1, MaxInt));
      parts := rest.Split([' '], TStringSplitOptions.ExcludeEmpty);
      if Pos('Global', ln) = 1 then
      begin
        for j := 0 to High(parts) do
          AddStr(GlobalDns, parts[j]);
        Result := True;
      end
      else if Pos('Link ', ln) = 1 then
      begin
        q := Pos('(', ln);
        nm := Copy(ln, q + 1, Pos(')', ln) - q - 1);
        a := H.ByName(nm);
        if a <> nil then
          for j := 0 to High(parts) do
            AddStr(a.Dns, parts[j]);
        Result := True;
      end;
    end;
  finally
    sl.Free;
  end;
end;

procedure CollectLinuxIpJson(H: THostInfo);
var
  outp, ipx: string;
  d: TJSONData;
  arr, ai: TJSONArray;
  o, x: TJSONObject;
  i, j: Integer;
  a: THostAdapter;
begin
  ipx := FindTool('ip');
  if ipx = '' then
    if FileExists('/sbin/ip') then  {noi18n}
      ipx := '/sbin/ip'  {noi18n}
    else if FileExists('/usr/sbin/ip') then  {noi18n}
      ipx := '/usr/sbin/ip';  {noi18n}
  if ipx = '' then
  begin
    H.Notes.Add(_('Không có lệnh "ip" (iproute2) – chỉ đọc được địa chỉ IPv4 cơ bản.'));
    Exit;
  end;
  if RunCapture(ipx, ['-j', 'addr'], outp, 5000) = 0 then  {noi18n}
  begin
    d := nil;
    try
      try
        d := GetJSON(outp);
      except
        d := nil;
      end;
      if (d <> nil) and (d.JSONType = jtArray) then
      begin
        arr := TJSONArray(d);
        for i := 0 to arr.Count - 1 do
          if arr.Items[i].JSONType = jtObject then
          begin
            o := TJSONObject(arr.Items[i]);
            a := H.ByName(JStr(o, 'ifname'));
            if a = nil then
              Continue;
            a.Ipv4 := nil;
            ai := JArr(o, 'addr_info');
            if ai <> nil then
              for j := 0 to ai.Count - 1 do
                if ai.Items[j].JSONType = jtObject then
                begin
                  x := TJSONObject(ai.Items[j]);
                  if JStr(x, 'family') = 'inet' then  {noi18n}
                  begin
                    AddStr(a.Ipv4, JStr(x, 'local') + '/' + JStr(x, 'prefixlen'));
                    if (x.Find('dynamic') <> nil) then
                      a.Dhcp := 1
                    else if a.Dhcp < 0 then
                      a.Dhcp := 0;
                  end
                  else if JStr(x, 'family') = 'inet6' then  {noi18n}
                    AddStr(a.Ipv6, JStr(x, 'local') + '/' + JStr(x, 'prefixlen'));
                end;
          end;
      end;
    finally
      d.Free;
    end;
  end;
  if RunCapture(ipx, ['-j', 'route'], outp, 5000) = 0 then  {noi18n}
  begin
    d := nil;
    try
      try
        d := GetJSON(outp);
      except
        d := nil;
      end;
      if (d <> nil) and (d.JSONType = jtArray) then
      begin
        arr := TJSONArray(d);
        for i := 0 to arr.Count - 1 do
          if arr.Items[i].JSONType = jtObject then
          begin
            o := TJSONObject(arr.Items[i]);
            SetLength(H.Routes, Length(H.Routes) + 1);
            with H.Routes[High(H.Routes)] do
            begin
              Dest := JStr(o, 'dst');
              if Dest = 'default' then  {noi18n}
                Dest := '0.0.0.0/0';  {noi18n}
              NextHop := JStr(o, 'gateway');
              IfName := JStr(o, 'dev');
              Metric := JInt(o, 'metric', 0);
              a := H.ByName(IfName);
              if a <> nil then
              begin
                IfIndex := a.Index;
                if (Dest = '0.0.0.0/0') and (NextHop <> '') then  {noi18n}
                begin
                  AddStr(a.Gateways, NextHop);
                  if (a.Metric < 0) or (Metric < a.Metric) then
                    a.Metric := Metric;
                end;
              end;
            end;
          end;
      end;
    finally
      d.Free;
    end;
  end;
end;

procedure CollectNmcli(H: THostInfo);
var
  nm, outp, k, v: string;
  sl: TStringList;
  i, j, p: Integer;
  a: THostAdapter;
begin
  nm := FindTool('nmcli');
  if nm = '' then
    Exit;
  for i := 0 to High(H.Adapters) do
  begin
    a := H.Adapters[i];
    if a.Kind = akLoopback then
      Continue;
    if RunCapture(nm, ['-t', 'device', 'show', a.Name], outp, 4000) <> 0 then  {noi18n}
      Continue;
    sl := TStringList.Create;
    try
      sl.Text := outp;
      for j := 0 to sl.Count - 1 do
      begin
        p := Pos(':', sl[j]);
        if p = 0 then
          Continue;
        k := Copy(sl[j], 1, p - 1);
        v := Copy(sl[j], p + 1, MaxInt);
        if Pos('IP4.DNS', k) = 1 then  {noi18n}
          AddStr(a.Dns, v)
        else if (Pos('DHCP4.OPTION', k) = 1) and (Pos('dhcp_server_identifier = ', v) = 1) then  {noi18n}
        begin
          a.DhcpServer := Copy(v, 26, MaxInt);
          a.Dhcp := 1;
        end
        else if (Pos('DHCP4.OPTION', k) = 1) and (Pos('expiry = ', v) = 1) then  {noi18n}
          a.LeaseExpires := FormatDateTime('yyyy-mm-dd hh:nn', UnixToDateTime(StrToInt64Def(Copy(v, 10, MaxInt), 0), False))
        else if k = 'GENERAL.CONNECTION' then  {noi18n}
          a.ProfileName := v;
      end;
    finally
      sl.Free;
    end;
  end;
  // Wi-Fi đang kết nối
  if RunCapture(nm, ['-t', '-f', 'ACTIVE,SSID,BSSID,CHAN,SIGNAL,SECURITY,RATE,DEVICE', 'device', 'wifi', 'list'], outp, 6000) = 0 then  {noi18n}
  begin
    sl := TStringList.Create;
    try
      sl.Text := outp;
      for j := 0 to sl.Count - 1 do
        if Pos('yes:', sl[j]) = 1 then  {noi18n}
        begin
          // BSSID có dấu ":" thoát bằng "\:"
          v := StringReplace(sl[j], '\:', #1, [rfReplaceAll]);
          with TStringList.Create do
          try
            StrictDelimiter := True;
            Delimiter := ':';
            DelimitedText := v;
            if Count >= 8 then
            begin
              a := H.ByName(Strings[7]);
              if a <> nil then
              begin
                a.Kind := akWifi;
                a.Ssid := Strings[1];
                a.Bssid := StringReplace(Strings[2], #1, ':', [rfReplaceAll]);
                a.Channel := StrToIntDef(Strings[3], -1);
                a.Signal := StrToIntDef(Strings[4], -1);
                a.WifiAuth := Strings[5];
                a.RxMbps := StrToFloatDef(ExtractDelimited(1, Strings[6], [' ']), 0);
              end;
            end;
          finally
            Free;
          end;
        end;
    finally
      sl.Free;
    end;
  end;
  // VPN đang hoạt động
  if RunCapture(nm, ['-t', '-f', 'NAME,TYPE,DEVICE', 'connection', 'show', '--active'], outp, 4000) = 0 then  {noi18n}
  begin
    sl := TStringList.Create;
    try
      sl.Text := outp;
      for j := 0 to sl.Count - 1 do
        if (Pos(':vpn:', sl[j]) > 0) or (Pos(':wireguard:', sl[j]) > 0) then  {noi18n}
        begin
          SetLength(H.Vpns, Length(H.Vpns) + 1);
          H.Vpns[High(H.Vpns)].Name := ExtractDelimited(1, sl[j], [':']);
          H.Vpns[High(H.Vpns)].Kind := ExtractDelimited(2, sl[j], [':']);
          H.Vpns[High(H.Vpns)].Status := 'Connected';  {noi18n}
        end;
    finally
      sl.Free;
    end;
  end;
end;

procedure CollectSambaShares(H: THostInfo);
var
  sl: TStringList;
  i: Integer;
  ln, cur: string;
begin
  if not FileExists('/etc/samba/smb.conf') then  {noi18n}
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/etc/samba/smb.conf');  {noi18n}
    except
      Exit;
    end;
    cur := '';
    for i := 0 to sl.Count - 1 do
    begin
      ln := Trim(sl[i]);
      if (ln = '') or (ln[1] in ['#', ';']) then
        Continue;
      if (ln[1] = '[') and (Pos(']', ln) > 0) then
      begin
        cur := Copy(ln, 2, Pos(']', ln) - 2);
        if not SameText(cur, 'global') then  {noi18n}
        begin
          SetLength(H.Shares, Length(H.Shares) + 1);
          H.Shares[High(H.Shares)].Name := cur;
          H.Shares[High(H.Shares)].Typ := Ord(SameText(cur, 'printers'));  {noi18n}
        end
        else
          cur := '';
      end
      else if (cur <> '') and (Length(H.Shares) > 0) then
      begin
        if Pos('path', LowerCase(ln)) = 1 then  {noi18n}
          H.Shares[High(H.Shares)].Path := Trim(Copy(ln, Pos('=', ln) + 1, MaxInt))
        else if Pos('comment', LowerCase(ln)) = 1 then  {noi18n}
          H.Shares[High(H.Shares)].Desc := Trim(Copy(ln, Pos('=', ln) + 1, MaxInt))
        else if (Pos('guest ok', LowerCase(ln)) = 1) and (Pos('yes', LowerCase(ln)) > 0) then  {noi18n}
          H.Shares[High(H.Shares)].Access := _('Cho phép khách (guest ok = yes)');
      end;
    end;
  finally
    sl.Free;
  end;
end;

procedure CollectMounts(H: THostInfo);
var
  sl: TStringList;
  i: Integer;
  f: TStringArray;
begin
  if not FileExists('/proc/mounts') then  {noi18n}
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/mounts');  {noi18n}
    except
      Exit;
    end;
    for i := 0 to sl.Count - 1 do
    begin
      f := sl[i].Split([' ']);
      if (Length(f) >= 3) and ((f[2] = 'cifs') or (f[2] = 'smb3') or (Pos('nfs', f[2]) = 1)) then  {noi18n}
      begin
        SetLength(H.Mapped, Length(H.Mapped) + 1);
        H.Mapped[High(H.Mapped)].Local := f[1];
        H.Mapped[High(H.Mapped)].Remote := f[0];
        H.Mapped[High(H.Mapped)].Status := f[2];
      end;
    end;
  finally
    sl.Free;
  end;
end;

const
  FW_SVCS: array[0..3] of string = ('firewalld', 'ufw', 'nftables', 'iptables');  {noi18n}

procedure CollectUnix(H: THostInfo);
var
  sr: TSearchRec;
  a: THostAdapter;
  dev, t, drv, outp, tool: string;
  ifs: TNetIfaceArray;
  i, j, typ, flags: Integer;
  glob: TStringArray;
  sl: TStringList;
  un: UtsName;
  hasIp: Boolean;
  sp: Int64;
begin
  if fpUname(un) = 0 then
  begin
    H.HostName := string(PAnsiChar(@un.Nodename[0]));
    H.OS := string(PAnsiChar(@un.Sysname[0])) + ' ' + string(PAnsiChar(@un.Release[0]));
  end;
  t := ReadText('/etc/os-release');  {noi18n}
  if t <> '' then
  begin
    sl := TStringList.Create;
    try
      sl.Text := t;
      if sl.Values['PRETTY_NAME'] <> '' then  {noi18n}
        H.OS := AnsiDequotedStr(sl.Values['PRETTY_NAME'], '"');  {noi18n}
    finally
      sl.Free;
    end;
  end;
  // card mạng: Linux /sys/class/net
  if FindFirst('/sys/class/net/*', faAnyFile, sr) = 0 then  {noi18n}
  begin
    repeat
      dev := sr.Name;
      if (dev = '.') or (dev = '..') then
        Continue;
      a := THostAdapter.Create;
      a.Name := dev;
      a.Index := SysNetInt(dev, 'ifindex');
      a.Mac := UpperCase(SysNet(dev, 'address'));
      if a.Mac = '00:00:00:00:00:00' then  {noi18n}
        a.Mac := '';
      a.Mtu := SysNetInt(dev, 'mtu', 0);
      t := SysNet(dev, 'operstate');
      a.StateText := t;
      flags := SysNetInt(dev, 'flags', 0);
      if (flags and 1) = 0 then          // IFF_UP tắt → người dùng / hệ thống đã tắt card
        a.State := asDisabled
      else if (t = 'up') or ((t = 'unknown') and (SysNetInt(dev, 'carrier', 0) = 1)) then  {noi18n}
        a.State := asUp
      else
        a.State := asDown;
      if a.State = asUp then
      begin
        sp := SysNetInt(dev, 'speed', -1);   // Mbps; card ảo / đang tắt trả lỗi
        if sp > 0 then
          a.SpeedBps := sp * 1000000;
        t := SysNet(dev, 'duplex');
        if t = 'full' then  {noi18n}
          a.Duplex := 1
        else if t = 'half' then  {noi18n}
          a.Duplex := 0;
      end;
      typ := SysNetInt(dev, 'type', 1);
      if typ = 772 then
        a.Kind := akLoopback
      else if DirectoryExists('/sys/class/net/' + dev + '/wireless') or DirectoryExists('/sys/class/net/' + dev + '/phy80211') then  {noi18n}
        a.Kind := akWifi
      else if (Pos('tun', dev) = 1) or (Pos('tap', dev) = 1) or (Pos('wg', dev) = 1) or (Pos('ppp', dev) = 1) or
        (Pos('ipsec', dev) = 1) or (Pos('vpn', dev) = 1) or (Pos('tailscale', dev) = 1) or (Pos('zt', dev) = 1) then  {noi18n}
        a.Kind := akVpn
      else if (Pos('wwan', dev) = 1) or (Pos('wwp', dev) = 1) then  {noi18n}
        a.Kind := akCellular
      else if Pos('bnep', dev) = 1 then  {noi18n}
        a.Kind := akBluetooth
      else if not FileExists('/sys/class/net/' + dev + '/device') and not DirectoryExists('/sys/class/net/' + dev + '/device') then  {noi18n}
      begin
        a.Kind := akVirtual;
        a.IsVirtual := True;
      end
      else
        a.Kind := akEthernet;
      drv := LinkTarget('/sys/class/net/' + dev + '/device/driver');  {noi18n}
      if drv <> '' then
      begin
        a.DrvFile := ExtractFileName(drv);
        a.DrvVersion := ReadText('/sys/module/' + a.DrvFile + '/version');  {noi18n}
        a.Desc := a.DrvFile;
      end;
      t := ReadText('/sys/class/net/' + dev + '/device/vendor');  {noi18n}
      if t <> '' then
        a.HwId := 'PCI\VEN_' + UpperCase(Copy(t, 3, 4)) + '&DEV_' + UpperCase(Copy(ReadText('/sys/class/net/' + dev + '/device/device'), 3, 4));  {noi18n}
      a.RxBytes := SysNetInt(dev, 'statistics/rx_bytes', 0);
      a.TxBytes := SysNetInt(dev, 'statistics/tx_bytes', 0);
      a.RxErr := SysNetInt(dev, 'statistics/rx_errors', 0);
      a.TxErr := SysNetInt(dev, 'statistics/tx_errors', 0);
      a.RxDrop := SysNetInt(dev, 'statistics/rx_dropped', 0);
      a.TxDrop := SysNetInt(dev, 'statistics/tx_dropped', 0);
      a.Problem := 0;
      SetLength(H.Adapters, Length(H.Adapters) + 1);
      H.Adapters[High(H.Adapters)] := a;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  // card mạng PCI chưa có driver (lớp 0x02xxxx)
  if FindFirst('/sys/bus/pci/devices/*', faAnyFile, sr) = 0 then  {noi18n}
  begin
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then
        Continue;
      t := ReadText('/sys/bus/pci/devices/' + sr.Name + '/class');  {noi18n}
      if (Pos('0x02', t) = 1) and (LinkTarget('/sys/bus/pci/devices/' + sr.Name + '/driver') = '') then  {noi18n}
      begin
        a := THostAdapter.Create;
        a.Index := -1;
        a.Name := 'PCI ' + sr.Name;  {noi18n}
        a.Desc := _('Card mạng chưa có driver');
        a.HwId := 'PCI\VEN_' + UpperCase(Copy(ReadText('/sys/bus/pci/devices/' + sr.Name + '/vendor'), 3, 4)) + '&DEV_' +  {noi18n}
          UpperCase(Copy(ReadText('/sys/bus/pci/devices/' + sr.Name + '/device'), 3, 4));  {noi18n}
        a.State := asNotPresent;
        a.Problem := 28;
        SetLength(H.Adapters, Length(H.Adapters) + 1);
        H.Adapters[High(H.Adapters)] := a;
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  // địa chỉ IPv4 cơ bản (getifaddrs) – macOS / khi không có iproute2
  ifs := ListIfaces;
  for i := 0 to High(ifs) do
  begin
    a := H.ByName(ifs[i].Name);
    if a = nil then
    begin
      a := THostAdapter.Create;
      a.Name := ifs[i].Name;
      a.Index := -1;
      a.State := asUp;
      a.Mac := ifs[i].Mac;
      a.Kind := akEthernet;
      SetLength(H.Adapters, Length(H.Adapters) + 1);
      H.Adapters[High(H.Adapters)] := a;
    end;
    AddStr(a.Ipv4, IpToStr(ifs[i].Ip) + '/' + IntToStr(MaskToPrefix(ifs[i].Mask)));
    if ifs[i].Gateway <> 0 then
      AddStr(a.Gateways, IpToStr(ifs[i].Gateway));
  end;
  {$IFDEF LINUX}
  CollectLinuxIpJson(H);
  // tuyến mặc định từ /proc/net/route khi không có iproute2
  if Length(H.Routes) = 0 then
    for i := 0 to High(H.Adapters) do
      for j := 0 to High(H.Adapters[i].Gateways) do
      begin
        SetLength(H.Routes, Length(H.Routes) + 1);
        H.Routes[High(H.Routes)].Dest := '0.0.0.0/0';  {noi18n}
        H.Routes[High(H.Routes)].NextHop := H.Adapters[i].Gateways[j];
        H.Routes[High(H.Routes)].IfName := H.Adapters[i].Name;
        H.Routes[High(H.Routes)].IfIndex := H.Adapters[i].Index;
      end;
  CollectNmcli(H);
  // DNS: resolvectl (systemd-resolved) → /etc/resolv.conf
  glob := nil;
  tool := FindTool('resolvectl');
  hasIp := False;
  if (tool <> '') and (RunCapture(tool, ['dns'], outp, 4000) = 0) then  {noi18n}
    hasIp := ParseResolvectl(outp, H, glob);
  if not hasIp then
  begin
    sl := TStringList.Create;
    try
      sl.Text := ReadText('/etc/resolv.conf');  {noi18n}
      for i := 0 to sl.Count - 1 do
        if Pos('nameserver', Trim(sl[i])) = 1 then  {noi18n}
          AddStr(glob, Trim(Copy(Trim(sl[i]), 11, MaxInt)));
    finally
      sl.Free;
    end;
  end;
  a := H.Primary;
  if (a <> nil) and (Length(a.Dns) = 0) then
    for i := 0 to High(glob) do
      AddStr(a.Dns, glob[i]);
  // tường lửa: dịch vụ đang chạy (đọc cấu hình chi tiết cần root)
  tool := FindTool('systemctl');
  if tool <> '' then
    for i := 0 to High(FW_SVCS) do
      if (RunCapture(tool, ['is-active', FW_SVCS[i]], outp, 3000) = 0) and (Trim(outp) = 'active') then  {noi18n}
        H.FwService := H.FwService + IfThen(H.FwService <> '', ', ', '') + FW_SVCS[i];
  CollectSambaShares(H);
  CollectMounts(H);
  {$ENDIF}
  {$IFDEF DARWIN}
  // tên cổng phần cứng (Wi-Fi, Ethernet, Thunderbolt…) + DNS
  if RunCapture('/usr/sbin/networksetup', ['-listallhardwareports'], outp, 5000) = 0 then  {noi18n}
  begin
    sl := TStringList.Create;
    try
      sl.Text := outp;
      t := '';
      for i := 0 to sl.Count - 1 do
        if Pos('Hardware Port:', sl[i]) = 1 then  {noi18n}
          t := Trim(Copy(sl[i], 15, MaxInt))
        else if Pos('Device:', sl[i]) = 1 then  {noi18n}
        begin
          a := H.ByName(Trim(Copy(sl[i], 8, MaxInt)));
          if a <> nil then
          begin
            a.Desc := t;
            if Pos('wi-fi', LowerCase(t)) > 0 then  {noi18n}
              a.Kind := akWifi
            else if Pos('thunderbolt bridge', LowerCase(t)) > 0 then  {noi18n}
              a.Kind := akVirtual;
          end;
        end;
    finally
      sl.Free;
    end;
  end;
  if RunCapture('/usr/sbin/scutil', ['--dns'], outp, 5000) = 0 then  {noi18n}
  begin
    sl := TStringList.Create;
    try
      sl.Text := outp;
      a := H.Primary;
      if a <> nil then
        for i := 0 to sl.Count - 1 do
          if Pos('nameserver[', Trim(sl[i])) = 1 then  {noi18n}
            AddStr(a.Dns, Trim(Copy(Trim(sl[i]), Pos(':', Trim(sl[i])) + 1, MaxInt)));
    finally
      sl.Free;
    end;
  end;
  {$ENDIF}
  // proxy theo biến môi trường
  H.Proxy := EnvUtf8('https_proxy');
  if H.Proxy = '' then
    H.Proxy := EnvUtf8('http_proxy');
  // VPN theo tên card
  for i := 0 to High(H.Adapters) do
    if (H.Adapters[i].Kind = akVpn) and (H.Adapters[i].State = asUp) then
    begin
      hasIp := False;
      for j := 0 to High(H.Vpns) do
        if H.Vpns[j].Name = H.Adapters[i].Name then
          hasIp := True;
      if not hasIp then
      begin
        SetLength(H.Vpns, Length(H.Vpns) + 1);
        H.Vpns[High(H.Vpns)].Name := H.Adapters[i].Name;
        H.Vpns[High(H.Vpns)].Status := 'Connected';  {noi18n}
      end;
    end;
end;
{$ENDIF}

function CollectHost: THostInfo;
begin
  Result := THostInfo.Create;
  try
    {$IFDEF WINDOWS}
    CollectWindows(Result);
    {$ELSE}
    CollectUnix(Result);
    {$ENDIF}
  except
    on E: Exception do
      Result.Notes.Add(E.Message);
  end;
  Result.When := Now;
end;

{ ---------- dữ liệu mẫu ---------- }

function DemoHost: THostInfo;
var
  a: THostAdapter;
  hi: THostInfo;

  function Add(const AName, ADesc, AMac: string; K: TAdapterKind; St: TAdapterState): THostAdapter;
  begin
    Result := THostAdapter.Create;
    Result.Index := Length(hi.Adapters) + 11;
    Result.Name := AName;
    Result.Desc := ADesc;
    Result.Mac := AMac;
    Result.Kind := K;
    Result.State := St;
    Result.Problem := 0;
    SetLength(hi.Adapters, Length(hi.Adapters) + 1);
    hi.Adapters[High(hi.Adapters)] := Result;
  end;

  procedure Adv(B: THostAdapter; const N, V, K: string; const C: array of string);
  var
    i: Integer;
  begin
    SetLength(B.Adv, Length(B.Adv) + 1);
    with B.Adv[High(B.Adv)] do
    begin
      Name := N;
      Value := V;
      Keyword := K;
      SetLength(Choices, Length(C));
      SetLength(RegChoices, Length(C));
      for i := 0 to High(C) do
      begin
        Choices[i] := C[i];
        RegChoices[i] := IntToStr(i);
        if C[i] = V then
          RegValue := IntToStr(i);
      end;
    end;
  end;

begin
  hi := THostInfo.Create;
  Result := hi;
  Result.HostName := 'PC-KETOAN-01';  {noi18n}
  Result.Domain := 'WORKGROUP';  {noi18n}
  Result.OS := 'Windows 11 Pro';  {noi18n}
  a := Add('Ethernet', 'Intel(R) Ethernet Connection I219-V', '02:1A:2B:3C:4D:01', akEthernet, asUp);  {noi18n}
  a.SpeedBps := 100000000;
  a.Duplex := 1;
  a.Mtu := 1500;
  a.Dhcp := 1;
  a.DhcpServer := '192.168.1.1';  {noi18n}
  a.LeaseExpires := FormatDateTime('yyyy-mm-dd hh:nn', Now + 0.7);
  a.Ipv4 := ['192.168.1.25/24'];  {noi18n}
  a.Ipv6 := ['fe80::1a2b:3c4d:5e6f:7a8b/64'];  {noi18n}
  a.Ip4State := 'Preferred';  {noi18n}
  a.Gateways := ['192.168.1.1'];  {noi18n}
  a.Dns := ['192.168.1.1', '8.8.8.8'];  {noi18n}
  a.Metric := 25;
  a.Profile := 'Public';  {noi18n}
  a.ProfileName := 'Network 2';  {noi18n}
  a.Connectivity := 'Internet';  {noi18n}
  a.DrvProvider := 'Intel';  {noi18n}
  a.DrvVersion := '12.19.2.45';  {noi18n}
  a.DrvDate := '2023-04-11';  {noi18n}
  a.HwId := 'PCI\VEN_8086&DEV_15B8';  {noi18n}
  a.RxBytes := 48213345678;
  a.TxBytes := 6123456789;
  a.RxErr := 0;
  Adv(a, _('Tốc độ & song công'), _('Tự động'), '*SpeedDuplex', [_('Tự động'), '1.0 Gbps Full Duplex', '100 Mbps Full Duplex', '10 Mbps Half Duplex']);  {noi18n}
  Adv(a, 'Wake on Magic Packet', _('Bật'), '*WakeOnMagicPacket', [_('Tắt'), _('Bật')]);  {noi18n}
  Adv(a, 'Energy Efficient Ethernet', _('Bật'), '*EEE', [_('Tắt'), _('Bật')]);  {noi18n}
  Adv(a, 'Jumbo Packet', _('Tắt'), '*JumboPacket', [_('Tắt'), '4088 Bytes', '9014 Bytes']);  {noi18n}
  a := Add('Wi-Fi', 'Intel(R) Wi-Fi 6 AX201 160MHz', '02:1A:2B:3C:4D:02', akWifi, asUp);  {noi18n}
  a.SpeedBps := 866700000;
  a.Mtu := 1500;
  a.Dhcp := 1;
  a.DhcpServer := '192.168.1.1';  {noi18n}
  a.Ipv4 := ['192.168.1.41/24'];  {noi18n}
  a.Gateways := ['192.168.1.1'];  {noi18n}
  a.Dns := ['192.168.1.1'];  {noi18n}
  a.Metric := 35;
  a.Profile := 'Private';  {noi18n}
  a.Ssid := 'VanPhong-5G';  {noi18n}
  a.Bssid := '02:AA:BB:CC:DD:10';  {noi18n}
  a.Signal := 62;
  a.Channel := 44;
  a.WifiStd := '802.11ax (Wi-Fi 6/6E)';  {noi18n}
  a.WifiAuth := 'WPA2-Personal';  {noi18n}
  a.WifiCipher := 'CCMP (AES)';  {noi18n}
  a.RxMbps := 866.7;
  a.TxMbps := 780;
  a.DrvProvider := 'Intel';  {noi18n}
  a.DrvVersion := '22.200.0.6';  {noi18n}
  a.DrvDate := '2023-02-09';  {noi18n}
  a.HwId := 'PCI\VEN_8086&DEV_06F0';  {noi18n}
  a.RxBytes := 1234567890;
  a.TxBytes := 234567890;
  a := Add('vEthernet (WSL)', 'Hyper-V Virtual Ethernet Adapter', '02:15:5D:00:00:03', akVirtual, asUp);  {noi18n}
  a.IsVirtual := True;
  a.SpeedBps := 10000000000;
  a.Ipv4 := ['172.20.0.1/20'];  {noi18n}
  a := Add('Bluetooth Network Connection', 'Bluetooth Device (Personal Area Network)', '02:1A:2B:3C:4D:04', akBluetooth, asDown);  {noi18n}
  a := Add('USB Ethernet', 'USB 2.0 10/100M Ethernet Adapter', '', akEthernet, asNotPresent);  {noi18n}
  a.Index := -1;
  a.Problem := 28;
  a.HwId := 'USB\VID_0BDA&PID_8152';  {noi18n}
  SetLength(Result.Routes, 3);
  Result.Routes[0].Dest := '0.0.0.0/0';  {noi18n}
  Result.Routes[0].NextHop := '192.168.1.1';  {noi18n}
  Result.Routes[0].IfIndex := 11;
  Result.Routes[0].IfName := 'Ethernet';  {noi18n}
  Result.Routes[0].Metric := 25;
  Result.Routes[1].Dest := '0.0.0.0/0';  {noi18n}
  Result.Routes[1].NextHop := '192.168.1.1';  {noi18n}
  Result.Routes[1].IfIndex := 12;
  Result.Routes[1].IfName := 'Wi-Fi';  {noi18n}
  Result.Routes[1].Metric := 35;
  Result.Routes[2].Dest := '192.168.1.0/24';  {noi18n}
  Result.Routes[2].NextHop := '0.0.0.0';  {noi18n}
  Result.Routes[2].IfIndex := 11;
  Result.Routes[2].IfName := 'Ethernet';  {noi18n}
  Result.Routes[2].Metric := 281;
  SetLength(Result.Firewall, 3);
  Result.Firewall[0].Name := 'Domain';  {noi18n}
  Result.Firewall[0].Enabled := 'True';  {noi18n}
  Result.Firewall[0].InAction := 'NotConfigured';  {noi18n}
  Result.Firewall[1].Name := 'Private';  {noi18n}
  Result.Firewall[1].Enabled := 'True';  {noi18n}
  Result.Firewall[1].InAction := 'NotConfigured';  {noi18n}
  Result.Firewall[2].Name := 'Public';  {noi18n}
  Result.Firewall[2].Enabled := 'True';  {noi18n}
  Result.Firewall[2].InAction := 'NotConfigured';  {noi18n}
  Result.FwProducts := 'Windows Defender';  {noi18n}
  SetLength(Result.Shares, 4);
  Result.Shares[0].Name := 'KeToan';  {noi18n}
  Result.Shares[0].Path := 'D:\KeToan';  {noi18n}
  Result.Shares[0].Access := 'Everyone: Allow Full';  {noi18n}
  Result.Shares[1].Name := 'Scan';  {noi18n}
  Result.Shares[1].Path := 'D:\Scan';  {noi18n}
  Result.Shares[1].Access := 'Everyone: Allow Change';  {noi18n}
  Result.Shares[2].Name := 'ADMIN$';  {noi18n}
  Result.Shares[2].Path := 'C:\Windows';  {noi18n}
  Result.Shares[2].Desc := 'Remote Admin';  {noi18n}
  Result.Shares[2].Special := True;
  Result.Shares[3].Name := 'C$';  {noi18n}
  Result.Shares[3].Path := 'C:\';  {noi18n}
  Result.Shares[3].Desc := 'Default share';  {noi18n}
  Result.Shares[3].Special := True;
  SetLength(Result.Mapped, 1);
  Result.Mapped[0].Local := 'Z:';  {noi18n}
  Result.Mapped[0].Remote := '\\NAS\Chung';  {noi18n}
  Result.Mapped[0].Status := 'OK';  {noi18n}
  Result.Discovery.Values['Domain'] := 'off';  {noi18n}
  Result.Discovery.Values['Private'] := 'on';  {noi18n}
  Result.Discovery.Values['Public'] := 'off';  {noi18n}
  Result.FileSharing.Values['Domain'] := 'off';  {noi18n}
  Result.FileSharing.Values['Private'] := 'on';  {noi18n}
  Result.FileSharing.Values['Public'] := 'off';  {noi18n}
  Result.Smb1 := 'False';  {noi18n}
  Result.SmbSign := 'False';  {noi18n}
  Result.SmbEncrypt := 'False';  {noi18n}
end;

{ ---------- bộ đếm lưu lượng ---------- }

{$IFDEF WINDOWS}
type
  TMibIfRow = record
    wszName: array[0..255] of WideChar;
    dwIndex, dwType, dwMtu, dwSpeed, dwPhysAddrLen: DWORD;
    bPhysAddr: array[0..7] of Byte;
    dwAdminStatus, dwOperStatus, dwLastChange, dwInOctets, dwInUcastPkts, dwInNUcastPkts, dwInDiscards, dwInErrors,
      dwInUnknownProtos, dwOutOctets, dwOutUcastPkts, dwOutNUcastPkts, dwOutDiscards, dwOutErrors, dwOutQLen, dwDescrLen: DWORD;
    bDescr: array[0..255] of Byte;
  end;
  PMibIfRow = ^TMibIfRow;

function GetIfTable(pIfTable: Pointer; var pdwSize: ULONG; bOrder: BOOL): DWORD; stdcall; external 'iphlpapi.dll';
function GetExtendedTcpTable(pTcpTable: Pointer; var pdwSize: DWORD; bOrder: BOOL; ulAf: ULONG; TableClass: Integer;
  Reserved: ULONG): DWORD; stdcall; external 'iphlpapi.dll';
function GetExtendedUdpTable(pUdpTable: Pointer; var pdwSize: DWORD; bOrder: BOOL; ulAf: ULONG; TableClass: Integer;
  Reserved: ULONG): DWORD; stdcall; external 'iphlpapi.dll';

type
  TTnkProcEntry = record
    dwSize, cntUsage, th32ProcessID: DWORD;
    th32DefaultHeapID: PtrUInt;
    th32ModuleID, cntThreads, th32ParentProcessID: DWORD;
    pcPriClassBase: LongInt;
    dwFlags: DWORD;
    szExeFile: array[0..259] of WideChar;
  end;

function TnkSnapshot(dwFlags, th32ProcessID: DWORD): THandle; stdcall; external 'kernel32.dll' name 'CreateToolhelp32Snapshot';
function TnkProcFirst(hSnapshot: THandle; var lppe: TTnkProcEntry): BOOL; stdcall; external 'kernel32.dll' name 'Process32FirstW';
function TnkProcNext(hSnapshot: THandle; var lppe: TTnkProcEntry): BOOL; stdcall; external 'kernel32.dll' name 'Process32NextW';
{$ENDIF}

function ReadIfCounters(out L: TIfCounterArray): Boolean;
{$IFDEF WINDOWS}
var
  buf: array of Byte;
  sz: ULONG;
  n, i: Integer;
  row: PMibIfRow;
begin
  L := nil;
  sz := 0;
  GetIfTable(nil, sz, False);
  if sz = 0 then
    Exit(False);
  SetLength(buf, sz + 1024);
  sz := Length(buf);
  if GetIfTable(@buf[0], sz, False) <> 0 then
    Exit(False);
  n := PDWORD(@buf[0])^;
  SetLength(L, n);
  row := PMibIfRow(@buf[4]);
  for i := 0 to n - 1 do
  begin
    L[i].Key := IntToStr(row^.dwIndex);
    L[i].Rx := row^.dwInOctets;
    L[i].Tx := row^.dwOutOctets;
    Inc(row);
  end;
  Result := True;
end;
{$ELSE}
var
  sl: TStringList;
  i, p: Integer;
  f: TStringArray;
begin
  L := nil;
  Result := False;
  if not FileExists('/proc/net/dev') then  {noi18n}
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/net/dev');  {noi18n}
    except
      Exit;
    end;
    for i := 2 to sl.Count - 1 do
    begin
      p := Pos(':', sl[i]);
      if p = 0 then
        Continue;
      f := Copy(sl[i], p + 1, MaxInt).Split([' '], TStringSplitOptions.ExcludeEmpty);
      if Length(f) < 9 then
        Continue;
      SetLength(L, Length(L) + 1);
      L[High(L)].Key := Trim(Copy(sl[i], 1, p - 1));
      L[High(L)].Rx := StrToQWordDef(f[0], 0);
      L[High(L)].Tx := StrToQWordDef(f[8], 0);
    end;
    Result := True;
  finally
    sl.Free;
  end;
end;
{$ENDIF}

{ ---------- kết nối đang mở ---------- }

function Ip6ToStr(const B: array of Byte): string;
var
  w: array[0..7] of Word;
  i, bs, bl, cs, cl: Integer;
begin
  if Length(B) < 16 then
    Exit('');
  for i := 0 to 7 do
    w[i] := (B[i * 2] shl 8) or B[i * 2 + 1];
  // ::ffff:a.b.c.d
  if (w[0] = 0) and (w[1] = 0) and (w[2] = 0) and (w[3] = 0) and (w[4] = 0) and (w[5] = $FFFF) then
    Exit(Format('::ffff:%d.%d.%d.%d', [B[12], B[13], B[14], B[15]]));  {noi18n}
  // dãy 0 dài nhất (≥ 2 nhóm) viết thành ::
  bs := -1; bl := 0; cs := -1; cl := 0;
  for i := 0 to 7 do
    if w[i] = 0 then
    begin
      if cs < 0 then
      begin
        cs := i;
        cl := 0;
      end;
      Inc(cl);
      if cl > bl then
      begin
        bs := cs;
        bl := cl;
      end;
    end
    else
      cs := -1;
  if bl < 2 then
    bs := -1;
  Result := '';
  i := 0;
  while i <= 7 do
  begin
    if i = bs then
    begin
      Result := Result + '::';
      Inc(i, bl);
      Continue;
    end;
    if (Result <> '') and (Result[Length(Result)] <> ':') then
      Result := Result + ':';
    Result := Result + LowerCase(IntToHex(w[i], 1));
    Inc(i);
  end;
end;

function AddrPort(const Addr: string; Port: Word; V6: Boolean): string;
begin
  if V6 then
    Result := '[' + Addr + ']:' + IntToStr(Port)
  else
    Result := Addr + ':' + IntToStr(Port);
end;

{$IFDEF WINDOWS}
function ProcessNameMap: TStringList;
var
  snap: THandle;
  pe: TTnkProcEntry;
begin
  Result := TStringList.Create;
  snap := TnkSnapshot(2, 0);
  if snap <> INVALID_HANDLE_VALUE then
  begin
    pe := Default(TTnkProcEntry);
    pe.dwSize := SizeOf(pe);
    if TnkProcFirst(snap, pe) then
      repeat
        Result.Values[IntToStr(pe.th32ProcessID)] := UTF8Encode(UnicodeString(PWideChar(@pe.szExeFile[0])));
      until not TnkProcNext(snap, pe);
    CloseHandle(snap);
  end;
  Result.Values['4'] := 'System';  {noi18n}
end;
{$ELSE}
function ProcessNameMap: TStringList;
var
  sp: TSearchRec;
begin
  Result := TStringList.Create;
  if FindFirst('/proc/*', faDirectory, sp) = 0 then  {noi18n}
  begin
    repeat
      if (sp.Name <> '') and (sp.Name[1] in ['0'..'9']) then
        Result.Values[sp.Name] := Trim(ReadText('/proc/' + sp.Name + '/comm'));  {noi18n}
    until FindNext(sp) <> 0;
    FindClose(sp);
  end;
end;
{$ENDIF}

function TcpStateName(St: Integer): string;
const
  N: array[1..12] of string = ('CLOSED', 'LISTEN', 'SYN_SENT', 'SYN_RCVD', 'ESTABLISHED', 'FIN_WAIT1', 'FIN_WAIT2',  {noi18n}
    'CLOSE_WAIT', 'CLOSING', 'LAST_ACK', 'TIME_WAIT', 'DELETE_TCB');  {noi18n}
begin
  if (St >= 1) and (St <= 12) then
    Result := N[St]
  else
    Result := IntToStr(St);
end;

{$IFDEF WINDOWS}
function NetIp(D: DWORD): TIPv4;
begin
  Result := ((D and $FF) shl 24) or (((D shr 8) and $FF) shl 16) or (((D shr 16) and $FF) shl 8) or ((D shr 24) and $FF);
end;

function NetPort(D: DWORD): Word;
begin
  Result := Word(((D and $FF) shl 8) or ((D shr 8) and $FF));
end;

function ListConnections(out Rows: TConnArray): Boolean;
var
  buf: array of Byte;
  sz: DWORD;
  n, i, k: Integer;
  p: PDWORD;
  pb: PByte;
  names: TStringList;
  a: array[0..15] of Byte;
begin
  Rows := nil;
  names := ProcessNameMap;
  try
    // TCP (TCP_TABLE_OWNER_PID_ALL = 5): dwState, dwLocalAddr, dwLocalPort, dwRemoteAddr, dwRemotePort, dwOwningPid
    sz := 0;
    GetExtendedTcpTable(nil, sz, True, 2, 5, 0);
    if sz > 0 then
    begin
      SetLength(buf, sz + 4096);
      sz := Length(buf);
      if GetExtendedTcpTable(@buf[0], sz, True, 2, 5, 0) = 0 then
      begin
        n := PDWORD(@buf[0])^;
        p := PDWORD(@buf[4]);
        k := Length(Rows);
        SetLength(Rows, k + n);
        for i := 0 to n - 1 do
        begin
          Rows[k + i].Proto := 'TCP';  {noi18n}
          Rows[k + i].State := TcpStateName(p[0]);
          Rows[k + i].LocalIp := NetIp(p[1]);
          Rows[k + i].LocalPort := NetPort(p[2]);
          Rows[k + i].RemoteIp := NetIp(p[3]);
          Rows[k + i].RemotePort := NetPort(p[4]);
          Rows[k + i].Pid := p[5];
          Inc(p, 6);
        end;
      end;
    end;
    // TCP IPv6 (AF_INET6 = 23): ucLocalAddr[16], dwLocalScopeId, dwLocalPort, ucRemoteAddr[16], dwRemoteScopeId,
    // dwRemotePort, dwState, dwOwningPid – 56 byte / dòng
    sz := 0;
    GetExtendedTcpTable(nil, sz, True, 23, 5, 0);
    if sz > 0 then
    begin
      SetLength(buf, sz + 4096);
      sz := Length(buf);
      if GetExtendedTcpTable(@buf[0], sz, True, 23, 5, 0) = 0 then
      begin
        n := PDWORD(@buf[0])^;
        pb := @buf[4];
        k := Length(Rows);
        SetLength(Rows, k + n);
        for i := 0 to n - 1 do
        begin
          Rows[k + i].Proto := 'TCP';  {noi18n}
          Rows[k + i].V6 := True;
          Move(pb[0], a[0], 16);
          Rows[k + i].LocalAddr := Ip6ToStr(a);
          Rows[k + i].LocalPort := NetPort(PDWORD(pb + 20)^);
          Move(pb[24], a[0], 16);
          Rows[k + i].RemoteAddr := Ip6ToStr(a);
          Rows[k + i].RemotePort := NetPort(PDWORD(pb + 44)^);
          Rows[k + i].State := TcpStateName(PDWORD(pb + 48)^);
          Rows[k + i].Pid := PDWORD(pb + 52)^;
          Inc(pb, 56);
        end;
      end;
    end;
    // UDP (UDP_TABLE_OWNER_PID = 1): dwLocalAddr, dwLocalPort, dwOwningPid
    sz := 0;
    GetExtendedUdpTable(nil, sz, True, 2, 1, 0);
    if sz > 0 then
    begin
      SetLength(buf, sz + 4096);
      sz := Length(buf);
      if GetExtendedUdpTable(@buf[0], sz, True, 2, 1, 0) = 0 then
      begin
        n := PDWORD(@buf[0])^;
        p := PDWORD(@buf[4]);
        k := Length(Rows);
        SetLength(Rows, k + n);
        for i := 0 to n - 1 do
        begin
          Rows[k + i].Proto := 'UDP';  {noi18n}
          Rows[k + i].LocalIp := NetIp(p[0]);
          Rows[k + i].LocalPort := NetPort(p[1]);
          Rows[k + i].Pid := p[2];
          Inc(p, 3);
        end;
      end;
    end;
    // UDP IPv6: ucLocalAddr[16], dwLocalScopeId, dwLocalPort, dwOwningPid – 28 byte / dòng
    sz := 0;
    GetExtendedUdpTable(nil, sz, True, 23, 1, 0);
    if sz > 0 then
    begin
      SetLength(buf, sz + 4096);
      sz := Length(buf);
      if GetExtendedUdpTable(@buf[0], sz, True, 23, 1, 0) = 0 then
      begin
        n := PDWORD(@buf[0])^;
        pb := @buf[4];
        k := Length(Rows);
        SetLength(Rows, k + n);
        for i := 0 to n - 1 do
        begin
          Rows[k + i].Proto := 'UDP';  {noi18n}
          Rows[k + i].V6 := True;
          Move(pb[0], a[0], 16);
          Rows[k + i].LocalAddr := Ip6ToStr(a);
          Rows[k + i].LocalPort := NetPort(PDWORD(pb + 20)^);
          Rows[k + i].RemoteAddr := '::';  {noi18n}
          Rows[k + i].Pid := PDWORD(pb + 24)^;
          Inc(pb, 28);
        end;
      end;
    end;
    for i := 0 to High(Rows) do
    begin
      if not Rows[i].V6 then
      begin
        Rows[i].LocalAddr := IpToStr(Rows[i].LocalIp);
        Rows[i].RemoteAddr := IpToStr(Rows[i].RemoteIp);
      end;
      if Rows[i].Pid = 4 then
        Rows[i].Process := 'System'  {noi18n}
      else if Rows[i].Pid = 0 then
        Rows[i].Process := 'System Idle'  {noi18n}
      else
        Rows[i].Process := names.Values[IntToStr(Rows[i].Pid)];
    end;
  finally
    names.Free;
  end;
  Result := True;
end;
{$ELSE}
{ /proc/net/tcp: "0100007F:1F90" – IP 32 bit kiểu little-endian (hex), cổng hex }
function HexIp(const H: string): TIPv4;
var
  v: LongWord;
begin
  v := StrToDWordDef('$' + H, 0);
  Result := ((v and $FF) shl 24) or (((v shr 8) and $FF) shl 16) or (((v shr 16) and $FF) shl 8) or ((v shr 24) and $FF);
end;

{ /proc/net/tcp6: 32 ký tự hex = 4 từ 32 bit, mỗi từ theo thứ tự byte của máy (little-endian) }
function HexIp6(const H: string): string;
var
  b: array[0..15] of Byte;
  i, j: Integer;
  v: LongWord;
begin
  for i := 0 to 3 do
  begin
    v := StrToDWordDef('$' + Copy(H, i * 8 + 1, 8), 0);
    for j := 0 to 3 do
      b[i * 4 + j] := (v shr (8 * j)) and $FF;
  end;
  Result := Ip6ToStr(b);
end;

procedure ReadProcNet(const FN, AProto: string; Inodes: TStringList; var Rows: TConnArray);
var
  sl: TStringList;
  i, st, c: Integer;
  f: TStringArray;
  spid: string;
  six: Boolean;
begin
  if not FileExists(FN) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
    except
      Exit;
    end;
    for i := 1 to sl.Count - 1 do
    begin
      f := Trim(sl[i]).Split([' '], TStringSplitOptions.ExcludeEmpty);
      if Length(f) < 10 then
        Continue;
      SetLength(Rows, Length(Rows) + 1);
      with Rows[High(Rows)] do
      begin
        Proto := AProto;
        c := Pos(':', f[1]);
        six := c > 9;
        V6 := six;
        if six then
        begin
          LocalAddr := HexIp6(Copy(f[1], 1, c - 1));
          LocalPort := StrToIntDef('$' + Copy(f[1], c + 1, 4), 0);
          c := Pos(':', f[2]);
          RemoteAddr := HexIp6(Copy(f[2], 1, c - 1));
          RemotePort := StrToIntDef('$' + Copy(f[2], c + 1, 4), 0);
        end
        else
        begin
          LocalIp := HexIp(Copy(f[1], 1, 8));
          LocalPort := StrToIntDef('$' + Copy(f[1], 10, 4), 0);
          RemoteIp := HexIp(Copy(f[2], 1, 8));
          RemotePort := StrToIntDef('$' + Copy(f[2], 10, 4), 0);
          LocalAddr := IpToStr(LocalIp);
          RemoteAddr := IpToStr(RemoteIp);
        end;
        st := StrToIntDef('$' + f[3], 0);
        if Proto = 'TCP' then  {noi18n}
        begin
          // mã trạng thái Linux: 1 ESTABLISHED … 10 LISTEN
          case st of
            1: State := 'ESTABLISHED';  {noi18n}
            2: State := 'SYN_SENT';  {noi18n}
            3: State := 'SYN_RCVD';  {noi18n}
            4: State := 'FIN_WAIT1';  {noi18n}
            5: State := 'FIN_WAIT2';  {noi18n}
            6: State := 'TIME_WAIT';  {noi18n}
            7: State := 'CLOSED';  {noi18n}
            8: State := 'CLOSE_WAIT';  {noi18n}
            9: State := 'LAST_ACK';  {noi18n}
            10: State := 'LISTEN';  {noi18n}
            11: State := 'CLOSING';  {noi18n}
          else
            State := IntToStr(st);
          end;
        end;
        spid := Inodes.Values[f[9]];
        Pid := StrToIntDef(spid, -1);
        if Pid > 0 then
          Process := Trim(ReadText('/proc/' + spid + '/comm'));  {noi18n}
      end;
    end;
  finally
    sl.Free;
  end;
end;

function ListConnections(out Rows: TConnArray): Boolean;
var
  inodes: TStringList;
  sp, sf: TSearchRec;
  lnk: string;
begin
  Rows := nil;
  inodes := TStringList.Create;
  try
    // inode socket → tiến trình (chỉ đọc được tiến trình của chính người dùng; còn lại để trống)
    if FindFirst('/proc/*', faDirectory, sp) = 0 then  {noi18n}
    begin
      repeat
        if (sp.Name <> '') and (sp.Name[1] in ['0'..'9']) then
          if FindFirst('/proc/' + sp.Name + '/fd/*', faAnyFile, sf) = 0 then  {noi18n}
          begin
            repeat
              lnk := fpReadLink('/proc/' + sp.Name + '/fd/' + sf.Name);  {noi18n}
              if Pos('socket:[', lnk) = 1 then  {noi18n}
                inodes.Values[Copy(lnk, 9, Length(lnk) - 9)] := sp.Name;
            until FindNext(sf) <> 0;
            FindClose(sf);
          end;
      until FindNext(sp) <> 0;
      FindClose(sp);
    end;
    ReadProcNet('/proc/net/tcp', 'TCP', inodes, Rows);  {noi18n}
    ReadProcNet('/proc/net/tcp6', 'TCP', inodes, Rows);  {noi18n}
    ReadProcNet('/proc/net/udp', 'UDP', inodes, Rows);  {noi18n}
    ReadProcNet('/proc/net/udp6', 'UDP', inodes, Rows);  {noi18n}
  finally
    inodes.Free;
  end;
  Result := True;
end;
{$ENDIF}

function DemoConnections: TConnArray;
var
  L: TConnArray;
  me: TIPv4;

  procedure Add(const Pr, Proc: string; LI: TIPv4; LP: Word; R: TIPv4; RP: Word; const St: string);
  begin
    SetLength(L, Length(L) + 1);
    with L[High(L)] do
    begin
      Proto := Pr;
      Process := Proc;
      LocalIp := LI;
      LocalPort := LP;
      RemoteIp := R;
      RemotePort := RP;
      State := St;
      Pid := 1000 + Length(L);
      LocalAddr := IpToStr(LI);
      RemoteAddr := IpToStr(R);
    end;
  end;

begin
  L := nil;
  StrToIp('192.168.1.25', me);  {noi18n}
  Add('TCP', 'chrome.exe', me, 50112, $C6336410, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'chrome.exe', me, 50113, $C6336411, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'chrome.exe', me, 50114, $CB007105, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'chrome.exe', me, 50120, $C0000221, 443, 'TIME_WAIT');  {noi18n}
  Add('TCP', 'Teams.exe', me, 50130, $CB007107, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'Teams.exe', me, 50131, $CB007108, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'OneDrive.exe', me, 50140, $C6336420, 443, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'explorer.exe', me, 50150, $C0A8010A, 445, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'mstsc.exe', me, 50160, $C0A80114, 3389, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'svchost.exe', me, 50170, $C0A80101, 80, 'ESTABLISHED');  {noi18n}
  Add('TCP', 'svchost.exe', 0, 135, 0, 0, 'LISTEN');  {noi18n}
  Add('TCP', 'System', 0, 445, 0, 0, 'LISTEN');  {noi18n}
  Add('TCP', 'tNetKit.exe', 0, 8787, 0, 0, 'LISTEN');  {noi18n}
  Add('UDP', 'svchost.exe', 0, 5353, 0, 0, '');  {noi18n}
  Add('UDP', 'svchost.exe', 0, 1900, 0, 0, '');  {noi18n}
  Add('TCP', 'mysqld.exe', 0, 3306, 0, 0, 'LISTEN');  {noi18n}
  Add('TCP', 'AnyDesk.exe', 0, 7070, 0, 0, 'LISTEN');  {noi18n}
  Add('TCP', 'node.exe', $7F000001, 3000, 0, 0, 'LISTEN');  {noi18n}
  Add('TCP', 'svchost.exe', 0, 3389, 0, 0, 'LISTEN');  {noi18n}
  SetLength(L, Length(L) + 1);
  with L[High(L)] do
  begin
    Proto := 'TCP';  {noi18n}
    Process := 'svchost.exe';  {noi18n}
    V6 := True;
    LocalAddr := '::';  {noi18n}
    RemoteAddr := '::';  {noi18n}
    LocalPort := 3389;
    State := 'LISTEN';  {noi18n}
    Pid := 1100;
  end;
  Result := L;
end;

end.
