{ tNetKit – giám sát định kỳ (uptime): danh sách mục cần theo dõi (ping · cổng TCP · trang web HTTP/HTTPS), mỗi mục một
  chu kỳ riêng; luồng nền kiểm tra, ghi độ trễ gần đây, tỉ lệ hoạt động, và sinh sự kiện khi đổi trạng thái
  (mất kết nối sau N lần lỗi liền – có lại ngay lần đầu thành công) để giao diện / dòng lệnh gửi cảnh báo.
  Lưu danh sách ở monitors.json. Không phụ thuộc LCL. }
unit tnk_monitor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs;

const
  MON_SAMPLES = 120;          // số lần đo gần nhất giữ lại (vẽ biểu đồ nhỏ)

type
  TMonKind = (mkPing, mkTcp, mkHttp);
  TMonState = (msUnknown, msUp, msDown, msPaused);

  TMonTarget = class
  public
    Id: string;
    Name, Host: string;
    Kind: TMonKind;
    Port: Word;
    Url: string;              // mkHttp: http(s)://…
    Interval: Integer;        // giây
    FailAfter: Integer;       // số lần lỗi liền mới báo mất kết nối
    Enabled: Boolean;
    { trạng thái lúc chạy (không lưu trừ thống kê) }
    State: TMonState;
    LastMs: Integer;
    LastErr: string;
    LastCheck, Since: TDateTime;
    NextDue: QWord;
    Fails: Integer;
    Checks, UpChecks: Int64;
    Samples: array[0..MON_SAMPLES - 1] of SmallInt;   // ms, -1 = lỗi
    SampleCount, SamplePos: Integer;
    function KindText: string;
    function TargetText: string;
    function UptimePct: Double;
    function AvgMs: Integer;
    procedure AddSample(Ms: Integer);
    function SampleAt(I: Integer): Integer;   // 0 = cũ nhất
    procedure Assign(Src: TMonTarget);
  end;

  TMonEvent = record
    Id, Name, Target: string;
    Up: Boolean;
    When: TDateTime;
    Detail: string;
  end;
  TMonEventArray = array of TMonEvent;

  TMonitorThread = class;

  TMonitorList = class
  private
    FLock: TCriticalSection;
    FItems: TList;
    FEvents: TMonEventArray;
    FThread: TMonitorThread;
    FVersion: LongInt;
    FBeat: QWord;          // GetTickCount64 lần cuối luồng giám sát chạy vòng (0 = chưa chạy)
    FInFlight: LongInt;    // số lần kiểm tra đang chạy (TMonCheckThread) – ở danh sách vì luồng con có thể sống lâu hơn luồng điều phối
    function GetCount: Integer;
    function GetItem(I: Integer): TMonTarget;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Lock;
    procedure Unlock;
    procedure Load;
    procedure Save;
    function Add(T: TMonTarget): TMonTarget;
    procedure Delete(const Id: string);
    function Find(const Id: string): TMonTarget;
    procedure Start;
    procedure Stop;
    function Running: Boolean;
    { trạng thái luồng giám sát cho dòng tóm tắt: đang chạy (giờ kiểm tra gần nhất) · đã tắt · không phản hồi }
    function StatusText: string;
    { lấy và xóa các sự kiện đổi trạng thái đang chờ }
    function TakeEvents: TMonEventArray;
    { kiểm tra ngay một mục (luồng gọi) – dùng cho nút "Kiểm tra" và dòng lệnh }
    procedure CheckNow(const Id: string);
    function Version: Integer;
    property Count: Integer read GetCount;
    property Items[I: Integer]: TMonTarget read GetItem; default;
  end;

  TMonitorThread = class(TThread)
  private
    FOwner: TMonitorList;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TMonitorList);
  end;

{ một lần kiểm tra: True = hoạt động, Ms = độ trễ, Err = lý do lỗi }
function CheckTarget(T: TMonTarget; out Ms: Integer; out Err: string): Boolean;
function MonKindName(K: TMonKind): string;
function MonStateName(S: TMonState): string;
{ "192.168.1.1" → ping · "host:443" → TCP · "https://…" → HTTP }
function ParseMonTarget(const S: string; out Kind: TMonKind; out Host: string; out Port: Word; out Url: string): Boolean;
function NewMonId: string;
{ bản miễn phí: đã đủ FREE_MONITORS mục (thêm nữa cần Pro) }
function MonitorLimitReached: Boolean;

