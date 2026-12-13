# Tra cứu hiện trường – tNetKit

*English: [Field reference](reference.md)*

Sổ tay bỏ túi cho kỹ thuật viên mạng: số liệu chuẩn, cách thi công, cách kiểm tra và lỗi hay gặp. Dùng được khi không có
Internet. Mỗi chủ đề có cùng một khung: **thẻ bỏ túi → thuật ngữ → phân loại & thông số → thi công / đấu nối → kiểm tra →
lỗi thường gặp → liên quan trong tNetKit → chuẩn tham chiếu**.

> Số liệu lấy theo các chuẩn công khai (TIA, ISO/IEC, IEEE, IETF, IANA) – trang này chỉ tóm tắt số liệu kỹ thuật, không chép
> văn bản chuẩn. Thông số riêng của từng hãng (thiết bị, module, cáp) luôn ưu tiên theo tài liệu (datasheet) của hãng.

## 1. Cáp đồng (cáp xoắn đôi)

### 1.1 Thẻ bỏ túi

| Loại (TIA) | Lớp (ISO/IEC) | Tần số | Tốc độ thường dùng | Khoảng cách tối đa |
|---|---|---|---|---|
| Cat5e | Class D | 100 MHz | 1 Gbps · 2.5 Gbps | 100 m |
| Cat6 | Class E | 250 MHz | 1 Gbps · 5 Gbps · 10 Gbps | 100 m (10 Gbps: chỉ ~37–55 m) |
| Cat6A | Class EA | 500 MHz | 10 Gbps | 100 m |
| Cat7 / Cat7A | Class F / FA | 600 / 1000 MHz | 10 Gbps | 100 m – chỉ có ở ISO, không phải chuẩn TIA |
| Cat8 (8.1 / 8.2) | Class I / II | 2000 MHz | 25 / 40 Gbps | 30 m (trong phòng máy) |

- **100 m = 90 m tuyến cố định (permanent link) + tối đa 10 m dây nhảy** cộng cả hai đầu.
- Công trình mới: tối thiểu **Cat6**, đường trục / Wi-Fi 6E–7 / camera 4K nên **Cat6A**.
- **T568B** (phổ biến): cam trắng · cam · xanh lá trắng · xanh dương · xanh dương trắng · xanh lá · nâu trắng · nâu.

### 1.2 Thuật ngữ

- **U/UTP, F/UTP, U/FTP, S/FTP** – ký hiệu chống nhiễu theo ISO/IEC 11801: phần trước dấu `/` là lớp bọc **toàn cáp**
  (U = không, F = lá nhôm, S = lưới đồng, SF = cả hai), phần sau là lớp bọc **từng cặp** (UTP = không bọc, FTP = bọc lá nhôm).
  Cáp có chống nhiễu phải **tiếp đất liên tục hai đầu** (thanh patch panel, ổ cắm, đầu RJ45 có vỏ kim loại) – nối đất sai còn tệ hơn UTP.
- **Lõi đặc (solid)** – đi dây cố định trong tường / máng, bấm vào nhân (keystone) & patch panel.
  **Lõi bện (stranded)** – dây nhảy, mềm, suy hao cao hơn. **Đầu RJ45 cho lõi đặc và lõi bện khác nhau** – dùng sai dễ tiếp xúc kém.
- **AWG** – cỡ dây: 23–24 AWG cho dây cố định; dây nhảy mảnh 26–28 AWG chỉ dùng đoạn ngắn.
- **Vỏ cáp**: CM (thường) · CMR (đi trục đứng) · CMP (trong trần có gió hồi) theo NEC (Mỹ); **LSZH / LS0H** (ít khói, không halogen –
  IEC 60332 / IEC 61034) cho toà nhà đông người; EU dùng xếp hạng cháy CPR (Euroclass B2ca, Cca, Dca, Eca).
- **CCA** (nhôm mạ đồng) – rẻ nhưng **không đạt chuẩn**: điện trở cao, nóng khi chạy PoE, dễ gãy. Không dùng cho công trình.
- **Permanent link / Channel** – tuyến cố định (patch panel → ổ cắm) / cả kênh tính luôn dây nhảy hai đầu.

### 1.3 Phân loại & thông số

| Thông số kênh (channel) | Giới hạn | Ghi chú |
|---|---|---|
| Chiều dài | 100 m | 90 m cố định + 10 m dây nhảy |
| Trễ truyền (propagation delay) | ≤ 555 ns | đo trên kênh |
| Lệch trễ giữa các cặp (delay skew) | ≤ 50 ns | lớn hơn → lỗi ở 1 Gbps trở lên |
| Số điểm nối trong kênh | tối đa 4 | patch panel, ổ cắm, điểm nối giữa (CP) |

