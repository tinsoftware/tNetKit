{ tNetKit – địa chỉ IPv4, dải quét (CIDR / khoảng / danh sách), máy tính subnet, card mạng của máy này.
  Không phụ thuộc LCL (dùng cả bản dòng lệnh). IPv4 lưu dạng LongWord theo thứ tự máy (192.168.1.1 = $C0A80101). }
unit tnk_net;

{$mode objfpc}{$H+}
{$PACKRECORDS C}

interface

uses
  Classes, SysUtils;

type
  TIPv4 = LongWord;
  TIpArray = array of TIPv4;
  { một mạng / dải trong ô Dải quét – để nhóm kết quả khi quét nhiều dải }
  TTargetNet = record
    Name: string;      // "10.0.19.0/24", "192.168.5.10-50", "10.0.0.5"
    Lo, Hi: TIPv4;
  end;
  TTargetNets = array of TTargetNet;

  TNetIface = record
    Name: string;        // tên card (eth0, Ethernet, Wi-Fi…)
    Desc: string;        // mô tả (Windows)
    Ip, Mask, Gateway: TIPv4;
    Mac: string;         // AA:BB:CC:DD:EE:FF
    Tunnel: Boolean;     // loại card là đường hầm / PPP (Windows: IF_TYPE_PPP 23, IF_TYPE_TUNNEL 131)
  end;
  TNetIfaceArray = array of TNetIface;

  TSubnetInfo = record
    Ip, Mask, Network, Broadcast, First, Last, Wildcard: TIPv4;
    Prefix: Integer;
    Hosts: Int64;        // số địa chỉ dùng được cho máy
    IpClass: string;     // A / B / C / D / E
    IsPrivate: Boolean;
  end;

const
  MAX_SCAN_HOSTS = 65536;   // một lần quét tối đa /16

function IpToStr(A: TIPv4): string;
function StrToIp(const S: string; out A: TIPv4): Boolean;
function IsIpText(const S: string): Boolean;
function PrefixToMask(Prefix: Integer): TIPv4;
function MaskToPrefix(Mask: TIPv4): Integer;   // -1 nếu mặt nạ không liền
{ dải riêng / nội bộ (RFC 1918, CGNAT 100.64/10, link-local 169.254/16, loopback) }
function IsPrivateIp(A: TIPv4): Boolean;
{ "192.168.1.0/24" · "192.168.1.10-50" · "192.168.1.10-192.168.1.80" · "10.0.0.5" · "router.local";
  nhiều mục cách nhau bằng dấu phẩy, chấm phẩy, khoảng trắng hoặc xuống dòng. /24 trở xuống bỏ địa chỉ mạng & broadcast. }
function ParseTargets(const Spec: string; out List: TIpArray; out Err: string;
  MaxHosts: Integer = MAX_SCAN_HOSTS): Boolean;
{ máy tính subnet: "192.168.1.10/24", "192.168.1.10 255.255.255.0", "10.0.0.0/8" }
function CalcSubnet(const Spec: string; out Info: TSubnetInfo; out Err: string): Boolean;
{ card mạng IPv4 đang có địa chỉ (bỏ loopback) }
function ListIfaces: TNetIfaceArray;
{ dải mạng của card, VD 192.168.1.0/24 (mạng lớn hơn /16 thì thu về /24 quanh địa chỉ của máy) }
function IfaceSubnet(const I: TNetIface): string;
{ card ảo / VPN không có gateway (VMware, VirtualBox, Hyper-V, Docker, WSL, TAP, WireGuard…) – mặc định không quét.
  Card ảo CÓ gateway (switch ngoài Hyper-V, cầu nối máy ảo) vẫn là mạng thật của máy }
function IfaceIsVirtual(const I: TNetIface): Boolean;
{ card VPN / đường hầm (kể cả khi có gateway): PPP, L2TP / PPTP / SSTP / IKEv2, OpenVPN, WireGuard, FortiClient,
  AnyConnect, GlobalProtect, DrayTek Smart VPN… – gateway của card này là cổng VPN, không phải router ra Internet }
