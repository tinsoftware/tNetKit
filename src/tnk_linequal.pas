{ tNetKit – Chất lượng đường truyền (connection quality): đo liên tục 3 chặng cùng lúc
    · Mạng nội bộ (LAN) – tới router / gateway của máy
    · Đường truy nhập nhà mạng – hop đầu tiên của nhà mạng (sau router biên, tìm bằng traceroute)
    · Internet – một máy công cộng (mặc định 1.1.1.1)
  mỗi chặng: độ trễ (RTT), độ dao động – jitter (bộ ước lượng RFC 3550: J += (|D| − J) / 16), tỉ lệ mất gói;
  khoanh vùng lỗi theo thời gian (fault isolation): mất ở LAN → lỗi trong nhà; LAN tốt mà nhà mạng + Internet mất → đường
  truy nhập; chỉ Internet mất → phía ngoài nhà mạng. Router nhà mạng hay bỏ qua ping khi bận (giới hạn ICMP) – chặng nhà mạng
  mất mà Internet vẫn trả lời thì KHÔNG tính là lỗi.
  Không cần quyền quản trị: ICMP như IcmpPing; hệ thống không cho ICMP thì đo bắt tay TCP (cổng 443 / 80 / 53 / 22).
  Đo tay miễn phí (≤ 1 giờ); đo dài hạn / chạy nền nhiều ngày là Pro (pfLineLong). Không phụ thuộc LCL. }
unit tnk_linequal;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, tnk_net, tnk_types, tnk_report;

const
  LQ_FREE_SEC = 3600;          // đo tay miễn phí tới 1 giờ; dài hơn / liên tục = Pro
  LQ_LOST = -1;                // mẫu không trả lời
  LQ_NONE = -2;                // chặng không đo (không tìm thấy / không hỗ trợ)

type
  TLqSeg = (lsLan, lsIsp, lsNet);
  TLqFault = (lfNone, lfLan, lfIsp, lfNet, lfLanSlow, lfIspSlow, lfNetSlow);

  TLqTarget = record
    Host: string;              // như người dùng nhập / tự tìm
    Ip: TIPv4;
    Port: Word;                // 0 = ICMP; > 0 = đo bắt tay TCP cổng này
    Note: string;              // VD "tự tìm qua traceroute (hop 3)"
  end;

  TLqSample = record
    T: Int64;                  // ms kể từ lúc bắt đầu
    Ms: array[TLqSeg] of SmallInt;
  end;
  TLqSamples = array of TLqSample;

  TLqStat = record
    Sent, Got: Integer;
    Avg, MinMs, MaxMs, P95, Jitter: Double;
  end;

  TLqEvent = record
    StartT, EndT: Int64;       // ms
    Fault: TLqFault;
    Count: Integer;            // số mẫu xấu
  end;
  TLqEvents = array of TLqEvent;

  { ô thời gian trên dòng thời gian: mức 0 tốt · 1 trung bình · 2 kém · 3 mất hẳn · -1 không đo }
  TLqBucket = record
    T0, T1: Int64;
    Level: array[TLqSeg] of Integer;
    Avg: array[TLqSeg] of Double;
  end;
  TLqBuckets = array of TLqBucket;

  TLineQual = class
  public
    Targets: array[TLqSeg] of TLqTarget;
    Samples: TLqSamples;
    Count: Integer;
    Started: TDateTime;
    IntervalMs: Integer;
    Label_: string;            // ghi chú của người đo (VD "Chi nhánh 2 – sau khi thay modem")
    ViaTcp: Boolean;
    constructor Create;
    procedure Clear;
    { tìm gateway + hop nhà mạng + đích Internet; ô nào đã điền sẵn (Host <> '') thì giữ. Emit: dòng tiến trình (có thể nil) }
    procedure Detect(Emit: TEmitProc; Stop: PBoolean);
    { một vòng đo cả 3 chặng (đo song song) – thêm một mẫu }
    procedure ProbeOnce;
    procedure AddSample(const X: TLqSample);
    function Stat(Seg: TLqSeg): TLqStat;
    function Events: TLqEvents;
    function Buckets(N: Integer): TLqBuckets;
    function DurationMs: Int64;
    function Grade(Seg: TLqSeg): Integer;          // 0 tốt · 1 trung bình · 2 kém · -1 không đo
    function Verdict(out Advice: string): string;
    function ToText: string;
    function ToJson: string;
    function FromJson(const S: string; out Err: string): Boolean;
    function TimelineSvg(W: Integer = 900): string;
    function ReportDoc(Clean: Boolean; const Org: string = ''; const Author: string = ''): TReportDoc;
    function Clone: TLineQual;
  end;

  { đo ở nền: Duration = 0 → liên tục tới khi dừng; tự lưu mỗi phút vào linequal/ khi AutoSave }
  TLqThread = class(TThread)
  private
    FLock: TCriticalSection;
    FQ: TLineQual;
    FDurationSec: Integer;
    FStop: Boolean;
    FVersion: Integer;
    FPhase: string;
    FLastSave: QWord;
    procedure SaveNow;
  protected
    procedure Execute; override;
  public
    AutoSave: Boolean;
    FileName: string;
    constructor Create(Q: TLineQual; DurationSec: Integer);
    destructor Destroy; override;
    procedure RequestStop;
    { bản sao để vẽ (gọi từ giao diện) }
    function Snapshot: TLineQual;
    function Version: Integer;
    function Phase: string;
  end;

function SegName(Seg: TLqSeg): string;
function SegShort(Seg: TLqSeg): string;
function FaultName(F: TLqFault): string;
function FaultAdvice(F: TLqFault): string;
function LqDurText(Ms: Int64): string;
{ được đo bao lâu: ≤ LQ_FREE_SEC luôn được; dài hơn / 0 (liên tục) cần Pro }
function LqDurationAllowed(Sec: Integer): Boolean;
{ "1.1.1.1", "10.0.0.1:443" → mục tiêu (tra tên nếu cần) }
function ParseLqTarget(const S: string; out T: TLqTarget): Boolean;
function LineQualDir: string;
{ đo đồng bộ (dòng lệnh / MCP) }
function RunLineQualSync(Q: TLineQual; DurationSec: Integer; Emit: TEmitProc; Stop: PBoolean): Boolean;
{ bản mẫu TNK_DEMO: 15 phút, có 1 lần nhà mạng gián đoạn + 1 lần Wi-Fi chập chờn }
function DemoLineQual: TLineQual;

implementation

uses
  StrUtils, Math, DateUtils, jsonparser, tnk_sys, tnk_i18n, tnk_sock, tnk_trace, tnk_pro, tnk_model, tnk_netinfo;

const
  SEG_KEYS: array[TLqSeg] of string = ('lan', 'isp', 'net');  {noi18n}
  TCP_PORTS: array[0..3] of Word = (443, 80, 53, 22);
  PROBE_MS = 1000;

function SegName(Seg: TLqSeg): string;
begin
  case Seg of
    lsLan: Result := _('Mạng nội bộ (tới router)');
    lsIsp: Result := _('Đường truy nhập nhà mạng');
  else
    Result := _('Internet');
  end;
