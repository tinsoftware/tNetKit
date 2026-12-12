#!/bin/bash
# Bộ mẫu sơ đồ mạng cho bản web (cùng nguồn với app máy tính – tnk_maplib.BuildTemplate):
# web/public/map-templates.vi.json, map-templates.en.json. Chạy lại khi sửa mẫu / bản dịch mẫu.
set -e
cd "$(dirname "$0")/.."
[ -x bin/tnkcli ] || fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/cli -FEbin tnkcli.lpr >/dev/null
for l in vi en; do
  ./bin/tnkcli --map-templates --lang $l > web/public/map-templates.$l.json
  echo "web/public/map-templates.$l.json $(wc -c < web/public/map-templates.$l.json) byte"
done
