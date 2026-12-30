// Kiểm thử công cụ web "Email tên miền" (src/mail.js + /api/v1/mail) – DoH và tải chính sách MTA-STS dùng fetch giả, không cần mạng.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import worker from '../src/worker.js';
import { _resetRate, LIMITS } from '../src/api.js';
import { dkimRsaBits, txtJoin, mtaStsMatch, mailDomainOf, orgDomain, parseTags, DKIM_SELECTORS, MAX_QUERIES } from '../src/mail.js';
import { TOOLS, T } from '../src/page.js';

const ORIGIN = 'https://tnetkit.tinsoftware.net';
const IP = { 'cf-connecting-ip': '203.0.113.7' };
const spki = (bits) => generateKeyPairSync('rsa', { modulusLength: bits }).publicKey.export({ type: 'spki', format: 'der' }).toString('base64');
const K1024 = spki(1024), K2048 = spki(2048);
beforeEach(() => _resetRate());

test('mail.js: độ dài khoá RSA từ p= (SPKI + RSAPublicKey), nối TXT, khớp MX MTA-STS, tên miền từ email', () => {
  assert.equal(dkimRsaBits(K1024), 1024);
  assert.equal(dkimRsaBits(K2048), 2048);
  const pkcs1 = generateKeyPairSync('rsa', { modulusLength: 1536 }).publicKey.export({ type: 'pkcs1', format: 'der' }).toString('base64');
  assert.equal(dkimRsaBits(pkcs1), 1536);
  assert.equal(dkimRsaBits('khong-phai-base64!!'), 0);
  assert.equal(dkimRsaBits(''), 0);
  assert.equal(txtJoin('"v=spf1 include:a" " ~all"'), 'v=spf1 include:a ~all');
  assert.equal(txtJoin('"a\\"b"'), 'a"b');
  assert.ok(mtaStsMatch('*.example.com', 'mx1.example.com.'));
  assert.ok(!mtaStsMatch('*.example.com', 'a.b.example.com'));
  assert.ok(!mtaStsMatch('*.example.com', 'example.com'));
  assert.ok(mtaStsMatch('mx.example.com', 'MX.example.com'));
  assert.equal(mailDomainOf('Ban@Example.COM'), 'example.com');
  assert.equal(mailDomainOf('mailto:a@b.example.org?subject=x'), 'b.example.org');
  assert.equal(mailDomainOf('https://example.net/path'), 'example.net');
  for (const bad of ['', 'x', '192.0.2.1', 'a b.com', 'x@-bad.com']) assert.equal(mailDomainOf(bad), '', bad);
  assert.equal(orgDomain('mail.congty.com.vn'), 'congty.com.vn');
  assert.equal(orgDomain('a.b.example.com'), 'example.com');
  assert.deepEqual(parseTags('v=DKIM1; k=rsa; p=AB CD'), { v: 'DKIM1', k: 'rsa', p: 'ABCD' });
  assert.ok(DKIM_SELECTORS.length + 3 < MAX_QUERIES);
});

// ── vùng giả cho DoH ──
const Z = {
  'example.com|MX': ['10 mx1.example.com.', '20 mx2.example.com.'],
  'mx1.example.com|A': ['192.0.2.10'], 'mx2.example.com|A': ['192.0.2.11'],
  'example.com|TXT': ['"v=spf1 mx include:_spf.example.com ~all"', '"google-site-verification=x"'],
  '_spf.example.com|TXT': ['"v=spf1 ip4:192.0.2.0/24 " "-all"'],
  'google._domainkey.example.com|TXT': [`"v=DKIM1; k=rsa; p=${K2048.slice(0, 200)}" "${K2048.slice(200)}"`],
  '_dmarc.example.com|TXT': ['"v=DMARC1; p=reject; rua=mailto:dmarc@example.com"'],
  '_mta-sts.example.com|TXT': ['"v=STSv1; id=20261230"'],
  '_smtp._tls.example.com|TXT': ['"v=TLSRPTv1; rua=mailto:tlsrpt@example.com"'],
  // example.net: lỗi
  'example.net|MX': ['10 192.0.2.25.'],
  'example.net|TXT': ['"v=spf1 ptr include:nothere.example.net a:x1.example.net a:x2.example.net +all"', '"v=spf1 -all"'],
  'default._domainkey.example.net|TXT': [`"v=DKIM1; p=${K1024}"`],
  '_dmarc.example.net|TXT': ['"v=DMARC1; p=none; rua=mailto:r@reports.example.org"'],
  // example.org: Null MX
  'example.org|MX': ['0 .'], 'example.org|TXT': ['"v=spf1 -all"'], '_dmarc.example.org|TXT': ['"v=DMARC1; p=reject"'],
};
const NUM = { A: 1, MX: 15, TXT: 16, AAAA: 28, CNAME: 5 };
let calls;
function fakeFetch(policy = 'version: STSv1\nmode: enforce\nmx: *.example.com\nmax_age: 604800\n', pstatus = 200) {
  calls = [];
  return async (u, init) => {
    const url = new URL(String(u));
    calls.push({ url: String(u), init });
    if (url.hostname === 'cloudflare-dns.com') {
      const name = url.searchParams.get('name').toLowerCase(), type = url.searchParams.get('type');
      const recs = Z[name + '|' + type];
      const known = Object.keys(Z).some((k) => k.startsWith(name + '|'));
      if (!recs) return new Response(JSON.stringify({ Status: known || name.endsWith('example.com') ? 0 : 3 }), { headers: { 'content-type': 'application/dns-json' } });
      return new Response(JSON.stringify({ Status: 0, Answer: recs.map((d) => ({ name: name + '.', type: NUM[type], TTL: 300, data: d })) }), { headers: { 'content-type': 'application/dns-json' } });
    }
    if (url.hostname === 'mta-sts.example.com') return new Response(policy, { status: pstatus, headers: { 'content-type': 'text/plain' } });
    return new Response('nope', { status: 404 });
  };
}
const get = (path, env = {}) => worker.fetch(new Request(ORIGIN + path, { headers: IP }), { TNK_BASIC: { basic: {}, zones: null }, ...env });

