{ tNetKit – dòng lệnh & MCP cho 2 công cụ chẩn đoán: Kiểm tra email tên miền (tnk_mailcheck) và Lệch giờ & NTP (tnk_ntp).
  Cờ mới không trùng cờ của tnk_cli / tnk_clitools / tnk_opscli / tnk_fieldcli / tnk_hostcli.
  Mã thoát: 0 ổn · 1 lỗi (tên miền không tra được) · 2 sai tham số · 3 ngoài phạm vi · 4 PRO đang khoá · 6 có mục cần xử lý. Không LCL. }
unit tnk_diagcli;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

function DiagCliMode: Boolean;
function RunDiagCli: Integer;
procedure DiagHelp;

implementation

uses
  StrUtils, Math, fpjson, tnk_sys, tnk_i18n, tnk_net, tnk_scan, tnk_model, tnk_jobs, tnk_mcp, tnk_watch, tnk_pro,
  tnk_mailcheck, tnk_ntp;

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

{ giá trị ngay sau cờ, '' nếu sau đó là cờ khác / hết tham số }
function ValAfter(const Name: string): string;
begin
  Result := OptVal(Name);
  if AnsiStartsStr('--', Result) then
    Result := '';
end;

function Demo: Boolean;
begin
  Result := GetEnvironmentVariable('TNK_DEMO') <> '';  {noi18n}
end;

function DiagCliMode: Boolean;
begin
  Result := HasOpt('--email-check') or HasOpt('--ntp');
end;

procedure DiagHelp;
begin
  WriteLn;
  WriteLn(_('Email tên miền & lệch giờ:'));
  WriteLn('  --email-check <tên miền|email> [--dkim <selector,…>] [--server <ip[:cổng]>] [--json]');  {noi18n}
  WriteLn('                                            ' + _('MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI – điểm & cách sửa (mã 6 = cần sửa)'));  {noi18n}
  WriteLn('  --ntp [<đích,…>] [--ntp-ref <nguồn,…>] [--ntp-port 123] [--threshold <giây>] [--ntp-devices]');  {noi18n}
  WriteLn('        [--ntp-watch] [--alert] [--json]   ' + _('đo lệch giờ máy này & thiết bị (NTP, RFC 5905); --ntp-devices = thiết bị trong lần quét gần nhất'));  {noi18n}
end;

{ ---------------------------------------------------------------- email }

function CmdEmail: Integer;
var
  c: TMailCheck;
  d: string;
begin
  d := ValAfter('--email-check');
  if Demo then
    c := DemoMailCheck
  else
  begin
    if MailDomainOf(d) = '' then
    begin
      WriteLn(StdErr, _('Cách dùng: --email-check <tên miền|địa chỉ email> [--dkim <selector>]'));
      Exit(2);
    end;
    c := MailCheck(d, OptVal('--dkim'), OptVal('--server'));
  end;
  if HasOpt('--json') then
    WriteLn(MailJson(c))
  else
    Write(MailText(c));
  if not c.Ok then
    Exit(1);
  if MailWorst(c) >= 2 then
    Result := 6
  else
    Result := 0;
end;

{ ---------------------------------------------------------------- NTP }

{ IP của thiết bị trong lần quét gần nhất (đang bật) – "dải" dạng danh sách phẩy }
function LastScanIps(out Info: string): string;
var
  devs: TDeviceArray;
  t: string;
  w: TDateTime;
  i: Integer;
begin
  Result := '';
  Info := '';
  devs := LoadLastScan('', t, w);
  if devs = nil then
    Exit;
  try
    for i := 0 to High(devs) do
      if devs[i].Alive and (i < NTP_SWEEP_MAX) then
        Result := Result + IfThen(Result <> '', ',', '') + IpToStr(devs[i].Ip);
    Info := Format(_('Lần quét %s (%s): %d thiết bị'), [t, FormatDateTime('dd"/"mm hh:nn', w), Length(devs)]);  {noi18n}
  finally
    FreeDevices(devs);
  end;
end;

function CmdNtp: Integer;
var
  cfg: TNtpCfg;
  run: TNtpRun;
  targets, refs, blocked, err, info, sip: string;
  port: Integer;
  thr: Double;
  al: TAlertArray;
