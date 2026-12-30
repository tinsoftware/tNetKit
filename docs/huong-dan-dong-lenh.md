# tNetKit – Bản dòng lệnh

`tNetKit-cli` (Windows: `tNetKit-cli.exe` cạnh `tNetKit.exe`; Linux: `tnkcli`) chạy không mở cửa sổ: dùng cho máy chủ, lịch quét định kỳ (cron, Task
Scheduler), hoặc ghép vào script. Dữ liệu (kho thiết bị, lịch sử, nhật ký) dùng chung với bản giao diện.

> ⚠️ Chỉ quét mạng bạn quản lý hoặc được cho phép bằng văn bản. Địa chỉ công cộng bị chặn (mã thoát 3) trừ khi thêm
> `--allow-public` hoặc đã cho phép trong Cài đặt. Mọi lần quét được ghi vào `audit.log`.

## 1. Lệnh

| Lệnh | Việc làm |
|---|---|
| `--ifaces` | Liệt kê card mạng: IP, mặt nạ, gateway, MAC, dải quét gợi ý (đánh dấu card ảo / VPN), mạng của máy này, máy chủ DNS đang dùng |
| `--scan <dải>` | Quét dải: `192.168.1.0/24`, `192.168.1.10-50`, `10.0.0.5`, nhiều dải cách dấu phẩy; `@local` = mọi mạng của máy này, `@local24` = /24 của từng card |
| `--ports <máy> [--port-list cổng]` | Quét cổng một máy (`common` mặc định, `quick`, `all`, `22,80,8000-8100`) |
| `--ping <máy> [-n số]` | Ping (mặc định 4 lần) |
| `--subnet <ip/prefix>` | Máy tính subnet |
| `--wol <MAC> [--bcast ip]` | Gửi gói Wake-on-LAN |
| `--vendor <MAC>` | Tra nhà sản xuất theo MAC |
| `--mac-info "<MAC, tiền tố hoặc cả bảng arp -a>"` | Tra MAC chi tiết: các dạng viết, hãng, MAC ngẫu nhiên / máy ảo / multicast, có trong lần quét / Kho thiết bị không (mã thoát 2 khi không thấy MAC nào) |
| `--history` | Các lần quét đã lưu |
| `--diff` | So sánh 2 lần quét gần nhất cùng dải |
| `--inventory` | Kho thiết bị |
| `--check-update` | Kiểm tra bản mới |
| `--version`, `--help` | Phiên bản, trợ giúp |

**Cảnh báo, giám sát, máy chủ**

| Lệnh | Việc làm |
|---|---|
| `--scan <dải> --alert` | Quét rồi gửi cảnh báo (thiết bị lạ, MAC router đổi, đổi cổng, thiết bị biến mất) qua kênh đã cài |
| `--test-alert telegram\|email\|webhook` | Gửi thử một kênh cảnh báo |
| `--alerts [n]` | n cảnh báo gần đây (mặc định 30) |
| `--monitor list` | Danh sách mục giám sát |
| `--monitor add <mục tiêu> [--name x] [--every 60]` | Thêm: `192.168.1.1` (ping), `192.168.1.10:3389` (cổng TCP), `https://…` (web) |
| `--monitor del <mã>` | Xóa mục giám sát |
| `--monitor check` | Kiểm tra mọi mục một lần (mã thoát 1 nếu có mục mất kết nối) |
| `--agent [--target <dải>] [--every 60]` | Chạy nền: lịch quét mỗi N phút + giám sát + gửi cảnh báo; Ctrl+C để dừng |
| `--serve [--port 8765] [--bind 127.0.0.1]` | Bảng điều khiển web chỉ xem (ghép với `--agent` được) |
| `--serve-token` | In mã truy cập (bắt buộc khi `--bind` không phải 127.0.0.1) |
| `--mcp` / `--mcp-config` | Máy chủ MCP cho trợ lý AI (stdio) / in cấu hình mẫu |
| `--mcp-clients` | Liệt kê trợ lý AI trên máy (Claude Desktop, Claude Code, Cursor, Windsurf, Antigravity, Gemini CLI, VS Code, Cline, Codex, LM Studio) và trạng thái: đã thêm / có trên máy – chưa thêm / không thấy / cấu hình lỗi |
| `--mcp-install <tên\|all>` | Tự thêm máy chủ `tnetkit` vào cấu hình trợ lý AI (`all` = mọi trợ lý có trên máy); sao lưu `<tệp>.bak-tnk-<thời gian>`, tự sửa tệp có hai khối `{ }` / `mcpServers` đặt nhầm trong `preferences`. Mã thoát 1 = có lỗi, 2 = tên lạ |
| `--mcp-uninstall <tên\|all>` | Gỡ `tnetkit` khỏi cấu hình trợ lý AI |
| `--browser-status` | Trình duyệt trên máy và trạng thái kết nối extension **tKit tinsoftware** (Chrome, Edge, Chromium, Brave, Cốc Cốc, Firefox) |
| `--browser-install [chrome,edge,chromium,brave,cốc cốc,firefox]` | Đăng ký chương trình nhận `net.tinsoftware.tnk` (Native Messaging) cho trình duyệt – không ghi danh sách = mọi trình duyệt có trên máy; chỉ tài khoản hiện tại (HKCU / thư mục home). Quản trị viên chạy được qua GPO / script |
| `--browser-uninstall [ds]` | Gỡ đăng ký |
| *(trình duyệt tự gọi)* `tnetkit-cli chrome-extension://<id>/` | Chế độ chương trình nhận của extension: khung tin 4 byte độ dài + JSON (giao thức: `PROTOCOL.md` của repo tKit-extension) – không dùng tay |
| `--topology <file.html> [--target <dải>]` | Sơ đồ mạng từ lần quét gần nhất (thêm vào `--scan` cũng được) |
| `--map-templates` | In 10 mẫu sơ đồ mạng (JSON `kind:netmap`, dùng cho bản web – `scripts/gen-web-templates.sh`) |
| `--export-inventory <file.csv>` / `--import-inventory <file.csv>` | Xuất / nhập kho thiết bị |

