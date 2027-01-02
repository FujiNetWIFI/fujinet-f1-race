#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the machine: the snapshots that follow must not take the
# client into the race with the seats it had, or it watches its own race
# (tools/smssim/lostroom.sh). One lap with seven other cars, no qualifying;
# the host's car must be driven (race_ctl without RACE_RIDE, race_mine its
# seat). The build as it is (RIG_AUTO).
#
#   tools/gssim/lostroom.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/lostroom-gs}")
mkdir -p "$OUT"
tap() { printf 'key %s\nwait %s\n' "$1" "${2:-24}"; }
{
    echo "wait 600"; echo "until @gs_shows 1 1200"; echo "wait 120"; tap 0x20
    echo "until @trk_ok 1 1200"; echo "wait 30"
    tap 10; tap 8 40; tap 8 40                  # LAPS: 1
    tap 10; for n in 1 2 3 4; do tap 21 40; done # OTHER CARS: 7
    tap 10; tap 10; tap 8 40                    # QUALIFYING: none
    tap 10                                      # START
    tap 0x20 1
    echo "poke @race_auto 1"
    echo "until @gs_shows 2 1200"
    echo "wait 700"
    echo "peek @race_ctl"; echo "peek @race_mine"; echo "snap race"
    echo "until @gs_shows 1 21600"; echo "wait 60"; echo "snap board"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/gssim/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -E "TIMEOUT|CRASH" "$OUT/rig.log" || true
grep -c "lose r" "$OUT/extra.log" | sed 's/^/rooms spoiled: /'
set -- $(grep "^peek" "$OUT/rig.log" | awk '{print $3}')
echo "race_ctl $1, race_mine $2"
[ $((0x$1 & 4)) = 0 ] && [ "$2" = 00 ] && grep -q "lose r" "$OUT/extra.log"
