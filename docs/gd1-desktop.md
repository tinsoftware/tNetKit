# tNetKit – Giai đoạn 1: bản máy tính

## 1. Mục tiêu

Một công cụ **nhỏ, chạy ngay, không cần cài trình điều khiển / quyền quản trị** cho IT văn phòng & doanh nghiệp nhỏ Việt Nam:
**quét → kiểm kê → phát hiện thay đổi → báo cáo tiếng Việt**. Khác biệt so với Advanced IP Scanner / Angry IP Scanner:

- **Kho thiết bị có trí nhớ** (tên, nhóm, ghi chú, duyệt) + **so sánh giữa các lần quét** – trả lời "mạng có gì lạ so với hôm qua?".
- **Báo cáo HTML tiếng Việt** in / gửi quản lý được ngay.
- **Đa nền tảng** (Windows trước; Linux / macOS chạy từ mã nguồn), **bản dòng lệnh** cho lịch quét định kỳ.
- **Phạm vi được phép + nhật ký kiểm toán** mặc định – công cụ quản trị có trách nhiệm.

## 2. Kỹ thuật dò (không pcap, không quyền quản trị)

| Bước | Windows | Linux / macOS |
|---|---|---|
| Ping | `IcmpSendEcho` (iphlpapi) | socket ICMP DGRAM (cần `net.ipv4.ping_group_range`; không có → bỏ) |
| Máy chặn ping | TCP connect không chặn tới 8 cổng thăm dò (80, 443, 22, 445, 139, 3389, 8080, 53) | như Windows |
| MAC | `SendARP` (cùng LAN) | đọc `/proc/net/arp` / `arp -an` sau khi quét (máy chỉ trả ARP vẫn được tính) |
| Tên | `getnameinfo` (PTR), NetBIOS NBSTAT UDP 137 | như Windows |
| Nhà sản xuất | OUI IEEE (oui-data, 40.672 mục, nén zlib trong exe) | như Windows |
| Cổng | TCP connect, lô 32 cổng song song, `select` / `poll` | như Windows |
| Loại thiết bị | `GuessKind`: cổng (9100 → máy in, 554 → camera, 5000/5001 → NAS…) + từ khóa nhà sản xuất + TTL (64 Unix, 128 Windows, 255 thiết bị mạng) | như Windows |

Giới hạn: mỗi lần quét ≤ 65.536 địa chỉ; mặc định 64 luồng, chờ 700 ms.

## 3. Dữ liệu (`DataDir`, đổi bằng `TNK_DATA`)

| File | Nội dung |
|---|---|
| `settings.json` | cài đặt, dải gần đây, phạm vi |
| `inventory.json` | kho thiết bị: khóa MAC (máy khác LAN: `ip:<địa chỉ>`), tên / nhóm / ghi chú / duyệt, lần đầu / cuối thấy |
| `history/scan-yyyymmdd-hhnnss.json` | kết quả từng lần quét (dùng để so sánh) |
| `audit.log` | nhật ký kiểm toán (thời gian, tài khoản hệ điều hành, việc, dải) |

## 4. Phát hành

Chỉ phát hành **Windows 64-bit portable** (zip: `tNetKit.exe`, `tNetKit-cli.exe`, hướng dẫn). Tự cập nhật 3 nguồn như tVideoAuto.
Cần ký số mã (code signing) trước khi phát hành rộng – công cụ quét mạng hay bị phần mềm diệt virus cảnh báo nhầm.

## 5. Lộ trình

| Bản | Nội dung | Trạng thái |
|---|---|---|
| 0.1 | Quét dải, cổng, kho thiết bị, so sánh, báo cáo HTML / CSV / JSON, công cụ (ping, quét cổng, subnet, Wake-on-LAN), dòng lệnh | **đang làm** |
| 0.2 | Lịch quét tự động trong app + cảnh báo thiết bị lạ (khay hệ thống, Telegram như tVideoAuto); nhập / xuất kho thiết bị CSV | |
| 0.3 | Nhận diện sâu hơn: mDNS / SSDP (UPnP) / SNMP v2c đọc tên & model (chỉ khi người dùng nhập community), lọc trùng thiết bị đổi IP | |
| 0.4 | Sơ đồ mạng đơn giản (theo gateway / subnet), xuất ảnh | |
| 0.5 | Kiểm tra cấu hình an toàn cơ bản: giao thức cũ (Telnet, FTP, SMBv1), trang quản trị mặc định, chứng chỉ hết hạn – **chỉ đọc, không khai thác** | |
| 1.0 | Ổn định, ký số, Pro (tKit): báo cáo theo mẫu công ty, nhiều mạng / chi nhánh | |
| sau 1.0 | Agent / máy chủ thu thập nhiều chi nhánh, bản web `tnetkit.tinsoftware.net`, trợ lý AI giải thích kết quả | ý tưởng |
