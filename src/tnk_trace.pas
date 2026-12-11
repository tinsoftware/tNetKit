{ tNetKit – dò đường (traceroute) và MTR KHÔNG cần quyền quản trị:
  - Windows: IcmpSendEcho (iphlpapi) với TTL tăng dần – IP_TTL_EXPIRED_TRANSIT → địa chỉ hop, IP_SUCCESS → tới đích;
  - Linux: socket ICMP loại DGRAM (cần net.ipv4.ping_group_range như IcmpPing) + IP_TTL + IP_RECVERR, đọc MSG_ERRQUEUE
    (sock_extended_err, SO_EE_ORIGIN_ICMP, địa chỉ hop = SO_EE_OFFENDER);
  - không gửi được ICMP (Linux bị chặn, macOS / BSD): chạy traceroute -n / tracepath -n của hệ thống rồi đổi kết quả.
  Mọi lần thử có giới hạn thời gian; hỏi Stop giữa các bước. Không phụ thuộc LCL. }
unit tnk_trace;

{$mode objfpc}{$H+}
{$PACKRECORDS C}

interface

uses
  Classes, SysUtils, tnk_types, tnk_net;

type
  { một lần thử: Ip = 0 / Ms = -1 khi không có trả lời }
  TTraceProbe = record
    Ip: TIPv4;
    Ms: Integer;
  end;
  TTraceProbes = array of TTraceProbe;

{ gửi một gói ICMP echo với TTL cho trước. True = đã thử được (HopIp = 0 nếu hết giờ);
  False = hệ thống không cho gửi theo cách này (dùng công cụ traceroute của hệ thống). }
function TraceHop(Dest: TIPv4; Ttl, TimeoutMs: Integer; out HopIp: TIPv4; out Ms: Integer;
  out Reached: Boolean): Boolean;
{ dò đường: mỗi hop 3 lần thử, tên DNS ngược; dừng khi tới đích hoặc 4 hop liên tiếp không trả lời }
procedure RunTraceroute(const Host: string; MaxHops: Integer; Emit: TEmitProc; Stop: PBoolean);
{ MTR: lặp Rounds vòng trên cả đường đi, cuối cùng in bảng hop: mất %, gửi, nhỏ nhất / trung bình / lớn nhất ms }
procedure RunMtr(const Host: string; Rounds: Integer; Emit: TEmitProc; Stop: PBoolean);

{ phân tích một dòng của traceroute -n / tracepath -n: " 3  10.0.0.1  5.1 ms  10.0.0.2  6.2 ms *",
  " 2:  192.168.1.1   0.555ms asymm  3", " 4:  no reply". False nếu không phải dòng hop }
function ParseTraceLine(const Line: string; out Hop: Integer; out Probes: TTraceProbes): Boolean;

implementation

uses
  StrUtils, Math, tnk_sys, tnk_dns, tnk_i18n
  {$IFDEF WINDOWS}, Windows, WinSock2{$ENDIF}
  {$IFDEF UNIX}, BaseUnix, Sockets{$ENDIF};

threadvar
  { lần thử gần nhất nhận ICMP "không tới được" từ router giữa đường (không phải hết TTL) }
  HopUnreach: Boolean;

const
  MAX_SILENT = 4;       // số hop liên tiếp không trả lời thì dừng
  PROBE_MS = 1500;      // thời gian chờ mỗi lần thử (traceroute)
  MTR_PROBE_MS = 1000;

function Stopped(Stop: PBoolean): Boolean; inline;
begin
  Result := (Stop <> nil) and Stop^;
end;

function Elapsed(T0: QWord): Integer; inline;
begin
  Result := Integer(GetTickCount64 - T0);
end;

{ ====================================================================== một lần thử }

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

const
  IP_SUCCESS = 0;
  IP_DEST_NET_UNREACHABLE = 11002;
  IP_DEST_HOST_UNREACHABLE = 11003;
  IP_DEST_PROT_UNREACHABLE = 11004;
  IP_DEST_PORT_UNREACHABLE = 11005;
  IP_TTL_EXPIRED_TRANSIT = 11013;
  IP_TTL_EXPIRED_REASSEM = 11014;

function IcmpCreateFile: THandle; stdcall; external 'iphlpapi.dll';
function IcmpCloseHandle(H: THandle): BOOL; stdcall; external 'iphlpapi.dll';
function IcmpSendEcho(H: THandle; Dest: ULONG; Req: Pointer; ReqSize: Word; Opt: Pointer; Reply: Pointer;
  ReplySize: DWORD; Timeout: DWORD): DWORD; stdcall; external 'iphlpapi.dll';

