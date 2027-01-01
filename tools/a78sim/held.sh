#!/usr/bin/env bash
# held.sh -- a direction held on a list: how fast it goes. The 7800 goes
# into dev1 as its host (rig.sh), goes down to LAPS (3) and holds the stick
# right until it says 20: seventeen steps, each an act the server answers.
# Told: how long they took.
#
#   tools/a78sim/held.sh [OUTDIR]      (A78SIM_SYSTEM=a7800p; EXTRA, ROOM: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/held-a78}")
mkdir -p "$OUT"
( cd "$HERE" && make atari7800 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
{
    echo "wait 600"
    printf 'pad 1\nwait 6\npad -\nwait 1\n'
    echo "until trk_ok 1 1200"; echo "wait 30"
    printf 'pad d\nwait 6\npad -\nwait 24\n'    # LAPS
    echo "trace held.csv room+6"
    echo "pad r"
    echo "until room+6 20 1200"
    echo "trace off"
    echo "pad -"
    echo "wait 30"; echo "snap held"
} > "$OUT/held.txt"
SECS=${SECS:-300} "$HERE/tools/a78sim/rig.sh" "$OUT/held.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep "ran out" "$OUT/rig.log" && exit 1
n=$(wc -l < "$OUT/held.csv")
hz=60; [ "${A78SIM_SYSTEM:-a7800}" = a7800 ] || hz=50
python3 -c "
n, hz = $n, $hz
print('LAPS 3 to 20 with the stick held: %d frames, %.1f s: %.1f steps a second (%.1f once it repeats)' % (n, n / hz, 17 * hz / n, 16 * hz / max(n - 24, 1)))
raise SystemExit(0 if 17 * hz / n >= 5 else 1)"
