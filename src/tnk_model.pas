{ tNetKit – dữ liệu của app (portable – tnk_sys.DataDir): cài đặt, kho thiết bị (tên / ghi chú / nhóm người dùng đặt,
  lần đầu / lần cuối thấy), lịch sử quét + so sánh hai lần quét, xuất CSV / JSON / HTML, nhật ký kiểm toán,
  phạm vi được phép quét. Không phụ thuộc LCL.
  Tệp: settings.json · inventory.json · history/scan-YYYYMMDD-HHNNSS.json · audit.log }
unit tnk_model;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_net, tnk_scan;

const
  SCAN_UPDATE = 0;   // chế độ quét cập nhật (mặc định): giữ thiết bị đã biết, không trả lời → Offline
  SCAN_FRESH = 1;    // quét mới hoàn toàn: xoá kết quả cũ, chỉ thiết bị trả lời lần này

type
  TSettings = class
  public
    Lang: string;
    Zoom: Integer;
    ShowPromo: Boolean;
    AutoUpdate: Boolean;       // tự kiểm tra bản mới khi mở app (cách lần trước ≥ 6 giờ)
    AutoInstall: Boolean;      // có bản mới: tự tải ở nền, cài khi rảnh (đếm ngược 10 giây rồi mở lại)
    LastUpdCheck: Double;      // TDateTime lần kiểm tra được gần nhất
    UpdLatest, UpdPub: string; // bản mới nhất đã biết + ngày phát hành (nút phiên bản tô màu ngay khi mở app, chưa cần mạng)
    ReportOrg, ReportAuthor: string;  // báo cáo: đơn vị · người lập
    ReportParts: Integer;      // báo cáo: phần được chọn (RP_* – tnk_report), 0 = mặc định
    ReportClean: Boolean;      // báo cáo sạch (Pro) – nhớ lựa chọn ở hộp Xuất báo cáo
    { chế độ quét (SCAN_UPDATE / SCAN_FRESH): cập nhật = giữ thiết bị đã biết trong dải, không trả lời thì hiện Offline;
      quét mới = xoá kết quả cũ, chỉ hiện thiết bị trả lời lần này }
    ScanMode: Integer;
    SkipVersion: string;
    Proxy: string;
    Threads, TimeoutMs: Integer;
    PortSpec: string;          // '' · quick · common · all · danh sách
    Resolve, NetBios, Banners: Boolean;
    TraceRoutes: Boolean;      // dò đường tới Internet & mạng ở xa khi quét (vẽ sơ đồ đúng router / VPN)
    LastTarget: string;
    RecentTargets: TStringList;
    { phạm vi được phép quét: trống = chỉ dải nội bộ (RFC 1918…); AllowPublic = cho quét cả IP công cộng (đã được phép) }
    AllowPublic: Boolean;
    ExtraScope: string;        // dải công cộng được phép thêm, VD "203.0.113.0/28"
    SaveHistory: Boolean;
    HistoryDays: Integer;      // giữ lịch sử quét N ngày (0 = giữ mãi) – dọn khi lưu lần quét mới, luôn giữ HIST_KEEP_MIN lần gần nhất
    { cảnh báo (tnk_watch): bật chung, từng loại }
    AlertOn, AlertNew, AlertArp, AlertPorts, AlertGone: Boolean;
    { hoạt động mạng (tnk_netact): ghi mức dùng dữ liệu theo ứng dụng (PRO), cảnh báo ứng dụng dùng quá NetAlertMbps
      liên tục NetAlertMin phút (0 = tắt), ứng dụng lần đầu ra mạng }
    NetRecord: Boolean;
    NetAlertMbps, NetAlertMin: Integer;
    NetAlertNew: Boolean;
    { kênh gửi: Telegram (bot), email (SMTP qua curl), webhook (POST JSON) – mật khẩu / mã lưu dạng Protect }
    TgToken, TgChat: string;
    SmtpHost, SmtpUser, SmtpPass, SmtpFrom, SmtpTo: string;
    SmtpPort, SmtpSec: Integer;   // SmtpSec: 0 không mã hóa · 1 STARTTLS · 2 SSL/TLS
    Webhook: string;
    { lịch quét trong app: dải, mỗi N phút }
    SchedOn: Boolean;
    SchedTarget: string;
    SchedEvery: Integer;
    TrayClose: Boolean;           // bấm đóng = ẩn xuống khay (để lịch quét / giám sát chạy tiếp)
    GatewayMacs: TStringList;     // ip=mac router đã thấy – phát hiện đổi MAC / giả mạo ARP
    { nhận diện sâu khi quét: mDNS / SSDP (UPnP); SNMP v2c chỉ khi người dùng nhập community }
    DeepIdentify: Boolean;
    SnmpCommunity: string;
    { trợ lý AI qua MCP: cho phép công cụ quét (vẫn theo phạm vi được phép) }
    McpScan: Boolean;
    { bảng điều khiển web (--serve): cổng, mã truy cập }
    ServePort: Integer;
    ServeToken: string;
    { nhận nhật ký thiết bị (tnk_logrecv): syslog UDP / TCP, SNMP trap; nguồn được phép (trống = mọi IP nội bộ);
      community v2c & người dùng SNMPv3 lưu dạng Protect; giữ N ngày / tối đa M MB; cảnh báo theo quy tắc }
    LogOn, LogSyslogOn, LogTcpOn, LogTrapOn: Boolean;
    LogSyslogPort, LogTrapPort: Integer;
    LogBind, LogAllow: string;
    LogCommunities, LogV3Users: string;
    LogKeepDays, LogMaxMB: Integer;
    LogAlertOn: Boolean;
    LogAlertLevel: Integer;       // 1 = cảnh báo từ mức Chú ý · 2 = chỉ Nghiêm trọng
    LogDedupMin: Integer;         // cùng một sự kiện từ cùng thiết bị: chỉ cảnh báo lại sau N phút
    LogWatch, LogMute: string;    // từ khoá / regex thêm (mỗi dòng một mục): cảnh báo · bỏ qua
    { máy nhận kiểm kê máy trạm (agent gửi về qua HTTP, gói mã hoá AES + HMAC bằng mã đăng ký InvToken – lưu dạng Protect) }
    InvOn: Boolean;
    InvPort: Integer;
    InvBind, InvAllow, InvToken: string;
    InvAlertOn, InvAlertSoftware: Boolean;
    InvDiskPct, InvPatchDays, InvOfflineHours: Integer;
    InvSiteName: string;                // tên chi nhánh của máy nhận này (khi chuyển tiếp lên máy chủ trung tâm)
    InvUpstream, InvUpstreamToken: string;   // máy chủ trung tâm (chi nhánh chuyển tiếp lên) – mã lưu dạng Protect
    TfaPath: string;                    // tFolderAudit.exe người dùng tự chọn (khi FindTfa không tìm thấy)
    constructor Create;
    destructor Destroy; override;
    procedure Remember(const Target: string);
  end;

  { thiết bị đã biết – khóa = MAC (cùng mạng LAN) hoặc "ip:<địa chỉ>" khi không có MAC }
  TKnown = class
  public
    Key: string;
    Mac, LastIp, LastName, LastVendor: string;
    Name, Note, Group: string;  // người dùng tự đặt – dữ liệu cá nhân (tô xanh lá)
    Approved: Boolean;          // đã duyệt (không phải "thiết bị lạ")
    Fav: Boolean;               // Yêu thích – trang Quét mạng › Yêu thích (dữ liệu cá nhân)
    FirstSeen, LastSeen: TDateTime;
    Kind: Integer;
  end;

  TDiffKind = (dfNew, dfGone, dfIpChanged, dfPortsChanged);
  TDiffItem = record
    Kind: TDiffKind;
    Key, Ip, OldIp, Name, Detail: string;
  end;
  TDiffArray = array of TDiffItem;

  THistEntry = record
    FileName: string;
    When: TDateTime;
    Target: string;
    Alive: Integer;
  end;
  THistArray = array of THistEntry;

  TStore = class
  private
    FLock: TRTLCriticalSection;
    FKnown: TStringList;         // Key → TKnown
    function SettingsFile: string;
    function InventoryFile: string;
  public
    Settings: TSettings;
    constructor Create;
    destructor Destroy; override;
    procedure Lock;
    procedure Unlock;
    procedure Load;
    procedure Save;
    procedure SaveInventory;
    function HistoryDir: string;
    { kho thiết bị }
    function KnownCount: Integer;
    function KnownAt(I: Integer): TKnown;
    function FindKnown(const Key: string): TKnown;
    { ghi nhận kết quả quét vào kho: thiết bị mới → thêm; đã có → cập nhật lần cuối thấy. Trả về số thiết bị mới. }
    function MergeScan(const Devs: TDeviceArray; When: TDateTime): Integer;
    { thiết bị Offline: có trong kho, IP gần nhất thuộc dải Targets nhưng không có trong Online (so theo khoá MAC / ip:) –
      Alive = False, RttMs = -1, tên / nhà sản xuất / loại lấy từ kho. Người gọi giải phóng. }
    function OfflineKnown(const Targets: string; const Online: TDeviceArray): TDeviceArray;
    procedure SetUserInfo(const Key, AName, ANote, AGroup: string; AApproved: Boolean);
    { đánh dấu / bỏ Yêu thích (thiết bị chưa có trong kho thì thêm với IP / MAC / nhà sản xuất của lần quét) }
    procedure SetFav(const Key, Ip, Mac, Vendor, Host: string; AFav: Boolean);
    procedure DeleteKnown(const Key: string);
  end;

