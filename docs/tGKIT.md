# tGKIT – bộ giao diện chung cho app máy tính tinsoftware

> Áp dụng cho mọi app PC (Windows / macOS / Linux, Lazarus / Free Pascal): **tFolderAudit**, **tVideoAuto**, **tNetKit**, **tCleanKit**, **tMediaKit**, **tCamKit**, **tDesKit** và các app sau này.
> Bản gốc nằm ở `tinsoftware/tFolderAudit` (`docs/tGKIT.md`), chép y nguyên sang `docs/tGKIT.md` của từng app PC.
> TS-SKILL mục 3b trỏ về đây. Thương hiệu (màu logo, chữ **t**, phông) theo `docs/BRAND.md`. File này chỉ nói phần **giao diện app PC**.
> Sửa quy tắc thì sửa bản gốc trước, rồi chép sang các app.

## 1. Nguyên tắc
- **Một giao diện cho mọi app.** Cùng thanh đầu, nút, màu, phông, hộp thoại, cửa sổ hướng dẫn, thanh trạng thái. Người dùng quen một app là dùng được app kia.
- **Vừa mọi màn hình.** Thử ở **1400×1000** và màn hình thấp **1280×620**. Không hộp thoại nào được cao quá vùng làm việc. Phần dài thì **cuộn**, còn nút hành động luôn **cố định** và luôn thấy.
- **Không ô vuông.** Chữ hiển thị phải có trong phông. Ký hiệu thì vẽ bằng biểu tượng Lucide, hoặc dùng phông ký hiệu (xem mục 4).
- **Chỉ đọc là mặc định.** Thẻ xem / kiểm tra không sửa dữ liệu. Thao tác sửa đổi nằm ở chỗ riêng, luôn có: chạy thử, xác nhận, nhật ký, hoàn tác nếu được.
- **Tên thật.** Giao diện ghi tVietCalendar, tinsoftware.net, tFolderAudit, tVideoAuto, không dùng viết tắt. Không ghi tên sản phẩm tham khảo.

## 2. Màu (`*_brand.pas` → `Clr*` trong `*_ui.pas`)
| Tên | Mã | Dùng cho |
|---|---|---|
| `HexNavy` | `#0F172A` | thanh đầu, đầu hộp thoại, nút nền tối |
| `HexInk` | `#0F172A` | tiêu đề, chữ đậm |
| `HexText` | `#334155` | chữ nội dung |
| `HexMuted` | `#64748B` | chữ phụ, ghi chú, đường dẫn |
| `HexLine` | `#E2E8F0` | đường kẻ, viền |
| `HexSoft` | `#F1F5F9` | nền chân hộp thoại, nền phụ |
| `HexPrimary` | `#2563EB` | nút chính, link, mục đang chọn |
| `HexWarn` | `#D97706` | cảnh báo, lưu ý bản quyền |
| `HexDanger` | `#DC2626` | lỗi, xoá |
| `HexOk` | `#15803D` | thành công, trạng thái bật |
| `HexTDark` / `HexTLight` / `HexBlue` | `#FDE047` / `#F87171` / `#3d9bff` | **chỉ** cho logo & tên app: chữ **t** vàng trên nền tối, đỏ trên nền sáng; phần còn lại xanh |

Không dùng màu logo làm màu chữ hay màu nút, vì không đủ tương phản trên nền sáng.

## 3. Phông & cỡ chữ
- **Chakra Petch** (tiêu đề, tên app, nút, số) + **Exo 2** (nội dung). Hai phông này đóng gói trong exe và đăng ký lúc chạy (`RegisterBrandFonts`). Hàm `UIFontHead` / `UIFontBody` tự lùi về phông hệ thống nếu đăng ký lỗi.
- **Cỡ giao diện** (nút **Aa** ở thanh đầu): 90–175%, mặc định **110%** (`UI_ZOOMS`, `UiZoom`). Mọi kích thước đều đi qua hàm DPI + cỡ:
  - `S(px)` cho khoảng cách và kích thước;
  - `FS(pt)` cho cỡ chữ.

  **Không viết số pixel trần.**
- Đổi cỡ **áp dụng ngay** như đổi ngôn ngữ (mục 10) – không hỏi mở lại app.
- Phông chữ đơn cách (mã, dòng lệnh): Windows `Consolas`, các hệ khác `DejaVu Sans Mono`.

