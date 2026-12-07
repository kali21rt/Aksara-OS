#!/usr/bin/env python3
"""make-kayon-png.py: Plymouth assets for the Aksara OS boot splash.
Usage:  make-kayon-png.py <braille-art.txt> <outdir>   (placeholder Kayon rendered from braille art)
        make-kayon-png.py --bars-only <outdir>         (progress bar images only)
Writes kayon.png (placeholder only), bar-gradient.png (gold -> orange) and bar-bg.png."""
import math
import os
import struct
import sys
import zlib

DOT = {0: (0, 0), 1: (0, 1), 2: (0, 2), 3: (1, 0), 4: (1, 1), 5: (1, 2), 6: (0, 3), 7: (1, 3)}
STOPS = [(0.0, (214, 190, 80)), (0.55, (214, 118, 34)), (1.0, (130, 58, 18))]
GOLD, COPPER = (0xD6, 0xBE, 0x50), (0xD6, 0x76, 0x1E)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


def solid(path, rgb, w=8, h=8):
    write_png(path, w, h, [bytes(rgb + (255,)) * w for _ in range(h)])


def gradient_bar(path, w=1024, h=6):
    row = bytearray()
    for x in range(w):
        t = x / float(w - 1)
        row += bytes(tuple(round(GOLD[i] * (1 - t) + COPPER[i] * t) for i in range(3)) + (255,))
    write_png(path, w, h, [row] * h)


def color(p):
    for (p0, c0), (p1, c1) in zip(STOPS, STOPS[1:]):
        if p <= p1:
            t = (p - p0) / (p1 - p0)
            return tuple(round(a + (b - a) * t) for a, b in zip(c0, c1))
    return STOPS[-1][1]


def render_kayon(src, out):
    dots = []
    with open(src, encoding="utf-8") as f:
        for cy, line in enumerate(f.read().split("\n")):
            for cx, ch in enumerate(line):
                o = ord(ch) - 0x2800
                if 0 < o <= 0xFF:
                    for bit, (dx, dy) in DOT.items():
                        if o & (1 << bit):
                            dots.append((cx * 2 + dx, cy * 4 + dy))
    if not dots:
        sys.exit("no braille dots found in " + src)
    minx, maxx = min(d[0] for d in dots), max(d[0] for d in dots)
    miny, maxy = min(d[1] for d in dots), max(d[1] for d in dots)
    S, R, M = 6, 2.4, 8
    W, H = (maxx - minx + 1) * S + 2 * M, (maxy - miny + 1) * S + 2 * M
    rows = [bytearray(W * 4) for _ in range(H)]
    for gx, gy in dots:
        cx, cy = M + (gx - minx + 0.5) * S, M + (gy - miny + 0.5) * S
        r, g, b = color((gy - miny) / max(maxy - miny, 1))
        for y in range(int(cy - R - 1), int(cy + R + 2)):
            row = rows[y]
            for x in range(int(cx - R - 1), int(cx + R + 2)):
                A = int(max(0.0, min(1.0, R + 0.5 - math.hypot(x + 0.5 - cx, y + 0.5 - cy))) * 255)
                if A > row[x * 4 + 3]:
                    row[x * 4:x * 4 + 4] = bytes((r, g, b, A))
    write_png(os.path.join(out, "kayon.png"), W, H, rows)


def main():
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--bars-only":
        out = args[1]
        os.makedirs(out, exist_ok=True)
    elif len(args) == 2:
        out = args[1]
        os.makedirs(out, exist_ok=True)
        render_kayon(args[0], out)
    else:
        sys.exit(__doc__)
    gradient_bar(os.path.join(out, "bar-gradient.png"))
    solid(os.path.join(out, "bar-bg.png"), (0x2B, 0x1A, 0x0E))
    print("Plymouth assets written to", out)


if __name__ == "__main__":
    main()
