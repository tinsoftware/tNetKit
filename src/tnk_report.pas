{ tNetKit – báo cáo quét mạng dạng "tài liệu" (lõi, không phụ thuộc LCL).
  BuildReport dựng một lần danh sách khối (tiêu đề, ô số liệu, bảng, đoạn chữ, sơ đồ) theo tuỳ chọn; từ đó:
  · ReportHtml – trang HTML độc lập (in / lưu PDF bằng trình duyệt, khổ A4)
  · tnk_reportview – xem trước từng trang A4 trong hộp thoại Xuất báo cáo
  → bản xem trước và bản xuất luôn giống nhau (cùng cách làm của tFolderAudit). }
unit tnk_report;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tnk_scan, tnk_model, tnk_secaudit;

const
  { kiểu ô / chữ }
  RS_NORMAL = 0;
  RS_WARN = 1;       // cam
  RS_DANGER = 2;     // đỏ
  RS_MY = 3;         // xanh lá – dữ liệu cá nhân (tên người dùng đặt)
  RS_MONO = 4;       // chữ đều (IP, MAC)
  RS_MUTED = 5;
  RS_OK = 6;         // xanh lá – tốt
  RS_BOLD = 7;
  RS_SEV = 10;       // 10 + Ord(TSeverity): nhãn mức (thông tin · thấp · trung bình · cao)

  { phần của báo cáo (bit) }
  RP_OVERVIEW = 1;
  RP_CHANGES = 2;
  RP_DEVICES = 4;
  RP_MACVENDOR = 8;
  RP_SECURITY = 16;
  RP_MAP = 32;
  RP_ALL = RP_OVERVIEW or RP_CHANGES or RP_DEVICES or RP_MACVENDOR or RP_SECURITY or RP_MAP;

type
  TRBlockKind = (rbKpis, rbHeading, rbPara, rbTable, rbMap, rbSvg);   // rbSvg: hình SVG dựng sẵn ở Text (chỉ HTML)

  TRCell = record
    T, Sub: string;      // chữ chính · dòng phụ nhỏ (mờ)
    St: Integer;         // RS_*
  end;
  TRRow = array of TRCell;

  TRKpi = record
    Value, Lbl: string;
    St: Integer;
  end;

  TRBlock = record
    Kind: TRBlockKind;
    Text: string;                // tiêu đề mục / đoạn chữ
    St: Integer;                 // kiểu đoạn chữ
    Head: array of string;       // bảng: tiêu đề cột
    ColW: array of Integer;      // bảng: tỉ lệ độ rộng cột
    Rows: array of TRRow;
    Kpis: array of TRKpi;
    MapJson: string;             // sơ đồ mạng (JSON kind:netmap)
  end;

  TReportDoc = record
    Title, Org, Author, Target: string;
    When: TDateTime;
    Clean: Boolean;              // báo cáo sạch (Pro): không ghi tên / logo / chân trang tNetKit
    Blocks: array of TRBlock;
    Footer: string;
  end;

  TReportOpts = record
    Title, Org, Author: string;  // tiêu đề · đơn vị · người lập
    Parts: Integer;              // RP_*
    Clean: Boolean;              // báo cáo sạch – chỉ có tác dụng khi ProAllowed(pfCleanReport)
  end;

function DefaultReportOpts: TReportOpts;
{ MapJson = sơ đồ đã vẽ ở thẻ Sơ đồ mạng; '' → dựng sơ đồ tự động từ kết quả quét }
function BuildReport(const O: TReportOpts; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const F: TFindingArray; const MapJson: string): TReportDoc;
function ReportHtml(const D: TReportDoc): string;
{ dùng chung cho dòng lệnh / lịch sử (không có kiểm tra an toàn, sơ đồ tự động) }
procedure ExportReportHtml(const FileName, Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; Clean: Boolean = False; const Org: string = ''; const Author: string = '');
function ReportPageCountHint(const D: TReportDoc): Integer;

{ khối dựng dùng chung cho báo cáo của tính năng khác (chất lượng đường truyền, IP, Wi-Fi, hồ sơ mạng…) }
function NewReportDoc(const Title, Target: string; When: TDateTime; Clean: Boolean; const Org: string = '';
  const Author: string = ''; const Note: string = ''): TReportDoc;