## 4. Ký hiệu & biểu tượng – tránh ô vuông
- **Biểu tượng Lucide** cho mọi nút, thẻ, nhãn và trạng thái. Bộ biểu tượng được dựng sẵn thành PNG nhiều cỡ, mỗi cỡ một màu (`W` trắng · `D` đậm · `M` mờ · `B` xanh · `R` đỏ…), đóng gói trong `.res` và vẽ bằng `DrawIcon`.
  - Muốn thêm biểu tượng thì thêm tên vào bảng `ICONS` của script sinh tài nguyên, rồi dựng lại `.res`.
  - Tên phải có trong bảng `ICONS` (đúng tên Lucide); tên chưa đóng gói sẽ không hiện – dùng tên đã có (VD `book-open`, `file-text`, `refresh-cw`).
- **Exo 2 / Chakra Petch thiếu** các ký hiệu sau, nên khi vẽ bằng hai phông này chúng thành **ô vuông**:
  - mũi tên `← ↑ → ↓ ↔ ↗ ↳`;
  - hình `▸ ▾ ● ★ ✕ ⬆`;
  - `⚠ ⚡ ⛔ ⓘ`;
  - nét khung `─ │ └ ├`;
  - `∪ ⋯`, chữ CJK và emoji.
- Cách xử lý, theo thứ tự ưu tiên:
  1. Dùng **biểu tượng Lucide** (`DrawIcon`) thay cho ký hiệu.
  2. Hình đơn giản thì **vẽ bằng `Canvas`**. Ví dụ tam giác mở / gập dùng `Polygon`.
  3. Văn bản tự vẽ (`TextOut`) có ký hiệu thì đổi sang **phông ký hiệu** riêng cho ký hiệu đó:
     - Windows: `Segoe UI Symbol`;
     - hệ khác: `DejaVu Sans`.

     Cửa sổ hướng dẫn tách ký hiệu thành token riêng (`SymLen` + `gfSym`: byte UTF-8 `E2 86..` trở lên, hoặc `F0 ..`).
  4. Nhãn / menu của hệ điều hành (TLabel, TMenuItem) thường tự lùi phông. Dù vậy, vẫn nên tránh ký hiệu trong chữ giao diện.
- **Emoji** chỉ dùng trong nội dung, như tin nhắn Telegram hay bài hướng dẫn. Không dùng emoji trên nút hay nhãn.

## 5. Thanh đầu (`T*Header`)
- Nền `Navy`, cao `S(60)`. Bên trái là logo lục giác + tên app (chữ **t** vàng `HexTDark`, phần còn lại xanh, Chakra Petch đậm) + câu giới thiệu ngắn ở dòng dưới (chữ mờ).
- **Tiêu đề cửa sổ không ghi phiên bản** (Chuẩn tKit 12/2026): `<Tên app> – <câu giới thiệu>` (VD *tFolderAudit – Dung lượng & phân quyền thư mục*); phiên bản chỉ ở nút phiên bản trên thanh đầu và hộp Giới thiệu (cả khi đổi ngôn ngữ / đổi chế độ app).
- **Bấm logo / tên app (góc trái) = mở hộp Giới thiệu** (như nút Giới thiệu): con trỏ bàn tay, `Hint` "Giới thiệu <app>". Cả khối logo + tên + câu giới thiệu là vùng bấm.
- Bên phải, từ trái sang phải – 3 nhóm:
  1. **Trạng thái:** **nút phiên bản** (luôn hiện, có chữ – xem dưới, **đầu dãy**, gần logo) · nút trạng thái của app nếu có (VD
     *Quyền quản trị* đang chạy quyền gì)
  2. **Thao tác riêng của app** (VD Hồ sơ báo cáo · XUẤT BÁO CÁO)
  3. **Nhóm biểu tượng chung:** Ngôn ngữ (VI / EN) · Cỡ chữ (Aa) · Hướng dẫn (F1) · Giới thiệu · Cài đặt (Ctrl+,) – ngoài cùng bên phải

  Nhóm 3 là **nút nền tối chỉ có biểu tượng** (`IconOnly`), tên nút hiện khi rê chuột (`Hint`). Nút phiên bản đứng đầu để vị trí cố định
  ở mọi app (không xê dịch theo số nút thao tác), tách khỏi nút hành động (cam / đỏ không bị nhầm là nút bấm thao tác).
