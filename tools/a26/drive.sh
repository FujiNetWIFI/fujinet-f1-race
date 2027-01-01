#!/usr/bin/env bash
# drive.sh -- the spike driven in Stella, in parts at once: every frame is
# 262 lines once it runs, whatever is done to it. The stick wiggled for
# minutes, a crash and the 150 steps it costs, a bump, and the car's
# scripted drive (its sum is the server's: 293d).
set -uo pipefail
cd "$(dirname "$0")/../.."
D=build/a26-spike/drive; rm -rf "$D"; mkdir -p "$D"
A() { # NAME [+N]: a cell's address, by the listing
    printf '%04X' $(( 0x$(grep -hoE "\b$1 : +[0-9A-F]+ -" build/a26-spike/sboot.lst build/a26-spike/stest.lst | head -1 | grep -oE ' [0-9A-F]+ ' | tr -d ' ') + ${2:-0} ))
}
run() { # NAME TOKEN...
    local n=$1; shift; mkdir -p "$D/$n"
    LINES=262 timeout 100 tools/a26sim/vprobe "$D/$n" build/a26-spike/spike.bin -- f90 "$@" > "$D/$n.log" 2>&1
    awk -v n="$n" '/^ODD/ {split($5,f,":"); if (f[1]+0 > 130 && n != "script") bad++} /^MEM/ {m=m " | " substr($0,11)} END {print n ": " bad+0 " frames off" m}' "$D/$n.log"
}
for s in $(seq "${1:-4}"); do
    t=$(python3 -c "
import random
r=random.Random($s)
print(' '.join('k%s%d f%d'%(r.choice('LLRRUDDF'),r.randint(1,60),r.randint(1,90)) for _ in range(60)))")
    run "wiggle$s" $t x$(A CSLICE),12 &
done
# into the first tree 124 across after slice 20; into the other car
SP() { echo "w$(A CSLICE)=$1 w$(A CSLICE 1)=00 w$(A ESLICE)=$1 w$(A ESLICE 1)=00 w$(A SHAPE)=60 f38 w$(A SHAPE)=00"; }
run crash $(SP 1E) w$(A CSPEED 1)=20 w$(A CLAT 1)=7C w$(A CGEAR)=02 f20 x$(A CSLICE),12 f100 x$(A CSLICE),12 f60 x$(A CSLICE),12 &
run bump $(SP 30) w$(A OSLICE)=31 w$(A OSLICE 1)=00 w$(A OFRAC)=00 w$(A OLAT)=00 w$(A CSPEED 1)=2A w$(A CLAT 1)=05 w$(A CGEAR)=03 f20 x$(A CSLICE),8 f10 x$(A CSLICE),8 &
run script w$(A SHAPE)=C0 f600 x$(A BSRC),3 &
wait
