{ tNetKit – dòng lệnh & MCP cho tốc độ Internet theo lịch (--speedtest, --speed-history, --speed-report, --speed-schedule,
  --speed-run-due) và đối chiếu lỗ hổng đã công bố (--cve, --cve-set, --cve-identify, --cve-list, --cve-all, --cve-remove,
  --cve-auto, --nvd-key). Công cụ MCP chỉ đọc: internet_speed, known_vulnerabilities. PubAgentTick: lịch đo + tự kiểm tra CVE
  cho --agent. Không phụ thuộc LCL. }
unit tnk_pubcli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_types;

function PubCliMode: Boolean;
function RunPubCli: Integer;
procedure PubHelp;
{ gọi trong vòng --agent (~mỗi phút): đo tốc độ theo lịch, tự kiểm tra CVE hằng ngày (cả hai PRO); gửi cảnh báo }
procedure PubAgentTick(Emit: TEmitProc);

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_model, tnk_mcp, tnk_report, tnk_pro, tnk_watch, tnk_speed, tnk_cve;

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

{ giá trị sau cờ, bỏ qua nếu là cờ khác }
function OptArg(const Name: string): string;
begin
  Result := OptVal(Name);
  if StartsStr('--', Result) then
    Result := '';
end;

type
  TOut = class
    procedure Say(const S: string);
  end;

procedure TOut.Say(const S: string);
begin
  WriteLn(S);
end;

var
  GOut: TOut;

function PubCliMode: Boolean;
begin
  Result := HasOpt('--speedtest') or HasOpt('--speed-history') or HasOpt('--speed-report') or HasOpt('--speed-schedule') or
    HasOpt('--speed-run-due') or HasOpt('--cve') or HasOpt('--cve-set') or HasOpt('--cve-identify') or HasOpt('--cve-list') or
    HasOpt('--cve-all') or HasOpt('--cve-remove') or HasOpt('--cve-auto') or HasOpt('--nvd-key');  {noi18n}
end;

procedure PubHelp;
begin
  WriteLn;
  WriteLn(_('Tốc độ Internet & lỗ hổng đã công bố:'));
  WriteLn('  --speedtest [--server URL] [--plan 100/50] [--streams 4] [--seconds 10] [--json] [--no-save]');  {noi18n}
  WriteLn('                                            ' + _('đo tải xuống / tải lên / trễ khi có tải (HTTP nhiều luồng); --plan lưu gói cước Mb/s; mã 6 = dưới ngưỡng'));  {noi18n}
  WriteLn('  --speed-history [--days 30] [--json]      ' + _('lịch sử đo, % đạt gói cước theo khung giờ'));  {noi18n}
  WriteLn('  --speed-report <file.html> [--days 30] [--clean]   ' + _('báo cáo gửi nhà mạng (in PDF từ trình duyệt)'));  {noi18n}
  WriteLn('  --speed-schedule [--every 3] [--peak on|off]   ' + _('lịch đo mỗi N giờ + mỗi giờ khung 19–23h (PRO); --every 0 = tắt'));  {noi18n}
  WriteLn('  --speed-run-due                           ' + _('đo nếu đến lịch (Task Scheduler / cron gọi)'));  {noi18n}
  WriteLn('  --cve <cpe | ip | khoá thiết bị> [--refresh] [--json]   ' + _('đối chiếu CVE (NVD) + CISA KEV – chỉ dữ liệu công khai, không quét'));  {noi18n}
  WriteLn('  --cve-set <ip|khoá> (--cpe <cpe> | --maker x --model y [--firmware z] [--part h|o|a]) [--name x]');  {noi18n}
  WriteLn('                                            ' + _('khai báo hãng / sản phẩm / firmware của thiết bị'));  {noi18n}
  WriteLn('  --cve-identify <ip>                       ' + _('nhận diện chỉ đọc: SNMP sysDescr, UPnP, SSH, HTTP Server → CPE đề xuất'));  {noi18n}
  WriteLn('  --cve-list [--json] | --cve-remove <ip|khoá>   ' + _('danh sách thiết bị đã khai báo / xoá'));  {noi18n}
  WriteLn('  --cve-all [--refresh]                     ' + _('đối chiếu mọi thiết bị (PRO); mã 6 = có CVE KEV'));  {noi18n}
  WriteLn('  --cve-auto on|off                         ' + _('tự kiểm tra hằng ngày + cảnh báo CVE KEV mới (PRO)'));  {noi18n}
  WriteLn('  --nvd-key - | clear                       ' + _('khoá API NVD (đọc từ đầu vào chuẩn, lưu cục bộ, không ghi nhật ký)'));  {noi18n}
