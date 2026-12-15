{ tNetKit – đo băng thông LAN giữa 2 máy chạy tNetKit (giao thức riêng trên TCP 8771, kiểu iperf nhưng không tương thích
  iperf): một máy BẬT MÁY CHỦ ĐO, máy kia đo tải lên (client gửi) / tải xuống (máy chủ gửi) trong 1–30 giây.
  Chỉ nhận máy trong dải nội bộ (IsPrivateIp) hoặc phạm vi đã cho phép (CheckScope), một phiên đo mỗi lúc; cổng > 1024 –
  không cần quyền quản trị (mở tường lửa là thao tác riêng qua tnk_admin). Ghi audit.log mỗi lần đo. Không LCL.
  Giao thức: client → "TNKBW1 up|down <giây>\n"; máy chủ → "OK\n" (hoặc "ERR <lý do>\n");
  up: client gửi dữ liệu, máy chủ đếm đủ <giây> rồi trả "RESULT <byte> <ms>\n" và đọc bỏ phần còn lại;
  down: máy chủ gửi trong <giây> rồi đóng kết nối. }
unit tnk_bw;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, jsonparser, tnk_net, tnk_sock;

const
  BW_PORT = 8771;
  BW_MAX_SEC = 30;
  BW_CHUNK = 65536;

type
  TBwMode = (bmUp, bmDown);

  TBwResult = record
    Ok: Boolean;
    Err: string;
    Peer: string;
    Mode: TBwMode;
    Secs: Integer;
    Bytes: Int64;
    Ms: Int64;
    Mbps: Double;
    PerSec: array of Double;     // Mb/s từng giây (phía máy đo)
    When: TDateTime;
  end;
  TBwResults = array of TBwResult;

  { máy chủ đo – luồng nền, một phiên mỗi lúc }
  TBwServer = class(TThread)
  private
    FListen: TSock;
    FPort: Integer;
    FErr: string;
    FSessions: Integer;
    FLast: string;
    procedure Handle(C: TSock; Peer: TIPv4);
  protected
    procedure Execute; override;
  public
    constructor Create(APort: Integer);
    destructor Destroy; override;
    property Port: Integer read FPort;
    property Err: string read FErr;
    property Sessions: Integer read FSessions;
    property Last: string read FLast;
  end;

  { máy đo – luồng nền; giao diện đọc Live / LiveN trong lúc đo }
  TBwClient = class(TThread)
  protected
    procedure Execute; override;
  public
    Ip: TIPv4;
    Port: Integer;
    Mode: TBwMode;
    Secs: Integer;
    Res: TBwResult;
    Live: array[0..BW_MAX_SEC + 5] of Double;
    LiveN: Integer;
  end;

function BwModeName(M: TBwMode): string;
{ đo đồng bộ (dòng lệnh); Live/LiveN có thể nil }
function BwMeasure(Ip: TIPv4; Port: Integer; Mode: TBwMode; Secs: Integer; Cl: TBwClient = nil): TBwResult;
function BwText(const R: TBwResult): string;
function BwJson(const R: array of TBwResult): string;
function DemoBw: TBwResults;
{ máy chủ đo dùng lần trước (bw.json) }
function LoadBwPeer: string;
procedure SaveBwPeer(const Peer: string);

implementation

uses
  tnk_i18n, tnk_sys, tnk_model;

function BwModeName(M: TBwMode): string;
begin
  if M = bmUp then
    Result := _('Tải lên (máy này → máy chủ)')
  else
    Result := _('Tải xuống (máy chủ → máy này)');
end;

function Mbps(Bytes, Ms: Int64): Double;
begin
  if Ms <= 0 then
    Result := 0
  else
    Result := Bytes * 8 / (Ms / 1000) / 1e6;
end;

{ ---------------------------------------------------------------- máy chủ }

