// tNetKit web – trang chính (vi: "/", en: "/en"). Dựng sẵn trên Worker; công cụ chạy trên trình duyệt (/app.js, /mapedit.js)
// và qua API của Worker (/api/v1/… – src/api.js). Chữ giao diện trong T – chữ của app.js nằm ở T[lang].app, truyền qua
// <script type="application/json" id="cfg"> (CSP không cho script nội tuyến).
import { ic } from './icons.js';
import { ARTICLES, TOPICS, ART_UI, artPath, topicPath, homeGuidesHtml } from './articles.js';

export const INTRO_URL = 'https://tinsoftware.net/app/tnetkit';
export const INTRO_URL_EN = 'https://tinsoftware.net/en/app/tnetkit';
export const SITE = 'https://tnetkit.tinsoftware.net';
export const VERSION = '0.1.0';
// mọi gọi ra ngoài đi qua Worker (connect-src 'self'); ảnh blob: để xuất PNG sơ đồ; style nội tuyến cho thanh % / vị trí
export const CSP = "default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; font-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; object-src 'none'";
export const TOOLS = ['subnet', 'mac', 'map', 'ip', 'dns', 'mail', 'web', 'whois', 'ports', 'lan'];
export const TOOL_ICONS = { subnet: 'calculator', mac: 'fingerprint', map: 'network', ip: 'globe', dns: 'scan-search', mail: 'mail-check', web: 'shield-half', whois: 'landmark', ports: 'radar', lan: 'house-wifi' };

