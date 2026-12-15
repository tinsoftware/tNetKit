{ tNetKit – SNMP v2c đọc bảng (walk) bằng GetBulkRequest (RFC 3416), CHỈ ĐỌC: dùng community người dùng nhập,
  không đoán, không gửi SetRequest. Dùng cho Switch & cổng (BRIDGE-MIB, Q-BRIDGE-MIB, IF-MIB, LLDP-MIB).
  Mỗi lần hỏi có giới hạn thời gian, gửi lại 1 lần; tổng số dòng có giới hạn. Không phụ thuộc LCL. }
unit tnk_snmpwalk;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net;

type
  TSnmpVar = record
    Oid: string;          // "1.3.6.1.2.1.2.2.1.2.1"
    Tag: Byte;            // $02 INTEGER · $04 OCTET STRING · $06 OID · $40 IpAddress · $41 Counter32 · $42 Gauge32 · $43 TimeTicks · $46 Counter64
    Int: Int64;           // giá trị số
    Raw: RawByteString;   // giá trị dạng byte (OCTET STRING / IpAddress)
  end;
  TSnmpVars = array of TSnmpVar;

{ đọc mọi biến dưới Root (không gồm Root). False khi không có trả lời (sai community / tắt SNMP / chặn). }
function SnmpWalk(Ip: TIPv4; const Community, Root: string; TimeoutMs: Integer; out Vars: TSnmpVars;
  MaxRows: Integer = 20000; Port: Word = 161): Boolean;
{ phần OID sau Root: "1.3.6.1.2.1.2.2.1.2.15" với Root "1.3.6.1.2.1.2.2.1.2" → "15" }
function OidSuffix(const Oid, Root: string): string;
{ chữ in được hoặc hex }
function SnmpText(const V: TSnmpVar): string;
{ 6 byte → AA:BB:CC:DD:EE:FF; từ 6 số cuối của OID "…​.0.17.50.171.205.2" }
function MacFromRaw(const R: RawByteString): string;
function MacFromOidTail(const Suffix: string): string;

{ dựng / đọc gói – để kiểm thử }
function SnmpBuildBulk(ReqId: LongInt; const Community, Oid: string; MaxRep: Integer): RawByteString;
function SnmpParseResponse(const Pkt: RawByteString; ReqId: LongInt; out Vars: TSnmpVars; out Err: string): Boolean;

implementation

uses
  Math, StrUtils, tnk_sock;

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
    v := StrToDWord(p[i]);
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

