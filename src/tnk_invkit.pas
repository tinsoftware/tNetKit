{ tNetKit – bộ triển khai agent kiểm kê (`--inv-kit <thư mục>` hoặc nút "Bộ cài agent…" trong app):
    tNetKit-agent.exe            bản dòng lệnh (chép từ tNetKit-cli.exe) – chạy dịch vụ "tNetKit Agent"
    agent.json                   máy nhận · mã đăng ký · chi nhánh · chu kỳ (đọc khi chưa có registry / GPO)
    install-agent.ps1 / uninstall-agent.ps1   cài / gỡ bằng tay hoặc qua GPO Startup script, Intune, PDQ…
    tnetkit-agent.wxs + build-msi.sh / build-msi.cmd   dựng MSI (wixl trên Linux · WiX 3 trên Windows)
    gpo/tNetKit.admx + en-US / vi-VN *.adml   mẫu chính sách: Máy nhận, Mã đăng ký, Chi nhánh, Chu kỳ
    linux/install-agent.sh + tnetkit-agent.service   máy Linux (systemd)
    README.txt                   các bước triển khai
  Mọi tệp sinh từ mã (một nguồn) để bản phát hành, app và dòng lệnh luôn giống nhau. Không phụ thuộc LCL. }
unit tnk_invkit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  SVC_NAME = 'tNetKitAgent';             {noi18n}
  SVC_DISPLAY = 'tNetKit Agent';         {noi18n}
  AGENT_EXE = 'tNetKit-agent.exe';       {noi18n}
  { mã nâng cấp MSI cố định – đừng đổi (MSI mới thay MSI cũ dựa vào mã này) }
  MSI_UPGRADE_CODE = '6B1F0C5E-3B1C-4C1B-9B9E-6E0A9E2B7A11';   {noi18n}

function InstallPs1: string;
function UninstallPs1: string;
function WxsText(const Version: string): string;
function AdmxText: string;
function AdmlText(Vi: Boolean): string;
function SystemdUnit: string;
function LinuxInstallSh: string;
function KitReadme: string;
{ ghi cả bộ vào Dir; AgentExe = đường dẫn bản dòng lệnh để chép ('' = bỏ qua) }
function WriteAgentKit(const Dir, AgentExe, Server, Token, Site: string; Interval: Integer; out Err: string): Boolean;
{ bản dòng lệnh đi kèm (tNetKit-cli.exe / tnkcli) cạnh app, '' nếu không thấy }
function FindAgentExe: string;

implementation

uses
  StrUtils, fpjson, tnk_sys, tnk_brand, tnk_model;

