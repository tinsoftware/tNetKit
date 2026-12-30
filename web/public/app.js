// tNetKit web – khung công cụ trên trình duyệt: thanh công cụ (?t=…, chia sẻ được), subnet / tra MAC chạy tại chỗ,
// IP của tôi / DNS / kiểm tra web / WHOIS / cổng mở gọi API của chính trang (/api/v1/… – CSP connect-src 'self').
// Sơ đồ mạng tải lười từ mapedit.js. Chữ giao diện lấy từ <script id="cfg"> (page.js › T[lang].app).
import { ic } from './icons.js';
import { fmtNum, fmtMs, subnet4, split4, subnet6, ip4str, parseMac, macInfo, vendorOf, splitList, PORTS } from './net.js';

const C = JSON.parse(document.getElementById('cfg').textContent);
const L = C.lang === 'en' ? 'en' : 'vi';
const TOOLS = ['subnet', 'mac', 'map', 'ip', 'dns', 'mail', 'web', 'whois', 'ports', 'lan'];
const TOOL_ICONS = { subnet: 'calculator', mac: 'fingerprint', map: 'network', ip: 'globe', dns: 'scan-search', mail: 'mail-check', web: 'shield-half', whois: 'landmark', ports: 'radar', lan: 'house-wifi' };
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const h = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const N = (n, d = 0) => fmtNum(n, d, L);
const tr = (s, o = {}) => String(s).replace(/\{(\w+)\}/g, (_, x) => (o[x] != null ? o[x] : ''));
const kv = (rows) => `<div class="stats">${rows.filter(Boolean).map(([k, v, cls]) => `<div${cls ? ` class="${cls}"` : ''}><small>${h(k)}</small><b>${v}</b></div>`).join('')}</div>`;
const errBox = (t) => `<p class="err">${ic('triangle-alert')}<span>${h(t)}</span></p>`;
const busyBox = () => `<p class="prog">${ic('loader-circle', 'ic spin')}<span>${h(C.loading)}</span></p>`;
const dt = (s) => { if (!s) return ''; const d = new Date(s); return isNaN(d) ? h(s) : d.toLocaleDateString(L === 'en' ? 'en-GB' : 'vi-VN', { year: 'numeric', month: '2-digit', day: '2-digit' }); };

// ── sáng / tối: cookie ts_theme dùng chung *.tinsoftware.net ──
const th = $('#th'), setTh = () => { th.innerHTML = ic(document.documentElement.dataset.theme === 'dark' ? 'moon' : 'sun'); };
setTh();
th.onclick = () => {
  const d = document.documentElement, n = d.dataset.theme === 'dark' ? 'light' : 'dark';
  d.dataset.theme = n;
  const dom = location.hostname.endsWith('tinsoftware.net') ? '; domain=.tinsoftware.net' : '';
  document.cookie = `ts_theme=${n}; path=/; max-age=31536000; SameSite=Lax${location.protocol === 'https:' ? '; Secure' : ''}${dom}`;
  setTh();
};

// ── gọi API ──
async function api(name, params = {}, headers = {}) {
  let r;
  try { r = await fetch('/api/v1/' + name + '?' + new URLSearchParams(params), { headers }); } catch { return { ok: false, code: 'network' }; }
  let j;
  try { j = await r.json(); } catch { j = { ok: false, code: r.status === 429 ? 'rate' : 'upstream' }; }
  if (!j.ok && j.code === 'rate') j.retry = r.headers.get('retry-after') || '60';
  return j;
}
const errText = (j) => tr((C.err && C.err[j.code]) || C.err.upstream, { s: j.retry || '' });

// ── bảng OUI (tải lười, dùng chung thẻ Tra MAC & sơ đồ mạng) ──
let ouiP = null;
const getOui = () => (ouiP ||= fetch('/oui.json').then((r) => { if (!r.ok) throw new Error('oui'); return r.json(); }).catch((e) => { ouiP = null; throw e; }));

// ── khung công cụ ──
const root = $('#app');
let tool = TOOLS.includes(root.dataset.t) ? root.dataset.t : 'subnet', destroy = null;
const params = new URLSearchParams(location.search);

