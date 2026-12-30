---
name: tkit-link
description: Quy ước liên kết giữa các app máy tính tinsoftware (tKit – tFolderAudit, tNetKit, tVideoAuto, tCleanKit, tMediaKit, tDesKit…) – app tự ghi danh, tìm nhau trên máy, gọi nhau bằng tham số, xử lý khi app kia chưa cài (tự cài từ Release chính thức có SHA-256, chọn đường dẫn, mở trang tải); nút Thêm vào mọi trợ lý AI (MCP) có trên máy (Claude Desktop cả bản Store, Claude Code, Cursor, Windsurf, Antigravity, Gemini CLI, VS Code, Cline, Codex, LM Studio). Dùng khi làm tính năng gọi sang / nhận lệnh từ app tinsoftware khác, khi thêm app tKit mới, hoặc khi người dùng nhắc tKit Link, tnk_tfa, "mở bằng tFolderAudit / tNetKit / tVideoAuto".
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
| `tck` | tCleanKit (gọi tắt tCK) | `tCleanKit(.exe)` | `tCleanKit-cli.exe` · `tcleankit-cli` | `tinsoftware/tCleanKit-releases` | tinsoftware.net/app/tcleankit |
| `tmk` | tMediaKit (gọi tắt tMK) | `tMediaKit(.exe)` | `tMediaKit-cli(.exe)` | `tinsoftware/tMediaKit-releases` | tinsoftware.net/app/tmediakit |
| `tdk` | tDesKit (gọi tắt tDK) | `tDesKit(.exe)` | `tDesKit-cli(.exe)` | `tinsoftware/tDesKit-releases` | tinsoftware.net/app/tdeskit |
| `tcc` | tCamKit (gọi tắt tCC) | `tCamKit(.exe)` | `tCamKit-cli(.exe)` | `tinsoftware/tCamKit-releases` | tinsoftware.net/app/tcamkit |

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
| tFolderAudit | `page` | `"<đường dẫn>" --page perm\|files\|tree\|types\|ages\|units\|dup\|security\|volume\|disk` | quét rồi mở thẳng thẻ (`disk` = Sức khoẻ ổ đĩa) |
| tFolderAudit | `access-check` | `"<thư mục>" --page access --user <tài khoản>` | mở **Phân quyền › Kiểm tra truy cập**, chạy luôn (không quét) – quyền hiệu lực + chỗ đang chặn; thiếu `--user` thì chỉ điền sẵn thư mục |
| tFolderAudit | `recent-growth` | `"<ổ / \\máy\C$ / thư mục>" --page growth` | mở **Ổ đĩa › Tăng trưởng gần đây** và đọc luôn (không quét): ai vừa thêm bao nhiêu, vào thư mục nào |
| tFolderAudit | `page` | `--page tempaccess` · `--page migrate` | mở **Phân quyền › Quyền tạm thời** · **Công cụ › Chuyển máy chủ file** |
| tFolderAudit | `page` | `--page shares\|openfiles\|review\|owners\|recycle` · `"<thư mục>" --page canary` | mở **Thư mục chia sẻ** (chia sẻ, phiên SMB, file đang mở) · **Phân quyền › Rà soát quyền định kỳ** · **Phân loại file › Theo chủ sở hữu** · **Ổ đĩa › Thùng rác** · **Bảo mật › Bẫy mã độc tống tiền** (điền sẵn thư mục) – từ 1.0.21 |
| tFolderAudit | `canary` | `--canary-list --json` · `--canary-check` (mã 3 = file mồi bị tác động) | trạng thái bẫy mã độc tống tiền – tNetKit có thể đọc để hiện cảnh báo chung (tFA tự báo động; tNK không đặt / sửa file mồi) |
| tFolderAudit | `source-file` | `--source-file <csv> [--name <tên>]` | lưu danh sách nguồn (mỗi dòng / cột đầu CSV một đường dẫn) thành bộ nguồn rồi quét |
| tFolderAudit | `source-set` | `--source-set <tên>` | quét bộ nguồn đã lưu |
| tFolderAudit | `import-sources`, `list-sources` | (dòng lệnh) `--import-sources <tệp> [--name]`, `--list-sources` | nhập / liệt kê bộ nguồn |
| tFolderAudit | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| extension → tFolderAudit | (Native Messaging `net.tinsoftware.tfa`) | `tfa.open {value, page}` · `tfa.downloads` · `tkit.open {page}` | **extension trình duyệt tKit tinsoftware** (mục 7d, `tfa_nativehost`): `tfa.open` – chuột phải chữ chọn / link / trang (`match: path`): đường dẫn `C:\…`, `\\máy\chia sẻ\…` hoặc `file:///…` (giải mã `%XX`; link tới file → thư mục chứa) + `page` `tree` (mặc định) · `perm` · `files` · `types` · `ages` · `dup` · `security` · `volume` · `disk` → mở `"<thư mục>" --page …` (thư mục không có → lỗi `not_found`); `tfa.downloads` – nút popup: thư mục Tải về (Windows `FOLDERID_Downloads`, Linux `XDG_DOWNLOAD_DIR` / `~/Downloads`) `--page files`; `tkit.open` chỉ trang mở thẳng không quét (`TFA_DIRECT_PAGES`: access · growth · tempaccess · migrate · canary · review · openfiles · permfix · copy). Chương trình nhận chỉ mở app – không quét, không đọc tệp |
| tNetKit | `page` | `--page shares [--for tfa]` | mở thẻ Quét mạng (kết quả gần nhất, mở rộng mọi dòng) – hiện thư mục chia sẻ SMB của từng máy, chuột phải › **Mở bằng tFolderAudit** gọi lại tFA |
| tNetKit | `page` | `--page scan\|inventory\|endpoints\|map\|monitor\|logs\|security\|host\|host-shares\|net-apps\|connections\|listening\|net-usage\|power\|tools\|history\|settings` | mở thẳng thẻ / trang (`endpoints` = Kho thiết bị › Máy trạm, `logs` = Giám sát › Nhật ký thiết bị, `host-shares` = Máy này › Chia sẻ, `net-apps` / `connections` / `listening` / `net-usage` = Máy này › Hoạt động mạng › Ứng dụng / Kết nối / Cổng đang nghe / Mức dùng dữ liệu, `power` = Máy này › Nguồn & đánh thức) |
| tNetKit | `net-structure` | (dòng lệnh) `--net-structure [--json]` | cấu trúc mạng: tình huống nhận ra, các mạng, router |
| tNetKit | `shares` | (dòng lệnh) `--shares [--csv <tệp>] [--tfa]` | thư mục chia sẻ của máy trạm (agent) → CSV / mở tFA |
| tNetKit | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| tVideoAuto | `page` | `--page queue\|history\|library\|channels\|rules\|process\|schedule\|settings` | mở thẳng thẻ; tVideoAuto đang chạy → phiên đang chạy hiện cửa sổ & chuyển thẻ (inbox) – từ bản có extension |
| tVideoAuto | `download` | (dòng lệnh) `--download "<link>" [--rule <tên>] [--out <thư mục>]` | tải một video / playlist theo quy tắc (chờ xong rồi thoát) |
| tVideoAuto | `find-videos` | (dòng lệnh) `--find-videos ["<thư mục>"] [--csv <tệp>]` | liệt kê video trên máy (Thư viện) |
| tVideoAuto | `process` | (dòng lệnh) `--process <chuỗi \| mẫu> <file…> [--out <thư mục>]` | xử lý video (cắt, đổi khung, tốc độ…) |
| tVideoAuto | `mcp` | (dòng lệnh) `--mcp` | máy chủ MCP cho trợ lý AI |
| tCleanKit | `page` | `--page clean\|details\|storage\|ai\|apps\|software\|history\|settings` | mở thẳng thẻ: `clean` Dọn dẹp (màn hình lớn) · `details` Dọn tuỳ chọn · `storage` Dung lượng · `ai` AI & Lập trình (model Ollama / Hugging Face / LM Studio, cache pip / npm / Docker) · `apps` Dữ liệu ứng dụng (Zalo…) · `software` Phần mềm (`system` cũ → Phần mềm › Ứng dụng cài sẵn) |
| tCleanKit | `scan`, `clean-plan`, `mcp` | (dòng lệnh) quét chỉ đọc · kế hoạch dọn có mã xác nhận · `--mcp` | xem `docs/huong-dan-dong-lenh.md` của tCleanKit |
| tCleanKit | `drive`, `root` | `--page scan --drive "D:\"` quét rác chỉ các quy tắc có thư mục trên ổ đó · `--page projects\|compact --root "<thư mục>"` Dự án ít dùng / Nén thư mục, chọn sẵn thư mục · `--page relocate\|appsize\|recycle\|compactos\|browser` (`browser` = Dọn tuỳ chọn lọc nhóm Trình duyệt) | dùng cho menu chuột phải (mục 7c) và app khác gọi sang; app đang mở → chuyển sang cửa sổ đó |
| extension → tCleanKit | (Native Messaging `net.tinsoftware.tck`) | `tck.clean` · `tck.browsers` · `tck.scan` · `tkit.open {page}` · `tkit.status` | **extension trình duyệt tKit tinsoftware** (mục 7d, `tck_nativehost`) – **không xoá gì**: `tck.clean` (popup) mở `--page clean`; `tck.browsers` (popup) mở `--page browser`; `tck.scan` (popup, read) quét nhanh chỉ đọc các quy tắc đang chọn, bỏ Docker / lệnh hệ thống, dừng sau 10 giây (`partial`), trả `table` + `bytes`; `tkit.open` chỉ `TCK_PAGES`; `tkit.status` đọc `runs.json` / `settings.json` (lần dọn / quét gần nhất) |
| tMediaKit | `detect` | (dòng lệnh) `--detect <file…>` | chế độ hợp với từng file: `tvid` dựng video · `tkar` karaoke · `taud` audio · `tpix` ảnh |
| tMediaKit | `kar-convert`, `kar-project`, `kar-render` | (dòng lệnh) `--kar-convert <lời> <kết quả.ass\|lrc>` · `--kar-project <lời> <nhạc> <p.tmkk>` · `--kar-render <p.tmkk> <kết quả.mp4\|mp3>` | đổi lời karaoke · tạo project · dựng video karaoke / xuất beat |
| tMediaKit | `vid-import`, `vid-render`, `vid-args` | (dòng lệnh) `--vid-import <project> <p.tmkv>` · `--vid-render <project> <kết quả.mp4\|gif\|mp3>` · `--vid-args <project> <kết quả.mp4>` | nhập project Premiere / DaVinci / Final Cut / OTIO / EDL / CapCut · dựng · in lệnh ffmpeg |
| tMediaKit | – | `tMediaKit "<file>"` | mở file bằng giao diện, app tự chọn chế độ (`ModeOfFile`) |
| tMediaKit | `mode` | `"<file>" --mode tvid\|tkar\|taud\|tpix` | mở file thẳng vào chế độ đó (đang chạy → chuyển sang cửa sổ đang mở) |
| tMediaKit | `mcp` | (dòng lệnh) `--mcp [--mcp-roots <ds>]` | máy chủ MCP cho trợ lý AI – công cụ media chỉ tạo file mới, không ghi đè, không xoá |
| tMediaKit | `page` | `--page tvid\|tkar\|taud\|tpix` | mở thẳng chế độ không cần tệp (như `--mode`) – từ bản có extension |
| extension → tMediaKit | (Native Messaging `net.tinsoftware.tmk`) | `tmk.open {value, mode?}` · `tmk.home` · `tkit.open {page}` · `tkit.status` | **extension tKit tinsoftware** (mục 7d, `tmk_nativehost`): `tmk.open` – chuột phải chữ chọn / link / trang (`match: path`): tệp media `C:\…`, UNC, `file:///…` → kiểm tồn tại + `ModeOfFile` → mở `"<tệp>" [--mode …]` (không có → `not_found`, loại lạ → `bad_params`); `tmk.home` (popup) mở Trang chính; `tkit.status` đọc `recent.txt`. Không sửa / xoá tệp |
| tDesKit | `mode` | `--mode tremote\|trecord\|tshare` | mở thẳng chế độ: điều khiển từ xa · quay màn hình · trình chiếu / truyền tệp |
| tDesKit | `connect`, `discover`, `send-file` | (dòng lệnh) `--connect <ID \| alias \| IP>` · `--discover` · `--connect … --send <tệp>` | kết nối / tìm máy tDesKit trong mạng / gửi tệp sang máy kia |
| tDesKit | `page`, `connect` (giao diện) | `--page tremote\|trecord\|tshare\|ttvkit` · `--mode tremote --connect <x>` | bản giao diện: `--connect` **chỉ điền sẵn** địa chỉ, người dùng tự bấm Kết nối (máy kia vẫn hỏi). **`--mode` phải đứng đầu** – tham số 1 là `--connect` thì chạy chế độ dòng lệnh (kết nối ngầm). App đang chạy → chuyển qua `open-request.txt` |
| extension → tDesKit | (Native Messaging `net.tinsoftware.tdk`) | `tdk.connect {value}` · `tdk.tremote` / `trecord` / `tshare` · `tdk.discover` · `tkit.open {page}` · `tkit.status` | **extension tKit tinsoftware** (mục 7d, `tdk_nativehost`): `tdk.connect` (chữ chọn, tự kiểm IPv4[:cổng] / ID 9 số / tên máy) → `--mode tremote --connect <x>`; nút popup mở chế độ; `tdk.discover` (read, ~1,5 s) bảng tên · IP · ID; `tkit.status` đọc `remote.json`. Không tự kết nối, không trả ID / mật khẩu / mã truy cập |
| tCamKit | `page`, `camera`, `add-camera` | `--page live\|scan\|rec\|tool\|health\|overview\|events` · `--camera <IP \| tên máy \| URL>` | mở thẳng trang; `--camera` chọn thiết bị đã có theo địa chỉ, chưa có → hộp Thêm camera điền sẵn (không lưu tài khoản) – từ bản có extension |
| extension → tCamKit | (Native Messaging `net.tinsoftware.tcc`) | `tcc.open {value}` · `tcc.live` / `find` / `rec` / `health` · `tcc.status` · `tkit.open {page}` | **extension tKit tinsoftware** (mục 7d, `tcc_nativehost`): `tcc.open` (chữ chọn / trang, `match: ipOrHost`; URL camera / rtsp → chỉ lấy host, bỏ tài khoản) → `--camera <host>`; nút popup mở trang; `tcc.status` số thiết bị / kênh đã thêm (không dò mạng). Không trả mật khẩu / RTSP có mật khẩu |
| tNetKit → tDesKit | `connect` | (gợi ý) thiết bị đang có tDesKit (cổng 47590) › *Điều khiển bằng tDesKit* → `tDesKit --connect <IP>` | **Làm ở lần build sau của tNetKit** |
| tNetKit → tFolderAudit | `access-check` · `recent-growth` | **Máy này › Chia sẻ** (chuột phải) › *Kiểm tra truy cập bằng tFolderAudit* → `"\\máy\chia sẻ" --page access` · cảnh báo **ổ sắp đầy** của máy trạm › *Xem ai vừa làm đầy ổ* → `"\\máy\C$" --page growth` · tFA bản cũ (không có cap) → mở thường. **Làm ở lần build sau của tNetKit** | |
| tFolderAudit → tCleanKit | `page` | Ổ đĩa › Thùng rác › **Dọn rác khác…** → `--page clean` · Bảo mật › Dấu hiệu bất thường › *Nén NTFS* → gợi ý **tCleanKit › Dung lượng › Nén** (`--page storage`) · chuột phải thư mục rác / cache trong cây (`CleanKitPageFor`: Temp, Cache, Logs… → `clean`; `.ollama`, `huggingface`, `node_modules`, `.npm`, `pip`, `.gradle`, `.nuget`, `.cache`… → `ai`; `Zalo`, `ZaloPC` → `apps`) › **Dọn bằng tCleanKit…** · không có cap → mở thường | tFA chỉ chỉ chỗ – không tự xoá thay tCleanKit |
| tCleanKit → tFolderAudit | `page` | **Ranh giới:** tCK = DỌN rác máy cá nhân (gồm làm trống Thùng rác của mình); tFA = KIỂM KÊ / khôi phục Thùng rác mọi người dùng, máy chủ, NAS. tCK › Dọn dẹp (dòng Thùng rác) › *Xem Thùng rác mọi người dùng / máy chủ* → tFA `--page recycle`; tCK › Dung lượng (thư mục lớn không phải rác) › *Phân tích dung lượng bằng tFolderAudit* → `"<thư mục>" --page tree`. **Làm ở lần build sau của tCleanKit** | |
| tVideoAuto → tFolderAudit | – | Thư viện › *Tìm nâng cao*: `--source-file <csv> --name tVideoAuto` (các thư mục quét) · không có cap → `"<thư mục>" --page types` · không có cả hai → mở thường | |