end;

{ ---------------------------------------------------------------- tốc độ Internet }

function LoadSpeedCfg: TSpeedCfg;
begin
  Result := TSpeedCfg.Create;
  Result.Load(SpeedCfgFile);
end;

function CmdSpeedtest: Integer;
var
  c: TSpeedCfg;
  m: TSpeedMeter;
  r: TSpeedResult;
  d, u: Double;
  srv: string;
  o: TJSONObject;
begin
  c := LoadSpeedCfg;
  try
    if OptArg('--plan') <> '' then  {noi18n}
    begin
      if not ParsePlan(OptArg('--plan'), d, u) then  {noi18n}
      begin
        WriteLn(Format(_('Gói cước không hợp lệ: %s (VD 100/50)'), [OptArg('--plan')]));  {noi18n}
        Exit(1);
      end;
      c.DownPlan := d;
      c.UpPlan := u;
      c.Save(SpeedCfgFile);
    end;
    srv := OptArg('--server');  {noi18n}
    if srv = '' then
      srv := c.ServerUrl;
    if not (StartsText('http://', srv) or StartsText('https://', srv)) then  {noi18n}
    begin
      WriteLn(_('Máy chủ đo phải là địa chỉ http:// hoặc https://'));
      Exit(1);
    end;
    AuditLog('speedtest', srv + ' (cli)');  {noi18n}
    m := TSpeedMeter.Create;
    try
      r := m.Run(srv, StrToIntDef(OptVal('--streams'), c.Streams), StrToIntDef(OptVal('--seconds'), c.Seconds),  {noi18n}
        TEmitProc(nil));
    finally
      m.Free;
    end;
    r.DownPlan := c.DownPlan;
    r.UpPlan := c.UpPlan;
    r.Via := 'cli';  {noi18n}
    if not HasOpt('--no-save') and ((r.DownMbps >= 0) or (r.UpMbps >= 0)) then  {noi18n}
      SpeedAppend(r);
    if HasOpt('--json') then  {noi18n}
    begin
      o := SpeedToJson(r);
      try
        o.Add('ok', SpeedOk(r, c.OkPct));
        o.Add('okPct', c.OkPct);
        WriteLn(o.FormatJSON);
      finally
        o.Free;
      end;
    end
    else
      WriteLn(SpeedResultText(r, c.OkPct));
    if (r.DownMbps < 0) and (r.UpMbps < 0) then
      Exit(1);
    if (c.DownPlan > 0) and not SpeedOk(r, c.OkPct) then
      Exit(6);
    Result := 0;
  finally
    c.Free;
  end;
end;

function SpeedResults(Days: Integer): TSpeedResults;
begin
  if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
    Result := DemoSpeed
  else
    Result := SpeedLoad(Days);
end;

function CmdSpeedHistory: Integer;
var
  c: TSpeedCfg;
  a: TSpeedResults;
  i, days: Integer;
  arr: TJSONArray;
