// tNetKit web – lõi sơ đồ mạng (không DOM): chuẩn hoá JSON chung với bản máy tính, tự sắp xếp dạng cây, dựng SVG (vẽ trên trang & xuất file).
// Định dạng chung (bản máy tính dùng y hệt – giữ đúng tên trường):
//   {"app":"tNetKit","kind":"netmap","v":1,"title":"…","nodes":[{"id","type","label","ip","mac","vendor","note","x","y"}],
//    "links":[{"a","b","kind","label"}]}   – x, y là TÂM nút (px logic); type lạ → unknown; kind dây: lan | wifi | wan | vpn.
import { ICONS } from './icons.js';

// loại nút → biểu tượng Lucide + màu + bậc (dùng khi tự sắp xếp: internet trên cùng, thiết bị cuối ở dưới)
export const TYPES = {
  internet: { icon: 'globe', color: '#0ea5e9', rank: 0 },
  cloud: { icon: 'cloud', color: '#38bdf8', rank: 0 },
  firewall: { icon: 'brick-wall', color: '#ef4444', rank: 1 },
  router: { icon: 'router', color: '#f59e0b', rank: 2 },
  switch: { icon: 'ethernet-port', color: '#3b82f6', rank: 3 },
  network: { icon: 'network', color: '#6366f1', rank: 3 },
  subnet: { icon: 'waypoints', color: '#475569', rank: 3 },
  ap: { icon: 'wifi', color: '#8b5cf6', rank: 4 },
  server: { icon: 'server', color: '#10b981', rank: 5 },
  vm: { icon: 'box', color: '#14b8a6', rank: 5 },
  nas: { icon: 'hard-drive', color: '#0d9488', rank: 5 },
  pc: { icon: 'monitor', color: '#2563eb', rank: 6 },
  printer: { icon: 'printer', color: '#64748b', rank: 6 },
  camera: { icon: 'cctv', color: '#dc2626', rank: 6 },
  phone: { icon: 'smartphone', color: '#db2777', rank: 6 },
  iot: { icon: 'cpu', color: '#ca8a04', rank: 6 },
  unknown: { icon: 'circle-question-mark', color: '#94a3b8', rank: 7 },
};
export const LINK_KINDS = ['lan', 'wifi', 'wan', 'vpn'];
export const LINK_STYLE = {
  lan: { color: '#64748b', dash: '', width: 2.5 },
  wifi: { color: '#8b5cf6', dash: '6 5', width: 2.5 },
  wan: { color: '#f59e0b', dash: '', width: 4 },
  vpn: { color: '#10b981', dash: '2 5', width: 3 },
};
export const NODE_R = 28; // bán kính ô biểu tượng
export const MAX_NODES = 2000, MAX_LINKS = 5000;
const LIM = { title: 200, label: 200, ip: 100, mac: 40, vendor: 200, note: 2000, id: 40 }; // cùng giới hạn với tnk_netmap.pas
const str = (v, n) => String(v == null ? '' : v).replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, n);
const num = (v) => (typeof v === 'number' && Number.isFinite(v) ? Math.round(v * 10) / 10 : typeof v === 'string' && v.trim() !== '' && Number.isFinite(+v) ? Math.round(+v * 10) / 10 : null);

export const emptyDoc = (title = '') => ({ app: 'tNetKit', kind: 'netmap', v: 1, title, nodes: [], links: [] });

/**
 * Chuẩn hoá dữ liệu nhập (JSON từ trang này hoặc từ bản máy tính). Lỗi cấu trúc → ném Error('format').
 * Nút thiếu toạ độ → tự sắp xếp cả sơ đồ. Trả về tài liệu sạch đúng định dạng chung.
 */
export function normalize(obj) {
  if (!obj || typeof obj !== 'object' || !Array.isArray(obj.nodes)) throw new Error('format');
  if (obj.kind != null && obj.kind !== 'netmap') throw new Error('format');
  const doc = emptyDoc(str(obj.title, LIM.title));
  const ids = new Set();
  let needLayout = false, seq = 1;
  for (const n of obj.nodes.slice(0, MAX_NODES)) {
    if (!n || typeof n !== 'object') continue;
    let id = str(n.id, LIM.id);
    if (!id || ids.has(id)) { do id = 'n' + seq++; while (ids.has(id)); }
    ids.add(id);
    const x = num(n.x), y = num(n.y);
    if (x == null || y == null) needLayout = true;
    const type = Object.hasOwn(TYPES, n.type) ? n.type : 'unknown';
    doc.nodes.push({ id, type, label: str(n.label, LIM.label), ip: str(n.ip, LIM.ip), mac: str(n.mac, LIM.mac), vendor: str(n.vendor, LIM.vendor), note: str(n.note, LIM.note), x: x ?? 0, y: y ?? 0 });
  }
  const seen = new Set();
  for (const l of Array.isArray(obj.links) ? obj.links : []) {
    if (doc.links.length >= MAX_LINKS) break;
    if (!l || typeof l !== 'object') continue;
    const a = str(l.a, LIM.id), b = str(l.b, LIM.id);
    if (!ids.has(a) || !ids.has(b) || a === b) continue;
    const k = a < b ? a + '|' + b : b + '|' + a;
    if (seen.has(k)) continue;
    seen.add(k);
    doc.links.push({ a, b, kind: LINK_KINDS.includes(l.kind) ? l.kind : 'lan', label: str(l.label, LIM.label) });
  }
  if (needLayout) autoLayout(doc);
  return doc;
}