end;

function SegShort(Seg: TLqSeg): string;
begin
  case Seg of
    lsLan: Result := _('Mạng nội bộ');
    lsIsp: Result := _('Nhà mạng');
  else
    Result := _('Internet');
  end;
end;

function FaultName(F: TLqFault): string;
begin
  case F of
    lfLan: Result := _('Mất kết nối trong mạng nội bộ');
    lfIsp: Result := _('Gián đoạn đường truy nhập nhà mạng');
    lfNet: Result := _('Mất gói phía Internet');
    lfLanSlow: Result := _('Trễ tăng vọt trong mạng nội bộ');
    lfIspSlow: Result := _('Trễ tăng vọt ở đường truy nhập nhà mạng');
    lfNetSlow: Result := _('Trễ tăng vọt phía Internet');
  else
    Result := '';
  end;
end;

function FaultAdvice(F: TLqFault): string;
begin
  case F of
    lfLan, lfLanSlow:
      Result := _('Lỗi nằm trong mạng của bạn: kiểm tra Wi-Fi (sóng yếu, trùng kênh – Máy này › Wi-Fi), cáp và cổng switch, router quá tải hoặc tự khởi động lại.');
    lfIsp, lfIspSlow:
      Result := _('Lỗi ở đường từ router của bạn tới nhà mạng: kiểm tra modem / ONT (đèn LOS, PON), dây quang; gửi báo cáo này cho tổng đài nhà mạng kèm thời điểm gián đoạn.');
    lfNet, lfNetSlow:
      Result := _('Đường tới nhà mạng vẫn tốt, chậm / mất gói ở phía Internet (tuyến ra quốc tế hoặc máy đích): thử đo tới đích khác để so sánh, báo nhà mạng nếu kéo dài.');
  else
    Result := '';
  end;
end;

function LqDurText(Ms: Int64): string;
var
  sec: Int64;
begin
  sec := (Ms + 500) div 1000;
  if sec < 60 then
    Result := Format(_('%d giây'), [sec])
  else if sec < 3600 then
    Result := Format(_('%d phút %d giây'), [sec div 60, sec mod 60])
  else if sec < 86400 then
    Result := Format(_('%d giờ %d phút'), [sec div 3600, (sec mod 3600) div 60])
  else
    Result := Format(_('%d ngày %d giờ'), [sec div 86400, (sec mod 86400) div 3600]);
end;

function LqDurationAllowed(Sec: Integer): Boolean;
begin
  Result := ((Sec > 0) and (Sec <= LQ_FREE_SEC)) or ProAllowed(pfLineLong);
end;

function LineQualDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'linequal';  {noi18n}
end;

function ParseLqTarget(const S: string; out T: TLqTarget): Boolean;
var
  h, p: string;
  k, port: Integer;
begin
  T := Default(TLqTarget);
  h := Trim(S);
  port := 0;
  k := RPos(':', h);
  if k > 0 then
  begin
    p := Copy(h, k + 1, MaxInt);
    h := Copy(h, 1, k - 1);
    if not TryStrToInt(p, port) or (port < 1) or (port > 65535) then
      Exit(False);
  end;
  if h = '' then
    Exit(False);
  T.Host := Trim(S);
  T.Port := port;
  Result := StrToIp(h, T.Ip) or ResolveHost(h, T.Ip);
end;

function IsRfc1918(A: TIPv4): Boolean;
begin
  Result := ((A shr 24) = 10) or ((A shr 20) = $AC1) or ((A shr 16) = $C0A8) or ((A shr 24) = 127) or
    ((A shr 16) = $A9FE);
end;

{ ---------------------------------------------------------------- TLineQual }

constructor TLineQual.Create;
begin
  inherited Create;
  IntervalMs := 1000;
  Started := Now;
end;

procedure TLineQual.Clear;
begin
  Samples := nil;
  Count := 0;
  Started := Now;
end;

function TLineQual.Clone: TLineQual;
begin
  Result := TLineQual.Create;
  Result.Targets := Targets;
  Result.Samples := Copy(Samples, 0, Count);
  Result.Count := Count;
  Result.Started := Started;
  Result.IntervalMs := IntervalMs;
  Result.Label_ := Label_;
  Result.ViaTcp := ViaTcp;
end;

procedure TLineQual.Detect(Emit: TEmitProc; Stop: PBoolean);
var
  ifs: TNetIfaceArray;
  i, ttl, ms, k: Integer;
  gw, hop, dest: TIPv4;
  reached, ok: Boolean;
  hops: array of TIPv4;

  procedure Say(const M: string);
  begin
    if Assigned(Emit) then
      Emit(M);
  end;

begin
  { Internet }
  if Targets[lsNet].Host = '' then
  begin
    Targets[lsNet].Host := '1.1.1.1';  {noi18n}
    StrToIp('1.1.1.1', Targets[lsNet].Ip);  {noi18n}
  end;
  dest := Targets[lsNet].Ip;
  { gateway: card thật đầu tiên có gateway, không phải VPN }
  gw := 0;
  if Targets[lsLan].Host = '' then
  begin
    ifs := ListIfaces;
    for i := 0 to High(ifs) do
      if (ifs[i].Gateway <> 0) and not IfaceIsTunnel(ifs[i]) and not IfaceIsVirtual(ifs[i]) then
      begin
        gw := ifs[i].Gateway;
        Break;
      end;
    if gw = 0 then
      for i := 0 to High(ifs) do
        if ifs[i].Gateway <> 0 then
        begin
          gw := ifs[i].Gateway;
          Break;
        end;
    if gw <> 0 then
    begin
      Targets[lsLan].Host := IpToStr(gw);
      Targets[lsLan].Ip := gw;
      Targets[lsLan].Note := _('gateway của máy này');
    end;
  end
  else
    gw := Targets[lsLan].Ip;
  { hop nhà mạng: traceroute tới đích Internet, hop đầu tiên ngoài dải nội bộ RFC 1918 (100.64/10 CGNAT tính là nhà mạng) }
  if (Targets[lsIsp].Host = '') and (dest <> 0) then
  begin
    Say(_('Đang tìm hop đầu tiên của nhà mạng (traceroute)…'));
    hops := nil;
    for ttl := 1 to 8 do
    begin
      if (Stop <> nil) and Stop^ then
        Exit;
      ok := TraceHop(dest, ttl, 1000, hop, ms, reached);
      if not ok then
        Break;   // hệ thống không cho gửi ICMP theo TTL
      if reached then
        Break;
      SetLength(hops, Length(hops) + 1);
      hops[High(hops)] := hop;
      if (hop <> 0) and (hop <> gw) and not IsRfc1918(hop) then
      begin
        Targets[lsIsp].Host := IpToStr(hop);
        Targets[lsIsp].Ip := hop;
        Targets[lsIsp].Note := Format(_('tự tìm qua traceroute (hop %d)'), [ttl]);
        Break;
      end;
    end;
    if Targets[lsIsp].Host = '' then
      { không thấy hop công cộng (NAT nhiều tầng của nhà mạng): lấy hop trả lời đầu tiên sau gateway }
      for k := 0 to High(hops) do
        if (hops[k] <> 0) and (hops[k] <> gw) and (k > 0) then
        begin
          Targets[lsIsp].Host := IpToStr(hops[k]);
          Targets[lsIsp].Ip := hops[k];
          Targets[lsIsp].Note := Format(_('tự tìm qua traceroute (hop %d)'), [k + 1]);
          Break;
        end;
  end;
