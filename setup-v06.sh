#!/usr/bin/env bash
# setup-v06.sh: Aksara OS v0.7 setup (idempotent, modular)
# Layers on top of the v0.4/v0.5 stages and verifies at the end that nothing from them is missing.
#   ./setup-v06.sh              run every module
#   ./setup-v06.sh --list       list modules
#   ./setup-v06.sh --only a,b   run only these modules
#   ./setup-v06.sh --skip a,b   skip these modules
set -euo pipefail

# ----------------------------------------------------------------------
# Knobs (override via environment)
# ----------------------------------------------------------------------
AKSARA_VERSION="${AKSARA_VERSION:-0.98}"
AKSARA_CHANNEL="${AKSARA_CHANNEL-development}"          # empty = final release
VERSION_LABEL="$AKSARA_VERSION${AKSARA_CHANNEL:+ ($AKSARA_CHANNEL)}"
VERSION_SHORT="$AKSARA_VERSION${AKSARA_CHANNEL:+-dev}"
CALAMARES_NAME="${CALAMARES_NAME:-show}"                # show | hide
AKSARA_BOOTLOADERS="${AKSARA_BOOTLOADERS:-grub-pc,grub-efi}"
if [ "$CALAMARES_NAME" = show ]; then
  WSC=true;  POWERED="Installer powered by Calamares"
  GENERIC="System Installer (Calamares)"; TAIL=" with the Calamares installer"
else
  WSC=false; POWERED=""
  GENERIC="System Installer"; TAIL=""
fi

MODULES="prereq backup version packages osrelease shell fastfetch nusantara accent keys sound desktop grub plymouth calamares hooks buildscripts polish manifest checks"

# ----------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------
say()  { printf '%s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
has()  { case ",$1," in *",$2,"*) return 0 ;; esac; return 1; }
esc()  { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }
subst() { sed -i "s|@$2@|$(esc "$3")|g" "$1"; }     # subst FILE KEY VALUE
mkx()  { chmod 0755 "$@"; }
rm_old() {
  local f="$1"
  if [ -e "$f" ]; then
    mkdir -p "$BK/$(dirname "$f")"; mv -f "$f" "$BK/$f"; say "moved to backup: $f"
  fi
}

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
  OWNER="${SUDO_USER:-$(id -un)}"
  if [ "$(id -u)" -eq 0 ]; then AS_ROOT=""; else AS_ROOT="sudo"; fi
  INC=config/includes.chroot
  HK=config/hooks/live
  SK=$INC/etc/skel/.config
  CAL=$INC/etc/calamares
  TOOLS=tools
  ASSET_KAYON=assets/plymouth/kayon.png
  BK="$WS/backups/v06-$(date +%Y%m%d-%H%M%S)"
  OLD="r""ich"                                           # old naming, cleaned up below
  mkdir -p logs "$TOOLS" assets/plymouth "$HK" config/package-lists \
           "$INC/usr/local/bin" "$INC/usr/local/sbin" "$INC/usr/bin" "$INC/etc/xdg/autostart" \
           "$INC/etc/lightdm/lightdm.conf.d" "$INC/usr/share/aksara/shortcuts" \
           "$INC/usr/share/sounds/aksara" "$SK"
  say "Workspace : $WS"
  say "Versi     : Aksara OS $VERSION_LABEL"
}

# ======================================================================
# 01. PREREQ
# ======================================================================
mod_prereq() {
  command -v python3 >/dev/null || die "python3 is required on the host"
  local f
  for f in "$INC" "$CAL/branding/aksara/branding.desc" "$SK/niri/config.kdl" \
           "$INC/usr/local/bin/aksara-translit" "$INC/usr/local/bin/aksara-pasaran"; do
    [ -e "$f" ] || die "$f is missing. Run the v0.4/v0.5 stage scripts first."
  done
  if [ ! -f "$ASSET_KAYON" ]; then
    warn "assets/plymouth/kayon.png not found: a placeholder logo is rendered from braille art. Put the official Kayon emblem (transparent PNG) there."
  fi
}

