#!/usr/bin/env python3
"""tNetKit – dựng cơ sở dữ liệu nhà sản xuất card mạng (OUI) nhúng vào exe.
Nguồn: gói npm `oui-data` (dữ liệu đăng ký IEEE MA-L, giấy phép BSD-2-Clause).
Ra: assets/data/oui.z – zlib của các dòng "AABBCC<TAB>Tên rút gọn", sắp theo khoá (tnk_oui tra nhị phân).
Cách chạy: python3 scripts/gen_oui.py <đường dẫn index.json>  (scripts/build-assets.sh tự tải gói)."""
import json, os, re, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), 'assets', 'data', 'oui.z')

# bỏ đuôi pháp nhân cho gọn cột "Nhà sản xuất"
TAIL = re.compile(r'[,.]?\s+(co\.?,?\s*ltd\.?|corporation|corp\.?|inc\.?|incorporated|limited|ltd\.?|llc|gmbh|'
                  r's\.?a\.?|ag|b\.?v\.?|pte\.?|pty\.?|technologies|technology|electronics|international|'
                  r'company|co\.?)\s*$', re.I)

def short(name):
    n = name.split('\n')[0].strip()
    for _ in range(3):
        m = TAIL.sub('', n).strip(' ,.')
        if not m or m == n:
            break
        n = m
    n = re.sub(r'\s+', ' ', n)
    return n[:40]

def main():
    src = sys.argv[1]
    data = json.load(open(src, encoding='utf-8'))
    lines = []
    for k in sorted(data):
        if re.fullmatch(r'[0-9A-F]{6}', k):
            lines.append('%s\t%s' % (k, short(data[k])))
    raw = ('\n'.join(lines) + '\n').encode('utf-8')
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    open(OUT, 'wb').write(zlib.compress(raw, 9))
    print(len(lines), 'OUI ·', len(raw) // 1024, 'KB →', os.path.getsize(OUT) // 1024, 'KB')

main()
