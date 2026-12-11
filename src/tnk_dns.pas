{ tNetKit – DNS client tự viết (RFC 1035): hỏi qua UDP, gói bị cắt (bit TC) thì hỏi lại qua TCP; giải nén tên (con trỏ)
  có chống vòng lặp; đổi dữ liệu bản ghi ra chữ dễ đọc. Dùng chung khối dựng / phân tích gói cho mDNS (tnk_discover).
  Kèm bảng chữ có cột (TableAdd / TableEmit) cho các công cụ in kết quả theo dòng. Không phụ thuộc LCL. }
unit tnk_dns;

{$mode objfpc}{$H+}
{$PACKRECORDS C}

interface

uses
  Classes, SysUtils, tnk_types, tnk_net;

const
  DNS_A = 1;
  DNS_NS = 2;
  DNS_CNAME = 5;
  DNS_SOA = 6;
  DNS_PTR = 12;
  DNS_HINFO = 13;
  DNS_MX = 15;
  DNS_TXT = 16;
  DNS_AAAA = 28;
  DNS_SRV = 33;
  DNS_DNAME = 39;
  DNS_ANY = 255;
  DNS_CAA = 257;

type
  TDnsRecord = record
    Name: string;
    RType: Word;
    Ttl: LongWord;
    Data: string;
    Sect: Byte;        // 0 = phần trả lời · 1 = thẩm quyền · 2 = bổ sung
  end;
  TDnsRecords = array of TDnsRecord;

  { bảng chữ: hàng 0 là tiêu đề }
  TTextTable = array of TStringArray;

{ máy chủ DNS của hệ thống (chỉ IPv4) – Windows: GetNetworkParams; Unix: /etc/resolv.conf
  (chỉ có 127.0.0.53 của systemd-resolved thì đọc /run/systemd/resolve/resolv.conf) }
function SystemDnsServers: TStringArray;
{ hỏi một câu; Server = IPv4 hoặc tên máy. True = có trả lời hợp lệ (kể cả NXDOMAIN – khi đó Err ghi lý do, Recs rỗng).
  Recs = các bản ghi phần trả lời. }
function DnsQuery(const Name: string; QType: Word; const Server: string; TimeoutMs: Integer;
  out Recs: TDnsRecords; out Err: string; Port: Word = 53): Boolean;
{ 'A', 'mx', 'TYPE65', '65' → mã loại; 0 nếu không biết }
function DnsTypeOf(const S: string): Word;
function DnsTypeName(T: Word): string;
{ tra cứu & in bảng: TypeSpec '' / 'ALL' = A, AAAA, CNAME, MX, NS, TXT, SOA, CAA (hoặc danh sách "A,MX");
  Name là IP → PTR. Server '' = máy chủ của hệ thống; có thể ghi "ip:cổng". }
procedure RunDnsLookup(const Name, TypeSpec, Server: string; Emit: TEmitProc);

{ ---- khối dựng gói (dùng chung với mDNS, kiểm thử) ---- }
function DnsEncodeName(const Name: string; out Enc: RawByteString): Boolean;
{ gói hỏi nhiều câu (Names[i] / Types[i]); Rd = nhờ máy chủ hỏi đệ quy; '' nếu tên không hợp lệ }
function DnsBuildQuery(Id: Word; const Names: array of string; const Types: array of Word; Rd: Boolean): RawByteString;
{ phân tích gói trả lời: mọi bản ghi của 3 phần; TxtSep = chuỗi chèn giữa các đoạn TXT ('' = nối liền) }
function DnsParse(const Pkt: RawByteString; out Id, Flags: Word; out Recs: TDnsRecords; out Err: string;
  const TxtSep: string = ''): Boolean;
{ 4.3.2.1.in-addr.arpa }
function DnsReverseName(Ip: TIPv4): string;
{ IPv6 rút gọn (RFC 5952) từ 16 byte }
function Ip6ToStr(P: PByte): string;
function DnsRcodeText(R: Integer): string;

{ ---- bảng chữ có cột ---- }
{ số ký tự hiển thị của chuỗi UTF-8 }
function TextWidth(const S: string): Integer;
function PadText(const S: string; W: Integer): string;
procedure TableAdd(var T: TTextTable; const Cells: array of string);
{ in bảng: cột canh theo chữ dài nhất, dòng gạch dưới tiêu đề, cột cuối không đệm }
procedure TableEmit(const T: TTextTable; Emit: TEmitProc; const Indent: string = '  ');

