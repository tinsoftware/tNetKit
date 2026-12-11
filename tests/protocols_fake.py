#!/usr/bin/env python3
"""Dịch vụ giả cho tests/protocols.lpr – chỉ chạy trên 127.0.0.1, dữ liệu mẫu (dải tài liệu 192.0.2.0/24, 2001:db8::/32).

  DNS   UDP + TCP 127.0.0.1:5300 – vùng demo.test (nén tên, TXT dài: UDP trả bit TC → client phải hỏi lại qua TCP,
        loop.demo.test trả con trỏ tự trỏ vào chính nó, nx.demo.test → NXDOMAIN)
  SNMP  UDP 127.0.0.1:16161 – community "demo-ro", trả 6 OID nhóm system; community khác → im lặng
  mDNS  UDP 127.0.0.1:5353 – trả PTR <ip ngược>.in-addr.arpa → demo-printer.local (legacy unicast)
  HTTP  TCP 127.0.0.1:18080 – /desc.xml mô tả thiết bị UPnP mẫu

Chạy: python3 tests/protocols_fake.py  (Ctrl+C để dừng); --mdns-hex in gói mDNS mẫu dạng hex.
"""
import socket
import struct
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

HOST = '127.0.0.1'


# ------------------------------------------------------------------ DNS
class Packer:
    def __init__(self, head=b''):
        self.buf = bytearray(head)
        self.names = {}

    def name(self, n):
        labels = [x for x in n.rstrip('.').split('.') if x]
        for i in range(len(labels)):
            suffix = '.'.join(labels[i:]).lower()
            if suffix in self.names:
                self.buf += struct.pack('>H', 0xC000 | self.names[suffix])
                return
            if len(self.buf) < 0x3FFF:
                self.names[suffix] = len(self.buf)
            lab = labels[i].encode()
            self.buf += bytes([len(lab)]) + lab
        self.buf += b'\0'

    def rr(self, name, rtype, ttl, rdata_fn, cls=1):
        self.name(name)
        self.buf += struct.pack('>HHI', rtype, cls, ttl)
        at = len(self.buf)
        self.buf += b'\0\0'
        rdata_fn(self)
        struct.pack_into('>H', self.buf, at, len(self.buf) - at - 2)


def txt(*parts):
    def f(p):
        for s in parts:
            b = s.encode()
            p.buf += bytes([len(b)]) + b
    return f


def raw(b):
    def f(p):
        p.buf += b
    return f


def nm(n):
    def f(p):
        p.name(n)
    return f


ZONE = 'demo.test'
LONG_TXT = ['v=spf1 ' + 'include:_spf%02d.demo.test ' % i for i in range(1)] + ['a' * 250, 'b' * 200]


def answers(q, qt, tcp):
    """→ (rcode, tc, [(name, type, ttl, fn)])"""
    ql = q.lower()
    if ql == 'nx.' + ZONE:
        return 3, False, []
    if ql == '10.2.0.192.in-addr.arpa' and qt == 12:
        return 0, False, [(q, 12, 3600, nm(ZONE))]
    if ql == 'www.' + ZONE:
        out = [(q, 5, 300, nm(ZONE))]
        if qt == 1:
            out.append((ZONE, 1, 300, raw(socket.inet_aton('192.0.2.10'))))
        return 0, False, out
    if ql == '_sip._tcp.' + ZONE and qt == 33:
        return 0, False, [(q, 33, 600, lambda p: (p.buf.extend(struct.pack('>HHH', 10, 60, 5060)), p.name('sip.' + ZONE)))]
    if ql != ZONE:
        return 3, False, []
    if qt == 1:
        return 0, False, [(q, 1, 300, raw(socket.inet_aton('192.0.2.10'))), (q, 1, 300, raw(socket.inet_aton('192.0.2.11')))]
    if qt == 28:
        return 0, False, [(q, 28, 300, raw(socket.inet_pton(socket.AF_INET6, '2001:db8::1'))),
                          (q, 28, 300, raw(socket.inet_pton(socket.AF_INET6, '2001:db8:0:0:1:0:0:1')))]
    if qt == 15:
        return 0, False, [(q, 15, 3600, lambda p: (p.buf.extend(struct.pack('>H', 10)), p.name('mail.' + ZONE))),
                          (q, 15, 3600, lambda p: (p.buf.extend(struct.pack('>H', 20)), p.name('mail2.' + ZONE)))]
    if qt == 2:
        return 0, False, [(q, 2, 86400, nm('ns1.' + ZONE)), (q, 2, 86400, nm('ns2.' + ZONE))]
    if qt == 16:
        if not tcp:
            return 0, True, []          # quá lớn cho UDP → bit TC
        return 0, False, [(q, 16, 300, txt(*LONG_TXT)), (q, 16, 300, txt('demo-verification=123'))]
    if qt == 6:
        return 0, False, [(q, 6, 300, lambda p: (p.name('ns1.' + ZONE), p.name('hostmaster.' + ZONE),
                                                 p.buf.extend(struct.pack('>IIIII', 2026121101, 3600, 600, 1209600, 300))))]
    if qt == 257:
        return 0, False, [(q, 257, 300, raw(b'\x00\x05issue' + b'letsencrypt.org'))]
    return 0, False, []