# ======================================================================
# 02. BACKUP
# ======================================================================
mod_backup() {
  mkdir -p "$BK"
  local f
  for f in auto/config build.sh container-build.sh build-niri.sh import-wallpapers.sh \
           config/package-lists/*.list.chroot "$HK"/*.hook.* \
           "$SK/niri/config.kdl" "$SK/waybar/config" "$SK/waybar/style.css" "$SK/i3/config" \
           "$INC/usr/local/bin/aksara" "$INC/usr/local/bin/aksara-wallpaper" \
           "$CAL/branding/aksara/branding.desc" "$CAL/branding/aksara/show.qml" "$CAL/modules/grubcfg.conf" \
           "$INC/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script" \
           "$INC/usr/share/aksara/themes/batik-malam/fastfetch/config.jsonc.tmpl"; do
    if [ -f "$f" ]; then mkdir -p "$BK/$(dirname "$f")"; cp -a "$f" "$BK/$f"; fi
  done
  say "Backup: $BK"
}

# ======================================================================
# 03. VERSION (ISO name, volume label, bootloaders, Calamares branding)
# ======================================================================
mod_version() {
  local AC=auto/config br qml
  sed -i -E "s|--image-name \"aksara-os[^\"]*\"|--image-name \"aksara-os-${AKSARA_VERSION}\"|" "$AC"
  sed -i -E "s|--iso-volume \"AKSARA_OS[^\"]*\"|--iso-volume \"AKSARA_OS_${AKSARA_VERSION//./_}\"|" "$AC"
  sed -i -E "s|--bootloaders \"[^\"]*\"|--bootloaders \"${AKSARA_BOOTLOADERS}\"|" "$AC"
  if ! grep -q 'locales=en_US.UTF-8' "$AC"; then
    sed -i 's/username=aksara hostname=aksara-os"/username=aksara hostname=aksara-os locales=en_US.UTF-8 keyboard-layouts=us"/' "$AC"
  fi
  grep -q 'locales=en_US.UTF-8' "$AC" || warn "--bootappend-live not found in auto/config; add 'locales=en_US.UTF-8' manually."

  br="$CAL/branding/aksara/branding.desc"
  sed -i -E 's|^( +version: +).*|\1"@VL@"|; s|^( +shortVersion: +).*|\1"@VS@"|; s|^( +versionedName: +).*|\1"Aksara OS @VL@"|; s|^( +shortVersionedName: +).*|\1"Aksara @VS@"|' "$br"
  sed -i -E "s|^welcomeStyleCalamares: .*|welcomeStyleCalamares: $WSC|" "$br"
  subst "$br" VL "$VERSION_LABEL"; subst "$br" VS "$VERSION_SHORT"

  qml="$CAL/branding/aksara/show.qml"
  sed -i -E 's|(Welcome to Aksara OS\\n)[^"]*|\1@VL@|' "$qml"
  sed -i -E 's|^( +text: )"(Installer powered by Calamares)?"$|\1"@PW@"|' "$qml"
  subst "$qml" VL "$VERSION_LABEL"; subst "$qml" PW "$POWERED"
  if [ -z "$AKSARA_CHANNEL" ]; then sed -i 's|This is a development build\.|Enjoy your new system.|' "$qml"; fi
}

# ======================================================================
# 04. PACKAGES (checked against the Devuan Daedalus repository first)
# ======================================================================
mod_packages() {
  local -a REQ_PKGS OPT_PKGS bad_req
  local p
  REQ_PKGS=(
    # Niri / Wayland
    swaylock swaybg foot wofi waybar mako-notifier wl-clipboard grim slurp brightnessctl
    xwayland xdg-desktop-portal xdg-desktop-portal-gtk
    # Audio
    pipewire pipewire-pulse pipewire-alsa wireplumber pavucontrol alsa-utils
    # Daily apps
    thunar thunar-volman thunar-archive-plugin tumbler gvfs xarchiver firefox-esr btop mousepad
    xdg-user-dirs xdg-user-dirs-gtk
    # i3
    i3 i3status i3lock rofi feh arandr dunst
    # XFCE4
    xfce4 xfce4-goodies xfce4-terminal xfce4-power-manager
    # Login and network
    lightdm lightdm-gtk-greeter network-manager network-manager-gnome lxpolkit
    # Boot splash, GRUB theme fonts, accent sync (Pillow), notifications
    plymouth grub-common python3 python3-pil libnotify-bin
    # CLI utilities
    unzip zip p7zip-full rsync less man-db bash-completion ntfs-3g exfatprogs
  )
  OPT_PKGS=(
    alacritty fuzzel pipewire-bin pulseaudio-utils
    libreoffice-writer libreoffice-calc libreoffice-impress libreoffice-gtk3
    vlc gimp evince gparted blueman
    firmware-linux-nonfree firmware-iwlwifi firmware-realtek firmware-atheros
    firmware-misc-nonfree firmware-amd-graphics intel-microcode amd64-microcode
  )

  : > logs/missing.txt
  if [ "${SKIP_PKGCHECK:-0}" != 1 ] && command -v podman >/dev/null 2>&1; then
    say "Checking package availability in the Devuan Daedalus repository (1-2 minutes)..."
    printf '%s\n' "${REQ_PKGS[@]}" "${OPT_PKGS[@]}" | sort -u > logs/packages.txt
    cat > logs/pkgcheck.sh <<'PKGCHECK'
#!/bin/bash
set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl ca-certificates >/dev/null
KURL="http://pkgmaster.devuan.org/devuan/pool/main/d/devuan-keyring/"
KDEB="$(curl -fsSL "$KURL" | grep -o 'devuan-keyring_[^"<>]*_all\.deb' | sort -uV | tail -1)"
curl -fsSL -o /tmp/dk.deb "${KURL}${KDEB}"
dpkg -i /tmp/dk.deb >/dev/null
rm -f /etc/apt/sources.list /etc/apt/sources.list.d/*
echo "deb [signed-by=/usr/share/keyrings/devuan-archive-keyring.gpg] http://pkgmaster.devuan.org/merged excalibur main contrib non-free non-free-firmware" > /etc/apt/sources.list
apt-get update -qq
: > /w/missing.txt
while read -r p; do
  [ -n "$p" ] || continue
  apt-cache show "$p" >/dev/null 2>&1 || echo "$p" >> /w/missing.txt
done < /w/packages.txt
PKGCHECK
    if $AS_ROOT podman run --rm -v "$WS/logs:/w:Z" docker.io/library/debian:13 bash /w/pkgcheck.sh; then
      $AS_ROOT chown -R "$OWNER:$OWNER" logs
    else
      warn "the package check could not run; the list is written without filtering."
      $AS_ROOT chown -R "$OWNER:$OWNER" logs || true
      : > logs/missing.txt
    fi
  else
    say "Package check skipped (SKIP_PKGCHECK=1 or podman is not installed)."
  fi

  declare -A MISS=()
  while read -r p; do
    if [ -n "$p" ]; then MISS["$p"]=1; fi
  done < logs/missing.txt

  bad_req=()
  for p in "${REQ_PKGS[@]}"; do
    if [ -n "${MISS[$p]:-}" ]; then bad_req+=("$p"); fi
  done
  if [ "${#bad_req[@]}" -gt 0 ]; then
    die "required packages missing from Daedalus: ${bad_req[*]} (move them to OPT_PKGS or remove them)."
  fi

  : > logs/dropped-packages.txt
  {
    echo "# Aksara OS desktop list (generated by setup-v06.sh; rewritten on every run)"
    echo "# --- required ---"
    printf '%s\n' "${REQ_PKGS[@]}"
    echo "# --- optional (packages missing from Daedalus are dropped; see logs/dropped-packages.txt) ---"
    for p in "${OPT_PKGS[@]}"; do
      if [ -n "${MISS[$p]:-}" ]; then echo "$p" >> logs/dropped-packages.txt; else echo "$p"; fi
    done
  } > config/package-lists/aksara-desktop.list.chroot
  if [ -s logs/dropped-packages.txt ]; then
    say "Optional packages dropped: $(tr '\n' ' ' < logs/dropped-packages.txt)"
  fi

  rm_old "config/package-lists/aksara-${OLD}.list.chroot"                 # replaced by aksara-desktop
  if [ -f config/package-lists/aksara.list.chroot ]; then sed -i '/^cinnamon$/d' config/package-lists/aksara.list.chroot; fi
}

# ======================================================================
# 05. OS-RELEASE (fixed: every value quoted, self-tested in the chroot)
# ======================================================================
mod_osrelease() {
  rm_old "$HK/0310-version.hook.chroot"                                   # merged into 0300
  cat > "$HK/0300-os-release.hook.chroot" <<'HOOK0300'
#!/bin/sh
# Write os-release with every value quoted so that `. /etc/os-release` never breaks.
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
HOME_URL="https://github.com/kali21rt/Aksara-OS"
SUPPORT_URL="https://github.com/kali21rt/Aksara-OS/issues"
BUG_REPORT_URL="https://example.org/aksara-os/issues"
OSR
ln -s ../usr/lib/os-release /etc/os-release
printf 'Aksara OS %s \\n \\l\n\n' '@VERSION_LABEL@' > /etc/issue
printf 'Aksara OS %s\n' '@VERSION_LABEL@' > /etc/issue.net
out=$(sh -c '. /etc/os-release' 2>&1) || { echo "ERROR: os-release does not parse: $out" >&2; exit 1; }
[ -z "$out" ] || { echo "ERROR: os-release printed output: $out" >&2; exit 1; }
exit 0
HOOK0300
  subst "$HK/0300-os-release.hook.chroot" VERSION_LABEL "$VERSION_LABEL"
  subst "$HK/0300-os-release.hook.chroot" VERSION_ID "$AKSARA_VERSION"
}

# ======================================================================
# 06. SHELL: clean terminals (no fastfetch autorun), Nusantara MOTD hook
# ======================================================================
mod_shell() {
  cat > "$HK/0120-shell-init.hook.chroot" <<'HOOK0120'
#!/bin/sh
# Terminals stay clean: no fastfetch on start. A short Nusantara greeting replaces it.
for f in /etc/skel/.bashrc /root/.bashrc; do
  [ -f "$f" ] || continue
  sed -i '/fastfetch/d' "$f"
  if ! grep -q '>>> aksara-motd' "$f"; then
    cat >> "$f" <<'RC'

# >>> aksara-motd
# Nusantara greeting (turn off with: aksara motd off)
if [ -n "$PS1" ] && [ -t 1 ] && [ -z "$AKSARA_MOTD_SHOWN" ] && command -v aksara-motd >/dev/null 2>&1; then
  export AKSARA_MOTD_SHOWN=1
  aksara-motd
fi
# <<< aksara-motd
RC
  fi
done
exit 0
HOOK0120
}

# ======================================================================
# 07. FASTFETCH: install-only hook + minimalist theme layout
# ======================================================================
mod_fastfetch() {
  cat > "$HK/0100-fastfetch.hook.chroot" <<'HOOK0100'
#!/bin/sh
# fastfetch is not in the Daedalus repository: install the official .deb. No terminal autorun.
cd /tmp || exit 0
ok=0
for i in 1 2 3; do
  if curl -fsSL -o fastfetch.deb https://github.com/fastfetch-cli/fastfetch/releases/latest/download/fastfetch-linux-amd64.deb; then
    ok=1; break
  fi
  sleep 5
done
if [ "$ok" = 1 ]; then
  apt-get install -y ./fastfetch.deb || echo "WARNING: fastfetch install failed" >&2
else
  echo "WARNING: could not download fastfetch" >&2
fi
rm -f fastfetch.deb
exit 0
HOOK0100

  local T="$INC/usr/share/aksara/themes/batik-malam/fastfetch"
  mkdir -p "$T"
  cat > "$T/config.jsonc.tmpl" <<'FFTMPL'
{
  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
  "logo": {
    "type": "file-raw",
    "source": "~/.config/fastfetch/aksara-logo.txt",
    "padding": { "top": 1, "left": 3, "right": 5 }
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
}

# ======================================================================
# 08. NUSANTARA MOTD
# ======================================================================
mod_nusantara() {
  cat > "$INC/usr/local/bin/aksara-motd" <<'MOTD'
#!/usr/bin/env python3
"""aksara-motd: a short Nusantara greeting for new terminals (Gregorian date, Javanese weton, a proverb)."""
import argparse
import getpass
import importlib.machinery
import importlib.util
import os
import random
import sys
from datetime import datetime

BIN = os.environ.get("AKSARA_BIN_DIR", "/usr/local/bin")

QUOTES = [
    ("Alon-alon waton kelakon.", "Slowly, as long as it gets done.", "Javanese proverb"),
    ("Urip iku urup.", "Life is a flame: to live is to give light.", "Javanese proverb"),
    ("Memayu hayuning bawana.", "Make the world beautiful and keep it so.", "Javanese philosophy"),
    ("Rukun agawe santosa, crah agawe bubrah.", "Harmony makes us strong; discord makes us fall.", "Javanese proverb"),
    ("Sapa nandur bakal ngunduh.", "Whoever plants will harvest.", "Javanese proverb"),
    ("Nrimo ing pandum.", "Accept your portion with a grateful heart.", "Javanese wisdom"),
    ("Aja dumeh.", "Do not be arrogant because of what you have or are.", "Javanese wisdom"),
    ("Sepi ing pamrih, rame ing gawe.", "Free of selfish motives, full of work.", "Javanese wisdom"),
    ("Becik ketitik, ala ketara.", "The good will be seen and the bad will be revealed.", "Javanese proverb"),
    ("Ing ngarsa sung tuladha, ing madya mangun karsa, tut wuri handayani.",
     "In front, set an example; in the middle, build spirit; behind, give encouragement.", "Ki Hajar Dewantara"),
    ("Bhinneka Tunggal Ika.", "Unity in diversity.", "Mpu Tantular, Kakawin Sutasoma"),
    ("Air tenang menghanyutkan.", "Still water runs deep.", "Indonesian proverb"),
    ("Tong kosong nyaring bunyinya.", "An empty barrel makes the loudest sound.", "Indonesian proverb"),
    ("Berakit-rakit ke hulu, berenang-renang ke tepian.",
     "Paddle upstream now, swim ashore later: effort first, rest after.", "Malay pantun"),
]
EN_DAY = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
EN_MON = ["January", "February", "March", "April", "May", "June", "July", "August",
          "September", "October", "November", "December"]
ID_DAY = ["Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu", "Minggu"]
ID_MON = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus",
          "September", "Oktober", "November", "Desember"]


def load(name, filename):
    path = os.path.join(BIN, filename)
    try:
        loader = importlib.machinery.SourceFileLoader(name, path)
        spec = importlib.util.spec_from_loader(name, loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
        return mod
    except Exception:
        return None


def greeting(hour):
    if hour < 11:
        return "Sugeng enjing"
    if hour < 15:
        return "Sugeng siyang"
    if hour < 18:
        return "Sugeng sonten"
    return "Sugeng ndalu"


def main():
    ap = argparse.ArgumentParser(prog="aksara-motd",
                                 description="Short Nusantara greeting: date, Javanese weton, a proverb.")
    ap.add_argument("--plain", action="store_true", help="no colors")
    ap.add_argument("--random", action="store_true", help="random proverb instead of the daily one")
    ap.add_argument("--lang", choices=["en", "id"], default=os.environ.get("AKSARA_MOTD_LANG", "en"),
                    help="language of the date line (default: en)")
    ap.add_argument("--force", action="store_true", help="show even when disabled")
    a = ap.parse_args()

    cfg = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "aksara")
    if not a.force and (os.environ.get("AKSARA_MOTD") == "0" or os.path.exists(os.path.join(cfg, "no-motd"))):
        return
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass

    now = datetime.now()
    today = now.date()
    days, mons = (ID_DAY, ID_MON) if a.lang == "id" else (EN_DAY, EN_MON)
    datestr = "%s, %d %s %d" % (days[today.weekday()], today.day, mons[today.month - 1], today.year)

    pas = load("aksara_pasaran", "aksara-pasaran")
    weton = ""
    if pas is not None:
        weton = "%s %s" % pas.weton(today)[:2]

    greet = greeting(now.hour)
    try:
        user = getpass.getuser()
    except Exception:
        user = ""
    script = ""
    tr = load("aksara_translit", "aksara-translit")
    if tr is not None:
        script = tr.translit(greet)

    idx = random.randrange(len(QUOTES)) if a.random else today.toordinal() % len(QUOTES)
    text, meaning, who = QUOTES[idx]

    color = sys.stdout.isatty() and not os.environ.get("NO_COLOR") and not a.plain
    truecolor = os.environ.get("COLORTERM", "") in ("truecolor", "24bit")
    gold, copper, dim = (("38;2;214;190;80", "38;2;214;118;34", "38;2;154;122;74") if truecolor
                         else ("38;5;179", "38;5;172", "38;5;137"))

    def c(code, s):
        return "\x1b[%sm%s\x1b[0m" % (code, s) if color else s

    print()
    head = "%s, %s" % (greet, user) if user else greet
    print("  " + c(gold, head) + (("   " + c(copper, script)) if script else ""))
    print("  " + c(dim, datestr) + ((c(dim, "  \u00b7  ") + c(copper, weton)) if weton else ""))
    print()
    print("  " + c(gold, "\u201c%s\u201d" % text))
    if a.lang == "id":
        print("  " + c(dim, "\u2014 %s" % who))
    else:
        print("  " + c(dim, "%s  \u2014 %s" % (meaning, who)))
    print()


if __name__ == "__main__":
    main()
MOTD
}

# ======================================================================
# 09. ACCENT DYNAMIC SYNC
# ======================================================================
mod_accent() {
  cat > "$INC/usr/local/bin/aksara-accent" <<'ACCENT'
#!/usr/bin/env python3
"""aksara-accent: keep window borders and the Waybar accent in tune with the wallpaper.

  aksara-accent sync [--quiet] [--force]   derive the accent from the current wallpaper
  aksara-accent set '#rrggbb'              choose a color by hand (switches to manual mode)
  aksara-accent identity                   the Kayon gold (#b49c62), manual mode
  aksara-accent auto                       back to automatic mode and sync now
  aksara-accent show                       print the current state"""
import argparse
import colorsys
import math
import os
import re
import subprocess
import sys
from pathlib import Path

IDENTITY = "#b49c62"
HEXRE = re.compile(r"^#[0-9a-fA-F]{6}$")
CFG = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
STATE = CFG / "aksara"
BGDIR = Path(os.environ.get("AKSARA_BG_DIR", "/usr/share/backgrounds/aksara"))


def read(path, default=""):
    try:
        return Path(path).read_text(encoding="utf-8").strip()
    except OSError:
        return default


def run(cmd):
    if os.environ.get("AKSARA_NO_RELOAD"):
        return
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    except OSError:
        pass


def current_wallpaper():
    saved = read(STATE / "wallpaper")
    if saved and Path(saved).is_file():
        return Path(saved)
    for name in ("default.jpg", "default.jpeg", "default.png"):
        if (BGDIR / name).is_file():
            return BGDIR / name
    return None


def from_image(path):
    """Dominant vivid hue of the image, re-toned into the Kayon palette range."""
    try:
        from PIL import Image
        im = Image.open(path).convert("RGB")
        im.thumbnail((96, 96))
        pixels = list(im.getdata())
    except Exception:
        return None
    weight, vx, vy = [0.0] * 36, [0.0] * 36, [0.0] * 36
    for r, g, b in pixels:
        h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        if s < 0.28 or l < 0.2 or l > 0.82:
            continue
        w = s * (1 - abs(l - 0.5))
        k = int(h * 36) % 36
        weight[k] += w
        vx[k] += w * math.cos(2 * math.pi * h)
        vy[k] += w * math.sin(2 * math.pi * h)
    best = max(range(36), key=lambda i: weight[i])
    if weight[best] < 3.0:
        return None
    hue = (math.atan2(vy[best], vx[best]) / (2 * math.pi)) % 1.0
    r, g, b = colorsys.hls_to_rgb(hue, 0.55, 0.36)
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def apply(hexv, quiet):
    hexv = hexv.lower()
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / "accent").write_text(hexv + "\n", encoding="utf-8")
    done = []

    waybar = CFG / "waybar"
    if waybar.is_dir():
        (waybar / "aksara-accent.css").write_text(
            "/* generated by aksara-accent */\n@define-color aksara_accent_sync %s;\n" % hexv, encoding="utf-8")
        run(["pkill", "-SIGUSR2", "waybar"])
        done.append("waybar")

    niri = CFG / "niri"
    if niri.is_dir():
        conf = niri / "config.kdl"
        if 'include "aksara-accent.kdl"' in read(conf):
            (niri / "aksara-accent.kdl").write_text(
                '// generated by aksara-accent\nlayout {\n    border {\n        active-color "%s"\n    }\n}\n' % hexv,
                encoding="utf-8")
            done.append("niri")
        else:  # includes were inlined at build time: edit the border color in place
            for f in (niri / "aksara-theme.kdl", conf):
                body = read(f)
                new = re.sub(r'(?m)^(\s*active-color\s+)"[^"]*"', lambda m: m.group(1) + '"%s"' % hexv, body)
                if body and new != body:
                    f.write_text(new + "\n", encoding="utf-8")
                    done.append("niri")
                    break

    i3conf = CFG / "i3" / "config"
    if i3conf.is_file():
        body = i3conf.read_text(encoding="utf-8")
        new = re.sub(r"(# >>> aksara-accent\n).*?(# <<< aksara-accent)",
                     lambda m: m.group(1) + "set $accent %s\n" % hexv + m.group(2), body, flags=re.S)
        if new != body:
            i3conf.write_text(new, encoding="utf-8")
            run(["i3-msg", "-q", "reload"])
            done.append("i3")

    if not quiet:
        print("accent %s -> %s" % (hexv, ", ".join(done) or "saved only"))


def sync(quiet, force):
    if read(STATE / "accent-mode", "auto") == "manual" and not force:
        if not quiet:
            print("accent mode is manual; use --force or 'aksara-accent auto'")
        return
    wall = current_wallpaper()
    hexv = from_image(wall) if wall else None
    apply(hexv or IDENTITY, quiet)


def main():
    ap = argparse.ArgumentParser(prog="aksara-accent", description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd")
    p = sub.add_parser("sync")
    p.add_argument("--quiet", action="store_true")
    p.add_argument("--force", action="store_true")
    p = sub.add_parser("set")
    p.add_argument("color")
    p.add_argument("--quiet", action="store_true")
    sub.add_parser("identity")
    sub.add_parser("auto")
    sub.add_parser("show")
    a = ap.parse_args()

    if a.cmd == "sync":
        sync(a.quiet, a.force)
    elif a.cmd == "set":
        if not HEXRE.match(a.color):
            sys.exit("aksara-accent: color must look like #b49c62")
        STATE.mkdir(parents=True, exist_ok=True)
        (STATE / "accent-mode").write_text("manual\n", encoding="utf-8")
        apply(a.color, a.quiet)
    elif a.cmd == "identity":
        STATE.mkdir(parents=True, exist_ok=True)
        (STATE / "accent-mode").write_text("manual\n", encoding="utf-8")
        apply(IDENTITY, False)
    elif a.cmd == "auto":
        STATE.mkdir(parents=True, exist_ok=True)
        (STATE / "accent-mode").write_text("auto\n", encoding="utf-8")
        sync(False, True)
    elif a.cmd == "show":
        print("accent    : %s" % read(STATE / "accent", IDENTITY))
        print("mode      : %s" % read(STATE / "accent-mode", "auto"))
        print("wallpaper : %s" % (current_wallpaper() or "none"))
    else:
        ap.print_help()


if __name__ == "__main__":
    main()
ACCENT

  # initial accent files shipped in the skeleton (identity gold); included/imported by the dotfiles
  mkdir -p "$SK/niri" "$SK/waybar" "$SK/aksara"
  cat > "$SK/niri/aksara-accent.kdl" <<'ACCKDL'
// generated by aksara-accent
layout {
    border {
        active-color "#b49c62"
    }
}
ACCKDL
  cat > "$SK/waybar/aksara-accent.css" <<'ACCCSS'
/* generated by aksara-accent */
@define-color aksara_accent_sync #b49c62;
ACCCSS
  rmdir "$SK/aksara" 2>/dev/null || true
}

# ======================================================================
# 10. SHORTCUTS VIEWER
# ======================================================================
mod_keys() {
  local D="$INC/usr/share/aksara/shortcuts"
  mkdir -p "$D"
  cat > "$D/niri.tsv" <<'KEYSNIRI'
## Apps
Super+Return | Open terminal
Super+T | Open terminal
Super+D | Application launcher
Super+E | File manager (Thunar)
Super+B | Web browser (Firefox)
Super+Alt+L | Lock the screen
Super+Shift+I | Install Aksara OS (live session)
## Windows
Super+Q | Close window
Super+Left / Right | Focus previous / next column
Super+Shift+Left / Right | Move column left / right
Super+R | Cycle column width presets
Super+F | Maximize column
Super+Shift+F | Fullscreen window
## Workspaces
Super+1 .. 4 | Go to workspace 1..4
Super+Shift+1 .. 4 | Move column to workspace 1..4
## System
Print | Screenshot
Super+Shift+W | Random wallpaper (accent follows)
Super+Shift+A | Re-sync accent color
Super+Slash | This shortcut list
Super+Shift+Slash | Niri built-in hotkey overlay
Super+Shift+E | Quit Niri
Volume / Brightness keys | Adjust volume and brightness
KEYSNIRI
  cat > "$D/i3.tsv" <<'KEYSI3'
## Apps
Super+Return | Open terminal
Super+D | Application launcher (rofi)
Super+E | File manager (Thunar)
Super+B | Web browser (Firefox)
Super+Alt+L | Lock the screen
## Windows
Super+Q | Close window
Super+F | Toggle fullscreen
Super+Arrow keys | Focus window
Super+Shift+Arrow keys | Move window
Super+Mouse drag | Move floating window
## Workspaces
Super+1 .. 4 | Go to workspace 1..4
Super+Shift+1 .. 4 | Move window to workspace 1..4
## System
Super+Shift+A | Re-sync accent color
Super+Slash | This shortcut list
Super+Shift+C | Reload i3 configuration
Super+Shift+R | Restart i3
Super+Shift+E | Exit i3
KEYSI3
  cat > "$D/xfce.tsv" <<'KEYSXFCE'
## XFCE defaults (change them in Settings > Keyboard > Application Shortcuts)
Alt+F1 | Application menu
Alt+F2 | Run a program
Alt+Tab | Switch windows
Ctrl+Alt+L | Lock the screen
Print | Screenshot
KEYSXFCE

  cat > "$INC/usr/local/bin/aksara-keys" <<'KEYS'
#!/usr/bin/env python3
# Aksara OS: shell guide first (fits small screens, scrolls) when the Niri shell runs;
# the viewer below stays for other sessions and when the shell is not running.
import os as _aks_os, subprocess as _aks_sp, sys as _aks_sys
if _aks_os.environ.get("NIRI_SOCKET"):
    try:
        if _aks_sp.run(["quickshell", "-c", "aksara", "ipc", "call", "shortcuts", "toggle"],
                       stdout=_aks_sp.DEVNULL, stderr=_aks_sp.DEVNULL, timeout=3).returncode == 0:
            _aks_sys.exit(0)
    except (OSError, _aks_sp.SubprocessError):
        pass
"""aksara-keys: instant keyboard shortcut viewer for Niri, i3 and XFCE (Super+Slash)."""
import argparse
import os
import shutil
import subprocess
import sys

DIR = os.environ.get("AKSARA_SHORTCUTS_DIR", "/usr/share/aksara/shortcuts")


def running(name):
    try:
        return subprocess.run(["pgrep", "-x", name], stdout=subprocess.DEVNULL).returncode == 0
    except OSError:
        return False


def detect():
    desk = (os.environ.get("XDG_CURRENT_DESKTOP") or "").lower()
    for name in ("niri", "i3", "xfce"):
        if name in desk:
            return name
    if running("niri"):
        return "niri"
    if running("i3"):
        return "i3"
    if running("xfce4-session"):
        return "xfce"
    return "niri"


def load(session):
    rows = []
    with open(os.path.join(DIR, session + ".tsv"), encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip():
                continue
            if line.startswith("## "):
                rows.append(("H", line[3:], ""))
            else:
                key, _, desc = line.partition(" | ")
                rows.append(("K", key.strip(), desc.strip()))
    return rows


def plain(rows):
    out = []
    for kind, a, b in rows:
        out.append("\u2500\u2500 %s \u2500\u2500" % a if kind == "H" else "%-28s %s" % (a, b))
    return out


def colored(rows):
    out = []
    for kind, a, b in rows:
        if kind == "H":
            out.append("\n\x1b[38;2;214;118;34m\u2500\u2500 %s \u2500\u2500\x1b[0m" % a)
        else:
            out.append("\x1b[38;2;214;190;80m%-28s\x1b[0m %s" % (a, b))
    return out


def gui(lines):
    text = "\n".join(lines) + "\n"
    wayland = bool(os.environ.get("WAYLAND_DISPLAY"))
    cmds = []
    if wayland:
        cmds += [["fuzzel", "--dmenu", "--prompt", "Shortcuts  ", "--width", "64", "--lines", "20"],
                 ["wofi", "--dmenu", "--prompt", "Shortcuts"]]
    cmds += [["rofi", "-dmenu", "-i", "-p", "Shortcuts"]]
    for cmd in cmds:
        if shutil.which(cmd[0]):
            subprocess.run(cmd, input=text, text=True, stdout=subprocess.DEVNULL, check=False)
            return True
    return False


def main():
    ap = argparse.ArgumentParser(prog="aksara-keys", description=__doc__)
    ap.add_argument("--session", choices=["niri", "i3", "xfce"], help="force a session (default: detect)")
    ap.add_argument("--tty", action="store_true", help="print to the terminal instead of a popup")
    a = ap.parse_args()
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    rows = load(a.session or detect())
    if a.tty:
        print("\n".join(colored(rows) if sys.stdout.isatty() else plain(rows)))
        return
    if not (os.environ.get("WAYLAND_DISPLAY") or os.environ.get("DISPLAY")):
        print("\n".join(colored(rows)))
        return
    if not gui(plain(rows)):
        subprocess.Popen(["aksara-terminal", "-e", "sh", "-c", "aksara-keys --tty | less -R"])


if __name__ == "__main__":
    main()
KEYS
}

# ======================================================================
# 11. SOUND EFFECTS (synthesized slendro metallophone, no samples)
# ======================================================================
mod_sound() {
  cat > "$TOOLS/make-gamelan-sounds.py" <<'GAMELAN'
#!/usr/bin/env python3
"""make-gamelan-sounds.py: synthesize soft slendro metallophone sounds (no samples, no licenses).
Usage: make-gamelan-sounds.py <outdir>   -> login.wav logout.wav notify.wav switch.wav"""
import math
import os
import struct
import sys
import wave

RATE = 44100
BASE = 293.66                              # D4
CENTS = [0, 240, 480, 720, 960]            # slendro, 5 tones per octave
PARTIALS = [(1.0, 1.00, 1.00), (2.756, 0.30, 0.55), (5.404, 0.16, 0.30), (8.933, 0.07, 0.18)]

SOUNDS = {
    "login":  ([(0.00, 1, 0, 1.2, 1.0), (0.30, 3, 0, 1.2, 1.0), (0.60, 5, 0, 1.3, 1.0), (0.95, 2, 1, 2.0, 0.9)], 2.95, 0.34),
    "logout": ([(0.00, 5, 0, 1.0, 1.0), (0.28, 3, 0, 1.0, 1.0), (0.56, 1, 0, 1.8, 1.0)], 2.36, 0.30),
    "notify": ([(0.00, 3, 1, 0.9, 1.0), (0.16, 5, 1, 1.2, 1.0)], 1.36, 0.30),
    "switch": ([(0.00, 2, 1, 0.28, 1.0)], 0.28, 0.20),
}


def render(notes, total, peak):
    n = int((total + 0.2) * RATE)
    buf = [0.0] * n
    for start, deg, octave, dur, gain in notes:
        f = BASE * 2 ** (CENTS[deg - 1] / 1200.0) * 2 ** octave
        i0 = int(start * RATE)
        count = min(int(dur * RATE), n - i0)
        for k in range(count):
            t = k / RATE
            env = min(1.0, t / 0.004) * min(1.0, (count - k) / (0.03 * RATE))
            s = 0.0
            for ratio, amp, dec in PARTIALS:
                tau = max(0.05, dur * 0.38 * dec)
                v = math.sin(2 * math.pi * f * ratio * t)
                if ratio == 1.0:
                    v += 0.5 * math.sin(2 * math.pi * (f + 1.1) * t)     # gentle "ombak" shimmer
                s += amp * math.exp(-t / tau) * v
            buf[i0 + k] += gain * env * s
    top = max(abs(x) for x in buf) or 1.0
    return [int(max(-1.0, min(1.0, x * peak / top)) * 32767) for x in buf]


def save(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", s) for s in samples))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, (notes, total, peak) in SOUNDS.items():
        save(os.path.join(out, name + ".wav"), render(notes, total, peak))
    print("sounds written to", out)


if __name__ == "__main__":
    main()
GAMELAN
  python3 "$TOOLS/make-gamelan-sounds.py" "$INC/usr/share/sounds/aksara"

  cat > "$INC/usr/local/bin/aksara-sound" <<'SOUND'
#!/bin/sh
# aksara-sound: soft gamelan-style interface sounds
# usage: aksara-sound <login|logout|notify|switch|test>
DIR="${AKSARA_SOUND_DIR:-/usr/share/sounds/aksara}"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/aksara"
[ -f "$CFG/no-sound" ] && exit 0
name="${1:-notify}"
if [ "$name" = test ]; then
  for n in login notify switch logout; do "$0" "$n"; sleep 3; done
  exit 0
fi
file="$DIR/$name.wav"
[ -f "$file" ] || { echo "aksara-sound: no such sound '$name'" >&2; exit 1; }

vol=70
[ -f "$CFG/sound-volume" ] && vol=$(cat "$CFG/sound-volume")
case "$vol" in ''|*[!0-9]*) vol=70 ;; esac
[ "$vol" -gt 100 ] && vol=100

if [ "$name" = switch ]; then
  stamp="${XDG_RUNTIME_DIR:-/tmp}/aksara-sound-switch"
  now=$(date +%s%N 2>/dev/null || echo 0)
  last=$(cat "$stamp" 2>/dev/null || echo 0)
  [ $((now - last)) -lt 250000000 ] && exit 0
  echo "$now" > "$stamp"
fi

play_once() {
  if command -v pw-play >/dev/null 2>&1; then
    pw-play --volume "$(awk "BEGIN { printf \"%.2f\", $vol / 100 }")" "$file"
  elif command -v paplay >/dev/null 2>&1; then
    paplay --volume "$((vol * 655))" "$file"
  elif command -v aplay >/dev/null 2>&1; then
    aplay -q "$file"
  else
    return 1
  fi
}

(
  tries=1
  [ "$name" = login ] && tries=8          # the audio server may still be starting
  i=0
  while [ "$i" -lt "$tries" ]; do
    play_once >/dev/null 2>&1 && exit 0
    i=$((i + 1))
    sleep 1
  done
) &
exit 0
SOUND

  cat > "$INC/usr/local/bin/aksara-sound-watch" <<'SWATCH'
#!/bin/sh
# Soft tick on workspace changes (Niri event stream or i3 subscription). Best effort.
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/aksara"
[ -f "$CFG/no-sound" ] && exit 0
if command -v niri >/dev/null 2>&1 && pgrep -x niri >/dev/null 2>&1; then
  niri msg event-stream 2>/dev/null | while read -r line; do
    case "$line" in
      *WorkspaceActivated*|*"orkspace activated"*|*"orkspace focused"*) aksara-sound switch ;;
    esac
  done
elif command -v i3-msg >/dev/null 2>&1 && pgrep -x i3 >/dev/null 2>&1; then
  i3-msg -t subscribe -m '["workspace"]' 2>/dev/null | while read -r line; do
    case "$line" in
      *'"change":"focus"'*) aksara-sound switch ;;
    esac
  done
fi
exit 0
SWATCH

  cat > "$INC/usr/local/bin/aksara-sound-notify" <<'SNOTIFY'
#!/bin/sh
# Wrapper for notification daemons that pass arguments to hook scripts (dunst)
exec aksara-sound notify
SNOTIFY

  cat > "$INC/etc/xdg/autostart/aksara-sound-login.desktop" <<'SLOGIN'
[Desktop Entry]
Type=Application
Name=Aksara Login Sound
Exec=aksara-sound login
OnlyShowIn=XFCE;
NoDisplay=true
SLOGIN
}

