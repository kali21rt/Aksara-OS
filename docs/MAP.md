# Where things are

The OS is the `config/` folder. Every file there is the real thing: open it, change it,
run `bash build.sh`. Nothing writes these files for you, except `build.sh` writing the
version (from `VERSION`) into the six places that show it.

## Top level

| Path | What it is |
|---|---|
| `build.sh` | the one script to run: builds the ISO |
| `container-build.sh` | runs inside Podman (called by `build.sh`): live-build, then more than 100 checks on the result |
| `VERSION` | the version, two lines (`1` and `1 Merbabu`) |
| `config/update.list` | what an installed system gets when it updates to this release |
| `auto/config` | live-build settings: mirrors, bootloaders, boot parameters |
| `config/` | the OS (below) |
| `tools/` | small helpers: `set-version.py`, `release.sh` (publish a release), `all-code.py` (all code in one file to read), the GRUB theme, sounds and logo makers |
| `docs/releases/` | release notes, one file per version |
| `docs/ROADMAP.md` | what comes in the next releases |
| `assets/`, `brand/` | logos |
| `old/` | scripts from before 0.99, not used (see `old/README.md`) |

## Inside `config/`

| Path | What it is |
|---|---|
| `package-lists/*.list.chroot` | the packages in the image, one per line |
| `archives/*.pref.*` | packages kept out (power-profiles-daemon, gnome-shell, other login managers) |
| `hooks/live/NNNN-*.hook.chroot` | scripts run inside the image while it is built, in number order |
| `hooks/live/0100-aksara-grub.hook.binary` | the live boot menu (safe mode entries) |
| `includes.chroot/` | files copied into the image as they are (`includes.chroot/etc/x` becomes `/etc/x`) |

## When something breaks, look here

| Problem | File |
|---|---|
| Niri does not start, black screen | `includes.chroot/usr/local/bin/aksara-niri-session` |
| No sound | `includes.chroot/usr/local/bin/aksara-audio-start` |
| Login screen, default session | `includes.chroot/etc/lightdm/`, hook `5230-aksara-lightdm-default` |
| Live session autologin, safe mode | `includes.chroot/etc/init.d/aksara-live-autologin`, hook `0100-aksara-grub.hook.binary` |
| Installer steps and look | `includes.chroot/etc/calamares/` (`modules/`, `branding/aksara/`) |
| What the installer does after copying | `includes.chroot/usr/local/sbin/aksara-post-install`, `aksara-apply-desktop` |
| Desktop chooser (Niri, i3) | `includes.chroot/etc/calamares/modules/packagechooser_desktop.conf`, `includes.chroot/usr/local/lib/calamares/modules/aksaradesktop/` |
| Services on at boot | hooks `5260-aksara-services`, `5290-aksara-trim-services` |
| Full RAM: close the biggest app (earlyoom) | `includes.chroot/etc/init.d/aksara-earlyoom`, hook `5297` |
| Firefox memory settings | `includes.chroot/etc/firefox-esr/aksara-memory.js` |
| Swap in RAM (zram) | `includes.chroot/etc/init.d/aksara-zram`, `includes.chroot/etc/sysctl.d/90-aksara-zram.conf`, hook `5295` |
| Floating windows, minimize | `includes.chroot/usr/local/bin/aksara-windows`, `includes.chroot/etc/skel/.config/niri/aksara/windows.kdl` |
| Screen, keyboard and mouse for niri (elogind) | hook `5280-aksara-seat` |
| Flatpak apps and icons in the launcher | hook `5270-aksara-flatpak-dirs`, the Flatpak lines in `aksara-niri-session` |
| i3 look and floating windows | `includes.chroot/etc/skel/.config/{i3,picom,rofi,i3status}/`, `includes.chroot/usr/local/bin/aksara-i3-compositor`, `aksara-i3-theme` (wallpaper and colors from the niri palette), `aksara-wallpaper-picker` (Super+W) |
| X11 apps on niri | hook `5240-aksara-apps`, `package-lists/aksara-x11.list.chroot` |
| apt signature checks | hook `9990-aksara-apt-secure` |
| Updates on installed systems | `includes.chroot/usr/local/sbin/aksara-system-update`, `config/update.list`; `aksara update` runs it |
| Fix the usual problems | `includes.chroot/usr/local/bin/aksara-doctor` (`aksara doctor`) |
| Drivers and firmware | `includes.chroot/usr/local/bin/aksara-drivers` (`aksara drivers`) |
| Battery charge limit | `includes.chroot/usr/local/bin/aksara-battery`, `includes.chroot/etc/init.d/aksara-battery`, hook `5298` |
| Snapshots before updates | `includes.chroot/usr/local/sbin/aksara-snapshot` (Timeshift) |
| Windows in the boot menu | `includes.chroot/etc/default/grub.d/aksara-os-prober.cfg` |
| Bug report file | `includes.chroot/usr/local/bin/aksara-report` (`aksara report`) |
| "New version" notification | `includes.chroot/usr/local/bin/aksara-update-notify` |
| Version shown somewhere is wrong | `VERSION`, then `python3 tools/set-version.py` |
| Boot splash | `includes.chroot/usr/share/plymouth/themes/aksara-kayon/`, hook `0900-plymouth` |
| GRUB look | `includes.chroot/boot/grub/themes/aksara/`, made by `tools/make-grub-theme.py` |
| Wallpapers that come with the OS | `includes.chroot/usr/share/backgrounds/aksara/` (add a photo there) |
| What a new user gets in their home | `includes.chroot/etc/skel/`, plus pakem's files (below) |

## The desktop (pakem) is not in this repository

pakem (bar, launcher, settings, Edit mode, niri config) has its own repository and
comes in as a tarball (`aksara-niri-X.tar.gz`). `build.sh` unpacks it and hook
`5200-aksara-pakem` installs it last. Its version and checksum are at the top of
`build.sh`. Two lines are still added to pakem's niri config by `build.sh` (the audio
start and the windows include); they move into pakem with its next release.

## Things `build.sh` makes on every build (not in git)

`cache-niri/`, `cache-pakem/`, `cache-xwls/` (built once, reused), `pakem/`, `logs/`,
`config/includes.chroot/usr/local/bin/{niri,matugen,xwayland-satellite,aksara-measure-memory}`,
`config/includes.chroot/etc/aksara-build-id`.
