{ tKit – lõi bản quyền chung mọi app máy tính tinsoftware (không LCL).
  Bản gốc ở tFolderAudit – sửa ở đây rồi chép Y NGUYÊN sang tNetKit, tVideoAuto, tCleanKit… (không đổi tên unit).
  Phần riêng từng app (dùng thử, tình trạng, gọi máy chủ, chữ hiển thị) vẫn ở <app>_license.pas.

  Mã ký số Ed25519 bằng MỘT khoá chung tKit (máy chủ tBox giữ khoá bí mật; app chỉ nhúng khoá công khai PUB_KEYS):
    - mã lẻ    : "<TT>1-" + base64url(JSON) + "." + base64url(chữ ký), JSON v:1, app = mã app (VD tfa) – chỉ mở app đó;
    - trọn bộ  : "TKS1-…" (tKit Suite – hiển thị "tKit Trọn bộ"), JSON v:2, apps = ["*"] – mở Pro MỌI app tKit, cả app ra sau.
  Mã ngắn: "<TT>-XXXX-XXXX-XXXX-XXXX" / "TKS-…" (kích hoạt online, máy chủ đếm số máy).
  Trọn bộ đếm chỗ THEO MÁY: mã máy chung KitSuiteMachineId (giống nhau ở mọi app) và lưu ở KHO CHUNG
  (Windows %APPDATA%\tinsoftware\tkit.lic · Linux / macOS $XDG_CONFIG_HOME hoặc ~/.config/tinsoftware/tkit.lic;
  kiểm thử TKIT_SUITE_LIC=<tệp> hoặc TKIT_SUITE_FILE=<tệp> – hai tên cùng nghĩa)
  → kích hoạt ở một app, app tKit khác trên máy tự nhận. Mã lẻ vẫn lưu license.lic riêng của từng app (portable).

  Hai cách gọi – cùng MỘT tệp cho mọi app (không sửa riêng ở app nào):
    - mức thấp (tNetKit, tVideoAuto, tCleanKit): KitDecode / KitIsLong / KitIsShort / KitSuiteLoad: string…
    - mức cao (tFolderAudit): KitLicInit một lần rồi KitParseLicense → TKitLic, KitSuiteLoad(out L), KitMidForKey… }
unit tkit_license;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, fpjson;

const
  KIT_SUITE = 'tks';
  KIT_SUITE_KEY = KIT_SUITE;
  KIT_SUITE_PREFIX = 'TKS';
  KIT_SUITE_NAME = 'tKit Suite';             {noi18n}
  KIT_SUITE_NAME_VI = 'tKit Trọn bộ';
  { khoá công khai Ed25519 chung tKit (hex). Thêm khoá mới vào cuối khi đổi khoá – mã cũ vẫn hợp lệ. }
  KIT_PUB_KEYS: array[0..0] of string = (
    'd75814c9c598559de4ac8a774168132bb63bf55f3bbbe8642f220f740d91d981');
  { app tKit hiện có (tên thật) – chỉ để hiện "Áp dụng cho" của mã trọn bộ; app mới thêm vào cuối }
  KIT_SUITE_APPS = 'tFolderAudit · tNetKit · tVideoAuto · tCleanKit · tMediaKit';   {noi18n}

type
  TKitTranslate = function(const S: string): string;
  TKitLicTranslate = TKitTranslate;
  TKitLicPlan = (klpPerpetual, klpAnnual);

  { mã đã xác minh (cách gọi mức cao) }
  TKitLic = record
    Id: string;           // số mã (L-…)
    Key: string;          // mã ngắn (kích hoạt online) – nếu có
    Org: string;          // tên tổ chức
    Seats: Integer;       // số máy
    Plan: TKitLicPlan;
    Issued, Expires, Updates: TDateTime;   // Expires: gói năm; Updates: gói vĩnh viễn được cập nhật tới (0 = không hạn)
    Mid: string;          // mã máy gắn (online); '' = không gắn máy
    Raw: string;          // nguyên văn mã dài
    Suite: Boolean;       // mã trọn bộ TKS
    Apps: string;         // trọn bộ: "*" hoặc danh sách mã app ngăn cách ","
    Shared: Boolean;      // đọc từ kho chung tkit.lic của máy (không phải license.lic của app)
  end;

var
  { hàm dịch của app (chữ trong unit viết tiếng Việt, bọc _()) }
  KitLicTranslate: TKitTranslate = nil;

function KitStripSpaces(const S: string): string;
function KitParseIsoDate(const S: string): TDateTime;
function KitReadText(const FN: string): string;
procedure KitWriteText(const FN, S: string);

