#!/bin/bash
# container-build.sh: ISO build + verification (run by build.sh inside a Debian 13 container)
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

# DNS: the container gets the host's name servers. On 9 Dec they stopped answering
# mid-build ("wget: unable to resolve host address" for every package) while the host
# itself still resolved. Keep the host's first server, add two public ones behind it
# as fallbacks, and wait for names to resolve before each long step.
{ grep -m1 '^nameserver' /etc/resolv.conf 2>/dev/null
  echo "nameserver 1.1.1.1"; echo "nameserver 8.8.8.8"
  echo "options timeout:2 attempts:3"; } > /tmp/resolv.conf && cat /tmp/resolv.conf > /etc/resolv.conf
echo "dns: $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | tr '\n' ' ')"
wait_dns() {
  local i
  for i in $(seq 1 12); do
    getent hosts pkgmaster.devuan.org >/dev/null && getent hosts deb.debian.org >/dev/null && return 0
    echo "dns: names do not resolve yet, waiting ($i/12)"; sleep 10
  done
  return 1
}
wait_dns || die "no DNS in the container: pkgmaster.devuan.org does not resolve (check the internet connection)"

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

# lb build, once more from clean when it failed on the network (a download or a name
# that did not resolve); any other failure stops at once
for try in 1 2; do
  lb clean --purge || true
  rm -rf /work/.build /work/chroot /work/binary       # no stale stages
  lb config --debootstrap-options "--variant=minbase" || die "lb config"
  MARK=$(wc -l < "$LOG")
  lb build && break
  NET=$(tail -n +"$MARK" "$LOG" | grep -cE "unable to resolve host|Couldn't download|Failed to fetch|Temporary failure resolving|Could not resolve")
  if [ "$try" -eq 1 ] && [ "$NET" -gt 0 ]; then
    echo; echo "== lb build failed on the network ($NET lines); waiting 60 s and building again from clean =="
    sleep 60
    wait_dns || die "no DNS in the container: pkgmaster.devuan.org does not resolve (check the internet connection)"
    continue
  fi
  die "lb build (look for 'E:' or 'Unable to locate package' in the log)"
done

# ---------------------------------------------------------------- verification
echo; echo "== VERIFICATION =="
R=/work/chroot
MODE=niri
VER=$(sed -n 1p /work/VERSION)
VERL=$(sed -n 2p /work/VERSION)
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
need "build hooks ran (VERSION_ID $VER in os-release)" "grep -q '^VERSION_ID=\"$VER\"' $R/etc/os-release"
need "os-release parses cleanly" "[ -z \"\$(chroot $R sh -c '. /etc/os-release' 2>&1)\" ]"
need "os-release ID=aksara" "chroot $R sh -c '. /etc/os-release; test \"\$ID\" = aksara'"
need "branding: Aksara OS $VERL" "grep -qF 'Aksara OS $VERL' $R/etc/calamares/branding/aksara/branding.desc"
need "branding: welcomeStyleCalamares=true" "grep -q 'welcomeStyleCalamares: true' $R/etc/calamares/branding/aksara/branding.desc"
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
         plymouth i3 xfce4 cinnamon lightdm calamares python3-pil; do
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
need "lavat alias in /etc/bash.bashrc only (not in skel) and in fish" "grep -q 'alias lavat=aksara-lavat' $R/etc/bash.bashrc && ! grep -q 'alias lavat' $R/etc/skel/.bashrc && grep -q 'alias lavat aksara-lavat' $R/etc/fish/conf.d/aksara.fish"
need "lavat built from source, with its licenses" "chroot $R /usr/local/bin/lavat -h >/dev/null && test -s $R/usr/share/doc/lavat/LICENSE && test -s $R/usr/share/doc/lavat/LICENSE.termbox"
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