begin
  days := StrToIntDef(OptVal('--days'), 30);  {noi18n}
  c := LoadSpeedCfg;
  try
    if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
      DemoSpeedCfg(c);
    a := SpeedResults(days);
    if HasOpt('--json') then  {noi18n}
    begin
      arr := TJSONArray.Create;
      try
        for i := 0 to High(a) do
          arr.Add(SpeedToJson(a[i]));
        WriteLn(arr.FormatJSON);
      finally
        arr.Free;
      end;
      Exit(0);
    end;
    if Length(a) = 0 then
    begin
      WriteLn(_('Chưa có lần đo nào. Đo: --speedtest --plan <xuống>/<lên>'));
      Exit(0);
    end;
    for i := Max(0, High(a) - 19) to High(a) do
      WriteLn(Format('%s  %-12s %-12s %-8s %-8s %s', [FormatDateTime('dd"/"mm hh:nn', a[i].When), MbpsText(a[i].DownMbps),  {noi18n}
        MbpsText(a[i].UpMbps), MsText(a[i].IdleMs), MsText(Max(a[i].LoadDownMs, a[i].LoadUpMs)),
        IfThen(a[i].Err <> '', a[i].Err, IfThen((a[i].DownPlan > 0) and not SpeedOk(a[i], c.OkPct), _('dưới ngưỡng'), ''))]));
    WriteLn;
    Write(SpeedSummaryText(a, c));
    Result := 0;
  finally
    c.Free;
  end;
end;

function CmdSpeedReport: Integer;
var
  c: TSpeedCfg;
  a: TSpeedResults;
  f: string;
  days: Integer;
  clean: Boolean;
begin
  f := OptArg('--speed-report');  {noi18n}
  if f = '' then
  begin
    WriteLn(_('Thiếu tên tệp: --speed-report <file.html>'));
    Exit(1);
  end;
  days := StrToIntDef(OptVal('--days'), 30);  {noi18n}
  clean := HasOpt('--clean');  {noi18n}
  if clean and not ProAllowed(pfCleanReport) then
  begin
    WriteLn(ProLockedMsg(pfCleanReport));
    clean := False;
  end;
  c := LoadSpeedCfg;
  try
    if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
      DemoSpeedCfg(c);
    a := SpeedResults(days);
    WriteText(f, ReportHtml(SpeedReportDoc(a, c, days, clean, Store.Settings.ReportOrg, Store.Settings.ReportAuthor)));
    WriteLn(_('Đã ghi báo cáo: ') + f);
    Result := 0;
  finally
    c.Free;
  end;
end;

function CmdSpeedSchedule: Integer;
var
  c: TSpeedCfg;
begin
  c := LoadSpeedCfg;
  try
    if OptVal('--every') <> '' then  {noi18n}
      c.EveryHours := EnsureRange(StrToIntDef(OptVal('--every'), 0), 0, 168);  {noi18n}
    if OptVal('--peak') <> '' then  {noi18n}
      c.PeakHourly := SameText(OptVal('--peak'), 'on');  {noi18n}
    if HasOpt('--every') or HasOpt('--peak') then  {noi18n}
    begin
      if ((c.EveryHours > 0) or c.PeakHourly) and not ProAllowed(pfSpeedSched) then
      begin
        WriteLn(ProLockedMsg(pfSpeedSched));
        Exit(4);
      end;
      c.Save(SpeedCfgFile);
      AuditLog('speed-schedule', Format('every=%d peak=%s', [c.EveryHours, BoolToStr(c.PeakHourly, True)]));  {noi18n}
    end;
    if (c.EveryHours = 0) and not c.PeakHourly then
      WriteLn(_('Lịch đo: tắt.'))
    else
      WriteLn(_('Lịch đo: ') + IfThen(c.EveryHours > 0, Format(_('mỗi %d giờ'), [c.EveryHours]), '') +
        IfThen(c.PeakHourly, IfThen(c.EveryHours > 0, ' + ') + _('mỗi giờ 19–23h'), '') + '. ' +
        _('Chạy nền: tNetKit đang mở, --agent, hoặc Task Scheduler / cron gọi --speed-run-due mỗi giờ.'));
    if c.LastRun > 0 then
      WriteLn(_('Lần đo theo lịch gần nhất: ') + FormatDateTime('dd"/"mm"/"yyyy hh:nn', c.LastRun));
    WriteLn(Format(_('Gói cước: %s / %s · ngưỡng %d%% · máy chủ %s'), [MbpsText(c.DownPlan), MbpsText(c.UpPlan), c.OkPct, c.ServerUrl]));
    Result := 0;
  finally
    c.Free;
  end;
end;

function CmdSpeedRunDue: Integer;
var
  r: TSpeedResult;
  al: TAlertArray;
  err: string;
  c: TSpeedCfg;
