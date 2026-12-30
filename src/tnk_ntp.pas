{ tNetKit – Lệch giờ & NTP (lõi, không LCL): gửi gói NTP client (RFC 5905 – mode 3, UDP 123) tới một / nhiều đích,
  tính offset θ = ((T2 − T1) + (T3 − T4)) / 2 và độ trễ δ = (T4 − T1) − (T3 − T2) (RFC 5905 §8), đọc stratum, refid,
  leap indicator, root delay / root dispersion. Đối chiếu nguồn tham chiếu công cộng (mặc định pool.ntp.org ·
  time.cloudflare.com – người dùng đổi được) để biết MÁY NÀY lệch bao nhiêu; lệch của thiết bị so với giờ chuẩn
  = θ(thiết bị) − θ(tham chiếu).

  Ngưỡng có nguồn (ghi cả trong hướng dẫn):
  · 128 ms – STEPT của RFC 5905 (Phụ lục A.5): lệch hơn mức này phần mềm NTP sẽ "nhảy" đồng hồ thay vì chỉnh dần.
  · 30 giây – bước thời gian của mã OTP (TOTP, RFC 6238 §5.2): lệch hơn một bước là mã xác thực 2 lớp hay báo sai.
  · 5 phút – độ lệch tối đa Kerberos chấp nhận (RFC 4120 §1.6 "clock skew"; Microsoft: chính sách
    "Maximum tolerance for computer clock synchronization" mặc định 5 phút) – quá mức này đăng nhập domain hỏng.
  · 1000 giây – PANICT của RFC 5905: ntpd mặc định từ chối tự chỉnh khi lệch quá mức này.
  · root distance (root delay / 2 + root dispersion) > 1,5 giây – MAXDIST của RFC 5905: nguồn không đủ tin cậy.
  · stratum 16 hoặc leap indicator = 3 – máy chủ chưa đồng bộ (RFC 5905 §7.3).
  Gói NTP là thăm dò nhẹ (48 byte, một gói / đích / lần đo); đích người dùng nhập theo CheckScope, mỗi lần đo ghi audit.log.
  Nguồn tham chiếu công cộng không coi là "quét" (giống tra DNS) nhưng vẫn ghi audit.log. }
unit tnk_ntp;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, jsonparser, tnk_types, tnk_net, tnk_watch;

const
  NTP_PORT = 123;
  NTP_STEPT = 0.128;          // RFC 5905 Phụ lục A.5 – ngưỡng nhảy đồng hồ
  NTP_TOTP_STEP = 30;         // RFC 6238 §5.2 – bước thời gian OTP
  NTP_KRB_SKEW = 300;         // RFC 4120 §1.6 / Microsoft Kerberos – 5 phút
  NTP_PANICT = 1000;          // RFC 5905 Phụ lục A.5 – ngưỡng "hoảng" của ntpd
  NTP_MAXDIST = 1.5;          // RFC 5905 Phụ lục A.5 – khoảng cách gốc tối đa
  NTP_DEF_REFS = 'pool.ntp.org, time.cloudflare.com';  {noi18n}
  NTP_DEF_THRESHOLD = 30;     // giây – ngưỡng cảnh báo mặc định (TOTP)
  NTP_SWEEP_MAX = 1024;       // tối đa số thiết bị thăm dò một lượt

type
  TNtpResult = record
    Target: string;            // như người dùng nhập (tên / IP)
    Ip: string;
    Port: Word;
    IsRef: Boolean;            // nguồn tham chiếu công cộng
    Ok: Boolean;
    Err: string;
    Offset: Double;            // θ giây (máy chủ − máy này); dương = máy này chậm hơn máy chủ
    Delay: Double;             // δ giây (khứ hồi trừ thời gian xử lý của máy chủ)
    Skew: Double;              // lệch so với giờ chuẩn (θ − θ tham chiếu); chỉ có khi HasSkew
    HasSkew: Boolean;
    Stratum, Leap, Version, Poll, Precision: Integer;
    RefId: string;
    RootDelay, RootDisp: Double;
    RefTime: TDateTime;        // lần máy chủ đồng bộ gần nhất (UTC)
    When: TDateTime;
    Level: Integer;            // 0 tốt · 1 chú ý · 2 nghiêm trọng (chưa đồng bộ / vượt ngưỡng)
    Note: string;              // nhận xét ngắn
  end;
  TNtpResults = array of TNtpResult;

  { kết quả một lượt đo: tham chiếu + đích }
  TNtpRun = record
    When: TDateTime;
    Refs: TNtpResults;
    Targets: TNtpResults;
    LocalOk: Boolean;          // đo được máy này so với tham chiếu
    LocalOffset: Double;       // trung vị θ của các tham chiếu: dương = máy này chậm
    Threshold: Double;
  end;

  { cấu hình & sổ cảnh báo – ntp.json }
  TNtpCfg = class
  public
    Refs: string;              // nguồn tham chiếu, cách nhau dấu phẩy
    Targets: string;           // đích theo dõi (IP / tên / dải)
    Threshold: Double;         // giây
    AutoMin: Integer;          // kiểm tra định kỳ (phút, 0 = tắt) – PRO pfSchedule
    Port: Integer;             // cổng (mặc định 123; đổi để thử với máy chủ giả)
    Last: TNtpRun;
    Alerted: TStringList;      // khoá → thời điểm cảnh báo gần nhất (Double)
    constructor Create;
    destructor Destroy; override;
    procedure Load(const FN: string);
    procedure Save(const FN: string);
  end;

