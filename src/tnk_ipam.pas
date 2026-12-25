{ tNetKit – Địa chỉ IP (IPAM – IP address management) cho mạng nhỏ: lưới địa chỉ của từng mạng với trạng thái
    Đang dùng · Offline (đã biết) · Vùng cấp phát DHCP (scope / pool) · Giữ chỗ (reserved – ghi chú của người dùng,
    KHÁC "Đặt trước" trên DHCP / DHCP reservation) · Trống
  + xung đột IP (cùng IP nhưng MAC khác nhau qua các lần quét), gợi ý IP trống (ngoài vùng DHCP, chưa giữ chỗ, chưa
  từng thấy) – trước khi dùng luôn thử lại bằng ping + ARP. Kế hoạch lưu ipplan.json. Một mạng miễn phí; nhiều mạng /
  chi nhánh là Pro (pfIpamMulti). Không phụ thuộc LCL. }
unit tnk_ipam;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_net, tnk_scan;

type
  TIpState = (isFree, isDhcp, isReserved, isOffline, isUsed, isConflict, isSpecial);

  TIpRange = record
    Lo, Hi: TIPv4;
  end;

  TIpReserve = record
    Ip: TIPv4;
    Note: string;              // dữ liệu cá nhân (xanh lá)
  end;

  TIpNet = class
  public
    Cidr, Name: string;
    Net, Mask: TIPv4;
    Dhcp: array of TIpRange;
    Reserved: array of TIpReserve;
    function First: TIPv4;     // địa chỉ dùng được đầu / cuối
    function Last: TIPv4;
    function Contains(A: TIPv4): Boolean;
    function InDhcp(A: TIPv4): Boolean;
    function ReserveOf(A: TIPv4): Integer;
    procedure SetReserve(A: TIPv4; const Note: string);   // Note '' = bỏ giữ chỗ
    function DhcpText: string;
  end;

  { trạng thái một địa chỉ }
  TIpCell = record
    Ip: TIPv4;
    State: TIpState;
    Mac, Name, Note: string;
    Macs: string;              // xung đột: các MAC đã thấy, cách nhau dấu phẩy
    LastSeen: TDateTime;
    InDhcp, Reserved: Boolean;
  end;
  TIpCells = array of TIpCell;

  TIpPlan = class
  private
    FNets: TList;
    function GetNet(I: Integer): TIpNet;
  public
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    property Nets[I: Integer]: TIpNet read GetNet; default;
    function Find(const Cidr: string): TIpNet;
    function NetOf(A: TIPv4): TIpNet;
    function Add(const Cidr: string; out Err: string): TIpNet;
    procedure Delete(I: Integer);
    procedure Load(const FileName: string);
    procedure Save(const FileName: string);
  end;

  { dữ liệu để tính trạng thái: lần quét gần nhất + kho thiết bị + lịch sử (xung đột) }
  TIpFacts = class
  public
    Alive: TStringList;        // ip → mac|tên  (đang bật lần quét gần nhất)
    Known: TStringList;        // ip → mac|tên|lần cuối thấy (kho thiết bị)
    SeenMacs: TStringList;     // ip → mac1,mac2 (các lần quét trong lịch sử)
    constructor Create;
    destructor Destroy; override;
    { đọc từ kho thiết bị + lịch sử (tối đa MaxScans lần quét gần nhất); Devs = lần quét đang có (nil → lần gần nhất) }
    procedure Collect(const Devs: TDeviceArray; MaxScans: Integer = 30);
  end;

function IpStateName(S: TIpState): string;
function IpPlanFile: string;
{ trạng thái từng địa chỉ của mạng }
function BuildCells(N: TIpNet; F: TIpFacts): TIpCells;
{ IP trống đề xuất (ngoài DHCP, chưa giữ chỗ, chưa từng thấy), gần Near nếu có; Verify = thử ping + ARP từng IP }
var
  { True khi thoát app: SuggestFree đang thử lại (ping / ARP) dừng sớm – app không phải chờ các lần Tìm IP trống đã Hủy }
  SuggestFreeCancel: Boolean = False;