end;

{ một lần đo một chặng: ms, LQ_LOST hoặc LQ_NONE }
function ProbeTarget(var T: TLqTarget; var ViaTcp: Boolean): Integer;
var
  ms, ttl, r, k: Integer;
  st: TPortState;
begin
  if T.Ip = 0 then
    Exit(LQ_NONE);
  if T.Port = 0 then
  begin
    r := IcmpPing(T.Ip, PROBE_MS, ms, ttl);
    if r = 1 then
      Exit(Max(0, ms))
    else if r = 0 then
      Exit(LQ_LOST);
    { hệ thống không cho ICMP: tìm một cổng TCP có trả lời (mở hoặc đóng đều đo được thời gian bắt tay) }
    ViaTcp := True;
    for k := 0 to High(TCP_PORTS) do
    begin
      st := TcpProbe(T.Ip, TCP_PORTS[k], 800, ms);
      if st in [psOpen, psClosed] then
      begin
        T.Port := TCP_PORTS[k];
        Exit(Max(0, ms));
      end;
    end;
    T.Port := 0;
    T.Ip := 0;     // không đo được chặng này
    T.Note := _('không đo được (hệ thống chặn ICMP, không có cổng TCP trả lời)');
    Exit(LQ_NONE);
  end;
  st := TcpProbe(T.Ip, T.Port, PROBE_MS, ms);
  if st in [psOpen, psClosed] then
    Result := Max(0, ms)
  else
    Result := LQ_LOST;
end;

type
  TProbeThread = class(TThread)
  public
    T: TLqTarget;
    Tcp: Boolean;
    R: Integer;
    procedure Execute; override;
  end;

procedure TProbeThread.Execute;
begin
  R := ProbeTarget(T, Tcp);
end;

procedure TLineQual.ProbeOnce;
var
  sg: TLqSeg;
  th: array[TLqSeg] of TProbeThread;
  x: TLqSample;
begin
  x := Default(TLqSample);
  x.T := MilliSecondsBetween(Now, Started);
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    th[sg] := TProbeThread.Create(True);
    th[sg].FreeOnTerminate := False;
    th[sg].T := Targets[sg];
    th[sg].Start;
  end;
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    th[sg].WaitFor;
    x.Ms[sg] := Min(High(SmallInt), th[sg].R);
    Targets[sg] := th[sg].T;
    if th[sg].Tcp then
      ViaTcp := True;
    th[sg].Free;
  end;
  AddSample(x);
end;

procedure TLineQual.AddSample(const X: TLqSample);
begin
  if Count >= Length(Samples) then
    SetLength(Samples, Max(256, Length(Samples) * 2));
  Samples[Count] := X;
  Inc(Count);
end;

function TLineQual.DurationMs: Int64;
begin
  if Count = 0 then
    Result := 0
  else
    Result := Samples[Count - 1].T - Samples[0].T + IntervalMs;
end;

procedure SortInts(var A: array of Integer; L, R: Integer);
var
  i, j, p, t: Integer;
begin
  while L < R do
  begin
    i := L;
    j := R;
    p := A[(L + R) shr 1];
    repeat
      while A[i] < p do
        Inc(i);
      while A[j] > p do
        Dec(j);
      if i <= j then
      begin
        t := A[i];
        A[i] := A[j];
        A[j] := t;
        Inc(i);
        Dec(j);
      end;
    until i > j;
    if j - L < R - i then
    begin
      SortInts(A, L, j);
      L := i;
    end
    else
    begin
      SortInts(A, i, R);
      R := j;
    end;
  end;
end;

function TLineQual.Stat(Seg: TLqSeg): TLqStat;
var
  i, n, last: Integer;
  sum, d: Double;
  v: array of Integer;
begin
  Result := Default(TLqStat);
  sum := 0;
  last := -1;
  SetLength(v, Count);
  n := 0;
  Result.MinMs := 1e9;
  for i := 0 to Count - 1 do
  begin
    if Samples[i].Ms[Seg] = LQ_NONE then
      Continue;
    Inc(Result.Sent);
    if Samples[i].Ms[Seg] < 0 then
      Continue;
    Inc(Result.Got);
    sum := sum + Samples[i].Ms[Seg];
    Result.MinMs := Min(Result.MinMs, Samples[i].Ms[Seg]);
    Result.MaxMs := Max(Result.MaxMs, Samples[i].Ms[Seg]);
    v[n] := Samples[i].Ms[Seg];
    Inc(n);
    { RFC 3550 mục 6.4.1: J = J + (|D(i-1,i)| − J) / 16 }
    if last >= 0 then
    begin
      d := Abs(Samples[i].Ms[Seg] - last);
      Result.Jitter := Result.Jitter + (d - Result.Jitter) / 16;
    end;
    last := Samples[i].Ms[Seg];
  end;
  if Result.Got > 0 then
  begin
    Result.Avg := sum / Result.Got;
    SetLength(v, n);
    SortInts(v, 0, n - 1);
    Result.P95 := v[Min(n - 1, (n * 95) div 100)];
  end
  else
    Result.MinMs := 0;
end;

const
  LAT_GOOD: array[TLqSeg] of Double = (10, 30, 80);
  LAT_FAIR: array[TLqSeg] of Double = (30, 80, 150);
  JIT_GOOD: array[TLqSeg] of Double = (5, 10, 15);
  JIT_FAIR: array[TLqSeg] of Double = (20, 30, 30);

function GradeOfVals(Seg: TLqSeg; Loss, Avg, Jit: Double): Integer;
begin
  if (Loss >= 3) or (Avg >= LAT_FAIR[Seg]) or (Jit >= JIT_FAIR[Seg]) then
    Result := 2
  else if (Loss >= 1) or (Avg >= LAT_GOOD[Seg]) or (Jit >= JIT_GOOD[Seg]) then
    Result := 1
  else
    Result := 0;
end;

function LossPct(const S: TLqStat): Double;
begin
  if S.Sent = 0 then
    Result := 0
  else
    Result := 100 * (S.Sent - S.Got) / S.Sent;
end;

function TLineQual.Grade(Seg: TLqSeg): Integer;
var
  st: TLqStat;
  i, lost: Integer;
  loss: Double;
begin
  st := Stat(Seg);
  if st.Sent = 0 then
    Exit(-1);
  if st.Got = 0 then
    Exit(2);
  loss := LossPct(st);
  if Seg = lsIsp then
  begin
    { router nhà mạng hay bỏ qua ping khi bận: chỉ tính mất gói khi Internet cũng mất cùng lúc }
    lost := 0;
    for i := 0 to Count - 1 do
      if (Samples[i].Ms[lsIsp] = LQ_LOST) and (Samples[i].Ms[lsNet] < 0) then
        Inc(lost);
    loss := 100 * lost / st.Sent;
  end;
  Result := GradeOfVals(Seg, loss, st.Avg, st.Jitter);
