#!/usr/bin/env python3
"""tNetKit – dựng trang Hướng dẫn sử dụng (HTML một file) từ docs/*.md để nhúng vào app.

  docs/huong-dan-su-dung.md → assets/guide/huong-dan-su-dung.html   (GUIDE_VI)
  docs/user-guide.md        → assets/guide/user-guide.html          (GUIDE_EN)
  docs/huong-dan-dong-lenh.md → assets/guide/huong-dan-dong-lenh.html   (GUIDE_CLI)

Chuyển Markdown bằng bộ đọc riêng (chỉ phần cú pháp các file trên dùng – không cần thư viện ngoài):
tiêu đề, đoạn, danh sách (lồng nhau, dòng nối tiếp), bảng, khối mã, trích dẫn, đường kẻ, **đậm**, *nghiêng*, `mã`, [link](url).
Id tiêu đề theo kiểu GitHub để link mục lục (#…) trong file .md dùng được nguyên.
Phông (Chakra Petch, Exo 2) không nhúng vào HTML: app giải nén phông cạnh file HTML (tnk_guide.pas).

Thêm bản "khối" (assets/guide/*.txt – GDOC_VI / GDOC_EN / GDOC_CLI) cho cửa sổ Hướng dẫn tự vẽ trong app (tnk_guideform, kiểu
tFolderAudit): mỗi dòng một khối, các trường cách nhau bằng TAB –
  H1 chữ · H2 neo chữ · H3 neo chữ · P chữ · LI chữ · LI2 chữ (mục con) · OL số chữ · Q w|i chữ (khung ghi chú, w = cảnh báo)
  C dòng-mã … /C · TR ô ô … /T (dòng TR đầu = tiêu đề bảng) · IMG tài-nguyên rộng cao chú-thích (hình).  Chữ giữ **đậm**, *nghiêng*, `mã`, [nhãn](đích).
Bản HTML vẫn dùng cho nút "Mở trong trình duyệt (in)".

Cách chạy: scripts/build-guide.sh (sinh HTML + khối + assets/tnk_guide.res).  --check: chỉ so HTML đã commit (CI)."""
import html, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'guide')
PAGES = [  # (md, html, lang, tên tài nguyên) – bản khối: .txt cùng tên, tài nguyên GDOC_…
    ('huong-dan-su-dung.md', 'huong-dan-su-dung.html', 'vi', 'GUIDE_VI'),
    ('user-guide.md', 'user-guide.html', 'en', 'GUIDE_EN'),
    ('huong-dan-dong-lenh.md', 'huong-dan-dong-lenh.html', 'vi', 'GUIDE_CLI'),
    ('tra-cuu.md', 'tra-cuu.html', 'vi', 'GUIDE_REFVI'),      # Công cụ › Tra cứu (sổ tay hiện trường)
    ('reference.md', 'reference.html', 'en', 'GUIDE_REFEN'),
]
MD2HTML = {p[0]: p[1] for p in PAGES}
IMG_RE = re.compile(r'^!\[([^\]]*)\]\(img/([\w-]+)\.svg\)$')   # ![chú thích](img/<tên>.svg) – một mình một dòng
IMG_W = 1720   # PNG cho cửa sổ tự vẽ: gấp đôi bề rộng thiết kế (860) – app thu nhỏ cho vừa


def img_svg(name, lang):
    """docs/img/<tên>.<lang>.svg (bản theo ngôn ngữ – scripts/gen_figs.py) hoặc docs/img/<tên>.svg"""
    for fn in ('%s.%s.svg' % (name, lang), '%s.svg' % name):
        path = os.path.join(ROOT, 'docs', 'img', fn)
        if os.path.exists(path):
            return path
    sys.exit('Thiếu hình docs/img/%s.svg' % name)


def img_res(name, lang):
    return 'GIMG_%s_%s' % (name.upper().replace('-', '_'), lang.upper())


def svg_size(path):
    m = re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', open(path, encoding='utf-8').read())
    return int(float(m.group(1))), int(float(m.group(2)))


def slug(text):
    """id tiêu đề kiểu GitHub: chữ thường, bỏ dấu câu (giữ chữ có dấu, số, -, _), khoảng trắng → -"""
    t = re.sub(r'<[^>]+>', '', text).lower()
    t = re.sub(r'[^\w\- ]', '', t)
    return t.replace(' ', '-')


