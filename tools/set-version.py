#!/usr/bin/env python3
"""set-version.py: write the version from VERSION into every place that shows it.

VERSION (repo root) has two lines:
    1               short, used for VERSION_ID and the ISO name
    1 Merbabu       long, shown to people (or 0.98 (beta))

Run by build.sh before every build; run it by hand after changing VERSION to see the
result. Each field is found by its name, not by the old value, so running it twice
changes nothing. A field that is not found stops with an error (nothing is half done).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INC = "config/includes.chroot"


def read_version():
    lines = open(os.path.join(ROOT, "VERSION"), encoding="utf-8").read().split("\n")
    short, long_ = lines[0].strip(), lines[1].strip()
    if not re.fullmatch(r"[0-9]+(\.[0-9]+)*(-beta\.[0-9]+)?", short):
        sys.exit("VERSION: first line must be like 1.1 or 1.1-beta.1, not %r" % short)
    if not long_.startswith(short):
        sys.exit("VERSION: second line must start with %r, not %r" % (short, long_))
    return short, long_


def main():
    short, long_ = read_version()
    tag = long_[len(short):].strip(" ()")            # "beta", or "" for a release
    dashed = short + ("-" + tag if tag else "")      # 0.99-beta
    under = short.replace(".", "_").replace("-", "_").upper()   # 1_1_BETA_1

    # (file, regex with one group for the part kept in front, new value, how many matches)
    rules = [
        ("config/hooks/live/0300-os-release.hook.chroot", [
            (r'(?m)^(PRETTY_NAME=)".*"$', '"Aksara OS %s"' % long_, 1),
            (r'(?m)^(VERSION=)".*"$', '"%s"' % long_, 1),
            (r'(?m)^(VERSION_ID=)".*"$', '"%s"' % short, 1),
            (r'(?m)^(VARIANT=)".*"$', '"%s"' % (tag.title() or "Release"), 1),
            (r'(?m)^(VARIANT_ID=).*$', (re.sub(r"[^a-z0-9]+", "-", tag.lower()) or "release"), 1),
            (r"(?m)^(printf 'Aksara OS %s \\\\n \\\\l\\n\\n' )'.*'( > /etc/issue)$", None, 1),
            (r"(?m)^(printf 'Aksara OS %s\\n' )'.*'( > /etc/issue\.net)$", None, 1),
        ]),
        ("config/hooks/live/0840-installer-entry.hook.chroot", [
            (r"(?m)^(Comment=Install Aksara OS ).*?( with the Calamares installer)$", None, 1),
        ]),
        (INC + "/etc/calamares/branding/aksara/branding.desc", [
            (r'(?m)^(\s*version:\s*)".*"$', '"%s"' % long_, 1),
            (r'(?m)^(\s*shortVersion:\s*)".*"$', '"%s"' % dashed, 1),
            (r'(?m)^(\s*versionedName:\s*)".*"$', '"Aksara OS %s"' % long_, 1),
            (r'(?m)^(\s*shortVersionedName:\s*)".*"$', '"Aksara %s"' % dashed, 1),
        ]),
        (INC + "/etc/calamares/branding/aksara/show.qml", [
            (r'(text: "Welcome to Aksara OS\\n).*?(")', None, 1),
        ]),
        (INC + "/boot/grub/themes/aksara/theme.txt", [
            # the second text field of the title box: the line under "Aksara OS"
            (r'(?m)^(\s*text = )"[0-9][^"]*"$', '"%s"' % long_, 1),
        ]),
        ("auto/config", [
            (r'(--iso-volume )"AKSARA_OS_[^"]+"', '"AKSARA_OS_%s"' % under, 1),
            (r'(--image-name )"aksara-os-[^"]+"', '"aksara-os-%s"' % short, 1),
        ]),
    ]

    failed = False
    for path, subs in rules:
        full = os.path.join(ROOT, path)
        s = open(full, encoding="utf-8").read()
        old = s
        for pattern, value, want in subs:
            rx = re.compile(pattern)
            found = len(rx.findall(s))
            if found != want:
                print("  %-58s FIELD NOT FOUND (%d of %d): %s" % (path, found, want, pattern))
                failed = True
                continue
            if value is None:        # two groups around the version: keep both, put it between
                s = rx.sub(lambda m: m.group(1) + (
                    "'%s'" % long_ if m.group(1).startswith("printf") else long_) + m.group(2), s)
            else:
                s = rx.sub(lambda m: m.group(1) + value, s)
        if s != old:
            open(full, "w", encoding="utf-8").write(s)
            print("  %-58s set to %s" % (path, long_))
        else:
            print("  %-58s already %s" % (path, long_))
    if failed:
        sys.exit("set-version: some fields were not found (list above)")


if __name__ == "__main__":
    main()