end;

function FGroup(F: TLqFault): Integer;
begin
  case F of
    lfLan, lfLanSlow: Result := 0;
    lfIsp, lfIspSlow: Result := 1;
    lfNet, lfNetSlow: Result := 2;
  else
    Result := -1;
  end;
end;

function TLineQual.Events: TLqEvents;
var
  med: array[TLqSeg] of Double;
  sg: TLqSeg;
  i, gap: Integer;
  f, cur: TLqFault;
  e: TLqEvent;
  x: TLqSample;
  lanSlow, ispSlow, netSlow: Boolean;

  procedure Flush;
  begin
    if (cur <> lfNone) and (e.Count >= 2) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := e;
    end;
    cur := lfNone;
  end;

begin
  Result := nil;
  for sg := Low(TLqSeg) to High(TLqSeg) do
    med[sg] := Stat(sg).MinMs;   // mức nền = nhỏ nhất (đường không tải)
  for sg := Low(TLqSeg) to High(TLqSeg) do
    if Stat(sg).Got > 0 then
      med[sg] := (med[sg] + Stat(sg).Avg) / 2;
  cur := lfNone;
  gap := 0;
  e := Default(TLqEvent);
  for i := 0 to Count - 1 do
  begin
    x := Samples[i];
    lanSlow := (x.Ms[lsLan] >= 0) and (x.Ms[lsLan] > med[lsLan] + 50) and (x.Ms[lsLan] > 3 * med[lsLan]);
    netSlow := (x.Ms[lsNet] >= 0) and (x.Ms[lsNet] > med[lsNet] + 80) and (x.Ms[lsNet] > 2 * med[lsNet]);
    ispSlow := netSlow and (x.Ms[lsIsp] >= 0) and (x.Ms[lsIsp] > med[lsIsp] + 60);
    if x.Ms[lsLan] = LQ_LOST then
      f := lfLan
    else if (x.Ms[lsNet] = LQ_LOST) and (x.Ms[lsIsp] = LQ_LOST) then
      f := lfIsp
    else if x.Ms[lsNet] = LQ_LOST then
      f := lfNet
    else if lanSlow then
      f := lfLanSlow
    else if ispSlow then
      f := lfIspSlow
    else if netSlow then
      f := lfNetSlow
    else
      f := lfNone;
    if f = lfNone then
    begin
      if cur <> lfNone then
      begin
        Inc(gap);
        if gap > 1 then
          Flush;
      end;
      Continue;
    end;
    if (cur <> lfNone) and (FGroup(f) = FGroup(cur)) then
    begin
      gap := 0;
      e.EndT := x.T + IntervalMs;
      Inc(e.Count);
      if f in [lfLan, lfIsp, lfNet] then
      begin
        e.Fault := f;   // có mất gói thì ghi là gián đoạn
        cur := f;
      end;
    end
    else
    begin
      Flush;
      cur := f;
      gap := 0;
      e.Fault := f;
      e.StartT := x.T;
      e.EndT := x.T + IntervalMs;
      e.Count := 1;
    end;
  end;
  Flush;
end;

function TLineQual.Buckets(N: Integer): TLqBuckets;
var
  t0, t1, span: Int64;
  i, b: Integer;
  sg: TLqSeg;
  sent, lost: array of array[TLqSeg] of Integer;
  sum: array of array[TLqSeg] of Double;
  loss: Double;
begin
  Result := nil;
  if (Count = 0) or (N < 1) then
    Exit;
  t0 := Samples[0].T;
  t1 := Samples[Count - 1].T + IntervalMs;
  span := Max(1, t1 - t0);
  N := Min(N, Count);
  SetLength(Result, N);
  SetLength(sent, N);
  SetLength(lost, N);
  SetLength(sum, N);
  for b := 0 to N - 1 do
  begin
    Result[b].T0 := t0 + span * b div N;
    Result[b].T1 := t0 + span * (b + 1) div N;
    for sg := Low(TLqSeg) to High(TLqSeg) do
    begin
      sent[b][sg] := 0;
      lost[b][sg] := 0;
      sum[b][sg] := 0;
    end;
  end;
  for i := 0 to Count - 1 do
  begin
    b := Min(N - 1, Integer((Samples[i].T - t0) * N div span));
    for sg := Low(TLqSeg) to High(TLqSeg) do
      if Samples[i].Ms[sg] <> LQ_NONE then
      begin
        Inc(sent[b][sg]);
        if Samples[i].Ms[sg] < 0 then
          Inc(lost[b][sg])
        else
          sum[b][sg] := sum[b][sg] + Samples[i].Ms[sg];
      end;
  end;
  for b := 0 to N - 1 do
    for sg := Low(TLqSeg) to High(TLqSeg) do
    begin
      if sent[b][sg] = 0 then
      begin
        Result[b].Level[sg] := -1;
        Result[b].Avg[sg] := -1;
        Continue;
      end;
      loss := 100 * lost[b][sg] / sent[b][sg];
      if lost[b][sg] < sent[b][sg] then
        Result[b].Avg[sg] := sum[b][sg] / (sent[b][sg] - lost[b][sg])
      else
        Result[b].Avg[sg] := -1;
      if loss >= 50 then
        Result[b].Level[sg] := 3
      else
        Result[b].Level[sg] := GradeOfVals(sg, loss, Max(0, Result[b].Avg[sg]), 0);
    end;
end;

function TLineQual.Verdict(out Advice: string): string;
var
  ev: TLqEvents;
  i: Integer;
  bad: array[TLqFault] of Integer;
  dur: array[TLqFault] of Int64;
  f, top: TLqFault;
  grp: array[0..2] of Integer;
  g: array[TLqSeg] of Integer;
  stI, stN: TLqStat;
  outages: Integer;
  outMs: Int64;
