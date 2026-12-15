#!/usr/bin/env python3
"""Switch giả lập SNMP v2c (chỉ GET / GETNEXT / GETBULK) cho e2e của tNetKit – Switch & cổng.
Dùng: snmp_fake.py <cổng UDP> <community>. Bảng: 4 cổng Ethernet, Q-BRIDGE FDB (VLAN 1), LLDP hàng xóm ở cổng 4."""
import socket, sys

PORT = int(sys.argv[1]); COMM = sys.argv[2].encode()

def oid_t(s): return tuple(int(x) for x in s.split('.'))

T = {}
def put(o, tag, v): T[oid_t(o)] = (tag, v)
put('1.3.6.1.2.1.1.1.0', 4, b'Fake 4-port switch')
put('1.3.6.1.2.1.1.3.0', 0x43, 12345)
put('1.3.6.1.2.1.1.5.0', 4, b'SW-TEST')
for i in range(1, 5):
    put('1.3.6.1.2.1.2.2.1.2.%d' % i, 4, b'port%d' % i)
    put('1.3.6.1.2.1.2.2.1.3.%d' % i, 2, 6)
    put('1.3.6.1.2.1.2.2.1.8.%d' % i, 2, 1 if i != 3 else 2)
    put('1.3.6.1.2.1.31.1.1.1.1.%d' % i, 4, b'ge-0/0/%d' % i)
    put('1.3.6.1.2.1.31.1.1.1.15.%d' % i, 0x42, 1000)
    put('1.3.6.1.2.1.17.1.4.1.2.%d' % i, 2, i)
put('1.3.6.1.2.1.31.1.1.1.18.1', 4, b'Ke toan')
put('1.3.6.1.2.1.2.2.1.3.99', 2, 24)  # loopback – phải bỏ qua
MACS = {1: ['02:00:00:00:00:01'], 2: ['02:00:00:00:00:02'],
        4: ['02:00:00:00:00:%02X' % k for k in range(16, 24)]}
for port, macs in MACS.items():
    for m in macs:
        b = [int(x, 16) for x in m.split(':')]
        put('1.3.6.1.2.1.17.7.1.2.2.1.2.1.' + '.'.join(map(str, b)), 2, port)
put('1.0.8802.1.1.2.1.4.1.1.9.0.4.1', 4, b'SW-CORE')
put('1.0.8802.1.1.2.1.4.1.1.8.0.4.1', 4, b'xe-0/1/0')
KEYS = sorted(T)

# ---- BER
def enc_len(n):
    if n < 0x80: return bytes([n])
    if n < 0x100: return bytes([0x81, n])
    return bytes([0x82, n >> 8, n & 0xFF])
def tlv(t, c): return bytes([t]) + enc_len(len(c)) + c
def enc_int(v, t=2):
    if t != 2 and v >= 0:
        b = v.to_bytes(max(1, (v.bit_length() + 8) // 8), 'big')
    else:
        b = v.to_bytes(max(1, (v.bit_length() + 8) // 8), 'big', signed=True)
    return tlv(t, b)
def enc_oid(o):
    out = bytes([o[0] * 40 + o[1]])
    for v in o[2:]:
        e = [v & 0x7F]; v >>= 7
        while v: e.insert(0, (v & 0x7F) | 0x80); v >>= 7
        out += bytes(e)
    return tlv(6, out)
def dec(b, p):
    t = b[p]; n = b[p + 1]; p += 2
    if n & 0x80:
        k = n & 0x7F; n = int.from_bytes(b[p:p + k], 'big'); p += k
    return t, b[p:p + n], p + n
def dec_oid(c):
    o = [c[0] // 40, c[0] % 40]; v = 0
    for x in c[1:]:
        v = (v << 7) | (x & 0x7F)
        if not x & 0x80: o.append(v); v = 0
    return tuple(o)
def val(o):
    t, v = T[o]
    return enc_int(v, t) if t in (2, 0x41, 0x42, 0x43) else tlv(t, v)
def nxt(o):
    for k in KEYS:
        if k > o: return k
    return None

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(('127.0.0.1', PORT))
while True:
    pkt, addr = s.recvfrom(65535)
    try:
        _, msg, _ = dec(pkt, 0)
        _, ver, p = dec(msg, 0)
        _, comm, p = dec(msg, p)
        if comm != COMM: continue
        pt, pdu, _ = dec(msg, p)
        _, rid, q = dec(pdu, 0)
        _, a1, q = dec(pdu, q)
        _, a2, q = dec(pdu, q)
        _, vbl, _ = dec(pdu, q)
        oids = []; r = 0
        while r < len(vbl):
            _, vb, r = dec(vbl, r)
            _, oc, _ = dec(vb, 0)
            oids.append(dec_oid(oc))
        out = b''
        if pt == 0xA0:
            for o in oids:
                out += tlv(0x30, enc_oid(o) + (val(o) if o in T else b'\x80\x00'))
        elif pt in (0xA1, 0xA5):
            rep = int.from_bytes(a2, 'big') if pt == 0xA5 else 1
            o = oids[0]
            for _ in range(max(1, rep)):
                n = nxt(o)
                if n is None:
                    out += tlv(0x30, enc_oid(o) + b'\x82\x00'); break
                out += tlv(0x30, enc_oid(n) + val(n)); o = n
        resp = tlv(0x30, tlv(2, ver) + tlv(4, comm) + tlv(0xA2, tlv(2, rid) + enc_int(0) + enc_int(0) + tlv(0x30, out)))
        s.sendto(resp, addr)
    except Exception as e:
        print('fake snmp:', e, file=sys.stderr)
