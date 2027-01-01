#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the 5200 (a byte of it lost on the way: the frame is
# thrown away, the link's count goes on): the snapshots that follow must
# not take the client into the race with the seats it had, or it watches
# its own race. One lap with seven other cars, no qualifying; the host's
# car must be driven (race_ctl without RACE_RIDE, race_mine its seat).
#
#   tools/a52sim/lostroom.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/lostroom-a52}")
mkdir -p "$OUT"
( cd "$HERE" && make atari5200 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'joy0 %s\nwait 6\njoy0 0\nwait %s\n' "$1" "${2:-24}"; }
fire() { printf 'trig0 1\nwait 6\ntrig0 0\nwait 1\n'; }
{
    echo "wait 400"; fire
    echo "until @trk_ok 1 1200"; echo "wait 30"
    tap 2; tap 4 40; tap 4 40                   # LAPS: 1
    tap 2; for n in 1 2 3 4; do tap 8 40; done  # OTHER CARS: 7
    tap 2; tap 2; tap 4 40                      # QUALIFYING: none
    tap 2                                       # START
    fire
    echo "poke @race_auto 1"
    echo "until @dsp_mode 1 1200"
    echo "wait 700"
    echo "peek @race_ctl 1"; echo "peek @race_mine 1"; echo "shot race"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' SECS=${SECS:-300} \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/a52sim/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -E "^until" "$OUT/rig.log" | grep -vE ": [0-9]+ frames" || true
grep -c "lose r" "$OUT/extra.log" | sed 's/^/rooms spoiled: /'
ctl=$(grep "^PEEK @race_ctl" "$OUT/rig.log" | awk '{print $3}')
mine=$(grep "^PEEK @race_mine" "$OUT/rig.log" | awk '{print $3}')
echo "race_ctl $ctl, race_mine $mine"
[ -n "$ctl" ] && [ $((0x$ctl & 4)) = 0 ] && [ "$mine" = 00 ] && grep -q "lose r" "$OUT/extra.log"
