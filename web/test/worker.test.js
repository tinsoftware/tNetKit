// Kiểm thử bản web (không cần mạng – DNS / RDAP / HTTP dùng fetch giả, kiểm tra cổng dùng connect giả): node --test test/
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/worker.js';
import { T, CSP, TOOLS } from '../src/page.js';
import { _resetRate, checkUrl, gradeHeaders, rdapTarget, summarizeRdap, reverseName, validHost, blockedName } from '../src/api.js';
import { fmtNum, subnet4, split4, subnet6, parseIPv6, compress6, isBlockedIp, parseMac, macInfo, vendorOf, parsePorts, ip4str } from '../public/net.js';
import { normalize, autoLayout, exportSvg, sampleDoc, TYPES } from '../public/netmap.js';
import { ARTICLES, TOPICS, artPath, topicPath, articleById, toolPath } from '../src/articles.js';
import { ICONS } from '../public/icons.js';

const BASE = { basic: {}, zones: null };
const ORIGIN = 'https://tnetkit.tinsoftware.net';
const get = (path, init = {}, env = {}) => worker.fetch(new Request(ORIGIN + path, init), { TNK_BASIC: BASE, ...env });
const IP = { 'cf-connecting-ip': '203.0.113.7' };
const jres = (obj, status = 200, headers = {}) => new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json', ...headers } });
beforeEach(() => _resetRate());

test('trang vi / en: index, CSP chỉ script cùng trang, JSON-LD (WebApplication + FAQPage + BreadcrumbList), cấu hình app', async () => {
  for (const [p, lang] of [['/', 'vi'], ['/en', 'en']]) {
    const r = await get(p);
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('content-security-policy'), CSP);
    assert.match(CSP, /script-src 'self'(;|$)/); assert.match(CSP, /connect-src 'self'(;|$)/);
    assert.equal(r.headers.get('x-frame-options'), 'DENY');
    const html = await r.text();
    assert.match(html, new RegExp(`<html lang="${lang}"`));
    assert.doesNotMatch(html, /<script>(?!\s*<\/script>)/); // không script nội tuyến
    assert.match(html, /<script type="module" src="\/app.js">/);
    assert.match(html, /<b>t<\/b><i>NetKit<\/i>/);
    assert.match(html, /tinsoftware\.net\/(en\/)?app\/tnetkit#plat/);
    assert.match(html, /oui-data/);
    const ld = JSON.parse(html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1]);
    assert.deepEqual(ld['@graph'].map((x) => x['@type']), ['Organization', 'WebApplication', 'FAQPage', 'BreadcrumbList']);
    assert.equal(ld['@graph'][2].mainEntity.length, T[lang].faq.length);
    assert.equal((html.match(/<details class="box">/g) || []).length, T[lang].faq.length);
    for (const t of TOOLS) assert.match(html, new RegExp(`data-t="${t}"`));
    const cfg = JSON.parse(html.match(/<script type="application\/json" id="cfg">([\s\S]*?)<\/script>/)[1]);
    assert.equal(cfg.lang, lang);
    assert.deepEqual(Object.keys(cfg).sort(), Object.keys({ lang, ...T.vi.app, tools: 1, intro: 1 }).sort());
  }
  const deep = (o) => Object.entries(o).flatMap(([k, v]) => (v && typeof v === 'object' && !Array.isArray(v) ? deep(v).map((x) => k + '.' + x) : [k])).sort();
  assert.deepEqual(deep(T.en.app), deep(T.vi.app));
  assert.deepEqual(Object.keys(T.en.tools), Object.keys(T.vi.tools));
  assert.equal(T.en.faq.length, T.vi.faq.length);
  assert.deepEqual(Object.keys(T.vi.app.nTypes).sort(), Object.keys(TYPES).sort());
  // ?t= mở sẵn công cụ
  const html = await (await get('/?t=dns')).text();
  assert.match(html, /<a href="\/\?t=dns" data-t="dns" class="on"/); assert.match(html, /id="app" data-t="dns"/);
  assert.match(await (await get('/?t=xxx')).text(), /id="app" data-t="subnet"/);
});

