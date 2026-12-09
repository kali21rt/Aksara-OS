#!/usr/bin/env bash
# polish-v06.sh: Aksara OS v0.6 polish layer (idempotent, safe to re-run)
#
#   logo       compact Kayon fastfetch logo + aligned layout
#   desktops   Niri, i3, XFCE4 and Cinnamon; Calamares chooser with a preview per desktop
#   plymouth   smaller Kayon, lower on screen, smooth progress bar (assets from your Downloads folder)
#   grub       compact selection box
#   shell      bash stays the default shell; fish is an optional extra package
#   tune       muted earthy palette, Plymouth finishes the bar, GRUB gfxmode, aksara install/search
#   bar        quiet type-led Waybar: text labels instead of an icon row, one accent, a hairline
#   wallpaper  remove the stock Devuan/Debian wallpapers; the Aksara wallpaper is the only default
#   ux         compact GRUB box, Plymouth ring, parallel boot, network/bluetooth in the bar, wofi launcher
#   checks     extra verification in container-build.sh (runs after the ISO rootfs is built)
#   english    translate the Indonesian script messages to English, then audit what is left
#
#   ./polish-v06.sh                 integrate into setup-v0.6.sh, then run every module
#   ./polish-v06.sh --list          list modules
#   ./polish-v06.sh --only a,b      run only these modules
#   ./polish-v06.sh --skip a,b      skip these modules
#   ./polish-v06.sh --from-setup    used by setup-v0.6.sh (module "polish"); do not call by hand
# Env: AKSARA_WS (workspace), PLY_SRC (folder with kayon.png glow.png bar-track.png bar-fill.png)
set -euo pipefail

MODULES="integrate logo desktops plymouth grub shell autologin tune bar wallpaper ux checks english verify"
LOGO_SHA="0ef811bbd12bfc68f14abdb3dc8e7ed4923c382d5b9c91018874dfbf9ef8a0b0"

say()  { printf '%s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
has()  { case ",$1," in *",$2,"*) return 0 ;; esac; return 1; }
esc()  { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }
subst() { sed -i "s|@$2@|$(esc "$3")|g" "$1"; }          # subst FILE KEY VALUE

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

init_env() {
  WS="$(resolve_ws)"
  [ -f "$WS/auto/config" ] || die "$WS is not an Aksara OS workspace (auto/config is missing)."
  cd "$WS"
  command -v python3 >/dev/null || die "python3 is required"
  OWNER="${SUDO_USER:-$(id -un)}"
  REAL_HOME="$HOME"
  if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then REAL_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"; fi
  INC=config/includes.chroot
  SK=$INC/etc/skel/.config
  CAL=$INC/etc/calamares
  TOOLS=tools
  THEME_FF="$INC/usr/share/aksara/themes/batik-malam/fastfetch"
  PLY="$INC/usr/share/plymouth/themes/aksara-kayon"
  GRUBT="$INC/boot/grub/themes/aksara"
  BK="$WS/backups/polish-$(date +%Y%m%d-%H%M%S)"
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  LABEL="0.7 (development)"
  if [ -f .aksara-version ] && [ -n "$(sed -n 2p .aksara-version)" ]; then LABEL="$(sed -n 2p .aksara-version)"; fi
  mkdir -p logs assets "$TOOLS"
  say "Workspace : $WS"
  say "Version   : Aksara OS $LABEL"
}

# ----------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------
bk() {   # bk PATH...: copy files or folders to the backup folder (keeps the relative path)
  local f
  for f in "$@"; do
    if [ -e "$f" ]; then mkdir -p "$BK/$(dirname "$f")"; cp -a "$f" "$BK/$f"; fi
  done
  return 0
}

# repl FILE PAIRSFILE: exact-text replacements. Pairs file format, either
#   <<<<
#   old text (may span lines)
#   ====
#   new text
#   >>>>
# or one line per pair:   old text @@> new text
# The file is replaced atomically (a running bash script keeps reading its old copy).
repl() {
  python3 - "$1" "$2" <<'PYREPL'
import os, re, shutil, sys, tempfile
path, pairs_path = sys.argv[1], sys.argv[2]
src = open(path, encoding="utf-8").read()
text = open(pairs_path, encoding="utf-8").read()
pairs = re.findall(r"<<<<\n(.*?)\n====\n(.*?)\n>>>>", text, re.S)
rest = re.sub(r"<<<<\n.*?\n>>>>", "", text, flags=re.S)
pairs += [tuple(ln.split(" @@> ", 1)) for ln in rest.split("\n") if " @@> " in ln]
out, hit = src, 0
for old, new in pairs:
    if old in out and not (old in new and new in out):   # skip pairs that were already applied
        out = out.replace(old, new)
        hit += 1
if out != src:
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(path)))
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(out)
    shutil.copymode(path, tmp)
    os.replace(tmp, path)
print("%d/%d replacements applied: %s" % (hit, len(pairs), path))
PYREPL
}

setup_files() {   # the main setup script(s): setup-v0.6.sh (your name) or setup-v06.sh
  local f
  for f in setup-v0.6.sh setup-v06.sh; do [ -f "$f" ] && printf '%s\n' "$f"; done
  return 0
}

save_tall_logo() {   # keep the old tall fastfetch logo; the Plymouth placeholder generator reads it
  local L="$THEME_FF/logo.txt"
  [ -f "$L" ] || return 0
  if [ ! -f "$THEME_FF/logo-tall.txt" ] && [ "$(wc -l < "$L")" -ne 22 ]; then
    bk "$L"; cp -a "$L" "$THEME_FF/logo-tall.txt"
  fi
}

