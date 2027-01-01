#!/usr/bin/env bash
# margins.sh -- the least the timer has left (64 cycles a tick) when each of
# the frame's three waits is come to, over some driving.
cd "$(dirname "$0")/../.."
A=(); for l in VB1 SKYW OVW; do
    a=$(grep -oE "\b$l : +[0-9A-F]+ C" build/a26-spike/sboot.lst | grep -oE '[0-9A-F]{4}' | tail -1); A+=("b0:$a"); echo "$l $a"; done
for s in 1 2 3 4 5 6; do
    t=$(python3 -c "
import random
r=random.Random($s)
print(' '.join('h%s q45 u%s'%((c:=r.choice('LLRRF')),c) for _ in range(40)))")
    timeout 100 tools/a26sim/vprobe build/a26-spike/out build/a26-spike/spike.bin -- f60 w00EF=03 w00EB=20 "${A[@]}" $t 2>/dev/null | grep MARGIN | tail -3 &
done | sed 's/FujiNet:.*//' | grep MARGIN | sort
wait