function SuggestFree(N: TIpNet; F: TIpFacts; Near: TIPv4; Count: Integer; Verify: Boolean): TIpArray;
{ IP còn trống thật: không trả lời ping / TCP, không có trong bảng ARP }
function VerifyFree(A: TIPv4): Boolean;
function PlanText(N: TIpNet; F: TIpFacts): string;
{ thêm được mạng thứ hai trở lên? (Pro) }
function IpamMultiAllowed(CurCount: Integer): Boolean;
{ bản mẫu TNK_DEMO }
procedure DemoIpPlan(P: TIpPlan);

implementation

uses
  StrUtils, Math, DateUtils, fpjson, jsonparser, tnk_sys, tnk_i18n, tnk_model, tnk_sock, tnk_pro;

function IpStateName(S: TIpState): string;
begin
  case S of
    isUsed: Result := _('Đang dùng');
    isOffline: Result := _('Offline (đã biết)');
    isDhcp: Result := _('Vùng cấp phát DHCP');
    isReserved: Result := _('Giữ chỗ');
    isConflict: Result := _('Xung đột IP');
    isSpecial: Result := _('Địa chỉ mạng / broadcast');
  else
    Result := _('Trống');
  end;
end;

function IpPlanFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'ipplan.json';  {noi18n}
end;

function IpamMultiAllowed(CurCount: Integer): Boolean;
begin
  Result := (CurCount < 1) or ProAllowed(pfIpamMulti);
end;

{ ---------------------------------------------------------------- TIpNet }

function TIpNet.First: TIPv4;
begin
  if MaskToPrefix(Mask) >= 31 then
    Result := Net
  else
    Result := Net + 1;
end;

function TIpNet.Last: TIPv4;
begin
  if MaskToPrefix(Mask) >= 31 then
    Result := Net or not Mask
  else
    Result := (Net or not Mask) - 1;
end;

function TIpNet.Contains(A: TIPv4): Boolean;
begin
  Result := (A and Mask) = Net;
end;

function TIpNet.InDhcp(A: TIPv4): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(Dhcp) do
    if (A >= Dhcp[i].Lo) and (A <= Dhcp[i].Hi) then
      Exit(True);
  Result := False;
end;

function TIpNet.ReserveOf(A: TIPv4): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Reserved) do
    if Reserved[i].Ip = A then
      Exit(i);
  Result := -1;
end;

procedure TIpNet.SetReserve(A: TIPv4; const Note: string);
var
  i, k: Integer;
begin
  k := ReserveOf(A);
  if Trim(Note) = '' then
  begin
    if k < 0 then
      Exit;
    for i := k to High(Reserved) - 1 do
      Reserved[i] := Reserved[i + 1];
    SetLength(Reserved, Length(Reserved) - 1);
    Exit;
  end;
  if k < 0 then
  begin
    SetLength(Reserved, Length(Reserved) + 1);
    k := High(Reserved);
    Reserved[k].Ip := A;
  end;
  Reserved[k].Note := Trim(Note);
end;

function TIpNet.DhcpText: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Dhcp) do
    Result := Result + IfThen(Result <> '', ', ') + IpToStr(Dhcp[i].Lo) + '-' + IpToStr(Dhcp[i].Hi);
end;

{ ---------------------------------------------------------------- TIpPlan }

constructor TIpPlan.Create;
begin
  FNets := TList.Create;
end;

destructor TIpPlan.Destroy;
var
  i: Integer;
begin
  for i := 0 to FNets.Count - 1 do
    TIpNet(FNets[i]).Free;
  FNets.Free;
  inherited Destroy;
end;

function TIpPlan.GetNet(I: Integer): TIpNet;
begin
  Result := TIpNet(FNets[I]);
end;

function TIpPlan.Count: Integer;
begin
  Result := FNets.Count;
end;

