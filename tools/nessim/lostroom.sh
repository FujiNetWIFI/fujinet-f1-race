#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the NES (a byte of it lost on the way: the frame is
# thrown away, the link's count goes on): the snapshots that follow must
# not take the client into the race with the seats it had, or it watches
# its own race. One lap with seven other cars, no qualifying; the host's
# car must be driven (race_ctl without RACE_RIDE, race_mine its seat).
#
#   tools/nessim/lostroom.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/lostroom-nes}")
mkdir -p "$OUT"
( cd "$HERE" && make nes XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf 'pad %s\nwait 6\npad 0\nwait %s\n' "$1" "${2:-24}"; }
{
    echo "wait 600"; tap 10
    echo "until _trk_ok 1 1200"; echo "wait 30"
    tap 2; tap 4 40; tap 4 40                   # LAPS: 1
    tap 2; for n in 1 2 3 4; do tap 8 40; done  # OTHER CARS: 7
    tap 2; tap 2; tap 4 40                      # QUALIFYING: none
    tap 2                                       # START
    tap 10 1
    echo "poke _race_auto 1"
    echo "until _disp_mode 2 1200"
    echo "wait 700"
    echo "peek _race_ctl"; echo "peek _race_mine"; echo "shot race.ppm"
    echo "until _disp_mode 1 21600"; echo "wait 60"; echo "shot board.ppm"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    "$HERE/tools/nessim/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
for f in "$OUT"/*.ppm; do [ -e "$f" ] && magick "$f" "${f%.ppm}.png" && rm -f "$f"; done
grep -E "ran out|nesrun:" "$OUT/rig.log" || true
grep -c "lose r" "$OUT/extra.log" | sed 's/^/rooms spoiled: /'
ctl=$(grep "^_race_ctl" "$OUT/rig.log" | awk '{print $2}')
mine=$(grep "^_race_mine" "$OUT/rig.log" | awk '{print $2}')
echo "race_ctl $ctl, race_mine $mine"
[ -n "$ctl" ] && [ $((0x$ctl & 4)) = 0 ] && [ "$mine" = 00 ] && grep -q "lose r" "$OUT/extra.log"
