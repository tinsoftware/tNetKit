{ tNetKit – dòng lệnh & MCP cho kiểm kê máy trạm:
  agent:     --inv-collect [--json] · --inv-push · --inv-agent (vòng lặp, Ctrl+C) · --inv-service (Windows service)
  máy nhận:  --collector [--port n] [--bind ip] · --inv-token [--new] · --endpoints [--site s] [--json] ·
             --endpoint <tên|id|ip> [--json] · --endpoint-changes [n]
  triển khai: --inv-kit <thư mục> [--server ip] [--token t] [--site s] [--interval phút]
  Tham số --server / --token / --site / --interval của agent ghi đè cấu hình (GPO › MSI › agent.json) cho lần chạy này.
  MCP: endpoints (chỉ đọc). Không phụ thuộc LCL. }
unit tnk_invcli;

{$mode objfpc}{$H+}

interface

function InvCliMode: Boolean;
function RunInvCli: Integer;
procedure InvHelp;
{ mã đăng ký của máy nhận – tạo mới (và lưu) nếu chưa có }
function InvEnsureToken: string;
{ chạy vòng lặp agent (dịch vụ / --inv-agent / --agent); dừng khi InvStop hoặc SvcStopRequested }
procedure AgentLoop;

var
  InvStop: Boolean = False;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Classes, SysUtils, StrUtils, Math, DateUtils, fpjson, tnk_sys, tnk_i18n, tnk_brand, tnk_model, tnk_watch, tnk_mcp,
  tnk_inv, tnk_invsrv, tnk_invkit, tnk_winsvc, tnk_tfa;

{$IFDEF UNIX}
procedure OnSig(Sig: cint); cdecl;
begin
  InvStop := True;
end;
{$ENDIF}

procedure HookSig;
begin
  {$IFDEF UNIX}
  FpSignal(SIGINT, @OnSig);
  FpSignal(SIGTERM, @OnSig);
  {$ENDIF}
end;

function HasOpt(const Name: string): Boolean;
var
  i: Integer;
begin
  for i := 1 to ArgCount do
    if SameText(Arg(i), Name) then
      Exit(True);
  Result := False;
end;

function OptVal(const Name: string; const Def: string = ''): string;
var
  i: Integer;
begin
  for i := 1 to ArgCount - 1 do
    if SameText(Arg(i), Name) then
      Exit(Arg(i + 1));
  Result := Def;
end;

function InvCliMode: Boolean;
begin
  Result := HasOpt('--inv-collect') or HasOpt('--inv-push') or HasOpt('--inv-agent') or HasOpt('--inv-service') or   {noi18n}
    HasOpt('--collector') or HasOpt('--inv-token') or HasOpt('--endpoints') or HasOpt('--endpoint') or   {noi18n}
    HasOpt('--endpoint-changes') or HasOpt('--inv-kit') or HasOpt('--shares');   {noi18n}
end;

procedure InvHelp;
begin
  WriteLn;
  WriteLn(_('Kiểm kê máy trạm (agent):'));
  WriteLn('  --inv-collect [--json]                                     ' + _('xem thông tin agent sẽ gửi (máy này)'));  {noi18n}
  WriteLn('  --inv-push [--server ip[:cổng]] [--token t] [--site s]     ' + _('thu thập và gửi một lần'));  {noi18n}
  WriteLn('  --inv-agent [--interval phút]                              ' + _('gửi định kỳ (chạy nền); Ctrl+C dừng'));  {noi18n}
  WriteLn('  --inv-service                                              ' + _('chạy như Windows service (MSI / install-agent.ps1 cài)'));  {noi18n}
  WriteLn('  --collector [--port 8770] [--bind ip]                      ' + _('máy nhận: nhận báo cáo từ agent, in sự kiện'));  {noi18n}
  WriteLn('  --inv-token [--new]                                        ' + _('xem / tạo lại mã đăng ký của máy nhận'));  {noi18n}
  WriteLn('  --endpoints [--site s] [--json] · --endpoint <tên|ip> [--json] · --endpoint-changes [n]');  {noi18n}
  WriteLn('  --inv-kit <thư mục> [--server ip] [--token t] [--site s]   ' + _('tạo bộ triển khai: MSI, PowerShell, mẫu GPO, systemd'));  {noi18n}
  WriteLn('  --shares [--site s] [--csv tệp] [--tfa [--page perm|files]]  ' + _('thư mục chia sẻ máy trạm báo về; CSV cho tFolderAudit; --tfa mở tFolderAudit'));  {noi18n}
end;

