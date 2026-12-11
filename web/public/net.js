// tNetKit web – lõi tính toán thuần (không DOM, không mạng): định dạng số, IPv4 / IPv6, chia mạng con, MAC & nhà sản xuất.
// Dùng ở trình duyệt (app.js) và trên Worker (src/api.js – kiểm tra địa chỉ nội bộ chống SSRF). Kiểm thử: test/worker.test.js.

/** Số kiểu Việt (1.234 · 3,5) hoặc kiểu Anh (1,234 · 3.5); nhận cả BigInt */
export function fmtNum(n, d = 0, lang = 'vi') {
  const loc = lang === 'en' ? 'en-US' : 'vi-VN';
  if (typeof n === 'bigint') return n.toLocaleString(loc);
  return Number(n).toLocaleString(loc, { minimumFractionDigits: d, maximumFractionDigits: d });
}
export function fmtMs(ms, lang = 'vi') {
  return ms < 1000 ? fmtNum(Math.round(ms), 0, lang) + ' ms' : fmtNum(ms / 1000, 2, lang) + ' s';
}

// ── IPv4 ──
/** "192.168.1.10" → số 32 bit (không dấu), sai → null. Không nhận số 0 đứng đầu (tránh hiểu nhầm bát phân). */
export function parseIPv4(s) {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(String(s || '').trim());
  if (!m) return null;
  let v = 0;
  for (let i = 1; i <= 4; i++) {
    if (m[i].length > 1 && m[i][0] === '0') return null;
    const o = +m[i];
    if (o > 255) return null;
    v = v * 256 + o;
  }
  return v;
}
export const ip4str = (v) => [v >>> 24, (v >>> 16) & 255, (v >>> 8) & 255, v & 255].join('.');
export const prefixMask = (p) => (p === 0 ? 0 : (0xffffffff << (32 - p)) >>> 0);
/** mặt nạ 255.255.255.0 → 24; không liên tục → -1 */
export function maskPrefix(mask) {
  let p = 0;
  while (p < 32 && (mask >>> (31 - p)) & 1) p++;
  return prefixMask(p) === mask >>> 0 ? p : -1;
}

/** Nhóm địa chỉ IPv4 đặc biệt (RFC 6890…) – null nếu là địa chỉ công cộng thường */
export function special4(v) {
  const inR = (net, p) => ((v & prefixMask(p)) >>> 0) === parseIPv4(net);
  if (inR('0.0.0.0', 8)) return 'this';
  if (inR('10.0.0.0', 8) || inR('172.16.0.0', 12) || inR('192.168.0.0', 16)) return 'private';
  if (inR('100.64.0.0', 10)) return 'cgnat';
  if (inR('127.0.0.0', 8)) return 'loopback';
  if (inR('169.254.0.0', 16)) return 'linklocal';
  if (inR('192.0.0.0', 24)) return 'reserved';
  if (inR('192.0.2.0', 24) || inR('198.51.100.0', 24) || inR('203.0.113.0', 24)) return 'doc';
  if (inR('198.18.0.0', 15)) return 'bench';
  if (inR('224.0.0.0', 4)) return 'multicast';
  if (inR('240.0.0.0', 4)) return 'reserved';
  return null;
}

/**
 * Nhập "192.168.1.10/24", "192.168.1.10 255.255.255.0", "192.168.1.10/255.255.255.0" hoặc chỉ IP (coi là /24, guessed=true).
 * Trả về thông tin subnet hoặc { error }.
 */
export function subnet4(input) {
  const s = String(input || '').trim().replace(/\s*\/\s*/, '/');
  const m = /^([\d.]+)(?:(?:\/|\s+)([\d.]+))?$/.exec(s);
  if (!m) return { error: 'ip' };
  const ip = parseIPv4(m[1]);
  if (ip == null) return { error: 'ip' };
  let prefix = 24, guessed = !m[2];
  if (m[2]) {
    if (/^\d{1,2}$/.test(m[2])) prefix = +m[2];
    else { const mk = parseIPv4(m[2]); prefix = mk == null ? -1 : maskPrefix(mk); }
    if (!(prefix >= 0 && prefix <= 32)) return { error: 'mask' };
  }
  const mask = prefixMask(prefix), net = (ip & mask) >>> 0, bc = (net | (~mask >>> 0)) >>> 0;
  const total = 2 ** (32 - prefix);
  const first = prefix >= 31 ? net : net + 1, last = prefix >= 31 ? bc : bc - 1;
  const hosts = prefix === 32 ? 1 : prefix === 31 ? 2 : total - 2;
  const o1 = ip >>> 24;
  const cls = o1 < 128 ? 'A' : o1 < 192 ? 'B' : o1 < 224 ? 'C' : o1 < 240 ? 'D' : 'E';
  return {
    ip, prefix, guessed, mask, wildcard: ~mask >>> 0, network: net, broadcast: bc, first, last, total, hosts, cls, kind: special4(ip),
    bin: [ip, mask].map((x) => x.toString(2).padStart(32, '0').replace(/(.{8})(?!$)/g, '$1.')),
    hex: '0x' + ip.toString(16).toUpperCase().padStart(8, '0'),
    ptr: ip4str(ip).split('.').reverse().join('.') + '.in-addr.arpa',
  };
}

