{ tNetKit – DHCP & điểm phát lạ, THỤ ĐỘNG (không gửi gói lạ, không cần quyền quản trị, không bắt gói):
  - DHCP: máy chủ DHCP đã cấp địa chỉ cho từng card của máy này (THostAdapter.DhcpServer) so với danh sách máy chủ DHCP
    đã duyệt → máy chủ DHCP lạ (rogue DHCP: router Wi-Fi cắm nhầm cổng LAN, máy ảo bật NAT, kẻ tấn công…). Ghi lịch sử
    máy chủ đã thấy (`dhcpSeen`) để phát hiện cả lúc app không mở.
  - Wi-Fi: từ khảo sát thụ động (tnk_wifi.ScanWifi) – điểm phát (BSSID) chưa duyệt đang phát tên mạng (SSID) của bạn;
    cùng tên nhưng bảo mật yếu hơn (mở / WEP / WPA) = nghi mạng giả (evil twin). Danh sách điểm phát đã duyệt + tên mạng
    theo dõi do người dùng chọn (DUYỆT TẤT CẢ lần đầu).
  Cấu hình & lịch sử: rogue.json. Không LCL. }
unit tnk_rogue;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, DateUtils, fpjson, jsonparser, tnk_wifi, tnk_watch, tnk_host;

type
  TDhcpObs = record
    Server, Adapter, Ip: string;     // máy chủ DHCP · card · IP được cấp
  end;
  TDhcpObsArray = array of TDhcpObs;

  TDhcpSeen = record
    Server, Adapter: string;
    First, Last: TDateTime;
  end;

  TRogueKind = (rkDhcpNew, rkDhcpUnknown, rkApUnknown, rkApWeaker, rkApOpen);

  TRogueFinding = record
    Kind: TRogueKind;
    Level: Integer;                  // 0 thông tin · 1 cần chú ý · 2 nghiêm trọng
    Key: string;                     // khoá chống lặp cảnh báo
    Title, Detail, Advice: string;
  end;
  TRogueFindings = array of TRogueFinding;

  TRogueCfg = class
  public
    DhcpOk: TStringList;             // máy chủ DHCP đã duyệt
    Ssids: TStringList;              // tên mạng (SSID) của bạn – theo dõi
    ApOk: TStringList;               // BSSID đã duyệt (chữ thường)
    Seen: array of TDhcpSeen;
    Alerted: string;                 // khoá đã cảnh báo, cách nhau bởi |
    LastCheck: TDateTime;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const FileName: string);
    procedure Save(const FileName: string);
    procedure NoteDhcp(const Obs: TDhcpObsArray);
    { duyệt mọi thứ đang thấy: máy chủ DHCP hiện tại, tên mạng đang kết nối (nếu chưa theo dõi tên nào) + mọi BSSID của tên mạng theo dõi }
    procedure ApproveAll(const Obs: TDhcpObsArray; const Aps: TWifiAps);
    procedure ApproveAp(const Bssid: string);
  end;

function RogueFile: string;
{ máy chủ DHCP đã cấp IP cho từng card đang kết nối của máy này }
function DhcpObsOf(H: THostInfo): TDhcpObsArray;
function SecRank(const Sec: string): Integer;
function CheckRogue(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const Aps: TWifiAps): TRogueFindings;
{ cảnh báo mới (chưa có trong Cfg.Alerted – cập nhật Alerted; phát hiện hết thì xoá khoá để lần sau cảnh báo lại) }
function BuildRogueAlerts(Cfg: TRogueCfg; const F: TRogueFindings): TAlertArray;
function RogueText(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const Aps: TWifiAps; const F: TRogueFindings): string;
function RogueJson(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const F: TRogueFindings): string;
function RogueLevel(const F: TRogueFindings): Integer;
procedure DemoRogue(Cfg: TRogueCfg; out Obs: TDhcpObsArray; out Aps: TWifiAps);

implementation

uses
  tnk_i18n, tnk_sys, tnk_model;

function RogueFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'rogue.json';  {noi18n}
end;

function DhcpObsOf(H: THostInfo): TDhcpObsArray;
var
  i: Integer;
  a: THostAdapter;