| Chuẩn Ethernet | Cặp dây dùng | Cáp tối thiểu |
|---|---|---|
| 10BASE-T / 100BASE-TX | 2 cặp (chân 1-2, 3-6) | Cat3 / Cat5 |
| 1000BASE-T | 4 cặp, hai chiều | Cat5e |
| 2.5GBASE-T / 5GBASE-T (IEEE 802.3bz) | 4 cặp | Cat5e / Cat6 |
| 10GBASE-T | 4 cặp | Cat6A (Cat6 ≤ 55 m) |
| 25G / 40GBASE-T | 4 cặp | Cat8, ≤ 30 m |

### 1.4 Chuẩn bấm (T568A / T568B)

![Đầu RJ45 (8P8C) đã bấm – thứ tự màu theo T568A và T568B](img/rj45-t568.svg)

| Chân | T568A | T568B | 10/100 Mbps |
|---|---|---|---|
| 1 | Xanh lá trắng | Cam trắng | TX+ |
| 2 | Xanh lá | Cam | TX− |
| 3 | Cam trắng | Xanh lá trắng | RX+ |
| 4 | Xanh dương | Xanh dương | – |
| 5 | Xanh dương trắng | Xanh dương trắng | – |
| 6 | Cam | Xanh lá | RX− |
| 7 | Nâu trắng | Nâu trắng | – |
| 8 | Nâu | Nâu | – |

- **Cáp thẳng** – hai đầu cùng một chuẩn (thường B–B). **Cáp chéo** – một đầu A, một đầu B (thiết bị đời cũ cùng loại nối nhau).
  Thiết bị hiện nay hầu hết có **Auto-MDIX** (tự đảo cặp) nên chỉ cần cáp thẳng.

![Cáp thẳng (B–B) và cáp chéo (A–B): sợi nào nối sang chân nào](img/rj45-straight-cross.svg)

- TIA xem T568A là sơ đồ ưu tiên, thực tế nhiều nơi dùng T568B – điều quan trọng là **thống nhất cả công trình**
  (cùng một chuẩn ở patch panel, ổ cắm, dây nhảy).
- **PoE**: kiểu A cấp nguồn trên cặp dữ liệu 1-2 / 3-6, kiểu B trên cặp 4-5 / 7-8; PoE 4 cặp (IEEE 802.3bt) dùng cả hai.

### 1.5 Thi công

1. Giữ xoắn tới sát điểm bấm: phần tháo xoắn **≤ 13 mm**.
2. Bán kính uốn khi đã lắp **≥ 4 lần đường kính cáp** (UTP); cáp có chống nhiễu ≥ 8 lần.
3. Lực kéo cáp 4 cặp **≤ 110 N** (~11 kg) – kéo bằng dây mồi, không giật.
4. Không bó chặt bằng dây rút nhựa, không dập, không đóng đinh ghim – dùng dây dán gai (velcro), máng, ống.
5. Đi tách xa cáp điện, đèn huỳnh quang, động cơ; bắt buộc giao nhau thì **cắt vuông góc 90°** (khoảng cách cụ thể theo
   TIA-569 / ISO/IEC 14763-2 và loại máng có vách ngăn hay không).
6. Chừa vòng dự phòng ở tủ và ổ cắm; **dán nhãn hai đầu cùng một mã** (TIA-606) – VD `TU01-PP1-24` ↔ `TU01-PP1-24`.
7. Bấm xong phải **đo** (mục 1.6) trước khi đóng trần / bàn giao.

**Bấm đầu RJ45** – dùng đầu bấm đúng loại cáp (Cat5e / Cat6, lõi đặc hay lõi bện), kìm bấm 8P8C; bấm xong cả hai đầu mới đo.

![Bốn bước bấm đầu RJ45](img/rj45-steps.svg)

![Lỗi bấm hay gặp – nhìn qua thân đầu bấm trong là thấy](img/rj45-faults.svg)

### 1.6 Kiểm tra & tiêu chí đạt

| Mức | Trả lời câu hỏi | Thiết bị | Khi nào dùng |
|---|---|---|---|
| **Kiểm thông mạch** (verification) | Dây có nối đúng chân không? | Máy test dây 2 khối, có đo chiều dài | Sửa chữa, kiểm nhanh |
| **Kiểm chạy được tốc độ** (qualification) | Tuyến này chạy được 1G / 10G không? | Máy kiểm tra mạng có thử tốc độ | Nâng cấp tốc độ, tìm lỗi chập chờn |
| **Chứng nhận** (certification) | Tuyến đạt đúng Cat6 / Cat6A theo chuẩn? | Máy chứng nhận cáp (đo suy hao, NEXT, return loss…) | Nghiệm thu công trình, bảo hành hãng cáp |

