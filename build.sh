#!/bin/bash
# build.sh: build the Aksara OS ISO. This is the one script to run.
#
#   cd ~/aksara-os-0.9 && git pull && bash build.sh
#   bash build.sh path/to/aksara-niri-0.9.10.tar.gz     (pakem tarball somewhere else)
#
# The OS itself is the config/ folder: every script, hook and setting is a plain file
# there (docs/MAP.md says which file does what). This script changes none of them.
# It only adds what is built or comes from elsewhere, checks, and runs live-build:
#   1. version     VERSION -> os-release, installer, boot menu, ISO name (tools/set-version.py)
#   2. pakem       the desktop: unpack the tarball, build its Rust tools (cached), stage it
#   3. niri        niri from source (cached in cache-niri/)
#   4. X11 apps    xwayland-satellite: Debian package if new enough, else built (cached)
#   5. checks      /etc/skel checks, every package exists, Devuan security repository,
#                  the update file for installed systems (config/update.list)
#   6. build       live-build in Podman (container-build.sh, 25-40 min), checks inside
#   7. result
# Stops with "STOP:" on a problem; the terminal stays open.
set -uo pipefail
set +H
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" || exit 1
WS=$PWD

# ---------------------------------------------------------------- settings
PAKEM_VERSION=0.9.21
PAKEM_MD5=76ce01e52d7f9285502b9565a91e583a
NIRI_VERSION=v26.04          # niri release built from source
MATUGEN_VERSION=4.1.0
LAVAT_TAG=v3.0.0             # lavat, built from source (github.com/AngelJumbo/lavat)
LAVAT_COMMIT=b354ec8c4091e5eed28fd0757ea665132c210546
LAVAT_SHA256="9cf75260043cb6dc2c62c84b185e7fcb33fb3fa2c38ad1ecfa7cc051368d3363  lavat.c
0ebef83bf8acfacea1cfc8ed78886eb46bd28f915e1217c07577bf08801a95b8  termbox.h
9617bfdb09129fa71bce8b10fba99fe7985a132f58a6345b1df95e0984971dae  LICENSE"
TARBALL=${1:-$HOME/Downloads/aksara-niri-$PAKEM_VERSION.tar.gz}

INC=config/includes.chroot
STAGE=$INC/usr/share/aksara-pakem/root      # pakem's files; hook 5200 installs them last
IMG=docker.io/library/debian:13
STAMP=$(date +%m%d-%H%M)
VER=$(sed -n 1p VERSION)
VERL=$(sed -n 2p VERSION)
stop() { echo "STOP: $*"; exit 1; }
step() { echo; echo "##### $*"; }
mkdir -p logs

[ -f "$TARBALL" ] || stop "pakem tarball not found: $TARBALL"
[ "$(md5sum < "$TARBALL" | cut -d' ' -f1)" = "$PAKEM_MD5" ] || stop "pakem tarball checksum differs (want $PAKEM_MD5 for $PAKEM_VERSION)"
command -v podman >/dev/null || stop "podman is not installed"
sudo -v || stop "sudo password not accepted"
( while true; do sudo -n true; sleep 50; done ) & KEEP=$!
trap 'kill $KEEP 2>/dev/null' EXIT

# runs a script file in a fresh Debian 13 container: in_debian SCRIPT LOG [podman options]
in_debian() {
  local script=$1 log=$2; shift 2
  sudo podman run --rm -e HOST_UID="$(id -u)" -v "$WS/logs:/l:Z" "$@" "$IMG" bash "/l/$(basename "$script")" > "$log" 2>&1
}

step "1. version: Aksara OS $VERL"
python3 tools/set-version.py || stop "the version was not written everywhere (list above)"
echo "aksara-os $VERL | build $(date '+%F %T %z') | pakem $PAKEM_VERSION | niri $NIRI_VERSION" > "$INC/etc/aksara-build-id"

