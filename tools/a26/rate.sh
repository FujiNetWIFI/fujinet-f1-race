#!/usr/bin/env bash
# rate.sh -- how often our car's word goes, and a moment comes, in a live
# race with the rig's hands: the link's cells looked at every frame.
cd "$(dirname "$0")/../.."
LINKED=1 RIGAUTO=1 OUT=build/a26-auto tools/a26/spike.sh 2>&1 | grep 'error\|past' && exit 1
A(){ grep -ohE "\b$1 : +[0-9A-F]+ -" build/a26-auto/s{net,boot}.lst | head -1 | awk '{print $3}'; }
T=$(for i in $(seq ${1:-900}); do echo "r1 x$(A FNSEQ),9 x$(A OFRAC),1"; done)
SECS=60 ROM=$PWD/build/a26-auto/spike.bin tools/a26/rig.sh build/a26-rate r200 KF10 r600 $T
python3 - <<'PY'
import re
q, st = [], []
for l in open("build/a26-rate/probe.txt", errors="replace"):
    m = re.search(r"MEM 00[0-9A-F]{2}: ((?:[0-9A-F]{2} ?){9})", l)
    if m:
        b = [int(x, 16) for x in m[1].split()]
        st.append(b[1]); q.append(b[5])
says = [i for i in range(1, len(q)) if q[i] < q[i-1]]
moms = [i for i in range(1, len(st)) if st[i] == 3 and st[i-1] != 3 or st[i] >= 0x10 and st[i] < 0x15 and not 3 <= st[i-1] < 0x15 and st[i-1] != 3]
gap = [b - a for a, b in zip(says, says[1:])]
print("%d frames: our word every %.1f frames (most %d); a moment every %.1f" % (len(q), len(q)/max(1,len(says)), max(gap or [0]), len(q)/max(1,len(moms))))
PY
grep -o 'LINES [0-9]*: [0-9]* frames' build/a26-rate/probe.txt
