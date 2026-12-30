#!/usr/bin/env python3
"""Switch giả lập SNMP v2c (chỉ GET / GETNEXT / GETBULK) cho e2e của tNetKit – Switch & cổng.
Dùng: snmp_fake.py <cổng UDP> <community> [switch|poe|printer|ups|router]. switch: 4 cổng Ethernet, Q-BRIDGE FDB (VLAN 1), LLDP hàng
xóm ở cổng 4, bộ đếm IF-MIB 64 bit tăng theo thời gian (lưu lượng). poe: switch + sức khoẻ cổng – cổng 2 lỗi CRC / FCS tăng
(IF-MIB ifInErrors + EtherLike-MIB RFC 3635), cổng 1 chạy 100 Mb/s bán song công có va chạm muộn tăng, cổng 4 nhảy (ifLastChange
đổi mỗi 3 giây), PoE (RFC 3621): cổng 1 đang cấp, cổng 2 fault, ngân sách 57 / 60 W. printer: Printer MIB (RFC 3805) 2 vật tư,
kẹt giấy. ups: UPS-MIB (RFC 1628) đang chạy pin."""
import socket, sys

PORT = int(sys.argv[1]); COMM = sys.argv[2].encode()
PROFILE = sys.argv[3] if len(sys.argv) > 3 else 'switch'
import time
T0 = time.time()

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
# bộ đếm 64 bit (ifHCInOctets / ifHCOutOctets): cổng 4 ~ 80 Mbit/s vào, 20 Mbit/s ra – giá trị tính lúc hỏi
DYN = {}
for i in range(1, 5):
    DYN[oid_t('1.3.6.1.2.1.31.1.1.1.6.%d' % i)] = (lambda i=i: int(1e9 * i + (time.time() - T0) * (10e6 if i == 4 else 1e5)))
    DYN[oid_t('1.3.6.1.2.1.31.1.1.1.10.%d' % i)] = (lambda i=i: int(5e8 * i + (time.time() - T0) * (2.5e6 if i == 4 else 5e4)))
    T[oid_t('1.3.6.1.2.1.31.1.1.1.6.%d' % i)] = (0x46, 0)
    T[oid_t('1.3.6.1.2.1.31.1.1.1.10.%d' % i)] = (0x46, 0)
if PROFILE == 'poe':
    def up(): return int((time.time() - T0) * 100) + 12345          # sysUpTime (TimeTicks)
    def dyn(o, tag, f): T[oid_t(o)] = (tag, 0); DYN[oid_t(o)] = f
    dyn('1.3.6.1.2.1.1.3.0', 0x43, up)
    put('1.3.6.1.2.1.1.1.0', 4, b'Fake 4-port PoE switch')
    put('1.3.6.1.2.1.31.1.1.1.15.1', 0x42, 100)
    for i in range(1, 5):
        put('1.3.6.1.2.1.2.2.1.13.%d' % i, 0x41, 0)                       # ifInDiscards
        put('1.3.6.1.2.1.2.2.1.20.%d' % i, 0x41, 0)                       # ifOutErrors
        put('1.3.6.1.2.1.10.7.2.1.2.%d' % i, 0x41, 0)                     # dot3StatsAlignmentErrors
        put('1.3.6.1.2.1.10.7.2.1.19.%d' % i, 2, 2 if i == 1 else 3)      # dot3StatsDuplexStatus
        dyn('1.3.6.1.2.1.31.1.1.1.7.%d' % i, 0x46, (lambda i=i: int(1e6 * i + (time.time() - T0) * 1000)))   # ifHCInUcastPkts
        dyn('1.3.6.1.2.1.2.2.1.9.%d' % i, 0x43, (lambda i=i: (up() - up() % 300) if i == 4 else 500))     # ifLastChange
        dyn('1.3.6.1.2.1.2.2.1.14.%d' % i, 0x41, (lambda i=i: int(1000 + (time.time() - T0) * 50) if i == 2 else 0))   # ifInErrors
        dyn('1.3.6.1.2.1.10.7.2.1.3.%d' % i, 0x41, (lambda i=i: int(990 + (time.time() - T0) * 50) if i == 2 else 0))  # FCS
        dyn('1.3.6.1.2.1.10.7.2.1.8.%d' % i, 0x41, (lambda i=i: int(7 + (time.time() - T0) * 2) if i == 1 else 0))     # late coll.
        put('1.3.6.1.2.1.105.1.1.1.3.1.%d' % i, 2, 1)                     # pethPsePortAdminEnable
        put('1.3.6.1.2.1.105.1.1.1.6.1.%d' % i, 2, {1: 3, 2: 4}.get(i, 2))  # DetectionStatus
        put('1.3.6.1.2.1.105.1.1.1.10.1.%d' % i, 2, 4 if i == 1 else 1)   # PowerClassifications
    put('1.3.6.1.2.1.105.1.3.1.1.2.1', 0x42, 60)                          # pethMainPsePower (W)
    put('1.3.6.1.2.1.105.1.3.1.1.3.1', 2, 1)                              # OperStatus on
    put('1.3.6.1.2.1.105.1.3.1.1.4.1', 0x42, 57)                          # ConsumptionPower (W)