## 6. Khi app kia chưa có trên máy

Nút / menu **vẫn hiện** (đừng ẩn – người dùng không biết có tính năng). Bấm → hộp thoại (tiêu đề = tên app kia):

> **tNetKit chưa có trên máy này.**
> *<một câu "để làm gì" – VD: tNetKit quét mạng nội bộ tìm máy và thư mục chia sẻ, rồi gửi sang tFolderAudit để kiểm kê.>*
> Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào `<thư mục>` – không cần quyền quản trị.
> Cài vào: [`E:\SOFTWARE\tNetKit`            ] [Chọn thư mục…]
>
> [**Tải & cài tự động**] [Chọn đường dẫn…] [Mở trang tải] [Đóng]

- **Tải & cài tự động** (`KitInstall`): `api.github.com/repos/<kho>/releases/latest` → tệp đúng nền tảng → SHA-256 → giải nén vào
  **thư mục cài đã chọn** (ô *Cài vào*, mục 6c – mặc định `KitSuggestDir`) → chạy ngay với tham số. App vừa cài tự ghi danh khi mở.
  **Linux:** không tự cài – hướng dẫn gói `.deb` / `.tar.gz` ở trang tải (cần GTK2, gói hệ thống).
- **Chọn đường dẫn…**: hộp chọn exe (đúng tên exe của app kia) → lưu `ManualPath`.
- **Mở trang tải**: trang giới thiệu app (`Page`).
- Máy không có Internet: app gửi vẫn nên có đường thay thế (VD tNetKit › *Xuất chia sẻ cho tFolderAudit* ra CSV → tFA `--import-sources`).
- Chữ trong hộp thoại lấy từ unit: `KitNotFoundText(key, purpose)` (purpose '' = `KitAppDesc`), nút `KitDlgCaption(0..3)`
  – **không tự viết lại chữ** để 3 app nói giống nhau.
  **Dấu `&` trên nút:** Windows coi `&` là phím tắt (nuốt dấu, gạch chân chữ sau) – khi đưa `KitDlgCaption` ("Tải & cài tự động") vào
  `QuestionDlg` / nút / mục menu chuẩn thì phải là `&&` – **`KitDlgCaption` đã trả sẵn `&&`** (từ tkit_link sau 1.0.26, đừng đổi thêm lần nữa); chữ của app tự có `&` đưa vào nút / menu chuẩn thì tự đổi.
  **Nút Cài / cài lại… khi app đã có:** `KitNotFoundText` tự đổi sang "… đã có trên máy này (phiên bản …) · thư mục · Tải & cài lại … cài đè vào <thư mục đang cài>"; `KitSuggestDir` trả thư mục đang cài (cài lại đúng chỗ), chưa có thì ưu tiên thư mục cha tên `tinsoftware` (xét mọi app tKit đã tìm thấy); **di chuyển dùng `KitSuggestNewDir`** (bỏ qua chỗ đang cài). App đã có → nút đầu dùng `KitDlgCaption(4)` "Tải & cài lại" và nhắc đóng app đó (`KitAppRunning`) trước khi cài đè.

