#!/usr/bin/env bash
# tNetKit – dựng tài nguyên nhúng bằng lazres:
#   assets/tnk_assets.res  biểu tượng Lucide, logo, logo app tinsoftware khác, phông (bản giao diện)
#   assets/tnk_data.res    cơ sở dữ liệu nhà sản xuất card mạng OUI (cả bản giao diện lẫn dòng lệnh)
# Cần: python3 (cairosvg, pillow), npm, lazres (đi kèm Lazarus).
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
( cd "$TMP" && npm pack lucide-static@1.86.0 oui-data@2.1.76 --silent >/dev/null &&
  mkdir lucide oui && tar xzf lucide-static-*.tgz -C lucide && tar xzf oui-data-*.tgz -C oui )
python3 scripts/gen_assets.py "$TMP/lucide/package/icons"
python3 scripts/gen_oui.py "$TMP/oui/package/index.json"
rm -f assets/tnk_assets.res assets/tnk_data.res
# lazres nhận tham số "file=TÊN" và GHI ĐÈ tệp .res mỗi lần gọi → phải gọi đúng MỘT lần: nâng bộ đệm xargs (mặc định 128 KB –
# đường dẫn dài sẽ bị chia lô, chỉ còn lô cuối) và dừng nếu vẫn bị chia
xargs -s 2000000 -x -a assets/gen/reslist.txt lazres assets/tnk_assets.res >/dev/null
lazres assets/tnk_data.res assets/data/oui.z=OUI_DB >/dev/null
rm -rf "$TMP"
ls -la assets/tnk_assets.res assets/tnk_data.res
