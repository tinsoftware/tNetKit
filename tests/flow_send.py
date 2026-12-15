#!/usr/bin/env python3
"""Gửi gói NetFlow v9 / IPFIX / sFlow v5 mẫu tới máy nhận tNetKit (thử nghiệm, chỉ 127.0.0.1).

  python3 tests/flow_send.py <cổng NetFlow> <cổng sFlow>

v9: 1 template (id 256) + 2 bản ghi · IPFIX: template 300 + 1 bản ghi (có trường riêng của hãng) ·
sFlow: 1 flow sample, tỉ lệ lấy mẫu 100, gói Ethernet/IPv4/TCP 1500 byte.
"""
import socket
import struct
import sys
import time

NF, SF = int(sys.argv[1]), int(sys.argv[2])
ip = lambda s: socket.inet_aton(s)
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

# ---- NetFlow v9
fields = [(8, 4), (12, 4), (7, 2), (11, 2), (4, 1), (1, 4), (2, 4)]
tpl = struct.pack('>HH', 256, len(fields)) + b''.join(struct.pack('>HH', t, l) for t, l in fields)
tset = struct.pack('>HH', 0, 4 + len(tpl)) + tpl
def rec(s, d, sp, dp, pr, b, p):
    return ip(s) + ip(d) + struct.pack('>HHBII', sp, dp, pr, b, p)
data = rec('192.168.1.50', '198.51.100.20', 50000, 443, 6, 3000000, 2100) + \
       rec('192.168.1.51', '192.168.1.10', 50001, 445, 6, 1000000, 800)
pad = (4 - (len(data) + 4) % 4) % 4
dset = struct.pack('>HH', 256, 4 + len(data) + pad) + data + b'\0' * pad
hdr = struct.pack('>HHIIII', 9, 3, 1000, int(time.time()), 1, 7)
sock.sendto(hdr + tset + dset, ('127.0.0.1', NF))

# ---- IPFIX (từ cổng nguồn khác nhưng cùng IP → cùng thiết bị gửi)
f2 = [(8, 4), (12, 4), (4, 1), (7, 2), (11, 2), (85, 8)]
tpl = struct.pack('>HH', 300, len(f2) + 1) + b''.join(struct.pack('>HH', t, l) for t, l in f2) + \
      struct.pack('>HHI', 0x8000 | 12, 2, 9999)          # trường hãng (enterprise) 2 byte
tset = struct.pack('>HH', 2, 4 + len(tpl)) + tpl
data = ip('192.168.1.52') + ip('203.0.113.99') + struct.pack('>BHHQ', 17, 40000, 3478, 7000000) + b'\x01\x02'
dset = struct.pack('>HH', 300, 4 + len(data)) + data
body = tset + dset
hdr = struct.pack('>HHIII', 10, 16 + len(body), int(time.time()), 1, 1)
sock.sendto(hdr + body, ('127.0.0.1', NF))

# ---- sFlow v5
eth = b'\x02' * 6 + b'\x04' * 6 + b'\x08\x00'
iph = bytes([0x45, 0, 0x05, 0xdc, 0, 0, 0, 0, 64, 6, 0, 0]) + ip('192.168.1.53') + ip('192.0.2.80')
tcp = struct.pack('>HH', 51515, 80) + b'\0' * 16
hdrbytes = eth + iph + tcp
raw = struct.pack('>IIII', 1, 1500, 4, len(hdrbytes)) + hdrbytes
raw += b'\0' * ((4 - len(raw) % 4) % 4)
record = struct.pack('>II', 1, len(raw)) + raw
sample = struct.pack('>IIIIIIII', 1, 1, 100, 1000, 0, 1, 2, 1) + record
samples = struct.pack('>II', 1, len(sample)) + sample
dg = struct.pack('>II', 5, 1) + ip('127.0.0.1') + struct.pack('>IIII', 0, 1, 1000, 1) + samples
sock.sendto(dg, ('127.0.0.1', SF))
print('sent v9 + ipfix + sflow')