{ khóa thiết bị trong kho }
function DevKey(D: TDevice): string;
{ MAC (AA:BB:…) hoặc tiền tố (AA:BB:CC) có trong lần quét Devs / kho thiết bị không – dòng mô tả, '' nếu không thấy }
function MacSeenText(const Mac: string; const Devs: TDeviceArray): string;
{ tên người dùng tự đặt cho thiết bị (kho thiết bị) – '' nếu chưa đặt }
function UserName(D: TDevice): string;
{ trạng thái duyệt cho bảng tóm tắt: chưa (chưa có trong kho) · đã duyệt · chưa duyệt }
function ApprText(K: TKnown): string;
{ phạm vi: dải ngoài vùng nội bộ (mà chưa cho phép) – '' nếu hợp lệ; trả về IP đầu tiên bị chặn }
function CheckScope(const Targets: string; const S: TSettings; out Blocked: string): Boolean;
procedure AuditLog(const Action, Detail: string);
function AuditFile: string;

{ lịch sử quét }
function SaveScan(const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Routes: TScanRoutes = nil): string;
function LoadScan(const FileName: string; out Target: string; out When: TDateTime): TDeviceArray;
{ đường đi đã dò lúc quét (khoá "routes"); nil với lần quét cũ / không dò }
function LoadScanRoutes(const FileName: string): TScanRoutes;
function RoutesToJson(const Routes: TScanRoutes): TJSONArray;
function JsonToRoutes(A: TJSONArray): TScanRoutes;
const
  HIST_KEEP_MIN = 20;   // dọn lịch sử theo ngày vẫn giữ ít nhất số lần quét gần nhất này
{ xoá lần quét cũ hơn Days ngày (0 = giữ mãi) – gọi sau mỗi SaveScan }
procedure PruneHistory(Days: Integer);
function ListHistory: THistArray;
{ so sánh hai lần quét (Old có thể rỗng) }
function DiffScans(const OldDevs, NewDevs: TDeviceArray): TDiffArray;
function DiffKindName(K: TDiffKind): string;

{ xuất }
procedure ExportCsv(const FileName: string; const Devs: TDeviceArray);
function CsvText(const Devs: TDeviceArray): string;
function JsonText(const Target: string; When: TDateTime; const Devs: TDeviceArray): string;
procedure ExportJson(const FileName, Target: string; When: TDateTime; const Devs: TDeviceArray);
function DevicesToJson(const Devs: TDeviceArray): TJSONArray;
{ kho thiết bị ↔ CSV (Excel): key, mac, ip, tên máy, nhà sản xuất, tên, nhóm, ghi chú, đã duyệt, lần đầu, lần cuối }
procedure ExportInventoryCsv(const FileName: string);
{ nhập CSV (cùng cột; tối thiểu cột mac hoặc ip) – cập nhật tên / nhóm / ghi chú / duyệt, thêm thiết bị chưa có }
function ImportInventoryCsv(const FileName: string; out Added, Updated: Integer; out Err: string): Boolean;
function ReadText(const FN: string): string;
procedure WriteText(const FN, S: string);

var
  nNote, nGroup: string;
  nAppr: Boolean;
  Store: TStore;

implementation

uses
  jsonparser, DateUtils, StrUtils, Math, tnk_sys, tnk_brand, tnk_i18n, tnk_ports;

const
  ISO = 'yyyy"-"mm"-"dd"T"hh":"nn":"ss';

function DtToStr(D: TDateTime): string;
begin
  if D = 0 then
    Result := ''
  else
    Result := FormatDateTime(ISO, D);
end;

function StrToDt(const S: string): TDateTime;
begin
  Result := 0;
  if S <> '' then
    { chuỗi lưu là giờ máy, không có múi giờ: ReturnUTC = True để FPC KHÔNG đổi sang giờ địa phương lần nữa
      (False sẽ cộng thêm độ lệch múi giờ – +7 giờ ở Việt Nam – mỗi lần đọc) }
    TryISO8601ToDate(S, Result, True);
end;

function ReadText(const FN: string): string;
var
  fs: TFileStream;
begin
  Result := '';
  if not FileExists(FN) then
    Exit;
  fs := TFileStream.Create(FN, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, fs.Size);
    if fs.Size > 0 then
      fs.ReadBuffer(Result[1], fs.Size);
  finally
    fs.Free;
  end;
end;

procedure WriteText(const FN, S: string);
var
  fs: TFileStream;
  tmp: string;
begin
  ForceDirectories(ExtractFileDir(FN));
  tmp := FN + '.tmp';
  fs := TFileStream.Create(tmp, fmCreate);
  try
    if S <> '' then
      fs.WriteBuffer(S[1], Length(S));
  finally
    fs.Free;
  end;
  if FileExists(FN) then
    DeleteFile(FN);
  RenameFile(tmp, FN);
end;

function ParseJson(const S: string): TJSONData;
begin
  Result := nil;
  if Trim(S) = '' then
    Exit;
  try
    Result := GetJSON(S);
  except
    Result := nil;
  end;
end;

{ ---------- TSettings ---------- }

constructor TSettings.Create;
begin
  Lang := 'auto';
  Zoom := 110;
  ShowPromo := True;
  AutoUpdate := True;
  AutoInstall := True;
  Threads := 64;
  TimeoutMs := 700;
  PortSpec := 'quick';
  Resolve := True;
  NetBios := True;
  Banners := False;
  TraceRoutes := True;
  SaveHistory := True;
  HistoryDays := 365;
  RecentTargets := TStringList.Create;
  AlertOn := True;
  AlertNew := True;
  AlertArp := True;
  AlertPorts := False;
  AlertGone := False;
  NetRecord := True;
  NetAlertMbps := 0;
  NetAlertMin := 5;
  NetAlertNew := False;
  SmtpPort := 587;
  SmtpSec := 1;
  SchedEvery := 60;
  GatewayMacs := TStringList.Create;
  DeepIdentify := True;
  McpScan := True;
  ServePort := 8765;
  LogSyslogOn := True;
  LogTcpOn := True;
  LogTrapOn := True;
  { cổng chuẩn 514 / 162: Windows mở được không cần quyền quản trị; Linux / macOS cổng < 1024 cần root → cổng thay thế }
  {$IFDEF WINDOWS}
  LogSyslogPort := 514;
  LogTrapPort := 162;
  {$ELSE}
  LogSyslogPort := 1514;
  LogTrapPort := 1162;
  {$ENDIF}
  LogBind := '0.0.0.0';
  LogKeepDays := 30;
  LogMaxMB := 200;
  LogAlertOn := True;
  LogAlertLevel := 1;
  LogDedupMin := 10;
  InvPort := 8770;
  InvBind := '0.0.0.0';
  InvAlertOn := True;
  InvDiskPct := 10;
  InvPatchDays := 45;
  InvOfflineHours := 72;
end;

destructor TSettings.Destroy;
begin
  RecentTargets.Free;
  GatewayMacs.Free;
  inherited Destroy;
end;

procedure TSettings.Remember(const Target: string);
var
  i: Integer;