function setUrl(q) {
  const u = new URL(location.href);
  u.searchParams.set('t', tool);
  if (q) u.searchParams.set('q', q); else u.searchParams.delete('q');
  history.replaceState(null, '', u.pathname + u.search);
  const lg = $('#lg');
  if (lg) { const o = new URL(lg.href, location.href); o.search = u.search; lg.href = o.pathname + o.search; }
}
function open(t, q = '', push = true) {
  if (destroy) { destroy(); destroy = null; }
  tool = t;
  $$('nav.tools a').forEach((a) => { const on = a.dataset.t === t; a.classList.toggle('on', on); if (on) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
  if (push) { const u = new URL(location.href); u.search = ''; u.searchParams.set('t', t); if (q) u.searchParams.set('q', q); history.pushState(null, '', u.pathname + u.search); }
  root.dataset.t = t;
  root.classList.toggle('wide', t === 'map');
  const [name, desc] = C.tools[t];
  root.innerHTML = `<h2 class="th">${ic(TOOL_ICONS[t])}${h(name)}</h2><p class="note">${h(desc)}</p><div id="tool"></div>`;
  VIEWS[t]($('#tool'), q);
}
$$('nav.tools a').forEach((a) => a.addEventListener('click', (e) => { if (e.ctrlKey || e.metaKey || e.shiftKey) return; e.preventDefault(); open(a.dataset.t); }));
window.addEventListener('popstate', () => { const p = new URLSearchParams(location.search); open(TOOLS.includes(p.get('t')) ? p.get('t') : 'subnet', p.get('q') || '', false); });

/** ô nhập + nút chính; onRun(q) chạy khi bấm / Enter */
function form(el, { label, ph, btn, extra = '', val = '', multi = false, inputmode = '' }, onRun) {
  el.innerHTML = `<form class="qf${multi ? ' multi' : ''}" autocomplete="off"><label class="grow"><span>${h(label)}</span>${multi
    ? `<textarea id="q" rows="4" placeholder="${h(ph)}" spellcheck="false">${h(val)}</textarea>`
    : `<input id="q" value="${h(val)}" placeholder="${h(ph)}" spellcheck="false" autocapitalize="off"${inputmode ? ` inputmode="${inputmode}"` : ''}>`}</label>${extra}
    <button class="btn pri" type="submit">${ic('search')}<span>${h(btn)}</span></button></form><div id="res"></div>`;
  const f = $('form', el), q = $('#q', el);
  f.addEventListener('submit', (e) => { e.preventDefault(); onRun(q.value.trim()); });
  if (multi) q.addEventListener('keydown', (e) => { if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); onRun(q.value.trim()); } });
  return { res: $('#res', el), q };
}
const shareBtn = () => `<button type="button" class="btn sm" data-share>${ic('share-2')}<span>${h(C.share)}</span></button>`;
root.addEventListener('click', (e) => {
  const b = e.target.closest('[data-share],[data-copy],[data-goto]');
  if (!b) return;
  if (b.dataset.goto) { const [t, q] = b.dataset.goto.split('|'); open(t, q || ''); window.scrollTo({ top: root.offsetTop - 10, behavior: 'smooth' }); return; }
  const text = b.dataset.copy != null ? b.dataset.copy : location.href;
  navigator.clipboard?.writeText(text).then(() => { const s = $('span', b); if (s) { const o = s.textContent; s.textContent = C.copied; setTimeout(() => { s.textContent = o; }, 1500); } }).catch(() => {});
});