function TraceHop(Dest: TIPv4; Ttl, TimeoutMs: Integer; out HopIp: TIPv4; out Ms: Integer;
  out Reached: Boolean): Boolean;
var
  h: THandle;
  data: array[0..31] of Byte;
  rep: array[0..511] of Byte;
  r: PICMP_ECHO_REPLY;
  opt: IP_OPTION_INFORMATION;
  n, st: DWORD;
  t0: QWord;
begin
  Result := False;
  HopIp := 0;
  Ms := -1;
  Reached := False;
  HopUnreach := False;
  h := IcmpCreateFile;
  if h = INVALID_HANDLE_VALUE then
    Exit;
  try
    Result := True;
    FillChar(data, SizeOf(data), Ord('t'));
    FillChar(rep, SizeOf(rep), 0);
    FillChar(opt, SizeOf(opt), 0);
    opt.Ttl := Ttl;
    t0 := GetTickCount64;
    n := IcmpSendEcho(h, htonl(Dest), @data, SizeOf(data), @opt, @rep, SizeOf(rep), TimeoutMs);
    r := @rep;
    st := r^.Status;
    // khi TTL hết hạn, tùy bản Windows IcmpSendEcho trả 0 (GetLastError = mã lỗi) nhưng vẫn điền bộ đệm
    if (n = 0) and (r^.Address = 0) then
      st := GetLastError;
    case st of
      IP_SUCCESS:
        begin
          HopIp := ntohl(r^.Address);
          Ms := r^.RoundTripTime;
          Reached := True;
        end;
      IP_TTL_EXPIRED_TRANSIT, IP_TTL_EXPIRED_REASSEM,
      IP_DEST_NET_UNREACHABLE, IP_DEST_HOST_UNREACHABLE, IP_DEST_PROT_UNREACHABLE, IP_DEST_PORT_UNREACHABLE:
        if r^.Address <> 0 then
        begin
          HopIp := ntohl(r^.Address);
          Ms := Elapsed(t0);
          // đích báo "không tới được" từ chính nó = đã tới đích
          Reached := HopIp = Dest;
          HopUnreach := (st <> IP_TTL_EXPIRED_TRANSIT) and (st <> IP_TTL_EXPIRED_REASSEM) and not Reached;
        end;
    end;
  finally
    IcmpCloseHandle(h);
  end;
end;
{$ENDIF}

{$IFDEF LINUX}
type
  TIoVec = record
    Base: Pointer;
    Len: PtrUInt;
  end;
  TMsgHdr = record
    Name: Pointer;
    NameLen: LongWord;
    Iov: ^TIoVec;
    IovLen: PtrUInt;
    Control: Pointer;
    ControlLen: PtrUInt;
    Flags: LongInt;
  end;
  TCMsgHdr = record
    Len: PtrUInt;
    Level: LongInt;
    CType: LongInt;
  end;
  PCMsgHdr = ^TCMsgHdr;
  TSockExtErr = record
    ee_errno: LongWord;
    ee_origin, ee_type, ee_code, ee_pad: Byte;
    ee_info, ee_data: LongWord;
  end;
  PSockExtErr = ^TSockExtErr;

const
  SOL_IP_ = 0;
  IP_TTL_ = 2;
  IP_RECVERR_ = 11;
  MSG_ERRQUEUE_ = $2000;
  SO_EE_ORIGIN_ICMP = 2;

function recvmsg(S: LongInt; Msg: Pointer; Flags: LongInt): PtrInt; cdecl; external 'c';

var
  TraceDenied: Boolean = False;
  TraceSeq: LongInt = 0;

function Cksum(P: PByte; N: Integer): Word;
var
  sum: LongWord;
  i: Integer;
begin
  sum := 0;
  i := 0;
  while i < N - 1 do
  begin
    Inc(sum, (LongWord(P[i]) shl 8) or P[i + 1]);
    Inc(i, 2);
  end;
  if Odd(N) then
    Inc(sum, LongWord(P[N - 1]) shl 8);
  while sum shr 16 <> 0 do
    sum := (sum and $FFFF) + (sum shr 16);
  Result := Word(not sum);
end;

function AlignC(N: PtrUInt): PtrUInt; inline;
begin
  Result := (N + SizeOf(PtrUInt) - 1) and not PtrUInt(SizeOf(PtrUInt) - 1);
end;

function TraceHop(Dest: TIPv4; Ttl, TimeoutMs: Integer; out HopIp: TIPv4; out Ms: Integer;
  out Reached: Boolean): Boolean;
