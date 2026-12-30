#!/usr/bin/env bash
# Ghi chú phát hành tự sinh từ lịch sử git – dùng cho GitHub Release (tNetKit, tNetKit-releases)
# và trường notes của tNetKit-update.json → khung "Có gì mới" trong hộp Có bản mới của app.
#   scripts/release-notes.sh <thẻ mới, VD v0.1.3> [thẻ trước]   (thẻ trước mặc định: thẻ v* gần nhất trước HEAD)
# Mỗi commit (bỏ commit chỉ đổi bản web web/ hay CI) = một dòng; commit gộp PR (squash) thêm các dòng "* …"
# trong thân làm mục con – dòng có ở nhiều commit chỉ in dưới commit cũ nhất (bỏ dòng kỹ thuật Web: / i18n / CI / test / Lõi / Ghi chú phát hành, đuôi "; hướng dẫn mục …"). Bỏ dòng Co-Authored-By / Claude-Session, bỏ " (#n)".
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
# chỉ TÍNH NĂNG / SỬA LỖI (tGKIT mục 11): commit chạm mã app, mỗi dòng qua bộ lọc chung tKit (chép y nguyên từ tFolderAudit)
NF="$(dirname "$0")/tkit-notes-filter.sh"

TECH='^(web|i18n|ci|test|e2e|merge|sửa ci|docs?|lõi|core|ghi chú phát hành|chép ts-skill|skill )\b|\bt(nk|kit)_[a-z]+'
echo "Có gì mới trong tNetKit $tag:"
# Gom trước rồi mới in: một dòng "* …" có trong thân nhiều commit (PR gộp kéo theo dòng của PR trước)
# chỉ in dưới commit CŨ NHẤT có nó → ghi chú không lặp.
mapfile -t hs < <(git log --no-merges --format=%H "$range" -- src lang '*.lpr' '*.lpi' | head -40)
declare -A seen=()
declare -a outs=()
for (( i=${#hs[@]}-1; i>=0; i-- )); do
  h=${hs[$i]}
  subj=$(git log -1 --format=%s "$h" | sed -E 's/ \(#[0-9]+\)$//')
  subj=$(printf '%s\n' "$subj" | bash "$NF")   # bộ lọc chung tKit: bỏ dòng hạ tầng / tên tệp / thông tin cá nhân
  case "$subj" in ""|Merge\ *|Revert\ \"Merge*) outs[$i]=""; continue ;; esac
  # commit kỹ thuật (tiêu đề như dòng con kỹ thuật bên dưới) – bỏ cả commit
  if echo "$subj" | grep -qiE "$TECH" || [ -n "${seen[$subj]:-}" ]; then outs[$i]=""; continue; fi
  seen[$subj]=1
  o="- $subj"
  # bỏ đuôi kỹ thuật "; hướng dẫn mục …" / ", i18n"
  while IFS= read -r l; do
    l=$(printf '%s\n' "$l" | bash "$NF")
    [ -z "$l" ] && continue
    [ "$l" = "$subj" ] && continue
    [ -n "${seen[$l]:-}" ] && continue
    # dòng kỹ thuật không cần cho người dùng
    echo "$l" | grep -qiE "$TECH" && continue
    seen[$l]=1
    o+=$'\n'"  · $l"
  done < <({ git log -1 --format=%b "$h" | grep -E '^\* ' || true; } | sed -E 's/^\* +//; s/ \(#[0-9]+\)$//; s/[;,] *(hướng dẫn mục|i18n).*$//')
  outs[$i]=$o
done
n=0
for (( i=0; i<${#hs[@]}; i++ )); do
  [ -z "${outs[$i]:-}" ] && continue
  echo "${outs[$i]}"
  n=$((n + 1))
done
[ "$n" = 0 ] && echo "- Sửa lỗi nhỏ và cải thiện độ ổn định."
echo
echo "Bản Windows 64-bit portable: giải nén, chạy tNetKit.exe (không cần Npcap, không cần quyền quản trị). Bản đang dùng tự cập nhật."
[ -n "$prev" ] && echo "So với $prev."
exit 0
