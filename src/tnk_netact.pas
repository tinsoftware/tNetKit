{ tNetKit – "Hoạt động mạng" của máy này (lõi, không phụ thuộc LCL; Resource Monitor › Network / cột Network của Task Manager):
  · TNetActSampler – băng thông theo ứng dụng thời gian thực (gửi / nhận mỗi giây, tổng từ lúc đo, số kết nối, nơi kết nối nhiều nhất).
      Windows: ETW – nhà cung cấp Microsoft-Windows-Kernel-Network {7DD42A49-…} (sự kiện gửi / nhận TCP & UDP, IPv4 & IPv6, kèm PID
               và cỡ dữ liệu) – cùng nguồn với Resource Monitor; phiên ETW thời gian thực CẦN QUYỀN QUẢN TRỊ (không có → NeedAdmin,
               app không tự nâng quyền – chỉ nút Chạy quyền quản trị).
      Linux:   `ss -tinpH` (tcp_info bytes_sent / bytes_received từng socket TCP, lấy chênh lệch) – thấy mọi tiến trình khi chạy root,
               không thì chỉ tiến trình của chính người dùng (Partial); UDP không đo được.
      macOS:   `nettop -P -L 1 -x -J bytes_in,bytes_out` (bộ đếm theo tiến trình, không cần root) – chưa thử trên máy thật.
    KHÔNG bắt gói tin (không pcap / Npcap / raw socket), không cài driver.
  · ListListening – cổng đang nghe: phạm vi (mọi card / chỉ máy này / một card), dịch vụ & mức rủi ro (tnk_ports), tường lửa Windows
    (ReadFirewall – COM HNetCfg.FwPolicy2 qua PowerShell, ước tính theo quy tắc Inbound đang bật).
  · Mức dùng dữ liệu (PRO pfNetUsage): sổ `netusage/YYYY-MM.tsv` (ngày · ứng dụng · mạng · byte gửi · byte nhận), ghi khi tNetKit chạy.
  · NetAppHint – lời khuyên cho ứng dụng hay dùng nhiều băng thông (đồng bộ đám mây, Windows Update, game, torrent, họp video…).
  · BuildNetAppAlerts – cảnh báo akNetApp: ứng dụng dùng quá ngưỡng liên tục / ứng dụng lần đầu ra mạng. }
unit tnk_netact;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, fpjson, tnk_host, tnk_watch;

type
  TNaMethod = (nmNone, nmEtw, nmSs, nmNettop, nmDemo);

  TNaConn = record
    Pid: Integer;
    Proto: string;
    V6: Boolean;
    LocalAddr, RemoteAddr: string;
    LocalPort, RemotePort: Word;
    SendBps, RecvBps: Double;         // bit/giây (giây vừa qua)
    SendTotal, RecvTotal: QWord;      // byte từ lúc bắt đầu đo
    LastT: QWord;                     // lần cuối có dữ liệu (ms)
  end;
  TNaConnArray = array of TNaConn;

  TNaApp = record
    App: string;                      // tên tiến trình (chrome.exe)
    Path: string;                     // đường dẫn tệp chạy (nếu đọc được)
    Pids: array of Integer;
    SendBps, RecvBps: Double;
    SendTotal, RecvTotal: QWord;
    Conns: Integer;                   // số kết nối đang mở (TCP thiết lập + UDP)
    TopRemote: string;                // nơi trao đổi nhiều nhất (địa chỉ:cổng)
    Hist: array of Double;            // tổng bit/giây – NA_HIST điểm, mới nhất ở cuối
  end;
  TNaAppArray = array of TNaApp;

  TNaSnapshot = record
    Method: TNaMethod;
    Running: Boolean;
    NeedAdmin: Boolean;               // Windows chưa chạy quyền quản trị
    Partial: Boolean;                 // Linux không phải root – chỉ thấy tiến trình của mình
    Err: string;
    Seconds: Integer;                 // số giây đã đo
    SendBps, RecvBps: Double;         // tổng máy
    Apps: TNaAppArray;                // sắp xếp theo tổng băng thông giảm dần
    Conns: TNaConnArray;
  end;

  TNaAcc = record
    C: TNaConn;
    DSend, DRecv: QWord;              // byte chưa tính vào giây này
    USend, URecv: QWord;              // byte chưa ghi sổ mức dùng
    Base: Boolean;                    // ss / nettop: đã có mốc
    CumSend, CumRecv: QWord;          // ss / nettop: bộ đếm tích luỹ lần đọc trước
  end;

  TNetActSampler = class(TThread)
  private
    FLock: SyncObjs.TCriticalSection;
    FDemo, FRecord: Boolean;
    FSnap: TNaSnapshot;
    FVersion: Integer;
    FStopEv: SyncObjs.TEvent;
    // tích luỹ
    FKeys: TStringList;               // khoá kết nối → chỉ số FAcc (Objects)
    FAcc: array of TNaAcc;
    FHist: TStringList;               // tên ứng dụng (thường) → TNaHistBox
    FNames, FPaths: TStringList;      // pid → tên / đường dẫn
    FLocal: TStringList;              // địa chỉ của máy này
    FIfNet: TStringList;              // IPv4 cục bộ → tên mạng (card)
    FConnRows: TConnArray;
    FMethod: TNaMethod;
    FSeconds: Integer;
    FLastFlush: QWord;
    {$IFDEF WINDOWS}
    FEtwThread: TThread;
    {$ENDIF}
    procedure RefreshTables;
    procedure Tick(NowMs: QWord);
    procedure FillNewPaths;
    procedure SampleSs(First: Boolean);
    procedure SampleNettop(First: Boolean);
    procedure SampleDemo;
    procedure Prune(NowMs: QWord);
    function AccIndex(const Key: string): Integer;
    procedure SetErr(const E: string; NeedAdm: Boolean);
  protected
    procedure Execute; override;
  public
    constructor Create(ADemo, ARecord: Boolean);
    destructor Destroy; override;
    { ETW gọi vào (cũng dùng nội bộ): cộng Size byte cho một kết nối }
    procedure AddBytes(Pid: Integer; const Proto: string; V6, Send: Boolean; const A1: string; P1: Word;
      const A2: string; P2: Word; Size: QWord);
    function Snapshot: TNaSnapshot;
    function Version: Integer;
    { dừng phiên ETW / vòng đo rồi chờ luồng kết thúc }
    procedure Shutdown;
    property RecordUsage: Boolean read FRecord write FRecord;
  end;

  TListenScope = (lsAll, lsLocal, lsIface);
  TFwState = (fwUnknown, fwOff, fwAllowed, fwBlocked, fwDefault, fwLocalOnly);

  TListenRow = record
    Proto: string;
    V6: Boolean;
    Addr: string;
    Port: Word;
    Pid: Integer;
    Process, Path: string;
    Scope: TListenScope;
    Service: string;                  // tên dịch vụ quen (tnk_ports) – TCP
    Risk: Integer;                    // 0 thường · 1 quản trị từ xa · 2 giao thức cũ (chỉ khi mở ra mạng)
    Fw: TFwState;
    FwRule: string;
  end;
  TListenArray = array of TListenRow;

  TFwRule = record
    Allow: Boolean;
    Proto: Integer;                   // 6 TCP · 17 UDP · 256 mọi giao thức
    Ports: string;                    // '*' / '80,443,5000-5010'
    Profiles: Integer;
    App: string;
    Name: string;
  end;
  TFwInfo = record
    Ok: Boolean;
    CurProfiles: Integer;             // bit 1 Domain · 2 Private · 4 Public
    Enabled: array[0..2] of Boolean;  // Domain, Private, Public
    Rules: array of TFwRule;
  end;

  TUsageRow = record
    Day, App, Net: string;
    Sent, Recv: QWord;
  end;
  TUsageArray = array of TUsageRow;

  TNaAlertState = record
    Over: TStringList;                // ứng dụng → số giây liên tục quá ngưỡng (Objects = PtrInt)
    Fired: TStringList;               // ứng dụng đã báo (đợi xuống dưới ngưỡng mới báo lại)
    Known: TStringList;               // ứng dụng đã từng ra mạng (netapps-known.txt)
    Loaded: Boolean;
  end;

const
  NA_HIST = 60;

function MethodName(M: TNaMethod): string;
function BpsText(Bps: Double): string;
{ lời khuyên cho ứng dụng hay dùng nhiều băng thông ('' nếu không có) }
function NetAppHint(const App: string): string;
{ cổng đang nghe từ bảng kết nối (TCP LISTEN + UDP); Fw đọc từ ReadFirewall (Ok = False → fwUnknown) }
function ListListening(const Conns: TConnArray; const Fw: TFwInfo): TListenArray;
function ScopeText(S: TListenScope; const Addr: string): string;
function FwText(S: TFwState): string;
{ Windows: đọc tường lửa (PowerShell + COM, ~1–3 giây) – nơi khác Ok = False }
function ReadFirewall(out F: TFwInfo): Boolean;
function DemoFirewall: TFwInfo;
function ProcessPathOf(Pid: Integer): string;
{ kết thúc tiến trình (người dùng đã xác nhận) }
function KillProcess(Pid: Integer; out Err: string): Boolean;

{ ---- mức dùng dữ liệu ---- }
function UsageDir: string;
procedure UsageAdd(const Day, App, Net: string; Sent, Recv: QWord);
procedure UsageFlush;
{ các dòng từ FromDay tới ToDay (yyyy-mm-dd), gộp theo ngày · ứng dụng · mạng }
function UsageLoad(const FromDay, ToDay: string): TUsageArray;
{ gộp theo ứng dụng (Net = '' → mọi mạng); sắp xếp theo tổng giảm dần }
function UsageByApp(const R: TUsageArray; const Net: string): TUsageArray;
function UsageNets(const R: TUsageArray): TStringList;
function DemoUsage(Days: Integer): TUsageArray;

{ ---- cảnh báo ---- }
procedure NaAlertInit(var St: TNaAlertState);
procedure NaAlertFree(var St: TNaAlertState);
{ gọi mỗi giây với ảnh chụp mới; Mbps <= 0 → không báo ngưỡng; NewApp → báo ứng dụng lần đầu ra mạng }
function BuildNetAppAlerts(const Snap: TNaSnapshot; var St: TNaAlertState; Mbps, Minutes: Integer;
  NewApp: Boolean): TAlertArray;

{ ---- văn bản / JSON (dòng lệnh, MCP) ---- }
function SnapshotText(const Snap: TNaSnapshot; Top: Integer): string;
function SnapshotJson(const Snap: TNaSnapshot; Top: Integer): TJSONObject;
function ListenText(const L: TListenArray): string;
function ListenJson(const L: TListenArray): TJSONArray;
function UsageText(const R: TUsageArray; const Title: string): string;
function UsageJson(const R: TUsageArray): TJSONArray;
{ đo đồng bộ Seconds giây (dòng lệnh, MCP); Rec = ghi sổ mức dùng }
function SampleFor(Seconds: Integer; Demo, Rec: Boolean): TNaSnapshot;

implementation

uses
  StrUtils, Math, DateUtils, tnk_i18n, tnk_sys, tnk_net, tnk_ports
  {$IFDEF WINDOWS}, Windows{$ENDIF}
  {$IFDEF UNIX}, BaseUnix{$ENDIF};

type
  TNaHistBox = class
    H: array of Double;
  end;

