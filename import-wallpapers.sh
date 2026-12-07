#!/usr/bin/env bash
set -euo pipefail
WS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
BG="$WS/config/includes.chroot/usr/share/backgrounds/aksara"
IM=$(command -v magick || command -v convert || true)
[ -n "$IM" ] || { echo "Pasang ImageMagick: sudo dnf install -y ImageMagick"; exit 1; }

conv() { "$IM" "$1" -auto-orient -resize '2560x1440>' -strip -interlace Plane -quality 88 "$2"; }

if [ "${1:-}" = "--default" ]; then
  [ -f "${2:-}" ] || { echo "Pakai: $0 --default <foto>"; exit 1; }
  mkdir -p "$BG"
  conv "$2" "$BG/default.jpg"
  echo "Default wallpaper: $BG/default.jpg"
  exit 0
fi

SRC="${1:?Pakai: $0 <folder_foto> <nature|culture|batik>}"
CAT="${2:?Pakai: $0 <folder_foto> <nature|culture|batik>}"
case "$CAT" in nature|culture|batik) ;; *) echo "Kategori harus nature, culture, atau batik"; exit 1 ;; esac

DEST="$BG/$CAT"
mkdir -p "$DEST"
shopt -s nullglob nocaseglob
n=0
for f in "$SRC"/*.jpg "$SRC"/*.jpeg "$SRC"/*.png; do
  base=$(basename "${f%.*}" | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9_-')
  conv "$f" "$DEST/${CAT}-${base}.jpg"
  n=$((n + 1))
done
echo "$n foto diimpor ke $DEST"
du -sh "$BG"
