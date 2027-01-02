#!/usr/bin/env bash
# live.sh -- the Apple IIgs client's live gate: a whole evening in a private
# room (as tools/smssim/live.sh for the Master System). The machine starts
# its disk, goes into dev1 as its host, sets the other cars, and starts:
# qualifying, the grid, the race, the result, the room again, and a second
# race. A rig's build (RIG_AUTO) has hands for the car. Pictures are kept
# along the way, and through the races the frames are counted: those made
# of those shown, and those the beam may have met.
#
#   tools/gssim/live.sh [OUTDIR]   (BOTS=n; LAPS=n; EXTRA, ROOM, RIG, ROMVER, MEM: as rig.sh's;
#   NOBUILD=1: the rig's build is there; REPORT=1: only read a run that was made)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/live-gs}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then
[ -n "${NOBUILD:-}" ] || ( cd "$HERE" && make apple2gs XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -n 20 "$OUT/build.log"; exit 1; }
tap() { printf 'key %s\nwait %s\n' "$1" "${2:-24}"; }
up() { tap 11; }
down() { tap 10; }
left() { tap 8 40; }
right() { tap 21 40; }
fire() { tap 0x20 "${1:-24}"; }
count() {   # a mark: the machine's frames, the frames made, those the beam may have met, the spoiled from the server
    echo "print COUNT"; echo "peek @race_drawn 2"; echo "peek 0x0020A2 2"; echo "peek @net_bad"
}
{
    echo "wait 600"; echo "until @gs_shows 1 1200"; echo "wait 120"; echo "snap ask"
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
    echo "until @gs_shows 2 1200"
    echo "untilne @race_ctl 0 1200"             # the lamps are out
    echo "snap q-go"
    count
    echo "wait 600"; echo "snap q-a"
    echo "until @gs_shows 1 14400"              # the race's screen is gone: the board
    count
    echo "wait 60"; echo "snap q-board"
    echo "until @gs_shows 2 1200"               # the grid
    echo "wait 200"; echo "snap grid"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 240"; echo "snap r1-a"
    echo "wait 900"; echo "snap r1-b"
    echo "until @gs_shows 1 21600"
    count
    echo "wait 60"; echo "snap r1-result"
    echo "wait 1200"; echo "snap room2"         # the room again
    for n in 1 2 3 4 5; do down; done           # a second race: no qualifying this time
    up
    left
    down
    echo "snap set2"
    fire 1
    echo "poke @race_auto 1"
    echo "until @gs_shows 2 1200"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 900"; echo "snap r2-a"
    echo "until @gs_shows 1 21600"
    count
    echo "wait 60"; echo "snap r2-result"
} > "$OUT/live.txt"
TAIL=400 "$HERE/tools/gssim/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "TIMEOUT" "$OUT/rig.log" || true
python3 - "$OUT/rig.log" <<'PY'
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
    shown, made = z[0] - a[0], (z[1] - a[1]) & 0xFFFF
    print("%s: %d pictures in %d frames (%.1f a second), %d the beam may have met; %d frames came spoiled in all" % (n, made, shown, 60.0 * made / shown, z[2], z[3]))
    if made < shown * 0.5:
        fail = 1
sys.exit(fail)
PY