# ======================================================================
# 01. INTEGRATE: make setup-v0.6.sh call this script as module "polish"
# ======================================================================
mod_integrate() {
  local f
  mkdir -p "$THEME_FF"
  save_tall_logo
  if [ -z "$(setup_files)" ]; then warn "no setup-v0.6.sh / setup-v06.sh found; nothing to integrate"; return 0; fi
  for f in $(setup_files); do
    bk "$f"
    if ! grep -q '^mod_polish()' "$f"; then
      cat > "$WORK/p.txt" <<'PAIRS'
<<<<
usage() {
  cat <<'USAGE'
Usage: ./setup-
====
mod_polish() {
  # v0.6 polish layer (polish-v06.sh): compact logo, four desktops, Plymouth, GRUB, fish, English messages
  if [ -x ./polish-v06.sh ]; then
    AKSARA_WS="$WS" ./polish-v06.sh --from-setup
  else
    warn "polish-v06.sh not found next to the setup script; skipping the polish layer"
  fi
}

usage() {
  cat <<'USAGE'
Usage: ./setup-
>>>>
PAIRS
      repl "$f" "$WORK/p.txt"
    fi
    cat > "$WORK/p.txt" <<'PAIRS'
<<<<
buildscripts manifest checks"
====
buildscripts polish manifest checks"
>>>>
<<<<
LOGO_SRC="$INC/usr/share/aksara/themes/batik-malam/fastfetch/logo.txt"
====
LOGO_SRC="$INC/usr/share/aksara/themes/batik-malam/fastfetch/logo-tall.txt"
>>>>
<<<<
for s in niri i3 xfce; do chk usr/share/aksara/shortcuts/$s.tsv; done
====
for s in niri i3 xfce cinnamon; do chk usr/share/aksara/shortcuts/$s.tsv; done
>>>>
<<<<
         plymouth xfce4 i3 lightdm calamares python3-pil; do
====
         plymouth xfce4 i3 cinnamon lightdm calamares python3-pil; do
>>>>
PAIRS
    repl "$f" "$WORK/p.txt"
    bash -n "$f" || die "$f has a syntax error after patching; restore it from $BK"
    grep -q 'buildscripts polish manifest checks' "$f" || warn "$f: the MODULES line was not found; add 'polish' after 'buildscripts' by hand"
  done
  say "integrated: the setup script now runs the polish layer as module 'polish' (after buildscripts)"
}

# ======================================================================
# 02. LOGO: compact Kayon for fastfetch
# ======================================================================
mod_logo() {
  local L="$THEME_FF/logo.txt" rows got w
  mkdir -p "$THEME_FF"
  save_tall_logo
  bk "$L" "$THEME_FF/config.jsonc.tmpl"
  # The logo is stored as base64 so the ANSI colour codes survive copy and paste.
  base64 -d > "$L" <<'B64_LOGO'
ICAgICAgICAgICAbWzM4OzI7MjUxOzE2MTs2OW1fG1szODsyOzI1MTsxNjA7NjltQBtbMzg7Mjsy
NTE7MTYxOzY5bV8bWzBtCiAgICAgICAgICAgG1szODsyOzI1MTsxNjA7NjltQEBCG1swbQogICAg
ICAgICAgG1szODsyOzI1MTsxNjA7NjltQBtbMzg7MjsyNTE7MTYxOzY5bUAbWzM4OzI7MjUxOzE2
MDs2OW1XG1szODsyOzI1MTsxNjE7NjltJRtbMzg7MjsyNTE7MTYwOzY5bU0bWzM4OzI7MjUxOzE2
MTs2OW1fG1swbQogICAgICAgIBtbMzg7MjsyNTE7MTYwOzY5bXFAQEAgQExAG1szODsyOzI1MTsx
NjE7NjltLBtbMG0KICAgICAgIBtbMzg7MjsyNTE7MTYwOzY5bWtNG1szODsyOzI1MTsxNjE7Njlt
QBtbMzg7MjsyNTE7MTYwOzY5bUBNG1szODsyOzI1MTsxNjE7NjltXxtbMzg7MjsyNTE7MTYwOzY5
bU1AQE0bWzM4OzI7MjUxOzE2MTs2OW1wG1swbQogICAgICAbWzM4OzI7MjUxOzE2MDs2OW1wQE1N
IEBNVyBNTRtbMzg7MjsyNTE7MTYxOzY5bV9xG1swbQogICAgG1szODsyOzIwMzsxMjU7NDhtLCAb
WzM4OzI7MjUxOzE2MDs2OW0kTBtbMzg7MjsyNTE7MTYxOzY5bUAbWzM4OzI7MjUxOzE2MDs2OW1A
G1szODsyOzI1MTsxNjE7NjltQBtbMzg7MjsyNTE7MTYwOzY5bU1NTUBAG1szODsyOzI1MTsxNjE7
NjltVxtbMzg7MjsyNTE7MTYwOzY5bUBNIBtbMzg7MjsyMDM7MTI2OzQ4bV8bWzBtCiAgIBtbMzg7
MjsyMDM7MTI1OzQ4bXEbWzM4OzI7MjAyOzEyNTs0OG1AQBtbMzg7MjsyMTI7MTMyOzUybV8bWzM4
OzI7MjUxOzE2MDs2OW1NV0BeVxtbMzg7MjsyNTE7MTYxOzY5bV8bWzM4OzI7MjUxOzE2MDs2OW1A
XkBXXhtbMzg7MjsyMDk7MTMwOzUxbV8bWzM4OzI7MjAyOzEyNTs0OG1AQBtbMzg7MjsyMDM7MTI1
OzQ4bXAbWzBtCiAgG1szODsyOzIwMzsxMjU7NDhtQBtbMzg7MjsyMDI7MTI1OzQ4bU0bWzM4OzI7
MjAzOzEyNTs0OG1eIBtbMzg7MjsyMDI7MTI1OzQ4bU1AdxtbMzg7MjsyMTk7MTM3OzU1bV8bWzM4
OzI7MjQ1OzE1Njs2N21eG1szODsyOzI1MTsxNjA7NjltQEBAG1szODsyOzI0NDsxNTU7NjZtXhtb
Mzg7MjsyMTc7MTM2OzU0bV8bWzM4OzI7MjAyOzEyNTs0OG13QE0gXk0bWzM4OzI7MjAzOzEyNTs0
OG1MG1swbQogG1szODsyOzIwMzsxMjU7NDhtQBtbMzg7MjsyMDI7MTI1OzQ4bU0bWzM4OzI7MjA0
OzEyNjs0OG1fIBtbMzg7MjsyMDM7MTI2OzQ4bSwbWzM4OzI7MjAzOzEyNTs0OG1fG1szODsyOzIw
NDsxMjY7NDhtXyAgIBtbMzg7MjsyNDk7MTU5OzY4bUobWzM4OzI7MjUxOzE2MDs2OW1AG1szODsy
OzI0OTsxNTk7NjhtTCAgIBtbMzg7MjsyMDQ7MTI2OzQ4bV8bWzM4OzI7MjAzOzEyNTs0OG1fG1sz
ODsyOzIwMzsxMjY7NDhtLCAbWzM4OzI7MjAzOzEyNTs0OG1fG1szODsyOzIwMjsxMjU7NDhtQBtb
Mzg7MjsyMDM7MTI1OzQ4bUwbWzBtChtbMzg7MjsxNjg7ODU7M20sG1szODsyOzIwMjsxMjU7NDht
QBtbMzg7MjsyMDM7MTI1OzQ4bUAbWzM4OzI7MjAyOzEyNTs0OG1NQBtbMzg7MjsyMDM7MTI1OzQ4
bXAbWzM4OzI7MjAyOzEyNTs0OG1eQEBXG1szODsyOzIwMzsxMjU7NDhtTSAbWzM4OzI7MjUxOzE2
MDs2OW1AIBtbMzg7MjsyMDM7MTI1OzQ4bU0bWzM4OzI7MjAyOzEyNTs0OG1XQEAbWzM4OzI7MjAz
OzEyNTs0OG1ecRtbMzg7MjsyMDI7MTI1OzQ4bUBNG1szODsyOzIwMzsxMjU7NDhtQBtbMzg7Mjsy
MDI7MTI1OzQ4bUAbWzM4OzI7MTY4Ozg0OzFtLBtbMG0KG1szODsyOzE2Njs4MzsxbUAbWzM4OzI7
MTk1OzExNjszOG1NG1szODsyOzIwMjsxMjU7NDhtQEBXG1szODsyOzE4NTsxMDQ7MjVtXyAbWzM4
OzI7MjAyOzEyNTs0OG1AG1szODsyOzIwMzsxMjU7NDhtTCAgIBtbMzg7MjsyNTE7MTYxOzY5bUAg
ICAbWzM4OzI7MjAzOzEyNTs0OG1KfSAbWzM4OzI7MTg3OzEwNzsyN21AG1szODsyOzIwMjsxMjU7
NDhtQEBAG1szODsyOzE5MjsxMTM7MzVtQBtbMzg7MjsxNjY7ODM7MW1AG1swbQobWzM4OzI7MTY2
OzgzOzFtQE0bWzM4OzI7MTY4Ozg1OzNtXxtbMzg7MjsxNzc7OTU7MTNtXxtbMzg7MjsxNjY7ODM7
MW1AQBtbMzg7MjsxNjc7ODM7MW1fG1szODsyOzE3Njs5NDsxM21fG1szODsyOzE2Nzs4MzsxbXEb
WzM4OzI7MTY2OzgzOzFtQCAgG1szODsyOzI1MTsxNjE7NjltQCAgG1szODsyOzE2Njs4MzsxbUAb
WzM4OzI7MTY3OzgzOzFtPhtbMzg7MjsxNzY7OTQ7MTNtXxtbMzg7MjsxNjc7ODM7MW1kG1szODsy
OzE2Njs4MzsxbUBAG1szODsyOzE3ODs5NjsxNG1fG1szODsyOzE2Nzs4NDsybV8bWzM4OzI7MTY2
OzgzOzFtTSMbWzBtCiAbWzM4OzI7MTY3OzgzOzFtVxtbMzg7MjsxNjY7ODM7MW1AG1szODsyOzE2
Nzs4MzsxbV4bWzM4OzI7MTY2OzgzOzFtVxtbMzg7MjsxNjc7ODM7MW1eG1szODsyOzE2Njs4Mzsx
bUBNTRtbMzg7MjsxNjc7ODM7MW1fG1szODsyOzE2Njs4MzsxbUAbWzM4OzI7MTg0Ozk5OzE0bU0b
WzM4OzI7MjUxOzE2MTs2OW1AG1szODsyOzE3Mzs4OTs2bWQbWzM4OzI7MTY2OzgzOzFtcBtbMzg7
MjsxNjc7ODM7MW1fTRtbMzg7MjsxNjY7ODM7MW1XQF5XG1szODsyOzE2Nzs4MzsxbSobWzM4OzI7
MTY2OzgzOzFtQBtbMzg7MjsxNjc7ODM7MW1XG1swbQogIBtbMzg7MjsxNjc7ODM7MW1eG1szODsy
OzE2Njs4MzsxbVdAG1szODsyOzE2Nzs4MzsxbU0ufk0bWzM4OzI7MTY2OzgzOzFtTRtbMzg7Mjsx
Njc7ODM7MW0mIBtbMzg7MjsyNTE7MTYxOzY5bUAgG1szODsyOzE2Nzs4MzsxbVcbWzM4OzI7MTY2
OzgzOzFtTRtbMzg7MjsxNjc7ODM7MW1NfkMbWzM4OzI7MTY2OzgzOzFtTUBXG1swbQogICAbWzM4
OzI7MTY3OzgzOzFtQBtbMzg7MjsxNjY7ODM7MW19cRtbMzg7MjsxNjc7ODM7MW1DIBtbMzg7Mjsx
NTg7Nzg7Mm0qICAgG1szODsyOzE1ODs4NTs0MG1xICAgG1szODsyOzE1ODs3ODsybSogG1szODsy
OzE2Nzs4MzsxbU0bWzM4OzI7MTY2OzgzOzFtcEAbWzM4OzI7MTY3OzgzOzFtTBtbMG0KICAgG1sz
ODsyOzE2Njs4MzsxbSR9G1szODsyOzE2Nzs4MzsxbUBfIBtbMzg7MjsxNTg7NjI7MzZtVxtbMzg7
MjsxNTg7NjI7MzdtQEAbWzM4OzI7MTU4OzYyOzM2bUAbWzM4OzI7MTU4OzYyOzM3bUAbWzM4OzI7
MTU4OzYyOzM2bUAbWzM4OzI7MTU4OzYyOzM3bUBAVyAbWzM4OzI7MTY2OzgzOzFtX0JAG1szODsy
OzE2Nzs4MzswbUwbWzBtCiAgIBtbMzg7MjsxNjY7ODM7MW1eV0AbWzM4OzI7MTY3OzgzOzFtQBtb
Mzg7MjsxNjY7ODM7MW1AG1szODsyOzE1ODs3ODsybXcbWzM4OzI7MTU4Ozc1OzltQBtbMzg7Mjsx
NTg7NzM7MTRtQBtbMzg7MjsxNTg7NjQ7MzFtTRtbMzg7MjsxNTg7NjI7MzdtQBtbMzg7MjsxNTg7
NjU7MzBtTRtbMzg7MjsxNTg7NzM7MTNtQBtbMzg7MjsxNTg7NzU7OG1AG1szODsyOzE1OTs3OTsy
bXcbWzM4OzI7MTY2OzgzOzFtQBtbMzg7MjsxNjc7ODM7MW1AG1szODsyOzE2Njs4MzsxbXdNG1sw
bQogICAgICAgIBtbMzg7MjsxNjc7ODM7MW1XG1szODsyOzE2Njs4MzsxbUBXG1szODsyOzE1ODs3
Njs1bU0bWzM4OzI7MTU4OzYyOzM2bUAbWzM4OzI7MTU4Ozc4OzJtXhtbMzg7MjsxNjY7ODM7MW1A
QEwbWzBtCiAgICAgICAgICAgIBtbMzg7MjsxNTg7NjI7MzZtfBtbMG0KICAgICAgICAgICAgG1sz
ODsyOzE1ODs2MjszNm18G1swbQogICAgICAgICAgICAbWzM4OzI7MTU4OzYyOzM2bXwbWzBtCg==
B64_LOGO
  rows="$(wc -l < "$L")"
  got="$(sha256sum "$L" | cut -d' ' -f1)"
  if [ "$rows" -ne 22 ] || [ "$got" != "$LOGO_SHA" ]; then
    die "logo data is damaged (rows=$rows). Delete polish-v06.sh and paste it again."
  fi
  w="$(python3 - "$L" <<'PYW'
import re, sys
rows = open(sys.argv[1], encoding="utf-8").read().rstrip("\n").split("\n")
print(max(len(re.sub(r"\x1b\[[0-9;]*m", "", r)) for r in rows))
PYW
)"
  cp -f "$L" assets/kayon-compact.txt

  cat > "$THEME_FF/config.jsonc.tmpl" <<'FFTMPL'
{
  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
  "logo": {
    "type": "file-raw",
    "source": "~/.config/fastfetch/aksara-logo.txt",
    "width": @LW@,
    "height": @LH@,
    "padding": { "top": 0, "left": 1, "right": 3 }
  },
  "display": {
    "separator": "  ",
    "color": {
      "keys": "{{palette.primary}}",
      "title": "{{palette.secondary}}",
      "separator": "{{palette.muted}}"
    }
  },
  "modules": [
    "break", "break", "break", "break",
    "title",
    "break",
    { "type": "os",       "key": "os      ", "keyColor": "{{palette.primary}}" },
    { "type": "kernel",   "key": "kernel  ", "keyColor": "{{palette.primary}}" },
    { "type": "uptime",   "key": "uptime  ", "keyColor": "{{palette.gold_dark}}" },
    { "type": "shell",    "key": "shell   ", "keyColor": "{{palette.gold_dark}}" },
    { "type": "wm",       "key": "wm      ", "keyColor": "{{palette.secondary}}" },
    { "type": "terminal", "key": "term    ", "keyColor": "{{palette.secondary}}" },
    { "type": "cpu",      "key": "cpu     ", "keyColor": "{{palette.accent}}" },
    { "type": "memory",   "key": "memory  ", "keyColor": "{{palette.accent}}" },
    { "type": "disk",     "key": "disk    ", "keyColor": "{{palette.muted}}", "folders": "/" },
    "break",
    { "type": "colors", "symbol": "circle" }
  ]
}
FFTMPL
  subst "$THEME_FF/config.jsonc.tmpl" LW "$w"
  subst "$THEME_FF/config.jsonc.tmpl" LH "$rows"
  # a copy already placed in the skeleton must not keep the old tall logo
  if [ -f "$SK/fastfetch/aksara-logo.txt" ]; then bk "$SK/fastfetch/aksara-logo.txt"; cp -f "$L" "$SK/fastfetch/aksara-logo.txt"; fi
  if [ -f "$SK/fastfetch/config.jsonc" ]; then
    warn "$SK/fastfetch/config.jsonc is a rendered copy of the old layout; delete it so the theme hook renders the new template."
  fi
  say "logo: $rows rows x $w columns, fastfetch layout aligned (4 leading breaks centre the info block)"
}

# ======================================================================
# 03. DESKTOPS: Niri, i3, XFCE4, Cinnamon + Calamares chooser with previews
# ======================================================================
mod_desktops() {
  local PREV="$INC/usr/share/aksara/previews" D="$INC/usr/share/aksara/shortcuts" K="$INC/usr/local/bin/aksara-keys"
  local MODD="$INC/usr/local/lib/calamares/modules/aksaradesktop" APPLY="$INC/usr/local/sbin/aksara-apply-desktop"
  local CHOOSER="$CAL/modules/packagechooser_desktop.conf"
  mkdir -p "$D" "$CAL/modules" "$MODD" "$INC/usr/local/sbin" config/package-lists
  bk "$CHOOSER" "$MODD" "$APPLY" "$K" config/package-lists/aksara-cinnamon.list.chroot

  # --- packages (Cinnamon is the fourth desktop; i3 and XFCE4 come from the main list)
  cat > config/package-lists/aksara-cinnamon.list.chroot <<'EOF_PKG'
# Aksara OS: Cinnamon desktop, bundled offline. It is removed on the installed
# system when another desktop is chosen in the installer.
cinnamon
nemo
gnome-terminal
EOF_PKG

  # --- the chooser is text-only: no preview images (generic wireframes read as filler)
  rm -rf "$PREV"

  # --- chooser page: four desktops, text-only: no preview images
  cat > "$CHOOSER" <<'EOF_CHOOSER'
---
# Aksara OS desktop chooser (Calamares packagechooser, instance "desktop").
# All four desktops ship inside the ISO. The aksaradesktop job keeps the chosen one
# on the installed system and sets it as the default login session.
# Text-only: no preview images.
mode: required
method: legacy
id: desktop
default: niri
labels:
    step: "Desktop"
items:
    - id: niri
      name: "Niri (default)"
      description: "Scrollable-tiling Wayland compositor. The flagship Aksara OS desktop with Waybar, Fuzzel and Alacritty."
    - id: i3
      name: "i3 Window Manager"
      description: "Classic keyboard-driven tiling window manager on X11. Light and predictable."
    - id: xfce
      name: "XFCE4"
      description: "Traditional point-and-click desktop environment. Friendly and stable."
    - id: cinnamon
      name: "Cinnamon"
      description: "Familiar desktop with a bottom panel and a full-featured menu."
EOF_CHOOSER

  # --- Calamares job: read the choice and apply it on the target system
  cat > "$MODD/module.desc" <<'EOF_DESC'
---
type:       "job"
name:       "aksaradesktop"
interface:  "python"
script:     "main.py"
EOF_DESC
  cat > "$MODD/main.py" <<'EOF_MAIN'
# -*- coding: utf-8 -*-
# Aksara OS: apply the desktop chosen on the packagechooser page.
# All four desktops ship inside the ISO, so nothing needs the network:
# the unchosen ones are removed and the default session is set.
import libcalamares
from libcalamares.utils import target_env_call, warning, debug

VALID = ("niri", "i3", "xfce", "cinnamon")


def pretty_name():
    return "Applying desktop selection"


def run():
    raw = libcalamares.globalstorage.value("packagechooser_desktop")
    if isinstance(raw, (list, tuple)):
        raw = raw[0] if raw else ""
    choice = str(raw or "").replace(";", ",").split(",")[0].strip()
    if choice not in VALID:
        warning("aksaradesktop: unknown choice %r, using niri" % choice)
        choice = "niri"
    debug("aksaradesktop: choice = " + choice)
    rc = target_env_call(["/usr/local/sbin/aksara-apply-desktop", choice])
    if rc != 0:
        warning("aksaradesktop: apply script returned %s (installation continues)" % rc)
    return None
EOF_MAIN

  cat > "$APPLY" <<'EOF_APPLY'
#!/bin/sh
# Called by the Calamares 'aksaradesktop' job inside the installed system.
# usage: aksara-apply-desktop <niri|i3|xfce|cinnamon>
choice="${1:-niri}"
case "$choice" in
  niri|i3|xfce|cinnamon) ;;
  *) echo "unknown desktop '$choice', using niri" >&2; choice=niri ;;
esac
exec >>/var/log/aksara-desktop.log 2>&1
echo "== apply desktop: $choice ($(date)) =="
export DEBIAN_FRONTEND=noninteractive