**Công cụ chẩn đoán**

| Lệnh | Việc làm |
|---|---|
| `--dns <tên> [--type A,MX\|all] [--server <ip>]` | Tra DNS (gõ IP để tra tên ngược) |
| `--trace <máy> [--hops 30]` | Dò đường đi (traceroute) |
| `--mtr <máy> [--rounds 10]` | Đo mất gói & độ trễ từng chặng |
| `--tls <máy[:cổng]>` | Kiểm tra SSL/TLS & chứng chỉ (mặc định cổng 443) |
| `--http <url>` | Mã trả lời, chuyển hướng, tiêu đề bảo mật còn thiếu |
| `--whois <ip\|tên miền\|AS>` | Tra RDAP (cần Internet) |
| `--public-ip` | IP công cộng của mạng này (cần Internet) |
| `--discover [--wait 3000]` | Nhận diện thiết bị qua mDNS & SSDP/UPnP |
| `--snmp <máy> [--community public]` | Đọc thông tin hệ thống SNMP v2c (theo phạm vi được phép) |
| `--audit [--target <dải>]` | Kiểm tra bảo mật chỉ đọc trên lần quét gần nhất |
| `--email-check <tên miền\|email> [--dkim <selector,…>] [--server <ip[:cổng]>] [--json]` | Kiểm tra email tên miền: MX, SPF (≤ 10 lần tra DNS, void ≤ 2), DKIM (độ dài khoá), DMARC, MTA-STS (tải chính sách HTTPS), TLS-RPT, BIMI – điểm, hạng, bản ghi gợi ý (Hướng dẫn mục 34). Mã 6 = có mục cần sửa, 1 = tên miền không tồn tại |
| `--ntp [<đích,…>] [--ntp-ref <nguồn,…>] [--ntp-port 123] [--threshold <giây>] [--ntp-devices] [--ntp-watch] [--alert] [--json]` | Lệch giờ & NTP: máy này so với nguồn tham chiếu (mặc định `pool.ntp.org, time.cloudflare.com`) và thiết bị (IP / tên / dải theo phạm vi; `--ntp-devices` = thiết bị của lần quét gần nhất, `--ntp-watch` = thêm đích theo dõi trong `ntp.json`); `--alert` gửi cảnh báo (PRO). Lưu lần đo vào `ntp.json`. Mã 6 = lệch ≥ ngưỡng / chưa đồng bộ, 3 = ngoài phạm vi (Hướng dẫn mục 35) |

**Máy này & tổng quan mạng** (chỉ đọc, không cần quyền quản trị)

