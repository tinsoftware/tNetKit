{ tNetKit – tốc độ Internet theo lịch + báo cáo gửi nhà mạng (lõi, không LCL).

  Cách đo (chạy ở luồng nền, không chặn giao diện):
  • Tải xuống / tải lên bằng HTTP(S) qua curl tới máy chủ đo có điểm cuối kiểu speed.cloudflare.com:
    GET <máy chủ>__down?bytes=N · POST <máy chủ>__up. Mỗi chiều SPEED_DEF_STREAMS luồng song song (mỗi luồng một tiến trình curl,
    giữ kết nối – nhiều yêu cầu nối tiếp, cỡ tăng dần), thời lượng giới hạn; tốc độ = byte của các yêu cầu đã xong / thời gian
    từ yêu cầu khởi động đầu tiên tới yêu cầu xong cuối cùng (bỏ giai đoạn bắt tay / TCP slow start – tinh thần RFC 6349 mục 3:
    đo thông lượng TCP nhiều luồng ở trạng thái ổn định, so với RTT nền).
  • Độ trễ khi rảnh và khi có tải (bufferbloat): yêu cầu HTTP rất nhỏ (__down?bytes=0) trên kết nối RIÊNG trong lúc đang tải,
    trễ = time_starttransfer − time_pretransfer của yêu cầu thứ hai (kết nối đã ấm) – theo IETF draft-ietf-ippm-responsiveness
    (Responsiveness / RPM: số vòng hỏi-đáp mỗi phút = 60000 / trễ ms, đo trên kết nối riêng khi đường truyền đang bận).
  • So với gói cước: ngưỡng mặc định 80% tốc độ gói (FCC Measuring Broadband America – chỉ số "80/80 consistent speed"),
    khung giờ cao điểm 19:00–23:00 giờ địa phương (giờ cao điểm FCC MBA dùng).
  Lịch sử speed/YYYY-MM.jsonl (mỗi lần đo một dòng JSON). Đo một lần luôn miễn phí; lịch đo tự động = PRO (pfSpeedSched).
  Máy chủ đo đổi được (--server, Cài đặt gói cước) – cần cùng dạng điểm cuối __down / __up. }
unit tnk_speed;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, tnk_types, tnk_report, tnk_watch;

const
  SPEED_DEF_SERVER = 'https://speed.cloudflare.com/';  {noi18n}
  SPEED_DEF_STREAMS = 4;
  SPEED_DEF_SECONDS = 10;       // mỗi chiều
  SPEED_PEAK_FROM = 19;         // khung cao điểm 19:00–23:00 (FCC MBA)
  SPEED_PEAK_TO = 23;
  SPEED_DEF_OKPCT = 80;         // đạt khi ≥ 80% gói cước (FCC MBA 80/80)

type
  TSpeedResult = record
    When: TDateTime;
    Server: string;
    DownMbps, UpMbps: Double;        // -1 = không đo được
    IdleMs, IdleJitter: Double;      // trễ khi rảnh (trung vị) · jitter (độ lệch trung bình giữa các lần liên tiếp)
    LoadDownMs, LoadUpMs: Double;    // trễ khi đang tải xuống / tải lên (trung vị); -1 = không đo
    DownBytes, UpBytes: Int64;
    Streams, Seconds: Integer;
    DownPlan, UpPlan: Double;        // gói cước lúc đo (Mb/s)
    Via: string;                     // manual · schedule · cli · mcp · ext · demo
    Err: string;
  end;
  TSpeedResults = array of TSpeedResult;

  TSpeedCfg = class
  public
    DownPlan, UpPlan: Double;        // gói cước Mb/s (0 = chưa nhập)
    Isp, Account: string;            // nhà mạng / tên gói · mã thuê bao (chỉ in trong báo cáo – dữ liệu cá nhân)
    Server: string;
    Streams, Seconds: Integer;
    EveryHours: Integer;             // lịch: mỗi N giờ (0 = tắt)
    PeakHourly: Boolean;             // lịch: đo thêm mỗi giờ trong khung cao điểm 19–23h
    OkPct: Integer;
    LastRun: TDateTime;              // lần đo theo lịch gần nhất
    BelowRun: Integer;               // số lần đo theo lịch liên tiếp dưới ngưỡng (cảnh báo khi = 2)
    constructor Create;
    procedure Load(const FN: string);
    procedure Save(const FN: string);
    function ServerUrl: string;      // luôn kết thúc bằng '/'
  end;

  { tiến độ (đọc từ giao diện): Phase 0 chờ · 1 trễ khi rảnh · 2 tải xuống · 3 tải lên · 4 xong }
  TSpeedProgress = record
    Phase: Integer;
    Mbps: Double;
    LoadMs: Double;
    Pct: Integer;
  end;

  TSpeedMeter = class
  private
    FLock: TCriticalSection;
    FProg: TSpeedProgress;
    procedure SetProg(Phase: Integer; Mbps, LoadMs: Double; Pct: Integer);
  public
    Stop: Boolean;
    constructor Create;
    destructor Destroy; override;
    function Progress: TSpeedProgress;
    { đo đồng bộ (gọi ở luồng nền hoặc dòng lệnh); Emit (có thể nil) nhận dòng tiến trình }
    function Run(const Server: string; Streams, Seconds: Integer; Emit: TEmitProc): TSpeedResult;
  end;

  TSpeedThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Meter: TSpeedMeter;
    Server: string;
    Streams, Seconds: Integer;
    Res: TSpeedResult;
    constructor Create(const AServer: string; AStreams, ASeconds: Integer);
    destructor Destroy; override;
  end;

  { thống kê theo nhóm giờ }
  TSpeedAgg = record
    N, OkDown, OkUp: Integer;
    SumDown, SumUp, SumLoad: Double;
    NLoad: Integer;
    MinDown: Double;
  end;

function SpeedDir: string;
function SpeedCfgFile: string;
{ ghi một kết quả vào speed/YYYY-MM.jsonl }
procedure SpeedAppend(const R: TSpeedResult);
{ kết quả trong Days ngày gần nhất (0 = mọi), cũ trước }
function SpeedLoad(Days: Integer): TSpeedResults;
function SpeedToJson(const R: TSpeedResult): TJSONObject;
function SpeedFromJson(O: TJSONObject): TSpeedResult;
{ "100/50" → 100 · 50 }
function ParsePlan(const S: string; out Down, Up: Double): Boolean;
{ % so với gói (-1 = không có gói / không đo) }
function PlanPct(Mbps, Plan: Double): Double;
function SpeedOk(const R: TSpeedResult; OkPct: Integer): Boolean;
function IsPeakHour(H: Integer): Boolean;
function MbpsText(V: Double): string;
function MsText(V: Double): string;
{ RPM theo draft-ietf-ippm-responsiveness: 60000 / trễ khi có tải }
function RpmOf(LoadMs: Double): Integer;
{ đánh giá bufferbloat (trễ tăng thêm khi có tải): 0 tốt · 1 trung bình · 2 kém · -1 không đo }
function BloatGrade(const R: TSpeedResult): Integer;
function BloatText(G: Integer): string;
{ thống kê 24 giờ trong ngày }
procedure SpeedByHour(const A: TSpeedResults; OkPct: Integer; out H: array of TSpeedAgg);
{ nhóm khung giờ: 0 đêm 23–6 · 1 sáng 6–12 · 2 chiều 12–19 · 3 cao điểm 19–23 }
function SlotOf(Hour: Integer): Integer;
function SlotName(I: Integer): string;
function SpeedSummaryText(const A: TSpeedResults; Cfg: TSpeedCfg): string;
function SpeedResultText(const R: TSpeedResult; OkPct: Integer): string;
{ biểu đồ SVG: % gói cước trung bình theo giờ trong ngày (tải xuống / tải lên), vạch ngưỡng, khung cao điểm tô nền }
function SpeedHourSvg(const A: TSpeedResults; OkPct: Integer; W: Integer = 900): string;
{ báo cáo "gửi nhà mạng": % đạt theo khung giờ, lần dưới ngưỡng, kèm trễ / jitter / mất gói đo đường truyền 3 chặng gần nhất }
function SpeedReportDoc(const A: TSpeedResults; Cfg: TSpeedCfg; Days: Integer; Clean: Boolean; const Org: string = '';
  const Author: string = ''): TReportDoc;
{ đến giờ đo theo lịch chưa (không xét Pro – người gọi kiểm tra ProAllowed(pfSpeedSched)) }
function SpeedDue(Cfg: TSpeedCfg; NowT: TDateTime): Boolean;
{ sau một lần đo theo lịch: cập nhật đếm dưới ngưỡng, trả cảnh báo (akSpeed) khi 2 lần liên tiếp dưới ngưỡng }
function SpeedScheduleAlerts(Cfg: TSpeedCfg; const R: TSpeedResult): TAlertArray;
{ chạy đo theo lịch nếu đến giờ và có Pro: ghi lịch sử + audit.log; True nếu đã đo (Alerts nhận cảnh báo) }
function RunDueSpeed(NowT: TDateTime; out R: TSpeedResult; out Alerts: TAlertArray; Emit: TEmitProc): Boolean;
{ bản mẫu TNK_DEMO: 14 ngày, mỗi 3 giờ + cao điểm, tối chậm hơn }
function DemoSpeed: TSpeedResults;
procedure DemoSpeedCfg(C: TSpeedCfg);

