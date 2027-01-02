#!/usr/bin/env bash
# pace.sh -- the PC's checks that need no server: the test build (make msdos
# TEST=1 AUTO=1) in MAME's PC of 4.77 MHz (VER=: machine.sh).
#
#   the car      the scripted drive of server/internal/car's test, 6000
#                steps: the same sum
#   the pace     driven round each circuit for twenty seconds, alone and
#                with four cars in a bunch in front: pictures a second, and
#                that the car's steps keep the time (60 a second)
#   the long way 12000 jiffies on each circuit, other cars about it: it is
#                still drawing at the end
#
#   tools/dosrig/pace.sh [OUTDIR]
# (MAME's VGA keeps no card's waits: the pictures a second of a real bus are
# tools/msdos/engcheck.sh time's, in 86Box.)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd); cd "$HERE"
OUT=$(realpath -m "${1:-$HERE/build/pace-dos-${VER:-vga}}"); mkdir -p "$OUT"
RIG=$OUT; RAM=${RAM:-640K}      # (the test build has the circuits in it: too big for a stock PCjr)
. tools/dosrig/machine.sh
B=build/msdos-test
export DOSSIM_NOFN=1 DOSSIM_MAMEARGS="$MAMEARGS" DOSSIM_MACHINE=$MACHINE MAME="$MAMEDIR" DOSSIM_PROG=$GAME DOSSIM_SECONDS=2400
[ -z "$RAMOPT" ] || export DOSSIM_RAMOPT=$RAMOPT DOSSIM_RAM=$RAM
begin() { printf 'poke race_auto 0\npoke race_pack 0\npoke test_track %d\npoke test_cmd 4\nwait 240\npoke race_pack %d\npoke race_auto 1\n' $1 $2; }
printf 'wait 30\npoke test_cmd 1\nuntil test_done 0 1 30000\npeek test_sum 2\nstack\n' > "$OUT/car.txt"
for t in 0 1 2; do
    { echo "wait 30"; for pack in 0 132; do begin $t $pack; echo "wait 300"
        for n in $(seq 21); do printf 'peek race_drawn 2\npeek car_steps 2\nwait 60\n'; done; echo "snap p$t-$pack"; done; } > "$OUT/pace$t.txt"
    { echo "wait 30"; begin $t $((t * 2 + 129)); printf 'wait 12000\npeek race_drawn 2\nwait 60\npeek race_drawn 2\nstack\nsnap long\n'; } > "$OUT/long$t.txt"
done
for s in ${SETS:-car pace0 pace1 pace2 long0 long1 long2}; do
    python3 tools/dossim/dossim.py $B/$game.exe $B/$game.map "$OUT/$s.txt" "$OUT/$s" > "$OUT/$s.log" 2>&1 &
done
wait
python3 - "$OUT" "$(grep -o 'const want = 0x[0-9a-f]*' server/internal/car/car_test.go | tail -n 1 | sed 's/.*0x//')" <<'PY'
import re, sys
fail = 0
read = lambda n: open("%s/%s.log" % (sys.argv[1], n)).read()
peeks = lambda n: [(w, int(b + a, 16), float(f)) for w, a, b, f in re.findall(r"PEEK (\w+) (\w\w) (\w\w) +\(mame frame \d+\) at ([\d.]+)", read(n))]
got = "%04x" % peeks("car")[0][1]
print("the car: %s, the server's %s" % (got, sys.argv[2])); fail |= got != sys.argv[2]
for t in range(3):
    v = peeks("pace%d" % t)
    for i in range(2):
        p = v[i * 42:i * 42 + 42]
        if len(p) != 42:
            print("circuit %d: not to the end" % t); fail = 1; continue
        d = [(b[1] - a[1]) & 0xFFFF for a, b in zip(p[::2], p[2::2])]
        secs = (p[-1][2] - p[1][2])
        off = ((p[-1][1] - p[1][1]) & 0xFFFF) / 60 / secs * 100 - 100
        print("circuit %d %s: %.1f pictures a second (the slowest %d), the car's time %+.1f%%" % (t, ("alone", "four cars")[i], sum(d) / 20, min(d), off))
        fail |= abs(off) > 2 or min(d) < 2
    v = peeks("long%d" % t)
    ok = len(v) == 2 and (v[1][1] - v[0][1]) & 0xFFFF >= 2
    print("the long way, circuit %d: %s; %s" % (t, "still driving" if ok else "LOST", " ".join(re.findall(r"STACK.*bytes", read("long%d" % t))))); fail |= not ok
sys.exit(fail)
PY
