#!/usr/bin/env python3
# odd2.py PROBE.TXT -- with no race on, the frames that were not 262 lines: by
# their length, the screen, what the link was at, and who last called POLL.
import collections, glob, re, sys
B = 'build/a26-live/'
BANK = {8: 'sid', 9: 'sproj', 12: 'snet', 13: 'sscr', 14: 'sui', 6: 'sinit', 11: 'swin'}
def syms(f):
    out = {}
    for m in re.finditer(r'\*?([A-Z][A-Z0-9_]*) : +([0-9A-F]{1,4}) ([-C])', open(B + f + '.lst', errors='replace').read()):
        out[m[1]] = (int(m[2], 16), m[3])
    return out
S = {n: syms(f) for n, f in BANK.items()}
cell = {k: v[0] for k, v in S[8].items()}
def near(bank, a):
    c = [(v[0], k) for k, v in S.get(bank, {}).items() if v[1] == 'C' and v[0] <= a]
    if not c: return f'{bank}:{a:04X}'
    v, k = max(c); return f'{BANK[bank]}:{k}+{a - v}'
cnt = collections.Counter()
for m in re.finditer(r'ODD (\d+) lines, frame (\d+): pc (\S+) ([0-9A-F]{256})', open(sys.argv[1], errors='replace').read()):
    b = bytes.fromhex(m[4]); g = lambda n: b[cell[n] - 128]
    s = g('SAVS'); stk = b[s - 127:]
    r = [stk[i] | stk[i + 1] << 8 for i in range(0, min(len(stk) - 1, 4), 2)]
    cnt[(int(m[1]), g('SN'), g('SNW'), f"{g('NSTATE'):02X}", near(g('RESB'), r[0]) if r else '', near(g('RESB'), r[1]) if len(r) > 1 else '')] += 1
print('lines sn snw link caller')
for k, n in cnt.most_common(25): print(n, *k)