begin
  LastTarget := Target;
  i := RecentTargets.IndexOf(Target);
  if i >= 0 then
    RecentTargets.Delete(i);
  RecentTargets.Insert(0, Target);
  while RecentTargets.Count > 12 do
    RecentTargets.Delete(RecentTargets.Count - 1);
end;

{ ---------- TStore ---------- }

constructor TStore.Create;
begin
  InitCriticalSection(FLock);
  Settings := TSettings.Create;
  FKnown := TStringList.Create;
  FKnown.Sorted := True;
  FKnown.Duplicates := dupIgnore;
  FKnown.OwnsObjects := True;
end;

destructor TStore.Destroy;
begin
  FKnown.Free;
  Settings.Free;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TStore.Lock;
begin
  EnterCriticalSection(FLock);
end;

procedure TStore.Unlock;
begin
  LeaveCriticalSection(FLock);
end;

function TStore.SettingsFile: string;
begin
  Result := DataDir + 'settings.json';
end;

function TStore.InventoryFile: string;
begin
  Result := DataDir + 'inventory.json';
end;

function TStore.HistoryDir: string;
begin
  Result := DataDir + 'history' + PathDelim;
end;

procedure TStore.Load;
var
  j: TJSONData;
  o: TJSONObject;
  a: TJSONArray;
  i: Integer;
  k: TKnown;
  e: TJSONObject;
begin
  j := ParseJson(ReadText(SettingsFile));
  if j is TJSONObject then
  begin
    o := TJSONObject(j);
    with Settings do
    begin
      Lang := o.Get('lang', Lang);
      Zoom := o.Get('zoom', Zoom);
      ShowPromo := o.Get('showPromo', ShowPromo);
      AutoUpdate := o.Get('autoUpdate', AutoUpdate);
      AutoInstall := o.Get('autoInstall', AutoInstall);
      LastUpdCheck := o.Get('lastUpdCheck', Double(LastUpdCheck));
      UpdLatest := o.Get('updLatest', UpdLatest);
      UpdPub := o.Get('updPub', UpdPub);
      ReportOrg := o.Get('reportOrg', ReportOrg);
      ReportAuthor := o.Get('reportAuthor', ReportAuthor);
      ReportParts := o.Get('reportParts', ReportParts);
      ReportClean := o.Get('reportClean', ReportClean);
      ScanMode := o.Get('scanMode', ScanMode);
      SkipVersion := o.Get('skipVersion', SkipVersion);
      Proxy := o.Get('proxy', Proxy);
      Threads := o.Get('threads', Threads);
      TimeoutMs := o.Get('timeoutMs', TimeoutMs);
      PortSpec := o.Get('ports', PortSpec);
      Resolve := o.Get('resolve', Resolve);
      NetBios := o.Get('netbios', NetBios);
      TraceRoutes := o.Get('traceRoutes', TraceRoutes);
      Banners := o.Get('banners', Banners);
      LastTarget := o.Get('lastTarget', LastTarget);
      AllowPublic := o.Get('allowPublic', AllowPublic);
      ExtraScope := o.Get('extraScope', ExtraScope);
      SaveHistory := o.Get('saveHistory', SaveHistory);
      HistoryDays := o.Get('historyDays', 0);   // cài đặt cũ (trước bản này) chưa có khoá → giữ mãi như trước; cài mới mặc định 365
      AlertOn := o.Get('alertOn', AlertOn);
      AlertNew := o.Get('alertNew', AlertNew);
      AlertArp := o.Get('alertArp', AlertArp);
      AlertPorts := o.Get('alertPorts', AlertPorts);
      AlertGone := o.Get('alertGone', AlertGone);
      NetRecord := o.Get('netRecord', NetRecord);
      NetAlertMbps := o.Get('netAlertMbps', NetAlertMbps);
      NetAlertMin := o.Get('netAlertMin', NetAlertMin);
      NetAlertNew := o.Get('netAlertNew', NetAlertNew);
      TgToken := o.Get('tgToken', TgToken);
      TgChat := o.Get('tgChat', TgChat);
      SmtpHost := o.Get('smtpHost', SmtpHost);
      SmtpPort := o.Get('smtpPort', SmtpPort);
      SmtpSec := o.Get('smtpSec', SmtpSec);
      SmtpUser := o.Get('smtpUser', SmtpUser);
      SmtpPass := o.Get('smtpPass', SmtpPass);
      SmtpFrom := o.Get('smtpFrom', SmtpFrom);
      SmtpTo := o.Get('smtpTo', SmtpTo);
      Webhook := o.Get('webhook', Webhook);
      SchedOn := o.Get('schedOn', SchedOn);
      SchedTarget := o.Get('schedTarget', SchedTarget);
      SchedEvery := Max(5, o.Get('schedEvery', SchedEvery));
      TrayClose := o.Get('trayClose', TrayClose);
      DeepIdentify := o.Get('deepIdentify', DeepIdentify);
      SnmpCommunity := o.Get('snmpCommunity', SnmpCommunity);
      McpScan := o.Get('mcpScan', McpScan);
      ServePort := o.Get('servePort', ServePort);
      ServeToken := o.Get('serveToken', ServeToken);
      LogOn := o.Get('logOn', LogOn);
      LogSyslogOn := o.Get('logSyslogOn', LogSyslogOn);
      LogTcpOn := o.Get('logTcpOn', LogTcpOn);
      LogTrapOn := o.Get('logTrapOn', LogTrapOn);
      LogSyslogPort := o.Get('logSyslogPort', LogSyslogPort);
      LogTrapPort := o.Get('logTrapPort', LogTrapPort);
      LogBind := o.Get('logBind', LogBind);
      LogAllow := o.Get('logAllow', LogAllow);
      LogCommunities := o.Get('logCommunities', LogCommunities);
      LogV3Users := o.Get('logV3Users', LogV3Users);
      LogKeepDays := Max(1, o.Get('logKeepDays', LogKeepDays));
      LogMaxMB := Max(10, o.Get('logMaxMB', LogMaxMB));
      LogAlertOn := o.Get('logAlertOn', LogAlertOn);
      LogAlertLevel := EnsureRange(o.Get('logAlertLevel', LogAlertLevel), 0, 2);
      LogDedupMin := EnsureRange(o.Get('logDedupMin', LogDedupMin), 0, 1440);
      LogWatch := o.Get('logWatch', LogWatch);
      LogMute := o.Get('logMute', LogMute);
      InvOn := o.Get('invOn', InvOn);
      InvPort := EnsureRange(o.Get('invPort', InvPort), 1, 65535);
      InvBind := o.Get('invBind', InvBind);
      InvAllow := o.Get('invAllow', InvAllow);
      InvToken := o.Get('invToken', InvToken);
      InvAlertOn := o.Get('invAlertOn', InvAlertOn);
      InvAlertSoftware := o.Get('invAlertSoftware', InvAlertSoftware);
      InvDiskPct := EnsureRange(o.Get('invDiskPct', InvDiskPct), 0, 50);
      InvPatchDays := EnsureRange(o.Get('invPatchDays', InvPatchDays), 0, 365);
      InvOfflineHours := EnsureRange(o.Get('invOfflineHours', InvOfflineHours), 0, 24 * 60);
      InvSiteName := o.Get('invSiteName', InvSiteName);
      TfaPath := o.Get('tfaPath', TfaPath);
      InvUpstream := o.Get('invUpstream', InvUpstream);
      InvUpstreamToken := o.Get('invUpstreamToken', InvUpstreamToken);
      GatewayMacs.CommaText := o.Get('gatewayMacs', '');
      a := o.Find('recent') as TJSONArray;
      if a <> nil then
        for i := 0 to a.Count - 1 do
          RecentTargets.Add(a.Strings[i]);
    end;
  end;
  j.Free;

  FKnown.Clear;
  j := ParseJson(ReadText(InventoryFile));
  if (j is TJSONObject) and (TJSONObject(j).Find('devices') is TJSONArray) then
  begin
    a := TJSONArray(TJSONObject(j).Find('devices'));
    for i := 0 to a.Count - 1 do
      if a[i] is TJSONObject then
      begin
        e := TJSONObject(a[i]);
        k := TKnown.Create;
        k.Key := e.Get('key', '');
        k.Mac := e.Get('mac', '');
        k.LastIp := e.Get('ip', '');
        k.LastName := e.Get('host', '');
        k.LastVendor := e.Get('vendor', '');
        k.Name := e.Get('name', '');
        k.Note := e.Get('note', '');
        k.Group := e.Get('group', '');
        k.Approved := e.Get('approved', False);
        k.Fav := e.Get('fav', False);
        k.Kind := e.Get('kind', 0);
        k.FirstSeen := StrToDt(e.Get('first', ''));
        k.LastSeen := StrToDt(e.Get('last', ''));
        if k.Key <> '' then
          FKnown.AddObject(k.Key, k)
        else
          k.Free;
      end;
  end;
  j.Free;
