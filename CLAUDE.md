# tNetKit – quy ước khi phát triển

> Gọi tắt khi trao đổi với AI: **tnk**. Giao diện, tài liệu, commit luôn ghi tên thật **tNetKit**.
> Thương hiệu & quy tắc chung hệ sinh thái tinsoftware: skill **TS-SKILL** (`.claude/skills/ts-skill/SKILL.md`, bản gốc ở repo
> `tinsoftware/tVietCalendar` – sửa bên đó trước rồi chép sang), tóm tắt `docs/BRAND.md`, `docs/DESIGN.md`.
> **Giao diện app PC theo tGKIT** – `docs/tGKIT.md` (bản gốc ở tFolderAudit, sửa ở đó rồi chép y nguyên sang): hộp thoại theo mẫu
> thanh đầu · nội dung cuộn · chân cố định, không ký hiệu ô vuông, thử ở 1400×1000 & 1280×620.

## Ghi nhớ – vai trò của Claude

- Ý tưởng là của người dùng; Claude **tư vấn** để làm đúng chuẩn, đúng thuật ngữ, đề xuất cách tốt hơn khi thấy chưa ổn.
  Tham chiếu tool cùng loại (Advanced IP Scanner, Angry IP Scanner, Fing, Nmap/Zenmap, Lansweeper) về bố cục & quy trình –
  **không chép** giao diện / tên / dữ liệu của họ.