var
  sk: LongInt;
  pkt: array[0..39] of Byte;
  buf: array[0..1499] of Byte;
  ctl: array[0..511] of Byte;
  a, from: TInetSockAddr;
  fl: TSockLen;
  v, seq, n, left: Integer;
  ck: Word;
  t0: QWord;
  pf: pollfd;
  iov: TIoVec;
  mh: TMsgHdr;
  cm: PCMsgHdr;
  ee: PSockExtErr;
  off: PInetSockAddr;
begin
  Result := False;
  HopIp := 0;
  Ms := -1;
  Reached := False;
  HopUnreach := False;
  if TraceDenied then
    Exit;
  sk := fpSocket(AF_INET, SOCK_DGRAM, 1 {IPPROTO_ICMP});
  if sk < 0 then
  begin
    TraceDenied := True;   // net.ipv4.ping_group_range không cho → dùng traceroute / tracepath
    Exit;
  end;
  try
    v := Ttl;
    if fpsetsockopt(sk, SOL_IP_, IP_TTL_, @v, SizeOf(v)) <> 0 then
      Exit;
    v := 1;
    if fpsetsockopt(sk, SOL_IP_, IP_RECVERR_, @v, SizeOf(v)) <> 0 then
      Exit;
    Result := True;
    seq := InterLockedIncrement(TraceSeq) and $FFFF;
    FillChar(pkt, SizeOf(pkt), 0);
    pkt[0] := 8;                       // echo request (id do nhân Linux tự đặt)
    pkt[6] := seq shr 8;
    pkt[7] := seq and $FF;
    FillChar(pkt[8], 32, Ord('t'));
    ck := Cksum(@pkt, SizeOf(pkt));
    pkt[2] := ck shr 8;
    pkt[3] := ck and $FF;
    FillChar(a, SizeOf(a), 0);
    a.sin_family := AF_INET;
    a.sin_addr.s_addr := htonl(Dest);
    t0 := GetTickCount64;
    if fpSendTo(sk, @pkt, SizeOf(pkt), 0, @a, SizeOf(a)) < 0 then
      Exit;   // VD mạng không tới được – coi như không trả lời
    while True do
    begin
      left := TimeoutMs - Elapsed(t0);
      if left <= 0 then
        Exit;
      pf.fd := sk;
      pf.events := POLLIN;
      pf.revents := 0;
      n := fpPoll(@pf, 1, left);
      if n < 0 then
      begin
        if fpgeterrno = ESysEINTR then
          Continue;
        Exit;
      end;
      if n = 0 then
        Exit;
      if pf.revents and POLLERR <> 0 then
      begin
        // lỗi ICMP (hết TTL / không tới được) nằm trong hàng đợi lỗi của socket
        FillChar(mh, SizeOf(mh), 0);
        iov.Base := @buf;
        iov.Len := SizeOf(buf);
        mh.Name := @from;
        mh.NameLen := SizeOf(from);
        mh.Iov := @iov;
        mh.IovLen := 1;
        mh.Control := @ctl;
        mh.ControlLen := SizeOf(ctl);
        if recvmsg(sk, @mh, MSG_ERRQUEUE_) < 0 then
          Continue;
        if mh.ControlLen < SizeOf(TCMsgHdr) then
          Continue;
        cm := PCMsgHdr(@ctl);
        while (PtrUInt(cm) + SizeOf(TCMsgHdr) <= PtrUInt(@ctl) + mh.ControlLen) and (cm^.Len >= SizeOf(TCMsgHdr)) do
        begin
          if (cm^.Level = SOL_IP_) and (cm^.CType = IP_RECVERR_) then
          begin
            ee := PSockExtErr(PByte(cm) + AlignC(SizeOf(TCMsgHdr)));
            if ee^.ee_origin = SO_EE_ORIGIN_ICMP then
            begin
              off := PInetSockAddr(PByte(ee) + SizeOf(TSockExtErr));   // SO_EE_OFFENDER
              HopIp := ntohl(off^.sin_addr.s_addr);
              Ms := Elapsed(t0);
              // loại 11 = hết TTL (hop trung gian); loại 3 = không tới được – từ chính đích thì coi như tới đích
              Reached := (ee^.ee_type = 3) and (HopIp = Dest);
              HopUnreach := (ee^.ee_type = 3) and not Reached;
              Exit;
            end;
          end;
          cm := PCMsgHdr(PByte(cm) + AlignC(cm^.Len));
        end;
        Continue;
      end;
      if pf.revents and POLLIN <> 0 then
      begin
        fl := SizeOf(from);
        n := fpRecvFrom(sk, @buf, SizeOf(buf), 0, @from, @fl);
        // Linux trả phần ICMP (không có đầu IP): echo reply = loại 0, đúng số thứ tự
        if (n >= 8) and (buf[0] = 0) and (((buf[6] shl 8) or buf[7]) = seq) then
        begin
          HopIp := ntohl(from.sin_addr.s_addr);
          Ms := Elapsed(t0);
          Reached := True;
          Exit;
        end;
      end;
    end;
  finally
    fpClose(sk);
  end;
