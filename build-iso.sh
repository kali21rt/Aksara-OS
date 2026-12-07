#!/bin/bash
# build-iso.sh: build the Aksara OS image (0.98 beta): pakem 0.9.10 plus what it needs from the OS.
# pakem 0.9.10: Edit mode polish (name tags on top, nothing cut in the narrow panel, bars step away on the Widgets tab).
# 0.98: version names, GitHub URLs, Devuan security and updates repositories, live time zone
#       as a boot parameter, the ornamental kayon back on GRUB/boot/installer, Flatpak menu folder,
#       apt signature checks forced on in the shipped system (hook 9990).
# 0.9.4: instant volume/brightness keys, still wallpaper in pakem itself, shortcut guide
#        that fits 1366x768, power modes without power-profiles-daemon (aksara-power).
# 0.9.5: panels made only while open (less memory), events instead of polling,
#        background apps with an X, one launcher, launcher filter (aksara-apps).
# 0.9.6: Flatpak apps in the launcher. 0.9.7: new Edit mode and widgets, Light mode,
#        leaner shell (MALLOC_ARENA_MAX=2, no accessibility bridge).
# OS side in this run: X11 apps through xwayland-satellite, Super+D -> shell launcher,
#        Calamares' duplicate menu entry hidden, power-profiles-daemon blocked when only
#        recommended, aksara-measure-memory for the RAM test, a D-Bus session bus that
#        really answers (Flatpak, portals), live time zone Asia/Jakarta, Flatpak folders
#        in XDG_DATA_DIRS for the whole session, one kitty process for all terminals,
#        unneeded services off (exim4, saned, smartmontools).
# usage: bash ~/aksara-os-0.9/build-iso.sh [path/to/aksara-niri-0.9.10.tar.gz]
# Stops with "STOP:" on a problem; the terminal stays open.
set +H
cd ~/aksara-os-0.9 || exit 1
DST=$PWD
TARBALL=${1:-$HOME/Downloads/aksara-niri-0.9.10.tar.gz}
TAR_MD5=2c881e018dcb119caa861d1545ed1b46
INC=config/includes.chroot
HK=config/hooks/live
STAGE=$INC/usr/share/aksara-pakem/root
stop() { echo "STOP: $*"; exit 1; }

[ -f "$TARBALL" ] || stop "tarball not found: $TARBALL"
[ "$(md5sum < "$TARBALL" | cut -d' ' -f1)" = "$TAR_MD5" ] || stop "tarball checksum differs (want $TAR_MD5)"
sudo -v || stop "sudo password not accepted"
( while true; do sudo -n true; sleep 50; done ) & KA=$!
trap 'kill $KA 2>/dev/null' EXIT

echo "##### 0. Aksara OS 0.98 (beta): names, URLs, security updates, live time zone, OS logo"
mkdir -p logs backups
REPO_URL=https://github.com/kali21rt/Aksara-OS
# the repository is named Aksara-OS: an earlier run wrote the lower-case URL, make it match
for f in $HK/0300-os-release.hook.chroot $HK/0300-branding.hook.chroot \
         $INC/etc/calamares/branding/aksara/branding.desc setup-v06.sh; do
  [ -f "$f" ] && perl -pi -e 's{github\.com/kali21rt/aksara-os\b}{github.com/kali21rt/Aksara-OS}g' "$f"
done
cat > logs/bump-0.98.py <<'PYEOF'
# bump-0.98.py: Aksara OS 0.98 (beta) names, URLs, security updates, live time zone.
# Every change is an exact text replacement; a file already changed says so, and a
# replacement whose old text is missing stops the build (nothing is changed silently).
import re, sys, os
REPO = sys.argv[1] if len(sys.argv) > 1 else "https://github.com/kali21rt/aksara-os"
M = "http://pkgmaster.devuan.org/merged"
ok = True

def edit(path, pairs, optional=False):
    global ok
    if not os.path.isfile(path):
        print("%-60s MISSING" % path)
        if not optional:
            ok = False
        return
    s = open(path, encoding="utf-8").read()
    o = s
    for old, new in pairs:
        if callable(old):
            s2 = old(s)
            if s2 is None:
                print("%-60s pattern not found: %s" % (path, new)); ok = False
            else:
                s = s2
            continue
        if new in s and old not in s:
            continue
        if old not in s:
            print("%-60s text not found: %r" % (path, old[:70]))
            if not optional:
                ok = False
            continue
        s = s.replace(old, new)
    if s != o:
        open(path, "w", encoding="utf-8").write(s)
        print("%-60s changed" % path)
    else:
        print("%-60s already 0.98" % path)

H = "config/hooks/live/"
edit(H + "0300-os-release.hook.chroot", [
    ('PRETTY_NAME="Aksara OS 0.9 (development)"', 'PRETTY_NAME="Aksara OS 0.98 (beta)"'),
    ('VERSION="0.9 (development)"', 'VERSION="0.98 (beta)"'),
    ('VERSION_ID="0.9"', 'VERSION_ID="0.98"'),
    ("'0.9 (development)' > /etc/issue\n", "'0.98 (beta)' > /etc/issue\n"),
    ("'0.9 (development)' > /etc/issue.net", "'0.98 (beta)' > /etc/issue.net"),
    ('VARIANT="Merbabu Edition"', 'VARIANT="Beta"'),
    ('VARIANT_ID=merbabu', 'VARIANT_ID=beta'),
    ('HOME_URL="https://example.org/aksara-os"', 'HOME_URL="%s"' % REPO),
    ('SUPPORT_URL="https://example.org/aksara-os/support"', 'SUPPORT_URL="%s/issues"' % REPO),
    ('BUG_REPORT_URL="https://example.org/aksara-os/issues"', 'BUG_REPORT_URL="%s/issues"' % REPO),
])
edit(H + "0300-branding.hook.chroot", [
    ('HOME_URL="https://example.org/aksara-os"', 'HOME_URL="%s"' % REPO),
], optional=True)
edit(H + "0840-installer-entry.hook.chroot", [
    ("Install Aksara OS 0.9 (development)", "Install Aksara OS 0.98 (beta)"),
])

B = "config/includes.chroot/etc/calamares/branding/aksara/"
def urls(s):
    pairs = {"productUrl": REPO, "supportUrl": REPO + "/issues",
             "knownIssuesUrl": REPO + "/issues", "releaseNotesUrl": REPO + "/releases"}
    for k, v in pairs.items():
        s, n = re.subn(r"(?m)^(\s*%s:\s*).*$" % k, lambda m: m.group(1) + v, s)
        if n != 1:
            return None
    return s
edit(B + "branding.desc", [
    ('version:             "0.9 (development)"', 'version:             "0.98 (beta)"'),
    ('shortVersion:        "0.9-dev"', 'shortVersion:        "0.98-beta"'),
    ('versionedName:       "Aksara OS 0.9 (development)"', 'versionedName:       "Aksara OS 0.98 (beta)"'),
    ('shortVersionedName:  "Aksara 0.9-dev"', 'shortVersionedName:  "Aksara 0.98-beta"'),
    (urls, "product/support/issues/release-notes URLs"),
    ('productLogo:    "logo.svg"', 'productLogo:    "logo.png"'),
    ('productIcon:    "logo.svg"', 'productIcon:    "logo.png"'),
    ('productWelcome: "welcome.svg"', 'productWelcome: "welcome.png"'),
])
edit(B + "show.qml", [("0.9 (development)", "0.98 (beta)")])

def security(s):
    if "--security true" in s:
        return s
    new = ('--security true --updates true --backports false \\\n'
           '  --mirror-chroot-security "%s" \\\n'
           '  --mirror-binary-security "%s" \\\n'
           '  --parent-mirror-chroot-security "%s" \\\n'
           '  --parent-mirror-binary-security "%s"' % (M, M, M, M))
    if "--security false --updates false --backports false" not in s:
        return None
    return s.replace("--security false --updates false --backports false", new)
def tz(s):
    if "timezone=Asia/Jakarta" in s:
        return s
    if "keyboard-layouts=us" not in s:
        return None
    return s.replace("keyboard-layouts=us", "keyboard-layouts=us timezone=Asia/Jakarta", 1)