step "2. pakem $PAKEM_VERSION (the desktop)"
rm -rf pakem && mkdir -p pakem && tar xzf "$TARBALL" -C pakem || stop "could not unpack $TARBALL"
P=$WS/pakem/aksara-niri
[ "$(cat "$P/skel/.config/quickshell/aksara/VERSION" 2>/dev/null)" = "$PAKEM_VERSION" ] || stop "the tarball is not pakem $PAKEM_VERSION"
# Rust tools (aksara-palette, aksara-displays) and matugen: built once, again only when
# pakem's Cargo.lock changes
LOCK=$(md5sum < "$P/Cargo.lock" | cut -d' ' -f1)
if [ -x cache-pakem/bin/aksara-palette ] && [ -x cache-pakem/bin/matugen ] \
   && { [ ! -f cache-pakem/Cargo.lock.md5 ] || [ "$(cat cache-pakem/Cargo.lock.md5)" = "$LOCK" ]; }; then
  echo "  Rust tools: reusing cache-pakem/bin"
else
  echo "  Rust tools: building in Debian 13 (10-20 min, once)"
  mkdir -p cache-pakem
  cat > logs/pakem-inner.sh <<INNER
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq cargo rustc build-essential pkg-config ca-certificates git curl >/dev/null
build_all() { cd /src && bash scripts/build.sh && cargo install matugen --version $MATUGEN_VERSION --locked --root /out/matugen; }
if ! build_all; then
  echo "== Debian's Rust was not enough, using rustup stable"
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  . "\$HOME/.cargo/env"
  build_all
fi
mkdir -p /out/bin
cp /src/target/release/aksara-palette /out/bin/
[ -x /src/target/release/aksara-displays ] && cp /src/target/release/aksara-displays /out/bin/
cp /out/matugen/bin/matugen /out/bin/
chown -R "\$HOST_UID:\$HOST_UID" /src/target /out
INNER
  in_debian logs/pakem-inner.sh logs/pakem-build.log -v "$P:/src:Z" -v "$WS/cache-pakem:/out:Z"
  [ -x cache-pakem/bin/aksara-palette ] && [ -x cache-pakem/bin/matugen ] \
    || { tail -30 logs/pakem-build.log; stop "pakem's Rust tools were not built (log: logs/pakem-build.log)"; }
fi
echo "$LOCK" > cache-pakem/Cargo.lock.md5
rm -rf "$INC/usr/share/aksara-pakem"
bash "$P/scripts/install-skel.sh" "$STAGE" "$WS/cache-pakem/bin" > logs/pakem-stage.log 2>&1 \
  || { tail -20 logs/pakem-stage.log; stop "pakem's install-skel.sh failed"; }
bash "$P/scripts/check-skel.sh" "$STAGE" >> logs/pakem-stage.log 2>&1 \
  || { tail -20 logs/pakem-stage.log; stop "pakem's check-skel.sh failed"; }
install -D -m755 cache-pakem/bin/matugen "$INC/usr/local/bin/matugen"
install -D -m755 "$P/scripts/measure-memory.sh" "$INC/usr/local/bin/aksara-measure-memory"
# Two lines the OS needs in pakem's niri config: pakem has them since 0.9.12, so these
# only act on an older tarball.
NCFG=$STAGE/etc/skel/.config/niri/config.kdl
grep -q 'spawn-at-startup "aksara-audio-start"' "$NCFG" \
  || perl -0pi -e 's/^(spawn-at-startup "aksara-bar"\n)/$1spawn-at-startup "aksara-audio-start"\n/m' "$NCFG"
grep -q 'include "aksara/windows.kdl"' "$NCFG" \
  || printf '\n// Aksara OS: hide and bring back windows (aksara-windows)\ninclude "aksara/windows.kdl"\n' >> "$NCFG"
grep -q 'spawn-at-startup "aksara-audio-start"' "$NCFG" || stop "could not add the audio start to pakem's niri config"
grep -q 'include "aksara/windows.kdl"' "$NCFG" || stop "could not add the windows include to pakem's niri config"
grep -rq 'lxpolkit\|polkit-gnome' "$STAGE/etc/skel/.config/niri/" && stop "pakem's niri config starts a second polkit agent"
echo "  staged pakem $PAKEM_VERSION ($(ls cache-pakem/bin | tr '\n' ' '))"