begin
  if not ProAllowed(pfSpeedSched) then
  begin
    WriteLn(ProLockedMsg(pfSpeedSched));
    Exit(4);
  end;
  if not RunDueSpeed(Now, r, al, nil) then
  begin
    WriteLn(_('Chưa đến lịch đo.'));
    Exit(0);
  end;
  c := LoadSpeedCfg;
  try
    WriteLn(SpeedResultText(r, c.OkPct));
  finally
    c.Free;
  end;
  if Length(al) > 0 then
    SendAlerts(al, _('Tốc độ Internet'), Store.Settings, err);
  Result := 0;
end;

{ ---------------------------------------------------------------- lỗ hổng đã công bố }

function LoadCveBook: TCveBook;
begin
  Result := TCveBook.Create;
  Result.Load(CveFile);
  if (Result.Count = 0) and (GetEnvironmentVariable('TNK_DEMO') <> '') then  {noi18n}
    DemoCveBook(Result);
end;

procedure SaveCveBook(B: TCveBook);
begin
  if GetEnvironmentVariable('TNK_DEMO') = '' then  {noi18n}
    B.Save(CveFile);
end;

{ thiết bị theo IP / khoá trong Kho thiết bị → khoá, IP, tên }
procedure ResolveDev(const S: string; out Key, Ip, Name: string);
var
  i: Integer;
  k: TKnown;
  a: TIPv4;
begin
  Key := '';
  Ip := '';
  Name := '';
  k := Store.FindKnown(S);
  if k = nil then
    for i := 0 to Store.KnownCount - 1 do
      if Store.KnownAt(i).LastIp = S then
      begin
        k := Store.KnownAt(i);
        Break;
      end;
  if k <> nil then
  begin
    Key := k.Key;
    Ip := k.LastIp;
    Name := IfThen(k.Name <> '', k.Name, k.LastName);
  end
  else if StrToIp(S, a) then
  begin
    Key := 'ip:' + S;  {noi18n}
    Ip := S;
  end
  else
    Key := S;
end;

function CmdCveSet: Integer;
var
  b: TCveBook;
  d: TCveDev;
  key, ip, nm, cpe: string;
begin
  ResolveDev(OptArg('--cve-set'), key, ip, nm);  {noi18n}
  if key = '' then
  begin
    WriteLn(_('Thiếu thiết bị: --cve-set <ip|khoá>'));
    Exit(1);
  end;
  cpe := OptArg('--cpe');  {noi18n}
  if (cpe <> '') and not ValidCpe(cpe) then
  begin
    WriteLn(_('Tên CPE không hợp lệ (dạng cpe:2.3:h|o|a:hãng:sản phẩm:phiên bản:…).'));
    Exit(1);
  end;
  if (cpe = '') and ((OptArg('--maker') = '') or (OptArg('--model') = '')) then  {noi18n}
  begin
    WriteLn(_('Cần --cpe hoặc --maker + --model.'));
    Exit(1);
  end;
  b := LoadCveBook;
  try
    d := b.Find(key);
    if d = nil then
      d := b.Add(key);
    d.Ip := ip;
    if OptArg('--name') <> '' then  {noi18n}
      d.Name := OptArg('--name')  {noi18n}
    else if nm <> '' then
      d.Name := nm;
    if cpe <> '' then
    begin
      d.Cpe := cpe;
      ParseCpe(cpe, d.Part, d.Vendor, d.Product, d.Version);
    end
    else
    begin
      d.Cpe := '';
      d.Vendor := OptArg('--maker');  {noi18n}
      d.Product := OptArg('--model');  {noi18n}
      d.Version := OptArg('--firmware');  {noi18n}
      d.Part := IfThen(OptArg('--part') <> '', OptArg('--part'), 'h');  {noi18n}
    end;
    d.Source := 'manual';  {noi18n}
    d.Checked := 0;
    d.Items := nil;
    SaveCveBook(b);
    WriteLn(Format(_('Đã lưu: %s → %s'), [d.Title, d.EffCpe]));
    Result := 0;
  finally
    b.Free;
  end;
