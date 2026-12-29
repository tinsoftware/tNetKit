// tNetKit web – blog theo chuyên mục (SEO), cùng kiểu đường dẫn blog của tFolderAudit / tinsoftware.net:
// /blog · /blog/<slug> · /blog/cat/<chủ đề> (vi) · /en/blog · /en/blog/<slug> · /en/blog/cat/<topic> (en)
// (cat = category – chữ viết tắt chung mọi site tinsoftware; /chuyen-muc/, /category/ cũ → 301).
// NỘI DUNG CÔNG KHAI: chỉ mô tả tính năng thật của tNetKit (đối chiếu docs/huong-dan-su-dung.md, docs/user-guide.md), không thông tin
// nội bộ, không dữ liệu thật của khách – ví dụ dùng dải tài liệu (192.168.1.x, 203.0.113.x, example.com, MAC 00:11:22:33:44:55).
// Bài viết ở src/blog/*.js. Mỗi bài: id cố định (khoá nội bộ, liên kết `rel`), topic, icon (Lucide – có trong public/icons.js),
// date (đăng) / upd (sửa), web = làm được ngay ở bản web, tool = công cụ web mở bằng nút (/?t=<tool>),
// vi / en: slug riêng từng ngôn ngữ, name (tên ngắn – thẻ, breadcrumb), title (≤ ~75 ký tự), desc (≤ 165 ký tự), lead,
// s = các phần: [tiêu đề, khối…] – khối: chuỗi = đoạn văn · mảng = danh sách · { ol: […] } = các bước · { code } · { tip } ·
// { table: [[tiêu đề cột…], [ô…]…] } = bảng (hàng đầu là tiêu đề),
// faq = [[hỏi, đáp]] (JSON-LD FAQPage), cta = câu dẫn tới tính năng của app. Phần đầu tiên có { ol } → JSON-LD HowTo (artpage.js).
// Thêm bài: thêm vào src/blog/<nhóm>.js (id, slug vi / en chưa dùng) – test/worker.test.js kiểm tra đủ trường, slug, rel, độ dài, biểu tượng.

import { ic } from './icons.js';
import IP_SCAN_WIFI from './blog/ip-scan-wifi.js';
import DIAG_SECURITY from './blog/diag-security.js';
import OPERATIONS from './blog/operations.js';
// đợt 2 (24/12/2026)
import IP_SCAN_WIFI_2 from './blog/ip-scan-wifi-2.js';
import DIAG_SECURITY_2 from './blog/diag-security-2.js';
import OPERATIONS_2 from './blog/operations-2.js';
// đợt 3 (25/12/2026)
import IP_SCAN_WIFI_3 from './blog/ip-scan-wifi-3.js';
import DIAG_SECURITY_3 from './blog/diag-security-3.js';
import OPERATIONS_3 from './blog/operations-3.js';
// đợt 4 (25/12/2026) – ip / quét / Wi-Fi · chẩn đoán / bảo mật / vận hành
import IP_SCAN_WIFI_4 from './blog/ip-scan-wifi-4.js';
import DIAG_SECURITY_4 from './blog/diag-security-4.js';
// đợt 5 (27/12/2026) – extension tKit tinsoftware + Mạng nội bộ (qua app) · câu hỏi IT hay gặp (SEO + AIO: lead trả lời thẳng, bảng, FAQ 3–5)
import TKIT_EXT_5 from './blog/tkit-ext-5.js';
import QUESTIONS_5 from './blog/questions-5.js';
// đợt 6 (29/12/2026) – hiện trường mạng (subnet mask, camera RTSP, router cũ làm AP, cáp Cat, SNMP, vòng lặp) · chẩn đoán & bảo mật (máy in Offline, speedtest, chuyển hướng HTTPS, kết nối lạ, DoH, PTR)
import FIELD_6 from './blog/field-6.js';
import DIAG_WEB_6 from './blog/diag-web-6.js';

export const ART_DATE = '2026-12-20';

