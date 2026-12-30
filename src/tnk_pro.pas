{ tNetKit – tính năng Pro (cùng cách tFolderAudit / tVideoAuto).
  Mở khi: đã kích hoạt mã Pro còn hạn (tnk_license), hoặc đang trong 30 ngày dùng thử tính từ lần chạy đầu.
  Nguyên tắc: chẩn đoán & quét cho một mạng luôn miễn phí; Pro = tự động hoá, nhiều máy / nhiều chi nhánh, chia sẻ cho người khác.
  Không phụ thuộc LCL (dùng chung giao diện, dòng lệnh, dịch vụ). }
unit tnk_pro;

{$mode objfpc}{$H+}

interface

const
  { phần miễn phí của tính năng có giới hạn }
  FREE_MONITORS = 5;     // giám sát kết nối: số mục
  FREE_ENDPOINTS = 10;   // máy nhận kiểm kê: số máy trạm
  FREE_EXPIRY = 10;      // hạn dùng: số mục theo dõi
  FREE_CFGDEVS = 3;      // sao lưu cấu hình: số thiết bị

type
  TProFeat = (
    pfAlerts,      // gửi cảnh báo ra ngoài: Telegram / email / webhook
    pfSchedule,    // quét định kỳ tự động (trong app và --agent)
    pfMonitors,    // giám sát kết nối quá FREE_MONITORS mục
    pfEndpoints,   // máy nhận kiểm kê quá FREE_ENDPOINTS máy trạm
    pfMultiSite,   // nhiều chi nhánh: chuyển tiếp lên máy nhận trung tâm
    pfWebShare,    // bảng điều khiển web mở cho máy khác trong mạng (127.0.0.1 luôn miễn phí)
    pfCleanReport,       // báo cáo sạch: không ghi tên / logo / chân trang tNetKit (quy tắc chung tKit – docs/tGKIT.md)
    pfLineLong,    // chất lượng đường truyền: đo dài hạn > 1 giờ / chạy nền liên tục nhiều ngày
    pfSwitchAll,   // switch & cổng: đọc mọi switch một lượt + nối dây đúng cổng trên sơ đồ (tra một thiết bị luôn miễn phí)
    pfIpamMulti,   // địa chỉ IP: nhiều mạng / chi nhánh (một mạng luôn miễn phí)
    pfHandover,    // hồ sơ mạng bàn giao (mẫu Xuất báo cáo)
    pfExpiry,      // hạn dùng: theo dõi quá FREE_EXPIRY mục
    pfFlow,        // lưu lượng toàn mạng: máy nhận NetFlow / IPFIX / sFlow
    pfConfigBackup, // sao lưu cấu hình quá FREE_CFGDEVS thiết bị
    pfNetUsage,    // hoạt động mạng: mức dùng dữ liệu theo ứng dụng (lịch sử), cảnh báo ứng dụng dùng nhiều / lần đầu ra mạng
    pfPowerSched,  // nguồn & đánh thức: hẹn giờ ngủ / dậy lặp lại, lịch Wake-on-LAN
    pfSpeedSched,  // tốc độ Internet: đo theo lịch (mỗi N giờ, khung cao điểm) + cảnh báo dưới gói cước (đo tay luôn miễn phí)
    pfCveWatch     // lỗ hổng đã công bố: đối chiếu mọi thiết bị một lượt, tự kiểm tra hằng ngày + cảnh báo CVE KEV mới (một thiết bị luôn miễn phí)
  );

