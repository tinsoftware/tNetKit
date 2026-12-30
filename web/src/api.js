// tNetKit web – các API phía Worker (/api/v1/…): IP của tôi, DNS, kiểm tra web, WHOIS (RDAP), kiểm tra cổng mở (chỉ IP của người xem).
// Nguyên tắc: chỉ GET, kiểm tra đầu vào chặt, chặn địa chỉ nội bộ (SSRF), timeout ≤ 8 giây, giới hạn lượt theo IP (bộ nhớ isolate),
// trả JSON { ok, … } – lỗi { ok:false, code, msg }. Không lưu nhật ký truy vấn hay IP người dùng.
// Kiểm thử: env.TNK_FETCH (fetch giả), env.TNK_CONNECT (connect giả thay cloudflare:sockets) – xem test/worker.test.js.
import { parseIPv4, parseIPv6, ip4str, compress6, isBlockedIp, parsePorts, PORTS } from '../public/net.js';
import { mailCheck, mailDomainOf, txtJoin } from './mail.js';

export const UA = 'tNetKit-web/0.1 (+https://tnetkit.tinsoftware.net)';
const DOH = 'https://cloudflare-dns.com/dns-query';
const RDAP = 'https://rdap.org/';
export const DNS_TYPES = ['A', 'AAAA', 'MX', 'TXT', 'NS', 'CNAME', 'SOA', 'SRV', 'CAA', 'PTR'];
const TYPE_NUM = { 1: 'A', 2: 'NS', 5: 'CNAME', 6: 'SOA', 12: 'PTR', 15: 'MX', 16: 'TXT', 28: 'AAAA', 33: 'SRV', 257: 'CAA', 43: 'DS', 46: 'RRSIG', 48: 'DNSKEY', 65: 'HTTPS' };
const RCODE = ['NOERROR', 'FORMERR', 'SERVFAIL', 'NXDOMAIN', 'NOTIMP', 'REFUSED'];
const TIMEOUT = 8000;

// ── giới hạn lượt (theo IP, trong bộ nhớ isolate – mỗi máy chủ Cloudflare một bảng riêng, đủ để chặn lạm dụng đơn giản) ──
export const LIMITS = { myip: [60, 60], dns: [60, 60], http: [20, 60], whois: [20, 60], ports: [5, 600], mail: [10, 60] }; // [số lượt, giây]
const hits = new Map();
export function _resetRate() { hits.clear(); }
function rate(kind, ip, now = Date.now()) {
  const [max, sec] = LIMITS[kind], key = kind + '|' + ip, win = sec * 1000;
  const arr = (hits.get(key) || []).filter((t) => now - t < win);
  if (arr.length >= max) { hits.set(key, arr); return Math.ceil((arr[0] + win - now) / 1000); }
  arr.push(now); hits.set(key, arr);
  if (hits.size > 20000) for (const k of hits.keys()) { hits.delete(k); if (hits.size < 15000) break; } // không để phình bộ nhớ
  return 0;
}

const SEC = { 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'strict-origin-when-cross-origin', 'X-Frame-Options': 'DENY' };
export const json = (obj, status = 200, extra = {}) => new Response(JSON.stringify(obj), {
  status, headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...SEC, ...extra },
});
const fail = (code, msg, status = 400, extra) => json({ ok: false, code, msg }, status, extra);
const clientIp = (req) => (req.headers.get('cf-connecting-ip') || '').trim();
const timeoutSignal = (ms) => (AbortSignal.timeout ? AbortSignal.timeout(ms) : undefined);
const isTimeout = (e) => e && (e.name === 'TimeoutError' || e.name === 'AbortError');