elif PROFILE == 'printer':
    T.clear(); DYN.clear()
    put('1.3.6.1.2.1.1.1.0', 4, b'Fake Laser Printer')
    put('1.3.6.1.2.1.1.5.0', 4, b'PRN-TEST')
    put('1.3.6.1.2.1.25.3.2.1.3.1', 4, b'Fake Laser MFP')
    put('1.3.6.1.2.1.25.3.5.1.1.1', 2, 3)
    put('1.3.6.1.2.1.25.3.5.1.2.1', 4, bytes([0x04, 0x00]))   # bit 5: kẹt giấy
    put('1.3.6.1.2.1.43.10.2.1.4.1.1', 0x41, 48213)
    for idx, (nm, ty, mx, lv) in enumerate([(b'Black Toner', 3, 100, 8), (b'Drum Unit', 9, 100, 60)], 1):
        put('1.3.6.1.2.1.43.11.1.1.5.1.%d' % idx, 2, ty)
        put('1.3.6.1.2.1.43.11.1.1.6.1.%d' % idx, 4, nm)
        put('1.3.6.1.2.1.43.11.1.1.8.1.%d' % idx, 2, mx)
        put('1.3.6.1.2.1.43.11.1.1.9.1.%d' % idx, 2, lv)
elif PROFILE == 'router':
    # router / tường lửa: cổng IF-MIB nhưng không có BRIDGE-MIB → tNetKit đọc bảng ARP (ipNetToMediaPhysAddress)
    T.clear(); DYN.clear()
    put('1.3.6.1.2.1.1.1.0', 4, b'Fake router')
    put('1.3.6.1.2.1.1.3.0', 0x43, 777)
    put('1.3.6.1.2.1.1.5.0', 4, b'')
    for i, nm in ((1, b'lan1'), (2, b'wan1')):
        put('1.3.6.1.2.1.2.2.1.2.%d' % i, 4, nm)
        put('1.3.6.1.2.1.2.2.1.3.%d' % i, 2, 6)
        put('1.3.6.1.2.1.2.2.1.8.%d' % i, 2, 1)
    for k in range(1, 4):
        put('1.3.6.1.2.1.4.22.1.2.1.192.168.1.%d' % (10 + k), 4, bytes([2, 0, 0, 0, 0, 0x30 + k]))
elif PROFILE == 'ups':
    T.clear(); DYN.clear()
    put('1.3.6.1.2.1.1.1.0', 4, b'Fake UPS')
    put('1.3.6.1.2.1.1.5.0', 4, b'UPS-TEST')
    put('1.3.6.1.2.1.33.1.1.1.0', 4, b'FakeCo')
    put('1.3.6.1.2.1.33.1.1.2.0', 4, b'UPS 1500')
    put('1.3.6.1.2.1.33.1.2.1.0', 2, 2)
    put('1.3.6.1.2.1.33.1.2.2.0', 2, 120)
    put('1.3.6.1.2.1.33.1.2.3.0', 2, 7)
    put('1.3.6.1.2.1.33.1.2.4.0', 2, 64)
    put('1.3.6.1.2.1.33.1.2.7.0', 2, 31)
    put('1.3.6.1.2.1.33.1.3.3.1.3.1', 2, 0)
    put('1.3.6.1.2.1.33.1.4.1.0', 2, 5)
    put('1.3.6.1.2.1.33.1.4.4.1.5.1', 2, 45)
    put('1.3.6.1.2.1.33.1.6.1.0', 0x42, 1)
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
    if o in DYN: v = DYN[o]()
    return enc_int(v, t) if t in (2, 0x41, 0x42, 0x43, 0x46) else tlv(t, v)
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