function NtpFile: string;
{ giờ UTC hiện tại dạng giây kể từ 1900-01-01 (thang NTP), độ phân giải µs nếu hệ điều hành cho }
function NtpNow: Double;
{ một lần hỏi (gửi tối đa Samples gói, lấy mẫu có độ trễ nhỏ nhất – ý tưởng bộ lọc đồng hồ RFC 5905 §10) }
function NtpQuery(const Host: string; Port: Word; TimeoutMs: Integer; Samples: Integer = 3): TNtpResult;
{ thăm dò nhanh nhiều IP bằng một socket (mỗi IP một gói) – dùng cho "thiết bị nào trả lời NTP" }
function NtpSweep(const Ips: TIpArray; Port: Word; TimeoutMs: Integer; Stop: PBoolean = nil): TNtpResults;
{ đo đủ một lượt: tham chiếu (Refs) + đích (Targets – IP / tên / dải, theo CheckScope; dải dùng NtpSweep).
  Blocked = địa chỉ ngoài phạm vi (khi đó không đo đích nào). Source ghi vào audit.log (app / cli / mcp / agent). }
function NtpRunCheck(const Refs, Targets: string; Port: Word; Threshold: Double; const Source: string;
  out Blocked, Err: string; Stop: PBoolean = nil): TNtpRun;
{ đánh giá một kết quả (Level, Note) theo ngưỡng }
procedure NtpRate(var R: TNtpResult; Threshold: Double);
{ "+1,234 s" / "−12 ms" }
function NtpSecText(V: Double): string;
function LeapText(L: Integer): string;
{ Tốt / Chú ý / Nghiêm trọng }
function NtpLevelName(L: Integer): string;
{ máy này nhanh / chậm bao nhiêu – một câu }
function NtpLocalText(const Run: TNtpRun): string;
{ hậu quả của mức lệch (OTP, Kerberos, nhật ký, TLS) – các dòng "• …" }
function NtpImpactText(AbsSec: Double): string;
function NtpRunText(const Run: TNtpRun): string;
function NtpRunJson(const Run: TNtpRun): string;
{ mức nặng nhất trong lượt đo (gồm máy này) }
function NtpWorst(const Run: TNtpRun): Integer;
{ cảnh báo akNtp: đích lệch ≥ ngưỡng / chưa đồng bộ, máy này lệch ≥ ngưỡng; mỗi khoá tối đa 1 lần / 24 giờ,
  báo "đã ổn lại" khi hết lệch. Ghi sổ Cfg.Alerted. }
function BuildNtpAlerts(Cfg: TNtpCfg; const Run: TNtpRun): TAlertArray;
{ giám sát định kỳ có được chạy không (PRO pfSchedule – cùng luật lịch quét) }
function NtpAutoAllowed: Boolean;
{ bản mẫu TNK_DEMO (dải tài liệu) }
function DemoNtpRun: TNtpRun;

implementation

uses
  DateUtils, tnk_i18n, tnk_sys, tnk_sock, tnk_model, tnk_pro, tnk_dns
  {$IFDEF WINDOWS}, Windows{$ELSE}, BaseUnix, Unix{$ENDIF};

const
  { hằng kiểu Double rõ ràng: FPC tính biểu thức với hằng thực "vừa Single" (1e6, 2^32) theo độ chính xác Single }
  NTP_UNIX_DELTA: Double = 2208988800.0;   // giây từ 1900-01-01 tới 1970-01-01
  TWO32: Double = 4294967296.0;
  MICRO: Double = 1000000.0;
  HNS: Double = 10000000.0;
  FT_UNIX: Double = 11644473600.0;

function NtpFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'ntp.json';  {noi18n}
end;

{ ---------------------------------------------------------------- đồng hồ }

{$IFDEF WINDOWS}
type
  TGetPreciseFt = procedure(out Ft: TFileTime); stdcall;
var
  PreciseFt: TGetPreciseFt = nil;
  PreciseTried: Boolean = False;
{$ENDIF}

function NtpNow: Double;
{$IFDEF WINDOWS}
var
  ft: TFileTime;
  q: QWord;
  h: HMODULE;
begin
  if not PreciseTried then
  begin
    PreciseTried := True;
    h := GetModuleHandle('kernel32.dll');  {noi18n}
    if h <> 0 then
      Pointer(PreciseFt) := GetProcAddress(h, 'GetSystemTimePreciseAsFileTime');  {noi18n}
  end;
  if Assigned(PreciseFt) then
    PreciseFt(ft)
  else
    GetSystemTimeAsFileTime(ft);
  q := (QWord(ft.dwHighDateTime) shl 32) or ft.dwLowDateTime;   // 100 ns từ 1601-01-01
  Result := Double(q) / HNS - FT_UNIX + NTP_UNIX_DELTA;
end;
{$ELSE}
var
  tv: TTimeVal;
begin
  fpgettimeofday(@tv, nil);
  Result := Double(tv.tv_sec) + Double(tv.tv_usec) / MICRO + NTP_UNIX_DELTA;
end;
{$ENDIF}

function NtpToDateTime(V: Double): TDateTime;
begin
  if V <= 0 then
    Exit(0);
  Result := UnixToDateTime(Trunc(V - NTP_UNIX_DELTA)) + Frac(V) / Double(SecsPerDay);
end;

{ ---------------------------------------------------------------- gói tin }

function GetL(const P: RawByteString; Off: Integer): LongWord;
begin
  Result := (LongWord(Ord(P[Off + 1])) shl 24) or (LongWord(Ord(P[Off + 2])) shl 16) or
    (LongWord(Ord(P[Off + 3])) shl 8) or LongWord(Ord(P[Off + 4]));
end;

{ dấu thời gian 64 bit → giây (xử lý vòng 2036: giá trị nhỏ thuộc kỷ nguyên 1) }
function GetTs(const P: RawByteString; Off: Integer): Double;
var
  sec, fr: LongWord;
begin
  sec := GetL(P, Off);
  fr := GetL(P, Off + 4);
  if (sec = 0) and (fr = 0) then
    Exit(0);
  Result := Double(sec) + Double(fr) / TWO32;
  if sec < $80000000 then
    Result := Result + TWO32;
end;

function PutTs(V: Double): RawByteString;
var
  i: Integer;
  w: array[0..1] of LongWord;
