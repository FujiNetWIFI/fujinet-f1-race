#!/usr/bin/env bash
# drive.sh -- the spike driven in Stella, in parts at once: every frame is
# 262 lines once it runs, whatever is done to it. The stick wiggled for
# minutes, a crash and the 150 steps it costs, a bump, and the car's
# scripted drive (its sum is the server's: 293d).
set -uo pipefail
cd "$(dirname "$0")/../.."
D=build/a26-spike/drive; rm -rf "$D"; mkdir -p "$D"
run() { # NAME TOKEN...
    local n=$1; shift; mkdir -p "$D/$n"
    LINES=262 timeout 100 tools/a26sim/vprobe "$D/$n" build/a26-spike/spike.bin -- f30 "$@" > "$D/$n.log" 2>&1
    awk -v n="$n" '/^ODD/ {split($5,f,":"); if (f[1]+0 > 15 && n != "script") bad++} /^MEM/ {m=m " | " substr($0,11)} END {print n ": " bad+0 " frames off" m}' "$D/$n.log"
}
for s in $(seq "${1:-4}"); do
    t=$(python3 -c "
import random
r=random.Random($s)
print(' '.join('k%s%d f%d'%(r.choice('LLRRUDDF'),r.randint(1,60),r.randint(1,90)) for _ in range(60)))")
    run "wiggle$s" $t xE6,12 &
done
# into the tree 124 across on slice 32
run crash w00E6=1F w00E7=00 w00EB=20 w00ED=7C w00F5=03 w00EF=02 f12 xE6,12 f100 xE6,12 f60 xE6,12 &
run bump w00E6=30 w00E7=00 w00E9=00 w00EB=2A w00ED=05 w00EF=03 w00D6=31 w00D7=00 w00D8=00 w00D9=00 f20 xE6,8 f10 xE6,8 &
run script w0083=C0 f600 xBC,3 &
wait