function KitMachineName: string;
{ mã máy gốc của hệ điều hành (MachineGuid / machine-id / IOPlatformUUID) }
function KitRawMachineId: string;
{ mã máy 16 hex nhóm 4 – băm (Salt + mã máy gốc); mỗi app mã lẻ dùng Salt riêng (giữ mã cũ) }
function KitMachineIdFor(const Salt: string): string;
{ mã máy cho mã trọn bộ – giống nhau ở mọi app tKit (đếm 1 chỗ / máy) }
function KitSuiteMachineId: string;

{ mã dài của app (AppPrefix1-…) hoặc trọn bộ (TKS1-…) }
function KitIsLong(const S, AppPrefix: string): Boolean;
{ mã ngắn của app (AppPrefix-…) hoặc trọn bộ (TKS-…) }
function KitIsShort(const S, AppPrefix: string): Boolean;
function KitIsSuiteKey(const S: string): Boolean;
{ chuẩn hoá mã ngắn (viết hoa, bỏ khoảng trắng) }
function KitNormShort(const S: string): string;

{ Kiểm chữ ký + app: nhận v:1 có app = AppId, hoặc v:2 có apps chứa AppId / "*".
  O = nội dung (người gọi giải phóng), Raw = mã chuẩn hoá. AppName dùng trong lời báo lỗi. }
function KitDecode(const Text, AppId, AppPrefix, AppName: string; out O: TJSONObject; out Raw, Err: string): Boolean;
function KitIsSuitePayload(O: TJSONObject): Boolean;

{ kho chung mã trọn bộ trên máy }
function KitSuiteFile: string;
function KitSuiteLoad: string; overload;
procedure KitSuiteSave(const Raw: string); overload;
function KitSuiteRemove: Boolean;

{ "tKit Trọn bộ" }
function KitSuiteName: string;
{ "Áp dụng cho: …" – Suite = mã trọn bộ; AppName = app đang chạy (mã lẻ) }
function KitAppliesText(Suite: Boolean; const AppName: string): string; overload;

{ ---------- cách gọi mức cao (tFolderAudit) ---------- }
{ gọi một lần khi mở app: AppKey 'tfa', Prefix 'TFA', AppName 'tFolderAudit', AppMid = mã máy riêng của app (mã lẻ cũ gắn mã này) }
procedure KitLicInit(const AppKey, Prefix, AppName, AppMid: string);
function KitAppKey: string;
function KitPrefix: string;
{ "TFA-…" / "TKS-…" (đúng dạng) theo tiền tố đã KitLicInit }
function KitIsShortKey(const S: string): Boolean;
{ "TFA1-…" / "TKS1-…" }
function KitIsLongLicense(const S: string): Boolean;
{ xác minh mã dài: chữ ký, app (v:1 app = app mình · v:2 apps chứa app mình / *), đúng máy }
function KitParseLicense(const Text: string; out L: TKitLic; out Err: string): Boolean;
{ mã máy dùng khi kích hoạt online bằng mã ngắn này (TKS → mã máy chung) }
function KitMidForKey(const Key: string): string;
function KitSuiteLoad(out L: TKitLic): Boolean; overload;
function KitSuiteSave(const Raw: string; out Err: string): Boolean; overload;
{ "tKit Trọn bộ – mọi app tKit…" / "tFolderAudit" – dòng Áp dụng cho }
function KitAppliesText(const L: TKitLic): string; overload;

implementation

uses
  {$IFDEF WINDOWS}Registry,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Classes, base64, jsonparser, tkit_ed25519, tkit_sha256;

const
  SUITE_SALT = 'tKit|mid|';   {noi18n}

var
  GSuiteMid: string = '';
  GAppKey: string = '';
  GPrefix: string = '';
  GAppName: string = '';
  GAppMid: string = '';

function _(const S: string): string;
begin
  if Assigned(KitLicTranslate) then
    Result := KitLicTranslate(S)
  else
    Result := S;
end;

