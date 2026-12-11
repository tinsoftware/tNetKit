{ tNetKit – sơ đồ mạng đơn giản từ một lần quét: Internet → router (cổng mạng) → các nhóm thiết bị theo loại
  (máy tính, máy chủ, máy in, camera, NAS, điện thoại, IoT…) → từng thiết bị. Vẽ SVG trong một trang HTML độc lập
  (mở bằng trình duyệt, in / lưu PDF được); rê chuột vào thiết bị xem IP, MAC, hãng, cổng mở.
  Mạng có nhiều dải (/24 khác nhau) thì tách khung theo dải. Không phụ thuộc LCL. }
unit tnk_topo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_scan;

{ đoạn <svg> sơ đồ (dùng trong báo cáo HTML) }
function TopologySvg(const Devs: TDeviceArray): string;
{ trang HTML đầy đủ }
function TopologyHtml(const Devs: TDeviceArray; const Target: string; When: TDateTime): string;
procedure ExportTopology(const FileName: string; const Devs: TDeviceArray; const Target: string; When: TDateTime);

implementation

uses
  StrUtils, Math, tnk_net, tnk_brand, tnk_i18n, tnk_model;

const
  KIND_COLORS: array[TDevKind] of string = ('#64748b', '#f59e0b', '#3b82f6', '#6366f1', '#10b981', '#ef4444',
    '#8b5cf6', '#ec4899', '#14b8a6', '#f97316', '#0ea5e9');
  COL_W = 190;
  BOX_W = 170;
  BOX_H = 40;
  GAP_Y = 10;