begin
  Result := nil;
  if H = nil then
    Exit;
  for i := 0 to High(H.Adapters) do
  begin
    a := H.Adapters[i];
    if (a.Dhcp <> 1) or (a.DhcpServer = '') or not (a.State in [asUp, asUnknown]) then
      Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Server := a.DhcpServer;
    Result[High(Result)].Adapter := a.Name;
    if Length(a.Ipv4) > 0 then
      Result[High(Result)].Ip := Copy(a.Ipv4[0], 1, Pos('/', a.Ipv4[0] + '/') - 1);
  end;
end;

function NormMac(const M: string): string;
begin
  Result := LowerCase(StringReplace(Trim(M), '-', ':', [rfReplaceAll]));
end;

function SecRank(const Sec: string): Integer;
var
  u: string;
begin
  u := UpperCase(Sec);
  if (Pos('WPA3', u) > 0) or (Pos('SAE', u) > 0) or (Pos('OWE', u) > 0) then  {noi18n}
    Result := 4
  else if (Pos('WPA2', u) > 0) or (Pos('RSN', u) > 0) then  {noi18n}
    Result := 3
  else if Pos('WPA', u) > 0 then  {noi18n}
    Result := 2
  else if Pos('WEP', u) > 0 then  {noi18n}
    Result := 1
  else
    Result := 0;
end;

constructor TRogueCfg.Create;
begin
  DhcpOk := TStringList.Create;
  DhcpOk.CaseSensitive := False;
  Ssids := TStringList.Create;
  Ssids.CaseSensitive := True;
  ApOk := TStringList.Create;
  ApOk.CaseSensitive := False;
end;

destructor TRogueCfg.Destroy;
begin
  DhcpOk.Free;
  Ssids.Free;
  ApOk.Free;
  inherited Destroy;
end;

procedure ReadList(O: TJSONObject; const Name: string; L: TStringList);
var
  a: TJSONArray;
  i: Integer;
begin
  L.Clear;
  if O.Find(Name, a) then
    for i := 0 to a.Count - 1 do
      if a.Items[i].JSONType = jtString then
        L.Add(a.Strings[i]);
end;

function ListJson(L: TStringList): TJSONArray;
var
  i: Integer;
begin
  Result := TJSONArray.Create;
  for i := 0 to L.Count - 1 do
    Result.Add(L[i]);
end;

function ParseIso(const T: string): TDateTime;
begin
  if not TryISO8601ToDate(T, Result, False) then
    Result := 0;
end;

procedure TRogueCfg.Load(const FileName: string);
var
  sl: TStringList;
  d: TJSONData;
  o: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  if not FileExists(FileName) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(FileName);
      d := GetJSON(sl.Text);
    except
      d := nil;
    end;
    if (d = nil) or (d.JSONType <> jtObject) then
      Exit;
    o := TJSONObject(d);
    ReadList(o, 'dhcpOk', DhcpOk);  {noi18n}
    ReadList(o, 'ssids', Ssids);  {noi18n}
    ReadList(o, 'apOk', ApOk);  {noi18n}
    Alerted := o.Get('alerted', '');  {noi18n}
    LastCheck := ParseIso(o.Get('lastCheck', ''));  {noi18n}
    if o.Find('dhcpSeen', a) then  {noi18n}
      for i := 0 to a.Count - 1 do
        if a.Items[i].JSONType = jtObject then
        begin
          SetLength(Seen, Length(Seen) + 1);
          Seen[High(Seen)].Server := a.Objects[i].Get('server', '');  {noi18n}
          Seen[High(Seen)].Adapter := a.Objects[i].Get('adapter', '');  {noi18n}
          Seen[High(Seen)].First := ParseIso(a.Objects[i].Get('first', ''));  {noi18n}
          Seen[High(Seen)].Last := ParseIso(a.Objects[i].Get('last', ''));  {noi18n}
        end;
  finally
    d.Free;
    sl.Free;
  end;
end;

procedure TRogueCfg.Save(const FileName: string);
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('kind', 'rogue');  {noi18n}
    o.Add('dhcpOk', ListJson(DhcpOk));  {noi18n}
    o.Add('ssids', ListJson(Ssids));  {noi18n}
    o.Add('apOk', ListJson(ApOk));  {noi18n}
    o.Add('alerted', Alerted);  {noi18n}
    if LastCheck > 0 then
      o.Add('lastCheck', DateToISO8601(LastCheck, False));  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(Seen) do
    begin
      e := TJSONObject.Create;
      e.Add('server', Seen[i].Server);  {noi18n}
      e.Add('adapter', Seen[i].Adapter);  {noi18n}
      e.Add('first', DateToISO8601(Seen[i].First, False));  {noi18n}
      e.Add('last', DateToISO8601(Seen[i].Last, False));  {noi18n}
      a.Add(e);
    end;
    o.Add('dhcpSeen', a);  {noi18n}
    WriteText(FileName, o.FormatJSON);
  finally
    o.Free;
  end;
