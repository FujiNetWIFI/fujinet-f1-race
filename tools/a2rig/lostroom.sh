#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the machine: the snapshots that follow must not take the
# client into the race with the seats it had, or it watches its own race
# (tools/gssim/lostroom.sh). One lap with seven other cars, no qualifying;
# the host's car must be driven (race_ctl without RACE_RIDE, race_mine its
# seat). The rigs' build (auto.sh).
#
#   MODE=d|h|n|2 tools/a2rig/lostroom.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/a2rig/mode.sh"
OUT=$(realpath -m "${1:-$HERE/build/lostroom-a2$MODE}")
mkdir -p "$OUT"
{
    boot; tap 0x20
    echo "until @trk_ok 1 1200"; echo "wait 30"
    tap 10; tap 8 40; tap 8 40                  # LAPS: 1
    tap 10; for n in 1 2 3 4; do tap 21 40; done # OTHER CARS: 7
    tap 10; tap 10; tap 8 40                    # QUALIFYING: none
    tap 10                                      # START
    tap 0x20 1
    echo "poke @race_auto 1"
    echo "screen race 1200"
    echo "wait 700"
    echo "peek @race_ctl"; echo "peek @race_mine"; echo "snap race"
    echo "screen text 21600"; echo "wait 120"; echo "snap board"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/a2rig/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -hE "TIMEOUT|CRASH" "$OUT/rig.log" "$OUT/a2rig.out" || true
grep -c "lose r" "$RIG/extra.log" | sed 's/^/rooms spoiled: /'
set -- $(grep "^peek" "$OUT/a2rig.out" | awk '{print $3}')
echo "race_ctl $1, race_mine $2"
[ $((0x$1 & 4)) = 0 ] && [ "$2" = 00 ] && grep -q "lose r" "$RIG/extra.log"
