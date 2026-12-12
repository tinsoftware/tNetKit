{ tNetKit – thư viện sơ đồ mạng (lõi, không phụ thuộc LCL):
  · nhiều sơ đồ: mỗi sơ đồ một tệp JSON kind:netmap trong <dữ liệu>/maps/, sơ đồ đang mở ghi ở maps/current.txt.
    Bản cũ chỉ có netmap.json → lần đầu tự chuyển thành maps/main.json (giữ nguyên nội dung).
  · bộ mẫu sơ đồ phổ biến từ đơn giản đến phức tạp (MAP_TEMPLATES / BuildTemplate) – dùng chung cho app máy tính
    và bản web (tnkcli --map-templates xuất JSON cho web/public). Mẫu không ghi IP để "Cập nhật từ lần quét" không
    gắn nhầm thiết bị thật; vai trò từng thiết bị ghi ở Ghi chú. }
unit tnk_maplib;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_netmap;

type
  TMapInfo = record
    FileName: string;    // đường dẫn đầy đủ
    Title: string;
    Nodes: Integer;
    When: TDateTime;     // lần sửa cuối (thời gian tệp)
  end;
  TMapInfoArray = array of TMapInfo;

  TMapTemplate = record
    Id: string;
    Level: Integer;      // 1 đơn giản · 2 vừa · 3 phức tạp
  end;

const
  MAP_TEMPLATES: array[0..9] of TMapTemplate = (
    (Id: 'home'; Level: 1), (Id: 'soho'; Level: 1), (Id: 'camera'; Level: 2), (Id: 'cafe'; Level: 2),
    (Id: 'floors'; Level: 2), (Id: 'dualwan'; Level: 2), (Id: 'virtual'; Level: 3), (Id: 'dmz'; Level: 3),
    (Id: 'branch'; Level: 3), (Id: 'campus'; Level: 3));   {noi18n}

function MapsDir: string;
{ tệp sơ đồ đang mở (tạo thư mục maps/, chuyển netmap.json cũ nếu có) }
function MapFile: string;
procedure SetCurrentMap(const FileName: string);
{ mọi sơ đồ, mới sửa trước }
function ListMaps: TMapInfoArray;
{ tên tệp mới chưa dùng trong maps/ }
function NewMapFile: string;
{ tên sơ đồ chưa trùng: "Sơ đồ mạng", "Sơ đồ mạng (2)"… }
function UniqueMapTitle(const Base: string): string;
function ReadMapInfo(const FileName: string; out Info: TMapInfo): Boolean;

function TemplateName(const Id: string): string;
function TemplateDesc(const Id: string): string;
function LevelName(L: Integer): string;
{ dựng mẫu vào M (xoá nội dung cũ); False nếu không có mẫu }
function BuildTemplate(const Id: string; M: TNetMap): Boolean;
{ JSON mọi mẫu (bản web): [{"id","level","name","desc","map":{…kind:netmap…}}] theo ngôn ngữ đang dùng }
function TemplatesJson: string;

implementation

uses
  Math, fpjson, jsonparser, tnk_sys, tnk_i18n;

const
  CURRENT_FILE = 'current.txt';   {noi18n}

function MapsDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'maps' + PathDelim;   {noi18n}
end;

function ReadFileText(const FN: string): string;
var
  sl: TStringList;
begin
  Result := '';
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
      Result := Trim(sl.Text);
    except
    end;
  finally
    sl.Free;
  end;
end;

procedure WriteFileText(const FN, Txt: string);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Text := Txt;
    sl.WriteBOM := False;
    try
      sl.SaveToFile(FN);
    except
    end;
  finally
    sl.Free;
  end;
end;

procedure EnsureMaps;
var
  old, dst: string;
  sr: TSearchRec;
  any: Boolean;