### 6a. Trang Cài đặt › Ứng dụng liên kết – GIỐNG HỆT ở mọi app

Ảnh mẫu (tFolderAudit, sau 1.0.11): `link-page-vi.png`, `link-page-en.png` cạnh skill này. Mọi chữ & biểu tượng lấy từ `tkit_link.pas`
(đã có bản dịch EN bên dưới) – app chỉ dựng khung bằng bộ giao diện tGKIT của mình:

| Phần | Lấy từ | Ghi chú |
|---|---|---|
| Mục trong menu Cài đặt | `KitLinkTitle` + biểu tượng Lucide `KIT_LINK_ICON` (`link`) | đứng **ngay trước** *Bản quyền & cập nhật* (không có thì cuối danh sách) |
| Tiêu đề trang | `KitLinkTitle` | |
| Đoạn giới thiệu | `KitLinkIntro` | chữ phụ (màu chữ mờ), đủ 3 dòng – không cắt |
| Từng app | duyệt `KIT_APPS` **theo thứ tự**, **bỏ app đang chạy** | tFA thấy tNK, tVA · tNK thấy tFA, tVA · tVA thấy tFA, tNK |
| ↳ Tiêu đề nhóm | `KIT_APPS[i].Name` | kiểu tiêu đề mục (Sec) màu xanh thương hiệu |
| ↳ Dòng mô tả | `KitAppDesc(key)` | chữ phụ, cho phép 2 dòng |
| ↳ Dòng trạng thái | `KitStatusText(key)` | *Đã có · phiên bản X · đường dẫn* · *(đường dẫn tự chọn)* · *Chưa có trên máy này.* – **tính lại mỗi lần mở trang & sau mỗi nút** |
| ↳ Hàng nút | `for a := Low(TKitAction) to High(TKitAction)`: `KitActionCaption(a)` + `KIT_ACTION_ICON[a]` | Mở (`play`, nút chính) · Cài / cài lại… (`file-down`) · Chọn đường dẫn… (`folder-open`) · **Di chuyển…** (`folder-input`, chỉ khi đã có – mục 6c) · Giới thiệu (`info`) – cách nhau 10 px |

