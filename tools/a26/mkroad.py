#!/usr/bin/env python3
"""mkroad.py OUTDIR -- the Atari 2600 client's road kernel, generated:
OUTDIR/road0.inc, road1.inc... (a kernel bank's rows each) and rtab.inc (the
playfield's tables, in every kernel bank at the same addresses).

THE ROAD is ROWS rows of four scanlines. A row has two bytes in the
console's RAM:

    ROWX   where its left edge is, in the playfield's steps of four
           clocks: L + BIAS (L = 0 is the screen's left)
    ROWH   how its kerbs move: the high four bits are missile 0's motion
           a line (the left kerb's step from the row above, the other way:
           the TIA moves an object LEFT by its motion), the low four
           missile 1's

Its width W, in steps, is the row's own (the view's), a constant of its
code. The left half's three registers are "tar from L to the middle", a
table by L; the right half's "tar from the middle to R", a table by R = L
+ W: so one index, X, and Y is free for what stands on the road.

A line is 76 cycles and none waits for the beam: HMOVE first (the kerbs
move every line: straight between the playfield's steps), ten cycles of
the blank, the six stores each inside its window, twenty-one cycles at the
line's end. The generator counts every instruction and fails if a store
leaves its window or a line is not 76.
"""
import os
import sys

# A store completing on cycle c changes the picture at colour clock 3c+2
# (FujiNet Golf's kernel, measured in Stella and on its cartridge).
WIN = {
    "HMOVE": (3, 3),
    "BK": (1, 22), "INK": (1, 22),
    "PF0L": (1, 21), "PF1L": (1, 27), "PF2L": (1, 37),
    "PF0R": (28, 48), "PF1R": (39, 53), "PF2R": (50, 64),
    "HM": (28, 76),          # a motion: not while the last HMOVE's clocks run
}
LINE = 76
ROWS = 24
LINES = 4
BIAS = 40                    # ROWX = L + BIAS
PER_BANK = 6                 # rows in a bank of 2K, with the tables