// ── 1. Subnet ──
function vSubnet(el, q) {
  let v6 = /:/.test(q);
  const draw = () => {
    const { res, q: inp } = form(el, { label: C.sIn, ph: v6 ? C.sPh6 : C.sPh4, btn: C.run, val: q || (v6 ? '2001:db8::1/64' : '192.168.1.10/24'),
      extra: `<span class="seg"><button type="button" data-v="4" class="${v6 ? '' : 'on'}">${h(C.v4)}</button><button type="button" data-v="6" class="${v6 ? 'on' : ''}">${h(C.v6)}</button></span>` }, (x) => calc(x, true));
    $$('[data-v]', el).forEach((b) => b.onclick = () => { v6 = b.dataset.v === '6'; q = ''; draw(); });
    let t;
    inp.addEventListener('input', () => { clearTimeout(t); t = setTimeout(() => calc(inp.value.trim(), false), 250); });
    const calc = (x, share) => {
      if (share) setUrl(x);
      res.innerHTML = v6 ? out6(x) : out4(x);
      const np = $('#np', res);
      if (np) np.onchange = () => { $('#split', res).innerHTML = splitTable(subnet4(x), +np.value); };
    };
    calc(inp.value.trim(), false);
  };
  draw();
}
const kindName = (k) => C.kinds[k || 'public'] || k;
function out4(x) {
  const s = subnet4(x);
  if (s.error) return errBox(s.error === 'mask' ? C.sErrMask : C.sErrIp);
  const np = Math.min(32, s.prefix + 2);
  return `${s.guessed ? `<p class="small muted">${h(C.sGuess4)}</p>` : ''}${kv([
    [C.sAddr, h(ip4str(s.ip)) + ' /' + s.prefix], [C.sNet, h(ip4str(s.network)) + '/' + s.prefix], [C.sBc, h(ip4str(s.broadcast))],
    [C.sFirst, h(ip4str(s.first))], [C.sLast, h(ip4str(s.last))], [C.sHosts, N(s.hosts)], [C.sTotal, N(s.total)],
    [C.sMask, h(ip4str(s.mask))], [C.sWild, h(ip4str(s.wildcard))], [C.sCidr, '/' + s.prefix], [C.sKind, h(kindName(s.kind))], [C.sClass, s.cls],
  ])}<div class="card mono small"><div><span class="muted">${h(C.sBin)}:</span> ${h(s.bin[0])}<br><span class="muted">&nbsp;</span>${h(s.bin[1])}</div><div><span class="muted">${h(C.sHex)}:</span> ${h(s.hex)} · <span class="muted">${h(C.sPtr)}:</span> ${h(s.ptr)}</div></div>
  <div class="card"><h3>${h(C.sSplit)}</h3><label class="inl">${h(C.sNewP)} <select id="np">${Array.from({ length: 33 - s.prefix }, (_, i) => s.prefix + i).map((p) => `<option value="${p}"${p === np ? ' selected' : ''}>/${p} (${h(ip4str(2 ** 32 - 2 ** (32 - p) >>> 0))})</option>`).join('')}</select></label>
  <div id="split">${splitTable(s, np)}</div></div>
  <div class="row">${shareBtn()}</div>
  <details class="card"><summary>${h(C.sMaskRef)}</summary><div class="scroll"><table><thead><tr><th>CIDR</th><th>${h(C.sMask)}</th><th>${h(C.sWild)}</th><th class="r">${h(C.sHosts)}</th></tr></thead><tbody>${
    [8, 12, 16, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32].map((p) => { const m = p === 0 ? 0 : (0xffffffff << (32 - p)) >>> 0; return `<tr><td>/${p}</td><td class="mono">${ip4str(m)}</td><td class="mono">${ip4str(~m >>> 0)}</td><td class="r">${N(p === 32 ? 1 : p === 31 ? 2 : 2 ** (32 - p) - 2)}</td></tr>`; }).join('')}</tbody></table></div></details>`;
}
function splitTable(s, p) {
  const r = split4(s.network, s.prefix, p, 256);
  if (r.error) return '';
  return `<p class="small">${h(tr(C.sSplitRes, { n: N(r.count), p, h: N(r.list[0].hosts) }))}${r.count > 256 ? ' ' + h(C.sSplitMax) : ''}</p>
    <div class="scroll tall"><table><thead><tr><th>#</th><th>${h(C.sColNet)}</th><th>${h(C.sColRange)}</th><th>${h(C.sColBc)}</th></tr></thead><tbody>${
    r.list.map((x, i) => `<tr><td class="muted">${i + 1}</td><td class="mono">${ip4str(x.network)}/${p}</td><td class="mono">${ip4str(x.first)} – ${ip4str(x.last)}</td><td class="mono">${ip4str(x.broadcast)}</td></tr>`).join('')}</tbody></table></div>`;
}
function out6(x) {
  const s = subnet6(x);
  if (s.error) return errBox(s.error === 'mask' ? C.sErrMask6 : C.sErrIp);
  return `${s.guessed ? `<p class="small muted">${h(C.sGuess6)}</p>` : ''}${kv([
    [C.sShort, h(s.short) + ' /' + s.prefix, 'w2'], [C.sFull, h(s.full), 'w2'], [C.sNet6, h(s.network) + '/' + s.prefix, 'w2'], [C.sLast6, h(s.last), 'w2'],
    [C.sPrefix, '/' + s.prefix], [C.sCount, s.bits >= 64 ? '2<sup>' + s.bits + '</sup>' : N(s.count)], [C.sKind, h(kindName(s.kind))],
  ])}${s.bits >= 64 ? `<p class="small muted">2<sup>${s.bits}</sup> = ${N(s.count)}</p>` : ''}<p class="small mono fp"><span class="muted">${h(C.sPtr)}:</span> ${h(s.ptr)}</p><div class="row">${shareBtn()}</div>`;
}

