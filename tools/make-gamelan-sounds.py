#!/usr/bin/env python3
"""make-gamelan-sounds.py: synthesize soft slendro metallophone sounds (no samples, no licenses).
Usage: make-gamelan-sounds.py <outdir>   -> login.wav logout.wav notify.wav switch.wav"""
import math
import os
import struct
import sys
import wave

RATE = 44100
BASE = 293.66                              # D4
CENTS = [0, 240, 480, 720, 960]            # slendro, 5 tones per octave
PARTIALS = [(1.0, 1.00, 1.00), (2.756, 0.30, 0.55), (5.404, 0.16, 0.30), (8.933, 0.07, 0.18)]

SOUNDS = {
    "login":  ([(0.00, 1, 0, 1.2, 1.0), (0.30, 3, 0, 1.2, 1.0), (0.60, 5, 0, 1.3, 1.0), (0.95, 2, 1, 2.0, 0.9)], 2.95, 0.34),
    "logout": ([(0.00, 5, 0, 1.0, 1.0), (0.28, 3, 0, 1.0, 1.0), (0.56, 1, 0, 1.8, 1.0)], 2.36, 0.30),
    "notify": ([(0.00, 3, 1, 0.9, 1.0), (0.16, 5, 1, 1.2, 1.0)], 1.36, 0.30),
    "switch": ([(0.00, 2, 1, 0.28, 1.0)], 0.28, 0.20),
}


def render(notes, total, peak):
    n = int((total + 0.2) * RATE)
    buf = [0.0] * n
    for start, deg, octave, dur, gain in notes:
        f = BASE * 2 ** (CENTS[deg - 1] / 1200.0) * 2 ** octave
        i0 = int(start * RATE)
        count = min(int(dur * RATE), n - i0)
        for k in range(count):
            t = k / RATE
            env = min(1.0, t / 0.004) * min(1.0, (count - k) / (0.03 * RATE))
            s = 0.0
            for ratio, amp, dec in PARTIALS:
                tau = max(0.05, dur * 0.38 * dec)
                v = math.sin(2 * math.pi * f * ratio * t)
                if ratio == 1.0:
                    v += 0.5 * math.sin(2 * math.pi * (f + 1.1) * t)     # gentle "ombak" shimmer
                s += amp * math.exp(-t / tau) * v
            buf[i0 + k] += gain * env * s
    top = max(abs(x) for x in buf) or 1.0
    return [int(max(-1.0, min(1.0, x * peak / top)) * 32767) for x in buf]


def save(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", s) for s in samples))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, (notes, total, peak) in SOUNDS.items():
        save(os.path.join(out, name + ".wav"), render(notes, total, peak))
    print("sounds written to", out)


if __name__ == "__main__":
    main()
