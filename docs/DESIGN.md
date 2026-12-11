# Quy chuẩn giao diện

> **Trích từ TS-SKILL** (`.claude/skills/ts-skill/SKILL.md`, mục 3) – nguồn gốc là TS-SKILL; sửa quy tắc thì sửa ở đó rồi cập nhật file này. Dùng chung tVietCalendar, tKaraokeList, tThiLaiXe, tGioThanhLe, tBox, tinsoftware.net.

## Nguyên tắc
- **Thiết bị ưu tiên:** điện thoại **400px** và máy tính **1280px**; điện thoại xoay ngang (`src/app/orient.ts`); TV điều khiển bằng remote (`?tv=1`, `src/app/tvnav.ts`). **Không cuộn ngang trang.**
- **Sáng / tối** đều phải đọc rõ; chữ tiếng Việt đủ dấu; nhãn ngắn gọn.
- **Cỡ chữ người dùng chọn** (Cài đặt › Giao diện › Cỡ chữ: Nhỏ · Vừa · Lớn · Rất lớn – `src/app/textsize.ts`): chữ nhỏ tăng nhiều, chữ lớn gần như giữ; tờ lịch trang chủ chỉ đổi khi bật "Áp dụng cả tờ lịch" (tối đa Lớn). Giao diện mới phải chịu được mức Rất lớn ở 400px.

## Biểu tượng
- **Lucide** cho mọi nút, tiêu đề, thẻ, nhãn, trạng thái.
- Emoji ở đầu chữ được `src/app/iconize.ts` đổi sang Lucide – emoji mới phải thêm vào bảng `MAP` (test `tests/icons.test.ts`). Biểu tượng tiện ích: `panelIcon()` (`src/app/icons.ts`).
- tinsoftware.net: trường `icon` trong `data/tools.json` là phần bên trong `<svg>` Lucide.
- Emoji chỉ giữ cho **nội dung**: con giáp, quân cờ / hình trong game, ký hiệu hoàng đạo / tôn giáo, chấm màu mang nghĩa.

## Màu dùng trong giao diện
| Vai trò | Màu | Ghi chú |
|---|---|---|
| Chủ đề mặc định tVietCalendar | `#3E8C66` | `--c`, người dùng đổi được (Cài đặt › Giao diện) |
| **Dữ liệu cá nhân / Yêu thích** | `#3E8C66` | `--my`, `--fav` – một màu cho cả sáng/tối |
| Ngày nghỉ, Chủ nhật, ngày lễ | `#d0202a` | |
| Màu logo (`#60A5FA`, `#F87171`, `#FDE047`) | – | **chỉ** cho logo & nhận diện, không dùng làm màu chữ/nút (không đủ tương phản trên nền sáng) – xem [`BRAND.md`](BRAND.md) |

### Dữ liệu cá nhân tô xanh lá
- Chỉ tô thứ người dùng **tự nhập / tự chọn** và được sao lưu – đồng bộ (sự kiện, câu của tôi, câu yêu thích, ghim…).
- Lớp: `.my`, `li.my` (chỉ dòng đầu), `.my-in` (ô nhập), `.not-my` (loại trừ), `.my-opts` (chỉ tô khi bật), `.my-box`, `.my-kv`, `.my-ph` / `.my-img` (viền ảnh); sao Yêu thích: `.hub-favt`, `.kr-star`, `.dk-star`, `.kn-star`, `.gx-star`, `.wc-pin`.
- Không tô: nhắc chung (mùng 1, rằm, ngày chay chung – chỉ tô ô chọn khi bật), sao đánh giá ★ địa điểm, sao Hoàng đạo.

## Thành phần chung
- **Nút Tài khoản / Đăng nhập** ở app riêng: lục giác dẹt bo góc, nền `#3E8C66`, chữ trắng (`.acc-chip`, `ACCOUNT_CSS`, `ACC_HEX_CLIP` – `src/core/eco.ts`).
- **Nút Quản trị:** lục giác đều, biểu tượng quản trị ở giữa (`.hub-qt`, `src/app/adminlink.ts`) – chỉ hiện với quản trị viên.
- **Danh sách tiện ích gợi ý** ở app riêng hiển thị **lục giác** như tinsoftware.net (`hexGrid` / `HEX_CSS` – eco.ts). Chân trang app riêng canh giữa, có đường kẻ trên.
- **Ảnh chia sẻ:** khung tinsoftware (`src/app/shareframe.ts`) – khổ 4:5, 9:16, 1:1, có tên tool, nội dung, thanh tên app + liên kết + mã QR, lục giác logo.
- **Tab / thẻ trong tool:** thanh `.seg`; chế độ con dạng `.seg` phụ ngay dưới (VD Công cụ ảnh › Cắt: Khung | Lưới).
- **Nền trời & hiệu ứng tự động:** `src/core/sky.ts`, `src/app/sky.ts`, `src/styles-sky.css`; quản trị ở Quản trị › Thương hiệu › Trang chủ; người dùng tắt ở Cài đặt › Giao diện.

## Phông chữ
- Mặc định cả hệ sinh thái: **Chakra Petch** (tiêu đề, tên app, nút) + **Exo 2** (nội dung) – `id: 'system'` trong `src/app/fonts.ts`; trang Worker: `ECO_FONT_LINK` / `ECO_FONT_CSS` (eco.ts).
- Trên trang Worker viết `font:` kèm `"Chakra Petch","Exo 2"` (shorthand `system-ui` sẽ đè phông).
- Quản trị đổi được (Thương hiệu › Phông chữ mặc định; tinsoftware.net có phông riêng).

## Tiêu đề thẻ trình duyệt
- App / tool đang mở: **tên app đứng đầu** `<app> • <tool>` (`setTitle` trong `src/app/main.ts`).
- Trang nội dung cho Google (bài hát, câu hỏi thi, nhà thờ theo giáo phận, câu danh ngôn…): **nội dung trước, tên app sau**.

## Kiểm tra giao diện
Playwright ở 400px và 1280px (ảnh chụp để ngoài repo); thử cả sáng / tối khi đổi màu; thử cỡ chữ Rất lớn khi thêm màn hình mới.