end;
{$ENDIF}

{$IF not defined(WINDOWS) and not defined(LINUX)}
{ macOS / BSD: dùng traceroute của hệ thống (UDP, không cần root) }
function TraceHop(Dest: TIPv4; Ttl, TimeoutMs: Integer; out HopIp: TIPv4; out Ms: Integer;
  out Reached: Boolean): Boolean;
begin
  HopIp := 0;
  Ms := -1;
  Reached := False;
  Result := False;
end;
{$ENDIF}

{ ====================================================================== công cụ của hệ thống }

function ParseNum(const S: string; out V: Double): Boolean;
var
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  Result := TryStrToFloat(StringReplace(S, ',', '.', []), V, fs);
end;

function ParseTraceLine(const Line: string; out Hop: Integer; out Probes: TTraceProbes): Boolean;
var
  tk: TStringArray;
  t: string;
  i: Integer;
  cur, ip: TIPv4;
  v: Double;

  procedure Add(A: TIPv4; M: Integer);
  begin
    SetLength(Probes, Length(Probes) + 1);
    Probes[High(Probes)].Ip := A;
    Probes[High(Probes)].Ms := M;
  end;

begin
  Result := False;
  Hop := 0;
  Probes := nil;
  tk := Trim(Line).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  if Length(tk) < 2 then
    Exit;
  t := tk[0];
  while (t <> '') and (t[Length(t)] in [':', '?']) do
    SetLength(t, Length(t) - 1);
  if not TryStrToInt(t, Hop) or (Hop < 1) or (Hop > 255) then
    Exit;
  if Pos('[LOCALHOST]', Line) > 0 then
    Exit;   // dòng đầu của tracepath (MTU máy mình)
  cur := 0;
  i := 1;
  while i <= High(tk) do
  begin
    t := tk[i];
    if t = '*' then
      Add(0, -1)
    else if StrToIp(t, ip) then
      cur := ip
    else if (Length(t) > 2) and (t[1] = '(') and StrToIp(Copy(t, 2, Length(t) - 2), ip) then
      cur := ip
    else if SameText(t, 'no') and (i < High(tk)) and SameText(tk[i + 1], 'reply') then
    begin
      Add(0, -1);
      Inc(i);
    end
    else if EndsText('ms', t) and ParseNum(Copy(t, 1, Length(t) - 2), v) then
      Add(cur, Round(v))
    else if ParseNum(t, v) and (i < High(tk)) and SameText(tk[i + 1], 'ms') then
    begin
      Add(cur, Round(v));
      Inc(i);
    end;
    // còn lại: !H, !N, asymm, pmtu, reached… – bỏ qua
    Inc(i);
  end;
  Result := Length(Probes) > 0;
end;

type
  { chạy traceroute / tracepath, gom từng dòng }
  TToolTrace = class
  private
    FProc: TLineProcess;
    FLines: TStringList;
    FNext: Integer;
    FT0: QWord;
    FLimitMs: Integer;
    procedure OnLine(const L: string);
  public
    ToolName: string;
    constructor Create;
    destructor Destroy; override;
    { False nếu không có công cụ nào }
    function Start(Dest: TIPv4; MaxHops, Probes: Integer): Boolean;
    { đọc thêm đầu ra; False khi tiến trình đã xong (hoặc bị dừng / quá giờ) }
    function Poll(Stop: PBoolean): Boolean;
    function TakeLine(out L: string): Boolean;
  end;

constructor TToolTrace.Create;
begin
  inherited Create;
  FLines := TStringList.Create;
end;

destructor TToolTrace.Destroy;
begin
  FProc.Free;
  FLines.Free;
  inherited Destroy;
end;

procedure TToolTrace.OnLine(const L: string);
begin
  FLines.Add(L);
end;

function FindTraceTool(const Base: string): string;
const
  DIRS: array[0..3] of string = ('/usr/sbin/', '/usr/bin/', '/sbin/', '/bin/');