end;

procedure TStore.Save;
var
  o: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    Lock;
    try
      with Settings do
      begin
        o.Add('lang', Lang);
        o.Add('zoom', Zoom);
        o.Add('showPromo', ShowPromo);
        o.Add('autoUpdate', AutoUpdate);
        o.Add('autoInstall', AutoInstall);
        o.Add('lastUpdCheck', LastUpdCheck);
        o.Add('updLatest', UpdLatest);
        o.Add('updPub', UpdPub);
        o.Add('reportOrg', ReportOrg);
        o.Add('reportAuthor', ReportAuthor);
        o.Add('reportParts', ReportParts);
        o.Add('reportClean', ReportClean);
        o.Add('scanMode', ScanMode);
        o.Add('skipVersion', SkipVersion);
        o.Add('proxy', Proxy);
        o.Add('threads', Threads);
        o.Add('timeoutMs', TimeoutMs);
        o.Add('ports', PortSpec);
        o.Add('resolve', Resolve);
        o.Add('netbios', NetBios);
        o.Add('traceRoutes', TraceRoutes);
        o.Add('banners', Banners);
        o.Add('lastTarget', LastTarget);
        o.Add('allowPublic', AllowPublic);
        o.Add('extraScope', ExtraScope);
        o.Add('saveHistory', SaveHistory);
        o.Add('historyDays', HistoryDays);
        o.Add('alertOn', AlertOn);
        o.Add('alertNew', AlertNew);
        o.Add('alertArp', AlertArp);
        o.Add('alertPorts', AlertPorts);
        o.Add('alertGone', AlertGone);
        o.Add('netRecord', NetRecord);
        o.Add('netAlertMbps', NetAlertMbps);
        o.Add('netAlertMin', NetAlertMin);
        o.Add('netAlertNew', NetAlertNew);
        o.Add('tgToken', TgToken);
        o.Add('tgChat', TgChat);
        o.Add('smtpHost', SmtpHost);
        o.Add('smtpPort', SmtpPort);
        o.Add('smtpSec', SmtpSec);
        o.Add('smtpUser', SmtpUser);
        o.Add('smtpPass', SmtpPass);
        o.Add('smtpFrom', SmtpFrom);
        o.Add('smtpTo', SmtpTo);
        o.Add('webhook', Webhook);
        o.Add('schedOn', SchedOn);
        o.Add('schedTarget', SchedTarget);
        o.Add('schedEvery', SchedEvery);
        o.Add('trayClose', TrayClose);
        o.Add('deepIdentify', DeepIdentify);
        o.Add('snmpCommunity', SnmpCommunity);
        o.Add('mcpScan', McpScan);
        o.Add('servePort', ServePort);
        o.Add('serveToken', ServeToken);
        o.Add('logOn', LogOn);
        o.Add('logSyslogOn', LogSyslogOn);
        o.Add('logTcpOn', LogTcpOn);
        o.Add('logTrapOn', LogTrapOn);
        o.Add('logSyslogPort', LogSyslogPort);
        o.Add('logTrapPort', LogTrapPort);
        o.Add('logBind', LogBind);
        o.Add('logAllow', LogAllow);
        o.Add('logCommunities', LogCommunities);
        o.Add('logV3Users', LogV3Users);
        o.Add('logKeepDays', LogKeepDays);
        o.Add('logMaxMB', LogMaxMB);
        o.Add('logAlertOn', LogAlertOn);
        o.Add('logAlertLevel', LogAlertLevel);
        o.Add('logDedupMin', LogDedupMin);
        o.Add('logWatch', LogWatch);
        o.Add('logMute', LogMute);
        o.Add('invOn', InvOn);
        o.Add('invPort', InvPort);
        o.Add('invBind', InvBind);
        o.Add('invAllow', InvAllow);
        o.Add('invToken', InvToken);
        o.Add('invAlertOn', InvAlertOn);
        o.Add('invAlertSoftware', InvAlertSoftware);
        o.Add('invDiskPct', InvDiskPct);
        o.Add('invPatchDays', InvPatchDays);
        o.Add('invOfflineHours', InvOfflineHours);
        o.Add('invSiteName', InvSiteName);
        o.Add('tfaPath', TfaPath);
        o.Add('invUpstream', InvUpstream);
        o.Add('invUpstreamToken', InvUpstreamToken);
        o.Add('gatewayMacs', GatewayMacs.CommaText);
        a := TJSONArray.Create;
        for i := 0 to RecentTargets.Count - 1 do
          a.Add(RecentTargets[i]);
        o.Add('recent', a);
      end;
    finally
      Unlock;
    end;
    try
      WriteText(SettingsFile, o.FormatJSON);
    except
      // thư mục chỉ đọc – bỏ qua
    end;
  finally
    o.Free;
  end;
end;

procedure TStore.SaveInventory;
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
  k: TKnown;
begin
  o := TJSONObject.Create;
  try
    o.Add('app', AppName);
    o.Add('version', 1);
    a := TJSONArray.Create;
    Lock;
    try
      for i := 0 to FKnown.Count - 1 do
      begin
        k := TKnown(FKnown.Objects[i]);
        e := TJSONObject.Create;
        e.Add('key', k.Key);
        e.Add('mac', k.Mac);
        e.Add('ip', k.LastIp);
        e.Add('host', k.LastName);
        e.Add('vendor', k.LastVendor);
        e.Add('name', k.Name);
        e.Add('note', k.Note);
        e.Add('group', k.Group);
        e.Add('approved', k.Approved);
        if k.Fav then
          e.Add('fav', True);
        e.Add('kind', k.Kind);
        e.Add('first', DtToStr(k.FirstSeen));
        e.Add('last', DtToStr(k.LastSeen));
        a.Add(e);
      end;
    finally
      Unlock;
    end;
    o.Add('devices', a);
    try
      WriteText(InventoryFile, o.FormatJSON);
    except
    end;
  finally
    o.Free;
  end;
end;

function TStore.KnownCount: Integer;
begin
  Result := FKnown.Count;
end;

function TStore.KnownAt(I: Integer): TKnown;
begin
  Result := TKnown(FKnown.Objects[I]);
end;

function TStore.FindKnown(const Key: string): TKnown;
var
  i: Integer;
begin
  i := FKnown.IndexOf(Key);
  if i >= 0 then
    Result := TKnown(FKnown.Objects[i])
  else
    Result := nil;
end;

function DevKey(D: TDevice): string;
begin
  if D.Mac <> '' then
    Result := D.Mac
  else
    Result := 'ip:' + D.IpText;
end;

function MacSeenText(const Mac: string; const Devs: TDeviceArray): string;
var
  sl: TStringList;
  i: Integer;
  k: TKnown;
  pre: Boolean;
  nm: string;
begin
  pre := Length(Mac) = 8;
  sl := TStringList.Create;
  try
    for i := 0 to High(Devs) do
      if (Devs[i].Mac <> '') and ((pre and AnsiStartsStr(Mac + ':', Devs[i].Mac)) or (not pre and (Devs[i].Mac = Mac))) then
        sl.Add('  ' + _('Đang bật (lần quét này): ') + Devs[i].IpText + IfThen(pre, '  ' + Devs[i].Mac, '') +
          IfThen(Devs[i].DisplayName <> '', '  ·  ' + Devs[i].DisplayName, ''));
    Store.Lock;
    try
      for i := 0 to Store.KnownCount - 1 do
      begin
        k := Store.KnownAt(i);
        if (k.Mac = '') or not ((pre and AnsiStartsStr(Mac + ':', k.Mac)) or (not pre and (k.Mac = Mac))) then
          Continue;
        nm := k.Name;
        if nm = '' then
          nm := k.LastName;
        sl.Add('  ' + _('Trong kho thiết bị: ') + IfThen(nm <> '', nm, _('(chưa đặt tên)')) + IfThen(pre, '  ' + k.Mac, '') +
          IfThen(k.Group <> '', '  ·  ' + k.Group, '') + '  ·  IP ' + k.LastIp + '  ·  ' +   {noi18n}
          Format(_('thấy lần cuối %s'), [FormatDateTime('dd"/"mm"/"yyyy hh":"nn', k.LastSeen)]) +
          IfThen(not k.Approved, '  ·  ' + _('chưa duyệt'), ''));
        if sl.Count >= 60 then
          Break;
      end;
    finally
      Store.Unlock;
    end;
    Result := TrimRight(sl.Text);
  finally
    sl.Free;
  end;
