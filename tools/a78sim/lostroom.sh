#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the 7800 (a byte of it lost on the way: the frame is
# thrown away, the link's count goes on): the snapshots that follow must
# not take the client into the race with the seats it had, or it watches
# its own race. One lap with seven other cars, no qualifying; the host's
# car must be driven (race_ctl without RACE_RIDE, race_mine its seat).
#
#   tools/a78sim/lostroom.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/lostroom-a78}")
mkdir -p "$OUT"
( cd "$HERE" && make atari7800 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'pad %s\nwait 6\npad -\nwait %s\n' "$1" "${2:-24}"; }
{
    echo "wait 600"; tap 1
    echo "until trk_ok 1 1200"; echo "wait 30"
    tap d; tap l 40; tap l 40                   # LAPS: 1
    tap d; for n in 1 2 3 4; do tap r 40; done  # OTHER CARS: 7
    tap d; tap d; tap l 40                      # QUALIFYING: none
    tap d                                       # START
    tap 1 1
    echo "poke race_auto 1"
    echo "until dsp_now 2 1200"
    echo "wait 700"
    echo "peek race_ctl"; echo "peek race_mine"; echo "snap race"
    echo "until dsp_now 1 21600"; echo "wait 60"; echo "snap board"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' SECS=${SECS:-300} \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/a78sim/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -E "ran out|a78sim:" "$OUT/rig.log" || true
grep -c "lose r" "$OUT/extra.log" | sed 's/^/rooms spoiled: /'
ctl=$(grep "^race_ctl" "$OUT/rig.log" | awk '{print $2}')
mine=$(grep "^race_mine" "$OUT/rig.log" | awk '{print $2}')
echo "race_ctl $ctl, race_mine $mine"
[ -n "$ctl" ] && [ $((0x$ctl & 4)) = 0 ] && [ "$mine" = 00 ] && grep -q "lose r" "$OUT/extra.log"
