#!/usr/bin/env bash
# fix-v06.sh: repairs the "branding / hooks executed" verification failures (idempotent)
set -euo pipefail
AKSARA_VERSION="${AKSARA_VERSION:-0.9}"
AKSARA_CHANNEL="${AKSARA_CHANNEL-development}"
LABEL="$AKSARA_VERSION${AKSARA_CHANNEL:+ ($AKSARA_CHANNEL)}"
SHORT="$AKSARA_VERSION${AKSARA_CHANNEL:+-dev}"
HOOKS_MODE="live"
CHECK_ONLY=0

say()  { printf '%s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
esc()  { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }
subst() { sed -i "s|@$2@|$(esc "$3")|g" "$1"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK_ONLY=1; shift ;;
    --hooks) [ $# -ge 2 ] || die "--hooks needs live, normal or keep"; HOOKS_MODE="$2"; shift 2 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) die "usage: $0 [--check] [--hooks live|normal|keep]" ;;
  esac
done

resolve_ws() {
  local here home
  if [ -n "${AKSARA_WS:-}" ]; then realpath -m "$AKSARA_WS"; return; fi
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
  if [ -f "$here/auto/config" ]; then printf '%s\n' "$here"; return; fi
  home="$HOME"
  if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  fi
  realpath -m "$home/aksara-os"
}

WS="$(resolve_ws)"
[ -f "$WS/auto/config" ] || die "$WS is not an Aksara OS workspace (auto/config is missing)."
cd "$WS"

OWNER="${SUDO_USER:-$(id -un)}"
INC=config/includes.chroot
BRANDING=$INC/etc/calamares/branding/aksara/branding.desc
QML=$INC/etc/calamares/branding/aksara/show.qml
BK="$WS/backups/fix-$(date +%Y%m%d-%H%M%S)"

bk() {
  local f
  [ "$CHECK_ONLY" -eq 0 ] || return 0
  for f in "$@"; do
    if [ -f "$f" ]; then mkdir -p "$BK/$(dirname "$f")"; cp -a "$f" "$BK/$f"; fi
  done
  return 0
}

HD="live"

consolidate() {
  local from="config/hooks/$1" to="config/hooks/$2" f b moved=0
  [ -d "$from" ] || return 0
  mkdir -p "$to"
  for f in "$from"/*; do
    [ -f "$f" ] || continue
    b="$(basename "$f")"
    if [ -e "$to/$b" ]; then
      if cmp -s "$f" "$to/$b"; then rm -f "$f"; continue; fi
      if [ "$f" -nt "$to/$b" ]; then mv -f "$f" "$to/$b"; else rm -f "$f"; fi
    else
      mv "$f" "$to/$b"
    fi
    moved=$((moved + 1))
  done
  rmdir "$from" 2>/dev/null || true
  say "hooks: $moved file(s) moved $1/ -> $2/"
}

fix_hooks() {
  mkdir -p "$BK/config"
  [ -d config/hooks ] && cp -a config/hooks "$BK/config/hooks"
  consolidate normal live
  mkdir -p "config/hooks/$HD"
  chmod +x config/hooks/"$HD"/*.hook.* 2>/dev/null || true
}

fix_osrelease_hook() {
  local d f H="config/hooks/$HD/0300-os-release.hook.chroot"
  for d in live normal; do
    f="config/hooks/$d/0310-version.hook.chroot"
    if [ -f "$f" ]; then bk "$f"; rm -f "$f"; fi
  done
  cat > "$H" <<'HOOK0300'
#!/bin/sh
set -e
dpkg-divert --local --rename --add /usr/lib/os-release >/dev/null 2>&1 || true
rm -f /usr/lib/os-release /etc/os-release
cat > /usr/lib/os-release <<'OSR'
PRETTY_NAME="Aksara OS @VERSION_LABEL@"
NAME="Aksara OS"
ID=aksara
ID_LIKE="devuan debian"
VERSION="@VERSION_LABEL@"
VERSION_ID="@VERSION_ID@"
VERSION_CODENAME="excalibur"
VARIANT="Merbabu Edition"
VARIANT_ID=merbabu
ANSI_COLOR="38;2;214;190;80"
HOME_URL="https://example.org/aksara-os"
SUPPORT_URL="https://example.org/aksara-os/support"
BUG_REPORT_URL="https://example.org/aksara-os/issues"
OSR
ln -s ../usr/lib/os-release /etc/os-release
printf 'Aksara OS %s \\n \\l\n\n' '@VERSION_LABEL@' > /etc/issue
printf 'Aksara OS %s\n' '@VERSION_LABEL@' > /etc/issue.net
exit 0
HOOK0300
  subst "$H" VERSION_LABEL "$LABEL"
  subst "$H" VERSION_ID "$AKSARA_VERSION"
  chmod +x "$H"
}

fix_branding() {
  if [ ! -f "$BRANDING" ]; then return 0; fi
  bk "$BRANDING" "$QML"
  sed -i -E 's|^( +version: +).*|\1"@VL@"|; s|^( +shortVersion: +).*|\1"@VS@"|; s|^( +versionedName: +).*|\1"Aksara OS @VL@"|; s|^( +shortVersionedName: +).*|\1"Aksara @VS@"|' "$BRANDING"
  subst "$BRANDING" VL "$LABEL"; subst "$BRANDING" VS "$SHORT"
}

fix_autoconfig() {
  bk auto/config build.sh
  sed -i -E "s|--image-name \"aksara-os[^\"]*\"|--image-name \"aksara-os-v${AKSARA_VERSION}\"|" auto/config
  sed -i -E "s|--iso-volume \"AKSARA_OS[^\"]*\"|--iso-volume \"AKSARA_OS_V${AKSARA_VERSION//./_}\"|" auto/config
  printf '%s\n%s\n' "$AKSARA_VERSION" "$LABEL" > .aksara-version
}

mkdir -p "$BK"
fix_hooks
fix_osrelease_hook
fix_branding
fix_autoconfig
echo "=== Fix selesai! Silakan lanjut rebuild. ==="