NIRI_PKGS="waybar fuzzel swaylock swaybg mako-notifier wofi foot"
I3_PKGS="i3 i3-wm i3status i3lock rofi feh arandr dunst"
XFCE_PKGS="xfce4 xfce4-goodies xfce4-session xfce4-panel xfce4-settings xfwm4 xfdesktop4 xfce4-terminal"
CINNAMON_PKGS="cinnamon cinnamon-session cinnamon-control-center cinnamon-screensaver muffin nemo gnome-terminal"

only_installed() {
  for p in "$@"; do
    if dpkg -s "$p" >/dev/null 2>&1; then printf '%s ' "$p"; fi
  done
}

purge_set() {
  list=$(only_installed "$@")
  [ -n "$list" ] || return 0
  # shellcheck disable=SC2086
  apt-get purge -y $list || echo "warning: purge failed: $list"
}

if [ "$choice" != niri ]; then
  # shellcheck disable=SC2086
  purge_set $NIRI_PKGS
  rm -f /usr/local/bin/niri /usr/local/bin/aksara-niri-session \
        /usr/share/wayland-sessions/niri.desktop /usr/share/xdg-desktop-portal/niri-portals.conf
fi
if [ "$choice" != i3 ]; then
  # shellcheck disable=SC2086
  purge_set $I3_PKGS
fi
if [ "$choice" != xfce ]; then
  # shellcheck disable=SC2086
  purge_set $XFCE_PKGS
fi
if [ "$choice" != cinnamon ]; then
  # shellcheck disable=SC2086
  purge_set $CINNAMON_PKGS
fi

# default session; the main lightdm.conf wins over conf.d, so drop competing keys there
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/50-aksara-default-session.conf <<LDMCONF
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=$choice
LDMCONF
rm -f /etc/lightdm/lightdm.conf.d/99-aksara-default-session.conf
if [ -f /etc/lightdm/lightdm.conf ]; then
  sed -i '/^user-session=/d;/^autologin-session=/d' /etc/lightdm/lightdm.conf
fi
echo "== done =="
exit 0
EOF_APPLY
  chmod +x "$APPLY"

  # --- shortcut viewer (Super+Slash) learns Cinnamon
  cat > "$D/cinnamon.tsv" <<'EOF_KEYS'
## Cinnamon defaults (change them in System Settings > Keyboard > Shortcuts)
Super | Open the menu
Super+E | File manager
Ctrl+Alt+T | Terminal
Alt+F2 | Run a command
Alt+Tab | Switch windows
Ctrl+Alt+Left/Right | Switch workspace
Super+D | Show the desktop
Super+Left/Right | Tile window left or right
Super+Up | Maximize window
Ctrl+Alt+L | Lock the screen
Print | Screenshot
EOF_KEYS
  if [ -f "$K" ]; then
    cat > "$WORK/p.txt" <<'PAIRS'
<<<<
    for name in ("niri", "i3", "xfce"):
====
    for name in ("niri", "i3", "xfce", "cinnamon"):
>>>>
<<<<
    if running("xfce4-session"):
        return "xfce"
====
    if running("cinnamon-session"):
        return "cinnamon"
    if running("xfce4-session"):
        return "xfce"
>>>>
<<<<
choices=["niri", "i3", "xfce"]
====
choices=["niri", "i3", "xfce", "cinnamon"]
>>>>
<<<<
shortcut viewer for Niri, i3 and XFCE (Super+Slash)
====
shortcut viewer for Niri, i3, XFCE and Cinnamon (Super+Slash)
>>>>
PAIRS
    repl "$K" "$WORK/p.txt"
  else
    warn "$K not found; run setup-v0.6.sh (module keys) and then this script again"
  fi

  if [ -f "$CAL/settings.conf" ]; then
    grep -q 'packagechooser@desktop' "$CAL/settings.conf" || warn "settings.conf has no 'packagechooser@desktop' step: the chooser page will not show"
    grep -q '^ *- aksaradesktop' "$CAL/settings.conf" || warn "settings.conf has no 'aksaradesktop' exec step: the choice will not be applied"
  else
    warn "$CAL/settings.conf not found"
  fi
  say "desktops: niri, i3, xfce, cinnamon; text-only chooser (no preview images); Cinnamon package list added"
  say "note: Cinnamon adds roughly 300 to 500 MB to the squashfs; the target is about 2.5 GB, so check the size line of the build"
}

# ======================================================================
# 04. PLYMOUTH: smaller Kayon, lower on screen, smooth progress bar
# ======================================================================
find_ply_src() {
  local c
  for c in "${PLY_SRC:-}" "$WS/assets/plymouth-fix" "$WS/assets/aksara-kayon" \
           "$REAL_HOME/Downloads/aksara-kayon-plymouth (1)/aksara-kayon" \
           "$REAL_HOME/Downloads/aksara-kayon-plymouth/aksara-kayon" \
           "$REAL_HOME/Downloads/aksara-kayon"; do
    [ -n "$c" ] || continue
    if [ -f "$c/kayon.png" ] && [ -f "$c/glow.png" ] && [ -f "$c/bar-track.png" ] && [ -f "$c/bar-fill.png" ]; then
      printf '%s\n' "$c"; return 0
    fi
  done
  return 1
}