| Lệnh | Việc làm |
|---|---|
| `--host-info [--json]` | Thông tin máy này: card mạng (tốc độ, Wi-Fi, driver), DNS, route, hồ sơ mạng, tường lửa, proxy, VPN, chia sẻ |
| `--doctor [--offline] [--report <file.html>]` | Chẩn đoán mạng từng lớp (card → IP/DHCP → gateway → DNS → Internet → captive portal → IP công cộng); `--offline` chỉ kiểm tra nội bộ; mã thoát 2 khi có bước lỗi |
| `--connections [--all]` | Kết nối mạng theo chương trình, IPv4 + IPv6 (mặc định chỉ TCP đang kết nối / đang nghe và UDP; `--all` thêm kết nối đang đóng như TIME_WAIT) |
| `--net-apps [--seconds N] [--top N] [--record] [--json]` | Băng thông theo ứng dụng trong N giây (mặc định 5): gửi / nhận mỗi giây, đã trao đổi, kết nối, nơi nhiều nhất, gợi ý. Windows cần cửa sổ lệnh quyền quản trị (ETW) – thiếu quyền trả mã 7. `--record` ghi vào sổ mức dùng dữ liệu (PRO) |
| `--listening [--json]` | Cổng đang nghe: phạm vi (mọi card / chỉ máy này / một card), tiến trình, dịch vụ, tường lửa Windows (ước tính theo quy tắc), ⚠ dịch vụ cần lưu ý |
| `--power [--json]` | Nguồn & đánh thức: điều kiện hẹn giờ đánh thức, lần dậy gần đây + nguồn đánh thức, thiết bị được phép đánh thức máy |
| `--power-add --wake HH:MM [--sleep HH:MM] [--days daily\|weekdays\|mon,tue…\|once] [--date yyyy-mm-dd] [--mode hibernate\|sleep] [--open] [--name <tên>]` | Hẹn giờ ngủ / dậy (Windows Task Scheduler, không cần quyền quản trị); lặp lại là PRO (mã 4) |
| `--power-plans` · `--power-remove <id>` · `--wake-log` | Danh sách hẹn giờ · xoá · nhật ký ngủ / dậy |
| `--power-sleep hibernate\|sleep` | Ngủ đông / ngủ ngay (tác vụ hẹn giờ gọi) |
| `--wol-schedule` · `--wol-schedule-add <tên> <MAC> HH:MM [--days …] [--bcast <ip>]` · `--wol-schedule-remove <id>` | Lịch Wake-on-LAN gửi tới máy khác – chạy khi app / khay / `--agent` đang chạy (PRO) |
| `--net-usage [--days N] [--by-day] [--json]` | Mức dùng dữ liệu theo ứng dụng tNetKit đã ghi trong N ngày (mặc định 30); `--by-day` từng ngày · PRO |
| `--net-summary [--online] [--json]` | Tổng quan mạng từ lần quét gần nhất: subnet, router (UPnP), DHCP, DNS, NAT / CGNAT, VPN, tường lửa, IPv6, dịch vụ rủi ro + đề xuất; `--online` hỏi thêm IP công cộng |
| `--net-structure [--json]` | Cấu trúc mạng từ lần quét gần nhất + thiết lập `networks.json`: tình huống nhận ra (một router, NAT kép, CGNAT, VPN toàn phần / tách luồng, cổng VPN trong LAN, nhiều card, nhiều mạng con, VPN site-to-site, hop ẩn) kèm bằng chứng & cách thiết lập; các mạng (loại, router, đi qua, độ tin cậy) |

**Ứng dụng liên kết (tKit Link)** – app tinsoftware khác trên máy này:

| Lệnh | Việc |
|---|---|
| `--capabilities` | JSON khả năng tNetKit nhận khi app khác gọi (`page`, `net-structure`, `shares`, `mcp`…); đồng thời ghi chỗ cài của tNetKit cho app khác tìm (Windows `HKCU\Software\tinsoftware\Apps\tNetKit`, Linux / macOS `~/.config/tinsoftware/apps.ini`) |
| `--find-app <tfa\|tnk\|tva>` | Tìm app tinsoftware: `path=`, `cli=`, `version=`, `caps=`, `source=` (manual · registry · sibling · installed); mã thoát 1 = chưa có, 2 = khoá sai |
| `tNetKit --page <trang> [--for <app>]` | (bản giao diện) mở thẳng: `scan` · `shares` · `inventory` · `endpoints` · `map` · `monitor` · `logs` · `security` · `host` · `host-shares` · `net-apps` · `connections` · `listening` · `net-usage` · `power` · `tools` · `history` · `settings` |

Máy chủ MCP (`--mcp`) có thêm 8 công cụ chỉ đọc: `host_info`, `diagnose_network`, `connections`, `net_summary`, `net_structure`, `top_network_apps` (đo 1–15 giây), `listening_ports`, `net_usage` (PRO), `power_status`.
Công cụ MCP chỉ đọc của 2 công cụ chẩn đoán: `email_domain_check` (domain, dkim_selector) · `ntp_check` (targets, references, from_last_scan, threshold_s – đích theo phạm vi cho phép).

**Nhật ký thiết bị (syslog / SNMP trap)**

