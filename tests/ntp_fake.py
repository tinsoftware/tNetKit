#!/usr/bin/env python3
"""tNetKit – máy chủ NTP giả cho kiểm thử (RFC 5905, chỉ trả lời gói client mode 3), chỉ nghe trên 127.0.0.x.

  python3 tests/ntp_fake.py <cổng> [lệch_giây] [stratum] [leap] [địa_chỉ]

VD  python3 tests/ntp_fake.py 11123 0.25 2 0          (lệch +0,25 s, stratum 2)
    python3 tests/ntp_fake.py 11124 400 3 0 127.0.0.2 (lệch 400 s – vượt ngưỡng Kerberos 5 phút)
    python3 tests/ntp_fake.py 11125 0 16 3            (chưa đồng bộ)
"""
import socket
import struct
import sys
import time

NTP_DELTA = 2208988800


def ts(v):
    v += NTP_DELTA
    sec = int(v)
    return struct.pack('!II', sec & 0xFFFFFFFF, int((v - sec) * 2 ** 32) & 0xFFFFFFFF)


def main():
    port = int(sys.argv[1])
    off = float(sys.argv[2]) if len(sys.argv) > 2 else 0.0
    stratum = int(sys.argv[3]) if len(sys.argv) > 3 else 2
    leap = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    addr = sys.argv[5] if len(sys.argv) > 5 else '127.0.0.1'
    if not addr.startswith('127.'):
        sys.exit('chỉ nghe trên 127.0.0.x')
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind((addr, port))
    while True:
        data, peer = s.recvfrom(1024)
        t2 = time.time() + off
        if len(data) < 48 or (data[0] & 7) != 3:
            continue
        vn = (data[0] >> 3) & 7
        refid = b'GPS\x00' if stratum == 1 else (b'INIT' if stratum >= 16 else socket.inet_aton('192.0.2.1'))
        hdr = struct.pack('!BBbb', (leap << 6) | (vn << 3) | 4, stratum, 6, -20)
        root = struct.pack('!II', int(0.0123 * 65536), int((15.9 if stratum >= 16 else 0.02) * 65536))
        pkt = hdr + root + refid + ts(t2 - 30) + data[40:48] + ts(t2) + ts(time.time() + off)
        s.sendto(pkt, peer)


if __name__ == '__main__':
    main()
