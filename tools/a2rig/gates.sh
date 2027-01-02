#!/usr/bin/env bash
# gates.sh -- the Apple II clients' checks that need no server, for both
# programs and the four machines of mode.sh, against the server's own Go.
#
#   tools/a2rig/gates.sh [OUTDIR]      (NOBUILD=1: auto.sh has been run)
#
#   the picture  the engines of the two programs as they ship, in a 6502
#                (server/cmd/a2check): 610 places and 1800 pictures driven,
#                every byte the model's, and nothing written but the screen
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum, on each machine
#   the pace     pace.sh, on each machine
#   the long way a drive of 12000 frames on each circuit, other cars about
#                it, on each machine: it is still there at the end
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
cd "$HERE"
OUT=$(realpath -m "${1:-$HERE/build/gates-a2}")
mkdir -p "$OUT"
[ -n "${NOBUILD:-}" ] || tools/a2rig/auto.sh
go build -C server -o "$OUT/a2check" ./cmd/a2check
B=build/apple2
"$OUT/a2check" -lbl $B/h/f1.lbl $B/h/f1.main@0x6000 $B/h/f1.lc@0xD000 $B/h/f1.kerb@0x1A00 > "$OUT/hires.txt" 2>&1 &
"$OUT/a2check" -double -lbl $B/d/f1.lbl $B/d/f1.main@0x6000 $B/d/f1.lc@0xD000 $B/d/f1.auxl@0x0800@aux $B/d/f1.aux@0x6000@aux > "$OUT/double.txt" 2>&1 &
wait
one() {     # machine, what: a script of the test build's
    export MODE=$1 FAST=1 TAG=-$2 DISK=$HERE/r2r/apple2-test/f1.po
    case $1 in d|n) k=d ;; *) k=h ;; esac
    export LBL=$HERE/build/apple2-test/$k/f1.lbl
    . "$HERE/tools/a2rig/mode.sh"
    {
        boot
        if [ "$2" = car ]; then
            printf 'poke @test_cmd 1\nuntil @test_done 1 9000\npeek @test_sum 2\n'
        else
            for t in 0 1 2; do
                printf 'poke @race_auto 0\npoke @test_track %d\npoke @test_cmd 4\nwait 240\npoke @race_pack %d\npoke @race_auto 1\nwait 12000\npeek @race_drawn 2\nwait 60\npeek @race_drawn 2\n' $t $((t * 2 + 128))
            done
        fi
    } > "$OUT/$2-$1.txt"
    tools/a2rig/rig.sh "$OUT/$2-$1.txt" "$OUT/$2-$1" > "$OUT/$2-$1.log" 2>&1 || true
}
for m in d h n 2; do ( one $m car ) & done; wait
for m in d h n 2; do MODE=$m tools/a2rig/pace.sh "$OUT/pace-$m" > "$OUT/pace-$m.txt" 2>&1 & done; wait
for m in d h n 2; do ( one $m long ) & done; wait
fail=0
for w in hires double; do
    echo "the picture, $w: $(grep places "$OUT/$w.txt"); driven, $(grep -c ' 0 of 300 wrong' "$OUT/$w.txt") of 6 with none wrong"
    grep -q " 0 wrong" "$OUT/$w.txt" && [ "$(grep -c ' 0 of 300 wrong' "$OUT/$w.txt")" = 6 ] || fail=1
done
want=$(grep -o 'const want = 0x[0-9a-f]*' server/internal/car/car_test.go | tail -n 1 | sed 's/.*0x//')
for m in d h n 2; do
    got=$(grep "^peek" "$OUT/car-$m/a2rig.out" | awk '{print tolower($4 $3)}')
    echo "the car, $m: $got, the server's $want"; [ "$got" = "$want" ] || fail=1
done
cat "$OUT"/pace-?.txt; ! grep -q "not get" "$OUT"/pace-?.txt || fail=1
for m in d h n 2; do
    python3 - "$OUT/long-$m/a2rig.out" $m <<'PY' || fail=1
import re, sys
v = [int(b + a, 16) for a, b in re.findall(r"peek \S+: (\w\w) (\w\w)", open(sys.argv[1]).read())]
ok = len(v) == 6 and all((b - a) & 0xFFFF >= 4 for a, b in zip(v[::2], v[1::2]))
print("the long way, %s: %s" % (sys.argv[2], "still driving at the end of all three" if ok else "LOST: %s" % v))
sys.exit(not ok)
PY
done
exit $fail