**Sơ đồ dây (wiremap) – các lỗi máy đo báo:**

- **Đứt (open)** · **Chập (short)** – một / nhiều sợi không thông hoặc chạm nhau.
- **Đảo trong cặp (reversed pair)** – hai sợi của một cặp đổi chỗ, VD chân 1 ↔ 2.
- **Lẫn cặp (crossed pair)** – cả cặp sang nhầm chân, VD cặp 1-2 ↔ 3-6 (cáp chéo không chủ ý).
- **Tách cặp (split pair)** – thông mạch đúng từng chân nhưng hai sợi trên một cặp chân lại thuộc **hai cặp xoắn khác nhau**.
  Máy test thông mạch đơn giản **không phát hiện được**; mạng vẫn lên nhưng nhiễu xuyên âm lớn → lỗi CRC, rớt về 100 Mbps.

### 1.7 Lỗi thường gặp

| Hiện tượng | Nguyên nhân hay gặp | Cách xử lý |
|---|---|---|
| Card chỉ chạy **100 Mbps** thay vì 1 Gbps | Đứt / tiếp xúc kém 1 trong 2 cặp 4-5, 7-8 (1 Gbps cần đủ 4 cặp) | Đo sơ đồ dây, bấm lại hai đầu, thay dây nhảy |
| Mạng chập chờn, lỗi CRC tăng dần | Tách cặp, bấm lỏng, cáp quá dài, đi sát cáp điện, cáp CCA | Đo chứng nhận / thay đoạn lỗi; kiểm tra đường đi cáp |
| Thiết bị PoE khởi động lại liên tục | Thiếu công suất PoE, cáp CCA / dây nhảy mảnh dài, sai cấp PoE | Kiểm tra ngân sách PoE của switch, thay cáp đồng nguyên chất |
| Chạy **bán song công** (half duplex), rất chậm | Một đầu đặt cứng tốc độ / song công, đầu kia tự động | Đặt cả hai đầu **tự động** (auto) |
| Không lên đèn link | Đứt cáp, đầu RJ45 sai loại, cổng tắt / hỏng | Thử dây nhảy khác, cổng khác, đo cáp |

### 1.8 Liên quan trong tNetKit

- [Máy này › Card mạng](page:host-nics) – tốc độ, song công từng card. Chẩn đoán ở [Máy này](page:host) báo
  **"Cáp chạy 100 Mbps (chưa đạt 1 Gbps)"**; Tổng quan mạng sau khi quét báo **"Card … chỉ chạy 100 Mbps"**.
- [Giám sát](page:monitor) – ping liên tục để bắt mạng chập chờn; [Nhật ký thiết bị](page:logs) nhận syslog *link up / down*
  từ switch.

### 1.9 Chuẩn tham chiếu

- ANSI/TIA-568.0-D, TIA-568.1-D, TIA-568.2-D (cáp đồng xoắn đôi) · TIA-569 (đường đi cáp) · TIA-606 (dán nhãn) · TIA-607 (tiếp đất).
- ISO/IEC 11801-1 (hệ thống cáp chung) · ISO/IEC 14763-2 (lắp đặt).
- IEEE 802.3 (Ethernet: 1000BASE-T, 802.3bz 2.5G/5G, 10GBASE-T, 802.3af/at/bt PoE).

## 2. Cáp quang

### 2.1 Thẻ bỏ túi

| Loại | Lõi | Màu vỏ (trong nhà) | 1 Gbps | 10 Gbps | 40 / 100 Gbps |
|---|---|---|---|---|---|
| OM1 | 62,5 µm | Cam | 275 m (SX) | 33 m (SR) | – |
| OM2 | 50 µm | Cam | 550 m (SX) | 82 m (SR) | – |
| OM3 | 50 µm | Xanh ngọc (aqua) | 550 m | 300 m | 100 m / 70 m (SR4) |
| OM4 | 50 µm | Xanh ngọc (nhiều nơi dùng tím) | 550 m | 400 m | 150 m / 100 m (SR4) |
| OM5 | 50 µm | Xanh chanh | 550 m | 400 m | như OM4, thêm SWDM |
| OS2 (đơn mode) | 9 µm | Vàng | 5–10 km (LX) | 10 km (LR) · 40 km (ER) | 10 km (LR4) |

