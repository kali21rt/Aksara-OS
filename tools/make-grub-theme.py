#!/usr/bin/env python3
"""make-grub-theme.py: build the Aksara OS GRUB theme (floating rounded menu, Kayon palette).
Usage: make-grub-theme.py <outdir> <title> <version> [kayon.png]"""
import math
import os
import struct
import sys
import zlib

BG_TOP, BG_BOT = (0x1A, 0x0F, 0x08), (0x24, 0x14, 0x0B)
GOLD, COPPER = (0xD6, 0xBE, 0x50), (0xD6, 0x76, 0x1E)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def png_write(path, w, h, rows, alpha=True):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)


def png_read(path):
    """Minimal PNG reader: 8-bit RGB/RGBA, non-interlaced. Returns (w, h, rows of RGBA bytearrays)."""
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, idat, hdr = 8, b"", None
    while pos < len(data):
        n = struct.unpack(">I", data[pos:pos + 4])[0]
        tag, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if tag == b"IHDR":
            hdr = struct.unpack(">IIBBBBB", body)
        elif tag == b"IDAT":
            idat += body
        elif tag == b"IEND":
            break
    w, h, depth, ctype, _, _, interlace = hdr
    if depth != 8 or interlace != 0 or ctype not in (2, 6):
        raise ValueError("need 8-bit RGB/RGBA, non-interlaced PNG")
    bpp = 4 if ctype == 6 else 3
    raw, stride, p, prev, rows = zlib.decompress(idat), w * bpp, 0, bytearray(w * bpp), []
    for _ in range(h):
        ft = raw[p]
        line = bytearray(raw[p + 1:p + 1 + stride])
        p += 1 + stride
        for i in range(stride):
            left = line[i - bpp] if i >= bpp else 0
            up = prev[i]
            ul = prev[i - bpp] if i >= bpp else 0
            if ft == 1:
                line[i] = (line[i] + left) & 255
            elif ft == 2:
                line[i] = (line[i] + up) & 255
            elif ft == 3:
                line[i] = (line[i] + ((left + up) >> 1)) & 255
            elif ft == 4:
                line[i] = (line[i] + paeth(left, up, ul)) & 255
        rows.append(line)
        prev = line
    if bpp == 3:
        rows = [bytearray(b for i in range(w) for b in (r[i * 3], r[i * 3 + 1], r[i * 3 + 2], 255)) for r in rows]
    return w, h, rows


def scale_to_height(w, h, rows, th):
    tw = max(1, round(w * th / h))
    acc = [[0.0] * (4 * tw) for _ in range(th)]
    cnt = [[0] * tw for _ in range(th)]
    for y in range(h):
        ty = min(th - 1, y * th // h)
        row, arow, crow = rows[y], acc[ty], cnt[ty]
        for x in range(w):
            tx = min(tw - 1, x * tw // w)
            i, j, a = x * 4, tx * 4, rows[y][x * 4 + 3]
            arow[j] += row[i] * a
            arow[j + 1] += row[i + 1] * a
            arow[j + 2] += row[i + 2] * a
            arow[j + 3] += a
            crow[tx] += 1
    out = []
    for ty in range(th):
        o = bytearray(tw * 4)
        for tx in range(tw):
            j, a = tx * 4, acc[ty][tx * 4 + 3]
            if a > 0:
                o[j], o[j + 1], o[j + 2] = int(acc[ty][j] / a), int(acc[ty][j + 1] / a), int(acc[ty][j + 2] / a)
                o[j + 3] = int(a / cnt[ty][tx])
        out.append(o)
    return tw, th, out


def mix(a, b, t):
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))


def background(path, logo):
    w, h = 1280, 720
    rows = []
    for y in range(h):
        base = mix(BG_TOP, BG_BOT, y / (h - 1))
        lat = mix(base, COPPER, 0.07)
        row = bytearray()
        bb, lb = bytes(round(v) for v in base), bytes(round(v) for v in lat)
        for x in range(w):
            row += lb if ((x + y) % 96 < 2 or (x - y) % 96 < 2) else bb
        rows.append(row)
    if logo:
        try:
            lw, lh, lrows = png_read(logo)
            tw, th, srows = scale_to_height(lw, lh, lrows, 130)
            x0, y0 = (w - tw) // 2, 72
            for y in range(th):
                for x in range(tw):
                    a = srows[y][x * 4 + 3] / 255.0
                    if a <= 0:
                        continue
                    p = (x0 + x) * 3
                    for k in range(3):
                        rows[y0 + y][p + k] = int(rows[y0 + y][p + k] * (1 - a) + srows[y][x * 4 + k] * a)
        except Exception as e:
            print("WARNING: logo not placed in GRUB background: %s" % e, file=sys.stderr)
    png_write(path, w, h, rows, alpha=False)


