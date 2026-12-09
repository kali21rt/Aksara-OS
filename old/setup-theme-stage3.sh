#!/usr/bin/env bash
set -euo pipefail
WS="$HOME/aksara-os"
INC="$WS/config/includes.chroot"
T="$INC/usr/share/aksara/themes/batik-malam"
mkdir -p "$INC/usr/bin" "$T"/{fastfetch,cava,niri,waybar} \
         "$WS/config/package-lists" "$WS/config/hooks/normal"

# ================= 1. CLI aksara-theme =================
cat > "$INC/usr/bin/aksara-theme" <<'PYEOF'
#!/usr/bin/env python3
"""aksara-theme: pasang Aksara Theme Pack (prototipe 0.1)."""
import argparse, os, re, shutil, subprocess, sys, tomllib
from datetime import datetime
from fnmatch import fnmatch
from pathlib import Path

VERSION = "0.1.0"
SYSTEM_THEMES = Path("/usr/share/aksara/themes")
NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
KEY_RE = re.compile(r"^[a-z0-9_]+$")
TOKEN_RE = re.compile(r"\{\{\s*palette\.([a-z0-9_]+)(?:\.(rgb|hex))?\s*\}\}")
REQUIRED_PALETTE = ["background", "foreground", "primary", "secondary", "accent", "muted"]

# Hanya file ini yang boleh ditulis tema (relatif terhadap ~/.config)
ALLOWED_TARGETS = [
    "fastfetch/*", "cava/config", "cava/themes/*",
    "niri/aksara-*.kdl", "waybar/aksara-*.css",
    "foot/aksara-*.ini", "kitty/aksara-*.conf",
    "gtk-3.0/aksara-*.css", "gtk-4.0/aksara-*.css",
]
IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp"}
TEXT_EXT = {".jsonc", ".json", ".toml", ".conf", ".kdl", ".css", ".txt", ".ini", ".glsl", ".frag", ".vert"}

# Pola yang bisa menjalankan perintah: ditandai peringatan
RISKY = [
    (re.compile(r'"type"\s*:\s*"command"'), "fastfetch modul 'command' bisa menjalankan perintah shell"),
    (re.compile(r"^\s*spawn(-sh)?(-at-startup)?\b", re.M), "niri 'spawn' menjalankan program"),
]

# Aksi reload ditentukan oleh alat ini, BUKAN oleh tema
RELOADS = {"waybar": ["pkill", "-SIGUSR2", "waybar"], "cava": ["pkill", "-USR2", "cava"]}


def die(msg):
    print(f"aksara-theme: {msg}", file=sys.stderr)
    sys.exit(1)


def cfg_dir(a):
    if a.config_dir:
        return Path(a.config_dir).expanduser()
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")


def theme_dirs():
    dirs = [Path(p) for p in os.environ.get("AKSARA_THEME_PATH", "").split(":") if p]
    dirs += [Path.home() / ".local/share/aksara/themes", SYSTEM_THEMES]
    return dirs


def find_theme(name):
    p = Path(name).expanduser()
    if ("/" in name or name.startswith(".")) and (p / "theme.toml").is_file():
        return p.resolve()
    for d in theme_dirs():
        if (d / name / "theme.toml").is_file():
            return (d / name).resolve()
    die(f"tema '{name}' tidak ditemukan (cari di: {', '.join(map(str, theme_dirs()))})")


def load(tdir):
    try:
        with open(tdir / "theme.toml", "rb") as f:
            return tomllib.load(f)
    except tomllib.TOMLDecodeError as e:
        die(f"theme.toml rusak: {e}")


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def render(text, palette):
    def rep(m):
        h = palette[m.group(1)]
        if m.group(2) == "rgb":
            return "{};{};{}".format(*hex_rgb(h))
        return h
    return TOKEN_RE.sub(rep, text)


def gradient_paint(text, stops):
    """Warnai teks per baris atas->bawah dengan gradasi truecolor ANSI."""
    lines = text.rstrip("\n").split("\n")
    n, seg = len(lines), len(stops) - 1
    out = []
    for i, line in enumerate(lines):
        if seg == 0:
            c = stops[0]
        else:
            x = (i / max(n - 1, 1)) * seg
            k = min(int(x), seg - 1)
            t = x - k
            c = tuple(round(a + (b - a) * t) for a, b in zip(stops[k], stops[k + 1]))
        out.append(f"\x1b[38;2;{c[0]};{c[1]};{c[2]}m{line}\x1b[0m")
    return "\n".join(out) + "\n"


