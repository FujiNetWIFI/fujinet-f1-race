#!/usr/bin/env python3
"""mkroad.py OUTDIR -- the Atari 2600 client's road kernel, generated:
OUTDIR/road0.inc, road1.inc... (a kernel bank's rows each) and rtab.inc (the
playfield's tables, in every kernel bank at the same addresses).

THE ROAD is ROWS rows of four scanlines. A row has two bytes in the
console's RAM:

    ROWX   where its left edge is, in the playfield's steps of four
           clocks: L + BIAS (L = 0 is the screen's left; -20 to 40)
    ROWH   how its kerbs move: the high four bits are missile 0's motion
           a line (the left kerb's step from the row above, the other way:
           the TIA moves an object LEFT by its motion), the low four
           missile 1's

Its width W, in steps, is the row's own (the view's; two rows have one
width), a constant of its code. A width has three tables, a register
each: the playfield's left half for every place of the road's left edge.
The right half is the same table twenty steps back (the playfield's two
halves are one pattern twice). So one index, X, and Y is free for what
stands on the road; and a road all in one half of the screen, or off one
side of it, is as right as any.

A line is 76 cycles and none waits for the beam: HMOVE first (the kerbs
move every line: straight between the playfield's steps), ten cycles of
the blank, the six stores each inside its window, twenty-one cycles at the
line's end. The generator counts every instruction and fails if a store
leaves its window or a line is not 76.
"""
import os
import re
import sys

# A store completing on cycle c changes the picture at colour clock 3c+2
# (FujiNet Golf's kernel, measured in Stella and on its cartridge).
WIN = {
    "HMOVE": (3, 3),
    "BK": (1, 22), "INK": (1, 22),
    "PF0L": (1, 21), "PF1L": (1, 27), "PF2L": (1, 37),
    "PF0R": (28, 48), "PF1R": (39, 53), "PF2R": (50, 64),
    "GRP": (1, 22),
    "AT0": (45, 45), "AT1": (42, 42),
    "HM": (28, 76),          # a motion: not while the last HMOVE's clocks run
}
LINE = 76
ROWS = 24
LINES = 4
BIAS = 20                    # ROWX = L + BIAS: 0 to 60
BREAKS = (4, 9, 14, 19)      # a bank of 2K ends after the third line of these rows
# the rows that share a width: a bank's rows have three widths at the most
GROUPS = (2, 2, 2, 2, 2, 2, 3, 3, 2, 2, 2)

# The player's car: rows OWN to OWN+4, the same every frame. Player 0 is its
# body (double width), player 1 both its tyres (one player four times as
# wide: two of it would be two right kerbs). Its bytes are in the code.
# What else stands on the road is above row FREE, where the two are set down
# again: player 1 on row FREE's first line, player 0 on the next row's.
FREE, OWN = 16, 18
WHITE, BODY, HELMET, TYRE = 0x0E, 0x44, 0x1C, 0x02
OWN_BODY = (0x18, 0xFF, 0x99, 0xBD, 0x3C, 0x7E, 0x7E, 0xFF, 0xFF)   # two lines each
OWN_TYRES = {20: 0xC3, 21: 0xC3, 22: 0xC3}                          # a row each
OWN_C0 = {17: HELMET, 18: WHITE, 19: BODY, 20: BODY, 21: BODY}      # from a row's third line on
OWN_C1 = {19: TYRE, 20: TYRE, 21: TYRE, 22: TYRE}                   # from a row's second line on


