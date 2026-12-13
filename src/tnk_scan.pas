{ tNetKit – bộ máy quét mạng (CHỈ ĐỌC – chỉ gửi gói thăm dò, không đăng nhập, không thay đổi gì trên thiết bị).
  Mỗi địa chỉ: ping ICMP → (không trả lời) thử nhanh vài cổng TCP → (Windows, cùng mạng LAN) ARP →
  máy đang bật thì lấy MAC, nhà sản xuất, tên DNS, tên NetBIOS, quét cổng (nếu chọn), đọc banner, đoán loại thiết bị.
  Nhiều luồng làm việc lấy địa chỉ từ một bộ đếm chung. Giao diện / dòng lệnh hỏi Version định kỳ rồi đọc kết quả
  (luồng nền không gọi ngược vào giao diện). Không phụ thuộc LCL. }
unit tnk_scan;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net, tnk_sock, tnk_ports;

type
  TOpenPort = record
    Port: Word;
    Banner: string;
  end;
  TOpenPorts = array of TOpenPort;

  TDevKind = (dkUnknown, dkRouter, dkPc, dkServer, dkPrinter, dkCamera, dkNas, dkPhone, dkIot, dkNetwork, dkVm);

  { kết quả một địa chỉ – sau khi luồng làm việc ghi xong (Done = True) thì chỉ đọc }
  TDevice = class
  public
    Ip: TIPv4;
    Alive: Boolean;
    Method: string;          // ICMP / TCP / ARP – cách phát hiện máy đang bật
    RttMs, Ttl: Integer;
    Mac, Vendor: string;
    HostName: string;        // DNS ngược
    NbName, NbGroup, NbUser: string;   // NetBIOS
    Shares: TStringArray;    // thư mục chia sẻ SMB (khi Opt.Shares)
    Ports: TOpenPorts;
    PortsScanned: Boolean;
    Kind: TDevKind;
    OsGuess: string;
    IsSelf, IsGateway: Boolean;
    IsDns: Boolean;          // là máy chủ DNS máy này đang dùng (lúc quét)
    Done: Boolean;
    function IpText: string;
    { tên hiển thị: NetBIOS → DNS (bỏ đuôi miền) }
    function DisplayName: string;
    function PortsText(MaxShow: Integer = 12): string;
    function HasPort(P: Word): Boolean;
    function Clone: TDevice;
  end;
  TDeviceArray = array of TDevice;

  TScanOptions = record
    Targets: string;
    Threads: Integer;        // luồng làm việc (mặc định 64)
    TimeoutMs: Integer;      // chờ trả lời mỗi lần thăm dò (mặc định 700)
    PortSpec: string;        // '' = không quét cổng; 'quick' | 'common' | 'all' | "22,80,443"
    Resolve: Boolean;        // tên DNS ngược
    NetBios: Boolean;        // tên NetBIOS (máy Windows / Samba)
    Banners: Boolean;        // đọc dòng chào dịch vụ trên cổng mở
    Shares: Boolean;         // liệt kê thư mục chia sẻ SMB (cổng 445 mở) – chỉ đọc danh sách
    KeepDead: Boolean;       // giữ cả địa chỉ không trả lời trong kết quả
    Mdns: Boolean;           // máy chưa có tên: hỏi tên .local qua mDNS (Apple, máy in, Linux, IoT – cùng mạng)
  end;

  TScanner = class;

  TScanWorker = class(TThread)
  private
    FOwner: TScanner;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TScanner);
  end;

  { TScanner – chạy ngay khi Start; đọc tiến độ bằng Done / Total / Version, kết quả bằng Snapshot }
  TScanner = class(TThread)
  private
    FOpt: TScanOptions;
    FTargets: TIpArray;
    FPorts: TPortArray;
    FDevs: array of TDevice;
    FNext, FDone, FAlive, FVersion: LongInt;
    FCancel: Boolean;
    FLock: TRTLCriticalSection;
    FSelfIps, FGateways, FDnsIps: array of TIPv4;
    FLocalNets: array of record Net, Mask: TIPv4; end;
    FStarted, FFinishedAt: TDateTime;
    FError: string;
    FFinished: Boolean;
    function IsLocal(Ip: TIPv4): Boolean;
    procedure ScanOne(I: Integer);
    procedure GuessKind(D: TDevice);
  protected
    procedure Execute; override;
  public
    constructor Create(const Opt: TScanOptions);
    destructor Destroy; override;
    { kiểm tra dải & cổng trước khi chạy (False + Err nếu sai) }
    class function Validate(const Opt: TScanOptions; out Count: Integer; out Err: string): Boolean;
    procedure Cancel;
    function Total: Integer;
    function DoneCount: Integer;
    function AliveCount: Integer;
    function Version: Integer;
    function Finished: Boolean;
    function Cancelled: Boolean;
    { bản sao các máy đã xong (đang bật, hoặc mọi địa chỉ nếu KeepDead) – người gọi giải phóng }
    function Snapshot: TDeviceArray;
    property Options: TScanOptions read FOpt;
    property Started: TDateTime read FStarted;
    property FinishedAt: TDateTime read FFinishedAt;
    property Error: string read FError;
  end;

