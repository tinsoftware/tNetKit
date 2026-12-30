#!/usr/bin/env python3
"""tNetKit – sinh tài nguyên nhúng vào exe (theo khuôn tFolderAudit / tVideoAuto).
- Biểu tượng Lucide (gói npm lucide-static) → PNG nhiều cỡ, nhiều màu.
- Logo tnk-logo.svg → PNG 64/256 và tnk.ico (16…256) cho exe.
- Danh sách tài nguyên cho lazres → assets/tnk_assets.res
Cách chạy: scripts/build-assets.sh (tự tải lucide-static, cần python3 + cairosvg + pillow)."""
import os, re, sys, io
import cairosvg
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ASSETS = os.path.join(ROOT, 'assets')
OUT = os.path.join(ASSETS, 'gen')
LUCIDE = sys.argv[1]  # thư mục icons/ của lucide-static
os.makedirs(OUT, exist_ok=True)

COLORS = {'W': '#FFFFFF', 'D': '#334155', 'G': '#D99A00', 'R': '#DC2626', 'M': '#64748B', 'B': '#2563EB', 'L': '#B4BDC9'}
SIZES = [16, 20, 24, 32, 40]
ICONS = {
    'W': 'folder-input rotate-cw triangle-alert gauge play square download file-down refresh-cw copy external-link check x plus pencil trash-2 save search radar scan-search power terminal monitor globe wrench git-compare shield-check zap book-open settings-2 languages a-large-small cloud-download info folder-open file-text network list lock bell bot map clipboard-copy upload router server printer cctv hard-drive smartphone cpu box circle-help wifi brick-wall cloud laptop stethoscope ethernet-port scroll-text send key shopping-cart waypoints plug tag calculator eye calendar-plus shield-alert bell-plus mail-check clock',
    'D': 'square-terminal folder-input rotate-cw play square download file-down refresh-cw copy external-link check x plus pencil trash-2 save search radar scan-search power terminal monitor globe wrench git-compare shield-check zap book-open settings-2 languages a-large-small cloud-download info folder-open file-text network list eye-off router server printer cctv hard-drive smartphone cpu box circle-help tag activity route calculator sticky-note house lock bell bot map clipboard-copy upload shield-alert triangle-alert globe-lock fingerprint cable layout-grid zoom-in zoom-out maximize wifi brick-wall cloud laptop stethoscope ethernet-port arrow-left-right share-2 bookmark hard-drive-download sliders-horizontal rotate-ccw undo-2 gauge list-checks scroll-text send funnel key shopping-cart clipboard-paste folder-search folder-tree star chevrons-up-down chevrons-down-up panel-right waypoints link plug braces qr-code map-pin folder eye tent file key-round calendar-plus calendar-clock chart-column bell-plus badge-check pause app-window radio-tower shield-x circle-x unlink mail-check clock arrow-down-up bug',
    'M': 'chevron-down chevron-up minus plus radar server wrench history settings router monitor printer cctv hard-drive smartphone cpu network box circle-help search activity shield-check map laptop star',
    'B': 'code-xml check radar server wrench history settings settings-2 book-open terminal router monitor printer cctv hard-drive smartphone cpu network box circle-help activity shield-check route globe lock search scan-search fingerprint map laptop stethoscope ethernet-port arrow-left-right share-2 bookmark hard-drive-download scroll-text star link gauge cable layout-grid wifi tag key-round calendar-clock shield-alert chart-column info badge-check app-window radio-tower power list-checks mail-check clock arrow-down-up bug',
    'L': 'router monitor server printer cctv hard-drive smartphone cpu network box circle-help',  # loại thiết bị – dòng Offline
    'G': 'shield-check',
    'R': 'trash-2 triangle-alert shield-alert heart',
}

entries = []  # (file, resname)

def render_icon(name, ckey, size):
    svg = open(os.path.join(LUCIDE, name + '.svg'), encoding='utf-8').read()
    svg = svg.replace('stroke="currentColor"', 'stroke="%s"' % COLORS[ckey])
    # nét 2px ở cỡ 24 → giữ độ dày trực quan ổn ở 16
    if size <= 16:
        svg = re.sub(r'stroke-width="[\d.]+"', 'stroke-width="2.25"', svg)
    png = cairosvg.svg2png(bytestring=svg.encode(), output_width=size, output_height=size)
    res = 'I_%s_%s_%d' % (name.upper().replace('-', '_'), ckey, size)
    fn = os.path.join(OUT, res.lower() + '.png')
    open(fn, 'wb').write(png)
    entries.append((fn, res))