implementation

uses
  StrUtils, Math, DateUtils, process, jsonparser, tnk_sys, tnk_i18n, tnk_model, tnk_pro, tnk_linequal;

type
  { số thực ghi gọn trong JSON ("12.5" thay vì "1.25E+001") }
  TJNum2 = class(TJSONFloatNumber)
  protected
    function GetAsJSON: TJSONStringType; override;
  end;

function TJNum2.GetAsJSON: TJSONStringType;
var
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  Result := FormatFloat('0.##', AsFloat, fs);
end;

function JF(V: Double): TJSONData;
begin
  Result := TJNum2.Create(V);
end;

{ ---------------------------------------------------------------- cấu hình }

constructor TSpeedCfg.Create;
begin
  Server := SPEED_DEF_SERVER;
  Streams := SPEED_DEF_STREAMS;
  Seconds := SPEED_DEF_SECONDS;
  OkPct := SPEED_DEF_OKPCT;
  EveryHours := 0;
  PeakHourly := False;
end;

function TSpeedCfg.ServerUrl: string;
begin
  Result := Trim(Server);
  if Result = '' then
    Result := SPEED_DEF_SERVER;
  if not EndsStr('/', Result) then
    Result := Result + '/';
end;

procedure TSpeedCfg.Load(const FN: string);
var
  d: TJSONData;
  o: TJSONObject;
begin
  if not FileExists(FN) then
    Exit;
  try
    d := GetJSON(ReadText(FN));
  except
    Exit;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    o := TJSONObject(d);
    DownPlan := o.Get('down', 0.0);
    UpPlan := o.Get('up', 0.0);
    Isp := o.Get('isp', '');
    Account := o.Get('account', '');
    Server := o.Get('server', SPEED_DEF_SERVER);
    Streams := EnsureRange(o.Get('streams', SPEED_DEF_STREAMS), 1, 16);
    Seconds := EnsureRange(o.Get('seconds', SPEED_DEF_SECONDS), 3, 60);
    EveryHours := EnsureRange(o.Get('everyHours', 0), 0, 168);
    PeakHourly := o.Get('peakHourly', False);
    OkPct := EnsureRange(o.Get('okPct', SPEED_DEF_OKPCT), 10, 100);
    LastRun := o.Get('lastRun', 0.0);
    BelowRun := o.Get('belowRun', 0);
  finally
    d.Free;
  end;
end;

procedure TSpeedCfg.Save(const FN: string);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('down', JF(DownPlan));
    o.Add('up', JF(UpPlan));
    o.Add('isp', Isp);
    o.Add('account', Account);
    o.Add('server', Server);
    o.Add('streams', Streams);
    o.Add('seconds', Seconds);
    o.Add('everyHours', EveryHours);
    o.Add('peakHourly', PeakHourly);
    o.Add('okPct', OkPct);
    o.Add('lastRun', LastRun);
    o.Add('belowRun', BelowRun);
    ForceDirectories(ExtractFileDir(FN));
    WriteText(FN, o.FormatJSON);
  finally
    o.Free;
  end;
end;

function SpeedDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'speed';  {noi18n}
end;

function SpeedCfgFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'speed.json';  {noi18n}
end;

{ ---------------------------------------------------------------- tiện ích }

function ParsePlan(const S: string; out Down, Up: Double): Boolean;
var
  p: Integer;
  a, b: string;
  fs: TFormatSettings;
begin
  Down := 0;
  Up := 0;
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  p := Pos('/', S);
  if p = 0 then
    p := Pos('x', LowerCase(S));
  if p = 0 then
  begin
    a := Trim(S);
    b := '';
  end
  else
  begin
    a := Trim(Copy(S, 1, p - 1));
    b := Trim(Copy(S, p + 1, MaxInt));
  end;
  a := StringReplace(a, ',', '.', []);
  b := StringReplace(b, ',', '.', []);
  Result := TryStrToFloat(a, Down, fs) and (Down > 0);
  if not Result then
    Exit;
  if b = '' then
    Up := Down
  else
    Result := TryStrToFloat(b, Up, fs) and (Up > 0);
end;

function PlanPct(Mbps, Plan: Double): Double;
begin
  if (Plan <= 0) or (Mbps < 0) then
    Result := -1
  else
    Result := Mbps * 100 / Plan;
end;

function SpeedOk(const R: TSpeedResult; OkPct: Integer): Boolean;
var
  pd, pu: Double;
begin
  pd := PlanPct(R.DownMbps, R.DownPlan);
  pu := PlanPct(R.UpMbps, R.UpPlan);
  Result := ((pd < 0) or (pd >= OkPct)) and ((pu < 0) or (pu >= OkPct)) and (R.Err = '');
end;

function IsPeakHour(H: Integer): Boolean;
begin
  Result := (H >= SPEED_PEAK_FROM) and (H < SPEED_PEAK_TO);
end;

function MbpsText(V: Double): string;
begin
  if V < 0 then
    Result := '–'
  else if V >= 100 then
    Result := FormatFloat('0', V) + ' Mb/s'  {noi18n}
  else
    Result := FormatFloat('0.0', V) + ' Mb/s';  {noi18n}
end;

function MsText(V: Double): string;
begin
  if V < 0 then
    Result := '–'
  else if V < 10 then
    Result := FormatFloat('0.0', V) + ' ms'  {noi18n}
  else
    Result := FormatFloat('0', V) + ' ms';  {noi18n}
end;

function RpmOf(LoadMs: Double): Integer;
begin
  if LoadMs <= 0 then
    Result := -1
  else
    Result := Round(60000 / LoadMs);
end;

function AddedMs(const R: TSpeedResult): Double;
begin
  Result := Max(R.LoadDownMs, R.LoadUpMs);
  if (Result < 0) or (R.IdleMs < 0) then
    Result := -1
  else
    Result := Max(0, Result - R.IdleMs);
end;

{ ngưỡng tNetKit cho trễ TĂNG THÊM khi có tải: < 30 ms tốt · < 100 ms trung bình · còn lại kém. Căn cứ: ITU-T G.114 (thoại / họp
  trực tuyến tốt khi trễ một chiều ≤ 150 ms) – trễ tăng thêm 100 ms trở lên đã ăn gần hết khoảng dư đó. }
function BloatGrade(const R: TSpeedResult): Integer;
var
  a: Double;
begin
  a := AddedMs(R);
  if a < 0 then
    Result := -1
  else if a < 30 then
    Result := 0
  else if a < 100 then
    Result := 1
  else
    Result := 2;
end;

function BloatText(G: Integer): string;
begin
  case G of
    0: Result := _('Tốt');
    1: Result := _('Trung bình');
    2: Result := _('Kém – dễ giật khi gọi video / chơi game lúc đang tải');
  else
    Result := '–';
  end;
end;

function SlotOf(Hour: Integer): Integer;
begin
  if (Hour >= 6) and (Hour < 12) then
    Result := 1
  else if (Hour >= 12) and (Hour < SPEED_PEAK_FROM) then
    Result := 2
  else if IsPeakHour(Hour) then
    Result := 3
  else
    Result := 0;
end;

function SlotName(I: Integer): string;
begin
  case I of
    0: Result := _('Đêm 23–6h');
    1: Result := _('Sáng 6–12h');
    2: Result := _('Chiều 12–19h');
  else
    Result := _('Cao điểm 19–23h');
  end;
end;

{ ---------------------------------------------------------------- JSON / lịch sử }

