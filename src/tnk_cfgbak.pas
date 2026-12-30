{ tNetKit – Sao lưu cấu hình thiết bị (router, switch, tường lửa, điểm phát Wi-Fi).
  Thiết bị TỰ GỬI cấu hình về máy này – tNetKit không đăng nhập vào thiết bị, không lưu mật khẩu thiết bị:
    • TFTP (RFC 1350, tuỳ chọn RFC 2347 / 2348 / 2349) – chỉ nhận ghi (WRQ), từ chối đọc (RRQ): không bao giờ phát tệp ra ngoài;
    • HTTP PUT / POST /cfg/<tên> kèm mã X-Tnk-Token (curl, script, RouterOS fetch…);
    • nhập tệp tay (bản sao lưu tải từ giao diện web của thiết bị).
  Mỗi thiết bị (theo IP) một thư mục configs/<ip>/, mỗi lần nội dung đổi một phiên bản <yyyymmdd-hhnnss>.cfg; dòng tự đổi theo giờ
  (Cisco "! Last configuration change", RouterOS "# … by RouterOS", Junos "## Last commit"…) không tính là thay đổi.
  Hiển thị / dòng lệnh / MCP luôn che mật khẩu, community, khoá (MaskSecrets) – tệp gốc chỉ nằm trong thư mục dữ liệu của app.
  Miễn phí FREE_CFGDEVS thiết bị; Pro (pfConfigBackup): không giới hạn. Không LCL. }
unit tnk_cfgbak;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, syncobjs, fpjson, jsonparser, tnk_net, tnk_sock, tnk_watch;

const
  CFG_TFTP_PORT = 69;
  CFG_HTTP_PORT = 8772;
  CFG_MAX_BYTES = 8 * 1024 * 1024;

type
  TCfgCfg = record
    On: Boolean;           // bật máy nhận khi mở app
    TftpPort: Integer;     // 0 = tắt TFTP
    HttpPort: Integer;     // 0 = tắt HTTP
    Token: string;         // mã cho HTTP (X-Tnk-Token)
  end;

  TCfgVer = record
    FileName: string;      // đường dẫn đầy đủ ('' với bản mẫu)
    When: TDateTime;
    Size: Int64;
    Via: string;           // tftp / http / file
    Data: string;          // nội dung (đọc khi cần – LoadVer)
    DiffKnown: Boolean;    // Added / Removed đã có (meta.json "diffs")
    Added, Removed: Integer; // số dòng thêm / bỏ so với bản trước
  end;
  TCfgVers = array of TCfgVer;

  TCfgDev = record
    Key: string;           // tên thư mục (IP hoặc tên khi nhập tay)
    Ip: string;
    Name: string;          // tên tệp thiết bị gửi (hostname) hoặc người dùng đặt
    LastSeen: TDateTime;   // lần nhận gần nhất (kể cả không đổi)
    LastChange: TDateTime;
    Vers: TCfgVers;        // mới nhất trước
  end;
  TCfgDevs = array of TCfgDev;

  TCfgStore = (csNew, csChanged, csSame, csRefused);

  TCfgEvent = record
    When: TDateTime;
    Ip, Name, Via: string;
    Res: TCfgStore;
    Bytes: Integer;
    Added, Removed: Integer;
    Note: string;
  end;
  TCfgEvents = array of TCfgEvent;

  { máy nhận – luồng nền; giao diện đọc Events / Version, lấy cảnh báo bằng TakeAlerts }
  TCfgServer = class(TThread)
  private
    FUdp, FTcp: TSock;
    FCfg: TCfgCfg;
    FErr: string;
    FLock: TCriticalSection;
    FEvents: TCfgEvents;
    FAlerts: TAlertArray;
    FVersion: Integer;
    FActive: Integer;      // số luồng HTTP / TFTP đang chạy (FLock)
    FTftpPeers: TStringList;  // phiên TFTP đang nhận "ip:cổng" (FLock) – WRQ gửi lại không mở phiên thứ hai
    procedure AddEvent(const E: TCfgEvent);
    procedure Tftp(const Pkt: RawByteString; Peer: TIPv4; PeerPort: Word);
    procedure Http(C: TSock; Peer: TIPv4);
    procedure ConnDone;
    procedure TftpSession(const Pkt: RawByteString; Peer: TIPv4; PeerPort: Word);
    procedure Receive(Peer: TIPv4; const AName, Via: string; const Data: RawByteString; out Msg: string; out Ok: Boolean);
  protected
    procedure Execute; override;
  public
    constructor Create(const ACfg: TCfgCfg);
    destructor Destroy; override;
    function Events: TCfgEvents;
    function TakeAlerts: TAlertArray;
    property Err: string read FErr;
    property Version: Integer read FVersion;
    property Cfg: TCfgCfg read FCfg;
  end;

function CfgDir: string;
function LoadCfgCfg: TCfgCfg;
procedure SaveCfgCfg(const C: TCfgCfg);
{ danh sách thiết bị đã có bản sao lưu (mới nhận trước); Data chưa đọc }
function LoadCfgDevs: TCfgDevs;
procedure LoadVer(var V: TCfgVer);
{ điền +/− cho bản v so với bản v+1 nếu meta chưa có (tính một lần rồi ghi lại meta.json) }
procedure EnsureVerDiff(var D: TCfgDev; V: Integer);
function FindCfgDev(const Devs: TCfgDevs; const KeyOrName: string): Integer;
{ lưu một bản: so với bản mới nhất (bỏ dòng tự đổi) – trùng thì chỉ cập nhật LastSeen }
function StoreConfig(const Ip, AName, Via: string; const Data: RawByteString; out Added, Removed: Integer;
  out Msg: string): TCfgStore;
procedure DeleteCfgDev(const Key: string);
procedure RenameCfgDev(const Key, NewName: string);

{ so sánh 2 bản (cũ → mới), dạng "- " / "+ " với 2 dòng ngữ cảnh; Mask = che mật khẩu }
function CfgDiff(const OldText, NewText: string; Mask: Boolean; out Added, Removed: Integer): string;
function MaskSecrets(const Text: string): string;
function IsVolatileLine(const L: string): Boolean;
function CfgStoreName(R: TCfgStore): string;
{ cách cấu hình thiết bị tự gửi (Cisco, MikroTik, FortiGate, HPE / Aruba, Linux / curl) }
function CfgHowTo(const ServerIp: string; const C: TCfgCfg): string;
function CfgListText(const Devs: TCfgDevs): string;
function CfgJson(const Devs: TCfgDevs; WithDiff: Boolean): string;
{ gửi thử TFTP (WRQ, octet, blksize 1428) – dòng lệnh --send-cfg, e2e }
function TftpPut(Ip: TIPv4; Port: Word; const RemoteName: string; const Data: RawByteString; out Err: string): Boolean;
function DemoCfgDevs: TCfgDevs;

implementation

uses
  DateUtils, tnk_i18n, tnk_sys, tnk_model, tnk_pro, tnk_inv;

const
  TFTP_RRQ = 1;
  TFTP_WRQ = 2;
  TFTP_DATA = 3;
  TFTP_ACK = 4;
  TFTP_ERROR = 5;
  TFTP_OACK = 6;
  TFTP_MAXBLK = 1468;

function CfgDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'configs';  {noi18n}
end;

function CfgFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'cfgbak.json';  {noi18n}
end;

function IsoStr(D: TDateTime): string;
begin
  if D <= 0 then
    Result := ''
  else
    Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D);  {noi18n}
end;

function IsoDt(const S: string): TDateTime;
begin
  Result := 0;
  if S <> '' then
    TryISO8601ToDate(S, Result, False);
end;

function LoadCfgCfg: TCfgCfg;
var
  d: TJSONData;
  o: TJSONObject;
