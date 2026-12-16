{ tNetKit – thăm dò một máy: ping ICMP, kết nối TCP (cổng mở / đóng / lọc), đọc banner, NetBIOS, ARP, tên DNS ngược,
  gửi gói Wake-on-LAN. Chỉ dùng API thường của hệ điều hành – không cần Npcap / quyền quản trị:
  - Windows: IcmpSendEcho + SendARP (iphlpapi), WinSock;
  - Linux / macOS: socket ICMP loại DGRAM (ping không cần root), bảng ARP của hệ thống.
  Mọi hàm chặn (blocking) có giới hạn thời gian – gọi từ luồng nền. Không phụ thuộc LCL. }
unit tnk_sock;

{$mode objfpc}{$H+}
{$PACKRECORDS C}

interface

uses
  Classes, SysUtils, tnk_net;

type
  TPortState = (psOpen, psClosed, psFiltered);
  TPortStates = array of TPortState;

  TNbInfo = record
    Name, Group, User, Mac: string;
  end;

  { socket thô của hệ điều hành (Windows TSocket, Unix cint) – dùng với các hàm Sock* bên dưới }
  TSock = {$IFDEF WINDOWS}PtrUInt{$ELSE}LongInt{$ENDIF};

const
  BAD_SOCK = {$IFDEF WINDOWS}TSock(not PtrUInt(0)){$ELSE}-1{$ENDIF};

procedure SockInit;
{ ping: 1 = có trả lời, 0 = không trả lời, -1 = hệ thống không cho gửi ICMP (dùng thăm dò TCP thay thế) }
function IcmpPing(Ip: TIPv4; TimeoutMs: Integer; out Ms: Integer; out Ttl: Integer): Integer;
{ thử kết nối TCP; Ms = thời gian bắt tay (chỉ khi mở / đóng) }
function TcpProbe(Ip: TIPv4; Port: Word; TimeoutMs: Integer; out Ms: Integer): TPortState;
{ thử nhiều cổng cùng lúc (mỗi lượt tối đa 32 socket, chờ chung một lần) – nhanh hơn thử lần lượt nhiều lần.
  States[i] ứng với Ports[i]; FirstMs = thời gian trả lời sớm nhất (mở hoặc đóng). True nếu máy có trả lời ở bất kỳ cổng nào.
  Cancel (nếu có) được hỏi giữa các lượt. }
function TcpSweep(Ip: TIPv4; const Ports: array of Word; TimeoutMs: Integer; out States: TPortStates;
  out FirstMs: Integer; Cancel: PBoolean = nil): Boolean;
{ kết nối rồi đọc dòng chào của dịch vụ (SSH, FTP, SMTP…); HTTP thì gửi HEAD trước. '' nếu không đọc được }
function TcpBanner(Ip: TIPv4; Port: Word; TimeoutMs: Integer; const Send: string = ''): string;
{ hỏi tên NetBIOS (UDP 137) – máy Windows / Samba trả tên máy, nhóm làm việc, MAC }
function NetBiosQuery(Ip: TIPv4; TimeoutMs: Integer; out Info: TNbInfo): Boolean;
{ MAC theo ARP (chỉ máy cùng mạng LAN): Windows hỏi trực tiếp, hệ khác đọc bảng ARP sau khi đã thăm dò }
function ArpLookup(Ip: TIPv4): string;
{ đọc toàn bộ bảng ARP của hệ thống: ip=mac }
procedure ReadArpTable(L: TStrings);
{ tên DNS ngược (PTR); '' nếu không có }
function ReverseDns(Ip: TIPv4): string;
{ thư mục chia sẻ SMB (ổ đĩa, bỏ chia sẻ ẩn có $) – chỉ đọc danh sách như lệnh "net view": Windows NetShareEnum
  bằng quyền của người đang đăng nhập; Linux / macOS smbclient -L -N (nếu có). Chỉ hỏi khi cổng 445 mở }
function ListSmbShares(Ip: TIPv4; TimeoutMs: Integer): TStringArray;
{ gửi magic packet Wake-on-LAN (UDP 9) tới Broadcast (mặc định 255.255.255.255) }
function SendWol(const Mac: string; Broadcast: TIPv4 = $FFFFFFFF; Port: Word = 9): Boolean;

{ ---- khối dựng giao thức (DNS, TLS, SSDP, SNMP…) – mọi hàm có giới hạn thời gian ---- }
{ kết nối TCP; BAD_SOCK nếu không được }
function SockConnect(Ip: TIPv4; Port: Word; TimeoutMs: Integer): TSock;
{ gửi hết dữ liệu (TCP) }
function SockSendAll(S: TSock; const Data: RawByteString): Boolean;
{ đọc tới khi đủ MaxLen byte, hết giờ hoặc bên kia đóng; UntilLine = dừng khi gặp xuống dòng }
function SockRecv(S: TSock; TimeoutMs, MaxLen: Integer; UntilLine: Boolean = False): RawByteString;
{ đọc đúng N byte (False nếu hết giờ / đóng trước) }
function SockRecvExact(S: TSock; N, TimeoutMs: Integer; out Data: RawByteString): Boolean;
procedure SockClose(S: TSock);
{ UDP: mở socket (Broadcast = cho gửi broadcast), gửi, nhận kèm địa chỉ nguồn }
function UdpOpen(Broadcast: Boolean = False): TSock;
function UdpSendTo(S: TSock; Ip: TIPv4; Port: Word; const Data: RawByteString): Boolean;
function UdpRecvFrom(S: TSock; TimeoutMs: Integer; out FromIp: TIPv4; out FromPort: Word): RawByteString;
{ gửi một gói UDP qua socket "connect" để nhận được báo lỗi ICMP: 1 = có trả lời (Reply), 0 = im lặng (hết giờ –
  gói bị bỏ: sai community, danh sách IP được phép, tường lửa), -1 = cổng đóng (ICMP port unreachable – dịch vụ chưa bật).
  Gửi lại 1 lần ở nửa thời gian chờ. }
function UdpProbe(Ip: TIPv4; Port: Word; const Data: RawByteString; TimeoutMs: Integer; out Reply: RawByteString): Integer;
{ TTL gói multicast (mặc định hệ thống 1) }
procedure UdpSetMulticastTtl(S: TSock; Ttl: Integer);

