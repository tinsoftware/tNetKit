#!/usr/bin/env python3
"""tNetKit – hình minh hoạ cho Công cụ › Tra cứu (vẽ bằng mã, không dùng ảnh chụp có bản quyền).

  docs/img/<tên>.vi.svg · docs/img/<tên>.en.svg  (dùng trong docs/tra-cuu.md / docs/reference.md: ![chú thích](img/<tên>.svg))

gen_guide.py nhúng SVG vào bản HTML và dựng PNG (assets/guide/img/) cho cửa sổ tự vẽ trong app.
Sửa hình: sửa file này → python3 scripts/gen_figs.py → bash scripts/build-guide.sh → commit docs/img + assets/guide."""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'docs', 'img')

FONT = "font-family:'Exo 2','DejaVu Sans',Arial,sans-serif"
HEAD = "font-family:'Chakra Petch','DejaVu Sans',Arial,sans-serif;font-weight:700"
INK, MUTED, LINE, BLUE = '#0F172A', '#475569', '#94A3B8', '#2563EB'
OK, BAD = '#16A34A', '#DC2626'

# màu vỏ dây theo TIA-568 (cặp 1 xanh dương · 2 cam · 3 xanh lá · 4 nâu); 'w…' = dây trắng sọc màu
COL = {'o': '#EE7A1E', 'g': '#2F9A48', 'b': '#2F62D9', 'n': '#7B4A26'}
WHITE = '#F3F1E8'
T568A = ['wg', 'g', 'wo', 'b', 'wb', 'o', 'wn', 'n']
T568B = ['wo', 'o', 'wg', 'b', 'wb', 'g', 'wn', 'n']

TX = {
    'vi': {
        'view': 'Nhìn mặt có lá đồng, lẫy gài úp xuống, dây cáp hướng về phía mình: chân 1 ở bên trái',
        'A': 'Cặp xanh lá ở chân 1-2', 'B': 'Cặp cam ở chân 1-2',
        'pin1': 'Chân 1', 'contact': 'Lá đồng (tiếp điểm)', 'reach': 'Dây chạm sát đầu, đúng thứ tự',
        'wedge': 'Nêm kẹp ép giữ vỏ cáp', 'jacket': 'Vỏ cáp nằm trong đầu bấm',
        's1': ('Tuốt vỏ ≈ 25 mm', 'không cắt vào lõi dây'), 's2': ('Gỡ xoắn, vuốt thẳng', 'xếp màu theo chuẩn'),
        's3': ('Cắt bằng còn 12–13 mm', 'tính từ mép vỏ cáp'), 's4': ('Luồn sát đầu rồi bấm kìm', 'vỏ cáp qua nêm kẹp'),
        'straight': 'Cáp thẳng', 'cross': 'Cáp chéo', 'end1': 'Đầu 1', 'end2': 'Đầu 2',
        'stnote': 'Hai đầu cùng chuẩn – dùng cho hầu hết trường hợp',
        'crnote': 'Cặp 1-2 và 3-6 đổi chỗ – chỉ cần cho thiết bị cũ không có Auto-MDIX',
        'f_ok': ('Đúng', 'dây sát đầu, vỏ qua nêm'), 'f_short': ('Dây không chạm đầu', 'lá đồng không cắm vào lõi'),
        'f_jacket': ('Vỏ cáp không qua nêm', 'dây dễ tuột, tháo xoắn quá dài'), 'f_order': ('Sai thứ tự / tách cặp', 'đo sơ đồ dây sẽ báo lỗi'),
    },
    'en': {
        'view': 'Contacts facing you, latch facing down, cable towards you: pin 1 on the left',
        'A': 'Green pair on pins 1-2', 'B': 'Orange pair on pins 1-2',
        'pin1': 'Pin 1', 'contact': 'Gold contacts', 'reach': 'Wires reach the front, in order',
        'wedge': 'Wedge clamps the jacket', 'jacket': 'Jacket inside the plug',
        's1': ('Strip ≈ 25 mm of jacket', 'do not nick the conductors'), 's2': ('Untwist and straighten', 'arrange colours per standard'),
        's3': ('Trim flat to 12–13 mm', 'measured from the jacket edge'), 's4': ('Push fully in, then crimp', 'jacket past the wedge'),
        'straight': 'Straight-through', 'cross': 'Crossover', 'end1': 'End 1', 'end2': 'End 2',
        'stnote': 'Same standard on both ends – the usual cable',
        'crnote': 'Pairs 1-2 and 3-6 swapped – only for old gear without Auto-MDIX',
        'f_ok': ('Correct', 'wires at the front, jacket past wedge'), 'f_short': ('Wires too short', 'contacts miss the conductors'),
        'f_jacket': ('Jacket not under wedge', 'pulls out, too much untwist'), 'f_order': ('Wrong order / split pair', 'a wiremap test fails'),
    },
}


