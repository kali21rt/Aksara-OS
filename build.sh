#!/usr/bin/env bash
# build.sh: Aksara OS ISO build wrapper
set -euo pipefail
WS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
cd "$WS"
OWNER="${SUDO_USER:-$(id -un)}"
if [ "$(id -u)" -eq 0 ]; then AS_ROOT=""; else AS_ROOT="sudo"; fi
INC=config/includes.chroot
LD=$INC/etc/lightdm/lightdm.conf.d
mkdir -p "$LD" logs

[ -f "$INC/usr/local/bin/aksara-niri-session" ] || { echo "ERROR: aksara-niri-session is missing; run setup-v06.sh"; exit 1; }
[ -f assets/plymouth/kayon.png ] || echo "!! assets/plymouth/kayon.png not found: the splash uses a placeholder logo."

if [ -x cache-niri/niri ]; then
  MODE=niri
  NIRIV=$(cat cache-niri/niri.version 2>/dev/null || echo "?")
  install -D -m755 cache-niri/niri "$INC/usr/local/bin/niri"
  if ls cache-niri/lib/* >/dev/null 2>&1; then
    mkdir -p "$INC/usr/lib/x86_64-linux-gnu"
    cp -a cache-niri/lib/. "$INC/usr/lib/x86_64-linux-gnu/"
  fi
  mkdir -p "$INC/usr/share/wayland-sessions"
  cat > "$INC/usr/share/wayland-sessions/niri.desktop" <<NIRIDESK
[Desktop Entry]
Name=Niri
Comment=Scrolling compositor Wayland (Aksara OS)
Exec=aksara-niri-session
Type=Application
DesktopNames=niri
NIRIDESK
else
  MODE=xfce
  NIRIV=none
  rm -f "$INC/usr/local/bin/niri" "$INC/usr/share/wayland-sessions/niri.desktop"
  echo "!! WARNING: cache-niri/niri not found -> this ISO defaults to XFCE."
  echo "!! Run ./build-niri.sh first to make Niri the default."
fi

for n in 50 99; do
  cat > "$LD/$n-aksara-default-session.conf" <<LDM
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=$MODE
autologin-session=$MODE
LDM
done

BL=$(sed -n 's/.*--bootloaders "\([^"]*\)".*/\1/p' auto/config | head -n 1)
echo "aksara-os 0.98-beta | build $(date '+%F %T %z') | mode=$MODE | niri=$NIRIV | bootloaders=$BL" > "$INC/etc/aksara-build-id"
echo "$MODE" > .build-mode

rm -f ./*.iso ./*.iso.sha256

set +e
$AS_ROOT podman run --rm --privileged -v "$PWD:/work:Z" -w /work \
  docker.io/library/debian:13 bash /work/container-build.sh
rc=$?
set -e
$AS_ROOT chown -R "$OWNER:$OWNER" "$WS"

echo
if [ "$rc" -eq 0 ] && ls ./*.iso >/dev/null 2>&1; then
  echo "SUCCESS:"; ls -lh --time-style='+%F %T' ./*.iso*
  cat "$INC/etc/aksara-build-id"
  echo "At boot, compare with: cat /etc/aksara-build-id"
else
  LOGF=$(ls -t logs/build-*.log 2>/dev/null | head -n 1 || true)
  echo "FAILED (code $rc). Log: ${LOGF:-none}"
  if [ -n "$LOGF" ]; then grep -nE '^E:|ERROR|FAILED|MISSING|Unable to locate|##### ' "$LOGF" | tail -20 || true; fi
  exit 1
fi