function SnmpBuildBulk(ReqId: LongInt; const Community, Oid: string; MaxRep: Integer): RawByteString;
begin
  { GetBulkRequest-PDU ($A5): request-id · non-repeaters 0 · max-repetitions }
  Result := Tlv($30, BerInt(1 {v2c}) + Tlv($04, Community) +
    Tlv($A5, BerInt(ReqId) + BerInt(0) + BerInt(MaxRep) + Tlv($30, Tlv($30, BerOid(Oid) + #$05#$00))));
end;

type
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
  Inc(R.Pos, n);
  Result := True;
end;

function BerEnter(const R: TBer; VStart, VLen: Integer): TBer;
begin
  Result.P := R.P;
  Result.Pos := VStart;
  Result.Lim := VStart + VLen;
end;

function BerIntVal(const P: RawByteString; VStart, VLen: Integer; Signed: Boolean): Int64;
var
  i: Integer;
begin
  Result := 0;
  if VLen = 0 then
    Exit;
  if Signed and (Ord(P[VStart]) and $80 <> 0) then
    Result := -1;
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

function SnmpParseResponse(const Pkt: RawByteString; ReqId: LongInt; out Vars: TSnmpVars; out Err: string): Boolean;
var
  r, m, pdu, vbl, vb: TBer;
  tag: Byte;
  vs, vl: Integer;
  x: TSnmpVar;
begin
  Result := False;
  Vars := nil;
  Err := '';
  r.P := Pkt;
  r.Pos := 1;
  r.Lim := Length(Pkt) + 1;
  if not BerNext(r, tag, vs, vl) or (tag <> $30) then
    Exit;
  m := BerEnter(r, vs, vl);
  if not BerNext(m, tag, vs, vl) or (tag <> $02) then   // version
    Exit;
  if not BerNext(m, tag, vs, vl) or (tag <> $04) then   // community
    Exit;
  if not BerNext(m, tag, vs, vl) or (tag <> $A2) then   // GetResponse
    Exit;
  pdu := BerEnter(m, vs, vl);
  if not BerNext(pdu, tag, vs, vl) or (BerIntVal(Pkt, vs, vl, True) <> ReqId) then
    Exit;
  if not BerNext(pdu, tag, vs, vl) then                 // error-status
    Exit;
  if BerIntVal(Pkt, vs, vl, True) <> 0 then
  begin
    Err := 'error-status ' + IntToStr(BerIntVal(Pkt, vs, vl, True));  {noi18n}
    Result := True;
    Exit;
  end;
  if not BerNext(pdu, tag, vs, vl) then                 // error-index
    Exit;
  if not BerNext(pdu, tag, vs, vl) or (tag <> $30) then
    Exit;
  vbl := BerEnter(pdu, vs, vl);
  while BerNext(vbl, tag, vs, vl) do
  begin
    if tag <> $30 then
      Continue;
    vb := BerEnter(vbl, vs, vl);
    x := Default(TSnmpVar);
    if not BerNext(vb, tag, vs, vl) or (tag <> $06) then
      Continue;
    x.Oid := BerOidText(Pkt, vs, vl);
    if not BerNext(vb, tag, vs, vl) then
      Continue;
    x.Tag := tag;
    case tag of
      $02: x.Int := BerIntVal(Pkt, vs, vl, True);
      $41, $42, $43, $46: x.Int := BerIntVal(Pkt, vs, vl, False);
      $06: x.Raw := BerOidText(Pkt, vs, vl);
    else
      x.Raw := Copy(Pkt, vs, vl);
    end;
    SetLength(Vars, Length(Vars) + 1);
    Vars[High(Vars)] := x;
  end;
  Result := True;
end;

function OidUnder(const Oid, Root: string): Boolean;
begin
  Result := (Length(Oid) > Length(Root) + 1) and (Copy(Oid, 1, Length(Root) + 1) = Root + '.');
end;

function OidSuffix(const Oid, Root: string): string;
begin
  if OidUnder(Oid, Root) then
    Result := Copy(Oid, Length(Root) + 2, MaxInt)
  else
    Result := '';
end;

function SnmpWalk(Ip: TIPv4; const Community, Root: string; TimeoutMs: Integer; out Vars: TSnmpVars;
  MaxRows: Integer; Port: Word): Boolean;
var
  sk: TSock;
  cur: string;
  rid: LongInt;
  q, pkt: RawByteString;
  got: TSnmpVars;
  i, tries: Integer;
  fip: TIPv4;
  fport: Word;
  err: string;
  done, answered: Boolean;
  t0: QWord;
begin
  Result := False;
  Vars := nil;
  if Community = '' then
    Exit;   // không đoán community
  SockInit;
  sk := UdpOpen;
  if sk = BAD_SOCK then
    Exit;
  try
    cur := Root;
    done := False;
    while not done and (Length(Vars) < MaxRows) do
    begin
      rid := Random($7FFFFFF0) + 1;
      q := SnmpBuildBulk(rid, Community, cur, 24);
      answered := False;
      for tries := 1 to 2 do
      begin
        if not UdpSendTo(sk, Ip, Port, q) then
          Exit;
        t0 := GetTickCount64;
        while GetTickCount64 - t0 < QWord(TimeoutMs) do
        begin
          pkt := UdpRecvFrom(sk, Max(1, TimeoutMs - Integer(GetTickCount64 - t0)), fip, fport);
          if pkt = '' then
            Continue;
          if (fip <> Ip) or (fport <> Port) then
            Continue;
          if SnmpParseResponse(pkt, rid, got, err) then
          begin
            answered := True;
            Break;
          end;
        end;
        if answered then
          Break;
      end;
      if not answered then
        Exit(Length(Vars) > 0);
      Result := True;
      if (err <> '') or (Length(got) = 0) then
        Break;
      for i := 0 to High(got) do
      begin
        if (got[i].Tag in [$80, $81, $82]) or not OidUnder(got[i].Oid, Root) then
        begin
          done := True;
          Break;
        end;
        if got[i].Oid = cur then
        begin
          done := True;   // thiết bị lỗi trả lại đúng OID cũ – tránh lặp vô tận
          Break;
        end;
        SetLength(Vars, Length(Vars) + 1);
        Vars[High(Vars)] := got[i];
        cur := got[i].Oid;
      end;
    end;
  finally
    SockClose(sk);
  end;
end;

function SnmpText(const V: TSnmpVar): string;
var
  i, bad: Integer;
begin
  case V.Tag of
    $02, $41, $42, $43, $46: Exit(IntToStr(V.Int));
    $40:
      if Length(V.Raw) = 4 then
        Exit(Format('%d.%d.%d.%d', [Ord(V.Raw[1]), Ord(V.Raw[2]), Ord(V.Raw[3]), Ord(V.Raw[4])]));  {noi18n}
  end;
  bad := 0;
  Result := V.Raw;
  while (Result <> '') and (Result[Length(Result)] = #0) do
    SetLength(Result, Length(Result) - 1);
  for i := 1 to Length(Result) do
    if (Ord(Result[i]) < 32) and not (Ord(Result[i]) in [9, 10, 13]) then
      Inc(bad);
  if bad > 0 then
  begin
    Result := '';
    for i := 1 to Length(V.Raw) do
      Result := Result + IfThen(i > 1, ':', '') + IntToHex(Ord(V.Raw[i]), 2);
  end
  else
    Result := Trim(Result);
end;

function MacFromRaw(const R: RawByteString): string;
var
  i: Integer;
begin
  if Length(R) <> 6 then
    Exit('');
  Result := '';
  for i := 1 to 6 do
    Result := Result + IfThen(i > 1, ':', '') + IntToHex(Ord(R[i]), 2);
end;

function MacFromOidTail(const Suffix: string): string;
var
  p: TStringArray;
  i, v: Integer;
begin
  Result := '';
  p := Suffix.Split(['.']);
  if Length(p) < 6 then
    Exit;
  for i := Length(p) - 6 to High(p) do
  begin
    if not TryStrToInt(p[i], v) or (v < 0) or (v > 255) then
      Exit('');
    Result := Result + IfThen(Result <> '', ':', '') + IntToHex(v, 2);
  end;
end;

end.
