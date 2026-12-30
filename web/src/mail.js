// tNetKit web – Kiểm tra email tên miền (cùng luật với bản máy tính tnk_mailcheck.pas): MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI.
// Chuẩn: RFC 5321 §5.1 · RFC 7505 (Null MX) · RFC 2181 §10.3 (MX không trỏ CNAME) · RFC 7208 (SPF: 1 bản ghi, ≤ 10 lần tra DNS,
// void ≤ 2, all, ptr) · RFC 6376 / RFC 8301 §3.2 (DKIM, RSA < 1024 lỗi, < 2048 nên sửa) · RFC 7489 (DMARC) · RFC 8461 (MTA-STS) ·
// RFC 8460 (TLS-RPT). Tra qua DoH bằng hàm q(name, type) truyền vào; tải chính sách MTA-STS bằng hàm fetchPolicy(domain) truyền vào
// (api.js lo chặn IP nội bộ, chỉ https, không theo chuyển hướng). Ngân sách tra (subrequest Worker) giới hạn – vượt thì báo "chưa đủ".

export const DKIM_SELECTORS = ['google', 'selector1', 'selector2', 'default', 'k1', 'mail', 'dkim', 's1'];
export const MAX_QUERIES = 40;
export const AREAS = ['MX', 'SPF', 'DKIM', 'DMARC', 'MTA-STS', 'TLS-RPT', 'BIMI'];
const WEIGHT = { MX: 15, SPF: 25, DKIM: 20, DMARC: 25, 'MTA-STS': 10, 'TLS-RPT': 5, BIMI: 0 };

