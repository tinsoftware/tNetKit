// tNetKit web – trình soạn sơ đồ mạng (SVG kéo thả, chạy hết trên trình duyệt, tự lưu localStorage – không gửi gì lên máy chủ).
// Nhiều sơ đồ (danh sách trong localStorage, sơ đồ cũ tự chuyển sang), Sơ đồ mới: trống · ví dụ · 10 mẫu phổ biến
// (map-templates.<lang>.json – sinh từ lõi app máy tính: scripts/gen-web-templates.sh).
// Chuột & cảm ứng qua Pointer Events: kéo nút, kéo nền để cuộn, lăn chuột / chụm 2 ngón để phóng to. Lõi dữ liệu & vẽ: netmap.js.
import { ic } from './icons.js';
import { TYPES, LINK_KINDS, LINK_STYLE, normalize, emptyDoc, newId, autoLayout, bounds, graphSvg, exportSvg, sampleDoc } from './netmap.js';
import { parseMac, vendorOf } from './net.js';

const KEY = 'tnk-web.netmap', IDX = 'tnk-web.maps', CUR = 'tnk-web.map.cur', MKEY = (id) => 'tnk-web.map.' + id, GRID = 20, MAX_UNDO = 100;
const ls = { get(k) { try { return localStorage.getItem(k); } catch { return null; } }, set(k, v) { try { localStorage.setItem(k, v); } catch { /* đầy / bị chặn */ } }, del(k) { try { localStorage.removeItem(k); } catch { /* */ } } };
const newMapId = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
/** danh sách sơ đồ [{id, title, n, t}] – lần đầu chuyển sơ đồ cũ (một sơ đồ) thành mục đầu tiên */
function readIdx() {
  let l = null;
  try { l = JSON.parse(ls.get(IDX) || 'null'); } catch { l = null; }
  if (!Array.isArray(l)) {
    l = [];
    const old = ls.get(KEY);
    if (old) { try { const d = normalize(JSON.parse(old)), id = newMapId(); ls.set(MKEY(id), JSON.stringify(d)); l.push({ id, title: d.title, n: d.nodes.length, t: Date.now() }); ls.set(CUR, id); ls.del(KEY); } catch { /* hỏng */ } }
    ls.set(IDX, JSON.stringify(l));
  }
  return l.filter((m) => m && typeof m.id === 'string');
}
let tplCache = null;
const h = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const dl = (name, data, type) => {
  const a = document.createElement('a'); a.href = URL.createObjectURL(data instanceof Blob ? data : new Blob([data], { type })); a.download = name;
  document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
};

/**
 * Gắn trình soạn vào `root`. C = chữ giao diện (cfg), getOui() → Promise bảng OUI (dùng chung với thẻ Tra MAC).
 * Trả về hàm huỷ (gỡ phím tắt khi đổi sang công cụ khác).
 */
