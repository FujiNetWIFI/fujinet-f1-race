#!/usr/bin/env bash
# materials.sh -- what a checkpoint is looked at by, for the 5200: every
# screen as a picture (two evenings on FujiNet Go Atari 5200's core against
# a private server: one from the title, one into dev1 with seven other
# cars and hands for the car), and a drive as a clip with its sound (the
# test build on asim as a 5200: the Go core's runner keeps no sound).
#
#   tools/a52sim/materials.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/checkpoint2/atari5200}")
mkdir -p "$OUT/lobby" "$OUT/race" "$OUT/drive"
( cd "$HERE" && make atari5200 XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 && make atari5200 TEST=1 >> "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf '%s\nwait 6\n%s\nwait %s\n' "$1" "$2" "${3:-24}"; }
down() { tap "joy0 2" "joy0 0"; }
right() { tap "joy0 8" "joy0 0" 40; }
left() { tap "joy0 4" "joy0 0" 40; }
fire() { tap "trig0 1" "trig0 0" "${1:-24}"; }
# ---- from the title ----
{
    echo "wait 400"; echo "shot 01-title"
    fire 90
    echo "shot 02-name"
    echo "joy0 2"; echo "wait 34"; echo "joy0 0"; echo "wait 20"     # the wheel, held
    fire 30
    down; fire 30
    echo "joy0 1"; echo "wait 10"; echo "joy0 0"; echo "wait 20"; fire 30
    echo "shot 03-name-picked"
    echo "pad start"
    echo "wait 420"; echo "shot 04-rooms"
    down; echo "shot 05-rooms-second"
    fire 120
    echo "shot 06-ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 60"; echo "shot 07-room"
} > "$OUT/lobby/lobby.txt"
NAME= ROOM= RIG="$OUT/rig" SECS=120 "$HERE/tools/a52sim/rig.sh" "$OUT/lobby/lobby.txt" "$OUT/lobby" > "$OUT/lobby/rig.log" 2>&1 || true
# ---- an evening ----
{
    echo "wait 400"; echo "shot 08-ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 30"
    down; left; left; right                     # LAPS: 2
    down; left; left; left
    for n in 1 2 3 4 5 6 7; do right; done      # OTHER CARS: 7
    down; down; down
    echo "shot 09-room-set"
    fire 1
    echo "poke @race_auto 1"
    echo "untilne @race_ctl 0 1200"
    echo "shot 10-qualifying-go"
    echo "wait 900"; echo "shot 11-qualifying"
    echo "until @dsp_mode 0 14400"
    echo "wait 60"; echo "shot 12-qualifying-times"
    echo "until @dsp_mode 1 1200"
    echo "wait 200"; echo "shot 13-grid"
    echo "untilne @race_ctl 0 1200"
    echo "wait 300"; echo "shot 14-race-start"
    echo "wait 900"; echo "shot 15-race"
    echo "wait 600"; echo "shot 16-race-later"
    echo "until @dsp_mode 0 21600"
    echo "wait 60"; echo "shot 17-result"
} > "$OUT/race/race.txt"
RIG="$OUT/rig" SECS=900 "$HERE/tools/a52sim/rig.sh" "$OUT/race/race.txt" "$OUT/race" > "$OUT/race/rig.log" 2>&1 || true
for d in lobby race; do
    python3 "$HERE/tools/a52sim/xrgb2png.py" "$OUT/$d"/*.xrgb
    for f in "$OUT/$d"/*.png; do magick "$f" -filter point -resize 200% "$OUT/$(basename "$f")"; done
done
# ---- a drive, with its sound (the test build: a lap of the first circuit, four other cars) ----
MAP=$HERE/build/a52-test/f1.map
sym() { python3 - "$MAP" "$1" <<'PY'
import re, sys
t = open(sys.argv[1]).read().split("Exports list by name:")[1].split("Exports list by value:")[0]
s = {n: int(a, 16) for n, a in re.findall(r"(\S+)\s+([0-9A-F]{6})\s+\S+", t)}
print("%04x" % s[sys.argv[2]])
PY
}
{
    echo "wait 300"
    echo "poke $(sym _test_track) 0"
    echo "poke $(sym _test_cmd) 4"
    echo "wait 60"
    echo "wav drive.wav"; echo "film drive.film"
    for n in 1 2 3; do echo "wait 150"; echo "joy0 2"; echo "wait 4"; echo "joy0 0"; done
    for k in 0 1 2 3; do
        printf 'poke %x %x\npoke %x %x\npoke %x 0\npoke %x %x\npoke %x %x\npoke %x %x\n' \
            $((0x$(sym _o_seat) + k)) $((k + 1)) $((0x$(sym _o_slice_lo) + k)) $((40 + 9 * k)) $((0x$(sym _o_slice_hi) + k)) \
            $((0x$(sym _o_lat) + k)) $(( (k * 37 + 226) % 256 )) $((0x$(sym _o_speed_lo) + k)) $(( (9000 + 700 * k) % 256 )) $((0x$(sym _o_speed_hi) + k)) $(( (9000 + 700 * k) / 256 ))
    done
    echo "poke $(sym _o_n) 4"
    echo "wait 900"
    echo "film off"; echo "wav off"
} > "$OUT/drive/drive.txt"
"$HERE/tools/atarisim/asim" -5200 "$HERE/_cache/roms/5200.rom" "$HERE/r2r/atari5200-test/f1.a52" "$OUT/drive/drive.txt" "$OUT/drive" > "$OUT/drive/log" 2>&1
python3 "$HERE/tools/atarisim/film2mp4.py" "$OUT/drive/drive.film" "$OUT/drive.mp4" "$OUT/drive/drive.wav" && cp "$OUT/drive/drive.wav" "$OUT/drive.wav" && rm -f "$OUT/drive/drive.film"
ls "$OUT"/*.png "$OUT"/*.mp4 "$OUT"/*.wav 2>/dev/null | wc -l