# ======================================================================
# 12. DESKTOP: Niri, Waybar, i3, notifications, wallpaper tool, aksara CLI
# ======================================================================
mod_desktop() {
  mkdir -p "$SK/niri" "$SK/waybar" "$SK/i3" "$SK/mako" "$SK/dunst"

  cat > "$SK/niri/config.kdl" <<'NIRICFG'
// Aksara OS: Niri starter (generated by setup-v06.sh)
input {
    keyboard {
        xkb {
            layout "us"
        }
    }
    touchpad {
        tap
        natural-scroll
    }
}

prefer-no-csd

hotkey-overlay {
    skip-at-startup
}

layout {
    gaps 12
    center-focused-column "never"
    default-column-width { proportion 0.5; }
    preset-column-widths {
        proportion 0.33333
        proportion 0.5
        proportion 0.66667
    }
}

// The installer floats instead of becoming a tiled column
window-rule {
    match app-id="calamares"
    open-floating true
}

spawn-at-startup "lxpolkit"
spawn-at-startup "aksara-audio-start"
spawn-at-startup "aksara-wallpaper" "restore"
spawn-at-startup "mako"
spawn-at-startup "waybar"
spawn-at-startup "nm-applet" "--indicator"
spawn-at-startup "aksara-sound" "login"
spawn-at-startup "aksara-sound-watch"
spawn-at-startup "aksara-live-installer"

binds {
    Mod+Return { spawn "aksara-terminal"; }
    Mod+T { spawn "aksara-terminal"; }
    Mod+D { spawn "aksara-launcher"; }
    Mod+E { spawn "thunar"; }
    Mod+B { spawn "firefox-esr"; }
    Mod+Alt+L { spawn "swaylock" "-f" "-c" "1a0f08"; }
    Mod+Shift+I { spawn "aksara-installer"; }
    Mod+Q { close-window; }

    Mod+Left  { focus-column-left; }
    Mod+Right { focus-column-right; }
    Mod+Shift+Left  { move-column-left; }
    Mod+Shift+Right { move-column-right; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+Shift+1 { move-column-to-workspace 1; }
    Mod+Shift+2 { move-column-to-workspace 2; }
    Mod+Shift+3 { move-column-to-workspace 3; }
    Mod+Shift+4 { move-column-to-workspace 4; }

    Mod+R { switch-preset-column-width; }
    Mod+F { maximize-column; }
    Mod+Shift+F { fullscreen-window; }
    Print { screenshot; }
    Mod+Shift+W { spawn "aksara-wallpaper" "random"; }
    Mod+Shift+A { spawn "aksara-accent" "sync"; }
    Mod+Slash { spawn "aksara-keys"; }

    XF86AudioRaiseVolume allow-when-locked=true { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%+"; }
    XF86AudioLowerVolume allow-when-locked=true { spawn "wpctl" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%-"; }
    XF86AudioMute allow-when-locked=true { spawn "wpctl" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"; }
    XF86MonBrightnessUp allow-when-locked=true { spawn "brightnessctl" "set" "+10%"; }
    XF86MonBrightnessDown allow-when-locked=true { spawn "brightnessctl" "set" "10%-"; }

    Mod+Shift+Slash { show-hotkey-overlay; }
    Mod+Shift+E { quit; }
}

// Theme first, accent last so the synced accent wins
include "aksara-theme.kdl"
include "aksara-accent.kdl"
NIRICFG

  cat > "$SK/waybar/config" <<'WAYBARCFG'
{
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
}
WAYBARCFG

  cat > "$SK/waybar/style.css" <<'WAYBARCSS'
/* aksara-bar: quiet, type-led top bar. One accent, a hairline, no icon row, no glow. */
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
#battery.warning { color: @bar_text; }
WAYBARCSS

  cat > "$SK/i3/config" <<'I3CFG'
# Aksara OS: i3 starter (generated by setup-v06.sh)
set $mod Mod4
font pango:JetBrains Mono 10
floating_modifier $mod

# accent color, kept in sync by aksara-accent (do not remove the markers)
# >>> aksara-accent
set $accent #b49c62
# <<< aksara-accent

bindsym $mod+Return exec aksara-terminal
bindsym $mod+d exec rofi -show drun
bindsym $mod+e exec thunar
bindsym $mod+b exec firefox-esr
bindsym $mod+q kill
bindsym $mod+f fullscreen toggle
bindsym $mod+slash exec aksara-keys
bindsym $mod+Shift+a exec aksara-accent sync
bindsym $mod+Mod1+l exec i3lock -c 1a0f08
bindsym $mod+Shift+r restart
bindsym $mod+Shift+c reload
bindsym $mod+Shift+e exec i3-nagbar -t warning -m 'Exit i3?' -B 'Yes, exit i3' 'i3-msg exit'

bindsym $mod+Left focus left
bindsym $mod+Right focus right
bindsym $mod+Up focus up
bindsym $mod+Down focus down
bindsym $mod+Shift+Left move left
bindsym $mod+Shift+Right move right

bindsym $mod+1 workspace 1
bindsym $mod+2 workspace 2
bindsym $mod+3 workspace 3
bindsym $mod+4 workspace 4
bindsym $mod+Shift+1 move container to workspace 1
bindsym $mod+Shift+2 move container to workspace 2
bindsym $mod+Shift+3 move container to workspace 3
bindsym $mod+Shift+4 move container to workspace 4

exec --no-startup-id aksara-audio-start
exec --no-startup-id dunst
exec --no-startup-id nm-applet
exec --no-startup-id sh -c 'feh --bg-fill "$(ls /usr/share/backgrounds/aksara/default.* | head -n 1)"'
exec --no-startup-id aksara-sound login
exec --no-startup-id aksara-sound-watch
exec --no-startup-id aksara-live-installer

client.focused          $accent #241d17 #17130f $accent $accent
client.unfocused        #6b5646 #241d17 #b49c62 #6b5646 #6b5646

bar {
    status_command i3status
    position top
    colors {
        background #17130f
        statusline #d8ccb4
        separator  #6b5646
        focused_workspace  $accent $accent #17130f
        active_workspace   #6b5646 #6b5646 #d8ccb4
        inactive_workspace #17130f #17130f #b49c62
        urgent_workspace   #b5533c #b5533c #17130f
    }
}
I3CFG

  cat > "$SK/mako/config" <<'MAKOCFG'
font=JetBrains Mono 11
background-color=#17130fee
text-color=#d8ccb4
border-color=#b49c62
border-size=2
border-radius=8
padding=12
margin=12
default-timeout=6000
on-notify=exec aksara-sound notify
MAKOCFG

  cat > "$SK/dunst/dunstrc" <<'DUNSTRC'
[global]
    font = JetBrains Mono 10
    frame_width = 2
    frame_color = "#b49c62"
    corner_radius = 8
    offset = 12x12

[urgency_low]
    background = "#17130f"
    foreground = "#d8ccb4"

[urgency_normal]
    background = "#17130f"
    foreground = "#d8ccb4"

[urgency_critical]
    background = "#17130f"
    foreground = "#b5533c"
    frame_color = "#b5533c"

[aksara-sound]
    summary = "*"
    script = /usr/local/bin/aksara-sound-notify
DUNSTRC

  cat > "$INC/usr/local/bin/aksara-wallpaper" <<'WALLPAPER'
#!/bin/sh
# aksara-wallpaper: wallpaper manager for Aksara OS (swaybg); keeps the accent color in sync
#   aksara-wallpaper [restore]   apply saved wallpaper, or the default
#   aksara-wallpaper set FILE    set and remember a wallpaper
#   aksara-wallpaper random      pick a random one from the system folder
#   aksara-wallpaper list        list available wallpapers
#   aksara-wallpaper reset       forget saved choice, use the default
DIR="${AKSARA_BG_DIR:-/usr/share/backgrounds/aksara}"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/aksara"
STATE="$CFG/wallpaper"

list() {
  find -L "$DIR" -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \) 2>/dev/null | sort
}

default_file() {
  for n in default.jpg default.jpeg default.png; do
    if [ -f "$DIR/$n" ]; then echo "$DIR/$n"; return; fi
  done
  list | head -n 1
}

sync_accent() {
  if [ "$(cat "$CFG/accent-mode" 2>/dev/null)" != manual ] && command -v aksara-accent >/dev/null 2>&1; then
    aksara-accent sync --quiet >/dev/null 2>&1 &
  fi
}

apply() {
  old=$(pgrep -x swaybg 2>/dev/null)
  if [ -n "$1" ] && [ -f "$1" ]; then
    setsid -f swaybg -i "$1" -m fill >/dev/null 2>&1
  else
    setsid -f swaybg -c '#17130f' >/dev/null 2>&1
  fi
  if [ -n "$old" ]; then
    sleep 0.5
    # shellcheck disable=SC2086
    kill $old 2>/dev/null
  fi
  sync_accent
}

remember() {
  mkdir -p "$CFG"
  printf '%s\n' "$1" > "$STATE"
}

case "${1:-restore}" in
  restore)
    f=""
    [ -f "$STATE" ] && f=$(cat "$STATE")
    [ -f "$f" ] || f=$(default_file)
    apply "$f"
    ;;
  set)
    [ -f "$2" ] || { echo "File not found: $2" >&2; exit 1; }
    f=$(readlink -f "$2")
    remember "$f"
    apply "$f"
    ;;
  random)
    f=$(list | shuf -n 1)
    [ -n "$f" ] || { echo "No wallpapers found in $DIR" >&2; exit 1; }
    remember "$f"
    apply "$f"
    ;;
  list)
    list
    ;;
  reset)
    rm -f "$STATE"
    apply "$(default_file)"
    ;;
  *)
    echo "Usage: aksara-wallpaper [restore|set FILE|random|list|reset]" >&2
    exit 2
    ;;