begin
  Advice := '';
  if Count = 0 then
    Exit(_('Chưa có số liệu – bấm BẮT ĐẦU ĐO.'));
  ev := Events;
  for f := Low(TLqFault) to High(TLqFault) do
  begin
    bad[f] := 0;
    dur[f] := 0;
  end;
  outages := 0;
  outMs := 0;
  for i := 0 to High(ev) do
  begin
    Inc(bad[ev[i].Fault], ev[i].Count);
    Inc(dur[ev[i].Fault], ev[i].EndT - ev[i].StartT);
    if ev[i].Fault in [lfLan, lfIsp, lfNet] then
    begin
      Inc(outages);
      Inc(outMs, ev[i].EndT - ev[i].StartT);
    end;
  end;
  grp[0] := bad[lfLan] + bad[lfLanSlow];
  grp[1] := bad[lfIsp] + bad[lfIspSlow];
  grp[2] := bad[lfNet] + bad[lfNetSlow];
  g[lsLan] := Grade(lsLan);
  g[lsIsp] := Grade(lsIsp);
  g[lsNet] := Grade(lsNet);
  if Length(ev) > 0 then
  begin
    if (grp[0] >= grp[1]) and (grp[0] >= grp[2]) then
      top := lfLan
    else if grp[1] >= grp[2] then
      top := lfIsp
    else
      top := lfNet;
    if outages > 0 then
      Result := Format(_('%d lần gián đoạn, tổng %s.'), [outages, LqDurText(outMs)]) + ' '
    else
      Result := Format(_('%d lần trễ tăng vọt.'), [Length(ev)]) + ' ';
    case top of
      lfLan: Result := Result + _('Nguyên nhân chính: trong mạng nội bộ (máy này → router).');
      lfIsp: Result := Result + _('Nguyên nhân chính: đường truy nhập nhà mạng (router → nhà mạng); mạng nội bộ vẫn tốt.');
    else
      Result := Result + _('Nguyên nhân chính: phía Internet (sau nhà mạng); mạng nội bộ và đường tới nhà mạng vẫn tốt.');
    end;
    Advice := FaultAdvice(top);
    Exit;
  end;
  if g[lsLan] = 2 then
  begin
    Result := _('Mạng nội bộ chất lượng kém (trễ / dao động / mất gói tới router cao).');
    Advice := FaultAdvice(lfLan);
  end
  else if (g[lsNet] = 2) and (g[lsIsp] = 2) then
  begin
    Result := _('Đường truy nhập nhà mạng chất lượng kém; mạng nội bộ vẫn tốt.');
    Advice := FaultAdvice(lfIsp);
  end
  else if g[lsNet] = 2 then
  begin
    Result := _('Internet chất lượng kém dù đường tới nhà mạng vẫn tốt.');
    Advice := FaultAdvice(lfNet);
  end
  else if (g[lsLan] <= 0) and (g[lsNet] <= 0) then
    Result := _('Đường truyền tốt: trễ thấp, ổn định, không mất gói đáng kể.')
  else
    Result := _('Đường truyền dùng được, có lúc trễ / dao động cao.');
  stI := Stat(lsIsp);
  stN := Stat(lsNet);
  if (stI.Sent > 0) and (LossPct(stI) >= 3) and (LossPct(stN) < 1) then
    Advice := Trim(Advice + ' ' + _('Hop nhà mạng không trả lời một số lần ping trong khi Internet vẫn tốt: router nhà mạng ưu tiên chuyển gói hơn trả lời ping (giới hạn ICMP) – không phải lỗi.'));
end;

function MsStr(V: Double): string;
begin
  if V < 1 then
    Result := '< 1 ms'  {noi18n}
  else
    Result := FormatFloat('0', V) + ' ms';  {noi18n}
end;

function GradeText(G: Integer): string;
begin
  case G of
    0: Result := _('Tốt');
    1: Result := _('Trung bình');
    2: Result := _('Kém');
  else
    Result := _('Không đo');
  end;
end;

function TLineQual.ToText: string;
var
  sl: TStringList;
  sg: TLqSeg;
  st: TLqStat;
  ev: TLqEvents;
  i: Integer;
  adv: string;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Chất lượng đường truyền') + ' – ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', Started) + ' · ' +
      LqDurText(DurationMs) + IfThen(Label_ <> '', ' · ' + Label_));
    sl.Add('');
    for sg := Low(TLqSeg) to High(TLqSeg) do
    begin
      st := Stat(sg);
      if Targets[sg].Host = '' then
      begin
        sl.Add(PadU(SegName(sg), 32) + _('không đo (không tìm thấy đích)'));
        Continue;
      end;
      sl.Add(PadU(SegName(sg), 32) + Targets[sg].Host + IfThen(Targets[sg].Port > 0, ' (TCP)', ''));  {noi18n}
      if st.Got > 0 then
        sl.Add('    ' + Format(_('trễ TB %s · nhỏ nhất %s · lớn nhất %s · P95 %s · jitter %s · mất %s%% (%d/%d) · %s'),
          [MsStr(st.Avg), MsStr(st.MinMs), MsStr(st.MaxMs), MsStr(st.P95), MsStr(st.Jitter),
           FormatFloat('0.0', LossPct(st)), st.Sent - st.Got, st.Sent, GradeText(Grade(sg))]))
      else if st.Sent > 0 then
        sl.Add('    ' + Format(_('không trả lời (%d lần)'), [st.Sent]));
    end;
    ev := Events;
    sl.Add('');
    if Length(ev) = 0 then
      sl.Add(_('Không có sự cố.'))
    else
    begin
      sl.Add(Format(_('Sự cố (%d):'), [Length(ev)]));
      for i := 0 to High(ev) do
        sl.Add(Format('  %s  %-10s %s', [FormatDateTime('hh:nn:ss', IncMilliSecond(Started, ev[i].StartT)),  {noi18n}
          LqDurText(ev[i].EndT - ev[i].StartT), FaultName(ev[i].Fault)]));
    end;
    sl.Add('');
    sl.Add(_('Kết luận: ') + Verdict(adv));
    if adv <> '' then
      sl.Add(_('Nên làm: ') + adv);
    if ViaTcp then
      sl.Add(_('Ghi chú: hệ thống không cho gửi ping – đo bằng thời gian bắt tay TCP.'));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function TLineQual.ToJson: string;
var
  jo, jt, js: TJSONObject;
  ja, jsm, row: TJSONArray;
  sg: TLqSeg;
  st: TLqStat;
  i: Integer;
  ev: TLqEvents;
  adv: string;