begin
  ForceDirectories(MapsDir);
  any := FindFirst(MapsDir + '*.json', faAnyFile, sr) = 0;   {noi18n}
  FindClose(sr);
  if any then
    Exit;
  old := IncludeTrailingPathDelimiter(DataDir) + 'netmap.json';   {noi18n}
  dst := MapsDir + 'main.json';   {noi18n}
  if FileExists(old) then
  begin
    if not RenameFile(old, dst) then
      WriteFileText(dst, ReadFileText(old));
    WriteFileText(MapsDir + CURRENT_FILE, ExtractFileName(dst));
  end;
end;

function MapFile: string;
var
  cur: string;
  l: TMapInfoArray;
begin
  EnsureMaps;
  cur := ExtractFileName(ReadFileText(MapsDir + CURRENT_FILE));
  if (cur <> '') and FileExists(MapsDir + cur) then
    Exit(MapsDir + cur);
  // không có / đã xoá → sơ đồ sửa gần nhất, chưa có sơ đồ nào thì main.json (tạo khi lưu)
  l := ListMaps;
  Result := MapsDir + 'main.json';   {noi18n}
  if Length(l) > 0 then
    Result := l[0].FileName;
end;

procedure SetCurrentMap(const FileName: string);
begin
  ForceDirectories(MapsDir);
  WriteFileText(MapsDir + CURRENT_FILE, ExtractFileName(FileName));
end;

function ReadMapInfo(const FileName: string; out Info: TMapInfo): Boolean;
var
  d: TJSONData;
  o: TJSONObject;
  a: TJSONArray;
  age: LongInt;
begin
  Info := Default(TMapInfo);
  Info.FileName := FileName;
  Result := False;
  try
    d := GetJSON(ReadFileText(FileName));
  except
    Exit;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    o := TJSONObject(d);
    Info.Title := o.Get('title', '');
    a := o.Get('nodes', TJSONArray(nil));
    if a <> nil then
      Info.Nodes := a.Count;
    age := FileAge(FileName);
    if age <> -1 then
      Info.When := FileDateToDateTime(age);
    if Info.Title = '' then
      Info.Title := ChangeFileExt(ExtractFileName(FileName), '');
    Result := True;
  finally
    d.Free;
  end;
end;

function ListMaps: TMapInfoArray;
var
  sr: TSearchRec;
  inf, t: TMapInfo;
  i, j: Integer;
begin
  Result := nil;
  if not DirectoryExists(MapsDir) then
    Exit;
  if FindFirst(MapsDir + '*.json', faAnyFile, sr) = 0 then   {noi18n}
    try
      repeat
        if ReadMapInfo(MapsDir + sr.Name, inf) then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := inf;
        end;
      until FindNext(sr) <> 0;
    finally
      FindClose(sr);
    end;
  for i := 1 to High(Result) do
  begin
    t := Result[i];
    j := i - 1;
    while (j >= 0) and (Result[j].When < t.When) do
    begin
      Result[j + 1] := Result[j];
      Dec(j);
    end;
    Result[j + 1] := t;
  end;
end;

function NewMapFile: string;
var
  n: Integer;
  Suffix: string;
begin
  ForceDirectories(MapsDir);
  n := 1;
  repeat
    if n > 1 then
      Suffix := '-' + IntToStr(n)
    else
      Suffix := '';
    Result := MapsDir + 'map-' + FormatDateTime('yyyymmdd-hhnnss', Now) + Suffix + '.json';   {noi18n}
    Inc(n);
  until not FileExists(Result);
end;

function UniqueMapTitle(const Base: string): string;
var
  l: TMapInfoArray;
  n, i: Integer;
  used: Boolean;
begin
  l := ListMaps;
  n := 1;
  repeat
    if n = 1 then
      Result := Base
    else
      Result := Format('%s (%d)', [Base, n]);   {noi18n}
    used := False;
    for i := 0 to High(l) do
      if SameText(l[i].Title, Result) then
        used := True;
    Inc(n);
  until not used;
end;

{ ---------- mẫu ---------- }

