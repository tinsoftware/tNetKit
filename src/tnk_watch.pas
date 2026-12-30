{ tNetKit – canh gác mạng: dựng cảnh báo sau mỗi lần quét (thiết bị lạ, MAC router đổi / nghi giả mạo ARP, một MAC
  trả lời nhiều IP, cổng thay đổi, thiết bị đã duyệt không còn thấy) và gửi qua Telegram / email / webhook (curl có sẵn
  của hệ điều hành – không thư viện SSL riêng). Mọi cảnh báo ghi thêm vào alerts.log trong thư mục dữ liệu.
  Chỉ gửi tới kênh do người dùng cấu hình; không gửi gì về tinsoftware. Không phụ thuộc LCL. }
unit tnk_watch;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_scan, tnk_model;

type
  TAlertKind = (akNewDevice, akGatewayMac, akArpSpoof, akMacMultiIp, akPortsChanged, akGone, akMonitorDown,
    akMonitorUp, akSecurity, akTest, akDeviceLog, akEndpoint, akExpiry, akDevHealth, akRogue, akConfig, akNetApp,
    akSwitchPort, akNtp, akSpeed, akCve);
  TAlert = record
    Kind: TAlertKind;
    Level: Integer;            // 0 thông tin · 1 chú ý · 2 nghiêm trọng
    Key, Ip, Title, Detail: string;
  end;
  TAlertArray = array of TAlert;

{ khóa thiết bị đã có trong kho TRƯỚC khi ghi nhận lần quét (để biết thiết bị lần đầu thấy) }
function KnownKeysSnapshot: TStringList;
{ dựng cảnh báo cho một lần quét; cập nhật Settings.GatewayMacs (MAC router đã thấy) }
function BuildScanAlerts(const Devs: TDeviceArray; const Diff: TDiffArray; KnownBefore: TStrings;
  S: TSettings): TAlertArray;
procedure AddAlert(var A: TAlertArray; Kind: TAlertKind; Level: Integer; const Key, Ip, Title, Detail: string);
function AlertKindName(K: TAlertKind): string;
function LevelName(L: Integer): string;
{ nội dung chữ để gửi (Telegram / email / nhật ký) }
function AlertsText(const A: TAlertArray; const Context: string): string;
{ gửi qua mọi kênh đã cấu hình + ghi alerts.log; Err gom lỗi từng kênh ('' = ổn). True nếu ít nhất một kênh gửi được
  hoặc không có kênh nào (chỉ ghi nhật ký) }
function SendAlerts(const A: TAlertArray; const Context: string; S: TSettings; out Err: string): Boolean;
{ gửi thử một kênh: 0 Telegram · 1 email · 2 webhook }
function SendTestAlert(Channel: Integer; S: TSettings; out Err: string): Boolean;
function HasAlertChannel(S: TSettings): Boolean;
function AlertLogFile: string;
{ đọc N dòng cuối alerts.log (mới nhất trước) }
function RecentAlertLines(MaxLines: Integer): TStringList;

{ lưu bí mật (mật khẩu SMTP, mã bot): Windows DPAPI theo tài khoản người dùng; hệ khác base64 (đặt quyền thư mục dữ liệu) }
function Protect(const S: string): string;
function Unprotect(const S: string): string;

implementation

uses
  StrUtils, Math, base64, fpjson, TypInfo, tnk_sys, tnk_brand, tnk_i18n, tnk_net, tnk_pro;

{ ---------- lưu bí mật ---------- }

{$IFDEF WINDOWS}
type
  DWORD = LongWord;
  DATA_BLOB = record
    cbData: DWORD;
    pbData: PByte;
  end;
  PDATA_BLOB = ^DATA_BLOB;

function CryptProtectData(pDataIn: PDATA_BLOB; szDataDescr: PWideChar; pOptionalEntropy: PDATA_BLOB;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDATA_BLOB): LongBool; stdcall;
  external 'crypt32.dll';
function CryptUnprotectData(pDataIn: PDATA_BLOB; ppszDataDescr: PPWideChar; pOptionalEntropy: PDATA_BLOB;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDATA_BLOB): LongBool; stdcall;
  external 'crypt32.dll';
// khai báo riêng thay vì dùng unit Windows (unit đó che DeleteFile… của SysUtils)
function LocalFree(hMem: Pointer): Pointer; stdcall; external 'kernel32.dll';
{$ENDIF}

