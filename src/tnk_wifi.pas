{ tNetKit – Wi-Fi: mạng xung quanh (SSID, BSSID, kênh, băng tần, độ rộng kênh, RSSI dBm, bảo mật), phân tích nhiễu
  cùng kênh / kênh chồng lấn, gợi ý kênh (2.4 GHz: 1 / 6 / 11; 5 GHz: 36–48, 149–161 – không DFS), khảo sát thụ động
  theo phòng (ghi RSSI của mạng đang kết nối tại từng phòng – passive site survey; KHÔNG gọi là heatmap vì không có mặt bằng).
  Nguồn: Windows WLAN API (WlanScan + WlanGetNetworkBssList – RSSI dBm thật, không phụ thuộc ngôn ngữ Windows như `netsh`);
  Linux `nmcli` (tín hiệu % → dBm ước tính). Chỉ đọc – không kết nối, không thử mật khẩu, không bắt gói. Không LCL. }
unit tnk_wifi;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, jsonparser
  {$IFDEF WINDOWS}, Windows, dynlibs{$ENDIF};

type
  TWifiBand = (wb24, wb5, wb6);

  TWifiAp = record
    Ssid, Bssid: string;
    Channel: Integer;
    FreqMhz: Integer;
    Band: TWifiBand;
    WidthMhz: Integer;           // 0 = không rõ (coi như 20)
    Rssi: Integer;               // dBm
    RssiEst: Boolean;            // đổi từ % (nmcli) – ước tính
    Security: string;
    Std: string;                 // 802.11n / ac / ax nếu biết
    Connected: Boolean;
  end;
  TWifiAps = array of TWifiAp;

  TWifiIssue = record
    Level: Integer;              // 0 thông tin · 1 cần chú ý · 2 nên sửa
    Title, Advice: string;
  end;
  TWifiIssues = array of TWifiIssue;

  TWifiRoom = record
    Name: string;
    When: TDateTime;
    Ssid, Bssid: string;
    Channel: Integer;
    Band: TWifiBand;
    Rssi: Integer;
    ApCount: Integer;            // số mạng nghe thấy tại phòng
    DownMbps, UpMbps: Double;    // băng thông LAN đo tại phòng (tnk_bw, 0 = chưa đo)
  end;
  TWifiRooms = array of TWifiRoom;

const
  CH24_GOOD: array[0..2] of Integer = (1, 6, 11);
  CH5_FREE: array[0..7] of Integer = (36, 40, 44, 48, 149, 153, 157, 161);   // không DFS (đa số nước, gồm VN)
  RSSI_GOOD = -67;               // đủ cho gọi thoại / video (khuyến nghị phổ biến của hãng thiết bị)
  RSSI_FAIR = -72;
  RSSI_WEAK = -80;

{ quét – Err rỗng khi được; chỉ đọc }
function ScanWifi(out Aps: TWifiAps; out Err: string): Boolean;
function DemoWifi: TWifiAps;

var
  { lần quét Wi-Fi thành công gần nhất trong phiên này (cho Hồ sơ mạng bàn giao) }
  LastWifi: TWifiAps;
  LastWifiAt: TDateTime;

function BandName(B: TWifiBand): string;
function BandOfFreq(F: Integer): TWifiBand;
function ChannelOfFreq(F: Integer): Integer;
function EffWidth(const A: TWifiAp): Integer;
{ dải tần AP chiếm (MHz) }
procedure WifiSpan(const A: TWifiAp; out Lo, Hi: Integer);
{ hai AP có chiếm chung phổ không (Same = cùng kênh chính) }
function Overlap(const A, B: TWifiAp; out Same: Boolean): Boolean;
{ tên mạng đang kết nối ('' nếu không) }
function ConnectedSsid(const Aps: TWifiAps): string;
{ mức tải của một kênh (tổng theo tín hiệu các AP chiếm kênh đó, trừ mạng Own) }
function ChannelLoad(const Aps: TWifiAps; Band: TWifiBand; Ch: Integer; const Own: string): Double;
function BestChannel(const Aps: TWifiAps; Band: TWifiBand; const Own: string): Integer;
function AnalyzeWifi(const Aps: TWifiAps; const Own: string): TWifiIssues;
function RssiGrade(Rssi: Integer): Integer;  // 0 tốt · 1 khá · 2 yếu · 3 rất yếu
function RssiGradeName(Rssi: Integer): string;

function WifiText(const Aps: TWifiAps; const Rooms: TWifiRooms): string;
function WifiJson(const Aps: TWifiAps; const Rooms: TWifiRooms): string;

{ khảo sát theo phòng – wifi-survey.json trong thư mục dữ liệu }
function WifiSurveyFile: string;
function LoadRooms: TWifiRooms;
procedure SaveRooms(const R: TWifiRooms);
{ ghi phòng từ một lần quét (mạng đang kết nối; không có thì mạng Own mạnh nhất) }
function MakeRoom(const Name: string; const Aps: TWifiAps; const Own: string; out Room: TWifiRoom): Boolean;
function DemoRooms: TWifiRooms;

implementation

uses
  tnk_i18n, tnk_sys, tnk_model, tnk_netinfo;

function BandName(B: TWifiBand): string;
begin
  case B of
    wb24: Result := '2.4 GHz';  {noi18n}
    wb5: Result := '5 GHz';  {noi18n}
  else
    Result := '6 GHz';  {noi18n}
  end;
end;

function BandOfFreq(F: Integer): TWifiBand;
begin
  if F < 3000 then
    Result := wb24
  else if F < 5935 then
    Result := wb5
  else
    Result := wb6;
end;

function ChannelOfFreq(F: Integer): Integer;
begin
  if F = 2484 then
    Result := 14
  else if (F >= 2412) and (F < 2484) then
    Result := (F - 2407) div 5
  else if (F >= 5000) and (F < 5935) then
    Result := (F - 5000) div 5
  else if F >= 5935 then
    Result := (F - 5950) div 5
  else
    Result := 0;
end;

function FreqOfChannel(Band: TWifiBand; Ch: Integer): Integer;
begin
  case Band of
    wb24: if Ch = 14 then Result := 2484 else Result := 2407 + Ch * 5;
    wb5: Result := 5000 + Ch * 5;
  else
    Result := 5950 + Ch * 5;
  end;
