#!/usr/bin/env bash
set -euo pipefail
WS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
OUT="$WS/cache-niri"
mkdir -p "$OUT/lib"

cat > "$OUT/inner.sh" <<'INNER_END'
#!/bin/bash
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive HOME=/root

apt-get update
apt-get install -y --no-install-recommends \
  build-essential clang libclang-dev pkg-config git curl ca-certificates \
  meson ninja-build python3 hwdata \
  libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev \
  libinput-dev libdbus-1-dev libseat-dev libpipewire-0.3-dev \
  libpango1.0-dev libglib2.0-dev libsystemd-dev

git clone --depth 1 --branch 0.2.0 https://gitlab.freedesktop.org/emersion/libdisplay-info.git /src/ldi
meson setup /src/ldi/build /src/ldi --prefix=/usr/local
ninja -C /src/ldi/build install
ldconfig

export PKG_CONFIG_PATH=/usr/local/lib/x86_64-linux-gnu/pkgconfig:/usr/local/lib/pkgconfig

curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
. /root/.cargo/env

TAG=$(curl -fsSL https://api.github.com/repos/YaLTeR/niri/releases/latest \
      | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)
test -n "$TAG"

git clone --depth 1 --branch "$TAG" https://github.com/YaLTeR/niri.git /src/niri
cd /src/niri

cargo build --release --locked --no-default-features --features dbus \
  || cargo build --release --locked

install -m755 target/release/niri /out/niri
cp -a /usr/local/lib/x86_64-linux-gnu/libdisplay-info.so* /out/lib/ 2>/dev/null \
  || cp -a /usr/local/lib/libdisplay-info.so* /out/lib/
echo "$TAG" > /out/niri.version
ldd /out/niri | tee /out/niri.ldd
INNER_END

sudo podman run --rm -v "$OUT:/out:Z" docker.io/library/debian:13 bash /out/inner.sh 2>&1 | tee "$OUT/build-niri.log"
sudo chown -R "${SUDO_USER:-$USER}:${SUDO_USER:-$USER}" "$OUT"

[ -x "$OUT/niri" ] || { echo "GAGAL: lihat $OUT/build-niri.log"; exit 1; }
echo "OK: niri $(cat "$OUT/niri.version") -> $OUT/niri"