constructor TBwServer.Create(APort: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FPort := APort;
  FListen := TcpListen(0, APort, FErr);
end;

destructor TBwServer.Destroy;
begin
  SockClose(FListen);
  inherited Destroy;
end;

procedure TBwServer.Handle(C: TSock; Peer: TIPv4);
var
  hdr, why: string;
  parts: TStringArray;
  secs, n: Integer;
  t0, t1, tStart: QWord;
  total: Int64;
  closed: Boolean;
  buf: RawByteString;
begin
  hdr := Trim(SockRecv(C, 3000, 200, True));
  parts := hdr.Split([' ']);
  if (Length(parts) < 3) or (parts[0] <> 'TNKBW1') or ((parts[1] <> 'up') and (parts[1] <> 'down')) then  {noi18n}
  begin
    SockSendAll(C, 'ERR bad request' + #10);  {noi18n}
    Exit;
  end;
  if not CheckScope(IpToStr(Peer), Store.Settings, why) then
  begin
    SockSendAll(C, 'ERR out of scope' + #10);  {noi18n}
    AuditLog('bw-server', 'reject ' + IpToStr(Peer));  {noi18n}
    Exit;
  end;
  secs := EnsureRange(StrToIntDef(parts[2], 10), 1, BW_MAX_SEC);
  SockSendAll(C, 'OK' + #10);  {noi18n}
  Inc(FSessions);
  if parts[1] = 'up' then  {noi18n}
  begin
    total := 0;
    t0 := 0;
    tStart := GetTickCount64;
    t1 := tStart;
    repeat
      n := SockDrain(C, 500, closed);
      if (n > 0) and (t0 = 0) then
        t0 := GetTickCount64;
      Inc(total, n);
      t1 := GetTickCount64;
    until closed or Terminated or ((t0 > 0) and (t1 - t0 >= QWord(secs) * 1000)) or ((t0 = 0) and (t1 - tStart > 5000));
    if t0 = 0 then
      t0 := t1;
    SockSendAll(C, Format('RESULT %d %d', [total, t1 - t0]) + #10);  {noi18n}
    // đọc bỏ phần client còn gửi để client không bị nghẽn khi đọc kết quả
    t1 := GetTickCount64;
    repeat
      SockDrain(C, 200, closed);
    until closed or (GetTickCount64 - t1 > 3000);
    FLast := Format('%s ↑ %.1f Mb/s', [IpToStr(Peer), Mbps(total, GetTickCount64 - t0)]);  {noi18n}
  end
  else
  begin
    SetLength(buf, BW_CHUNK);
    FillChar(buf[1], BW_CHUNK, $5A);
    total := 0;
    t0 := GetTickCount64;
    while not Terminated and (GetTickCount64 - t0 < QWord(secs) * 1000) do
    begin
      if not SockSendAll(C, buf) then
        Break;
      Inc(total, BW_CHUNK);
    end;
    FLast := Format('%s ↓ %.1f Mb/s', [IpToStr(Peer), Mbps(total, GetTickCount64 - t0)]);  {noi18n}
  end;
  AuditLog('bw-server', IpToStr(Peer) + ' ' + parts[1] + ' ' + IntToStr(secs) + 's');  {noi18n}
end;

procedure TBwServer.Execute;
var
  c: TSock;
  peer: TIPv4;
begin
  if FListen = BAD_SOCK then
    Exit;
  while not Terminated do
  begin
    c := TcpAccept(FListen, 300, peer);
    if c = BAD_SOCK then
      Continue;
    try
      Handle(c, peer);
    except
    end;
    SockClose(c);
  end;
end;

{ ---------------------------------------------------------------- máy đo }

function BwMeasure(Ip: TIPv4; Port: Integer; Mode: TBwMode; Secs: Integer; Cl: TBwClient): TBwResult;
var
  s: TSock;
  ans, buf, got: RawByteString;
  t0, now_: QWord;
  closed, haveRes: Boolean;
  n, sec, k, extra: Integer;
  secBytes: array[0..BW_MAX_SEC + 5] of Int64;
  parts: TStringArray;

  procedure Note(B: Int64);
  begin
    sec := (GetTickCount64 - t0) div 1000;
    if sec <= High(secBytes) then
    begin
      Inc(secBytes[sec], B);
      if Cl <> nil then
      begin
        Cl.Live[sec] := secBytes[sec] * 8 / 1e6;
        Cl.LiveN := Max(Cl.LiveN, sec + 1);
      end;
    end;
  end;

begin
  Result := Default(TBwResult);
  Result.Peer := IpToStr(Ip) + IfThen(Port <> BW_PORT, ':' + IntToStr(Port), '');
  Result.Mode := Mode;
  Secs := EnsureRange(Secs, 1, BW_MAX_SEC);
  Result.Secs := Secs;
  Result.When := Now;
  FillChar(secBytes, SizeOf(secBytes), 0);
  s := SockConnect(Ip, Port, 3000);
  if s = BAD_SOCK then
  begin
    Result.Err := Format(_('Không kết nối được %s:%d – máy kia đã BẬT MÁY CHỦ ĐO chưa? Tường lửa có mở cổng không?'), [IpToStr(Ip), Port]);
    Exit;
  end;
  try
    if not SockSendAll(s, Format('TNKBW1 %s %d', [IfThen(Mode = bmUp, 'up', 'down'), Secs]) + #10) then  {noi18n}
      Exit;
    ans := SockRecv(s, 3000, 200, True);
    // máy chủ gửi dữ liệu ngay sau "OK" (chiều tải xuống) – phần dính sau dòng đầu là dữ liệu đo
    extra := 0;
    if Pos(#10, ans) > 0 then
    begin
      extra := Length(ans) - Pos(#10, ans);
      ans := Copy(ans, 1, Pos(#10, ans) - 1);
    end;
    ans := Trim(ans);
    if ans <> 'OK' then  {noi18n}
    begin
      Result.Err := _('Máy chủ đo từ chối: ') + IfThen(ans <> '', ans, _('không trả lời'));
      Exit;
    end;
    t0 := GetTickCount64;
    if (Mode = bmDown) and (extra > 0) then
    begin
      Inc(Result.Bytes, extra);
      Note(extra);
    end;
    if Mode = bmUp then
    begin
      SetLength(buf, BW_CHUNK);
      FillChar(buf[1], BW_CHUNK, $A5);
      got := '';
      haveRes := False;
      while not haveRes do
      begin
        now_ := GetTickCount64;
        if now_ - t0 < QWord(Secs) * 1000 + 300 then
        begin
          if not SockSendAll(s, buf) then
            Break;
          Note(BW_CHUNK);
          got := got + SockRecvAvail(s, 0, closed);
        end
        else
          got := got + SockRecvAvail(s, 500, closed);
        if Pos(#10, got) > 0 then
          haveRes := True;
        if closed or (now_ - t0 > QWord(Secs) * 1000 + 8000) then
          Break;
        if (Cl <> nil) and Cl.CheckTerminated then
          Break;
      end;
      parts := Trim(Copy(got, 1, Pos(#10, got + #10) - 1)).Split([' ']);
      if (Length(parts) >= 3) and (parts[0] = 'RESULT') then  {noi18n}
      begin
        Result.Bytes := StrToInt64Def(parts[1], 0);
        Result.Ms := StrToInt64Def(parts[2], 0);
      end
      else
      begin
        Result.Err := _('Máy chủ đo không trả kết quả.');
        Exit;
      end;
    end
    else
    begin
      repeat
        n := SockDrain(s, 1000, closed);
        if n > 0 then
        begin
          Inc(Result.Bytes, n);
          Note(n);
        end;
        if (Cl <> nil) and Cl.CheckTerminated then
          Break;
      until closed or (GetTickCount64 - t0 > QWord(Secs) * 1000 + 8000);
      Result.Ms := GetTickCount64 - t0;
    end;
    Result.Mbps := Mbps(Result.Bytes, Result.Ms);
    sec := Min(Secs, High(secBytes) + 1);
    SetLength(Result.PerSec, sec);
    for k := 0 to sec - 1 do
      Result.PerSec[k] := secBytes[k] * 8 / 1e6;
    Result.Ok := Result.Bytes > 0;
    if not Result.Ok then
      Result.Err := _('Không nhận được dữ liệu.');
  finally
    SockClose(s);
  end;
  AuditLog('bw-client', Format('%s %s %ds %.1f Mb/s', [Result.Peer, IfThen(Mode = bmUp, 'up', 'down'), Secs, Result.Mbps]));  {noi18n}
end;

procedure TBwClient.Execute;
begin
  Res := BwMeasure(Ip, Port, Mode, Secs, Self);
end;

{ ---------------------------------------------------------------- văn bản }

function BwText(const R: TBwResult): string;
var
  k: Integer;
  ln: string;
begin
  if not R.Ok then
    Exit(R.Peer + ': ' + R.Err + LineEnding);
  Result := Format('%s · %s · %d s: %.1f Mb/s (%s)', [R.Peer, BwModeName(R.Mode), R.Secs, R.Mbps,  {noi18n}
    FormatFloat('0.#', R.Bytes / 1e6) + ' MB']) + LineEnding;  {noi18n}
  ln := '';
  for k := 0 to High(R.PerSec) do
    ln := ln + IfThen(ln <> '', ' · ', '') + FormatFloat('0', R.PerSec[k]);
  if ln <> '' then
    Result := Result + '  ' + _('Mb/s từng giây: ') + ln + LineEnding;
end;

function BwJson(const R: array of TBwResult): string;
var
  a, ps: TJSONArray;
  o: TJSONObject;
  i, k: Integer;
begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(R) do
    begin
      o := TJSONObject.Create;
      o.Add('peer', R[i].Peer);  {noi18n}
      o.Add('mode', IfThen(R[i].Mode = bmUp, 'up', 'down'));  {noi18n}
      o.Add('ok', R[i].Ok);  {noi18n}
      if R[i].Err <> '' then
        o.Add('error', R[i].Err);  {noi18n}
      o.Add('seconds', R[i].Secs);  {noi18n}
      o.Add('bytes', R[i].Bytes);  {noi18n}
      o.Add('ms', R[i].Ms);  {noi18n}
      o.Add('mbps', Round(R[i].Mbps * 10) / 10);  {noi18n}
      ps := TJSONArray.Create;
      for k := 0 to High(R[i].PerSec) do
        ps.Add(Round(R[i].PerSec[k] * 10) / 10);
      o.Add('perSecond', ps);  {noi18n}
      a.Add(o);
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function BwFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'bw.json';  {noi18n}
end;

function LoadBwPeer: string;
var
  sl: TStringList;
  d: TJSONData;
begin
  Result := '';
  if not FileExists(BwFile) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(BwFile);
      d := GetJSON(sl.Text);
      if d is TJSONObject then
        Result := TJSONObject(d).Get('peer', '');  {noi18n}
    except
    end;
  finally
    d.Free;
    sl.Free;
  end;
end;

procedure SaveBwPeer(const Peer: string);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('peer', Peer);  {noi18n}
    WriteText(BwFile, o.FormatJSON);
  finally
    o.Free;
  end;
end;

function DemoBw: TBwResults;
var
  i, k: Integer;
  base: Double;
begin
  Result := nil;
  SetLength(Result, 2);
  for i := 0 to 1 do
  begin
    Result[i].Ok := True;
    Result[i].Peer := '192.168.1.10';  {noi18n}
    Result[i].Mode := TBwMode(i);
    Result[i].Secs := 10;
    Result[i].When := Now;
    base := IfThen(i = 0, 912, 936);
    SetLength(Result[i].PerSec, 10);
    for k := 0 to 9 do
      Result[i].PerSec[k] := base - 18 + ((k * 37 + i * 11) mod 30) - IfThen(k = 0, 120, 0);
    Result[i].Mbps := base - 12;
    Result[i].Ms := 10000;
    Result[i].Bytes := Round(Result[i].Mbps * 1e6 / 8 * 10);
  end;
end;

end.