export const T = {
  vi: {
    lang: 'vi',
    title: 'tNetKit • Bộ công cụ mạng trên trình duyệt: subnet, MAC, sơ đồ mạng, DNS, WHOIS, kiểm tra cổng',
    desc: 'Công cụ mạng miễn phí cho IT: máy tính subnet IPv4/IPv6, tra nhà sản xuất theo MAC, tự vẽ sơ đồ mạng (xuất PNG/SVG/JSON), IP của tôi, tra DNS, kiểm tra tiêu đề bảo mật web, WHOIS (RDAP), kiểm tra cổng mở ra Internet. Quét cả mạng LAN: dùng bản máy tính tNetKit.',
    sub: 'Bản web',
    h1: 'Bộ công cụ mạng ngay trên trình duyệt',
    lead: 'Tính subnet, tra MAC, vẽ sơ đồ mạng, tra DNS / WHOIS, kiểm tra web và cổng mở của chính bạn – không cần cài đặt. Quét cả mạng nội bộ: dùng bản máy tính.',
    langBtn: 'English',
    guides: 'Blog – hướng dẫn mạng',
    theme: 'Sáng / tối',
    about: 'Giới thiệu tNetKit',
    toolsNav: 'Công cụ',
    tools: {
      subnet: ['Máy tính subnet', 'Địa chỉ mạng, broadcast, dải máy, mặt nạ, wildcard, chia mạng con – IPv4 & IPv6. Tính ngay trên trình duyệt.'],
      mac: ['Tra MAC', 'Tra nhà sản xuất theo địa chỉ MAC (dữ liệu IEEE), nhận ra MAC ngẫu nhiên và multicast. Tra ngay trên trình duyệt.'],
      map: ['Sơ đồ mạng', 'Tự vẽ sơ đồ mạng kéo thả: router, switch, Wi-Fi, máy chủ, camera… Xuất PNG / SVG / JSON, in. Lưu trên trình duyệt này.'],
      ip: ['IP của tôi', 'Địa chỉ IP công cộng, IPv4 / IPv6, nhà mạng (ASN), quốc gia / thành phố (ước lượng). Không lưu lại.'],
      dns: ['Tra DNS', 'A, AAAA, MX, TXT, NS, CNAME, SOA, SRV, CAA, PTR – nhập IP để tra ngược. Tra qua DNS mã hoá (DNS-over-HTTPS).'],
      mail: ['Email tên miền', 'Kiểm tra MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI theo RFC – điểm A–F và bản ghi gợi ý để sửa. Nhập tên miền hoặc địa chỉ email.'],
      web: ['Kiểm tra web', 'Theo từng bước chuyển hướng, mã trả lời, thời gian, tiêu đề bảo mật còn thiếu và chấm điểm A–F.'],
      whois: ['WHOIS', 'Chủ sở hữu, nhà đăng ký, ngày đăng ký / hết hạn, máy chủ tên của tên miền; dải IP, số AS – qua RDAP.'],
      ports: ['Cổng mở', 'Kiểm tra từ Internet xem IP công cộng của chính bạn đang mở cổng nào (RDP, SMB, CSDL…). Chỉ kiểm tra IP của chính bạn.'],
      lan: ['Mạng nội bộ (qua app)', 'Quét mạng LAN của bạn bằng app tNetKit trên máy, qua extension tKit tinsoftware: IP, tên, MAC, nhà sản xuất, loại, cổng mở. Kết quả chỉ hiện trong trình duyệt.'],
    },
    deskH: 'Cần nhiều hơn? Dùng bản máy tính',
    desk: [
      'Quét cả mạng LAN: mọi thiết bị, IP, MAC, nhà sản xuất, tên máy, cổng mở – không cần Npcap, không cần quyền quản trị',
      'Kho thiết bị, so sánh thay đổi, cảnh báo thiết bị lạ qua Telegram / email, giám sát uptime, lịch quét',
      'Kiểm tra an toàn chỉ đọc, ping, traceroute / MTR, SSL/TLS đầy đủ (chứng chỉ, hạn dùng), Wake-on-LAN, SNMP, sơ đồ mạng tự vẽ từ kết quả quét',
      'MCP cho trợ lý AI, bảng điều khiển web, dòng lệnh cho quét định kỳ',
    ],
    deskBtn: 'TẢI BẢN MÁY TÍNH',
    deskNote: 'Windows · portable, không cần cài đặt',
    keywords: 'máy tính subnet, chia mạng con, tính subnet ipv4, ipv6, tra mac, tra nhà sản xuất mac, vẽ sơ đồ mạng, sơ đồ mạng lan, ip của tôi, tra dns, kiểm tra dns, kiểm tra spf, kiểm tra dkim, kiểm tra dmarc, mta-sts, whois tên miền, rdap, kiểm tra cổng mở, kiểm tra port, kiểm tra tiêu đề bảo mật, tNetKit',
    plat: 'Có trên', platNote: 'Bản máy tính Windows · macOS · Linux và bản web',
    faqH: 'Hỏi đáp',
    faq: [
      ['Bản web tNetKit có quét được mạng LAN của tôi không?', 'Tự trình duyệt thì không – trình duyệt không được phép dò các máy trong mạng nội bộ. Công cụ Mạng nội bộ (qua app) nhờ app tNetKit trên máy bạn quét giúp qua extension tKit tinsoftware (lần đầu extension hỏi bạn có cho phép không; chỉ dải nội bộ, kết quả chỉ hiện trong trình duyệt). Kho thiết bị, lịch sử và cảnh báo thiết bị lạ có trong bản máy tính tNetKit – chạy ngay, không cần Npcap hay quyền quản trị.'],
      ['Làm sao vẽ sơ đồ mạng?', 'Mở thẻ Sơ đồ mạng, bấm loại thiết bị để thêm nút, kéo để di chuyển, chọn chế độ Nối dây rồi bấm lần lượt hai nút. Bấm Tự sắp xếp để xếp dạng cây Internet → router → switch → thiết bị. Xuất PNG, SVG, JSON hoặc in; sơ đồ tự lưu trên trình duyệt này, không gửi lên máy chủ.'],
      ['Mở sơ đồ từ bản máy tính được không?', 'Được. Bản web và bản máy tính dùng chung định dạng JSON (app "tNetKit", kind "netmap"). Bấm Nhập JSON để mở sơ đồ xuất từ bản máy tính; sơ đồ thiếu toạ độ sẽ được tự sắp xếp.'],
      ['Vì sao kiểm tra cổng chỉ cho IP của chính tôi?', 'Quét cổng máy của người khác khi chưa được phép có thể vi phạm pháp luật. Công cụ này chỉ kết nối tới IP công cộng mà bạn đang dùng để vào trang (có giới hạn số lần kiểm tra). Quét thiết bị trong mạng bạn quản lý: dùng bản máy tính.'],
      ['Tra MAC lấy dữ liệu từ đâu? MAC ngẫu nhiên là gì?', 'Dữ liệu nhà sản xuất lấy từ danh bạ OUI của IEEE qua gói oui-data (giấy phép BSD-2-Clause), tải về trình duyệt và tra tại chỗ. MAC có bit "quản lý cục bộ" thường là MAC ngẫu nhiên của điện thoại / máy tính (chế độ riêng tư Wi-Fi) nên không có nhà sản xuất.'],
      ['Điểm A–F của Kiểm tra web tính thế nào?', 'Dựa trên trang cuối cùng sau chuyển hướng: có HTTPS, HSTS, Content-Security-Policy, X-Content-Type-Options, chống nhúng khung (X-Frame-Options / frame-ancestors), Referrer-Policy, Permissions-Policy. Không có HTTPS thì tối đa hạng F. Bản web không đọc được chứng chỉ – kiểm tra SSL/TLS đầy đủ có ở bản máy tính.'],
      ['Trang có lưu tên miền, IP tôi tra không?', 'Không. Tên miền, IP bạn nhập chỉ dùng để trả kết quả ngay lúc đó – không ghi lại, không dùng vào việc khác. Subnet, tra MAC và sơ đồ mạng tính ngay trên trình duyệt của bạn, không gửi đi đâu.'],
      ['Có mất phí không?', 'Bản web miễn phí. Bản máy tính có bản miễn phí đầy đủ chức năng cơ bản.'],
    ],
    privacy: 'Chính sách riêng tư',
    terms: 'Điều khoản',
    credit: 'Dữ liệu MAC: IEEE OUI qua oui-data (BSD-2-Clause) · Biểu tượng: Lucide (ISC)',
    noStore: 'Subnet, tra MAC và sơ đồ mạng chạy trên trình duyệt của bạn. Tên miền, IP bạn tra ở DNS, WHOIS, kiểm tra web / cổng không được lưu lại.',
    app: {
      run: 'TÍNH', go: 'TRA', check: 'KIỂM TRA', copy: 'Chép', copied: 'Đã chép', share: 'Chép liên kết', loading: 'Đang xử lý…', none: 'Không có dữ liệu.',
      ms: 'Thời gian', yes: 'Có', no: 'Không',
      err: {
        input: 'Dữ liệu nhập chưa đúng.', blocked: 'Không kiểm tra địa chỉ nội bộ / localhost / mạng riêng – chỉ địa chỉ công cộng trên Internet.',
        timeout: 'Hết thời gian chờ (8 giây).', upstream: 'Máy chủ nguồn không trả lời hoặc trả lỗi – thử lại sau.', rate: 'Bạn thao tác quá nhanh – thử lại sau {s} giây.',
        noip: 'Không xác định được IP công cộng của bạn.', private: 'IP của bạn là địa chỉ nội bộ – không kiểm tra từ Internet được.',
        forbidden: 'Yêu cầu không được phép.', nodata: 'Không tìm thấy dữ liệu đăng ký.', network: 'Không kết nối được máy chủ – kiểm tra mạng.', notfound: 'Không tìm thấy.', method: 'Phương thức không hỗ trợ.',
      },
      // subnet
      v4: 'IPv4', v6: 'IPv6', sIn: 'IP / CIDR hoặc IP + mặt nạ', sPh4: 'VD: 192.168.1.10/24 hoặc 192.168.1.10 255.255.255.0', sPh6: 'VD: 2001:db8::1/64',
      sGuess4: 'Chưa nhập mặt nạ – đang coi là /24.', sGuess6: 'Chưa nhập prefix – đang coi là /64.',
      sErrIp: 'Địa chỉ IP chưa đúng.', sErrMask: 'Mặt nạ / prefix chưa đúng (mặt nạ phải liên tục, prefix 0–32).', sErrMask6: 'Prefix IPv6 phải từ 0 tới 128.',
      sAddr: 'Địa chỉ', sNet: 'Địa chỉ mạng', sBc: 'Broadcast', sFirst: 'Máy đầu', sLast: 'Máy cuối', sHosts: 'Số máy dùng được', sTotal: 'Tổng địa chỉ',
      sMask: 'Mặt nạ', sWild: 'Wildcard', sCidr: 'CIDR', sClass: 'Lớp (cũ)', sKind: 'Loại địa chỉ', sBin: 'Nhị phân (IP / mặt nạ)', sHex: 'Hex', sPtr: 'Tên tra ngược',
      sSplit: 'Chia thành mạng con', sNewP: 'Prefix mới', sSplitRes: '{n} mạng con /{p} · mỗi mạng {h} máy', sSplitMax: 'Hiện 256 mạng đầu.',
      sColNet: 'Mạng', sColRange: 'Dải máy', sColBc: 'Broadcast', sColHosts: 'Số máy',
      sFull: 'Dạng đầy đủ', sShort: 'Dạng rút gọn', sPrefix: 'Prefix', sNet6: 'Mạng', sLast6: 'Địa chỉ cuối', sCount: 'Số địa chỉ', sMaskRef: 'Bảng mặt nạ thường dùng',
      kinds: { public: 'Công cộng', this: 'Mạng này (0/8)', private: 'Nội bộ (RFC 1918)', cgnat: 'CGNAT của nhà mạng (100.64/10)', loopback: 'Loopback', linklocal: 'Link-local (APIPA)',
        reserved: 'Dành riêng', doc: 'Dành cho tài liệu', bench: 'Đo kiểm (198.18/15)', multicast: 'Multicast', mapped: 'IPv4 ánh xạ (::ffff)', nat64: 'NAT64', ula: 'Nội bộ IPv6 (ULA)', '6to4': '6to4', teredo: 'Teredo' },
      // MAC
      mIn: 'Một hoặc nhiều MAC (mỗi dòng một địa chỉ)', mPh: 'VD: 00:1A:2B:3C:4D:5E\n001a.2b3c.4d5f\nDA-A1-19-00-00-01', mLoad: 'Đang tải dữ liệu nhà sản xuất (~0,5 MB)…', mLoadErr: 'Không tải được dữ liệu nhà sản xuất.',
      mBad: 'Không phải địa chỉ MAC', mUnknown: 'Không rõ (chưa đăng ký với IEEE)', mRandom: 'MAC ngẫu nhiên / quản lý cục bộ – thường do điện thoại, máy tính bật chế độ riêng tư Wi-Fi, máy ảo hoặc thiết bị tự đặt',
      mMulti: 'Địa chỉ multicast (nhóm)', mBcast: 'Broadcast – gửi cho mọi máy', mOuiOnly: 'Chỉ có phần OUI (3 byte đầu)',
      mColMac: 'MAC', mColVendor: 'Nhà sản xuất', mColNote: 'Ghi chú', mFormats: 'Định dạng', mCount: '{n} địa chỉ',
      // IP
      iIp: 'IP công cộng', iVer: 'Phiên bản', iAsn: 'Nhà mạng (ASN)', iLoc: 'Vị trí (ước lượng)', iTz: 'Múi giờ', iProto: 'Giao thức',
      iNote: 'Vị trí ước lượng theo IP – có thể lệch tỉnh / thành. Trang không lưu IP của bạn.', iCheckPorts: 'Kiểm tra cổng mở của IP này', iWhois: 'WHOIS của IP này',
      // DNS
      lIn: 'Tên miền hoặc địa chỉ email', lPh: 'VD: example.com hoặc ban@example.com', lSel: 'Selector DKIM (nếu biết)', lSelPh: 'VD: google, selector1',
      lScore: 'Điểm', lGrade: 'Hạng', lArea: 'Mục', lLevel: 'Mức', lResult: 'Kết quả', lFix: 'Cách sửa', lRecords: 'Bản ghi đã đọc', lLookups: '{n} lần tra DNS',
      lNote: 'Chỉ đọc bản ghi DNS công khai (DNS-over-HTTPS) và tải chính sách MTA-STS qua HTTPS – không gửi thư. Selector DKIM: tiêu đề DKIM-Signature (thẻ s=) của một thư đã gửi. Kiểm tra định kỳ, cảnh báo: dùng bản máy tính.',
      dIn: 'Tên miền hoặc IP', dPh: 'VD: example.com', dType: 'Loại', dStatus: 'Trạng thái', dAns: 'Kết quả', dAuth: 'Vùng quản lý (authority)', dNone: 'Không có bản ghi {t}.',
      dColName: 'Tên', dColType: 'Loại', dColTtl: 'TTL', dColData: 'Dữ liệu', dAd: 'DNSSEC đã xác thực', dRev: 'Tra ngược (PTR) cho IP',
      // web
      wIn: 'Địa chỉ trang web', wPh: 'VD: https://example.com', wHops: 'Các bước chuyển hướng', wFinal: 'Trang cuối', wStatus: 'Mã trả lời', wScore: 'Điểm bảo mật tiêu đề', wHeaders: 'Tiêu đề HTTP (trang cuối)',
      wBlockedHop: 'Dừng: một bước chuyển hướng trỏ tới địa chỉ nội bộ / không được phép.', wTooMany: 'Quá 8 lần chuyển hướng.',
      wCert: 'HTTPS hoạt động (kết nối mã hoá thành công). Bản web không đọc được chi tiết chứng chỉ – xem hạn dùng, chuỗi chứng chỉ, phiên bản TLS: dùng bản máy tính.',
      wNoHttps: 'Trang không dùng HTTPS – dữ liệu đi không mã hoá.', wPorts: 'Chỉ cổng 80, 443, 8080, 8443.',
      checks: { https: ['HTTPS', 'Dùng kết nối mã hoá'], hsts: ['HSTS', 'Strict-Transport-Security – buộc trình duyệt luôn dùng HTTPS (max-age ≥ 6 tháng)'],
        csp: ['CSP', 'Content-Security-Policy – hạn chế nguồn script, giảm rủi ro XSS'], xcto: ['X-Content-Type-Options', 'nosniff – chặn đoán sai loại nội dung'],
        frame: ['Chống nhúng khung', 'X-Frame-Options hoặc CSP frame-ancestors – chống clickjacking'], referrer: ['Referrer-Policy', 'Hạn chế lộ địa chỉ trang khi bấm liên kết ra ngoài'],
        permissions: ['Permissions-Policy', 'Tắt các quyền không dùng (camera, micro, vị trí…)'], upgrade: ['HTTP → HTTPS', 'Bản http:// tự chuyển sang https://'] },
      // whois
      hIn: 'Tên miền, IP hoặc số AS', hPh: 'VD: example.com · 192.0.2.1 · AS13335', hName: 'Tên', hHandle: 'Mã', hStatus: 'Trạng thái', hReg: 'Ngày đăng ký', hChg: 'Cập nhật', hExp: 'Hết hạn',
      hRegistrant: 'Chủ sở hữu', hRegistrar: 'Nhà đăng ký', hNs: 'Máy chủ tên', hDnssec: 'DNSSEC', hRange: 'Dải', hCidr: 'CIDR', hType: 'Loại', hCountry: 'Quốc gia', hParent: 'Thuộc',
      hSource: 'Nguồn RDAP', hHidden: '(ẩn / bảo vệ thông tin)', hDays: 'còn {n} ngày', hExpired: 'đã hết hạn',
      hVnNote: 'Tên miền .vn: VNNIC chưa cung cấp RDAP công khai – tra tại whois.inet.vn hoặc vnnic.vn.',
      // ports
      pOnly: 'Chỉ kiểm tra IP công cộng của chính bạn – không nhập được IP khác.', pYourIp: 'IP của bạn', pPick: 'Chọn cổng', pAll: 'Chọn tất cả', pNone: 'Bỏ chọn', pCustom: 'Thêm 1 cổng (tuỳ chọn)',
      pRun: 'KIỂM TRA CỔNG', pLimit: 'Tối đa 5 lần / 10 phút. Mỗi cổng chờ tối đa 3 giây.', pOpen: 'Mở', pClosed: 'Đóng / bị lọc', pColPort: 'Cổng', pColSvc: 'Dịch vụ', pColState: 'Trạng thái', pColRisk: 'Ghi chú',
      pSumOpen: '{n} cổng mở ra Internet', pSumNone: 'Không cổng nào trong danh sách mở ra Internet.', pDanger: 'Nên đóng ngay trên router / tường lửa (tắt chuyển tiếp cổng, UPnP) hoặc đặt sau VPN.',
      pCgnat: 'Nếu bạn dùng mạng di động hoặc nhà mạng dùng CGNAT, mọi cổng thường hiện "đóng" – đó là IP chung của nhà mạng.', pV6: 'Bạn đang vào bằng IPv6 – kết quả là của địa chỉ IPv6 này; IPv4 có thể khác.',
      pRisk: ['Bình thường nếu bạn cố ý mở', 'Nên hạn chế', 'Nguy hiểm'],
      // sơ đồ mạng
      nTypes: { internet: 'Internet', router: 'Router', switch: 'Switch', ap: 'Wi-Fi AP', firewall: 'Tường lửa', server: 'Máy chủ', pc: 'Máy tính', printer: 'Máy in', camera: 'Camera', nas: 'NAS', phone: 'Điện thoại', iot: 'IoT', network: 'Thiết bị mạng', subnet: 'Mạng con', vm: 'Máy ảo', cloud: 'Đám mây', unknown: 'Khác' },
      nLinks: { lan: 'LAN (dây)', wifi: 'Wi-Fi', wan: 'WAN / Internet', vpn: 'VPN' },
      nAdd: 'Thêm thiết bị', nSelect: 'Chọn & kéo', nConnect: 'Nối dây', nLinkKind: 'Kiểu dây', nUndo: 'Hoàn tác (Ctrl+Z)', nRedo: 'Làm lại (Ctrl+Y)', nDel: 'Xoá (Delete)',
      nZoomIn: 'Phóng to', nZoomOut: 'Thu nhỏ', nFit: 'Vừa khung', nSnap: 'Bắt lưới', nLayout: 'TỰ SẮP XẾP', nPng: 'PNG', nSvg: 'SVG', nJson: 'JSON', nImport: 'Nhập JSON', nPrint: 'In',
      nNew: 'Sơ đồ mới', nSample: 'Ví dụ có sẵn', nMaps: 'Sơ đồ đã lưu', nRename: 'Đổi tên sơ đồ', nMapDup: 'Nhân bản sơ đồ', nMapDel: 'Xoá sơ đồ', nMapDelQ: 'Xoá sơ đồ "{t}"? Không hoàn tác được.', nCopy: 'bản sao', nTpls: 'Chọn mẫu', nBlank: 'Sơ đồ trống', nBlankD: 'Bắt đầu từ trang trắng, tự thêm thiết bị và nối dây.', nSampleD: 'Mạng văn phòng nhỏ có sẵn địa chỉ IP để xem thử cách dùng.', nCreate: 'TẠO SƠ ĐỒ', nCancel: 'Huỷ', nLevels: ['Đơn giản', 'Vừa', 'Phức tạp'], nExport: 'Xuất',
      nTitle: 'Tên sơ đồ', nTitleDef: 'Sơ đồ mạng', nLabel: 'Tên', nIp: 'IP', nMac: 'MAC', nVendor: 'Nhà sản xuất', nNote: 'Ghi chú', nType: 'Loại', nKind: 'Kiểu dây', nLinkLabel: 'Nhãn dây',
      nFrom: 'Từ', nTo: 'Tới', nStats: '{n} thiết bị · {l} dây', nSaved: 'Tự lưu trên trình duyệt này',
      nHint: 'Bấm loại thiết bị để thêm · kéo nút để di chuyển · kéo nền để cuộn · lăn chuột / chụm 2 ngón để phóng to. Chọn một nút hoặc dây để sửa.',
      nHintAuto: 'Đang chọn một nút thì thiết bị mới tự nối vào nút đó.', nHintConnect: 'Chế độ nối dây: bấm nút thứ nhất rồi bấm nút thứ hai.', nPickSecond: 'Bấm nút thứ hai để nối.', nImportErr: 'File không phải sơ đồ tNetKit (JSON).', nImported: 'Đã nhập {n} thiết bị.',
      nVendorLookup: 'Tra theo MAC', nDup: 'Hai nút này đã có dây.', nEmpty: 'Sơ đồ trống – bấm một loại thiết bị ở trên hoặc mở Sơ đồ mẫu.',
      // mạng nội bộ qua app (extension tKit tinsoftware – public/lan.js)
      lCheck: 'Đang tìm extension tKit tinsoftware…', lReady: 'Đã kết nối – extension tKit tinsoftware {e} · tNetKit {v}',
      lScan: 'QUÉT MẠNG CỦA TÔI', lRange: 'Dải quét (tuỳ chọn)', lPh: 'Để trống = mạng của máy này · VD: 192.168.1.0/24',
      lAsk: 'Lần đầu, extension mở cửa sổ hỏi bạn có cho phép trang này dùng tNetKit không – bấm CHO PHÉP.',
      lLimit: 'Chỉ dải nội bộ (192.168.x.x, 10.x.x.x, 172.16–31.x.x), tối đa 1024 địa chỉ mỗi lần.',
      lPrivacy: 'Kết quả quét chỉ hiện trong trình duyệt của bạn – không gửi lên máy chủ tnetkit.tinsoftware.net.',
      lLocal: 'Mạng của máy này', lNets: 'Dải nội bộ', lIface: 'Card mạng', lMyIp: 'IP máy này', lGw: 'Gateway',
      lProg: 'Đang quét…', lDevs: '{n} thiết bị đang bật / {t} địa chỉ', lNone: 'Không thấy thiết bị nào trả lời.',
      lColIp: 'IP', lColName: 'Tên', lColMac: 'MAC', lColVendor: 'Nhà sản xuất', lColKind: 'Loại', lColPorts: 'Cổng mở', lSelf: 'máy này', lGwTag: 'gateway',
      lMore: 'Lưu vào Kho thiết bị, so sánh lần quét, cảnh báo thiết bị lạ: mở tNetKit trên máy.',
      lSetupH: 'Cần app tNetKit trên máy + extension tKit tinsoftware',
      lSetupWhy: 'Trình duyệt không tự quét được mạng nội bộ. App tNetKit trên máy bạn quét giúp, extension là cầu nối – không mở cổng mạng nào.',
      lSteps: ['Tải và cài bản máy tính tNetKit (Windows · macOS · Linux).', 'Cài extension tKit tinsoftware cho Chrome, Edge, Brave hoặc Cốc Cốc.', 'Trong tNetKit mở Cài đặt › Ứng dụng liên kết › Trình duyệt, bấm KẾT NỐI TRÌNH DUYỆT.', 'Quay lại trang này, bấm THỬ LẠI.'],
      lNoApp: 'Đã có extension tKit tinsoftware nhưng chưa kết nối được app tNetKit – làm bước 1 và 3.',
      lBrowser: 'Cần Chrome, Edge, Brave hoặc Cốc Cốc trên máy tính – trình duyệt này chưa hỗ trợ extension tKit tinsoftware nối với trang web.',
      lGetApp: 'TẢI tNetKit', lGetExt: 'Extension tKit tinsoftware', lRetry: 'THỬ LẠI',
      lErr: { denied: 'Bạn đã từ chối cho trang này dùng tNetKit. Mở Tuỳ chọn của extension tKit tinsoftware › Trang web dùng app › XOÁ để được hỏi lại.',
        forbidden: 'Extension không cho trang này gọi lệnh đó.', scope: 'Dải này không thuộc mạng nội bộ – chỉ quét được dải riêng.', bad_params: 'Dải quét chưa đúng hoặc quá 1024 địa chỉ.',
        busy: 'Đang có một lần quét – chờ xong rồi thử lại.', native: 'Không gọi được app tNetKit – mở tNetKit › Cài đặt › Ứng dụng liên kết › Trình duyệt › KẾT NỐI TRÌNH DUYỆT.',
        gone: 'Mất kết nối với extension – thử lại.', internal: 'App tNetKit báo lỗi.' },
      nFoot: 'Vẽ bằng tNetKit – tnetkit.tinsoftware.net',
    },
  },
  en: {
    lang: 'en',
    title: 'tNetKit • Network tools in your browser: subnet, MAC lookup, network diagram, DNS, WHOIS, port check',
    desc: 'Free network tools for IT: IPv4/IPv6 subnet calculator, MAC vendor lookup, network diagram drawing (export PNG/SVG/JSON), what is my IP, DNS lookup, web security headers check, WHOIS (RDAP), open port check. To scan a whole LAN use the tNetKit desktop app.',
    sub: 'Web',
    h1: 'Network toolkit in your browser',
    lead: 'Calculate subnets, look up MACs, draw network diagrams, query DNS / WHOIS, check websites and your own open ports – nothing to install. To scan your internal network use the desktop app.',
    langBtn: 'Tiếng Việt',
    guides: 'Blog – network guides',
    theme: 'Light / dark',
    about: 'About tNetKit',
    toolsNav: 'Tools',
    tools: {
      subnet: ['Subnet calculator', 'Network address, broadcast, host range, mask, wildcard, subnetting – IPv4 & IPv6. Calculated in your browser.'],
      mac: ['MAC lookup', 'Find the vendor of a MAC address (IEEE data), detect random and multicast MACs. Looked up in your browser.'],
      map: ['Network diagram', 'Draw a network diagram by drag and drop: routers, switches, Wi-Fi, servers, cameras… Export PNG / SVG / JSON, print. Saved in this browser.'],
      ip: ['My IP', 'Your public IP, IPv4 / IPv6, provider (ASN), country / city (estimate). Not stored.'],
      dns: ['DNS lookup', 'A, AAAA, MX, TXT, NS, CNAME, SOA, SRV, CAA, PTR – enter an IP for reverse lookup. Looked up over encrypted DNS (DNS-over-HTTPS).'],
      mail: ['Email domain', 'Checks MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT and BIMI against the RFCs – an A–F grade and suggested records to fix. Enter a domain or an email address.'],
      web: ['Website check', 'Follows each redirect, status codes, timing, missing security headers and an A–F grade.'],
      whois: ['WHOIS', 'Owner, registrar, registration / expiry dates, name servers of a domain; IP ranges and AS numbers – via RDAP.'],
      ports: ['Open ports', 'Checks from the Internet which ports your own public IP exposes (RDP, SMB, databases…). Only your own IP.'],
      lan: ['Local network (via app)', 'Scan your LAN with the tNetKit app on this computer, through the tKit tinsoftware extension: IP, name, MAC, vendor, type, open ports. Results stay in your browser.'],
    },
    deskH: 'Need more? Use the desktop app',
    desk: [
      'Scan the whole LAN: every device, IP, MAC, vendor, host name, open ports – no Npcap, no admin rights',
      'Device inventory, change tracking, new-device alerts via Telegram / e-mail, uptime monitoring, scheduled scans',
      'Read-only security audit, ping, traceroute / MTR, full SSL/TLS check (certificate, expiry), Wake-on-LAN, SNMP, network diagram from scan results',
      'MCP server for AI assistants, web dashboard, command line for scheduled scans',
    ],
    deskBtn: 'GET THE DESKTOP APP',
    deskNote: 'Windows · portable, no install needed',
    keywords: 'subnet calculator, ipv4 subnetting, ipv6 calculator, mac lookup, mac vendor lookup, network diagram, draw network diagram, what is my ip, dns lookup, spf checker, dkim checker, dmarc checker, mta-sts, whois, rdap, open port check, port checker, security headers check, tNetKit',
    plat: 'Available on', platNote: 'Desktop app for Windows · macOS · Linux and the web version',
    faqH: 'FAQ',
    faq: [
      ['Can the tNetKit web version scan my LAN?', 'Not by itself – browsers are not allowed to probe devices on your internal network. The Local network (via app) tool asks the tNetKit app on your computer to scan for you through the tKit tinsoftware extension (the extension asks for your permission the first time; private ranges only, results stay in your browser). Device inventory, history and new-device alerts are in the tNetKit desktop app – it runs right away, no Npcap or admin rights needed.'],
      ['How do I draw a network diagram?', 'Open the Network diagram tab, click a device type to add a node, drag to move it, switch to Connect mode and click two nodes in turn. Auto layout arranges a tree Internet → router → switch → devices. Export PNG, SVG, JSON or print; the diagram is saved in this browser and never uploaded.'],
      ['Can I open a diagram from the desktop app?', 'Yes. The web and desktop versions share one JSON format (app "tNetKit", kind "netmap"). Press Import JSON to open a diagram exported by the desktop app; diagrams without coordinates are laid out automatically.'],
      ['Why does the port check only test my own IP?', 'Scanning someone else’s machines without permission may be illegal. This tool only connects to the public IP you are using to visit the page (the number of checks is limited). To scan devices on a network you manage, use the desktop app.'],
      ['Where does the MAC vendor data come from? What is a random MAC?', 'Vendor data comes from the IEEE OUI registry via the oui-data package (BSD-2-Clause license), downloaded to your browser and looked up locally. A MAC with the “locally administered” bit is usually a random MAC from a phone or laptop (Wi-Fi privacy mode) and has no vendor.'],
      ['How is the A–F website grade calculated?', 'From the final page after redirects: HTTPS, HSTS, Content-Security-Policy, X-Content-Type-Options, framing protection (X-Frame-Options / frame-ancestors), Referrer-Policy, Permissions-Policy. Without HTTPS the grade is F. The web version cannot read certificates – the full SSL/TLS check is in the desktop app.'],
      ['Do you store the domains or IPs I look up?', 'No. The domains and IPs you enter are only used to return the result at that moment – never logged or used for anything else. Subnet, MAC lookup and the network diagram are calculated in your browser and never sent anywhere.'],
      ['Is it free?', 'The web version is free. The desktop app has a free edition with all the basic features.'],
    ],
    privacy: 'Privacy policy',
    terms: 'Terms',
    credit: 'MAC data: IEEE OUI via oui-data (BSD-2-Clause) · Icons: Lucide (ISC)',
    noStore: 'Subnet, MAC lookup and the network diagram run in your browser. Domains and IPs you look up in DNS, WHOIS, website / port checks are not stored.',
    app: {
      run: 'CALCULATE', go: 'LOOK UP', check: 'CHECK', copy: 'Copy', copied: 'Copied', share: 'Copy link', loading: 'Working…', none: 'No data.',
      ms: 'Time', yes: 'Yes', no: 'No',
      err: {
        input: 'The input is not valid.', blocked: 'Internal / localhost / private addresses cannot be checked – public Internet addresses only.',
        timeout: 'Timed out (8 seconds).', upstream: 'The upstream server did not answer or returned an error – try again later.', rate: 'Too many requests – try again in {s} seconds.',
        noip: 'Could not determine your public IP.', private: 'Your IP is a private address – it cannot be checked from the Internet.',
        forbidden: 'Request not allowed.', nodata: 'No registration data found.', network: 'Could not reach the server – check your connection.', notfound: 'Not found.', method: 'Method not supported.',
      },
      v4: 'IPv4', v6: 'IPv6', sIn: 'IP / CIDR or IP + mask', sPh4: 'e.g. 192.168.1.10/24 or 192.168.1.10 255.255.255.0', sPh6: 'e.g. 2001:db8::1/64',
      sGuess4: 'No mask given – assuming /24.', sGuess6: 'No prefix given – assuming /64.',
      sErrIp: 'Invalid IP address.', sErrMask: 'Invalid mask / prefix (mask must be contiguous, prefix 0–32).', sErrMask6: 'IPv6 prefix must be 0 to 128.',
      sAddr: 'Address', sNet: 'Network address', sBc: 'Broadcast', sFirst: 'First host', sLast: 'Last host', sHosts: 'Usable hosts', sTotal: 'Total addresses',
      sMask: 'Netmask', sWild: 'Wildcard', sCidr: 'CIDR', sClass: 'Class (legacy)', sKind: 'Address type', sBin: 'Binary (IP / mask)', sHex: 'Hex', sPtr: 'Reverse name',
      sSplit: 'Split into subnets', sNewP: 'New prefix', sSplitRes: '{n} subnets /{p} · {h} hosts each', sSplitMax: 'Showing the first 256.',
      sColNet: 'Network', sColRange: 'Host range', sColBc: 'Broadcast', sColHosts: 'Hosts',
      sFull: 'Full form', sShort: 'Compressed', sPrefix: 'Prefix', sNet6: 'Network', sLast6: 'Last address', sCount: 'Addresses', sMaskRef: 'Common masks',
      kinds: { public: 'Public', this: 'This network (0/8)', private: 'Private (RFC 1918)', cgnat: 'Carrier-grade NAT (100.64/10)', loopback: 'Loopback', linklocal: 'Link-local (APIPA)',
        reserved: 'Reserved', doc: 'Documentation', bench: 'Benchmarking (198.18/15)', multicast: 'Multicast', mapped: 'IPv4-mapped (::ffff)', nat64: 'NAT64', ula: 'Unique local (ULA)', '6to4': '6to4', teredo: 'Teredo' },
      mIn: 'One or more MACs (one per line)', mPh: 'e.g. 00:1A:2B:3C:4D:5E\n001a.2b3c.4d5f\nDA-A1-19-00-00-01', mLoad: 'Loading vendor data (~0.5 MB)…', mLoadErr: 'Could not load vendor data.',
      mBad: 'Not a MAC address', mUnknown: 'Unknown (not registered with IEEE)', mRandom: 'Random / locally administered MAC – usually a phone or laptop in Wi-Fi privacy mode, a VM or a self-assigned device',
      mMulti: 'Multicast (group) address', mBcast: 'Broadcast – sent to every host', mOuiOnly: 'OUI only (first 3 bytes)',
      mColMac: 'MAC', mColVendor: 'Vendor', mColNote: 'Note', mFormats: 'Formats', mCount: '{n} addresses',
      iIp: 'Public IP', iVer: 'Version', iAsn: 'Provider (ASN)', iLoc: 'Location (estimate)', iTz: 'Time zone', iProto: 'Protocol',
      iNote: 'Location is an IP-based estimate and may be off by a region. Your IP is not stored.', iCheckPorts: 'Check open ports of this IP', iWhois: 'WHOIS of this IP',
      lIn: 'Domain or email address', lPh: 'e.g. example.com or you@example.com', lSel: 'DKIM selector (if known)', lSelPh: 'e.g. google, selector1',
      lScore: 'Score', lGrade: 'Grade', lArea: 'Area', lLevel: 'Level', lResult: 'Result', lFix: 'Fix', lRecords: 'Records read', lLookups: '{n} DNS lookups',
      lNote: 'Only reads public DNS records (DNS-over-HTTPS) and fetches the MTA-STS policy over HTTPS – no mail is sent. DKIM selector: the s= tag in the DKIM-Signature header of a sent message. Scheduled checks & alerts: use the desktop app.',
      dIn: 'Domain or IP', dPh: 'e.g. example.com', dType: 'Type', dStatus: 'Status', dAns: 'Answer', dAuth: 'Authority', dNone: 'No {t} records.',
      dColName: 'Name', dColType: 'Type', dColTtl: 'TTL', dColData: 'Data', dAd: 'DNSSEC validated', dRev: 'Reverse lookup (PTR) for IP',
      wIn: 'Website address', wPh: 'e.g. https://example.com', wHops: 'Redirect chain', wFinal: 'Final page', wStatus: 'Status', wScore: 'Header security score', wHeaders: 'HTTP headers (final page)',
      wBlockedHop: 'Stopped: a redirect points to an internal / disallowed address.', wTooMany: 'More than 8 redirects.',
      wCert: 'HTTPS works (encrypted connection succeeded). The web version cannot read certificate details – for expiry, chain and TLS version use the desktop app.',
      wNoHttps: 'The site does not use HTTPS – data travels unencrypted.', wPorts: 'Ports 80, 443, 8080, 8443 only.',
      checks: { https: ['HTTPS', 'Uses an encrypted connection'], hsts: ['HSTS', 'Strict-Transport-Security – forces HTTPS (max-age ≥ 6 months)'],
        csp: ['CSP', 'Content-Security-Policy – restricts script sources, reduces XSS risk'], xcto: ['X-Content-Type-Options', 'nosniff – blocks content-type sniffing'],
        frame: ['Framing protection', 'X-Frame-Options or CSP frame-ancestors – prevents clickjacking'], referrer: ['Referrer-Policy', 'Limits leaking page URLs to other sites'],
        permissions: ['Permissions-Policy', 'Disables unused features (camera, microphone, location…)'], upgrade: ['HTTP → HTTPS', 'The http:// version redirects to https://'] },
      hIn: 'Domain, IP or AS number', hPh: 'e.g. example.com · 192.0.2.1 · AS13335', hName: 'Name', hHandle: 'Handle', hStatus: 'Status', hReg: 'Registered', hChg: 'Updated', hExp: 'Expires',
      hRegistrant: 'Registrant', hRegistrar: 'Registrar', hNs: 'Name servers', hDnssec: 'DNSSEC', hRange: 'Range', hCidr: 'CIDR', hType: 'Type', hCountry: 'Country', hParent: 'Parent',
      hSource: 'RDAP source', hHidden: '(hidden / privacy protected)', hDays: '{n} days left', hExpired: 'expired',
      hVnNote: '.vn domains: VNNIC has no public RDAP yet – look them up at whois.inet.vn or vnnic.vn.',
      pOnly: 'Only your own public IP is checked – other IPs cannot be entered.', pYourIp: 'Your IP', pPick: 'Ports', pAll: 'Select all', pNone: 'Clear', pCustom: 'One extra port (optional)',
      pRun: 'CHECK PORTS', pLimit: 'At most 5 checks / 10 minutes. Each port waits up to 3 seconds.', pOpen: 'Open', pClosed: 'Closed / filtered', pColPort: 'Port', pColSvc: 'Service', pColState: 'State', pColRisk: 'Notes',
      pSumOpen: '{n} ports open to the Internet', pSumNone: 'None of the listed ports is open to the Internet.', pDanger: 'Close them on the router / firewall (disable port forwarding, UPnP) or put them behind a VPN.',
      pCgnat: 'On mobile data or behind carrier-grade NAT every port usually shows “closed” – that is your provider’s shared IP.', pV6: 'You are connected over IPv6 – results are for this IPv6 address; IPv4 may differ.',
      pRisk: ['Fine if intentional', 'Should be restricted', 'Dangerous'],
      nTypes: { internet: 'Internet', router: 'Router', switch: 'Switch', ap: 'Wi-Fi AP', firewall: 'Firewall', server: 'Server', pc: 'Computer', printer: 'Printer', camera: 'Camera', nas: 'NAS', phone: 'Phone', iot: 'IoT', network: 'Network device', subnet: 'Subnet', vm: 'Virtual machine', cloud: 'Cloud', unknown: 'Other' },
      nLinks: { lan: 'LAN (wired)', wifi: 'Wi-Fi', wan: 'WAN / Internet', vpn: 'VPN' },
      nAdd: 'Add device', nSelect: 'Select & drag', nConnect: 'Connect', nLinkKind: 'Link type', nUndo: 'Undo (Ctrl+Z)', nRedo: 'Redo (Ctrl+Y)', nDel: 'Delete (Del)',
      nZoomIn: 'Zoom in', nZoomOut: 'Zoom out', nFit: 'Fit', nSnap: 'Snap to grid', nLayout: 'AUTO LAYOUT', nPng: 'PNG', nSvg: 'SVG', nJson: 'JSON', nImport: 'Import JSON', nPrint: 'Print',
      nNew: 'New diagram', nSample: 'Ready-made example', nMaps: 'Saved diagrams', nRename: 'Rename diagram', nMapDup: 'Duplicate diagram', nMapDel: 'Delete diagram', nMapDelQ: 'Delete diagram "{t}"? This cannot be undone.', nCopy: 'copy', nTpls: 'Choose a template', nBlank: 'Blank diagram', nBlankD: 'Start from an empty page, add devices and links yourself.', nSampleD: 'A small office network with IP addresses, to try things out.', nCreate: 'CREATE', nCancel: 'Cancel', nLevels: ['Simple', 'Medium', 'Complex'], nExport: 'Export',
      nTitle: 'Diagram name', nTitleDef: 'Network diagram', nLabel: 'Name', nIp: 'IP', nMac: 'MAC', nVendor: 'Vendor', nNote: 'Note', nType: 'Type', nKind: 'Link type', nLinkLabel: 'Link label',
      nFrom: 'From', nTo: 'To', nStats: '{n} devices · {l} links', nSaved: 'Saved automatically in this browser',
      nHint: 'Click a device type to add it · drag nodes to move · drag the background to pan · wheel / pinch to zoom. Select a node or link to edit it.',
      nHintAuto: 'With a node selected, new devices are linked to it automatically.', nHintConnect: 'Connect mode: click the first node, then the second.', nPickSecond: 'Click the second node to connect.', nImportErr: 'Not a tNetKit diagram (JSON).', nImported: 'Imported {n} devices.',
      nVendorLookup: 'Look up from MAC', nDup: 'These two nodes are already linked.', nEmpty: 'Empty diagram – click a device type above or open the Sample diagram.',
      // local network via the app (tKit tinsoftware extension – public/lan.js)
      lCheck: 'Looking for the tKit tinsoftware extension…', lReady: 'Connected – tKit tinsoftware extension {e} · tNetKit {v}',
      lScan: 'SCAN MY NETWORK', lRange: 'Range (optional)', lPh: 'Empty = this computer’s network · e.g. 192.168.1.0/24',
      lAsk: 'The first time, the extension opens a window asking whether this page may use tNetKit – press ALLOW.',
      lLimit: 'Private ranges only (192.168.x.x, 10.x.x.x, 172.16–31.x.x), up to 1024 addresses per scan.',
      lPrivacy: 'Scan results stay in your browser – nothing is sent to the tnetkit.tinsoftware.net server.',
      lLocal: 'This computer’s network', lNets: 'Local ranges', lIface: 'Adapter', lMyIp: 'This computer’s IP', lGw: 'Gateway',
      lProg: 'Scanning…', lDevs: '{n} devices up / {t} addresses', lNone: 'No device answered.',
      lColIp: 'IP', lColName: 'Name', lColMac: 'MAC', lColVendor: 'Vendor', lColKind: 'Type', lColPorts: 'Open ports', lSelf: 'this computer', lGwTag: 'gateway',
      lMore: 'Save to the device inventory, compare scans, alert on new devices: open tNetKit on your computer.',
      lSetupH: 'Needs the tNetKit app on this computer + the tKit tinsoftware extension',
      lSetupWhy: 'Browsers cannot scan your internal network by themselves. The tNetKit app on your computer scans for you; the extension is the bridge – no network port is opened.',
      lSteps: ['Download and install the tNetKit desktop app (Windows · macOS · Linux).', 'Install the tKit tinsoftware extension for Chrome, Edge, Brave or Cốc Cốc.', 'In tNetKit open Settings › Linked apps › Browser and press CONNECT BROWSERS.', 'Come back to this page and press TRY AGAIN.'],
      lNoApp: 'The tKit tinsoftware extension is installed but cannot reach the tNetKit app – do steps 1 and 3.',
      lBrowser: 'Needs Chrome, Edge, Brave or Cốc Cốc on a computer – this browser does not support connecting the tKit tinsoftware extension to web pages yet.',
      lGetApp: 'GET tNetKit', lGetExt: 'tKit tinsoftware extension', lRetry: 'TRY AGAIN',
      lErr: { denied: 'You denied this page access to tNetKit. Open the tKit tinsoftware extension Options › Websites using the apps › REMOVE to be asked again.',
        forbidden: 'The extension does not allow this page to call that command.', scope: 'This range is not a local network – only private ranges can be scanned.', bad_params: 'The range is invalid or larger than 1024 addresses.',
        busy: 'A scan is already running – wait for it to finish.', native: 'Cannot reach the tNetKit app – open tNetKit › Settings › Linked apps › Browser › CONNECT BROWSERS.',
        gone: 'Lost the connection to the extension – try again.', internal: 'The tNetKit app reported an error.' },
      nFoot: 'Drawn with tNetKit – tnetkit.tinsoftware.net',
    },
  },
};