def strip_md(t):
    t = re.sub(r'`([^`]*)`', r'\1', t)
    t = re.sub(r'\*\*(.+?)\*\*', r'\1', t)
    t = re.sub(r'\*(.+?)\*', r'\1', t)
    return re.sub(r'\[([^\]]+)\]\([^)]+\)', r'\1', t)


def inline(t):
    codes = []

    def keep(m):
        codes.append('<code>' + html.escape(m.group(1)) + '</code>')
        return '\x00%d\x00' % (len(codes) - 1)

    t = re.sub(r'`([^`]+)`', keep, t)
    t = html.escape(t, quote=False)

    def link(m):
        label, url = m.group(1), m.group(2)
        base, _, frag = url.partition('#')
        if base in MD2HTML:
            url = MD2HTML[base] + ('#' + frag if frag else '')
        if url.startswith('tool:') or url.startswith('page:'):
            # link mở công cụ / thẻ trong app (Công cụ › Tra cứu) – bản HTML chỉ giữ chữ đậm
            return '<strong>%s</strong>' % label
        ext = url.startswith('http://') or url.startswith('https://')
        return '<a href="%s"%s>%s</a>' % (html.escape(url), ' class="ext" target="_blank"' if ext else '', label)

    t = re.sub(r'\[([^\]]+)\]\(([^)\s]+)\)', link, t)
    t = re.sub(r'(?<!["=])\b(https?://[^\s<|)]+[^\s<|).,;])', r'<a href="\1" class="ext" target="_blank">\1</a>', t)
    t = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', t)
    t = re.sub(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])', r'<em>\1</em>', t)
    return re.sub('\x00(\\d+)\x00', lambda m: codes[int(m.group(1))], t)


def indent_of(line):
    return len(line) - len(line.lstrip(' '))


LIST_RE = re.compile(r'^( *)([-*]|\d+\.) +(.*)$')


def parse_list(lines, i, base):
    """danh sách bắt đầu ở dòng i (thụt base) → (html, dòng kế tiếp)"""
    m = LIST_RE.match(lines[i])
    tag = 'ol' if m.group(2)[0].isdigit() else 'ul'
    out = ['<%s>' % tag]
    while i < len(lines):
        m = LIST_RE.match(lines[i])
        if not m or len(m.group(1)) != base:
            break
        text = [m.group(3)]
        sub = []
        i += 1
        while i < len(lines) and lines[i].strip():
            ln = lines[i]
            mm = LIST_RE.match(ln)
            if mm and len(mm.group(1)) == base:
                break
            if mm and len(mm.group(1)) > base:
                h, i = parse_list(lines, i, len(mm.group(1)))
                sub.append(h)
                continue
            if indent_of(ln) <= base and not ln.startswith(' '):
                break
            text.append(ln.strip())
            i += 1
        out.append('<li>' + inline(' '.join(text)) + ''.join(sub) + '</li>')
        # dòng trống giữa các mục cùng danh sách
        if i < len(lines) and not lines[i].strip() and i + 1 < len(lines):
            m2 = LIST_RE.match(lines[i + 1])
            if m2 and len(m2.group(1)) == base:
                i += 1
    out.append('</%s>' % tag)
    return '\n'.join(out), i


def table(rows):
    def cells(r):
        r = r.strip()
        if r.startswith('|'):
            r = r[1:]
        if r.endswith('|'):
            r = r[:-1]
        return [c.strip() for c in re.split(r'(?<!\\)\|', r)]

    head = cells(rows[0])
    out = ['<div class="tbl"><table><thead><tr>' + ''.join('<th>%s</th>' % inline(c) for c in head) + '</tr></thead><tbody>']
    for r in rows[2:]:
        out.append('<tr>' + ''.join('<td>%s</td>' % inline(c) for c in cells(r)) + '</tr>')
    out.append('</tbody></table></div>')
    return '\n'.join(out)


