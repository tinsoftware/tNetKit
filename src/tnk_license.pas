{ tNetKit – mã kích hoạt Pro (bản quyền chung tKit – chép từ tFolderAudit src/tfa_license.pas, cùng khóa công khai).
  Mã = "TNK1-" + base64url(nội dung JSON) + "." + base64url(chữ ký Ed25519 của nội dung).
  App chỉ giữ KHOÁ CÔNG KHAI để xác minh – không cần mạng (máy chủ nội bộ không ra Internet vẫn dùng được).
  Hai cách nhận mã:
    - offline: dán mã dài / mở file .lic do tinsoftware cấp (gắn tên tổ chức + số máy, không gắn máy cụ thể);
    - online : nhập mã ngắn TNK-XXXX-XXXX-XXXX-XXXX → máy chủ đếm số máy, trả về mã dài gắn mã máy này.
  Hạn dùng: vĩnh viễn (dùng mãi các bản phát hành trước hạn cập nhật "upd") hoặc theo năm (hết "exp" thì khóa Pro).
  Chưa có mã: dùng thử Pro 30 ngày tính từ lần chạy đầu (ghi ở nhiều nơi, sửa tay = hết hạn dùng thử).
  Không phụ thuộc LCL (dùng chung giao diện, dòng lệnh, bản NAS). }
unit tnk_license;

{$mode objfpc}{$H+}

interface

const
  TRIAL_DAYS = 30;
  { máy chủ kích hoạt chung tKit (tBox – tbox.tinsoftware.net, bản quyền chung mọi app máy tính tinsoftware);
    đổi bằng biến môi trường TNK_LICENSE_API }
  LICENSE_API_DEFAULT = 'https://tbox.tinsoftware.net/api/tkit';
  { mã app trong hệ bản quyền chung tKit – mã của app khác (tiền tố khác) không mở được app này }
  KIT_APP = 'tnk';
  LICENSE_BUY_URL = 'https://tinsoftware.net/app/tnetkit#mua';   // khung Mua bản quyền Pro (gói, giá → trang thanh toán tBox)
  { trang giao dịch tBox (đường dẫn tiếng Anh, bản tiếng Anh dưới /en/): mua trực tiếp · kích hoạt máy KHÔNG có Internet –
    khách nhập mã ngắn + "Mã máy này" trên điện thoại / máy khác → nhận mã dài GẮN máy này (máy chủ đếm số máy như online).
    Khách mua lẻ chỉ nhận mã ngắn; mã dài không gắn máy chỉ quản trị cấp tay. }
  LICENSE_SHOP_URL = 'https://tbox.tinsoftware.net/buy/tnetkit';
  LICENSE_ACTIVATE_URL = 'https://tbox.tinsoftware.net/activate/tnetkit';

{ Link trang kích hoạt máy không có Internet, điền sẵn mã máy này (và mã ngắn nếu có) – để hiện / sao chép / mã QR trong màn hình Kích hoạt Pro }
function OfflineActivateUrl(const AKey: string = ''; En: Boolean = False): string;

type
  TLicPlan = (lpPerpetual, lpAnnual);

  TLicense = record
    Id: string;           // số mã (L-000123)
    Key: string;          // mã ngắn (kích hoạt online) – nếu có
    Org: string;          // tên tổ chức (hiện trên báo cáo & Giới thiệu)
    Seats: Integer;       // số máy được dùng
    Plan: TLicPlan;
    Issued: TDateTime;
    Expires: TDateTime;   // theo năm: hết hạn dùng Pro; 0 = không hạn
    Updates: TDateTime;   // được dùng các bản phát hành tới ngày này; 0 = không giới hạn
    Mid: string;          // mã máy (kích hoạt online); '' = không gắn máy
    Raw: string;          // nguyên văn mã dài
  end;

  TProState = (
    psTrial,         // đang dùng thử
    psTrialExpired,  // hết dùng thử, chưa có mã
    psLicensed,      // đã kích hoạt, còn hạn
    psLicExpired,    // mã theo năm đã hết hạn
    psLicTooNew      // mã vĩnh viễn – bản app này phát hành sau hạn cập nhật
  );