Hành vi nút (giống nhau):
- **Mở**: có app → `KitLaunch(f, [])` (mở thường, không tham số); chưa có → hộp thoại mục 6 rồi mở.
- **Cài / cài lại…**: luôn hiện hộp thoại mục 6 (kể cả khi đã có – để cài bản mới nhất đè lên).
- **Chọn đường dẫn…**: hộp chọn tệp, chỉ nhận đúng tên exe của app đó (`Exe` + `.exe` trên Windows) → `KitSetManualPath`.
- **Giới thiệu**: mở `KIT_APPS[i].Page` bằng trình duyệt.
- Mã mẫu: `TMainForm.BuildSettingsTab` (đoạn *Ứng dụng liên kết*), `SetLinkClick`, `SettingsActivated` trong `src/tfa_main.pas`.
- Gọi `KitLinkInit` / nối `KitTranslate` **trước khi dựng giao diện** – không thì trang hiện chữ tiếng Việt khi chạy tiếng Anh.

Bản dịch tiếng Anh (thêm vào `lang/en.po` của app – giữ đúng như vầy):

| Tiếng Việt | English |
|---|---|
| Ứng dụng liên kết | Linked apps |
| Các app máy tính của tinsoftware tự tìm thấy nhau trên máy này (mỗi app tự ghi danh khi mở – không cần cài đặt, không cần quyền quản trị) để gửi việc qua lại. | tinsoftware desktop apps find each other on this machine (each app registers itself when opened – no installer, no admin rights) to hand work to one another. |
| App chưa có thì cài tự động từ trang phát hành chính thức (kiểm tra SHA-256). | Missing apps can be installed automatically from the official release page (SHA-256 checked). |
| Kiểm kê dung lượng & phân quyền thư mục, file trùng lặp, báo cáo cho IT. | Audits folder size & permissions, duplicate files, reports for IT. |
| Quét mạng nội bộ, kho thiết bị, giám sát – tìm thư mục chia sẻ rồi gửi sang tFolderAudit kiểm kê. | Local network scan, device inventory, monitoring – finds shared folders and sends them to tFolderAudit for auditing. |
| Tải video / playlist theo quy tắc, quản lý thư viện video và xử lý hàng loạt (cắt, đổi khung, tốc độ…). | Downloads videos / playlists by rules, manages a video library and batch-processes videos (trim, reframe, speed…). |
| Dọn rác hệ thống, trình duyệt, Zalo, cache AI & lập trình an toàn – xem trước, cách ly, hoàn tác. | Safely cleans system, browser, Zalo, AI & developer caches – preview, quarantine, undo. |
| Đã có · phiên bản %s · %s | Installed · version %s · %s |
| Đã có · %s | Installed · %s |
| (đường dẫn tự chọn) | (custom path) |
| Chưa có trên máy này. | Not on this machine. |
| Mở · Cài / cài lại… · Chọn đường dẫn… · Giới thiệu | Open · Install / reinstall… · Choose path… · About |
| %s chưa có trên máy này. | %s is not on this machine. |
| Tải & cài tự động: tải bản mới nhất từ trang phát hành chính thức (kiểm tra SHA-256), giải nén vào %s – không cần quyền quản trị. | Download & install automatically: gets the latest version from the official release page (SHA-256 checked) and extracts it to %s – no admin rights needed. |
| Linux: cài gói .deb hoặc .tar.gz ở trang tải, rồi mở lại. | Linux: install the .deb or .tar.gz package from the download page, then try again. |
| Tải & cài tự động · Chọn đường dẫn… · Mở trang tải · Đóng | Download & install · Choose path… · Open download page · Close |
| Ứng dụng khác của tinsoftware – đã có trên máy thì bấm để mở, chưa có thì mở trang giới thiệu | Another tinsoftware app – click to open it if installed, otherwise its web page |

Mỗi chuỗi `_()` trong unit **≤ 255 byte** (tVideoAuto / tNetKit nhúng bản dịch bằng hằng chuỗi Pascal – dài hơn là không tra được): câu dài thì tách 2 `_()`.

Đổi mô tả app / chữ trên trang → sửa `tkit_link.pas` + bảng này ở **bản gốc**, rồi chép sang các app.

### 6c. Thư mục cài & di chuyển thư mục cài – QUY TẮC CHUNG mọi app tKit

