#!/usr/bin/env bash
# cost.sh -- live: the timer's ticks when the link's step is come to, when it
# is done and when the overscan is waited out, by what the link was at.
# RIG=a26-auto: the rig's hands drive (rate.sh builds it).
cd "$(dirname "$0")/../.."
D=build/${RIG:-a26-live}
at(){ grep -oE "\b$2 : +[0-9A-F]+ C" $D/$1.lst | grep -oE '[0-9A-F]{4}' | tail -1; }
LOW=99 SECS=100 ROM=$PWD/$D/spike.bin tools/a26/rig.sh build/a26-cost r200 KF10 r420 bB:$(at swin SW2) bB:$(at swin WN1) b0:$(at sboot OVW) q${1:-4000}
python3 - $(at swin SW2) $(at swin WN1) $(at sboot OVW) <<'PY'
import collections, re, sys
sw, wn, ov = [int(x, 16) for x in sys.argv[1:]]
at = {}
for line in open("build/a26-live/sboot.lst"):
    for name, v in re.findall(r"\b([A-Z][A-Z0-9]*) : +([0-9A-F]{2}) -", line): at[name] = int(v, 16)
first = []
have, cost, rest = (collections.defaultdict(list) for _ in range(3))
last = None
for l in open("build/a26-cost/probe.txt", errors="replace"):
    m = re.search(r"ODD (\d+) lines, frame (\d+): pc \w+:(\w+) ([0-9A-F]+)", l)
    if not m: continue
    t, f, pc, ram = int(m[1]), int(m[2]), int(m[3], 16), bytes.fromhex(m[4][:256])
    t = -1 if t == 999 else t
    st = ram[at["NSTATE"] - 0x80]
    if pc in (sw, wn) and last and last[0] == f and last[3] == sw: cost[last[2], st].append(last[1] - t)
    if pc == sw: have[st].append(t)
    if pc == sw and not (last and last[0] == f and last[3] == sw): first.append((f, t))
    if pc == ov and last and last[3] == wn: rest[f % 2].append(last[1] - t)
    last = (f, t, st, pc)
h = lambda v: "%4d times, least %2d mid %2d most %2d" % (len(v), min(v), sorted(v)[len(v)//2], max(v))
fh = collections.Counter(t for _, t in first)
print('at first, ticks: frames', sorted(fh.items()))
for k in sorted(have): print("there at %02X: %s" % (k, h(have[k])))
for k in sorted(cost): print("step %02X>%02X: %s" % (*k, h(cost[k])))
for k in sorted(rest): print("words' letter and home, frame %d: %s" % (k, h(rest[k])))
PY
