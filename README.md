# tNetKit

**Quét mạng & kiểm kê thiết bị** – công cụ cho IT văn phòng, doanh nghiệp nhỏ (tinsoftware).

- Quét dải mạng: IP, tên máy (DNS / NetBIOS), MAC, nhà sản xuất, loại thiết bị, cổng dịch vụ đang mở, độ trễ.
- **Kho thiết bị** ghi nhớ mọi thiết bị đã thấy: đặt tên, nhóm, ghi chú, đánh dấu đã duyệt.
- **So sánh giữa các lần quét**: thiết bị mới, không còn thấy, đổi IP, đổi cổng.
- **Báo cáo HTML tiếng Việt**, CSV (Excel), JSON.
- Công cụ: ping liên tục, quét cổng có banner, máy tính subnet, Wake-on-LAN, card mạng.
- **Không cần Npcap / WinPcap, không cần quyền quản trị.** Portable.
- Bản dòng lệnh cho máy chủ & lịch quét định kỳ.
- Tiếng Việt / English.

> ⚠️ Chỉ quét mạng bạn quản lý hoặc được chủ hệ thống cho phép bằng văn bản. Mặc định tNetKit chỉ quét dải nội bộ và ghi mọi lần
> quét vào nhật ký kiểm toán.

Trang sản phẩm: https://tinsoftware.net/app/tnetkit · Hỗ trợ: tinsoftware89@gmail.com

## Tài liệu

- [Hướng dẫn sử dụng](docs/huong-dan-su-dung.md) · [User guide](docs/user-guide.md) · [Bản dòng lệnh](docs/huong-dan-dong-lenh.md)
- [Giai đoạn 1 – kỹ thuật & lộ trình](docs/gd1-desktop.md) · [Thuật ngữ](docs/thuat-ngu.md)
- Quy ước phát triển: [CLAUDE.md](CLAUDE.md) · giao diện [tGKIT](docs/tGKIT.md) · thương hiệu [BRAND](docs/BRAND.md)

## Build

Lazarus 3 / Free Pascal 3.2.

```
lazbuild --ws=gtk2 tnk.lpi                                   # giao diện → bin/tNetKit
fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/cli -FEbin tnkcli.lpr    # dòng lệnh → bin/tnkcli
ln -sf tnkcli bin/tnetkit-cli                                 # tuỳ chọn: cùng kiểu tên với tfolderaudit-cli / tcleankit-cli
bash tests/e2e.sh                                            # chạy thử bản dòng lệnh
bash scripts/cross-win64.sh                                  # biên dịch chéo bin/tNetKit.exe trên Linux
```

Tài nguyên (biểu tượng Lucide, phông, dữ liệu OUI, hướng dẫn) đã commit sẵn trong `assets/*.res`; dựng lại bằng
`scripts/build-assets.sh` và `scripts/build-guide.sh`.

## Giấy phép bên thứ ba

- Biểu tượng [Lucide](https://lucide.dev) – ISC.
- Phông Chakra Petch, Exo 2 – SIL OFL 1.1 (`assets/fonts`).
- Dữ liệu nhà sản xuất: IEEE OUI qua gói npm [`oui-data`](https://www.npmjs.com/package/oui-data) – BSD-2-Clause.