end;

function CmdCveIdentify: Integer;
var
  ip, ev, src, pt, v, p, ver, err, key, nm, ip2: string;
  b: TCveBook;
  d: TCveDev;
begin
  ip := OptArg('--cve-identify');  {noi18n}
  if not CheckScope(ip, Store.Settings, err) then
  begin
    WriteLn(err);
    Exit(3);
  end;
  if not IdentifyDevice(ip, ev, src, pt, v, p, ver, err) then
  begin
    if ev <> '' then
      WriteLn(ev);
    WriteLn(err);
    Exit(1);
  end;
  WriteLn(ev);
  ResolveDev(ip, key, ip2, nm);
  b := LoadCveBook;
  try
    d := b.Find(key);
    if d = nil then
      d := b.Add(key);
    d.Ip := ip;
    if nm <> '' then
      d.Name := nm;
    d.Part := pt;
    d.Vendor := v;
    d.Product := p;
    d.Version := ver;
    d.Cpe := '';
    d.Source := src;
    d.Evidence := ev;
    SaveCveBook(b);
    WriteLn(Format(_('CPE đề xuất (%s): %s'), [src, d.EffCpe]));
    if ver = '' then
      WriteLn(_('Chưa biết phiên bản firmware – thêm bằng --cve-set … --firmware x để kết quả chính xác hơn.'));
  finally
    b.Free;
  end;
  Result := 0;
end;

function PrintDev(D: TCveDev): Integer;
var
  o: TJSONObject;
begin
  if HasOpt('--json') then  {noi18n}
  begin
    o := CveDevJson(D);
    try
      WriteLn(o.FormatJSON);
    finally
      o.Free;
    end;
  end
  else
    Write(CveDevText(D));
  Result := IfThen(D.KevCount > 0, 6, 0);
end;

function CmdCve: Integer;
var
  q, err, kerr: string;
  b: TCveBook;
  d: TCveDev;
  tmp: TCveDev;
  kev, nk: TStringList;
  al: TAlertArray;
begin
  q := OptArg('--cve');  {noi18n}
  if q = '' then
  begin
    WriteLn(_('Thiếu đích: --cve <cpe | ip | khoá thiết bị>'));
    Exit(1);
  end;
  b := LoadCveBook;
  kev := TStringList.Create;
  nk := TStringList.Create;
  try
    AuditLog('cve', q);  {noi18n}
    if not LoadKev(kev, HasOpt('--refresh'), kerr) and (kerr <> '') then  {noi18n}
      WriteLn(kerr);
    d := b.Find(q);
    if (d = nil) and StartsText('cpe:', q) then  {noi18n}
    begin
      // tra thẳng một CPE (không lưu vào sổ)
      tmp := TCveDev.Create;
      try
        tmp.Name := q;
        tmp.Cpe := q;
        if not CheckCveDev(tmp, b, HasOpt('--refresh'), kev, nil, err) then  {noi18n}
        begin
          WriteLn(err);
          Exit(1);
        end;
        Exit(PrintDev(tmp));
      finally
        tmp.Free;
      end;
    end;
    if d = nil then
    begin
      WriteLn(Format(_('%s chưa khai báo hãng / sản phẩm. Dùng --cve-identify <ip> hoặc --cve-set <ip> --maker x --model y.'), [q]));
      Exit(1);
    end;
    if not CheckCveDev(d, b, HasOpt('--refresh'), kev, nk, err) then  {noi18n}
    begin
      SaveCveBook(b);
      WriteLn(err);
      Exit(1);
    end;
    SaveCveBook(b);
    if nk.Count > 0 then
    begin
      al := CveAlertsFor(d, nk);
      SendAlerts(al, _('Lỗ hổng đã công bố'), Store.Settings, err);
    end;
    Result := PrintDev(d);
  finally
    nk.Free;
    kev.Free;
    b.Free;
  end;
end;

function CmdCveList: Integer;
var
  b: TCveBook;
  arr: TJSONArray;
  i: Integer;
