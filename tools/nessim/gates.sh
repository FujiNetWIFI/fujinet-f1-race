#!/usr/bin/env bash
# gates.sh -- the NES client's checks that need no server: the test build
# in FujiNet Go NES's core (tools/nessim/nesrun), against the server's own
# Go. On each kind of console: NTSC, PAL, and a Dendy (REGIONS="ntsc": one).
#
#   tools/nessim/gates.sh [OUTDIR]
#
#   the picture  the car stood at 290 places round the three circuits, with
#                other cars about it at some; the lines under the words
#                must be the model's, pixel for pixel (server/cmd/nescheck);
#                and no write the PPU could not take, the timed loop's own
#                apart
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum
#   the pace     a lap and more driven, four other cars on the road,
#                lapped again and again: a frame made for nearly every
#                frame shown (99 in 100), never two shown again in a row
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/gates-nes}")
REGIONS=${REGIONS:-ntsc pal dendy}
mkdir -p "$OUT"
( cd "$HERE" && make nes TEST=1 > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
[ -x "$HERE/tools/nessim/nesrun" ] || "$HERE/tools/nessim/build.sh"
export NESRUN_SPLIT=$(sh "$HERE/tools/nessim/split.sh" "$HERE/build/nes-test/f1.map")
SIM="$HERE/tools/nessim/nesrun $HERE/r2r/nes-test/f1.nes $HERE/build/nes-test/f1.map"
fail=0
( cd "$HERE/server" && go run ./cmd/nescheck -script "$OUT/places.txt" ) > /dev/null
printf 'wait 60\npoke _test_cmd 1\nuntil _test_done 1 20000\npeek _test_sum 2\n' > "$OUT/car.txt"
want=$(cd "$HERE/server" && grep -o 'const want = 0x[0-9a-f]*' internal/car/car_test.go | tail -1 | sed 's/.*0x//')
for track in 0 1 2; do
    {
        echo "wait 60"; echo "poke _test_track $track"; echo "poke _test_cmd 4"
        for n in 1 2 3; do echo "wait 150"; echo "pad 2"; echo "wait 4"; echo "pad 0"; done
        # four other cars a little slower than ours, strung out in front: they are caught and passed, round and round
        for k in 0 1 2 3; do
            sp=$((9000 + 500 * k))
            echo "poke _o_seat+$k $((k + 1))"; echo "poke _o_slice_lo+$k $((40 + 9 * k))"; echo "poke _o_slice_hi+$k 0"
            echo "poke _o_lat+$k $(( (k * 37 + 226) % 256 ))"; echo "poke _o_speed_lo+$k $((sp % 256))"; echo "poke _o_speed_hi+$k $((sp / 256))"
        done
        echo "poke _o_n 4"
        for n in $(seq 6001); do echo "wait 1"; echo "peek _race_drawn 2"; done
    } > "$OUT/pace$track.txt"
done
for reg in $REGIONS; do
    export NESRUN_REGION=$reg
    echo "== $reg: the picture"
    mkdir -p "$OUT/$reg"
    $SIM "$OUT/places.txt" "$OUT/$reg" > "$OUT/$reg/places.log" 2>&1 || fail=1
    grep "ppuguard: [0-9]* writes" "$OUT/$reg/places.log" || fail=1
    ( cd "$HERE/server" && go run ./cmd/nescheck -shots "$OUT/$reg" ) | tail -3 || fail=1
    rm -f "$OUT/$reg"/p[0-9][0-9][0-9].raw

    echo "== $reg: the car"
    $SIM "$OUT/car.txt" "$OUT/$reg" > "$OUT/$reg/car.log" 2>&1 || fail=1
    got=$(grep "^_test_sum" "$OUT/$reg/car.log" | awk '{print tolower($3 $2)}')
    if [ "$got" = "$want" ]; then echo "the drive's sum is $got, as the server's"; else echo "the drive's sum is $got, the server's $want"; fail=1; fi

    echo "== $reg: the pace"
    for track in 0 1 2; do
        $SIM "$OUT/pace$track.txt" "$OUT/$reg" > "$OUT/$reg/pace$track.log" 2>&1 || fail=1
        grep -q "ppuguard: 0 writes" "$OUT/$reg/pace$track.log" || { grep ppuguard "$OUT/$reg/pace$track.log" | tail -1; fail=1; }
        python3 - "$OUT/$reg/pace$track.log" $track <<'PY' || fail=1
import re, sys
made = [int(m[2], 16) << 8 | int(m[1], 16) for m in re.finditer(r"_race_drawn: (\w\w) (\w\w)", open(sys.argv[1]).read())]
worst = run = 0
for i in range(1, len(made)):
    run = run + 1 if made[i] == made[i - 1] else 0
    worst = max(worst, run)
n = (made[-1] - made[0]) & 0xFFFF
print("circuit %s: %d frames made in %d shown; %d shown again in a row at the most" % (sys.argv[2], n, len(made) - 1, worst))
sys.exit(0 if n >= (len(made) - 1) * 0.99 and worst <= 1 else 1)
PY
    done
done
exit $fail