esac
WALLPAPER

  cat > "$INC/usr/local/bin/aksara" <<'AKSARACLI'
#!/bin/sh
# aksara: system utility for Aksara OS (POSIX sh)
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/aksara"

as_root() {
  if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

usage() {
  cat <<'USAGE'
Aksara OS utility

Usage: aksara <command> [options]

Commands:
  info                    Show system summary (fastfetch)
  update [--all]          Run apt update + upgrade (--all also updates Flatpak apps)
  install <name>...       Install from apt, or from Flathub when apt has no such package
  search <term>           Search apt and Flathub
  remove <name>...        Remove an apt package or a Flatpak app
  clean [--autoremove]    Clear the package cache (--autoremove also removes unused packages)
  theme <args>            Manage themes (aksara-theme)
  wallpaper <args>        Manage wallpapers (aksara-wallpaper)
  accent <args>           Sync window accent color with the wallpaper (aksara-accent)
  keys                    Show keyboard shortcuts (also Super+Slash)
  motd [on|off]           Show, enable or disable the terminal greeting
  sound [on|off|test|vol N]  Interface sounds
  pasaran [args]          Show the Javanese weton (aksara-pasaran)
  translit <text>         Latin to Javanese script (aksara-translit)
  version                 Show build information
  help                    Show this help
USAGE
}

cmd_info() {
  if command -v fastfetch >/dev/null 2>&1; then
    fastfetch "$@"
  else
    echo "fastfetch is not installed; basic info:"
    if [ -r /etc/os-release ]; then . /etc/os-release; fi
    echo "OS:     ${PRETTY_NAME:-unknown}"
    echo "Kernel: $(uname -sr)"
    echo "Arch:   $(uname -m)"
  fi
}

cmd_update() {
  all=0
  for a in "$@"; do
    case "$a" in
      --all) all=1 ;;
      *) echo "aksara update: unknown option '$a'" >&2; return 2 ;;
    esac
  done
  as_root apt update && as_root apt upgrade -y || return 1
  if [ "$all" -eq 1 ] && command -v flatpak >/dev/null 2>&1; then
    flatpak update -y
  fi
}

cmd_clean() {
  autorm=0
  for a in "$@"; do
    case "$a" in
      --autoremove) autorm=1 ;;
      *) echo "aksara clean: unknown option '$a'" >&2; return 2 ;;
    esac
  done
  as_root apt-get clean
  as_root apt-get autoclean
  if [ "$autorm" -eq 1 ]; then
    as_root apt-get autoremove --purge -y
    if command -v flatpak >/dev/null 2>&1; then as_root flatpak uninstall --system --unused -y; fi
  fi
  echo "Package cache cleaned."
}

cmd_search() {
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

cmd_motd() {
  case "${1:-show}" in
    on)   rm -f "$CFG/no-motd"; echo "MOTD enabled" ;;
    off)  mkdir -p "$CFG"; : > "$CFG/no-motd"; echo "MOTD disabled" ;;
    show) exec aksara-motd --force ;;
    *)    echo "Usage: aksara motd [on|off]" >&2; return 2 ;;
  esac
}

cmd_sound() {
  case "${1:-test}" in
    on)   rm -f "$CFG/no-sound"; echo "Sounds enabled" ;;
    off)  mkdir -p "$CFG"; : > "$CFG/no-sound"; echo "Sounds disabled" ;;
    test) exec aksara-sound test ;;
    vol)
      case "$2" in ''|*[!0-9]*) echo "Usage: aksara sound vol 0-100" >&2; return 2 ;; esac
      [ "$2" -le 100 ] || { echo "Usage: aksara sound vol 0-100" >&2; return 2; }
      mkdir -p "$CFG"; echo "$2" > "$CFG/sound-volume"; echo "Volume: $2" ;;
    *) echo "Usage: aksara sound [on|off|test|vol N]" >&2; return 2 ;;
  esac
}

cmd_version() {
  if [ -r /etc/aksara-build-id ]; then cat /etc/aksara-build-id; else echo "build id not found"; fi
}

case "${1:-help}" in
  info)       shift; cmd_info "$@" ;;
  update)     shift; cmd_update "$@" ;;
  clean)      shift; cmd_clean "$@" ;;
  install)    shift; cmd_install "$@" ;;
  search)     shift; cmd_search "$@" ;;
  remove)     shift; cmd_remove "$@" ;;
  theme)      shift; exec aksara-theme "$@" ;;
  wallpaper)  shift; exec aksara-wallpaper "$@" ;;
  accent)     shift; exec aksara-accent "$@" ;;
  keys)       shift; exec aksara-keys "$@" ;;
  motd)       shift; cmd_motd "$@" ;;
  sound)      shift; cmd_sound "$@" ;;
  pasaran)    shift; exec aksara-pasaran "$@" ;;
  translit)   shift; exec aksara-translit "$@" ;;
  version)    cmd_version ;;
  help|-h|--help) usage ;;
  *) echo "aksara: unknown command '$1'" >&2; usage >&2; exit 2 ;;
esac
AKSARACLI
}