for ckey, names in ICONS.items():
    for n in names.split():
        for s in SIZES:
            render_icon(n, ckey, s)

logo = os.path.join(ASSETS, 'brand', 'tnk-logo.svg')
for s in (32, 64, 128, 256):
    fn = os.path.join(OUT, 'logo_%d.png' % s)
    cairosvg.svg2png(url=logo, write_to=fn, output_width=s, output_height=s)
    entries.append((fn, 'LOGO_%d' % s))
# logo các app tinsoftware khác (ô giới thiệu ở thanh trạng thái – tnk_promo): assets/brand/apps/<khoá>.svg → APP_<KHOÁ>_<cỡ>
APPS = os.path.join(ASSETS, 'brand', 'apps')
for f in sorted(os.listdir(APPS)):
    if f.endswith('.svg'):
        key = f[:-4].upper()
        for s in (16, 20, 24, 32, 40):
            fn = os.path.join(OUT, 'app_%s_%d.png' % (key.lower(), s))
            cairosvg.svg2png(url=os.path.join(APPS, f), write_to=fn, output_width=s, output_height=s)
            entries.append((fn, 'APP_%s_%d' % (key, s)))
# icon exe: cỡ nhỏ dạng BMP 32-bit (tương thích mọi loader, kể cả LCL), 256 dạng PNG
def write_ico(path, src_svg, sizes):
    import io, struct
    frames = []
    for s in sizes:
        png = cairosvg.svg2png(url=src_svg, output_width=s, output_height=s)
        if s >= 256:
            frames.append((s, png))
            continue
        im = Image.open(io.BytesIO(png)).convert('RGBA')
        px = im.load()
        xor = bytearray()
        for y in range(s - 1, -1, -1):
            for x in range(s):
                r, g, b, a = px[x, y]
                xor += bytes((b, g, r, a))
        row = ((s + 31) // 32) * 4
        andm = bytes(row * s)
        hdr = struct.pack('<IiiHHIIiiII', 40, s, s * 2, 1, 32, 0, len(xor) + len(andm), 0, 0, 0, 0)
        frames.append((s, hdr + bytes(xor) + andm))
    out = struct.pack('<HHH', 0, 1, len(frames))
    off = 6 + 16 * len(frames)
    body = b''
    for s, data in frames:
        out += struct.pack('<BBBBHHII', s % 256, s % 256, 0, 0, 1, 32, len(data), off)
        off += len(data)
        body += data
    open(path, 'wb').write(out + body)

write_ico(os.path.join(ASSETS, 'brand', 'tnk.ico'), logo, [16, 20, 24, 32, 40, 48, 64, 128, 256])
# Lazarus lấy icon exe từ <tên dự án>.ico cạnh tnk.lpi (Icon Value="0") → chép ra gốc repo
import shutil
shutil.copyfile(os.path.join(ASSETS, 'brand', 'tnk.ico'), os.path.join(ASSETS, '..', 'tnk.ico'))
# icon .app macOS
im1024 = Image.open(__import__('io').BytesIO(cairosvg.svg2png(url=logo, output_width=1024, output_height=1024))).convert('RGBA')
im1024.save(os.path.join(ASSETS, 'brand', 'tnk.icns'), sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])

fonts = os.path.join(ASSETS, 'fonts')
for f, r in (('Exo2-Regular.ttf', 'FONT_EXO2_R'), ('Exo2-Bold.ttf', 'FONT_EXO2_B'),
             ('ChakraPetch-SemiBold.ttf', 'FONT_CHAKRA_SB'), ('ChakraPetch-Bold.ttf', 'FONT_CHAKRA_B')):
    entries.append((os.path.join(fonts, f), r))

with open(os.path.join(OUT, 'reslist.txt'), 'w') as fh:
    for fn, res in entries:
        fh.write('%s=%s\n' % (fn, res))
print(len(entries), 'tài nguyên')