| Lệnh | Việc làm |
|---|---|
| `--logserver [--syslog-port n] [--trap-port n] [--bind ip] [--no-tcp]` | Chạy bộ nhận syslog (UDP + TCP) & SNMP trap (v1 / v2c / v3) theo Cài đặt, in sự kiện ra màn hình; Ctrl+C dừng. Tham số chỉ áp dụng cho lần chạy này |
| `--logs [n] [--grep <chữ>] [--src <ip>] [--level 0\|1\|2] [--days 7] [--json]` | Đọc nhật ký đã nhận (mới nhất trước, mặc định 50 dòng) |
| `--send-syslog <máy[:cổng]> [--tcp] [--msg <chữ>]` | Gửi một dòng syslog thử (RFC 5424) – theo phạm vi được phép |
| `--send-trap <máy[:cổng]> [--community <chuỗi>] [--msg <chữ>]` | Gửi một SNMP trap v2c thử – theo phạm vi được phép |

`--agent` cũng tự chạy bộ nhận khi đã bật trong Cài đặt. Máy chủ MCP có thêm công cụ chỉ đọc `device_logs` (lọc theo chữ, IP nguồn, mức, số ngày).

**Máy trạm (agent kiểm kê)** – hướng dẫn sử dụng mục 20

| Lệnh | Việc làm |
|---|---|
| `--inv-collect [--json] [--net-seconds N]` | Xem thông tin agent sẽ gửi từ máy này (không gửi gì); `--net-seconds N` đo N giây để xem phần *ứng dụng dùng mạng nhiều* agent báo |
| `--inv-push [--server <máy[:cổng]>] [--token <mã>] [--site <tên>]` | Thu thập và gửi một lần (mặc định đọc GPO › registry › `agent.json`) |
| `--inv-agent [--now]` | Gửi định kỳ (chạy nền, chu kỳ ±10%, lỗi thì thử lại sau 15 → 120 phút); Ctrl+C dừng |
| `--inv-service` | Chạy như dịch vụ Windows (do MSI / `install-agent.ps1` cài – không chạy tay) |
| `--collector [--port 8770] [--bind ip]` | Máy nhận: nhận báo cáo từ agent, in sự kiện; tự tạo mã đăng ký nếu chưa có |
| `--inv-token [--new]` | Xem / tạo lại mã đăng ký của máy nhận |
| `--endpoints [--site <tên>] [--json]` | Danh sách máy trạm đã báo cáo |
| `--endpoint <tên\|id\|ip> [--json]` | Kiểm kê đầy đủ + tình trạng + thay đổi của một máy |
| `--endpoint-changes [n]` | Thay đổi gần đây của mọi máy (mặc định 50) |
| `--shares [--site <tên>] [--csv <tệp>] [--tfa [--page perm\|files]]` | Thư mục chia sẻ SMB máy trạm báo về (`\\máy\chia sẻ`); `--csv` cho tFolderAudit (`tFolderAudit-cli --import-sources <tệp>`); `--tfa` mở tFolderAudit quét chung một cây (mã 2 khi chưa có tFolderAudit) |
| `--inv-kit <thư mục> [--server … --token … --site … --interval …] [--exe <tệp>]` | Tạo bộ triển khai: MSI (wxs + build-msi), PowerShell, mẫu GPO (ADMX / ADML), systemd |

Mã thoát `--inv-push`: 0 đã gửi · 1 lỗi. `--agent` cũng tự chạy máy nhận khi đã bật trong Cài đặt; `--serve` có trang `/endpoints`
và `/api/endpoints`. Máy chủ MCP có thêm công cụ chỉ đọc `endpoints` (lọc theo tên, chi nhánh; kèm thay đổi).

**Bộ công cụ hiện trường** – hướng dẫn sử dụng mục 22–26

