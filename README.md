
<p align="center">
  <img src="assets/plymouth/kayon.png" alt="Aksara OS logo" height="160">
</p>

<h1 align="center">Aksara OS</h1>

<p align="center">
  A light, systemd-free Linux desktop that is ready to use from the first login:
  a hobby distribution made by one person.
</p>

> **Aksara OS 1 Merbabu**, the first full release. It works well on the machines it was
> tested on; it is still made by one person, so please report what you find (see
> [Reporting a bug](#reporting-a-bug)). Fixes now reach installed systems through
> `aksara update`, without a new ISO.

![Aksara OS desktop](docs/screenshots/01-desktop.png)

## What it is

- Based on **Devuan 6 Excalibur** (Debian 13 without systemd), with **OpenRC**.
- Four desktops to choose from in the installer: **Niri** with **pakem**, Aksara's own
  desktop shell made with Quickshell (bar, quick settings, launcher, Edit mode with desktop
  widgets, music player with lyrics, lock screen, settings app); **i3** with floating,
  animated windows in the same look; **XFCE**; and **Cinnamon**.
- Colors follow the wallpaper (matugen), calm and never vibrant. The default wallpapers are
  my own photos.
- Flatpak with Flathub for newer apps; apt with Devuan's security updates for the base system.
- Installer: Calamares, from the live session.

### Why Niri (and i3)

I want Aksara OS to be light and easy, and to show that you can use a tiling desktop with
good dotfiles without setting everything up yourself first. Niri gets a complete desktop
out of the box: a bar, quick settings, a launcher, a settings app for screens, network,
sound and accounts, and an Edit mode to change the look without touching a config file.
For older computers there is i3 (X11): its windows float and animate like on a modern
desktop, and it takes the wallpaper and the colors you picked in Niri. XFCE and Cinnamon
are there for anyone who prefers a classic desktop with a panel and a start menu.

To be honest, it is not as light as it could be yet, because the shell is written in QML
(Quickshell). Making it lighter is an ongoing goal.

## Screenshots

Taken on a ThinkCentre M710q (Intel Core i3-7100) with Aksara OS 0.98.

| | |
|---|---|
| ![Launcher](docs/screenshots/02-launcher.png)<br>Launcher (Super+Space) | ![Edit mode](docs/screenshots/06-edit.png)<br>Edit mode: look, bar and desktop widgets |
| ![Quick settings](docs/screenshots/03-quick-control.png)<br>Quick settings: controls, volume per app, background apps | ![Quick settings, home](docs/screenshots/04-quick-home.png)<br>Quick settings: home |
| ![Calendar](docs/screenshots/05-calendar.png)<br>Calendar with pasaran and weton, and the weather | ![Wallpaper picker](docs/screenshots/07-picker.png)<br>Wallpaper picker |
| ![Music window](docs/screenshots/08-music.png)<br>Music window with lyrics (blurred here), sound and info | ![Music card](docs/screenshots/09-music-card.png)<br>Now playing |
| ![Workspaces](docs/screenshots/10-overview.png)<br>Workspaces overview (Super+Tab) | ![Aksara Settings](docs/screenshots/11-settings.png)<br>Aksara Settings |
| ![Power menu](docs/screenshots/12-power.png)<br>Power menu | ![Terminal](docs/screenshots/13-terminal.png)<br>Terminal with the Javanese greeting and the `aksara` command |

## Features

### The desktop (Niri with pakem)

- **Bar** in three separate choices: style (band, taskbar, dual), position (top, bottom,
  left, right) and shape (flat, curved frame, island). Workspace numbers in Javanese script;
  hovering one shows that workspace's windows.
- **Quick settings**: Wi-Fi, Bluetooth, do not disturb, night light, focus timer, volume and
  brightness, power mode, volume per app, notifications grouped by app, apps running in the
  background (with an X to end them), and a Monitor tab for processor, graphics, memory and
  disk.
- **Launcher** (Super+Space) for apps, sums (`12*3`) and emoji (`:smile`); clipboard history
  with images (Super+V); screenshots, screen recording and a color picker (Super+Shift+S).
- **Edit mode** (Super+E or a right click on the desktop): wallpaper, colors, font, motion,
  batik patterns, the bar, and desktop widgets: clock in seven styles, Javanese calendar
  (pasaran, weton), music, lyrics, system monitor, battery, weather, photo frame, to-do,
  network speed and app shortcuts. Undo and redo, guides, snapping and saved layouts.
- **Music**: a now-playing card with sound bars, a big music window with lyrics (from a
  `.lrc` file, or online only if you turn it on), and a ten-band equalizer with presets.
- **Aksara Settings** (Super+Comma): account (photo, name, password, other people on the
  computer), date and time, displays and night light, network, Bluetooth, sound, keyboard,
  mouse and touchpad, and system (power, updates, Copy info for bug reports).
- **Colors from the wallpaper** for the shell, window borders, the terminal, GTK apps and
  Thunar. Calm, never vibrant.
- **Lock screen** with your photo and the song that plays, and an unlock animation that
  opens like the *kelir* of a wayang show. The first start plays a short kayon opening with
  a gamelan phrase, then a keyboard guide.
- **Laptop care**: the screen locks before sleep, battery notices (and sleep at 3 %), a
  notice when the disk is almost full, flash drives open when plugged in, and Power saver,
  Balanced or Performance without a password.
- **Windows**: Super+X hides a window (minimize) and Super+Shift+X brings it back;
  `aksara-windows float` lets windows float freely with title bars, `aksara-windows tile`
  goes back to Niri's scrolling layout.
- **Light mode** turns off blur, sound bars and batik to use less memory.
- **The bar always exists**: if the shell fails, a simple Waybar bar takes over with a
  button to try again.

### The other desktops

- **i3**: every window floats; drag it by the title bar or with Super, resize with Super and
  the right mouse button, Super+T puts one in the tiling layout. Rounded corners, soft
  shadows and open, close and move animations (picom). Super+X hides a window and
  Super+Shift+X brings it back, Super+Tab switches windows, Super+W picks a wallpaper. The
  wallpaper and the colors are the ones you picked in Niri.
- **XFCE**: the classic light desktop. It is always kept at the login screen, whatever you
  installed, as a rescue.
- **Cinnamon**: a full desktop with a bottom panel and a start menu, close to Windows.

### The system

- **Devuan 6 Excalibur** with **OpenRC**: no systemd. Security and point updates from
  Devuan; a notice on the bar when updates are ready.
- **`aksara update` updates everything**: Devuan packages (through Nala), Aksara's own
  system files when a new release is out, and the desktop files in your home. Every file it
  replaces is backed up first; `sudo aksara-system-update rollback` puts them back. A
  notification tells you once a day when a new Aksara OS is out. Testers can follow beta
  versions too: `sudo aksara-system-update channel beta`. Before each update a
  snapshot of the system is made (Timeshift, your home is left out); `aksara snapshot
  restore` undoes a bad update.
- **Made for small computers**: swap in RAM (zram), and when the memory is nearly full the
  biggest app is closed instead of the screen freezing (earlyoom). Firefox is set to use
  less memory; its security settings are untouched. Unneeded services are off.
- **Flatpak with Flathub** for newer apps, shown in the launcher like any other app.
- **`aksara` command**: `aksara search`, `aksara install`, `aksara remove`, `aksara update`
  for apt and Flathub in one place; `aksara history` shows package changes and undoes one;
  `aksara report` writes a bug report file; `aksara doctor` checks and fixes the usual
  problems (sound, swap, network, unfinished installs, crashed services); `aksara drivers`
  installs the driver or firmware your hardware still needs (NVIDIA, Broadcom, AMD...);
  `aksara battery limit 80` keeps a laptop battery from charging past 80 %.
- **Calamares installer** from the live session, with a choice of Niri, i3, XFCE or
  Cinnamon.
- **Dual boot**: Windows and other systems on the computer appear in the boot menu.
- **A rescue desktop**: XFCE is always there at the login screen, whatever desktop you
  installed, for the rare day when Niri or its fallback bar has a problem.
- The kayon on the boot menu, the boot splash and the installer; a Javanese greeting with
  the pasaran day when you open a terminal.
- Nothing goes to the internet unless you turn it on (weather, online lyrics).

### Keys to start with

| Key | What it does |
|---|---|
| Super+Return | terminal |
| Super+Space | launcher |
| Super+E | Edit mode |
| Super+Comma | Aksara Settings |
| Super+Slash | keyboard guide (all shortcuts) |
| Super+Alt+L | lock the screen |
| Super+Q | close the window |
| Super+X / Super+Shift+X | hide a window / bring it back |

## Download

Download `aksara-os-1-amd64.iso` and `aksara-os-1-amd64.iso.sha256` from the
[Releases page](https://github.com/kali21rt/Aksara-OS/releases).

Check the download (Linux), from the folder with both files:

```sh
sha256sum -c aksara-os-1-amd64.iso.sha256
```

It must print `aksara-os-1-amd64.iso: OK`.

## Trying and installing

1. Write the ISO to a USB stick (4 GB or more) with Ventoy, Fedora Media Writer,
   balenaEtcher or Rufus (DD mode). This erases the stick.
2. Boot from the stick. If it does not start, try turning Secure Boot off (it has not been
   tested with Secure Boot yet).
3. Pick a desktop in the boot menu: **Aksara OS: Niri**, **i3**, **XFCE** or **Cinnamon**.
   If the screen stays black, open **More options** and choose **Safe graphics**.
4. The live desktop starts. Look around; nothing is written to your disk.
5. To install, click **Install Aksara OS** (on the bar, or in the app menu) and follow the
   installer.

## Updating from 0.98

0.98 has no updater yet, so it needs one manual step. Download
`aksara-system-update.tar.gz` and its `.sha256` from the release, then in that folder:

```sh
mkdir -p /tmp/au && tar xzf aksara-system-update.tar.gz -C /tmp/au && sudo python3 /tmp/au/aksara-system-update/root/usr/local/sbin/aksara-system-update apply --file aksara-system-update.tar.gz
```

Restart the computer when it is done. From then on, `aksara update` is enough. XFCE,
Cinnamon and the new i3 look come with a fresh install.

> **The installer can erase your disk.** Back up your files first, and read each page of
> the installer before you continue.

## Requirements

- A 64-bit (x86_64) computer, UEFI or legacy BIOS
- 4 GB of RAM or more (the live session keeps everything you download in RAM)
- At least 10 GB of disk space to install (20 GB or more is comfortable)
- A graphics card with OpenGL support (Niri needs it)

## Known issues in Aksara OS 1

- Tested only on a ThinkPad L14 Gen 2 (Intel 11th gen), a ThinkCentre M710q (Intel 7th gen)
  and in QEMU so far.
- Secure Boot has not been tested.
- The niri binary and the desktop shell's programs are not updated by `aksara update` yet;
  their new versions come with a new ISO.
- If Niri or its bar ever fails, log out, pick **XFCE** in the session menu of the login
  screen (top corner), and log in: XFCE is kept as a rescue, so you can still use the
  computer and send a bug report.
- If the screen stays black on start, choose **More options > Safe graphics** in the boot
  menu or log in to XFCE, and please open an issue with your graphics card.

## Reporting a bug

Open an [issue](https://github.com/kali21rt/Aksara-OS/issues) and include:

- your computer model,
- the file from `aksara report` (it collects the versions, hardware and logs, and hides
  addresses, passwords and Wi-Fi names),
- what you did, what you expected, and what happened (a photo or screenshot helps;
  `aksara-screenshots` takes a set of them for you).

In the desktop, **Settings > System > Copy info** copies the versions and the session
details for the report.

## How it is made

It all started in mid-August, when I had just started learning Linux. I was amazed by
people who dared to build a Linux distribution from scratch. Building things is what I love
most: taking them apart, putting them back together, and learning how they work.

That is what got me moving. My first question was how to even start: learn first, or just
try? I chose to just try. I used an AI (Gemini) to help, and it was hard: I started with
Linux From Scratch and errors showed up everywhere. I learned from that and moved to Void
Linux as the base. The distribution worked and everything was ready, but the project
stalled and I stopped.

A few months later I got motivated again, and I started rebuilding the OS from the ground up
on Devuan, because it fits what I want. Why not Arch? Because of trauma :( Problem after
problem with it almost made me feel I had wasted my money on a laptop that had become
useless, and I did not dare to touch it for three weeks. This time I worked with Claude. I
learned from my mistakes once more, and the biggest one was about ideas and concept: I had
ideas, but they were flat, and there was no concept at all. All I cared about was finishing
fast. So I started building a concept first: a few main desktops and a complete desktop
setup out of the box, instead of a bare window manager.

The concept and the ideas kept growing, and that ambition had a price: my grades dropped,
I stayed up late, I rarely played games anymore, and hunting down an error in every word
and line of code was frustrating. But it has paid off with the result of these months of
hard work. I did all of this on my own (with the help of AI, of course). Still, to be
honest, I envy the independent distributions with big teams, contributors and friends.
Here, it is just me and Claude, building and running all of it.

**On the use of AI:** much of the code was written with the help of Claude. I decide what
goes in, test every ISO by hand in QEMU and on a real laptop, and fix what breaks. The ISO
is built with live-build inside a Podman container on a Fedora machine. If something looks
wrong to you, please open an issue: that is exactly the help this project needs, and
contributors are very welcome.

This is a hobby project, so there is no fixed schedule for when I update or write things;
it depends on time and mood :)

Thank you for reading all of this, and for trying an OS I made. Sorry for the bugs that are
still there: this is a step on the way to the full version. I hope you enjoy it. And once
more (yes, once more), thank you very much :)

## Building it yourself

On a Linux machine with Podman, and the pakem tarball named at the top of `build.sh`:

```bash
git clone https://github.com/kali21rt/Aksara-OS && cd Aksara-OS && bash build.sh
```

The OS is the `config/` folder; [docs/MAP.md](docs/MAP.md) says which file does what.

## Credits and licenses

- Base system: [Devuan](https://www.devuan.org/) and [Debian](https://www.debian.org/)
- Compositor: [Niri](https://github.com/niri-wm/niri) · Shell toolkit: [Quickshell](https://quickshell.org/)
- Desktop shell: pakem <!-- add the link once the pakem repository exists --> (GPL-3.0-or-later;
  `Picker.qml` is AGPL-3.0, from serpantinum; see pakem's CREDITS.md)
- Fonts: Plus Jakarta Sans and Noto Sans Javanese (SIL Open Font License)
- Wallpapers: photos by kali21rt, dedicated to the public domain
  ([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)): use them for anything,
  no permission or credit needed
- Scripts and configuration in this repository: [GPL-3.0-or-later](LICENSE)