function KitStripSpaces(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    if not (S[i] in [' ', #9, #10, #13]) then
      Result := Result + S[i];
end;

function KitParseIsoDate(const S: string): TDateTime;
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

function KitReadText(const FN: string): string;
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

procedure KitWriteText(const FN, S: string);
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

{ ---------------- mã máy ---------------- }

function KitMachineName: string;
begin
  {$IFDEF WINDOWS}
  Result := SysUtils.GetEnvironmentVariable('COMPUTERNAME');
  {$ELSE}
  Result := Trim(KitReadText('/etc/hostname'));
  if Result = '' then
    Result := SysUtils.GetEnvironmentVariable('HOSTNAME');
  {$ENDIF}
end;

function KitRawMachineId: string;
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
  Result := Trim(KitReadText('/etc/machine-id'));
  if Result = '' then
    Result := Trim(KitReadText('/var/lib/dbus/machine-id'));
  {$IFDEF DARWIN}
  if Result = '' then
    Result := Trim(KitReadText('/Library/Preferences/SystemConfiguration/com.apple.computer.uuid'));
  {$ENDIF}
  {$ENDIF}
  if Result = '' then
    Result := KitMachineName;
end;

function KitMachineIdFor(const Salt: string): string;
var
  h: string;
begin
  h := UpperCase(Copy(Sha256String(Salt + LowerCase(KitRawMachineId)), 1, 16));
  Result := Copy(h, 1, 4) + '-' + Copy(h, 5, 4) + '-' + Copy(h, 9, 4) + '-' + Copy(h, 13, 4);
end;

function KitSuiteMachineId: string;
begin
  if GSuiteMid = '' then
    GSuiteMid := KitMachineIdFor(SUITE_SALT);
  Result := GSuiteMid;
end;

{ ---------------- dạng mã ---------------- }

function KitIsLong(const S, AppPrefix: string): Boolean;
var
  t: string;
begin
  t := KitStripSpaces(S);
  Result := (Pos(AppPrefix + '1-', t) = 1) or (Pos(KIT_SUITE_PREFIX + '1-', t) = 1);
end;

function KitNormShort(const S: string): string;
begin
  Result := UpperCase(KitStripSpaces(S));
end;

function ShortOf(const T, Prefix: string): Boolean;
var
  i: Integer;
begin
  Result := (Prefix <> '') and (Length(T) = Length(Prefix) + 20) and (Copy(T, 1, Length(Prefix) + 1) = Prefix + '-');
  if Result then
    for i := Length(Prefix) + 2 to Length(T) do
      if not (T[i] in ['0'..'9', 'A'..'Z', '-']) then
        Exit(False);
end;

function KitIsShort(const S, AppPrefix: string): Boolean;
var
  t: string;
begin
  t := KitNormShort(S);
  Result := ShortOf(t, AppPrefix) or ShortOf(t, KIT_SUITE_PREFIX);
end;

function KitIsSuiteKey(const S: string): Boolean;
var
  t: string;
begin
  t := KitNormShort(S);
  Result := ShortOf(t, KIT_SUITE_PREFIX) or (Pos(KIT_SUITE_PREFIX + '1-', t) = 1);
end;

{ ---------------- xác minh ---------------- }

function KitIsSuitePayload(O: TJSONObject): Boolean;
begin
  Result := (O <> nil) and (O.Get('v', 0) = 2) and (O.Get('app', '') = KIT_SUITE);
end;

function AppAccepted(O: TJSONObject; const AppId: string): Boolean;
var
  a: TJSONArray;
  i: Integer;
begin
  Result := False;
  case O.Get('v', 0) of
    1: Result := O.Get('app', '') = AppId;
    2:
      begin
        a := O.Get('apps', TJSONArray(nil));
        if a <> nil then
          for i := 0 to a.Count - 1 do
            if (a.Items[i].JSONType = jtString) and ((a.Strings[i] = '*') or (a.Strings[i] = AppId)) then
              Exit(True);
      end;
  end;
end;

function KitDecode(const Text, AppId, AppPrefix, AppName: string; out O: TJSONObject; out Raw, Err: string): Boolean;
var
  t, pre, payload: string;
  sig: RawByteString;
  sg: TBytes64;
  pk: TBytes32;
  i, dot: Integer;
  ok: Boolean;
  js: TJSONData;
begin
  Result := False;
  O := nil;
  Raw := '';
  Err := '';
  t := KitStripSpaces(Text);
  if Pos(AppPrefix + '1-', t) = 1 then
    pre := AppPrefix + '1-'
  else if Pos(KIT_SUITE_PREFIX + '1-', t) = 1 then
    pre := KIT_SUITE_PREFIX + '1-'
  else
  begin
    Err := Format(_('Không phải mã kích hoạt %s (phải bắt đầu bằng %s hoặc mã trọn bộ tKit %s).'),
      [AppName, AppPrefix + '1-', KIT_SUITE_PREFIX + '1-']);
    Exit;
  end;
  Raw := t;
  Delete(t, 1, Length(pre));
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
  for i := 0 to High(KIT_PUB_KEYS) do
    if HexToBytes(KIT_PUB_KEYS[i], pk, 32) and Ed25519Verify(payload, sg, pk) then
    begin
      ok := True;
      Break;
    end;
  if not ok then
  begin
    Err := _('Mã kích hoạt không hợp lệ (chữ ký không khớp) – mã bị sửa hoặc không phải do tinsoftware cấp.');
    Exit;
  end;
  try
    js := GetJSON(payload);
  except
    js := nil;
  end;
  if not (js is TJSONObject) then
  begin
    js.Free;
    Err := _('Mã kích hoạt không đọc được.');
    Exit;
  end;
  O := TJSONObject(js);
  if not AppAccepted(O, AppId) then
  begin
    FreeAndNil(O);
    Err := Format(_('Mã kích hoạt không dành cho phiên bản %s này.'), [AppName]);
    Exit;
  end;
  Result := True;
end;

{ ---------------- kho chung mã trọn bộ ---------------- }

function KitSuiteFile: string;
{$IFNDEF WINDOWS}
var
  x, d: string;
{$ENDIF}
begin
  Result := Trim(SysUtils.GetEnvironmentVariable('TKIT_SUITE_LIC'));
  if Result = '' then
    Result := Trim(SysUtils.GetEnvironmentVariable('TKIT_SUITE_FILE'));
  if Result <> '' then
    Exit;
  {$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('APPDATA')) + 'tinsoftware' + PathDelim + 'tkit.lic';
  {$ELSE}
  d := IncludeTrailingPathDelimiter(GetUserDir) + '.config' + PathDelim + 'tinsoftware' + PathDelim + 'tkit.lic';
  x := Trim(SysUtils.GetEnvironmentVariable('XDG_CONFIG_HOME'));
  if x = '' then
    Exit(d);
  Result := IncludeTrailingPathDelimiter(x) + 'tinsoftware' + PathDelim + 'tkit.lic';
  // bản cũ của vài app ghi ở ~/.config dù có XDG_CONFIG_HOME – còn tệp đó thì dùng tiếp
  if not FileExists(Result) and FileExists(d) then
    Result := d;
  {$ENDIF}
end;

function KitSuiteLoad: string; overload;
begin
  if FileExists(KitSuiteFile) then
    Result := Trim(KitReadText(KitSuiteFile))
  else
    Result := '';
end;

procedure KitSuiteSave(const Raw: string); overload;
begin
  ForceDirectories(ExtractFileDir(KitSuiteFile));
  KitWriteText(KitSuiteFile, Raw);
  {$IFDEF UNIX}
  FpChmod(KitSuiteFile, &600);
  {$ENDIF}
end;

function KitSuiteRemove: Boolean;
begin
  Result := not FileExists(KitSuiteFile) or SysUtils.DeleteFile(KitSuiteFile);
end;

function KitSuiteName: string;
begin
  Result := _('tKit Trọn bộ');
end;

function KitAppliesText(Suite: Boolean; const AppName: string): string; overload;
begin
  if Suite then
    Result := Format(_('Áp dụng cho: %s và các app tKit ra sau'), [KIT_SUITE_APPS])
  else
    Result := Format(_('Áp dụng cho: %s'), [AppName]);
end;

{ ---------------- cách gọi mức cao (tFolderAudit) ---------------- }

function IfThen(B: Boolean; const T, F: string): string;
begin
  if B then
    Result := T
  else
    Result := F;
end;

procedure KitLicInit(const AppKey, Prefix, AppName, AppMid: string);
begin
  GAppKey := LowerCase(AppKey);
  GPrefix := UpperCase(Prefix);
  GAppName := AppName;
  GAppMid := AppMid;
end;

function KitAppKey: string;
begin
  Result := GAppKey;
end;

function KitPrefix: string;
begin
  Result := GPrefix;
end;

function KitIsShortKey(const S: string): Boolean;
var
  t: string;
begin
  t := UpperCase(KitStripSpaces(S));
  Result := ShortOf(t, GPrefix) or ShortOf(t, KIT_SUITE_PREFIX);
end;

function KitIsLongLicense(const S: string): Boolean;
var
  t: string;
begin
  t := KitStripSpaces(S);
  Result := ((GPrefix <> '') and (Pos(GPrefix + '1-', t) = 1)) or (Pos(KIT_SUITE_PREFIX + '1-', t) = 1);
end;

function KitMidForKey(const Key: string): string;
begin
  if KitIsSuiteKey(Key) then
    Result := KitSuiteMachineId
  else
    Result := GAppMid;
end;

{ ---------- xác minh ---------- }

function KitParseLicense(const Text: string; out L: TKitLic; out Err: string): Boolean;
var
  t, payload, pre: string;
  sig: RawByteString;
  sg: TBytes64;
  pk: TBytes32;
  i, dot: Integer;
  ok: Boolean;
  js: TJSONData;
  o: TJSONObject;
  a: TJSONArray;
begin
  Result := False;
  Err := '';
  L := Default(TKitLic);
  t := KitStripSpaces(Text);
  if Pos(KIT_SUITE_PREFIX + '1-', t) = 1 then
    pre := KIT_SUITE_PREFIX + '1-'
  else if (GPrefix <> '') and (Pos(GPrefix + '1-', t) = 1) then
    pre := GPrefix + '1-'
  else
  begin
    Err := Format(_('Không phải mã kích hoạt %s (phải bắt đầu bằng %s1- hoặc TKS1-).'), [GAppName, GPrefix]);
    Exit;
  end;
  Delete(t, 1, Length(pre));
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
  for i := 0 to High(KIT_PUB_KEYS) do
    if HexToBytes(KIT_PUB_KEYS[i], pk, 32) and Ed25519Verify(payload, sg, pk) then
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
    case o.Get('v', 0) of
      1:
        ok := (o.Get('app', '') = GAppKey) and (pre <> KIT_SUITE_PREFIX + '1-');
      2:
        begin
          ok := False;
          L.Suite := True;
          a := o.Get('apps', TJSONArray(nil));
          if a <> nil then
            for i := 0 to a.Count - 1 do
            begin
              L.Apps := L.Apps + IfThen(L.Apps <> '', ',', '') + a.Strings[i];
              if (a.Strings[i] = '*') or SameText(a.Strings[i], GAppKey) then
                ok := True;
            end;
        end;
    else
      ok := False;
    end;
    if not ok then
    begin
      Err := Format(_('Mã kích hoạt không dành cho %s (hoặc cần bản %s mới hơn).'), [GAppName, GAppName]);
      Exit;
    end;
    L.Id := o.Get('id', '');
    L.Key := o.Get('key', '');
    L.Org := o.Get('org', '');
    L.Seats := o.Get('seats', 1);
    if o.Get('plan', '') = 'annual' then
      L.Plan := klpAnnual
    else
      L.Plan := klpPerpetual;
    L.Issued := KitParseIsoDate(o.Get('iss', ''));
    L.Expires := KitParseIsoDate(o.Get('exp', ''));
    L.Updates := KitParseIsoDate(o.Get('upd', ''));
    L.Mid := o.Get('mid', '');
    L.Raw := pre + t;
  finally
    js.Free;
  end;
  if (L.Mid <> '') and not SameText(L.Mid, KitMidForKey(L.Raw)) then
  begin
    Err := Format(_('Mã này đã kích hoạt cho máy khác (mã máy %s). Máy này: %s – hãy kích hoạt lại bằng mã ngắn.'),
      [L.Mid, KitMidForKey(L.Raw)]);
    Exit;
  end;
  Result := True;
end;

function KitSuiteLoad(out L: TKitLic): Boolean; overload;
var
  e: string;
begin
  L := Default(TKitLic);
  Result := FileExists(KitSuiteFile) and KitParseLicense(KitReadText(KitSuiteFile), L, e) and L.Suite;
  if Result then
    L.Shared := True;
end;

function KitSuiteSave(const Raw: string; out Err: string): Boolean; overload;
var
  sl: TStringList;
begin
  Err := '';
  sl := TStringList.Create;
  try
    try
      ForceDirectories(ExtractFileDir(KitSuiteFile));
      sl.Text := Trim(Raw);
      sl.SaveToFile(KitSuiteFile);
      {$IFDEF UNIX}
      FpChmod(KitSuiteFile, &600);
      {$ENDIF}
      Result := True;
    except
      on E: Exception do
      begin
        Err := E.Message;
        Result := False;
      end;
    end;
  finally
    sl.Free;
  end;
end;

function KitAppliesText(const L: TKitLic): string; overload;
begin
  if not L.Suite then
    Result := GAppName
  else if (L.Apps = '') or (Pos('*', L.Apps) > 0) then
    Result := _(KIT_SUITE_NAME_VI) + ' – ' + _('mọi app tKit (tFolderAudit, tNetKit, tCleanKit, tVideoAuto, tMediaKit…), cả app ra sau')
  else
    Result := _(KIT_SUITE_NAME_VI) + ' – ' + L.Apps;
end;

end.