begin
  b := LoadCveBook;
  try
    if HasOpt('--json') then  {noi18n}
    begin
      arr := TJSONArray.Create;
      try
        for i := 0 to b.Count - 1 do
          arr.Add(CveDevJson(b.Dev(i), 10));
        WriteLn(arr.FormatJSON);
      finally
        arr.Free;
      end;
    end
    else
    begin
      Write(CveBookText(b));
      WriteLn(Format(_('Nhớ đệm NVD: %d ngày · khoá API: %s · tự kiểm tra hằng ngày: %s'), [b.CacheDays,
        IfThen(b.ApiKeyEnc <> '', _('có'), _('không')), IfThen(b.Auto, _('bật'), _('tắt'))]));
    end;
    Result := 0;
  finally
    b.Free;
  end;
end;

function CmdCveAll: Integer;
var
  b: TCveBook;
  kev, nk: TStringList;
  i, j, kevN: Integer;
  err, kerr: string;
  al, all: TAlertArray;
begin
  if not ProAllowed(pfCveWatch) then
  begin
    WriteLn(ProLockedMsg(pfCveWatch));
    Exit(4);
  end;
  b := LoadCveBook;
  kev := TStringList.Create;
  nk := TStringList.Create;
  all := nil;
  kevN := 0;
  try
    AuditLog('cve', 'all ' + IntToStr(b.Count));  {noi18n}
    if not LoadKev(kev, HasOpt('--refresh'), kerr) and (kerr <> '') then  {noi18n}
      WriteLn(kerr);
    for i := 0 to b.Count - 1 do
    begin
      nk.Clear;
      if CheckCveDev(b.Dev(i), b, HasOpt('--refresh'), kev, nk, err) then  {noi18n}
      begin
        al := CveAlertsFor(b.Dev(i), nk);
        for j := 0 to High(al) do
        begin
          SetLength(all, Length(all) + 1);
          all[High(all)] := al[j];
        end;
        Inc(kevN, b.Dev(i).KevCount);
      end
      else
        WriteLn(b.Dev(i).Title + ': ' + err);
    end;
    SaveCveBook(b);
    Write(CveBookText(b));
    if Length(all) > 0 then
      SendAlerts(all, _('Lỗ hổng đã công bố'), Store.Settings, err);
    Result := IfThen(kevN > 0, 6, 0);
  finally
    nk.Free;
    kev.Free;
    b.Free;
  end;
end;

function CmdCveRemove: Integer;
var
  b: TCveBook;
  d: TCveDev;
begin
  b := LoadCveBook;
  try
    d := b.Find(OptArg('--cve-remove'));  {noi18n}
    if d = nil then
    begin
      WriteLn(_('Không thấy thiết bị trong danh sách đối chiếu.'));
      Exit(1);
    end;
    b.Remove(d);
    SaveCveBook(b);
    WriteLn(_('Đã xoá.'));
    Result := 0;
  finally
    b.Free;
  end;
end;

function CmdCveAuto: Integer;
var
  b: TCveBook;
  on_: Boolean;
begin
  on_ := SameText(OptArg('--cve-auto'), 'on');  {noi18n}
  if on_ and not ProAllowed(pfCveWatch) then
  begin
    WriteLn(ProLockedMsg(pfCveWatch));
    Exit(4);
  end;
  b := LoadCveBook;
  try
    b.Auto := on_;
    SaveCveBook(b);
    AuditLog('cve', 'auto=' + BoolToStr(on_, True));  {noi18n}
    WriteLn(IfThen(on_, _('Tự kiểm tra hằng ngày: bật (khi tNetKit đang mở hoặc --agent).'), _('Tự kiểm tra hằng ngày: tắt.')));
    Result := 0;
  finally
    b.Free;
  end;
end;

function CmdNvdKey: Integer;
var
  b: TCveBook;
  v, line: string;
