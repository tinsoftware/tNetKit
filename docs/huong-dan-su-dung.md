# Hướng dẫn sử dụng tNetKit

*English: [user-guide.md](user-guide.md)*

**tNetKit** quét mạng nội bộ để biết **có những thiết bị nào đang bật**: địa chỉ IP, tên máy, địa chỉ MAC, nhà sản xuất, loại
thiết bị (router, máy tính, máy in, camera, NAS…) và **cổng dịch vụ đang mở**. Mỗi lần quét được lưu lại để **so sánh với lần
trước**: thiết bị mới xuất hiện, thiết bị biến mất, đổi IP, đổi cổng. Kết quả xuất ra **báo cáo HTML tiếng Việt** để in hoặc gửi
quản lý.

Không cần cài thêm trình điều khiển (Npcap, WinPcap), không cần quyền quản trị.

Trang sản phẩm: https://tinsoftware.net/app/tnetkit · Hỗ trợ: tinsoftware89@gmail.com

> ⚠️ **Phạm vi được phép:** chỉ quét mạng **bạn quản lý** hoặc **được chủ hệ thống cho phép bằng văn bản**. Quét hệ thống của
> người khác khi chưa được phép có thể vi phạm pháp luật. Mặc định tNetKit chỉ quét dải mạng nội bộ và ghi mọi lần quét vào
> nhật ký (mục 9).

## Mục lục