mod_plymouth() {
  local SRC f
  mkdir -p "$PLY"
  if SRC="$(find_ply_src)"; then
    bk "$PLY" assets/plymouth/kayon.png
    for f in kayon.png glow.png bar-track.png bar-fill.png; do cp -f "$SRC/$f" "$PLY/$f"; done
    mkdir -p assets/plymouth
    cp -f "$SRC/kayon.png" assets/plymouth/kayon.png          # keeps the new emblem when setup runs again
    say "plymouth: assets copied from $SRC"
  elif [ -f "$PLY/glow.png" ] && [ -f "$PLY/bar-fill.png" ] && [ -f "$PLY/bar-track.png" ] && [ -f "$PLY/kayon.png" ]; then
    say "plymouth: assets already in the theme folder; only the script is refreshed"
  else
    warn "plymouth: asset folder not found, so the Plymouth fix was NOT applied."
    warn "  Copy the folder that holds kayon.png glow.png bar-track.png bar-fill.png to $WS/assets/plymouth-fix"
    warn "  (or run: PLY_SRC=/path/to/aksara-kayon ./polish-v06.sh --only plymouth). It is the folder in your screenshot;"
    warn "  that path is on the Kali machine, so copy it over to this computer first."
    return 0
  fi

  cat > "$PLY/aksara-kayon.plymouth" <<'EOF_PLYM'
[Plymouth Theme]
Name=Aksara Kayon
Description=Aksara OS boot splash: small Kayon, dim aura, smooth progress bar
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/aksara-kayon
ScriptFile=/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script
EOF_PLYM

  cat > "$PLY/aksara-kayon.script" <<'EOF_PLYS'
# aksara-kayon.script: Aksara OS boot splash (Kayon / gunungan)
# Everything is a fraction of the screen, so it scales on any display.
# The upper half stays empty on purpose: the firmware vendor logo
# (Acer, Lenovo, ASUS, ...) is shown there before the splash starts.

# ---------------------------------------------------------------- tunables --
KAYON_HEIGHT_FRAC     = 0.20;   # Kayon height / screen height
KAYON_CENTER_Y_FRAC   = 0.62;   # vertical centre of the Kayon (0 = top)
GLOW_SIZE_MULT        = 1.6;    # aura size relative to the Kayon
GLOW_ALPHA_MIN        = 0.08;   # dim aura with a gentle pulse
GLOW_ALPHA_MAX        = 0.18;
BAR_WIDTH_FRAC        = 0.14;   # progress bar width / screen width
BAR_GAP_FRAC          = 0.035;  # gap between Kayon and bar / screen height
EXPECTED_BOOT_SECONDS = 25;     # the bar reaches about 85% after this long
FPS                   = 50;     # Plymouth script refresh rate

# -------------------------------------------------------------- background --
Window.SetBackgroundTopColor(0.0, 0.0, 0.0);
Window.SetBackgroundBottomColor(0.0, 0.0, 0.0);

screen_w = Window.GetWidth();
screen_h = Window.GetHeight();
center_x = screen_w / 2;

# ------------------------------------------------------------------ kayon ---
kayon_src = Image("kayon.png");
kayon_h   = Math.Int(screen_h * KAYON_HEIGHT_FRAC);
kayon_w   = Math.Int(kayon_src.GetWidth() * kayon_h / kayon_src.GetHeight());
kayon_cy  = Math.Int(screen_h * KAYON_CENTER_Y_FRAC);
kayon_img = kayon_src.Scale(kayon_w, kayon_h);
kayon_sprite = Sprite(kayon_img);
kayon_sprite.SetPosition(center_x - kayon_w / 2, kayon_cy - kayon_h / 2, 20);

glow_src = Image("glow.png");
glow_h   = Math.Int(kayon_h * GLOW_SIZE_MULT);
glow_w   = Math.Int(glow_src.GetWidth() * glow_h / glow_src.GetHeight());
glow_img = glow_src.Scale(glow_w, glow_h);
glow_sprite = Sprite(glow_img);
glow_sprite.SetPosition(center_x - glow_w / 2, kayon_cy - glow_h / 2, 10);
glow_sprite.SetOpacity(GLOW_ALPHA_MIN);

# -------------------------------------------------------------- loading bar --
bar_w = Math.Int(screen_w * BAR_WIDTH_FRAC);
if (bar_w < 160) {
  bar_w = 160;
}
bar_h = Math.Int(screen_h * 0.006);
if (bar_h < 4) {
  bar_h = 4;
}
bar_x = Math.Int(center_x - bar_w / 2);
bar_y = Math.Int(kayon_cy + kayon_h / 2 + screen_h * BAR_GAP_FRAC);

track_src = Image("bar-track.png");
track_img = track_src.Scale(bar_w, bar_h);
track_sprite = Sprite(track_img);
track_sprite.SetPosition(bar_x, bar_y, 30);

fill_src = Image("bar-fill.png");
fill_sprite = Sprite();
fill_sprite.SetPosition(bar_x, bar_y, 31);
fill_width = 0;

# ----------------------------------------------------------- progress logic --
# Plymouth only reports progress based on earlier boots, which is why a plain
# "bar = progress" freezes half way on a live system. Instead the bar follows a
# time-based curve that never stops, is pushed forward by the real progress when
# that is ahead, never moves backwards, and is eased on every frame.
frame_count     = 0;
real_progress   = 0.0;
target_progress = 0.0;
shown_progress  = 0.0;
finishing       = 0;     # set when the boot is complete: run the bar to 100%

fun max2(a, b) {
  if (a > b) {
    return a;
  }
  return b;
}

fun creep_curve(seconds) {
  local.x = seconds / EXPECTED_BOOT_SECONDS;
  if (local.x < 1) {
    return 0.85 * local.x * (2 - local.x);
  }
  local.extra = (local.x - 1) * 0.5;
  return 0.85 + 0.13 * local.extra / (1 + local.extra);
}

fun set_fill(fraction) {
  local.w = Math.Int(bar_w * fraction);
  if (local.w < 1) {
    local.w = 1;
  }
  if (local.w != fill_width) {
    fill_width = local.w;
    fill_sprite.SetImage(fill_src.Scale(local.w, bar_h));
  }
}

fun boot_progress_cb(duration, progress) {
  real_progress = progress;
}
Plymouth.SetBootProgressFunction(boot_progress_cb);

fun refresh_cb() {
  frame_count = frame_count + 1;
  local.wanted = max2(creep_curve(frame_count / FPS), real_progress * 0.97);
  if (local.wanted > target_progress) {
    target_progress = local.wanted;
  }
  if (finishing) {
    target_progress = 1.0;
    shown_progress = shown_progress + (1.0 - shown_progress) * 0.18;
  } else {
    if (target_progress > 0.995) {
      target_progress = 0.995;
    }
    shown_progress = shown_progress + (target_progress - shown_progress) * 0.04;
  }
  set_fill(shown_progress);

  local.pulse = (Math.Sin(frame_count * 0.05) + 1) / 2;
  glow_sprite.SetOpacity(GLOW_ALPHA_MIN + (GLOW_ALPHA_MAX - GLOW_ALPHA_MIN) * local.pulse);
}
Plymouth.SetRefreshFunction(refresh_cb);

fun status_cb(status) {
  if (status == "complete") {
    finishing = 1;
  }
}
Plymouth.SetUpdateStatusFunction(status_cb);

fun quit_cb() {
  set_fill(1.0);
}
Plymouth.SetQuitFunction(quit_cb);

# ----------------------------------------------------------- status message --
msg_sprite = Sprite();
fun message_cb(text) {
  local.img = Image.Text(text, 0.71, 0.61, 0.38);
  msg_sprite.SetImage(local.img);
  msg_sprite.SetPosition(Math.Int(center_x - local.img.GetWidth() / 2), bar_y + 40, 40);
}
Plymouth.SetMessageFunction(message_cb);

# ---------------------------------------------- disk-encryption passphrase ---
pw_sprite = Sprite();
fun password_cb(prompt, bullets) {
  local.stars = "";
  for (i = 0; i < bullets; i += 1) {
    local.stars = local.stars + "*";
  }
  local.img = Image.Text(prompt + "  " + local.stars, 0.71, 0.61, 0.38);
  pw_sprite.SetImage(local.img);
  pw_sprite.SetPosition(Math.Int(center_x - local.img.GetWidth() / 2), bar_y + 70, 40);
  pw_sprite.SetOpacity(1);
}
Plymouth.SetDisplayPasswordFunction(password_cb);

fun normal_cb() {
  pw_sprite.SetOpacity(0);
}
Plymouth.SetDisplayNormalFunction(normal_cb);
EOF_PLYS
  chmod 644 "$PLY"/*
  if ! grep -q 'splash' auto/config; then warn "auto/config has no 'splash' boot parameter; add it to --bootappend-live"; fi
  say "plymouth: Kayon 20% of the screen height, centred at 62%; bar right below it; top half left free"
}

# ======================================================================
# 05. GRUB: compact selection box
# ======================================================================
mod_grub() {
  local G="$TOOLS/make-grub-theme.py" n
  if [ ! -f "$G" ]; then warn "$G not found; run setup-v0.6.sh (module grub) first"; return 0; fi
  bk "$G" "$GRUBT/theme.txt"
  cat > "$WORK/p.txt" <<'PAIRS'
<<<<
    left = 50%-300
    top = 41%
    width = 600
    height = 34%
====
    left = 50%-190
    top = 41%
    width = 380
    height = 28%
>>>>
<<<<
    item_height = 44
    item_padding = 14
    item_spacing = 8
====
    item_height = 32
    item_padding = 10
    item_spacing = 6
>>>>
<<<<
pieces("menu", out, 20,
====
pieces("menu", out, 14,
>>>>
<<<<
pieces("select", out, 10,
====
pieces("select", out, 8,
>>>>
PAIRS
  n="$(repl "$G" "$WORK/p.txt" | sed -n 's|^\([0-9]*\)/.*|\1|p')"
  mkdir -p "$GRUBT"
  python3 "$G" "$GRUBT" "Aksara OS" "$LABEL" assets/plymouth/kayon.png >/dev/null
  if ! grep -q 'width = 380' "$GRUBT/theme.txt"; then
    # the generator was customised: patch the generated theme.txt directly
    python3 - "$GRUBT/theme.txt" <<'PY_GRUB'
import re, sys
path = sys.argv[1]
txt = open(path, encoding="utf-8").read()
m = re.search(r"(\+\s*boot_menu\s*\{)(.*?)(\n\s*\})", txt, re.S)
if not m:
    print("WARNING: no boot_menu block in %s" % path)
    sys.exit(0)
body = m.group(2)
for key, val in (("left", "50%-190"), ("width", "380"), ("height", "28%"),
                 ("item_height", "32"), ("item_padding", "10"), ("item_spacing", "6")):
    pat = re.compile(r"^([ \t]*)%s[ \t]*=.*$" % key, re.M)
    body = pat.sub(lambda mm: "%s%s = %s" % (mm.group(1), key, val), body, count=1)
open(path, "w", encoding="utf-8").write(txt[:m.start(2)] + body + txt[m.end(2):])
PY_GRUB
  fi
  say "grub: selection box 380 px wide, 32 px rows, 8 px rounded corners (generator patched: ${n:-0}/4)"
}

# ======================================================================
# 06. SHELL: bash stays the default, fish is optional
# ======================================================================
mod_shell() {
  local U="$CAL/modules/users.conf"
  bk config/package-lists/aksara-fish.list.chroot "$INC/etc/fish/conf.d/aksara.fish" "$U"
  cat > config/package-lists/aksara-fish.list.chroot <<'EOF_FISHPKG'
# Optional interactive shell with autosuggestions. NOT the login shell.
fish
EOF_FISHPKG
  mkdir -p "$INC/etc/fish/conf.d"
  cat > "$INC/etc/fish/conf.d/aksara.fish" <<'EOF_FISH'
# Aksara OS: optional fish defaults. bash remains the system and login shell.
# Try it with `fish`; make it your login shell with `chsh -s /usr/bin/fish`.
if status is-interactive
    set -g fish_greeting
    set -g fish_color_autosuggestion 8a6a4a
    set -g fish_color_command d6be50
    set -g fish_color_param d6761e
    set -g fish_color_quote c4a03e
    set -g fish_color_error ff6b5a
end
EOF_FISH
  if [ -f "$U" ] && grep -q '^userShell:' "$U"; then
    sed -i 's|^userShell:.*|userShell: /bin/bash|' "$U"
    say "shell: Calamares users.conf userShell = /bin/bash"
  fi
  say "shell: bash is the default; fish is installed as an extra package (config in /etc/fish/conf.d/aksara.fish)"
}

# ======================================================================
# 06b. AUTOLOGIN: log in automatically on the live medium ONLY
# ======================================================================
mod_autologin() {
  local SVC="$INC/etc/init.d/aksara-live-autologin" RL="$INC/etc/runlevels/default"
  mkdir -p "$INC/etc/init.d" "$RL"
  bk "$SVC" "$RL/aksara-live-autologin"
  cat > "$SVC" <<'EOF_SVC'
#!/sbin/openrc-run
# aksara-live-autologin: enable LightDM autologin on the live medium ONLY.
# The LightDM drop-in is written at boot, so it never exists in the squashfs and never
# reaches an installed system (no boot=live on its kernel command line = nothing happens).
description="Automatic login on the Aksara OS live medium"

depend() {
	before lightdm display-manager
	after live-config
}

start() {
	grep -qw 'boot=live' /proc/cmdline || return 0
	live_user=aksara
	for arg in $(cat /proc/cmdline); do
		case "$arg" in
			username=*|live-config.username=*) live_user="${arg#*=}" ;;
		esac
	done
	[ -n "$live_user" ] || live_user=aksara
	mkdir -p /etc/lightdm/lightdm.conf.d
	printf '[Seat:*]\nautologin-user=%s\nautologin-user-timeout=0\n' "$live_user" \
		> /etc/lightdm/lightdm.conf.d/40-aksara-live-autologin.conf
	einfo "live autologin enabled for $live_user"
	return 0
}
EOF_SVC
  chmod 755 "$SVC"
  ln -sfn /etc/init.d/aksara-live-autologin "$RL/aksara-live-autologin"
  rm -f "$INC/etc/lightdm/lightdm.conf.d/40-aksara-live-autologin.conf"   # must never be baked into the image
  say "autologin: OpenRC service aksara-live-autologin enabled (writes the LightDM drop-in only when booted with boot=live)"
}

# ======================================================================
# 06c. TUNE: muted earthy palette, graceful Plymouth finish, GRUB mode, aksara install/search
# ======================================================================
mod_tune() {
  local H G
  G="$TOOLS/make-grub-theme.py"
  T_WS="$WS" T_INC="$INC" T_BK="$BK" T_GRUBT="$GRUBT" T_PLY="$PLY" \
    python3 - $(setup_files) <<'PY_TUNE'
import colorsys, glob, os, re, shutil, sys, tempfile

INC, BKD = os.environ["T_INC"], os.environ["T_BK"]
GRUBT, PLY = os.environ["T_GRUBT"], os.environ["T_PLY"]
SETUPS = [p for p in sys.argv[1:] if os.path.isfile(p)]
changed = []

# vivid Kayon colors -> grounded, earthy ones (charcoal, aged copper, wood)
COLORS = {
    "#1a0f08": "#17130f",   # background: charcoal
    "#2b1a0e": "#241d17",   # raised surface: dark wood
    "#f1e3c0": "#d8ccb4",   # text: aged paper
    "#d6be50": "#b49c62",   # identity accent: muted brass
    "#d6761e": "#a8744a",   # copper
    "#823a12": "#6b5646",   # border: walnut
    "#9a7a4a": "#7f6c52",   # secondary text
    "#b05418": "#8f5a36",
    "#e0533a": "#b5533c",   # error: brick
}

def rd(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()

def backup(p):
    d = os.path.join(BKD, os.path.dirname(p))
    os.makedirs(d, exist_ok=True)
    shutil.copy2(p, os.path.join(BKD, p))

def write(p, text, mode=None):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(p)) or ".")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(text)
    shutil.copymode(p, tmp) if os.path.exists(p) else os.chmod(tmp, mode or 0o644)
    os.replace(tmp, p)

def edit(p, fn):
    if not os.path.isfile(p):
        return
    old = rd(p)
    new = fn(old)
    if new != old:
        backup(p)
        write(p, new)
        changed.append(p)

def pairs(*pp):
    def fn(s):
        for old, new in pp:
            if old in s and not (old in new and new in s):
                s = s.replace(old, new)
        return s
    return fn

def remap(s):
    for old, new in COLORS.items():
        # also matches #rrggbbaa (keeps the alpha digits)
        s = re.sub(re.escape(old) + r"(?=(?:[0-9a-fA-F]{2})?(?![0-9a-fA-F]))", new, s, flags=re.I)
    return s

def clamp_rgb(r, g, b, smax=0.46, vmax=0.80):
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    s, v = min(s, smax), min(v, vmax)
    return tuple(round(c * 255) for c in colorsys.hsv_to_rgb(h, s, v))

def clamp_hexes(s):
    def one(m):
        r, g, b = (int(m.group(1)[i:i + 2], 16) for i in (0, 2, 4))
        return "#%02x%02x%02x" % clamp_rgb(r, g, b)
    return re.sub(r"#([0-9a-fA-F]{6})(?=(?:[0-9a-fA-F]{2})?(?![0-9a-fA-F]))", one, s)

# 1. palette in the setup scripts, the GRUB generator, skeleton configs and the accent tool
targets = list(SETUPS) + ["tools/make-grub-theme.py"]
for top in (INC + "/etc/skel", INC + "/etc/xdg", INC + "/usr/share/aksara",
            INC + "/usr/local/bin", INC + "/usr/local/sbin"):
    for root, dirs, files in os.walk(top):
        for name in files:
            fp = os.path.join(root, name)
            try:
                if os.path.islink(fp) or os.path.getsize(fp) > 1048576:
                    continue
                rd(fp)
            except (OSError, UnicodeDecodeError):
                continue            # binary file (png, font, ...): leave it alone
            targets.append(fp)
def remap_bare(s):
    for old, new in COLORS.items():
        s = re.sub(r"(?<![0-9a-fA-F#])" + re.escape(old[1:]) + r"(?=(?:[0-9a-fA-F]{2})?(?![0-9a-fA-F]))", new[1:], s, flags=re.I)
    return s

for p in targets:
    if "/fuzzel/" in p or "/foot/" in p:
        edit(p, lambda s: remap_bare(remap(s)))
    else:
        edit(p, remap)

# accent picked from a wallpaper: lower lightness and saturation (was hls 0.58 / 0.72)
for p in SETUPS + [INC + "/usr/local/bin/aksara-accent"]:
    edit(p, pairs(("colorsys.hls_to_rgb(hue, 0.58, 0.72)", "colorsys.hls_to_rgb(hue, 0.55, 0.36)")))

# 2. theme palette (drives Waybar, Niri and fastfetch): cap saturation, never touches 8-digit alpha colors
for p in glob.glob(INC + "/usr/share/aksara/themes/*/**", recursive=True):
    if os.path.isfile(p) and p.endswith((".toml", ".tmpl", ".css", ".kdl", ".conf", ".jsonc")):
        edit(p, lambda s: clamp_hexes(remap(s)))

# 3. Plymouth glow and bar: same cap (PIL is optional)
try:
    from PIL import Image
    for name in ("bar-fill.png", "glow.png"):
        p = os.path.join(PLY, name)
        if not os.path.isfile(p):
            continue
        im = Image.open(p).convert("RGBA")
        alpha = im.getchannel("A")
        h, s, v = im.convert("RGB").convert("HSV").split()
        if s.getextrema()[1] <= 118 and v.getextrema()[1] <= 206:
            continue        # already muted (keeps this step idempotent)
        s = s.point(lambda x: min(x, 112))
        v = v.point(lambda x: min(x, 204))
        out = Image.merge("HSV", (h, s, v)).convert("RGB")
        out.putalpha(alpha)
        backup(p)
        out.save(p)
        changed.append(p)
except ImportError:
    print("note: python3-pil missing on the host; Plymouth PNG colors left as they are")

# 4. GRUB: ask for a real resolution (640x480 made the box look huge)
GFX = ("set gfxmode=auto", "set gfxmode=1280x720,1024x768,auto")
for p in SETUPS + glob.glob("config/hooks/*/0100-aksara-grub.hook.binary"):
    edit(p, pairs(GFX))

# 5. Plymouth: let the bar finish before the login screen takes over
QUIT_OLD = "command -v plymouth >/dev/null 2>&1 && plymouth quit >/dev/null 2>&1\nexit 0"
QUIT_NEW = ("command -v plymouth >/dev/null 2>&1 || exit 0\n"
            "plymouth --ping >/dev/null 2>&1 || exit 0\n"
            "# let the progress bar run to 100%, then hand the screen to the login screen\n"
            "plymouth update --status=complete >/dev/null 2>&1\n"
            "sleep 0.3\n"
            "plymouth quit --retain-splash >/dev/null 2>&1 || plymouth quit >/dev/null 2>&1\n"
            "exit 0")
for p in SETUPS:
    edit(p, pairs((QUIT_OLD, QUIT_NEW)))
q = INC + "/usr/local/sbin/aksara-plymouth-quit"
os.makedirs(os.path.dirname(q), exist_ok=True)
want = "#!/bin/sh\n# Finish the boot splash, then close it right before the login screen appears (OpenRC-safe)\n" + QUIT_NEW + "\n"
if not os.path.isfile(q) or rd(q) != want:
    if os.path.isfile(q):
        backup(q)
    write(q, want, 0o755)
    os.chmod(q, 0o755)
    changed.append(q)

# 6. LightDM greeter: charcoal background instead of the stock blue
g = INC + "/etc/lightdm/lightdm-gtk-greeter.conf"
gwant = "# aksara-tune: grounded charcoal login screen\n[greeter]\nbackground=#17130f\nuser-background=false\n"
if not os.path.isfile(g) or rd(g) != gwant:
    os.makedirs(os.path.dirname(g), exist_ok=True)
    if os.path.isfile(g):
        backup(g)
    write(g, gwant)
    changed.append(g)

# 7. aksara install / search / remove (apt first, then Flathub) and Flatpak cleanup
CLI_FUNCS = '''cmd_search() {
  [ -n "$1" ] || { echo "Usage: aksara search <term>" >&2; return 2; }
  echo "== apt =="
  apt-cache search "$1" | head -n 20
  if command -v flatpak >/dev/null 2>&1; then
    echo "== Flathub =="
    flatpak search --columns=application,name,description "$1" 2>/dev/null | head -n 20
  fi
}

cmd_install() {
  [ -n "$1" ] || { echo "Usage: aksara install <name>..." >&2; return 2; }
  for p in "$@"; do
    if apt-cache policy "$p" 2>/dev/null | grep -q 'Candidate: [^(]'; then
      as_root apt install -y "$p" || return 1
    elif command -v flatpak >/dev/null 2>&1 && flatpak remote-info flathub "$p" >/dev/null 2>&1; then
      as_root flatpak install --system -y --noninteractive flathub "$p" || return 1
    else
      echo "aksara install: '$p' was not found in apt or Flathub (Flathub needs the app id, e.g. org.mozilla.firefox)" >&2
      return 1
    fi
  done
}

cmd_remove() {
  [ -n "$1" ] || { echo "Usage: aksara remove <name>..." >&2; return 2; }
  for p in "$@"; do
    if dpkg -s "$p" >/dev/null 2>&1; then
      as_root apt remove -y "$p" || return 1
    elif command -v flatpak >/dev/null 2>&1 && flatpak info "$p" >/dev/null 2>&1; then
      as_root flatpak uninstall --system -y "$p" || return 1
    else
      echo "aksara remove: '$p' is not installed" >&2
      return 1
    fi
  done
}

'''
CLI_PAIRS = (
    ("  update [--all]          Run apt update + upgrade (--all also updates Flatpak apps)\n",
     "  update [--all]          Run apt update + upgrade (--all also updates Flatpak apps)\n"
     "  install <name>...       Install from apt, or from Flathub when apt has no such package\n"
     "  search <term>           Search apt and Flathub\n"
     "  remove <name>...        Remove an apt package or a Flatpak app\n"),
    ("  if [ \"$autorm\" -eq 1 ]; then as_root apt-get autoremove --purge -y; fi\n",
     "  if [ \"$autorm\" -eq 1 ]; then\n"
     "    as_root apt-get autoremove --purge -y\n"
     "    if command -v flatpak >/dev/null 2>&1; then as_root flatpak uninstall --system --unused -y; fi\n"
     "  fi\n"),
    ("cmd_motd() {\n", CLI_FUNCS + "cmd_motd() {\n"),
    ("  clean)      shift; cmd_clean \"$@\" ;;\n",
     "  clean)      shift; cmd_clean \"$@\" ;;\n"
     "  install)    shift; cmd_install \"$@\" ;;\n"
     "  search)     shift; cmd_search \"$@\" ;;\n"
     "  remove)     shift; cmd_remove \"$@\" ;;\n"),
)
for p in SETUPS + [INC + "/usr/local/bin/aksara"]:
    edit(p, pairs(*CLI_PAIRS))

print("tune: %d file(s) changed" % len(changed))
for p in changed:
    print("  " + p)
PY_TUNE
  # rebuild the GRUB theme so its PNG pieces use the muted colors
  if [ -f "$G" ]; then
    python3 "$G" "$GRUBT" "Aksara OS" "$LABEL" assets/plymouth/kayon.png >/dev/null \
      || warn "GRUB theme generator failed after the palette change"
    if ! grep -q 'width = 380' "$GRUBT/theme.txt" 2>/dev/null; then mod_grub; fi
  fi
  say "tune: muted palette, Plymouth finish, GRUB gfxmode, aksara install/search/remove"
}

