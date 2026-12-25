// Phần I – đợt 3, chủ đề van-hanh (4 bài). Đối chiếu docs/huong-dan-su-dung.md mục 14, 15, 16, 17, 20, 21, 24, 26, 27, 28, 33 và huong-dan-dong-lenh.md.
export default [
  /* ───── Đánh nhãn cáp TIA-606 ───── */
  {
    id: 'cable-labeling-tia606', topic: 'van-hanh', icon: 'tag', web: false, tool: null, rel: ['switch-port', 'handover-doc', 'small-office-network-checklist'],
    vi: {
      slug: 'cach-danh-nhan-day-mang-patch-panel-tia-606',
      name: 'Đánh nhãn dây mạng & patch panel theo TIA-606',
      title: 'Cách đánh nhãn dây mạng, patch panel theo chuẩn TIA-606',
      desc: 'Quy tắc đặt mã cáp vị trí – tủ – patch panel – cổng, nhãn đầu A / đầu B, nhãn thiết bị có QR và cách in nhãn cuộn 62 × 29, A4 3 × 8, nhãn quấn cáp.',
      lead: 'Tủ mạng không nhãn nghĩa là mỗi lần sự cố lại phải rút từng sợi dây để dò. Đặt mã cáp theo TIA-606 – một quy tắc thống nhất từ ổ mạng trên tường tới cổng patch panel – giúp người mới vào nghề cũng tra ngược được trong vài giây.',
      s: [
        ['TIA-606 là gì và mã cáp nên trông thế nào?', 'ANSI/TIA-606 là chuẩn quản trị hạ tầng cáp: mỗi tủ, mỗi patch panel, mỗi cổng và mỗi sợi cáp có một mã duy nhất, theo cấu trúc từ lớn tới nhỏ, và mã đó được in ở cả hai đầu. Văn phòng nhỏ không cần áp dụng hết chuẩn, chỉ cần giữ đúng tinh thần: mã đọc lên là biết vị trí.', ['Vị trí (tầng / phòng): T2 = tầng 2, hoặc tên tòa nhà nếu có nhiều nơi.', 'Tủ (rack): R1, R2…', 'Patch panel trong tủ: PP1, PP2… đánh từ trên xuống.', 'Cổng trên patch panel: 01–24 hoặc 01–48, luôn viết đủ 2 chữ số để sắp xếp đúng.', 'Ghép lại: T2-R1-PP1-07 = tầng 2, tủ 1, patch panel 1, cổng 7. Ổ mạng trên tường mang đúng mã này.'], { tip: 'Đặt quy tắc một lần, ghi vào hồ sơ mạng và không đổi giữa chừng. Mã trùng hoặc hai kiểu viết (PP1-7 và PP01-07) còn tệ hơn không có mã.' }],
        ['Đầu A, đầu B và nhãn thiết bị', ['Đầu A: nhãn quấn ở đầu cáp cắm vào patch panel (phía tủ).', 'Đầu B: nhãn ở đầu cắm ổ mạng / thiết bị (phía người dùng). Hai đầu cùng một mã – nhìn ổ mạng là biết về cổng nào trong tủ.', 'Dây nhảy (patch cord) từ patch panel sang switch: ghi thêm cổng switch nếu thường xuyên đổi, hoặc để Switch & cổng tra tự động.', 'Nhãn thiết bị: dán lên router, switch, máy in, camera – tên, IP, MAC, mã tài sản. Kèm mã QR để quét bằng điện thoại thay vì gõ lại.', 'Nhãn cáp phải là loại quấn (wrap) hoặc cờ (flag) cách đầu cáp khoảng 5–10 cm, không dán phẳng lên vỏ cáp tròn – sẽ bong sau vài tháng.']],
        ['Cách làm thủ công', 'Không có công cụ nào đọc được mã patch panel – đây là dữ liệu bạn tự đặt. Cách làm truyền thống: lập bảng tính cột Mã cáp · Ổ mạng · Phòng · Cổng switch, in bằng máy in nhãn. Để biết thiết bị đang cắm cổng switch nào, lấy MAC rồi tra bảng MAC trên switch:', { code: 'ipconfig /all\narp -a 192.168.1.25' }, 'Trên switch quản lý được (Cisco và tương tự):', { code: 'show mac address-table address 0011.2233.4455' }, 'Với máy tính Linux đang cắm dây, ethtool cho biết tốc độ liên kết (100 Mbps thường là cáp hỏng một cặp):', { code: 'sudo ethtool eth0 | grep -E "Speed|Duplex"' }],
        ['Làm nhanh bằng tNetKit: hộp In nhãn', { ol: ['Mở In nhãn… ở Kho thiết bị (hoặc chuột phải thiết bị trên bảng kết quả quét / trên sơ đồ).', 'Nhãn thiết bị: tên trong kho, IP, MAC, nhà sản xuất, cổng switch (lấy từ Switch & cổng), mã tài sản (VD TS-0001) và mã QR chứa các thông tin đó.', 'Nhãn cáp & cổng (TIA-606): nhập vị trí, tủ – patch panel và dải cổng; tNetKit tạo T2-R1-PP1-01…24, mặc định 2 nhãn mỗi cáp (Đầu A ở patch panel, Đầu B ở ổ mạng / thiết bị).', 'Chọn khổ: cuộn 62 × 29 mm (máy in nhãn), tờ A4 3 × 8 nhãn 70 × 37 mm, nhãn quấn cáp 38 × 25 mm.', 'Bấm LƯU & IN – tNetKit tạo trang HTML; in từ trình duyệt với tỉ lệ 100%, không lề, tắt đầu / chân trang.'] }, 'Dòng lệnh cho cả một patch panel 24 cổng hoặc nhãn thiết bị theo IP:', { code: 'tNetKit-cli --labels --out nhan-cap.html --cable R1-PP1 --range 1-24 --site T2 --sheet wrap\ntNetKit-cli --labels --out nhan-tb.html --sheet a4 --tag TS- --ip 192.168.1.1,192.168.1.20' }, { tip: '--one-end chỉ in một nhãn mỗi cáp; --no-qr bỏ mã QR; --clean (Pro) bỏ tên tNetKit trên nhãn.' }],
      ],
      faq: [
        ['Có bắt buộc theo đúng TIA-606 không?', 'Không. Văn phòng nhỏ chỉ cần quy tắc thống nhất vị trí – tủ – patch panel – cổng và in ở cả hai đầu cáp. Điều quan trọng là mã duy nhất và được ghi vào hồ sơ bàn giao.'],
        ['Nên in nhãn bằng máy nào?', 'Máy in nhãn cuộn 62 mm cho nhãn thiết bị, nhãn quấn cáp 38 × 25 mm cho dây; không có máy in nhãn thì dùng tờ decal A4 3 × 8 (70 × 37 mm) trên máy in văn phòng.'],
      ],
      cta: 'tNetKit có In nhãn (nhãn thiết bị có QR, nhãn cáp & cổng TIA-606), Switch & cổng để biết thiết bị cắm cổng nào, và Hồ sơ mạng bàn giao (Pro).',
    },
    en: {
      slug: 'how-to-label-network-cables-patch-panel-tia-606',
      name: 'Label network cables & patch panels (TIA-606)',
      title: 'How to label network cables and patch panels (TIA-606 style)',
      desc: 'A cable ID scheme of location – rack – patch panel – port, End A / End B labels, QR device labels, and printing on 62 × 29 tape, A4 3 × 8 or cable wraps.',
      lead: 'An unlabeled rack means every outage starts with unplugging cables one by one. A TIA-606 style cable ID – one consistent scheme from the wall outlet to the patch panel port – lets even a newcomer trace a cable in seconds.',
      s: [
        ['What is TIA-606 and what should a cable ID look like?', 'ANSI/TIA-606 is the administration standard for cabling infrastructure: every rack, patch panel, port and cable gets a unique ID, structured from large to small, printed at both ends. A small office does not need the whole standard – just its spirit: reading the ID tells you where it goes.', ['Location (floor / room): F2 = second floor, or a building name if you have several sites.', 'Rack: R1, R2…', 'Patch panel in the rack: PP1, PP2… numbered top to bottom.', 'Patch panel port: 01–24 or 01–48, always two digits so lists sort correctly.', 'Together: F2-R1-PP1-07 = floor 2, rack 1, patch panel 1, port 7. The wall outlet carries the same ID.'], { tip: 'Pick the scheme once, write it in the network documentation and never change it halfway. Duplicate IDs or two spellings (PP1-7 and PP01-07) are worse than no IDs.' }],
        ['End A, End B and device labels', ['End A: the wrap label on the cable end at the patch panel (rack side).', 'End B: the label at the wall outlet / device (user side). Both ends share one ID – look at the outlet and you know the rack port.', 'Patch cords from the panel to the switch: add the switch port if it changes often, or let Switches & ports look it up.', 'Device labels: on routers, switches, printers, cameras – name, IP, MAC, asset tag, plus a QR code to scan with a phone instead of retyping.', 'Use wrap or flag labels about 5–10 cm from the connector; flat labels on a round jacket peel off within months.']],
        ['The manual way', 'No tool can read patch panel IDs – they are data you define. The classic approach is a spreadsheet with Cable ID · Outlet · Room · Switch port columns, printed on a label printer. To find which switch port a device uses, get its MAC and look it up in the switch MAC table:', { code: 'ipconfig /all\narp -a 192.168.1.25' }, 'On a managed switch (Cisco and similar):', { code: 'show mac address-table address 0011.2233.4455' }, 'On a wired Linux computer, ethtool shows the link speed (100 Mbps often means a cable with a broken pair):', { code: 'sudo ethtool eth0 | grep -E "Speed|Duplex"' }],
        ['The quick way with tNetKit: Print labels', { ol: ['Open Print labels… in Inventory (or right-click a device in the scan results / on the map).', 'Device labels: inventory name, IP, MAC, vendor, switch port (from Switches & ports), asset tag (e.g. TS-0001) and a QR code holding that information.', 'Cable & port labels (TIA-606): enter location, rack – patch panel and port range; tNetKit generates F2-R1-PP1-01…24, two labels per cable by default (End A at the patch panel, End B at the outlet / device).', 'Pick a size: 62 × 29 mm tape (label printer), A4 sheet 3 × 8 labels 70 × 37 mm, 38 × 25 mm cable wrap.', 'Press SAVE & PRINT – tNetKit creates an HTML page; print from the browser at 100% scale, no margins, headers / footers off.'] }, 'Command line for a whole 24-port panel or device labels by IP:', { code: 'tNetKit-cli --labels --out cables.html --cable R1-PP1 --range 1-24 --site F2 --sheet wrap\ntNetKit-cli --labels --out devices.html --sheet a4 --tag TS- --ip 192.168.1.1,192.168.1.20' }, { tip: '--one-end prints one label per cable; --no-qr drops the QR code; --clean (Pro) removes the tNetKit name from labels.' }],
      ],
      faq: [
        ['Do I have to follow TIA-606 exactly?', 'No. A small office only needs a consistent location – rack – patch panel – port scheme printed at both cable ends. What matters is that IDs are unique and recorded in the handover documentation.'],
        ['What should I print labels on?', 'A 62 mm tape label printer for device labels and 38 × 25 mm wraps for cables; without a label printer, use A4 3 × 8 sticker sheets (70 × 37 mm) on an office printer.'],
      ],
      cta: 'tNetKit has Print labels (device labels with QR, TIA-606 cable & port labels), Switches & ports to see which port a device uses, and the Network handover pack (Pro).',
    },
  },

  /* ───── Nhiều chi nhánh ───── */
  {
    id: 'multi-site-branches', topic: 'van-hanh', icon: 'building-2', web: false, tool: null, rel: ['agent-deploy-gpo', 'network-map', 'ipam-plan'],
    vi: {
      slug: 'quan-ly-mang-nhieu-chi-nhanh',
      name: 'Quản lý mạng nhiều chi nhánh từ một nơi',
      title: 'Cách quản lý mạng và máy tính nhiều chi nhánh từ trụ sở',
      desc: 'Mỗi chi nhánh một máy nhận kiểm kê chuyển tiếp lên trung tâm, mã chi nhánh SITE, lọc theo chi nhánh, vẽ VPN site-to-site trên sơ đồ và chia dải IP không trùng.',
      lead: 'Khi công ty có thêm chi nhánh, câu hỏi "máy nào ở đâu, còn bao nhiêu dung lượng, đã cập nhật chưa" khó trả lời nếu mỗi nơi một bảng tính. Cách gọn nhất: mỗi chi nhánh xử lý tại chỗ rồi gom về trung tâm, và mạng giữa các nơi được vẽ đúng.',
      s: [
        ['Chuẩn bị trước: dải IP và đường nối', ['Mỗi chi nhánh một dải riêng, không trùng nhau – VD trụ sở 10.20.0.0/24, chi nhánh 1 10.20.1.0/24, chi nhánh 2 10.20.2.0/24. Hai nơi cùng dùng 192.168.1.0/24 thì VPN site-to-site không định tuyến được.', 'Đặt mã chi nhánh ngắn, cố định: HQ, CN1, CN2… – dùng chung cho kiểm kê, nhãn cáp, hồ sơ.', 'Nối các nơi bằng VPN site-to-site (IPsec / WireGuard trên router) – không mở cổng quản lý ra Internet.', 'Quét qua VPN có độ trễ cao: tăng thời gian chờ quét lên 1500–3000 ms.']],
        ['Kiểm tra thủ công qua VPN', 'Từ trụ sở, xác nhận đường tới chi nhánh đi qua đúng cổng VPN và độ trễ hợp lý:', { code: 'tracert -d 10.20.1.1\nping -n 20 10.20.1.10\nroute print' }, 'Linux:', { code: 'traceroute -n 10.20.1.1\nip route get 10.20.1.10' }, 'Nếu tracert dừng ở router trụ sở, phía chi nhánh thiếu route ngược về 10.20.0.0/24 hoặc tường lửa chặn ICMP.'],
        ['Làm nhanh bằng tNetKit: kiểm kê nhiều chi nhánh', { ol: ['Mỗi chi nhánh chạy một máy nhận (Kho thiết bị › Máy trạm (agent) › Cài đặt… › BẬT NHẬN), cổng mặc định 8770.', 'Trong Cài đặt… của máy nhận chi nhánh, điền Tên chi nhánh, Máy nhận trung tâm và mã của trung tâm.', 'Tạo bộ cài cho chi nhánh bằng Bộ cài agent… với đúng chi nhánh; cài im lặng bằng MSI hoặc đặt SITE trong GPO cho từng OU.', 'Máy nhận chi nhánh xử lý và cảnh báo tại chỗ, rồi chuyển tiếp mọi báo cáo lên trung tâm. Mất mạng thì giữ trong endpoints/outbox/, gửi lại mỗi phút.', 'Ở trung tâm: danh sách Máy trạm thấy mọi máy, lọc theo chi nhánh; --serve có trang /endpoints nhóm theo chi nhánh.'] }, { code: 'msiexec /i tNetKit-agent.msi /qn SERVER=10.20.1.5 TOKEN=<mã> SITE=CN1 INTERVAL=240\ntNetKit-cli --endpoints --site CN1' }, { tip: 'Nhiều chi nhánh (chuyển tiếp lên máy nhận trung tâm) là Pro. Bản miễn phí vẫn lưu báo cáo tại từng chi nhánh, chỉ không chuyển tiếp.' }],
        ['Vẽ VPN site-to-site và quản lý IP từng nơi', ['Sơ đồ mạng › Cấu trúc mạng: khai báo từng mạng (CIDR) với Tên (VD Trụ sở), Loại = Chi nhánh qua VPN site-to-site, Đi qua = router VPN trong LAN.', 'Đặt vai trò Cổng VPN cho router VPN (VD 192.168.1.254) → sơ đồ vẽ Internet → router chính → mạng nội bộ → cổng VPN ⇢ (VPN) → router trụ sở → 10.20.0.0/24. Bấm LƯU & VẼ LẠI.', 'Kho thiết bị › Địa chỉ IP › Thêm mạng… cho từng chi nhánh để theo dõi vùng DHCP, giữ chỗ, xung đột IP (từ mạng thứ hai là Pro).', 'In nhãn cáp với --site theo mã chi nhánh để nhãn ở mọi nơi theo cùng quy tắc.']],
      ],
      faq: [
        ['Chi nhánh mất kết nối VPN thì báo cáo có mất không?', 'Không. Máy nhận chi nhánh giữ báo cáo trong endpoints/outbox/ và gửi lại mỗi phút khi đường truyền có lại; cảnh báo tại chi nhánh vẫn chạy.'],
        ['Có cần mở cổng ra Internet cho máy nhận trung tâm không?', 'Không nên. Đặt máy nhận trong mạng nội bộ và để chi nhánh gửi qua VPN site-to-site; kênh có mã hóa ở tầng ứng dụng nhưng vẫn nên giữ trong VPN.'],
      ],
      cta: 'tNetKit có Máy trạm (agent) với máy nhận từng chi nhánh chuyển tiếp lên trung tâm (Pro), Cấu trúc mạng trên Sơ đồ mạng và Địa chỉ IP cho nhiều mạng (Pro).',
    },
    en: {
      slug: 'manage-network-multiple-branch-offices',
      name: 'Manage a multi-site network from one place',
      title: 'How to manage networks and PCs across multiple branch offices',
      desc: 'One inventory collector per branch relaying to head office, a SITE code, filtering by site, drawing site-to-site VPNs on the map and non-overlapping IP ranges.',
      lead: 'Once a company opens more branches, "which PC is where, how much disk is left, is it patched" gets hard to answer with a spreadsheet per site. The cleanest approach: each branch handles things locally, then rolls up to head office – and the links between sites are drawn correctly.',
      s: [
        ['Plan first: IP ranges and links', ['Give each site its own non-overlapping range – e.g. head office 10.20.0.0/24, branch 1 10.20.1.0/24, branch 2 10.20.2.0/24. Two sites both on 192.168.1.0/24 cannot be routed over a site-to-site VPN.', 'Choose short, fixed site codes: HQ, BR1, BR2… – shared by inventory, cable labels and documentation.', 'Connect sites with a site-to-site VPN (IPsec / WireGuard on the routers) – never expose management ports to the Internet.', 'Scanning over a high-latency VPN: raise the scan timeout to 1500–3000 ms.']],
        ['Manual checks over the VPN', 'From head office, confirm the path to a branch goes through the right VPN gateway with sensible latency:', { code: 'tracert -d 10.20.1.1\nping -n 20 10.20.1.10\nroute print' }, 'Linux:', { code: 'traceroute -n 10.20.1.1\nip route get 10.20.1.10' }, 'If tracert stops at the head office router, the branch side lacks a return route to 10.20.0.0/24 or a firewall blocks ICMP.'],
        ['The quick way with tNetKit: multi-site inventory', { ol: ['Run one collector per site (Inventory › Endpoints (agent) › Settings… › START RECEIVING), default port 8770.', 'In the branch collector Settings…, fill in Site name, Central collector and Central token.', 'Build the branch installer with Agent kit… and the right site; install silently via MSI or set SITE in GPO per OU.', 'The branch collector checks and alerts locally, then relays every report to the central one. While the link is down reports queue in endpoints/outbox/ and retry every minute.', 'At head office the Endpoints list shows every computer and filters by site; --serve adds an /endpoints page grouped by site.'] }, { code: 'msiexec /i tNetKit-agent.msi /qn SERVER=10.20.1.5 TOKEN=<token> SITE=BR1 INTERVAL=240\ntNetKit-cli --endpoints --site BR1' }, { tip: 'Multiple sites (relaying to a central collector) is Pro. The free edition still keeps reports at each branch, it just does not relay them.' }],
        ['Draw site-to-site VPNs and manage IPs per site', ['Network map › Network structure: declare each network (CIDR) with a Name (e.g. Head office), Type = Branch over site-to-site VPN, Via = the VPN router in the LAN.', 'Give the VPN router (e.g. 192.168.1.254) the VPN gateway role → the map shows Internet → main router → LAN → VPN gateway ⇢ (VPN) → head office router → 10.20.0.0/24. Press SAVE & REDRAW.', 'Inventory › IP addresses › Add network… per branch to track the DHCP scope, reservations and IP conflicts (from the second network on is Pro).', 'Print cable labels with --site set to the site code so every branch follows the same scheme.']],
      ],
      faq: [
        ['Are reports lost when a branch VPN goes down?', 'No. The branch collector keeps reports in endpoints/outbox/ and retries every minute until the link is back; local alerts keep working.'],
        ['Should the central collector be reachable from the Internet?', 'Better not. Keep it on the internal network and let branches send over the site-to-site VPN; reports are encrypted at the application layer, but stay inside the VPN anyway.'],
      ],
      cta: 'tNetKit has Endpoints (agent) with per-site collectors relaying to head office (Pro), Network structure on the Network map and IP addresses for multiple networks (Pro).',
    },
  },

  /* ───── Bảng điều khiển web trên điện thoại ───── */
  {
    id: 'web-dashboard-phone', topic: 'van-hanh', icon: 'smartphone', web: false, tool: null, rel: ['uptime-monitor', 'docker-nas', 'ai-assistant-mcp'],
    vi: {
      slug: 'xem-tinh-trang-mang-tren-dien-thoai',
      name: 'Xem tình trạng mạng trên điện thoại trong mạng LAN',
      title: 'Cách xem tình trạng mạng văn phòng trên điện thoại, máy khác',
      desc: 'Bật bảng điều khiển web chỉ xem bằng --serve: giám sát, cảnh báo, lần quét, sơ đồ mạng; mã truy cập khi mở cho máy khác và lý do không nên mở ra Internet.',
      lead: 'Bạn muốn liếc điện thoại là biết router, máy chủ, camera còn sống không – mà không phải mở laptop. Bảng điều khiển web của tNetKit là một trang chỉ xem chạy ngay trong mạng nội bộ, không cần cài thêm gì trên điện thoại.',
      s: [
        ['Bảng điều khiển web hiện gì?', ['Giám sát (Uptime): mục nào Hoạt động / Mất kết nối, độ trễ gần đây.', 'Cảnh báo gần đây: thiết bị lạ, MAC router đổi, mục giám sát mất kết nối…', 'Lần quét gần nhất và sơ đồ mạng.', 'Trang /endpoints: máy trạm gửi kiểm kê, nhóm theo chi nhánh; /api/endpoints trả JSON.', 'Chỉ xem: không có nút quét, xóa hay đổi cấu hình – lộ trang cũng không ai điều khiển được mạng từ đó.']],
        ['Bật trên máy chủ hoặc máy luôn mở', 'Mặc định trang chỉ nghe 127.0.0.1 (chính máy đó) ở cổng 8765:', { code: 'tNetKit-cli --serve\n:: mở http://127.0.0.1:8765' }, 'Ghép với chạy nền để vừa quét định kỳ, giám sát, vừa có bảng điều khiển (chạy như dịch vụ Task Scheduler / systemd):', { code: 'tNetKit-cli --agent --serve --target 192.168.1.0/24 --every 60' }, 'Cổng và mã truy cập cũng xem / đổi ở Cài đặt › Trợ lý AI (MCP).'],
        ['Mở cho điện thoại và máy khác trong mạng', { ol: ['Tạo mã truy cập: Cài đặt › Trợ lý AI (MCP) › Tạo mã mới, hoặc in mã bằng --serve-token.', 'Chạy với địa chỉ nghe không phải 127.0.0.1 – khi đó mã truy cập là bắt buộc.', 'Cho phép cổng 8765 trên tường lửa Windows chỉ cho mạng Riêng tư / Domain.', 'Trên điện thoại (đang dùng Wi-Fi văn phòng) mở http://192.168.1.10:8765/?token=<mã> một lần; lần sau mở http://192.168.1.10:8765.'] }, { code: 'tNetKit-cli --serve-token\ntNetKit-cli --serve --bind 0.0.0.0 --port 8765\nnetsh advfirewall firewall add rule name="tNetKit web" dir=in action=allow protocol=TCP localport=8765 profile=private,domain' }, { tip: 'Bảng điều khiển web cho máy khác trong mạng (--serve --bind) là Pro. Bản miễn phí xem được trên chính máy đó (127.0.0.1).' }],
        ['Không mở ra Internet – xem từ xa bằng VPN', 'Đừng chuyển tiếp cổng 8765 trên router ra Internet: trang dùng HTTP thường, mã truy cập đi trên đường truyền không mã hóa, và lộ cả danh sách thiết bị nội bộ cho người dò cổng. Muốn xem khi ở ngoài văn phòng, kết nối VPN về văn phòng trước (VPN trên router, WireGuard…), rồi mở địa chỉ nội bộ như bình thường.', 'Kiểm tra lại từ bên ngoài: Cổng mở trên bản web tNetKit kiểm tra IP công cộng của chính bạn – 8765 phải ở trạng thái đóng. Nghi lộ mã thì Tạo mã mới; mã cũ hết hiệu lực.'],
      ],
      faq: [
        ['Có app điện thoại riêng không?', 'Không cần. Bảng điều khiển là trang web, mở bằng trình duyệt điện thoại trong cùng mạng Wi-Fi; có thể thêm vào màn hình chính như lối tắt.'],
        ['Vì sao mở từ điện thoại báo không kết nối được?', 'Thường do --serve còn nghe 127.0.0.1, tường lửa chặn cổng 8765, hoặc điện thoại đang ở mạng Wi-Fi khách bị cách ly với LAN. Kiểm tra lần lượt ba điểm đó.'],
      ],
      cta: 'tNetKit có Bảng điều khiển web chỉ xem (--serve, mã truy cập), Giám sát › Uptime, cảnh báo và trang /endpoints cho máy trạm.',
    },
    en: {
      slug: 'view-network-status-on-phone-web-dashboard',
      name: 'View network status on your phone over the LAN',
      title: 'How to view your office network status on a phone or other PC',
      desc: 'Turn on the read-only web dashboard with --serve: monitors, alerts, latest scan, network map; an access token for other hosts and why never to expose it online.',
      lead: 'You want a glance at your phone to tell you whether the router, server and cameras are up – without opening a laptop. The tNetKit web dashboard is a read-only page served on the local network, with nothing to install on the phone.',
      s: [
        ['What does the web dashboard show?', ['Monitors (Uptime): which targets are Up / Down, recent latency.', 'Recent alerts: unknown devices, router MAC changes, monitors going down…', 'The latest scan and the network map.', 'The /endpoints page: endpoints sending inventory, grouped by site; /api/endpoints returns JSON.', 'Read-only: no scan, delete or settings buttons – even if the page leaks, nobody can control the network from it.']],
        ['Turn it on on a server or always-on PC', 'By default the page listens on 127.0.0.1 (that computer only), port 8765:', { code: 'tNetKit-cli --serve\n# open http://127.0.0.1:8765' }, 'Combine with background mode for scheduled scans, monitoring and the dashboard (run as a Task Scheduler / systemd service):', { code: 'tNetKit-cli --agent --serve --target 192.168.1.0/24 --every 60' }, 'The port and access token are also in Settings › AI assistant (MCP).'],
        ['Open it to phones and other hosts on the LAN', { ol: ['Create an access token: Settings › AI assistant (MCP) › New token, or print it with --serve-token.', 'Run with a listen address other than 127.0.0.1 – the access token is then mandatory.', 'Allow port 8765 in Windows Firewall for Private / Domain networks only.', 'On the phone (on the office Wi-Fi) open http://192.168.1.10:8765/?token=<token> once; afterwards http://192.168.1.10:8765 is enough.'] }, { code: 'tNetKit-cli --serve-token\ntNetKit-cli --serve --bind 0.0.0.0 --port 8765\nnetsh advfirewall firewall add rule name="tNetKit web" dir=in action=allow protocol=TCP localport=8765 profile=private,domain' }, { tip: 'The web dashboard for other hosts on the network (--serve --bind) is Pro. The free edition views it on the same computer (127.0.0.1).' }],
        ['Never expose it to the Internet – use a VPN', 'Do not forward port 8765 on the router: the page is plain HTTP, so the token travels unencrypted, and your internal device list is exposed to anyone scanning ports. To check from outside the office, connect a VPN back to the office first (router VPN, WireGuard…), then open the internal address as usual.', 'Verify from outside: Open ports in the tNetKit web edition tests your own public IP – 8765 must be closed. If you suspect the token leaked, create a new one; the old one stops working.'],
      ],
      faq: [
        ['Is there a separate phone app?', 'Not needed. The dashboard is a web page opened in the phone browser on the same Wi-Fi; you can add it to the home screen as a shortcut.'],
        ['Why does my phone say it cannot connect?', 'Usually --serve is still listening on 127.0.0.1, the firewall blocks port 8765, or the phone is on a guest Wi-Fi isolated from the LAN. Check those three in turn.'],
      ],
      cta: 'tNetKit has the read-only Web dashboard (--serve, access token), Monitoring › Uptime, alerts and the /endpoints page for endpoints.',
    },
  },

  /* ───── Checklist mạng văn phòng nhỏ ───── */
  {
    id: 'small-office-network-checklist', topic: 'van-hanh', icon: 'list-checks', web: false, tool: null, rel: ['handover-doc', 'ipam-plan', 'security-audit'],
    vi: {
      slug: 'danh-sach-kiem-tra-mang-van-phong-nho',
      name: 'Danh sách kiểm tra mạng văn phòng nhỏ 10–50 máy',
      title: 'Danh sách kiểm tra mạng văn phòng nhỏ (10–50 máy) cần có gì?',
      desc: 'Checklist 10 mục cho mạng văn phòng nhỏ: sơ đồ, dải IP & DHCP, IP tĩnh, Wi-Fi khách, sao lưu cấu hình, hạn tên miền, giám sát, bảo mật và hồ sơ bàn giao.',
      lead: 'Văn phòng 10–50 máy thường không có người IT toàn thời gian, nên mạng chạy ổn là nhờ vài việc được làm một lần cho đúng và kiểm tra lại định kỳ. Danh sách dưới đây đi từ nền tảng tới vận hành – mỗi mục kèm cách tự kiểm và tính năng tNetKit tương ứng.',
      s: [
        ['Nền tảng: biết mình có gì', { ol: ['Danh sách thiết bị: quét toàn dải, đặt tên, duyệt thiết bị quen – mọi thiết bị lạ sau đó đều đáng xem. (Quét mạng, Kho thiết bị)', 'Sơ đồ mạng: Internet → router → switch → Wi-Fi → thiết bị, đúng thực tế, có cả VPN / NAT kép nếu có. (Sơ đồ mạng › Cấu trúc mạng)', 'Dải IP & DHCP: một dải /24 đủ 254 địa chỉ; vùng DHCP VD .100–.200, phần còn lại cho IP tĩnh. (Kho thiết bị › Địa chỉ IP › Vùng DHCP…)', 'IP tĩnh / đặt trước DHCP cho máy in, camera, NAS, máy chủ – ngoài vùng DHCP, ghi lại để không trùng. (Địa chỉ IP › Giữ chỗ…, TÌM IP TRỐNG)', 'Nhãn cáp và nhãn thiết bị ở tủ mạng. (In nhãn)'] }],
        ['An toàn: chặn rủi ro phổ biến', { ol: ['Wi-Fi khách tách riêng, bật cách ly khách (client / AP isolation) trên router, mật khẩu WPA2/WPA3 riêng. Phát thẻ Wi-Fi có QR thay vì đọc mật khẩu Wi-Fi nội bộ. (Máy này › Wi-Fi › Đã lưu › In thẻ Wi-Fi…; Cấu trúc mạng loại Mạng khách)', 'Đổi mật khẩu quản trị mặc định, tắt quản trị router từ Internet, tắt UPnP nếu không cần.', 'Kiểm tra bảo mật chỉ đọc mỗi quý: Telnet / FTP, RDP / SMB lộ, chứng chỉ cũ. (Thẻ Bảo mật › KIỂM TRA AN TOÀN)', 'Từ bên ngoài, xem cổng nào đang mở trên IP công cộng. (Cổng mở trên bản web tNetKit)'] }],
        ['Vận hành: phát hiện sớm, phục hồi nhanh', { ol: ['Sao lưu cấu hình router / switch / tường lửa sau mỗi lần sửa; giữ phiên bản để so sánh. (Kho thiết bị › Sao lưu cấu hình)', 'Hạn tên miền, chứng chỉ TLS, bảo hành thiết bị, thuê bao Internet – nhắc trước 30 ngày. (Giám sát › Hạn dùng, Xuất lịch .ics)', 'Giám sát Uptime router, máy chủ, camera, trang nội bộ; gửi cảnh báo Telegram / email (Pro). (Giám sát › Uptime)', 'Quét định kỳ để bắt thiết bị lạ, đổi cổng mở (quét định kỳ tự động là Pro). (Cài đặt › Cảnh báo & lịch quét)', 'Hồ sơ bàn giao: sơ đồ, IP, switch, Wi-Fi, bảng thông tin nhà mạng – không ghi mật khẩu, mật khẩu để trong trình quản lý mật khẩu. (Xuất báo cáo › Hồ sơ mạng bàn giao, Pro)'] }],
        ['Tự kiểm tra nhanh bằng lệnh', 'Vài lệnh Windows giúp kiểm từng mục mà không cần công cụ:', { code: 'ipconfig /all\narp -a\nnslookup example.com\ntracert -d 8.8.8.8\nnetsh wlan show interfaces' }, 'Linux:', { code: 'ip addr; ip route\nip neigh\ndig example.com +short\nnmcli dev wifi list' }, 'Trên tNetKit, phần lớn có sẵn dưới dạng lệnh để chạy theo lịch:', { code: 'tNetKit-cli --scan 192.168.1.0/24 --html bao-cao.html\ntNetKit-cli --ip-plan 192.168.1.0/24\ntNetKit-cli --expiry --check --warn 30\ntNetKit-cli --monitor check' }],
        ['Lịch kiểm tra gợi ý', ['Hằng ngày (tự động): giám sát Uptime, cảnh báo thiết bị lạ.', 'Hằng tháng: xem thiết bị chưa duyệt, xung đột IP, phiên bản cấu hình mới, mục sắp hết hạn.', 'Hằng quý: kiểm tra bảo mật, kiểm tra cổng mở từ Internet, đổi mật khẩu Wi-Fi khách.', 'Khi đổi người phụ trách: xuất hồ sơ bàn giao, kiểm tra lại toàn bộ danh sách.'], { tip: 'In danh sách này ra, đánh dấu từng mục và kẹp vào hồ sơ mạng – lần kiểm sau chỉ cần dò những mục đã thay đổi.' }],
      ],
      faq: [
        ['Văn phòng 20 máy có cần VLAN không?', 'Không bắt buộc. Tối thiểu nên tách Wi-Fi khách khỏi mạng nội bộ; camera / IoT nhiều thì tách thêm một mạng riêng nếu router hỗ trợ.'],
        ['Bao lâu nên kiểm tra mạng một lần?', 'Giám sát và cảnh báo chạy liên tục; rà danh sách thiết bị, IP và cấu hình hằng tháng; kiểm tra bảo mật và cổng mở từ Internet hằng quý.'],
      ],
      cta: 'tNetKit có Quét mạng, Kho thiết bị, Sơ đồ mạng, Địa chỉ IP, In nhãn, kiểm tra Bảo mật, Sao lưu cấu hình, Giám sát › Uptime và Hạn dùng, Hồ sơ mạng bàn giao (Pro).',
    },
    en: {
      slug: 'small-office-network-checklist',
      name: 'Small office network checklist (10–50 PCs)',
      title: 'Small office network checklist (10–50 PCs): what you need',
      desc: 'A 10-point checklist for small office networks: map, IP range & DHCP, static IPs, guest Wi-Fi, config backups, domain expiry, monitoring, security and handover.',
      lead: 'Offices with 10–50 PCs rarely have a full-time IT person, so a stable network comes from a few things done right once and rechecked regularly. This list goes from foundations to operations – each item with a way to check it yourself and the matching tNetKit feature.',
      s: [
        ['Foundations: know what you have', { ol: ['Device list: scan the whole range, name and approve known devices – every unknown device after that deserves a look. (Scan, Inventory)', 'Network map: Internet → router → switches → Wi-Fi → devices, matching reality, including VPN / double NAT if any. (Network map › Network structure)', 'IP range & DHCP: a /24 gives 254 addresses; a DHCP scope such as .100–.200, the rest for static IPs. (Inventory › IP addresses › DHCP scope…)', 'Static IPs / DHCP reservations for printers, cameras, NAS, servers – outside the DHCP scope and recorded to avoid conflicts. (IP addresses › Reserve…, FIND FREE IP)', 'Cable and device labels in the rack. (Print labels)'] }],
        ['Security: block the common risks', { ol: ['Separate guest Wi-Fi with client / AP isolation on the router and its own WPA2/WPA3 password. Hand out a QR Wi-Fi card instead of reading out the internal password. (This computer › Wi-Fi › Saved › Print Wi-Fi card…; Network structure type Guest network)', 'Change default admin passwords, disable router admin from the Internet, turn off UPnP if not needed.', 'Run a read-only security check every quarter: Telnet / FTP, exposed RDP / SMB, old certificates. (Security tab › SECURITY CHECK)', 'From outside, see which ports are open on your public IP. (Open ports in the tNetKit web edition)'] }],
        ['Operations: detect early, recover fast', { ol: ['Back up router / switch / firewall configs after every change; keep versions to compare. (Device inventory › Config backup)', 'Domain names, TLS certificates, device warranties, Internet contracts – reminders 30 days ahead. (Monitoring › Expiry, .ics export)', 'Uptime monitoring for the router, servers, cameras, intranet; Telegram / email alerts (Pro). (Monitoring › Uptime)', 'Scheduled scans to catch unknown devices and changed open ports (scheduled automatic scans are Pro). (Settings › Alerts & scheduled scans)', 'Handover documentation: map, IPs, switches, Wi-Fi, ISP details – no passwords, those live in a password manager. (Export report › Network handover pack, Pro)'] }],
        ['Quick self-checks from the command line', 'A few Windows commands check each item without any tool:', { code: 'ipconfig /all\narp -a\nnslookup example.com\ntracert -d 8.8.8.8\nnetsh wlan show interfaces' }, 'Linux:', { code: 'ip addr; ip route\nip neigh\ndig example.com +short\nnmcli dev wifi list' }, 'In tNetKit most of it is available as commands you can schedule:', { code: 'tNetKit-cli --scan 192.168.1.0/24 --html report.html\ntNetKit-cli --ip-plan 192.168.1.0/24\ntNetKit-cli --expiry --check --warn 30\ntNetKit-cli --monitor check' }],
        ['Suggested schedule', ['Daily (automatic): Uptime monitoring, unknown device alerts.', 'Monthly: review unapproved devices, IP conflicts, new config versions, items about to expire.', 'Quarterly: security check, open-port test from the Internet, rotate the guest Wi-Fi password.', 'When the person in charge changes: export the handover pack and run the whole list again.'], { tip: 'Print this list, tick each item and file it with the network documentation – next time you only need to recheck what changed.' }],
      ],
      faq: [
        ['Does a 20-PC office need VLANs?', 'Not necessarily. At minimum separate guest Wi-Fi from the internal network; with many cameras / IoT devices, add a separate network if the router supports it.'],
        ['How often should I check the network?', 'Monitoring and alerts run continuously; review devices, IPs and configs monthly; run the security check and an open-port test from the Internet quarterly.'],
      ],
      cta: 'tNetKit has Scan, Inventory, Network map, IP addresses, Print labels, Security check, Config backup, Monitoring › Uptime and Expiry, and the Network handover pack (Pro).',
    },
  },
];