end;

function EffWidth(const A: TWifiAp): Integer;
begin
  Result := A.WidthMhz;
  if Result <= 0 then
    Result := 20;
end;

{ dải tần (MHz) mà AP chiếm – theo kênh chính + độ rộng; khối liên kết 5/6 GHz theo bảng chuẩn }
procedure WifiSpan(const A: TWifiAp; out Lo, Hi: Integer);
var
  w, c, blk, base: Integer;
begin
  w := EffWidth(A);
  c := FreqOfChannel(A.Band, A.Channel);
  if A.FreqMhz > 0 then
    c := A.FreqMhz;
  if A.Band = wb24 then
  begin
    if w >= 40 then
    begin
      // 40 MHz ở 2.4 GHz: kênh phụ trên (≤ 7) hoặc dưới
      if A.Channel <= 7 then
      begin
        Lo := c - 10;
        Hi := c + 30;
      end
      else
      begin
        Lo := c - 30;
        Hi := c + 10;
      end;
    end
    else
    begin
      Lo := c - 11;   // kênh 2.4 GHz rộng ~22 MHz (802.11b) / 20 MHz (OFDM)
      Hi := c + 11;
    end;
    Exit;
  end;
  if w <= 20 then
  begin
    Lo := c - 10;
    Hi := c + 10;
    Exit;
  end;
  // 5 GHz: khối bắt đầu từ 5170 (ch 36 = 5180 ± 10); 6 GHz: từ 5945
  if A.Band = wb5 then
    base := 5170
  else
    base := 5945;
  blk := w;
  Lo := base + ((c - base) div blk) * blk;
  // các khối 5 GHz phía trên (149…) bắt đầu ở 5735
  if (A.Band = wb5) and (c >= 5735) then
    Lo := 5735 + ((c - 5735) div blk) * blk;
  Hi := Lo + blk;
end;

function Overlap(const A, B: TWifiAp; out Same: Boolean): Boolean;
var
  l1, h1, l2, h2: Integer;
begin
  Same := (A.Band = B.Band) and (A.Channel = B.Channel);
  if A.Band <> B.Band then
    Exit(False);
  WifiSpan(A, l1, h1);
  WifiSpan(B, l2, h2);
  Result := (l1 < h2 - 1) and (l2 < h1 - 1);
end;

function ConnectedSsid(const Aps: TWifiAps): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Aps) do
    if Aps[i].Connected then
      Exit(Aps[i].Ssid);
end;

function Weight(Rssi: Integer): Double;
begin
  // tín hiệu càng mạnh càng gây nhiễu; dưới -90 dBm coi như không đáng kể
  Result := Max(0, Rssi + 92) / 10;
end;

function ChannelLoad(const Aps: TWifiAps; Band: TWifiBand; Ch: Integer; const Own: string): Double;
var
  t: TWifiAp;
  i: Integer;
  same: Boolean;
begin
  Result := 0;
  t := Default(TWifiAp);
  t.Band := Band;
  t.Channel := Ch;
  t.FreqMhz := FreqOfChannel(Band, Ch);
  t.WidthMhz := 20;
  for i := 0 to High(Aps) do
    if (Aps[i].Band = Band) and ((Own = '') or (Aps[i].Ssid <> Own)) and Overlap(Aps[i], t, same) then
      Result := Result + Weight(Aps[i].Rssi) * IfThen(same, 1.0, 0.7);
end;

function BestChannel(const Aps: TWifiAps; Band: TWifiBand; const Own: string): Integer;
var
  i: Integer;
  l, best: Double;
begin
  Result := 0;
  best := MaxDouble;
  if Band = wb24 then
  begin
    for i := 0 to High(CH24_GOOD) do
    begin
      l := ChannelLoad(Aps, Band, CH24_GOOD[i], Own);
      if l < best - 0.01 then
      begin
        best := l;
        Result := CH24_GOOD[i];
      end;
    end;
  end
  else if Band = wb5 then
    for i := 0 to High(CH5_FREE) do
    begin
      l := ChannelLoad(Aps, Band, CH5_FREE[i], Own);
      if l < best - 0.01 then
      begin
        best := l;
        Result := CH5_FREE[i];
      end;
    end;
end;

function RssiGrade(Rssi: Integer): Integer;
begin
  if Rssi >= RSSI_GOOD then
    Result := 0
  else if Rssi >= RSSI_FAIR then
    Result := 1
  else if Rssi >= RSSI_WEAK then
    Result := 2
  else
    Result := 3;
end;

function RssiGradeName(Rssi: Integer): string;
begin
  case RssiGrade(Rssi) of
    0: Result := _('Tốt');
    1: Result := _('Khá');
    2: Result := _('Yếu');
  else
    Result := _('Rất yếu');
  end;
end;

procedure AddIssue(var R: TWifiIssues; Lv: Integer; const T, A: string);
begin
  SetLength(R, Length(R) + 1);
  R[High(R)].Level := Lv;
  R[High(R)].Title := T;
  R[High(R)].Advice := A;
end;

function AnalyzeWifi(const Aps: TWifiAps; const Own: string): TWifiIssues;
var
  i, j, co, adj, best, n24, n5, hidden: Integer;
  same, has5, has24: Boolean;
  a: TWifiAp;
  sec: string;
