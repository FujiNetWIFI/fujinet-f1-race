#!/usr/bin/env bash
# live3.sh -- three live qualifying laps at once, the stick wiggled: each
# one's frames by length, and the link's cells at the end.
cd "$(dirname "$0")/../.."
tools/a26/both.sh || exit 1
A(){ grep -ohE "\b$1 : +[0-9A-F]+ -" build/a26-live/s{net,boot}.lst | head -1 | awk '{print $3}'; }
for k in 1 2 3; do
    t=$(python3 -c "
import random
r=random.Random($k)
print(' '.join('K%s%d r%d'%(r.choice('LRLRD'),r.randint(2,20),r.randint(5,40)) for _ in range(${N:-40})))")
    ( SECS=110 tools/a26/live.sh build/a26-rig$k r$((180+20*k)) KF10 r380 $t x$(A FNSEQ),14 x$(A CSLICE),12 x$(A OSLICE),8 sa r1 sb > build/a26-rig$k.out 2>&1 ) &
done; wait
for k in 1 2 3; do echo "== $k"; grep 'LINES\|MEM' build/a26-rig$k.out; grep -c 'ODD' build/a26-rig$k.out; done
