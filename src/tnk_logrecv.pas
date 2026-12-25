{ tNetKit – máy chủ nhận nhật ký thiết bị:
  - Syslog UDP + TCP (RFC 5424, RFC 3164 / BSD; TCP tách khung theo RFC 6587: đếm octet hoặc xuống dòng);
  - SNMP trap / inform: v1, v2c (danh sách community), v3 USM (HMAC-SHA-96 · HMAC-192-SHA-256, AES-128-CFB –
    RFC 3414 / 3826 / 7860). Inform v2c được trả lời (Response-PDU). Không bao giờ dò community.
  Chỉ nhận từ nguồn được phép (mặc định mọi IP nội bộ), giới hạn lượt mỗi nguồn (chống ngập), lưu theo ngày
  (logs/devlog-YYYY-MM-DD.jsonl, giữ N ngày, tối đa M MB), phân loại theo quy tắc (cổng down, khởi động lại, đăng nhập
  sai, nguồn / quạt / nhiệt, vòng lặp, STP, IP trùng, DHCP cạn, VPN, định tuyến…), chống lặp cảnh báo, gom cảnh báo
  rồi gửi qua kênh có sẵn (Telegram / email / webhook – tnk_watch). Dữ liệu chỉ lưu trên máy này.
  Luồng nền không gọi giao diện: giao diện / CLI hỏi Version + Snapshot. Không phụ thuộc LCL. }
unit tnk_logrecv;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, tnk_net, tnk_sock, tnk_model, tnk_snmpsec;

type
  TLogKind = (lkSyslog, lkTrap);

  TLogEvent = record
    Id: Int64;
    When: TDateTime;          // giờ máy này nhận
    Src: string;              // IP gửi
    Kind: TLogKind;
    Ver: string;              // '5424' · '3164' · 'v1' · 'v2c' · 'v3'
    Facility, Severity: Integer;
    DevTime, Host, App, Msg: string;
    TrapOid, TrapName: string;
    Rule: string;             // mã quy tắc khớp ('' = không)
    Level: Integer;           // 0 thông tin · 1 chú ý · 2 nghiêm trọng
    Muted, Alerted: Boolean;
    DevName: string;          // tên trong Kho thiết bị (nếu có)
  end;
  TLogEventArray = array of TLogEvent;

  TLogFilter = record
    Text, Src: string;
    MinLevel: Integer;        // 0 = tất cả
    Kind: Integer;            // -1 tất cả · 0 syslog · 1 trap
    Days: Integer;            // số ngày đọc lại (tệp)
    Max: Integer;
  end;

  TLogStats = record
    Syslog, Traps, Dropped, Bad, AuthFail, Limited, Alerts: Int64;
    Started: TDateTime;
  end;

  TSnmpResult = (srOk, srBadPacket, srNotTrap, srBadCommunity, srUnknownUser, srAuthFail, srDecryptFail,
    srTimeWindow, srUnsupported);

  TV3User = record
    Name: string;
    Auth: TAuthProto;
    Priv: TPrivProto;
    AuthKu, PrivKu: RawByteString;    // khoá từ mật khẩu (chưa localize)
  end;
  TV3UserArray = array of TV3User;

  { quy tắc phân loại – dựng sẵn + từ khoá người dùng }
  TLogRules = class
  private
    FList: TList;
    FMute, FWatch: TList;
    procedure AddRx(const Id, Rx: string; Level: Integer);
    procedure AddOid(const Id, Oids: string; Level: Integer);
    procedure AddUser(L: TList; const Lines: string);
  public
    constructor Create(const Watch, Mute: string);
    destructor Destroy; override;
    procedure Classify(var E: TLogEvent);
  end;

  { danh sách nguồn được phép: '' = mọi IP nội bộ; "192.168.1.0/24, 10.0.0.5, 10.1.1.10-10.1.1.20" }
  TAllowList = class
  private
    FLo, FHi: array of TIPv4;
    FPrivate: Boolean;
  public
    constructor Create(const Spec: string);
    function Allowed(Ip: TIPv4): Boolean;
  end;

  TLogServer = class(TThread)
  private
    FCs: TCriticalSection;
    FRing: TLogEventArray;
    FRingN, FRingHead: Integer;
    FNextId: Int64;
    FVersion: Integer;
    FStats: TLogStats;
    FListen, FErrors: string;
    FUdpSys, FTcpSys, FUdpTrap: TSock;
    FClients: array of TSock;
    FClientIp: array of TIPv4;
    FClientBuf: array of RawByteString;
    FClientTick: array of QWord;
    FAllow: TAllowList;
    FRules: TLogRules;
    FCommunities: TStringList;
    FUsers: TV3UserArray;
    FKeyCache: TStringList;          // engineID|user → khoá đã localize (hex auth / hex priv)
    FTimes: TStringList;             // engineID|user → boots:time lần cuối (chống phát lại)
    FRate: TStringList;              // ip → số gói trong giây hiện tại
    FRateSec: QWord;
    FNames: TStringList;             // ip → tên thiết bị trong kho
    FNamesTick: QWord;
    FPend: TLogEventArray;           // chờ ghi tệp
    FDedup: TStringList;             // khoá → tick lần cảnh báo cuối (Objects = số lần bị gộp)
    FAlertQ: TLogEventArray;
    FAlertQTick, FLastSendTick: QWord;
    FSender: TThread;
    FCleanTick: QWord;
    FDemo: Boolean;
    procedure SetErrors(const E: string);
    procedure OpenSockets(S: TSettings);
    procedure CloseSockets;
    procedure HandleSyslog(const Pkt: RawByteString; Ip: TIPv4);
    procedure HandleTrap(const Pkt: RawByteString; Ip: TIPv4; Port: Word);
    procedure PollTcp;
    procedure Add(var E: TLogEvent);
    procedure Flush;
    procedure Housekeep;
    procedure QueueAlert(const E: TLogEvent);
    procedure PumpAlerts;
    function RateOk(Ip: TIPv4): Boolean;
    function NameOf(const Ip: string): string;
  protected
    procedure Execute; override;
  public
    { Demo: không mở cổng, phát sinh sự kiện mẫu }
    constructor Create(S: TSettings; ADemo: Boolean = False);
    destructor Destroy; override;
    function Version: Integer;
    { sự kiện có Id > SinceId (mới nhất sau cùng), tối đa Max }
    function Snapshot(SinceId: Int64; Max: Integer): TLogEventArray;
    function Stats: TLogStats;
    function ListenText: string;     // "UDP 514 · TCP 514 · UDP 162"
    function ErrorText: string;      // lỗi mở cổng ('' = ổn)
  end;

function SevName(Sev: Integer): string;          // emerg · alert · crit · err · warning · notice · info · debug
function SevText(Sev: Integer): string;          // tên tiếng Việt / Anh theo ngôn ngữ
function FacilityName(F: Integer): string;
function RuleName(const Id: string): string;
function RuleAdvice(const Id: string): string;
function LevelText(L: Integer): string;

{ phân tích – dùng chung máy chủ, kiểm thử }
function ParseSyslog(const Raw: RawByteString; out E: TLogEvent): Boolean;
function ParseSnmpTrap(const Pkt: RawByteString; Communities: TStrings; const Users: TV3UserArray; KeyCache: TStrings;
  out E: TLogEvent; out Reply: RawByteString; out EngineUser: string; out Boots, Time: Int64): TSnmpResult;
function SnmpResultText(R: TSnmpResult): string;
{ "user;SHA|SHA-256;authpass;AES|none;privpass" mỗi dòng → danh sách (tính sẵn khoá) }
function ParseV3Users(const Lines: string; out Err: string): TV3UserArray;

{ tệp lưu }
function LogDir: string;
function EventToJson(const E: TLogEvent): string;
function EventLine(const E: TLogEvent): string;   // một dòng chữ (CLI / sao chép)
function ReadLogs(const F: TLogFilter): TLogEventArray;   // mới nhất trước
function DefaultFilter: TLogFilter;
function EventMatches(const E: TLogEvent; const F: TLogFilter): Boolean;
procedure CleanupLogs(KeepDays, MaxMB: Integer);

{ gửi thử (kiểm tra cấu hình thiết bị / tường lửa) }
function BuildSyslog5424(const Host, App, Msg: string; Sev: Integer): RawByteString;
function BuildTestTrapV2c(const Community, Msg: string): RawByteString;
function SendTestSyslog(Ip: TIPv4; Port: Word; Tcp: Boolean; const Msg: string; out Err: string): Boolean;
function SendTestTrap(Ip: TIPv4; Port: Word; const Community, Msg: string; out Err: string): Boolean;

function DemoLogEvents: TLogEventArray;

implementation

uses
  StrUtils, Math, DateUtils, fpjson, jsonparser, RegExpr, tnk_sys, tnk_i18n, tnk_watch;

const
  MAX_RING = 3000;
  MAX_CLIENTS = 64;
  MAX_FRAME = 65536;
  RATE_PER_SEC = 300;              // gói / giây / nguồn – vượt thì bỏ (chống ngập)
  OID_SYSUPTIME = '1.3.6.1.2.1.1.3.0';      {noi18n}
  OID_TRAPOID = '1.3.6.1.6.3.1.1.4.1.0';    {noi18n}
  OID_TEST = '1.3.6.1.4.1.32473.1.0.1';     {noi18n}  // 32473 = số doanh nghiệp dành cho tài liệu (RFC 5612)

{ ---------- tên ---------- }

function SevName(Sev: Integer): string;
const
  N: array[0..7] of string = ('emerg', 'alert', 'crit', 'err', 'warning', 'notice', 'info', 'debug');  {noi18n}
begin
  if (Sev >= 0) and (Sev <= 7) then
    Result := N[Sev]
  else
    Result := '-';
end;

function SevText(Sev: Integer): string;
begin
  case Sev of
    0: Result := _('Khẩn cấp');
    1: Result := _('Báo động');
    2: Result := _('Nghiêm trọng');
    3: Result := _('Lỗi');
    4: Result := _('Cảnh báo');
    5: Result := _('Lưu ý');
    6: Result := _('Thông tin');
    7: Result := _('Gỡ lỗi');
  else
    Result := '-';
  end;
end;

function FacilityName(F: Integer): string;
const
  N: array[0..23] of string = ('kern', 'user', 'mail', 'daemon', 'auth', 'syslog', 'lpr', 'news', 'uucp', 'cron',  {noi18n}
    'authpriv', 'ftp', 'ntp', 'audit', 'alert', 'clock', 'local0', 'local1', 'local2', 'local3', 'local4',        {noi18n}
    'local5', 'local6', 'local7');                                                                                {noi18n}
begin
  if (F >= 0) and (F <= 23) then
    Result := N[F]
  else
    Result := '-';
end;

function LevelText(L: Integer): string;
begin
  case L of
    2: Result := _('Nghiêm trọng');
    1: Result := _('Chú ý');
  else
    Result := _('Thông tin');
  end;
end;

function RuleName(const Id: string): string;
begin
  case Id of
    'crit': Result := _('Lỗi mức nghiêm trọng (emerg / alert / crit)');                 {noi18n}
    'linkdown': Result := _('Cổng / đường truyền bị ngắt (link down)');                  {noi18n}
    'linkup': Result := _('Cổng có kết nối lại (link up)');                              {noi18n}
    'restart': Result := _('Thiết bị khởi động lại');                                    {noi18n}
    'authfail': Result := _('Đăng nhập / xác thực thất bại');                            {noi18n}
    'snmpauth': Result := _('Sai community / xác thực SNMP');                            {noi18n}
    'hardware': Result := _('Phần cứng: nguồn, quạt, nhiệt độ');                         {noi18n}
    'loop': Result := _('Vòng lặp mạng / bão broadcast / MAC flapping');                {noi18n}
    'stp': Result := _('Spanning Tree thay đổi cấu trúc');                               {noi18n}
    'ipconflict': Result := _('Trùng địa chỉ IP');                                       {noi18n}
    'dhcp': Result := _('DHCP hết địa chỉ cấp phát');                                    {noi18n}
    'config': Result := _('Cấu hình thiết bị thay đổi');                                 {noi18n}
    'vpn': Result := _('VPN / đường hầm bị ngắt');                                       {noi18n}
    'routing': Result := _('Định tuyến: mất láng giềng BGP / OSPF');                     {noi18n}
    'ups': Result := _('UPS chuyển sang chạy pin / cảnh báo UPS');                       {noi18n}
    'storage': Result := _('Ổ đĩa / RAID lỗi');                                          {noi18n}
    'watch': Result := _('Từ khoá cảnh báo của bạn');                                    {noi18n}
    'mute': Result := _('Bỏ qua (theo danh sách của bạn)');                              {noi18n}
    'test': Result := _('Tin thử từ tNetKit');                                           {noi18n}
  else
    Result := Id;
  end;
