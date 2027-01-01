#!/usr/bin/env bash
# live.sh -- the 7800 client's live gate: a whole evening in a private room
# (as tools/atarisim/live.sh for the Atari). The 7800 starts its cartridge,
# goes into dev1 as its host, sets the other cars, and starts: qualifying,
# the grid, the race, the result, the room again, and a second race. A
# rig's build (RIG_AUTO) has hands for the car. Screens are kept along the
# way, and through both races the frames are counted: one made for nearly
# every one shown (a set of lists waits for the next frame, so a late one
# is a frame shown twice, never a torn one), and nothing written to a set
# of lists that was on the screen.
#
#   tools/a78sim/live.sh [OUTDIR]      (BOTS=n; LAPS=n; EXTRA, ROOM, RIG, A78SIM_SYSTEM: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/live-a78}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then    # (REPORT=1: only read a run that was made)
( cd "$HERE" && make atari7800 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'pad %s\nwait 6\npad -\nwait %s\n' "$1" "${2:-24}"; }
down() { tap d; }
right() { tap r 40; }
left() { tap l 40; }
fire() { tap 1 "${1:-24}"; }
count() {   # a mark: the console's frames, the frames made, the sets shown, the spoiled frames from the server
    echo "frames"; echo "peek race_drawn 2"; echo "peek dsp_flips 2"; echo "peek net_bad 1"
}
race() {    # $1: its name; the cursor is on START
    fire 1
    echo "poke race_auto 1"
    echo "untilne race_ctl 0 1200"              # the lamps are out
    echo "snap $1-go"
    count
    echo "wait 600"; echo "snap $1-a"
    echo "until dsp_now 1 14400"                # the race's screen is gone: the board
    count
    echo "wait 60"
    echo "snap $1-board"
}
{
    echo "wait 600"; echo "snap ask"
    fire 1
    echo "until trk_ok 1 1200"; echo "wait 30"; echo "snap room"
    down                                        # LAPS
    for n in 1 2; do left; done                 # 3 to 1
    for n in $(seq 2 "$LAPS"); do right; done
    down                                        # OTHER CARS
    for n in 1 2 3; do left; done               # 3 to 0
    for n in $(seq 1 "$BOTS"); do right; done
    down; down; down                            # START
    echo "snap set"
    race q                                      # qualifying
    echo "until dsp_now 2 1200"                 # the grid
    echo "wait 200"; echo "snap grid"
    echo "untilne race_ctl 0 1200"
    count
    echo "wait 600"; echo "snap r1-a"
    echo "wait 900"; echo "snap r1-b"
    echo "until dsp_now 1 21600"
    count
    echo "wait 60"; echo "snap r1-result"
    echo "wait 1200"; echo "snap room2"         # the room again
    # a second race: no qualifying this time
    for n in 1 2 3 4 5; do down; done
    tap u                                       # up, to QUALIFYING
    left
    down
    echo "snap set2"
    fire 1
    echo "poke race_auto 1"
    echo "until dsp_now 2 1200"
    echo "untilne race_ctl 0 1200"
    count
    echo "wait 900"; echo "snap r2-a"
    echo "until dsp_now 1 21600"
    count
    echo "wait 60"; echo "snap r2-result"
    echo "guard"
} > "$OUT/live.txt"
SECS=${SECS:-900} TAIL=400 "$HERE/tools/a78sim/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "ran out|guard|a78sim:" "$OUT/rig.log" || true
python3 - "$OUT/rig.log" <<'PY'
import re, sys
vals, cur = [], []      # each count: the console's frames, made, shown new, spoiled
for l in open(sys.argv[1]):
    l = l.strip()
    m = re.match(r"frames (\d+)", l)
    if m:
        cur = [int(m.group(1))]
        continue
    m = re.match(r"(\S+) ((?:[0-9A-F]{2} ?)+)$", l)
    if not m or not cur:
        continue
    b = [int(x, 16) for x in m.group(2).split()]
    if m.group(1) in ("race_drawn", "dsp_flips"):
        cur.append(b[0] | b[1] << 8)
    elif m.group(1) == "net_bad":
        cur.append(b[0])
        vals.append(cur)
        cur = []
fail = 0
if len(vals) != 6:
    print("the evening was not finished: %d of its 6 counts" % len(vals))
    sys.exit(1)
for i, n in enumerate(["q", "r1", "r2"]):
    a, z = vals[2 * i], vals[2 * i + 1]
    shown, made, new = z[0] - a[0], (z[1] - a[1]) & 0xFFFF, (z[2] - a[2]) & 0xFFFF
    print("%s: %d frames made in %d shown (%.1f%%); %d frames came spoiled in all" % (n, new, shown, 100.0 * new / shown, z[3]))
    if new < shown * 0.97:
        fail = 1
sys.exit(fail)
PY