function DefaultScanOptions: TScanOptions;
{ máy chủ DNS máy này đang dùng (IPv4; bản mẫu TNK_DEMO: 192.168.1.1 + 8.8.8.8) }
function CurrentDnsServers: TStringArray;
function KindName(K: TDevKind): string;
function KindIcon(K: TDevKind): string;
procedure FreeDevices(var A: TDeviceArray);
{ quét cổng một máy (dùng ở thẻ Công cụ / dòng lệnh --ports) }
function ScanHostPorts(Ip: TIPv4; const Ports: TPortArray; TimeoutMs: Integer; Banners: Boolean;
  Cancel: PBoolean = nil): TOpenPorts;

implementation

uses
  Math, StrUtils, tnk_oui, tnk_i18n, tnk_discover, tnk_dns, tnk_sys;

function CurrentDnsServers: TStringArray;
begin
  if EnvUtf8('TNK_DEMO') = '1' then
    Result := ['192.168.1.1', '8.8.8.8']  {noi18n}
  else
    Result := SystemDnsServers;
end;

function DefaultScanOptions: TScanOptions;
begin
  Result := Default(TScanOptions);
  Result.Threads := 64;
  Result.TimeoutMs := 700;
  Result.PortSpec := 'quick';
  Result.Resolve := True;
  Result.NetBios := True;
  Result.Banners := False;
end;

function KindName(K: TDevKind): string;
begin
  case K of
    dkRouter: Result := _('Router / cổng mạng');
    dkPc: Result := _('Máy tính');
    dkServer: Result := _('Máy chủ');
    dkPrinter: Result := _('Máy in');
    dkCamera: Result := _('Camera / đầu ghi');
    dkNas: Result := _('NAS');
    dkPhone: Result := _('Điện thoại / máy tính bảng');
    dkIot: Result := _('Thiết bị IoT');
    dkNetwork: Result := _('Thiết bị mạng');
    dkVm: Result := _('Máy ảo');
  else
    Result := '';
  end;
end;

function KindIcon(K: TDevKind): string;
begin
  case K of
    dkRouter: Result := 'router';
    dkPc: Result := 'monitor';
    dkServer: Result := 'server';
    dkPrinter: Result := 'printer';
    dkCamera: Result := 'cctv';
    dkNas: Result := 'hard-drive';
    dkPhone: Result := 'smartphone';
    dkIot: Result := 'cpu';
    dkNetwork: Result := 'network';
    dkVm: Result := 'box';
  else
    Result := 'circle-help';
  end;
end;

procedure FreeDevices(var A: TDeviceArray);
var
  i: Integer;
begin
  for i := 0 to High(A) do
    A[i].Free;
  A := nil;
end;

{ ---------- TDevice ---------- }