var
  i: Integer;
begin
  Result := FindTool(Base);
  if (Result <> '') and FileExists(Result) then
    Exit;
  Result := '';
  {$IFDEF UNIX}
  // app mở từ giao diện có PATH ngắn (thiếu /usr/sbin)
  for i := 0 to High(DIRS) do
    if FileExists(DIRS[i] + Base) then
      Exit(DIRS[i] + Base);
  {$ENDIF}
end;

function TToolTrace.Start(Dest: TIPv4; MaxHops, Probes: Integer): Boolean;
var
  exe: string;
  args: TStringList;
begin
  Result := False;
  {$IFDEF WINDOWS}
  Exit;   // Windows luôn dùng IcmpSendEcho
  {$ENDIF}
  args := TStringList.Create;
  try
    exe := FindTraceTool('traceroute');
    if exe <> '' then
    begin
      ToolName := 'traceroute';
      args.AddStrings(['-n', '-q', IntToStr(Probes), '-w', '2', '-m', IntToStr(MaxHops), IpToStr(Dest)]);
      FLimitMs := MaxHops * Probes * 2000 + 10000;
    end
    else
    begin
      exe := FindTraceTool('tracepath');
      if exe = '' then
        Exit;
      ToolName := 'tracepath';
      args.AddStrings(['-n', '-m', IntToStr(MaxHops), IpToStr(Dest)]);
      FLimitMs := MaxHops * 3000 + 10000;
    end;
    FProc := TLineProcess.Create(exe, args);
    FProc.OnLine := @OnLine;
    try
      FProc.Start;
    except
      FreeAndNil(FProc);
      Exit;
    end;
    FT0 := GetTickCount64;
    Result := True;
  finally
    args.Free;
  end;
end;

function TToolTrace.Poll(Stop: PBoolean): Boolean;
begin
  Result := False;
  if FProc = nil then
    Exit;
  if Stopped(Stop) or (Elapsed(FT0) > FLimitMs) then
  begin
    FProc.Stop(500);
    FProc.Pump;
    Exit;
  end;
  Result := FProc.Pump;
  if Result then
    Sleep(50);
end;

function TToolTrace.TakeLine(out L: string): Boolean;
begin
  Result := FNext < FLines.Count;
  if Result then
  begin
    L := FLines[FNext];
    Inc(FNext);
  end
  else
    L := '';
end;

{ ====================================================================== in kết quả }

type
  { tên DNS ngược của hop – hỏi máy chủ DNS hệ thống, có giới hạn thời gian, nhớ trong một lần chạy }
  TNameCache = class
  private
    FNames: TStringList;
    FServers: TStringArray;
    FLoaded: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Get(Ip: TIPv4): string;
  end;

constructor TNameCache.Create;
begin
  inherited Create;
  FNames := TStringList.Create;
end;

destructor TNameCache.Destroy;
begin
  FNames.Free;
  inherited Destroy;
end;

function TNameCache.Get(Ip: TIPv4): string;
var
  k, i: Integer;
  recs: TDnsRecords;
  err: string;
begin
  Result := '';
  if Ip = 0 then
    Exit;
  k := FNames.IndexOfName(IpToStr(Ip));
  if k >= 0 then
    Exit(FNames.ValueFromIndex[k]);
  if not FLoaded then
  begin
    FServers := SystemDnsServers;
    FLoaded := True;
  end;
  if Length(FServers) > 0 then
    if DnsQuery(DnsReverseName(Ip), DNS_PTR, FServers[0], 1200, recs, err) then
      for i := 0 to High(recs) do
        if recs[i].RType = DNS_PTR then
        begin
          Result := recs[i].Data;
          Break;
        end;
  FNames.Add(IpToStr(Ip) + '=' + Result);
end;

function MsText(Ms: Integer): string;
begin
  if Ms < 0 then
    Result := '*'
  else if Ms = 0 then
    Result := '<1 ms'
  else
    Result := IntToStr(Ms) + ' ms';
end;

{ " 3  10.0.0.1  router.isp.vn  5 ms  6 ms  *" – nhiều địa chỉ khác nhau (cân bằng tải) thì ghi thêm }
function HopLine(Hop: Integer; const P: TTraceProbes; Names: TNameCache): string;
var
  i, j: Integer;
  ips, rt, nm: string;
  seen: array of TIPv4;
  dup: Boolean;
