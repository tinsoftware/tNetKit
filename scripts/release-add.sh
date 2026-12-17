#!/usr/bin/env bash
# Thêm một file (bản Linux / macOS) kèm <file>.sha256 vào Release <thẻ> do job Windows tạo – kho mã nguồn (GH_TOKEN) và kho công khai
# tinsoftware/tNetKit-releases (RELEASES_TOKEN, nếu có); ghi thêm một dòng vào ghi chú phát hành.
# Dùng: release-add.sh <thẻ> <file> <ghi chú>
set -u
tag=$1 file=$2 note=$3
add() {   # $1 = kho
  local repo=$1 i body
  for i in $(seq 1 90); do gh release view "$tag" --repo "$repo" >/dev/null 2>&1 && break; sleep 30; done
  gh release view "$tag" --repo "$repo" >/dev/null 2>&1 || { echo "::warning::Chưa có Release $tag ở $repo"; return 1; }
  gh release upload "$tag" "$file" "$file.sha256" --repo "$repo" --clobber || return 1
  body=$(gh release view "$tag" --repo "$repo" --json body -q .body)
  case "$body" in *"$file"*) ;; *)
    printf '%s\n\n%s: %s\n' "$body" "$note" "$file" > "$RUNNER_TEMP/notes.md"
    gh release edit "$tag" --repo "$repo" --notes-file "$RUNNER_TEMP/notes.md" >/dev/null ;;
  esac
  echo "Đã thêm $file vào $repo $tag"
}
( cd "$(dirname "$file")" && if command -v sha256sum >/dev/null; then sha256sum "$(basename "$file")"; else shasum -a 256 "$(basename "$file")"; fi ) > "$file.sha256"   # tKit Link (KitInstall) kiểm SHA-256
ok=0
add "$GITHUB_REPOSITORY" || ok=1
if [ -n "${RELEASES_TOKEN:-}" ]; then
  GH_TOKEN=$RELEASES_TOKEN add tinsoftware/tNetKit-releases || ok=1
else
  echo '::warning::Chưa có secret RELEASES_TOKEN – bỏ qua kho tinsoftware/tNetKit-releases'
fi
exit $ok
