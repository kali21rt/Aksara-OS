#!/bin/bash
# release.sh: publish the version in VERSION on GitHub, after the last build.
#   bash tools/release.sh
#   1. checks: everything committed and pushed, the ISO and the update file are from this
#      version, the ISO fits on GitHub, release notes exist (docs/releases/VERSION.md)
#   2. merges the work branch into main (fast-forward only) and tags vVERSION
#   3. creates the release with the ISO, the update file and their checksums
# A beta (VERSION like 1.1-beta.1) is published as a pre-release from the work branch:
# main is not touched, and only systems on the beta channel see it
# (aksara-system-update channel beta).
# Nothing is published before every check in step 1 passes.
set -euo pipefail
cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.."
stop() { echo; echo "STOP: $*"; exit 1; }
VER=$(sed -n 1p VERSION); VERL=$(sed -n 2p VERSION)
ISO=aksara-os-$VER-amd64.iso
UPD=aksara-system-update.tar.gz
NOTES=docs/releases/$VER.md
TAG=v$VER
BETA=0; case "$VER" in *-beta.*) BETA=1 ;; esac
LIMIT=2147483648          # GitHub: every release file must be smaller than 2 GiB

echo "##### 1. checks for Aksara OS $VERL"
command -v gh >/dev/null || stop "gh (GitHub CLI) is not installed"
REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner) || stop "gh is not logged in (gh auth login)"
BRANCH=$(git branch --show-current)
[ -z "$(git status --porcelain)" ] || stop "there are changes that are not committed (git status)"
git fetch -q origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$BRANCH")" ] || stop "$BRANCH is not pushed (or not pulled): git pull && git push"
for f in "$ISO" "$ISO.sha256" "$UPD" "$UPD.sha256" "$NOTES"; do [ -f "$f" ] || stop "$f not found (build first: bash build.sh)"; done
grep -q "^aksara-os $VERL |" chroot/etc/aksara-build-id 2>/dev/null || stop "the last build is not $VERL: bash build.sh"
tar xzf "$UPD" -O aksara-system-update/VERSION | head -n 1 | grep -qx "$VER" || stop "$UPD is not version $VER: bash build.sh"
sha256sum -c "$ISO.sha256" >/dev/null || stop "$ISO does not match its .sha256"
sha256sum -c "$UPD.sha256" >/dev/null || stop "$UPD does not match its .sha256"
SIZE=$(stat -c %s "$ISO")
[ "$SIZE" -lt "$LIMIT" ] || stop "$ISO is $SIZE bytes; GitHub allows less than $LIMIT"
gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 && stop "release $TAG already exists"
case "$(git config user.email)" in *@users.noreply.github.com) ;; *) stop "the commit e-mail is not the GitHub noreply address";; esac
echo "  OK   $ISO ($(( SIZE / 1048576 )) MiB, $(( (LIMIT - SIZE) / 1048576 )) MiB under the limit), $UPD, notes"
echo "  build: $(cat chroot/etc/aksara-build-id)"
[ "$BETA" -eq 1 ] && echo "  this is a BETA: a pre-release, main stays as it is"
read -r -p "  Publish Aksara OS $VERL on $REPO? Type yes: " A
[ "$A" = yes ] || stop "nothing published"

echo "##### 2. main and the tag"
if [ "$BETA" -eq 1 ]; then
  git tag -a "$TAG" -m "Aksara OS $VERL"
  git push -q origin "$TAG"
  echo "  OK   tag $TAG on $BRANCH (beta: main untouched)"
elif [ "$BRANCH" != main ]; then
  git checkout -q main && git pull -q --ff-only origin main
  git merge -q --ff-only "$BRANCH" || stop "main has commits that $BRANCH does not; merge them into $BRANCH first"
fi
if [ "$BETA" -eq 0 ]; then
  git tag -a "$TAG" -m "Aksara OS $VERL"
  git push -q origin main "$TAG"
  echo "  OK   main is at $(git log --oneline -1), tag $TAG"
fi

echo "##### 3. the release"
if [ "$BETA" -eq 1 ]; then KIND=--prerelease; else KIND=--latest; fi
gh release create "$TAG" "$ISO" "$ISO.sha256" "$UPD" "$UPD.sha256" --repo "$REPO" \
  --title "Aksara OS $VERL" --notes-file "$NOTES" $KIND
for f in "$ISO" "$UPD"; do
  UP=$(gh release view "$TAG" --repo "$REPO" --json assets --jq ".assets[] | select(.name == \"$f\") | .size")
  [ "$UP" = "$(stat -c %s "$f")" ] || stop "$f was not uploaded completely: delete the release and run again"
done
gh release view "$TAG" --repo "$REPO" --json url --jq .url
echo "Done. Aksara OS $VERL is released; installed systems see it with: aksara-system-update check"