implementation

uses
  StrUtils, Math, tnk_sock, tnk_i18n
  {$IFDEF WINDOWS}, Windows{$ENDIF};

var
  RandInited: Boolean = False;

function NewId: Word;
begin
  if not RandInited then
  begin
    Randomize;
    RandInited := True;
  end;
  Result := Word(Random($FFFF) + 1);
end;

{ ---------- bảng chữ ---------- }

function TextWidth(const S: string): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 1 to Length(S) do
    if (Ord(S[i]) and $C0) <> $80 then
      Inc(Result);
end;

function PadText(const S: string; W: Integer): string;
var
  n: Integer;
begin
  n := TextWidth(S);
  if n >= W then
    Result := S
  else
    Result := S + StringOfChar(' ', W - n);
end;

procedure TableAdd(var T: TTextTable; const Cells: array of string);
var
  i: Integer;
begin
  SetLength(T, Length(T) + 1);
  SetLength(T[High(T)], Length(Cells));
  for i := 0 to High(Cells) do
    T[High(T)][i] := Cells[i];
end;

procedure TableEmit(const T: TTextTable; Emit: TEmitProc; const Indent: string);
var
  w: array of Integer;
  r, c, n: Integer;
  line, dash: string;
begin
  if (Length(T) = 0) or not Assigned(Emit) then
    Exit;
  n := 0;
  for r := 0 to High(T) do
    if Length(T[r]) > n then
      n := Length(T[r]);
  SetLength(w, n);
  for r := 0 to High(T) do
    for c := 0 to High(T[r]) do
      if TextWidth(T[r][c]) > w[c] then
        w[c] := TextWidth(T[r][c]);
  for r := 0 to High(T) do
  begin
    line := '';
    for c := 0 to High(T[r]) do
      if c < High(T[r]) then
        line := line + PadText(T[r][c], w[c]) + '  '
      else
        line := line + T[r][c];
    Emit(Indent + TrimRight(line));
    if r = 0 then
    begin
      dash := '';
      for c := 0 to n - 1 do
        if c < n - 1 then
          dash := dash + StringOfChar('-', w[c]) + '  '
        else
          dash := dash + StringOfChar('-', Min(Max(w[c], 4), 40));
      Emit(Indent + dash);
    end;
  end;
end;

{ ---------- loại bản ghi ---------- }

type
  TTypeName = record
    T: Word;
    N: string;
  end;

const
  TYPES: array[0..22] of TTypeName = (
    (T: 1; N: 'A'), (T: 2; N: 'NS'), (T: 5; N: 'CNAME'), (T: 6; N: 'SOA'), (T: 12; N: 'PTR'),
    (T: 13; N: 'HINFO'), (T: 15; N: 'MX'), (T: 16; N: 'TXT'), (T: 28; N: 'AAAA'), (T: 29; N: 'LOC'),
    (T: 33; N: 'SRV'), (T: 35; N: 'NAPTR'), (T: 39; N: 'DNAME'), (T: 41; N: 'OPT'), (T: 43; N: 'DS'),
    (T: 46; N: 'RRSIG'), (T: 47; N: 'NSEC'), (T: 48; N: 'DNSKEY'), (T: 52; N: 'TLSA'), (T: 64; N: 'SVCB'),
    (T: 65; N: 'HTTPS'), (T: 255; N: 'ANY'), (T: 257; N: 'CAA'));

function DnsTypeOf(const S: string): Word;
var
  u: string;
  i, v: Integer;
begin
  Result := 0;
  u := UpperCase(Trim(S));
  for i := 0 to High(TYPES) do
    if TYPES[i].N = u then
      Exit(TYPES[i].T);
  if StartsStr('TYPE', u) then
    Delete(u, 1, 4);
  if TryStrToInt(u, v) and (v > 0) and (v <= $FFFF) then
    Result := v;
end;

function DnsTypeName(T: Word): string;
var
  i: Integer;
begin
  for i := 0 to High(TYPES) do
    if TYPES[i].T = T then
      Exit(TYPES[i].N);
  Result := 'TYPE' + IntToStr(T);
end;