function L(const A: array of string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(A) do
    Result := Result + A[i] + LineEnding;
end;

function InstallPs1: string;
begin
  Result := L([
    '# tNetKit Agent - install / update (run as Administrator, or as a GPO computer Startup script)',   {noi18n}
    '# Usage: powershell -ExecutionPolicy Bypass -File install-agent.ps1 -Server 192.168.1.10 -Token <token> [-Site HQ] [-Interval 240]',   {noi18n}
    '# Without parameters: values come from GPO (ADMX) or agent.json next to this script.',   {noi18n}
    'param([string]$Server = '''', [string]$Token = '''', [string]$Site = '''', [int]$Interval = 0)',   {noi18n}
    '$ErrorActionPreference = ''Stop''',   {noi18n}
    '$src = Join-Path $PSScriptRoot ''' + AGENT_EXE + '''',   {noi18n}
    'if (-not (Test-Path $src)) { throw "Missing $src" }',   {noi18n}
    '$dir = Join-Path $env:ProgramFiles ''tinsoftware\tNetKit Agent''',   {noi18n}
    '$exe = Join-Path $dir ''' + AGENT_EXE + '''',   {noi18n}
    '$svc = Get-Service -Name ''' + SVC_NAME + ''' -ErrorAction SilentlyContinue',   {noi18n}
    'if ($svc -and (Test-Path $exe) -and ((Get-FileHash $src).Hash -eq (Get-FileHash $exe).Hash) -and -not $Server -and -not $Token) {',   {noi18n}
    '  if ($svc.Status -ne ''Running'') { Start-Service ''' + SVC_NAME + ''' }; exit 0 }   # already up to date (GPO startup)',   {noi18n}
    'if ($svc) { Stop-Service ''' + SVC_NAME + ''' -Force -ErrorAction SilentlyContinue; Start-Sleep 2 }',   {noi18n}
    'New-Item -ItemType Directory -Force $dir | Out-Null',   {noi18n}
    'Copy-Item -Force $src $exe',   {noi18n}
    '# settings: HKLM\SOFTWARE\tinsoftware\tNetKit\Agent (GPO policy key wins if set)',   {noi18n}
    '$json = Join-Path $PSScriptRoot ''agent.json''',   {noi18n}
    'if (Test-Path $json) { $j = Get-Content $json -Raw | ConvertFrom-Json',   {noi18n}
    '  if (-not $Server) { $Server = $j.server }; if (-not $Token) { $Token = $j.token }',   {noi18n}
    '  if (-not $Site) { $Site = $j.site }; if (-not $Interval) { $Interval = [int]$j.interval } }',   {noi18n}
    '$key = ''HKLM:\SOFTWARE\tinsoftware\tNetKit\Agent''',   {noi18n}
    'New-Item -Force $key | Out-Null',   {noi18n}
    'if ($Server) { Set-ItemProperty $key Server $Server }',   {noi18n}
    'if ($Token) { Set-ItemProperty $key Token $Token }',   {noi18n}
    'if ($Site) { Set-ItemProperty $key Site $Site }',   {noi18n}
    'if ($Interval -gt 0) { Set-ItemProperty $key Interval $Interval -Type DWord }',   {noi18n}
    '# only SYSTEM and Administrators may read the token',   {noi18n}
    '$acl = Get-Acl $key; $acl.SetAccessRuleProtection($true, $false)',   {noi18n}
    'foreach ($id in ''S-1-5-18'', ''S-1-5-32-544'') { $sid = New-Object Security.Principal.SecurityIdentifier $id',   {noi18n}
    '  $acl.AddAccessRule((New-Object Security.AccessControl.RegistryAccessRule($sid, ''FullControl'', ''ContainerInherit'', ''None'', ''Allow''))) }',   {noi18n}
    'Set-Acl $key $acl',   {noi18n}
    'if (-not $svc) {',   {noi18n}
    '  New-Service -Name ''' + SVC_NAME + ''' -DisplayName ''' + SVC_DISPLAY + ''' -BinaryPathName ("`"$exe`" --inv-service") -StartupType Automatic `',   {noi18n}
    '    -Description ''tNetKit read-only inventory agent (hardware, OS, software, patches, protection) - tinsoftware'' | Out-Null',   {noi18n}
    '  sc.exe failure ''' + SVC_NAME + ''' reset= 86400 actions= restart/60000/restart/60000/restart/600000 | Out-Null }',   {noi18n}
    'Start-Service ''' + SVC_NAME + '''',   {noi18n}
    '& $exe --inv-push',   {noi18n}
    'Write-Host "tNetKit Agent installed: $exe"'   {noi18n}
  ]);
end;

function UninstallPs1: string;
begin
  Result := L([
    '# tNetKit Agent - uninstall (run as Administrator)',   {noi18n}
    '$ErrorActionPreference = ''SilentlyContinue''',   {noi18n}
    'Stop-Service ''' + SVC_NAME + ''' -Force',   {noi18n}
    'sc.exe delete ''' + SVC_NAME + ''' | Out-Null',   {noi18n}
    'Start-Sleep 2',   {noi18n}
    'Remove-Item -Recurse -Force (Join-Path $env:ProgramFiles ''tinsoftware\tNetKit Agent'')',   {noi18n}
    'Remove-Item -Recurse -Force ''HKLM:\SOFTWARE\tinsoftware\tNetKit\Agent''',   {noi18n}
    'Remove-Item -Recurse -Force (Join-Path $env:ProgramData ''tinsoftware\tNetKit Agent'')',   {noi18n}
    'Write-Host ''tNetKit Agent removed'''   {noi18n}
  ]);
end;

function MsiVersion(const V: string): string;
var
  p: TStringList;
  i: Integer;
begin
  p := TStringList.Create;
  try
    ExtractStrings(['.'], [], PChar(V), p);
    while p.Count < 3 do
      p.Add('0');
    Result := '';
    for i := 0 to 2 do
      Result := Result + IfThen(i > 0, '.', '') + IntToStr(StrToIntDef(p[i], 0));
  finally
    p.Free;
  end;
end;

function WxsText(const Version: string): string;
begin
  Result := L([
    '<?xml version="1.0" encoding="utf-8"?>',   {noi18n}
    '<!-- tNetKit Agent MSI. Build: wixl -a x64 -o tNetKit-agent.msi tnetkit-agent.wxs (Linux, msitools)',   {noi18n}
    '     or candle + light (WiX 3, Windows). Install: msiexec /i tNetKit-agent.msi SERVER=192.168.1.10 TOKEN=<token> SITE=HQ /qn',   {noi18n}
    '     With GPO Software Installation, set SERVER / TOKEN by the ADMX policy instead (gpo folder). -->',   {noi18n}
    '<Wix xmlns="http://schemas.microsoft.com/wix/2006/wi">',   {noi18n}
    '  <Product Id="*" Name="' + SVC_DISPLAY + '" Language="1033" Version="' + MsiVersion(Version) + '" Manufacturer="tinsoftware"',   {noi18n}
    '           UpgradeCode="' + MSI_UPGRADE_CODE + '">',   {noi18n}
    '    <Package InstallerVersion="200" Compressed="yes" InstallScope="perMachine" Description="tNetKit inventory agent"/>',   {noi18n}
    '    <MajorUpgrade DowngradeErrorMessage="A newer version of tNetKit Agent is already installed."/>',   {noi18n}
    '    <Media Id="1" Cabinet="agent.cab" EmbedCab="yes"/>',   {noi18n}
    '    <Property Id="OLDSERVER"><RegistrySearch Id="rsServer" Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Server" Type="raw" Win64="yes"/></Property>',   {noi18n}
    '    <Property Id="SERVER" Secure="yes"/>',   {noi18n}
    '    <CustomAction Id="KeepServer" Property="SERVER" Value="[OLDSERVER]"/>',   {noi18n}
    '    <Property Id="OLDTOKEN"><RegistrySearch Id="rsToken" Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Token" Type="raw" Win64="yes"/></Property>',   {noi18n}
    '    <Property Id="TOKEN" Secure="yes"/>',   {noi18n}
    '    <CustomAction Id="KeepToken" Property="TOKEN" Value="[OLDTOKEN]"/>',   {noi18n}
    '    <Property Id="OLDSITE"><RegistrySearch Id="rsSite" Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Site" Type="raw" Win64="yes"/></Property>',   {noi18n}
    '    <Property Id="SITE" Secure="yes"/>',   {noi18n}
    '    <CustomAction Id="KeepSite" Property="SITE" Value="[OLDSITE]"/>',   {noi18n}
    '    <Property Id="OLDINTERVAL"><RegistrySearch Id="rsInterval" Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Interval" Type="raw" Win64="yes"/></Property>',   {noi18n}
    '    <Property Id="INTERVAL" Secure="yes"/>',   {noi18n}
    '    <CustomAction Id="KeepInterval" Property="INTERVAL" Value="[OLDINTERVAL]"/>',   {noi18n}
    '    <!-- nâng cấp không truyền tham số: giữ giá trị đã cài -->',   {noi18n}
    '    <InstallExecuteSequence>',   {noi18n}
    '      <Custom Action="KeepServer" After="AppSearch">NOT SERVER AND OLDSERVER</Custom>',   {noi18n}
    '      <Custom Action="KeepToken" After="AppSearch">NOT TOKEN AND OLDTOKEN</Custom>',   {noi18n}
    '      <Custom Action="KeepSite" After="AppSearch">NOT SITE AND OLDSITE</Custom>',   {noi18n}
    '      <Custom Action="KeepInterval" After="AppSearch">NOT INTERVAL AND OLDINTERVAL</Custom>',   {noi18n}
    '    </InstallExecuteSequence>',   {noi18n}
    '    <Directory Id="TARGETDIR" Name="SourceDir">',   {noi18n}
    '      <Directory Id="ProgramFiles64Folder">',   {noi18n}
    '        <Directory Id="TSDIR" Name="tinsoftware">',   {noi18n}
    '          <Directory Id="INSTALLDIR" Name="tNetKit Agent">',   {noi18n}
    '            <Component Id="AgentExe" Guid="2C4E1E5A-7C55-4F4B-8E0B-3C2B6E9F1A01" Win64="yes">',   {noi18n}
    '              <File Id="AgentExeFile" Source="' + AGENT_EXE + '" Name="' + AGENT_EXE + '" KeyPath="yes"/>',   {noi18n}
    '              <ServiceInstall Id="AgentSvc" Name="' + SVC_NAME + '" DisplayName="' + SVC_DISPLAY + '"',   {noi18n}
    '                Description="tNetKit read-only inventory agent - tinsoftware" Type="ownProcess" Start="auto"',   {noi18n}
    '                ErrorControl="normal" Account="LocalSystem" Arguments="--inv-service"/>',   {noi18n}
    '              <ServiceControl Id="AgentSvcCtl" Name="' + SVC_NAME + '" Start="install" Stop="both" Remove="uninstall" Wait="yes"/>',   {noi18n}
    '            </Component>',   {noi18n}
    '            <Component Id="AgentConfig" Guid="2C4E1E5A-7C55-4F4B-8E0B-3C2B6E9F1A02" Win64="yes">',   {noi18n}
    '              <RegistryValue Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Server" Type="string" Value="[SERVER]" KeyPath="yes"/>',   {noi18n}
    '              <RegistryValue Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Token" Type="string" Value="[TOKEN]"/>',   {noi18n}
    '              <RegistryValue Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Site" Type="string" Value="[SITE]"/>',   {noi18n}
    '              <RegistryValue Root="HKLM" Key="SOFTWARE\tinsoftware\tNetKit\Agent" Name="Interval" Type="string" Value="[INTERVAL]"/>',   {noi18n}
    '            </Component>',   {noi18n}
    '          </Directory>',   {noi18n}
    '        </Directory>',   {noi18n}
    '      </Directory>',   {noi18n}
    '    </Directory>',   {noi18n}
    '    <Feature Id="Main" Level="1">',   {noi18n}
    '      <ComponentRef Id="AgentExe"/>',   {noi18n}
    '      <ComponentRef Id="AgentConfig"/>',   {noi18n}
    '    </Feature>',   {noi18n}
    '  </Product>',   {noi18n}
    '</Wix>'   {noi18n}
  ]);
end;

function AdmxText: string;
begin
  Result := L([
    '<?xml version="1.0" encoding="utf-8"?>',   {noi18n}
    '<!-- tNetKit Agent policy template. Copy tNetKit.admx to \\<domain>\SYSVOL\<domain>\Policies\PolicyDefinitions',   {noi18n}
    '     and the .adml files to the matching language folders (en-US, vi-VN). -->',   {noi18n}
    '<policyDefinitions xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"',   {noi18n}
    '  revision="1.0" schemaVersion="1.0" xmlns="http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions">',   {noi18n}
    '  <policyNamespaces>',   {noi18n}
    '    <target prefix="tnetkit" namespace="tinsoftware.Policies.tNetKit"/>',   {noi18n}
    '    <using prefix="windows" namespace="Microsoft.Policies.Windows"/>',   {noi18n}
    '  </policyNamespaces>',   {noi18n}
    '  <resources minRequiredRevision="1.0"/>',   {noi18n}
    '  <categories>',   {noi18n}
    '    <category name="tinsoftware" displayName="$(string.cat_tinsoftware)"/>',   {noi18n}
    '    <category name="tNetKitAgent" displayName="$(string.cat_agent)"><parentCategory ref="tinsoftware"/></category>',   {noi18n}
    '  </categories>',   {noi18n}
    '  <policies>',   {noi18n}
    '    <policy name="AgentServer" class="Machine" displayName="$(string.pol_agent)" explainText="$(string.pol_agent_help)"',   {noi18n}
    '      presentation="$(presentation.pres_agent)" key="SOFTWARE\Policies\tinsoftware\tNetKit\Agent">',   {noi18n}
    '      <parentCategory ref="tNetKitAgent"/>',   {noi18n}
    '      <supportedOn ref="windows:SUPPORTED_Windows_10_0"/>',   {noi18n}
    '      <elements>',   {noi18n}
    '        <text id="Server" valueName="Server" required="true"/>',   {noi18n}
    '        <text id="Token" valueName="Token" required="true"/>',   {noi18n}
    '        <text id="Site" valueName="Site"/>',   {noi18n}
    '        <decimal id="Interval" valueName="Interval" minValue="15" maxValue="10080"/>',   {noi18n}
    '      </elements>',   {noi18n}
    '    </policy>',   {noi18n}
    '  </policies>',   {noi18n}
    '</policyDefinitions>'   {noi18n}
  ]);
end;

function AdmlText(Vi: Boolean): string;
var
  catA, polN, help, lSrv, lTok, lSite, lInt: string;
begin
  if Vi then
  begin
    catA := 'tNetKit Agent (kiểm kê máy trạm)';   {noi18n}
    polN := 'Máy nhận kiểm kê tNetKit';   {noi18n}
    help := 'Agent tNetKit đọc thông tin phần cứng, hệ điều hành, phần mềm, bản vá, tình trạng bảo vệ của máy (chỉ đọc) ' +   {noi18n}
      'rồi gửi mã hoá về máy nhận tNetKit. Máy nhận: IP hoặc tên máy, có thể kèm cổng (mặc định 8770). ' +   {noi18n}
      'Mã đăng ký: lấy trong tNetKit › Kho thiết bị › Máy trạm › Cài đặt máy nhận. Chi nhánh: nhãn để nhóm máy. ' +   {noi18n}
      'Chu kỳ: số phút giữa hai lần gửi (15–10080, mặc định 240).';   {noi18n}
    lSrv := 'Máy nhận (IP / tên[:cổng])';   {noi18n}
    lTok := 'Mã đăng ký';   {noi18n}
    lSite := 'Chi nhánh';   {noi18n}
    lInt := 'Chu kỳ gửi (phút)';   {noi18n}
  end
  else
  begin
    catA := 'tNetKit Agent (endpoint inventory)';   {noi18n}
    polN := 'tNetKit inventory collector';   {noi18n}
    help := 'The tNetKit agent reads hardware, operating system, software, patches and protection status of this computer ' +   {noi18n}
      '(read-only) and sends it encrypted to a tNetKit collector. Collector: IP or host name, optionally with a port (default 8770). ' +   {noi18n}
      'Enrollment token: tNetKit › Inventory › Endpoints › Collector settings. Site: label used to group computers. ' +   {noi18n}
      'Interval: minutes between reports (15–10080, default 240).';   {noi18n}
    lSrv := 'Collector (IP / host[:port])';   {noi18n}
    lTok := 'Enrollment token';   {noi18n}
    lSite := 'Site';   {noi18n}
    lInt := 'Report interval (minutes)';   {noi18n}
  end;
  Result := L([
    '<?xml version="1.0" encoding="utf-8"?>',   {noi18n}
    '<policyDefinitionResources xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"',   {noi18n}
    '  revision="1.0" schemaVersion="1.0" xmlns="http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions">',   {noi18n}
    '  <displayName>tNetKit</displayName>',   {noi18n}
    '  <description>tNetKit Agent</description>',   {noi18n}
    '  <resources>',   {noi18n}
    '    <stringTable>',   {noi18n}
    '      <string id="cat_tinsoftware">tinsoftware</string>',   {noi18n}
    '      <string id="cat_agent">' + catA + '</string>',   {noi18n}
    '      <string id="pol_agent">' + polN + '</string>',   {noi18n}
    '      <string id="pol_agent_help">' + help + '</string>',   {noi18n}
    '    </stringTable>',   {noi18n}
    '    <presentationTable>',   {noi18n}
    '      <presentation id="pres_agent">',   {noi18n}
    '        <textBox refId="Server"><label>' + lSrv + '</label></textBox>',   {noi18n}
    '        <textBox refId="Token"><label>' + lTok + '</label></textBox>',   {noi18n}
    '        <textBox refId="Site"><label>' + lSite + '</label></textBox>',   {noi18n}
    '        <decimalTextBox refId="Interval" defaultValue="240">' + lInt + '</decimalTextBox>',   {noi18n}
    '      </presentation>',   {noi18n}
    '    </presentationTable>',   {noi18n}
    '  </resources>',   {noi18n}
    '</policyDefinitionResources>'   {noi18n}
  ]);
end;

function SystemdUnit: string;
begin
  Result := L([
    '[Unit]',   {noi18n}
    'Description=tNetKit Agent (read-only inventory) - tinsoftware',   {noi18n}
    'After=network-online.target',   {noi18n}
    'Wants=network-online.target',   {noi18n}
    '',
    '[Service]',   {noi18n}
    'ExecStart=/opt/tnetkit-agent/tnetkit-agent --inv-agent',   {noi18n}
    'Restart=always',   {noi18n}
    'RestartSec=60',   {noi18n}
    'NoNewPrivileges=yes',   {noi18n}
    'ProtectHome=read-only',   {noi18n}
    'PrivateTmp=yes',   {noi18n}
    '',
    '[Install]',   {noi18n}
    'WantedBy=multi-user.target'   {noi18n}
  ]);
end;

function LinuxInstallSh: string;
begin
  Result := L([
    '#!/bin/sh',   {noi18n}
    '# tNetKit Agent for Linux (systemd). Run as root next to the tnkcli binary built for Linux and agent.json.',   {noi18n}
    'set -e',   {noi18n}
    'cd "$(dirname "$0")"',   {noi18n}
    'BIN=${1:-./tnkcli}',   {noi18n}
    'install -d /opt/tnetkit-agent /etc/tnetkit',   {noi18n}
    'install -m 0755 "$BIN" /opt/tnetkit-agent/tnetkit-agent',   {noi18n}
    '[ -f ../agent.json ] && install -m 0600 ../agent.json /etc/tnetkit/agent.json',   {noi18n}
    'install -m 0644 tnetkit-agent.service /etc/systemd/system/tnetkit-agent.service',   {noi18n}
    'systemctl daemon-reload',   {noi18n}
    'systemctl enable --now tnetkit-agent',   {noi18n}
    '/opt/tnetkit-agent/tnetkit-agent --inv-push || true',   {noi18n}
    'echo "tNetKit Agent installed"'   {noi18n}
  ]);
end;

function KitReadme: string;
begin
  Result := L([
    'tNetKit Agent - bộ triển khai / deployment kit',   {noi18n}
    '==============================================',   {noi18n}
    '',
    'Agent chỉ ĐỌC thông tin máy (phần cứng, hệ điều hành, ổ đĩa, card mạng, phần mềm, bản vá, diệt virus / tường lửa /',   {noi18n}
    'BitLocker, nhóm quản trị, thư mục chia sẻ) rồi gửi MÃ HOÁ về máy nhận tNetKit. Không đọc tệp, lịch sử web, phím gõ,',   {noi18n}
    'màn hình hay mật khẩu. Hãy thông báo cho nhân viên trước khi triển khai (Nghị định 13/2023/NĐ-CP, GDPR).',   {noi18n}
    '',
    'CÁCH 1 - MSI (khuyên dùng, nhiều máy):',   {noi18n}
    '  msiexec /i tNetKit-agent.msi SERVER=<ip máy nhận> TOKEN=<mã đăng ký> SITE=<chi nhánh> /qn',   {noi18n}
    '  GPO: Computer Configuration > Policies > Software Settings > Software installation > New > Package (Assigned),',   {noi18n}
    '  rồi đặt Máy nhận / Mã đăng ký bằng mẫu chính sách trong thư mục gpo (xem dưới).',   {noi18n}
    '  Intune: Apps > Windows > Line-of-business app (MSI), tham số như trên.',   {noi18n}
    '',
    'CÁCH 2 - PowerShell (vài máy, hoặc GPO Startup script):',   {noi18n}
    '  powershell -ExecutionPolicy Bypass -File install-agent.ps1 -Server <ip> -Token <mã> -Site <chi nhánh>',   {noi18n}
    '  (không truyền tham số thì đọc agent.json cạnh script). Gỡ: uninstall-agent.ps1',   {noi18n}
    '',
    'MẪU CHÍNH SÁCH (ADMX): chép gpo\tNetKit.admx vào \\<miền>\SYSVOL\<miền>\Policies\PolicyDefinitions,',   {noi18n}
    '  gpo\en-US\tNetKit.adml và gpo\vi-VN\tNetKit.adml vào thư mục ngôn ngữ tương ứng. Trong Group Policy Management:',   {noi18n}
    '  Computer Configuration > Policies > Administrative Templates > tinsoftware > tNetKit Agent > Máy nhận kiểm kê tNetKit.',   {noi18n}
    '',
    'MÁY NHẬN: mở tNetKit > Kho thiết bị > Máy trạm > BẬT NHẬN (cổng TCP 8770), bấm Mở cổng tường lửa.',   {noi18n}
    '  Dòng lệnh / máy chủ: tNetKit-cli --collector  (hoặc --agent khi đã bật nhận trong Cài đặt).',   {noi18n}
    '',
    'DỰNG MSI: Linux: sudo apt install wixl && sh build-msi.sh   ·   Windows (WiX 3): build-msi.cmd',   {noi18n}
    'LINUX: cd linux && sudo sh install-agent.sh <đường dẫn tnkcli bản Linux>',   {noi18n}
    'KIỂM TRA trên một máy: tNetKit-agent.exe --inv-collect   ·   tNetKit-agent.exe --inv-push',   {noi18n}
    '',
    'The agent only READS computer information and sends it ENCRYPTED to your tNetKit collector. It never reads files,',   {noi18n}
    'browsing history, keystrokes, screens or passwords. Inform employees before deploying.',   {noi18n}
    'MSI: msiexec /i tNetKit-agent.msi SERVER=<collector ip> TOKEN=<token> SITE=<site> /qn  ·  GPO: assign the MSI and set',   {noi18n}
    'the collector / token with the ADMX template (gpo folder).  ·  PowerShell: install-agent.ps1 -Server -Token -Site.',   {noi18n}
    '',
    'tNetKit - tinsoftware - https://tinsoftware.net/app/tnetkit'   {noi18n}
  ]);
end;

function FindAgentExe: string;
var
  c: string;
begin
  for c in [ExeName('tNetKit-cli'), ExeName('tnkcli'), ExeName('tNetKit-agent')] do   {noi18n}
    if FileExists(IncludeTrailingPathDelimiter(ExeDir) + c) then
      Exit(IncludeTrailingPathDelimiter(ExeDir) + c);
  Result := '';
end;

function CopyFileTo(const Src, Dst: string): Boolean;
var
  a, b: TFileStream;
begin
  Result := False;
  try
    a := TFileStream.Create(Src, fmOpenRead or fmShareDenyNone);
    try
      b := TFileStream.Create(Dst, fmCreate);
      try
        b.CopyFrom(a, 0);
      finally
        b.Free;
      end;
    finally
      a.Free;
    end;
    Result := True;
  except
  end;
end;

function WriteAgentKit(const Dir, AgentExe, Server, Token, Site: string; Interval: Integer; out Err: string): Boolean;
var
  d: string;
  o: TJSONObject;
begin
  Result := False;
  Err := '';
  d := IncludeTrailingPathDelimiter(Dir);
  try
    ForceDirectories(d + 'gpo' + PathDelim + 'en-US');   {noi18n}
    ForceDirectories(d + 'gpo' + PathDelim + 'vi-VN');   {noi18n}
    ForceDirectories(d + 'linux');   {noi18n}
    WriteText(d + 'install-agent.ps1', InstallPs1);   {noi18n}
    WriteText(d + 'uninstall-agent.ps1', UninstallPs1);   {noi18n}
    WriteText(d + 'tnetkit-agent.wxs', WxsText(AppVersion));   {noi18n}
    WriteText(d + 'build-msi.sh', L(['#!/bin/sh', '# needs: sudo apt install wixl (msitools)',   {noi18n}
      'cd "$(dirname "$0")" && wixl -a x64 -o tNetKit-agent.msi tnetkit-agent.wxs && echo tNetKit-agent.msi']));   {noi18n}
    WriteText(d + 'build-msi.cmd', L(['@echo off', 'rem needs WiX Toolset 3 (candle.exe, light.exe) in PATH',   {noi18n}
      'cd /d "%~dp0"', 'candle -arch x64 tnetkit-agent.wxs && light -out tNetKit-agent.msi tnetkit-agent.wixobj']));   {noi18n}
    WriteText(d + 'gpo' + PathDelim + 'tNetKit.admx', AdmxText);   {noi18n}
    WriteText(d + 'gpo' + PathDelim + 'en-US' + PathDelim + 'tNetKit.adml', AdmlText(False));   {noi18n}
    WriteText(d + 'gpo' + PathDelim + 'vi-VN' + PathDelim + 'tNetKit.adml', AdmlText(True));   {noi18n}
    WriteText(d + 'linux' + PathDelim + 'tnetkit-agent.service', SystemdUnit);   {noi18n}
    WriteText(d + 'linux' + PathDelim + 'install-agent.sh', LinuxInstallSh);   {noi18n}
    WriteText(d + 'README.txt', KitReadme);   {noi18n}
    o := TJSONObject.Create;
    try
      o.Add('server', Server);   {noi18n}
      o.Add('token', Token);   {noi18n}
      o.Add('site', Site);   {noi18n}
      o.Add('interval', Interval);   {noi18n}
      WriteText(d + 'agent.json', o.FormatJSON);   {noi18n}
    finally
      o.Free;
    end;
    if (AgentExe <> '') and FileExists(AgentExe) then
      if not CopyFileTo(AgentExe, d + AGENT_EXE) then
        Err := AgentExe;
    Result := True;
  except
    on E: Exception do
      Err := E.Message;
  end;
end;

end.