begin
  jo := TJSONObject.Create;
  try
    jo.Add('kind', 'linequal');  {noi18n}
    jo.Add('v', 1);  {noi18n}
    jo.Add('started', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Started));  {noi18n}
    jo.Add('intervalMs', IntervalMs);  {noi18n}
    jo.Add('durationMs', DurationMs);  {noi18n}
    jo.Add('label', Label_);  {noi18n}
    jo.Add('viaTcp', ViaTcp);  {noi18n}
    ja := TJSONArray.Create;
    for sg := Low(TLqSeg) to High(TLqSeg) do
    begin
      jt := TJSONObject.Create;
      jt.Add('seg', SEG_KEYS[sg]);  {noi18n}
      jt.Add('name', SegName(sg));  {noi18n}
      jt.Add('host', Targets[sg].Host);  {noi18n}
      jt.Add('ip', IfThen(Targets[sg].Ip <> 0, IpToStr(Targets[sg].Ip), ''));  {noi18n}
      jt.Add('port', Targets[sg].Port);  {noi18n}
      jt.Add('note', Targets[sg].Note);  {noi18n}
      st := Stat(sg);
      js := TJSONObject.Create;
      js.Add('sent', st.Sent);  {noi18n}
      js.Add('received', st.Got);  {noi18n}
      js.Add('lossPct', RoundTo(LossPct(st), -2));  {noi18n}
      js.Add('avgMs', RoundTo(st.Avg, -1));  {noi18n}
      js.Add('minMs', RoundTo(st.MinMs, -1));  {noi18n}
      js.Add('maxMs', RoundTo(st.MaxMs, -1));  {noi18n}
      js.Add('p95Ms', RoundTo(st.P95, -1));  {noi18n}
      js.Add('jitterMs', RoundTo(st.Jitter, -2));  {noi18n}
      js.Add('grade', Grade(sg));  {noi18n}
      jt.Add('stats', js);  {noi18n}
      ja.Add(jt);
    end;
    jo.Add('segments', ja);  {noi18n}
    ev := Events;
    ja := TJSONArray.Create;
    for i := 0 to High(ev) do
    begin
      jt := TJSONObject.Create;
      jt.Add('at', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', IncMilliSecond(Started, ev[i].StartT)));  {noi18n}
      jt.Add('durationMs', ev[i].EndT - ev[i].StartT);  {noi18n}
      jt.Add('fault', FaultName(ev[i].Fault));  {noi18n}
      jt.Add('faultCode', Ord(ev[i].Fault));  {noi18n}
      ja.Add(jt);
    end;
    jo.Add('events', ja);  {noi18n}
    jo.Add('verdict', Verdict(adv));  {noi18n}
    jo.Add('advice', adv);  {noi18n}
    jsm := TJSONArray.Create;
    for i := 0 to Count - 1 do
    begin
      row := TJSONArray.Create;
      row.Add(Samples[i].T);
      for sg := Low(TLqSeg) to High(TLqSeg) do
        row.Add(Integer(Samples[i].Ms[sg]));
      jsm.Add(row);
    end;
    jo.Add('samples', jsm);  {noi18n}
    Result := jo.AsJSON;
  finally
    jo.Free;
  end;
end;

function TLineQual.FromJson(const S: string; out Err: string): Boolean;
var
  d: TJSONData;
  jo, jt: TJSONObject;
  ja, row: TJSONArray;
  i: Integer;
  sg: TLqSeg;
  x: TLqSample;
begin
  Result := False;
  Err := '';
  try
    d := GetJSON(S);
  except
    on E: Exception do
    begin
      Err := E.Message;
      Exit;
    end;
  end;
  try
    if not (d is TJSONObject) or (TJSONObject(d).Get('kind', '') <> 'linequal') then  {noi18n}
    begin
      Err := _('Không phải tệp kết quả đo chất lượng đường truyền.');
      Exit;
    end;
    jo := TJSONObject(d);
    Clear;
    Started := ScanDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', jo.Get('started', '2000-01-01T00:00:00'));  {noi18n}
    IntervalMs := jo.Get('intervalMs', 1000);  {noi18n}
    Label_ := jo.Get('label', '');  {noi18n}
    ViaTcp := jo.Get('viaTcp', False);  {noi18n}
    ja := jo.Get('segments', TJSONArray(nil));  {noi18n}
    if ja <> nil then
      for i := 0 to Min(2, ja.Count - 1) do
      begin
        jt := ja.Objects[i];
        sg := TLqSeg(i);
        Targets[sg].Host := jt.Get('host', '');  {noi18n}
        StrToIp(jt.Get('ip', ''), Targets[sg].Ip);  {noi18n}
        Targets[sg].Port := jt.Get('port', 0);  {noi18n}
        Targets[sg].Note := jt.Get('note', '');  {noi18n}
      end;
    ja := jo.Get('samples', TJSONArray(nil));  {noi18n}
    if ja <> nil then
    begin
      SetLength(Samples, ja.Count);
      for i := 0 to ja.Count - 1 do
      begin
        row := ja.Arrays[i];
        if row.Count < 4 then
          Continue;
        x.T := row.Int64s[0];
        for sg := Low(TLqSeg) to High(TLqSeg) do
          x.Ms[sg] := row.Integers[Ord(sg) + 1];
        AddSample(x);
      end;
    end;
    Result := True;
  finally
    d.Free;
  end;
end;

const
  LVL_COLOR: array[-1..3] of string = ('#E2E8F0', '#3E8C66', '#F59E0B', '#EA580C', '#DC2626');  {noi18n}

function TLineQual.TimelineSvg(W: Integer): string;
var
  bk: TLqBuckets;
  n, i, lx, cw, y, h, chartH, chartY: Integer;
  sg: TLqSeg;
  bw, maxMs, px, py: Double;
  sb, pts: string;
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  bk := Buckets(120);
  n := Length(bk);
  lx := 150;
  cw := W - lx - 10;
  h := 22;
  chartY := 3 * (h + 6) + 10;
  chartH := 90;
  sb := Format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Exo 2,system-ui,sans-serif" font-size="12">',  {noi18n}
    [W, chartY + chartH + 24, W, chartY + chartH + 24]);
  if n = 0 then
    Exit(sb + '</svg>');  {noi18n}
  bw := cw / n;
  y := 0;
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    sb := sb + Format('<text x="0" y="%d" fill="#334155">%s</text>', [y + 15, HE(SegShort(sg))]);  {noi18n}
    for i := 0 to n - 1 do
      sb := sb + Format('<rect x="%s" y="%d" width="%s" height="%d" fill="%s"/>',  {noi18n}
        [FormatFloat('0.#', lx + i * bw, fs), y, FormatFloat('0.##', bw + 0.4, fs), h, LVL_COLOR[bk[i].Level[sg]]]);
    Inc(y, h + 6);
  end;
  { đường độ trễ Internet + mạng nội bộ }
  maxMs := 10;
  for i := 0 to n - 1 do
    for sg := Low(TLqSeg) to High(TLqSeg) do
      maxMs := Max(maxMs, bk[i].Avg[sg]);
  sb := sb + Format('<rect x="%d" y="%d" width="%d" height="%d" fill="#F8FAFC" stroke="#E2E8F0"/>', [lx, chartY, cw, chartH]);  {noi18n}
  sb := sb + Format('<text x="0" y="%d" fill="#334155">%s</text>', [chartY + 14, HE(_('Độ trễ (ms)'))]);  {noi18n}
  sb := sb + Format('<text x="%d" y="%d" fill="#64748B" text-anchor="end" font-size="10">%s</text>', [lx - 4, chartY + 10, FormatFloat('0', maxMs)]);  {noi18n}
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    pts := '';
    for i := 0 to n - 1 do
      if bk[i].Avg[sg] >= 0 then
      begin
        px := lx + (i + 0.5) * bw;
        py := chartY + chartH - bk[i].Avg[sg] / maxMs * (chartH - 4);
        pts := pts + FormatFloat('0.#', px, fs) + ',' + FormatFloat('0.#', py, fs) + ' ';
      end;
    if pts <> '' then
      sb := sb + Format('<polyline fill="none" stroke="%s" stroke-width="1.6" points="%s"/>',  {noi18n}
        [IfThen(sg = lsLan, '#3d9bff', IfThen(sg = lsIsp, '#A855F7', '#0F172A')), Trim(pts)]);  {noi18n}
  end;
  { trục thời gian }
  for i := 0 to 4 do
    sb := sb + Format('<text x="%s" y="%d" fill="#64748B" font-size="10" text-anchor="%s">%s</text>',  {noi18n}
      [FormatFloat('0', lx + cw * i / 4, fs), chartY + chartH + 16, IfThen(i = 0, 'start', IfThen(i = 4, 'end', 'middle')),  {noi18n}
       FormatDateTime('dd"/"mm hh:nn', IncMilliSecond(Started, bk[0].T0 + (bk[n - 1].T1 - bk[0].T0) * i div 4))]);
  Result := sb + '</svg>';  {noi18n}