end;

function TStore.MergeScan(const Devs: TDeviceArray; When: TDateTime): Integer;
var
  i: Integer;
  k: TKnown;
  key: string;
begin
  Result := 0;
  Lock;
  try
    for i := 0 to High(Devs) do
    begin
      if not Devs[i].Alive then
        Continue;
      key := DevKey(Devs[i]);
      k := FindKnown(key);
      if k = nil then
      begin
        k := TKnown.Create;
        k.Key := key;
        k.FirstSeen := When;
        FKnown.AddObject(key, k);
        Inc(Result);
      end;
      k.Mac := Devs[i].Mac;
      k.LastIp := Devs[i].IpText;
      if Devs[i].DisplayName <> '' then
        k.LastName := Devs[i].DisplayName;
      if Devs[i].Vendor <> '' then
        k.LastVendor := Devs[i].Vendor;
      k.Kind := Ord(Devs[i].Kind);
      k.LastSeen := When;
      if (k.FirstSeen = 0) or (k.FirstSeen > When) then
        k.FirstSeen := When;
    end;
  finally
    Unlock;
  end;
end;

function TStore.OfflineKnown(const Targets: string; const Online: TDeviceArray): TDeviceArray;
var
  ips: TIpArray;
  err: string;
  inRange, live: TStringList;
  i: Integer;
  k: TKnown;
  d: TDevice;
  ip: TIPv4;
begin
  Result := nil;
  if (Trim(Targets) = '') or not ParseTargets(Targets, ips, err) then
    Exit;
  inRange := TStringList.Create;
  live := TStringList.Create;
  try
    inRange.Sorted := True;
    inRange.Duplicates := dupIgnore;
    for i := 0 to High(ips) do
      inRange.Add(IpToStr(ips[i]));
    live.Sorted := True;
    live.Duplicates := dupIgnore;
    for i := 0 to High(Online) do
      if (Online[i] <> nil) and Online[i].Alive then
        live.Add(DevKey(Online[i]));
    Lock;
    try
      for i := 0 to FKnown.Count - 1 do
      begin
        k := TKnown(FKnown.Objects[i]);
        if (k.LastIp = '') or (inRange.IndexOf(k.LastIp) < 0) or (live.IndexOf(k.Key) >= 0) or
          not StrToIp(k.LastIp, ip) then
          Continue;
        d := TDevice.Create;
        d.Ip := ip;
        d.Alive := False;
        d.RttMs := -1;
        d.Ttl := -1;
        if Pos('ip:', k.Key) <> 1 then
          d.Mac := k.Mac;
        d.Vendor := k.LastVendor;
        d.HostName := k.LastName;
        if (k.Kind >= 0) and (k.Kind <= Ord(High(TDevKind))) then
          d.Kind := TDevKind(k.Kind);
        d.Done := True;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := d;
      end;
    finally
      Unlock;
    end;
  finally
    inRange.Free;
    live.Free;
  end;
end;

procedure TStore.SetUserInfo(const Key, AName, ANote, AGroup: string; AApproved: Boolean);
var
  k: TKnown;
begin
  Lock;
  try
    k := FindKnown(Key);
    if k = nil then
    begin
      k := TKnown.Create;
      k.Key := Key;
      k.FirstSeen := Now;
      k.LastSeen := Now;
      if Copy(Key, 1, 3) = 'ip:' then
        k.LastIp := Copy(Key, 4, MaxInt)
      else
        k.Mac := Key;
      FKnown.AddObject(Key, k);
    end;
    k.Name := AName;
    k.Note := ANote;
    k.Group := AGroup;
    k.Approved := AApproved;
  finally
    Unlock;
  end;
end;

procedure TStore.SetFav(const Key, Ip, Mac, Vendor, Host: string; AFav: Boolean);
var
  k: TKnown;
begin
  Lock;
  try
    k := FindKnown(Key);
    if k = nil then
    begin
      k := TKnown.Create;
      k.Key := Key;
      k.FirstSeen := Now;
      k.LastSeen := Now;
      k.LastIp := Ip;
      k.Mac := Mac;
      k.LastVendor := Vendor;
      k.LastName := Host;
      FKnown.AddObject(Key, k);
    end;
    k.Fav := AFav;
  finally
    Unlock;
  end;
end;

procedure TStore.DeleteKnown(const Key: string);
var
  i: Integer;
begin
  Lock;
  try
    i := FKnown.IndexOf(Key);
    if i >= 0 then
      FKnown.Delete(i);
  finally
    Unlock;
  end;
end;

{ ---------- phạm vi & nhật ký ---------- }

function CheckScope(const Targets: string; const S: TSettings; out Blocked: string): Boolean;
var
  t, extra: TIpArray;
  err: string;
  i, j: Integer;
  ok: Boolean;
begin
  Blocked := '';
  Result := True;
  if S.AllowPublic then
    Exit;
  if not ParseTargets(Targets, t, err) then
    Exit;   // lỗi cú pháp báo ở chỗ khác
  extra := nil;
  if Trim(S.ExtraScope) <> '' then
    ParseTargets(S.ExtraScope, extra, err);
  for i := 0 to High(t) do
    if not IsPrivateIp(t[i]) then
    begin
      ok := False;
      for j := 0 to High(extra) do
        if extra[j] = t[i] then
        begin
          ok := True;
          Break;
        end;
      if not ok then
      begin
        Blocked := IpToStr(t[i]);
        Exit(False);
      end;
    end;
end;

function AuditFile: string;
begin
  Result := DataDir + 'audit.log';
end;

procedure AuditLog(const Action, Detail: string);
var
  f: TextFile;
  u: string;