/** id mới chưa dùng */
export function newId(doc) {
  const ids = new Set(doc.nodes.map((n) => n.id));
  let i = doc.nodes.length + 1;
  while (ids.has('n' + i)) i++;
  return 'n' + i;
}

/**
 * Tự sắp xếp dạng cây: gốc = internet / cloud (không có thì firewall → router → nút nhiều dây nhất), duyệt theo dây (BFS).
 * Thiết bị cuối dưới một nút được xếp lưới tối đa 6 cột để sơ đồ không quá rộng. Nút lẻ (không dây) xếp hàng cuối.
 */
export function autoLayout(doc, { dx = 130, dy = 140, x0 = 100, y0 = 90 } = {}) {
  const byId = new Map(doc.nodes.map((n) => [n.id, n]));
  const adj = new Map(doc.nodes.map((n) => [n.id, []]));
  for (const l of doc.links) { adj.get(l.a)?.push(l.b); adj.get(l.b)?.push(l.a); }
  const rank = (id) => (TYPES[byId.get(id).type] || TYPES.unknown).rank;
  const ord = (a, b) => rank(a) - rank(b) || adj.get(b).length - adj.get(a).length || String(byId.get(a).label).localeCompare(String(byId.get(b).label), 'vi', { numeric: true }) || (a < b ? -1 : 1);
  const kids = new Map(), seen = new Set(), roots = [];
  const order = doc.nodes.map((n) => n.id).sort(ord);
  for (const r of order) {
    if (seen.has(r) || !adj.get(r).length) continue;
    roots.push(r); seen.add(r);
    const q = [r];
    while (q.length) {
      const id = q.shift(), ch = adj.get(id).filter((x) => !seen.has(x)).sort(ord);
      ch.forEach((x) => seen.add(x));
      kids.set(id, ch);
      q.push(...ch);
    }
  }
  const COLS = 6;
  const split = (id) => { const ch = kids.get(id) || []; return { inner: ch.filter((x) => (kids.get(x) || []).length), leaf: ch.filter((x) => !(kids.get(x) || []).length) }; };
  const wmemo = new Map();
  const width = (id) => {
    if (wmemo.has(id)) return wmemo.get(id);
    const { inner, leaf } = split(id);
    const w = Math.max(1, inner.reduce((s, x) => s + width(x), 0) + Math.min(leaf.length, COLS));
    wmemo.set(id, w);
    return w;
  };
  let maxDepth = 0;
  const place = (id, col, depth) => {
    const n = byId.get(id), w = width(id);
    n.x = x0 + (col + w / 2 - 0.5) * dx; n.y = y0 + depth * dy;
    const { inner, leaf } = split(id);
    let c = col;
    // thiết bị cuối đặt cạnh nhánh trong để nút cha nằm giữa
    const lw = Math.min(leaf.length, COLS);
    const half = Math.floor(inner.length / 2);
    const seq = [...inner.slice(0, half), '#leaf', ...inner.slice(half)];
    for (const x of seq) {
      if (x === '#leaf') {
        leaf.forEach((lid, i) => {
          const m = byId.get(lid), r = Math.floor(i / COLS), cc = i % COLS;
          const inRow = Math.min(COLS, leaf.length - r * COLS);
          m.x = x0 + (c + cc + (lw - inRow) / 2) * dx; m.y = y0 + (depth + 1 + r) * dy;
          maxDepth = Math.max(maxDepth, depth + 1 + r);
        });
        c += lw;
      } else { place(x, c, depth + 1); c += width(x); }
    }
    maxDepth = Math.max(maxDepth, depth);
  };
  let col = 0;
  for (const r of roots) { place(r, col, 0); col += width(r); }
  const lone = doc.nodes.filter((n) => !seen.has(n.id)).sort((a, b) => ord(a.id, b.id));
  const lr = roots.length ? maxDepth + 1.2 : 0;
  const perRow = Math.max(COLS, Math.min(10, col || COLS));
  lone.forEach((n, i) => { n.x = x0 + (i % perRow) * dx; n.y = y0 + (lr + Math.floor(i / perRow)) * dy; });
  return doc;
}

