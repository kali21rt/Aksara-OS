#!/usr/bin/env bash
set -euo pipefail
WS="$HOME/aksara-os"
C="$WS/config/includes.chroot/etc/calamares"
mkdir -p "$C/modules" "$C/branding/aksara" \
         "$WS/config/package-lists" "$WS/config/hooks/normal" \
         "$WS/config/includes.chroot_before_packages/etc/apt/preferences.d"

# ============ 1. DAFTAR PAKET ============
# kpmcore tidak perlu ditulis: libkpmcore12 ikut tertarik sebagai dependensi calamares
cat > "$WS/config/package-lists/calamares.list.chroot" <<'EOF'
calamares
# partisi & filesystem
parted
gdisk
dosfstools
mtools
e2fsprogs
btrfs-progs
xfsprogs
ntfs-3g
cryptsetup
lvm2
rsync
squashfs-tools
# bootloader (BIOS + UEFI)
grub-common
grub2-common
grub-pc-bin
grub-efi-amd64-bin
efibootmgr
os-prober
initramfs-tools
# locale, keyboard, zona waktu
locales
tzdata
keyboard-configuration
console-setup
# GUI Calamares (Qt5 + slideshow QML) & polkit agent untuk sesi live
libqt5svg5
qtwayland5
qml-module-qtquick2
qml-module-qtquick-controls2
qml-module-qtquick-layouts
qml-module-qtquick-window2
policykit-1-gnome
xdg-utils
EOF

# pin dipasang SEBELUM paket diinstal
cat > "$WS/config/includes.chroot_before_packages/etc/apt/preferences.d/00-aksara-pins" <<'EOF'
Package: systemd-sysv
Pin: release *
Pin-Priority: -1

Package: libpam-systemd
Pin: release *
Pin-Priority: -1

Package: calamares-settings-debian
Pin: release *
Pin-Priority: -1
EOF
rm -f "$WS/config/includes.chroot/etc/apt/preferences.d/00-no-systemd"   # file lama yang tidak efektif

# ============ 3a. settings.conf ============
cat > "$C/settings.conf" <<'EOF'
---
modules-search: [ local ]

instances:
  - id: cleanup
    module: shellprocess
    config: shellprocess_cleanup.conf

sequence:
  - show:
      - welcome
      - locale
      - keyboard
      - partition
      - users
      - summary
  - exec:
      - partition
      - mount
      - unpackfs
      - machineid
      - fstab
      - locale
      - keyboard
      - localecfg
      - users
      - displaymanager
      - networkcfg
      - hwclock
      - shellprocess@cleanup
      - initramfscfg
      - initramfs
      - grubcfg
      - bootloader
      - umount
  - show:
      - finished

branding: aksara
prompt-install: false
dont-chroot: false
oem-setup: false
disable-cancel: false
disable-cancel-during-exec: true
quit-at-end: false
EOF

# ============ 3b. branding ============
cat > "$C/branding/aksara/branding.desc" <<'EOF'
---
componentName: aksara

strings:
    productName:         Aksara OS
    shortProductName:    Aksara
    version:             1.0
    shortVersion:        1.0
    versionedName:       Aksara OS 1.0
    shortVersionedName:  Aksara 1.0
    bootloaderEntryName: Aksara OS
    productUrl:          https://example.org/aksara-os
    supportUrl:          https://example.org/aksara-os/support
    knownIssuesUrl:      https://example.org/aksara-os/issues
    releaseNotesUrl:     https://example.org/aksara-os/release-notes

welcomeStyleCalamares: true
welcomeExpandingLogo: true
windowExpanding: normal
windowSize: 900px,560px
windowPlacement: center

images:
    productLogo:    "logo.svg"
    productIcon:    "logo.svg"
    productWelcome: "welcome.svg"

slideshow: "show.qml"
slideshowAPI: 2

style:
    sidebarBackground:    "#2b1a0e"
    sidebarText:          "#d6be50"
    sidebarTextSelect:    "#823a12"
    sidebarTextHighlight: "#d6761e"
EOF

cat > "$C/branding/aksara/logo.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 160">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#d6be50"/>
      <stop offset=".55" stop-color="#d6761e"/>
      <stop offset="1" stop-color="#823a12"/>
    </linearGradient>
  </defs>
  <path d="M64 6 L116 110 Q116 150 64 154 Q12 150 12 110 Z" fill="url(#g)"/>
  <rect x="61" y="40" width="6" height="114" fill="#2b1a0e"/>
</svg>
EOF
cp "$C/branding/aksara/logo.svg" "$C/branding/aksara/welcome.svg"

cat > "$C/branding/aksara/show.qml" <<'EOF'
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation

    Timer {
        interval: 8000
        running: true
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    Slide {
        Rectangle { anchors.fill: parent; color: "#2b1a0e" }
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            color: "#d6be50"; font.pixelSize: 26
            text: "Selamat datang di Aksara OS\nCepat, ringan, tanpa systemd."
        }
    }
    Slide {
        Rectangle { anchors.fill: parent; color: "#2b1a0e" }
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            color: "#d6761e"; font.pixelSize: 26
            text: "Pilih desktopmu saat login:\nNiri, i3wm, atau Cinnamon."
        }
    }
}
EOF

# ============ konfigurasi modul ============
cat > "$C/modules/welcome.conf" <<'EOF'
---
showSupportUrl: true
showKnownIssuesUrl: false
showReleaseNotesUrl: false
requirements:
    requiredStorage: 10.0
    requiredRam: 1.0
    internetCheckUrl: http://example.org
    check:
        - storage
        - ram
        - root
    required:
        - storage
        - ram
        - root
EOF