def convert(md, lang='vi'):
    lines = md.replace('\r\n', '\n').split('\n')
    out, toc, title = [], [], ''
    i = 0
    while i < len(lines):
        ln = lines[i]
        s = ln.strip()
        if not s:
            i += 1
            continue
        if s.startswith('```'):
            j = i + 1
            while j < len(lines) and not lines[j].strip().startswith('```'):
                j += 1
            out.append('<pre><code>' + html.escape('\n'.join(lines[i + 1:j])) + '</code></pre>')
            i = j + 1
            continue
        m = re.match(r'^(#{1,4}) +(.*)$', s)
        if m:
            lvl, text = len(m.group(1)), m.group(2)
            hid = slug(strip_md(text))
            if lvl == 1:
                title = strip_md(text)
            elif lvl == 2:
                toc.append((hid, strip_md(text)))
            out.append('<h%d id="%s">%s</h%d>' % (lvl, html.escape(hid), inline(text), lvl))
            i += 1
            continue
        m = IMG_RE.match(s)
        if m:
            svg = re.sub(r'<\?xml[^>]*\?>', '', open(img_svg(m.group(2), lang), encoding='utf-8').read()).strip()
            out.append('<figure>%s<figcaption>%s</figcaption></figure>' % (svg, inline(m.group(1))))
            i += 1
            continue
        if re.match(r'^-{3,}$', s):
            out.append('<hr>')
            i += 1
            continue
        if s.startswith('|') and i + 1 < len(lines) and re.match(r'^\|[\s:|-]+\|$', lines[i + 1].strip()):
            j = i
            while j < len(lines) and lines[j].strip().startswith('|'):
                j += 1
            out.append(table(lines[i:j]))
            i = j
            continue
        if s.startswith('>'):
            j = i
            buf = []
            while j < len(lines) and lines[j].strip().startswith('>'):
                buf.append(lines[j].strip()[1:].strip())
                j += 1
            paras = '\n'.join(buf).split('\n\n')
            cls = ' class="warn"' if buf and buf[0].startswith('⚠') else ''
            out.append('<blockquote%s>' % cls + ''.join('<p>%s</p>' % inline(' '.join(p.split('\n'))) for p in paras) + '</blockquote>')
            i = j
            continue
        if LIST_RE.match(ln):
            h, i = parse_list(lines, i, indent_of(ln))
            out.append(h)
            continue
        buf = []
        while i < len(lines) and lines[i].strip() and not LIST_RE.match(lines[i]) \
                and not re.match(r'^(#{1,4} |```|\||>|-{3,}$)', lines[i].strip()):
            buf.append(lines[i].strip())
            i += 1
        out.append('<p>' + inline(' '.join(buf)) + '</p>')
    return title, toc, '\n'.join(out)


