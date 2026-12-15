{ tNetKit – hồ sơ Wi-Fi đã lưu trên MÁY NÀY (saved Wi-Fi profiles): tên mạng, kiểu bảo mật, tự kết nối, MAC ngẫu nhiên,
  ngày tạo / lần cuối kết nối, lịch sử kết nối (thời lượng), khoá mạng (PSK) khi người dùng bấm xem, mã QR Wi-Fi.
  Nguồn: Windows WLAN API (WlanGetProfileList / WlanGetProfile, cờ WLAN_PROFILE_GET_PLAINTEXT_KEY), registry
  NetworkList\Profiles (DateCreated / DateLastConnected), nhật ký Microsoft-Windows-WLAN-AutoConfig/Operational
  (8001 đã kết nối · 8002 kết nối lỗi · 8003 đã ngắt – qua wevtutil, XML không phụ thuộc ngôn ngữ Windows);
  Linux NetworkManager (`nmcli`, khoá qua `-s` – polkit). Chỉ đọc hồ sơ của máy đang chạy – không đọc máy khác,
  agent kiểm kê không dùng unit này. Khoá chỉ trả về qua ProfileKey (gọi khi người dùng bấm) – không nằm trong
  JSON / văn bản / MCP / báo cáo. Không LCL. }
unit tnk_wifiprof;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, DateUtils, fpjson
  {$IFDEF WINDOWS}, Windows, dynlibs, registry{$ENDIF};

type
  TWifiProfile = record
    Name, Ssid: string;
    Auth: string;                // mã kỹ thuật: open · WEP · WPAPSK · WPA2PSK · WPA3SAE · WPA2 (802.1X) …
    Cipher: string;              // AES · TKIP · GCMP · none
    AutoConnect, Hidden, RandomMac, AllUsers: Boolean;
    Enterprise: Boolean;         // 802.1X – không có khoá chung
    HasKey: Boolean;             // hồ sơ có khoá PSK / WEP
    KeyLen: Integer;             // độ dài khoá (0 = chưa đọc / không có) – chỉ để đánh giá, không lưu khoá
    KeyClasses: Integer;         // số nhóm ký tự (thường / HOA / số / ký hiệu)
    Created, LastConn: TDateTime;
    Connects, Fails: Integer;
    TotalSec: Int64;             // tổng thời gian kết nối trong nhật ký
    Current: Boolean;
    Since: TDateTime;            // đang kết nối từ (0 = không rõ)
    Iface: string;
  end;
  TWifiProfiles = array of TWifiProfile;

  TWifiSession = record
    Profile, Ssid, Bssid: string;
    Start, Stop: TDateTime;      // Stop = 0: đang kết nối / không thấy sự kiện ngắt
    Failed: Boolean;
    Reason: string;
  end;
  TWifiSessions = array of TWifiSession;

{ đọc danh sách hồ sơ (không khoá). WithStrength: đọc khoá ở trong máy để chấm độ dài / độ đa dạng rồi bỏ đi. }
function ListWifiProfiles(out P: TWifiProfiles; out Err: string; WithStrength: Boolean = True): Boolean;
{ lịch sử kết nối (mới nhất trước) – Windows: nhật ký WLAN AutoConfig; Linux: không có (chỉ lần cuối) }
function ListWifiSessions(out S: TWifiSessions; out Err: string; MaxEvents: Integer = 1500): Boolean;
{ gộp lịch sử vào hồ sơ: số lần, tổng thời gian, lỗi, đang kết nối từ }
procedure MergeSessions(var P: TWifiProfiles; const S: TWifiSessions);
{ khoá mạng của một hồ sơ – chỉ gọi khi người dùng bấm Hiện / Chép / QR. NeedAdmin: Windows từ chối khoá rõ (cần quyền quản trị). }
function ProfileKey(const Name: string; out Key: string; out NeedAdmin: Boolean; out Err: string): Boolean;