{ máy chủ nhận (syslog / SNMP trap): mở cổng nghe UDP / TCP trên BindIp (0 = mọi card). BAD_SOCK + Err khi lỗi
  (cổng đang bị chiếm, cổng < 1024 cần quyền trên Linux / macOS) }
function UdpBind(BindIp: TIPv4; Port: Word; out Err: string): TSock;
function TcpListen(BindIp: TIPv4; Port: Word; out Err: string): TSock;
{ chờ tối đa TimeoutMs có kết nối mới; BAD_SOCK nếu không có }
function TcpAccept(L: TSock; TimeoutMs: Integer; out FromIp: TIPv4): TSock;
{ đọc phần dữ liệu đang có (chờ tối đa TimeoutMs). Closed = đầu kia đã đóng / lỗi }
function SockRecvAvail(S: TSock; TimeoutMs: Integer; out Closed: Boolean): RawByteString;
{ đọc & bỏ dữ liệu đang có (tối đa 64 KB, chờ tối đa TimeoutMs) – trả số byte (đo băng thông, không cấp phát chuỗi) }
function SockDrain(S: TSock; TimeoutMs: Integer; out Closed: Boolean): Integer;

implementation

uses
  StrUtils, Math
  {$IFDEF WINDOWS}, Windows, WinSock2{$ENDIF}
  {$IFDEF UNIX}, BaseUnix, Unix, Sockets, tnk_sys{$ENDIF};

{$IFNDEF WINDOWS}
type
  TSockAddrIn = TInetSockAddr;
{$ENDIF}

var
  Inited: Boolean = False;

procedure SockInit;
{$IFDEF WINDOWS}
var
  wsa: TWSAData;
{$ENDIF}
begin
  if Inited then
    Exit;
  {$IFDEF WINDOWS}
  WSAStartup($0202, wsa);
  {$ENDIF}
  Inited := True;
end;

function MsSince(T0: QWord): Integer;
begin
  Result := Integer(GetTickCount64 - T0);
end;

{ ---------- socket chung ---------- }

function MakeAddr(Ip: TIPv4; Port: Word): TSockAddrIn;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.sin_family := AF_INET;
  Result.sin_port := htons(Port);
  Result.sin_addr.s_addr := htonl(Ip);
end;

procedure CloseSock(S: TSock);
begin
  {$IFDEF WINDOWS}
  closesocket(S);
  {$ELSE}
  fpClose(S);
  {$ENDIF}
end;

procedure SetNonBlock(S: TSock; On: Boolean);
{$IFDEF WINDOWS}
var
  v: u_long;
begin
  v := Ord(On);
  ioctlsocket(S, LongInt(FIONBIO), v);
end;
{$ELSE}
var
  fl: cint;
begin
  fl := fpfcntl(S, F_GETFL);
  if On then
    fl := fl or O_NONBLOCK
  else
    fl := fl and not O_NONBLOCK;
  fpfcntl(S, F_SETFL, fl);
end;
{$ENDIF}

{ chờ socket đọc được (Write = False) / ghi được (Write = True); False = hết giờ / lỗi }
function WaitSock(S: TSock; Write: Boolean; TimeoutMs: Integer): Boolean;
{$IFDEF WINDOWS}
var
  fs, fe: TFDSet;
  tv: TTimeVal;
begin
  FD_ZERO(fs);
  FD_SET(S, fs);
  FD_ZERO(fe);
  FD_SET(S, fe);
  tv.tv_sec := TimeoutMs div 1000;
  tv.tv_usec := (TimeoutMs mod 1000) * 1000;
  if Write then
    Result := select(0, nil, @fs, @fe, @tv) > 0
  else
    Result := select(0, @fs, nil, @fe, @tv) > 0;
end;
{$ELSE}
var
  fs: TFDSet;
  tv: TTimeVal;
  r: cint;
begin
  fpFD_ZERO(fs);
  fpFD_SET(S, fs);
  tv.tv_sec := TimeoutMs div 1000;
  tv.tv_usec := (TimeoutMs mod 1000) * 1000;
  repeat
    if Write then
      r := fpSelect(S + 1, nil, @fs, nil, @tv)
    else
      r := fpSelect(S + 1, @fs, nil, nil, @tv);
  until (r >= 0) or (fpgeterrno <> ESysEINTR);
  Result := r > 0;
end;
{$ENDIF}

function SockError(S: TSock): Integer;
var
  e: LongInt;
  l: {$IFDEF WINDOWS}LongInt{$ELSE}TSockLen{$ENDIF};
begin
  e := 0;
  l := SizeOf(e);
  {$IFDEF WINDOWS}
  getsockopt(S, SOL_SOCKET, SO_ERROR, @e, l);
  {$ELSE}
  fpgetsockopt(S, SOL_SOCKET, SO_ERROR, @e, @l);
  {$ENDIF}
  Result := e;
end;

function IsRefused(E: Integer): Boolean;
begin
  {$IFDEF WINDOWS}
  Result := E = WSAECONNREFUSED;
  {$ELSE}
  Result := E = ESysECONNREFUSED;
  {$ENDIF}
end;

{ kết nối có giới hạn thời gian; trả về socket (chế độ chặn) hoặc BAD_SOCK; State cho biết mở / đóng / lọc }
function ConnectTimed(Ip: TIPv4; Port: Word; TimeoutMs: Integer; out State: TPortState; out Ms: Integer): TSock;
var
  s: TSock;
  a: TSockAddrIn;
  r, e: Integer;
  t0: QWord;
begin
  SockInit;
  Result := BAD_SOCK;
  State := psFiltered;
  Ms := -1;
  {$IFDEF WINDOWS}
  s := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  {$ELSE}
  s := fpSocket(AF_INET, SOCK_STREAM, 0);
  {$ENDIF}
  if s = BAD_SOCK then
    Exit;
  SetNonBlock(s, True);
  a := MakeAddr(Ip, Port);
  t0 := GetTickCount64;
  {$IFDEF WINDOWS}
  r := connect(s, PSockAddr(@a)^, SizeOf(a));
  {$ELSE}
  r := fpConnect(s, @a, SizeOf(a));
  {$ENDIF}
  if r = 0 then
    e := 0
  else
  begin
    {$IFDEF WINDOWS}
    e := WSAGetLastError;
    if e = WSAEWOULDBLOCK then
    {$ELSE}
    e := fpgeterrno;
    if (e = ESysEINPROGRESS) or (e = ESysEAGAIN) then
    {$ENDIF}
    begin
      if WaitSock(s, True, TimeoutMs) then
        e := SockError(s)
      else
        e := -1;   // hết giờ
    end;
  end;
  if e = 0 then
  begin
    State := psOpen;
    Ms := MsSince(t0);
    SetNonBlock(s, False);
    Result := s;
  end
  else
  begin
    if IsRefused(e) then
    begin
      State := psClosed;   // máy có trả lời (RST) – cổng đóng nhưng máy đang bật
      Ms := MsSince(t0);
    end;
    CloseSock(s);
  end;