def convert_doc(md, lang='vi'):
    """bản khối cho cửa sổ hướng dẫn tự vẽ (xem đầu file). Bỏ mục "Mục lục / Contents" (đã có mục lục bên trái),
    dòng "English: …" / "Tiếng Việt: …" đầu bài và đường kẻ ---."""
    lines = md.replace('\r\n', '\n').split('\n')
    out = []
    T = lambda x: x.replace('\t', '    ')
    i = 0
    while i < len(lines):
        ln = lines[i]
        s = ln.strip()
        if not s or re.match(r'^-{3,}$', s) or re.match(r'^\*(English|Tiếng Việt): \[[^\]]*\]\([^)]*\)\*$', s):
            i += 1
            continue
        m = IMG_RE.match(s)
        if m:
            w, h = svg_size(img_svg(m.group(2), lang))
            out.append('IMG\t%s\t%d\t%d\t%s' % (img_res(m.group(2), lang), w, h, T(m.group(1))))
            i += 1
            continue
        if s.startswith('```'):
            j = i + 1
            while j < len(lines) and not lines[j].strip().startswith('```'):
                out.append('C\t' + T(lines[j]))
                j += 1
            out.append('/C')
            i = j + 1
            continue
        m = re.match(r'^(#{1,4}) +(.*)$', s)
        if m:
            lvl, text = len(m.group(1)), m.group(2)
            hid = slug(strip_md(text))
            if lvl == 2 and hid in ('mục-lục', 'contents'):
                i += 1
                while i < len(lines) and not lines[i].startswith('#'):
                    i += 1
                continue
            if lvl == 1:
                out.append('H1\t' + T(text))
            elif lvl == 2:
                out.append('H2\t%s\t%s' % (hid, T(text)))
            elif lvl == 3:
                out.append('H3\t%s\t%s' % (hid, T(text)))
            else:
                out.append('P\t**%s**' % T(strip_md(text)))
            i += 1
            continue
        if s.startswith('|') and i + 1 < len(lines) and re.match(r'^\|[\s:|-]+\|$', lines[i + 1].strip()):
            n = 0
            while i < len(lines) and lines[i].strip().startswith('|'):
                r = lines[i].strip()[1:]
                r = r[:-1] if r.endswith('|') else r
                if n != 1:
                    out.append('TR\t' + '\t'.join(T(c.strip().replace('\\|', '|')) for c in re.split(r'(?<!\\)\|', r)))
                n += 1
                i += 1
            out.append('/T')
            continue
        if s.startswith('>'):
            buf = []
            while i < len(lines) and lines[i].strip().startswith('>'):
                buf.append(lines[i].strip()[1:].strip())
                i += 1
            kind = 'w' if buf and buf[0].startswith('⚠') else 'i'
            for p in '\n'.join(buf).split('\n\n'):
                # bỏ biểu tượng ⚠️ đầu dòng (app vẽ khung cảnh báo riêng – phông giao diện không có emoji)
                out.append('Q\t%s\t%s' % (kind, T(re.sub(r'^⚠\ufe0f?\s*', '', ' '.join(p.split('\n'))))))
            continue
        m = LIST_RE.match(ln)
        if m:
            # danh sách (lồng 1 cấp): dòng nối tiếp thụt vào → nối vào mục trước
            base = indent_of(ln)
            items = []   # [kiểu, số, chữ]
            while i < len(lines):
                ln = lines[i]
                if not ln.strip():
                    # dòng trống giữa các mục cùng danh sách
                    if i + 1 < len(lines) and LIST_RE.match(lines[i + 1]) and indent_of(lines[i + 1]) >= base:
                        i += 1
                        continue
                    break
                mm = LIST_RE.match(ln)
                if mm and indent_of(ln) >= base:
                    sub = indent_of(ln) > base
                    num = mm.group(2)
                    items.append(['LI2' if sub else ('OL' if num[0].isdigit() else 'LI'), num, mm.group(3)])
                elif items and (ln.startswith(' ') or not re.match(r'^(#{1,4} |```|\||>)', ln.strip())):
                    if indent_of(ln) <= base and not ln.startswith(' '):
                        break
                    items[-1][2] += ' ' + ln.strip()
                else:
                    break
                i += 1
            for k, num, text in items:
                out.append('OL\t%s\t%s' % (num, T(text)) if k == 'OL' else '%s\t%s' % (k, T(text)))
            continue
        buf = []
        while i < len(lines) and lines[i].strip() and not LIST_RE.match(lines[i]) \
                and not re.match(r'^(#{1,4} |```|\||>|-{3,}$)', lines[i].strip()):
            buf.append(lines[i].strip())
            i += 1
        out.append('P\t' + T(' '.join(buf)))
    return '\n'.join(out) + '\n'