function MethodName(M: TNaMethod): string;
begin
  case M of
    nmEtw: Result := 'ETW (Microsoft-Windows-Kernel-Network)';  {noi18n}
    nmSs: Result := 'ss -tinp (tcp_info)';  {noi18n}
    nmNettop: Result := 'nettop';  {noi18n}
    nmDemo: Result := _('dữ liệu mẫu');
  else
    Result := '—';
  end;
end;

function BpsText(Bps: Double): string;
begin
  if Bps < 1 then
    Result := '0'
  else if Bps < 1e3 then
    Result := '<1 Kbps'  {noi18n}
  else if Bps < 999.5e3 then
    Result := Format('%.0f Kbps', [Bps / 1e3])  {noi18n}
  else if Bps < 1e9 then
    Result := Format('%.1f Mbps', [Bps / 1e6])  {noi18n}
  else
    Result := Format('%.2f Gbps', [Bps / 1e9]);  {noi18n}
end;

function NetAppHint(const App: string): string;
var
  a: string;

  function Is_(const Names: array of string): Boolean;
  var
    i: Integer;
  begin
    for i := 0 to High(Names) do
      if (a = Names[i]) or (a = Names[i] + '.exe') then  {noi18n}
        Exit(True);
    Result := False;
  end;

begin
  a := LowerCase(Trim(App));
  if Is_(['onedrive']) then
    Result := _('OneDrive đang đồng bộ. Giới hạn: OneDrive › Cài đặt › Đồng bộ và sao lưu › Nâng cao › Tốc độ tải lên / tải xuống.')
  else if Is_(['googledrivefs', 'googledrivesync']) then
    Result := _('Google Drive đang đồng bộ. Giới hạn: Google Drive › Cài đặt › Băng thông (tốc độ tải lên / tải xuống).')
  else if Is_(['dropbox']) then
    Result := _('Dropbox đang đồng bộ. Giới hạn: Dropbox › Tùy chọn › Băng thông.')
  else if Is_(['svchost']) then
    Result := _('Thường là Windows Update / Delivery Optimization. Giới hạn: Cài đặt › Windows Update › Tùy chọn nâng cao › Tối ưu hóa phân phối.')
  else if Is_(['msmpeng', 'mpdefendercoreservice']) then
    Result := _('Microsoft Defender đang tải bản cập nhật / gửi mẫu – thường chỉ vài phút.')
  else if Is_(['steam', 'steamwebhelper', 'steamservice']) then
    Result := _('Steam đang tải / cập nhật game. Giới hạn: Steam › Cài đặt › Tải xuống › Giới hạn băng thông.')
  else if Is_(['epicgameslauncher', 'battle.net', 'origin', 'eadesktop', 'riotclientservices']) then
    Result := _('Trình chạy game đang tải bản cập nhật – đặt giới hạn tải xuống trong phần Cài đặt của trình chạy.')
  else if Is_(['qbittorrent', 'utorrent', 'bittorrent', 'transmission-qt', 'transmission-gtk', 'deluge']) then
    Result := _('Torrent tải và chia sẻ lên (upload) liên tục – đặt giới hạn tốc độ hoặc dừng chia sẻ khi tải xong.')
  else if Is_(['idman']) then
    Result := _('Internet Download Manager tải nhiều luồng – có thể giới hạn tốc độ trong Tải về › Giới hạn tốc độ.')
  else if Is_(['chrome', 'msedge', 'firefox', 'brave', 'opera', 'browser', 'vivaldi', 'safari']) then
    Result := _('Trình duyệt: thường do video (YouTube, Netflix), họp trực tuyến hoặc tải tệp. Chrome / Edge: Shift+Esc xem tab nào dùng mạng.')
  else if Is_(['teams', 'ms-teams', 'zoom', 'zalo', 'skype', 'webex', 'slack']) then
    Result := _('Họp / gọi video dùng khoảng 1–4 Mbps mỗi chiều là bình thường; tắt camera hoặc giảm chất lượng video để giảm.')
  else if Is_(['obs64', 'obs', 'streamlabs']) then
    Result := _('Đang phát trực tiếp (livestream) – tốc độ gửi lên bằng bitrate đã đặt trong OBS.')
  else if Is_(['telegram', 'whatsapp', 'discord']) then
    Result := _('Ứng dụng nhắn tin đang tải / gửi ảnh, video – có thể tắt tự tải media trong Cài đặt của ứng dụng.')
  else
    Result := '';
end;

{ ---------- tiến trình ---------- }

{$IFDEF WINDOWS}
function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD; lpExeName: PWideChar; var lpdwSize: DWORD): BOOL;
  stdcall; external 'kernel32.dll';

function ProcessPathOf(Pid: Integer): string;
var
  h: THandle;
  buf: array[0..1023] of WideChar;
  n: DWORD;
begin
  Result := '';
  if Pid <= 4 then
    Exit;
  h := OpenProcess($1000 {PROCESS_QUERY_LIMITED_INFORMATION}, False, Pid);
  if h = 0 then
    Exit;
  n := Length(buf);
  if QueryFullProcessImageNameW(h, 0, @buf[0], n) then
    Result := UTF8Encode(UnicodeString(Copy(buf, 0, n)));
  CloseHandle(h);
end;

function KillProcess(Pid: Integer; out Err: string): Boolean;
var
  h: THandle;
begin
  Err := '';
  h := OpenProcess($0001 {PROCESS_TERMINATE}, False, Pid);
  if h = 0 then
  begin
    Err := SysErrorMessage(GetLastError);
    Exit(False);
  end;
  Result := TerminateProcess(h, 1);
  if not Result then
    Err := SysErrorMessage(GetLastError);
  CloseHandle(h);
end;
{$ELSE}
function ProcessPathOf(Pid: Integer): string;
begin
  Result := '';
  if Pid > 0 then
    Result := fpReadLink('/proc/' + IntToStr(Pid) + '/exe');  {noi18n}
end;

function KillProcess(Pid: Integer; out Err: string): Boolean;
begin
  Err := '';
  Result := fpKill(Pid, SIGTERM) = 0;
  if not Result then
    Err := SysErrorMessage(fpGetErrno);
end;
{$ENDIF}

{ ---------- ETW (Windows) ---------- }

{$IFDEF WINDOWS}
{$PACKRECORDS C}
type
  TRACEHANDLE = QWord;

  TWnodeHeader = record
    BufferSize, ProviderId: ULONG;
    HistoricalContext: QWord;
    TimeStamp: Int64;
    Guid: TGUID;
    ClientContext, Flags: ULONG;
  end;

  TEventTraceProperties = record
    Wnode: TWnodeHeader;
    BufferSize, MinimumBuffers, MaximumBuffers, MaximumFileSize, LogFileMode, FlushTimer, EnableFlags: ULONG;
    AgeLimit: LongInt;
    NumberOfBuffers, FreeBuffers, EventsLost, BuffersWritten, LogBuffersLost, RealTimeBuffersLost: ULONG;
    LoggerThreadId: THandle;
    LogFileNameOffset, LoggerNameOffset: ULONG;
  end;
  PEventTraceProperties = ^TEventTraceProperties;

  TEventTraceLogfileW = record
    LogFileName, LoggerName: PWideChar;
    CurrentTime: Int64;
    BuffersRead, ProcessTraceMode: ULONG;
    CurrentEvent: array[0..87] of Byte;        // EVENT_TRACE
    LogfileHeader: array[0..279] of Byte;      // TRACE_LOGFILE_HEADER
    BufferCallback: Pointer;
    BufferSize, Filled, EventsLost: ULONG;
    EventRecordCallback: Pointer;
    IsKernelTrace: ULONG;
    Context: Pointer;
  end;
{$PACKRECORDS DEFAULT}
{$IFDEF CPU64}
{$IF SizeOf(TEventTraceLogfileW) <> 448}{$ERROR EVENT_TRACE_LOGFILEW phải 448 byte (x64)}{$ENDIF}
{$IF SizeOf(TEventTraceProperties) <> 120}{$ERROR EVENT_TRACE_PROPERTIES phải 120 byte (x64)}{$ENDIF}
{$ENDIF}

const
  KN_PROVIDER: TGUID = '{7DD42A49-5329-4832-8DFD-43D979153A88}';  {noi18n}
  NA_SESSION = 'tNetKit-NetActivity';  {noi18n}
  WNODE_FLAG_TRACED_GUID = $00020000;
  EVENT_TRACE_REAL_TIME_MODE = $00000100;
  EVENT_TRACE_CONTROL_STOP = 1;
  PROCESS_TRACE_MODE_REAL_TIME = $00000100;
  PROCESS_TRACE_MODE_EVENT_RECORD = $10000000;
  INVALID_PROCESSTRACE_HANDLE = TRACEHANDLE($FFFFFFFFFFFFFFFF);

function StartTraceW(var SessionHandle: TRACEHANDLE; SessionName: PWideChar; Properties: PEventTraceProperties): ULONG;
  stdcall; external 'advapi32.dll';
function ControlTraceW(SessionHandle: TRACEHANDLE; SessionName: PWideChar; Properties: PEventTraceProperties;
  ControlCode: ULONG): ULONG; stdcall; external 'advapi32.dll';
function EnableTraceEx2(TraceHandle: TRACEHANDLE; const ProviderId: TGUID; ControlCode: ULONG; Level: Byte;
  MatchAnyKeyword, MatchAllKeyword: QWord; Timeout: ULONG; EnableParameters: Pointer): ULONG;
  stdcall; external 'advapi32.dll';
function OpenTraceW(var Logfile: TEventTraceLogfileW): TRACEHANDLE; stdcall; external 'advapi32.dll';
function ProcessTrace(HandleArray: Pointer; HandleCount: ULONG; StartTime, EndTime: Pointer): ULONG;
  stdcall; external 'advapi32.dll';
function CloseTrace(TraceHandle: TRACEHANDLE): ULONG; stdcall; external 'advapi32.dll';

var
  GSink: TNetActSampler = nil;
  GSession: TRACEHANDLE = 0;
  GTrace: TRACEHANDLE = INVALID_PROCESSTRACE_HANDLE;
  GProps: array of Byte;

function V4Str(P: PByte): string;
begin
  Result := Format('%d.%d.%d.%d', [P[0], P[1], P[2], P[3]]);  {noi18n}
end;

function V6Str(P: PByte): string;
var
  b: array[0..15] of Byte;
begin
  Move(P^, b[0], 16);
  Result := Ip6ToStr(b);
end;

function SwapPort(W: Word): Word;
begin
  Result := Word((W shr 8) or (W shl 8));
end;

{ EVENT_RECORD (x64): ProviderId @24 · Id @40 · UserDataLength @86 · UserData @96
  Kernel-Network: 10 / 11 TCP gửi / nhận IPv4 · 26 / 27 TCP IPv6 · 42 / 43 UDP IPv4 · 58 / 59 UDP IPv6.
  Nội dung: PID u32 · size u32 · daddr · saddr (4 / 16 byte) · dport u16 · sport u16 (thứ tự mạng) · … }
procedure EtwCallback(Rec: PByte); stdcall;
var
  id, len: Word;
  ud: PByte;
  pid, size: LongWord;
  v6, send: Boolean;
  proto, da, sa: string;
  dp, sp_: Word;
  al: Integer;
