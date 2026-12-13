---
name: tkit-link
description: Quy ước liên kết giữa các app máy tính tinsoftware (tKit – tFolderAudit, tNetKit, tVideoAuto…) – app tự ghi danh, tìm nhau trên máy, gọi nhau bằng tham số, xử lý khi app kia chưa cài (tự cài từ Release chính thức có SHA-256, chọn đường dẫn, mở trang tải). Dùng khi làm tính năng gọi sang / nhận lệnh từ app tinsoftware khác, khi thêm app tKit mới, hoặc khi người dùng nhắc tKit Link, tnk_tfa, "mở bằng tFolderAudit / tNetKit / tVideoAuto".
---

# tKit Link – liên kết các app máy tính tinsoftware

> **Bản gốc:** `tinsoftware/tFolderAudit` – skill này (`.claude/skills/tkit-link/SKILL.md`) + unit `src/tkit_link.pas`.
> Chép **nguyên văn** cả hai sang từng app tKit (tNetKit, tVideoAuto, app sau này). Sửa quy ước thì sửa bản gốc trước, rồi chép.
> Áp dụng cùng TS-SKILL (thương hiệu, tên thật) và tGKIT (giao diện app PC).

## 1. Mục tiêu

- App tinsoftware trên cùng máy **tự tìm thấy nhau** và gửi việc qua lại (VD tNetKit tìm thư mục chia sẻ → tFolderAudit kiểm kê).
- App đều **portable** (giải nén là chạy) – không dựa vào trình cài đặt / danh sách Programs của Windows.
- App kia **chưa có** → không lỗi, không im lặng: hộp thoại giải thích + **Tải & cài tự động** / **Chọn đường dẫn…** / **Mở trang tải**.
- **Không cần quyền quản trị**, không telemetry, chỉ tải từ Release chính thức qua HTTPS và **bắt buộc kiểm SHA-256**.

## 2. Danh sách app (`KIT_APPS` trong `tkit_link.pas`)

| Key | Tên (= mục ghi danh) | Exe giao diện | Exe dòng lệnh | Kho Release | Trang |
|---|---|---|---|---|---|
| `tfa` | tFolderAudit | `tFolderAudit(.exe)` | `tFolderAudit-cli.exe` · `tfolderaudit-cli` | `tinsoftware/tFolderAudit-releases` | tinsoftware.net/app/tfolderaudit |
| `tnk` | tNetKit | `tNetKit(.exe)` | `tNetKit-cli.exe` · `tnkcli` | `tinsoftware/tNetKit` | tinsoftware.net/app/tnetkit |
| `tva` | tVideoAuto | `tVideoAuto(.exe)` | `tVideoAuto-cli(.exe)` | `tinsoftware/tVideoAuto-releases` | tinsoftware.net/app/tvideoauto |

App mới: thêm một dòng vào bảng này + `KIT_APPS` (bản gốc) rồi chép sang mọi app. Exe đổi tên / thêm bản dòng lệnh → sửa ở đây.

**Tên tệp Release (bắt buộc để tự cài được):** `<Tên>-win64.zip` · `<Tên>-macos.zip` · `<Tên>-linux-x86_64.tar.gz`, mỗi tệp
kèm `<tệp>.sha256` (`<mã>  <tên tệp>`) – không có thì dùng mã `digest` GitHub tự tính; không có cả hai → **không cài**.
Exe nằm ở gốc gói (hoặc thư mục con cùng tên app).

## 3. Ghi danh – mỗi lần mở app (`KitRegisterSelf(key, version, caps)`)

Gọi sớm lúc khởi động, ở **cả bản giao diện lẫn bản dòng lệnh**:

- **Windows:** `HKCU\Software\tinsoftware\Apps\<Tên>` (không cần quyền quản trị).
- **Linux / macOS:** `~/.config/tinsoftware/apps.ini` (hoặc `$XDG_CONFIG_HOME`), mục `[<Tên>]`.
- Giá trị: `Path` (exe giao diện – **để trống nếu máy chỉ có bản dòng lệnh**, VD Docker / NAS), `Cli`, `Version`,
  `Caps` (khả năng, ngăn cách `,`), `LastRun` (ISO), `ManualPath` (đường dẫn người dùng tự chọn cho app đó).