function TIpPlan.Find(const Cidr: string): TIpNet;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Nets[i].Cidr = Cidr then
      Exit(Nets[i]);
  Result := nil;
end;

function TIpPlan.NetOf(A: TIPv4): TIpNet;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Nets[i].Contains(A) then
      Exit(Nets[i]);
  Result := nil;
end;

function TIpPlan.Add(const Cidr: string; out Err: string): TIpNet;
var
  si: TSubnetInfo;
begin
  Result := nil;
  if not CalcSubnet(Cidr, si, Err) then
    Exit;
  if si.Prefix < 22 then
  begin
    Err := _('Mạng quá lớn – chia thành các mạng /22 – /30 (tối đa 1024 địa chỉ một mạng).');
    Exit;
  end;
  Result := Find(IpToStr(si.Network) + '/' + IntToStr(si.Prefix));
  if Result <> nil then
    Exit;
  Result := TIpNet.Create;
  Result.Net := si.Network;
  Result.Mask := si.Mask;
  Result.Cidr := IpToStr(si.Network) + '/' + IntToStr(si.Prefix);
  FNets.Add(Result);
end;

procedure TIpPlan.Delete(I: Integer);
begin
  TIpNet(FNets[I]).Free;
  FNets.Delete(I);
end;

procedure TIpPlan.Load(const FileName: string);
var
  sl: TStringList;
  d: TJSONData;
  ja, jr: TJSONArray;
  jo, ro: TJSONObject;
  i, k: Integer;
  n: TIpNet;
  err: string;
  a, b: TIPv4;
begin
  while Count > 0 do
    Delete(0);
  if not FileExists(FileName) then
    Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FileName);
    try
      d := GetJSON(sl.Text);
    except
      Exit;
    end;
  finally
    sl.Free;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    ja := TJSONObject(d).Get('networks', TJSONArray(nil));  {noi18n}
    if ja = nil then
      Exit;
    for i := 0 to ja.Count - 1 do
    begin
      jo := ja.Objects[i];
      n := Add(jo.Get('cidr', ''), err);  {noi18n}
      if n = nil then
        Continue;
      n.Name := jo.Get('name', '');  {noi18n}
      jr := jo.Get('dhcp', TJSONArray(nil));  {noi18n}
      if jr <> nil then
        for k := 0 to jr.Count - 1 do
        begin
          ro := jr.Objects[k];
          if StrToIp(ro.Get('from', ''), a) and StrToIp(ro.Get('to', ''), b) then  {noi18n}
          begin
            SetLength(n.Dhcp, Length(n.Dhcp) + 1);
            n.Dhcp[High(n.Dhcp)].Lo := Min(a, b);
            n.Dhcp[High(n.Dhcp)].Hi := Max(a, b);
          end;
        end;
      jr := jo.Get('reserved', TJSONArray(nil));  {noi18n}
      if jr <> nil then
        for k := 0 to jr.Count - 1 do
        begin
          ro := jr.Objects[k];
          if StrToIp(ro.Get('ip', ''), a) then  {noi18n}
            n.SetReserve(a, ro.Get('note', '?'));  {noi18n}
        end;
    end;
  finally
    d.Free;
  end;
end;

procedure TIpPlan.Save(const FileName: string);
var
  jo, no, ro: TJSONObject;
  ja, jr: TJSONArray;
  i, k: Integer;
  n: TIpNet;