{ cấu hình agent hiệu lực: tham số dòng lệnh › GPO › MSI › agent.json }
function EffectiveCfg: TAgentCfg;
begin
  Result := LoadAgentCfg;
  if OptVal('--server') <> '' then
    Result.Server := OptVal('--server');
  if OptVal('--token') <> '' then
    Result.Token := OptVal('--token');
  if OptVal('--site') <> '' then
    Result.Site := OptVal('--site');
  if OptVal('--interval') <> '' then
    Result.Interval := EnsureRange(StrToIntDef(OptVal('--interval'), Result.Interval), 15, 7 * 24 * 60);
end;

function Stopping: Boolean;
begin
  Result := InvStop or SvcStopRequested;
end;

procedure WaitSec(N: Integer);
var
  i: Integer;
begin
  for i := 1 to N * 4 do
  begin
    if Stopping then
      Exit;
    Sleep(250);
  end;
end;

function RandomInt(N: Integer): Integer;
var
  b: RawByteString;
begin
  if N <= 1 then
    Exit(0);
  try
    b := RandomBytes(4);
    Result := Integer((Ord(b[1]) or (Ord(b[2]) shl 8) or (Ord(b[3]) shl 16)) mod N);
  except
    Result := Random(N);
  end;
end;

procedure AgentLoop;
var
  cfg: TAgentCfg;
  err: string;
  nextMin, fails, waitS: Integer;
begin
  fails := 0;
  { khởi động cùng máy: đợi mạng ổn định và rải đều tải cho máy nhận }
  AgentNetStart;   // đo băng thông theo ứng dụng suốt lúc agent chạy (dịch vụ = SYSTEM → ETW đọc được)
  if not HasOpt('--now') then
    WaitSec(30 + RandomInt(150));
  while not Stopping do
  begin
    cfg := EffectiveCfg;   // đọc lại mỗi lần: đổi GPO / registry không cần khởi động lại dịch vụ
    if PushOnce(cfg, nextMin, err) then
    begin
      fails := 0;
      AgentLog(Format('report sent to %s (%s)', [ReportUrl(cfg.Server), cfg.Source]));   {noi18n}
      if HasOpt('--inv-agent') then
        WriteLn(NowStamp + '  ' + _('Đã gửi báo cáo tới ') + ReportUrl(cfg.Server));
      if nextMin > 0 then
        cfg.Interval := EnsureRange(nextMin, 15, 7 * 24 * 60);
      waitS := cfg.Interval * 60;
      waitS := waitS - waitS div 10 + RandomInt(Max(1, waitS div 5));   // ±10 %
    end
    else
    begin
      Inc(fails);
      AgentLog('send failed: ' + err);   {noi18n}
      if HasOpt('--inv-agent') then
        WriteLn(NowStamp + '  ' + _('Gửi lỗi: ') + err);
      waitS := Min(15 * 60 * (1 shl Min(fails - 1, 3)), cfg.Interval * 60);   // 15 → 30 → 60 → 120 phút
    end;
    WaitSec(waitS);
  end;
  AgentNetStop;
  AgentLog('agent stopped');   {noi18n}
end;

function CmdCollect: Integer;
var
  r: TJSONObject;
  ns: Integer;
begin
  // --net-seconds N: đo băng thông theo ứng dụng N giây trước khi thu (thử phần "ứng dụng dùng mạng" của agent)
  ns := StrToIntDef(OptVal('--net-seconds'), 0);  {noi18n}
  if ns > 0 then
  begin
    AgentNetStart;
    Sleep(Min(ns, 600) * 1000);
  end;
  r := CollectInventory(EffectiveCfg.Site);
  AgentNetStop;
  try
    if HasOpt('--json') then
      WriteLn(r.FormatJSON)
    else
      Write(InventoryText(r));
  finally
    r.Free;
  end;
  Result := 0;
end;

function CmdPush: Integer;
var
  cfg: TAgentCfg;
  err: string;
  nm: Integer;
begin
  cfg := EffectiveCfg;
  WriteLn(_('Máy nhận: ') + ReportUrl(cfg.Server) + IfThen(cfg.Source <> '', '  (' + cfg.Source + ')', ''));
  if PushOnce(cfg, nm, err) then
  begin
    WriteLn(_('Đã gửi báo cáo kiểm kê.'));
    AgentLog('report sent (manual)');   {noi18n}
    Result := 0;
  end
  else
  begin
    WriteLn(_('Gửi lỗi: ') + err);
    AgentLog('send failed (manual): ' + err);   {noi18n}
    Result := 1;
  end;
end;

function CmdAgentLoop: Integer;
var
  cfg: TAgentCfg;