def esc(t):
    return t.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


def text(x, y, t, size=13, color=INK, anchor='middle', bold=False, head=False):
    st = (HEAD if head else FONT) + (';font-weight:700' if bold and not head else '')
    return '<text x="%g" y="%g" font-size="%g" fill="%s" text-anchor="%s" style="%s">%s</text>' % (
        x, y, size, color, anchor, st, esc(t))


def defs(p):
    """gradient & hoa văn dùng chung; p = tiền tố id (nhiều hình cùng một trang HTML)"""
    d = ['<defs>',
         # bóng tròn của sợi dây (dọc / ngang)
         '<linearGradient id="%sws" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#000" stop-opacity=".38"/>'
         '<stop offset=".32" stop-color="#fff" stop-opacity=".42"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/>'
         '<stop offset="1" stop-color="#000" stop-opacity=".42"/></linearGradient>' % p,
         '<linearGradient id="%swh" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity=".38"/>'
         '<stop offset=".32" stop-color="#fff" stop-opacity=".42"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/>'
         '<stop offset="1" stop-color="#000" stop-opacity=".42"/></linearGradient>' % p,
         # lá đồng mạ vàng
         '<linearGradient id="%sau" x1="0" x2="1"><stop offset="0" stop-color="#8A6A12"/><stop offset=".45" stop-color="#F6D56B"/>'
         '<stop offset="1" stop-color="#A47E1B"/></linearGradient>' % p,
         # thân đầu bấm nhựa trong
         '<linearGradient id="%sbd" x1="0" x2="1"><stop offset="0" stop-color="#C9D6E3" stop-opacity=".6"/>'
         '<stop offset=".2" stop-color="#F4F8FC" stop-opacity=".16"/><stop offset=".8" stop-color="#EAF1F8" stop-opacity=".14"/>'
         '<stop offset="1" stop-color="#B9C8D8" stop-opacity=".6"/></linearGradient>' % p,
         # vỏ cáp (xanh dương nhạt – màu cáp Cat6 hay gặp)
         '<linearGradient id="%sjk" x1="0" x2="1"><stop offset="0" stop-color="#2D5E93"/><stop offset=".35" stop-color="#6E9FD3"/>'
         '<stop offset=".6" stop-color="#4A7FBA"/><stop offset="1" stop-color="#244C79"/></linearGradient>' % p,
         '<linearGradient id="%sjh" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#2D5E93"/><stop offset=".35" stop-color="#6E9FD3"/>'
         '<stop offset=".6" stop-color="#4A7FBA"/><stop offset="1" stop-color="#244C79"/></linearGradient>' % p,
         '<marker id="%sar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
         '<path d="M0 0L10 5L0 10z" fill="%s"/></marker>' % (p, MUTED)]
    for k, c in COL.items():
        # dây trắng sọc: vạch màu chéo
        d.append('<pattern id="%sst%s" width="9" height="9" patternUnits="userSpaceOnUse" patternTransform="rotate(40)">'
                 '<rect width="9" height="9" fill="%s"/><rect width="9" height="3.6" fill="%s"/></pattern>' % (p, k, WHITE, c))
    d.append('</defs>')
    return ''.join(d)


def wfill(p, w):
    return 'url(#%sst%s)' % (p, w[1]) if w.startswith('w') else COL[w]


def wire_v(p, x, y1, y2, w, width):
    """sợi dây dọc từ y1 tới y2 (đầu tròn)"""
    r = width / 2
    return ('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="%s"/>'
            '<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="url(#%sws)"/>') % (
        x - r, y1, width, y2 - y1, r * .5, wfill(p, w), x - r, y1, width, y2 - y1, r * .5, p)


