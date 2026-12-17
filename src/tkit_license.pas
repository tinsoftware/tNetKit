{ tKit – lõi bản quyền chung mọi app máy tính tinsoftware (không LCL).
  Bản gốc ở tFolderAudit – sửa ở đây rồi chép Y NGUYÊN sang tNetKit, tVideoAuto, tCleanKit… (không đổi tên unit).
  Phần riêng từng app (dùng thử, tình trạng, gọi máy chủ, chữ hiển thị) vẫn ở <app>_license.pas.

  Mã ký số Ed25519 bằng MỘT khoá chung tKit (máy chủ tBox giữ khoá bí mật; app chỉ nhúng khoá công khai PUB_KEYS):
    - mã lẻ    : "<TT>1-" + base64url(JSON) + "." + base64url(chữ ký), JSON v:1, app = mã app (VD tfa) – chỉ mở app đó;
    - trọn bộ  : "TKS1-…" (tKit Suite – hiển thị "tKit Trọn bộ"), JSON v:2, apps = ["*"] – mở Pro MỌI app tKit, cả app ra sau.
  Mã ngắn: "<TT>-XXXX-XXXX-XXXX-XXXX" / "TKS-…" (kích hoạt online, máy chủ đếm số máy).
  Trọn bộ đếm chỗ THEO MÁY: mã máy chung KitSuiteMachineId (giống nhau ở mọi app) và lưu ở KHO CHUNG
  (Windows %APPDATA%\tinsoftware\tkit.lic · Linux / macOS ~/.config/tinsoftware/tkit.lic; kiểm thử TKIT_SUITE_LIC=<tệp>)
  → kích hoạt ở một app, app tKit khác trên máy tự nhận. Mã lẻ vẫn lưu license.lic riêng của từng app (portable). }
unit tkit_license;

{$mode objfpc}{$H+}

interface

uses
  fpjson;

const
  KIT_SUITE = 'tks';
  KIT_SUITE_PREFIX = 'TKS';
  { app tKit hiện có (tên thật) – chỉ để hiện "Áp dụng cho" của mã trọn bộ; app mới thêm vào cuối }
  KIT_SUITE_APPS = 'tFolderAudit · tNetKit · tVideoAuto · tCleanKit';   {noi18n}

type
  TKitTranslate = function(const S: string): string;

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
function KitSuiteLoad: string;
procedure KitSuiteSave(const Raw: string);
function KitSuiteRemove: Boolean;

{ "tKit Trọn bộ" }
function KitSuiteName: string;
{ "Áp dụng cho: …" – Suite = mã trọn bộ; AppName = app đang chạy (mã lẻ) }
function KitAppliesText(Suite: Boolean; const AppName: string): string;

implementation

uses
  {$IFDEF WINDOWS}Registry,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Classes, SysUtils, base64, jsonparser, tkit_ed25519, tkit_sha256;

const
  { khoá công khai Ed25519 chung tKit (hex). Thêm khoá mới vào cuối khi đổi khoá – mã cũ vẫn hợp lệ. }
  PUB_KEYS: array[0..0] of string = (
    'd75814c9c598559de4ac8a774168132bb63bf55f3bbbe8642f220f740d91d981');
  SUITE_SALT = 'tKit|mid|';   {noi18n}

var
  GSuiteMid: string = '';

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
  Result := (Length(T) = 23) and (Copy(T, 1, 4) = Prefix + '-');
  if Result then
    for i := 5 to Length(T) do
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
begin
  Result := Trim(SysUtils.GetEnvironmentVariable('TKIT_SUITE_LIC'));
  if Result <> '' then
    Exit;
  {$IFDEF WINDOWS}
  Result := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('APPDATA')) + 'tinsoftware' + PathDelim + 'tkit.lic';
  {$ELSE}
  Result := IncludeTrailingPathDelimiter(GetUserDir) + '.config' + PathDelim + 'tinsoftware' + PathDelim + 'tkit.lic';
  {$ENDIF}
end;

function KitSuiteLoad: string;
begin
  if FileExists(KitSuiteFile) then
    Result := Trim(KitReadText(KitSuiteFile))
  else
    Result := '';
end;

procedure KitSuiteSave(const Raw: string);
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

function KitAppliesText(Suite: Boolean; const AppName: string): string;
begin
  if Suite then
    Result := Format(_('Áp dụng cho: %s và các app tKit ra sau'), [KIT_SUITE_APPS])
  else
    Result := Format(_('Áp dụng cho: %s'), [AppName]);
end;

end.