end;

function RuleAdvice(const Id: string): string;
begin
  case Id of
    'crit': Result := _('Thiết bị báo lỗi mức cao nhất. Đăng nhập thiết bị xem nhật ký đầy đủ, kiểm tra phần cứng / dịch vụ liên quan ngay.');  {noi18n}
    'linkdown': Result := _('Kiểm tra cáp, đầu nối, thiết bị đầu bên kia (tắt / mất điện?), cổng switch. Lặp lại liên tục = cáp lỗi hoặc lệch tốc độ / song công.');  {noi18n}
    'linkup': Result := _('Cổng đã lên lại. Nếu lên / xuống liên tục (flapping): thay cáp, kiểm tra tốc độ / song công, PoE.');  {noi18n}
    'restart': Result := _('Không phải do bạn khởi động lại? Kiểm tra nguồn điện / UPS, nhiệt độ, lỗi firmware (crash) – xem nhật ký trước thời điểm khởi động.');  {noi18n}
    'authfail': Result := _('Nhiều lần liên tiếp từ cùng địa chỉ = có thể đang dò mật khẩu. Chặn IP nguồn, đổi mật khẩu, tắt quản trị từ Internet, bật khoá tài khoản tạm.');  {noi18n}
    'snmpauth': Result := _('Có máy hỏi SNMP sai community / mật khẩu. Kiểm tra phần mềm giám sát cũ còn chạy, hoặc ai đó đang dò. Dùng SNMPv3, giới hạn IP được hỏi.');  {noi18n}
    'hardware': Result := _('Kiểm tra nguồn (PSU), quạt, nhiệt độ phòng máy, bụi. Lỗi nguồn kép: thay ngay khi còn một nguồn chạy.');  {noi18n}
    'loop': Result := _('Có vòng lặp: tìm cổng có MAC flapping / lưu lượng tăng vọt, rút cáp nối vòng, bật STP / loop protection / storm control trên switch.');  {noi18n}
    'stp': Result := _('Cấu trúc STP thay đổi khi có cổng lên / xuống. Thường xuyên = có cổng chập chờn; đặt PortFast / edge cho cổng nối máy tính, cố định root bridge.');  {noi18n}
    'ipconflict': Result := _('Hai thiết bị cùng IP: tìm MAC trong nhật ký, đặt IP tĩnh ngoài dải DHCP hoặc dùng IP đặt trước (reservation).');  {noi18n}
    'dhcp': Result := _('Dải DHCP đã cạn: mở rộng dải / subnet, giảm thời gian thuê (lease), tách mạng khách, kiểm tra thiết bị lạ chiếm IP.');  {noi18n}
    'config': Result := _('Cấu hình bị thay đổi – đối chiếu với người được phép quản trị, lưu bản sao cấu hình trước / sau.');  {noi18n}
    'vpn': Result := _('Đường hầm VPN rớt: kiểm tra Internet hai đầu, khoá chia sẻ / chứng chỉ hết hạn, tham số IKE / IPsec khớp hai bên.');  {noi18n}
    'routing': Result := _('Mất láng giềng định tuyến: kiểm tra đường truyền, MTU, mật khẩu xác thực, thời gian hello / dead.');  {noi18n}
    'ups': Result := _('Mất điện lưới / UPS chạy pin: chuẩn bị tắt an toàn máy chủ, kiểm tra thời gian pin còn lại, nguồn điện vào.');  {noi18n}
    'storage': Result := _('Ổ đĩa / RAID báo lỗi: sao lưu ngay, thay ổ lỗi, kiểm tra trạng thái dựng lại RAID.');  {noi18n}
  else
    Result := '';
  end;
end;

{ ---------- danh sách nguồn được phép ---------- }

constructor TAllowList.Create(const Spec: string);
var
  parts: TStringList;
  i, p, pre: Integer;
  x, a, b: string;
  lo, hi: TIPv4;
