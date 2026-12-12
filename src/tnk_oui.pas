{ tNetKit – tra nhà sản xuất card mạng theo 3 byte đầu MAC (OUI, dữ liệu đăng ký IEEE).
  Dữ liệu nhúng trong exe: tài nguyên OUI_DB (assets/data/oui.z – scripts/gen_oui.py). Nạp một lần khi tra lần đầu.
  MAC ngẫu nhiên (bit "quản lý cục bộ" – điện thoại dùng địa chỉ riêng tư) trả về chữ "MAC ngẫu nhiên". Không phụ thuộc LCL. }
unit tnk_oui;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

{ '' nếu không biết; gọi được từ nhiều luồng }
function VendorOf(const Mac: string): string;
function OuiCount: Integer;
{ nhà sản xuất theo mã OUI 6 chữ hex (AABBCC) – không coi bit "cục bộ" là MAC ngẫu nhiên }
function VendorOfOui(const Oui6: string): string;
{ tách mọi MAC (12 chữ hex: AA:BB:…, aa-bb-…, aabb.ccdd.eeff, AABBCCDDEEFF) và tiền tố OUI (AA:BB:CC, AABBCC)
  trong chữ bất kỳ – dán được cả bảng "arp -a" / "ip neigh" / bảng MAC của switch. Kết quả không trùng, dạng chuẩn
  AA:BB:CC:DD:EE:FF hoặc AA:BB:CC (tiền tố). }
function ExtractMacs(const Txt: string): TStringList;
{ mô tả một MAC / tiền tố: các dạng viết, OUI, nhà sản xuất, loại địa chỉ, dải đặc biệt (dòng cách nhau LineEnding) }
function MacInfoText(const Mac: string): string;

implementation

uses
  StrUtils, zstream, tnk_assets, tnk_net, tnk_i18n;

var
  Keys: array of LongWord;
  Names: array of string;
  Loaded: Boolean = False;
  Lock: TRTLCriticalSection;

procedure LoadDb;
var
  rs: TStream;
  z: TDecompressionStream;
  ms: TMemoryStream;
  sl: TStringList;
  i, n, k: Integer;
  v: LongWord;