end;

procedure TRogueCfg.NoteDhcp(const Obs: TDhcpObsArray);
var
  i, j: Integer;
  found: Boolean;
begin
  for i := 0 to High(Obs) do
  begin
    found := False;
    for j := 0 to High(Seen) do
      if (Seen[j].Server = Obs[i].Server) and (Seen[j].Adapter = Obs[i].Adapter) then
      begin
        Seen[j].Last := Now;
        found := True;
      end;
    if not found then
    begin
      SetLength(Seen, Length(Seen) + 1);
      Seen[High(Seen)].Server := Obs[i].Server;
      Seen[High(Seen)].Adapter := Obs[i].Adapter;
      Seen[High(Seen)].First := Now;
      Seen[High(Seen)].Last := Now;
    end;
  end;
  // giữ tối đa 50 mục gần nhất
  while Length(Seen) > 50 do
  begin
    for j := 0 to High(Seen) - 1 do
      Seen[j] := Seen[j + 1];
    SetLength(Seen, Length(Seen) - 1);
  end;
end;

procedure TRogueCfg.ApproveAp(const Bssid: string);
begin
  if (Bssid <> '') and (ApOk.IndexOf(NormMac(Bssid)) < 0) then
    ApOk.Add(NormMac(Bssid));
end;

procedure TRogueCfg.ApproveAll(const Obs: TDhcpObsArray; const Aps: TWifiAps);
var
  i: Integer;
begin
  for i := 0 to High(Obs) do
    if DhcpOk.IndexOf(Obs[i].Server) < 0 then
      DhcpOk.Add(Obs[i].Server);
  if Ssids.Count = 0 then
    for i := 0 to High(Aps) do
      if Aps[i].Connected and (Aps[i].Ssid <> '') and (Ssids.IndexOf(Aps[i].Ssid) < 0) then
        Ssids.Add(Aps[i].Ssid);
  for i := 0 to High(Aps) do
    if (Aps[i].Ssid <> '') and (Ssids.IndexOf(Aps[i].Ssid) >= 0) then
      ApproveAp(Aps[i].Bssid);
  Alerted := '';
end;

procedure AddF(var F: TRogueFindings; K: TRogueKind; Lv: Integer; const Key, Title, Detail, Advice: string);
begin
  SetLength(F, Length(F) + 1);
  F[High(F)].Kind := K;
  F[High(F)].Level := Lv;
  F[High(F)].Key := Key;
  F[High(F)].Title := Title;
  F[High(F)].Detail := Detail;
  F[High(F)].Advice := Advice;
end;

function CheckRogue(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const Aps: TWifiAps): TRogueFindings;
var
  i, j, best: Integer;
  ss: string;