| Lệnh | Việc làm |
|---|---|
| `--line-quality [--duration 60] [--interval 1] [--lan <ip>] [--isp <ip>] [--internet <ip[:cổng]>] [--label <ghi chú>] [--json] [--report <tệp.html>] [--clean]` | Đo chất lượng đường truyền 3 chặng cùng lúc (mạng nội bộ · đường truy nhập nhà mạng · Internet): trễ, jitter (RFC 3550), mất gói, sự cố + khoanh vùng lỗi. Đích để trống = tự tìm (gateway, hop đầu của nhà mạng qua traceroute, 1.1.1.1); `ip:cổng` = đo bằng bắt tay TCP. Kết quả lưu `linequal/lq-*.json`. Trên 60 phút / `--duration 0` (liên tục) là PRO |
| `--switch-ports <ip switch> [--community <chuỗi>] [--json]` | Đọc switch qua SNMP v2c **chỉ đọc**: cổng, MAC từng cổng (FDB), hàng xóm LLDP, vai trò access / uplink. Không đoán community – dùng community ở Cài đặt › Quét hoặc `--community` |
| `--switch-ports --mac <MAC>` | Thiết bị cắm cổng nào của switch nào (theo các switch đã đọc) |
| `--switch-ports --add <ip> [--community x]` · `--del <ip>` · `--all` | Thêm / bỏ switch khỏi danh sách · đọc mọi switch một lượt (PRO) |
| `--ip-plan [<CIDR>] [--name <tên>]` | Bảng địa chỉ IP của mạng (mặc định mạng của máy này): đang dùng, offline, vùng DHCP, giữ chỗ, trống, xung đột IP |
| `--ip-plan --free [5] [--near <ip>]` | IP trống đề xuất (ngoài vùng DHCP, chưa giữ chỗ, chưa từng thấy), thử lại bằng ping + ARP |
| `--ip-plan --dhcp <từ-đến>` · `--reserve <ip> --note <ghi chú>` · `--unreserve <ip>` | Khai báo vùng DHCP, giữ chỗ / bỏ giữ chỗ (từ mạng thứ 2 là PRO) |
| `--wifi [--json] [--room <tên phòng>] [--survey-clear]` | Wi-Fi xung quanh (khảo sát thụ động): kênh, độ rộng, dBm, cùng kênh / chồng lấn, kênh gợi ý; `--room` ghi tín hiệu mạng đang kết nối cho phòng này; `--survey-clear` xoá khảo sát |
| `--labels --out <tệp.html> [--sheet tape\|a4\|wrap] [--tag TS-] [--no-qr] [--ip <ip,ip…>] [--clean]` | Nhãn thiết bị từ lần quét gần nhất (tên, IP, MAC, cổng switch, mã tài sản, QR); `--clean` không ghi tNetKit (PRO) |
| `--labels --out <tệp.html> --cable R1-PP1 --range 1-24 [--site T2] [--one-end]` | Nhãn cáp & cổng TIA-606 (`T2-R1-PP1-01`…), mặc định 2 nhãn mỗi cáp (đầu A / đầu B) |
| `--handover <tệp.html> [--target <dải>] [--title x] [--org x] [--author x] [--clean]` | Hồ sơ mạng bàn giao (PRO) từ lần quét gần nhất: báo cáo đầy đủ + cấu trúc mạng, địa chỉ IP, switch, Wi-Fi, chất lượng đường truyền, lịch sử, danh mục bàn giao – không chứa mật khẩu |

Máy chủ MCP có thêm 4 công cụ: `line_quality`, `switch_ports`, `ip_plan`, `wifi_scan` (chỉ đọc; `line_quality` đo 5–120 giây, `switch_ports` trả kết quả đọc switch gần nhất).
`--labels` / `--handover` không có lần quét trả mã 2; cần PRO khi đang khoá trả mã 4.

**Vận hành** (Hướng dẫn sử dụng mục 27–33):