end;

function TLineQual.ReportDoc(Clean: Boolean; const Org: string; const Author: string): TReportDoc;
var
  b: TRBlock;
  sg: TLqSeg;
  st: TLqStat;
  ev: TLqEvents;
  i, g, outages, stl: Integer;
  adv, vd: string;
  stN: TLqStat;
begin
  Result := NewReportDoc(_('Báo cáo chất lượng đường truyền'), IfThen(Label_ <> '', Label_ + ' · ', '') +
    LqDurText(DurationMs), Started, Clean, Org, Author,
    _('Jitter theo bộ ước lượng RFC 3550; ngưỡng tham khảo ITU-T G.114 (thoại ≤ 150 ms một chiều).'));
  ev := Events;
  outages := 0;
  for i := 0 to High(ev) do
    if ev[i].Fault in [lfLan, lfIsp, lfNet] then
      Inc(outages);
  stN := Stat(lsNet);
  AddKpis(Result, [LqDurText(DurationMs), IntToStr(outages), FormatFloat('0.0', LossPct(stN)) + '%', MsStr(stN.Avg),
    MsStr(stN.Jitter)],
    [_('Thời gian đo'), _('Lần gián đoạn'), _('Mất gói (Internet)'), _('Trễ TB (Internet)'), _('Jitter (Internet)')],
    [RS_NORMAL, IfThen(outages > 0, RS_DANGER, RS_OK), IfThen(LossPct(stN) >= 1, RS_WARN, RS_OK), RS_NORMAL, RS_NORMAL]);
  vd := Verdict(adv);
  g := Max(Grade(lsLan), Grade(lsNet));
  if (outages > 0) or (g = 2) then
    stl := RS_DANGER
  else if (Length(ev) > 0) or (g = 1) then
    stl := RS_WARN
  else
    stl := RS_OK;
  AddPara(Result, vd, stl);
  if adv <> '' then
    AddPara(Result, adv, RS_NORMAL);
  AddHeading(Result, _('Ba chặng đo'));
  b := NewTable([_('Chặng'), _('Đích'), _('Trễ TB'), _('Nhỏ nhất – lớn nhất'), 'P95', 'Jitter', _('Mất gói'), _('Đánh giá')],  {noi18n}
    [20, 17, 9, 14, 8, 9, 11, 12]);
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    st := Stat(sg);
    g := Grade(sg);
    if st.Got > 0 then
      AddRow(b, [Cell(SegName(sg), RS_BOLD), Cell(Targets[sg].Host, RS_MONO, Targets[sg].Note), Cell(MsStr(st.Avg)),
        Cell(MsStr(st.MinMs) + ' – ' + MsStr(st.MaxMs)), Cell(MsStr(st.P95)), Cell(MsStr(st.Jitter)),
        Cell(FormatFloat('0.0', LossPct(st)) + '%', IfThen(LossPct(st) >= 1, RS_WARN, RS_NORMAL), Format('%d/%d', [st.Sent - st.Got, st.Sent])),  {noi18n}
        Cell(GradeText(g), IfThen(g = 0, RS_OK, IfThen(g = 1, RS_WARN, RS_DANGER)))])
    else
      AddRow(b, [Cell(SegName(sg), RS_BOLD), Cell(IfThen(Targets[sg].Host <> '', Targets[sg].Host, '–'), RS_MONO, Targets[sg].Note),
        Cell('–'), Cell('–'), Cell('–'), Cell('–'), Cell(IfThen(st.Sent > 0, '100%', '–')), Cell(GradeText(IfThen(st.Sent > 0, 2, -1)), RS_MUTED)]);  {noi18n}
  end;
  AddBlock(Result, b);
  AddHeading(Result, _('Dòng thời gian'));
  AddSvg(Result, TimelineSvg);
  AddPara(Result, _('Màu ô: xanh tốt · vàng trung bình · cam kém · đỏ mất kết nối · xám không đo. Đường: xanh dương mạng nội bộ, tím nhà mạng, đen Internet.'));
  AddHeading(Result, Format(_('Sự cố (%d)'), [Length(ev)]));
  if Length(ev) = 0 then
    AddPara(Result, _('Không có sự cố trong thời gian đo.'))
  else
  begin
    b := NewTable([_('Lúc'), _('Kéo dài'), _('Vấn đề'), _('Khoanh vùng')], [16, 12, 32, 40]);
    for i := 0 to High(ev) do
      AddRow(b, [Cell(FormatDateTime('dd"/"mm hh:nn:ss', IncMilliSecond(Started, ev[i].StartT)), RS_MONO),
        Cell(LqDurText(ev[i].EndT - ev[i].StartT)),
        Cell(FaultName(ev[i].Fault), IfThen(ev[i].Fault in [lfLan, lfIsp, lfNet], RS_DANGER, RS_WARN)),
        Cell(FaultAdvice(ev[i].Fault), RS_MUTED)]);
    AddBlock(Result, b);
  end;
  if ViaTcp then
    AddPara(Result, _('Ghi chú: hệ thống không cho gửi ping – đo bằng thời gian bắt tay TCP.'));
end;

{ ---------------------------------------------------------------- luồng nền }

constructor TLqThread.Create(Q: TLineQual; DurationSec: Integer);
begin
  FLock := TCriticalSection.Create;
  FQ := Q;
  FDurationSec := DurationSec;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TLqThread.Destroy;
begin
  FStop := True;
  inherited Destroy;   // chờ Execute xong
  FQ.Free;
  FLock.Free;
end;

procedure TLqThread.RequestStop;
begin
  FStop := True;
end;

function TLqThread.Version: Integer;
begin
  Result := InterLockedExchangeAdd(FVersion, 0);
end;

function TLqThread.Phase: string;
begin
  FLock.Enter;
  try
    Result := FPhase;
  finally
    FLock.Leave;
  end;
end;

function TLqThread.Snapshot: TLineQual;
begin
  FLock.Enter;
  try
    Result := FQ.Clone;
  finally
    FLock.Leave;
  end;
end;

procedure TLqThread.SaveNow;
var
  js: string;
begin
  if not AutoSave then
    Exit;
  FLock.Enter;
  try
    js := FQ.ToJson;
  finally
    FLock.Leave;
  end;
  try
    ForceDirectories(ExtractFileDir(FileName));
    WriteText(FileName, js);
  except
  end;
  FLastSave := GetTickCount64;
end;

procedure TLqThread.Execute;
var
  q: TLineQual;
  t0, tNext: QWord;
  x: TLqSample;
  tg: array[TLqSeg] of TLqTarget;
  tcp: Boolean;
  sg: TLqSeg;
  th: array[TLqSeg] of TProbeThread;
  started: TDateTime;

  procedure SetPhase(const M: string);
  begin
    FLock.Enter;
    try
      FPhase := M;
    finally
      FLock.Leave;
    end;
    InterLockedIncrement(FVersion);
  end;