- Mục tiêu **ra thị trường quốc tế**: mọi chữ hiển thị dịch được (Tiếng Việt + English trước), thuật ngữ theo `docs/thuat-ngu.md`.
- Thương hiệu: chữ **t** đỏ `#F87171` (nền sáng) / vàng `#FDE047` (nền tối) + phần còn lại xanh `#3d9bff`; phông Chakra Petch
  (tiêu đề, nút, số) + Exo 2 (nội dung); biểu tượng Lucide; nút chính viết HOA; dữ liệu cá nhân (tên / nhóm / ghi chú người dùng
  đặt cho thiết bị) xanh lá `#3E8C66`; nhà phát triển "tinsoftware" (https://tinsoftware.net · tinsoftware89@gmail.com).
- Trang giới thiệu: `https://tinsoftware.net/app/tnetkit` (`AppUrl`); tên miền riêng dự kiến `tnetkit.tinsoftware.net` (bản web / máy chủ – GĐ sau).
- **Pháp lý – phạm vi quét:** chỉ quét mạng người dùng quản lý hoặc được cho phép bằng văn bản (`ScopeNote` trong `tnk_brand.pas`).
  Mặc định **chỉ dải nội bộ** (`IsPrivateIp`); địa chỉ công cộng phải bật `AllowPublic` hoặc nằm trong `ExtraScope` (`CheckScope`),
  dòng lệnh trả mã 3 khi bị chặn. Mọi lần quét / quét cổng / Wake-on-LAN / SNMP / nhận diện / kiểm tra an toàn / đổi phạm vi / bật-tắt bộ nhận nhật ký ghi `audit.log` (`AuditLog`).
  Kiểm tra an toàn chỉ đọc: thăm dò vô hại, không đăng nhập, không đoán community SNMP. **Không** thêm:
  dò mật khẩu, khai thác lỗ hổng, quét né tường lửa (SYN ẩn, phân mảnh, giả nguồn), tấn công từ chối dịch vụ, thu thập ngoài phạm vi.
- **Giấy phép bên thứ ba:** không nhúng Nmap (NPSL), không phân phối Npcap bản miễn phí, không lấy mã GPL / AGPL (Wireshark, OpenVAS)
  vào app đóng. Dữ liệu OUI: gói npm `oui-data` (BSD-2) → `assets/tnk_data.res` – ghi công ở hộp Giới thiệu.
- Không đưa dữ liệu thật của người dùng (dải IP, tên máy, MAC công ty) vào repo / ảnh chụp – dùng dữ liệu mẫu `TNK_DEMO=1`
  (dải tài liệu 192.168.1.0/24, MAC giả) hoặc 127.0.0.x.

## Sản phẩm

- **GĐ1 – Bản máy tính** (đang làm – `docs/gd1-desktop.md`): Windows 10+ (phát hành), Linux / macOS (mã nguồn chạy được), Lazarus / Free Pascal,
  portable, **không cần Npcap, không cần quyền quản trị**. Quét dải → kho thiết bị → so sánh thay đổi → báo cáo HTML tiếng Việt;
  công cụ ping / quét cổng / subnet / Wake-on-LAN; bản dòng lệnh cho lịch quét định kỳ.
- 0.2–0.6 (đã làm, chưa phát hành – `docs/gd1-desktop.md` mục *Lộ trình*): cảnh báo Telegram / email / webhook + lịch quét + khay,
  công cụ chẩn đoán (traceroute / MTR, DNS, TLS, HTTP, RDAP, mDNS / SSDP / SNMP), giám sát uptime, sơ đồ mạng, kiểm tra an toàn chỉ đọc,
  MCP cho trợ lý AI, `--agent` / `--serve`. Sau 1.0: nhiều chi nhánh, bản web; **không** bắt gói / chặn chủ động khi chưa bàn lại (Npcap, quyền quản trị).

## Kiến trúc (src/)

| Unit | Vai trò | LCL? |
|---|---|---|
| `tnk_brand` | tên, phiên bản, màu, logo SVG, `PrivacyNote`, `ScopeNote` | không |
| `tnk_sys` | `DataDir` (`TNK_DATA`), `TLineProcess`, `FindTool`, khóa 1 phiên, `RelaunchSelf`, `IsElevated` (Windows token / Unix euid 0), `RelaunchAsAdmin` (UAC `runas` + `--relaunch` – **chỉ khi người dùng bấm** nút Chạy quyền quản trị) | không |
| `tnk_net` | IPv4: `ParseTargets` (CIDR / khoảng / tên máy / `@local` · `@local24` qua `ExpandLocalTargets`, tối đa `MAX_SCAN_HOSTS`), `LocalSubnets` (mạng của máy này, bỏ card ảo / VPN không gateway – `IfaceIsVirtual`), `IfaceIsTunnel` (card VPN kể cả có gateway – gateway của nó là cổng VPN, không phải router ra Internet), `TargetNets` / `NetIndexOf` (nhóm kết quả theo mạng khi quét nhiều dải – cột Mạng, dòng tiêu đề nhóm `Data = nil`), `ToSlash24` (nút /24 – thuật ngữ đúng là "/24", không ghi "lớp C" trừ khi giải thích), `CalcSubnet`, `IsPrivateIp`, `ListIfaces` (Windows `GetAdaptersInfo`; Unix `getifaddrs` + `/proc/net/route`), `ResolveHost`, MAC | không |
| `tnk_sock` | thăm dò mạng: `ListSmbShares` (Windows `NetShareEnum`, Unix `smbclient -L -N`; chỉ đọc danh sách, khi 445 mở – `TScanOptions.Shares` theo tuỳ chọn NetBIOS), `IcmpPing` (Windows `IcmpSendEcho`; Unix ICMP DGRAM – cần `ping_group_range`, không có thì -1), `TcpSweep` (connect không chặn, lô 32), `TcpBanner`, `NetBiosQuery` (UDP 137), `ArpLookup` (Windows `SendARP`) / `ReadArpTable` (`/proc/net/arp`, `arp -an`), `ReverseDns`, `SendWol`, `UdpProbe` (UDP qua socket đã connect: 1 trả lời · 0 im lặng · -1 cổng đóng – ICMP port unreachable); máy nghe: `UdpBind`, `TcpListen`, `TcpAccept`, `SockRecvAvail` | không |
| `tnk_oui` | `VendorOf(mac)` – tra nhị phân trên tài nguyên `OUI_DB` (zlib), "MAC ngẫu nhiên" khi bit quản lý cục bộ; `ExtractMacs` (tách MAC / tiền tố từ chữ bất kỳ, bảng `arp -a`), `MacInfoText` (dạng viết, OUI, LAA / multicast, dải đặc biệt VRRP / HSRP / máy ảo) | không |
| `tnk_ports` | bảng 64 dịch vụ TCP (`SVCS`: tên, mô tả, mức rủi ro 0/1/2), bộ `quick` / `common` / `all`, `ParsePorts`, `BannerProbe` | không |
| `tnk_scan` | `TScanner` (luồng điều phối + nhóm `TScanWorker`): ICMP → TCP cổng thăm dò → ARP → NetBIOS / DNS / nhà sản xuất / cổng → `GuessKind`; `Version`, `Snapshot` (bản sao); `CurrentDnsServers` → `TDevice.IsDns` (JSON `dns`) → `TNetMap.MergeScan(Devs, Dns, Routes)` vẽ máy chủ DNS (sơ đồ từ lần quét cũ truyền nil); **dò đường L3** sau khi quét (`Opt.Routes` ← `Settings.TraceRoutes`, CLI `--no-trace`): `TracePath` (traceroute `TraceHop`, không quyền quản trị) tới 1.1.1.1 (dừng ở hop công cộng đầu tiên) + 1 máy trong mỗi mạng ở xa → `TScanRoute` (Dest, Gw, Attached, Vpn = qua card `IfaceIsTunnel` – Windows theo loại card PPP 23 / tunnel 131 (`TNetIface.Tunnel`) + tên; nhiều card cùng dải thì chọn card có gateway = hop đầu ra Internet, Hops) → JSON `routes` trong lịch sử (`SaveScan(…, Routes)`, `LoadScanRoutes`); `DemoRoutes` | không |
| `tnk_model` | `TSettings`, `TKnown` (kho thiết bị, khóa = MAC hoặc `ip:x`; `Fav` = Yêu thích, `TStore.SetFav` – trang Yêu thích chỉ là lối tắt, cảnh báo vẫn ở Giám sát), `TStore` (settings.json, inventory.json; `OfflineKnown` – thiết bị trong kho có IP gần nhất thuộc dải quét mà lần này không trả lời, khớp theo khoá MAC / `ip:`), lịch sử `history/scan-*.json`, `DiffScans`, `CheckScope`, `AuditLog`, xuất CSV / JSON / HTML | không |
| `tnk_cli` | bản dòng lệnh (`--scan`, `--ports`, `--ping`, `--subnet`, `--wol`, `--vendor`, `--history`, `--diff`, `--inventory`, `--alert`, `--monitor`, `--agent`, `--serve`, `--mcp`…) | không |
| `tnk_clitools` | lệnh công cụ chẩn đoán (`--dns`, `--trace`, `--mtr`, `--tls`, `--http`, `--whois`, `--public-ip`, `--discover`, `--snmp`, `--audit`) + đăng ký 9 công cụ MCP | không |
| `tnk_types` | `TEmitProc` dùng chung | không |
| `tnk_jobs` | `RunScanJob` (quét + lưu + cảnh báo, dùng chung CLI / lịch quét / MCP), `LoadLastScan`, `TJobThread` | không |
| `tnk_watch` | cảnh báo: `BuildScanAlerts` (thiết bị lạ, MAC router đổi / giả mạo ARP, đổi cổng, biến mất), gửi Telegram / SMTP / webhook qua curl (`-K` tệp cấu hình – không lộ mật khẩu trên dòng lệnh), `alerts.log` | không |
| `tnk_monitor` | giám sát ping / TCP / HTTP (`monitors.json`, luồng nền, sự kiện đổi trạng thái sau N lần lỗi) | không |
| `tnk_topo` | sơ đồ mạng tự động SVG / HTML (khi chưa vẽ sơ đồ) | không |
| `tnk_netmap` | `TNetMap` – sơ đồ mạng vẽ tay: thiết bị + dây, `MergeScan` (dựng / cập nhật từ lần quét; có `Routes` thì vẽ theo **tầng mạng chuẩn**: Internet → router biên (router nội bộ cuối trước IP công cộng – KHÔNG mặc định là gateway của máy) → router / cổng VPN trên đường (dây `vpn` khi qua card VPN hoặc độ trễ nhảy ≥ `VPN_JUMP_MS`) → nút `subnet` (CIDR ở `Ip`, khoá `net:`) → thiết bị; router chỉ thấy qua dò đường có khoá `rt:`; router chính của mạng gắn trực tiếp = hop cuối còn trong mạng đó trên đường ra Internet (`RouterOfNet`), gateway card khác (VPN cùng dải) chỉ là thành viên mạng con; nhiều hop liền nhau trong cùng mạng LAN không xếp thành chuỗi router (`SameAttached`); thiết lập `NetPlan` (router biên / modem / cổng VPN / router của mạng / đi qua) ghi đè tự nhận; `Rebuild` = nút *Vẽ lại theo cấu trúc mạng* – xoá dây giữa nút tự tạo rồi nối & xếp lại; loại nút `subnet` có cả ở bản web), `AutoLayout`, JSON `kind:netmap` (dùng chung bản web), SVG / HTML | không |
| `tnk_netplan` | **cấu trúc mạng theo chuẩn chung**: `AnalyzeTopology` nhận dạng tình huống (`TSituation`: một router · nhiều tầng router / NAT kép · CGNAT · VPN toàn phần / tách luồng · cổng VPN / router phụ trong LAN · gateway card ≠ router chính · nhiều card · nhiều mạng con · VPN site-to-site (độ trễ nhảy `TOPO_VPN_JUMP_MS`) · hop ẩn · chưa dò đường · đang dùng thiết lập) từ `TScanRoute` (kể cả mục `Info` = card không thuộc dải quét) kèm bằng chứng + `SituationAdvice`; thiết lập người dùng `TNetPlan` (`networks.json`: mạng – CIDR / tên / loại `NET_KINDS` / router / đi qua; vai trò thiết bị theo IP `DEV_ROLES`) – **ưu tiên hơn tự nhận**; `EffectiveRoutes` (bỏ Info / mạng bỏ qua, thêm mạng tự khai báo) cho `MergeScan`; `TopoReportText` / `Json` (CLI `--net-structure`, MCP `net_structure`). Tình huống mới: thêm `TSituation` + tiêu đề / lời khuyên + `SIT_KEYS` + hướng dẫn mục 17 | không |
| `tnk_netplanview` | hộp **Cấu trúc mạng** (nút trên thanh Sơ đồ mạng, `TNK_DLG=netplan`): tình huống + bằng chứng + cách xử lý, bảng mạng & vai trò thiết bị sửa được → LƯU & VẼ LẠI; vai trò cũng đặt ở hộp sửa thiết bị trên sơ đồ (`EditMapNode`) | có |
| `tnk_maplib` | nhiều sơ đồ: thư mục `maps/` (`MapFile`, `current.txt`, `netmap.json` cũ → `maps/main.json`), `ListMaps`, `NewMapFile`; 10 mẫu `MAP_TEMPLATES` (mức 1–3, không IP) + `BuildTemplate`, `TemplatesJson` (`--map-templates` → `scripts/gen-web-templates.sh` sinh `web/public/map-templates.<vi/en>.json` – đổi mẫu thì chạy lại) | không |
| `tnk_dns`, `tnk_trace`, `tnk_discover`, `tnk_tls`, `tnk_webtools` | DNS (UDP tự dựng gói), traceroute / MTR, mDNS / SSDP / SNMP v2c, bắt tay TLS đọc chứng chỉ, HTTP / RDAP / IP công cộng (curl) | không |
| `tnk_report` | báo cáo dạng tài liệu (`BuildReport` → khối KPI / bảng / đoạn / sơ đồ; `ReportHtml` A4 in được; `ExportReportHtml` dùng chung CLI / Lịch sử) – xem trước và tệp xuất cùng một nguồn | không |
| `tnk_secaudit` | kiểm tra an toàn **chỉ đọc** (`AuditDevices`, điểm / hạng, `FindingsHtml`) | không |
| `tnk_host` | thông tin máy này: card mạng (tốc độ, song công, Wi-Fi, driver), DNS, route, hồ sơ mạng, tường lửa, proxy, VPN, chia sẻ SMB, kết nối theo tiến trình (`CollectHost`, `ListConnections`, `ReadIfCounters`; Windows qua PowerShell / API, Linux `/proc` + `ip` / `nmcli`), `DemoHost` | không |
| `tnk_admin` | thao tác **thay đổi** cấu hình (`TAdminAction`: Id, Preview, Script, NeedAdmin, ConfirmSecs) – xin quyền **từng lần** (Windows UAC, Linux pkexec; app đã chạy quyền quản trị thì `open` – không hỏi UAC; `CoInitializeEx` trước `ShellExecuteEx` ở luồng nền), *commit confirmed* (`TAdminJob`: áp dụng → chờ GIỮ THAY ĐỔI → tự hoàn tác), `ParseIpInput`, `CheckIpConfig`, `IpInUse`, `DNS_PRESETS`, hồ sơ IP `netprofiles.json`, `ActLogPorts` / `ActInvPort` (mở cổng tường lửa cho bộ nhận nhật ký / máy nhận kiểm kê – chỉ Domain / Riêng tư) | không |
| `tnk_doctor` | chẩn đoán mạng 7 bước theo lớp (card → IP/DHCP → gateway → DNS → Internet → captive portal → IP công cộng), mỗi bước có lời khuyên + `TDocFix` an toàn, báo cáo HTML | không |
| `tnk_netinfo` | **Tổng quan mạng** sau khi quét: `QueryIgd` (UPnP IGD – model router, IP WAN, cổng mở qua UPnP), `BuildNetSummary` / `CollectNetSummary` (subnet, card, router, DHCP, DNS, NAT / CGNAT, tường lửa, VPN, IPv6, dịch vụ rủi ro → phát hiện có mức), `ToText` / `ToJson`, `PadU` | không |
| `tnk_hostcli` | lệnh `--host-info`, `--doctor`, `--connections`, `--net-summary`, `--net-structure` + 5 công cụ MCP chỉ đọc (`host_info`, `diagnose_network`, `connections`, `net_summary`, `net_structure`) | không |
| `tnk_snmpsec` | SNMPv3 USM: khoá từ mật khẩu (RFC 3414), HMAC-SHA-96 / HMAC-SHA-256 (RFC 7860), AES-128-CFB (RFC 3826) – đã thử bằng vectơ chuẩn | không |
| `tnk_logrecv` | **bộ nhận nhật ký thiết bị**: `TLogServer` (luồng: syslog UDP / TCP RFC 5424 / 3164 / 6587, SNMP trap v1 / v2c / v3 + inform), `TAllowList`, `TLogRules` (quy tắc OID + regex, `RuleAdvice`), giới hạn 300 gói/giây/nguồn, chống lặp + gộp cảnh báo (`akDeviceLog`), lưu `logs/devlog-YYYY-MM-DD.jsonl`, `ReadLogs`, `SendTestSyslog` / `SendTestTrap`, `DemoLogEvents` | không |
| `tnk_logcli` | `--logserver`, `--logs`, `--send-syslog`, `--send-trap` + công cụ MCP chỉ đọc `device_logs` | không |
| `tnk_inv` | **agent kiểm kê máy trạm**: `CollectInventory` (Windows PowerShell CIM / registry `PS_INV`; Linux `/proc`, `/sys`, dpkg / rpm), `MachineId`, cấu hình `LoadAgentCfg` (cờ CLI › GPO `HKLM\SOFTWARE\Policies\tinsoftware\tNetKit\Agent` › registry MSI › `agent.json`), gói `SealReport` / `OpenReport` (zlib + AES-128-CFB + HMAC-SHA256, khoá từ mã đăng ký, chống phát lại theo `ts`), `PushOnce`, `ComputeIssues`, `DiffReports`, `InventoryText`, `DemoReports` | không |
| `tnk_invsrv` | **máy nhận** `TInvServer` (HTTP tự dựng, TCP 8770: `/api/inv/ping`, `/api/inv/report`; 403 / 429 / 413 / 401 / 409), lưu `endpoints/<id>.json` + `changes.jsonl`, cảnh báo `akEndpoint`, mất liên lạc, chuyển tiếp lên trung tâm (`endpoints/outbox/`), `LoadEndpoints`, `EndpointsJson` / `EndpointsCsv` | không |
| `tnk_invcli` | `--inv-collect`, `--inv-push`, `--inv-agent`, `--inv-service`, `--collector`, `--inv-token`, `--endpoints`, `--endpoint`, `--endpoint-changes`, `--inv-kit`, `--shares` (chia sẻ → CSV / tFolderAudit) + công cụ MCP chỉ đọc `endpoints` | không |
| `tnk_invkit` | bộ triển khai agent: `install-agent.ps1`, WiX `.wxs` (wixl / WiX 3), ADMX / ADML (GPO), systemd, README (`WriteAgentKit`) | không |
| `tnk_winsvc` | chạy như dịch vụ Windows (`RunService`, `SvcStopRequested`) – ServiceMain / Handler chỉ gọi WinAPI | không |
| `tnk_mcp` | máy chủ MCP stdio (JSON-RPC) – 13 công cụ lõi + công cụ đăng ký thêm; công cụ quét chỉ khi `McpScan`, theo `CheckScope` | không |
| `tnk_mcpclients` | **Thêm vào mọi trợ lý AI có trên máy** (skill tkit-link mục 7a – chép từ `tfa_mcpclients` của tFolderAudit, `MCP_SERVER_NAME = 'tnetkit'`, sao lưu `.bak-tnk-`): `MCP_CLIENTS` (Claude Desktop cả bản Store, Claude Code, Cursor, Windsurf, Antigravity, Gemini CLI, VS Code, Cline, Codex, LM Studio), `McpClientState`, `McpClientInstall` / `McpClientUninstall`, `McpRepairJson` (gộp 2 khối `{ }`, dời `mcpServers` khỏi `preferences`); CLI `--mcp-clients` / `--mcp-install` / `--mcp-uninstall`; giao diện Cài đặt › Trợ lý AI & máy chủ (`McpCliClick`, `McpCliRefresh`); exe cho trợ lý chạy: `McpCliExe` (`tnk_mcp`). Thêm trợ lý mới: sửa bản gốc bên tFolderAudit rồi chép | không |
| `tnk_serve` | bảng điều khiển web chỉ xem (`fphttpserver`, GET, mã truy cập khi không phải 127.0.0.1) | không |
| `tnk_mapview` | thẻ Sơ đồ mạng: `TMapCanvas` (kéo, nối dây, phóng to, hoàn tác) + `TMapPanel` (danh sách sơ đồ bên trái, thanh công cụ, xuất PNG / SVG / HTML / JSON, tự lưu) + hộp Sơ đồ mới `TNewMapForm` (trống · từ lần quét · mẫu) | có |
| `tnk_hostview` | thẻ **Máy này** (`THostPanel`, 5 trang: Tổng quan & chẩn đoán · Card mạng (trang con `NicNav`: Thông tin · Cấu hình IP · Driver) · Wi-Fi (`WifiNav`: Xung quanh · Đã lưu) · Kết nối (Sankey, dải = số kết nối) · Chia sẻ; `ShowPage(0..7)` giữ chỉ số cũ, `OnPage(P)` kiểm tra trang con đang hiện), hộp Đặt IP / DNS (`ShowIpDialog`), xác nhận thao tác (hiện lệnh), đếm ngược GIỮ THAY ĐỔI | có |
| `tnk_netview` | khung **Tổng quan mạng** bên phải thẻ Quét mạng (`TNetSumPanel`, tự hiện sau khi quét xong) | có |
| `tnk_devinfo` | khung **Chi tiết thiết bị** (`TDevInfoPanel`, dùng chung chỗ bên phải với Tổng quan mạng – hiện cái này ẩn cái kia) + `DevServiceRows` (dịch vụ / thư mục chia sẻ – nguồn chung cho dòng con mở rộng trong bảng kết quả và khung chi tiết; `Act`: `url:` · `rdp` · `ssh` · `smb:<tên>`) | có |
| `tnk_logview` | trang **Nhật ký thiết bị** trong thẻ Giám sát (`TDevLogPanel`: BẬT NHẬN, lọc, chi tiết + cách xử lý, mở cổng tường lửa, gửi thử) + hộp cài đặt `EditLogConfig` | có |
| `tnk_invview` | trang **Máy trạm (agent)** trong thẻ Kho thiết bị (`TEndpointPanel`: BẬT NHẬN, lọc chữ / chi nhánh / tình trạng, chi tiết + thay đổi, mở cổng tường lửa `ActInvPort`), hộp Cài đặt máy nhận, hộp Bộ cài agent | có |
| `tnk_panels` | thẻ Giám sát, An toàn, 6 trang công cụ mới, `TBgTask` (luồng nền công cụ / gửi cảnh báo) | có |
| `tnk_update`, `tnk_license`, `tnk_ed25519`, `tnk_sha256` | tự cập nhật 3 nguồn; mã kích hoạt tKit (`TNK-…` online / `TNK1-…` offline, chép tFolderAudit), dùng thử 30 ngày, `TNK_PRO_TEST=locked` giả lập hết dùng thử | không |
| `tnk_pro` | **tính năng Pro**: `TProFeat` (gửi cảnh báo · quét định kỳ · giám sát > `FREE_MONITORS` · máy nhận > `FREE_ENDPOINTS` · nhiều chi nhánh · web cho máy khác · báo cáo sạch · đo đường truyền dài hạn · đọc mọi switch · IPAM nhiều mạng · hồ sơ bàn giao · hạn dùng > `FREE_EXPIRY` · lưu lượng nhiều thiết bị gửi · sao lưu cấu hình > `FREE_CFGDEVS`), `ProAllowed`, `ProLockedMsg`, `ProSuffix`, `ProFeatList` | không |
| `tnk_proform` | hộp **Kích hoạt Pro** (`ShowProActivate`), `ProLockedDlg(F)` (thông báo + nút Kích hoạt Pro…), `ProStateColor` | có |
| `tnk_tfa` | **tích hợp tFolderAudit**: `FindTfa` (`KitFind('tfa')` trước, rồi cạnh exe · `..\tFolderAudit` · menu Explorer HKCU · Program Files · PATH · `TNK_TFA` · `TfaPath`), `SharesOf` / `AddShares` (chia sẻ SMB trong báo cáo agent, bỏ `$`), `SharesCsv`, `LowDisks`, `DiskUnc` (`\\máy\C$`), `OpenInTfa` / `OpenSharesInTfa` (theo khả năng tFolderAudit khai báo – `TfaCaps`: không khai báo thì mở app trơn; có `page` → `"<đích>" --page perm\|files`; có `source-file` → `--source-file <csv> --name tNetKit`; không chờ) – chỉ gọi bằng tham số, không đọc dữ liệu tFolderAudit; đổi tham số bên tFolderAudit thì sửa ở đây | không |
| `tnk_tfaui` | `TfaExeOrAsk` (`FindTfa` → không thấy thì `KitInstallDialog`: Tải & cài tự động · Chọn đường dẫn… · Mở trang tải), `TfaOpen`, `TfaOpenShares`, `TfaExportShares` – dùng ở Máy trạm (☰ / chuột phải) và Máy này › Chia sẻ | có |
| `tkit_link` | **tKit Link** – chép **y nguyên** từ tFolderAudit (bản gốc `src/tkit_link.pas` + skill `.claude/skills/tkit-link/SKILL.md`; sửa bên đó rồi chép sang mọi app): sổ app tinsoftware (`KIT_APPS`), tự đăng ký (`KitRegisterSelf` – HKCU `Software\tinsoftware\Apps\<App>` / `~/.config/tinsoftware/apps.ini`, `TKIT_APPS_INI` khi thử), `KitFind` (tự chọn → registry → cạnh nhau → chỗ cài), `KitHasCap`, `KitLaunch`, `KitInstall` (GitHub Release + SHA-256, không cần quyền quản trị), `KitCapabilitiesJson` | không |
| `tnk_kitlink` | phần riêng tNetKit: `TNK_CAPS` (khả năng nhận – thêm khả năng mới thì sửa cả SKILL mục 5 bên tFolderAudit), `KitLinkInit` (móc HTTP / SHA-256 / dịch, tự đăng ký, chuyển `TfaPath` cũ sang đường dẫn tự chọn), `KitFindAppText` (`--find-app`), `KitInstallDialog`, `KitChooseExe`, `KitOpenApp`. Nhận lệnh: `tNetKit --page <trang> [--for <app>]` (`OpenPageArg` trong `tnk_main`), Cài đặt › Ứng dụng liên kết (skill tkit-link mục 6a – chữ & biểu tượng lấy từ `tkit_link`: `KitLinkTitle`, `KitLinkIntro`, `KitAppDesc`, `KitStatusText`, `KitActionCaption`; nút `KitActClick`, giống hệt tFolderAudit / tVideoAuto) | GUI có |
| `tnk_i18n`, `tnk_guide` | `_()` + bản dịch nhúng; Hướng dẫn nhúng `assets/tnk_guide.res` | không |
| `tnk_ui`, `tnk_field`, `tnk_combo`, `tnk_menu`, `tnk_subnav`, `tnk_assets` | bộ giao diện tGKIT (chép tVideoAuto) | có |
| `tnk_promo` | ô giới thiệu app tinsoftware ở thanh trạng thái (`SISTER_APPS`) | có |
| `tnk_guideform` | cửa sổ Hướng dẫn tự vẽ (`ShowGuide(gkUser / gkCli, mục)`), F1 mở mục của thẻ đang xem; `TGuideView` (vùng nội dung tự vẽ, ở interface) dùng chung với Tra cứu | có |
| `tnk_refview` | **Công cụ › Tra cứu** (`TRefPanel`, trang cuối của Công cụ): sổ tay hiện trường từ `docs/tra-cuu.md` (vi) + `docs/reference.md` (en) → `build-guide.sh` → `GDOC_REFVI` / `GDOC_REFEN`; ô tìm · mục lục · ngôn ngữ nội dung · bản in HTML; link `tool:<ping\|ports\|subnet\|wol\|mac\|trace\|dns\|tls\|http\|whois\|discover>` / `page:<tên như --page, thêm host-nics>` (`RefApp` → `GoPage` trong `tnk_main`). Hình minh hoạ: vẽ bằng mã trong `scripts/gen_figs.py` → `docs/img/<tên>.<vi\|en>.svg`, dùng `![chú thích](img/<tên>.svg)` một mình một dòng (HTML nhúng SVG, app vẽ PNG `GIMG_…` do `build-guide.sh` dựng – cần cairosvg); không dùng ảnh chụp / hình của hãng. Chủ đề mới: thêm `## n.` ở **cả hai** tệp, cùng khung 9 mục (thẻ bỏ túi · thuật ngữ · thông số · thi công · kiểm tra · lỗi · liên quan · chuẩn), chỉ số liệu từ chuẩn công khai / RFC / IANA, không chép văn bản chuẩn | có |
| `tnk_reportview` | `TReportPreview` – xem trước trang A4 (bố cục theo mm, phóng to, chế độ chữ cho CSV / JSON / tóm tắt AI) | có |
| `tnk_linequal` | **chất lượng đường truyền** 3 chặng (`TLineQual`: mạng nội bộ · hop đầu nhà mạng – tìm qua traceroute · Internet; ICMP, chặn thì bắt tay TCP), jitter RFC 3550, P95, sự cố + khoanh vùng (`TLqFault`, `FaultAdvice`), `Verdict`, JSON `linequal/lq-*.json`, `ReportDoc`; `LQ_FREE_SEC` (trên đó / liên tục = `pfLineLong`), `DemoLineQual` | không |
| `tnk_lqview` | trang **Giám sát › Đường truyền** (`TLqPanel`: đích, thời gian đo, dòng thời gian, sự cố, khoanh vùng, xuất báo cáo) | có |
| `tnk_snmpwalk`, `tnk_swports` | **switch & cổng**: SNMP v2c GETNEXT / GETBULK chỉ đọc; `TSwitch` (cổng IF-MIB, FDB BRIDGE-MIB / Q-BRIDGE-MIB, LLDP; không có FDB → `IsRouter`, đọc bảng ARP IP-MIB theo ifIndex), `Role` access / uplink, thăm dò trước bằng `SnmpProbeSystem` (`tnk_discover`, chờ ≥ 3 giây, gửi lại) + `SnmpProbeAdvice` (cổng 161 đóng ≠ im lặng – sai community / Access Control), `ApplyPortsToMap(Map, Book, MaxSwitches)` (treo thiết bị dưới cổng access – không dời router / firewall / Internet / subnet; uplink LLDP nối switch; uplink không LLDP → nút **switch không quản lý** khoá `usw:<ip>:<ifIndex>`), `SwitchesForMap`, `TSwitchBook` (`switches.json`, `Locate`, `LocText`), toàn cục `SwBook` + `SwPortOf(Mac)` (cột Cổng switch, Chi tiết thiết bị, nhãn), `DemoSwitches`; thử bằng `tests/snmp_fake.py` | không |
| `tnk_swview` | trang **Kho thiết bị › Switch & cổng** (`TSwitchPanel`: danh sách switch, bảng cổng, Đọc switch / Đọc mọi switch (`pfSwitchAll`), Nối dây trên sơ đồ – `TMapPanel.ApplySwitchPorts`; miễn phí 1 switch, nhiều switch = `pfSwitchAll`). Sơ đồ tự nối dây theo switch sau mỗi lần dựng / cập nhật (`TMapPanel.WireSwitches`) | có |
| `tnk_ipam` | **địa chỉ IP (IPAM)**: `TIpPlan` (`ipplan.json`: mạng, vùng DHCP, giữ chỗ – ghi chú người dùng), `TIpFacts.Collect` (lần quét + kho + lịch sử → MAC đã thấy theo IP), `BuildCells` (`TIpState`: đang dùng · offline · DHCP · giữ chỗ · trống · xung đột · đặc biệt), `SuggestFree` (+ `VerifyFree` ping + ARP), `IpamMultiAllowed` (`pfIpamMulti`), `DemoIpPlan` | không |
| `tnk_ipamview` | trang **Kho thiết bị › Địa chỉ IP** (`TIpamPanel`: lưới địa chỉ, chú giải, chi tiết ô) + `PickFreeIp` (dùng chung: nút TÌM IP TRỐNG, menu chuột phải thiết bị, nút *Chọn IP trống…* trong hộp Đặt IP) | có |
| `tnk_wifi` | **Wi-Fi** khảo sát thụ động: `ScanWifi` (Windows WLAN API + IE HT / VHT / RSN; Linux `nmcli`; macOS chưa), `LastWifi` (lần quét gần nhất – cho hồ sơ bàn giao), `Overlap` / `ChannelLoad` / `BestChannel` / `AnalyzeWifi` (cùng kênh · chồng lấn · 40 MHz ở 2.4 GHz · yếu · bảo mật cũ), khảo sát theo phòng `wifi-survey.json`, `DemoWifi` / `DemoRooms` | không |
| `tnk_wifiview` | trang **Máy này › Wi-Fi › Xung quanh** (`TWifiPanel`: biểu đồ kênh, danh sách điểm phát, phân tích, khảo sát theo phòng) | có |
| `tnk_qr` | mã **QR** tự viết (Model 2, byte mode, mức M, phiên bản 1–20, Reed–Solomon) → `QrSvg` – đã đối chiếu qrcodegen / OpenCV | không |
| `tnk_labels` | **in nhãn**: nhãn thiết bị (tên, IP, MAC, cổng switch, mã tài sản, QR) và nhãn cáp TIA-606 (`CableId`: vị trí – tủ – patch panel – cổng, đầu A / B); khổ cuộn 62 × 29 · A4 3 × 8 · quấn cáp; `LabelsHtml`, `LabelDevOf`, `DemoLabelDevs` | không |
| `tnk_labelform` | hộp **In nhãn** (`ShowLabelsDialog`: tuỳ chọn trái · xem trước phải, LƯU & IN) – mở từ Kho thiết bị, menu thiết bị, sơ đồ | có |
| `tnk_handover` | **Hồ sơ mạng bàn giao** (`pfHandover`): `BuildHandover` = `BuildReport` (mọi phần) + cấu trúc mạng (`AnalyzeTopology`), địa chỉ IP, switch & cổng, Wi-Fi + khảo sát phòng, chất lượng đường truyền gần nhất, lịch sử, danh mục bàn giao điền tay – **không chứa mật khẩu**; định dạng `EF_HANDOVER` trong hộp Xuất báo cáo, CLI `--handover` | không |
| `tnk_fieldcli` | lệnh bộ công cụ hiện trường `--line-quality`, `--switch-ports`, `--ip-plan`, `--wifi`, `--labels`, `--handover` + 4 công cụ MCP chỉ đọc (`line_quality`, `switch_ports`, `ip_plan`, `wifi_scan`) | không |
| `tnk_wifiprof` | **Wi-Fi đã lưu** của máy này: `ListWifiProfiles` (Windows WLAN API + registry NetworkList; Linux `nmcli`), `ListWifiSessions` (nhật ký WLAN-AutoConfig 8001 / 8003 qua `wevtutil`), `MergeSessions`, đánh giá an toàn, `ProfileKey` (chỉ gọi khi người dùng bấm – **khoá không vào JSON / văn bản / MCP / audit.log**), `WifiQrText`, thẻ Wi-Fi khách HTML | không |
| `tnk_wifiprofview` | trang **Máy này › Wi-Fi › Đã lưu** (đọc mật khẩu lỗi → hộp báo lỗi rõ lý do, `TWifiProfPanel`: HIỆN / CHÉP mật khẩu – tự che & xoá khay nhớ sau 30 giây, QR, In thẻ Wi-Fi…, Quên mạng qua `ActWifiForget`); `TNK_WIFISHOW=1` hiện mật khẩu mẫu để chụp ảnh | có |
| `tnk_expiry` | **hạn dùng**: `TExpBook` (`expiry.json`: chứng chỉ TLS qua `tnk_tls`, tên miền qua RDAP, mục nhập tay), `SplitWatchTarget` (một ô nhập → máy:cổng TLS + tên miền đăng ký `RegDomainOf`; .vn không có RDAP công khai → ghi chú), `ExpHasTarget`, `CheckExpItem` (`CheckTls` / `CheckDomain`), trạng thái còn hạn / sắp / gấp / đã hết, `BuildExpiryAlerts` (`akExpiry`), `ExpiryIcs` (RFC 5545), `FREE_EXPIRY` (`pfExpiry`) | không |
| `tnk_expview` | trang **Giám sát › Hạn dùng** (`TExpiryPanel`: THÊM một ô → tự tạo mục chứng chỉ + tên miền (`AddWatch`) · Nhập tay… · Xem chi tiết (mở SSL/TLS / WHOIS qua `OnOpenTool`) · từ lần quét / kiểm tra ngay, tự kiểm tra 12 giờ, xuất .ics); Công cụ SSL/TLS & WHOIS có nút *Theo dõi hạn dùng* (`TToolsPanel.OnWatchExpiry` → `ToolWatchExpiry`) | có |
| `tnk_devhealth` | **máy in & UPS** qua SNMP v2c chỉ đọc: Printer MIB (RFC 3805) + HOST-RESOURCES-MIB, UPS-MIB (RFC 1628) + APC PowerNet; `ReadDevHealth`, `devhealth.json` (`THealthDev.Port`), `BuildHealthAlerts` (`akDevHealth`); thử bằng `tests/snmp_fake.py --profile printer|ups` | không |
| `tnk_healthview` | trang **Kho thiết bị › Máy in & UPS** (`THealthPanel`: thanh vật tư / pin, tự đọc 10 phút) | có |
| `tnk_rogue` | **DHCP & điểm phát lạ** thụ động: `TRogueCfg` (`rogue.json`: DHCP đã duyệt, tên mạng theo dõi, AP đã duyệt, lịch sử), `DhcpObsOf`, `CheckRogue` (dhcp-new / dhcp-unknown / ap-unknown / ap-weaker / ap-open), `BuildRogueAlerts` (`akRogue`) | không |
| `tnk_rogueview` | trang **An toàn › DHCP & điểm phát lạ** (`TRoguePanel`; thẻ An toàn thành subnav `AudNav`: Kiểm tra an toàn · DHCP & điểm phát lạ) | có |
| `tnk_flow` | **máy nhận lưu lượng**: NetFlow v5 / v9 (RFC 3954), IPFIX (RFC 7011, template theo exporter / domain), sFlow v5; `TFlowCollector` (luồng, `flow.json`), `TFlowAgg`, vòng 60 phút, lưu từng giờ `flows/` (PRO `pfFlow`), `BuildNf5`; thử bằng `tests/flow_send.py` | không |
| `tnk_flowview` | trang **Giám sát › Lưu lượng** (`TFlowPanel`: biểu đồ, máy / cặp / ứng dụng / thiết bị gửi, `ActFlowPorts`) | có |
| `tnk_bw` | **đo băng thông LAN**: `TBwServer` (TCP 8771, một phiên, theo `CheckScope`, giao thức `TNKBW1 up\|down N`), `TBwClient` / `BwMeasure` (Mb/s từng giây), `bw.json` (máy chủ đo lần trước) | không |
| `tnk_bwview` | trang **Công cụ › Đo tốc độ LAN** (`TBwPanel`, `TNK_TOOL=11`); khảo sát Wi-Fi theo phòng gọi `BwMeasure` (`TWifiRoom.DownMbps / UpMbps`) | có |
| `tnk_cfgbak` | **sao lưu cấu hình thiết bị**: `TCfgServer` (TFTP RFC 1350 / 2347 / 2348 / 2349 **chỉ nhận ghi**, HTTP PUT `/cfg/<tên>` + `X-Tnk-Token`, theo `CheckScope`), `configs/<ip>/<yyyymmdd-hhnnsszzz>-<via>.cfg` + `meta.json`, `StoreConfig` (bỏ dòng tự đổi `IsVolatileLine`), `CfgDiff` (LCS từng dòng), `MaskSecrets`, `CfgHowTo`, `TftpPut`, `FREE_CFGDEVS` (`pfConfigBackup`), cảnh báo `akConfig`. tNetKit **không đăng nhập thiết bị, không lưu mật khẩu thiết bị** | không |
| `tnk_cfgview` | trang **Kho thiết bị › Sao lưu cấu hình** (`TCfgPanel`: bật nhận, cách gửi từ thiết bị, nhập tệp, phiên bản, thay đổi / nội dung (che mật khẩu mặc định), lưu ra tệp, `ActCfgPorts`) | có |
| `tnk_opscli` | lệnh vận hành `--wifi-profiles`, `--wifi-card`, `--expiry` (`--add <tên miền|địa chỉ>`), `--device-health`, `--rogue`, `--flow-collector`, `--send-flow`, `--bw-server`, `--bw-client`, `--cfg-server`, `--cfg-list`, `--cfg-diff`, `--cfg-import`, `--send-cfg`, `--cfg-howto` + 5 công cụ MCP chỉ đọc (`wifi_profiles`, `expiry_list`, `device_health`, `rogue_check`, `config_backups`); mã thoát 6 = có mục cần xử lý. Cờ mới không trùng cờ của `tnk_cli` (VD `--diff` đã dùng – lấy `--changes`) | không |
| `tnk_formkit` | `TKitDlg` – hộp thoại nhập nhanh theo tGKIT (`Make`, `Edit`, `Combo`, `Spin`, `Chk` (kiểu `tnk_field.TCheckBox`), `Memo`, `Lbl`, `OnValidate`, `Run`) | có |
| `tnk_exportform` | hộp Xuất báo cáo (`ShowExportDialog`: tuỳ chọn trái · xem trước phải, cùng cách tFolderAudit) | có |
| `tnk_dialogs` | Giới thiệu (`ShowAbout`), Đặt tên & ghi chú thiết bị (`EditDeviceInfo`), sửa thiết bị trên sơ đồ (`EditMapNode`), Có bản mới (`ShowUpdateDialog`), đếm ngược khởi động lại (`ShowRestartCountdown`) | có |
| `tnk_main` | cửa sổ chính: thanh quét, thẻ Quét mạng (trang ngang Kết quả quét · Yêu thích; bảng sắp xếp theo cột, dòng con mở rộng `ImageIndex = -1` + `FRowAct`, quét lại vài địa chỉ ở nền `FRescan`; **chế độ quét** `Settings.ScanMode`: *Quét cập nhật* `SCAN_UPDATE` = thêm dòng **Offline** từ `FOffline` (chỉ để hiện – không ghi lịch sử / kho / cảnh báo; mờ + biểu tượng xám `KIND_OFF`, cột Lần cuối thấy; quét chưa xong / dừng giữa chừng ghi *Chưa rõ*) · *Quét mới* `SCAN_FRESH` = chỉ thiết bị trả lời; mở lần quét từ Lịch sử thì không thêm Offline) · Kho thiết bị (Thiết bị mạng · Máy trạm · Switch & cổng · Địa chỉ IP · Máy in & UPS · Sao lưu cấu hình) · Sơ đồ mạng · Giám sát · An toàn · Máy này · Công cụ · Lịch sử · Cài đặt, khay hệ thống, lịch quét | có |

- Luồng nền (**`TScanner`**, `TToolTask`, `TBgTask`, `TJobThread`, `TMonitorThread`, `TUpdTask`) **không gọi ngược** vào giao diện: đồng hồ 300 ms hỏi `Version` / `Finished` rồi vẽ lại.
- `Store.Lock` khi sửa `Settings` / kho thiết bị từ nhiều nơi; không giữ khóa trong lúc chờ mạng.
- Không cần quyền quản trị: không dùng raw socket / pcap. Thêm kỹ thuật dò mới phải giữ điều này (hoặc tách thành tùy chọn rõ ràng).
- **Agent kiểm kê** chỉ thu cấu hình máy (phần cứng, phần mềm, bản vá, bảo vệ, quản trị viên, chia sẻ) – **không** thêm thu phím gõ,
  ảnh màn hình, nội dung tệp, lịch sử duyệt web, mật khẩu, theo dõi người dùng. Giữ lời nhắc thông báo nhân viên (NĐ 13/2023, GDPR).
  Đổi định dạng gói (`SealReport`) thì tăng `v` và vẫn nhận bản cũ một thời gian. Không đổi `MSI_UPGRADE_CODE`.
- **Pro** (cùng cách tFolderAudit / tVideoAuto – Hướng dẫn mục 21): chẩn đoán & quét một mạng **luôn miễn phí**; Pro = tự động hoá,
  quy mô (nhiều máy trạm / chi nhánh), chia sẻ cho người khác. Chặn ở **lõi** (`SendAlerts`, `TMonitorThread`, `TInvServer`, `CmdAgent`)
  để giao diện, dòng lệnh, dịch vụ cùng một luật; giao diện gọi `ProLockedDlg`, dòng lệnh in `ProLockedMsg` + mã thoát 4. Khoá chỉ
  ngừng *thêm / gửi*, không xoá dữ liệu. **Báo cáo sạch** (`pfCleanReport`, quy tắc chung `docs/tGKIT.md`): `ProClean(…)` trong `BuildReport` – mọi đường xuất (hộp Xuất báo cáo, Lịch sử, `--html … --clean`) đi qua đó; chưa Pro thì báo rồi xuất bản có tên tNetKit. Tính năng PRO mới: thêm `TProFeat` + `ProFeatName`, nhãn `ProSuffix`, hướng dẫn mục 21, e2e.
- Thao tác thay đổi cấu hình máy (thẻ Máy này) đi qua `tnk_admin`: hỏi lại + hiện đúng lệnh, xin quyền từng lần, đổi IP / DNS có
  tự hoàn tác, ghi `audit.log`; bản mẫu `TNK_DEMO=1` không chạy lệnh nào. App không bao giờ **tự** chạy bằng quyền quản trị: thanh đầu có nút
  *Chạy quyền quản trị* (giống tFolderAudit – chỉ khi người dùng bấm: hỏi lại → `RelaunchAsAdmin` → `AuditLog`; đã nâng quyền thì nút xanh *Quyền quản trị*).

## Docker / NAS

- `Dockerfile` (fpc 2 tầng, `ARG BASE=debian:bookworm-slim`) + `docker-compose.yml` + `.dockerignore`: `tnkcli --agent --with-collector
  --with-logs` (bật máy nhận / bộ nhận nhật ký **cho lần chạy đó**, không ghi vào Cài đặt; mã đăng ký tự tạo, lưu `/data`). Cổng 8770/tcp,
  1514 udp+tcp, 1162 udp (compose ánh xạ 514 / 162). Chạy root trong container như tFolderAudit (thư mục bind do Docker tạo thuộc root).
  CI job `docker` dựng image + đẩy báo cáo agent + syslog vào container. Đổi cổng mặc định thì sửa cả 3 tệp.

## Bản web (`web/`)

- Cloudflare Worker `tnetkit` → `tnetkit.tinsoftware.net` (Workers Builds: root `web/`, `npx wrangler deploy`); không khoá bí mật.
- Công cụ chạy trên trình duyệt: subnet, tra MAC (`public/oui.json` – `npm run oui` từ `oui-data`), **sơ đồ mạng**
  (`public/netmap.js` + `mapedit.js`, JSON `kind:netmap` **giống** `tnk_netmap` – đổi trường thì sửa cả hai; nhiều sơ đồ trong localStorage `tnk-web.maps` / `tnk-web.map.<id>`, mẫu `public/map-templates.*.json` sinh từ app máy tính). Qua Worker (`src/api.js`, chỉ GET,
  giới hạn lượt): IP của tôi, DNS (DoH), kiểm tra web (chặn SSRF – không gọi IP nội bộ), WHOIS (RDAP, bỏ email / SĐT),
  cổng mở **chỉ IP của chính người xem** (`CF-Connecting-IP`, không nhận tham số host, bỏ cổng 25).
- Kiểm tra: `cd web && npm test`; chạy thử `npx wrangler dev`; thử 400px & 1280px, sáng / tối, vi / en.

## Quy ước mã

- Giao diện dựng bằng code (không .lfm); DPI: `S()`; cỡ chữ `FS(pt)`; màu / phông / biểu tượng: `src/tnk_ui.pas`, hằng thương hiệu `src/tnk_brand.pas`.
- Biểu tượng Lucide trong `assets/tnk_assets.res` – **biểu tượng mới phải thêm tên vào `ICONS` trong `scripts/gen_assets.py`
  rồi chạy `scripts/build-assets.sh`** (commit cả `.res`). Biểu tượng loại thiết bị: `KindIcon` (`tnk_scan`) – bộ màu `D`.
- Lõi không phụ thuộc LCL để `tnkcli` build bằng `fpc` thường. Biến cục bộ không đặt tên `s` / `Icon` / `Hint` / `Text` / `Left` /
  `Top` trong form (trùng `S()` / thuộc tính TForm). Tập hợp Pascal chỉ chứa 0–255: **không** viết `Port in [443, 8443]`.
- **i18n:** chuỗi hiển thị viết tiếng Việt trong `_('…')`, **không quá 255 byte**; sửa xong chạy `python3 scripts/i18n.py` rồi **dịch mục mới
  trong `lang/en.po`** theo `docs/thuat-ngu.md` (commit `.pot`, `.po`, `src/tnk_lang_data.inc`). Chuỗi kỹ thuật: `{noi18n}` cuối dòng.
  CI chạy `scripts/i18n.py --check`.
- Thêm trường vào cài đặt / thiết bị: sửa `TSettings` / `TKnown` + `Load` / `Save` (`tnk_model`), trang Cài đặt (`BuildSettingsTab`,
  `LoadSettingsUI`, `SaveSettingsClick`), cờ CLI nếu cần.
- Dịch vụ / cổng mới: thêm một dòng `SVCS` (`tnk_ports`) – mô tả trong `_()`, mức rủi ro: 0 thường · 1 quản trị từ xa · 2 giao thức cũ không mã hóa.
- Ô chọn: `TTnkCombo`; ô số: `TTnkSpin`; menu: `TTnkPopup` + `SetIcons`; bảng: `WrapBox` sau khi đặt Parent + Align.
- Nút trong hộp thoại: nút lề phải đặt `Tag := 1` trong chân `MakeFooter` (`TFooterPanel.Resize` xếp lại) – không neo `akRight` lúc tạo.
- Thanh đầu: nút `bkGhost` chỉ biểu tượng – Ngôn ngữ · Cỡ chữ · Hướng dẫn · Giới thiệu · Cài đặt (ngoài cùng phải); nút cập nhật chỉ hiện khi có bản mới.

## Kiểm tra

- Linux: `lazbuild --ws=gtk2 tnk.lpi`; dòng lệnh `fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/cli -FEbin tnkcli.lpr`.
- **Mã chỉ-Windows** (`IcmpSendEcho`, `SendARP`, `GetAdaptersInfo`, Winsock): kiểm tra biên dịch bằng `bash scripts/cross-win64.sh`
  (biên dịch chéo `bin/tNetKit.exe` trên Linux, lần đầu ~5 phút).
- **Chạy thử bản dòng lệnh** (dịch vụ giả trên 127.0.0.1, không cần mạng ngoài): `bash tests/e2e.sh`.
- Ảnh giao diện: `TNK_DATA=<thư mục tạm> TNK_DEMO=1 TNK_TAB=0..8 xvfb-run ./bin/tNetKit` (0 Quét mạng · 1 Kho thiết bị · 2 Sơ đồ mạng · 3 Giám sát ·
  4 An toàn · 5 Máy này · 6 Công cụ · 7 Lịch sử · 8 Cài đặt); `TNK_TOOL=0..12` (trang Công cụ: Ping · Quét cổng · Subnet · WoL · Tra MAC (`TNK_MAC=<chữ>` tự tra) ·
  Traceroute/MTR · DNS · SSL/TLS · HTTP · WHOIS · Nhận diện · Đo tốc độ LAN · Tra cứu (`TNK_REF=<mục>` – VD `1.4`, `3`)), `TNK_HOSTPAGE=0..7` (trang Máy này, giữ chỉ số cũ: 0 Tổng quan & chẩn đoán · 1 Card mạng › Thông tin ·
  2 Kết nối · 3 Chia sẻ · 4 Card mạng › Cấu hình IP · 5 Card mạng › Driver · 6 Wi-Fi › Xung quanh · 7 Wi-Fi › Đã lưu), `TNK_SETPAGE=0..6` (Chung · Quét · Phạm vi · Cảnh báo & lịch quét · Trợ lý AI & máy chủ · Ứng dụng liên kết · Bản quyền & cập nhật), `TNK_MONPAGE=0..4` (thẻ Giám sát: Giám sát kết nối · Nhật ký thiết bị · Đường truyền · Hạn dùng · Lưu lượng), `TNK_DEVPAGE=0..5` (thẻ Kho thiết bị: Thiết bị mạng · Máy trạm (agent) · Switch & cổng · Địa chỉ IP · Máy in & UPS · Sao lưu cấu hình), `TNK_AUDITPAGE=0..1` (thẻ An toàn: Kiểm tra an toàn · DHCP & điểm phát lạ), `TNK_SCANPAGE=0..1` (thẻ Quét mạng: Kết quả quét · Yêu thích), `TNK_SCANVIEW=details,expand` (khung chi tiết / mở rộng tất cả; `details,offline` = chi tiết thiết bị Offline – bản mẫu có 3 thiết bị Offline), `TNK_DLG=about|edit|update|restart|export|newmap|netplan|hostip|logcfg|invcfg|invkit|pro|labels|labels-cable` (`TNK_EXPORT=0..5` định dạng, 5 = Hồ sơ mạng bàn giao),
  `TNK_SCAN=<dải>` (tự quét khi mở). `TNK_DATA` cũng tắt tự kiểm tra cập nhật.
- `Application.Scaled := False` (tnk.lpr): kích thước đã nhân DPI qua `S()`.
- Tự cập nhật: `UpdateRepo` (`tinsoftware/tNetKit-releases`) → `UpdateRepo2` (`tinsoftware/tNetKit`) → `UpdateJsonUrl` (tinsoftware.net).
  Cách làm như tFolderAudit / tVideoAuto: mở app ~5 giây thì kiểm tra nếu cách lần trước ≥ 6 giờ (`AutoUpdDue`, `LastUpdCheck`);
  `AutoInstall` (mặc định bật, Windows / macOS) → tải ở nền (`StartUpdDownload`, % trên `BtnUpd`) → lúc rảnh (không quét, cửa sổ đang hiện)
  `ShowRestartCountdown` 10 giây → `RestartToUpdate`; *Để sau* / thoát từ khay → cài khi thoát (`FormDestroy` gọi `ApplyUpdate`).
  Tắt `AutoInstall`: chỉ hiện nút + `ShowUpdateDialog` (ghi chú phát hành · Bỏ qua bản này · Để sau · CẬP NHẬT NGAY). Cài đặt › Bản quyền & cập nhật (trang cuối, giống tFolderAudit: Kích hoạt Pro… · Mua bản quyền · tự cập nhật ·
  Kiểm tra bản mới · Dọn dẹp bản cũ · proxy). Chụp ảnh hộp thoại: `TNK_DLG=update|restart`.
- Phát hành: Actions › Run workflow › tích *Phát hành bản mới* – số tự tăng `VERSION` + `.n` (0.1.0, 0.1.1…). **Ghi chú phát hành tự sinh** từ lịch sử git kể từ thẻ trước (`scripts/release-notes.sh`: mỗi commit một dòng, commit gộp PR thêm các dòng `* …` trong thân làm mục con; bỏ commit chỉ đổi `web/` / CI, bỏ dòng kỹ thuật) → nội dung Release (tNetKit + tNetKit-releases) và `notes` của `tNetKit-update.json` → khung *Có gì mới* trong hộp Có bản mới. Bản đã phát hành: Actions › *Release notes* (`release-notes.yml`, nhập thẻ) ghi lại ghi chú ở cả 2 kho + `tNetKit-update.json`. Muốn ghi chú hay thì viết tiêu đề commit / PR cho người dùng đọc được. **Không** tự đổi
  `VERSION` khi chủ dự án chưa yêu cầu.
- **Hướng dẫn sử dụng** `docs/huong-dan-su-dung.md` (vi) + `docs/user-guide.md` (en) + `docs/huong-dan-dong-lenh.md` (+ Tra cứu `docs/tra-cuu.md` / `docs/reference.md`): đổi tính năng →
  **sửa cả 2 bản** rồi chạy `scripts/build-guide.sh` (commit `assets/guide/*` + `assets/tnk_guide.res`; CI `gen_guide.py --check`).
  Giữ số mục giống nhau ở 2 bản – F1 tra theo số mục (`TabSec`: Quét mạng 3 · Kho thiết bị 5 (trang Máy trạm 20 · Switch & cổng 23 · Địa chỉ IP 24) · Sơ đồ mạng 17 · Giám sát 14 (trang Nhật ký thiết bị 19 · Đường truyền 22) · An toàn 15 · Máy này 18 (trang Wi-Fi › Xung quanh 25 · Wi-Fi › Đã lưu 27) · Công cụ 6 (Đo tốc độ LAN 32); Giám sát › Hạn dùng 28 · Lưu lượng 31; Kho thiết bị › Máy in & UPS 29 · Sao lưu cấu hình 33; An toàn › DHCP & điểm phát lạ 30 · Lịch sử 7 · Cài đặt 8).
