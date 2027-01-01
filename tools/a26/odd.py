#!/usr/bin/env python3
"""odd.py PROBE.TXT... -- the frames that were not 262 lines, by what the
link was at when they ended (NSTATE) and the frame's parity."""
import collections, re, sys
at = {}
for line in open("build/a26-live/sboot.lst"):
    for name, v in re.findall(r"\b([A-Z][A-Z0-9]*) : +([0-9A-F]{2}) -", line):
        at[name] = int(v, 16)
count = collections.Counter()
for path in sys.argv[1:]:
    for line in open(path, errors="replace"):
        m = re.search(r"ODD (\d+) lines, frame (\d+): pc (\S+) ([0-9A-F]+)", line)
        if m and int(m[2]) > 260:
            b = bytes.fromhex(m[4][:256])
            g = lambda n: b[at[n] - 0x80]
            count[m[1], "state %02X" % g("NSTATE"), "wait %d" % min(2, g("LTMO")), "even" if g("MFRAME") % 2 == 0 else "odd",
                  "quiet %d" % min(12, g("LQUIET")), "slices %d" % g("WAHEAD")] += 1
for k, v in count.most_common(20):
    print(v, *k)