begin
  jo := TJSONObject.Create;
  try
    ja := TJSONArray.Create;
    for i := 0 to Count - 1 do
    begin
      n := Nets[i];
      no := TJSONObject.Create;
      no.Add('cidr', n.Cidr);  {noi18n}
      no.Add('name', n.Name);  {noi18n}
      jr := TJSONArray.Create;
      for k := 0 to High(n.Dhcp) do
      begin
        ro := TJSONObject.Create;
        ro.Add('from', IpToStr(n.Dhcp[k].Lo));  {noi18n}
        ro.Add('to', IpToStr(n.Dhcp[k].Hi));  {noi18n}
        jr.Add(ro);
      end;
      no.Add('dhcp', jr);  {noi18n}
      jr := TJSONArray.Create;
      for k := 0 to High(n.Reserved) do
      begin
        ro := TJSONObject.Create;
        ro.Add('ip', IpToStr(n.Reserved[k].Ip));  {noi18n}
        ro.Add('note', n.Reserved[k].Note);  {noi18n}
        jr.Add(ro);
      end;
      no.Add('reserved', jr);  {noi18n}
      ja.Add(no);
    end;
    jo.Add('networks', ja);  {noi18n}
    ForceDirectories(ExtractFileDir(FileName));
    WriteText(FileName, jo.FormatJSON);
  finally
    jo.Free;
  end;
end;

{ ---------------------------------------------------------------- dữ liệu }

constructor TIpFacts.Create;
begin
  Alive := TStringList.Create;
  Known := TStringList.Create;
  SeenMacs := TStringList.Create;
end;

destructor TIpFacts.Destroy;
begin
  Alive.Free;
  Known.Free;
  SeenMacs.Free;
  inherited Destroy;
end;

procedure TIpFacts.Collect(const Devs: TDeviceArray; MaxScans: Integer);
var
  hist: THistArray;
  i, j, k: Integer;
  d: TDeviceArray;
  tg, cur, m: string;
  w: TDateTime;
  kn: TKnown;
  own: Boolean;

  procedure AddSeen(const Ip, Mac: string);
  var
    q: Integer;
    v: string;
  begin
    if Mac = '' then
      Exit;
    q := SeenMacs.IndexOfName(Ip);
    if q < 0 then
      SeenMacs.Values[Ip] := Mac
    else
    begin
      v := SeenMacs.ValueFromIndex[q];
      if Pos(Mac, v) = 0 then
        SeenMacs.ValueFromIndex[q] := v + ',' + Mac;
    end;
  end;

begin
  Alive.Clear;
  Known.Clear;
  SeenMacs.Clear;
  hist := ListHistory;
  d := Devs;
  own := False;
  if (Length(d) = 0) and (Length(hist) > 0) then
  begin
    d := LoadScan(hist[0].FileName, tg, w);
    own := True;
  end;
  try
    for i := 0 to High(d) do
      if d[i].Alive then
      begin
        Alive.Values[d[i].IpText] := d[i].Mac + '|' + d[i].DisplayName;
        AddSeen(d[i].IpText, d[i].Mac);
      end;
  finally
    if own then
      FreeDevices(d);
  end;
  Store.Lock;
  try
    for i := 0 to Store.KnownCount - 1 do
    begin
      kn := Store.KnownAt(i);
      if kn.LastIp = '' then
        Continue;
      Known.Values[kn.LastIp] := kn.Mac + '|' + IfThen(kn.Name <> '', kn.Name, kn.LastName) + '|' +
        FloatToStr(kn.LastSeen);
    end;
  finally
    Store.Unlock;
  end;
  { lịch sử: cùng IP mà MAC khác nhau – bỏ MAC ngẫu nhiên của điện thoại (đổi theo mạng) }
  for i := 0 to Min(High(hist), MaxScans - 1) do
  begin
    d := LoadScan(hist[i].FileName, tg, w);
    try
      for j := 0 to High(d) do
        if d[j].Alive and (d[j].Mac <> '') and not IsLocalMac(d[j].Mac) then
          AddSeen(d[j].IpText, d[j].Mac);
    finally
      FreeDevices(d);
    end;
  end;
  { điện thoại MAC ngẫu nhiên ở lần quét hiện tại cũng không tính xung đột }
  for k := SeenMacs.Count - 1 downto 0 do
  begin
    cur := SeenMacs.ValueFromIndex[k];
    m := '';
    for j := 0 to High(cur.Split([','])) do
      if not IsLocalMac(cur.Split([','])[j]) then
        m := m + IfThen(m <> '', ',') + cur.Split([','])[j];
    SeenMacs.ValueFromIndex[k] := m;
  end;