function SpeedToJson(const R: TSpeedResult): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('when', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', R.When));
  Result.Add('server', R.Server);
  Result.Add('down', JF(R.DownMbps));
  Result.Add('up', JF(R.UpMbps));
  Result.Add('idleMs', JF(R.IdleMs));
  Result.Add('jitterMs', JF(R.IdleJitter));
  Result.Add('loadDownMs', JF(R.LoadDownMs));
  Result.Add('loadUpMs', JF(R.LoadUpMs));
  Result.Add('downBytes', R.DownBytes);
  Result.Add('upBytes', R.UpBytes);
  Result.Add('streams', R.Streams);
  Result.Add('seconds', R.Seconds);
  Result.Add('planDown', JF(R.DownPlan));
  Result.Add('planUp', JF(R.UpPlan));
  Result.Add('via', R.Via);
  if R.Err <> '' then
    Result.Add('error', R.Err);
end;

function IsoToDt(const S: string): TDateTime;
var
  y, mo, d, h, mi, se: Integer;
begin
  Result := 0;
  if Length(S) < 19 then
    Exit;
  y := StrToIntDef(Copy(S, 1, 4), 0);
  mo := StrToIntDef(Copy(S, 6, 2), 0);
  d := StrToIntDef(Copy(S, 9, 2), 0);
  h := StrToIntDef(Copy(S, 12, 2), 0);
  mi := StrToIntDef(Copy(S, 15, 2), 0);
  se := StrToIntDef(Copy(S, 18, 2), 0);
  if not TryEncodeDateTime(y, mo, d, h, mi, se, 0, Result) then
    Result := 0;
end;

function SpeedFromJson(O: TJSONObject): TSpeedResult;
begin
  Result := Default(TSpeedResult);
  Result.When := IsoToDt(O.Get('when', ''));
  Result.Server := O.Get('server', '');
  Result.DownMbps := O.Get('down', -1.0);
  Result.UpMbps := O.Get('up', -1.0);
  Result.IdleMs := O.Get('idleMs', -1.0);
  Result.IdleJitter := O.Get('jitterMs', -1.0);
  Result.LoadDownMs := O.Get('loadDownMs', -1.0);
  Result.LoadUpMs := O.Get('loadUpMs', -1.0);
  Result.DownBytes := O.Get('downBytes', Int64(0));
  Result.UpBytes := O.Get('upBytes', Int64(0));
  Result.Streams := O.Get('streams', 0);
  Result.Seconds := O.Get('seconds', 0);
  Result.DownPlan := O.Get('planDown', 0.0);
  Result.UpPlan := O.Get('planUp', 0.0);
  Result.Via := O.Get('via', '');
  Result.Err := O.Get('error', '');
end;

procedure SpeedAppend(const R: TSpeedResult);
var
  fn, line: string;
  o: TJSONObject;
  fs: TFileStream;
begin
  ForceDirectories(SpeedDir);
  fn := IncludeTrailingPathDelimiter(SpeedDir) + FormatDateTime('yyyy"-"mm', R.When) + '.jsonl';  {noi18n}
  o := SpeedToJson(R);
  try
    line := o.AsJSON + #10;
  finally
    o.Free;
  end;
  if FileExists(fn) then
    fs := TFileStream.Create(fn, fmOpenReadWrite or fmShareDenyWrite)
  else
    fs := TFileStream.Create(fn, fmCreate);
  try
    fs.Seek(0, soEnd);
    fs.WriteBuffer(line[1], Length(line));
  finally
    fs.Free;
  end;
end;

function SpeedLoad(Days: Integer): TSpeedResults;
var
  sr: TSearchRec;
  files, sl: TStringList;
  i, j: Integer;
  d: TJSONData;
  r: TSpeedResult;
  since: TDateTime;
begin
  Result := nil;
  if Days > 0 then
    since := Now - Days
  else
    since := 0;
  files := TStringList.Create;
  sl := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(SpeedDir) + '*.jsonl', faAnyFile, sr) = 0 then  {noi18n}
    begin
      repeat
        files.Add(sr.Name);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    files.Sort;
    for i := 0 to files.Count - 1 do
    begin
      // tệp theo tháng: bỏ tháng cũ hơn mốc
      if (since > 0) and (files[i] < FormatDateTime('yyyy"-"mm', since)) then
        Continue;
      try
        sl.LoadFromFile(IncludeTrailingPathDelimiter(SpeedDir) + files[i]);
      except
        Continue;
      end;
      for j := 0 to sl.Count - 1 do
      begin
        if Trim(sl[j]) = '' then
          Continue;
        try
          d := GetJSON(sl[j]);
        except
          Continue;
        end;
        try
          if d is TJSONObject then
          begin
            r := SpeedFromJson(TJSONObject(d));
            if (r.When > 0) and (r.When >= since) then
            begin
              SetLength(Result, Length(Result) + 1);
              Result[High(Result)] := r;
            end;
          end;
        finally
          d.Free;
        end;
      end;
    end;
  finally
    files.Free;
    sl.Free;
  end;
end;

{ ---------------------------------------------------------------- đo }

const
  MARK = 'TNKW ';   {noi18n}
  { cỡ yêu cầu tải xuống tăng dần: yêu cầu nhỏ cho thấy tiến độ sớm ở đường chậm, yêu cầu lớn giữ đường bận ở đường nhanh }
  DOWN_SIZES: array[0..4] of Int64 = (262144, 1048576, 4194304, 10485760, 26214400);
  UP_SIZES: array[0..3] of Int64 = (262144, 1048576, 4194304, 10485760);

var
  UpFiles: array[0..3] of string;
  UpLock: TCriticalSection;

function NullDev: string;
begin
  {$IFDEF WINDOWS}
  Result := 'NUL';  {noi18n}
  {$ELSE}
  Result := '/dev/null';  {noi18n}
  {$ENDIF}
end;

{ tệp ngẫu nhiên cho tải lên (không nén được) – tạo một lần trong thư mục tạm }
function UpFile(I: Integer): string;
var
  fs: TFileStream;
  buf: array of Byte;
  k: Integer;
  x: LongWord;
  left: Int64;
begin
  UpLock.Enter;
  try
    Result := UpFiles[I];
    if (Result <> '') and FileExists(Result) then
      Exit;
    Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tnk-up-' + IntToStr(UP_SIZES[I] div 1024) + 'k.bin';  {noi18n}
    if not (FileExists(Result) and (FileSizeOf(Result) = UP_SIZES[I])) then
    begin
      SetLength(buf, 65536);
      x := LongWord(GetTickCount64) or 1;
      fs := TFileStream.Create(Result, fmCreate);
      try
        left := UP_SIZES[I];
        while left > 0 do
        begin
          for k := 0 to High(buf) do
          begin
            // xorshift32 – đủ "ngẫu nhiên" để không nén được trên đường truyền
            x := x xor (x shl 13);
            x := x xor (x shr 17);
            x := x xor (x shl 5);
            buf[k] := Byte(x);
          end;
          fs.WriteBuffer(buf[0], Min(left, Length(buf)));
          Dec(left, Min(left, Length(buf)));
        end;
      finally
        fs.Free;
      end;
    end;
    UpFiles[I] := Result;
  finally
    UpLock.Leave;
  end;
end;

procedure AddProxy(A: TStrings);
begin
  if Store.Settings.Proxy <> '' then
  begin
    A.Add('--proxy');
    A.Add(Store.Settings.Proxy);
  end;
end;

type
  { một luồng tải: một tiến trình curl, nhiều yêu cầu nối tiếp trên cùng kết nối, đọc kết quả từng yêu cầu ngay khi xong }
  TStreamThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Url: string;
    Upload: Boolean;
    Deadline: QWord;
    Lock: TCriticalSection;
    Bytes, FirstBytes: Int64;     // byte đã xong · byte của yêu cầu đầu (khởi động)
    TFirst, TLast: QWord;         // lúc yêu cầu đầu xong · lúc yêu cầu cuối xong
    Done: Integer;
    Err: string;
    StopP: PBoolean;
    function Snap(out B: Int64; out T0, T1: QWord; out FB: Int64): Integer;
  end;

function TStreamThread.Snap(out B: Int64; out T0, T1: QWord; out FB: Int64): Integer;
begin
  Lock.Enter;
  try
    B := Bytes;
    T0 := TFirst;
    T1 := TLast;
    FB := FirstBytes;
    Result := Done;
  finally
    Lock.Leave;
  end;
end;