- **Đơn mode (SMF / OS2)** cho khoảng cách xa & tương lai; **đa mode (OM3/OM4)** cho trong toà nhà / phòng máy.
- Đầu **APC (xanh lá) không được cắm với UPC (xanh dương)**.
- **Soi & lau đầu quang trước khi cắm** – bụi bẩn là nguyên nhân số 1 gây lỗi cáp quang.

### 2.2 Thuật ngữ

- **SMF / MMF** – sợi đơn mode (lõi 9 µm, laser 1310 / 1550 nm) / đa mode (lõi 50 hoặc 62,5 µm, 850 nm).
- **Đầu nối**: **LC** (ống sứ 1,25 mm – dùng trên module SFP), **SC** (2,5 mm, cắm đẩy – FTTH, thiết bị cũ), **ST** (vặn khoá – đời cũ),
  **MPO/MTP** (12 / 24 sợi trong một đầu – 40 / 100 / 400 Gbps song song).
- **Mài đầu**: **UPC** (mặt cong, thân đầu nối màu xanh dương với SMF) · **APC** (mặt nghiêng 8°, thân **xanh lá**, phản xạ ngược
  thấp hơn – FTTH, truyền hình cáp). MMF luôn là UPC (thân be / đen / xanh ngọc).
- **Module quang**: SFP (1G) · SFP+ (10G) · SFP28 (25G) · QSFP+ (40G) · QSFP28 (100G). Mã chuẩn cho biết loại sợi:
  **SX / SR** = đa mode 850 nm · **LX / LR** = đơn mode 1310 nm · **ER / ZR** = đơn mode 1550 nm, xa.
- **BiDi** – một sợi, hai bước sóng (VD 1310 / 1550 nm): **hai đầu phải là cặp module bù nhau**.
- **dB / dBm** – suy hao (tương đối) / công suất quang (tuyệt đối, so với 1 mW).
- **DDM / DOM** – module báo công suất phát / thu, nhiệt độ – xem bằng lệnh của switch.

### 2.3 Phân loại & thông số

| Thông số (TIA-568.3-D) | Giá trị tối đa |
|---|---|
| Suy hao sợi đa mode | 3,5 dB/km @ 850 nm · 1,5 dB/km @ 1300 nm |
| Suy hao sợi đơn mode | 1,0 dB/km (cáp trong nhà) · 0,5 dB/km (ngoài trời) @ 1310 / 1550 nm |
| Một cặp đầu nối | 0,75 dB |
| Một mối hàn | 0,3 dB |
| Phản xạ ngược (return loss) | UPC ≥ 50 dB · APC ≥ 60 dB |

**Ngân sách suy hao (loss budget)** = chiều dài (km) × suy hao sợi + số cặp đầu nối × 0,75 + số mối hàn × 0,3.

Ví dụ: 300 m OM3 ở 850 nm, 2 cặp đầu nối (hai patch panel): 0,3 × 3,5 + 2 × 0,75 = **2,55 dB** – sát giới hạn 2,6 dB của
10GBASE-SR trên OM3 300 m → đầu nối phải thật sạch, không thêm điểm nối.

### 2.4 Thi công / đấu nối

1. **Phát (TX) đầu này vào thu (RX) đầu kia.** Dây nhảy song công chuẩn đã đảo sẵn (A–B); không lên link thì thử đảo hai sợi.
2. Hai đầu phải **cùng loại sợi** (SMF với SMF, OM3 với OM3/OM4), **cùng loại module** (SR–SR, LR–LR) và **cùng kiểu mài** (UPC–UPC).
3. Bán kính uốn: theo hãng cáp (thường ≥ 10 lần đường kính khi lắp, ≥ 20 lần khi đang kéo); sợi chịu uốn (ITU-T G.657) đỡ hơn
   nhưng vẫn tránh gập.
4. Luôn đậy nắp chống bụi cho đầu nối và cổng module chưa dùng.
5. Tuyến đơn mode ngắn dùng module công suất lớn (ER / ZR) → **gắn bộ suy hao** để không làm "chói" (quá tải) đầu thu.

> ⚠ An toàn: **không nhìn vào đầu sợi quang hay cổng module** – ánh sáng laser hồng ngoại không thấy được bằng mắt nhưng
> vẫn gây hại. Mảnh sợi quang vụn rất sắc: gom vào hộp riêng, không để rơi vãi.

### 2.5 Kiểm tra & tiêu chí đạt