begin
  ips := '';
  seen := nil;
  for i := 0 to High(P) do
    if P[i].Ip <> 0 then
    begin
      dup := False;
      for j := 0 to High(seen) do
        if seen[j] = P[i].Ip then
          dup := True;
      if dup then
        Continue;
      SetLength(seen, Length(seen) + 1);
      seen[High(seen)] := P[i].Ip;
      nm := Names.Get(P[i].Ip);
      if ips <> '' then
        ips := ips + ', ';
      ips := ips + IpToStr(P[i].Ip);
      if nm <> '' then
        ips := ips + ' (' + nm + ')';
    end;
  rt := '';
  for i := 0 to High(P) do
    rt := rt + PadText(MsText(P[i].Ms), 8);
  if ips = '' then
    ips := _('(không trả lời)');
  Result := Format('%3d  ', [Hop]) + PadText(TrimRight(rt), 3 * 8) + '  ' + ips;
end;

function ResolveTarget(const Host: string; Emit: TEmitProc; out Dest: TIPv4): Boolean;
begin
  Result := False;
  if Trim(Host) = '' then
  begin
    Emit(_('Chưa nhập máy đích.'));
    Exit;
  end;
  if not ResolveHost(Trim(Host), Dest) then
  begin
    Emit(Format(_('Không tìm thấy địa chỉ của %s'), [Trim(Host)]));
    Exit;
  end;
  Result := True;
end;

procedure NoMethod(Emit: TEmitProc);
begin
  Emit(_('Hệ thống không cho gửi gói ICMP và không tìm thấy traceroute / tracepath.'));
  {$IFDEF LINUX}
  Emit(_('Cách bật (Linux): sudo sysctl -w net.ipv4.ping_group_range="0 2147483647" hoặc cài gói traceroute.'));
  {$ENDIF}
end;

{ dò đường bằng công cụ của hệ thống – in từng hop khi đọc xong }
procedure ToolTraceroute(Dest: TIPv4; MaxHops: Integer; Emit: TEmitProc; Stop: PBoolean; Names: TNameCache);
var
  tt: TToolTrace;
  ln: string;
  hop, curHop, i: Integer;
  pr, acc: TTraceProbes;
  reached, running: Boolean;

  procedure Flush;
  var
    x: Integer;
  begin
    if curHop > 0 then
    begin
      Emit(HopLine(curHop, acc, Names));
      for x := 0 to High(acc) do
        if acc[x].Ip = Dest then
          reached := True;
    end;
    acc := nil;
  end;

begin
  tt := TToolTrace.Create;
  try
    if not tt.Start(Dest, MaxHops, 3) then
    begin
      NoMethod(Emit);
      Exit;
    end;
    Emit(Format(_('(dùng %s của hệ thống)'), [tt.ToolName]));
    curHop := 0;
    acc := nil;
    reached := False;
    repeat
      running := tt.Poll(Stop);
      while tt.TakeLine(ln) do
        if ParseTraceLine(ln, hop, pr) then
        begin
          if hop <> curHop then
          begin
            Flush;
            curHop := hop;
          end;
          for i := 0 to High(pr) do
          begin
            SetLength(acc, Length(acc) + 1);
            acc[High(acc)] := pr[i];
          end;
        end;
    until not running;
    Flush;
    Emit('');
    if Stopped(Stop) then
      Emit(_('Đã dừng.'))
    else if reached then
      Emit(Format(_('Tới đích sau %d hop.'), [curHop]))
    else
      Emit(_('Chưa tới đích (đích hoặc tường lửa chặn gói dò).'));
  finally
    tt.Free;
  end;
end;

procedure RunTraceroute(const Host: string; MaxHops: Integer; Emit: TEmitProc; Stop: PBoolean);
var
  dest, ip: TIPv4;
  ttl, p, ms, silent, got, unr, lastTtl: Integer;
  pr: TTraceProbes;
  reached, r, ok: Boolean;
  names: TNameCache;
  t0: QWord;