procedure TStreamThread.Execute;
var
  p: TProcess;
  a: TStringList;
  i, n, k, code: Integer;
  buf, pending, line: string;
  b: Int64;
  now_: QWord;
  parts: TStringArray;
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  a := TStringList.Create;
  p := TProcess.Create(nil);
  try
    p.Executable := CurlExe;
    if p.Executable = '' then
    begin
      Err := _('Không tìm thấy curl (Windows 10 trở lên, macOS, Linux đều có sẵn).');
      Exit;
    end;
    // mỗi yêu cầu: -o null + -w riêng; tải lên: tách nhóm bằng --next (mỗi nhóm một tệp)
    for i := 0 to 59 do
    begin
      if (i > 0) and Upload then
        a.Add('--next');
      if (i = 0) or Upload then
      begin
        a.Add('-sS');
        a.Add('-A');
        a.Add('tNetKit');  {noi18n}
        AddProxy(a);
        a.Add('-w');
        // -w ra stderr: stdout của curl là ống dẫn có bộ đệm – stderr ghi ngay từng yêu cầu (curl ≥ 7.63)
        a.Add('%{stderr}' + MARK + '%{http_code} %{size_download} %{size_upload}\n');  {noi18n}
      end;
      if Upload then
      begin
        k := Min(i, High(UP_SIZES));
        a.Add('--data-binary');
        a.Add('@' + UpFile(k));
        a.Add('-H');
        a.Add('Content-Type: application/octet-stream');  {noi18n}
        a.Add('-o');
        a.Add(NullDev);
        a.Add(Url);
      end
      else
      begin
        k := Min(i, High(DOWN_SIZES));
        a.Add('-o');
        a.Add(NullDev);
        a.Add(Url + IfThen(Pos('?', Url) > 0, '&', '?') + 'bytes=' + IntToStr(DOWN_SIZES[k]));  {noi18n}
      end;
    end;
    p.Parameters.Assign(a);
    p.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
    p.ShowWindow := swoHIDE;
    try
      p.Execute;
    except
      on E: Exception do
      begin
        Err := E.Message;
        Exit;
      end;
    end;
    pending := '';
    while True do
    begin
      n := p.Output.NumBytesAvailable;
      if n > 0 then
      begin
        SetLength(buf, n);
        n := p.Output.Read(buf[1], n);
        SetLength(buf, Max(0, n));
        pending := pending + buf;
        repeat
          i := Pos(#10, pending);
          if i = 0 then
            Break;
          line := Trim(Copy(pending, 1, i - 1));
          Delete(pending, 1, i);
          now_ := GetTickCount64;
          if StartsStr(Trim(MARK), line) then
          begin
            parts := Trim(Copy(line, Length(MARK), MaxInt)).Split([' ']);
            if Length(parts) >= 3 then
            begin
              code := StrToIntDef(parts[0], 0);
              if Upload then
                b := Round(StrToFloatDef(parts[2], 0, fs))
              else
                b := Round(StrToFloatDef(parts[1], 0, fs));
              if (code >= 200) and (code < 300) and (b > 0) then
              begin
                Lock.Enter;
                try
                  if Done = 0 then
                  begin
                    FirstBytes := b;
                    TFirst := now_;
                  end;
                  Inc(Bytes, b);
                  TLast := now_;
                  Inc(Done);
                finally
                  Lock.Leave;
                end;
              end
              else if (code <> 0) and (Err = '') then
                Err := 'HTTP ' + parts[0]  {noi18n}
              else if (code = 0) and (Done = 0) and (Err = '') then
                Err := _('Không kết nối được máy chủ đo.');
            end;
          end
          else if (line <> '') and (Err = '') and StartsStr('curl:', line) and (Done = 0) then  {noi18n}
            Err := line;
        until False;
      end
      else
      begin
        if not p.Running then
          Break;
        Sleep(15);
      end;
      if (GetTickCount64 >= Deadline) or Terminated or ((StopP <> nil) and StopP^) then
      begin
        p.Terminate(0);
        Break;
      end;
    end;
  finally
    p.Free;
    a.Free;
  end;
end;

{ trễ một yêu cầu nhỏ trên kết nối đã ấm (ms); -1 nếu lỗi. Count yêu cầu nối tiếp, bỏ yêu cầu đầu (bắt tay) }
function HttpRtts(const Base: string; Count: Integer): TStringArray;
var
  a: array of string;
  outp, l: string;
  sl: TStringList;
  i, k: Integer;
  pre, st: Double;
  fs: TFormatSettings;
  parts: TStringArray;

  procedure Push(const V: string);
  begin
    SetLength(a, Length(a) + 1);
    a[High(a)] := V;
  end;

begin
  Result := nil;
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  a := nil;
  Push('-sS');
  Push('--max-time');
  Push('10');
  Push('-A');
  Push('tNetKit');  {noi18n}
  if Store.Settings.Proxy <> '' then
  begin
    Push('--proxy');
    Push(Store.Settings.Proxy);
  end;
  Push('-w');
  Push(MARK + '%{http_code} %{time_pretransfer} %{time_starttransfer}\n');  {noi18n}
  for i := 1 to Count do
  begin
    Push('-o');
    Push(NullDev);
    Push(Base + '__down?bytes=0');  {noi18n}
  end;
  if CurlExe = '' then
    Exit;
  RunCapture(CurlExe, a, outp, 15000);
  sl := TStringList.Create;
  try
    sl.Text := outp;
    k := 0;
    for i := 0 to sl.Count - 1 do
    begin
      l := Trim(sl[i]);
      if not StartsStr(Trim(MARK), l) then
        Continue;
      Inc(k);
      parts := Trim(Copy(l, Length(MARK), MaxInt)).Split([' ']);
      if (k = 1) or (Length(parts) < 3) or (StrToIntDef(parts[0], 0) div 100 <> 2) then
        Continue;
      pre := StrToFloatDef(parts[1], -1, fs);
      st := StrToFloatDef(parts[2], -1, fs);
      if (pre >= 0) and (st >= pre) then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := FloatToStr((st - pre) * 1000, fs);
      end;
    end;
  finally
    sl.Free;
  end;
end;

function Median(var V: array of Double): Double;
var
  i, j: Integer;
  t: Double;
begin
  if Length(V) = 0 then
    Exit(-1);
  for i := 0 to High(V) - 1 do
    for j := i + 1 to High(V) do
      if V[j] < V[i] then
      begin
        t := V[i];
        V[i] := V[j];
        V[j] := t;
      end;
  if Odd(Length(V)) then
    Result := V[Length(V) div 2]
  else
    Result := (V[Length(V) div 2 - 1] + V[Length(V) div 2]) / 2;
end;

type
  { đo trễ khi có tải: mỗi ~0,7 giây một curl mới (kết nối riêng), lấy trễ yêu cầu thứ hai }
  TLoadProbe = class(TThread)
  protected
    procedure Execute; override;
  public
    Base: string;
    Lock: TCriticalSection;
    Vals: array of Double;
    function Med: Double;
  end;

procedure TLoadProbe.Execute;
var
  r: TStringArray;
  fs: TFormatSettings;
  v: Double;
  t: QWord;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  Sleep(1200);   // chờ các luồng tải lấp đầy hàng đợi
  while not Terminated do
  begin
    t := GetTickCount64;
    r := HttpRtts(Base, 2);
    if (Length(r) > 0) and not Terminated then
    begin
      v := StrToFloatDef(r[0], -1, fs);
      if v >= 0 then
      begin
        Lock.Enter;
        try
          SetLength(Vals, Length(Vals) + 1);
          Vals[High(Vals)] := v;
        finally
          Lock.Leave;
        end;
      end;
    end;
    while (GetTickCount64 - t < 700) and not Terminated do
      Sleep(20);
  end;
end;

function TLoadProbe.Med: Double;
var
  c: array of Double;
begin
  Lock.Enter;
  try
    c := Copy(Vals);
  finally
    Lock.Leave;
  end;
  Result := Median(c);
end;

constructor TSpeedMeter.Create;
begin
  FLock := TCriticalSection.Create;
end;

destructor TSpeedMeter.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TSpeedMeter.SetProg(Phase: Integer; Mbps, LoadMs: Double; Pct: Integer);
begin
  FLock.Enter;
  try
    FProg.Phase := Phase;
    FProg.Mbps := Mbps;
    FProg.LoadMs := LoadMs;
    FProg.Pct := Pct;
  finally
    FLock.Leave;
  end;
end;

function TSpeedMeter.Progress: TSpeedProgress;
begin
  FLock.Enter;
  try
    Result := FProg;
  finally
    FLock.Leave;
  end;
end;

function TSpeedMeter.Run(const Server: string; Streams, Seconds: Integer; Emit: TEmitProc): TSpeedResult;
var
  base: string;

  { một chiều đo: trả Mb/s (-1 lỗi), trễ khi có tải }
  function Phase(Up: Boolean; Ph: Integer; out LoadMs: Double; out TotalBytes: Int64; out Err: string): Double;
  var
    th: array of TStreamThread;
    pr: TLoadProbe;
    lk: TCriticalSection;
    i, d: Integer;
    t0, dl, a0, a1, f0, f1: QWord;
    b, sumRate: Double;
    bb, fbb: Int64;
    live: Double;
  begin
    Result := -1;
    LoadMs := -1;
    TotalBytes := 0;
    Err := '';
    lk := TCriticalSection.Create;
    SetLength(th, Streams);
    t0 := GetTickCount64;
    dl := t0 + QWord(Seconds) * 1000;
    for i := 0 to High(th) do
    begin
      th[i] := TStreamThread.Create(True);
      th[i].FreeOnTerminate := False;
      th[i].Url := base + IfThen(Up, '__up', '__down');  {noi18n}
      th[i].Upload := Up;
      th[i].Deadline := dl;
      th[i].Lock := lk;
      th[i].StopP := @Stop;
      th[i].Start;
    end;
    pr := TLoadProbe.Create(True);
    pr.FreeOnTerminate := False;
    pr.Base := base;
    pr.Lock := TCriticalSection.Create;
    pr.Start;
    try
      // tiến độ sống: cộng byte đã xong / thời gian
      while GetTickCount64 < dl + 400 do
      begin
        if Stop then
          Break;
        b := 0;
        for i := 0 to High(th) do
        begin
          th[i].Snap(bb, a0, a1, fbb);
          b := b + bb;
        end;
        live := b * 8 / 1e6 / Max(0.5, (GetTickCount64 - t0) / 1000);
        SetProg(Ph, live, pr.Med, EnsureRange(Integer((GetTickCount64 - t0) * 100 div QWord(Seconds * 1000)), 0, 100));
        Sleep(200);
        d := 0;
        for i := 0 to High(th) do
          if th[i].Finished then
            Inc(d);
        if d = Length(th) then
          Break;
      end;
      for i := 0 to High(th) do
        th[i].WaitFor;
      pr.Terminate;
      pr.WaitFor;
      LoadMs := pr.Med;
      { tốc độ = tổng tốc độ từng luồng ở trạng thái ổn định (bỏ yêu cầu khởi động đầu tiên khi có ≥ 2 yêu cầu xong) }
      sumRate := 0;
      for i := 0 to High(th) do
      begin
        d := th[i].Snap(bb, f0, f1, fbb);
        Inc(TotalBytes, bb);
        if (d >= 2) and (f1 > f0) then
          sumRate := sumRate + (bb - fbb) * 8 / 1e6 / ((f1 - f0) / 1000)
        else if (d = 1) and (f1 > t0) then
          sumRate := sumRate + bb * 8 / 1e6 / ((f1 - t0) / 1000);
        if (Err = '') and (th[i].Err <> '') then
          Err := th[i].Err;
      end;
      if TotalBytes > 0 then
      begin
        Result := sumRate;
        Err := '';
      end
      else if Err = '' then
        Err := _('Không nhận được dữ liệu từ máy chủ đo.');
    finally
      for i := 0 to High(th) do
        th[i].Free;
      pr.Lock.Free;
      pr.Free;
      lk.Free;
    end;
  end;

var
  r: TStringArray;
  v: array of Double;
  i: Integer;
  fs: TFormatSettings;
  e1, e2: string;
  jit: Double;
begin
  Result := Default(TSpeedResult);
  Result.When := Now;
  base := Trim(Server);
  if base = '' then
    base := SPEED_DEF_SERVER;
  if not EndsStr('/', base) then
    base := base + '/';
  Result.Server := base;
  Streams := EnsureRange(Streams, 1, 16);
  Seconds := EnsureRange(Seconds, 3, 60);
  Result.Streams := Streams;
  Result.Seconds := Seconds;
  Result.DownMbps := -1;
  Result.UpMbps := -1;
  Result.IdleMs := -1;
  Result.IdleJitter := -1;
  Result.LoadDownMs := -1;
  Result.LoadUpMs := -1;
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  if CurlExe = '' then
  begin
    Result.Err := _('Không tìm thấy curl (Windows 10 trở lên, macOS, Linux đều có sẵn).');
    Exit;
  end;
  // 1. trễ khi rảnh: 9 yêu cầu nối tiếp trên một kết nối, bỏ yêu cầu đầu
  SetProg(1, 0, -1, 0);
  if Assigned(Emit) then
    Emit(_('Đo độ trễ khi rảnh…'));
  r := HttpRtts(base, 9);
  v := nil;
  for i := 0 to High(r) do
  begin
    SetLength(v, Length(v) + 1);
    v[High(v)] := StrToFloatDef(r[i], 0, fs);
  end;
  if Length(v) >= 2 then
  begin
    jit := 0;
    for i := 1 to High(v) do
      jit := jit + Abs(v[i] - v[i - 1]);
    Result.IdleJitter := jit / High(v);
  end;
  Result.IdleMs := Median(v);
  if Length(v) = 0 then
  begin
    Result.Err := _('Không kết nối được máy chủ đo.') + ' ' + base;
    SetProg(4, 0, -1, 100);
    Exit;
  end;
  if Stop then
    Exit;
  // 2. tải xuống
  if Assigned(Emit) then
    Emit(Format(_('Đo tải xuống (%d luồng, %d giây)…'), [Streams, Seconds]));
  Result.DownMbps := Phase(False, 2, Result.LoadDownMs, Result.DownBytes, e1);
  if Stop then
    Exit;
  // 3. tải lên
  if Assigned(Emit) then
    Emit(Format(_('Đo tải lên (%d luồng, %d giây)…'), [Streams, Seconds]));
  Result.UpMbps := Phase(True, 3, Result.LoadUpMs, Result.UpBytes, e2);
  if (Result.DownMbps < 0) and (Result.UpMbps < 0) then
    Result.Err := IfThen(e1 <> '', e1, e2)
  else if Result.DownMbps < 0 then
    Result.Err := _('Tải xuống: ') + e1
  else if Result.UpMbps < 0 then
    Result.Err := _('Tải lên: ') + e2;
  SetProg(4, 0, -1, 100);
end;

constructor TSpeedThread.Create(const AServer: string; AStreams, ASeconds: Integer);
begin
  Meter := TSpeedMeter.Create;
  Server := AServer;
  Streams := AStreams;
  Seconds := ASeconds;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TSpeedThread.Destroy;
begin
  Meter.Stop := True;
  inherited Destroy;
  Meter.Free;
end;

procedure TSpeedThread.Execute;
begin
  try
    Res := Meter.Run(Server, Streams, Seconds, nil);
  except
    on E: Exception do
    begin
      Res := Default(TSpeedResult);
      Res.When := Now;
      Res.DownMbps := -1;
      Res.UpMbps := -1;
      Res.Err := E.Message;
    end;
  end;
end;

{ ---------------------------------------------------------------- thống kê / văn bản }

procedure SpeedByHour(const A: TSpeedResults; OkPct: Integer; out H: array of TSpeedAgg);
var
  i, hr: Integer;
  ld: Double;
begin
  for i := 0 to High(H) do
  begin
    H[i] := Default(TSpeedAgg);
    H[i].MinDown := -1;
  end;
  for i := 0 to High(A) do
  begin
    if (A[i].Err <> '') and (A[i].DownMbps < 0) then
      Continue;
    hr := HourOf(A[i].When);
    if hr > High(H) then
      Continue;
    Inc(H[hr].N);
    H[hr].SumDown := H[hr].SumDown + Max(0, A[i].DownMbps);
    H[hr].SumUp := H[hr].SumUp + Max(0, A[i].UpMbps);
    if (H[hr].MinDown < 0) or (A[i].DownMbps < H[hr].MinDown) then
      H[hr].MinDown := A[i].DownMbps;
    if PlanPct(A[i].DownMbps, A[i].DownPlan) >= OkPct then
      Inc(H[hr].OkDown);
    if PlanPct(A[i].UpMbps, A[i].UpPlan) >= OkPct then
      Inc(H[hr].OkUp);
    ld := Max(A[i].LoadDownMs, A[i].LoadUpMs);
    if ld >= 0 then
    begin
      H[hr].SumLoad := H[hr].SumLoad + ld;
      Inc(H[hr].NLoad);
    end;
  end;
end;

function SpeedResultText(const R: TSpeedResult; OkPct: Integer): string;
var
  pd, pu: Double;
begin
  Result := FormatDateTime('dd"/"mm"/"yyyy hh:nn', R.When) + ' · ' + R.Server + LineEnding;
  if R.Err <> '' then
    Result := Result + _('Lỗi: ') + R.Err + LineEnding;
  pd := PlanPct(R.DownMbps, R.DownPlan);
  pu := PlanPct(R.UpMbps, R.UpPlan);
  Result := Result + _('Tải xuống: ') + MbpsText(R.DownMbps) + IfThen(pd >= 0, Format(' (%.0f%% ' + _('gói') + ')', [pd]), '') + LineEnding +  {noi18n}
    _('Tải lên: ') + MbpsText(R.UpMbps) + IfThen(pu >= 0, Format(' (%.0f%% ' + _('gói') + ')', [pu]), '') + LineEnding +  {noi18n}
    _('Trễ khi rảnh: ') + MsText(R.IdleMs) + IfThen(R.IdleJitter >= 0, ' · jitter ' + MsText(R.IdleJitter), '') + LineEnding +  {noi18n}
    _('Trễ khi tải xuống / tải lên: ') + MsText(R.LoadDownMs) + ' / ' + MsText(R.LoadUpMs) +
    IfThen(RpmOf(Max(R.LoadDownMs, R.LoadUpMs)) > 0, ' · ' + IntToStr(RpmOf(Max(R.LoadDownMs, R.LoadUpMs))) + ' RPM', '') + LineEnding +  {noi18n}
    _('Bufferbloat: ') + BloatText(BloatGrade(R)) + LineEnding +
    Format(_('%d luồng song song · %d giây mỗi chiều'), [R.Streams, R.Seconds]);
  if (R.DownPlan > 0) and (R.Err = '') then
    Result := Result + LineEnding + IfThen(SpeedOk(R, OkPct), Format(_('Đạt ngưỡng %d%% gói cước.'), [OkPct]),
      Format(_('DƯỚI ngưỡng %d%% gói cước.'), [OkPct]));
end;

function SpeedSummaryText(const A: TSpeedResults; Cfg: TSpeedCfg): string;
var
  h: array[0..23] of TSpeedAgg;
  slot: array[0..3] of TSpeedAgg;
  i, s, n, below: Integer;
begin
  SpeedByHour(A, Cfg.OkPct, h);
  for s := 0 to 3 do
    slot[s] := Default(TSpeedAgg);
  for i := 0 to 23 do
  begin
    s := SlotOf(i);
    Inc(slot[s].N, h[i].N);
    Inc(slot[s].OkDown, h[i].OkDown);
    Inc(slot[s].OkUp, h[i].OkUp);
    slot[s].SumDown := slot[s].SumDown + h[i].SumDown;
    slot[s].SumUp := slot[s].SumUp + h[i].SumUp;
  end;
  n := 0;
  below := 0;
  for i := 0 to High(A) do
    if A[i].Err = '' then
    begin
      Inc(n);
      if (A[i].DownPlan > 0) and not SpeedOk(A[i], Cfg.OkPct) then
        Inc(below);
    end;
  Result := Format(_('Gói cước: %s xuống / %s lên · ngưỡng %d%%'), [MbpsText(Cfg.DownPlan), MbpsText(Cfg.UpPlan), Cfg.OkPct]) + LineEnding +
    Format(_('Số lần đo: %d · dưới ngưỡng: %d'), [n, below]) + LineEnding;
  for s := 0 to 3 do
    if slot[s].N > 0 then
      Result := Result + Format('  %-18s %3d  ' + _('xuống TB') + ' %-12s %3.0f%% ' + _('đạt') + '  ' + _('lên TB') + ' %-12s %3.0f%% ' + _('đạt'),  {noi18n}
        [SlotName(s), slot[s].N, MbpsText(slot[s].SumDown / slot[s].N), slot[s].OkDown * 100 / slot[s].N,
         MbpsText(slot[s].SumUp / slot[s].N), slot[s].OkUp * 100 / slot[s].N]) + LineEnding;
end;

{ trung bình % gói cước của các lần đo trong giờ H (-1 nếu không có gói / không có lần đo) }
function AvgPctAt(const A: TSpeedResults; H: Integer; Up: Boolean): Double;
var
  i, n: Integer;
  p, s: Double;
begin
  s := 0;
  n := 0;
  for i := 0 to High(A) do
  begin
    if (H >= 0) and (HourOf(A[i].When) <> H) then
      Continue;
    if Up then
      p := PlanPct(A[i].UpMbps, A[i].UpPlan)
    else
      p := PlanPct(A[i].DownMbps, A[i].DownPlan);
    if p < 0 then
      Continue;
    s := s + p;
    Inc(n);
  end;
  if n = 0 then
    Result := -1
  else
    Result := s / n;
end;

function SpeedHourSvg(const A: TSpeedResults; OkPct: Integer; W: Integer): string;
const
  H = 230;
  L = 44;
  B = 30;
  T = 14;
var
  hh: array[0..23] of TSpeedAgg;
  i, x, cw, y0, yv: Integer;
  pd, pu, maxP: Double;
  fs: TFormatSettings;

  function Y(P: Double): Integer;
  begin
    Result := y0 - Round(Min(P, maxP) * (H - B - T) / maxP);
  end;

begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  SpeedByHour(A, OkPct, hh);
  maxP := 120;
  cw := (W - L - 10) div 24;
  y0 := H - B;
  Result := Format('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="100%%" font-family="sans-serif" font-size="11">', [W, H]);  {noi18n}
  // khung cao điểm
  Result := Result + Format('<rect x="%d" y="%d" width="%d" height="%d" fill="#FEF3C7"/>', [L + SPEED_PEAK_FROM * cw, T, (SPEED_PEAK_TO - SPEED_PEAK_FROM) * cw, y0 - T]);  {noi18n}
  for i := 0 to 4 do
  begin
    yv := Y(i * 30);
    Result := Result + Format('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#E2E8F0"/><text x="%d" y="%d" text-anchor="end" fill="#64748B">%d%%</text>',  {noi18n}
      [L, yv, L + 24 * cw, yv, L - 6, yv + 4, i * 30]);
  end;
  for i := 0 to 23 do
  begin
    x := L + i * cw;
    if hh[i].N > 0 then
    begin
      pd := AvgPctAt(A, i, False);
      pu := AvgPctAt(A, i, True);
      if pd >= 0 then
        Result := Result + Format('<rect x="%d" y="%d" width="%d" height="%d" fill="#2563EB"><title>%dh: %.0f%%</title></rect>',  {noi18n}
          [x + 3, Y(pd), cw div 2 - 3, y0 - Y(pd), i, pd]);
      if pu >= 0 then
        Result := Result + Format('<rect x="%d" y="%d" width="%d" height="%d" fill="#7C3AED"><title>%dh: %.0f%%</title></rect>',  {noi18n}
          [x + cw div 2, Y(pu), cw div 2 - 3, y0 - Y(pu), i, pu]);
    end;
    if i mod 3 = 0 then
      Result := Result + Format('<text x="%d" y="%d" text-anchor="middle" fill="#64748B">%dh</text>', [x + cw div 2, H - 10, i]);  {noi18n}
  end;
  yv := Y(OkPct);
  Result := Result + Format('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#DC2626" stroke-dasharray="5 4"/><text x="%d" y="%d" fill="#DC2626">%d%%</text>',  {noi18n}
    [L, yv, L + 24 * cw, yv, L + 24 * cw - 28, yv - 4, OkPct]);
  Result := Result + '</svg>';  {noi18n}
end;

function SpeedDue(Cfg: TSpeedCfg; NowT: TDateTime): Boolean;
var
  h: Integer;
begin
  Result := False;
  if (Cfg.EveryHours <= 0) and not Cfg.PeakHourly then
    Exit;
  if (Cfg.EveryHours > 0) and (NowT - Cfg.LastRun >= Cfg.EveryHours / 24 - 1 / (24 * 60)) then
    Exit(True);
  // khung cao điểm: mỗi giờ một lần
  h := HourOf(NowT);
  if Cfg.PeakHourly and IsPeakHour(h) and ((HourOf(Cfg.LastRun) <> h) or (NowT - Cfg.LastRun > 1 / 24)) then
    Exit(True);
end;

function SpeedScheduleAlerts(Cfg: TSpeedCfg; const R: TSpeedResult): TAlertArray;
begin
  Result := nil;
  if (R.Err <> '') or (R.DownPlan <= 0) then
    Exit;
  if SpeedOk(R, Cfg.OkPct) then
  begin
    Cfg.BelowRun := 0;
    Exit;
  end;
  Inc(Cfg.BelowRun);
  if Cfg.BelowRun = 2 then
    AddAlert(Result, akSpeed, 1, 'speed', '',  {noi18n}
      Format(_('Tốc độ Internet dưới %d%% gói cước 2 lần liên tiếp'), [Cfg.OkPct]),
      Format(_('Lần gần nhất: tải xuống %s / gói %s · tải lên %s / gói %s.'),
        [MbpsText(R.DownMbps), MbpsText(R.DownPlan), MbpsText(R.UpMbps), MbpsText(R.UpPlan)]));
end;

function RunDueSpeed(NowT: TDateTime; out R: TSpeedResult; out Alerts: TAlertArray; Emit: TEmitProc): Boolean;
var
  c: TSpeedCfg;
  m: TSpeedMeter;
begin
  Result := False;
  R := Default(TSpeedResult);
  Alerts := nil;
  if not ProAllowed(pfSpeedSched) then
    Exit;
  c := TSpeedCfg.Create;
  try
    c.Load(SpeedCfgFile);
    if not SpeedDue(c, NowT) then
      Exit;
    m := TSpeedMeter.Create;
    try
      AuditLog('speedtest', 'schedule ' + c.ServerUrl);  {noi18n}
      R := m.Run(c.ServerUrl, c.Streams, c.Seconds, Emit);
    finally
      m.Free;
    end;
    R.DownPlan := c.DownPlan;
    R.UpPlan := c.UpPlan;
    R.Via := 'schedule';  {noi18n}
    SpeedAppend(R);
    c.LastRun := NowT;
    Alerts := SpeedScheduleAlerts(c, R);
    c.Save(SpeedCfgFile);
    Result := True;
  finally
    c.Free;
  end;
end;

{ ---------------------------------------------------------------- báo cáo }

function LatestLineQual: TLineQual;
var
  sr: TSearchRec;
  best, err: string;
begin
  Result := nil;
  best := '';
  if FindFirst(IncludeTrailingPathDelimiter(LineQualDir) + 'lq-*.json', faAnyFile, sr) = 0 then  {noi18n}
  begin
    repeat
      if sr.Name > best then
        best := sr.Name;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  if best <> '' then
  begin
    Result := TLineQual.Create;
    if not Result.FromJson(ReadText(IncludeTrailingPathDelimiter(LineQualDir) + best), err) then
      FreeAndNil(Result);
  end
  else if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
    Result := DemoLineQual;
end;

function SpeedReportDoc(const A: TSpeedResults; Cfg: TSpeedCfg; Days: Integer; Clean: Boolean; const Org: string;
  const Author: string): TReportDoc;
var
  h: array[0..23] of TSpeedAgg;
  slot: array[0..3] of TSpeedAgg;
  i, s, n, below, belowPeak, nPeak, worst: Integer;
  b: TRBlock;
  sumD, sumU, sumL, ld: Double;
  nL: Integer;
  q: TLineQual;
  sg: TLqSeg;
  st: TLqStat;
  d0, d1: TDateTime;
  adv, period: string;
begin
  SpeedByHour(A, Cfg.OkPct, h);
  for s := 0 to 3 do
    slot[s] := Default(TSpeedAgg);
  for i := 0 to 23 do
  begin
    s := SlotOf(i);
    Inc(slot[s].N, h[i].N);
    Inc(slot[s].OkDown, h[i].OkDown);
    Inc(slot[s].OkUp, h[i].OkUp);
    slot[s].SumDown := slot[s].SumDown + h[i].SumDown;
    slot[s].SumUp := slot[s].SumUp + h[i].SumUp;
    slot[s].SumLoad := slot[s].SumLoad + h[i].SumLoad;
    Inc(slot[s].NLoad, h[i].NLoad);
  end;
  n := 0;
  below := 0;
  belowPeak := 0;
  nPeak := 0;
  sumD := 0;
  sumU := 0;
  sumL := 0;
  nL := 0;
  d0 := 0;
  d1 := 0;
  for i := 0 to High(A) do
  begin
    if A[i].Err <> '' then
      Continue;
    Inc(n);
    if (d0 = 0) or (A[i].When < d0) then
      d0 := A[i].When;
    if A[i].When > d1 then
      d1 := A[i].When;
    sumD := sumD + Max(0, A[i].DownMbps);
    sumU := sumU + Max(0, A[i].UpMbps);
    ld := Max(A[i].LoadDownMs, A[i].LoadUpMs);
    if ld >= 0 then
    begin
      sumL := sumL + ld;
      Inc(nL);
    end;
    if IsPeakHour(HourOf(A[i].When)) then
      Inc(nPeak);
    if (A[i].DownPlan > 0) and not SpeedOk(A[i], Cfg.OkPct) then
    begin
      Inc(below);
      if IsPeakHour(HourOf(A[i].When)) then
        Inc(belowPeak);
    end;
  end;
  if n > 0 then
    period := FormatDateTime('dd"/"mm"/"yyyy', d0) + ' – ' + FormatDateTime('dd"/"mm"/"yyyy', d1)
  else
    period := '–';
  Result := NewReportDoc(_('Báo cáo tốc độ Internet so với gói cước'),
    IfThen(Cfg.Isp <> '', Cfg.Isp + ' · ', '') + period, Now, Clean, Org, Author,
    Format(_('Ngưỡng đạt %d%% tốc độ gói cước, khung cao điểm 19–23h theo FCC Measuring Broadband America; trễ khi có tải theo IETF draft-ietf-ippm-responsiveness.'), [Cfg.OkPct]));
  AddKpis(Result,
    [IntToStr(n), IfThen(n > 0, MbpsText(sumD / Max(1, n)), '–'), IfThen(n > 0, MbpsText(sumU / Max(1, n)), '–'),
     IfThen(n > 0, FormatFloat('0', (n - below) * 100 / Max(1, n)) + '%', '–'), IntToStr(below), IfThen(nL > 0, MsText(sumL / Max(1, nL)), '–')],
    [_('Lần đo'), Format(_('Tải xuống TB (gói %s)'), [MbpsText(Cfg.DownPlan)]), Format(_('Tải lên TB (gói %s)'), [MbpsText(Cfg.UpPlan)]),
     _('Lần đạt ngưỡng'), _('Lần dưới ngưỡng'), _('Trễ khi có tải TB')],
    [RS_NORMAL, RS_NORMAL, RS_NORMAL, IfThen((n > 0) and (below * 5 > n), RS_DANGER, RS_OK), IfThen(below > 0, RS_WARN, RS_OK), RS_NORMAL]);
  if Cfg.DownPlan <= 0 then
    AddPara(Result, _('Chưa nhập gói cước – không tính được % đạt. Nhập gói cước (Mb/s tải xuống / tải lên) rồi xuất lại.'), RS_WARN)
  else if n = 0 then
    AddPara(Result, _('Chưa có lần đo nào trong khoảng thời gian này.'), RS_WARN)
  else
  begin
    worst := -1;
    for s := 0 to 3 do
      if (slot[s].N > 0) and ((worst < 0) or (slot[s].OkDown / slot[s].N < slot[worst].OkDown / slot[worst].N)) then
        worst := s;
    if below = 0 then
      AddPara(Result, Format(_('Mọi lần đo đều đạt từ %d%% tốc độ gói cước trở lên.'), [Cfg.OkPct]), RS_OK)
    else
      AddPara(Result, Format(_('%d/%d lần đo dưới %d%% gói cước (%d lần trong khung cao điểm 19–23h). Khung giờ kém nhất: %s.'),
        [below, n, Cfg.OkPct, belowPeak, SlotName(worst)]), IfThen(below * 5 > n, RS_DANGER, RS_WARN));
  end;
  AddHeading(Result, _('Theo khung giờ'));
  b := NewTable([_('Khung giờ'), _('Lần đo'), _('Tải xuống TB'), _('% đạt (xuống)'), _('Tải lên TB'), _('% đạt (lên)'), _('Trễ khi có tải')],
    [20, 10, 15, 13, 15, 13, 14]);
  for s := 0 to 3 do
    if slot[s].N > 0 then
      AddRow(b, [Cell(SlotName(s), IfThen(s = 3, RS_BOLD, RS_NORMAL)), Cell(IntToStr(slot[s].N)),
        Cell(MbpsText(slot[s].SumDown / slot[s].N)),
        Cell(FormatFloat('0', slot[s].OkDown * 100 / slot[s].N) + '%', IfThen(slot[s].OkDown * 100 < 80 * slot[s].N, RS_WARN, RS_OK)),  {noi18n}
        Cell(MbpsText(slot[s].SumUp / slot[s].N)),
        Cell(FormatFloat('0', slot[s].OkUp * 100 / slot[s].N) + '%', IfThen(slot[s].OkUp * 100 < 80 * slot[s].N, RS_WARN, RS_OK)),  {noi18n}
        Cell(IfThen(slot[s].NLoad > 0, MsText(slot[s].SumLoad / Max(1, slot[s].NLoad)), '–'))])
    else
      AddRow(b, [Cell(SlotName(s), RS_MUTED), Cell('0', RS_MUTED), Cell('–'), Cell('–'), Cell('–'), Cell('–'), Cell('–')]);
  AddBlock(Result, b);
  AddPara(Result, _('% đạt = tỉ lệ lần đo có tốc độ từ ngưỡng trở lên. FCC coi đường truyền "ổn định" khi đạt ngưỡng ở ít nhất 80% lần đo giờ cao điểm.'));
  AddHeading(Result, _('Theo giờ trong ngày (% gói cước)'));
  AddSvg(Result, SpeedHourSvg(A, Cfg.OkPct));
  AddPara(Result, _('Cột xanh: tải xuống · cột tím: tải lên · nét đứt đỏ: ngưỡng · nền vàng: khung cao điểm 19–23h.'));
  AddHeading(Result, Format(_('Lần đo dưới ngưỡng (%d)'), [below]));
  if below = 0 then
    AddPara(Result, _('Không có.'))
  else
  begin
    b := NewTable([_('Lúc'), _('Tải xuống'), _('Tải lên'), _('Trễ khi rảnh'), _('Trễ khi có tải'), _('Cách đo')], [20, 18, 18, 14, 16, 14]);
    s := 0;
    for i := High(A) downto 0 do
      if (A[i].Err = '') and (A[i].DownPlan > 0) and not SpeedOk(A[i], Cfg.OkPct) then
      begin
        AddRow(b, [Cell(FormatDateTime('dd"/"mm hh:nn', A[i].When), IfThen(IsPeakHour(HourOf(A[i].When)), RS_BOLD, RS_MONO)),
          Cell(MbpsText(A[i].DownMbps), IfThen(PlanPct(A[i].DownMbps, A[i].DownPlan) < Cfg.OkPct, RS_DANGER, RS_NORMAL),
            Format('%.0f%%', [PlanPct(A[i].DownMbps, A[i].DownPlan)])),  {noi18n}
          Cell(MbpsText(A[i].UpMbps), IfThen(PlanPct(A[i].UpMbps, A[i].UpPlan) < Cfg.OkPct, RS_DANGER, RS_NORMAL),
            Format('%.0f%%', [PlanPct(A[i].UpMbps, A[i].UpPlan)])),  {noi18n}
          Cell(MsText(A[i].IdleMs)), Cell(MsText(Max(A[i].LoadDownMs, A[i].LoadUpMs))),
          Cell(IfThen(A[i].Via = 'schedule', _('theo lịch'), _('đo tay')), RS_MUTED)]);  {noi18n}
        Inc(s);
        if s >= 60 then
          Break;
      end;
    AddBlock(Result, b);
  end;
  q := LatestLineQual;
  if q <> nil then
  try
    AddHeading(Result, _('Độ trễ, jitter, mất gói (đo đường truyền 3 chặng gần nhất)'));
    AddPara(Result, FormatDateTime('dd"/"mm"/"yyyy hh:nn', q.Started) + ' · ' + LqDurText(q.DurationMs) + ' – ' + q.Verdict(adv), RS_BOLD);
    b := NewTable([_('Chặng'), _('Đích'), _('Trễ TB'), 'P95', 'Jitter', _('Mất gói')], [26, 22, 13, 13, 13, 13]);  {noi18n}
    for sg := Low(TLqSeg) to High(TLqSeg) do
    begin
      st := q.Stat(sg);
      if st.Sent = 0 then
        Continue;
      AddRow(b, [Cell(SegName(sg), RS_BOLD), Cell(q.Targets[sg].Host, RS_MONO),
        Cell(IfThen(st.Got > 0, MsText(st.Avg), '–')), Cell(IfThen(st.Got > 0, MsText(st.P95), '–')),
        Cell(IfThen(st.Got > 0, MsText(st.Jitter), '–')),
        Cell(FormatFloat('0.0', (st.Sent - st.Got) * 100 / st.Sent) + '%', IfThen((st.Sent - st.Got) * 100 >= st.Sent, RS_WARN, RS_NORMAL))]);  {noi18n}
    end;
    AddBlock(Result, b);
    AddPara(Result, _('Jitter theo RFC 3550. Lỗi ở chặng nhà mạng (hop đầu ngoài router) là bằng chứng sự cố nằm ngoài mạng nhà bạn.'));
  finally
    q.Free;
  end;
  AddHeading(Result, _('Nội dung gửi nhà mạng'));
  AddPara(Result, Format(_('Thuê bao: %s · Gói cước: %s tải xuống / %s tải lên.'),
    [IfThen(Cfg.Account <> '', Cfg.Account, '……………'), MbpsText(Cfg.DownPlan), MbpsText(Cfg.UpPlan)]), RS_NORMAL);
  if n > 0 then
    AddPara(Result, Format(_('Từ %s đến %s, chúng tôi đo %d lần bằng HTTP(S) tới máy chủ %s (%d luồng song song, %d giây mỗi chiều).'),
      [FormatDateTime('dd"/"mm"/"yyyy', d0), FormatDateTime('dd"/"mm"/"yyyy', d1), n, Cfg.ServerUrl, Cfg.Streams, Cfg.Seconds]) + ' ' +
      Format(_('%d lần tốc độ thấp hơn %d%% gói cước, trong đó %d/%d lần ở khung cao điểm 19–23h.'), [below, Cfg.OkPct, belowPeak, nPeak]) + ' ' +
      _('Đề nghị nhà mạng kiểm tra đường truy nhập và băng thông giờ cao điểm.'), RS_NORMAL);
  AddPara(Result, _('Cách đo: tải dữ liệu thật qua HTTP(S) nhiều luồng song song (tinh thần RFC 6349 – thông lượng TCP), bỏ giai đoạn khởi động.') + ' ' +
    _('Trễ khi có tải đo trên kết nối riêng trong lúc đang tải (IETF draft-ietf-ippm-responsiveness).') + ' ' +
    _('Nên đo bằng máy cắm dây trực tiếp vào modem; đo qua Wi-Fi có thể thấp hơn gói cước vì sóng yếu, không phải lỗi nhà mạng.'));
  if Days > 0 then
    AddPara(Result, Format(_('Khoảng thời gian: %d ngày gần nhất.'), [Days]));
end;

{ ---------------------------------------------------------------- bản mẫu }

function DemoSpeed: TSpeedResults;
var
  d, h, k: Integer;
  t: TDateTime;
  f: Double;
  r: TSpeedResult;
begin
  Result := nil;
  RandSeed := 7;
  for d := 13 downto 0 do
    for h := 0 to 23 do
    begin
      if not ((h mod 3 = 0) or IsPeakHour(h)) then
        Continue;
      t := Trunc(Now) - d + EncodeTime(h, 7, 0, 0);
      if t > Now then
        Continue;
      r := Default(TSpeedResult);
      r.When := t;
      r.Server := SPEED_DEF_SERVER;
      // tối chậm hơn (giờ cao điểm), thỉnh thoảng rơi sâu
      if IsPeakHour(h) then
        f := 0.62 + Random * 0.3
      else
        f := 0.86 + Random * 0.12;
      k := Random(20);
      if k = 0 then
        f := f * 0.5;
      r.DownMbps := 300 * f;
      r.UpMbps := 300 * Min(1, f + 0.08);
      r.IdleMs := 9 + Random * 4;
      r.IdleJitter := 0.8 + Random * 1.5;
      r.LoadDownMs := r.IdleMs + IfThen(IsPeakHour(h), 60 + Random * 90, 12 + Random * 25);
      r.LoadUpMs := r.IdleMs + 20 + Random * 30;
      r.Streams := 4;
      r.Seconds := 10;
      r.DownPlan := 300;
      r.UpPlan := 300;
      r.DownBytes := Round(r.DownMbps * 1e6 / 8 * 10);
      r.UpBytes := Round(r.UpMbps * 1e6 / 8 * 10);
      r.Via := IfThen(h mod 6 = 0, 'manual', 'schedule');  {noi18n}
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := r;
    end;
end;

procedure DemoSpeedCfg(C: TSpeedCfg);
begin
  C.DownPlan := 300;
  C.UpPlan := 300;
  C.Isp := 'FTTH 300 Mb/s';  {noi18n}
  C.Account := '';
  C.EveryHours := 3;
  C.PeakHourly := True;
end;

initialization
  UpLock := TCriticalSection.Create;

finalization
  UpLock.Free;

end.