def safe_rel(p, base=None):
    if not p or os.path.isabs(p) or ".." in Path(p).parts:
        return False
    return True


def validate(tdir, data):
    errs, warns = [], []
    t = data.get("theme", {})
    if not NAME_RE.match(str(t.get("name", ""))):
        errs.append("[theme].name harus huruf kecil/angka/strip")
    for k in ("display_name", "version", "author", "license"):
        if not t.get(k):
            errs.append(f"[theme].{k} wajib diisi")
    pal = data.get("palette", {})
    for k in REQUIRED_PALETTE:
        if k not in pal:
            errs.append(f"[palette].{k} wajib ada")
    for k, v in pal.items():
        if not KEY_RE.match(k) or not isinstance(v, str) or not HEX_RE.match(v):
            errs.append(f"[palette].{k} harus berupa warna hex #rrggbb")
    files = data.get("files", [])
    if not files:
        errs.append("minimal satu entri [[files]]")
    for i, f in enumerate(files, 1):
        tag = f"[[files]] #{i}"
        src, dst = f.get("source"), f.get("target")
        if not isinstance(src, str) or not isinstance(dst, str):
            errs.append(f"{tag}: source & target wajib string")
            continue
        if not safe_rel(src) or not safe_rel(dst):
            errs.append(f"{tag}: path tidak aman (absolut atau memakai '..')")
            continue
        sp = tdir / src
        if sp.is_symlink() or not sp.is_file() or not sp.resolve().is_relative_to(tdir):
            errs.append(f"{tag}: '{src}' tidak ada / bukan file biasa")
            continue
        eff = src[:-5] if src.endswith(".tmpl") else src
        ext = Path(eff).suffix.lower()
        if ext not in TEXT_EXT | IMAGE_EXT:
            errs.append(f"{tag}: ekstensi '{ext}' tidak diizinkan")
            continue
        if not any(fnmatch(dst, pat) for pat in ALLOWED_TARGETS):
            errs.append(f"{tag}: target '{dst}' di luar daftar yang diizinkan")
        grad = f.get("gradient")
        if grad is not None:
            if not isinstance(grad, list) or not grad or any(g not in pal for g in grad):
                errs.append(f"{tag}: gradient harus daftar nama warna dari [palette]")
        if ext in TEXT_EXT:
            try:
                text = sp.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                errs.append(f"{tag}: '{src}' bukan UTF-8")
                continue
            if src.endswith(".tmpl"):
                for m in TOKEN_RE.finditer(text):
                    if m.group(1) not in pal:
                        errs.append(f"{tag}: token palette.{m.group(1)} tidak ada di [palette]")
            for rx, why in RISKY:
                if rx.search(text):
                    warns.append(f"{src}: {why}")
    return errs, warns


def current_name(a):
    f = cfg_dir(a) / "aksara" / "current-theme"
    return f.read_text().strip() if f.is_file() else None


def cmd_list(a):
    seen = set()
    for d in theme_dirs():
        if not d.is_dir():
            continue
        for p in sorted(d.iterdir()):
            if p.name in seen or not (p / "theme.toml").is_file():
                continue
            seen.add(p.name)
            try:
                with open(p / "theme.toml", "rb") as f:
                    t = tomllib.load(f).get("theme", {})
            except Exception:
                t = {}
            mark = "*" if p.name == current_name(a) else " "
            print(f"{mark} {p.name:<18} {t.get('display_name', '?'):<18} "
                  f"v{t.get('version', '?'):<8} oleh {t.get('author', '?')}")
    if not seen:
        print("(belum ada tema)")


def cmd_current(a):
    print(current_name(a) or "(belum ada tema yang diterapkan)")


def cmd_info(a):
    tdir = find_theme(a.name)
    d = load(tdir)
    t = d.get("theme", {})
    print(f"{t.get('display_name')}  v{t.get('version')}  oleh {t.get('author')}  [{t.get('license')}]")
    print(t.get("description", ""))
    print(f"Lokasi : {tdir}")
    print("Palet  :", ", ".join(f"{k}={v}" for k, v in d.get("palette", {}).items()))
    print("File   :")
    for f in d.get("files", []):
        print(f"  {f.get('source')} -> ~/.config/{f.get('target')}")