def wire_h(p, x1, x2, y, w, width):
    r = width / 2
    return ('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="%s"/>'
            '<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="url(#%swh)"/>') % (
        x1, y - r, x2 - x1, width, r * .5, wfill(p, w), x1, y - r, x2 - x1, width, r * .5, p)


def plug(p, cx, top, order, k=1.0, wire_gap=0, jacket_top=None, bottom=None, pins=True):
    """đầu RJ45 nhìn từ trên (mặt có lá đồng), chân 1 bên trái; k = tỉ lệ.
    wire_gap: dây dừng cách mặt trước (px, đã nhân k); jacket_top: mép vỏ cáp (None = qua nêm kẹp, đúng)."""
    W, L = 144 * k, 232 * k           # rộng · dài thân
    pitch, ww = 15 * k, 11 * k
    x0 = cx - W / 2
    xs = [cx - 3.5 * pitch + i * pitch for i in range(8)]
    wedge_y = top + 188 * k
    jt = top + 168 * k if jacket_top is None else jacket_top
    bot = bottom if bottom is not None else top + L + 120 * k
    o = []
    # mặt sau thân (nhựa trong)
    o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="#F7FAFD" stroke="none"/>' % (x0, top, W, L, 7 * k))
    # vỏ cáp (vẽ trước dây, dây ra từ mép vỏ)
    jw = 122 * k
    o.append('<rect x="%g" y="%g" width="%g" height="%g" fill="url(#%sjk)"/>' % (cx - jw / 2, jt, jw, bot - jt, p))
    o.append('<rect x="%g" y="%g" width="%g" height="%g" fill="#1E3A5F" opacity=".55"/>' % (cx - jw / 2, jt, jw, 3 * k))
    # dây
    for i, w in enumerate(order):
        o.append(wire_v(p, xs[i], top + 5 * k + wire_gap, jt + 6 * k, w, ww))
    # thân nhựa trong phủ lên + gân ngăn rãnh phía trước
    o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="url(#%sbd)" stroke="#8FA3B8" stroke-width="%g"/>' % (
        x0, top, W, L, 7 * k, p, 1.6 * k))
    for i in range(9):
        gx = cx - 4 * pitch + i * pitch
        o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#AFC0D1" stroke-width="%g"/>' % (gx, top + 2 * k, gx, top + 62 * k, 1.4 * k))
    # lá đồng
    for x in xs:
        o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="url(#%sau)" stroke="#7A5C10" stroke-width="%g"/>' % (
            x - 4 * k, top + 8 * k, 8 * k, 34 * k, 1.5 * k, p, .6 * k))
        o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#FFF3C4" stroke-width="%g" opacity=".8"/>' % (
            x - 1.2 * k, top + 11 * k, x - 1.2 * k, top + 39 * k, 1.2 * k))
    # nêm kẹp vỏ cáp
    o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="#DCE6F0" fill-opacity=".7" stroke="#8FA3B8" stroke-width="%g"/>' % (
        x0 + 10 * k, wedge_y, W - 20 * k, 22 * k, 3 * k, 1.2 * k))
    o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#FFFFFF" stroke-width="%g" opacity=".8"/>' % (
        x0 + 14 * k, wedge_y + 5 * k, x0 + W - 14 * k, wedge_y + 5 * k, 1.5 * k))
    # gờ hai bên
    for sx in (x0 + 3 * k, x0 + W - 3 * k):
        o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#FFFFFF" stroke-width="%g" opacity=".7"/>' % (
            sx, top + 10 * k, sx, top + L - 10 * k, 1.5 * k))
    if pins:
        for i, x in enumerate(xs):
            o.append(text(x, top - 8 * k, str(i + 1), 12 * k, MUTED, bold=True))
    return ''.join(o), xs, wedge_y


def badge(cx, cy, ok, r=13):
    c = OK if ok else BAD
    if ok:
        mark = '<path d="M%g %gl%g %gl%g %g" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>' % (
            cx - 6, cy, 4.5, 5, 8, -10)
    else:
        mark = '<path d="M%g %gl10 10M%g %gl-10 10" stroke="#fff" stroke-width="3" stroke-linecap="round"/>' % (
            cx - 5, cy - 5, cx + 5, cy - 5)
    return '<circle cx="%g" cy="%g" r="%g" fill="%s"/>%s' % (cx, cy, r, c, mark)