begin
  if FileName = '' then
    FileName := IncludeTrailingPathDelimiter(LineQualDir) + 'lq-' + FormatDateTime('yyyymmdd"-"hhnnss', Now) + '.json';  {noi18n}
  q := TLineQual.Create;
  try
    FLock.Enter;
    try
      q.Targets := FQ.Targets;
    finally
      FLock.Leave;
    end;
    if (q.Targets[lsLan].Host = '') or (q.Targets[lsIsp].Host = '') or (q.Targets[lsNet].Host = '') then
    begin
      SetPhase(_('Đang tìm router và hop nhà mạng…'));
      q.Detect(nil, @FStop);
    end;
    started := Now;
    FLock.Enter;
    try
      FQ.Targets := q.Targets;
      FQ.Started := started;
      FQ.Samples := nil;
      FQ.Count := 0;
    finally
      FLock.Leave;
    end;
    SetPhase(_('Đang đo…'));
    t0 := GetTickCount64;
    FLastSave := t0;
    while not FStop and not Terminated do
    begin
      tNext := GetTickCount64 + QWord(Max(200, FQ.IntervalMs));
      FLock.Enter;
      try
        tg := FQ.Targets;
      finally
        FLock.Leave;
      end;
      x := Default(TLqSample);
      x.T := MilliSecondsBetween(Now, started);
      tcp := False;
      for sg := Low(TLqSeg) to High(TLqSeg) do
      begin
        th[sg] := TProbeThread.Create(True);
        th[sg].FreeOnTerminate := False;
        th[sg].T := tg[sg];
        th[sg].Start;
      end;
      for sg := Low(TLqSeg) to High(TLqSeg) do
      begin
        th[sg].WaitFor;
        x.Ms[sg] := Min(High(SmallInt), th[sg].R);
        tg[sg] := th[sg].T;
        tcp := tcp or th[sg].Tcp;
        th[sg].Free;
      end;
      FLock.Enter;
      try
        FQ.Targets := tg;
        FQ.ViaTcp := FQ.ViaTcp or tcp;
        FQ.AddSample(x);
      finally
        FLock.Leave;
      end;
      InterLockedIncrement(FVersion);
      if (FDurationSec > 0) and (GetTickCount64 - t0 >= QWord(FDurationSec) * 1000) then
        Break;
      if GetTickCount64 - FLastSave >= 60000 then
        SaveNow;
      while not FStop and (GetTickCount64 < tNext) do
        Sleep(50);
    end;
  finally
    q.Free;
  end;
  SaveNow;
  SetPhase(_('Đã dừng'));
end;

function RunLineQualSync(Q: TLineQual; DurationSec: Integer; Emit: TEmitProc; Stop: PBoolean): Boolean;
var
  t0, tNext: QWord;
  sg: TLqSeg;
  lastSay: QWord;
  ln: string;
  x: TLqSample;
begin
  Result := False;
  Q.Detect(Emit, Stop);
  for sg := Low(TLqSeg) to High(TLqSeg) do
    if Assigned(Emit) then
      Emit(PadU(SegName(sg), 32) + IfThen(Q.Targets[sg].Host <> '', Q.Targets[sg].Host, '–') +
        IfThen(Q.Targets[sg].Note <> '', ' (' + Q.Targets[sg].Note + ')', ''));
  if (Q.Targets[lsLan].Ip = 0) and (Q.Targets[lsIsp].Ip = 0) and (Q.Targets[lsNet].Ip = 0) then
    Exit;
  Q.Started := Now;
  Q.Samples := nil;
  Q.Count := 0;
  t0 := GetTickCount64;
  lastSay := t0;
  while not ((Stop <> nil) and Stop^) do
  begin
    tNext := GetTickCount64 + QWord(Max(200, Q.IntervalMs));
    Q.ProbeOnce;
    if Assigned(Emit) and (GetTickCount64 - lastSay >= 10000) then
    begin
      lastSay := GetTickCount64;
      x := Q.Samples[Q.Count - 1];
      ln := Format('… %d/%d s', [(GetTickCount64 - t0) div 1000, DurationSec]);  {noi18n}
      for sg := Low(TLqSeg) to High(TLqSeg) do
        if x.Ms[sg] <> LQ_NONE then
          ln := ln + ' · ' + SegShort(sg) + ' ' + IfThen(x.Ms[sg] < 0, _('mất'), IntToStr(x.Ms[sg]) + ' ms');  {noi18n}
      Emit(ln);
    end;
    if GetTickCount64 - t0 >= QWord(DurationSec) * 1000 then
      Break;
    while not ((Stop <> nil) and Stop^) and (GetTickCount64 < tNext) do
      Sleep(20);
  end;
  Result := Q.Count > 0;
end;

function DemoLineQual: TLineQual;
var
  i: Integer;
  x: TLqSample;
  seed: LongWord;

  function Rnd(N: Integer): Integer;
  begin
    seed := seed * 1103515245 + 12345;
    Result := (seed shr 16) mod LongWord(N);
  end;

begin
  Result := TLineQual.Create;
  seed := 7;
  Result.Started := IncMinute(Now, -15);
  Result.IntervalMs := 1000;
  Result.Label_ := _('Văn phòng – sau khi thay modem');
  Result.Targets[lsLan].Host := '192.168.1.1';  {noi18n}
  StrToIp('192.168.1.1', Result.Targets[lsLan].Ip);  {noi18n}
  Result.Targets[lsLan].Note := _('gateway của máy này');
  Result.Targets[lsIsp].Host := '203.0.113.1';  {noi18n}
  StrToIp('203.0.113.1', Result.Targets[lsIsp].Ip);  {noi18n}
  Result.Targets[lsIsp].Note := Format(_('tự tìm qua traceroute (hop %d)'), [2]);
  Result.Targets[lsNet].Host := '1.1.1.1';  {noi18n}
  StrToIp('1.1.1.1', Result.Targets[lsNet].Ip);  {noi18n}
  for i := 0 to 899 do
  begin
    x.T := i * 1000;
    x.Ms[lsLan] := 1 + Rnd(3);
    x.Ms[lsIsp] := 6 + Rnd(4);
    x.Ms[lsNet] := 24 + Rnd(7);
    if (i >= 300) and (i < 312) then
    begin
      x.Ms[lsLan] := 60 + Rnd(80);   // Wi-Fi chập chờn
      x.Ms[lsIsp] := x.Ms[lsLan] + 6;
      x.Ms[lsNet] := x.Ms[lsLan] + 25;
      if Rnd(4) = 0 then
        x.Ms[lsLan] := LQ_LOST;
    end;
    if (i >= 600) and (i < 638) then
    begin
      x.Ms[lsIsp] := LQ_LOST;        // nhà mạng gián đoạn
      x.Ms[lsNet] := LQ_LOST;
    end;
    if (Rnd(40) = 0) and (x.Ms[lsIsp] >= 0) then
      x.Ms[lsIsp] := LQ_LOST;        // giới hạn ICMP ở router nhà mạng
    Result.AddSample(x);
  end;
end;

end.