step "3. niri $NIRI_VERSION"
if [ -x cache-niri/niri ] && [ "$(cat cache-niri/niri.version 2>/dev/null)" = "$NIRI_VERSION" ]; then
  echo "  reusing cache-niri/niri"
else
  echo "  building niri $NIRI_VERSION in Debian 13 (15-30 min, once)"
  mkdir -p cache-niri/lib
  cat > logs/niri-inner.sh <<INNER
#!/bin/bash
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive HOME=/root
apt-get update
apt-get install -y --no-install-recommends build-essential clang libclang-dev pkg-config git curl \
  ca-certificates meson ninja-build python3 hwdata libudev-dev libgbm-dev libxkbcommon-dev \
  libegl1-mesa-dev libwayland-dev libinput-dev libdbus-1-dev libseat-dev libpipewire-0.3-dev \
  libpango1.0-dev libglib2.0-dev libsystemd-dev
git clone --depth 1 --branch 0.2.0 https://gitlab.freedesktop.org/emersion/libdisplay-info.git /src/ldi
meson setup /src/ldi/build /src/ldi --prefix=/usr/local
ninja -C /src/ldi/build install
ldconfig
export PKG_CONFIG_PATH=/usr/local/lib/x86_64-linux-gnu/pkgconfig:/usr/local/lib/pkgconfig
curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
. /root/.cargo/env
git clone --depth 1 --branch $NIRI_VERSION https://github.com/YaLTeR/niri.git /src/niri
cd /src/niri
cargo build --release --locked --no-default-features --features dbus || cargo build --release --locked
install -m755 target/release/niri /out/niri
cp -a /usr/local/lib/x86_64-linux-gnu/libdisplay-info.so* /out/lib/ 2>/dev/null || cp -a /usr/local/lib/libdisplay-info.so* /out/lib/
echo $NIRI_VERSION > /out/niri.version
chown -R "\$HOST_UID:\$HOST_UID" /out
INNER
  in_debian logs/niri-inner.sh logs/niri-build.log -v "$WS/cache-niri:/out:Z"
  [ -x cache-niri/niri ] || { tail -30 logs/niri-build.log; stop "niri was not built (log: logs/niri-build.log)"; }
fi
install -D -m755 cache-niri/niri "$INC/usr/local/bin/niri"
mkdir -p "$INC/usr/lib/x86_64-linux-gnu" && cp -a cache-niri/lib/. "$INC/usr/lib/x86_64-linux-gnu/"

# lavat, the terminal lava lamp (MIT; its bundled termbox.h is MIT too). Not in Devuan;
# pakem's aksara-lavat colors it. Pinned commit, every source file checked, built once.
if [ -x cache-lavat/lavat ] && [ "$(cat cache-lavat/lavat.commit 2>/dev/null)" = "$LAVAT_COMMIT" ]; then
  echo "  reusing cache-lavat/lavat ($LAVAT_TAG)"
else
  echo "  building lavat $LAVAT_TAG in Debian 13 (1 min, once)"
  rm -rf cache-lavat && mkdir -p cache-lavat
  cat > logs/lavat-inner.sh <<INNER
#!/bin/bash
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends build-essential git ca-certificates
git clone --depth 1 --branch $LAVAT_TAG https://github.com/AngelJumbo/lavat.git /src/lavat
cd /src/lavat
[ "\$(git rev-parse HEAD)" = "$LAVAT_COMMIT" ]
sha256sum -c - <<SUMS
$LAVAT_SHA256
SUMS
gcc -O2 -Wall -o lavat lavat.c
install -m755 lavat /out/lavat
install -m644 LICENSE /out/LICENSE
awk '{print} /\*\//{exit}' termbox.h > /out/LICENSE.termbox
echo $LAVAT_COMMIT > /out/lavat.commit
chown -R "\$HOST_UID:\$HOST_UID" /out
INNER
  in_debian logs/lavat-inner.sh logs/lavat-build.log -v "$WS/cache-lavat:/out:Z"
  [ -x cache-lavat/lavat ] || { tail -30 logs/lavat-build.log; stop "lavat was not built (log: logs/lavat-build.log)"; }