begin
  Result := nil;
  if Length(Aps) = 0 then
  begin
    AddIssue(Result, 1, _('Không thấy mạng Wi-Fi nào.'),
      _('Máy không có card Wi-Fi, card đang tắt, hoặc dịch vụ WLAN chưa chạy.'));
    Exit;
  end;
  n24 := 0;
  n5 := 0;
  hidden := 0;
  has5 := False;
  has24 := False;
  for i := 0 to High(Aps) do
  begin
    if Aps[i].Band = wb24 then
      Inc(n24)
    else
      Inc(n5);
    if Aps[i].Ssid = '' then
      Inc(hidden);
    if (Own <> '') and (Aps[i].Ssid = Own) then
      if Aps[i].Band = wb24 then
        has24 := True
      else
        has5 := True;
  end;
  AddIssue(Result, 0, Format(_('Nghe thấy %d điểm phát (2.4 GHz: %d · 5/6 GHz: %d).'), [Length(Aps), n24, n5]), '');
  if Own = '' then
    AddIssue(Result, 0, _('Máy này chưa kết nối Wi-Fi – chọn mạng của bạn để phân tích kỹ hơn.'), '');
  for i := 0 to High(Aps) do
  begin
    a := Aps[i];
    if (Own = '') or (a.Ssid <> Own) then
      Continue;
    co := 0;
    adj := 0;
    for j := 0 to High(Aps) do
      if (j <> i) and (Aps[j].Ssid <> Own) and (Aps[j].Rssi >= -82) and Overlap(a, Aps[j], same) then
        if same or (a.Band <> wb24) then
          Inc(co)      // 5 / 6 GHz: kênh ghép 40/80/160 MHz dùng chung khối = tranh chấp như cùng kênh
        else
          Inc(adj);
    if (a.Band = wb24) and not AnsiMatchText(IntToStr(a.Channel), ['1', '6', '11']) then
      AddIssue(Result, 2, Format(_('%s (%s) dùng kênh %d – chồng lấn với 2 kênh bên cạnh.'), [a.Ssid, a.Bssid, a.Channel]),
        Format(_('Ở 2.4 GHz chỉ dùng kênh 1, 6 hoặc 11 (không chồng lấn). Gợi ý: kênh %d.'), [BestChannel(Aps, wb24, Own)]));
    if (a.Band = wb24) and (EffWidth(a) >= 40) then
      AddIssue(Result, 1, Format(_('%s ở 2.4 GHz dùng độ rộng kênh 40 MHz.'), [a.Ssid]),
        _('Đặt độ rộng kênh 20 MHz ở 2.4 GHz – 40 MHz chiếm gần hết dải, dễ nhiễu với hàng xóm.'));
    if (co >= 3) or ((a.Band <> wb24) and (co >= 2)) then
    begin
      best := BestChannel(Aps, a.Band, Own);
      AddIssue(Result, 1, Format(_('Kênh %d (%s): %d mạng khác dùng cùng kênh.'), [a.Channel, BandName(a.Band), co]),
        IfThen((best > 0) and (best <> a.Channel), Format(_('Mạng cùng kênh phải chia lượt phát (giảm tốc độ). Thử kênh %d.'), [best]),
        _('Mạng cùng kênh phải chia lượt phát (giảm tốc độ) – ưu tiên 5 GHz cho máy hỗ trợ.')));
    end;
    if adj >= 1 then
      AddIssue(Result, IfThen(a.Band = wb24, 2, 1), Format(_('Kênh %d (%s): %d mạng ở kênh chồng lấn một phần.'), [a.Channel, BandName(a.Band), adj]),
        _('Chồng lấn một phần gây nhiễu nặng hơn cùng kênh (không chia lượt được) – chuyển sang kênh không chồng lấn.'));
    if a.Connected and (RssiGrade(a.Rssi) >= 2) then
      AddIssue(Result, 2, Format(_('Tín hiệu tại chỗ này yếu: %d dBm (%s).'), [a.Rssi, RssiGradeName(a.Rssi)]),
        _('Dưới -72 dBm dễ chập chờn, gọi video giật. Đặt điểm phát gần hơn / thêm điểm phát (mesh, AP có dây), tránh tường bê tông, tủ kim loại.'));
    sec := UpperCase(a.Security);
    if (sec = '') or (Pos('OPEN', sec) > 0) or (Pos('MỞ', a.Security) > 0) then  {noi18n}
      AddIssue(Result, 2, Format(_('%s không đặt mật khẩu.'), [a.Ssid]),
        _('Bật WPA2-Personal (AES) hoặc WPA3 – mạng mở ai cũng vào được và đọc được dữ liệu không mã hóa.'))
    else if (Pos('WEP', sec) > 0) or ((Pos('WPA', sec) > 0) and (Pos('WPA2', sec) = 0) and (Pos('WPA3', sec) = 0)) or (Pos('TKIP', sec) > 0) then
      AddIssue(Result, 2, Format(_('%s dùng bảo mật cũ (%s).'), [a.Ssid, a.Security]),
        _('WEP / WPA (TKIP) bẻ được dễ dàng – chuyển sang WPA2-AES hoặc WPA3.'));
  end;
  if (Own <> '') and has24 and not has5 then
    AddIssue(Result, 1, Format(_('%s chỉ phát ở 2.4 GHz.'), [Own]),
      Format(_('Bật thêm 5 GHz (ít nhiễu, nhanh hơn). Kênh 5 GHz gợi ý: %d (36–48 / 149–161 không cần DFS).'), [BestChannel(Aps, wb5, Own)]));
  if n24 >= 15 then
    AddIssue(Result, 1, Format(_('2.4 GHz rất đông (%d điểm phát).'), [n24]),
      _('Ưu tiên 5 GHz cho laptop / điện thoại; giữ 2.4 GHz cho thiết bị IoT, máy in.'));
  if hidden > 0 then
    AddIssue(Result, 0, Format(_('%d mạng ẩn tên (SSID ẩn).'), [hidden]),
      _('Ẩn tên không làm mạng an toàn hơn – vẫn bị dò thấy; bảo vệ bằng WPA2 / WPA3.'));
  // tranh chấp chung (lặp theo mạng của mình đã báo ở trên; ở đây khi chưa chọn mạng)
  if Own = '' then
  begin
    best := BestChannel(Aps, wb24, '');
    AddIssue(Result, 0, Format(_('Kênh 2.4 GHz ít nhiễu nhất lúc này: %d; 5 GHz: %d.'), [best, BestChannel(Aps, wb5, '')]), '');
  end;
end;

{ ---------------- quét ---------------- }

