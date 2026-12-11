#!/usr/bin/env bash
# Biên dịch chéo tNetKit.exe (Windows 64-bit) trên Linux – để KIỂM TRA BIÊN DỊCH mã chỉ-Windows (VD tnk_browser /
# WebView2) khi không có máy Windows / CI. Bản phát hành vẫn build trên CI Windows.
# Cần: fpc 3.2.2 + fpcsrc (/usr/share/fpcsrc/3.2.2) + Lazarus (/usr/lib/lazarus/3.0) – không cần mingw (bộ liên kết nội bộ).
# Lần đầu ~5 phút (build RTL + gói FPC + LCL cho win64 vào $TNK_CROSS), các lần sau chỉ build app.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
C=${TNK_CROSS:-$HOME/.cache/tnk-cross}
SRC=${FPCSRC:-/usr/share/fpcsrc/3.2.2}
LAZ0=${LAZDIR:-/usr/lib/lazarus/3.0}
mkdir -p "$C"
U=$C/win64u

if [ ! -f "$U/system.ppu" ]; then
  echo "== RTL + gói FPC cho win64"
  rm -rf "$C/fpc" && mkdir -p "$C/fpc" && cp -r "$SRC/rtl" "$SRC/packages" "$C/fpc/"
  # gói fpcsrc của Debian thiếu makefile.cpu
  printf 'CPUNAMES=x86_64 math set int64p setjump strings\nCPUINCNAMES=$(addsuffix .inc,$(CPUNAMES))\nCPU_UNITS=x86 ports cpu\n' \
    > "$C/fpc/rtl/x86_64/makefile.cpu"
  (cd "$C/fpc/rtl" && fpcmake -Tall -q Makefile.fpc && (cd win64 && fpcmake -Tall -q) &&
    make all OS_TARGET=win64 CPU_TARGET=x86_64 FPC=/usr/bin/ppcx64 > "$C/rtl.log" 2>&1)
  G=$C/fpcglobal/units/x86_64-win64
  mkdir -p "$G/rtl" "$C/fpcloc" "$C/fpmk"
  cp "$C/fpc/rtl/units/x86_64-win64/"* "$G/rtl/"
  printf '[package]\nname=rtl\nversion=3.2.2\n[require]\npackages_win64_x86_64=\n' > "$G/rtl/Package.fpc"
  (cd "$C/fpc/packages" && ppcx64 -O1 -FU"$C/fpmk" -o"$C/fpmk/fpmake" -dNO_UNIT_PROCESS -Fufpmkunit/src fpmake.pp > /dev/null &&
    "$C/fpmk/fpmake" build -n -scp --os=win64 --cpu=x86_64 -r /usr/bin/ppcx64 -o "-Fu$G/rtl" -UL "$C/fpcloc" \
      -UG "$C/fpcglobal" -T 8 --NoIDE=1 > "$C/pk.log" 2>&1)
  # gộp một thư mục – bỏ các gói trùng tên unit với LCL (fv có menus.ppu…)
  rm -rf "$U" && mkdir -p "$U"
  cp "$C/fpc/rtl/units/x86_64-win64/"* "$U/"
  for d in "$C"/fpc/packages/*/units/x86_64-win64; do
    p=$(basename "$(dirname "$(dirname "$d")")")
    case $p in fv|graph|ide|gtk1|gtk2|fpgtk|opengles|tcl|x11|xforms|ptc|libgd|imagemagick|cairo|ggi|svgalib|newt|ncurses) continue;; esac
    cp -n "$d"/* "$U/" 2>/dev/null || true
  done
fi

if [ ! -d "$C/laz" ]; then
  cp -a "$LAZ0" "$C/laz"
  # Lazarus của Debian kèm vài .ppu win64 dựng với RTL khác → xóa để build lại theo RTL ở trên
  rm -rf "$C"/laz/packager/units/x86_64-win64/* "$C"/laz/components/*/lib/x86_64-win64/* "$C"/laz/lcl/units/x86_64-win64/*
fi
printf '#!/bin/bash\nexec /usr/bin/ppcx64 -n -Fu%s "$@"\n' "$U" > "$C/ppcwin64"
chmod +x "$C/ppcwin64"

echo "== lazbuild win64"
cd "$ROOT"
lazbuild --lazarusdir="$C/laz" --compiler="$C/ppcwin64" --os=win64 --cpu=x86_64 --ws=win32 tnk.lpi > "$C/app.log" 2>&1 || {
  grep -E "Error|Fatal" "$C/app.log" | head -30; exit 1; }
grep -E "src/.*(Warning|Error)" "$C/app.log" | head -20 || true
ls -la bin/tNetKit.exe