/** Chữ (vi / en) theo mã – {a}, {b}… thay bằng tham số */
const M = {
  vi: {
    lv: ['Tốt', 'Thông tin', 'Nên sửa', 'Lỗi'],
    mxNone: 'Không có bản ghi MX – thư đi theo bản ghi A (MX ngầm)', mxNoneD: 'RFC 5321 §5.1: nên khai báo MX rõ ràng.',
    mxNoMail: 'Tên miền không nhận thư (không có MX, không có A)', mxNoMailD: 'Không dùng email thì công bố Null MX (RFC 7505) và SPF "-all".',
    mxNull: 'Null MX – tên miền tuyên bố không nhận thư (RFC 7505)', mxCount: '{a} máy chủ nhận thư',
    mxIp: 'MX là địa chỉ IP: {a}', mxIpD: 'Sai chuẩn: MX phải là tên máy (RFC 1035, RFC 5321 §5.1).', mxIpF: 'Tạo bản ghi A mail.{b} → {a} rồi đặt MX 10 mail.{b}.',
    mxNoAddr: 'MX {a} không có địa chỉ IP', mxNoAddrD: 'Máy chủ thư không phân giải được (không có A / AAAA).',
    mxCname: 'MX {a} trỏ vào CNAME', mxCnameD: 'RFC 2181 §10.3: tên trong MX không được là bí danh (→ {b}).', mxCnameF: 'Đặt MX trỏ thẳng tới {b}.',
    mxOne: 'Chỉ có một MX', mxOneD: 'Không có máy chủ dự phòng.',
    spfNone: 'Chưa có SPF', spfNoneD: 'Dễ bị giả mạo, thư hay vào Spam (Gmail / Yahoo yêu cầu SPF hoặc DKIM từ 02/2024).',
    spfMulti: 'Có {a} bản ghi SPF', spfMultiD: 'RFC 7208 §4.5: nhiều bản ghi v=spf1 → PermError.', spfMultiF: 'Gộp vào MỘT bản ghi TXT.',
    spfOk: 'Có SPF', spfLookups: '{a} / 10 lần tra DNS', spfOver: '{a} lần tra DNS – vượt giới hạn 10', spfOverD: 'RFC 7208 §4.6.4: tính cả include lồng nhau, a, mx, ptr, exists, redirect → PermError.',
    spfVoid: '{a} lần tra rỗng (void lookup) – vượt giới hạn 2', spfVoidD: 'RFC 7208 §4.6.4 → PermError.',
    spfErr: 'Lỗi SPF: {a}', spfPtr: 'Dùng "ptr" – không khuyến nghị (RFC 7208 §5.5)',
    spfPlus: '"+all" – cho MỌI máy chủ gửi thư thay tên miền', spfQ: '"?all" – trung lập, không bảo vệ', spfNoAll: 'Thiếu "all" ở cuối', spfNoAllD: 'Mặc định trung lập (RFC 7208 §4.7).',
    spfSoft: '"~all" – thư lạ bị đánh dấu (softfail)', spfHard: '"-all" – từ chối máy chủ lạ', spfLong: 'Bản ghi dài {a} byte (nên < 450 – RFC 7208 §3.4)',
    eNoSpf: 'include:{a} không có bản ghi SPF', eLoop: 'include vòng lặp: {a}', eMech: 'cơ chế lạ "{a}"', eIp: 'sai cú pháp "{a}"', eRedirect: 'redirect={a} không có đúng một bản ghi SPF',
    dkimNone: 'Không tìm thấy DKIM ở {a} selector phổ biến', dkimNoneD: 'Selector do dịch vụ gửi thư đặt: mở một thư đã gửi → tiêu đề DKIM-Signature → thẻ s=, rồi nhập vào ô selector.',
    dkimUser: 'Không thấy DKIM ở selector "{a}"', dkimWeak: 'DKIM {a}: khoá RSA {b} bit – quá yếu', dkimWeakD: 'RFC 8301 §3.2: chữ ký RSA dưới 1024 bit không hợp lệ.',
    dkimMid: 'DKIM {a}: khoá RSA {b} bit', dkimMidD: 'RFC 8301 §3.2 khuyến nghị ≥ 2048 bit.', dkimMidF: 'Đổi sang khoá RSA 2048 bit.', dkimGood: 'DKIM {a}: khoá RSA {b} bit',
    dkimEd: 'DKIM {a}: khoá Ed25519', dkimRev: 'DKIM {a}: khoá đã thu hồi (p= rỗng)', dkimBad: 'DKIM {a}: không đọc được khoá p=', dkimTest: 'DKIM {a}: chế độ thử (t=y)',
    dmNone: 'Chưa có DMARC', dmNoneD: 'Máy nhận không biết xử lý thư giả mạo; Gmail / Yahoo yêu cầu DMARC với nơi gửi số lượng lớn (02/2024).', dmNoneF2: 'Bắt đầu p=none, rồi nâng p=quarantine → p=reject.',
    dmMulti: 'Có {a} bản ghi DMARC', dmOk: 'Có DMARC', dmOrg: 'Dùng DMARC của tên miền tổ chức {a}', dmNoP: 'DMARC thiếu thẻ p=',
    dmPNone: 'p=none – chỉ theo dõi, chưa chặn giả mạo', dmPQ: 'p=quarantine – thư giả mạo vào Spam', dmPR: 'p=reject – thư giả mạo bị từ chối', dmPBad: 'Giá trị p= không hợp lệ: "{a}"',
    dmPct: 'pct={a} – chính sách chỉ áp cho {a}% thư', dmNoRua: 'Không có rua= – không nhận báo cáo tổng hợp', dmRuaExt: '{a} chưa cho phép nhận báo cáo của tên miền này',
    dmRuaExtD: 'RFC 7489 §7.1: thiếu bản ghi xác nhận.', dmRuf: 'Có ruf= (báo cáo lỗi từng thư)', dmStrict: 'Căn chỉnh nghiêm (adkim / aspf = s)', dmRelax: 'Căn chỉnh thoáng (adkim / aspf = r)',
    stsNone: 'Chưa có MTA-STS', stsNoneD: 'RFC 8461: buộc máy gửi dùng TLS hợp lệ khi giao thư tới bạn.', stsNoId: '_mta-sts thiếu id=',
    stsFetch: 'Không tải được chính sách MTA-STS', stsMode: 'MTA-STS mode: {a}', stsModeBad: 'mode không hợp lệ: "{a}"', stsAge: 'max_age thiếu / sai ({a})',
    stsMx: 'MX {a} không có trong chính sách MTA-STS', stsMxD: 'Ở mode enforce máy gửi sẽ KHÔNG giao thư tới MX này.',
    rptNone: 'Chưa có TLS-RPT', rptNoneD: 'RFC 8460: máy gửi báo lỗi TLS – cần để theo dõi MTA-STS.', rptOk: 'Có TLS-RPT', rptNoRua: 'TLS-RPT thiếu rua=',
    bimiNone: 'Không có BIMI (không bắt buộc)', bimiOk: 'Có BIMI', partial: 'Chưa kiểm tra hết – quá giới hạn số lần tra DNS của bản web; bản máy tính kiểm tra đầy đủ.',
  },
  en: {
    lv: ['Good', 'Information', 'Should fix', 'Error'],
    mxNone: 'No MX record – mail goes to the A record (implicit MX)', mxNoneD: 'RFC 5321 §5.1: publish an explicit MX.',
    mxNoMail: 'Domain does not receive mail (no MX, no A)', mxNoMailD: 'If the domain has no email, publish a Null MX (RFC 7505) and SPF "-all".',
    mxNull: 'Null MX – domain declares it accepts no mail (RFC 7505)', mxCount: '{a} mail servers',
    mxIp: 'MX is an IP address: {a}', mxIpD: 'Non-standard: MX must be a host name (RFC 1035, RFC 5321 §5.1).', mxIpF: 'Create an A record mail.{b} → {a}, then set MX 10 mail.{b}.',
    mxNoAddr: 'MX {a} has no IP address', mxNoAddrD: 'The mail server does not resolve (no A / AAAA).',
    mxCname: 'MX {a} points to a CNAME', mxCnameD: 'RFC 2181 §10.3: an MX name must not be an alias (→ {b}).', mxCnameF: 'Point the MX directly at {b}.',
    mxOne: 'Only one MX', mxOneD: 'No backup server.',
    spfNone: 'No SPF', spfNoneD: 'Easy to spoof, mail often lands in Spam (Gmail / Yahoo require SPF or DKIM since 02/2024).',
    spfMulti: '{a} SPF records', spfMultiD: 'RFC 7208 §4.5: several v=spf1 records → PermError.', spfMultiF: 'Merge into ONE TXT record.',
    spfOk: 'SPF present', spfLookups: '{a} / 10 DNS lookups', spfOver: '{a} DNS lookups – over the limit of 10', spfOverD: 'RFC 7208 §4.6.4: counts nested include, a, mx, ptr, exists, redirect → PermError.',
    spfVoid: '{a} void lookups – over the limit of 2', spfVoidD: 'RFC 7208 §4.6.4 → PermError.',
    spfErr: 'SPF error: {a}', spfPtr: 'Uses "ptr" – not recommended (RFC 7208 §5.5)',
    spfPlus: '"+all" – lets ANY server send for the domain', spfQ: '"?all" – neutral, no protection', spfNoAll: 'Missing "all" at the end', spfNoAllD: 'Defaults to neutral (RFC 7208 §4.7).',
    spfSoft: '"~all" – unknown senders are flagged (softfail)', spfHard: '"-all" – unknown servers are rejected', spfLong: 'Record is {a} bytes (keep < 450 – RFC 7208 §3.4)',
    eNoSpf: 'include:{a} has no SPF record', eLoop: 'include loop: {a}', eMech: 'unknown mechanism "{a}"', eIp: 'invalid syntax "{a}"', eRedirect: 'redirect={a} does not have exactly one SPF record',
    dkimNone: 'No DKIM found at {a} common selectors', dkimNoneD: 'Selectors are chosen by the mail service: open a sent message → DKIM-Signature header → the s= tag, then enter it in the selector box.',
    dkimUser: 'No DKIM at selector "{a}"', dkimWeak: 'DKIM {a}: {b}-bit RSA key – too weak', dkimWeakD: 'RFC 8301 §3.2: RSA signatures under 1024 bits are invalid.',
    dkimMid: 'DKIM {a}: {b}-bit RSA key', dkimMidD: 'RFC 8301 §3.2 recommends ≥ 2048 bits.', dkimMidF: 'Switch to a 2048-bit RSA key.', dkimGood: 'DKIM {a}: {b}-bit RSA key',
    dkimEd: 'DKIM {a}: Ed25519 key', dkimRev: 'DKIM {a}: key revoked (empty p=)', dkimBad: 'DKIM {a}: cannot read the p= key', dkimTest: 'DKIM {a}: testing mode (t=y)',
    dmNone: 'No DMARC', dmNoneD: 'Receivers do not know how to treat spoofed mail; Gmail / Yahoo require DMARC for bulk senders (02/2024).', dmNoneF2: 'Start with p=none, then move to p=quarantine → p=reject.',
    dmMulti: '{a} DMARC records', dmOk: 'DMARC present', dmOrg: 'Using the DMARC of organizational domain {a}', dmNoP: 'DMARC missing p= tag',
    dmPNone: 'p=none – monitoring only, spoofing not blocked', dmPQ: 'p=quarantine – spoofed mail goes to Spam', dmPR: 'p=reject – spoofed mail is rejected', dmPBad: 'Invalid p= value: "{a}"',
    dmPct: 'pct={a} – policy applies to only {a}% of mail', dmNoRua: 'No rua= – no aggregate reports', dmRuaExt: '{a} has not authorised reports for this domain',
    dmRuaExtD: 'RFC 7489 §7.1: authorisation record missing.', dmRuf: 'ruf= present (per-message failure reports)', dmStrict: 'Strict alignment (adkim / aspf = s)', dmRelax: 'Relaxed alignment (adkim / aspf = r)',
    stsNone: 'No MTA-STS', stsNoneD: 'RFC 8461: makes senders use valid TLS when delivering to you.', stsNoId: '_mta-sts missing id=',
    stsFetch: 'Could not fetch the MTA-STS policy', stsMode: 'MTA-STS mode: {a}', stsModeBad: 'Invalid mode: "{a}"', stsAge: 'max_age missing / invalid ({a})',
    stsMx: 'MX {a} is not in the MTA-STS policy', stsMxD: 'In enforce mode senders will NOT deliver to this MX.',
    rptNone: 'No TLS-RPT', rptNoneD: 'RFC 8460: senders report TLS failures – needed to monitor MTA-STS.', rptOk: 'TLS-RPT present', rptNoRua: 'TLS-RPT missing rua=',
    bimiNone: 'No BIMI (optional)', bimiOk: 'BIMI present', partial: 'Not fully checked – the web version hit its DNS lookup limit; the desktop app checks everything.',
  },
};
const fmt = (s, a = '', b = '') => String(s).replace(/\{a\}/g, a).replace(/\{b\}/g, b);

