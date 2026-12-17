{ tKit Smart – đọc S.M.A.R.T. & đánh giá sức khoẻ ổ cứng (HDD, SSD SATA, NVMe, ổ USB qua cầu SAT).
  Unit CHUNG của các app máy tính tinsoftware (tFolderAudit; sau này tNetKit gom nhiều máy) – không LCL, chỉ RTL / FCL.
  • Windows: \\.\PhysicalDriveN – IOCTL_STORAGE_QUERY_PROPERTY (tên, serial, loại bus, SSD/HDD), SATA: SMART_RCV_DRIVE_DATA
    → dự phòng IOCTL_ATA_PASS_THROUGH, USB: SCSI pass-through (lệnh SAT ATA 16 / 12), NVMe: bản ghi sức khoẻ (log 02h)
    qua StorageDeviceProtocolSpecificProperty. Cần quyền quản trị (không có thì chỉ có tên / dung lượng).
  • Linux / macOS / NAS: smartctl -j (smartmontools) – cần root; không có smartctl thì chỉ liệt kê ổ.
  • CHỈ ĐỌC: không chạy self-test, không gửi lệnh ghi nào tới ổ.
  • Đánh giá: trạng thái Tốt / Cần chú ý / Nguy hiểm + phát hiện từng dòng + câu kết luận bằng lời (SmartEvaluate).
  Kiểm thử không cần ổ thật: TKIT_SMART_DEMO=1 (dữ liệu mẫu) · TKIT_SMARTCTL_JSON=<tệp1>;<tệp2> (đầu ra smartctl -a -j). }
unit tkit_smart;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TDiskBus = (dbUnknown, dbSata, dbNvme, dbUsb, dbSas, dbRaid, dbVirtual, dbScsi, dbOther);
  TDiskKind = (dkUnknown, dkHdd, dkSsd, dkNvme);
  TDiskStatus = (dsUnknown, dsGood, dsCaution, dsBad);

  TSmartAttr = record
    Id: Integer;          // 1..255 thuộc tính SATA; -1 = dòng của bản ghi NVMe
    Name: string;         // tên chuẩn (tiếng Anh – như các công cụ S.M.A.R.T.)
    Cur, Worst, Thresh: Integer;  // -1 = không có
    Raw: QWord;
    Value: string;        // giá trị đã giải mã (VD "42 °C", "55.857 giờ", "173,3 TB")
    Failing: Boolean;     // hiện tại ≤ ngưỡng
  end;
  TSmartAttrArray = array of TSmartAttr;

  TDiskFinding = record
    Level: TDiskStatus;   // dsGood = ghi chú thông tin
    Text: string;
  end;

  TDiskHealth = record
    Index: Integer;
    Device: string;       // \\.\PhysicalDrive0 · /dev/sda
    Model, Serial, Firmware, Vendor: string;
    Bus: TDiskBus;
    Kind: TDiskKind;
    Size: Int64;
    Letters: string;      // "C: D:" · "/ /home"
    SmartOk: Boolean;
    Err: string;
    Source: string;       // ata · ata-pt · sat · nvme · smartctl · demo
    Attrs: TSmartAttrArray;
    TempC, TempMax: Integer;          // -1 = không rõ
    PowerOnHours, PowerCycles: Int64; // -1 = không rõ
    HostWrites, HostReads, NandWrites: Int64;  // byte, -1 = không rõ
    LifePct: Integer;                 // % tuổi thọ còn lại, -1 = không rõ
    Realloc, Pending, Uncorr, Crc, MediaErr, Unsafe, ProgFail, EraseFail, GrownBad: Int64;  // -1 = không có
    NvmeCrit, NvmeSpare, NvmeSpareThr: Integer;
    SmartFail: Boolean;               // ổ tự báo vượt ngưỡng
    Tbw: Double;                      // mức ghi bảo hành (TB), 0 = không rõ
    TbwUser: Boolean;                 // do người dùng nhập
    Status: TDiskStatus;
    Findings: array of TDiskFinding;
    Verdict: string;                  // câu kết luận
  end;
  TDiskHealthArray = array of TDiskHealth;

  TSmartTranslate = function(const S: string): string;
  TSmartFmtNum = function(V: Double; Decimals: Integer): string;

var
  SmartTranslate: TSmartTranslate = nil;  // hàm dịch của app (chữ trong unit viết tiếng Việt, bọc _())
  SmartFmtNum: TSmartFmtNum = nil;        // định dạng số của app (mặc định: 1.234,5)

{ đọc mọi ổ vật lý + đánh giá. Err: lỗi chung (VD thiếu quyền quản trị, chưa cài smartctl) – từng ổ có Err riêng }
function SmartReadAll(out Err: string): TDiskHealthArray;
{ tính lại các chỉ số suy ra + trạng thái + kết luận (gọi lại sau khi đổi Tbw) }
procedure SmartEvaluate(var D: TDiskHealth);
{ phân tích đầu ra smartctl -a -j (một ổ) – dùng cho Linux / NAS và kiểm thử }
function SmartFromSmartctlJson(const Json: string; out D: TDiskHealth): Boolean;
{ dữ liệu mẫu (ảnh chụp, kiểm thử) }
function SmartDemo: TDiskHealthArray;

function SmartStatusName(S: TDiskStatus): string;
function SmartKindName(const D: TDiskHealth): string;
function SmartBusName(B: TDiskBus): string;
{ giải thích ngắn một thuộc tính (theo hãng) }
function SmartAttrHelp(Id: Integer; const Vendor: string): string;
{ mức ghi bảo hành (TB) theo model & dung lượng – 0 nếu không có trong bảng }
function SmartTbwLookup(const Model: string; Size: Int64): Double;
{ khoá ổn định của ổ (serial, không có thì model + dung lượng) – dùng lưu lịch sử / TBW tự nhập }
function SmartDiskKey(const D: TDiskHealth): string;
{ byte → "173,3 TB" / "512 GB" (thập phân như hãng ổ cứng) }
function SmartFmtBytes(B: Int64): string;
function SmartFmtHours(H: Int64): string;
{ JSON có mảng "disks" – cho --disk-health --json, MCP }
function SmartJson(const A: TDiskHealthArray): string;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  Math, StrUtils, TypInfo, fpjson, jsonparser, Process;

function _(const S: string): string;
begin
  if Assigned(SmartTranslate) then
    Result := SmartTranslate(S)
  else
    Result := S;
end;

function FNum(V: Double; Dec: Integer): string;
var
  fs: TFormatSettings;
begin
  if Assigned(SmartFmtNum) then
    Exit(SmartFmtNum(V, Dec));
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := ',';
  fs.ThousandSeparator := '.';
  Result := FormatFloat(IfThen(Dec > 0, '#,##0.' + DupeString('0', Dec), '#,##0'), V, fs);
end;

function SmartFmtBytes(B: Int64): string;
begin
  if B < 0 then
    Result := '–'
  else if B >= 1000000000000 then
    Result := FNum(B / 1e12, IfThen(B >= 100000000000000, 0, 1)) + ' TB'
  else if B >= 1000000000 then
    Result := FNum(B / 1e9, 0) + ' GB'
  else
    Result := FNum(B / 1e6, 0) + ' MB';
end;

function SmartFmtHours(H: Int64): string;
begin
  if H < 0 then
    Exit('–');
  Result := Format(_('%s giờ'), [FNum(H, 0)]);
  if H >= 24 * 365 then
    Result := Result + ' ≈ ' + Format(_('%s năm'), [FNum(H / (24 * 365.25), 1)])
  else if H >= 24 * 31 then
    Result := Result + ' ≈ ' + Format(_('%s tháng'), [FNum(H / (24 * 30.44), 0)]);
end;

{ ---------- hãng & tên thuộc tính ---------- }

function VendorOf(const Model: string): string;
var
  m: string;
begin
  m := UpperCase(Trim(Model));
  if (Pos('WDC', m) = 1) or (Pos('WD ', m) = 1) or (Pos('WDS', m) = 1) or (Pos('WESTERN', m) > 0) or (Pos('WD_', m) = 1) then
    Result := 'wd'
  else if Pos('SANDISK', m) > 0 then
    Result := 'wd'
  else if Pos('SAMSUNG', m) > 0 then
    Result := 'samsung'
  else if (Pos('CRUCIAL', m) > 0) or (Pos('MICRON', m) > 0) or (Pos('CT', m) = 1) and (Length(m) > 3) and (m[3] in ['0'..'9']) then
    Result := 'crucial'
  else if Pos('KINGSTON', m) > 0 then
    Result := 'kingston'
  else if Pos('INTEL', m) > 0 then
    Result := 'intel'
  else if (Pos('ST', m) = 1) and (Length(m) > 2) and (m[3] in ['0'..'9']) or (Pos('SEAGATE', m) > 0) then
    Result := 'seagate'
  else if (Pos('TOSHIBA', m) > 0) or (Pos('KIOXIA', m) > 0) then
    Result := 'toshiba'
  else if (Pos('HGST', m) > 0) or (Pos('HITACHI', m) > 0) then
    Result := 'hgst'
  else
    Result := '';
end;

function AttrName(Id: Integer; const V: string; Ssd: Boolean): string;
begin
  case Id of
    1: Result := 'Read Error Rate';
    2: Result := 'Throughput Performance';
    3: Result := 'Spin-Up Time';
    4: Result := 'Start/Stop Count';
    5: Result := 'Reallocated Sectors Count';
    7: Result := 'Seek Error Rate';
    8: Result := 'Seek Time Performance';
    9: Result := 'Power-On Hours';
    10: Result := 'Spin Retry Count';
    11: Result := 'Calibration Retry Count';
    12: Result := 'Power Cycle Count';
    13: Result := 'Soft Read Error Rate';
    22: Result := 'Helium Level';
    160: Result := 'Uncorrectable Sector Count';
    161: Result := 'Valid Spare Blocks';
    163: Result := 'Initial Bad Blocks';
    164: Result := 'Total Erase Count';
    165: if V = 'wd' then Result := 'Block Erase Count (SLC)' else Result := 'Max Erase Count';
    166: if V = 'wd' then Result := 'Minimum P/E Cycles' else Result := 'Min Erase Count';
    167: if V = 'wd' then Result := 'Maximum Bad Blocks per Die' else Result := 'Average Erase Count';
    168: if V = 'wd' then Result := 'Maximum P/E Cycles' else Result := 'SATA PHY Error Count';
    169: if V = 'wd' then Result := 'Total Bad Blocks' else Result := 'Remaining Life / Bad Blocks';
    170: if V = 'wd' then Result := 'Grown Bad Blocks' else if V = 'intel' then Result := 'Available Reserved Space' else Result := 'Reserved Block Count';
    171: Result := 'Program Fail Count';
    172: Result := 'Erase Fail Count';
    173: if V = 'wd' then Result := 'Average P/E Cycles' else Result := 'Wear Leveling Count';
    174: Result := 'Unexpected Power Loss Count';
    175: Result := 'Power Loss Protection Failure';
    176: Result := 'Erase Fail Count (chip)';
    177: Result := 'Wear Leveling Count';
    178: Result := 'Used Reserved Block Count (chip)';
    179: Result := 'Used Reserved Block Count (total)';
    180: Result := 'Unused Reserved Block Count';
    181: Result := 'Program Fail Count (total)';
    182: Result := 'Erase Fail Count (total)';
    183: Result := 'SATA Downshift / Runtime Bad Blocks';
    184: Result := 'End-to-End Error';
    187: Result := 'Reported Uncorrectable Errors';
    188: Result := 'Command Timeout';
    189: Result := 'High Fly Writes';
    190: Result := 'Airflow Temperature';
    191: Result := 'G-Sense Error Rate';
    192: if Ssd then Result := 'Unsafe Shutdown Count' else Result := 'Power-Off Retract Count';
    193: Result := 'Load/Unload Cycle Count';
    194: Result := 'Temperature';
    195: Result := 'Hardware ECC Recovered';
    196: Result := 'Reallocation Event Count';
    197: Result := 'Current Pending Sector Count';
    198: Result := 'Offline Uncorrectable Sector Count';
    199: Result := 'UDMA CRC Error Count';
    200: Result := 'Write Error Rate';
    202: if V = 'crucial' then Result := 'Percent Lifetime Remaining' else Result := 'Data Address Mark Errors';
    206: Result := 'Flying Height';
    210: Result := 'RAIN Successful Recovery';
    220: Result := 'Disk Shift';
    222: Result := 'Loaded Hours';
    225: Result := 'Host Writes (32 MiB)';
    226: Result := 'Workload Media Wear';
    227: Result := 'Workload Read/Write Ratio';
    228: Result := 'Workload Timer';
    230: if V = 'wd' then Result := 'Percent Write/Erase Count' else Result := 'GMR Head Amplitude / Drive Life Protection';
    231: Result := 'SSD Life Left';
    232: Result := 'Available Reserved Space';
    233: if V = 'wd' then Result := 'Total NAND Writes (GiB)' else Result := 'Media Wearout Indicator';
    234: Result := 'Total NAND Writes';
    235: Result := 'Power Recovery / Good Block Count';
    240: Result := 'Head Flying Hours';
    241: Result := 'Total Host Writes';
    242: Result := 'Total Host Reads';
    243: Result := 'Total Host Writes (expanded)';
    244: Result := 'Thermal Throttle / NAND Writes';
    246: Result := 'Total Host Sector Writes';
    247: Result := 'Host Program Page Count';
    248: Result := 'Background Program Page Count';
    249: Result := 'NAND Writes (1 GiB)';
    250: Result := 'Read Error Retry Rate';
    254: Result := 'Free Fall Protection';
  else
    Result := Format('Vendor Specific (%d)', [Id]);
  end;