function IfaceIsTunnel(const I: TNetIface): Boolean;
{ các mạng của máy này, không trùng: Mode 0 = theo mặt nạ thật của từng card (IfaceSubnet), 1 = /24 quanh địa chỉ
  của từng card; bỏ card ảo / VPN & 169.254.x trừ khi InclVirtual (không còn mạng nào thì lấy cả card ảo).
  Bản mẫu TNK_DEMO: 192.168.1.0/24 }
function LocalSubnets(Mode: Integer; InclVirtual: Boolean = False): TStringArray;
{ đổi từng mục của dải quét về mạng /24 chứa nó ("10.0.19.7" → "10.0.19.0/24", "@local" → "@local24");
  mục rộng hơn /24 hoặc tên máy giữ nguyên; rỗng → các mạng /24 của máy này }
function ToSlash24(const Spec: string): string;
{ thay từ khoá "@local" (mạng của máy này) / "@local24" (/24 của từng card) bằng danh sách dải – dùng được trong
  lịch quét & dòng lệnh, đổi mạng (DHCP, Wi-Fi khác) vẫn quét đúng }
function ExpandLocalTargets(const Spec: string): string;
{ các mạng / dải trong dải quét (đã mở @local; tên máy bỏ qua – không tra DNS), không trùng tên }
function TargetNets(const Spec: string): TTargetNets;
{ mạng đầu tiên chứa Ip; -1 nếu không thuộc mạng nào }
function NetIndexOf(const Nets: TTargetNets; Ip: TIPv4): Integer;
{ tra tên → IPv4 (DNS / hosts); False nếu không ra }
function ResolveHost(const Host: string; out A: TIPv4): Boolean;
{ chuẩn hóa MAC về AA:BB:CC:DD:EE:FF; '' nếu không hợp lệ / toàn 0 }
function NormMac(const S: string): string;
function MacFromBytes(P: PByte; Len: Integer): string;
{ MAC ngẫu nhiên / do quản trị đặt (bit U/L) – điện thoại dùng "địa chỉ riêng tư" }
function IsLocalMac(const Mac: string): Boolean;

implementation

uses
  StrUtils
  {$IFDEF WINDOWS}, Windows, WinSock2{$ENDIF}
  {$IFDEF UNIX}, BaseUnix, Sockets, netdb{$ENDIF}, tnk_sys;

function IpToStr(A: TIPv4): string;
begin
  Result := Format('%d.%d.%d.%d', [(A shr 24) and $FF, (A shr 16) and $FF, (A shr 8) and $FF, A and $FF]);
end;

function StrToIp(const S: string; out A: TIPv4): Boolean;
var
  p: TStringArray;
  i, v: Integer;
begin
  Result := False;
  A := 0;
  p := Trim(S).Split(['.']);
  if Length(p) <> 4 then
    Exit;
  for i := 0 to 3 do
  begin
    if (p[i] = '') or (Length(p[i]) > 3) or not TryStrToInt(p[i], v) or (v < 0) or (v > 255) then
      Exit;
    A := (A shl 8) or TIPv4(v);
  end;
  Result := True;
end;

function IsIpText(const S: string): Boolean;
var
  a: TIPv4;
begin
  Result := StrToIp(S, a);
end;

function PrefixToMask(Prefix: Integer): TIPv4;
begin
  if Prefix <= 0 then
    Result := 0
  else if Prefix >= 32 then
    Result := $FFFFFFFF
  else
    Result := TIPv4($FFFFFFFF shl (32 - Prefix));
end;

function MaskToPrefix(Mask: TIPv4): Integer;
var
  i: Integer;
begin
  Result := 0;
  i := 31;
  while (i >= 0) and ((Mask shr i) and 1 = 1) do
  begin
    Inc(Result);
    Dec(i);
  end;
  if PrefixToMask(Result) <> Mask then
    Result := -1;
end;

function IsPrivateIp(A: TIPv4): Boolean;
begin
  Result := ((A and $FF000000) = $0A000000) or      // 10/8
    ((A and $FFF00000) = $AC100000) or               // 172.16/12
    ((A and $FFFF0000) = $C0A80000) or               // 192.168/16
    ((A and $FFC00000) = $64400000) or               // 100.64/10
    ((A and $FFFF0000) = $A9FE0000) or               // 169.254/16
    ((A and $FF000000) = $7F000000);                 // 127/8