- **Nút phiên bản (Chuẩn tKit 12/2026 – cố định, thay cho nút "Cập nhật" chỉ hiện khi có bản mới):** chữ = phiên bản đang dùng, màu = tình trạng cập nhật.
  Biểu tượng Lucide trước chữ, `Hint` ghi đủ câu. Trạng thái tính lại sau mỗi lần kiểm tra (tự động lúc mở app, nút Kiểm tra bản mới, sau khi tải xong):

  | Trạng thái | Màu nền | Chữ trên nút | Bấm vào |
  |---|---|---|---|
  | Đang là bản mới nhất | xanh lá `Ok` | `check` · **1.0.24** | hộp Giới thiệu, dòng "Đang dùng bản mới nhất · kiểm tra lúc …" + nút Kiểm tra lại |
  | Có bản mới – chờ cài (vừa phát hiện, hoặc đã tải xong chờ khởi động lại) | cam `Warn` | `cloud-download` · **Có bản 1.0.25** / `rotate-cw` · **Khởi động lại để cập nhật** | bảng cập nhật (Có gì mới + **Cập nhật ngay**) / hỏi khởi động lại ngay |
  | Bản đang dùng đã cũ – có bản mới hơn **từ 30 ngày** hoặc **cách từ 2 bản** (hoặc bản mới đánh dấu bảo mật) mà chưa cài | đỏ `Err` | `triangle-alert` · **1.0.20 · đã cũ** | bảng cập nhật, dòng đầu nêu lý do (cũ bao lâu, cách mấy bản) |
  | Chưa kiểm tra / không có mạng / tắt tự kiểm tra | nền tối thường (như nút biểu tượng) | **1.0.24** | kiểm tra ngay rồi xử lý như các dòng trên; lỗi mạng thì báo trong `Hint` + hộp nhỏ |

  - Bảng cập nhật dùng chung một hộp thoại cho nút phiên bản, nút Kiểm tra bản mới ở Giới thiệu và Cài đặt › Bản quyền & cập nhật.
  - Không tự cài khi người dùng chưa bấm (trừ khi bật *Tự cài bản mới* trong Cài đặt). Bản quản lý bằng gói hệ thống (.deb) thì bảng
    cập nhật ghi lệnh / nút mở trang tải thay vì tự thay file.
  - Thiếu chỗ (nút đầu dãy chạm vùng logo): nút phiên bản thu còn biểu tượng + số phiên bản; không bao giờ ẩn hẳn.
  - Chữ dịch được (`_('Có bản %s')`, `_('đã cũ')`…); màu theo `Clr*` của `*_ui.pas`, không dùng màu logo.
- Hộp thoại dùng cùng thanh đầu đó, làm phần đầu hộp thoại.

## 6. Nút (`T*Button`)
| Kiểu | Dùng cho |
|---|---|
| `bkPrimary` | hành động chính, **một** nút mỗi khung; chữ HOA (`Upper := True`), ví dụ ĐÓNG, LƯU, QUÉT |
| `bkLight` | nút thường (nền trắng, viền) |
| `bkDark` | nút trên thanh đầu nền tối |
| `bkGhost` | nút phụ, ít nổi |
| `bkWarn` / `bkOk` | cập nhật / xác nhận đã xong |

- Nút có biểu tượng Lucide bên trái chữ. Gọi `FitWidth` để nút rộng vừa chữ, nên không đặt bề rộng cố định cho nút có chữ dịch được.
- Cao `S(36)` trong hộp thoại, bo góc. Nút chính nằm bên **phải**, nút phụ nằm bên **trái** chân hộp thoại.

## 7. Hộp thoại – mẫu chuẩn (ví dụ Giới thiệu)
```
┌──────────────── thanh đầu (alTop, S(60)) ────────────────┐
│ nội dung: TScrollBox (alClient, không viền,              │
│ ẩn thanh cuộn ngang, cuộn dọc Tracking) – nhãn tự xuống  │
│ dòng, chiều cao đo trước bằng Canvas                     │
├──────── chân cố định (alBottom, S(60), nền Soft, ────────┤
│ [Nút phụ] [Nút phụ]                kẻ 1px Line)  [ĐÓNG]  │
└──────────────────────────────────────────────────────────┘
```
- Chiều cao: `ClientHeight := Min(đầu + nội dung + chân, Screen.WorkAreaHeight * 85 div 100 - S(40))`. Nội dung ngắn thì hộp vừa khít; màn hình thấp thì phần nội dung cuộn, chân vẫn thấy.
- **Bề rộng hộp Giới thiệu: 640px** – `w := Min(S(640), Screen.WorkAreaWidth - S(40))` (mọi app tKit giống nhau; đủ cho dòng tác giả,
  dòng Ủng hộ và hai link Hướng dẫn mà không xuống dòng ở 100 %; màn hình hẹp / phóng to thì co theo màn hình). Hộp thoại khác giữ bề rộng
  riêng (520–600px).