function Protect(const S: string): string;
{$IFDEF WINDOWS}
var
  inb, outb: DATA_BLOB;
  r: string;
{$ENDIF}
begin
  if S = '' then
    Exit('');
  {$IFDEF WINDOWS}
  inb.cbData := Length(S);
  inb.pbData := PByte(PChar(S));
  if CryptProtectData(@inb, nil, nil, nil, nil, 1 {UI_FORBIDDEN}, @outb) then
  begin
    SetLength(r, outb.cbData);
    Move(outb.pbData^, r[1], outb.cbData);
    LocalFree(outb.pbData);
    Exit('dpapi:' + EncodeStringBase64(r));
  end;
  {$ENDIF}
  Result := 'b64:' + EncodeStringBase64(S);
end;

function Unprotect(const S: string): string;
{$IFDEF WINDOWS}
var
  inb, outb: DATA_BLOB;
  raw: string;
{$ENDIF}
begin
  Result := '';
  if Copy(S, 1, 4) = 'b64:' then
    Exit(DecodeStringBase64(Copy(S, 5, MaxInt)));
  {$IFDEF WINDOWS}
  if Copy(S, 1, 6) = 'dpapi:' then
  begin
    raw := DecodeStringBase64(Copy(S, 7, MaxInt));
    inb.cbData := Length(raw);
    inb.pbData := PByte(PChar(raw));
    if CryptUnprotectData(@inb, nil, nil, nil, nil, 1, @outb) then
    begin
      SetLength(Result, outb.cbData);
      Move(outb.pbData^, Result[1], outb.cbData);
      LocalFree(outb.pbData);
    end;
    Exit;
  end;
  {$ENDIF}
  if (Copy(S, 1, 6) <> 'dpapi:') then
    Result := S;   // giá trị cũ / nhập tay chưa mã hóa
end;

{ ---------- dựng cảnh báo ---------- }

{ nối các phần khác rỗng bằng " · " }
function JoinParts(const P: array of string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(P) do
    if Trim(P[i]) <> '' then
      Result := Result + IfThen(Result <> '', ' · ', '') + Trim(P[i]);
end;

function AlertKindName(K: TAlertKind): string;
begin
  case K of
    akNewDevice: Result := _('Thiết bị lạ');
    akGatewayMac: Result := _('MAC router thay đổi');
    akArpSpoof: Result := _('Nghi giả mạo ARP');
    akMacMultiIp: Result := _('Một MAC nhiều IP');
    akPortsChanged: Result := _('Cổng thay đổi');
    akGone: Result := _('Thiết bị không còn thấy');
    akMonitorDown: Result := _('Mất kết nối');
    akMonitorUp: Result := _('Có kết nối lại');
    akSecurity: Result := _('Bảo mật');
    akTest: Result := _('Thử');
    akDeviceLog: Result := _('Nhật ký thiết bị');
    akEndpoint: Result := _('Máy trạm');
    akExpiry: Result := _('Hạn dùng');
    akDevHealth: Result := _('Máy in & UPS');
    akRogue: Result := _('DHCP & AP lạ');
    akConfig: Result := _('Cấu hình thiết bị');
    akNetApp: Result := _('Hoạt động mạng');
    akSwitchPort: Result := _('Sức khoẻ cổng switch');
    akNtp: Result := _('Lệch giờ & NTP');
    akSpeed: Result := _('Tốc độ Internet');
    akCve: Result := _('Lỗ hổng đã công bố');
  else
    Result := '';
  end;
end;

function LevelName(L: Integer): string;
begin
  case L of
    2: Result := _('Nghiêm trọng');
    1: Result := _('Chú ý');
  else
    Result := _('Thông tin');
  end;
end;

procedure AddAlert(var A: TAlertArray; Kind: TAlertKind; Level: Integer; const Key, Ip, Title, Detail: string);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)].Kind := Kind;
  A[High(A)].Level := Level;
  A[High(A)].Key := Key;
  A[High(A)].Ip := Ip;
  A[High(A)].Title := Title;
  A[High(A)].Detail := Detail;
end;