end;

function NormMac(const S: string): string;
var
  h: string;
  i: Integer;
begin
  Result := '';
  h := '';
  for i := 1 to Length(S) do
    if S[i] in ['0'..'9', 'a'..'f', 'A'..'F'] then
      h := h + UpCase(S[i])
    else if not (S[i] in [':', '-', '.', ' ']) then
      Exit;
  if (Length(h) <> 12) or (h = '000000000000') or (h = 'FFFFFFFFFFFF') then
    Exit;
  for i := 0 to 5 do
  begin
    if i > 0 then
      Result := Result + ':';
    Result := Result + Copy(h, i * 2 + 1, 2);
  end;
end;

function MacFromBytes(P: PByte; Len: Integer): string;
var
  i: Integer;
begin
  Result := '';
  if Len <> 6 then
    Exit;
  for i := 0 to 5 do
  begin
    if i > 0 then
      Result := Result + ':';
    Result := Result + IntToHex(P[i], 2);
  end;
  Result := NormMac(Result);
end;

function IsLocalMac(const Mac: string): Boolean;
var
  b: Integer;
begin
  Result := (Length(Mac) >= 2) and TryStrToInt('$' + Copy(Mac, 1, 2), b) and (b and 2 = 2);
end;

{ ---------- dải quét ---------- }

procedure AddRange(var L: TIpArray; var N: Integer; A, B: TIPv4; MaxHosts: Integer; var Over: Boolean);
var
  x: QWord;
begin
  x := A;
  while x <= B do
  begin
    if N >= MaxHosts then
    begin
      Over := True;
      Exit;
    end;
    if N >= Length(L) then
      SetLength(L, Length(L) * 2 + 256);
    L[N] := TIPv4(x);
    Inc(N);
    Inc(x);
  end;
end;

function ParseTargets(const Spec: string; out List: TIpArray; out Err: string; MaxHosts: Integer): Boolean;
var
  parts: TStringArray;
  t, a, b: string;
  i, k, n, pre, v: Integer;
  ia, ib, m: TIPv4;
  over: Boolean;