| Công cụ | Dùng để |
|---|---|
| **Kính soi đầu quang** | Kiểm tra mặt đầu nối theo IEC 61300-3-35 (vùng lõi phải sạch) – **soi trước khi cắm** |
| **Bút soi quang đỏ (VFL, 650 nm)** | Tìm chỗ gãy / gập trong vài km đầu, kiểm tra thông sợi & đúng cặp |
| **Nguồn sáng + máy đo công suất (OLTS)** | Đo suy hao toàn tuyến, so với ngân sách suy hao – kiểm tra cấp 1 (Tier 1) |
| **Máy đo phản xạ OTDR** | Vị trí từng mối hàn, đầu nối, chỗ gập, chỗ đứt – kiểm tra cấp 2 (Tier 2), đo hai chiều |

- Đo suy hao lấy chuẩn bằng **phương pháp 1 dây tham chiếu** (IEC 61280-4-1 / -2) ở đúng bước sóng sử dụng (850 / 1300 nm đa mode,
  1310 / 1550 nm đơn mode).
- Đạt: suy hao đo được **≤ ngân sách** tính ở mục 2.3; công suất thu (DDM) nằm giữa độ nhạy thu và mức quá tải trong datasheet module.

### 2.6 Lỗi thường gặp

| Hiện tượng | Nguyên nhân hay gặp | Cách xử lý |
|---|---|---|
| Không lên link | TX/RX nối ngược, sai loại module (SR với LR), lẫn SMF với MMF | Đảo cặp sợi; kiểm tra mã module hai đầu & loại sợi |
| Suy hao cao, link chập chờn | Đầu nối bẩn, gập cáp, lẫn sợi 50 µm với 62,5 µm | Soi & lau đầu nối; tìm chỗ gập bằng VFL / OTDR |
| Suy hao rất cao ngay từ đầu | Cắm APC với UPC | Thay dây nhảy đúng kiểu mài (xem màu thân đầu nối) |
| Link ngắn nhưng lỗi nhiều | Đầu thu bị quá tải (module xa trên tuyến ngắn) | Gắn bộ suy hao hoặc đổi module phù hợp |
| Module báo "không hỗ trợ" | Switch khoá module không chính hãng | Dùng module tương thích do hãng switch xác nhận |

### 2.7 Liên quan trong tNetKit

- [Nhật ký thiết bị](page:logs) – nhận syslog / SNMP trap từ switch: cổng quang *link up / down*, cảnh báo công suất quang (DDM).
- [Giám sát](page:monitor) – theo dõi liên tục thiết bị sau đường quang (switch toà nhà khác, chi nhánh).

### 2.8 Chuẩn tham chiếu

- ANSI/TIA-568.3-D (cáp & đầu nối quang) · TIA-598-C (màu vỏ / màu sợi) · ISO/IEC 11801-1.
- IEC 61300-3-35 (soi đầu nối) · IEC 61280-4-1 / -2 (đo suy hao đa mode / đơn mode).
- ITU-T G.652.D, G.657 (sợi đơn mode) · IEEE 802.3 (1000BASE-SX/LX, 10GBASE-SR/LR/ER, 40/100GBASE-SR4/LR4).

## 3. Dải IP đặc biệt

### 3.1 Thẻ bỏ túi

| Dải | Dùng cho | Ghi chú |
|---|---|---|
| 10.0.0.0/8 · 172.16.0.0/12 · 192.168.0.0/16 | **Mạng nội bộ** (RFC 1918) | 172.16/12 = 172.16.0.0 – **172.31**.255.255 |
| 100.64.0.0/10 | **CGNAT** – nhà mạng dùng chung (RFC 6598) | Router có IP WAN dải này → không mở cổng từ ngoài vào được |
| 169.254.0.0/16 | **APIPA** – tự gán khi không có DHCP (RFC 3927) | Máy có IP này = **không nhận được DHCP** |
| 127.0.0.0/8 | Loopback (chính máy này) | |
| 224.0.0.0/4 | Multicast | |
| 192.0.2.0/24 · 198.51.100.0/24 · 203.0.113.0/24 | Ví dụ trong tài liệu (TEST-NET, RFC 5737) | Không dùng cho mạng thật |

### 3.2 Thuật ngữ