begin
  Loaded := True;
  rs := ResStream('OUI_DB');
  if rs = nil then
    Exit;
  ms := TMemoryStream.Create;
  sl := TStringList.Create;
  try
    z := TDecompressionStream.Create(rs);
    try
      ms.CopyFrom(z, 0);
    finally
      z.Free;
    end;
    ms.Position := 0;
    sl.LoadFromStream(ms, TEncoding.UTF8);
    SetLength(Keys, sl.Count);
    SetLength(Names, sl.Count);
    n := 0;
    for i := 0 to sl.Count - 1 do
    begin
      k := Pos(#9, sl[i]);
      if (k = 7) and TryStrToDWord('$' + Copy(sl[i], 1, 6), v) then
      begin
        Keys[n] := v;
        Names[n] := Copy(sl[i], 8, MaxInt);
        Inc(n);
      end;
    end;
    SetLength(Keys, n);
    SetLength(Names, n);
  finally
    sl.Free;
    ms.Free;
    rs.Free;
  end;
end;

function VendorOf(const Mac: string): string;
var
  m: string;
  v: LongWord;
  lo, hi, mid: Integer;
begin
  Result := '';
  m := NormMac(Mac);
  if m = '' then
    Exit;
  if IsLocalMac(m) then
    Exit(_('MAC ngẫu nhiên'));
  EnterCriticalSection(Lock);
  try
    if not Loaded then
      LoadDb;
  finally
    LeaveCriticalSection(Lock);
  end;
  v := StrToDWord('$' + Copy(m, 1, 2) + Copy(m, 4, 2) + Copy(m, 7, 2));
  lo := 0;
  hi := High(Keys);
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if Keys[mid] = v then
      Exit(Names[mid])
    else if Keys[mid] < v then
      lo := mid + 1
    else
      hi := mid - 1;
  end;
end;

function OuiCount: Integer;
begin
  VendorOf('00:00:00:00:00:01');
  Result := Length(Keys);
end;

function VendorOfOui(const Oui6: string): string;
var
  v: LongWord;
  lo, hi, mid: Integer;
begin
  Result := '';
  if (Length(Oui6) <> 6) or not TryStrToDWord('$' + Oui6, v) then
    Exit;
  EnterCriticalSection(Lock);
  try
    if not Loaded then
      LoadDb;
  finally
    LeaveCriticalSection(Lock);
  end;
  lo := 0;
  hi := High(Keys);
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if Keys[mid] = v then
      Exit(Names[mid])
    else if Keys[mid] < v then
      lo := mid + 1
    else
      hi := mid - 1;
  end;
end;

function IsHexCh(C: Char): Boolean;
begin
  Result := C in ['0'..'9', 'a'..'f', 'A'..'F'];
end;

function ExtractMacs(const Txt: string): TStringList;
var
  i, j, n: Integer;
  tok, h, m: string;
  ok: Boolean;
  pre: TStringList;
begin
  Result := TStringList.Create;
  pre := TStringList.Create;
  i := 1;
  n := Length(Txt);
  while i <= n do
  begin
    { một "từ" = chuỗi liền gồm chữ hex và : - . }
    if not (IsHexCh(Txt[i]) or (Txt[i] in [':', '-', '.'])) then
    begin
      Inc(i);
      Continue;
    end;
    j := i;
    while (j <= n) and (IsHexCh(Txt[j]) or (Txt[j] in [':', '-', '.'])) do
      Inc(j);
    tok := Trim(Copy(Txt, i, j - i));
    i := j;
    while (tok <> '') and (tok[Length(tok)] in [':', '-', '.']) do
      Delete(tok, Length(tok), 1);
    h := '';
    ok := True;
    for j := 1 to Length(tok) do
      if IsHexCh(tok[j]) then
        h := h + UpCase(tok[j]);
    { bỏ địa chỉ IPv4 (192.168.1.1) và số thường: phải có chữ hex A–F, hoặc có dấu : / - , hoặc đủ 12 chữ }
    if (Pos('.', tok) > 0) and (Pos(':', tok) = 0) and (Pos('-', tok) = 0) and (Length(h) <> 12) then
      ok := False;
    if not ok then
      Continue;
    if Length(h) = 12 then
    begin
      m := '';
      for j := 0 to 5 do
        m := m + IfThen(j > 0, ':', '') + Copy(h, j * 2 + 1, 2);
      if Result.IndexOf(m) < 0 then
        Result.Add(m);
    end
    else if (Length(h) = 6) and ((Pos(':', tok) > 0) or (Pos('-', tok) > 0) or
      ((Length(tok) = 6) and (LastDelimiter('0123456789', tok) > 0))) then
    begin
      m := Copy(h, 1, 2) + ':' + Copy(h, 3, 2) + ':' + Copy(h, 5, 2);
      if pre.IndexOf(m) < 0 then
        pre.Add(m);
    end;
  end;
  { tiền tố OUI chỉ lấy khi không có MAC đầy đủ (tránh nhầm giờ "10:12:36" trong bảng dán vào) }
  if Result.Count = 0 then
    Result.AddStrings(pre);
  pre.Free;
end;

{ dải / địa chỉ đặc biệt đã biết (không có trong bảng OUI hoặc cần giải thích thêm) }
function SpecialMac(const M: string): string;
begin
  Result := '';
  if M = 'FF:FF:FF:FF:FF:FF' then
    Result := _('Địa chỉ broadcast – gửi tới mọi máy trong mạng')
  else if AnsiStartsStr('01:00:5E:', M) then
    Result := _('Multicast IPv4 (01:00:5E) – nhóm phát, không phải một thiết bị')
  else if AnsiStartsStr('33:33:', M) then
    Result := _('Multicast IPv6 (33:33) – nhóm phát, không phải một thiết bị')
  else if AnsiStartsStr('01:80:C2:00:00:', M) then
    Result := _('Địa chỉ giao thức của switch (STP / LLDP / LACP – 01:80:C2)')
  else if AnsiStartsStr('01:00:0C:', M) then
    Result := _('Multicast Cisco (CDP / VTP / PVST+)')
  else if AnsiStartsStr('00:00:5E:00:01:', M) then
    Result := _('MAC ảo VRRP (IPv4) – cổng mặc định dự phòng giữa 2 router / tường lửa')
  else if AnsiStartsStr('00:00:5E:00:02:', M) then
    Result := _('MAC ảo VRRP (IPv6)')
  else if AnsiStartsStr('00:00:0C:07:AC:', M) then
    Result := _('MAC ảo HSRP (Cisco) – cổng mặc định dự phòng')
  else if AnsiStartsStr('00:00:5E:00:53:', M) then
    Result := _('Dải MAC dành cho tài liệu / ví dụ (RFC 7042)')
  else if AnsiStartsStr('02:42:', M) then
    Result := _('Thường là card mạng ảo của Docker')
  else if AnsiStartsStr('52:54:00:', M) then
    Result := _('Thường là máy ảo QEMU / KVM (Proxmox, libvirt)')
  else if AnsiStartsStr('00:15:5D:', M) then
    Result := _('Máy ảo / switch ảo Hyper-V')
  else if AnsiStartsStr('00:50:56:', M) or AnsiStartsStr('00:0C:29:', M) or AnsiStartsStr('00:05:69:', M) then
    Result := _('Máy ảo VMware')
  else if AnsiStartsStr('08:00:27:', M) or AnsiStartsStr('0A:00:27:', M) then
    Result := _('Máy ảo / card ảo VirtualBox')
  else if AnsiStartsStr('00:16:3E:', M) then
    Result := _('Máy ảo Xen');
end;

function MacInfoText(const Mac: string): string;
var
  m, h, ven, sp: string;
  b: Integer;
  prefix, multi, local: Boolean;
  sl: TStringList;
begin
  m := UpperCase(Trim(Mac));
  prefix := Length(m) = 8;
  h := StringReplace(m, ':', '', [rfReplaceAll]);
  b := StrToIntDef('$' + Copy(h, 1, 2), 0);
  multi := (b and 1) = 1;
  local := (b and 2) = 2;
  ven := VendorOfOui(Copy(h, 1, 6));
  sp := SpecialMac(IfThen(prefix, m + ':00:00:00', m));
  sl := TStringList.Create;
  try
    if prefix then
      sl.Add(_('Tiền tố OUI ') + m)
    else
    begin
      sl.Add(m);
      sl.Add('  ' + _('Dạng viết: ') + LowerCase(StringReplace(m, ':', '-', [rfReplaceAll])) + '  ·  ' +
        LowerCase(Copy(h, 1, 4) + '.' + Copy(h, 5, 4) + '.' + Copy(h, 9, 4)) + '  ·  ' + h);   {noi18n}
    end;
    sl.Add('  OUI: ' + Copy(m, 1, 8));   {noi18n}
    if ven <> '' then
      sl.Add('  ' + _('Nhà sản xuất: ') + ven)
    else if local and not multi then
      sl.Add('  ' + _('Nhà sản xuất: ') + _('không có – MAC do phần mềm tự đặt (xem dưới)'))
    else
      sl.Add('  ' + _('Nhà sản xuất: ') + _('không có trong bảng OUI (IEEE)'));
    if multi then
      sl.Add('  ' + _('Loại: ') + _('multicast / broadcast (nhóm nhận, không phải một card mạng)'))
    else
      sl.Add('  ' + _('Loại: ') + _('unicast (một card mạng)'));
    if local and not multi then
      sl.Add('  ' + _('Quản lý cục bộ (LAA): MAC ngẫu nhiên của điện thoại / laptop (Wi-Fi riêng tư), máy ảo, VPN, Docker – không cho biết hãng, có thể đổi theo từng mạng.'))
    else if not multi then
      sl.Add('  ' + _('Địa chỉ toàn cầu (UAA): do hãng gán cho card mạng.'));
    if sp <> '' then
      sl.Add('  ' + _('Ghi chú: ') + sp);
    Result := TrimRight(sl.Text);
  finally
    sl.Free;
  end;
end;

initialization
  InitCriticalSection(Lock);

finalization
  DoneCriticalSection(Lock);

end.