- Bề rộng nội dung = bề rộng hộp − lề 2×`S(24)` − `S(16)` chừa chỗ thanh cuộn.
- **Đo trước khi đặt.** Nhãn chưa hiện thì `AutoSize` chưa tính được, nên bề rộng là 0 và các nhãn đè lên nhau. Vì vậy:
  - đo bằng `TBitmap.Canvas` cùng phông (`TextWidth`, chiều cao theo số dòng xuống);
  - panel chân phải `SetBounds(0, 0, w, h)` trước khi đặt nút neo phải, nếu không nút sẽ nằm ngoài khung.
- Nút ĐÓNG neo phải (`Anchors := [akTop, akRight]`).
- **Giới thiệu** gồm, theo thứ tự:
  1. Phiên bản · hệ điều hành
  2. Mô tả ngắn
  3. **Khối tác giả** – nền `Soft`, viền `Line` bo góc, vạch màu `Primary` 3px bên trái (tách khỏi phần mô tả), gồm 2 dòng có biểu tượng đầu dòng:
     dòng tác giả `code-xml` · `Phát triển bởi tinsoftware · tinsoftware.net · email` (link gạch chân, bỏ `https://`) và dòng Ủng hộ (mục 4)
  4. **Ủng hộ – đúng một dòng ngay dưới dòng tác giả, trong khối tác giả** (phần trong ngoặc không vừa thì xuống dòng, thẳng hàng chữ): biểu tượng `heart` đỏ · "Thấy app hữu ích?" · **Ủng hộ tinsoftware** (link đậm) · "(cà phê giúp code chạy nhanh hơn)" chữ mờ (bản mẫu `src/tfa_aboutform.pas`)
  5. **Hướng dẫn** – tiêu đề riêng; các link **cùng một dòng** dưới tiêu đề, mỗi link có biểu tượng: `book-open` Hướng dẫn sử dụng (F1)    `square-terminal` Hướng dẫn dòng lệnh (app có CLI)
  6. Quyền riêng tư + nơi lưu dữ liệu
  7. Mục riêng của app (bản quyền nội dung, Pro…)
  8. Phím tắt
  9. Dòng lệnh, phông & giấy phép biểu tượng (chữ mờ)

  Chân hộp thoại: **Kiểm tra bản mới** (+ nút riêng của app như Kích hoạt Pro) · **ĐÓNG**. Mở được từ nút Giới thiệu, **bấm logo góc trái**
  và nút phiên bản (khi đang là bản mới nhất).
- **Ủng hộ (Donate) – Chuẩn tKit 12/2026**, gọn và không làm phiền:
  - Chỉ **một dòng trong hộp Giới thiệu, ngay dưới dòng tác giả**: biểu tượng Lucide `heart` + *"Thấy app hữu ích? Ủng hộ tinsoftware (cà phê giúp code chạy nhanh hơn)"* –
    chữ "Ủng hộ tinsoftware" là link tới **tinsoftware.net/gioi-thieu#lien-he** (EN *"Find it useful? Support tinsoftware (coffee makes the code run faster)"* · `/en/about#lien-he`).
  - **Không ghi số tài khoản / ví trong app**: tài khoản ngân hàng, MoMo, Buy Me a Coffee, PayPal… soạn một chỗ ở Quản trị › Giới thiệu ›
    Liên hệ & Ủng hộ (TS-SKILL mục 3) – đổi tài khoản không phải phát hành lại app.
  - Câu trong ngoặc vui nhẹ nhưng **không được gợi ý ủng hộ để có tính năng / mở khoá** (không bắt buộc, không liên quan Pro).
  - Không thêm nút ở chân hộp thoại, không hộp thoại nhắc, không hiện ở thanh đầu / thanh trạng thái, không gắn với số lần mở app.
  - **Ủng hộ ≠ mua Pro**: không mở khoá tính năng, không thay mã kích hoạt; ai cần Pro thì nút Kích hoạt Pro / trang mua riêng. Đã có Pro vẫn hiện dòng này.
  - Bản phát hành qua cửa hàng (Microsoft Store, Mac App Store…) **ẩn dòng Ủng hộ** (cửa hàng cấm thanh toán ngoài – giống `storeApp` của tVietCalendar).