**Cài vào đúng thư mục người dùng chọn.** Hộp thoại mục 6 có ô **Cài vào** + **Chọn thư mục…**:
- Giải nén **thẳng vào** thư mục đó – gói có một thư mục gốc (`tNetKit\…`, `tNetKit-win64\…`) thì **bỏ cấp đó**, không tạo
  `E:\SOFTWARE\tNetKit\tNetKit\`. Chọn `E:\SOFTWARE\tNetKit` → exe nằm ở `E:\SOFTWARE\tNetKit\tNetKit.exe`.
- Thư mục chọn **không trống** và không phải bản cũ của chính app đó (không có `<Exe>.exe`) → hỏi: *Cài vào thư mục con
  `<chọn>\<Tên>`* (nút chính) / *Cài thẳng vào đây* / Huỷ – tránh trộn file với app khác.
- Đã có bản cũ ở đó → cài đè (như cập nhật: file đang chạy đổi tên `.old`, giữ nguyên dữ liệu portable `data\`, `portable.txt`).
- Gợi ý mặc định **`KitSuggestDir(key)`** theo thứ tự:
  1. **Cạnh các app tKit đã có**: thư mục cha chung của app đang chạy / app tKit đã ghi danh, khi thư mục app nằm trong thư mục riêng mang
     tên app (VD `E:\SOFTWARE\tFolderAudit\tFolderAudit.exe` → gợi ý `E:\SOFTWARE\tNetKit`). Cha tên `tinsoftware` càng đúng.
  2. Không có → `%LOCALAPPDATA%\tinsoftware\<Tên>` (Windows) · `~/.local/opt/tinsoftware/<tên>` (macOS) – **thư mục cha `tinsoftware`
     rồi tới thư mục từng app**.
- Thư mục cần quyền quản trị (`C:\Program Files\…`) → báo trước, gợi ý chạy quyền quản trị hoặc chọn chỗ khác; không tự xin UAC giữa chừng.
- Cài xong lưu `InstallDir` cùng chỗ với `ManualPath` (registry `HKCU\Software\tinsoftware\tKit\<Tên>` / tệp ghi danh) để lần sau gợi ý đúng.

**Di chuyển thư mục cài (giữ cấu hình, tự sửa đường dẫn).** Có ở 2 chỗ, cùng một luồng `KitMoveApp(key, newDir)`:
- Cài đặt › **Ứng dụng liên kết** › từng app: thêm nút **Di chuyển…** (`folder-input`) sau *Chọn đường dẫn…* – chỉ hiện khi app đã có trên máy.
- Cài đặt › **Bản quyền & cập nhật** của chính app: dòng **Thư mục cài** `<đường dẫn>` + **Mở thư mục** · **Di chuyển…**.

Luồng (giống nhau mọi app):
1. Chọn thư mục mới (quy tắc "không lồng thêm cấp" như trên; thư mục mới phải trống hoặc chưa có) → hộp xác nhận ghi rõ *từ → tới*,
   dung lượng, những gì sẽ được sửa đường dẫn.
2. App kia **đang chạy** → nhờ nó tự đóng (gửi lệnh `--quit` qua tKit Link, chờ ≤ 10 giây) hoặc báo người dùng đóng; không giết tiến trình.
   Di chuyển **chính app đang chạy**: chép sang chỗ mới → mở exe mới với `--moved-from "<thư mục cũ>"` → app cũ thoát → exe mới kiểm tra đủ
   file (số file, cỡ, SHA-256 exe) rồi mới xoá thư mục cũ.
3. **Chép rồi mới xoá** (không `MoveFile` khác ổ): chép cả thư mục (exe, `tools\`, dữ liệu portable `data\`, `portable.txt`, `*.lic`),
   kiểm tra, rồi xoá thư mục cũ. Lỗi giữa chừng → giữ nguyên chỗ cũ, xoá bản chép dở, báo lỗi.
4. **Sửa mọi đường dẫn trỏ vào chỗ cũ** – mỗi app khai báo phần riêng qua `KitOnMoved(OldDir, NewDir)` (gọi lúc exe mới mở lần đầu):
   - ghi danh tKit Link (`KitRegisterSelf` tự ghi lại), `ManualPath` / `InstallDir` của app khác trỏ vào chỗ cũ;
   - lối tắt Desktop / Start menu (`.lnk` trỏ vào exe cũ → sửa đích), menu chuột phải Explorer (`XMenuRefresh` hoặc tương đương);
   - lịch Task Scheduler / cron của app (`--job …` với exe cũ), dịch vụ / tác vụ khởi động cùng Windows;
   - cấu hình trợ lý AI (MCP) đã thêm (chạy lại `--mcp-install` cho các trợ lý đã có app – mục 7a);
   - đường dẫn tuyệt đối trong cấu hình của app (thư mục báo cáo mặc định nằm trong thư mục cài…) → đổi sang chỗ mới.
5. Dữ liệu ở `%APPDATA%\tinsoftware\<App>` (bản không portable) **không di chuyển** – chỉ dữ liệu nằm cạnh exe đi theo.
6. Ghi nhật ký `move-log.txt` ở chỗ mới; báo xong: *Đã chuyển tới … · đã sửa N lối tắt, M lịch, K trợ lý AI*.

API trong bản gốc `tkit_link.pas` (tFolderAudit – đã có, chép y nguyên sang mọi app): `KitSuggestDir`, `KitDirKind` (trống / đã có app
này / có tệp khác), `KitInstallTo(key, dir, …)` (`KitInstall` cũ = `KitInstallTo(key, KitSuggestDir(key), …)`; giải nén ra thư mục tạm rồi
chép thẳng – bỏ thư mục gốc duy nhất của gói), `KitInstalledDir`, `KitAppRunning`, `KitCopyTree` / `KitDeleteTree`, `KitFixShortcuts`
(PowerShell WScript.Shell – Desktop, Start menu, Startup), `KitMoveApp` (app khác: chép → so số tệp & dung lượng → xoá chỗ cũ → ghi
`Path` / `Cli` / `InstallDir` / `MovedFrom`, sửa `ManualPath`, lối tắt), `KitMoveSelfPrepare` + chạy exe mới `--new-window --moved-from
"<cũ>"` rồi thoát, `KitHandleMoved` (gọi sau khi cửa sổ hiện ~1,5 giây: đọc `--moved-from` / `MovedFrom`, xoá thư mục cũ – thử 10 giây,
sửa lối tắt, gọi `KitOnMoved`), `KitOnMoved` (biến thủ tục app gán – mẫu `TfaAfterMove` trong `src/tfa_main.pas`: `schtasks /Change /TR`
từng lịch, `McpClientInstall` cho trợ lý đã thêm, khởi động cùng Windows; menu Explorer tự sửa nhờ `XMenuRefresh` lúc mở). Giao diện mẫu:
`KitPickDir` / `KitMoveDialog` (`src/tfa_kitlink.pas`), Cài đặt › Bản quyền & cập nhật › **Thư mục cài** (`SetMoveSelfClick`).
`KitActionCaption(kaMove)` = *Di chuyển…* / *Move…*, `KIT_ACTION_ICON[kaMove]` = `folder-input`; chữ hộp thoại *Cài vào* / *Install to*,
*Chọn thư mục…* / *Choose folder…*, *Thư mục cài* / *Install folder*.

### 6b. Ô giới thiệu app khác (thanh trạng thái) – kiểm tra đã cài rồi mới mở web

Bấm ô giới thiệu (tFolderAudit / tNetKit / tVideoAuto xoay vòng): `if not KitLaunchIfInstalled(<tên app>) then <mở Url trang giới thiệu>`.
Đã có trên máy → mở luôn app; chưa có → trang giới thiệu (không hiện hộp thoại cài – ô này là giới thiệu, không phải tính năng).
Chú thích dòng 2 dùng `KitPromoHint` (giống nhau ở mọi app).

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

## 7a. Trợ lý AI (MCP) – nút **Thêm vào mọi trợ lý AI có trên máy** (GIỐNG HỆT ở mọi app có `--mcp`)

App tKit nào có máy chủ MCP (`<cli> --mcp`, stdio) thì **không bắt người dùng tự sửa JSON**: trang **Cài đặt › Trợ lý AI (MCP)** có nút
chính **Thêm vào mọi trợ lý AI có trên máy** – app tự ghi đúng tệp cấu hình của từng trợ lý AI. Mẫu chuẩn: tFolderAudit
(`src/tfa_mcpclients.pas` + trang `PgSetAi` trong `tfa_main.pas`, dòng lệnh trong `tfa_cli.pas`).

**Lõi (không LCL)** – chép `tfa_mcpclients.pas` thành `<app>_mcpclients.pas`, đổi `MCP_SERVER_NAME` (= key MCP viết thường: `tfolderaudit`,
`tnetkit`, `tvideoauto`…) và đường dẫn exe dòng lệnh của app. Danh sách trợ lý AI & tệp cấu hình (giữ đúng thứ tự, thêm mới thì sửa
bản gốc rồi chép):

| Key | Trợ lý AI | Tệp cấu hình (Windows · macOS / Linux) | Kiểu |
|---|---|---|---|
| `claude-desktop` | Claude Desktop | `%APPDATA%\Claude\claude_desktop_config.json` **và** bản Microsoft Store `%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\claude_desktop_config.json` (+ `%LOCALAPPDATA%\Claude-Data\*\`) · `~/Library/Application Support/Claude/` · `~/.config/Claude/` | `mcpServers` |
| `claude-code` | Claude Code | `~/.claude.json` (mục `mcpServers` gốc – phạm vi user) | `mcpServers` |
| `cursor` | Cursor | `~/.cursor/mcp.json` | `mcpServers` |
| `windsurf` | Windsurf | `~/.codeium/windsurf/mcp_config.json` | `mcpServers` |
| `antigravity` | Antigravity | `~/.gemini/config/mcp_config.json` (bản cũ `~/.gemini/antigravity/mcp_config.json`) | `mcpServers` |
| `gemini-cli` | Gemini CLI | `~/.gemini/settings.json` | `mcpServers` |
| `vscode` | VS Code (Copilot) | `<AppData>/Code/User/mcp.json` | `servers` + `"type": "stdio"` |
| `cline` | Cline (VS Code) | `<AppData>/Code/User/globalStorage/saoudrizwan.claude-dev/settings/cline_mcp_settings.json` | `mcpServers` |
| `codex` | Codex (OpenAI) | `~/.codex/config.toml` | TOML `[mcp_servers.<tên>]` |
| `lmstudio` | LM Studio | `~/.lmstudio/mcp.json` | `mcpServers` |

Mục ghi vào: `"<tên>": { "command": "<đường dẫn exe dòng lệnh>", "args": ["--mcp", …] }`.

**Quy tắc ghi (bắt buộc):**
- Ghi vào **mọi** tệp cấu hình tìm thấy của trợ lý đó (Claude Desktop hay có 2–3 bản – app chỉ đọc một, không biết bản nào).
- **Sao lưu** trước khi sửa: `<tệp>.bak-<app>-<thời gian>`. Giữ nguyên mọi mục khác (số thực giữ dạng thập phân, không đổi thứ tự lạ);
  chỉ đặt / cập nhật `mcpServers.<tên>`.
- **Tự sửa lỗi hay gặp:** tệp có hai khối `{ }` liền nhau (người dùng dán thêm ở cuối – Claude báo *Unexpected non-whitespace character
  after JSON*) → gộp lại (`McpRepairJson`; **fpjson `GetJSON` chỉ đọc khối đầu và im lặng bỏ phần sau – luôn chạy sửa trước khi đọc**);
  `mcpServers` dán nhầm vào trong `preferences` → dời ra gốc. Lỗi kiểu khác: **không đụng**, báo rõ tệp & dòng.
- Trạng thái mỗi dòng: *chưa cài* · *có trên máy – chưa thêm* · **đã thêm** · *tệp lỗi – bấm Thêm / sửa để sửa*.

**Giao diện (Cài đặt › Trợ lý AI (MCP))** – cùng bố cục ở mọi app:
1. Đoạn giới thiệu (hỏi bằng lời, trợ lý AI tự chạy `<cli> --mcp`, không cần mở app; mặc định chỉ đọc).
2. Mục **Thêm nhanh vào trợ lý AI trên máy này**: nút chính **Thêm vào mọi trợ lý AI có trên máy** (biểu tượng `plug`) – chỉ ghi vào trợ
   lý **có trên máy**; không thấy cái nào → báo cài Claude Desktop (claude.ai/download) hoặc chọn từng dòng.
3. Mỗi trợ lý một dòng: tên + trạng thái + **Thêm / sửa** · **Gỡ**.
4. Xong → hộp thoại liệt kê ✓ / ✗ từng trợ lý + **Bước cuối**: *thoát hẳn trợ lý AI (Claude Desktop: chuột phải biểu tượng ở khay hệ thống
   › Quit) rồi mở lại* + một câu hỏi mẫu của app.
5. Dưới cùng giữ phần **tự sửa tay** từng bước (Claude Desktop › Settings › Developer › Edit Config; Claude Code
   `claude mcp add --scope user <tên> -- "<cli>" --mcp` rồi `claude mcp list`; VS Code `.vscode/mcp.json`) và **câu hỏi mẫu**.
- MCP là PRO thì nút cũng qua cổng PRO (tFolderAudit: `pfMcp`).

**Dòng lệnh** (giống nhau mọi app): `--mcp-clients` (liệt kê + trạng thái) · `--mcp-install <key|all> [--mcp-roots …] [--mcp-allow-write]`
· `--mcp-uninstall <key|all>` · `--mcp-config` (in đoạn cấu hình).

**CI:** HOME giả (Linux) – tệp Claude Desktop có hai khối `{ }` + `mcpServers` trong `preferences` → `--mcp-install all` phải gộp, dời ra
gốc, giữ số thực; Cursor / Codex được thêm; `--mcp-clients` báo *đã thêm*; `--mcp-uninstall cursor` gỡ sạch (mẫu trong
`.github/workflows/build.yml` của tFolderAudit).

## 7b. Kế hoạch áp dụng cho các app tKit (làm ở lần build kế tiếp của từng app)

| App | Việc cần làm | Trạng thái |
|---|---|---|
| tFolderAudit (`tfa`) | Bản gốc – nút Thêm vào mọi trợ lý AI, `--mcp-clients/--mcp-install/--mcp-uninstall`, CI | ✔ từ 1.0.15 |
| tVideoAuto (`tva`) | Có / thêm máy chủ MCP `--mcp` → chép lõi mục 7a (`tva_mcpclients.pas`, tên `tvideoauto`), trang Cài đặt › Trợ lý AI (MCP) đúng bố cục, 4 tham số dòng lệnh, test CI HOME giả, i18n EN, hướng dẫn vi + en | ✔ từ 1.0.19 (`tva_mcpclients.pas`, e2e mục 7) |
| tNetKit (`tnk`) | MCP mục 7a ✔ (`tnk_mcpclients.pas`). Còn: 2 điểm nối sang tFA (mục 5: Kiểm tra truy cập từ Máy này › Chia sẻ, Tăng trưởng gần đây từ cảnh báo ổ sắp đầy); sức khoẻ ổ đĩa cho cả dàn máy (nếu làm) dùng chung `tkit_smart.pas`, xem chi tiết mở tFA `--page disk` | ◐ MCP xong · điểm nối lần build sau |
| tCleanKit (`tck`) | MCP mục 7a ✔ (`tck_mcpclients.pas`); điểm nối sang tFA ✔ (Thùng rác `--page recycle`, ô ổ đĩa `--page tree` / `disk`, tệp trùng `--page dup`, Dung lượng ứng dụng); `tkit_link.pas` đồng bộ bản gốc 12/2026 ✔; menu chuột phải mục 7c ✔ (`tck_xmenu.pas` – ổ đĩa / thư mục / nền, Linux Nautilus / Dolphin / Nemo; một cửa sổ `tck_single.pas`); extension trình duyệt mục 7d ✔ (`tck_nativehost.pas`) | ✔ 0.1.10 |
| tMediaKit (`tmk`) | Ghi danh `tmk` ✔ (`tmk_kitlink.pas`, `TMK_CAPS`), Ứng dụng liên kết, ô giới thiệu app (mục 6b), bản quyền TMK / TKS, `--capabilities` / `--find-app`, Chuẩn tKit 12/2026. MCP mục 7a ✔ (`tmk_mcp.pas` – công cụ media chỉ tạo file mới, `tmk_mcpclients.pas`, tên `tmediakit`, CI HOME giả); menu chuột phải mục 7c ✔ (`tmk_xmenu.pas`, lệnh nhanh `tmk_xtools.pas`, một cửa sổ `tmk_single.pas` – hộp thư file, chạy cả Linux; CI ghi / gỡ registry). Còn: gói macOS | ✔ 0.4.4 (MCP, menu chuột phải) |

**Chuẩn tKit 12/2026** (tên gọi chung của đợt này – dán câu "Áp dụng Chuẩn tKit 12/2026" cho phiên làm app khác; mọi app tKit, làm ở lần build kế tiếp): (1) bấm logo góc trái = Giới thiệu, **tiêu đề cửa sổ không ghi phiên bản** (`<Tên app> – <câu giới thiệu>`); **Giới thiệu: khối tác giả nền nhạt có đúng một dòng Ủng hộ ngay dưới dòng tác giả, mục Hướng dẫn tiêu đề riêng – các link cùng một dòng** (`heart` · "Thấy app hữu ích? Ủng hộ tinsoftware (cà phê giúp code chạy nhanh hơn)" – bản mẫu `src/tfa_aboutform.pas`, link tinsoftware.net/gioi-thieu#lien-he – không ghi số tài khoản trong app, không nút / hộp nhắc, ẩn ở bản cửa hàng; chi tiết tGKIT mục 7); (2) **nút phiên bản cố định**
trên thanh đầu, màu xanh / cam / đỏ theo tình trạng cập nhật (tGKIT mục 5); (3) cài vào thư mục chọn + **Di chuyển…** thư mục cài (mục 6c –
cần bản `tkit_link.pas` mới từ tFolderAudit trước). Trạng thái: tFolderAudit – ✔ 1.0.25 (bản mẫu; tiêu đề không phiên bản từ 1.0.26) · tVideoAuto – ✔ 1.0.27 · tNetKit – ✔ 0.1.14 · tCleanKit – ✔ 0.1.10 ·
tMediaKit – ✔ 0.4.4 · tCamKit – ✔ 0.7.2 (ghi danh `tcc` – có trong `KIT_APPS` từ đợt này; Di chuyển… chạy từ 0.7.2) · tDesKit – ✔ 0.1.8 (ghi danh `tdk` có trong `KIT_APPS` của bản gốc sau tFolderAudit 1.0.25).

Mỗi app làm xong: đánh ✔ + số phiên bản ở bảng này **trong bản gốc** (tFolderAudit) rồi chép skill sang các app.

## 7c. Menu chuột phải Explorer – QUY TẮC CHUNG mọi app tKit

- Mỗi app **một menu con** trong menu chuột phải Explorer, tên = tên app **viết cách từng chữ**: `t F o l d e r A u d i t ▸`,
  `t N e t K i t ▸`, `t C l e a n K i t ▸`… – dùng `KitMenuTitle(AppName)` trong `tkit_link.pas` (không tự gõ). Lý do: dễ nhận ra giữa
  menu của phần mềm khác, giống nhau mọi app tKit.
- Ghi tĩnh vào **HKCU\Software\Classes** (`Directory\shell`, `Drive\shell`, `Directory\Background\shell` dùng `%V`, `*\shell` cho
  file): khoá `<App>` có `MUIVerb` = KitMenuTitle, `Icon` = exe, `SubCommands` = "" + `shell\NN_lệnh` (`MUIVerb`, `CommandFlags` $20 =
  vạch ngăn trước, `command`). Không DLL shell extension, không cần quyền quản trị, gỡ sạch được. Windows 11: nằm ở "Hiện thêm tuỳ chọn".
- Chỉ đưa **lệnh của chính app** (không lặp lệnh của app tKit khác – muốn thì mở app kia qua tKit Link). Bật / tắt từng lệnh ở Cài đặt ›
  Menu chuột phải; dòng lệnh `--explorer-menu on|off [--off <mã lệnh>]` để IT triển khai hàng loạt.
- Mở app: tự ghi lại khi exe dời chỗ (portable), đổi ngôn ngữ hoặc máy còn menu kiểu cũ của app (bản gốc: `tfa_xmenu.pas`, `XMenuRefresh`).
- Lệnh nhanh không cần cửa sổ chính (sao chép đường dẫn, mã băm…) chạy bằng exe giao diện với tham số riêng rồi thoát (`tfa_xtools.pas`).
- **Một cửa sổ hay cửa sổ mới (đã chốt):** lệnh **nhanh** (sao chép đường dẫn, mã băm, thuộc tính, xoá thư mục rỗng, mở dòng lệnh…)
  luôn chạy **riêng** rồi thoát; lệnh **mở màn hình / thẻ** chuyển sang **cửa sổ đang chạy** của app (mutex + vùng nhớ chung lưu HWND +
  `WM_COPYDATA`, theo phiên `Local\` **và mức quyền** – quản trị / thường không gửi nhau được), dùng lại dữ liệu sẵn có (thư mục trong cây
  đã quét → nhảy tới nhánh), gom các lần gọi khi chọn nhiều mục (~0,7 giây), đang bận thì hỏi *Dừng & làm việc mới / Mở cửa sổ mới /
  Huỷ*. Ngoại lệ: `--new-window`, giữ **Shift**, Cài đặt "Luôn mở cửa sổ mới", khởi động ẩn ở khay. Bản gốc: `tfa_single.pas`.
- **Mở dòng lệnh tại đây ▸** (menu con lồng): cmd / PowerShell (pwsh 7 nếu có) / Windows Terminal, thường & quyền quản trị (`HasLUAShield`,
  ShellExecute `runas`); cmd dùng `pushd` để vào được `\\máy\chia sẻ`; "C:\" → Windows Terminal `-d "C:\."`. Mỗi app tKit cần thì dùng
  chung cách này (một nơi trong menu của app, không lặp ở app khác).

## 7d. Extension trình duyệt **tKit tinsoftware** – QUY TẮC CHUNG mọi app tKit
- Phương án: `docs/tkit-extension.md` (tFolderAudit) · mã extension + hợp đồng giao thức: repo `tinsoftware/tKit-extension` (`PROTOCOL.md`).
- Unit chung **`tkit_browser.pas`** (bản gốc tFolderAudit, chép y nguyên): đăng ký chương trình nhận `net.tinsoftware.<key>` (Native Messaging –
  Chrome / Edge / Chromium / Brave / Cốc Cốc / Firefox, HKCU / home, không cần quyền quản trị), khung tin, vòng phục vụ có sẵn `tkit.hello` ·
  `tkit.open` (chỉ trang app cho phép) · `tkit.status`. Thêm ID cửa hàng vào `TKIT_EXT_IDS` ở bản gốc rồi chép.
- Mỗi app: bản dòng lệnh gọi `KitNativeHostRun` khi `KitIsNativeHostLaunch` (tham số `chrome-extension://…` / `tkit@tinsoftware.net`); lệnh riêng
  `<key>.*` theo luật của app (phạm vi, nhật ký, Pro) – không trả mật khẩu / khoá; `Hello` khai `pages` + `actions` (`KitAction`).