function X(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;',
    [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

function Cut(const S: string; N: Integer): string;
var
  u: UnicodeString;
begin
  u := UTF8Decode(S);
  if Length(u) > N then
    Result := UTF8Encode(Copy(u, 1, N - 1)) + '…'
  else
    Result := S;
end;

function NameOf(D: TDevice): string;
var
  k: TKnown;
begin
  k := Store.FindKnown(DevKey(D));
  if (k <> nil) and (k.Name <> '') then
    Result := k.Name
  else if D.DisplayName <> '' then
    Result := D.DisplayName
  else if D.Vendor <> '' then
    Result := D.Vendor
  else
    Result := KindName(D.Kind);
end;

function Tip(D: TDevice): string;
begin
  Result := D.IpText + LineEnding + NameOf(D) + IfThen(D.Mac <> '', LineEnding + 'MAC ' + D.Mac, '') +
    IfThen(D.Vendor <> '', LineEnding + D.Vendor, '') + LineEnding + KindName(D.Kind) +
    IfThen(Length(D.Ports) > 0, LineEnding + _('Cổng mở') + ': ' + D.PortsText(20), '');
end;

function Box(XX, YY: Integer; D: TDevice; const Color: string): string;
begin
  Result := Format('<g><title>%s</title><rect x="%d" y="%d" width="%d" height="%d" rx="8" fill="#fff" stroke="%s" ' +
    'stroke-width="%s"/><rect x="%d" y="%d" width="6" height="%d" rx="3" fill="%s"/>' +
    '<text x="%d" y="%d" class="n">%s</text><text x="%d" y="%d" class="i">%s</text></g>',
    [X(Tip(D)), XX, YY, BOX_W, BOX_H, Color, IfThen(D.IsSelf or D.IsGateway, '2.5', '1.2'), XX, YY, BOX_H, Color,
    XX + 14, YY + 17, X(Cut(NameOf(D) + IfThen(D.IsSelf, ' ★', ''), 24)), XX + 14, YY + 32,
    X(D.IpText + IfThen(Length(D.Ports) > 0, ' · ' + Cut(D.PortsText(4), 16), ''))]);
end;

function TopologySvg(const Devs: TDeviceArray): string;
var
  nets: TStringList;
  ni, i, k, col, y, yTop, w, h, gx, gy, colX, n, maxRows, cx: Integer;
  kinds: array[TDevKind] of TList;
  dk: TDevKind;
  d, gw: TDevice;
  sb: TStringBuilder;
  net, cap: string;
  used: Integer;
begin
  // tách theo dải /24 (mạng doanh nghiệp nhiều VLAN)
  nets := TStringList.Create;
  nets.Sorted := True;
  nets.Duplicates := dupIgnore;
  for i := 0 to High(Devs) do
    if Devs[i].Alive then
      nets.Add(IpToStr(Devs[i].Ip and $FFFFFF00) + '/24');
  sb := TStringBuilder.Create;
  try
    y := 20;
    w := 1180;
    sb.Append('<g>');
    // Internet ở đỉnh
    sb.Append(Format('<g><title>Internet</title><ellipse cx="%d" cy="%d" rx="70" ry="22" fill="#e0f2fe" stroke="#0284c7"/>' +
      '<text x="%d" y="%d" class="c">Internet</text></g>', [w div 2, y + 22, w div 2, y + 27]));
    y := y + 60;
    for ni := 0 to nets.Count - 1 do
    begin
      net := nets[ni];
      for dk := Low(TDevKind) to High(TDevKind) do
        kinds[dk] := TList.Create;
      gw := nil;
      for i := 0 to High(Devs) do
      begin
        d := Devs[i];
        if not d.Alive or (IpToStr(d.Ip and $FFFFFF00) + '/24' <> net) then
          Continue;
        if d.IsGateway and (gw = nil) then
          gw := d
        else
          kinds[d.Kind].Add(d);
      end;
      // khung dải mạng
      used := 0;
      maxRows := 0;
      for dk := Low(TDevKind) to High(TDevKind) do
        if kinds[dk].Count > 0 then
        begin
          Inc(used);
          maxRows := Max(maxRows, kinds[dk].Count);
        end;
      // nhiều nhóm hơn bề ngang: xuống hàng nhóm
      n := Max(1, Min(used, w div COL_W));
      h := 120 + ((used + n - 1) div n) * (maxRows * (BOX_H + GAP_Y) + 50);
      yTop := y;
      sb.Append(Format('<rect x="10" y="%d" width="%d" height="%d" rx="14" fill="#f8fafc" stroke="#cbd5e1" ' +
        'stroke-dasharray="6 4"/><text x="24" y="%d" class="t">%s</text>', [yTop, w - 20, h, yTop + 22,
        X(_('Dải') + ' ' + net)]));
      // router
      gx := w div 2 - BOX_W div 2;
      gy := yTop + 36;
      sb.Append(Format('<line x1="%d" y1="%d" x2="%d" y2="%d" class="l"/>', [w div 2, IfThen(ni = 0, 64, yTop - 20),
        w div 2, gy]));
      if gw <> nil then
        sb.Append(Box(gx, gy, gw, KIND_COLORS[dkRouter]))
      else
        sb.Append(Format('<rect x="%d" y="%d" width="%d" height="%d" rx="8" fill="#fff" stroke="#94a3b8" ' +
          'stroke-dasharray="4 3"/><text x="%d" y="%d" class="c">%s</text>', [gx, gy, BOX_W, BOX_H, w div 2, gy + 25,
          X(_('Router (không thấy trong dải)'))]));
      // các nhóm loại thiết bị
      col := 0;
      y := gy + BOX_H + 50;
      for dk := Low(TDevKind) to High(TDevKind) do
      begin
        if kinds[dk].Count = 0 then
          Continue;
        if col >= n then
        begin
          col := 0;
          y := y + maxRows * (BOX_H + GAP_Y) + 50;
        end;
        colX := (w - n * COL_W) div 2 + col * COL_W + (COL_W - BOX_W) div 2;
        cx := colX + BOX_W div 2;
        sb.Append(Format('<path d="M%d %d V%d H%d V%d" class="l"/>', [w div 2, gy + BOX_H, gy + BOX_H + 18, cx, y - 22]));
        cap := KindName(dk) + ' (' + IntToStr(kinds[dk].Count) + ')';
        sb.Append(Format('<text x="%d" y="%d" class="k" fill="%s">%s</text>', [cx, y - 8, KIND_COLORS[dk], X(cap)]));
        for k := 0 to kinds[dk].Count - 1 do
          sb.Append(Box(colX, y + k * (BOX_H + GAP_Y), TDevice(kinds[dk][k]), KIND_COLORS[dk]));
        Inc(col);
      end;
      y := yTop + h + 30;
      for dk := Low(TDevKind) to High(TDevKind) do
        kinds[dk].Free;
    end;
    sb.Append('</g>');
    Result := Format('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="100%%" class="topo">' +
      '<style>.n{font:600 12px "Exo 2",system-ui,sans-serif;fill:#0f172a}.i{font:11px ui-monospace,Consolas,monospace;' +
      'fill:#475569}.c{font:600 13px "Exo 2",system-ui,sans-serif;fill:#0f172a;text-anchor:middle}.t{font:700 13px ' +
      '"Chakra Petch","Exo 2",sans-serif;fill:#334155}.k{font:700 12px "Chakra Petch","Exo 2",sans-serif;' +
      'text-anchor:middle}.l{stroke:#94a3b8;stroke-width:1.5;fill:none}</style>%s</svg>', [w, y, sb.ToString]);
  finally
    sb.Free;
    nets.Free;
  end;
end;

function TopologyHtml(const Devs: TDeviceArray; const Target: string; When: TDateTime): string;
var
  i, n: Integer;
begin
  n := 0;
  for i := 0 to High(Devs) do
    if Devs[i].Alive then
      Inc(n);
  Result := '<!DOCTYPE html><html lang="' + IfThen(IsVi, 'vi', 'en') + '"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width,initial-scale=1"><title>' + X(_('Sơ đồ mạng')) + ' – ' +
    X(Target) + '</title><style>body{margin:0;font:14px/1.5 "Exo 2",system-ui,sans-serif;color:#0f172a;' +
    'background:#f1f5f9}header{background:#0d1b2a;color:#fff;padding:14px 22px}header b{font:700 20px ' +
    '"Chakra Petch","Exo 2",sans-serif}.t1{color:#FDE047}.t2{color:#3d9bff}main{padding:16px}.card{background:#fff;' +
    'border-radius:14px;padding:12px;box-shadow:0 1px 3px rgba(0,0,0,.08)}.mut{color:#64748b}' +
    '@media print{body{background:#fff}header{background:#fff;color:#000}.card{box-shadow:none}}</style></head><body>' +
    '<header><b><span class="t1">t</span><span class="t2">NetKit</span></b> · ' + X(_('Sơ đồ mạng')) + '</header><main>' +
    '<p class="mut">' + X(Format(_('Dải quét %s · %s · %d thiết bị đang bật.'), [Target,
    FormatDateTime('dd"/"mm"/"yyyy hh:nn', When), n]) + ' ' + _('Rê chuột vào thiết bị để xem chi tiết.') + ' ' +
    _('Sơ đồ dựng theo dải mạng và loại thiết bị (không phải sơ đồ đi dây thực tế).')) + '</p><div class="card">' + TopologySvg(Devs) +
    '</div><p class="mut">' + X(AppName + ' ' + AppVersion) + ' · ' + X(AppUrl) + '</p></main></body></html>';
end;

procedure ExportTopology(const FileName: string; const Devs: TDeviceArray; const Target: string; When: TDateTime);
begin
  WriteText(FileName, TopologyHtml(Devs, Target, When));
end;

end.
