#!/usr/bin/env bash
# pace.sh -- how many pictures a second the Apple II makes: the test build,
# driven round each circuit for twenty seconds, alone and with four cars in
# a bunch in front; and that its clock keeps the machine's time.
#
#   MODE=d|h|n|2 tools/a2rig/pace.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
export DISK=$HERE/r2r/apple2-test/f1.po
case ${MODE:-d} in d|n) k=d ;; *) k=h ;; esac
export LBL=$HERE/build/apple2-test/$k/f1.lbl FAST=1 TAIL=200
TAG=-pace; . "$HERE/tools/a2rig/mode.sh"
OUT=$(realpath -m "${1:-$HERE/build/pace-a2$MODE}"); mkdir -p "$OUT"
{
    boot
    for t in 0 1 2; do for pack in 0 132; do
        printf 'poke @race_auto 0\npoke @race_pack 0\npoke @test_track %d\npoke @test_cmd 4\nwait 240\npoke @race_pack %d\npoke @race_auto 1\nwait 300\n' $t $pack
        for n in $(seq 21); do echo "peek @race_drawn 2"; echo "peek @frame_count 2"; echo "wait 60"; done
        echo "snap p$t-$pack"
    done; done
} > "$OUT/pace.txt"
TAIL=400 "$HERE/tools/a2rig/rig.sh" "$OUT/pace.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
python3 - "$OUT/a2rig.out" "$MODE" <<'PY'
import re, sys
v = [int(b + a, 16) for a, b in re.findall(r"peek \S+: (\w\w) (\w\w)", open(sys.argv[1]).read())]
if len(v) != 6 * 42:
    print("%s: it did not get to the end (%d)" % (sys.argv[2], len(v))); sys.exit(1)
out = []
for i in range(6):
    p = v[i * 42:i * 42 + 42]
    d = [(b - a) & 0xFFFF for a, b in zip(p[::2], p[2::2])]
    c = (p[-1] - p[1]) & 0xFFFF
    out.append("circuit %d %s: %.1f a second (the slowest %d), clock %+.1f%%" % (i // 2, "four cars" if i & 1 else "alone", sum(d) / 20, min(d), c / 12 - 100))
print(sys.argv[2] + ": " + ("\n" + sys.argv[2] + ": ").join(out))
PY