begin
  u := EnvUtf8('USERNAME');
  if u = '' then
    u := EnvUtf8('USER');
  try
    ForceDirectories(DataDir);
    AssignFile(f, AuditFile);
    if FileExists(AuditFile) then
      Append(f)
    else
      Rewrite(f);
    try
      WriteLn(f, NowStamp, #9, u, #9, Action, #9, Detail);
    finally
      CloseFile(f);
    end;
  except
  end;
end;

{ ---------- lịch sử ---------- }

function DevToJson(D: TDevice): TJSONObject;
var
  p: TJSONArray;
  i: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('ip', D.IpText);
  Result.Add('alive', D.Alive);
  Result.Add('method', D.Method);
  Result.Add('rtt', D.RttMs);
  Result.Add('ttl', D.Ttl);
  Result.Add('mac', D.Mac);
  Result.Add('vendor', D.Vendor);
  Result.Add('host', D.HostName);
  Result.Add('netbios', D.NbName);
  Result.Add('workgroup', D.NbGroup);
  Result.Add('kind', Ord(D.Kind));
  Result.Add('os', D.OsGuess);
  Result.Add('self', D.IsSelf);
  Result.Add('gateway', D.IsGateway);
  if D.IsDns then
    Result.Add('dns', True);
  if D.NbUser <> '' then
    Result.Add('nbuser', D.NbUser);
  if Length(D.Shares) > 0 then
  begin
    p := TJSONArray.Create;
    for i := 0 to High(D.Shares) do
      p.Add(D.Shares[i]);
    Result.Add('shares', p);
  end;
  Result.Add('portsScanned', D.PortsScanned);
  p := TJSONArray.Create;
  for i := 0 to High(D.Ports) do
    p.Add(TJSONObject.Create(['port', D.Ports[i].Port, 'service', ServiceName(D.Ports[i].Port),
      'banner', D.Ports[i].Banner]));
  Result.Add('ports', p);
end;

function JsonToDev(O: TJSONObject): TDevice;
var
  p: TJSONArray;
  i: Integer;
  ip: TIPv4;
begin
  Result := TDevice.Create;
  if StrToIp(O.Get('ip', ''), ip) then
    Result.Ip := ip;
  Result.Alive := O.Get('alive', True);
  Result.Method := O.Get('method', '');
  Result.RttMs := O.Get('rtt', -1);
  Result.Ttl := O.Get('ttl', 0);
  Result.Mac := O.Get('mac', '');
  Result.Vendor := O.Get('vendor', '');
  Result.HostName := O.Get('host', '');
  Result.NbName := O.Get('netbios', '');
  Result.NbGroup := O.Get('workgroup', '');
  Result.Kind := TDevKind(EnsureRange(O.Get('kind', 0), 0, Ord(High(TDevKind))));
  Result.OsGuess := O.Get('os', '');
  Result.IsSelf := O.Get('self', False);
  Result.IsGateway := O.Get('gateway', False);
  Result.IsDns := O.Get('dns', False);
  Result.NbUser := O.Get('nbuser', '');
  if O.Find('shares') is TJSONArray then
  begin
    p := TJSONArray(O.Find('shares'));
    SetLength(Result.Shares, p.Count);
    for i := 0 to p.Count - 1 do
      Result.Shares[i] := p.Strings[i];
  end;
  Result.PortsScanned := O.Get('portsScanned', False);
  Result.Done := True;
  if O.Find('ports') is TJSONArray then
  begin
    p := TJSONArray(O.Find('ports'));
    SetLength(Result.Ports, p.Count);
    for i := 0 to p.Count - 1 do
      if p[i] is TJSONObject then
      begin
        Result.Ports[i].Port := TJSONObject(p[i]).Get('port', 0);
        Result.Ports[i].Banner := TJSONObject(p[i]).Get('banner', '');
      end;
  end;
end;

function DevicesToJson(const Devs: TDeviceArray): TJSONArray;
var
  i: Integer;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(Devs) do
    Result.Add(DevToJson(Devs[i]));
end;

function RoutesToJson(const Routes: TScanRoutes): TJSONArray;
var
  i, k: Integer;
  o, h: TJSONObject;
  hops: TJSONArray;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(Routes) do
  begin
    o := TJSONObject.Create;
    o.Add('dest', Routes[i].Dest);
    if Routes[i].Gw <> 0 then
      o.Add('gw', IpToStr(Routes[i].Gw));
    if Routes[i].Attached then
      o.Add('attached', True);
    if Routes[i].Vpn then
      o.Add('vpn', True);
    if Routes[i].Info then
      o.Add('info', True);
    hops := TJSONArray.Create;
    for k := 0 to High(Routes[i].Hops) do
    begin
      h := TJSONObject.Create;
      h.Add('ip', IfThen(Routes[i].Hops[k].Ip = 0, '', IpToStr(Routes[i].Hops[k].Ip)));
      h.Add('ms', Routes[i].Hops[k].Ms);
      hops.Add(h);
    end;
    o.Add('hops', hops);
    Result.Add(o);
  end;
end;

function JsonToRoutes(A: TJSONArray): TScanRoutes;
var
  i, k, n: Integer;
  o: TJSONObject;
  hops: TJSONArray;
begin
  Result := nil;
  if A = nil then
    Exit;
  n := 0;
  SetLength(Result, A.Count);
  for i := 0 to A.Count - 1 do
  begin
    if not (A[i] is TJSONObject) then
      Continue;
    o := TJSONObject(A[i]);
    Result[n] := Default(TScanRoute);
    Result[n].Dest := o.Get('dest', '');
    if Result[n].Dest = '' then
      Continue;
    StrToIp(o.Get('gw', ''), Result[n].Gw);
    Result[n].Attached := o.Get('attached', False);
    Result[n].Vpn := o.Get('vpn', False);
    Result[n].Info := o.Get('info', False);
    if o.Find('hops') is TJSONArray then
    begin
      hops := TJSONArray(o.Find('hops'));
      SetLength(Result[n].Hops, hops.Count);
      for k := 0 to hops.Count - 1 do
        if hops[k] is TJSONObject then
        begin
          StrToIp(TJSONObject(hops[k]).Get('ip', ''), Result[n].Hops[k].Ip);
          Result[n].Hops[k].Ms := TJSONObject(hops[k]).Get('ms', -1);
        end;
    end;
    Inc(n);
  end;
  SetLength(Result, n);
end;

function ScanJson(const Target: string; When: TDateTime; const Devs: TDeviceArray): TJSONObject;
var
  n, i: Integer;
begin
  n := 0;
  for i := 0 to High(Devs) do
    if Devs[i].Alive then
      Inc(n);
  Result := TJSONObject.Create;
  Result.Add('app', AppName);
  Result.Add('appVersion', AppVersion);
  Result.Add('target', Target);
  Result.Add('time', DtToStr(When));
  Result.Add('alive', n);
  Result.Add('devices', DevicesToJson(Devs));
end;

function SaveScan(const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Routes: TScanRoutes): string;
var
  o: TJSONObject;
begin
  Result := Store.HistoryDir + 'scan-' + FormatDateTime('yyyymmdd"-"hhnnss', When) + '.json';
  o := ScanJson(Target, When, Devs);
  if Length(Routes) > 0 then
    o.Add('routes', RoutesToJson(Routes));
  try
    WriteText(Result, o.FormatJSON);
  finally
    o.Free;
  end;
  PruneHistory(Store.Settings.HistoryDays);
end;

function LoadScan(const FileName: string; out Target: string; out When: TDateTime): TDeviceArray;
var
  j: TJSONData;
  a: TJSONArray;
  i, n: Integer;
begin
  Result := nil;
  Target := '';
  When := 0;
  j := ParseJson(ReadText(FileName));
  try
    if not (j is TJSONObject) then
      Exit;
    Target := TJSONObject(j).Get('target', '');
    When := StrToDt(TJSONObject(j).Get('time', ''));
    if TJSONObject(j).Find('devices') is TJSONArray then
    begin
      a := TJSONArray(TJSONObject(j).Find('devices'));
      SetLength(Result, a.Count);
      n := 0;
      for i := 0 to a.Count - 1 do
        if a[i] is TJSONObject then
        begin
          Result[n] := JsonToDev(TJSONObject(a[i]));
          Inc(n);
        end;
      SetLength(Result, n);
    end;
  finally
    j.Free;
  end;
end;

function LoadScanRoutes(const FileName: string): TScanRoutes;
var
  j: TJSONData;
begin
  Result := nil;
  j := ParseJson(ReadText(FileName));
  try
    if (j is TJSONObject) and (TJSONObject(j).Find('routes') is TJSONArray) then
      Result := JsonToRoutes(TJSONArray(TJSONObject(j).Find('routes')));
  finally
    j.Free;
  end;
end;

var
  GHistLock: TRTLCriticalSection;
  GHistKeys: TStringList = nil;    // tên tệp (đã sắp xếp – tra nhị phân) → Objects = chỉ số trong GHistVals
  GHistVals: TStringList = nil;    // target #9 time #9 alive (tệp lịch sử không đổi sau khi ghi)

{ đọc target / time / alive từ phần đầu tệp (đứng trước mảng devices) – không phân tích cả tệp }
function ReadHistHead(const FileName: string; out Target, Time: string; out Alive: Integer): Boolean;
var
  fs: TFileStream;
  buf: RawByteString;
  n: Integer;

  function StrField(const Key: string): string;
  var
    p, q: Integer;
  begin
    Result := '';
    p := Pos('"' + Key + '"', buf);
    if p = 0 then
      Exit;
    p := PosEx(':', buf, p);
    p := PosEx('"', buf, p);
    if p = 0 then
      Exit;
    q := PosEx('"', buf, p + 1);
    while (q > 0) and (buf[q - 1] = '\') do
      q := PosEx('"', buf, q + 1);
    if q > 0 then
      Result := Copy(buf, p + 1, q - p - 1);
  end;

  function IntField(const Key: string): Integer;
  var
    p, q: Integer;
  begin
    Result := -1;
    p := Pos('"' + Key + '"', buf);
    if p = 0 then
      Exit;
    p := PosEx(':', buf, p) + 1;
    while (p <= Length(buf)) and (buf[p] = ' ') do
      Inc(p);
    q := p;
    while (q <= Length(buf)) and (buf[q] in ['0'..'9']) do
      Inc(q);
    Result := StrToIntDef(Copy(buf, p, q - p), -1);
  end;

begin
  Result := False;
  Target := '';
  Time := '';
  Alive := 0;
  try
    fs := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      n := Min(fs.Size, 4096);
      SetLength(buf, n);
      if n > 0 then
        fs.ReadBuffer(buf[1], n);
    finally
      fs.Free;
    end;
  except
    Exit;
  end;
  // chỉ tin phần đầu khi các trường đứng trước "devices" (định dạng của SaveScan)
  n := Pos('"devices"', buf);
  if (n = 0) or (Pos('"alive"', buf) = 0) or (Pos('"alive"', buf) > n) or (Pos('"time"', buf) > n) then
    Exit;
  Target := StrField('target');
  Time := StrField('time');
  Alive := IntField('alive');
  Result := (Time <> '') and (Alive >= 0) and (Pos('\', Target) = 0);   // có ký tự thoát → đọc đầy đủ cho chắc
end;

function ListHistory: THistArray;
var
  sr: TSearchRec;
  sl, nk, nv: TStringList;
  i, k: Integer;
  j: TJSONData;
  t, tm, v, nm, key: string;
  al: Integer;
  p1, p2: Integer;
begin
  Result := nil;
  sl := TStringList.Create;
  try
    // "tên|giờ sửa|cỡ": khoá nhớ đệm đổi khi tệp bị ghi lại (cùng giây) – tên cố định độ dài nên sắp xếp vẫn theo tên
    if FindFirst(Store.HistoryDir + 'scan-*.json', faAnyFile, sr) = 0 then
    begin
      repeat
        sl.Add(sr.Name + '|' + IntToStr(sr.Time) + '|' + IntToStr(sr.Size));
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    sl.Sort;
    SetLength(Result, sl.Count);
    nk := TStringList.Create;
    nk.Sorted := True;
    nk.Duplicates := dupIgnore;
    nv := TStringList.Create;
    EnterCriticalSection(GHistLock);
    try
      // mới nhất trước; nhớ đệm dựng lại chỉ gồm tệp còn tồn tại (tệp đã dọn không nằm mãi trong bộ nhớ)
      for i := 0 to sl.Count - 1 do
      begin
        key := Store.HistoryDir + sl[sl.Count - 1 - i];
        nm := Copy(sl[sl.Count - 1 - i], 1, Pos('|', sl[sl.Count - 1 - i]) - 1);
        Result[i].FileName := Store.HistoryDir + nm;
        if (GHistKeys <> nil) and GHistKeys.Find(key, k) then
          v := GHistVals[PtrInt(GHistKeys.Objects[k])]
        else
        begin
          if not ReadHistHead(Result[i].FileName, t, tm, al) then
          begin
            t := '';
            tm := '';
            al := 0;
            j := ParseJson(ReadText(Result[i].FileName));
            if j is TJSONObject then
            begin
              t := TJSONObject(j).Get('target', '');
              tm := TJSONObject(j).Get('time', '');
              al := TJSONObject(j).Get('alive', 0);
            end;
            j.Free;
          end;
          if Pos(#9, t) > 0 then
            t := StringReplace(t, #9, ' ', [rfReplaceAll]);
          v := t + #9 + tm + #9 + IntToStr(al);
        end;
        p1 := Pos(#9, v);
        p2 := PosEx(#9, v, p1 + 1);
        Result[i].Target := Copy(v, 1, p1 - 1);
        Result[i].When := StrToDt(Copy(v, p1 + 1, p2 - p1 - 1));
        Result[i].Alive := StrToIntDef(Copy(v, p2 + 1, MaxInt), 0);
        if Copy(v, p1 + 1, p2 - p1 - 1) <> '' then
          nk.AddObject(key, TObject(PtrInt(nv.Add(v))));
      end;
      FreeAndNil(GHistKeys);
      FreeAndNil(GHistVals);
      GHistKeys := nk;
      GHistVals := nv;
    finally
      LeaveCriticalSection(GHistLock);
    end;
  finally
    sl.Free;
  end;
end;

procedure PruneHistory(Days: Integer);
var
  sr: TSearchRec;
  sl: TStringList;
  i: Integer;
  cut: string;
begin
  if Days <= 0 then
    Exit;
  // tên tệp scan-yyyymmdd-hhnnss.json → so chuỗi ngày, không cần mở tệp
  cut := 'scan-' + FormatDateTime('yyyymmdd', Date - Days);
  sl := TStringList.Create;
  try
    if FindFirst(Store.HistoryDir + 'scan-*.json', faAnyFile, sr) = 0 then
    begin
      repeat
        sl.Add(sr.Name);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    sl.Sort;
    for i := 0 to sl.Count - 1 - HIST_KEEP_MIN do
      if Copy(sl[i], 1, Length(cut)) < cut then
        DeleteFile(Store.HistoryDir + sl[i]);
  finally
    sl.Free;
  end;
end;

function DiffKindName(K: TDiffKind): string;
begin
  case K of
    dfNew: Result := _('Thiết bị mới');
    dfGone: Result := _('Không còn thấy');
    dfIpChanged: Result := _('Đổi địa chỉ IP');
  else
    Result := _('Đổi cổng mở');
  end;
end;

function DiffScans(const OldDevs, NewDevs: TDeviceArray): TDiffArray;
var
  i, j, n: Integer;
  found: Boolean;
  d: TDiffItem;

  procedure Add(const X: TDiffItem);
  begin
    SetLength(Result, n + 1);
    Result[n] := X;
    Inc(n);
  end;

begin
  Result := nil;
  n := 0;
  for i := 0 to High(NewDevs) do
  begin
    if not NewDevs[i].Alive then
      Continue;
    found := False;
    for j := 0 to High(OldDevs) do
      if OldDevs[j].Alive and (DevKey(OldDevs[j]) = DevKey(NewDevs[i])) then
      begin
        found := True;
        if OldDevs[j].Ip <> NewDevs[i].Ip then
        begin
          d := Default(TDiffItem);
          d.Kind := dfIpChanged;
          d.Key := DevKey(NewDevs[i]);
          d.Ip := NewDevs[i].IpText;
          d.OldIp := OldDevs[j].IpText;
          d.Name := NewDevs[i].DisplayName;
          d.Detail := d.OldIp + ' › ' + d.Ip;
          Add(d);
        end;
        if OldDevs[j].PortsScanned and NewDevs[i].PortsScanned and
          (OldDevs[j].PortsText(9999) <> NewDevs[i].PortsText(9999)) then
        begin
          d := Default(TDiffItem);
          d.Kind := dfPortsChanged;
          d.Key := DevKey(NewDevs[i]);
          d.Ip := NewDevs[i].IpText;
          d.Name := NewDevs[i].DisplayName;
          d.Detail := IfThen(OldDevs[j].PortsText(40) = '', '–', OldDevs[j].PortsText(40)) + ' › ' +
            IfThen(NewDevs[i].PortsText(40) = '', '–', NewDevs[i].PortsText(40));
          Add(d);
        end;
        Break;
      end;
    if not found then
    begin
      d := Default(TDiffItem);
      d.Kind := dfNew;
      d.Key := DevKey(NewDevs[i]);
      d.Ip := NewDevs[i].IpText;
      d.Name := NewDevs[i].DisplayName;
      d.Detail := NewDevs[i].Vendor;
      Add(d);
    end;
  end;
  for j := 0 to High(OldDevs) do
  begin
    if not OldDevs[j].Alive then
      Continue;
    found := False;
    for i := 0 to High(NewDevs) do
      if NewDevs[i].Alive and (DevKey(NewDevs[i]) = DevKey(OldDevs[j])) then
      begin
        found := True;
        Break;
      end;
    if not found then
    begin
      d := Default(TDiffItem);
      d.Kind := dfGone;
      d.Key := DevKey(OldDevs[j]);
      d.Ip := OldDevs[j].IpText;
      d.Name := OldDevs[j].DisplayName;
      d.Detail := OldDevs[j].Vendor;
      Add(d);
    end;
  end;
end;

{ ---------- xuất ---------- }

function CsvCell(const S: string): string;
begin
  if (Pos(',', S) > 0) or (Pos('"', S) > 0) or (Pos(#10, S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

function UserName(D: TDevice): string;
var
  k: TKnown;
begin
  Result := '';
  if Store = nil then
    Exit;
  k := Store.FindKnown(DevKey(D));
  if k <> nil then
    Result := k.Name;
end;

function ApprText(K: TKnown): string;
begin
  // không dùng IfThen lồng nhau: IfThen tính cả hai nhánh → đọc K.Approved khi K = nil
  if K = nil then
    Result := _('chưa')
  else if K.Approved then
    Result := _('đã duyệt')
  else
    Result := _('chưa duyệt');
end;

function CsvText(const Devs: TDeviceArray): string;
var
  sl: TStringList;
  i: Integer;
  d: TDevice;
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Địa chỉ IP') + ',' + _('Tên') + ',' + _('Tên máy') + ',MAC,' + _('Nhà sản xuất') + ',' +
      _('Loại thiết bị') + ',' + _('Hệ điều hành (ước đoán)') + ',' + _('Cổng mở') + ',' + _('Độ trễ (ms)') + ',' +
      _('Phát hiện bằng'));
    for i := 0 to High(Devs) do
    begin
      d := Devs[i];
      sl.Add(CsvCell(d.IpText) + ',' + CsvCell(UserName(d)) + ',' + CsvCell(d.DisplayName) + ',' + CsvCell(d.Mac) + ',' +
        CsvCell(d.Vendor) + ',' + CsvCell(KindName(d.Kind)) + ',' + CsvCell(d.OsGuess) + ',' +
        CsvCell(d.PortsText(9999)) + ',' + IfThen(d.RttMs >= 0, IntToStr(d.RttMs), '') + ',' + d.Method);
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure ExportCsv(const FileName: string; const Devs: TDeviceArray);
begin
  // BOM để Excel mở đúng tiếng Việt
  WriteText(FileName, #$EF#$BB#$BF + CsvText(Devs));
end;

function JsonText(const Target: string; When: TDateTime; const Devs: TDeviceArray): string;
var
  o: TJSONObject;
begin
  o := ScanJson(Target, When, Devs);
  try
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

procedure ExportJson(const FileName, Target: string; When: TDateTime; const Devs: TDeviceArray);
var
  o: TJSONObject;
begin
  o := ScanJson(Target, When, Devs);
  try
    WriteText(FileName, o.FormatJSON);
  finally
    o.Free;
  end;
end;

function H(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]),
    '<', '&lt;', [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

{ ---------- kho thiết bị ↔ CSV ---------- }

const
  INV_COLS: array[0..10] of string = ('key', 'mac', 'ip', 'host', 'vendor', 'name', 'group', 'note', 'approved',  {noi18n}
    'first', 'last');  {noi18n}

procedure ExportInventoryCsv(const FileName: string);
var
  sl: TStringList;
  i: Integer;
  k: TKnown;
begin
  sl := TStringList.Create;
  try
    sl.Add(string.Join(',', INV_COLS));
    Store.Lock;
    try
      for i := 0 to Store.KnownCount - 1 do
      begin
        k := Store.KnownAt(i);
        sl.Add(CsvCell(k.Key) + ',' + CsvCell(k.Mac) + ',' + CsvCell(k.LastIp) + ',' + CsvCell(k.LastName) + ',' +
          CsvCell(k.LastVendor) + ',' + CsvCell(k.Name) + ',' + CsvCell(k.Group) + ',' + CsvCell(k.Note) + ',' +
          IfThen(k.Approved, '1', '0') + ',' + DtToStr(k.FirstSeen) + ',' + DtToStr(k.LastSeen));
      end;
    finally
      Store.Unlock;
    end;
    WriteText(FileName, #$EF#$BB#$BF + sl.Text);
  finally
    sl.Free;
  end;
end;

{ tách một dòng CSV (dấu phẩy hoặc chấm phẩy – Excel tiếng Việt hay lưu bằng ";"), hỗ trợ ngoặc kép }
function SplitCsv(const Line: string; Sep: Char): TStringArray;
var
  i: Integer;
  cur: string;
  q: Boolean;
begin
  Result := nil;
  cur := '';
  q := False;
  i := 1;
  while i <= Length(Line) do
  begin
    if q then
    begin
      if Line[i] = '"' then
      begin
        if (i < Length(Line)) and (Line[i + 1] = '"') then
        begin
          cur := cur + '"';
          Inc(i);
        end
        else
          q := False;
      end
      else
        cur := cur + Line[i];
    end
    else if Line[i] = '"' then
      q := True
    else if Line[i] = Sep then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Trim(cur);
      cur := '';
    end
    else
      cur := cur + Line[i];
    Inc(i);
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := Trim(cur);
end;

function ImportInventoryCsv(const FileName: string; out Added, Updated: Integer; out Err: string): Boolean;
var
  sl: TStringList;
  hdr, row: TStringArray;
  col: array[0..10] of Integer;
  i, j: Integer;
  sep: Char;
  txt, key, mac, ip, v: string;
  k: TKnown;

  function Cell(C: Integer): string;
  begin
    if (col[C] >= 0) and (col[C] <= High(row)) then
      Result := row[col[C]]
    else
      Result := '';
  end;

begin
  Added := 0;
  Updated := 0;
  Err := '';
  Result := False;
  txt := ReadText(FileName);
  if Copy(txt, 1, 3) = #$EF#$BB#$BF then
    Delete(txt, 1, 3);
  sl := TStringList.Create;
  try
    sl.Text := txt;
    if sl.Count < 2 then
    begin
      Err := _('Tệp CSV trống hoặc không có dòng dữ liệu.');
      Exit;
    end;
    if (Pos(';', sl[0]) > 0) and (Pos(',', sl[0]) = 0) then
      sep := ';'
    else
      sep := ',';
    hdr := SplitCsv(LowerCase(sl[0]), sep);
    for j := 0 to High(col) do
    begin
      col[j] := -1;
      for i := 0 to High(hdr) do
        if hdr[i] = INV_COLS[j] then
          col[j] := i;
    end;
    if (col[1] < 0) and (col[2] < 0) and (col[0] < 0) then
    begin
      Err := _('Không thấy cột "mac" hoặc "ip" ở dòng tiêu đề (xuất thử kho thiết bị để xem mẫu).');
      Exit;
    end;
    for i := 1 to sl.Count - 1 do
    begin
      if Trim(sl[i]) = '' then
        Continue;
      row := SplitCsv(sl[i], sep);
      mac := NormMac(Cell(1));
      ip := Cell(2);
      key := Cell(0);
      if key = '' then
        if mac <> '' then
          key := mac
        else if IsIpText(ip) then
          key := 'ip:' + ip
        else
          Continue;
      // SetUserInfo tự khóa – gọi ngoài khóa
      k := Store.FindKnown(key);
      if k = nil then
      begin
        Store.SetUserInfo(key, Cell(5), Cell(7), Cell(6), Cell(8) = '1');
        k := Store.FindKnown(key);
        Inc(Added);
      end
      else
      begin
        v := IfThen(Cell(5) <> '', Cell(5), k.Name);
        nNote := IfThen(Cell(7) <> '', Cell(7), k.Note);
        nGroup := IfThen(Cell(6) <> '', Cell(6), k.Group);
        nAppr := (Cell(8) = '1') or ((col[8] < 0) and k.Approved);
        // chỉ đếm dòng thực sự thay đổi
        if (v <> k.Name) or (nNote <> k.Note) or (nGroup <> k.Group) or (nAppr <> k.Approved) then
        begin
          Store.SetUserInfo(key, v, nNote, nGroup, nAppr);
          Inc(Updated);
        end;
      end;
      Store.Lock;
      try
        if k <> nil then
        begin
          if mac <> '' then
            k.Mac := mac;
          if IsIpText(ip) then
            k.LastIp := ip;
          v := Cell(3);
          if v <> '' then
            k.LastName := v;
          v := Cell(4);
          if v <> '' then
            k.LastVendor := v;
        end;
      finally
        Store.Unlock;
      end;
    end;
    Store.SaveInventory;
    Result := True;
  finally
    sl.Free;
  end;
end;

initialization
  InitCriticalSection(GHistLock);
  Store := TStore.Create;

finalization
  FreeAndNil(Store);
  FreeAndNil(GHistKeys);
  FreeAndNil(GHistVals);
  DoneCriticalSection(GHistLock);

end.