fi
install -D -m755 cache-lavat/lavat "$INC/usr/local/bin/lavat"
install -D -m644 cache-lavat/LICENSE "$INC/usr/share/doc/lavat/LICENSE"
install -D -m644 cache-lavat/LICENSE.termbox "$INC/usr/share/doc/lavat/LICENSE.termbox"

step "4. X11 apps: xwayland-satellite"
cat > logs/xwls-check.sh <<'INNER'
#!/bin/bash
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bpo.list
apt-get update -qq >/dev/null 2>&1
c=$(apt-cache policy xwayland-satellite 2>/dev/null | sed -n "s/.*Candidate: //p")
if [ -n "$c" ] && [ "$c" != "(none)" ] && dpkg --compare-versions "$c" ge 0.7; then echo "XWLS_PKG yes $c"; else echo "XWLS_PKG no ${c:-none}"; fi
INNER
in_debian logs/xwls-check.sh logs/xwls-check.txt
X11_LIST=config/package-lists/aksara-x11.list.chroot
if grep -q '^XWLS_PKG yes' logs/xwls-check.txt; then
  grep -qx xwayland-satellite "$X11_LIST" || echo xwayland-satellite >> "$X11_LIST"
  rm -f "$INC/usr/local/bin/xwayland-satellite"
  echo "  Debian package: $(grep '^XWLS_PKG' logs/xwls-check.txt | cut -d' ' -f3)"
else
  sed -i '/^xwayland-satellite$/d' "$X11_LIST"
  if [ ! -x cache-xwls/bin/xwayland-satellite ]; then
    echo "  Debian has no xwayland-satellite >= 0.7: building the latest release (once)"
    mkdir -p cache-xwls
    cat > logs/xwls-inner.sh <<'INNER'
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq cargo rustc git pkg-config clang libclang-dev libxcb1-dev libxcb-cursor-dev ca-certificates curl >/dev/null
URL=https://github.com/Supreeeme/xwayland-satellite
TAG=$(git ls-remote --tags "$URL" | sed -n 's#.*refs/tags/\(v[0-9][0-9.]*\)$#\1#p' | sort -V | tail -n 1)
[ -n "$TAG" ] || { echo "no release tag found"; exit 1; }
build() { cargo install --git "$URL" --tag "$TAG" --locked --root /out; }
if ! build; then curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal; . "$HOME/.cargo/env"; build; fi
echo "$TAG" > /out/VERSION
chown -R "$HOST_UID:$HOST_UID" /out
INNER
    in_debian logs/xwls-inner.sh logs/xwls-build.log -v "$WS/cache-xwls:/out:Z"
    [ -x cache-xwls/bin/xwayland-satellite ] || { tail -25 logs/xwls-build.log; stop "xwayland-satellite was not built (log: logs/xwls-build.log)"; }
  fi
  install -D -m755 cache-xwls/bin/xwayland-satellite "$INC/usr/local/bin/xwayland-satellite"
  echo "  built: xwayland-satellite $(cat cache-xwls/VERSION 2>/dev/null)"
fi

step "5. checks before the long build"
# the /etc/skel checks of container-build.sh, run now on config/ plus pakem's files
PRE=$(mktemp -d)
cp -a "$INC/." "$PRE/" && cp -a "$STAGE/." "$PRE/"
FAILS=0
need() { if eval "$2" >/dev/null 2>&1; then echo "  OK   $1"; else echo "  FAIL $1"; FAILS=1; fi; }
R=$PRE
eval "$(grep '^need ".*etc/skel/\.config' container-build.sh | grep -v 'chroot ')"
rm -rf "$PRE"
[ "$FAILS" -eq 0 ] || stop "a check would fail after the build (lines with FAIL above)"
# every package in the lists exists (Debian 13 with backports and non-free firmware)
cat config/package-lists/*.list.chroot | sed 's/#.*//' | tr -s ' \t' '\n' | grep -v '^$' | sort -u > logs/all-packages.txt
cat > logs/pkg-check.sh <<'INNER'
#!/bin/bash
sed -i "s/^Components: main\$/Components: main contrib non-free non-free-firmware/" /etc/apt/sources.list.d/debian.sources
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bpo.list
apt-get update -qq >/dev/null 2>&1
while read -r p; do
  c=$(apt-cache policy "$p" 2>/dev/null | sed -n "s/.*Candidate: //p")
  { [ -z "$c" ] || [ "$c" = "(none)" ]; } && echo "MISSING $p"
