{ tNetKit – in nhãn: nhãn thiết bị (tên, IP, MAC, nhà sản xuất, vị trí cổng switch, mã tài sản – asset tag, QR) và
  nhãn cáp / cổng patch panel theo cách đặt mã của ANSI/TIA-606 (VD R1-PP1-24: tủ R1 · patch panel PP1 · cổng 24;
  in cùng mã ở hai đầu cáp). Xuất trang HTML in được (khổ nhãn cuộn 62×29 mm, tờ A4 3×8 nhãn 70×37 mm, nhãn quấn cáp
  38×25 mm). QR chứa chữ thường (điện thoại nào cũng đọc được), không chứa mật khẩu. Không LCL. }
unit tnk_labels;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, tnk_qr, tnk_scan;

type
  TLabelKind = (lkDevice, lkCable);
  TLabelSheet = (lsTape, lsA4, lsWrap);

  TLabelDev = record
    Name, Ip, Mac, Vendor, Location, Tag: string;
  end;
  TLabelDevs = array of TLabelDev;

  TLabelOpts = record
    Kind: TLabelKind;
    Sheet: TLabelSheet;
    ShowIp, ShowMac, ShowVendor, ShowLoc, ShowQr: Boolean;
    TagPrefix: string;          // '' = không in mã tài sản; VD 'TS-' → TS-0001…
    TagStart: Integer;
    Site: string;               // tiền tố vị trí (tòa nhà / tầng) – tùy chọn, VD 'T2'
    Rack, Panel: string;        // R1 / PP1
    PortFrom, PortTo: Integer;
    BothEnds: Boolean;          // in 2 nhãn mỗi cáp (đầu A, đầu B)
    Clean: Boolean;             // không ghi tNetKit (Pro – người gọi kiểm tra)
  end;

  TLabelItem = record
    Title: string;
    Lines: array of string;
    Tag: string;
    Qr: string;                 // '' = không có QR
  end;
  TLabelItems = array of TLabelItem;

function DefaultLabelOpts: TLabelOpts;
{ mã cáp / cổng: [site-]rack-panel-port (cổng 2 chữ số) }
function CableId(const Site, Rack, Panel: string; Port: Integer): string;
function BuildLabels(const O: TLabelOpts; const Devs: TLabelDevs): TLabelItems;
function LabelsHtml(const O: TLabelOpts; const Items: TLabelItems): string;
function SheetName(S: TLabelSheet): string;
{ kích thước nhãn (mm) }
procedure SheetSize(S: TLabelSheet; out W, H: Double);
function DemoLabelDevs: TLabelDevs;
{ từ kết quả quét: tên người dùng đặt (kho thiết bị) › tên máy › IP; vị trí = cổng switch đã đọc }
function LabelDevOf(D: TDevice): TLabelDev;

implementation

uses
  tnk_i18n, tnk_brand, tnk_net, tnk_model, tnk_swports;

function LabelDevOf(D: TDevice): TLabelDev;
var
  k: TKnown;
begin
  Result := Default(TLabelDev);
  Result.Ip := IpToStr(D.Ip);
  Result.Mac := D.Mac;
  Result.Vendor := D.Vendor;
  Result.Name := D.DisplayName;
  if Store <> nil then
  begin
    Store.Lock;
    try
      k := Store.FindKnown(DevKey(D));
      if (k <> nil) and (k.Name <> '') then
        Result.Name := k.Name;
    finally
      Store.Unlock;
    end;
  end;
  Result.Location := SwPortOf(D.Mac);
end;

function DefaultLabelOpts: TLabelOpts;
begin
  Result := Default(TLabelOpts);
  Result.Kind := lkDevice;
  Result.Sheet := lsTape;
  Result.ShowIp := True;
  Result.ShowMac := True;
  Result.ShowVendor := False;
  Result.ShowLoc := True;
  Result.ShowQr := True;
  Result.TagPrefix := '';
  Result.TagStart := 1;
  Result.Rack := 'R1';  {noi18n}
  Result.Panel := 'PP1';  {noi18n}
  Result.PortFrom := 1;
  Result.PortTo := 24;
  Result.BothEnds := True;
end;

function SheetName(S: TLabelSheet): string;
begin
  case S of
    lsTape: Result := _('Nhãn cuộn 62 × 29 mm (máy in nhãn)');
    lsA4: Result := _('Tờ A4 – 3 × 8 nhãn 70 × 37 mm');
  else
    Result := _('Nhãn quấn cáp 38 × 25 mm');
  end;
end;

procedure SheetSize(S: TLabelSheet; out W, H: Double);
begin
  case S of
    lsTape: begin W := 62; H := 29; end;
    lsA4: begin W := 70; H := 37; end;
  else
    begin W := 38; H := 25; end;
  end;
end;

