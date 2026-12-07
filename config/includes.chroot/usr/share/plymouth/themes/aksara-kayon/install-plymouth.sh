#!/usr/bin/env bash
# Pasang tema Plymouth aksara-kayon ke workspace live-build Aksara OS.
# Pakai:  WS=/home/USER/aksara-os ./install-plymouth.sh
set -euo pipefail

WS="${WS:?Set WS ke path absolut workspace, mis. WS=/home/user/aksara-os}"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR="$WS/config/includes.chroot/usr/share/plymouth/themes/aksara-kayon"

mkdir -p "$THEME_DIR" "$WS/config/package-lists" "$WS/config/hooks/live"

# 1) berkas tema
install -m 0644 "$SRC"/aksara-kayon.plymouth "$SRC"/aksara-kayon.script \
                "$SRC"/kayon.png "$SRC"/glow.png \
                "$SRC"/bar-track.png "$SRC"/bar-fill.png "$THEME_DIR/"

# 2) paket
printf 'plymouth\nplymouth-themes\n' > "$WS/config/package-lists/plymouth.list.chroot"

# 3) hook: aktifkan tema + bangun ulang initramfs
cat > "$WS/config/hooks/live/0200-plymouth-aksara.hook.chroot" <<'HOOK'
#!/bin/sh
set -e
plymouth-set-default-theme aksara-kayon
update-initramfs -u
HOOK
chmod +x "$WS/config/hooks/live/0200-plymouth-aksara.hook.chroot"

echo "OK. Pastikan bootappend-live berisi 'quiet splash', contoh:"
echo "  lb config --bootappend-live \"boot=live components quiet splash\""
echo "Lalu: sudo lb clean --purge && sudo lb config && sudo lb build"