/** Chia mạng (network/prefix) thành các mạng /newPrefix – tối đa `limit` dòng; count = tổng số mạng con */
export function split4(network, prefix, newPrefix, limit = 256) {
  if (!(newPrefix >= prefix && newPrefix <= 32)) return { error: 'newprefix', count: 0, list: [] };
  const count = 2 ** (newPrefix - prefix), size = 2 ** (32 - newPrefix), list = [];
  for (let i = 0; i < Math.min(count, limit); i++) {
    const n = network + i * size, b = n + size - 1;
    list.push({ network: n, broadcast: b, first: newPrefix >= 31 ? n : n + 1, last: newPrefix >= 31 ? b : b - 1, hosts: newPrefix === 32 ? 1 : newPrefix === 31 ? 2 : size - 2 });
  }
  return { count, size, list };
}

// ── IPv6 ──
/** "2001:db8::1" (có thể kèm %zone hoặc IPv4 cuối) → BigInt 128 bit, sai → null */
export function parseIPv6(s) {
  let t = String(s || '').trim().replace(/^\[|\]$/g, '').replace(/%.*$/, '').toLowerCase();
  if (!t || !/^[0-9a-f:.]+$/.test(t) || (t.match(/::/g) || []).length > 1) return null;
  const v4 = /(\d+\.\d+\.\d+\.\d+)$/.exec(t);
  if (v4) {
    const n = parseIPv4(v4[1]);
    if (n == null) return null;
    t = t.slice(0, -v4[1].length) + (n >>> 16).toString(16) + ':' + (n & 0xffff).toString(16);
  }
  const [hd, tl] = t.split('::');
  const a = hd ? hd.split(':') : [], b = tl != null ? (tl ? tl.split(':') : []) : null;
  if (b == null && a.length !== 8) return null;
  if (b != null && a.length + b.length > 7) return null;
  const parts = b == null ? a : [...a, ...Array(8 - a.length - b.length).fill('0'), ...b];
  let v = 0n;
  for (const p of parts) {
    if (!/^[0-9a-f]{1,4}$/.test(p)) return null;
    v = (v << 16n) | BigInt(parseInt(p, 16));
  }
  return v;
}
const groups6 = (v) => Array.from({ length: 8 }, (_, i) => Number((v >> BigInt(112 - i * 16)) & 0xffffn));
export const expand6 = (v) => groups6(v).map((g) => g.toString(16).padStart(4, '0')).join(':');
/** Dạng rút gọn chuẩn RFC 5952 */
export function compress6(v) {
  const g = groups6(v);
  let bs = -1, bl = 0;
  for (let i = 0; i < 8;) {
    if (g[i] !== 0) { i++; continue; }
    let j = i; while (j < 8 && g[j] === 0) j++;
    if (j - i > bl && j - i >= 2) { bs = i; bl = j - i; }
    i = j;
  }
  const hx = g.map((x) => x.toString(16));
  if (bs < 0) return hx.join(':');
  return hx.slice(0, bs).join(':') + '::' + hx.slice(bs + bl).join(':');
}
const mask6 = (p) => (p === 0 ? 0n : ((1n << 128n) - 1n) ^ ((1n << BigInt(128 - p)) - 1n));
/** Nhóm địa chỉ IPv6 đặc biệt – null nếu là unicast toàn cầu thường */
export function special6(v) {
  const inR = (net, p) => (v & mask6(p)) === parseIPv6(net);
  if (v === 0n) return 'this';
  if (v === 1n) return 'loopback';
  if (inR('::ffff:0:0', 96)) return 'mapped';
  if (inR('64:ff9b::', 96)) return 'nat64';
  if (inR('fe80::', 10)) return 'linklocal';
  if (inR('fc00::', 7)) return 'ula';
  if (inR('ff00::', 8)) return 'multicast';
  if (inR('2001:db8::', 32)) return 'doc';
  if (inR('2002::', 16)) return '6to4';
  if (inR('2001::', 32)) return 'teredo';
  if (!inR('2000::', 3)) return 'reserved';
  return null;
}
/** "2001:db8::1/64" (thiếu prefix → /64, guessed) → thông tin hoặc { error } */
export function subnet6(input) {
  const m = /^\s*([^/\s]+)\s*(?:\/\s*(\d{1,3}))?\s*$/.exec(String(input || ''));
  if (!m) return { error: 'ip' };
  const v = parseIPv6(m[1]);
  if (v == null) return { error: 'ip' };
  const prefix = m[2] == null ? 64 : +m[2];
  if (prefix > 128) return { error: 'mask' };
  const net = v & mask6(prefix), last = net | (((1n << BigInt(128 - prefix)) - 1n));
  return {
    v, prefix, guessed: m[2] == null, full: expand6(v), short: compress6(v), network: compress6(net), last: compress6(last),
    count: 1n << BigInt(128 - prefix), bits: 128 - prefix, kind: special6(v),
    ptr: expand6(v).replace(/:/g, '').split('').reverse().join('.') + '.ip6.arpa',
  };
}