function TemplateName(const Id: string): string;
begin
  case Id of
    'home': Result := _('Gia đình / phòng nhỏ');
    'soho': Result := _('Văn phòng nhỏ có switch');
    'camera': Result := _('Văn phòng + camera giám sát');
    'cafe': Result := _('Quán cà phê / khách sạn – Wi-Fi khách riêng');
    'floors': Result := _('Công ty nhiều tầng / phòng ban');
    'dualwan': Result := _('Hai đường Internet dự phòng');
    'virtual': Result := _('Phòng máy chủ ảo hoá + đám mây');
    'dmz': Result := _('Máy chủ công khai (vùng DMZ)');
    'branch': Result := _('Trụ sở + chi nhánh qua VPN');
    'campus': Result := _('Mạng doanh nghiệp 3 lớp (core – phân phối – truy cập)');
  else
    Result := Id;
  end;
end;

function TemplateDesc(const Id: string): string;
begin
  case Id of
    'home': Result := _('Một router Wi-Fi của nhà mạng, vài máy tính, điện thoại, máy in.');
    'soho': Result := _('Router → switch cho máy để bàn, máy in, NAS; điểm phát Wi-Fi riêng cho laptop, điện thoại.');
    'camera': Result := _('Mạng văn phòng và switch PoE riêng cho camera + đầu ghi.');
    'cafe': Result := _('Wi-Fi khách tách khỏi mạng nội bộ (VLAN), máy bán hàng, máy in hoá đơn, camera.');
    'floors': Result := _('Tường lửa, switch lõi, switch từng tầng có Wi-Fi, phòng máy chủ.');
    'dualwan': Result := _('Hai nhà mạng vào router cân bằng tải / dự phòng, rồi tới tường lửa và mạng nội bộ.');
    'virtual': Result := _('Máy chủ ảo hoá chạy nhiều máy ảo, NAS sao lưu, kết nối VPN lên đám mây.');
    'dmz': Result := _('Máy chủ web / mail ở vùng DMZ tách khỏi mạng nội bộ bằng tường lửa.');
    'branch': Result := _('Hai văn phòng nối VPN site-to-site, nhân viên làm việc từ xa qua VPN.');
    'campus': Result := _('Switch lõi dự phòng, switch phân phối từng khu, switch truy cập, trung tâm dữ liệu.');
  else
    Result := '';
  end;
end;

function LevelName(L: Integer): string;
begin
  case L of
    1: Result := _('Đơn giản');
    2: Result := _('Vừa');
  else
    Result := _('Phức tạp');
  end;
end;

function BuildTemplate(const Id: string; M: TNetMap): Boolean;
const
  CX = 185;    // khoảng cách cột (tâm nút)
  RY = 120;    // khoảng cách hàng

  function N(const Key, Typ, Lbl: string; Col, Row: Double; const ANote: string = ''): string;
  var
    nd: TMapNode;
  begin
    nd := M.AddNode(Typ, Lbl, Col * CX, Row * RY);
    nd.Note := ANote;
    nd.Key := '';
    Result := nd.Id;
    // nhớ khoá tạm trong Vendor rồi xoá ở cuối – tra theo Key mẫu
    nd.Vendor := '#' + Key;
  end;

  function F(const Key: string): string;
  var
    i: Integer;
  begin
    Result := '';
    for i := 0 to M.Count - 1 do
      if M[i].Vendor = '#' + Key then
        Exit(M[i].Id);
  end;

  procedure L(const A, B: string; const Kind: string = 'lan');
  begin
    M.AddLink(F(A), F(B), Kind);
  end;

  procedure Many(const Prefix, Typ, Lbl: string; Count: Integer; Col0, Row: Double; const Parent: string;
    const Kind: string = 'lan'; Step: Double = 1);
  var
    i: Integer;
  begin
    for i := 1 to Count do
    begin
      N(Prefix + IntToStr(i), Typ, Format(Lbl, [i]), Col0 + (i - 1) * Step, Row);
      L(Parent, Prefix + IntToStr(i), Kind);
    end;
  end;

