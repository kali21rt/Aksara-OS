#!/usr/bin/env bash
# prepare-kayon.sh <input.png> [rotate_degrees]
# Turns an exported Kayon emblem into assets/plymouth/kayon.png: white becomes transparent,
# whitespace is trimmed, optional rotation, height limited to 720 px. Needs ImageMagick.
# Optional: CROP=WxH+X+Y ./prepare-kayon.sh logo.png   (cut the emblem out of a full logo first)
set -euo pipefail
WS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
IM="$(command -v magick || command -v convert || true)"
[ -n "$IM" ] || { echo "Install ImageMagick: sudo dnf install -y ImageMagick"; exit 1; }
in="${1:?usage: prepare-kayon.sh <input.png> [rotate_degrees]}"
rot="${2:-0}"
mkdir -p "$WS/assets/plymouth"
args=("$in")
if [ -n "${CROP:-}" ]; then args+=(-crop "$CROP" +repage); fi
args+=(-fuzz 10% -transparent white -trim +repage -background none -rotate "$rot" -trim +repage -resize 'x720>')
"$IM" "${args[@]}" "$WS/assets/plymouth/kayon.png"
echo "Wrote $WS/assets/plymouth/kayon.png"