# --- POLISH CHECKS (polish-v06) ---
echo "-- polish checks --"
need "XFCE session present" '[ -f "$R/usr/share/xsessions/xfce.desktop" ]'
need "Cinnamon session present" '[ -f "$R/usr/share/xsessions/cinnamon.desktop" ]'
need "nala installed, aksara uses it, nala fetch blocked" 'chroot "$R" dpkg-query -W -f="\${Status}" nala 2>/dev/null | grep -q "install ok installed" && grep -q have_nala "$R/usr/local/bin/aksara" && grep -q "fetch)" "$R/usr/local/bin/nala"'
need "aksara-system-update installed (updates for installed systems)" '[ -x "$R/usr/local/sbin/aksara-system-update" ] && chroot "$R" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" /usr/local/sbin/aksara-system-update'
need "aksara update runs the system updater" 'grep -q "aksara-system-update apply" "$R/usr/local/bin/aksara"'
need "aksara report installed" '[ -x "$R/usr/local/bin/aksara-report" ] && grep -q "aksara-report" "$R/usr/local/bin/aksara" && sh -n "$R/usr/local/bin/aksara-report"'
need "aksara doctor, drivers, battery, snapshot" 'for t in doctor drivers battery; do sh -n "$R/usr/local/bin/aksara-$t" || exit 1; done && sh -n "$R/usr/local/sbin/aksara-snapshot" && grep -q "doctor)" "$R/usr/local/bin/aksara"'
need "aksara switch (menu, root helper, sudo rule 0440, valid)" 'sh -n "$R/usr/local/bin/aksara-switch" && sh -n "$R/usr/local/sbin/aksara-session-switch" && [ "$(stat -c %a "$R/etc/sudoers.d/aksara-switch")" = 440 ] && chroot "$R" visudo -c -f /etc/sudoers.d/aksara-switch >/dev/null && grep -q "switch)" "$R/usr/local/bin/aksara"'
need "installer: pick one or more desktops" 'grep -q "^mode: required-multiple" "$R/etc/calamares/modules/packagechooser_desktop.conf"'
need "snapshot before every aksara update (Timeshift installed)" 'chroot "$R" dpkg-query -W -f="\${Status}" timeshift 2>/dev/null | grep -q "install ok installed" && grep -q "aksara-snapshot auto" "$R/usr/local/bin/aksara"'
need "battery limit service at boot" '[ -L "$R/etc/runlevels/default/aksara-battery" ]'
need "Windows and other systems in the installed boot menu (os-prober)" 'grep -q "GRUB_DISABLE_OS_PROBER=false" "$R/etc/default/grub.d/aksara-os-prober.cfg" && chroot "$R" dpkg-query -W -f="\${Status}" os-prober 2>/dev/null | grep -q "install ok installed"'
need "update notification starts with niri, i3, XFCE and Cinnamon" 'grep -q aksara-update-notify "$R/usr/local/bin/aksara-niri-session" && grep -q aksara-update-notify "$R/etc/skel/.config/i3/config" && [ -f "$R/etc/xdg/autostart/aksara-update-notify.desktop" ]'
need "i3: floating by default, minimize to the scratchpad" 'grep -q "^for_window \[all\] floating enable" "$R/etc/skel/.config/i3/config" && grep -q "move scratchpad" "$R/etc/skel/.config/i3/config"'
need "i3: picom installed with the Aksara config" 'chroot "$R" dpkg-query -W -f="\${Status}" picom 2>/dev/null | grep -q "install ok installed" && grep -q "^animations" "$R/etc/skel/.config/picom/picom.conf" && [ -x "$R/usr/local/bin/aksara-i3-compositor" ]'
need "i3: the config is valid (i3 -C)" 'chroot "$R" i3 -C -c /etc/skel/.config/i3/config'
need "i3: wallpaper and colors follow the Aksara palette" '[ -x "$R/usr/local/bin/aksara-i3-theme" ] && grep -q "include ~/.config/i3/aksara-colors.conf" "$R/etc/skel/.config/i3/config" && [ -f "$R/etc/skel/.config/i3/aksara-colors.conf" ]'
need "i3: wallpaper picker with pictures (GTK)" '[ -x "$R/usr/local/bin/aksara-wallpaper-picker" ] && chroot "$R" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" /usr/local/bin/aksara-wallpaper-picker && chroot "$R" python3 -c "import gi; gi.require_version(\"Gtk\", \"3.0\"); gi.require_version(\"GdkPixbuf\", \"2.0\"); from gi.repository import Gtk, GdkPixbuf"'
need "i3: rofi and i3status themed" '[ -f "$R/etc/skel/.config/rofi/aksara.rasi" ] && [ -f "$R/etc/skel/.config/i3status/config" ]'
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
need "chooser lists four desktops (niri, i3, xfce, cinnamon)" '[ "$(grep -c "^    - id:" "$R/etc/calamares/modules/packagechooser_desktop.conf")" -eq 4 ]'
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
need "boot menu desktop pick also goes into lightdm.conf (read last by LightDM)" 'grep -q "conf=/etc/lightdm/lightdm.conf" "$R/etc/init.d/aksara-live-autologin" && sh -n "$R/etc/init.d/aksara-live-autologin"'
need "a session file for every boot menu desktop" 'for s in xsessions/i3 xsessions/xfce xsessions/cinnamon wayland-sessions/niri; do [ -f "$R/usr/share/$s.desktop" ] || exit 1; done'
need "no autologin baked into the image (live only)" '! ls "$R"/etc/lightdm/lightdm.conf.d/*autologin* 2>/dev/null | grep -q . && ! grep -qE "^autologin-user=" "$R/etc/lightdm/lightdm.conf" 2>/dev/null'
# --- END POLISH CHECKS ---