- Giao diện: cuối trang Cài đặt › Ứng dụng liên kết – khối **Trình duyệt – extension tKit tinsoftware**: dòng trạng thái `KitBrowserSummary`,
  nút **KẾT NỐI TRÌNH DUYỆT** (`KitBrowserInstallAll`) · **Gỡ kết nối**; dòng lệnh `--browser-status` / `--browser-install [ds]` / `--browser-uninstall [ds]`;
  sau Di chuyển… gọi `KitBrowserRefresh`. Chỉ đăng ký khi người dùng bấm. Bản đầu tiên: tNetKit (`tnk.ping/ports/vendor/whois/dns/device`; đợt 2 thêm `tnk.local` / `tnk.scan` – popup và cầu nối bản web).
- **Đã dùng:** tNetKit (`tnk_nativehost`) · tVideoAuto (`tva_nativehost`) · tCleanKit (`tck_nativehost`) · tMediaKit (`tmk_nativehost`) · tDesKit (`tdk_nativehost`) · tCamKit (`tcc_nativehost`) · **tFolderAudit** (`tfa_nativehost`: `tfa.open`, `tfa.downloads` – chỉ mở bản giao diện với tham số mục 5;
  bản giao diện `tFolderAudit.exe` cũng nhận làm chương trình nhận khi máy chỉ có exe đó). Ngữ cảnh mới tFA cần extension hỗ trợ: `contexts: popup`
  (nút trong popup, không cần chọn chữ) · `match: path` (đường dẫn Windows / UNC / `file://`).
