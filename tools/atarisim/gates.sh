#!/usr/bin/env bash
# gates.sh -- the Atari client's checks that need no server: the test build
# in asim (cycle-exact atari800), against the server's own Go.
#
#   tools/atarisim/gates.sh [OUTDIR]      (PAL=1: a PAL machine; K48=1: the 48K build;
#                                          A52=1: the 5200's)
#
#   the picture  the car stood at 225 places round the three circuits; the
#                176 lines under the words must be the reference's, pixel
#                for pixel (server/cmd/atcheck)
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum
#   the pace     a lap and more driven flat out, four other cars on the
#                road: a frame made for every frame shown
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/gates-atari}")
ASIM=$HERE/tools/atarisim/asim
# K48=1: the 48K 400/800's build, on an 800 (else the 64K one, on an 800XL);
# A52=1: the 5200's Super Cart, on a 5200 with Atari's BIOS (_cache/roms:
# tools/atarisim/Makefile's `roms`)
T=atari${K48:+48}
MACHINE=${K48:--xl}; MACHINE=${MACHINE#1}
MAP=$HERE/build/$T-test/f1.map
ATR=$HERE/r2r/$T-test/f1.atr
if [ -n "${A52:-}" ]; then
    T=atari5200
    MACHINE="-5200 $HERE/_cache/roms/5200.rom"
    MAP=$HERE/build/a52-test/f1.map
    ATR=$HERE/r2r/atari5200-test/f1.a52
fi
mkdir -p "$OUT"
( cd "$HERE" && make $T TEST=1 > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
sym() { python3 - "$MAP" "$1" <<'PY'
import re, sys
t = open(sys.argv[1]).read().split("Exports list by name:")[1].split("Exports list by value:")[0]
s = {n: int(a, 16) for n, a in re.findall(r"(\S+)\s+([0-9A-F]{6})\s+\S+", t)}
print("%04x" % s[sys.argv[2]])
PY
}
fail=0

echo "== the picture"
( cd "$HERE/server" && go run ./cmd/atcheck -map "$MAP" -script "$OUT/places.txt" )
"$ASIM" $MACHINE ${PAL:+-pal} "$ATR" "$OUT/places.txt" "$OUT" > "$OUT/places.log" 2>&1
grep -q CRASH "$OUT/places.log" && { echo "the Atari crashed"; fail=1; }
( cd "$HERE/server" && go run ./cmd/atcheck ${PAL:+-pal} ${K48:+-k48} -shots "$OUT" ) | tail -5 || fail=1
rm -f "$OUT"/p[0-9][0-9][0-9].mem

echo "== the car"
printf 'wait 300\npoke %s 1\nuntil %s 1 20000\npeek %s 2\n' "$(sym _test_cmd)" "$(sym _test_done)" "$(sym _test_sum)" > "$OUT/car.txt"
"$ASIM" $MACHINE "$ATR" "$OUT/car.txt" "$OUT" > "$OUT/car.log" 2>&1
got=$(grep -E "^$(sym _test_sum): " "$OUT/car.log" | awk '{print $3 $2}')
want=$(cd "$HERE/server" && grep -o 'const want = 0x[0-9a-f]*' internal/car/car_test.go | tail -1 | sed 's/.*0x//')
if [ "$got" = "$want" ]; then echo "the drive's sum is $got, as the server's"; else echo "the drive's sum is $got, the server's $want"; fail=1; fi

echo "== the pace"
# each circuit: three pulls back on the stick for the top gear, then a lap
# and more flat out. A frame must be made for every frame shown; what is
# left of the worst frame is told (a turn of the wait is 18 cycles), and
# whether any frame was still being written when the beam came back to the
# road.
drawn=$(sym _race_drawn); spare=$(sym _road_spare); late=$(sym _road_late); endl=$(sym _road_end)
for track in 0 1 2; do
    {
        echo "wait 300"
        echo "poke $(sym _test_track) $track"
        echo "poke $(sym _test_cmd) 4"
        for n in 1 2 3; do echo "wait 150"; echo "joy0 2"; echo "wait 4"; echo "joy0 0"; done
        # four other cars a little slower than ours, strung out in front: they are caught and passed, round and round
        for k in 0 1 2 3; do
            printf 'poke %x %x\npoke %x %x\npoke %x 0\npoke %x %x\npoke %x %x\npoke %x %x\n' \
                $((0x$(sym _o_seat) + k)) $((k + 1)) $((0x$(sym _o_slice_lo) + k)) $((40 + 9 * k)) $((0x$(sym _o_slice_hi) + k)) \
                $((0x$(sym _o_lat) + k)) $(( (k * 37 + 226) % 256 )) $((0x$(sym _o_speed_lo) + k)) $(( (9000 + 700 * k) % 256 )) $((0x$(sym _o_speed_hi) + k)) $(( (9000 + 700 * k) / 256 ))
        done
        echo "poke $(sym _o_n) 4"
        echo "trace pace$track.csv $spare,$(printf '%x' $((0x$spare + 1))),$drawn,$(printf '%x' $((0x$drawn + 1))),$late,$endl"
        echo "wait 6000"
        echo "trace off"
    } > "$OUT/pace$track.txt"
    "$ASIM" $MACHINE ${PAL:+-pal} "$ATR" "$OUT/pace$track.txt" "$OUT" > "$OUT/pace$track.log" 2>&1
    python3 - "$OUT/pace$track.csv" $track <<'PY' || fail=1
import sys
rows = [[int(x, 16) for x in l.strip().split(",")[2:]] for l in open(sys.argv[1]) if l.strip()]
spare = [r[0] | r[1] << 8 for r in rows]
drawn = [r[2] | r[3] << 8 for r in rows]
made = (drawn[-1] - drawn[0]) & 0xFFFF
left = sorted(((spare[i] - spare[i - 1]) & 0xFFFF) * 18 for i in range(1, len(rows)) if drawn[i] != drawn[i - 1])
late = (rows[-1][4] - rows[0][4]) & 0xFF
ends = sorted(set(r[5] for r in rows[1:]))
print("circuit %s: %d frames made in %d shown, %d of them late; cycles to spare: least %d, median %d; done by line %d at the latest" %
      (sys.argv[2], made, len(rows) - 1, late, left[0], left[len(left) // 2], 2 * max(e if e < 112 else 0 for e in ends)))
sys.exit(0 if made >= len(rows) - 2 and late == 0 else 1)
PY
done
exit $fail