var
  Monitors: TMonitorList;

implementation

uses
  StrUtils, Math, fpjson, jsonparser, DateUtils, tnk_sys, tnk_net, tnk_sock, tnk_i18n, tnk_model, tnk_pro;

function MonKindName(K: TMonKind): string;
begin
  case K of
    mkPing: Result := 'Ping';  {noi18n}
    mkTcp: Result := _('Cổng TCP');
    mkHttp: Result := _('Trang web');
  end;
end;

function MonStateName(S: TMonState): string;
begin
  case S of
    msUp: Result := _('Hoạt động');
    msDown: Result := _('Mất kết nối');
    msPaused: Result := _('Tạm dừng');
  else
    Result := _('Chưa kiểm tra');
  end;
end;

function MonitorLimitReached: Boolean;
begin
  Result := (Monitors.Count >= FREE_MONITORS) and not ProAllowed(pfMonitors);
end;

function NewMonId: string;
begin
  Result := LowerCase(IntToHex(DateTimeToUnix(Now) and $FFFFFFFF, 8) + IntToHex(Random($FFFF), 4));
end;

function ParseMonTarget(const S: string; out Kind: TMonKind; out Host: string; out Port: Word; out Url: string): Boolean;
var
  t, rest: string;
  p, n: Integer;
begin
  t := Trim(S);
  Host := '';
  Port := 0;
  Url := '';
  Kind := mkPing;
  Result := False;
  if t = '' then
    Exit;
  if AnsiStartsText('http://', t) or AnsiStartsText('https://', t) then
  begin
    Kind := mkHttp;
    Url := t;
    rest := Copy(t, Pos('//', t) + 2, MaxInt);
    p := Pos('/', rest);
    if p > 0 then
      rest := Copy(rest, 1, p - 1);
    p := Pos(':', rest);
    if p > 0 then
    begin
      Port := StrToIntDef(Copy(rest, p + 1, 5), 0);
      rest := Copy(rest, 1, p - 1);
    end
    else if AnsiStartsText('https', t) then
      Port := 443
    else
      Port := 80;
    Host := rest;
    Exit(Host <> '');
  end;
  p := RPos(':', t);
  if (p > 0) and (Pos(':', t) = p) then
  begin
    n := StrToIntDef(Copy(t, p + 1, 5), -1);
    if (n < 1) or (n > 65535) then
      Exit;
    Kind := mkTcp;
    Port := n;
    Host := Copy(t, 1, p - 1);
    Exit(Host <> '');
  end;
  Host := t;
  Result := True;
end;

{ ---------- TMonTarget ---------- }

function TMonTarget.KindText: string;
begin
  Result := MonKindName(Kind);
end;

function TMonTarget.TargetText: string;
begin
  case Kind of
    mkTcp: Result := Host + ':' + IntToStr(Port);
    mkHttp: Result := Url;
  else
    Result := Host;
  end;
end;

function TMonTarget.UptimePct: Double;
begin
  if Checks = 0 then
    Result := -1
  else
    Result := UpChecks * 100 / Checks;
end;

function TMonTarget.AvgMs: Integer;
var
  i, n, sum, v: Integer;
begin
  n := 0;
  sum := 0;
  for i := 0 to SampleCount - 1 do
  begin
    v := SampleAt(i);
    if v >= 0 then
    begin
      Inc(n);
      Inc(sum, v);
    end;
  end;
  if n = 0 then
    Result := -1
  else
    Result := sum div n;
end;

procedure TMonTarget.AddSample(Ms: Integer);
begin
  Samples[SamplePos] := Min(Ms, 32000);
  SamplePos := (SamplePos + 1) mod MON_SAMPLES;
  if SampleCount < MON_SAMPLES then
    Inc(SampleCount);
end;

