#!/usr/bin/env bash
# live.sh -- the Apple II client's live gate: a whole evening in a private
# room (as tools/gssim/live.sh for the IIgs). The machine starts its disk,
# goes into dev1 as its host, sets the other cars, and starts: qualifying,
# the grid, the race, the result, the room again, and a second race. The
# rigs' build (auto.sh, run before) has hands for the car. Pictures are kept
# along the way, and through the races the pictures made are counted, and
# how well the client's clock keeps the time.
#
#   MODE=d|h|n|2 tools/a2rig/live.sh [OUTDIR]   (mode.sh; BOTS=n; LAPS=n; EXTRA, ROOM, RIG: as rig.sh's;
#   REPORT=1: only read a run that was made)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/a2rig/mode.sh"
OUT=$(realpath -m "${1:-$HERE/build/live-a2$MODE}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then
up() { tap 11; }
down() { tap 10; }
left() { tap 8 40; }
right() { tap 21 40; }
fire() { tap 0x20 "${1:-24}"; }
count() {   # a mark: the machine's frames, the pictures made, the clock, the spoiled from the server
    echo "print COUNT"; echo "peek @race_drawn 2"; echo "peek @frame_count 2"; echo "peek @net_bad"
}
{
    boot; echo "snap ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 30"; echo "snap room"
    down                                        # LAPS
    for n in 1 2; do left; done                 # 3 to 1
    for n in $(seq 2 "$LAPS"); do right; done
    down                                        # OTHER CARS
    for n in 1 2 3; do left; done               # 3 to 0
    for n in $(seq 1 "$BOTS"); do right; done
    down; down; down                            # START
    echo "snap set"
    fire 1                                      # qualifying
    echo "poke @race_auto 1"
    echo "screen race 1200"
    echo "untilne @race_ctl 0 1200"             # the lamps are out
    echo "snap q-go"
    count
    echo "wait 600"; echo "snap q-a"
    echo "screen text 14400"              # the race's screen is gone: the board
    count
    echo "wait 120"; echo "snap q-board"
    echo "screen race 1200"               # the grid
    echo "wait 200"; echo "snap grid"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 240"; echo "snap r1-a"
    echo "wait 900"; echo "snap r1-b"
    echo "screen text 21600"
    count
    echo "wait 120"; echo "snap r1-result"
    echo "wait 1200"; echo "snap room2"         # the room again
    for n in 1 2 3 4 5; do down; done           # a second race: no qualifying this time
    up
    left
    down
    echo "snap set2"
    fire 1
    echo "poke @race_auto 1"
    echo "screen race 1200"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 900"; echo "snap r2-a"
    echo "screen text 21600"
    count
    echo "wait 120"; echo "snap r2-result"
} > "$OUT/live.txt"
TAIL=400 "$HERE/tools/a2rig/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "TIMEOUT" "$OUT/rig.log" || true
python3 - "$OUT/a2rig.out" "$MODE" <<'PY'
import re, sys
vals, cur = [], None
for l in open(sys.argv[1]):
    if l.startswith("COUNT"):
        cur = []
    m = re.match(r"peek \S+: ((?:\w\w )+) *\(frame (\d+)\)", l)
    if m and cur is not None:
        b = [int(x, 16) for x in m.group(1).split()]
        cur.append((b[0] | (b[1] << 8 if len(b) > 1 else 0), int(m.group(2))))
        if len(cur) == 3:
            vals.append((cur[0][1], cur[0][0], cur[1][0], cur[2][0]))
            cur = None
if len(vals) != 6:
    print("the evening was not finished: %d of its 6 counts" % len(vals))
    sys.exit(1)
fail = 0
for i, n in enumerate(["q", "r1", "r2"]):
    a, z = vals[2 * i], vals[2 * i + 1]
    shown, made, clock = z[0] - a[0], (z[1] - a[1]) & 0xFFFF, (z[2] - a[2]) & 0xFFFF
    print("%s: %d pictures in %.0f seconds (%.1f a second); the clock %+.1f%%; %d frames came spoiled in all" % (n, made, shown / 60, 60.0 * made / shown, 100.0 * clock / shown - 100, z[3]))
    if made * 60 < shown * 5 or abs(clock - shown) > shown * (0.08 if sys.argv[2] == "2" else 0.05):   # (a II+'s is reckoned)
        fail = 1
sys.exit(fail)
PY