1. [Cài đặt & mở lần đầu](#1-cài-đặt--mở-lần-đầu)
2. [Màn hình chính](#2-màn-hình-chính)
3. [Quét mạng](#3-quét-mạng)
4. [Đọc kết quả quét](#4-đọc-kết-quả-quét)
5. [Kho thiết bị](#5-kho-thiết-bị)
6. [Công cụ](#6-công-cụ)
7. [Lịch sử & so sánh](#7-lịch-sử--so-sánh)
8. [Cài đặt](#8-cài-đặt)
9. [Phạm vi quét & nhật ký](#9-phạm-vi-quét--nhật-ký)
10. [Báo cáo](#10-báo-cáo)
11. [Bản dòng lệnh](#11-bản-dòng-lệnh)
12. [Xử lý sự cố](#12-xử-lý-sự-cố)
13. [Câu hỏi thường gặp](#13-câu-hỏi-thường-gặp)
14. [Giám sát & cảnh báo](#14-giám-sát--cảnh-báo)
15. [Kiểm tra bảo mật](#15-kiểm-tra-an-toàn)
16. [Trợ lý AI, MCP & máy chủ](#16-trợ-lý-ai-mcp--máy-chủ)
17. [Sơ đồ mạng](#17-sơ-đồ-mạng)
18. [Máy này](#18-máy-này)
19. [Nhật ký thiết bị (syslog / SNMP trap)](#19-nhật-ký-thiết-bị-syslog--snmp-trap)
20. [Máy trạm (agent kiểm kê)](#20-máy-trạm-agent-kiểm-kê)
21. [Bản quyền Pro](#21-bản-quyền-pro)
22. [Đường truyền](#22-đường-truyền)
23. [Switch & cổng](#23-switch--cổng)
24. [Địa chỉ IP](#24-địa-chỉ-ip)
25. [Wi-Fi](#25-wi-fi)
26. [In nhãn & hồ sơ bàn giao](#26-in-nhãn--hồ-sơ-bàn-giao)
27. [Wi-Fi đã lưu](#27-wi-fi-đã-lưu)
28. [Hạn dùng](#28-hạn-dùng)
29. [Máy in & UPS](#29-máy-in--ups)
30. [DHCP & AP lạ](#30-dhcp--điểm-phát-lạ)
31. [Lưu lượng](#31-lưu-lượng)
32. [Đo tốc độ LAN](#32-đo-tốc-độ-lan)
33. [Sao lưu cấu hình thiết bị](#33-sao-lưu-cấu-hình-thiết-bị)
34. [Kiểm tra email tên miền](#34-kiểm-tra-email-tên-miền)
35. [Lệch giờ & NTP](#35-lệch-giờ--ntp)

## 1. Cài đặt & mở lần đầu

- **Windows 10/11:** giải nén file zip rồi chạy `tNetKit.exe`. Không cần cài đặt, không cần quyền quản trị.
- **Linux:** giải nén rồi chạy `tNetKit`. Để dùng ping ICMP (đo độ trễ, đọc TTL), hệ thống cần cho phép ping không cần root
  (`net.ipv4.ping_group_range`); nếu không, tNetKit tự chuyển sang dò bằng cổng TCP.
- Windows Defender / phần mềm diệt virus có thể hỏi khi quét lần đầu vì app gửi nhiều gói tin trong mạng – chọn **Cho phép**.

Lần đầu mở, ô **Dải quét** đã điền sẵn dải mạng của máy bạn (VD `192.168.1.0/24`). Bấm **QUÉT** là chạy.

## 2. Màn hình chính

- **Thanh đầu** (góc phải): **nút phiên bản** · Quyền quản trị · Ngôn ngữ · Cỡ chữ · Hướng dẫn (F1) · Giới thiệu · Cài đặt.
  **Bấm logo / tên tNetKit** (góc trái) = mở Giới thiệu.
- **Nút phiên bản** (luôn có, đầu dãy nút bên phải): **xanh** = đang dùng bản mới nhất · **cam** = có bản mới (*Có bản 0.1.14*), đang
  tải, hoặc đã tải xong chờ khởi động lại · **đỏ** = bản đang dùng **đã cũ** (bản mới hơn đã ra từ 30 ngày, hoặc cách từ 2 bản) · tối =
  chưa kiểm tra. Bấm: xanh mở Giới thiệu, cam / đỏ mở bảng cập nhật (*Có gì mới* + **CẬP NHẬT NGAY**), tối kiểm tra ngay. Cửa sổ hẹp
  thì nút chỉ còn biểu tượng + số phiên bản.
- **Thanh quét:** ô **Dải quét**, ô **Cổng**, nút **QUÉT** (bấm lần nữa để dừng), **Xuất báo cáo**, nút **Card mạng** (mở thẻ **Máy này**, mục 18).
- **Hàng thẻ:** Quét mạng · Kho thiết bị · Sơ đồ mạng · Giám sát · Bảo mật · Máy này · Công cụ · Lịch sử · Cài đặt.
- **Thanh trạng thái** (dưới cùng): trạng thái, thanh tiến độ khi đang quét.

Phím tắt: **F5** quét · **Esc** dừng · **Ctrl+F** lọc · **F2** đặt tên thiết bị · **F1** hướng dẫn mục đang xem · **Ctrl+,** cài đặt.

## 3. Quét mạng

1. Chọn hoặc gõ **Dải quét**. Các cách viết:
   - `192.168.1.0/24` – cả mạng (254 địa chỉ).
   - `192.168.1.10-50` hoặc `192.168.1.10-192.168.1.50` – một khoảng.
   - `10.0.0.5` hoặc `nas01.congty.local` – một máy.
   - Nhiều dải cách nhau dấu phẩy: `192.168.1.0/24, 192.168.2.0/24` – quét cùng lúc trong một lần.
   - `@local` – mọi mạng của máy này, tự theo mạng đang dùng (hợp cho lịch quét: đổi Wi-Fi / DHCP vẫn quét đúng);
     `@local24` – mạng /24 của từng card.

   **Quét nhiều mạng cùng lúc:** nút **Mạng của máy này** (biểu tượng máy tính, cạnh ô Dải quét) liệt kê mạng của các card
   đang dùng: *Tất cả mạng của máy này* (điền mọi mạng, cách dấu phẩy) · *Thêm cả card ảo / VPN* · *@local* · từng card riêng.
   Card ảo / VPN không có gateway (VMware, VirtualBox, Hyper-V, Docker, WSL, WireGuard, TAP…) mặc định **không** quét: đó là
   mạng ảo nằm trong máy, thường không có thiết bị thật. Nút **/24** đổi từng dải về mạng /24 chứa nó (`10.0.19.7` →
   `10.0.19.0/24`); ô trống thì lấy /24 của từng card. Quét từ 2 dải trở lên thì bảng kết quả **nhóm theo từng mạng** (dòng
   tiêu đề `10.0.19.0/24 · 12 thiết bị đang bật`) và hiện thêm cột **Mạng**; gõ tên mạng vào ô lọc để chỉ xem một mạng.

   > 💡 **Thuật ngữ:** "lớp C" (class C) là cách chia mạng theo lớp A / B / C đã bỏ từ 1993 (CIDR). Nay gọi đúng là **mạng /24**
   > (mặt nạ `255.255.255.0`, 254 địa chỉ dùng được). Mạng có mặt nạ lớn hơn (VD /16 = 65.534 địa chỉ) tNetKit thu về /24 quanh
   > máy này cho nhanh; muốn quét cả mạng thì gõ đúng dải, VD `10.0.0.0/16`.
2. Chọn **Chế độ** (xem *Trạng thái thiết bị* bên dưới):
   - **Quét cập nhật** (mặc định) – giữ các thiết bị đã biết trong dải (lấy từ Kho thiết bị, theo IP gần nhất). Máy trả lời
     hiện bình thường; máy không trả lời vẫn ở trong bảng, **hiện mờ** với trạng thái **Offline** và **Lần cuối thấy**.
   - **Quét mới** – xoá kết quả cũ, bảng chỉ có thiết bị trả lời lần này (như lần đầu quét mạng lạ).

   Đổi chế độ sau khi quét thì bảng đổi ngay, không cần quét lại. Cả hai chế độ đều lưu lịch sử và cập nhật Kho thiết bị như
   nhau – lịch sử quét chỉ ghi thiết bị trả lời.
3. Chọn **Cổng**: *Không quét cổng* (nhanh nhất) · *Cổng nhanh (16)* · *Cổng phổ biến (64)* · *Tất cả 1–65535* (rất lâu).
4. Bấm **QUÉT** (F5). Thiết bị hiện dần trong bảng khi được tìm thấy. Bấm **DỪNG** (Esc) để dừng giữa chừng.

Mỗi lần quét tối đa 65.536 địa chỉ. Mạng /24 thường quét xong trong 5–15 giây.

**Trạng thái thiết bị** (cột *Độ trễ*, dòng đếm trên bảng – VD `85 thiết bị đang bật · 46 offline`):

| Trạng thái | Nghĩa |
|---|---|
| **Đang bật** (online) | Trả lời trong lần quét này (ICMP, TCP hoặc ARP) – cột Độ trễ ghi thời gian trả lời |
| **Offline** | Đã có trong Kho thiết bị, IP gần nhất thuộc dải vừa quét, nhưng lần này **không trả lời**: máy tắt, rút mạng, đổi mạng, hoặc tường lửa chặn mọi cách thăm dò. Dòng hiện mờ, biểu tượng xám, cột **Lần cuối thấy** cho biết lần cuối còn trả lời |
| **Chưa rõ** | Đang quét hoặc đã **dừng giữa chừng** – chưa chắc địa chỉ đó đã được thăm dò, nên chưa kết luận Offline |

Thiết bị offline nhận ra theo **MAC** (máy cùng mạng LAN) hoặc theo IP (máy sau router): máy đã trả lời ở IP khác (DHCP cấp
lại) thì không tính offline. Địa chỉ chưa từng có thiết bị không hiện. Với thiết bị offline vẫn dùng được chuột phải ›
*Bật máy từ xa (Wake-on-LAN)*, *Quét lại thiết bị này*, đặt tên & ghi chú. Muốn được **báo** khi một thiết bị quan trọng rớt
mạng thì dùng thẻ **Giám sát** (mục 14) – bảng kết quả chỉ cho thấy trạng thái lúc quét.

**Cách tNetKit tìm thiết bị:** ping ICMP → thử kết nối một số cổng TCP thông dụng (máy chặn ping vẫn tìm được) → đọc bảng ARP để
lấy địa chỉ MAC (chỉ máy cùng mạng LAN) → hỏi tên NetBIOS (máy Windows, NAS) và tên DNS → tra nhà sản xuất theo MAC.

Nhấp phải vào một thiết bị để: mở trang quản trị web, Remote Desktop, SSH, mở thư mục chia sẻ, quét cổng, ping liên tục, bật máy
từ xa (Wake-on-LAN), đặt tên & ghi chú, sao chép IP / MAC / cả dòng.

**Tổng quan mạng (sau khi quét):** quét xong, khung **Tổng quan mạng** hiện bên phải bảng (bấm nút **Tổng quan mạng** trên
thanh để ẩn / hiện). Khung gom mọi điều tNetKit biết về mạng đang dùng: subnet & số thiết bị, card mạng đang ra mạng (tốc độ,
song công, Wi-Fi), router / gateway (model qua UPnP, kết nối WAN, cổng quản trị), máy chủ DHCP, DNS (của router, công cộng hay
nội bộ), NAT (NAT kép, CGNAT của nhà mạng), cổng mở ra Internet qua UPnP, tường lửa & hồ sơ mạng, VPN, IPv6 và dịch vụ cũ / rủi ro
trong mạng. Phần **Phát hiện** xếp theo mức (Rủi ro · Cảnh báo · Thông tin); chọn một dòng để xem cách xử lý. Nút **Kiểm tra
Internet** hỏi IP công cộng (api.ipify.org) để biết có NAT kép / CGNAT – chỉ chạy khi bạn bấm. **Sao chép** để dán cho đồng nghiệp
hoặc trợ lý AI.

## 4. Đọc kết quả quét

| Cột | Ý nghĩa |
|---|---|
| Địa chỉ IP | **Màu xanh** = thiết bị lần đầu thấy (chưa có trong Kho thiết bị) |
| Tên | Tên bạn tự đặt (chữ xanh lá) · *máy này* · *Cổng mặc định (gateway)* |
| Tên máy | Tên DNS hoặc NetBIOS do thiết bị tự khai báo |
| Nhóm NetBIOS | Nhóm làm việc (workgroup) hoặc tên miền NetBIOS của máy Windows / NAS |
| MAC | Chỉ có với máy cùng mạng LAN. Máy ở mạng khác (sau router) không lấy được MAC |
| Nhà sản xuất | Tra theo 6 ký tự đầu của MAC. **MAC ngẫu nhiên** = điện thoại / máy tính bật chế độ riêng tư Wi-Fi |
| Loại thiết bị | Đoán theo cổng mở, nhà sản xuất và TTL – có thể sai, bạn sửa được trong Kho thiết bị |
| Cổng mở | **Cam** = có cổng quản trị từ xa (RDP, SSH, SMB, VNC…) · **Đỏ** = giao thức cũ không mã hóa (Telnet, FTP…) |
| Người dùng | Tên người dùng máy tự khai báo qua NetBIOS (chỉ máy Windows cũ / cấu hình riêng – máy mới thường để trống) |
| Ghi chú | Ghi chú bạn đặt trong Kho thiết bị (chữ xanh lá) |
| Độ trễ | Thời gian trả lời · **Offline** / **Chưa rõ** với thiết bị đã biết mà lần này không trả lời (mục 3) |
| Mạng | Chỉ hiện khi quét nhiều dải (mục 3) |
| Lần cuối thấy | Giờ quét với thiết bị đang bật; ngày giờ lần cuối còn trả lời với thiết bị offline |

> 💡 Cổng **đỏ** nên được tắt hoặc thay bằng giao thức mã hóa (Telnet → SSH, FTP → SFTP). Cổng **cam** chỉ nên mở cho mạng
> quản trị, không mở ra Internet.

- **Sắp xếp:** bấm tiêu đề cột (bấm lần nữa để đảo chiều). Quét nhiều dải thì sắp xếp trong từng nhóm mạng.
- **Mở rộng:** nút **Mở rộng tất cả** / **Thu gọn tất cả** trên thanh (Ctrl + + / Ctrl + −), hoặc chọn thiết bị rồi bấm → / ←.
  Dưới mỗi thiết bị hiện **dịch vụ** trên cổng mở (kèm dòng chào nếu bật *Đọc dòng chào dịch vụ*) và **thư mục chia sẻ SMB**.
  Nhấp đúp (hoặc Enter) vào dòng con để mở: trang web, Remote Desktop, SSH, FTP, thư mục chia sẻ; chuột phải thư mục chia sẻ ›
  *Mở thư mục chia sẻ bằng tFolderAudit* để xem dung lượng / phân quyền.
- **Thư mục chia sẻ SMB** chỉ đọc danh sách (như lệnh `net view`) bằng quyền của người đang đăng nhập, khi cổng 445 mở; bỏ chia
  sẻ ẩn có dấu `$`. Bật / tắt cùng tuỳ chọn *Hỏi tên NetBIOS & thư mục chia sẻ SMB* (Cài đặt › Quét). Linux / macOS cần `smbclient`.
- **Chi tiết:** nút **Chi tiết** mở khung bên phải (dùng chung chỗ với Tổng quan mạng): trạng thái, hệ điều hành ước đoán, vai trò
  (gateway, máy chủ DNS), NetBIOS, dữ liệu trong Kho thiết bị (tên, nhóm, ghi chú, lần đầu / cuối thấy), dịch vụ & thư mục chia
  sẻ (nhấp đúp để mở). Nút sao chép lấy toàn bộ chi tiết.
- **Sao chép** (chuột phải): IP · MAC · tên · cả dòng · **cả bảng** (dán thẳng vào Excel / Google Sheets).
- **Quét lại thiết bị này** (chuột phải): quét lại riêng địa chỉ đó ở nền, chỉ cập nhật dòng đó – không mất kết quả đang có.
- **Yêu thích:** chuột phải › *Thêm vào Yêu thích*. Trang **Yêu thích** (cạnh *Kết quả quét*) liệt kê các thiết bị này cùng tình
  trạng ở lần quét gần nhất, IP gần nhất, nhóm, ghi chú; **Kiểm tra lại** quét lại riêng các thiết bị Yêu thích. Đánh dấu Yêu
  thích lưu trong Kho thiết bị (không phải danh sách riêng). Cần cảnh báo khi thiết bị rớt mạng thì dùng thẻ **Giám sát** (mục 14).

## 5. Kho thiết bị

Thẻ có 5 trang (cột trái): **Thiết bị mạng** (mọi thiết bị tìm thấy khi quét – mô tả dưới đây) · **Máy trạm (agent)** – kiểm kê
máy Windows / Linux do agent gửi về (mục 20) · **Switch & cổng** (mục 23) · **Địa chỉ IP** (mục 24) · **Sao lưu cấu hình** (mục 33).

Kho thiết bị ghi nhớ **mọi thiết bị đã từng thấy** (nhận theo MAC; máy khác mạng nhận theo IP): lần đầu thấy, lần cuối thấy, IP
gần nhất, cùng **tên, nhóm, ghi chú** bạn đặt.

- **Đặt tên & ghi chú** (F2 hoặc nhấp đúp): đặt tên dễ hiểu (VD *Máy in phòng kế toán*), xếp nhóm (Hạ tầng, Camera, Văn phòng…),
  ghi chú, đánh dấu **Đã duyệt**.
- Cột **Trạng thái**: *Đang bật* (có trong lần quét gần nhất) · *Chưa duyệt* (thiết bị lạ chưa được bạn xác nhận).
- **Xuất CSV** để mở bằng Excel; **Nhập CSV** để nạp tên / nhóm / ghi chú soạn sẵn (cùng cột với tệp xuất – chỉ cập nhật
  dòng có thay đổi, thêm thiết bị chưa có).

> 💡 Mẹo kiểm kê: sau lần quét đầu, duyệt hết thiết bị quen. Từ đó mỗi thiết bị **Chưa duyệt** mới xuất hiện là thứ cần kiểm tra.

## 6. Công cụ

Cột trái chia 3 nhóm: **Chẩn đoán** (Ping · Traceroute / MTR · Tra DNS · Email tên miền · Kiểm tra web (HTTP) · SSL/TLS · WHOIS) ·
**Mạng nội bộ** (Quét cổng · Nhận diện thiết bị · Wake-on-LAN · Đo tốc độ LAN · Lệch giờ & NTP) · **Tính & tra** (Máy tính subnet · Tra MAC · Tra cứu).

- **Ping** – ping liên tục một máy, thống kê mất gói và độ trễ. Máy chặn ping: tự thử bằng cổng TCP.
- **Quét cổng** – quét một máy với danh sách cổng tùy chọn: `common`, `quick`, `all`, hoặc `22,80,443,8000-8100`. Bật **Đọc
  banner** để xem phiên bản dịch vụ (SSH, máy chủ web…).
- **Máy tính subnet** – nhập `192.168.1.10/24` hoặc `10.0.0.1 255.255.0.0`: địa chỉ mạng, broadcast, dải máy, số máy.
- **Wake-on-LAN** – bật máy tính từ xa bằng MAC. Máy cần cắm dây mạng và bật Wake-on-LAN trong BIOS.
- **Tra MAC** – nhà sản xuất theo bảng OUI của IEEE nhúng sẵn (không cần Internet, không gửi đi đâu). Nhận mọi dạng viết
  (`AA:BB:CC:DD:EE:FF`, `aa-bb-…`, `aabb.ccdd.eeff`, tiền tố `AA:BB:CC`); **Dán & tra** cả bảng `arp -a`, `ip neigh` hoặc bảng MAC
  của switch. Cho biết MAC ngẫu nhiên (điện thoại / laptop bật *địa chỉ Wi-Fi riêng tư*), máy ảo (VMware, Hyper-V, VirtualBox,
  KVM, Docker), MAC ảo VRRP / HSRP, multicast / broadcast, và MAC đó **đang bật** trong lần quét hay **có trong Kho thiết bị**.
  Gõ tên hãng (VD `hikvision`) để liệt kê mọi thiết bị của hãng đó. Từ thẻ Quét mạng: nhấp phải › **Tra MAC & nhà sản xuất**.
- **Card mạng** – đã chuyển sang thẻ **Máy này** (mục 18), kèm chẩn đoán, đặt IP / DNS, driver.
- **Traceroute / MTR** – đường đi tới một máy qua từng router (chặng), MTR đo mất gói & độ trễ từng chặng qua nhiều vòng.
- **Tra DNS** – bản ghi A, AAAA, MX, TXT, NS, CNAME, SOA, SRV, CAA (gõ IP để tra tên ngược); chọn máy chủ DNS riêng nếu cần.
- **Email tên miền** – MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI theo RFC, điểm & bản ghi gợi ý (mục 34).
- **Lệch giờ & NTP** – máy này và thiết bị lệch giờ bao nhiêu (NTP), cảnh báo khi vượt ngưỡng (mục 35).
- **SSL/TLS** – chứng chỉ (ai cấp, hết hạn ngày nào, tên miền khớp chưa), phiên bản TLS. Từ thẻ Quét mạng: nhấp phải › Kiểm tra SSL/TLS.
- **Kiểm tra web (HTTP)** – mã trả lời, chuỗi chuyển hướng, tiêu đề bảo mật còn thiếu (HSTS, CSP, X-Frame-Options…).
- **WHOIS · IP công cộng** – tra chủ sở hữu IP / tên miền / số AS (RDAP) và xem IP công cộng của mạng bạn. Cần Internet.
- **Nhận diện thiết bị** – nghe mDNS & SSDP/UPnP để biết tên, hãng, model (TV, máy in, NAS…); đọc SNMP v2c (tên, mô tả, thời
  gian chạy) khi bạn nhập community của thiết bị mình quản lý (lưu sẵn ở Cài đặt › Quét).
- **Tra cứu** – sổ tay hiện trường, dùng được khi không có Internet: **cáp đồng** (Cat5e–Cat8, T568A / T568B, thi công, đo sơ đồ
  dây), **cáp quang** (OM1–OM5 / OS2, LC / SC / MPO, UPC / APC, ngân sách suy hao), **dải IP đặc biệt** (RFC 1918, CGNAT, APIPA,
  bảng mạng con, IPv6), **cổng dịch vụ**. Mỗi chủ đề cùng một khung: thẻ bỏ túi → thuật ngữ → thông số → thi công → kiểm tra →
  lỗi thường gặp → liên quan trong tNetKit → chuẩn tham chiếu. Ô tìm không phân biệt dấu; link trong bài mở thẳng công cụ / thẻ
  liên quan (VD Máy tính subnet, Máy này › Card mạng); **Mở trong trình duyệt (in)** để in mang ra hiện trường; đổi ngôn ngữ nội
  dung Tiếng Việt / English ở góc dưới.

## 7. Lịch sử & so sánh

Mỗi lần quét xong được lưu (tắt được trong Cài đặt). Chọn một lần quét để xem **thay đổi so với lần trước cùng dải**:

- **Thiết bị mới** – lần trước chưa có.
- **Không còn thấy** – lần trước có, lần này không trả lời (tắt máy, rút mạng, hoặc bị đổi).
- **Đổi IP** – cùng MAC nhưng IP khác (DHCP cấp lại).
- **Đổi cổng** – có cổng mới mở hoặc cổng cũ đóng.

Nút **Mở kết quả** đưa lần quét đó về thẻ Quét mạng; **Báo cáo HTML** tạo báo cáo kèm phần thay đổi.

## 8. Cài đặt

- **Chung:** ngôn ngữ, cỡ chữ, ô giới thiệu app tinsoftware.
- **Quét:** số luồng (mặc định 64), thời gian chờ (mặc định 700 ms), tra tên DNS, hỏi tên NetBIOS, đọc banner, dò đường
  (traceroute – vẽ sơ đồ đúng router biên / cổng VPN / mạng con, mục 17), lưu lịch sử; **Nhận diện thiết bị**: hỏi tên mDNS (.local)
  khi quét, SNMP community (dùng cho Switch & cổng, Máy in & UPS, Nhận diện – tNetKit không thử đoán community).
  Mạng Wi-Fi yếu nên giảm còn 32 luồng; quét qua VPN / chi nhánh xa nên tăng thời gian chờ lên 1500–3000 ms.
- **Phạm vi & nhật ký:** xem mục 9.
- **Cảnh báo & lịch quét:** xem mục 14.
- **Trợ lý AI (MCP):** MCP, thêm vào trợ lý AI trên máy, cổng bảng điều khiển web, mã truy cập – xem mục 16.
- **Ứng dụng liên kết** (tKit Link): app tinsoftware khác trên máy này (tFolderAudit, tVideoAuto, tCleanKit) – trạng thái (phiên bản,
  nơi tìm thấy), **Mở**, **Cài / cài lại…** (Windows / macOS: tải bản mới nhất từ trang phát hành chính thức, kiểm tra SHA-256,
  cài **thẳng vào thư mục bạn chọn** – gợi ý cạnh các app tinsoftware đã có, VD `E:\SOFTWARE\tNetKit` → `E:\SOFTWARE\tFolderAudit`,
  không có thì `%LOCALAPPDATA%\tinsoftware\<app>`; thư mục đã có tệp khác thì hỏi cài vào thư mục con – không cần quyền quản trị;
  Linux: mở trang tải), **Chọn đường dẫn…** (khi cài ở chỗ lạ), **Di chuyển…** (khi app đã có: chuyển cả thư mục cài sang chỗ mới,
  giữ cấu hình, sửa lối tắt; app đó tự sửa phần của mình khi mở lần đầu ở chỗ mới), **Giới thiệu**. tNetKit tự tìm theo thứ tự: đường dẫn bạn chọn → app đã từng mở (mỗi app tinsoftware tự ghi chỗ của mình khi chạy)
  → thư mục bên cạnh → chỗ cài quen thuộc. Chỉ gọi app kia bằng tham số, không đọc dữ liệu của nhau, không gửi gì ra ngoài.
  App khác gọi sang tNetKit bằng `tNetKit --page <trang>` – VD tFolderAudit mở `--page shares --for tfa` (thẻ Quét mạng, kết quả
  gần nhất, mở sẵn các thư mục chia sẻ → chuột phải › Mở bằng tFolderAudit).
- **Trình duyệt – extension tKit tinsoftware** (cuối trang Ứng dụng liên kết): **KẾT NỐI TRÌNH DUYỆT** đăng ký tNetKit cho Chrome, Edge,
  Chromium, Brave, Cốc Cốc, Firefox có trên máy (chỉ tài khoản đang dùng, không cần quyền quản trị) để extension **tKit tinsoftware** gọi được
  tNetKit: chuột phải lên IP / MAC / tên miền trên trang web › **Ping · Quét cổng · Tra MAC · WHOIS · Tra DNS · Kiểm tra email tên miền · Tra trong Kho thiết bị** (email: lấy phần sau `@`),
  kết quả hiện trong cửa sổ nhỏ của extension, nút **Mở trong tNetKit**. Extension nói chuyện với tNetKit qua Native Messaging của trình duyệt –
  **không mở cổng mạng**, không đọc lịch sử duyệt web; quét cổng vẫn theo **Phạm vi được phép quét** và ghi `audit.log`. **Gỡ kết nối** xoá đăng ký.
  Trong popup của extension, khung tNetKit có nút **Mạng của máy này** (dải nội bộ, IP, gateway, card) và **Quét mạng của máy này** (bảng IP ·
  tên · MAC · nhà sản xuất · loại · cổng mở). **Bản web** tnetkit.tinsoftware.net (công cụ *Mạng nội bộ (qua app)*) cũng nhờ được tNetKit trên máy
  xem mạng, quét LAN, ping – lần đầu extension hỏi **CHO PHÉP / TỪ CHỐI** (thu hồi ở Tuỳ chọn của extension). Quét từ trình duyệt **chỉ dải
  nội bộ** (kể cả khi Cài đặt cho phép quét địa chỉ công cộng), tối đa /22 (1024 địa chỉ), ghi `audit.log`; **không** ghi Lịch sử, Kho thiết bị
  hay cảnh báo; kết quả chỉ hiện trong trình duyệt.
- **Bản quyền & cập nhật** (trang cuối, giống tFolderAudit): trạng thái Pro, **Kích hoạt Pro…**, **Mua bản quyền**
  (xem mục 21); tự cập nhật, **Kiểm tra bản mới**, **Dọn dẹp bản cũ**, proxy, phiên bản đang dùng.

Bấm **LƯU CÀI ĐẶT** để áp dụng. Đổi ngôn ngữ / cỡ chữ (ở đây hoặc nút Ngôn ngữ · Cỡ chữ trên thanh đầu) áp dụng **ngay**, không cần mở lại app: thẻ đang xem, kết quả quét, sơ đồ đang mở giữ nguyên; lần quét đang chạy, bộ nhận nhật ký, máy nhận kiểm kê / lưu lượng / cấu hình, giám sát, lịch quét chạy tiếp. Riêng khi đang mở một hộp thoại (VD Cài đặt nhận nhật ký), app hỏi mở lại như trước.

**Tự cập nhật** (Cài đặt › Bản quyền & cập nhật › Cập nhật):

- **Tự kiểm tra bản mới khi mở app** – cách lần kiểm tra trước ít nhất 6 giờ.
- **Tự cập nhật: tự tải bản mới và khởi động lại** (Windows / macOS): có bản mới thì tải ở nền, kiểm tra mã SHA-256; lúc không quét, tNetKit đếm ngược
  10 giây rồi tự mở lại bản mới. Bấm **Để sau** thì bản mới được cài khi bạn thoát app. Tắt tùy chọn này thì chỉ hiện nút
  nút phiên bản màu cam trên thanh đầu – bấm để xem *Có gì mới* rồi chọn **CẬP NHẬT NGAY** · **Để sau** · **Bỏ qua bản này**.
- **Kiểm tra bản mới** kiểm tra ngay; **Dọn dẹp bản cũ** xóa bản cũ / file tạm của các lần cập nhật trước (app cũng tự dọn khi mở).
- Linux hoặc thư mục app không ghi được: tNetKit chỉ báo có bản mới và mở trang tải.
- **Thư mục cài** của tNetKit + **Mở thư mục** · **Di chuyển…**: chép cả thư mục cài (cấu hình, dữ liệu portable) sang chỗ mới, mở lại
  app ở đó rồi xóa chỗ cũ; tự sửa lối tắt Desktop / Start menu, hẹn giờ ngủ / dậy (Task Scheduler), trợ lý AI (MCP), khởi động cùng
  máy. Bản cài có dữ liệu ở `%APPDATA%` (thư mục app không ghi được) thì dữ liệu không di chuyển. Agent kiểm kê (dịch vụ) cài riêng,
  không bị ảnh hưởng.

## 9. Phạm vi quét & nhật ký

- Mặc định tNetKit **chỉ quét dải nội bộ**: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 169.254.0.0/16, 127.0.0.0/8.
- Cần quét địa chỉ công cộng (VD IP tĩnh của công ty): thêm dải vào **Dải công cộng được phép thêm**, hoặc bật **Cho quét địa chỉ
  IP công cộng** – chỉ khi đã có văn bản cho phép.
- **Nhật ký kiểm toán** (`audit.log` trong thư mục dữ liệu) ghi thời gian, tài khoản máy tính và dải của mọi lần quét, quét cổng,
  Wake-on-LAN, đổi phạm vi – để chứng minh khi cần.

## 10. Báo cáo

**Xuất báo cáo** (thanh quét) mở hộp thoại có **xem trước**: bên trái chọn định dạng & nội dung, bên phải xem từng trang A4
đúng như khi in (đổi tuỳ chọn là bản xem trước cập nhật ngay; ô **Vừa khung / 50–150%** để phóng to).

- **Báo cáo HTML (in / lưu PDF)** – trang có thanh tiêu đề (tiêu đề, **Đơn vị**, **Người lập**, dải quét, thời gian) và các phần
  chọn được: **Tổng quan** (số thiết bị, thay đổi, thiết bị mở giao thức cũ, phát hiện mức cao), **Thay đổi so với lần trước**,
  **Danh sách thiết bị** (kèm/bỏ **cột MAC & nhà sản xuất**), **Kiểm tra bảo mật** (điểm, xếp loại, phát hiện – chạy ở thẻ Bảo mật
  trước), **Sơ đồ mạng** (sơ đồ đã vẽ ở mục 17, chưa vẽ thì tự dựng). Mở bằng trình duyệt, **Ctrl+P** để in hoặc lưu PDF.
  **Báo cáo sạch · PRO**: bỏ tên, logo và chân trang *Tạo bởi tNetKit* – thanh tiêu đề chỉ ghi **Đơn vị** của bạn, chân trang
  ghi thời gian lập, người lập (dùng khi gửi báo cáo cho khách hàng / cấp trên dưới tên đơn vị mình). Áp dụng cho cả
  *Sơ đồ mạng (HTML)* và **Báo cáo HTML** ở thẻ Lịch sử; dòng lệnh `--html … --clean`.
- **Bảng CSV (Excel)** – mở bằng Excel (đúng dấu tiếng Việt).
- **JSON** – dữ liệu đầy đủ cho phần mềm khác.
- **Sơ đồ mạng (HTML)** – chỉ có sơ đồ, mở bằng trình duyệt.
- **Tóm tắt cho trợ lý AI (sao chép)** – không lưu tệp, chép vào bộ nhớ tạm (mục 16).
- **Hồ sơ mạng bàn giao (HTML) · PRO** – tài liệu cho người tiếp quản mạng, không chứa mật khẩu (mục 26).

Đơn vị, người lập và các phần đã chọn được nhớ cho lần sau. Báo cáo tạo từ dòng lệnh (`--html`) và thẻ Lịch sử dùng cùng mẫu.

## 11. Bản dòng lệnh

`tNetKit-cli` (Linux: `tnkcli`) chạy không cần cửa sổ – dùng cho máy chủ, lịch quét định kỳ. Xem
[huong-dan-dong-lenh.md](huong-dan-dong-lenh.md) hoặc nút **Dòng lệnh** trong cửa sổ Hướng dẫn.

## 12. Xử lý sự cố

- **Không thấy thiết bị nào:** kiểm tra đúng dải mạng (nút **Card mạng**, hoặc **Máy này › Tổng quan & chẩn đoán**); máy đang dùng VPN có thể đi sai đường; tăng thời gian chờ.
- **Thiếu thiết bị biết chắc đang bật:** thiết bị chặn ping và đóng mọi cổng (điện thoại ngủ, máy bật tường lửa chặt) – trên
  Windows, thiết bị cùng mạng LAN vẫn được tìm qua ARP. Thử quét lại.
- **Không có MAC:** thiết bị ở mạng khác (sau router) – đây là giới hạn của mạng, không phải lỗi.
- **Nhà sản xuất là "MAC ngẫu nhiên":** điện thoại / laptop bật địa chỉ riêng tư Wi-Fi. Đặt tên trong Kho thiết bị để nhận ra.
- **Bị chặn "địa chỉ công cộng":** xem mục 9.

## 13. Câu hỏi thường gặp

**Quét có làm chậm mạng không?** Không đáng kể: mỗi địa chỉ chỉ vài gói tin nhỏ. Quét *Tất cả 1–65535* cổng trên nhiều máy thì
nên làm ngoài giờ.

**Có cần Npcap / WinPcap không?** Không. tNetKit dùng chức năng mạng có sẵn của Windows / Linux.

**Dữ liệu lưu ở đâu?** Trong thư mục dữ liệu (Cài đặt › Phạm vi & nhật ký › Thư mục dữ liệu): `settings.json`, `inventory.json`
(kho thiết bị), `history/` (các lần quét), `audit.log`. Không gửi đi đâu.
Lịch sử quét giữ **365 ngày** với bản cài mới (nâng cấp từ bản cũ: giữ mãi như trước) – đổi ở Cài đặt › Quét › *Giữ lịch sử quét (ngày)*, 0 = giữ mãi; lần cũ hơn tự xóa khi lưu lần mới,
luôn giữ 20 lần gần nhất – quét theo lịch dày cũng không làm đầy ổ hay chậm app.

**Loại thiết bị đoán sai?** Việc đoán dựa trên cổng mở và nhà sản xuất nên có thể sai – đặt tên và nhóm trong Kho thiết bị.

## 14. Giám sát & cảnh báo

**Thẻ Giám sát** có 6 trang: **Uptime** (dưới đây) · **Nhật ký thiết bị** – nhận syslog / SNMP trap (mục 19) · **Đường truyền**
(mục 22) · **Hạn dùng** (mục 28) · **Lưu lượng** (mục 31) · **Máy in & UPS** (mục 29).

**Uptime** theo dõi liên tục những máy quan trọng (router, máy chủ, camera, trang web nội bộ):

- Gõ **mục tiêu**: `192.168.1.1` (ping) · `192.168.1.10:3389` (cổng TCP) · `https://intranet.congty.local` (trang web), đặt tên
  và chu kỳ kiểm tra (giây) rồi bấm **Thêm**. Từ thẻ Quét mạng: nhấp phải thiết bị › **Thêm vào giám sát**.
- Bảng hiện trạng thái *Hoạt động* / *Mất kết nối*, độ trễ gần đây, tỉ lệ hoạt động. **Kiểm tra ngay**, **Tạm dừng / chạy**, **Xóa**.
- Một mục chỉ bị coi là mất kết nối khi lỗi **nhiều lần liền** (tránh báo nhầm), có lại ngay lần đầu trả lời.
- Tối đa 8 mục được kiểm tra **cùng lúc** – một trang web chậm không làm trễ các mục khác. Dòng tóm tắt trên bảng cho biết
  *giám sát đang chạy · kiểm tra gần nhất* (giờ), *đang tắt* hoặc *không phản hồi* (mở lại app).

**Cảnh báo** (Cài đặt › Cảnh báo & lịch quét) gửi qua **Telegram** (mã bot + chat id), **email** (máy chủ SMTP) hoặc **webhook**
(POST JSON tới hệ thống của bạn – Slack, Teams, n8n…). Mỗi kênh có nút **Gửi thử**. Chọn loại cảnh báo:

- **Thiết bị lạ** – thiết bị chưa có trong Kho thiết bị xuất hiện.
- **MAC router thay đổi** – cổng mặc định đổi địa chỉ MAC, hoặc một MAC mang nhiều IP: có thể bị thay thiết bị hoặc **giả mạo ARP**.
- **Thiết bị đổi cổng mở** · **Thiết bị đã duyệt không còn thấy** · **Mất kết nối** / có lại của mục giám sát.

**Lịch quét:** bật *Tự quét định kỳ*, chọn dải (gõ `@local` để luôn quét mạng hiện tại của máy) và chu kỳ (phút) – app tự quét khi đang mở và gửi cảnh báo. Bật **Bấm đóng cửa sổ =
thu nhỏ xuống khay** để lịch quét và giám sát chạy tiếp khi đóng cửa sổ (thoát hẳn: nhấp phải biểu tượng ở khay › Thoát). Muốn chạy cả
khi không đăng nhập máy: dùng bản dòng lệnh `--agent` (mục 16).

Mật khẩu email, mã bot Telegram được mã hóa trong `settings.json` (Windows: DPAPI theo tài khoản máy tính).

## 15. Kiểm tra bảo mật

**Thẻ Bảo mật** rà kết quả quét gần nhất để tìm cấu hình rủi ro – **chỉ đọc**: không đăng nhập, không thử mật khẩu, không khai
thác lỗ hổng, không thay đổi gì trên thiết bị.

- Bấm **KIỂM TRA AN TOÀN**. Mỗi phát hiện có mức (*Cao / Trung bình / Thấp / Thông tin*), giải thích và **cách khắc phục**;
  mỗi địa chỉ có điểm 0–100 và hạng A–F.
- Những gì được kiểm tra: giao thức cũ không mã hóa (Telnet, FTP…), cổng quản trị lộ (RDP, SMB, VNC…), cơ sở dữ liệu mở cổng ra
  mạng, chứng chỉ SSL/TLS hết hạn / tự ký / phiên bản TLS cũ, phần mềm có thể cũ theo banner (*nghi ngờ – cần kiểm tra bản vá*).
- **Thăm dò xác nhận** (tùy chọn): gửi thêm gói vô hại để xác nhận – SMB1, VNC không mật khẩu, Redis / Docker / Elasticsearch /
  Memcached mở không xác thực, UPnP. Phát hiện đã xác nhận ghi *Đã xác nhận*, còn lại là *Nghi ngờ*.
- **Báo cáo HTML** xuất danh sách phát hiện để gửi bộ phận IT. Báo cáo quét (mục 10) cũng kèm phần kiểm tra bảo mật.

Phát hiện mức Cao được gửi như cảnh báo (nếu đã bật kênh gửi).

## 16. Trợ lý AI, MCP & máy chủ

- **Tóm tắt cho trợ lý AI** (Xuất báo cáo › định dạng *Tóm tắt cho trợ lý AI*): chép tóm tắt mạng (thiết bị, cổng rủi ro, thay đổi, phát hiện) dạng văn bản
  để dán vào ChatGPT, Claude, Gemini… và hỏi tiếp. Xem lại trước khi gửi nếu có tên máy nội bộ.
- **MCP** (Cài đặt › Trợ lý AI (MCP)): tNetKit là máy chủ **MCP** (Model Context Protocol) để trợ lý AI trên máy bạn (Claude
  Desktop, Cursor, VS Code…) tự hỏi tNetKit: kho thiết bị, lần quét gần nhất, so sánh, tra DNS, kiểm tra TLS, kiểm tra bảo mật…
  Công cụ quét chỉ bật khi tích **Cho trợ lý AI quét mạng**, và vẫn theo phạm vi được phép (mục 9), ghi nhật ký. tNetKit không tự
  gửi dữ liệu cho dịch vụ AI nào.
- **Thêm vào mọi trợ lý AI có trên máy** (nút chính, cùng trang): tNetKit tự ghi máy chủ `tnetkit` vào đúng tệp cấu hình của
  từng trợ lý AI tìm thấy – Claude Desktop (cả bản Microsoft Store), Claude Code, Cursor, Windsurf, Antigravity, Gemini CLI,
  VS Code (Copilot), Cline, Codex, LM Studio. Trước khi sửa, tệp cũ được **sao lưu** (`<tệp>.bak-tnk-<thời gian>`); các mục
  khác giữ nguyên. Tệp hỏng vì dán thêm khối `{ }` thứ hai (Claude báo *Unexpected non-whitespace character after JSON*) hoặc
  `mcpServers` dán nhầm vào trong `preferences` được tự sửa; lỗi kiểu khác thì không đụng và báo rõ tệp. Mỗi trợ lý một dòng
  trạng thái (*không thấy trên máy* · *có trên máy, chưa thêm* · **đã thêm** · *cấu hình lỗi*) với nút **Thêm / sửa** · **Gỡ**.
  Xong thì **thoát hẳn** trợ lý AI (Claude Desktop: chuột phải biểu tượng ở khay hệ thống › Quit) rồi mở lại, và hỏi thử:
  *"Mạng của tôi có thiết bị lạ nào không?"*. Muốn tự sửa tay: mục *Hoặc tự sửa tay* có cấu hình mẫu (**Sao chép cấu hình**)
  và lệnh cho Claude Code. Dòng lệnh: `--mcp-clients`, `--mcp-install <tên|all>`, `--mcp-uninstall <tên|all>`.
- **Bảng điều khiển web** (chỉ xem): `tNetKit-cli --serve` mở trang tại `http://127.0.0.1:8765` – giám sát, cảnh báo gần đây,
  lần quét gần nhất, sơ đồ mạng. Mở cho máy khác (`--bind 0.0.0.0`) thì bắt buộc **mã truy cập** (Cài đặt › Trợ lý AI (MCP) ›
  Tạo mã mới; mở `…/?token=<mã>` một lần).
- **Chạy nền trên máy chủ:** `tNetKit-cli --agent --target 192.168.1.0/24 --every 60` = lịch quét + giám sát + gửi cảnh báo,
  chạy như dịch vụ (Task Scheduler / systemd). Thêm `--serve` để có bảng điều khiển. Xem [huong-dan-dong-lenh.md](huong-dan-dong-lenh.md).

## 17. Sơ đồ mạng

Thẻ **Sơ đồ mạng** vẽ mạng của bạn thành sơ đồ thiết bị nối dây – **tự dựng từ lần quét** rồi **tự chỉnh tay** cho đúng thực tế
(switch, Wi-Fi, chi nhánh, máy chủ ảo…).

- **Vẽ theo cấu trúc mạng (tầng 3 – L3):** lúc quét, tNetKit **dò đường** (traceroute, không cần quyền quản trị) tới Internet và
  tới một máy trong mỗi mạng ở xa của dải quét, rồi vẽ đúng thứ tự:
  **Internet → router biên → router / cổng VPN trên đường đi → mạng con → thiết bị.**
  - **Router biên** (ghi chú *ra Internet (NAT)*) là router nội bộ cuối cùng trước địa chỉ công cộng – không nhất thiết là
    gateway của máy bạn. VD máy ở chi nhánh có gateway là router VPN (DrayTek…), Internet đi về trụ sở: sơ đồ vẽ
    *gateway → (VPN) → router trụ sở → Internet*, không vẽ gateway nối thẳng Internet.
  - **Router chính của mạng** là router mà đường ra Internet thật sự đi qua (hop cuối cùng còn trong mạng đó), không phải
    gateway ghi trên card mạng. Máy có thêm card VPN được cấp IP cùng dải (gateway là cổng VPN, VD DrayTek) thì cổng VPN đó
    vẽ là **thiết bị trong mạng con** với ghi chú *Gateway của card mạng khác (VPN / mạng phụ)*, không thay router chính.
  - **Mạng con (subnet):** mỗi mạng trong dải quét là một nút ghi dải CIDR (*Mạng nội bộ* · *Mạng ở xa* · *Mạng qua VPN*), nối
    vào router của mạng đó; thiết bị nối vào nút mạng con của mình.
  - **Dây VPN (nét chấm, xanh lá):** card VPN của máy này (PPP, L2TP, SSTP, OpenVPN, WireGuard, FortiClient, DrayTek Smart VPN…)
    → Internet *VPN (máy này)* → cổng VPN; giữa 2 router nội bộ liền nhau mà độ trễ tăng từ 8 ms trở lên thì ghi
    *VPN / WAN · +n ms* (ước đoán – router trong cùng toà nhà chênh dưới 1–2 ms). Sai thì chuột phải vào dây để đổi kiểu.
  - Tắt ở **Cài đặt › Quét › Dò đường (traceroute)…** (dòng lệnh: `--no-trace`). Lần quét cũ chưa dò đường thì vẽ như trước:
    Internet → gateway → thiết bị. Linux cần cho phép ICMP không quyền root (`net.ipv4.ping_group_range`), không thì bỏ qua bước này.
- **Vẽ lại theo cấu trúc mạng** (nút biểu tượng đường đi cạnh *Cập nhật từ lần quét*): xoá dây giữa các thiết bị quét được rồi nối
  và xếp lại theo đường đi đã dò – dùng khi sơ đồ cũ vẽ sai (VD gateway VPN nối thẳng Internet). Tên, ghi chú, nút / dây bạn tự
  thêm vẫn giữ; **Ctrl+Z** để hoàn tác.
- **Cấu trúc mạng** (nút biểu tượng mạng trên thanh công cụ): tNetKit **nhận dạng tình huống** theo chuẩn chung từ bằng chứng
  lúc quét (bảng định tuyến của card, đường ra Internet, đường tới từng mạng, card VPN / card thứ hai) – mỗi tình huống kèm
  **bằng chứng** và **cách thiết lập**:

  | Tình huống | Nhận ra khi |
  |---|---|
  | Một router | đường ra Internet chỉ có 1 router nội bộ (gateway = router biên) |
  | Nhiều tầng router (NAT kép / router lõi / L3 switch) | có từ 2 router RFC 1918 khác mạng trước IP công cộng |
  | CGNAT của nhà mạng | có hop 100.64.0.0/10 trên đường ra Internet |
  | VPN toàn phần / VPN tách luồng | hop đầu ra Internet là cổng card VPN / chỉ một số mạng đi qua card VPN |
  | Cổng VPN / router phụ trong LAN | đường tới mạng khác đi qua một thiết bị trong LAN không phải router chính (VD DrayTek VPN site-to-site) |
  | Gateway card không phải router chính | gateway ghi trên card khác hop cuối trong mạng trên đường ra Internet |
  | Máy nhiều card có gateway | LAN + Wi-Fi, hai đường Internet (Windows chọn theo metric) |
  | Nhiều mạng con / VLAN · Mạng ở xa qua VPN / WAN | mạng trong dải quét đi qua router · độ trễ nhảy ≥ 8 ms giữa 2 router |
  | Hop ẩn · Chưa dò được đường | router không trả lời traceroute · không có kết quả dò đường |

  **Thiết lập** (ưu tiên hơn tự nhận, lưu ở `networks.json` trong thư mục dữ liệu):
  - **Từng mạng** (CIDR): *Tên* (VD Trụ sở), *Loại* – LAN · VLAN / mạng con cùng nơi · Mạng ở xa · Mạng khách · DMZ · Mạng máy chủ ·
    Mạng quản trị · Chi nhánh qua VPN site-to-site · Mạng qua VPN của máy này · Bỏ qua (không vẽ); *Router* (cổng L3 của mạng – nút
    mạng con nối vào đây); *Đi qua* (thiết bị trung gian để tới mạng ở xa, VD router VPN trong LAN). Khai báo được cả mạng không dò
    được đường (mạng chặn traceroute) – sơ đồ vẫn vẽ đúng.
  - **Vai trò thiết bị** (theo IP – đặt ở đây hoặc khi sửa thiết bị trên sơ đồ, ô *Vai trò*): Router biên · Modem / router nhà mạng
    (NAT kép) · Router nội bộ · Switch tầng 3 · Tường lửa · Cổng VPN · Không phải router.
  - Ví dụ chi nhánh có router chính 192.168.1.1 và router DrayTek 192.168.1.254 nối VPN về trụ sở 10.20.0.0/24: đặt 192.168.1.254
    vai trò *Cổng VPN*, khai báo mạng 10.20.0.0/24 loại *Chi nhánh qua VPN site-to-site*, *Đi qua* = 192.168.1.254 → sơ đồ:
    Internet → 192.168.1.1 → mạng nội bộ → 192.168.1.254 ⇢ (VPN) → router trụ sở → 10.20.0.0/24.
  - **LƯU & VẼ LẠI** lưu thiết lập rồi vẽ lại sơ đồ (Ctrl+Z để hoàn tác). Dòng lệnh: `--net-structure [--json]`; trợ lý AI:
    công cụ MCP `net_structure`.
- **Cập nhật từ lần quét:** đưa thiết bị của lần quét gần nhất vào sơ đồ. Thiết bị mới được nối vào mạng con của nó (không có
  đường đi thì nối vào router; điện thoại nối qua Wi-Fi) và tự xếp chỗ; thiết bị đã có giữ nguyên vị trí và dây bạn đã nối. Tích **Tự cập nhật khi quét** để mỗi lần quét xong
  (kể cả lịch quét) sơ đồ tự cập nhật. Thiết bị không thấy trong lần quét gần nhất hiện nền hồng, chấm trạng thái xám.
  **Máy chủ DNS** máy này đang dùng cũng được vẽ: nằm trong lần quét thì ghi chú *Máy chủ DNS đang dùng* (router, Pi-hole, máy chủ
  miền…; máy chưa rõ loại thành *Máy chủ*); DNS công cộng (8.8.8.8, 1.1.1.1…) thành nút **DNS · nhà cung cấp** nối Internet; DNS
  nội bộ ở mạng khác thành nút **DNS** nối router.
- **Thêm thiết bị:** chọn loại (router, switch, Wi-Fi, tường lửa, máy chủ, máy tính, máy in, camera, NAS, điện thoại, IoT,
  máy ảo, đám mây / chi nhánh, mạng con, Internet…). Nhấp đúp vào chỗ trống cũng thêm được thiết bị tại đó.
- **Nối dây:** bấm nút **Nối dây** (hoặc **Ctrl+L**), bấm thiết bị thứ nhất rồi thiết bị thứ hai; **Esc** để thôi. Chuột phải
  vào dây để đổi kiểu **Dây mạng (LAN)** · **Wi-Fi** (nét đứt) · **Internet (WAN)** · **VPN** hoặc **Xóa dây**.
- **Sửa thiết bị:** nhấp đúp (hoặc chuột phải › Sửa…) để đặt tên, loại, địa chỉ IP, ghi chú. Tên bạn đặt ở Kho thiết bị hiện
  màu xanh lá.
- **Di chuyển & xem:** kéo thiết bị để đặt chỗ (bắt lưới 10 px, giữ **Shift** để đặt tự do); kéo nền để cuộn; lăn chuột để
  phóng to / thu nhỏ; **Vừa khung** để xem toàn bộ; **Tự sắp xếp** để xếp lại dạng cây. **Delete** xóa mục đang chọn,
  **Ctrl+Z** hoàn tác (50 bước).
- **Xuất:** ảnh **PNG** (nét gấp đôi), **SVG**, trang **HTML** (in / lưu PDF), tệp **JSON** (mở và sửa tiếp bằng bản web tNetKit),
  hoặc **Sao chép JSON**. **Nhập JSON** để mở lại sơ đồ đã lưu hoặc sơ đồ vẽ ở bản web.
- **Danh sách sơ đồ** (cột trái): mọi sơ đồ đang vẽ / đã lưu, mới sửa nằm trên, kèm số thiết bị và giờ sửa. Bấm một sơ đồ để
  mở (sơ đồ đang mở tự lưu trước). Chuột phải: **Đổi tên…**, **Nhân bản**, **Mở thư mục sơ đồ**, **Xóa sơ đồ**.
  **Nhập JSON** mở tệp thành một sơ đồ mới trong danh sách.
- **Sơ đồ mới** (nút **Mới** trên danh sách): đặt tên rồi chọn cách bắt đầu – **Sơ đồ trống**, **Từ lần quét gần nhất**, hoặc
  một trong **10 mẫu phổ biến** xếp theo mức độ:
  - *Đơn giản:* Gia đình / phòng nhỏ · Văn phòng nhỏ có switch.
  - *Vừa:* Văn phòng + camera giám sát · Quán cà phê / khách sạn – Wi-Fi khách riêng · Công ty nhiều tầng / phòng ban · Hai đường Internet dự phòng.
  - *Phức tạp:* Phòng máy chủ ảo hoá + đám mây · Máy chủ công khai (vùng DMZ) · Trụ sở + chi nhánh qua VPN · Mạng doanh nghiệp 3 lớp
    (core – phân phối – truy cập).

  Mẫu chỉ có thiết bị, dây và ghi chú vai trò, **không có địa chỉ IP** – sửa tên, IP theo mạng của bạn, hoặc bấm **Cập nhật từ
  lần quét** để ghép thiết bị thật vào.

Mỗi sơ đồ là một tệp JSON trong thư mục `maps` của thư mục dữ liệu app (sơ đồ cũ `netmap.json` tự chuyển thành `maps/main.json`) –
không gửi đi đâu. Bản web tNetKit cũng có danh sách sơ đồ và cùng bộ mẫu.

## 18. Máy này

Thẻ **Máy này** gom các việc trên chính máy tính đang chạy tNetKit, chia 5 trang (cột trái): **Tổng quan & chẩn đoán** ·
**Card mạng** (thanh ngang: *Thông tin* · *Cấu hình IP* · *Driver*) · **Wi-Fi** (*Xung quanh* · *Đã lưu*) · **Hoạt động mạng**
(*Ứng dụng* · *Kết nối* · *Cổng đang nghe* · *Mức dùng dữ liệu*) · **Chia sẻ** · **Nguồn & đánh thức**
(*Hẹn giờ* · *Kiểm tra & Wake-on-LAN* · *Ai đánh thức máy?*).
Nút **Card mạng** trên thanh quét mở trang Card mạng. Mọi thao tác **đọc** không cần quyền quản trị; thao tác **thay đổi** cấu hình
đều hỏi lại, hiện đúng lệnh sẽ chạy, rồi mới xin quyền (Windows: UAC; Linux: pkexec) – từng lần. Mỗi thao tác ghi `audit.log`.

**Quyền quản trị (nút trên thanh đầu, cách tFolderAudit):** tNetKit **không bao giờ tự** chạy bằng quyền quản trị. Nút vàng
**Chạy quyền quản trị** mở lại app qua UAC – *chỉ khi bạn bấm*. Khi đang có quyền, nút chuyển xanh **Quyền quản trị**: xem mật khẩu
Wi-Fi, đặt IP / DNS, mở cổng tường lửa… chạy thẳng, không hỏi UAC từng lần (vẫn hỏi xác nhận, vẫn tự hoàn tác, vẫn ghi
`audit.log`). Không bấm nút thì mọi thứ vẫn như cũ (xin quyền từng lần). Linux / macOS: nút chỉ hiện khi app đang chạy root.

- **Tổng quan & chẩn đoán** – chẩn đoán từng lớp như kỹ thuật viên: card mạng (lớp vật lý / liên kết) → IP & DHCP → gateway →
  DNS → Internet → trang đăng nhập Wi-Fi (captive portal) → IP công cộng. Sơ đồ đường đi *máy này → card → router → Internet →
  dịch vụ* tô màu theo kết quả, kèm độ trễ. Chọn một bước để xem chi tiết và **cách xử lý**; bước có cách sửa an toàn hiện nút
  (VD *Dùng DNS 1.1.1.1*, *Xin lại IP*). Tắt **Kiểm tra cả Internet** để chỉ kiểm tra trong mạng nội bộ. **Báo cáo** lưu trang HTML.
- **Card mạng › Thông tin** – mọi card: trạng thái, tốc độ, song công, IP / gateway / DNS, MAC, Wi-Fi (SSID, băng tần, kênh, tín hiệu, chuẩn
  bảo mật), driver; card đang ra Internet có dấu ★. Biểu đồ lưu lượng 90 giây. Nút **Đặt IP / DNS…**, **Tắt / Bật card**,
  **Thao tác khác** (khởi động lại card, xin lại IP, xóa bộ nhớ đệm DNS, đổi hồ sơ Công cộng / Riêng tư, thuộc tính nâng cao,
  đặt lại TCP/IP).
- **Đặt IP / DNS** – *Tự động (DHCP)* hoặc *IP tĩnh* (IP, độ dài prefix, gateway); **Kiểm tra IP trùng** ping / ARP trước khi đặt.
  DNS tự động hoặc chọn sẵn (Cloudflare, Google, Quad9, AdGuard…). Ô **Tự hoàn tác sau 60 giây** (khuyên dùng): áp dụng xong
  bạn kiểm tra mạng rồi bấm **GIỮ THAY ĐỔI**; mất mạng hoặc không bấm thì cấu hình cũ tự quay lại (kiểu *commit confirmed* của
  thiết bị mạng).
- **Hoạt động mạng › Ứng dụng** – ứng dụng nào đang dùng mạng, theo thời gian thực (như cột *Network* của Task Manager /
  *Processes with Network Activity* của Resource Monitor): **Gửi / Nhận** mỗi giây (Kbps / Mbps), biểu đồ **60 giây**,
  **Đã gửi / Đã nhận** từ lúc đo, số kết nối, nơi trao đổi nhiều nhất. Chọn một ứng dụng: chi tiết, các kết nối của nó và
  **gợi ý cách giảm** với ứng dụng hay ngốn băng thông (OneDrive / Google Drive / Dropbox đang đồng bộ, Windows Update /
  Delivery Optimization, Steam, torrent, họp video…). Chuột phải: *Mở vị trí tệp* · *Chặn ra mạng (tường lửa)…* / *Bỏ chặn*
  (Windows – quy tắc "tNetKit - block …", hỏi lại và hiện lệnh như mọi thao tác thay đổi) · *Kết thúc tiến trình…*.
  Cách đo – **không bắt gói tin, không cài driver**: Windows dùng ETW (nguồn sự kiện mạng Microsoft-Windows-Kernel-Network, cùng
  nguồn với Resource Monitor) nên **cần quyền quản trị** – chưa có thì trang hiện nút **Chạy quyền quản trị**; Linux dùng
  `ss -tinp` (bộ đếm byte từng kết nối TCP – chạy bằng root mới thấy mọi tiến trình, UDP không đo được); macOS dùng `nettop`.
  Tổng quan & chẩn đoán có dòng *Đang dùng mạng: …* (3 ứng dụng dùng nhiều nhất) – bấm để mở trang này.
- **Hoạt động mạng › Kết nối** – chương trình nào đang kết nối đi đâu (TCP / UDP, IPv4 và IPv6): sơ đồ dải (7 chương trình →
  7 đích nhiều nhất, còn lại gộp *Khác*) và bảng kết nối (giao thức, địa chỉ, trạng thái, tiến trình, **đã gửi / nhận** khi
  trang Ứng dụng đang đo). Độ dày dải = **số kết nối**; băng thông từng ứng dụng xem ở trang Ứng dụng.
- **Hoạt động mạng › Cổng đang nghe** – chương trình đang chờ máy khác kết nối tới (như *Listening Ports* của Resource Monitor):
  địa chỉ nghe & **phạm vi** (*Mọi card mạng* 0.0.0.0 / :: · *Chỉ máy này* 127.0.0.1 · một card), tiến trình, dịch vụ quen,
  **tường lửa** (Windows – ước tính theo quy tắc Inbound đang bật: *Cho phép* · *Chặn (quy tắc)* · *Chặn (mặc định)* ·
  *Tường lửa đang tắt*) và **đánh giá** (quản trị từ xa như RDP / VNC / SSH chỉ nên mở trong LAN / VPN; giao thức cũ không mã hoá
  như Telnet / FTP nên tắt). Ô *Ẩn cổng UDP tạm thời* bỏ các cổng số lớn trình duyệt mở để nhận trả lời. Khác thẻ **Bảo mật**
  (kiểm tra máy khác qua mạng) – đây là nhìn từ bên trong máy này.
- **Hoạt động mạng › Mức dùng dữ liệu** (PRO) – mỗi ứng dụng đã dùng bao nhiêu dữ liệu: *Hôm nay* · *7 ngày* · *30 ngày* ·
  *Tháng này* · *Tháng trước*, lọc theo mạng (card), biểu đồ theo ngày, bảng theo ứng dụng, **Xuất CSV**. tNetKit tự ghi khi app
  (hoặc biểu tượng ở khay) đang chạy – sổ `netusage/YYYY-MM.tsv` (ngày · ứng dụng · mạng · byte gửi · byte nhận; chỉ tên và số byte,
  giữ 13 tháng). Bật / tắt và **cảnh báo** (ứng dụng dùng quá *N* Mbps liên tục *M* phút · ứng dụng lần đầu ra mạng – lần chạy đầu chỉ
  ghi nhận, không báo) ở **Cài đặt › Cảnh báo & lịch quét › Hoạt động mạng của máy này**. Agent máy trạm (mục 20) cũng báo
  10 ứng dụng dùng mạng nhiều nhất kể từ lần báo trước (chỉ tên + số byte, không có địa chỉ đích; `TNK_NO_NETAPPS=1` tắt).
- **Chia sẻ** – thư mục chia sẻ của máy và quyền (cảnh báo *Everyone – Full*), ổ mạng đã ánh xạ, SMBv1 / ký số / mã hóa SMB,
  khám phá mạng theo hồ sơ. Nút bật tìm thiết bị & chia sẻ, **Ai đang mở tệp chia sẻ?** mở tFolderAudit › Ổ đĩa & chia sẻ
  (phiên kết nối và tệp đang mở – phần quản lý thư mục do tFolderAudit làm). **Mở bằng tFolderAudit** (nút hoặc
  chuột phải): quét chia sẻ đang chọn ở thẻ Phân quyền / File lớn nhất (mục 20).
- **Nguồn & đánh thức › Hẹn giờ** – cho máy **ngủ đông** (*Hibernate* – lưu phiên ra ổ, mất điện vẫn còn) hoặc **ngủ** (*Sleep*)
  rồi **tự bật lại đúng giờ** (*wake timer*). **Thêm hẹn giờ…**: giờ dậy, tuỳ chọn tự ngủ lúc mấy giờ, một lần hoặc lặp lại (hằng ngày ·
  Thứ Hai – Thứ Sáu · cuối tuần – lặp lại là PRO), dậy xong mở tNetKit. **Ngủ ngay, dậy lúc…** cho máy ngủ sau 15 giây đếm ngược (bấm
  *Bật / tắt* để huỷ). Windows: tNetKit tạo tác vụ Task Scheduler `\tinsoftware\tNetKit-wake-<id>` có *Wake the computer to run this
  task* (+ `tNetKit-sleep-<id>` lúc đi ngủ) – **không cần quyền quản trị, tắt tNetKit vẫn chạy**. Linux / macOS: chỉ *Ngủ ngay, dậy lúc…*
  (`rtcwake` / `pmset`, cần quyền quản trị). Máy đã **Tắt hẳn** thì không tự bật được – dùng Wake-on-LAN từ máy khác (Công cụ ›
  Wake-on-LAN, có lịch) hoặc *Power On By RTC* trong BIOS.
- **Nguồn & đánh thức › Kiểm tra & Wake-on-LAN** – máy có đủ điều kiện không: ngủ đông có bật, *Allow wake timers* khi cắm sạc / chạy pin
  (nhiều laptop tắt khi chạy pin), đồng hồ hệ thống (RTC) đánh thức được tới trạng thái nào, Modern Standby, đang chạy pin, BitLocker đòi
  PIN lúc khởi động (dậy từ ngủ đông sẽ đứng chờ PIN). Phần Wake-on-LAN cho **máy này**: card có dây, *Wake on Magic Packet*, *Wake on
  pattern match* (nên tắt – hay làm máy tự bật), card được phép đánh thức máy, *Fast Startup* (nên tắt để nhận WoL khi đã Tắt máy), nhắc
  bật WoL trong BIOS. Dòng *sửa được* có nút **Sửa** (hiện đúng lệnh rồi mới xin quyền quản trị).
- **Nguồn & đánh thức › Ai đánh thức máy?** – lần dậy gần đây và **nguồn đánh thức** (nhật ký Power-Troubleshooter), thiết bị được phép
  đánh thức máy (chuột, bàn phím, card mạng – **Không cho thiết bị này đánh thức…**), hẹn giờ đánh thức đang có (`powercfg /waketimers`,
  cần quyền quản trị – hay gặp Windows Update *UpdateOrchestrator*).
- **Card mạng › Cấu hình IP** – hồ sơ IP: lưu nhiều cấu hình IP (công ty, nhà, thiết bị cần IP tĩnh) rồi áp dụng nhanh, cũng có tự hoàn tác.
- **Card mạng › Driver** – phiên bản driver card mạng, lỗi thiết bị, link trang hãng; **Tìm trên Windows Update**, **Cài bản đã chọn**,
  **Quét lại phần cứng**. Thứ tự nên làm: Windows Update → trang hãng máy → trang hãng chip; không tải driver từ trang lạ.

> Các thao tác thay đổi hiện chạy bằng PowerShell trên Windows 10+; trên Linux dùng `nmcli` / `ip` khi có. Bản mẫu
> (`TNK_DEMO=1`) chỉ hiện, không chạy lệnh nào.

## 19. Nhật ký thiết bị (syslog / SNMP trap)

**Thẻ Giám sát › Nhật ký thiết bị** biến máy này thành **bộ nhận nhật ký tập trung**: router, switch, tường lửa, NAS, UPS, máy in,
điểm phát Wi-Fi… gửi **syslog** (RFC 5424 / RFC 3164, UDP hoặc TCP) và **SNMP trap** (v1, v2c, v3, cả *inform*) về IP máy này.
tNetKit phân loại từng sự kiện, gợi ý **cách xử lý** và gửi cảnh báo qua kênh đã cài ở mục 14.

**Bắt đầu**

1. Bấm **Cài đặt…** – chọn cổng nhận. Cổng chuẩn: syslog **514**, SNMP trap **162** (mặc định trên Windows). Trên Linux / macOS
   cổng dưới 1024 cần quyền root nên mặc định là **1514 / 1162** – khi cấu hình thiết bị nhớ điền đúng cổng này.
2. **Nguồn được phép:** để trống = mọi IP nội bộ; hoặc liệt kê dải / IP (`192.168.1.0/24, 10.0.0.1-10.0.0.50`). Gói từ địa chỉ
   khác bị bỏ, không lưu. Mỗi nguồn tối đa 300 gói / giây (chống ngập).
3. **SNMP:** điền **community** v1 / v2c được chấp nhận (nên đặt chuỗi riêng, không dùng `public`) và/hoặc **người dùng SNMPv3**
   (khuyên dùng), mỗi dòng `tên;SHA|SHA-256;mật khẩu xác thực;AES|none;mật khẩu mã hoá` – mật khẩu từ 8 ký tự. Hỗ trợ
   HMAC-SHA-96, HMAC-SHA-256 và AES-128; **không** hỗ trợ MD5 / DES (đã lỗi thời). Gói sai community, sai mật khẩu, phát lại
   đều bị từ chối và ghi lại dòng *Bị từ chối* để bạn biết.
4. Bấm **BẬT NHẬN**. Trên Windows bấm **Mở cổng tường lửa** (xin quyền quản trị một lần, chỉ mở cho mạng Domain / Riêng tư và
   chỉ cho chương trình tNetKit).
5. Trên từng thiết bị, khai báo máy chủ syslog / trap receiver là **IP máy này** và cổng ở bước 1 (VD Cisco: `logging host
   192.168.1.50 transport udp port 514`, `snmp-server host 192.168.1.50 version 2c <community>`).
6. Bấm **Gửi thử** để tự gửi một dòng syslog và một trap tới chính máy này – thấy dòng *Tin thử từ tNetKit* là bộ nhận đã chạy.

**Danh sách sự kiện:** thời gian, thiết bị (tên đặt trong Kho thiết bị nếu có), loại, mức (*severity* syslog 0–7), quy tắc,
nội dung. Lọc theo chữ / IP, mức và loại. Chọn một dòng để xem chi tiết và **Cách xử lý**. Nút ☰: mở thư mục nhật ký, xuất CSV
phần đang lọc, sao chép, đọc lại 7 ngày.

**Quy tắc có sẵn** (theo OID chuẩn của trap và từ khoá phổ biến của các hãng): lỗi mức nghiêm trọng, cổng *link down* / *link up*,
thiết bị khởi động lại, đăng nhập thất bại, sai community / xác thực SNMP, phần cứng (nguồn, quạt, nhiệt độ), vòng lặp / bão
broadcast / MAC flapping, Spanning Tree thay đổi, trùng IP, DHCP cạn địa chỉ, cấu hình thay đổi, VPN rớt, mất láng giềng BGP / OSPF,
UPS chạy pin, ổ đĩa / RAID lỗi. Trong **Cài đặt…** thêm **từ khoá cảnh báo** của riêng bạn (mỗi dòng một từ, `/biểu thức/` = regex)
hoặc danh sách **bỏ qua** (vẫn lưu, không cảnh báo).

**Cảnh báo:** bật *Gửi cảnh báo qua kênh đã cài*, chọn mức (*Chú ý trở lên* hoặc *Chỉ Nghiêm trọng*) và thời gian **chống lặp**
(cùng thiết bị, cùng quy tắc, cùng nội dung chỉ báo một lần trong N phút). Nhiều sự kiện gần nhau được gộp vào một tin.

**Lưu trữ:** mỗi ngày một tệp `logs/devlog-YYYY-MM-DD.jsonl` trong thư mục dữ liệu, giữ N ngày và tối đa M MB (Cài đặt…).
Nhật ký **chỉ ở trên máy này**, không gửi đi đâu ngoài tin cảnh báo bạn tự cài. Bật / tắt bộ nhận và đổi cài đặt được ghi `audit.log`.
Bộ nhận chạy khi app mở (kể cả thu nhỏ xuống khay); muốn chạy liên tục dùng `--agent` hoặc `--logserver` (bản dòng lệnh).

> Chưa hỗ trợ: syslog qua TLS (cổng 6514), SNMPv3 MD5 / DES, xác nhận *inform* v3. Bộ nhận chỉ **nghe**, không hỏi ngược thiết bị.

## 20. Máy trạm (agent kiểm kê)

**Thẻ Kho thiết bị › Máy trạm (agent)** dành cho quản trị miền / IT nội bộ: cài **agent** (dịch vụ nhỏ chạy ngầm) lên các máy
Windows / Linux, mỗi máy tự gửi **kiểm kê** về một máy chạy tNetKit (**máy nhận**). Không cần mở cổng trên máy trạm, không cần
tài khoản quản trị miền để đọc từ xa.

**Agent gửi gì:** tên máy, miền / nhóm, người đang đăng nhập, hãng / model / số sê-ri, CPU, RAM, BIOS, hệ điều hành & bản dựng,
ổ đĩa (dung lượng, còn trống), card mạng (IP, MAC), phần mềm đã cài (tên, phiên bản, hãng), bản vá đã cài, diệt virus, tường lửa,
BitLocker, UAC, Remote Desktop, SMBv1, chờ khởi động lại, nhóm quản trị máy, tài khoản cục bộ, thư mục chia sẻ, **sức khoẻ ổ cứng
(S.M.A.R.T.)** – chỉ đọc, cùng cách đánh giá với tFolderAudit › Sức khoẻ ổ cứng (Windows: agent chạy dịch vụ nên đọc được;
Linux: cần gói smartmontools, chạy root).
Agent **không** thu phím gõ, ảnh màn hình, nội dung tệp, lịch sử duyệt web hay mật khẩu. **Thông báo cho nhân viên** trước khi
triển khai (Nghị định 13/2023/NĐ-CP, GDPR) – xem trước đúng nội dung sẽ gửi: `tNetKit-cli --inv-collect`.

**Bảo mật:** mỗi máy nhận có một **mã đăng ký**. Agent nén báo cáo, mã hoá AES-128 và ký HMAC-SHA256 bằng khoá sinh từ mã này;
máy nhận từ chối gói sai mã / sai chữ ký (401), lệch giờ quá 15 phút hoặc gửi lại gói cũ (409), nguồn ngoài danh sách được phép
(403), quá 20 lần / phút / IP (429). Kênh là HTTP (cổng mặc định **8770**) với mã hoá ở tầng ứng dụng – nội dung không đọc được
trên đường truyền, nhưng nên đặt máy nhận trong mạng nội bộ / VPN.

**Bật máy nhận**

1. Bấm **Cài đặt…** – cổng, địa chỉ nghe, **nguồn được phép** (trống = mọi IP nội bộ), xem / sao chép / **tạo mã mới** (mã mới
   làm mọi agent cũ bị từ chối cho tới khi cài lại).
2. Bấm **BẬT NHẬN**. Trên Windows bấm **Mở cổng tường lửa** (xin quyền quản trị một lần, chỉ mạng Domain / Riêng tư).
3. Máy nhận chạy khi app mở (kể cả thu nhỏ xuống khay). Chạy liên tục trên máy chủ: `tNetKit-cli --collector` hoặc `--agent`
   (khi đã bật trong Cài đặt). Trên NAS / máy chủ Linux có Docker: `docker compose up -d` với `Dockerfile` + `docker-compose.yml`
   kèm mã nguồn (máy nhận + bộ nhận nhật ký, dữ liệu ở `./data`) – Hướng dẫn dòng lệnh mục 5.

**Cài agent – bấm Bộ cài agent…**: chọn địa chỉ máy nhận, chi nhánh, chu kỳ gửi (mặc định 240 phút, ±10% để các máy không gửi
cùng lúc). Có sẵn lệnh cài một máy; **LƯU BỘ CÀI** tạo thư mục gồm:

- `install-agent.ps1` / `uninstall-agent.ps1` – cài / gỡ trên một máy (quyền quản trị); chép vào *Program Files\tinsoftware\tNetKit
  Agent*, tạo dịch vụ Windows **tNetKitAgent** (tự khởi động lại khi lỗi), ghi cấu hình vào registry chỉ quản trị viên & SYSTEM đọc.
- `tnetkit-agent.wxs` + `build-msi.cmd` (WiX Toolset 3) / `build-msi.sh` (wixl) → `tNetKit-agent.msi`. Cài im lặng:
  `msiexec /i tNetKit-agent.msi /qn SERVER=192.168.1.10 TOKEN=<mã> SITE=HQ INTERVAL=240`. Nâng cấp MSI không cần nhập lại thông số.
- `gpo\tNetKit.admx` + `en-US`, `vi-VN` – mẫu Group Policy: **Administrative Templates › tinsoftware › tNetKit Agent** (máy nhận,
  mã đăng ký, chi nhánh, chu kỳ). Chính sách GPO được ưu tiên hơn giá trị MSI / tệp `agent.json`.
- `linux/` – `install-agent.sh` + dịch vụ systemd `tnetkit-agent.service`.

**Triển khai cả miền:** tạo MSI → chép ADMX / ADML vào *SYSVOL\…\Policies\PolicyDefinitions* → GPO *Computer Configuration ›
Policies › Software Settings › Software installation* trỏ tới MSI (đường dẫn UNC) → đặt máy nhận / mã / chi nhánh trong Administrative
Templates cho từng OU. Máy trạm nhận MSI ở lần khởi động sau.

> ⚠️ Cài bằng MSI / GPO thì mã đăng ký trong registry người dùng trên máy đó đọc được (install-agent.ps1 khoá quyền đọc) – chỉ dùng
> trong miền tin cậy; nghi lộ mã thì **Tạo mã mới** và cập nhật GPO.

**Danh sách máy trạm:** tên máy, chi nhánh, người dùng, hệ điều hành, IP, báo cáo lần cuối, tình trạng. Lọc theo chữ (cả tên phần
mềm, số sê-ri), chi nhánh, tình trạng. Chọn một máy để xem **tình trạng**, **kiểm kê đầy đủ** và **thay đổi gần đây**.
Nút ☰ (hoặc chuột phải trên danh sách): xuất CSV, sao chép chi tiết, xoá máy khỏi danh sách, mở thư mục dữ liệu (`endpoints/`).

**Dùng cùng tFolderAudit** (app kiểm kê dung lượng & phân quyền thư mục của tinsoftware – https://tinsoftware.net/app/tfolderaudit):
agent Windows báo thư mục chia sẻ SMB (bỏ chia sẻ ẩn có `$`), từ ☰ / chuột phải:

- **Mở chia sẻ máy này bằng tFolderAudit** – quét `\\máy\chia sẻ`, mở thẳng thẻ Phân quyền (nhiều chia sẻ → một cây).
- **Tìm thư mục lớn trên ổ sắp đầy** – máy có ổ dưới ngưỡng % trống: mở `\\máy\C$` ở thẻ File lớn nhất (chia sẻ quản trị cần tài khoản
  quản trị trên máy đó). Cảnh báo ổ đầy cũng nhắc thao tác này.
- **Quét mọi chia sẻ đang hiện** / **Xuất chia sẻ cho tFolderAudit…** (CSV, cột đầu `\\máy\chia sẻ` – lưu thành bộ nguồn quét).

tNetKit tìm tFolderAudit cạnh tNetKit, thư mục `..\tFolderAudit`, menu Explorer *Quét bằng tFolderAudit*, Program Files, PATH hoặc
biến `TNK_TFA`; không thấy thì mời tải hoặc chọn tệp (ghi nhớ). tNetKit chỉ mở tFolderAudit với tham số, không đọc dữ liệu của nó.

**Tình trạng & cảnh báo** (Cài đặt… › Cảnh báo, gửi qua kênh ở mục 14): ổ đĩa trống dưới N% (nghiêm trọng khi dưới 5%), lâu không
cập nhật bản vá (N ngày), chờ khởi động lại, diệt virus tắt / mẫu cũ, tường lửa tắt, UAC tắt, SMBv1 bật, máy xách tay chưa BitLocker,
**ổ cứng Cần chú ý / Nguy hiểm** (S.M.A.R.T.), **mất liên lạc** (không gửi quá N giờ). **Thay đổi** giữa hai lần gửi được ghi `endpoints/changes.jsonl`: thêm / bớt quản trị viên
(thêm quản trị viên = nghiêm trọng), đổi RAM / CPU / model / số sê-ri, đổi hệ điều hành, cài / gỡ phần mềm (chỉ báo khi bật
*Báo cả khi cài / gỡ phần mềm*), máy mới đăng ký.

**Nhiều chi nhánh:** mỗi chi nhánh chạy một máy nhận, trong Cài đặt… điền **Tên chi nhánh**, **Máy nhận trung tâm** và **mã của
trung tâm**. Máy nhận chi nhánh xử lý & cảnh báo tại chỗ rồi chuyển tiếp mọi báo cáo lên trung tâm (mất mạng thì giữ lại trong
`endpoints/outbox/`, gửi lại mỗi phút). Trung tâm thấy mọi máy, lọc theo chi nhánh.

**Xem trên web:** `--serve` có thêm trang **/endpoints** (nhóm theo chi nhánh, chỉ xem) và **/api/endpoints** (JSON); trợ lý AI
đọc qua công cụ MCP `endpoints`. Bật / tắt máy nhận, tạo mã, lưu bộ cài, xoá máy được ghi `audit.log`.


## 21. Bản quyền Pro

tNetKit dùng chung hệ bản quyền tKit với tFolderAudit, tVideoAuto. **Lần chạy đầu tự dùng thử Pro 30 ngày** – không cần đăng ký.
Hết dùng thử, các tính năng PRO khoá lại, phần miễn phí vẫn dùng bình thường, dữ liệu không mất.

**Luôn miễn phí:** quét mạng, kho thiết bị, sơ đồ mạng, mọi công cụ chẩn đoán, Tra MAC, Máy này, kiểm tra bảo mật, nhật ký thiết bị,
lịch sử & so sánh, báo cáo, MCP cho trợ lý AI, bảng điều khiển web xem trên chính máy này (127.0.0.1), máy nhận kiểm kê tới 10 máy
trạm, giám sát kết nối tới 5 mục, bộ cài agent (MSI / GPO).

**Tính năng PRO** (nhãn **· PRO** trên giao diện):

| Tính năng | Bản miễn phí khi khoá |
|---|---|
| Gửi cảnh báo Telegram / email / webhook | Cảnh báo vẫn ghi `alerts.log` và hiện trong app, chỉ không gửi ra ngoài |
| Quét định kỳ tự động (trong app, `--agent --target`) · tự đo lệch giờ định kỳ (mục 35) | Quét / đo tay; `--agent` vẫn chạy giám sát, nhận nhật ký, máy nhận |
| Uptime trên 5 mục | Chỉ kiểm tra 5 mục đầu; không thêm mục mới |
| Máy nhận kiểm kê trên 10 máy trạm | Máy đã có vẫn cập nhật; máy mới bị từ chối (agent báo *cần kích hoạt Pro trên máy nhận*) |
| Nhiều chi nhánh (chuyển tiếp lên máy nhận trung tâm) | Không chuyển tiếp; báo cáo vẫn lưu ở chi nhánh |
| Bảng điều khiển web cho máy khác trong mạng (`--serve --bind`) | Chỉ xem trên chính máy này |
| Báo cáo sạch (không ghi tên, logo tNetKit – mục 10, `--clean`) | Báo cáo vẫn xuất đầy đủ, có tên tNetKit ở đầu và chân trang |
| Đo chất lượng đường truyền trên 1 giờ / liên tục (mục 22) | Đo tay tới 1 giờ |
| Đọc mọi switch một lượt & nối dây theo nhiều switch trên sơ đồ (mục 23) | Đọc từng switch, tra một thiết bị, nối dây theo 1 switch |
| Quản lý địa chỉ IP nhiều mạng / chi nhánh (mục 24) | Một mạng |
| Hồ sơ mạng bàn giao (mục 26, `--handover`) | Báo cáo HTML thường |
| Theo dõi hạn dùng trên 10 mục (mục 28) | Theo dõi 10 mục đầu; không thêm mục mới |
| Lưu lượng nhiều thiết bị gửi + lưu tổng hợp từng giờ (mục 31) | Nhận từ 1 thiết bị gửi, xem trực tiếp |
| Sao lưu cấu hình trên 3 thiết bị (mục 33) | Thiết bị đã có vẫn nhận bản mới; thiết bị thứ 4 bị từ chối |
| Mức dùng dữ liệu theo ứng dụng (lịch sử) & cảnh báo hoạt động mạng (mục 18, `--net-usage`, `--net-apps --record`) | Xem băng thông theo ứng dụng thời gian thực; không ghi sổ, không cảnh báo |
| Hẹn giờ ngủ / dậy lặp lại & lịch Wake-on-LAN (mục 18, `--power-add --days`, `--wol-schedule-add`) | Hẹn giờ một lần; gửi Wake-on-LAN bằng tay |
| Đo tốc độ Internet theo lịch & cảnh báo dưới gói cước (mục 36, `--speed-schedule`, `--speed-run-due`) | Đo tay, xem lịch sử, xuất báo cáo |
| Đối chiếu lỗ hổng mọi thiết bị một lượt, tự kiểm tra hằng ngày & cảnh báo CVE KEV mới (mục 37, `--cve-all`, `--cve-auto`) | Tra từng thiết bị |

**Kích hoạt:** **Giới thiệu › Kích hoạt Pro** (hoặc Cài đặt › Bản quyền & cập nhật › Kích hoạt Pro…; **Mua bản quyền** mở trang gói & giá):

- **Mã ngắn** `TNK-XXXX-XXXX-XXXX-XXXX` → **Kích hoạt** (cần Internet; máy chủ đếm số máy theo gói đã mua).
- **Mã dài** `TNK1-…` hoặc **Mở file .lic…** – kích hoạt không cần mạng.
- Máy không vào được Internet: bấm dòng *Máy không vào được Internet?* để mở trang kích hoạt (kèm mã máy) trên máy khác, nhận mã dài /
  file .lic rồi mang sang. **Chép mã máy** để gửi khi cần hỗ trợ.
- **Gỡ mã khỏi máy này** – mã online được trả lại một chỗ máy để dùng cho máy khác.
- **Mua / gia hạn Pro** mở trang mua trên tinsoftware.net. Gói theo năm hết hạn thì tính năng PRO khoá lại; gói vĩnh viễn dùng mãi,
  được cập nhật bản mới tới ngày ghi trên mã.

Dòng lệnh: `--license` (tình trạng, mã thoát 2 khi khoá) · `--activate <mã | file.lic>` · `--deactivate`. Lệnh cần tính năng PRO
khi đang khoá trả **mã thoát 4**. Kích hoạt / gỡ mã được ghi `audit.log`. Mã lưu ở `license.lic` trong thư mục dữ liệu (biến môi trường
`TNK_LICENSE` = mã hoặc đường dẫn file – tiện cho máy chủ).

## 22. Đường truyền

**Thẻ Giám sát › Đường truyền** (đo chất lượng đường truyền) trả lời câu hỏi hay gặp nhất: *mạng chập chờn là do trong nhà hay do nhà mạng?*
tNetKit đo **cùng lúc ba chặng**, mỗi giây một lần:

| Chặng | Đích tự tìm | Lỗi ở chặng này nghĩa là |
|---|---|---|
| **Mạng nội bộ** | router (gateway) của máy này | Wi-Fi yếu / trùng kênh, cáp, cổng switch, router quá tải |
| **Đường truy nhập nhà mạng** | hop đầu tiên của nhà mạng (tìm bằng traceroute) | modem / ONT, dây quang, đường truy nhập |
| **Internet** | 1.1.1.1 | tuyến quốc tế, máy đích |

1. Để trống ô đích = tự tìm; muốn đo tới máy khác thì gõ IP, hoặc `IP:cổng` để đo bằng thời gian bắt tay TCP (khi đích chặn ping).
2. Chọn **thời gian đo** (1 phút – 24 giờ, hoặc *Liên tục* chạy nền) → **BẮT ĐẦU ĐO**. Nên đo đúng lúc mạng đang chập chờn.
3. **Dòng thời gian**: mỗi ô một khoảng thời gian, màu xanh tốt · vàng trung bình · cam kém · đỏ mất kết nối · xám không đo.
   Bảng **Sự cố** ghi từng lần gián đoạn / trễ tăng vọt, thời điểm, kéo dài bao lâu và **khoanh vùng** ở chặng nào.
4. Khung **Khoanh vùng – nên làm** đưa kết luận: lỗi trong mạng nội bộ, ở đường nhà mạng, hay phía Internet – kèm việc cần làm.

Số đo theo chuẩn: **độ trễ** trung bình / nhỏ nhất / lớn nhất / P95, **jitter** theo RFC 3550, **mất gói** %. Ngưỡng tham khảo
ITU-T G.114 (thoại ≤ 150 ms một chiều). Hop nhà mạng đôi khi *không trả lời ping* trong khi Internet vẫn tốt – đó là router nhà mạng
giới hạn ICMP, **không** tính là lỗi.

**Xuất báo cáo…** tạo trang HTML in được (ba chặng, dòng thời gian, sự cố) – gửi kèm khi báo tổng đài nhà mạng. Kết quả tự lưu
JSON trong thư mục `linequal/`; **Mở kết quả đã lưu…** để xem lại. Ở thẻ Máy này có lối tắt **Đo dài hạn…**.
Đo tay tới 1 giờ miễn phí; đo dài hơn / liên tục nhiều ngày là **PRO**.

Dòng lệnh: `--line-quality [--duration 60] [--lan <ip>] [--isp <ip>] [--internet <ip[:cổng]>] [--label x] [--json] [--report f.html]`.

## 23. Switch & cổng

**Thẻ Kho thiết bị › Switch & cổng** trả lời *thiết bị này cắm vào cổng nào của switch nào* – không cần lần dây.
tNetKit đọc switch qua **SNMP v2c chỉ đọc**: danh sách cổng (tên, mô tả, trạng thái, tốc độ), **bảng MAC từng cổng** (FDB / bridge
MIB) và **hàng xóm LLDP**.

1. Trên switch bật SNMP v2c **chỉ đọc** (read-only community), bật LLDP nếu có.
2. Nhập community ở **Cài đặt › Quét** (dùng chung) hoặc riêng từng switch khi **Thêm switch…** (IP quản trị của switch).
   tNetKit **không đoán** community.
3. Bấm **Đọc switch** – bảng cổng hiện thiết bị trên từng cổng (tên trong Kho thiết bị, IP, nhà sản xuất).

**Vai trò cổng:** *Cổng truy nhập (access)* = một thiết bị cắm trực tiếp; *Cổng nối lên (uplink / trunk)* = thấy nhiều MAC hoặc có
switch hàng xóm qua LLDP – thiết bị phía sau nằm ở switch khác. Vị trí tìm được hiện ở cột **Cổng switch** của bảng kết quả và
dòng **Vị trí kết nối** trong khung Chi tiết thiết bị.

**Sơ đồ theo cổng switch:** mỗi lần **Cập nhật từ lần quét** / **Vẽ lại** ở thẻ Sơ đồ mạng, tNetKit tự dùng dữ liệu switch đã đọc
(nút **Nối dây trên sơ đồ** làm ngay): Router → mạng con → **switch** → thiết bị cắm từng cổng (nhãn dây = tên cổng), switch nối
nhau theo LLDP. **Cổng nối lên có nhiều MAC mà không có LLDP** → vẽ nút **Switch · <tên cổng>** (switch không quản lý hoặc chưa đọc
SNMP, VD switch tầng) và treo các thiết bị phía sau dưới nút đó. Một switch luôn **miễn phí**; đọc mọi switch một lượt và nối dây
theo nhiều switch là **PRO**.

**Router / tường lửa:** thiết bị không có bảng MAC của switch (BRIDGE-MIB) được nhận là **Router** – tNetKit đọc bảng ARP
(IP-MIB) để biết thiết bị thấy qua cổng nào; router không dùng để nối dây trên sơ đồ (ARP là lớp 3, không phải dây cắm).

**Không đọc được?** tNetKit hỏi 2 lần (chờ tối đa 3 giây) và báo đúng nguyên nhân:
- *Thiết bị báo cổng UDP 161 đóng* – SNMP chưa bật, hoặc chỉ bật trên mạng / VLAN khác.
- *Không trả lời (im lặng)* – sai community, thiết bị **chỉ cho một số IP quản lý** (VD DrayTek: *Manager Host IP* / *Default
  Host IP/Mask*, *Access Control*; Cisco: ACL của community), tắt SNMP v2c, hoặc tường lửa chặn UDP 161. Hãy thêm IP / dải của
  máy chạy tNetKit vào danh sách được phép.
- Nên đổi community mặc định `public`, **xoá / tắt community ghi** (*Set / private*) và tắt SNMPv1 – tNetKit chỉ cần đọc.

Dòng lệnh: `--switch-ports <ip switch> [--community x]` · `--switch-ports --mac <MAC>` (thiết bị cắm cổng nào) ·
`--add <ip>` / `--del <ip>` · `--all` (PRO) · `--json`.

**Sức khoẻ cổng & PoE.** Mỗi lần **Đọc switch**, tNetKit đọc thêm bộ đếm lỗi (vẫn SNMP chỉ đọc) và so với lần đọc trước
(`swhealth.json`): cột **Sức khoẻ** (*Tốt* xanh · chú ý cam · nghiêm trọng đỏ · *(i)* = thông tin) và **PoE** (*Cấp · class n* ·
*Lỗi* · *Tắt*) trong bảng cổng; khung **Vấn đề** bên dưới ghi từng vấn đề kèm **nguyên nhân, cách xử lý và căn cứ**. Trang tự đọc
lại sau mỗi **15 phút** khi app đang mở (một switch miễn phí; mọi switch là PRO như *Đọc mọi switch*).

| Kiểm tra | Nguồn (MIB) | Ngưỡng / căn cứ |
|---|---|---|
| Lỗi CRC / FCS, lỗi nhận tăng giữa 2 lần đọc | EtherLike-MIB (RFC 3635) `dot3StatsFCSErrors` + `AlignmentErrors`; không có thì IF-MIB (RFC 2863) `ifInErrors` | ≥ 10 lỗi **và** tỉ lệ ≥ 10⁻⁶ số khung = **chú ý** (IEEE 802.3 yêu cầu tỉ lệ lỗi bit ≤ 10⁻¹⁰ ≈ 1 khung 1518 byte lỗi / 800 000 khung); ≥ 0,1 % = **nghiêm trọng** (mất gói từ mức này làm thông lượng TCP giảm rõ – Mathis 1997) |
| Va chạm muộn tăng | `dot3StatsLateCollisions` | có tăng = **nghiêm trọng** – không thể xảy ra trên đường song công toàn phần: lệch song công hoặc cáp quá dài |
| Bán song công | `dot3StatsDuplexStatus` = half | **chú ý** – thường do đầu kia ép tốc độ (tự thương lượng chỉ dò được tốc độ, không dò được song công → half) |
| Tốc độ thấp bất thường | `ifHighSpeed` ≤ 100 Mb/s trên cổng gigabit | vừa chạy ≥ 1 Gb/s nay tụt = **chú ý** (1000BASE-T cần đủ 4 đôi dây, 100BASE-TX chỉ 2 → đứt / tiếp xúc kém một đôi); luôn 100 Mb/s = thông tin (thiết bị chỉ hỗ trợ 100 Mb/s?) |
| Cổng nhảy | `ifLastChange` đổi giữa 2 lần đọc | 1–2 lần / 24 giờ = **chú ý**, ≥ 3 = **nghiêm trọng** (nhiều lần đổi giữa 2 lần đọc chỉ thấy 1) |
| Lỗi gửi / gói bị bỏ | `ifOutErrors` · `ifInDiscards` | lỗi gửi ≥ 10 = chú ý; gói bỏ ≥ 0,1 % = thông tin (nghẽn / VLAN / storm-control – không phải lỗi cáp) |
| PoE từng cổng | POWER-ETHERNET-MIB (RFC 3621) `pethPsePortDetectionStatus` · `PowerClassifications` | *fault* / *otherFault* = **nghiêm trọng** |
| Ngân sách PoE | `pethMainPsePower` · `ConsumptionPower` · `UsageThreshold` | dùng ≥ ngưỡng của thiết bị (không đặt thì **90 %**) = chú ý, ≥ 100 % = nghiêm trọng |

Lần đọc đầu chỉ có bộ đếm tích luỹ (thông tin) – đọc lại để biết lỗi **có đang tăng**. Switch không có EtherLike-MIB / PoE thì phần
đó ẩn. Vấn đề mức chú ý trở lên tạo cảnh báo **Sức khoẻ cổng switch** (mục 14 – gửi ra ngoài là PRO như mọi cảnh báo) – chỉ báo lại khi
tập vấn đề đổi. Hồ sơ mạng bàn giao có bảng vấn đề của lần đọc gần nhất. Extension trình duyệt: chọn IP switch (hoặc đang mở trang
quản trị switch) → *Sức khoẻ cổng switch* (đọc kết quả đã lưu, không hỏi switch).

Dòng lệnh: `--switch-health <ip switch> [--community x] [--interval giây]` (đọc 2 lần cách N giây để thấy ngay lỗi tăng) ·
`--switch-health` (kết quả đã lưu) · `--all` (PRO) · `--json` · `--alert`; mã thoát 6 = có vấn đề. MCP: `switch_health`.

## 24. Địa chỉ IP

**Thẻ Kho thiết bị › Địa chỉ IP** là bảng quản lý địa chỉ (**IPAM**) cho từng mạng: mỗi ô một địa chỉ, màu theo trạng thái –
**Đang dùng** · **Offline (đã biết)** · **Vùng cấp phát DHCP** · **Giữ chỗ** · **Trống** · **Xung đột IP** · địa chỉ mạng / broadcast.
Dữ liệu lấy từ lần quét hiện tại + kho thiết bị + lịch sử quét, không cần nhập tay từng IP.

- **Thêm mạng…** – CIDR (VD `192.168.1.0/24`) + tên gợi nhớ. Mạng đầu tiên miễn phí; quản lý **nhiều mạng / chi nhánh** là **PRO**.
- **Vùng DHCP…** – khoảng địa chỉ router / máy chủ DHCP tự cấp (*DHCP scope / pool*), xem trong trang quản trị router.
- **Giữ chỗ…** – đánh dấu IP dành cho thiết bị sắp lắp / IP tĩnh, kèm ghi chú (xanh lá – dữ liệu của bạn). Khác *đặt trước*
  (DHCP reservation) trên router: giữ chỗ ở đây chỉ là ghi chú của tNetKit, không đổi cấu hình router.
- **Xung đột IP** – cùng một IP nhưng thấy MAC khác nhau qua các lần quét: hai máy đặt trùng IP tĩnh, hoặc IP tĩnh nằm trong vùng
  DHCP. Đổi IP một máy rồi giữ chỗ IP đó.
- **TÌM IP TRỐNG** – đề xuất IP chưa ai dùng, ngoài vùng DHCP, chưa giữ chỗ, chưa từng thấy; **thử lại bằng ping + ARP** trước khi
  đề xuất, chọn xong thì chép vào bộ nhớ tạm. Cũng có ở chuột phải thiết bị (*Tìm IP trống cạnh thiết bị này*) và nút
  **Chọn IP trống…** trong hộp Đặt IP / DNS (thẻ Máy này).

Dòng lệnh: `--ip-plan [<CIDR>]` (bảng tóm tắt) · `--free [5] [--near <ip>]` · `--dhcp <từ-đến>` · `--reserve <ip> --note x` ·
`--unreserve <ip>` · `--name x`.

## 25. Wi-Fi

**Thẻ Máy này › Wi-Fi › Xung quanh** đọc các mạng Wi-Fi xung quanh qua card Wi-Fi của máy này (khảo sát **thụ động** – chỉ nghe, không kết nối,
không cần quyền quản trị): SSID, BSSID, **kênh**, **băng tần** 2.4 / 5 / 6 GHz, **độ rộng kênh**, **tín hiệu dBm**, bảo mật.

- **Biểu đồ kênh**: mỗi điểm phát là một hình thang chiếm đúng dải tần; đường gạch **-67 dBm** là mức đủ cho gọi video.
- **Phân tích** tự đưa phát hiện và cách sửa: mạng **cùng kênh** (co-channel – phải chia lượt phát, giảm tốc độ), **chồng lấn
  một phần** (adjacent – nhiễu nặng hơn; ở 2.4 GHz chỉ dùng kênh **1, 6, 11**), 40 MHz ở 2.4 GHz, tín hiệu yếu (dưới -72 dBm),
  mạng mở / WEP / WPA-TKIP, chỉ phát 2.4 GHz, mạng ẩn tên – kèm **kênh ít nhiễu nhất** lúc này.
- **Khảo sát theo phòng**: mang laptop tới từng phòng, bấm **Ghi phòng này…** – tNetKit lưu tín hiệu mạng đang kết nối tại đó và
  xếp loại Tốt / Khá / Yếu / Rất yếu. Bảng phòng giúp quyết định đặt thêm điểm phát ở đâu.

Windows đọc qua WLAN API (dịch vụ *WLAN AutoConfig*), Linux qua `nmcli` (dBm ước tính từ % tín hiệu, có dấu ~). Bản macOS chưa đọc được.
Dòng lệnh: `--wifi [--json] [--room <tên phòng>] [--survey-clear]`.

## 26. In nhãn & hồ sơ bàn giao

**In nhãn** (nút **In nhãn…** ở Kho thiết bị, chuột phải thiết bị ở bảng kết quả hoặc trên sơ đồ):

- **Nhãn thiết bị** – tên (tên bạn đặt trong kho), IP, MAC, nhà sản xuất, cổng switch (mục 23), **mã tài sản** (asset tag, VD
  `TS-0001`) và **mã QR** chứa các thông tin đó – quét bằng điện thoại là biết thiết bị.
- **Nhãn cáp & cổng (TIA-606)** – mã cáp = *vị trí – tủ – patch panel – cổng* (VD `T2-R1-PP1-07`), in 2 nhãn mỗi cáp
  (**Đầu A** ở patch panel, **Đầu B** ở ổ mạng / thiết bị) để tra ngược từ ổ mạng về tủ.
- **Khổ nhãn**: cuộn 62 × 29 mm (máy in nhãn), tờ A4 3 × 8 nhãn 70 × 37 mm, nhãn quấn cáp 38 × 25 mm.
  **LƯU & IN** tạo trang HTML, in từ trình duyệt với tỉ lệ 100%, không lề, tắt đầu / chân trang.

**Hồ sơ mạng bàn giao · PRO** – định dạng mới trong hộp **Xuất báo cáo** (mục 10): một tài liệu cho người tiếp quản mạng gồm
mọi phần của báo cáo + **cấu trúc mạng** (NAT, VPN, đường ra Internet – mục 17), **địa chỉ IP** (vùng DHCP, giữ chỗ, xung đột),
**switch & cổng**, **Wi-Fi** + khảo sát theo phòng, **chất lượng đường truyền** lần đo gần nhất, **lịch sử quét** và bảng
**Thông tin cần bàn giao** để điền tay (nhà mạng, IP công cộng, trang quản trị, bản sao lưu cấu hình, bản quyền, người giao / nhận).
Hồ sơ **không chứa mật khẩu** – chỉ ghi *(trình quản lý mật khẩu)* ở những dòng cần tài khoản.

Dòng lệnh: `--labels --out f.html [--sheet tape|a4|wrap] [--tag TS-] [--no-qr] [--ip a,b] [--cable R1-PP1 --range 1-24 [--site T2]
[--one-end]] [--clean]` · `--handover f.html [--target <dải>] [--title x] [--org x] [--author x] [--clean]` (PRO).

## 27. Wi-Fi đã lưu

**Thẻ Máy này › Wi-Fi › Đã lưu** liệt kê các mạng Wi-Fi **máy này** đã từng kết nối (hồ sơ Wi-Fi của Windows / NetworkManager):
tên mạng, kiểu bảo mật (WPA3 / WPA2-Personal, 802.1X doanh nghiệp, mở, WEP), tự kết nối, mạng ẩn, MAC ngẫu nhiên, ngày lưu,
**lần cuối kết nối**, số lần và tổng thời gian kết nối (Windows đọc nhật ký *WLAN-AutoConfig*), kèm **đánh giá an toàn**
(mạng mở / WEP / WPA-TKIP, mạng mở tự kết nối…).

- **Hiện mật khẩu** / **Chép mật khẩu** – mật khẩu che sẵn, hiện xong **tự che lại sau 30 giây**, khay nhớ tự xoá sau 30 giây.
  Hồ sơ dùng chung mọi người dùng trên Windows có thể cần quyền quản trị (hỏi UAC từng lần – hoặc bấm **Chạy quyền quản trị**
  trên thanh đầu để khỏi hỏi lại). Không đọc được thì hộp thoại báo rõ lý do (VD mạng 802.1X đăng nhập bằng tài khoản không có
  khoá dùng chung). Mật khẩu **không bao giờ** ghi vào
  `audit.log`, JSON, báo cáo, dòng lệnh hay MCP.
- **In thẻ Wi-Fi…** – thẻ Wi-Fi cho khách: tên mạng, mật khẩu và **mã QR** (chuẩn `WIFI:T:WPA;S:…;P:…;;` – camera điện thoại
  quét là vào mạng). Khổ thẻ, thẻ dựng bàn (gấp đôi) hoặc A4; tuỳ chọn báo cáo sạch (PRO).
- **Quên mạng** – xoá hồ sơ khỏi máy (qua hộp xác nhận, hiện đúng lệnh `netsh wlan delete profile` / `nmcli connection delete`).

Dòng lệnh: `--wifi-profiles [--json]` (không in mật khẩu) · `--wifi-card <tên mạng> --out thẻ.html [--kind card|tent|a4]`.

## 28. Hạn dùng

**Thẻ Giám sát › Hạn dùng** nhắc trước khi thứ gì đó hết hạn:

- **THÊM** – chỉ một ô **Tên miền / địa chỉ**; tNetKit **tự đọc ngày hết hạn**, không phải gõ ngày. VD nhập `vpn.example.com` →
  tạo 2 mục: **chứng chỉ TLS** của `vpn.example.com` (bắt tay TLS, đọc ngày hết hạn, nơi cấp) và **đăng ký tên miền**
  `example.com` (RDAP – RFC 9083). Nhập IP (`192.168.1.20:8443`) thì chỉ có chứng chỉ. Tên miền `.vn` chưa có RDAP công khai →
  thêm bằng **Nhập tay…**.
- **Nhập tay…** – bảo hành thiết bị, giấy phép phần mềm, thuê bao Internet / hosting, tên miền `.vn`… (tự nhập ngày).
- **Từ lần quét** thêm chứng chỉ của mọi thiết bị mở cổng 443 / 8443.
- Nút **Xem chi tiết** (kính lúp) mở **Công cụ › SSL/TLS** hoặc **WHOIS** cho mục đang chọn; ngược lại, ở hai công cụ đó bấm
  **Theo dõi hạn dùng** để thêm ngay vào trang này.

Trạng thái: còn hạn · sắp hết (trong số ngày cảnh báo, mặc định 30) · gấp (≤ 7 ngày) · đã hết hạn. App tự kiểm tra lại mỗi 12 giờ
khi đang mở và tạo cảnh báo (gửi ra ngoài theo mục 14). **Xuất lịch .ics** (iCalendar RFC 5545) mở bằng tVietCalendar, Google
Calendar, Outlook – có nhắc trước. Bản miễn phí theo dõi tới **10 mục**, nhiều hơn là PRO.

Dòng lệnh: `--expiry [--check] [--json] [--warn 30] [--ics f.ics] [--alert]` · `--add <tên miền|địa chỉ>` (chứng chỉ + tên miền) · `--add-tls <máy[:cổng]>` · `--add-domain <tên miền>` ·
`--add-manual <tên> --date <dd/mm/yyyy>` · `--del <id>`. `--check` trả **mã thoát 6** khi có mục sắp / đã hết hạn.

## 29. Máy in & UPS

**Thẻ Giám sát › Máy in & UPS** đọc tình trạng qua **SNMP chỉ đọc** (community bạn nhập – không đoán, không ghi gì vào thiết bị):

- **Máy in** (Printer MIB, RFC 3805): mức mực / trống / hộp mực thải (thanh %), số trang, lỗi đang có (hết giấy, kẹt giấy, mở nắp…).
- **UPS** (UPS-MIB, RFC 1628; UPS APC đọc thêm PowerNet-MIB): đang chạy điện lưới / **pin** / bypass, % pin, **phút còn lại**,
  tải %, điện áp vào, nhiệt độ, cần thay pin.

**Thêm** (IP, loại, community – để trống dùng community chung ở Cài đặt › Quét) hoặc **Từ lần quét** (máy in và UPS của APC, Eaton,
Vertiv, CyberPower… tìm thấy khi quét). App đọc lại mỗi 10 phút khi đang mở; mực dưới 10 %, kẹt giấy, UPS chạy pin, pin yếu tạo
cảnh báo.

Dòng lệnh: `--device-health [<ip>] [--community x] [--kind printer|ups] [--add] [--del] [--json] [--alert]` – mã thoát 6 khi có lỗi /
cảnh báo, 2 khi không đọc được (sai community, SNMP tắt).

## 30. DHCP & AP lạ

**Thẻ Bảo mật › DHCP & AP lạ** kiểm tra **thụ động** (không gửi gói lạ, không cần quyền quản trị):

- **Máy chủ DHCP lạ** (rogue DHCP) – so máy chủ DHCP đã cấp IP cho máy này với danh sách đã duyệt. Thường do router Wi-Fi cắm nhầm
  cổng LAN, máy ảo bật NAT… làm máy khác nhận sai IP / gateway.
- **Điểm phát Wi-Fi lạ / mạng giả** (evil twin) – điểm phát (BSSID) chưa duyệt phát đúng **tên mạng của bạn**; cùng tên mà bảo mật
  yếu hơn (mở / WEP / WPA) là dấu hiệu nghi mạng giả.

Lần đầu, ở mạng đang bình thường, bấm **Duyệt tất cả** (coi máy chủ DHCP và mọi điểm phát đang thấy là của bạn); lắp AP mới thì chọn
dòng rồi **Duyệt điểm phát**. **Theo dõi…** sửa tên mạng theo dõi, máy chủ DHCP hợp lệ, điểm phát đã duyệt. Sau khi đã duyệt, app tự
kiểm tra mỗi 15 phút và cảnh báo khi có phát hiện mới.

Dòng lệnh: `--rogue [--approve] [--approve-ap <bssid>] [--ssid <tên>] [--no-wifi] [--json] [--alert]` – mã thoát 6 khi có phát hiện
nghiêm trọng.

## 31. Lưu lượng

Hai cách xem **ai dùng băng thông**, đều không bắt gói, không cần quyền quản trị:

- **Theo cổng switch (SNMP)** – ở **Kho thiết bị › Switch & cổng** bấm **Lưu lượng**: đọc bộ đếm IF-MIB (ifHCIn/OutOctets) mỗi
  10 giây, cột **Vào / ra** hiện tốc độ từng cổng (kèm % khi ≥ 10 % tốc độ cổng) và lỗi nhận. Dòng lệnh `--switch-ports <ip> --traffic [giây]`.
- **Toàn mạng (NetFlow / IPFIX / sFlow)** – **Giám sát › Lưu lượng**: router / switch / tường lửa gửi thống kê lưu lượng về máy này.
  Bấm **Bật nhận** (UDP 2055 cho NetFlow v5 / v9 và IPFIX, UDP 6343 cho sFlow – đổi ở **Cài đặt…**), **Mở cổng tường lửa** nếu cần,
  rồi cấu hình thiết bị gửi về IP máy này (Cisco `ip flow-export destination <IP> 2055`, MikroTik *IP › Traffic Flow*, pfSense /
  OPNsense softflowd, switch có sFlow). Trang hiện biểu đồ 60 phút, **máy gửi / nhận nhiều nhất**, **cặp trao đổi**, **ứng dụng**
  (giao thức / cổng), thiết bị gửi.

Bản miễn phí nhận từ **1 thiết bị gửi**, xem trực tiếp; PRO nhận nhiều thiết bị và lưu tổng hợp từng giờ (`flows/flow-YYYY-MM-DD.jsonl`).
Dòng lệnh: `--flow-collector [--seconds 60] [--netflow-port 2055] [--sflow-port 6343] [--json]` · `--send-flow <ip[:cổng]>` (gói thử).

## 32. Đo tốc độ LAN

**Công cụ › Đo tốc độ LAN** đo **tốc độ thật** (băng thông thực, *throughput*) giữa 2 máy cùng chạy tNetKit (card, cáp, switch, Wi-Fi – không qua Internet):

1. Trên một máy (nên cắm dây vào switch gần router) bấm **Bật máy chủ đo** (TCP 8771; **Mở cổng tường lửa** nếu máy khác không tới được).
2. Trên máy cần kiểm tra nhập IP máy chủ đo, chọn **Cả hai chiều / Tải lên / Tải xuống** và số giây, bấm **Đo**.

Biểu đồ hiện Mb/s từng giây, bảng giữ các lần đo trong phiên. Máy chủ đo chỉ nhận máy trong phạm vi cho phép (mục 9), một phiên mỗi lúc,
tối đa 30 giây mỗi chiều. Gợi ý: cổng 1 Gb/s đạt ~ 940 Mb/s; dưới 100 Mb/s thường là cáp / cổng chỉ chạy 100 Mb/s hoặc song công sai.

**Khảo sát Wi-Fi theo phòng** (mục 25) có ô **Đo băng thông LAN tại phòng** – ghi thêm Mb/s ↓ / ↑ cho từng phòng.

Dòng lệnh: `--bw-server [--port 8771] [--seconds N]` · `--bw-client <ip[:cổng]> [--seconds 10] [--mode up|down|both] [--json]`.

## 33. Sao lưu cấu hình thiết bị

**Thẻ Kho thiết bị › Sao lưu cấu hình** giữ bản sao lưu cấu hình router / switch / tường lửa theo thời gian. **Thiết bị tự gửi**
cấu hình về máy này – tNetKit **không đăng nhập** vào thiết bị và **không lưu mật khẩu thiết bị**.

1. Bấm **Bật nhận** – máy nhận **TFTP** (UDP 69 – chỉ nhận ghi, không bao giờ phát tệp ra) và **HTTP PUT** (TCP 8772, kèm mã
   `X-Tnk-Token`). Đổi cổng / mã ở nút cài đặt; **Mở cổng tường lửa** nếu cần.
2. Bấm **Cách gửi từ thiết bị** để lấy lệnh mẫu: Cisco `archive` (tự gửi mỗi lần `write memory`), MikroTik (`/export` + `/tool fetch`
   theo lịch), FortiGate `execute backup config tftp`, HPE / Aruba `copy running-config tftp`, Linux / OpenWrt `curl -T`.
3. Thiết bị chỉ có giao diện web (pfSense, router gia đình…): tải bản sao lưu về rồi **Nhập tệp…**.

Mỗi thiết bị (theo IP) giữ một **phiên bản mới mỗi khi nội dung đổi** – dòng tự đổi theo giờ (Cisco *Last configuration change*,
RouterOS *by RouterOS*…) không tính. Chọn phiên bản để xem **thay đổi so với bản trước** (dòng `-` bỏ, `+` thêm) hoặc toàn bộ nội dung;
**Che mật khẩu / khoá** bật sẵn (che mật khẩu, community SNMP, khoá chia sẻ trước). **Lưu** ghi bản gốc ra tệp để khôi phục lên thiết bị.
Cấu hình đổi tạo cảnh báo (mục 14). Tệp nằm trong `configs/<ip>/` của thư mục dữ liệu – giữ thư mục này như tài liệu mật.

TFTP không mã hoá, không xác thực: chỉ bật trong mạng quản trị tin cậy. Máy nhận chỉ nhận địa chỉ trong phạm vi cho phép (mục 9).
Bản miễn phí giữ tới **3 thiết bị**, nhiều hơn là PRO.

Dòng lệnh: `--cfg-server [--tftp-port 69] [--http-port 8772] [--seconds N]` · `--cfg-list [--json] [--changes]` ·
`--cfg-diff <ip|tên> [--from n] [--to m]` · `--cfg-import <ip|tên> <tệp> [--name x]` · `--send-cfg <ip[:cổng]> <tệp>` · `--cfg-howto [ip]`.

**Chấm điểm theo chuẩn.** Ô xem **Chấm điểm theo chuẩn** (và cột **Điểm** ở danh sách thiết bị / phiên bản) phân tích **bản sao lưu đã
có** – tNetKit không kết nối thiết bị. Họ cấu hình tự nhận dạng: **Cisco IOS / IOS-XE** và cú pháp giống IOS, **MikroTik RouterOS**
(`/export`), **HPE / Aruba ProCurve** (ArubaOS-Switch), **Juniper** dạng `set` (`show configuration | display set`); họ khác (FortiOS,
Junos dạng `{ }`…) báo *chưa hỗ trợ*. Mỗi quy tắc ghi **mức** (cao · trung bình · thấp · thông tin), **bằng chứng** (số dòng + dòng cấu
hình – mật khẩu / community luôn che), **cách sửa mẫu** và **tham chiếu**: nhóm mục CIS Benchmark (chỉ ghi tên nhóm; RouterOS / ProCurve
không có CIS Benchmark → tài liệu bảo mật của hãng) + control NIST SP 800-53 Rev. 5 (VD AC-17 truy cập từ xa, AU-2 / AU-6 nhật ký,
IA-5 mật khẩu, CM-7 dịch vụ tối thiểu, AU-8 / SC-45 đồng bộ giờ).

Quy tắc: Telnet / HTTP quản trị bật · SSH v1 · SNMP community *public* / *private*, quyền ghi, v1 / v2c không ACL · thiếu NTP · thiếu
syslog · `enable password` / mật khẩu type 7 / dạng thường / MD5 · thiếu banner · phiên quản trị không tự ngắt · thiếu AAA / RADIUS /
TACACS+ · giới hạn IP quản trị · dịch vụ thừa (small-servers, finger, FTP, proxy, UPnP…) · RouterOS chưa chặn chain *input*, DNS mở ·
CDP / LLDP trên cổng ra ngoài (thông tin). Một số mặc định của hãng **không hiện** trong bản sao lưu (RouterOS `/export` chỉ ghi giá trị
khác mặc định, ProCurve bật Telnet mặc định) – tNetKit dựa trên mặc định đó và ghi rõ trong bằng chứng.

**Điểm 0–100** = tỉ lệ trọng số quy tắc đạt (cao 10 · trung bình 5 · thấp 2 · thông tin 0); còn quy tắc mức cao chưa đạt thì tối đa
**74** – **hạng** A ≥ 90 · B ≥ 75 · C ≥ 60 · D ≥ 40 · F (cùng thang Kiểm tra bảo mật). Điểm từng phiên bản cho thấy cấu hình tốt lên hay
xấu đi theo thời gian; Hồ sơ mạng bàn giao có bảng điểm của bản mới nhất từng thiết bị.

Dòng lệnh: `--cfg-audit [<ip|tên|tệp>] [--versions 10] [--pass] [--json]` (tệp bất kỳ – không cần đã sao lưu; mã thoát 6 = còn mục
mức cao, 2 = chưa hỗ trợ). MCP: `config_audit`.

## 34. Kiểm tra email tên miền

**Công cụ › Email tên miền** (nhóm Chẩn đoán) kiểm tra cấu hình email của một tên miền theo chuẩn công khai – nhập **tên miền**
hoặc **địa chỉ email** (lấy phần sau `@`), thêm **selector DKIM** nếu biết, bấm **Kiểm tra**. Kết quả: **điểm 0–100, hạng A–F**,
một thẻ điểm cho từng mục, bảng phát hiện có mức (**Tốt · Thông tin · Nên sửa · Lỗi**) và khung chi tiết với **cách sửa / bản ghi
gợi ý** – **Chép cách sửa** để dán vào trang quản lý DNS.

| Mục | Kiểm tra | Chuẩn |
|---|---|---|
| MX | có MX, ưu tiên; không MX → MX ngầm = bản ghi A; **Null MX** `0 .`; MX trỏ **CNAME** (nên sửa); MX là **địa chỉ IP** (sai chuẩn); MX không phân giải được | RFC 5321 §5.1, RFC 7505, RFC 2181 §10.3, RFC 1035 |
| SPF | đúng **một** bản ghi `v=spf1`; cú pháp (ip4 / ip6 / cơ chế lạ); **≤ 10 lần tra DNS** kể cả include lồng nhau; **≤ 2 lần tra rỗng** (void lookup); `+all` (lỗi) / `?all` / thiếu `all` (nên sửa); `ptr` không khuyến nghị; bản ghi > 450 byte | RFC 7208 §4.5, §4.6.4, §5.5, §3.4 |
| DKIM | thử selector bạn nhập + danh sách phổ biến (google, selector1, selector2, default, k1, mail…); độ dài khoá **RSA < 1024 bit = lỗi**, < 2048 bit = nên sửa; Ed25519; khoá thu hồi; chế độ thử `t=y` | RFC 6376, RFC 8301 §3.2, RFC 8463 |
| DMARC | `p=none` (chỉ theo dõi) / `quarantine` / `reject`; `pct`; `rua` / `ruf` (và bản ghi cho phép gửi báo cáo sang tên miền khác); `sp`; căn chỉnh `adkim` / `aspf`; tên miền con dùng DMARC của tên miền tổ chức | RFC 7489 §6.3, §6.6.3, §7.1 |
| MTA-STS | TXT `_mta-sts` (`v=STSv1; id=…`) + tải chính sách `https://mta-sts.<tên miền>/.well-known/mta-sts.txt` (chỉ HTTPS, không theo chuyển hướng); `mode` enforce / testing / none; `max_age`; MX thật có trong `mx:` của chính sách | RFC 8461 |
| TLS-RPT | TXT `_smtp._tls` (`v=TLSRPTv1; rua=…`) – cần khi dùng MTA-STS | RFC 8460 |
| BIMI | `default._bimi` – chỉ thông tin (logo thương hiệu, cần DMARC quarantine / reject) | – |

Selector DKIM do dịch vụ gửi thư đặt và không liệt kê được qua DNS: mở một thư đã gửi → tiêu đề `DKIM-Signature` → thẻ `s=` là
selector. Công cụ chỉ đọc bản ghi DNS công khai (qua máy chủ DNS của máy này) và tải chính sách MTA-STS qua HTTPS – không gửi thư,
không dò hộp thư. Extension trình duyệt: chọn chữ / chuột phải trang › **Kiểm tra email tên miền** (mục 8 › Trình duyệt).

Dòng lệnh: `--email-check <tên miền|email> [--dkim <selector,…>] [--server <ip[:cổng]>] [--json]` (mã thoát 6 = có mục cần sửa) ·
MCP `email_domain_check`.

## 35. Lệch giờ & NTP

**Công cụ › Lệch giờ & NTP** (nhóm Mạng nội bộ) đo đồng hồ của **máy này** và của **thiết bị** bằng gói NTP client (RFC 5905, mode 3,
UDP 123): **offset**, **độ trễ**, **stratum**, nguồn trên (**refid**), **leap indicator**, **root dispersion**.

- **Máy này**: so với **nguồn tham chiếu** công cộng (mặc định `pool.ntp.org`, `time.cloudflare.com` – đổi được, VD máy chủ giờ nội bộ
  khi mạng chặn UDP 123 ra ngoài) → dòng *Máy này CHẬM / NHANH …*.
- **Thiết bị**: nhập IP, tên hoặc dải (VD `192.168.1.1, 192.168.1.0/24`) rồi bấm **Đo**; cột **Lệch giờ chuẩn** = offset của thiết bị
  trừ offset của nguồn tham chiếu. **Thiết bị trong lần quét** gửi một gói NTP tới các máy của lần quét gần nhất và liệt kê máy nào trả lời.
- Chỉ đo địa chỉ trong phạm vi cho phép (mục 9); mỗi lần đo ghi `audit.log`. Gói NTP là thăm dò nhẹ (48 byte / máy).

| Mốc | Ý nghĩa | Nguồn |
|---|---|---|
| 128 ms | NTP bắt đầu *nhảy* đồng hồ thay vì chỉnh dần – nên xem lại nguồn giờ (mức **Chú ý**) | RFC 5905 (STEPT) |
| 30 giây | mã OTP / xác thực 2 lớp hay báo sai – **ngưỡng cảnh báo mặc định** (đổi ở ô **Ngưỡng**) | RFC 6238 §5.2 |
| 5 phút | Kerberos từ chối – đăng nhập domain, thư mục chia sẻ, Exchange lỗi | RFC 4120, mặc định Microsoft |
| 1000 giây | ntpd mặc định không tự chỉnh – phải đặt giờ tay một lần | RFC 5905 (PANICT) |
| root distance > 1,5 s | nguồn giờ phía trên kém tin cậy | RFC 5905 (MAXDIST) |
| stratum 16 / leap 3 | máy chủ **chưa đồng bộ** (mức **Nghiêm trọng**) | RFC 5905 §7.3 |

**Tự đo mỗi … phút** (PRO – cùng luật quét định kỳ) đo lại các đích ở ô trên (bỏ trống = chỉ máy này) khi app đang mở, và `--agent`
đọc cùng cấu hình (`ntp.json`); lệch ≥ ngưỡng hoặc chưa đồng bộ tạo cảnh báo **Lệch giờ & NTP** (mục 14, mỗi thiết bị tối đa 1 lần / ngày,
báo lại khi đã đúng giờ). Cách sửa: đặt thiết bị lấy giờ từ một máy chủ NTP đáng tin (router / máy chủ domain / `pool.ntp.org`),
mở UDP 123 ra ngoài cho máy chủ đó, kiểm tra múi giờ và pin CMOS / RTC.

Dòng lệnh: `--ntp [<đích,…>] [--ntp-ref <nguồn,…>] [--ntp-port 123] [--threshold <giây>] [--ntp-devices] [--ntp-watch] [--alert] [--json]`
(mã thoát 6 = có lệch / chưa đồng bộ, 3 = ngoài phạm vi) · MCP `ntp_check`.

## 36. Tốc độ Internet theo lịch

**Thẻ Giám sát › Tốc độ Internet** đo tốc độ Internet thật so với **gói cước** nhà mạng bán, đo lặp lại theo giờ để có bằng chứng
*mạng chậm vào giờ nào* – rồi xuất báo cáo gửi nhà mạng.

1. Bấm **Gói cước & lịch…** → nhập tốc độ gói **tải xuống / tải lên** (Mb/s), nhà mạng / tên gói, mã thuê bao (chỉ in trong báo cáo),
   **ngưỡng đạt** (mặc định **80%** gói cước – cách FCC *Measuring Broadband America* tính "đạt gói cước").
2. **ĐO NGAY**: khoảng 25 giây – đo **trễ khi rảnh**, rồi **tải xuống** và **tải lên** (mỗi chiều 4 luồng HTTP(S) song song, 10 giây),
   trong lúc tải đo thêm **trễ khi có tải**. Ô số liệu hiện Mb/s và % gói cước; ô *30 ngày* = tỉ lệ lần đo đạt ngưỡng.
3. **Lịch đo** (PRO): mỗi 1 / 2 / 3 / 6 / 12 / 24 giờ, và **mỗi giờ trong khung cao điểm 19–23h** (khung FCC dùng). Lịch chạy khi
   tNetKit đang mở (hoặc `--agent`, hoặc Task Scheduler / cron gọi `--speed-run-due` mỗi giờ). **2 lần liên tiếp dưới ngưỡng** → cảnh báo (mục 14).
4. **Biểu đồ theo giờ trong ngày**: cột xanh tải xuống, tím tải lên (% gói cước trung bình), nét đứt đỏ là ngưỡng, nền vàng là khung cao điểm.
5. **Xuất báo cáo…** (HTML in được – in ra PDF từ trình duyệt): % lần đạt ngưỡng **theo khung giờ** (đêm · sáng · chiều · cao điểm),
   danh sách lần dưới ngưỡng, **độ trễ / jitter / mất gói** của lần đo đường truyền 3 chặng gần nhất (mục 22) và đoạn
   **Nội dung gửi nhà mạng** điền sẵn số liệu.

Cách đo: tải dữ liệu thật qua HTTP(S) tới máy chủ đo kiểu `speed.cloudflare.com` (`__down?bytes=` · `__up` – đổi được trong
**Gói cước & lịch…**), nhiều luồng song song, bỏ giai đoạn khởi động TCP (tinh thần **RFC 6349**). **Trễ khi có tải** đo trên kết nối riêng
trong lúc đường truyền đang bận (**IETF draft-ietf-ippm-responsiveness**, kèm chỉ số RPM = 60 000 / trễ ms). Trễ tăng thêm khi có tải
(*bufferbloat*): dưới 30 ms tốt · 30–100 ms trung bình · trên 100 ms kém (dễ giật khi gọi video / chơi game lúc có người đang tải) –
ngưỡng của tNetKit, căn cứ ITU-T G.114. Nên đo bằng máy **cắm dây** vào modem; đo qua Wi-Fi có thể thấp vì sóng, không phải lỗi nhà mạng.
Mỗi lần đo dùng khoảng *tốc độ × thời gian* dữ liệu (100 Mb/s × 10 giây ≈ 125 MB mỗi chiều) – cẩn thận với gói 4G / 5G giới hạn dung lượng.
Lịch sử lưu `speed/YYYY-MM.jsonl` trong thư mục dữ liệu. Đo tay luôn miễn phí; **lịch đo tự động** là PRO.

Dòng lệnh: `--speedtest [--server URL] [--plan 100/50] [--streams 4] [--seconds 10] [--json]` (mã 6 = dưới ngưỡng) ·
`--speed-history [--days 30]` · `--speed-report <f.html> [--days 30] [--clean]` · `--speed-schedule [--every 3] [--peak on|off]` · `--speed-run-due`.

## 37. Lỗ hổng đã công bố (CVE)

**Thẻ Bảo mật › Lỗ hổng đã công bố** đối chiếu **hãng / model / phiên bản firmware** của router, switch, camera, NAS, máy in… với
**lỗ hổng đã công bố** (CVE) – **chỉ dùng dữ liệu công khai**, tNetKit **không quét lỗ hổng, không gửi gói thử, không khai thác**.

1. **Thêm…** thiết bị (chọn từ Kho thiết bị hoặc nhập tay): loại (phần cứng *h* · hệ điều hành / firmware *o* · ứng dụng *a*), hãng,
   sản phẩm / model, phiên bản firmware (xem trang quản trị / nhãn thiết bị). tNetKit dựng tên **CPE 2.3** (`cpe:2.3:o:hãng:sản_phẩm:phiên_bản:…`)
   – **sửa được**; tên hãng / sản phẩm phải theo từ điển CPE của NVD (tra ở nvd.nist.gov › Products › CPE Search).
2. Hoặc **Nhận diện**: đọc **SNMP sysDescr** (community đã cấu hình – không đoán), **mô tả UPnP**, **dòng chào SSH**, **tiêu đề Server HTTP**
   rồi đề xuất CPE (Cisco IOS / IOS XE / ASA, MikroTik RouterOS, FortiOS, JunOS, EdgeOS, Synology DSM, QNAP QTS, OpenSSH, Dropbear,
   lighttpd, nginx, Apache, IIS, Boa, GoAhead, RomPager, Samba…). Chỉ đọc, theo phạm vi quét (mục 9), ghi `audit.log`.
3. **TRA NVD**: tra **NVD CVE API 2.0** (NIST) theo CPE, lấy điểm **CVSS v4.0 / v3.1 / v3.0**, ngày công bố, link tham chiếu, và đánh
   dấu CVE có trong danh mục **CISA KEV** (*Known Exploited Vulnerabilities* – đang bị khai thác thực tế). Mức theo thang FIRST:
   nghiêm trọng ≥ 9,0 · cao 7,0–8,9 · trung bình 4,0–6,9 · thấp < 4,0. Bấm đúp một CVE để mở trang NVD.
4. Khung bên phải: **khuyến nghị** – CVE KEV làm trước (CISA BOD 22-01 đặt hạn khắc phục), cập nhật firmware lên bản mới nhất của hãng,
   **thay thiết bị hết hỗ trợ** (EoL / EoS – hãng không còn bản vá), trong lúc chờ thì không mở giao diện quản trị ra Internet, tắt dịch vụ
   không dùng, tách VLAN.

**Chi tiết thiết bị** (thẻ Quét mạng) có dòng **Lỗ hổng đã công bố** – bấm đúp để mở trang này (chưa khai báo thì mở hộp Thêm điền sẵn).

Giới hạn lượt của NVD: không có khoá 5 yêu cầu / 30 giây (tNetKit tự chờ 6 giây giữa các yêu cầu), có **khoá API** miễn phí 50 / 30 giây –
nhập ở nút cài đặt; khoá lưu cục bộ, không ghi nhật ký. Kết quả **nhớ đệm theo CPE 7 ngày** (đổi được); danh mục KEV tải lại mỗi ngày.
Không có kết quả **không có nghĩa là an toàn** (sai tên CPE, NVD chưa phân tích) – lỗ hổng cũng có thể chỉ ảnh hưởng một số phiên bản / cấu hình:
đọc mô tả từng CVE. Tra một thiết bị luôn miễn phí; **Kiểm tra tất cả**, **tự kiểm tra hằng ngày & cảnh báo CVE KEV mới** là PRO.

Dòng lệnh: `--cve <cpe | ip | khoá> [--refresh] [--json]` (mã 6 = có CVE KEV) · `--cve-set <ip> --maker x --model y [--firmware z] [--part o]` hoặc
`--cpe <cpe>` · `--cve-identify <ip>` · `--cve-list` · `--cve-all` · `--cve-auto on|off` · `--nvd-key -` (đọc khoá từ đầu vào chuẩn).