# ======================================================================
# 06d. BAR: quiet, type-led Waybar (no icon row, one accent, hairline)
# ======================================================================
mod_bar() {
  T_INC="$INC" T_BK="$BK" python3 - $(setup_files) <<'PY_BAR'
import os, re, shutil, sys, tempfile

INC, BKD = os.environ["T_INC"], os.environ["T_BK"]
SETUPS = [p for p in sys.argv[1:] if os.path.isfile(p)]
SKEL = INC + "/etc/skel/.config/waybar"
changed = []

CONFIG = r'''{
  "layer": "top",
  "position": "top",
  "height": 30,
  "spacing": 0,
  "modules-left": ["custom/launcher", "custom/files", "custom/terminal", "custom/browser", "custom/keys"],
  "modules-center": ["clock", "custom/pasaran"],
  "modules-right": ["custom/installer", "pulseaudio", "bluetooth", "network", "memory", "battery", "tray"],

  "custom/launcher": { "format": "Apps", "tooltip": false, "on-click": "aksara-launcher" },
  "custom/files": { "format": "Files", "tooltip": false, "on-click": "thunar" },
  "custom/terminal": { "format": "Terminal", "tooltip": false, "on-click": "aksara-terminal" },
  "custom/browser": { "format": "Web", "tooltip": false, "on-click": "firefox-esr" },
  "custom/keys": { "format": "Keys", "tooltip": false, "on-click": "aksara-keys" },
  "custom/installer": {
    "exec": "aksara-live-installer --label",
    "interval": "once",
    "tooltip": false,
    "on-click": "aksara-installer"
  },
  "custom/pasaran": {
    "exec": "aksara-pasaran --waybar",
    "return-type": "json",
    "interval": 300
  },
  "clock": {
    "format": "{:%a %d %b   %H:%M}",
    "tooltip-format": "{:%A, %d %B %Y}"
  },
  "memory": {
    "format": "<span alpha='60%'>mem</span> {percentage}%",
    "tooltip-format": "{used:0.1f} GiB of {total:0.1f} GiB in use"
  },
  "network": {
    "format-wifi": "{essid}",
    "format-ethernet": "Wired",
    "format-disconnected": "No network",
    "tooltip-format": "{ifname}: {ipaddr}",
    "on-click": "aksara-network"
  },
  "bluetooth": {
    "format": "<span alpha='60%'>bt</span> {status}",
    "format-disabled": "",
    "format-no-controller": "",
    "format-off": "<span alpha='60%'>bt</span> off",
    "format-connected": "<span alpha='60%'>bt</span> {device_alias}",
    "tooltip-format": "{controller_alias}: {num_connections} connected",
    "on-click": "blueman-manager"
  },
  "pulseaudio": {
    "format": "<span alpha='60%'>vol</span> {volume}%",
    "format-muted": "<span alpha='60%'>vol</span> muted",
    "on-click": "pavucontrol"
  },
  "battery": {
    "format": "<span alpha='60%'>bat</span> {capacity}%",
    "format-charging": "<span alpha='60%'>bat</span> {capacity}% charging",
    "states": { "warning": 30, "critical": 15 }
  },
  "tray": { "spacing": 8 }
}'''

STYLE = r'''/* aksara-bar: quiet, type-led top bar. One accent, a hairline, no icon row, no glow. */
@import "aksara-theme.css";
@import "aksara-accent.css";

/* tokens: the only place colors are chosen */
@define-color bar_bg @aksara_bg;
@define-color bar_text @aksara_fg;
@define-color bar_signal @aksara_accent_sync;
@define-color bar_alert @aksara_urgent;

* {
  font-family: "Noto Sans", "Symbols Nerd Font", sans-serif;
  font-size: 13px;
  font-weight: normal;
  border: none;
  border-radius: 0;
  min-height: 0;
  box-shadow: none;
  text-shadow: none;
}

window#waybar {
  background: @bar_bg;
  color: @bar_text;
  border-bottom: 1px solid alpha(@bar_text, 0.14);
}

/* everything is body text at reduced strength; the clock and the current item carry full strength */
#custom-launcher, #custom-files, #custom-terminal, #custom-browser, #custom-keys {
  color: alpha(@bar_text, 0.62);
  padding: 0 12px;
  transition: color 120ms ease;
}
#custom-launcher:hover, #custom-files:hover, #custom-terminal:hover,
#custom-browser:hover, #custom-keys:hover {
  color: @bar_text;
}
#custom-launcher {
  color: @bar_text;
  border-bottom: 1px solid @bar_signal;
}

#clock { color: @bar_text; padding: 0 8px; }
#custom-pasaran { color: alpha(@bar_text, 0.62); padding: 0 6px; }

/* the one action that matters on the live medium: outlined, not filled */
#custom-installer {
  color: @bar_signal;
  border: 1px solid @bar_signal;
  border-radius: 2px;
  padding: 0 10px;
  margin: 4px 8px;
  transition: color 120ms ease, border-color 120ms ease;
}
#custom-installer:hover { color: @bar_text; border-color: @bar_text; }

#pulseaudio, #bluetooth, #network, #memory, #battery, #tray {
  color: alpha(@bar_text, 0.62);
  padding: 0 10px;
}
#pulseaudio.muted { color: alpha(@bar_text, 0.4); }
#network.disconnected, #battery.critical { color: @bar_alert; }
#pulseaudio:hover, #bluetooth:hover, #network:hover, #memory:hover { color: @bar_text; }
#battery.warning { color: @bar_text; }'''

def rd(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()

def backup(p):
    d = os.path.join(BKD, os.path.dirname(p))
    os.makedirs(d, exist_ok=True)
    shutil.copy2(p, os.path.join(BKD, p))

def write(p, text):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(p)) or ".")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(text)
    if os.path.exists(p):
        shutil.copymode(p, tmp)
    else:
        os.chmod(tmp, 0o644)
    os.replace(tmp, p)

def set_file(p, text):
    if os.path.isfile(p) and rd(p) == text:
        return
    os.makedirs(os.path.dirname(p), exist_ok=True)
    if os.path.isfile(p):
        backup(p)
    write(p, text)
    changed.append(p)

# the setup scripts generate these files from heredocs: replace the heredoc bodies (the source of truth)
def swap_heredoc(s, marker, body):
    pat = re.compile(r"(cat > \"\$SK/waybar/%s\" <<'%s'\n)(.*?)(\n%s\n)" % (marker[0], marker[1], marker[1]), re.S)
    return pat.sub(lambda m: m.group(1) + body + m.group(3), s, count=1)

for p in SETUPS:
    old = rd(p)
    new = swap_heredoc(old, ("config", "WAYBARCFG"), CONFIG)
    new = swap_heredoc(new, ("style.css", "WAYBARCSS"), STYLE)
    if new != old:
        backup(p)
        write(p, new)
        changed.append(p)

# the generated skeleton files (what the image ships)
if os.path.isdir(SKEL):
    set_file(SKEL + "/config", CONFIG + "\n")
    set_file(SKEL + "/style.css", STYLE + "\n")

print("bar: %d file(s) changed" % len(changed))
for p in changed:
    print("  " + p)
PY_BAR
  say "bar: quiet type-led Waybar (text labels, one accent, hairline); mem tooltip shows used/total RAM"
}

# ======================================================================
# 06e. WALLPAPER: no stock Devuan/Debian wallpapers, the Aksara one is the only default
# ======================================================================
mod_wallpaper() {
  local H=config/hooks/live/0850-aksara-wallpaper.hook.chroot
  mkdir -p config/hooks/live
  bk "$H"
  cat > "$H" <<'EOF_HOOK'
#!/bin/sh
# Remove the stock Devuan/Debian wallpapers and make the Aksara wallpaper the only default.
# Only image files are deleted; no package is removed, so no dependency can break.
set -e
A=/usr/share/backgrounds/aksara
DEF="$(ls "$A"/default.* 2>/dev/null | head -n 1 || true)"
if [ -z "$DEF" ]; then
	echo "aksara wallpaper missing: leaving the stock wallpapers alone" >&2
	exit 0
fi

# 1. stock wallpaper folders
for d in /usr/share/backgrounds /usr/share/images/desktop-base; do
	[ -d "$d" ] || continue
	find "$d" -mindepth 1 \( -type f -o -type l \) \
		\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.svg' -o -iname '*.webp' \) \
		! -path "$A/*" -delete 2>/dev/null || true
done

# 2. anything that asks for the distribution default wallpaper gets the Aksara one
if [ -d /usr/share/images/desktop-base ]; then
	ln -sf "$DEF" /usr/share/images/desktop-base/default
fi

# 3. Cinnamon (and GNOME-style) defaults
if [ -d /usr/share/glib-2.0/schemas ]; then
	cat > /usr/share/glib-2.0/schemas/zz-aksara-wallpaper.gschema.override <<EOF_GS
[org.cinnamon.desktop.background]
picture-uri='file://$DEF'
picture-options='zoom'

[org.gnome.desktop.background]
picture-uri='file://$DEF'
picture-options='zoom'
EOF_GS
	glib-compile-schemas /usr/share/glib-2.0/schemas >/dev/null 2>&1 || true
fi
exit 0
EOF_HOOK
  chmod 755 "$H"
  sh -n "$H" || die "$H has a syntax error"
  say "wallpaper: hook $H removes stock wallpapers and points the defaults at /usr/share/backgrounds/aksara"
}