/** Địa chỉ không được phép tra / kết nối từ máy chủ (nội bộ, loopback, link-local, CGNAT, multicast, dành riêng) – chống SSRF */
export function isBlockedIp(s) {
  const v4 = parseIPv4(s);
  if (v4 != null) return special4(v4) != null;
  const v6 = parseIPv6(s);
  if (v6 == null) return true;
  const k = special6(v6);
  if (k === 'mapped' || k === 'nat64') return isBlockedIp(ip4str(Number(v6 & 0xffffffffn)));
  return k != null;
}

// ── MAC & nhà sản xuất ──
/** Nhận aa:bb:cc:dd:ee:ff · AA-BB-… · aabb.ccdd.eeff · aabbccddeeff · hoặc chỉ OUI 3 byte → 12 (hoặc 6) chữ hex HOA; sai → null */
export function parseMac(s) {
  const t = String(s || '').trim();
  if (!/^[0-9a-fA-F:.\-\s]+$/.test(t)) return null;
  const h = t.replace(/[:.\-\s]/g, '').toUpperCase();
  if (h.length === 12 || h.length === 6) {
    // dạng có dấu phân cách phải đều: từng byte (2 chữ) hoặc nhóm 4 chữ kiểu Cisco
    const parts = t.split(/[:.\-\s]+/);
    if (parts.length > 1 && !parts.every((p) => p.length === parts[0].length && (p.length === 2 || p.length === 4 || p.length === 1))) return null;
    if (parts.length > 1 && parts[0].length === 1) return null;
    return h;
  }
  return null;
}
export function macInfo(hex) {
  const b0 = parseInt(hex.slice(0, 2), 16);
  const pairs = hex.match(/../g);
  return {
    hex, oui: hex.slice(0, 6), full: hex.length === 12,
    multicast: !!(b0 & 1), local: !!(b0 & 2), broadcast: hex === 'FFFFFFFFFFFF',
    colon: pairs.join(':'), dash: pairs.join('-'), dot: hex.length === 12 ? hex.toLowerCase().match(/..../g).join('.') : '', bare: hex,
  };
}
/** Tra tiền tố dài nhất (MA-S 9 · MA-M 7 · MA-L 6 chữ hex) trong bảng {"AABBCC":"Vendor"} */
export function vendorOf(db, hex) {
  if (!db || !hex) return '';
  for (const n of [9, 7, 6]) if (hex.length >= n && db[hex.slice(0, n)]) return db[hex.slice(0, n)];
  return '';
}
/** Tách nhiều MAC từ một đoạn văn bản (mỗi dòng / dấu phẩy / dấu chấm phẩy) */
export const splitList = (s) => String(s || '').split(/[\n,;]+/).map((x) => x.trim()).filter(Boolean);

