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
| 0.1 | Quét dải, cổng, kho thiết bị, so sánh, báo cáo HTML / CSV / JSON, công cụ (ping, quét cổng, subnet, Wake-on-LAN), dòng lệnh | **đã làm** |
| 0.2 | Lịch quét trong app + khay hệ thống; cảnh báo thiết bị lạ / MAC router đổi (nghi giả mạo ARP) / đổi cổng / biến mất qua Telegram · email (SMTP) · webhook; nhập / xuất kho thiết bị CSV | **đã làm** (chưa phát hành) |
| 0.3 | Công cụ: traceroute / MTR, tra DNS, SSL/TLS, tiêu đề HTTP, WHOIS (RDAP) · IP công cộng, nhận diện mDNS / SSDP (UPnP) / SNMP v2c (chỉ khi người dùng nhập community) | **đã làm** (chưa phát hành) |
| 0.4 | Giám sát định kỳ ping / cổng TCP / web (uptime, độ trễ, cảnh báo mất kết nối); sơ đồ mạng HTML / SVG (gateway › thiết bị theo loại) | **đã làm** (chưa phát hành) |
| 0.5 | Kiểm tra an toàn **chỉ đọc**: giao thức cũ, cổng quản trị lộ, CSDL mở, SMB1 / VNC / Redis / Docker / Elasticsearch / Memcached không xác thực, chứng chỉ, phần mềm nghi cũ; điểm & hạng A–F, báo cáo | **đã làm** (chưa phát hành) |
| 0.6 | Trợ lý AI: máy chủ MCP (22 công cụ, quét theo phạm vi & ghi nhật ký) + sao chép tóm tắt cho AI; bản dòng lệnh `--agent` (chạy nền), `--serve` (bảng điều khiển web chỉ xem, mã truy cập khi mở ra mạng) | **đã làm** (chưa phát hành) |
| 0.7 | Thẻ **Sơ đồ mạng**: tự dựng từ lần quét, kéo thả, nối dây LAN / Wi-Fi / WAN / VPN, thêm thiết bị tay, hoàn tác, xuất PNG / SVG / HTML / JSON; JSON dùng chung với bản web (`web/`) | **đã làm** (chưa phát hành) |
| 1.0 | Ổn định, ký số, Pro (tKit): báo cáo theo mẫu công ty, nhiều mạng / chi nhánh | |
| sau 1.0 | Máy chủ thu thập nhiều chi nhánh, bản web `tnetkit.tinsoftware.net`; bắt gói / chặn chủ động (cần Npcap / quyền quản trị – cân nhắc giấy phép) | ý tưởng |