def cmd_validate(a):
    tdir = find_theme(a.name)
    errs, warns = validate(tdir, load(tdir))
    for e in errs:
        print(f"GALAT   : {e}")
    for w in warns:
        print(f"PERINGATAN: {w}")
    if errs:
        sys.exit(1)
    print("OK: tema valid" + (" (dengan peringatan)" if warns else ""))


def cmd_apply(a):
    tdir = find_theme(a.name)
    data = load(tdir)
    errs, warns = validate(tdir, data)
    if errs:
        for e in errs:
            print(f"GALAT: {e}", file=sys.stderr)
        die("tema tidak valid, tidak ada yang diubah")
    if warns and not a.trust:
        for w in warns:
            print(f"PERINGATAN: {w}", file=sys.stderr)
        die("tema memuat konfigurasi yang bisa menjalankan perintah; tinjau dulu lalu ulangi dengan --trust")

    pal = data["palette"]
    cfg = cfg_dir(a)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup_root = cfg / "aksara" / "backups" / stamp
    touched = set()

    for f in data["files"]:
        sp, dst = tdir / f["source"], cfg / f["target"]
        if Path(f["source"].removesuffix(".tmpl")).suffix.lower() in IMAGE_EXT:
            blob = sp.read_bytes()
        else:
            text = sp.read_text(encoding="utf-8")
            if f["source"].endswith(".tmpl"):
                text = render(text, pal)
            if f.get("gradient"):
                text = gradient_paint(text, [hex_rgb(pal[k]) for k in f["gradient"]])
            blob = text.encode("utf-8")
        if a.dry_run:
            print(f"[dry-run] {f['source']} -> {dst}")
        else:
            if dst.is_file() and not a.no_backup and dst.read_bytes() != blob:
                bk = backup_root / f["target"]
                bk.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(dst, bk)
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(blob)
            print(f"ok  {dst}")
        touched.add(f["target"].split("/")[0])

    if a.dry_run:
        return
    st = cfg / "aksara"
    st.mkdir(parents=True, exist_ok=True)
    (st / "current-theme").write_text(data["theme"]["name"] + "\n")

    if not a.no_reload:
        for comp in sorted(touched):
            cmd = RELOADS.get(comp)
            if cmd:
                try:
                    subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
                except FileNotFoundError:
                    pass
        if "niri" in touched:
            print("niri: konfigurasi dibaca ulang otomatis bila sudah di-include")
    if not a.no_backup and backup_root.exists():
        print(f"cadangan file lama: {backup_root}")
    print(f"Tema '{data['theme']['display_name']}' diterapkan.")


def main():
    ap = argparse.ArgumentParser(prog="aksara-theme", description="Pengelola tema Aksara OS")
    ap.add_argument("--version", action="version", version=f"aksara-theme {VERSION}")
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--config-dir", help="ganti ~/.config (berguna untuk tes)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list", parents=[common], help="daftar tema").set_defaults(fn=cmd_list)
    sub.add_parser("current", parents=[common], help="tema aktif").set_defaults(fn=cmd_current)
    for nm, fn, hp in (("info", cmd_info, "detail tema"), ("validate", cmd_validate, "periksa tema")):
        p = sub.add_parser(nm, parents=[common], help=hp)
        p.add_argument("name")
        p.set_defaults(fn=fn)
    p = sub.add_parser("apply", parents=[common], help="terapkan tema")
    p.add_argument("name")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--no-reload", action="store_true")
    p.add_argument("--no-backup", action="store_true")
    p.add_argument("--trust", action="store_true", help="izinkan tema yang memuat konfigurasi berisiko")
    p.set_defaults(fn=cmd_apply)
    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
PYEOF
chmod +x "$INC/usr/bin/aksara-theme"

# ================= 2. Paket tema: batik-malam =================
cat > "$T/theme.toml" <<'EOF'
spec = 1

[theme]
name         = "batik-malam"
display_name = "Batik Malam"
version      = "0.1.0"
author       = "Aksara OS"
license      = "CC-BY-SA-4.0"
description  = "Emas kencana, oranye, dan cokelat tembaga di atas malam batik yang gelap."