def parse_q(data):
    i = 12
    labels = []
    while data[i]:
        n = data[i]
        labels.append(data[i + 1:i + 1 + n].decode())
        i += 1 + n
    qt, qc = struct.unpack('>HH', data[i + 1:i + 5])
    return '.'.join(labels), qt, data[12:i + 5]


def dns_reply(data, tcp):
    qid = struct.unpack('>H', data[:2])[0]
    q, qt, qraw = parse_q(data)
    if q.lower() == 'loop.' + ZONE:
        # câu trả lời có tên là con trỏ trỏ vào chính nó → client phải báo lỗi, không treo
        hdr = struct.pack('>HHHHHH', qid, 0x8180, 1, 1, 0, 0)
        body = bytearray(hdr + qraw)
        at = len(body)
        body += struct.pack('>H', 0xC000 | at) + struct.pack('>HHIH', 1, 1, 60, 4) + socket.inet_aton('192.0.2.99')
        return bytes(body)
    rcode, tc, ans = answers(q, qt, tcp)
    flags = 0x8180 | rcode | (0x0200 if tc else 0)
    p = Packer(struct.pack('>HHHHHH', qid, flags, 1, len(ans), 0, 0))
    p.name(q)
    p.buf += struct.pack('>HH', qt, 1)
    for a in ans:
        p.rr(*a)
    return bytes(p.buf)


def dns_udp():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind((HOST, 5300))
    while True:
        data, addr = s.recvfrom(4096)
        try:
            s.sendto(dns_reply(data, False), addr)
        except Exception as e:  # noqa
            print('dns udp:', e, file=sys.stderr)


def dns_tcp():
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind((HOST, 5300))
    s.listen(5)
    while True:
        c, _ = s.accept()
        try:
            n = struct.unpack('>H', c.recv(2))[0]
            data = b''
            while len(data) < n:
                data += c.recv(n - len(data))
            r = dns_reply(data, True)
            c.sendall(struct.pack('>H', len(r)) + r)
        except Exception as e:  # noqa
            print('dns tcp:', e, file=sys.stderr)
        c.close()


# ------------------------------------------------------------------ SNMP
def ber_len(n):
    if n < 0x80:
        return bytes([n])
    if n < 0x100:
        return bytes([0x81, n])
    return bytes([0x82, n >> 8, n & 0xFF])


def tlv(tag, content):
    return bytes([tag]) + ber_len(len(content)) + content


def ber_int(v):
    b = v.to_bytes(8, 'big', signed=True).lstrip(b'\x00') or b'\x00'
    if b[0] & 0x80 and v >= 0:
        b = b'\x00' + b
    return tlv(2, b)


def ber_uint(tag, v):
    b = v.to_bytes(8, 'big').lstrip(b'\x00') or b'\x00'
    if b[0] & 0x80:
        b = b'\x00' + b
    return tlv(tag, b)


def ber_oid(oid):
    p = [int(x) for x in oid.split('.')]
    out = bytearray([p[0] * 40 + p[1]])
    for v in p[2:]:
        enc = [v & 0x7F]
        v >>= 7
        while v:
            enc.insert(0, (v & 0x7F) | 0x80)
            v >>= 7
        out += bytes(enc)
    return tlv(6, bytes(out))


def ber_read(b, i):
    tag = b[i]
    n = b[i + 1]
    i += 2
    if n & 0x80:
        k = n & 0x7F
        n = int.from_bytes(b[i:i + k], 'big')
        i += k
    return tag, b[i:i + n], i + n


SYS = {
    '1.3.6.1.2.1.1.1.0': tlv(4, b'Demo Switch 24G, firmware 1.2.3\r\nbuild 2026'),
    '1.3.6.1.2.1.1.2.0': ber_oid('1.3.6.1.4.1.99999.1.24'),
    '1.3.6.1.2.1.1.3.0': ber_uint(0x43, 123456789),   # 14 ngày 06:56
    '1.3.6.1.2.1.1.4.0': tlv(4, 'Phòng IT <it@example.com>'.encode()),
    '1.3.6.1.2.1.1.5.0': tlv(4, b'sw-demo-01'),
    '1.3.6.1.2.1.1.6.0': tlv(4, b'Rack A, Floor 2'),
}