begin
  if not Assigned(Emit) then
    Exit;
  if (MaxHops < 1) or (MaxHops > 64) then
    MaxHops := 30;
  if not ResolveTarget(Host, Emit, dest) then
    Exit;
  Emit(Format(_('Dò đường tới %s (%s), tối đa %d hop'), [Trim(Host), IpToStr(dest), MaxHops]));
  names := TNameCache.Create;
  try
    t0 := GetTickCount64;
    // thử một gói trước để biết có gửi ICMP trực tiếp được không
    ok := TraceHop(dest, 1, PROBE_MS, ip, ms, r);
    if not ok then
    begin
      ToolTraceroute(dest, MaxHops, Emit, Stop, names);
      Exit;
    end;
    Emit('');
    reached := False;
    silent := 0;
    lastTtl := 0;
    for ttl := 1 to MaxHops do
    begin
      if Stopped(Stop) then
        Break;
      pr := nil;
      got := 0;
      unr := 0;
      for p := 1 to 3 do
      begin
        if Stopped(Stop) then
          Break;
        if not ((ttl = 1) and (p = 1)) then
          TraceHop(dest, ttl, PROBE_MS, ip, ms, r);
        SetLength(pr, Length(pr) + 1);
        pr[High(pr)].Ip := ip;
        pr[High(pr)].Ms := ms;
        if ip <> 0 then
          Inc(got);
        if HopUnreach then
          Inc(unr);
        if r then
          reached := True;
      end;
      if unr > 0 then
        Emit(HopLine(ttl, pr, names) + '  !' + _('không tới được'))
      else
        Emit(HopLine(ttl, pr, names));
      lastTtl := ttl;
      if reached then
        Break;
      // mọi trả lời ở hop này đều là "không tới được" → router báo không có đường tới đích
      if (unr > 0) and (unr = got) then
      begin
        Emit(_('Dừng: router báo không có đường tới đích (ICMP unreachable).'));
        Break;
      end;
      if got = 0 then
        Inc(silent)
      else
        silent := 0;
      if silent >= MAX_SILENT then
      begin
        Emit(Format(_('Dừng: %d hop liên tiếp không trả lời.'), [silent]));
        Break;
      end;
    end;
    Emit('');
    if Stopped(Stop) then
      Emit(_('Đã dừng.'))
    else if reached then
      Emit(Format(_('Tới đích sau %d hop · %.1f giây.'), [lastTtl, Elapsed(t0) / 1000]))
    else
      Emit(_('Chưa tới đích (đích hoặc tường lửa chặn gói dò).'));
  finally
    names.Free;
  end;
end;

{ ====================================================================== MTR }

type
  THopStat = record
    Ip: TIPv4;
    Others: Integer;      // số địa chỉ khác từng trả lời ở hop này (cân bằng tải / đổi đường)
    Sent, Recv: Integer;
    MinMs, MaxMs: Integer;
    SumMs: Int64;
  end;

procedure AddSample(var H: THopStat; Ip: TIPv4; Ms: Integer);
begin
  Inc(H.Sent);
  if Ip = 0 then
    Exit;
  if H.Ip = 0 then
    H.Ip := Ip
  else if H.Ip <> Ip then
    Inc(H.Others);
  Inc(H.Recv);
  if Ms < 0 then
    Ms := 0;
  if (H.Recv = 1) or (Ms < H.MinMs) then
    H.MinMs := Ms;
  if Ms > H.MaxMs then
    H.MaxMs := Ms;
  Inc(H.SumMs, Ms);
end;

procedure EmitMtrTable(const St: array of THopStat; Count: Integer; Emit: TEmitProc; Names: TNameCache);
var
  tbl: TTextTable;
  i: Integer;
  addr, nm: string;
begin
  tbl := nil;
  TableAdd(tbl, ['Hop', _('Địa chỉ'), _('Mất'), _('Gửi'), _('Nhỏ nhất'), _('TB'), _('Lớn nhất'), _('Tên')]);
  for i := 1 to Count do
  begin
    if St[i].Ip <> 0 then
    begin
      addr := IpToStr(St[i].Ip);
      if St[i].Others > 0 then
        addr := addr + ' +';
      nm := Names.Get(St[i].Ip);
    end
    else
    begin
      addr := '???';
      nm := '';
    end;
    if St[i].Recv > 0 then
      TableAdd(tbl, [IntToStr(i), addr,
        FormatFloat('0.0', 100 * (St[i].Sent - St[i].Recv) / Max(1, St[i].Sent)) + '%',
        IntToStr(St[i].Sent), IntToStr(St[i].MinMs), FormatFloat('0.0', St[i].SumMs / St[i].Recv),
        IntToStr(St[i].MaxMs), nm])
    else
      TableAdd(tbl, [IntToStr(i), addr, IfThen(St[i].Sent > 0, '100.0%', '-'), IntToStr(St[i].Sent),
        '-', '-', '-', nm]);
  end;
  TableEmit(tbl, Emit);
end;

procedure RunMtr(const Host: string; Rounds: Integer; Emit: TEmitProc; Stop: PBoolean);
const
  MAXH = 30;