// ── 2. Tra MAC ──
function vMac(el, q) {
  const { res } = form(el, { label: C.mIn, ph: C.mPh, btn: C.go, val: q ? q.replace(/,/g, '\n') : '', multi: true }, run);
  async function run(text) {
    const list = splitList(text).slice(0, 500);
    if (!list.length) { res.innerHTML = ''; return; }
    if (list.length <= 20) setUrl(list.join(','));
    res.innerHTML = `<p class="prog">${ic('loader-circle', 'ic spin')}<span>${h(C.mLoad)}</span></p>`;
    let db;
    try { db = await getOui(); } catch { res.innerHTML = errBox(C.mLoadErr); return; }
    const rows = list.map((s) => {
      const hex = parseMac(s);
      if (!hex) return `<tr><td class="mono">${h(s)}</td><td colspan="2" class="bad">${h(C.mBad)}</td></tr>`;
      const m = macInfo(hex), v = vendorOf(db, hex), notes = [];
      if (m.broadcast) notes.push(C.mBcast); else if (m.multicast) notes.push(C.mMulti);
      if (m.local && !m.broadcast) notes.push(C.mRandom);
      if (!m.full) notes.push(C.mOuiOnly);
      return `<tr><td class="mono nw">${h(m.full ? m.colon : m.colon + ':…')}</td><td>${v ? `<b>${h(v)}</b>` : `<span class="muted">${h(m.local || m.multicast ? '–' : C.mUnknown)}</span>`}</td><td class="small">${notes.map(h).join('<br>')}</td></tr>`;
    });
    const one = list.length === 1 && parseMac(list[0]) && macInfo(parseMac(list[0]));
    res.innerHTML = `<p class="small muted">${h(tr(C.mCount, { n: N(list.length) }))}</p><div class="scroll"><table><thead><tr><th>${h(C.mColMac)}</th><th>${h(C.mColVendor)}</th><th>${h(C.mColNote)}</th></tr></thead><tbody>${rows.join('')}</tbody></table></div>`
      + (one && one.full ? `<div class="card small"><b>${h(C.mFormats)}</b><div class="fmts">${[one.colon, one.dash, one.dot, one.bare, one.colon.toLowerCase()].map((f) => `<button type="button" class="chip mono" data-copy="${h(f)}" title="${h(C.copy)}">${ic('copy')}<span>${h(f)}</span></button>`).join('')}</div></div>` : '')
      + `<div class="row">${shareBtn()}</div>`;
  }
  if (q) run(q.replace(/,/g, '\n'));
}

// ── 3. Sơ đồ mạng (tải lười) ──
function vMap(el) {
  el.innerHTML = busyBox();
  import('./mapedit.js').then((m) => { if (tool === 'map') destroy = m.mount(el, C, getOui); }).catch(() => { el.innerHTML = errBox(C.err.network); });
}

// ── 4. IP của tôi ──
async function vIp(el) {
  el.innerHTML = busyBox();
  const j = await api('myip');
  if (!j.ok) { el.innerHTML = errBox(errText(j)); return; }
  const loc = [j.city, j.region, j.country].filter(Boolean).join(', ');
  el.innerHTML = `<div class="bigip"><span class="mono">${h(j.ip)}</span><button type="button" class="btn sm" data-copy="${h(j.ip)}">${ic('copy')}<span>${h(C.copy)}</span></button></div>
    ${kv([[C.iVer, 'IPv' + (j.v || '?')], [C.iAsn, j.asn ? 'AS' + j.asn + (j.org ? ' · ' + h(j.org) : '') : '–', 'w2'], [C.iLoc, h(loc || '–')], [C.iTz, h(j.timezone || '–')], [C.iProto, h([j.http, j.tls].filter(Boolean).join(' · ') || '–')]])}
    <p class="small muted">${h(C.iNote)}</p>
    <div class="row"><button type="button" class="btn sm" data-goto="ports">${ic('radar')}<span>${h(C.iCheckPorts)}</span></button><button type="button" class="btn sm" data-goto="whois|${h(j.ip)}">${ic('landmark')}<span>${h(C.iWhois)}</span></button></div>`;
}

