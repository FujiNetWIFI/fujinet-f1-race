#!/usr/bin/env bash
# evening.sh OUTDIR -- a whole evening live, through the screens: the title, a
# name, the list, a room, a race of one lap set up and started, qualifying,
# the grid, the race, the result, the room again, and a second race, the
# rig's hands driving (RIGAUTO=1). Frames by length; pictures, OUTDIR/sheet.png.
# SHOTS: how many, 500 frames apart. ROOM: how far down the list. EXTRA,
# SERVER: rig.sh's, spike.sh's. NOBUILD=1: the image as it is.
cd "$(dirname "$0")/../.."
O=${1:-build/a26-evening}
[ -n "${NOBUILD:-}" ] || LINKED=1 RIGAUTO=1 OUT=build/a26-auto tools/a26/spike.sh > build/a26-auto.log 2>&1 || { tail -5 build/a26-auto.log; exit 1; }
T="r100 KF8 r40 KF8 r30 KD8 r15 KD8 r15 KD8 r15 KF8 r150"
for n in $(seq 1 ${ROOM:-0}); do T="$T KD8 r20"; done
T="$T KF8 r250 KD8 r20 KL8 r60 KL8 r60 KD8 r20 KD8 r20 KD8 r20 KD8 r20 s00a r1 s00b KF8"
N=${SHOTS:-20}; H=${SECOND:-12}
for n in $(seq -w 1 $N); do T="$T r500 s${n}a r1 s${n}b"; [ "$((10#$n))" = "$H" ] && T="$T KF8"; done
SECS=${SECS:-400} ROM=$PWD/build/a26-auto/spike.bin tools/a26/walk.sh "$O" $T
python3 tools/a26/odd2.py "$O/probe.txt" | head -12