begin
  if (GSink = nil) or (Rec = nil) then
    Exit;
  if not CompareMem(Rec + 24, @KN_PROVIDER, 16) then
    Exit;
  id := PWord(Rec + 40)^;
  case id of
    10, 11, 26, 27: proto := 'TCP';  {noi18n}
    42, 43, 58, 59: proto := 'UDP';  {noi18n}
  else
    Exit;
  end;
  v6 := id in [26, 27, 58, 59];
  send := id in [10, 26, 42, 58];
  len := PWord(Rec + 86)^;
  ud := PPointer(Rec + 96)^;
  if v6 then
    al := 16
  else
    al := 4;
  if (ud = nil) or (len < 8 + al * 2 + 4) then
    Exit;
  pid := PLongWord(ud)^;
  size := PLongWord(ud + 4)^;
  if v6 then
  begin
    da := V6Str(ud + 8);
    sa := V6Str(ud + 24);
  end
  else
  begin
    da := V4Str(ud + 8);
    sa := V4Str(ud + 12);
  end;
  dp := SwapPort(PWord(ud + 8 + al * 2)^);
  sp_ := SwapPort(PWord(ud + 8 + al * 2 + 2)^);
  try
    GSink.AddBytes(Integer(pid), proto, v6, send, sa, sp_, da, dp, size);
  except
  end;
end;

type
  TEtwThread = class(TThread)
  protected
    procedure Execute; override;
  end;

procedure TEtwThread.Execute;
var
  h: TRACEHANDLE;
begin
  h := GTrace;
  ProcessTrace(@h, 1, nil, nil);   // chặn tới khi phiên dừng
end;

procedure EtwStopSession;
var
  name: UnicodeString;
  p: PEventTraceProperties;
begin
  name := NA_SESSION;
  if Length(GProps) = 0 then
    SetLength(GProps, SizeOf(TEventTraceProperties) + 1024);
  FillChar(GProps[0], Length(GProps), 0);
  p := PEventTraceProperties(@GProps[0]);
  p^.Wnode.BufferSize := Length(GProps);
  p^.LoggerNameOffset := SizeOf(TEventTraceProperties);
  ControlTraceW(0, PWideChar(name), p, EVENT_TRACE_CONTROL_STOP);
end;

{ '' = đã chạy; còn lại = lỗi (NeedAdm khi thiếu quyền) }
function EtwStart(out NeedAdm: Boolean): string;
var
  name: UnicodeString;
  p: PEventTraceProperties;
  rc: ULONG;
  lf: TEventTraceLogfileW;
begin
  Result := '';
  NeedAdm := False;
  name := NA_SESSION;
  SetLength(GProps, SizeOf(TEventTraceProperties) + 1024);
  FillChar(GProps[0], Length(GProps), 0);
  p := PEventTraceProperties(@GProps[0]);
  p^.Wnode.BufferSize := Length(GProps);
  p^.Wnode.Flags := WNODE_FLAG_TRACED_GUID;
  p^.Wnode.ClientContext := 1;                 // QPC
  p^.LogFileMode := EVENT_TRACE_REAL_TIME_MODE;
  p^.FlushTimer := 1;
  p^.BufferSize := 64;                         // KB
  p^.MinimumBuffers := 4;
  p^.MaximumBuffers := 32;
  p^.LoggerNameOffset := SizeOf(TEventTraceProperties);
  rc := StartTraceW(GSession, PWideChar(name), p);
  if rc = 183 then                             // ERROR_ALREADY_EXISTS – phiên cũ (app thoát đột ngột)
  begin
    EtwStopSession;
    FillChar(GProps[0], Length(GProps), 0);
    p^.Wnode.BufferSize := Length(GProps);
    p^.Wnode.Flags := WNODE_FLAG_TRACED_GUID;
    p^.Wnode.ClientContext := 1;
    p^.LogFileMode := EVENT_TRACE_REAL_TIME_MODE;
    p^.FlushTimer := 1;
    p^.BufferSize := 64;
    p^.MinimumBuffers := 4;
    p^.MaximumBuffers := 32;
    p^.LoggerNameOffset := SizeOf(TEventTraceProperties);
    rc := StartTraceW(GSession, PWideChar(name), p);
  end;
  if rc <> 0 then
  begin
    NeedAdm := rc = 5;                         // ERROR_ACCESS_DENIED
    if NeedAdm then
      Exit(_('Đo băng thông theo ứng dụng cần quyền quản trị (ETW – như Resource Monitor).'))
    else
      Exit(Format(_('Không mở được phiên ETW (mã %d).'), [rc]));
  end;
  // IPv4 (0x10) + IPv6 (0x20), mức Verbose
  rc := EnableTraceEx2(GSession, KN_PROVIDER, 1, 5, $30, 0, 0, nil);
  if rc <> 0 then
  begin
    EtwStopSession;
    Exit(Format(_('Không bật được nguồn sự kiện mạng (mã %d).'), [rc]));
  end;
  FillChar(lf, SizeOf(lf), 0);
  lf.LoggerName := PWideChar(name);
  lf.ProcessTraceMode := PROCESS_TRACE_MODE_REAL_TIME or PROCESS_TRACE_MODE_EVENT_RECORD;
  lf.EventRecordCallback := @EtwCallback;
  GTrace := OpenTraceW(lf);
  if GTrace = INVALID_PROCESSTRACE_HANDLE then
  begin
    rc := GetLastError;
    EtwStopSession;
    Exit(Format(_('Không mở được phiên ETW (mã %d).'), [rc]));
  end;
end;
{$ENDIF}

{ ---------- TNetActSampler ---------- }

constructor TNetActSampler.Create(ADemo, ARecord: Boolean);
begin
  FLock := SyncObjs.TCriticalSection.Create;
  FStopEv := SyncObjs.TEvent.Create(nil, True, False, '');
  FDemo := ADemo;
  FRecord := ARecord;
  FKeys := TStringList.Create;
  FKeys.Sorted := True;
  FKeys.Duplicates := dupIgnore;
  FHist := TStringList.Create;
  FHist.Sorted := True;
  FHist.OwnsObjects := True;
  FNames := TStringList.Create;
  FPaths := TStringList.Create;
  FLocal := TStringList.Create;
  FLocal.Sorted := True;
  FLocal.Duplicates := dupIgnore;
  FIfNet := TStringList.Create;
  FSnap.Running := True;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TNetActSampler.Destroy;
begin
  Shutdown;
  FKeys.Free;
  FHist.Free;
  FNames.Free;
  FPaths.Free;
  FLocal.Free;
  FIfNet.Free;
  FStopEv.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TNetActSampler.Shutdown;
begin
  if Finished then
    Exit;
  Terminate;
  FStopEv.SetEvent;
  WaitFor;
end;

function TNetActSampler.Version: Integer;
begin
  FLock.Enter;
  Result := FVersion;
  FLock.Leave;
end;

function TNetActSampler.Snapshot: TNaSnapshot;
var
  i: Integer;
begin
  FLock.Enter;
  try
    Result := FSnap;
    // sao chép sâu mảng động (record có mảng con)
    Result.Apps := Copy(FSnap.Apps);
    for i := 0 to High(Result.Apps) do
    begin
      Result.Apps[i].Hist := Copy(FSnap.Apps[i].Hist);
      Result.Apps[i].Pids := Copy(FSnap.Apps[i].Pids);
    end;
    Result.Conns := Copy(FSnap.Conns);
  finally
    FLock.Leave;
  end;
end;

procedure TNetActSampler.SetErr(const E: string; NeedAdm: Boolean);
begin
  FLock.Enter;
  try
    FSnap.Err := E;
    FSnap.NeedAdmin := NeedAdm;
    FSnap.Running := E = '';
    Inc(FVersion);
  finally
    FLock.Leave;
  end;
end;

function TNetActSampler.AccIndex(const Key: string): Integer;
var
  k: Integer;
begin
  if FKeys.Find(Key, k) then
    Exit(PtrInt(FKeys.Objects[k]));
  Result := Length(FAcc);
  SetLength(FAcc, Result + 1);
  FAcc[Result] := Default(TNaAcc);
  FKeys.AddObject(Key, TObject(PtrInt(Result)));
end;

procedure TNetActSampler.AddBytes(Pid: Integer; const Proto: string; V6, Send: Boolean; const A1: string; P1: Word;
  const A2: string; P2: Word; Size: QWord);
var
  la, ra, key: string;
  lp, rp: Word;
  i: Integer;
begin
  FLock.Enter;
  try
    // địa chỉ nào là của máy này (sự kiện nhận có thể ghi ngược chiều)
    if (FLocal.IndexOf(A1) < 0) and (FLocal.IndexOf(A2) >= 0) then
    begin
      la := A2; lp := P2; ra := A1; rp := P1;
    end
    else
    begin
      la := A1; lp := P1; ra := A2; rp := P2;
    end;
    key := IntToStr(Pid) + '|' + Proto + '|' + la + '|' + IntToStr(lp) + '|' + ra + '|' + IntToStr(rp);
    i := AccIndex(key);
    with FAcc[i] do
    begin
      if C.Proto = '' then
      begin
        C.Pid := Pid;
        C.Proto := Proto;
        C.V6 := V6;
        C.LocalAddr := la;
        C.LocalPort := lp;
        C.RemoteAddr := ra;
        C.RemotePort := rp;
        {$IFDEF WINDOWS}
        // tiến trình mới (VD curl chạy vài giây rồi thoát): đọc tên ngay, đợi lần làm mới bảng thì có thể đã muộn
        if (Pid > 4) and (FNames.IndexOfName(IntToStr(Pid)) < 0) then
        begin
          FPaths.Values[IntToStr(Pid)] := ProcessPathOf(Pid) + ' ';
          if Trim(FPaths.Values[IntToStr(Pid)]) <> '' then
            FNames.Values[IntToStr(Pid)] := ExtractFileName(Trim(FPaths.Values[IntToStr(Pid)]));
        end;
        {$ENDIF}
      end;
      if Send then
      begin
        Inc(DSend, Size);
        Inc(USend, Size);
      end
      else
      begin
        Inc(DRecv, Size);
        Inc(URecv, Size);
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TNetActSampler.RefreshTables;
var
  ifs: TNetIfaceArray;
  i: Integer;
  nm: TStringList;
  rows: TConnArray;
begin
  rows := nil;
  if not FDemo then
    ListConnections(rows)
  else
    rows := DemoConnections;
  nm := nil;
  if not FDemo then
    nm := ProcessNameMap;
  FLock.Enter;
  try
    FConnRows := rows;
    if nm <> nil then
    begin
      FNames.Assign(nm);
      // PID đã thoát (Windows dùng lại PID) → bỏ đường dẫn cũ, lần sau đọc lại – tránh chặn / mở nhầm tệp chạy
      for i := FPaths.Count - 1 downto 0 do
        if nm.IndexOfName(FPaths.Names[i]) < 0 then
          FPaths.Delete(i);
    end;
    FLocal.Clear;
    FLocal.Add('127.0.0.1');  {noi18n}
    FLocal.Add('::1');  {noi18n}
    for i := 0 to High(rows) do
      if (rows[i].LocalAddr <> '') and (rows[i].LocalAddr <> '0.0.0.0') and (rows[i].LocalAddr <> '::') then  {noi18n}
        FLocal.Add(rows[i].LocalAddr);
  finally
    FLock.Leave;
  end;
  nm.Free;
  if not FDemo then
  begin
    ifs := ListIfaces;
    FLock.Enter;
    try
      FIfNet.Clear;
      for i := 0 to High(ifs) do
      begin
        FLocal.Add(IpToStr(ifs[i].Ip));
        {$IFDEF WINDOWS}
        FIfNet.Values[IpToStr(ifs[i].Ip)] := IfThen(ifs[i].Desc <> '', ifs[i].Desc, ifs[i].Name);
        {$ELSE}
        FIfNet.Values[IpToStr(ifs[i].Ip)] := ifs[i].Name;
        {$ENDIF}
      end;
    finally
      FLock.Leave;
    end;
  end;
