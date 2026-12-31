#!/usr/bin/env bash
# live.sh -- the 5200 client's live gate: a whole evening in a private room
# (as tools/atarisim/live.sh for the Atari). The 5200 starts its cartridge,
# goes into dev1 as its host, sets the other cars, and starts: qualifying,
# the grid, the race, the result, the room again, and a second race. A
# rig's build (RIG_AUTO) has hands for the car. Screens are kept along the
# way, and through both races the frames are counted: one made for every
# one shown, none still being written when the beam came back to the road.
#
#   tools/a52sim/live.sh [OUTDIR]      (BOTS=n; LAPS=n; EXTRA, ROOM, RIG: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/live-a52}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then    # (REPORT=1: only read a run that was made)
( cd "$HERE" && make atari5200 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf '%s\nwait 6\n%s\nwait %s\n' "$1" "$2" "${3:-24}"; }
down() { tap "joy0 2" "joy0 0"; }
right() { tap "joy0 8" "joy0 0" 40; }
left() { tap "joy0 4" "joy0 0" 40; }
fire() { tap "trig0 1" "trig0 0" "${1:-24}"; }
count() {   # $1: a mark: the frames made, the clock, the late frames, the spoiled ones
    echo "peek @race_drawn 2"; echo "peek 1 2"; echo "peek @road_late 2"; echo "peek @net_bad 1"
}
race() {    # $1: its name; the cursor is on START
    fire 1
    echo "poke @race_auto 1"
    echo "untilne @race_ctl 0 1200"            # the lamps are out
    echo "shot $1-go"
    count
    echo "wait 600"; echo "shot $1-a"
    echo "until @dsp_mode 0 14400"              # the race's screen is gone: the board
    count
    echo "wait 60"
    echo "shot $1-board"
}
{
    echo "wait 400"; echo "shot ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 30"; echo "shot room"
    down                                        # LAPS
    for n in 1 2; do left; done                 # 3 to 1
    for n in $(seq 2 "$LAPS"); do right; done
    down                                        # OTHER CARS
    for n in 1 2 3; do left; done               # 3 to 0
    for n in $(seq 1 "$BOTS"); do right; done
    down; down; down                            # START
    echo "shot set"
    race q                                      # qualifying
    echo "until @dsp_mode 1 1200"               # the grid
    echo "wait 200"; echo "shot grid"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 600"; echo "shot r1-a"
    echo "wait 900"; echo "shot r1-b"
    echo "until @dsp_mode 0 21600"
    count
    echo "wait 60"; echo "shot r1-result"
    echo "wait 1200"; echo "shot room2"         # the room again
    # a second race: no qualifying this time
    for n in 1 2 3 4 5; do down; done
    tap "joy0 1" "joy0 0"                       # up, to QUALIFYING
    left
    down
    echo "shot set2"
    fire 1
    echo "poke @race_auto 1"
    echo "until @dsp_mode 1 1200"
    echo "untilne @race_ctl 0 1200"
    count
    echo "wait 900"; echo "shot r2-a"
    echo "until @dsp_mode 0 21600"
    count
    echo "wait 60"; echo "shot r2-result"
    echo "peek @miss_n 1"; echo "peek @miss_i 1"; echo "peek @miss_log 30"
} > "$OUT/live.txt"
SECS=${SECS:-900} TAIL=400 "$HERE/tools/a52sim/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "^until" "$OUT/rig.log" | grep -v ": [0-9]+ frames" || true
python3 "$HERE/tools/a52sim/xrgb2png.py" "$OUT"/*.xrgb
python3 - "$OUT/rig.log" <<'PY'
import re, sys
vals = []       # each count: drawn, clock, late, spoiled
cur = []
for l in open(sys.argv[1]):
    m = re.match(r"PEEK (\S+) ((?:[0-9A-F]{2} ?)+)", l.strip())
    if not m:
        continue
    b = [int(x, 16) for x in m.group(2).split()]
    name = m.group(1)
    if name == "@race_drawn":
        cur = [b[0] | b[1] << 8]
    elif name == "1" and cur:
        cur.append(b[0] << 8 | b[1])            # (the clock's high byte is first)
    elif name == "@road_late" and cur:
        cur.append(b[0] | b[1] << 8)
    elif name == "@net_bad" and cur:
        cur.append(b[0])
        vals.append(cur)
        cur = []
fail = 0
names = ["q", "r1", "r2"]
if len(vals) != 6:
    print("the evening was not finished: %d of its 6 counts" % len(vals))
    sys.exit(1)
for i, n in enumerate(names):
    a, z = vals[2 * i], vals[2 * i + 1]
    made, shown, late = (z[0] - a[0]) & 0xFFFF, (z[1] - a[1]) & 0xFFFF, (z[2] - a[2]) & 0xFFFF
    print("%s: %d frames made in %d shown, %d of them late; %d frames came spoiled in all" % (n, made, shown, late, z[3]))
    if made < shown - 3 or late:
        fail = 1
sys.exit(fail)
PY
# (the rig's build keeps the last eight frames that came too late to the wait for the beam: VCOUNT when
# the players were done, the words, the steps, and at the wait)
grep -E "^PEEK @miss" "$OUT/rig.log" || true
