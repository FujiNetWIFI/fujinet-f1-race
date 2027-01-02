#!/usr/bin/env bash
# gates.sh -- the Apple IIgs client's checks that need no server: the test
# build in GSplus's core (tools/gssim), flat out, against the server's own
# Go.
#
#   tools/gssim/gates.sh [OUTDIR]
#
#   the picture  the car stood at some 300 places round the three circuits,
#                with other cars about it at some; the lines under the words
#                must be the model's, pixel for pixel (server/cmd/gscheck)
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum
#   the pace     35 seconds driven on each circuit: alone, with seven cars
#                strung out in front, with seven in a bunch: pictures a
#                second, and the slowest half second
#   the long way sixteen drives of 20000 frames: it is still there at the end
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
cd "$HERE"
OUT=$(realpath -m "${1:-$HERE/build/gates-gs}")
mkdir -p "$OUT"
make apple2gs TEST=1 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 || { tail -n 20 "$OUT/build.log"; exit 1; }
go build -C server -o "$OUT/gscheck" ./cmd/gscheck
echo "wait 1" > "$OUT/one.txt"; tools/gssim/test.sh "$OUT/one.txt" "$OUT/one" > /dev/null    # (the rig and its ROM are there)
fail=0
for i in 0 1 2; do
    ( D="$OUT/places$i"; rm -rf "$D"; mkdir -p "$D"
      "$OUT/gscheck" -script "$D/in.txt" -part $i/3 > /dev/null
      tools/gssim/test.sh "$D/in.txt" "$D" > /dev/null
      "$OUT/gscheck" -shots "$D" -part $i/3 > "$D/res.txt" 2>&1 || true ) &
done
printf 'wait 200\npoke @test_cmd 1\nuntil @test_done 1 9000\npeek @test_sum 2\n' > "$OUT/car.txt"
tools/gssim/test.sh "$OUT/car.txt" "$OUT/car" > /dev/null &
for t in 0 1 2; do for pack in 0 7 135; do
    {
        printf 'wait 200\npoke @test_track %d\npoke @test_cmd 4\nwait 30\npoke @race_pack %d\npoke @race_auto 1\nwait 240\n' $t $pack
        for n in $(seq 70); do echo "wait 30"; echo "peek @race_drawn 2"; done
    } > "$OUT/pace-$t-$pack.txt"
    tools/gssim/test.sh "$OUT/pace-$t-$pack.txt" "$OUT/pace-$t-$pack" > /dev/null &
done; done
wait
for i in $(seq 16); do
    { printf 'wait 200\npoke @test_track %d\npoke @test_cmd 4\nwait %d\n' $((i % 3)) $((30 + i * 7))
      printf 'poke @race_pack %d\npoke @race_auto 1\nwait 20000\n' $(( (i % 4 == 0) * 7 + (i % 4 == 1) * 135 + (i % 4 == 2) * 131 )); } > "$OUT/long$i.txt"
    tools/gssim/test.sh "$OUT/long$i.txt" "$OUT/long$i" > /dev/null &
done
wait
for i in 0 1 2; do
    tail -n 1 "$OUT/places$i/res.txt"
    grep -q ", 0 wrong" "$OUT/places$i/res.txt" || { head -n 5 "$OUT/places$i/res.txt"; fail=1; }
done
want=$(grep -o 'const want = 0x[0-9a-f]*' server/internal/car/car_test.go | tail -n 1 | sed 's/.*0x//')
got=$(grep "^peek" "$OUT/car/gsrig.out" | awk '{print tolower($4 $3)}')
echo "the car: $got, the server's $want"; [ "$got" = "$want" ] || fail=1
python3 - "$OUT" <<'PY' || fail=1
import re, sys
bad = 0
for pack, what in ((0, "alone"), (7, "seven strung out"), (135, "seven in a bunch")):
    for t in range(3):
        v = [int(b + a, 16) for a, b in re.findall(r"peek \S+: (\w\w) (\w\w)", open("%s/pace-%d-%d/gsrig.out" % (sys.argv[1], t, pack)).read())]
        d = [(y - x) & 0xFFFF for x, y in zip(v, v[1:])]
        if len(d) != 69:
            print("circuit %d, %s: it did not get to the end" % (t, what)); bad = 1; continue
        print("circuit %d, %s: %.0f pictures a second, the slowest half second %d" % (t, what, 2 * sum(d) / len(d), 2 * min(d)))
        bad |= 2 * sum(d) / len(d) < 28
sys.exit(bad)
PY
n=$(grep -l "^done" "$OUT"/long*/gsrig.out | wc -l); echo "the long way: $n of 16 there at the end"; [ "$n" = 16 ] || fail=1
exit $fail