test('API /mail: tên miền tốt – hạng A, DKIM 2048, MTA-STS enforce tải qua https không theo chuyển hướng', async () => {
  const f = fakeFetch();
  const r = await get('/api/v1/mail?domain=ban@example.com&lang=vi', { TNK_FETCH: f });
  assert.equal(r.status, 200);
  const j = await r.json();
  assert.equal(j.ok, true); assert.equal(j.domain, 'example.com');
  assert.equal(j.grade, 'A', JSON.stringify(j.findings));
  assert.equal(j.records.dkim[0].bits, 2048);
  assert.equal(j.records.mode, 'enforce');
  assert.ok(j.lookups <= MAX_QUERIES);
  const pol = calls.find((c) => c.url.startsWith('https://mta-sts.example.com/'));
  assert.equal(pol.url, 'https://mta-sts.example.com/.well-known/mta-sts.txt');
  assert.equal(pol.init.redirect, 'manual');
  assert.ok(calls.every((c) => (c.init.method || 'GET') === 'GET'));
  // tiếng Anh
  const je = await (await get('/api/v1/mail?domain=example.com&lang=en', { TNK_FETCH: fakeFetch() })).json();
  assert.ok(je.findings.some((x) => x.title === 'SPF present'));
});

test('API /mail: phát hiện lỗi – MX là IP, 2 SPF, +all, ptr, include không có SPF, void > 2, DKIM 1024, p=none, rua sang tên miền khác', async () => {
  const j = await (await get('/api/v1/mail?domain=example.net&dkim=default', { TNK_FETCH: fakeFetch() })).json();
  assert.equal(j.ok, true);
  const t = j.findings.map((x) => x.title).join(' | ');
  for (const k of ['192.0.2.25', '2 bản ghi SPF', '+all', 'ptr', 'include:nothere.example.net', 'void', '1024', 'p=none', 'reports.example.org']) assert.ok(t.includes(k), k + ' :: ' + t);
  assert.ok('DF'.includes(j.grade));
  assert.equal(j.areas.MX.level, 3);
});

test('API /mail: Null MX – không chấm DKIM / MTA-STS, kiểm tra đầu vào, tên nội bộ, NXDOMAIN, giới hạn lượt, chính sách MTA-STS lỗi', async () => {
  const j = await (await get('/api/v1/mail?domain=example.org', { TNK_FETCH: fakeFetch() })).json();
  assert.equal(j.nullMx, true); assert.equal(j.areas.DKIM, undefined); assert.equal(j.grade, 'A');
  for (const bad of ['', 'khong hop le', '192.0.2.1', 'router.local', 'a.example', 'x.internal']) {
    const r = await get('/api/v1/mail?domain=' + encodeURIComponent(bad), { TNK_FETCH: fakeFetch() });
    assert.equal(r.status, 400, bad);
  }
  const nx = await get('/api/v1/mail?domain=khongco.example.edu', { TNK_FETCH: fakeFetch() });
  assert.equal(nx.status, 404);
  _resetRate();
  // chính sách trả 301 → lỗi (RFC 8461 §3.3 không theo chuyển hướng)
  const j3 = await (await get('/api/v1/mail?domain=example.com', { TNK_FETCH: fakeFetch('', 301) })).json();
  assert.equal(j3.areas['MTA-STS'].level, 3);
  // MX không có trong chính sách
  const j4 = await (await get('/api/v1/mail?domain=example.com', { TNK_FETCH: fakeFetch('version: STSv1\nmode: enforce\nmx: other.example.com\nmax_age: 604800\n') })).json();
  assert.ok(j4.findings.some((x) => x.area === 'MTA-STS' && x.title.includes('mx1.example.com')));
  // mta-sts.<tên miền> trỏ về IP nội bộ → không tải (chống SSRF)
  Z['mta-sts.example.com|A'] = ['10.0.0.5'];
  const j5 = await (await get('/api/v1/mail?domain=example.com', { TNK_FETCH: fakeFetch() })).json();
  delete Z['mta-sts.example.com|A'];
  assert.equal(j5.areas['MTA-STS'].level, 3);
  assert.ok(!calls.some((c) => c.url.startsWith('https://mta-sts.')));
  _resetRate();
  let last;
  for (let i = 0; i <= LIMITS.mail[0]; i++) last = await get('/api/v1/mail?domain=example.org', { TNK_FETCH: fakeFetch() });
  assert.equal(last.status, 429);
});

test('trang ?t=mail: có trong thanh công cụ, chữ vi / en đủ', async () => {
  assert.ok(TOOLS.includes('mail'));
  assert.ok(T.vi.tools.mail && T.en.tools.mail);
  const html = await (await worker.fetch(new Request(ORIGIN + '/?t=mail'), { TNK_BASIC: { basic: {}, zones: null } })).text();
  assert.match(html, /id="app" data-t="mail"/);
});
