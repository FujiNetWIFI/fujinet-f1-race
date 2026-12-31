#!/usr/bin/env python3
"""xrgb2png.py FILE.xrgb [...] -- gorun's pictures (a width and a height, a
32-bit word each, then the pixels: XRGB, a word each) as PNGs beside them."""
import struct
import subprocess
import sys

for f in sys.argv[1:]:
    d = open(f, "rb").read()
    w, h = struct.unpack("<II", d[:8])
    px = d[8:8 + 4 * w * h]
    subprocess.run(["magick", "-size", "%dx%d" % (w, h), "-depth", "8", "bgra:-", "-alpha", "off", f[:-5] + ".png"],
                   input=px, check=True)