def svg(w, h, body, title):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" role="img" aria-label="%s">'
            '<rect width="%d" height="%d" fill="#fff"/>%s</svg>\n') % (w, h, w, h, esc(title), w, h, body)


def leader(x1, y1, x2, y2, p):
    return '<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="1.2" marker-end="url(#%sar)"/>' % (x1, y1, x2, y2, MUTED, p)


# ---- 1. đầu RJ45 T568A / T568B ----
def fig_t568(lang):
    t, p = TX[lang], 'f1'
    o = [defs(p), text(430, 28, t['view'], 16, MUTED)]
    top = 74
    infos = []
    for cx, name, order, sub in ((215, 'T568A', T568A, t['A']), (645, 'T568B', T568B, t['B'])):
        g, xs, wy = plug(p, cx, top, order, bottom=440)
        o.append(g)
        infos.append((cx, xs, wy))
        o.append('<rect x="%g" y="446" width="150" height="30" rx="6" fill="#0F172A"/>' % (cx - 75))
        o.append(text(cx, 467, name, 17, '#FDE047', head=True))
        o.append(text(cx, 496, sub, 15, MUTED))
    # chú thích ở giữa, dây dẫn sang cả hai đầu
    (ca, xa, wy), (cb, xb, _) = infos
    rows = [(top + 26, t['contact'], top + 26), (top + 112, t['reach'], top + 112),
            (wy + 11, t['wedge'], wy + 11), (top + 222, t['jacket'], top + 222)]
    for ty, lab, py in rows:
        o.append(text(430, ty + 5, lab, 15.5, INK))
        tw = len(lab) * 3.75 + 10
        o.append(leader(430 - tw, py, ca + 76, py, p))
        o.append(leader(430 + tw, py, cb - 76, py, p))
    # chân 1
    o.append(text(xa[0] - 60, top - 4, t['pin1'], 15, BLUE, bold=True))
    o.append('<path d="M%g %g Q%g %g %g %g" fill="none" stroke="%s" stroke-width="1.4" marker-end="url(#%sar)"/>' % (
        xa[0] - 56, top + 2, xa[0] - 40, top + 18, xa[0] - 9, top + 16, BLUE, p))
    return svg(860, 510, ''.join(o), 'T568A / T568B')


# ---- 2. các bước bấm ----
def pair_twisted(p, x, y1, y2, c, amp=5, per=22):
    """một cặp xoắn: dây màu + dây trắng sọc (vạch đứt cùng màu)"""
    import math
    pts1, pts2 = [], []
    n = int((y2 - y1) / 2)
    for i in range(n + 1):
        y = y1 + i * 2
        ph = (y - y1) / per * 2 * math.pi
        pts1.append('%g,%g' % (x + amp * math.sin(ph), y))
        pts2.append('%g,%g' % (x - amp * math.sin(ph), y))
    o = []
    for pts, col, dash in ((pts2, WHITE, True), (pts1, COL[c], False)):
        o.append('<polyline points="%s" fill="none" stroke="#00000055" stroke-width="7.5" stroke-linecap="round"/>' % ' '.join(pts))
        o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="6" stroke-linecap="round"/>' % (' '.join(pts), col))
        if dash:
            o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="6" stroke-dasharray="3 5"/>' % (' '.join(pts), COL[c]))
    return ''.join(o)


def jacket_v(p, cx, top, bot, w=64):
    return ('<rect x="%g" y="%g" width="%g" height="%g" fill="url(#%sjk)"/>'
            '<rect x="%g" y="%g" width="%g" height="3" fill="#1E3A5F" opacity=".55"/>') % (cx - w / 2, top, w, bot - top, p, cx - w / 2, top, w)