/** Tên miền hợp lệ (ASCII / punycode), có ít nhất 1 dấu chấm; cho phép _ (bản ghi _dmarc, _sip._tcp…) khi allowUnderscore */
export function validHost(name, allowUnderscore = false) {
  const s = String(name || '').toLowerCase().replace(/\.$/, '');
  if (!s || s.length > 253 || !s.includes('.')) return false;
  const re = allowUnderscore ? /^(?!-)[a-z0-9_-]{1,63}(?<!-)$/ : /^(?!-)[a-z0-9-]{1,63}(?<!-)$/;
  return s.split('.').every((l) => re.test(l)) && !/^\d+$/.test(s.split('.').pop());
}
/** Chuẩn hoá tên (bỏ http://, đường dẫn; Unicode → punycode) */
export function normHost(q) {
  let s = String(q || '').trim();
  if (!s || s.length > 300) return '';
  s = s.replace(/^[a-z][a-z0-9+.-]*:\/\//i, '').replace(/[/?#].*$/, '').replace(/\.$/, '');
  if (/^\[.*\]$/.test(s) || parseIPv6(s) != null) return s.replace(/^\[|\]$/g, '');
  try { return new URL('http://' + s).hostname.toLowerCase(); } catch { return ''; }
}
/** Tên máy cấm kiểm tra từ máy chủ: localhost, mạng nội bộ, tên một nhãn */
export function blockedName(host) {
  const h = String(host || '').toLowerCase().replace(/\.$/, '');
  if (!h.includes('.')) return true;
  return /(^|\.)(localhost|local|lan|internal|intranet|home|corp|home\.arpa|localdomain|test|invalid|example|onion)$/.test(h);
}
const ipVer = (s) => (parseIPv4(s) != null ? 4 : parseIPv6(s) != null ? 6 : 0);
/** IP → tên tra ngược (in-addr.arpa / ip6.arpa) */
export function reverseName(ip) {
  const v4 = parseIPv4(ip);
  if (v4 != null) return ip4str(v4).split('.').reverse().join('.') + '.in-addr.arpa';
  const v6 = parseIPv6(ip);
  if (v6 == null) return '';
  return v6.toString(16).padStart(32, '0').split('').reverse().join('.') + '.ip6.arpa';
}

/** Gọi DNS-over-HTTPS (JSON) – trả đối tượng JSON gốc */
async function doh(env, name, type, signal) {
  const f = env.TNK_FETCH || fetch;
  const r = await f(DOH + '?name=' + encodeURIComponent(name) + '&type=' + type, { headers: { accept: 'application/dns-json', 'user-agent': UA }, signal });
  if (!r.ok) throw Object.assign(new Error('DoH HTTP ' + r.status), { up: true });
  return r.json();
}

// ── 1. IP của tôi ──
function myip(req) {
  const ip = clientIp(req), cf = req.cf || {};
  return json({
    ok: true, ip, v: ipVer(ip), asn: cf.asn || null, org: cf.asOrganization || '', country: cf.country || '', city: cf.city || '',
    region: cf.region || '', timezone: cf.timezone || '', http: cf.httpProtocol || '', tls: cf.tlsVersion || '',
    ua: (req.headers.get('user-agent') || '').slice(0, 300),
  });
}

// ── 2. Tra DNS ──
async function dns(req, env, url) {
  let name = String(url.searchParams.get('name') || '').trim();
  let type = String(url.searchParams.get('type') || 'A').toUpperCase();
  if (!DNS_TYPES.includes(type)) return fail('input', 'type');
  const h = normHost(name);
  if (ipVer(h)) { name = reverseName(h); type = 'PTR'; } // nhập IP → tra ngược
  else if (type === 'PTR' && /\.(in-addr|ip6)\.arpa$/i.test(name)) name = name.toLowerCase().replace(/\.$/, '');
  else { name = h; if (!validHost(name, true)) return fail('input', 'name'); }
  const t0 = Date.now();
  const j = await doh(env, name, type, timeoutSignal(TIMEOUT));
  const map = (a) => (Array.isArray(a) ? a.slice(0, 100).map((x) => ({ name: String(x.name || ''), type: TYPE_NUM[x.type] || String(x.type), ttl: x.TTL | 0, data: String(x.data || '').slice(0, 2000) })) : []);
  return json({ ok: true, name, type, status: RCODE[j.Status] || String(j.Status), ad: !!j.AD, answers: map(j.Answer), authority: map(j.Authority), ms: Date.now() - t0 });
}

// ── 3. Kiểm tra web: chuyển hướng, mã trả lời, tiêu đề bảo mật, điểm A–F ──
const WEB_PORTS = ['', '80', '443', '8080', '8443'];
/** URL người dùng nhập → URL an toàn để gọi, hoặc { error } */
export function checkUrl(input) {
  let s = String(input || '').trim();
  if (!s || s.length > 2000) return { error: 'url' };
  if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(s)) s = 'https://' + s;
  let u;
  try { u = new URL(s); } catch { return { error: 'url' }; }
  if (u.protocol !== 'http:' && u.protocol !== 'https:') return { error: 'scheme' };
  if (u.username || u.password) return { error: 'url' };
  if (!WEB_PORTS.includes(u.port)) return { error: 'port' };
  const host = u.hostname.replace(/^\[|\]$/g, '');
  if (ipVer(host)) { if (isBlockedIp(host)) return { error: 'blocked' }; } else if (!validHost(host) || blockedName(host)) return { error: 'blocked' };
  u.hash = '';
  return { url: u };
}
/** Tên miền phân giải ra IP nội bộ → chặn (giảm rủi ro DNS rebinding) */
async function resolvesPrivate(env, host, signal) {
  if (ipVer(host)) return false;
  for (const t of ['A', 'AAAA']) {
    const j = await doh(env, host, t, signal).catch(() => null);
    for (const a of (j && j.Answer) || []) if ((a.type === 1 || a.type === 28) && isBlockedIp(String(a.data))) return true;
  }
  return false;
}
export const SEC_HEADERS = ['strict-transport-security', 'content-security-policy', 'x-content-type-options', 'x-frame-options', 'referrer-policy', 'permissions-policy'];
const SHOW_HEADERS = ['server', 'content-type', 'content-length', 'cache-control', 'location', 'x-powered-by', 'alt-svc', 'cross-origin-opener-policy', 'cross-origin-resource-policy', 'cross-origin-embedder-policy', ...SEC_HEADERS];
/** Chấm điểm tiêu đề bảo mật của trang cuối – trả { score, grade, checks:[{id, ok}] } */
export function gradeHeaders(finalUrl, hdr, startedHttp, upgraded) {
  const g = (k) => String(hdr[k] || '');
  const https = String(finalUrl).startsWith('https:');
  const csp = g('content-security-policy');
  const checks = [
    { id: 'https', ok: https, w: 25 },
    { id: 'hsts', ok: https && /max-age=\s*"?([1-9]\d{5,})/i.test(g('strict-transport-security')), w: 15 },
    { id: 'csp', ok: !!csp, w: 20 },
    { id: 'xcto', ok: /nosniff/i.test(g('x-content-type-options')), w: 10 },
    { id: 'frame', ok: /deny|sameorigin/i.test(g('x-frame-options')) || /frame-ancestors/i.test(csp), w: 10 },
    { id: 'referrer', ok: !!g('referrer-policy') && !/unsafe-url/i.test(g('referrer-policy')), w: 10 },
    { id: 'permissions', ok: !!g('permissions-policy'), w: 10 },
  ];
  if (startedHttp) checks.push({ id: 'upgrade', ok: upgraded, w: 0 });
  let score = checks.reduce((s, c) => s + (c.ok ? c.w : 0), 0);
  if (!https) score = Math.min(score, 29);
  const grade = score >= 90 ? 'A' : score >= 75 ? 'B' : score >= 60 ? 'C' : score >= 45 ? 'D' : score >= 30 ? 'E' : 'F';
  return { score, grade, checks: checks.map(({ id, ok }) => ({ id, ok })) };
}
async function http(req, env, url) {
  const c = checkUrl(url.searchParams.get('url'));
  if (c.error) return fail(c.error === 'blocked' ? 'blocked' : 'input', c.error);
  const f = env.TNK_FETCH || fetch, signal = timeoutSignal(TIMEOUT), t0 = Date.now();
  const hops = [];
  let cur = c.url, last = null;
  const startedHttp = cur.protocol === 'http:';
  for (let i = 0; i <= 8; i++) {
    if (i > 0) { const cc = checkUrl(cur.href); if (cc.error) { hops.push({ url: cur.href, blocked: true }); break; } cur = cc.url; }
    if (await resolvesPrivate(env, cur.hostname, signal)) { hops.push({ url: cur.href, blocked: true }); break; }
    const t1 = Date.now();
    const r = await f(cur.href, { method: 'GET', redirect: 'manual', headers: { 'user-agent': UA, accept: 'text/html,*/*;q=0.8' }, signal });
    try { r.body && (await r.body.cancel()); } catch { /* đã đóng */ }
    const hdr = {};
    for (const k of SHOW_HEADERS) { const v = r.headers.get(k); if (v != null) hdr[k] = v.slice(0, 1000); }
    const loc = r.headers.get('location');
    last = { url: cur.href, status: r.status, ms: Date.now() - t1, headers: hdr };
    hops.push(last);
    if (!(r.status >= 300 && r.status < 400 && loc)) break;
    if (i === 8) { last.tooMany = true; break; }
    try { cur = new URL(loc, cur); } catch { break; }
  }
  if (!last) return fail('blocked', 'blocked');
  const upgraded = startedHttp && hops.some((h) => h.url && h.url.startsWith('https:') && h.status);
  const finalUrl = last.url;
  return json({ ok: true, url: c.url.href, final: finalUrl, status: last.status, hops, ms: Date.now() - t0, blockedHop: hops.some((h) => h.blocked), ...gradeHeaders(finalUrl, last.headers, startedHttp, upgraded) });
}

// ── 4. WHOIS qua RDAP (rdap.org chuyển tiếp tới máy chủ RDAP của nhà đăng ký / RIR) ──
const vcardFn = (e) => {
  const v = e && e.vcardArray && e.vcardArray[1];
  if (!Array.isArray(v)) return '';
  const fn = v.find((x) => x[0] === 'fn') || v.find((x) => x[0] === 'org');
  return fn ? String(Array.isArray(fn[3]) ? fn[3].join(' ') : fn[3]).slice(0, 200) : '';
};
const vcardCountry = (e) => {
  const v = e && e.vcardArray && e.vcardArray[1];
  const adr = Array.isArray(v) && v.find((x) => x[0] === 'adr');
  return adr && Array.isArray(adr[3]) ? String(adr[3][6] || '').slice(0, 60) : '';
};
function entitiesByRole(list, role, out = []) {
  for (const e of Array.isArray(list) ? list : []) {
    if (Array.isArray(e.roles) && e.roles.includes(role)) out.push(e);
    if (e.entities) entitiesByRole(e.entities, role, out);
  }
  return out;
}
const ev = (j, action) => { const e = (j.events || []).find((x) => x.eventAction === action); return e ? String(e.eventDate || '') : ''; };
/** Tóm tắt kết quả RDAP gốc thành vài trường dễ đọc */
export function summarizeRdap(kind, j) {
  const firstName = (role) => entitiesByRole(j.entities, role).map(vcardFn).find(Boolean) || '';
  const s = { name: String(j.name || j.ldhName || j.handle || '').slice(0, 200), handle: String(j.handle || '').slice(0, 100), status: (j.status || []).slice(0, 10).map(String),
    registered: ev(j, 'registration'), changed: ev(j, 'last changed'), expires: ev(j, 'expiration'),
    registrant: firstName('registrant'), registrar: firstName('registrar'), country: String(j.country || '') || vcardCountry(entitiesByRole(j.entities, 'registrant')[0]) };
  if (kind === 'domain') {
    s.name = String(j.ldhName || s.name).toLowerCase();
    s.unicode = String(j.unicodeName || '');
    s.nameservers = (j.nameservers || []).slice(0, 13).map((n) => String(n.ldhName || '').toLowerCase()).filter(Boolean);
    s.dnssec = j.secureDNS ? !!j.secureDNS.delegationSigned : null;
  } else if (kind === 'ip') {
    s.range = j.startAddress && j.endAddress ? j.startAddress + ' – ' + j.endAddress : '';
    s.cidr = (j.cidr0_cidrs || []).slice(0, 8).map((c) => (c.v4prefix || c.v6prefix) + '/' + c.length);
    s.type = String(j.type || '');
    s.parent = String(j.parentHandle || '');
  } else if (kind === 'autnum') {
    s.range = j.startAutnum != null ? 'AS' + j.startAutnum + (j.endAutnum && j.endAutnum !== j.startAutnum ? ' – AS' + j.endAutnum : '') : '';
    s.type = String(j.type || '');
  }
  if (!s.registrant) s.registrant = firstName('administrative') || '';
  // cố ý không trả email / số điện thoại liên hệ trong vCard
  return s;
}
/** Nhập → { kind, path } cho rdap.org hoặc { error } */
export function rdapTarget(q) {
  const s = String(q || '').trim();
  if (!s || s.length > 260) return { error: 'input' };
  const as = /^as(\d{1,10})$/i.exec(s) || /^(\d{1,10})$/.exec(s);
  if (as) { const n = +as[1]; return n > 0 && n < 4294967296 ? { kind: 'autnum', path: 'autnum/' + n, q: 'AS' + n } : { error: 'input' }; }
  const h = normHost(s);
  if (parseIPv4(h) != null) return { kind: 'ip', path: 'ip/' + ip4str(parseIPv4(h)), q: ip4str(parseIPv4(h)) };
  if (parseIPv6(h) != null) { const c = compress6(parseIPv6(h)); return { kind: 'ip', path: 'ip/' + c, q: c }; }
  if (!validHost(h)) return { error: 'input' };
  return { kind: 'domain', path: 'domain/' + h, q: h };
}
async function whois(req, env, url) {
  const t = rdapTarget(url.searchParams.get('q'));
  if (t.error) return fail('input', 'q');
  const f = env.TNK_FETCH || fetch, t0 = Date.now();
  const r = await f(RDAP + t.path, { headers: { accept: 'application/rdap+json, application/json', 'user-agent': UA }, redirect: 'follow', signal: timeoutSignal(TIMEOUT) });
  if (r.status === 404) return fail('nodata', 'not found', 404);
  if (!r.ok) return fail('upstream', 'RDAP HTTP ' + r.status, 502);
  const j = await r.json();
  return json({ ok: true, kind: t.kind, query: t.q, source: String(r.url || RDAP + t.path), summary: summarizeRdap(t.kind, j), ms: Date.now() - t0 });
}

// ── 5. Kiểm tra cổng mở ra Internet – CHỈ tới IP công cộng của chính người đang xem (CF-Connecting-IP) ──
async function probe(connect, host, port, ms) {
  let sock;
  const t0 = Date.now();
  try {
    sock = connect({ hostname: host, port }, { secureTransport: 'off', allowHalfOpen: false });
    let to;
    const timer = new Promise((_, rej) => { to = setTimeout(() => rej(Object.assign(new Error('timeout'), { name: 'TimeoutError' })), ms); });
    try { await Promise.race([sock.opened, timer]); } finally { clearTimeout(to); }
    return { port, open: true, ms: Date.now() - t0 };
  } catch (e) {
    return { port, open: false, timeout: isTimeout(e) };
  } finally {
    try { sock && sock.close && (await Promise.race([sock.close(), new Promise((r) => setTimeout(r, 300))])); } catch { /* đã đóng */ }
  }
}
async function ports(req, env, url) {
  // chỉ gọi từ chính trang (fetch có tiêu đề riêng → trang khác không gọi hộ được vì CORS)
  if (req.headers.get('x-tnk-web') !== '1') return fail('forbidden', 'x-tnk-web', 403);
  const ip = clientIp(req);
  if (!ipVer(ip)) return fail('noip', 'no client ip', 400);
  if (isBlockedIp(ip)) return fail('private', 'private ip', 400);
  if (url.searchParams.has('host') || url.searchParams.has('ip')) return fail('forbidden', 'only your own ip', 403);
  const p = parsePorts(url.searchParams.get('ports'), url.searchParams.get('custom'));
  if (p.error) return fail('input', p.error);
  let connect = env.TNK_CONNECT;
  if (!connect) ({ connect } = await import('cloudflare:sockets'));
  const per = Math.min(3000, Number(env.TNK_PORT_TIMEOUT) || 3000), t0 = Date.now();
  const out = [], queue = [...p.ports];
  const worker = async () => { while (queue.length) { const port = queue.shift(); out.push(await probe(connect, ip, port, per)); } };
  await Promise.all(Array.from({ length: Math.min(6, queue.length) }, worker));
  out.sort((a, b) => a.port - b.port);
  return json({ ok: true, ip, v: ipVer(ip), results: out.map((r) => ({ ...r, svc: (PORTS.find((x) => x.p === r.port) || {}).n || '', risk: (PORTS.find((x) => x.p === r.port) || {}).r ?? null })), ms: Date.now() - t0 });
}

// ── 6. Kiểm tra email tên miền: MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI (src/mail.js) qua DoH; chính sách MTA-STS chỉ tải
// https://mta-sts.<tên miền>/.well-known/mta-sts.txt (không theo chuyển hướng – RFC 8461 §3.3, ≤ 64 KB, chặn tên trỏ về IP nội bộ) ──
const RTYPE = { A: 1, NS: 2, CNAME: 5, MX: 15, TXT: 16, AAAA: 28 };
async function readCapped(r, max) {
  if (!r.body || !r.body.getReader) return (await r.text()).slice(0, max);
  const rd = r.body.getReader(), dec = new TextDecoder();
  let out = '', n = 0;
  for (;;) {
    const { done, value } = await rd.read();
    if (done) break;
    n += value.length;
    if (n > max) { try { await rd.cancel(); } catch { /* đã đóng */ } throw Object.assign(new Error('too big'), { big: true }); }
    out += dec.decode(value, { stream: true });
  }
  return out + dec.decode();
}
async function mail(req, env, url) {
  const domain = mailDomainOf(url.searchParams.get('domain'));
  if (!domain || !validHost(domain, true) || blockedName(domain)) return fail('input', 'domain');
  const lang = url.searchParams.get('lang') === 'en' ? 'en' : 'vi';
  const dkim = String(url.searchParams.get('dkim') || '').slice(0, 200);
  const signal = timeoutSignal(TIMEOUT * 2), t0 = Date.now(), f = env.TNK_FETCH || fetch;
  const q = async (name, type) => {
    const j = await doh(env, name, type, signal);
    if (j.Status === 3) return { st: 2, recs: [] };
    if (j.Status !== 0) return { st: 3, recs: [] };
    const ans = Array.isArray(j.Answer) ? j.Answer : [];
    const recs = ans.filter((a) => a.type === RTYPE[type]).map((a) => (type === 'TXT' ? txtJoin(a.data) : String(a.data || '')));
    const cn = ans.find((a) => a.type === 5 && String(a.name || '').replace(/\.$/, '').toLowerCase() === name.toLowerCase());
    return { st: recs.length ? 0 : 1, recs, alias: cn ? String(cn.data || '').replace(/\.$/, '') : '' };
  };
  const fetchPolicy = async (d) => {
    const host = 'mta-sts.' + d;
    if (!validHost(host) || blockedName(host) || (await resolvesPrivate(env, host, signal))) return { ok: false, err: 'blocked' };
    const r = await f('https://' + host + '/.well-known/mta-sts.txt', { method: 'GET', redirect: 'manual', headers: { 'user-agent': UA, accept: 'text/plain' }, signal });
    if (r.status !== 200) { try { r.body && (await r.body.cancel()); } catch { /* đã đóng */ } return { ok: false, err: 'HTTP ' + r.status }; }
    try { return { ok: true, body: await readCapped(r, 65536) }; } catch (e) { return { ok: false, err: e.big ? '> 64 KB' : 'read' }; }
  };
  const res = await mailCheck(domain, { q, fetchPolicy, dkim, lang });
  if (!res.ok) return res.code === 'nxdomain' ? fail('nodata', 'nxdomain', 404) : fail('upstream', 'dns', 502);
  return json({ ...res, ms: Date.now() - t0 });
}

const ROUTES = { myip, dns, http, whois, ports, mail };
/** Điều phối /api/v1/<tên> (trừ status – ở worker.js) */
export async function handleApi(req, env, url, name) {
  // chỉ khoá riêng của ROUTES – /api/v1/toString, /api/v1/constructor… trước đây lấy hàm của Object.prototype → lỗi 500
  const fn = Object.hasOwn(ROUTES, name) ? ROUTES[name] : null;
  if (!fn) return fail('notfound', 'not found', 404);
  if (req.method !== 'GET' && req.method !== 'HEAD') return fail('method', 'GET only', 405, { Allow: 'GET' });
  const wait = rate(name, clientIp(req) || 'none');
  if (wait) return fail('rate', 'too many requests', 429, { 'Retry-After': String(wait) });
  try {
    return await fn(req, env, url);
  } catch (e) {
    if (isTimeout(e)) return fail('timeout', 'timeout', 504);
    console.log('api', name, String(e && e.message));
    return fail('upstream', 'upstream error', 502);
  }
}