- **CIDR /n** – số bit phần mạng (VD /24 = 255.255.255.0). Thuật ngữ đúng là "/24", "lớp C" là cách gọi cũ (trước 1993).
- **Địa chỉ mạng / broadcast** – địa chỉ đầu / cuối của dải, không gán cho máy (trừ /31, /32).
- **Wildcard** – phần bù của mask (dùng trong ACL, OSPF): 255.255.255.0 → 0.0.0.255.
- **NAT / CGNAT** – đổi địa chỉ nội bộ ra công cộng ở router / ở nhà mạng (NAT hai lần).
- **SLAAC** – IPv6 tự cấu hình địa chỉ, cần mạng con **/64**.

### 3.3 Bảng mạng con IPv4

| Prefix | Mask | Wildcard | Số địa chỉ | Máy dùng được |
|---|---|---|---|---|
| /16 | 255.255.0.0 | 0.0.255.255 | 65 536 | 65 534 |
| /20 | 255.255.240.0 | 0.0.15.255 | 4 096 | 4 094 |
| /21 | 255.255.248.0 | 0.0.7.255 | 2 048 | 2 046 |
| /22 | 255.255.252.0 | 0.0.3.255 | 1 024 | 1 022 |
| /23 | 255.255.254.0 | 0.0.1.255 | 512 | 510 |
| /24 | 255.255.255.0 | 0.0.0.255 | 256 | 254 |
| /25 | 255.255.255.128 | 0.0.0.127 | 128 | 126 |
| /26 | 255.255.255.192 | 0.0.0.63 | 64 | 62 |
| /27 | 255.255.255.224 | 0.0.0.31 | 32 | 30 |
| /28 | 255.255.255.240 | 0.0.0.15 | 16 | 14 |
| /29 | 255.255.255.248 | 0.0.0.7 | 8 | 6 |
| /30 | 255.255.255.252 | 0.0.0.3 | 4 | 2 |
| /31 | 255.255.255.254 | 0.0.0.1 | 2 | 2 – nối điểm-điểm (RFC 3021) |
| /32 | 255.255.255.255 | 0.0.0.0 | 1 | 1 – một máy (loopback, route máy) |

### 3.4 Dải IPv4 dành riêng (IANA, RFC 6890)

| Dải | Ý nghĩa |
|---|---|
| 0.0.0.0/8 | "Mạng này" – 0.0.0.0 = mọi địa chỉ / chưa có địa chỉ |
| 192.0.0.0/24 | Dành cho giao thức IETF |
| 198.18.0.0/15 | Đo kiểm hiệu năng thiết bị (RFC 2544) |
| 240.0.0.0/4 | Dự trữ, không dùng |
| 255.255.255.255 | Broadcast trong mạng con hiện tại |
| 224.0.0.1 · 224.0.0.2 | Mọi máy · mọi router trong mạng con |
| 224.0.0.5 · 224.0.0.6 | OSPF |
| 224.0.0.9 · 224.0.0.10 · 224.0.0.18 | RIPv2 · EIGRP · VRRP |
| 224.0.0.251 · 224.0.0.252 | mDNS (.local) · LLMNR |
| 239.0.0.0/8 | Multicast nội bộ tổ chức (IPTV, camera) |

### 3.5 Dải IPv6 cần biết

| Dải | Ý nghĩa |
|---|---|
| ::1/128 · ::/128 | Loopback · chưa có địa chỉ |
| fe80::/10 | **Link-local** – mọi card IPv6 đều có, chỉ dùng trong một mạng con |
| fc00::/7 (thực tế fd00::/8) | **ULA** – IPv6 nội bộ (RFC 4193), nên sinh 40 bit ngẫu nhiên |
| 2000::/3 | Địa chỉ công cộng (global unicast) |
| 2001:db8::/32 | Ví dụ trong tài liệu |
| ff02::1 · ff02::2 · ff02::fb | Mọi máy · mọi router · mDNS |
| 64:ff9b::/96 | NAT64 |
| ::ffff:0:0/96 | IPv4 viết dạng IPv6 |

- Mỗi mạng LAN dùng **/64**; nhà mạng thường cấp **/56** hoặc **/48** cho một khách hàng.

### 3.6 Thiết kế & thực hành

1. Chọn dải nội bộ **ít trùng**: tránh 192.168.0.0/24 và 192.168.1.0/24 (trùng router nhà, wifi quán) – khi nối VPN giữa
   hai nơi cùng dải sẽ không định tuyến được. Dùng 10.x.y.0/24 với x, y theo chi nhánh / tầng / VLAN.
2. Không dùng dải công cộng của người khác làm dải nội bộ, không dùng dải TEST-NET cho mạng thật.
3. Mỗi VLAN một mạng con; ghi kế hoạch địa chỉ (dải, gateway, DHCP, IP tĩnh dành riêng) vào tài liệu mạng.
4. Gateway thống nhất một quy ước (VD luôn là .1 hoặc .254).

