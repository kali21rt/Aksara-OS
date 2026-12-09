
<p align="center">
  <img src="assets/plymouth/kayon.png" alt="Aksara OS logo" height="160">
</p>

<h1 align="center">Aksara OS</h1>

<p align="center">
  A light, systemd-free Linux desktop that is ready to use from the first login:
  a hobby distribution made by one person.
</p>

> **Status: 0.98 beta.** Aksara OS works on the machines it was tested on, but it is not
> finished. Expect rough edges, and please report what you find (see [Reporting a bug](#reporting-a-bug)).

![Aksara OS desktop](docs/screenshots/01-desktop.png)

## What it is

- Based on **Devuan 6 Excalibur** (Debian 13 without systemd), with **OpenRC**.
- The **Niri** scrolling Wayland compositor with **pakem**, its own desktop shell made with
  Quickshell: bar, quick settings, launcher, Edit mode with desktop widgets, music player
  with lyrics, lock screen, settings app.
- Colors follow the wallpaper (matugen), calm and never vibrant. The default wallpapers are
  my own photos.
- Flatpak with Flathub for newer apps; apt with Devuan's security updates for the base system.
- Installer: Calamares, from the live session.

### Why Niri (and i3)

I want Aksara OS to be light and easy, and to show that you can use a tiling desktop with
good dotfiles without setting everything up yourself first. Niri gets a complete desktop
out of the box: a bar, quick settings, a launcher, a settings app for screens, network,
sound and accounts, and an Edit mode to change the look without touching a config file.
The installer also offers a plain i3 session (X11) as a lighter choice. The themed i3,
XFCE and Cinnamon come with Aksara OS 1.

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
- **Light mode** turns off blur, sound bars and batik to use less memory.
- **The bar always exists**: if the shell fails, a simple Waybar bar takes over with a
  button to try again.

### The system

- **Devuan 6 Excalibur** with **OpenRC**: no systemd. Security and point updates from
  Devuan; a notice on the bar when updates are ready.
- **Flatpak with Flathub** for newer apps, shown in the launcher like any other app.
- **`aksara` command**: `aksara search`, `aksara install`, `aksara remove`, `aksara update`
  for apt and Flathub in one place.
- **Calamares installer** from the live session, with a choice between Niri and plain i3.
- **A rescue desktop**: a plain Budgie session is always there at the login screen, for the
  rare day when Niri or its fallback bar has a problem.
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

## Download

Download `aksara-os-0.98-amd64.iso` and `aksara-os-0.98-amd64.iso.sha256` from the
[Releases page](https://github.com/kali21rt/Aksara-OS/releases).

Check the download (Linux), from the folder with both files:

```sh
sha256sum -c aksara-os-0.98-amd64.iso.sha256
```

It must print `aksara-os-0.98-amd64.iso: OK`.

## Trying and installing

1. Write the ISO to a USB stick (4 GB or more) with Ventoy, Fedora Media Writer,
   balenaEtcher or Rufus (DD mode). This erases the stick.
2. Boot from the stick. If it does not start, try turning Secure Boot off (it has not been
   tested with Secure Boot yet). If the desktop does not appear, choose
   **Aksara OS (Live, safe mode: i3)** in the boot menu.
3. The live desktop starts. Look around; nothing is written to your disk.
4. To install, click **Install Aksara OS** on the bar and follow the installer.

> **The installer can erase your disk.** Back up your files first, and read each page of
> the installer before you continue.

## Requirements

- A 64-bit (x86_64) computer, UEFI or legacy BIOS
- 4 GB of RAM or more (the live session keeps everything you download in RAM)
- At least 10 GB of disk space to install (20 GB or more is comfortable)
- A graphics card with OpenGL support (Niri needs it)

## Known issues in 0.98

- Tested only on a ThinkPad L14 Gen 2 (Intel 11th gen), a ThinkCentre M710q (Intel 7th gen)
  and in QEMU so far.
- Secure Boot has not been tested.
- Desktops: Niri has the full Aksara desktop. i3 is included but plain (no Aksara look yet).
  XFCE and Cinnamon are not in 0.98; they come with Aksara OS 1, together with the themed i3.
- Updates: Devuan packages update with `apt` (or `aksara update`) as usual, but Aksara's own
  parts (the desktop shell, session scripts) are not packages yet, so their fixes come with
  a new ISO for now. A package repository for them is planned for Aksara OS 1.
- If Niri or its bar ever fails, log out, pick **Budgie** in the session menu of the login
  screen (top corner), and log in: a plain Budgie desktop is kept as a rescue, so you can
  still use the computer and send a bug report.
- On slower computers Niri could start before the login screen had let go of the graphics
  card, and the screen stayed black. 0.98 waits for it and tries again (fixed and tested on a
  ThinkCentre M710q). If the desktop still does not appear, use **Aksara OS (Live, safe mode:
  i3)** in the boot menu or log in to Budgie, and please open an issue with your graphics
  card.

## Reporting a bug

Open an [issue](https://github.com/kali21rt/Aksara-OS/issues) and include:

- your computer model,
- the output of `cat /etc/aksara-build-id`,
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