function CableId(const Site, Rack, Panel: string; Port: Integer): string;
begin
  Result := '';
  if Trim(Site) <> '' then
    Result := Trim(Site) + '-';
  if Trim(Rack) <> '' then
    Result := Result + Trim(Rack) + '-';
  if Trim(Panel) <> '' then
    Result := Result + Trim(Panel) + '-';
  Result := Result + Format('%.2d', [Port]);  {noi18n}
end;

procedure AddLine(var It: TLabelItem; const T: string);
begin
  if Trim(T) = '' then
    Exit;
  SetLength(It.Lines, Length(It.Lines) + 1);
  It.Lines[High(It.Lines)] := T;
end;

function BuildLabels(const O: TLabelOpts; const Devs: TLabelDevs): TLabelItems;
var
  i, p, e, n: Integer;
  it: TLabelItem;
  q, id: string;
begin
  Result := nil;
  if O.Kind = lkDevice then
  begin
    n := O.TagStart;
    for i := 0 to High(Devs) do
    begin
      it := Default(TLabelItem);
      it.Title := Devs[i].Name;
      if it.Title = '' then
        it.Title := Devs[i].Ip;
      if O.ShowIp then
        AddLine(it, 'IP ' + Devs[i].Ip);  {noi18n}
      if O.ShowMac and (Devs[i].Mac <> '') then
        AddLine(it, 'MAC ' + Devs[i].Mac);  {noi18n}
      if O.ShowVendor then
        AddLine(it, Devs[i].Vendor);
      if O.ShowLoc and (Devs[i].Location <> '') then
        AddLine(it, Devs[i].Location);
      if Devs[i].Tag <> '' then
        it.Tag := Devs[i].Tag
      else if O.TagPrefix <> '' then
      begin
        it.Tag := O.TagPrefix + Format('%.4d', [n]);  {noi18n}
        Inc(n);
      end;
      if O.ShowQr then
      begin
        q := it.Title;
        if Devs[i].Ip <> '' then
          q := q + #10'IP: ' + Devs[i].Ip;  {noi18n}
        if Devs[i].Mac <> '' then
          q := q + #10'MAC: ' + Devs[i].Mac;  {noi18n}
        if it.Tag <> '' then
          q := q + #10 + _('Mã tài sản: ') + it.Tag;
        it.Qr := q;
      end;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := it;
    end;
  end
  else
  begin
    for p := O.PortFrom to Max(O.PortFrom, O.PortTo) do
    begin
      id := CableId(O.Site, O.Rack, O.Panel, p);
      for e := 0 to IfThen(O.BothEnds, 1, 0) do
      begin
        it := Default(TLabelItem);
        it.Title := id;
        if O.BothEnds then
          AddLine(it, IfThen(e = 0, _('Đầu A – patch panel'), _('Đầu B – ổ mạng / thiết bị')));
        if O.ShowQr then
          it.Qr := id;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := it;
      end;
    end;
  end;
end;

function HEsc(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);  {noi18n}
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);  {noi18n}
end;

function Mm(V: Double): string;
begin
  Result := FormatFloat('0.##', V, DefaultFormatSettings);
  Result := StringReplace(Result, ',', '.', []) + 'mm';  {noi18n}
end;

function LabelsHtml(const O: TLabelOpts; const Items: TLabelItems): string;
var
  sb: TStringList;
  w, h, qs: Double;
  i, j: Integer;
  qr: TQrMatrix;
  page: string;