### 3.7 Lỗi thường gặp

| Hiện tượng | Nguyên nhân | Cách xử lý |
|---|---|---|
| Máy có IP 169.254.x.x | Không nhận được DHCP (cáp, VLAN, DHCP hết địa chỉ / tắt) | Kiểm tra cáp & VLAN, phạm vi DHCP |
| Không mở cổng được dù đã NAT trên router | IP WAN của router thuộc 100.64.0.0/10 (CGNAT) hoặc có router nhà mạng phía trước (NAT kép) | Xin IP tĩnh / IP công cộng; đặt modem chế độ cầu nối (bridge) |
| VPN lên nhưng không vào được máy bên kia | Hai đầu cùng dải mạng | Đổi dải một bên hoặc dùng NAT cho VPN |
| Mặt nạ sai (/16 thay vì /24) | Đặt IP tĩnh tay | Kiểm tra bằng [Máy tính subnet](tool:subnet) |

### 3.8 Liên quan trong tNetKit

- [Máy tính subnet](tool:subnet) – tính mạng, broadcast, dải máy, wildcard.
- [Quét mạng](page:scan) – mặc định **chỉ quét dải nội bộ** (10/8, 172.16/12, 192.168/16, 100.64/10, 169.254/16, 127/8);
  dải khác phải bật trong Cài đặt › Phạm vi & nhật ký (xem [hướng dẫn mục 9](huong-dan-su-dung.md#9)).
- **Tổng quan mạng** sau khi quét tự nhận ra CGNAT, NAT kép; [Sơ đồ mạng › Cấu trúc mạng](page:map) phân biệt các tình huống này.

### 3.9 Chuẩn tham chiếu

- RFC 1918 (dải nội bộ) · RFC 6598 (CGNAT) · RFC 3927 (link-local IPv4) · RFC 5737 (TEST-NET) · RFC 3021 (/31) · RFC 6890 (dải dành riêng).
- RFC 4291 (kiến trúc địa chỉ IPv6) · RFC 4193 (ULA) · RFC 3849 (2001:db8::/32).
- IANA IPv4 / IPv6 Special-Purpose Address Registry.

## 4. Cổng dịch vụ

### 4.1 Thẻ bỏ túi

| Cổng | Giao thức | Dịch vụ | Mở ra Internet? |
|---|---|---|---|
| 22 | TCP | SSH / SFTP | Hạn chế IP, dùng khoá |
| 53 | UDP + TCP | DNS | Chỉ máy chủ DNS |
| 80 · 443 | TCP (+ UDP 443) | HTTP · HTTPS (UDP 443 = HTTP/3) | Có (web) |
| 123 | UDP | NTP | Không |
| 161 · 162 | UDP | SNMP · SNMP trap | **Không** |
| 445 | TCP | SMB (chia sẻ file Windows) | **Không bao giờ** |
| 3389 | TCP + UDP | RDP (máy tính từ xa) | **Không** – dùng VPN |
| 500 · 4500 | UDP | IPsec IKE · NAT-T | Có nếu là cổng VPN |
| 51820 | UDP | WireGuard | Có nếu là cổng VPN |

### 4.2 Thuật ngữ

- **Cổng (port)** – số 0–65535 phân biệt dịch vụ trên một máy; TCP và UDP là hai bộ cổng riêng.
- **Dải cổng (IANA, RFC 6335)**: 0–1023 *well-known* · 1024–49151 *registered* · 49152–65535 *dynamic / ephemeral*
  (cổng tạm phía máy khách – Windows 49152–65535, Linux mặc định 32768–60999).
- **TCP** – có kết nối, quét được bằng cách mở kết nối; **UDP** – không kết nối, không trả lời không có nghĩa là đóng.
- **Mở (open) · đóng (closed) · bị chặn (filtered)** – có dịch vụ trả lời · máy trả lời từ chối · tường lửa nuốt gói, không trả lời.

### 4.3 Bảng cổng thường gặp

| Cổng | Giao thức | Dịch vụ | Ghi chú |
|---|---|---|---|
| 20 · 21 | TCP | FTP | Không mã hoá – thay bằng SFTP / FTPS |
| 23 | TCP | Telnet | Không mã hoá – tắt, dùng SSH |
| 25 · 465 · 587 | TCP | SMTP · SMTPS · gửi thư (submission) | |
| 67 · 68 | UDP | DHCP máy chủ · máy khách | |
| 69 | UDP | TFTP | Nạp firmware / cấu hình, không mật khẩu |
| 88 | TCP + UDP | Kerberos | Active Directory |
| 110 · 995 | TCP | POP3 · POP3S | |
| 135 | TCP | Microsoft RPC | |
| 137 · 138 · 139 | UDP · UDP · TCP | NetBIOS tên · datagram · phiên | |
| 143 · 993 | TCP | IMAP · IMAPS | |
| 389 · 636 | TCP | LDAP · LDAPS | 3268 / 3269 Global Catalog |
| 514 · 6514 | UDP · TCP | Syslog · Syslog qua TLS | |
| 554 | TCP | RTSP | Luồng camera IP |
| 631 · 9100 | TCP | IPP · in trực tiếp (RAW) | Máy in |
| 853 | TCP | DNS qua TLS (DoT) | |
| 1194 | UDP | OpenVPN | |
| 1433 · 3306 · 5432 | TCP | SQL Server · MySQL · PostgreSQL | **Không** mở ra Internet |
| 1812 · 1813 | UDP | RADIUS xác thực · tính cước | Wi-Fi doanh nghiệp (802.1X) |
| 1900 · 5353 | UDP | SSDP (UPnP) · mDNS | Tự phát hiện thiết bị |
| 3478 | UDP | STUN / TURN | Gọi video |
| 5060 · 5061 | UDP / TCP | SIP · SIP TLS | Tổng đài IP |
| 5900 | TCP | VNC | **Không** mở ra Internet |
| 5985 · 5986 | TCP | WinRM HTTP · HTTPS | Quản trị Windows từ xa |
| 6379 · 27017 | TCP | Redis · MongoDB | **Không** mở ra Internet |
| 8291 · 8728 | TCP | MikroTik Winbox · API | Chỉ từ mạng quản trị |
| 49 | TCP | TACACS+ | Xác thực quản trị thiết bị mạng |

### 4.4 Thực hành tốt

1. **Mặc định chặn**, chỉ mở cổng cần thiết; mỗi cổng mở ghi lý do, người phụ trách, ngày xem lại.
2. Dịch vụ quản trị (SSH, RDP, Winbox, web quản trị, SNMP) chỉ cho phép từ **mạng quản trị / VPN**, không mở ra Internet.
3. Tắt giao thức cũ không mã hoá: Telnet, FTP, SNMP v1/v2c (dùng SNMPv3), HTTP quản trị (dùng HTTPS).
4. Kiểm tra lại từ **bên ngoài** sau mỗi lần đổi NAT / tường lửa (cổng mở thật sự là gì, không phải cấu hình là gì).

### 4.5 Kiểm tra & lỗi thường gặp

| Hiện tượng | Nguyên nhân | Cách xử lý |
|---|---|---|
| Cổng báo "bị chặn" (filtered) | Tường lửa trên máy / trên đường đi | Kiểm tra tường lửa Windows, ACL, NAT |
| Dịch vụ chạy nhưng cổng "đóng" | Dịch vụ chỉ nghe trên 127.0.0.1 hoặc cổng khác | Xem cấu hình nghe (listen) của dịch vụ |
| Quét TCP không thấy DNS / SNMP / NTP | Các dịch vụ này chạy **UDP** | Dùng công cụ riêng: [Tra DNS](tool:dns), [Nhận diện thiết bị](tool:discover) (SNMP) |
| Cổng mở ra Internet ngoài ý muốn | UPnP trên router tự mở | Tắt UPnP hoặc xem danh sách trong Tổng quan mạng |

### 4.6 Liên quan trong tNetKit

- [Quét cổng](tool:ports) – quét TCP một máy, đọc banner; bảng 64 dịch vụ có mức rủi ro (thường · quản trị từ xa · giao thức cũ không mã hoá).
- [An toàn](page:security) – kiểm tra an toàn chỉ đọc: cổng rủi ro đang mở, SMB, Telnet, FTP…
- **Tổng quan mạng** – cổng router đang mở ra Internet qua UPnP.
- tNetKit chỉ quét **TCP connect** (không cần quyền quản trị, không quét ẩn); dịch vụ UDP được nhận diện bằng thăm dò riêng
  (DNS, SNMP, mDNS, SSDP, NetBIOS).

### 4.7 Chuẩn tham chiếu

- IANA Service Name and Transport Protocol Port Number Registry · RFC 6335 (quản lý cổng).
- CIS Controls v8 (mục 4 – cấu hình an toàn, mục 12 – hạ tầng mạng) – nguyên tắc chỉ mở dịch vụ cần thiết.
