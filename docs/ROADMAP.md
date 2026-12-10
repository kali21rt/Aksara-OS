# What comes next

Aksara OS has one big release every six months to a year. Between them, fixes and
smaller features reach installed systems through `aksara update`.

## Aksara OS 1.1 (through aksara update)

- Indonesian: the installer and Aksara's own tools in Bahasa Indonesia
- Community themes: colors, wallpaper and bar style in one file, shared on Discord and
  installed with `aksara theme install`
- A welcome screen on i3, XFCE and Cinnamon (wallpaper, how to update, where to get help)
- The nearest Devuan mirror, for faster downloads
- `aksara gaming on`: GameMode and MangoHud, the CPU at full speed while a game runs
- Phone link (KDE Connect): send files, see phone notifications, use the phone as a remote
- Javanese script keyboard (fcitx5): type aksara Jawa anywhere
- Moving from Windows: take wallpapers, fonts and browser bookmarks from the Windows
  partition at the first login
- Community hardware list: `aksara report --share` sends the hardware (nothing personal,
  only when you agree), and the README lists the computers known to work
- The ISO built by GitHub Actions on every release tag, so anyone can check it comes from
  this repository
- Two ISOs: Lite (Niri only) and Full (all four desktops)
- A beta update channel: testers run `aksara-system-update --channel beta` to get an
  update before everyone else

## Aksara OS 2

- Snapshots in the boot menu: start the system as it was before an update (needs btrfs as
  the installer's default file system)
- An Aksara package repository: niri, pakem and Aksara's tools as .deb packages, so every
  part updates through `aksara update`
- An app store in the pakem style, for Flatpak and apt apps in one place
- An ARM version, for Raspberry Pi, Orange Pi and similar boards