CSS = """
@font-face{font-family:'Exo 2';src:url('Exo2-Regular.ttf');font-weight:400}
@font-face{font-family:'Exo 2';src:url('Exo2-Bold.ttf');font-weight:700}
@font-face{font-family:'Chakra Petch';src:url('ChakraPetch-SemiBold.ttf');font-weight:600}
@font-face{font-family:'Chakra Petch';src:url('ChakraPetch-Bold.ttf');font-weight:700}
:root{--ink:#0F172A;--text:#1E293B;--muted:#64748B;--line:#E2E8F0;--soft:#F1F5F9;--pri:#2563EB;--blue:#3d9bff;--red:#F87171;--yel:#FDE047;--live:#E11D48}
*{box-sizing:border-box}
html{scroll-behavior:smooth;scroll-padding-top:76px}
body{margin:0;padding-top:60px;font:15px/1.6 'Exo 2','Segoe UI',system-ui,sans-serif;color:var(--text);background:#fff}
header{position:fixed;top:0;left:0;right:0;z-index:5;display:flex;align-items:center;gap:12px;height:60px;padding:0 20px;background:var(--ink);color:#fff}
header svg{width:36px;height:36px;flex:none}
.brand{font:700 22px 'Chakra Petch',sans-serif;color:var(--blue);white-space:nowrap}.brand b{color:var(--yel)}
.sub{color:#94A3B8;font-size:13px;margin-top:2px}
header .sp{flex:1}
header input{width:240px;max-width:32vw;padding:7px 12px;border-radius:8px;border:1px solid #334155;background:#1E293B;color:#fff;font:inherit;font-size:14px}
header a.lang{color:#fff;text-decoration:none;border:1px solid #334155;border-radius:8px;padding:6px 12px;font:600 14px 'Chakra Petch',sans-serif;white-space:nowrap}
header a.lang:hover{background:#1E293B}
.wrap{display:flex;align-items:flex-start}
nav{position:sticky;top:60px;flex:none;width:280px;height:calc(100vh - 60px);overflow:auto;padding:16px 10px 24px;border-right:1px solid var(--line);background:var(--soft)}
nav a{display:block;padding:6px 10px;border-radius:6px;color:var(--text);text-decoration:none;font-size:14px;line-height:1.35}
nav a:hover{background:#E2E8F0}
nav a.on{background:var(--pri);color:#fff}
nav a.hide{display:none}
main{flex:1;min-width:0;max-width:980px;padding:8px 40px 80px}
figure{margin:14px 0 18px;break-inside:avoid}figure svg{display:block;max-width:100%;height:auto;border:1px solid #E2E8F0;border-radius:10px}
figcaption{font-size:13px;color:#64748B;text-align:center;margin-top:6px}
h1{font:700 30px 'Chakra Petch',sans-serif;color:var(--ink);margin:20px 0 6px}
h2{font:700 22px 'Chakra Petch',sans-serif;color:var(--ink);margin:40px 0 10px;padding-top:14px;border-top:1px solid var(--line)}
h3{font:600 18px 'Chakra Petch',sans-serif;color:var(--ink);margin:24px 0 8px}
h4{font-size:16px;margin:18px 0 6px}
h1+p,h1+p+p{color:var(--muted)}
a{color:var(--pri)}a.ext::after{content:' ↗';font-size:.8em}
code{font:13px Consolas,'Cascadia Mono',monospace;background:var(--soft);border:1px solid var(--line);border-radius:4px;padding:1px 5px}
pre{background:var(--ink);color:#E2E8F0;border-radius:10px;padding:14px 16px;overflow:auto}
pre code{background:none;border:0;color:inherit;padding:0}
.tbl{overflow-x:auto;margin:12px 0}
table{border-collapse:collapse;width:100%;font-size:14px}
th,td{border:1px solid var(--line);padding:7px 10px;text-align:left;vertical-align:top}
th{background:var(--soft);font-family:'Chakra Petch',sans-serif;font-weight:600}
tr:nth-child(even) td{background:#FAFBFC}
blockquote{margin:14px 0;padding:10px 16px;border-left:4px solid var(--pri);background:#EFF6FF;border-radius:0 8px 8px 0}
blockquote.warn{border-color:#D97706;background:#FFFBEB}
blockquote p{margin:4px 0}
hr{border:0;border-top:1px solid var(--line);margin:24px 0}
li{margin:3px 0}
mark{background:#FEF08A;padding:0 1px}
.top{position:fixed;right:22px;bottom:22px;width:42px;height:42px;border-radius:50%;border:0;background:var(--pri);color:#fff;font-size:20px;cursor:pointer;box-shadow:0 4px 12px rgba(15,23,42,.25);display:none}
footer{margin-top:48px;padding-top:14px;border-top:1px solid var(--line);color:var(--muted);font-size:13px}
.tin{color:var(--red)}.sw{color:var(--blue)}
@media (max-width:860px){nav{display:none}main{padding:8px 18px 60px}}
@media print{header,nav,.top{display:none}main{max-width:none;padding:0}}
"""