def widths():
    """A row's width in steps, the farthest first (the spike's: a straight
    line from 2 to 38; the model's view replaces it)."""
    return [2 + (36 * k + ROWS // 2) // (ROWS - 1) for k in range(ROWS)]


def ins(asm, cyc, win=None, note=""):
    return {"asm": asm, "cyc": cyc, "win": win, "note": note}


def pad(cycles):
    out = []
    if cycles == 1:
        raise SystemExit("a pad of one cycle")
    if cycles & 1:
        out.append(ins("bit     MTMP", 3))
        cycles -= 3
    while cycles > 0:
        out.append(ins("nop", 2))
        cycles -= 2
    return out


def line(w, blank, tail, entered=False, out=()):
    """A line from its cycle 0. blank: the ten cycles after HMOVE; tail:
    the twenty-one at its end, and out its last instruction (a jump).
    entered: the line's first thirteen cycles were the bank before's
    (HMOVE, and the switch)."""
    out = list(out)
    code = []
    if not entered:
        code = [ins("sta     HMOVE", 3, "HMOVE")]
        used = sum(i["cyc"] for i in blank)
        if used > 10:
            raise SystemExit("a blank of %d cycles" % used)
        code += blank + pad(10 - used)
    code += [ins("lda     LT0,x", 4), ins("sta     PF0", 3, "PF0L"),
             ins("lda     LT1,x", 4), ins("sta     PF1", 3, "PF1L"),
             ins("lda     LT2,x", 4), ins("sta     PF2", 3, "PF2L"),
             ins("lda     RT0+%d,x" % w, 4), ins("sta     PF0", 3, "PF0R"),
             ins("lda     RT1+%d,x" % w, 4), ins("sta     PF1", 3, "PF1R"),
             ins("lda     RT2+%d,x" % w, 4), ins("sta     PF2", 3, "PF2R")]
    tail = [dict(i) for i in tail]
    used = sum(i["cyc"] for i in tail) + sum(i["cyc"] for i in out)
    if used > 21:
        raise SystemExit("a tail of %d cycles" % used)
    if used == 20:
        # one cycle cannot be padded: its last store to a TIA register
        # takes four (the absolute form)
        for item in reversed(tail):
            if item["asm"].startswith("sta     ") and item["cyc"] == 3:
                reg = item["asm"].split()[1]
                item["asm"], item["cyc"] = "DB      $8D,%s,$00" % reg, 4
                item["note"] = ("sta %s, the absolute form: a cycle more. " % reg) + item["note"]
                used += 1
                break
    return code + tail + pad(21 - used) + out


def walk(name, code, start=0, whole=True):
    cycle, lines = start, []
    for item in code:
        cycle += item["cyc"]
        ends = cycle % LINE if cycle % LINE else LINE
        if item["win"]:
            low, high = WIN[item["win"]]
            if not low <= ends <= high:
                raise SystemExit("%s: `%s` completes on cycle %d, outside %s %d-%d"
                                 % (name, item["asm"], ends, item["win"], low, high))
        lines.append("        %-28s; %3d %s" % (item["asm"], ends, item["note"]))
    if whole and cycle % LINE:
        raise SystemExit("%s: %d cycles" % (name, cycle))
    return lines


def row(k, w):
    """Row k: entered on cycle 0 of its first line with X its ROWX, its
    kerbs' motions set. A bank's first row (but the first of all) is
    entered on cycle 13 of that line: the bank before did its HMOVE and
    the switch, and its colours wait a line."""
    first = k % PER_BANK == 0 and k > 0
    last = k % PER_BANK == PER_BANK - 1 and k + 1 < ROWS
    ground = "GNDA" if k & 1 else "GNDB"     # (the spike's bands: a row each)
    tar = "TARA" if k & 1 else "TARB"
    colours = [ins("lda     #%s" % ground, 2), ins("sta     COLUBK", 3, "BK"),
               ins("lda     #%s" % tar, 2), ins("sta     COLUPF", 3, "INK")]
    code = line(w[k], [] if first else colours, [], entered=first)
    code += line(w[k], colours if first else [], [])
    code += line(w[k], [], [])
    if k + 1 < ROWS:
        tail = [ins("ldx     ROWX+%d" % (k + 1), 3, None, "the next row"),
                ins("lda     ROWH+%d" % (k + 1), 3), ins("sta     HMM0", 3, "HM", "its left kerb's motion: the high four bits"),
                ins("asl     a", 2), ins("asl     a", 2), ins("asl     a", 2), ins("asl     a", 2),
                ins("sta     HMM1", 3, "HM", "its right kerb's: the low four")]
        code += line(w[k], [], tail)
    else:
        code += line(w[k], [], [], out=[ins("jmp     KDONE", 3, None, "(out: the line after is the caller's)")])
    if last:
        code += [ins("sta     HMOVE", 3, "HMOVE", "the next row's first line:"),
                 ins("jmp     KNEXT%d" % (k // PER_BANK + 1), 10, None, "the tail's switch to its bank (thirteen cycles in)")]
    return ["; ---- row %d: %d steps wide ----" % (k, w[k]), "ROW%d:" % k] + walk("row %d" % k, code, 13 if first else 0, not last)


def bits(pixels):
    """Twenty playfield pixels (the leftmost first) as PF0, PF1, PF2."""
    pf0 = sum(1 << (4 + i) for i in range(4) if pixels[i])
    pf1 = sum(1 << (7 - i) for i in range(8) if pixels[4 + i])
    pf2 = sum(1 << i for i in range(8) if pixels[12 + i])
    return pf0, pf1, pf2


def tables(w):
    """LTn[x]: the left half with tar from L = x - BIAS on; RTn[x]: the
    right half with tar up to R = x - BIAS. A table is all in one page:
    an indexed load that crosses a page's end is a cycle more, and the
    kernel's count is gone."""
    most = BIAS + 40 + max(w) + 1
    left = [bits([p >= x - BIAS for p in range(20)]) for x in range(BIAS + 41)]
    right = [bits([20 + p < x - BIAS for p in range(20)]) for x in range(most)]
    if 3 * len(left) > 256 or 2 * len(right) > 256:
        raise SystemExit("the tables are more than their pages")
    out = ["; generated by tools/a26/mkroad.py -- do not edit"]
    pages = (("LT", left, (0, 1, 2), 0x1500), ("RT", right, (0, 1), 0x1600), ("RT", right, (2,), 0x1700))
    for name, tab, which, org in pages:
        out.append("        IF      * > $%04X" % org)
        out.append('        ERROR   "the rows run into the tables"')
        out.append("        ENDIF")
        out.append("        ORG     $%04X" % org)
        for n in which:
            out.append("%s%d:" % (name, n))
            for at in range(0, len(tab), 16):
                out.append("        DB      " + ",".join("$%02X" % t[n] for t in tab[at:at + 16]))
    return out


def main():
    out = sys.argv[1]
    w = widths()
    for bank in range(ROWS // PER_BANK):
        text = ["; generated by tools/a26/mkroad.py -- do not edit"]
        for k in range(bank * PER_BANK, (bank + 1) * PER_BANK):
            text += row(k, w)
        with open(os.path.join(out, "road%d.inc" % bank), "w") as fh:
            fh.write("\n".join(text) + "\n")
    with open(os.path.join(out, "rtab.inc"), "w") as fh:
        fh.write("\n".join(tables(w)) + "\n")
    with open(os.path.join(out, "rdefs.inc"), "w") as fh:
        fh.write("; generated by tools/a26/mkroad.py -- do not edit\nROWS    EQU     %d\nRBIAS   EQU     %d\n" % (ROWS, BIAS))
        fh.write("RWIDE   MACRO\n        DB      " + ",".join(str(x) for x in w) + "\n        ENDM\n")


if __name__ == "__main__":
    main()