// ── 5. DNS ──
const DNS_TYPES = ['A', 'AAAA', 'MX', 'TXT', 'NS', 'CNAME', 'SOA', 'SRV', 'CAA', 'PTR'], ALL = ['A', 'AAAA', 'MX', 'NS', 'TXT', 'CAA', 'SOA'];
function vDns(el, q) {
  const t0 = (params.get('type') || 'A').toUpperCase();
  const { res } = form(el, { label: C.dIn, ph: C.dPh, btn: C.go, val: q, inputmode: 'url',
    extra: `<label><span>${h(C.dType)}</span><select id="dt">${['ALL', ...DNS_TYPES].map((t) => `<option${t === t0 ? ' selected' : ''}>${t}</option>`).join('')}</select></label>` }, run);
  const sel = $('#dt', el);
  async function run(name) {
    if (!name) return;
    const type = sel.value;
    setUrl(name);
    const u = new URL(location.href); u.searchParams.set('type', type); history.replaceState(null, '', u.pathname + u.search);
    res.innerHTML = busyBox();
    const types = type === 'ALL' ? ALL : [type], parts = [];
    for (const t of types) {
      const j = await api('dns', { name, type: t });
      if (!j.ok) { parts.push(errBox(t + ': ' + errText(j))); if (j.code === 'rate' || j.code === 'input') break; continue; }
      parts.push(dnsTable(j, types.length > 1));
    }
    res.innerHTML = parts.join('') + `<div class="row">${shareBtn()}</div>`;
  }
  if (q) run(q);
}
function dnsTable(j, compact) {
  const rows = j.answers.length ? j.answers : [];
  const head = `<p class="small"><b>${h(j.type)}</b> · ${h(j.name)} · ${h(C.dStatus)}: <span class="${j.status === 'NOERROR' ? 'ok' : 'bad'}">${h(j.status)}</span>${j.ad ? ` · <span class="ok">${ic('lock')} ${h(C.dAd)}</span>` : ''} · ${fmtMs(j.ms, L)}</p>`;
  if (!rows.length) return `<div class="card">${head}<p class="muted small">${h(tr(C.dNone, { t: j.type }))}</p>${!compact && j.authority.length ? authTable(j.authority) : ''}</div>`;
  return `<div class="card">${head}<div class="scroll"><table><thead><tr><th>${h(C.dColName)}</th><th>${h(C.dColType)}</th><th class="r">${h(C.dColTtl)}</th><th>${h(C.dColData)}</th></tr></thead><tbody>${
    rows.map((a) => `<tr><td class="mono fp">${h(a.name)}</td><td>${h(a.type)}</td><td class="r">${N(a.ttl)}</td><td class="mono fp">${h(a.data)}</td></tr>`).join('')}</tbody></table></div></div>`;
}
const authTable = (list) => `<p class="small muted">${h(C.dAuth)}</p><div class="scroll"><table><tbody>${list.map((a) => `<tr><td class="mono fp">${h(a.name)}</td><td>${h(a.type)}</td><td class="mono fp">${h(a.data)}</td></tr>`).join('')}</tbody></table></div>`;