begin
  HookSig;
  cfg := EffectiveCfg;
  if (cfg.Server = '') or (cfg.Token = '') then
  begin
    WriteLn(_('Chưa cấu hình máy nhận (server) và mã đăng ký (token)'));
    Exit(2);
  end;
  WriteLn(Format(_('Agent kiểm kê: gửi tới %s mỗi %d phút. Ctrl+C để dừng.'), [ReportUrl(cfg.Server), cfg.Interval]));
  AgentLoop;
  Result := 0;
end;

function CmdService: Integer;
begin
  AgentLog('service start, version ' + AppVersion);   {noi18n}
  if RunService(SVC_NAME, @AgentLoop) then
    Result := 0
  else
  begin
    WriteLn(_('--inv-service chỉ chạy khi Windows khởi động dịch vụ (cài bằng MSI / install-agent.ps1). Chạy thử: --inv-agent'));
    Result := 2;
  end;
end;

function EnsureToken: string;
begin
  Store.Lock;
  try
    Result := Trim(Unprotect(Store.Settings.InvToken));
    if (Result = '') or HasOpt('--new') then
    begin
      Result := NewInvToken;
      Store.Settings.InvToken := Protect(Result);
      Store.Save;
      AuditLog('inv-token', 'new');   {noi18n}
    end;
  finally
    Store.Unlock;
  end;
end;

function InvEnsureToken: string;
begin
  Result := EnsureToken;
end;

function CmdToken: Integer;
begin
  WriteLn(EnsureToken);
  Result := 0;
end;

function CmdCollector: Integer;
var
  srv: TInvServer;
  txt: string;
  st: TInvStats;
begin
  HookSig;
  EnsureToken;
  Store.Settings.InvPort := StrToIntDef(OptVal('--port'), Store.Settings.InvPort);
  Store.Settings.InvBind := OptVal('--bind', Store.Settings.InvBind);
  srv := TInvServer.Create(Store.Settings, False);
  try
    if srv.ErrorText <> '' then
    begin
      WriteLn(srv.ErrorText);
      if srv.ListenText = '' then
        Exit(1);
    end;
    AuditLog('inv-collector', srv.ListenText + ' (cli)');   {noi18n}
    WriteLn(_('Máy nhận kiểm kê đang nghe: ') + srv.ListenText + ' · ' + _('lưu tại ') + EndpointDir + '. ' +
      _('Ctrl+C để dừng.'));
    WriteLn(_('Nguồn được phép: ') + IfThen(Trim(Store.Settings.InvAllow) = '', _('mọi IP nội bộ'),
      Store.Settings.InvAllow) + ' · ' + _('mã đăng ký: tNetKit-cli --inv-token'));
    while not InvStop do
    begin
      Sleep(500);
      txt := srv.TakeLog;
      if txt <> '' then
      begin
        Write(txt);
        Flush(Output);
      end;
    end;
    st := srv.Stats;
    WriteLn(Format(_('Đã nhận %d báo cáo · từ chối %d · chuyển tiếp %d'), [st.Reports, st.Rejected, st.Relayed]));
    AuditLog('inv-collector', 'stop (cli)');   {noi18n}
  finally
    srv.Free;
  end;
  Result := 0;
end;

function PadR(const S: string; N: Integer): string;
var
  w: UnicodeString;
begin
  w := UTF8Decode(S);
  if Length(w) > N then
    w := Copy(w, 1, N - 1) + '…';
  Result := UTF8Encode(w) + StringOfChar(' ', Max(1, N - Length(w) + 1));
end;

function EndpointsText(const A: TEndpointArray; const Site: string): string;
var
  sl: TStringList;
  i, j, lv, n: Integer;
  code, iss: string;
begin
  sl := TStringList.Create;
  try
    n := 0;
    sl.Add(PadR(_('Tên máy'), 18) + PadR(_('Chi nhánh'), 10) + PadR('IP', 16) + PadR(_('Hệ điều hành'), 34) +   {noi18n}
      PadR(_('Báo cáo'), 12) + _('Tình trạng'));
    for i := 0 to High(A) do
    begin
      if (Site <> '') and not SameText(A[i].Site, Site) then
        Continue;
      Inc(n);
      iss := '';
      for j := 0 to A[i].Issues.Count - 1 do
        iss := iss + IfThen(iss <> '', '; ', '') + IssueText(A[i].Issues[j], lv, code);
      if iss = '' then
        iss := _('ổn');
      sl.Add(PadR(A[i].Name, 18) + PadR(A[i].Site, 10) + PadR(A[i].Ip, 16) + PadR(A[i].Os, 34) +
        PadR(FormatDateTime('dd"/"mm hh:nn', A[i].Recv), 12) + iss);
    end;
    if n = 0 then
      sl.Text := _('Chưa có máy trạm nào gửi báo cáo.')
    else
      sl.Add(Format(_('%d máy trạm'), [n]));
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function CmdEndpoints: Integer;
var
  a: TEndpointArray;
  j: TJSONArray;
  i: Integer;