begin
  FPrivate := Trim(Spec) = '';
  parts := TStringList.Create;
  try
    ExtractStrings([',', ';', ' ', #10, #13], [], PChar(Spec), parts);
    for i := 0 to parts.Count - 1 do
    begin
      x := Trim(parts[i]);
      if x = '' then
        Continue;
      if LowerCase(x) = 'private' then   {noi18n}
      begin
        FPrivate := True;
        Continue;
      end;
      p := Pos('/', x);
      if p > 0 then
      begin
        if not StrToIp(Copy(x, 1, p - 1), lo) then
          Continue;
        pre := StrToIntDef(Copy(x, p + 1, 3), -1);
        if (pre < 0) or (pre > 32) then
          Continue;
        lo := lo and PrefixToMask(pre);
        hi := lo or not PrefixToMask(pre);
      end
      else
      begin
        p := Pos('-', x);
        if p > 0 then
        begin
          a := Copy(x, 1, p - 1);
          b := Copy(x, p + 1, MaxInt);
          if not StrToIp(a, lo) then
            Continue;
          if not StrToIp(b, hi) then
          begin
            { "10.0.0.10-20" }
            if StrToIntDef(b, -1) < 0 then
              Continue;
            hi := (lo and $FFFFFF00) or TIPv4(StrToInt(b) and 255);
          end;
        end
        else
        begin
          if not StrToIp(x, lo) then
            Continue;
          hi := lo;
        end;
      end;
      SetLength(FLo, Length(FLo) + 1);
      SetLength(FHi, Length(FHi) + 1);
      FLo[High(FLo)] := Min(lo, hi);
      FHi[High(FHi)] := Max(lo, hi);
    end;
  finally
    parts.Free;
  end;
end;

function TAllowList.Allowed(Ip: TIPv4): Boolean;
var
  i: Integer;
begin
  Result := FPrivate and (IsPrivateIp(Ip) or (Ip shr 24 = 127));
  if Result then
    Exit;
  for i := 0 to High(FLo) do
    if (Ip >= FLo[i]) and (Ip <= FHi[i]) then
      Exit(True);
end;

{ ---------- làm sạch chữ ---------- }

function ValidUtf8(const S: RawByteString): Boolean;
var
  i, n, k: Integer;
  c: Byte;
begin
  i := 1;
  while i <= Length(S) do
  begin
    c := Ord(S[i]);
    if c < $80 then
      n := 0
    else if c and $E0 = $C0 then
      n := 1
    else if c and $F0 = $E0 then
      n := 2
    else if c and $F8 = $F0 then
      n := 3
    else
      Exit(False);
    if i + n > Length(S) then
      Exit(False);
    for k := 1 to n do
      if Ord(S[i + k]) and $C0 <> $80 then
        Exit(False);
    Inc(i, n + 1);
  end;
  Result := True;
end;

function CleanText(const S: RawByteString): string;
var
  i: Integer;
  r: RawByteString;
begin
  r := TrimLeft(S);
  if Copy(r, 1, 3) = #$EF#$BB#$BF then
    Delete(r, 1, 3);
  for i := 1 to Length(r) do
    if (Ord(r[i]) < 32) and (r[i] <> #9) then
      r[i] := ' ';
  { không phải UTF-8 hợp lệ (thiết bị cũ gửi Latin-1) → giữ phần ASCII }
  if not ValidUtf8(r) then
    for i := 1 to Length(r) do
      if Ord(r[i]) > 127 then
        r[i] := '?';
  Result := Trim(r);
  if Length(Result) > 4000 then
    Result := Copy(Result, 1, 4000) + '…';
end;

function NewEvent(K: TLogKind): TLogEvent;
begin
  Result := Default(TLogEvent);
  Result.Kind := K;
  Result.When := Now;
  Result.Facility := -1;
  Result.Severity := -1;
end;

{ ---------- syslog ---------- }

const
  MONTHS: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');  {noi18n}

function IsMonth(const S: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to 12 do
    if SameText(S, MONTHS[i]) then
      Exit(True);
  Result := False;
end;

function NextToken(var S: string): string;
var
  p: Integer;
begin
  S := TrimLeft(S);
  p := Pos(' ', S);
  if p = 0 then
  begin
    Result := S;
    S := '';
  end
  else
  begin
    Result := Copy(S, 1, p - 1);
    S := Copy(S, p + 1, MaxInt);
  end;
end;

function ParseSyslog(const Raw: RawByteString; out E: TLogEvent): Boolean;
var
  r, tok, sd, rest: string;
  p, pri, i, depth: Integer;
  inq: Boolean;
begin
  E := NewEvent(lkSyslog);
  r := Raw;
  while (r <> '') and (r[Length(r)] in [#10, #13, #0]) do
    SetLength(r, Length(r) - 1);
  Result := Trim(r) <> '';
  if not Result then
    Exit;
  pri := 13;   // RFC 3164: không có PRI → user.notice
  if (r[1] = '<') then
  begin
    p := Pos('>', r);
    if (p > 2) and (p <= 5) then
    begin
      pri := StrToIntDef(Copy(r, 2, p - 2), -1);
      if (pri < 0) or (pri > 191) then
        pri := 13;
      r := Copy(r, p + 1, MaxInt);
    end;
  end;
  E.Facility := pri div 8;
  E.Severity := pri mod 8;
  if (Length(r) > 2) and (r[1] = '1') and (r[2] = ' ') then
  begin
    { RFC 5424: VERSION TIMESTAMP HOSTNAME APP-NAME PROCID MSGID STRUCTURED-DATA MSG }
    E.Ver := '5424';
    rest := Copy(r, 3, MaxInt);
    E.DevTime := NextToken(rest);
    E.Host := NextToken(rest);
    E.App := NextToken(rest);
    NextToken(rest);   // PROCID
    NextToken(rest);   // MSGID
    rest := TrimLeft(rest);
    sd := '';
    if (rest <> '') and (rest[1] = '-') then
      rest := Copy(rest, 2, MaxInt)
    else if (rest <> '') and (rest[1] = '[') then
    begin
      { phần dữ liệu có cấu trúc: [id k="v"]… – "]" trong ngoặc kép có thể thoát bằng \ }
      depth := 0;
      inq := False;
      i := 1;
      while i <= Length(rest) do
      begin
        if inq then
        begin
          if rest[i] = '\' then
            Inc(i)
          else if rest[i] = '"' then
            inq := False;
        end
        else if rest[i] = '"' then
          inq := True
        else if rest[i] = '[' then
          Inc(depth)
        else if rest[i] = ']' then
        begin
          Dec(depth);
          if (depth = 0) and ((i = Length(rest)) or (rest[i + 1] <> '[')) then
            Break;
        end;
        Inc(i);
      end;
      sd := Copy(rest, 1, i);
      rest := Copy(rest, i + 1, MaxInt);
      { phần tử chỉ mô tả độ tin cậy đồng hồ – không cần hiện }
      if (Copy(sd, 1, 13) = '[timeQuality ') and (Pos('][', sd) = 0) then   {noi18n}
        sd := '';
    end;
    if E.Host = '-' then
      E.Host := '';
    if E.App = '-' then
      E.App := '';
    if E.DevTime = '-' then
      E.DevTime := '';
    E.Msg := CleanText(rest);
    if sd <> '' then
      E.Msg := Trim(E.Msg + ' ' + CleanText(sd));
    Exit;
  end;
  { RFC 3164 / BSD và biến thể thiết bị: "Mmm dd hh:mm:ss HOST TAG[pid]: nội dung" }
  E.Ver := '3164';
  rest := r;
  tok := Copy(TrimLeft(rest), 1, 3);
  if IsMonth(tok) and (Length(TrimLeft(rest)) >= 15) then
  begin
    rest := TrimLeft(rest);
    E.DevTime := Copy(rest, 1, 15);
    rest := Copy(rest, 16, MaxInt);
    { năm / mili giây thêm của một số thiết bị: "2026 " hoặc ".123" }
    if (rest <> '') and (rest[1] = '.') then
      NextToken(rest);
    rest := TrimLeft(rest);
    if (Length(rest) > 5) and (Copy(rest, 1, 2) = '20') and (rest[5] = ' ') then
      rest := Copy(rest, 6, MaxInt);
    if (rest <> '') and (rest[1] = ':') then
      rest := Copy(rest, 2, MaxInt);
    { HOST (không có dấu ':' cuối và không bắt đầu bằng %) }
    tok := Copy(TrimLeft(rest), 1, Pos(' ', TrimLeft(rest) + ' ') - 1);
    if (tok <> '') and (tok[Length(tok)] <> ':') and (tok[1] <> '%') and (Pos('[', tok) = 0) then
    begin
      E.Host := tok;
      NextToken(rest);
    end;
  end
  else if (Length(TrimLeft(rest)) > 19) and (TrimLeft(rest)[5] = '-') and (TrimLeft(rest)[11] = 'T') then
  begin
    { dấu thời gian ISO không có VERSION }
    E.DevTime := NextToken(rest);
    tok := Copy(TrimLeft(rest), 1, Pos(' ', TrimLeft(rest) + ' ') - 1);
    if (tok <> '') and (tok[Length(tok)] <> ':') then
    begin
      E.Host := tok;
      NextToken(rest);
    end;
  end;
  rest := TrimLeft(rest);
  { TAG: chữ / số / _-./ tối đa 48 ký tự, có thể kèm [pid], kết thúc bằng ':' }
  p := Pos(':', rest);
  if (p > 1) and (p <= 49) then
  begin
    tok := Copy(rest, 1, p - 1);
    if (Pos(' ', tok) = 0) and (tok[1] <> '%') and (StrToIntDef(tok, -1) < 0) then
    begin
      i := Pos('[', tok);
      if i > 0 then
        tok := Copy(tok, 1, i - 1);
      E.App := tok;
      rest := Copy(rest, p + 1, MaxInt);
    end;
  end;
  E.Msg := CleanText(rest);
end;

function BuildSyslog5424(const Host, App, Msg: string; Sev: Integer): RawByteString;
begin
  Result := Format('<%d>1 %s %s %s %d - - %s', [16 * 8 + EnsureRange(Sev, 0, 7),  {noi18n}
    FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now), IfThen(Host = '', '-', Host), IfThen(App = '', '-', App),  {noi18n}
    GetProcessID, Msg]);
end;

{ ---------- BER / SNMP ---------- }

type
  TBer = record
    P: RawByteString;
    Pos, Stop: Integer;   // 1-based; Stop = vị trí cuối +1 của vùng đang đọc
  end;

function BerTL(var B: TBer; out Tag: Byte; out Len, ValStart: Integer): Boolean;
var
  n, i: Integer;
begin
  Result := False;
  Tag := 0;
  Len := 0;
  ValStart := 0;
  if B.Pos + 1 >= B.Stop then
    Exit;
  Tag := Ord(B.P[B.Pos]);
  Inc(B.Pos);
  n := Ord(B.P[B.Pos]);
  Inc(B.Pos);
  if n and $80 <> 0 then
  begin
    n := n and $7F;
    if (n = 0) or (n > 3) or (B.Pos + n > B.Stop) then
      Exit;
    Len := 0;
    for i := 1 to n do
    begin
      Len := (Len shl 8) or Ord(B.P[B.Pos]);
      Inc(B.Pos);
    end;
  end
  else
    Len := n;
  ValStart := B.Pos;
  Result := ValStart + Len <= B.Stop;
end;

function BerExpect(var B: TBer; Tag: Byte; out Len, ValStart: Integer): Boolean;
var
  t: Byte;
begin
  Result := BerTL(B, t, Len, ValStart) and (t = Tag);
end;

function BerIntVal(const P: RawByteString; Start, Len: Integer): Int64;
var
  i: Integer;
begin
  Result := 0;
  if Len = 0 then
    Exit;
  if Ord(P[Start]) and $80 <> 0 then
    Result := -1;
  for i := 0 to Min(Len, 8) - 1 do
    Result := (Result shl 8) or Ord(P[Start + i]);
end;

function BerUIntVal(const P: RawByteString; Start, Len: Integer): QWord;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to Min(Len, 9) - 1 do
    Result := (Result shl 8) or Ord(P[Start + i]);
end;

function BerReadInt(var B: TBer; out V: Int64): Boolean;
var
  l, vs: Integer;
begin
  V := 0;
  Result := BerExpect(B, $02, l, vs);
  if Result then
  begin
    V := BerIntVal(B.P, vs, l);
    B.Pos := vs + l;
  end;
end;

function BerReadOctets(var B: TBer; out V: RawByteString; out Start: Integer): Boolean;
var
  l: Integer;
begin
  V := '';
  Result := BerExpect(B, $04, l, Start);
  if Result then
  begin
    V := Copy(B.P, Start, l);
    B.Pos := Start + l;
  end;
end;

function OidText(const P: RawByteString; Start, Len: Integer): string;
var
  i: Integer;
  v: QWord;
begin
  Result := '';
  if Len <= 0 then
    Exit;
  v := Ord(P[Start]);
  Result := IntToStr(Min(v div 40, 2)) + '.' + IntToStr(v - QWord(Min(v div 40, 2)) * 40);
  v := 0;
  for i := Start + 1 to Start + Len - 1 do
  begin
    v := (v shl 7) or (Ord(P[i]) and $7F);
    if Ord(P[i]) and $80 = 0 then
    begin
      Result := Result + '.' + IntToStr(v);
      v := 0;
    end;
  end;
end;

function Printable(const S: RawByteString): Boolean;
var
  i: Integer;
begin
  for i := 1 to Length(S) do
    if (Ord(S[i]) < 32) and not (S[i] in [#9, #10, #13]) then
      Exit(False);
  Result := True;
end;

function BerValueText(const P: RawByteString; Tag: Byte; Start, Len: Integer): string;
var
  v: RawByteString;
  i: Integer;
begin
  case Tag of
    $02: Result := IntToStr(BerIntVal(P, Start, Len));
    $04:
      begin
        v := Copy(P, Start, Len);
        if (v <> '') and (v[Length(v)] = #0) then
          SetLength(v, Length(v) - 1);
        if Printable(v) then
          Result := CleanText(v)
        else
        begin
          Result := '';
          for i := 1 to Min(Length(v), 64) do
            Result := Result + IfThen(i > 1, ':', '') + IntToHex(Ord(v[i]), 2);
        end;
      end;
    $05: Result := 'null';                          {noi18n}
    $06: Result := OidText(P, Start, Len);
    $40:
      if Len = 4 then
        Result := Format('%d.%d.%d.%d', [Ord(P[Start]), Ord(P[Start + 1]), Ord(P[Start + 2]), Ord(P[Start + 3])])
      else
        Result := '?';
    $41, $42, $46, $47: Result := IntToStr(BerUIntVal(P, Start, Len));
    $43: Result := IntToStr(BerUIntVal(P, Start, Len) div 100) + 's';   {noi18n}
    $80: Result := 'noSuchObject';                  {noi18n}
    $81: Result := 'noSuchInstance';                {noi18n}
    $82: Result := 'endOfMibView';                  {noi18n}
  else
    Result := '[' + IntToHex(Tag, 2) + ']';
  end;
end;

function TrapNameOf(const Oid: string): string;
begin
  case Oid of
    '1.3.6.1.6.3.1.1.5.1': Result := 'coldStart';                {noi18n}
    '1.3.6.1.6.3.1.1.5.2': Result := 'warmStart';                {noi18n}
    '1.3.6.1.6.3.1.1.5.3': Result := 'linkDown';                 {noi18n}
    '1.3.6.1.6.3.1.1.5.4': Result := 'linkUp';                   {noi18n}
    '1.3.6.1.6.3.1.1.5.5': Result := 'authenticationFailure';    {noi18n}
    '1.3.6.1.6.3.1.1.5.6': Result := 'egpNeighborLoss';          {noi18n}
    '1.3.6.1.2.1.17.0.1': Result := 'newRoot';                   {noi18n}
    '1.3.6.1.2.1.17.0.2': Result := 'topologyChange';            {noi18n}
    '1.3.6.1.2.1.33.2.1': Result := 'upsTrapOnBattery';          {noi18n}
    '1.3.6.1.2.1.33.2.2': Result := 'upsTrapTestCompleted';      {noi18n}
    '1.3.6.1.2.1.33.2.3': Result := 'upsTrapAlarmEntryAdded';    {noi18n}
    '1.3.6.1.2.1.33.2.4': Result := 'upsTrapAlarmEntryRemoved';  {noi18n}
    '1.3.6.1.2.1.47.2.0.1': Result := 'entConfigChange';         {noi18n}
    '1.3.6.1.2.1.14.16.2.2': Result := 'ospfNbrStateChange';     {noi18n}
    '1.3.6.1.2.1.15.7.2': Result := 'bgpBackwardTransition';     {noi18n}
    OID_TEST: Result := 'tNetKitTest';                           {noi18n}
  else
    Result := '';
  end;
end;

function VarNameOf(const Oid: string): string;
const
  PREF: array[0..13, 0..1] of string = (                                {noi18n}
    ('1.3.6.1.2.1.2.2.1.1.', 'ifIndex.'), ('1.3.6.1.2.1.2.2.1.2.', 'ifDescr.'),          {noi18n}
    ('1.3.6.1.2.1.2.2.1.7.', 'ifAdminStatus.'), ('1.3.6.1.2.1.2.2.1.8.', 'ifOperStatus.'), {noi18n}
    ('1.3.6.1.2.1.31.1.1.1.1.', 'ifName.'), ('1.3.6.1.2.1.31.1.1.1.18.', 'ifAlias.'),     {noi18n}
    ('1.3.6.1.2.1.1.5.', 'sysName.'), ('1.3.6.1.2.1.1.1.', 'sysDescr.'),                  {noi18n}
    ('1.3.6.1.2.1.1.6.', 'sysLocation.'), ('1.3.6.1.6.3.1.1.4.3.', 'snmpTrapEnterprise.'), {noi18n}
    ('1.3.6.1.6.3.18.1.3.', 'snmpTrapAddress.'), ('1.3.6.1.6.3.18.1.4.', 'snmpTrapCommunity.'), {noi18n}
    ('1.3.6.1.2.1.33.1.2.3.', 'upsEstimatedMinutesRemaining.'),                            {noi18n}
    ('1.3.6.1.4.1.32473.1.1.', 'tNetKitMessage.'));                                         {noi18n}
var
  i: Integer;
begin
  for i := 0 to High(PREF) do
    if Copy(Oid, 1, Length(PREF[i, 0])) = PREF[i, 0] then
      Exit(PREF[i, 1] + Copy(Oid, Length(PREF[i, 0]) + 1, MaxInt));
  Result := Oid;
end;

{ đọc danh sách varbind ở vị trí hiện tại; trả TrapOid (v2) và chữ mô tả }
function ReadVarbinds(var B: TBer; out TrapOid, Text: string): Boolean;
var
  l, vs, ol, os, vl, vvs, stop, inner: Integer;
  t: Byte;
  oid, val, name: string;
  sub: TBer;
begin
  TrapOid := '';
  Text := '';
  Result := BerExpect(B, $30, l, vs);
  if not Result then
    Exit;
  stop := vs + l;
  B.Pos := vs;
  while B.Pos < stop do
  begin
    if not BerExpect(B, $30, l, vs) then
      Exit(False);
    inner := vs + l;
    sub := B;
    sub.Pos := vs;
    sub.Stop := inner;
    if not BerExpect(sub, $06, ol, os) then
      Exit(False);
    oid := OidText(B.P, os, ol);
    sub.Pos := os + ol;
    if not BerTL(sub, t, vl, vvs) then
      Exit(False);
    val := BerValueText(B.P, t, vvs, vl);
    B.Pos := inner;
    if oid = OID_SYSUPTIME then
      Continue;
    if oid = OID_TRAPOID then
    begin
      TrapOid := val;
      Continue;
    end;
    name := VarNameOf(oid);
    if Length(Text) < 3000 then
      Text := Text + IfThen(Text <> '', ' · ', '') + name + '=' + val;
  end;
end;

function SnmpResultText(R: TSnmpResult): string;
begin
  case R of
    srOk: Result := 'ok';                                                    {noi18n}
    srBadPacket: Result := _('gói SNMP hỏng');
    srNotTrap: Result := _('không phải trap / inform');
    srBadCommunity: Result := _('community không có trong danh sách');
    srUnknownUser: Result := _('người dùng SNMPv3 chưa khai báo');
    srAuthFail: Result := _('sai mật khẩu xác thực SNMPv3');
    srDecryptFail: Result := _('không giải mã được (sai mật khẩu mã hoá / gói không mã hoá)');
    srTimeWindow: Result := _('gói cũ / phát lại (ngoài cửa sổ thời gian)');
    srUnsupported: Result := _('chưa hỗ trợ');
  else
    Result := '';
  end;
end;

{ đọc PDU trap (v1 A4 · v2 A7 · inform A6) ở vị trí hiện tại }
function ReadTrapPdu(var B: TBer; var E: TLogEvent; out PduTag: Byte; out PduPos: Integer): TSnmpResult;
var
  l, vs, ol, os, al, avs: Integer;
  t: Byte;
  ent, agent, oid, txt: string;
  gen, spec, tmp: Int64;
begin
  Result := srBadPacket;
  PduPos := B.Pos;
  if not BerTL(B, PduTag, l, vs) then
    Exit;
  B.Stop := Min(B.Stop, vs + l);
  B.Pos := vs;
  case PduTag of
    $A4:
      begin
        if not BerExpect(B, $06, ol, os) then
          Exit;
        ent := OidText(B.P, os, ol);
        B.Pos := os + ol;
        if not BerTL(B, t, al, avs) then
          Exit;
        agent := BerValueText(B.P, t, avs, al);
        B.Pos := avs + al;
        if not BerReadInt(B, gen) or not BerReadInt(B, spec) then
          Exit;
        if not BerTL(B, t, al, avs) then   // time-stamp
          Exit;
        B.Pos := avs + al;
        if not ReadVarbinds(B, oid, txt) then
          Exit;
        { RFC 3584: trap v1 → OID kiểu v2 }
        if (gen >= 0) and (gen <= 5) then
          oid := '1.3.6.1.6.3.1.1.5.' + IntToStr(gen + 1)
        else
          oid := ent + '.0.' + IntToStr(spec);
        E.TrapOid := oid;
        if (agent <> '') and (agent <> '0.0.0.0') then
          txt := 'agent=' + agent + IfThen(txt <> '', ' · ' + txt, '');   {noi18n}
        E.Msg := txt;
        Result := srOk;
      end;
    $A6, $A7:
      begin
        if not BerReadInt(B, tmp) or not BerReadInt(B, tmp) or not BerReadInt(B, tmp) then
          Exit;
        if not ReadVarbinds(B, oid, txt) then
          Exit;
        E.TrapOid := oid;
        E.Msg := txt;
        Result := srOk;
      end;
  else
    Result := srNotTrap;
  end;
  if Result = srOk then
  begin
    E.TrapName := TrapNameOf(E.TrapOid);
    if E.TrapName = '' then
      E.TrapName := E.TrapOid;
    case E.TrapName of
      'linkDown', 'egpNeighborLoss', 'upsTrapOnBattery', 'bgpBackwardTransition': E.Severity := 3;  {noi18n}
      'coldStart', 'authenticationFailure', 'topologyChange', 'newRoot', 'upsTrapAlarmEntryAdded': E.Severity := 4;  {noi18n}
    else
      E.Severity := 5;
    end;
  end;
end;

function ParseV3Users(const Lines: string; out Err: string): TV3UserArray;
var
  sl, f: TStringList;
  i: Integer;
  u: TV3User;
begin
  Result := nil;
  Err := '';
  sl := TStringList.Create;
  f := TStringList.Create;
  try
    sl.Text := StringReplace(Lines, '|', LineEnding, [rfReplaceAll]);
    for i := 0 to sl.Count - 1 do
    begin
      if Trim(sl[i]) = '' then
        Continue;
      f.Clear;
      f.StrictDelimiter := True;
      f.Delimiter := ';';
      f.DelimitedText := Trim(sl[i]);
      while f.Count < 5 do
        f.Add('');
      u := Default(TV3User);
      u.Name := Trim(f[0]);
      if (u.Name = '') or not ParseAuthProto(f[1], u.Auth) or not ParsePrivProto(f[3], u.Priv) then
      begin
        Err := Err + Format(_('Dòng %d: sai định dạng (người dùng;SHA|SHA-256;mật khẩu;AES|none;mật khẩu mã hoá)'), [i + 1]) + LineEnding;
        Continue;
      end;
      if (u.Auth <> apNone) and (Length(f[2]) < 8) then
      begin
        Err := Err + Format(_('Dòng %d: mật khẩu xác thực SNMPv3 phải từ 8 ký tự'), [i + 1]) + LineEnding;
        Continue;
      end;
      if (u.Priv <> ppNone) and ((u.Auth = apNone) or (Length(f[4]) < 8)) then
      begin
        Err := Err + Format(_('Dòng %d: mã hoá cần có xác thực và mật khẩu mã hoá từ 8 ký tự'), [i + 1]) + LineEnding;
        Continue;
      end;
      if u.Auth <> apNone then
        u.AuthKu := PasswordToKey(u.Auth, f[2]);
      if u.Priv <> ppNone then
        u.PrivKu := PasswordToKey(u.Auth, f[4]);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := u;
    end;
  finally
    f.Free;
    sl.Free;
  end;
  Err := Trim(Err);
end;

function ParseSnmpTrap(const Pkt: RawByteString; Communities: TStrings; const Users: TV3UserArray; KeyCache: TStrings;
  out E: TLogEvent; out Reply: RawByteString; out EngineUser: string; out Boots, Time: Int64): TSnmpResult;
var
  b, sp: TBer;
  l, vs, sl, svs, aps, i, ui, pduPos: Integer;
  ver, tmp: Int64;
  comm, flags, spRaw, engine, user, authP, privP, data, calc, akey, pkey, plain, iv, ck: RawByteString;
  pduTag: Byte;
begin
  E := NewEvent(lkTrap);
  Reply := '';
  EngineUser := '';
  Boots := 0;
  Time := 0;
  Result := srBadPacket;
  b.P := Pkt;
  b.Pos := 1;
  b.Stop := Length(Pkt) + 1;
  if not BerExpect(b, $30, l, vs) then
    Exit;
  b.Stop := vs + l;
  if not BerReadInt(b, ver) then
    Exit;
  if (ver = 0) or (ver = 1) then
  begin
    if ver = 0 then
      E.Ver := 'v1'
    else
      E.Ver := 'v2c';
    if not BerReadOctets(b, comm, i) then
      Exit;
    if (Communities <> nil) and (Communities.Count > 0) and (Communities.IndexOf(comm) < 0) then
    begin
      E.Msg := 'community';   {noi18n}
      Exit(srBadCommunity);
    end;
    Result := ReadTrapPdu(b, E, pduTag, pduPos);
    if (Result = srOk) and (pduTag = $A6) then
    begin
      { inform v2c: trả Response-PDU – cùng nội dung, đổi thẻ PDU A6 → A2 (cùng độ dài) }
      Reply := Pkt;
      Reply[pduPos] := #$A2;
    end;
    Exit;
  end;
  if ver <> 3 then
    Exit(srUnsupported);
  E.Ver := 'v3';
  { msgGlobalData }
  if not BerExpect(b, $30, l, vs) then
    Exit;
  sp := b;
  sp.Pos := vs;
  sp.Stop := vs + l;
  if not BerReadInt(sp, tmp) or not BerReadInt(sp, tmp) or not BerReadOctets(sp, flags, i) or not BerReadInt(sp, tmp) then
    Exit;
  if (flags = '') or (tmp <> 3) then
    Exit(srUnsupported);
  b.Pos := vs + l;
  { msgSecurityParameters: OCTET STRING chứa SEQUENCE USM }
  if not BerExpect(b, $04, sl, svs) then
    Exit;
  spRaw := '';
  sp := b;
  sp.Pos := svs;
  sp.Stop := svs + sl;
  if not BerExpect(sp, $30, l, vs) then
    Exit;
  sp.Stop := vs + l;
  if not BerReadOctets(sp, engine, i) or not BerReadInt(sp, Boots) or not BerReadInt(sp, Time) or
    not BerReadOctets(sp, user, i) or not BerReadOctets(sp, authP, aps) or not BerReadOctets(sp, privP, i) then
    Exit;
  b.Pos := svs + sl;
  EngineUser := HexOf(engine) + '|' + user;
  ui := -1;
  for i := 0 to High(Users) do
    if Users[i].Name = user then
    begin
      ui := i;
      Break;
    end;
  if ui < 0 then
  begin
    E.Msg := 'user=' + CleanText(user);   {noi18n}
    Exit(srUnknownUser);
  end;
  { khoá localize theo engineID của thiết bị gửi (bộ đệm) }
  akey := '';
  pkey := '';
  ck := KeyCache.Values[EngineUser];
  if ck <> '' then
  begin
    akey := Copy(ck, 1, Pos('/', ck) - 1);
    pkey := Copy(ck, Pos('/', ck) + 1, MaxInt);
  end
  else
  begin
    if Users[ui].Auth <> apNone then
      akey := HexOf(LocalizeKey(Users[ui].Auth, Users[ui].AuthKu, engine));
    if Users[ui].Priv <> ppNone then
      pkey := HexOf(LocalizeKey(Users[ui].Auth, Users[ui].PrivKu, engine));
    KeyCache.Values[EngineUser] := akey + '/' + pkey;
  end;
  if (Ord(flags[1]) and 1 <> 0) or (Users[ui].Auth <> apNone) then
  begin
    { người dùng có xác thực thì gói bắt buộc có xác thực (không cho hạ cấp) }
    if (Ord(flags[1]) and 1 = 0) or (Users[ui].Auth = apNone) or (Length(authP) <> AuthLen(Users[ui].Auth)) then
      Exit(srAuthFail);
    data := Pkt;
    for i := 0 to Length(authP) - 1 do
      data[aps + i] := #0;
    SetLength(calc, Length(akey) div 2);
    for i := 1 to Length(calc) do
      calc[i] := AnsiChar(StrToInt('$' + Copy(akey, i * 2 - 1, 2)));
    calc := Copy(Hmac(Users[ui].Auth, calc, data), 1, AuthLen(Users[ui].Auth));
    if calc <> authP then
      Exit(srAuthFail);
  end;
  { msgData }
  if Ord(flags[1]) and 2 <> 0 then
  begin
    if (Users[ui].Priv = ppNone) or (Length(privP) <> 8) then
      Exit(srDecryptFail);
    if not BerExpect(b, $04, l, vs) then
      Exit;
    SetLength(calc, Length(pkey) div 2);
    for i := 1 to Length(calc) do
      calc[i] := AnsiChar(StrToInt('$' + Copy(pkey, i * 2 - 1, 2)));
    iv := AnsiChar(Boots shr 24) + AnsiChar(Boots shr 16) + AnsiChar(Boots shr 8) + AnsiChar(Boots) +
      AnsiChar(Time shr 24) + AnsiChar(Time shr 16) + AnsiChar(Time shr 8) + AnsiChar(Time) + privP;
    plain := AesCfbDecrypt(Copy(calc, 1, 16), iv, Copy(Pkt, vs, l));
    if (plain = '') or (plain[1] <> #$30) then
      Exit(srDecryptFail);
    b.P := plain;
    b.Pos := 1;
    b.Stop := Length(plain) + 1;
  end
  else if Users[ui].Priv <> ppNone then
    Exit(srDecryptFail);   // người dùng yêu cầu mã hoá mà gói không mã hoá
  { ScopedPDU: SEQUENCE (contextEngineID, contextName, PDU) }
  if not BerExpect(b, $30, l, vs) then
  begin
    if Ord(flags[1]) and 2 <> 0 then
      Result := srDecryptFail;
    Exit;
  end;
  b.Stop := Min(b.Stop, vs + l);
  if not BerReadOctets(b, comm, i) or not BerReadOctets(b, comm, i) then
    Exit;
  Result := ReadTrapPdu(b, E, pduTag, pduPos);
  if (Result = srOk) and (pduTag = $A6) then
    E.Msg := E.Msg + IfThen(E.Msg <> '', ' · ', '') + _('(inform v3: chưa gửi xác nhận)');
  E.Host := CleanText(user);
end;

{ ---------- quy tắc ---------- }

type
  TRule = class
    Id: string;
    Level: Integer;
    Rx: TRegExpr;
    Oids: TStringList;
    Plain: string;     // từ khoá người dùng (chữ thường)
    destructor Destroy; override;
  end;

destructor TRule.Destroy;
begin
  Rx.Free;
  Oids.Free;
  inherited Destroy;
end;

constructor TLogRules.Create(const Watch, Mute: string);
begin
  FList := TList.Create;
  FMute := TList.Create;
  FWatch := TList.Create;
  AddOid('linkdown', '1.3.6.1.6.3.1.1.5.3', 1);                                         {noi18n}
  AddOid('linkup', '1.3.6.1.6.3.1.1.5.4', 0);                                           {noi18n}
  AddOid('restart', '1.3.6.1.6.3.1.1.5.1,1.3.6.1.6.3.1.1.5.2', 1);                      {noi18n}
  AddOid('snmpauth', '1.3.6.1.6.3.1.1.5.5', 1);                                         {noi18n}
  AddOid('stp', '1.3.6.1.2.1.17.0.1,1.3.6.1.2.1.17.0.2', 1);                            {noi18n}
  AddOid('ups', '1.3.6.1.2.1.33.2.1,1.3.6.1.2.1.33.2.3', 2);                            {noi18n}
  AddOid('config', '1.3.6.1.2.1.47.2.0.1', 0);                                          {noi18n}
  AddOid('routing', '1.3.6.1.6.3.1.1.5.6,1.3.6.1.2.1.15.7.2', 2);                       {noi18n}
  AddOid('test', OID_TEST, 0);                                                          {noi18n}
  AddRx('loop', 'loop[ -]?(detected|protection|guard)|broadcast storm|storm[- ]?control|mac[- ]?(address )?flap|flapping between port|is flapping between', 2);  {noi18n}
  AddRx('hardware', '(power[- ]?supply|psu|\bfan\b|temperature|overheat|thermal).{0,40}(fail|fault|error|alarm|high|critical|abnormal|removed|not present)', 2);  {noi18n}
  AddRx('storage', '(raid|disk|drive|volume|smart|hdd|ssd).{0,40}(fail|degrad|crash|bad sector|error|rebuild)', 2);  {noi18n}
  AddRx('dhcp', 'dhcp.{0,60}(no (free|available)|pool.{0,20}(exhaust|full|depleted)|exhaust|no more address)|scope .{0,60}percent full|address pool.{0,20}(exhaust|full|depleted)|pool exhausted|no free leases', 2);  {noi18n}
  AddRx('ups', '(on battery|utility power (fail|lost)|power (outage|failure)|ups.{0,30}(battery|alarm|overload))', 2);  {noi18n}
  AddRx('linkdown', '(%LINK-\d-UPDOWN|%LINEPROTO-\d-UPDOWN).{0,120}\bdown\b|link (is |status )?down|interface .{0,60}(down|disconnected)|port .{0,40}(link )?down|carrier lost|cable unplugged', 1);  {noi18n}
  AddRx('linkup', '(%LINK-\d-UPDOWN|%LINEPROTO-\d-UPDOWN).{0,120}\bup\b|link (is |status )?up\b', 0);  {noi18n}
  AddRx('authfail', 'fail(ed|ure)?[ _-]?(password|login|logon|auth)|authentication fail|invalid (user|password|login)|login (failed|failure|incorrect)|bad password|%SEC_LOGIN-\d-LOGIN_FAILED|access denied for user', 1);  {noi18n}
  AddRx('restart', '%SYS-\d-RESTART|cold ?start|warm ?start|system (restart|reboot|boot(ed)? up)|rebooting|reload requested|watchdog reset', 1);  {noi18n}
  AddRx('stp', 'topology change|\btcn\b|spanning[- ]?tree.{0,40}(change|block|root)|%SPANTREE', 1);  {noi18n}
  AddRx('ipconflict', 'duplicate (ip|address)|ip (address )?conflict|address conflict|%IP-\d-DUPADDR|arp.{0,20}conflict', 1);  {noi18n}
  AddRx('vpn', '(vpn|ipsec|ike|tunnel|wireguard|openvpn).{0,60}(down|fail|lost|expired|timeout|disconnect)', 1);  {noi18n}
  AddRx('routing', '(bgp|ospf|eigrp).{0,60}(down|neighbor (lost|down)|adjacency.{0,20}down|backward|hold time expired)', 2);  {noi18n}
  AddRx('config', '%SYS-\d-CONFIG|configured from|config(uration)? (changed|saved|modified)|running-config', 0);  {noi18n}
  AddUser(FWatch, Watch);
  AddUser(FMute, Mute);
end;

destructor TLogRules.Destroy;
var
  i: Integer;
begin
  for i := 0 to FList.Count - 1 do
    TObject(FList[i]).Free;
  for i := 0 to FMute.Count - 1 do
    TObject(FMute[i]).Free;
  for i := 0 to FWatch.Count - 1 do
    TObject(FWatch[i]).Free;
  FList.Free;
  FMute.Free;
  FWatch.Free;
  inherited Destroy;
end;

procedure TLogRules.AddRx(const Id, Rx: string; Level: Integer);
var
  r: TRule;
begin
  r := TRule.Create;
  r.Id := Id;
  r.Level := Level;
  r.Rx := TRegExpr.Create(Rx);
  r.Rx.ModifierI := True;
  FList.Add(r);
end;

procedure TLogRules.AddOid(const Id, Oids: string; Level: Integer);
var
  r: TRule;
begin
  r := TRule.Create;
  r.Id := Id;
  r.Level := Level;
  r.Oids := TStringList.Create;
  r.Oids.CommaText := Oids;
  FList.Add(r);
end;

procedure TLogRules.AddUser(L: TList; const Lines: string);
var
  sl: TStringList;
  i: Integer;
  x: string;
  r: TRule;
begin
  sl := TStringList.Create;
  try
    sl.Text := Lines;
    for i := 0 to sl.Count - 1 do
    begin
      x := Trim(sl[i]);
      if x = '' then
        Continue;
      r := TRule.Create;
      r.Level := 1;
      if (Length(x) > 2) and (x[1] = '/') and (x[Length(x)] = '/') then
      begin
        r.Rx := TRegExpr.Create(Copy(x, 2, Length(x) - 2));
        r.Rx.ModifierI := True;
        try
          r.Rx.Compile;
        except
          FreeAndNil(r.Rx);
          r.Plain := LowerCase(x);
        end;
      end
      else
        r.Plain := LowerCase(x);
      L.Add(r);
    end;
  finally
    sl.Free;
  end;
end;

function RuleHit(R: TRule; const Txt, LowTxt, Oid: string): Boolean;
begin
  Result := False;
  if R.Oids <> nil then
    Result := (Oid <> '') and (R.Oids.IndexOf(Oid) >= 0)
  else if R.Rx <> nil then
  begin
    try
      Result := R.Rx.Exec(Txt);
    except
      Result := False;
    end;
  end
  else if R.Plain <> '' then
    Result := Pos(R.Plain, LowTxt) > 0;
end;

procedure TLogRules.Classify(var E: TLogEvent);
var
  txt, low: string;
  i: Integer;
  r: TRule;
begin
  E.Rule := '';
  E.Level := 0;
  E.Muted := False;
  txt := E.App + ' ' + E.TrapName + ' ' + E.Msg;
  low := LowerCase(txt);
  for i := 0 to FMute.Count - 1 do
    if RuleHit(TRule(FMute[i]), txt, low, '') then
    begin
      E.Rule := 'mute';   {noi18n}
      E.Muted := True;
      Exit;
    end;
  for i := 0 to FList.Count - 1 do
  begin
    r := TRule(FList[i]);
    if RuleHit(r, txt, low, E.TrapOid) then
    begin
      E.Rule := r.Id;
      E.Level := r.Level;
      Break;
    end;
  end;
  if E.Rule = '' then
    for i := 0 to FWatch.Count - 1 do
      if RuleHit(TRule(FWatch[i]), txt, low, '') then
      begin
        E.Rule := 'watch';   {noi18n}
        E.Level := 1;
        Break;
      end;
  { mức syslog emerg / alert / crit luôn là Nghiêm trọng }
  if (E.Severity >= 0) and (E.Severity <= 2) then
  begin
    if E.Rule = '' then
      E.Rule := 'crit';   {noi18n}
    E.Level := 2;
  end;
end;

{ ---------- tệp lưu ---------- }

function LogDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'logs';   {noi18n}
end;

function DayFile(D: TDateTime): string;
begin
  Result := IncludeTrailingPathDelimiter(LogDir) + 'devlog-' + FormatDateTime('yyyy"-"mm"-"dd', D) + '.jsonl';  {noi18n}
end;

function EventToJson(const E: TLogEvent): string;
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('t', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', E.When));   {noi18n}
    o.Add('src', E.Src);                         {noi18n}
    if E.Kind = lkTrap then
      o.Add('k', 'trap')                         {noi18n}
    else
      o.Add('k', 'syslog');                      {noi18n}
    o.Add('v', E.Ver);                           {noi18n}
    if E.Facility >= 0 then
      o.Add('fac', E.Facility);                  {noi18n}
    o.Add('sev', E.Severity);                    {noi18n}
    if E.DevTime <> '' then
      o.Add('dt', E.DevTime);                    {noi18n}
    if E.Host <> '' then
      o.Add('host', E.Host);                     {noi18n}
    if E.App <> '' then
      o.Add('app', E.App);                       {noi18n}
    if E.TrapOid <> '' then
    begin
      o.Add('oid', E.TrapOid);                   {noi18n}
      o.Add('trap', E.TrapName);                 {noi18n}
    end;
    o.Add('msg', E.Msg);                         {noi18n}
    if E.Rule <> '' then
      o.Add('rule', E.Rule);                     {noi18n}
    o.Add('lvl', E.Level);                       {noi18n}
    if E.Alerted then
      o.Add('alert', True);                      {noi18n}
    if E.DevName <> '' then
      o.Add('name', E.DevName);                  {noi18n}
    Result := o.AsJSON;
  finally
    o.Free;
  end;
end;

function JsonToEvent(const Line: string; out E: TLogEvent): Boolean;
var
  d: TJSONData;
  o: TJSONObject;
  t: string;
begin
  Result := False;
  E := NewEvent(lkSyslog);
  try
    d := GetJSON(Line);
  except
    Exit;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    o := TJSONObject(d);
    t := o.Get('t', '');
    if Length(t) >= 19 then
      E.When := EncodeDateTime(StrToIntDef(Copy(t, 1, 4), 2000), StrToIntDef(Copy(t, 6, 2), 1),
        StrToIntDef(Copy(t, 9, 2), 1), StrToIntDef(Copy(t, 12, 2), 0), StrToIntDef(Copy(t, 15, 2), 0),
        StrToIntDef(Copy(t, 18, 2), 0), 0);
    E.Src := o.Get('src', '');
    if o.Get('k', '') = 'trap' then   {noi18n}
      E.Kind := lkTrap;
    E.Ver := o.Get('v', '');
    E.Facility := o.Get('fac', -1);
    E.Severity := o.Get('sev', -1);
    E.DevTime := o.Get('dt', '');
    E.Host := o.Get('host', '');
    E.App := o.Get('app', '');
    E.TrapOid := o.Get('oid', '');
    E.TrapName := o.Get('trap', '');
    E.Msg := o.Get('msg', '');
    E.Rule := o.Get('rule', '');
    E.Level := o.Get('lvl', 0);
    E.Alerted := o.Get('alert', False);
    E.DevName := o.Get('name', '');
    E.Muted := E.Rule = 'mute';   {noi18n}
    Result := True;
  finally
    d.Free;
  end;
end;

function EventLine(const E: TLogEvent): string;
var
  what: string;
begin
  if E.Kind = lkTrap then
    what := 'trap ' + E.Ver + '  ' + E.TrapName + IfThen(E.Msg <> '', '  ' + E.Msg, '')   {noi18n}
  else
    what := 'syslog ' + SevName(E.Severity) + '  ' + IfThen(E.Host <> '', E.Host + ' ', '') +   {noi18n}
      IfThen(E.App <> '', E.App + ': ', '') + E.Msg;
  Result := FormatDateTime('yyyy"-"mm"-"dd hh":"nn":"ss', E.When) + '  ' + PadRight(E.Src, 15) + '  ' +
    IfThen(E.Rule <> '', '[' + E.Rule + '] ', '') + what;
end;

function DefaultFilter: TLogFilter;
begin
  Result := Default(TLogFilter);
  Result.Kind := -1;
  Result.Days := 7;
  Result.Max := 500;
end;

function EventMatches(const E: TLogEvent; const F: TLogFilter): Boolean;
var
  low: string;
begin
  Result := False;
  if (F.Kind >= 0) and (Ord(E.Kind) <> F.Kind) then
    Exit;
  if E.Level < F.MinLevel then
    Exit;
  if (F.Src <> '') and (E.Src <> F.Src) then
    Exit;
  if F.Text <> '' then
  begin
    low := LowerCase(E.Src + ' ' + E.DevName + ' ' + E.Host + ' ' + E.App + ' ' + E.TrapName + ' ' + E.Msg + ' ' +
      E.Rule + ' ' + SevName(E.Severity));
    if Pos(LowerCase(F.Text), low) = 0 then
      Exit;
  end;
  Result := True;
end;

function ReadLogs(const F: TLogFilter): TLogEventArray;
var
  d, i, n, mx: Integer;
  fn: string;
  sl: TStringList;
  e: TLogEvent;
begin
  Result := nil;
  n := 0;
  mx := Max(1, F.Max);
  SetLength(Result, Min(mx, 4096));
  sl := TStringList.Create;
  try
    for d := 0 to Max(1, F.Days) - 1 do
    begin
      fn := DayFile(Date - d);
      if not FileExists(fn) then
        Continue;
      try
        sl.LoadFromFile(fn);
      except
        Continue;
      end;
      for i := sl.Count - 1 downto 0 do
      begin
        if not JsonToEvent(sl[i], e) then
          Continue;
        if not EventMatches(e, F) then
          Continue;
        if n >= Length(Result) then
          SetLength(Result, Min(mx, Length(Result) * 2));
        Result[n] := e;
        Inc(n);
        if n >= mx then
          Break;
      end;
      if n >= mx then
        Break;
    end;
  finally
    sl.Free;
  end;
  SetLength(Result, n);
end;

procedure CleanupLogs(KeepDays, MaxMB: Integer);
var
  sr: TSearchRec;
  files: TStringList;
  total: Int64;
  i: Integer;
  cut: string;
begin
  files := TStringList.Create;
  try
    files.Sorted := True;
    if FindFirst(IncludeTrailingPathDelimiter(LogDir) + 'devlog-*.jsonl', faAnyFile, sr) = 0 then   {noi18n}
    begin
      repeat
        files.AddObject(sr.Name, TObject(PtrInt(sr.Size)));
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    cut := 'devlog-' + FormatDateTime('yyyy"-"mm"-"dd', Date - Max(1, KeepDays) + 1);   {noi18n}
    total := 0;
    for i := 0 to files.Count - 1 do
      Inc(total, PtrInt(files.Objects[i]));
    for i := 0 to files.Count - 1 do
    begin
      { giữ tệp hôm nay; xoá tệp quá hạn, rồi xoá tệp cũ nhất tới khi dưới giới hạn dung lượng }
      if i = files.Count - 1 then
        Break;
      if (files[i] < cut) or (total > Int64(Max(10, MaxMB)) * 1048576) then
      begin
        if DeleteFile(IncludeTrailingPathDelimiter(LogDir) + files[i]) then
          Dec(total, PtrInt(files.Objects[i]));
      end;
    end;
  finally
    files.Free;
  end;
end;

{ ---------- gửi cảnh báo ở luồng riêng (curl có thể chậm) ---------- }

type
  TLogSendThread = class(TThread)
  private
    FAlerts: TAlertArray;
  protected
    procedure Execute; override;
  public
    constructor Create(const A: TAlertArray);
  end;

constructor TLogSendThread.Create(const A: TAlertArray);
begin
  FAlerts := Copy(A);
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TLogSendThread.Execute;
var
  err: string;
begin
  try
    SendAlerts(FAlerts, _('Nhật ký thiết bị'), Store.Settings, err);
  except
  end;
end;

{ ---------- máy chủ ---------- }

constructor TLogServer.Create(S: TSettings; ADemo: Boolean);
var
  err: string;
  sl: TStringList;
  i: Integer;
begin
  FCs := TCriticalSection.Create;
  SetLength(FRing, MAX_RING);
  FDemo := ADemo;
  FUdpSys := BAD_SOCK;
  FTcpSys := BAD_SOCK;
  FUdpTrap := BAD_SOCK;
  FAllow := TAllowList.Create(S.LogAllow);
  FRules := TLogRules.Create(S.LogWatch, S.LogMute);
  FCommunities := TStringList.Create;
  sl := TStringList.Create;
  try
    ExtractStrings([',', ';', ' ', #10, #13], [], PChar(Unprotect(S.LogCommunities)), sl);
    for i := 0 to sl.Count - 1 do
      if Trim(sl[i]) <> '' then
        FCommunities.Add(Trim(sl[i]));
  finally
    sl.Free;
  end;
  FCommunities.CaseSensitive := True;
  FUsers := ParseV3Users(Unprotect(S.LogV3Users), err);
  FKeyCache := TStringList.Create;
  FTimes := TStringList.Create;
  FRate := TStringList.Create;
  FNames := TStringList.Create;
  FDedup := TStringList.Create;
  FDedup.Sorted := True;
  FStats.Started := Now;
  if not FDemo then
    OpenSockets(S)
  else
    FListen := 'UDP 514 · TCP 514 · UDP 162';   {noi18n}
  if err <> '' then
    FErrors := Trim(FErrors + LineEnding + 'SNMPv3: ' + err);
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TLogServer.Destroy;
begin
  Terminate;
  WaitFor;
  if FSender <> nil then
  begin
    FSender.WaitFor;
    FSender.Free;
  end;
  CloseSockets;
  FAllow.Free;
  FRules.Free;
  FCommunities.Free;
  FKeyCache.Free;
  FTimes.Free;
  FRate.Free;
  FNames.Free;
  FDedup.Free;
  FCs.Free;
  inherited Destroy;
end;

procedure TLogServer.OpenSockets(S: TSettings);
var
  bind: TIPv4;
  err: string;

  procedure AddL(const T: string);
  begin
    FListen := FListen + IfThen(FListen <> '', ' · ', '') + T;
  end;

  procedure AddE(const T: string);
  begin
    FErrors := FErrors + IfThen(FErrors <> '', LineEnding, '') + T;
  end;

begin
  if not StrToIp(Trim(S.LogBind), bind) then
    bind := 0;
  if s.LogSyslogOn then
  begin
    FUdpSys := UdpBind(bind, s.LogSyslogPort, err);
    if FUdpSys <> BAD_SOCK then
      AddL('UDP ' + IntToStr(s.LogSyslogPort))
    else
      AddE('Syslog UDP ' + IntToStr(s.LogSyslogPort) + ': ' + err);   {noi18n}
    if s.LogTcpOn then
    begin
      FTcpSys := TcpListen(bind, s.LogSyslogPort, err);
      if FTcpSys <> BAD_SOCK then
        AddL('TCP ' + IntToStr(s.LogSyslogPort))
      else
        AddE('Syslog TCP ' + IntToStr(s.LogSyslogPort) + ': ' + err);   {noi18n}
    end;
  end;
  if s.LogTrapOn then
  begin
    FUdpTrap := UdpBind(bind, s.LogTrapPort, err);
    if FUdpTrap <> BAD_SOCK then
      AddL('UDP ' + IntToStr(s.LogTrapPort) + ' (trap)')   {noi18n}
    else
      AddE('SNMP trap UDP ' + IntToStr(s.LogTrapPort) + ': ' + err);   {noi18n}
  end;
end;

procedure TLogServer.CloseSockets;
var
  i: Integer;
begin
  SockClose(FUdpSys);
  SockClose(FTcpSys);
  SockClose(FUdpTrap);
  FUdpSys := BAD_SOCK;
  FTcpSys := BAD_SOCK;
  FUdpTrap := BAD_SOCK;
  for i := 0 to High(FClients) do
    SockClose(FClients[i]);
  FClients := nil;
end;

function TLogServer.RateOk(Ip: TIPv4): Boolean;
var
  sec: QWord;
  k: string;
  n: Integer;
begin
  sec := GetTickCount64 div 1000;
  if sec <> FRateSec then
  begin
    FRate.Clear;
    FRateSec := sec;
  end;
  k := IntToStr(Ip);
  n := StrToIntDef(FRate.Values[k], 0) + 1;
  FRate.Values[k] := IntToStr(n);
  Result := n <= RATE_PER_SEC;
  if not Result then
    Inc(FStats.Limited);
end;

function TLogServer.NameOf(const Ip: string): string;
var
  i: Integer;
  k: TKnown;
begin
  if (FNamesTick = 0) or (GetTickCount64 - FNamesTick > 60000) then
  begin
    FNamesTick := GetTickCount64;
    FNames.Clear;
    if Store <> nil then
    begin
      Store.Lock;
      try
        for i := 0 to Store.KnownCount - 1 do
        begin
          k := Store.KnownAt(i);
          if (k.LastIp <> '') and ((k.Name <> '') or (k.LastName <> '')) then
            FNames.Values[k.LastIp] := IfThen(k.Name <> '', k.Name, k.LastName);
        end;
      finally
        Store.Unlock;
      end;
    end;
  end;
  Result := FNames.Values[Ip];
end;

procedure TLogServer.Add(var E: TLogEvent);
begin
  FRules.Classify(E);
  if E.DevName = '' then
    E.DevName := NameOf(E.Src);
  QueueAlert(E);
  FCs.Enter;
  try
    Inc(FNextId);
    E.Id := FNextId;
    FRing[FRingHead] := E;
    FRingHead := (FRingHead + 1) mod MAX_RING;
    if FRingN < MAX_RING then
      Inc(FRingN);
    if E.Kind = lkTrap then
      Inc(FStats.Traps)
    else
      Inc(FStats.Syslog);
    Inc(FVersion);
  finally
    FCs.Leave;
  end;
  if not FDemo then
  begin
    SetLength(FPend, Length(FPend) + 1);
    FPend[High(FPend)] := E;
  end;
end;

procedure TLogServer.QueueAlert(const E: TLogEvent);
var
  key, norm: string;
  i, idx: Integer;
  s: TSettings;
  win: QWord;
begin
  s := Store.Settings;
  if FDemo or E.Muted or not s.LogAlertOn or (E.Level < Max(1, s.LogAlertLevel)) then
    Exit;
  { chống lặp: cùng nguồn + quy tắc + nội dung (bỏ số) trong N phút chỉ cảnh báo một lần }
  norm := LowerCase(E.TrapName + E.Msg);
  for i := 1 to Length(norm) do
    if norm[i] in ['0'..'9'] then
      norm[i] := '#';
  key := E.Src + '|' + E.Rule + '|' + Copy(norm, 1, 120);
  win := QWord(s.LogDedupMin) * 60000;
  idx := FDedup.IndexOf(key);
  if idx >= 0 then
  begin
    if GetTickCount64 - QWord(PtrUInt(FDedup.Objects[idx])) < win then
      Exit;
    FDedup.Delete(idx);
  end;
  FDedup.AddObject(key, TObject(PtrUInt(GetTickCount64)));
  if FDedup.Count > 5000 then
    FDedup.Clear;
  if Length(FAlertQ) = 0 then
    FAlertQTick := GetTickCount64;
  if Length(FAlertQ) < 200 then
  begin
    SetLength(FAlertQ, Length(FAlertQ) + 1);
    FAlertQ[High(FAlertQ)] := E;
    FAlertQ[High(FAlertQ)].Alerted := True;
  end;
end;

procedure TLogServer.PumpAlerts;
const
  BATCH_MS = 8000;      // gom sự kiện xảy ra gần nhau thành một tin
  GAP_MS = 30000;       // tối đa một tin mỗi 30 giây (chống bão cảnh báo)
  MAX_ITEMS = 15;
var
  a: TAlertArray;
  i, n: Integer;
  e: TLogEvent;
  who: string;
begin
  if Length(FAlertQ) = 0 then
    Exit;
  if (FSender <> nil) and not FSender.Finished then
    Exit;
  if GetTickCount64 - FAlertQTick < BATCH_MS then
    Exit;
  if (FLastSendTick <> 0) and (GetTickCount64 - FLastSendTick < GAP_MS) then
    Exit;
  if FSender <> nil then
    FreeAndNil(FSender);
  a := nil;
  n := Min(Length(FAlertQ), MAX_ITEMS);
  for i := 0 to n - 1 do
  begin
    e := FAlertQ[i];
    who := e.Src + IfThen(e.DevName <> '', ' (' + e.DevName + ')', '');
    AddAlert(a, akDeviceLog, e.Level, e.Src, e.Src, RuleName(e.Rule) + ' – ' + who,
      Copy(IfThen(e.Kind = lkTrap, e.TrapName + ' ', '') + e.Msg, 1, 300));
  end;
  if Length(FAlertQ) > n then
    AddAlert(a, akDeviceLog, 1, '', '', Format(_('… và %d sự kiện khác'), [Length(FAlertQ) - n]),
      _('Xem đầy đủ ở thẻ Giám sát › Nhật ký thiết bị.'));
  Inc(FStats.Alerts, Length(FAlertQ));
  FAlertQ := nil;
  FLastSendTick := GetTickCount64;
  FSender := TLogSendThread.Create(a);
end;

procedure TLogServer.Flush;
var
  fs: TFileStream;
  fn, line: string;
  i, done: Integer;
begin
  if Length(FPend) = 0 then
    Exit;
  done := 0;
  try
    ForceDirectories(LogDir);
    fn := DayFile(Date);
    if FileExists(fn) then
    begin
      fs := TFileStream.Create(fn, fmOpenReadWrite or fmShareDenyWrite);
      fs.Seek(0, soEnd);
    end
    else
      fs := TFileStream.Create(fn, fmCreate);
    try
      for i := 0 to High(FPend) do
      begin
        line := EventToJson(FPend[i]) + #10;
        fs.WriteBuffer(line[1], Length(line));
        done := i + 1;
      end;
    finally
      fs.Free;
    end;
  except
    on Ex: Exception do
    begin
      SetErrors('logs: ' + Ex.Message);   {noi18n}
      // ghi tệp lỗi (ổ đầy, bị khoá…): bỏ phần đã ghi được, giữ phần còn lại để thử ở lần sau (không ghi trùng),
      // có giới hạn để không phình bộ nhớ
      if done > 0 then
        Delete(FPend, 0, done);
      if Length(FPend) < 20000 then
        Exit;
    end;
  end;
  FPend := nil;
end;

{ chuỗi trạng thái đọc từ giao diện (ErrorText) – gán qua khoá vì chuỗi đếm tham chiếu không an toàn giữa luồng }
procedure TLogServer.SetErrors(const E: string);
begin
  FCs.Enter;
  try
    FErrors := E;
  finally
    FCs.Leave;
  end;
end;

procedure TLogServer.Housekeep;
var
  s: TSettings;
begin
  if (FCleanTick <> 0) and (GetTickCount64 - FCleanTick < 3600000) then
    Exit;
  FCleanTick := GetTickCount64;
  s := Store.Settings;
  try
    CleanupLogs(s.LogKeepDays, s.LogMaxMB);
  except
  end;
end;

procedure TLogServer.HandleSyslog(const Pkt: RawByteString; Ip: TIPv4);
var
  e: TLogEvent;
begin
  if not FAllow.Allowed(Ip) then
  begin
    Inc(FStats.Dropped);
    Exit;
  end;
  if not RateOk(Ip) then
    Exit;
  if not ParseSyslog(Pkt, e) then
  begin
    Inc(FStats.Bad);
    Exit;
  end;
  e.Src := IpToStr(Ip);
  Add(e);
end;

procedure TLogServer.HandleTrap(const Pkt: RawByteString; Ip: TIPv4; Port: Word);
var
  e: TLogEvent;
  reply: RawByteString;
  eu, last: string;
  boots, tm, lb, lt: Int64;
  r: TSnmpResult;
begin
  if not FAllow.Allowed(Ip) then
  begin
    Inc(FStats.Dropped);
    Exit;
  end;
  if not RateOk(Ip) then
    Exit;
  r := ParseSnmpTrap(Pkt, FCommunities, FUsers, FKeyCache, e, reply, eu, boots, tm);
  if (r = srOk) and (e.Ver = 'v3') then
  begin
    { chống phát lại đơn giản: không nhận gói cũ hơn gói trước > 150 giây (RFC 3414 – cửa sổ thời gian) }
    last := FTimes.Values[eu];
    if last <> '' then
    begin
      lb := StrToInt64Def(Copy(last, 1, Pos(':', last) - 1), 0);
      lt := StrToInt64Def(Copy(last, Pos(':', last) + 1, MaxInt), 0);
      if (boots < lb) or ((boots = lb) and (tm + 150 < lt)) then
        r := srTimeWindow;
    end;
    if r = srOk then
      FTimes.Values[eu] := IntToStr(boots) + ':' + IntToStr(Max(tm, lt));
  end;
  e.Src := IpToStr(Ip);
  if r <> srOk then
  begin
    Inc(FStats.Bad);
    if r in [srBadCommunity, srUnknownUser, srAuthFail, srDecryptFail, srTimeWindow] then
    begin
      Inc(FStats.AuthFail);
      { ghi lại để quản trị biết có thiết bị cấu hình sai / có người dò – không lưu community nhận được }
      e := NewEvent(lkTrap);
      e.Src := IpToStr(Ip);
      e.Ver := 'snmp';
      e.Severity := 4;
      e.TrapName := 'rejected';   {noi18n}
      e.Msg := _('Bị từ chối: ') + SnmpResultText(r);
      Add(e);
    end;
    Exit;
  end;
  Add(e);
  if reply <> '' then
    UdpSendTo(FUdpTrap, Ip, Port, reply);
end;

procedure TLogServer.PollTcp;
var
  c: TSock;
  ip: TIPv4;
  i, j, p, n: Integer;
  data, frame: RawByteString;
  closed: Boolean;
begin
  if FTcpSys = BAD_SOCK then
    Exit;
  c := TcpAccept(FTcpSys, 0, ip);
  if c <> BAD_SOCK then
  begin
    if (not FAllow.Allowed(ip)) or (Length(FClients) >= MAX_CLIENTS) then
    begin
      Inc(FStats.Dropped);
      SockClose(c);
    end
    else
    begin
      SetLength(FClients, Length(FClients) + 1);
      SetLength(FClientIp, Length(FClients));
      SetLength(FClientBuf, Length(FClients));
      SetLength(FClientTick, Length(FClients));
      FClients[High(FClients)] := c;
      FClientIp[High(FClients)] := ip;
      FClientBuf[High(FClients)] := '';
      FClientTick[High(FClients)] := GetTickCount64;
    end;
  end;
  i := 0;
  while i <= High(FClients) do
  begin
    data := SockRecvAvail(FClients[i], 0, closed);
    if data <> '' then
    begin
      FClientBuf[i] := FClientBuf[i] + data;
      FClientTick[i] := GetTickCount64;
    end;
    { tách khung: "LEN SP MSG" (đếm octet) hoặc theo xuống dòng / NUL (RFC 6587) }
    repeat
      frame := '';
      p := 0;
      while (p < Length(FClientBuf[i])) and (p < 7) and (FClientBuf[i][p + 1] in ['0'..'9']) do
        Inc(p);
      if (p > 0) and (p < Length(FClientBuf[i])) and (FClientBuf[i][p + 1] = ' ') then
      begin
        n := StrToIntDef(Copy(FClientBuf[i], 1, p), 0);
        if (n > 0) and (n <= MAX_FRAME) and (Length(FClientBuf[i]) >= p + 1 + n) then
        begin
          frame := Copy(FClientBuf[i], p + 2, n);
          Delete(FClientBuf[i], 1, p + 1 + n);
        end
        else if n > MAX_FRAME then
          FClientBuf[i] := '';
      end
      else
      begin
        j := 0;
        for p := 1 to Length(FClientBuf[i]) do
          if FClientBuf[i][p] in [#10, #0] then
          begin
            j := p;
            Break;
          end;
        if j > 0 then
        begin
          frame := Copy(FClientBuf[i], 1, j - 1);
          Delete(FClientBuf[i], 1, j);
        end;
      end;
      if Trim(frame) <> '' then
        HandleSyslog(frame, FClientIp[i]);
    until frame = '';
    if Length(FClientBuf[i]) > MAX_FRAME then
      FClientBuf[i] := '';
    if closed or (GetTickCount64 - FClientTick[i] > 600000) then
    begin
      if closed and (Trim(FClientBuf[i]) <> '') then
        HandleSyslog(FClientBuf[i], FClientIp[i]);
      SockClose(FClients[i]);
      for j := i to High(FClients) - 1 do
      begin
        FClients[j] := FClients[j + 1];
        FClientIp[j] := FClientIp[j + 1];
        FClientBuf[j] := FClientBuf[j + 1];
        FClientTick[j] := FClientTick[j + 1];
      end;
      SetLength(FClients, Length(FClients) - 1);
      SetLength(FClientIp, Length(FClients));
      SetLength(FClientBuf, Length(FClients));
      SetLength(FClientTick, Length(FClients));
      Continue;
    end;
    Inc(i);
  end;
end;

procedure TLogServer.Execute;
var
  pkt: RawByteString;
  ip: TIPv4;
  port: Word;
  k, busy: Integer;
  lastFlush: QWord;
  demo: TLogEventArray;
  di: Integer;
begin
  lastFlush := GetTickCount64;
  if FDemo then
  begin
    demo := DemoLogEvents;
    for di := 0 to High(demo) do
      Add(demo[di]);
    while not Terminated do
      Sleep(100);
    Exit;
  end;
  Housekeep;
  while not Terminated do
  begin
    busy := 0;
    try
      for k := 1 to 200 do
      begin
        pkt := UdpRecvFrom(FUdpSys, IfThen(k = 1, 10, 0), ip, port);
        if pkt = '' then
          Break;
        Inc(busy);
        HandleSyslog(pkt, ip);
      end;
      for k := 1 to 200 do
      begin
        pkt := UdpRecvFrom(FUdpTrap, IfThen(k = 1, 10, 0), ip, port);
        if pkt = '' then
          Break;
        Inc(busy);
        HandleTrap(pkt, ip, port);
      end;
      PollTcp;
      if (Length(FPend) > 200) or ((Length(FPend) > 0) and (GetTickCount64 - lastFlush > 1000)) then
      begin
        Flush;
        lastFlush := GetTickCount64;
      end;
      PumpAlerts;
      Housekeep;
    except
      on Ex: Exception do
        SetErrors(Ex.Message);
    end;
    if (busy = 0) and (FUdpSys = BAD_SOCK) and (FUdpTrap = BAD_SOCK) then
      Sleep(20);
  end;
  Flush;
end;

function TLogServer.Version: Integer;
begin
  FCs.Enter;
  try
    Result := FVersion;
  finally
    FCs.Leave;
  end;
end;

function TLogServer.Snapshot(SinceId: Int64; Max: Integer): TLogEventArray;
var
  i, n, idx, st0: Integer;
begin
  Result := nil;
  FCs.Enter;
  try
    n := 0;
    st0 := (FRingHead - FRingN + MAX_RING) mod MAX_RING;
    SetLength(Result, FRingN);
    for i := 0 to FRingN - 1 do
    begin
      idx := (st0 + i) mod MAX_RING;
      if FRing[idx].Id > SinceId then
      begin
        Result[n] := FRing[idx];
        Inc(n);
      end;
    end;
    SetLength(Result, n);
  finally
    FCs.Leave;
  end;
  if (Max > 0) and (Length(Result) > Max) then
    Result := Copy(Result, Length(Result) - Max, Max);
end;

function TLogServer.Stats: TLogStats;
begin
  FCs.Enter;
  try
    Result := FStats;
  finally
    FCs.Leave;
  end;
end;

function TLogServer.ListenText: string;
begin
  Result := FListen;
end;

function TLogServer.ErrorText: string;
begin
  FCs.Enter;
  try
    Result := FErrors;
    UniqueString(Result);
  finally
    FCs.Leave;
  end;
end;

{ ---------- gửi thử ---------- }

function BerLen(N: Integer): RawByteString;
begin
  if N < 128 then
    Result := AnsiChar(N)
  else if N < 256 then
    Result := #$81 + AnsiChar(N)
  else
    Result := #$82 + AnsiChar(N shr 8) + AnsiChar(N and 255);
end;

function BerTlv(Tag: Byte; const V: RawByteString): RawByteString;
begin
  Result := AnsiChar(Tag) + BerLen(Length(V)) + V;
end;

function BerInt(V: Int64): RawByteString;
var
  b: RawByteString;
begin
  b := '';
  repeat
    b := AnsiChar(V and 255) + b;
    V := V shr 8;
  until V = 0;
  if Ord(b[1]) and $80 <> 0 then
    b := #0 + b;
  Result := BerTlv($02, b);
end;

function BerOid(const Oid: string): RawByteString;
var
  parts: TStringList;
  i: Integer;
  v: QWord;
  enc, b: RawByteString;
begin
  parts := TStringList.Create;
  try
    parts.Delimiter := '.';
    parts.DelimitedText := Oid;
    enc := AnsiChar(StrToInt(parts[0]) * 40 + StrToInt(parts[1]));
    for i := 2 to parts.Count - 1 do
    begin
      v := StrToQWord(parts[i]);
      b := AnsiChar(v and $7F);
      v := v shr 7;
      while v > 0 do
      begin
        b := AnsiChar((v and $7F) or $80) + b;
        v := v shr 7;
      end;
      enc := enc + b;
    end;
    Result := BerTlv($06, enc);
  finally
    parts.Free;
  end;
end;

function BuildTestTrapV2c(const Community, Msg: string): RawByteString;
var
  vb, pdu: RawByteString;
  up: Int64;
begin
  up := GetTickCount64 div 10;
  vb := BerTlv($30, BerOid(OID_SYSUPTIME) + BerTlv($43, Copy(BerInt(up and $7FFFFFFF), 3, 8))) +
    BerTlv($30, BerOid(OID_TRAPOID) + BerOid(OID_TEST)) +
    BerTlv($30, BerOid('1.3.6.1.4.1.32473.1.1.0') + BerTlv($04, Copy(Msg, 1, 200)));   {noi18n}
  pdu := BerTlv($A7, BerInt(Random($7FFFFFFF)) + BerInt(0) + BerInt(0) + BerTlv($30, vb));
  Result := BerTlv($30, BerInt(1) + BerTlv($04, Community) + pdu);
end;

function SendTestSyslog(Ip: TIPv4; Port: Word; Tcp: Boolean; const Msg: string; out Err: string): Boolean;
var
  s: TSock;
  pkt: RawByteString;
begin
  Err := '';
  pkt := BuildSyslog5424(IfThen(GetEnvironmentVariable('COMPUTERNAME') <> '', GetEnvironmentVariable('COMPUTERNAME'), GetEnvironmentVariable('HOSTNAME')), 'tNetKit', Msg, 5);   {noi18n}
  if Tcp then
  begin
    s := SockConnect(Ip, Port, 3000);
    if s = BAD_SOCK then
    begin
      Err := _('không kết nối được (cổng đóng / bị tường lửa chặn)');
      Exit(False);
    end;
    try
      Result := SockSendAll(s, IntToStr(Length(pkt)) + ' ' + pkt);
    finally
      SockClose(s);
    end;
  end
  else
  begin
    s := UdpOpen;
    try
      Result := UdpSendTo(s, Ip, Port, pkt);
    finally
      SockClose(s);
    end;
  end;
  if not Result and (Err = '') then
    Err := _('gửi không được');
end;

function SendTestTrap(Ip: TIPv4; Port: Word; const Community, Msg: string; out Err: string): Boolean;
var
  s: TSock;
begin
  Err := '';
  s := UdpOpen;
  try
    Result := UdpSendTo(s, Ip, Port, BuildTestTrapV2c(Community, Msg));
  finally
    SockClose(s);
  end;
  if not Result then
    Err := _('gửi không được');
end;

{ ---------- dữ liệu mẫu (TNK_DEMO) ---------- }

function DemoLogEvents: TLogEventArray;
var
  n: Integer;

  procedure D(MinAgo: Integer; const Src, Name: string; Trap: Boolean; Sev: Integer; const Host, App, TrapName, Msg: string);
  var
    e: TLogEvent;
  begin
    if Trap then
      e := NewEvent(lkTrap)
    else
      e := NewEvent(lkSyslog);
    e.When := Now - MinAgo / 1440;
    e.Src := Src;
    e.DevName := Name;
    e.Severity := Sev;
    if Trap then
    begin
      e.Ver := 'v2c';
      e.TrapName := TrapName;
      case TrapName of
        'linkDown': e.TrapOid := '1.3.6.1.6.3.1.1.5.3';            {noi18n}
        'linkUp': e.TrapOid := '1.3.6.1.6.3.1.1.5.4';              {noi18n}
        'coldStart': e.TrapOid := '1.3.6.1.6.3.1.1.5.1';           {noi18n}
        'upsTrapOnBattery': e.TrapOid := '1.3.6.1.2.1.33.2.1';     {noi18n}
        'authenticationFailure': e.TrapOid := '1.3.6.1.6.3.1.1.5.5';  {noi18n}
      end;
    end
    else
    begin
      e.Ver := '3164';
      e.Facility := 23;
    end;
    e.Host := Host;
    e.App := App;
    e.Msg := Msg;
    SetLength(Result, n + 1);
    Result[n] := e;
    Inc(n);
  end;

begin
  Result := nil;
  n := 0;
  D(185, '192.168.1.1', '1st floor router', False, 6, 'router', 'dnsmasq-dhcp', '', 'DHCPACK(br0) 192.168.1.73 3c:ef:8c:11:22:33 cam-02');  {noi18n}
  D(170, '192.168.1.2', 'Storage NAS', False, 5, 'NAS01', 'smbd', '', 'Backup job "Daily" completed: 12.4 GB');  {noi18n}
  D(150, '192.168.1.1', '1st floor router', False, 4, 'router', 'sshd', '', 'Failed password for admin from 203.0.113.77 port 51022 ssh2');  {noi18n}
  D(149, '192.168.1.1', '1st floor router', False, 4, 'router', 'sshd', '', 'Failed password for root from 203.0.113.77 port 51040 ssh2');  {noi18n}
  D(120, '192.168.1.4', 'Core switch', False, 3, 'SW-CORE', '', '', '%LINK-3-UPDOWN: Interface GigabitEthernet0/12, changed state to down');  {noi18n}
  D(119, '192.168.1.4', 'Core switch', True, 3, '', '', 'linkDown', 'ifIndex.12=12 · ifDescr.12=GigabitEthernet0/12 · ifOperStatus.12=2');  {noi18n}
  D(117, '192.168.1.4', 'Core switch', False, 5, 'SW-CORE', '', '', '%LINK-3-UPDOWN: Interface GigabitEthernet0/12, changed state to up');  {noi18n}
  D(117, '192.168.1.4', 'Core switch', True, 5, '', '', 'linkUp', 'ifIndex.12=12 · ifDescr.12=GigabitEthernet0/12 · ifOperStatus.12=1');  {noi18n}
  D(95, '192.168.1.4', 'Core switch', False, 5, 'SW-CORE', '', '', '%SPANTREE-5-TOPOTRAP: Topology Change Trap for vlan 10');  {noi18n}
  D(80, '192.168.1.5', '', False, 4, 'DC01', 'Microsoft-Windows-DHCP-Server', '', 'Scope 192.168.1.0 is 96 percent full with only 8 IP addresses remaining - pool exhausted soon');  {noi18n}
  D(62, '192.168.1.8', 'UPS phòng máy', True, 3, '', '', 'upsTrapOnBattery', 'upsEstimatedMinutesRemaining.0=18');  {noi18n}
  D(60, '192.168.1.2', 'Storage NAS', False, 2, 'NAS01', 'kernel', '', 'md1: Disk 3 failure detected, RAID5 running degraded');  {noi18n}
  D(41, '192.168.1.1', '1st floor router', False, 4, 'router', 'kernel', '', 'IP conflict: 192.168.1.50 used by d8:bb:c1:aa:00:50 and 02:11:22:33:44:55');  {noi18n}
  D(30, '192.168.1.31', 'Main gate camera', True, 4, '', '', 'coldStart', 'sysName.0=cam-gate');  {noi18n}
  D(22, '192.168.1.1', '1st floor router', False, 5, 'router', 'charon', '', 'IKE_SA branch-hcm[3] deleted: tunnel down, peer not responding');  {noi18n}
  D(12, '192.168.1.4', 'Core switch', False, 5, 'SW-CORE', '', '', '%SYS-5-CONFIG_I: Configured from console by admin on vty0 (192.168.1.50)');  {noi18n}
  D(5, '192.168.1.4', 'Core switch', False, 1, 'SW-CORE', '', '', '%SW_MATM-4-MACFLAP_NOTIF: Host 0011.2233.4455 in vlan 10 is flapping between port Gi0/5 and port Gi0/7');  {noi18n}
  D(2, '192.168.1.2', 'Storage NAS', False, 6, 'NAS01', 'nginx', '', 'GET /api/status 200 12ms');  {noi18n}
end;

end.