edit("auto/config", [
    ('--image-name "aksara-os-v0.9"', '--image-name "aksara-os-0.98"'),
    ('--iso-volume "AKSARA_OS_V0_9"', '--iso-volume "AKSARA_OS_0_98"'),
    (security, "security and updates repositories (Devuan merged)"),
    (tz, "timezone=Asia/Jakarta boot parameter"),
])
edit("build.sh", [("aksara-os v0.9-dev", "aksara-os 0.98-beta")])
edit("container-build.sh", [
    ("grep -q '^VERSION_ID=\\\"0.9\\\"'", "grep -q '^VERSION_ID=\\\"0.98\\\"'"),
    ('"branding: Aksara OS 0.9"', '"branding: Aksara OS 0.98"'),
    ("grep -q 'Aksara OS 0.9' $R/etc/calamares", "grep -q 'Aksara OS 0.98' $R/etc/calamares"),
])
edit("setup-v06.sh", [
    ('AKSARA_VERSION="${AKSARA_VERSION:-0.9}"', 'AKSARA_VERSION="${AKSARA_VERSION:-0.98}"'),
    ('--image-name \\"aksara-os-v${AKSARA_VERSION}\\"', '--image-name \\"aksara-os-${AKSARA_VERSION}\\"'),
    ('--iso-volume \\"AKSARA_OS_V${AKSARA_VERSION//./_}\\"', '--iso-volume \\"AKSARA_OS_${AKSARA_VERSION//./_}\\"'),
    ('HOME_URL="https://example.org/aksara-os"', 'HOME_URL="%s"' % REPO),
    ('SUPPORT_URL="https://example.org/aksara-os/support"', 'SUPPORT_URL="%s/issues"' % REPO),
], optional=True)
open(".aksara-version", "w").write("0.98\n0.98 (beta)\n")
print("%-60s written" % ".aksara-version")
sys.exit(0 if ok else 1)
PYEOF
python3 logs/bump-0.98.py "$REPO_URL" || stop "a 0.98 change did not apply (list above)"
# the security and updates suites must exist on the Devuan mirror, or apt fails mid-build
for suite in excalibur-security excalibur-updates; do
  curl -sfI "http://pkgmaster.devuan.org/merged/dists/$suite/InRelease" >/dev/null \
    || stop "$suite not found on pkgmaster.devuan.org (security/updates repository)"
  echo "  OK   $suite on the Devuan mirror"
done

