#!/usr/bin/env bash
# tKit – lọc ghi chú phát hành "Có gì mới" cho người dùng (chung mọi app tKit – BẢN GỐC ở tFolderAudit, chép y nguyên, sửa ở đó trước).
# stdin: mỗi dòng một thay đổi (tiêu đề commit / dòng ghi chú, có thể bắt đầu bằng "- ") → stdout: chỉ dòng nói về TÍNH NĂNG / SỬA LỖI.
# Bỏ: hạ tầng (CI, kiểm thử, build, bản dịch, tài nguyên, tài liệu cho AI, mã chép chung, tên tệp mã nguồn / unit),
#     thông tin cá nhân (email, đường dẫn thư mục người dùng, link phiên làm việc). Đoạn "a; b; c" lọc từng đoạn.
# So khớp trên chữ thường (tolower) – chạy được với gawk (Git Bash / Linux) lẫn mawk.
# Bỏ tiền tố nội bộ "Rà soát …:", "1.2.3:", "fix:", "feat(x):". Dòng rỗng sau khi lọc thì bỏ. Tham số 1 (tùy chọn) = số dòng tối đa.
set -euo pipefail
max="${1:-0}"
LC_ALL=C.UTF-8 awk -v max="$max" '
BEGIN {
  infra = "(^|[^[:alnum:]_])(ci|e2e|workflows?|wrangler|lazbuild|fpc|commits?|merge|rebase|revert|wip|bump|refactor|lint|selftest|i18n|readme|tgkit|ts-skill|tkit-link|skills?|blog|lazres|artifacts?|runner|dependabot|gitignore)([^[:alnum:]_]|$)" \
          "|initial commit|github actions|\\.claude|claude\\.md|agents\\.md|claude-session|[a-z0-9]+_(token|secret|key)|secrets\\.|kiểm thử|thử nghiệm ci|bản dịch \\(|^bản dịch|cập nhật bản dịch|vị trí chuỗi|số dòng\\)|dựng lại tài nguyên|build-assets|gộp (main|nhánh)|sửa lỗi biên dịch|biên dịch chéo" \
          "|bản gốc|chép y nguyên|chép từ|unit chung|lõi chung|đồng bộ mã|mã chung|khuôn mã|quy ước|tài liệu nội bộ|ghi chú phát hành|release notes" \
          "|(^|[^[:alnum:]_])(tkit|tdk|tfa|tnk|tck|tmk|tva|tcc)_[a-z0-9_]+" \
          "|[a-z0-9]+[_-][a-z0-9_-]*\\.(txt|json|ini|dat|csv|log|lock)|[a-z0-9_]+\\.(txt|json|ini|dat|lock)([^[:alnum:]_]|$)" \
          "|[a-z0-9_]+\\.(pas|pp|inc|lfm|lpi|lpr|py|sh|ps1|ya?ml|md|mjs|cjs|ts|pot?|res|kt|gradle|toml)([^[:alnum:]_]|$)"
  personal = "[[:alnum:]._%+-]+@[[:alnum:].-]+\\.[[:alpha:]]+|/home/|/root/|/users/[^/ ]+/|c:\\\\users\\\\[^\\\\ ]+|claude\\.ai|session_|co-authored-by"
}
function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
# tách s theo dấu phân cách sep ("; " hoặc ", ") chỉ ở ngoài ngoặc → mảng a, trả về số phần
function splittop(s, sep, a,    n, i, d, c, cur) {
  n = 0; d = 0; cur = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "(" || c == "[") d++
    else if ((c == ")" || c == "]") && d > 0) d--
    if (d == 0 && c == sep && substr(s, i + 1, 1) ~ /[[:space:]]/) { a[++n] = cur; cur = ""; continue }
    cur = cur c
  }
  a[++n] = cur
  return n
}
{
  line = $0
  sub(/\r$/, "", line)
  line = trim(line)
  sub(/^[-*•·]+[[:space:]]*/, "", line)
  gsub(/\*\*|__|`/, "", line)
  gsub(/[[:space:]]*\(#[0-9]+\)/, "", line)        # số PR "(#6)"
  if (line == "" || tolower(line) ~ personal) next
  # tiền tố nội bộ: "Rà soát 29/12 (bản máy tính): …", "1.0.3: …", "fix(ui): …"
  if (tolower(line) ~ /^rà soát[^:(]*:/) sub(/^[^:]*:[[:space:]]*/, "", line)
  sub(/^v?[0-9]+(\.[0-9]+)+:[[:space:]]*/, "", line)
  if (tolower(line) ~ /^(fix|feat|chore|docs|perf|style|build|test)(\([^)]*\))?!?:/) sub(/^[^:]*:[[:space:]]*/, "", line)
  # tiền tố hạ tầng ("CI Windows: …", "Blog: …", "i18n: …") → bỏ cả dòng
  if (match(line, /^[^:]+:/) && RLENGTH <= 40 && tolower(substr(line, 1, RLENGTH - 1)) ~ infra) next
  n = splittop(line, ";", seg)
  out = ""
  for (i = 1; i <= n; i++) {
    s = trim(seg[i])
    if (s == "") continue
    if (tolower(s) ~ infra) {
      # đoạn lẫn ý hạ tầng: tách theo dấu phẩy, giữ phần còn lại nếu đủ nghĩa (≥ 3 từ)
      m = splittop(s, ",", part); s = ""
      # phần đầu (chủ ngữ của câu) là hạ tầng → bỏ cả đoạn
      for (j = 1; j <= m && m > 1 && tolower(part[1]) !~ infra; j++) if (tolower(part[j]) !~ infra) s = s (s == "" ? "" : ", ") trim(part[j])
      if (split(s, w2, /[[:space:]]+/) < 3) continue
    }
    out = out (out == "" ? "" : "; ") s
  }
  out = trim(out)
  if (length(out) < 4 || out !~ /[[:alpha:]]/ || split(out, w, /[[:space:]]+/) < 3) next   # tiêu đề lẻ ("An toàn")
  if (seen[tolower(out)]++) next
  # viết hoa chữ đầu – trừ tên kiểu tVid, tKit, iPhone (chữ thứ hai viết hoa)
  if (substr(out, 2, 1) !~ /[A-Z]/) out = toupper(substr(out, 1, 1)) substr(out, 2)
  print out
  if (max > 0 && ++cnt >= max) exit
}'