# Warna dipakai lewat token {{palette.nama}} (hex) atau {{palette.nama.rgb}} (R;G;B)
[palette]
background = "#1a0f08"
surface    = "#2b1a0e"
foreground = "#f1e3c0"
primary    = "#d6be50"   # emas
secondary  = "#d6761e"   # oranye
accent     = "#b05418"   # tembaga
muted      = "#823a12"   # cokelat
gold_dark  = "#c4a03e"
urgent     = "#e0533a"

# Setiap entri menyalin 'source' (di folder tema) ke 'target' (relatif ~/.config).
# Berakhiran .tmpl  -> token palette diisi otomatis.
# gradient = [...]  -> teks diwarnai gradasi atas->bawah dari warna palet.
[[files]]
source   = "fastfetch/config.jsonc.tmpl"
target   = "fastfetch/config.jsonc"

[[files]]
source   = "fastfetch/logo.txt"
target   = "fastfetch/aksara-logo.txt"
gradient = ["primary", "secondary", "muted"]

[[files]]
source   = "cava/config.conf.tmpl"
target   = "cava/config"

[[files]]
source   = "niri/aksara-theme.kdl.tmpl"
target   = "niri/aksara-theme.kdl"

[[files]]
source   = "waybar/aksara-theme.css.tmpl"
target   = "waybar/aksara-theme.css"
EOF

# ---- fastfetch config (berwarna dari palet) ----
cat > "$T/fastfetch/config.jsonc.tmpl" <<'EOF'
{
  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
  "logo": {
    "type": "file-raw",
    "source": "~/.config/fastfetch/aksara-logo.txt",
    "padding": { "top": 1, "left": 2, "right": 3 }
  },
  "display": {
    "separator": "  ",
    "color": {
      "keys": "{{palette.primary}}",
      "title": "{{palette.secondary}}",
      "separator": "{{palette.muted}}"
    }
  },
  "modules": [
    "title",
    { "type": "separator", "string": "─" },
    { "type": "os",       "key": "OS     ", "keyColor": "{{palette.primary}}" },
    { "type": "host",     "key": "Host   ", "keyColor": "{{palette.primary}}" },
    { "type": "kernel",   "key": "Kernel ", "keyColor": "{{palette.gold_dark}}" },
    { "type": "uptime",   "key": "Uptime ", "keyColor": "{{palette.gold_dark}}" },
    { "type": "packages", "key": "Pkgs   ", "keyColor": "{{palette.secondary}}" },
    { "type": "shell",    "key": "Shell  ", "keyColor": "{{palette.secondary}}" },
    { "type": "terminal", "key": "Term   ", "keyColor": "{{palette.accent}}" },
    { "type": "cpu",      "key": "CPU    ", "keyColor": "{{palette.accent}}" },
    { "type": "memory",   "key": "Memory ", "keyColor": "{{palette.muted}}" },
    "break",
    { "type": "colors", "symbol": "circle" }
  ]
}
EOF