function KnownKeysSnapshot: TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  Store.Lock;
  try
    for i := 0 to Store.KnownCount - 1 do
      if Store.KnownAt(i).Approved then
        Result.Add(Store.KnownAt(i).Key + '|ok')
      else
        Result.Add(Store.KnownAt(i).Key);
  finally
    Store.Unlock;
  end;
end;

function BuildScanAlerts(const Devs: TDeviceArray; const Diff: TDiffArray; KnownBefore: TStrings;
  S: TSettings): TAlertArray;
var
  i, j, gi: Integer;
  d, g: TDevice;
  key, oldMac, det: string;
  macs: TStringList;
  k: TKnown;
begin
  Result := nil;
  if not S.AlertOn then
    Exit;
  // 1. thiết bị lần đầu thấy (chưa có trong kho) – chỉ báo một lần, lần sau đã có trong kho
  if S.AlertNew then
    for i := 0 to High(Devs) do
    begin
      d := Devs[i];
      if not d.Alive or d.IsSelf then
        Continue;
      key := DevKey(d);
      if (KnownBefore.IndexOf(key) < 0) and (KnownBefore.IndexOf(key + '|ok') < 0) then
      begin
        det := JoinParts([IfThen(d.Mac <> '', 'MAC ' + d.Mac, ''), d.Vendor, d.DisplayName, KindName(d.Kind),
          IfThen(Length(d.Ports) > 0, _('cổng') + ' ' + d.PortsText(10), '')]);
        AddAlert(Result, akNewDevice, 1, key, d.IpText, Format(_('Thiết bị lạ: %s'), [d.IpText]), det);
      end;
    end;
  // 2. router: MAC đổi so với lần trước; MAC của router xuất hiện ở IP khác (nghi giả mạo ARP)
  if S.AlertArp then
  begin
    for gi := 0 to High(Devs) do
    begin
      g := Devs[gi];
      if not g.IsGateway or (g.Mac = '') then
        Continue;
      oldMac := S.GatewayMacs.Values[g.IpText];
      if (oldMac <> '') and not SameText(oldMac, g.Mac) then
        AddAlert(Result, akGatewayMac, 2, g.Mac, g.IpText, Format(_('MAC của router %s đã đổi'), [g.IpText]),
          Format(_('Trước: %s · nay: %s (%s). Nếu không vừa thay router / card mạng thì có thể có máy đang giả mạo ARP để nghe lén.'),
          [oldMac, g.Mac, g.Vendor]));
      S.GatewayMacs.Values[g.IpText] := g.Mac;
      for j := 0 to High(Devs) do
        if (j <> gi) and Devs[j].Alive and SameText(Devs[j].Mac, g.Mac) and not Devs[j].IsSelf then
          AddAlert(Result, akArpSpoof, 2, g.Mac, Devs[j].IpText,
            Format(_('Nghi giả mạo ARP: %s dùng MAC của router'), [Devs[j].IpText]),
            Format(_('Địa chỉ %s trả lời bằng MAC %s – trùng MAC router %s. Kiểm tra máy này ngay (có thể đang chặn bắt dữ liệu).'),
            [Devs[j].IpText, g.Mac, g.IpText]));
    end;
    // một MAC (không phải router) trả lời nhiều IP – có thể máy nhiều IP, máy ảo, hoặc xung đột
    macs := TStringList.Create;
    try
      macs.Sorted := True;
      for i := 0 to High(Devs) do
        if Devs[i].Alive and (Devs[i].Mac <> '') and not Devs[i].IsGateway then
          macs.Add(Devs[i].Mac + '=' + Devs[i].IpText);
      for i := 1 to macs.Count - 1 do
        if SameText(macs.Names[i], macs.Names[i - 1]) and ((i = 1) or not SameText(macs.Names[i - 1], macs.Names[i - 2])) then
        begin
          det := '';
          for j := i - 1 to macs.Count - 1 do
            if SameText(macs.Names[j], macs.Names[i]) then
              det := det + IfThen(det <> '', ', ', '') + macs.ValueFromIndex[j];
          // máy đã duyệt có nhiều IP là bình thường → chỉ báo khi chưa duyệt
          k := Store.FindKnown(macs.Names[i]);
          if (k = nil) or not k.Approved then
            AddAlert(Result, akMacMultiIp, 0, macs.Names[i], macs.ValueFromIndex[i],
              Format(_('MAC %s trả lời nhiều IP'), [macs.Names[i]]),
              Format(_('Các IP: %s. Có thể là máy có nhiều địa chỉ / máy ảo; nếu không thì kiểm tra xung đột hoặc giả mạo ARP.'), [det]));
        end;
    finally
      macs.Free;
    end;
  end;
  // 3. so với lần quét trước: cổng đổi, thiết bị đã duyệt không còn thấy
  for i := 0 to High(Diff) do
    case Diff[i].Kind of
      dfPortsChanged:
        if S.AlertPorts then
          AddAlert(Result, akPortsChanged, 1, Diff[i].Key, Diff[i].Ip,
            Format(_('Cổng thay đổi trên %s'), [Diff[i].Ip]), Diff[i].Detail);
      dfGone:
        if S.AlertGone and (KnownBefore.IndexOf(Diff[i].Key + '|ok') >= 0) then
          AddAlert(Result, akGone, 1, Diff[i].Key, Diff[i].Ip,
            Format(_('Thiết bị đã duyệt không còn thấy: %s'), [IfThen(Diff[i].Name <> '', Diff[i].Name, Diff[i].Ip)]),
            Diff[i].Detail);
    end;
