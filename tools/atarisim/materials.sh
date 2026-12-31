#!/usr/bin/env bash
# materials.sh -- what a checkpoint is looked at by: every screen as a
# picture, the start of qualifying and of a race as clips with their sound.
# Two evenings on the 800XL against a private server (rig.sh): one from the
# title (no name, no room), one into dev1 with seven other cars and hands
# for the car (RIG_AUTO).
#
#   tools/atarisim/materials.sh [OUTDIR]     (K48=1: the 48K build on an 800)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/checkpoint2/atari${K48:+48}}")
mkdir -p "$OUT/lobby" "$OUT/race"
( cd "$HERE" && make atari${K48:+48} XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf '%s\nwait 6\n%s\nwait %s\n' "$1" "$2" "${3:-24}"; }
down() { tap "joy0 2" "joy0 0"; }
right() { tap "joy0 8" "joy0 0" 40; }
left() { tap "joy0 4" "joy0 0" 40; }
fire() { tap "trig0 1" "trig0 0" "${1:-24}"; }
# ---- from the title ----
{
    echo "wait 120"; echo "coldstart"
    echo "untildl @dl_text 3600"; echo "wait 90"; echo "shot 01-title"
    fire 60
    echo "shot 02-name"
    for c in A C E; do echo "key $c"; echo "wait 6"; echo "nokey"; echo "wait 12"; done
    echo "shot 03-name-typed"
    echo "keycode 12"; echo "wait 6"; echo "nokey"
    echo "wait 420"; echo "shot 04-rooms"
    down; echo "shot 05-rooms-second"
    fire 120
    echo "shot 06-ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 60"; echo "shot 07-room"
} > "$OUT/lobby/lobby.txt"
NAME= ROOM= RIG="$OUT/rig" SECS=120 "$HERE/tools/atarisim/rig.sh" "$OUT/lobby/lobby.txt" "$OUT/lobby" > "$OUT/lobby/rig.log" 2>&1 || true
# ---- an evening ----
{
    echo "wait 120"; echo "coldstart"
    echo "untildl @dl_text 3600"; echo "wait 60"; echo "shot 08-ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 30"
    down; left; left; right                     # LAPS: 2
    down; left; left; left
    for n in 1 2 3 4 5 6 7; do right; done      # OTHER CARS: 7
    down; down; down
    echo "shot 09-room-set"
    echo "wav qualifying.wav"; echo "film qualifying.film"
    fire 1
    echo "poke @race_auto 1"
    echo "untilne @race_ctl 0 1200"
    echo "shot 10-qualifying-go"
    echo "wait 900"; echo "shot 11-qualifying"
    echo "film off"; echo "wav off"
    echo "until @dsp_mode 0 14400"
    echo "wait 60"; echo "shot 12-qualifying-times"
    echo "until @dsp_mode 1 1200"
    echo "wav race.wav"; echo "film race.film"
    echo "wait 200"; echo "shot 13-grid"
    echo "untilne @race_ctl 0 1200"
    echo "wait 300"; echo "shot 14-race-start"
    echo "wait 900"; echo "shot 15-race"
    echo "film off"; echo "wav off"
    echo "wait 600"; echo "shot 16-race-later"
    echo "until @dsp_mode 0 21600"
    echo "wait 60"; echo "shot 17-result"
} > "$OUT/race/race.txt"
RIG="$OUT/rig" SECS=900 "$HERE/tools/atarisim/rig.sh" "$OUT/race/race.txt" "$OUT/race" > "$OUT/race/rig.log" 2>&1 || true
for d in lobby race; do
    for f in "$OUT/$d"/*.scr; do python3 "$HERE/tools/atarisim/topng.py" "$f" > /dev/null; done
    mv "$OUT/$d"/*.png "$OUT/" 2>/dev/null || true
done
for n in qualifying race; do
    [ -f "$OUT/race/$n.film" ] && python3 "$HERE/tools/atarisim/film2mp4.py" "$OUT/race/$n.film" "$OUT/$n.mp4" "$OUT/race/$n.wav" && cp "$OUT/race/$n.wav" "$OUT/$n.wav" && rm -f "$OUT/race/$n.film"
done
ls "$OUT"/*.png "$OUT"/*.mp4 "$OUT"/*.wav 2>/dev/null | wc -l
