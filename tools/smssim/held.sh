#!/usr/bin/env bash
# held.sh -- a direction held on a list: how fast it goes. The console goes
# into dev1 as its host (rig.sh), goes down to LAPS (3) and holds the pad
# right until it says 20: seventeen steps, each an act the server answers.
# Told: how long they took.
#
#   tools/smssim/held.sh [OUTDIR]      (SMSRUN_MODEL=sms1pal; EXTRA, ROOM: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/held-sms}")
mkdir -p "$OUT"
( cd "$HERE" && make sms XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
{
    echo "wait 600"
    printf 'pad 10\nwait 6\npad 0\nwait 1\n'
    echo "until _trk_ok 1 1200"; echo "wait 30"
    printf 'pad 2\nwait 6\npad 0\nwait 24\n'    # LAPS
    echo "regs"
    echo "pad 8"
    echo "until _room+6 20 1200"
    echo "regs"
    echo "pad 0"
    echo "wait 30"; echo "shot held.ppm"
} > "$OUT/held.txt"
"$HERE/tools/smssim/rig.sh" "$OUT/held.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
for f in "$OUT"/*.ppm; do [ -e "$f" ] && magick "$f" "${f%.ppm}.png" && rm -f "$f"; done
grep "ran out" "$OUT/rig.log" && exit 1
set -- $(grep -o "frames=[0-9]*" "$OUT/rig.log" | sed 's/frames=//')
n=$(( $2 - $1 ))
hz=60; case "${SMSRUN_MODEL:-sms1}" in *pal) hz=50;; esac
python3 -c "
n, hz = $n, $hz
print('LAPS 3 to 20 with the pad held: %d frames, %.1f s: %.1f steps a second (%.1f once it repeats)' % (n, n / hz, 17 * hz / n, 16 * hz / max(n - 24, 1)))
raise SystemExit(0 if 17 * hz / n >= 5 else 1)"