test('cấu hình quản trị: SEO, noindex, mã chèn, ads.txt, robots, sitemap, llms.txt', async () => {
  const A = { basic: { seoTitle: 'Tiêu đề QT', noindex: true, adsTxt: 'google.com, pub-1, DIRECT', headCode: '<script async src="https://pagead2.googlesyndication.com/x.js"></script>' }, zones: { top: '<i id="zt"></i>' } };
  const r = await get('/', {}, { TNK_BASIC: A }), html = await r.text();
  assert.match(html, /<title>Tiêu đề QT<\/title>/); assert.equal(r.headers.get('x-robots-tag'), 'noindex, nofollow');
  assert.match(r.headers.get('content-security-policy'), /script-src 'self' 'unsafe-inline' https:\/\/pagead2/);
  assert.match(html, /zone-top/);
  assert.doesNotMatch(await (await get('/en', {}, { TNK_BASIC: A })).text(), /Tiêu đề QT/);
  assert.equal(await (await get('/ads.txt', {}, { TNK_BASIC: A })).text(), 'google.com, pub-1, DIRECT\n');
  assert.equal(await (await get('/robots.txt', {}, { TNK_BASIC: A })).text(), 'User-agent: *\nDisallow: /\n');
  assert.equal((await get('/ads.txt')).status, 404);
  const rb = await (await get('/robots.txt')).text();
  assert.match(rb, /Disallow: \/api\//); assert.match(rb, /Sitemap: https:\/\/tnetkit\.tinsoftware\.net\/sitemap\.xml/);
  const sm = await (await get('/sitemap.xml')).text();
  assert.equal((sm.match(/<url>/g) || []).length, (ARTICLES.length + TOPICS.length + 2) * 2); assert.match(sm, /hreflang="en"/);
  const ll = await (await get('/llms.txt')).text();
  assert.match(ll, /# tNetKit/); assert.match(ll, /\?t=map/);
});

test('cấu hình quản trị: mô tả, từ khoá, ảnh chia sẻ, Disallow, sơ đồ trang bỏ / thêm, khu vực chèn mid / foot / css / js', async () => {
  const A = { basic: { seoDesc: 'Mô tả QT', keywords: 'kw-qt', ogImage: 'https://tinsoftware.net/og-qt.jpg', robots: ['/rieng/'], smOff: ['/en'], smAdd: ['/?t=map'], bodyCode: '<b id="bc"></b>', footCode: '<b id="fc"></b>' },
    zones: { mid: '<i id="zm"></i>', foot: '<i id="zf"></i>', css: '.zq{color:red}', js: 'window.zq=1' } };
  const r = await get('/', {}, { TNK_BASIC: A }), html = await r.text();
  assert.match(html, /content="Mô tả QT"/); assert.match(html, /kw-qt/); assert.match(html, /og-qt\.jpg/);
  assert.match(html, /zone-mid/); assert.match(html, /zone-foot/); assert.match(html, /\.zq\{color:red\}/); assert.match(html, /window\.zq=1/);
  assert.match(html, /id="bc"/); assert.match(html, /id="fc"/);
  assert.match(r.headers.get('content-security-policy'), /'unsafe-inline'/);
  assert.match(await (await get('/robots.txt', {}, { TNK_BASIC: A })).text(), /Disallow: \/rieng\//);
  const sm = await (await get('/sitemap.xml', {}, { TNK_BASIC: A })).text();
  assert.doesNotMatch(sm, /<loc>https:\/\/tnetkit\.tinsoftware\.net\/en<\/loc>/); assert.match(sm, /\?t=map/);
});

test('định tuyến: status, chính sách, /en/…, 404 API, phương thức', async () => {
  const s = await (await get('/api/v1/status')).json();
  assert.equal(s.ok, true); assert.equal(s.index, true);
  assert.equal((await get('/api/x')).status, 404);
  assert.equal((await get('/api/v1/nope', { headers: IP })).status, 404);
  for (const n of ['toString', 'constructor', '__proto__', 'hasOwnProperty']) assert.equal((await get('/api/v1/' + n, { headers: IP })).status, 404, n);
  assert.equal((await get('/api/v1/dns?name=example.com', { method: 'POST', headers: IP })).status, 405);
  const pr = await get('/privacy');
  assert.equal(pr.status, 302); assert.equal(pr.headers.get('location'), 'https://tinsoftware.net/app/tnetkit/privacy');
  assert.equal((await get('/terms')).headers.get('location'), 'https://tinsoftware.net/app/tnetkit/terms');
  assert.equal((await get('/en/abc')).headers.get('location'), ORIGIN + '/en');
  assert.equal((await get('/', { method: 'POST' })).status, 405);
});

test('IP của tôi: lấy từ CF-Connecting-IP + request.cf', async () => {
  const req = new Request(ORIGIN + '/api/v1/myip', { headers: IP });
  Object.defineProperty(req, 'cf', { value: { asn: 64500, asOrganization: 'Example ISP', country: 'VN', city: 'Hanoi' } });
  const j = await (await worker.fetch(req, { TNK_BASIC: BASE })).json();
  assert.deepEqual([j.ok, j.ip, j.v, j.asn, j.org, j.country], [true, '203.0.113.7', 4, 64500, 'Example ISP', 'VN']);
});

test('DNS: kiểm tra đầu vào, gọi DoH đúng tham số, IP → PTR', async () => {
  const calls = [];
  const fake = async (u, init) => { calls.push([String(u), init.headers.accept]); return jres({ Status: 0, AD: true, Answer: [{ name: 'example.com.', type: 1, TTL: 300, data: '192.0.2.10' }] }); };
  const j = await (await get('/api/v1/dns?name=Example.COM&type=a', { headers: IP }, { TNK_FETCH: fake })).json();
  assert.equal(j.ok, true); assert.equal(j.status, 'NOERROR'); assert.equal(j.answers[0].type, 'A'); assert.equal(j.ad, true);
  assert.equal(calls[0][0], 'https://cloudflare-dns.com/dns-query?name=example.com&type=A'); assert.equal(calls[0][1], 'application/dns-json');
  const p = await (await get('/api/v1/dns?name=192.0.2.1&type=A', { headers: IP }, { TNK_FETCH: fake })).json();
  assert.equal(p.type, 'PTR'); assert.equal(p.name, '1.2.0.192.in-addr.arpa');
  assert.equal(reverseName('2001:db8::1'), '1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.8.b.d.0.1.0.0.2.ip6.arpa');
  for (const bad of ['name=&type=A', 'name=exa mple.com', 'name=example.com&type=ANY', 'name=-bad-.com', 'name=' + 'a'.repeat(300) + '.com']) {
    const r = await get('/api/v1/dns?' + bad, { headers: IP }, { TNK_FETCH: fake });
    assert.equal(r.status, 400, bad); assert.equal((await r.json()).code, 'input');
  }
  assert.ok(validHost('_dmarc.example.com', true)); assert.ok(!validHost('_dmarc.example.com'));
  const up = await (await get('/api/v1/dns?name=example.com', { headers: IP }, { TNK_FETCH: async () => new Response('x', { status: 503 }) })).json();
  assert.equal(up.code, 'upstream');
  const to = await (await get('/api/v1/dns?name=example.com', { headers: IP }, { TNK_FETCH: async () => { throw Object.assign(new Error('t'), { name: 'TimeoutError' }); } })).json();
  assert.equal(to.code, 'timeout');
});

test('kiểm tra web: chặn SSRF (IP nội bộ, localhost, .local, cổng lạ, lược đồ lạ)', async () => {
  for (const u of ['http://127.0.0.1', 'http://10.0.0.5/', 'https://192.168.1.1', 'http://169.254.169.254/latest/meta-data', 'http://[::1]/', 'http://[fd00::1]/', 'http://[::ffff:10.0.0.1]/',
    'http://localhost', 'http://printer.local', 'http://nas.lan', 'http://db.internal', 'http://intranet', 'http://100.64.0.1', 'http://0.0.0.0'])
    assert.equal(checkUrl(u).error, 'blocked', u);
  assert.equal(checkUrl('ftp://example.com').error, 'scheme');
  assert.equal(checkUrl('file:///etc/passwd').error, 'scheme');
  assert.equal(checkUrl('http://example.com:22').error, 'port');
  assert.equal(checkUrl('http://user:pw@example.com').error, 'url');
  assert.equal(checkUrl('example.com:8443/x').url.href, 'https://example.com:8443/x');
  assert.ok(blockedName('router.home.arpa')); assert.ok(!blockedName('example.com'));
  let called = 0;
  const r = await get('/api/v1/http?url=' + encodeURIComponent('http://192.168.1.1/'), { headers: IP }, { TNK_FETCH: async () => { called++; return jres({}); } });
  assert.equal(r.status, 400); assert.equal((await r.json()).code, 'blocked'); assert.equal(called, 0);
  // tên miền phân giải ra IP nội bộ → chặn
  const reb = async (u) => (String(u).startsWith('https://cloudflare-dns.com') ? jres({ Status: 0, Answer: [{ type: 1, data: '10.1.2.3' }] }) : jres({}));
  const j = await (await get('/api/v1/http?url=evil.example.com', { headers: IP }, { TNK_FETCH: reb })).json();
  assert.equal(j.ok, false); assert.equal(j.code, 'blocked');
  assert.ok(isBlockedIp('fe80::1') && isBlockedIp('192.0.2.1') && !isBlockedIp('8.8.8.8') && !isBlockedIp('2606:4700::1111'));
});

test('kiểm tra web: theo chuyển hướng (manual), chặn bước trỏ vào nội bộ, chấm điểm', async () => {
  const seen = [];
  const fake = async (u, init) => {
    u = String(u);
    if (u.startsWith('https://cloudflare-dns.com')) return jres({ Status: 0, Answer: [{ type: 1, data: '93.184.215.14' }] });
    seen.push([u, init.redirect]);
    if (u === 'http://example.com/') return new Response(null, { status: 301, headers: { location: 'https://example.com/' } });
    if (u === 'https://example.com/') return new Response('<html>', { status: 200, headers: { 'strict-transport-security': 'max-age=31536000', 'content-security-policy': "default-src 'self'; frame-ancestors 'none'", 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer', 'permissions-policy': 'camera=()' } });
    if (u === 'https://bad.example.com/') return new Response(null, { status: 302, headers: { location: 'http://127.0.0.1/admin' } });
    return new Response('no', { status: 404 });
  };
  const j = await (await get('/api/v1/http?url=http://example.com', { headers: IP }, { TNK_FETCH: fake })).json();
  assert.equal(j.ok, true); assert.equal(j.hops.length, 2); assert.equal(j.final, 'https://example.com/'); assert.equal(j.grade, 'A'); assert.equal(j.score, 100);
  assert.ok(seen.every(([, r]) => r === 'manual'));
  assert.ok(j.checks.find((c) => c.id === 'upgrade').ok);
  const b = await (await get('/api/v1/http?url=https://bad.example.com', { headers: IP }, { TNK_FETCH: fake })).json();
  assert.equal(b.blockedHop, true); assert.ok(!seen.some(([u]) => u.includes('127.0.0.1')));
  assert.equal(gradeHeaders('http://x.com/', {}, true, false).grade, 'F');
  assert.equal(gradeHeaders('https://x.com/', { 'x-content-type-options': 'nosniff' }).score, 35);
});

test('WHOIS (RDAP): nhận dạng tên miền / IP / AS, tóm tắt, không trả email', async () => {
  assert.deepEqual(rdapTarget('AS13335'), { kind: 'autnum', path: 'autnum/13335', q: 'AS13335' });
  assert.equal(rdapTarget('192.0.2.1').path, 'ip/192.0.2.1');
  assert.equal(rdapTarget('2001:DB8:0:0::1').path, 'ip/2001:db8::1');
  assert.equal(rdapTarget('https://Example.com/path').path, 'domain/example.com');
  assert.equal(rdapTarget('bad domain').error, 'input');
  const rd = { ldhName: 'EXAMPLE.COM', status: ['active'], events: [{ eventAction: 'registration', eventDate: '1995-08-14T04:00:00Z' }, { eventAction: 'expiration', eventDate: '2027-08-13T04:00:00Z' }],
    entities: [{ roles: ['registrar'], vcardArray: ['vcard', [['version', {}, 'text', '4.0'], ['fn', {}, 'text', 'Example Registrar'], ['email', {}, 'text', 'x@example.com']]] }],
    nameservers: [{ ldhName: 'A.IANA-SERVERS.NET' }], secureDNS: { delegationSigned: true } };
  let url;
  const j = await (await get('/api/v1/whois?q=example.com', { headers: IP }, { TNK_FETCH: async (u) => { url = String(u); return jres(rd); } })).json();
  assert.equal(url, 'https://rdap.org/domain/example.com');
  assert.equal(j.ok, true); assert.equal(j.summary.registrar, 'Example Registrar'); assert.deepEqual(j.summary.nameservers, ['a.iana-servers.net']);
  assert.equal(j.summary.dnssec, true); assert.equal(j.summary.expires, '2027-08-13T04:00:00Z');
  assert.doesNotMatch(JSON.stringify(j), /@example\.com/);
  const ip = summarizeRdap('ip', { startAddress: '192.0.2.0', endAddress: '192.0.2.255', cidr0_cidrs: [{ v4prefix: '192.0.2.0', length: 24 }], country: 'US', name: 'TEST-NET-1' });
  assert.equal(ip.range, '192.0.2.0 – 192.0.2.255'); assert.deepEqual(ip.cidr, ['192.0.2.0/24']);
  assert.equal((await (await get('/api/v1/whois?q=nope.example', { headers: IP }, { TNK_FETCH: async () => new Response('', { status: 404 }) })).json()).code, 'nodata');
  assert.equal((await get('/api/v1/whois?q=a%20b', { headers: IP })).status, 400);
});

test('cổng mở: chỉ IP của người xem, cần tiêu đề x-tnk-web, kiểm tra cổng, giới hạn lượt', async () => {
  const targets = [];
  const connect = ({ hostname, port }) => { targets.push(hostname + ':' + port); return { opened: port === 443 ? Promise.resolve() : port === 23 ? new Promise(() => {}) : Promise.reject(new Error('refused')), close: async () => {} }; };
  const env = { TNK_CONNECT: connect, TNK_PORT_TIMEOUT: 50 };
  // IP tài liệu (192.0.2.x, 203.0.113.x) bị coi là không công cộng → dùng một IP công cộng giả định; connect là giả nên không kết nối thật
  const ME = { 'cf-connecting-ip': '8.8.4.4' }, H = { ...ME, 'x-tnk-web': '1' };
  assert.equal((await get('/api/v1/ports?ports=443', { headers: ME }, env)).status, 403); // thiếu tiêu đề riêng
  assert.equal((await get('/api/v1/ports?ports=443&host=8.8.8.8', { headers: H }, env)).status, 403); // không cho chỉ định IP khác
  assert.equal((await (await get('/api/v1/ports?ports=443', { headers: { 'x-tnk-web': '1', 'cf-connecting-ip': '192.168.1.5' } }, env)).json()).code, 'private');
  _resetRate();
  const j = await (await get('/api/v1/ports?ports=443,23,3389&custom=8888', { headers: H }, env)).json();
  assert.equal(j.ok, true); assert.equal(j.ip, '8.8.4.4');
  assert.deepEqual(j.results.map((r) => [r.port, r.open]), [[23, false], [443, true], [3389, false], [8888, false]]);
  assert.ok(j.results.find((r) => r.port === 23).timeout);
  assert.equal(j.results.find((r) => r.port === 3389).risk, 2);
  assert.ok(targets.every((t) => t.startsWith('8.8.4.4:')));
  assert.equal((await (await get('/api/v1/ports?ports=12345', { headers: H }, env)).json()).code, 'input'); // không thuộc danh sách
  assert.equal((await (await get('/api/v1/ports?ports=80&custom=25', { headers: H }, env)).json()).code, 'input');
  // giới hạn 5 lần / 10 phút / IP
  _resetRate();
  for (let i = 0; i < 5; i++) assert.equal((await get('/api/v1/ports?ports=443', { headers: H }, env)).status, 200);
  const r = await get('/api/v1/ports?ports=443', { headers: H }, env);
  assert.equal(r.status, 429); assert.equal((await r.json()).code, 'rate'); assert.ok(+r.headers.get('retry-after') > 0);
  // IP khác không bị ảnh hưởng
  assert.equal((await get('/api/v1/ports?ports=443', { headers: { 'x-tnk-web': '1', 'cf-connecting-ip': '9.9.9.9' } }, env)).status, 200);
  assert.deepEqual(parsePorts('22,22,80', '').ports, [22, 80]);
  assert.equal(parsePorts(Array.from({ length: 22 }, (_, i) => i).join(','), '').error, 'ports');
});

test('subnet IPv4 / IPv6, định dạng số kiểu Việt', () => {
  const s = subnet4('192.168.1.10/26');
  assert.deepEqual([ip4str(s.network), ip4str(s.broadcast), ip4str(s.first), ip4str(s.last), s.hosts, ip4str(s.mask), ip4str(s.wildcard), s.kind],
    ['192.168.1.0', '192.168.1.63', '192.168.1.1', '192.168.1.62', 62, '255.255.255.192', '0.0.0.63', 'private']);
  assert.equal(subnet4('10.0.0.1 255.255.0.0').prefix, 16);
  assert.equal(subnet4('10.0.0.1/255.0.255.0').error, 'mask');
  assert.equal(subnet4('10.0.0.256/8').error, 'ip');
  assert.equal(subnet4('192.168.1.1').guessed, true);
  assert.equal(subnet4('192.168.1.1/31').hosts, 2); assert.equal(subnet4('8.8.8.8/32').hosts, 1); assert.equal(subnet4('8.8.8.8/32').kind, null);
  const sp = split4(subnet4('192.168.1.0/24').network, 24, 26);
  assert.equal(sp.count, 4); assert.equal(ip4str(sp.list[3].network), '192.168.1.192');
  assert.equal(split4(0, 8, 24).list.length, 256); assert.equal(split4(0, 8, 24).count, 65536);
  assert.equal(compress6(parseIPv6('2001:0db8:0000:0000:0000:ff00:0042:8329')), '2001:db8::ff00:42:8329');
  assert.equal(compress6(parseIPv6('2001:db8:0:1:0:0:0:1')), '2001:db8:0:1::1');
  assert.equal(compress6(parseIPv6('::ffff:192.0.2.1')), '::ffff:c000:201');
  const v6 = subnet6('2001:db8:abcd:12::1/48');
  assert.equal(v6.network, '2001:db8:abcd::'); assert.equal(v6.count, 2n ** 80n); assert.equal(v6.kind, 'doc');
  assert.equal(subnet6('fe80::1').kind, 'linklocal'); assert.equal(subnet6('1::2::3').error, 'ip'); assert.equal(subnet6('::1/129').error, 'mask');
  assert.equal(fmtNum(1234567), '1.234.567'); assert.equal(fmtNum(3.5, 1), '3,5'); assert.equal(fmtNum(1234, 0, 'en'), '1,234');
});

test('MAC: nhiều định dạng, MAC ngẫu nhiên, multicast, tra tiền tố dài nhất', () => {
  for (const m of ['00:1a:2b:3c:4d:5e', '00-1A-2B-3C-4D-5E', '001a.2b3c.4d5e', '001A2B3C4D5E']) assert.equal(parseMac(m), '001A2B3C4D5E', m);
  assert.equal(parseMac('00:1A:2B'), '001A2B');
  for (const m of ['00:1a:2b:3c:4d', 'zz:1a:2b:3c:4d:5e', '0:1:2:3:4:5', '001a2b:3c4d5e']) assert.equal(parseMac(m), null, m);
  const r = macInfo('DAA119000001'); assert.ok(r.local && !r.multicast);
  assert.ok(macInfo('01005E000001').multicast); assert.ok(macInfo('FFFFFFFFFFFF').broadcast);
  assert.equal(macInfo('001A2B3C4D5E').dot, '001a.2b3c.4d5e');
  const db = { '001A2B': 'Vendor L', '001A2B3': 'Vendor M', '001A2B3C4': 'Vendor S' };
  assert.equal(vendorOf(db, '001A2B3C4D5E'), 'Vendor S'); assert.equal(vendorOf(db, '001A2B3F0000'), 'Vendor M'); assert.equal(vendorOf(db, '001A2BFF0000'), 'Vendor L'); assert.equal(vendorOf(db, '112233445566'), '');
});

test('sơ đồ mạng: chuẩn hoá JSON chung, tự sắp xếp, xuất SVG', () => {
  const d = normalize({ app: 'tNetKit', kind: 'netmap', v: 1, title: 'T', nodes: [{ id: 'n1', type: 'router', label: 'R', x: 1, y: 2 }, { id: 'n1', type: 'toaster' }, { type: 'pc' }],
    links: [{ a: 'n1', b: 'n2', kind: 'fiber' }, { a: 'n2', b: 'n1' }, { a: 'n1', b: 'n1' }, { a: 'n1', b: 'zz' }] });
  assert.deepEqual(d.nodes.map((n) => [n.id, n.type]), [['n1', 'router'], ['n2', 'unknown'], ['n3', 'pc']]);
  assert.deepEqual(d.links, [{ a: 'n1', b: 'n2', kind: 'lan', label: '' }]);
  assert.deepEqual(Object.keys(d), ['app', 'kind', 'v', 'title', 'nodes', 'links']);
  assert.deepEqual(Object.keys(d.nodes[0]), ['id', 'type', 'label', 'ip', 'mac', 'vendor', 'note', 'x', 'y']);
  assert.throws(() => normalize({ kind: 'other', nodes: [] })); assert.throws(() => normalize([]));
  const s = sampleDoc('vi');
  const y = Object.fromEntries(s.nodes.map((n) => [n.type + ':' + n.id, n.y]));
  assert.ok(y['internet:n1'] < y['firewall:n2'] && y['firewall:n2'] < y['switch:n3'] && y['switch:n3'] < y['pc:n7']);
  const pos = new Set(s.nodes.map((n) => n.x + ',' + n.y)); assert.equal(pos.size, s.nodes.length); // không chồng nhau
  const many = { nodes: [{ id: 's', type: 'switch' }, ...Array.from({ length: 20 }, (_, i) => ({ id: 'p' + i, type: 'pc' }))], links: Array.from({ length: 20 }, (_, i) => ({ a: 's', b: 'p' + i })) };
  const m = normalize(many); assert.ok(Math.max(...m.nodes.map((n) => n.x)) - Math.min(...m.nodes.map((n) => n.x)) <= 6 * 130);
  autoLayout(m);
  const svg = exportSvg(s, { legend: { lan: 'LAN', wifi: 'Wi-Fi', wan: 'WAN', vpn: 'VPN' }, foot: 'tNetKit' });
  assert.match(svg, /^<\?xml/); assert.match(svg, /<svg xmlns="http:\/\/www.w3.org\/2000\/svg"/); assert.equal((svg.match(/class="nd"/g) || []).length, s.nodes.length);
  assert.doesNotMatch(exportSvg(normalize({ nodes: [{ id: 'x', label: '<script>', x: 0, y: 0 }] })), /<script>/);
});

test('blog: đủ trường, slug không trùng, rel hợp lệ, độ dài tiêu đề / mô tả, biểu tượng có sẵn, công cụ web đúng', () => {
  const ids = new Set(), slugs = { vi: new Set(), en: new Set() };
  for (const a of ARTICLES) {
    assert.ok(!ids.has(a.id), a.id); ids.add(a.id);
    assert.ok(TOPICS.some((t) => t.id === a.topic), a.id + ' topic');
    assert.ok(ICONS[a.icon], a.id + ' biểu tượng ' + a.icon);
    assert.ok(a.web ? TOOLS.includes(a.tool) : !a.tool, a.id + ' tool');
    for (const r of a.rel || []) assert.ok(articleById(r) && r !== a.id, a.id + ' rel ' + r);
    for (const L of ['vi', 'en']) {
      const c = a[L];
      for (const k of ['slug', 'name', 'title', 'desc', 'lead', 'cta']) assert.ok(c[k], `${a.id}.${L}.${k}`);
      assert.match(c.slug, /^[a-z0-9]+(-[a-z0-9]+)*$/, c.slug);
      assert.ok(!slugs[L].has(c.slug), c.slug); slugs[L].add(c.slug);
      assert.ok(c.desc.length <= 170, `${a.id}.${L}.desc ${c.desc.length}`);
      assert.ok(c.title.length <= 95, `${a.id}.${L}.title ${c.title.length}`);
      assert.ok(c.s.length >= 3 && c.faq.length >= 2, a.id + ' nội dung');
    }
    assert.equal(a.vi.s.length, a.en.s.length, a.id + ' số phần vi / en');
  }
  for (const t of TOPICS) { assert.ok(ARTICLES.some((a) => a.topic === t.id), t.id); assert.ok(ICONS[t.icon], t.id); }
  for (const n of ['book-open', 'calendar', 'arrow-right', 'globe', 'laptop', 'download', 'info']) assert.ok(ICONS[n], n);
});

test('blog: trang Blog, chuyên mục, từng bài – canonical, hreflang cặp, JSON-LD, 404, 301 slug ngôn ngữ kia, CSP', async () => {
  const O = ORIGIN;
  for (const L of ['vi', 'en']) {
    const r = await get(artPath(L));
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('content-security-policy'), CSP);
    const h = await r.text();
    assert.match(h, new RegExp(`<html lang="${L}"`));
    assert.ok(h.includes(`<link rel="canonical" href="${O}${artPath(L)}">`));
    for (const a of ARTICLES) assert.ok(h.includes(`href="${artPath(L, a)}"`), a.id);
    const ld = JSON.parse(h.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1]);
    assert.deepEqual(ld['@graph'].map((x) => x['@type']), ['Organization', 'CollectionPage', 'BreadcrumbList']);
    assert.doesNotMatch(h, /app\.js/);
    assert.match(h, /src="\/nav\.js"/);
    assert.match(h, /<b>t<\/b><i>NetKit<\/i>/);
  }
  for (const a of ARTICLES) {
    for (const L of ['vi', 'en']) {
      const r = await get(artPath(L, a));
      assert.equal(r.status, 200, artPath(L, a));
      const h = await r.text();
      assert.ok(h.includes(`hreflang="vi" href="${O}${artPath('vi', a)}"`));
      assert.ok(h.includes(`hreflang="en" href="${O}${artPath('en', a)}"`));
      assert.ok(h.includes('<meta property="og:type" content="article">'));
      const ld = JSON.parse(h.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1]);
      // bài có các bước { ol } → thêm đúng một HowTo (bước = các bước của phần đầu tiên có { ol }, trỏ về #m<n>)
      const ols = a[L].s.map(([, ...b]) => b.find((x) => x && Array.isArray(x.ol))), hi = ols.findIndex(Boolean);
      assert.deepEqual(ld['@graph'].map((x) => x['@type']), ['Organization', 'TechArticle', 'FAQPage', 'BreadcrumbList', ...(hi >= 0 ? ['HowTo'] : [])]);
      assert.equal(ld['@graph'][2].mainEntity.length, a[L].faq.length);
      if (hi >= 0) {
        const ht = ld['@graph'][4];
        assert.equal(ht.name, a[L].s[hi][0]); assert.equal(ht.step.length, ols[hi].ol.length);
        assert.ok(ht.step.every((x, k) => x['@type'] === 'HowToStep' && x.position === k + 1 && x.text === ols[hi].ol[k] && x.url === O + artPath(L, a) + '#m' + (hi + 1)));
        assert.ok(h.includes(`id="m${hi + 1}"`));
      }
      const tbs = a[L].s.flatMap(([, ...b]) => b).filter((x) => x && Array.isArray(x.table));
      assert.equal((h.match(/<div class="scroll atbl"><table>/g) || []).length, tbs.length, a.id + ' bảng');
      assert.equal((h.match(/<section class="asec"/g) || []).length, a[L].s.length);
      if (a.web) assert.ok(h.includes(`href="${toolPath(L, a)}"`), a.id + ' nút công cụ');
      assert.ok(h.includes('tinsoftware.net/' + (L === 'en' ? 'en/' : '') + 'app/tnetkit'), a.id);
    }
  }
  const a = ARTICLES[0];
  assert.equal(artPath('vi', a), '/blog/' + a.vi.slug); assert.equal(artPath('en', a), '/en/blog/' + a.en.slug);
  const loc = async (u) => { const r = await get(u); assert.equal(r.status, 301, u); return r.headers.get('location'); };
  assert.equal(await loc('/blog/' + a.en.slug), O + artPath('vi', a));       // slug tiếng Anh dưới /blog
  assert.equal(await loc('/en/blog/' + a.vi.slug), O + artPath('en', a));
  assert.equal(await loc('/blog/chuyen-muc'), O + '/blog');
  const tp = TOPICS[0];   // slug vi ≠ en
  assert.equal(topicPath('vi', tp), '/blog/cat/' + tp.slug.vi); assert.equal(topicPath('en', tp), '/en/blog/cat/' + tp.slug.en);
  assert.equal(await loc('/en/blog/cat/' + tp.slug.vi), O + topicPath('en', tp));       // slug ngôn ngữ kia
  assert.equal(await loc('/blog/cat/' + tp.slug.en), O + topicPath('vi', tp));
  assert.equal(await loc('/blog/chuyen-muc/' + tp.slug.vi), O + topicPath('vi', tp));   // đường dẫn cũ
  assert.equal(await loc('/en/blog/category/' + tp.slug.en), O + topicPath('en', tp));
  assert.equal(await loc('/blog/cat'), O + '/blog');
  assert.equal((await get('/blog/cat/khong-co')).status, 404);
  assert.equal((await get('/blog/khong-co-bai-nay')).status, 404);
  assert.equal((await get('/en/blog/nope')).status, 404);
  assert.equal((await get('/blog/chuyen-muc/khong-co')).status, 404);
  assert.equal((await get('/blog', { method: 'POST' })).status, 405);
  for (const t2 of TOPICS) for (const L of ['vi', 'en']) {
    const r = await get(topicPath(L, t2)); assert.equal(r.status, 200, topicPath(L, t2));
    const h = await r.text();
    for (const a2 of ARTICLES.filter((x) => x.topic === t2.id)) assert.ok(h.includes(`href="${artPath(L, a2)}"`));
    assert.ok(h.includes(`<link rel="canonical" href="${O}${topicPath(L, t2)}">`));
    assert.ok(h.includes(`hreflang="${L === 'vi' ? 'en' : 'vi'}" href="${O}${topicPath(L === 'vi' ? 'en' : 'vi', t2)}"`));
    const m = h.match(/<meta name="description" content="([^"]*)">/); assert.ok(m && m[1].length <= 170);
  }
  const home = await (await get('/')).text();
  for (const a2 of ARTICLES) assert.ok(home.includes(`href="${artPath('vi', a2)}"`), 'trang chính liên kết ' + a2.id);
  assert.match(home, /href="\/blog"/);
  const llms = await (await get('/llms.txt')).text();
  assert.ok(llms.includes(artPath('vi', a)) && llms.includes(artPath('en', a)));
  const noi = await get(artPath('vi', a), undefined, { TNK_BASIC: { basic: { noindex: true }, zones: null } });
  assert.equal(noi.headers.get('x-robots-tag'), 'noindex, nofollow');
});

test('Mạng nội bộ (qua app): công cụ ?t=lan, chỉ gọi extension (không fetch lên máy chủ), ID extension dev', async () => {
  assert.ok(TOOLS.includes('lan'));
  const html = await (await get('/?t=lan')).text();
  assert.match(html, /<a href="\/\?t=lan" data-t="lan" class="on"/); assert.match(html, /id="app" data-t="lan"/);
  assert.match(await (await get('/en?t=lan')).text(), /Local network \(via app\)/);
  assert.ok(ICONS['house-wifi'] && ICONS.puzzle && ICONS.plug);
  const { readFile } = await import('node:fs/promises');
  const src = await readFile(new URL('../public/lan.js', import.meta.url), 'utf8');
  assert.doesNotMatch(src, /\bfetch\(|XMLHttpRequest|sendBeacon|WebSocket/, 'không gửi dữ liệu quét lên máy chủ');
  assert.match(src, /nijjajgpikhdjfnophlofihfamkgcmfd/);
  const { EXT_IDS } = await import('../public/lan.js');
  assert.ok(EXT_IDS.length >= 1 && EXT_IDS.every((x) => /^[a-p]{32}$/.test(x)));
  // chỉ lệnh dành cho web (PROTOCOL mục 7)
  for (const m of src.matchAll(/method: '([\w.]+)'/g)) assert.ok(['tkit.hello', 'tnk.local', 'tnk.scan', 'tnk.ping'].includes(m[1]), m[1]);
  assert.equal(T.vi.app.lSteps.length, T.en.app.lSteps.length);
});