function TMonTarget.SampleAt(I: Integer): Integer;
begin
  if SampleCount < MON_SAMPLES then
    Result := Samples[I]
  else
    Result := Samples[(SamplePos + I) mod MON_SAMPLES];
end;

procedure TMonTarget.Assign(Src: TMonTarget);
begin
  Name := Src.Name;
  Host := Src.Host;
  Kind := Src.Kind;
  Port := Src.Port;
  Url := Src.Url;
  Interval := Src.Interval;
  FailAfter := Src.FailAfter;
  Enabled := Src.Enabled;
end;

{ ---------- kiểm tra ---------- }

function HttpCheck(T: TMonTarget; out Ms: Integer; out Err: string): Boolean;
var
  ip: TIPv4;
  sk: TSock;
  path, resp, curl, outp: string;
  t0: QWord;
  code, p: Integer;
begin
  Result := False;
  Err := '';
  Ms := -1;
  t0 := GetTickCount64;
  if AnsiStartsText('https://', T.Url) then
  begin
    // HTTPS: curl có sẵn của hệ điều hành (kiểm chứng chỉ, theo chuyển hướng)
    curl := CurlExe;
    if curl <> '' then
    begin
      code := RunCapture(curl, ['-s', '-o', {$IFDEF WINDOWS}'NUL'{$ELSE}'/dev/null'{$ENDIF}, '-L', '--max-time', '10',
        '-w', '%{http_code}', T.Url], outp, 15000);
      Ms := Integer(GetTickCount64 - t0);
      outp := Trim(outp);
      p := StrToIntDef(Copy(outp, Length(outp) - 2, 3), 0);
      if (code = 0) and (p >= 200) and (p < 400) then
        Exit(True);
      if code <> 0 then
        Err := Format(_('curl lỗi %d (không kết nối / chứng chỉ không hợp lệ / quá giờ)'), [code])
      else
        Err := 'HTTP ' + IntToStr(p);
      Exit;
    end;
    // không có curl: chỉ thử cổng
    if not ResolveHost(T.Host, ip) then
    begin
      Err := _('Không phân giải được tên máy');
      Exit;
    end;
    Result := TcpProbe(ip, T.Port, 5000, Ms) = psOpen;
    if not Result then
      Err := _('Cổng không mở');
    Exit;
  end;
  if not ResolveHost(T.Host, ip) then
  begin
    Err := _('Không phân giải được tên máy');
    Exit;
  end;
  sk := SockConnect(ip, T.Port, 5000);
  if sk = BAD_SOCK then
  begin
    Err := _('Không kết nối được');
    Exit;
  end;
  try
    path := Copy(T.Url, Pos('//', T.Url) + 2, MaxInt);
    p := Pos('/', path);
    if p > 0 then
      path := Copy(path, p, MaxInt)
    else
      path := '/';
    SockSendAll(sk, 'GET ' + path + ' HTTP/1.0'#13#10'Host: ' + T.Host + #13#10'User-Agent: tNetKit-monitor'#13#10 +  {noi18n}
      'Connection: close'#13#10#13#10);
    resp := SockRecv(sk, 8000, 512, True);
    Ms := Integer(GetTickCount64 - t0);
  finally
    SockClose(sk);
  end;
  // "HTTP/1.1 200 OK"
  code := StrToIntDef(Copy(resp, Pos(' ', resp) + 1, 3), 0);
  Result := (code >= 200) and (code < 400);
  if not Result then
    if code = 0 then
      Err := _('Không có trả lời HTTP')
    else
      Err := 'HTTP ' + IntToStr(code);
end;

function CheckTarget(T: TMonTarget; out Ms: Integer; out Err: string): Boolean;
var
  ip: TIPv4;
  r, ttl: Integer;
  st: TPortStates;
begin
  Result := False;
  Err := '';
  Ms := -1;
  case T.Kind of
    mkHttp:
      Result := HttpCheck(T, Ms, Err);
    mkTcp:
      begin
        if not ResolveHost(T.Host, ip) then
          Err := _('Không phân giải được tên máy')
        else
        begin
          Result := TcpProbe(ip, T.Port, 3000, Ms) = psOpen;
          if not Result then
            Err := _('Cổng không mở');
        end;
      end;
  else
    begin
      if not ResolveHost(T.Host, ip) then
        Err := _('Không phân giải được tên máy')
      else
      begin
        r := IcmpPing(ip, 2000, Ms, ttl);
        if r < 0 then
          // hệ thống không cho ICMP: thử cổng TCP thường gặp
          r := Ord(TcpSweep(ip, [80, 443, 22, 445, 3389, 53], 2000, st, Ms));
        Result := r = 1;
        if not Result then
          Err := _('Không trả lời ping');
      end;
    end;
  end;
end;

{ ---------- TMonitorList ---------- }

constructor TMonitorList.Create;
begin
  FLock := TCriticalSection.Create;
  FItems := TList.Create;
end;

destructor TMonitorList.Destroy;
var
  i: Integer;
begin
  Stop;
  for i := 0 to FItems.Count - 1 do
    TMonTarget(FItems[i]).Free;
  FItems.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TMonitorList.Lock;
begin
  FLock.Enter;
end;

procedure TMonitorList.Unlock;
begin
  FLock.Leave;
end;

function TMonitorList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TMonitorList.GetItem(I: Integer): TMonTarget;
begin
  Result := TMonTarget(FItems[I]);
end;

function MonFile: string;
begin
  Result := DataDir + 'monitors.json';
end;

procedure TMonitorList.Load;
var
  j: TJSONData;
  a: TJSONArray;
  e: TJSONObject;
  i: Integer;
  t: TMonTarget;
begin
  j := nil;
  try
    j := GetJSON(ReadText(MonFile));
  except
    j := nil;
  end;
  Lock;
  try
    for i := 0 to FItems.Count - 1 do
      TMonTarget(FItems[i]).Free;
    FItems.Clear;
    if (j is TJSONObject) and (TJSONObject(j).Find('targets') is TJSONArray) then
    begin
      a := TJSONArray(TJSONObject(j).Find('targets'));
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          e := TJSONObject(a[i]);
          t := TMonTarget.Create;
          t.Id := e.Get('id', NewMonId);
          t.Name := e.Get('name', '');
          t.Host := e.Get('host', '');
          t.Kind := TMonKind(EnsureRange(e.Get('kind', 0), 0, Ord(High(TMonKind))));
          t.Port := e.Get('port', 0);
          t.Url := e.Get('url', '');
          t.Interval := EnsureRange(e.Get('interval', 60), 10, 86400);
          t.FailAfter := EnsureRange(e.Get('failAfter', 2), 1, 10);
          t.Enabled := e.Get('enabled', True);
          t.Checks := e.Get('checks', Int64(0));
          t.UpChecks := e.Get('upChecks', Int64(0));
          if not t.Enabled then
            t.State := msPaused;
          if t.Host <> '' then
            FItems.Add(t)
          else
            t.Free;
        end;
    end;
  finally
    Unlock;
    j.Free;
  end;
end;

procedure TMonitorList.Save;
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
  t: TMonTarget;
begin
  o := TJSONObject.Create;
  try
    a := TJSONArray.Create;
    Lock;
    try
      for i := 0 to FItems.Count - 1 do
      begin
        t := TMonTarget(FItems[i]);
        e := TJSONObject.Create;
        e.Add('id', t.Id);
        e.Add('name', t.Name);
        e.Add('host', t.Host);
        e.Add('kind', Ord(t.Kind));
        e.Add('port', t.Port);
        e.Add('url', t.Url);
        e.Add('interval', t.Interval);
        e.Add('failAfter', t.FailAfter);
        e.Add('enabled', t.Enabled);
        e.Add('checks', t.Checks);
        e.Add('upChecks', t.UpChecks);
        a.Add(e);
      end;
    finally
      Unlock;
    end;
    o.Add('targets', a);
    try
      WriteText(MonFile, o.FormatJSON);
    except
    end;
  finally
    o.Free;
  end;
end;

function TMonitorList.Add(T: TMonTarget): TMonTarget;
begin
  if T.Id = '' then
    T.Id := NewMonId;
  if T.Interval < 10 then
    T.Interval := 60;
  if T.FailAfter < 1 then
    T.FailAfter := 2;
  Lock;
  try
    FItems.Add(T);
    InterLockedIncrement(FVersion);
  finally
    Unlock;
  end;
  Result := T;
end;

procedure TMonitorList.Delete(const Id: string);
var
  i: Integer;
begin
  Lock;
  try
    for i := FItems.Count - 1 downto 0 do
      if TMonTarget(FItems[i]).Id = Id then
      begin
        TMonTarget(FItems[i]).Free;
        FItems.Delete(i);
      end;
    InterLockedIncrement(FVersion);
  finally
    Unlock;
  end;
end;

function TMonitorList.Find(const Id: string): TMonTarget;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to FItems.Count - 1 do
    if TMonTarget(FItems[i]).Id = Id then
      Exit(TMonTarget(FItems[i]));
end;

function TMonitorList.Version: Integer;
begin
  Result := InterLockedExchangeAdd(FVersion, 0);
end;

procedure TMonitorList.CheckNow(const Id: string);
var
  ok: Boolean;
  ms: Integer;
  err: string;
  c, T: TMonTarget;
  ev: TMonEvent;
  changed: Boolean;
begin
  // kiểm tra trên bản sao (không giữ khóa khi chờ mạng)
  c := TMonTarget.Create;
  try
    Lock;
    try
      T := Find(Id);
      if T = nil then
        Exit;
      c.Assign(T);
    finally
      Unlock;
    end;
    ok := CheckTarget(c, ms, err);
  finally
    c.Free;
  end;
  Lock;
  try
    T := Find(Id);
    if T = nil then
      Exit;
    T.LastCheck := Now;
    T.NextDue := GetTickCount64 + QWord(T.Interval) * 1000;
    Inc(T.Checks);
    changed := False;
    if ok then
    begin
      Inc(T.UpChecks);
      T.LastMs := ms;
      T.LastErr := '';
      T.AddSample(ms);
      T.Fails := 0;
      if T.State <> msUp then
      begin
        changed := T.State = msDown;   // từ "chưa kiểm tra" → hoạt động: không báo
        T.State := msUp;
        T.Since := Now;
      end;
    end
    else
    begin
      T.LastMs := -1;
      T.LastErr := err;
      T.AddSample(-1);
      Inc(T.Fails);
      if (T.State <> msDown) and (T.Fails >= T.FailAfter) then
      begin
        changed := True;
        T.State := msDown;
        T.Since := Now;
      end;
    end;
    if changed then
    begin
      ev.Id := T.Id;
      ev.Name := IfThen(T.Name <> '', T.Name, T.TargetText);
      ev.Target := T.TargetText;
      ev.Up := T.State = msUp;
      ev.When := Now;
      ev.Detail := IfThen(ev.Up, Format(_('độ trễ %d ms'), [ms]), err);
      SetLength(FEvents, Length(FEvents) + 1);
      FEvents[High(FEvents)] := ev;
    end;
    InterLockedIncrement(FVersion);
  finally
    Unlock;
  end;
end;

function TMonitorList.TakeEvents: TMonEventArray;
begin
  Lock;
  try
    Result := FEvents;
    FEvents := nil;
  finally
    Unlock;
  end;
end;

procedure TMonitorList.Start;
begin
  if FThread <> nil then
    Exit;
  FThread := TMonitorThread.Create(Self);
end;

procedure TMonitorList.Stop;
begin
  if FThread = nil then
    Exit;
  FThread.Terminate;
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

function TMonitorList.Running: Boolean;
begin
  Result := FThread <> nil;
end;

function TMonitorList.StatusText: string;
var
  i, n: Integer;
  last: TDateTime;
begin
  if FThread = nil then
    Exit(_('giám sát đang tắt'));
  if FThread.Finished or ((FBeat > 0) and (GetTickCount64 - FBeat > 60000)) then
    Exit(_('luồng giám sát không phản hồi – mở lại app'));
  last := 0;
  n := 0;
  Lock;
  try
    for i := 0 to Count - 1 do
      if Items[i].Enabled then
      begin
        Inc(n);
        if Items[i].LastCheck > last then
          last := Items[i].LastCheck;
      end;
  finally
    Unlock;
  end;
  if (n = 0) or (last = 0) then
    Result := _('giám sát đang chạy')
  else
    Result := Format(_('giám sát đang chạy · kiểm tra gần nhất %s'), [FormatDateTime('hh:nn:ss', last)]);
end;

{ ---------- luồng giám sát ---------- }

procedure WaitMonChecks(Ms: Integer);
var
  i: Integer;
begin
  i := 0;
  while (Monitors.FInFlight > 0) and (i < Ms div 50) do
  begin
    Sleep(50);
    Inc(i);
  end;
end;

const
  MON_PARALLEL = 8;   // tối đa số đích kiểm tra cùng lúc – một trang web chậm không làm trễ các đích khác

type
  { một lần kiểm tra chạy riêng; lỗi bất ngờ ghi vào LastErr của đích, không làm dừng giám sát }
  TMonCheckThread = class(TThread)
  private
    FOwner: TMonitorList;
    FId: string;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TMonitorList; const AId: string);
  end;