end;

{ ss -tinpH: dòng socket rồi dòng thông tin (bắt đầu bằng khoảng trắng) có bytes_sent: / bytes_received: }
procedure SplitHostPort(const S: string; out Host: string; out Port: Word; out V6: Boolean);
var
  c: Integer;
  h: string;
begin
  c := RPos(':', S);
  h := Copy(S, 1, c - 1);
  Port := StrToIntDef(Copy(S, c + 1, 10), 0);
  if (h <> '') and (h[1] = '[') then
    h := Copy(h, 2, Length(h) - 2);
  c := Pos('%', h);
  if c > 0 then
    h := Copy(h, 1, c - 1);
  if StartsText('::ffff:', h) and (Pos('.', h) > 0) then  {noi18n}
    h := Copy(h, 8, MaxInt);
  V6 := Pos(':', h) > 0;
  Host := h;
end;

function NumAfter(const S, Tag: string): QWord;
var
  p, e: Integer;
begin
  Result := 0;
  p := Pos(Tag, S);
  if p = 0 then
    Exit;
  Inc(p, Length(Tag));
  e := p;
  while (e <= Length(S)) and (S[e] in ['0'..'9']) do
    Inc(e);
  Result := StrToQWordDef(Copy(S, p, e - p), 0);
end;

procedure TNetActSampler.SampleSs(First: Boolean);
var
  outp, ln, la, ra, key: string;
  sl: TStringList;
  i, j, pid, p: Integer;
  f: TStringArray;
  lp, rp: Word;
  v6, dummy: Boolean;
  snt, rcv: QWord;
  seen: TStringList;
