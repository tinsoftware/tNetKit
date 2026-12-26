// tNetKit web – Mạng nội bộ (qua app): trang nhờ app tNetKit trên máy quét LAN qua extension tKit tinsoftware
// (PROTOCOL.md mục 7 – repo tinsoftware/tKit-extension). chrome.runtime.sendMessage / connect tới extension, không qua Worker;
// kết quả quét chỉ hiển thị trong trình duyệt – KHÔNG gửi lên máy chủ. Tải lười từ app.js (?t=lan).
import { ic } from './icons.js';

// ID extension: bản dev (cố định bằng "key") + ID cửa hàng khi có – thử lần lượt.
export const EXT_IDS = [
  'nijjajgpikhdjfnophlofihfamkgcmfd', // bản dev / dev build
  // '', // Chrome Web Store – điền khi có
  // '', // Edge Add-ons – điền khi có
].filter(Boolean);
export const EXT_PAGE = 'https://tinsoftware.net/tkit';

const h = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const tr = (s, o = {}) => String(s).replace(/\{(\w+)\}/g, (_, x) => (o[x] != null ? o[x] : ''));
const rt = () => globalThis.chrome && globalThis.chrome.runtime;

// Firefox: không có chrome.runtime.sendMessage(id) từ trang → content script fxbridge.js của extension chuyển tin qua postMessage
// (chỉ chạy trên trang này). id 'fx' = đường này.
const FX = 'fx';
let fxSeq = 0;
function fxRequest(msg, stream, onProgress, timeoutMs = 0) {
  return new Promise((res) => {
    const id = ++fxSeq;
    let timer;
    const done = (v) => { clearTimeout(timer); window.removeEventListener('message', on); res(v); };
    const on = (ev) => {
      if (ev.source !== window || ev.origin !== location.origin) return;
      const d = ev.data;
      if (!d || d.type !== 'tkit-res' || d.id !== id) return;
      if (d.progress) { onProgress && onProgress(d.progress); return; }
      done(d.reply || null);
    };
    window.addEventListener('message', on);
    if (timeoutMs) timer = setTimeout(() => done(null), timeoutMs);
    window.postMessage({ type: 'tkit-req', id, msg, stream: !!stream }, location.origin);
  });
}

/** gửi một tin tới extension (dạng callback để đọc lastError khi extension không có) */
function send(id, msg, timeoutMs = 0) {
  if (id === FX) return fxRequest(msg, false, null, timeoutMs);
  return new Promise((res) => {
    let done = false, timer;
    const fin = (v) => { if (!done) { done = true; clearTimeout(timer); res(v); } };
    if (timeoutMs) timer = setTimeout(() => fin(null), timeoutMs);
    try {
      rt().sendMessage(id, msg, (r) => { void rt().lastError; fin(r || null); });
    } catch { fin(null); }
  });
}

/** tìm extension: { id, info } hoặc null */
export async function findExt() {
  if (rt() && typeof rt().sendMessage === 'function') {
    for (const id of EXT_IDS) {
      const r = await send(id, { type: 'tkit-ping' }, 2500);
      if (r && r.ok && r.result && r.result.ext === 'tkit') return { id, info: r.result };
    }
  }
  // Firefox (hoặc trình duyệt không cho trang gọi thẳng extension): thử cầu nối postMessage
  const r = await send(FX, { type: 'tkit-ping' }, 1500);
  if (r && r.ok && r.result && r.result.ext === 'tkit') return { id: FX, info: r.result };
  return null;
}

/** lệnh qua cổng connect (có tiến độ) → { ok, result | error } */
function stream(id, msg, onProgress) {
  if (id === FX) return fxRequest(msg, true, onProgress).then((r) => r || { ok: false, error: { code: 'gone' } });
  return new Promise((res) => {
    let port, done = false;
    try { port = rt().connect(id); } catch { res({ ok: false, error: { code: 'gone' } }); return; }
    port.onMessage.addListener((m) => {
      if (m && m.progress) { onProgress && onProgress(m.progress); return; }
      done = true; res(m || { ok: false, error: { code: 'gone' } });
    });
    port.onDisconnect.addListener(() => { void rt().lastError; if (!done) res({ ok: false, error: { code: 'gone' } }); });
    port.postMessage(msg);
  });
}

const ipNum = (s) => String(s).split('.').reduce((a, x) => a * 256 + (+x || 0), 0);