echo "-- 0.98/0.99 checks (each was a real bug or a new part) --"
need "installer: first user is in the sudo group" 'grep -qE "^\s*-\s*sudo\s*$" "$R/etc/calamares/modules/users.conf"'
need "installed systems drop the live session (post-install)" 'grep -q "aksara-live-autologin" "$R/usr/local/sbin/aksara-post-install" && sh -n "$R/usr/local/sbin/aksara-post-install"'
need "seatd absent, niri uses elogind" '! chroot "$R" dpkg-query -W -f="\${Status}" seatd 2>/dev/null | grep -q "install ok installed" && grep -q LIBSEAT_BACKEND "$R/usr/local/bin/aksara-niri-session"'
need "niri waits for the graphics card" 'grep -q "display free after" "$R/usr/local/bin/aksara-niri-session"'
need "audio start checks the PipeWire sockets" 'grep -q "pipewire-0" "$R/usr/local/bin/aksara-audio-start"'
need "Budgie absent (XFCE is the rescue desktop)" '! chroot "$R" dpkg-query -W -f="\${Status}" budgie-desktop budgie-core 2>/dev/null | grep -q "install ok installed"'
need "installer keeps XFCE whatever desktop is chosen" '! grep -q "purge_set \$XFCE_PKGS" "$R/usr/local/sbin/aksara-apply-desktop"'
need "power-profiles-daemon absent" '! chroot "$R" dpkg-query -W -f="\${Status}" power-profiles-daemon 2>/dev/null | grep -q "install ok installed"'
need "zram swap on at boot" '[ -L "$R/etc/runlevels/boot/aksara-zram" ] && [ -f "$R/etc/sysctl.d/90-aksara-zram.conf" ]'
need "earlyoom at boot (aksara-earlyoom, not the Debian script)" '[ -L "$R/etc/runlevels/default/aksara-earlyoom" ] && [ ! -e "$R/etc/runlevels/default/earlyoom" ] && [ -x "$R/usr/bin/earlyoom" ]'
need "Firefox memory settings, site isolation untouched" 'grep -q "dom.ipc.processCount" "$R/etc/firefox-esr/aksara-memory.js" && ! grep -qi "^pref(\"fission" "$R/etc/firefox-esr/aksara-memory.js"'
need "trim: two text consoles (F1, F2)" '[ "$(grep -cE "^[1-6]:[0-9]+:respawn:.*getty" "$R/etc/inittab")" -eq 2 ]'
need "trim: modemmanager removed" '! chroot "$R" dpkg-query -W -f="\${Status}" modemmanager 2>/dev/null | grep -q "install ok installed"'
need "SysRq on" 'grep -q "kernel.sysrq = 1" "$R/etc/sysctl.d/90-aksara-sysrq.conf"'
need "aksara-windows installed" 'chroot "$R" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" /usr/local/bin/aksara-windows && [ -x "$R/usr/local/bin/aksara-windows" ]'
need "niri stays tiling (no floating window rule, no float keys)" '! grep -q "open-floating\|toggle-window-floating\|aksara-windows\" \"toggle" "$R/etc/skel/.config/niri/aksara/windows.kdl"'
need "niri config includes aksara/windows.kdl once" '[ "$(grep -c "include \"aksara/windows.kdl\"" "$R/etc/skel/.config/niri/config.kdl")" -eq 1 ] && [ -f "$R/etc/skel/.config/niri/aksara/windows.kdl" ]'
need "niri windows.kdl does not force client title bars (pakem 0.9.19)" '! grep -q "^prefer-no-csd false" "$R/etc/skel/.config/niri/aksara/windows.kdl"'
need "niri config starts the audio" 'grep -q "spawn-at-startup \"aksara-audio-start\"" "$R/etc/skel/.config/niri/config.kdl"'
need "~/Pictures/Wallpapers for new users" '[ -d "$R/etc/skel/Pictures/Wallpapers" ]'
need "Flatpak menu and icon folders" '[ -d "$R/var/lib/flatpak/exports/share/applications" ] && [ -d "$R/var/lib/flatpak/exports/share/icons/hicolor" ]'
need "X11 apps: xwayland-satellite and Xwayland" 'chroot "$R" sh -c "command -v xwayland-satellite && command -v Xwayland" >/dev/null'
need "apt checks signatures (all false)" '! chroot "$R" apt-config dump 2>/dev/null | grep -iE "AllowUnauthenticated|AllowInsecureRepositories|AllowDowngradeToInsecure" | grep -qi "true"'
need "Devuan security repository" 'cat "$R"/etc/apt/sources.list "$R"/etc/apt/sources.list.d/*.list 2>/dev/null | grep -q excalibur-security'
case "$BL" in
  *grub*) need "boot menu: Niri, i3, XFCE, Cinnamon and safe graphics" 'g=/work/binary/boot/grub/grub.cfg; grep -q "aksara.session=xfce" $g && grep -q "aksara.session=cinnamon" $g && grep -q "nomodeset aksara.session=i3" $g && grep -q "Aksara OS: Niri" $g' ;;
esac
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