- App portable dời chỗ → lần mở sau tự ghi lại đường dẫn mới. Ghi lỗi (chính sách nhóm, thư mục chỉ đọc) → bỏ qua, không báo.
- Kiểm thử: `TKIT_APPS_INI=<tệp>` thay cho registry / apps.ini.

## 4. Tìm app khác (`KitFind(key)`) – theo thứ tự

1. `ManualPath` (người dùng tự chọn) – exe còn tồn tại.
2. Ghi danh `Path` – exe còn tồn tại. **Phiên bản & khả năng chỉ tin khi `Path` trùng đúng exe tìm thấy.**
3. Cùng thư mục với app đang chạy; thư mục bên cạnh: `..\<Tên>`, `..\<tên thường>`, `..\<Tên>-win64`, `..\<Tên>-linux-x86_64`.
4. Chỗ cài quen thuộc: thư mục tự cài (`KitInstallDir`), `%LOCALAPPDATA%\Programs\<Tên>`, `%ProgramFiles%\<Tên>`,
   `%ProgramFiles%\tinsoftware\<Tên>`, `/opt/<tên>`, `/usr/bin`, `/usr/local/bin`, `/Applications/<Tên>.app/Contents/MacOS`.

`Source` cho biết tìm thấy ở đâu: `manual` · `registry` · `sibling` · `installed` · `known`.

## 5. Khả năng & tham số gọi nhau

- Mỗi app khai `Caps` khi ghi danh và in ra bằng `--capabilities` (bản dòng lệnh, nếu có):
  `{"app":"tFolderAudit","key":"tfa","version":"1.0.10","caps":["page",…],"exe":"…","protocol":1}`.