function TDevice.IpText: string;
begin
  Result := IpToStr(Ip);
end;

function TDevice.DisplayName: string;
var
  k: Integer;
begin
  if NbName <> '' then
    Exit(NbName);
  Result := HostName;
  k := Pos('.', Result);
  if (k > 1) and not IsIpText(Result) then
    Result := Copy(Result, 1, k - 1);
end;

function TDevice.PortsText(MaxShow: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Ports) do
  begin
    if i >= MaxShow then
    begin
      Result := Result + ', …';
      Break;
    end;
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + IntToStr(Ports[i].Port);
  end;
end;

function TDevice.HasPort(P: Word): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(Ports) do
    if Ports[i].Port = P then
      Exit(True);
  Result := False;
end;

function TDevice.Clone: TDevice;
begin
  Result := TDevice.Create;
  Result.Ip := Ip;
  Result.Alive := Alive;
  Result.Method := Method;
  Result.RttMs := RttMs;
  Result.Ttl := Ttl;
  Result.Mac := Mac;
  Result.Vendor := Vendor;
  Result.HostName := HostName;
  Result.NbName := NbName;
  Result.NbGroup := NbGroup;
  Result.NbUser := NbUser;
  Result.Shares := Copy(Shares);
  Result.Ports := Copy(Ports);
  Result.PortsScanned := PortsScanned;
  Result.Kind := Kind;
  Result.OsGuess := OsGuess;
  Result.IsSelf := IsSelf;
  Result.IsGateway := IsGateway;
  Result.IsDns := IsDns;
  Result.Done := Done;
end;

{ ---------- quét cổng một máy ---------- }

function ScanHostPorts(Ip: TIPv4; const Ports: TPortArray; TimeoutMs: Integer; Banners: Boolean;
  Cancel: PBoolean): TOpenPorts;
var
  st: TPortStates;
  ms, i, n: Integer;
begin
  Result := nil;
  if Length(Ports) = 0 then
    Exit;
  TcpSweep(Ip, Ports, TimeoutMs, st, ms, Cancel);
  n := 0;
  for i := 0 to High(Ports) do
    if st[i] = psOpen then
    begin
      SetLength(Result, n + 1);
      Result[n].Port := Ports[i];
      if Banners and not ((Cancel <> nil) and Cancel^) then
        Result[n].Banner := TcpBanner(Ip, Ports[i], Max(TimeoutMs, 1200), BannerProbe(Ports[i]));
      Inc(n);
    end;
end;

{ ---------- luồng làm việc ---------- }

constructor TScanWorker.Create(AOwner: TScanner);
begin
  FOwner := AOwner;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TScanWorker.Execute;
var
  i: Integer;
begin
  while not FOwner.FCancel do
  begin
    i := InterLockedIncrement(FOwner.FNext) - 1;
    if i > High(FOwner.FTargets) then
      Break;
    try
      FOwner.ScanOne(i);
    except
      // một địa chỉ lỗi không dừng cả lần quét
    end;
    InterLockedIncrement(FOwner.FDone);
    InterLockedIncrement(FOwner.FVersion);
  end;
end;

{ ---------- TScanner ---------- }

constructor TScanner.Create(const Opt: TScanOptions);
var
  err: string;
  ifs: TNetIfaceArray;
  i: Integer;
  dns: TStringArray;
  ip: TIPv4;