JS = """
(function(){
  var links=[].slice.call(document.querySelectorAll('nav a'));
  var heads=links.map(function(a){return document.getElementById(a.getAttribute('href').slice(1));});
  function spy(){var y=window.scrollY+90,k=0;for(var i=0;i<heads.length;i++){if(heads[i]&&heads[i].offsetTop<=y)k=i;}
    links.forEach(function(a,i){a.classList.toggle('on',i===k);});
    document.querySelector('.top').style.display=window.scrollY>600?'block':'none';}
  window.addEventListener('scroll',spy);spy();
  document.querySelector('.top').onclick=function(){window.scrollTo(0,0);};
  // tìm trong hướng dẫn: ẩn mục lục không khớp, tô vàng chữ khớp, nhảy tới chỗ đầu tiên
  var box=document.getElementById('q'),main=document.querySelector('main');
  function norm(t){return t.normalize('NFD').replace(/[\\u0300-\\u036f]/g,'').replace(/đ/g,'d').replace(/Đ/g,'D').toLowerCase();}
  function clear(){[].slice.call(main.querySelectorAll('mark')).forEach(function(m){m.replaceWith(document.createTextNode(m.textContent));});main.normalize();}
  var timer;
  box.addEventListener('input',function(){clearTimeout(timer);timer=setTimeout(run,200);});
  box.addEventListener('keydown',function(e){if(e.key==='Escape'){box.value='';run();}});
  function run(){
    clear();var q=norm(box.value.trim());
    if(!q){links.forEach(function(a){a.classList.remove('hide');});return;}
    var first=null;
    var walk=document.createTreeWalker(main,NodeFilter.SHOW_TEXT,null),nodes=[],n;
    while((n=walk.nextNode()))nodes.push(n);
    nodes.forEach(function(t){var s=norm(t.data),i=s.indexOf(q);if(i<0)return;
      var r=document.createRange();r.setStart(t,i);r.setEnd(t,i+q.length);var m=document.createElement('mark');
      try{r.surroundContents(m);if(!first)first=m;}catch(e){}});
    links.forEach(function(a,i){var h=heads[i],ok=false,e=h;
      while(e){if(e!==h&&e.tagName==='H2')break;if(e.querySelector&&e.querySelector('mark')||e.tagName==='MARK')ok=true;e=e.nextElementSibling;}
      a.classList.toggle('hide',!ok);});
    if(first)first.scrollIntoView({block:'center'});
  }
})();
"""

REF_TEXT = {  # trang Tra cứu: tiêu đề phụ / nút đổi ngôn ngữ riêng
    'vi': {'sub': 'Tra cứu hiện trường', 'search': 'Tìm trong tra cứu…', 'toc': 'Mục lục', 'other': ('English', 'reference.html'),
           'foot': 'Phát triển bởi'},
    'en': {'sub': 'Field reference', 'search': 'Search the reference…', 'toc': 'Contents', 'other': ('Tiếng Việt', 'tra-cuu.html'),
           'foot': 'Developed by'},
}
TEXT = {
    'vi': {'sub': 'Hướng dẫn sử dụng', 'search': 'Tìm trong hướng dẫn…', 'toc': 'Mục lục', 'other': ('English', 'user-guide.html'),
           'foot': 'Phát triển bởi'},
    'en': {'sub': 'User guide', 'search': 'Search the guide…', 'toc': 'Contents', 'other': ('Tiếng Việt', 'huong-dan-su-dung.html'),
           'foot': 'Developed by'},
}


def page(md_name, lang):
    md = open(os.path.join(ROOT, 'docs', md_name), encoding='utf-8').read()
    title, toc, body = convert(md, lang)
    # mục lục trong bài đã có ở thanh bên → bỏ mục "Mục lục / Contents" trong thân bài
    body = re.sub(r'<h2 id="(mục-lục|contents)">.*?</h2>\s*<ol>.*?</ol>\s*', '', body, flags=re.S)
    toc = [t for t in toc if t[0] not in ('mục-lục', 'contents')]
    # dòng "English: …" / "Tiếng Việt: …" đầu bài → đã có nút đổi ngôn ngữ trên thanh đầu; đường kẻ --- → h2 đã có kẻ trên
    body = re.sub(r'<p><em>(English|Tiếng Việt): <a [^>]*>[^<]*</a></em></p>\s*', '', body)
    body = body.replace('<hr>\n', '')
    logo = open(os.path.join(ROOT, 'assets', 'brand', 'tnk-logo.svg'), encoding='utf-8').read()
    logo = re.sub(r'<\?xml[^>]*\?>', '', logo).strip()
    tx = (REF_TEXT if md_name in ('tra-cuu.md', 'reference.md') else TEXT)[lang]
    nav = '\n'.join('<a href="#%s">%s</a>' % (html.escape(h), html.escape(t)) for h, t in toc)
    other = '<a class="lang" href="%s">%s</a>' % (tx['other'][1], tx['other'][0]) if md_name != 'huong-dan-dong-lenh.md' else \
        '<a class="lang" href="huong-dan-su-dung.html">← Hướng dẫn sử dụng</a>'
    return f"""<!DOCTYPE html>
<html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)}</title><style>{CSS}</style></head>
<body>
<header>{logo}<div><div class="brand"><b>t</b>NetKit</div><div class="sub">{tx['sub']}</div></div>
<span class="sp"></span><input id="q" type="search" placeholder="{tx['search']}" aria-label="{tx['search']}">{other}</header>
<div class="wrap"><nav aria-label="{tx['toc']}">{nav}</nav>
<main>{body}
<footer>{tx['foot']} <b><span class="tin">tin</span><span class="sw">software</span></b> ·
<a href="https://tinsoftware.net" class="ext" target="_blank">tinsoftware.net</a> · tinsoftware89@gmail.com</footer>
</main></div><button class="top" title="↑">↑</button>
<script>{JS}</script></body></html>
"""