begin
  Result.On := False;
  Result.TftpPort := CFG_TFTP_PORT;
  Result.HttpPort := CFG_HTTP_PORT;
  Result.Token := '';
  d := nil;
  try
    try
      d := GetJSON(ReadText(CfgFile));
    except
      d := nil;
    end;
    if (d <> nil) and (d.JSONType = jtObject) then
    begin
      o := TJSONObject(d);
      Result.On := o.Get('on', False);  {noi18n}
      Result.TftpPort := EnsureRange(o.Get('tftpPort', CFG_TFTP_PORT), 0, 65535);  {noi18n}
      Result.HttpPort := EnsureRange(o.Get('httpPort', CFG_HTTP_PORT), 0, 65535);  {noi18n}
      Result.Token := o.Get('token', '');  {noi18n}
    end;
  finally
    d.Free;
  end;
  if Result.Token = '' then
  begin
    Result.Token := NewInvToken;
    SaveCfgCfg(Result);
  end;
end;

procedure SaveCfgCfg(const C: TCfgCfg);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('on', C.On);  {noi18n}
    o.Add('tftpPort', C.TftpPort);  {noi18n}
    o.Add('httpPort', C.HttpPort);  {noi18n}
    o.Add('token', C.Token);  {noi18n}
    WriteText(CfgFile, o.FormatJSON);
  finally
    o.Free;
  end;
end;

{ ---------------------------------------------------------------- lưu trữ }