{$IFDEF WINDOWS}
{$PACKRECORDS C}
type
  TDot11Ssid = record
    uSSIDLength: ULONG;
    ucSSID: array[0..31] of Byte;
  end;
  TWlanRateSet = record
    uRateSetLength: ULONG;
    usRateSet: array[0..125] of Word;
  end;
  TWlanBssEntry = record
    dot11Ssid: TDot11Ssid;
    uPhyId: ULONG;
    dot11Bssid: array[0..5] of Byte;
    dot11BssType: DWORD;
    dot11BssPhyType: DWORD;
    lRssi: LONG;
    uLinkQuality: ULONG;
    bInRegDomain: Byte;
    usBeaconPeriod: Word;
    ullTimestamp: QWord;
    ullHostTimestamp: QWord;
    usCapabilityInformation: Word;
    ulChCenterFrequency: ULONG;
    wlanRateSet: TWlanRateSet;
    ulIeOffset: ULONG;
    ulIeSize: ULONG;
  end;
  PWlanBssEntry = ^TWlanBssEntry;
  TWlanBssList = record
    dwTotalSize: DWORD;
    dwNumberOfItems: DWORD;
    wlanBssEntries: array[0..0] of TWlanBssEntry;
  end;
  PWlanBssList = ^TWlanBssList;
  TWlanIfInfo = record
    InterfaceGuid: TGUID;
    strInterfaceDescription: array[0..255] of WideChar;
    isState: DWORD;
  end;
  PWlanIfInfo = ^TWlanIfInfo;
  TWlanIfList = record
    dwNumberOfItems: DWORD;
    dwIndex: DWORD;
    InterfaceInfo: array[0..0] of TWlanIfInfo;
  end;
  PWlanIfList = ^TWlanIfList;
  TWlanAssoc = record
    dot11Ssid: TDot11Ssid;
    dot11BssType: DWORD;
    dot11Bssid: array[0..5] of Byte;
    dot11PhyType: DWORD;
    uDot11PhyIndex: ULONG;
    wlanSignalQuality: ULONG;
    ulRxRate: ULONG;
    ulTxRate: ULONG;
  end;
  TWlanConn = record
    isState: DWORD;
    wlanConnectionMode: DWORD;
    strProfileName: array[0..255] of WideChar;
    assoc: TWlanAssoc;
  end;
  PWlanConn = ^TWlanConn;
{$PACKRECORDS DEFAULT}
  TWlanOpenHandle = function(dwClientVersion: DWORD; pReserved: Pointer; out pdwNegotiatedVersion: DWORD;
    out phClientHandle: THandle): DWORD; stdcall;
  TWlanCloseHandle = function(hClientHandle: THandle; pReserved: Pointer): DWORD; stdcall;
  TWlanEnumInterfaces = function(hClientHandle: THandle; pReserved: Pointer; out ppInterfaceList: PWlanIfList): DWORD; stdcall;
  TWlanScan = function(hClientHandle: THandle; const pInterfaceGuid: TGUID; pDot11Ssid: Pointer; pIeData: Pointer;
    pReserved: Pointer): DWORD; stdcall;
  TWlanGetNetworkBssList = function(hClientHandle: THandle; const pInterfaceGuid: TGUID; pDot11Ssid: Pointer;
    dot11BssType: DWORD; bSecurityEnabled: BOOL; pReserved: Pointer; out ppWlanBssList: PWlanBssList): DWORD; stdcall;
  TWlanQueryInterface = function(hClientHandle: THandle; const pInterfaceGuid: TGUID; OpCode: DWORD; pReserved: Pointer;
    out pdwDataSize: DWORD; out ppData: Pointer; pWlanOpcodeValueType: Pointer): DWORD; stdcall;
  TWlanFreeMemory = procedure(pMemory: Pointer); stdcall;

function PhyStd(T: DWORD): string;
begin
  case T of
    4: Result := '802.11a';  {noi18n}
    5: Result := '802.11b';  {noi18n}
    6: Result := '802.11g';  {noi18n}
    7: Result := '802.11n';  {noi18n}
    8: Result := '802.11ac';  {noi18n}
    10: Result := '802.11ax';  {noi18n}
    11: Result := '802.11be';  {noi18n}
  else
    Result := '';
  end;
end;

{ đọc IE: độ rộng kênh (HT / VHT operation) + bảo mật (RSN / WPA) }
procedure ParseIes(P: PByte; Size: Integer; Cap: Word; var A: TWifiAp);
var
  i, id, len, j, cnt, akm: Integer;
  rsn, wpa, sae, ent: Boolean;
  q: PByte;
begin
  rsn := False;
  wpa := False;
  sae := False;
  ent := False;
  i := 0;
  while i + 2 <= Size do
  begin
    id := P[i];
    len := P[i + 1];
    if i + 2 + len > Size then
      Break;
    q := @P[i + 2];
    case id of
      61: if (len >= 2) and ((q[1] and 3) in [1, 3]) and ((q[1] and 4) <> 0) then
            A.WidthMhz := Max(A.WidthMhz, 40);
      192: if len >= 3 then
             case q[0] of
               1: if (q[2] <> 0) and (Abs(Integer(q[2]) - Integer(q[1])) = 8) then
                    A.WidthMhz := 160
                  else
                    A.WidthMhz := Max(A.WidthMhz, 80);
               2, 3: A.WidthMhz := 160;
             end;
      48: begin
            rsn := True;
            // version(2) group(4) pairwise count(2) + n*4, AKM count(2) + n*4
            if len >= 8 then
            begin
              j := 6;
              cnt := q[j] or (q[j + 1] shl 8);
              Inc(j, 2 + cnt * 4);
              if j + 2 <= len then
              begin
                cnt := q[j] or (q[j + 1] shl 8);
                Inc(j, 2);
                while (cnt > 0) and (j + 4 <= len) do
                begin
                  akm := q[j + 3];
                  if akm in [8, 9, 24, 25] then
                    sae := True
                  else if akm in [1, 3, 5, 11, 12, 13] then
                    ent := True;
                  Inc(j, 4);
                  Dec(cnt);
                end;
              end;
            end;
          end;
      221: if (len >= 4) and (q[0] = 0) and (q[1] = $50) and (q[2] = $F2) and (q[3] = 1) then
             wpa := True;
    end;
    Inc(i, 2 + len);
  end;
  if rsn and sae then
    A.Security := IfThen(ent, 'WPA3-Enterprise', 'WPA3-Personal')  {noi18n}
  else if rsn then
    A.Security := IfThen(ent, 'WPA2-Enterprise', 'WPA2-Personal')  {noi18n}
  else if wpa then
    A.Security := 'WPA'  {noi18n}
  else if (Cap and $10) <> 0 then
    A.Security := 'WEP'  {noi18n}
  else
    A.Security := 'Open';  {noi18n}
