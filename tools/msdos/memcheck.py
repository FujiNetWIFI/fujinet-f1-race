#!/usr/bin/env python3
"""memcheck.py BUILDDIR -- each DOS program's memory (from wlink's maps):
code, DGROUP (data, bss, stack) and what it needs to load; fails a program
whose DGROUP is past 64K, and F1JR when a PCjr of 128K would not load it:
DOS 2.1, FUJINET.SYS and COMMAND.COM end at 96Fh
there, the screen's 16K begins at 1C00h."""
import os
import re
import sys

def sizes(path):
    """the map's segment sizes by class, and the memory needed"""
    text = open(path, errors="replace").read()
    code = data = far = 0
    for m in re.finditer(r"^(\S+)\s+(\S+)\s+(\S+)\s+([0-9a-f]{4}):([0-9a-f]{4})\s+([0-9a-f]+)\s*$", text, re.M):
        seg, cls, grp, _, _, size = m.groups()
        n = int(size, 16)
        if cls.upper() == "CODE":
            code += n
        elif grp == "DGROUP":
            data += n
        else:
            far += n
    need = re.search(r"Memory size:\s+([0-9a-f]+)", text)
    return code, data, far, int(need.group(1), 16) if need else 0

JR_MAX = (0x1C00 - 0x96F) * 16
bad = 0
d = sys.argv[1]
for name in ("f1", "f1jr", "f1vga"):
    m = os.path.join(d, name + ".map")
    if not os.path.exists(m):
        continue
    code, data, far, need = sizes(m)
    flag = ""
    if data > 0x10000:
        flag = "  DGROUP OVER 64K"
        bad = 1
    if name == "f1jr" and need > JR_MAX:
        flag = "  TOO BIG FOR A PCJR OF 128K (%d)" % JR_MAX
        bad = 1
    print("%-8s code %6d  data %6d  pictures %6d  load %6d%s" % (name.upper(), code, data, far, need, flag))
sys.exit(bad)
