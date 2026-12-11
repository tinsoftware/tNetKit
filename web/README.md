# tNetKit – bản web

Bộ công cụ mạng trên trình duyệt tại **https://tnetkit.tinsoftware.net** (vi `/`, en `/en`, chọn công cụ bằng `?t=…`).
Cloudflare Worker + tài nguyên tĩnh, cùng khung với bản web tFolderAudit. Quét cả mạng LAN: bản máy tính (trang giới thiệu https://tinsoftware.net/app/tnetkit).

| `?t=` | Công cụ | Chạy ở |
|---|---|---|
| `subnet` | Máy tính subnet IPv4 / IPv6, chia mạng con | trình duyệt (`public/net.js`) |
| `mac` | Tra nhà sản xuất theo MAC (OUI) | trình duyệt, dữ liệu `public/oui.json` tải lười |
| `map` | Vẽ sơ đồ mạng (kéo thả, xuất PNG / SVG / JSON, nhập JSON, in) | trình duyệt (`public/mapedit.js`, `public/netmap.js`), lưu localStorage |
| `ip` | IP của tôi | Worker `/api/v1/myip` |
| `dns` | Tra DNS (A, AAAA, MX, TXT, NS, CNAME, SOA, SRV, CAA, PTR) | Worker `/api/v1/dns` |
| `web` | Kiểm tra web: chuyển hướng, tiêu đề bảo mật, điểm A–F | Worker `/api/v1/http` |
| `whois` | WHOIS qua RDAP (tên miền / IP / AS) | Worker `/api/v1/whois` |
| `ports` | Cổng mở ra Internet – **chỉ IP của chính người xem** | Worker `/api/v1/ports` |

## Chạy & kiểm thử

```bash
cd web
npm test              # node --test test/*.test.js – không cần mạng (fetch / connect giả)
npx wrangler dev      # http://localhost:8787
```

## Triển khai (Cloudflare)

1. Workers & Pages › Create › Worker tên **`tnetkit`** (trùng `name` trong `wrangler.jsonc`).
2. Worker › Settings › Builds › Connect repo **tinsoftware/tNetKit**: nhánh `main`, *Root directory* `web/`, *Deploy command* `npx wrangler deploy`.
3. Tên miền: `wrangler.jsonc` đã khai báo custom domain `tnetkit.tinsoftware.net` (zone `tinsoftware.net` phải ở cùng tài khoản Cloudflare) – lần triển khai đầu tự tạo bản ghi DNS & chứng chỉ.
4. Không cần khoá bí mật / binding. Cấu hình quản trị (SEO, noindex, ads.txt, mã chèn, khu vực chèn) đọc từ
   `GET https://tvietcalendar.tinsoftware.net/api/site?id=tnk` (bên tVietCalendar cần có mục `tnk`; chưa có thì dùng mặc định).

## API (`GET`, trả JSON `{ ok, … }`, lỗi `{ ok:false, code, msg }`)

| Đường dẫn | Tham số | Giới hạn / IP |
|---|---|---|
| `/api/v1/status` | – | – |
| `/api/v1/myip` | – (IP từ `CF-Connecting-IP`, ASN / vị trí từ `request.cf`) | 60 / phút |
| `/api/v1/dns` | `name`, `type` (nhập IP → tự tra PTR) – qua DNS-over-HTTPS `cloudflare-dns.com` | 60 / phút |
| `/api/v1/http` | `url` (http/https, cổng 80/443/8080/8443) – theo tối đa 8 chuyển hướng `redirect:'manual'` | 20 / phút |
| `/api/v1/whois` | `q` = tên miền / IP / `AS123` – qua `rdap.org` | 20 / phút |
| `/api/v1/ports` | `ports=22,80,…` (trong danh sách `PORTS` của `public/net.js`, ≤ 20) + `custom` (1 cổng, ≠ 25); cần tiêu đề `x-tnk-web: 1` | 5 / 10 phút |

Mã lỗi: `input`, `blocked`, `timeout`, `upstream`, `rate` (kèm `Retry-After`), `noip`, `private`, `forbidden`, `nodata`, `notfound`, `method`.

An toàn: CSP chỉ `'self'` (mọi gọi ngoài qua Worker); chặn SSRF – IP nội bộ / loopback / link-local / CGNAT / multicast / dành riêng,
`localhost`, `.local`, `.lan`, `.internal`, `.home.arpa`…, tên một nhãn, và tên miền phân giải ra IP nội bộ (kiểm tra lại ở mỗi bước chuyển hướng);
kiểm tra cổng không nhận IP đích – luôn là IP người xem; timeout 8 giây (mỗi cổng 3 giây, 6 cổng song song). Giới hạn lượt nằm trong
bộ nhớ từng isolate (đơn giản, không tuyệt đối). Không lưu truy vấn hay IP; WHOIS không trả email / điện thoại liên hệ.

## Sơ đồ mạng – định dạng JSON chung với bản máy tính (`src/tnk_netmap.pas`)

```json
{"app":"tNetKit","kind":"netmap","v":1,"title":"Sơ đồ mạng",
 "nodes":[{"id":"n1","type":"router","label":"Router","ip":"192.168.1.1","mac":"","vendor":"","note":"","x":400,"y":120}],
 "links":[{"a":"n1","b":"n2","kind":"lan","label":""}]}
```

`type`: internet, router, switch, ap, firewall, server, pc, printer, camera, nas, phone, iot, network, vm, cloud, unknown (lạ → unknown).
`kind` dây: lan | wifi | wan | vpn. `x`, `y` là tâm nút (px logic); thiếu toạ độ → tự sắp xếp dạng cây.

## Dữ liệu OUI

`public/oui.json` ({"AABBCC":"Vendor"}, khoá 6 / 7 / 9 chữ hex = MA-L / MA-M / MA-S) sinh từ gói npm **oui-data** (IEEE, BSD-2-Clause):

```bash
npm run oui    # = npm i --no-save oui-data && node scripts/build-oui.mjs
```

## Tệp

`src/worker.js` định tuyến · `src/page.js` trang + chữ vi/en + SEO · `src/api.js` API · `public/app.js` khung công cụ ·
`public/net.js` lõi IP / MAC / cổng · `public/netmap.js` lõi sơ đồ · `public/mapedit.js` trình soạn sơ đồ · `public/icons.js` biểu tượng Lucide ·
`public/theme.js` sáng / tối (cookie `ts_theme`) · `public/fonts/` Chakra Petch + Exo 2 (SIL OFL) · `public/og-*.jpg` ảnh chia sẻ.