- Windows: trình duyệt có thể chạy chương trình nhận trong một Job – mở app chính bằng **`KitNativeLaunch`** (bản gốc `tkit_browser`:
  `CreateProcessW` + `CREATE_BREAKAWAY_FROM_JOB` + `AllowSetForegroundWindow`, bị từ chối thì dự phòng `KitLaunch`); `tkit.open` đã dùng sẵn. Chưa thử trên Windows thật.
- Bản giao diện nhận `--page` cho mọi trang khai trong `pages` (tkit.open gửi `--page <trang>`).

## 8. Kiểm tra trước khi commit

- [ ] Bản giao diện **và** dòng lệnh gọi `KitRegisterSelf` với `Caps` đúng bảng mục 5.
- [ ] `TKIT_APPS_INI=/tmp/a.ini app --capabilities` → ini có `[<Tên>]` đúng `Path` / `Cli` / `Version` / `Caps`.
- [ ] Thư mục bên cạnh chứa exe app kia → `--find-app <key>` báo `source=sibling`; xoá đi → báo chưa có (mã thoát 1).
- [ ] Nút gọi app kia khi chưa cài → hộp thoại 4 nút; *Chọn đường dẫn…* lưu được; *Tải & cài tự động* kiểm SHA-256 (thử trên Windows).
- [ ] Cài vào thư mục chọn: không lồng thêm cấp; gợi ý cạnh app tKit đã có / `…\tinsoftware\<Tên>`; Di chuyển… giữ cấu hình, sửa lối tắt, lịch, menu Explorer, MCP (mục 6c).
- [ ] App kia bản cũ (không `Caps`) → chỉ mở thường, không truyền tham số lạ.
- [ ] Trang **Cài đặt › Ứng dụng liên kết** đúng mục 6a (so với ảnh mẫu), cả tiếng Việt & tiếng Anh.
- [ ] Biên dịch chéo Windows (unit dùng `Registry` / `ShellApi` – chỉ có trên Windows).
- [ ] App có `--mcp`: trang **Cài đặt › Trợ lý AI (MCP)** có nút **Thêm vào mọi trợ lý AI có trên máy** đúng mục 7a; `--mcp-install all` qua test HOME giả.
- [ ] Đổi hợp đồng tham số → sửa bảng mục 5 ở **bản gốc** rồi chép skill + unit sang các app.