// ── 5b. Email tên miền (MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI – chữ kết quả do Worker trả theo ngôn ngữ) ──
const LV_CLS = ['ok', 'muted', 'warn', 'bad'], LV_IC = ['circle-check', 'info', 'triangle-alert', 'circle-x'];
function vMail(el, q) {
  const sel0 = params.get('dkim') || '';
  const { res } = form(el, { label: C.lIn, ph: C.lPh, btn: C.check, val: q, inputmode: 'email',
    extra: `<label><span>${h(C.lSel)}</span><input id="ds" value="${h(sel0)}" placeholder="${h(C.lSelPh)}" spellcheck="false" autocapitalize="off"></label>` }, run);
  const ds = $('#ds', el);
  async function run(d) {
    if (!d) return;
    setUrl(d);
    const sel = ds.value.trim();
    if (sel) { const u = new URL(location.href); u.searchParams.set('dkim', sel); history.replaceState(null, '', u.pathname + u.search); }
    res.innerHTML = busyBox();
    const j = await api('mail', { domain: d, dkim: sel, lang: L });
    if (!j.ok) { res.innerHTML = errBox(errText(j)); return; }
    const cards = Object.entries(j.areas).map(([a, x]) => `<div><small>${h(a)}</small><b class="${LV_CLS[x.level]}">${x.score != null ? N(x.score) + ' · ' : ''}${h(j.findings.find((f) => f.area === a && f.level === x.level).levelName)}</b></div>`).join('');
    const rows = j.findings.map((f) => `<tr><td class="nw"><b>${h(f.area)}</b></td><td class="nw ${LV_CLS[f.level]}">${ic(LV_IC[f.level])} ${h(f.levelName)}</td><td>${h(f.title)}${f.detail ? `<br><small class="muted">${h(f.detail)}</small>` : ''}${f.fix ? `<div class="mono small fp"><span class="muted">${h(C.lFix)}:</span> ${h(f.fix).replace(/\n/g, '<br>')} <button type="button" class="btn sm" data-copy="${h(f.fix)}">${ic('copy')}<span>${h(C.copy)}</span></button></div>` : ''}</td></tr>`).join('');
    const r = j.records;
    const recRows = [['MX', (r.mx || []).join(' · ')], ['SPF', r.spf], ['DKIM', (r.dkim || []).map((k) => `${k.sel} (${k.type}${k.bits ? ' ' + k.bits : ''})`).join(' · ')], ['DMARC', r.dmarc + (r.dmarcFrom && r.dmarcFrom !== j.domain ? ` (${r.dmarcFrom})` : '')],
      ['MTA-STS', [r.mtaSts, r.mode].filter(Boolean).join(' · ')], ['TLS-RPT', r.tlsRpt], ['BIMI', r.bimi]].filter(([, v]) => v);
    res.innerHTML = `<div class="grade-row"><div class="grade g${j.grade}">${j.grade}</div><div><b>${h(C.lScore)}: ${N(j.score)}/100</b><br><span class="small">${h(j.domain)} · ${h(tr(C.lLookups, { n: j.lookups }))} · ${fmtMs(j.ms, L)}</span></div></div>
      ${j.partial ? errBox(j.partialNote) : ''}<div class="stats">${cards}</div>
      <div class="card"><div class="scroll"><table><thead><tr><th>${h(C.lArea)}</th><th>${h(C.lLevel)}</th><th>${h(C.lResult)}</th></tr></thead><tbody>${rows}</tbody></table></div></div>
      ${recRows.length ? `<details class="card"><summary>${h(C.lRecords)}</summary><div class="scroll"><table><tbody>${recRows.map(([k, v]) => `<tr><th>${h(k)}</th><td class="mono fp">${h(v)}</td></tr>`).join('')}</tbody></table></div></details>` : ''}
      <p class="small muted">${h(C.lNote)}</p><div class="row">${shareBtn()}</div>`;
  }
  if (q) run(q);
}