# ======================================================================
# 13. GRUB THEME: floating rounded menu in the Kayon palette
#     (live ISO via a binary hook; installed system via Calamares + /etc/default/grub)
# ======================================================================
mod_grub() {
  local T="$INC/boot/grub/themes/aksara"
  mkdir -p "$T"
  cat > "$TOOLS/make-grub-theme.py" <<'GRUBGEN'
#!/usr/bin/env python3
"""make-grub-theme.py: build the Aksara OS GRUB theme (floating rounded menu, Kayon palette).
Usage: make-grub-theme.py <outdir> <title> <version> [kayon.png]"""
import math
import os
import struct
import sys
import zlib

BG_TOP, BG_BOT = (0x1A, 0x0F, 0x08), (0x24, 0x14, 0x0B)
GOLD, COPPER = (0xD6, 0xBE, 0x50), (0xD6, 0x76, 0x1E)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def png_write(path, w, h, rows, alpha=True):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)


def png_read(path):
    """Minimal PNG reader: 8-bit RGB/RGBA, non-interlaced. Returns (w, h, rows of RGBA bytearrays)."""
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, idat, hdr = 8, b"", None
    while pos < len(data):
        n = struct.unpack(">I", data[pos:pos + 4])[0]
        tag, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if tag == b"IHDR":
            hdr = struct.unpack(">IIBBBBB", body)
        elif tag == b"IDAT":
            idat += body
        elif tag == b"IEND":
            break
    w, h, depth, ctype, _, _, interlace = hdr
    if depth != 8 or interlace != 0 or ctype not in (2, 6):
        raise ValueError("need 8-bit RGB/RGBA, non-interlaced PNG")
    bpp = 4 if ctype == 6 else 3
    raw, stride, p, prev, rows = zlib.decompress(idat), w * bpp, 0, bytearray(w * bpp), []
    for _ in range(h):
        ft = raw[p]
        line = bytearray(raw[p + 1:p + 1 + stride])
        p += 1 + stride
        for i in range(stride):
            left = line[i - bpp] if i >= bpp else 0
            up = prev[i]
            ul = prev[i - bpp] if i >= bpp else 0
            if ft == 1:
                line[i] = (line[i] + left) & 255
            elif ft == 2:
                line[i] = (line[i] + up) & 255
            elif ft == 3:
                line[i] = (line[i] + ((left + up) >> 1)) & 255
            elif ft == 4:
                line[i] = (line[i] + paeth(left, up, ul)) & 255
        rows.append(line)
        prev = line
    if bpp == 3:
        rows = [bytearray(b for i in range(w) for b in (r[i * 3], r[i * 3 + 1], r[i * 3 + 2], 255)) for r in rows]
    return w, h, rows


def scale_to_height(w, h, rows, th):
    tw = max(1, round(w * th / h))
    acc = [[0.0] * (4 * tw) for _ in range(th)]
    cnt = [[0] * tw for _ in range(th)]
    for y in range(h):
        ty = min(th - 1, y * th // h)
        row, arow, crow = rows[y], acc[ty], cnt[ty]
        for x in range(w):
            tx = min(tw - 1, x * tw // w)
            i, j, a = x * 4, tx * 4, rows[y][x * 4 + 3]
            arow[j] += row[i] * a
            arow[j + 1] += row[i + 1] * a
            arow[j + 2] += row[i + 2] * a
            arow[j + 3] += a
            crow[tx] += 1
    out = []
    for ty in range(th):
        o = bytearray(tw * 4)
        for tx in range(tw):
            j, a = tx * 4, acc[ty][tx * 4 + 3]
            if a > 0:
                o[j], o[j + 1], o[j + 2] = int(acc[ty][j] / a), int(acc[ty][j + 1] / a), int(acc[ty][j + 2] / a)
                o[j + 3] = int(a / cnt[ty][tx])
        out.append(o)
    return tw, th, out


def mix(a, b, t):
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))


def background(path, logo):
    w, h = 1280, 720
    rows = []
    for y in range(h):
        base = mix(BG_TOP, BG_BOT, y / (h - 1))
        lat = mix(base, COPPER, 0.07)
        row = bytearray()
        bb, lb = bytes(round(v) for v in base), bytes(round(v) for v in lat)
        for x in range(w):
            row += lb if ((x + y) % 96 < 2 or (x - y) % 96 < 2) else bb
        rows.append(row)
    if logo:
        try:
            lw, lh, lrows = png_read(logo)
            tw, th, srows = scale_to_height(lw, lh, lrows, 130)
            x0, y0 = (w - tw) // 2, 72
            for y in range(th):
                for x in range(tw):
                    a = srows[y][x * 4 + 3] / 255.0
                    if a <= 0:
                        continue
                    p = (x0 + x) * 3
                    for k in range(3):
                        rows[y0 + y][p + k] = int(rows[y0 + y][p + k] * (1 - a) + srows[y][x * 4 + k] * a)
        except Exception as e:
            print("WARNING: logo not placed in GRUB background: %s" % e, file=sys.stderr)
    png_write(path, w, h, rows, alpha=False)


def side_bar(outdir, color=(0xA8, 0x74, 0x4A), w=3):
    """Selected item: a thin copper bar on the left; every other piece is transparent."""
    on = bytes(color) + b"\xff"
    off = b"\x00\x00\x00\x00"
    for name in ("nw", "n", "ne", "w", "c", "e", "sw", "s", "se"):
        px = on if name in ("nw", "w", "sw") else off
        png_write(os.path.join(outdir, "select_%s.png" % name), w, w, [px * w for _ in range(w)])


def pieces(prefix, outdir, R, fill, fill_a, border, border_a, bw, gradient=False):
    S = 3 * R
    canvas = []
    for y in range(S):
        row = []
        for x in range(S):
            px, py = x + 0.5, y + 0.5
            dx, dy = max(R - px, 0, px - 2 * R), max(R - py, 0, py - 2 * R)
            d = math.hypot(dx, dy) - R
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov <= 0:
                row.append((0, 0, 0, 0))
                continue
            wb = max(0.0, min(1.0, d + bw + 0.5)) if bw else 0.0
            f = fill
            if gradient:
                t = 0.0 if x < R else (1.0 if x >= 2 * R else (x - R) / float(R))
                f = mix(GOLD, COPPER, t)
            col = mix(f, border, wb)
            alpha = (fill_a * (1 - wb) + border_a * wb) * cov
            row.append((round(col[0]), round(col[1]), round(col[2]), round(alpha * 255)))
        canvas.append(row)
    names = [["nw", "n", "ne"], ["w", "c", "e"], ["sw", "s", "se"]]
    for j in range(3):
        for i in range(3):
            rows = []
            for y in range(R):
                r = bytearray()
                for x in range(R):
                    r += bytes(canvas[j * R + y][i * R + x])
                rows.append(r)
            png_write(os.path.join(outdir, "%s_%s.png" % (prefix, names[j][i])), R, R, rows)