- **Chỉ truyền tham số mà app kia khai có** (`KitHasCap`). App kia chưa khai (bản cũ / chưa từng chạy) → **mở thường, không tham số**.
- Tham số GUI **không trùng** cờ chế độ dòng lệnh của app nhận. Đường dẫn bọc bằng `KitQuote` (Windows: `\` cuối trước `"`).
- **Hợp đồng từng app** (đổi / thêm thì sửa bảng này ở bản gốc + `Caps` của app đó):

| App nhận | Cap | Tham số | Ý nghĩa |
|---|---|---|---|
| tFolderAudit | `page` | `"<đường dẫn>" --page perm\|files\|tree\|types\|ages\|units\|dup\|security\|volume` | quét rồi mở thẳng thẻ |
| tFolderAudit | `source-file` | `--source-file <csv> [--name <tên>]` | lưu danh sách nguồn (mỗi dòng / cột đầu CSV một đường dẫn) thành bộ nguồn rồi quét |
| tFolderAudit | `source-set` | `--source-set <tên>` | quét bộ nguồn đã lưu |
| tFolderAudit | `import-sources`, `list-sources` | (dòng lệnh) `--import-sources <tệp> [--name]`, `--list-sources` | nhập / liệt kê bộ nguồn |
| tFolderAudit | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| tNetKit | `page` | `--page shares [--for tfa]` | mở thẻ Quét mạng (kết quả gần nhất, mở rộng mọi dòng) – hiện thư mục chia sẻ SMB của từng máy, chuột phải › **Mở bằng tFolderAudit** gọi lại tFA |
| tNetKit | `page` | `--page scan\|inventory\|endpoints\|map\|monitor\|logs\|security\|host\|host-shares\|tools\|history\|settings` | mở thẳng thẻ / trang (`endpoints` = Kho thiết bị › Máy trạm, `logs` = Giám sát › Nhật ký thiết bị, `host-shares` = Máy này › Chia sẻ) |
| tNetKit | `net-structure` | (dòng lệnh) `--net-structure [--json]` | cấu trúc mạng: tình huống nhận ra, các mạng, router |
| tNetKit | `shares` | (dòng lệnh) `--shares [--csv <tệp>] [--tfa]` | thư mục chia sẻ của máy trạm (agent) → CSV / mở tFA |
| tNetKit | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| tVideoAuto | `download` | (dòng lệnh) `--download "<link>" [--rule <tên>] [--out <thư mục>]` | tải một video / playlist theo quy tắc (chờ xong rồi thoát) |
| tVideoAuto | `find-videos` | (dòng lệnh) `--find-videos ["<thư mục>"] [--csv <tệp>]` | liệt kê video trên máy (Thư viện) |
| tVideoAuto | `process` | (dòng lệnh) `--process <chuỗi \| mẫu> <file…> [--out <thư mục>]` | xử lý video (cắt, đổi khung, tốc độ…) |
| tVideoAuto | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| tVideoAuto → tFolderAudit | – | Thư viện › *Tìm nâng cao*: `--source-file <csv> --name tVideoAuto` (các thư mục quét) · không có cap → `"<thư mục>" --page types` · không có cả hai → mở thường | |

## 6. Khi app kia chưa có trên máy

Nút / menu **vẫn hiện** (đừng ẩn – người dùng không biết có tính năng). Bấm → hộp thoại (tiêu đề = tên app kia):

> **tNetKit chưa có trên máy này.**
> *<một câu "để làm gì" – VD: tNetKit quét mạng nội bộ tìm máy và thư mục chia sẻ, rồi gửi sang tFolderAudit để kiểm kê.>*
> Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào `<thư mục>` – không cần quyền quản trị.
>
> [**Tải & cài tự động**] [Chọn đường dẫn…] [Mở trang tải] [Đóng]

- **Tải & cài tự động** (`KitInstall`): `api.github.com/repos/<kho>/releases/latest` → tệp đúng nền tảng → SHA-256 → giải nén vào
  `%LOCALAPPDATA%\tinsoftware\<Tên>\` (Windows) · `~/.local/opt/<tên>/` (macOS) → chạy ngay với tham số. App vừa cài tự ghi danh khi mở.
  **Linux:** không tự cài – hướng dẫn gói `.deb` / `.tar.gz` ở trang tải (cần GTK2, gói hệ thống).
- **Chọn đường dẫn…**: hộp chọn exe (đúng tên exe của app kia) → lưu `ManualPath`.
- **Mở trang tải**: trang giới thiệu app (`Page`).
- Máy không có Internet: app gửi vẫn nên có đường thay thế (VD tNetKit › *Xuất chia sẻ cho tFolderAudit* ra CSV → tFA `--import-sources`).

### 6b. Cài đặt › Ứng dụng liên kết – **giống nhau ở mọi app**

Trang **bắt buộc** trong Cài đặt của mỗi app tKit, cùng bố cục, chữ, biểu tượng – người dùng chuyển app không phải học lại:

| Thành phần | Quy định |
|---|---|
| Trang | tên `Ứng dụng liên kết`, biểu tượng Lucide `link`; đặt sau các trang tính năng, trước trang cập nhật / bản quyền (nếu có) |
| Đầu trang | tiêu đề mục `Ứng dụng tinsoftware trên máy này` + ghi chú chung **nguyên văn**: `Các app máy tính của tinsoftware tự tìm thấy nhau trên máy này (mỗi app tự ghi danh khi mở – không cần quyền quản trị) để gửi việc qua lại.` + ghi chú riêng app: `VD <việc gửi sang app khác>. Chưa có app thì cài tự động từ trang phát hành chính thức (kiểm tra SHA-256).` |
| Mỗi app khác (thứ tự `KIT_APPS`, bỏ chính mình) | tiêu đề mục = `Name` · 1 dòng trạng thái chữ mờ = `KitStatusText(key)` (`Phiên bản x · <đường dẫn>` hoặc `Chưa có trên máy này.`) · hàng 4 nút cách nhau `S(10)` |
| 4 nút | **Mở** (`bkPrimary`, `play`) → `KitOpenApp(key, [], '')` · **Cài / cài lại…** (`file-down`) → `KitInstallDialog(key, '', f)` · **Chọn đường dẫn…** (`folder-open`) → `KitChooseExe` · **Giới thiệu** (`info`) → mở `Page` |
| Mã | `Tag = chỉ số KIT_APPS × 10 + thao tác (0–3)`, một hàm xử lý chung; sau mỗi thao tác **và mỗi lần mở trang** cập nhật lại dòng trạng thái |
| Thử | mở thẳng trang để chụp ảnh (1400×1000 & 1280×620): tFolderAudit `TFA_DEMO=settingslink` · tNetKit `TNK_TAB=8 TNK_SETPAGE=5` · tVideoAuto `TVA_SETPAGE=7` |

Chữ trong bảng trên là chữ chung – dùng đúng nguyên văn để bản dịch tiếng Anh giống nhau ở mọi app
(`Linked apps` · `tinsoftware apps on this computer` · `Open` · `Install / reinstall…` · `Choose path…` · `About` · `Not installed on this computer.`).
Bản dịch tiếng Anh mọi chuỗi của `tkit_link.pas` và phần giao diện (`*_kitlink.pas`): chép theo `lang/en.po` của **tFolderAudit** (bản gốc).

## 7. Dùng unit `tkit_link.pas`

```pascal
uses tkit_link;
// lúc khởi động (sau khi nạp ngôn ngữ):
KitHttpGet := @MyHttpGet;          // function(const Url: string; Dest: TStream; out Err: string): Boolean – HTTPS của app
KitSha256File := @MySha256File;     // function(const FileName: string): string – hex chữ thường
KitTranslate := @MyTr;              // function(const S: string): string – hàm dịch _() của app (chữ trong unit viết tiếng Việt)
KitRegisterSelf('tnk', AppVersion, 'page');
// gọi app khác:
f := KitFind('tfa');
if f.Ok then
  if KitHasCap(f, 'source-file') then KitLaunch(f, ['--source-file', KitQuote(csv), '--name', KitQuote('tNetKit')])
  else KitLaunch(f, [])
else
  { hộp thoại mục 6 → KitInstall / chọn exe (KitSetManualPath) / mở trang }
```

- Unit **không LCL**, chỉ RTL / FCL (`Registry`, `IniFiles`, `fpjson`, `zipper`). Hộp thoại mục 6 viết bằng bộ giao diện tGKIT của app
  (mẫu: `src/tfa_kitlink.pas` bên tFolderAudit – `KitOpenApp`, `KitInstallDialog`, `KitChooseExe`, `KitStatusText`).
- Chuỗi tiếng Việt trong unit bọc `_()` để script i18n của app gom được – nhớ dịch trong `lang/en.po` của app.
- Bản dòng lệnh nên có `--capabilities` (JSON một dòng) và `--find-app <key>` (chẩn đoán: đường dẫn, phiên bản, nguồn tìm thấy).

## 8. Kiểm tra trước khi commit

- [ ] Bản giao diện **và** dòng lệnh gọi `KitRegisterSelf` với `Caps` đúng bảng mục 5.
- [ ] `TKIT_APPS_INI=/tmp/a.ini app --capabilities` → ini có `[<Tên>]` đúng `Path` / `Cli` / `Version` / `Caps`.
- [ ] Thư mục bên cạnh chứa exe app kia → `--find-app <key>` báo `source=sibling`; xoá đi → báo chưa có (mã thoát 1).
- [ ] Nút gọi app kia khi chưa cài → hộp thoại 4 nút; *Chọn đường dẫn…* lưu được; *Tải & cài tự động* kiểm SHA-256 (thử trên Windows).
- [ ] App kia bản cũ (không `Caps`) → chỉ mở thường, không truyền tham số lạ.
- [ ] Cài đặt › Ứng dụng liên kết đúng mục 6b (so ảnh chụp với app khác).
- [ ] Biên dịch chéo Windows (unit dùng `Registry` / `ShellApi` – chỉ có trên Windows).
- [ ] Đổi hợp đồng tham số → sửa bảng mục 5 ở **bản gốc** rồi chép skill + unit sang các app.
