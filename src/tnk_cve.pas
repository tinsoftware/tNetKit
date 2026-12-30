{ tNetKit – đối chiếu lỗ hổng đã công bố (CVE) cho thiết bị trong Kho thiết bị (lõi, không LCL).

  CHỈ đối chiếu dữ liệu công khai – không quét lỗ hổng, không gửi gói thử, không khai thác:
  • Hãng / sản phẩm / phiên bản (nhận diện từ SNMP sysDescr, dòng chào dịch vụ / tiêu đề Server HTTP, mô tả UPnP, hoặc người dùng
    nhập tay) → tên CPE 2.3 (NISTIR 7695 – chuỗi định dạng "cpe:2.3:part:vendor:product:version:…", người dùng sửa được).
  • Tra NVD CVE API 2.0 (services.nvd.nist.gov/rest/json/cves/2.0, tham số virtualMatchString = CPE, noRejected) qua curl:
    tôn trọng giới hạn lượt của NVD (không có khoá: 5 yêu cầu / 30 giây – NVD khuyên nghỉ 6 giây giữa các yêu cầu; có khoá:
    50 / 30 giây), nhớ đệm cục bộ theo CPE N ngày (cve/nvd-*.json). Khoá API tuỳ chọn: lưu cục bộ (Protect – Windows DPAPI),
    gửi qua tệp cấu hình curl tạm (-K, không lộ trên dòng lệnh), không ghi audit.log / nhật ký.
  • Mức độ theo CVSS v4.0 / v3.1 / v3.0 (thang FIRST: Thấp 0,1–3,9 · Trung bình 4,0–6,9 · Cao 7,0–8,9 · Nghiêm trọng 9,0–10,0),
    ngày công bố, có trong danh mục CISA KEV (Known Exploited Vulnerabilities – JSON công khai, tải & nhớ đệm 1 ngày; NVD cũng
    ghi cisaExploitAdd) không, link tham chiếu.
  Kiểm thử không gọi mạng ngoài: TNK_NVD_FILE (tệp JSON mẫu dạng NVD 2.0, hoặc thư mục chứa <vendor>_<product>.json),
  TNK_KEV_FILE (tệp KEV mẫu); TNK_NVD_URL / TNK_KEV_URL đổi địa chỉ (máy chủ giả cục bộ).
  Một thiết bị luôn miễn phí; đối chiếu mọi thiết bị một lượt, tự kiểm tra hằng ngày + cảnh báo CVE KEV mới = PRO (pfCveWatch). }
unit tnk_cve;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, tnk_types, tnk_watch;

const
  NVD_API = 'https://services.nvd.nist.gov/rest/json/cves/2.0';  {noi18n}
  KEV_URL = 'https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json';  {noi18n}
  NVD_DETAIL = 'https://nvd.nist.gov/vuln/detail/';  {noi18n}
  CVE_DEF_CACHE_DAYS = 7;

type
  { mức: 0 không rõ · 1 thấp · 2 trung bình · 3 cao · 4 nghiêm trọng }
  TCveItem = record
    Id: string;
    Published: string;        // yyyy-mm-dd
    Score: Double;            // -1 = chưa chấm
    Sev: Integer;
    CvssVer, Vector: string;
    Kev: Boolean;
    KevAdded, KevDue: string;
    Ransom: Boolean;          // CISA ghi "Known" dùng trong mã độc tống tiền
    Desc: string;
    Refs: string;             // tối đa 4 URL, cách nhau bởi khoảng trắng
    Status: string;           // vulnStatus của NVD
  end;
  TCveItems = array of TCveItem;

  TCveDev = class
  public
    Key, Ip, Name: string;    // khoá Kho thiết bị (MAC / ip:x), IP gần nhất, tên hiển thị
    Part: string;             // h phần cứng · o hệ điều hành / firmware · a ứng dụng
    Vendor, Product, Version: string;
    Cpe: string;              // người dùng sửa; '' = dựng từ Part / Vendor / Product / Version
    Source: string;           // manual · snmp · http · upnp · ssh · demo
    Evidence: string;         // chữ nhận diện được (sysDescr / Server …) – để người dùng kiểm tra
    Checked: TDateTime;
    Err: string;
    Total: Integer;           // tổng số CVE NVD trả (có thể > số mục giữ lại)
    Items: TCveItems;
    KevKnown: string;         // CVE KEV đã báo, cách nhau bởi dấu phẩy
    function EffCpe: string;
    function Title: string;
    function CountSev(Sev: Integer): Integer;
    function KevCount: Integer;
    function MaxSev: Integer;
  end;

  TCveBook = class
  public
    Devs: TList;              // TCveDev
    ApiKeyEnc: string;        // Protect(khoá NVD)
    CacheDays: Integer;
    Auto: Boolean;            // tự kiểm tra hằng ngày (PRO)
    LastAuto: TDateTime;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Load(const FN: string);
    procedure Save(const FN: string);
    function Count: Integer;
    function Dev(I: Integer): TCveDev;
    function Find(const KeyOrIp: string): TCveDev;
    function Add(const Key: string): TCveDev;
    procedure Remove(D: TCveDev);
    function ApiKey: string;
    procedure SetApiKey(const K: string);
  end;

var
  { sổ của trang Bảo mật › Lỗ hổng đã công bố (giao diện đặt) – Chi tiết thiết bị đọc tóm tắt qua CveLineFor }
  CveShared: TCveBook = nil;

function CveFile: string;
function CveDir: string;
{ chuỗi CPE 2.3 (chữ thường, khoảng trắng → _, ký tự đặc biệt có \) }
function CpeEscape(const S: string): string;
function CpeUnescape(const S: string): string;
function BuildCpe(const Part, Vendor, Product, Version: string): string;
{ tách cpe:2.3:… thành phần; False nếu sai dạng }
function ParseCpe(const Cpe: string; out Part, Vendor, Product, Version: string): Boolean;
function ValidCpe(const Cpe: string): Boolean;
{ tên hãng (chuỗi OUI / UPnP Manufacturer) → tên vendor thường gặp trong NVD ('' nếu không biết) }
function NvdVendorOf(const Maker: string): string;
{ nhận diện từ chữ (sysDescr, Server, banner SSH, UPnP "hãng|model|số"): True nếu đoán được ít nhất hãng + sản phẩm }
function GuessFromText(const Txt: string; out Part, Vendor, Product, Version: string): Boolean;
{ phân tích phản hồi NVD CVE API 2.0 → mục (thêm vào A); trả totalResults (-1 nếu sai dạng) }
function ParseNvd(const Json: string; var A: TCveItems; out Err: string): Integer;
{ danh mục KEV: Ids (đã sắp xếp) dạng "CVE-…=yyyy-mm-dd|hạn|Known/Unknown"; False nếu không có (Err) }
function LoadKev(Ids: TStringList; Refresh: Boolean; out Err: string): Boolean;
function KevAge: Double;   // số ngày kể từ lần tải KEV (-1 chưa có)
{ đánh dấu KEV cho các mục theo danh mục }
procedure ApplyKev(var A: TCveItems; Kev: TStringList);
{ tra NVD cho một CPE (nhớ đệm CacheDays ngày; Force bỏ qua nhớ đệm) }
function NvdLookup(const Cpe, ApiKey: string; CacheDays: Integer; Force: Boolean; out A: TCveItems; out Total: Integer;
  out Err: string; out FromCache: Boolean): Boolean;
{ kiểm tra một thiết bị: NVD + KEV; NewKev nhận CVE KEV chưa báo (chỉ khi thiết bị đã kiểm tra trước đó) }
function CheckCveDev(D: TCveDev; Book: TCveBook; Force: Boolean; Kev: TStringList; NewKev: TStrings; out Err: string): Boolean;
function SevName(Sev: Integer): string;
function SevOf(Score: Double): Integer;
{ khuyến nghị cho thiết bị (cập nhật firmware / thay thiết bị hết hỗ trợ / giảm phơi nhiễm) }
function CveAdvice(D: TCveDev): string;
function CveDevText(D: TCveDev; MaxItems: Integer = 30): string;
function CveBookText(B: TCveBook): string;
function CveDevJson(D: TCveDev; MaxItems: Integer = 50): TJSONObject;
function CveAlertsFor(D: TCveDev; NewKev: TStrings): TAlertArray;
{ tự kiểm tra hằng ngày (PRO, Book.Auto): True nếu đã chạy }
function RunDueCve(NowT: TDateTime; out Alerts: TAlertArray; Emit: TEmitProc): Boolean;
{ tóm tắt một dòng cho Chi tiết thiết bị: '' nếu thiết bị chưa khai báo }
function CveLineFor(B: TCveBook; const Key, Ip: string): string;
{ nhận diện chỉ đọc một thiết bị (theo CheckScope, ghi audit.log): SNMP sysDescr (community đã cấu hình – không đoán),
  mô tả UPnP (SSDP), dòng chào SSH, tiêu đề Server HTTP. Ev = các chữ thu được; True nếu đoán được hãng + sản phẩm }