def widths():
    """A row's width in steps, the farthest first (a width has a page of
    tables): the spike's from 2 to 38 (the model's view replaces it)."""
    out = []
    for n in GROUPS:
        mid2 = 2 * len(out) + n - 1
        out += [2 + (36 * mid2 + ROWS - 1) // (2 * (ROWS - 1))] * n
    return out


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


def longer(code):
    """One of a run's stores a cycle longer: one cycle cannot be padded."""
    for item in reversed(code):
        if item["asm"].startswith("sta     ") and item["cyc"] == 3:
            reg = item["asm"].split()[1]
            item["asm"], item["cyc"] = "DB      $8D,%s,$00" % reg, 4
            item["note"] = ("sta %s, a cycle more. " % reg) + item["note"]
            return
    raise SystemExit("no store to make longer")


def fill(code, room, hold=()):
    """A run of `room` cycles: the code, padding, and its last instructions."""
    code, hold = [dict(i) for i in code], [dict(i) for i in hold]
    left = room - sum(i["cyc"] for i in code + hold)
    if left < 0:
        raise SystemExit("%d cycles too many: %s" % (-left, [i["asm"] for i in code + hold]))
    if left == 1:
        longer(code)
        left = 0
    return code + pad(left) + hold


def line(w, blank, tail, entered=False, hold=(), strobe=None):
    """A line from its cycle 0. blank: the ten cycles after HMOVE; tail:
    the twenty-one at its end; hold: its last instructions, whose A the
    next line's blank stores. entered: the line's first thirteen cycles
    were the bank before's (HMOVE, and the switch). strobe: a player set
    down among the playfield's stores (four cycles of the tail's)."""
    code = [] if entered else [ins("sta     HMOVE", 3, "HMOVE")] + fill(blank, 10)
    code += [ins("lda     T%d_0+20,x" % w, 4), ins("sta     PF0", 3, "PF0L"),
             ins("lda     T%d_1+20,x" % w, 4), ins("sta     PF1", 3, "PF1L"),
             ins("lda     T%d_2+20,x" % w, 4), ins("sta     PF2", 3, "PF2L"),
             ins("lda     T%d_0,x" % w, 4)]
    if strobe == "RESP1":
        code.append(ins("DB      $8D,RESP1,$00", 4, "AT1", "sta RESP1"))
    code.append(ins("sta     PF0", 3, "PF0R"))
    if strobe == "RESP0":
        code.append(ins("DB      $8D,RESP0,$00", 4, "AT0", "sta RESP0"))
    code += [ins("lda     T%d_1,x" % w, 4), ins("sta     PF1", 3, "PF1R"),
             ins("lda     T%d_2,x" % w, 4), ins("sta     PF2", 3, "PF2R")]
    return code + fill(tail, 17 if strobe else 21, hold)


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


def load(ptr, known):
    """Five cycles: a byte through a pointer by Y, or one that is known."""
    if known is None:
        return [ins("lda     (%s),y" % ptr, 5)]
    return [ins("lda     #$%02X" % known, 2), ins("bit     MTMP", 3)]


def shape0(sub):
    if sub < 2 * FREE:
        return None
    return OWN_BODY[sub - 2 * OWN] if 0 <= sub - 2 * OWN < len(OWN_BODY) else 0


def own(table, k, none):
    return None if k < FREE else table.get(k, none)


def kernel(w):
    """The rows, as the banks' parts: [(first cycle, text, code)...] each.

    Y counts the players' bytes: two lines each for player 0 (Y = twice the
    row, then one more), a row each for player 1.

      line A  blank: player 1's byte, which shows player 0's too (VDELP0
              holds that back till then)
              tail: player 1's colour got; the row's band, a bit shifted
              out of BAND into the carry and added to the darker green with
              its low bit set (which the TIA ignores)
      line B  blank: the ground's colour, player 1's
              tail: player 0's byte for lines C and D, its colour got
      line C  blank: player 1's byte again (and so player 0's), player 0's
              colour
              tail: player 0's byte for the next row, player 1's got
      line D  blank: nothing: a bank's end and the next one's start
              tail: the next row's byte, its kerbs' motions
    """
    banks, part = [], []
    for k in range(ROWS):
        wk, code = w[k], []
        top = [ins("lda     #GNDB", 2), ins("sta     COLUBK", 3, "BK", "the horizon's line"),
               ins("lda     #TAR", 2), ins("sta     COLUPF", 3, "INK")]
        show = [ins("lda     GTMP1", 3), ins("sta     GRP1", 3, "GRP")]
        band = [ins("asl     BAND+%d" % (k // 8), 5, None, "its band"), ins("lda     #GNDA+1", 2), ins("adc     #0", 2)]
        code += line(wk, show if k else top, load("C1P", own(OWN_C1, k, WHITE)) + [ins("sta     CTMP1", 3)], hold=band,
                     strobe={FREE: "RESP1", FREE + 1: "RESP0"}.get(k))
        code += line(wk, [ins("sta     COLUBK", 3, "BK"), ins("lda     CTMP1", 3), ins("sta     COLUP1", 3, "GRP")],
                     [ins("iny", 2)] + load("P0P", shape0(2 * k + 1)) + [ins("sta     GRP0", 3)] +
                     load("C0P", own(OWN_C0, k, WHITE)) + [ins("sta     CTMP0", 3)], hold=[ins("lda     GTMP1", 3)])
        code += line(wk, [ins("sta     GRP1", 3, "GRP"), ins("lda     CTMP0", 3), ins("sta     COLUP0", 3, "GRP")],
                     [ins("iny", 2)] + load("P0P", shape0(2 * k + 2)) + [ins("sta     GRP0", 3)] +
                     load("P1P", own(OWN_TYRES, k + 1, 0)) + [ins("sta     GTMP1", 3)])
        ends = k in BREAKS
        if ends:
            code += [ins("sta     HMOVE", 3, "HMOVE", "the fourth line:"),
                     ins("jmp     KNEXT%d" % (len(banks) + 1), 10, None, "the tail's switch to the next bank (thirteen cycles in)")]
        part.append((0, "; ---- row %d: %d steps wide ----\nROW%d:" % (k, wk, k), code))
        if ends:
            banks.append(part)
            part = []
        if k + 1 < ROWS:
            tail = [ins("ldx     ROWX+%d" % (k + 1), 3, None, "the next row"),
                    ins("lda     ROWH+%d" % (k + 1), 3), ins("sta     HMM0", 3, "HM", "its left kerb's motion: the high four bits"),
                    ins("asl     a", 2), ins("asl     a", 2), ins("asl     a", 2), ins("asl     a", 2),
                    ins("sta     HMM1", 3, "HM", "its right kerb's: the low four")]
            hold = []
        else:
            tail, hold = [], [ins("jmp     KDONE", 3, None, "(out: the line after is the caller's)")]
        size = [ins("lda     #$25", 2), ins("sta     NUSIZ0", 3, None, "the body: double width"),
                ins("lda     #$27", 2), ins("sta     NUSIZ1", 3, None, "the tyres: four times")] if k == FREE else []
        part.append((13 if ends else 0, "", line(wk, size, tail, entered=ends, hold=hold)))
    banks.append(part)
    return banks


def bits(pixels):
    """Twenty playfield pixels (the leftmost first) as PF0, PF1, PF2."""
    pf0 = sum(1 << (4 + i) for i in range(4) if pixels[i])
    pf1 = sum(1 << (7 - i) for i in range(8) if pixels[4 + i])
    pf2 = sum(1 << i for i in range(8) if pixels[12 + i])
    return pf0, pf1, pf2


def tables(wide):
    """A width's three tables, T<w>_n[i]: register n of a screen's half
    whose road, w steps wide, has its left edge at step i - 40 of the half
    (tar on the half's steps from there, w of them). The right half's
    registers are the entry at the row's byte (L + 20: the right half is
    twenty steps on); the left half's the one twenty after it. A width's
    three tables are in one page, from its first byte: an indexed load
    whose base and index carry into the next page is a cycle more, and
    the kernel's count is gone (a base twenty BEFORE a table did that)."""
    out = ["; generated by tools/a26/mkroad.py -- do not edit"]
    if len(wide) > 3:
        raise SystemExit("a bank's rows have %d widths: three pages of tables is what it has" % len(wide))
    for n, w in enumerate(wide):
        org = 0x1500 + 256 * n
        out.append("        IF      * > $%04X" % org)
        out.append('        ERROR   "the rows run into the tables"')
        out.append("        ENDIF")
        out.append("        ORG     $%04X" % org)
        for reg in range(3):
            tab = [bits([left <= p < left + w for p in range(20)])[reg] for left in range(-40, 41)]
            out.append("T%d_%d:" % (w, reg))
            for at in range(0, len(tab), 16):
                out.append("        DB      " + ",".join("$%02X" % t for t in tab[at:at + 16]))
    return out


def main():
    out = sys.argv[1]
    w = widths()
    for n, part in enumerate(kernel(w)):
        text, used = ["; generated by tools/a26/mkroad.py -- do not edit"], []
        for start, title, code in part:
            if title:
                text.append(title)
            jumps = code[-1]["asm"].startswith("jmp     KNEXT")
            text += walk("bank %d" % n, code, start, not jumps)
            for item in code:
                hit = re.match(r"lda     T(\d+)_", item["asm"])
                if hit and int(hit.group(1)) not in used:
                    used.append(int(hit.group(1)))
        with open(os.path.join(out, "road%d.inc" % n), "w") as fh:
            fh.write("\n".join(text) + "\n")
        with open(os.path.join(out, "rtab%d.inc" % n), "w") as fh:
            fh.write("\n".join(tables(used)) + "\n")
    # the spike's four roads (sboot.asm): a row's left edge, with BIAS
    shapes = ["; generated by tools/a26/mkroad.py -- do not edit"]
    for sh in range(4):
        left = []
        for k in range(ROWS):
            far = ROWS - 1 - k
            mid = (20, 20 + far * far // 30, 20 - far * far // 30, 26 - far // 3)[sh]
            left.append(max(-20, min(40, mid - w[k] // 2)) + BIAS)
        shapes.append("SHP%d:   DB      %s" % (sh, ",".join(str(x) for x in left)))
    shapes.append("SHPLO:  DB      " + ",".join("SHP%d&255" % n for n in range(4)))
    shapes.append("SHPHI:  DB      " + ",".join("SHP%d>>8" % n for n in range(4)))
    shapes.append("W0      EQU     %d" % w[0])
    with open(os.path.join(out, "shapes.inc"), "w") as fh:
        fh.write("\n".join(shapes) + "\n")
    with open(os.path.join(out, "rdefs.inc"), "w") as fh:
        fh.write("; generated by tools/a26/mkroad.py -- do not edit\nROWS    EQU     %d\nRBIAS   EQU     %d\n" % (ROWS, BIAS))
        fh.write("RWIDE   MACRO\n        DB      " + ",".join(str(x) for x in w) + "\n        ENDM\n")


if __name__ == "__main__":
    main()