// ── 6. Kiểm tra web ──
function vWeb(el, q) {
  const { res } = form(el, { label: C.wIn, ph: C.wPh, btn: C.check, val: q, inputmode: 'url' }, run);
  async function run(u) {
    if (!u) return;
    setUrl(u);
    res.innerHTML = busyBox();
    const j = await api('http', { url: u });
    if (!j.ok) { res.innerHTML = errBox(errText(j)) + `<p class="small muted">${h(C.wPorts)}</p>`; return; }
    const https = String(j.final).startsWith('https:');
    const checks = j.checks.map((c) => { const [n, d] = C.checks[c.id] || [c.id, '']; return `<li class="${c.ok ? 'ok' : 'bad'}">${ic(c.ok ? 'circle-check' : 'circle-x')}<span><b>${h(n)}</b> <small class="muted">${h(d)}</small></span></li>`; }).join('');
    const hops = j.hops.map((x, i) => `<tr><td class="muted">${i + 1}</td><td>${x.blocked ? `<span class="bad">${ic('x')}</span>` : `<span class="st st${String(x.status)[0]}">${x.status}</span>`}</td><td class="fp mono">${h(x.url)}</td><td class="r nw">${x.ms != null ? fmtMs(x.ms, L) : ''}</td></tr>`).join('');
    const last = j.hops.filter((x) => x.headers).pop() || { headers: {} };
    res.innerHTML = `<div class="grade-row"><div class="grade g${j.grade}">${j.grade}</div><div><b>${h(C.wScore)}: ${N(j.score)}/100</b><br><span class="small">${h(C.wFinal)}: <span class="mono fp">${h(j.final)}</span> · ${h(C.wStatus)} ${j.status} · ${fmtMs(j.ms, L)}</span></div></div>
      <p class="small ${https ? 'ok' : 'bad'}">${ic(https ? 'lock' : 'lock-open')} ${h(https ? C.wCert : C.wNoHttps)}</p>
      ${j.blockedHop ? errBox(C.wBlockedHop) : ''}${j.hops.some((x) => x.tooMany) ? errBox(C.wTooMany) : ''}
      <ul class="checks">${checks}</ul>
      <div class="card"><h3>${h(C.wHops)}</h3><div class="scroll"><table><tbody>${hops}</tbody></table></div></div>
      <details class="card"><summary>${h(C.wHeaders)}</summary><div class="scroll"><table><tbody>${Object.entries(last.headers).map(([k, v]) => `<tr><th class="mono">${h(k)}</th><td class="mono fp">${h(v)}</td></tr>`).join('') || `<tr><td class="muted">${h(C.none)}</td></tr>`}</tbody></table></div></details>
      <div class="row">${shareBtn()}</div>`;
  }
  if (q) run(q);
}

// ── 7. WHOIS / RDAP ──
function vWhois(el, q) {
  const { res } = form(el, { label: C.hIn, ph: C.hPh, btn: C.go, val: q }, run);
  async function run(x) {
    if (!x) return;
    setUrl(x);
    res.innerHTML = busyBox();
    const j = await api('whois', { q: x });
    const vn = /\.vn\.?$/i.test(x);
    if (!j.ok) { res.innerHTML = errBox(errText(j)) + (vn ? `<p class="small muted">${h(C.hVnNote)}</p>` : ''); return; }
    const s = j.summary, exp = s.expires ? Math.floor((new Date(s.expires) - Date.now()) / 864e5) : null;
    const hid = `<span class="muted">${h(C.hHidden)}</span>`;
    res.innerHTML = `${kv([
      [C.hName, h(s.name || j.query) + (s.unicode && s.unicode !== s.name ? ' (' + h(s.unicode) + ')' : ''), 'w2'],
      j.kind === 'domain' && [C.hRegistrar, h(s.registrar) || '–'], [C.hRegistrant, h(s.registrant) || (j.kind === 'domain' ? hid : '–')],
      s.registered && [C.hReg, dt(s.registered)], s.changed && [C.hChg, dt(s.changed)],
      s.expires && [C.hExp, dt(s.expires) + (exp != null ? ` <small class="${exp < 0 ? 'bad' : exp < 30 ? 'warn' : 'muted'}">${h(exp < 0 ? C.hExpired : tr(C.hDays, { n: N(exp) }))}</small>` : '')],
      s.range && [C.hRange, h(s.range), 'w2'], s.cidr && s.cidr.length && [C.hCidr, h(s.cidr.join(', '))], s.type && [C.hType, h(s.type)], s.country && [C.hCountry, h(s.country)],
      s.parent && [C.hParent, h(s.parent)], s.handle && [C.hHandle, h(s.handle)], j.kind === 'domain' && s.dnssec != null && [C.hDnssec, s.dnssec ? C.yes : C.no],
    ])}${s.nameservers && s.nameservers.length ? `<div class="card small"><b>${h(C.hNs)}</b><div class="mono">${s.nameservers.map(h).join('<br>')}</div></div>` : ''}
      ${s.status && s.status.length ? `<p class="small"><span class="muted">${h(C.hStatus)}:</span> ${s.status.map((x) => `<span class="chip">${h(x)}</span>`).join(' ')}</p>` : ''}
      <p class="small muted">${h(C.hSource)}: <span class="fp">${h(j.source)}</span> · ${fmtMs(j.ms, L)}</p><div class="row">${shareBtn()}</div>`;
  }
  if (q) run(q);
}