export const esc = (x) => String(x).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** Host https:// xuất hiện trong mã chèn (src/href) – mở CSP đúng các host này (giống bản web tFolderAudit) */
export function codeHosts(code) {
  const out = new Set();
  for (const m of String(code || '').matchAll(/\b(?:src|href)\s*=\s*["']?(https:\/\/[a-z0-9.-]+\.[a-z]{2,})(?:[/:"'\s>]|$)/gi)) out.add(m[1].toLowerCase());
  return [...out].slice(0, 20);
}
/** CSP theo cấu hình quản trị: có mã chèn / khu vực chèn → cho script nội tuyến + đúng các host trong mã (AdSense thêm host phụ) */
export function cspFor(basic = {}, zones = null) {
  const code = [basic.headCode, basic.bodyCode, basic.footCode, zones && zones.top, zones && zones.mid, zones && zones.foot].filter(Boolean).join('\n');
  const inline = !!(basic.headCode || basic.bodyCode || basic.footCode || (zones && zones.js));
  const list = codeHosts(code);
  if (list.some((x) => x.endsWith('googlesyndication.com'))) list.push('https://*.googlesyndication.com', 'https://googleads.g.doubleclick.net', 'https://*.doubleclick.net', 'https://*.adtrafficquality.google', 'https://www.google.com', 'https://*.google.com', 'https://*.google.com.vn', 'https://*.gstatic.com', 'https://*.googleadservices.com', 'https://*.googletagservices.com', 'https://*.googleapis.com');
  const hosts = [...new Set(list)].join(' ');
  if (!hosts && !inline) return CSP;
  const add = { 'script-src': (inline ? " 'unsafe-inline'" : '') + (hosts ? ' ' + hosts : ''), 'img-src': hosts ? ' ' + hosts : '', 'connect-src': hosts ? ' ' + hosts : '' };
  let out = CSP.split(';').map((d) => { const t = d.trim(), n = t.split(/\s+/)[0]; return t + (add[n] || ''); }).join('; ');
  if (hosts) out += '; frame-src ' + hosts;
  return out;
}

/** JSON-LD: WebApplication + FAQPage + Breadcrumb */
function ldJson(t, lang, canon, img) {
  const intro = lang === 'en' ? INTRO_URL_EN : INTRO_URL;
  const org = { '@type': 'Organization', '@id': 'https://www.tinsoftware.net/#org', name: 'tinsoftware', url: 'https://tinsoftware.net' };
  const g = [
    org,
    { '@type': 'WebApplication', '@id': canon + '#app', name: 'tNetKit ' + t.sub, url: canon, description: t.desc, inLanguage: t.lang, ...(img ? { image: img } : {}),
      applicationCategory: 'UtilitiesApplication', applicationSubCategory: 'Network tools', operatingSystem: 'Any (Chrome, Edge, Firefox, Safari)', browserRequirements: 'Requires JavaScript',
      featureList: TOOLS.map((k) => t.tools[k][0]), isAccessibleForFree: true, offers: { '@type': 'Offer', price: '0', priceCurrency: 'VND' }, publisher: { '@id': org['@id'] }, author: { '@id': org['@id'] },
      isPartOf: { '@type': 'SoftwareApplication', name: 'tNetKit', url: intro, applicationCategory: 'UtilitiesApplication', operatingSystem: 'Windows, macOS, Linux' } },
    { '@type': 'FAQPage', '@id': canon + '#faq', mainEntity: t.faq.map(([q, a]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } })) },
    { '@type': 'BreadcrumbList', itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'tinsoftware', item: lang === 'en' ? 'https://tinsoftware.net/en/' : 'https://tinsoftware.net/' },
      { '@type': 'ListItem', position: 2, name: 'tNetKit', item: intro },
      { '@type': 'ListItem', position: 3, name: t.sub, item: canon }] },
  ];
  return JSON.stringify({ '@context': 'https://schema.org', '@graph': g }).replace(/</g, '\\u003c');
}