export function mount(root, C, getOui) {
  let maps = readIdx(), cur = ls.get(CUR);
  if (!maps.some((m) => m.id === cur)) cur = maps[0] ? maps[0].id : null;
  let doc = (cur && load(cur)) || emptyDoc(C.nTitleDef);
  if (!cur) { cur = newMapId(); maps.unshift({ id: cur, title: doc.title, n: 0, t: Date.now() }); ls.set(IDX, JSON.stringify(maps)); ls.set(CUR, cur); }
  let view = { tx: 0, ty: 0, k: 1 };
  let sel = null; // { n: id } | { l: chỉ số dây }
  let mode = 'select', linkKind = 'lan', src = null, snap = true, editSnap = null, raf = 0, saveT = 0, msgT = 0;
  const undo = [], redo = [];
  const theme = () => (document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light');

  root.innerHTML = `<div class="nm-bar nm-maps"><label class="nm-pick">${ic('network')}<select id="nm-map" aria-label="${h(C.nMaps)}"></select></label>
    <button type="button" class="btn sm pri" data-act="newmap">${ic('file-plus')}<span>${h(C.nNew)}</span></button>
    <span class="grp"><button type="button" class="ib" data-act="rename" title="${h(C.nRename)}" aria-label="${h(C.nRename)}">${ic('pencil')}</button><button type="button" class="ib" data-act="dupmap" title="${h(C.nMapDup)}" aria-label="${h(C.nMapDup)}">${ic('copy')}</button><button type="button" class="ib" data-act="delmap" title="${h(C.nMapDel)}" aria-label="${h(C.nMapDel)}">${ic('trash-2')}</button></span></div>
  <div class="nm-bar nm-types" role="toolbar" aria-label="${h(C.nAdd)}">${Object.keys(TYPES).map((t) => `<button type="button" class="nm-type" data-add="${t}" title="${h(C.nAdd)}: ${h(C.nTypes[t])}"><span style="color:${TYPES[t].color}">${ic(TYPES[t].icon)}</span>${h(C.nTypes[t])}</button>`).join('')}</div>
  <div class="nm-bar">
    <span class="seg"><button type="button" data-mode="select" title="${h(C.nSelect)}">${ic('mouse-pointer-2')}<span>${h(C.nSelect)}</span></button><button type="button" data-mode="connect" title="${h(C.nConnect)}">${ic('cable')}<span>${h(C.nConnect)}</span></button></span>
    <label class="nm-kind" title="${h(C.nLinkKind)}"><select id="nm-kind" aria-label="${h(C.nLinkKind)}">${LINK_KINDS.map((k) => `<option value="${k}">${h(C.nLinks[k])}</option>`).join('')}</select></label>
    <span class="grp"><button type="button" class="ib" data-act="undo" title="${h(C.nUndo)}" aria-label="${h(C.nUndo)}">${ic('undo-2')}</button><button type="button" class="ib" data-act="redo" title="${h(C.nRedo)}" aria-label="${h(C.nRedo)}">${ic('redo-2')}</button><button type="button" class="ib" data-act="del" title="${h(C.nDel)}" aria-label="${h(C.nDel)}">${ic('trash-2')}</button></span>
    <span class="grp"><button type="button" class="ib" data-act="zout" title="${h(C.nZoomOut)}" aria-label="${h(C.nZoomOut)}">${ic('zoom-out')}</button><button type="button" class="ib" data-act="zin" title="${h(C.nZoomIn)}" aria-label="${h(C.nZoomIn)}">${ic('zoom-in')}</button><button type="button" class="ib" data-act="fit" title="${h(C.nFit)}" aria-label="${h(C.nFit)}">${ic('maximize')}</button><button type="button" class="ib" data-act="snap" title="${h(C.nSnap)}" aria-label="${h(C.nSnap)}">${ic('grid-3x3')}</button></span>
    <button type="button" class="btn sm pri" data-act="layout">${ic('workflow')}<span>${h(C.nLayout)}</span></button>
  </div>
  <div class="nm-wrap"><div class="nm-stage"><svg class="nm" role="application" aria-label="${h(C.nTitleDef)}"><defs><pattern id="nm-grid" width="${GRID}" height="${GRID}" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r="1" class="gd"/></pattern></defs><g class="vp"></g></svg>
    <div class="nm-msg" hidden></div><div class="nm-empty" hidden>${h(C.nEmpty)}</div></div>
    <aside class="nm-side"></aside></div>
  <div class="nm-bar nm-io"><span class="muted small">${ic('download')} ${h(C.nExport)}:</span>
    <button type="button" class="btn sm" data-act="png">${ic('image')}<span>${h(C.nPng)}</span></button><button type="button" class="btn sm" data-act="svg">${ic('file-code')}<span>${h(C.nSvg)}</span></button><button type="button" class="btn sm" data-act="json">${ic('file-json')}<span>${h(C.nJson)}</span></button>
    <button type="button" class="btn sm" data-act="import">${ic('upload')}<span>${h(C.nImport)}</span></button><button type="button" class="btn sm" data-act="print">${ic('printer')}<span>${h(C.nPrint)}</span></button>
    <input type="file" id="nm-file" accept=".json,application/json" hidden></div>
  <dialog class="nm-dlg" aria-label="${h(C.nNew)}"><form method="dialog"><h3>${ic('file-plus')} ${h(C.nNew)}</h3>
    <label class="nm-nm"><span>${h(C.nTitle)}</span><input id="nm-newname" maxlength="120"></label>
    <div class="nm-tpls" role="listbox" aria-label="${h(C.nTpls)}"></div>
    <p class="nm-dlg-f"><button type="button" class="btn sm" data-act="dlgx">${h(C.nCancel)}</button><button type="button" class="btn sm pri" data-act="dlgok">${ic('plus')}<span>${h(C.nCreate)}</span></button></p></form></dialog>`;

  const svg = root.querySelector('svg.nm'), vp = svg.querySelector('.vp'), side = root.querySelector('.nm-side'), stage = root.querySelector('.nm-stage');
  const msgEl = root.querySelector('.nm-msg'), emptyEl = root.querySelector('.nm-empty'), fileIn = root.querySelector('#nm-file');

  // ── lưu / hoàn tác ──
  function load(id) { try { const v = ls.get(MKEY(id)); return v ? normalize(JSON.parse(v)) : null; } catch { return null; } }
  function saveNow() {
    clearTimeout(saveT);
    ls.set(MKEY(cur), JSON.stringify(doc));
    const m = maps.find((x) => x.id === cur);
    if (m) { m.title = doc.title; m.n = doc.nodes.length; m.t = Date.now(); }
    ls.set(IDX, JSON.stringify(maps)); ls.set(CUR, cur);
    renderMaps();
  }
  const save = () => { clearTimeout(saveT); saveT = setTimeout(saveNow, 250); };
  const mapSel = root.querySelector('#nm-map');
  function renderMaps() {
    mapSel.innerHTML = [...maps].sort((a, b) => b.t - a.t).map((m) => `<option value="${h(m.id)}"${m.id === cur ? ' selected' : ''}>${h(m.title || C.nTitleDef)} · ${h(C.nStats.replace('{n}', m.n).replace(/ · .*$/, ''))}</option>`).join('');
  }
  function openMap(id) {
    if (id === cur) return;
    saveNow();
    const d = load(id);
    if (!d) return;
    cur = id; doc = d; undo.length = 0; redo.length = 0; sel = null; src = null;
    ls.set(CUR, cur); changed(true); fit();
  }
  function addMap(d, m) {
    saveNow();
    const ids = new Set(maps.map((x) => (x.title || '').toLowerCase()));
    let t = d.title || C.nTitleDef, k = 2;
    while (ids.has(t.toLowerCase())) t = `${d.title || C.nTitleDef} (${k++})`;
    d.title = t;
    cur = newMapId(); maps.push({ id: cur, title: t, n: d.nodes.length, t: Date.now() });
    doc = d; undo.length = 0; redo.length = 0; sel = null; src = null;
    saveNow(); changed(true); fit(); if (m) msg(m);
  }
  // ── hộp Sơ đồ mới: trống · ví dụ · mẫu ──
  const dlg = root.querySelector('.nm-dlg'), tplBox = dlg.querySelector('.nm-tpls'), nameIn = dlg.querySelector('#nm-newname');
  let tpls = [], pick = 0, nameTouched = false;
  const thumb = (d) => { const b = bounds(d, 30); return `<svg viewBox="${b.x} ${b.y} ${b.w} ${b.h}" preserveAspectRatio="xMidYMid meet" aria-hidden="true">${graphSvg(d, { theme: theme() })}</svg>`; };
  function pickTpl(i) {
    pick = i;
    tplBox.querySelectorAll('.nm-tpl').forEach((el, k) => { el.classList.toggle('on', k === i); el.setAttribute('aria-selected', k === i ? 'true' : 'false'); });
    if (!nameTouched) nameIn.value = tpls[i].name;
  }
  async function openNew() {
    tpls = [{ id: '', name: C.nBlank, desc: C.nBlankD, map: emptyDoc(C.nTitleDef) }, { id: 'sample', name: C.nSample, desc: C.nSampleD, map: sampleDoc(C.lang) }];
    if (!tplCache) { try { const r = await fetch(`/map-templates.${C.lang === 'en' ? 'en' : 'vi'}.json`); if (r.ok) tplCache = await r.json(); } catch { /* ngoại tuyến */ } }
    if (Array.isArray(tplCache)) tpls.push(...tplCache);
    tplBox.innerHTML = tpls.map((t, i) => `<button type="button" class="nm-tpl" role="option" data-tpl="${i}"><span class="th">${t.map && t.map.nodes && t.map.nodes.length ? thumb(normalize(t.map)) : ic(t.id ? 'network' : 'file-plus')}</span>${t.level ? `<em class="lv l${t.level}">${h(C.nLevels[t.level - 1])}</em>` : ''}<b>${h(t.name)}</b><small>${h(t.desc)}</small></button>`).join('');
    nameTouched = false; pickTpl(0);
    if (dlg.showModal) dlg.showModal(); else dlg.setAttribute('open', '');
  }
  const closeDlg = () => { if (dlg.close) dlg.close(); else dlg.removeAttribute('open'); };
  function createFromDlg() {
    const t = tpls[pick]; if (!t) return;
    const d = normalize(JSON.parse(JSON.stringify(t.map)));
    d.title = nameIn.value.trim().slice(0, 120) || t.name;
    closeDlg();
    addMap(d, '');
  }
  tplBox.addEventListener('click', (e) => { const b = e.target.closest('[data-tpl]'); if (b) pickTpl(+b.dataset.tpl); });
  tplBox.addEventListener('dblclick', (e) => { const b = e.target.closest('[data-tpl]'); if (b) { pickTpl(+b.dataset.tpl); createFromDlg(); } });
  nameIn.addEventListener('input', () => { nameTouched = true; });
  mapSel.addEventListener('change', () => openMap(mapSel.value));
  const snapOf = () => JSON.stringify(doc);
  const push = (s = snapOf()) => { undo.push(s); if (undo.length > MAX_UNDO) undo.shift(); redo.length = 0; };
  const restore = (s) => { doc = JSON.parse(s); if (sel && sel.n && !doc.nodes.some((n) => n.id === sel.n)) sel = null; if (sel && sel.l != null && !doc.links[sel.l]) sel = null; changed(true); };
  const doUndo = () => { if (!undo.length) return; redo.push(snapOf()); restore(undo.pop()); };
  const doRedo = () => { if (!redo.length) return; undo.push(snapOf()); restore(redo.pop()); };
  function changed(sideToo = false) { draw(); if (sideToo) renderSide(); save(); bar(); }
  const msg = (t) => { msgEl.textContent = t; msgEl.hidden = !t; clearTimeout(msgT); if (t) msgT = setTimeout(() => { msgEl.hidden = true; }, 3500); };

  // ── vẽ ──
  function draw() {
    cancelAnimationFrame(raf); raf = 0;
    vp.setAttribute('transform', `translate(${view.tx.toFixed(1)} ${view.ty.toFixed(1)}) scale(${view.k.toFixed(4)})`);
    vp.innerHTML = `<rect x="-20000" y="-20000" width="40000" height="40000" fill="${snap ? 'url(#nm-grid)' : 'transparent'}" class="bgr"/>`
      + graphSvg(doc, { interactive: true, theme: theme(), selNode: sel && sel.n, selLink: sel && sel.l, srcNode: src });
    emptyEl.hidden = doc.nodes.length > 0;
  }
  const drawSoon = () => { if (!raf) raf = requestAnimationFrame(draw); };
  function bar() {
    root.querySelectorAll('[data-mode]').forEach((b) => b.classList.toggle('on', b.dataset.mode === mode));
    root.querySelector('[data-act="snap"]').classList.toggle('on', snap);
    root.querySelector('[data-act="undo"]').disabled = !undo.length;
    root.querySelector('[data-act="redo"]').disabled = !redo.length;
    root.querySelector('[data-act="del"]').disabled = !sel;
    svg.classList.toggle('connect', mode === 'connect');
  }
  function fit() {
    const r = stage.getBoundingClientRect(), b = bounds(doc);
    // màn hẹp: không thu nhỏ quá 0,5 để còn đọc được nhãn – phần thừa kéo nền để xem
    const k = clamp(Math.min(r.width / b.w, r.height / b.h), r.width < 600 ? 0.5 : 0.15, 1.4);
    view = { k, tx: (r.width - b.w * k) / 2 - b.x * k, ty: b.h * k > r.height ? 10 - b.y * k : (r.height - b.h * k) / 2 - b.y * k };
    draw();
  }
  function zoomAt(f, sx, sy) {
    const k = clamp(view.k * f, 0.15, 4);
    view.tx = sx - ((sx - view.tx) * k) / view.k; view.ty = sy - ((sy - view.ty) * k) / view.k; view.k = k;
    drawSoon();
  }

  // ── bảng thuộc tính ──
  const field = (f, label, v, attrs = '') => `<label><span>${h(label)}</span><input data-f="${f}" value="${h(v)}" ${attrs}></label>`;
  function renderSide() {
    const n = sel && sel.n ? doc.nodes.find((x) => x.id === sel.n) : null, l = sel && sel.l != null ? doc.links[sel.l] : null;
    if (n) {
      side.innerHTML = `<h3><span style="color:${TYPES[n.type].color}">${ic(TYPES[n.type].icon)}</span>${h(n.label || C.nTypes[n.type])}</h3>
        <label><span>${h(C.nType)}</span><select data-f="type">${Object.keys(TYPES).map((t) => `<option value="${t}"${t === n.type ? ' selected' : ''}>${h(C.nTypes[t])}</option>`).join('')}</select></label>
        ${field('label', C.nLabel, n.label, 'maxlength="200"')}${field('ip', C.nIp, n.ip, 'maxlength="200" inputmode="decimal" spellcheck="false"')}
        ${field('mac', C.nMac, n.mac, 'maxlength="40" spellcheck="false"')}
        <label><span>${h(C.nVendor)}</span><span class="row nw"><input data-f="vendor" value="${h(n.vendor)}" maxlength="200"><button type="button" class="ib" data-act="vendor" title="${h(C.nVendorLookup)}" aria-label="${h(C.nVendorLookup)}">${ic('fingerprint')}</button></span></label>
        <label><span>${h(C.nNote)}</span><textarea data-f="note" rows="3" maxlength="2000">${h(n.note)}</textarea></label>
        <button type="button" class="btn sm" data-act="del">${ic('trash-2')}<span>${h(C.nDel)}</span></button>`;
    } else if (l) {
      const a = doc.nodes.find((x) => x.id === l.a), b = doc.nodes.find((x) => x.id === l.b);
      side.innerHTML = `<h3>${ic('cable')}${h(C.nLinks[l.kind])}</h3><p class="small muted">${h(C.nFrom)}: <b>${h(a.label || C.nTypes[a.type])}</b> · ${h(C.nTo)}: <b>${h(b.label || C.nTypes[b.type])}</b></p>
        <label><span>${h(C.nKind)}</span><select data-f="kind">${LINK_KINDS.map((k) => `<option value="${k}"${k === l.kind ? ' selected' : ''}>${h(C.nLinks[k])}</option>`).join('')}</select></label>
        ${field('label', C.nLinkLabel, l.label, 'maxlength="200"')}
        <button type="button" class="btn sm" data-act="del">${ic('trash-2')}<span>${h(C.nDel)}</span></button>`;
    } else {
      side.innerHTML = `${field('title', C.nTitle, doc.title, 'maxlength="200"')}
        <p class="small"><b>${h(C.nStats.replace('{n}', doc.nodes.length).replace('{l}', doc.links.length))}</b><br><span class="muted">${ic('shield-check')} ${h(C.nSaved)}</span></p>
        <p class="small muted">${h(mode === 'connect' ? C.nHintConnect : C.nHint)} ${h(C.nHintAuto)}</p>
        <div class="nm-legend">${LINK_KINDS.map((k) => `<span><svg width="30" height="10"><line x1="1" y1="5" x2="29" y2="5" stroke="${LINK_STYLE[k].color}" stroke-width="${LINK_STYLE[k].width}"${LINK_STYLE[k].dash ? ` stroke-dasharray="${LINK_STYLE[k].dash}"` : ''}/></svg>${h(C.nLinks[k])}</span>`).join('')}</div>`;
    }
  }
  side.addEventListener('focusin', (e) => { if (e.target.dataset.f) editSnap = snapOf(); });
  side.addEventListener('input', (e) => {
    const f = e.target.dataset.f;
    if (!f) return;
    if (editSnap) { push(editSnap); editSnap = null; }
    const v = e.target.value;
    if (f === 'title') doc.title = v.slice(0, 200);
    else if (sel && sel.n) { const n = doc.nodes.find((x) => x.id === sel.n); if (n) n[f] = f === 'type' ? (TYPES[v] ? v : 'unknown') : v; if (f === 'type') renderSide(); }
    else if (sel && sel.l != null) { const l = doc.links[sel.l]; if (l) l[f] = f === 'kind' ? (LINK_KINDS.includes(v) ? v : 'lan') : v; if (f === 'kind') renderSide(); }
    changed();
  });
  side.addEventListener('focusout', () => { editSnap = null; });

  // ── thao tác ──
  function addNode(type) {
    push();
    const r = stage.getBoundingClientRect(), id = newId(doc);
    const parent = sel && sel.n ? doc.nodes.find((x) => x.id === sel.n) : null;
    let x, y;
    if (parent) {
      const kids = doc.links.filter((l) => l.a === parent.id || l.b === parent.id).length;
      x = parent.x + ((kids % 5) - 2) * 110; y = parent.y + 140 + Math.floor(kids / 5) * 120;
    } else {
      const j = doc.nodes.length % 6;
      x = (r.width / 2 - view.tx) / view.k + (j - 2.5) * 30; y = (r.height / 2 - view.ty) / view.k + (j % 3) * 20;
    }
    if (snap) { x = Math.round(x / GRID) * GRID; y = Math.round(y / GRID) * GRID; }
    doc.nodes.push({ id, type, label: C.nTypes[type], ip: '', mac: '', vendor: '', note: '', x, y });
    if (parent) doc.links.push({ a: parent.id, b: id, kind: type === 'internet' || type === 'cloud' ? 'wan' : parent.type === 'ap' ? 'wifi' : linkKind, label: '' });
    sel = { n: id };
    changed(true);
  }
  function del() {
    if (!sel) return;
    push();
    if (sel.n) { doc.nodes = doc.nodes.filter((n) => n.id !== sel.n); doc.links = doc.links.filter((l) => l.a !== sel.n && l.b !== sel.n); }
    else doc.links.splice(sel.l, 1);
    sel = null; changed(true);
  }
  function connect(a, b) {
    if (doc.links.some((l) => (l.a === a && l.b === b) || (l.a === b && l.b === a))) { msg(C.nDup); return; }
    push();
    doc.links.push({ a, b, kind: linkKind, label: '' });
    sel = { l: doc.links.length - 1 };
    changed(true);
  }
  const fname = (ext) => 'tnetkit-' + (String(doc.title || 'netmap').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/gi, 'd').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') || 'netmap') + '.' + ext;
  const svgText = () => exportSvg(doc, { theme: 'light', legend: C.nLinks, foot: C.nFoot });
  function exportPng() {
    const s = svgText(), w = +/width="(\d+)"/.exec(s)[1], hh = +/height="(\d+)"/.exec(s)[1];
    const img = new Image(), url = URL.createObjectURL(new Blob([s], { type: 'image/svg+xml' }));
    img.onload = () => {
      const sc = Math.min(2, 8000 / Math.max(w, hh)), cv = document.createElement('canvas');
      cv.width = Math.round(w * sc); cv.height = Math.round(hh * sc);
      const g = cv.getContext('2d'); g.scale(sc, sc); g.drawImage(img, 0, 0, w, hh);
      URL.revokeObjectURL(url);
      cv.toBlob((b) => b && dl(fname('png'), b), 'image/png');
    };
    img.src = url;
  }
  function printMap() {
    const box = document.createElement('div');
    box.className = 'print-map';
    box.innerHTML = svgText().replace(/^<\?xml[^>]*>\s*/, '');
    document.body.appendChild(box);
    document.documentElement.classList.add('printing');
    const done = () => { document.documentElement.classList.remove('printing'); box.remove(); window.removeEventListener('afterprint', done); };
    window.addEventListener('afterprint', done);
    window.print();
    setTimeout(done, 1000);
  }
  function importText(text) {
    try { const d = normalize(JSON.parse(text)); addMap(d, C.nImported.replace('{n}', d.nodes.length)); } catch { msg(C.nImportErr); }
  }
  async function lookupVendor() {
    const n = sel && sel.n && doc.nodes.find((x) => x.id === sel.n), hex = n && parseMac(n.mac);
    if (!hex) { msg(C.mBad); return; }
    try { const db = await getOui(); const v = vendorOf(db, hex); push(); n.vendor = v || (parseInt(hex.slice(0, 2), 16) & 2 ? C.mRandom.split(' – ')[0] : C.mUnknown); changed(true); } catch { msg(C.mLoadErr); }
  }
  const ACT = {
    undo: doUndo, redo: doRedo, del, fit,
    zin: () => { const r = stage.getBoundingClientRect(); zoomAt(1.25, r.width / 2, r.height / 2); },
    zout: () => { const r = stage.getBoundingClientRect(); zoomAt(0.8, r.width / 2, r.height / 2); },
    snap: () => { snap = !snap; draw(); bar(); },
    layout: () => { if (!doc.nodes.length) return; push(); autoLayout(doc); changed(); fit(); },
    png: exportPng, svg: () => dl(fname('svg'), svgText(), 'image/svg+xml'),
    json: () => dl(fname('json'), JSON.stringify(doc, null, 2), 'application/json'),
    import: () => fileIn.click(), print: printMap, vendor: lookupVendor,
    newmap: openNew, dlgx: closeDlg, dlgok: createFromDlg,
    rename: () => { const t = prompt(C.nRename, doc.title || C.nTitleDef); if (t && t.trim()) { push(); doc.title = t.trim().slice(0, 120); changed(true); saveNow(); } },
    dupmap: () => { const d = JSON.parse(JSON.stringify(doc)); d.title = `${doc.title || C.nTitleDef} – ${C.nCopy}`; addMap(d, ''); },
    delmap: () => {
      if (!confirm(C.nMapDelQ.replace('{t}', doc.title || C.nTitleDef))) return;
      clearTimeout(saveT); ls.del(MKEY(cur)); maps = maps.filter((m) => m.id !== cur);
      const nx = [...maps].sort((a, b) => b.t - a.t)[0];
      if (nx) { cur = nx.id; doc = load(cur) || emptyDoc(C.nTitleDef); } else { cur = newMapId(); doc = emptyDoc(C.nTitleDef); maps.push({ id: cur, title: doc.title, n: 0, t: Date.now() }); }
      undo.length = 0; redo.length = 0; sel = null; src = null; saveNow(); changed(true); fit();
    },
  };
  root.addEventListener('click', (e) => {
    const b = e.target.closest('button');
    if (!b || !root.contains(b)) return;
    if (b.dataset.add) addNode(b.dataset.add);
    else if (b.dataset.mode) { mode = b.dataset.mode; src = null; bar(); draw(); if (!sel) renderSide(); msg(mode === 'connect' ? C.nHintConnect : ''); }
    else if (b.dataset.act && ACT[b.dataset.act]) ACT[b.dataset.act]();
  });
  root.querySelector('#nm-kind').addEventListener('change', (e) => { linkKind = e.target.value; });
  fileIn.addEventListener('change', () => { const f = fileIn.files[0]; if (f) f.text().then(importText); fileIn.value = ''; });
  stage.addEventListener('dragover', (e) => { e.preventDefault(); });
  stage.addEventListener('drop', (e) => { e.preventDefault(); const f = e.dataTransfer.files[0]; if (f) f.text().then(importText); });

  // ── chuột / cảm ứng ──
  const pts = new Map();
  let g = null; // cử chỉ đang làm: { kind: 'node'|'pan'|'link'|'bg', id, sx, sy, ox, oy, moved, pushed } | { kind: 'pinch', d, k, mx, my }
  const local = (e) => { const r = svg.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  svg.addEventListener('pointerdown', (e) => {
    if (e.button > 0) return;
    svg.setPointerCapture(e.pointerId);
    pts.set(e.pointerId, local(e));
    if (pts.size === 2) {
      const [a, b] = [...pts.values()];
      g = { kind: 'pinch', d: Math.hypot(a[0] - b[0], a[1] - b[1]) || 1, k: view.k, mx: (a[0] + b[0]) / 2, my: (a[1] + b[1]) / 2, tx: view.tx, ty: view.ty };
      return;
    }
    const [sx, sy] = local(e), nEl = e.target.closest('[data-n]'), lEl = e.target.closest('[data-l]');
    if (nEl) { const n = doc.nodes.find((x) => x.id === nEl.dataset.n); g = { kind: 'node', id: n.id, sx, sy, ox: n.x, oy: n.y, moved: false }; }
    else if (lEl) g = { kind: 'link', idx: +lEl.dataset.l, sx, sy, moved: false };
    else g = { kind: 'pan', sx, sy, ox: view.tx, oy: view.ty, moved: false };
  });
  svg.addEventListener('pointermove', (e) => {
    if (!pts.has(e.pointerId) || !g) return;
    pts.set(e.pointerId, local(e));
    if (g.kind === 'pinch') {
      if (pts.size < 2) return;
      const [a, b] = [...pts.values()], d = Math.hypot(a[0] - b[0], a[1] - b[1]) || 1;
      const k = clamp(g.k * (d / g.d), 0.15, 4), mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
      view.k = k; view.tx = mx - ((g.mx - g.tx) * k) / g.k; view.ty = my - ((g.my - g.ty) * k) / g.k;
      drawSoon(); return;
    }
    const [x, y] = local(e), dx = x - g.sx, dy = y - g.sy;
    if (!g.moved && Math.hypot(dx, dy) < 4) return;
    g.moved = true;
    if (g.kind === 'node') {
      const n = doc.nodes.find((q) => q.id === g.id);
      if (!n) return;
      if (!g.pushed) { push(); g.pushed = true; }
      let nx = g.ox + dx / view.k, ny = g.oy + dy / view.k;
      if (snap) { nx = Math.round(nx / GRID) * GRID; ny = Math.round(ny / GRID) * GRID; }
      n.x = nx; n.y = ny; drawSoon();
    } else if (g.kind === 'pan') { view.tx = g.ox + dx; view.ty = g.oy + dy; drawSoon(); }
  });
  const end = (e) => {
    if (!pts.has(e.pointerId)) return;
    pts.delete(e.pointerId);
    if (!g) return;
    if (g.kind === 'pinch') { if (!pts.size) g = null; return; }
    const was = g; g = null;
    if (was.moved) { if (was.kind === 'node') { save(); bar(); } return; }
    if (was.kind === 'node') {
      if (mode === 'connect') {
        if (!src) { src = was.id; draw(); msg(C.nPickSecond); }
        else if (src !== was.id) { const a = src; src = null; connect(a, was.id); }
        else { src = null; draw(); }
      } else { sel = { n: was.id }; draw(); renderSide(); bar(); }
    } else if (was.kind === 'link') { sel = { l: was.idx }; src = null; draw(); renderSide(); bar(); }
    else { sel = null; src = null; draw(); renderSide(); bar(); }
  };
  svg.addEventListener('pointerup', end);
  svg.addEventListener('pointercancel', end);
  svg.addEventListener('wheel', (e) => { e.preventDefault(); const [x, y] = local(e); zoomAt(e.deltaY < 0 ? 1.12 : 1 / 1.12, x, y); }, { passive: false });
  svg.addEventListener('dblclick', (e) => { if (e.target.closest('[data-n]')) { const i = side.querySelector('[data-f="label"]'); if (i) { i.focus(); i.select(); } } });

  const onKey = (e) => {
    if (!root.isConnected) return;
    const tag = (e.target.tagName || '').toLowerCase();
    if (tag === 'input' || tag === 'textarea' || tag === 'select') return;
    const mod = e.ctrlKey || e.metaKey;
    if (mod && e.key.toLowerCase() === 'z' && !e.shiftKey) { e.preventDefault(); doUndo(); }
    else if (mod && (e.key.toLowerCase() === 'y' || (e.key.toLowerCase() === 'z' && e.shiftKey))) { e.preventDefault(); doRedo(); }
    else if ((e.key === 'Delete' || e.key === 'Backspace') && sel) { e.preventDefault(); del(); }
    else if (e.key === 'Escape') { sel = null; src = null; draw(); renderSide(); bar(); }
  };
  document.addEventListener('keydown', onKey);
  const mo = new MutationObserver(draw);
  mo.observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
  const ro = new ResizeObserver(() => drawSoon());
  ro.observe(stage);

  renderMaps(); renderSide(); bar();
  if (doc.nodes.length) fit(); else { const r = stage.getBoundingClientRect(); view = { k: 1, tx: r.width / 2 - 400, ty: 40 }; draw(); }
  return () => { document.removeEventListener('keydown', onKey); mo.disconnect(); ro.disconnect(); saveNow(); };
}
