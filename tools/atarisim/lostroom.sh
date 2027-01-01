#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the Atari (a byte of it lost on the way: the frame is
# thrown away, the link's count goes on): the snapshots that follow must
# not take the client into the race with the seats it had, or it watches
# its own race. One lap with seven other cars, no qualifying; the host's
# car must be driven (race_ctl without RACE_RIDE, race_mine its seat).
#
#   tools/atarisim/lostroom.sh [OUTDIR]     (PAL=1; K48=1: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/lostroom-atari}")
mkdir -p "$OUT"
( cd "$HERE" && make atari${K48:+48} XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'joy0 %s\nwait 6\njoy0 0\nwait %s\n' "$1" "${2:-24}"; }
{
    echo "wait 120"; echo "coldstart"
    echo "untildl @dl_text 3600"; echo "wait 60"
    printf 'trig0 1\nwait 6\ntrig0 0\nwait 1\n'
    echo "until @trk_ok 1 1200"; echo "wait 30"
    tap 2; tap 4 40; tap 4 40                   # LAPS: 1
    tap 2; for n in 1 2 3 4; do tap 8 40; done  # OTHER CARS: 7
    tap 2; tap 2; tap 4 40                      # QUALIFYING: none
    tap 2                                       # START
    printf 'trig0 1\nwait 6\ntrig0 0\nwait 1\n'
    echo "poke @race_auto 1"
    echo "until @dsp_mode 1 1200"
    echo "wait 700"
    echo "peek @race_ctl 1"; echo "peek @race_mine 1"; echo "shot race"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' SECS=${SECS:-300} \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/atarisim/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
RIGDIR=$(realpath -m "${RIG:-$HERE/build/rig-atari}")
grep -c "lose r" "$RIGDIR/extra.log" | sed 's/^/rooms spoiled: /'
# (the two peeks are the log's last two lines: "addr: value")
ctl=$(grep -E "^[0-9a-f]{4}: [0-9a-f]{2}$" "$OUT/rig.log" | tail -2 | head -1 | awk '{print $2}')
mine=$(grep -E "^[0-9a-f]{4}: [0-9a-f]{2}$" "$OUT/rig.log" | tail -1 | awk '{print $2}')
echo "race_ctl $ctl, race_mine $mine"
[ -n "$ctl" ] && [ $((0x$ctl & 4)) = 0 ] && [ "$mine" = 00 ] && grep -q "lose r" "$RIGDIR/extra.log"