export const zoneHtml = (zones, k) => (zones && zones[k] ? `<div class="zone zone-${k}">${zones[k]}</div>` : '');
/** ảnh chia sẻ: quản trị đặt (ogImage) hoặc og-<lang>.jpg */
export const ogImg = (basic, lang) => (basic.ogImage ? (basic.ogImage.startsWith('/') ? 'https://tvietcalendar.tinsoftware.net' + basic.ogImage : basic.ogImage) : SITE + '/og-' + (lang === 'en' ? 'en' : 'vi') + '.jpg');

/**
 * Khung trang blog (trang Blog, chuyên mục, từng bài) – cùng head / thanh đầu / chân trang với trang chính (giống bản web tFolderAudit).
 * o: { t, title, desc, canon, alt: { vi, en }, img, ogType, ld (chuỗi JSON-LD), other (trang ngôn ngữ kia), main, mainCls, tail, basic, zones }
 */
export function shell(o) {
  const { t, basic = {}, zones = null } = o, vi = t.lang === 'vi';
  const intro = vi ? INTRO_URL : INTRO_URL_EN;
  return `<!doctype html>
<html lang="${t.lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(o.title)}</title><meta name="description" content="${esc(o.desc)}">
<meta name="robots" content="${basic.noindex ? 'noindex, nofollow' : 'index, follow, max-image-preview:large'}">
<link rel="canonical" href="${o.canon}"><link rel="alternate" hreflang="vi" href="${o.alt.vi}"><link rel="alternate" hreflang="en" href="${o.alt.en}"><link rel="alternate" hreflang="x-default" href="${o.alt.vi}">
<meta property="og:type" content="${o.ogType || 'website'}"><meta property="og:site_name" content="tNetKit"><meta property="og:locale" content="${vi ? 'vi_VN' : 'en_US'}">
<meta property="og:title" content="${esc(o.title)}"><meta property="og:description" content="${esc(o.desc)}"><meta property="og:url" content="${o.canon}">
<meta property="og:image" content="${esc(o.img)}"><meta name="twitter:card" content="summary_large_image"><meta name="theme-color" content="#2563eb">
<link rel="icon" href="/favicon.svg" type="image/svg+xml"><link rel="icon" href="/icon-192.png" sizes="192x192" type="image/png"><link rel="preload" href="/fonts/exo2-lat.woff2" as="font" type="font/woff2" crossorigin><link rel="preload" href="/fonts/exo2-vi.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/fonts/eco.css"><link rel="stylesheet" href="/app.css">
<script type="application/ld+json">${o.ld}</script>
<script src="/theme.js"></script>${zones && zones.css ? `<style>${zones.css}</style>` : ''}${basic.headCode || ''}</head><body>${basic.bodyCode || ''}
<header><a class="brand" href="${vi ? '/' : '/en'}"><img src="/favicon.svg" alt="" width="38" height="38"><span><b>t</b><i>NetKit</i><small>${esc(t.sub)}</small></span></a>
<nav class="eco-ics"><a class="eco-ic" href="${o.other}" hreflang="${vi ? 'en' : 'vi'}" title="${esc(t.langBtn)}" aria-label="${esc(t.langBtn)}">${ic('languages')}</a><a class="eco-ic" href="${artPath(t.lang)}" title="${esc(t.guides)}" aria-label="${esc(t.guides)}">${ic('book-open')}</a><button class="eco-ic" id="th" type="button" title="${esc(t.theme)}" aria-label="${esc(t.theme)}">${ic('sun')}</button><a class="eco-ic" href="${intro}" title="${esc(t.about)}" aria-label="${esc(t.about)}">${ic('info')}</a></nav></header>
<main${o.mainCls ? ` class="${o.mainCls}"` : ''}>${o.main}</main>
${zoneHtml(zones, 'foot')}<footer><a href="https://tinsoftware.net${vi ? '' : '/en/'}">tinsoftware</a> · <a href="${intro}">tNetKit</a> · <a href="${artPath(t.lang)}">${esc(t.guides)}</a> · <a href="/privacy">${esc(t.privacy)}</a> · <a href="/terms">${esc(t.terms)}</a></footer>
${o.tail || ''}${zones && zones.js ? `<script>${zones.js}</script>` : ''}${basic.footCode || ''}
</body></html>`;
}