def side_bar(outdir, color=(0xA8, 0x74, 0x4A), w=3):
    """Selected item: a thin copper bar on the left; every other piece is transparent."""
    on = bytes(color) + b"\xff"
    off = b"\x00\x00\x00\x00"
    for name in ("nw", "n", "ne", "w", "c", "e", "sw", "s", "se"):
        px = on if name in ("nw", "w", "sw") else off
        png_write(os.path.join(outdir, "select_%s.png" % name), w, w, [px * w for _ in range(w)])


def pieces(prefix, outdir, R, fill, fill_a, border, border_a, bw, gradient=False):
    S = 3 * R
    canvas = []
    for y in range(S):
        row = []
        for x in range(S):
            px, py = x + 0.5, y + 0.5
            dx, dy = max(R - px, 0, px - 2 * R), max(R - py, 0, py - 2 * R)
            d = math.hypot(dx, dy) - R
            cov = max(0.0, min(1.0, 0.5 - d))
            if cov <= 0:
                row.append((0, 0, 0, 0))
                continue
            wb = max(0.0, min(1.0, d + bw + 0.5)) if bw else 0.0
            f = fill
            if gradient:
                t = 0.0 if x < R else (1.0 if x >= 2 * R else (x - R) / float(R))
                f = mix(GOLD, COPPER, t)
            col = mix(f, border, wb)
            alpha = (fill_a * (1 - wb) + border_a * wb) * cov
            row.append((round(col[0]), round(col[1]), round(col[2]), round(alpha * 255)))
        canvas.append(row)
    names = [["nw", "n", "ne"], ["w", "c", "e"], ["sw", "s", "se"]]
    for j in range(3):
        for i in range(3):
            rows = []
            for y in range(R):
                r = bytearray()
                for x in range(R):
                    r += bytes(canvas[j * R + y][i * R + x])
                rows.append(r)
            png_write(os.path.join(outdir, "%s_%s.png" % (prefix, names[j][i])), R, R, rows)


THEME = """# Aksara OS GRUB theme: floating menu, Kayon palette
desktop-image: "background.png"
desktop-color: "#17130f"
title-text: ""
message-font: "@FONT16@"
message-color: "#d8ccb4"
message-bg-color: "#241d17"
terminal-font: "@FONT16@"

+ label {
    left = 0
    top = 28%
    width = 100%
    align = "center"
    text = "@TITLE@"
    font = "@FONT24@"
    color = "#b49c62"
}

+ label {
    left = 0
    top = 34%
    width = 100%
    align = "center"
    text = "@VERSION@"
    font = "@FONT16@"
    color = "#a8744a"
}

+ boot_menu {
    left = 50%-190
    top = 41%
    width = 380
    height = 150
    item_font = "@FONT16@"
    item_color = "#7f6c52"
    selected_item_font = "@FONT16@"
    selected_item_color = "#d8ccb4"
    item_height = 32
    item_padding = 10
    item_spacing = 6
    icon_width = 0
    icon_height = 0
    item_icon_space = 0
    selected_item_pixmap_style = "select_*.png"
    scrollbar = false
}

+ progress_bar {
    id = "__timeout__"
    left = 50%-200
    top = 82%
    width = 400
    height = 6
    show_text = false
    bg_color = "#241d17"
    fg_color = "#b49c62"
    border_color = "#241d17"
    text_color = "#17130f"
}

+ label {
    id = "__timeout__"
    left = 0
    top = 86%
    width = 100%
    align = "center"
    text = "Booting in %d seconds"
    font = "@FONT16@"
    color = "#a8744a"
}

+ label {
    left = 0
    top = 93%
    width = 100%
    align = "center"
    text = "Arrow keys: select    Enter: boot    E: edit    C: command line"
    font = "@FONT16@"
    color = "#7f6c52"
}
"""


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    out, title, version = sys.argv[1], sys.argv[2], sys.argv[3]
    logo = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] and os.path.isfile(sys.argv[4]) else ""
    os.makedirs(out, exist_ok=True)
    background(os.path.join(out, "background.png"), logo)
    pieces("menu", out, 14, (0x20, 0x12, 0x0A), 0.93, COPPER, 0.85, 2)
    side_bar(out)
    text = THEME.replace("@TITLE@", title).replace("@VERSION@", version)
    with open(os.path.join(out, "theme.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    print("GRUB theme written to", out)


if __name__ == "__main__":
    main()