export function mount(el, C, active) {
  const L = C.lang === 'en' ? 'en' : 'vi';
  let ext = null, alive = true;
  const errMsg = (e) => (e && C.lErr[e.code]) || (e && e.message) || C.lErr.internal;
  const errBox = (t) => `<p class="err">${ic('triangle-alert')}<span>${h(t)}</span></p>`;

  function setup(note) {
    const browser = !globalThis.chrome;
    el.innerHTML = `<div class="card lan-setup"><h3>${ic('puzzle')}${h(C.lSetupH)}</h3>
      ${note ? errBox(note) : ''}${browser ? errBox(C.lBrowser) : ''}
      <p class="small">${h(C.lSetupWhy)}</p><ol class="steps">${C.lSteps.map((x) => `<li>${h(x)}</li>`).join('')}</ol>
      <div class="row"><a class="btn pri" href="${h(C.intro)}">${ic('download')}<span>${h(C.lGetApp)}</span></a>
      <a class="btn" href="${EXT_PAGE}">${ic('puzzle')}<span>${h(C.lGetExt)}</span></a>
      <button type="button" class="btn" id="lr">${ic('refresh-cw')}<span>${h(C.lRetry)}</span></button></div></div>
      <p class="scope">${ic('shield-check')}<span>${h(C.lPrivacy)}</span></p>`;
    el.querySelector('#lr').onclick = start;
  }

  function ready() {
    el.innerHTML = `<p class="scope">${ic('plug')}<b>${h(tr(C.lReady, { e: ext.info.version, v: ext.info.tnk.version }))}</b></p>
      <form class="qf" autocomplete="off" id="lf"><label class="grow"><span>${h(C.lRange)}</span><input id="lq" placeholder="${h(C.lPh)}" spellcheck="false" autocapitalize="off"></label>
      <button class="btn pri" type="submit" id="lb">${ic('radar')}<span>${h(C.lScan)}</span></button></form>
      <p class="note">${h(C.lLimit)}${ext.info.granted !== true ? ' ' + h(C.lAsk) : ''}</p>
      <div id="ll"></div><div id="res"></div>
      <p class="scope">${ic('shield-check')}<span>${h(C.lPrivacy)}</span></p>`;
    el.querySelector('#lf').addEventListener('submit', (e) => { e.preventDefault(); scan(el.querySelector('#lq').value.trim()); });
  }

  function localHtml(r) {
    const ifs = (r.ifaces || []).filter((x) => !x.virtual);
    const rows = (ifs.length ? ifs : r.ifaces || []).map((x) => `<tr><td>${h(x.name)}${x.desc ? `<br><small class="muted">${h(x.desc)}</small>` : ''}</td><td class="mono">${h(x.ip)}/${h(x.prefix)}</td><td class="mono">${h(x.gateway || '–')}</td><td class="mono">${h(x.net || '')}</td></tr>`).join('');
    return `<div class="card"><h3>${ic('network')}${h(C.lLocal)}</h3><div class="scroll"><table><thead><tr><th>${h(C.lIface)}</th><th>${h(C.lMyIp)}</th><th>${h(C.lGw)}</th><th>${h(C.lNets)}</th></tr></thead><tbody>${rows}</tbody></table></div></div>`;
  }

  function scanHtml(r) {
    const devs = (r.devices || []).slice().sort((a, b) => ipNum(a.ip) - ipNum(b.ip));
    const tsv = [[C.lColIp, C.lColName, C.lColMac, C.lColVendor, C.lColKind, C.lColPorts].join('\t'),
      ...devs.map((d) => [d.ip, d.name, d.mac, d.vendor, d.kind, (d.ports || []).join(', ')].join('\t'))].join('\n');
    const tag = (d) => (d.self ? ` <span class="tag pc">${h(C.lSelf)}</span>` : '') + (d.gateway ? ` <span class="tag web">${h(C.lGwTag)}</span>` : '');
    return `<p class="sum ${devs.length ? 'ok' : 'warn'}">${ic(devs.length ? 'circle-check' : 'triangle-alert')}<b>${h(tr(C.lDevs, { n: devs.length, t: r.total ?? '?' }))}</b> <span class="note mono">${h(r.range || '')}</span></p>
      ${devs.length ? `<div class="scroll"><table class="lan"><thead><tr><th>${h(C.lColIp)}</th><th>${h(C.lColName)}</th><th>${h(C.lColMac)}</th><th>${h(C.lColVendor)}</th><th>${h(C.lColKind)}</th><th>${h(C.lColPorts)}</th></tr></thead><tbody>${
        devs.map((d) => `<tr><td class="mono nw">${h(d.ip)}</td><td>${h(d.name || '–')}${tag(d)}</td><td class="mono nw">${h(d.mac || '–')}</td><td>${h(d.vendor || '–')}</td><td>${h(d.kind || '–')}</td><td class="mono">${h((d.ports || []).join(', ') || '–')}</td></tr>`).join('')}</tbody></table></div>` : `<p class="small muted">${h(C.lNone)}</p>`}
      <div class="row"><button type="button" class="btn sm" data-copy="${h(tsv)}">${ic('copy')}<span>${h(C.copy)}</span></button><span class="note">${h(C.lMore)}</span></div>`;
  }

  async function scan(range) {
    const btn = el.querySelector('#lb'), ll = el.querySelector('#ll'), res = el.querySelector('#res');
    btn.disabled = true;
    res.innerHTML = `<p class="prog">${ic('loader-circle', 'ic spin')}<span>${h(C.loading)}</span></p>`;
    try {
      const loc = await send(ext.id, { type: 'tkit', app: 'tnk', method: 'tnk.local', params: {}, lang: L });
      if (!alive) return;
      if (!loc || !loc.ok) { res.innerHTML = errBox(errMsg(loc && loc.error)); return; }
      ll.innerHTML = localHtml(loc.result);
      const r = await stream(ext.id, { type: 'tkit', app: 'tnk', method: 'tnk.scan', params: range ? { value: range } : {}, lang: L }, (p) => {
        if (!alive) return;
        const pct = p.total ? Math.min(100, Math.round((p.done / p.total) * 100)) : 0;
        res.innerHTML = `<p class="prog">${ic('loader-circle', 'ic spin')}<span>${h(C.lProg)} ${p.total ? h(`${p.done}/${p.total}`) : ''}</span></p><div class="bar"><i style="width:${pct}%"></i></div>`;
      });
      if (!alive) return;
      res.innerHTML = r.ok ? scanHtml(r.result) : errBox(errMsg(r.error));
    } finally {
      if (btn.isConnected) btn.disabled = false;
    }
  }

  async function start() {
    el.innerHTML = `<p class="prog">${ic('loader-circle', 'ic spin')}<span>${h(C.lCheck)}</span></p>`;
    ext = await findExt();
    if (!alive || !active()) return;
    if (!ext) setup('');
    else if (!ext.info.apps || !ext.info.apps.tnk || !ext.info.tnk) setup(C.lNoApp);
    else ready();
  }

  void start();
  return () => { alive = false; };
}