| Lệnh | Việc làm |
|---|---|
| `--wifi-profiles [--json]` | Hồ sơ Wi-Fi đã lưu trên máy này: bảo mật, tự kết nối, lần cuối kết nối, số lần / thời gian kết nối, đánh giá – **không in mật khẩu** |
| `--wifi-card <tên mạng> --out <tệp.html> [--kind card\|tent\|a4] [--title x] [--clean]` | Thẻ Wi-Fi khách có mã QR (mật khẩu chỉ ghi vào tệp) |
| `--expiry [--check] [--json] [--warn 30] [--ics <tệp.ics>] [--alert]` | Hạn dùng: chứng chỉ TLS, tên miền (RDAP), mục nhập tay; `--check` kiểm tra lại qua mạng |
| `--expiry --add <tên miền|địa chỉ>` (tự tạo mục chứng chỉ + tên miền) · `--add-tls <máy[:cổng]>` · `--add-domain <tên miền>` · `--add-manual <tên> --date <dd/mm/yyyy>` · `--del <id>` | Thêm / xoá mục (`--name`, `--category` tuỳ chọn; trên 10 mục là PRO) |
| `--device-health [<ip>] [--community x] [--kind printer\|ups] [--add] [--del] [--json] [--alert]` | Máy in (mực, kẹt giấy, số trang) & UPS (pin, phút còn lại, tải) qua SNMP chỉ đọc; không IP = đọc mọi thiết bị đã thêm |
| `--rogue [--approve] [--approve-ap <bssid>] [--ssid <tên>] [--no-wifi] [--json] [--alert]` | Máy chủ DHCP lạ & điểm phát Wi-Fi lạ / mạng giả (thụ động) |
| `--switch-ports <ip> --traffic [giây]` | Tốc độ vào / ra, lỗi nhận từng cổng switch (bộ đếm IF-MIB, đọc 2 lần cách N giây – mặc định 10) |
| `--flow-collector [--seconds 60] [--netflow-port 2055] [--sflow-port 6343] [--json]` | Nhận NetFlow v5 / v9, IPFIX, sFlow trong N giây rồi in máy / cặp / ứng dụng dùng nhiều nhất (nhiều thiết bị gửi: PRO) |
| `--send-flow <ip[:cổng]>` | Gửi một gói NetFlow v5 thử |
| `--bw-server [--port 8771] [--seconds N]` | Máy chủ đo băng thông LAN (TCP 8771) |
| `--bw-client <ip[:cổng]> [--seconds 10] [--mode up\|down\|both] [--json]` | Đo băng thông LAN tới máy đang chạy máy chủ đo (Mb/s, từng giây) |
| `--cfg-server [--tftp-port 69] [--http-port 8772] [--seconds N]` | Máy nhận sao lưu cấu hình: thiết bị tự gửi qua TFTP (chỉ nhận ghi) / HTTP PUT kèm mã `X-Tnk-Token`; lưu phiên bản mới khi nội dung đổi |
| `--cfg-list [--json] [--changes]` | Thiết bị đã có bản sao lưu, số phiên bản, lần đổi gần nhất; `--changes` thêm phần thay đổi gần nhất (đã che mật khẩu) |
| `--cfg-diff <ip\|tên> [--from n] [--to m]` | So sánh 2 phiên bản (1 = mới nhất; mặc định bản 2 → bản 1), luôn che mật khẩu / community / khoá |
| `--cfg-import <ip\|tên> <tệp> [--name x]` | Nhập tay một bản sao lưu (trên 3 thiết bị là PRO) |
| `--send-cfg <ip[:cổng]> <tệp> [--name x]` | Gửi tệp cấu hình tới máy nhận bằng TFTP (thử) |
| `--cfg-howto [ip máy nhận]` | Lệnh mẫu cho Cisco, MikroTik, FortiGate, HPE / Aruba, curl |
| `--switch-health <ip switch> [--community x] [--interval giây] [--json] [--alert]` | **Sức khoẻ cổng & PoE** (mục 23): lỗi CRC / FCS, lỗi nhận / gửi tăng giữa 2 lần đọc (IF-MIB RFC 2863, EtherLike-MIB RFC 3635), va chạm muộn, bán song công, cổng nhảy (`ifLastChange`), cổng gigabit chạy 100 Mb/s, PoE từng cổng & ngân sách PoE (RFC 3621) – kèm nguyên nhân, cách xử lý, căn cứ. So với lần đọc trước (`swhealth.json`); `--interval N` đọc 2 lần cách N giây |
| `--switch-health` · `--switch-health --all` | Kết quả đã lưu · đọc mọi switch đã thêm (PRO) |
| `--cfg-audit [<ip\|tên\|tệp>] [--versions 10] [--pass] [--json]` | **Chấm điểm cấu hình theo chuẩn** (mục 33) từ bản sao lưu đã có / tệp bất kỳ – không kết nối thiết bị: Cisco IOS / IOS-like, MikroTik RouterOS, HPE / Aruba ProCurve, Juniper (`display set`); điểm 0–100 + hạng, mỗi quy tắc có mức, bằng chứng (đã che mật khẩu), cách sửa, tham chiếu CIS / NIST SP 800-53; `--versions` = điểm theo phiên bản, `--pass` = liệt kê cả mục đạt. Họ chưa hỗ trợ trả mã 2 |

Máy chủ MCP có thêm 7 công cụ chỉ đọc: `wifi_profiles` (không mật khẩu), `expiry_list`, `device_health`, `rogue_check`, `config_backups`
(che mật khẩu), `switch_health` (kết quả đã lưu – không hỏi switch), `config_audit` (từ bản sao lưu, che mật khẩu). `--expiry --check`,
`--device-health`, `--rogue`, `--switch-health`, `--cfg-audit` trả **mã thoát 6** khi có mục cần xử lý.

**Tốc độ Internet theo lịch & lỗ hổng đã công bố** (Hướng dẫn sử dụng mục 36, 37):