end;

function ScanWin(out Aps: TWifiAps; out Err: string): Boolean;
var
  lib: TLibHandle;
  fOpen: TWlanOpenHandle;
  fClose: TWlanCloseHandle;
  fEnum: TWlanEnumInterfaces;
  fScan: TWlanScan;
  fBss: TWlanGetNetworkBssList;
  fQuery: TWlanQueryInterface;
  fFree: TWlanFreeMemory;
  ver, sz: DWORD;
  h_: THandle;
  list: PWlanIfList;
  info: PWlanIfInfo;
  bl: PWlanBssList;
  e: PWlanBssEntry;
  data: Pointer;
  conn: string;
  i, j, k: Integer;
  a: TWifiAp;
begin
  Result := False;
  Aps := nil;
  Err := '';
  lib := LoadLibrary('wlanapi.dll');  {noi18n}
  if lib = NilHandle then
  begin
    Err := _('Máy này không có dịch vụ Wi-Fi (WLAN AutoConfig).');
    Exit;
  end;
  try
    fOpen := TWlanOpenHandle(GetProcAddress(lib, 'WlanOpenHandle'));  {noi18n}
    fClose := TWlanCloseHandle(GetProcAddress(lib, 'WlanCloseHandle'));  {noi18n}
    fEnum := TWlanEnumInterfaces(GetProcAddress(lib, 'WlanEnumInterfaces'));  {noi18n}
    fScan := TWlanScan(GetProcAddress(lib, 'WlanScan'));  {noi18n}
    fBss := TWlanGetNetworkBssList(GetProcAddress(lib, 'WlanGetNetworkBssList'));  {noi18n}
    fQuery := TWlanQueryInterface(GetProcAddress(lib, 'WlanQueryInterface'));  {noi18n}
    fFree := TWlanFreeMemory(GetProcAddress(lib, 'WlanFreeMemory'));  {noi18n}
    if (fOpen = nil) or (fEnum = nil) or (fBss = nil) or (fFree = nil) then
    begin
      Err := _('Windows này thiếu WLAN API.');
      Exit;
    end;
    if fOpen(2, nil, ver, h_) <> 0 then
    begin
      Err := _('Dịch vụ WLAN AutoConfig chưa chạy (services.msc › WLAN AutoConfig).');
      Exit;
    end;
    try
      if fEnum(h_, nil, list) <> 0 then
        Exit;
      try
        if list^.dwNumberOfItems = 0 then
        begin
          Err := _('Không có card Wi-Fi (hoặc card đang tắt).');
          Exit;
        end;
        // yêu cầu quét lại (bất đồng bộ, Windows hoàn tất trong ~4 giây)
        if Assigned(fScan) then
        begin
          for i := 0 to Integer(list^.dwNumberOfItems) - 1 do
          begin
            info := @list^.InterfaceInfo[0];
            Inc(info, i);
            fScan(h_, info^.InterfaceGuid, nil, nil, nil);
          end;
          Sleep(4000);
        end;
        for i := 0 to Integer(list^.dwNumberOfItems) - 1 do
        begin
          info := @list^.InterfaceInfo[0];
          Inc(info, i);
          conn := '';
          data := nil;
          if Assigned(fQuery) and (fQuery(h_, info^.InterfaceGuid, 7, nil, sz, data, nil) = 0) then
          begin
            if PWlanConn(data)^.isState = 1 then
              for k := 0 to 5 do
                conn := conn + IfThen(k > 0, ':', '') + IntToHex(PWlanConn(data)^.assoc.dot11Bssid[k], 2);
            fFree(data);
          end;
          if fBss(h_, info^.InterfaceGuid, nil, 3, False, nil, bl) <> 0 then
            Continue;
          try
            for j := 0 to Integer(bl^.dwNumberOfItems) - 1 do
            begin
              e := @bl^.wlanBssEntries[0];
              Inc(e, j);
              a := Default(TWifiAp);
              SetString(a.Ssid, PAnsiChar(@e^.dot11Ssid.ucSSID[0]), Min(32, Integer(e^.dot11Ssid.uSSIDLength)));
              for k := 0 to 5 do
                a.Bssid := a.Bssid + IfThen(k > 0, ':', '') + IntToHex(e^.dot11Bssid[k], 2);
              a.FreqMhz := e^.ulChCenterFrequency div 1000;
              a.Band := BandOfFreq(a.FreqMhz);
              a.Channel := ChannelOfFreq(a.FreqMhz);
              a.Rssi := e^.lRssi;
              a.Std := PhyStd(e^.dot11BssPhyType);
              a.WidthMhz := 20;
              ParseIes(PByte(PtrUInt(e) + e^.ulIeOffset), e^.ulIeSize, e^.usCapabilityInformation, a);
              a.Connected := (conn <> '') and SameText(a.Bssid, conn);
              SetLength(Aps, Length(Aps) + 1);
              Aps[High(Aps)] := a;
            end;
          finally
            fFree(bl);
          end;
        end;
        Result := True;
      finally
        fFree(list);
      end;
    finally
      if Assigned(fClose) then
        fClose(h_, nil);
    end;
  finally
    FreeLibrary(lib);
  end;
end;
{$ENDIF}

{ tách dòng `nmcli -t` (dấu ':' thoát bằng '\:') }
function SplitNm(const L: string): TStringArray;
var
  i: Integer;
  cur: string;
