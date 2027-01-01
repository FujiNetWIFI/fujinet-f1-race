#!/usr/bin/env bash
# gates.sh -- the 7800 client's checks that need no server: the test build
# in MAME (its 7800, the FujiNet cartridge), against the server's own Go.
#
#   tools/a78sim/gates.sh [OUTDIR]      (A78SIM_SYSTEM=a7800p: a PAL console, for the car
#                                        and the pace: the picture's colours are a 60 Hz one's)
#
#   the picture  the car stood at 272 places round the three circuits, with
#                other cars about it at some; the 176 lines under the words
#                must be the reference's, pixel for pixel (server/cmd/
#                a78check), and nothing may be written to a list on show
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum
#   the pace     a lap and more driven flat out, seven other cars on the
#                road, lapped again and again: a frame made for nearly
#                every frame shown (99 in 100), never two shown again in a
#                row
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/gates-a78}")
SIM="python3 $HERE/tools/a78sim/a78sim.py $HERE/r2r/atari7800-test/f1.a78 $HERE/build/a78-test/f1.map"
export A78SIM_SECONDS=3000
mkdir -p "$OUT"
( cd "$HERE" && make atari7800 TEST=1 > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
fail=0

if [ "${A78SIM_SYSTEM:-a7800}" = a7800 ]; then
    echo "== the picture"
    ( cd "$HERE/server" && go run ./cmd/a78check -script "$OUT/places.txt" )
    $SIM "$OUT/places.txt" "$OUT" > "$OUT/places.log" 2>&1 || fail=1
    grep guard "$OUT/places.log" || fail=1
    ( cd "$HERE/server" && go run ./cmd/a78check -shots "$OUT" ) | tail -5 || fail=1
    rm -f "$OUT"/p[0-9][0-9][0-9].png
fi

echo "== the car"
printf 'wait 700\npoke test_cmd 1\nuntil test_done 1 20000\npeek test_sum 2\n' > "$OUT/car.txt"
$SIM "$OUT/car.txt" "$OUT" > "$OUT/car.log" 2>&1 || fail=1
got=$(grep "^test_sum" "$OUT/car.log" | awk '{print tolower($3 $2)}')
want=$(cd "$HERE/server" && grep -o 'const want = 0x[0-9a-f]*' internal/car/car_test.go | tail -1 | sed 's/.*0x//')
if [ "$got" = "$want" ]; then echo "the drive's sum is $got, as the server's"; else echo "the drive's sum is $got, the server's $want"; fail=1; fi

echo "== the pace"
for track in 0 1 2; do
    {
        echo "wait 700"; echo "poke test_track $track"; echo "poke test_cmd 4"
        for n in 1 2 3; do echo "wait 150"; echo "pad d"; echo "wait 4"; echo "pad -"; done
        # seven other cars a little slower than ours, strung out in front: they are caught and passed, round and round
        for k in 0 1 2 3 4 5 6; do
            sp=$((9000 + 500 * k))
            echo "poke o_seat+$k $((k + 1))"; echo "poke o_slice_lo+$k $((40 + 9 * k))"; echo "poke o_slice_hi+$k 0"
            echo "poke o_lat+$k $(( (k * 37 + 226) % 256 ))"; echo "poke o_speed_lo+$k $((sp % 256))"; echo "poke o_speed_hi+$k $((sp / 256))"
        done
        echo "poke o_n 7"
        echo "trace pace$track.csv dsp_flips dsp_flips+1 spr_total"
        echo "wait 6000"; echo "trace off"; echo "guard"
    } > "$OUT/pace$track.txt"
    $SIM "$OUT/pace$track.txt" "$OUT" > "$OUT/pace$track.log" 2>&1 || fail=1
    grep -q "guard: 0 " "$OUT/pace$track.log" || { grep guard "$OUT/pace$track.log"; fail=1; }
    python3 - "$OUT/pace$track.csv" $track <<'PY' || fail=1
import sys
rows = [[int(x, 16) for x in l.strip().split(",")] for l in open(sys.argv[1]) if l.strip()]
flips = [r[0] | r[1] << 8 for r in rows]
made = (flips[-1] - flips[0]) & 0xFFFF
worst = run = 0
for i in range(1, len(rows)):
    run = run + 1 if flips[i] == flips[i - 1] else 0
    worst = max(worst, run)
print("circuit %s: %d frames made in %d shown; %d shown again in a row at the most; %d slots of pictures at the most" %
      (sys.argv[2], made, len(rows) - 1, worst, max(r[2] for r in rows)))
sys.exit(0 if made >= (len(rows) - 1) * 0.99 and worst <= 1 else 1)
PY
done
exit $fail
