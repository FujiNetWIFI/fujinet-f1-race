#!/usr/bin/env bash
# held.sh -- a direction held on a list: how fast it goes. The 800XL boots
# the disk from FujiNet into dev1 as its host (rig.sh), goes down to LAPS
# (3) and holds the stick right until it says 20: seventeen steps, each an
# act the server answers. Told: how long they took.
#
#   tools/atarisim/held.sh [OUTDIR]      (PAL=1; K48=1; EXTRA, ROOM: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/held-atari}")
mkdir -p "$OUT"
( cd "$HERE" && make atari${K48:+48} XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
{
    echo "wait 120"; echo "coldstart"
    echo "untildl @dl_text 3600"; echo "wait 60"
    printf 'trig0 1\nwait 6\ntrig0 0\nwait 1\n'
    echo "until @trk_ok 1 1200"; echo "wait 30"
    printf 'joy0 2\nwait 6\njoy0 0\nwait 24\n'  # LAPS
    echo "trace held.csv @room+6,@room+3,@frame_count"
    echo "joy0 8"
    echo "until @room+6 14 1200"
    echo "trace off"
    echo "joy0 0"
    echo "wait 30"; echo "shot held"
} > "$OUT/held.txt"
SECS=${SECS:-300} "$HERE/tools/atarisim/rig.sh" "$OUT/held.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
python3 "$HERE/tools/atarisim/topng.py" "$OUT/held.scr" > /dev/null
n=$(grep -E '^until [0-9a-f]+ 14: ' "$OUT/asim.log" | tail -1 | sed -E 's/.*: ([0-9]+) frames.*/\1/')
[ -n "$n" ] || { echo "the stick held never got LAPS to 20"; tail -5 "$OUT/asim.log"; exit 1; }
hz=60; [ -z "${PAL:-}" ] || hz=50
python3 -c "
n, hz = $n, $hz
print('LAPS 3 to 20 with the stick held: %d frames, %.1f s: %.1f steps a second (%.1f once it repeats)' % (n, n / hz, 17 * hz / n, 16 * hz / max(n - 24, 1)))
raise SystemExit(0 if 17 * hz / n >= 5 else 1)"