/** Khung bao toàn bộ sơ đồ (gồm nhãn dưới nút) */
export function bounds(doc, pad = 40) {
  if (!doc.nodes.length) return { x: 0, y: 0, w: 800, h: 500 };
  let x1 = Infinity, y1 = Infinity, x2 = -Infinity, y2 = -Infinity;
  for (const n of doc.nodes) { x1 = Math.min(x1, n.x - 60); x2 = Math.max(x2, n.x + 60); y1 = Math.min(y1, n.y - NODE_R); y2 = Math.max(y2, n.y + NODE_R + (n.ip ? 40 : 24)); }
  return { x: x1 - pad, y: y1 - pad, w: x2 - x1 + pad * 2, h: y2 - y1 + pad * 2 };
}

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const cut = (s, n) => (s.length > n ? s.slice(0, n - 1) + '…' : s);

/** SVG một dây (đường thẳng tâm–tâm, nhãn ở giữa) */
export function linkSvg(l, a, b, { sel = false, idx = -1, theme = 'light' } = {}) {
  const st = LINK_STYLE[l.kind] || LINK_STYLE.lan;
  const mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2;
  const bg = theme === 'dark' ? '#121a2b' : '#ffffff', ink = theme === 'dark' ? '#e6ecf5' : '#0f172a';
  return `<g class="lk${sel ? ' sel' : ''}"${idx >= 0 ? ` data-l="${idx}"` : ''}>`
    + (idx >= 0 ? `<line class="hit" x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="transparent" stroke-width="16"/>` : '')
    + (sel ? `<line x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="#3d9bff" stroke-opacity=".35" stroke-width="${st.width + 8}" stroke-linecap="round"/>` : '')
    + `<line x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="${st.color}" stroke-width="${st.width}"${st.dash ? ` stroke-dasharray="${st.dash}"` : ''} stroke-linecap="round"/>`
    + (l.label ? `<text x="${mx}" y="${my + 4}" text-anchor="middle" font-size="12" fill="${ink}" stroke="${bg}" stroke-width="4" paint-order="stroke">${esc(cut(l.label, 24))}</text>` : '')
    + '</g>';
}

/** SVG một nút: ô tròn màu theo loại + biểu tượng Lucide, nhãn & IP bên dưới */
export function nodeSvg(n, { sel = false, src = false, theme = 'light', interactive = false } = {}) {
  const t = TYPES[n.type] || TYPES.unknown, R = NODE_R;
  const ink = theme === 'dark' ? '#e6ecf5' : '#0f172a', mut = theme === 'dark' ? '#9aa6b8' : '#5b6474', bg = theme === 'dark' ? '#121a2b' : '#ffffff';
  const ring = sel ? `<circle r="${R + 6}" fill="none" stroke="#3d9bff" stroke-width="3"/>` : src ? `<circle r="${R + 6}" fill="none" stroke="#3E8C66" stroke-width="3" stroke-dasharray="5 4"/>` : '';
  return `<g class="nd${sel ? ' sel' : ''}" transform="translate(${n.x} ${n.y})"${interactive ? ` data-n="${esc(n.id)}"` : ''}>${ring}`
    + `<circle r="${R}" fill="${bg}" stroke="${t.color}" stroke-width="2.5"/><circle r="${R - 4}" fill="${t.color}" fill-opacity=".14"/>`
    + `<svg x="-15" y="-15" width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="${t.color}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${ICONS[t.icon] || ''}</svg>`
    + `<text y="${R + 17}" text-anchor="middle" font-size="13" font-weight="600" fill="${ink}" stroke="${bg}" stroke-width="4" paint-order="stroke">${esc(cut(n.label || n.type, 22))}</text>`
    + (n.ip ? `<text y="${R + 32}" text-anchor="middle" font-size="11.5" fill="${mut}" stroke="${bg}" stroke-width="4" paint-order="stroke">${esc(cut(n.ip, 28))}</text>` : '')
    + '</g>';
}

/** Phần thân sơ đồ (dây trước, nút sau) */
export function graphSvg(doc, opt = {}) {
  const byId = new Map(doc.nodes.map((n) => [n.id, n]));
  const links = doc.links.map((l, i) => { const a = byId.get(l.a), b = byId.get(l.b); return a && b ? linkSvg(l, a, b, { ...opt, sel: opt.selLink === i, idx: opt.interactive ? i : -1 }) : ''; }).join('');
  const nodes = doc.nodes.map((n) => nodeSvg(n, { ...opt, sel: opt.selNode === n.id, src: opt.srcNode === n.id })).join('');
  return links + nodes;
}