function IdentifyDevice(const Ip: string; out Ev, Src, Part, Vendor, Product, Version, Err: string): Boolean;
procedure DemoCveBook(B: TCveBook);
function UrlEnc(const S: string): string;

implementation

uses
  StrUtils, Math, DateUtils, RegExpr, jsonparser, tnk_sys, tnk_i18n, tnk_net, tnk_sock, tnk_ports, tnk_discover, tnk_model,
  tnk_pro, tnk_webtools;

type
  { số thực ghi gọn trong JSON ("12.5" thay vì "1.25E+001") }
  TJNum2 = class(TJSONFloatNumber)
  protected
    function GetAsJSON: TJSONStringType; override;
  end;

function TJNum2.GetAsJSON: TJSONStringType;
var
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  Result := FormatFloat('0.##', AsFloat, fs);
end;

function JF(V: Double): TJSONData;
begin
  Result := TJNum2.Create(V);
end;

{ ---------------------------------------------------------------- tiện ích }

function CveDir: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'cve';  {noi18n}
end;

function CveFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'cve.json';  {noi18n}
end;

function UrlEnc(const S: string): string;
const
  HexD: array[0..15] of Char = '0123456789ABCDEF';
var
  i: Integer;
  c: Char;
begin
  Result := '';
  for i := 1 to Length(S) do
  begin
    c := S[i];
    if c in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + c
    else
      Result := Result + '%' + HexD[Ord(c) shr 4] + HexD[Ord(c) and 15];
  end;
end;

function Fnv(const S: string): string;
var
  h: LongWord;
  i: Integer;
begin
  h := 2166136261;
  for i := 1 to Length(S) do
  begin
    h := h xor Ord(S[i]);
    h := LongWord(QWord(h) * 16777619);
  end;
  Result := LowerCase(IntToHex(h, 8));
end;

function CpeEscape(const S: string): string;
var
  i: Integer;
  c: Char;
  t: string;