begin
  Result := nil;
  // DHCP
  for i := 0 to High(Obs) do
  begin
    if Obs[i].Server = '' then
      Continue;
    if Cfg.DhcpOk.Count = 0 then
      AddF(Result, rkDhcpNew, 0, 'dhcp-new:' + Obs[i].Server,  {noi18n}
        Format(_('Máy chủ DHCP %s chưa được duyệt'), [Obs[i].Server]),
        Format(_('Card %s nhận IP %s từ %s.'), [Obs[i].Adapter, Obs[i].Ip, Obs[i].Server]),
        _('Nếu đây là router / máy chủ DHCP của bạn, bấm DUYỆT TẤT CẢ để tNetKit coi là bình thường.'))
    else if Cfg.DhcpOk.IndexOf(Obs[i].Server) < 0 then
      AddF(Result, rkDhcpUnknown, 2, 'dhcp:' + Obs[i].Server,  {noi18n}
        Format(_('Máy chủ DHCP lạ: %s'), [Obs[i].Server]),
        Format(_('Card %s nhận IP %s từ %s – không nằm trong danh sách đã duyệt (%s).'),
          [Obs[i].Adapter, Obs[i].Ip, Obs[i].Server, Cfg.DhcpOk.CommaText]),
        _('Thường do router Wi-Fi / modem cắm nhầm cổng LAN (bật DHCP), máy ảo bật NAT, hoặc thiết bị giả mạo. Tìm thiết bị theo IP (Kho thiết bị, Switch & cổng), tắt DHCP trên nó; bật DHCP snooping trên switch.'));
  end;
  // Wi-Fi
  for i := 0 to High(Aps) do
  begin
    ss := Aps[i].Ssid;
    if (ss = '') or (Cfg.Ssids.IndexOf(ss) < 0) or (Cfg.ApOk.IndexOf(NormMac(Aps[i].Bssid)) >= 0) then
      Continue;
    // bảo mật mạnh nhất trong các điểm phát đã duyệt cùng tên
    best := -1;
    for j := 0 to High(Aps) do
      if (Aps[j].Ssid = ss) and (Cfg.ApOk.IndexOf(NormMac(Aps[j].Bssid)) >= 0) then
        best := Max(best, SecRank(Aps[j].Security));
    if SecRank(Aps[i].Security) = 0 then
      AddF(Result, rkApOpen, 2, 'ap-open:' + NormMac(Aps[i].Bssid),  {noi18n}
        Format(_('Mạng mở giả tên "%s"'), [ss]),
        Format(_('Điểm phát %s (kênh %d, %d dBm) phát tên mạng của bạn nhưng không mật khẩu.'), [Aps[i].Bssid, Aps[i].Channel, Aps[i].Rssi]),
        _('Nghi mạng giả (evil twin) để lừa máy kết nối. Không kết nối; tìm nguồn phát theo cường độ sóng; trên máy trạm bỏ tự kết nối mạng mở.'))
    else if (best >= 0) and (SecRank(Aps[i].Security) < best) then
      AddF(Result, rkApWeaker, 2, 'ap-weak:' + NormMac(Aps[i].Bssid),  {noi18n}
        Format(_('"%s" bảo mật yếu hơn bình thường'), [ss]),
        Format(_('Điểm phát %s dùng %s trong khi các điểm phát đã duyệt dùng bảo mật mạnh hơn.'), [Aps[i].Bssid, Aps[i].Security]),
        _('Nghi mạng giả (evil twin) hoặc điểm phát cấu hình sai. Kiểm tra thiết bị theo BSSID; nếu là của bạn thì nâng lên WPA2 / WPA3 rồi duyệt.'))
    else
      AddF(Result, rkApUnknown, 1, 'ap:' + NormMac(Aps[i].Bssid),  {noi18n}
        Format(_('Điểm phát lạ phát tên "%s"'), [ss]),
        Format(_('BSSID %s · kênh %d · %d dBm · %s – chưa có trong danh sách đã duyệt.'), [Aps[i].Bssid, Aps[i].Channel, Aps[i].Rssi, Aps[i].Security]),
        _('Nếu là điểm phát mới của bạn (thêm / thay AP, bộ mở rộng sóng): bấm Duyệt. Nếu không: có thể là router nhân viên tự cắm hoặc mạng giả.'));
  end;
end;

function BuildRogueAlerts(Cfg: TRogueCfg; const F: TRogueFindings): TAlertArray;
var
  i: Integer;
  keep: string;
begin
  Result := nil;
  keep := '';
  for i := 0 to High(F) do
  begin
    if F[i].Level < 1 then
      Continue;
    keep := keep + '|' + F[i].Key;
    if Pos('|' + F[i].Key + '|', Cfg.Alerted + '|') > 0 then
      Continue;
    AddAlert(Result, akRogue, F[i].Level, F[i].Key, '', F[i].Title, F[i].Detail + ' ' + F[i].Advice);
  end;
  Cfg.Alerted := keep;
end;

function RogueLevel(const F: TRogueFindings): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(F) do
    Result := Max(Result, F[i].Level);
end;

function RogueText(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const Aps: TWifiAps; const F: TRogueFindings): string;
var
  sl: TStringList;
  i, n: Integer;
const
  MARK: array[0..2] of string = ('[i]', '[?]', '[!]');  {noi18n}
