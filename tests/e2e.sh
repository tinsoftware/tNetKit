#!/usr/bin/env bash
# tNetKit – chạy thử bản dòng lệnh trên máy cục bộ (không cần mạng ngoài, không cần quyền quản trị):
# dựng 2 dịch vụ giả trên 127.0.0.1 (web 18080, "SSH" 12222) → quét dải 127.0.0.1-3 → quét cổng có banner →
# xuất HTML / CSV / JSON → quét lần 2 so sánh → chặn địa chỉ công cộng (mã thoát 3) → subnet, MAC, Wake-on-LAN →
# cảnh báo qua webhook giả · giám sát · nhập/xuất kho CSV · máy chủ MCP · bảng điều khiển web · tiêu đề HTTP · kiểm tra an toàn.
# + kiểm tra email tên miền (DNS giả tests/dns_fake.py) · lệch giờ & NTP (máy chủ NTP giả tests/ntp_fake.py).
# Chạy sau khi build: fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/cli -FEbin tnkcli.lpr
set -uo pipefail
cd "$(dirname "$0")/.."
CLI=${CLI:-./bin/tnkcli}
T=$(mktemp -d)
export TNK_DATA=$T/data
fail=0
ok() { echo "  ✓ $1"; }
bad() { echo "  ✗ $1"; fail=1; }
check() { if grep -q -- "$2" "$3"; then ok "$1"; else bad "$1 (thiếu: $2)"; sed 's/^/      /' "$3" | head -20; fi; }

python3 -m http.server 18080 --bind 127.0.0.1 --directory "$T" >/dev/null 2>&1 &
P1=$!
python3 - <<'PY' &
import socket, threading
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', 12222)); s.listen(16)
while True:
    c, _ = s.accept(); c.sendall(b'SSH-2.0-OpenSSH_9.6 tnk-test\r\n'); c.close()
PY
P2=$!
trap 'kill $P1 $P2 2>/dev/null; rm -rf "$T"' EXIT
sleep 1

echo "== phiên bản, card mạng"
$CLI --version > $T/o.txt; check "--version" "tNetKit" $T/o.txt
$CLI --ifaces > $T/o.txt; check "--ifaces" "IPv4\|127.0.0.1\|/" $T/o.txt
TNK_DEMO=1 $CLI --ifaces > $T/o.txt; check "mạng của máy này (@local)" "(@local): 192.168.1.0/24" $T/o.txt
check "máy chủ DNS đang dùng" "192.168.1.1, 8.8.8.8" $T/o.txt

echo "== quét dải"
$CLI --scan 127.0.0.1-3 --port-list 18080,12222 --banners --html $T/r.html --csv $T/r.csv --json $T/r.json > $T/o.txt
rc=$?; [ $rc -eq 0 ] && ok "mã thoát 0" || bad "mã thoát $rc"
check "tìm thấy 127.0.0.1" "127.0.0.1" $T/o.txt
check "cổng web 18080" "18080" $T/o.txt
check "báo cáo HTML" "tNetKit" $T/r.html
check "CSV có dòng 127.0.0.1" "127.0.0.1" $T/r.csv
check "JSON" '"ports"' $T/r.json
[ -n "$(ls $TNK_DATA/history/*.json 2>/dev/null)" ] && ok "lưu lịch sử" || bad "không có history/*.json"
check "nhật ký kiểm toán" "scan" $TNK_DATA/audit.log
$CLI --scan 127.0.0.1 --no-trace --no-save > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--no-trace (không dò đường)" || bad "--no-trace mã thoát $rc"
$CLI --net-structure --json > $T/o.txt
check "--net-structure" '"situations"' $T/o.txt
$CLI --net-structure > $T/o.txt && [ -s $T/o.txt ] && ok "--net-structure (chữ)" || bad "--net-structure (chữ) rỗng"
cat > $TNK_DATA/networks.json <<'J'
{"nets":[{"cidr":"10.20.0.0/24","name":"Tru so","kind":"vpnsite","via":"127.0.0.1"},{"cidr":"bad"}],
 "roles":[{"ip":"127.0.0.1","role":"vpn"},{"ip":"x","role":"edge"}]}
J
$CLI --net-structure --json > $T/o.txt
check "--net-structure đọc networks.json" '"Tru so"' $T/o.txt
check "--net-structure có tình huống thiết lập" '"manual"' $T/o.txt
rm -f $TNK_DATA/networks.json

echo "== tKit Link (ứng dụng liên kết)"
export TKIT_APPS_INI=$T/apps.ini
$CLI --capabilities > $T/o.txt
check "--capabilities" '"tnk"' $T/o.txt
check "--capabilities có page" 'page' $T/o.txt
check "tự đăng ký vào apps.ini" '\[tNetKit\]' $T/apps.ini
$CLI --find-app tfa > $T/o.txt; rc=$?
[ $rc -le 1 ] && [ -s $T/o.txt ] && ok "--find-app tfa (mã $rc)" || bad "--find-app tfa mã $rc"
$CLI --find-app khong-co > /dev/null; rc=$?
[ $rc -eq 2 ] && ok "--find-app sai khoá → mã 2" || bad "--find-app sai khoá mã $rc"
unset TKIT_APPS_INI

echo "== quét cổng + banner"
$CLI --ports 127.0.0.1 --port-list 12222,18080,1 --banners > $T/o.txt
check "banner SSH" "OpenSSH_9.6" $T/o.txt
check "cổng 18080" "18080/tcp" $T/o.txt

echo "== quét lần 2 → so sánh"
kill $P1 2>/dev/null; sleep 0.5
$CLI --scan 127.0.0.1-3 --port-list 18080,12222 > $T/o.txt
$CLI --diff > $T/o.txt; check "--diff thấy đổi cổng" "18080" $T/o.txt
$CLI --history > $T/o.txt; check "--history" "127.0.0.1-3" $T/o.txt
$CLI --inventory > $T/o.txt; check "--inventory" "127.0.0.1" $T/o.txt

echo "== phạm vi"
$CLI --scan 8.8.8.8 --no-save > $T/o.txt; rc=$?
[ $rc -eq 3 ] && ok "địa chỉ công cộng bị chặn (mã 3)" || bad "địa chỉ công cộng: mã thoát $rc (cần 3)"

echo "== công cụ"
$CLI --subnet 192.168.10.77/22 > $T/o.txt; check "subnet" "192.168.11.255" $T/o.txt
$CLI --vendor B8:27:EB:00:00:01 > $T/o.txt; check "nhà sản xuất" "Raspberry" $T/o.txt
$CLI --vendor DA:A1:19:00:00:01 > $T/o.txt; check "MAC ngẫu nhiên" "ngẫu nhiên\|Random" $T/o.txt
$CLI --wol AA:BB:CC:DD:EE:FF --bcast 127.255.255.255 > $T/o.txt; check "Wake-on-LAN" "AA:BB:CC:DD:EE:FF" $T/o.txt
$CLI --ping 127.0.0.1 -n 2 > $T/o.txt; check "ping" "127.0.0.1" $T/o.txt

echo "== cảnh báo (webhook giả trên 127.0.0.1:18090)"
python3 - "$T/hook.txt" <<'PY' &
import sys, http.server
out = sys.argv[1]
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get('Content-Length', 0)); open(out, 'ab').write(self.rfile.read(n) + b'\n')
        self.send_response(200); self.end_headers(); self.wfile.write(b'ok')
    def log_message(self, *a): pass
http.server.HTTPServer(('127.0.0.1', 18090), H).serve_forever()
PY
P3=$!
trap 'kill $P1 $P2 $P3 2>/dev/null; rm -rf "$T"' EXIT
sleep 0.5
python3 - "$TNK_DATA/settings.json" <<'PY'
import json, sys
f = sys.argv[1]; d = json.load(open(f, encoding='utf-8'))
d['webhook'] = 'http://127.0.0.1:18090/hook'; d['alertPorts'] = True
json.dump(d, open(f, 'w', encoding='utf-8'))
PY
export NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost
$CLI --test-alert webhook > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--test-alert webhook" || { bad "--test-alert webhook (mã $rc)"; cat $T/o.txt; }
python3 -m http.server 18080 --bind 127.0.0.1 --directory "$T" >/dev/null 2>&1 &
P1=$!
sleep 0.5
$CLI --scan 127.0.0.1-3 --port-list 18080,12222 --alert --topology $T/map.html > $T/o.txt
check "cảnh báo đổi cổng" "18080" $T/o.txt
sleep 0.5
check "webhook nhận JSON cảnh báo" '"alerts"' $T/hook.txt
check "nhật ký cảnh báo" "127.0.0" $TNK_DATA/alerts.log
$CLI --alerts > $T/o.txt; check "--alerts" "127.0.0" $T/o.txt
check "sơ đồ mạng" "<svg" $T/map.html