// ── 8. Cổng mở – chỉ IP của chính người xem ──
async function vPorts(el) {
  el.innerHTML = `<p class="scope">${ic('shield-check')}<b>${h(C.pOnly)}</b></p><div id="me">${busyBox()}</div>
    <div class="card"><div class="row sb"><b>${h(C.pPick)}</b><span><button type="button" class="btn sm" id="pa">${h(C.pAll)}</button> <button type="button" class="btn sm" id="pn">${h(C.pNone)}</button></span></div>
    <div class="ports">${PORTS.map((p) => `<label class="r${p.r}"><input type="checkbox" value="${p.p}" checked><span><b>${p.p}</b> ${h(p.n)}</span></label>`).join('')}</div>
    <div class="row"><label class="inl">${h(C.pCustom)} <input id="pc" inputmode="numeric" maxlength="5" size="6" placeholder="1–65535"></label></div></div>
    <div class="row"><button type="button" class="btn pri" id="pr">${ic('radar')}<span>${h(C.pRun)}</span></button><span class="note">${h(C.pLimit)}</span></div><div id="res"></div>`;
  const res = $('#res', el), boxes = $$('.ports input', el);
  $('#pa', el).onclick = () => boxes.forEach((b) => { b.checked = true; });
  $('#pn', el).onclick = () => boxes.forEach((b) => { b.checked = false; });
  api('myip').then((j) => { const me = $('#me', el); if (me) me.innerHTML = j.ok ? kv([[C.pYourIp, `<span class="mono">${h(j.ip)}</span>`, 'w2'], [C.iAsn, j.asn ? 'AS' + j.asn + (j.org ? ' · ' + h(j.org) : '') : '–', 'w2']]) : errBox(errText(j)); });
  $('#pr', el).onclick = async () => {
    const ports = boxes.filter((b) => b.checked).map((b) => b.value).join(','), custom = $('#pc', el).value.trim();
    if (!ports && !custom) return;
    const btn = $('#pr', el); btn.disabled = true;
    res.innerHTML = busyBox();
    const j = await api('ports', { ports, ...(custom ? { custom } : {}) }, { 'x-tnk-web': '1' });
    btn.disabled = false;
    if (!j.ok) { res.innerHTML = errBox(errText(j)); return; }
    const open = j.results.filter((r) => r.open), bad = open.filter((r) => r.risk >= 1);
    const desc = (p) => { const x = PORTS.find((q) => q.p === p); return x ? x[L] : ''; };
    res.innerHTML = `<p class="sum ${bad.length ? 'bad' : open.length ? 'warn' : 'ok'}">${ic(open.length ? 'triangle-alert' : 'circle-check')}<b>${h(open.length ? tr(C.pSumOpen, { n: open.length }) : C.pSumNone)}</b></p>
      ${bad.length ? `<p class="small">${h(C.pDanger)}</p>` : ''}
      <div class="scroll"><table><thead><tr><th class="r">${h(C.pColPort)}</th><th>${h(C.pColSvc)}</th><th>${h(C.pColState)}</th><th>${h(C.pColRisk)}</th></tr></thead><tbody>${
      j.results.map((r) => `<tr class="${r.open ? 'op r' + (r.risk ?? 0) : ''}"><td class="r mono">${r.port}</td><td>${h(r.svc || '–')}</td><td class="nw">${r.open ? `<span class="pill on">${h(C.pOpen)}</span>` : `<span class="muted">${h(C.pClosed)}</span>`}</td><td class="small">${r.open ? `<b>${h(r.risk != null ? C.pRisk[r.risk] : '')}</b>${r.risk != null ? ' – ' : ''}${h(desc(r.port))}` : ''}</td></tr>`).join('')}</tbody></table></div>
      <p class="small muted">${h(j.v === 6 ? C.pV6 + ' ' : '')}${h(C.pCgnat)} · ${fmtMs(j.ms, L)}</p>`;
  };
}

// ── 9. Mạng nội bộ qua app tNetKit trên máy (extension tKit tinsoftware) – tải lười lan.js, không gọi Worker ──
function vLan(el) {
  el.innerHTML = busyBox();
  import('./lan.js').then((m) => { if (tool === 'lan') destroy = m.mount(el, C, () => tool === 'lan'); }).catch(() => { el.innerHTML = errBox(C.err.network); });
}

const VIEWS = { subnet: vSubnet, mac: vMac, map: vMap, ip: vIp, dns: vDns, mail: vMail, web: vWeb, whois: vWhois, ports: vPorts, lan: vLan };
open(tool, params.get('q') || '', false);