end;

function TcpProbe(Ip: TIPv4; Port: Word; TimeoutMs: Integer; out Ms: Integer): TPortState;
var
  s: TSock;
begin
  s := ConnectTimed(Ip, Port, TimeoutMs, Result, Ms);
  if s <> BAD_SOCK then
    CloseSock(s);
end;

const
  SWEEP_BATCH = 32;

function TcpSweep(Ip: TIPv4; const Ports: array of Word; TimeoutMs: Integer; out States: TPortStates;
  out FirstMs: Integer; Cancel: PBoolean): Boolean;
var
  socks: array[0..SWEEP_BATCH - 1] of TSock;
  idx: array[0..SWEEP_BATCH - 1] of Integer;
  pending: array[0..SWEEP_BATCH - 1] of Boolean;
  a: TSockAddrIn;
  i, b, n, e, left, wait: Integer;
  t0: QWord;
  {$IFDEF WINDOWS}
  fw, fx: TFDSet;
  tv: TTimeVal;
  {$ELSE}
  pf: array[0..SWEEP_BATCH - 1] of pollfd;
  map: array[0..SWEEP_BATCH - 1] of Integer;
  m, r: Integer;
  {$ENDIF}

  procedure Finish(K: Integer; Err: Integer);
  begin
    if Err = 0 then
      States[idx[K]] := psOpen
    else if IsRefused(Err) then
      States[idx[K]] := psClosed
    else
      States[idx[K]] := psFiltered;
    if (States[idx[K]] <> psFiltered) and (FirstMs < 0) then
      FirstMs := MsSince(t0);
    pending[K] := False;
    Dec(left);
  end;

begin
  SockInit;
  SetLength(States, Length(Ports));
  for i := 0 to High(States) do
    States[i] := psFiltered;
  FirstMs := -1;
  b := 0;
  while b <= High(Ports) do
  begin
    if (Cancel <> nil) and Cancel^ then
      Break;
    n := 0;
    t0 := GetTickCount64;
    while (n < SWEEP_BATCH) and (b <= High(Ports)) do
    begin
      {$IFDEF WINDOWS}
      socks[n] := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
      {$ELSE}
      socks[n] := fpSocket(AF_INET, SOCK_STREAM, 0);
      {$ENDIF}
      if socks[n] = BAD_SOCK then
        Break;
      SetNonBlock(socks[n], True);
      a := MakeAddr(Ip, Ports[b]);
      idx[n] := b;
      pending[n] := True;
      {$IFDEF WINDOWS}
      if connect(socks[n], PSockAddr(@a)^, SizeOf(a)) = 0 then
        e := 0
      else
      begin
        e := WSAGetLastError;
        if e = WSAEWOULDBLOCK then
          e := -2;
      end;
      {$ELSE}
      if fpConnect(socks[n], @a, SizeOf(a)) = 0 then
        e := 0
      else
      begin
        e := fpgeterrno;
        if (e = ESysEINPROGRESS) or (e = ESysEAGAIN) then
          e := -2;
      end;
      {$ENDIF}
      Inc(n);
      Inc(b);
      left := 0;   // tính lại bên dưới
      if e <> -2 then
      begin
        left := 1;
        Finish(n - 1, e);
      end;
    end;
    if n = 0 then
      Break;   // hết socket (giới hạn hệ thống) – các cổng còn lại giữ "lọc"
    left := 0;
    for i := 0 to n - 1 do
      if pending[i] then
        Inc(left);
    while left > 0 do
    begin
      wait := TimeoutMs - MsSince(t0);
      if wait <= 0 then
        Break;
      {$IFDEF WINDOWS}
      FD_ZERO(fw);
      FD_ZERO(fx);
      for i := 0 to n - 1 do
        if pending[i] then
        begin
          FD_SET(socks[i], fw);
          FD_SET(socks[i], fx);
        end;
      tv.tv_sec := wait div 1000;
      tv.tv_usec := (wait mod 1000) * 1000;
      if select(0, nil, @fw, @fx, @tv) <= 0 then
        Break;
      for i := 0 to n - 1 do
        if pending[i] and (FD_ISSET(socks[i], fw) or FD_ISSET(socks[i], fx)) then
          Finish(i, SockError(socks[i]));
      {$ELSE}
      m := 0;
      for i := 0 to n - 1 do
        if pending[i] then
        begin
          pf[m].fd := socks[i];
          pf[m].events := POLLOUT;
          pf[m].revents := 0;
          map[m] := i;
          Inc(m);
        end;
      r := fpPoll(@pf[0], m, wait);
      if r < 0 then
      begin
        if fpgeterrno = ESysEINTR then
          Continue;
        Break;
      end;
      if r = 0 then
        Break;
      for i := 0 to m - 1 do
        if pf[i].revents <> 0 then
          Finish(map[i], SockError(socks[map[i]]));
      {$ENDIF}
    end;
    for i := 0 to n - 1 do
      CloseSock(socks[i]);
  end;
  Result := FirstMs >= 0;
end;

function RecvSome(S: TSock; TimeoutMs: Integer; MaxLen: Integer): string;
var
  buf: array[0..2047] of AnsiChar;
  n: Integer;
  t0: QWord;