end;

function SmartAttrHelp(Id: Integer; const Vendor: string): string;
begin
  case Id of
    1: Result := _('Lỗi đọc thô – mỗi hãng tính khác nhau, xem giá trị Hiện tại so với Ngưỡng');
    3: Result := _('Thời gian quay lên tốc độ (HDD)');
    4: Result := _('Số lần quay lên / dừng (HDD)');
    5: Result := _('Sector hỏng đã thay bằng vùng dự phòng – khác 0 là bề mặt / NAND đã có chỗ hỏng; tăng dần = ổ đang xuống');
    7: Result := _('Lỗi định vị đầu đọc (HDD) – Seagate dùng số lớn, xem Hiện tại so với Ngưỡng');
    9: Result := _('Tổng số giờ ổ đã chạy');
    10: Result := _('Lần quay lên phải thử lại (HDD) – khác 0 là motor / nguồn có vấn đề');
    12: Result := _('Số lần bật / tắt nguồn');
    169: if Vendor = 'wd' then Result := _('Tổng khối hỏng (gồm khối hỏng từ nhà máy)') else Result := _('Tuổi thọ còn lại hoặc số khối hỏng – tuỳ hãng');
    170: if Vendor = 'wd' then Result := _('Khối hỏng phát sinh khi dùng – khác 0 là NAND bắt đầu hỏng') else Result := _('Vùng dự phòng còn lại');
    171, 181: Result := _('Lần ghi NAND thất bại – khác 0 là NAND đã có lỗi');
    172, 176, 182: Result := _('Lần xoá NAND thất bại – khác 0 là NAND đã có lỗi');
    173, 177: Result := _('Số chu kỳ ghi / xoá trung bình của NAND – càng cao càng mòn');
    174, 192: Result := _('Số lần mất điện đột ngột (không tắt máy đúng cách) – nên dùng UPS');
    178, 179, 180: Result := _('Khối dự phòng đã dùng / còn lại');
    184: Result := _('Lỗi dữ liệu trên đường truyền trong ổ – khác 0 là bộ điều khiển / RAM ổ có vấn đề');
    187: Result := _('Lỗi không sửa được đã báo cho máy – khác 0 là có dữ liệu đọc hỏng');
    188: Result := _('Lệnh quá thời gian – thường do nguồn, cáp hoặc ổ treo');
    190, 194: Result := _('Nhiệt độ ổ (°C)');
    193: Result := _('Số lần đầu đọc đỗ / nhả (HDD)');
    195: Result := _('Lỗi đã sửa bằng ECC – bình thường, chỉ để tham khảo');
    196: Result := _('Số lần thay sector – khác 0 là đã có chỗ hỏng');
    197: Result := _('Sector đang chờ thay (đọc không được) – khác 0 là nguy cơ mất dữ liệu, sao lưu ngay');
    198: Result := _('Sector không sửa được khi tự kiểm tra – khác 0 là nguy cơ mất dữ liệu');
    199: Result := _('Lỗi truyền qua cáp SATA – tăng thì thay cáp / cổng, không phải lỗi ổ');
    202: if Vendor = 'crucial' then Result := _('Phần trăm tuổi thọ còn lại') else Result := '';
    230: if Vendor = 'wd' then Result := _('Phần trăm chu kỳ ghi / xoá đã dùng so với định mức') else Result := '';
    231: Result := _('Tuổi thọ SSD còn lại (%)');
    232: Result := _('Vùng dự phòng còn lại (%)');
    233: if Vendor = 'wd' then Result := _('Tổng dữ liệu đã ghi vào NAND (gồm ghi nội bộ)') else Result := _('Mức mòn NAND – 100 là mới');
    241: Result := _('Tổng dữ liệu máy đã ghi vào ổ');
    242: Result := _('Tổng dữ liệu máy đã đọc từ ổ');
    246: Result := _('Tổng sector máy đã ghi (×512 byte)');
  else
    Result := '';
  end;
end;

{ ---------- bảng mức ghi bảo hành (TBW) – theo thông số công bố của hãng, tham khảo ---------- }

type
  TTbwRow = record
    Pat: string;      // các cụm phải có trong model (viết hoa, cách nhau |)
    Cap: Integer;     // GB danh định (0 = mọi dung lượng)
    Tbw: Integer;     // TB
  end;

const
  TBW_TABLE: array[0..96] of TTbwRow = (
    (Pat: 'WDS250G2B0'; Cap: 0; Tbw: 100), (Pat: 'WDS500G2B0'; Cap: 0; Tbw: 200), (Pat: 'WDS100T2B0'; Cap: 0; Tbw: 400),
    (Pat: 'WDS200T2B0'; Cap: 0; Tbw: 500), (Pat: 'WDS400T2B0'; Cap: 0; Tbw: 600),
    (Pat: 'WDS250G3B0'; Cap: 0; Tbw: 100), (Pat: 'WDS500G3B0'; Cap: 0; Tbw: 200), (Pat: 'WDS100T3B0'; Cap: 0; Tbw: 400),
    (Pat: 'WDS200T3B0'; Cap: 0; Tbw: 600),
    (Pat: 'WDS500G1R0'; Cap: 0; Tbw: 350), (Pat: 'WDS100T1R0'; Cap: 0; Tbw: 600), (Pat: 'WDS200T1R0'; Cap: 0; Tbw: 1300),
    (Pat: 'WDS240G2G0'; Cap: 0; Tbw: 80), (Pat: 'WDS480G2G0'; Cap: 0; Tbw: 160), (Pat: 'WDS120G2G0'; Cap: 0; Tbw: 40),
    (Pat: 'SN570'; Cap: 250; Tbw: 150), (Pat: 'SN570'; Cap: 500; Tbw: 300), (Pat: 'SN570'; Cap: 1000; Tbw: 600), (Pat: 'SN570'; Cap: 2000; Tbw: 1200),
    (Pat: 'SN580'; Cap: 250; Tbw: 150), (Pat: 'SN580'; Cap: 500; Tbw: 300), (Pat: 'SN580'; Cap: 1000; Tbw: 600), (Pat: 'SN580'; Cap: 2000; Tbw: 900),
    (Pat: 'SN770'; Cap: 250; Tbw: 200), (Pat: 'SN770'; Cap: 500; Tbw: 300), (Pat: 'SN770'; Cap: 1000; Tbw: 600), (Pat: 'SN770'; Cap: 2000; Tbw: 1200),
    (Pat: 'SN850X'; Cap: 1000; Tbw: 600), (Pat: 'SN850X'; Cap: 2000; Tbw: 1200), (Pat: 'SN850X'; Cap: 4000; Tbw: 2400),
    (Pat: '860|PRO'; Cap: 256; Tbw: 300), (Pat: '860|PRO'; Cap: 512; Tbw: 600), (Pat: '860|PRO'; Cap: 1000; Tbw: 1200),
    (Pat: '860|EVO'; Cap: 250; Tbw: 150), (Pat: '860|EVO'; Cap: 500; Tbw: 300), (Pat: '860|EVO'; Cap: 1000; Tbw: 600),
    (Pat: '860|EVO'; Cap: 2000; Tbw: 1200), (Pat: '860|EVO'; Cap: 4000; Tbw: 2400),
    (Pat: '870|EVO'; Cap: 250; Tbw: 150), (Pat: '870|EVO'; Cap: 500; Tbw: 300), (Pat: '870|EVO'; Cap: 1000; Tbw: 600),
    (Pat: '870|EVO'; Cap: 2000; Tbw: 1200), (Pat: '870|EVO'; Cap: 4000; Tbw: 2400),
    (Pat: '870|QVO'; Cap: 1000; Tbw: 360), (Pat: '870|QVO'; Cap: 2000; Tbw: 720), (Pat: '870|QVO'; Cap: 4000; Tbw: 1440),
    (Pat: '970|EVO'; Cap: 250; Tbw: 150), (Pat: '970|EVO'; Cap: 500; Tbw: 300), (Pat: '970|EVO'; Cap: 1000; Tbw: 600), (Pat: '970|EVO'; Cap: 2000; Tbw: 1200),
    (Pat: '980|PRO'; Cap: 250; Tbw: 150), (Pat: '980|PRO'; Cap: 500; Tbw: 300), (Pat: '980|PRO'; Cap: 1000; Tbw: 600), (Pat: '980|PRO'; Cap: 2000; Tbw: 1200),
    (Pat: 'SSD 980'; Cap: 250; Tbw: 150), (Pat: 'SSD 980'; Cap: 500; Tbw: 300), (Pat: 'SSD 980'; Cap: 1000; Tbw: 600),
    (Pat: '990|PRO'; Cap: 1000; Tbw: 600), (Pat: '990|PRO'; Cap: 2000; Tbw: 1200), (Pat: '990|PRO'; Cap: 4000; Tbw: 2400),
    (Pat: '990|EVO'; Cap: 1000; Tbw: 600), (Pat: '990|EVO'; Cap: 2000; Tbw: 1200),
    (Pat: 'MX500'; Cap: 250; Tbw: 100), (Pat: 'MX500'; Cap: 500; Tbw: 180), (Pat: 'MX500'; Cap: 1000; Tbw: 360),
    (Pat: 'MX500'; Cap: 2000; Tbw: 700), (Pat: 'MX500'; Cap: 4000; Tbw: 1000),
    (Pat: 'BX500'; Cap: 120; Tbw: 40), (Pat: 'BX500'; Cap: 240; Tbw: 80), (Pat: 'BX500'; Cap: 480; Tbw: 120),
    (Pat: 'BX500'; Cap: 1000; Tbw: 360), (Pat: 'BX500'; Cap: 2000; Tbw: 720),
    (Pat: 'P3SSD8'; Cap: 500; Tbw: 110), (Pat: 'P3SSD8'; Cap: 1000; Tbw: 220), (Pat: 'P3SSD8'; Cap: 2000; Tbw: 440),
    (Pat: 'P5PSSD8'; Cap: 500; Tbw: 300), (Pat: 'P5PSSD8'; Cap: 1000; Tbw: 600), (Pat: 'P5PSSD8'; Cap: 2000; Tbw: 1200),
    (Pat: 'SA400'; Cap: 120; Tbw: 40), (Pat: 'SA400'; Cap: 240; Tbw: 80), (Pat: 'SA400'; Cap: 480; Tbw: 160), (Pat: 'SA400'; Cap: 960; Tbw: 300),
    (Pat: 'SNV2S'; Cap: 250; Tbw: 80), (Pat: 'SNV2S'; Cap: 500; Tbw: 160), (Pat: 'SNV2S'; Cap: 1000; Tbw: 320), (Pat: 'SNV2S'; Cap: 2000; Tbw: 640),
    (Pat: 'KC600'; Cap: 256; Tbw: 150), (Pat: 'KC600'; Cap: 512; Tbw: 300), (Pat: 'KC600'; Cap: 1024; Tbw: 600),
    (Pat: 'SA2000'; Cap: 250; Tbw: 150), (Pat: 'SA2000'; Cap: 500; Tbw: 350), (Pat: 'SA2000'; Cap: 1000; Tbw: 600),
    (Pat: '660P'; Cap: 512; Tbw: 150), (Pat: '660P'; Cap: 1024; Tbw: 200), (Pat: '660P'; Cap: 2048; Tbw: 400),
    (Pat: 'SSDSC2KW256'; Cap: 0; Tbw: 144), (Pat: 'SSDSC2KW512'; Cap: 0; Tbw: 288));