end;

function BuildCells(N: TIpNet; F: TIpFacts): TIpCells;
var
  a, lo, hi: TIPv4;
  i, k: Integer;
  c: TIpCell;
  v: string;
  p: TStringArray;
begin
  Result := nil;
  lo := N.Net;
  hi := N.Net or not N.Mask;
  SetLength(Result, hi - lo + 1);
  i := 0;
  for a := lo to hi do
  begin
    c := Default(TIpCell);
    c.Ip := a;
    c.InDhcp := N.InDhcp(a);
    k := N.ReserveOf(a);
    c.Reserved := k >= 0;
    if c.Reserved then
      c.Note := N.Reserved[k].Note;
    if (a < N.First) or (a > N.Last) then
      c.State := isSpecial
    else
    begin
      v := F.Alive.Values[IpToStr(a)];
      if v <> '' then
      begin
        p := v.Split(['|']);
        c.State := isUsed;
        c.Mac := p[0];
        if Length(p) > 1 then
          c.Name := p[1];
        c.LastSeen := Now;
      end
      else
      begin
        v := F.Known.Values[IpToStr(a)];
        if v <> '' then
        begin
          p := v.Split(['|']);
          c.State := isOffline;
          c.Mac := p[0];
          if Length(p) > 1 then
            c.Name := p[1];
          if Length(p) > 2 then
            c.LastSeen := StrToFloatDef(p[2], 0);
        end
        else if c.Reserved then
          c.State := isReserved
        else if c.InDhcp then
          c.State := isDhcp
        else
          c.State := isFree;
      end;
      if (F.Known.Values[IpToStr(a)] <> '') and (c.Name = '') then
      begin
        p := F.Known.Values[IpToStr(a)].Split(['|']);
        if Length(p) > 1 then
          c.Name := p[1];
      end;
      v := F.SeenMacs.Values[IpToStr(a)];
      if Pos(',', v) > 0 then
      begin
        c.State := isConflict;
        c.Macs := v;
      end;
    end;
    Result[i] := c;
    Inc(i);
  end;
end;

function VerifyFree(A: TIPv4): Boolean;
var
  ms, ttl, r: Integer;
  st: TPortState;
  sl: TStringList;
begin
  r := IcmpPing(A, 600, ms, ttl);
  if r = 1 then
    Exit(False);
  if r < 0 then
  begin
    { không gửi được ICMP: thử vài cổng hay mở – có trả lời (mở / đóng) là đang có máy }
    st := TcpProbe(A, 445, 400, ms);
    if st in [psOpen, psClosed] then
      Exit(False);
    st := TcpProbe(A, 80, 400, ms);
    if st in [psOpen, psClosed] then
      Exit(False);
  end;
  { máy chặn ping vẫn phải trả lời ARP nếu cùng mạng }
  if ArpLookup(A) <> '' then
    Exit(False);
  sl := TStringList.Create;
  try
    ReadArpTable(sl);
    Result := sl.Values[IpToStr(A)] = '';
  finally
    sl.Free;
  end;
end;

function SuggestFree(N: TIpNet; F: TIpFacts; Near: TIPv4; Count: Integer; Verify: Boolean): TIpArray;
var
  cells: TIpCells;
  cand: TIpArray;
  i, j, best: Integer;
  t: TIPv4;
begin
  Result := nil;
  cells := BuildCells(N, F);
  cand := nil;
  for i := 0 to High(cells) do
    if (cells[i].State = isFree) and (F.SeenMacs.Values[IpToStr(cells[i].Ip)] = '') then
    begin
      SetLength(cand, Length(cand) + 1);
      cand[High(cand)] := cells[i].Ip;
    end;
  { gần Near trước (sắp theo khoảng cách) }
  if Near <> 0 then
    for i := 0 to High(cand) - 1 do
    begin
      best := i;
      for j := i + 1 to High(cand) do
        if Abs(Int64(cand[j]) - Near) < Abs(Int64(cand[best]) - Near) then
          best := j;
      t := cand[i];
      cand[i] := cand[best];
      cand[best] := t;
    end;
  for i := 0 to High(cand) do
  begin
    if (Length(Result) >= Count) or SuggestFreeCancel then
      Break;
    if Verify and not VerifyFree(cand[i]) then
      Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := cand[i];
  end;