- Hộp xác nhận thao tác sửa đổi: nêu rõ số lượng / phạm vi, nút chính ghi đúng hành động (ví dụ XOÁ 12 FILE). Có chạy thử thì hiện kết quả chạy thử trước.
- Mỗi hộp thoại có biến môi trường để chụp ảnh / kiểm thử (`TFA_DEMO=about`, `TVA_DLG=about`…). CI chụp ảnh Windows để kiểm tra.

## 8. Cửa sổ hướng dẫn trong app
- Bấm **Hướng dẫn** hoặc **F1** mở cửa sổ trong app; không cần mạng, không mở trình duyệt.
- Bên trái:
  - nút **Sử dụng** / **Dòng lệnh**;
  - ô tìm (Enter = tìm tiếp);
  - **mục lục** (TTreeView, nhấp là nhảy tới mục, mục đang xem được tô);
  - chọn ngôn ngữ;
  - "Mở trong trình duyệt (in)".
- Bên phải là khung tự vẽ: tiêu đề Chakra Petch, nội dung Exo 2, khối mã có nút sao chép, bảng, ảnh minh hoạ theo ngôn ngữ.
- F1 mở **đúng mục của thẻ đang xem** (tham số `Anchor`). Gọi từ hộp thoại modal thì cửa sổ hướng dẫn cũng modal; ngoài ra chỉ giữ một cửa sổ.
- Nguồn: `docs/huong-dan-su-dung.md` (vi) + `docs/user-guide.md` (en, dùng đúng tên giao diện tiếng Anh). Đổi tính năng thì sửa **cả hai bản**, rồi chạy script sinh tài liệu (md → khối dòng nhúng vào app).
- Định dạng khối: mỗi dòng một khối, các trường cách nhau bằng TAB.
  - Loại khối: `H1` · `H2 id` · `H3 id` · `P` · `LI` · `OL n.` · `C`…`/C` · `IMG tên chú_thích` · `TR`…`/T`.
  - Trong chữ giữ nguyên `**đậm**`, `*nghiêng*` và `` `mã` ``.

## 9. Thanh trạng thái & ô giới thiệu app
- Bên trái: trạng thái, tiến trình, số liệu (dung lượng ổ + thanh %…).
- Bên phải: **ô giới thiệu app tinsoftware** (`TPromoSlot`, kiểu 1 hoặc 2 dòng) theo TS-SKILL mục 3b. Không gửi dữ liệu, không tải quảng cáo từ mạng, ẩn được bằng chuột phải.

