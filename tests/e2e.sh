#!/usr/bin/env bash
# tNetKit – chạy thử bản dòng lệnh trên máy cục bộ (không cần mạng ngoài, không cần quyền quản trị):
# dựng 2 dịch vụ giả trên 127.0.0.1 (web 18080, "SSH" 12222) → quét dải 127.0.0.1-3 → quét cổng có banner →
# xuất HTML / CSV / JSON → quét lần 2 so sánh → chặn địa chỉ công cộng (mã thoát 3) → subnet, MAC, Wake-on-LAN.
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

[ $fail -eq 0 ] && echo "== TẤT CẢ ĐẠT" || echo "== CÓ LỖI"
exit $fail