/** Nối các chuỗi "…" của bản ghi TXT dạng DoH ("abc" "def" → abcdef) */
export function txtJoin(data) {
  const s = String(data || '');
  if (!s.includes('"')) return s;
  let out = '', i = 0;
  while (i < s.length) {
    if (s[i] !== '"') { i++; continue; }
    i++;
    while (i < s.length && s[i] !== '"') { if (s[i] === '\\' && i + 1 < s.length) { out += s[i + 1]; i += 2; } else out += s[i++]; }
    i++;
  }
  return out;
}

/** "a=b; c=d" → { a: 'b', c: 'd' } (tên viết thường, p= bỏ khoảng trắng) */
export function parseTags(rec) {
  const o = {};
  for (const part of String(rec || '').split(';')) {
    const k = part.indexOf('=');
    if (k < 0) continue;
    const name = part.slice(0, k).trim().toLowerCase();
    let v = part.slice(k + 1).trim();
    if (name === 'p') v = v.replace(/\s+/g, '');
    if (name && !(name in o)) o[name] = v;
  }
  return o;
}
const startsTag = (rec, tag) => { const t = String(rec || '').replace(/\s+/g, '').toLowerCase(), g = tag.toLowerCase(); return t.startsWith(g) && (t.length === g.length || t[g.length] === ';'); };
const isSpf = (r) => /^v=spf1( |$)/i.test(String(r).trim());