begin
  Result := 0;
  cfg := TNtpCfg.Create;
  try
    if not Demo then
      cfg.Load(NtpFile);
    targets := ValAfter('--ntp');
    if HasOpt('--ntp-watch') then
      targets := Trim(targets + IfThen((targets <> '') and (cfg.Targets <> ''), ',', '') + cfg.Targets);
    if HasOpt('--ntp-devices') then
    begin
      sip := LastScanIps(info);
      if sip = '' then
        WriteLn(StdErr, _('Chưa có lần quét nào được lưu.'))
      else
      begin
        WriteLn(info);
        targets := targets + IfThen(targets <> '', ',', '') + sip;
      end;
    end;
    refs := OptVal('--ntp-ref', cfg.Refs);
    port := EnsureRange(StrToIntDef(OptVal('--ntp-port'), cfg.Port), 1, 65535);
    thr := StrToFloatDef(StringReplace(OptVal('--threshold'), ',', '.', []), cfg.Threshold, DefaultFormatSettings);
    if thr <= 0 then
      thr := NTP_DEF_THRESHOLD;
    if Demo then
      run := DemoNtpRun
    else
    begin
      run := NtpRunCheck(refs, targets, port, thr, 'cli', blocked, err);
      if blocked <> '' then
      begin
        WriteLn(StdErr, err);
        Exit(3);
      end;
      if err <> '' then
        WriteLn(StdErr, err);
    end;
    if HasOpt('--json') then
      WriteLn(NtpRunJson(run))
    else
      Write(NtpRunText(run));
    if HasOpt('--alert') then
    begin
      al := BuildNtpAlerts(cfg, run);
      if Length(al) > 0 then
        if not SendAlerts(al, _('Lệch giờ & NTP'), Store.Settings, err) then
        begin
          WriteLn(StdErr, err);
          if not ProAllowed(pfAlerts) then
            Result := 4;
        end;
    end;
    if not Demo then
    begin
      cfg.Last := run;
      cfg.Save(NtpFile);
    end;
    if (Result = 0) and (NtpWorst(run) >= 2) then
      Result := 6;
  finally
    cfg.Free;
  end;
end;

function RunDiagCli: Integer;
begin
  if HasOpt('--email-check') then
    Result := CmdEmail
  else
    Result := CmdNtp;
end;

{ ---------------------------------------------------------------- MCP (chỉ đọc) }

function TEmail(Args: TJSONObject; out IsError: Boolean): string;
var
  c: TMailCheck;
begin
  IsError := MailDomainOf(ArgStr(Args, 'domain')) = '';
  if IsError then
    Exit('domain?');
  c := MailCheck(ArgStr(Args, 'domain'), ArgStr(Args, 'dkim_selector'), '');
  IsError := not c.Ok;
  Result := MailText(c);
end;

function TNtp(Args: TJSONObject; out IsError: Boolean): string;
var
  cfg: TNtpCfg;
  run: TNtpRun;
  t, refs, blocked, err, info, sip: string;
begin
  IsError := False;
  cfg := TNtpCfg.Create;
  try
    cfg.Load(NtpFile);
    t := ArgStr(Args, 'targets');
    if (Args <> nil) and Args.Get('from_last_scan', False) then
    begin
      sip := LastScanIps(info);
      if sip <> '' then
        t := t + IfThen(t <> '', ',', '') + sip;
    end;
    refs := ArgStr(Args, 'references', cfg.Refs);
    run := NtpRunCheck(refs, t, cfg.Port, ArgInt(Args, 'threshold_s', Round(cfg.Threshold)), 'mcp', blocked, err);
    if blocked <> '' then
    begin
      IsError := True;
      Exit(err);
    end;
    Result := IfThen(info <> '', info + LineEnding, '') + NtpRunText(run) + IfThen(err <> '', LineEnding + err, '');
  finally
    cfg.Free;
  end;
end;

initialization
  McpRegister('email_domain_check', 'Email domain check (MX, SPF, DKIM, DMARC, MTA-STS)',
    'Kiểm tra cấu hình email của một tên miền theo chuẩn: MX (RFC 5321/7505), SPF (RFC 7208: một bản ghi, ≤ 10 lần tra DNS, void ≤ 2, all), DKIM (RFC 6376/8301: selector người nhập + phổ biến, độ dài khoá), DMARC (RFC 7489), MTA-STS (RFC 8461), TLS-RPT (RFC 8460), BIMI. Trả điểm, mức từng mục và bản ghi gợi ý. domain có thể là địa chỉ email.',  {noi18n}
    '{"type":"object","properties":{"domain":{"type":"string"},"dkim_selector":{"type":"string"}},"required":["domain"]}',  {noi18n}
    True, @TEmail);
  McpRegister('ntp_check', 'Clock skew & NTP check',
    'Đo lệch giờ bằng NTP (RFC 5905, UDP 123): máy này so với nguồn tham chiếu công cộng (references, mặc định pool.ntp.org, time.cloudflare.com) và các đích (targets: IP / tên / dải nội bộ theo phạm vi cho phép; from_last_scan = thiết bị trong lần quét gần nhất). Trả offset, delay, stratum, refid, leap, root dispersion, mức theo ngưỡng (128 ms RFC 5905 · 30 s TOTP · 5 phút Kerberos).',  {noi18n}
    '{"type":"object","properties":{"targets":{"type":"string"},"references":{"type":"string"},"from_last_scan":{"type":"boolean","default":false},"threshold_s":{"type":"integer","default":30}}}',  {noi18n}
    True, @TNtp);

end.