begin
  Result := nil;
  cur := '';
  i := 1;
  while i <= Length(L) do
  begin
    if (L[i] = '\') and (i < Length(L)) then
    begin
      cur := cur + L[i + 1];
      Inc(i, 2);
      Continue;
    end;
    if L[i] = ':' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := cur;
      cur := '';
    end
    else
      cur := cur + L[i];
    Inc(i);
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := cur;
end;

{ NetworkManager: quality = 100 - 100·|clamp(dBm,-100,-40) + 40| / 60  →  dBm = -40 - (100 - q)·0.6 }
function PctToDbm(Q: Integer): Integer;
begin
  Result := Round(-40 - (100 - EnsureRange(Q, 0, 100)) * 0.6);
end;

function ParseNmcli(const Output: string; WithBw: Boolean): TWifiAps;
var
  sl: TStringList;
  f: TStringArray;
  i, need: Integer;
  a: TWifiAp;
begin
  Result := nil;
  need := IfThen(WithBw, 8, 7);
  sl := TStringList.Create;
  try
    sl.Text := Output;
    for i := 0 to sl.Count - 1 do
    begin
      f := SplitNm(sl[i]);
      if Length(f) < need then
        Continue;
      a := Default(TWifiAp);
      a.Connected := Trim(f[0]) = '*';
      a.Ssid := f[1];
      a.Bssid := UpperCase(f[2]);
      a.Channel := StrToIntDef(f[3], 0);
      a.FreqMhz := StrToIntDef(Trim(StringReplace(f[4], 'MHz', '', [])), 0);  {noi18n}
      if a.FreqMhz > 0 then
        a.Band := BandOfFreq(a.FreqMhz)
      else if a.Channel > 14 then
        a.Band := wb5;
      a.Rssi := PctToDbm(StrToIntDef(f[5], 0));
      a.RssiEst := True;
      a.Security := Trim(f[6]);
      if (a.Security = '') or (a.Security = '--') then
        a.Security := 'Open';  {noi18n}
      if WithBw then
        a.WidthMhz := StrToIntDef(Trim(StringReplace(f[7], 'MHz', '', [])), 20);  {noi18n}
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := a;
    end;
  finally
    sl.Free;
  end;
end;

function ScanNm(out Aps: TWifiAps; out Err: string): Boolean;
var
  nm, outp: string;
  rc: Integer;
begin
  Aps := nil;
  Err := '';
  nm := FindTool('nmcli');  {noi18n}
  if nm = '' then
  begin
    Err := _('Không có nmcli (NetworkManager) để đọc danh sách Wi-Fi.');
    Exit(False);
  end;
  rc := RunCapture(nm, ['-t', '-f', 'IN-USE,SSID,BSSID,CHAN,FREQ,SIGNAL,SECURITY,BANDWIDTH', 'dev', 'wifi', 'list',  {noi18n}
    '--rescan', 'auto'], outp, 20000);  {noi18n}
  if rc = 0 then
    Aps := ParseNmcli(outp, True)
  else
  begin
    // nmcli cũ (< 1.46) chưa có trường BANDWIDTH
    rc := RunCapture(nm, ['-t', '-f', 'IN-USE,SSID,BSSID,CHAN,FREQ,SIGNAL,SECURITY', 'dev', 'wifi', 'list'], outp, 20000);  {noi18n}
    if rc <> 0 then
    begin
      Err := Trim(outp);
      if Err = '' then
        Err := _('nmcli không đọc được danh sách Wi-Fi.');
      Exit(False);
    end;
    Aps := ParseNmcli(outp, False);
  end;
  Result := True;
end;

function ScanWifi(out Aps: TWifiAps; out Err: string): Boolean;
begin
  {$IFDEF WINDOWS}
  Result := ScanWin(Aps, Err);
  {$ELSE}
  {$IFDEF DARWIN}
  Aps := nil;
  Err := _('Bản macOS chưa đọc được danh sách Wi-Fi.');
  Result := False;
  {$ELSE}
  Result := ScanNm(Aps, Err);
  {$ENDIF}
  {$ENDIF}
  if Result and (Length(Aps) > 0) then
  begin
    LastWifi := Copy(Aps);
    LastWifiAt := Now;
  end;
end;

function Ap(const Ssid, Bssid: string; Ch, W, Rssi: Integer; const Sec: string; Conn: Boolean = False): TWifiAp;
begin
  Result := Default(TWifiAp);
  Result.Ssid := Ssid;
  Result.Bssid := Bssid;
  Result.Channel := Ch;
  if Ch <= 14 then
    Result.Band := wb24
  else
    Result.Band := wb5;
  Result.FreqMhz := FreqOfChannel(Result.Band, Ch);
  Result.WidthMhz := W;
  Result.Rssi := Rssi;
  Result.Security := Sec;
  Result.Connected := Conn;
  if Result.Band = wb24 then
    Result.Std := '802.11n'  {noi18n}
  else
    Result.Std := '802.11ax';  {noi18n}
end;

function DemoWifi: TWifiAps;
begin
  Result := nil;
  SetLength(Result, 14);
  Result[0] := Ap('CongTy-WiFi', '02:5A:00:10:00:01', 6, 20, -51, 'WPA2-Personal');
  Result[1] := Ap('CongTy-WiFi', '02:5A:00:10:00:02', 36, 80, -56, 'WPA2-Personal', True);
  Result[2] := Ap('CongTy-Guest', '02:5A:00:10:00:03', 6, 20, -53, 'WPA2-Personal');
  Result[3] := Ap('CongTy-WiFi', '02:5A:00:20:00:01', 3, 40, -71, 'WPA2-Personal');
  Result[4] := Ap('TANG3-KD', '02:6B:11:22:33:01', 1, 20, -64, 'WPA2-Personal');
  Result[5] := Ap('Cafe_Free', '02:6B:11:22:33:02', 6, 20, -70, 'Open');
  Result[6] := Ap('NHA-BEN', '02:6B:11:22:33:03', 6, 20, -77, 'WPA');
  Result[7] := Ap('Printer-DIRECT', '02:6B:11:22:33:04', 11, 20, -66, 'WPA2-Personal');
  Result[8] := Ap('VP-Luat', '02:6B:11:22:33:05', 9, 40, -74, 'WPA2-Personal');
  Result[9] := Ap('', '02:6B:11:22:33:06', 11, 20, -81, 'WPA2-Personal');
  Result[10] := Ap('TANG3-KD_5G', '02:6B:11:22:33:07', 44, 80, -69, 'WPA3-Personal');
  Result[11] := Ap('VP-Luat_5G', '02:6B:11:22:33:08', 149, 80, -78, 'WPA2-Personal');
  Result[12] := Ap('CongTy-WiFi', '02:5A:00:20:00:02', 149, 80, -73, 'WPA2-Personal');
  Result[13] := Ap('Camera-AP', '02:6B:11:22:33:09', 40, 20, -83, 'WPA2-Personal');
end;

{ ---------------- văn bản / JSON ---------------- }

function Cmp(const A, B: TWifiAp): Integer;
begin
  Result := Ord(A.Band) - Ord(B.Band);
  if Result = 0 then
    Result := B.Rssi - A.Rssi;
end;

procedure SortAps(var Aps: TWifiAps);
var
  i, j: Integer;
  t: TWifiAp;
begin
  for i := 1 to High(Aps) do
  begin
    t := Aps[i];
    j := i - 1;
    while (j >= 0) and (Cmp(Aps[j], t) > 0) do
    begin
      Aps[j + 1] := Aps[j];
      Dec(j);
    end;
    Aps[j + 1] := t;
  end;
end;

function SsidShow(const S: string): string;
begin
  if S = '' then
    Result := _('(ẩn tên)')
  else
    Result := S;
end;

function WifiText(const Aps: TWifiAps; const Rooms: TWifiRooms): string;
var
  sl: TStringList;
  a: TWifiAps;
  i: Integer;
  iss: TWifiIssues;
  own: string;
const
  LV: array[0..2] of string = ('·', '!', '!!');
begin
  sl := TStringList.Create;
  try
    a := Copy(Aps);
    SortAps(a);
    own := ConnectedSsid(a);
    sl.Add(_('Wi-Fi xung quanh') + IfThen(own <> '', ' · ' + _('đang kết nối: ') + own));
    sl.Add('');
    sl.Add('   ' + PadU('SSID', 25) + PadU('BSSID', 18) + PadU(_('Kênh'), 6) + PadU(_('Băng tần'), 10) + PadU('MHz', 5) +  {noi18n}
      PadU('dBm', 6) + _('Bảo mật'));  {noi18n}
    for i := 0 to High(a) do
      sl.Add(IfThen(a[i].Connected, ' * ', '   ') + PadU(Copy(SsidShow(a[i].Ssid), 1, 24), 25) + PadU(a[i].Bssid, 18) +
        PadU(IntToStr(a[i].Channel), 6) + PadU(BandName(a[i].Band), 10) + PadU(IntToStr(EffWidth(a[i])), 5) +
        PadU(IfThen(a[i].RssiEst, '~', '') + IntToStr(a[i].Rssi), 6) + a[i].Security);
    sl.Add('');
    sl.Add(_('Phân tích'));
    iss := AnalyzeWifi(a, own);
    for i := 0 to High(iss) do
    begin
      sl.Add(' ' + LV[iss[i].Level] + ' ' + iss[i].Title);
      if iss[i].Advice <> '' then
        sl.Add('    → ' + iss[i].Advice);
    end;
    if Length(Rooms) > 0 then
    begin
      sl.Add('');
      sl.Add(_('Khảo sát theo phòng'));
      for i := 0 to High(Rooms) do
        sl.Add('   ' + PadU(Rooms[i].Name, 24) + PadU(SsidShow(Rooms[i].Ssid), 20) + PadU(IntToStr(Rooms[i].Rssi) + ' dBm', 10) +  {noi18n}
          PadU(RssiGradeName(Rooms[i].Rssi), 10) + FormatDateTime('dd"/"mm hh:nn', Rooms[i].When) +
          IfThen(Rooms[i].DownMbps > 0, Format('  ↓%.0f / ↑%.0f Mb/s', [Rooms[i].DownMbps, Rooms[i].UpMbps]), ''));  {noi18n}
    end;
    if (Length(a) > 0) and a[0].RssiEst then
    begin
      sl.Add('');
      sl.Add(_('~ dBm ước tính từ % tín hiệu của NetworkManager.'));
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function RoomJson(const R: TWifiRoom): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('name', R.Name);  {noi18n}
  Result.Add('at', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', R.When));  {noi18n}
  Result.Add('ssid', R.Ssid);  {noi18n}
  Result.Add('bssid', R.Bssid);  {noi18n}
  Result.Add('channel', R.Channel);  {noi18n}
  Result.Add('band', BandName(R.Band));  {noi18n}
  Result.Add('rssi', R.Rssi);  {noi18n}
  Result.Add('aps', R.ApCount);  {noi18n}
  if R.DownMbps > 0 then
    Result.Add('down', Round(R.DownMbps * 10) / 10);  {noi18n}
  if R.UpMbps > 0 then
    Result.Add('up', Round(R.UpMbps * 10) / 10);  {noi18n}
end;

function WifiJson(const Aps: TWifiAps; const Rooms: TWifiRooms): string;
var
  jo, o: TJSONObject;
  ja: TJSONArray;
  i: Integer;
  iss: TWifiIssues;
  own: string;
begin
  jo := TJSONObject.Create;
  try
    jo.Add('kind', 'wifi');  {noi18n}
    own := ConnectedSsid(Aps);
    jo.Add('connected', own);  {noi18n}
    ja := TJSONArray.Create;
    for i := 0 to High(Aps) do
    begin
      o := TJSONObject.Create;
      o.Add('ssid', Aps[i].Ssid);  {noi18n}
      o.Add('bssid', Aps[i].Bssid);  {noi18n}
      o.Add('channel', Aps[i].Channel);  {noi18n}
      o.Add('freqMhz', Aps[i].FreqMhz);  {noi18n}
      o.Add('band', BandName(Aps[i].Band));  {noi18n}
      o.Add('widthMhz', EffWidth(Aps[i]));  {noi18n}
      o.Add('rssiDbm', Aps[i].Rssi);  {noi18n}
      o.Add('rssiEstimated', Aps[i].RssiEst);  {noi18n}
      o.Add('security', Aps[i].Security);  {noi18n}
      o.Add('standard', Aps[i].Std);  {noi18n}
      o.Add('connected', Aps[i].Connected);  {noi18n}
      ja.Add(o);
    end;
    jo.Add('networks', ja);  {noi18n}
    iss := AnalyzeWifi(Aps, own);
    ja := TJSONArray.Create;
    for i := 0 to High(iss) do
    begin
      o := TJSONObject.Create;
      o.Add('level', iss[i].Level);  {noi18n}
      o.Add('title', iss[i].Title);  {noi18n}
      o.Add('advice', iss[i].Advice);  {noi18n}
      ja.Add(o);
    end;
    jo.Add('findings', ja);  {noi18n}
    jo.Add('best24', BestChannel(Aps, wb24, own));  {noi18n}
    jo.Add('best5', BestChannel(Aps, wb5, own));  {noi18n}
    ja := TJSONArray.Create;
    for i := 0 to High(Rooms) do
      ja.Add(RoomJson(Rooms[i]));
    jo.Add('survey', ja);  {noi18n}
    Result := jo.FormatJSON;
  finally
    jo.Free;
  end;
end;

{ ---------------- khảo sát ---------------- }

function WifiSurveyFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'wifi-survey.json';  {noi18n}
end;

function LoadRooms: TWifiRooms;
var
  d: TJSONData;
  ja: TJSONArray;
  o: TJSONObject;
  i: Integer;
  t: string;
  fs: TFormatSettings;
begin
  Result := nil;
  if not FileExists(WifiSurveyFile) then
    Exit;
  try
    d := GetJSON(ReadText(WifiSurveyFile));
  except
    Exit;
  end;
  try
    if not (d is TJSONObject) or (TJSONObject(d).Find('rooms') = nil) or not (TJSONObject(d).Find('rooms') is TJSONArray) then  {noi18n}
      Exit;
    ja := TJSONArray(TJSONObject(d).Find('rooms'));  {noi18n}
    fs := DefaultFormatSettings;
    fs.DateSeparator := '-';
    fs.ShortDateFormat := 'yyyy-mm-dd';  {noi18n}
    fs.TimeSeparator := ':';
    for i := 0 to ja.Count - 1 do
      if ja[i] is TJSONObject then
      begin
        o := TJSONObject(ja[i]);
        SetLength(Result, Length(Result) + 1);
        with Result[High(Result)] do
        begin
          Name := o.Get('name', '');  {noi18n}
          t := StringReplace(o.Get('at', ''), 'T', ' ', []);  {noi18n}
          When := StrToDateTimeDef(t, 0, fs);
          Ssid := o.Get('ssid', '');  {noi18n}
          Bssid := o.Get('bssid', '');  {noi18n}
          Channel := o.Get('channel', 0);  {noi18n}
          if Pos('5', o.Get('band', '')) = 1 then  {noi18n}
            Band := wb5
          else if Pos('6', o.Get('band', '')) = 1 then  {noi18n}
            Band := wb6
          else
            Band := wb24;
          Rssi := o.Get('rssi', -100);  {noi18n}
          ApCount := o.Get('aps', 0);  {noi18n}
          DownMbps := o.Get('down', 0.0);  {noi18n}
          UpMbps := o.Get('up', 0.0);  {noi18n}
        end;
      end;
  finally
    d.Free;
  end;
end;

procedure SaveRooms(const R: TWifiRooms);
var
  jo: TJSONObject;
  ja: TJSONArray;
  i: Integer;
begin
  jo := TJSONObject.Create;
  try
    jo.Add('kind', 'wifi-survey');  {noi18n}
    ja := TJSONArray.Create;
    for i := 0 to High(R) do
      ja.Add(RoomJson(R[i]));
    jo.Add('rooms', ja);  {noi18n}
    WriteText(WifiSurveyFile, jo.FormatJSON);
  finally
    jo.Free;
  end;
end;

function MakeRoom(const Name: string; const Aps: TWifiAps; const Own: string; out Room: TWifiRoom): Boolean;
var
  i, k: Integer;
begin
  Room := Default(TWifiRoom);
  Room.Name := Name;
  Room.When := Now;
  Room.ApCount := Length(Aps);
  Room.Rssi := -100;
  k := -1;
  for i := 0 to High(Aps) do
    if Aps[i].Connected then
      k := i;
  if k < 0 then
    for i := 0 to High(Aps) do
      if (Own <> '') and (Aps[i].Ssid = Own) and ((k < 0) or (Aps[i].Rssi > Aps[k].Rssi)) then
        k := i;
  Result := k >= 0;
  if not Result then
    Exit;
  Room.Ssid := Aps[k].Ssid;
  Room.Bssid := Aps[k].Bssid;
  Room.Channel := Aps[k].Channel;
  Room.Band := Aps[k].Band;
  Room.Rssi := Aps[k].Rssi;
end;

function DemoRooms: TWifiRooms;

  function R(const N: string; Rssi, Ch: Integer; const B: string; MinAgo: Integer): TWifiRoom;
  begin
    Result := Default(TWifiRoom);
    Result.Name := N;
    Result.Ssid := 'CongTy-WiFi';  {noi18n}
    Result.Bssid := B;
    Result.Channel := Ch;
    if Ch > 14 then
      Result.Band := wb5;
    Result.Rssi := Rssi;
    Result.ApCount := 12;
    Result.When := Now - MinAgo / 1440;
  end;

begin
  Result := nil;
  SetLength(Result, 5);
  Result[0] := R(_('Phòng kế toán'), -52, 36, '02:5A:00:10:00:02', 25);
  Result[1] := R(_('Phòng họp'), -63, 36, '02:5A:00:10:00:02', 21);
  Result[2] := R(_('Sảnh lễ tân'), -69, 149, '02:5A:00:20:00:02', 17);
  Result[3] := R(_('Phòng giám đốc'), -74, 149, '02:5A:00:20:00:02', 12);
  Result[4] := R(_('Kho'), -83, 3, '02:5A:00:20:00:01', 6);
  Result[0].DownMbps := 612;
  Result[0].UpMbps := 488;
  Result[1].DownMbps := 344;
  Result[1].UpMbps := 270;
  Result[2].DownMbps := 181;
  Result[2].UpMbps := 140;
  Result[4].DownMbps := 23;
  Result[4].UpMbps := 9;
end;

end.
