#!/usr/bin/env python3
"""all-code.py: every piece of Aksara OS code and configuration in one file to read.

    python3 tools/all-code.py [OUT]      (default: AKSARA-OS-CODE.txt)

Read-only view: each part starts with "===== FILE: path (N lines)". To change
something, edit the file it names (see docs/MAP.md), not this output.
Pictures, fonts, sounds and other binary files are left out.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP_DIRS = ("config/includes.chroot/usr/share/backgrounds/", "config/includes.chroot/usr/share/fonts/",
             "old/", "docs/screenshots/", "assets/", "brand/", "LICENSE")
ORDER = ["build.sh", "container-build.sh", "VERSION", "auto/", "tools/", "config/package-lists/",
         "config/archives/", "config/update.list", "config/hooks/", "config/includes.chroot/", "docs/"]


def tracked():
    r = subprocess.run(["git", "-C", ROOT, "ls-files"], capture_output=True, text=True, check=True)
    return r.stdout.splitlines()


def is_text(path):
    try:
        with open(path, "rb") as f:
            chunk = f.read(8192)
        chunk.decode("utf-8")
        return b"\0" not in chunk
    except (OSError, UnicodeDecodeError):
        return False


def rank(p):
    for i, pre in enumerate(ORDER):
        if p == pre or p.startswith(pre):
            return (i, p)
    return (len(ORDER), p)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "AKSARA-OS-CODE.txt")
    files = [p for p in tracked() if not p.startswith(SKIP_DIRS)
             and os.path.isfile(os.path.join(ROOT, p)) and not os.path.islink(os.path.join(ROOT, p))
             and is_text(os.path.join(ROOT, p)) and not p.endswith((".md", ".txt", ".svg"))
             or p in ("docs/MAP.md",)]
    files = sorted(set(files), key=rank)
    parts, total = [], 0
    for p in files:
        text = open(os.path.join(ROOT, p), encoding="utf-8").read()
        n = text.count("\n") + (0 if text.endswith("\n") or not text else 1)
        total += n
        parts.append("\n===== FILE: %s (%d lines)\n%s%s" % (p, n, text, "" if text.endswith("\n") else "\n"))
    version = open(os.path.join(ROOT, "VERSION"), encoding="utf-8").read().split("\n")[1]
    head = ("Aksara OS %s: all code and configuration in one file (%d files, %d lines)\n"
            "Read-only view made by tools/all-code.py. To change something, edit the file\n"
            "named in its FILE line (docs/MAP.md says which file does what).\n\n"
            "Files:\n%s\n" % (version, len(files), total, "\n".join("  " + p for p in files)))
    with open(out, "w", encoding="utf-8") as f:
        f.write(head + "".join(parts))
    print("all-code: %s (%d files, %d lines)" % (out, len(files), total))


if __name__ == "__main__":
    main()