begin
  FOpt := Opt;
  if FOpt.Threads < 1 then
    FOpt.Threads := 64;
  FOpt.Threads := Min(FOpt.Threads, 256);
  if FOpt.TimeoutMs < 100 then
    FOpt.TimeoutMs := 700;
  InitCriticalSection(FLock);
  if not ParseTargets(FOpt.Targets, FTargets, err) then
    FError := err;
  if (FError = '') and (Trim(FOpt.PortSpec) <> '') and not ParsePorts(FOpt.PortSpec, FPorts, err) then
    FError := err;
  SetLength(FDevs, Length(FTargets));
  ifs := ListIfaces;
  SetLength(FSelfIps, Length(ifs));
  SetLength(FLocalNets, Length(ifs));
  for i := 0 to High(ifs) do
  begin
    FSelfIps[i] := ifs[i].Ip;
    FLocalNets[i].Net := ifs[i].Ip and ifs[i].Mask;
    FLocalNets[i].Mask := ifs[i].Mask;
    if ifs[i].Gateway <> 0 then
    begin
      SetLength(FGateways, Length(FGateways) + 1);
      FGateways[High(FGateways)] := ifs[i].Gateway;
    end;
  end;
  dns := CurrentDnsServers;
  for i := 0 to High(dns) do
    if StrToIp(dns[i], ip) then
    begin
      SetLength(FDnsIps, Length(FDnsIps) + 1);
      FDnsIps[High(FDnsIps)] := ip;
    end;
  FStarted := Now;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TScanner.Destroy;
var
  i: Integer;
begin
  FCancel := True;
  WaitFor;
  for i := 0 to High(FDevs) do
    FDevs[i].Free;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

class function TScanner.Validate(const Opt: TScanOptions; out Count: Integer; out Err: string): Boolean;
var
  t: TIpArray;
  p: TPortArray;
begin
  Count := 0;
  Result := ParseTargets(Opt.Targets, t, Err);
  if not Result then
    Exit;
  Count := Length(t);
  if Trim(Opt.PortSpec) <> '' then
    Result := ParsePorts(Opt.PortSpec, p, Err);
end;

function TScanner.IsLocal(Ip: TIPv4): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(FLocalNets) do
    if (Ip and FLocalNets[i].Mask) = FLocalNets[i].Net then
      Exit(True);
  Result := False;
end;

procedure TScanner.Execute;
var
  ws: array of TScanWorker;
  i, n: Integer;
  arp: TStringList;
  d: TDevice;
  mac: string;
begin
  if FError <> '' then
  begin
    FFinishedAt := Now;
    FFinished := True;
    Exit;
  end;
  n := Min(FOpt.Threads, Max(1, Length(FTargets)));
  SetLength(ws, n);
  for i := 0 to n - 1 do
    ws[i] := TScanWorker.Create(Self);
  for i := 0 to n - 1 do
  begin
    ws[i].WaitFor;
    ws[i].Free;
  end;
  {$IFNDEF WINDOWS}
  // lượt cuối (Linux / macOS): máy chặn cả ping lẫn TCP nhưng vẫn trả lời ARP (cùng mạng LAN) → coi là đang bật
  if not FCancel then
  begin
    arp := TStringList.Create;
    try
      ReadArpTable(arp);
      for i := 0 to High(FDevs) do
      begin
        d := FDevs[i];
        if (d = nil) or not IsLocal(d.Ip) then
          Continue;
        mac := arp.Values[d.IpText];
        if mac = '' then
          Continue;
        EnterCriticalSection(FLock);
        try
          if d.Mac = '' then
            d.Mac := mac;
          if d.Vendor = '' then
            d.Vendor := VendorOf(mac);
          if not d.Alive then
          begin
            d.Alive := True;
            d.Method := 'ARP';
            InterLockedIncrement(FAlive);
          end;
        finally
          LeaveCriticalSection(FLock);
        end;
      end;
    finally
      arp.Free;
    end;
  end;
  {$ENDIF}
  FFinishedAt := Now;
  FFinished := True;
  InterLockedIncrement(FVersion);
end;

procedure TScanner.ScanOne(I: Integer);
var
  d: TDevice;
  ip: TIPv4;
  r, ms, ttl, k: Integer;
  st: TPortStates;
  nb: TNbInfo;
  local: Boolean;
