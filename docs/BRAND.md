# Thương hiệu tinsoftware

> **Trích từ TS-SKILL** (`.claude/skills/ts-skill/SKILL.md`, mục 1–2, 5) – nguồn gốc là TS-SKILL; sửa ở đó rồi cập nhật file này. Bản giống hệt ở repo `tinsoftware/tinsoftware.net`.

## Tên gọi
| Tên hiển thị | Là gì | Địa chỉ | Tên miền ngắn |
|---|---|---|---|
| **tinsoftware** | nhà phát triển, trang chủ tinsoftware.net | https://tinsoftware.net | – |
| **tVietCalendar** | app lịch chính – "Lịch bloc Âm – Dương & Lịch Công giáo Việt Nam", phiên bản 3.0 | https://tvietcalendar.tinsoftware.net | `l.tinsoftware.net` |
| **tKaraokeList** | tra mã & hát karaoke, phòng hát cùng bạn bè | https://tkaraokelist.tinsoftware.net | `k.tinsoftware.net` |
| **tThiLaiXe** | ôn thi giấy phép lái xe | https://thilaixe.tinsoftware.net | `x.tinsoftware.net` |
| **tGioThanhLe** | giờ Thánh Lễ các nhà thờ Việt Nam | https://giothanhle.tinsoftware.net | `c.tinsoftware.net` |
| **tBox** | kho tool tinsoftware | https://tbox.tinsoftware.net | `b.tinsoftware.net` |

- "tviet", "tkara", "thome", "tlx", "tgtl" chỉ là viết tắt nội bộ – **không** hiện trên giao diện, trang web, ấn phẩm.
- Nhà phát triển ghi **tinsoftware** (có link https://tinsoftware.net) – không ghi "TIN Software". Email công khai: `tinsoftware89@gmail.com`.

## Cách viết chữ thương hiệu
- **tinsoftware:** viết liền, chữ thường, **một dòng** (`white-space: nowrap`, không `text-transform`). `tin` **đỏ `#F87171` trên nền sáng, vàng `#FDE047` trên nền tối**; `software` xanh dương `#3d9bff`.
- **Tên app** (tVietCalendar, tKaraokeList, tThiLaiXe, tGioThanhLe, tBox): chữ `t` cùng màu với `tin` (đỏ nền sáng / vàng nền tối), phần sau xanh `#3d9bff`. Tên app lớn và nút dùng phông **Chakra Petch**.
- **Biểu tượng nhận diện phụ của tBox: tia sét** (Lucide `Zap` nét viền – không dùng emoji ⚡; cũng là biểu tượng nút Tiện ích trong tVietCalendar), nhấp nháy nhẹ như nút Hôm nay của tVietCalendar (tắt khi máy bật giảm chuyển động); thay cho dấu "–" ở "tBox ⚡ kho tool tinsoftware": đặt sau chữ "tBox" ở logo trang tBox (màu như chữ `t`: đỏ nền sáng / vàng nền tối), link "tBox" trên thanh top tinsoftware.net (vàng `#FDE047`), tiêu đề khu tBox và mục tBox trên tinsoftware.net (nền sáng dùng hổ phách `#f5b301` cho dễ thấy).
- Nút hành động chính viết HOA: VÀO PHÒNG HÁT, VỀ NHÀ (tKaraokeList), VÀO HỌC, VÀO THI (tThiLaiXe).

## Bộ màu nhận diện (logo – đã chốt)
| Màu | Mã | Dùng |
|---|---|---|
| Xanh dương | `#60A5FA` | logo chính (cùng đỏ, đỏ → xanh) – nền sáng |
| Đỏ | `#F87171` | logo chính; chữ `tin` / `t` trên nền sáng |
| Vàng | `#FDE047` | logo phụ (vàng → xanh) – nền tối; chữ `tin` / `t` trên nền tối |
| Xanh lá | `#3E8C66` | màu chủ đề mặc định tVietCalendar; dữ liệu cá nhân / Yêu thích |

Màu logo **chỉ** dành cho logo & nhận diện – màu chữ / nút giao diện xem [`DESIGN.md`](DESIGN.md).

## Logo & tệp
- Logo tinsoftware: nền sáng bản đỏ (`tvc-tinsoftware-light-512.png`, `img/logo-light.png`), nền tối bản vàng (`tvc-tinsoftware-512.png`, `img/logo.png`); `favicon.svg` của tinsoftware.net tự đổi theo `prefers-color-scheme`.
- Icon app tVietCalendar: `public/icons/tvc-logo.svg`, `tvc-*.png` (dùng chung sáng / tối); app khác: `public/icons/kara-*`, `lx-*`, `gtl-*`, `tbox*`.

## Tên miền ngắn trong ấn phẩm
- Dùng cho link chia sẻ, mã QR, ảnh, video, ấn phẩm, lời giới thiệu. **Không** dùng cho canonical, og:url, sơ đồ trang, đăng nhập, API.
- **In ấn, video, chữ trên hình, lời dẫn: viết HOA chữ đầu** cho dễ đọc (tránh nhầm l / I / 1): `L.tinsoftware.net`, `K.`, `X.`, `C.`, `B.`. Phần đường dẫn sau tên miền vẫn chữ thường. Link chia sẻ trong app giữ chữ thường.
- VD lời dẫn video: "Truy cập K.tinsoftware.net để vào nhanh tKaraokeList".

## Lời giới thiệu chung
- tVietCalendar: miễn phí; quảng cáo **ở mức hạn chế để có kinh phí duy trì**; dữ liệu cá nhân mã hoá, đồng bộ vào Google Drive của chính người dùng.
- Số liệu nêu ra phải đúng dữ liệu thật (VD 3.898 nhà thờ, ~98.000 mã karaoke, 2.224 câu danh ngôn) – lấy từ dữ liệu, không ước đoán.
- Nhãn sản phẩm: "Mới · Miễn phí" (không ghi "Tên miền riêng").

## Liên kết chéo
- Danh sách app & chân trang đồng bộ giữa tinsoftware.net và các app (`src/core/eco.ts` ↔ `src/index.html` bên tinsoftware.net); liên kết sang tên miền khác mở cửa sổ mới.
- Liên hệ & Ủng hộ: 3 nhóm cố định Liên hệ · Ủng hộ · Mời cà phê – sửa ở Quản trị › Giới thiệu.
