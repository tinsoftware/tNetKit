#!/usr/bin/env bash
# tNetKit – chạy thử kiểm tra an toàn (tnk_secaudit) + kiểm tra TLS (tnk_tls) trên dịch vụ giả 127.0.0.2–4.
# Cần: python3, openssl, curl (đọc chứng chỉ TLS 1.3); cổng < 1024 (21, 23, 443, 445) cần quyền root / CAP_NET_BIND_SERVICE
# – không có thì các mục đó báo FAIL. Không cần mạng ngoài.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p lib/test2 bin
fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/test2 -FEbin tests/secaudit.lpr > /dev/null || { echo "build lỗi"; exit 1; }
T=$(mktemp -d)
PIDS=()
trap 'kill ${PIDS[@]} 2>/dev/null; rm -rf "$T"' EXIT

# --- chứng chỉ mẫu ---
# 127.0.0.3:443 – RSA 1024, SHA-1, còn 20 ngày, tự ký, bật cả TLS 1.0 / 1.1 (SECLEVEL=0)
openssl req -x509 -newkey rsa:1024 -sha1 -nodes -keyout $T/w.key -out $T/w.pem -days 20 -subj "/CN=tls.lab.local/O=Lab" \
  -addext "subjectAltName=DNS:tls.lab.local,DNS:*.lab.local,IP:127.0.0.3" 2>/dev/null
# 127.0.0.3:8443 – chỉ TLS 1.3, EC P-256
openssl ecparam -name prime256v1 -genkey -noout -out $T/e.key
openssl req -x509 -key $T/e.key -out $T/e.pem -days 400 -sha256 -subj "/CN=tls13.lab.local" 2>/dev/null
# 127.0.0.4:443 – đã hết hạn (01/01/2021)
mkdir -p $T/ca && : > $T/ca/index.txt && echo 01 > $T/ca/serial
printf '[ca]\ndefault_ca=d\n[d]\ndir=%s/ca\ndatabase=%s/ca/index.txt\nserial=%s/ca/serial\nnew_certs_dir=%s/ca\ndefault_md=sha256\npolicy=p\n[p]\ncommonName=supplied\n' \
  $T $T $T $T > $T/ca.cnf
openssl req -new -newkey rsa:2048 -nodes -keyout $T/x.key -out $T/x.csr -subj /CN=old.lab.local 2>/dev/null
openssl ca -config $T/ca.cnf -selfsign -keyfile $T/x.key -in $T/x.csr -startdate 20200101000000Z -enddate 20210101000000Z \
  -batch -notext -out $T/x.pem > /dev/null 2>&1

openssl s_server -accept 127.0.0.3:443 -cert $T/w.pem -key $T/w.key -cipher 'DEFAULT@SECLEVEL=0' -www -quiet > /dev/null 2>&1 &
PIDS+=($!)
openssl s_server -accept 127.0.0.3:8443 -cert $T/e.pem -key $T/e.key -tls1_3 -www -quiet > /dev/null 2>&1 &
PIDS+=($!)
openssl s_server -accept 127.0.0.4:443 -cert $T/x.pem -key $T/x.key -www -quiet > /dev/null 2>&1 &
PIDS+=($!)
python3 tests/secaudit_fake.py &
PIDS+=($!)
sleep 1.5

./bin/secaudit $T/audit.html > $T/o.txt 2>&1
rc=$?
cat $T/o.txt
fail=$rc
chk() { if grep -qF -- "$2" $T/o.txt; then echo "  ✓ $1"; else echo "  ✗ $1 (thiếu: $2)"; fail=1; fi; }
echo "== kiểm tra thêm (ngày theo openssl)"
END1=$(date -u -d "$(openssl x509 -in $T/w.pem -noout -enddate | cut -d= -f2)" +%d/%m/%Y)
END2=$(date -u -d "$(openssl x509 -in $T/e.pem -noout -enddate | cut -d= -f2)" +%d/%m/%Y)
chk "ngày hết hạn 443 ($END1)" "Hết hạn: $END1"
chk "ngày hết hạn TLS 1.3 qua curl ($END2)" "Hết hạn: $END2"
chk "SAN" "SAN: tls.lab.local, *.lab.local, 127.0.0.3"
chk "tự ký" "Tự ký: có"
chk "RSA 1024" "RSA 1024 bit"
chk "SHA-1" "sha1WithRSAEncryption"
chk "đã hết hạn" "Hết hạn: 01/01/2021"
chk "không phải TLS" "Không bắt tay TLS được"
grep -q "Đã xác nhận" $T/audit.html && grep -q "Nghi ngờ" $T/audit.html && echo "  ✓ HTML" || { echo "  ✗ HTML"; fail=1; }
[ $fail -eq 0 ] && echo "TẤT CẢ ĐẠT" || echo "CÓ LỖI"
exit $fail