cat > "$C/modules/partition.conf" <<'EOF'
---
efiSystemPartition: "/boot/efi"
efiSystemPartitionSize: 300M
userSwapChoices: [ none, small, suspend, file ]
initialPartitioningChoice: erase
initialSwapChoice: none
defaultFileSystemType: "ext4"
availableFileSystemTypes: [ "ext4", "btrfs", "xfs" ]
alwaysShowPartitionLabels: true
EOF

cat > "$C/modules/unpackfs.conf" <<'EOF'
---
unpack:
    - source: "/run/live/medium/live/filesystem.squashfs"
      sourcefs: "squashfs"
      destination: ""
EOF

cat > "$C/modules/users.conf" <<'EOF'
---
defaultGroups:
    - users
    - cdrom
    - audio
    - video
    - plugdev
    - netdev
    - dip
    - scanner
    - lpadmin
sudoersGroup: sudo
setRootPassword: false
doAutologin: false
userShell: /bin/bash
EOF

cat > "$C/modules/displaymanager.conf" <<'EOF'
---
displaymanagers:
    - lightdm
basicSetup: false
sysconfigSetup: false
EOF

# non-systemd: jangan pakai systemd-machine-id-setup
cat > "$C/modules/machineid.conf" <<'EOF'
---
systemd: false
dbus: true
symlink: true
EOF

cat > "$C/modules/hostname.conf" <<'EOF'
---
location: EtcFile
writeHostsFile: true
EOF

cat > "$C/modules/bootloader.conf" <<'EOF'
---
efiBootLoader: "grub"
kernel: "/vmlinuz-linux"
img: "/initramfs-linux.img"
timeout: "5"
grubInstall: "grub-install"
grubMkconfig: "grub-mkconfig"
grubCfg: "/boot/grub/grub.cfg"
grubProbe: "grub-probe"
efiBootloaderId: "AksaraOS"
installEFIFallback: true
EOF

cat > "$C/modules/grubcfg.conf" <<'EOF'
---
overwrite: false
kernel_params: [ "quiet" ]
defaults:
    GRUB_TIMEOUT: 5
    GRUB_DEFAULT: "saved"
    GRUB_SAVEDEFAULT: true
    GRUB_DISABLE_SUBMENU: true
    GRUB_DISABLE_RECOVERY: true
EOF

# default Calamares memakai "systemctl reboot" -> ganti
cat > "$C/modules/finished.conf" <<'EOF'
---
restartNowEnabled: true
restartNowChecked: false
restartNowCommand: "reboot"
notifyOnFinished: false
EOF

# berjalan di dalam chroot sistem target
cat > "$C/modules/shellprocess_cleanup.conf" <<'EOF'
---
dontChroot: false
timeout: 600
script:
    - "rm -f /usr/local/bin/aksara-installer /usr/share/applications/aksara-installer.desktop"
    - "DEBIAN_FRONTEND=noninteractive apt-get purge -y live-boot live-boot-initramfs-tools live-config live-config-sysvinit || true"
    - "DEBIAN_FRONTEND=noninteractive apt-get purge -y calamares || true"
    - "for s in dbus elogind NetworkManager lightdm; do rc-update add $s default >/dev/null 2>&1 || update-rc.d $s defaults >/dev/null 2>&1 || true; done"
EOF

# ============ 4. HOOK CHROOT ============
cat > "$WS/config/hooks/normal/0400-calamares.hook.chroot" <<'EOF'
#!/bin/sh
set -e

# --- pastikan config kita yang aktif, bukan bawaan Debian ---
if ! grep -q '^branding: aksara' /etc/calamares/settings.conf; then
  echo "ERROR: /etc/calamares/settings.conf bukan milik Aksara OS" >&2
  exit 1
fi

# --- Calamares mencari branding di /usr/share; symlink dari /etc ---
mkdir -p /usr/share/calamares/branding
ln -sfn /etc/calamares/branding/aksara /usr/share/calamares/branding/aksara

# --- wrapper peluncur: root lewat sudo (user live punya sudo NOPASSWD) ---
cat > /usr/local/bin/aksara-installer <<'W'
#!/bin/sh
# Jalankan installer Aksara OS dari sesi live (OpenRC + elogind, tanpa systemd)
if [ "$(id -u)" -ne 0 ]; then
  exec sudo -E calamares "$@"
fi
exec calamares "$@"
W
chmod +x /usr/local/bin/aksara-installer

mkdir -p /usr/share/icons/hicolor/scalable/apps
cp /etc/calamares/branding/aksara/logo.svg /usr/share/icons/hicolor/scalable/apps/aksara-installer.svg

cat > /usr/share/applications/aksara-installer.desktop <<'D'
[Desktop Entry]
Type=Application
Name=Pasang Aksara OS
Name[en]=Install Aksara OS
Comment=Pasang Aksara OS ke disk
Exec=aksara-installer
Icon=aksara-installer
Terminal=false
Categories=System;
D

# --- layanan yang dibutuhkan Calamares/kpmcore/polkit di sesi live ---
for s in dbus elogind NetworkManager lightdm; do
  rc-update add "$s" default >/dev/null 2>&1 || update-rc.d "$s" defaults >/dev/null 2>&1 || true
done

# --- cek modul openrc bawaan Calamares (hanya info di log build) ---
ls /usr/lib/*/calamares/modules 2>/dev/null | grep -i services || echo "info: tidak ada modul services-*, pakai shellprocess"
exit 0
EOF
chmod +x "$WS/config/hooks/normal/0400-calamares.hook.chroot"

echo "Selesai. Build ulang: sudo podman run ... (atau jalankan lagi skrip build sebelumnya)"