done < /l/all-packages.txt
echo "check done"
INNER
in_debian logs/pkg-check.sh logs/missing-packages.txt
grep -q '^check done' logs/missing-packages.txt || { cat logs/missing-packages.txt; stop "the package check did not run"; }
grep '^MISSING' logs/missing-packages.txt && stop "packages above are not in Debian 13"
echo "  OK   all $(wc -l < logs/all-packages.txt) packages exist"
for suite in excalibur-security excalibur-updates; do
  curl -sfI "http://pkgmaster.devuan.org/merged/dists/$suite/InRelease" >/dev/null || stop "$suite not found on the Devuan mirror"
done
echo "  OK   Devuan security and updates repositories"

# the release file for installed systems (aksara-system-update), from config/update.list
python3 "$INC/usr/local/sbin/aksara-system-update" bundle . logs/aksara-system-update.tar.gz \
  || stop "config/update.list names a file or hook that is not there"
tar tzf logs/aksara-system-update.tar.gz | grep -q "aksara-pakem/root/etc/skel/.config/quickshell/aksara/VERSION" \
  || stop "the update file lacks the Niri desktop tree (pakem): 0.98 computers would keep the old desktop"
echo "  OK   update file for installed systems, with the Niri desktop $PAKEM_VERSION ($(du -h logs/aksara-system-update.tar.gz | cut -f1))"

step "6. build the ISO (25-40 min, the screen stays quiet)"
rm -f ./*.iso ./*.iso.sha256 ./aksara-system-update.tar.gz*
sudo rm -rf .build chroot binary
INHIBIT=""
# keep the laptop awake during the build (Fedora host); skipped where it cannot run
systemd-inhibit --what=idle true >/dev/null 2>&1 && INHIBIT="systemd-inhibit --what=sleep:idle --why=Aksara-OS-build"
$INHIBIT sudo podman run --rm --privileged -v "$WS:/work:Z" -w /work "$IMG" bash /work/container-build.sh \
  > "logs/podman-$STAMP.log" 2>&1
rc=$?
sudo chown -R "$(id -u):$(id -g)" "$WS"
LOG=$(ls -t logs/build-*.log 2>/dev/null | head -n 1)
[ -n "$LOG" ] || LOG=logs/podman-$STAMP.log

step "7. result"
if [ "$rc" -ne 0 ] || ! ls ./*.iso >/dev/null 2>&1; then
  echo "----- problems in $LOG"
  grep -nE '^E:|FAILED|MISSING|STOP|Unable to locate|unmet|held broken|Err:|BUILD FAILED' "$LOG" | tail -25
  echo "----- last lines"
  tail -15 "$LOG"
  stop "the ISO was not built (exit $rc). Send the lines above, or the log: $LOG"
fi
grep -E '(zram|trim|seat|pakem|apps|flatpak|apt-secure|session|brand): ' "$LOG" | tail -14 | sed 's/^/  /'
echo "  checks: $(grep -c '^  OK ' "$LOG") OK, $(grep -cE '^  (FAILED|MISSING)' "$LOG") failed"
mv logs/aksara-system-update.tar.gz logs/aksara-system-update.tar.gz.sha256 .
ls -lh --time-style='+%F %T' ./*.iso ./*.iso.sha256 ./aksara-system-update.tar.gz*
cat "$INC/etc/aksara-build-id"
echo "Done: Aksara OS $VERL. On the booted system, compare with: cat /etc/aksara-build-id"