THEME = """# Aksara OS GRUB theme: floating menu, Kayon palette
desktop-image: "background.png"
desktop-color: "#17130f"
title-text: ""
message-font: "@FONT16@"
message-color: "#d8ccb4"
message-bg-color: "#241d17"
terminal-font: "@FONT16@"

+ label {
    left = 0
    top = 28%
    width = 100%
    align = "center"
    text = "@TITLE@"
    font = "@FONT24@"
    color = "#b49c62"
}

+ label {
    left = 0
    top = 34%
    width = 100%
    align = "center"
    text = "@VERSION@"
    font = "@FONT16@"
    color = "#a8744a"
}

+ boot_menu {
    left = 50%-300
    top = 41%
    width = 600
    height = 34%
    item_font = "@FONT16@"
    item_color = "#7f6c52"
    selected_item_font = "@FONT16@"
    selected_item_color = "#d8ccb4"
    item_height = 44
    item_padding = 14
    item_spacing = 8
    icon_width = 0
    icon_height = 0
    item_icon_space = 0
    selected_item_pixmap_style = "select_*.png"
    scrollbar = false
}

+ progress_bar {
    id = "__timeout__"
    left = 50%-200
    top = 82%
    width = 400
    height = 6
    show_text = false
    bg_color = "#241d17"
    fg_color = "#b49c62"
    border_color = "#241d17"
    text_color = "#17130f"
}

+ label {
    id = "__timeout__"
    left = 0
    top = 86%
    width = 100%
    align = "center"
    text = "Booting in %d seconds"
    font = "@FONT16@"
    color = "#a8744a"
}

+ label {
    left = 0
    top = 93%
    width = 100%
    align = "center"
    text = "Arrow keys: select    Enter: boot    E: edit    C: command line"
    font = "@FONT16@"
    color = "#7f6c52"
}
"""


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    out, title, version = sys.argv[1], sys.argv[2], sys.argv[3]
    logo = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] and os.path.isfile(sys.argv[4]) else ""
    os.makedirs(out, exist_ok=True)
    background(os.path.join(out, "background.png"), logo)
    pieces("menu", out, 20, (0x20, 0x12, 0x0A), 0.93, COPPER, 0.85, 2)
    side_bar(out)
    text = THEME.replace("@TITLE@", title).replace("@VERSION@", version)
    with open(os.path.join(out, "theme.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    print("GRUB theme written to", out)


if __name__ == "__main__":
    main()
GRUBGEN
  python3 "$TOOLS/make-grub-theme.py" "$T" "Aksara OS" "$VERSION_LABEL" "$ASSET_KAYON"

  # chroot hook: GRUB fonts from the installed JetBrains Mono (fallback: Unifont), fill in theme font names
  cat > "$HK/0910-grub-theme.hook.chroot" <<'HOOK0910'
#!/bin/sh
T=/boot/grub/themes/aksara
[ -f "$T/theme.txt" ] || { echo "ERROR: $T/theme.txt missing" >&2; exit 0; }
N16="Unifont Regular 16"; N24="Unifont Regular 16"
F=$(find /usr/share/fonts -iname 'JetBrainsMono-Regular.ttf' 2>/dev/null | head -n 1)
[ -n "$F" ] || F=$(find /usr/share/fonts -iname 'DejaVuSansMono.ttf' 2>/dev/null | head -n 1)
if [ -n "$F" ] && command -v grub-mkfont >/dev/null 2>&1; then
  if grub-mkfont -n Aksara -s 16 -o "$T/aksara-16.pf2" "$F" && grub-mkfont -n Aksara -s 24 -o "$T/aksara-24.pf2" "$F"; then
    a=$(grep -a -o 'Aksara [A-Za-z ]* 16' "$T/aksara-16.pf2" | head -n 1)
    b=$(grep -a -o 'Aksara [A-Za-z ]* 24' "$T/aksara-24.pf2" | head -n 1)
    if [ -n "$a" ] && [ -n "$b" ]; then N16="$a"; N24="$b"; fi
  fi
fi
cp -f /usr/share/grub/unicode.pf2 "$T/unicode.pf2" 2>/dev/null || true
sed -i "s|@FONT16@|$N16|g; s|@FONT24@|$N24|g" "$T/theme.txt"
echo "GRUB theme fonts: $N16 / $N24"
exit 0
HOOK0910

  # binary hook: replace the stock live menu (BIOS and UEFI) with the themed one
  cat > "$HK/0100-aksara-grub.hook.binary" <<'HOOKBIN'
#!/bin/sh
# Binary hook: themed live GRUB menu (floating, Kayon palette). Keeps the stock menu as grub.cfg.stock.
[ -d binary ] || cd /work 2>/dev/null || exit 0
G=binary/boot/grub
T=chroot/boot/grub/themes/aksara
if [ ! -f "$G/grub.cfg" ]; then echo "aksara-grub: no $G/grub.cfg (syslinux-only build); skipped"; exit 0; fi
if [ ! -f "$T/theme.txt" ]; then echo "aksara-grub: theme missing in chroot; skipped" >&2; exit 0; fi
mkdir -p "$G/aksara-theme"
cp -a "$T/." "$G/aksara-theme/"
cp -f /usr/share/grub/unicode.pf2 "$G/unicode.pf2" 2>/dev/null || cp -f chroot/usr/share/grub/unicode.pf2 "$G/unicode.pf2" 2>/dev/null || true
LIN=$(grep -m1 -E '^[[:space:]]*linux[[:space:]]' "$G/grub.cfg" | sed 's/^[[:space:]]*//')
INI=$(grep -m1 -E '^[[:space:]]*initrd[[:space:]]' "$G/grub.cfg" | sed 's/^[[:space:]]*//')
if [ -z "$LIN" ] || [ -z "$INI" ]; then echo "aksara-grub: linux/initrd lines not found; stock menu kept" >&2; exit 0; fi
cp -f "$G/grub.cfg" "$G/grub.cfg.stock"
cat > "$G/grub.cfg" <<EOF
set default=0
set timeout=10
set timeout_style=menu

insmod part_gpt
insmod part_msdos
insmod iso9660
insmod all_video
insmod gfxterm
insmod gfxmenu
insmod png

set gfxmode=1280x720,1024x768,auto
set gfxpayload=keep
if [ -f /boot/grub/aksara-theme/aksara-16.pf2 ]; then loadfont /boot/grub/aksara-theme/aksara-16.pf2; fi
if [ -f /boot/grub/aksara-theme/aksara-24.pf2 ]; then loadfont /boot/grub/aksara-theme/aksara-24.pf2; fi
if [ -f /boot/grub/unicode.pf2 ]; then loadfont /boot/grub/unicode.pf2; fi
terminal_output gfxterm
set theme=/boot/grub/aksara-theme/theme.txt
export theme

menuentry "Aksara OS (Live)" --class aksara {
    $LIN
    $INI
}
menuentry "Aksara OS (Live, safe graphics)" --class aksara {
    $LIN nomodeset
    $INI
}
menuentry "Aksara OS (Live, load into RAM)" --class aksara {
    $LIN toram
    $INI
}
EOF
echo "aksara-grub: themed live menu written"
exit 0
HOOKBIN
}

# ======================================================================
# 14. PLYMOUTH: Kayon logo, soft pulse, gold-to-orange progress bar
# ======================================================================
mod_plymouth() {
  local PLY="$INC/usr/share/plymouth/themes/aksara-kayon" LOGO_SRC="$INC/usr/share/aksara/themes/batik-malam/fastfetch/logo-tall.txt"
  mkdir -p "$PLY"

  cat > "$TOOLS/make-kayon-png.py" <<'KAYONGEN'
#!/usr/bin/env python3
"""make-kayon-png.py: Plymouth assets for the Aksara OS boot splash.
Usage:  make-kayon-png.py <braille-art.txt> <outdir>   (placeholder Kayon rendered from braille art)
        make-kayon-png.py --bars-only <outdir>         (progress bar images only)
Writes kayon.png (placeholder only), bar-gradient.png (gold -> orange) and bar-bg.png."""
import math
import os
import struct
import sys
import zlib

DOT = {0: (0, 0), 1: (0, 1), 2: (0, 2), 3: (1, 0), 4: (1, 1), 5: (1, 2), 6: (0, 3), 7: (1, 3)}
STOPS = [(0.0, (214, 190, 80)), (0.55, (214, 118, 34)), (1.0, (130, 58, 18))]
GOLD, COPPER = (0xD6, 0xBE, 0x50), (0xD6, 0x76, 0x1E)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


def solid(path, rgb, w=8, h=8):
    write_png(path, w, h, [bytes(rgb + (255,)) * w for _ in range(h)])


def gradient_bar(path, w=1024, h=6):
    row = bytearray()
    for x in range(w):
        t = x / float(w - 1)
        row += bytes(tuple(round(GOLD[i] * (1 - t) + COPPER[i] * t) for i in range(3)) + (255,))
    write_png(path, w, h, [row] * h)


def color(p):
    for (p0, c0), (p1, c1) in zip(STOPS, STOPS[1:]):
        if p <= p1:
            t = (p - p0) / (p1 - p0)
            return tuple(round(a + (b - a) * t) for a, b in zip(c0, c1))
    return STOPS[-1][1]


def render_kayon(src, out):
    dots = []
    with open(src, encoding="utf-8") as f:
        for cy, line in enumerate(f.read().split("\n")):
            for cx, ch in enumerate(line):
                o = ord(ch) - 0x2800
                if 0 < o <= 0xFF:
                    for bit, (dx, dy) in DOT.items():
                        if o & (1 << bit):
                            dots.append((cx * 2 + dx, cy * 4 + dy))
    if not dots:
        sys.exit("no braille dots found in " + src)
    minx, maxx = min(d[0] for d in dots), max(d[0] for d in dots)
    miny, maxy = min(d[1] for d in dots), max(d[1] for d in dots)
    S, R, M = 6, 2.4, 8
    W, H = (maxx - minx + 1) * S + 2 * M, (maxy - miny + 1) * S + 2 * M
    rows = [bytearray(W * 4) for _ in range(H)]
    for gx, gy in dots:
        cx, cy = M + (gx - minx + 0.5) * S, M + (gy - miny + 0.5) * S
        r, g, b = color((gy - miny) / max(maxy - miny, 1))
        for y in range(int(cy - R - 1), int(cy + R + 2)):
            row = rows[y]
            for x in range(int(cx - R - 1), int(cx + R + 2)):
                A = int(max(0.0, min(1.0, R + 0.5 - math.hypot(x + 0.5 - cx, y + 0.5 - cy))) * 255)
                if A > row[x * 4 + 3]:
                    row[x * 4:x * 4 + 4] = bytes((r, g, b, A))
    write_png(os.path.join(out, "kayon.png"), W, H, rows)


def main():
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--bars-only":
        out = args[1]
        os.makedirs(out, exist_ok=True)
    elif len(args) == 2:
        out = args[1]
        os.makedirs(out, exist_ok=True)
        render_kayon(args[0], out)
    else:
        sys.exit(__doc__)
    gradient_bar(os.path.join(out, "bar-gradient.png"))
    solid(os.path.join(out, "bar-bg.png"), (0x2B, 0x1A, 0x0E))
    print("Plymouth assets written to", out)


if __name__ == "__main__":
    main()
KAYONGEN

  cat > "$TOOLS/prepare-kayon.sh" <<'PREPKAYON'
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
PREPKAYON
  mkx "$TOOLS/prepare-kayon.sh"

  rm -f "$PLY/bar-fg.png"
  if [ -f "$ASSET_KAYON" ]; then
    cp -f "$ASSET_KAYON" "$PLY/kayon.png"
    python3 "$TOOLS/make-kayon-png.py" --bars-only "$PLY"
    python3 - "$PLY/kayon.png" <<'PNGINFO'
import struct, sys
d = open(sys.argv[1], "rb").read(33)
if d[:8] != b"\x89PNG\r\n\x1a\n":
    print("WARNING: kayon.png is not a valid PNG")
else:
    w, h, depth, ctype = struct.unpack(">IIBB", d[16:26])
    print("Plymouth: official logo %dx%d px (%s)" % (w, h, "with transparency" if ctype in (4, 6) else "NO transparency"))
    if ctype not in (4, 6):
        print("WARNING: a logo without transparency is drawn as a box. Run tools/prepare-kayon.sh.")
    if w > h * 1.6:
        print("WARNING: the logo is very wide; use only the leaf emblem (no lettering).")
PNGINFO
  elif [ -f "$LOGO_SRC" ]; then
    python3 "$TOOLS/make-kayon-png.py" "$LOGO_SRC" "$PLY"
    say "Plymouth: placeholder logo from the batik-malam braille art"
  else
    die "no Kayon logo found. Put the official PNG at assets/plymouth/kayon.png and run again."
  fi

  cat > "$PLY/aksara-kayon.plymouth" <<'PLYCONF'
[Plymouth Theme]
Name=Aksara Kayon
Description=Aksara OS boot splash with the Kayon (gunungan) logo
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/aksara-kayon
ScriptFile=/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script
PLYCONF

  cat > "$PLY/aksara-kayon.script" <<'PLYSCRIPT'
# aksara-kayon.script: Aksara OS boot splash (Kayon / gunungan)

# Background #17130f
Window.SetBackgroundTopColor(0.102, 0.059, 0.031);
Window.SetBackgroundBottomColor(0.102, 0.059, 0.031);

screen_w = Window.GetWidth();
screen_h = Window.GetHeight();

# Official Kayon emblem, centered
logo_src = Image("kayon.png");
logo_h = Math.Int(screen_h * 0.42);
logo_w = Math.Int(logo_src.GetWidth() * logo_h / logo_src.GetHeight());
max_w = Math.Int(screen_w * 0.5);
if (logo_w > max_w) {
  logo_h = Math.Int(logo_h * max_w / logo_w);
  logo_w = max_w;
}
logo_img = logo_src.Scale(logo_w, logo_h);
logo = Sprite(logo_img);
logo_x = Math.Int(screen_w / 2 - logo_w / 2);
logo_y = Math.Int(screen_h * 0.44 - logo_h / 2);
logo.SetPosition(logo_x, logo_y, 10);

# Progress bar: the gold-to-orange gradient is revealed by a cover that shrinks to the right
bar_w = Math.Int(screen_w * 0.20);
if (bar_w < 200) bar_w = 200;
bar_h = 5;
bar_x = Math.Int(screen_w / 2 - bar_w / 2);
bar_y = logo_y + logo_h + Math.Int(screen_h * 0.06);

grad_src = Image("bar-gradient.png");
grad_img = grad_src.Scale(bar_w, bar_h);
grad = Sprite(grad_img);
grad.SetPosition(bar_x, bar_y, 6);

cover_src = Image("bar-bg.png");
cover_img = cover_src.Scale(bar_w, bar_h);
cover = Sprite(cover_img);
cover.SetPosition(bar_x, bar_y, 7);

fun progress_cb(duration, progress) {
  filled = Math.Int(bar_w * progress);
  cover_w = bar_w - filled;
  if (cover_w < 1) {
    cover.SetOpacity(0);
  } else {
    cover_new = cover_src.Scale(cover_w, bar_h);
    cover.SetImage(cover_new);
    cover.SetPosition(bar_x + filled, bar_y, 7);
    cover.SetOpacity(1);
  }
}
Plymouth.SetBootProgressFunction(progress_cb);

# Soft pulse on the emblem
pulse = 0;
fun refresh_cb() {
  pulse += 0.04;
  logo.SetOpacity(0.80 + 0.20 * ((Math.Sin(pulse) + 1) / 2));
}
Plymouth.SetRefreshFunction(refresh_cb);

# Status messages
msg_sprite = Sprite();
fun message_cb(text) {
  img = Image.Text(text, 0.84, 0.75, 0.31);
  msg_sprite.SetImage(img);
  msg_sprite.SetPosition(Math.Int(screen_w / 2 - img.GetWidth() / 2), bar_y + 40, 10);
}
Plymouth.SetMessageFunction(message_cb);

# Disk passphrase prompt (encrypted installs)
pw_sprite = Sprite();
fun password_cb(prompt, bullets) {
  stars = "";
  for (i = 0; i < bullets; i += 1) stars += "*";
  img = Image.Text(prompt + "  " + stars, 0.84, 0.75, 0.31);
  pw_sprite.SetImage(img);
  pw_sprite.SetPosition(Math.Int(screen_w / 2 - img.GetWidth() / 2), bar_y + 70, 20);
  pw_sprite.SetOpacity(1);
}
Plymouth.SetDisplayPasswordFunction(password_cb);

fun normal_cb() {
  pw_sprite.SetOpacity(0);
}
Plymouth.SetDisplayNormalFunction(normal_cb);
PLYSCRIPT

  # OpenRC-safe: close the splash right before the login screen
  cat > "$INC/usr/local/sbin/aksara-plymouth-quit" <<'PLYQUIT'
#!/bin/sh
# Close the boot splash before the login screen appears (OpenRC-safe)
command -v plymouth >/dev/null 2>&1 || exit 0
plymouth --ping >/dev/null 2>&1 || exit 0
# let the progress bar run to 100%, then hand the screen to the login screen
plymouth update --status=complete >/dev/null 2>&1
sleep 0.3
plymouth quit --retain-splash >/dev/null 2>&1 || plymouth quit >/dev/null 2>&1
exit 0
PLYQUIT
  cat > "$INC/etc/lightdm/lightdm.conf.d/60-aksara-plymouth.conf" <<'LDMPLY'
[Seat:*]
display-setup-script=/usr/local/sbin/aksara-plymouth-quit
LDMPLY

  cat > "$HK/0900-plymouth.hook.chroot" <<'HOOK0900'
#!/bin/sh
if ! command -v plymouth-set-default-theme >/dev/null 2>&1; then
  echo "ERROR: plymouth is not installed" >&2
  exit 0
fi
plymouth-set-default-theme aksara-kayon || echo "WARNING: could not set the Plymouth theme" >&2
mkdir -p /etc/plymouth
grep -q '^Theme=aksara-kayon' /etc/plymouth/plymouthd.conf 2>/dev/null || cat > /etc/plymouth/plymouthd.conf <<'PCONF'
[Daemon]
Theme=aksara-kayon
ShowDelay=0
PCONF
update-initramfs -u -k all || echo "WARNING: initramfs update failed" >&2
exit 0
HOOK0900
}

# ======================================================================
# 15. CALAMARES: installed-system GRUB (theme, splash)
# ======================================================================
mod_calamares() {
  mkdir -p "$CAL/modules"
  cat > "$CAL/modules/grubcfg.conf" <<'GRUBCFG'
---
overwrite: false
kernel_params: [ "quiet", "splash" ]
defaults:
    GRUB_TIMEOUT: 5
    GRUB_TIMEOUT_STYLE: "menu"
    GRUB_DEFAULT: "saved"
    GRUB_SAVEDEFAULT: true
    GRUB_DISABLE_SUBMENU: true
    GRUB_DISABLE_RECOVERY: true
    GRUB_GFXMODE: "auto"
    GRUB_GFXPAYLOAD_LINUX: "keep"
    GRUB_THEME: "/boot/grub/themes/aksara/theme.txt"
GRUBCFG

  # fstab job: without this file the install stops with "No mountOptions configuration is given for fstab"
  cat > "$CAL/modules/fstab.conf" <<'FSTABCFG'
---
mountOptions:
    default: defaults,noatime
    btrfs: defaults,noatime,space_cache,autodefrag,compress=zstd
ssdExtraMountOptions:
    ext4: discard
    jfs: discard
    xfs: discard
    swap: discard
    btrfs: discard,compress=zstd
efiMountOptions: umask=0077
crypttabOptions: luks
FSTABCFG

  # mount: Calamares 3.3 mounts nothing extra into the target without this file, so
  # grub-install could not see /dev and failed (3.2 had these mounts built in)
  cat > "$CAL/modules/mount.conf" <<'MOUNTCFG'
---
extraMounts:
    - device: proc
      fs: proc
      mountPoint: /proc
    - device: sys
      fs: sysfs
      mountPoint: /sys
    - device: /dev
      mountPoint: /dev
      options: [ bind ]
    - device: tmpfs
      fs: tmpfs
      mountPoint: /run
    - device: /run/udev
      mountPoint: /run/udev
      options: [ bind ]
    - device: efivarfs
      fs: efivarfs
      mountPoint: /sys/firmware/efi/efivars
      efi: true
mountOptions:
    - filesystem: default
      options: [ defaults, noatime ]
    - filesystem: efi
      options: [ defaults, umask=0077 ]
MOUNTCFG

  # machineid: Calamares' dbus-uuidgen step fails in the installed target (/var/lib/dbus missing there).
  # A late chroot hook turns that step off and makes aksara-post-install (runs inside the target) create the ids.
  HKD="$(dirname "$INC")/hooks/live"
  mkdir -p "$HKD"
  cat > "$HKD/5110-aksara-machineid.hook.chroot" <<'MIDHOOK'
#!/bin/sh
set -e
cat > /etc/calamares/modules/machineid.conf <<'MIDCONF'
---
systemd: false
dbus: false
symlink: false
MIDCONF
F=/usr/local/sbin/aksara-post-install
if [ -f "$F" ] && ! grep -q 'aksara-machine-id' "$F"; then
  cat > /tmp/aksara-mid.snippet <<'MIDSNIP'
# aksara-machine-id: create the machine id (the Calamares machineid step is turned off)
mkdir -p /var/lib/dbus
[ -s /etc/machine-id ] || dbus-uuidgen --ensure=/etc/machine-id
ln -sf /etc/machine-id /var/lib/dbus/machine-id
MIDSNIP
  sed -i '1r /tmp/aksara-mid.snippet' "$F"
  rm -f /tmp/aksara-mid.snippet
fi
MIDHOOK
  chmod +x "$HKD/5110-aksara-machineid.hook.chroot"
}

# ======================================================================
# 16. HOOKS: Niri validation, installer entry, permissions, obsolete cleanup
# ======================================================================
mod_hooks() {
  rm_old "$HK/0830-${OLD}-perms.hook.chroot"                              # replaced by 0830-tools-perms

  cat > "$HK/0550-niri-validate.hook.chroot" <<'HOOK0550'
#!/bin/sh
# Validate the Niri skeleton config; if 'include' is unsupported, inline the included files.
D=/etc/skel/.config/niri
NIRI="$(command -v niri || true)"
[ -n "$NIRI" ] || NIRI=/usr/local/bin/niri
[ -x "$NIRI" ] || { echo "info: niri not installed, validation skipped"; exit 0; }
if ! "$NIRI" validate -c "$D/config.kdl" >/dev/null 2>&1; then
  echo "WARNING: niri rejected the config; inlining includes"
  for inc in aksara-theme aksara-accent; do
    if [ -f "$D/$inc.kdl" ]; then
      sed -i -e "/^include \"$inc.kdl\"/{r $D/$inc.kdl" -e "d}" "$D/config.kdl"
    fi
  done
  "$NIRI" validate -c "$D/config.kdl" 2>&1 || echo "WARNING: niri config still invalid, check manually"
fi
exit 0
HOOK0550

  cat > "$HK/0830-tools-perms.hook.chroot" <<'HOOK0830'
#!/bin/sh
cd /usr/local/bin || exit 0
chmod 0755 aksara aksara-terminal aksara-launcher aksara-audio-start aksara-wallpaper \
           aksara-translit aksara-pasaran aksara-motd aksara-accent aksara-keys \
           aksara-sound aksara-sound-watch aksara-sound-notify 2>/dev/null
chmod 0755 /usr/local/sbin/aksara-apply-desktop /usr/local/sbin/aksara-plymouth-quit 2>/dev/null
find /usr/share/sounds/aksara /usr/share/aksara -type f -exec chmod 644 {} + 2>/dev/null
exit 0
HOOK0830

  cat > "$HK/0840-installer-entry.hook.chroot" <<'HOOK0840'
#!/bin/sh
cat > /usr/share/applications/aksara-installer.desktop <<'D'
[Desktop Entry]
Type=Application
Name=Install Aksara OS
GenericName=@GENERIC@
Comment=Install Aksara OS @VERSION_LABEL@@TAIL@
Exec=aksara-installer
Icon=aksara-installer
Terminal=false
Categories=System;
D
exit 0
HOOK0840
  subst "$HK/0840-installer-entry.hook.chroot" GENERIC "$GENERIC"
  subst "$HK/0840-installer-entry.hook.chroot" VERSION_LABEL "$VERSION_LABEL"
  subst "$HK/0840-installer-entry.hook.chroot" TAIL "$TAIL"

  # real files only: live-build leaves symlinks here that are dangling on the host, and chmod on them aborts the run
  find "$HK" -maxdepth 1 -type f \( -name '*.hook.chroot' -o -name '*.hook.binary' \) -exec chmod +x {} +
  mkx "$INC"/usr/local/bin/aksara-{motd,accent,keys,sound,sound-watch,sound-notify,wallpaper,terminal,launcher,audio-start} \
      "$INC/usr/local/bin/aksara" "$INC/usr/local/sbin/aksara-plymouth-quit"
}

# ======================================================================
# 17. BUILD SCRIPTS: build.sh + container-build.sh (single source of checks), helpers
# ======================================================================
mod_buildscripts() {
  # helper scripts from earlier stages: absolute, sudo-safe workspace path and chown target
  local f
  for f in build-niri.sh import-wallpapers.sh; do
    if [ -f "$f" ]; then
      sed -i 's|^WS=.*|WS="$(cd "$(dirname "${BASH_SOURCE[0]}")" \&\& pwd -P)"|' "$f"
      sed -i 's|"\$USER:\$USER"|"${SUDO_USER:-$USER}:${SUDO_USER:-$USER}"|g' "$f"
    fi
  done

  cat > build.sh <<'BUILDSH'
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
echo "aksara-os v@VERSION_SHORT@ | build $(date '+%F %T %z') | mode=$MODE | niri=$NIRIV | bootloaders=$BL" > "$INC/etc/aksara-build-id"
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
BUILDSH
  sed -i "s|@VERSION_SHORT@|$VERSION_SHORT|" build.sh

  cat > container-build.sh <<'CONTAINERSH'
#!/bin/bash
# container-build.sh: ISO build + verification (runs inside the Debian 12 container)
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive
cd /work
mkdir -p logs
LOG="logs/build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

die() {
  echo; echo "##### BUILD FAILED: $* #####"
  echo "Last completed stage:"; ls -1tr .build 2>/dev/null | tail -5
  rm -f /work/*.iso /work/*.iso.sha256
  sleep 1; exit 1
}

echo "== Aksara OS build start: $(date) =="
rm -f /work/*.iso /work/*.iso.sha256            # never leave a stale ISO behind

apt-get update || die "apt update"
apt-get install -y live-build debootstrap curl ca-certificates xorriso squashfs-tools \
  syslinux syslinux-common isolinux grub-pc-bin grub-efi-amd64-bin grub-common mtools dosfstools \
  || die "build tools"

# debootstrap (Debian) has no 'excalibur' script yet
ln -sf /usr/share/debootstrap/scripts/trixie /usr/share/debootstrap/scripts/excalibur

KURL="http://pkgmaster.devuan.org/devuan/pool/main/d/devuan-keyring/"
KDEB="$(curl -fsSL "$KURL" | grep -o 'devuan-keyring_[^"<>]*_all\.deb' | sort -uV | tail -1)"
[ -n "$KDEB" ] || die "Devuan keyring not found"
curl -fsSL -o /tmp/devuan-keyring.deb "${KURL}${KDEB}" || die "keyring download"
dpkg -i /tmp/devuan-keyring.deb || die "keyring install"

lb clean --purge || true
rm -rf /work/.build /work/chroot /work/binary         # no stale stages
lb config --debootstrap-options "--variant=minbase" || die "lb config"
lb build  || die "lb build (look for 'E:' or 'Unable to locate package' in the log)"

# ---------------------------------------------------------------- verification
echo; echo "== VERIFICATION =="
R=/work/chroot
MODE=$(cat /work/.build-mode 2>/dev/null || echo xfce)
BL=$(sed -n 's/.*--bootloaders "\([^"]*\)".*/\1/p' /work/auto/config | head -n 1)
MISS=0
chk()  { if [ -e "$R/$1" ]; then echo "  OK     $1"; else echo "  MISSING $1"; MISS=$((MISS+1)); fi; }
need() { if eval "$2"; then echo "  OK     $1"; else echo "  FAILED $1"; MISS=$((MISS+1)); fi; }

echo "-- system files --"
chk etc/aksara-build-id
chk etc/calamares/branding/aksara/branding.desc
chk etc/lightdm/lightdm.conf.d/50-aksara-default-session.conf
chk etc/skel/.config/niri/config.kdl
chk etc/skel/.config/niri/aksara-theme.kdl
chk etc/skel/.config/niri/aksara-accent.kdl
chk etc/skel/.config/waybar/aksara-theme.css
chk etc/skel/.config/waybar/aksara-accent.css
chk usr/bin/flatpak
chk usr/bin/waybar
need "build hooks ran (VERSION_ID in os-release)" "grep -q '^VERSION_ID=\"@VERSION_ID@\"' $R/etc/os-release"
need "os-release parses cleanly" "[ -z \"\$(chroot $R sh -c '. /etc/os-release' 2>&1)\" ]"
need "os-release ID=aksara" "chroot $R sh -c '. /etc/os-release; test \"\$ID\" = aksara'"
need "branding: Aksara OS @VERSION_ID@" "grep -q 'Aksara OS @VERSION_ID@' $R/etc/calamares/branding/aksara/branding.desc"
need "branding: welcomeStyleCalamares=@WSC@" "grep -q 'welcomeStyleCalamares: @WSC@' $R/etc/calamares/branding/aksara/branding.desc"
need "session LightDM = $MODE" "grep -q '^user-session=$MODE' $R/etc/lightdm/lightdm.conf.d/50-aksara-default-session.conf"
need "LightDM does not restrict sessions" "! grep -rEqs '^(allowed|hidden)-sessions' $R/etc/lightdm"
need "locale default en_US.UTF-8" "grep -q '^LANG=en_US.UTF-8' $R/etc/default/locale"
need "Flathub registered system-wide" "grep -rqs flathub $R/var/lib/flatpak/repo/config"
need "systemd-sysv NOT installed" "! chroot $R dpkg-query -W -f='\${Status}' systemd-sysv 2>/dev/null | grep -q 'install ok installed'"
if [ "$MODE" = niri ]; then
  chk usr/local/bin/niri
  chk usr/share/wayland-sessions/niri.desktop
  need "niri: all libraries present" "! chroot $R ldd /usr/local/bin/niri 2>&1 | grep -q 'not found'"
fi

echo "-- packages --"
for p in swaylock swaybg foot waybar thunar firefox-esr btop pavucontrol pipewire wireplumber \
         plymouth xfce4 i3 cinnamon lightdm calamares python3-pil; do
  need "package $p" "chroot $R dpkg-query -W -f='\${Status}' $p 2>/dev/null | grep -q 'install ok installed'"
done
need "fastfetch installed" "[ -x $R/usr/bin/fastfetch ] || [ -x $R/usr/local/bin/fastfetch ]"

echo "-- Aksara tools --"
for t in aksara aksara-live-installer aksara-terminal aksara-launcher aksara-audio-start aksara-wallpaper \
         aksara-translit aksara-pasaran aksara-motd aksara-accent aksara-keys aksara-sound \
         aksara-sound-watch aksara-sound-notify; do chk usr/local/bin/$t; done
chk usr/bin/aksara-theme
for s in login logout notify switch; do chk usr/share/sounds/aksara/$s.wav; done
for s in niri i3 xfce cinnamon; do chk usr/share/aksara/shortcuts/$s.tsv; done
need "terminal stays clean: no fastfetch autorun" "! grep -q fastfetch $R/etc/skel/.bashrc"
need "Nusantara MOTD hooked into .bashrc" "grep -q aksara-motd $R/etc/skel/.bashrc"
need "aksara-motd runs" "AKSARA_BIN_DIR=/usr/local/bin chroot $R python3 /usr/local/bin/aksara-motd --plain --force >/dev/null"

echo "-- Plymouth --"
chk usr/share/plymouth/themes/aksara-kayon/kayon.png
chk usr/share/plymouth/themes/aksara-kayon/bar-gradient.png
chk usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script
chk usr/share/plymouth/themes/aksara-kayon/aksara-kayon.plymouth
need "plymouth theme = aksara-kayon" "grep -q 'aksara-kayon' $R/etc/plymouth/plymouthd.conf"

echo "-- GRUB theme --"
chk boot/grub/themes/aksara/theme.txt
chk boot/grub/themes/aksara/background.png
chk boot/grub/themes/aksara/menu_c.png
chk boot/grub/themes/aksara/select_c.png
need "theme font names filled in" "! grep -q '@FONT' $R/boot/grub/themes/aksara/theme.txt"
case "$BL" in
  *grub*)
    need "live GRUB menu themed" "grep -q aksara-theme /work/binary/boot/grub/grub.cfg"
    need "live GRUB theme files" "[ -f /work/binary/boot/grub/aksara-theme/theme.txt ]"
    ;;
  *) echo "  (bootloaders=$BL: live GRUB theme checks skipped)" ;;
esac

echo "-- Calamares --"
chk etc/calamares/modules/packagechooser_desktop.conf
chk usr/local/lib/calamares/modules/aksaradesktop/main.py
chk usr/local/lib/calamares/modules/aksaradesktop/module.desc
need "settings.conf: packagechooser@desktop" "grep -q 'packagechooser@desktop' $R/etc/calamares/settings.conf"
need "settings.conf: aksaradesktop" "grep -q '^      - aksaradesktop' $R/etc/calamares/settings.conf"
need "Calamares packagechooser module" "find $R/usr/lib -path '*calamares/modules/packagechooser*' | grep -q ."
need "Calamares python modules (bootloader)" "find $R/usr/lib -path '*calamares/modules/bootloader/main.py' | grep -q ."
need "installed GRUB uses the Aksara theme" "grep -q 'GRUB_THEME' $R/etc/calamares/modules/grubcfg.conf"
need "Calamares fstab.conf has mountOptions" "grep -q '^mountOptions:' $R/etc/calamares/modules/fstab.conf"
need "Calamares mount.conf binds /dev into the target" "grep -q 'mountPoint: /dev' $R/etc/calamares/modules/mount.conf"
need "Calamares machineid step is turned off (no dbus-uuidgen)" "grep -q '^dbus: false' $R/etc/calamares/modules/machineid.conf"
need "post-install creates the machine id" "grep -q 'aksara-machine-id' $R/usr/local/sbin/aksara-post-install"

echo "-- fonts --"
need "font JetBrains Mono" "find $R/usr/share/fonts -iname 'JetBrainsMono*' | grep -q ."
need "font Noto Sans Javanese" "find $R/usr/share/fonts -iname 'NotoSansJavanese*' | grep -q ."
need "font Font Awesome" "find $R/usr/share/fonts -iname 'fontawesome*' | grep -q ."

echo "-- other LightDM session definitions (informational) --"
grep -rEn '^(user-session|autologin-session)' $R/etc/lightdm $R/usr/share/lightdm 2>/dev/null || true
echo "-- size (informational; target ~2.5 GB) --"
du -sh $R 2>/dev/null | sed 's/^/  rootfs:   /'
du -h /work/binary/live/filesystem.squashfs 2>/dev/null | sed 's/^/  squashfs: /' || true

if [ "$MISS" -gt 0 ]; then
  echo "If 'build hooks ran' FAILED, hooks were not executed: mv config/hooks/normal/*.hook.chroot config/hooks/live/"
  die "rootfs verification: $MISS item(s) failed"
fi

# ---------------------------------------------------------------- naming
for f in /work/*.hybrid.iso; do
  [ -e "$f" ] && mv -f "$f" "${f%.hybrid.iso}.iso"
done
ISO=$(ls /work/*.iso 2>/dev/null | head -n 1)
[ -n "$ISO" ] || die "no ISO found after the build"
( cd /work && sha256sum "$(basename "$ISO")" > "$(basename "$ISO").sha256" )

echo; echo "== BUILD OK: $ISO ($(du -h "$ISO" | cut -f1)) =="
cat /work/chroot/etc/aksara-build-id
sleep 1
CONTAINERSH
  subst container-build.sh VERSION_ID "$AKSARA_VERSION"
  subst container-build.sh WSC "$WSC"
  mkx build.sh container-build.sh
}

# ======================================================================
# 18. MANIFEST: nothing from earlier stages may be missing
# ======================================================================
mod_manifest() {
  local missing=0 f g
  local -a req=(
    auto/config build.sh container-build.sh build-niri.sh import-wallpapers.sh
    "$INC/usr/bin/aksara-theme"
    "$INC/usr/share/aksara/themes/batik-malam/theme.toml"
    "$INC/usr/share/aksara/themes/batik-malam/fastfetch/logo.txt"
    "$INC/usr/share/aksara/themes/batik-malam/fastfetch/config.jsonc.tmpl"
    "$INC/usr/share/aksara/themes/batik-malam/cava/config.conf.tmpl"
    "$INC/usr/share/aksara/themes/batik-malam/niri/aksara-theme.kdl.tmpl"
    "$INC/usr/share/aksara/themes/batik-malam/waybar/aksara-theme.css.tmpl"
    "$INC/usr/local/bin/aksara" "$INC/usr/local/bin/aksara-terminal" "$INC/usr/local/bin/aksara-launcher"
    "$INC/usr/local/bin/aksara-audio-start" "$INC/usr/local/bin/aksara-wallpaper"
    "$INC/usr/local/bin/aksara-translit" "$INC/usr/local/bin/aksara-pasaran"
    "$INC/usr/local/bin/aksara-live-installer" "$INC/usr/local/bin/aksara-niri-session"
    "$INC/usr/local/bin/aksara-motd" "$INC/usr/local/bin/aksara-accent" "$INC/usr/local/bin/aksara-keys"
    "$INC/usr/local/bin/aksara-sound" "$INC/usr/local/bin/aksara-sound-watch" "$INC/usr/local/bin/aksara-sound-notify"
    "$INC/usr/local/sbin/aksara-apply-desktop" "$INC/usr/local/sbin/aksara-post-install"
    "$INC/usr/local/sbin/aksara-plymouth-quit"
    "$INC/usr/share/xdg-desktop-portal/niri-portals.conf" "$INC/etc/xdg-desktop-portal/portals.conf"
    "$INC/etc/fonts/conf.d/60-aksara-fonts.conf" "$INC/etc/sudoers.d/90-aksara-installer"
    "$INC/etc/xdg/autostart/aksara-live-installer.desktop" "$INC/etc/xdg/autostart/aksara-audio.desktop"
    "$INC/etc/xdg/autostart/aksara-sound-login.desktop"
    "$INC/etc/lightdm/lightdm.conf.d/60-aksara-plymouth.conf"
    "$CAL/settings.conf" "$CAL/modules/packagechooser_desktop.conf" "$CAL/modules/shellprocess_cleanup.conf"
    "$CAL/modules/grubcfg.conf" "$CAL/branding/aksara/branding.desc" "$CAL/branding/aksara/show.qml"
    "$CAL/branding/aksara/logo.svg" "$CAL/branding/aksara/welcome.svg"
    "$INC/usr/local/lib/calamares/modules/aksaradesktop/main.py"
    "$INC/usr/local/lib/calamares/modules/aksaradesktop/module.desc"
    "$SK/niri/config.kdl" "$SK/waybar/config" "$SK/waybar/style.css" "$SK/i3/config"
    "$SK/alacritty/alacritty.yml" "$SK/alacritty/alacritty.toml" "$SK/fuzzel/fuzzel.ini" "$SK/foot/foot.ini"
    "$INC/usr/share/plymouth/themes/aksara-kayon/aksara-kayon.script"
    "$INC/usr/share/plymouth/themes/aksara-kayon/kayon.png"
    "$INC/boot/grub/themes/aksara/theme.txt"
    "$INC/usr/share/sounds/aksara/login.wav"
    "$HK/0100-fastfetch.hook.chroot" "$HK/0120-shell-init.hook.chroot" "$HK/0300-os-release.hook.chroot"
    "$HK/0400-calamares.hook.chroot" "$HK/0500-theme-default.hook.chroot" "$HK/0550-niri-validate.hook.chroot"
    "$HK/0600-live-installer.hook.chroot" "$HK/0700-flatpak.hook.chroot" "$HK/0800-fonts.hook.chroot"
    "$HK/0810-locale.hook.chroot" "$HK/0820-polish-perms.hook.chroot" "$HK/0830-tools-perms.hook.chroot"
    "$HK/0840-installer-entry.hook.chroot" "$HK/0900-plymouth.hook.chroot" "$HK/0910-grub-theme.hook.chroot"
    "$HK/0100-aksara-grub.hook.binary"
    config/package-lists/aksara.list.chroot config/package-lists/calamares.list.chroot
    config/package-lists/aksara-theme.list.chroot config/package-lists/aksara-v04.list.chroot
    config/package-lists/aksara-niri-runtime.list.chroot config/package-lists/aksara-v05.list.chroot
    config/package-lists/aksara-desktop.list.chroot
    "$TOOLS/make-kayon-png.py" "$TOOLS/make-grub-theme.py" "$TOOLS/make-gamelan-sounds.py" "$TOOLS/prepare-kayon.sh"
  )
  for f in "${req[@]}"; do
    if [ ! -e "$f" ]; then echo "  MISSING: $f"; missing=$((missing + 1)); fi
  done
  for g in "$INC/usr/share/backgrounds/aksara/default."*; do
    [ -e "$g" ] && break
    echo "  MISSING: $INC/usr/share/backgrounds/aksara/default.*"; missing=$((missing + 1)); break
  done
  if [ "$missing" -gt 0 ]; then
    die "$missing file(s) from earlier stages are missing (listed above). Run the matching stage script (v0.4 fix/hardening, v0.5) and try again."
  fi
  say "Manifest: every feature from earlier stages is still present."
}

# ======================================================================
# 19. CHECKS: syntax and self-tests
# ======================================================================
mod_checks() {
  local bad=0 f T pat
  for f in "$INC"/usr/local/bin/aksara-{terminal,launcher,audio-start,wallpaper,sound,sound-watch,sound-notify} \
           "$INC/usr/local/bin/aksara" "$INC"/usr/local/sbin/aksara-{apply-desktop,plymouth-quit,post-install} \
           "$HK"/*.hook.chroot "$HK"/*.hook.binary; do
    [ -L "$f" ] && [ ! -e "$f" ] && continue   # live-build's own hook links are dangling on the host
    sh -n "$f" 2>/dev/null || { say "SYNTAX ERROR: $f"; bad=1; }
  done
  for f in build.sh container-build.sh build-niri.sh import-wallpapers.sh "$TOOLS/prepare-kayon.sh"; do
    if [ -f "$f" ]; then bash -n "$f" 2>/dev/null || { say "SYNTAX ERROR: $f"; bad=1; }; fi
  done
  for f in "$INC"/usr/local/bin/aksara-{translit,pasaran,motd,accent,keys} \
           "$TOOLS"/make-{kayon-png,grub-theme,gamelan-sounds}.py "$INC/usr/local/lib/calamares/modules/aksaradesktop/main.py"; do
    python3 -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$f" 2>/dev/null \
      || { say "PYTHON ERROR: $f"; bad=1; }
  done
  python3 -m json.tool "$SK/waybar/config" >/dev/null 2>&1 || { say "JSON ERROR: waybar/config"; bad=1; }

  python3 "$INC/usr/local/bin/aksara-pasaran" --selftest >/dev/null || { say "SELFTEST FAILED: aksara-pasaran"; bad=1; }
  AKSARA_BIN_DIR="$INC/usr/local/bin" python3 "$INC/usr/local/bin/aksara-motd" --plain --force >/dev/null \
    || { say "SELFTEST FAILED: aksara-motd"; bad=1; }
  AKSARA_SHORTCUTS_DIR="$INC/usr/share/aksara/shortcuts" python3 "$INC/usr/local/bin/aksara-keys" --tty --session niri \
    | grep -q 'Super+Slash' || { say "SELFTEST FAILED: aksara-keys"; bad=1; }

  T="$(mktemp -d)"
  mkdir -p "$T/niri" "$T/waybar" "$T/i3"
  cp "$SK/niri/config.kdl" "$SK/niri/aksara-accent.kdl" "$T/niri/"
  cp "$SK/waybar/aksara-accent.css" "$T/waybar/"
  cp "$SK/i3/config" "$T/i3/config"
  XDG_CONFIG_HOME="$T" AKSARA_NO_RELOAD=1 python3 "$INC/usr/local/bin/aksara-accent" set '#c4a03e' --quiet
  grep -q '#c4a03e' "$T/niri/aksara-accent.kdl" && grep -q '#c4a03e' "$T/waybar/aksara-accent.css" \
    && grep -q 'set \$accent #c4a03e' "$T/i3/config" || { say "SELFTEST FAILED: aksara-accent"; bad=1; }
  rm -rf "$T"

  python3 - "$INC/usr/share/sounds/aksara" <<'WAVCHECK' || { say "SELFTEST FAILED: sound files"; bad=1; }
import sys, wave
for n in ("login", "logout", "notify", "switch"):
    with wave.open("%s/%s.wav" % (sys.argv[1], n)) as w:
        assert w.getnframes() > 4000, n
WAVCHECK
  python3 -c 'import sys; sys.exit(0 if all(0xA980 <= ord(c) <= 0xA9DF for c in sys.argv[1]) else 1)' \
    "$(python3 "$INC/usr/local/bin/aksara-translit" aksara)" || { say "SELFTEST FAILED: aksara-translit"; bad=1; }

  for f in "$INC/boot/grub/themes/aksara/theme.txt" "$INC/boot/grub/themes/aksara/background.png" \
           "$INC/boot/grub/themes/aksara/menu_c.png" "$INC/boot/grub/themes/aksara/select_nw.png" \
           "$INC/usr/share/plymouth/themes/aksara-kayon/kayon.png" \
           "$INC/usr/share/plymouth/themes/aksara-kayon/bar-gradient.png"; do
    [ -s "$f" ] || { say "ASSET MISSING: $f"; bad=1; }
  done

  if grep -rEq '@(VERSION_LABEL|VERSION_ID|VERSION_SHORT|VL|VS|PW|GENERIC|TAIL|TITLE|VERSION)@' \
        "$CAL" "$HK" "$INC/usr/local" build.sh container-build.sh 2>/dev/null; then
    say "Unreplaced placeholders:"
    grep -rEn '@(VERSION_LABEL|VERSION_ID|VERSION_SHORT|VL|VS|PW|GENERIC|TAIL|TITLE|VERSION)@' \
        "$CAL" "$HK" "$INC/usr/local" build.sh container-build.sh || true
    bad=1
  fi

  pat="r""ich"
  if grep -rIli --exclude-dir=cache-niri "$pat" config tools build.sh container-build.sh 2>/dev/null | grep -q .; then
    say "WARNING: leftovers of the old naming found in:"
    grep -rIli --exclude-dir=cache-niri "$pat" config tools build.sh container-build.sh 2>/dev/null || true
  fi
  [ "$bad" -eq 0 ] || die "errors above; fix them before building."
  say "All syntax checks and self-tests passed."
}

# ======================================================================
# MAIN
# ======================================================================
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
Usage: ./setup-v06.sh [--list] [--only a,b] [--skip a,b]
Env  : AKSARA_WS, AKSARA_VERSION, AKSARA_CHANNEL (empty = final), CALAMARES_NAME=show|hide,
       AKSARA_BOOTLOADERS (default grub-pc,grub-efi), SKIP_PKGCHECK=1
USAGE
}

run_mod() {
  local m="$1"
  if [ -n "$ONLY" ] && ! has "$ONLY" "$m"; then return 0; fi
  if [ -n "$SKIP" ] && has "$SKIP" "$m"; then return 0; fi
  echo; echo "== [$m] =="
  "mod_$m"
}

main() {
  ONLY=""; SKIP=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --list) echo "$MODULES"; exit 0 ;;
      --only) ONLY="${2:-}"; shift 2 ;;
      --skip) SKIP="${2:-}"; shift 2 ;;
      -h|--help) usage; exit 0 ;;
      *) usage; exit 2 ;;
    esac
  done
  init_env
  local m
  for m in $MODULES; do run_mod "$m"; done
  if [ "$(id -u)" -eq 0 ]; then chown -R "$OWNER:$OWNER" "$WS"; fi
  echo
  echo "=== Aksara OS v$VERSION_LABEL setup complete ==="
  echo "Backup of old files: $BK"
  echo "Kayon emblem       : assets/plymouth/kayon.png (transparent PNG, no lettering); helper: tools/prepare-kayon.sh"
  echo "Bootloader live    : $AKSARA_BOOTLOADERS"
  echo "Next step          : ./build-niri.sh (once, if not done yet), then ./build.sh"
}

main "$@"