begin
  sl := TStringList.Create;
  try
    sl.Add(_('Máy chủ DHCP đang cấp IP cho máy này:'));
    if Length(Obs) = 0 then
      sl.Add('  ' + _('(không có card nào nhận IP qua DHCP)'));
    for i := 0 to High(Obs) do
      sl.Add(Format('  %-16s %s → %s%s', [Obs[i].Server, Obs[i].Adapter, Obs[i].Ip,  {noi18n}
        IfThen(Cfg.DhcpOk.IndexOf(Obs[i].Server) >= 0, '  ✓', '')]));  {noi18n}
    sl.Add(_('Đã duyệt: ') + IfThen(Cfg.DhcpOk.Count > 0, Cfg.DhcpOk.CommaText, '–'));
    sl.Add('');
    sl.Add(_('Tên mạng Wi-Fi theo dõi: ') + IfThen(Cfg.Ssids.Count > 0, Cfg.Ssids.CommaText, '–'));
    n := 0;
    for i := 0 to High(Aps) do
      if Cfg.Ssids.IndexOf(Aps[i].Ssid) >= 0 then
        Inc(n);
    sl.Add(Format(_('Điểm phát đang thấy với tên đó: %d · đã duyệt: %d'), [n, Cfg.ApOk.Count]));
    sl.Add('');
    if Length(F) = 0 then
      sl.Add(_('Không thấy máy chủ DHCP lạ hay điểm phát lạ.'))
    else
      for i := 0 to High(F) do
      begin
        sl.Add(MARK[EnsureRange(F[i].Level, 0, 2)] + ' ' + F[i].Title);
        sl.Add('    ' + F[i].Detail);
        sl.Add('    ' + F[i].Advice);
      end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function RogueJson(Cfg: TRogueCfg; const Obs: TDhcpObsArray; const F: TRogueFindings): string;
const
  KN: array[TRogueKind] of string = ('dhcp-new', 'dhcp-unknown', 'ap-unknown', 'ap-weaker', 'ap-open');  {noi18n}
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    a := TJSONArray.Create;
    for i := 0 to High(Obs) do
    begin
      e := TJSONObject.Create;
      e.Add('server', Obs[i].Server);  {noi18n}
      e.Add('adapter', Obs[i].Adapter);  {noi18n}
      e.Add('ip', Obs[i].Ip);  {noi18n}
      e.Add('approved', Cfg.DhcpOk.IndexOf(Obs[i].Server) >= 0);  {noi18n}
      a.Add(e);
    end;
    o.Add('dhcp', a);  {noi18n}
    o.Add('dhcpApproved', ListJson(Cfg.DhcpOk));  {noi18n}
    o.Add('ssids', ListJson(Cfg.Ssids));  {noi18n}
    o.Add('apApproved', Cfg.ApOk.Count);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(F) do
    begin
      e := TJSONObject.Create;
      e.Add('kind', KN[F[i].Kind]);  {noi18n}
      e.Add('level', F[i].Level);  {noi18n}
      e.Add('title', F[i].Title);  {noi18n}
      e.Add('detail', F[i].Detail);  {noi18n}
      e.Add('advice', F[i].Advice);  {noi18n}
      a.Add(e);
    end;
    o.Add('findings', a);  {noi18n}
    o.Add('level', RogueLevel(F));  {noi18n}
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

procedure DemoRogue(Cfg: TRogueCfg; out Obs: TDhcpObsArray; out Aps: TWifiAps);
var
  i, n: Integer;
begin
  Obs := nil;
  SetLength(Obs, 2);
  Obs[0].Server := '192.168.1.1';  {noi18n}
  Obs[0].Adapter := 'Ethernet';  {noi18n}
  Obs[0].Ip := '192.168.1.25';  {noi18n}
  Obs[1].Server := '192.168.1.77';  {noi18n}
  Obs[1].Adapter := 'Wi-Fi';  {noi18n}
  Obs[1].Ip := '192.168.1.140';  {noi18n}
  Aps := DemoWifi;
  Cfg.DhcpOk.Text := '192.168.1.1';  {noi18n}
  Cfg.Ssids.Text := 'CongTy-WiFi';  {noi18n}
  for i := 0 to High(Aps) do
    if (Aps[i].Ssid = 'CongTy-WiFi') and (Pos('02:5A:00:10', Aps[i].Bssid) = 1) then  {noi18n}
      Cfg.ApproveAp(Aps[i].Bssid);
  // điểm phát giả: cùng tên, mạng mở
  n := Length(Aps);
  SetLength(Aps, n + 1);
  Aps[n] := Aps[0];
  Aps[n].Bssid := '02:6B:11:22:33:66';  {noi18n}
  Aps[n].Security := 'Open';  {noi18n}
  Aps[n].Rssi := -62;
  Aps[n].Channel := 11;
  Aps[n].Connected := False;
end;

end.