/** Số bit mô-đun RSA trong p= (SubjectPublicKeyInfo hoặc RSAPublicKey, base64) – 0 nếu không đọc được */
export function dkimRsaBits(b64) {
  let bin;
  try { bin = Uint8Array.from(atob(String(b64 || '').replace(/\s+/g, '')), (c) => c.charCodeAt(0)); } catch { return 0; }
  if (bin.length < 40) return 0;
  const len = (p) => { let l = bin[p.i++]; if (l & 0x80) { const n = l & 0x7f; if (!n || n > 3) return -1; l = 0; for (let k = 0; k < n; k++) l = (l << 8) | bin[p.i++]; } return l; };
  const walk = (start, end, depth) => {
    const p = { i: start };
    while (p.i < end && depth < 6) {
      const tag = bin[p.i++], l = len(p);
      if (l < 0 || p.i + l > bin.length) return 0;
      const st = p.i;
      if (tag === 0x30) { const r = walk(st, st + l, depth + 1); if (r) return r; }
      else if (tag === 0x03) { const r = walk(st + 1, st + l, depth + 1); if (r) return r; }
      else if (tag === 0x02 && l > 32) {
        let i = st;
        while (i < st + l - 1 && bin[i] === 0) i++;
        return (st + l - 1 - i) * 8 + (32 - Math.clz32(bin[i]));
      }
      p.i = st + l;
    }
    return 0;
  };
  return walk(0, bin.length, 0);
}

/** "*.example.com" khớp đúng một nhãn (RFC 8461 §4.1) */
export function mtaStsMatch(pattern, host) {
  const p = String(pattern).trim().toLowerCase(), h = String(host).trim().toLowerCase().replace(/\.$/, '');
  if (p.startsWith('*.')) { const k = h.indexOf('.'); return k > 0 && h.slice(k + 1) === p.slice(2); }
  return p === h;
}

/** Tên miền tổ chức (heuristic như bản máy tính: com.vn, co.uk… giữ 3 nhãn) */
export function orgDomain(d) {
  const p = String(d).split('.');
  if (p.length <= 2) return d;
  const sl = p[p.length - 2];
  if (p[p.length - 1].length === 2 && ['com', 'net', 'org', 'edu', 'gov', 'co', 'ac', 'info', 'biz', 'name', 'pro', 'health'].includes(sl)) return p.slice(-3).join('.');
  return p.slice(-2).join('.');
}