{ Xác minh mã dài (chữ ký, đúng máy). Err = lý do khi sai. }
function ParseLicense(const Text: string; out L: TLicense; out Err: string): Boolean;
{ Mã đang dùng (file license.lic trong thư mục cấu hình, hoặc biến môi trường TNK_LICENSE = mã / đường dẫn file). }
function CurrentLicense(out L: TLicense): Boolean;
{ Cài mã dài (dán / file .lic). }
function InstallLicense(const TextOrFile: string; out L: TLicense; out Err: string): Boolean;
{ Kích hoạt online bằng mã ngắn (hoặc mã dài đã có, để gắn máy). }
function ActivateOnline(const Key: string; out L: TLicense; out Err: string): Boolean;
{ Gỡ mã khỏi máy này (online: trả lại 1 chỗ máy cho máy chủ). }
function RemoveLicense(out Msg: string): Boolean;
function LicenseFile: string;
function IsShortKey(const S: string): Boolean;
function IsLongLicense(const S: string): Boolean;

{ Mã máy (16 hex, nhóm 4) – từ MachineGuid (Windows) / machine-id (Linux) / IOPlatformUUID (macOS). }
function MachineId: string;
function MachineName: string;
function BuildDate: TDateTime;

function ProState: TProState;
procedure ResetProState;
function TrialDaysLeft: Integer;
{ Một dòng tình trạng: "Pro – Công ty X · 5 máy · hạn 31/12/2027" / "Dùng thử Pro: còn 12 ngày" … }
function ProStatusText: string;
{ Gợi ý cách mở khóa (cho thông báo "… là tính năng PRO"). }
function ProUnlockHint: string;
function PlanName(P: TLicPlan): string;
function LicenseApi: string;

implementation

uses
  {$IFDEF WINDOWS}Registry,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Classes, SysUtils, DateUtils, IniFiles, base64, fpjson, jsonparser,
  tkit_ed25519, tkit_sha256, tnk_sys, tnk_brand, tnk_i18n;

const
  { khóa công khai Ed25519 của tinsoftware (hex). Thêm khóa mới vào cuối khi đổi khóa – mã cũ vẫn hợp lệ. }
  PUB_KEYS: array[0..0] of string = (
    'd75814c9c598559de4ac8a774168132bb63bf55f3bbbe8642f220f740d91d981');
  TRIAL_SALT = 'tNetKit|trial|v1|';   {noi18n}

var
  GStateDone: Boolean = False;
  GState: TProState;
  GLic: TLicense;
  GHasLic: Boolean;
  GTrialStart: TDateTime;
  GMid: string = '';

{ ---------------- tiện ích ---------------- }

function B64UrlDecode(const S: string): RawByteString;
var
  t: string;
begin
  t := StringReplace(StringReplace(S, '-', '+', [rfReplaceAll]), '_', '/', [rfReplaceAll]);
  while (Length(t) mod 4) <> 0 do
    t := t + '=';
  try
    Result := DecodeStringBase64(t);
  except
    Result := '';
  end;
end;