function Cell(const T: string; St: Integer = RS_NORMAL; const Sub: string = ''): TRCell;
procedure AddBlock(var D: TReportDoc; const B: TRBlock);
procedure AddHeading(var D: TReportDoc; const T: string);
procedure AddPara(var D: TReportDoc; const T: string; St: Integer = RS_MUTED);
procedure AddSvg(var D: TReportDoc; const Svg: string);
procedure AddKpis(var D: TReportDoc; const Vals, Lbls: array of string; const Sts: array of Integer);
procedure AddRow(var B: TRBlock; const R: array of TRCell);
function NewTable(const Head: array of string; const W: array of Integer): TRBlock;
function HE(const S: string): string;

implementation

uses
  Math, StrUtils, tnk_brand, tnk_i18n, tnk_ports, tnk_netmap, tnk_pro;

function DefaultReportOpts: TReportOpts;
begin
  Result.Title := '';
  Result.Org := '';
  Result.Author := '';
  Result.Clean := False;
  Result.Parts := RP_OVERVIEW or RP_CHANGES or RP_DEVICES or RP_MACVENDOR or RP_SECURITY or RP_MAP;
end;

function Cell(const T: string; St: Integer; const Sub: string): TRCell;
begin
  Result.T := T;
  Result.St := St;
  Result.Sub := Sub;
end;

procedure AddBlock(var D: TReportDoc; const B: TRBlock);
begin
  SetLength(D.Blocks, Length(D.Blocks) + 1);
  D.Blocks[High(D.Blocks)] := B;
end;

procedure AddHeading(var D: TReportDoc; const T: string);
var
  b: TRBlock;
begin
  b := Default(TRBlock);
  b.Kind := rbHeading;
  b.Text := T;
  AddBlock(D, b);
end;

procedure AddPara(var D: TReportDoc; const T: string; St: Integer);
var
  b: TRBlock;
begin
  b := Default(TRBlock);
  b.Kind := rbPara;
  b.Text := T;
  b.St := St;
  AddBlock(D, b);
end;

procedure AddRow(var B: TRBlock; const R: array of TRCell);
var
  i: Integer;
begin
  SetLength(B.Rows, Length(B.Rows) + 1);
  SetLength(B.Rows[High(B.Rows)], Length(R));
  for i := 0 to High(R) do
    B.Rows[High(B.Rows)][i] := R[i];
end;

procedure AddSvg(var D: TReportDoc; const Svg: string);
var
  b: TRBlock;
begin
  b := Default(TRBlock);
  b.Kind := rbSvg;
  b.Text := Svg;
  AddBlock(D, b);
end;

procedure AddKpis(var D: TReportDoc; const Vals, Lbls: array of string; const Sts: array of Integer);
var
  b: TRBlock;
  i: Integer;
begin
  b := Default(TRBlock);
  b.Kind := rbKpis;
  SetLength(b.Kpis, Length(Vals));
  for i := 0 to High(Vals) do
  begin
    b.Kpis[i].Value := Vals[i];
    b.Kpis[i].Lbl := Lbls[i];
    b.Kpis[i].St := Sts[i];
  end;
  AddBlock(D, b);
end;

function NewReportDoc(const Title, Target: string; When: TDateTime; Clean: Boolean; const Org: string;
  const Author: string; const Note: string): TReportDoc;
begin
  Result := Default(TReportDoc);
  Result.Title := Title;
  Result.Target := Target;
  Result.When := When;
  Result.Org := Trim(Org);
  Result.Author := Trim(Author);
  Result.Clean := ProClean(Clean);
  Result.Footer := Note;
  if Result.Clean then
    Result.Footer := Trim(Result.Footer + ' ' + _('Lập lúc ') + FormatDateTime('dd"/"mm"/"yyyy hh:nn', Now) +
      IfThen(Result.Author <> '', ' · ' + Result.Author) + IfThen(Result.Org <> '', ' · ' + Result.Org))
  else
    Result.Footer := Trim(Result.Footer + ' ' + Format(_('Tạo bởi %s %s'), [AppName, AppVersion]) + ' · tinsoftware.net');  {noi18n}