begin
  v := OptArg('--nvd-key');  {noi18n}
  if v = '-' then
  begin
    line := '';
    if not EOF(Input) then
      ReadLn(line);
    v := Trim(line);
  end
  else if SameText(v, 'clear') then  {noi18n}
    v := ''
  else
  begin
    WriteLn(_('Nhập khoá qua đầu vào chuẩn để không lộ trong lịch sử lệnh: echo <khoá> | tNetKit-cli --nvd-key -'));
    Exit(1);
  end;
  b := LoadCveBook;
  try
    b.SetApiKey(v);
    SaveCveBook(b);
    WriteLn(IfThen(v <> '', _('Đã lưu khoá API NVD (cục bộ).'), _('Đã xoá khoá API NVD.')));
    Result := 0;
  finally
    b.Free;
  end;
end;

function RunPubCli: Integer;
begin
  Result := 0;
  if HasOpt('--speedtest') then  {noi18n}
    Result := CmdSpeedtest
  else if HasOpt('--speed-history') then  {noi18n}
    Result := CmdSpeedHistory
  else if HasOpt('--speed-report') then  {noi18n}
    Result := CmdSpeedReport
  else if HasOpt('--speed-schedule') then  {noi18n}
    Result := CmdSpeedSchedule
  else if HasOpt('--speed-run-due') then  {noi18n}
    Result := CmdSpeedRunDue
  else if HasOpt('--cve-set') then  {noi18n}
    Result := CmdCveSet
  else if HasOpt('--cve-identify') then  {noi18n}
    Result := CmdCveIdentify
  else if HasOpt('--cve-list') then  {noi18n}
    Result := CmdCveList
  else if HasOpt('--cve-all') then  {noi18n}
    Result := CmdCveAll
  else if HasOpt('--cve-remove') then  {noi18n}
    Result := CmdCveRemove
  else if HasOpt('--cve-auto') then  {noi18n}
    Result := CmdCveAuto
  else if HasOpt('--nvd-key') then  {noi18n}
    Result := CmdNvdKey
  else if HasOpt('--cve') then  {noi18n}
    Result := CmdCve;
end;

{ ---------------------------------------------------------------- chạy nền (--agent) }

var
  LastTick: QWord = 0;

procedure PubAgentTick(Emit: TEmitProc);
var
  r: TSpeedResult;
  al: TAlertArray;
  err: string;
  c: TSpeedCfg;
begin
  if (LastTick > 0) and (GetTickCount64 - LastTick < 60000) then
    Exit;
  LastTick := GetTickCount64;
  if RunDueSpeed(Now, r, al, nil) then
  begin
    c := LoadSpeedCfg;
    try
      if Assigned(Emit) then
        Emit(FormatDateTime('hh:nn', Now) + '  ' + _('Tốc độ Internet: ') + MbpsText(r.DownMbps) + ' / ' + MbpsText(r.UpMbps) +
          IfThen(r.Err <> '', ' – ' + r.Err, IfThen((r.DownPlan > 0) and not SpeedOk(r, c.OkPct), ' – ' + _('dưới ngưỡng'), '')));
    finally
      c.Free;
    end;
    if Length(al) > 0 then
      SendAlerts(al, _('Tốc độ Internet'), Store.Settings, err);
  end;
  if RunDueCve(Now, al, Emit) then
  begin
    if Assigned(Emit) then
      Emit(FormatDateTime('hh:nn', Now) + '  ' + _('Đã đối chiếu lỗ hổng đã công bố (hằng ngày).'));
    if Length(al) > 0 then
      SendAlerts(al, _('Lỗ hổng đã công bố'), Store.Settings, err);
  end;
end;

{ ---------------------------------------------------------------- MCP }

