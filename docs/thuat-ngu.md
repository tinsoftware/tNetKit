# tNetKit – Bảng thuật ngữ Việt ↔ Anh (Glossary)

Chuẩn dịch cho `lang/*.po`. Ưu tiên lời dễ hiểu cho người quản trị mạng văn phòng; thuật ngữ chuyên sâu (ARP, OUI, TTL) chỉ để
trong tài liệu / chú thích.

**Quy ước chung**
- Dấu thanh thống nhất với tVideoAuto: *Tùy, Xóa, Hủy, mã hóa, khóa*.
- Viết **file**, **link** (không "tệp", "liên kết"); giữ nguyên **IP, MAC, DNS, NetBIOS, SSH, RDP, SMB, Wake-on-LAN, subnet, gateway**.
- Đường dẫn cài đặt: *Cài đặt › Chung · Quét · Phạm vi & nhật ký · … · Bản quyền & cập nhật* (EN: *Settings › General · Scan · Scope & audit · … · License & updates*).

| Tiếng Việt (nguồn) | English | Ghi chú |
|---|---|---|
| Quét mạng | Scan | thẻ; nút chính QUÉT / SCAN |
| Dải quét | Range | 192.168.1.0/24, 192.168.1.10-50 |
| Cổng / Cổng mở | Ports / Open ports | |
| Cổng nhanh · Cổng phổ biến · Tất cả | Quick ports · Common ports · All | |
| Thiết bị đang bật | Devices online | |
| Đang bật · Offline · Chưa rõ | Online · Offline · Unknown | trạng thái thiết bị trong bảng kết quả; Offline = đã biết (kho thiết bị) nhưng lần này không trả lời; Chưa rõ = quét chưa xong / đã dừng |
| Quét cập nhật · Quét mới | Update scan · Fresh scan | chế độ quét: giữ thiết bị đã biết (Offline) · xoá kết quả cũ |
| Lần đầu thấy · Lần cuối thấy | First seen · Last seen | |
| Kho thiết bị | Inventory | thẻ; "device inventory" trong tài liệu |
| Đã duyệt · Chưa duyệt | Approved · Not approved | |
| Tên máy | Host name | DNS / NetBIOS |
| Nhà sản xuất | Vendor | tra theo OUI |
| MAC ngẫu nhiên | Random MAC | địa chỉ riêng tư Wi-Fi |
| Loại thiết bị | Device type | ước đoán |
| Độ trễ | Latency | |
| Công cụ | Tools | |
| Máy tính subnet | Subnet calculator | |
| Card mạng | Network adapters (tiêu đề) / Adapters (trang) | |
| Lịch sử · So sánh | History · Compare | |
| Thiết bị mới · Không còn thấy · Đổi địa chỉ IP · Đổi cổng mở | New device · Not seen · IP changed · Ports changed | |
| Phạm vi được phép quét | Authorised scan scope | |
| Nhật ký kiểm toán | Audit log | |
| Báo cáo | Report | |
| Cổng mặc định (gateway) | Default gateway | |
| máy này | this computer | |
| Giám sát | Monitoring | thẻ & mục theo dõi ping / cổng / web |
| Hoạt động / Mất kết nối | Up / Down | trạng thái mục giám sát |
| Cảnh báo | Alert | Telegram, email, webhook |
| Lịch quét | Scheduled scan | |
| Thiết bị lạ | Unknown device | |
| Giả mạo ARP | ARP spoofing | |
| Kiểm tra bảo mật | Security check | chỉ đọc |
| Phát hiện | Finding | |
| Đã xác nhận / Nghi ngờ | Confirmed / Suspected | |
| Thăm dò xác nhận | Confirmation probes | |
| Sơ đồ mạng | Network map | |
| Nối dây (sơ đồ) | Connect | không dùng "Link" |
| Dây mạng (LAN) / dây | Cable (LAN) / connection | |
| Tự sắp xếp | Auto layout | |
| Vừa khung | Fit to window | |
| Cập nhật từ lần quét | Update from last scan | |
| Dò đường đi | Traceroute | |
| Chặng | Hop | |
| Tra DNS | DNS lookup | |
| Nhận diện thiết bị | Device identification | mDNS, SSDP/UPnP, SNMP |
| Trợ lý AI | AI assistant | |
| Bảng điều khiển web | Web dashboard | |
| Mã truy cập | Access token | |
| Khay hệ thống | System tray | |
| Đường truyền (chất lượng đường truyền) | Connection quality | trang Giám sát › Đường truyền; đo 3 chặng; không dùng "speed test" |
| Mạng nội bộ · Đường truy nhập nhà mạng · Internet | Local network · ISP access link · Internet | 3 chặng đo |
| Độ trễ · Jitter · Mất gói | Latency · Jitter · Packet loss | jitter theo RFC 3550, giữ chữ "jitter" |
| Gián đoạn · Trễ tăng vọt | Outage · Latency spike | sự cố trong dòng thời gian |
| Khoanh vùng | Fault location | lỗi nằm ở chặng nào |
| Switch & cổng | Switches & ports | trang Kho thiết bị |
| Bảng MAC (theo cổng) | MAC table (FDB) | forwarding database – BRIDGE-MIB |
| Hàng xóm LLDP | LLDP neighbor | |
| Cổng truy nhập · Cổng nối lên | Access port · Uplink port | uplink / trunk |
| Community SNMP chỉ đọc | Read-only SNMP community | tNetKit không đoán community |
| Địa chỉ IP (quản lý địa chỉ) | IP addresses (IPAM) | trang Kho thiết bị |
| Vùng cấp phát DHCP | DHCP scope / pool | |
| Giữ chỗ | Reserved / reservation (tNetKit) | ghi chú của tNetKit – khác "đặt trước" DHCP reservation trên router |
| Đặt trước (DHCP) | DHCP reservation | cấu hình trên router / máy chủ DHCP |
| Xung đột IP | IP conflict | cùng IP, MAC khác |
| IP trống | Free IP | |
| Cùng kênh · Chồng lấn một phần | Co-channel · Adjacent-channel overlap | Wi-Fi |
| Điểm phát (Wi-Fi) | Access point (AP) | |
| Độ rộng kênh · Băng tần | Channel width · Band | 20/40/80/160 MHz · 2.4/5/6 GHz |
| Tín hiệu (dBm) | Signal (RSSI, dBm) | |
| Khảo sát thụ động · Khảo sát theo phòng | Passive survey · Room-by-room survey | chỉ nghe, không kết nối |
| Mạng ẩn tên | Hidden SSID | |
| Nhãn thiết bị · Nhãn cáp | Device label · Cable label | |
| Mã tài sản | Asset tag | |
| Mã cáp (TIA-606) | Cable ID (TIA-606) | vị trí – tủ – patch panel – cổng |
| Đầu A · Đầu B | End A · End B | patch panel · ổ mạng / thiết bị |
| Hồ sơ mạng bàn giao | Network handover pack | tài liệu hiện trạng (as-built), không chứa mật khẩu |
| Wi-Fi đã lưu (hồ sơ Wi-Fi) | Saved Wi-Fi (Wi-Fi profiles) | mạng máy này từng kết nối – trang Máy này › Wi-Fi › Đã lưu (Xung quanh = Nearby) |
| Quyền quản trị · Chạy quyền quản trị | Administrator · Run as administrator | nút trên thanh đầu; app không bao giờ tự nâng quyền |
| Cấu hình IP | IP configuration | Máy này › Card mạng › Cấu hình IP (hồ sơ IP) |
| Hoạt động mạng | Network activity | Máy này › Hoạt động mạng (như *Network* của Resource Monitor) |
| Băng thông theo ứng dụng | Bandwidth per app | trang Ứng dụng – Gửi / Nhận (Send / Receive) đơn vị Kbps / Mbps như Task Manager |
| Kết nối (luồng mạng) | Connections | Hoạt động mạng › Kết nối – chương trình nào đang nối đi đâu |
| Cổng đang nghe | Listening ports | Hoạt động mạng › Cổng đang nghe; phạm vi: Mọi card mạng (All network adapters) · Chỉ máy này (This computer only) |
| Mức dùng dữ liệu | Data usage | như Cài đặt › Mạng › Mức sử dụng dữ liệu của Windows; lượng ghi MB / GB, tốc độ ghi Kbps / Mbps |
| Chặn ra mạng | Block network access | quy tắc tường lửa Windows theo chương trình |
| Nguồn & đánh thức | Power & wake | Máy này › trang Nguồn & đánh thức |
| Ngủ · Ngủ đông · Tắt máy | Sleep · Hibernate · Shut down | S3 / Modern Standby · S4 · S5 |
| Hẹn giờ đánh thức | Wake timer | Allow wake timers (Power Options) |
| Nguồn đánh thức | Wake source | powercfg /lastwake, nhật ký Power-Troubleshooter |
| Switch không quản lý | Unmanaged switch | nút suy ra trên sơ đồ từ cổng uplink không có LLDP |
| Thẻ Wi-Fi khách | Guest Wi-Fi card | mã QR `WIFI:` |
| Hạn dùng | Expiry | chứng chỉ TLS, tên miền, bảo hành / giấy phép |
| Sắp hết hạn · Gấp · Đã hết hạn | Expiring · Urgent · Expired | |
| Máy in & UPS · Vật tư (mực, trống) | Printers & UPS · Supplies (toner, drum) | Printer MIB, UPS-MIB |
| Chạy pin · Phút còn lại | On battery · Minutes remaining | UPS |
| Máy chủ DHCP lạ | Rogue DHCP server | |
| Điểm phát lạ · Mạng giả | Unknown AP · Evil twin | cùng tên mạng, BSSID chưa duyệt |
| Duyệt | Approve | đánh dấu là của mình |
| Lưu lượng | Traffic | trang Giám sát; nút trên Switch & cổng |
| Máy nhận lưu lượng · Thiết bị gửi | Flow collector · Exporter | NetFlow / IPFIX / sFlow |
| Cặp trao đổi | Conversation | nguồn ↔ đích |
| Đo tốc độ LAN · Máy chủ đo | LAN speed test · Test server | đo băng thông thực (throughput) giữa 2 máy tNetKit; khác Lưu lượng (quan sát ai dùng mạng) |
| Tải lên · Tải xuống | Upload · Download | chiều đo |
| Sao lưu cấu hình (thiết bị) | Config backup | thiết bị tự gửi, không lưu mật khẩu thiết bị |
| Máy nhận (sao lưu cấu hình) | Receiver | TFTP / HTTP PUT |
| Phiên bản (cấu hình) · Thay đổi | Version · Changes (diff) | |
| Che mật khẩu / khoá | Mask passwords / keys | |
| Uptime | Uptime | trang Giám sát › Uptime (ping / TCP / HTTP); thay "Giám sát kết nối" – thuật ngữ chuẩn ngành |
| Kiểm tra web (HTTP) | Website check (HTTP) | công cụ: mã trả lời, chuyển hướng, tiêu đề bảo mật |
| Bảo mật · Kiểm tra bảo mật | Security · Security check | thẻ & trang; không dùng "An toàn" |
| DHCP & AP lạ | Rogue DHCP & AP | trang Bảo mật; AP = điểm phát Wi-Fi (access point) |
| Chẩn đoán · Mạng nội bộ · Tính & tra | Diagnostics · Local network · Calculators & lookup | 3 nhóm trong cột trái thẻ Công cụ |
| Trợ lý AI (MCP) | AI assistant (MCP) | trang Cài đặt – tên chung các app tKit |
| Tốc độ Internet · Gói cước · Ngưỡng đạt | Internet speed · Plan · Threshold | trang Giám sát; ngưỡng mặc định 80% gói (FCC MBA) |
| Tải xuống · Tải lên | Download · Upload | |
| Trễ khi rảnh · Trễ khi có tải | Idle latency · Latency under load | bufferbloat; RPM = Responsiveness (IETF) |
| Khung cao điểm 19–23h | Peak hours 19–23h | |
| Lỗ hổng đã công bố | Published vulnerabilities | trang Bảo mật; CVE (NVD), CISA KEV |
| Đối chiếu · Tra NVD | Match · Check NVD | không dùng "scan" – không quét lỗ hổng |
| Đang bị khai thác (KEV) | Exploited (KEV) | CISA Known Exploited Vulnerabilities |
| Nghiêm trọng · Cao · Trung bình · Thấp | Critical · High · Medium · Low | mức CVSS (thang FIRST) |
