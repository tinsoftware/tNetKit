# tNetKit – Bản dòng lệnh

`tNetKit-cli` (Windows: `tNetKit-cli.exe` cạnh `tNetKit.exe`; Linux: `tnkcli`) chạy không mở cửa sổ: dùng cho máy chủ, lịch quét định kỳ (cron, Task
Scheduler), hoặc ghép vào script. Dữ liệu (kho thiết bị, lịch sử, nhật ký) dùng chung với bản giao diện.

> ⚠️ Chỉ quét mạng bạn quản lý hoặc được cho phép bằng văn bản. Địa chỉ công cộng bị chặn (mã thóat 3) trừ khi thêm
> `--allow-public` hoặc đã cho phép trong Cài đặt. Mọi lần quét được ghi vào `audit.log`.

## 1. Lệnh

| Lệnh | Việc làm |
|---|---|
| `--ifaces` | Liệt kê card mạng: IP, mặt nạ, gateway, MAC, dải quét gợi ý |
| `--scan <dải>` | Quét dải: `192.168.1.0/24`, `192.168.1.10-50`, `10.0.0.5`, nhiều dải cách dấu phẩy |
| `--ports <máy> [--port-list cổng]` | Quét cổng một máy (`common` mặc định, `quick`, `all`, `22,80,8000-8100`) |
| `--ping <máy> [-n số]` | Ping (mặc định 4 lần) |
| `--subnet <ip/prefix>` | Máy tính subnet |
| `--wol <MAC> [--bcast ip]` | Gửi gói Wake-on-LAN |
| `--vendor <MAC>` | Tra nhà sản xuất theo MAC |
| `--history` | Các lần quét đã lưu |
| `--diff` | So sánh 2 lần quét gần nhất cùng dải |
| `--inventory` | Kho thiết bị |
| `--check-update` | Kiểm tra bản mới |
| `--version`, `--help` | Phiên bản, trợ giúp |

## 2. Tùy chọn khi quét

| Tùy chọn | Ý nghĩa |
|---|---|
| `--port-list quick\|common\|all\|none\|<danh sách>` | Cổng quét trên mỗi máy (mặc định `quick`) |
| `--threads N` | Số luồng (1–256) |
| `--timeout ms` | Thời gian chờ mỗi lần thăm dò |
| `--no-dns`, `--no-netbios` | Bỏ tra tên |
| `--banners` | Đọc banner dịch vụ |
| `--csv f`, `--json f`, `--html f` | Xuất kết quả |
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
```

Quét định kỳ mỗi sáng 7:30 (Linux, cron):

```
30 7 * * 1-5  /opt/tnetkit/tNetKit-cli --scan 192.168.1.0/24 --html /srv/bao-cao/mang-$(date +\%F).html
```

## 4. Mã thóat

| Mã | Ý nghĩa |
|---|---|
| 0 | Thành công |
| 1 | Lỗi khác (không có trả lời, không kiểm tra được bản mới…) |
| 2 | Tham số sai / không tìm thấy máy |
| 3 | Bị chặn vì ngoài phạm vi được phép |