/**
 * Trang chính. `basic` = Quản trị › tNetKit › Thiết lập (GET /api/site?id=tnk bên tVietCalendar):
 * seoTitle / seoDesc (chỉ trang tiếng Việt), keywords, ogImage, noindex, headCode / bodyCode / footCode.
 * `zones` = khu vực chèn đã dựng { top, mid, foot, css, js } – top: dưới phần giới thiệu · mid: giữa công cụ và khối bản máy tính · foot: trước chân trang.
 * `tool` = công cụ đang mở (?t=…) – đánh dấu sẵn trên thanh công cụ.
 */
export function renderPage(lang, basic = {}, zones = null, tool = 'subnet') {
  const t = T[lang] || T.vi, vi = t.lang === 'vi';
  const cur = TOOLS.includes(tool) ? tool : 'subnet';
  const other = lang === 'en' ? '/' : '/en';
  const intro = lang === 'en' ? INTRO_URL_EN : INTRO_URL;
  const canon = SITE + (lang === 'en' ? '/en' : '/');
  const title = (vi && basic.seoTitle) || t.title, desc = (vi && basic.seoDesc) || t.desc, kw = (vi && basic.keywords) || t.keywords;
  const img = ogImg(basic, t.lang);
  const cfg = JSON.stringify({ lang: t.lang, ...t.app, tools: t.tools, intro }).replace(/</g, '\\u003c');
  const z = (k) => zoneHtml(zones, k);
  const base = lang === 'en' ? '/en' : '/';
  return `<!doctype html>
<html lang="${t.lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)}</title><meta name="description" content="${esc(desc)}"><meta name="keywords" content="${esc(kw)}">
<meta name="robots" content="${basic.noindex ? 'noindex, nofollow' : 'index, follow, max-image-preview:large'}">
<link rel="canonical" href="${canon}"><link rel="alternate" hreflang="vi" href="${SITE}/"><link rel="alternate" hreflang="en" href="${SITE}/en"><link rel="alternate" hreflang="x-default" href="${SITE}/">
<meta property="og:type" content="website"><meta property="og:site_name" content="tNetKit"><meta property="og:locale" content="${vi ? 'vi_VN' : 'en_US'}">
<meta property="og:title" content="${esc(title)}"><meta property="og:description" content="${esc(desc)}"><meta property="og:url" content="${canon}">
<meta property="og:image" content="${esc(img)}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta name="twitter:card" content="summary_large_image"><meta name="theme-color" content="#2563eb">
<link rel="icon" href="/favicon.svg" type="image/svg+xml"><link rel="icon" href="/icon-192.png" sizes="192x192" type="image/png"><link rel="preload" href="/fonts/exo2-lat.woff2" as="font" type="font/woff2" crossorigin><link rel="preload" href="/fonts/exo2-vi.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/fonts/eco.css"><link rel="stylesheet" href="/app.css">
<script type="application/ld+json">${ldJson(t, lang, canon, img)}</script>
<script src="/theme.js"></script>${zones && zones.css ? `<style>${zones.css}</style>` : ''}${basic.headCode || ''}</head><body>${basic.bodyCode || ''}
<header><a class="brand" href="${base}"><img src="/favicon.svg" alt="" width="38" height="38"><span><b>t</b><i>NetKit</i><small>${esc(t.sub)}</small></span></a>
<nav class="eco-ics"><a class="eco-ic" href="${other}" hreflang="${vi ? 'en' : 'vi'}" title="${esc(t.langBtn)}" aria-label="${esc(t.langBtn)}" id="lg">${ic('languages')}</a><a class="eco-ic" href="${artPath(t.lang)}" title="${esc(t.guides)}" aria-label="${esc(t.guides)}">${ic('book-open')}</a><button class="eco-ic" id="th" type="button" title="${esc(t.theme)}" aria-label="${esc(t.theme)}">${ic('sun')}</button><a class="eco-ic" href="${intro}" title="${esc(t.about)}" aria-label="${esc(t.about)}">${ic('info')}</a></nav></header>
<main><h1>${esc(t.h1)}</h1><p class="lead">${esc(t.lead)}</p>${z('top')}
<nav class="tools" aria-label="${esc(t.toolsNav)}">${TOOLS.map((k) => `<a href="${base}?t=${k}" data-t="${k}"${k === cur ? ' class="on" aria-current="page"' : ''}>${ic(TOOL_ICONS[k])}<span>${esc(t.tools[k][0])}</span></a>`).join('')}</nav>
<section class="box" id="app" data-t="${cur}"><h2 class="th">${ic(TOOL_ICONS[cur])}${esc(t.tools[cur][0])}</h2><p class="note">${esc(t.tools[cur][1])}</p><noscript>JavaScript</noscript></section>
<p class="rights">${ic('shield-check')}<span>${esc(t.noStore)}</span></p>${z('mid')}
<section class="box desk"><h2>${ic('laptop')}${esc(t.deskH)}</h2><ul>${t.desk.map((x) => '<li>' + esc(x) + '</li>').join('')}</ul>
<div class="row"><a class="btn pri" href="${intro}">${ic('download')}<span>${esc(t.deskBtn)}</span></a><span class="note">${esc(t.deskNote)}</span></div>
<p class="note plat">${esc(t.plat)}: <a href="${intro}#plat">Windows</a> · <a href="${intro}#plat">macOS</a> · <a href="${intro}#plat">Linux</a> · <a href="${canon}">Web</a></p></section>
${homeGuidesHtml(t.lang)}
<section class="faq" id="hoi-dap"><h2>${esc(t.faqH)}</h2>${t.faq.map(([q, a]) => `<details class="box"><summary>${esc(q)}</summary><p>${esc(a)}</p></details>`).join('')}</section></main>
${z('foot')}<footer><a href="https://tinsoftware.net${vi ? '' : '/en/'}">tinsoftware</a> · <a href="${intro}">tNetKit</a> · <a href="${artPath(t.lang)}">${esc(t.guides)}</a> · <a href="/privacy">${esc(t.privacy)}</a> · <a href="/terms">${esc(t.terms)}</a><br><small>${esc(t.credit)}</small></footer>
<script type="application/json" id="cfg">${cfg}</script>
<script type="module" src="/app.js"></script>${zones && zones.js ? `<script>${zones.js}</script>` : ''}${basic.footCode || ''}
</body></html>`;
}