/** File SVG độc lập để xuất (nền trắng/tối, tiêu đề, chú thích loại dây, dòng ghi nguồn) */
export function exportSvg(doc, { theme = 'light', legend = {}, foot = '' } = {}) {
  const b = bounds(doc), head = doc.title ? 44 : 12, footH = 38;
  const W = Math.max(480, Math.ceil(b.w)), H = Math.ceil(b.h + head + footH);
  const ox = b.x - (W - b.w) / 2;
  const bg = theme === 'dark' ? '#0b1220' : '#ffffff', ink = theme === 'dark' ? '#e6ecf5' : '#0f172a', mut = theme === 'dark' ? '#9aa6b8' : '#5b6474';
  const used = LINK_KINDS.filter((k) => doc.links.some((l) => l.kind === k));
  let lx = 16;
  const leg = used.map((k) => {
    const st = LINK_STYLE[k], s = `<line x1="${lx}" y1="${H - 18}" x2="${lx + 26}" y2="${H - 18}" stroke="${st.color}" stroke-width="${st.width}"${st.dash ? ` stroke-dasharray="${st.dash}"` : ''}/><text x="${lx + 32}" y="${H - 14}" font-size="12" fill="${mut}">${esc(legend[k] || k)}</text>`;
    lx += 50 + String(legend[k] || k).length * 7;
    return s;
  }).join('');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" font-family="'Exo 2', 'Segoe UI', Roboto, Arial, sans-serif">`
    + `<rect width="100%" height="100%" fill="${bg}"/>`
    + (doc.title ? `<text x="16" y="30" font-size="20" font-weight="700" fill="${ink}">${esc(doc.title)}</text>` : '')
    + `<g transform="translate(${(-ox).toFixed(1)} ${(head - b.y).toFixed(1)})">${graphSvg(doc, { theme })}</g>`
    + leg + (foot ? `<text x="${W - 12}" y="${H - 14}" font-size="11" text-anchor="end" fill="${mut}">${esc(foot)}</text>` : '')
    + '</svg>';
}

/** Sơ đồ mẫu (dữ liệu tài liệu 192.168.1.x) */
export function sampleDoc(L = 'vi') {
  const vi = L !== 'en';
  const d = {
    app: 'tNetKit', kind: 'netmap', v: 1, title: vi ? 'Sơ đồ mạng văn phòng (mẫu)' : 'Office network (sample)',
    nodes: [
      { id: 'n1', type: 'internet', label: 'Internet' },
      { id: 'n2', type: 'firewall', label: vi ? 'Tường lửa' : 'Firewall', ip: '192.168.1.1' },
      { id: 'n3', type: 'switch', label: 'Core switch', ip: '192.168.1.2' },
      { id: 'n4', type: 'ap', label: vi ? 'Wi-Fi tầng 1' : 'Wi-Fi floor 1', ip: '192.168.1.3' },
      { id: 'n5', type: 'server', label: vi ? 'Máy chủ file' : 'File server', ip: '192.168.1.10' },
      { id: 'n6', type: 'nas', label: 'NAS', ip: '192.168.1.11' },
      { id: 'n7', type: 'pc', label: vi ? 'Kế toán' : 'Accounting', ip: '192.168.1.101' },
      { id: 'n8', type: 'pc', label: vi ? 'Kinh doanh' : 'Sales', ip: '192.168.1.102' },
      { id: 'n9', type: 'printer', label: vi ? 'Máy in' : 'Printer', ip: '192.168.1.50' },
      { id: 'n10', type: 'camera', label: 'Camera', ip: '192.168.1.60' },
      { id: 'n11', type: 'phone', label: vi ? 'Điện thoại' : 'Phone', ip: '192.168.1.120' },
      { id: 'n12', type: 'cloud', label: vi ? 'Chi nhánh' : 'Branch', ip: '10.10.0.0/24' },
    ],
    links: [
      { a: 'n1', b: 'n2', kind: 'wan', label: 'ISP' }, { a: 'n2', b: 'n3', kind: 'lan' }, { a: 'n3', b: 'n4', kind: 'lan' },
      { a: 'n3', b: 'n5', kind: 'lan' }, { a: 'n3', b: 'n6', kind: 'lan' }, { a: 'n3', b: 'n7', kind: 'lan' }, { a: 'n3', b: 'n8', kind: 'lan' },
      { a: 'n3', b: 'n9', kind: 'lan' }, { a: 'n3', b: 'n10', kind: 'lan' }, { a: 'n4', b: 'n11', kind: 'wifi' }, { a: 'n1', b: 'n12', kind: 'vpn', label: 'VPN' },
    ],
  };
  return normalize(d);
}
