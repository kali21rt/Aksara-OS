#!/bin/bash
# release-0.98.sh: publish Aksara OS 0.98 (beta) on GitHub, in one go.
#   1. checks that the ISO is the final build (all fixes of 7 Dec are inside) and fits on GitHub
#   2. writes the .sha256 file
#   3. puts README (with Features) and the screenshots into the repo
#   4. checks the tracked files (no big files, no keys, no private notes, noreply e-mail)
#   5. replaces the history with ONE clean commit (the first commit still held private notes
#      and an unrelated ESP32 project) and pushes it
#   6. creates the pre-release v0.98 with the ISO and its checksum
#   7. asks before making the repository public
# usage: bash release-0.98.sh
set -euo pipefail
cd "$HOME/aksara-os-0.9"
stop() { echo; echo "STOP: $*"; exit 1; }
ISO=aksara-os-0.98-amd64.iso
LIMIT=2147483648          # GitHub: every release file must be smaller than 2 GiB

echo "##### 1. the ISO is the final build"
[ -f "$ISO" ] || stop "$ISO not found: run the build first"
[ -d chroot ] || stop "chroot/ not found: run the build first"
chk() { if eval "$2"; then echo "  OK   $1"; else stop "$1 is missing: this ISO is older than the last build-iso.sh, build again"; fi; }
chk "niri waits for the graphics card" "grep -q 'display free after' chroot/usr/local/bin/aksara-niri-session"
chk "audio start checks the PipeWire sockets" "grep -q 'pipewire-0' chroot/usr/local/bin/aksara-audio-start"
chk "the installer gives sudo" "grep -qE '^\s*-\s*sudo\s*$' chroot/etc/calamares/modules/users.conf"
chk "Flatpak icon folder" "[ -d chroot/var/lib/flatpak/exports/share/icons/hicolor ]"
chk "Budgie rescue desktop" "[ -f chroot/usr/share/xsessions/budgie-desktop.desktop ]"
chk "safe mode (i3) in the boot menu" "grep -q 'aksara.session=i3' config/hooks/live/0100-aksara-grub.hook.binary"
chk "pakem 0.9.10" "[ \"\$(cat chroot/etc/skel/.config/quickshell/aksara/VERSION)\" = 0.9.10 ]"
SIZE=$(stat -c %s "$ISO")
[ "$SIZE" -lt "$LIMIT" ] || stop "$ISO is $SIZE bytes; GitHub allows less than $LIMIT"
echo "  OK   size $SIZE bytes ($(( (LIMIT - SIZE) / 1048576 )) MiB under the GitHub limit)"
echo "  build: $(cat chroot/etc/aksara-build-id)"

echo "##### 2. checksum"
sha256sum "$ISO" > "$ISO.sha256"
sha256sum -c "$ISO.sha256"

echo "##### 3. README and screenshots"
R=$(ls -t "$HOME"/Downloads/README*.md 2>/dev/null | head -n 1 || true)
[ -n "$R" ] || stop "no README*.md in Downloads"
grep -q '^## Features' "$R" && grep -q 'Taken on a ThinkCentre M710q' "$R" \
  || stop "$R is an older README: download the newest README.md from the chat again"
