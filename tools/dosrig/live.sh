#!/usr/bin/env bash
# live.sh -- the PC client's live gate: a whole evening in a private room
# (as tools/a2rig/live.sh). The machine starts the program, goes into dev1 as
# its host, sets the other cars, and starts: qualifying, the grid, the race,
# the result, the room again, and a second race. The rigs' build (make msdos
# AUTO=1) has hands for the car. Through the races the pictures made are
# counted, and how well the car's steps keep the time (60 a second).
#
#   tools/dosrig/live.sh [OUTDIR]   (VER=cga, jr or vga; BOTS=n; LAPS=n; KEY=F5: that key of
#   MAME's keyboard is held all evening; EXTRA, ROOM, RIG: rig.sh's;
#   REPORT=1: only read a run that was made)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/dosrig/lib.sh"
OUT=$(realpath -m "${1:-$HERE/build/live-dos-${VER:-vga}}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then
count() { say "peek race_drawn 2" "peek car_steps 2" "peek net_bad"; }
race() { say "until race_on 0 1 3000"; }
text() { say "until race_on 0 0 30000"; }
go() { say "until clk_on 0 1 3000"; }            # the lamps are out
{
    boot; say "snap ask"
    room; say "snap room"
    tap d                                       # LAPS
    for n in 1 2; do tap l; done                # 3 to 1
    for n in $(seq 2 "$LAPS"); do tap r; done
    tap d                                       # OTHER CARS
    for n in 1 2 3; do tap l; done              # 3 to 0
    for n in $(seq 1 "$BOTS"); do tap r; done
    tap d; tap d; tap d                         # START
    say "snap set"
    fire 1                                      # qualifying
    say "poke race_auto 1"
    race; go; say "snap q-go"
    [ -z "${KEY:-}" ] || say "khold $KEY"
    count
    say "wait 600" "snap q-a"
    text; count
    say "wait 120" "snap q-board"
    race; say "wait 200" "snap grid"
    go; count
    say "wait 240" "snap r1-a" "wait 900" "snap r1-b"
    text; count
    say "wait 120" "snap r1-result" "wait 1200" "snap room2"
    for n in 1 2 3 4 5; do tap d; done          # a second race: no qualifying this time
    tap u; tap l; tap d
    say "snap set2"
    fire 1
    say "poke race_auto 1"
    race; go; count
    say "wait 900" "snap r2-a"
    text; count
    say "wait 120" "snap r2-result" stack
} > "$OUT/live.txt"
SECONDS_MAX=${SECONDS_MAX:-900} "$HERE/tools/dosrig/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "TIMEOUT|UNTIL|STACK|NOKEY" "$OUT/rig.log" || true
echo "replies asked for again: $(grep -a -c "cmd:05" "$OUT/fujinet.log")"
python3 - "$OUT/rig.log" <<'PY'
import re, sys
v = []
for name, by, at in re.findall(r"^PEEK (\w+) ((?:\w\w )+) *\(mame frame \d+\) at ([\d.]+)", open(sys.argv[1]).read(), re.M):
    v.append((name, int("".join(reversed(by.split())), 16), float(at)))
if len(v) != 18:
    print("the evening was not finished: %d of its 18 counts" % len(v))
    sys.exit(1)
fail = 0
for i, n in enumerate(["q", "r1", "r2"]):
    a, z = v[6 * i:6 * i + 3], v[6 * i + 3:6 * i + 6]
    secs = z[0][2] - a[0][2]
    made, clock = (z[0][1] - a[0][1]) & 0xFFFF, (z[1][1] - a[1][1]) & 0xFFFF
    off = clock / 60 / secs * 100 - 100
    print("%s: %d pictures in %.0f seconds (%.1f a second); the car's time %+.1f%%; %d frames came spoiled in all" % (n, made, secs, made / secs, off, z[2][1]))
    if made < secs * 3 or abs(off) > 3:
        fail = 1
sys.exit(fail)
PY
