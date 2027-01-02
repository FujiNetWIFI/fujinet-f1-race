#!/usr/bin/env python3
"""engcmp.py DIR -- where the PC's picture (SCR.BIN, engdos.exe N) is not
the model's (ORD.BIN.scr, vgacheck -dump N): the lines, and their bytes."""
import sys

got = open(sys.argv[1] + "/SCR.BIN", "rb").read()
want = open(sys.argv[1] + "/ORD.BIN.scr", "rb").read()
bad = 0
for y in range(200):
    o = (y & 1) * 8192 + (y >> 1) * 80
    d = [x for x in range(80) if o + x < len(got) and got[o + x] != want[o + x]]
    if d:
        bad += 1
        print("line %3d (%3d from the lowest): bytes %s: %s for %s" % (
            y, 199 - y, d[:10], " ".join("%02x" % got[o + x] for x in d[:10]), " ".join("%02x" % want[o + x] for x in d[:10])))
print(bad, "lines")