/** robots.txt / sitemap.xml / llms.txt theo cấu hình quản trị */
export function robotsTxt(basic = {}) {
  if (basic.noindex) return 'User-agent: *\nDisallow: /\n';
  const dis = (basic.robots || []).map((p) => 'Disallow: ' + p).join('\n');
  return `User-agent: *\nAllow: /\nDisallow: /api/\n${dis ? dis + '\n' : ''}\nSitemap: ${SITE}/sitemap.xml\n`;
}
export function sitemapXml(basic = {}) {
  if (basic.noindex) return '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"></urlset>\n';
  const off = basic.smOff || [], drop = (p) => off.some((o) => p === o || (o.endsWith('*') && p.startsWith(o.slice(0, -1))));
  // cặp trang vi / en (hreflang), ưu tiên, tần suất, ngày sửa
  const pairs = [['/', '/en', '1.0', 'weekly', ''], [artPath('vi'), artPath('en'), '0.8', 'weekly', ''],
    ...TOPICS.map((tp) => [topicPath('vi', tp), topicPath('en', tp), '0.7', 'weekly', '']),
    ...ARTICLES.map((a) => [artPath('vi', a), artPath('en', a), '0.7', 'monthly', a.upd || a.date || ''])];
  const urls = [];
  for (const [v, e, pr, cf, lm] of pairs) {
    const alt = `<xhtml:link rel="alternate" hreflang="vi" href="${SITE}${v}"/><xhtml:link rel="alternate" hreflang="en" href="${SITE}${e}"/>`;
    for (const [p, q] of [[v, pr], [e, pr === '1.0' ? '0.8' : pr]]) if (!drop(p)) urls.push(`<url><loc>${SITE}${p}</loc>${alt}${lm ? `<lastmod>${lm}</lastmod>` : ''}<changefreq>${cf}</changefreq><priority>${q}</priority></url>`);
  }
  for (const p of basic.smAdd || []) urls.push(`<url><loc>${esc(SITE + p)}</loc></url>`);
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n${urls.join('\n')}\n</urlset>\n`;
}
export function llmsTxt() {
  const t = T.vi, e = T.en;
  return `# tNetKit – bản web\n\n> ${t.desc}\n\n- Trang (tiếng Việt): ${SITE}/\n- Page (English): ${SITE}/en\n- Trang giới thiệu & tải bản máy tính: ${INTRO_URL}\n\n## Công cụ / Tools\n\n${TOOLS.map((k) => `- ${t.tools[k][0]} / ${e.tools[k][0]} (${SITE}/?t=${k}): ${t.tools[k][1]}`).join('\n')}\n\n## ${ART_UI.vi.hub} (${SITE}${artPath('vi')} · ${SITE}${artPath('en')})\n\n${ARTICLES.map((a) => `- ${a.vi.name} (${SITE}${artPath('vi', a)}) – ${a.vi.desc}\n  EN: ${a.en.name} (${SITE}${artPath('en', a)})`).join('\n')}\n\n## Hỏi đáp\n\n${t.faq.map(([q, a]) => `### ${q}\n${a}`).join('\n\n')}\n`;
}