begin
  Result := '';
  t0 := GetTickCount64;
  while (Length(Result) < MaxLen) and (MsSince(t0) < TimeoutMs) do
  begin
    if not WaitSock(S, False, Max(50, TimeoutMs - MsSince(t0))) then
      Break;
    {$IFDEF WINDOWS}
    n := recv(S, buf, SizeOf(buf), 0);
    {$ELSE}
    n := fpRecv(S, @buf, SizeOf(buf), 0);
    {$ENDIF}
    if n <= 0 then
      Break;
    SetLength(Result, Length(Result) + n);
    Move(buf, Result[Length(Result) - n + 1], n);
    if Pos(#10, Result) > 0 then
      Break;   // đủ một dòng chào
  end;
end;

function TcpBanner(Ip: TIPv4; Port: Word; TimeoutMs: Integer; const Send: string): string;
var
  s: TSock;
  st: TPortState;
  ms, i: Integer;
begin
  Result := '';
  s := ConnectTimed(Ip, Port, TimeoutMs, st, ms);
  if s = BAD_SOCK then
    Exit;
  try
    if Send <> '' then
      {$IFDEF WINDOWS}
      WinSock2.send(s, Send[1], Length(Send), 0);
      {$ELSE}
      fpSend(s, @Send[1], Length(Send), 0);
      {$ENDIF}
    Result := RecvSome(s, TimeoutMs, 1024);
  finally
    CloseSock(s);
  end;
  // giữ chữ in được, gộp xuống dòng
  for i := 1 to Length(Result) do
    if (Result[i] < ' ') or (Result[i] > #126) then
      Result[i] := ' ';
  Result := Trim(DelSpace1(Result));
  if Length(Result) > 200 then
    Result := Copy(Result, 1, 200);
end;

{ ---------- ICMP ---------- }

{$IFDEF WINDOWS}
type
  IP_OPTION_INFORMATION = record
    Ttl, Tos, Flags, OptionsSize: Byte;
    OptionsData: PByte;
  end;
  ICMP_ECHO_REPLY = record
    Address: ULONG;
    Status: ULONG;
    RoundTripTime: ULONG;
    DataSize: Word;
    Reserved: Word;
    Data: Pointer;
    Options: IP_OPTION_INFORMATION;
  end;
  PICMP_ECHO_REPLY = ^ICMP_ECHO_REPLY;

function IcmpCreateFile: THandle; stdcall; external 'iphlpapi.dll';
function IcmpCloseHandle(H: THandle): BOOL; stdcall; external 'iphlpapi.dll';
function IcmpSendEcho(H: THandle; Dest: ULONG; Req: Pointer; ReqSize: Word; Opt: Pointer; Reply: Pointer;
  ReplySize: DWORD; Timeout: DWORD): DWORD; stdcall; external 'iphlpapi.dll';
function SendARP(DestIP, SrcIP: ULONG; pMacAddr: Pointer; var PhyAddrLen: ULONG): DWORD; stdcall;
  external 'iphlpapi.dll';

function IcmpPing(Ip: TIPv4; TimeoutMs: Integer; out Ms: Integer; out Ttl: Integer): Integer;
var
  h: THandle;
  data: array[0..31] of Byte;
  rep: array[0..255] of Byte;
  r: PICMP_ECHO_REPLY;
begin
  Result := -1;
  Ms := -1;
  Ttl := 0;
  h := IcmpCreateFile;
  if h = INVALID_HANDLE_VALUE then
    Exit;
  try
    FillChar(data, SizeOf(data), Ord('t'));
    FillChar(rep, SizeOf(rep), 0);
    Result := 0;
    if IcmpSendEcho(h, htonl(Ip), @data, SizeOf(data), nil, @rep, SizeOf(rep), TimeoutMs) > 0 then
    begin
      r := @rep;
      if r^.Status = 0 then
      begin
        Result := 1;
        Ms := r^.RoundTripTime;
        Ttl := r^.Options.Ttl;
      end;
    end;
  finally
    IcmpCloseHandle(h);
  end;
end;
{$ELSE}
function Cksum(P: PByte; N: Integer): Word;
var
  s: LongWord;
  i: Integer;
begin
  s := 0;
  i := 0;
  while i < N - 1 do
  begin
    Inc(s, (LongWord(P[i]) shl 8) or P[i + 1]);
    Inc(i, 2);
  end;
  if Odd(N) then
    Inc(s, LongWord(P[N - 1]) shl 8);
  while s shr 16 <> 0 do
    s := (s and $FFFF) + (s shr 16);
  Result := Word(not s);
end;

var
  IcmpSeq: LongInt = 0;
  IcmpDenied: Boolean = False;

function IcmpPing(Ip: TIPv4; TimeoutMs: Integer; out Ms: Integer; out Ttl: Integer): Integer;
var
  s: TSock;
  pkt: array[0..39] of Byte;
  buf: array[0..1499] of Byte;
  a, from: TSockAddrIn;
  fl: TSockLen;
  seq, n, off: Integer;
  ck: Word;
  t0: QWord;
begin
  Result := -1;
  Ms := -1;
  Ttl := 0;
  if IcmpDenied then
    Exit;
  s := fpSocket(AF_INET, SOCK_DGRAM, 1 {IPPROTO_ICMP});
  if s < 0 then
  begin
    IcmpDenied := True;   // net.ipv4.ping_group_range không cho → dùng thăm dò TCP
    Exit;
  end;
  try
    Result := 0;
    seq := InterLockedIncrement(IcmpSeq) and $FFFF;
    FillChar(pkt, SizeOf(pkt), 0);
    pkt[0] := 8;                       // echo request
    pkt[4] := $74; pkt[5] := $6E;      // id (nhân Linux tự thay)
    pkt[6] := seq shr 8; pkt[7] := seq and $FF;
    FillChar(pkt[8], 32, Ord('t'));
    ck := Cksum(@pkt, SizeOf(pkt));
    pkt[2] := ck shr 8; pkt[3] := ck and $FF;
    a := MakeAddr(Ip, 0);
    t0 := GetTickCount64;
    if fpSendTo(s, @pkt, SizeOf(pkt), 0, @a, SizeOf(a)) < 0 then
      Exit;
    while MsSince(t0) < TimeoutMs do
    begin
      if not WaitSock(s, False, TimeoutMs - MsSince(t0)) then
        Exit;
      fl := SizeOf(from);
      n := fpRecvFrom(s, @buf, SizeOf(buf), 0, @from, @fl);
      if n < 8 then
        Continue;
      off := 0;
      // macOS trả cả phần đầu IP; Linux chỉ trả phần ICMP
      if (buf[0] shr 4 = 4) and (n >= (buf[0] and $F) * 4 + 8) then
      begin
        Ttl := buf[8];
        off := (buf[0] and $F) * 4;
      end;
      if (ntohl(from.sin_addr.s_addr) = Ip) and (buf[off] = 0) and
        (((buf[off + 6] shl 8) or buf[off + 7]) = seq) then
      begin
        Ms := MsSince(t0);
        Result := 1;
        Exit;
      end;
    end;
  finally
    fpClose(s);
  end;
end;
{$ENDIF}

{ ---------- ARP ---------- }

procedure ReadArpTable(L: TStrings);
var
  sl: TStringList;
  i, k: Integer;
  f: TStringArray;
  outp, ip, mac: string;
begin
  L.Clear;
  {$IFDEF LINUX}
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/net/arp');
    except
      Exit;
    end;
    for i := 1 to sl.Count - 1 do
    begin
      f := sl[i].Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      // IP  HW-type  Flags  HW-address  Mask  Device – Flags 0x2 = đã hoàn tất
      if (Length(f) >= 4) and (f[2] <> '0x0') then
      begin
        mac := NormMac(f[3]);
        if mac <> '' then
          L.Values[f[0]] := mac;
      end;
    end;
  finally
    sl.Free;
  end;
  {$ELSE}
  {$IFDEF UNIX}
  // macOS / BSD: "? (192.168.1.1) at a4:2b:b0:1:2:3 on en0 ifscope [ethernet]"
  if RunCapture('/usr/sbin/arp', ['-an'], outp, 5000) <> 0 then
    Exit;
  sl := TStringList.Create;
  try
    sl.Text := outp;
    for i := 0 to sl.Count - 1 do
    begin
      k := Pos('(', sl[i]);
      if k = 0 then
        Continue;
      ip := Copy(sl[i], k + 1, Pos(')', sl[i]) - k - 1);
      k := Pos(' at ', sl[i]);
      if k = 0 then
        Continue;
      f := Copy(sl[i], k + 4, MaxInt).Split([' ']);
      if Length(f) = 0 then
        Continue;
      // macOS bỏ số 0 đầu mỗi byte (a4:2b:b0:1:2:3)
      f := f[0].Split([':']);
      if Length(f) <> 6 then
        Continue;
      mac := '';
      for k := 0 to 5 do
        mac := mac + RightStr('0' + f[k], 2);
      mac := NormMac(mac);
      if mac <> '' then
        L.Values[ip] := mac;
    end;
  finally
    sl.Free;
  end;
  {$ENDIF}
  {$ENDIF}
end;

function ArpLookup(Ip: TIPv4): string;
{$IFDEF WINDOWS}
var
  mac: array[0..7] of Byte;
  len: ULONG;
begin
  Result := '';
  len := 6;
  FillChar(mac, SizeOf(mac), 0);
  if SendARP(htonl(Ip), 0, @mac, len) = NO_ERROR then
    Result := MacFromBytes(@mac, len);
end;
{$ELSE}
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    ReadArpTable(sl);
    Result := sl.Values[IpToStr(Ip)];
  finally
    sl.Free;
  end;
end;
{$ENDIF}

{ ---------- DNS ngược ---------- }

{$IFDEF WINDOWS}
type
  TShareInfo1 = record
    shi1_netname: PWideChar;
    shi1_type: DWORD;
    shi1_remark: PWideChar;
  end;
  PShareInfo1 = ^TShareInfo1;

function NetShareEnum(servername: PWideChar; level: DWORD; var bufptr: Pointer; prefmaxlen: DWORD;
  var entriesread, totalentries: DWORD; resume_handle: PDWORD): DWORD; stdcall; external 'netapi32.dll';
function NetApiBufferFree(Buffer: Pointer): DWORD; stdcall; external 'netapi32.dll';
{$ENDIF}

function ListSmbShares(Ip: TIPv4; TimeoutMs: Integer): TStringArray;
var
  ms: Integer;
  nm: string;
  {$IFDEF WINDOWS}
  buf: Pointer;
  rd, tot, i: DWORD;
  p: PShareInfo1;
  srv: UnicodeString;
  {$ELSE}
  exe, outp: string;
  sl: TStringList;
  i: Integer;
  f: TStringArray;
  {$ENDIF}
begin
  Result := nil;
  if TcpProbe(Ip, 445, TimeoutMs, ms) <> psOpen then
    Exit;
  {$IFDEF WINDOWS}
  srv := UnicodeString('\\' + IpToStr(Ip));
  buf := nil;
  rd := 0;
  tot := 0;
  if NetShareEnum(PWideChar(srv), 1, buf, DWORD(-1), rd, tot, nil) = 0 then
  try
    p := buf;
    for i := 1 to rd do
    begin
      nm := UTF8Encode(UnicodeString(p^.shi1_netname));
      if ((p^.shi1_type and $FF) = 0) and (nm <> '') and (nm[Length(nm)] <> '$') then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := nm;
      end;
      Inc(p);
    end;
  finally
    if buf <> nil then
      NetApiBufferFree(buf);
  end;
  {$ELSE}
  exe := FindTool('smbclient');
  if exe = '' then
    Exit;
  if RunCapture(exe, ['-L', '//' + IpToStr(Ip), '-N', '-g'], outp, 8000) < 0 then
    Exit;
  sl := TStringList.Create;
  try
    sl.Text := outp;
    for i := 0 to sl.Count - 1 do
    begin
      f := sl[i].Split(['|']);
      if (Length(f) >= 2) and (f[0] = 'Disk') then
      begin
        nm := f[1];
        if (nm <> '') and (nm[Length(nm)] <> '$') then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := nm;
        end;
      end;
    end;
  finally
    sl.Free;
  end;
  {$ENDIF}
end;

{$IFDEF WINDOWS}
function getnameinfo(sa: PSockAddr; salen: LongInt; host: PAnsiChar; hostlen: DWORD; serv: PAnsiChar;
  servlen: DWORD; flags: LongInt): LongInt; stdcall; external 'ws2_32.dll';
const
  NI_NAMEREQD_ = 4;
{$ELSE}
function getnameinfo(sa: Pointer; salen: TSockLen; host: PAnsiChar; hostlen: TSockLen; serv: PAnsiChar;
  servlen: TSockLen; flags: cint): cint; cdecl; external 'c';
const
  {$IFDEF DARWIN}NI_NAMEREQD_ = 4;{$ELSE}NI_NAMEREQD_ = 8;{$ENDIF}
{$ENDIF}

function ReverseDns(Ip: TIPv4): string;
var
  a: TSockAddrIn;
  host: array[0..1024] of AnsiChar;
begin
  SockInit;
  Result := '';
  a := MakeAddr(Ip, 0);
  {$IFDEF DARWIN}
  PByte(@a)^ := SizeOf(a);   // sin_len
  {$ENDIF}
  FillChar(host, SizeOf(host), 0);
  if getnameinfo(@a, SizeOf(a), @host[0], SizeOf(host) - 1, nil, 0, NI_NAMEREQD_) = 0 then
    Result := string(PAnsiChar(@host[0]));
  if IsIpText(Result) then
    Result := '';
end;

{ ---------- UDP: NetBIOS, Wake-on-LAN ---------- }

function UdpSock: TSock;
begin
  SockInit;
  {$IFDEF WINDOWS}
  Result := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  {$ELSE}
  Result := fpSocket(AF_INET, SOCK_DGRAM, 0);
  {$ENDIF}
end;

function UdpSend(S: TSock; Ip: TIPv4; Port: Word; const Data: RawByteString): Boolean;
var
  a: TSockAddrIn;
begin
  a := MakeAddr(Ip, Port);
  {$IFDEF WINDOWS}
  Result := sendto(S, Data[1], Length(Data), 0, PSockAddr(@a)^, SizeOf(a)) = Length(Data);
  {$ELSE}
  Result := fpSendTo(S, @Data[1], Length(Data), 0, @a, SizeOf(a)) = Length(Data);
  {$ENDIF}
end;

function UdpRecv(S: TSock; TimeoutMs: Integer): RawByteString;
var
  buf: array[0..2047] of Byte;
  n: Integer;
begin
  Result := '';
  if not WaitSock(S, False, TimeoutMs) then
    Exit;
  {$IFDEF WINDOWS}
  n := recv(S, buf, SizeOf(buf), 0);
  {$ELSE}
  n := fpRecv(S, @buf, SizeOf(buf), 0);
  {$ENDIF}
  if n > 0 then
  begin
    SetLength(Result, n);
    Move(buf, Result[1], n);
  end;
end;

function NetBiosQuery(Ip: TIPv4; TimeoutMs: Integer; out Info: TNbInfo): Boolean;
const
  // NBSTAT cho tên "*": mã hóa nửa byte ('*' = 0x2A → 'C','K'; 0x00 → 'A','A')
  NBQ: array[0..49] of Byte = ($74, $6E, $00, $00, $00, $01, $00, $00, $00, $00, $00, $00, $20,
    $43, $4B, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41,
    $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $41, $00,
    $00, $21, $00, $01);
var
  s: TSock;
  q, r: RawByteString;
  p, n, i, flags: Integer;
  nm: string;
  suffix: Byte;
begin
  Result := False;
  Info := Default(TNbInfo);
  s := UdpSock;
  if s = BAD_SOCK then
    Exit;
  try
    SetLength(q, SizeOf(NBQ));
    Move(NBQ, q[1], SizeOf(NBQ));
    if not UdpSend(s, Ip, 137, q) then
      Exit;
    r := UdpRecv(s, TimeoutMs);
  finally
    CloseSock(s);
  end;
  // đầu 12 byte · tên 34 byte · loại 2 · lớp 2 · TTL 4 · độ dài 2 → số tên (1 byte) ở vị trí 56
  if Length(r) < 57 then
    Exit;
  p := 57;            // chỉ số 1-based của byte số tên
  n := Ord(r[p]);
  Inc(p);
  for i := 0 to n - 1 do
  begin
    if p + 17 > Length(r) then
      Break;
    nm := Trim(Copy(r, p, 15));
    suffix := Ord(r[p + 15]);
    flags := (Ord(r[p + 16]) shl 8) or Ord(r[p + 17]);
    if (suffix = 0) and (flags and $8000 = 0) and (Info.Name = '') then
      Info.Name := nm
    else if (suffix = 0) and (flags and $8000 <> 0) and (Info.Group = '') then
      Info.Group := nm
    else if (suffix = 3) and (flags and $8000 = 0) and (nm <> Info.Name) and (Info.User = '') then
      Info.User := nm;
    Inc(p, 18);
  end;
  if p + 5 <= Length(r) then
    Info.Mac := MacFromBytes(PByte(@r[p]), 6);
  Result := Info.Name <> '';
end;

function SendWol(const Mac: string; Broadcast: TIPv4; Port: Word): Boolean;
var
  m: string;
  b: array[0..5] of Byte;
  pkt: RawByteString;
  i, j: Integer;
  s: TSock;
  on_: LongInt;
begin
  Result := False;
  m := StringReplace(NormMac(Mac), ':', '', [rfReplaceAll]);
  if m = '' then
    Exit;
  for i := 0 to 5 do
    b[i] := StrToInt('$' + Copy(m, i * 2 + 1, 2));
  SetLength(pkt, 102);
  for i := 1 to 6 do
    pkt[i] := #$FF;
  for i := 0 to 15 do
    for j := 0 to 5 do
      pkt[7 + i * 6 + j] := AnsiChar(b[j]);
  s := UdpSock;
  if s = BAD_SOCK then
    Exit;
  try
    on_ := 1;
    {$IFDEF WINDOWS}
    setsockopt(s, SOL_SOCKET, SO_BROADCAST, @on_, SizeOf(on_));
    {$ELSE}
    fpsetsockopt(s, SOL_SOCKET, SO_BROADCAST, @on_, SizeOf(on_));
    {$ENDIF}
    Result := UdpSend(s, Broadcast, Port, pkt);
  finally
    CloseSock(s);
  end;
end;

{ ---------- khối dựng giao thức ---------- }

function SockConnect(Ip: TIPv4; Port: Word; TimeoutMs: Integer): TSock;
var
  st: TPortState;
  ms: Integer;
begin
  Result := ConnectTimed(Ip, Port, TimeoutMs, st, ms);
  if (Result <> BAD_SOCK) and (st <> psOpen) then
  begin
    CloseSock(Result);
    Result := BAD_SOCK;
  end;
end;

function SockSendAll(S: TSock; const Data: RawByteString): Boolean;
var
  off, n: Integer;
begin
  Result := False;
  off := 0;
  while off < Length(Data) do
  begin
    if not WaitSock(S, True, 5000) then
      Exit;
    {$IFDEF WINDOWS}
    n := send(S, Data[off + 1], Length(Data) - off, 0);
    {$ELSE}
    n := fpSend(S, @Data[off + 1], Length(Data) - off, 0);
    {$ENDIF}
    if n <= 0 then
      Exit;
    Inc(off, n);
  end;
  Result := True;
end;

function SockRecv(S: TSock; TimeoutMs, MaxLen: Integer; UntilLine: Boolean): RawByteString;
var
  buf: array[0..4095] of AnsiChar;
  n: Integer;
  t0: QWord;
begin
  Result := '';
  t0 := GetTickCount64;
  while (Length(Result) < MaxLen) and (MsSince(t0) < TimeoutMs) do
  begin
    if not WaitSock(S, False, Max(20, TimeoutMs - MsSince(t0))) then
      Break;
    {$IFDEF WINDOWS}
    n := recv(S, buf, Min(SizeOf(buf), MaxLen - Length(Result)), 0);
    {$ELSE}
    n := fpRecv(S, @buf, Min(SizeOf(buf), MaxLen - Length(Result)), 0);
    {$ENDIF}
    if n <= 0 then
      Break;
    SetLength(Result, Length(Result) + n);
    Move(buf, Result[Length(Result) - n + 1], n);
    if UntilLine and (Pos(#10, Result) > 0) then
      Break;
  end;
end;

function SockRecvExact(S: TSock; N, TimeoutMs: Integer; out Data: RawByteString): Boolean;
var
  t0: QWord;
  part: RawByteString;
begin
  Data := '';
  t0 := GetTickCount64;
  while (Length(Data) < N) and (MsSince(t0) < TimeoutMs) do
  begin
    part := SockRecv(S, TimeoutMs - MsSince(t0), N - Length(Data));
    if part = '' then
      Break;
    Data := Data + part;
  end;
  Result := Length(Data) = N;
end;

procedure SockClose(S: TSock);
begin
  if S <> BAD_SOCK then
    CloseSock(S);
end;

function UdpOpen(Broadcast: Boolean): TSock;
var
  one: LongInt;
begin
  Result := UdpSock;
  if (Result <> BAD_SOCK) and Broadcast then
  begin
    one := 1;
    {$IFDEF WINDOWS}
    setsockopt(Result, SOL_SOCKET, SO_BROADCAST, @one, SizeOf(one));
    {$ELSE}
    fpSetSockOpt(Result, SOL_SOCKET, SO_BROADCAST, @one, SizeOf(one));
    {$ENDIF}
  end;
end;

function UdpSendTo(S: TSock; Ip: TIPv4; Port: Word; const Data: RawByteString): Boolean;
begin
  Result := (S <> BAD_SOCK) and (Data <> '') and UdpSend(S, Ip, Port, Data);
end;

function UdpRecvFrom(S: TSock; TimeoutMs: Integer; out FromIp: TIPv4; out FromPort: Word): RawByteString;
var
  buf: array[0..8191] of Byte;
  n: Integer;
  a: TSockAddrIn;
  {$IFDEF WINDOWS}
  al: LongInt;
  {$ELSE}
  al: TSockLen;
  {$ENDIF}
begin
  Result := '';
  FromIp := 0;
  FromPort := 0;
  if (S = BAD_SOCK) or not WaitSock(S, False, TimeoutMs) then
    Exit;
  FillChar(a, SizeOf(a), 0);
  al := SizeOf(a);
  {$IFDEF WINDOWS}
  n := recvfrom(S, buf, SizeOf(buf), 0, PSockAddr(@a)^, al);
  {$ELSE}
  n := fpRecvFrom(S, @buf, SizeOf(buf), 0, @a, @al);
  {$ENDIF}
  if n > 0 then
  begin
    SetLength(Result, n);
    Move(buf, Result[1], n);
    FromIp := BEtoN(LongWord(a.sin_addr.s_addr));
    FromPort := BEtoN(a.sin_port);
  end;
end;

function LastSockErr: Integer; forward;

function UdpProbe(Ip: TIPv4; Port: Word; const Data: RawByteString; TimeoutMs: Integer; out Reply: RawByteString): Integer;
var
  sk: TSock;
  a: TSockAddrIn;
  buf: array[0..8191] of Byte;
  n, e, half: Integer;
  t0: QWord;
  resent: Boolean;

  function Send1: Boolean;
  begin
    {$IFDEF WINDOWS}
    Result := send(sk, Data[1], Length(Data), 0) = Length(Data);
    {$ELSE}
    Result := fpSend(sk, @Data[1], Length(Data), 0) = Length(Data);
    {$ENDIF}
  end;

begin
  Result := 0;
  Reply := '';
  if Data = '' then
    Exit;
  sk := UdpSock;
  if sk = BAD_SOCK then
    Exit;
  try
    a := MakeAddr(Ip, Port);
    {$IFDEF WINDOWS}
    if connect(sk, PSockAddr(@a)^, SizeOf(a)) <> 0 then
      Exit;
    {$ELSE}
    if fpConnect(sk, @a, SizeOf(a)) <> 0 then
      Exit;
    {$ENDIF}
    if not Send1 then
      Exit;
    resent := False;
    half := Max(100, TimeoutMs div 2);
    t0 := GetTickCount64;
    while GetTickCount64 - t0 < QWord(TimeoutMs) do
    begin
      if not resent and (GetTickCount64 - t0 >= QWord(half)) then
      begin
        Send1;
        resent := True;
      end;
      if not WaitSock(sk, False, 100) then
        Continue;
      {$IFDEF WINDOWS}
      n := recv(sk, buf, SizeOf(buf), 0);
      {$ELSE}
      n := fpRecv(sk, @buf, SizeOf(buf), 0);
      {$ENDIF}
      if n > 0 then
      begin
        SetLength(Reply, n);
        Move(buf, Reply[1], n);
        Exit(1);
      end;
      e := LastSockErr;
      {$IFDEF WINDOWS}
      if (e = WSAECONNRESET) or (e = WSAECONNREFUSED) then
        Exit(-1);
      {$ELSE}
      if e = ESysECONNREFUSED then
        Exit(-1);
      {$ENDIF}
      Sleep(20);
    end;
  finally
    SockClose(sk);
  end;
end;

procedure UdpSetMulticastTtl(S: TSock; Ttl: Integer);
var
  v: LongInt;
begin
  v := Ttl;
  {$IFDEF WINDOWS}
  setsockopt(S, IPPROTO_IP, 10 {IP_MULTICAST_TTL}, @v, SizeOf(v));
  {$ELSE}
  fpSetSockOpt(S, IPPROTO_IP, {$IFDEF DARWIN}10{$ELSE}33{$ENDIF} {IP_MULTICAST_TTL}, @v, SizeOf(v));
  {$ENDIF}
end;

{ ---------- máy chủ nhận: bind / listen / accept ---------- }

function LastSockErr: Integer;
begin
  {$IFDEF WINDOWS}
  Result := WSAGetLastError;
  {$ELSE}
  Result := fpgeterrno;
  {$ENDIF}
end;

function BindErrText(E: Integer; Port: Word): string;
begin
  {$IFDEF WINDOWS}
  if (E = WSAEADDRINUSE) or (E = WSAEACCES) then
    Result := Format('port %d in use / access denied (error %d)', [Port, E])  {noi18n}
  else
    Result := Format('socket error %d', [E]);  {noi18n}
  {$ELSE}
  if E = ESysEADDRINUSE then
    Result := Format('port %d in use (EADDRINUSE)', [Port])  {noi18n}
  else if E = ESysEACCES then
    Result := Format('port %d needs root (EACCES) – use a port >= 1024', [Port])  {noi18n}
  else
    Result := Format('socket error %d', [E]);  {noi18n}
  {$ENDIF}
end;

function BindSock(S: TSock; BindIp: TIPv4; Port: Word; out Err: string): Boolean;
var
  a: TSockAddrIn;
  one: LongInt;
begin
  a := MakeAddr(BindIp, Port);
  one := 1;
  {$IFDEF WINDOWS}
  Result := bind(S, PSockAddr(@a)^, SizeOf(a)) = 0;
  {$ELSE}
  fpSetSockOpt(S, SOL_SOCKET, SO_REUSEADDR, @one, SizeOf(one));
  Result := fpBind(S, @a, SizeOf(a)) = 0;
  {$ENDIF}
  if Result then
    Err := ''
  else
    Err := BindErrText(LastSockErr, Port);
  if one = 0 then;
end;

function UdpBind(BindIp: TIPv4; Port: Word; out Err: string): TSock;
var
  sz: LongInt;
begin
  Result := UdpSock;
  if Result = BAD_SOCK then
  begin
    Err := 'socket()';  {noi18n}
    Exit;
  end;
  sz := 1 shl 20;   // bộ đệm nhận 1 MB – chịu được loạt gói dồn
  {$IFDEF WINDOWS}
  setsockopt(Result, SOL_SOCKET, SO_RCVBUF, @sz, SizeOf(sz));
  {$ELSE}
  fpSetSockOpt(Result, SOL_SOCKET, SO_RCVBUF, @sz, SizeOf(sz));
  {$ENDIF}
  if not BindSock(Result, BindIp, Port, Err) then
  begin
    CloseSock(Result);
    Result := BAD_SOCK;
  end;
end;

function TcpListen(BindIp: TIPv4; Port: Word; out Err: string): TSock;
begin
  SockInit;
  {$IFDEF WINDOWS}
  Result := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  {$ELSE}
  Result := fpSocket(AF_INET, SOCK_STREAM, 0);
  {$ENDIF}
  if Result = BAD_SOCK then
  begin
    Err := 'socket()';  {noi18n}
    Exit;
  end;
  if not BindSock(Result, BindIp, Port, Err) then
  begin
    CloseSock(Result);
    Result := BAD_SOCK;
    Exit;
  end;
  {$IFDEF WINDOWS}
  if listen(Result, 16) <> 0 then
  {$ELSE}
  if fpListen(Result, 16) <> 0 then
  {$ENDIF}
  begin
    Err := BindErrText(LastSockErr, Port);
    CloseSock(Result);
    Result := BAD_SOCK;
  end;
end;

function TcpAccept(L: TSock; TimeoutMs: Integer; out FromIp: TIPv4): TSock;
var
  a: TSockAddrIn;
  {$IFDEF WINDOWS}
  al: LongInt;
  {$ELSE}
  al: TSockLen;
  {$ENDIF}
begin
  Result := BAD_SOCK;
  FromIp := 0;
  if (L = BAD_SOCK) or not WaitSock(L, False, TimeoutMs) then
    Exit;
  FillChar(a, SizeOf(a), 0);
  al := SizeOf(a);
  {$IFDEF WINDOWS}
  Result := accept(L, PSockAddr(@a), @al);
  {$ELSE}
  Result := fpAccept(L, @a, @al);
  {$ENDIF}
  if Result <> BAD_SOCK then
    FromIp := BEtoN(LongWord(a.sin_addr.s_addr));
end;

function SockRecvAvail(S: TSock; TimeoutMs: Integer; out Closed: Boolean): RawByteString;
var
  buf: array[0..8191] of AnsiChar;
  n: Integer;
begin
  Result := '';
  Closed := False;
  if not WaitSock(S, False, TimeoutMs) then
    Exit;
  {$IFDEF WINDOWS}
  n := recv(S, buf, SizeOf(buf), 0);
  {$ELSE}
  n := fpRecv(S, @buf, SizeOf(buf), 0);
  {$ENDIF}
  if n <= 0 then
  begin
    Closed := True;
    Exit;
  end;
  SetLength(Result, n);
  Move(buf, Result[1], n);
end;

var
  DrainBuf: array[0..65535] of Byte;   // chỉ dùng để bỏ dữ liệu – không cần riêng từng luồng

function SockDrain(S: TSock; TimeoutMs: Integer; out Closed: Boolean): Integer;
begin
  Result := 0;
  Closed := False;
  if not WaitSock(S, False, TimeoutMs) then
    Exit;
  {$IFDEF WINDOWS}
  Result := recv(S, DrainBuf, SizeOf(DrainBuf), 0);
  {$ELSE}
  Result := fpRecv(S, @DrainBuf, SizeOf(DrainBuf), 0);
  {$ENDIF}
  if Result <= 0 then
  begin
    Closed := True;
    Result := 0;
  end;
end;

end.
