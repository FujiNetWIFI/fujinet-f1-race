#!/usr/bin/env python3
"""prof.py PROF.BIN MAP [N] -- engdos.exe's samples by function."""
import re
import struct
import sys

d = open(sys.argv[1], "rb").read()
h = struct.unpack("<%dH" % (len(d) // 2), d)
syms = sorted((int(o, 16), n) for s, o, n in re.findall(
    r"^([0-9a-f]{4}):([0-9a-f]{4})[+*]?\s+(\S+)\s*$", open(sys.argv[2]).read(), re.M) if s == "0000")
total, by = sum(h), {}
for k, n in enumerate(h):
    if n:
        name = "?"
        for o, s in syms:
            if o <= k * 16 + 15:
                name = s
        by[name] = by.get(name, 0) + n
if len(sys.argv) > 4:          # ...and by address, for a name
    base = next(o for o, s in syms if s == sys.argv[4])
    for k, n in enumerate(h):
        if n and base <= k * 16 < base + 0xA00:
            print("   +%04x %5.1f%%" % (k * 16 - base, 100 * n / total))
for name, n in sorted(by.items(), key=lambda i: -i[1])[:int(sys.argv[3]) if len(sys.argv) > 3 else 20]:
    print("%5.1f%%  %s" % (100 * n / total, name))