var
  dest, ip: TIPv4;
  st: array[0..MAXH] of THopStat;
  rnd, ttl, pathLen, ms, silent, lastLive, i, hop, maxHop: Integer;
  r, ok, reached, running: Boolean;
  names: TNameCache;
  rt0, t0: QWord;
  tt: TToolTrace;
  ln, tool: string;
  pr: TTraceProbes;
  seenHop: array[0..MAXH] of Boolean;
begin
  if not Assigned(Emit) then
    Exit;
  if Rounds < 1 then
    Rounds := 10;
  if Rounds > 1000 then
    Rounds := 1000;
  if not ResolveTarget(Host, Emit, dest) then
    Exit;
  Emit(Format(_('MTR tới %s (%s), %d vòng'), [Trim(Host), IpToStr(dest), Rounds]));
  for i := 0 to MAXH do
    st[i] := Default(THopStat);
  names := TNameCache.Create;
  try
    t0 := GetTickCount64;
    ok := TraceHop(dest, 1, MTR_PROBE_MS, ip, ms, r);
    pathLen := MAXH;
    maxHop := 0;
    reached := False;
    tool := '';
    for rnd := 1 to Rounds do
    begin
      if Stopped(Stop) then
        Break;
      rt0 := GetTickCount64;
      if ok then
      begin
        silent := 0;
        lastLive := 0;
        for ttl := 1 to pathLen do
        begin
          if Stopped(Stop) then
            Break;
          if not ((rnd = 1) and (ttl = 1)) then
            TraceHop(dest, ttl, MTR_PROBE_MS, ip, ms, r);
          AddSample(st[ttl], ip, ms);
          if ttl > maxHop then
            maxHop := ttl;
          if ip <> 0 then
          begin
            silent := 0;
            lastLive := ttl;
          end
          else
            Inc(silent);
          if r then
          begin
            reached := True;
            pathLen := ttl;   // đường ngắn lại (đổi tuyến) thì thu gọn
            maxHop := ttl;
            Break;
          end;
          // router báo không có đường tới đích → đường đi dừng ở hop này
          if HopUnreach and (rnd = 1) then
          begin
            pathLen := ttl;
            maxHop := ttl;
            Break;
          end;
          // vòng đầu: chưa tới đích mà nhiều hop im lặng liên tiếp → giới hạn đường đi
          if (rnd = 1) and (silent >= MAX_SILENT) then
          begin
            pathLen := Min(MAXH, lastLive + 1);
            maxHop := pathLen;
            Break;
          end;
        end;
      end
      else
      begin
        // không gửi ICMP trực tiếp được: mỗi vòng chạy traceroute / tracepath một lần (1 lần thử mỗi hop)
        tt := TToolTrace.Create;
        try
          if not tt.Start(dest, MAXH, 1) then
          begin
            NoMethod(Emit);
            Exit;
          end;
          tool := tt.ToolName;
          FillChar(seenHop, SizeOf(seenHop), 0);
          repeat
            running := tt.Poll(Stop);
            while tt.TakeLine(ln) do
              if ParseTraceLine(ln, hop, pr) and (hop <= MAXH) and not seenHop[hop] then
              begin
                seenHop[hop] := True;   // tracepath có thể in nhiều dòng cho một hop – lấy dòng đầu
                AddSample(st[hop], pr[0].Ip, pr[0].Ms);
                if hop > maxHop then
                  maxHop := hop;
                if pr[0].Ip = dest then
                  reached := True;
              end;
          until not running;
        finally
          tt.Free;
        end;
      end;
      Emit(Format(_('Vòng %d/%d xong (%d ms)'), [rnd, Rounds, Elapsed(rt0)]));
      // mỗi vòng ít nhất 1 giây – tránh dồn gói
      while (rnd < Rounds) and (Elapsed(rt0) < 1000) and not Stopped(Stop) do
        Sleep(50);
    end;
    if tool <> '' then
      Emit(Format(_('(dùng %s của hệ thống)'), [tool]));
    Emit('');
    if maxHop > 0 then
      EmitMtrTable(st, maxHop, Emit, names);
    Emit('');
    if Stopped(Stop) then
      Emit(_('Đã dừng.'));
    if reached then
      Emit(Format(_('Tới đích sau %d hop · %.1f giây.'), [maxHop, Elapsed(t0) / 1000]))
    else
      Emit(_('Chưa tới đích (đích hoặc tường lửa chặn gói dò).'));
    Emit(_('Mất gói ở hop giữa mà hop sau không mất thường do router hạn chế trả lời ICMP – không phải lỗi đường truyền.'));
  finally
    names.Free;
  end;
end;

end.