function StripSpaces(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    if not (S[i] in [' ', #9, #10, #13]) then
      Result := Result + S[i];
end;

function ParseIsoDate(const S: string): TDateTime;
var
  y, m, d: Integer;
begin
  Result := 0;
  if Length(S) < 10 then
    Exit;
  y := StrToIntDef(Copy(S, 1, 4), 0);
  m := StrToIntDef(Copy(S, 6, 2), 0);
  d := StrToIntDef(Copy(S, 9, 2), 0);
  if not TryEncodeDate(y, m, d, Result) then
    Result := 0;
end;

function BuildDate: TDateTime;
const
  BD = {$I %DATE%};   // yyyy/mm/dd lúc biên dịch
begin
  Result := ParseIsoDate(BD);
  if Result = 0 then
    Result := Date;
end;

function ReadTextFile(const FN: string): string;
var
  sl: TStringList;
begin
  Result := '';
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(FN);
      Result := sl.Text;
    except
      Result := '';
    end;
  finally
    sl.Free;
  end;
end;

procedure WriteTextFile(const FN, S: string);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Text := S;
    sl.SaveToFile(FN);
  finally
    sl.Free;
  end;
end;

function IsLongLicense(const S: string): Boolean;
begin
  Result := Pos('TNK1-', StripSpaces(S)) = 1;
end;

function IsShortKey(const S: string): Boolean;
var
  t: string;
  i: Integer;
begin
  t := UpperCase(StripSpaces(S));
  Result := (Length(t) = 23) and (Copy(t, 1, 4) = 'TNK-');
  if Result then
    for i := 5 to Length(t) do
      if not (t[i] in ['0'..'9', 'A'..'Z', '-']) then
        Exit(False);
end;

function PlanName(P: TLicPlan): string;
begin
  if P = lpAnnual then
    Result := _('theo năm')
  else
    Result := _('vĩnh viễn');
end;

function LicenseApi: string;
begin
  Result := Trim(SysUtils.GetEnvironmentVariable('TNK_LICENSE_API'));
  if Result = '' then
    Result := LICENSE_API_DEFAULT;
  while (Result <> '') and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

{ ---------------- mã máy ---------------- }

function RawMachineId: string;
{$IFDEF WINDOWS}
var
  r: TRegistry;
{$ENDIF}
begin
  Result := '';
  {$IFDEF WINDOWS}
  r := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if r.OpenKeyReadOnly('SOFTWARE\Microsoft\Cryptography') then
      Result := r.ReadString('MachineGuid');
  except
    Result := '';
  end;
  r.Free;
  {$ELSE}
  Result := Trim(ReadTextFile('/etc/machine-id'));
  if Result = '' then
    Result := Trim(ReadTextFile('/var/lib/dbus/machine-id'));
  {$IFDEF DARWIN}
  if Result = '' then
    Result := Trim(ReadTextFile('/Library/Preferences/SystemConfiguration/com.apple.computer.uuid'));
  {$ENDIF}
  {$ENDIF}
  if Result = '' then
    Result := MachineName;
end;

function MachineName: string;
begin
  {$IFDEF WINDOWS}
  Result := SysUtils.GetEnvironmentVariable('COMPUTERNAME');
  {$ELSE}
  Result := Trim(ReadTextFile('/etc/hostname'));
  if Result = '' then
    Result := SysUtils.GetEnvironmentVariable('HOSTNAME');
  {$ENDIF}
end;

function MachineId: string;
var
  h: string;
begin
  if GMid = '' then
  begin
    h := UpperCase(Copy(Sha256String('tNetKit|mid|' + LowerCase(RawMachineId)), 1, 16));   {noi18n}
    GMid := Copy(h, 1, 4) + '-' + Copy(h, 5, 4) + '-' + Copy(h, 9, 4) + '-' + Copy(h, 13, 4);
  end;
  Result := GMid;
end;

{ ---------------- xác minh mã ---------------- }

function HexToBytes(const H: string; var Buf; N: Integer): Boolean;
var
  i, v: Integer;
  p: PByte;
begin
  Result := Length(H) = N * 2;
  if not Result then
    Exit;
  p := @Buf;
  for i := 0 to N - 1 do
  begin
    v := StrToIntDef('$' + Copy(H, i * 2 + 1, 2), -1);
    if v < 0 then
      Exit(False);
    p[i] := v;
  end;
end;

function ParseLicense(const Text: string; out L: TLicense; out Err: string): Boolean;
var
  t, payload, sigs: string;
  sig: RawByteString;
  sg: TBytes64;
  pk: TBytes32;
  i, dot: Integer;
  ok: Boolean;
  js: TJSONData;
  o: TJSONObject;
begin
  Result := False;
  Err := '';
  L := Default(TLicense);
  t := StripSpaces(Text);
  if Pos('TNK1-', t) <> 1 then
  begin
    Err := _('Không phải mã kích hoạt tNetKit (phải bắt đầu bằng TNK1-).');
    Exit;
  end;
  Delete(t, 1, 5);
  dot := Pos('.', t);
  if dot = 0 then
  begin
    Err := _('Mã kích hoạt không đầy đủ – hãy dán lại toàn bộ mã.');
    Exit;
  end;
  payload := B64UrlDecode(Copy(t, 1, dot - 1));
  sig := B64UrlDecode(Copy(t, dot + 1, MaxInt));
  if (payload = '') or (Length(sig) <> 64) then
  begin
    Err := _('Mã kích hoạt không đầy đủ – hãy dán lại toàn bộ mã.');
    Exit;
  end;
  Move(sig[1], sg[0], 64);
  ok := False;
  for i := 0 to High(PUB_KEYS) do
    if HexToBytes(PUB_KEYS[i], pk, 32) and Ed25519Verify(payload, sg, pk) then
    begin
      ok := True;
      Break;
    end;
  if not ok then
  begin
    Err := _('Mã kích hoạt không hợp lệ (chữ ký không khớp) – mã bị sửa hoặc không phải do tinsoftware cấp.');
    Exit;
  end;
  js := nil;
  try
    try
      js := GetJSON(payload);
    except
      js := nil;
    end;
    if not (js is TJSONObject) then
    begin
      Err := _('Mã kích hoạt không đọc được.');
      Exit;
    end;
    o := TJSONObject(js);
    if (o.Get('app', '') <> KIT_APP) or (o.Get('v', 0) <> 1) then
    begin
      Err := _('Mã kích hoạt không dành cho phiên bản tNetKit này.');
      Exit;
    end;
    L.Id := o.Get('id', '');
    L.Key := o.Get('key', '');
    L.Org := o.Get('org', '');
    L.Seats := o.Get('seats', 1);
    if o.Get('plan', '') = 'annual' then
      L.Plan := lpAnnual
    else
      L.Plan := lpPerpetual;
    L.Issued := ParseIsoDate(o.Get('iss', ''));
    L.Expires := ParseIsoDate(o.Get('exp', ''));
    L.Updates := ParseIsoDate(o.Get('upd', ''));
    L.Mid := o.Get('mid', '');
    L.Raw := 'TNK1-' + t;
  finally
    js.Free;
  end;
  if (L.Mid <> '') and not SameText(L.Mid, MachineId) then
  begin
    Err := Format(_('Mã này đã kích hoạt cho máy khác (mã máy %s). Máy này: %s – hãy kích hoạt lại bằng mã ngắn.'),
      [L.Mid, MachineId]);
    Exit;
  end;
  Result := True;
end;

function LicenseFile: string;
begin
  Result := DataDir + 'license.lic';
end;

function LoadLicenseText: string;
var
  e: string;
begin
  e := Trim(SysUtils.GetEnvironmentVariable('TNK_LICENSE'));
  if e <> '' then
  begin
    if FileExists(e) then
      Exit(ReadTextFile(e));
    Exit(e);
  end;
  if FileExists(LicenseFile) then
    Result := ReadTextFile(LicenseFile)
  else
    Result := '';
end;

function CurrentLicense(out L: TLicense): Boolean;
begin
  ProState;
  L := GLic;
  Result := GHasLic;
end;

procedure SaveLicense(const L: TLicense);
begin
  WriteTextFile(LicenseFile, L.Raw);
  {$IFDEF UNIX}
  FpChmod(LicenseFile, &600);
  {$ENDIF}
  ResetProState;
end;

function InstallLicense(const TextOrFile: string; out L: TLicense; out Err: string): Boolean;
var
  t: string;
begin
  t := Trim(TextOrFile);
  if (t <> '') and not IsLongLicense(t) and FileExists(t) then
    t := ReadTextFile(t);
  Result := ParseLicense(t, L, Err);
  if not Result then
    Exit;
  if (L.Plan = lpAnnual) and (L.Expires > 0) and (Date > L.Expires) then
  begin
    Err := Format(_('Mã kích hoạt đã hết hạn ngày %s.'), [FormatDateTime('dd"/"mm"/"yyyy', L.Expires)]);
    Exit(False);
  end;
  try
    SaveLicense(L);
  except
    on E: Exception do
    begin
      Err := Format(_('Không ghi được file mã kích hoạt: %s'), [E.Message]);
      Exit(False);
    end;
  end;
end;

{ ---------------- online ---------------- }

function JsonEsc(const S: string): string;
begin
  Result := '"' + StringToJSONString(S) + '"';
end;

function PostJson(const Path, Body: string; out Resp: TJSONObject; out Err: string): Boolean;
var
  dir, req, outf, o, http: string;
  code: Integer;
  js: TJSONData;
begin
  Result := False;
  Resp := nil;
  Err := '';
  if CurlExe = '' then
  begin
    Err := _('Máy này không có curl – không kích hoạt online được. Hãy xin mã kích hoạt offline (mã dài / file .lic).');
    Exit;
  end;
  dir := DataDir + 'tmp' + PathDelim;
  ForceDirectories(dir);
  req := dir + 'lic_req.json';
  outf := dir + 'lic_resp.json';
  WriteTextFile(req, Body);
  SysUtils.DeleteFile(outf);
  try
    code := RunCapture(CurlExe, ['-sS', '-m', '30', '-X', 'POST', '-H', 'Content-Type: application/json',
      '--data-binary', '@' + req, '-o', outf, '-w', '%{http_code}', LicenseApi + Path], o, 40000);
    if code <> 0 then
    begin
      Err := Format(_('Không kết nối được máy chủ kích hoạt (%s). Máy không ra Internet thì dùng mã offline.'),
        [Trim(o)]);
      Exit;
    end;
    http := Trim(o);
    js := nil;
    try
      js := GetJSON(ReadTextFile(outf));
    except
      js := nil;
    end;
    if not (js is TJSONObject) then
    begin
      js.Free;
      Err := Format(_('Máy chủ kích hoạt trả lời không hợp lệ (HTTP %s).'), [http]);
      Exit;
    end;
    Resp := TJSONObject(js);
    if Resp.Get('error', '') <> '' then
    begin
      Err := Resp.Get('error', '');
      FreeAndNil(Resp);
      Exit;
    end;
    Result := True;
  finally
    SysUtils.DeleteFile(req);
    SysUtils.DeleteFile(outf);
  end;
end;

function ActivateOnline(const Key: string; out L: TLicense; out Err: string): Boolean;
var
  k, body: string;
  r: TJSONObject;
begin
  Result := False;
  L := Default(TLicense);
  k := UpperCase(StripSpaces(Key));
  if IsLongLicense(Key) then
  begin
    // mã dài có số mã → xin máy chủ gắn máy (đếm chỗ)
    if not ParseLicense(Key, L, Err) then
      Exit;
    if L.Key = '' then
      Exit(InstallLicense(Key, L, Err));
    k := L.Key;
  end;
  if not IsShortKey(k) then
  begin
    Err := _('Mã ngắn có dạng TNK-XXXX-XXXX-XXXX-XXXX.');
    Exit;
  end;
  body := '{"app":"' + KIT_APP + '","key":' + JsonEsc(k) + ',"mid":' + JsonEsc(MachineId) + ',"host":' + JsonEsc(MachineName) +
    ',"ver":' + JsonEsc(AppVersion) + '}';
  if not PostJson('/activate', body, r, Err) then
    Exit;
  try
    Result := InstallLicense(r.Get('lic', ''), L, Err);
  finally
    r.Free;
  end;
end;

function RemoveLicense(out Msg: string): Boolean;
var
  L: TLicense;
  r: TJSONObject;
  e: string;
begin
  Msg := '';
  Result := True;
  if CurrentLicense(L) and (L.Mid <> '') and (L.Key <> '') then
  begin
    if PostJson('/deactivate', '{"app":"' + KIT_APP + '","key":' + JsonEsc(L.Key) + ',"mid":' + JsonEsc(MachineId) + '}', r, e) then
    begin
      r.Free;
      Msg := _('Đã trả lại 1 chỗ máy cho mã này – có thể kích hoạt trên máy khác.');
    end
    else
      Msg := Format(_('Chưa báo được máy chủ (%s) – chỗ máy này vẫn tính cho tới khi tinsoftware gỡ giúp.'), [e]);
  end;
  if FileExists(LicenseFile) and not SysUtils.DeleteFile(LicenseFile) then
  begin
    Msg := _('Không xóa được file mã kích hoạt.');
    Result := False;
  end;
  ResetProState;
end;

{ ---------------- dùng thử ---------------- }

function TrialStamp(D: TDateTime): string;
var
  s: string;
begin
  s := FormatDateTime('yyyymmdd', D);
  Result := s + '-' + Copy(Sha256String(TRIAL_SALT + s + '|' + MachineId), 1, 10);
end;

{ đọc dấu: 0 = không có; -1 = bị sửa; còn lại = ngày bắt đầu }
function ParseStamp(const S: string): TDateTime;
var
  d: TDateTime;
  t: string;
begin
  t := Trim(S);
  if t = '' then
    Exit(0);
  d := ParseIsoDate(Copy(t, 1, 4) + '-' + Copy(t, 5, 2) + '-' + Copy(t, 7, 2));
  if (d = 0) or (TrialStamp(d) <> t) or (d > Date + 1) then
    Exit(-1);
  Result := d;
end;

function HomeStampFile: string;
begin
  {$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('LOCALAPPDATA')) + 'tinsoftware' +
    PathDelim + '.tnk';
  {$ELSE}
  Result := IncludeTrailingPathDelimiter(GetUserDir) + '.local' + PathDelim + 'share' + PathDelim + 'tinsoftware' +
    PathDelim + '.tnk';
  {$ENDIF}
end;

function ReadStamps(out Stamps: array of string): Integer;
var
  ini: TIniFile;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  Stamps[0] := '';
  Stamps[1] := '';
  Stamps[2] := '';
  try
    ini := TIniFile.Create(DataDir + 'pro.ini');
    try
      Stamps[0] := ini.ReadString('trial', 't', '');
    finally
      ini.Free;
    end;
  except
  end;
  Stamps[1] := Trim(ReadTextFile(HomeStampFile));
  {$IFDEF WINDOWS}
  r := TRegistry.Create;
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKeyReadOnly('Software\tinsoftware\tNetKit') and r.ValueExists('t') then
      Stamps[2] := r.ReadString('t');
  except
  end;
  r.Free;
  {$ENDIF}
  Result := 3;
end;

procedure WriteStamps(const S: string);
var
  ini: TIniFile;
  {$IFDEF WINDOWS}
  r: TRegistry;
  {$ENDIF}
begin
  try
    ini := TIniFile.Create(DataDir + 'pro.ini');
    try
      if ini.ReadString('trial', 't', '') = '' then
        ini.WriteString('trial', 't', S);
    finally
      ini.Free;
    end;
  except
  end;
  try
    if not FileExists(HomeStampFile) then
    begin
      ForceDirectories(ExtractFileDir(HomeStampFile));
      WriteTextFile(HomeStampFile, S);
    end;
  except
  end;
  {$IFDEF WINDOWS}
  r := TRegistry.Create;
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKey('Software\tinsoftware\tNetKit', True) and not r.ValueExists('t') then
      r.WriteString('t', S);
  except
  end;
  r.Free;
  {$ENDIF}
end;

function ComputeTrialStart: TDateTime;
var
  st: array[0..2] of string;
  i: Integer;
  d: TDateTime;
begin
  ReadStamps(st);
  Result := 0;
  for i := 0 to 2 do
  begin
    d := ParseStamp(st[i]);
    if d < 0 then
      Exit(Date - 10 * TRIAL_DAYS);   // dấu bị sửa → coi như hết dùng thử
    if (d > 0) and ((Result = 0) or (d < Result)) then
      Result := d;
  end;
  if Result = 0 then
    Result := Date;
  WriteStamps(TrialStamp(Result));
end;

function TrialDaysLeft: Integer;
begin
  ProState;
  if GTrialStart = 0 then
    Exit(0);
  Result := TRIAL_DAYS - Trunc(Date - GTrialStart);
  if Result < 0 then
    Result := 0;
  if Result > TRIAL_DAYS then
    Result := TRIAL_DAYS;
end;

{ ---------------- tình trạng ---------------- }

procedure ResetProState;
begin
  GStateDone := False;
end;

function ProState: TProState;
var
  t, e: string;
begin
  if not GStateDone then
  begin
    GHasLic := False;
    GLic := Default(TLicense);
    GTrialStart := 0;
    { kiểm thử: TNK_PRO_TEST=locked giả lập đã hết dùng thử (chỉ khoá bớt, không mở thêm được gì) }
    if SameText(Trim(SysUtils.GetEnvironmentVariable('TNK_PRO_TEST')), 'locked') then   {noi18n}
    begin
      GState := psTrialExpired;
      GStateDone := True;
      Exit(GState);
    end;
    t := LoadLicenseText;
    if (t <> '') and ParseLicense(t, GLic, e) then
    begin
      GHasLic := True;
      if (GLic.Plan = lpAnnual) and (GLic.Expires > 0) and (Date > GLic.Expires) then
        GState := psLicExpired
      else if (GLic.Updates > 0) and (BuildDate > GLic.Updates) then
        GState := psLicTooNew
      else
        GState := psLicensed;
    end
    else
    begin
      GTrialStart := ComputeTrialStart;
      if Date - GTrialStart < TRIAL_DAYS then
        GState := psTrial
      else
        GState := psTrialExpired;
    end;
    GStateDone := True;
  end;
  Result := GState;
end;

function ProStatusText: string;
var
  s: string;
begin
  case ProState of
    psTrial:
      Result := Format(_('Dùng thử Pro: còn %d ngày'), [TrialDaysLeft]);
    psTrialExpired:
      Result := _('Đã hết 30 ngày dùng thử Pro – nhập mã kích hoạt để dùng tiếp các tính năng PRO');
    psLicensed:
      begin
        s := 'Pro – ' + GLic.Org;
        if GLic.Seats > 0 then
          s := s + ' · ' + Format(_('%d máy'), [GLic.Seats]);
        if (GLic.Plan = lpAnnual) and (GLic.Expires > 0) then
          s := s + ' · ' + Format(_('hạn %s'), [FormatDateTime('dd"/"mm"/"yyyy', GLic.Expires)])
        else
          s := s + ' · ' + PlanName(lpPerpetual);
        Result := s;
      end;
    psLicExpired:
      Result := Format(_('Mã Pro (theo năm) đã hết hạn ngày %s – gia hạn để dùng tiếp các tính năng PRO'),
        [FormatDateTime('dd"/"mm"/"yyyy', GLic.Expires)]);
    psLicTooNew:
      Result := Format(_('Mã Pro vĩnh viễn được cập nhật tới %s – bản này phát hành %s. Dùng bản cũ hơn hoặc gia hạn cập nhật.'),
        [FormatDateTime('dd"/"mm"/"yyyy', GLic.Updates), FormatDateTime('dd"/"mm"/"yyyy', BuildDate)]);
  end;
end;

function ProUnlockHint: string;
begin
  Result := ProStatusText;
  if (Result <> '') and (Result[Length(Result)] <> '.') then
    Result := Result + '.';
  Result := Result + ' ' + _('Kích hoạt: Giới thiệu › Kích hoạt Pro.');
end;


function OfflineActivateUrl(const AKey: string; En: Boolean): string;
begin
  Result := LICENSE_ACTIVATE_URL;
  if En then Result := StringReplace(Result, '/activate/', '/en/activate/', []);   {noi18n}
  Result := Result + '?m=' + MachineId;   {noi18n}
  if AKey <> '' then Result := Result + '&k=' + AKey;   {noi18n}
end;

end.