end;

function PlanText(N: TIpNet; F: TIpFacts): string;
var
  cells: TIpCells;
  cnt: array[TIpState] of Integer;
  st: TIpState;
  i: Integer;
  sl: TStringList;
  fr: TIpArray;
begin
  cells := BuildCells(N, F);
  for st := Low(TIpState) to High(TIpState) do
    cnt[st] := 0;
  for i := 0 to High(cells) do
    Inc(cnt[cells[i].State]);
  sl := TStringList.Create;
  try
    sl.Add(N.Cidr + IfThen(N.Name <> '', ' – ' + N.Name));
    sl.Add(Format('  %s %d · %s %d · %s %d · %s %d · %s %d', [IpStateName(isUsed), cnt[isUsed], IpStateName(isOffline),  {noi18n}
      cnt[isOffline], IpStateName(isReserved), cnt[isReserved], IpStateName(isDhcp), cnt[isDhcp], IpStateName(isFree), cnt[isFree]]));
    if Length(N.Dhcp) > 0 then
      sl.Add('  ' + IpStateName(isDhcp) + ': ' + N.DhcpText)
    else
      sl.Add('  ' + _('Chưa khai báo vùng cấp phát DHCP (xem trong trang quản trị router).'));
    if cnt[isConflict] > 0 then
    begin
      sl.Add('');
      sl.Add(Format(_('Xung đột IP (%d) – cùng IP nhưng MAC khác nhau qua các lần quét:'), [cnt[isConflict]]));
      for i := 0 to High(cells) do
        if cells[i].State = isConflict then
          sl.Add('  ' + IpToStr(cells[i].Ip) + '  ' + cells[i].Macs + IfThen(cells[i].Name <> '', '  (' + cells[i].Name + ')'));
    end;
    if Length(N.Reserved) > 0 then
    begin
      sl.Add('');
      sl.Add(_('Giữ chỗ:'));
      for i := 0 to High(N.Reserved) do
        sl.Add('  ' + IpToStr(N.Reserved[i].Ip) + '  ' + N.Reserved[i].Note);
    end;
    fr := SuggestFree(N, F, 0, 5, False);
    sl.Add('');
    if Length(fr) = 0 then
      sl.Add(_('Không còn IP trống ngoài vùng DHCP.'))
    else
    begin
      sl.Add(_('IP trống đề xuất (chưa thử lại – dùng --free để thử ping + ARP):'));
      for i := 0 to High(fr) do
        sl.Add('  ' + IpToStr(fr[i]));
    end;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure DemoIpPlan(P: TIpPlan);
var
  n: TIpNet;
  err: string;
  a: TIPv4;
begin
  n := P.Add('192.168.1.0/24', err);  {noi18n}
  if n = nil then
    Exit;
  n.Name := _('Văn phòng');
  SetLength(n.Dhcp, 1);
  StrToIp('192.168.1.100', n.Dhcp[0].Lo);  {noi18n}
  StrToIp('192.168.1.199', n.Dhcp[0].Hi);  {noi18n}
  StrToIp('192.168.1.3', a);  {noi18n}
  n.SetReserve(a, _('Switch tầng 1 (SW-TANG1)'));
  StrToIp('192.168.1.4', a);  {noi18n}
  n.SetReserve(a, _('Switch tầng 2 (SW-TANG2)'));
  StrToIp('192.168.1.40', a);  {noi18n}
  n.SetReserve(a, _('Máy chấm công – lắp tháng sau'));
  StrToIp('192.168.1.250', a);  {noi18n}
  n.SetReserve(a, _('Wi-Fi khách (AP)'));
end;

end.