## 10. Ngôn ngữ (i18n)
- Chữ hiển thị viết tiếng Việt trong `_('…')`. Sau khi sửa, chạy `python3 scripts/i18n.py`, dịch các mục mới trong `lang/en.po` theo `docs/thuat-ngu.md`, rồi chạy `--check` (CI cũng chạy).
- Chuỗi kỹ thuật (tên phông, mã, mẫu định dạng) thì thêm `{noi18n}` cuối dòng.
- **Đổi ngôn ngữ và cỡ chữ áp dụng ngay, không mở lại app** (Chuẩn tKit 12/2026 – quy tắc chung mọi app tKit; mẫu tham chiếu
  **tNetKit** PR #61 – `RebuildUI`, `tnk_uistate`, `tnk_services` – và **tFolderAudit** – `tfa_main.RebuildUI`, `tfa_uistate`,
  `tfa_services`; thêm **tDesKit** PR #7 cho cửa sổ nổi). Giao diện dựng bằng mã nên đổi = **dựng lại toàn bộ giao diện**:
  - **Trong CÙNG cửa sổ chính** – không tạo form mới (giữ vị trí / kích thước / phóng to, `Application.MainForm`, khay hệ thống,
    khoá một cửa sổ). Trình tự: chụp trạng thái người dùng chọn / gõ (`TUiSnap`: duyệt cây component theo Owner, khoá =
    đường dẫn `<lớp>#<thứ tự trong anh em cùng lớp>`; giữ thẻ, thẻ con, ô chọn cùng số mục, ô nhập, ô số, ô đánh dấu, danh sách
    chọn một – không đụng chữ đã dịch) → huỷ mọi component **trừ các đồng hồ giữ việc & khay** (`DestroyUi`) → `BuildUI`
    (lần sau **không đặt lại vị trí / kích thước** – cờ `FBuilt`) → nạp lại dữ liệu từ trường của form → khôi phục. Không hộp hỏi.
    Gọi qua `QueueAsyncCall` (không huỷ menu / nút đang xử lý click của chính nó). Windows: `WM_SETREDRAW` tắt vẽ trong lúc dựng.
  - **Trường giao diện gom MỘT khối giữa `FUiFirst: Pointer` … `FUiLast: Pointer`**: chỉ trường kiểu lớp TComponent (hoặc mảng
    tĩnh của chúng) do `BuildUI` tạo; KHÔNG string / mảng động / số / record / interface / đối tượng không phải component (mảng
    động component để ngoài khối, bước dựng lại tự xoá). `DestroyUi` chỉ xoá con trỏ treo trong khối này; mục menu tạo bằng
    `NewItem` (không Owner) tính theo cây `Items`. Chạy thử `CheckUiFields` phải ra `uifields=ok` (mọi ô là nil hoặc component
    còn sống của form) sau lần dựng đầu và mỗi lần dựng lại.
  - **Việc dài / dịch vụ nền KHÔNG được dừng**: rà mọi `TThread`, socket, tiến trình ngoài (ffmpeg, yt-dlp…), dữ liệu chỉ có trong
    bộ nhớ do panel sở hữu. Cái nằm trong trường của form chính (lần quét, tải bản mới…) thì không cần làm gì. Panel sở hữu thì
    **dịch vụ Park**: destructor `if SvcRebuilding` → gói luồng + dữ liệu vào đối tượng kho (`SvcPark(khoá, gói)`), constructor
    `SvcTake(khoá)` nhận lại – không tạo luồng / mở cổng mới, hiện lại kết quả; gói không ai nhận → `SvcDropAll` cuối lượt dừng
    đúng cách. `OnTerminate` của luồng trỏ vào panel cũ → khi cất đổi sang hàm "đã xong" của gói, khi nhận trỏ lại panel mới
    (luồng xong trong lúc dựng lại thì panel tự gọi hàm xong). Không gán `OnTerminate := nil` khi luồng còn chạy (`CallOnTerminate`
    không kiểm tra nil). Việc thoát app (dừng việc, lưu, cài bản mới, nhả khoá một phiên, khởi động lại) chỉ ở `FormCloseQuery` /
    `FormDestroy` – không chạy khi dựng lại. Sự kiện của form bị gọi trong lúc huỷ (đổi thẻ, đổi dòng chọn…) thoát sớm khi
    `SvcRebuilding`. Kết quả đã tính giữ chữ của ngôn ngữ lúc tính – tên nhóm / nhãn suy ra được thì tính lại khi nhận.
  - **Cửa sổ nổi** (không modal, đang hiện): GTK2 thôi vẽ lại một form / cửa sổ nổi ĐANG HIỆN nếu đổi chủ sở hữu
    (`RemoveComponent` / `InsertComponent`) → tạo cửa sổ nổi với **Owner = Application** (tự giải phóng), khi dựng lại chỉ gắn lại
    hàm gọi & đổi chữ nút (mẫu tDesKit #7).
  - **`I18nInit`** dựng bảng dịch mới xong mới thay, giữ bảng cũ một lượt (luồng nền đang gọi `_()`); `_()` đọc con trỏ bảng một lần.
  - **Dự phòng**: có việc không được ngắt trên luồng giao diện (vòng `ProcessMessages` – xử lý bản trùng, xoá hàng loạt…) →
    **hoãn tới khi hết vướng** (thanh trạng thái báo lý do, tự áp dụng khi xong – không hỏi); đang mở **hộp thoại modal** → cũng
    **hoãn**: đặt cờ chờ, thanh trạng thái báo, đồng hồ tự áp dụng khi không còn hộp modal (đổi trong Cài đặt dạng hộp modal thì hộp
    tự đóng, dựng lại rồi mở lại Cài đặt đúng trang) – không hỏi mở lại app; lỗi giữa chừng → báo rồi mở lại app.
  - **GTK2**: control tạo khi cửa sổ đang hiện có thể giữ cỡ mặc định – sau bố cục đồng bộ lại khung / control tự vẽ / thanh
    (`SyncFieldFrames`, gọi lại các hàm bố cục thanh đầu, thanh công cụ, thanh trạng thái qua `QueueAsyncCall`).
  - **Biến thử** (tiền tố theo app – `TNK_`, `TFA_`, `TVA_`, `TCK_`, `TMK_`, `TDK_`, `TCC_`): `<APP>_RELANG=en,vi,…` ·
    `<APP>_REZOOM=125,110,…` (tự đổi lần lượt) · `<APP>_RELIVE_EVERY=<ms>` · `<APP>_RELIVE_LOG=<tệp>` (mỗi lượt: thời gian dựng,
    RSS, việc đang chạy, số gói đang cất, `uifields`) · `<APP>_RELIVE_QUIT=<ms>` (đóng app sau lượt cuối – đo rò bằng bản `-gh`).
    Thử trước khi gộp: 20 lần xen ngôn ngữ / cỡ chữ (`uifields=ok` mỗi lần, RSS phẳng), đổi khi đang chạy từng việc dài của app →
    việc chạy tiếp & xong, ảnh 1400×1000 và 1280×620 sau khi đổi sang en + cỡ lớn giống mở mới.
- Ghép câu bằng `Format('%d …')`, không cắt chữ ra từng mảnh, để bản tiếng Anh đúng ngữ pháp.
- Chừa chỗ cho chữ tiếng Anh dài hơn: nút dùng `FitWidth`, nhãn tự xuống dòng.

## 11. Dữ liệu, cập nhật, quyền riêng tư
- **Portable:**
  - ghi được cạnh exe thì lưu ở đó;
  - không ghi được thì lưu ở `%APPDATA%\tinsoftware\<App>` (Windows) hoặc `~/.config/tinsoftware/<App>`.

  Biến môi trường `*_DATA` tách dữ liệu thử.
- **Cập nhật:** tự kiểm tra (tắt được), nút Kiểm tra bản mới ở Giới thiệu, **nút phiên bản cố định trên thanh đầu** (mục 5 – xanh / cam / đỏ). Lưu
  `upd.last` (lúc kiểm tra), `upd.latest` (bản mới nhất + ngày phát hành) để tô màu ngay khi mở app, chưa cần mạng. Bản cài chỉ phát hành trên kho
  releases riêng, không kèm mã nguồn.
- **Thư mục cài & di chuyển:** app portable cài **đúng thư mục người dùng chọn** (không lồng thêm thư mục con), gợi ý `<thư mục cha chung>\<Tên app>`;
  Cài đặt › Bản quyền & cập nhật có dòng **Thư mục cài** + nút **Di chuyển…** (chuyển cả thư mục, giữ cấu hình, tự sửa mọi đường dẫn) – quy tắc
  chung ở skill **tkit-link** mục 6c.
- **Bản quyền Pro:** dùng hệ bản quyền chung tKit do tBox quản lý (Quản trị › tBox › Coupon & bản quyền): một khoá ký Ed25519 chung, mỗi app một tiền tố (`TFA`, `TVA`…), app nhúng khoá công khai và chỉ nhận mã có `"app"` của mình; kích hoạt online `https://tbox.tinsoftware.net/api/tkit/activate` `{app, key, mid}`, offline mã dài `<TT>1-…` / file `.lic` (`scripts/license/tkit_license.py` bên tFolderAudit). Mẫu chuẩn: `src/tfa_license.pas` + `src/tfa_proform.pas` (tFolderAudit). App mới: thêm vào `KIT_APPS` (`src/core/kitlic.ts`, tVietCalendar) và `APPS` của script.
- **Mã trọn bộ tKit `TKS` (tKit Suite – hiển thị "tKit Trọn bộ")**: một mã mở Pro mọi app tKit, cả app ra sau (nội dung `v:2`, `apps:["*"]`, mã dài `TKS1-…`, chỉ bán theo năm, đếm chỗ theo máy). Mọi app dùng lõi chung **`src/tkit_license.pas`** (bản gốc tFolderAudit, chép y nguyên – khoá công khai `KIT_PUB_KEYS` ở đây; có cả cách gọi mức cao `KitLicInit` / `KitParseLicense` / `TKitLic` – tFolderAudit dùng): `KitDecode` (nhận `v:1` đúng app hoặc `v:2` có app / `*`), `KitIsLong` / `KitIsShort` (tiền tố app + `TKS`), mã máy chung `KitSuiteMachineId`, kho chung `KitSuiteFile` (`%APPDATA%\tinsoftware\tkit.lic` · `$XDG_CONFIG_HOME` hoặc `~/.config/tinsoftware/tkit.lic`; thử `TKIT_SUITE_LIC` / `TKIT_SUITE_FILE`). `<app>_license.pas`: `TLicense.Suite`, mã trọn bộ còn hạn ưu tiên hơn mã lẻ, gỡ mã trọn bộ = gỡ khỏi cả máy (máy chủ app `tks`), tình trạng "Pro – tKit Trọn bộ · <tổ chức> · N máy · hạn …", Cài đặt › Bản quyền & cập nhật dùng `ProSettingsText` (thêm dòng "Áp dụng cho: …"). Dùng thử 30 ngày & tính năng Pro vẫn riêng từng app.
- **Báo cáo sạch (white-label) luôn là PRO** ở mọi app tKit: file xuất (HTML, PDF, Excel, CSV có đầu trang…) bỏ tên, logo, khẩu hiệu,
  chân trang, metadata của app – chỉ giữ logo & tên đơn vị của người dùng. Bản miễn phí / hết dùng thử: vẫn xuất được nhưng **luôn có
  thương hiệu app**. Cách làm chung:
  - một tính năng Pro riêng (tFolderAudit: `pfCleanReport`) + hàm chặn `ProClean(B)` = `B and ProAllowed(…)`;
  - chặn ở **lúc ghi file** (mọi bộ ghi đọc `ProClean(…Clean)` – cấu hình cũ / dòng lệnh / lịch không lách được), ở ô đánh dấu
    (nhãn có ` · PRO`, người dùng bấm khi chưa Pro → hộp thoại Pro, bỏ đánh dấu) và ở dòng lệnh `--clean` (báo `ProLockedMsg`, bỏ qua);
  - nạp cấu hình cũ có Clean = True khi chưa Pro: không hỏi, chỉ không áp dụng.
- **Trợ lý AI (MCP):** app có `--mcp` thì Cài đặt › Trợ lý AI (MCP) có nút **Thêm vào mọi trợ lý AI có trên máy** (tự ghi đúng tệp cấu hình, sao lưu, tự sửa tệp lỗi) + `--mcp-clients` / `--mcp-install` / `--mcp-uninstall` – quy ước & kế hoạch áp dụng cho tVideoAuto, tNetKit, tCleanKit: skill **tkit-link** mục 7a, 7b.
- **Ghi chú phát hành / Nhật ký thay đổi** (hộp "Có gì mới" trong app, Release, trang `tinsoftware.net/app/<app>`): **chỉ tính năng & sửa lỗi
  người dùng thấy**, viết bằng lời người dùng. **Không** ghi hạ tầng (CI, kiểm thử, build, workflow, bản dịch "số dòng", dựng lại tài nguyên,
  gộp nhánh, chép unit / lõi chung, tài liệu cho AI như `CLAUDE.md`, skill), tên unit / tệp mã nguồn / tệp dữ liệu nội bộ, máy chủ / hạ tầng
  bên trong, thông tin cá nhân (email, đường dẫn thư mục người dùng, link phiên làm việc), mã bí mật. Viết tay được thì viết tay
  (`docs/release-notes/…`); tự soạn từ tiêu đề commit thì chỉ lấy commit chạm mã app (`src/`, `lang/`, tệp dự án) và **luôn** qua bộ lọc chung
  `scripts/tkit-notes-filter.sh` (bản gốc ở tFolderAudit, chép y nguyên – trang chủ dùng cùng quy tắc ở `src/relnotes.js`). Vì vậy **tiêu đề commit
  chạm mã app viết như một dòng "Có gì mới"**; việc hạ tầng để commit riêng. Lọc xong không còn dòng nào → "Sửa lỗi nhỏ và cải thiện độ ổn định."
- **Quyền riêng tư:** ghi rõ ở Giới thiệu là dữ liệu ở trên máy. Chỉ gửi ra ngoài khi người dùng bật (email, đồng bộ…), và ghi rõ gửi tới đâu.

## 12. Kiểm tra trước khi commit
- Build đủ: GUI Linux (gtk2) + GUI Windows (win64/win32) + bản dòng lệnh.
- Chụp ảnh hộp thoại mới ở **1400×1000** và **1280×620** (Xvfb + `import -window root`). Kiểm tra: không ô vuông, không chữ đè, không cắt nút, chân hộp thoại luôn thấy.
- `i18n.py --check` sạch.
- Thêm / đổi giao diện người dùng thấy thì sửa hướng dẫn **vi + en**, và chụp lại ảnh minh hoạ nếu có.