echo "== giám sát"
$CLI --monitor add 127.0.0.1:18080 --name web > $T/o.txt; check "--monitor add" "" $T/o.txt
$CLI --monitor add http://127.0.0.1:18080/ --name http > /dev/null
$CLI --monitor check > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--monitor check (cả 2 hoạt động)" || { bad "--monitor check mã $rc"; cat $T/o.txt; }
$CLI --monitor add 127.0.0.1:1 --name chet > /dev/null
$CLI --monitor check > $T/o.txt; rc=$?
[ $rc -eq 1 ] && ok "--monitor check báo mất kết nối (mã 1)" || bad "--monitor check mã $rc (cần 1)"
ID=$(grep -o '^[0-9a-f]\{8,\}' $T/o.txt | tail -1)
$CLI --monitor del "$ID" > /dev/null; $CLI --monitor list > $T/o.txt
grep -q "chet" $T/o.txt && bad "--monitor del" || ok "--monitor del"

echo "== kho thiết bị CSV"
$CLI --export-inventory $T/inv.csv > /dev/null
python3 - "$T/inv.csv" <<'PY'
import sys
f = sys.argv[1]; L = open(f, encoding='utf-8-sig').read().splitlines()
c = L[1].split(','); c[5] = 'May chu thu'; c[8] = '1'; L[1] = ','.join(c)
open(f, 'w', encoding='utf-8').write('\n'.join(L) + '\n')
PY
$CLI --import-inventory $T/inv.csv > $T/o.txt; check "--import-inventory (1 cập nhật)" "0 thêm mới, 1 cập nhật\|0 added, 1 updated" $T/o.txt
$CLI --inventory > $T/o.txt; check "tên nhập từ CSV" "May chu thu" $T/o.txt

echo "== máy chủ MCP"
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_last_scan","arguments":{}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"port_scan","arguments":{"host":"8.8.8.8"}}}' | $CLI --mcp > $T/o.txt 2>/dev/null
check "MCP initialize" '"protocolVersion"' $T/o.txt
check "MCP tools/list" '"security_audit"' $T/o.txt
check "MCP get_last_scan" '127.0.0.1' $T/o.txt
python3 -c "import json,sys;r=[json.loads(l) for l in open(sys.argv[1])];x=[o for o in r if o.get('id')==4][0];sys.exit(0 if x['result'].get('isError') else 1)" $T/o.txt \
  && ok "MCP chặn quét ngoài phạm vi" || bad "MCP port_scan 8.8.8.8 không bị chặn"

echo "== bảng điều khiển web"
$CLI --serve --port 18765 > /dev/null 2>&1 &
P4=$!
sleep 1.5
curl -s --noproxy '*' http://127.0.0.1:18765/api/devices > $T/o.txt; check "/api/devices" "127.0.0.1" $T/o.txt
code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:18765/)
[ "$code" = 405 ] && ok "chỉ đọc (POST → 405)" || bad "POST trả $code"
code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' -H 'Host: evil.example:18765' http://127.0.0.1:18765/api/devices)
[ "$code" = 403 ] && ok "chặn Host lạ khi chỉ nghe 127.0.0.1 – DNS rebinding (403)" || bad "Host lạ trả $code"
kill $P4 2>/dev/null
$CLI --serve --port 18766 --bind 127.0.0.2 > /dev/null 2>&1 &
P4=$!
sleep 1.5
code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' http://127.0.0.2:18766/)
[ "$code" = 401 ] && ok "mở ra mạng cần mã truy cập (401)" || bad "không mã truy cập trả $code"
code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' "http://127.0.0.2:18766/?token=$($CLI --serve-token)")
[ "$code" = 200 ] && ok "đúng mã truy cập (200)" || bad "đúng mã trả $code"
kill $P4 2>/dev/null

echo "== công cụ chẩn đoán"
$CLI --http http://127.0.0.1:18080/ > $T/o.txt; check "--http" "200" $T/o.txt
$CLI --audit > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--audit chạy" || bad "--audit mã $rc"

echo "== nhật ký thiết bị (syslog / SNMP trap)"
$CLI --logserver --syslog-port 15514 --trap-port 15162 > $T/ls.txt 2>&1 &
P5=$!
sleep 1
$CLI --send-syslog 127.0.0.1:15514 --msg "%LINK-3-UPDOWN: Interface Gi0/2, changed state to down" > /dev/null
$CLI --send-syslog 127.0.0.1:15514 --tcp --msg "e2e tcp framed" > /dev/null
$CLI --send-trap 127.0.0.1:15162 --msg "e2e trap" > /dev/null
printf '<34>Oct 11 22:14:15 sw1 sshd[22]: Failed password for admin from 10.0.0.9\n' > $T/sl.txt
python3 -c "import socket,sys;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.sendto(open(sys.argv[1],'rb').read(),('127.0.0.1',15514))" $T/sl.txt
if command -v snmptrap > /dev/null; then
  snmptrap -v 1 -c public 127.0.0.1:15162 1.3.6.1.4.1.8072.2.3 10.0.0.1 2 0 '' 1.3.6.1.2.1.2.2.1.1.3 i 3 2>/dev/null
  snmpinform -v 2c -c public -t 2 -r 0 127.0.0.1:15162 '' 1.3.6.1.6.3.1.1.5.1 > /dev/null 2>&1 && ok "inform v2c được xác nhận" || bad "inform v2c không được xác nhận"
fi
sleep 1.5
kill -INT $P5 2>/dev/null; sleep 0.5
check "nhận syslog UDP + quy tắc linkdown" "\[linkdown\] syslog" $T/ls.txt
check "nhận syslog TCP (đếm octet)" "e2e tcp framed" $T/ls.txt
check "RFC 3164 + quy tắc authfail" "\[authfail\]" $T/ls.txt
check "nhận SNMP trap v2c" "tNetKitMessage.0=e2e trap" $T/ls.txt
command -v snmptrap > /dev/null && check "nhận SNMP trap v1 (linkDown)" "trap v1  linkDown" $T/ls.txt
$CLI --logs 20 --grep linkdown > $T/o.txt; check "--logs đọc lại tệp" "Gi0/2" $T/o.txt
$CLI --send-trap 8.8.8.8 > /dev/null; rc=$?
[ $rc -eq 3 ] && ok "--send-trap ngoài phạm vi bị chặn (3)" || bad "--send-trap 8.8.8.8 mã $rc"
check "nhật ký kiểm toán log-server" "log-server" $TNK_DATA/audit.log

echo "== tra MAC"
printf '  192.168.1.1   b8-27-eb-12-34-56   dynamic\n  192.168.1.9   02:42:ac:11:00:02\n' > $T/arp.txt
$CLI --mac-info "$(cat $T/arp.txt)" > $T/o.txt
check "--mac-info tách MAC từ bảng arp" "B8:27:EB:12:34:56" $T/o.txt
check "--mac-info tra hãng" "Raspberry Pi" $T/o.txt
check "--mac-info nhận MAC Docker" "02:42:AC:11:00:02" $T/o.txt
$CLI --mac-info "192.168.1.1 abc" > /dev/null; rc=$?
[ $rc -eq 2 ] && ok "--mac-info không có MAC (2)" || bad "--mac-info không có MAC trả $rc"

echo "== máy trạm (agent kiểm kê)"
TOK=$($CLI --inv-token | tail -1)
[ ${#TOK} -ge 32 ] && ok "--inv-token tạo mã đăng ký" || bad "--inv-token: '$TOK'"
$CLI --collector --port 18770 > $T/col.txt 2>&1 &
P6=$!
sleep 1
curl -s --noproxy '*' http://127.0.0.1:18770/api/inv/ping > $T/o.txt; check "máy nhận trả lời ping" '"ok":true' $T/o.txt
$CLI --inv-collect --json > $T/inv.json; check "--inv-collect --json" '"kind" : "tnk-inventory"' $T/inv.json
TKIT_SMART_DEMO=1 $CLI --inv-collect --json > $T/inv2.json; check "--inv-collect có S.M.A.R.T. (dữ liệu mẫu)" "ST2000DM008" $T/inv2.json
TKIT_SMART_DEMO=1 $CLI --inv-push --server 127.0.0.1:18770 --token "$TOK" --site E2E > /dev/null; rc=$?
[ $rc -eq 0 ] && ok "--inv-push đúng mã (0)" || bad "--inv-push đúng mã trả $rc"
$CLI --inv-push --server 127.0.0.1:18770 --token sai-ma-dang-ky-e2e-0000000000 > /dev/null; rc=$?
[ $rc -eq 1 ] && ok "--inv-push sai mã bị từ chối (1)" || bad "--inv-push sai mã trả $rc"
code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' -X POST --data '{"kind":"tnk-inv-envelope"}' http://127.0.0.1:18770/api/inv/report)
[ "$code" = 400 ] && ok "gói sai định dạng bị từ chối (400)" || bad "gói giả trả $code"
sleep 0.5
kill -INT $P6 2>/dev/null; sleep 0.5
check "máy nhận ghi lần từ chối" "HTTP 401" $T/col.txt
$CLI --endpoints --json > $T/o.txt; check "--endpoints có máy vừa gửi (chi nhánh E2E)" '"site" : "E2E"' $T/o.txt
ID=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))[0]['id'])" $T/o.txt 2>/dev/null)
$CLI --endpoint "$ID" --json > $T/o.txt; check "--endpoint đọc báo cáo đầy đủ" '"software"' $T/o.txt
check "--endpoint có S.M.A.R.T." '"smart"' $T/o.txt
$CLI --endpoints > $T/o.txt; check "máy nhận báo ổ cứng cần chú ý (S.M.A.R.T.)" "ST2000DM008" $T/o.txt
$CLI --endpoint-changes 5 > $T/o.txt; [ -s $T/o.txt ] && ok "--endpoint-changes" || bad "--endpoint-changes rỗng"
$CLI --inv-kit $T/kit --server 192.168.1.10 --token "$TOK" --site HQ > /dev/null
for f in install-agent.ps1 tnetkit-agent.wxs gpo/tNetKit.admx gpo/vi-VN/tNetKit.adml linux/tnetkit-agent.service agent.json; do
  [ -s "$T/kit/$f" ] || bad "--inv-kit thiếu $f"
