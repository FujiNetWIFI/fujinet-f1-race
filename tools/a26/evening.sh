#!/usr/bin/env bash
# evening.sh OUTDIR -- a whole evening live: the room, qualifying, the grid,
# the race, the result, the room again, and a second race, the rig's hands
# driving (RIGAUTO=1). Frames by length, and pictures along the way.
cd "$(dirname "$0")/../.."
A(){ grep -ohE "\b$1 : +[0-9A-F]+ -" build/a26-auto/s{net,boot}.lst | head -1 | awk '{print $3}'; }
O=${1:-build/a26-evening}; rm -f "$O"/*.ppm "$O/sheet.png"; S="x$(A NF),4 x$(A CSLICE),12 x$(A OSLICE),8"
T="r220 sa0 r1 sb0 KF10"
for n in $(seq 1 ${SHOTS:-14}); do T="$T r600 sa$n r1 sb$n $S"; done
SECS=${SECS:-420} ROM=$PWD/build/a26-auto/spike.bin tools/a26/rig.sh "$O" $T KF10 r600 sa98 r1 sb98 $S r900 sa99 r1 sb99 $S
grep -o 'LINES [0-9]*: [0-9]* frames\|MEM.*' "$O/probe.txt"
python3 tools/a26/odd.py "$O/probe.txt" | head -5
python3 - "$O" <<'PY'
import glob, os, sys
from PIL import Image
o = sys.argv[1]
ims = []
for a in sorted(glob.glob(o + "/a[0-9]*.ppm"), key=lambda p: int("".join(c for c in os.path.basename(p) if c.isdigit()))):
    b = os.path.join(o, "b" + os.path.basename(a)[1:])
    x, y = Image.open(a).convert("RGB"), Image.open(b).convert("RGB")
    px, py, out = x.load(), y.load(), x.copy()
    q = out.load()
    for r in range(175, x.size[1]):          # (the words: half of each letter a frame)
        for c in range(x.size[0]):
            q[c, r] = max(px[c, r], py[c, r])
    ims.append(out.resize((320, 342)))
w = 5
sheet = Image.new("RGB", (w * 324, ((len(ims) + w - 1) // w) * 346))
for i, im in enumerate(ims):
    sheet.paste(im, (i % w * 324, i // w * 346))
sheet.save(o + "/sheet.png")
PY
