#!/usr/bin/env python3
"""tNetKit – máy chủ giả cho kiểm thử (chỉ 127.0.0.1, không gọi mạng ngoài):
  • đo tốc độ kiểu speed.cloudflare.com: GET /__down?bytes=N (trả N byte, giới hạn --rate Mb/s mỗi kết nối) · POST /__up (đọc hết thân)
  • NVD CVE API 2.0 giả: GET /rest/json/cves/2.0?virtualMatchString=… → nội dung --nvd <tệp> (403 nếu --key mà thiếu / sai tiêu đề apiKey)
  • CISA KEV giả: GET /kev.json → nội dung --kev <tệp>
Dùng: python3 tests/inet_fake.py --port 18091 [--rate 40] [--nvd tests/data/nvd_sample.json] [--kev tests/data/kev_sample.json] [--key K]
"""
import argparse, time, threading
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs

ap = argparse.ArgumentParser()
ap.add_argument('--port', type=int, default=18091)
ap.add_argument('--rate', type=float, default=40.0, help='Mb/s mỗi kết nối')
ap.add_argument('--nvd'); ap.add_argument('--kev'); ap.add_argument('--key')
ap.add_argument('--log', help='ghi đường dẫn yêu cầu (không ghi khoá)')
A = ap.parse_args()
lock = threading.Lock()

def log(s):
    if A.log:
        with lock, open(A.log, 'a') as f:
            f.write(s + '\n')

class H(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass

    def send_body(self, code, body, ctype='application/json'):
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        u = urlparse(self.path); q = parse_qs(u.query, keep_blank_values=True)
        log('GET ' + u.path + ('?' + u.query if u.query else '') + (' apikey' if self.headers.get('apiKey') else ''))
        if u.path == '/__down':
            n = int(q.get('bytes', ['0'])[0])
            self.send_response(200)
            self.send_header('Content-Type', 'application/octet-stream')
            self.send_header('Content-Length', str(n))
            self.end_headers()
            chunk = b'\0' * 16384; bps = A.rate * 1e6 / 8; t0 = time.time(); sent = 0
            try:
                while sent < n:
                    k = min(len(chunk), n - sent)
                    self.wfile.write(chunk[:k]); sent += k
                    ahead = sent / bps - (time.time() - t0)
                    if ahead > 0: time.sleep(ahead)
            except (BrokenPipeError, ConnectionResetError):
                pass
        elif u.path == '/rest/json/cves/2.0':
            if A.key and self.headers.get('apiKey') != A.key:
                return self.send_body(403, b'{"message":"forbidden"}')
            if 'virtualMatchString' not in q:
                return self.send_body(404, b'{"message":"missing"}')
            self.send_body(200, open(A.nvd, 'rb').read() if A.nvd else b'{"totalResults":0,"vulnerabilities":[]}')
        elif u.path == '/kev.json' and A.kev:
            self.send_body(200, open(A.kev, 'rb').read())
        else:
            self.send_body(404, b'{}')

    def do_POST(self):
        u = urlparse(self.path)
        n = int(self.headers.get('Content-Length', '0'))
        bps = A.rate * 1e6 / 8; t0 = time.time(); got = 0
        while got < n:
            b = self.rfile.read(min(65536, n - got))
            if not b: break
            got += len(b)
            ahead = got / bps - (time.time() - t0)
            if ahead > 0: time.sleep(ahead)
        try:
            self.send_body(200 if u.path == '/__up' else 404, b'ok', 'text/plain')
        except (BrokenPipeError, ConnectionResetError):
            pass   # curl dừng đo đúng giờ – đóng kết nối giữa chừng là bình thường

ThreadingHTTPServer(('127.0.0.1', A.port), H).serve_forever()
