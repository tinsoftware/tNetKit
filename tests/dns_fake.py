#!/usr/bin/env python3
"""tNetKit – máy chủ DNS giả (UDP, chỉ 127.0.0.1) với vùng mẫu cho kiểm thử "Kiểm tra email tên miền".

  python3 tests/dns_fake.py <cổng>

Vùng (dải tài liệu, tên miền .example):
  good.example   – MX 2 máy, SPF ~all, DKIM google 2048 bit, DMARC reject, MTA-STS TXT, TLS-RPT
  bad.example    – MX là IP, 2 bản ghi SPF, +all, include không tồn tại, DKIM 1024 bit (selector default),
                   DMARC p=none không rua, quá 10 lần tra DNS (include lồng nhau)
  nullmx.example – Null MX (RFC 7505) + SPF -all + DMARC reject
  cname.example  – MX trỏ CNAME
"""
import base64
import socket
import struct
import sys



def rsa_spki(bits):
    n = b'\xc1' + b'\x11' * (bits // 8 - 1)
    integer = lambda b: b'\x02' + der_len(len(b)) + b
    seq = lambda b: b'\x30' + der_len(len(b)) + b
    rsapub = seq(integer(b'\x00' + n) + integer(b'\x01\x00\x01'))
    algo = bytes.fromhex('300d06092a864886f70d0101010500')
    return base64.b64encode(seq(algo + b'\x03' + der_len(len(rsapub) + 1) + b'\x00' + rsapub)).decode()


def der_len(n):
    if n < 128:
        return bytes([n])
    b = n.to_bytes((n.bit_length() + 7) // 8, 'big')
    return bytes([0x80 | len(b)]) + b


Z = {}


def add(name, typ, data):
    Z.setdefault((name.lower(), typ), []).append(data)


A, MX, TXT, CNAME, AAAA, SOA = 1, 15, 16, 5, 28, 6
for d in ('good.example', 'bad.example', 'nullmx.example', 'cname.example'):
    add(d, SOA, None)
add('good.example', MX, (10, 'mx1.good.example'))
add('good.example', MX, (20, 'mx2.good.example'))
add('mx1.good.example', A, '192.0.2.10')
add('mx2.good.example', A, '192.0.2.11')
add('good.example', A, '192.0.2.1')
add('good.example', TXT, 'v=spf1 mx include:_spf.good.example ~all')
add('_spf.good.example', TXT, 'v=spf1 ip4:192.0.2.0/24 ip6:2001:db8::/32 -all')
add('google._domainkey.good.example', TXT, 'v=DKIM1; k=rsa; p=' + rsa_spki(2048))
add('_dmarc.good.example', TXT, 'v=DMARC1; p=reject; rua=mailto:dmarc@good.example; adkim=r; aspf=r')
add('_mta-sts.good.example', TXT, 'v=STSv1; id=20261230')
add('_smtp._tls.good.example', TXT, 'v=TLSRPTv1; rua=mailto:tlsrpt@good.example')

add('bad.example', MX, (10, '192.0.2.25'))
add('bad.example', TXT, 'v=spf1 ptr include:nothere.bad.example include:l1.bad.example a:x1.bad.example a:x2.bad.example +all')
add('bad.example', TXT, 'v=spf1 -all')
for i in range(1, 12):
    add('l%d.bad.example' % i, TXT, 'v=spf1 include:l%d.bad.example ?all' % (i + 1))
add('l12.bad.example', TXT, 'v=spf1 -all')
add('default._domainkey.bad.example', TXT, 'v=DKIM1; k=rsa; p=' + rsa_spki(1024))
add('_dmarc.bad.example', TXT, 'v=DMARC1; p=none')

add('nullmx.example', MX, (0, ''))
add('nullmx.example', TXT, 'v=spf1 -all')
add('_dmarc.nullmx.example', TXT, 'v=DMARC1; p=reject')

add('cname.example', MX, (10, 'mail.cname.example'))
add('mail.cname.example', CNAME, 'real.cname.example')
add('real.cname.example', A, '192.0.2.30')
add('cname.example', TXT, 'v=spf1 mx -all')


def enc_name(n):
    out = b''
    for part in n.rstrip('.').split('.'):
        if part:
            out += bytes([len(part)]) + part.encode()
    return out + b'\x00'


def rdata(typ, d):
    if typ == A:
        return socket.inet_aton(d)
    if typ == MX:
        return struct.pack('!H', d[0]) + enc_name(d[1])
    if typ == CNAME:
        return enc_name(d)
    if typ == TXT:
        b = d.encode()
        return b''.join(bytes([len(b[i:i + 255])]) + b[i:i + 255] for i in range(0, len(b), 255))
    if typ == SOA:
        return enc_name('ns.example') + enc_name('root.example') + struct.pack('!IIIII', 1, 3600, 600, 86400, 300)
    return b''


def parse_q(p):
    i, labels = 12, []
    while p[i]:
        labels.append(p[i + 1:i + 1 + p[i]].decode())
        i += 1 + p[i]
    typ, cls = struct.unpack('!HH', p[i + 1:i + 5])
    return '.'.join(labels).lower(), typ, p[12:i + 5]


def answer(p):
    name, typ, q = parse_q(p)
    ans = []
    rcode = 0
    n = name
    for _ in range(5):
        if (n, CNAME) in Z and typ != CNAME:
            tgt = Z[(n, CNAME)][0]
            ans.append((n, CNAME, rdata(CNAME, tgt)))
            n = tgt.lower()
            continue
        break
    for d in Z.get((n, typ), []):
        ans.append((n, typ, rdata(typ, d)))
    if not ans and not any(k[0] == n for k in Z):
        rcode = 3
    hdr = struct.pack('!HHHHHH', struct.unpack('!H', p[:2])[0], 0x8180 | rcode, 1, len(ans), 0, 0)
    body = b''.join(enc_name(nm) + struct.pack('!HHIH', t, 1, 300, len(rd)) + rd for nm, t, rd in ans)
    return hdr + q + body


def main():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(('127.0.0.1', int(sys.argv[1])))
    while True:
        p, peer = s.recvfrom(1500)
        try:
            s.sendto(answer(p), peer)
        except Exception as e:  # gói hỏng – bỏ qua
            print('lỗi', e, file=sys.stderr)


if __name__ == '__main__':
    main()