function DnsRcodeText(R: Integer): string;
begin
  case R of
    0: Result := 'NOERROR';
    1: Result := 'FORMERR – ' + _('máy chủ không hiểu câu hỏi');
    2: Result := 'SERVFAIL – ' + _('máy chủ DNS lỗi hoặc không tra được');
    3: Result := 'NXDOMAIN – ' + _('tên miền không tồn tại');
    4: Result := 'NOTIMP – ' + _('máy chủ không hỗ trợ loại câu hỏi này');
    5: Result := 'REFUSED – ' + _('máy chủ từ chối trả lời');
  else
    Result := 'RCODE ' + IntToStr(R);
  end;
end;

{ ---------- dựng gói ---------- }

function DnsEncodeName(const Name: string; out Enc: RawByteString): Boolean;
var
  nm, lab: string;
  i: Integer;
begin
  Result := False;
  Enc := '';
  nm := Trim(Name);
  if (nm <> '.') and EndsStr('.', nm) then
    SetLength(nm, Length(nm) - 1);
  if (nm = '') or (nm = '.') then
  begin
    Enc := #0;
    Exit(True);
  end;
  lab := '';
  i := 1;
  while i <= Length(nm) + 1 do
  begin
    if (i > Length(nm)) or (nm[i] = '.') then
    begin
      if (lab = '') or (Length(lab) > 63) then
        Exit;
      Enc := Enc + AnsiChar(Length(lab)) + lab;
      lab := '';
    end
    else if (nm[i] = '\') and (i < Length(nm)) then
    begin
      Inc(i);              // "\." = dấu chấm nằm trong nhãn (tên dịch vụ mDNS)
      lab := lab + nm[i];
    end
    else
      lab := lab + nm[i];
    Inc(i);
  end;
  Enc := Enc + #0;
  Result := Length(Enc) <= 255;
end;

function W16(V: Word): RawByteString;
begin
  Result := AnsiChar(V shr 8) + AnsiChar(V and $FF);
end;

function DnsBuildQuery(Id: Word; const Names: array of string; const Types: array of Word; Rd: Boolean): RawByteString;
var
  i: Integer;
  e: RawByteString;
begin
  Result := '';
  if (Length(Names) = 0) or (Length(Names) <> Length(Types)) then
    Exit;
  Result := W16(Id) + W16(IfThen(Rd, $0100, 0)) + W16(Length(Names)) + W16(0) + W16(0) + W16(0);
  for i := 0 to High(Names) do
  begin
    if not DnsEncodeName(Names[i], e) then
      Exit('');
    Result := Result + e + W16(Types[i]) + W16(1 {IN});
  end;
end;

function DnsReverseName(Ip: TIPv4): string;
begin
  Result := Format('%d.%d.%d.%d.in-addr.arpa', [Ip and $FF, (Ip shr 8) and $FF, (Ip shr 16) and $FF, Ip shr 24]);
end;

function Ip6ToStr(P: PByte): string;
var
  g: array[0..7] of Word;
  i, bs, bl, cs, cl: Integer;
begin
  for i := 0 to 7 do
    g[i] := (P[i * 2] shl 8) or P[i * 2 + 1];
  // dãy số 0 dài nhất (≥ 2 nhóm) → "::"
  bs := -1;
  bl := 0;
  cs := -1;
  cl := 0;
  for i := 0 to 7 do
    if g[i] = 0 then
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
  while i < 8 do
  begin
    if i = bs then
    begin
      Result := Result + '::';
      Inc(i, bl);
      Continue;
    end;
    if (Result <> '') and not EndsStr(':', Result) then
      Result := Result + ':';
    Result := Result + LowerCase(IntToHex(g[i], 1));
    Inc(i);
  end;
end;

{ ---------- phân tích gói ---------- }

{ đọc tên tại Off (0-based), giải nén con trỏ; Off chuyển tới sau tên (tại chỗ gốc, không theo con trỏ) }
function ReadName(P: PByte; Len: Integer; var Off: Integer; out Name: string): Boolean;
var
  pos, total, hops, n, i, ptr: Integer;
  jumped: Boolean;
  b: Byte;
  lab: string;
begin
  Result := False;
  Name := '';
  pos := Off;
  total := 0;
  hops := 0;
  jumped := False;
  while True do
  begin
    if pos >= Len then
      Exit;
    b := P[pos];
    case b and $C0 of
      0:
        begin
          if b = 0 then
          begin
            if not jumped then
              Off := pos + 1;
            Break;
          end;
          n := b;
          if pos + 1 + n > Len then
            Exit;
          Inc(total, n + 1);
          if total > 255 then
            Exit;
          lab := '';
          for i := 1 to n do
          begin
            if (P[pos + i] = Ord('.')) or (P[pos + i] = Ord('\')) then
              lab := lab + '\';
            lab := lab + AnsiChar(P[pos + i]);
          end;
          if Name <> '' then
            Name := Name + '.';
          Name := Name + lab;
          Inc(pos, 1 + n);
        end;
      $C0:
        begin
          if pos + 1 >= Len then
            Exit;
          ptr := ((b and $3F) shl 8) or P[pos + 1];
          if not jumped then
            Off := pos + 2;
          jumped := True;
          Inc(hops);
          // con trỏ chỉ được trỏ lùi; tổng độ dài ≤ 255 + giới hạn số lần nhảy → không lặp vô tận
          if (ptr >= pos) or (hops > 128) then
            Exit;
          pos := ptr;
        end;
    else
      Exit;   // nhãn mở rộng (0x40 / 0x80) – không dùng
    end;
  end;
  if Name = '' then
    Name := '.';
  Result := True;
end;

function GetW(P: PByte; Off: Integer): Word; inline;
begin
  Result := (P[Off] shl 8) or P[Off + 1];
end;

function GetL(P: PByte; Off: Integer): LongWord; inline;
begin
  Result := (LongWord(P[Off]) shl 24) or (LongWord(P[Off + 1]) shl 16) or (LongWord(P[Off + 2]) shl 8) or P[Off + 3];
end;

{ chuỗi có độ dài 1 byte (TXT, CAA, HINFO) – thay ký tự điều khiển bằng '.' }
function CharStr(P: PByte; Off, Cnt: Integer): string;
var
  i: Integer;
begin
  SetLength(Result, Cnt);
  for i := 0 to Cnt - 1 do
    if P[Off + i] < 32 then
      Result[i + 1] := '.'
    else
      Result[i + 1] := AnsiChar(P[Off + i]);
end;

function RData(P: PByte; Len, Off, RLen: Integer; T: Word; const TxtSep: string; out Data: string): Boolean;
var
  o, e, n, i: Integer;
  nm, nm2: string;
begin
  Result := False;
  Data := '';
  e := Off + RLen;
  case T of
    DNS_A:
      begin
        if RLen <> 4 then
          Exit;
        Data := Format('%d.%d.%d.%d', [P[Off], P[Off + 1], P[Off + 2], P[Off + 3]]);
      end;
    DNS_AAAA:
      begin
        if RLen <> 16 then
          Exit;
        Data := Ip6ToStr(@P[Off]);
      end;
    DNS_NS, DNS_CNAME, DNS_PTR, DNS_DNAME:
      begin
        o := Off;
        if not ReadName(P, Len, o, Data) then
          Exit;
      end;
    DNS_MX:
      begin
        if RLen < 3 then
          Exit;
        o := Off + 2;
        if not ReadName(P, Len, o, nm) then
          Exit;
        Data := IntToStr(GetW(P, Off)) + ' ' + nm;
      end;
    DNS_TXT:
      begin
        o := Off;
        while o < e do
        begin
          n := P[o];
          if o + 1 + n > e then
            Exit;
          if (o > Off) then
            Data := Data + TxtSep;
          Data := Data + CharStr(P, o + 1, n);
          Inc(o, 1 + n);
        end;
      end;
    DNS_HINFO:
      begin
        o := Off;
        while o < e do
        begin
          n := P[o];
          if o + 1 + n > e then
            Exit;
          if Data <> '' then
            Data := Data + ' ';
          Data := Data + '"' + CharStr(P, o + 1, n) + '"';
          Inc(o, 1 + n);
        end;
      end;
    DNS_SOA:
      begin
        o := Off;
        if not ReadName(P, Len, o, nm) or not ReadName(P, Len, o, nm2) or (o + 20 > e) then
          Exit;
        Data := Format('%s %s %u %u %u %u %u', [nm, nm2, GetL(P, o), GetL(P, o + 4), GetL(P, o + 8),
          GetL(P, o + 12), GetL(P, o + 16)]);
      end;
    DNS_SRV:
      begin
        if RLen < 7 then
          Exit;
        o := Off + 6;
        if not ReadName(P, Len, o, nm) then
          Exit;
        Data := Format('%d %d %d %s', [GetW(P, Off), GetW(P, Off + 2), GetW(P, Off + 4), nm]);
      end;
    DNS_CAA:
      begin
        if RLen < 2 then
          Exit;
        n := P[Off + 1];
        if Off + 2 + n > e then
          Exit;
        Data := Format('%d %s "%s"', [P[Off], CharStr(P, Off + 2, n), CharStr(P, Off + 2 + n, e - Off - 2 - n)]);
      end;
  else
    // loại chưa hỗ trợ: dạng RFC 3597 "\# độ dài hex" (tối đa 64 byte)
    Data := '\# ' + IntToStr(RLen);
    if RLen > 0 then
      Data := Data + ' ';
    for i := 0 to Min(RLen, 64) - 1 do
      Data := Data + LowerCase(IntToHex(P[Off + i], 2));
    if RLen > 64 then
      Data := Data + '…';
  end;
  Result := True;
end;

function DnsParse(const Pkt: RawByteString; out Id, Flags: Word; out Recs: TDnsRecords; out Err: string;
  const TxtSep: string): Boolean;
var
  p: PByte;
  len, off, i, k, total, rlen: Integer;
  cnt: array[0..3] of Word;
  nm: string;
  r: TDnsRecord;
begin
  Result := False;
  Recs := nil;
  Err := '';
  Id := 0;
  Flags := 0;
  len := Length(Pkt);
  if len < 12 then
  begin
    Err := _('Gói trả lời quá ngắn');
    Exit;
  end;
  p := PByte(@Pkt[1]);
  Id := GetW(p, 0);
  Flags := GetW(p, 2);
  for i := 0 to 3 do
    cnt[i] := GetW(p, 4 + i * 2);
  off := 12;
  for i := 1 to cnt[0] do
  begin
    if not ReadName(p, len, off, nm) or (off + 4 > len) then
    begin
      Err := _('Gói trả lời hỏng (phần câu hỏi)');
      Exit;
    end;
    Inc(off, 4);
  end;
  total := cnt[1] + cnt[2] + cnt[3];
  SetLength(Recs, 0);
  for k := 0 to total - 1 do
  begin
    r := Default(TDnsRecord);
    if k < cnt[1] then
      r.Sect := 0
    else if k < cnt[1] + cnt[2] then
      r.Sect := 1
    else
      r.Sect := 2;
    if not ReadName(p, len, off, r.Name) or (off + 10 > len) then
    begin
      Err := _('Gói trả lời hỏng (tên bản ghi)');
      Break;
    end;
    r.RType := GetW(p, off);
    r.Ttl := GetL(p, off + 4);
    rlen := GetW(p, off + 8);
    Inc(off, 10);
    if off + rlen > len then
    begin
      Err := _('Gói trả lời hỏng (dữ liệu bản ghi bị cắt)');
      Break;
    end;
    if r.RType <> 41 {OPT} then
    begin
      if RData(p, len, off, rlen, r.RType, TxtSep, r.Data) then
      begin
        SetLength(Recs, Length(Recs) + 1);
        Recs[High(Recs)] := r;
      end;
    end;
    Inc(off, rlen);
  end;
  // hỏng ở giữa vẫn giữ các bản ghi đọc được (gói bị cắt) – chỉ báo lỗi khi không đọc được gì
  Result := (Err = '') or (Length(Recs) > 0);
end;

{ ---------- máy chủ của hệ thống ---------- }

{$IFDEF WINDOWS}
type
  PIP_ADDR_STRING = ^IP_ADDR_STRING;
  IP_ADDR_STRING = record
    Next: PIP_ADDR_STRING;
    IpAddress: array[0..15] of AnsiChar;
    IpMask: array[0..15] of AnsiChar;
    Context: DWORD;
  end;
  FIXED_INFO = record
    HostName: array[0..131] of AnsiChar;
    DomainName: array[0..131] of AnsiChar;
    CurrentDnsServer: PIP_ADDR_STRING;
    DnsServerList: IP_ADDR_STRING;
    NodeType: UINT;
    ScopeId: array[0..259] of AnsiChar;
    EnableRouting, EnableProxy, EnableDns: UINT;
  end;
  PFIXED_INFO = ^FIXED_INFO;

function GetNetworkParams(pFixedInfo: Pointer; var pOutBufLen: ULONG): DWORD; stdcall; external 'iphlpapi.dll';
{$ENDIF}

procedure AddServer(var L: TStringArray; const Ip: string);
var
  i: Integer;
  a: TIPv4;
begin
  if not StrToIp(Trim(Ip), a) or (a = 0) then
    Exit;   // bỏ IPv6 / chữ lạ
  for i := 0 to High(L) do
    if L[i] = IpToStr(a) then
      Exit;
  SetLength(L, Length(L) + 1);
  L[High(L)] := IpToStr(a);
end;

{$IFDEF UNIX}
procedure ReadResolv(const FN: string; var L: TStringArray);
var
  sl: TStringList;
  i: Integer;
  f: TStringArray;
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
    for i := 0 to sl.Count - 1 do
    begin
      f := Trim(sl[i]).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if (Length(f) >= 2) and (f[0] = 'nameserver') then
        AddServer(L, f[1]);
    end;
  finally
    sl.Free;
  end;
end;
{$ENDIF}

function SystemDnsServers: TStringArray;
{$IFDEF WINDOWS}
var
  buf: array of Byte;
  len: ULONG;
  fi: PFIXED_INFO;
  a: PIP_ADDR_STRING;
  r: DWORD;
begin
  Result := nil;
  len := 0;
  r := GetNetworkParams(nil, len);
  if (r <> ERROR_BUFFER_OVERFLOW) and (r <> NO_ERROR) then
    Exit;
  if len < SizeOf(FIXED_INFO) then
    len := SizeOf(FIXED_INFO);
  SetLength(buf, len);
  if GetNetworkParams(@buf[0], len) <> NO_ERROR then
    Exit;
  fi := PFIXED_INFO(@buf[0]);
  a := @fi^.DnsServerList;
  while a <> nil do
  begin
    AddServer(Result, string(PAnsiChar(@a^.IpAddress[0])));
    a := a^.Next;
  end;
end;
{$ELSE}
begin
  Result := nil;
  ReadResolv('/etc/resolv.conf', Result);
  // systemd-resolved: 127.0.0.53 là máy chủ trung gian – lấy máy chủ thật nếu đọc được
  if (Length(Result) = 1) and (Result[0] = '127.0.0.53') then
  begin
    Result := nil;
    ReadResolv('/run/systemd/resolve/resolv.conf', Result);
    if Length(Result) = 0 then
      AddServer(Result, '127.0.0.53');
  end;
end;
{$ENDIF}

{ ---------- hỏi ---------- }

function ResolveServer(const Server: string; out Ip: TIPv4): Boolean;
begin
  Result := StrToIp(Trim(Server), Ip) or ResolveHost(Trim(Server), Ip);
end;

function TcpExchange(Ip: TIPv4; Port: Word; const Q: RawByteString; TimeoutMs: Integer; out Reply: RawByteString): Boolean;
var
  sk: TSock;
  t0: QWord;
  hd: RawByteString;
  n: Integer;
begin
  Result := False;
  Reply := '';
  t0 := GetTickCount64;
  sk := SockConnect(Ip, Port, TimeoutMs);
  if sk = BAD_SOCK then
    Exit;
  try
    if not SockSendAll(sk, W16(Length(Q)) + Q) then
      Exit;
    if not SockRecvExact(sk, 2, Max(100, TimeoutMs - Integer(GetTickCount64 - t0)), hd) then
      Exit;
    n := (Ord(hd[1]) shl 8) or Ord(hd[2]);
    Result := (n >= 12) and SockRecvExact(sk, n, Max(100, TimeoutMs - Integer(GetTickCount64 - t0)), Reply);
  finally
    SockClose(sk);
  end;
end;

function DnsQuery(const Name: string; QType: Word; const Server: string; TimeoutMs: Integer;
  out Recs: TDnsRecords; out Err: string; Port: Word): Boolean;
var
  ip, fip: TIPv4;
  fport, id, rid, fl: Word;
  q, r: RawByteString;
  sk: TSock;
  t0: QWord;
  left, el, i, n: Integer;
  all: TDnsRecords;
  got: Boolean;
begin
  Result := False;
  Recs := nil;
  Err := '';
  SockInit;
  if not ResolveServer(Server, ip) then
  begin
    Err := Format(_('Máy chủ DNS không hợp lệ: %s'), [Server]);
    Exit;
  end;
  id := NewId;
  q := DnsBuildQuery(id, [Name], [QType], True);
  if q = '' then
  begin
    Err := Format(_('Tên miền không hợp lệ: %s'), [Name]);
    Exit;
  end;
  t0 := GetTickCount64;
  got := False;
  r := '';
  sk := UdpOpen;
  if sk = BAD_SOCK then
  begin
    Err := _('Không mở được socket UDP');
    Exit;
  end;
  try
    // gửi lại một lần ở nửa thời gian chờ (gói UDP có thể mất)
    if not UdpSendTo(sk, ip, Port, q) then
    begin
      Err := _('Không gửi được câu hỏi DNS');
      Exit;
    end;
    i := 0;
    repeat
      el := Integer(GetTickCount64 - t0);
      left := TimeoutMs - el;
      if left <= 0 then
        Break;
      if (i = 0) and (el >= TimeoutMs div 2) then
      begin
        UdpSendTo(sk, ip, Port, q);
        i := 1;
      end;
      if i = 0 then
        left := Max(1, TimeoutMs div 2 - el);
      r := UdpRecvFrom(sk, Max(1, left), fip, fport);
      if r = '' then
      begin
        Sleep(5);   // Windows báo lỗi ngay (cổng đích đóng) – tránh vòng lặp bận
        Continue;
      end;
      if (fip <> ip) or (fport <> Port) or (Length(r) < 12) then
        Continue;
      rid := (Ord(r[1]) shl 8) or Ord(r[2]);
      if (rid = id) and (Ord(r[3]) and $80 <> 0) then
        got := True;
    until got;
  finally
    SockClose(sk);
  end;
  if not got then
  begin
    Err := Format(_('Hết thời gian chờ (%d ms) – máy chủ %s không trả lời'), [TimeoutMs, IpToStr(ip)]);
    Exit;
  end;
  // bit TC: gói bị cắt → hỏi lại qua TCP
  if Ord(r[3]) and $02 <> 0 then
  begin
    left := Max(1000, TimeoutMs - Integer(GetTickCount64 - t0));
    if not TcpExchange(ip, Port, q, left, r) then
    begin
      Err := _('Gói trả lời bị cắt và không hỏi lại được qua TCP');
      Exit;
    end;
  end;
  if not DnsParse(r, rid, fl, all, Err) then
    Exit;
  if rid <> id then
  begin
    Err := _('Mã câu trả lời không khớp');
    Exit;
  end;
  n := fl and $0F;
  if (n <> 0) and (n <> 3) then
  begin
    Err := DnsRcodeText(n);
    Exit;
  end;
  if n = 3 then
    Err := DnsRcodeText(n)
  else
    Err := '';
  for i := 0 to High(all) do
    if all[i].Sect = 0 then
    begin
      SetLength(Recs, Length(Recs) + 1);
      Recs[High(Recs)] := all[i];
    end;
  Result := True;
end;

{ ---------- tra cứu & in bảng ---------- }

procedure RunDnsLookup(const Name, TypeSpec, Server: string; Emit: TEmitProc);
const
  ALL_TYPES: array[0..7] of Word = (DNS_A, DNS_AAAA, DNS_CNAME, DNS_MX, DNS_NS, DNS_TXT, DNS_SOA, DNS_CAA);
var
  nm, qname, srv, ts, key, sysNote: string;
  servers, parts: TStringArray;
  types: array of Word;
  ip: TIPv4;
  port: Word;
  i, j, k, si, ms, cnt, okCnt, sumMs, minMs, maxMs, v: Integer;
  recs: TDnsRecords;
  err: string;
  ok: Boolean;
  t0: QWord;
  tbl: TTextTable;
  seen, notes: TStringList;
begin
  if not Assigned(Emit) then
    Exit;
  nm := Trim(Name);
  if (nm <> '.') and EndsStr('.', nm) then
    SetLength(nm, Length(nm) - 1);
  if nm = '' then
  begin
    Emit(_('Chưa nhập tên miền cần tra.'));
    Exit;
  end;
  // loại bản ghi
  types := nil;
  if StrToIp(nm, ip) then
  begin
    qname := DnsReverseName(ip);
    SetLength(types, 1);
    types[0] := DNS_PTR;
  end
  else
  begin
    qname := nm;
    ts := UpperCase(Trim(TypeSpec));
    if (ts = '') or (ts = 'ALL') then
    begin
      SetLength(types, Length(ALL_TYPES));
      for i := 0 to High(ALL_TYPES) do
        types[i] := ALL_TYPES[i];
    end
    else
    begin
      parts := ts.Split([',', ';', ' ', '+'], TStringSplitOptions.ExcludeEmpty);
      for i := 0 to High(parts) do
      begin
        k := DnsTypeOf(parts[i]);
        if k = 0 then
        begin
          Emit(Format(_('Loại bản ghi không hợp lệ: %s'), [parts[i]]));
          Exit;
        end;
        SetLength(types, Length(types) + 1);
        types[High(types)] := k;
      end;
    end;
  end;
  // máy chủ
  port := 53;
  sysNote := '';
  if Trim(Server) <> '' then
  begin
    srv := Trim(Server);
    k := RPos(':', srv);
    if (k > 0) and (Pos(':', srv) = k) then
    begin
      if not TryStrToInt(Copy(srv, k + 1, 5), v) or (v < 1) or (v > 65535) then
      begin
        Emit(Format(_('Cổng không hợp lệ: %s'), [srv]));
        Exit;
      end;
      port := v;
      srv := Copy(srv, 1, k - 1);
    end;
    SetLength(servers, 1);
    servers[0] := srv;
  end
  else
  begin
    servers := SystemDnsServers;
    sysNote := ' ' + _('(của hệ thống)');
    if Length(servers) = 0 then
    begin
      Emit(_('Không tìm thấy máy chủ DNS của hệ thống – hãy nhập máy chủ (VD 1.1.1.1).'));
      Exit;
    end;
  end;
  si := 0;
  if StrToIp(nm, ip) then
    Emit(Format(_('Tra DNS ngược: %s → %s'), [nm, qname]))
  else
    Emit(Format(_('Tra DNS: %s'), [nm]));
  Emit(Format(_('Máy chủ: %s%s'), [servers[si] + IfThen(port <> 53, ':' + IntToStr(port), ''), sysNote]));
  tbl := nil;
  TableAdd(tbl, [_('Tên'), _('Loại'), 'TTL', _('Dữ liệu')]);
  seen := TStringList.Create;
  notes := TStringList.Create;
  try
    cnt := 0;
    okCnt := 0;
    sumMs := 0;
    minMs := MaxInt;
    maxMs := 0;
    for i := 0 to High(types) do
    begin
      repeat
        t0 := GetTickCount64;
        ok := DnsQuery(qname, types[i], servers[si], 3000, recs, err, port);
        ms := Integer(GetTickCount64 - t0);
        // máy chủ hệ thống không trả lời → chuyển sang máy chủ kế tiếp
        if ok or (si >= High(servers)) or (Trim(Server) <> '') then
          Break;
        Inc(si);
        Emit(Format(_('Máy chủ không trả lời – thử %s'), [servers[si]]));
      until False;
      if ok then
      begin
        Inc(okCnt);
        Inc(sumMs, ms);
        if ms < minMs then
          minMs := ms;
        if ms > maxMs then
          maxMs := ms;
      end;
      if err <> '' then
      begin
        key := DnsTypeName(types[i]) + ': ' + err;
        if notes.IndexOf(key) < 0 then
          notes.Add(key);
        if ok and StartsStr('NXDOMAIN', err) then
          Break;   // tên không tồn tại – các loại khác cũng vậy
      end;
      for j := 0 to High(recs) do
      begin
        key := LowerCase(recs[j].Name) + '|' + IntToStr(recs[j].RType) + '|' + recs[j].Data;
        if seen.IndexOf(key) >= 0 then
          Continue;
        seen.Add(key);
        TableAdd(tbl, [recs[j].Name, DnsTypeName(recs[j].RType), IntToStr(recs[j].Ttl), recs[j].Data]);
        Inc(cnt);
      end;
    end;
    Emit('');
    if cnt > 0 then
      TableEmit(tbl, Emit)
    else
      Emit('  ' + _('Không có bản ghi nào.'));
    for i := 0 to notes.Count - 1 do
      Emit('  ! ' + notes[i]);
    Emit('');
    if okCnt = 0 then
      Emit(Format(_('Không nhận được trả lời nào (%d truy vấn).'), [Length(types)]))
    else if okCnt = 1 then
      Emit(Format(_('%d bản ghi · thời gian trả lời %d ms'), [cnt, sumMs]))
    else
      Emit(Format(_('%d bản ghi · %d truy vấn · trả lời trung bình %d ms (nhanh nhất %d, chậm nhất %d)'),
        [cnt, okCnt, sumMs div okCnt, minMs, maxMs]));
  finally
    seen.Free;
    notes.Free;
  end;
end;

end.