begin
  if RunCapture('ss', ['-tinpH'], outp, 5000) <> 0 then  {noi18n}
    Exit;
  sl := TStringList.Create;
  seen := TStringList.Create;
  try
    sl.Text := outp;
    i := 0;
    while i < sl.Count do
    begin
      ln := sl[i];
      Inc(i);
      if (ln = '') or (ln[1] in [' ', #9]) then
        Continue;
      f := ln.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if Length(f) < 5 then
        Continue;
      SplitHostPort(f[3], la, lp, v6);
      SplitHostPort(f[4], ra, rp, dummy);
      pid := -1;
      p := Pos('pid=', ln);  {noi18n}
      if p > 0 then
        pid := StrToIntDef(Copy(ln, p + 4, PosEx(',', ln, p) - p - 4), -1);
      snt := 0;
      rcv := 0;
      while (i < sl.Count) and (sl[i] <> '') and (sl[i][1] in [' ', #9]) do
      begin
        snt := Max(snt, NumAfter(sl[i], 'bytes_sent:'));  {noi18n}
        if snt = 0 then
          snt := NumAfter(sl[i], 'bytes_acked:');  {noi18n}
        rcv := Max(rcv, NumAfter(sl[i], 'bytes_received:'));  {noi18n}
        Inc(i);
      end;
      key := IntToStr(pid) + '|TCP|' + la + '|' + IntToStr(lp) + '|' + ra + '|' + IntToStr(rp);  {noi18n}
      seen.Add(key);
      FLock.Enter;
      try
        j := AccIndex(key);
        with FAcc[j] do
        begin
          if C.Proto = '' then
          begin
            C.Pid := pid;
            C.Proto := 'TCP';  {noi18n}
            C.V6 := v6;
            C.LocalAddr := la;
            C.LocalPort := lp;
            C.RemoteAddr := ra;
            C.RemotePort := rp;
          end;
          if Base then
          begin
            if snt >= CumSend then
            begin
              Inc(DSend, snt - CumSend);
              Inc(USend, snt - CumSend);
            end;
            if rcv >= CumRecv then
            begin
              Inc(DRecv, rcv - CumRecv);
              Inc(URecv, rcv - CumRecv);
            end;
          end
          else if not First then
          begin
            // socket mới mở giữa hai lần đọc: tính toàn bộ
            Inc(DSend, snt);
            Inc(USend, snt);
            Inc(DRecv, rcv);
            Inc(URecv, rcv);
          end;
          Base := True;
          CumSend := snt;
          CumRecv := rcv;
        end;
      finally
        FLock.Leave;
      end;
    end;
  finally
    sl.Free;
    seen.Free;
  end;
end;

{ nettop -P -L 1 -x -n -J bytes_in,bytes_out: dòng "tên.pid,bytes_in,bytes_out," – bộ đếm tích luỹ theo tiến trình }
procedure TNetActSampler.SampleNettop(First: Boolean);
var
  outp, nm, key: string;
  sl: TStringList;
  i, j, c, ci, co, pid: Integer;
  f: TStringArray;
  bin, bout: QWord;
begin
  if RunCapture('nettop', ['-P', '-L', '1', '-x', '-n', '-J', 'bytes_in,bytes_out'], outp, 8000) <> 0 then  {noi18n}
    Exit;
  sl := TStringList.Create;
  try
    sl.Text := outp;
    ci := -1;
    co := -1;
    for i := 0 to sl.Count - 1 do
    begin
      f := sl[i].Split([',']);
      if (ci < 0) and (Pos('bytes_in', sl[i]) > 0) then  {noi18n}
      begin
        for j := 0 to High(f) do
          if Trim(f[j]) = 'bytes_in' then  {noi18n}
            ci := j
          else if Trim(f[j]) = 'bytes_out' then  {noi18n}
            co := j;
        Continue;
      end;
      if (ci < 0) or (co < 0) or (Length(f) <= Max(ci, co)) then
        Continue;
      nm := '';
      pid := -1;
      for j := 0 to High(f) do
      begin
        c := RPos('.', f[j]);
        if (c > 1) and (StrToIntDef(Copy(f[j], c + 1, 10), -1) >= 0) then
        begin
          nm := Copy(f[j], 1, c - 1);
          pid := StrToIntDef(Copy(f[j], c + 1, 10), -1);
          Break;
        end;
      end;
      if pid < 0 then
        Continue;
      bin := StrToQWordDef(Trim(f[ci]), 0);
      bout := StrToQWordDef(Trim(f[co]), 0);
      key := IntToStr(pid) + '|*|||';  {noi18n}
      FLock.Enter;
      try
        FNames.Values[IntToStr(pid)] := nm;
        j := AccIndex(key);
        with FAcc[j] do
        begin
          if C.Proto = '' then
          begin
            C.Pid := pid;
            C.Proto := '*';
          end;
          if Base then
          begin
            if bout >= CumSend then
            begin
              Inc(DSend, bout - CumSend);
              Inc(USend, bout - CumSend);
            end;
            if bin >= CumRecv then
            begin
              Inc(DRecv, bin - CumRecv);
              Inc(URecv, bin - CumRecv);
            end;
          end;
          Base := True;
          CumSend := bout;
          CumRecv := bin;
        end;
      finally
        FLock.Leave;
      end;
    end;
  finally
    sl.Free;
  end;
end;

procedure TNetActSampler.SampleDemo;
type
  TD = record
    App, RA: string;
    RP: Word;
    S, R: Double;     // Mbps trung bình
  end;
const
  D: array[0..7] of TD = (
    (App: 'chrome.exe'; RA: '142.250.66.78'; RP: 443; S: 0.6; R: 14.0),  {noi18n}
    (App: 'OneDrive.exe'; RA: '13.107.42.12'; RP: 443; S: 9.5; R: 0.3),  {noi18n}
    (App: 'Teams.exe'; RA: '52.112.120.4'; RP: 3478; S: 1.8; R: 2.6),  {noi18n}
    (App: 'svchost.exe'; RA: '8.252.214.126'; RP: 80; S: 0.1; R: 5.2),  {noi18n}
    (App: 'Zalo.exe'; RA: '49.213.78.20'; RP: 443; S: 0.2; R: 0.9),  {noi18n}
    (App: 'msedge.exe'; RA: '204.79.197.200'; RP: 443; S: 0.05; R: 0.4),  {noi18n}
    (App: 'MsMpEng.exe'; RA: '20.190.151.6'; RP: 443; S: 0.02; R: 0.15),  {noi18n}
    (App: 'explorer.exe'; RA: '192.168.1.10'; RP: 445; S: 0.01; R: 0.05));  {noi18n}
var
  i, j, pid: Integer;
  k: Double;
begin
  FLock.Enter;
  try
    for i := 0 to High(D) do
    begin
      // cùng PID với bảng kết nối mẫu (DemoConnections) để cột Kết nối có số
      pid := 2000 + i;
      for j := 0 to High(FConnRows) do
        if SameText(FConnRows[j].Process, D[i].App) then
        begin
          pid := FConnRows[j].Pid;
          Break;
        end;
      FNames.Values[IntToStr(pid)] := D[i].App;
      FPaths.Values[IntToStr(pid)] := 'C:\Program Files\' + ChangeFileExt(D[i].App, '') + '\' + D[i].App;  {noi18n}
      j := AccIndex(IntToStr(pid) + '|TCP|192.168.1.25|' + IntToStr(51000 + i) + '|' + D[i].RA + '|' + IntToStr(D[i].RP));  {noi18n}
      with FAcc[j] do
      begin
        if C.Proto = '' then
        begin
          C.Pid := pid;
          C.Proto := 'TCP';  {noi18n}
          C.LocalAddr := '192.168.1.25';  {noi18n}
          C.LocalPort := 51000 + i;
          C.RemoteAddr := D[i].RA;
          C.RemotePort := D[i].RP;
        end;
        k := 1 + 0.45 * Sin((FSeconds + i * 9) / 5) + 0.2 * Sin(FSeconds / 1.7 + i);
        Inc(DSend, Round(D[i].S * k * 1e6 / 8));
        Inc(DRecv, Round(D[i].R * k * 1e6 / 8));
        Inc(USend, Round(D[i].S * k * 1e6 / 8));
        Inc(URecv, Round(D[i].R * k * 1e6 / 8));
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

{ gộp kết nối im lặng > 5 phút vào một mục "cũ" theo PID (giữ tổng của ứng dụng, bảng không phình) }
procedure TNetActSampler.Prune(NowMs: QWord);
var
  keep: array of TNaAcc;
  old: TStringList;
  i, k, n: Integer;
  key: string;
begin
  FLock.Enter;
  try
    if Length(FAcc) < 3000 then
      Exit;
    SetLength(keep, Length(FAcc));   // cấp một lần, cắt bớt ở cuối (không SetLength(+1) trong vòng ~3000 mục)
    n := 0;
    old := TStringList.Create;
    old.Sorted := True;
    try
      for i := 0 to High(FAcc) do
        if (FAcc[i].C.RemoteAddr = '') or (NowMs - FAcc[i].C.LastT < 300000) or (FAcc[i].DSend + FAcc[i].DRecv > 0) or
          (FMethod in [nmSs, nmNettop]) and FAcc[i].Base and (NowMs - FAcc[i].C.LastT < 900000) then
        begin
          keep[n] := FAcc[i];
          Inc(n);
        end
        else
        begin
          key := IntToStr(FAcc[i].C.Pid) + '|-|||';  {noi18n}
          if not old.Find(key, k) then
          begin
            keep[n] := Default(TNaAcc);
            keep[n].C.Pid := FAcc[i].C.Pid;
            keep[n].C.Proto := '-';
            k := old.AddObject(key, TObject(PtrInt(n)));
            Inc(n);
          end;
          with keep[PtrInt(old.Objects[k])] do
          begin
            Inc(C.SendTotal, FAcc[i].C.SendTotal);
            Inc(C.RecvTotal, FAcc[i].C.RecvTotal);
            Inc(USend, FAcc[i].USend);
            Inc(URecv, FAcc[i].URecv);
          end;
        end;
      // gộp mục "cũ" trùng PID đã có từ lần trước
      SetLength(keep, n);
      FAcc := keep;
      FKeys.Clear;
      for i := 0 to High(FAcc) do
      begin
        with FAcc[i].C do
          if Proto = '-' then
            key := IntToStr(Pid) + '|-|||'  {noi18n}
          else if Proto = '*' then
            key := IntToStr(Pid) + '|*|||'  {noi18n}
          else
            key := IntToStr(Pid) + '|' + Proto + '|' + LocalAddr + '|' + IntToStr(LocalPort) + '|' + RemoteAddr + '|' +
              IntToStr(RemotePort);
        if FKeys.IndexOf(key) < 0 then
          FKeys.AddObject(key, TObject(PtrInt(i)));
      end;
    finally
      old.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

function AppKey(const N: string): string;
begin
  Result := LowerCase(N);
end;

{ chỉ mục tìm nhanh cho danh sách "pid=giá trị" (IndexOfName / Values của TStrings là tìm tuyến tính):
  danh sách sắp xếp theo tên, Objects = vị trí trong L; tên trùng giữ mục đầu như Values[] }
function NameIndex(L: TStrings): TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  Result.Capacity := L.Count;
  for i := 0 to L.Count - 1 do
    Result.AddObject(L.Names[i], TObject(PtrInt(i)));
end;

function IndexedValue(L: TStrings; Idx: TStringList; const Name: string): string;
var
  k: Integer;
begin
  if Idx.Find(Name, k) then
    Result := L.ValueFromIndex[PtrInt(Idx.Objects[k])]
  else
    Result := '';
end;

procedure TNetActSampler.Tick(NowMs: QWord);
var
  i, j, k, a, nc: Integer;
  apps: TNaAppArray;
  idx, nameIdx, pathIdx, netIdx: TStringList;
  nm, key, net, day, pidS: string;
  sB, rB: Double;
  hb: TNaHistBox;
  topTot: array of QWord;   // nơi trao đổi nhiều nhất: tổng byte theo chỉ số ứng dụng
  tot: QWord;
  conns: TNaConnArray;
  connCount: TStringList;   // pid (sắp xếp) → Objects = số kết nối
  tmp: TNaApp;
begin
  day := FormatDateTime('yyyy-mm-dd', Now);  {noi18n}
  idx := TStringList.Create;
  idx.Sorted := True;
  connCount := TStringList.Create;
  connCount.Sorted := True;
  nameIdx := nil;
  pathIdx := nil;
  netIdx := nil;
  topTot := nil;
  FLock.Enter;
  try
    Inc(FSeconds);
    apps := nil;
    conns := nil;
    // tra theo PID mỗi giây cho tới ~3000 kết nối: dựng chỉ mục một lần thay vì Values[] tuyến tính từng kết nối
    nameIdx := NameIndex(FNames);
    pathIdx := NameIndex(FPaths);
    netIdx := NameIndex(FIfNet);
    // số kết nối mỗi tiến trình (TCP đang thiết lập + UDP)
    for i := 0 to High(FConnRows) do
      if (FConnRows[i].Proto = 'UDP') or (FConnRows[i].State = 'ESTABLISHED') then  {noi18n}
      begin
        key := IntToStr(FConnRows[i].Pid);
        if connCount.Find(key, j) then
          connCount.Objects[j] := TObject(PtrInt(connCount.Objects[j]) + 1)
        else
          connCount.AddObject(key, TObject(PtrInt(1)));
      end;
    sB := 0;
    rB := 0;
    SetLength(conns, Length(FAcc));
    nc := 0;
    for i := 0 to High(FAcc) do
      with FAcc[i] do
      begin
        C.SendBps := DSend * 8.0;
        C.RecvBps := DRecv * 8.0;
        Inc(C.SendTotal, DSend);
        Inc(C.RecvTotal, DRecv);
        if DSend + DRecv > 0 then
          C.LastT := NowMs;
        sB := sB + C.SendBps;
        rB := rB + C.RecvBps;
        DSend := 0;
        DRecv := 0;
        pidS := IntToStr(C.Pid);
        if C.Pid >= 0 then
          nm := IndexedValue(FNames, nameIdx, pidS)
        else
          nm := '';
        if C.Pid = 4 then
          nm := 'System';  {noi18n}
        if nm = '' then
          if C.Pid < 0 then
            nm := _('(tiến trình khác – cần quyền root)')
          else
            nm := 'PID ' + pidS;  {noi18n}
        // sổ mức dùng
        if FRecord and (USend + URecv > 0) then
        begin
          net := IndexedValue(FIfNet, netIdx, C.LocalAddr);
          if net = '' then
            if (C.RemoteAddr = '127.0.0.1') or (C.RemoteAddr = '::1') then  {noi18n}
              net := _('Nội bộ máy (loopback)')
            else
              net := _('Khác');
          UsageAdd(day, nm, net, USend, URecv);
        end;
        if FRecord then
        begin
          USend := 0;
          URecv := 0;
        end;
        if (C.RemoteAddr <> '') and (NowMs - C.LastT < 120000) then
        begin
          conns[nc] := C;
          Inc(nc);
        end;
        if C.SendTotal + C.RecvTotal = 0 then
          Continue;
        key := AppKey(nm);
        if not idx.Find(key, k) then
        begin
          a := Length(apps);
          SetLength(apps, a + 1);
          SetLength(topTot, a + 1);
          apps[a] := Default(TNaApp);
          apps[a].App := nm;
          topTot[a] := 0;
          idx.AddObject(key, TObject(PtrInt(a)));
        end
        else
          a := PtrInt(idx.Objects[k]);
        apps[a].SendBps := apps[a].SendBps + C.SendBps;
        apps[a].RecvBps := apps[a].RecvBps + C.RecvBps;
        Inc(apps[a].SendTotal, C.SendTotal);
        Inc(apps[a].RecvTotal, C.RecvTotal);
        if (apps[a].Path = '') and (C.Pid > 0) then
          apps[a].Path := Trim(IndexedValue(FPaths, pathIdx, pidS));
        k := -1;
        for j := 0 to High(apps[a].Pids) do
          if apps[a].Pids[j] = C.Pid then
            k := j;
        if k < 0 then
        begin
          SetLength(apps[a].Pids, Length(apps[a].Pids) + 1);
          apps[a].Pids[High(apps[a].Pids)] := C.Pid;
          if connCount.Find(pidS, j) then
            apps[a].Conns := apps[a].Conns + PtrInt(connCount.Objects[j]);
        end;
        // nơi trao đổi nhiều nhất
        if C.RemoteAddr <> '' then
        begin
          tot := C.SendTotal + C.RecvTotal;
          if (apps[a].TopRemote = '') or (topTot[a] < tot) then
          begin
            topTot[a] := tot;
            apps[a].TopRemote := AddrPort(C.RemoteAddr, C.RemotePort, C.V6);
          end;
        end;
      end;
    SetLength(conns, nc);
    for a := 0 to High(apps) do
    begin
      key := AppKey(apps[a].App);
      if not FHist.Find(key, k) then
      begin
        hb := TNaHistBox.Create;
        SetLength(hb.H, NA_HIST);
        FHist.AddObject(key, hb);
      end
      else
        hb := TNaHistBox(FHist.Objects[k]);
      Move(hb.H[1], hb.H[0], (NA_HIST - 1) * SizeOf(Double));
      hb.H[NA_HIST - 1] := apps[a].SendBps + apps[a].RecvBps;
      apps[a].Hist := Copy(hb.H);
    end;
    // sắp xếp theo băng thông hiện tại, rồi theo tổng
    for i := 1 to High(apps) do
    begin
      tmp := apps[i];
      j := i - 1;
      while (j >= 0) and ((apps[j].SendBps + apps[j].RecvBps < tmp.SendBps + tmp.RecvBps) or
        ((apps[j].SendBps + apps[j].RecvBps = tmp.SendBps + tmp.RecvBps) and
        (apps[j].SendTotal + apps[j].RecvTotal < tmp.SendTotal + tmp.RecvTotal))) do
      begin
        apps[j + 1] := apps[j];
        Dec(j);
      end;
      apps[j + 1] := tmp;
    end;
    FSnap.Method := FMethod;
    FSnap.Seconds := FSeconds;
    FSnap.SendBps := sB;
    FSnap.RecvBps := rB;
    FSnap.Apps := apps;
    FSnap.Conns := conns;
    FSnap.Running := True;
    Inc(FVersion);
  finally
    FLock.Leave;
    idx.Free;
    connCount.Free;
    nameIdx.Free;
    pathIdx.Free;
    netIdx.Free;
  end;
  if FRecord and (NowMs - FLastFlush >= 60000) then
  begin
    FLastFlush := NowMs;
    UsageFlush;
  end;
end;

{ đường dẫn tệp chạy của PID chưa biết: tìm PID thiếu trong khoá (chỉ mục sắp xếp, không IndexOfName tuyến tính
  mỗi kết nối), đọc đường dẫn NGOÀI khoá (gọi hệ điều hành – không giữ khoá làm giao diện chờ Snapshot), rồi ghi lại }
procedure TNetActSampler.FillNewPaths;
var
  idx, need: TStringList;
  i, k, minPid: Integer;
  pidS: string;
  found: array of string;
begin
  {$IFDEF WINDOWS}
  minPid := 5;
  {$ELSE}
  minPid := 1;
  {$ENDIF}
  need := TStringList.Create;
  need.Sorted := True;
  need.Duplicates := dupIgnore;
  idx := nil;
  try
    FLock.Enter;
    try
      idx := NameIndex(FPaths);
      for i := 0 to High(FAcc) do
        if FAcc[i].C.Pid >= minPid then
        begin
          pidS := IntToStr(FAcc[i].C.Pid);
          if not idx.Find(pidS, k) then
            need.Add(pidS);
        end;
    finally
      FLock.Leave;
    end;
    if need.Count = 0 then
      Exit;
    SetLength(found, need.Count);
    for i := 0 to need.Count - 1 do
      found[i] := ProcessPathOf(StrToInt(need[i])) + ' ';
    FLock.Enter;
    try
      for i := 0 to need.Count - 1 do
        if FPaths.IndexOfName(need[i]) < 0 then
          FPaths.Add(need[i] + '=' + found[i]);
    finally
      FLock.Leave;
    end;
  finally
    idx.Free;
    need.Free;
  end;
end;

procedure TNetActSampler.Execute;
var
  nextT, lastRef, t: QWord;
  needAdm, first: Boolean;
  e: string;
begin
  FLastFlush := GetTickCount64;
  RefreshTables;
  lastRef := GetTickCount64;
  e := '';
  needAdm := False;
  if FDemo then
    FMethod := nmDemo
  else
  begin
    {$IFDEF WINDOWS}
    FMethod := nmEtw;
    GSink := Self;
    e := EtwStart(needAdm);
    if e = '' then
      FEtwThread := TEtwThread.Create(False);
    {$ELSE}
    {$IFDEF DARWIN}
    FMethod := nmNettop;
    if FindTool('nettop') = '' then  {noi18n}
      e := _('Không có lệnh nettop.');
    {$ELSE}
    FMethod := nmSs;
    if FindTool('ss') = '' then  {noi18n}
      e := _('Không có lệnh ss (gói iproute2).');
    FSnap.Partial := not IsElevated;
    {$ENDIF}
    {$ENDIF}
  end;
  FLock.Enter;
  FSnap.Method := FMethod;
  FLock.Leave;
  // lỗi bất ngờ: báo lỗi, vẫn dọn phiên ETW, ghi mức dùng dữ liệu và tắt cờ Running (finally)
  try
  try
  if e <> '' then
  begin
    SetErr(e, needAdm);
    {$IFDEF WINDOWS}
    GSink := nil;
    {$ENDIF}
    Exit;
  end;
  first := True;
  case FMethod of
    nmSs: SampleSs(True);
    nmNettop: SampleNettop(True);
  end;
  nextT := GetTickCount64 + 1000;
  while not Terminated do
  begin
    t := GetTickCount64;
    if t < nextT then
    begin
      FStopEv.WaitFor(nextT - t);
      Continue;
    end;
    nextT := nextT + 1000;
    if nextT < GetTickCount64 then
      nextT := GetTickCount64 + 1000;
    case FMethod of
      nmSs: SampleSs(False);
      nmNettop: SampleNettop(False);
      nmDemo: SampleDemo;
    end;
    first := False;
    if GetTickCount64 - lastRef >= 3000 then
    begin
      RefreshTables;
      lastRef := GetTickCount64;
    end;
    // đường dẫn tệp chạy của tiến trình mới
    {$IFNDEF WINDOWS}
    if not FDemo then
    {$ENDIF}
      FillNewPaths;
    Tick(GetTickCount64);
    if FSeconds mod 60 = 0 then
      Prune(GetTickCount64);
  end;
  except
    on E: Exception do
      SetErr(E.Message, False);
  end;
  finally
  {$IFDEF WINDOWS}
  if FEtwThread <> nil then
  begin
    EtwStopSession;               // ProcessTrace trả về
    CloseTrace(GTrace);
    FEtwThread.WaitFor;
    FreeAndNil(FEtwThread);
  end;
  GSink := nil;
  {$ENDIF}
  if FRecord then
    UsageFlush;
  FLock.Enter;
  FSnap.Running := False;
  Inc(FVersion);
  FLock.Leave;
  end;
end;

function SampleFor(Seconds: Integer; Demo, Rec: Boolean): TNaSnapshot;
var
  s: TNetActSampler;
  t0: QWord;
begin
  s := TNetActSampler.Create(Demo, Rec);
  try
    t0 := GetTickCount64;
    while GetTickCount64 - t0 < QWord(Max(1, Seconds)) * 1000 + 300 do
    begin
      Sleep(100);
      if s.Finished then
        Break;
    end;
    s.Shutdown;
    Result := s.Snapshot;
  finally
    s.Free;
  end;
end;

{ ---------- cổng đang nghe ---------- }

function ScopeText(S: TListenScope; const Addr: string): string;
begin
  case S of
    lsAll: Result := _('Mọi card mạng');
    lsLocal: Result := _('Chỉ máy này');
  else
    Result := Format(_('Chỉ card %s'), [Addr]);
  end;
end;

function FwText(S: TFwState): string;
begin
  case S of
    fwOff: Result := _('Tường lửa đang tắt');
    fwAllowed: Result := _('Cho phép');
    fwBlocked: Result := _('Chặn (quy tắc)');
    fwDefault: Result := _('Chặn (mặc định)');
    fwLocalOnly: Result := _('Không mở ra mạng');
  else
    Result := '—';
  end;
end;

function PortInList(const Spec: string; Port: Word): Boolean;
var
  parts: TStringArray;
  i, c, a, b: Integer;
  p: string;
begin
  if (Spec = '') or (Spec = '*') then
    Exit(True);
  parts := Spec.Split([',']);
  for i := 0 to High(parts) do
  begin
    p := Trim(parts[i]);
    c := Pos('-', p);
    if c > 0 then
    begin
      a := StrToIntDef(Copy(p, 1, c - 1), -1);
      b := StrToIntDef(Copy(p, c + 1, 10), -1);
      if (a >= 0) and (Port >= a) and (Port <= b) then
        Exit(True);
    end
    else if StrToIntDef(p, -1) = Port then
      Exit(True);
  end;
  Result := False;
end;

function ExpandEnv(const S: string): string;
var
  p, e: Integer;
  v: string;
begin
  Result := S;
  p := Pos('%', Result);
  while p > 0 do
  begin
    e := PosEx('%', Result, p + 1);
    if e = 0 then
      Break;
    v := SysUtils.GetEnvironmentVariable(Copy(Result, p + 1, e - p - 1));
    if v = '' then
      Break;
    Result := Copy(Result, 1, p - 1) + v + Copy(Result, e + 1, MaxInt);
    p := Pos('%', Result);
  end;
end;

procedure EvalFw(var R: TListenRow; const F: TFwInfo);
var
  i, pr, prof: Integer;
  anyOn, match: Boolean;
  blockName, allowName: string;
begin
  if R.Scope = lsLocal then
  begin
    R.Fw := fwLocalOnly;
    Exit;
  end;
  if not F.Ok then
  begin
    R.Fw := fwUnknown;
    Exit;
  end;
  anyOn := False;
  for i := 0 to 2 do
    if ((F.CurProfiles shr i) and 1 = 1) and F.Enabled[i] then
      anyOn := True;
  // hồ sơ đang dùng mà tường lửa tắt → cổng mở ra mạng đó
  for i := 0 to 2 do
    if ((F.CurProfiles shr i) and 1 = 1) and not F.Enabled[i] then
    begin
      R.Fw := fwOff;
      Exit;
    end;
  if not anyOn then
  begin
    R.Fw := fwOff;
    Exit;
  end;
  if R.Proto = 'TCP' then  {noi18n}
    pr := 6
  else
    pr := 17;
  prof := F.CurProfiles;
  blockName := '';
  allowName := '';
  for i := 0 to High(F.Rules) do
  begin
    if (F.Rules[i].Profiles and prof) = 0 then
      Continue;
    if (F.Rules[i].Proto <> 256) and (F.Rules[i].Proto <> pr) then
      Continue;
    if not PortInList(F.Rules[i].Ports, R.Port) then
      Continue;
    match := (F.Rules[i].App = '') or ((R.Path <> '') and SameText(ExpandEnv(F.Rules[i].App), R.Path));
    if not match then
      Continue;
    if F.Rules[i].Allow then
    begin
      if allowName = '' then
        allowName := F.Rules[i].Name;
    end
    else if blockName = '' then
      blockName := F.Rules[i].Name;
  end;
  if blockName <> '' then
  begin
    R.Fw := fwBlocked;
    R.FwRule := blockName;
  end
  else if allowName <> '' then
  begin
    R.Fw := fwAllowed;
    R.FwRule := allowName;
  end
  else
    R.Fw := fwDefault;
end;

function ListListening(const Conns: TConnArray; const Fw: TFwInfo): TListenArray;
var
  i, j: Integer;
  r: TListenRow;
  dup: Boolean;
  paths: TStringList;
begin
  Result := nil;
  paths := TStringList.Create;
  try
    for i := 0 to High(Conns) do
    begin
      if not ((Conns[i].Proto = 'UDP') or (Conns[i].State = 'LISTEN')) then  {noi18n}
        Continue;
      r := Default(TListenRow);
      r.Proto := Conns[i].Proto;
      r.V6 := Conns[i].V6;
      r.Addr := Conns[i].LocalAddr;
      if r.Addr = '' then
        r.Addr := IpToStr(Conns[i].LocalIp);
      r.Port := Conns[i].LocalPort;
      r.Pid := Conns[i].Pid;
      r.Process := Conns[i].Process;
      dup := False;
      for j := 0 to High(Result) do
        if (Result[j].Proto = r.Proto) and (Result[j].Addr = r.Addr) and (Result[j].Port = r.Port) and
          (Result[j].Pid = r.Pid) then
          dup := True;
      if dup then
        Continue;
      if (r.Addr = '0.0.0.0') or (r.Addr = '::') or (r.Addr = '') then  {noi18n}
        r.Scope := lsAll
      else if StartsStr('127.', r.Addr) or (r.Addr = '::1') then  {noi18n}
        r.Scope := lsLocal
      else
        r.Scope := lsIface;
      if r.Proto = 'TCP' then  {noi18n}
      begin
        r.Service := ServiceName(r.Port);
        if r.Service <> '' then
          r.Risk := PortRisk(r.Port);
      end
      else if (r.Port = 53) or (r.Port = 67) or (r.Port = 69) or (r.Port = 123) or (r.Port = 137) or (r.Port = 161) or
        (r.Port = 500) or (r.Port = 514) or (r.Port = 1900) or (r.Port = 5353) or (r.Port = 5355) then
        r.Service := ServiceName(r.Port);
      if r.Scope = lsLocal then
        r.Risk := 0;
      if r.Pid > 0 then
      begin
        j := paths.IndexOfName(IntToStr(r.Pid));
        if j < 0 then
        begin
          r.Path := ProcessPathOf(r.Pid);
          paths.Values[IntToStr(r.Pid)] := r.Path + ' ';
        end
        else
          r.Path := Trim(paths.ValueFromIndex[j]);
      end;
      EvalFw(r, Fw);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := r;
    end;
  finally
    paths.Free;
  end;
  // TCP trước, theo cổng
  for i := 1 to High(Result) do
  begin
    r := Result[i];
    j := i - 1;
    while (j >= 0) and ((Result[j].Proto > r.Proto) or ((Result[j].Proto = r.Proto) and (Result[j].Port > r.Port))) do
    begin
      Result[j + 1] := Result[j];
      Dec(j);
    end;
    Result[j + 1] := r;
  end;
end;

function ReadFirewall(out F: TFwInfo): Boolean;
{$IFDEF WINDOWS}
const
  PS =
    '$ErrorActionPreference="SilentlyContinue";[Console]::OutputEncoding=[Text.Encoding]::UTF8;' +  {noi18n}
    '$f=New-Object -ComObject HNetCfg.FwPolicy2;' +  {noi18n}
    '"P|$($f.CurrentProfileTypes)|$($f.FirewallEnabled(1))|$($f.FirewallEnabled(2))|$($f.FirewallEnabled(4))";' +  {noi18n}
    '$f.Rules|?{$_.Enabled -and $_.Direction -eq 1}|%{"R|$($_.Action)|$($_.Protocol)|$($_.LocalPorts)|$($_.Profiles)|$($_.ApplicationName)|$($_.Name)"}';  {noi18n}
var
  outp: string;
  sl: TStringList;
  i: Integer;
  f_: TStringArray;
  r: TFwRule;
{$ENDIF}
begin
  F := Default(TFwInfo);
  Result := False;
  {$IFDEF WINDOWS}
  if (RunPowerShell(PS, outp, 30000) <> 0) and (outp = '') then
    Exit;
  sl := TStringList.Create;
  try
    sl.Text := outp;
    for i := 0 to sl.Count - 1 do
    begin
      f_ := sl[i].Split(['|']);
      if (Length(f_) >= 5) and (f_[0] = 'P') then
      begin
        F.CurProfiles := StrToIntDef(f_[1], 0);
        F.Enabled[0] := SameText(f_[2], 'True');  {noi18n}
        F.Enabled[1] := SameText(f_[3], 'True');  {noi18n}
        F.Enabled[2] := SameText(f_[4], 'True');  {noi18n}
        F.Ok := True;
      end
      else if (Length(f_) >= 7) and (f_[0] = 'R') then
      begin
        r := Default(TFwRule);
        r.Allow := f_[1] = '1';
        r.Proto := StrToIntDef(f_[2], 256);
        r.Ports := f_[3];
        r.Profiles := StrToIntDef(f_[4], $7FFFFFFF);
        r.App := f_[5];
        r.Name := f_[6];
        // cổng kiểu từ khoá (RPC, IPHTTPS…) – không so được theo số
        if (r.Ports <> '') and (r.Ports <> '*') and not (r.Ports[1] in ['0'..'9']) then
          Continue;
        SetLength(F.Rules, Length(F.Rules) + 1);
        F.Rules[High(F.Rules)] := r;
      end;
    end;
  finally
    sl.Free;
  end;
  Result := F.Ok;
  {$ENDIF}
end;

function DemoFirewall: TFwInfo;

  procedure R(Allow: Boolean; Proto: Integer; const Ports, Name: string);
  begin
    SetLength(Result.Rules, Length(Result.Rules) + 1);
    Result.Rules[High(Result.Rules)].Allow := Allow;
    Result.Rules[High(Result.Rules)].Proto := Proto;
    Result.Rules[High(Result.Rules)].Ports := Ports;
    Result.Rules[High(Result.Rules)].Profiles := 3;
    Result.Rules[High(Result.Rules)].Name := Name;
  end;

begin
  Result := Default(TFwInfo);
  Result.Ok := True;
  Result.CurProfiles := 2;
  Result.Enabled[0] := True;
  Result.Enabled[1] := True;
  Result.Enabled[2] := True;
  R(True, 6, '3389', 'Remote Desktop - User Mode (TCP-In)');  {noi18n}
  R(True, 6, '445', 'File and Printer Sharing (SMB-In)');  {noi18n}
  R(True, 17, '5353', 'mDNS (UDP-In)');  {noi18n}
  R(True, 6, '3306', 'MySQL Server');  {noi18n}
  R(False, 6, '7070', 'Chặn AnyDesk (quản trị đặt)');  {noi18n}
end;

{ ---------- mức dùng dữ liệu ---------- }

var
  GUsageLock: SyncObjs.TCriticalSection;
  GUsagePend: TStringList;            // "ngày<TAB>app<TAB>mạng" = "gửi|nhận"

function UsageDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'netusage';  {noi18n}
end;

function CleanField(const S: string): string;
begin
  Result := StringReplace(StringReplace(S, #9, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, '=', '-', [rfReplaceAll]);
end;

procedure UsageAdd(const Day, App, Net: string; Sent, Recv: QWord);
var
  k: string;
  i, c: Integer;
  v: string;
begin
  k := Day + #9 + CleanField(App) + #9 + CleanField(Net);
  GUsageLock.Enter;
  try
    i := GUsagePend.IndexOfName(k);
    if i < 0 then
      GUsagePend.Add(k + '=' + IntToStr(Sent) + '|' + IntToStr(Recv))
    else
    begin
      v := GUsagePend.ValueFromIndex[i];
      c := Pos('|', v);
      GUsagePend.ValueFromIndex[i] := IntToStr(StrToQWordDef(Copy(v, 1, c - 1), 0) + Sent) + '|' +
        IntToStr(StrToQWordDef(Copy(v, c + 1, 30), 0) + Recv);
    end;
  finally
    GUsageLock.Leave;
  end;
end;

type
  TUsageVal = record
    S, R: QWord;
  end;
  TUsageValArray = array of TUsageVal;

{ cộng dồn một dòng ngày · ứng dụng · mạng: Keys sắp xếp (Find nhị phân – tệp tháng có thể vài nghìn dòng,
  IndexOfName tuyến tính mỗi dòng thành O(n²) mỗi phút), Objects = chỉ số trong Vals }
procedure MergeLine(Keys: TStringList; var Vals: TUsageValArray; const Key: string; S, R: QWord);
var
  i, n: Integer;
begin
  if Keys.Find(Key, i) then
    n := PtrInt(Keys.Objects[i])
  else
  begin
    n := Keys.Count;
    if n > High(Vals) then
      SetLength(Vals, Max(64, Length(Vals) * 2));
    Vals[n].S := 0;
    Vals[n].R := 0;
    Keys.AddObject(Key, TObject(PtrInt(n)));
  end;
  Inc(Vals[n].S, S);
  Inc(Vals[n].R, R);
end;

procedure UsageFlush;
var
  pend, months, map, sl: TStringList;
  i, j, c, n: Integer;
  m, fn, v: string;
  vals: TUsageValArray;
  f: TStringArray;
  sr: TSearchRec;
  cut: string;
begin
  GUsageLock.Enter;
  try
    if GUsagePend.Count = 0 then
      Exit;
    pend := TStringList.Create;
    pend.Assign(GUsagePend);
    GUsagePend.Clear;
  finally
    GUsageLock.Leave;
  end;
  months := TStringList.Create;
  months.Sorted := True;
  months.Duplicates := dupIgnore;
  try
    ForceDirectories(UsageDir);
    for i := 0 to pend.Count - 1 do
      months.Add(Copy(pend.Names[i], 1, 7));
    for i := 0 to months.Count - 1 do
    begin
      m := months[i];
      fn := IncludeTrailingPathDelimiter(UsageDir) + m + '.tsv';  {noi18n}
      map := TStringList.Create;
      map.Sorted := True;
      vals := nil;
      sl := TStringList.Create;
      try
        if FileExists(fn) then
        begin
          sl.LoadFromFile(fn, TEncoding.UTF8);
          for j := 0 to sl.Count - 1 do
          begin
            f := sl[j].Split([#9]);
            if Length(f) >= 5 then
              MergeLine(map, vals, f[0] + #9 + f[1] + #9 + f[2], StrToQWordDef(f[3], 0), StrToQWordDef(f[4], 0));
          end;
        end;
        for j := 0 to pend.Count - 1 do
          if Copy(pend.Names[j], 1, 7) = m then
          begin
            v := pend.ValueFromIndex[j];
            c := Pos('|', v);
            MergeLine(map, vals, pend.Names[j], StrToQWordDef(Copy(v, 1, c - 1), 0), StrToQWordDef(Copy(v, c + 1, 30), 0));
          end;
        sl.Clear;
        for j := 0 to map.Count - 1 do
        begin
          n := PtrInt(map.Objects[j]);
          sl.Add(map[j] + #9 + IntToStr(vals[n].S) + #9 + IntToStr(vals[n].R));
        end;
        SaveListAtomic(sl, fn);   // ghi .tmp rồi đổi tên – mất điện giữa chừng không mất số liệu cả tháng
      finally
        map.Free;
        sl.Free;
      end;
    end;
    // giữ 13 tháng
    cut := FormatDateTime('yyyy-mm', IncMonth(Now, -13));  {noi18n}
    if FindFirst(IncludeTrailingPathDelimiter(UsageDir) + '*.tsv', faAnyFile, sr) = 0 then  {noi18n}
    begin
      repeat
        if ChangeFileExt(sr.Name, '') < cut then
          SysUtils.DeleteFile(IncludeTrailingPathDelimiter(UsageDir) + sr.Name);
      until FindNext(sr) <> 0;
      SysUtils.FindClose(sr);
    end;
  finally
    months.Free;
    pend.Free;
  end;
end;

function UsageLoad(const FromDay, ToDay: string): TUsageArray;
var
  sl: TStringList;
  sr: TSearchRec;
  i: Integer;
  f: TStringArray;
  m: string;
begin
  Result := nil;
  UsageFlush;
  if FindFirst(IncludeTrailingPathDelimiter(UsageDir) + '*.tsv', faAnyFile, sr) <> 0 then  {noi18n}
    Exit;
  sl := TStringList.Create;
  try
    repeat
      m := ChangeFileExt(sr.Name, '');
      if (m < Copy(FromDay, 1, 7)) or (m > Copy(ToDay, 1, 7)) then
        Continue;
      try
        sl.LoadFromFile(IncludeTrailingPathDelimiter(UsageDir) + sr.Name, TEncoding.UTF8);
      except
        Continue;
      end;
      for i := 0 to sl.Count - 1 do
      begin
        f := sl[i].Split([#9]);
        if (Length(f) < 5) or (f[0] < FromDay) or (f[0] > ToDay) then
          Continue;
        SetLength(Result, Length(Result) + 1);
        with Result[High(Result)] do
        begin
          Day := f[0];
          App := f[1];
          Net := f[2];
          Sent := StrToQWordDef(f[3], 0);
          Recv := StrToQWordDef(f[4], 0);
        end;
      end;
    until FindNext(sr) <> 0;
    SysUtils.FindClose(sr);
  finally
    sl.Free;
  end;
end;

function UsageByApp(const R: TUsageArray; const Net: string): TUsageArray;
var
  i, j: Integer;
  idx: TStringList;
  t: TUsageRow;
begin
  Result := nil;
  idx := TStringList.Create;
  try
    for i := 0 to High(R) do
    begin
      if (Net <> '') and (R[i].Net <> Net) then
        Continue;
      j := idx.IndexOf(LowerCase(R[i].App));
      if j < 0 then
      begin
        idx.Add(LowerCase(R[i].App));
        SetLength(Result, Length(Result) + 1);
        j := High(Result);
        Result[j] := Default(TUsageRow);
        Result[j].App := R[i].App;
        Result[j].Net := Net;
      end;
      Inc(Result[j].Sent, R[i].Sent);
      Inc(Result[j].Recv, R[i].Recv);
    end;
  finally
    idx.Free;
  end;
  for i := 1 to High(Result) do
  begin
    t := Result[i];
    j := i - 1;
    while (j >= 0) and (Result[j].Sent + Result[j].Recv < t.Sent + t.Recv) do
    begin
      Result[j + 1] := Result[j];
      Dec(j);
    end;
    Result[j + 1] := t;
  end;
end;

function UsageNets(const R: TUsageArray): TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  for i := 0 to High(R) do
    Result.Add(R[i].Net);
end;

function DemoUsage(Days: Integer): TUsageArray;
type
  TD = record
    App, Net: string;
    S, R: Double;   // MB / ngày
  end;
const
  D: array[0..8] of TD = (
    (App: 'chrome.exe'; Net: 'Wi-Fi'; S: 180; R: 4200),  {noi18n}
    (App: 'OneDrive.exe'; Net: 'Wi-Fi'; S: 2600; R: 150),  {noi18n}
    (App: 'Teams.exe'; Net: 'Wi-Fi'; S: 620; R: 880),  {noi18n}
    (App: 'svchost.exe'; Net: 'Ethernet'; S: 40; R: 1900),  {noi18n}
    (App: 'Zalo.exe'; Net: 'Wi-Fi'; S: 90; R: 540),  {noi18n}
    (App: 'msedge.exe'; Net: 'Ethernet'; S: 25; R: 310),  {noi18n}
    (App: 'steam.exe'; Net: 'Ethernet'; S: 5; R: 3100),  {noi18n}
    (App: 'MsMpEng.exe'; Net: 'Ethernet'; S: 8; R: 120),  {noi18n}
    (App: 'explorer.exe'; Net: 'Ethernet'; S: 60; R: 260));  {noi18n}
var
  d_, i: Integer;
  k: Double;
begin
  Result := nil;
  for d_ := Days - 1 downto 0 do
    for i := 0 to High(D) do
    begin
      k := 0.6 + 0.4 * Sin(d_ * 0.9 + i) + IfThen((i = 6) and (d_ mod 7 <> 2), -0.95, 0);
      if k <= 0.02 then
        Continue;
      SetLength(Result, Length(Result) + 1);
      with Result[High(Result)] do
      begin
        Day := FormatDateTime('yyyy-mm-dd', IncDay(Date, -d_));  {noi18n}
        App := D[i].App;
        Net := D[i].Net;
        Sent := Round(D[i].S * k * 1e6);
        Recv := Round(D[i].R * k * 1e6);
      end;
    end;
end;

{ ---------- cảnh báo ---------- }

function KnownFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'netapps-known.txt';  {noi18n}
end;

procedure NaAlertInit(var St: TNaAlertState);
begin
  St.Over := TStringList.Create;
  St.Fired := TStringList.Create;
  St.Known := TStringList.Create;
  St.Known.Sorted := True;
  St.Known.Duplicates := dupIgnore;
  St.Loaded := False;
end;

procedure NaAlertFree(var St: TNaAlertState);
begin
  FreeAndNil(St.Over);
  FreeAndNil(St.Fired);
  FreeAndNil(St.Known);
end;

function BuildNetAppAlerts(const Snap: TNaSnapshot; var St: TNaAlertState; Mbps, Minutes: Integer;
  NewApp: Boolean): TAlertArray;
var
  i, j, secs: Integer;
  key: string;
  learn, changed: Boolean;
begin
  Result := nil;
  if St.Over = nil then
    Exit;
  if not St.Loaded then
  begin
    St.Loaded := True;
    if FileExists(KnownFile) then
      St.Known.LoadFromFile(KnownFile);
  end;
  // lần đầu chưa có sổ: học im lặng, không báo
  learn := St.Known.Count = 0;
  changed := False;
  for i := 0 to High(Snap.Apps) do
  begin
    key := LowerCase(Snap.Apps[i].App);
    if (key = '') or (Snap.Apps[i].SendTotal + Snap.Apps[i].RecvTotal = 0) then
      Continue;
    if St.Known.IndexOf(key) < 0 then
    begin
      St.Known.Add(key);
      changed := True;
      if NewApp and not learn and (Pos('(', key) <> 1) and not StartsStr('pid ', key) then  {noi18n}
        AddAlert(Result, akNetApp, 0, 'new:' + key, '', Format(_('Ứng dụng lần đầu ra mạng: %s'), [Snap.Apps[i].App]),  {noi18n}
          Trim(Snap.Apps[i].Path + ' ' + Snap.Apps[i].TopRemote));
    end;
    if Mbps > 0 then
    begin
      j := St.Over.IndexOf(key);
      if Snap.Apps[i].SendBps + Snap.Apps[i].RecvBps >= Mbps * 1e6 then
      begin
        if j < 0 then
          j := St.Over.AddObject(key, TObject(PtrInt(0)));
        secs := PtrInt(St.Over.Objects[j]) + 1;
        St.Over.Objects[j] := TObject(PtrInt(secs));
        if (secs >= Max(1, Minutes) * 60) and (St.Fired.IndexOf(key) < 0) then
        begin
          St.Fired.Add(key);
          AddAlert(Result, akNetApp, 1, 'bw:' + key, '',  {noi18n}
            Format(_('%s dùng mạng nhiều: %s liên tục %d phút'), [Snap.Apps[i].App,
              BpsText(Snap.Apps[i].SendBps + Snap.Apps[i].RecvBps), Max(1, Minutes)]),
            Trim(Format(_('Gửi %s · nhận %s'), [BpsText(Snap.Apps[i].SendBps), BpsText(Snap.Apps[i].RecvBps)]) + '. ' +
              NetAppHint(Snap.Apps[i].App)));
        end;
      end
      else if j >= 0 then
      begin
        St.Over.Delete(j);
        j := St.Fired.IndexOf(key);
        if j >= 0 then
          St.Fired.Delete(j);
      end;
    end;
  end;
  if changed then
    try
      ForceDirectories(DataDir);
      SaveListAtomic(St.Known, KnownFile);
    except
    end;
end;

{ ---------- văn bản / JSON ---------- }

{ căn cột theo số ký tự (UTF-8) }
function PadU(const S: string; W: Integer): string;
var
  n: Integer;
begin
  n := Length(UTF8Decode(S));
  if n >= W then
    Result := S + ' '
  else
    Result := S + StringOfChar(' ', W - n);
end;

function PadL(const S: string; W: Integer): string;
var
  n: Integer;
begin
  n := Length(UTF8Decode(S));
  if n >= W then
    Result := ' ' + S
  else
    Result := StringOfChar(' ', W - n) + S;
end;

function SnapshotText(const Snap: TNaSnapshot; Top: Integer): string;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    if Snap.Err <> '' then
    begin
      sl.Add(Snap.Err);
      if Snap.NeedAdmin then
        sl.Add(_('Chạy lại tNetKit bằng quyền quản trị (nút Chạy quyền quản trị, hoặc cửa sổ lệnh Run as administrator).'));
      Exit(sl.Text);
    end;
    sl.Add(Format(_('Hoạt động mạng – %d giây đo bằng %s'), [Snap.Seconds, MethodName(Snap.Method)]));
    if Snap.Partial then
      sl.Add(_('Chỉ thấy tiến trình của người dùng hiện tại – chạy bằng root (sudo) để thấy mọi tiến trình; UDP không đo được.'));
    sl.Add(Format(_('Cả máy: gửi %s · nhận %s'), [BpsText(Snap.SendBps), BpsText(Snap.RecvBps)]));
    sl.Add('');
    sl.Add(PadU(_('Ứng dụng'), 28) + PadL(_('Gửi'), 12) + PadL(_('Nhận'), 12) + PadL(_('Đã gửi'), 12) +
      PadL(_('Đã nhận'), 12) + PadL(_('Kết nối'), 9) + '  ' + _('Nơi nhiều nhất'));
    for i := 0 to Min(High(Snap.Apps), Max(1, Top) - 1) do
      with Snap.Apps[i] do
        sl.Add(PadU(Copy(App, 1, 27), 28) + PadL(BpsText(SendBps), 12) + PadL(BpsText(RecvBps), 12) +
          PadL(HumanBytes(SendTotal), 12) + PadL(HumanBytes(RecvTotal), 12) + PadL(IntToStr(Conns), 9) + '  ' + TopRemote);
    if Length(Snap.Apps) = 0 then
      sl.Add(_('(chưa thấy ứng dụng nào trao đổi dữ liệu)'));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function SnapshotJson(const Snap: TNaSnapshot; Top: Integer): TJSONObject;
var
  arr: TJSONArray;
  o: TJSONObject;
  i: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('method', MethodName(Snap.Method));
  Result.Add('seconds', Snap.Seconds);
  if Snap.Err <> '' then
  begin
    Result.Add('error', Snap.Err);
    Result.Add('needAdmin', Snap.NeedAdmin);
  end;
  Result.Add('partial', Snap.Partial);
  Result.Add('sendBps', Round(Snap.SendBps));
  Result.Add('recvBps', Round(Snap.RecvBps));
  arr := TJSONArray.Create;
  for i := 0 to Min(High(Snap.Apps), Max(1, Top) - 1) do
  begin
    o := TJSONObject.Create;
    with Snap.Apps[i] do
    begin
      o.Add('app', App);
      if Trim(Path) <> '' then
        o.Add('path', Trim(Path));
      o.Add('sendBps', Round(SendBps));
      o.Add('recvBps', Round(RecvBps));
      o.Add('sentBytes', SendTotal);
      o.Add('recvBytes', RecvTotal);
      o.Add('connections', Conns);
      if TopRemote <> '' then
        o.Add('topRemote', TopRemote);
      if NetAppHint(App) <> '' then
        o.Add('hint', NetAppHint(App));
    end;
    arr.Add(o);
  end;
  Result.Add('apps', arr);
end;

function ListenText(const L: TListenArray): string;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(PadU('', 5) + PadU(_('Địa chỉ nghe'), 28) + PadU(_('Phạm vi'), 18) + PadU(_('Tiến trình'), 26) +
      PadU(_('Tường lửa'), 20) + _('Dịch vụ'));
    for i := 0 to High(L) do
      with L[i] do
        sl.Add(PadU(Proto, 5) + PadU(AddrPort(Addr, Port, V6), 28) + PadU(ScopeText(Scope, Addr), 18) +
          PadU(Copy(Trim(Process + ' (' + IntToStr(Pid) + ')'), 1, 25), 26) + PadU(FwText(Fw), 20) +
          Service + IfThen((Risk > 0) and (Scope <> lsLocal), ' ⚠', ''));
    sl.Add(Format(_('%d cổng đang nghe'), [Length(L)]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function ListenJson(const L: TListenArray): TJSONArray;
var
  i: Integer;
  o: TJSONObject;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(L) do
  begin
    o := TJSONObject.Create;
    o.Add('proto', L[i].Proto);
    o.Add('address', L[i].Addr);
    o.Add('port', L[i].Port);
    o.Add('scope', ScopeText(L[i].Scope, L[i].Addr));
    o.Add('pid', L[i].Pid);
    o.Add('process', L[i].Process);
    if L[i].Path <> '' then
      o.Add('path', L[i].Path);
    if L[i].Service <> '' then
      o.Add('service', L[i].Service);
    o.Add('risk', L[i].Risk);
    o.Add('firewall', FwText(L[i].Fw));
    if L[i].FwRule <> '' then
      o.Add('firewallRule', L[i].FwRule);
    Result.Add(o);
  end;
end;

function UsageText(const R: TUsageArray; const Title: string): string;
var
  sl: TStringList;
  i: Integer;
  st, rt: QWord;
begin
  sl := TStringList.Create;
  try
    sl.Add(Title);
    sl.Add(PadU(_('Ứng dụng'), 28) + PadU(_('Mạng'), 24) + PadL(_('Đã gửi'), 12) + PadL(_('Đã nhận'), 12) + PadL(_('Tổng'), 12));
    st := 0;
    rt := 0;
    for i := 0 to High(R) do
    begin
      sl.Add(PadU(IfThen(R[i].Day <> '', R[i].Day + ' ', '') + Copy(R[i].App, 1, 27), 28) +
        PadU(Copy(IfThen(R[i].Net = '', _('mọi mạng'), R[i].Net), 1, 23), 24) + PadL(HumanBytes(R[i].Sent), 12) +
        PadL(HumanBytes(R[i].Recv), 12) + PadL(HumanBytes(R[i].Sent + R[i].Recv), 12));
      Inc(st, R[i].Sent);
      Inc(rt, R[i].Recv);
    end;
    sl.Add(Format(_('Tổng: gửi %s · nhận %s'), [HumanBytes(st), HumanBytes(rt)]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function UsageJson(const R: TUsageArray): TJSONArray;
var
  i: Integer;
  o: TJSONObject;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(R) do
  begin
    o := TJSONObject.Create;
    if R[i].Day <> '' then
      o.Add('day', R[i].Day);
    o.Add('app', R[i].App);
    if R[i].Net <> '' then
      o.Add('network', R[i].Net);
    o.Add('sentBytes', R[i].Sent);
    o.Add('recvBytes', R[i].Recv);
    Result.Add(o);
  end;
end;

initialization
  GUsageLock := SyncObjs.TCriticalSection.Create;
  GUsagePend := TStringList.Create;

finalization
  UsageFlush;
  GUsagePend.Free;
  GUsageLock.Free;

end.