end;

function NewTable(const Head: array of string; const W: array of Integer): TRBlock;
var
  i: Integer;
begin
  Result := Default(TRBlock);
  Result.Kind := rbTable;
  SetLength(Result.Head, Length(Head));
  SetLength(Result.ColW, Length(Head));
  for i := 0 to High(Head) do
  begin
    Result.Head[i] := Head[i];
    Result.ColW[i] := W[i];
  end;
end;

function DeviceMapJson(const Devs: TDeviceArray): string;
var
  m: TNetMap;
begin
  m := TNetMap.Create;
  try
    m.MergeScan(Devs);
    Result := m.ToJson;
  finally
    m.Free;
  end;
end;

function BuildReport(const O: TReportOpts; const Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; const F: TFindingArray; const MapJson: string): TReportDoc;
var
  i, j, alive, risky, sc: Integer;
  d: TDevice;
  b: TRBlock;
  k: TRKpi;
  ports, nm, un: string;
  st: Integer;
  fs: TFindingArray;
  ips: TStringList;
  sv: TSeverity;
  cnt: array[TSeverity] of Integer;
  withMv: Boolean;
begin
  Result := Default(TReportDoc);
  Result.Title := IfThen(Trim(O.Title) <> '', Trim(O.Title), _('Báo cáo quét mạng'));
  Result.Org := Trim(O.Org);
  Result.Author := Trim(O.Author);
  Result.Target := Target;
  Result.When := When;
  // chặn ở lõi: hết dùng thử / chưa kích hoạt thì vẫn xuất báo cáo, nhưng có thương hiệu
  Result.Clean := ProClean(O.Clean);
  Result.Footer := _('Loại thiết bị và hệ điều hành là ước đoán từ dấu hiệu mạng.');
  if Result.Clean then
    Result.Footer := Result.Footer + ' ' + _('Lập lúc ') + FormatDateTime('dd"/"mm"/"yyyy hh:nn', Now) +
      IfThen(Result.Author <> '', ' · ' + Result.Author) + IfThen(Result.Org <> '', ' · ' + Result.Org)
  else
    Result.Footer := Result.Footer + ' ' + Format(_('Tạo bởi %s %s'), [AppName, AppVersion]) + ' · tinsoftware.net';  {noi18n}
  alive := 0;
  risky := 0;
  for i := 0 to High(Devs) do
    if Devs[i].Alive then
    begin
      Inc(alive);
      for j := 0 to High(Devs[i].Ports) do
        if PortRisk(Devs[i].Ports[j].Port) = 2 then
        begin
          Inc(risky);
          Break;
        end;
    end;
  // ---- tổng quan ----
  if O.Parts and RP_OVERVIEW <> 0 then
  begin
    b := Default(TRBlock);
    b.Kind := rbKpis;
    k.Value := IntToStr(alive); k.Lbl := _('Thiết bị đang bật'); k.St := RS_NORMAL;
    SetLength(b.Kpis, 1); b.Kpis[0] := k;
    k.Value := IntToStr(Length(Diff)); k.Lbl := _('Thay đổi so với lần trước');
    k.St := IfThen(Length(Diff) > 0, RS_WARN, RS_NORMAL);
    SetLength(b.Kpis, 2); b.Kpis[1] := k;
    k.Value := IntToStr(risky); k.Lbl := _('Thiết bị mở giao thức cũ');
    k.St := IfThen(risky > 0, RS_WARN, RS_NORMAL);
    SetLength(b.Kpis, 3); b.Kpis[2] := k;
    if (O.Parts and RP_SECURITY <> 0) and (Length(F) > 0) then
    begin
      sc := 0;
      for i := 0 to High(F) do
        if F[i].Severity = svHigh then
          Inc(sc);
      k.Value := IntToStr(sc); k.Lbl := _('Phát hiện mức cao');
      k.St := IfThen(sc > 0, RS_DANGER, RS_OK);
      SetLength(b.Kpis, 4); b.Kpis[3] := k;
    end;
    AddBlock(Result, b);
  end;
  // ---- thay đổi ----
  if (O.Parts and RP_CHANGES <> 0) and (Length(Diff) > 0) then
  begin
    AddHeading(Result, _('Thay đổi so với lần quét trước'));
    b := NewTable([_('Thay đổi'), _('Địa chỉ IP'), _('Tên máy'), _('Chi tiết')], [16, 16, 24, 44]);
    for i := 0 to High(Diff) do
      AddRow(b, [Cell(DiffKindName(Diff[i].Kind), IfThen(Diff[i].Kind = dfNew, RS_WARN, RS_NORMAL)),
        Cell(Diff[i].Ip, RS_MONO), Cell(Diff[i].Name), Cell(Diff[i].Detail)]);
    AddBlock(Result, b);
  end;
  // ---- thiết bị ----
  if O.Parts and RP_DEVICES <> 0 then
  begin
    AddHeading(Result, Format(_('Danh sách thiết bị (%d)'), [alive]));
    withMv := O.Parts and RP_MACVENDOR <> 0;
    if withMv then
      b := NewTable([_('Địa chỉ IP'), _('Tên'), 'MAC', _('Nhà sản xuất'), _('Loại thiết bị'), _('Cổng mở'), _('Độ trễ')],  {noi18n}
        [13, 17, 17, 14, 11, 21, 7])
    else
      b := NewTable([_('Địa chỉ IP'), _('Tên'), _('Loại thiết bị'), _('Cổng mở'), _('Độ trễ')], [15, 26, 16, 34, 9]);
    for i := 0 to High(Devs) do
    begin
      d := Devs[i];
      if not d.Alive then
        Continue;
      ports := '';
      st := RS_NORMAL;
      for j := 0 to High(d.Ports) do
      begin
        if ports <> '' then
          ports := ports + ', ';
        ports := ports + IntToStr(d.Ports[j].Port) +
          IfThen(ServiceName(d.Ports[j].Port) <> '', ' ' + ServiceName(d.Ports[j].Port), '');
        if PortRisk(d.Ports[j].Port) = 2 then
          st := RS_DANGER
        else if (PortRisk(d.Ports[j].Port) = 1) and (st = RS_NORMAL) then
          st := RS_WARN;
      end;
      un := UserName(d);
      if un <> '' then
        nm := un
      else
        nm := d.DisplayName;
      if withMv then
        AddRow(b, [Cell(d.IpText, RS_MONO), Cell(nm, IfThen(un <> '', RS_MY, RS_NORMAL), IfThen(un <> '', d.DisplayName, '')),
          Cell(d.Mac, RS_MONO), Cell(d.Vendor), Cell(KindName(d.Kind)), Cell(ports, st),
          Cell(IfThen(d.RttMs >= 0, IntToStr(d.RttMs) + ' ms', ''))])  {noi18n}
      else
        AddRow(b, [Cell(d.IpText, RS_MONO), Cell(nm, IfThen(un <> '', RS_MY, RS_NORMAL), IfThen(un <> '', d.DisplayName, '')),
          Cell(KindName(d.Kind)), Cell(ports, st), Cell(IfThen(d.RttMs >= 0, IntToStr(d.RttMs) + ' ms', ''))]);  {noi18n}
    end;
    if Length(b.Rows) = 0 then
      AddPara(Result, _('Không có thiết bị nào đang bật.'))
    else
      AddBlock(Result, b);
    AddPara(Result, _('Cổng màu đỏ: giao thức cũ không mã hóa (Telnet, FTP…); màu cam: cổng quản trị từ xa. Tên màu xanh lá: tên bạn đặt ở Kho thiết bị.'));
  end;
  // ---- kiểm tra an toàn ----
  if O.Parts and RP_SECURITY <> 0 then
  begin
    AddHeading(Result, _('Kiểm tra an toàn'));
    if Length(F) = 0 then
      AddPara(Result, _('Chưa chạy kiểm tra an toàn hoặc không có phát hiện nào (thẻ An toàn).'))
    else
    begin
      fs := Copy(F);
      SortFindings(fs);
      for sv := Low(TSeverity) to High(TSeverity) do
        cnt[sv] := 0;
      for i := 0 to High(fs) do
        Inc(cnt[fs[i].Severity]);
      b := Default(TRBlock);
      b.Kind := rbKpis;
      for sv := High(TSeverity) downto Low(TSeverity) do
      begin
        k.Value := IntToStr(cnt[sv]);
        k.Lbl := SeverityName(sv);
        k.St := RS_SEV + Ord(sv);
        SetLength(b.Kpis, Length(b.Kpis) + 1);
        b.Kpis[High(b.Kpis)] := k;
      end;
      AddBlock(Result, b);
      ips := TStringList.Create;
      try
        for i := 0 to High(fs) do
          if ips.IndexOf(fs[i].Ip) < 0 then
            ips.Add(fs[i].Ip);
        b := NewTable([_('Địa chỉ IP'), _('Tên'), _('Điểm'), _('Xếp loại')], [22, 40, 19, 19]);
        for i := 0 to ips.Count - 1 do
        begin
          sc := DeviceScore(fs, ips[i]);
          nm := '';
          for j := 0 to High(fs) do
            if (fs[j].Ip = ips[i]) and (fs[j].Host <> '') then
            begin
              nm := fs[j].Host;
              Break;
            end;
          case GradeOf(sc)[1] of
            'A', 'B': st := RS_OK;
            'C': st := RS_WARN;
          else
            st := RS_DANGER;
          end;
          AddRow(b, [Cell(ips[i], RS_MONO), Cell(nm), Cell(IntToStr(sc) + '/100', RS_MONO), Cell(GradeOf(sc), st)]);
        end;
        AddBlock(Result, b);
      finally
        ips.Free;
      end;
      b := NewTable([_('Mức'), _('Địa chỉ IP'), _('Cổng'), _('Vấn đề'), _('Trạng thái'), _('Khuyến nghị')], [12, 15, 8, 30, 11, 24]);
      for i := 0 to High(fs) do
        AddRow(b, [Cell(SeverityName(fs[i].Severity), RS_SEV + Ord(fs[i].Severity)), Cell(fs[i].Ip, RS_MONO, fs[i].Host),
          Cell(IfThen(fs[i].Port > 0, IntToStr(fs[i].Port), '–'), RS_MONO), Cell(fs[i].Title, RS_BOLD, fs[i].Detail),
          Cell(IfThen(fs[i].Verified, _('Đã xác nhận'), _('Nghi ngờ')), IfThen(fs[i].Verified, RS_OK, RS_MUTED)), Cell(fs[i].Fix)]);
      AddBlock(Result, b);
      AddPara(Result, _('Kiểm tra chỉ đọc: không đăng nhập, không thử mật khẩu, không thay đổi thiết bị.') + ' ' +
        _('"Nghi ngờ" = suy ra từ cổng mở / banner, cần kiểm tra thêm.'));
    end;
  end;
  // ---- sơ đồ ----
  if (O.Parts and RP_MAP <> 0) and ((MapJson <> '') or (alive > 0)) then
  begin
    AddHeading(Result, _('Sơ đồ mạng'));
    b := Default(TRBlock);
    b.Kind := rbMap;
    if MapJson <> '' then
      b.MapJson := MapJson
    else
      b.MapJson := DeviceMapJson(Devs);
    AddBlock(Result, b);
  end;