begin
  a := LoadEndpoints(Store.Settings);
  try
    if HasOpt('--json') then
    begin
      if OptVal('--site') <> '' then
        for i := High(a) downto 0 do
          if not SameText(a[i].Site, OptVal('--site')) then
          begin
            a[i].Issues.Free;
            Delete(a, i, 1);
          end;
      j := EndpointsJson(a);
      try
        WriteLn(j.FormatJSON);
      finally
        j.Free;
      end;
    end
    else
      Write(EndpointsText(a, OptVal('--site')));
  finally
    FreeEndpoints(a);
  end;
  Result := 0;
end;

function ChangesText(const Id: string; Max: Integer): string;
var
  sl, outp: TStringList;
  i: Integer;
  d: TJSONData;
  o: TJSONObject;
begin
  sl := ReadChanges(Id, Max);
  outp := TStringList.Create;
  try
    for i := sl.Count - 1 downto 0 do
    begin
      try
        d := GetJSON(sl[i]);
      except
        Continue;
      end;
      if d is TJSONObject then
      begin
        o := TJSONObject(d);
        outp.Add(StringReplace(o.Get('t', ''), 'T', ' ', []) + '  ' + IfThen(Id = '', PadR(o.Get('name', ''), 18), '') +   {noi18n}
          IfThen(o.Get('level', 0) >= 2, '!! ', IfThen(o.Get('level', 0) = 1, '!  ', '   ')) + o.Get('text', ''));   {noi18n}
      end;
      d.Free;
    end;
    if outp.Count = 0 then
      outp.Add(_('Chưa có thay đổi nào.'));
    Result := outp.Text;
  finally
    sl.Free;
    outp.Free;
  end;
end;

function EndpointDetail(const Key: string; AsJson: Boolean; out Found: Boolean): string;
var
  a: TEndpointArray;
  i, j, lv: Integer;
  r: TJSONObject;
  code: string;
begin
  Found := False;
  Result := '';
  a := LoadEndpoints(Store.Settings);
  try
    i := FindEndpoint(a, Key);
    if i < 0 then
      Exit(Format(_('Không thấy máy trạm "%s".'), [Key]));
    Found := True;
    r := LoadEndpointReport(a[i].Id);
    try
      if r = nil then
        Exit;
      if AsJson then
        Exit(r.FormatJSON);
      Result := '';
      if a[i].Issues.Count > 0 then
      begin
        Result := _('TÌNH TRẠNG') + LineEnding;
        for j := 0 to a[i].Issues.Count - 1 do
          Result := Result + '  ' + IssueText(a[i].Issues[j], lv, code) + LineEnding;
        Result := Result + LineEnding;
      end;
      Result := Result + InventoryText(r) + LineEnding + _('THAY ĐỔI GẦN ĐÂY') + LineEnding + ChangesText(a[i].Id, 30);
    finally
      r.Free;
    end;
  finally
    FreeEndpoints(a);
  end;
end;

function CmdEndpoint: Integer;
var
  found: Boolean;
begin
  Write(EndpointDetail(OptVal('--endpoint'), HasOpt('--json'), found));
  Result := IfThen(found, 0, 2);
end;

function CmdKit: Integer;
var
  dir, err, exe: string;
begin
  dir := OptVal('--inv-kit');
  if (dir = '') or AnsiStartsStr('--', dir) then
  begin
    WriteLn(_('Cần thư mục: --inv-kit <thư mục>'));
    Exit(2);
  end;
  exe := '';
  {$IFDEF WINDOWS}
  exe := ParamStr(0);
  {$ELSE}
  exe := OptVal('--exe', '');   // bản Windows để đóng gói (CI)
  {$ENDIF}
  if WriteAgentKit(dir, exe, OptVal('--server'), OptVal('--token'), OptVal('--site'),
    StrToIntDef(OptVal('--interval'), INV_DEF_INTERVAL), err) then
  begin
    WriteLn(_('Đã tạo bộ triển khai agent: ') + ExpandFileName(dir));
    if err <> '' then
      WriteLn(_('Không chép được: ') + err);
    Result := 0;
  end
  else
  begin
    WriteLn(err);
    Result := 1;
  end;
end;

