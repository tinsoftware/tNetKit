#!/usr/bin/env bash
# Ghi chú phát hành tự sinh từ lịch sử git – dùng cho GitHub Release (tNetKit, tNetKit-releases)
# và trường notes của tNetKit-update.json → khung "Có gì mới" trong hộp Có bản mới của app.
#   scripts/release-notes.sh <thẻ mới, VD v0.1.3> [thẻ trước]   (thẻ trước mặc định: thẻ v* gần nhất trước HEAD)
# Mỗi commit (bỏ commit chỉ đổi bản web web/ hay CI) = một dòng; commit gộp PR (squash) thêm các dòng "* …"
# trong thân làm mục con (bỏ dòng kỹ thuật Web: / i18n / CI / test / Lõi / Ghi chú phát hành, đuôi "; hướng dẫn mục …"). Bỏ dòng Co-Authored-By / Claude-Session, bỏ " (#n)".
set -euo pipefail
tag="$1"
prev="${2:-}"
if [ -z "$prev" ]; then
  # chạy theo thẻ: HEAD đã mang thẻ mới → tìm thẻ trước HEAD^
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null && [ "$(git rev-list -n1 "$tag")" = "$(git rev-parse HEAD)" ]; then
    prev=$(git describe --tags --abbrev=0 --match 'v*' HEAD^ 2>/dev/null || true)
  else
    prev=$(git describe --tags --abbrev=0 --match 'v*' HEAD 2>/dev/null || true)
  fi
fi
range="HEAD"; [ -n "$prev" ] && range="$prev..HEAD"

TECH='^(web|i18n|ci|test|e2e|merge|sửa ci|docs?|lõi|core|ghi chú phát hành)\b'
echo "Có gì mới trong tNetKit $tag:"
n=0
while IFS= read -r h; do
  [ -z "$h" ] && continue
  subj=$(git log -1 --format=%s "$h" | sed -E 's/ \(#[0-9]+\)$//')
  case "$subj" in Merge\ *|Revert\ \"Merge*) continue ;; esac
  # commit kỹ thuật (tiêu đề như dòng con kỹ thuật bên dưới) – bỏ cả commit
  echo "$subj" | grep -qiE "$TECH" && continue
  echo "- $subj"
  n=$((n + 1))
  # bỏ đuôi kỹ thuật "; hướng dẫn mục …" / ", i18n"; mỗi dòng chỉ một lần
  { git log -1 --format=%b "$h" | grep -E '^\* ' || true; } | sed -E 's/^\* +//; s/ \(#[0-9]+\)$//; s/[;,] *(hướng dẫn mục|i18n).*$//' | awk '!seen[$0]++' | while IFS= read -r l; do
    [ "$l" = "$subj" ] && continue
    # dòng kỹ thuật không cần cho người dùng
    echo "$l" | grep -qiE "$TECH" && continue
    echo "  · $l"
  done
done < <(git log --no-merges --format=%H "$range" -- . ':(exclude)web' ':(exclude).github' | head -40)
[ "$n" = 0 ] && echo "- Sửa lỗi nhỏ và cải thiện độ ổn định."
echo
echo "Bản Windows 64-bit portable: giải nén, chạy tNetKit.exe (không cần Npcap, không cần quyền quản trị). Bản đang dùng tự cập nhật."
[ -n "$prev" ] && echo "So với $prev."
exit 0