# ======================================================================
# 06f. UX: compact GRUB box, honest Plymouth ring, faster boot, clickable network/bluetooth, mouse launcher
# ======================================================================
mod_ux() {
  local G="$TOOLS/make-grub-theme.py" H=config/hooks/live/0860-aksara-boot.hook.chroot
  local BIN="$INC/usr/local/bin" WOF="$INC/etc/skel/.config/wofi"

  # 1. GRUB: the box height follows the 3 menu entries (it was 28% of the screen, mostly empty)
  if [ -f "$G" ] && grep -q 'height = 28%' "$G"; then
    bk "$G"
    sed -i 's/height = 28%/height = 150/' "$G"
  fi
  if [ -f "$G" ]; then
    python3 "$G" "$GRUBT" "Aksara OS" "$LABEL" assets/plymouth/kayon.png >/dev/null \
      || warn "GRUB theme generator failed after the height change"
  fi

  # 2. Plymouth: a rotating ring instead of a fake progress bar (the real boot time is unknown)
  T_PLY="$PLY" T_BK="$BK" T_SETUPS="$(setup_files | tr '\n' ' ')" python3 - <<'PY_UX'
import math, os, shutil, struct, tempfile, zlib

PLY, BKD = os.environ["T_PLY"], os.environ["T_BK"]
SETUPS = [p for p in os.environ["T_SETUPS"].split() if os.path.isfile(p)]
changed = []

def write_atomic(p, data, mode="w"):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(p)))
    with os.fdopen(fd, mode) as fh:
        fh.write(data)
    os.chmod(tmp, 0o644)
    os.replace(tmp, p)

def backup(p):
    d = os.path.join(BKD, os.path.dirname(p))
    os.makedirs(d, exist_ok=True)
    shutil.copy2(p, os.path.join(BKD, p))

def ring_png(size=96, thickness=0.12, ss=3):
    """A comet-style ring: transparent tail fading into an opaque head, in the muted brass accent."""
    outer = size / 2.0 - 2
    width = size * thickness
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            acc = 0.0
            for sy in range(ss):
                for sx in range(ss):
                    px = x + (sx + 0.5) / ss - size / 2.0
                    py = y + (sy + 0.5) / ss - size / 2.0
                    if abs(math.hypot(px, py) - (outer - width / 2.0)) <= width / 2.0:
                        theta = math.atan2(py, px) % (2 * math.pi)
                        acc += (theta / (2 * math.pi)) ** 1.6
            row += bytes((0xB4, 0x9C, 0x62, int(255 * acc / (ss * ss))))
        rows.append(bytes(row))
    def chunk(tag, body):
        c = struct.pack(">I", len(body)) + tag + body
        return c + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 9))
            + chunk(b"IEND", b""))

SCRIPT = r'''# aksara-kayon.script: Aksara OS boot splash (Kayon / gunungan) with an honest, indeterminate ring.
# The real boot time is unknown, so nothing pretends to be a percentage.
# Everything is a fraction of the screen, so it scales on any display.
# The upper half stays empty on purpose: the firmware vendor logo
# (Acer, Lenovo, ASUS, ...) is shown there before the splash starts.

# ---------------------------------------------------------------- tunables --
KAYON_HEIGHT_FRAC     = 0.20;   # Kayon height / screen height
KAYON_CENTER_Y_FRAC   = 0.62;   # vertical centre of the Kayon (0 = top)
GLOW_SIZE_MULT        = 1.6;    # aura size relative to the Kayon
GLOW_ALPHA_MIN        = 0.08;   # dim aura with a gentle pulse
GLOW_ALPHA_MAX        = 0.18;
RING_SIZE_FRAC        = 0.045;  # ring diameter / screen height
RING_GAP_FRAC         = 0.045;  # gap between the Kayon and the ring / screen height
RING_TURNS_PER_SECOND = 0.9;
FPS                   = 50;     # Plymouth script refresh rate
TWO_PI                = 6.2831853;

# -------------------------------------------------------------- background --
Window.SetBackgroundTopColor(0.0, 0.0, 0.0);
Window.SetBackgroundBottomColor(0.0, 0.0, 0.0);

screen_w = Window.GetWidth();
screen_h = Window.GetHeight();
center_x = screen_w / 2;

# ------------------------------------------------------------------ kayon ---
kayon_src = Image("kayon.png");
kayon_h   = Math.Int(screen_h * KAYON_HEIGHT_FRAC);
kayon_w   = Math.Int(kayon_src.GetWidth() * kayon_h / kayon_src.GetHeight());
kayon_cy  = Math.Int(screen_h * KAYON_CENTER_Y_FRAC);
kayon_img = kayon_src.Scale(kayon_w, kayon_h);
kayon_sprite = Sprite(kayon_img);
kayon_sprite.SetPosition(center_x - kayon_w / 2, kayon_cy - kayon_h / 2, 20);

glow_src = Image("glow.png");
glow_h   = Math.Int(kayon_h * GLOW_SIZE_MULT);
glow_w   = Math.Int(glow_src.GetWidth() * glow_h / glow_src.GetHeight());
glow_img = glow_src.Scale(glow_w, glow_h);
glow_sprite = Sprite(glow_img);
glow_sprite.SetPosition(center_x - glow_w / 2, kayon_cy - glow_h / 2, 10);
glow_sprite.SetOpacity(GLOW_ALPHA_MIN);

# -------------------------------------------------------------------- ring --
ring_d = Math.Int(screen_h * RING_SIZE_FRAC);
if (ring_d < 28) {
  ring_d = 28;
}
ring_base = Image("ring.png").Scale(ring_d, ring_d);
ring_cx = center_x;
ring_cy = Math.Int(kayon_cy + kayon_h / 2 + screen_h * RING_GAP_FRAC + ring_d / 2);
ring_sprite = Sprite(ring_base);
ring_sprite.SetPosition(ring_cx - ring_d / 2, ring_cy - ring_d / 2, 30);
ring_alpha = 1.0;

frame_count = 0;
finishing   = 0;

fun refresh_cb() {
  frame_count = frame_count + 1;

  local.angle = TWO_PI * frame_count * RING_TURNS_PER_SECOND / FPS;
  local.img = ring_base.Rotate(local.angle);
  ring_sprite.SetImage(local.img);
  ring_sprite.SetPosition(ring_cx - local.img.GetWidth() / 2, ring_cy - local.img.GetHeight() / 2, 30);

  if (finishing) {
    ring_alpha = ring_alpha - 0.08;
    if (ring_alpha < 0) {
      ring_alpha = 0;
    }
    ring_sprite.SetOpacity(ring_alpha);
  }

  local.pulse = (Math.Sin(frame_count * 0.05) + 1) / 2;
  glow_sprite.SetOpacity(GLOW_ALPHA_MIN + (GLOW_ALPHA_MAX - GLOW_ALPHA_MIN) * local.pulse);
}
Plymouth.SetRefreshFunction(refresh_cb);

# the boot is complete: fade the ring out
fun status_cb(status) {
  if (status == "complete") {
    finishing = 1;
  }
}
Plymouth.SetUpdateStatusFunction(status_cb);

fun quit_cb() {
  ring_sprite.SetOpacity(0);
}
Plymouth.SetQuitFunction(quit_cb);
'''

if os.path.isdir(PLY):
    ring = os.path.join(PLY, "ring.png")
    data = ring_png()
    if not (os.path.isfile(ring) and open(ring, "rb").read() == data):
        write_atomic(ring, data, "wb")
        changed.append(ring)
    script = os.path.join(PLY, "aksara-kayon.script")
    if not (os.path.isfile(script) and open(script, encoding="utf-8").read() == SCRIPT):
        if os.path.isfile(script):
            backup(script)
        write_atomic(script, SCRIPT)
        changed.append(script)

# no more waiting for a bar to fill: the quit script only needs a short pause
for p in SETUPS:
    s = open(p, encoding="utf-8").read()
    if "sleep 1.4\n" in s:
        backup(p)
        write_atomic(p, s.replace("sleep 1.4\n", "sleep 0.3\n"))
        changed.append(p)

print("ux/plymouth: %d file(s) changed" % len(changed))
for p in changed:
    print("  " + p)
PY_UX

  # 3. boot speed: parallel OpenRC start-up, and no scanner daemon on a live desktop
  mkdir -p config/hooks/live
  bk "$H"
  cat > "$H" <<'EOF_BOOTHOOK'
#!/bin/sh
# Boot stability: rc_parallel stays off (parallel start is suspected of hanging the live boot on real hardware),
# and services a live desktop does not need are dropped.
set -e
if [ -f /etc/rc.conf ]; then
	if grep -q '^#\?rc_parallel=' /etc/rc.conf; then
		sed -i 's/^#\?rc_parallel=.*/rc_parallel="NO"/' /etc/rc.conf
	else
		echo 'rc_parallel="NO"' >> /etc/rc.conf
	fi
fi
for s in saned; do
	rm -f /etc/runlevels/*/"$s" 2>/dev/null || true
	if command -v rc-update >/dev/null 2>&1; then
		rc-update del "$s" default >/dev/null 2>&1 || true
	fi
done
exit 0
EOF_BOOTHOOK
  chmod 755 "$H"
  sh -n "$H" || die "$H has a syntax error"

  # 4. network settings from the bar: nmtui in a terminal (it can scan and join Wi-Fi without a tray)
  mkdir -p "$BIN"
  bk "$BIN/aksara-network"
  cat > "$BIN/aksara-network" <<'EOF_NET'
#!/bin/sh
# Wi-Fi and network settings: a terminal UI that can scan and join networks without any tray icon.
exec aksara-terminal -e nmtui
EOF_NET
  chmod 755 "$BIN/aksara-network"

  # 5. application launcher with mouse and scroll support (wofi), fuzzel only as a fallback
  bk "$BIN/aksara-launcher"
  cat > "$BIN/aksara-launcher" <<'EOF_LAUNCH'
#!/bin/sh
# Application launcher: wofi (mouse click, scroll and keyboard), fuzzel as a fallback.
# Pressing the shortcut again closes it.
pkill -x wofi && exit 0
if command -v wofi >/dev/null 2>&1; then
	exec wofi --show drun
elif command -v fuzzel >/dev/null 2>&1; then
	exec fuzzel
fi
echo "aksara-launcher: neither wofi nor fuzzel is installed" >&2
exit 1
EOF_LAUNCH
  chmod 755 "$BIN/aksara-launcher"
  mkdir -p "$WOF"
  bk "$WOF/config"; bk "$WOF/style.css"
  cat > "$WOF/config" <<'EOF_WCONF'
show=drun
prompt=Apps
width=460
height=420
location=center
allow_images=true
image_size=24
insensitive=true
no_actions=true
hide_scroll=true
EOF_WCONF
  cat > "$WOF/style.css" <<'EOF_WCSS'
/* quiet launcher: charcoal, a hairline, one accent on the current row */
@define-color wf_bg #17130f;
@define-color wf_surface #241d17;
@define-color wf_text #d8ccb4;
@define-color wf_line #6b5646;
@define-color wf_signal #b49c62;

window {
  margin: 0;
  border: 1px solid @wf_line;
  background-color: @wf_bg;
  font-family: "Noto Sans", sans-serif;
  font-size: 14px;
}
#input {
  margin: 8px;
  padding: 6px 10px;
  border: 1px solid @wf_line;
  border-radius: 2px;
  background-color: @wf_surface;
  color: @wf_text;
  box-shadow: none;
}
#input:focus { border-color: @wf_signal; }
#outer-box, #inner-box, #scroll { background-color: transparent; }
#entry { padding: 5px 12px; color: alpha(@wf_text, 0.8); }
#entry:selected { background-color: @wf_surface; color: @wf_text; border-left: 2px solid @wf_signal; }
#text { color: inherit; }
EOF_WCSS
  # 6. locale: live-build's own hook 1020-create-locales-files rewrites /etc/default/locale to C.UTF-8
  #    after our 0810 hook, so set the default again from a hook that runs later
  H2=config/hooks/live/5100-aksara-locale.hook.chroot
  bk "$H2"
  cat > "$H2" <<'EOF_LOCALE'
#!/bin/sh
# Runs after live-build's own hooks: the system default language is en_US.UTF-8.
grep -q '^en_US.UTF-8 UTF-8' /etc/locale.gen 2>/dev/null || echo 'en_US.UTF-8 UTF-8' >> /etc/locale.gen
command -v locale-gen >/dev/null 2>&1 && locale-gen >/dev/null 2>&1 || true
printf 'LANG=en_US.UTF-8\nLANGUAGE=en_US:en\n' > /etc/default/locale
exit 0
EOF_LOCALE
  chmod 755 "$H2"
  sh -n "$H2" || die "$H2 has a syntax error"
  say "ux: compact GRUB box, Plymouth ring, parallel boot, aksara-network, wofi launcher, late locale hook"
}