constructor TMonCheckThread.Create(AOwner: TMonitorList; const AId: string);
begin
  FOwner := AOwner;
  FId := AId;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TMonCheckThread.Execute;
var
  T: TMonTarget;
begin
  try
    try
      FOwner.CheckNow(FId);
    except
      on E: Exception do
      begin
        FOwner.Lock;
        try
          T := FOwner.Find(FId);
          if T <> nil then
            T.LastErr := E.Message;
        finally
          FOwner.Unlock;
        end;
      end;
    end;
  finally
    InterLockedDecrement(FOwner.FInFlight);
  end;
end;

constructor TMonitorThread.Create(AOwner: TMonitorList);
begin
  FOwner := AOwner;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TMonitorThread.Execute;
var
  i, n: Integer;
  due: string;
  now64: QWord;
  pro: Boolean;
begin
  while not Terminated do
  begin
    FOwner.FBeat := GetTickCount64;
    // lấy một mục đến hạn, chạy ở luồng riêng (tối đa MON_PARALLEL cùng lúc)
    due := '';
    if FOwner.FInFlight >= MON_PARALLEL then
    begin
      Sleep(100);
      Continue;
    end;
    now64 := GetTickCount64;
    pro := ProAllowed(pfMonitors);
    n := 0;
    FOwner.Lock;
    try
      for i := 0 to FOwner.Count - 1 do
      begin
        if not FOwner[i].Enabled then
          Continue;
        Inc(n);
        if (not pro) and (n > FREE_MONITORS) then   // bản miễn phí: chỉ FREE_MONITORS mục đầu
          Break;
        if FOwner[i].NextDue <= now64 then
        begin
          due := FOwner[i].Id;
          FOwner[i].NextDue := now64 + QWord(FOwner[i].Interval) * 1000;   // tránh chọn lại khi đang kiểm tra
          Break;
        end;
      end;
    finally
      FOwner.Unlock;
    end;
    if due <> '' then
    begin
      InterLockedIncrement(FOwner.FInFlight);
      try
        TMonCheckThread.Create(FOwner, due);
      except
        InterLockedDecrement(FOwner.FInFlight);   // không tạo được luồng: đích sẽ được chọn lại ở lượt sau
      end;
    end
    else
      for i := 1 to 5 do
        if not Terminated then
          Sleep(100);
  end;
end;

initialization
  Monitors := TMonitorList.Create;

finalization
  // lần kiểm tra đang chạy (curl / DNS chậm) vẫn dùng danh sách: chờ tối đa ~5 giây; còn thì để hệ điều hành dọn khi thoát
  // (không giải phóng vùng nhớ luồng con còn dùng)
  if Monitors <> nil then
  begin
    Monitors.Stop;
    WaitMonChecks(5000);
    if Monitors.FInFlight = 0 then
      FreeAndNil(Monitors);
  end;

end.