begin
  ip := FTargets[I];
  d := TDevice.Create;
  d.Ip := ip;
  d.RttMs := -1;
  local := IsLocal(ip);
  for k := 0 to High(FSelfIps) do
    if FSelfIps[k] = ip then
      d.IsSelf := True;
  for k := 0 to High(FGateways) do
    if FGateways[k] = ip then
      d.IsGateway := True;
  for k := 0 to High(FDnsIps) do
    if FDnsIps[k] = ip then
      d.IsDns := True;
  // 1. ping
  r := IcmpPing(ip, FOpt.TimeoutMs, ms, ttl);
  if r = 1 then
  begin
    d.Alive := True;
    d.Method := 'ICMP';
    d.RttMs := ms;
    d.Ttl := ttl;
  end;
  // 2. máy chặn ping (Windows mặc định chặn) → thử nhanh vài cổng TCP: mở hay bị từ chối đều là máy đang bật
  if not d.Alive and not FCancel then
    if TcpSweep(ip, DISCOVERY_PORTS, FOpt.TimeoutMs, st, ms, @FCancel) then
    begin
      d.Alive := True;
      d.Method := 'TCP';
      d.RttMs := ms;
    end;
  // 3. Windows: hỏi ARP trực tiếp (chỉ cùng mạng LAN)
  {$IFDEF WINDOWS}
  if local and not FCancel then
  begin
    d.Mac := ArpLookup(ip);
    if (d.Mac <> '') and not d.Alive then
    begin
      d.Alive := True;
      d.Method := 'ARP';
    end;
  end;
  {$ENDIF}
  if d.Alive and not FCancel then
  begin
    InterLockedIncrement(FAlive);
    {$IFNDEF WINDOWS}
    if local then
      d.Mac := ArpLookup(ip);
    {$ENDIF}
    if FOpt.NetBios then
      if NetBiosQuery(ip, Min(FOpt.TimeoutMs, 800), nb) then
      begin
        d.NbName := nb.Name;
        d.NbGroup := nb.Group;
        d.NbUser := nb.User;
        if (d.Mac = '') and local then
          d.Mac := nb.Mac;
      end;
    if FOpt.Resolve then
      d.HostName := ReverseDns(ip);
    if FOpt.Mdns and local and (d.HostName = '') and (d.NbName = '') and not FCancel then
      d.HostName := MdnsHostName(ip, Min(FOpt.TimeoutMs, 400));
    if d.Mac <> '' then
      d.Vendor := VendorOf(d.Mac);
    if (Length(FPorts) > 0) and not FCancel then
    begin
      d.Ports := ScanHostPorts(ip, FPorts, FOpt.TimeoutMs, FOpt.Banners, @FCancel);
      d.PortsScanned := not FCancel;
    end;
    if FOpt.Shares and not FCancel and (not d.PortsScanned or d.HasPort(445)) then
      d.Shares := ListSmbShares(ip, Min(FOpt.TimeoutMs, 800));
    GuessKind(d);
  end;
  d.Done := True;
  EnterCriticalSection(FLock);
  try
    FDevs[I] := d;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

{ đoán loại thiết bị & hệ điều hành – chỉ là gợi ý (ghi rõ "ước đoán" trên giao diện) }
procedure TScanner.GuessKind(D: TDevice);
var
  v: string;

  function VendorHas(const Words: array of string): Boolean;
  var
    w: string;
  begin
    for w in Words do
      if Pos(LowerCase(w), v) > 0 then
        Exit(True);
    Result := False;
  end;