/** Tên miền từ chữ bất kỳ: email (sau @), mailto:, URL – '' nếu không hợp lệ */
export function mailDomainOf(s) {
  let t = String(s || '').trim().replace(/^mailto:/i, '').replace(/^[a-z][a-z0-9+.-]*:\/\//i, '').replace(/[/?#].*$/, '');
  const at = t.lastIndexOf('@');
  if (at >= 0) t = t.slice(at + 1);
  t = t.replace(/:\d+$/, '').replace(/\.+$/, '').toLowerCase();
  if (!t || t.length > 253 || !t.includes('.') || /^\d+(\.\d+){3}$/.test(t)) return '';
  if (!t.split('.').every((l) => /^(?!-)[a-z0-9_-]{1,63}(?<!-)$/.test(l))) return '';
  return /^\d+$/.test(t.split('.').pop()) ? '' : t;
}

/**
 * Kiểm tra đầy đủ. q(name, type) → Promise<{ st: 0 có · 1 rỗng · 2 NXDOMAIN · 3 lỗi, recs: [chuỗi], alias }>;
 * fetchPolicy(domain) → Promise<{ ok, body?, err? }>. Trả { ok, domain, score, grade, areas, findings, records, lookups, partial }.
 */
export async function mailCheck(domain, { q, fetchPolicy, dkim = '', lang = 'vi' }) {
  const L = M[lang === 'en' ? 'en' : 'vi'];
  const F = [];
  const add = (area, level, title, detail = '', fix = '') => F.push({ area, level, title, detail, fix });
  let count = 0, partial = false;
  const Q = async (name, type) => {
    if (count >= MAX_QUERIES) { partial = true; return { st: 3, recs: [] }; }
    count++;
    try { return await q(name, type); } catch { return { st: 3, recs: [] }; }
  };
  const rec = { mx: [], spf: '', dkim: [], dmarc: '', dmarcFrom: domain, mtaSts: '', policy: '', mode: '', tlsRpt: '', bimi: '' };
  // MX
  const mx = await Q(domain, 'MX');
  if (mx.st === 2) return { ok: false, code: 'nxdomain', domain };
  if (mx.st === 3 && !partial) return { ok: false, code: 'upstream', domain };
  let nullMx = false;
  const hosts = [];
  if (mx.st === 1) {
    const a = await Q(domain, 'A');
    if (a.st === 0) add('MX', 2, L.mxNone, L.mxNoneD, `${domain}.  MX  10  mail.${domain}.`);
    else add('MX', 2, L.mxNoMail, L.mxNoMailD, `${domain}.  MX  0  .\n${domain}.  TXT  "v=spf1 -all"`);
  } else if (mx.st === 0) {
    rec.mx = mx.recs.slice(0, 20);
    if (mx.recs.length === 1 && /^0\s+\.?$/.test(mx.recs[0].trim())) { nullMx = true; add('MX', 0, L.mxNull); }
    else {
      const list = mx.recs.map((r) => r.split(/\s+/)).filter((x) => x.length >= 2).map(([p, h]) => ({ p: +p, h: h.replace(/\.$/, '') }));
      add('MX', 0, fmt(L.mxCount, list.length), list.map((x) => `${x.h} (${x.p})`).join(', '));
      const checks = await Promise.all(list.slice(0, 5).map(async (x) => {
        if (/^\d+(\.\d+){3}$/.test(x.h) || x.h.includes(':')) return { x, ip: true };
        const a = await Q(x.h, 'A');
        const aaaa = a.st === 0 ? null : await Q(x.h, 'AAAA');
        return { x, ok: a.st === 0 || (aaaa && aaaa.st === 0), alias: a.alias || (aaaa && aaaa.alias) || '' };
      }));
      for (const c of checks) {
        hosts.push(c.x.h);
        if (c.ip) add('MX', 3, fmt(L.mxIp, c.x.h), L.mxIpD, fmt(L.mxIpF, c.x.h, domain));
        else if (!c.ok) add('MX', 3, fmt(L.mxNoAddr, c.x.h), L.mxNoAddrD);
        else if (c.alias) add('MX', 2, fmt(L.mxCname, c.x.h), fmt(L.mxCnameD, c.x.h, c.alias), fmt(L.mxCnameF, c.x.h, c.alias));
      }
      if (list.length === 1) add('MX', 1, L.mxOne, L.mxOneD);
    }
  }
  // SPF
  const txt = await Q(domain, 'TXT');
  const spfs = (txt.recs || []).filter(isSpf);
  const sug = nullMx ? 'v=spf1 -all' : rec.mx.length ? 'v=spf1 mx ~all' : 'v=spf1 a mx ~all';
  if (!spfs.length) add('SPF', 3, L.spfNone, L.spfNoneD, `${domain}.  TXT  "${sug}"`);
  else {
    if (spfs.length > 1) add('SPF', 3, fmt(L.spfMulti, spfs.length), L.spfMultiD, L.spfMultiF);
    rec.spf = spfs[0].trim();
    const x = { lookups: 0, void: 0, errors: [], ptr: false, seen: new Set([domain]), all: '' };
    const walk = async (dom, r, top, depth) => {
      const terms = r.trim().split(/\s+/).slice(1);
      let redirect = '', afterAll = false;
      for (let t of terms) {
        if (afterAll) continue;
        let qual = '+';
        if ('+-~?'.includes(t[0])) { qual = t[0]; t = t.slice(1); }
        const eq = t.indexOf('='), co = t.indexOf(':');
        if (eq > 0 && (co < 0 || eq < co)) { if (t.slice(0, eq).toLowerCase() === 'redirect') redirect = t.slice(eq + 1); continue; }
        const mech = (co > 0 ? t.slice(0, co) : t.split('/')[0]).toLowerCase(), arg = co > 0 ? t.slice(co + 1) : '';
        const target = (arg || dom).split('/')[0];
        if (mech === 'all') { if (top) x.all = qual; afterAll = true; }
        else if (mech === 'include') {
          x.lookups++;
          if (!arg || arg.includes('%')) continue;
          if (x.seen.has(arg.toLowerCase())) { x.errors.push(fmt(L.eLoop, arg)); continue; }
          if (x.lookups > 10) continue;
          const t2 = await Q(arg, 'TXT');
          if (t2.st === 1 || t2.st === 2) x.void++;
          const s2 = (t2.recs || []).filter(isSpf);
          if (t2.st !== 3 && s2.length !== 1) x.errors.push(fmt(L.eNoSpf, arg));
          else if (s2.length === 1 && depth < 10) { x.seen.add(arg.toLowerCase()); await walk(arg, s2[0], false, depth + 1); }
        } else if (mech === 'a' || mech === 'mx' || mech === 'exists') {
          x.lookups++;
          if (target.includes('%') || x.lookups > 10) continue;
          const r2 = await Q(target, mech === 'mx' ? 'MX' : 'A');
          if (r2.st === 1 || r2.st === 2) x.void++;
        } else if (mech === 'ptr') { x.lookups++; x.ptr = true; }
        else if (mech === 'ip4') { if (!/^\d{1,3}(\.\d{1,3}){3}(\/([0-9]|[12]\d|3[0-2]))?$/.test(arg)) x.errors.push(fmt(L.eIp, t)); }
        else if (mech === 'ip6') { if (!/^[0-9a-f:.]+(\/(\d|[1-9]\d|1[01]\d|12[0-8]))?$/i.test(arg) || !arg.includes(':')) x.errors.push(fmt(L.eIp, t)); }
        else x.errors.push(fmt(L.eMech, t));
      }
      if (redirect && !afterAll) {
        x.lookups++;
        if (!redirect.includes('%') && !x.seen.has(redirect.toLowerCase()) && depth < 10 && x.lookups <= 10) {
          const t2 = await Q(redirect, 'TXT'), s2 = (t2.recs || []).filter(isSpf);
          if (s2.length !== 1) x.errors.push(fmt(L.eRedirect, redirect));
          else { x.seen.add(redirect.toLowerCase()); await walk(redirect, s2[0], top, depth + 1); }
        }
      }
    };
    await walk(domain, rec.spf, true, 0);
    rec.lookups = x.lookups; rec.void = x.void;
    add('SPF', 0, L.spfOk, rec.spf);
    for (const e of x.errors) add('SPF', 3, fmt(L.spfErr, e));
    if (x.lookups > 10) add('SPF', 3, fmt(L.spfOver, x.lookups), L.spfOverD);
    else add('SPF', x.lookups >= 8 ? 2 : 0, fmt(L.spfLookups, x.lookups));
    if (x.void > 2) add('SPF', 3, fmt(L.spfVoid, x.void), L.spfVoidD);
    if (x.ptr) add('SPF', 2, L.spfPtr);
    if (x.all === '+') add('SPF', 3, L.spfPlus, '', rec.spf.replace(/\+all/i, '~all'));
    else if (x.all === '?') add('SPF', 2, L.spfQ, '', rec.spf.replace(/\?all/i, '~all'));
    else if (!x.all) add('SPF', 2, L.spfNoAll, L.spfNoAllD, rec.spf + ' ~all');
    else add('SPF', 0, x.all === '~' ? L.spfSoft : L.spfHard);
    if (rec.spf.length > 450) add('SPF', 2, fmt(L.spfLong, rec.spf.length));
  }
  // DKIM (Null MX: không áp dụng)
  if (!nullMx) {
    const user = String(dkim || '').toLowerCase().split(/[\s,;]+/).filter((s) => /^[a-z0-9._-]{1,63}$/.test(s)).slice(0, 3);
    const sels = [...new Set([...user, ...DKIM_SELECTORS])];
    const res = await Promise.all(sels.map((s) => Q(`${s}._domainkey.${domain}`, 'TXT')));
    sels.forEach((s, i) => {
      const r = (res[i].recs || []).find((x) => /p=/i.test(x.replace(/\s+/g, '')) || startsTag(x, 'v=DKIM1'));
      if (!r) return;
      const tg = parseTags(r), k = (tg.k || 'rsa').toLowerCase();
      const item = { sel: s, type: k, bits: 0 };
      if (tg.p === '') add('DKIM', 1, fmt(L.dkimRev, s));
      else if (k === 'ed25519') { item.bits = 256; add('DKIM', 0, fmt(L.dkimEd, s)); }
      else {
        item.bits = dkimRsaBits(tg.p);
        if (!item.bits) add('DKIM', 3, fmt(L.dkimBad, s));
        else if (item.bits < 1024) add('DKIM', 3, fmt(L.dkimWeak, s, item.bits), L.dkimWeakD, L.dkimMidF);
        else if (item.bits < 2048) add('DKIM', 2, fmt(L.dkimMid, s, item.bits), L.dkimMidD, L.dkimMidF);
        else add('DKIM', 0, fmt(L.dkimGood, s, item.bits));
      }
      if (/y/i.test(tg.t || '')) add('DKIM', 1, fmt(L.dkimTest, s));
      rec.dkim.push(item);
    });
    if (user.length && !rec.dkim.some((d) => user.includes(d.sel))) add('DKIM', rec.dkim.length ? 2 : 3, fmt(L.dkimUser, user.join(', ')));
    if (!rec.dkim.length) add('DKIM', 2, fmt(L.dkimNone, sels.length), L.dkimNoneD);
  }
  // DMARC
  const org = orgDomain(domain);
  let dm = await Q('_dmarc.' + domain, 'TXT');
  let dms = (dm.recs || []).filter((r) => startsTag(r, 'v=DMARC1'));
  if (!dms.length && dm.st !== 3 && org !== domain) {
    dm = await Q('_dmarc.' + org, 'TXT');
    dms = (dm.recs || []).filter((r) => startsTag(r, 'v=DMARC1'));
    if (dms.length) rec.dmarcFrom = org;
  }
  const dmSug = nullMx ? `_dmarc.${domain}.  TXT  "v=DMARC1; p=reject"` : `_dmarc.${domain}.  TXT  "v=DMARC1; p=none; rua=mailto:dmarc@${org}; adkim=r; aspf=r"`;
  if (!dms.length) add('DMARC', 3, L.dmNone, L.dmNoneD, dmSug + '\n' + L.dmNoneF2);
  else {
    rec.dmarc = dms[0].trim();
    if (dms.length > 1) add('DMARC', 3, fmt(L.dmMulti, dms.length));
    if (rec.dmarcFrom !== domain) add('DMARC', 1, fmt(L.dmOrg, rec.dmarcFrom));
    const tg = parseTags(rec.dmarc);
    let pol = (tg.p || '').toLowerCase();
    if (rec.dmarcFrom !== domain && tg.sp) pol = tg.sp.toLowerCase();
    add('DMARC', 0, L.dmOk, rec.dmarc);
    if (!pol) add('DMARC', 3, L.dmNoP, '', dmSug);
    else if (pol === 'none') add('DMARC', 2, L.dmPNone, '', rec.dmarc.replace(/p=none/i, 'p=quarantine'));
    else if (pol === 'quarantine') add('DMARC', 0, L.dmPQ);
    else if (pol === 'reject') add('DMARC', 0, L.dmPR);
    else add('DMARC', 3, fmt(L.dmPBad, pol), '', dmSug);
    const pct = tg.pct != null ? parseInt(tg.pct, 10) : 100;
    if (pct < 100) add('DMARC', 1, fmt(L.dmPct, pct));
    if (!tg.rua && !nullMx) add('DMARC', 2, L.dmNoRua, '', `rua=mailto:dmarc@${org}`);
    for (const u of String(tg.rua || '').split(',').map((s) => s.trim()).filter(Boolean).slice(0, 3)) {
      const rd = mailDomainOf(u.replace(/^mailto:/i, '').split('!')[0]);
      if (!rd || orgDomain(rd) === org) continue;
      const au = await Q(`${rec.dmarcFrom}._report._dmarc.${rd}`, 'TXT');
      if (au.st !== 3 && !(au.recs || []).some((r) => startsTag(r, 'v=DMARC1'))) add('DMARC', 2, fmt(L.dmRuaExt, rd), L.dmRuaExtD, `${rec.dmarcFrom}._report._dmarc.${rd}.  TXT  "v=DMARC1"`);
    }
    if (tg.ruf) add('DMARC', 1, L.dmRuf);
    if ((tg.adkim || '').toLowerCase() === 's' || (tg.aspf || '').toLowerCase() === 's') add('DMARC', 1, L.dmStrict);
    else add('DMARC', 0, L.dmRelax);
  }
  if (!nullMx) {
    // MTA-STS
    const st = await Q('_mta-sts.' + domain, 'TXT');
    const stsRecs = (st.recs || []).filter((r) => startsTag(r, 'v=STSv1'));
    if (!stsRecs.length) add('MTA-STS', 1, L.stsNone, L.stsNoneD, `_mta-sts.${domain}.  TXT  "v=STSv1; id=${new Date().toISOString().slice(0, 10).replace(/-/g, '')}"`);
    else {
      rec.mtaSts = stsRecs[0].trim();
      if (!parseTags(rec.mtaSts).id) add('MTA-STS', 3, L.stsNoId);
      const pr = count < MAX_QUERIES ? (count++, await fetchPolicy(domain).catch(() => ({ ok: false, err: 'fetch' }))) : (partial = true, { ok: false, err: 'limit' });
      if (!pr.ok) add('MTA-STS', 3, L.stsFetch, `https://mta-sts.${domain}/.well-known/mta-sts.txt – ${pr.err || ''}`);
      else {
        rec.policy = String(pr.body || '').slice(0, 4000);
        const kv = {}, mxp = [];
        for (const line of rec.policy.split(/\r?\n/)) { const k = line.indexOf(':'); if (k < 0) continue; const key = line.slice(0, k).trim().toLowerCase(), v = line.slice(k + 1).trim(); if (key === 'mx') mxp.push(v); else kv[key] = v; }
        rec.mode = (kv.mode || '').toLowerCase();
        if (['enforce', 'testing', 'none'].includes(rec.mode)) add('MTA-STS', rec.mode === 'enforce' ? 0 : rec.mode === 'testing' ? 1 : 2, fmt(L.stsMode, rec.mode));
        else add('MTA-STS', 3, fmt(L.stsModeBad, rec.mode));
        const age = parseInt(kv.max_age, 10);
        if (!(age >= 0 && age <= 31557600)) add('MTA-STS', 3, fmt(L.stsAge, kv.max_age || '–'));
        for (const h of hosts) if (mxp.length && !mxp.some((p) => mtaStsMatch(p, h))) add('MTA-STS', 3, fmt(L.stsMx, h), L.stsMxD, `mx: ${h}`);
      }
    }
    // TLS-RPT
    const tr = await Q('_smtp._tls.' + domain, 'TXT');
    const trs = (tr.recs || []).filter((r) => /^v=TLSRPTv1/i.test(r.replace(/\s+/g, '')));
    if (!trs.length) add('TLS-RPT', rec.mtaSts ? 2 : 1, L.rptNone, L.rptNoneD, `_smtp._tls.${domain}.  TXT  "v=TLSRPTv1; rua=mailto:tlsrpt@${org}"`);
    else { rec.tlsRpt = trs[0].trim(); if (parseTags(rec.tlsRpt).rua) add('TLS-RPT', 0, L.rptOk, rec.tlsRpt); else add('TLS-RPT', 3, L.rptNoRua); }
    // BIMI
    const bi = await Q('default._bimi.' + domain, 'TXT');
    rec.bimi = ((bi.recs || []).find((r) => /^v=BIMI1/i.test(r.replace(/\s+/g, ''))) || '').trim();
    add('BIMI', 1, rec.bimi ? L.bimiOk : L.bimiNone, rec.bimi);
  }
  // điểm
  const areas = {};
  let sum = 0, tot = 0;
  for (const a of AREAS) {
    const fs = F.filter((f) => f.area === a);
    if (!fs.length) continue;
    const lv = Math.max(...fs.map((f) => f.level));
    const score = [100, 85, 50, 0][lv];
    areas[a] = { level: lv, score: a === 'BIMI' || (nullMx && ['DKIM', 'MTA-STS', 'TLS-RPT'].includes(a)) ? null : score };
    if (areas[a].score != null && WEIGHT[a]) { sum += score * WEIGHT[a]; tot += WEIGHT[a]; }
  }
  const scoreAll = tot ? Math.round(sum / tot) : 0;
  const grade = scoreAll >= 90 ? 'A' : scoreAll >= 75 ? 'B' : scoreAll >= 60 ? 'C' : scoreAll >= 40 ? 'D' : 'F';
  return { ok: true, domain, score: scoreAll, grade, nullMx, areas, findings: F.map((f) => ({ ...f, levelName: L.lv[f.level] })), records: rec, lookups: count, partial, partialNote: partial ? L.partial : '' };
}