{ Được dùng tính năng F không (đã kích hoạt, hoặc còn dùng thử). TNK_PRO_TEST=locked: giả lập hết dùng thử (tnk_license). }
function ProAllowed(F: TProFeat): Boolean;
{ Báo cáo sạch: B and ProAllowed(pfCleanReport) – mọi bộ ghi báo cáo đọc qua đây (docs/tGKIT.md › Báo cáo sạch). }
function ProClean(B: Boolean): Boolean;
{ Đã kích hoạt bản Pro (mã kích hoạt còn hạn). }
function ProUnlocked: Boolean;
{ "<tên> là tính năng PRO. <tình trạng>. Kích hoạt: …" }
function ProLockedMsg(F: TProFeat): string;
{ Nhãn gắn cạnh tính năng Pro: "PRO" hoặc "PRO · dùng thử". }
function ProTag: string;
function ProFeatName(F: TProFeat): string;
{ Nhãn ngắn để ghép vào chữ: " · PRO" }
function ProSuffix: string;
{ Danh sách tính năng PRO, mỗi mục một dòng "• …" (hộp Kích hoạt Pro, --license). }
function ProFeatList: string;

implementation

uses
  SysUtils, tnk_license, tnk_i18n;

function ProUnlocked: Boolean;
begin
  Result := ProState = psLicensed;
end;

function ProAllowed(F: TProFeat): Boolean;
begin
  Result := ProState in [psLicensed, psTrial];
end;

function ProClean(B: Boolean): Boolean;
begin
  Result := B and ProAllowed(pfCleanReport);
end;

function ProTag: string;
begin
  if ProState = psTrial then
    Result := _('PRO · dùng thử')
  else
    Result := 'PRO';   {noi18n}
end;

function ProLockedMsg(F: TProFeat): string;
begin
  Result := Format(_('%s là tính năng PRO.'), [ProFeatName(F)]) + ' ' + ProUnlockHint;
end;

function ProSuffix: string;
begin
  Result := ' · PRO';   {noi18n}
end;

function ProFeatName(F: TProFeat): string;
begin
  case F of
    pfAlerts: Result := _('Gửi cảnh báo Telegram / email / webhook');
    pfSchedule: Result := _('Quét định kỳ tự động');
    pfMonitors: Result := Format(_('Giám sát uptime trên %d mục'), [FREE_MONITORS]);
    pfEndpoints: Result := Format(_('Máy nhận kiểm kê trên %d máy trạm'), [FREE_ENDPOINTS]);
    pfMultiSite: Result := _('Nhiều chi nhánh (chuyển tiếp lên máy nhận trung tâm)');
    pfWebShare: Result := _('Bảng điều khiển web cho máy khác trong mạng');
    pfCleanReport: Result := _('Báo cáo sạch (không ghi tên, logo tNetKit)');
    pfLineLong: Result := _('Đo chất lượng đường truyền dài hạn (trên 1 giờ, chạy nền nhiều ngày)');
    pfSwitchAll: Result := _('Đọc mọi switch một lượt & nối dây theo nhiều switch trên sơ đồ');
    pfIpamMulti: Result := _('Quản lý địa chỉ IP nhiều mạng / chi nhánh');
    pfHandover: Result := _('Hồ sơ mạng bàn giao');
    pfExpiry: Result := Format(_('Theo dõi hạn dùng trên %d mục'), [FREE_EXPIRY]);
    pfFlow: Result := _('Lưu lượng toàn mạng (NetFlow / IPFIX / sFlow)');
    pfConfigBackup: Result := Format(_('Sao lưu cấu hình trên %d thiết bị'), [FREE_CFGDEVS]);
    pfNetUsage: Result := _('Mức dùng dữ liệu theo ứng dụng (lịch sử) & cảnh báo hoạt động mạng');
    pfPowerSched: Result := _('Hẹn giờ ngủ / dậy lặp lại & lịch Wake-on-LAN');
    pfSpeedSched: Result := _('Đo tốc độ Internet theo lịch & cảnh báo dưới gói cước');
    pfCveWatch: Result := _('Đối chiếu lỗ hổng mọi thiết bị & cảnh báo CVE KEV mới');
  else
    Result := '';
  end;
end;

function ProFeatList: string;
var
  f: TProFeat;
begin
  Result := '';
  for f := Low(TProFeat) to High(TProFeat) do
  begin
    if Result <> '' then
      Result := Result + LineEnding;
    Result := Result + '• ' + ProFeatName(f);
  end;
end;

end.
