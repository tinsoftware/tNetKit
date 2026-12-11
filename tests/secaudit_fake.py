#!/usr/bin/env python3
"""tNetKit – dịch vụ giả cho tests/secaudit.sh (chỉ 127.0.0.x, dữ liệu mẫu).

127.0.0.2 = máy "nhiều vấn đề": Redis +PONG, VNC không mật khẩu, SMB1, Docker API, Elasticsearch, Telnet, FTP vsFTPd 2.3.4,
            SSH OpenSSH 7.2, web 8080 Apache/2.2 (chỉ HTTP), Memcached, MongoDB.
127.0.0.4 = máy "đã khoá": Redis -NOAUTH, VNC có mật khẩu, 445 đóng kết nối ngay (không SMB1), RDP.
(TLS trên 127.0.0.3 / 127.0.0.4:443 do openssl s_server lo.)
"""
import socket
import socketserver
import struct
import sys
import threading


def http(body, ctype='application/json', server='fake'):
    b = body.encode()
    return (f'HTTP/1.1 200 OK\r\nServer: {server}\r\nContent-Type: {ctype}\r\nContent-Length: {len(b)}\r\n'
            f'Connection: close\r\n\r\n').encode() + b


def smb1_reply():
    hdr = b'\xffSMB' + b'\x72' + b'\x00' * 4 + b'\x98' + b'\x01\xc8' + b'\x00' * 2 + b'\x00' * 8 + b'\x00' * 2 + \
        b'\x00\x00' + b'\xff\xfe' + b'\x00\x00' + b'\x00\x00'
    words = b'\x11' + struct.pack('<H', 0) + b'\x00' * 32 + b'\x00\x00'
    smb = hdr + words
    return b'\x00' + struct.pack('>I', len(smb))[1:] + smb


def recv_some(c, n=4096, t=2.0):
    c.settimeout(t)
    try:
        return c.recv(n)
    except Exception:
        return b''


def h_redis_open(c):
    if recv_some(c).startswith(b'PING'):
        c.sendall(b'+PONG\r\n')


def h_redis_auth(c):
    recv_some(c)
    c.sendall(b'-NOAUTH Authentication required.\r\n')


def h_vnc(types):
    def h(c):
        c.sendall(b'RFB 003.008\n')
        if recv_some(c, 12).startswith(b'RFB '):
            c.sendall(bytes([len(types)] + types))
            recv_some(c, 1, 1.0)   # khách tNetKit không chọn kiểu nào – chỉ đóng
    return h


def h_smb1(c):
    if recv_some(c)[4:8] == b'\xffSMB':
        c.sendall(smb1_reply())


def h_close(c):
    pass


def h_docker(c):
    if b'GET /version' in recv_some(c):
        c.sendall(http('{"Version":"24.0.7","ApiVersion":"1.43","Os":"linux"}'))


def h_elastic(c):
    recv_some(c)
    c.sendall(http('{"name":"node-1","cluster_name":"lab-es","version":{"number":"7.10.2"},'
                   '"tagline":"You Know, for Search"}'))


def h_telnet(c):
    c.sendall(b'\xff\xfd\x18\xff\xfd\x20\xff\xfd\x23')
    recv_some(c, 64, 1.0)


def h_ftp(c):
    c.sendall(b'220 (vsFTPd 2.3.4)\r\n')
    recv_some(c, 64, 1.0)


def h_ssh(c):
    c.sendall(b'SSH-2.0-OpenSSH_7.2p2 Ubuntu-4ubuntu2.10\r\n')
    recv_some(c, 64, 1.0)


def h_web_old(c):
    recv_some(c)
    c.sendall(b'HTTP/1.1 200 OK\r\nServer: Apache/2.2.15 (CentOS)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')


def h_memcached(c):
    if recv_some(c).startswith(b'version'):
        c.sendall(b'VERSION 1.6.9\r\n')


def h_accept(c):
    recv_some(c, 64, 1.0)


SERVICES = [
    ('127.0.0.2', 6379, h_redis_open), ('127.0.0.2', 5900, h_vnc([1, 2])), ('127.0.0.2', 445, h_smb1),
    ('127.0.0.2', 2375, h_docker), ('127.0.0.2', 9200, h_elastic), ('127.0.0.2', 23, h_telnet),
    ('127.0.0.2', 21, h_ftp), ('127.0.0.2', 22, h_ssh), ('127.0.0.2', 8080, h_web_old),
    ('127.0.0.2', 11211, h_memcached), ('127.0.0.2', 27017, h_accept),
    ('127.0.0.4', 6379, h_redis_auth), ('127.0.0.4', 5900, h_vnc([2])), ('127.0.0.4', 445, h_close),
    ('127.0.0.4', 3389, h_accept),
]


class Srv(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def serve(ip, port, fn):
    class H(socketserver.BaseRequestHandler):
        def handle(self):
            try:
                fn(self.request)
            except Exception:
                pass
    try:
        Srv((ip, port), H).serve_forever()
    except OSError as e:
        print(f'không mở được {ip}:{port}: {e}', file=sys.stderr, flush=True)


for ip, port, fn in SERVICES:
    threading.Thread(target=serve, args=(ip, port, fn), daemon=True).start()
print('ready', flush=True)
threading.Event().wait()