begin
  v := LowerCase(D.Vendor);
  // hệ điều hành theo TTL ban đầu (64 Linux / macOS / Android · 128 Windows · 255 thiết bị mạng)
  if D.Ttl > 128 then
    D.OsGuess := _('Thiết bị mạng')
  else if D.Ttl > 64 then
    D.OsGuess := 'Windows'   {noi18n}
  else if D.Ttl > 0 then
    D.OsGuess := 'Linux / macOS / Unix';   {noi18n}
  if D.HasPort(135) or D.HasPort(3389) or (D.NbName <> '') and (D.Ttl > 64) and (D.Ttl <= 128) then
    D.OsGuess := 'Windows';   {noi18n}

  if D.IsGateway then
    D.Kind := dkRouter
  else if D.HasPort(9100) or D.HasPort(631) or D.HasPort(515) or
    VendorHas(['brother', 'canon', 'epson', 'kyocera', 'lexmark', 'ricoh', 'xerox', 'konica', 'sharp']) then
    D.Kind := dkPrinter
  else if D.HasPort(554) or D.HasPort(37777) or D.HasPort(8000) and VendorHas(['hikvision']) or
    VendorHas(['hikvision', 'dahua', 'uniview', 'axis comm', 'ezviz', 'imou', 'hanwha', 'vivotek']) then
    D.Kind := dkCamera
  else if VendorHas(['synology', 'qnap', 'western digital', 'asustor', 'buffalo', 'drobo', 'terramaster']) or
    D.HasPort(5000) and D.HasPort(5001) then
    D.Kind := dkNas
  else if VendorHas(['vmware', 'xensource', 'parallels', 'innotek']) or (Copy(D.Mac, 1, 8) = '00:15:5D') or
    (Copy(D.Mac, 1, 8) = '52:54:00') then
    D.Kind := dkVm
  else if D.HasPort(8006) then
    D.Kind := dkServer
  else if VendorHas(['cisco', 'mikrotik', 'routerboard', 'ubiquiti', 'tp-link', 'aruba', 'juniper', 'fortinet', 'zyxel',
    'netgear', 'ruijie', 'h3c', 'd-link', 'draytek', 'tenda', 'totolink']) and
    (D.HasPort(80) or D.HasPort(443) or D.HasPort(22) or D.HasPort(23) or D.HasPort(8291) or (D.Ttl > 128)) then
    D.Kind := dkNetwork
  else if D.HasPort(445) or D.HasPort(3389) or D.HasPort(135) then
  begin
    if D.HasPort(53) or D.HasPort(88) or D.HasPort(389) or D.HasPort(1433) then
      D.Kind := dkServer
    else
      D.Kind := dkPc;
  end
  else if D.HasPort(22) and (D.HasPort(80) or D.HasPort(443) or D.HasPort(3306) or D.HasPort(5432)) then
    D.Kind := dkServer
  else if VendorHas(['espressif', 'tuya', 'shelly', 'sonoff', 'itead', 'xiaomi', 'broadlink', 'yeelight', 'nest']) then
    D.Kind := dkIot
  else if IsLocalMac(D.Mac) or VendorHas(['apple', 'samsung', 'oppo', 'vivo', 'huawei device', 'realme', 'oneplus']) then
    D.Kind := dkPhone
  else if D.NbName <> '' then
    D.Kind := dkPc
  else
    D.Kind := dkUnknown;
  // máy chủ DNS đang dùng (không phải router): Pi-hole, AdGuard Home, máy chủ miền…
  if D.IsDns and not D.IsGateway and (D.Kind in [dkUnknown, dkPc, dkIot, dkPhone]) then
    D.Kind := dkServer;
end;

procedure TScanner.Cancel;
begin
  FCancel := True;
end;

function TScanner.Total: Integer;
begin
  Result := Length(FTargets);
end;

function TScanner.DoneCount: Integer;
begin
  Result := FDone;
end;

function TScanner.AliveCount: Integer;
begin
  Result := FAlive;
end;

function TScanner.Version: Integer;
begin
  Result := FVersion;
end;

function TScanner.Finished: Boolean;
begin
  Result := FFinished;
end;

function TScanner.Cancelled: Boolean;
begin
  Result := FCancel;
end;

function TScanner.Snapshot: TDeviceArray;
var
  i, n: Integer;
begin
  Result := nil;
  EnterCriticalSection(FLock);
  try
    SetLength(Result, Length(FDevs));
    n := 0;
    for i := 0 to High(FDevs) do
      if (FDevs[i] <> nil) and (FDevs[i].Alive or FOpt.KeepDead) then
      begin
        Result[n] := FDevs[i].Clone;
        Inc(n);
      end;
    SetLength(Result, n);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

end.