# ---- logo (teks polos; alat akan menambahkan gradasi dari palet) ----
python3 - "$T/fastfetch/logo.txt" <<'PY'
import sys
BL = "\u2800"
ART = """\
.............⢠⣿⣆.............
.............⣾⣿⣾⡆............
...........⢠⣤⣾⣿⣾⣣⣤...........
..........⢰⣮⣿⣾⡻⣾⣿⢺⣶..........
........⢀⣰⣿⣾⣿⣾⡇⣾⣿⣾⣿⣦⣀........
........⢸⣾⣿⣾⣿⢞⣶⡼⣿⣾⣿⣾⣿........
.......⢰⣾⣾⢿⣾⢯⣾⣿⣾⣞⣾⡿⣾⣳⣶.......
.....⢀⡀⢸⣿⣾⣿⣶⣿⣾⣿⣾⣿⣶⣿⣾⣿⣾⢀⡀.....
....⢠⣺⣺⣊⠻⣾⣿⣾⢿⣾⣿⣾⡿⣾⣿⣿⡿⣠⣺⣺⡂....
...⢠⣺⣺⠺⣺⣲⣪⣙⠾⣿⣾⣿⣾⣿⠾⢛⣨⣺⣺⠺⣺⣺⣂...
..⢠⣺⡺..⠈⠺⠺⠺⠺⠊⣾⣿⣾⠗⠺⠺⠺⠺..⠈⢺⣺⣂..
..⣺⣺⣠⣠⣒⣲⣲⣢⣀⣀⣠⣸⣿⣮⣠⣀⣀⣠⣲⣲⢒⣠⣠⣺⣺..
.⡠⣺⣺⣺⣺⣺⡈⢺⣺⡺⡺⠚⠈⣿⡆⠘⠺⣺⣺⣺.⣺⣺⣺⣺⣺⡢.
⠨⡪⡺⣺⣺⣺⡺⡠⢸⣺⠂⠠..⣿⡆.⡀⠘⢺⡂⡠⡺⣺⣺⣺⡺⡪⡂
⠈⡪⡪⡪⡈⡪⡪⡪⡊⡨⡢⡪.⡀⣿⡆⡀⡪⡢⡪⡀⡪⡪⡪⡈⡠⡪⡪⠂
.⠨⡪⡪⡪⡪⡪⠪⡪⡪⡪⠊⡠⡪⣿⡮⡢⡈⠪⡪⡪⡪⡪⡪⠪⡪⡪⠊.
..⠈⠪⡢⡪⡢⡪⡪⡠⡠⡪⡪⠂⣿⡎⡪⡪⡢⡠⡊⠪⡢⡪⡪⡪⠊..
....⠪⡪⡊⡪⡪⠢⡢⠈⠪⠂⠿⡆⠊⠈⠠⡢⠪⡢⡪⡪⡊....
....⠨⡪⡢⡪...⡀.⡀.⡀.⡀⠈⡀.⠪⡢⡪⡂....
....⠨⡪⡪⡢⡀..⡀.⡀.⡀.⡀...⡪⡪⡪⡂....
....⠈⠪⡪⡪⡪⡪⡢⡢⡢⡀.⡀⡠⡢⡪⡪⡪⡪⡪⡪⠂....
..........⡪⡪⡪⠊.⡨⡪⡪⡪..........
..........⠈⠈...⡀⠈⠈...........
...............⡀.............
...............⡀.............
...............⡀.............
...............⡀.............
...............⡀.............
...............⡀.............
...............⡀.............""".split("\n")
lines = [l.ljust(29, ".")[:29].replace(".", BL) for l in ART]
open(sys.argv[1], "w", encoding="utf-8").write("\n".join(lines) + "\n")
PY

# ---- cava ----
cat > "$T/cava/config.conf.tmpl" <<'EOF'
# Aksara Theme: batik-malam
[general]
framerate = 60
bars = 0
bar_width = 2
bar_spacing = 1

[input]
method = pulse
source = auto

[output]
method = ncurses
orientation = bottom

[color]
background = '{{palette.background}}'
foreground = '{{palette.primary}}'
gradient = 1
gradient_color_1 = '{{palette.muted}}'
gradient_color_2 = '{{palette.accent}}'
gradient_color_3 = '{{palette.secondary}}'
gradient_color_4 = '{{palette.primary}}'

[smoothing]
noise_reduction = 77
EOF

# ---- niri (snippet; di-include dari config.kdl) ----
cat > "$T/niri/aksara-theme.kdl.tmpl" <<'EOF'
// Aksara Theme: batik-malam
layout {
    focus-ring { off; }
    border {
        on
        width 3
        active-color   "{{palette.primary}}"
        inactive-color "{{palette.muted}}"
        urgent-color   "{{palette.urgent}}"
    }
}
EOF

# ---- waybar (di-@import dari style.css) ----
cat > "$T/waybar/aksara-theme.css.tmpl" <<'EOF'
/* Aksara Theme: batik-malam */
@define-color aksara_bg        {{palette.background}};
@define-color aksara_surface   {{palette.surface}};
@define-color aksara_fg        {{palette.foreground}};
@define-color aksara_primary   {{palette.primary}};
@define-color aksara_secondary {{palette.secondary}};
@define-color aksara_accent    {{palette.accent}};
@define-color aksara_muted     {{palette.muted}};
@define-color aksara_urgent    {{palette.urgent}};
EOF

# ================= 3. Integrasi ke ISO =================
echo "python3" > "$WS/config/package-lists/aksara-theme.list.chroot"

cat > "$WS/config/hooks/normal/0500-theme-default.hook.chroot" <<'EOF'
#!/bin/sh
# Terapkan tema default ke /etc/skel supaya user baru langsung bertema
aksara-theme apply batik-malam --config-dir /etc/skel/.config --no-reload --no-backup
EOF
chmod +x "$WS/config/hooks/normal/0500-theme-default.hook.chroot"

echo "Selesai. Lanjut tes (lihat panduan)."