begin
  Result := False;
  Err := '';
  List := nil;
  n := 0;
  over := False;
  parts := StringReplace(StringReplace(StringReplace(ExpandLocalTargets(Spec), #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]),
    ';', ' ', [rfReplaceAll]).Replace(',', ' ').Split([' '], TStringSplitOptions.ExcludeEmpty);
  if Length(parts) = 0 then
  begin
    Err := 'empty';
    Exit;
  end;
  for i := 0 to High(parts) do
  begin
    t := Trim(parts[i]);
    k := Pos('/', t);
    if k > 0 then
    begin
      // CIDR
      if not StrToIp(Copy(t, 1, k - 1), ia) or not TryStrToInt(Copy(t, k + 1, 3), pre) or (pre < 0) or (pre > 32) then
      begin
        Err := t;
        Exit;
      end;
      m := PrefixToMask(pre);
      ia := ia and m;
      ib := ia or not m;
      if pre <= 30 then
      begin
        Inc(ia);   // bỏ địa chỉ mạng & broadcast
        Dec(ib);
      end;
      AddRange(List, n, ia, ib, MaxHosts, over);
    end
    else if Pos('-', t) > 0 then
    begin
      k := Pos('-', t);
      a := Copy(t, 1, k - 1);
      b := Copy(t, k + 1, MaxInt);
      if not StrToIp(a, ia) then
      begin
        Err := t;
        Exit;
      end;
      if StrToIp(b, ib) then
      else if TryStrToInt(b, v) and (v >= 0) and (v <= 255) then
        ib := (ia and $FFFFFF00) or TIPv4(v)
      else
      begin
        Err := t;
        Exit;
      end;
      if ib < ia then
      begin
        Err := t;
        Exit;
      end;
      AddRange(List, n, ia, ib, MaxHosts, over);
    end
    else if StrToIp(t, ia) then
      AddRange(List, n, ia, ia, MaxHosts, over)
    else if ResolveHost(t, ia) then
      AddRange(List, n, ia, ia, MaxHosts, over)
    else
    begin
      Err := t;
      Exit;
    end;
    if over then
    begin
      Err := 'too-many';
      Exit;
    end;
  end;
  SetLength(List, n);
  Result := n > 0;
  if not Result then
    Err := 'empty';
end;

function CalcSubnet(const Spec: string; out Info: TSubnetInfo; out Err: string): Boolean;
var
  t, a, b: string;
  k, pre: Integer;
  ip, m: TIPv4;
begin
  Result := False;
  Err := '';
  Info := Default(TSubnetInfo);
  t := Trim(Spec);
  k := Pos('/', t);
  if k = 0 then
    k := Pos(' ', t);
  if k = 0 then
  begin
    a := t;
    b := '24';
  end
  else
  begin
    a := Trim(Copy(t, 1, k - 1));
    b := Trim(Copy(t, k + 1, MaxInt));
  end;
  if not StrToIp(a, ip) then
  begin
    Err := a;
    Exit;
  end;
  if StrToIp(b, m) then
  begin
    pre := MaskToPrefix(m);
    if pre < 0 then
    begin
      Err := b;
      Exit;
    end;
  end
  else if TryStrToInt(b, pre) and (pre >= 0) and (pre <= 32) then
    m := PrefixToMask(pre)
  else
  begin
    Err := b;
    Exit;
  end;
  Info.Ip := ip;
  Info.Mask := m;
  Info.Prefix := pre;
  Info.Wildcard := not m;
  Info.Network := ip and m;
  Info.Broadcast := Info.Network or not m;
  if pre >= 31 then
  begin
    Info.First := Info.Network;
    Info.Last := Info.Broadcast;
    Info.Hosts := QWord(Info.Broadcast) - Info.Network + 1;
  end
  else
  begin
    Info.First := Info.Network + 1;
    Info.Last := Info.Broadcast - 1;
    Info.Hosts := QWord(Info.Broadcast) - Info.Network - 1;
  end;
  case ip shr 24 of
    0..127: Info.IpClass := 'A';
    128..191: Info.IpClass := 'B';
    192..223: Info.IpClass := 'C';
    224..239: Info.IpClass := 'D';
  else
    Info.IpClass := 'E';
  end;
  Info.IsPrivate := IsPrivateIp(ip);
  Result := True;
end;

function IfaceSubnet(const I: TNetIface): string;
var
  pre: Integer;
  m: TIPv4;
begin
  pre := MaskToPrefix(I.Mask);
  if (pre < 16) or (pre > 30) then
    pre := 24;   // mạng quá lớn / mặt nạ lạ → /24 quanh địa chỉ của máy
  m := PrefixToMask(pre);
  Result := IpToStr(I.Ip and m) + '/' + IntToStr(pre);
end;

function IfaceIsVirtual(const I: TNetIface): Boolean;
const
  KEYS: array[0..21] of string = ('vmware', 'virtualbox', 'vbox', 'hyper-v', 'vethernet', 'virtual', 'docker',  {noi18n}
    'wsl', 'tap-', 'tap0', 'wireguard', 'wintun', 'tailscale', 'zerotier', 'npcap loopback', 'bluetooth', 'veth',  {noi18n}
    'virbr', 'vmnet', 'vboxnet', 'lxcbr', 'openvpn');  {noi18n}
  PRE: array[0..5] of string = ('br-', 'tun', 'tap', 'wg', 'zt', 'utun');  {noi18n}
var
  t, nm: string;
  k: Integer;
begin
  Result := (I.Ip shr 16) = $A9FE;   // 169.254.x.x – tự cấp, không có DHCP
  if Result or (I.Gateway <> 0) then
    Exit;
  t := LowerCase(I.Desc + ' ' + I.Name);
  nm := LowerCase(I.Name);
  for k := 0 to High(KEYS) do
    if Pos(KEYS[k], t) > 0 then
      Exit(True);
  for k := 0 to High(PRE) do
    if StartsStr(PRE[k], nm) then
      Exit(True);
end;

function IfaceIsTunnel(const I: TNetIface): Boolean;
const
  KEYS: array[0..24] of string = ('vpn', 'ppp', 'slip', 'wan miniport', 'l2tp', 'pptp', 'sstp', 'ikev2', 'ipsec',  {noi18n}
    'openvpn', 'wireguard', 'wintun', 'tap-windows', 'forti', 'anyconnect', 'globalprotect', 'pangp', 'sonicwall',  {noi18n}
    'netextender', 'pulse secure', 'softether', 'draytek', 'tailscale', 'zerotier', 'tunnel');  {noi18n}
  PRE: array[0..6] of string = ('tun', 'tap', 'wg', 'ppp', 'utun', 'ipsec', 'zt');  {noi18n}
var
  t, nm: string;
  k: Integer;
begin
  Result := I.Tunnel;
  if Result then
    Exit;
  t := LowerCase(I.Desc + ' ' + I.Name);
  nm := LowerCase(I.Name);
  for k := 0 to High(KEYS) do
    if Pos(KEYS[k], t) > 0 then
      Exit(True);
  for k := 0 to High(PRE) do
    if StartsStr(PRE[k], nm) then
      Exit(True);
end;

function LocalSubnets(Mode: Integer; InclVirtual: Boolean): TStringArray;
var
  ifs: TNetIfaceArray;
  sl: TStringList;
  i, pass: Integer;
  v: string;
begin
  Result := nil;
  if EnvUtf8('TNK_DEMO') = '1' then
    Exit(['192.168.1.0/24']);  {noi18n}
  ifs := ListIfaces;
  sl := TStringList.Create;
  try
    for pass := 0 to 1 do
    begin
      for i := 0 to High(ifs) do
      begin
        if not (InclVirtual or (pass = 1)) and IfaceIsVirtual(ifs[i]) then
          Continue;
        if (ifs[i].Ip shr 24) = 127 then
          Continue;
        if Mode = 1 then
          v := IpToStr(ifs[i].Ip and $FFFFFF00) + '/24'
        else
          v := IfaceSubnet(ifs[i]);
        if sl.IndexOf(v) < 0 then
          sl.Add(v);
      end;
      if sl.Count > 0 then
        Break;
    end;
    Result := sl.ToStringArray(0, sl.Count - 1);
  finally
    sl.Free;
  end;
end;

function SplitTargets(const Spec: string): TStringArray;
begin
  Result := StringReplace(StringReplace(StringReplace(Spec, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]),
    ';', ' ', [rfReplaceAll]).Replace(',', ' ').Split([' '], TStringSplitOptions.ExcludeEmpty);
end;

function ToSlash24(const Spec: string): string;
var
  parts: TStringArray;
  sl: TStringList;
  t, v: string;
  i, k, pre: Integer;
  ia, ib: TIPv4;
begin
  parts := SplitTargets(Spec);
  if Length(parts) = 0 then
    parts := ['@local24'];  {noi18n}
  sl := TStringList.Create;
  try
    for i := 0 to High(parts) do
    begin
      t := Trim(parts[i]);
      v := t;
      if SameText(t, '@local') then  {noi18n}
        v := '@local24'  {noi18n}
      else
      begin
        k := Pos('/', t);
        if k = 0 then
          k := Pos('-', t);
        if k > 0 then
        begin
          if StrToIp(Copy(t, 1, k - 1), ia) then
            if t[k] = '/' then
            begin
              if TryStrToInt(Copy(t, k + 1, 3), pre) and (pre >= 24) then
                v := IpToStr(ia and $FFFFFF00) + '/24';
            end
            else
            begin
              // khoảng a-b: chỉ đổi khi nằm gọn trong một /24
              if StrToIp(Copy(t, k + 1, MaxInt), ib) then
              else if TryStrToInt(Copy(t, k + 1, 3), pre) then
                ib := ia and $FFFFFF00
              else
                ib := not ia;
              if (ia and $FFFFFF00) = (ib and $FFFFFF00) then
                v := IpToStr(ia and $FFFFFF00) + '/24';
            end;
        end
        else if StrToIp(t, ia) then
          v := IpToStr(ia and $FFFFFF00) + '/24';
      end;
      if sl.IndexOf(v) < 0 then
        sl.Add(v);
    end;
    Result := String.Join(', ', sl.ToStringArray(0, sl.Count - 1));
  finally
    sl.Free;
  end;
end;

function TargetNets(const Spec: string): TTargetNets;
var
  parts: TStringArray;
  t, nm: string;
  i, j, k, pre, v: Integer;
  ia, ib, m: TIPv4;
  ok, dup: Boolean;
begin
  Result := nil;
  parts := SplitTargets(ExpandLocalTargets(Spec));
  for i := 0 to High(parts) do
  begin
    t := Trim(parts[i]);
    ok := False;
    nm := t;
    k := Pos('/', t);
    if k > 0 then
    begin
      if StrToIp(Copy(t, 1, k - 1), ia) and TryStrToInt(Copy(t, k + 1, 3), pre) and (pre >= 0) and (pre <= 32) then
      begin
        m := PrefixToMask(pre);
        ia := ia and m;
        ib := ia or not m;
        nm := IpToStr(ia) + '/' + IntToStr(pre);
        ok := True;
      end;
    end
    else if Pos('-', t) > 0 then
    begin
      k := Pos('-', t);
      if StrToIp(Copy(t, 1, k - 1), ia) then
        if StrToIp(Copy(t, k + 1, MaxInt), ib) then
          ok := ib >= ia
        else if TryStrToInt(Copy(t, k + 1, 3), v) and (v >= 0) and (v <= 255) then
        begin
          ib := (ia and $FFFFFF00) or TIPv4(v);
          ok := ib >= ia;
        end;
    end
    else if StrToIp(t, ia) then
    begin
      ib := ia;
      ok := True;
    end;
    if not ok then
      Continue;
    dup := False;
    for j := 0 to High(Result) do
      if Result[j].Name = nm then
        dup := True;
    if dup then
      Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Name := nm;
    Result[High(Result)].Lo := ia;
    Result[High(Result)].Hi := ib;
  end;
end;

function NetIndexOf(const Nets: TTargetNets; Ip: TIPv4): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Nets) do
    if (Ip >= Nets[i].Lo) and (Ip <= Nets[i].Hi) then
      Exit(i);
  Result := -1;
end;

function ExpandLocalTargets(const Spec: string): string;
var
  parts: TStringArray;
  i: Integer;
  t: string;
begin
  if Pos('@', Spec) = 0 then
    Exit(Spec);
  parts := SplitTargets(Spec);
  Result := '';
  for i := 0 to High(parts) do
  begin
    t := Trim(parts[i]);
    if SameText(t, '@local') then  {noi18n}
      t := String.Join(' ', LocalSubnets(0))
    else if SameText(t, '@local24') then  {noi18n}
      t := String.Join(' ', LocalSubnets(1));
    Result := Result + ' ' + t;
  end;
  Result := Trim(Result);
end;

{ ---------- phân giải tên ---------- }

function ResolveHost(const Host: string; out A: TIPv4): Boolean;
{$IFDEF WINDOWS}
var
  he: PHostEnt;
  wsa: TWSAData;
begin
  Result := StrToIp(Host, A);
  if Result then
    Exit;
  WSAStartup($0202, wsa);
  he := gethostbyname(PAnsiChar(AnsiString(Host)));
  if (he <> nil) and (he^.h_addrtype = AF_INET) and (he^.h_addr_list^ <> nil) then
  begin
    A := ntohl(PLongWord(he^.h_addr_list^)^);
    Result := True;
  end;
end;
{$ELSE}
var
  addrs: array[0..3] of THostAddr;
  n: Integer;
begin
  Result := StrToIp(Host, A);
  if Result then
    Exit;
  n := ResolveName(Host, addrs);
  if n > 0 then
    Result := StrToIp(HostAddrToStr(addrs[0]), A);
end;
{$ENDIF}

{ ---------- card mạng ---------- }

{$IFDEF WINDOWS}
const
  MAX_ADAPTER_NAME_LENGTH = 256;
  MAX_ADAPTER_DESCRIPTION_LENGTH = 128;
  MAX_ADAPTER_ADDRESS_LENGTH = 8;

type
  PIP_ADDR_STRING = ^IP_ADDR_STRING;
  IP_ADDR_STRING = record
    Next: PIP_ADDR_STRING;
    IpAddress: array[0..15] of AnsiChar;
    IpMask: array[0..15] of AnsiChar;
    Context: DWORD;
  end;
  PIP_ADAPTER_INFO = ^IP_ADAPTER_INFO;
  IP_ADAPTER_INFO = record
    Next: PIP_ADAPTER_INFO;
    ComboIndex: DWORD;
    AdapterName: array[0..MAX_ADAPTER_NAME_LENGTH + 3] of AnsiChar;
    Description: array[0..MAX_ADAPTER_DESCRIPTION_LENGTH + 3] of AnsiChar;
    AddressLength: UINT;
    Address: array[0..MAX_ADAPTER_ADDRESS_LENGTH - 1] of Byte;
    Index: DWORD;
    Type_: UINT;
    DhcpEnabled: UINT;
    CurrentIpAddress: PIP_ADDR_STRING;
    IpAddressList: IP_ADDR_STRING;
    GatewayList: IP_ADDR_STRING;
    DhcpServer: IP_ADDR_STRING;
    HaveWins: BOOL;
    PrimaryWinsServer: IP_ADDR_STRING;
    SecondaryWinsServer: IP_ADDR_STRING;
    LeaseObtained: Int64;
    LeaseExpires: Int64;
  end;

function GetAdaptersInfo(pAdapterInfo: PIP_ADAPTER_INFO; var pOutBufLen: ULONG): DWORD; stdcall;
  external 'iphlpapi.dll';

function ListIfaces: TNetIfaceArray;
var
  buf: array of Byte;
  len: ULONG;
  p: PIP_ADAPTER_INFO;
  a: PIP_ADDR_STRING;
  it: TNetIface;
  gw: TIPv4;
begin
  Result := nil;
  len := 16 * SizeOf(IP_ADAPTER_INFO);
  SetLength(buf, len);
  if GetAdaptersInfo(@buf[0], len) = ERROR_BUFFER_OVERFLOW then
  begin
    SetLength(buf, len);
    if GetAdaptersInfo(@buf[0], len) <> 0 then
      Exit;
  end;
  p := @buf[0];
  while p <> nil do
  begin
    if not StrToIp(string(PAnsiChar(@p^.GatewayList.IpAddress[0])), gw) then
      gw := 0;
    a := @p^.IpAddressList;
    while a <> nil do
    begin
      it := Default(TNetIface);
      it.Name := string(PAnsiChar(@p^.AdapterName[0]));
      it.Desc := string(PAnsiChar(@p^.Description[0]));
      it.Mac := MacFromBytes(@p^.Address[0], p^.AddressLength);
      it.Gateway := gw;
      it.Tunnel := (p^.Type_ = 23) or (p^.Type_ = 131);
      if StrToIp(string(PAnsiChar(@a^.IpAddress[0])), it.Ip) and (it.Ip <> 0) and
        StrToIp(string(PAnsiChar(@a^.IpMask[0])), it.Mask) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := it;
      end;
      a := a^.Next;
    end;
    p := p^.Next;
  end;
end;
{$ENDIF}

{$IFDEF UNIX}
type
  PIfAddrs = ^TIfAddrs;
  TIfAddrs = record
    ifa_next: PIfAddrs;
    ifa_name: PAnsiChar;
    ifa_flags: Cardinal;
    ifa_addr: PByte;
    ifa_netmask: PByte;
    ifa_dstaddr: PByte;
    ifa_data: Pointer;
  end;

function getifaddrs(var ifap: PIfAddrs): Integer; cdecl; external 'c';
procedure freeifaddrs(ifa: PIfAddrs); cdecl; external 'c';

const
  IFF_LOOPBACK = $8;

{ họ địa chỉ: Linux sa_family 16 bit ở đầu; macOS / BSD: sa_len (1 byte) rồi sa_family (1 byte) }
function SaFamily(P: PByte): Integer;
begin
  {$IFDEF DARWIN}
  Result := P[1];
  {$ELSE}
  Result := PWord(P)^;
  {$ENDIF}
end;

function SaIp(P: PByte): TIPv4;
begin
  Result := (TIPv4(P[4]) shl 24) or (TIPv4(P[5]) shl 16) or (TIPv4(P[6]) shl 8) or P[7];
end;

{ cổng mặc định: Linux /proc/net/route; macOS route -n get default }
function DefaultGateways(L: TStrings): Boolean;
var
  sl: TStringList;
  i: Integer;
  f: TStringArray;
  g: LongWord;
  outp: string;
begin
  Result := False;
  {$IFDEF LINUX}
  if not FileExists('/proc/net/route') then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/net/route');
    except
      Exit;
    end;
    for i := 1 to sl.Count - 1 do
    begin
      f := sl[i].Split([#9, ' '], TStringSplitOptions.ExcludeEmpty);
      if (Length(f) >= 3) and (f[1] = '00000000') and TryStrToDWord('$' + f[2], g) then
      begin
        // little-endian hex
        L.Values[f[0]] := IpToStr(((g and $FF) shl 24) or (((g shr 8) and $FF) shl 16) or (((g shr 16) and $FF) shl 8) or (g shr 24));
        Result := True;
      end;
    end;
  finally
    sl.Free;
  end;
  {$ELSE}
  if RunCapture('/sbin/route', ['-n', 'get', 'default'], outp, 3000) = 0 then
  begin
    sl := TStringList.Create;
    try
      sl.Text := outp;
      for i := 0 to sl.Count - 1 do
        if Pos('gateway:', Trim(sl[i])) = 1 then
          L.Values['*'] := Trim(Copy(Trim(sl[i]), 9, MaxInt))
        else if Pos('interface:', Trim(sl[i])) = 1 then
          L.Values['if'] := Trim(Copy(Trim(sl[i]), 11, MaxInt));
      Result := L.Values['*'] <> '';
      if Result and (L.Values['if'] <> '') then
        L.Values[L.Values['if']] := L.Values['*'];
    finally
      sl.Free;
    end;
  end;
  {$ENDIF}
end;

function ListIfaces: TNetIfaceArray;
var
  ifa, p: PIfAddrs;
  macs, gws: TStringList;
  it: TNetIface;
  nm: string;
  fam: Integer;
begin
  Result := nil;
  ifa := nil;
  if getifaddrs(ifa) <> 0 then
    Exit;
  macs := TStringList.Create;
  gws := TStringList.Create;
  try
    DefaultGateways(gws);
    // lượt 1: MAC (Linux AF_PACKET = 17, sockaddr_ll: độ dài ở byte 11, địa chỉ từ byte 12;
    //          macOS AF_LINK = 18, sockaddr_dl: sdl_nlen byte 5, sdl_alen byte 6, dữ liệu từ byte 8 + nlen)
    p := ifa;
    while p <> nil do
    begin
      if p^.ifa_addr <> nil then
      begin
        fam := SaFamily(p^.ifa_addr);
        {$IFDEF DARWIN}
        if fam = 18 then
          macs.Values[string(p^.ifa_name)] := MacFromBytes(p^.ifa_addr + 8 + p^.ifa_addr[5], p^.ifa_addr[6]);
        {$ELSE}
        if fam = 17 then
          macs.Values[string(p^.ifa_name)] := MacFromBytes(p^.ifa_addr + 12, p^.ifa_addr[11]);
        {$ENDIF}
      end;
      p := p^.ifa_next;
    end;
    // lượt 2: IPv4
    p := ifa;
    while p <> nil do
    begin
      if (p^.ifa_addr <> nil) and (SaFamily(p^.ifa_addr) = 2) and (p^.ifa_flags and IFF_LOOPBACK = 0) then
      begin
        nm := string(p^.ifa_name);
        it := Default(TNetIface);
        it.Name := nm;
        it.Ip := SaIp(p^.ifa_addr);
        if p^.ifa_netmask <> nil then
          it.Mask := SaIp(p^.ifa_netmask)
        else
          it.Mask := PrefixToMask(24);
        it.Mac := macs.Values[nm];
        if gws.Values[nm] <> '' then
          StrToIp(gws.Values[nm], it.Gateway);
        if it.Ip <> 0 then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := it;
        end;
      end;
      p := p^.ifa_next;
    end;
  finally
    macs.Free;
    gws.Free;
    freeifaddrs(ifa);
  end;
end;
{$ENDIF}

end.