def dim(x, y1, y2, lab, side=1):
    """đường kích thước dọc"""
    o = ['<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="1.2"/>' % (x, y1, x, y2, BLUE)]
    for y in (y1, y2):
        o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="1.2"/>' % (x - 5, y, x + 5, y, BLUE))
    o.append('<path d="M%g %gl-4 7h8z M%g %gl-4 -7h8z" fill="%s"/>' % (x, y1, x, y2, BLUE))
    o.append(text(x + side * 8, (y1 + y2) / 2 + 4, lab, 12.5, BLUE, 'start' if side > 0 else 'end', bold=True))
    return ''.join(o)


def fig_steps(lang):
    t, p = TX[lang], 'f2'
    o = [defs(p)]
    pw, base = 215, 228          # bề rộng ô · mép vỏ cáp
    for n in range(4):
        cx = pw * n + pw / 2
        if n:
            o.append('<line x1="%g" y1="20" x2="%g" y2="300" stroke="#E2E8F0"/>' % (pw * n, pw * n))
        if n == 0:
            o.append(jacket_v(p, cx, base, 300))
            for i, c in enumerate(['o', 'g', 'b', 'n']):
                o.append(pair_twisted(p, cx - 21 + i * 14, 112, base + 4, c, amp=4, per=18 + i * 2))
            o.append(dim(cx + 46, 112, base, '25 mm'))
        elif n == 1:
            o.append(jacket_v(p, cx, base, 300))
            for i, w in enumerate(T568B):
                x = cx - 31.5 + i * 9
                o.append(wire_v(p, x, 92, base + 6, w, 7.5))
            o.append(text(cx, 80, 'T568B', 13, INK, head=True))
        elif n == 2:
            cx -= 22
            o.append(jacket_v(p, cx, base, 300))
            for i, w in enumerate(T568B):
                x = cx - 31.5 + i * 9
                o.append('<g opacity=".28">%s</g>' % wire_v(p, x, 92, 172, w, 7.5))
                o.append(wire_v(p, x, 172, base + 6, w, 7.5))
            o.append('<line x1="%g" y1="172" x2="%g" y2="172" stroke="%s" stroke-width="1.6" stroke-dasharray="6 4"/>' % (
                cx - 52, cx + 52, BAD))
            # kéo cắt đơn giản
            o.append('<g transform="translate(%g 172)" stroke="%s" stroke-width="2.2" fill="none" stroke-linecap="round">'
                     '<circle cx="-8" cy="-12" r="6"/><circle cx="-8" cy="12" r="6"/><path d="M-3 -8L16 4M-3 8L16 -4"/></g>' % (cx - 66, BAD))
            o.append(dim(cx + 44, 172, base, '12–13 mm'))
            cx += 22
        else:
            g, xs, wy = plug(p, cx, 40, T568B, k=.62, bottom=300, pins=False)
            o.append(g)
            o.append(badge(cx + 62, 46, True, 11))
        # số bước + chú thích
        o.append('<circle cx="%g" cy="22" r="13" fill="%s"/>' % (cx - 78, BLUE))
        o.append(text(cx - 78, 27, str(n + 1), 14, '#fff', head=True))
        a, b = t['s%d' % (n + 1)]
        o.append('<rect x="%g" y="300" width="%g" height="60" fill="#fff"/>' % (pw * n + 1, pw - 2))
        o.append(text(cx, 322, a, 13.5, INK, bold=True))
        o.append(text(cx, 342, b, 12, MUTED))
    return svg(860, 360, ''.join(o), 'RJ45')