begin
  SheetSize(O.Sheet, w, h);
  qs := h - 6;
  if O.Sheet = lsWrap then
    qs := 0;   // nhãn quấn cáp: phần in chỉ ~1/3 trên, không đủ chỗ QR
  sb := TStringList.Create;
  try
    sb.Add('<!DOCTYPE html><html lang="' + IfThen(CurLang = 'en', 'en', 'vi') + '"><head><meta charset="utf-8">');  {noi18n}
    sb.Add('<title>' + HEsc(_('Nhãn')) + '</title><style>');  {noi18n}
    if O.Sheet = lsA4 then
      page := '@page{size:A4;margin:13mm 0 0 0}'  {noi18n}
    else
      page := '@page{size:' + Mm(w) + ' ' + Mm(h) + ';margin:0}';  {noi18n}
    sb.Add(page);
    sb.Add('*{box-sizing:border-box}body{margin:0;font-family:"Exo 2",Arial,sans-serif;color:#000}');  {noi18n}
    sb.Add('.bar{padding:10px 14px;background:#f1f5f9;border-bottom:1px solid #cbd5e1;font:14px Arial}');  {noi18n}
    sb.Add('.bar button{font:bold 14px Arial;padding:6px 16px;margin-right:12px;cursor:pointer}');  {noi18n}
    sb.Add('.sheet{display:flex;flex-wrap:wrap' + IfThen(O.Sheet = lsA4, ';width:210mm;padding-left:0', '') + '}');  {noi18n}
    sb.Add('.lb{width:' + Mm(w) + ';height:' + Mm(h) + ';padding:2mm 2.5mm;display:flex;gap:2mm;overflow:hidden;position:relative;' +  {noi18n}
      IfThen(O.Sheet <> lsA4, 'page-break-after:always;', '') + 'outline:0.2mm dashed #cbd5e1}');  {noi18n}
    sb.Add('.qr{flex:0 0 ' + Mm(qs) + ';height:' + Mm(qs) + '}.qr svg{display:block}');  {noi18n}
    sb.Add('.tx{flex:1;min-width:0;display:flex;flex-direction:column;justify-content:center}');  {noi18n}
    sb.Add('.t{font:700 ' + IfThen(O.Kind = lkCable, '5mm', '3.4mm') + '/1.1 "Chakra Petch",Arial,sans-serif;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}');  {noi18n}
    sb.Add('.l{font-size:2.5mm;line-height:1.25;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-family:Consolas,"DejaVu Sans Mono",monospace}');  {noi18n}
    sb.Add('.g{font:700 2.8mm/1.2 "Chakra Petch",Arial,sans-serif;margin-top:0.6mm;letter-spacing:0.2mm}');  {noi18n}
    sb.Add('.by{position:absolute;right:1.5mm;bottom:0.6mm;font-size:1.7mm;color:#94a3b8}');  {noi18n}
    sb.Add('.wrap .tx{justify-content:flex-start}.wrap .t{font-size:4.2mm;text-align:center}.wrap .l{text-align:center;font-family:inherit}');  {noi18n}
    sb.Add('@media print{.bar{display:none}.lb{outline:none}}');  {noi18n}
    sb.Add('</style></head><body>');  {noi18n}
    sb.Add('<div class="bar"><button onclick="print()">' + HEsc(_('In')) + '</button>' +  {noi18n}
      HEsc(Format(_('%d nhãn · %s. Khi in: tỉ lệ 100%%, không lề, tắt đầu trang / chân trang của trình duyệt.'),
      [Length(Items), SheetName(O.Sheet)])) + '</div>');  {noi18n}
    sb.Add('<div class="sheet' + IfThen(O.Sheet = lsWrap, ' wrap', '') + '">');  {noi18n}
    for i := 0 to High(Items) do
    begin
      sb.Add('<div class="lb">');  {noi18n}
      if (Items[i].Qr <> '') and (qs > 0) then
      begin
        qr := QrEncode(Items[i].Qr);
        if qr.Size > 0 then
          sb.Add('<div class="qr">' + QrSvg(qr, Mm(qs)) + '</div>');  {noi18n}
      end;
      sb.Add('<div class="tx"><div class="t">' + HEsc(Items[i].Title) + '</div>');  {noi18n}
      if O.Sheet = lsWrap then
        sb.Add('<div class="t">' + HEsc(Items[i].Title) + '</div>');  {noi18n}  // quấn quanh cáp: đọc được từ mọi phía
      for j := 0 to High(Items[i].Lines) do
        sb.Add('<div class="l">' + HEsc(Items[i].Lines[j]) + '</div>');  {noi18n}
      if Items[i].Tag <> '' then
        sb.Add('<div class="g">' + HEsc(Items[i].Tag) + '</div>');  {noi18n}
      sb.Add('</div>');  {noi18n}
      if not O.Clean then
        sb.Add('<div class="by">' + AppName + '</div>');  {noi18n}
      sb.Add('</div>');  {noi18n}
    end;
    sb.Add('</div></body></html>');  {noi18n}
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

function DemoLabelDevs: TLabelDevs;

  function D(const N, Ip, Mac, V, L: string): TLabelDev;
  begin
    Result := Default(TLabelDev);
    Result.Name := N;
    Result.Ip := Ip;
    Result.Mac := Mac;
    Result.Vendor := V;
    Result.Location := L;
  end;

begin
  Result := nil;
  SetLength(Result, 4);
  Result[0] := D(_('Máy in phòng kế toán'), '192.168.1.20', '30:05:5C:45:67:20', 'Brother', 'SW-TANG1 · Gi1/0/2');  {noi18n}
  Result[1] := D(_('NAS lưu trữ'), '192.168.1.2', '00:11:32:AB:CD:02', 'Synology', 'SW-TANG1 · Gi1/0/24');  {noi18n}
  Result[2] := D(_('Camera cổng chính'), '192.168.1.31', 'BC:AD:28:11:22:31', 'Hikvision', 'SW-TANG2 · Gi1/0/7');  {noi18n}
  Result[3] := D('KETOAN-01', '192.168.1.50', 'D8:BB:C1:AA:00:50', 'Micro-Star (MSI)', 'SW-TANG1 · Gi1/0/5');  {noi18n}
end;

end.