{ --shares: thư mục chia sẻ SMB các máy trạm báo về → bảng / CSV (tFolderAudit --import-sources) / mở tFolderAudit }
function CmdShares: Integer;
var
  a: TEndpointArray;
  sh: TShareArray;
  demo: TJSONArray;
  r: TJSONObject;
  i: Integer;
  fn, err, exe: string;
begin
  sh := nil;
  if EnvUtf8('TNK_DEMO') = '1' then
  begin
    demo := DemoReports;
    try
      for i := 0 to demo.Count - 1 do
        AddShares(sh, TJSONObject(demo[i]), OptVal('--site'));
    finally
      demo.Free;
    end;
  end
  else
  begin
    a := LoadEndpoints(Store.Settings);
    try
      for i := 0 to High(a) do
      begin
        r := LoadEndpointReport(a[i].Id);
        try
          AddShares(sh, r, OptVal('--site'));
        finally
          r.Free;
        end;
      end;
    finally
      FreeEndpoints(a);
    end;
  end;
  fn := OptVal('--csv');
  if fn <> '' then
  begin
    WriteText(fn, #$EF#$BB#$BF + SharesCsv(sh));
    WriteLn(Format(_('Đã ghi %d thư mục chia sẻ: %s'), [Length(sh), fn]));
    WriteLn(_('Nhập vào tFolderAudit: tFolderAudit-cli --import-sources <tệp> --name <tên bộ nguồn>'));
  end
  else
  begin
    for i := 0 to High(sh) do
      WriteLn(PadRight(ShareUnc(sh[i]), 36) + ' ' + PadRight(sh[i].Path, 28) + ' ' + sh[i].Site);
    WriteLn(Format(_('%d thư mục chia sẻ.'), [Length(sh)]));
  end;
  Result := 0;
  if HasOpt('--tfa') then
  begin
    exe := FindTfa('');
    if exe = '' then
    begin
      WriteLn(_('Chưa tìm thấy tFolderAudit trên máy này.') + ' ' + TFA_URL);
      Exit(2);
    end;
    if not OpenSharesInTfa(exe, sh, OptVal('--name', TFA_SET_NAME), OptVal('--page'), err) then
    begin
      WriteLn(err);
      Exit(1);
    end;
    WriteLn(_('Đã mở tFolderAudit: ') + exe);
  end;
end;

function RunInvCli: Integer;
begin
  if HasOpt('--inv-service') then
    Result := CmdService
  else if HasOpt('--inv-collect') then
    Result := CmdCollect
  else if HasOpt('--inv-push') then
    Result := CmdPush
  else if HasOpt('--inv-agent') then
    Result := CmdAgentLoop
  else if HasOpt('--collector') then
    Result := CmdCollector
  else if HasOpt('--inv-token') then
    Result := CmdToken
  else if HasOpt('--inv-kit') then
    Result := CmdKit
  else if HasOpt('--shares') then
    Result := CmdShares
  else if HasOpt('--endpoint-changes') then
  begin
    Write(ChangesText('', StrToIntDef(OptVal('--endpoint-changes'), 50)));
    Result := 0;
  end
  else if HasOpt('--endpoint') then
    Result := CmdEndpoint
  else
    Result := CmdEndpoints;
end;

{ ---------- MCP ---------- }

function TEndpoints(Args: TJSONObject; out IsError: Boolean): string;
var
  a: TEndpointArray;
  key: string;
  found: Boolean;
begin
  IsError := False;
  key := ArgStr(Args, 'name');
  if key <> '' then
  begin
    Result := EndpointDetail(key, False, found);
    IsError := not found;
    Exit;
  end;
  a := LoadEndpoints(Store.Settings);
  try
    Result := EndpointsText(a, ArgStr(Args, 'site'));
  finally
    FreeEndpoints(a);
  end;
  if ArgStr(Args, 'changes') = 'true' then   {noi18n}
    Result := Result + LineEnding + ChangesText('', 50);
end;

initialization
  McpRegister('endpoints', 'Endpoint inventory (agents)',
    'Máy trạm đã cài agent tNetKit gửi báo cáo kiểm kê: tên máy, chi nhánh, IP, hệ điều hành, lần báo cáo cuối, tình trạng (ổ sắp đầy, bản vá cũ, diệt virus / tường lửa tắt, mất liên lạc). name = xem chi tiết một máy (phần cứng, phần mềm, bản vá, thay đổi gần đây). Chỉ đọc.',  {noi18n}
    '{"type":"object","properties":{"name":{"type":"string"},"site":{"type":"string"},"changes":{"type":"string","enum":["true","false"]}}}',  {noi18n}
    True, @TEndpoints);

end.