# ---- 3. cáp thẳng / cáp chéo ----
def fig_straight_cross(lang):
    t, p = TX[lang], 'f3'
    o = [defs(p)]
    for col, (title, left, right, note) in enumerate((
            (t['straight'], T568B, T568B, t['stnote']), (t['cross'], T568A, T568B, t['crnote']))):
        ox = col * 430
        o.append(text(ox + 215, 26, title, 16, INK, head=True))
        lx, rx, y0, dy = ox + 78, ox + 352, 70, 24
        o.append(text(lx - 17, 44, '%s · %s' % (t['end1'], 'T568A' if left is T568A else 'T568B'), 12, MUTED, 'middle', True))
        o.append(text(rx + 17, 44, '%s · %s' % (t['end2'], 'T568B'), 12, MUTED, 'middle', True))
        for i, w in enumerate(left):
            j = right.index(w)
            ya, yb = y0 + i * dy, y0 + j * dy
            path = 'M%g %g C%g %g %g %g %g %g' % (lx, ya, lx + 110, ya, rx - 110, yb, rx, yb)
            o.append('<path d="%s" fill="none" stroke="#0000004d" stroke-width="7.5"/>' % path)
            if w.startswith('w'):
                o.append('<path d="%s" fill="none" stroke="%s" stroke-width="6"/>' % (path, WHITE))
                o.append('<path d="%s" fill="none" stroke="%s" stroke-width="6" stroke-dasharray="4 5"/>' % (path, COL[w[1]]))
            else:
                o.append('<path d="%s" fill="none" stroke="%s" stroke-width="6"/>' % (path, COL[w]))
        for side, xx, order in ((-1, lx, left), (1, rx, right)):
            # khối đầu bấm + số chân
            bx = xx - 34 if side < 0 else xx
            o.append('<rect x="%g" y="%g" width="34" height="%g" rx="5" fill="url(#%sbd)" stroke="#8FA3B8" stroke-width="1.4"/>' % (
                bx, y0 - 16, dy * 7 + 32, p))
            for i in range(8):
                y = y0 + i * dy
                o.append('<rect x="%g" y="%g" width="16" height="7" rx="1.5" fill="url(#%sau)"/>' % (bx + 9, y - 3.5, p))
                o.append(text(bx - 12 if side < 0 else bx + 46, y + 4.5, str(i + 1), 12, MUTED, 'middle', True))
        o.append(text(ox + 215, y0 + dy * 7 + 52, note, 12, MUTED))
    o.append('<line x1="430" y1="12" x2="430" y2="300" stroke="#E2E8F0"/>')
    return svg(860, 300, ''.join(o), 'straight / crossover')


# ---- 4. lỗi bấm thường gặp ----
def fig_faults(lang):
    t, p = TX[lang], 'f4'
    o = [defs(p)]
    pw = 215
    bad_order = ['wo', 'o', 'wg', 'g', 'wb', 'b', 'wn', 'n']   # xếp theo cặp liền nhau → tách cặp 3-6
    cases = [('f_ok', {}, True), ('f_short', {'wire_gap': 30}, False),
             ('f_jacket', {'jacket_top': 40 + 232 * .62 + 22}, False), ('f_order', {'order': bad_order}, False)]
    for n, (key, kw, ok) in enumerate(cases):
        cx = pw * n + pw / 2
        if n:
            o.append('<line x1="%g" y1="14" x2="%g" y2="300" stroke="#E2E8F0"/>' % (pw * n, pw * n))
        order = kw.pop('order', T568B)
        g, xs, wy = plug(p, cx, 40, order, k=.62, bottom=262, pins=False, **kw)
        o.append(g)
        if key == 'f_order':
            for i in (3, 5):   # chân 4 & 6 sai
                o.append('<rect x="%g" y="44" width="11" height="104" rx="3" fill="none" stroke="%s" stroke-width="2"/>' % (xs[i] - 5.5, BAD))
        if key == 'f_short':
            o.append('<rect x="%g" y="42" width="%g" height="32" rx="3" fill="none" stroke="%s" stroke-width="2" stroke-dasharray="4 3"/>' % (
                cx - 50, 100, BAD))
        if key == 'f_jacket':
            o.append('<rect x="%g" y="%g" width="%g" height="22" rx="3" fill="none" stroke="%s" stroke-width="2" stroke-dasharray="4 3"/>' % (
                cx - 42, wy - 4, 84, BAD))
        o.append(badge(cx + 62, 46, ok, 12))
        a, b = t[key]
        o.append(text(cx, 284, a, 13.5, OK if ok else BAD, bold=True))
        o.append(text(cx, 303, b, 12, MUTED))
    return svg(860, 316, ''.join(o), 'RJ45')


FIGS = {'rj45-t568': fig_t568, 'rj45-steps': fig_steps, 'rj45-straight-cross': fig_straight_cross, 'rj45-faults': fig_faults}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in FIGS.items():
        for lang in ('vi', 'en'):
            path = os.path.join(OUT, '%s.%s.svg' % (name, lang))
            open(path, 'w', encoding='utf-8', newline='\n').write(fn(lang))
            print(path)


if __name__ == '__main__':
    main()