def main():
    check = '--check' in sys.argv
    os.makedirs(OUT, exist_ok=True)
    bad = []
    for md, out, lang, _ in PAGES:
        src = open(os.path.join(ROOT, 'docs', md), encoding='utf-8').read()
        for name, h in ((out, page(md, lang)), (out[:-5] + '.txt', convert_doc(src, lang))):
            fn = os.path.join(OUT, name)
            if check:
                if not os.path.exists(fn) or open(fn, encoding='utf-8').read() != h:
                    bad.append(name)
            else:
                open(fn, 'w', encoding='utf-8', newline='\n').write(h)
                print(fn, len(h.encode()), 'byte')
    imgs = images()
    for name, lang, res in imgs:
        png = os.path.join(OUT, 'img', '%s.%s.png' % (name, lang))
        if check:
            if not os.path.exists(png):
                bad.append('img/%s.%s.png' % (name, lang))
        else:
            render_png(img_svg(name, lang), png)
    if check:
        if bad:
            sys.exit('Hướng dẫn trong app chưa khớp docs/*.md: %s – chạy scripts/build-guide.sh rồi commit.' % ', '.join(bad))
        print('guide OK')
    else:
        with open(os.path.join(OUT, 'reslist.txt'), 'w') as f:
            for md, out, lang, res in PAGES:
                f.write('assets/guide/%s=%s\n' % (out, res))
                f.write('assets/guide/%s=%s\n' % (out[:-5] + '.txt', res.replace('GUIDE_', 'GDOC_')))
            for name, lang, res in imgs:
                f.write('assets/guide/img/%s.%s.png=%s\n' % (name, lang, res))


def images():
    """(tên, ngôn ngữ, tài nguyên) của mọi hình các trang dùng"""
    seen = []
    for md, out, lang, _ in PAGES:
        for ln in open(os.path.join(ROOT, 'docs', md), encoding='utf-8'):
            m = IMG_RE.match(ln.strip())
            if m and (m.group(2), lang, img_res(m.group(2), lang)) not in seen:
                seen.append((m.group(2), lang, img_res(m.group(2), lang)))
    return seen


def render_png(svg, png):
    """SVG → PNG nền trắng bằng cairosvg, phông thương hiệu trong assets/fonts (không cần cài vào máy)"""
    import tempfile
    if 'FONTCONFIG_FILE' not in os.environ:
        d = tempfile.mkdtemp()
        conf = os.path.join(d, 'fonts.conf')
        open(conf, 'w').write('<?xml version="1.0"?><fontconfig><include ignore_missing="yes">/etc/fonts/fonts.conf</include>'
                              '<dir>%s</dir><cachedir>%s</cachedir></fontconfig>' % (os.path.join(ROOT, 'assets', 'fonts'), d))
        os.environ['FONTCONFIG_FILE'] = conf
    import cairosvg
    os.makedirs(os.path.dirname(png), exist_ok=True)
    cairosvg.svg2png(url=svg, write_to=png, output_width=IMG_W, background_color='white')
    print(png, os.path.getsize(png), 'byte')


if __name__ == '__main__':
    main()