begin
  if V >= TWO32 then
    V := V - TWO32;
  w[0] := LongWord(Trunc(V));
  w[1] := LongWord(Trunc(Frac(V) * TWO32));
  SetLength(Result, 8);
  for i := 0 to 1 do
  begin
    Result[i * 4 + 1] := AnsiChar(w[i] shr 24);
    Result[i * 4 + 2] := AnsiChar((w[i] shr 16) and $FF);
    Result[i * 4 + 3] := AnsiChar((w[i] shr 8) and $FF);
    Result[i * 4 + 4] := AnsiChar(w[i] and $FF);
  end;
end;

{ gói hỏi: LI 0 · VN 4 · mode 3 (client), các trường khác 0 trừ Transmit Timestamp = T1 }
function BuildRequest(T1: Double): RawByteString;
begin
  Result := StringOfChar(#0, 40) + PutTs(T1);
  Result[1] := #$23;
end;

function RefIdText(const P: RawByteString; Stratum: Integer): string;
var
  i: Integer;
  c: AnsiChar;
begin
  if (Stratum <= 1) or (Stratum >= 16) then
  begin
    // stratum 0 = mã "kiss" (RATE, DENY…), stratum 1 = nguồn đồng hồ (GPS, PPS, ATOM…) – 4 ký tự ASCII
    Result := '';
    for i := 13 to 16 do
    begin
      c := P[i];
      if c in [#33..#126] then
        Result := Result + c;
    end;
  end
  else
    Result := Format('%d.%d.%d.%d', [Ord(P[13]), Ord(P[14]), Ord(P[15]), Ord(P[16])]);   // IPv4 của nguồn trên (IPv6: mã băm)
end;

function Short1616(const P: RawByteString; Off: Integer): Double;
begin
  Result := Double(GetL(P, Off)) / 65536.0;
end;

{ phân tích gói trả lời; True khi hợp lệ (mode 4, khớp origin) – R.Err ghi lý do khi không }
function ParseReply(const P: RawByteString; T1, T4: Double; const SentTs: RawByteString; var R: TNtpResult): Boolean;
var
  b0, mode: Integer;
  t2, t3: Double;
begin
  Result := False;
  if Length(P) < 48 then
  begin
    R.Err := _('Gói trả lời quá ngắn');
    Exit;
  end;
  b0 := Ord(P[1]);
  mode := b0 and 7;
  if mode <> 4 then
  begin
    R.Err := Format(_('Gói trả lời không phải của máy chủ NTP (mode %d)'), [mode]);
    Exit;
  end;
  // chống giả mạo / gói cũ: Origin Timestamp phải đúng Transmit Timestamp đã gửi (RFC 5905 §8)
  if Copy(P, 25, 8) <> SentTs then
  begin
    R.Err := _('Gói trả lời không khớp câu hỏi (origin timestamp)');
    Exit;
  end;
  R.Leap := b0 shr 6;
  R.Version := (b0 shr 3) and 7;
  R.Stratum := Ord(P[2]);
  R.Poll := ShortInt(Ord(P[3]));
  R.Precision := ShortInt(Ord(P[4]));
  R.RootDelay := Short1616(P, 4);
  R.RootDisp := Short1616(P, 8);
  R.RefId := RefIdText(P, R.Stratum);
  R.RefTime := NtpToDateTime(GetTs(P, 16));
  if R.Stratum = 0 then
  begin
    // Kiss-o'-Death (RFC 5905 §7.4): máy chủ từ chối / yêu cầu giảm tần suất
    R.Err := Format(_('Máy chủ từ chối (Kiss-o''-Death %s)'), [R.RefId]);
    Exit;
  end;
  t2 := GetTs(P, 32);
  t3 := GetTs(P, 40);
  if (t2 = 0) or (t3 = 0) then
  begin
    R.Err := _('Gói trả lời thiếu dấu thời gian');
    Exit;
  end;
  R.Offset := ((t2 - T1) + (t3 - T4)) / 2;
  R.Delay := Math.Max(0.0, (T4 - T1) - (t3 - t2));
  R.Ok := True;
  R.Err := '';
  Result := True;
end;

function NtpQuery(const Host: string; Port: Word; TimeoutMs: Integer; Samples: Integer): TNtpResult;
var
  ip, fip: TIPv4;
  fport: Word;
  sk: TSock;
  i: Integer;
  t1, t4: Double;
  q, r, ts: RawByteString;
  best, cur: TNtpResult;
  t0: QWord;
  got: Boolean;
begin
  Result := Default(TNtpResult);
  Result.Target := Host;
  Result.Port := Port;
  Result.When := Now;
  SockInit;
  if not StrToIp(Trim(Host), ip) and not ResolveHost(Trim(Host), ip) then
  begin
    Result.Err := Format(_('Không phân giải được tên %s'), [Host]);
    Exit;
  end;
  Result.Ip := IpToStr(ip);
  best := Result;
  best.Err := Format(_('Không trả lời NTP (UDP %d) sau %d ms'), [Port, TimeoutMs]);
  sk := UdpOpen;
  if sk = BAD_SOCK then
  begin
    Result.Err := _('Không mở được socket UDP');
    Exit;
  end;
  try
    for i := 1 to Max(1, Samples) do
    begin
      cur := Result;
      t1 := NtpNow;
      ts := PutTs(t1);
      q := BuildRequest(t1);
      if not UdpSendTo(sk, ip, Port, q) then
      begin
        best.Err := _('Không gửi được gói NTP');
        Break;
      end;
      t0 := GetTickCount64;
      got := False;
      repeat
        r := UdpRecvFrom(sk, Max(1, TimeoutMs - Integer(GetTickCount64 - t0)), fip, fport);
        t4 := NtpNow;
        if r = '' then
        begin
          Sleep(5);
          Continue;
        end;
        if (fip <> ip) or (fport <> Port) then
          Continue;
        if ParseReply(r, t1, t4, ts, cur) then
          got := True
        else if Pos('Kiss', cur.Err) > 0 then
        begin
          best := cur;
          Exit(best);   // KoD: dừng hỏi ngay (RFC 5905 §7.4)
        end
        else if cur.Err <> '' then
          best.Err := cur.Err;
      until got or (GetTickCount64 - t0 >= QWord(TimeoutMs));
      if got and (not best.Ok or (cur.Delay < best.Delay)) then
        best := cur;
      if not got and not best.Ok and (i = 1) then
        Break;   // lần đầu im lặng – không chờ thêm
      if i < Samples then
        Sleep(150);
    end;
  finally
    SockClose(sk);
  end;
  Result := best;
  Result.When := Now;
end;

function NtpSweep(const Ips: TIpArray; Port: Word; TimeoutMs: Integer; Stop: PBoolean): TNtpResults;
var
  sk: TSock;
  i, k, n: Integer;
  t1s: array of Double;
  tss: array of RawByteString;
  done: array of Boolean;
  fip: TIPv4;
  fport: Word;
  r: RawByteString;
  t4: Double;
  t0: QWord;
  cur: TNtpResult;
begin
  Result := nil;
  n := Min(Length(Ips), NTP_SWEEP_MAX);
  if n = 0 then
    Exit;
  SockInit;
  sk := UdpOpen;
  if sk = BAD_SOCK then
    Exit;
  SetLength(t1s, n);
  SetLength(tss, n);
  SetLength(done, n);
  try
    for i := 0 to n - 1 do
    begin
      if (Stop <> nil) and Stop^ then
        Exit;
      t1s[i] := NtpNow;
      tss[i] := PutTs(t1s[i]);
      done[i] := False;
      UdpSendTo(sk, Ips[i], Port, BuildRequest(t1s[i]));
      if i mod 16 = 15 then
        Sleep(2);   // nhẹ nhàng – không dồn gói
    end;
    t0 := GetTickCount64;
    while GetTickCount64 - t0 < QWord(TimeoutMs) do
    begin
      if (Stop <> nil) and Stop^ then
        Break;
      r := UdpRecvFrom(sk, Max(1, TimeoutMs - Integer(GetTickCount64 - t0)), fip, fport);
      t4 := NtpNow;
      if r = '' then
      begin
        Sleep(5);
        Continue;
      end;
      if fport <> Port then
        Continue;
      k := -1;
      for i := 0 to n - 1 do
        if (Ips[i] = fip) and not done[i] then
        begin
          k := i;
          Break;
        end;
      if k < 0 then
        Continue;
      cur := Default(TNtpResult);
      cur.Target := IpToStr(fip);
      cur.Ip := cur.Target;
      cur.Port := Port;
      cur.When := Now;
      if ParseReply(r, t1s[k], t4, tss[k], cur) or (Pos('Kiss', cur.Err) > 0) then
      begin
        done[k] := True;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := cur;
      end;
    end;
  finally
    SockClose(sk);
  end;
end;

{ ---------------------------------------------------------------- đánh giá }

function AbsText(a: Double; const sg: string): string;
begin
  if a < 1 then
    Result := sg + FormatFloat('0.0', a * 1000) + ' ms'  {noi18n}
  else if a < 120 then
    Result := sg + FormatFloat('0.000', a) + ' s'  {noi18n}
  else if a < 7200 then
    Result := sg + FormatFloat('0.0', a / 60) + ' ' + _('phút')
  else if a < 172800 then
    Result := sg + FormatFloat('0.0', a / 3600) + ' ' + _('giờ')
  else
    Result := sg + FormatFloat('0.0', a / 86400) + ' ' + _('ngày');
end;

function NtpSecText(V: Double): string;
begin
  if V < 0 then
    Result := AbsText(-V, '−')
  else
    Result := AbsText(V, '+');
end;

function LeapText(L: Integer): string;
begin
  case L of
    0: Result := _('bình thường');
    1: Result := _('sắp thêm giây nhuận');
    2: Result := _('sắp bớt giây nhuận');
  else
    Result := _('chưa đồng bộ');
  end;
end;

function NtpImpactText(AbsSec: Double): string;
begin
  Result := '';
  if AbsSec >= 86400 then
    Result := Result + '• ' + _('Lệch cả ngày: chứng chỉ HTTPS có thể bị coi là chưa có hiệu lực / đã hết hạn, cập nhật phần mềm và sao lưu theo lịch chạy sai.') + LineEnding;
  if AbsSec >= NTP_PANICT then
    Result := Result + '• ' + _('Quá 1000 giây (PANICT, RFC 5905): ntpd mặc định không tự chỉnh – phải đặt giờ tay một lần rồi bật lại đồng bộ.') + LineEnding;
  if AbsSec >= NTP_KRB_SKEW then
    Result := Result + '• ' + _('Quá 5 phút: Kerberos từ chối (RFC 4120, mặc định của Microsoft) – đăng nhập domain, thư mục chia sẻ, Exchange lỗi.') + LineEnding;
  if AbsSec >= NTP_TOTP_STEP then
    Result := Result + '• ' + _('Quá 30 giây: mã OTP / xác thực 2 lớp (TOTP, RFC 6238) hay báo sai.') + LineEnding;
  if AbsSec >= 1 then
    Result := Result + '• ' + _('Nhật ký (syslog, camera, tường lửa) lệch giờ – khó đối chiếu sự cố giữa các thiết bị.') + LineEnding
  else if AbsSec > NTP_STEPT then
    Result := Result + '• ' + _('Hơn 128 ms (STEPT, RFC 5905): phần mềm NTP sẽ nhảy đồng hồ thay vì chỉnh dần – nên kiểm tra nguồn giờ.') + LineEnding;
end;

procedure NtpRate(var R: TNtpResult; Threshold: Double);
var
  v, dist: Double;
begin
  R.Level := 0;
  R.Note := '';
  if Threshold <= 0 then
    Threshold := NTP_DEF_THRESHOLD;
  if not R.Ok then
  begin
    R.Level := IfThen(Pos('Kiss', R.Err) > 0, 1, 0);
    R.Note := R.Err;
    Exit;
  end;
  if (R.Stratum >= 16) or (R.Leap = 3) then
  begin
    R.Level := 2;
    R.Note := _('Máy chủ chưa đồng bộ (stratum 16 / leap 3) – thiết bị lấy giờ từ đây sẽ trôi giờ.');
    Exit;
  end;
  if R.HasSkew then
    v := Abs(R.Skew)
  else
    v := Abs(R.Offset);
  dist := R.RootDelay / 2 + R.RootDisp;
  if v >= Threshold then
  begin
    R.Level := 2;
    if v >= NTP_KRB_SKEW then
      R.Note := _('Lệch quá 5 phút – Kerberos / đăng nhập domain sẽ lỗi.')
    else
      R.Note := Format(_('Lệch vượt ngưỡng cảnh báo (%s).'), [AbsText(Threshold, '')]);
  end
  else if v > NTP_STEPT then
  begin
    R.Level := 1;
    R.Note := _('Lệch hơn 128 ms – nên kiểm tra nguồn giờ của thiết bị.');
  end
  else if dist > NTP_MAXDIST then
  begin
    R.Level := 1;
    R.Note := _('Root distance > 1,5 s (RFC 5905) – nguồn giờ phía trên kém tin cậy.');
  end
  else
    R.Note := _('Đúng giờ.');
end;

function MedianOf(const V: array of Double): Double;
var
  a: array of Double;
  i, j: Integer;
  t: Double;
begin
  SetLength(a, Length(V));
  for i := 0 to High(V) do
    a[i] := V[i];
  for i := 1 to High(a) do
  begin
    t := a[i];
    j := i - 1;
    while (j >= 0) and (a[j] > t) do
    begin
      a[j + 1] := a[j];
      Dec(j);
    end;
    a[j + 1] := t;
  end;
  if Length(a) = 0 then
    Exit(0);
  if Odd(Length(a)) then
    Result := a[Length(a) div 2]
  else
    Result := (a[Length(a) div 2 - 1] + a[Length(a) div 2]) / 2;
end;

function SplitList(const S: string): TStringArray;
var
  t: string;
  i: Integer;
begin
  Result := nil;
  t := StringReplace(StringReplace(StringReplace(S, ';', ',', [rfReplaceAll]), #10, ',', [rfReplaceAll]), #13, ',', [rfReplaceAll]);
  t := StringReplace(t, ' ', ',', [rfReplaceAll]);
  for i := 1 to WordCount(t, [',']) do
    if Trim(ExtractWord(i, t, [','])) <> '' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(ExtractWord(i, t, [',']));
    end;
end;

{ một mục là dải (CIDR / khoảng) thì quét nhanh; IP / tên thì hỏi kỹ (3 mẫu) }
function IsRangeSpec(const S: string): Boolean;
begin
  Result := (Pos('/', S) > 0) or ((Pos('-', S) > 0) and IsIpText(Copy(S, 1, Pos('-', S) - 1)));
end;

function NtpRunCheck(const Refs, Targets: string; Port: Word; Threshold: Double; const Source: string;
  out Blocked, Err: string; Stop: PBoolean): TNtpRun;
var
  rl, tl: TStringArray;
  i, j: Integer;
  offs: array of Double;
  ips, sweepIps: TIpArray;
  sw: TNtpResults;
  ip: TIPv4;
  e, scopeT: string;
  single: Integer;
begin
  Result := Default(TNtpRun);
  Result.When := Now;
  Result.Threshold := IfThen(Threshold > 0, Threshold, NTP_DEF_THRESHOLD);
  Blocked := '';
  Err := '';
  if Port = 0 then
    Port := NTP_PORT;
  // kiểm tra phạm vi trước khi gửi gói nào tới đích
  tl := SplitList(Targets);
  scopeT := '';
  for i := 0 to High(tl) do
  begin
    if IsRangeSpec(tl[i]) or IsIpText(tl[i]) then
      scopeT := scopeT + tl[i] + ','
    else if ResolveHost(tl[i], ip) then
      scopeT := scopeT + IpToStr(ip) + ','   // tên trỏ ra Internet không lọt phạm vi
    else
      Continue;
  end;
  if (scopeT <> '') and not CheckScope(scopeT, Store.Settings, Blocked) then
  begin
    Err := Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ) – thêm vào Cài đặt › Phạm vi nếu được phép.'), [Blocked]);
    Exit;
  end;
  // nguồn tham chiếu
  rl := SplitList(Refs);
  offs := nil;
  for i := 0 to High(rl) do
  begin
    if (Stop <> nil) and Stop^ then
      Exit;
    SetLength(Result.Refs, Length(Result.Refs) + 1);
    // chế độ thử (cổng khác 123): tham chiếu ghi bằng IP nội bộ (VD 127.0.0.1) cũng hỏi qua cổng đó
    if (Port <> NTP_PORT) and StrToIp(rl[i], ip) and IsPrivateIp(ip) then
      Result.Refs[High(Result.Refs)] := NtpQuery(rl[i], Port, 2000, 2)
    else
      Result.Refs[High(Result.Refs)] := NtpQuery(rl[i], NTP_PORT, 2000, 2);
    Result.Refs[High(Result.Refs)].IsRef := True;
    if Result.Refs[High(Result.Refs)].Ok and (Result.Refs[High(Result.Refs)].Stratum < 16) and
      (Result.Refs[High(Result.Refs)].Leap <> 3) then
    begin
      SetLength(offs, Length(offs) + 1);
      offs[High(offs)] := Result.Refs[High(Result.Refs)].Offset;
    end;
  end;
  if Length(rl) > 0 then
    AuditLog('ntp-ref', Refs + ' (' + Source + ')');  {noi18n}
  Result.LocalOk := Length(offs) > 0;
  if Result.LocalOk then
    Result.LocalOffset := MedianOf(offs);
  for i := 0 to High(Result.Refs) do
  begin
    if Result.LocalOk and Result.Refs[i].Ok then
    begin
      Result.Refs[i].Skew := Result.Refs[i].Offset - Result.LocalOffset;
      Result.Refs[i].HasSkew := True;
    end;
    NtpRate(Result.Refs[i], Result.Threshold);
  end;
  // đích: ít IP / tên (≤ 3) thì hỏi kỹ từng máy (3 mẫu); dải hoặc danh sách dài thì thăm dò một lượt (NtpSweep)
  single := 0;
  for i := 0 to High(tl) do
    if not IsRangeSpec(tl[i]) then
      Inc(single);
  sweepIps := nil;
  for i := 0 to High(tl) do
  begin
    if (Stop <> nil) and Stop^ then
      Break;
    if IsRangeSpec(tl[i]) or ((single > 3) and IsIpText(tl[i])) then
    begin
      if not ParseTargets(tl[i], ips, e, NTP_SWEEP_MAX) then
      begin
        Err := Err + IfThen(Err <> '', ' · ', '') + tl[i] + ': ' + e;
        Continue;
      end;
      for j := 0 to High(ips) do
        if Length(sweepIps) < NTP_SWEEP_MAX then
        begin
          SetLength(sweepIps, Length(sweepIps) + 1);
          sweepIps[High(sweepIps)] := ips[j];
        end;
    end
    else
    begin
      AuditLog('ntp', Format('%s port=%d (%s)', [tl[i], Port, Source]));  {noi18n}
      SetLength(Result.Targets, Length(Result.Targets) + 1);
      Result.Targets[High(Result.Targets)] := NtpQuery(tl[i], Port, 2000, 3);
    end;
  end;
  if Length(sweepIps) > 0 then
  begin
    AuditLog('ntp', Format('sweep %d ip port=%d (%s)', [Length(sweepIps), Port, Source]));  {noi18n}
    sw := NtpSweep(sweepIps, Port, 2500, Stop);
    for j := 0 to High(sw) do
    begin
      SetLength(Result.Targets, Length(Result.Targets) + 1);
      Result.Targets[High(Result.Targets)] := sw[j];
    end;
  end;
  for i := 0 to High(Result.Targets) do
  begin
    if Result.LocalOk and Result.Targets[i].Ok then
    begin
      Result.Targets[i].Skew := Result.Targets[i].Offset - Result.LocalOffset;
      Result.Targets[i].HasSkew := True;
    end;
    NtpRate(Result.Targets[i], Result.Threshold);
  end;
end;

function NtpLocalText(const Run: TNtpRun): string;
var
  a: Double;
begin
  if not Run.LocalOk then
    Exit(_('Chưa đo được máy này: không nguồn tham chiếu nào trả lời (mạng chặn UDP 123?).'));
  a := Abs(Run.LocalOffset);
  if a <= NTP_STEPT then
    Result := Format(_('Máy này đúng giờ (lệch %s so với nguồn tham chiếu).'), [NtpSecText(-Run.LocalOffset)])
  else if Run.LocalOffset > 0 then
    Result := Format(_('Máy này CHẬM %s so với nguồn tham chiếu.'), [AbsText(a, '')])
  else
    Result := Format(_('Máy này NHANH %s so với nguồn tham chiếu.'), [AbsText(a, '')]);
end;

function LocalLevel(const Run: TNtpRun): Integer;
var
  a: Double;
begin
  Result := 0;
  if not Run.LocalOk then
    Exit;
  a := Abs(Run.LocalOffset);
  if a >= Run.Threshold then
    Result := 2
  else if a > NTP_STEPT then
    Result := 1;
end;

function NtpWorst(const Run: TNtpRun): Integer;
var
  i: Integer;
begin
  Result := LocalLevel(Run);
  for i := 0 to High(Run.Targets) do
    Result := Max(Result, Run.Targets[i].Level);
end;

function NtpLevelName(L: Integer): string;
begin
  case L of
    2: Result := _('Nghiêm trọng');
    1: Result := _('Chú ý');
  else
    Result := _('Tốt');
  end;
end;

procedure AddRows(var T: TTextTable; const R: TNtpResults);
var
  i: Integer;
begin
  for i := 0 to High(R) do
    if R[i].Ok then
      TableAdd(T, [R[i].Target, R[i].Ip, IfThen(R[i].HasSkew, NtpSecText(R[i].Skew), '–'), NtpSecText(R[i].Offset),
        FormatFloat('0.0', R[i].Delay * 1000), IntToStr(R[i].Stratum), R[i].RefId, LeapText(R[i].Leap),
        FormatFloat('0.000', R[i].RootDisp), NtpLevelName(R[i].Level)])
    else
      TableAdd(T, [R[i].Target, R[i].Ip, '–', '–', '–', '–', '–', '–', '–', R[i].Err]);
end;

function TableHead: TTextTable;
begin
  Result := nil;
  TableAdd(Result, [_('Đích'), 'IP', _('Lệch giờ chuẩn'), 'Offset', _('Trễ ms'), 'Stratum', 'Refid', 'Leap',  {noi18n}
    _('Root disp. s'), _('Mức')]);
end;

{ bảng chữ (tnk_dns có TableAdd / TableEmit) }
type
  TLineBuf = class
    S: string;
    procedure Emit(const L: string);
  end;

procedure TLineBuf.Emit(const L: string);
begin
  S := S + L + LineEnding;
end;

function NtpRunText(const Run: TNtpRun): string;
var
  t: TTextTable;
  b: TLineBuf;
  imp: string;
begin
  b := TLineBuf.Create;
  try
    b.Emit(_('Lệch giờ & NTP') + ' – ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn:ss', Run.When));  {noi18n}
    b.Emit(NtpLocalText(Run));
    if Run.LocalOk then
    begin
      imp := NtpImpactText(Abs(Run.LocalOffset));
      if imp <> '' then
        b.Emit(TrimRight(imp));
    end;
    if Length(Run.Refs) > 0 then
    begin
      b.Emit('');
      b.Emit(_('Nguồn tham chiếu:'));
      t := TableHead;
      AddRows(t, Run.Refs);
      TableEmit(t, @b.Emit);
    end;
    if Length(Run.Targets) > 0 then
    begin
      b.Emit('');
      b.Emit(Format(_('Thiết bị / máy chủ NTP (%d trả lời):'), [Length(Run.Targets)]));
      t := TableHead;
      AddRows(t, Run.Targets);
      TableEmit(t, @b.Emit);
    end;
    b.Emit('');
    b.Emit(Format(_('Ngưỡng cảnh báo %s · 128 ms = STEPT (RFC 5905) · 30 s = bước OTP (RFC 6238) · 5 phút = Kerberos (RFC 4120).'),
      [AbsText(Run.Threshold, '')]));
    Result := b.S;
  finally
    b.Free;
  end;
end;

procedure ResJson(A: TJSONArray; const R: TNtpResults);
var
  i: Integer;
  o: TJSONObject;
begin
  for i := 0 to High(R) do
  begin
    o := TJSONObject.Create;
    o.Add('target', R[i].Target);  {noi18n}
    o.Add('ip', R[i].Ip);  {noi18n}
    o.Add('port', R[i].Port);  {noi18n}
    o.Add('ok', R[i].Ok);  {noi18n}
    if R[i].Ok then
    begin
      o.Add('offset_s', R[i].Offset);  {noi18n}
      o.Add('delay_s', R[i].Delay);  {noi18n}
      if R[i].HasSkew then
        o.Add('skew_s', R[i].Skew);  {noi18n}
      o.Add('stratum', R[i].Stratum);  {noi18n}
      o.Add('refid', R[i].RefId);  {noi18n}
      o.Add('leap', R[i].Leap);  {noi18n}
      o.Add('version', R[i].Version);  {noi18n}
      o.Add('root_delay_s', R[i].RootDelay);  {noi18n}
      o.Add('root_dispersion_s', R[i].RootDisp);  {noi18n}
    end
    else
      o.Add('error', R[i].Err);  {noi18n}
    o.Add('level', R[i].Level);  {noi18n}
    o.Add('note', R[i].Note);  {noi18n}
    A.Add(o);
  end;
end;

function NtpRunJson(const Run: TNtpRun): string;
var
  o: TJSONObject;
  a: TJSONArray;
begin
  o := TJSONObject.Create;
  try
    o.Add('kind', 'ntp');  {noi18n}
    o.Add('when', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Run.When));  {noi18n}
    o.Add('threshold_s', Run.Threshold);  {noi18n}
    o.Add('local_ok', Run.LocalOk);  {noi18n}
    if Run.LocalOk then
      o.Add('local_offset_s', Run.LocalOffset);  {noi18n}
    o.Add('local_text', NtpLocalText(Run));  {noi18n}
    a := TJSONArray.Create;
    ResJson(a, Run.Refs);
    o.Add('references', a);  {noi18n}
    a := TJSONArray.Create;
    ResJson(a, Run.Targets);
    o.Add('targets', a);  {noi18n}
    o.Add('worst', NtpWorst(Run));  {noi18n}
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

{ ---------------------------------------------------------------- cảnh báo }

function BuildNtpAlerts(Cfg: TNtpCfg; const Run: TNtpRun): TAlertArray;

  procedure Check(const Key, Ip, Title, Detail: string; Bad: Boolean);
  var
    k: Integer;
    last: Double;
  begin
    k := Cfg.Alerted.IndexOfName(Key);
    if Bad then
    begin
      last := 0;
      if k >= 0 then
        last := StrToFloatDef(Cfg.Alerted.ValueFromIndex[k], 0, DefaultFormatSettings);
      if (last = 0) or (Now - last >= 1) then
      begin
        AddAlert(Result, akNtp, 2, Key, Ip, Title, Detail);
        Cfg.Alerted.Values[Key] := FloatToStr(Now, DefaultFormatSettings);
      end;
    end
    else if k >= 0 then
    begin
      AddAlert(Result, akNtp, 0, Key, Ip, Format(_('Đã đúng giờ lại: %s'), [IfThen(Ip <> '', Ip, Title)]), Detail);
      Cfg.Alerted.Delete(k);
    end;
  end;

var
  i: Integer;
  r: TNtpResult;
begin
  Result := nil;
  if Run.LocalOk then
    Check('ntp:local', '', _('Máy này lệch giờ'), NtpLocalText(Run), LocalLevel(Run) >= 2);  {noi18n}
  for i := 0 to High(Run.Targets) do
  begin
    r := Run.Targets[i];
    if not r.Ok then
      Continue;   // không trả lời: không coi là lệch (giám sát uptime lo phần đó)
    Check('ntp:' + r.Ip, r.Ip, Format(_('Lệch giờ: %s %s'), [r.Target,  {noi18n}
      IfThen(r.HasSkew, NtpSecText(r.Skew), NtpSecText(r.Offset))]), r.Note, r.Level >= 2);
  end;
end;

function NtpAutoAllowed: Boolean;
begin
  Result := ProAllowed(pfSchedule);
end;

{ ---------------------------------------------------------------- cấu hình }

constructor TNtpCfg.Create;
begin
  Refs := NTP_DEF_REFS;
  Threshold := NTP_DEF_THRESHOLD;
  Port := NTP_PORT;
  Alerted := TStringList.Create;
end;

destructor TNtpCfg.Destroy;
begin
  Alerted.Free;
  inherited Destroy;
end;

procedure ReadRes(A: TJSONArray; var R: TNtpResults);
var
  i: Integer;
  o: TJSONObject;
begin
  R := nil;
  if A = nil then
    Exit;
  for i := 0 to A.Count - 1 do
    if A.Items[i].JSONType = jtObject then
    begin
      o := A.Objects[i];
      SetLength(R, Length(R) + 1);
      R[High(R)] := Default(TNtpResult);
      with R[High(R)] do
      begin
        Target := o.Get('target', '');  {noi18n}
        Ip := o.Get('ip', '');  {noi18n}
        Port := o.Get('port', NTP_PORT);  {noi18n}
        Ok := o.Get('ok', False);  {noi18n}
        Offset := o.Get('offset_s', 0.0);  {noi18n}
        Delay := o.Get('delay_s', 0.0);  {noi18n}
        HasSkew := o.IndexOfName('skew_s') >= 0;  {noi18n}
        Skew := o.Get('skew_s', 0.0);  {noi18n}
        Stratum := o.Get('stratum', 0);  {noi18n}
        RefId := o.Get('refid', '');  {noi18n}
        Leap := o.Get('leap', 0);  {noi18n}
        Version := o.Get('version', 0);  {noi18n}
        RootDelay := o.Get('root_delay_s', 0.0);  {noi18n}
        RootDisp := o.Get('root_dispersion_s', 0.0);  {noi18n}
        Err := o.Get('error', '');  {noi18n}
        Level := o.Get('level', 0);  {noi18n}
        Note := o.Get('note', '');  {noi18n}
      end;
    end;
end;

procedure TNtpCfg.Load(const FN: string);
var
  d: TJSONData;
  o, l, al: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  if not FileExists(FN) then
    Exit;
  try
    d := GetJSON(ReadText(FN));
  except
    d := nil;
  end;
  if d = nil then
    Exit;
  try
    if d.JSONType <> jtObject then
      Exit;
    o := TJSONObject(d);
    Refs := o.Get('refs', NTP_DEF_REFS);  {noi18n}
    Targets := o.Get('targets', '');  {noi18n}
    Threshold := EnsureRange(o.Get('threshold', Double(NTP_DEF_THRESHOLD)), 0.05, 86400.0);  {noi18n}
    AutoMin := EnsureRange(o.Get('autoMin', 0), 0, 1440);  {noi18n}
    Port := EnsureRange(o.Get('port', NTP_PORT), 1, 65535);  {noi18n}
    if o.Find('alerted', al) then  {noi18n}
      for i := 0 to al.Count - 1 do
        Alerted.Values[al.Names[i]] := al.Items[i].AsString;
    if o.Find('last', l) then  {noi18n}
    begin
      Last := Default(TNtpRun);
      Last.When := ISO8601ToDateDef(l.Get('when', ''), 0, False);  {noi18n}
      Last.LocalOk := l.Get('local_ok', False);  {noi18n}
      Last.LocalOffset := l.Get('local_offset_s', 0.0);  {noi18n}
      Last.Threshold := l.Get('threshold_s', Threshold);  {noi18n}
      a := nil;
      if l.Find('references', a) then  {noi18n}
        ReadRes(a, Last.Refs);
      a := nil;
      if l.Find('targets', a) then  {noi18n}
        ReadRes(a, Last.Targets);
    end;
  finally
    d.Free;
  end;
end;

procedure TNtpCfg.Save(const FN: string);
var
  o, al: TJSONObject;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('kind', 'ntp-config');  {noi18n}
    o.Add('refs', Refs);  {noi18n}
    o.Add('targets', Targets);  {noi18n}
    o.Add('threshold', Threshold);  {noi18n}
    o.Add('autoMin', AutoMin);  {noi18n}
    o.Add('port', Port);  {noi18n}
    al := TJSONObject.Create;
    for i := 0 to Alerted.Count - 1 do
      al.Add(Alerted.Names[i], Alerted.ValueFromIndex[i]);
    o.Add('alerted', al);  {noi18n}
    if Last.When > 0 then
      o.Add('last', GetJSON(NtpRunJson(Last)));  {noi18n}
    ForceDirectories(ExtractFileDir(FN));
    WriteText(FN, o.FormatJSON);
  finally
    o.Free;
  end;
end;

{ ---------------------------------------------------------------- bản mẫu }

function DemoNtpRun: TNtpRun;

  function Mk(const T, Ip: string; Off, Dl: Double; St: Integer; const Ref: string; Lp: Integer; Disp: Double;
    IsR: Boolean): TNtpResult;
  begin
    Result := Default(TNtpResult);
    Result.Target := T;
    Result.Ip := Ip;
    Result.Port := NTP_PORT;
    Result.Ok := True;
    Result.Offset := Off;
    Result.Delay := Dl;
    Result.Stratum := St;
    Result.RefId := Ref;
    Result.Leap := Lp;
    Result.Version := 4;
    Result.RootDelay := Dl;
    Result.RootDisp := Disp;
    Result.IsRef := IsR;
    Result.When := Now;
  end;

var
  i: Integer;
begin
  Result := Default(TNtpRun);
  Result.When := Now;
  Result.Threshold := NTP_DEF_THRESHOLD;
  Result.LocalOk := True;
  Result.LocalOffset := 0.412;
  SetLength(Result.Refs, 2);
  Result.Refs[0] := Mk('pool.ntp.org', '203.0.113.10', 0.418, 0.021, 2, '192.0.2.1', 0, 0.012, True);  {noi18n}
  Result.Refs[1] := Mk('time.cloudflare.com', '203.0.113.20', 0.406, 0.009, 3, '10.1.4.2', 0, 0.004, True);  {noi18n}
  SetLength(Result.Targets, 5);
  Result.Targets[0] := Mk('192.168.1.1', '192.168.1.1', 0.415, 0.0011, 3, '203.0.113.10', 0, 0.031, False);  {noi18n}
  Result.Targets[1] := Mk('192.168.1.2', '192.168.1.2', 0.409, 0.0008, 3, '192.168.1.1', 0, 0.045, False);  {noi18n}
  Result.Targets[2] := Mk('192.168.1.20', '192.168.1.20', 412.7, 0.0021, 4, '192.168.1.1', 0, 0.38, False);  {noi18n}
  Result.Targets[3] := Mk('192.168.1.31', '192.168.1.31', 0.0, 0.0018, 16, 'INIT', 3, 15.9, False);  {noi18n}
  Result.Targets[4] := Mk('192.168.1.40', '192.168.1.40', -47.2, 0.0016, 1, 'GPS', 0, 0.002, False);  {noi18n}
  for i := 0 to High(Result.Refs) do
  begin
    Result.Refs[i].Skew := Result.Refs[i].Offset - Result.LocalOffset;
    Result.Refs[i].HasSkew := True;
    NtpRate(Result.Refs[i], Result.Threshold);
  end;
  for i := 0 to High(Result.Targets) do
  begin
    Result.Targets[i].Skew := Result.Targets[i].Offset - Result.LocalOffset;
    Result.Targets[i].HasSkew := True;
    NtpRate(Result.Targets[i], Result.Threshold);
  end;
end;

end.
