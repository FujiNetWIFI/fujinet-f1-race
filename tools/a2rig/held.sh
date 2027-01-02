#!/usr/bin/env bash
# held.sh -- a direction held on a list: how fast it goes. The machine goes
# into dev1 as its host (rig.sh), goes down to LAPS (3) and holds the right
# arrow until it says 20: seventeen steps, each an act the server answers.
# (The core never says that a key is held, so the key is pressed again 15
# times a second, as its host's own repeat does.) Then the joystick, from 20 back to 3. Told: how long they took.
#
#   MODE=d|h|n|2 tools/a2rig/held.sh [OUTDIR]      (EXTRA, ROOM, RIG: as rig.sh's; the rigs' build)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/a2rig/mode.sh"
OUT=$(realpath -m "${1:-$HERE/build/held-a2$MODE}")
mkdir -p "$OUT"
{
    boot
    echo "key 0x20"
    echo "until @trk_ok 1 1200"; echo "wait 30"
    echo "key 10"; echo "wait 24"               # LAPS
    echo "print HELD"
    for n in $(seq 40); do echo "keydown 21"; echo "wait 2"; echo "keyup 21"; echo "until @room+6 20 2"; done; echo "until @room+6 20 600"
    echo "print HELD"
    echo "wait 60"; echo "snap held"
    echo "print HELD"
    echo "joy -32768 0"; echo "until @room+6 3 1200"; echo "joy 0 0"
    echo "print HELD"
    echo "wait 30"; echo "snap back"
} > "$OUT/held.txt"
"$HERE/tools/a2rig/rig.sh" "$OUT/held.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
set -- $(grep "^HELD" "$OUT/a2rig.out" | grep -o "frame [0-9]*" | sed 's/frame //')
python3 -c "
for what, n in ('the key', $2 - $1), ('the stick', $4 - $3):
    print('seventeen steps with %s held: %.1f s, %.1f a second' % (what, n / 60, 17 * 60 / n))
raise SystemExit(0 if min(17 * 60 / ($2 - $1), 17 * 60 / ($4 - $3)) >= 5 else 1)"