end;

{ ================= HTML ================= }

function HE(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]),
    '<', '&lt;', [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

function StClass(St: Integer): string;
begin
  case St of
    RS_WARN: Result := 'w';
    RS_DANGER: Result := 'd';
    RS_MY: Result := 'my';
    RS_MONO: Result := 'm';
    RS_MUTED: Result := 'q';
    RS_OK: Result := 'ok';
    RS_BOLD: Result := 'b';
    RS_SEV: Result := 'sv i';
    RS_SEV + 1: Result := 'sv l';
    RS_SEV + 2: Result := 'sv me';
    RS_SEV + 3: Result := 'sv h';
  else
    Result := '';
  end;
end;

function MapSvg(const Json: string): string;
var
  m: TNetMap;
  err: string;
begin
  Result := '';
  m := TNetMap.Create;
  try
    if m.FromJson(Json, err) then
      Result := m.SvgOf;
  finally
    m.Free;
  end;
end;

function ReportHtml(const D: TReportDoc): string;
var
  sb: TStringList;
  i, r, c, tot: Integer;
  b: TRBlock;
  cl, meta: string;
begin
  sb := TStringList.Create;
  try
    sb.Add('<!DOCTYPE html><html lang="' + CurLang + '"><head><meta charset="utf-8">');
    if not D.Clean then
      sb.Add('<meta name="generator" content="' + HE(AppName + ' ' + AppVersion + ' – tinsoftware') + '">');  {noi18n}
    sb.Add('<meta name="viewport" content="width=device-width,initial-scale=1">');
    sb.Add('<title>' + HE(IfThen(D.Clean, '', AppName + ' • ') + D.Title + ' – ' + D.Target) + '</title><style>');
    sb.Add('@page{size:A4;margin:12mm}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}' +
      'body{font:13px "Exo 2",system-ui,sans-serif;color:#334155;margin:0;background:#F1F5F9}' +
      '.page{max-width:1080px;margin:0 auto;background:#fff;min-height:100vh}' +
      'header{background:#0F172A;color:#fff;padding:18px 28px}' +
      'header .app{font:700 15px "Chakra Petch",system-ui,sans-serif}.t{color:#FDE047}.r{color:#3d9bff}' +
      'header h1{font:700 22px "Chakra Petch",system-ui,sans-serif;margin:6px 0 2px}' +
      'header small{display:block;color:#94A3B8}main{padding:18px 28px}' +
      '.kpi{display:flex;gap:10px;flex-wrap:wrap;margin:4px 0 14px}.kpi div{border:1px solid #E2E8F0;' +
      'border-radius:10px;padding:8px 14px;min-width:110px;break-inside:avoid}.kpi b{display:block;font:700 22px "Chakra Petch",sans-serif;color:#0F172A}' +
      'table{border-collapse:collapse;width:100%;border:1px solid #E2E8F0;margin-bottom:8px}' +
      'th,td{padding:6px 8px;border-bottom:1px solid #E2E8F0;text-align:left;vertical-align:top}' +
      'thead{display:table-header-group}tr{break-inside:avoid}' +
      'th{background:#F8FAFC;font:600 12px "Chakra Petch",sans-serif;color:#0F172A}' +
      'td small{display:block;color:#64748B;font-size:11px;margin-top:2px}' +
      '.m{font-family:Consolas,"DejaVu Sans Mono",monospace;font-size:12px}.my{color:#3E8C66;font-weight:600}' +
      '.w,.kpi b.w{color:#D97706}.d,.kpi b.d{color:#DC2626}.ok,.kpi b.ok{color:#3E8C66;font-weight:600}.q{color:#64748B}.b{font-weight:600;color:#0F172A}' +
      '.sv{display:inline-block;min-width:64px;padding:1px 8px;border-radius:6px;font:600 11px "Chakra Petch",sans-serif;text-align:center;color:#fff}' +
      '.sv.h{background:#DC2626}.sv.me{background:#D97706}.sv.l{background:#2563EB}.sv.i{background:#64748B}' +
      'h2{font:700 16px "Chakra Petch",sans-serif;color:#0F172A;margin:20px 0 8px;break-after:avoid}' +
      'p.note{color:#64748B;font-size:12px;margin:4px 0 10px}.map{border:1px solid #E2E8F0;border-radius:10px;padding:8px;break-inside:avoid}' +
      '.map svg{display:block;margin:0 auto;max-width:100%;height:auto;max-height:180mm}' +
      'footer{color:#64748B;font-size:11px;padding:12px 28px;border-top:1px solid #E2E8F0}' +
      '@media print{body{background:#fff}.page{max-width:none}}</style></head><body><div class="page">');  {noi18n}
    meta := D.Target + ' · ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', D.When);
    if (D.Org <> '') and not D.Clean then   // báo cáo sạch: đơn vị đã ở dòng đầu
      meta := D.Org + ' · ' + meta;
    if D.Author <> '' then
      meta := meta + ' · ' + _('Người lập') + ': ' + D.Author;
    if D.Clean then   // báo cáo sạch: không dòng tên app, đơn vị (nếu có) đứng đầu
      sb.Add('<header>' + IfThen(D.Org <> '', '<div class="app" style="color:#fff">' + HE(D.Org) + '</div>') + '<h1>' +
        HE(D.Title) + '</h1><small>' + HE(meta) + '</small></header><main>')
    else
      sb.Add('<header><div class="app"><span class="t">t</span><span class="r">' + AppNameRest + '</span></div><h1>' +
        HE(D.Title) + '</h1><small>' + HE(meta) + '</small></header><main>');
    for i := 0 to High(D.Blocks) do
    begin
      b := D.Blocks[i];
      case b.Kind of
        rbHeading: sb.Add('<h2>' + HE(b.Text) + '</h2>');
        rbPara: sb.Add('<p class="note ' + StClass(b.St) + '">' + HE(b.Text) + '</p>');
        rbKpis:
          begin
            sb.Add('<div class="kpi">');
            for r := 0 to High(b.Kpis) do
              if b.Kpis[r].St >= RS_SEV then
                sb.Add('<div><b>' + HE(b.Kpis[r].Value) + '</b><span class="' + StClass(b.Kpis[r].St) + '">' +
                  HE(b.Kpis[r].Lbl) + '</span></div>')
              else
                sb.Add('<div><b class="' + StClass(b.Kpis[r].St) + '">' + HE(b.Kpis[r].Value) + '</b>' + HE(b.Kpis[r].Lbl) + '</div>');
            sb.Add('</div>');
          end;
        rbTable:
          begin
            tot := 0;
            for c := 0 to High(b.ColW) do
              Inc(tot, b.ColW[c]);
            sb.Add('<table><thead><tr>');
            for c := 0 to High(b.Head) do
              sb.Add('<th style="width:' + IntToStr(b.ColW[c] * 100 div Max(1, tot)) + '%">' + HE(b.Head[c]) + '</th>');
            sb.Add('</tr></thead><tbody>');
            for r := 0 to High(b.Rows) do
            begin
              sb.Add('<tr>');
              for c := 0 to High(b.Rows[r]) do
              begin
                cl := StClass(b.Rows[r][c].St);
                if b.Rows[r][c].St >= RS_SEV then
                  sb.Add('<td><span class="' + cl + '">' + HE(b.Rows[r][c].T) + '</span></td>')
                else
                  sb.Add('<td' + IfThen(cl <> '', ' class="' + cl + '"', '') + '>' + HE(b.Rows[r][c].T) +
                    IfThen(b.Rows[r][c].Sub <> '', '<small>' + HE(b.Rows[r][c].Sub) + '</small>', '') + '</td>');
              end;
              sb.Add('</tr>');
            end;
            sb.Add('</tbody></table>');
          end;
        rbMap: sb.Add('<div class="map">' + MapSvg(b.MapJson) + '</div>');
        rbSvg: sb.Add('<div class="map">' + b.Text + '</div>');
      end;
    end;
    sb.Add('</main><footer>' + HE(D.Footer) + '</footer></div></body></html>');
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

procedure ExportReportHtml(const FileName, Target: string; When: TDateTime; const Devs: TDeviceArray;
  const Diff: TDiffArray; Clean: Boolean; const Org: string; const Author: string);
var
  o: TReportOpts;
begin
  o := DefaultReportOpts;
  o.Clean := Clean;
  o.Org := Org;
  o.Author := Author;
  o.Parts := o.Parts and not RP_SECURITY;
  WriteText(FileName, ReportHtml(BuildReport(o, Target, When, Devs, Diff, nil, '')));
end;

function ReportPageCountHint(const D: TReportDoc): Integer;
var
  i, n: Integer;
begin
  n := 0;
  for i := 0 to High(D.Blocks) do
    Inc(n, Length(D.Blocks[i].Rows) + 3);
  Result := 1 + n div 40;
end;

end.
