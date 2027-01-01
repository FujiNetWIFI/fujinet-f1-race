#!/usr/bin/env python3
# sound.py FILE.snd -- the two voices (vprobe's ANAME), as pitches by the frame.
import sys
L = [t for t in (tuple(int(x, 16) for x in l.split()) for l in open(sys.argv[1])) if len(t) == 6]
DIV = {1: 15, 4: 2, 12: 6, 6: 31}
name = lambda c, f: 'noise%d' % f if c not in DIV else '%dHz' % (31440 / DIV[c] / (f + 1))
for v in (0, 1):
    runs, prev = [], 0
    for i, r in enumerate(L):
        c, f, a = r[3 * v:3 * v + 3]
        k = (c & 15, f & 31, a & 15) if a & 15 else None
        if k != prev:
            runs.append([i, k, 0]); prev = k
        runs[-1][2] += 1
    print('voice', v, ' '.join('%d:%s/%dx%d' % (i, name(k[0], k[1]), k[2], n) for i, k, n in runs if k))