function TSpeedTool(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TSpeedCfg;
  a: TSpeedResults;
  m: TSpeedMeter;
  r: TSpeedResult;
begin
  IsError := False;
  c := LoadSpeedCfg;
  try
    if GetEnvironmentVariable('TNK_DEMO') <> '' then  {noi18n}
      DemoSpeedCfg(c);
    Result := '';
    if ArgBool(Args, 'run', False) then  {noi18n}
    begin
      AuditLog('speedtest', c.ServerUrl + ' (mcp)');  {noi18n}
      m := TSpeedMeter.Create;
      try
        r := m.Run(c.ServerUrl, c.Streams, EnsureRange(ArgInt(Args, 'seconds', 8), 3, 20), nil);  {noi18n}
      finally
        m.Free;
      end;
      r.DownPlan := c.DownPlan;
      r.UpPlan := c.UpPlan;
      r.Via := 'mcp';  {noi18n}
      if (r.DownMbps >= 0) or (r.UpMbps >= 0) then
        SpeedAppend(r);
      Result := _('Lần đo vừa chạy:') + LineEnding + SpeedResultText(r, c.OkPct) + LineEnding + LineEnding;
    end;
    a := SpeedResults(EnsureRange(ArgInt(Args, 'days', 30), 1, 365));  {noi18n}
    if Length(a) = 0 then
      Result := Result + _('Chưa có lần đo nào trong lịch sử.')
    else
    begin
      Result := Result + _('Lần đo gần nhất:') + LineEnding + SpeedResultText(a[High(a)], c.OkPct) + LineEnding + LineEnding +
        SpeedSummaryText(a, c);
    end;
  finally
    c.Free;
  end;
end;

function TCveTool(Args: TJSONObject; out IsError: Boolean): string;
var
  b: TCveBook;
  d, tmp: TCveDev;
  q, err: string;
  kev: TStringList;
begin
  IsError := False;
  b := LoadCveBook;
  try
    q := Trim(ArgStr(Args, 'device'));  {noi18n}
    if q = '' then
    begin
      Result := CveBookText(b);
      Exit;
    end;
    d := b.Find(q);
    if d <> nil then
      Exit(CveDevText(d, 40));
    if not StartsText('cpe:', q) then  {noi18n}
    begin
      IsError := True;
      Exit(Format(_('%s chưa khai báo hãng / sản phẩm. Dùng --cve-identify <ip> hoặc --cve-set <ip> --maker x --model y.'), [q]));
    end;
    // tra một CPE (đọc dữ liệu công khai NVD + KEV, không lưu)
    AuditLog('cve', q + ' (mcp)');  {noi18n}
    kev := TStringList.Create;
    tmp := TCveDev.Create;
    try
      LoadKev(kev, False, err);
      tmp.Name := q;
      tmp.Cpe := q;
      if not CheckCveDev(tmp, b, False, kev, nil, err) then
      begin
        IsError := True;
        Exit(err);
      end;
      Result := CveDevText(tmp, 40);
    finally
      tmp.Free;
      kev.Free;
    end;
  finally
    b.Free;
  end;
end;

initialization
  GOut := TOut.Create;
  McpRegister('internet_speed', 'Internet speed vs plan',
    'Tốc độ Internet so với gói cước: lần đo gần nhất (tải xuống / tải lên Mb/s, trễ khi rảnh và khi có tải – bufferbloat, RPM) + thống kê % đạt ngưỡng (mặc định 80% gói cước, FCC MBA) theo khung giờ (cao điểm 19–23h) trong days ngày (mặc định 30). run=true: chạy một lần đo HTTP nhiều luồng ngay (seconds 3–20 mỗi chiều) rồi lưu vào lịch sử.',  {noi18n}
    '{"type":"object","properties":{"run":{"type":"boolean","default":false},"seconds":{"type":"integer","default":8,"minimum":3,"maximum":20},"days":{"type":"integer","default":30}}}', True, @TSpeedTool);  {noi18n}
  McpRegister('known_vulnerabilities', 'Known vulnerabilities (CVE)',
    'Lỗ hổng đã công bố (CVE – NVD) cho thiết bị đã khai báo hãng / sản phẩm / firmware (CPE 2.3): số CVE theo mức CVSS, CVE đang bị khai thác (CISA KEV), ngày công bố, khuyến nghị (cập nhật firmware / thay thiết bị hết hỗ trợ). Không có device: danh sách mọi thiết bị đã đối chiếu. device=<ip | khoá | cpe:2.3:…>; CPE chưa khai báo thì tra NVD trực tiếp. Chỉ đối chiếu dữ liệu công khai – không quét, không khai thác.',  {noi18n}
    '{"type":"object","properties":{"device":{"type":"string","description":"IP, khoá thiết bị hoặc cpe:2.3:…"}}}', True, @TCveTool);  {noi18n}

finalization
  GOut.Free;

end.