{ chuỗi QR Wi-Fi theo định dạng ZXing: WIFI:T:<WPA|SAE|WEP|nopass>;S:<ssid>;P:<khoá>;H:true;; (thoát \ ; , : ") }
function WifiQrText(const Ssid, Auth, Key: string; Hidden: Boolean): string;
function WifiQrEscape(const S: string): string;
{ loại cho trường T: của QR ('' = 802.1X – không tạo QR) }
function QrAuthType(const Auth: string): string;
{ tên chuẩn hiển thị: WPA2-Personal, WPA3-Personal (SAE), WPA2-Enterprise (802.1X), Mở (không mật khẩu)… }
function AuthName(const Auth: string): string;
{ mức an toàn của hồ sơ: 0 tốt · 1 cần chú ý · 2 nên sửa; Why = lý do (nhiều ý nối bằng " · ") }
function ProfileRisk(const P: TWifiProfile; out Why: string): Integer;
function KeyClassCount(const Key: string): Integer;

{ thẻ Wi-Fi in được (HTML): tên mạng, khoá (ShowKey), QR, hướng dẫn quét; Clean = không ghi tNetKit (người gọi kiểm tra Pro) }
type
  TWifiCardKind = (wcCard, wcTent, wcA4);
function WifiCardHtml(const Ssid, Auth, Key: string; Hidden, ShowKey: Boolean; Kind: TWifiCardKind;
  const Title, Note: string; Clean: Boolean): string;

function WifiProfilesText(const P: TWifiProfiles): string;
function WifiProfilesJson(const P: TWifiProfiles): string;
function DurText(Sec: Int64): string;

function DemoWifiProfiles: TWifiProfiles;
function DemoWifiSessions: TWifiSessions;
function DemoKey(const Name: string): string;

implementation

uses
  tnk_i18n, tnk_sys, tnk_qr, tnk_brand;

{ ---------------- chung ---------------- }

function WifiQrEscape(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
  begin
    if S[i] in ['\', ';', ',', ':', '"'] then
      Result := Result + '\';
    Result := Result + S[i];
  end;
end;

function QrAuthType(const Auth: string): string;
var
  a: string;
begin
  a := UpperCase(Auth);
  if (a = '') or (a = 'OPEN') or (a = 'NONE') then  {noi18n}
    Result := 'nopass'  {noi18n}
  else if Pos('WEP', a) > 0 then  {noi18n}
    Result := 'WEP'  {noi18n}
  else if (Pos('PSK', a) > 0) or (Pos('SAE', a) > 0) or (a = 'WPA-PSK') then  {noi18n}
  begin
    if (Pos('SAE', a) > 0) and (Pos('PSK', a) = 0) then  {noi18n}
      Result := 'SAE'  {noi18n}
    else
      Result := 'WPA';  {noi18n}
  end
  else
    Result := '';   // 802.1X / OWE …
end;

function WifiQrText(const Ssid, Auth, Key: string; Hidden: Boolean): string;
var
  t: string;
begin
  t := QrAuthType(Auth);
  if t = '' then
    Exit('');
  Result := 'WIFI:T:' + t + ';S:' + WifiQrEscape(Ssid) + ';';  {noi18n}
  if t <> 'nopass' then  {noi18n}
    Result := Result + 'P:' + WifiQrEscape(Key) + ';';  {noi18n}
  if Hidden then
    Result := Result + 'H:true;';  {noi18n}
  Result := Result + ';';
end;

function AuthName(const Auth: string): string;
var
  a: string;
begin
  a := UpperCase(Auth);
  if (a = '') or (a = 'OPEN') or (a = 'NONE') then  {noi18n}
    Result := _('Mở (không mật khẩu)')
  else if a = 'OWE' then  {noi18n}
    Result := _('Mở có mã hoá (OWE)')
  else if Pos('WEP', a) > 0 then  {noi18n}
    Result := _('WEP (lỗi thời)')
  else if (a = 'WPA3SAE') or (a = 'SAE') then  {noi18n}
    Result := 'WPA3-Personal (SAE)'  {noi18n}
  else if (Pos('SAE', a) > 0) and (Pos('PSK', a) > 0) then
    Result := 'WPA2/WPA3-Personal'  {noi18n}
  else if (a = 'WPA2PSK') or (a = 'WPA-PSK') or (a = 'WPA2-PSK') then  {noi18n}
    Result := 'WPA2-Personal'  {noi18n}
  else if a = 'WPAPSK' then  {noi18n}
    Result := _('WPA-Personal (lỗi thời)')
  else if Pos('WPA3', a) > 0 then  {noi18n}
    Result := 'WPA3-Enterprise (802.1X)'  {noi18n}
  else if (a = 'WPA2') or (a = 'WPA-EAP') or (Pos('8021X', a) > 0) or (Pos('EAP', a) > 0) then  {noi18n}
    Result := 'WPA2-Enterprise (802.1X)'  {noi18n}
  else if a = 'WPA' then  {noi18n}
    Result := _('WPA-Enterprise (lỗi thời)')
  else
    Result := Auth;
end;

function KeyClassCount(const Key: string): Integer;
var
  i: Integer;
  lo, up, dg, sy: Boolean;
begin
  lo := False;
  up := False;
  dg := False;
  sy := False;
  for i := 1 to Length(Key) do
    case Key[i] of
      'a'..'z': lo := True;
      'A'..'Z': up := True;
      '0'..'9': dg := True;
    else
      sy := True;
    end;
  Result := Ord(lo) + Ord(up) + Ord(dg) + Ord(sy);
end;

function ProfileRisk(const P: TWifiProfile; out Why: string): Integer;
var
  a: string;
  lvl: Integer;

  procedure Add(Lv: Integer; const T: string);
  begin
    lvl := Max(lvl, Lv);
    if Why <> '' then
      Why := Why + ' · ';
    Why := Why + T;
  end;

begin
  lvl := 0;
  Why := '';
  a := UpperCase(P.Auth);
  if (a = '') or (a = 'OPEN') or (a = 'NONE') then  {noi18n}
  begin
    if P.AutoConnect then
      Add(2, _('mạng mở tự kết nối – dễ bị điểm phát giả cùng tên'))
    else
      Add(1, _('mạng mở – dữ liệu không mã hoá trên sóng'));
  end
  else if Pos('WEP', a) > 0 then  {noi18n}
    Add(2, _('WEP bẻ được trong vài phút – đổi sang WPA2 / WPA3'))
  else if (a = 'WPAPSK') or (a = 'WPA') then  {noi18n}
    Add(2, _('WPA đời đầu (TKIP) đã lỗi thời'));
  if SameText(P.Cipher, 'TKIP') then  {noi18n}
    Add(2, _('mã hoá TKIP lỗi thời – dùng AES (CCMP)'));
  if P.HasKey and (P.KeyLen > 0) then
  begin
    if P.KeyLen < 12 then
      Add(1, Format(_('mật khẩu ngắn (%d ký tự) – nên từ 12 ký tự'), [P.KeyLen]))
    else if (P.KeyClasses <= 1) and (P.KeyLen < 16) then
      Add(1, _('mật khẩu chỉ một loại ký tự'));
  end;
  if (lvl = 0) and (Pos('SAE', a) = 0) and P.HasKey and (Pos('PSK', a) > 0) then
    Why := _('nên dùng WPA3 khi router và máy hỗ trợ');
  Result := lvl;
end;

function DurText(Sec: Int64): string;
begin
  if Sec <= 0 then
    Result := '–'
  else if Sec < 60 then
    Result := Format(_('%d giây'), [Sec])
  else if Sec < 3600 then
    Result := Format(_('%d phút'), [Sec div 60])
  else if Sec < 86400 then
    Result := Format(_('%d giờ %d phút'), [Sec div 3600, (Sec mod 3600) div 60])
  else
    Result := Format(_('%d ngày %d giờ'), [Sec div 86400, (Sec mod 86400) div 3600]);
end;

function FindProf(const P: TWifiProfiles; const Name, Ssid: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(P) do
    if (Name <> '') and SameText(P[i].Name, Name) then
      Exit(i);
  for i := 0 to High(P) do
    if (Ssid <> '') and (P[i].Ssid = Ssid) then
      Exit(i);
  Result := -1;
end;

procedure MergeSessions(var P: TWifiProfiles; const S: TWifiSessions);
var
  i, k: Integer;
  st: TDateTime;
begin
  for i := 0 to High(P) do
  begin
    P[i].Connects := 0;
    P[i].Fails := 0;
    P[i].TotalSec := 0;
  end;
  for i := 0 to High(S) do
  begin
    k := FindProf(P, S[i].Profile, S[i].Ssid);
    if k < 0 then
      Continue;
    if S[i].Failed then
    begin
      Inc(P[k].Fails);
      Continue;
    end;
    Inc(P[k].Connects);
    st := S[i].Stop;
    if st = 0 then
    begin
      if P[k].Current and ((P[k].Since = 0) or (S[i].Start > P[k].Since)) then
        P[k].Since := S[i].Start;
      if P[k].Current then
        st := Now;
    end;
    if (st > S[i].Start) and (S[i].Start > 0) then
      Inc(P[k].TotalSec, SecondsBetween(st, S[i].Start));
    if S[i].Start > P[k].LastConn then
      P[k].LastConn := S[i].Start;
  end;
end;

{ ---------------- XML đơn giản ---------------- }

function XmlUnesc(const S: string): string;
begin
  Result := StringReplace(S, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

{ nội dung thẻ <Tag> đầu tiên (bỏ tiền tố namespace), từ vị trí From }
function XmlTag(const X, Tag: string; From: Integer = 1): string;
var
  p, q, e: Integer;
begin
  Result := '';
  p := PosEx('<' + Tag + '>', X, From);
  if p = 0 then
  begin
    p := PosEx('<' + Tag + ' ', X, From);
    if p = 0 then
      Exit;
  end;
  q := PosEx('>', X, p);
  if q = 0 then
    Exit;
  if X[q - 1] = '/' then
    Exit;
  e := PosEx('</' + Tag + '>', X, q);
  if e = 0 then
    Exit;
  Result := XmlUnesc(Trim(Copy(X, q + 1, e - q - 1)));
end;

{$IFDEF WINDOWS}
{ ---------------- Windows ---------------- }

{$PACKRECORDS C}
type
  TWIfInfo = record
    InterfaceGuid: TGUID;
    strInterfaceDescription: array[0..255] of WideChar;
    isState: DWORD;
  end;
  PWIfInfo = ^TWIfInfo;
  TWIfList = record
    dwNumberOfItems, dwIndex: DWORD;
    InterfaceInfo: array[0..0] of TWIfInfo;
  end;
  PWIfList = ^TWIfList;
  TWProfInfo = record
    strProfileName: array[0..255] of WideChar;
    dwFlags: DWORD;
  end;
  PWProfInfo = ^TWProfInfo;
  TWProfList = record
    dwNumberOfItems, dwIndex: DWORD;
    ProfileInfo: array[0..0] of TWProfInfo;
  end;
  PWProfList = ^TWProfList;
  TWConn = record
    isState, wlanConnectionMode: DWORD;
    strProfileName: array[0..255] of WideChar;
  end;
  PWConn = ^TWConn;
{$PACKRECORDS DEFAULT}
  TFOpen = function(dwClientVersion: DWORD; pReserved: Pointer; out pdwNegotiatedVersion: DWORD; out phClientHandle: THandle): DWORD; stdcall;
  TFClose = function(h: THandle; pReserved: Pointer): DWORD; stdcall;
  TFEnum = function(h: THandle; pReserved: Pointer; out ppInterfaceList: PWIfList): DWORD; stdcall;
  TFProfList = function(h: THandle; const g: TGUID; pReserved: Pointer; out ppProfileList: PWProfList): DWORD; stdcall;
  TFProf = function(h: THandle; const g: TGUID; strProfileName: PWideChar; pReserved: Pointer;
    out pstrProfileXml: PWideChar; var pdwFlags: DWORD; out pdwGrantedAccess: DWORD): DWORD; stdcall;
  TFQuery = function(h: THandle; const g: TGUID; OpCode: DWORD; pReserved: Pointer; out pdwDataSize: DWORD;
    out ppData: Pointer; pOpcodeValueType: Pointer): DWORD; stdcall;
  TFFree = procedure(p: Pointer); stdcall;

const
  WLAN_PROFILE_GROUP_POLICY = 1;
  WLAN_PROFILE_USER = 2;
  WLAN_PROFILE_GET_PLAINTEXT_KEY = 4;

type
  TWlan = record
    Lib: TLibHandle;
    H: THandle;
    Open: TFOpen;
    Close: TFClose;
    Enum: TFEnum;
    ProfList: TFProfList;
    Prof: TFProf;
    Query: TFQuery;
    Free: TFFree;
  end;

function WlanStart(out W: TWlan; out Err: string): Boolean;
var
  ver: DWORD;
begin
  Result := False;
  W := Default(TWlan);
  W.Lib := LoadLibrary('wlanapi.dll');  {noi18n}
  if W.Lib = NilHandle then
  begin
    Err := _('Máy này không có dịch vụ Wi-Fi (WLAN AutoConfig).');
    Exit;
  end;
  W.Open := TFOpen(GetProcAddress(W.Lib, 'WlanOpenHandle'));  {noi18n}
  W.Close := TFClose(GetProcAddress(W.Lib, 'WlanCloseHandle'));  {noi18n}
  W.Enum := TFEnum(GetProcAddress(W.Lib, 'WlanEnumInterfaces'));  {noi18n}
  W.ProfList := TFProfList(GetProcAddress(W.Lib, 'WlanGetProfileList'));  {noi18n}
  W.Prof := TFProf(GetProcAddress(W.Lib, 'WlanGetProfile'));  {noi18n}
  W.Query := TFQuery(GetProcAddress(W.Lib, 'WlanQueryInterface'));  {noi18n}
  W.Free := TFFree(GetProcAddress(W.Lib, 'WlanFreeMemory'));  {noi18n}
  if (W.Open = nil) or (W.Enum = nil) or (W.ProfList = nil) or (W.Prof = nil) or (W.Free = nil) then
  begin
    Err := _('Windows này thiếu WLAN API.');
    FreeLibrary(W.Lib);
    Exit;
  end;
  if W.Open(2, nil, ver, W.H) <> 0 then
  begin
    Err := _('Dịch vụ WLAN AutoConfig chưa chạy (services.msc › WLAN AutoConfig).');
    FreeLibrary(W.Lib);
    Exit;
  end;
  Result := True;
end;

procedure WlanStop(var W: TWlan);
begin
  if Assigned(W.Close) then
    W.Close(W.H, nil);
  FreeLibrary(W.Lib);
end;

{ XML của hồ sơ (Plain = xin khoá rõ); Protected = khoá trả về vẫn bị mã hoá }
function GetProfXml(var W: TWlan; const G: TGUID; const Name: string; Plain: Boolean; out Flags: DWORD): string;
var
  wn: UnicodeString;
  px: PWideChar;
  acc: DWORD;
begin
  Result := '';
  wn := UTF8Decode(Name);
  Flags := 0;
  if Plain then
    Flags := WLAN_PROFILE_GET_PLAINTEXT_KEY;
  if W.Prof(W.H, G, PWideChar(wn), nil, px, Flags, acc) = 0 then
  begin
    Result := UTF8Encode(UnicodeString(px));
    W.Free(px);
  end;
end;

{ SYSTEMTIME (16 byte) trong registry NetworkList }
function RegSysTime(R: TRegistry; const V: string): TDateTime;
var
  st: array[0..7] of Word;
begin
  Result := 0;
  try
    if R.ValueExists(V) and (R.GetDataSize(V) >= 16) then
    begin
      R.ReadBinaryData(V, st, 16);
      if (st[0] >= 2000) and (st[1] in [1..12]) then
        Result := EncodeDate(st[0], st[1], st[3]) + EncodeTime(st[4] mod 24, st[5] mod 60, st[6] mod 60, 0);
    end;
  except
    Result := 0;
  end;
end;

procedure ReadNetworkList(var P: TWifiProfiles);
const
  KEY = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\NetworkList\Profiles';  {noi18n}
var
  r: TRegistry;
  sub: TStringList;
  i, k: Integer;
  nm: string;
  c, l: TDateTime;
begin
  r := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  sub := TStringList.Create;
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if not r.OpenKeyReadOnly(KEY) then
      Exit;
    r.GetKeyNames(sub);
    r.CloseKey;
    for i := 0 to sub.Count - 1 do
      if r.OpenKeyReadOnly(KEY + '\' + sub[i]) then
      try
        if r.ValueExists('NameType') and (r.ReadInteger('NameType') <> 71) then  {noi18n}
          Continue;
        nm := r.ReadString('ProfileName');  {noi18n}
        c := RegSysTime(r, 'DateCreated');  {noi18n}
        l := RegSysTime(r, 'DateLastConnected');  {noi18n}
        // Windows đặt tên "Tên 2", "Tên 3" khi trùng – so cả tên gốc
        for k := 0 to High(P) do
          if SameText(P[k].Name, nm) or SameText(P[k].Ssid, nm) then
          begin
            if (c > 0) and ((P[k].Created = 0) or (c < P[k].Created)) then
              P[k].Created := c;
            if l > P[k].LastConn then
              P[k].LastConn := l;
          end;
      finally
        r.CloseKey;
      end;
  finally
    sub.Free;
    r.Free;
  end;
end;

function ListWin(out P: TWifiProfiles; out Err: string; WithStrength: Boolean): Boolean;
var
  w: TWlan;
  il: PWIfList;
  info: PWIfInfo;
  pl: PWProfList;
  pi: PWProfInfo;
  i, j: Integer;
  x, key, cur, ifn: string;
  fl, sz: DWORD;
  data: Pointer;
  pr: TWifiProfile;
begin
  Result := False;
  P := nil;
  if not WlanStart(w, Err) then
    Exit;
  try
    if w.Enum(w.H, nil, il) <> 0 then
    begin
      Err := _('Không đọc được danh sách card Wi-Fi.');
      Exit;
    end;
    try
      if il^.dwNumberOfItems = 0 then
      begin
        Err := _('Không có card Wi-Fi (hoặc card đang tắt).');
        Exit;
      end;
      for i := 0 to Integer(il^.dwNumberOfItems) - 1 do
      begin
        info := @il^.InterfaceInfo[0];
        Inc(info, i);
        ifn := UTF8Encode(UnicodeString(PWideChar(@info^.strInterfaceDescription[0])));
        cur := '';
        if Assigned(w.Query) and (w.Query(w.H, info^.InterfaceGuid, 7, nil, sz, data, nil) = 0) then
        begin
          if PWConn(data)^.isState = 1 then
            cur := UTF8Encode(UnicodeString(PWideChar(@PWConn(data)^.strProfileName[0])));
          w.Free(data);
        end;
        if w.ProfList(w.H, info^.InterfaceGuid, nil, pl) <> 0 then
          Continue;
        try
          for j := 0 to Integer(pl^.dwNumberOfItems) - 1 do
          begin
            pi := @pl^.ProfileInfo[0];
            Inc(pi, j);
            pr := Default(TWifiProfile);
            pr.Name := UTF8Encode(UnicodeString(PWideChar(@pi^.strProfileName[0])));
            if FindProf(P, pr.Name, '') >= 0 then
              Continue;   // cùng hồ sơ trên nhiều card
            pr.AllUsers := (pi^.dwFlags and WLAN_PROFILE_USER) = 0;
            pr.Iface := ifn;
            x := GetProfXml(w, info^.InterfaceGuid, pr.Name, WithStrength, fl);
            pr.Ssid := XmlTag(XmlTag(x, 'SSID'), 'name');  {noi18n}
            if pr.Ssid = '' then
              pr.Ssid := pr.Name;
            pr.Hidden := SameText(XmlTag(x, 'nonBroadcast'), 'true');  {noi18n}
            pr.AutoConnect := not SameText(XmlTag(x, 'connectionMode'), 'manual');  {noi18n}
            pr.Auth := XmlTag(x, 'authentication');  {noi18n}
            pr.Cipher := XmlTag(x, 'encryption');  {noi18n}
            pr.Enterprise := SameText(XmlTag(x, 'useOneX'), 'true');  {noi18n}
            pr.RandomMac := SameText(XmlTag(XmlTag(x, 'MacRandomization'), 'enableRandomization'), 'true');  {noi18n}
            key := XmlTag(x, 'keyMaterial');  {noi18n}
            pr.HasKey := (XmlTag(x, 'sharedKey') <> '') or (key <> '');  {noi18n}
            if pr.HasKey and WithStrength and not SameText(XmlTag(x, 'protected'), 'true') then  {noi18n}
            begin
              pr.KeyLen := Length(UTF8Decode(key));
              pr.KeyClasses := KeyClassCount(key);
            end;
            key := '';
            x := '';
            pr.Current := (cur <> '') and SameText(cur, pr.Name);
            SetLength(P, Length(P) + 1);
            P[High(P)] := pr;
          end;
        finally
          w.Free(pl);
        end;
      end;
      Result := True;
    finally
      w.Free(il);
    end;
  finally
    WlanStop(w);
  end;
  ReadNetworkList(P);
end;

function KeyWin(const Name: string; out Key: string; out NeedAdmin: Boolean; out Err: string): Boolean;
var
  w: TWlan;
  il: PWIfList;
  info: PWIfInfo;
  i: Integer;
  x: string;
  fl: DWORD;
begin
  Result := False;
  Key := '';
  NeedAdmin := False;
  if not WlanStart(w, Err) then
    Exit;
  try
    if w.Enum(w.H, nil, il) <> 0 then
      Exit;
    try
      for i := 0 to Integer(il^.dwNumberOfItems) - 1 do
      begin
        info := @il^.InterfaceInfo[0];
        Inc(info, i);
        x := GetProfXml(w, info^.InterfaceGuid, Name, True, fl);
        if x = '' then
          Continue;
        if SameText(XmlTag(x, 'protected'), 'true') then  {noi18n}
        begin
          NeedAdmin := True;
          Err := _('Windows chỉ cho đọc khoá của hồ sơ này khi có quyền quản trị.');
          Exit;
        end;
        Key := XmlTag(x, 'keyMaterial');  {noi18n}
        Result := True;
        Exit;
      end;
      Err := _('Không tìm thấy hồ sơ Wi-Fi này.');
    finally
      w.Free(il);
    end;
  finally
    WlanStop(w);
  end;
end;

{ ISO 8601 UTC của nhật ký sự kiện → giờ máy }
function EvtTime(const S: string): TDateTime;
var
  t: string;
begin
  Result := 0;
  t := Copy(S, 1, 19);
  if Length(t) < 19 then
    Exit;
  try
    Result := EncodeDate(StrToInt(Copy(t, 1, 4)), StrToInt(Copy(t, 6, 2)), StrToInt(Copy(t, 9, 2))) +
      EncodeTime(StrToInt(Copy(t, 12, 2)), StrToInt(Copy(t, 15, 2)), StrToInt(Copy(t, 18, 2)), 0);
    Result := UniversalTimeToLocal(Result);
  except
    Result := 0;
  end;
end;

function EvtData(const E, Name: string): string;
var
  p, q, e2: Integer;
begin
  Result := '';
  p := Pos('Name=''' + Name + '''', E);  {noi18n}
  if p = 0 then
    p := Pos('Name="' + Name + '"', E);  {noi18n}
  if p = 0 then
    Exit;
  q := PosEx('>', E, p);
  if (q = 0) or (E[q - 1] = '/') then
    Exit;
  e2 := PosEx('</Data>', E, q);  {noi18n}
  if e2 > 0 then
    Result := XmlUnesc(Copy(E, q + 1, e2 - q - 1));
end;

function SessionsWin(out S: TWifiSessions; out Err: string; MaxEvents: Integer): Boolean;
var
  outp, ev, tm, cid: string;
  rc, p, q, id, i: Integer;
  open_: TStringList;
  ss: TWifiSession;
  t: TDateTime;
begin
  S := nil;
  Err := '';
  rc := RunCapture('wevtutil', ['qe', 'Microsoft-Windows-WLAN-AutoConfig/Operational',  {noi18n}
    '/q:*[System[(EventID=8001 or EventID=8002 or EventID=8003)]]', '/f:xml', '/rd:true', '/c:' + IntToStr(MaxEvents)], outp, 30000);  {noi18n}
  if rc <> 0 then
  begin
    Err := _('Không đọc được nhật ký kết nối Wi-Fi (WLAN AutoConfig).');
    Exit(False);
  end;
  // /rd:true: mới nhất trước → đi từ cũ tới mới để ghép kết nối – ngắt theo ConnectionId
  open_ := TStringList.Create;
  try
    p := Length(outp);
    while p > 0 do
    begin
      p := RPosEx('<Event ', outp, p);  {noi18n}
      if p = 0 then
        Break;
      q := PosEx('</Event>', outp, p);  {noi18n}
      if q = 0 then
        q := Length(outp);
      ev := Copy(outp, p, q - p);
      Dec(p);
      id := StrToIntDef(XmlTag(ev, 'EventID'), 0);  {noi18n}
      i := Pos('SystemTime=', ev);  {noi18n}
      tm := '';
      if i > 0 then
        tm := Copy(ev, i + 12, 19);
      t := EvtTime(tm);
      cid := EvtData(ev, 'ConnectionId');  {noi18n}
      case id of
        8001:
          begin
            ss := Default(TWifiSession);
            ss.Profile := EvtData(ev, 'ProfileName');  {noi18n}
            ss.Ssid := EvtData(ev, 'SSID');  {noi18n}
            ss.Bssid := UpperCase(StringReplace(EvtData(ev, 'BSSID'), '-', ':', [rfReplaceAll]));  {noi18n}
            ss.Start := t;
            SetLength(S, Length(S) + 1);
            S[High(S)] := ss;
            open_.Values[cid] := IntToStr(High(S));
          end;
        8003:
          begin
            i := StrToIntDef(open_.Values[cid], -1);
            if (i >= 0) and (S[i].Stop = 0) then
            begin
              S[i].Stop := t;
              S[i].Reason := EvtData(ev, 'Reason');  {noi18n}
            end;
          end;
        8002:
          begin
            ss := Default(TWifiSession);
            ss.Profile := EvtData(ev, 'ProfileName');  {noi18n}
            ss.Ssid := EvtData(ev, 'SSID');  {noi18n}
            ss.Start := t;
            ss.Failed := True;
            ss.Reason := EvtData(ev, 'FailureReason');  {noi18n}
            SetLength(S, Length(S) + 1);
            S[High(S)] := ss;
          end;
      end;
    end;
  finally
    open_.Free;
  end;
  // mới nhất trước
  for i := 0 to (Length(S) div 2) - 1 do
  begin
    ss := S[i];
    S[i] := S[High(S) - i];
    S[High(S) - i] := ss;
  end;
  Result := True;
end;
{$ENDIF}

{$IFDEF UNIX}
{ ---------------- Linux (NetworkManager) ---------------- }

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

function NmGet(const Nm, Uuid, Fields: string; Secrets: Boolean; out V: string): Boolean;
var
  args: array of string;
begin
  if Secrets then
    args := ['-s', '-g', Fields, 'connection', 'show', 'uuid', Uuid]  {noi18n}
  else
    args := ['-g', Fields, 'connection', 'show', 'uuid', Uuid];  {noi18n}
  Result := RunCapture(Nm, args, V, 15000) = 0;
  V := TrimRight(V);
end;

function NmKeyMgmt(const K: string): string;
begin
  if K = '' then
    Result := 'open'  {noi18n}
  else if K = 'wpa-psk' then  {noi18n}
    Result := 'WPA2PSK'  {noi18n}
  else if K = 'sae' then  {noi18n}
    Result := 'WPA3SAE'  {noi18n}
  else if K = 'owe' then  {noi18n}
    Result := 'OWE'  {noi18n}
  else if K = 'none' then  {noi18n}
    Result := 'WEP'  {noi18n}
  else if Pos('eap', K) > 0 then  {noi18n}
    Result := 'WPA2'  {noi18n}
  else
    Result := K;
end;

function ListLinux(out P: TWifiProfiles; out Err: string; WithStrength: Boolean): Boolean;
var
  nm, outp, v, key: string;
  sl, gl: TStringList;
  f: TStringArray;
  i: Integer;
  pr: TWifiProfile;
  ts: Int64;
begin
  Result := False;
  P := nil;
  nm := FindTool('nmcli');  {noi18n}
  if nm = '' then
  begin
    Err := _('Không có nmcli (NetworkManager) để đọc hồ sơ Wi-Fi.');
    Exit;
  end;
  if RunCapture(nm, ['-t', '-f', 'NAME,UUID,TYPE,TIMESTAMP,AUTOCONNECT,ACTIVE,DEVICE', 'connection', 'show'], outp, 15000) <> 0 then  {noi18n}
  begin
    Err := _('nmcli không đọc được danh sách kết nối.');
    Exit;
  end;
  sl := TStringList.Create;
  gl := TStringList.Create;
  try
    sl.Text := outp;
    for i := 0 to sl.Count - 1 do
    begin
      f := SplitNm(sl[i]);
      if (Length(f) < 7) or (f[2] <> '802-11-wireless') then  {noi18n}
        Continue;
      pr := Default(TWifiProfile);
      pr.Name := f[0];
      ts := StrToInt64Def(f[3], 0);
      if ts > 0 then
        pr.LastConn := UnixToDateTime(ts, False);
      pr.AutoConnect := f[4] = 'yes';  {noi18n}
      pr.Current := f[5] = 'yes';  {noi18n}
      pr.Iface := f[6];
      pr.AllUsers := True;
      if NmGet(nm, f[1], '802-11-wireless.ssid,802-11-wireless.hidden,802-11-wireless-security.key-mgmt,' +  {noi18n}
        '802-11-wireless.cloned-mac-address,802-11-wireless-security.pairwise,connection.permissions', False, v) then  {noi18n}
      begin
        gl.Text := v;
        while gl.Count < 6 do
          gl.Add('');
        pr.Ssid := gl[0];
        pr.Hidden := gl[1] = 'yes';  {noi18n}
        pr.Auth := NmKeyMgmt(gl[2]);
        pr.RandomMac := (gl[3] = 'random') or (gl[3] = 'stable');  {noi18n}
        pr.Cipher := UpperCase(StringReplace(gl[4], 'ccmp', 'AES', []));  {noi18n}
        pr.AllUsers := gl[5] = '';
      end;
      if pr.Ssid = '' then
        pr.Ssid := pr.Name;
      pr.Enterprise := Pos('802.1X', AuthName(pr.Auth)) > 0;  {noi18n}
      pr.HasKey := (QrAuthType(pr.Auth) <> 'nopass') and not pr.Enterprise;  {noi18n}
      if pr.HasKey and WithStrength and NmGet(nm, f[1], '802-11-wireless-security.psk', True, key) and (key <> '') then
      begin
        pr.KeyLen := Length(UTF8Decode(key));
        pr.KeyClasses := KeyClassCount(key);
      end;
      key := '';
      SetLength(P, Length(P) + 1);
      P[High(P)] := pr;
    end;
  finally
    gl.Free;
    sl.Free;
  end;
  Result := True;
end;

function KeyLinux(const Name: string; out Key: string; out NeedAdmin: Boolean; out Err: string): Boolean;
var
  nm: string;
begin
  Result := False;
  NeedAdmin := False;
  Key := '';
  nm := FindTool('nmcli');  {noi18n}
  if nm = '' then
  begin
    Err := _('Không có nmcli (NetworkManager) để đọc hồ sơ Wi-Fi.');
    Exit;
  end;
  if (RunCapture(nm, ['-s', '-g', '802-11-wireless-security.psk,802-11-wireless-security.wep-key0', 'connection', 'show', 'id', Name],  {noi18n}
    Key, 15000) <> 0) then
  begin
    Err := _('NetworkManager không cho đọc khoá (cần quyền quản trị / polkit).');
    NeedAdmin := True;
    Exit;
  end;
  Key := Trim(StringReplace(Key, LineEnding, '', [rfReplaceAll]));
  if Key = '' then
  begin
    Err := _('NetworkManager không trả khoá (khoá lưu trong ví của người dùng khác hoặc cần quyền quản trị).');
    NeedAdmin := True;
    Exit;
  end;
  Result := True;
end;
{$ENDIF}

function ListWifiProfiles(out P: TWifiProfiles; out Err: string; WithStrength: Boolean): Boolean;
begin
  Err := '';
  P := nil;
  {$IFDEF WINDOWS}
  Result := ListWin(P, Err, WithStrength);
  {$ELSE}
  {$IFDEF DARWIN}
  Err := _('macOS: chưa hỗ trợ đọc hồ sơ Wi-Fi (khoá nằm trong Keychain).');
  Result := False;
  {$ELSE}
  Result := ListLinux(P, Err, WithStrength);
  {$ENDIF}
  {$ENDIF}
end;

function ListWifiSessions(out S: TWifiSessions; out Err: string; MaxEvents: Integer): Boolean;
begin
  S := nil;
  Err := '';
  {$IFDEF WINDOWS}
  Result := SessionsWin(S, Err, MaxEvents);
  {$ELSE}
  Err := _('Lịch sử kết nối chi tiết chỉ có trên Windows; Linux chỉ có lần kết nối cuối.');
  Result := False;
  {$ENDIF}
end;

function ProfileKey(const Name: string; out Key: string; out NeedAdmin: Boolean; out Err: string): Boolean;
begin
  Key := '';
  Err := '';
  NeedAdmin := False;
  {$IFDEF WINDOWS}
  Result := KeyWin(Name, Key, NeedAdmin, Err);
  {$ELSE}
  {$IFDEF DARWIN}
  Err := _('macOS: chưa hỗ trợ đọc hồ sơ Wi-Fi (khoá nằm trong Keychain).');
  Result := False;
  {$ELSE}
  Result := KeyLinux(Name, Key, NeedAdmin, Err);
  {$ENDIF}
  {$ENDIF}
end;

{ ---------------- thẻ Wi-Fi in được ---------------- }

function HEsc(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function WifiCardHtml(const Ssid, Auth, Key: string; Hidden, ShowKey: Boolean; Kind: TWifiCardKind;
  const Title, Note: string; Clean: Boolean): string;
var
  q, card, ttl, keyLine, foot: string;
  n, i: Integer;
begin
  q := WifiQrText(Ssid, Auth, Key, Hidden);
  ttl := Title;
  if ttl = '' then
    ttl := _('Wi-Fi miễn phí');
  keyLine := '';
  if QrAuthType(Auth) = 'nopass' then  {noi18n}
    keyLine := '<div class="k"><span>' + HEsc(_('Mật khẩu')) + '</span><b>' + HEsc(_('không cần')) + '</b></div>'  {noi18n}
  else if ShowKey then
    keyLine := '<div class="k"><span>' + HEsc(_('Mật khẩu')) + '</span><b class="mono">' + HEsc(Key) + '</b></div>';  {noi18n}
  foot := '';
  if not Clean then
    foot := '<div class="by">' + HEsc(AppName) + ' · tinsoftware.net</div>';  {noi18n}
  card := '<div class="card"><h1>' + HEsc(ttl) + '</h1>' +  {noi18n}
    '<div class="qr">' + IfThen(q <> '', QrSvg(QrEncode(q), '100%'), '') + '</div>' +  {noi18n}
    '<div class="k"><span>' + HEsc(_('Tên mạng')) + '</span><b>' + HEsc(Ssid) + '</b></div>' + keyLine +  {noi18n}
    '<p class="hint">' + HEsc(_('Mở camera điện thoại, quét mã để kết nối.')) + '</p>' +  {noi18n}
    IfThen(Note <> '', '<p class="note">' + HEsc(Note) + '</p>', '') + foot + '</div>';  {noi18n}
  case Kind of
    wcCard: n := 1;
    wcTent: n := 2;
  else
    n := 4;
  end;
  Result := '<!DOCTYPE html><html lang="' + IfThen(IsVi, 'vi', CurLang) + '"><head><meta charset="utf-8"><title>' +  {noi18n}
    HEsc(ttl + ' – ' + Ssid) + '</title><style>' +  {noi18n}
    '@page{size:A4;margin:10mm}body{margin:0;font-family:"Exo 2","Segoe UI",Arial,sans-serif;color:#111}' +  {noi18n}
    '.sheet{display:grid;gap:8mm;justify-content:center;' +  {noi18n}
    IfThen(Kind = wcA4, 'grid-template-columns:90mm 90mm', 'grid-template-columns:100mm') + '}' +  {noi18n}
    '.card{border:1px dashed #999;border-radius:4mm;padding:6mm;text-align:center;page-break-inside:avoid}' +  {noi18n}
    IfThen(Kind = wcTent, '.card:first-child{transform:rotate(180deg)}', '') +  {noi18n}
    'h1{font-family:"Chakra Petch","Exo 2",sans-serif;font-size:7mm;margin:0 0 4mm}' +  {noi18n}
    '.qr{width:' + IfThen(Kind = wcA4, '42mm', '55mm') + ';margin:0 auto 4mm}.qr svg{display:block;width:100%;height:auto}' +  {noi18n}
    '.k{display:flex;justify-content:space-between;gap:4mm;border-top:1px solid #ddd;padding:2mm 0;font-size:4.2mm}' +  {noi18n}
    '.k span{color:#555}.k b{word-break:break-all;text-align:right}.mono{font-family:Consolas,"DejaVu Sans Mono",monospace}' +  {noi18n}
    '.hint{font-size:3.4mm;color:#333;margin:3mm 0 0}.note{font-size:3.2mm;color:#555;margin:2mm 0 0}' +  {noi18n}
    '.by{font-size:2.6mm;color:#999;margin-top:3mm}@media screen{body{padding:10mm;background:#f3f4f6}.card{background:#fff}}' +  {noi18n}
    '</style></head><body><div class="sheet">';  {noi18n}
  for i := 1 to n do
    Result := Result + card;
  Result := Result + '</div></body></html>';  {noi18n}
end;

{ ---------------- xuất (không có khoá) ---------------- }

function DtText(D: TDateTime): string;
begin
  if D <= 0 then
    Result := '–'
  else
    Result := FormatDateTime('yyyy-mm-dd hh:nn', D);  {noi18n}
end;

function WifiProfilesText(const P: TWifiProfiles): string;
var
  i, lv: Integer;
  why: string;
begin
  Result := Format(_('Hồ sơ Wi-Fi đã lưu trên máy này: %d'), [Length(P)]) + LineEnding;
  for i := 0 to High(P) do
  begin
    lv := ProfileRisk(P[i], why);
    Result := Result + LineEnding + IfThen(P[i].Current, '* ', '  ') + P[i].Ssid +
      IfThen(P[i].Name <> P[i].Ssid, ' (' + P[i].Name + ')', '') + LineEnding +
      '    ' + AuthName(P[i].Auth) + IfThen(P[i].Cipher <> '', ' · ' + P[i].Cipher, '') +
      ' · ' + IfThen(P[i].AutoConnect, _('tự kết nối'), _('kết nối tay')) +
      IfThen(P[i].Hidden, ' · ' + _('mạng ẩn'), '') + IfThen(P[i].RandomMac, ' · ' + _('MAC ngẫu nhiên'), '') + LineEnding +
      '    ' + Format(_('tạo %s · lần cuối %s · %d lần · tổng %s'),
        [DtText(P[i].Created), DtText(P[i].LastConn), P[i].Connects, DurText(P[i].TotalSec)]) + LineEnding;
    if why <> '' then
      Result := Result + '    ' + IfThen(lv >= 2, '[!] ', IfThen(lv = 1, '[?] ', '    ')) + why + LineEnding;  {noi18n}
  end;
end;

function WifiProfilesJson(const P: TWifiProfiles): string;
var
  a: TJSONArray;
  o: TJSONObject;
  i, lv: Integer;
  why: string;

  function Iso(D: TDateTime): TJSONData;
  begin
    if D <= 0 then
      Result := TJSONNull.Create
    else
      Result := TJSONString.Create(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', D));  {noi18n}
  end;

begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(P) do
    begin
      lv := ProfileRisk(P[i], why);
      o := TJSONObject.Create;
      o.Add('name', P[i].Name);  {noi18n}
      o.Add('ssid', P[i].Ssid);  {noi18n}
      o.Add('auth', P[i].Auth);  {noi18n}
      o.Add('security', AuthName(P[i].Auth));  {noi18n}
      o.Add('cipher', P[i].Cipher);  {noi18n}
      o.Add('autoConnect', P[i].AutoConnect);  {noi18n}
      o.Add('hidden', P[i].Hidden);  {noi18n}
      o.Add('randomMac', P[i].RandomMac);  {noi18n}
      o.Add('allUsers', P[i].AllUsers);  {noi18n}
      o.Add('enterprise', P[i].Enterprise);  {noi18n}
      o.Add('hasKey', P[i].HasKey);  {noi18n}
      o.Add('created', Iso(P[i].Created));  {noi18n}
      o.Add('lastConnected', Iso(P[i].LastConn));  {noi18n}
      o.Add('connects', P[i].Connects);  {noi18n}
      o.Add('failures', P[i].Fails);  {noi18n}
      o.Add('totalSeconds', P[i].TotalSec);  {noi18n}
      o.Add('connected', P[i].Current);  {noi18n}
      o.Add('risk', lv);  {noi18n}
      o.Add('advice', why);  {noi18n}
      a.Add(o);
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

{ ---------------- bản mẫu ---------------- }

function DemoWifiProfiles: TWifiProfiles;

  procedure Add(const Ssid, Auth, Cipher: string; Auto, Hid, Rnd, Cur: Boolean; KLen, KCls, DaysAgoCreated: Integer; LastHoursAgo: Double);
  var
    p: TWifiProfile;
  begin
    p := Default(TWifiProfile);
    p.Name := Ssid;
    p.Ssid := Ssid;
    p.Auth := Auth;
    p.Cipher := Cipher;
    p.AutoConnect := Auto;
    p.Hidden := Hid;
    p.RandomMac := Rnd;
    p.Current := Cur;
    p.Enterprise := Pos('802.1X', AuthName(Auth)) > 0;  {noi18n}
    p.HasKey := (QrAuthType(Auth) <> 'nopass') and not p.Enterprise;  {noi18n}
    p.KeyLen := KLen;
    p.KeyClasses := KCls;
    p.Created := Now - DaysAgoCreated - 0.3;
    p.LastConn := Now - LastHoursAgo / 24;
    p.Iface := 'Wi-Fi';  {noi18n}
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := p;
  end;

begin
  Result := nil;
  Add('VanPhong-5G', 'WPA2PSK', 'AES', True, False, False, True, 16, 4, 412, 0.1);  {noi18n}
  Add('VanPhong-Khach', 'WPA3SAE', 'AES', True, False, True, False, 14, 3, 120, 30);  {noi18n}
  Add('Kho-Camera', 'WPA2PSK', 'AES', False, True, False, False, 8, 1, 300, 24 * 21);  {noi18n}
  Add('CafeSach', 'open', 'none', True, False, True, False, 0, 0, 60, 24 * 6);  {noi18n}
  Add('Nha-Rieng', 'WPA2PSK', 'AES', True, False, False, False, 12, 2, 700, 24 * 2);  {noi18n}
  Add('CongTy-NV', 'WPA2', 'AES', True, False, False, False, 0, 0, 200, 24 * 3);  {noi18n}
  Add('MayIn-Cu', 'WPAPSK', 'TKIP', False, False, False, False, 10, 2, 900, 24 * 180);  {noi18n}
end;

function DemoWifiSessions: TWifiSessions;
var
  d: Integer;

  procedure Add(const Ssid: string; StartHoursAgo, Hours: Double; Failed: Boolean = False);
  var
    s: TWifiSession;
  begin
    s := Default(TWifiSession);
    s.Profile := Ssid;
    s.Ssid := Ssid;
    s.Bssid := '02:1A:2B:3C:4D:' + IntToHex(Length(Ssid) * 7 mod 256, 2);  {noi18n}
    s.Start := Now - StartHoursAgo / 24;
    if Hours > 0 then
      s.Stop := s.Start + Hours / 24;
    s.Failed := Failed;
    if Failed then
      s.Reason := _('Sai mật khẩu hoặc điểm phát từ chối');
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := s;
  end;

begin
  Result := nil;
  Add('VanPhong-5G', 2.6, 0);
  for d := 1 to 9 do
    Add('VanPhong-5G', d * 24 + 1.5, 8.5);
  Add('VanPhong-Khach', 30, 0.6);
  Add('VanPhong-Khach', 31, 0, True);
  Add('Nha-Rieng', 48, 5.2);
  Add('Nha-Rieng', 72, 4.1);
  Add('CongTy-NV', 72 + 6, 1.0);
  Add('CafeSach', 24 * 6, 1.5);
  Add('Kho-Camera', 24 * 21, 0.2);
end;

function DemoKey(const Name: string): string;
begin
  if Name = 'VanPhong-Khach' then  {noi18n}
    Result := 'Khach@2026!xin'  {noi18n}
  else if Name = 'Kho-Camera' then  {noi18n}
    Result := '12345678'  {noi18n}
  else
    Result := 'Demo-' + Name + '#2026';  {noi18n}
end;

end.
