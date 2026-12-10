# Aksara OS 1 Merbabu: status (10 December 2026)

Send this file at the start of a new chat to continue. Release: early 2027, the date is the
maintainer's to set. Work branch: `dev-0.99`; `main` holds 0.98 and changes only through
`tools/release.sh`.

## Done (in code, on dev-0.99)
- One build entry point (`build.sh`), all config in `config/`; old scripts in `old/`. File map: `docs/MAP.md`.
- Version from `VERSION` (`1` / `1 Merbabu`), stamped by `tools/set-version.py`.
- Four desktops from the boot menu and the installer: Niri (pakem 0.9.13), i3, XFCE (rescue), Cinnamon.
- Updater `aksara-system-update` (stable and beta channels, rollback, offline file), `aksara update`,
  daily update notification, Timeshift snapshot before updates.
- Nala, zram, earlyoom, Firefox memory settings, `aksara report`, `doctor`, `drivers`, `battery limit`,
  os-prober (Windows in GRUB).
- Release notes `docs/releases/1.md`, README, `tools/release.sh`.

## Open, to test
- ThinkCentre (0.98 installed): update with `aksara-system-update.tar.gz` (README, "Updating from 0.98"),
  then a fresh install from the ISO. Measure CPU with pakem 0.9.13.
- ThinkPad live USB: does each boot menu desktop now start the right session (fix 5bca782)?
  Touchpad dead and Niri unusable there: needs the `aksara report` file from XFCE.
- Flatpak apps without icons (Discord, Steam, Chrome, Vesktop, Sober): output of the diagnostic still needed.

## Open, to build
- **i3 with eww** (replaces i3bar, i3status and the GTK picker). Test package `aksara-i3-eww.tar.gz`
  (out of the repo for now): eww bar, quick settings, calendar, mode hints, OSD, carousel wallpaper
  picker with color preview, drop-down terminal, marks. Logic tested with a fake i3; the look was
  never seen. eww pinned to commit 48f5aa8b (master, 17 Jul 2026), built in Debian 13.
  After the maintainer approves the look: add eww to `build.sh` (cache like niri), packages
  (libdbusmenu-gtk3-4, gammastep), skel, `container-build.sh` checks, `config/update.list`.
- **Desktop files for 0.98 users**: pakem's `aksara-update` needs a git repository that does not exist.
  Asked the dotfiles chat for `aksara-update apply --from DIR`; then ship the pakem tree in the
  system update and run it per user.
- From the dotfiles chat (pakem): window buttons setting (none / close / minimize, maximize, close).

## Ideas decided, not written yet
- Philosophy (proposal, not final): "Pakemnya ada, dalangnya kamu": readable (Aksara), balanced (Kayon),
  good defaults but the user decides (pakem), sturdy on old computers (mountain names).
- Mascot **dr. Laras**: adult (~24) sinden-inspired system doctor; quiet kuudere who secretly
  "causes bugs" (jokes only, never real). Black shoulder-length long bob, side bangs, gold Kayon
  hairpin, optional gold inner color; thin matte black half-rim glasses; warm tan skin, dark brown
  half-lidded eyes; white doctor coat lined with batik kawung, dark brown kebaya-cut top, gold selendang
  as a scarf, stethoscope with a small gong. Palette: #d8a657, #17130f, #241d17, #ece0d0, #a9c98f.
  Drawn by a human artist (commissioned, sketch first).