| Lệnh | Việc làm |
|---|---|
| `--speedtest [--server URL] [--plan 100/50] [--streams 4] [--seconds 10] [--json] [--no-save]` | Đo tải xuống / tải lên (HTTP(S) nhiều luồng), trễ khi rảnh & khi có tải (bufferbloat, RPM); `--plan` lưu gói cước Mb/s; lưu `speed/YYYY-MM.jsonl` |
| `--speed-history [--days 30] [--json]` | Lịch sử đo, % lần đạt ngưỡng (mặc định 80% gói) theo khung giờ: đêm · sáng · chiều · cao điểm 19–23h |
| `--speed-report <tệp.html> [--days 30] [--clean]` | Báo cáo gửi nhà mạng: % đạt theo khung giờ, lần dưới ngưỡng, trễ / jitter / mất gói từ lần đo đường truyền 3 chặng gần nhất |
| `--speed-schedule [--every N] [--peak on\|off]` | Lịch đo mỗi N giờ (0 = tắt) + mỗi giờ khung 19–23h (PRO) |
| `--speed-run-due` | Đo nếu đến lịch – Task Scheduler / cron gọi mỗi giờ (PRO); 2 lần liên tiếp dưới ngưỡng → gửi cảnh báo |
| `--cve <cpe:2.3:… \| ip \| khoá> [--refresh] [--json]` | Đối chiếu CVE (NVD CVE API 2.0) + danh mục CISA KEV cho thiết bị đã khai báo hoặc một CPE; nhớ đệm theo CPE 7 ngày (`--refresh` tra lại) |
| `--cve-set <ip\|khoá> (--cpe <cpe> \| --maker x --model y [--firmware z] [--part h\|o\|a]) [--name x]` | Khai báo hãng / sản phẩm / firmware → CPE 2.3 |
| `--cve-identify <ip>` | Nhận diện chỉ đọc (SNMP sysDescr với community đã cấu hình, UPnP, SSH, HTTP Server) → CPE đề xuất; theo phạm vi (mã 3) |
| `--cve-list [--json]` · `--cve-remove <ip\|khoá>` | Danh sách thiết bị đã khai báo / bỏ khỏi danh sách |
| `--cve-all [--refresh]` | Đối chiếu mọi thiết bị một lượt (PRO) |
| `--cve-auto on\|off` | Tự kiểm tra hằng ngày khi tNetKit đang mở / `--agent`, cảnh báo CVE KEV mới (PRO) |
| `--nvd-key - \| clear` | Khoá API NVD (miễn phí, 50 yêu cầu / 30 giây) – đọc từ đầu vào chuẩn: `echo <khoá> \| tNetKit-cli --nvd-key -`; lưu cục bộ, không ghi nhật ký |

Máy chủ MCP có thêm `internet_speed` (lần đo gần nhất + % đạt theo khung giờ; `run=true` đo ngay) và `known_vulnerabilities`
(CVE / KEV của thiết bị đã khai báo, `device=<ip | cpe>`). `--speedtest` trả **mã thoát 6** khi dưới ngưỡng gói cước, `--cve` / `--cve-all` khi có CVE KEV.
Kiểm thử không gọi mạng ngoài: `TNK_NVD_FILE` / `TNK_KEV_FILE` (tệp JSON mẫu), `TNK_NVD_URL` / `TNK_KEV_URL` (máy chủ giả).

**Bản quyền Pro** (dùng thử 30 ngày từ lần chạy đầu – Hướng dẫn sử dụng mục 21):

| Lệnh | Việc làm |
|---|---|
| `--license` \| `--machine-id` | Tình trạng Pro, tổ chức, hạn, danh sách tính năng PRO, mã máy (mã thoát 2 khi đang khoá) |
| `--activate <mã \| file.lic>` | Kích hoạt: mã ngắn `TNK-XXXX-XXXX-XXXX-XXXX` (online) hoặc mã dài `TNK1-…` / file `.lic` (không cần mạng) |
| `--deactivate` | Gỡ mã khỏi máy này (mã online: trả lại một chỗ máy) |

Khi khoá: `--scan --alert` / `--test-alert` không gửi ra ngoài, `--agent --target` bỏ quét định kỳ, `--monitor add` mục thứ 6,
`--serve --bind <ip mạng>`, `--speed-schedule --every N`, `--cve-all`, `--cve-auto on` trả mã thoát 4; máy nhận từ chối máy trạm thứ 11 (HTTP 402).

## 2. Tùy chọn khi quét

