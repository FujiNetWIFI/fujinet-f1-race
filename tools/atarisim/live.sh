#!/usr/bin/env bash
# live.sh -- the Atari client's live gate: a whole evening in a private
# room. The 800XL boots the disk from FujiNet, goes into dev1 as its host,
# sets the other cars, and starts: qualifying, the grid, the race, the
# result, the room again, and a second race. A rig's build (RIG_AUTO) has
# hands for the car. Screens are kept along the way, and through both
# races the frames are counted: one made for every one shown, none still
# being written when the beam came back to the road.
#
#   tools/atarisim/live.sh [OUTDIR]      (PAL=1: a PAL machine; K48=1: the 48K
#                                         build on an 800; BOTS=n; LAPS=n;
#                                         EXTRA: as rig.sh's, e.g. other clients;
#                                         ASIM=tools/atarisim/asim-hw: the emulator
#                                         with the hardware's ways, hardware.patch;
#                                         REPORT=1: read OUTDIR's run again)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "${1:-$HERE/build/live-atari}")
BOTS=${BOTS:-7}
LAPS=${LAPS:-2}
mkdir -p "$OUT"
if [ -z "${REPORT:-}" ]; then    # (REPORT=1: only read a run that was made)
( cd "$HERE" && make atari${K48:+48} XFLAGS=-DRIG_AUTO > "$OUT/build.log" 2>&1 ) || { tail -20 "$OUT/build.log"; exit 1; }
tap() { printf '%s\nwait 6\n%s\nwait %s\n' "$1" "$2" "${3:-24}"; }
down() { tap "joy0 2" "joy0 0"; }
right() { tap "joy0 8" "joy0 0" 40; }
left() { tap "joy0 4" "joy0 0" 40; }
fire() { tap "trig0 1" "trig0 0" "${1:-24}"; }
race() {    # $1: its name; the cursor is on START
    fire 1
    echo "poke @race_auto 1"
    echo "untilne @race_ctl 0 1200"            # the lamps are out
    echo "shot $1-go"
    echo "trace $1.csv @road_spare,@road_spare+1,@race_drawn,@race_drawn+1,@road_late,@road_end,@race_ctl,@net_bad,@ns_hid,@run_at,@run_at+1,@run_at+2,@run_at+3,@road_begin"
    echo "until @dsp_mode 0 14400"              # the race's screen is gone: the board
    echo "trace off"
    echo "wait 60"
    echo "shot $1-board"
}
{
    echo "wait 120"; echo "coldstart"
    echo "untildl @dl_text 3600"; echo "wait 60"; echo "shot ask"
    fire 1
    echo "until @trk_ok 1 1200"; echo "wait 30"; echo "shot room"
    down                                        # LAPS
    for n in 1 2; do left; done                 # 3 to 1
    for n in $(seq 2 "$LAPS"); do right; done
    down                                        # OTHER CARS
    for n in 1 2 3; do left; done               # 3 to 0
    for n in $(seq 1 "$BOTS"); do right; done
    down; down; down                            # START
    echo "shot set"
    race q                                      # qualifying
    echo "until @dsp_mode 1 1200"               # the grid
    echo "wait 200"; echo "shot grid"
    echo "untilne @race_ctl 0 1200"
    echo "trace r1.csv @road_spare,@road_spare+1,@race_drawn,@race_drawn+1,@road_late,@road_end,@race_ctl,@net_bad,@ns_hid,@run_at,@run_at+1,@run_at+2,@run_at+3,@road_begin"
    echo "wait 600"; echo "shot r1-a"
    echo "wait 900"; echo "shot r1-b"
    echo "until @dsp_mode 0 21600"
    echo "trace off"
    echo "wait 60"; echo "shot r1-result"
    echo "wait 1200"; echo "shot room2"         # the room again
    # a second race: no qualifying this time
    for n in 1 2 3 4 5; do down; done
    tap "joy0 1" "joy0 0"                       # up, to QUALIFYING
    left
    down
    echo "shot set2"
    fire 1
    echo "poke @race_auto 1"
    echo "until @dsp_mode 1 1200"
    echo "untilne @race_ctl 0 1200"
    echo "trace r2.csv @road_spare,@road_spare+1,@race_drawn,@race_drawn+1,@road_late,@road_end,@race_ctl,@net_bad,@ns_hid,@run_at,@run_at+1,@run_at+2,@run_at+3,@road_begin"
    echo "wait 900"; echo "shot r2-a"
    echo "until @dsp_mode 0 21600"
    echo "trace off"
    echo "wait 60"; echo "shot r2-result"
    echo "peek @net_bad 1"
    echo "peek @ns_hid 1"
} > "$OUT/live.txt"
SECS=${SECS:-900} "$HERE/tools/atarisim/rig.sh" "$OUT/live.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
fi
grep -E "CRASH|until" "$OUT/rig.log" | grep -v "frame 12[0-9] " || true
# (ASIM=tools/atarisim/asim-hw, the emulator with the hardware's ways: a byte from the link read late, or lost)
if grep -q "^HW" "$OUT/asim.log" 2>/dev/null; then
    echo "the hardware's ways: $(grep -c '^HW late' "$OUT/asim.log") bytes read late, $(grep -c '^HW' "$OUT/asim.log") notes in all"
    # an interrupt of the display's that an IRQ hid must have been run by that IRQ's handler (nstream.s: HIDDEN)
    hid=$(grep -c '^HW lost nmi' "$OUT/asim.log" || true)
    ran=$(grep "^$(printf '%04x' "$((16#$(tail -1 "$OUT/script.txt" | cut -d' ' -f2)))"): " "$OUT/asim.log" | tail -1 | cut -d' ' -f2 || true)
    echo "interrupts of the display's hidden by an IRQ: $hid (mod 256: $((hid % 256))); the client ran, mod 256: $((16#${ran:-0}))"
    [ "$((hid % 256))" = "$((16#${ran:-0}))" ] || hidfail=1
    grep "^HW" "$OUT/asim.log" | grep -v "^HW late" | cut -c1-60 | sort | uniq -c | sort -rn | head -5 || true
fi
for f in "$OUT"/*.scr; do python3 "$HERE/tools/atarisim/topng.py" "$f" > /dev/null; done
fail=${hidfail:-0}
# the race's words are white on black (an OS that puts its own colour back
# over ours every blank made them grey)
python3 - "$OUT/r1-a.scr" <<'PY' || fail=1
import sys
d = open(sys.argv[1], "rb").read()
words = set(d[24 * 384:40 * 384]) - {0}
lamps = {c for c in words if c >> 4 in (3, 4)}        # (the lamps are red players)
if words - lamps != {0x0E}:
    print("the race's words are not white: colours", sorted("%02x" % c for c in words))
    sys.exit(1)
PY
for t in q r1 r2; do
    [ -f "$OUT/$t.csv" ] || { echo "$t: no trace"; fail=1; continue; }
    python3 - "$OUT/$t.csv" $t <<'PY' || fail=1
import sys
rows = [[int(x, 16) for x in l.strip().split(",")[2:]] for l in open(sys.argv[1]) if l.strip()]
rows = [r for r in rows if r[6] & 1]           # while the car may move
if len(rows) < 100:
    print("%s: the car never went" % sys.argv[2]); sys.exit(1)
spare = [r[0] | r[1] << 8 for r in rows]
drawn = [r[2] | r[3] << 8 for r in rows]
made = (drawn[-1] - drawn[0]) & 0xFFFF
left = sorted(((spare[i] - spare[i - 1]) & 0xFFFF) * 18 for i in range(1, len(rows)) if drawn[i] != drawn[i - 1])
late = (rows[-1][4] - rows[0][4]) & 0xFF
ends = [r[5] for r in rows[1:] if r[5] < 112]
print("%s: %d frames made in %d shown, %d of them late; cycles to spare: least %d, a tenth under %d, median %d; done by line %d at the latest; %d frames came spoiled" %
      (sys.argv[2], made, len(rows) - 1, late, left[0], left[len(left) // 10], left[len(left) // 2], 2 * max(ends), rows[-1][7]))
sys.exit(0 if made >= len(rows) - 3 and late == 0 else 1)
PY
done
exit $fail