def snmp():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind((HOST, 16161))
    while True:
        data, addr = s.recvfrom(4096)
        try:
            _, msg, _ = ber_read(data, 0)
            _, ver, i = ber_read(msg, 0)
            _, comm, i = ber_read(msg, i)
            tag, pdu, i = ber_read(msg, i)
            if comm != b'demo-ro' or tag != 0xA0:
                continue
            _, rid, j = ber_read(pdu, 0)
            _, _, j = ber_read(pdu, j)
            _, _, j = ber_read(pdu, j)
            _, vbl, j = ber_read(pdu, j)
            vbs = b''
            k = 0
            while k < len(vbl):
                _, vb, k = ber_read(vbl, k)
                _, oidb, _ = ber_read(vb, 0)
                oid = decode_oid(oidb)
                vbs += tlv(0x30, ber_oid(oid) + SYS.get(oid, b'\x80\x00'))
            resp = tlv(0x30, ber_int(1) + tlv(4, comm) + tlv(0xA2, tlv(2, rid) + ber_int(0) + ber_int(0) + tlv(0x30, vbs)))
            s.sendto(resp, addr)
        except Exception as e:  # noqa
            print('snmp:', e, file=sys.stderr)


def decode_oid(b):
    out = [b[0] // 40, b[0] % 40]
    v = 0
    for c in b[1:]:
        v = (v << 7) | (c & 0x7F)
        if not c & 0x80:
            out.append(v)
            v = 0
    return '.'.join(map(str, out))


# ------------------------------------------------------------------ mDNS
def mdns_sample():
    """gói trả lời mDNS mẫu: dịch vụ máy in + TXT + SRV + A (nén tên)"""
    p = Packer(struct.pack('>HHHHHH', 0, 0x8400, 0, 3, 0, 3))
    p.rr('_services._dns-sd._udp.local', 12, 4500, nm('_ipp._tcp.local'))
    p.rr('_services._dns-sd._udp.local', 12, 4500, nm('_http._tcp.local'))
    p.rr('_ipp._tcp.local', 12, 4500, nm('Demo Printer._ipp._tcp.local'))
    p.rr('Demo Printer._ipp._tcp.local', 33, 120, lambda q: (q.buf.extend(struct.pack('>HHH', 0, 0, 631)),
                                                            q.name('demo-printer.local')), cls=0x8001)
    p.rr('Demo Printer._ipp._tcp.local', 16, 4500, txt('txtvers=1', 'ty=Demo LaserJet 400', 'usb_MFG=Demo',
                                                      'usb_MDL=LaserJet 400', 'note='), cls=0x8001)
    p.rr('demo-printer.local', 1, 120, raw(socket.inet_aton('192.0.2.20')), cls=0x8001)
    return bytes(p.buf)


def mdns():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind((HOST, 5353))
    while True:
        data, addr = s.recvfrom(4096)
        try:
            qid = struct.unpack('>H', data[:2])[0]
            q, qt, qraw = parse_q(data)
            if not q.endswith('.in-addr.arpa') or qt != 12:
                continue
            # legacy unicast: trả lời về đúng cổng nguồn, giữ ID và nhắc lại câu hỏi
            p = Packer(struct.pack('>HHHHHH', qid, 0x8400, 1, 1, 0, 0))
            p.name(q)
            p.buf += struct.pack('>HH', 12, 1)
            p.rr(q, 12, 10, nm('demo-printer.local'))
            s.sendto(bytes(p.buf), addr)
        except Exception as e:  # noqa
            print('mdns:', e, file=sys.stderr)


# ------------------------------------------------------------------ HTTP (UPnP)
DESC = '''<?xml version="1.0"?>
<root xmlns="urn:schemas-upnp-org:device-1-0"><specVersion><major>1</major></specVersion>
<device><deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
<friendlyName>Demo TV &amp; Speaker</friendlyName><manufacturer>Demo Corp</manufacturer>
<modelName>DemoCast</modelName><modelNumber>DC-100</modelNumber>
<serviceList><service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType></service></serviceList>
</device></root>'''


class H(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa
        if self.path != '/desc.xml':
            self.send_error(404)
            return
        b = DESC.encode()
        self.send_response(200)
        self.send_header('Content-Type', 'text/xml')
        self.send_header('Content-Length', str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def log_message(self, *a):
        pass


def http():
    HTTPServer((HOST, 18080), H).serve_forever()


if __name__ == '__main__':
    if '--mdns-hex' in sys.argv:
        print(mdns_sample().hex())
        sys.exit(0)
    for f in (dns_udp, dns_tcp, snmp, mdns, http):
        threading.Thread(target=f, daemon=True).start()
    print('fake servers ready', flush=True)
    try:
        threading.Event().wait()
    except KeyboardInterrupt:
        pass