# ======================================================================
# 07. CHECKS: extra verification in container-build.sh
# ======================================================================
mod_checks() {
  local C=container-build.sh B tmp
  if [ "${FROM_SETUP:-0}" = 1 ] && [ -x ./fix-v06.sh ]; then
    say "re-applying fix-v06.sh (the setup run regenerated container-build.sh)"
    AKSARA_WS="$WS" ./fix-v06.sh --hooks keep || warn "fix-v06.sh reported a problem; read its output above"
  fi
  if [ ! -f "$C" ]; then warn "$C not found; skipping the extra checks"; return 0; fi
  bk "$C"
  B="$(mktemp)"
  cat > "$B" <<'VBLOCK'
# --- POLISH CHECKS (polish-v06) ---
echo "-- polish checks --"
need "package cinnamon" 'chroot "$R" dpkg-query -W -f="\${Status}" cinnamon 2>/dev/null | grep -q "install ok installed"'
need "package fish (optional shell)" 'chroot "$R" dpkg-query -W -f="\${Status}" fish 2>/dev/null | grep -q "install ok installed"'
need "desktop chooser is text-only: no preview images" '! ls "$R"/usr/share/aksara/previews/*.png >/dev/null 2>&1'
need "aksara CLI has install/search/remove" 'grep -q cmd_install "$R/usr/local/bin/aksara" && sh -n "$R/usr/local/bin/aksara"'
need "plymouth quit lets the bar finish first" 'grep -q "status=complete" "$R/usr/local/sbin/aksara-plymouth-quit"'
need "plymouth script handles the complete status" 'grep -q SetUpdateStatusFunction "$R/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script"'
need "login screen background is charcoal" 'grep -q "^background=#17130f" "$R/etc/lightdm/lightdm-gtk-greeter.conf"'
need "identity accent is the muted brass" 'grep -q "#b49c62" "$R/usr/local/bin/aksara-accent"'
need "no vivid legacy colors in the GRUB theme" '! grep -qiE "#(d6be50|d6761e|e0533a|1a0f08)" "$R/boot/grub/themes/aksara/theme.txt" 2>/dev/null'
grep -rniE "#(d6be50|d6761e|e0533a|1a0f08)" "$R/etc/skel/.config" "$R/boot/grub/themes/aksara/theme.txt" 2>/dev/null | head -n 8 | sed 's|^|    legacy color: |' || true
need "fallback waybar (pakem) is present" 'grep -q "aksara-bar" "$R/etc/skel/.config/waybar/style.css" && test -s "$R/etc/skel/.config/waybar/config"'
need "no stock wallpapers left (only the Aksara one)" '! find "$R/usr/share/backgrounds" "$R/usr/share/images/desktop-base" \( -type f -o -type l \) \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.svg" -o -iname "*.webp" \) ! -path "*/backgrounds/aksara/*" 2>/dev/null | grep -q .'
need "Plymouth ring asset and rotating script" 'test -f "$R/usr/share/plymouth/themes/aksara-kayon/ring.png" && grep -q Rotate "$R/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script"'
need "boot starts services one at a time (rc_parallel NO), no saned" '! grep -q "^rc_parallel=.YES." "$R/etc/rc.conf" && ! test -e "$R/etc/runlevels/default/saned"'
need "bar can open network settings" 'grep -q aksara-network "$R/etc/skel/.config/waybar/config" && test -x "$R/usr/local/bin/aksara-network"'
need "launcher is wofi (mouse and scroll)" 'grep -q wofi "$R/usr/local/bin/aksara-launcher" && test -f "$R/etc/skel/.config/wofi/style.css"'
need "chooser lists four desktops" '[ "$(grep -c "^    - id:" "$R/etc/calamares/modules/packagechooser_desktop.conf")" -eq 4 ]'
need "aksaradesktop accepts cinnamon" 'grep -q cinnamon "$R/usr/local/lib/calamares/modules/aksaradesktop/main.py"'
need "apply-desktop handles cinnamon" 'grep -q "CINNAMON_PKGS" "$R/usr/local/sbin/aksara-apply-desktop"'
for f in kayon glow bar-track bar-fill; do chk usr/share/plymouth/themes/aksara-kayon/$f.png; done
need "fastfetch logo is the compact 22-row Kayon" '[ "$(wc -l < "$R/usr/share/aksara/themes/batik-malam/fastfetch/logo.txt")" -eq 22 ]'
need "GRUB menu box is compact" 'grep -q "width = 380" "$R/boot/grub/themes/aksara/theme.txt"'
need "bash stays the default shell (adduser/useradd)" '! grep -qE "^(DSHELL|SHELL)=.*fish" "$R/etc/adduser.conf" "$R/etc/default/useradd" 2>/dev/null'
need "Calamares users.conf does not select fish" '! grep -qi "fish" "$R/etc/calamares/modules/users.conf" 2>/dev/null'
need "root login shell is bash" '[ "$(chroot "$R" getent passwd root | cut -d: -f7)" = /bin/bash ]'
need "live autologin service is installed" '[ -x "$R/etc/init.d/aksara-live-autologin" ]'
need "live autologin service is enabled" '[ -L "$R/etc/runlevels/default/aksara-live-autologin" ]'
need "no autologin baked into the image (live only)" '! ls "$R"/etc/lightdm/lightdm.conf.d/*autologin* 2>/dev/null | grep -q . && ! grep -qE "^autologin-user=" "$R/etc/lightdm/lightdm.conf" 2>/dev/null'
# --- END POLISH CHECKS ---
VBLOCK
  tmp="$(mktemp)"
  awk -v bf="$B" '
    /^# --- POLISH CHECKS \(polish-v06\) ---$/ { skip = 1 }
    skip { if ($0 ~ /^# --- END POLISH CHECKS ---$/) { skip = 0 } ; next }
    /^if \[ "\$MISS" -gt 0 \]/ && !done { while ((getline l < bf) > 0) print l; done = 1 }
    { print }
  ' "$C" > "$tmp"
  rm -f "$B"
  if ! grep -q 'POLISH CHECKS (polish-v06)' "$tmp"; then
    rm -f "$tmp"
    warn "insertion point ('if [ \"\$MISS\" -gt 0 ]') not found in $C; extra checks not installed. Send its last 20 lines to Claude."
    return 0
  fi
  cat "$tmp" > "$C"; rm -f "$tmp"
  chmod +x "$C"
  cat > "$WORK/p.txt" <<'PAIRS'
<<<<
for s in niri i3 xfce; do chk usr/share/aksara/shortcuts/$s.tsv; done
====
for s in niri i3 xfce cinnamon; do chk usr/share/aksara/shortcuts/$s.tsv; done
>>>>
<<<<
         plymouth xfce4 i3 lightdm calamares python3-pil; do
====
         plymouth xfce4 i3 cinnamon lightdm calamares python3-pil; do
>>>>
PAIRS
  repl "$C" "$WORK/p.txt" >/dev/null
  bash -n "$C" || die "$C has a syntax error after patching; restore it from $BK"
  say "container-build.sh: polish checks installed"
}

# ======================================================================
# 08. ENGLISH: translate script messages, then audit what is left
# ======================================================================
mod_english() {
  local f n=0 AUD=logs/non-english.txt
  cat > "$WORK/tr.txt" <<'TABLE'
printf 'PERINGATAN: %s\n' @@> printf 'WARNING: %s\n'
printf 'GALAT: %s\n' @@> printf 'ERROR: %s\n'
say "dipindahkan ke cadangan: $f" @@> say "moved to backup: $f"
die "$WS bukan workspace Aksara OS (auto/config tidak ada)." @@> die "$WS is not an Aksara OS workspace (auto/config is missing)."
die "python3 dibutuhkan di host" @@> die "python3 is required on the host"
die "$f tidak ada. Jalankan skrip tahap v0.4/v0.5 dulu." @@> die "$f is missing. Run the v0.4/v0.5 stage scripts first."
warn "assets/plymouth/kayon.png belum ada: logo sementara dibuat dari seni braille. Taruh lambang Kayon resmi (PNG transparan) di situ." @@> warn "assets/plymouth/kayon.png not found: a placeholder logo is rendered from braille art. Put the official Kayon emblem (transparent PNG) there."
say "Cadangan: $BK" @@> say "Backup: $BK"
warn "--bootappend-live tidak ditemukan di auto/config; tambahkan 'locales=en_US.UTF-8' manual." @@> warn "--bootappend-live not found in auto/config; add 'locales=en_US.UTF-8' manually."
say "Memeriksa ketersediaan paket di repo Devuan Daedalus (1-2 menit)..." @@> say "Checking package availability in the Devuan Daedalus repository (1-2 minutes)..."
warn "pemeriksaan paket gagal dijalankan; daftar ditulis tanpa penyaringan." @@> warn "the package check could not run; the list is written without filtering."
say "Pemeriksaan paket dilewati (SKIP_PKGCHECK=1 atau podman tidak ada)." @@> say "Package check skipped (SKIP_PKGCHECK=1 or podman is not installed)."
die "paket WAJIB tidak ada di Daedalus: ${bad_req[*]} (kirim daftar ini ke Claude, atau pindahkan ke OPT_PKGS)." @@> die "required packages missing from Daedalus: ${bad_req[*]} (move them to OPT_PKGS or remove them)."
echo "# Aksara OS desktop list (dibuat oleh setup-v06.sh; dibuat ulang tiap dijalankan)" @@> echo "# Aksara OS desktop list (generated by setup-v06.sh; rewritten on every run)"
echo "# --- wajib ---" @@> echo "# --- required ---"
echo "# --- opsional (yang tidak ada di Daedalus dibuang; lihat logs/dropped-packages.txt) ---" @@> echo "# --- optional (packages missing from Daedalus are dropped; see logs/dropped-packages.txt) ---"
say "Paket opsional dibuang: $(tr '\n' ' ' < logs/dropped-packages.txt)" @@> say "Optional packages dropped: $(tr '\n' ' ' < logs/dropped-packages.txt)"
print("PERINGATAN: kayon.png bukan PNG valid") @@> print("WARNING: kayon.png is not a valid PNG")
print("Plymouth: logo resmi %dx%d px (%s)" % (w, h, "dengan transparansi" if ctype in (4, 6) else "TANPA transparansi")) @@> print("Plymouth: official logo %dx%d px (%s)" % (w, h, "with transparency" if ctype in (4, 6) else "NO transparency"))
print("PERINGATAN: logo tanpa transparansi akan tampil sebagai kotak. Jalankan tools/prepare-kayon.sh.") @@> print("WARNING: a logo without transparency is drawn as a box. Run tools/prepare-kayon.sh.")
print("PERINGATAN: logo sangat lebar; pastikan hanya lambang daun (tanpa tulisan) yang dipakai.") @@> print("WARNING: the logo is very wide; use only the leaf emblem (no lettering).")
say "Plymouth: logo sementara dari seni braille tema batik-malam" @@> say "Plymouth: placeholder logo from the batik-malam braille art"
die "tidak ada logo Kayon. Taruh PNG resmi di assets/plymouth/kayon.png lalu jalankan ulang." @@> die "no Kayon logo found. Put the official PNG at assets/plymouth/kayon.png and run again."
echo "GALAT: aksara-niri-session tidak ada; jalankan setup-v06.sh" @@> echo "ERROR: aksara-niri-session is missing; run setup-v06.sh"
echo "!! assets/plymouth/kayon.png belum ada: splash memakai logo sementara." @@> echo "!! assets/plymouth/kayon.png not found: the splash uses a placeholder logo."
NIRIV=tidak-ada @@> NIRIV=none
echo "!! PERINGATAN: cache-niri/niri belum ada -> ISO ini default XFCE." @@> echo "!! WARNING: cache-niri/niri not found -> this ISO defaults to XFCE."
echo "!! Jalankan ./build-niri.sh dulu agar Niri jadi default." @@> echo "!! Run ./build-niri.sh first to make Niri the default."
echo "SUKSES:" @@> echo "SUCCESS:"
echo "Saat boot, cocokkan dengan: cat /etc/aksara-build-id" @@> echo "At boot, compare with: cat /etc/aksara-build-id"
echo "GAGAL (kode $rc). Log: ${LOGF:-tidak ada}" @@> echo "FAILED (code $rc). Log: ${LOGF:-none}"
'^E:|ERROR|GAGAL|HILANG|Unable to locate|##### ' @@> '^E:|ERROR|FAILED|MISSING|Unable to locate|##### '
echo "##### BUILD GAGAL: $* #####" @@> echo "##### BUILD FAILED: $* #####"
echo "Tahap terakhir yang selesai:" @@> echo "Last completed stage:"
echo "  HILANG: $f" @@> echo "  MISSING: $f"
echo "  HILANG: $INC/usr/share/backgrounds/aksara/default.*" @@> echo "  MISSING: $INC/usr/share/backgrounds/aksara/default.*"
die "$missing file dari tahap sebelumnya hilang (daftar di atas). Jalankan skrip tahap yang sesuai (v0.4 fix/hardening, v0.5) lalu ulangi." @@> die "$missing file(s) from earlier stages are missing (listed above). Run the matching stage script (v0.4 fix/hardening, v0.5) and try again."
say "Manifest: semua fitur tahap sebelumnya masih ada." @@> say "Manifest: every feature from earlier stages is still present."
say "SINTAKS ERROR: $f" @@> say "SYNTAX ERROR: $f"
say "SELFTEST GAGAL: @@> say "SELFTEST FAILED:
say "ASET HILANG: $f" @@> say "ASSET MISSING: $f"
say "PLACEHOLDER belum terganti:" @@> say "Unreplaced placeholders:"
say "PERINGATAN: sisa penamaan lama ditemukan di:" @@> say "WARNING: leftovers of the old naming found in:"
die "ada galat di atas; perbaiki sebelum build." @@> die "errors above; fix them before building."
say "Semua pemeriksaan sintaks dan uji mandiri lulus." @@> say "All syntax checks and self-tests passed."
echo "=== Setup Aksara OS v$VERSION_LABEL selesai ===" @@> echo "=== Aksara OS v$VERSION_LABEL setup complete ==="
echo "Cadangan file lama : $BK" @@> echo "Backup of old files: $BK"
echo "Lambang Kayon      : assets/plymouth/kayon.png (PNG transparan, tanpa tulisan); bantu: tools/prepare-kayon.sh" @@> echo "Kayon emblem       : assets/plymouth/kayon.png (transparent PNG, no lettering); helper: tools/prepare-kayon.sh"
echo "Langkah berikut    : ./build-niri.sh (sekali, bila belum) lalu ./build.sh" @@> echo "Next step          : ./build-niri.sh (once, if not done yet), then ./build.sh"
say "Target versi   : Aksara OS $LABEL" @@> say "Target version : Aksara OS $LABEL"
say "Hook live/     : $nl file | normal/ : $nn file" @@> say "Hooks in live/ : $nl file(s) | normal/ : $nn file(s)"
say "branding.desc  : TIDAK ADA ($BRANDING)" @@> say "branding.desc  : MISSING ($BRANDING)"
say "    ^ hook ini hanya menulis VERSION bila belum ada. Devuan sudah punya VERSION=\"5 (daedalus)\" di os-release, jadi nilainya tidak pernah berubah." @@> say "    ^ this hook only writes VERSION when it is missing. Devuan already defines VERSION=\"5 (daedalus)\" in os-release, so the value never changed."
say "container-build.sh (cek versi/hook):" @@> say "container-build.sh (version/hook checks):"
say ".aksara-version : belum ada" @@> say ".aksara-version : not created yet"
say "Log terakhir    : $log" @@> say "Latest log     : $log"
say "    baris log yang menyebut hook: $(grep -ciE 'hook' "$log" || true)" @@> say "    log lines mentioning hooks: $(grep -ciE 'hook' "$log" || true)"
say "hook: $moved file dipindah $1/ -> $2/" @@> say "hooks: $moved file(s) moved $1/ -> $2/"
say "hook: folder dibiarkan (mode keep, dipakai: $HD/)" @@> say "hooks: folders left as they are (keep mode, using: $HD/)"
say "hook lama dihapus: $f" @@> say "old hook removed: $f"
say "hook os-release ditulis ulang: $H" @@> say "os-release hook rewritten: $H"
warn "$BRANDING tidak ada; jalankan setup-v0.6.sh dulu." @@> warn "$BRANDING is missing; run setup-v0.6.sh first."
say "versi ISO: aksara-os-v${AKSARA_VERSION}-amd64.iso (.aksara-version ditulis)" @@> say "ISO version: aksara-os-v${AKSARA_VERSION}-amd64.iso (.aksara-version written)"
warn "container-build.sh tidak ada; lewati." @@> warn "container-build.sh is missing; skipping."
warn "titik sisip ('if [ \"\$MISS\" -gt 0 ]') tidak ditemukan di container-build.sh; cek versi tidak dipasang. Kirim 20 baris terakhirnya ke Claude." @@> warn "insertion point ('if [ \"\$MISS\" -gt 0 ]') not found in container-build.sh; version checks not installed. Send its last 20 lines to Claude."
die "container-build.sh salah sintaks setelah dipatch; pulihkan dari $BK" @@> die "container-build.sh has a syntax error after patching; restore it from $BK"
warn "masih ada cek berisi nomor versi lama di container-build.sh:" @@> warn "container-build.sh still contains checks with an old version number:"
say "container-build.sh: cek versi diganti (membaca .aksara-version)" @@> say "container-build.sh: version checks replaced (they read .aksara-version)"
say "skrip setup: $n file diarahkan ke config/hooks/$HD (supaya tidak membuat ulang hook di folder lama)" @@> say "setup scripts: $n file(s) now point to config/hooks/$HD (so hooks are not recreated in the old folder)"
say; say "== Pemeriksaan akhir ==" @@> say; say "== Final check =="
say "  GAGAL branding.desc" @@> say "  FAIL branding.desc"
say "  GAGAL hook os-release" @@> say "  FAIL os-release hook"
say "  OK  container-build.sh (cek versi dari .aksara-version)" @@> say "  OK  container-build.sh (version checks read .aksara-version)"
say "  GAGAL container-build.sh" @@> say "  FAIL container-build.sh"
say "  GAGAL masih ada hook di config/hooks/$other" @@> say "  FAIL hooks still present in config/hooks/$other"
say "  OK  semua hook ada di config/hooks/$HD ($(ls config/hooks/$HD/*.hook.* 2>/dev/null | wc -l) file)" @@> say "  OK  all hooks are in config/hooks/$HD ($(ls config/hooks/$HD/*.hook.* 2>/dev/null | wc -l) files)"
say "  GAGAL sintaks: $f" @@> say "  FAIL syntax: $f"
say "  GAGAL placeholder belum terganti" @@> say "  FAIL unreplaced placeholder"
say "(--check: tidak ada yang diubah)" @@> say "(--check: nothing was changed)"
say "=== Perbaikan selesai. Cadangan: $BK ===" @@> say "=== Fix complete. Backup: $BK ==="
say "Langkah berikut (bersihkan sisa build lama lalu bangun ulang):" @@> say "Next (clean the old build leftovers, then rebuild):"
say "=== Ada langkah yang gagal (lihat GAGAL di atas). Cadangan: $BK ===" @@> say "=== Some steps failed (see FAIL above). Backup: $BK ==="
TABLE
  for f in $(setup_files) build.sh container-build.sh fix-v06.sh build-niri.sh import-wallpapers.sh; do
    [ -f "$f" ] || continue
    bk "$f"
    repl "$f" "$WORK/tr.txt" | sed 's/^/  /'
    bash -n "$f" || die "$f has a syntax error after the translation; restore it from $BK"
    n=$((n + 1))
  done
  say "english: $n script(s) processed"

  # Audit: report what is still Indonesian (cultural content such as the Pasaran calendar is left alone)
  grep -rnIiE \
    --exclude-dir=.build --exclude-dir=chroot --exclude-dir=binary --exclude-dir=cache --exclude-dir=cache-niri \
    --exclude-dir=.git --exclude-dir=backups --exclude-dir=logs --exclude-dir=assets \
    --exclude=polish-v06.sh --exclude='aksara-pasaran*' --exclude='aksara-translit*' --exclude='aksara-motd*' \
    -e '\b(dan|yang|untuk|tidak|sedang|berhasil|gagal|galat|peringatan|silakan|memasang|menjalankan|selesai|jangan|sudah|belum|mohon|membuat|karena|dengan|bukan|dipindahkan|cadangan|dilewati|dibuat|ditemukan|langkah|berikut|lambang|jalankan|periksa|memeriksa|ditulis|hanya|semua|taruh|bila|tanpa|sisa|penamaan|hilang|diganti|terganti|sintaks|perbaiki|ulangi|sebelumnya|lulus|tersimpan|pindahkan|kirim|wajib|opsional|dibuang|ketersediaan|sementara|resmi|cocokkan|sukses)\b' \
    . > "$AUD" 2>/dev/null || true
  n="$(wc -l < "$AUD")"
  if [ "$n" -eq 0 ]; then
    say "english: no Indonesian words left in the scripts and config"
  else
    warn "english: $n line(s) still look Indonesian; the full list is in $WS/$AUD (first 12 below). Send the file to Claude to translate them."
    head -n 12 "$AUD" | cut -c1-170
  fi
}

# ======================================================================
# 09. VERIFY: quick self-check of the workspace
# ======================================================================
mod_verify() {
  local bad=0 f
  ok()   { say "  OK    $*"; }
  fail() { say "  FAIL  $*"; bad=1; }
  say; say "== Verification =="
  rm -rf "$INC/usr/local/lib/calamares/modules/aksaradesktop/__pycache__"
  [ "$(wc -l < "$THEME_FF/logo.txt" 2>/dev/null || echo 0)" -eq 22 ] && ok "fastfetch logo: 22 rows" || fail "fastfetch logo is not the compact 22-row Kayon"
  grep -q '"width"' "$THEME_FF/config.jsonc.tmpl" 2>/dev/null && ok "fastfetch template has logo width/height" || fail "fastfetch template"
  [ "$(grep -c '^    - id:' "$CAL/modules/packagechooser_desktop.conf" 2>/dev/null || echo 0)" -eq 4 ] && ok "chooser lists 4 desktops" || fail "chooser does not list 4 desktops"
  ls "$INC"/usr/share/aksara/previews/*.png >/dev/null 2>&1 && fail "preview images still present" || ok "chooser is text-only: no preview images"
  grep -q 'cinnamon' "$INC/usr/local/lib/calamares/modules/aksaradesktop/main.py" 2>/dev/null && python3 -c "import ast,sys; ast.parse(open(sys.argv[1], encoding='utf-8').read())" "$INC/usr/local/lib/calamares/modules/aksaradesktop/main.py" 2>/dev/null && ok "aksaradesktop module accepts cinnamon" || fail "aksaradesktop module"
  sh -n "$INC/usr/local/sbin/aksara-apply-desktop" 2>/dev/null && grep -q CINNAMON_PKGS "$INC/usr/local/sbin/aksara-apply-desktop" && ok "apply-desktop handles cinnamon" || fail "apply-desktop"
  grep -q cinnamon config/package-lists/*.list.chroot 2>/dev/null && ok "Cinnamon is in a package list" || fail "no package list contains cinnamon"
  if [ -f "$PLY/bar-fill.png" ] && [ -f "$PLY/glow.png" ]; then ok "plymouth theme: new assets + script"; else warn "plymouth: new assets are not in place (see the warning above)"; fi
  grep -q 'width = 380' "$GRUBT/theme.txt" 2>/dev/null && ok "grub: compact box" || fail "grub theme was not compacted"
  ls config/package-lists/aksara-fish.list.chroot >/dev/null 2>&1 && ok "fish is an optional package" || fail "fish list"
  { [ -x "$INC/etc/init.d/aksara-live-autologin" ] && [ -L "$INC/etc/runlevels/default/aksara-live-autologin" ] && sh -n "$INC/etc/init.d/aksara-live-autologin"; } && ok "live-only autologin service" || fail "live-only autologin service"
  grep -q 'gfxmode=1280x720' config/hooks/*/0100-aksara-grub.hook.binary 2>/dev/null && ok "grub: gfxmode asks for 1280x720" || fail "grub gfxmode"
  grep -q 'SetUpdateStatusFunction' "$PLY/aksara-kayon.script" 2>/dev/null && grep -q 'status=complete' "$INC/usr/local/sbin/aksara-plymouth-quit" && ok "plymouth: bar finishes before login" || fail "plymouth finish"
  grep -q 'cmd_install' "$INC/usr/local/bin/aksara" 2>/dev/null && ok "aksara install/search/remove" || fail "aksara install/search/remove"
  ! grep -qiE '#(d6be50|d6761e|e0533a)' "$INC/etc/skel/.config/i3/config" "$GRUBT/theme.txt" 2>/dev/null && ok "palette: no vivid legacy colors left" || fail "palette still has vivid colors"
  grep -q 'aksara-bar' "$INC/etc/skel/.config/waybar/style.css" 2>/dev/null && python3 -m json.tool "$INC/etc/skel/.config/waybar/config" >/dev/null 2>&1 && ok "waybar: quiet type-led bar" || fail "waybar bar design"
  [ -x config/hooks/live/0850-aksara-wallpaper.hook.chroot ] && sh -n config/hooks/live/0850-aksara-wallpaper.hook.chroot && ok "wallpaper hook (stock wallpapers removed at build)" || fail "wallpaper hook"
  [ -x config/hooks/live/0860-aksara-boot.hook.chroot ] && sh -n config/hooks/live/0860-aksara-boot.hook.chroot && ok "boot hook (parallel services)" || fail "boot hook"
  grep -q 'height = 150' tools/make-grub-theme.py 2>/dev/null && ok "grub: box height fits the entries" || fail "grub box height"
  [ -f "$PLY/ring.png" ] && grep -q Rotate "$PLY/aksara-kayon.script" && ok "plymouth: rotating ring" || fail "plymouth ring"
  [ -x config/hooks/live/5100-aksara-locale.hook.chroot ] && sh -n config/hooks/live/5100-aksara-locale.hook.chroot && ok "late locale hook (after live-build defaults)" || fail "late locale hook"
  for f in $(setup_files) build.sh container-build.sh fix-v06.sh; do
    [ -f "$f" ] || continue
    bash -n "$f" 2>/dev/null && ok "syntax: $f" || fail "syntax: $f"
  done
  grep -q 'POLISH CHECKS (polish-v06)' container-build.sh 2>/dev/null && ok "container-build.sh has the polish checks" || warn "container-build.sh has no polish checks"
  if grep -rIli --exclude-dir=backups --exclude-dir=logs --exclude-dir=cache-niri --exclude=polish-v06.sh 'r''ich' config tools build.sh container-build.sh 2>/dev/null | grep -q .; then
    fail "old naming found in config/tools (see: grep -rIli 'r''ich' config tools)"
  fi
  [ "$bad" -eq 0 ] || die "some checks failed (see FAIL above)"
}

# ======================================================================
# MAIN
# ======================================================================
usage() {
  cat <<'USAGE'
Usage: ./polish-v06.sh [--list] [--only a,b] [--skip a,b] [--from-setup]
Env  : AKSARA_WS, PLY_SRC (folder with kayon.png glow.png bar-track.png bar-fill.png)
USAGE
}

run_mod() {
  local m="$1"
  if [ -n "$ONLY" ] && ! has "$ONLY" "$m"; then return 0; fi
  if [ -n "$SKIP" ] && has "$SKIP" "$m"; then return 0; fi
  if [ "$FROM_SETUP" = 1 ] && [ "$m" = integrate ]; then return 0; fi
  echo; echo "== [polish: $m] =="
  "mod_$m"
}

main() {
  ONLY=""; SKIP=""; FROM_SETUP=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --list) echo "$MODULES"; exit 0 ;;
      --only) ONLY="${2:-}"; shift 2 ;;
      --skip) SKIP="${2:-}"; shift 2 ;;
      --from-setup) FROM_SETUP=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) usage; exit 2 ;;
    esac
  done
  init_env
  local m
  for m in $MODULES; do run_mod "$m"; done
  if [ "$(id -u)" -eq 0 ]; then chown -R "$OWNER:$OWNER" "$WS" 2>/dev/null || true; fi
  echo
  echo "=== Polish complete. Backup of changed files: $BK ==="
  echo "Next: clean the old build and rebuild"
  echo "  cd \"$WS\" && sudo rm -rf .build chroot binary && rm -f ./*.iso ./*.iso.sha256"
  echo "  ./build.sh 2>&1 | tee \"logs/rebuild-\$(date +%Y%m%d-%H%M).log\""
}

main "$@"
