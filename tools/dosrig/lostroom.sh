#!/usr/bin/env bash
# lostroom.sh -- the room that says a race has begun (and who is in it)
# comes spoiled to the machine: the snapshots that follow must not take the
# client into the race with the seats it had, or it watches its own race
# (tools/a2rig/lostroom.sh). One lap with seven other cars, no qualifying.
#
#   tools/dosrig/lostroom.sh [OUTDIR]      (VER=cga, jr or vga)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/dosrig/lib.sh"
OUT=$(realpath -m "${1:-$HERE/build/lostroom-dos-${VER:-vga}}")
export RIG=${RIG:-$HERE/build/rig-msdos-lost-${VER:-vga}}
mkdir -p "$OUT"
{
    boot; room
    tap d; tap l; tap l                         # LAPS: 1
    tap d; for n in 1 2 3 4; do tap r; done     # OTHER CARS: 7
    tap d; tap d; tap l                         # QUALIFYING: none
    tap d; fire 1                               # START
    say "poke race_auto 1" "until race_on 0 1 3000" "wait 700" "peek race_ctl" "peek race_mine" "snap race"
    say "until race_on 0 0 30000" "wait 120" "snap board"
} > "$OUT/lost.txt"
ROOM='tcp://127.0.0.1:9919/?table=dev1' \
    EXTRA="python3 $HERE/tools/rigs/faultproxy.py 9919 9918 down:lose:lights:1:1" \
    SECONDS_MAX=${SECONDS_MAX:-400} "$HERE/tools/dosrig/rig.sh" "$OUT/lost.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -hE "TIMEOUT|UNTIL" "$OUT/rig.log" || true
grep -c "lose r" "$OUT/extra.log" | sed 's/^/rooms spoiled: /'
set -- $(grep "^PEEK" "$OUT/rig.log" | awk '{print $3}')
echo "race_ctl $1, race_mine $2"
[ $((0x$1 & 4)) = 0 ] && [ "$2" = 00 ] && grep -q "lose r" "$OUT/extra.log"