function SafeKey(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    if S[i] in ['A'..'Z', 'a'..'z', '0'..'9', '.', '-', '_'] then
      Result := Result + S[i]
    else
      Result := Result + '_';
  Result := Copy(Result, 1, 64);
  if (Result = '') or (Result[1] = '.') then
    Result := 'x' + Result;  {noi18n}
end;

{ tên thiết bị từ tên tệp gửi lên: bỏ thư mục, đuôi, số thứ tự archive "-12" }
function NameFromFile(const F: string): string;
var
  p: Integer;
begin
  Result := F;
  p := LastDelimiter('/\', Result);
  if p > 0 then
    Delete(Result, 1, p);
  Result := ChangeFileExt(Result, '');
  p := RPos('-', Result);
  if (p > 1) and (p < Length(Result)) and (StrToIntDef(Copy(Result, p + 1, 9), -1) >= 0) then
    Result := Copy(Result, 1, p - 1);
  if SameText(RightStr(Result, 6), '-confg') then  {noi18n}
    Result := Copy(Result, 1, Length(Result) - 6);
  Result := Copy(Trim(Result), 1, 64);
end;

function ReadMeta(const Dir: string; var D: TCfgDev; Diffs: TStringList): Boolean;
var
  dj: TJSONData;
  df: TJSONObject;
  i: Integer;
begin
  Result := False;
  dj := nil;
  try
    try
      dj := GetJSON(ReadText(IncludeTrailingPathDelimiter(Dir) + 'meta.json'));  {noi18n}
    except
      dj := nil;
    end;
    if (dj <> nil) and (dj.JSONType = jtObject) then
    begin
      D.Ip := TJSONObject(dj).Get('ip', '');  {noi18n}
      D.Name := TJSONObject(dj).Get('name', '');  {noi18n}
      D.LastSeen := IsoDt(TJSONObject(dj).Get('lastSeen', ''));  {noi18n}
      df := TJSONObject(dj).Get('diffs', TJSONObject(nil));  {noi18n}
      if (Diffs <> nil) and (df <> nil) then
        for i := 0 to df.Count - 1 do
          if (df.Items[i].JSONType = jtArray) and (TJSONArray(df.Items[i]).Count >= 2) then
            Diffs.Values[df.Names[i]] := IntToStr(TJSONArray(df.Items[i]).Integers[0]) + ',' +
              IntToStr(TJSONArray(df.Items[i]).Integers[1]);
      Result := True;
    end;
  finally
    dj.Free;
  end;
end;

procedure WriteMeta(const D: TCfgDev);
var
  o, df: TJSONObject;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('ip', D.Ip);  {noi18n}
    o.Add('name', D.Name);  {noi18n}
    o.Add('lastSeen', IsoStr(D.LastSeen));  {noi18n}
    { +/− mỗi bản so với bản trước – trang Sao lưu cấu hình đọc thẳng, không phải so lại }
    df := TJSONObject.Create;
    for i := 0 to High(D.Vers) do
      if D.Vers[i].DiffKnown and (D.Vers[i].FileName <> '') then
        df.Add(ExtractFileName(D.Vers[i].FileName), TJSONArray.Create([D.Vers[i].Added, D.Vers[i].Removed]));
    o.Add('diffs', df);  {noi18n}
    WriteText(IncludeTrailingPathDelimiter(CfgDir) + D.Key + PathDelim + 'meta.json', o.FormatJSON);  {noi18n}
  finally
    o.Free;
  end;
end;

function VerTime(const FN: string): TDateTime;
var
  b: string;
  y, mo, dd, h, mi, se: Integer;
begin
  Result := 0;
  b := ChangeFileExt(ExtractFileName(FN), '');
  // yyyymmdd-hhnnss[-via]
  if (Length(b) < 15) or (b[9] <> '-') then
    Exit;
  y := StrToIntDef(Copy(b, 1, 4), 0);
  mo := StrToIntDef(Copy(b, 5, 2), 0);
  dd := StrToIntDef(Copy(b, 7, 2), 0);
  h := StrToIntDef(Copy(b, 10, 2), 0);
  mi := StrToIntDef(Copy(b, 12, 2), 0);
  se := StrToIntDef(Copy(b, 14, 2), 0);
  if not TryEncodeDate(y, mo, dd, Result) then
    Exit(0);
  Result := Result + EncodeTime(Min(h, 23), Min(mi, 59), Min(se, 59), 0);
end;

function LoadDev(const Key: string): TCfgDev;
var
  dir: string;
  sr: TSearchRec;
  L, df: TStringList;
  i: Integer;
  b, dv: string;
begin
  Result := Default(TCfgDev);
  Result.Key := Key;
  dir := IncludeTrailingPathDelimiter(CfgDir) + Key;
  df := TStringList.Create;
  L := TStringList.Create;
  try
    ReadMeta(dir, Result, df);
    if FindFirst(IncludeTrailingPathDelimiter(dir) + '*.cfg', faAnyFile, sr) = 0 then  {noi18n}
    begin
      repeat
        L.Add(sr.Name + '|' + IntToStr(sr.Size));
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    L.Sort;
    SetLength(Result.Vers, L.Count);
    for i := 0 to L.Count - 1 do
      with Result.Vers[L.Count - 1 - i] do
      begin
        b := Copy(L[i], 1, Pos('|', L[i]) - 1);
        FileName := IncludeTrailingPathDelimiter(dir) + b;
        When := VerTime(b);
        Size := StrToInt64Def(Copy(L[i], Pos('|', L[i]) + 1, 20), 0);
        b := ChangeFileExt(b, '');
        // yyyymmdd-hhnnsszzz-via (bản cũ: yyyymmdd-hhnnss-via)
        if (Length(b) > 19) and (b[19] = '-') then
          Via := Copy(b, 20, 10)
        else
          Via := IfThen(Length(b) > 16, Copy(b, 17, 10), '');
        Via := StringReplace(Via, '_', '', [rfReplaceAll]);
        Data := '';
        dv := df.Values[ExtractFileName(FileName)];
        DiffKnown := Pos(',', dv) > 0;
        if DiffKnown then
        begin
          Added := StrToIntDef(Copy(dv, 1, Pos(',', dv) - 1), 0);
          Removed := StrToIntDef(Copy(dv, Pos(',', dv) + 1, 20), 0);
        end;
      end;
  finally
    L.Free;
    df.Free;
  end;
  if Length(Result.Vers) > 0 then
  begin
    Result.LastChange := Result.Vers[0].When;
    if Result.LastSeen < Result.LastChange then
      Result.LastSeen := Result.LastChange;
  end;
  if Result.Ip = '' then
    Result.Ip := Key;
end;

function LoadCfgDevs: TCfgDevs;
var
  sr: TSearchRec;
  i, j: Integer;
  t: TCfgDev;
begin
  Result := nil;
  if FindFirst(IncludeTrailingPathDelimiter(CfgDir) + '*', faDirectory, sr) = 0 then
  begin
    repeat
      if (sr.Attr and faDirectory <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := LoadDev(sr.Name);
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  for i := 1 to High(Result) do
  begin
    t := Result[i];
    j := i - 1;
    while (j >= 0) and (Result[j].LastSeen < t.LastSeen) do
    begin
      Result[j + 1] := Result[j];
      Dec(j);
    end;
    Result[j + 1] := t;
  end;
end;

procedure LoadVer(var V: TCfgVer);
begin
  if (V.Data = '') and (V.FileName <> '') then
    V.Data := ReadText(V.FileName);
end;

var
  StoreCs: TCriticalSection;   // StoreConfig / ghi meta.json (máy nhận nhiều luồng + giao diện nhập tệp)

procedure EnsureVerDiff(var D: TCfgDev; V: Integer);
var
  a, b: string;
  fresh: TCfgDev;
  i: Integer;
begin
  if (V < 0) or (V >= High(D.Vers)) or D.Vers[V].DiffKnown then
    Exit;
  { đọc tạm – không giữ nội dung trong D (bản mẫu đã có sẵn Data) }
  a := D.Vers[V + 1].Data;
  if (a = '') and (D.Vers[V + 1].FileName <> '') then
    a := ReadText(D.Vers[V + 1].FileName);
  b := D.Vers[V].Data;
  if (b = '') and (D.Vers[V].FileName <> '') then
    b := ReadText(D.Vers[V].FileName);
  CfgDiff(a, b, False, D.Vers[V].Added, D.Vers[V].Removed);
  D.Vers[V].DiffKnown := True;
  if (D.Vers[V].FileName = '') or (D.Key = '') then
    Exit;
  { ghi lại meta (đọc mới để không đè thay đổi của máy nhận) }
  StoreCs.Enter;
  try
    fresh := LoadDev(D.Key);
    for i := 0 to High(fresh.Vers) do
      if fresh.Vers[i].FileName = D.Vers[V].FileName then
      begin
        fresh.Vers[i].DiffKnown := True;
        fresh.Vers[i].Added := D.Vers[V].Added;
        fresh.Vers[i].Removed := D.Vers[V].Removed;
        if DirectoryExists(IncludeTrailingPathDelimiter(CfgDir) + D.Key) then
          WriteMeta(fresh);
        Break;
      end;
  finally
    StoreCs.Leave;
  end;
end;

function FindCfgDev(const Devs: TCfgDevs; const KeyOrName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Devs) do
    if SameText(Devs[i].Key, KeyOrName) or SameText(Devs[i].Ip, KeyOrName) or
      ((Devs[i].Name <> '') and SameText(Devs[i].Name, KeyOrName)) then
      Exit(i);
  Result := -1;
end;

function Normalize(const Text: string): string;
var
  L: TStringList;
  i: Integer;
  r: string;
begin
  L := TStringList.Create;
  try
    L.Text := Text;
    r := '';
    for i := 0 to L.Count - 1 do
      if not IsVolatileLine(L[i]) then
        r := r + TrimRight(L[i]) + #10;
    Result := Trim(r);
  finally
    L.Free;
  end;
end;

function DevCount: Integer;
var
  sr: TSearchRec;
begin
  Result := 0;
  if FindFirst(IncludeTrailingPathDelimiter(CfgDir) + '*', faDirectory, sr) = 0 then
  begin
    repeat
      if (sr.Attr and faDirectory <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
        Inc(Result);
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
end;

function StoreConfigLocked(const Ip, AName, Via: string; const Data: RawByteString; out Added, Removed: Integer;
  out Msg: string): TCfgStore;
var
  key, fn, nm: string;
  d: TCfgDev;
  prev: TCfgVer;
  isNew: Boolean;
  i: Integer;
begin
  Added := 0;
  Removed := 0;
  Msg := '';
  if Trim(Data) = '' then
  begin
    Msg := _('Tệp rỗng – bỏ qua.');
    Exit(csRefused);
  end;
  if Length(Data) > CFG_MAX_BYTES then
  begin
    Msg := Format(_('Tệp quá lớn (tối đa %d MB).'), [CFG_MAX_BYTES div (1024 * 1024)]);
    Exit(csRefused);
  end;
  key := SafeKey(IfThen(Ip <> '', Ip, AName));
  isNew := not DirectoryExists(IncludeTrailingPathDelimiter(CfgDir) + key);
  if isNew and (DevCount >= FREE_CFGDEVS) and not ProAllowed(pfConfigBackup) then
  begin
    Msg := ProLockedMsg(pfConfigBackup);
    Exit(csRefused);
  end;
  d := LoadDev(key);
  nm := NameFromFile(AName);
  if nm <> '' then
    d.Name := nm;
  if Ip <> '' then
    d.Ip := Ip;
  d.LastSeen := Now;
  Result := csNew;
  if Length(d.Vers) > 0 then
  begin
    prev := d.Vers[0];
    LoadVer(prev);
    if Normalize(prev.Data) = Normalize(Data) then
    begin
      WriteMeta(d);
      Msg := _('Không đổi so với bản trước.');
      Exit(csSame);
    end;
    CfgDiff(prev.Data, Data, False, Added, Removed);
    Result := csChanged;
  end;
  fn := IncludeTrailingPathDelimiter(CfgDir) + key + PathDelim + FormatDateTime('yyyymmdd"-"hhnnsszzz', Now) + '-' + Via + '.cfg';  {noi18n}
  while FileExists(fn) do
    fn := ChangeFileExt(fn, '') + '_.cfg';  {noi18n}
  WriteText(fn, Data);
  { thêm bản mới (kèm +/−) vào đầu danh sách để meta.json ghi luôn số dòng đổi }
  SetLength(d.Vers, Length(d.Vers) + 1);
  for i := High(d.Vers) downto 1 do
    d.Vers[i] := d.Vers[i - 1];
  d.Vers[0] := Default(TCfgVer);
  d.Vers[0].FileName := fn;
  d.Vers[0].DiffKnown := Result = csChanged;
  d.Vers[0].Added := Added;
  d.Vers[0].Removed := Removed;
  WriteMeta(d);
  if Result = csChanged then
    Msg := Format(_('Cấu hình đã đổi: +%d / −%d dòng.'), [Added, Removed])
  else
    Msg := _('Bản sao lưu đầu tiên.');
end;

function StoreConfig(const Ip, AName, Via: string; const Data: RawByteString; out Added, Removed: Integer;
  out Msg: string): TCfgStore;
begin
  StoreCs.Enter;
  try
    Result := StoreConfigLocked(Ip, AName, Via, Data, Added, Removed, Msg);
  finally
    StoreCs.Leave;
  end;
end;

procedure DeleteCfgDev(const Key: string);
var
  dir: string;
  sr: TSearchRec;
begin
  dir := IncludeTrailingPathDelimiter(CfgDir) + SafeKey(Key);
  if not DirectoryExists(dir) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(dir) + '*', faAnyFile, sr) = 0 then
  begin
    repeat
      if sr.Attr and faDirectory = 0 then
        DeleteFile(IncludeTrailingPathDelimiter(dir) + sr.Name);
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  RemoveDir(dir);
  AuditLog('cfg-backup', 'delete ' + Key);  {noi18n}
end;

procedure RenameCfgDev(const Key, NewName: string);
var
  d: TCfgDev;
begin
  StoreCs.Enter;
  try
    d := LoadDev(SafeKey(Key));
    d.Name := Copy(Trim(NewName), 1, 64);
    WriteMeta(d);
  finally
    StoreCs.Leave;
  end;
end;

{ ---------------------------------------------------------------- so sánh & che }

function IsVolatileLine(const L: string): Boolean;
var
  t: string;
begin
  t := LowerCase(Trim(L));
  Result := StartsStr('! last configuration change', t) or StartsStr('! nvram config last updated', t) or  {noi18n}
    StartsStr('! no configuration change since last restart', t) or StartsStr('ntp clock-period', t) or  {noi18n}
    StartsStr('building configuration', t) or StartsStr('current configuration :', t) or  {noi18n}
    (StartsStr('# ', t) and (Pos(' by routeros', t) > 0)) or StartsStr('## last commit', t) or  {noi18n}
    StartsStr('## last changed', t) or StartsStr('#conf_file_ver=', t) or StartsStr('# software id', t);  {noi18n}
end;

const
  SECRET_KEYS: array[0..19] of string = ('password', 'passwd', 'secret', 'community', 'key-string', 'pre-shared-key',
    'psk', 'passphrase', 'wpa-key', 'authentication-key', 'auth-key', 'private-key', 'priv ', 'auth md5', 'auth sha',
    'set key', 'key 7 ', 'shared-secret', 'version 2c', 'version 1 ');  {noi18n}

function MaskLine(const L: string): string;
var
  lo: string;
  i, p, best, bl: Integer;
begin
  Result := L;
  lo := LowerCase(L);
  best := 0;
  bl := 0;
  for i := 0 to High(SECRET_KEYS) do
  begin
    p := Pos(SECRET_KEYS[i], lo);
    if (p > 0) and ((best = 0) or (p < best)) then
    begin
      best := p;
      bl := Length(SECRET_KEYS[i]);
    end;
  end;
  if best = 0 then
    Exit;
  p := best + bl;
  // giữ dấu = / : / khoảng trắng / dấu nháy ngay sau từ khoá
  while (p <= Length(L)) and (L[p] in [' ', '=', ':', '"', #9]) do
    Inc(p);
  if p > Length(L) then
    Exit;
  Result := Copy(L, 1, p - 1) + '••••••';  {noi18n}
end;

function MaskSecrets(const Text: string): string;
var
  L: TStringList;
  i: Integer;
begin
  L := TStringList.Create;
  try
    L.Text := Text;
    for i := 0 to L.Count - 1 do
      L[i] := MaskLine(L[i]);
    Result := L.Text;
  finally
    L.Free;
  end;
end;

function CfgDiff(const OldText, NewText: string; Mask: Boolean; out Added, Removed: Integer): string;
const
  CTX = 2;
var
  a, b: TStringList;
  n, m, pre, suf, i, j, na, nb, k, last: Integer;
  dp: array of array of Word;
  ops: array of Char;      // ' ' giữ, '-' bỏ, '+' thêm
  lines: array of string;
  lnA: array of Integer;
  cnt: Integer;            // số phần tử đã dùng trong ops / lines / lnA

  procedure Push(C: Char; const S: string; LA: Integer);
  begin
    if cnt >= Length(ops) then
    begin
      SetLength(ops, Max(64, cnt * 2));
      SetLength(lines, Length(ops));
      SetLength(lnA, Length(ops));
    end;
    ops[cnt] := C;
    lines[cnt] := S;
    lnA[cnt] := LA;
    Inc(cnt);
  end;

  function Show(const S: string): string;
  begin
    if Mask then
      Result := MaskLine(S)
    else
      Result := S;
  end;

begin
  Result := '';
  Added := 0;
  Removed := 0;
  a := TStringList.Create;
  b := TStringList.Create;
  try
    a.Text := OldText;
    b.Text := NewText;
    for i := a.Count - 1 downto 0 do
      if IsVolatileLine(a[i]) then
        a.Delete(i)
      else
        a[i] := TrimRight(a[i]);
    for i := b.Count - 1 downto 0 do
      if IsVolatileLine(b[i]) then
        b.Delete(i)
      else
        b[i] := TrimRight(b[i]);
    n := a.Count;
    m := b.Count;
    { cấp trước: tổng số dòng ≤ n + m }
    cnt := 0;
    SetLength(ops, n + m + 1);
    SetLength(lines, n + m + 1);
    SetLength(lnA, n + m + 1);
    pre := 0;
    while (pre < n) and (pre < m) and (a[pre] = b[pre]) do
      Inc(pre);
    suf := 0;
    while (suf < n - pre) and (suf < m - pre) and (a[n - 1 - suf] = b[m - 1 - suf]) do
      Inc(suf);
    na := n - pre - suf;
    nb := m - pre - suf;
    for i := 0 to pre - 1 do
      Push(' ', a[i], i + 1);
    if (Int64(na) * nb <= 4000000) and (na < 65000) and (nb < 65000) then
    begin
      SetLength(dp, na + 1, nb + 1);
      for i := na - 1 downto 0 do
        for j := nb - 1 downto 0 do
          if a[pre + i] = b[pre + j] then
            dp[i, j] := dp[i + 1, j + 1] + 1
          else
            dp[i, j] := Max(dp[i + 1, j], dp[i, j + 1]);
      i := 0;
      j := 0;
      while (i < na) or (j < nb) do
        if (i < na) and (j < nb) and (a[pre + i] = b[pre + j]) then
        begin
          Push(' ', a[pre + i], pre + i + 1);
          Inc(i);
          Inc(j);
        end
        else if (i < na) and ((j >= nb) or (dp[i + 1, j] >= dp[i, j + 1])) then
        begin
          Push('-', a[pre + i], pre + i + 1);
          Inc(i);
        end
        else
        begin
          Push('+', b[pre + j], pre + i + 1);
          Inc(j);
        end;
    end
    else
    begin
      for i := 0 to na - 1 do
        Push('-', a[pre + i], pre + i + 1);
      for j := 0 to nb - 1 do
        Push('+', b[pre + j], n - suf + 1);
    end;
    for i := 0 to suf - 1 do
      Push(' ', a[n - suf + i], n - suf + i + 1);
    SetLength(ops, cnt);
    SetLength(lines, cnt);
    SetLength(lnA, cnt);
    // in: chỉ vùng có đổi + CTX dòng ngữ cảnh
    last := -1;
    for k := 0 to High(ops) do
    begin
      if ops[k] = '+' then
        Inc(Added)
      else if ops[k] = '-' then
        Inc(Removed);
    end;
    for k := 0 to High(ops) do
    begin
      if ops[k] = ' ' then
      begin
        j := 0;
        for i := Max(0, k - CTX) to Min(High(ops), k + CTX) do
          if ops[i] <> ' ' then
            j := 1;
        if j = 0 then
          Continue;
      end;
      if (last >= 0) and (k > last + 1) then
        Result := Result + '…' + LineEnding;  {noi18n}
      if (last < 0) or (k > last + 1) then
        Result := Result + Format('@@ %s %d @@', [_('dòng'), lnA[k]]) + LineEnding;  {noi18n}
      Result := Result + ops[k] + ' ' + Show(lines[k]) + LineEnding;
      last := k;
    end;
  finally
    a.Free;
    b.Free;
  end;
end;

function CfgStoreName(R: TCfgStore): string;
begin
  case R of
    csNew: Result := _('bản đầu tiên');
    csChanged: Result := _('đã đổi');
    csSame: Result := _('không đổi');
  else
    Result := _('từ chối');
  end;
end;

{ ---------------------------------------------------------------- máy nhận }

const
  CFG_MAX_CONN = 16;   // số kết nối HTTP xử lý đồng thời

type
  { mỗi kết nối HTTP một luồng ngắn – thân lớn / máy gửi chậm không chặn TFTP }
  TCfgHttpThread = class(TThread)
  private
    FOwner: TCfgServer;
    FSk: TSock;
    FPeer: TIPv4;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TCfgServer; Sk: TSock; Peer: TIPv4);
  end;

constructor TCfgHttpThread.Create(AOwner: TCfgServer; Sk: TSock; Peer: TIPv4);
begin
  FOwner := AOwner;
  FSk := Sk;
  FPeer := Peer;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TCfgHttpThread.Execute;
begin
  try
    try
      FOwner.Http(FSk, FPeer);
    finally
      SockClose(FSk);
    end;
  except
  end;
  FOwner.ConnDone;   // việc cuối cùng: sau đó máy nhận có thể giải phóng
end;

type
  { mỗi lần nhận TFTP một luồng ngắn – thiết bị gửi chậm / bỏ dở (chờ tới ~18 giây) không chặn HTTP và thiết bị khác }
  TCfgTftpThread = class(TThread)
  private
    FOwner: TCfgServer;
    FPkt: RawByteString;
    FPeer: TIPv4;
    FPort: Word;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TCfgServer; const Pkt: RawByteString; Peer: TIPv4; Port: Word);
  end;

constructor TCfgTftpThread.Create(AOwner: TCfgServer; const Pkt: RawByteString; Peer: TIPv4; Port: Word);
begin
  FOwner := AOwner;
  FPkt := Pkt;
  FPeer := Peer;
  FPort := Port;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TCfgTftpThread.Execute;
begin
  try
    FOwner.TftpSession(FPkt, FPeer, FPort);
  except
  end;
  FOwner.ConnDone;   // việc cuối cùng: sau đó máy nhận có thể giải phóng
end;

procedure TCfgServer.TftpSession(const Pkt: RawByteString; Peer: TIPv4; PeerPort: Word);
var
  key: string;
  i: Integer;
begin
  key := IpToStr(Peer) + ':' + IntToStr(PeerPort);
  try
    Tftp(Pkt, Peer, PeerPort);
  finally
    FLock.Enter;
    try
      i := FTftpPeers.IndexOf(key);
      if i >= 0 then
        FTftpPeers.Delete(i);
    finally
      FLock.Leave;
    end;
  end;
end;

procedure TCfgServer.ConnDone;
begin
  FLock.Enter;
  Dec(FActive);
  FLock.Leave;
end;

constructor TCfgServer.Create(const ACfg: TCfgCfg);
var
  e: string;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FTftpPeers := TStringList.Create;
  FCfg := ACfg;
  FUdp := BAD_SOCK;
  FTcp := BAD_SOCK;
  FErr := '';
  if FCfg.TftpPort > 0 then
  begin
    FUdp := UdpBind(0, FCfg.TftpPort, e);
    if FUdp = BAD_SOCK then
      FErr := Format('TFTP %d: %s', [FCfg.TftpPort, e]);  {noi18n}
  end;
  if FCfg.HttpPort > 0 then
  begin
    FTcp := TcpListen(0, FCfg.HttpPort, e);
    if FTcp = BAD_SOCK then
      FErr := Trim(FErr + ' · ' + Format('HTTP %d: %s', [FCfg.HttpPort, e]));  {noi18n}
  end;
  if StartsStr('· ', FErr) then
    Delete(FErr, 1, 2);
end;

destructor TCfgServer.Destroy;
begin
  { dừng luồng trước khi giải phóng khoá: Execute chờ các luồng HTTP (dùng FLock) kết thúc }
  Terminate;
  if Suspended then
    Start;   // chưa từng chạy: Execute thoát ngay vì Terminated
  // bên gọi thường đã WaitFor trước Free – trên Unix WaitFor lần hai = pthread_join hai lần (không xác định)
  if not Finished then
    WaitFor;
  SockClose(FUdp);
  SockClose(FTcp);
  FTftpPeers.Free;
  FLock.Free;
  inherited Destroy;
end;

function TCfgServer.Events: TCfgEvents;
begin
  FLock.Enter;
  try
    Result := Copy(FEvents);
  finally
    FLock.Leave;
  end;
end;

function TCfgServer.TakeAlerts: TAlertArray;
begin
  FLock.Enter;
  try
    Result := FAlerts;
    FAlerts := nil;
  finally
    FLock.Leave;
  end;
end;

procedure TCfgServer.AddEvent(const E: TCfgEvent);
var
  i: Integer;
begin
  FLock.Enter;
  try
    SetLength(FEvents, Length(FEvents) + 1);
    for i := High(FEvents) downto 1 do
      FEvents[i] := FEvents[i - 1];
    FEvents[0] := E;
    if Length(FEvents) > 200 then
      SetLength(FEvents, 200);
    // bản dòng lệnh (--cfg-server) không lấy cảnh báo – giữ tối đa 200 cái mới nhất để chạy lâu không phình bộ nhớ
    if Length(FAlerts) >= 200 then
      Delete(FAlerts, 0, Length(FAlerts) - 199);
    if E.Res = csChanged then
      AddAlert(FAlerts, akConfig, 1, 'cfg:' + E.Ip + ':' + IsoStr(E.When), E.Ip,  {noi18n}
        Format(_('Cấu hình %s đã thay đổi'), [IfThen(E.Name <> '', E.Name + ' (' + E.Ip + ')', E.Ip)]),
        Format(_('+%d / −%d dòng so với bản trước (nhận qua %s).'), [E.Added, E.Removed, UpperCase(E.Via)]));
    Inc(FVersion);
  finally
    FLock.Leave;
  end;
end;

procedure TCfgServer.Receive(Peer: TIPv4; const AName, Via: string; const Data: RawByteString; out Msg: string;
  out Ok: Boolean);
var
  e: TCfgEvent;
begin
  e := Default(TCfgEvent);
  e.When := Now;
  e.Ip := IpToStr(Peer);
  e.Name := NameFromFile(AName);
  e.Via := Via;
  e.Bytes := Length(Data);
  e.Res := StoreConfig(e.Ip, AName, Via, Data, e.Added, e.Removed, Msg);
  e.Note := Msg;
  Ok := e.Res <> csRefused;
  AddEvent(e);
  AuditLog('cfg-backup', Format('%s %s %s %d bytes: %s', [Via, e.Ip, AName, e.Bytes, CfgStoreName(e.Res)]));  {noi18n}
end;

function SplitStr(const S: RawByteString; const Sep: string): TStringArray;
var
  t: string;
begin
  t := S;
  Result := t.Split([Sep]);
end;

function TftpErr(Code: Integer; const Msg: string): RawByteString;
begin
  Result := #0#5 + Chr(Code shr 8) + Chr(Code and $FF) + Msg + #0;
end;

procedure TCfgServer.Tftp(const Pkt: RawByteString; Peer: TIPv4; PeerPort: Word);
var
  op, blk, blksize, expect, tries, p: Integer;
  parts: TStringArray;
  fname, mode, why, oack, msg, name_, val: string;
  s: TSock;
  data, ans: RawByteString;
  fromIp: TIPv4;
  fromPort: Word;
  lastAck: RawByteString;
  ok, done: Boolean;
  e: TCfgEvent;
begin
  if Length(Pkt) < 4 then
    Exit;
  op := Ord(Pkt[1]) shl 8 or Ord(Pkt[2]);
  s := UdpOpen;
  if s = BAD_SOCK then
    Exit;
  try
    if op = TFTP_RRQ then
    begin
      // chỉ nhận – không bao giờ phát tệp
      UdpSendTo(s, Peer, PeerPort, TftpErr(2, 'tNetKit: read not allowed'));  {noi18n}
      Exit;
    end;
    if op <> TFTP_WRQ then
      Exit;
    parts := SplitStr(Copy(Pkt, 3, MaxInt), #0);
    if Length(parts) < 2 then
      Exit;
    fname := parts[0];
    mode := LowerCase(parts[1]);
    if not CheckScope(IpToStr(Peer), Store.Settings, why) then
    begin
      UdpSendTo(s, Peer, PeerPort, TftpErr(2, 'tNetKit: out of scope'));  {noi18n}
      AuditLog('cfg-backup', 'reject ' + IpToStr(Peer));  {noi18n}
      e := Default(TCfgEvent);
      e.When := Now;
      e.Ip := IpToStr(Peer);
      e.Via := 'tftp';  {noi18n}
      e.Res := csRefused;
      e.Note := why;
      AddEvent(e);
      Exit;
    end;
    blksize := 512;
    oack := '';
    p := 2;
    while p + 1 <= High(parts) do
    begin
      name_ := LowerCase(parts[p]);
      val := parts[p + 1];
      if name_ = 'blksize' then  {noi18n}
      begin
        blksize := EnsureRange(StrToIntDef(val, 512), 8, TFTP_MAXBLK);
        oack := oack + 'blksize' + #0 + IntToStr(blksize) + #0;  {noi18n}
      end
      else if (name_ = 'tsize') then  {noi18n}
      begin
        if StrToInt64Def(val, 0) > CFG_MAX_BYTES then
        begin
          UdpSendTo(s, Peer, PeerPort, TftpErr(3, 'tNetKit: file too large'));  {noi18n}
          Exit;
        end;
        oack := oack + 'tsize' + #0 + val + #0;  {noi18n}
      end
      else if name_ = 'timeout' then  {noi18n}
        oack := oack + 'timeout' + #0 + val + #0;  {noi18n}
      Inc(p, 2);
    end;
    if oack <> '' then
      lastAck := #0#6 + oack
    else
      lastAck := #0#4#0#0;
    UdpSendTo(s, Peer, PeerPort, lastAck);
    data := '';
    expect := 1;
    tries := 0;
    done := False;
    while not done and not Terminated do
    begin
      ans := UdpRecvFrom(s, 3000, fromIp, fromPort);
      if ans = '' then
      begin
        Inc(tries);
        if tries > 5 then
          Exit;
        UdpSendTo(s, Peer, PeerPort, lastAck);
        Continue;
      end;
      if (fromIp <> Peer) or (fromPort <> PeerPort) then
      begin
        UdpSendTo(s, fromIp, fromPort, TftpErr(5, 'unknown transfer ID'));  {noi18n}
        Continue;
      end;
      if Length(ans) < 4 then
        Continue;
      op := Ord(ans[1]) shl 8 or Ord(ans[2]);
      if op = TFTP_ERROR then
        Exit;
      if op <> TFTP_DATA then
        Continue;
      blk := Ord(ans[3]) shl 8 or Ord(ans[4]);
      if blk = (expect and $FFFF) then
      begin
        tries := 0;
        data := data + Copy(ans, 5, MaxInt);
        if Length(data) > CFG_MAX_BYTES then
        begin
          UdpSendTo(s, Peer, PeerPort, TftpErr(3, 'tNetKit: file too large'));  {noi18n}
          Exit;
        end;
        lastAck := #0#4 + ans[3] + ans[4];
        UdpSendTo(s, Peer, PeerPort, lastAck);
        Inc(expect);
        if Length(ans) - 4 < blksize then
          done := True;
      end
      else
        UdpSendTo(s, Peer, PeerPort, lastAck);  // gói lặp – gửi lại ACK cũ
    end;
    if not done then
      Exit;
    if mode = 'netascii' then  {noi18n}
      data := StringReplace(StringReplace(data, #13#10, #10, [rfReplaceAll]), #13#0, #13, [rfReplaceAll]);
    Receive(Peer, fname, 'tftp', data, msg, ok);  {noi18n}
  finally
    SockClose(s);
  end;
end;

procedure TCfgServer.Http(C: TSock; Peer: TIPv4);
var
  buf, body, chunk: RawByteString;
  hdrEnd, len, i: Integer;
  lines, rq: TStringArray;
  meth, path, tok, why, msg, line_, nm: string;
  closed, ok: Boolean;
  t0: QWord;

  procedure Reply(Code: Integer; const Txt, Body_: string);
  begin
    SockSendAll(C, Format('HTTP/1.1 %d %s'#13#10'Content-Type: text/plain; charset=utf-8'#13#10 +  {noi18n}
      'Content-Length: %d'#13#10'Connection: close'#13#10#13#10'%s', [Code, Txt, Length(Body_), Body_]));  {noi18n}
  end;

begin
  buf := '';
  t0 := GetTickCount64;
  repeat
    chunk := SockRecvAvail(C, 500, closed);
    buf := buf + chunk;
    hdrEnd := Pos(#13#10#13#10, buf);
  until (hdrEnd > 0) or closed or (Length(buf) > 16384) or (GetTickCount64 - t0 > 5000) or Terminated;
  if hdrEnd = 0 then
    Exit;
  lines := SplitStr(Copy(buf, 1, hdrEnd - 1), #13#10);
  body := Copy(buf, hdrEnd + 4, MaxInt);
  rq := lines[0].Split([' ']);
  if Length(rq) < 2 then
    Exit;
  meth := UpperCase(rq[0]);
  path := rq[1];
  len := -1;
  tok := '';
  for i := 1 to High(lines) do
  begin
    line_ := lines[i];
    if StartsText('content-length:', line_) then  {noi18n}
      len := StrToIntDef(Trim(Copy(line_, 16, 20)), -1)
    else if StartsText('x-tnk-token:', line_) then  {noi18n}
      tok := Trim(Copy(line_, 13, 200));
  end;
  if (meth = 'GET') and (path = '/cfg/ping') then  {noi18n}
  begin
    Reply(200, 'OK', 'tNetKit config backup' + #10);  {noi18n}
    Exit;
  end;
  if ((meth <> 'PUT') and (meth <> 'POST')) or not StartsStr('/cfg/', path) then  {noi18n}
  begin
    Reply(405, 'Method Not Allowed', 'PUT /cfg/<name>' + #10);  {noi18n}
    Exit;
  end;
  if not CheckScope(IpToStr(Peer), Store.Settings, why) then
  begin
    Reply(403, 'Forbidden', 'out of scope' + #10);  {noi18n}
    AuditLog('cfg-backup', 'reject ' + IpToStr(Peer));  {noi18n}
    Exit;
  end;
  if (Pos('?token=', path) > 0) and (tok = '') then  {noi18n}
  begin
    // giữ cho thiết bị cũ chỉ gửi được qua URL – mã trong URL dễ lộ (nhật ký proxy / lịch sử lệnh): ghi cảnh báo
    tok := Copy(path, Pos('?token=', path) + 7, 200);  {noi18n}
    if Pos('&', tok) > 0 then
      tok := Copy(tok, 1, Pos('&', tok) - 1);
    AuditLog('cfg-backup', 'token in URL ' + IpToStr(Peer) + ' – use header X-Tnk-Token');  {noi18n}
  end;
  if not SecretEq(tok, FCfg.Token) then
  begin
    Reply(401, 'Unauthorized', 'X-Tnk-Token' + #10);  {noi18n}
    AuditLog('cfg-backup', 'bad token ' + IpToStr(Peer));  {noi18n}
    Exit;
  end;
  if len < 0 then
  begin
    Reply(411, 'Length Required', '' );  {noi18n}
    Exit;
  end;
  if len > CFG_MAX_BYTES then
  begin
    Reply(413, 'Payload Too Large', '');  {noi18n}
    Exit;
  end;
  t0 := GetTickCount64;
  while (Length(body) < len) and not Terminated and (GetTickCount64 - t0 < 30000) do
  begin
    chunk := SockRecvAvail(C, 1000, closed);
    body := body + chunk;
    if closed then
      Break;
  end;
  if Length(body) < len then
  begin
    Reply(400, 'Bad Request', 'short body' + #10);  {noi18n}
    Exit;
  end;
  SetLength(body, len);
  nm := Copy(path, 6, MaxInt);
  if Pos('?', nm) > 0 then
    nm := Copy(nm, 1, Pos('?', nm) - 1);
  Receive(Peer, nm, 'http', body, msg, ok);  {noi18n}
  if ok then
    Reply(201, 'Created', msg + #10)  {noi18n}
  else
    Reply(402, 'Refused', msg + #10);  {noi18n}
end;

procedure TCfgServer.Execute;
var
  pkt: RawByteString;
  peer: TIPv4;
  port: Word;
  c: TSock;
  busy: Boolean;
  key: string;
begin
  while not Terminated do
  begin
    if FUdp <> BAD_SOCK then
    begin
      pkt := UdpRecvFrom(FUdp, IfThen(FTcp <> BAD_SOCK, 100, 300), peer, port);
      if (Length(pkt) >= 4) and (Ord(pkt[1]) = 0) and (Ord(pkt[2]) = TFTP_WRQ) then
      begin
        // nhận ghi: luồng riêng (giới hạn chung CFG_MAX_CONN); WRQ gửi lại của phiên đang chạy – bỏ qua
        key := IpToStr(peer) + ':' + IntToStr(port);
        FLock.Enter;
        busy := (FActive >= CFG_MAX_CONN) or (FTftpPeers.IndexOf(key) >= 0);
        if not busy then
        begin
          Inc(FActive);
          FTftpPeers.Add(key);
        end;
        FLock.Leave;
        if not busy then
          try
            TCfgTftpThread.Create(Self, pkt, peer, port);
          except
            FLock.Enter;
            FTftpPeers.Delete(FTftpPeers.IndexOf(key));
            FLock.Leave;
            ConnDone;
          end;
      end
      else if pkt <> '' then
        try
          Tftp(pkt, peer, port);   // RRQ (từ chối) / gói lạc – trả lời ngay
        except
        end;
    end;
    if FTcp <> BAD_SOCK then
    begin
      c := TcpAccept(FTcp, IfThen(FUdp <> BAD_SOCK, 100, 300), peer);
      if c <> BAD_SOCK then
      begin
        FLock.Enter;
        busy := FActive >= CFG_MAX_CONN;
        if not busy then
          Inc(FActive);
        FLock.Leave;
        if busy then
        begin
          SockSendAll(c, 'HTTP/1.1 503 Service Unavailable'#13#10'Content-Length: 0'#13#10 +  {noi18n}
            'Connection: close'#13#10'Retry-After: 30'#13#10#13#10);  {noi18n}
          SockClose(c);
        end
        else
          try
            TCfgHttpThread.Create(Self, c, peer);
          except
            SockClose(c);
            ConnDone;
          end;
      end;
    end;
    if (FUdp = BAD_SOCK) and (FTcp = BAD_SOCK) then
      Sleep(300);
  end;
  { dừng: chờ các kết nối HTTP đang xử lý (vòng đọc thoát ngay nhờ Terminated) }
  repeat
    FLock.Enter;
    busy := FActive > 0;
    FLock.Leave;
    if busy then
      Sleep(20);
  until not busy;
end;

{ ---------------------------------------------------------------- gửi thử TFTP }

function TftpPut(Ip: TIPv4; Port: Word; const RemoteName: string; const Data: RawByteString; out Err: string): Boolean;
var
  s: TSock;
  ans, pkt: RawByteString;
  fromIp: TIPv4;
  fromPort, tid: Word;
  blk, blksize, off, tries, op, n: Integer;
  parts: TStringArray;
begin
  Result := False;
  Err := '';
  s := UdpOpen;
  if s = BAD_SOCK then
  begin
    Err := 'socket';  {noi18n}
    Exit;
  end;
  try
    pkt := #0#2 + RemoteName + #0'octet'#0'blksize'#0'1428'#0'tsize'#0 + IntToStr(Length(Data)) + #0;  {noi18n}
    tries := 0;
    repeat
      UdpSendTo(s, Ip, Port, pkt);
      ans := UdpRecvFrom(s, 2000, fromIp, fromPort);
      Inc(tries);
    until (ans <> '') or (tries >= 3);
    if ans = '' then
    begin
      Err := _('máy nhận không trả lời');
      Exit;
    end;
    tid := fromPort;
    op := Ord(ans[1]) shl 8 or Ord(ans[2]);
    blksize := 512;
    if op = TFTP_OACK then
    begin
      parts := SplitStr(Copy(ans, 3, MaxInt), #0);
      n := 0;
      while n + 1 <= High(parts) do
      begin
        if SameText(parts[n], 'blksize') then  {noi18n}
          blksize := StrToIntDef(parts[n + 1], 512);
        Inc(n, 2);
      end;
    end
    else if op = TFTP_ERROR then
    begin
      Err := Copy(ans, 5, Length(ans) - 5);
      Exit;
    end
    else if op <> TFTP_ACK then
    begin
      Err := 'bad reply';  {noi18n}
      Exit;
    end;
    blk := 1;
    off := 1;
    repeat
      n := Min(blksize, Length(Data) - off + 1);
      pkt := #0#3 + Chr((blk shr 8) and $FF) + Chr(blk and $FF) + Copy(Data, off, n);
      tries := 0;
      repeat
        UdpSendTo(s, Ip, tid, pkt);
        ans := UdpRecvFrom(s, 2000, fromIp, fromPort);
        Inc(tries);
        if (Length(ans) >= 4) and (Ord(ans[2]) = TFTP_ERROR) then
        begin
          Err := Copy(ans, 5, Length(ans) - 5);
          Exit;
        end;
      until ((Length(ans) >= 4) and (Ord(ans[2]) = TFTP_ACK) and ((Ord(ans[3]) shl 8 or Ord(ans[4])) = (blk and $FFFF))) or
        (tries >= 5);
      if tries >= 5 then
      begin
        Err := _('mất kết nối giữa chừng');
        Exit;
      end;
      Inc(off, n);
      Inc(blk);
    until n < blksize;
    Result := True;
  finally
    SockClose(s);
  end;
end;

{ ---------------------------------------------------------------- hiển thị }

function CfgHowTo(const ServerIp: string; const C: TCfgCfg): string;
var
  ip, tf, ht: string;
begin
  ip := IfThen(ServerIp <> '', ServerIp, '192.168.1.10');  {noi18n}
  tf := IfThen(C.TftpPort > 0, IntToStr(C.TftpPort), '69');  {noi18n}
  ht := Format('http://%s:%d/cfg/', [ip, IfThen(C.HttpPort > 0, C.HttpPort, CFG_HTTP_PORT)]);  {noi18n}
  Result :=
    _('Thiết bị tự gửi cấu hình về máy này – tNetKit không đăng nhập vào thiết bị, không cần lưu mật khẩu thiết bị.') + LineEnding +
    _('Lệnh dưới đây là mẫu thường gặp – kiểm tra lại theo phiên bản phần mềm của thiết bị.') + LineEnding + LineEnding +
    '■ Cisco IOS / IOS-XE – ' + _('tự gửi mỗi lần lưu cấu hình (write memory)') + LineEnding +  {noi18n}
    '  archive' + LineEnding +  {noi18n}
    '   path tftp://' + ip + '/$h-' + LineEnding +  {noi18n}
    '   write-memory' + LineEnding +  {noi18n}
    '  ' + _('gửi ngay:') + ' copy running-config tftp://' + ip + '/core-sw1.cfg' + LineEnding + LineEnding +  {noi18n}
    '■ MikroTik RouterOS – ' + _('chạy theo lịch (System › Scheduler)') + LineEnding +  {noi18n}
    '  /export file=cfg' + LineEnding +  {noi18n}
    '  /tool fetch upload=yes mode=tftp address=' + ip + ' src-path=cfg.rsc dst-path=[/system identity get name].rsc' + LineEnding + LineEnding +  {noi18n}
    '■ FortiGate' + LineEnding +  {noi18n}
    '  execute backup config tftp fgt01.conf ' + ip + LineEnding + LineEnding +  {noi18n}
    '■ HPE / Aruba (ProCurve, ArubaOS-Switch)' + LineEnding +  {noi18n}
    '  copy running-config tftp ' + ip + ' sw-tang2.cfg' + LineEnding + LineEnding +  {noi18n}
    '■ ' + _('Linux, NAS, OpenWrt, script (HTTP)') + LineEnding +  {noi18n}
    '  curl -T /etc/config/network -H "X-Tnk-Token: ' + C.Token + '" ' + ht + 'openwrt-ap1' + LineEnding + LineEnding +  {noi18n}
    Format(_('TFTP cổng UDP %s (chỉ nhận ghi – không phát tệp ra), HTTP cổng TCP %d. Chỉ nhận từ địa chỉ trong phạm vi cho phép.'),
      [tf, IfThen(C.HttpPort > 0, C.HttpPort, CFG_HTTP_PORT)]) + LineEnding +
    _('Thiết bị có giao diện web (pfSense, OpenWrt, router gia đình…): tải bản sao lưu về rồi bấm Nhập tệp….');
end;

function CfgListText(const Devs: TCfgDevs): string;
var
  i: Integer;
begin
  if Length(Devs) = 0 then
    Exit(_('Chưa có bản sao lưu cấu hình nào.') + LineEnding);
  Result := '';
  for i := 0 to High(Devs) do
    Result := Result + Format('%-16s %-22s %3d %s  %s %s', [Devs[i].Ip, Copy(Devs[i].Name, 1, 22),  {noi18n}
      Length(Devs[i].Vers), _('bản'), _('đổi lần cuối'), FormatDateTime('yyyy-mm-dd hh:nn', Devs[i].LastChange)]) +  {noi18n}
      IfThen(Devs[i].LastSeen > Devs[i].LastChange + 1 / 1440, ' · ' + _('nhận lần cuối') + ' ' +
      FormatDateTime('yyyy-mm-dd hh:nn', Devs[i].LastSeen), '') + LineEnding;  {noi18n}
end;

function CfgJson(const Devs: TCfgDevs; WithDiff: Boolean): string;
var
  a, va: TJSONArray;
  o, v: TJSONObject;
  i, j, ad, rm: Integer;
  d: TCfgDev;
begin
  a := TJSONArray.Create;
  try
    for i := 0 to High(Devs) do
    begin
      d := Devs[i];
      o := TJSONObject.Create;
      o.Add('ip', d.Ip);  {noi18n}
      o.Add('name', d.Name);  {noi18n}
      o.Add('lastSeen', IsoStr(d.LastSeen));  {noi18n}
      o.Add('lastChange', IsoStr(d.LastChange));  {noi18n}
      va := TJSONArray.Create;
      for j := 0 to High(d.Vers) do
      begin
        v := TJSONObject.Create;
        v.Add('when', IsoStr(d.Vers[j].When));  {noi18n}
        v.Add('size', d.Vers[j].Size);  {noi18n}
        v.Add('via', d.Vers[j].Via);  {noi18n}
        va.Add(v);
      end;
      o.Add('versions', va);  {noi18n}
      if WithDiff and (Length(d.Vers) >= 2) then
      begin
        LoadVer(d.Vers[0]);
        LoadVer(d.Vers[1]);
        // luôn che mật khẩu / community / khoá
        o.Add('lastDiff', CfgDiff(d.Vers[1].Data, d.Vers[0].Data, True, ad, rm));  {noi18n}
        o.Add('added', ad);  {noi18n}
        o.Add('removed', rm);  {noi18n}
      end;
      a.Add(o);
    end;
    Result := a.FormatJSON;
  finally
    a.Free;
  end;
end;

function DemoCfgDevs: TCfgDevs;
const
  BASE_A = 'hostname core-sw1' + #10 + '!' + #10 + 'enable secret 9 $9$demo' + #10 + 'username admin privilege 15 secret 9 $9$demo' + #10 +  {noi18n}
    'snmp-server community congty-ro RO' + #10 + 'vlan 10' + #10 + ' name KETOAN' + #10 + 'vlan 20' + #10 + ' name KHACH' + #10 +  {noi18n}
    'interface GigabitEthernet1/0/1' + #10 + ' description Uplink router' + #10 + ' switchport mode trunk' + #10 +  {noi18n}
    'interface GigabitEthernet1/0/5' + #10 + ' description Phong ke toan' + #10 + ' switchport access vlan 10' + #10 +  {noi18n}
    'interface GigabitEthernet1/0/12' + #10 + ' switchport access vlan 20' + #10 + 'ip default-gateway 192.168.1.1' + #10 +  {noi18n}
    'ip http server' + #10 + 'line vty 0 4' + #10 + ' transport input telnet ssh' + #10 + 'end' + #10;  {noi18n}
var
  b: string;
  t: TDateTime;
begin
  t := Now;
  SetLength(Result, 3);
  b := StringReplace(BASE_A, ' switchport access vlan 20', ' switchport access vlan 10' + #10 + ' spanning-tree portfast', []);  {noi18n}
  b := StringReplace(b, 'congty-ro RO', 'congty-ro RO' + #10 + 'snmp-server host 192.168.1.10 version 2c congty-ro', []);  {noi18n}
  { bản mới nhất: bỏ Telnet, thêm NTP – điểm chấm cấu hình tăng (Chấm điểm theo chuẩn) }
  b := StringReplace(b, ' transport input telnet ssh', ' transport input ssh', []);  {noi18n}
  b := StringReplace(b, 'ip http server', 'no ip http server' + #10 + 'ntp server 192.168.1.1' + #10 + 'logging host 192.168.1.10', []);  {noi18n}
  with Result[0] do
  begin
    Key := '192.168.1.2';  {noi18n}
    Ip := Key;
    Name := 'core-sw1';  {noi18n}
    LastSeen := t - 1 / 24;
    LastChange := t - 3 / 24;
    SetLength(Vers, 3);
    Vers[0].When := LastChange;
    Vers[0].Via := 'tftp';  {noi18n}
    Vers[0].Data := '! Last configuration change at 09:12:01 ICT' + #10 + b;  {noi18n}
    Vers[1].When := t - 6;
    Vers[1].Via := 'tftp';  {noi18n}
    Vers[1].Data := '! Last configuration change at 15:40:22 ICT' + #10 + BASE_A;  {noi18n}
    Vers[2].When := t - 30;
    Vers[2].Via := 'tftp';  {noi18n}
    Vers[2].Data := StringReplace(BASE_A, 'vlan 20' + #10 + ' name KHACH' + #10, '', []);  {noi18n}
  end;
  with Result[1] do
  begin
    Key := '192.168.1.1';  {noi18n}
    Ip := Key;
    Name := 'router-hq';  {noi18n}
    LastSeen := t - 2 / 24;
    LastChange := t - 12;
    SetLength(Vers, 2);
    Vers[0].When := LastChange;
    Vers[0].Via := 'tftp';  {noi18n}
    Vers[0].Data := '# 2026-12-03 08:00:00 by RouterOS 7.16' + #10 + '/interface bridge' + #10 + 'add name=bridge-lan' + #10 +  {noi18n}
      '/ip address' + #10 + 'add address=192.168.1.1/24 interface=bridge-lan' + #10 + '/ip pool' + #10 +  {noi18n}
      'add name=dhcp ranges=192.168.1.100-192.168.1.200' + #10 + '/interface wireless security-profiles' + #10 +  {noi18n}
      'set [ find default=yes ] wpa2-pre-shared-key=Demo12345' + #10 + '/system identity' + #10 + 'set name=router-hq' + #10;  {noi18n}
    Vers[1].When := t - 40;
    Vers[1].Via := 'tftp';  {noi18n}
    Vers[1].Data := StringReplace(Vers[0].Data, '192.168.1.100-192.168.1.200', '192.168.1.50-192.168.1.200', []);  {noi18n}
  end;
  with Result[2] do
  begin
    Key := '192.168.1.3';  {noi18n}
    Ip := Key;
    Name := 'fgt01';  {noi18n}
    LastSeen := t - 20 / 24;
    LastChange := t - 20;
    SetLength(Vers, 1);
    Vers[0].When := LastChange;
    Vers[0].Via := 'http';  {noi18n}
    Vers[0].Data := '#config-version=FGT60F-7.4.4' + #10 + 'config system global' + #10 + '    set hostname "fgt01"' + #10 +  {noi18n}
      'end' + #10 + 'config system admin' + #10 + '    edit "admin"' + #10 + '        set password ENC SH2demo' + #10 + 'end' + #10;  {noi18n}
  end;
end;

initialization
  StoreCs := TCriticalSection.Create;

finalization
  StoreCs.Free;

end.