# OS logo (GRUB, boot splash, installer) = the ornamental kayon; the line logo is pakem's.
dims() { python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print("%dx%d" % struct.unpack(">II", d[16:24]))' "$1"; }
ORIG=$HOME/aksara-os-0.8/assets/plymouth/kayon.png
CUR=assets/plymouth/kayon.png
if [ "$(dims "$CUR")" != "319x720" ]; then
  [ -f "$ORIG" ] || stop "the original kayon logo was not found: $ORIG"
  [ "$(dims "$ORIG")" = "319x720" ] || stop "$ORIG is $(dims "$ORIG"), not the original 319x720 kayon"
  install -D -m644 "$CUR" assets/brand/kayon-minimal-512.png   # kept for reference (pakem has its own)
  install -m644 "$ORIG" "$CUR"
  echo "  OS logo: $CUR is the original kayon again (the 512x512 line logo -> assets/brand/kayon-minimal-512.png)"
else
  echo "  OS logo: $CUR is already the original kayon (319x720)"
fi
install -m644 "$CUR" "$INC/usr/share/plymouth/themes/aksara-kayon/kayon.png"
install -D -m644 "$CUR" "$INC/usr/share/aksara-brand/kayon-os.png"
echo "  boot splash and installer logo copied"
python3 tools/make-grub-theme.py "$INC/boot/grub/themes/aksara" "Aksara OS" "0.98 (beta)" "$CUR" > logs/grub-theme.txt 2>&1 \
  || { cat logs/grub-theme.txt; stop "the GRUB theme was not made"; }
grep -q 'WARNING' logs/grub-theme.txt && { cat logs/grub-theme.txt; stop "the logo was not placed in the GRUB background"; }
echo "  GRUB theme made again with the original kayon and 0.98 (beta)"
cat > logs/fix-brand-hook.py <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = 'cp "$A/kayon-light.svg" "$D/logo.svg"\ncp "$A/kayon-primary.svg" "$D/welcome.svg"\n'
new = ('# the OS logo (the ornamental kayon); the line logo stays with the desktop (pakem)\n'
       '[ -f "$A/kayon-os.png" ] || { echo "brand: $A/kayon-os.png missing" >&2; exit 1; }\n'
       'cp "$A/kayon-os.png" "$D/logo.png"\n'
       'cp "$A/kayon-os.png" "$D/welcome.png"\n'
       'rm -f "$D/logo.svg" "$D/welcome.svg"\n')
if new in s:
    print("%-60s already uses the OS logo" % p)
elif old in s:
    open(p, "w", encoding="utf-8").write(s.replace(old, new))
    print("%-60s installer logo -> kayon-os.png" % p)
else:
    sys.exit("the two logo lines were not found in " + p)
PYEOF
python3 logs/fix-brand-hook.py "$HK/5210-aksara-calamares-brand.hook.chroot" || stop "could not change the Calamares logo hook"
sh -n "$HK/5210-aksara-calamares-brand.hook.chroot" || stop "syntax error in hook 5210"

# aksara-screenshots: one command that opens each panel and takes a screenshot of it,
# for the README and for bug reports (no clicking through by hand)
cat > "$INC/usr/local/bin/aksara-screenshots" <<'SHOTS'
#!/bin/sh
# aksara-screenshots: screenshots of the desktop and its panels, one file each.
# usage: aksara-screenshots [folder]        (default: ~/Pictures/aksara-screenshots)
OUT="${1:-$HOME/Pictures/aksara-screenshots}"
SHOTDIR="$HOME/Pictures/Screenshots"          # niri's screenshot-path in pakem
[ -n "${NIRI_SOCKET:-}" ] || { echo "Run this inside the Niri session."; exit 1; }
mkdir -p "$OUT" "$SHOTDIR"
qs() { quickshell -c aksara ipc call "$@" >/dev/null 2>&1; }
n=0
shot() {
    sleep 1.8                                 # let the panel finish its animation
    n=$((n + 1))
    before=$(ls -1t "$SHOTDIR"/*.png 2>/dev/null | head -n 1)
    niri msg action screenshot-screen >/dev/null 2>&1 || { echo "  screenshot failed: $1"; return; }
    sleep 1
    f=$(ls -1t "$SHOTDIR"/*.png 2>/dev/null | head -n 1)
    if [ -n "$f" ] && [ "$f" != "$before" ]; then
        name=$(printf '%02d-%s.png' "$n" "$1")
        mv "$f" "$OUT/$name" && echo "  $OUT/$name"
    else
        echo "  no new picture for: $1"
    fi
}
echo "Screenshots start in 5 seconds. Do not touch the mouse or keyboard."
sleep 5
shot desktop
for p in launcher quick calendar picker edit shortcuts power overview; do
    qs panel toggle "$p"
    shot "$p"
    qs panel toggle "$p"
    sleep 1
done
if command -v aksara-settings >/dev/null; then
    aksara-settings >/dev/null 2>&1 &
    sleep 2
    shot settings
    niri msg action close-window >/dev/null 2>&1
fi
echo "Done: $n pictures in $OUT"
SHOTS
chmod +x "$INC/usr/local/bin/aksara-screenshots"
sh -n "$INC/usr/local/bin/aksara-screenshots" || stop "syntax error in aksara-screenshots"
echo "  wrote $INC/usr/local/bin/aksara-screenshots"

# The build runs with --apt-secure false (the build container's debootstrap cannot check
# Devuan's signatures). Whatever live-build leaves behind, the shipped system must check
# them: this apt setting sorts last, so it wins over any earlier one.
cat > "$HK/9990-aksara-apt-secure.hook.chroot" <<'HOOK'
#!/bin/sh
set -e
dpkg-query -W -f='${Status}' devuan-keyring 2>/dev/null | grep -q 'install ok' \
  || { echo "apt-secure: devuan-keyring is not installed" >&2; exit 1; }
cat > /etc/apt/apt.conf.d/99zz-aksara-secure <<'APT'
// Aksara OS: apt always checks package signatures.
APT::Get::AllowUnauthenticated "false";
Acquire::AllowInsecureRepositories "false";
Acquire::AllowDowngradeToInsecureRepositories "false";
APT
echo "apt-secure: signature checks forced on"
HOOK
chmod +x "$HK/9990-aksara-apt-secure.hook.chroot"
echo "  wrote $HK/9990-aksara-apt-secure.hook.chroot"

cat > "$HK/5270-aksara-flatpak-dirs.hook.chroot" <<'HOOK'
#!/bin/sh
# The launcher watches the menu folders that exist at login. Flatpak makes its export
# folder only with the first app, so make it now (empty): new apps then show at once.
set -e
mkdir -p /var/lib/flatpak/exports/share/applications /var/lib/flatpak/exports/share/icons/hicolor
# Qt (the shell) lists the icon theme folders once, at start: a hicolor folder that only
# appears with the first Flatpak app is never seen, so its icons fall back to a gear.
# The same for apps installed per user (flatpak --user), through /etc/skel.
mkdir -p /etc/skel/.local/share/flatpak/exports/share/applications \
         /etc/skel/.local/share/flatpak/exports/share/icons/hicolor
echo "flatpak: export folders ready (with icons/hicolor)"
HOOK
chmod +x "$HK/5270-aksara-flatpak-dirs.hook.chroot"
echo "  wrote $HK/5270-aksara-flatpak-dirs.hook.chroot"

echo "##### 1. unpack pakem 0.9.10"
mkdir -p backups
[ -d pakem/aksara-niri ] && mv pakem/aksara-niri "backups/pakem-old-$(date +%m%d-%H%M)"
mkdir -p pakem && tar xzf "$TARBALL" -C pakem
P=$DST/pakem/aksara-niri
[ "$(cat "$P/skel/.config/quickshell/aksara/VERSION")" = "0.9.10" ] || stop "unexpected pakem version"

echo "##### 2. pakem's Rust tools (crates and Cargo.lock are the same as 0.9.3 to 0.9.10: reuse the last build)"
mkdir -p cache-pakem
if [ -x cache-pakem/bin/aksara-palette ] && [ -x cache-pakem/bin/matugen ]; then
  echo "  reusing cache-pakem/bin (built for 0.9.3)"
else
echo "  no earlier build found: building in Debian 13"
cat > logs/pakem-inner.sh <<'INNER'
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq cargo rustc build-essential pkg-config ca-certificates git curl >/dev/null
build_all() {
  cd /src && bash scripts/build.sh &&
  cargo install matugen --version 4.1.0 --locked --root /out/matugen
}
if ! build_all; then
  echo "== Debian's Rust was not enough, using rustup stable"
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  . "$HOME/.cargo/env"
  build_all
fi
mkdir -p /out/bin
cp /src/target/release/aksara-palette /out/bin/
[ -x /src/target/release/aksara-displays ] && cp /src/target/release/aksara-displays /out/bin/
cp /out/matugen/bin/matugen /out/bin/
chown -R "$HOST_UID:$HOST_UID" /src/target /out
INNER
sudo podman run --rm -e HOST_UID="$(id -u)" -v "$P:/src:Z" -v "$DST/cache-pakem:/out:Z" \
  -v "$DST/logs:/l:Z" docker.io/library/debian:13 bash /l/pakem-inner.sh > logs/pakem-build.log 2>&1
if [ ! -x cache-pakem/bin/aksara-palette ] || [ ! -x cache-pakem/bin/matugen ]; then
  tail -30 logs/pakem-build.log; stop "pakem tools were not built (log: logs/pakem-build.log)"
fi
cache-pakem/bin/aksara-palette --help 2>&1 | grep -q cursor-png || echo "note: aksara-palette --help does not mention cursor-png"
fi
ls -l cache-pakem/bin

echo "##### 3. stage pakem 0.9.10 (installed by the last hook)"
rm -rf "$INC/usr/share/aksara-pakem"
bash "$P/scripts/install-skel.sh" "$STAGE" "$DST/cache-pakem/bin" || stop "install-skel.sh failed"
bash "$P/scripts/check-skel.sh" "$STAGE" || stop "check-skel.sh failed"
install -D -m755 cache-pakem/bin/matugen "$INC/usr/local/bin/matugen"
# the RAM test tool from pakem (quickshell RSS now / after panels / after idle)
install -D -m755 "$P/scripts/measure-memory.sh" "$INC/usr/local/bin/aksara-measure-memory"
perl -0pi -e 's/^(spawn-at-startup "aksara-bar"\n)/$1spawn-at-startup "aksara-audio-start"\n/m' \
  "$STAGE/etc/skel/.config/niri/config.kdl"
grep -q 'spawn-at-startup "aksara-audio-start"' "$STAGE/etc/skel/.config/niri/config.kdl" || stop "could not add audio start to the niri config"
grep -rq 'lxpolkit\|polkit-gnome' "$STAGE/etc/skel/.config/niri/" && stop "the niri config starts a second polkit agent"

echo "##### 4. packages pakem 0.9.10 needs (power-profiles-daemon out: no OpenRC script, aksara-power does the job)"
cat > config/package-lists/aksara-pakem.list.chroot <<'PKG'
quickshell
qml6-module-qtquick
qml6-module-qtquick-controls
qml6-module-qtquick-layouts
qml6-module-qtquick-effects
qml6-module-qtquick-shapes
qml6-module-qtmultimedia
qt6-svg-plugins
kitty
wofi
fuzzel
waybar
cava
brightnessctl
fonts-jetbrains-mono
fonts-noto-color-emoji
upower
playerctl
pipewire
pipewire-pulse
pipewire-bin
wireplumber
cliphist
wl-clipboard
wf-recorder
slurp
wlsunset
xdg-utils
libnotify-bin
polkitd
pkexec
acl
libpam-modules
procps
thunar
gvfs
git
network-manager
bluez
elogind
libpam-elogind
dbus-bin
udev
udisks2
cron
chrony
tzdata
unzip
libglib2.0-bin
gnome-keyring
xdg-desktop-portal
xdg-desktop-portal-gnome
xdg-desktop-portal-gtk
adwaita-icon-theme
dmz-cursor-theme
breeze-cursor-theme
less
nano
PKG

echo "##### 5. last hook: install pakem, enable the services it needs, check it"
cat > "$HK/5200-aksara-pakem.hook.chroot" <<'HOOK'
#!/bin/sh
# Install the "pakem" Niri desktop last, so earlier hooks cannot change its files.
set -e
S=/usr/share/aksara-pakem/root
[ -d "$S" ] || { echo "pakem: staging tree missing" >&2; exit 1; }
cp -a "$S/." /
rm -rf /usr/share/aksara-pakem
fc-cache -f >/dev/null 2>&1 || true
# services pakem relies on (cron: daily package lists; chrony: the clock; elogind: lock before sleep)
for s in cron chrony elogind udev; do
  [ -e "/etc/init.d/$s" ] && { rc-update add "$s" default >/dev/null 2>&1 || update-rc.d "$s" defaults >/dev/null 2>&1 || true; }
done
# the build stops here when the desktop would be broken
for b in aksara-bar aksara-palette aksara-lock aksara-settings aksara-user aksara-sleepwatch aksara-drives aksara-volume aksara-brightness aksara-power aksara-apps; do
  [ -x "/usr/bin/$b" ] || { echo "pakem: /usr/bin/$b missing" >&2; exit 1; }
done
[ -x /usr/lib/aksara/aksara-user-admin ] || { echo "pakem: aksara-user-admin missing" >&2; exit 1; }
[ -x /usr/lib/aksara/aksara-power-admin ] || { echo "pakem: aksara-power-admin missing" >&2; exit 1; }
[ -f /usr/share/polkit-1/actions/org.aksara.admin.policy ] || { echo "pakem: polkit policy missing" >&2; exit 1; }
grep -q 'org.aksara.power.manage' /usr/share/polkit-1/actions/org.aksara.admin.policy || { echo "pakem: polkit policy has no power action" >&2; exit 1; }
command -v quickshell >/dev/null || { echo "pakem: quickshell is not installed" >&2; exit 1; }
dpkg-query -W -f='${Version}' quickshell | grep -q '^0\.3\.' || { echo "pakem: quickshell is not 0.3.x" >&2; exit 1; }
grep -q 'spawn-at-startup "aksara-bar"' /etc/skel/.config/niri/config.kdl || { echo "pakem: niri config does not start aksara-bar" >&2; exit 1; }
if [ -x /usr/local/bin/niri ]; then
  T=$(mktemp -d); cp -a /etc/skel/.config/niri "$T/"
  /usr/local/bin/niri validate -c "$T/niri/config.kdl" || { echo "pakem: niri rejects the config" >&2; exit 1; }
  rm -rf "$T"
fi
echo "pakem: installed $(cat /etc/skel/.config/quickshell/aksara/VERSION)"
HOOK
chmod +x "$HK/5200-aksara-pakem.hook.chroot"

echo "##### 6. icon theme for Quickshell, kept in the main code too"
cat > logs/fix-icons2.py <<'PYEOF'
import re, sys
for p in sys.argv[1:]:
    s = open(p, encoding="utf-8").read()
    if "QS_ICON_THEME" in s:
        print("%-50s already set" % p); continue
    s, n = re.subn(r'(?m)^([ \t]*)export MOZ_ENABLE_WAYLAND=1\n',
                   lambda m: m.group(0) + m.group(1) + 'export QS_ICON_THEME="${QS_ICON_THEME:-Adwaita}"\n', s)
    open(p, "w", encoding="utf-8").write(s)
    print("%-50s %d change(s)" % (p, n))
PYEOF
python3 logs/fix-icons2.py "$INC/usr/local/bin/aksara-niri-session" setup-v06.sh
bash -n setup-v06.sh || stop "syntax error in setup-v06.sh"
grep -q QS_ICON_THEME "$INC/usr/local/bin/aksara-niri-session" || stop "icon theme line missing in aksara-niri-session"

echo "##### 6b. Super+/ (aksara-keys) opens the shell's guide when the Niri shell runs"
KEYS=$(ls "$INC"/usr/local/bin/aksara-keys "$INC"/usr/bin/aksara-keys 2>/dev/null | head -n 1)
[ -n "$KEYS" ] || stop "aksara-keys not found in $INC/usr/local/bin or $INC/usr/bin"
cat > logs/fix-keys.py <<'PYEOF'
import ast, re, subprocess, sys
MARK = "# Aksara OS: shell guide first"
SH = (
    MARK + " (fits small screens, scrolls) when the Niri shell runs;\n"
    "# the viewer below stays for other sessions and when the shell is not running.\n"
    "if [ -n \"${NIRI_SOCKET:-}\" ] && quickshell -c aksara ipc call shortcuts toggle >/dev/null 2>&1; then\n"
    "    exit 0\n"
    "fi\n"
)
PY = (
    MARK + " (fits small screens, scrolls) when the Niri shell runs;\n"
    "# the viewer below stays for other sessions and when the shell is not running.\n"
    "import os as _aks_os, subprocess as _aks_sp, sys as _aks_sys\n"
    "if _aks_os.environ.get(\"NIRI_SOCKET\"):\n"
    "    try:\n"
    "        if _aks_sp.run([\"quickshell\", \"-c\", \"aksara\", \"ipc\", \"call\", \"shortcuts\", \"toggle\"],\n"
    "                       stdout=_aks_sp.DEVNULL, stderr=_aks_sp.DEVNULL, timeout=3).returncode == 0:\n"
    "            _aks_sys.exit(0)\n"
    "    except (OSError, _aks_sp.SubprocessError):\n"
    "        pass\n"
)
# the block an earlier run put in by mistake (shell code, also into Python files)
OLD = (
    "# Aksara OS: in the Niri session show the shell's guide (fits small screens, scrolls);\n"
    "# the viewer below stays for other sessions and when the shell is not running.\n"
    "if [ -n \"${NIRI_SOCKET:-}\" ] && quickshell -c aksara ipc call shortcuts toggle >/dev/null 2>&1; then\n"
    "    exit 0\n"
    "fi\n"
)
def block_for(shebang):
    return PY if "python" in shebang else SH

keys, setup = sys.argv[1], sys.argv[2]
s = open(keys, encoding="utf-8").read()
if OLD in s:
    s = s.replace(OLD, ""); print("%-50s removed the wrong block of the last run" % keys)
first, rest = s.split("\n", 1)
if not first.startswith("#!"):
    sys.exit("no shebang in " + keys)
if MARK not in s:
    s = first + "\n" + block_for(first) + rest
    print("%-50s shell guide added (%s)" % (keys, "python" if "python" in first else "shell"))
else:
    print("%-50s already set" % keys)
open(keys, "w", encoding="utf-8").write(s)
if "python" in first:
    ast.parse(s)
else:
    subprocess.run(["sh", "-n", keys], check=True)

t = open(setup, encoding="utf-8").read()
if OLD in t:
    t = t.replace(OLD, ""); print("%-50s removed the wrong block of the last run" % setup)
if MARK in t:
    print("%-50s already set" % setup)
else:
    pat = re.compile(r"(cat > [^\n]*aksara-keys[^\n]*<<-?\s*'?\w+'?\n(#![^\n]*)\n)")
    t, n = pat.subn(lambda m: m.group(1) + block_for(m.group(2)), t, count=1)
    print("%-50s %d change(s)%s" % (setup, n, "" if n else " (aksara-keys is not written there; the includes copy is the one in the image)"))
open(setup, "w", encoding="utf-8").write(t)
PYEOF
python3 logs/fix-keys.py "$KEYS" setup-v06.sh || stop "could not change aksara-keys (syntax check failed)"
bash -n setup-v06.sh || stop "syntax error in setup-v06.sh"

echo "##### 7a. xwayland-satellite: Debian package if it is new enough (>= 0.7), else build it"
sudo podman run --rm docker.io/library/debian:13 bash -c '
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bpo.list
apt-get update -qq >/dev/null 2>&1
for p in xwayland-satellite xwayland libxcb-cursor0; do
  c=$(apt-cache policy "$p" 2>/dev/null | sed -n "s/.*Candidate: //p")
  echo "CAND $p ${c:-(none)}"
done
c=$(apt-cache policy xwayland-satellite 2>/dev/null | sed -n "s/.*Candidate: //p")
if [ -n "$c" ] && [ "$c" != "(none)" ] && dpkg --compare-versions "$c" ge 0.7; then echo "XWLS_PKG yes"; else echo "XWLS_PKG no"; fi' 2>&1 | tee logs/xwls-check.txt
grep -q '^CAND xwayland [0-9]' logs/xwls-check.txt || stop "the xwayland package was not found in Debian 13"
grep -q '^CAND libxcb-cursor0 [0-9]' logs/xwls-check.txt || stop "libxcb-cursor0 was not found in Debian 13"

cat > config/package-lists/aksara-x11.list.chroot <<'PKG'
# Aksara OS: X11 apps on niri (niri starts xwayland-satellite on demand)
xwayland
libxcb-cursor0
PKG
if grep -q '^XWLS_PKG yes' logs/xwls-check.txt; then
  echo "xwayland-satellite" >> config/package-lists/aksara-x11.list.chroot
  rm -f "$INC/usr/local/bin/xwayland-satellite"
  echo "  using the Debian package"
else
  echo "  Debian has no xwayland-satellite >= 0.7: building the latest release in Debian 13"
  mkdir -p cache-xwls
  if [ ! -x cache-xwls/bin/xwayland-satellite ]; then
    cat > logs/xwls-inner.sh <<'INNER'
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq cargo rustc git pkg-config clang libclang-dev libxcb1-dev libxcb-cursor-dev \
  ca-certificates curl >/dev/null
URL=https://github.com/Supreeeme/xwayland-satellite
TAG=$(git ls-remote --tags "$URL" | sed -n 's#.*refs/tags/\(v[0-9][0-9.]*\)$#\1#p' | sort -V | tail -n 1)
[ -n "$TAG" ] || { echo "no release tag found"; exit 1; }
echo "== building xwayland-satellite $TAG"
build() { cargo install --git "$URL" --tag "$TAG" --locked --root /out; }
if ! build; then
  echo "== Debian's Rust was not enough, using rustup stable"
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  . "$HOME/.cargo/env"
  build
fi
echo "$TAG" > /out/VERSION
chown -R "$HOST_UID:$HOST_UID" /out
INNER
    sudo podman run --rm -e HOST_UID="$(id -u)" -v "$DST/cache-xwls:/out:Z" -v "$DST/logs:/l:Z" \
      docker.io/library/debian:13 bash /l/xwls-inner.sh > logs/xwls-build.log 2>&1
    [ -x cache-xwls/bin/xwayland-satellite ] || { tail -25 logs/xwls-build.log; stop "xwayland-satellite was not built (log: logs/xwls-build.log)"; }
  fi
  install -D -m755 cache-xwls/bin/xwayland-satellite "$INC/usr/local/bin/xwayland-satellite"
  echo "  built: xwayland-satellite $(cat cache-xwls/VERSION 2>/dev/null) -> $INC/usr/local/bin/"
fi

echo "##### 7b. Super+D: one app launcher (the shell's) in the Niri session"
LAUNCHER=$(ls "$INC"/usr/local/bin/aksara-launcher "$INC"/usr/bin/aksara-launcher 2>/dev/null | head -n 1)
[ -n "$LAUNCHER" ] || stop "aksara-launcher not found in $INC/usr/local/bin or $INC/usr/bin"
cat > logs/fix-launcher.py <<'PYEOF'
import ast, re, subprocess, sys
MARK = "# Aksara OS: shell launcher first"
SH = (
    MARK + " when the Niri shell runs (one launcher for Super+D and Super+Space);\n"
    "# the launcher below stays for other sessions and when the shell is not running.\n"
    "if [ -n \"${NIRI_SOCKET:-}\" ] && quickshell -c aksara ipc call launcher toggle >/dev/null 2>&1; then\n"
    "    exit 0\n"
    "fi\n"
)
PY = (
    MARK + " when the Niri shell runs (one launcher for Super+D and Super+Space);\n"
    "# the launcher below stays for other sessions and when the shell is not running.\n"
    "import os as _aks_os, subprocess as _aks_sp, sys as _aks_sys\n"
    "if _aks_os.environ.get(\"NIRI_SOCKET\"):\n"
    "    try:\n"
    "        if _aks_sp.run([\"quickshell\", \"-c\", \"aksara\", \"ipc\", \"call\", \"launcher\", \"toggle\"],\n"
    "                       stdout=_aks_sp.DEVNULL, stderr=_aks_sp.DEVNULL, timeout=3).returncode == 0:\n"
    "            _aks_sys.exit(0)\n"
    "    except (OSError, _aks_sp.SubprocessError):\n"
    "        pass\n"
)
def block_for(shebang):
    return PY if "python" in shebang else SH

path, setup = sys.argv[1], sys.argv[2]
s = open(path, encoding="utf-8").read()
first, rest = s.split("\n", 1)
if not first.startswith("#!"):
    sys.exit("no shebang in " + path)
if MARK in s:
    print("%-50s already set" % path)
else:
    s = first + "\n" + block_for(first) + rest
    open(path, "w", encoding="utf-8").write(s)
    print("%-50s shell launcher added (%s)" % (path, "python" if "python" in first else "shell"))
if "python" in first:
    ast.parse(s)
else:
    subprocess.run(["sh", "-n", path], check=True)

t = open(setup, encoding="utf-8").read()
if MARK in t:
    print("%-50s already set" % setup)
else:
    pat = re.compile(r"(cat > [^\n]*aksara-launcher[^\n]*<<-?\s*'?\w+'?\n(#![^\n]*)\n)")
    t, n = pat.subn(lambda m: m.group(1) + block_for(m.group(2)), t, count=1)
    open(setup, "w", encoding="utf-8").write(t)
    print("%-50s %d change(s)%s" % (setup, n, "" if n else " (aksara-launcher is not written there; the includes copy is the one in the image)"))
PYEOF
cp "$LAUNCHER" "backups/aksara-launcher.before-0.9.5"
cp setup-v06.sh backups/setup-v06.sh.before-0.9.5
python3 logs/fix-launcher.py "$LAUNCHER" setup-v06.sh || stop "could not change aksara-launcher (syntax check failed)"
bash -n setup-v06.sh || stop "syntax error in setup-v06.sh"

echo "##### 7c. hook 5240: X11 support check, hide Calamares' own menu entry"
cat > "$HK/5240-aksara-apps.hook.chroot" <<'HOOK'
#!/bin/sh
# X11 apps on niri: niri starts xwayland-satellite on demand when it is in PATH.
set -e
X=$(command -v xwayland-satellite || true)
[ -n "$X" ] || { echo "apps: xwayland-satellite missing" >&2; exit 1; }
command -v Xwayland >/dev/null || { echo "apps: Xwayland missing" >&2; exit 1; }
if ldd "$X" | grep -q 'not found'; then
  ldd "$X" | grep 'not found' >&2; echo "apps: xwayland-satellite misses libraries" >&2; exit 1
fi
echo "apps: X11 support via $X"
# "Install Aksara OS" is the installer entry; Calamares' generic "Install System" is hidden.
for f in /usr/share/applications/*.desktop; do
  [ -f "$f" ] || continue
  grep -qi '^Exec=.*calamares' "$f" || continue
  grep -q '^Name=Install Aksara OS' "$f" && continue
  if grep -q '^NoDisplay=' "$f"; then
    sed -i 's/^NoDisplay=.*/NoDisplay=true/' "$f"
  else
    sed -i '0,/^\[Desktop Entry\]/s//[Desktop Entry]\nNoDisplay=true/' "$f"
  fi
  echo "apps: hidden from the menu: $(basename "$f")"
done
HOOK
chmod +x "$HK/5240-aksara-apps.hook.chroot"
echo "  wrote $HK/5240-aksara-apps.hook.chroot"

echo "##### 7d. power-profiles-daemon: who brings it in"
C="sudo chroot chroot"
# an older package list may still name it
for f in $(grep -lw 'power-profiles-daemon' config/package-lists/*.list.chroot 2>/dev/null); do
  perl -pi -e 's/(?<![\w.+-])power-profiles-daemon(?![\w.+-])//g' "$f"
  echo "  removed from $f"
done
grep -n 'power-profiles-daemon' container-build.sh 2>/dev/null | sed 's/^/  note: container-build.sh mentions it: /'
if [ -d chroot/etc ] && $C dpkg-query -W -f='${Status}' power-profiles-daemon 2>/dev/null | grep -q 'install ok'; then
  $C apt-cache rdepends --installed power-profiles-daemon 2>/dev/null | sed -n '2,15p' | sed 's/^/  /'
  HARD=$($C sh -c 'for p in $(apt-cache rdepends --installed power-profiles-daemon 2>/dev/null | sed -n "3,50p" | tr -d " |"); do apt-cache depends --installed "$p" 2>/dev/null | grep -qE "^\s+Depends:\s+power-profiles-daemon" && echo "$p"; done' | sort -u)
  if [ -n "$HARD" ]; then
    echo "  hard dependency of: $HARD (not blocked; aksara-power uses the daemon when it answers)"
  else
    cat > config/archives/aksara-no-ppd.pref.chroot <<'PREF'
# power-profiles-daemon has no OpenRC script on Devuan; aksara-power (pakem) sets the
# power modes itself. It only came in as a recommendation of other packages.
Package: power-profiles-daemon
Pin: release *
Pin-Priority: -1
PREF
    cp config/archives/aksara-no-ppd.pref.chroot config/archives/aksara-no-ppd.pref.binary
    echo "  only recommended: blocked"
  fi
else
  echo "  not in the last image (or no image to look at)"
fi

echo "##### 7f. session bus that answers, in aksara-niri-session"
SESS=$(ls "$INC"/usr/local/bin/aksara-niri-session "$INC"/usr/bin/aksara-niri-session 2>/dev/null | head -n 1)
[ -n "$SESS" ] || stop "aksara-niri-session not found in $INC/usr/local/bin or $INC/usr/bin"
echo "  --- $SESS as it is now (for the record):"
sed 's/^/  | /' "$SESS" | head -40
cp "$SESS" backups/aksara-niri-session.before-0.9.7
cp setup-v06.sh backups/setup-v06.sh.before-0.9.7-session
cat > logs/fix-session.py <<'PYEOF'
import re, subprocess, sys
MARK = "# Aksara OS: one working D-Bus session bus for the whole session"
BLOCK = (
    MARK + " (Flatpak apps,\n"
    "# portals, notifications, tray). Xsession's 75dbus_dbus-launch may leave an address\n"
    "# whose bus is already gone (dbus-launch ties it to an X server this Wayland session\n"
    "# does not have), so check that the bus answers, not only that the variable is set.\n"
    "if [ -z \"${AKSARA_DBUS_STARTED:-}\" ] && command -v dbus-run-session >/dev/null 2>&1; then\n"
    "    if [ -z \"${DBUS_SESSION_BUS_ADDRESS:-}\" ] || ! timeout 3 dbus-send --session --print-reply \\\n"
    "        --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.GetId >/dev/null 2>&1; then\n"
    "        unset DBUS_SESSION_BUS_ADDRESS\n"
    "        export AKSARA_DBUS_STARTED=1\n"
    "        exec dbus-run-session -- \"$0\" \"$@\"\n"
    "    fi\n"
    "fi\n"
)
# the first version (it only looked at whether the variable was set)
OLD = (
    "# Aksara OS: one D-Bus session bus for the whole session (Flatpak apps, portals,\n"
    "# notifications, tray). LightDM starts none for this session, so start it here.\n"
    "if [ -z \"${DBUS_SESSION_BUS_ADDRESS:-}\" ] && command -v dbus-run-session >/dev/null 2>&1; then\n"
    "    exec dbus-run-session -- \"$0\" \"$@\"\n"
    "fi\n"
)
def fix(text, where):
    if MARK in text:
        print("%-50s already set" % where); return text, False
    if OLD in text:
        print("%-50s first version replaced by the bus check" % where)
        return text.replace(OLD, BLOCK), True
    return text, None

path, setup = sys.argv[1], sys.argv[2]
s = open(path, encoding="utf-8").read()
first = s.split("\n", 1)[0]
if not first.startswith("#!") or "python" in first:
    sys.exit("not a shell script: " + first)
s2, changed = fix(s, path)
if changed is None:
    first, rest = s.split("\n", 1)
    s2 = first + "\n" + BLOCK + rest
    print("%-50s bus check added" % path)
open(path, "w", encoding="utf-8").write(s2)
subprocess.run(["sh", "-n", path], check=True)
t = open(setup, encoding="utf-8").read()
t2, changed = fix(t, setup)
if changed is None:
    pat = re.compile(r"(cat > [^\n]*aksara-niri-session[^\n]*<<-?\s*'?\w+'?\n#![^\n]*\n)")
    t2, n = pat.subn(lambda m: m.group(1) + BLOCK, t, count=1)
    print("%-50s %d change(s)%s" % (setup, n, "" if n else " (the session script is not written there; the includes copy is the one in the image)"))
open(setup, "w", encoding="utf-8").write(t2)
PYEOF
python3 logs/fix-session.py "$SESS" setup-v06.sh || stop "could not change $SESS"
bash -n setup-v06.sh || stop "syntax error in setup-v06.sh"

echo "##### 7g. hook 5250: live time zone Asia/Jakarta, session bus tools present"
cat > "$HK/5250-aksara-session.hook.chroot" <<'HOOK'
#!/bin/sh
set -e
command -v dbus-run-session >/dev/null || { echo "session: dbus-run-session missing (package dbus-bin)" >&2; exit 1; }
command -v dbus-daemon >/dev/null || { echo "session: dbus-daemon missing" >&2; exit 1; }
command -v dbus-send >/dev/null || { echo "session: dbus-send missing (package dbus-bin)" >&2; exit 1; }
command -v timeout >/dev/null || { echo "session: timeout missing (coreutils)" >&2; exit 1; }
# live-config only touches the time zone when a timezone= boot parameter is given, so the
# image's own setting is what the live session shows. Calamares sets it on install.
ln -sf /usr/share/zoneinfo/Asia/Jakarta /etc/localtime
echo "Asia/Jakarta" > /etc/timezone
echo "session: dbus-run-session ok, time zone $(cat /etc/timezone)"
HOOK
chmod +x "$HK/5250-aksara-session.hook.chroot"
echo "  wrote $HK/5250-aksara-session.hook.chroot"

echo "##### 7h. Flatpak folders in XDG_DATA_DIRS for the whole Niri session"
cat > logs/fix-flatpak-dirs.py <<'PYEOF'
import subprocess, sys
MARK = "# Aksara OS: Flatpak apps in menus for everything this session starts"
BLOCK = (
    MARK + "\n"
    "# (/etc/profile.d runs for login shells only, and a display manager session is not one)\n"
    "for d in /var/lib/flatpak/exports/share \"$HOME/.local/share/flatpak/exports/share\"; do\n"
    "    case \":${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:\" in\n"
    "        *\":$d:\"*) ;;\n"
    "        *) XDG_DATA_DIRS=\"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:$d\" ;;\n"
    "    esac\n"
    "done\n"
    "export XDG_DATA_DIRS\n"
)
path = sys.argv[1]
s = open(path, encoding="utf-8").read()
if MARK in s:
    print("%-50s already set" % path)
else:
    anchor = 'NIRI="$(command -v niri'
    i = s.find(anchor)
    if i < 0:
        sys.exit("no line starting with " + anchor + " in " + path)
    s = s[:i] + BLOCK + "\n" + s[i:]
    open(path, "w", encoding="utf-8").write(s)
    print("%-50s Flatpak folders added" % path)
subprocess.run(["sh", "-n", path], check=True)
PYEOF
python3 logs/fix-flatpak-dirs.py "$SESS" || stop "could not add the Flatpak folders to $SESS"

echo "##### 7i. aksara-terminal: one kitty process for all terminal windows"
TERM_W=$(ls "$INC"/usr/local/bin/aksara-terminal "$INC"/usr/bin/aksara-terminal 2>/dev/null | head -n 1)
if [ -z "$TERM_W" ]; then
  echo "  note: aksara-terminal not found, skipped"
else
  echo "  --- $TERM_W as it is now (for the record):"
  sed 's/^/  | /' "$TERM_W" | head -30
  cp "$TERM_W" backups/aksara-terminal.before-0.9.7
  cat > logs/fix-terminal.py <<'PYEOF'
import re, subprocess, sys
path = sys.argv[1]
s = open(path, encoding="utf-8").read()
first = s.split("\n", 1)[0]
if "python" in first:
    print("%-50s python script: left as it is" % path); sys.exit(0)
if "--single-instance" in s:
    print("%-50s already set" % path); sys.exit(0)
# add the option to every place that starts kitty itself (exec kitty / kitty "$@" ...)
pat = re.compile(r'(^|[\s;&|(])((?:exec\s+)?(?:/usr/bin/)?kitty)(?=\s|$)', re.M)
def add(m):
    # leave lookups alone: command -v kitty, which kitty, type kitty, pgrep/pkill kitty
    line_start = s.rfind("\n", 0, m.start(2)) + 1
    before = s[line_start:m.start(2)].rstrip()
    if re.search(r"(command\s+-v|which|type|pgrep|pkill|killall|hash)$", before):
        return m.group(0)
    add.count += 1
    return m.group(1) + m.group(2) + " --single-instance"
add.count = 0
s2 = pat.sub(add, s)
n = add.count
if n == 0:
    print("%-50s no kitty start found: left as it is" % path); sys.exit(0)
open(path, "w", encoding="utf-8").write(s2)
subprocess.run(["sh", "-n", path], check=True)
print("%-50s --single-instance added (%d place(s))" % (path, n))
PYEOF
  python3 logs/fix-terminal.py "$TERM_W" || stop "could not change $TERM_W"
  grep -n 'kitty' "$TERM_W" | sed 's/^/  now: /'
fi

echo "##### 7j. hook 5260: services a desktop laptop does not need"
cat > "$HK/5260-aksara-services.hook.chroot" <<'HOOK'
#!/bin/sh
# Off by default (the packages stay; `rc-update add NAME default` brings one back):
#   exim4         mail server (local cron mail still works through the sendmail program)
#   saned         scanner sharing over the network
#   smartmontools disk health daemon
for s in exim4 saned smartmontools; do
  for rl in boot default; do
    if rc-update show "$rl" 2>/dev/null | grep -q "^ *$s |"; then
      rc-update del "$s" "$rl" >/dev/null 2>&1 && echo "services: $s off ($rl)"
    fi
  done
done
echo "services: still on:"
rc-update show default 2>/dev/null | sed 's/^/services:   /'
HOOK
chmod +x "$HK/5260-aksara-services.hook.chroot"
echo "  wrote $HK/5260-aksara-services.hook.chroot"

echo "##### 7e. wallpapers from ~/aksara-wallpapers"
mkdir -p ~/aksara-wallpapers "$INC/usr/share/backgrounds/aksara"
n=0
for f in ~/aksara-wallpapers/*.jpg ~/aksara-wallpapers/*.jpeg ~/aksara-wallpapers/*.png; do
  [ -f "$f" ] || continue
  cp "$f" "$INC/usr/share/backgrounds/aksara/"; n=$((n + 1))
done
echo "copied $n wallpaper(s)"

echo "##### 8. preflight: rootfs checks about /etc/skel against the staged files"
PRE=$(mktemp -d)
cp -a "$INC/." "$PRE/" 2>/dev/null
cp -a "$STAGE/." "$PRE/"
grep '^need ".*etc/skel/\.config' container-build.sh | grep -v 'chroot ' > logs/skel-checks.txt
FAILS=0
need() { if eval "$2" >/dev/null 2>&1; then echo "  OK   $1"; else echo "  FAIL $1"; FAILS=1; fi; }
R=$PRE
. logs/skel-checks.txt
rm -rf "$PRE"
[ "$FAILS" -ne 0 ] && [ -z "$AKSARA_SKIP_PREFLIGHT" ] && stop "a rootfs check would fail after the build (send this screen)"

echo "##### 7k. installer: the first user is an admin (sudo group)"
USERS_CONF=$INC/etc/calamares/modules/users.conf
[ -f "$USERS_CONF" ] || stop "$USERS_CONF not found"
if grep -qE '^\s*-\s*sudo\s*$' "$USERS_CONF"; then
  echo "  users.conf already puts the user in sudo"
else
  # sudoersGroup only writes the sudoers rule; the user must also be in the group
  perl -0pi -e 's/^(defaultGroups:\n)/$1    - sudo\n/m' "$USERS_CONF"
  grep -qE '^\s*-\s*sudo\s*$' "$USERS_CONF" || stop "could not add sudo to defaultGroups in $USERS_CONF"
  echo "  added sudo to defaultGroups"
fi

echo "##### 7l. desktops in 0.98: Niri (the Aksara desktop) and plain i3; XFCE and Cinnamon come with Aksara OS 1"
mkdir -p backups
[ -f config/package-lists/aksara-cinnamon.list.chroot ] && mv config/package-lists/aksara-cinnamon.list.chroot "backups/aksara-cinnamon.list.chroot.$(date +%m%d-%H%M)"
sed -i -E '/^xfce4(-goodies|-terminal|-power-manager)?$/d' config/package-lists/*.list.chroot
# xfce4-goodies brought the image viewer; keep one
grep -qx ristretto config/package-lists/aksara-desktop.list.chroot || echo ristretto >> config/package-lists/aksara-desktop.list.chroot
grep -lE '^(xfce4|cinnamon)$' config/package-lists/*.list.chroot && stop "a package list still installs xfce4 or cinnamon"
cat > $INC/etc/calamares/modules/packagechooser_desktop.conf <<'CHOOSER'
---
# Aksara OS desktop chooser (Calamares packagechooser, instance "desktop").
# Both desktops ship inside the ISO. The aksaradesktop job keeps the chosen one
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
      description: "The Aksara OS desktop: scrolling tiling on Wayland with the Aksara shell (bar, launcher, settings and Edit mode)."
    - id: i3
      name: "i3 (plain)"
      description: "Classic keyboard-driven tiling on X11, light and predictable, without the Aksara look yet. The themed i3, XFCE and Cinnamon come with Aksara OS 1."
CHOOSER
python3 - "$INC/etc/calamares/branding/aksara/show.qml" container-build.sh <<'PYEOF'
import sys
def edit(path, pairs):
    s = open(path, encoding="utf-8").read(); o = s
    for old, new in pairs:
        if new in s and old not in s:
            continue
        if old not in s:
            sys.exit("STOP: text not found in %s: %r" % (path, old[:60]))
        s = s.replace(old, new)
    if s != o:
        open(path, "w", encoding="utf-8").write(s)
    print("  %-50s %s" % (path, "changed" if s != o else "already set"))
edit(sys.argv[1], [("Pick your desktop at login:\\nNiri, i3, or XFCE.",
                    "Niri is the Aksara desktop.\\nPlain i3 is the light X11 choice.")])
edit(sys.argv[2], [
    ("plymouth xfce4 i3 cinnamon lightdm", "plymouth i3 lightdm"),
    ('need "package cinnamon" \'chroot "$R" dpkg-query -W -f="\\${Status}" cinnamon 2>/dev/null | grep -q "install ok installed"\'',
     'need "no XFCE or Cinnamon (they come with Aksara OS 1)" \'! chroot "$R" dpkg-query -W -f="\\${Status}\\n" cinnamon xfce4 2>/dev/null | grep -q "install ok installed"\''),
    ('need "chooser lists four desktops" \'[ "$(grep -c "^    - id:" "$R/etc/calamares/modules/packagechooser_desktop.conf")" -eq 4 ]\'',
     'need "chooser lists two desktops (niri, i3)" \'[ "$(grep -c "^    - id:" "$R/etc/calamares/modules/packagechooser_desktop.conf")" -eq 2 ]\''),
])
PYEOF
[ $? -eq 0 ] || stop "could not update the installer slide or container-build.sh"

echo "##### 7m. niri gets the screen through elogind, not seatd (seatd fought with LightDM's login screen)"
sed -i '/^seatd$/d' config/package-lists/*.list.chroot
cat > $HK/5280-aksara-seat.hook.chroot <<'HOOK'
#!/bin/sh
# Aksara OS: niri asks elogind (libseat's logind backend) for the screen, keyboard and mouse.
# seatd running next to elogind fought over the display once LightDM's login screen had
# used it: niri started but found no screen (ThinkCentre M710q, login through LightDM).
set -e
LIB=$(ls /usr/lib/x86_64-linux-gnu/libseat.so.1* 2>/dev/null | head -n 1)
if [ -z "$LIB" ] || ! grep -q 'org.freedesktop.login1' "$LIB"; then
    echo "seat: KEEPING seatd: libseat has no logind backend ($LIB)"
    exit 0
fi
dpkg-query -W -f='${Status}' elogind 2>/dev/null | grep -q 'install ok' \
    || { echo "seat: elogind is not installed" >&2; exit 1; }
if dpkg-query -W -f='${Status}' seatd 2>/dev/null | grep -q 'install ok'; then
    # nothing else may go with it (niri needs libseat1)
    OTHERS=$(apt-get -s purge seatd 2>/dev/null | sed -n 's/^\(Purg\|Remv\) \([^ ]*\).*/\2/p' | grep -vx seatd || true)
    [ -z "$OTHERS" ] || { echo "seat: removing seatd would also remove: $OTHERS" >&2; exit 1; }
    rc-update del seatd default >/dev/null 2>&1 || true
    apt-get purge -y seatd >/dev/null || { echo "seat: could not remove seatd" >&2; exit 1; }
fi
S=/usr/local/bin/aksara-niri-session
if [ -f "$S" ] && ! grep -q 'LIBSEAT_BACKEND' "$S"; then
    sed -i '0,/^export XDG_SESSION_TYPE=wayland$/s//# Aksara OS: the screen and input devices come from elogind\nexport LIBSEAT_BACKEND="${LIBSEAT_BACKEND:-logind}"\n&/' "$S"
    grep -q 'LIBSEAT_BACKEND' "$S" || { echo "seat: could not set LIBSEAT_BACKEND in $S" >&2; exit 1; }
fi
echo "seat: elogind (logind backend), seatd removed"
HOOK
chmod 755 $HK/5280-aksara-seat.hook.chroot
echo "  wrote $HK/5280-aksara-seat.hook.chroot"

echo "##### 7n. safe mode (i3) in the boot menu, fewer services, SysRq for a frozen screen"
# boot menu: "safe graphics" used nomodeset, which Niri cannot run on; both safe entries start i3
python3 - "$HK/0100-aksara-grub.hook.binary" <<'PYEOF' || stop "could not update the live boot menu"
import sys
p = sys.argv[1]; s = open(p).read()
old = '''menuentry "Aksara OS (Live, safe graphics)" --class aksara {
    $LIN nomodeset
    $INI
}'''
new = '''menuentry "Aksara OS (Live, safe mode: i3)" --class aksara {
    $LIN aksara.session=i3
    $INI
}
menuentry "Aksara OS (Live, safe graphics: i3, nomodeset)" --class aksara {
    $LIN nomodeset aksara.session=i3
    $INI
}'''
if "aksara.session=i3" in s:
    print("  boot menu already has the safe mode entries")
elif old in s:
    open(p, "w").write(s.replace(old, new)); print("  boot menu: safe mode (i3) entries added")
else:
    sys.exit("STOP: safe graphics entry not found in " + p)
PYEOF
# the live autologin follows aksara.session= (niri or i3)
AL=$INC/etc/init.d/aksara-live-autologin
[ -f "$AL" ] || stop "$AL not found"
if ! grep -q 'aksara.session' "$AL"; then
  python3 - "$AL" <<'PYEOF' || stop "could not update $AL"
import sys
p = sys.argv[1]; s = open(p).read()
old = '''	einfo "live autologin enabled for $live_user"'''
new = '''	# safe mode from the boot menu: aksara.session=i3 (written last, so it wins over 99-*)
	session=""
	for arg in $(cat /proc/cmdline); do
		case "$arg" in
			aksara.session=niri|aksara.session=i3) session="${arg#*=}" ;;
		esac
	done
	if [ -n "$session" ]; then
		printf '[Seat:*]\\nuser-session=%s\\nautologin-session=%s\\n' "$session" "$session" \\
			> /etc/lightdm/lightdm.conf.d/99-zz-aksara-live-session.conf
		einfo "live session: $session"
	fi
	einfo "live autologin enabled for $live_user"'''
assert s.count(old) == 1
open(p, "w").write(s.replace(old, new))
PYEOF
  sh -n "$AL" || stop "$AL has a syntax error"
  echo "  live autologin follows aksara.session="
fi
cat > $HK/5290-aksara-trim-services.hook.chroot <<'HOOK'
#!/bin/sh
# Aksara OS: a desktop needs no mobile-modem manager, network service discovery or rsync
# server at boot. SysRq fully on, so Alt+PrtSc+R/E/I/S/U/B always works on a frozen screen.
for s in ModemManager modemmanager avahi-daemon rsync; do
    for lvl in boot default; do
        [ -e "/etc/runlevels/$lvl/$s" ] && rc-update del "$s" "$lvl" >/dev/null 2>&1 && echo "trim: $s off"
    done
done
mkdir -p /etc/sysctl.d
echo 'kernel.sysrq = 1' > /etc/sysctl.d/90-aksara-sysrq.conf
echo "trim: done (SysRq on)"
HOOK
chmod 755 $HK/5290-aksara-trim-services.hook.chroot
echo "  wrote $HK/5290-aksara-trim-services.hook.chroot"

echo "##### 7o. niri waits until the login screen and the boot splash let go of the graphics card"
SESS=$INC/usr/local/bin/aksara-niri-session
[ -f "$SESS" ] || stop "$SESS not found"
if grep -q 'display free after' "$SESS"; then
  echo "  aksara-niri-session already waits for the graphics card"
else
  python3 - "$SESS" <<'PYEOF' || stop "could not update $SESS"
import sys
p = sys.argv[1]; s = open(p).read()
old = '''if [ -z "$DBUS_SESSION_BUS_ADDRESS" ] && command -v dbus-run-session >/dev/null 2>&1; then
  exec dbus-run-session -- "$NIRI" --session
fi
exec "$NIRI" --session
'''
new = '''if [ -z "$DBUS_SESSION_BUS_ADDRESS" ] && command -v dbus-run-session >/dev/null 2>&1; then
  exec dbus-run-session -- "$NIRI" --session
fi

# Aksara OS: on slower computers niri started while LightDM's login screen (Xorg) or the
# boot splash (plymouthd) still held the graphics card. niri then logged
# "error adding device: ... Resource temporarily unavailable", ran on without a screen
# and never tried again (black screen, ThinkCentre M710q). Wait until both are gone
# (10 s at most), and start niri again if it still could not open the card.
LOG="$HOME/.cache/aksara-niri-session.log"
i=0
while [ "$i" -lt 40 ] && { pgrep -x plymouthd >/dev/null 2>&1 || pgrep -x Xorg >/dev/null 2>&1; }; do
    sleep 0.25
    i=$((i + 1))
done
echo "aksara-niri-session: display free after $i checks"

stop_session_children() {
    for p in aksara-bar quickshell waybar aksara-palette; do
        pkill -u "$(id -u)" -x "$p" 2>/dev/null
    done
    pkill -u "$(id -u)" -f 'wl-paste --type' 2>/dev/null
}

tries=0
while :; do
    tries=$((tries + 1))
    before=$(grep -c 'error adding device' "$LOG" 2>/dev/null)
    "$NIRI" --session &
    pid=$!
    sleep 5
    after=$(grep -c 'error adding device' "$LOG" 2>/dev/null)
    if [ "${after:-0}" -gt "${before:-0}" ] && [ "$tries" -lt 3 ] && kill -0 "$pid" 2>/dev/null; then
        echo "aksara-niri-session: niri could not open the graphics card, starting it again (try $tries)"
        kill "$pid" 2>/dev/null
        wait "$pid" 2>/dev/null
        stop_session_children
        sleep 1
        continue
    fi
    wait "$pid"
    exit $?
done
'''
assert s.count(old) == 1, "launch lines not found"
open(p, "w").write(s.replace(old, new))
PYEOF
  sh -n "$SESS" || stop "$SESS has a syntax error"
  echo "  aksara-niri-session waits for the graphics card and retries niri"
fi

echo "##### 7p. Budgie stays as a rescue desktop (installed on purpose, not only as a recommendation)"
rm -f $HK/5285-aksara-no-budgie.hook.chroot
grep -qx budgie-desktop config/package-lists/aksara-desktop.list.chroot \
  || printf '# rescue desktop: log in to Budgie when Niri or its bar has a problem\nbudgie-desktop\n' >> config/package-lists/aksara-desktop.list.chroot
echo "  budgie-desktop is in aksara-desktop.list.chroot"

echo "##### 7q. audio: restart a PipeWire left over from an earlier session (its sockets are gone)"
cat > $INC/usr/local/bin/aksara-audio-start <<'AUDIO'
#!/bin/sh
# Start the PipeWire stack in sessions without systemd user services (idempotent).
# A stack left over from an earlier session (for example Budgie, then log out and log in
# to Niri) can outlive its sockets: elogind empties XDG_RUNTIME_DIR at logout. Then apps
# and the shell find no sound device ("None found"), so stop it and start it again.
[ -n "$XDG_RUNTIME_DIR" ] || exit 0
U=$(id -u)
running() { pgrep -u "$U" -x "$1" >/dev/null 2>&1; }
if running pipewire && [ ! -S "$XDG_RUNTIME_DIR/pipewire-0" ]; then
  pkill -u "$U" -x pipewire-pulse
  pkill -u "$U" -x wireplumber
  pkill -u "$U" -x pipewire
  sleep 0.5
fi
if running pipewire-pulse && [ ! -S "$XDG_RUNTIME_DIR/pulse/native" ]; then
  pkill -u "$U" -x pipewire-pulse
  sleep 0.3
fi
start() {
  command -v "$1" >/dev/null 2>&1 || return 0
  running "$1" && return 0
  setsid -f "$1" >/dev/null 2>&1
  sleep 0.3
}
start pipewire
start wireplumber
start pipewire-pulse
exit 0
AUDIO
chmod 755 $INC/usr/local/bin/aksara-audio-start
sh -n $INC/usr/local/bin/aksara-audio-start || stop "aksara-audio-start has a syntax error"
echo "  aksara-audio-start checks the PipeWire sockets"

echo "##### 9. package check (Debian 13 + backports + non-free-firmware)"
cat config/package-lists/*.list.chroot | sed 's/#.*//' | tr -s ' \t' '\n' | grep -v '^$' | sort -u > logs/all-packages.txt
sudo podman run --rm -v "$DST/logs:/w:Z" docker.io/library/debian:13 bash -c '
sed -i "s/^Components: main\$/Components: main contrib non-free non-free-firmware/" /etc/apt/sources.list.d/debian.sources
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bpo.list
apt-get update -qq >/dev/null 2>&1
while read -r p; do
  c=$(apt-cache policy "$p" 2>/dev/null | sed -n "s/.*Candidate: //p")
  [ -z "$c" ] || [ "$c" = "(none)" ] && echo "MISSING $p"
done < /w/all-packages.txt; echo "check done"' 2>&1 | tee logs/missing-packages.txt
grep -q '^MISSING' logs/missing-packages.txt && stop "packages missing (list above)"

echo "##### 10. build the ISO (25-40 min, the screen stays quiet)"
sudo rm -rf .build chroot binary
systemd-inhibit --what=sleep:idle --why="Aksara OS 0.9 build" \
  bash build.sh > logs/build-$(date +%m%d-%H%M).log 2>&1
LOG="logs/$(ls -t logs | grep '^build-[0-9]' | head -n 1)"
tail -8 "$LOG"
grep -n 'trim:\|seat:\|pakem:\|wallpaper-rule:\|apps:\|flatpak:\|apt-secure:\|session:\|services: [a-z]*\ off\|brand:\|grub: installed\|dm: \|MISSING\|E: \|unmet\|held broken' "$LOG" | tail -12

ls ./*.iso >/dev/null 2>&1 || {
  echo "----- errors in $LOG"
  grep -nE '^E:|^W: |ERROR|FAILED|STOP|MISSING|Unable to locate|unmet|held broken|Err:|Could not|not found' "$LOG" | tail -25
  echo "----- last lines"
  tail -25 "$LOG"
  stop "the ISO was not built: the log is $LOG (the lines above say why)"
}

echo "##### 11. result"
echo "  audio start checks sockets: $(grep -c 'pipewire-0' "$INC/usr/local/bin/aksara-audio-start") (1 = ok)"
if [ -d chroot ]; then echo "  budgie packages: $(sudo chroot chroot dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 2>/dev/null | grep -c '^ii.*budgie') (more than 0 = ok, rescue desktop); sessions: $(ls chroot/usr/share/xsessions chroot/usr/share/wayland-sessions | grep desktop | tr '\n' ' ')"; fi
echo "  niri waits for the graphics card: $(grep -c 'display free after' "$INC/usr/local/bin/aksara-niri-session") (1 = ok)"
echo "  boot menu safe mode (i3): $(grep -c 'aksara.session=i3' "$HK/0100-aksara-grub.hook.binary") (2 = ok)"
if [ -d chroot ]; then
  echo "  seat: seatd $(sudo chroot chroot dpkg-query -W -f='${db:Status-Abbrev}' seatd 2>/dev/null || echo absent) (absent = ok); LIBSEAT_BACKEND lines: $(grep -c LIBSEAT_BACKEND chroot/usr/local/bin/aksara-niri-session) (1 = ok)"
  echo "  desktops: $(sudo chroot chroot dpkg-query -W -f='${Package}=${db:Status-Abbrev} ' i3 ristretto xfce4 cinnamon 2>/dev/null) (i3 and ristretto ii; no xfce4 or cinnamon)"
fi
echo "  installer gives sudo: $(grep -cE '^\s*-\s*sudo\s*$' "$INC/etc/calamares/modules/users.conf") (1 = ok)"
if [ -d chroot ]; then
  C="sudo chroot chroot"
  echo "  pakem: $(cat chroot/etc/skel/.config/quickshell/aksara/VERSION 2>/dev/null)"
  $C dpkg-query -W -f='  ${Status} ${Package}\n' firmware-sof-signed libpam-elogind power-profiles-daemon 2>&1 | sed 's/^dpkg-query: /  /'
  echo "  (power-profiles-daemon should be absent: \"no packages found\" or \"not-installed\")"
  for f in /usr/bin/aksara-volume /usr/bin/aksara-brightness /usr/bin/aksara-power /usr/lib/aksara/aksara-power-admin; do
    [ -x "chroot$f" ] && echo "  OK   $f" || echo "  MISSING $f"
  done
  echo "  volume keys via aksara-volume: $(grep -c 'aksara-volume' chroot/etc/skel/.config/niri/config.kdl) (4 = ok)"
  echo "  still wallpaper: $(grep -c 'place-within-backdrop\|background-color "transparent"' chroot/etc/skel/.config/niri/config.kdl) (2 = ok)"
  $C sh -c 'command -v xwayland-satellite; command -v Xwayland' | sed 's/^/  found: /'
  echo "  Super+D opens the shell launcher: $(grep -c 'Aksara OS: shell launcher first' "chroot${LAUNCHER#$INC}") (1 = ok)"
  echo "  calamares entries hidden: $(sudo grep -l '^NoDisplay=true' chroot/usr/share/applications/*.desktop 2>/dev/null | xargs -r grep -li 'calamares' | wc -l) (1 or more = ok)"
  [ -x chroot/usr/bin/aksara-apps ] && echo "  OK   /usr/bin/aksara-apps" || echo "  MISSING /usr/bin/aksara-apps"
  [ -x chroot/usr/local/bin/aksara-measure-memory ] && echo "  OK   aksara-measure-memory" || echo "  MISSING aksara-measure-memory"
  echo "  bus check in the session script: $(grep -c 'one working D-Bus session bus' "chroot${SESS#$INC}") (1 = ok)"
  echo "  Flatpak folders in the session script: $(grep -c 'Flatpak apps in menus' "chroot${SESS#$INC}") (1 = ok)"
  [ -n "$TERM_W" ] && echo "  kitty --single-instance: $(grep -c 'single-instance' "chroot${TERM_W#$INC}") (1 or more = ok)"
  echo "  time zone: $(cat chroot/etc/timezone)"
  echo "  services on (default runlevel): $(sudo chroot chroot rc-update show default 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
  echo "  os-release: $(grep -h '^PRETTY_NAME=' chroot/usr/lib/os-release)"
  echo "  installer: $(grep -h 'versionedName:' chroot/etc/calamares/branding/aksara/branding.desc | head -1 | sed 's/^ *//')"
  ls chroot/etc/calamares/branding/aksara/logo.png >/dev/null 2>&1 && echo "  OK   installer logo.png" || echo "  MISSING installer logo.png"
  echo "  boot splash logo: $(dims chroot/usr/share/plymouth/themes/aksara-kayon/kayon.png) (319x720 = original kayon)"
  echo "  GRUB theme version: $(grep -c '0.98 (beta)' chroot/boot/grub/themes/aksara/theme.txt) (1 = ok)"
  echo "  security repository: $(sudo sh -c 'cat chroot/etc/apt/sources.list chroot/etc/apt/sources.list.d/*.list 2>/dev/null' | grep -c 'excalibur-security') line(s) (1 or more = ok)"
  echo "  apt files that mention unsigned packages (for the record):"
  sudo grep -rli 'AllowUnauthenticated\|AllowInsecure' chroot/etc/apt 2>/dev/null | sed 's/^/    /'
  echo "  apt as it really behaves (all must be false):"
  sudo chroot chroot apt-config dump 2>/dev/null | grep -i -E 'AllowUnauthenticated|AllowInsecureRepositories|AllowDowngradeToInsecure' | sed 's/^/    /'
  [ -d chroot/var/lib/flatpak/exports/share/applications ] && echo "  OK   Flatpak menu folder" || echo "  MISSING Flatpak menu folder"
  [ -d chroot/var/lib/flatpak/exports/share/icons/hicolor ] && echo "  OK   Flatpak icon folder (hicolor)" || echo "  MISSING Flatpak icon folder (hicolor)"
  [ -x chroot/usr/local/bin/aksara-screenshots ] && echo "  OK   aksara-screenshots" || echo "  MISSING aksara-screenshots"
  echo "  aksara-keys opens the shell guide: $(grep -c 'Aksara OS: shell guide first' "chroot${KEYS#$INC}") (1 = ok)"
fi
ls -l --time-style=full-iso ./*.iso 2>&1 | head -3