done
[ -s "$T/kit/agent.json" ] && ok "--inv-kit tạo bộ triển khai"
if command -v xmllint > /dev/null; then
  xmllint --noout $T/kit/gpo/tNetKit.admx $T/kit/gpo/en-US/tNetKit.adml $T/kit/gpo/vi-VN/tNetKit.adml $T/kit/tnetkit-agent.wxs 2>/dev/null &&
    ok "ADMX / ADML / WXS là XML hợp lệ" || bad "ADMX / ADML / WXS lỗi XML"
fi
if command -v wixl > /dev/null; then
  printf 'MZ' > $T/kit/tNetKit-agent.exe
  (cd $T/kit && wixl -a x64 -o tNetKit-agent.msi tnetkit-agent.wxs) > /dev/null 2>&1 && ok "wixl tạo MSI" || bad "wixl không tạo được MSI"
fi
check "nhật ký kiểm toán inv-collector" "inv-collector" $TNK_DATA/audit.log

echo "== Pro (dùng thử còn hạn / giả lập đã khoá TNK_PRO_TEST=locked)"
$CLI --license > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--license trong dùng thử (0)" || bad "--license dùng thử trả $rc"
check "--license liệt kê tính năng PRO" "webhook" $T/o.txt
L=$T/lock; mkdir -p $L/endpoints; cp $TNK_DATA/settings.json $L/
SRC=$(ls $TNK_DATA/endpoints/*.json | head -1)
for i in $(seq 1 10); do
  python3 -c "import json,sys;d=json.load(open(sys.argv[1]));d['id']='fake%02d'%int(sys.argv[2]);json.dump(d,open(sys.argv[3],'w'))" \
    "$SRC" $i "$L/endpoints/fake$(printf %02d $i).json"
done
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --license > /dev/null; rc=$?
[ $rc -eq 2 ] && ok "--license khi khoá (2)" || bad "--license khoá trả $rc"
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --serve --bind 0.0.0.0 > $T/o.txt; rc=$?
[ $rc -eq 4 ] && ok "--serve ra mạng cần Pro (4)" || bad "--serve --bind khoá trả $rc"
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --scan 127.0.0.1 --no-trace --no-save --clean --html $T/c.html > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--clean khi khoá: vẫn xuất (0)" || bad "--clean khi khoá trả $rc"
check "--clean khi khoá: báo cần PRO" "PRO" $T/o.txt
check "--clean khi khoá: báo cáo vẫn có tên tNetKit" "tNetKit" $T/c.html
$CLI --scan 127.0.0.1 --no-trace --no-save --clean --html $T/c.html > /dev/null
grep -q "tNetKit" $T/c.html && bad "báo cáo sạch vẫn có tên tNetKit" || ok "báo cáo sạch không ghi tên tNetKit"
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --test-alert webhook > $T/o.txt 2>&1
check "gửi cảnh báo ra ngoài cần Pro" "PRO" $T/o.txt
for i in 1 2 3 4 5; do TNK_PRO_TEST=locked TNK_DATA=$L $CLI --monitor add 127.0.0.$i > /dev/null; done
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --monitor add 127.0.0.9 > /dev/null; rc=$?
[ $rc -eq 4 ] && ok "giám sát mục thứ 6 cần Pro (4)" || bad "--monitor add mục thứ 6 trả $rc"
TNK_PRO_TEST=locked TNK_DATA=$L $CLI --collector --port 18771 > $T/col2.txt 2>&1 &
P7=$!
sleep 1
TNK_DATA=$L $CLI --inv-push --server 127.0.0.1:18771 --token "$TOK" > $T/o.txt 2>&1; rc=$?
[ $rc -eq 1 ] && ok "máy trạm thứ 11 bị từ chối khi khoá (1)" || bad "--inv-push máy thứ 11 trả $rc"
check "agent báo cần Pro" "Pro" $T/o.txt
kill -INT $P7 2>/dev/null; sleep 0.5
check "máy nhận ghi lần từ chối vì Pro" "PRO" $T/col2.txt

echo "== tích hợp tFolderAudit (thư mục chia sẻ máy trạm)"
TNK_DEMO=1 $CLI --shares > $T/o.txt
check "--shares liệt kê chia sẻ (dữ liệu mẫu)" 'SRV-FILE01.KeToan' $T/o.txt
TNK_DEMO=1 $CLI --shares --site BR-DN > $T/o.txt
check "--shares --site lọc chi nhánh" "^0 " $T/o.txt
TNK_DEMO=1 $CLI --shares --csv $T/shares.csv > /dev/null
check "--shares --csv cột đầu là UNC" 'Path;Host;Share;Local path' $T/shares.csv
check "--shares --csv có dòng chia sẻ" 'SRV-FILE01.Chung;SRV-FILE01;Chung;D:.Share.Chung;HQ' $T/shares.csv
TNK_DEMO=1 TNK_TFA=/khong-co $CLI --shares --tfa > $T/o.txt; rc=$?
[ $rc -eq 2 ] && ok "--shares --tfa khi chưa có tFolderAudit (2)" || bad "--shares --tfa trả $rc"
check "--shares --tfa chỉ trang tải" "tinsoftware.net/app/tfolderaudit" $T/o.txt

echo "== trợ lý AI: tự thêm tnetkit vào cấu hình (HOME giả – skill tkit-link mục 7a)"
H=$T/mcphome; mkdir -p $H/.config/Claude $H/.cursor $H/.codex
printf '{"preferences":{"z":1.25,"mcpServers":{"tnetkit":{}}}}\n{"mcpServers":{"x":{"command":"y"}}}\n' > $H/.config/Claude/claude_desktop_config.json
MH="env HOME=$H XDG_CONFIG_HOME= PATH=/usr/bin:/bin TNK_LANG=vi"
$MH $CLI --mcp-install all > $T/o.txt; rc=$?
[ $rc -eq 0 ] && ok "--mcp-install all (0)" || bad "--mcp-install all trả $rc"
python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert d['mcpServers']['tnetkit']['args']==['--mcp'] and 'x' in d['mcpServers'] and 'mcpServers' not in d['preferences'] and d['preferences']['z']==1.25, d" $H/.config/Claude/claude_desktop_config.json \
  && ok "Claude Desktop: gộp 2 khối, dời mcpServers ra gốc, giữ số thực" || bad "--mcp-install Claude Desktop sai"
ls $H/.config/Claude/ | grep -q 'bak-tnk-' && ok "sao lưu tệp cấu hình cũ" || bad "thiếu tệp .bak-tnk-"
python3 -c "import json,sys; assert 'tnetkit' in json.load(open(sys.argv[1]))['mcpServers']" $H/.cursor/mcp.json && grep -q '^\[mcp_servers.tnetkit\]' $H/.codex/config.toml \
  && ok "Cursor / Codex được thêm" || bad "--mcp-install Cursor / Codex sai"
$MH $CLI --mcp-clients > $T/o.txt
check "--mcp-clients báo đã thêm" "^claude-desktop .*đã thêm" $T/o.txt
$MH $CLI --mcp-uninstall cursor > /dev/null && ! grep -q tnetkit $H/.cursor/mcp.json && ok "--mcp-uninstall cursor gỡ sạch" || bad "--mcp-uninstall sai"
$MH $CLI --mcp-install khong-co > /dev/null; rc=$?
[ $rc -eq 2 ] && ok "--mcp-install tên lạ (2)" || bad "--mcp-install tên lạ trả $rc"

echo "== bộ công cụ hiện trường (mục 22–26)"
F=$T/field; mkdir -p $F
FC="env TNK_DATA=$F TNK_LANG=vi $CLI"
$FC --scan 127.0.0.1-3 --no-trace > /dev/null 2>&1
$FC --line-quality --duration 3 --lan 127.0.0.1 --isp 127.0.0.2 --internet 127.0.0.3 --report $T/lq.html > $T/o.txt 2>&1; rc=$?
[ $rc -eq 0 ] && ok "--line-quality 3 chặng (0)" || bad "--line-quality trả $rc"
check "--line-quality đo cả 3 chặng" "Internet .*127.0.0.3" $T/o.txt
check "--line-quality báo cáo HTML" "Ba chặng đo" $T/lq.html
ls $F/linequal/lq-*.json > /dev/null 2>&1 && ok "lưu linequal/lq-*.json" || bad "không lưu kết quả đo"
TNK_PRO_TEST=locked $FC --line-quality --duration 7200 > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "đo trên 1 giờ khi khoá Pro (4)" || bad "--line-quality dài hạn khi khoá trả $rc"
python3 tests/snmp_fake.py 16161 e2epub & PS=$!
sleep 0.5
$FC --switch-ports 127.0.0.1:16161 --community e2epub > $T/o.txt 2>&1
check "--switch-ports đọc cổng + MAC" "ge-0/0/2 .*access" $T/o.txt
check "--switch-ports nhận cổng nối lên qua LLDP" "LLDP: SW-CORE" $T/o.txt
$FC --switch-ports --mac 02:00:00:00:00:02 > $T/o.txt 2>&1
check "--switch-ports --mac tìm cổng" "ge-0/0/2" $T/o.txt
TNK_PRO_TEST=locked $FC --switch-ports --all > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--switch-ports --all khi khoá Pro (4)" || bad "--switch-ports --all khi khoá trả $rc"
kill $PS 2>/dev/null
$FC --switch-ports 127.0.0.1:16998 --community e2epub > $T/o.txt 2>&1
check "--switch-ports cổng 161 đóng ≠ im lặng" "UDP 161 đóng" $T/o.txt
python3 tests/snmp_fake.py 16173 e2ert router & PS=$!
sleep 0.5
$FC --switch-ports 127.0.0.1:16173 --community e2ert > $T/o.txt 2>&1
check "--switch-ports nhận router (bảng ARP)" "Router (127.0.0.1:16173)" $T/o.txt
check "--switch-ports router: MAC theo cổng LAN" "02:00:00:00:00:31" $T/o.txt
kill $PS 2>/dev/null
$FC --ip-plan 127.0.0.0/24 --dhcp 127.0.0.100-127.0.0.199 > /dev/null 2>&1
$FC --ip-plan 127.0.0.0/24 --reserve 127.0.0.50 --note "May in" > /dev/null 2>&1
$FC --ip-plan 127.0.0.0/24 > $T/o.txt 2>&1
check "--ip-plan đếm theo trạng thái" "Đang dùng 3 .*Giữ chỗ 1 .*Vùng cấp phát DHCP 100" $T/o.txt
check "--ip-plan giữ chỗ có ghi chú" "127.0.0.50  May in" $T/o.txt
grep -A1 "IP trống đề xuất" $T/o.txt | grep -q "127.0.0.4" && ok "--ip-plan đề xuất IP trống ngoài DHCP" || bad "--ip-plan không đề xuất 127.0.0.4"
TNK_PRO_TEST=locked $FC --ip-plan 10.9.0.0/24 > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--ip-plan mạng thứ 2 khi khoá Pro (4)" || bad "--ip-plan mạng thứ 2 khi khoá trả $rc"
TNK_DEMO=1 $FC --wifi > $T/o.txt 2>&1
check "--wifi (dữ liệu mẫu)" "đang kết nối: CongTy-WiFi" $T/o.txt
$FC --labels --out $T/lbl.html --ip 127.0.0.1 > $T/o.txt 2>&1
check "--labels nhãn thiết bị" "Đã ghi 1 nhãn" $T/o.txt
check "--labels có mã QR" "<svg" $T/lbl.html
$FC --labels --out $T/cab.html --cable R1-PP1 --range 1-3 --site T2 > /dev/null 2>&1
check "--labels --cable mã TIA-606" "T2-R1-PP1-03" $T/cab.html
TNK_PRO_TEST=locked $FC --labels --out $T/x.html --clean > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--labels --clean khi khoá Pro (4)" || bad "--labels --clean khi khoá trả $rc"
$FC --handover $T/ho.html > /dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && ok "--handover (0)" || bad "--handover trả $rc"
check "--handover có địa chỉ IP" "127.0.0.50" $T/ho.html
check "--handover có danh mục bàn giao" "Thông tin cần bàn giao" $T/ho.html
grep -qi "password\s*[:=]" $T/ho.html && bad "--handover lộ mật khẩu" || ok "--handover không chứa mật khẩu"
TNK_PRO_TEST=locked $FC --handover $T/ho2.html > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--handover khi khoá Pro (4)" || bad "--handover khi khoá trả $rc"
env TNK_DATA=$T/empty $CLI --handover $T/ho3.html > /dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "--handover chưa có lần quét (2)" || bad "--handover chưa quét trả $rc"
grep -q "handover" $F/audit.log && ok "nhật ký kiểm toán ghi handover" || bad "audit.log thiếu handover"

echo "== vận hành (mục 27–33)"
O=$T/ops; mkdir -p $O
OC="env TNK_DATA=$O TNK_LANG=vi $CLI"
TNK_DEMO=1 $OC --wifi-profiles > $T/o.txt 2>&1
check "--wifi-profiles (dữ liệu mẫu)" "WPA" $T/o.txt
grep -qi "Demo12345\|matkhau" $T/o.txt && bad "--wifi-profiles lộ mật khẩu" || ok "--wifi-profiles không in mật khẩu"
O2=$T/ops2; mkdir -p $O2
env TNK_DATA=$O2 TNK_LANG=vi $CLI --expiry --add https://vpn.example.com:8443/login > $T/o.txt 2>&1
check "--expiry --add tạo mục chứng chỉ" "Chứng chỉ TLS vpn.example.com:8443" $T/o.txt
check "--expiry --add tạo mục tên miền" "Tên miền example.com" $T/o.txt
$OC --expiry --add-manual "Bao hanh switch" --date 01/01/2020 > /dev/null 2>&1
$OC --expiry --check > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--expiry --check có mục đã hết hạn (6)" || bad "--expiry --check trả $rc"
$OC --expiry --ics $T/h.ics > /dev/null 2>&1
check "--expiry --ics (RFC 5545)" "BEGIN:VCALENDAR" $T/h.ics
python3 tests/snmp_fake.py 16171 e2epr printer & PP=$!
python3 tests/snmp_fake.py 16172 e2eups ups & PU=$!
sleep 0.5
$OC --device-health 127.0.0.1:16171 --community e2epr --kind printer > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--device-health máy in kẹt giấy (6)" || bad "--device-health máy in trả $rc"
$OC --device-health 127.0.0.1:16172 --community e2eups --kind ups > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--device-health UPS chạy pin (6)" || bad "--device-health UPS trả $rc"
$OC --device-health 127.0.0.1:16172 --community sai --kind ups > /dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "--device-health sai community (2)" || bad "--device-health sai community trả $rc"
kill $PP $PU 2>/dev/null
TNK_DEMO=1 $OC --rogue > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--rogue dữ liệu mẫu có phát hiện (6)" || bad "--rogue trả $rc"
$OC --flow-collector --seconds 3 --netflow-port 12055 --sflow-port 16343 > $T/o.txt 2>&1 & PF=$!
sleep 1
$OC --send-flow 127.0.0.1:12055 > /dev/null 2>&1
wait $PF
check "--flow-collector nhận NetFlow v5" "192.168.1.60" $T/o.txt
$OC --bw-server --port 18771 --seconds 8 > $T/bws.txt 2>&1 & PB=$!
# chờ máy chủ đo NGHE xong (in dòng "đang nghe" sau khi mở cổng) – sleep cố định 0.5 s từng hụt trên CI chậm
for i in $(seq 1 50); do grep -q "18771" $T/bws.txt 2>/dev/null && break; sleep 0.1; done
$OC --bw-client 127.0.0.1:18771 --seconds 1 --mode both > $T/o.txt 2>&1; rc=$?
wait $PB
[ $rc -eq 0 ] && ok "--bw-client đo 2 chiều (0)" || { bad "--bw-client trả $rc"; cat $T/o.txt $T/bws.txt; }
check "--bw-client có Mb/s" "Mb/s" $T/o.txt
$OC --bw-client 127.0.0.1:18779 --seconds 1 > /dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "--bw-client không có máy chủ đo (2)" || bad "--bw-client không máy chủ trả $rc"
$OC --bw-client 8.8.8.8 --seconds 1 > /dev/null 2>&1; rc=$?
[ $rc -eq 3 ] && ok "--bw-client ngoài phạm vi (3)" || bad "--bw-client ngoài phạm vi trả $rc"
printf 'hostname sw1\n! Last configuration change at 1\nsnmp-server community e2esecret RO\nvlan 10\n name A\nend\n' > $T/c1.cfg
printf 'hostname sw1\n! Last configuration change at 2\nsnmp-server community e2esecret RO\nvlan 10\n name B\nend\n' > $T/c2.cfg
$OC --cfg-server --tftp-port 16969 --http-port 18772 --seconds 5 > $T/srv.txt 2>&1 & PC=$!
sleep 0.5
$OC --send-cfg 127.0.0.1:16969 $T/c1.cfg --name sw1-confg > /dev/null 2>&1
$OC --send-cfg 127.0.0.1:16969 $T/c1.cfg --name sw1-confg > /dev/null 2>&1
$OC --send-cfg 127.0.0.1:16969 $T/c2.cfg --name sw1-confg > /dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && ok "--send-cfg qua TFTP (0)" || bad "--send-cfg trả $rc"
TOK=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['token'])" $O/cfgbak.json)
code=$(curl -s -o /dev/null -w "%{http_code}" -T $T/c1.cfg -H "X-Tnk-Token: sai" http://127.0.0.1:18772/cfg/x)
[ "$code" = "401" ] && ok "HTTP PUT sai mã → 401" || bad "HTTP PUT sai mã trả $code"
code=$(curl -s -o /dev/null -w "%{http_code}" -T $T/c2.cfg -H "X-Tnk-Token: $TOK" http://127.0.0.1:18772/cfg/sw1-confg)
[ "$code" = "201" ] && ok "HTTP PUT đúng mã → 201" || bad "HTTP PUT đúng mã trả $code"
code=$(curl -s -o /dev/null -w "%{http_code}" -T $T/c2.cfg "http://127.0.0.1:18772/cfg/sw1-confg?token=$TOK&x=1")
[ "$code" = "201" ] && ok "HTTP PUT mã qua ?token= vẫn nhận (thiết bị cũ)" || bad "HTTP PUT ?token= trả $code"
grep -q "token in URL" $O/audit.log && ok "mã qua URL ghi cảnh báo vào audit.log" || bad "audit.log thiếu cảnh báo token in URL"
python3 - <<'PY' > $T/rrq.txt
import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.settimeout(2)
s.sendto(b'\x00\x01sw1.cfg\x00octet\x00',('127.0.0.1',16969)); print(s.recvfrom(200)[0][:4].hex())
PY
check "TFTP từ chối đọc (RRQ → ERROR)" "00050002" $T/rrq.txt
wait $PC
check "máy nhận: bản đầu tiên" "Bản sao lưu đầu tiên" $T/srv.txt
check "máy nhận: bỏ qua bản trùng" "Không đổi so với bản trước" $T/srv.txt
$OC --cfg-list > $T/o.txt 2>&1
check "--cfg-list 2 phiên bản" "sw1 .* 2 bản" $T/o.txt
$OC --cfg-diff 127.0.0.1 > $T/o.txt 2>&1
check "--cfg-diff thay đổi" "+  name B" $T/o.txt
grep -q "e2esecret" $T/o.txt && bad "--cfg-diff lộ community" || ok "--cfg-diff che community"
$OC --cfg-import 10.9.9.1 $T/c1.cfg > /dev/null 2>&1; $OC --cfg-import 10.9.9.2 $T/c1.cfg > /dev/null 2>&1
TNK_PRO_TEST=locked $OC --cfg-import 10.9.9.3 $T/c1.cfg > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--cfg-import thiết bị thứ 4 khi khoá Pro (4)" || bad "--cfg-import thiết bị thứ 4 khi khoá trả $rc"
grep -q "cfg-backup" $O/audit.log && ok "nhật ký kiểm toán ghi cfg-backup" || bad "audit.log thiếu cfg-backup"

echo "== Hoạt động mạng (băng thông theo ứng dụng, cổng đang nghe, mức dùng dữ liệu)"
N=$T/netact; mkdir -p $N
NC="env TNK_DATA=$N TNK_LANG=vi $CLI"
head -c 30000000 /dev/zero > $T/na.bin
python3 -m http.server 18781 --bind 127.0.0.1 --directory "$T" >/dev/null 2>&1 & PNA=$!
sleep 0.6
$NC --listening > $T/o.txt 2>&1
check "--listening thấy cổng 18781 chỉ máy này" "127.0.0.1:18781 .*Chỉ máy này" $T/o.txt
$NC --listening --json > $T/o.json 2>&1
python3 -c "import json,sys;a=json.load(open(sys.argv[1]));assert any(x['port']==18781 for x in a)" $T/o.json && ok "--listening --json" || bad "--listening --json"
if command -v ss >/dev/null 2>&1; then
  ( sleep 1.2; for i in 1 2 3; do curl -s -o /dev/null --limit-rate 8M http://127.0.0.1:18781/na.bin; done ) &
  PCU=$!
  $NC --net-apps --seconds 4 --record --json > $T/o.json 2>&1; rc=$?
  python3 - $T/o.json <<'PY' && ok "--net-apps đo được python3 / curl ($rc)" || bad "--net-apps không thấy lưu lượng"
import json,sys
j=json.load(open(sys.argv[1]))
tot=sum(a['sentBytes']+a['recvBytes'] for a in j['apps'] if a['app'] in ('python3','curl'))
assert tot > 1000000, tot
PY
  wait $PCU
  $NC --net-usage --days 1 > $T/o.txt 2>&1
  check "--net-usage có số liệu đã ghi" "curl\|python3" $T/o.txt
  ls $N/netusage/*.tsv > /dev/null 2>&1 && ok "sổ netusage/YYYY-MM.tsv" || bad "không có netusage/*.tsv"
else
  echo "  (bỏ qua --net-apps: không có lệnh ss)"
fi
kill $PNA 2>/dev/null
TNK_DEMO=1 $NC --net-apps --seconds 2 > $T/o.txt 2>&1
check "--net-apps bản mẫu" "OneDrive.exe" $T/o.txt
TNK_DEMO=1 $NC --listening > $T/o.txt 2>&1
check "--listening bản mẫu: RDP mở ra mạng, tường lửa cho phép" "0.0.0.0:3389 .*Cho phép .*RDP ⚠" $T/o.txt
TNK_PRO_TEST=locked $NC --net-usage > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--net-usage khi khoá Pro (4)" || bad "--net-usage khi khoá Pro trả $rc"
$NC --inv-collect --net-seconds 2 --json > $T/o.json 2>&1
python3 -c "import json,sys;j=json.load(open(sys.argv[1]));assert 'netapps' in j or 'netErr' in j" $T/o.json && ok "agent báo netapps" || bad "agent thiếu netapps"

echo "== Nguồn & đánh thức (hẹn giờ ngủ / dậy, lịch Wake-on-LAN)"
P=$T/power; mkdir -p $P
PC="env TNK_DATA=$P TNK_LANG=vi TNK_POWER_NOAPPLY=1 $CLI"
$PC --power --json > $T/o.json 2>&1
python3 -c "import json,sys;j=json.load(open(sys.argv[1]));assert 'checks' in j and 'hibernate' in j" $T/o.json && ok "--power --json" || bad "--power --json"
$PC --power-add --wake 06:30 --sleep 23:00 --name E2E > $T/o.txt 2>&1
check "--power-add một lần" "p1 .*dậy lúc 06:30" $T/o.txt
$PC --power-plans > $T/o.txt 2>&1
check "--power-plans" "E2E" $T/o.txt
grep -q '"wake"' $P/power.json 2>/dev/null || grep -q '06:30' $P/power.json && ok "lưu power.json" || bad "thiếu power.json"
TNK_PRO_TEST=locked $PC --power-add --wake 07:00 --days weekdays > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--power-add lặp lại khi khoá Pro (4)" || bad "--power-add lặp lại khi khoá trả $rc"
$PC --power-remove p1 > /dev/null 2>&1; $PC --power-plans > $T/o.txt 2>&1
check "--power-remove" "Chưa có hẹn giờ" $T/o.txt
$PC --wol-schedule-add NAS 00:11:22:33:44:55 $(date +%H:%M) --bcast 127.255.255.255 > $T/o.txt 2>&1
check "--wol-schedule-add" "w1: NAS" $T/o.txt
$PC --wol-run-due > $T/o.txt 2>&1
check "--wol-run-due gửi đúng giờ" "Đã gửi Wake-on-LAN tới NAS" $T/o.txt
$PC --wol-schedule > $T/o.txt 2>&1
check "--wol-schedule ghi lần gửi cuối" "lần gửi cuối" $T/o.txt
TNK_DEMO=1 $PC --power > $T/o.txt 2>&1
check "--power bản mẫu: nguồn đánh thức" "UpdateOrchestrator" $T/o.txt

echo "== Tốc độ Internet theo lịch · lỗ hổng đã công bố (máy chủ đo / NVD / KEV giả trên 127.0.0.1)"
# không gọi mạng ngoài: tests/inet_fake.py giả speed.cloudflare.com (__down / __up, giới hạn 30 Mb/s mỗi kết nối),
# NVD CVE API 2.0 (bắt buộc tiêu đề apiKey) và danh mục CISA KEV; dữ liệu mẫu CVE-2099-* (không có thật) ở tests/data/
python3 tests/inet_fake.py --port 18091 --rate 30 --nvd tests/data/nvd_sample.json --kev tests/data/kev_sample.json --key e2eKEY --log $T/inet.log & PI=$!
sleep 1
SRV=http://127.0.0.1:18091/
$FC --speedtest --server $SRV --plan 100/50 --streams 2 --seconds 3 > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--speedtest dưới 80% gói cước → mã 6" || bad "--speedtest gói 100/50 trả $rc"
check "--speedtest đo tải xuống ~60 Mb/s (2 luồng × 30)" "Tải xuống: [5-6][0-9]\.[0-9] Mb/s" $T/o.txt
check "--speedtest đo trễ khi có tải" "Trễ khi tải xuống / tải lên" $T/o.txt
$FC --speedtest --server $SRV --plan 20/20 --streams 2 --seconds 3 --json > $T/o.txt 2>&1; rc=$?
[ $rc -eq 0 ] && ok "--speedtest đạt gói 20/20 (0)" || bad "--speedtest gói 20/20 trả $rc"
check "--speedtest --json" '"ok" : true' $T/o.txt
check "--speedtest --json số gọn" '"planDown" : 20,' $T/o.txt
grep -q '"via" : "cli"' $F/speed/*.jsonl 2>/dev/null && ok "lưu speed/YYYY-MM.jsonl" || bad "không lưu lịch sử đo tốc độ"
check "audit.log ghi speedtest" "speedtest" $F/audit.log
$FC --speed-history > $T/o.txt 2>&1
check "--speed-history: % đạt theo khung giờ" "xuống TB" $T/o.txt
$FC --speed-report $T/sp.html > /dev/null 2>&1
check "--speed-report: mẫu gửi nhà mạng" "Nội dung gửi nhà mạng" $T/sp.html
check "--speed-report: % đạt theo khung giờ" "Cao điểm 19–23h" $T/sp.html
check "--speed-report: kèm trễ / jitter / mất gói 3 chặng" "đo đường truyền 3 chặng gần nhất" $T/sp.html
TNK_PRO_TEST=locked $FC --speed-schedule --every 3 > $T/o.txt 2>&1; rc=$?
[ $rc -eq 4 ] && ok "lịch đo tốc độ cần Pro (4)" || bad "--speed-schedule khi khoá trả $rc"
$FC --speed-schedule --every 1 > /dev/null 2>&1
python3 -c "import json,sys; d=json.load(open(sys.argv[1])); d['server']=sys.argv[2]; d['seconds']=3; d['streams']=1; json.dump(d,open(sys.argv[1],'w'))" $F/speed.json $SRV
$FC --speed-run-due > $T/o.txt 2>&1
check "--speed-run-due đo khi đến lịch" "Tải lên:" $T/o.txt
grep -q '"via" : "schedule"' $F/speed/*.jsonl && ok "lần đo theo lịch ghi via=schedule" || bad "--speed-run-due không ghi lịch sử"
$FC --speed-run-due > $T/o.txt 2>&1
check "--speed-run-due chưa đến lịch thì bỏ qua" "Chưa đến lịch" $T/o.txt
TNK_DEMO=1 $FC --speed-history > $T/o.txt 2>&1
check "bản mẫu tốc độ Internet" "Cao điểm 19–23h" $T/o.txt

export TNK_NVD_URL=http://127.0.0.1:18091/rest/json/cves/2.0 TNK_KEV_URL=http://127.0.0.1:18091/kev.json
$FC --cve-set 127.0.0.5 --maker Example --model "GW100 firmware" --firmware 1.2.3 --part o --name "Router thu" > $T/o.txt 2>&1
check "--cve-set dựng CPE 2.3" "cpe:2.3:o:example:gw100_firmware:1.2.3:\*:\*:\*:\*:\*:\*:\*" $T/o.txt
$FC --cve 127.0.0.5 > $T/o.txt 2>&1; rc=$?
[ $rc -eq 1 ] && ok "NVD từ chối khi thiếu khoá API (máy chủ giả bắt buộc khoá) → 1" || bad "--cve không khoá trả $rc"
echo e2eKEY | $FC --nvd-key - > /dev/null 2>&1
$FC --cve 127.0.0.5 > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--cve có CVE KEV → mã 6" || bad "--cve trả $rc"
check "--cve: CVSS v3.1 nghiêm trọng" "CVE-2099-0001 .*9.8" $T/o.txt
check "--cve: ưu tiên CVSS v4.0 khi có" "CVE-2099-0002 .*8.7" $T/o.txt
check "--cve: đánh dấu CISA KEV" "KEV 2099-01-15" $T/o.txt
check "--cve: khuyến nghị cập nhật firmware / thay thiết bị hết hỗ trợ" "EoL" $T/o.txt
check "NVD nhận khoá qua tiêu đề apiKey" "apikey" $T/inet.log
check "tra NVD bằng virtualMatchString + noRejected" "virtualMatchString=cpe%3A2.3%3Ao%3Aexample%3Agw100_firmware%3A1.2.3.*noRejected" $T/inet.log
grep -q e2eKEY $F/cve.json $F/audit.log && bad "khoá API NVD lộ trong cve.json / audit.log" || ok "khoá API NVD không lưu dạng chữ, không ghi nhật ký"
n1=$(grep -c "rest/json" $T/inet.log)
$FC --cve 127.0.0.5 --json > $T/o.txt 2>&1
n2=$(grep -c "rest/json" $T/inet.log)
[ "$n1" = "$n2" ] && ok "nhớ đệm NVD theo CPE (không gọi lại)" || bad "--cve gọi lại NVD dù có nhớ đệm"
check "--cve --json: đếm KEV" '"kev" : 1' $T/o.txt
$FC --cve-list > $T/o.txt 2>&1
check "--cve-list" "Router thu (127.0.0.5)" $T/o.txt
TNK_NVD_FILE=tests/data/nvd_sample.json TNK_KEV_FILE=tests/data/kev_sample.json $FC --cve "cpe:2.3:a:example:web:2.0:*:*:*:*:*:*:*" > $T/o.txt 2>&1
check "--cve <cpe> bằng tệp mẫu (TNK_NVD_FILE)" "CVE-2099-0003" $T/o.txt
$FC --cve "cpe:2.3:x:bad" > $T/o.txt 2>&1; rc=$?
[ $rc -eq 1 ] && ok "CPE sai dạng bị từ chối" || bad "--cve CPE sai trả $rc"
TNK_PRO_TEST=locked $FC --cve-all > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "đối chiếu mọi thiết bị cần Pro (4)" || bad "--cve-all khi khoá trả $rc"
TNK_PRO_TEST=locked $FC --cve-auto on > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "tự kiểm tra CVE hằng ngày cần Pro (4)" || bad "--cve-auto khi khoá trả $rc"
$FC --cve-identify 8.8.8.8 > /dev/null 2>&1; rc=$?
[ $rc -eq 3 ] && ok "--cve-identify ngoài phạm vi bị chặn (3)" || bad "--cve-identify 8.8.8.8 trả $rc"
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"known_vulnerabilities","arguments":{}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"internet_speed","arguments":{}}}' | $FC --mcp > $T/o.txt 2>/dev/null
check "MCP tools/list có internet_speed" '"internet_speed"' $T/o.txt
check "MCP tools/list có known_vulnerabilities" '"known_vulnerabilities"' $T/o.txt
check "MCP known_vulnerabilities" 'Router thu (127.0.0.5)' $T/o.txt
check "MCP internet_speed (chỉ đọc lịch sử)" 'Lần đo gần nhất' $T/o.txt
unset TNK_NVD_URL TNK_KEV_URL
kill $PI 2>/dev/null

echo "== Sức khoẻ cổng switch & PoE, chấm điểm cấu hình theo chuẩn"
I=$T/infra; mkdir -p $I
IC="env TNK_DATA=$I TNK_LANG=vi $CLI"
python3 tests/snmp_fake.py 16181 e2epoe poe & PS=$!
python3 tests/snmp_fake.py 16182 e2esw switch & PS2=$!
sleep 0.5
$IC --switch-health 127.0.0.1:16181 --community e2epoe > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--switch-health có vấn đề (6)" || bad "--switch-health trả $rc"
check "--switch-health PoE fault (RFC 3621)" "ge-0/0/2 – PoE lỗi (fault)" $T/o.txt
check "--switch-health ngân sách PoE > 90 %" "Ngân sách PoE dùng 95 %" $T/o.txt
check "--switch-health bán song công (EtherLike-MIB)" "Đang chạy bán song công" $T/o.txt
check "--switch-health lần đầu: bộ đếm tích luỹ" "lỗi nhận từ khi switch khởi động" $T/o.txt
$IC --switch-health 127.0.0.1:16181 --community e2epoe --interval 3 > $T/o.txt 2>&1
check "--switch-health lỗi CRC / FCS tăng giữa 2 lần đọc" "ge-0/0/2 – Lỗi CRC / FCS tăng" $T/o.txt
check "--switch-health va chạm muộn tăng" "ge-0/0/1 – Va chạm muộn tăng" $T/o.txt
check "--switch-health cổng nhảy (ifLastChange)" "ge-0/0/4 – Cổng đổi trạng thái" $T/o.txt
check "--switch-health có cách xử lý + căn cứ" "Căn cứ: IEEE 802.3" $T/o.txt
$IC --switch-health --json > $T/o.json 2>&1
python3 -c "import json,sys;a=json.load(open(sys.argv[1]));assert a[0]['poe'] and any(i['level']==2 for i in a[0]['issues'])" $T/o.json && ok "--switch-health --json" || bad "--switch-health --json"
[ -f $I/swhealth.json ] && ok "lưu swhealth.json" || bad "không lưu swhealth.json"
$IC --switch-health 127.0.0.1:16182 --community e2esw > $T/o.txt 2>&1; rc=$?
check "--switch-health switch không có EtherLike / PoE: ẩn gọn" "EtherLike-MIB không · PoE không" $T/o.txt
$IC --switch-health 127.0.0.1:16182 --community sai > /dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "--switch-health sai community (2)" || bad "--switch-health sai community trả $rc"
TNK_PRO_TEST=locked $IC --switch-health --all > /dev/null 2>&1; rc=$?
[ $rc -eq 4 ] && ok "--switch-health --all khi khoá Pro (4)" || bad "--switch-health --all khi khoá trả $rc"
$IC --switch-health 8.8.8.8 > /dev/null 2>&1; rc=$?
[ $rc -eq 3 ] && ok "--switch-health ngoài phạm vi (3)" || bad "--switch-health ngoài phạm vi trả $rc"
kill $PS $PS2 2>/dev/null
grep -q "switch-health" $I/audit.log && ok "nhật ký kiểm toán ghi switch-health" || bad "audit.log thiếu switch-health"
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"switch_health","arguments":{"ip":"127.0.0.1:16181"}}}' | $IC --mcp > $T/o.txt 2>/dev/null
check "MCP switch_health" "Va chạm muộn" $T/o.txt
$IC --cfg-audit tests/cfg/ios-weak.cfg > $T/o.txt 2>&1; rc=$?
[ $rc -eq 6 ] && ok "--cfg-audit Cisco yếu: có mục mức cao (6)" || bad "--cfg-audit Cisco yếu trả $rc"
check "--cfg-audit nhận Cisco IOS" "Họ cấu hình: Cisco IOS" $T/o.txt
check "--cfg-audit Cisco yếu hạng F" "hạng F" $T/o.txt
check "--cfg-audit Telnet trên vty" "Chỉ cho SSH vào line vty" $T/o.txt
check "--cfg-audit tham chiếu CIS + NIST" "NIST SP 800-53: AC-17(2), SC-8" $T/o.txt
grep -q "Cisco123\|e2e-rw-secret\|0822455D\|045802150C2E" $T/o.txt && bad "--cfg-audit lộ mật khẩu / community" || ok "--cfg-audit che mật khẩu / community"
$IC --cfg-audit tests/cfg/ios-hardened.cfg > $T/o.txt 2>&1; rc=$?
[ $rc -eq 0 ] && ok "--cfg-audit Cisco đã gia cố (0)" || bad "--cfg-audit Cisco gia cố trả $rc"
check "--cfg-audit Cisco đã gia cố 100 điểm" "Điểm 100/100 · hạng A" $T/o.txt
$IC --cfg-audit tests/cfg/routeros.rsc --pass > $T/o.txt 2>&1
check "--cfg-audit nhận MikroTik RouterOS" "MikroTik RouterOS" $T/o.txt
check "--cfg-audit RouterOS: Telnet mặc định bật" "RouterOS mặc định bật" $T/o.txt
check "--cfg-audit RouterOS: chưa chặn chain input" "Có quy tắc chặn (drop) ở chain input" $T/o.txt
grep -q "e2e-ros-secret" $T/o.txt && bad "--cfg-audit RouterOS lộ community" || ok "--cfg-audit RouterOS che community"
$IC --cfg-audit tests/cfg/procurve.cfg > $T/o.txt 2>&1
check "--cfg-audit nhận HPE / Aruba ProCurve" "ProCurve" $T/o.txt
check "--cfg-audit ProCurve: community public" "community mặc định public / private" $T/o.txt
grep -q "e2e-plain-secret" $T/o.txt && bad "--cfg-audit ProCurve lộ mật khẩu" || ok "--cfg-audit ProCurve che mật khẩu"
$IC --cfg-audit tests/cfg/junos-set.conf --json > $T/o.json 2>&1
python3 -c "import json,sys;a=json.load(open(sys.argv[1]));assert a['family'].startswith('Juniper') and 0<=a['score']<=74 and any(c['id']=='jn-telnet' and not c['pass'] for c in a['checks'])" $T/o.json && ok "--cfg-audit Juniper (set) --json" || bad "--cfg-audit Juniper --json"
grep -q "e2e-jn-secret" $T/o.json && bad "--cfg-audit Juniper lộ community" || ok "--cfg-audit Juniper che community"
$IC --cfg-audit tests/cfg/fortigate.conf > $T/o.txt 2>&1; rc=$?
[ $rc -eq 2 ] && ok "--cfg-audit họ chưa hỗ trợ (2)" || bad "--cfg-audit FortiGate trả $rc"
check "--cfg-audit báo chưa hỗ trợ" "chưa hỗ trợ" $T/o.txt
$IC --cfg-import 10.9.9.9 tests/cfg/ios-weak.cfg --name sw-e2e > /dev/null 2>&1
sleep 1
$IC --cfg-import 10.9.9.9 tests/cfg/ios-hardened.cfg --name sw-e2e > /dev/null 2>&1
$IC --cfg-audit sw-e2e > $T/o.txt 2>&1
check "--cfg-audit theo thiết bị đã sao lưu: điểm theo phiên bản" "Điểm theo phiên bản (mới nhất trước): .* 100 (A) · .* (F)" $T/o.txt
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"config_audit","arguments":{"device":"10.9.9.9"}}}' | $IC --mcp > $T/o.txt 2>/dev/null
check "MCP config_audit" "Điểm 100/100" $T/o.txt
$IC --scan 127.0.0.1 --no-trace > /dev/null 2>&1
$IC --handover $T/ho4.html > /dev/null 2>&1
check "hồ sơ bàn giao có chấm điểm cấu hình" "Cấu hình thiết bị – chấm điểm theo chuẩn" $T/ho4.html
check "hồ sơ bàn giao có sức khoẻ cổng" "Sức khoẻ cổng &amp; PoE" $T/ho4.html
cp $I/swhealth.json $TNK_DATA/swhealth.json

echo "== Extension trình duyệt (Native Messaging)"
# trình duyệt chạy bản dòng lệnh với tham số chrome-extension://<id>/ – khung tin 4 byte độ dài + JSON
TNK_KEV_FILE=tests/data/kev_sample.json python3 - "$CLI" > $T/o.txt 2>&1 <<'PY'
import json, struct, subprocess, sys
def enc(o):
    b = json.dumps(o).encode(); return struct.pack('<I', len(b)) + b
msgs = [{"id": 1, "method": "tkit.hello", "lang": "vi"},
        {"id": 2, "method": "tnk.vendor", "params": {"value": "BC:AD:28:11:22:31"}},
        {"id": 3, "method": "tnk.ports", "params": {"value": "8.8.8.8"}},
        {"id": 4, "method": "tkit.open", "params": {"page": "khong-co"}},
        {"id": 5, "method": "khong.co"},
        {"id": 6, "method": "tnk.local", "lang": "vi"},
        {"id": 7, "method": "tnk.scan", "params": {"value": "127.0.0.1/32"}, "lang": "vi"},
        {"id": 8, "method": "tnk.scan", "params": {"value": "8.8.8.0/24"}, "lang": "vi"},
        {"id": 9, "method": "tnk.scan", "params": {"value": "10.0.0.0/21"}, "lang": "vi"},
        {"id": 10, "method": "tnk.device", "params": {"value": "https://192.168.77.5/@admin"}, "lang": "vi"},
        {"id": 11, "method": "tnk.swhealth", "params": {"value": "http://127.0.0.1/"}, "lang": "vi"},
        {"id": 12, "method": "tnk.swhealth", "params": {"value": "10.9.8.7"}, "lang": "vi"},
        {"id": 13, "method": "tnk.email", "params": {"value": "khong-phai-ten-mien"}, "lang": "vi"},
        {"id": 14, "method": "tnk.cve", "params": {"value": "CVE-2099-0001"}, "lang": "vi"}]
p = subprocess.run([sys.argv[1], 'chrome-extension://nijjajgpikhdjfnophlofihfamkgcmfd/'], input=b''.join(enc(m) for m in msgs),
                   capture_output=True, timeout=60)
d = p.stdout; i = 0
while i < len(d):
    n = struct.unpack('<I', d[i:i + 4])[0]; print(d[i + 4:i + 4 + n].decode()); i += 4 + n
PY
check "native host: tkit.hello" '"key" : "tnk"' $T/o.txt
check "native host: hành động tnk.ports" '"tnk.ports"' $T/o.txt
check "native host: hành động tnk.email" '"tnk.email"' $T/o.txt
check "native host: tnk.email chữ không phải tên miền" '"id" : 13, "error" : { "code" : "bad_params"' $T/o.txt
check "native host: tra MAC" 'Hikvision' $T/o.txt
check "native host: quét ngoài phạm vi bị chặn" '"code" : "scope"' $T/o.txt
check "native host: trang lạ bị từ chối" '"code" : "bad_params"' $T/o.txt
check "native host: lệnh lạ" '"code" : "unknown_method"' $T/o.txt
check "native host: hành động popup tnk.scan" '"tnk.scan"' $T/o.txt
check "native host: tnk.local (mạng của máy này)" '"id" : 6, "result" : { "title" : "Mạng của máy này"' $T/o.txt
check "native host: tnk.local có ifaces" '"ifaces" : \[' $T/o.txt
check "native host: tnk.scan 127.0.0.1/32 có tiến độ" '"id" : 7, "progress"' $T/o.txt
check "native host: tnk.scan 127.0.0.1/32 trả bảng" '"id" : 7, "result" : { "title" : "Quét mạng 127.0.0.1/32"' $T/o.txt
check "native host: tnk.scan trả devices" '"devices" : \[{ "ip" : "127.0.0.1"' $T/o.txt
check "native host: tnk.scan dải công cộng bị chặn" '"id" : 8, "error" : { "code" : "scope"' $T/o.txt
check "native host: tnk.scan quá /22 bị chặn" '"id" : 9, "error" : { "code" : "bad_params"' $T/o.txt
check "native host: URL có /@ trong đường dẫn vẫn lấy đúng tên máy" '"id" : 10, "error" : { "code" : "not_found", "message" : "192.168.77.5 ' $T/o.txt
check "native host: tnk.swhealth (sức khoẻ cổng đã lưu)" '"id" : 11, "result" : { "title" : "Sức khoẻ cổng' $T/o.txt
check "native host: tnk.swhealth switch chưa đọc" '"id" : 12, "error" : { "code" : "not_found"' $T/o.txt
check "native host: hành động popup tnk.speed" '"tnk.speed"' $T/o.txt
check "native host: tnk.cve tra CISA KEV" '"id" : 14, "result" : { "title" : "CVE-2099-0001", "summary" : "Đang bị khai thác thực tế (CISA KEV)"' $T/o.txt
check "native host: audit.log ghi extension-web-scan" "extension-web-scan" $TNK_DATA/audit.log
grep -lsq '127.0.0.1/32' $TNK_DATA/history/*.json && bad "tnk.scan ghi lịch sử quét" || ok "tnk.scan không ghi lịch sử quét"
grep -sq '127.0.0.1/32' $TNK_DATA/inventory.json && bad "tnk.scan ghi Kho thiết bị" || ok "tnk.scan không ghi Kho thiết bị"

HOME=$T/home $CLI --browser-install chromium > $T/o.txt 2>&1
check "--browser-install chromium" "net.tinsoftware.tnk.json" $T/o.txt
check "tệp khai báo đúng ID extension" "nijjajgpikhdjfnophlofihfamkgcmfd" $T/home/.config/chromium/NativeMessagingHosts/net.tinsoftware.tnk.json
HOME=$T/home $CLI --browser-uninstall chromium > /dev/null 2>&1
[ ! -f $T/home/.config/chromium/NativeMessagingHosts/net.tinsoftware.tnk.json ] && ok "--browser-uninstall" || bad "--browser-uninstall còn tệp"

echo "== Kiểm tra email tên miền (DNS giả 127.0.0.1:15353)"
python3 tests/dns_fake.py 15353 & PDNS=$!
sleep 0.5
$CLI --email-check good.example --server 127.0.0.1:15353 > $T/o.txt; rc=$?
check "email: tên miền tốt – hạng A" "hạng A\|grade A" $T/o.txt
check "email: DKIM google 2048 bit" "DKIM google" $T/o.txt
check "email: MTA-STS có TXT nhưng không tải được chính sách" "MTA-STS" $T/o.txt
$CLI --email-check postmaster@bad.example --server 127.0.0.1:15353 --json > $T/o.json; rc=$?
[ $rc -eq 6 ] && ok "email: có lỗi → mã thoát 6" || bad "email bad.example mã thoát $rc"
python3 - $T/o.json <<'PY' && ok "email: JSON – MX là IP, 2 SPF, >10 lần tra, void > 2, +all, DKIM 1024, DMARC p=none không rua" || bad "email: JSON bad.example thiếu phát hiện"
import json, sys
d = json.load(open(sys.argv[1]))
t = ' | '.join(f['title'] for f in d['findings'])
assert d['domain'] == 'bad.example', d['domain']
assert d['spf_dns_lookups'] > 10 and d['spf_void_lookups'] > 2, (d['spf_dns_lookups'], d['spf_void_lookups'])
assert d['dkim'][0]['bits'] == 1024 and d['dkim'][0]['selector'] == 'default'
for k in ('192.0.2.25', '2 ', '+all', 'ptr', 'p=none', 'rua'):
    assert k in t, (k, t)
assert d['grade'] in 'DF'
PY
$CLI --email-check nullmx.example --server 127.0.0.1:15353 > $T/o.txt; rc=$?
check "email: Null MX (RFC 7505)" "Null MX" $T/o.txt
[ $rc -eq 0 ] && ok "email: Null MX + SPF -all + DMARC reject → mã 0" || bad "email nullmx mã $rc"
$CLI --email-check cname.example --server 127.0.0.1:15353 --dkim sel9 > $T/o.txt
check "email: MX trỏ CNAME (RFC 2181)" "CNAME" $T/o.txt
check "email: selector người nhập không có" "sel9" $T/o.txt
$CLI --email-check nope.example --server 127.0.0.1:15353 > $T/o.txt; rc=$?
[ $rc -eq 1 ] && ok "email: NXDOMAIN → mã 1" || bad "email NXDOMAIN mã $rc"
$CLI --email-check "khong hop le" > /dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "email: tên miền sai → mã 2" || bad "email tên sai mã $rc"
TNK_DEMO=1 $CLI --email-check x.example > $T/o.txt; check "email: bản mẫu TNK_DEMO" "example.com" $T/o.txt
kill $PDNS 2>/dev/null

echo "== Lệch giờ & NTP (máy chủ NTP giả UDP 127.0.0.x:11123)"
python3 tests/ntp_fake.py 11123 0.25 2 0 127.0.0.1 & PN1=$!
python3 tests/ntp_fake.py 11123 400 3 0 127.0.0.2 & PN2=$!
python3 tests/ntp_fake.py 11123 0 16 3 127.0.0.3 & PN3=$!
sleep 0.5
$CLI --ntp 127.0.0.2,127.0.0.3 --ntp-ref 127.0.0.1 --ntp-port 11123 --json > $T/o.json; rc=$?
[ $rc -eq 6 ] && ok "ntp: thiết bị lệch / chưa đồng bộ → mã 6" || bad "ntp mã thoát $rc"
python3 - $T/o.json <<'PY' && ok "ntp: máy này chậm ~0,25 s, 127.0.0.2 lệch ~400 s (Kerberos), 127.0.0.3 stratum 16" || bad "ntp: số đo sai"
import json, sys
d = json.load(open(sys.argv[1]))
assert d['local_ok'] and abs(d['local_offset_s'] - 0.25) < 0.05, d['local_offset_s']
t = {x['ip']: x for x in d['targets']}
assert abs(t['127.0.0.2']['skew_s'] - 399.75) < 0.1 and t['127.0.0.2']['level'] == 2, t['127.0.0.2']
assert t['127.0.0.3']['stratum'] == 16 and t['127.0.0.3']['leap'] == 3 and t['127.0.0.3']['level'] == 2
assert t['127.0.0.3']['refid'] == 'INIT'
PY
$CLI --ntp 127.0.0.1-6 --ntp-ref 127.0.0.1 --ntp-port 11123 > $T/o.txt
check "ntp: thăm dò dải – 3 máy trả lời" "(3 " $T/o.txt
check "ntp: audit.log ghi lần đo" "ntp" $TNK_DATA/audit.log
$CLI --ntp 8.8.8.8 --ntp-port 11123 > /dev/null 2>&1; rc=$?
[ $rc -eq 3 ] && ok "ntp: địa chỉ công cộng ngoài phạm vi → mã 3" || bad "ntp 8.8.8.8 mã $rc"
[ -f $TNK_DATA/ntp.json ] && ok "ntp: lưu ntp.json (lần đo gần nhất)" || bad "ntp: thiếu ntp.json"
TNK_DEMO=1 $CLI --ntp > $T/o.txt; check "ntp: bản mẫu TNK_DEMO" "192.168.1.20" $T/o.txt
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"ntp_check","arguments":{"targets":"8.8.8.8","references":"127.0.0.1"}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"email_domain_check","arguments":{"domain":"khong hop le"}}}' | $CLI --mcp > $T/o.txt 2>/dev/null
check "MCP tools/list có email_domain_check" '"email_domain_check"' $T/o.txt
check "MCP tools/list có ntp_check" '"ntp_check"' $T/o.txt
python3 -c "import json,sys;r=[json.loads(l) for l in open(sys.argv[1])];x={o.get('id'):o for o in r};sys.exit(0 if x[3]['result'].get('isError') and x[4]['result'].get('isError') else 1)" $T/o.txt \
  && ok "MCP ntp_check chặn ngoài phạm vi · email_domain_check báo lỗi tên sai" || bad "MCP ntp_check / email_domain_check không báo lỗi"
kill $PN1 $PN2 $PN3 2>/dev/null

[ $fail -eq 0 ] && echo "== TẤT CẢ ĐẠT" || echo "== CÓ LỖI"
exit $fail