// ── Cổng kiểm tra từ Internet (chỉ IP của chính người xem – xem src/api.js › ports) ──
// r: mức rủi ro khi mở ra Internet – 0 bình thường · 1 quản trị / dữ liệu, nên chặn · 2 giao thức cũ không mã hoá, rất nguy hiểm
// (cùng thang với SVCS trong src/tnk_ports.pas của bản máy tính)
export const PORTS = [
  { p: 21, n: 'FTP', r: 2, vi: 'Truyền file không mã hoá – mật khẩu đi dạng chữ rõ.', en: 'Unencrypted file transfer – passwords travel in clear text.' },
  { p: 22, n: 'SSH', r: 1, vi: 'Quản trị từ xa – bị dò mật khẩu liên tục; chỉ mở khi dùng khoá, giới hạn IP.', en: 'Remote admin – constantly brute-forced; use keys and IP limits.' },
  { p: 23, n: 'Telnet', r: 2, vi: 'Quản trị không mã hoá – rất nguy hiểm, thường là camera / router cũ bị mã độc nhắm tới.', en: 'Unencrypted admin – very dangerous, a favourite botnet target (old cameras / routers).' },
  { p: 80, n: 'HTTP', r: 0, vi: 'Web không mã hoá – bình thường nếu bạn chạy web; nếu không, có thể là trang quản trị router lộ ra ngoài.', en: 'Plain web – fine if you host a site; otherwise maybe an exposed router admin page.' },
  { p: 443, n: 'HTTPS', r: 0, vi: 'Web có mã hoá – bình thường nếu bạn chạy web / VPN SSL.', en: 'Encrypted web – normal if you host a site / SSL VPN.' },
  { p: 139, n: 'NetBIOS', r: 1, vi: 'Chia sẻ file Windows kiểu cũ – không bao giờ nên mở ra Internet.', en: 'Legacy Windows file sharing – should never face the Internet.' },
  { p: 445, n: 'SMB', r: 2, vi: 'Chia sẻ file Windows – đường lây của mã độc tống tiền (WannaCry); phải chặn.', en: 'Windows file sharing – the ransomware path (WannaCry); must be blocked.' },
  { p: 554, n: 'RTSP', r: 1, vi: 'Luồng camera – lộ hình ảnh nếu mật khẩu yếu.', en: 'Camera stream – exposes video if the password is weak.' },
  { p: 1433, n: 'MSSQL', r: 1, vi: 'Cơ sở dữ liệu SQL Server mở ra Internet – nguy cơ lộ / mất dữ liệu.', en: 'SQL Server database exposed – risk of data theft / loss.' },
  { p: 1723, n: 'PPTP', r: 2, vi: 'VPN PPTP đã lỗi thời, mã hoá yếu – nên đổi sang WireGuard / IPsec / OpenVPN.', en: 'PPTP VPN is obsolete with weak crypto – move to WireGuard / IPsec / OpenVPN.' },
  { p: 3306, n: 'MySQL', r: 1, vi: 'Cơ sở dữ liệu MySQL / MariaDB mở ra Internet – nên chỉ cho mạng nội bộ.', en: 'MySQL / MariaDB exposed – keep it on the internal network.' },
  { p: 3389, n: 'RDP', r: 2, vi: 'Remote Desktop mở ra Internet – cửa ngõ số 1 của mã độc tống tiền; dùng VPN thay thế.', en: 'Remote Desktop on the Internet – the #1 ransomware entry point; use a VPN instead.' },
  { p: 5432, n: 'PostgreSQL', r: 1, vi: 'Cơ sở dữ liệu PostgreSQL mở ra Internet.', en: 'PostgreSQL database exposed.' },
  { p: 5900, n: 'VNC', r: 2, vi: 'Điều khiển màn hình từ xa – thường mật khẩu yếu / không mã hoá.', en: 'Remote screen control – often weak passwords / no encryption.' },
  { p: 6379, n: 'Redis', r: 2, vi: 'Redis thường không có mật khẩu – bị chiếm máy chủ trong vài phút.', en: 'Redis often has no password – servers get hijacked within minutes.' },
  { p: 8080, n: 'HTTP-alt', r: 0, vi: 'Web / proxy / trang quản trị thiết bị – kiểm tra xem có cố ý mở không.', en: 'Web / proxy / device admin – check whether it is intentional.' },
  { p: 8291, n: 'Winbox', r: 1, vi: 'Quản trị MikroTik – không nên mở ra Internet.', en: 'MikroTik admin – should not face the Internet.' },
  { p: 8443, n: 'HTTPS-alt', r: 0, vi: 'Web có mã hoá / trang quản trị thiết bị.', en: 'Encrypted web / device admin page.' },
  { p: 9200, n: 'Elasticsearch', r: 2, vi: 'Elasticsearch không xác thực – nguồn rò rỉ dữ liệu phổ biến.', en: 'Unauthenticated Elasticsearch – a common data-leak source.' },
  { p: 27017, n: 'MongoDB', r: 2, vi: 'MongoDB mở ra Internet – hay bị xoá dữ liệu đòi tiền chuộc.', en: 'MongoDB exposed – frequently wiped for ransom.' },
];
export const MAX_PORTS = 20;
/** "22, 80,443" + cổng tuỳ chọn → danh sách cổng hợp lệ (bỏ trùng); cổng 25 bị Cloudflare chặn kết nối ra nên không nhận */
export function parsePorts(list, custom) {
  const out = [];
  for (const x of String(list || '').split(',')) {
    const t = x.trim();
    if (!t) continue;
    if (!/^\d{1,5}$/.test(t) || !PORTS.some((q) => q.p === +t)) return { error: 'ports' };
    if (!out.includes(+t)) out.push(+t);
  }
  if (custom != null && String(custom).trim() !== '') {
    const c = String(custom).trim();
    if (!/^\d{1,5}$/.test(c) || +c < 1 || +c > 65535 || +c === 25) return { error: 'custom' };
    if (!out.includes(+c)) out.push(+c);
  }
  if (!out.length) return { error: 'ports' };
  if (out.length > MAX_PORTS + 1) return { error: 'toomany' };
  return { ports: out };
}