begin
  t := LowerCase(Trim(S));
  if (t = '') or (t = '*') then
    Exit('*');
  if t = '-' then
    Exit('-');
  Result := '';
  for i := 1 to Length(t) do
  begin
    c := t[i];
    if c in ['a'..'z', '0'..'9', '_', '.', '-'] then
      Result := Result + c
    else if c in [' ', #9] then
      Result := Result + '_'
    else if Ord(c) >= 128 then
      Continue   // NVD chỉ dùng ASCII
    else
      Result := Result + '\' + c;
  end;
end;

function CpeUnescape(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    if (S[i] = '\') and (i < Length(S)) then
    begin
      Inc(i);
      Result := Result + S[i];
    end
    else
      Result := Result + S[i];
    Inc(i);
  end;
end;

function BuildCpe(const Part, Vendor, Product, Version: string): string;
var
  p: string;
begin
  p := LowerCase(Trim(Part));
  if (p <> 'h') and (p <> 'o') and (p <> 'a') then
    p := 'h';
  Result := 'cpe:2.3:' + p + ':' + CpeEscape(Vendor) + ':' + CpeEscape(Product) + ':' + CpeEscape(Version) + ':*:*:*:*:*:*:*';  {noi18n}
end;

{ tách theo ':' không có \ phía trước }
function SplitCpe(const Cpe: string): TStringArray;
var
  i: Integer;
  cur: string;
begin
  Result := nil;
  cur := '';
  i := 1;
  while i <= Length(Cpe) do
  begin
    if (Cpe[i] = '\') and (i < Length(Cpe)) then
    begin
      cur := cur + Cpe[i] + Cpe[i + 1];
      Inc(i, 2);
      Continue;
    end;
    if Cpe[i] = ':' then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := cur;
      cur := '';
    end
    else
      cur := cur + Cpe[i];
    Inc(i);
  end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := cur;
end;

function ParseCpe(const Cpe: string; out Part, Vendor, Product, Version: string): Boolean;
var
  f: TStringArray;
begin
  Part := '';
  Vendor := '';
  Product := '';
  Version := '';
  f := SplitCpe(Trim(Cpe));
  Result := (Length(f) = 13) and (LowerCase(f[0]) = 'cpe') and (f[1] = '2.3') and
    ((f[2] = 'h') or (f[2] = 'o') or (f[2] = 'a')) and (f[3] <> '') and (f[3] <> '*') and (f[4] <> '') and (f[4] <> '*');
  if not Result then
    Exit;
  Part := f[2];
  Vendor := CpeUnescape(f[3]);
  Product := CpeUnescape(f[4]);
  Version := CpeUnescape(f[5]);
  if Version = '*' then
    Version := '';
end;

function ValidCpe(const Cpe: string): Boolean;
var
  a, b, c, d: string;
begin
  Result := ParseCpe(Cpe, a, b, c, d);
end;

function TCveDev.EffCpe: string;
begin
  if Trim(Cpe) <> '' then
    Result := Trim(Cpe)
  else if (Vendor <> '') and (Product <> '') then
    Result := BuildCpe(Part, Vendor, Product, Version)
  else
    Result := '';
end;

function TCveDev.Title: string;
begin
  Result := Name;
  if Result = '' then
    Result := Ip;
  if Result = '' then
    Result := Key;
  if (Ip <> '') and (Ip <> Result) then
    Result := Result + ' (' + Ip + ')';
end;

function TCveDev.CountSev(Sev: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(Items) do
    if Items[i].Sev = Sev then
      Inc(Result);
end;

function TCveDev.KevCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(Items) do
    if Items[i].Kev then
      Inc(Result);
end;

function TCveDev.MaxSev: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(Items) do
    Result := Max(Result, Items[i].Sev);
end;

function SevOf(Score: Double): Integer;
begin
  if Score < 0 then
    Result := 0
  else if Score >= 9 then
    Result := 4
  else if Score >= 7 then
    Result := 3
  else if Score >= 4 then
    Result := 2
  else if Score > 0 then
    Result := 1
  else
    Result := 0;
end;

function SevName(Sev: Integer): string;
begin
  case Sev of
    1: Result := _('Thấp');
    2: Result := _('Trung bình');
    3: Result := _('Cao');
    4: Result := _('Nghiêm trọng');
  else
    Result := _('Chưa chấm');
  end;
end;

{ ---------------------------------------------------------------- sổ (cve.json) }

function ItemToJson(const X: TCveItem): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', X.Id);
  Result.Add('published', X.Published);
  Result.Add('score', JF(X.Score));
  Result.Add('sev', X.Sev);
  Result.Add('cvss', X.CvssVer);
  Result.Add('vector', X.Vector);
  Result.Add('kev', X.Kev);
  if X.Kev then
  begin
    Result.Add('kevAdded', X.KevAdded);
    Result.Add('kevDue', X.KevDue);
    Result.Add('ransomware', X.Ransom);
  end;
  Result.Add('status', X.Status);
  Result.Add('desc', X.Desc);
  Result.Add('refs', X.Refs);
end;

function ItemFromJson(O: TJSONObject): TCveItem;
begin
  Result := Default(TCveItem);
  Result.Id := O.Get('id', '');
  Result.Published := O.Get('published', '');
  Result.Score := O.Get('score', -1.0);
  Result.Sev := O.Get('sev', SevOf(Result.Score));
  Result.CvssVer := O.Get('cvss', '');
  Result.Vector := O.Get('vector', '');
  Result.Kev := O.Get('kev', False);
  Result.KevAdded := O.Get('kevAdded', '');
  Result.KevDue := O.Get('kevDue', '');
  Result.Ransom := O.Get('ransomware', False);
  Result.Status := O.Get('status', '');
  Result.Desc := O.Get('desc', '');
  Result.Refs := O.Get('refs', '');
end;

constructor TCveBook.Create;
begin
  Devs := TList.Create;
  CacheDays := CVE_DEF_CACHE_DAYS;
end;

destructor TCveBook.Destroy;
begin
  Clear;
  Devs.Free;
  inherited Destroy;
end;

procedure TCveBook.Clear;
var
  i: Integer;
begin
  for i := 0 to Devs.Count - 1 do
    TCveDev(Devs[i]).Free;
  Devs.Clear;
end;

function TCveBook.Count: Integer;
begin
  Result := Devs.Count;
end;

function TCveBook.Dev(I: Integer): TCveDev;
begin
  Result := TCveDev(Devs[I]);
end;

function TCveBook.Find(const KeyOrIp: string): TCveDev;
var
  i: Integer;
begin
  for i := 0 to Devs.Count - 1 do
    if SameText(Dev(i).Key, KeyOrIp) or ((KeyOrIp <> '') and (Dev(i).Ip = KeyOrIp)) or
      ((KeyOrIp <> '') and SameText(Dev(i).EffCpe, KeyOrIp)) then
      Exit(Dev(i));
  Result := nil;
end;

function TCveBook.Add(const Key: string): TCveDev;
begin
  Result := TCveDev.Create;
  Result.Key := Key;
  Result.Part := 'h';
  Devs.Add(Result);
end;

procedure TCveBook.Remove(D: TCveDev);
begin
  Devs.Remove(D);
  D.Free;
end;

function TCveBook.ApiKey: string;
begin
  if ApiKeyEnc = '' then
    Result := ''
  else
    Result := Unprotect(ApiKeyEnc);
end;

procedure TCveBook.SetApiKey(const K: string);
begin
  if Trim(K) = '' then
    ApiKeyEnc := ''
  else
    ApiKeyEnc := Protect(Trim(K));
end;

procedure TCveBook.Load(const FN: string);
var
  d: TJSONData;
  o, jo: TJSONObject;
  arr, it: TJSONArray;
  i, j: Integer;
  x: TCveDev;
begin
  Clear;
  if not FileExists(FN) then
    Exit;
  try
    d := GetJSON(ReadText(FN));
  except
    Exit;
  end;
  try
    if not (d is TJSONObject) then
      Exit;
    o := TJSONObject(d);
    ApiKeyEnc := o.Get('nvdKey', '');
    CacheDays := EnsureRange(o.Get('cacheDays', CVE_DEF_CACHE_DAYS), 1, 90);
    Auto := o.Get('auto', False);
    LastAuto := o.Get('lastAuto', 0.0);
    if o.Find('devices', arr) then
      for i := 0 to arr.Count - 1 do
      begin
        if not (arr[i] is TJSONObject) then
          Continue;
        jo := TJSONObject(arr[i]);
        x := Add(jo.Get('key', ''));
        x.Ip := jo.Get('ip', '');
        x.Name := jo.Get('name', '');
        x.Part := jo.Get('part', 'h');
        x.Vendor := jo.Get('vendor', '');
        x.Product := jo.Get('product', '');
        x.Version := jo.Get('version', '');
        x.Cpe := jo.Get('cpe', '');
        x.Source := jo.Get('source', '');
        x.Evidence := jo.Get('evidence', '');
        x.Checked := jo.Get('checked', 0.0);
        x.Err := jo.Get('error', '');
        x.Total := jo.Get('total', 0);
        x.KevKnown := jo.Get('kevKnown', '');
        if jo.Find('cves', it) then
          for j := 0 to it.Count - 1 do
            if it[j] is TJSONObject then
            begin
              SetLength(x.Items, Length(x.Items) + 1);
              x.Items[High(x.Items)] := ItemFromJson(TJSONObject(it[j]));
            end;
      end;
  finally
    d.Free;
  end;
end;

procedure TCveBook.Save(const FN: string);
var
  o, jo: TJSONObject;
  arr, it: TJSONArray;
  i, j: Integer;
  x: TCveDev;
begin
  o := TJSONObject.Create;
  try
    o.Add('nvdKey', ApiKeyEnc);
    o.Add('cacheDays', CacheDays);
    o.Add('auto', Auto);
    o.Add('lastAuto', LastAuto);
    arr := TJSONArray.Create;
    for i := 0 to Count - 1 do
    begin
      x := Dev(i);
      jo := TJSONObject.Create;
      jo.Add('key', x.Key);
      jo.Add('ip', x.Ip);
      jo.Add('name', x.Name);
      jo.Add('part', x.Part);
      jo.Add('vendor', x.Vendor);
      jo.Add('product', x.Product);
      jo.Add('version', x.Version);
      jo.Add('cpe', x.Cpe);
      jo.Add('source', x.Source);
      jo.Add('evidence', x.Evidence);
      jo.Add('checked', x.Checked);
      jo.Add('error', x.Err);
      jo.Add('total', x.Total);
      jo.Add('kevKnown', x.KevKnown);
      it := TJSONArray.Create;
      for j := 0 to High(x.Items) do
        it.Add(ItemToJson(x.Items[j]));
      jo.Add('cves', it);
      arr.Add(jo);
    end;
    o.Add('devices', arr);
    ForceDirectories(ExtractFileDir(FN));
    WriteText(FN, o.FormatJSON);
  finally
    o.Free;
  end;
end;

{ ---------------------------------------------------------------- nhận diện }

const
  { chuỗi hãng (OUI / UPnP, chữ thường, tìm theo chuỗi con) → vendor thường dùng trong NVD }
  VENDOR_MAP: array[0..43] of array[0..1] of string = (
    ('tp-link', 'tp-link'), ('tplink', 'tp-link'), ('cisco', 'cisco'), ('mikrotik', 'mikrotik'), ('routerboard', 'mikrotik'),
    ('ubiquiti', 'ui'), ('hikvision', 'hikvision'), ('dahua', 'dahuasecurity'), ('synology', 'synology'), ('qnap', 'qnap'),
    ('fortinet', 'fortinet'), ('juniper', 'juniper'), ('netgear', 'netgear'), ('d-link', 'dlink'), ('dlink', 'dlink'),
    ('zyxel', 'zyxel'), ('draytek', 'draytek'), ('asustek', 'asus'), ('asus', 'asus'), ('huawei', 'huawei'),
    ('aruba', 'arubanetworks'), ('hewlett packard enterprise', 'hpe'), ('hewlett', 'hp'), ('xiaomi', 'mi'), ('tenda', 'tenda'),
    ('totolink', 'totolink'), ('ruijie', 'ruijienetworks'), ('grandstream', 'grandstream'), ('yealink', 'yealink'),
    ('brother', 'brother'), ('canon', 'canon'), ('seiko epson', 'epson'), ('epson', 'epson'), ('lexmark', 'lexmark'),
    ('xerox', 'xerox'), ('ricoh', 'ricoh'), ('kyocera', 'kyocera'), ('sonicwall', 'sonicwall'), ('palo alto', 'paloaltonetworks'),
    ('sophos', 'sophos'), ('watchguard', 'watchguard'), ('linksys', 'linksys'), ('schneider', 'schneider-electric'),
    ('american power conversion', 'schneider-electric'));  {noi18n}

function NvdVendorOf(const Maker: string): string;
var
  m: string;
  i: Integer;
begin
  m := LowerCase(Maker);
  for i := 0 to High(VENDOR_MAP) do
    if Pos(VENDOR_MAP[i][0], m) > 0 then
      Exit(VENDOR_MAP[i][1]);
  Result := '';
end;

type
  TGuessRule = record
    Re: string;               // biểu thức chính quy (không phân biệt hoa thường); nhóm 1 = phiên bản (nếu có)
    Part, Vendor, Product: string;
  end;

const
  { dấu hiệu phổ biến trong sysDescr / tiêu đề Server / dòng chào SSH → CPE (tên vendor:product theo từ điển CPE của NVD) }
  RULES: array[0..21] of TGuessRule = (
    (Re: 'Cisco IOS XE Software.*?Version ([0-9][^ ,]*)'; Part: 'o'; Vendor: 'cisco'; Product: 'ios_xe'),
    (Re: 'Cisco IOS Software.*?Version ([0-9][^ ,]*)'; Part: 'o'; Vendor: 'cisco'; Product: 'ios'),
    (Re: 'Cisco Adaptive Security Appliance.*?Version ([0-9][^ ,]*)'; Part: 'o'; Vendor: 'cisco'; Product: 'adaptive_security_appliance_software'),
    (Re: 'RouterOS(?: v?([0-9][0-9.]*))?'; Part: 'o'; Vendor: 'mikrotik'; Product: 'routeros'),
    (Re: 'Forti(?:Gate|OS)[^0-9]*v?([0-9]+\.[0-9]+(?:\.[0-9]+)?)?'; Part: 'o'; Vendor: 'fortinet'; Product: 'fortios'),
    (Re: 'JUNOS ([0-9][0-9A-Za-z.\-]*)'; Part: 'o'; Vendor: 'juniper'; Product: 'junos'),
    (Re: 'EdgeOS v?([0-9][0-9.]*)'; Part: 'o'; Vendor: 'ui'; Product: 'edgeos'),
    (Re: 'DSM ([0-9]+\.[0-9]+(?:\.[0-9]+)?(?:-[0-9]+)?)'; Part: 'o'; Vendor: 'synology'; Product: 'diskstation_manager'),
    (Re: 'QTS ([0-9]+\.[0-9]+(?:\.[0-9]+)?)'; Part: 'o'; Vendor: 'qnap'; Product: 'qts'),
    (Re: 'OpenSSH[_ ]([0-9]+\.[0-9]+(?:p[0-9]+)?)'; Part: 'a'; Vendor: 'openbsd'; Product: 'openssh'),
    (Re: 'dropbear[_ ]([0-9]+\.[0-9]+(?:\.[0-9]+)?)'; Part: 'a'; Vendor: 'dropbear_ssh_project'; Product: 'dropbear_ssh'),
    (Re: 'lighttpd/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'lighttpd'; Product: 'lighttpd'),
    (Re: 'nginx/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'f5'; Product: 'nginx'),
    (Re: 'Apache/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'apache'; Product: 'http_server'),
    (Re: 'Microsoft-IIS/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'microsoft'; Product: 'internet_information_services'),
    (Re: 'Boa/([0-9][0-9.a-z]*)'; Part: 'a'; Vendor: 'boa'; Product: 'boa'),
    (Re: 'mini_httpd/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'acme'; Product: 'mini_httpd'),
    (Re: 'GoAhead-Webs(?:/([0-9][0-9.]*))?'; Part: 'a'; Vendor: 'embedthis'; Product: 'goahead'),
    (Re: 'RomPager/([0-9][0-9.]*)'; Part: 'a'; Vendor: 'allegrosoft'; Product: 'rompager'),
    (Re: 'micro_httpd'; Part: 'a'; Vendor: 'acme'; Product: 'micro_httpd'),
    (Re: 'Vigor ?([0-9]{3,4}[a-z]*)'; Part: 'h'; Vendor: 'draytek'; Product: 'vigor'),
    (Re: 'Samba ([0-9]+\.[0-9]+\.[0-9]+)'; Part: 'a'; Vendor: 'samba'; Product: 'samba'));  {noi18n}

function GuessFromText(const Txt: string; out Part, Vendor, Product, Version: string): Boolean;
var
  re: TRegExpr;
  i: Integer;
  parts: TStringArray;
  v: string;
begin
  Part := '';
  Vendor := '';
  Product := '';
  Version := '';
  Result := False;
  if Trim(Txt) = '' then
    Exit;
  re := TRegExpr.Create;
  try
    re.ModifierI := True;
    for i := 0 to High(RULES) do
    begin
      re.Expression := RULES[i].Re;
      if re.Exec(Txt) then
      begin
        Part := RULES[i].Part;
        Vendor := RULES[i].Vendor;
        Product := RULES[i].Product;
        if re.SubExprMatchCount >= 1 then
          Version := LowerCase(re.Match[1]);
        if (Vendor = 'draytek') and (Version <> '') then
        begin
          // DrayTek: model nằm ở tên sản phẩm (vigor2925), firmware là hệ điều hành riêng
          Part := 'h';
          Product := 'vigor' + Version;
          Version := '';
        end;
        Exit(True);
      end;
    end;
  finally
    re.Free;
  end;
  // UPnP / nhập dạng "hãng|model|số model"
  parts := Txt.Split(['|']);
  if Length(parts) >= 2 then
  begin
    v := NvdVendorOf(parts[0]);
    if v = '' then
      v := LowerCase(Trim(parts[0]));
    Vendor := v;
    Product := LowerCase(Trim(parts[1] + IfThen((Length(parts) >= 3) and (Trim(parts[2]) <> '') and
      (Pos(LowerCase(Trim(parts[2])), LowerCase(parts[1])) = 0), ' ' + Trim(parts[2]), '')));
    Product := StringReplace(Product, ' ', '_', [rfReplaceAll]);
    Part := 'h';
    Result := (Vendor <> '') and (Product <> '');
  end;
end;

{ ---------------------------------------------------------------- NVD / KEV }

function MetricOf(Metrics: TJSONObject; const Key: string; out Score: Double; out Sev, Ver, Vec: string): Boolean;
var
  arr: TJSONArray;
  i, best: Integer;
  m, cd: TJSONObject;
begin
  Result := False;
  Score := -1;
  Sev := '';
  Ver := '';
  Vec := '';
  if (Metrics = nil) or not Metrics.Find(Key, arr) or (arr.Count = 0) then
    Exit;
  // ưu tiên điểm "Primary" (do NVD chấm), không có thì lấy mục đầu
  best := 0;
  for i := 0 to arr.Count - 1 do
    if (arr[i] is TJSONObject) and (TJSONObject(arr[i]).Get('type', '') = 'Primary') then
    begin
      best := i;
      Break;
    end;
  if not (arr[best] is TJSONObject) then
    Exit;
  m := TJSONObject(arr[best]);
  if not m.Find('cvssData', cd) then
    Exit;
  Score := cd.Get('baseScore', -1.0);
  Sev := cd.Get('baseSeverity', m.Get('baseSeverity', ''));
  Ver := cd.Get('version', '');
  Vec := cd.Get('vectorString', '');
  Result := Score >= 0;
end;

function ParseNvd(const Json: string; var A: TCveItems; out Err: string): Integer;
var
  d: TJSONData;
  o, c, mt: TJSONObject;
  vul, ds, rf: TJSONArray;
  i, j, nref: Integer;
  x: TCveItem;
  sc: Double;
  sv, ver, vec: string;
begin
  Err := '';
  Result := -1;
  try
    d := GetJSON(Json);
  except
    on E: Exception do
    begin
      Err := _('Phản hồi NVD không phải JSON hợp lệ.');
      Exit;
    end;
  end;
  try
    if not (d is TJSONObject) then
    begin
      Err := _('Phản hồi NVD không đúng dạng.');
      Exit;
    end;
    o := TJSONObject(d);
    if not o.Find('vulnerabilities', vul) then
    begin
      Err := o.Get('message', _('Phản hồi NVD không đúng dạng.'));
      Exit;
    end;
    Result := o.Get('totalResults', vul.Count);
    for i := 0 to vul.Count - 1 do
    begin
      if not (vul[i] is TJSONObject) or not TJSONObject(vul[i]).Find('cve', c) then
        Continue;
      x := Default(TCveItem);
      x.Id := c.Get('id', '');
      if x.Id = '' then
        Continue;
      x.Published := Copy(c.Get('published', ''), 1, 10);
      x.Status := c.Get('vulnStatus', '');
      if c.Find('descriptions', ds) then
        for j := 0 to ds.Count - 1 do
          if (ds[j] is TJSONObject) and (TJSONObject(ds[j]).Get('lang', '') = 'en') then
          begin
            x.Desc := Copy(TJSONObject(ds[j]).Get('value', ''), 1, 600);
            Break;
          end;
      x.Score := -1;
      mt := nil;
      c.Find('metrics', mt);
      if MetricOf(mt, 'cvssMetricV40', sc, sv, ver, vec) or MetricOf(mt, 'cvssMetricV31', sc, sv, ver, vec) or  {noi18n}
        MetricOf(mt, 'cvssMetricV30', sc, sv, ver, vec) then  {noi18n}
      begin
        x.Score := sc;
        x.CvssVer := ver;
        x.Vector := vec;
      end
      else if MetricOf(mt, 'cvssMetricV2', sc, sv, ver, vec) then  {noi18n}
      begin
        // CVSS v2 dùng thang khác (không có Nghiêm trọng) – vẫn hiện điểm, mức theo điểm
        x.Score := sc;
        x.CvssVer := ver;
        x.Vector := vec;
      end;
      x.Sev := SevOf(x.Score);
      if c.Get('cisaExploitAdd', '') <> '' then
      begin
        x.Kev := True;
        x.KevAdded := c.Get('cisaExploitAdd', '');
        x.KevDue := c.Get('cisaActionDue', '');
      end;
      nref := 0;
      if c.Find('references', rf) then
        for j := 0 to rf.Count - 1 do
          if (rf[j] is TJSONObject) and (nref < 4) then
          begin
            x.Refs := x.Refs + IfThen(x.Refs <> '', ' ') + TJSONObject(rf[j]).Get('url', '');
            Inc(nref);
          end;
      SetLength(A, Length(A) + 1);
      A[High(A)] := x;
    end;
  finally
    d.Free;
  end;
end;

function KevCacheFile: string;
begin
  Result := IncludeTrailingPathDelimiter(CveDir) + 'kev.json';  {noi18n}
end;

function KevAge: Double;
var
  t: TDateTime;
begin
  if GetEnvironmentVariable('TNK_KEV_FILE') <> '' then  {noi18n}
    Exit(0);
  if not FileExists(KevCacheFile) or not FileAge(KevCacheFile, t) then
    Exit(-1);
  Result := Now - t;
end;

{ chạy curl GET (khoá NVD qua tệp cấu hình tạm – không lộ trên dòng lệnh, không ghi nhật ký) }
function CurlGet(const Url, ApiKey: string; TimeoutMs: Integer; out Body: string; out Code: Integer): Boolean;
var
  cfg, outp, m: string;
  rc, p: Integer;
  fs: TFileStream;
begin
  Body := '';
  Code := 0;
  cfg := '';
  m := #10 + 'TNKHTTP:';  {noi18n}
  if ApiKey <> '' then
  begin
    cfg := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tnk-nvd-' + IntToHex(Random($7FFFFFFF), 8) + '.cfg';  {noi18n}
    fs := TFileStream.Create(cfg, fmCreate);
    try
      outp := 'header = "apiKey: ' + StringReplace(StringReplace(ApiKey, '\', '', [rfReplaceAll]), '"', '', [rfReplaceAll]) + '"' + #10;  {noi18n}
      fs.WriteBuffer(outp[1], Length(outp));
    finally
      fs.Free;
    end;
  end;
  try
    if cfg <> '' then
      rc := Curl(['-K', cfg, '-A', 'tNetKit', '-w', m + '%{http_code}', Url], outp, TimeoutMs)  {noi18n}
    else
      rc := Curl(['-A', 'tNetKit', '-w', m + '%{http_code}', Url], outp, TimeoutMs);  {noi18n}
  finally
    if cfg <> '' then
      DeleteFile(cfg);
  end;
  p := RPos(m, outp);
  if p > 0 then
  begin
    Code := StrToIntDef(Trim(Copy(outp, p + Length(m), 8)), 0);
    Body := Copy(outp, 1, p - 1);
  end
  else
    Body := outp;
  Result := (rc = 0) and (Code >= 200) and (Code < 300);
end;

function LoadKev(Ids: TStringList; Refresh: Boolean; out Err: string): Boolean;
var
  src, body, u: string;
  code: Integer;
  d: TJSONData;
  arr: TJSONArray;
  i: Integer;
  jo: TJSONObject;
begin
  Err := '';
  Ids.Clear;
  Ids.Sorted := False;
  src := GetEnvironmentVariable('TNK_KEV_FILE');  {noi18n}
  if src <> '' then
    body := ReadText(src)
  else
  begin
    if Refresh or (KevAge < 0) or (KevAge > 1) then
    begin
      u := GetEnvironmentVariable('TNK_KEV_URL');  {noi18n}
      if u = '' then
        u := KEV_URL;
      if CurlGet(u, '', 60000, body, code) and (Pos('"vulnerabilities"', body) > 0) then  {noi18n}
      begin
        ForceDirectories(CveDir);
        WriteText(KevCacheFile, body);
      end
      else
        Err := Format(_('Không tải được danh mục CISA KEV (%s) – dùng bản đã lưu nếu có.'), [IfThen(code > 0, 'HTTP ' + IntToStr(code), Copy(Trim(body), 1, 120))]);  {noi18n}
    end;
    if FileExists(KevCacheFile) then
      body := ReadText(KevCacheFile)
    else
      body := '';
  end;
  if body = '' then
  begin
    if Err = '' then
      Err := _('Chưa có danh mục CISA KEV.');
    Exit(False);
  end;
  try
    d := GetJSON(body);
  except
    Err := _('Danh mục CISA KEV hỏng.');
    Exit(False);
  end;
  try
    if (d is TJSONObject) and TJSONObject(d).Find('vulnerabilities', arr) then
      for i := 0 to arr.Count - 1 do
        if arr[i] is TJSONObject then
        begin
          jo := TJSONObject(arr[i]);
          if jo.Get('cveID', '') <> '' then
            Ids.Add(UpperCase(jo.Get('cveID', '')) + '=' + jo.Get('dateAdded', '') + '|' + jo.Get('dueDate', '') + '|' +
              jo.Get('knownRansomwareCampaignUse', ''));
        end;
  finally
    d.Free;
  end;
  Ids.Sort;
  Ids.Sorted := True;
  Result := Ids.Count > 0;
end;

procedure ApplyKev(var A: TCveItems; Kev: TStringList);
var
  i, k: Integer;
  v: TStringArray;
begin
  if Kev = nil then
    Exit;
  for i := 0 to High(A) do
  begin
    k := Kev.IndexOfName(UpperCase(A[i].Id));
    if k < 0 then
      Continue;
    A[i].Kev := True;
    v := Kev.ValueFromIndex[k].Split(['|']);
    if Length(v) >= 1 then
      A[i].KevAdded := v[0];
    if Length(v) >= 2 then
      A[i].KevDue := v[1];
    if Length(v) >= 3 then
      A[i].Ransom := SameText(v[2], 'Known');  {noi18n}
  end;
end;

var
  LastNvdTick: QWord = 0;

function NvdLookup(const Cpe, ApiKey: string; CacheDays: Integer; Force: Boolean; out A: TCveItems; out Total: Integer;
  out Err: string; out FromCache: Boolean): Boolean;
var
  cache, src, body, base, u, pv, pp, pver, pt: string;
  code, start, tot, page, gap: Integer;
  d: TJSONData;
  o: TJSONObject;
  arr: TJSONArray;
  i: Integer;
  t: TDateTime;
begin
  A := nil;
  Total := 0;
  Err := '';
  FromCache := False;
  Result := False;
  if not ValidCpe(Cpe) then
  begin
    Err := _('Tên CPE không hợp lệ (dạng cpe:2.3:h|o|a:hãng:sản phẩm:phiên bản:…).');
    Exit;
  end;
  // tệp mẫu (kiểm thử): một tệp cho mọi CPE, hoặc thư mục <vendor>_<product>.json
  src := GetEnvironmentVariable('TNK_NVD_FILE');  {noi18n}
  if src <> '' then
  begin
    if DirectoryExists(src) then
    begin
      ParseCpe(Cpe, pt, pv, pp, pver);
      src := IncludeTrailingPathDelimiter(src) + pv + '_' + pp + '.json';  {noi18n}
      if not FileExists(src) then
      begin
        Result := True;   // không có tệp = không có CVE
        Exit;
      end;
    end;
    Total := ParseNvd(ReadText(src), A, Err);
    Result := Total >= 0;
    Exit;
  end;
  cache := IncludeTrailingPathDelimiter(CveDir) + 'nvd-' + Fnv(LowerCase(Cpe)) + '.json';  {noi18n}
  if not Force and FileExists(cache) and FileAge(cache, t) and (Now - t < Max(1, CacheDays)) then
  begin
    try
      d := GetJSON(ReadText(cache));
      try
        if (d is TJSONObject) and SameText(TJSONObject(d).Get('cpe', ''), Cpe) then
        begin
          o := TJSONObject(d);
          Total := o.Get('total', 0);
          if o.Find('cves', arr) then
            for i := 0 to arr.Count - 1 do
              if arr[i] is TJSONObject then
              begin
                SetLength(A, Length(A) + 1);
                A[High(A)] := ItemFromJson(TJSONObject(arr[i]));
              end;
          FromCache := True;
          Exit(True);
        end;
      finally
        d.Free;
      end;
    except
      // nhớ đệm hỏng – tra lại
    end;
  end;
  base := GetEnvironmentVariable('TNK_NVD_URL');  {noi18n}
  if base = '' then
    base := NVD_API;
  start := 0;
  page := 0;
  tot := 0;
  repeat
    // giới hạn lượt NVD: không khoá 5 yêu cầu / 30 giây (nghỉ 6 giây), có khoá 50 / 30 giây
    if ApiKey <> '' then
      gap := 700
    else
      gap := 6000;
    if GetEnvironmentVariable('TNK_NVD_URL') <> '' then  {noi18n}
      gap := 0;
    while (LastNvdTick > 0) and (GetTickCount64 - LastNvdTick < QWord(gap)) do
      Sleep(100);
    u := base + '?virtualMatchString=' + UrlEnc(Cpe) + '&noRejected&resultsPerPage=2000&startIndex=' + IntToStr(start);  {noi18n}
    LastNvdTick := GetTickCount64;
    if not CurlGet(u, ApiKey, 60000, body, code) then
    begin
      if code = 403 then
        Err := _('NVD từ chối (HTTP 403) – quá giới hạn lượt hoặc khoá API sai. Chờ 30 giây rồi thử lại, hoặc nhập khoá API NVD.')
      else if code = 404 then
        Err := _('NVD không nhận CPE này (HTTP 404) – kiểm tra tên hãng / sản phẩm.')
      else if code > 0 then
        Err := 'NVD HTTP ' + IntToStr(code)  {noi18n}
      else
        Err := _('Không kết nối được NVD: ') + Copy(Trim(body), 1, 160);
      Exit;
    end;
    tot := ParseNvd(body, A, Err);
    if tot < 0 then
      Exit;
    Inc(start, 2000);
    Inc(page);
  until (start >= tot) or (page >= 5);
  Total := tot;
  // ghi nhớ đệm
  o := TJSONObject.Create;
  try
    o.Add('cpe', Cpe);
    o.Add('fetched', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));
    o.Add('total', Total);
    arr := TJSONArray.Create;
    for i := 0 to High(A) do
      arr.Add(ItemToJson(A[i]));
    o.Add('cves', arr);
    ForceDirectories(CveDir);
    WriteText(cache, o.AsJSON);
  finally
    o.Free;
  end;
  Result := True;
end;

procedure SortItems(var A: TCveItems);
var
  i, j: Integer;
  t: TCveItem;

  function Before(const X, Y: TCveItem): Boolean;
  begin
    if X.Kev <> Y.Kev then
      Exit(X.Kev);
    if X.Score <> Y.Score then
      Exit(X.Score > Y.Score);
    Result := X.Published > Y.Published;
  end;

begin
  for i := 1 to High(A) do
  begin
    t := A[i];
    j := i - 1;
    while (j >= 0) and Before(t, A[j]) do
    begin
      A[j + 1] := A[j];
      Dec(j);
    end;
    A[j + 1] := t;
  end;
end;

function CheckCveDev(D: TCveDev; Book: TCveBook; Force: Boolean; Kev: TStringList; NewKev: TStrings; out Err: string): Boolean;
var
  a: TCveItems;
  tot, i: Integer;
  fc, wasChecked: Boolean;
  known: TStringList;
  cpe: string;
begin
  cpe := D.EffCpe;
  if cpe = '' then
  begin
    Err := _('Chưa có hãng / sản phẩm hoặc CPE – bấm Sửa… để nhập.');
    D.Err := Err;
    Exit(False);
  end;
  Result := NvdLookup(cpe, Book.ApiKey, Book.CacheDays, Force, a, tot, Err, fc);
  if not Result then
  begin
    D.Err := Err;
    Exit;
  end;
  ApplyKev(a, Kev);
  SortItems(a);
  wasChecked := D.Checked > 0;
  D.Items := a;
  D.Total := tot;
  D.Checked := Now;
  D.Err := '';
  known := TStringList.Create;
  try
    known.CommaText := D.KevKnown;
    for i := 0 to High(a) do
      if a[i].Kev and (known.IndexOf(a[i].Id) < 0) then
      begin
        if wasChecked and (NewKev <> nil) then
          NewKev.Add(a[i].Id);
        known.Add(a[i].Id);
      end;
    D.KevKnown := known.CommaText;
  finally
    known.Free;
  end;
end;

function CveAdvice(D: TCveDev): string;
var
  k, c, h: Integer;
begin
  if D.Checked = 0 then
    Exit(_('Chưa đối chiếu. Bấm TRA NVD (cần Internet).'));
  k := D.KevCount;
  c := D.CountSev(4);
  h := D.CountSev(3);
  if Length(D.Items) = 0 then
    Exit(_('NVD không có CVE khớp CPE này. Kiểm tra lại tên hãng / sản phẩm / phiên bản (không có kết quả không có nghĩa là an toàn) và vẫn cập nhật firmware định kỳ.'));
  Result := '';
  if k > 0 then
    Result := Format(_('ƯU TIÊN: %d lỗ hổng đang bị khai thác thực tế (CISA KEV). Cập nhật firmware / phần mềm lên bản đã vá ngay; CISA yêu cầu cơ quan Mỹ khắc phục trước hạn ghi trong danh mục (BOD 22-01).'), [k]) + LineEnding;
  if (c > 0) or (h > 0) then
    Result := Result + Format(_('%d nghiêm trọng · %d cao: cập nhật lên bản mới nhất của hãng (xem link tham chiếu / bản tin bảo mật của hãng).'), [c, h]) + LineEnding;
  Result := Result + _('Nếu hãng không còn phát hành bản vá cho model này (hết hỗ trợ – EoL / EoS): lên kế hoạch thay thiết bị.') + LineEnding +
    _('Trong lúc chờ: không mở giao diện quản trị ra Internet, tắt dịch vụ không dùng (UPnP, Telnet, quản trị từ xa), đổi mật khẩu mặc định, tách thiết bị vào mạng riêng (VLAN).') + LineEnding +
    _('Kết quả dựa trên CPE – lỗ hổng có thể chỉ ảnh hưởng một số phiên bản / cấu hình: đối chiếu phiên bản đang chạy với mô tả của từng CVE.');
end;

function CveDevText(D: TCveDev; MaxItems: Integer): string;
var
  i: Integer;
begin
  Result := D.Title + LineEnding + 'CPE: ' + D.EffCpe + LineEnding;  {noi18n}
  if D.Err <> '' then
    Result := Result + _('Lỗi: ') + D.Err + LineEnding;
  if D.Checked = 0 then
    Exit(Result + _('Chưa đối chiếu.') + LineEnding);
  Result := Result + Format(_('Kiểm tra lúc %s · %d CVE (nghiêm trọng %d · cao %d · trung bình %d · thấp %d) · KEV %d'),
    [FormatDateTime('dd"/"mm"/"yyyy hh:nn', D.Checked), Length(D.Items), D.CountSev(4), D.CountSev(3), D.CountSev(2),
     D.CountSev(1), D.KevCount]) + LineEnding;
  for i := 0 to Min(High(D.Items), MaxItems - 1) do
    with D.Items[i] do
      Result := Result + Format('  %-16s %-5s %-13s %s%s', [Id, IfThen(Score >= 0, FormatFloat('0.0', Score), '–'),
        SevName(Sev), Published, IfThen(Kev, '  KEV ' + KevAdded, '')]) + LineEnding;  {noi18n}
  if Length(D.Items) > MaxItems then
    Result := Result + Format(_('  … và %d CVE khác'), [Length(D.Items) - MaxItems]) + LineEnding;
  Result := Result + LineEnding + CveAdvice(D) + LineEnding;
end;

function CveBookText(B: TCveBook): string;
var
  i: Integer;
  x: TCveDev;
begin
  if B.Count = 0 then
    Exit(_('Chưa khai báo thiết bị nào để đối chiếu lỗ hổng.') + LineEnding);
  Result := '';
  for i := 0 to B.Count - 1 do
  begin
    x := B.Dev(i);
    Result := Result + Format('%-30s %-48s ', [Copy(x.Title, 1, 30), Copy(x.EffCpe, 1, 48)]);  {noi18n}
    if x.Checked = 0 then
      Result := Result + _('chưa đối chiếu')
    else
      Result := Result + Format(_('%d CVE · NT %d · cao %d · KEV %d'), [Length(x.Items), x.CountSev(4), x.CountSev(3), x.KevCount]);
    Result := Result + LineEnding;
  end;
end;

function CveDevJson(D: TCveDev; MaxItems: Integer): TJSONObject;
var
  arr: TJSONArray;
  i: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('device', D.Title);
  Result.Add('key', D.Key);
  Result.Add('ip', D.Ip);
  Result.Add('cpe', D.EffCpe);
  Result.Add('source', D.Source);
  if D.Checked > 0 then
    Result.Add('checked', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', D.Checked))
  else
    Result.Add('checked', TJSONNull.Create);
  if D.Err <> '' then
    Result.Add('error', D.Err);
  Result.Add('total', Length(D.Items));
  Result.Add('critical', D.CountSev(4));
  Result.Add('high', D.CountSev(3));
  Result.Add('medium', D.CountSev(2));
  Result.Add('low', D.CountSev(1));
  Result.Add('kev', D.KevCount);
  arr := TJSONArray.Create;
  for i := 0 to Min(High(D.Items), MaxItems - 1) do
    arr.Add(ItemToJson(D.Items[i]));
  Result.Add('cves', arr);
  Result.Add('advice', CveAdvice(D));
end;

function CveAlertsFor(D: TCveDev; NewKev: TStrings): TAlertArray;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to NewKev.Count - 1 do
    AddAlert(Result, akCve, 2, 'cve:' + D.Key + ':' + NewKev[i], D.Ip,  {noi18n}
      Format(_('CVE đang bị khai thác (KEV) cho thiết bị %s: %s'), [D.Title, NewKev[i]]),
      _('CISA vừa đưa vào danh mục lỗ hổng bị khai thác thực tế. Cập nhật firmware / phần mềm ngay.') + ' ' + NVD_DETAIL + NewKev[i]);
end;

function RunDueCve(NowT: TDateTime; out Alerts: TAlertArray; Emit: TEmitProc): Boolean;
var
  b: TCveBook;
  kev, nk: TStringList;
  i, j: Integer;
  err: string;
  al: TAlertArray;
begin
  Result := False;
  Alerts := nil;
  if not ProAllowed(pfCveWatch) then
    Exit;
  b := TCveBook.Create;
  kev := TStringList.Create;
  nk := TStringList.Create;
  try
    b.Load(CveFile);
    if not b.Auto or (b.Count = 0) or (NowT - b.LastAuto < 1) then
      Exit;
    b.LastAuto := NowT;
    b.Save(CveFile);   // ghi trước – lỗi mạng không làm thử lại liên tục
    AuditLog('cve', 'auto ' + IntToStr(b.Count));  {noi18n}
    LoadKev(kev, True, err);
    if (err <> '') and Assigned(Emit) then
      Emit(err);
    for i := 0 to b.Count - 1 do
    begin
      nk.Clear;
      if CheckCveDev(b.Dev(i), b, False, kev, nk, err) then
      begin
        al := CveAlertsFor(b.Dev(i), nk);
        for j := 0 to High(al) do
        begin
          SetLength(Alerts, Length(Alerts) + 1);
          Alerts[High(Alerts)] := al[j];
        end;
      end
      else if Assigned(Emit) then
        Emit(b.Dev(i).Title + ': ' + err);
    end;
    b.Save(CveFile);
    Result := True;
  finally
    nk.Free;
    kev.Free;
    b.Free;
  end;
end;

function CveLineFor(B: TCveBook; const Key, Ip: string): string;
var
  d: TCveDev;
begin
  Result := '';
  if B = nil then
    Exit;
  d := B.Find(Key);
  if d = nil then
    d := B.Find(Ip);
  if d = nil then
    Exit;
  if d.Checked = 0 then
    Exit(_('chưa đối chiếu') + ' · ' + d.EffCpe);
  if Length(d.Items) = 0 then
    Exit(_('không có CVE khớp') + ' · ' + FormatDateTime('dd"/"mm"/"yyyy', d.Checked));
  Result := Format(_('%d CVE · nghiêm trọng %d · cao %d'), [Length(d.Items), d.CountSev(4), d.CountSev(3)]);
  if d.KevCount > 0 then
    Result := Result + ' · ' + Format(_('%d đang bị khai thác (KEV)'), [d.KevCount]);
end;

{ ---------------------------------------------------------------- nhận diện chỉ đọc }

function IdentifyDevice(const Ip: string; out Ev, Src, Part, Vendor, Product, Version, Err: string): Boolean;
var
  a: TIPv4;
  blocked, t: string;
  info: TSnmpSystem;
  ss: TSsdpArray;
  i: Integer;
  p2, v2, pr2, ver2: string;
  Identified: Boolean;

  procedure Note(const S, Tag: string);
  begin
    if Trim(S) <> '' then
      Ev := Ev + IfThen(Ev <> '', LineEnding) + Tag + ': ' + Trim(S);
  end;

  function Try_(const S, Tag: string): Boolean;
  begin
    Result := (not Identified) and GuessFromText(S, p2, v2, pr2, ver2);
    if Result then
    begin
      Part := p2;
      Vendor := v2;
      Product := pr2;
      Version := ver2;
      Src := Tag;
      Identified := True;
    end;
  end;

begin
  Ev := '';
  Src := '';
  Part := '';
  Vendor := '';
  Product := '';
  Version := '';
  Err := '';
  Identified := False;
  Result := False;
  if not StrToIp(Trim(Ip), a) then
  begin
    Err := _('Địa chỉ IP không hợp lệ.');
    Exit;
  end;
  if not CheckScope(Trim(Ip), Store.Settings, blocked) then
  begin
    Err := blocked;
    Exit;
  end;
  AuditLog('cve-identify', Ip);  {noi18n}
  // 1. SNMP – chỉ khi đã cấu hình community (không đoán)
  if Store.Settings.SnmpCommunity <> '' then
    if SnmpGetSystem(a, Store.Settings.SnmpCommunity, 2500, info) then
    begin
      Note(info.Descr, 'SNMP sysDescr');  {noi18n}
      Try_(info.Descr, 'snmp');  {noi18n}
    end;
  // 2. UPnP (SSDP): hãng | model | số model
  ss := SsdpDiscover(2500, nil);
  for i := 0 to High(ss) do
    if ss[i].Ip = a then
    begin
      SetLength(ss, 1);
      ss[0] := ss[i];
      SsdpFetchDetails(ss, nil);
      t := ss[0].Manufacturer + '|' + ss[0].ModelName + '|' + ss[0].ModelNumber;
      if (ss[0].Manufacturer <> '') or (ss[0].ModelName <> '') then
        Note(t, 'UPnP');  {noi18n}
      Note(ss[0].Server, 'UPnP Server');  {noi18n}
      if not Try_(ss[0].Server, 'upnp') and (ss[0].Manufacturer <> '') and (ss[0].ModelName <> '') then  {noi18n}
        Try_(t, 'upnp');  {noi18n}
      Break;
    end;
  // 3. dòng chào SSH · tiêu đề Server HTTP
  t := TcpBanner(a, 22, 2000);
  Note(t, 'SSH');  {noi18n}
  Try_(t, 'ssh');  {noi18n}
  t := TcpBanner(a, 80, 2000, BannerProbe(80));
  i := Pos('Server:', t);  {noi18n}
  if i > 0 then
    t := Copy(t, i, 80);
  Note(t, 'HTTP');  {noi18n}
  Try_(t, 'http');  {noi18n}
  Result := Identified;
  if not Result and (Ev = '') then
    Err := _('Thiết bị không trả lời SNMP / UPnP / SSH / HTTP – nhập tay hãng, model, firmware (xem nhãn dưới đáy thiết bị hoặc trang quản trị).')
  else if not Result then
    Err := _('Không đoán được hãng / sản phẩm từ dữ liệu thu được – nhập tay (dữ liệu nhận diện ở dưới).');
end;

{ ---------------------------------------------------------------- bản mẫu }

procedure DemoCveBook(B: TCveBook);

  procedure Item(D: TCveDev; const AId, APub: string; AScore: Double; AKev: Boolean; const ADesc: string);
  var
    x: TCveItem;
  begin
    x := Default(TCveItem);
    x.Id := AId;
    x.Published := APub;
    x.Score := AScore;
    x.Sev := SevOf(AScore);
    x.CvssVer := '3.1';  {noi18n}
    x.Kev := AKev;
    if AKev then
      x.KevAdded := APub;
    x.Desc := ADesc;
    x.Status := 'Analyzed';  {noi18n}
    SetLength(D.Items, Length(D.Items) + 1);
    D.Items[High(D.Items)] := x;
  end;

var
  d: TCveDev;
begin
  B.Clear;
  // dữ liệu MINH HOẠ (mã CVE-2099-… không có thật) – chỉ để chụp ảnh giao diện
  d := B.Add('E4:8D:8C:12:34:01');
  d.Ip := '192.168.1.1';
  d.Name := _('Router tầng 1');
  d.Part := 'o';
  d.Vendor := 'example';
  d.Product := 'gw100_firmware';
  d.Version := '1.2.3';
  d.Source := 'upnp';  {noi18n}
  d.Evidence := 'Example Networks|GW100|1.2.3';  {noi18n}
  d.Checked := Now - 0.2;
  Item(d, 'CVE-2099-10001', '2099-03-14', 9.8, True, 'Demo: command injection in the web management interface (sample data).');  {noi18n}
  Item(d, 'CVE-2099-10002', '2099-02-02', 8.8, False, 'Demo: authentication bypass in UPnP service (sample data).');  {noi18n}
  Item(d, 'CVE-2099-10003', '2099-01-20', 6.5, False, 'Demo: cross-site scripting in settings page (sample data).');  {noi18n}
  Item(d, 'CVE-2099-10004', '2098-11-05', 4.3, False, 'Demo: information disclosure via debug page (sample data).');  {noi18n}
  d.Total := 4;
  d.KevKnown := 'CVE-2099-10001';  {noi18n}
  d := B.Add('00:11:32:AB:CD:02');
  d.Ip := '192.168.1.2';
  d.Name := _('NAS lưu trữ');
  d.Part := 'o';
  d.Vendor := 'example';
  d.Product := 'nas_os';
  d.Version := '7.1';
  d.Source := 'snmp';  {noi18n}
  d.Evidence := 'Example NAS OS 7.1';  {noi18n}
  d.Checked := Now - 1.1;
  Item(d, 'CVE-2099-20011', '2099-04-01', 7.5, False, 'Demo: path traversal in file station (sample data).');  {noi18n}
  Item(d, 'CVE-2099-20012', '2099-02-17', 5.3, False, 'Demo: weak session handling (sample data).');  {noi18n}
  d.Total := 2;
  d := B.Add('BC:AD:28:11:22:31');
  d.Ip := '192.168.1.31';
  d.Name := _('Camera cổng chính');
  d.Part := 'h';
  d.Vendor := 'example';
  d.Product := 'cam_x2';
  d.Source := 'manual';  {noi18n}
  d.Checked := Now - 3;
  d := B.Add('30:05:5C:45:67:20');
  d.Ip := '192.168.1.20';
  d.Name := _('Máy in phòng kế toán');
  d.Part := 'h';
  d.Vendor := 'example';
  d.Product := 'printer_p5';
  d.Source := 'manual';  {noi18n}
end;

end.