/** chủ đề (chuyên mục) – thứ tự hiện ở trang Blog và trang chính; id = khoá nội bộ, slug = /blog/cat/<vi> · /en/blog/cat/<en> */
export const TOPICS = [
  { id: 'ip', slug: { vi: 'dia-chi-ip-subnet', en: 'ip-addressing' }, icon: 'calculator', vi: ['Địa chỉ IP & subnet', 'Tính subnet, tìm IP trống, xử lý xung đột IP, tra MAC, IP công cộng và CGNAT.'], en: ['IP addressing & subnets', 'Subnet math, finding free IPs, fixing IP conflicts, MAC lookup, public IPs and CGNAT.'] },
  { id: 'quet', slug: { vi: 'quet-mang-kiem-ke', en: 'network-scanning' }, icon: 'radar', vi: ['Quét mạng & kiểm kê', 'Biết trong mạng có những thiết bị nào, ai đang dùng mạng, sơ đồ mạng, kiểm kê máy tính.'], en: ['Network scanning & inventory', 'Know every device on the network, who is connected, network diagrams and PC inventory.'] },
  { id: 'wifi', slug: { vi: 'wifi', en: 'wifi' }, icon: 'wifi', vi: ['Wi-Fi', 'Chọn kênh ít nhiễu, xem mật khẩu đã lưu, xử lý Wi-Fi yếu ở từng phòng.'], en: ['Wi-Fi', 'Pick a clean channel, view saved passwords, fix weak Wi-Fi room by room.'] },
  { id: 'chan-doan', slug: { vi: 'chan-doan-mang', en: 'network-troubleshooting' }, icon: 'scan-search', vi: ['Chẩn đoán mạng chậm, rớt', 'Mạng chậm do đâu: mạng nội bộ, nhà mạng hay Internet; DNS lỗi; ứng dụng ngốn băng thông.'], en: ['Troubleshooting slow networks', 'Why is it slow: LAN, ISP or Internet; DNS errors; apps eating bandwidth.'] },
  { id: 'bao-mat', slug: { vi: 'bao-mat-mang', en: 'network-security' }, icon: 'shield-check', vi: ['Bảo mật mạng', 'Cổng lộ ra Internet, DHCP / Wi-Fi lạ, hạn chứng chỉ & tên miền, kiểm tra bảo mật chỉ đọc.'], en: ['Network security', 'Ports exposed to the Internet, rogue DHCP / Wi-Fi, certificate & domain expiry, read-only audits.'] },
  { id: 'van-hanh', slug: { vi: 'van-hanh-thiet-bi', en: 'device-operations' }, icon: 'server', vi: ['Vận hành thiết bị mạng', 'Bật máy từ xa, hẹn giờ bật máy, sao lưu cấu hình switch / router, syslog, máy in & UPS.'], en: ['Running network devices', 'Wake PCs remotely, scheduled wake, switch / router config backup, syslog, printers & UPS.'] },
];

/** chữ giao diện của trang blog */
export const ART_UI = {
  vi: {
    hub: 'Blog', hubTitle: 'Blog: hướng dẫn mạng cho IT – subnet, quét mạng, Wi-Fi, bảo mật | tNetKit',
    hubDesc: 'Hướng dẫn thực tế cho IT và người dùng: tính subnet, quét mạng LAN, xử lý mạng chậm, chọn kênh Wi-Fi, kiểm tra cổng mở, Wake-on-LAN, sao lưu cấu hình switch.',
    hubH1: 'Bài viết & hướng dẫn mạng', hubLead: 'Hướng dẫn thực tế về địa chỉ IP, quét mạng, Wi-Fi, chẩn đoán, bảo mật và vận hành thiết bị mạng – kèm cách làm nhanh bằng tNetKit.',
    toc: 'Trong bài', topicTitle: '{t} – bài viết & hướng dẫn | tNetKit', others: 'Chuyên mục khác', upd: 'Cập nhật', related: 'Bài liên quan', more: 'Bài khác cùng chủ đề', all: 'Tất cả bài viết', faq: 'Hỏi đáp',
    doH: 'Làm nhanh với tNetKit', tryWeb: 'DÙNG NGAY TRÊN TRÌNH DUYỆT', desk: 'TẢI BẢN MÁY TÍNH', webOk: 'Làm được ngay ở bản web – không cần cài.',
    deskOnly: 'Cần bản máy tính (Windows, Linux, macOS) – trình duyệt không truy cập được mạng nội bộ.', homeH: 'Bài viết hướng dẫn', homeAll: 'Xem tất cả bài viết',
    tagWeb: 'Web', tagPc: 'Bản máy tính',
  },
  en: {
    hub: 'Blog', hubTitle: 'Blog: network guides for IT – subnets, scanning, Wi-Fi, security | tNetKit',
    hubDesc: 'Practical guides for IT and users: subnet math, scanning a LAN, fixing slow networks, picking a Wi-Fi channel, checking open ports, Wake-on-LAN, switch backups.',
    hubH1: 'Network blog & guides', hubLead: 'Practical guides on IP addressing, network scanning, Wi-Fi, troubleshooting, security and running network devices – with the quick way to do each in tNetKit.',
    toc: 'In this guide', topicTitle: '{t} – guides & how-tos | tNetKit', others: 'Other categories', upd: 'Updated', related: 'Related guides', more: 'More in this topic', all: 'All guides', faq: 'FAQ',
    doH: 'Do it with tNetKit', tryWeb: 'USE IT IN YOUR BROWSER', desk: 'GET THE DESKTOP APP', webOk: 'Works right now in the web version – nothing to install.',
    deskOnly: 'Needs the desktop app (Windows, Linux, macOS) – browsers cannot reach your local network.', homeH: 'Guides', homeAll: 'See all guides',
    tagWeb: 'Web', tagPc: 'Desktop',
  },
};

