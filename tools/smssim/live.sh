#!/usr/bin/env bash
# live.sh -- the Master System client's live gate: a whole evening in a private room
# (as tools/nessim/live.sh for the NES). The console starts its cartridge,
# goes into dev1 as its host, sets the other cars, and starts: qualifying,
# the grid, the race, the result, the room again, and a second race. A
# rig's build (RIG_AUTO) has hands for the car. Screens are kept along the
# way (PNGs), and through both races the frames are counted: one made for
# nearly every one shown (a set waits for the next blank, so a late one is
# a frame shown twice, never a torn one); and smsrun's guard counts the
# bytes to the chip's memory that come too soon after one another while
# it draws.
#
#   tools/smssim/live.sh [OUTDIR]      (BOTS=n; LAPS=n; EXTRA, ROOM, RIG, SMSRUN_MODEL: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/live-sms}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then    # (REPORT=1: only read a run that was made)
( cd "$HERE" && make sms XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'pad %s\nwait 6\npad 0\nwait %s\n' "$1" "${2:-24}"; }
up() { tap 1; }
down() { tap 2; }
left() { tap 4 40; }
right() { tap 8 40; }
fire() { tap 10 "${1:-24}"; }
count() {   # a mark: the console's frames, the frames made, the spoiled frames from the server
    echo "peekw _shown_n"; echo "peekw _race_drawn"; echo "peek _net_bad 1"
}
race() {    # $1: its name; the cursor is on START
    fire 1
    echo "poke _race_auto 1"
    echo "untilne _race_ctl 0 1200"             # the lamps are out
    echo "shot $1-go.ppm"
    count
    echo "wait 600"; echo "shot $1-a.ppm"
    echo "until dm 0 14400"             # the race's screen is gone: the board
    count
    echo "wait 60"
    echo "shot $1-board.ppm"
}
{
    echo "wait 600"; echo "shot ask.ppm"
    fire 1
    echo "until _trk_ok 1 1200"; echo "wait 30"; echo "shot room.ppm"
    down                                        # LAPS
    for n in 1 2; do left; done                 # 3 to 1
    for n in $(seq 2 "$LAPS"); do right; done
    down                                        # OTHER CARS
    for n in 1 2 3; do left; done               # 3 to 0
    for n in $(seq 1 "$BOTS"); do right; done
    down; down; down                            # START
    echo "shot set.ppm"
    race q                                      # qualifying
    echo "until dm 1 1200"              # the grid
    echo "wait 200"; echo "shot grid.ppm"
    echo "untilne _race_ctl 0 1200"
    count
    echo "wait 600"; echo "shot r1-a.ppm"
    echo "wait 900"; echo "shot r1-b.ppm"
    echo "until dm 0 21600"
    count
    echo "wait 60"; echo "shot r1-result.ppm"
    echo "wait 1200"; echo "shot room2.ppm"     # the room again
    # a second race: no qualifying this time
    for n in 1 2 3 4 5; do down; done
    up                                          # up, to QUALIFYING
    left
    down
    echo "shot set2.ppm"
    fire 1
    echo "poke _race_auto 1"
    echo "until dm 1 1200"
    echo "untilne _race_ctl 0 1200"
    count
    echo "wait 900"; echo "shot r2-a.ppm"
    echo "until dm 0 21600"
    count
    echo "wait 60"; echo "shot r2-result.ppm"
    echo "guard"
} > "$OUT/live.txt"
TAIL=400 "$HERE/tools/smssim/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
for f in "$OUT"/*.ppm; do
    [ -e "$f" ] && magick "$f" "${f%.ppm}.png" && rm -f "$f"
done
fi
grep -E "ran out|guard|smsrun:" "$OUT/rig.log" || true
python3 - "$OUT/rig.log" <<'PY'
import re, sys
vals, cur = [], []      # each count: the frames shown, made, spoiled
for l in open(sys.argv[1]):
    m = re.match(r"(\S+): (.*)$", l.strip())
    if not m:
        continue
    if m.group(1) == "_shown_n":
        cur = [int(m.group(2))]
    elif m.group(1) == "_race_drawn" and cur:
        cur.append(int(m.group(2)))
    elif m.group(1) == "_net_bad" and len(cur) == 2:
        cur.append(int(m.group(2).split()[0], 16))
        vals.append(cur)
        cur = []
fail = 0
if len(vals) != 6:
    print("the evening was not finished: %d of its 6 counts" % len(vals))
    sys.exit(1)
for i, n in enumerate(["q", "r1", "r2"]):
    a, z = vals[2 * i], vals[2 * i + 1]
    shown, made = (z[0] - a[0]) & 0xFFFF, (z[1] - a[1]) & 0xFFFF
    print("%s: %d frames made in %d shown (%.1f%%); %d frames came spoiled in all" % (n, made, shown, 100.0 * made / shown, z[2]))
    if made < shown * 0.97:
        fail = 1
sys.exit(fail)
PY