end;

function AlertsText(const A: TAlertArray; const Context: string): string;
var
  i: Integer;
begin
  Result := AppName + ' – ' + Format(_('%d cảnh báo'), [Length(A)]) + IfThen(Context <> '', ' · ' + Context, '') +
    LineEnding + FormatDateTime('dd"/"mm"/"yyyy hh:nn', Now) + LineEnding;
  for i := 0 to High(A) do
    Result := Result + LineEnding + '[' + LevelName(A[i].Level) + '] ' + A[i].Title + LineEnding +
      IfThen(A[i].Detail <> '', '  ' + A[i].Detail + LineEnding, '');
end;

{ ---------- gửi ---------- }

function AlertLogFile: string;
begin
  Result := DataDir + 'alerts.log';
end;

procedure LogAlerts(const A: TAlertArray; const Context: string);
var
  f: TextFile;
  i: Integer;
begin
  try
    AssignFile(f, AlertLogFile);
    if FileExists(AlertLogFile) then
      Append(f)
    else
      Rewrite(f);
    try
      for i := 0 to High(A) do
        WriteLn(f, NowStamp + #9 + LevelName(A[i].Level) + #9 + AlertKindName(A[i].Kind) + #9 + A[i].Ip + #9 +
          A[i].Title + #9 + A[i].Detail + IfThen(Context <> '', #9 + Context, ''));
    finally
      CloseFile(f);
    end;
  except
    // thư mục chỉ đọc – bỏ qua
  end;
end;

function RecentAlertLines(MaxLines: Integer): TStringList;
var
  sl: TStringList;
  i: Integer;
begin
  Result := TStringList.Create;
  if not FileExists(AlertLogFile) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(AlertLogFile);
    except
      Exit;
    end;
    for i := sl.Count - 1 downto Max(0, sl.Count - MaxLines) do
      Result.Add(sl[i]);
  finally
    sl.Free;
  end;
end;

function HasAlertChannel(S: TSettings): Boolean;
begin
  Result := ((S.TgToken <> '') and (S.TgChat <> '')) or ((S.SmtpHost <> '') and (S.SmtpTo <> '')) or (S.Webhook <> '');
end;

function TempFile(const Ext: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tnk-' + IntToHex(Random($7FFFFFFF), 8) + Ext;
end;

procedure WriteRaw(const FN, Content: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(FN, fmCreate);
  try
    if Content <> '' then
      fs.WriteBuffer(Content[1], Length(Content));
  finally
    fs.Free;
  end;
end;

{ chạy curl với tệp cấu hình riêng (mật khẩu / mã không lộ ra danh sách tiến trình) }
function RunCurlCfg(const Cfg: string; out Output: string): Integer;
var
  fn, curl: string;
begin
  Output := '';
  curl := CurlExe;
  if curl = '' then
  begin
    Output := _('Không tìm thấy curl (Windows 10 trở lên, macOS, Linux đều có sẵn).');
    Exit(-1);
  end;
  fn := TempFile('.cfg');
  WriteRaw(fn, Cfg);
  try
    Result := RunCapture(curl, ['-K', fn], Output, 30000);
  finally
    DeleteFile(fn);
  end;
end;

{ chuỗi an toàn trong tệp cấu hình curl: "…" với \ và " được thoát }
function CfgStr(const S: string): string;
begin
  Result := '"' + StringReplace(StringReplace(StringReplace(StringReplace(S, '\', '\\', [rfReplaceAll]), '"', '\"',
    [rfReplaceAll]), #13, '', [rfReplaceAll]), #10, '\n', [rfReplaceAll]) + '"';
end;

function SendTelegram(const Msg: string; S: TSettings; out Err: string): Boolean;
var
  outp, txt, tok: string;
  rc: Integer;
begin
  Err := '';
  tok := Unprotect(S.TgToken);
  txt := Msg;
  if Length(txt) > 3900 then
    txt := Copy(txt, 1, 3900) + LineEnding + '…';
  rc := RunCurlCfg('silent' + LineEnding + 'show-error' + LineEnding + 'max-time = 20' + LineEnding +
    'url = ' + CfgStr('https://api.telegram.org/bot' + tok + '/sendMessage') + LineEnding +  {noi18n}
    'data-urlencode = ' + CfgStr('chat_id=' + S.TgChat) + LineEnding +
    'data-urlencode = ' + CfgStr('text=' + txt) + LineEnding, outp);
  Result := (rc = 0) and (Pos('"ok":true', outp) > 0);
  if not Result then
    Err := 'Telegram: ' + IfThen(Pos('"description"', outp) > 0, Copy(outp, Pos('"description"', outp), 200),
      Copy(Trim(outp), 1, 200));
end;

function SendEmail(const Subject, Body: string; S: TSettings; out Err: string): Boolean;
var
  outp, msg, fn, url, rcpts, r: string;
  sl: TStringList;
  i, rc: Integer;
begin
  Err := '';
  if S.SmtpSec = 2 then
    url := 'smtps://'  {noi18n}
  else
    url := 'smtp://';  {noi18n}
  url := url + S.SmtpHost + ':' + IntToStr(S.SmtpPort);
  sl := TStringList.Create;
  try
    sl.Delimiter := ',';
    sl.StrictDelimiter := True;
    sl.DelimitedText := StringReplace(S.SmtpTo, ';', ',', [rfReplaceAll]);
    rcpts := '';
    for i := 0 to sl.Count - 1 do
      if Trim(sl[i]) <> '' then
        rcpts := rcpts + 'mail-rcpt = ' + CfgStr(Trim(sl[i])) + LineEnding;
  finally
    sl.Free;
  end;
  msg := 'From: ' + IfThen(S.SmtpFrom <> '', S.SmtpFrom, S.SmtpUser) + #13#10 + 'To: ' + S.SmtpTo + #13#10 +
    'Subject: =?UTF-8?B?' + EncodeStringBase64(Subject) + '?=' + #13#10 +
    'MIME-Version: 1.0' + #13#10 + 'Content-Type: text/plain; charset=UTF-8' + #13#10 +
    'Content-Transfer-Encoding: 8bit' + #13#10 + 'Date: ' + FormatDateTime('ddd, dd mmm yyyy hh:nn:ss', Now) + #13#10 +
    #13#10 + StringReplace(Body, LineEnding, #13#10, [rfReplaceAll]) + #13#10;
  fn := TempFile('.eml');
  WriteRaw(fn, msg);
  try
    r := 'silent' + LineEnding + 'show-error' + LineEnding + 'max-time = 40' + LineEnding + 'url = ' + CfgStr(url) +
      LineEnding + 'mail-from = ' + CfgStr(IfThen(S.SmtpFrom <> '', S.SmtpFrom, S.SmtpUser)) + LineEnding + rcpts +
      'upload-file = ' + CfgStr(fn) + LineEnding;
    if S.SmtpSec = 1 then
      r := r + 'ssl-reqd' + LineEnding;
    if S.SmtpUser <> '' then
      r := r + 'user = ' + CfgStr(S.SmtpUser + ':' + Unprotect(S.SmtpPass)) + LineEnding;
    rc := RunCurlCfg(r, outp);
  finally
    DeleteFile(fn);
  end;
  Result := rc = 0;
  if not Result then
    Err := 'Email: ' + Copy(Trim(outp), 1, 200) + IfThen(Trim(outp) = '', 'curl ' + IntToStr(rc), '');
end;

function SendWebhook(const A: TAlertArray; const Context, Msg: string; S: TSettings; out Err: string): Boolean;
var
  o, e: TJSONObject;
  arr: TJSONArray;
  i, rc: Integer;
  fn, outp: string;
begin
  Err := '';
  o := TJSONObject.Create;
  try
    o.Add('app', AppName);
    o.Add('version', AppVersion);
    o.Add('time', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));
    o.Add('context', Context);
    o.Add('text', Msg);   // Slack / Teams / Discord đọc "text" / "content"
    o.Add('content', Copy(Msg, 1, 1900));
    arr := TJSONArray.Create;
    for i := 0 to High(A) do
    begin
      e := TJSONObject.Create;
      e.Add('kind', GetEnumName(TypeInfo(TAlertKind), Ord(A[i].Kind)));
      e.Add('level', A[i].Level);
      e.Add('ip', A[i].Ip);
      e.Add('key', A[i].Key);
      e.Add('title', A[i].Title);
      e.Add('detail', A[i].Detail);
      arr.Add(e);
    end;
    o.Add('alerts', arr);
    fn := TempFile('.json');
    WriteRaw(fn, o.AsJSON);
  finally
    o.Free;
  end;
  try
    rc := RunCurlCfg('silent' + LineEnding + 'show-error' + LineEnding + 'fail' + LineEnding + 'max-time = 20' +
      LineEnding + 'url = ' + CfgStr(S.Webhook) + LineEnding + 'header = "Content-Type: application/json"' + LineEnding +
      'data-binary = ' + CfgStr('@' + fn) + LineEnding, outp);
  finally
    DeleteFile(fn);
  end;
  Result := rc = 0;
  if not Result then
    Err := 'Webhook: ' + Copy(Trim(outp), 1, 200);
end;

function SendAlerts(const A: TAlertArray; const Context: string; S: TSettings; out Err: string): Boolean;
var
  msg, e: string;
  sent, tried: Integer;
begin
  Err := '';
  Result := True;
  if Length(A) = 0 then
    Exit;
  LogAlerts(A, Context);
  { bản miễn phí: cảnh báo vẫn ghi alerts.log và hiện trong app, chỉ không gửi ra ngoài }
  if HasAlertChannel(S) and not ProAllowed(pfAlerts) then
  begin
    Err := ProLockedMsg(pfAlerts);
    Exit(False);
  end;
  msg := AlertsText(A, Context);
  sent := 0;
  tried := 0;
  if (S.TgToken <> '') and (S.TgChat <> '') then
  begin
    Inc(tried);
    if SendTelegram(msg, S, e) then
      Inc(sent)
    else
      Err := Err + e + LineEnding;
  end;
  if (S.SmtpHost <> '') and (S.SmtpTo <> '') then
  begin
    Inc(tried);
    if SendEmail(AppName + ': ' + Format(_('%d cảnh báo'), [Length(A)]) + IfThen(Context <> '', ' – ' + Context, ''),
      msg, S, e) then
      Inc(sent)
    else
      Err := Err + e + LineEnding;
  end;
  if S.Webhook <> '' then
  begin
    Inc(tried);
    if SendWebhook(A, Context, msg, S, e) then
      Inc(sent)
    else
      Err := Err + e + LineEnding;
  end;
  Err := Trim(Err);
  Result := (tried = 0) or (sent > 0);
end;

function SendTestAlert(Channel: Integer; S: TSettings; out Err: string): Boolean;
var
  a: TAlertArray;
  msg: string;
begin
  a := nil;
  if not ProAllowed(pfAlerts) then
  begin
    Err := ProLockedMsg(pfAlerts);
    Exit(False);
  end;
  AddAlert(a, akTest, 0, '', '', _('Tin thử từ tNetKit'), _('Kênh cảnh báo hoạt động bình thường.'));
  msg := AlertsText(a, _('gửi thử'));
  case Channel of
    0: Result := SendTelegram(msg, S, Err);
    1: Result := SendEmail(AppName + ': ' + _('Tin thử từ tNetKit'), msg, S, Err);
  else
    Result := SendWebhook(a, _('gửi thử'), msg, S, Err);
  end;
end;

end.