// bài đợt 2, 3 đứng sau bài cùng chủ đề của đợt 1 (trang Blog / chuyên mục lọc theo topic)
export const ARTICLES = [...IP_SCAN_WIFI, ...IP_SCAN_WIFI_2, ...IP_SCAN_WIFI_3, ...IP_SCAN_WIFI_4, ...DIAG_SECURITY, ...DIAG_SECURITY_2, ...DIAG_SECURITY_3, ...DIAG_SECURITY_4, ...OPERATIONS, ...OPERATIONS_2, ...OPERATIONS_3,
  ...TKIT_EXT_5, ...QUESTIONS_5, ...FIELD_6, ...DIAG_WEB_6];

const BY_ID = new Map(ARTICLES.map((a) => [a.id, a]));
export const articleById = (id) => BY_ID.get(id) || null;
export const articleBySlug = (lang, slug) => ARTICLES.find((a) => a[lang === 'en' ? 'en' : 'vi'].slug === slug) || null;
/** đường dẫn trang bài viết / trang Blog theo ngôn ngữ */
export const artPath = (lang, a) => (lang === 'en' ? '/en/blog' : '/blog') + (a ? '/' + a[lang === 'en' ? 'en' : 'vi'].slug : '');
/** trang chuyên mục: /blog/cat/<slug vi> · /en/blog/cat/<slug en> */
export const topicPath = (lang, tp) => (lang === 'en' ? '/en/blog/cat/' : '/blog/cat/') + tp.slug[lang === 'en' ? 'en' : 'vi'];
export const topicById = (id) => TOPICS.find((x) => x.id === id) || null;
export const topicBySlug = (lang, slug) => TOPICS.find((x) => x.slug[lang === 'en' ? 'en' : 'vi'] === slug) || null;
/** nút "dùng ngay" của bài làm được trên web: mở đúng công cụ */
export const toolPath = (lang, a) => (lang === 'en' ? '/en' : '/') + (a.tool ? '?t=' + a.tool : '');

const escH = (x) => String(x).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** khối "Bài viết hướng dẫn" ở trang chính: mỗi chủ đề một cột, liệt kê tên bài */
export function homeGuidesHtml(lang) {
  const L = lang === 'en' ? 'en' : 'vi', u = ART_UI[L];
  const col = (tp) => `<div class="gtopic"><h3>${ic(tp.icon)}<a href="${topicPath(L, tp)}">${escH(tp[L][0])}</a></h3><ul>${ARTICLES.filter((a) => a.topic === tp.id)
    .map((a) => `<li><a href="${artPath(L, a)}">${escH(a[L].name)}</a></li>`).join('')}</ul></div>`;
  return `<section class="guides" id="blog"><h2>${ic('book-open')}${escH(u.homeH)}</h2><div class="gcols">${TOPICS.map(col).join('')}</div>
<p><a class="btn sm" href="${artPath(L)}">${ic('arrow-right')}<span>${escH(u.homeAll)}</span></a></p></section>`;
}