var
  i: Integer;
begin
  M.Clear;
  Result := True;
  M.Title := TemplateName(Id);
  case Id of
    'home':
      begin
        N('inet', 'internet', _('Internet'), 1.5, 0);
        N('rt', 'router', _('Modem / router Wi-Fi'), 1.5, 1, _('Thiết bị nhà mạng lắp, vừa là router vừa phát Wi-Fi'));
        L('inet', 'rt', 'wan');
        N('pc', 'pc', _('Máy tính bàn'), 0, 2);
        L('rt', 'pc');
        N('pr', 'printer', _('Máy in'), 1, 2);
        L('rt', 'pr', 'wifi');
        N('lp', 'pc', _('Laptop'), 2, 2);
        L('rt', 'lp', 'wifi');
        N('ph', 'phone', _('Điện thoại'), 3, 2);
        L('rt', 'ph', 'wifi');
        N('tv', 'iot', _('Smart TV / camera'), 3, 1);
        L('rt', 'tv', 'wifi');
      end;
    'soho':
      begin
        N('inet', 'internet', _('Internet'), 2, 0);
        N('rt', 'router', _('Router'), 2, 1, _('Cổng mạng (gateway), cấp IP (DHCP)'));
        L('inet', 'rt', 'wan');
        N('sw', 'switch', _('Switch 16 cổng'), 1, 2);
        L('rt', 'sw');
        N('ap', 'ap', _('Wi-Fi văn phòng'), 3.5, 2);
        L('rt', 'ap');
        Many('pc', 'pc', _('Máy tính %d'), 3, -0.5, 3, 'sw');
        N('pr', 'printer', _('Máy in'), 2.5, 3);
        L('sw', 'pr');
        N('nas', 'nas', _('NAS lưu trữ'), 1, 4, _('Thư mục dùng chung, sao lưu'));
        L('sw', 'nas');
        N('lp', 'pc', _('Laptop'), 3.5, 3);
        L('ap', 'lp', 'wifi');
        N('ph', 'phone', _('Điện thoại'), 4.5, 3);
        L('ap', 'ph', 'wifi');
      end;
    'camera':
      begin
        N('inet', 'internet', _('Internet'), 2.5, 0);
        N('rt', 'router', _('Router'), 2.5, 1);
        L('inet', 'rt', 'wan');
        N('sw', 'switch', _('Switch văn phòng'), 0.5, 2);
        L('rt', 'sw');
        Many('pc', 'pc', _('Máy tính %d'), 3, -0.5, 3, 'sw');
        N('ap', 'ap', _('Wi-Fi'), 2, 2);
        L('rt', 'ap');
        N('ph', 'phone', _('Điện thoại'), 2, 3);
        L('ap', 'ph', 'wifi');
        N('poe', 'switch', _('Switch PoE camera'), 4.5, 2, _('Cấp nguồn qua dây mạng cho camera'));
        L('rt', 'poe');
        N('nvr', 'camera', _('Đầu ghi (NVR)'), 4.5, 4, _('Ghi hình, xem từ xa qua app'));
        L('poe', 'nvr');
        Many('cam', 'camera', _('Camera %d'), 4, 3, 3, 'poe');
      end;
    'cafe':
      begin
        N('inet', 'internet', _('Internet'), 2.5, 0);
        N('rt', 'router', _('Router / tường lửa'), 2.5, 1, _('VLAN 10 nội bộ · VLAN 20 khách'));
        L('inet', 'rt', 'wan');
        N('sw', 'switch', _('Switch quản lý (VLAN)'), 2.5, 2);
        L('rt', 'sw');
        Many('ap', 'ap', _('Wi-Fi khách %d'), 3, 0, 3, 'sw');
        for i := 1 to 3 do
          M.Find(F('ap' + IntToStr(i))).Note := _('Mạng khách – chỉ ra Internet');
        N('gst', 'phone', _('Khách'), 1, 4);
        L('ap2', 'gst', 'wifi');
        N('pos', 'pc', _('Máy bán hàng (POS)'), 3, 3, _('Mạng nội bộ'));
        L('sw', 'pos');
        N('bill', 'printer', _('Máy in hoá đơn'), 3, 4);
        L('pos', 'bill');
        N('apn', 'ap', _('Wi-Fi nhân viên'), 4, 3);
        L('sw', 'apn');
        N('cam', 'camera', _('Camera + đầu ghi'), 5, 3);
        L('sw', 'cam');
      end;
    'floors':
      begin
        N('inet', 'internet', _('Internet'), 3, 0);
        N('fw', 'firewall', _('Tường lửa'), 3, 1, _('Cổng mạng, lọc truy cập, VPN'));
        L('inet', 'fw', 'wan');
        N('core', 'switch', _('Switch lõi'), 3, 2);
        L('fw', 'core');
        N('s1', 'switch', _('Switch tầng 1'), 0.5, 3);
        L('core', 's1');
        N('s2', 'switch', _('Switch tầng 2'), 3, 3);
        L('core', 's2');
        N('srv', 'switch', _('Switch phòng máy chủ'), 5.5, 3);
        L('core', 'srv');
        N('ap1', 'ap', _('Wi-Fi tầng 1'), -0.5, 4);
        L('s1', 'ap1');
        N('pc1', 'pc', _('Kế toán'), 0.5, 4);
        L('s1', 'pc1');
        N('pr1', 'printer', _('Máy in tầng 1'), 1.5, 4);
        L('s1', 'pr1');
        N('ap2', 'ap', _('Wi-Fi tầng 2'), 2, 4);
        L('s2', 'ap2');
        N('pc2', 'pc', _('Kinh doanh'), 3, 4);
        L('s2', 'pc2');
        N('pc3', 'pc', _('Ban giám đốc'), 4, 4);
        L('s2', 'pc3');
        N('dc', 'server', _('Máy chủ AD / DNS'), 5, 4);
        L('srv', 'dc');
        N('fs', 'server', _('Máy chủ tệp'), 6, 4);
        L('srv', 'fs');
        N('nas', 'nas', _('NAS sao lưu'), 5.5, 5);
        L('srv', 'nas');
      end;
    'dualwan':
      begin
        N('isp1', 'internet', _('Nhà mạng A (cáp quang)'), 1.5, 0);
        N('isp2', 'internet', _('Nhà mạng B (dự phòng)'), 3.5, 0);
        N('lb', 'router', _('Router cân bằng tải'), 2.5, 1, _('Tự chuyển sang đường còn lại khi một đường mất'));
        L('isp1', 'lb', 'wan');
        L('isp2', 'lb', 'wan');
        N('fw', 'firewall', _('Tường lửa'), 2.5, 2);
        L('lb', 'fw');
        N('sw', 'switch', _('Switch lõi'), 2.5, 3);
        L('fw', 'sw');
        N('ap', 'ap', _('Wi-Fi'), 0.5, 4);
        L('sw', 'ap');
        Many('pc', 'pc', _('Máy tính %d'), 2, 1.5, 4, 'sw');
        N('srv', 'server', _('Máy chủ'), 3.5, 4);
        L('sw', 'srv');
        N('voip', 'phone', _('Tổng đài IP'), 4.5, 4);
        L('sw', 'voip');
      end;
    'virtual':
      begin
        N('inet', 'internet', _('Internet'), 2, 0);
        N('cloud', 'cloud', _('Đám mây (Microsoft 365, AWS…)'), 4.5, 0);
        N('fw', 'firewall', _('Tường lửa'), 2, 1);
        L('inet', 'fw', 'wan');
        L('fw', 'cloud', 'vpn');
        N('core', 'switch', _('Switch lõi'), 2, 2);
        L('fw', 'core');
        N('hv1', 'server', _('Máy chủ ảo hoá 1'), 1, 3, _('Hyper-V / VMware / Proxmox'));
        L('core', 'hv1');
        N('hv2', 'server', _('Máy chủ ảo hoá 2'), 3, 3);
        L('core', 'hv2');
        N('vm1', 'vm', _('Máy ảo AD / DNS'), 0, 4);
        L('hv1', 'vm1');
        N('vm2', 'vm', _('Máy ảo ERP'), 1, 4);
        L('hv1', 'vm2');
        N('vm3', 'vm', _('Máy ảo web nội bộ'), 2.5, 4);
        L('hv2', 'vm3');
        N('vm4', 'vm', _('Máy ảo CSDL'), 3.5, 4);
        L('hv2', 'vm4');
        N('nas', 'nas', _('NAS sao lưu'), 4.5, 3, _('Sao lưu máy ảo hằng đêm'));
        L('core', 'nas');
        N('acc', 'switch', _('Switch người dùng'), 0, 2);
        L('core', 'acc');
        N('pc', 'pc', _('Máy tính người dùng'), -1, 3);
        L('acc', 'pc');
      end;
    'dmz':
      begin
        N('inet', 'internet', _('Internet'), 2.5, 0);
        N('fw', 'firewall', _('Tường lửa'), 2.5, 1, _('Chỉ mở cổng 80 / 443 / 25 vào vùng DMZ'));
        L('inet', 'fw', 'wan');
        N('dsw', 'switch', _('Switch DMZ'), 5, 2);
        L('fw', 'dsw');
        N('web', 'server', _('Máy chủ web'), 4.5, 3);
        L('dsw', 'web');
        N('mail', 'server', _('Máy chủ mail'), 5.5, 3);
        L('dsw', 'mail');
        N('core', 'switch', _('Switch lõi nội bộ'), 1.5, 2);
        L('fw', 'core');
        N('srv', 'server', _('Máy chủ nội bộ'), 3, 3);
        L('core', 'srv');
        N('db', 'server', _('Cơ sở dữ liệu'), 3, 4, _('Chỉ máy chủ web được truy cập'));
        L('srv', 'db');
        N('acc', 'switch', _('Switch người dùng'), 0.5, 3);
        L('core', 'acc');
        Many('pc', 'pc', _('Máy tính %d'), 2, 0, 4, 'acc');
        N('ap', 'ap', _('Wi-Fi'), 2, 4);
        L('acc', 'ap');
      end;
    'branch':
      begin
        N('inet', 'cloud', _('Internet'), 3, 0);
        N('fw1', 'firewall', _('Tường lửa trụ sở'), 1, 1, _('VPN site-to-site tới chi nhánh'));
        L('inet', 'fw1', 'wan');
        N('fw2', 'firewall', _('Tường lửa chi nhánh'), 5, 1);
        L('inet', 'fw2', 'wan');
        L('fw1', 'fw2', 'vpn');
        N('rw', 'pc', _('Nhân viên làm từ xa'), 3, 1, _('Kết nối VPN client'));
        L('rw', 'fw1', 'vpn');
        N('c1', 'switch', _('Switch trụ sở'), 1, 2);
        L('fw1', 'c1');
        N('srv', 'server', _('Máy chủ AD / tệp'), 0, 3);
        L('c1', 'srv');
        N('nas', 'nas', _('NAS sao lưu'), 0, 4);
        L('c1', 'nas');
        N('ap1', 'ap', _('Wi-Fi trụ sở'), 1, 3);
        L('c1', 'ap1');
        N('pc1', 'pc', _('Máy tính trụ sở'), 2, 3);
        L('c1', 'pc1');
        N('pr1', 'printer', _('Máy in'), 2, 4);
        L('c1', 'pr1');
        N('c2', 'switch', _('Switch chi nhánh'), 5, 2);
        L('fw2', 'c2');
        N('ap2', 'ap', _('Wi-Fi chi nhánh'), 4, 3);
        L('c2', 'ap2');
        N('pc2', 'pc', _('Máy tính chi nhánh'), 5, 3);
        L('c2', 'pc2');
        N('cam2', 'camera', _('Camera chi nhánh'), 6, 3);
        L('c2', 'cam2');
        N('pr2', 'printer', _('Máy in chi nhánh'), 5, 4);
        L('c2', 'pr2');
      end;
    'campus':
      begin
        N('isp1', 'internet', _('Nhà mạng A'), 2, 0);
        N('isp2', 'internet', _('Nhà mạng B'), 4, 0);
        N('fw1', 'firewall', _('Tường lửa 1'), 2, 1, _('Cặp tường lửa dự phòng (HA)'));
        N('fw2', 'firewall', _('Tường lửa 2'), 4, 1);
        L('isp1', 'fw1', 'wan');
        L('isp2', 'fw2', 'wan');
        L('fw1', 'fw2');
        N('core1', 'switch', _('Switch lõi 1'), 2, 2);
        N('core2', 'switch', _('Switch lõi 2'), 4, 2);
        L('fw1', 'core1');
        L('fw2', 'core2');
        L('core1', 'core2');
        N('dc', 'switch', _('Switch trung tâm dữ liệu'), 6.5, 2);
        L('core2', 'dc');
        N('hv', 'server', _('Cụm máy chủ ảo hoá'), 6, 3);
        L('dc', 'hv');
        N('stor', 'nas', _('Lưu trữ SAN / NAS'), 7, 3);
        L('dc', 'stor');
        N('vm', 'vm', _('Máy ảo dịch vụ'), 6, 4);
        L('hv', 'vm');
        N('dA', 'switch', _('Phân phối khu A'), 0.5, 3);
        N('dB', 'switch', _('Phân phối khu B'), 3, 3);
        L('core1', 'dA');
        L('core2', 'dA');
        L('core1', 'dB');
        L('core2', 'dB');
        N('aA1', 'switch', _('Truy cập A1'), 0, 4);
        N('aA2', 'switch', _('Truy cập A2'), 1, 4);
        L('dA', 'aA1');
        L('dA', 'aA2');
        N('aB1', 'switch', _('Truy cập B1'), 2.5, 4);
        N('aB2', 'switch', _('Truy cập B2'), 3.5, 4);
        L('dB', 'aB1');
        L('dB', 'aB2');
        N('pcA', 'pc', _('Máy tính khu A'), 0, 5);
        L('aA1', 'pcA');
        N('apA', 'ap', _('Wi-Fi khu A'), 1, 5);
        L('aA2', 'apA');
        N('pcB', 'pc', _('Máy tính khu B'), 2.5, 5);
        L('aB1', 'pcB');
        N('cam', 'camera', _('Camera khu B'), 3.5, 5);
        L('aB2', 'cam');
      end;
  else
    Result := False;
  end;
  for i := 0 to M.Count - 1 do
    M[i].Vendor := '';
  M.Modified := True;
end;

function TemplatesJson: string;
var
  a: TJSONArray;
  o: TJSONObject;
  m: TNetMap;
  i: Integer;
begin
  a := TJSONArray.Create;
  m := TNetMap.Create;
  try
    for i := 0 to High(MAP_TEMPLATES) do
    begin
      BuildTemplate(MAP_TEMPLATES[i].Id, m);
      o := TJSONObject.Create;
      o.Add('id', MAP_TEMPLATES[i].Id);
      o.Add('level', MAP_TEMPLATES[i].Level);
      o.Add('name', TemplateName(MAP_TEMPLATES[i].Id));
      o.Add('desc', TemplateDesc(MAP_TEMPLATES[i].Id));
      o.Add('map', GetJSON(m.ToJson));
      a.Add(o);
    end;
    Result := a.FormatJSON([foSingleLineArray, foSingleLineObject]);
  finally
    m.Free;
    a.Free;
  end;
end;

end.