cp "$R" README.md
echo "  README.md from $R"
mkdir -p docs/screenshots
NEED="01-desktop 02-launcher 03-quick-control 04-quick-home 05-calendar 06-edit 07-picker 08-music 09-music-card 10-overview 11-settings 12-power 13-terminal"
Z=$(ls -t "$HOME"/Downloads/aksara-screenshots-0.98*.zip 2>/dev/null | head -n 1 || true)
if [ -n "$Z" ]; then
  rm -f docs/screenshots/*.png
  T=$(mktemp -d) && unzip -q -o "$Z" -d "$T" && find "$T" -name '[0-9][0-9]-*.png' -exec cp {} docs/screenshots/ \; && rm -rf "$T"
  echo "  screenshots from $Z"
fi
MISSING=""
for n in $NEED; do [ -f "docs/screenshots/$n.png" ] || MISSING="$MISSING $n"; done
if [ -n "$MISSING" ]; then
  echo "  missing screenshots:$MISSING"
  [ "${SKIP_SHOTS:-0}" = 1 ] || stop "download aksara-screenshots-0.98.zip from the chat into Downloads, or run again with SKIP_SHOTS=1"
fi
echo "  screenshots: $(ls docs/screenshots | tr '\n' ' ')"

echo "##### 4. what goes public"
EMAIL=$(git config user.email || true)
case "$EMAIL" in *@users.noreply.github.com) echo "  OK   commit e-mail is the GitHub noreply address";;
  *) stop "the commit e-mail of this repo is not a GitHub noreply address";; esac
for f in system_prompt.txt some.md .ux-module.txt platformio.ini src include lib test; do
  [ -e "$f" ] && stop "$f is still in the project folder: move it out (it is private / not Aksara)"
done
git add -A
BIG=$(git ls-files -z | xargs -0 -r stat -c '%s %n' 2>/dev/null | awk '$1 > 50*1024*1024 {print $2}')
[ -z "$BIG" ] || stop "files over 50 MB would be committed: $BIG"
KEYS=$(git ls-files -z | xargs -0 -r grep -I -l -E 'ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|BEGIN (RSA|OPENSSH|EC|DSA) PRIVATE KEY' 2>/dev/null || true)
[ -z "$KEYS" ] || stop "something that looks like a key or token is in: $KEYS"
echo "  OK   $(git ls-files | wc -l) files, no big files, no keys, no private notes"

echo "##### 5. one clean commit (the old history held private notes)"
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
BRANCH=$(git branch --show-current)
git checkout -q --orphan aksara-release
git add -A
git commit -q -m "Aksara OS 0.98 (beta)" \
  -m "Devuan 6 Excalibur with OpenRC, the Niri desktop with the pakem shell (0.9.10), plain i3, Budgie as a rescue desktop, the Calamares installer and the live ISO build." \
  -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" \
  -m "Claude-Session: https://claude.ai/code/session_019gfE3X6r9h4q5QqLJpRK7z"
git branch -D "$BRANCH" >/dev/null 2>&1 || true
git branch -m main
git push -q -f -u origin main
echo "  OK   $REPO now has one commit: $(git log --oneline -1)"

echo "##### 6. pre-release v0.98"
gh release view v0.98 --repo "$REPO" >/dev/null 2>&1 && stop "release v0.98 already exists on $REPO"
cat > logs/release-0.98.md <<'NOTES'
The first public beta of **Aksara OS**: Devuan 6 Excalibur with OpenRC (no systemd) and the Niri desktop with the Aksara shell.

**Download** `aksara-os-0.98-amd64.iso` and check it before writing it to a USB stick:

```
sha256sum -c aksara-os-0.98-amd64.iso.sha256
```

**What is inside**
- Niri with the Aksara shell (bar, quick settings, launcher, Edit mode and desktop widgets, music with lyrics and an equalizer, Aksara Settings, lock screen) and colors from your wallpaper
- Plain i3 as a lighter choice in the installer; Budgie as a rescue desktop at the login screen
- Flatpak with Flathub, the `aksara` command, security updates from Devuan
- The kayon on the boot menu, the boot splash and the installer

**If something goes wrong**
- The desktop does not appear: choose *Aksara OS (Live, safe mode: i3)* in the boot menu, or log in to Budgie
- Please open an issue with the output of `cat /etc/aksara-build-id` and Settings > System > Copy info

**Known issues**: see the README. Tested on a ThinkPad L14 Gen 2, a ThinkCentre M710q and QEMU; Secure Boot is untested. XFCE, Cinnamon and the themed i3 come with Aksara OS 1.

This is a beta made as a hobby project. Thank you for trying it.
NOTES
echo "  uploading $ISO ($(( SIZE / 1048576 )) MiB): this takes a while"
gh release create v0.98 "$ISO" "$ISO.sha256" --repo "$REPO" --target main \
  --title "Aksara OS 0.98 (beta)" --notes-file logs/release-0.98.md --prerelease
UP=$(gh release view v0.98 --repo "$REPO" --json assets --jq ".assets[] | select(.name == \"$ISO\") | .size")
[ "$UP" = "$SIZE" ] || stop "the uploaded ISO is $UP bytes, the local one $SIZE: delete the release and run again"
echo "  OK   ISO uploaded completely ($UP bytes)"
gh release view v0.98 --repo "$REPO" --json url --jq .url

echo "##### 7. public"
VIS=$(gh repo view "$REPO" --json visibility --jq .visibility)
echo "  $REPO is $VIS"
if [ "$VIS" != PUBLIC ]; then
  read -r -p "  Type PUBLIC to make $REPO public now (anything else keeps it private): " ANSWER
  if [ "$ANSWER" = PUBLIC ]; then
    gh repo edit "$REPO" --visibility public --accept-visibility-change-consequences
    echo "  OK   $REPO is public: https://github.com/$REPO"
  else
    echo "  kept private; later: gh repo edit $REPO --visibility public --accept-visibility-change-consequences"
  fi
fi
echo
echo "Done. Aksara OS 0.98 (beta) is released."