| Tùy chọn | Ý nghĩa |
|---|---|
| `--port-list quick\|common\|all\|none\|<danh sách>` | Cổng quét trên mỗi máy (mặc định `quick`) |
| `--threads N` | Số luồng (1–256) |
| `--timeout ms` | Thời gian chờ mỗi lần thăm dò |
| `--no-dns`, `--no-netbios` | Bỏ tra tên |
| `--no-trace` | Không dò đường (traceroute) tới Internet & mạng ở xa – lịch sử quét không có khoá `routes`, sơ đồ vẽ kiểu cũ |
| `--banners` | Đọc banner dịch vụ |
| `--csv f`, `--json f`, `--html f` | Xuất kết quả |
| `--clean` | Báo cáo HTML sạch – không ghi tên, logo, chân trang tNetKit; đơn vị / người lập lấy từ Cài đặt (PRO – chưa có Pro thì báo rồi xuất bản có tên tNetKit) |
| `--no-save` | Không lưu lịch sử / kho thiết bị |
| `--allow-public` | Cho quét địa chỉ công cộng (chỉ khi đã được phép) |
| `--lang vi\|en` | Ngôn ngữ đầu ra |

Biến môi trường `TNK_DATA` đổi thư mục dữ liệu.

## 3. Ví dụ

```
tNetKit-cli --ifaces
tNetKit-cli --scan 192.168.1.0/24 --port-list quick --html bao-cao.html
tNetKit-cli --ports 192.168.1.10 --port-list 22,80,443,3389 --banners
tNetKit-cli --ping router.lan -n 10
tNetKit-cli --wol AA:BB:CC:DD:EE:FF --bcast 192.168.1.255
tNetKit-cli --monitor add https://intranet.congty.local --name "Intranet" --every 120
tNetKit-cli --tls mail.congty.local:993
tNetKit-cli --agent --serve --target 192.168.1.0/24 --every 60
```

Quét định kỳ mỗi sáng 7:30 (Linux, cron):

```
30 7 * * 1-5  /opt/tnetkit/tNetKit-cli --scan 192.168.1.0/24 --html /srv/bao-cao/mang-$(date +\%F).html
```

## 4. Mã thoát

| Mã | Ý nghĩa |
|---|---|
| 0 | Thành công |
| 1 | Lỗi khác (không có trả lời, không kiểm tra được bản mới, gửi cảnh báo lỗi, `--monitor check` có mục mất kết nối…) |
| 2 | Tham số sai / không tìm thấy máy · `--doctor` có bước lỗi |
| 3 | Bị chặn vì ngoài phạm vi được phép |
| 4 | Cần tính năng PRO (hết dùng thử, chưa kích hoạt) – xem `--license` |
| 6 | Có mục cần xử lý: hạn dùng sắp / đã hết (`--expiry --check`), máy in / UPS lỗi (`--device-health`), DHCP / điểm phát lạ (`--rogue`), cổng switch / PoE có vấn đề (`--switch-health`), cấu hình còn mục mức cao (`--cfg-audit`), email tên miền cần sửa (`--email-check`), lệch giờ / chưa đồng bộ (`--ntp`), tốc độ dưới ngưỡng gói cước (`--speedtest`), có CVE đang bị khai thác – KEV (`--cve`, `--cve-all`) |

## 5. Docker / NAS – máy nhận chạy nền

`Dockerfile` + `docker-compose.yml` ở thư mục gốc mã nguồn (cùng cách bản máy chủ tFolderAudit): chạy `tNetKit-cli --agent
--with-collector --with-logs` = máy nhận kiểm kê máy trạm (TCP 8770) + bộ nhận syslog / SNMP trap + giám sát + cảnh báo, không cần
mở giao diện. `--with-collector` / `--with-logs` chỉ bật cho lần chạy đó (không đổi Cài đặt); lần đầu tự tạo mã đăng ký.

```
docker compose up -d                                  # Synology: Container Manager › Project › Create
docker compose exec tnetkit tnetkit --inv-token       # mã đăng ký cho agent máy trạm (--server <IP NAS>:8770)
docker compose exec tnetkit tnetkit --endpoints       # máy trạm đã báo cáo
docker compose exec tnetkit tnetkit --shares --csv /data/chia-se.csv   # chia sẻ cho tFolderAudit
```

Dữ liệu ở `./data` (cài đặt, mã đăng ký, `endpoints/`, `logs/`, `audit.log`). Cổng: 8770/tcp, syslog 514 → 1514 (UDP / TCP), trap
162 → 1162 (UDP) – thiết bị gửi tới IP của NAS. Cấu hình cảnh báo (Telegram / email / webhook – PRO): chép `settings.json` từ bản máy
tính vào `./data` hoặc sửa tay rồi khởi động lại container. Quét dải mạng định kỳ (PRO) cần thấy mạng LAN thật: `network_mode: host`
và thêm `--target 192.168.1.0/24 --every 60`. Bảng điều khiển web `--serve --bind 0.0.0.0` cho máy khác xem là PRO.