function SmartTbwLookup(const Model: string; Size: Int64): Double;
var
  i, j: Integer;
  m: string;
  parts: TStringArray;
  ok: Boolean;
  gb: Double;
begin
  Result := 0;
  m := UpperCase(Model);
  gb := Size / 1e9;
  for i := 0 to High(TBW_TABLE) do
  begin
    parts := TBW_TABLE[i].Pat.Split(['|']);
    ok := True;
    for j := 0 to High(parts) do
      if Pos(parts[j], m) = 0 then
      begin
        ok := False;
        Break;
      end;
    if not ok then
      Continue;
    if (TBW_TABLE[i].Cap = 0) or ((gb > 0) and (Abs(gb - TBW_TABLE[i].Cap) <= TBW_TABLE[i].Cap * 0.12)) then
      Exit(TBW_TABLE[i].Tbw);
  end;
end;

function SmartDiskKey(const D: TDiskHealth): string;
var
  i: Integer;
begin
  if Trim(D.Serial) <> '' then
    Result := Trim(D.Serial)
  else
    Result := Trim(D.Model) + '-' + IntToStr(D.Size div 1000000000);
  for i := 1 to Length(Result) do
    if not (Result[i] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.']) then
      Result[i] := '_';
end;

{ ---------- tên ---------- }

function SmartStatusName(S: TDiskStatus): string;
begin
  case S of
    dsGood: Result := _('Tốt');
    dsCaution: Result := _('Cần chú ý');
    dsBad: Result := _('Nguy hiểm');
  else
    Result := _('Không rõ');
  end;
end;

function SmartBusName(B: TDiskBus): string;
begin
  case B of
    dbSata: Result := 'SATA';
    dbNvme: Result := 'NVMe';
    dbUsb: Result := 'USB';
    dbSas: Result := 'SAS';
    dbRaid: Result := 'RAID';
    dbVirtual: Result := _('Ảo');
    dbScsi: Result := 'SCSI';
    dbOther: Result := _('Khác');
  else
    Result := '';
  end;
end;

function SmartKindName(const D: TDiskHealth): string;
begin
  case D.Kind of
    dkHdd: Result := 'HDD';
    dkSsd: Result := 'SSD';
    dkNvme: Result := 'SSD NVMe';
  else
    Result := _('Ổ đĩa');
  end;
  if (D.Bus <> dbUnknown) and not ((D.Kind = dkNvme) and (D.Bus = dbNvme)) then
    Result := Result + ' · ' + SmartBusName(D.Bus);
end;

{ ---------- khởi tạo / thuộc tính ---------- }

procedure InitDisk(var D: TDiskHealth);
begin
  D := Default(TDiskHealth);
  D.TempC := -1;
  D.TempMax := -1;
  D.PowerOnHours := -1;
  D.PowerCycles := -1;
  D.HostWrites := -1;
  D.HostReads := -1;
  D.NandWrites := -1;
  D.LifePct := -1;
  D.Realloc := -1;
  D.Pending := -1;
  D.Uncorr := -1;
  D.Crc := -1;
  D.MediaErr := -1;
  D.Unsafe := -1;
  D.ProgFail := -1;
  D.EraseFail := -1;
  D.GrownBad := -1;
  D.NvmeCrit := -1;
  D.NvmeSpare := -1;
  D.NvmeSpareThr := -1;
end;

procedure AddAttr(var D: TDiskHealth; Id, Cur, Worst, Thresh: Integer; Raw: QWord);
var
  a: TSmartAttr;
begin
  a := Default(TSmartAttr);
  a.Id := Id;
  a.Cur := Cur;
  a.Worst := Worst;
  a.Thresh := Thresh;
  a.Raw := Raw;
  SetLength(D.Attrs, Length(D.Attrs) + 1);
  D.Attrs[High(D.Attrs)] := a;
end;

procedure AddRow(var D: TDiskHealth; const Name, Value: string; Raw: QWord);
var
  a: TSmartAttr;
begin
  a := Default(TSmartAttr);
  a.Id := -1;
  a.Name := Name;
  a.Cur := -1;
  a.Worst := -1;
  a.Thresh := -1;
  a.Raw := Raw;
  a.Value := Value;
  SetLength(D.Attrs, Length(D.Attrs) + 1);
  D.Attrs[High(D.Attrs)] := a;
end;

function FindAttr(const D: TDiskHealth; Id: Integer; out A: TSmartAttr): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(D.Attrs) do
    if D.Attrs[i].Id = Id then
    begin
      A := D.Attrs[i];
      Exit(True);
    end;
  Result := False;
end;

function RawLo(const A: TSmartAttr; Bits: Integer): Int64;
begin
  if Bits >= 48 then
    Result := Int64(A.Raw and $FFFFFFFFFFFF)
  else
    Result := Int64(A.Raw and ((QWord(1) shl Bits) - 1));
end;

{ ---------- đánh giá ---------- }

procedure SmartEvaluate(var D: TDiskHealth);
var
  a: TSmartAttr;
  ssd: Boolean;
  v: string;
  i: Integer;
  p, used, warm, hot: Double;
  plan: Boolean;

  procedure Note(L: TDiskStatus; const T: string);
  begin
    SetLength(D.Findings, Length(D.Findings) + 1);
    D.Findings[High(D.Findings)].Level := L;
    D.Findings[High(D.Findings)].Text := T;
    if (L > D.Status) then
      D.Status := L;
  end;

  function Cnt(Id, Bits: Integer): Int64;
  var
    x: TSmartAttr;
  begin
    if FindAttr(D, Id, x) then
      Result := RawLo(x, Bits)
    else
      Result := -1;
  end;

  function WritesFrom(Id: Integer; Unit_: string): Int64;
  var
    x: TSmartAttr;
    r: Int64;
  begin
    Result := -1;
    if not FindAttr(D, Id, x) then
      Exit;
    r := RawLo(x, 48);
    if Unit_ = 'auto' then
    begin
      if r < 10000000 then
        Unit_ := 'gib'
      else
        Unit_ := 'lba';
    end;
    if Unit_ = 'gib' then
      Result := r * Int64(1073741824)
    else if Unit_ = '32m' then
      Result := r * Int64(33554432)
    else
      Result := r * 512;
  end;

begin
  D.Status := dsUnknown;
  D.Findings := nil;
  D.Verdict := '';
  if D.Vendor = '' then
    D.Vendor := VendorOf(D.Model);
  v := D.Vendor;
  ssd := D.Kind in [dkSsd, dkNvme];
  if not D.TbwUser and (D.Tbw <= 0) and ssd then
    D.Tbw := SmartTbwLookup(D.Model, D.Size);
  if not D.SmartOk then
  begin
    if D.Err = '' then
      D.Err := _('Không đọc được S.M.A.R.T.');
    D.Verdict := D.Err;
    Exit;
  end;
  D.Status := dsGood;

  // ---- SATA: suy ra các chỉ số từ thuộc tính ----
  if D.Kind <> dkNvme then
  begin
    for i := 0 to High(D.Attrs) do
      if D.Attrs[i].Id > 0 then
      begin
        if D.Attrs[i].Name = '' then
          D.Attrs[i].Name := AttrName(D.Attrs[i].Id, v, ssd);
        D.Attrs[i].Failing := (D.Attrs[i].Thresh > 0) and (D.Attrs[i].Cur > 0) and (D.Attrs[i].Cur <= D.Attrs[i].Thresh);
      end;
    if FindAttr(D, 194, a) or FindAttr(D, 190, a) then
    begin
      D.TempC := a.Raw and $FF;
      if ((a.Raw shr 32) and $FF > QWord(D.TempC)) and ((a.Raw shr 32) and $FF < 120) then
        D.TempMax := (a.Raw shr 32) and $FF;
      if (D.TempC <= 0) or (D.TempC > 120) then
        D.TempC := -1;
    end;
    if D.PowerOnHours < 0 then
      D.PowerOnHours := Cnt(9, 32);
    if D.PowerCycles < 0 then
      D.PowerCycles := Cnt(12, 32);
    D.Realloc := Cnt(5, 32);
    D.Pending := Cnt(197, 32);
    D.Uncorr := Cnt(187, 32);
    if Cnt(198, 32) > 0 then
      D.Uncorr := Max(D.Uncorr, 0) + Cnt(198, 32);
    D.Crc := Cnt(199, 32);
    D.Unsafe := Cnt(174, 32);
    if (D.Unsafe < 0) and ssd then
      D.Unsafe := Cnt(192, 32);
    D.ProgFail := Max(Cnt(171, 32), Cnt(181, 32));
    D.EraseFail := Max(Max(Cnt(172, 32), Cnt(182, 32)), Cnt(176, 32));
    if v = 'wd' then
      D.GrownBad := Cnt(170, 32);
    // dữ liệu đã ghi / đọc
    if D.HostWrites < 0 then
    begin
      if v = 'crucial' then
        D.HostWrites := WritesFrom(246, 'lba');
      if D.HostWrites < 0 then
      begin
        if (v = 'wd') or (v = 'kingston') then
          D.HostWrites := WritesFrom(241, 'gib')
        else if v = 'intel' then
          D.HostWrites := WritesFrom(241, '32m')
        else if (v = 'samsung') or (v = 'seagate') or (v = 'crucial') then
          D.HostWrites := WritesFrom(241, 'lba')
        else
          D.HostWrites := WritesFrom(241, 'auto');
      end;
      if (D.HostWrites < 0) and (v = 'intel') then
        D.HostWrites := WritesFrom(225, '32m');
    end;
    if D.HostReads < 0 then
    begin
      if (v = 'wd') or (v = 'kingston') then
        D.HostReads := WritesFrom(242, 'gib')
      else if v = 'intel' then
        D.HostReads := WritesFrom(242, '32m')
      else
        D.HostReads := WritesFrom(242, IfThen((v = 'samsung') or (v = 'seagate') or (v = 'crucial'), 'lba', 'auto'));
    end;
    if (D.NandWrites < 0) and (v = 'wd') then
      D.NandWrites := WritesFrom(233, 'gib');
    // tuổi thọ còn lại
    if (D.LifePct < 0) and ssd then
    begin
      if (v = 'wd') and FindAttr(D, 230, a) then
      begin
        p := a.Raw and $FFFF;
        if p > 100 then
          p := p / 100;
        if p <= 100 then
          D.LifePct := Max(0, 100 - Round(p));
      end
      else if (v = 'samsung') and FindAttr(D, 177, a) and (a.Cur in [1..100]) then
        D.LifePct := a.Cur
      else if (v = 'crucial') and FindAttr(D, 202, a) and (a.Cur in [0..100]) then
        D.LifePct := a.Cur
      else if (v = 'intel') and FindAttr(D, 233, a) and (a.Cur in [1..100]) then
        D.LifePct := a.Cur
      else if FindAttr(D, 231, a) and (a.Cur in [0..100]) then
        D.LifePct := a.Cur
      else if FindAttr(D, 202, a) and (a.Cur in [0..100]) and (v = '') then
        D.LifePct := a.Cur;
    end;
    // giá trị giải mã cho bảng
    for i := 0 to High(D.Attrs) do
      case D.Attrs[i].Id of
        9: D.Attrs[i].Value := SmartFmtHours(RawLo(D.Attrs[i], 32));
        190, 194: D.Attrs[i].Value := IntToStr(D.Attrs[i].Raw and $FF) + ' °C';
        241, 242, 246, 233, 225:
          if (D.Attrs[i].Id = 241) and (D.HostWrites >= 0) then D.Attrs[i].Value := SmartFmtBytes(D.HostWrites)
          else if (D.Attrs[i].Id = 242) and (D.HostReads >= 0) then D.Attrs[i].Value := SmartFmtBytes(D.HostReads)
          else if (D.Attrs[i].Id = 246) and (v = 'crucial') then D.Attrs[i].Value := SmartFmtBytes(RawLo(D.Attrs[i], 48) * 512)
          else if (D.Attrs[i].Id = 233) and (v = 'wd') then D.Attrs[i].Value := SmartFmtBytes(D.NandWrites)
          else D.Attrs[i].Value := FNum(RawLo(D.Attrs[i], 48), 0);
      else
        D.Attrs[i].Value := FNum(RawLo(D.Attrs[i], 32), 0);
      end;
  end;

  // ---- phát hiện ----
  if D.SmartFail then
    Note(dsBad, _('Ổ tự báo S.M.A.R.T. KHÔNG ĐẠT (vượt ngưỡng hỏng của hãng)'));
  for i := 0 to High(D.Attrs) do
    if D.Attrs[i].Failing then
      Note(dsBad, Format(_('Thuộc tính %s vượt ngưỡng hỏng (hiện %d ≤ ngưỡng %d)'), [D.Attrs[i].Name, D.Attrs[i].Cur, D.Attrs[i].Thresh]));
  if D.NvmeCrit > 0 then
  begin
    if D.NvmeCrit and $1D <> 0 then
      Note(dsBad, Format(_('NVMe báo cảnh báo nghiêm trọng (mã %d): %s'), [D.NvmeCrit,
        IfThen(D.NvmeCrit and 1 <> 0, _('vùng dự phòng dưới ngưỡng '), '') +
        IfThen(D.NvmeCrit and 4 <> 0, _('độ tin cậy giảm '), '') +
        IfThen(D.NvmeCrit and 8 <> 0, _('ổ chuyển chỉ đọc '), '') +
        IfThen(D.NvmeCrit and 16 <> 0, _('lỗi bộ nhớ dự phòng'), '')]))
    else
      Note(dsCaution, _('NVMe báo nhiệt độ vượt ngưỡng'));
  end;
  if (D.NvmeSpare >= 0) and (D.NvmeSpareThr > 0) and (D.NvmeSpare <= D.NvmeSpareThr) then
    Note(dsBad, Format(_('Vùng dự phòng còn %d%% – dưới ngưỡng %d%%'), [D.NvmeSpare, D.NvmeSpareThr]));
  if D.LifePct >= 0 then
  begin
    if D.LifePct <= 10 then
      Note(dsBad, Format(_('Tuổi thọ NAND chỉ còn %d%%'), [D.LifePct]))
    else if D.LifePct <= 25 then
      Note(dsCaution, Format(_('Tuổi thọ NAND còn %d%%'), [D.LifePct]))
    else
      Note(dsGood, Format(_('Tuổi thọ NAND còn %d%%'), [D.LifePct]));
  end;
  if D.Pending > 0 then
    if D.Pending >= 10 then
      Note(dsBad, Format(_('%s sector đang chờ thay (đọc không được) – nguy cơ mất dữ liệu'), [FNum(D.Pending, 0)]))
    else
      Note(dsCaution, Format(_('%s sector đang chờ thay (đọc không được)'), [FNum(D.Pending, 0)]));
  if D.Realloc > 0 then
    if D.Realloc >= 100 then
      Note(dsBad, Format(_('%s sector đã phải thay bằng vùng dự phòng'), [FNum(D.Realloc, 0)]))
    else
      Note(dsCaution, Format(_('%s sector đã phải thay bằng vùng dự phòng'), [FNum(D.Realloc, 0)]));
  if D.Uncorr > 0 then
    if D.Uncorr >= 10 then
      Note(dsBad, Format(_('%s lỗi đọc không sửa được – nguy cơ mất dữ liệu'), [FNum(D.Uncorr, 0)]))
    else
      Note(dsCaution, Format(_('%s lỗi đọc không sửa được'), [FNum(D.Uncorr, 0)]));
  if D.MediaErr > 0 then
    Note(dsCaution, Format(_('%s lỗi dữ liệu / toàn vẹn (media errors)'), [FNum(D.MediaErr, 0)]));
  if (Cnt(184, 32) > 0) and (D.Kind <> dkNvme) then
    Note(dsCaution, Format(_('%s lỗi truyền dữ liệu bên trong ổ (End-to-End)'), [FNum(Cnt(184, 32), 0)]));
  if (D.ProgFail > 0) or (D.EraseFail > 0) then
    Note(dsCaution, Format(_('NAND đã có lần ghi / xoá thất bại (%s ghi · %s xoá)'), [FNum(Max(D.ProgFail, 0), 0),
      FNum(Max(D.EraseFail, 0), 0)]));
  if D.GrownBad > 0 then
    Note(dsCaution, Format(_('%s khối NAND hỏng phát sinh khi dùng'), [FNum(D.GrownBad, 0)]));
  if (Cnt(10, 32) > 0) and (D.Kind = dkHdd) then
    Note(dsCaution, _('Motor phải quay lại nhiều lần (Spin Retry) – kiểm tra nguồn / ổ'));
  // nhiệt độ
  if ssd then
  begin
    warm := 65;
    hot := 75;
    if D.Kind = dkNvme then
    begin
      warm := 70;
      hot := 80;
    end;
  end
  else
  begin
    warm := 55;
    hot := 65;
  end;
  if D.TempC >= hot then
    Note(dsBad, Format(_('Nhiệt độ %d °C – quá nóng, kiểm tra tản nhiệt'), [D.TempC]))
  else if D.TempC >= warm then
    Note(dsCaution, Format(_('Nhiệt độ %d °C – hơi nóng'), [D.TempC]));
  // dữ liệu đã ghi so với mức bảo hành
  plan := False;
  if (D.HostWrites > 0) and (D.Tbw > 0) then
  begin
    used := D.HostWrites / (D.Tbw * 1e12) * 100;
    if used >= 100 then
    begin
      Note(dsCaution, Format(_('Đã ghi %s = %s%% mức ghi bảo hành %s TBW – đã quá mức bảo hành'),
        [SmartFmtBytes(D.HostWrites), FNum(used, 0), FNum(D.Tbw, 0)]));
      plan := True;
    end
    else
    begin
      Note(dsGood, Format(_('Đã ghi %s ≈ %s%% mức ghi bảo hành %s TBW'), [SmartFmtBytes(D.HostWrites), FNum(used, 0), FNum(D.Tbw, 0)]));
      plan := plan or (used >= 75);
    end;
  end
  else if D.HostWrites > 0 then
    Note(dsGood, Format(_('Đã ghi %s'), [SmartFmtBytes(D.HostWrites)]));
  if D.PowerOnHours >= 24 * 365 * 5 then
  begin
    Note(dsGood, Format(_('Đã chạy %s – quá thời gian bảo hành thường gặp (3–5 năm)'), [SmartFmtHours(D.PowerOnHours)]));
    plan := True;
  end
  else if D.PowerOnHours > 0 then
    Note(dsGood, Format(_('Đã chạy %s'), [SmartFmtHours(D.PowerOnHours)]));
  if (D.LifePct >= 0) and (D.LifePct <= 40) then
    plan := True;
  if D.Unsafe >= 100 then
    Note(dsGood, Format(_('Mất điện đột ngột %s lần – nên dùng UPS / tắt máy đúng cách'), [FNum(D.Unsafe, 0)]));
  if D.Crc > 0 then
    Note(dsGood, Format(_('%s lỗi truyền qua cáp SATA – nếu còn tăng thì thay cáp / cổng'), [FNum(D.Crc, 0)]));

  case D.Status of
    dsBad: D.Verdict := _('Nguy hiểm – sao lưu dữ liệu NGAY và thay ổ.');
    dsCaution: D.Verdict := _('Cần chú ý – sao lưu dữ liệu quan trọng, theo dõi thêm; lỗi còn tăng thì thay ổ.');
  else
    if plan then
      D.Verdict := _('Ổ chưa có lỗi nhưng đã dùng nhiều – nên lên kế hoạch thay trong 6–12 tháng tới.')
    else
      D.Verdict := _('Ổ khoẻ, chưa thấy dấu hiệu lỗi.');
  end;
end;

{ ---------- dữ liệu mẫu ---------- }

function SmartDemo: TDiskHealthArray;
var
  d: TDiskHealth;
begin
  Result := nil;
  // 1. WD Blue SATA 500 GB – đã dùng nhiều (giống ảnh CrystalDiskInfo của người dùng)
  InitDisk(d);
  d.Index := 0;
  d.Device := '\\.\PhysicalDrive0';
  d.Model := 'WDC WDS500G2B0A-00SM50';
  d.Serial := '191507A0123C';
  d.Firmware := 'X61190WD';
  d.Bus := dbSata;
  d.Kind := dkSsd;
  d.Size := 500107862016;
  d.Letters := 'C: D:';
  d.SmartOk := True;
  d.Source := 'demo';
  AddAttr(d, 5, 100, 100, 0, 0);
  AddAttr(d, 9, 100, 100, 0, $DA31);
  AddAttr(d, 12, 100, 100, 0, $713);
  AddAttr(d, 165, 100, 100, 0, $D135733531A);
  AddAttr(d, 166, 100, 100, 0, $A2);
  AddAttr(d, 167, 100, 100, 0, $43);
  AddAttr(d, 168, 100, 100, 0, $12C);
  AddAttr(d, 169, 100, 100, 0, $1EE);
  AddAttr(d, 170, 100, 100, 0, 0);
  AddAttr(d, 171, 100, 100, 0, 0);
  AddAttr(d, 172, 100, 100, 0, 0);
  AddAttr(d, 173, 100, 100, 0, $D2);
  AddAttr(d, 174, 100, 100, 0, $E8);
  AddAttr(d, 184, 100, 100, 0, 0);
  AddAttr(d, 187, 100, 100, 0, 0);
  AddAttr(d, 188, 100, 100, 0, 6);
  AddAttr(d, 194, 58, 50, 0, $00320015002A);
  AddAttr(d, 199, 100, 100, 0, 0);
  AddAttr(d, 230, 100, 100, 0, 42);
  AddAttr(d, 232, 100, 100, 4, 100);
  AddAttr(d, 233, 100, 100, 0, 104602);
  AddAttr(d, 234, 100, 100, 0, 0);
  AddAttr(d, 241, 100, 100, 0, 161354);
  AddAttr(d, 242, 100, 100, 0, 353715);
  AddAttr(d, 244, 0, 100, 0, 0);
  SmartEvaluate(d);
  SetLength(Result, 1);
  Result[0] := d;
  // 2. NVMe khoẻ
  InitDisk(d);
  d.Index := 1;
  d.Device := '\\.\PhysicalDrive1';
  d.Model := 'Samsung SSD 980 PRO 1TB';
  d.Serial := 'S5GXNX0T123456A';
  d.Firmware := '5B2QGXA7';
  d.Bus := dbNvme;
  d.Kind := dkNvme;
  d.Size := 1000204886016;
  d.Letters := 'E:';
  d.SmartOk := True;
  d.Source := 'demo';
  d.TempC := 36;
  d.LifePct := 97;
  d.NvmeCrit := 0;
  d.NvmeSpare := 100;
  d.NvmeSpareThr := 10;
  d.PowerOnHours := 4120;
  d.PowerCycles := 610;
  d.HostWrites := Int64(38211) * 512000 * 1000;
  d.HostReads := Int64(52110) * 512000 * 1000;
  d.Unsafe := 31;
  d.MediaErr := 0;
  AddRow(d, 'Critical Warning', '0', 0);
  AddRow(d, 'Composite Temperature', '36 °C', 309);
  AddRow(d, 'Available Spare', '100%', 100);
  AddRow(d, 'Available Spare Threshold', '10%', 10);
  AddRow(d, 'Percentage Used', '3%', 3);
  AddRow(d, 'Data Units Written', SmartFmtBytes(d.HostWrites), 0);
  AddRow(d, 'Data Units Read', SmartFmtBytes(d.HostReads), 0);
  AddRow(d, 'Power Cycles', '610', 610);
  AddRow(d, 'Power On Hours', SmartFmtHours(4120), 4120);
  AddRow(d, 'Unsafe Shutdowns', '31', 31);
  AddRow(d, 'Media and Data Integrity Errors', '0', 0);
  SmartEvaluate(d);
  SetLength(Result, 2);
  Result[1] := d;
  // 3. HDD có sector chờ thay
  InitDisk(d);
  d.Index := 2;
  d.Device := '\\.\PhysicalDrive2';
  d.Model := 'ST2000DM008-2FR102';
  d.Serial := 'ZFL1ABCD';
  d.Firmware := '0001';
  d.Bus := dbSata;
  d.Kind := dkHdd;
  d.Size := 2000398934016;
  d.Letters := 'F:';
  d.SmartOk := True;
  d.Source := 'demo';
  AddAttr(d, 1, 81, 64, 6, 125604232);
  AddAttr(d, 3, 96, 96, 0, 0);
  AddAttr(d, 4, 97, 97, 20, 3412);
  AddAttr(d, 5, 99, 99, 10, 24);
  AddAttr(d, 7, 85, 60, 30, 342551198);
  AddAttr(d, 9, 58, 58, 0, 37204);
  AddAttr(d, 10, 100, 100, 97, 0);
  AddAttr(d, 12, 97, 97, 20, 3410);
  AddAttr(d, 187, 100, 100, 0, 0);
  AddAttr(d, 188, 100, 99, 0, 1);
  AddAttr(d, 190, 65, 52, 40, $2B1F2223);
  AddAttr(d, 193, 61, 61, 0, 78512);
  AddAttr(d, 194, 35, 48, 0, $1500000023);
  AddAttr(d, 197, 100, 100, 0, 8);
  AddAttr(d, 198, 100, 100, 0, 0);
  AddAttr(d, 199, 200, 200, 0, 0);
  SmartEvaluate(d);
  SetLength(Result, 3);
  Result[2] := d;
end;

{ ---------- smartctl JSON ---------- }

function JInt(O: TJSONData; const Path: string; Def: Int64): Int64;
var
  x: TJSONData;
begin
  Result := Def;
  if O = nil then
    Exit;
  x := O.FindPath(Path);
  if (x <> nil) and (x.JSONType = jtNumber) then
    Result := x.AsInt64;
end;

function JStr(O: TJSONData; const Path: string): string;
var
  x: TJSONData;
begin
  Result := '';
  if O = nil then
    Exit;
  x := O.FindPath(Path);
  if (x <> nil) and (x.JSONType = jtString) then
    Result := x.AsString;
end;

function SmartFromSmartctlJson(const Json: string; out D: TDiskHealth): Boolean;
var
  root, t, a, x: TJSONData;
  i: Integer;
  proto, msg: string;
  nv: TJSONData;
  wr, rd: Int64;
begin
  Result := False;
  InitDisk(D);
  D.Source := 'smartctl';
  try
    root := GetJSON(Json);
  except
    on E: Exception do
    begin
      D.Err := 'smartctl JSON: ' + E.Message;
      Exit;
    end;
  end;
  try
    D.Device := JStr(root, 'device.name');
    D.Model := JStr(root, 'model_name');
    if D.Model = '' then
      D.Model := Trim(JStr(root, 'scsi_vendor') + ' ' + JStr(root, 'scsi_product'));
    D.Serial := JStr(root, 'serial_number');
    D.Firmware := JStr(root, 'firmware_version');
    D.Size := JInt(root, 'user_capacity.bytes', 0);
    proto := LowerCase(JStr(root, 'device.protocol'));
    if Pos('nvme', proto) > 0 then
    begin
      D.Bus := dbNvme;
      D.Kind := dkNvme;
    end
    else
    begin
      if Pos('usb', LowerCase(JStr(root, 'device.type'))) > 0 then
        D.Bus := dbUsb
      else if Pos('scsi', proto) > 0 then
        D.Bus := dbScsi
      else
        D.Bus := dbSata;
      if JInt(root, 'rotation_rate', -1) = 0 then
        D.Kind := dkSsd
      else if JInt(root, 'rotation_rate', -1) > 0 then
        D.Kind := dkHdd;
    end;
    x := root.FindPath('smart_status.passed');
    if (x <> nil) and (x.JSONType = jtBoolean) then
      D.SmartFail := not x.AsBoolean;
    D.TempC := JInt(root, 'temperature.current', -1);
    D.PowerOnHours := JInt(root, 'power_on_time.hours', -1);
    D.PowerCycles := JInt(root, 'power_cycle_count', -1);
    t := root.FindPath('ata_smart_attributes.table');
    if (t <> nil) and (t.JSONType = jtArray) then
      for i := 0 to t.Count - 1 do
      begin
        a := t.Items[i];
        AddAttr(D, JInt(a, 'id', 0), JInt(a, 'value', -1), JInt(a, 'worst', -1), JInt(a, 'thresh', -1),
          QWord(JInt(a, 'raw.value', 0)));
      end;
    nv := root.FindPath('nvme_smart_health_information_log');
    if nv <> nil then
    begin
      D.NvmeCrit := JInt(nv, 'critical_warning', -1);
      if D.TempC < 0 then
        D.TempC := JInt(nv, 'temperature', -1);
      D.NvmeSpare := JInt(nv, 'available_spare', -1);
      D.NvmeSpareThr := JInt(nv, 'available_spare_threshold', -1);
      if JInt(nv, 'percentage_used', -1) >= 0 then
        D.LifePct := Max(0, 100 - JInt(nv, 'percentage_used', 0));
      wr := JInt(nv, 'data_units_written', -1);
      rd := JInt(nv, 'data_units_read', -1);
      if wr >= 0 then
        D.HostWrites := wr * 512000;
      if rd >= 0 then
        D.HostReads := rd * 512000;
      D.PowerCycles := JInt(nv, 'power_cycles', D.PowerCycles);
      D.PowerOnHours := JInt(nv, 'power_on_hours', D.PowerOnHours);
      D.Unsafe := JInt(nv, 'unsafe_shutdowns', -1);
      D.MediaErr := JInt(nv, 'media_errors', -1);
      AddRow(D, 'Critical Warning', IntToStr(D.NvmeCrit), Max(D.NvmeCrit, 0));
      AddRow(D, 'Composite Temperature', IntToStr(D.TempC) + ' °C', Max(D.TempC, 0));
      AddRow(D, 'Available Spare', IntToStr(D.NvmeSpare) + '%', Max(D.NvmeSpare, 0));
      AddRow(D, 'Available Spare Threshold', IntToStr(D.NvmeSpareThr) + '%', Max(D.NvmeSpareThr, 0));
      AddRow(D, 'Percentage Used', IntToStr(JInt(nv, 'percentage_used', 0)) + '%', JInt(nv, 'percentage_used', 0));
      AddRow(D, 'Data Units Written', SmartFmtBytes(D.HostWrites), Max(wr, 0));
      AddRow(D, 'Data Units Read', SmartFmtBytes(D.HostReads), Max(rd, 0));
      AddRow(D, 'Power Cycles', FNum(D.PowerCycles, 0), Max(D.PowerCycles, 0));
      AddRow(D, 'Power On Hours', SmartFmtHours(D.PowerOnHours), Max(D.PowerOnHours, 0));
      AddRow(D, 'Unsafe Shutdowns', FNum(D.Unsafe, 0), Max(D.Unsafe, 0));
      AddRow(D, 'Media and Data Integrity Errors', FNum(D.MediaErr, 0), Max(D.MediaErr, 0));
      AddRow(D, 'Error Log Entries', FNum(JInt(nv, 'num_err_log_entries', 0), 0), JInt(nv, 'num_err_log_entries', 0));
    end;
    D.SmartOk := (Length(D.Attrs) > 0) or (nv <> nil);
    if not D.SmartOk then
    begin
      msg := '';
      x := root.FindPath('smartctl.messages');
      if (x <> nil) and (x.JSONType = jtArray) and (x.Count > 0) then
        msg := JStr(x.Items[0], 'string');
      if msg = '' then
        msg := _('ổ không trả dữ liệu S.M.A.R.T.');
      D.Err := _('Không đọc được S.M.A.R.T.: ') + msg;
    end;
    Result := (D.Model <> '') or (D.Device <> '');
  finally
    root.Free;
  end;
  SmartEvaluate(D);
end;

{ ---------- Windows ---------- }

{$IFDEF WINDOWS}
const
  IOCTL_STORAGE_QUERY_PROPERTY = $002D1400;
  IOCTL_DISK_GET_LENGTH_INFO = $0007405C;
  IOCTL_VOLUME_GET_VOLUME_DISK_EXTENTS = $00560000;
  SMART_RCV_DRIVE_DATA = $0007C088;
  IOCTL_ATA_PASS_THROUGH = $0004D02C;
  IOCTL_SCSI_PASS_THROUGH = $0004D004;
  ATA_FLAGS_DRDY_REQUIRED = 1;
  ATA_FLAGS_DATA_IN = 2;

type
  TAtaPassThrough = packed record   // ATA_PASS_THROUGH_EX (x64)
    Length: Word;
    AtaFlags: Word;
    PathId, TargetId, Lun, Reserved1: Byte;
    DataTransferLength: DWORD;
    TimeOutValue: DWORD;
    ReservedUlong: DWORD;
    {$IFDEF CPU64}Pad: DWORD;{$ENDIF}
    DataBufferOffset: PtrUInt;
    PreviousTaskFile: array[0..7] of Byte;
    CurrentTaskFile: array[0..7] of Byte;
  end;

  TScsiPassThrough = packed record  // SCSI_PASS_THROUGH (x64)
    Length: Word;
    ScsiStatus, PathId, TargetId, Lun, CdbLength, SenseInfoLength, DataIn: Byte;
    Pad1: array[0..2] of Byte;
    DataTransferLength: DWORD;
    TimeOutValue: DWORD;
    {$IFDEF CPU64}Pad2: DWORD;{$ENDIF}
    DataBufferOffset: PtrUInt;
    SenseInfoOffset: DWORD;
    Cdb: array[0..15] of Byte;
    {$IFDEF CPU64}Pad3: DWORD;{$ENDIF}
  end;

function OpenDisk(N: Integer; Full: Boolean): THandle;
var
  acc: DWORD;
begin
  if Full then
    acc := GENERIC_READ or GENERIC_WRITE
  else
    acc := 0;
  Result := CreateFileW(PWideChar(WideString('\\.\PhysicalDrive' + IntToStr(N))), acc,
    FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
end;

function Ioctl(H: THandle; Code: DWORD; InBuf: Pointer; InLen: DWORD; OutBuf: Pointer; OutLen: DWORD; out Ret: DWORD): Boolean;
begin
  Ret := 0;
  Result := DeviceIoControl(H, Code, InBuf, InLen, OutBuf, OutLen, Ret, nil);
end;

function CStrAt(const Buf: array of Byte; Off, Len: Integer): string;
var
  i: Integer;
begin
  Result := '';
  if (Off <= 0) or (Off >= Len) then
    Exit;
  i := Off;
  while (i < Len) and (Buf[i] <> 0) do
  begin
    Result := Result + Chr(Buf[i]);
    Inc(i);
  end;
  Result := Trim(Result);
end;

procedure QueryDescriptor(H: THandle; var D: TDiskHealth);
var
  q: array[0..11] of Byte;
  buf: array[0..1023] of Byte;
  ret: DWORD;
  bus: DWORD;
  vend, prod: string;
  sp: array[0..15] of Byte;
  len: Int64;
begin
  FillChar(q, SizeOf(q), 0);       // PropertyId 0 = StorageDeviceProperty, QueryType 0
  FillChar(buf, SizeOf(buf), 0);
  if Ioctl(H, IOCTL_STORAGE_QUERY_PROPERTY, @q, SizeOf(q), @buf, SizeOf(buf), ret) and (ret >= 32) then
  begin
    vend := CStrAt(buf, PDWORD(@buf[12])^, ret);
    prod := CStrAt(buf, PDWORD(@buf[16])^, ret);
    D.Firmware := CStrAt(buf, PDWORD(@buf[20])^, ret);
    D.Serial := CStrAt(buf, PDWORD(@buf[24])^, ret);
    bus := PDWORD(@buf[28])^;
    case bus of
      1: D.Bus := dbScsi;
      3, 11: D.Bus := dbSata;
      7: D.Bus := dbUsb;
      8, 16: D.Bus := dbRaid;
      10: D.Bus := dbSas;
      14, 15: D.Bus := dbVirtual;
      17: D.Bus := dbNvme;
    else
      D.Bus := dbOther;
    end;
    if (vend <> '') and (Pos(UpperCase(vend), UpperCase(prod)) <> 1) and (Length(vend) > 1) then
      D.Model := Trim(vend + ' ' + prod)
    else
      D.Model := prod;
    if D.Bus = dbNvme then
      D.Kind := dkNvme;
  end;
  // SSD / HDD: StorageDeviceSeekPenaltyProperty (7)
  FillChar(q, SizeOf(q), 0);
  q[0] := 7;
  FillChar(sp, SizeOf(sp), 0);
  if (D.Kind = dkUnknown) and Ioctl(H, IOCTL_STORAGE_QUERY_PROPERTY, @q, SizeOf(q), @sp, SizeOf(sp), ret) and (ret >= 9) then
    if sp[8] <> 0 then
      D.Kind := dkHdd
    else
      D.Kind := dkSsd;
  len := 0;
  if Ioctl(H, IOCTL_DISK_GET_LENGTH_INFO, nil, 0, @len, SizeOf(len), ret) then
    D.Size := len;
end;

{ lệnh ATA đọc 512 byte: Cmd EC = IDENTIFY · B0/D0 = đọc thuộc tính · B0/D1 = đọc ngưỡng }
function AtaRead(H: THandle; Bus: TDiskBus; Cmd, Feat: Byte; out Data: array of Byte; out How: string): Boolean;
var
  inb: array[0..63] of Byte;
  outb: array[0..1023] of Byte;
  ret: DWORD;
  ap: array[0..48 + 512 - 1] of Byte;
  pap: ^TAtaPassThrough;
  sp: array[0..SizeOf(TScsiPassThrough) + 32 + 512 + 16] of Byte;
  psp: ^TScsiPassThrough;
  dataOff, k: Integer;
  cyl: Boolean;
begin
  Result := False;
  How := '';
  cyl := Cmd = $B0;
  if Bus <> dbUsb then
  begin
    // 1) SMART_RCV_DRIVE_DATA (SENDCMDINPARAMS 32 byte → SENDCMDOUTPARAMS 16 + 512)
    FillChar(inb, SizeOf(inb), 0);
    FillChar(outb, SizeOf(outb), 0);
    PDWORD(@inb[0])^ := 512;      // cBufferSize
    inb[4] := Feat;               // bFeaturesReg
    inb[5] := 1;                  // bSectorCountReg
    inb[6] := 1;                  // bSectorNumberReg
    if cyl then
    begin
      inb[7] := $4F;              // bCylLowReg
      inb[8] := $C2;              // bCylHighReg
    end;
    inb[9] := $A0;                // bDriveHeadReg
    inb[10] := Cmd;               // bCommandReg
    inb[12] := 0;                 // bDriveNumber (disk.sys tự điền theo ổ)
    if Ioctl(H, SMART_RCV_DRIVE_DATA, @inb, 32, @outb, 16 + 512, ret) and (ret >= 16 + 512) and (outb[4] = 0) then
    begin
      Move(outb[16], Data[0], 512);
      How := 'ata';
      Exit(True);
    end;
    // 2) IOCTL_ATA_PASS_THROUGH
    FillChar(ap, SizeOf(ap), 0);
    pap := @ap[0];
    pap^.Length := SizeOf(TAtaPassThrough);
    pap^.AtaFlags := ATA_FLAGS_DATA_IN or ATA_FLAGS_DRDY_REQUIRED;
    pap^.DataTransferLength := 512;
    pap^.TimeOutValue := 5;
    pap^.DataBufferOffset := SizeOf(TAtaPassThrough);
    pap^.CurrentTaskFile[0] := Feat;
    pap^.CurrentTaskFile[1] := 1;
    pap^.CurrentTaskFile[2] := 1;
    if cyl then
    begin
      pap^.CurrentTaskFile[3] := $4F;
      pap^.CurrentTaskFile[4] := $C2;
    end;
    pap^.CurrentTaskFile[5] := $A0;
    pap^.CurrentTaskFile[6] := Cmd;
    if Ioctl(H, IOCTL_ATA_PASS_THROUGH, @ap, SizeOf(ap), @ap, SizeOf(ap), ret) and (ret >= SizeOf(TAtaPassThrough) + 512) and
      (pap^.CurrentTaskFile[6] and 1 = 0) then   // thanh ghi trạng thái: bit ERR
    begin
      Move(ap[SizeOf(TAtaPassThrough)], Data[0], 512);
      How := 'ata-pt';
      Exit(True);
    end;
  end;
  // 3) SCSI pass-through + lệnh SAT (ổ USB / cầu SATA–USB): ATA PASS-THROUGH(16) rồi (12)
  for k := 0 to 1 do
  begin
    FillChar(sp, SizeOf(sp), 0);
    psp := @sp[0];
    psp^.Length := SizeOf(TScsiPassThrough);
    psp^.SenseInfoLength := 32;
    psp^.DataIn := 1;
    psp^.DataTransferLength := 512;
    psp^.TimeOutValue := 5;
    psp^.SenseInfoOffset := SizeOf(TScsiPassThrough);
    dataOff := (SizeOf(TScsiPassThrough) + 32 + 7) and not 7;
    psp^.DataBufferOffset := dataOff;
    if k = 0 then
    begin
      psp^.CdbLength := 16;
      psp^.Cdb[0] := $85;
      psp^.Cdb[1] := 4 shl 1;     // PIO data-in
      psp^.Cdb[2] := $0E;         // T_DIR vào, BYTE_BLOCK, T_LENGTH = số sector
      psp^.Cdb[4] := Feat;
      psp^.Cdb[6] := 1;
      psp^.Cdb[8] := 1;
      if cyl then
      begin
        psp^.Cdb[10] := $4F;
        psp^.Cdb[12] := $C2;
      end;
      psp^.Cdb[13] := $A0;
      psp^.Cdb[14] := Cmd;
    end
    else
    begin
      psp^.CdbLength := 12;
      psp^.Cdb[0] := $A1;
      psp^.Cdb[1] := 4 shl 1;
      psp^.Cdb[2] := $0E;
      psp^.Cdb[3] := Feat;
      psp^.Cdb[4] := 1;
      psp^.Cdb[5] := 1;
      if cyl then
      begin
        psp^.Cdb[6] := $4F;
        psp^.Cdb[7] := $C2;
      end;
      psp^.Cdb[8] := $A0;
      psp^.Cdb[9] := Cmd;
    end;
    if Ioctl(H, IOCTL_SCSI_PASS_THROUGH, @sp, dataOff + 512, @sp, dataOff + 512, ret) and (psp^.ScsiStatus = 0) and
      (ret >= DWORD(dataOff) + 512) then
    begin
      Move(sp[dataOff], Data[0], 512);
      // cầu USB không hỗ trợ thường trả toàn số 0
      for dataOff := 0 to 511 do
        if Data[dataOff] <> 0 then
        begin
          How := 'sat';
          Exit(True);
        end;
      dataOff := (SizeOf(TScsiPassThrough) + 32 + 7) and not 7;
    end;
  end;
end;

function AtaStr(const Id: array of Byte; W0, Words: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := W0 to W0 + Words - 1 do
    Result := Result + Chr(Id[i * 2 + 1]) + Chr(Id[i * 2]);
  Result := Trim(Result);
end;

procedure ReadAta(H: THandle; var D: TDiskHealth);
var
  id, av, th: array[0..511] of Byte;
  how, how2: string;
  i, j, n: Integer;
  raw: QWord;
  thr: Integer;
begin
  if AtaRead(H, D.Bus, $EC, 0, id, how) then
  begin
    if AtaStr(id, 27, 20) <> '' then
      D.Model := AtaStr(id, 27, 20);
    if AtaStr(id, 10, 10) <> '' then
      D.Serial := AtaStr(id, 10, 10);
    if AtaStr(id, 23, 4) <> '' then
      D.Firmware := AtaStr(id, 23, 4);
    n := id[217 * 2] or (id[217 * 2 + 1] shl 8);
    if n = 1 then
      D.Kind := dkSsd
    else if (n >= $401) and (n < $FFFF) then
      D.Kind := dkHdd;
  end;
  if not AtaRead(H, D.Bus, $B0, $D0, av, how) then
  begin
    D.Err := _('Không đọc được S.M.A.R.T. – cần Quyền quản trị; ổ sau bộ điều khiển RAID hoặc hộp USB không hỗ trợ thì Windows không cho đọc');
    Exit;
  end;
  FillChar(th, SizeOf(th), 0);
  AtaRead(H, D.Bus, $B0, $D1, th, how2);
  D.Source := how;
  for i := 0 to 29 do
  begin
    j := 2 + i * 12;
    if av[j] = 0 then
      Continue;
    raw := 0;
    for n := 5 downto 0 do
      raw := (raw shl 8) or av[j + 5 + n];
    thr := -1;
    for n := 0 to 29 do
      if th[2 + n * 12] = av[j] then
      begin
        thr := th[2 + n * 12 + 1];
        Break;
      end;
    AddAttr(D, av[j], av[j + 3], av[j + 4], thr, raw);
  end;
  D.SmartOk := Length(D.Attrs) > 0;
  if not D.SmartOk then
    D.Err := _('Ổ không trả bảng thuộc tính S.M.A.R.T.');
end;

function Le64(const B: array of Byte; Off: Integer): QWord;
var
  i: Integer;
begin
  Result := 0;
  for i := 7 downto 0 do
    Result := (Result shl 8) or B[Off + i];
end;

procedure ReadNvme(H: THandle; var D: TDiskHealth);
const
  HDR = 8;     // STORAGE_PROPERTY_QUERY: PropertyId + QueryType
  PSD = 40;    // STORAGE_PROTOCOL_SPECIFIC_DATA
var
  buf: array[0..HDR + PSD + 4096 - 1] of Byte;
  ret: DWORD;
  off, k: Integer;
  wr, rd: QWord;
begin
  FillChar(buf, SizeOf(buf), 0);
  PDWORD(@buf[0])^ := 50;           // StorageDeviceProtocolSpecificProperty
  PDWORD(@buf[4])^ := 0;            // PropertyStandardQuery
  PDWORD(@buf[HDR + 0])^ := 3;      // ProtocolTypeNvme
  PDWORD(@buf[HDR + 4])^ := 2;      // NVMeDataTypeLogPage
  PDWORD(@buf[HDR + 8])^ := 2;      // NVME_LOG_PAGE_HEALTH_INFO
  PDWORD(@buf[HDR + 12])^ := 0;
  PDWORD(@buf[HDR + 16])^ := PSD;   // ProtocolDataOffset
  PDWORD(@buf[HDR + 20])^ := 512;   // ProtocolDataLength
  PDWORD(@buf[HDR + 28])^ := $FFFFFFFF;  // ProtocolDataRequestSubValue2 = NSID mọi namespace
  if not Ioctl(H, IOCTL_STORAGE_QUERY_PROPERTY, @buf, SizeOf(buf), @buf, SizeOf(buf), ret) or (ret < HDR + PSD + 200) then
  begin
    D.Err := _('Không đọc được bản ghi sức khoẻ NVMe – cần Quyền quản trị (Windows 10 trở lên)');
    Exit;
  end;
  // STORAGE_PROTOCOL_DATA_DESCRIPTOR: Version, Size, rồi STORAGE_PROTOCOL_SPECIFIC_DATA
  off := 8 + Integer(PDWORD(@buf[8 + 16])^);
  if (off < 8) or (off + 512 > SizeOf(buf)) then
    off := HDR + PSD;
  D.NvmeCrit := buf[off + 0];
  k := buf[off + 1] or (buf[off + 2] shl 8);
  if k > 200 then
    D.TempC := k - 273;
  D.NvmeSpare := buf[off + 3];
  D.NvmeSpareThr := buf[off + 4];
  D.LifePct := Max(0, 100 - buf[off + 5]);
  rd := Le64(buf, off + 32);
  wr := Le64(buf, off + 48);
  D.HostReads := Int64(rd) * 512000;
  D.HostWrites := Int64(wr) * 512000;
  D.PowerCycles := Int64(Le64(buf, off + 112));
  D.PowerOnHours := Int64(Le64(buf, off + 128));
  D.Unsafe := Int64(Le64(buf, off + 144));
  D.MediaErr := Int64(Le64(buf, off + 160));
  AddRow(D, 'Critical Warning', IntToStr(D.NvmeCrit), D.NvmeCrit);
  AddRow(D, 'Composite Temperature', IntToStr(D.TempC) + ' °C', Max(D.TempC, 0));
  AddRow(D, 'Available Spare', IntToStr(D.NvmeSpare) + '%', D.NvmeSpare);
  AddRow(D, 'Available Spare Threshold', IntToStr(D.NvmeSpareThr) + '%', D.NvmeSpareThr);
  AddRow(D, 'Percentage Used', IntToStr(buf[off + 5]) + '%', buf[off + 5]);
  AddRow(D, 'Data Units Written', SmartFmtBytes(D.HostWrites), wr);
  AddRow(D, 'Data Units Read', SmartFmtBytes(D.HostReads), rd);
  AddRow(D, 'Power Cycles', FNum(D.PowerCycles, 0), QWord(D.PowerCycles));
  AddRow(D, 'Power On Hours', SmartFmtHours(D.PowerOnHours), QWord(D.PowerOnHours));
  AddRow(D, 'Unsafe Shutdowns', FNum(D.Unsafe, 0), QWord(D.Unsafe));
  AddRow(D, 'Media and Data Integrity Errors', FNum(D.MediaErr, 0), QWord(D.MediaErr));
  AddRow(D, 'Error Log Entries', FNum(Int64(Le64(buf, off + 176)), 0), Le64(buf, off + 176));
  AddRow(D, 'Warning Temperature Time', FNum(PDWORD(@buf[off + 192])^, 0) + ' ' + _('phút'), PDWORD(@buf[off + 192])^);
  AddRow(D, 'Critical Temperature Time', FNum(PDWORD(@buf[off + 196])^, 0) + ' ' + _('phút'), PDWORD(@buf[off + 196])^);
  D.Source := 'nvme';
  D.SmartOk := True;
end;

procedure MapLetters(var A: TDiskHealthArray);
var
  c: Char;
  h: THandle;
  buf: array[0..1023] of Byte;
  ret: DWORD;
  n, i, j, disk: Integer;
  t: UINT;
begin
  for c := 'C' to 'Z' do
  begin
    t := GetDriveTypeW(PWideChar(WideString(c + ':\')));
    if not (t in [DRIVE_FIXED, DRIVE_REMOVABLE]) then
      Continue;
    h := CreateFileW(PWideChar(WideString('\\.\' + c + ':')), 0, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
    if h = INVALID_HANDLE_VALUE then
      Continue;
    try
      FillChar(buf, SizeOf(buf), 0);
      if Ioctl(h, IOCTL_VOLUME_GET_VOLUME_DISK_EXTENTS, nil, 0, @buf, SizeOf(buf), ret) and (ret >= 8) then
      begin
        n := PDWORD(@buf[0])^;
        for i := 0 to Min(n, 40) - 1 do
        begin
          disk := PDWORD(@buf[8 + i * 24])^;
          for j := 0 to High(A) do
            if (A[j].Index = disk) and (Pos(c + ':', A[j].Letters) = 0) then
              A[j].Letters := Trim(A[j].Letters + ' ' + c + ':');
        end;
      end;
    finally
      CloseHandle(h);
    end;
  end;
end;

function ReadWindows(out Err: string): TDiskHealthArray;
var
  n, miss: Integer;
  h: THandle;
  d: TDiskHealth;
  full, anyDenied: Boolean;
begin
  Result := nil;
  Err := '';
  miss := 0;
  anyDenied := False;
  for n := 0 to 63 do
  begin
    full := True;
    h := OpenDisk(n, True);
    if h = INVALID_HANDLE_VALUE then
    begin
      if GetLastError = ERROR_ACCESS_DENIED then
        anyDenied := True;
      full := False;
      h := OpenDisk(n, False);
    end;
    if h = INVALID_HANDLE_VALUE then
    begin
      Inc(miss);
      if miss >= 8 then
        Break;
      Continue;
    end;
    miss := 0;
    try
      InitDisk(d);
      d.Index := n;
      d.Device := '\\.\PhysicalDrive' + IntToStr(n);
      QueryDescriptor(h, d);
      if not full then
        d.Err := _('Cần chạy tFolderAudit bằng Quyền quản trị để đọc S.M.A.R.T.')
      else if d.Bus = dbNvme then
        ReadNvme(h, d)
      else if d.Bus = dbVirtual then
        d.Err := _('Ổ ảo – không có S.M.A.R.T.')
      else if d.Bus in [dbRaid] then
      begin
        ReadAta(h, d);
        if not d.SmartOk then
          d.Err := _('Ổ sau bộ điều khiển RAID – Windows không cho đọc S.M.A.R.T.; dùng công cụ của hãng RAID');
      end
      else
        ReadAta(h, d);
    finally
      CloseHandle(h);
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := d;
  end;
  MapLetters(Result);
  if anyDenied then
    Err := _('Chưa chạy bằng Quyền quản trị – Windows chỉ cho đọc S.M.A.R.T. khi có quyền quản trị (bấm Quyền quản trị ở đầu cửa sổ).');
end;
{$ENDIF}

{ ---------- Linux / macOS: smartctl ---------- }

{$IFNDEF WINDOWS}
function FindSmartctl: string;
const
  CANDS: array[0..6] of string = ('/usr/sbin/smartctl', '/usr/bin/smartctl', '/usr/local/sbin/smartctl',
    '/usr/local/bin/smartctl', '/opt/homebrew/bin/smartctl', '/bin/smartctl', '/sbin/smartctl');
var
  c: string;
begin
  for c in CANDS do
    if FileExists(c) then
      Exit(c);
  Result := '';
end;

function RunOut(const Exe: string; const Args: array of string): string;
var
  p: TProcess;
  s: TStringStream;
  buf: array[0..65535] of Byte;
  n: LongInt;
  a: string;
begin
  Result := '';
  p := TProcess.Create(nil);
  s := TStringStream.Create('');
  try
    p.Executable := Exe;
    for a in Args do
      p.Parameters.Add(a);
    p.Options := [poUsePipes, poNoConsole];
    try
      p.Execute;
      repeat
        n := p.Output.Read(buf, SizeOf(buf));
        if n > 0 then
          s.Write(buf, n)
        else if p.Running then
          Sleep(5);
      until (n <= 0) and not p.Running;
      repeat
        n := p.Output.Read(buf, SizeOf(buf));
        if n > 0 then
          s.Write(buf, n);
      until n <= 0;
    except
    end;
    Result := s.DataString;
  finally
    s.Free;
    p.Free;
  end;
end;

procedure MapMounts(var A: TDiskHealthArray);
var
  l: TStringList;
  i, j: Integer;
  parts: TStringArray;
  dev, base: string;
begin
  if not FileExists('/proc/mounts') then
    Exit;
  l := TStringList.Create;
  try
    try
      l.LoadFromFile('/proc/mounts');
    except
      Exit;
    end;
    for i := 0 to l.Count - 1 do
    begin
      parts := l[i].Split([' ']);
      if Length(parts) < 2 then
        Continue;
      dev := parts[0];
      if Pos('/dev/', dev) <> 1 then
        Continue;
      for j := 0 to High(A) do
      begin
        base := A[j].Device;
        if (base <> '') and (Pos(base, dev) = 1) and (Length(A[j].Letters) < 60) and
          (Pos(' ' + parts[1] + ' ', ' ' + A[j].Letters + ' ') = 0) then
          A[j].Letters := Trim(A[j].Letters + ' ' + StringReplace(parts[1], '\040', ' ', [rfReplaceAll]));
      end;
    end;
  finally
    l.Free;
  end;
end;

function ReadSysBlock: TDiskHealthArray;
var
  i, k: Integer;
  sr: TSearchRec;
  d: TDiskHealth;
  n, base: string;
  l: TStringList;

  function ReadLine(const F: string): string;
  begin
    Result := '';
    if not FileExists(F) then
      Exit;
    l.Clear;
    try
      l.LoadFromFile(F);
      if l.Count > 0 then
        Result := Trim(l[0]);
    except
    end;
  end;

begin
  Result := nil;
  l := TStringList.Create;
  try
    if FindFirst('/sys/block/*', faAnyFile, sr) = 0 then
      try
        repeat
          n := sr.Name;
          if (Pos('loop', n) = 1) or (Pos('ram', n) = 1) or (Pos('zram', n) = 1) or (Pos('dm-', n) = 1) or
            (Pos('sr', n) = 1) or (Pos('md', n) = 1) or (n = '.') or (n = '..') then
            Continue;
          base := '/sys/block/' + n;
          InitDisk(d);
          d.Index := Length(Result);
          d.Device := '/dev/' + n;
          d.Model := ReadLine(base + '/device/model');
          if d.Model = '' then
            d.Model := n;
          d.Serial := ReadLine(base + '/device/serial');
          d.Size := StrToInt64Def(ReadLine(base + '/size'), 0) * 512;
          if Pos('nvme', n) = 1 then
          begin
            d.Bus := dbNvme;
            d.Kind := dkNvme;
          end
          else if ReadLine(base + '/queue/rotational') = '0' then
            d.Kind := dkSsd
          else if ReadLine(base + '/queue/rotational') = '1' then
            d.Kind := dkHdd;
          if Pos('vd', n) = 1 then
          begin
            d.Bus := dbVirtual;
            d.Kind := dkUnknown;
          end;
          d.Err := _('Cần smartctl (gói smartmontools) và quyền root để đọc S.M.A.R.T.');
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := d;
        until FindNext(sr) <> 0;
      finally
        FindClose(sr);
      end;
  finally
    l.Free;
  end;
  // thứ tự theo tên thiết bị (sda, sdb… / nvme0n1…)
  for i := 1 to High(Result) do
  begin
    d := Result[i];
    k := i - 1;
    while (k >= 0) and (CompareStr(Result[k].Device, d.Device) > 0) do
    begin
      Result[k + 1] := Result[k];
      Dec(k);
    end;
    Result[k + 1] := d;
  end;
  for i := 0 to High(Result) do
    Result[i].Index := i;
end;

function ReadUnix(out Err: string): TDiskHealthArray;
var
  exe, js: string;
  scan, devs, x: TJSONData;
  i: Integer;
  d: TDiskHealth;
  name, typ: string;
begin
  Result := nil;
  Err := '';
  exe := FindSmartctl;
  if exe = '' then
  begin
    Result := ReadSysBlock;
    {$IFDEF DARWIN}
    Err := _('Chưa có smartctl – cài: brew install smartmontools, rồi chạy bằng sudo.');
    {$ELSE}
    Err := _('Chưa có smartctl – cài gói smartmontools (VD sudo apt install smartmontools), rồi chạy bằng quyền root.');
    {$ENDIF}
    for i := 0 to High(Result) do
      SmartEvaluate(Result[i]);
    MapMounts(Result);
    Exit;
  end;
  js := RunOut(exe, ['--scan', '-j']);
  try
    scan := GetJSON(js);
  except
    scan := nil;
  end;
  try
    devs := nil;
    if scan <> nil then
      devs := scan.FindPath('devices');
    if (devs = nil) or (devs.JSONType <> jtArray) or (devs.Count = 0) then
    begin
      Result := ReadSysBlock;
      {$IFDEF UNIX}
      if fpGetEUID = 0 then
        Err := _('smartctl không thấy ổ nào có S.M.A.R.T. (máy ảo / ổ ảo không có S.M.A.R.T.).')
      else
      {$ENDIF}
        Err := _('smartctl không tìm thấy ổ nào – cần chạy bằng quyền root (sudo).');
      for i := 0 to High(Result) do
        if Result[i].Bus = dbVirtual then
          Result[i].Err := _('Ổ ảo – không có S.M.A.R.T.')
        else
          Result[i].Err := _('smartctl không đọc được ổ này');
      for i := 0 to High(Result) do
        SmartEvaluate(Result[i]);
      MapMounts(Result);
      Exit;
    end;
    for i := 0 to devs.Count - 1 do
    begin
      x := devs.Items[i];
      name := JStr(x, 'name');
      typ := JStr(x, 'type');
      if name = '' then
        Continue;
      if typ <> '' then
        js := RunOut(exe, ['-a', '-j', '-d', typ, name])
      else
        js := RunOut(exe, ['-a', '-j', name]);
      SmartFromSmartctlJson(js, d);
      if d.Device = '' then
        d.Device := name;
      {$IFDEF LINUX}
      if Pos('/usb', fpReadLink('/sys/block/' + ExtractFileName(d.Device))) > 0 then
      begin
        d.Bus := dbUsb;
        SmartEvaluate(d);
      end;
      {$ENDIF}
      d.Index := Length(Result);
      if (d.Model = '') then
        d.Model := name;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := d;
    end;
  finally
    scan.Free;
  end;
  MapMounts(Result);
  {$IFDEF UNIX}
  if (fpGetEUID <> 0) and (Length(Result) > 0) then
    for i := 0 to High(Result) do
      if not Result[i].SmartOk then
      begin
        Err := _('Cần chạy bằng quyền root (sudo) để smartctl đọc S.M.A.R.T.');
        Break;
      end;
  {$ENDIF}
end;
{$ENDIF}

function ReadFixtures(const List: string): TDiskHealthArray;
var
  parts: TStringArray;
  i: Integer;
  s: TStringList;
  d: TDiskHealth;
begin
  Result := nil;
  parts := List.Split([';']);
  s := TStringList.Create;
  try
    for i := 0 to High(parts) do
      if FileExists(Trim(parts[i])) then
      begin
        s.LoadFromFile(Trim(parts[i]));
        SmartFromSmartctlJson(s.Text, d);
        d.Index := Length(Result);
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := d;
      end;
  finally
    s.Free;
  end;
end;

function SmartReadAll(out Err: string): TDiskHealthArray;
var
  i: Integer;
begin
  Err := '';
  if SysUtils.GetEnvironmentVariable('TKIT_SMARTCTL_JSON') <> '' then
    Exit(ReadFixtures(SysUtils.GetEnvironmentVariable('TKIT_SMARTCTL_JSON')));
  if SysUtils.GetEnvironmentVariable('TKIT_SMART_DEMO') <> '' then
    Exit(SmartDemo);
  {$IFDEF WINDOWS}
  Result := ReadWindows(Err);
  for i := 0 to High(Result) do
    SmartEvaluate(Result[i]);
  {$ELSE}
  Result := ReadUnix(Err);
  {$ENDIF}
  if (Length(Result) = 0) and (Err = '') then
    Err := _('Không tìm thấy ổ đĩa vật lý nào.');
  i := 0;
end;

{ ---------- JSON ---------- }

function SmartJson(const A: TDiskHealthArray): string;
var
  root, o, f, at: TJSONObject;
  arr, fa, aa: TJSONArray;
  i, j: Integer;

  procedure PutI(Obj: TJSONObject; const K: string; V: Int64);
  begin
    if V >= 0 then
      Obj.Add(K, V)
    else
      Obj.Add(K, TJSONNull.Create);
  end;

begin
  root := TJSONObject.Create;
  try
    arr := TJSONArray.Create;
    root.Add('disks', arr);
    for i := 0 to High(A) do
    begin
      o := TJSONObject.Create;
      arr.Add(o);
      o.Add('index', A[i].Index);
      o.Add('device', A[i].Device);
      o.Add('model', A[i].Model);
      o.Add('serial', A[i].Serial);
      o.Add('firmware', A[i].Firmware);
      o.Add('type', SmartKindName(A[i]));
      o.Add('size_bytes', A[i].Size);
      o.Add('volumes', A[i].Letters);
      o.Add('smart_ok', A[i].SmartOk);
      o.Add('status', LowerCase(Copy(GetEnumName(TypeInfo(TDiskStatus), Ord(A[i].Status)), 3, 20)));
      o.Add('status_text', SmartStatusName(A[i].Status));
      o.Add('verdict', A[i].Verdict);
      if A[i].Err <> '' then
        o.Add('error', A[i].Err);
      PutI(o, 'temperature_c', A[i].TempC);
      PutI(o, 'power_on_hours', A[i].PowerOnHours);
      PutI(o, 'power_cycles', A[i].PowerCycles);
      PutI(o, 'host_writes_bytes', A[i].HostWrites);
      PutI(o, 'host_reads_bytes', A[i].HostReads);
      PutI(o, 'life_left_pct', A[i].LifePct);
      if A[i].Tbw > 0 then
        o.Add('tbw_tb', Round(A[i].Tbw))
      else
        o.Add('tbw_tb', TJSONNull.Create);
      PutI(o, 'reallocated', A[i].Realloc);
      PutI(o, 'pending', A[i].Pending);
      PutI(o, 'uncorrectable', A[i].Uncorr);
      PutI(o, 'media_errors', A[i].MediaErr);
      PutI(o, 'crc_errors', A[i].Crc);
      PutI(o, 'unsafe_shutdowns', A[i].Unsafe);
      fa := TJSONArray.Create;
      o.Add('findings', fa);
      for j := 0 to High(A[i].Findings) do
      begin
        f := TJSONObject.Create;
        f.Add('level', LowerCase(Copy(GetEnumName(TypeInfo(TDiskStatus), Ord(A[i].Findings[j].Level)), 3, 20)));
        f.Add('text', A[i].Findings[j].Text);
        fa.Add(f);
      end;
      aa := TJSONArray.Create;
      o.Add('attributes', aa);
      for j := 0 to High(A[i].Attrs) do
      begin
        at := TJSONObject.Create;
        if A[i].Attrs[j].Id > 0 then
          at.Add('id', A[i].Attrs[j].Id);
        at.Add('name', A[i].Attrs[j].Name);
        if A[i].Attrs[j].Cur >= 0 then
          at.Add('value', A[i].Attrs[j].Cur);
        if A[i].Attrs[j].Worst >= 0 then
          at.Add('worst', A[i].Attrs[j].Worst);
        if A[i].Attrs[j].Thresh >= 0 then
          at.Add('thresh', A[i].Attrs[j].Thresh);
        at.Add('raw', Int64(A[i].Attrs[j].Raw and $7FFFFFFFFFFFFFFF));
        at.Add('decoded', A[i].Attrs[j].Value);
        if A[i].Attrs[j].Failing then
          at.Add('failing', True);
        aa.Add(at);
      end;
    end;
    Result := root.FormatJSON([foSingleLineArray], 1);
  finally
    root.Free;
  end;
end;

end.
