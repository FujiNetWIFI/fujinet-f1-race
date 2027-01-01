#!/usr/bin/env python3
"""profile.py -- where a 7800 build's time goes, from a trace of MAME's
(a78sim.py: `dbg trace OUT/x.tr,maincpu,noloop,{tracelog "%02X ",b@ADDR}`
with ADDR far_bank's address: each line is the bank, the address and the
instruction).

    profile.py GAME.map TRACE [FRAMES]

Cycles are counted by each instruction's kind (a branch taken is one
more), and added up by the module the address is in (by the bank, for the
banks' own parts) and by the nearest name the map has at or under it.
"""
import collections
import glob
import os
import re
import sys

RMW = {"inc", "dec", "asl", "lsr", "rol", "ror"}
FIX = {"pha": 3, "php": 3, "pla": 4, "plp": 4, "rts": 6, "rti": 6, "brk": 7}
BR = {"bpl", "bmi", "bvc", "bvs", "bcc", "bcs", "bne", "beq"}
BANK_SEGS = {0: ("RCODE", "RRODATA", "ROWRO"), 1: ("SCODE", "SRODATA"), 2: ("PCODE", "PRODATA", "SPRRO"),
             3: ("XCODE", "XRODATA"), 4: ("LCODE", "LRODATA"), 5: ("MCODE", "MRODATA"), 6: ("TCODE", "TRODATA")}
CORE = ("STARTUP", "CODE", "RODATA", "ONCE")


def cost(op, arg):
    if op in FIX:
        return FIX[op]
    if op == "jsr":
        return 6
    if op == "jmp":
        return 5 if arg.startswith("(") else 3
    if op in BR:
        return 2
    if not arg or arg == "a":
        return 2
    if arg.startswith("#"):
        return 2
    store = op in ("sta", "stx", "sty")
    rmw = op in RMW
    if arg.startswith("("):
        return 6 if arg.endswith(", x)") or store else 5
    m = re.match(r"\$([0-9a-f]+)(, [xy])?$", arg)
    if not m:
        return 3
    zp = len(m.group(1)) <= 2
    idx = bool(m.group(2))
    if zp:
        return (6 if idx else 5) if rmw else (4 if idx else 3)
    if rmw:
        return 7 if idx else 6
    return 5 if idx and store else 4


def main():
    text = open(sys.argv[1]).read()
    segs = {}
    for line in re.search(r"Segment list:\s*\n-+\s*\n(.*?)\n\n", text, re.S).group(1).splitlines():
        p = line.split()
        if len(p) >= 4 and re.fullmatch(r"[0-9A-Fa-f]{6}", p[1]):
            segs[p[0]] = int(p[1], 16)
    mods = {}                   # segment -> [(start, end, module)]
    cur = None
    for line in re.search(r"Modules list:\s*\n-+\s*\n(.*?)\n\n", text, re.S).group(1).splitlines():
        if not line.startswith(" "):
            cur = re.sub(r".*[/(]", "", line.strip().rstrip(":")).rstrip(")")
            continue
        m = re.match(r"\s+(\w+)\s+Offs=([0-9A-Fa-f]+)\s+Size=([0-9A-Fa-f]+)", line)
        if m and m.group(1) in segs and int(m.group(3), 16):
            s = segs[m.group(1)] + int(m.group(2), 16)
            mods.setdefault(m.group(1), []).append((s, s + int(m.group(3), 16), cur))
    names = sorted((int(a, 16), n) for n, a in re.findall(
        r"(\S+)\s+([0-9A-F]{6})\s+R?LA", text.split("Exports list by name:")[1].split("Exports list by value:")[0]))
    # a module's own labels, from its listing if LISTINGS has one (ca65 -l): by segment
    MACROS = {"SEG_ROWS": "RCODE", "SEG_ROWSRO": "RRODATA", "SEG_RACE": "SCODE", "SEG_RACERO": "SRODATA", "SEG_SPR": "PCODE",
              "SEG_SPRRO": "PRODATA", ".code": "CODE", ".rodata": "RODATA", ".bss": "BSS", ".zeropage": "ZEROPAGE", ".data": "DATA"}
    labels = {}                 # (module, segment) -> [(offset, label)]
    for path in glob.glob(os.environ.get("LISTINGS", "build/lst") + "/*.lst"):
        mod = os.path.basename(path)[:-4] + ".s.o"
        seg = "CODE"
        for line in open(path, errors="replace"):
            m = re.match(r"([0-9A-F]{6})r? \d+\s+(?:[0-9A-Frx]{2} )*\s*(.*)$", line.rstrip())
            if not m:
                continue
            src = m.group(2)
            sm = re.match(r'\s*\.segment\s+"(\w+)"', src)
            if sm:
                seg = sm.group(1)
            for key, val in MACROS.items():
                if re.match(r"\s*" + re.escape(key) + r"\b", src):
                    seg = val
            lm = re.match(r"(@?\w+):", src)
            if lm and not lm.group(1).startswith("@"):
                labels.setdefault((mod, seg), []).append((int(m.group(1), 16), lm.group(1)))

    def where(bank, pc):
        segl = CORE if pc >= 0xC000 else BANK_SEGS.get(bank, ()) if pc >= 0xAA00 else ()
        for seg in segl:
            for s, e, mod in mods.get(seg, ()):
                if s <= pc < e:
                    name = ""
                    if (mod, seg) in labels:
                        for a, n in labels[(mod, seg)]:
                            if a <= pc - s:
                                name = n
                        return mod, name
                    for a, n in names:      # (names of other banks at the same address are taken too: by eye)
                        if a <= pc and a >= s:
                            name = n
                        if a > pc:
                            break
                    return mod, name
        return "console" if pc < 0x8000 or pc >= 0xF000 else "?", ""

    by_mod, by_name = collections.Counter(), collections.Counter()
    total = 0
    last = None
    for line in open(sys.argv[2], errors="replace"):
        m = re.match(r"([0-9A-F]{2}) ([0-9A-F]{4}): (\w+)\s*(.*)$", line.strip())
        if not m:
            continue
        bank, pc, op, arg = int(m.group(1), 16), int(m.group(2), 16), m.group(3), m.group(4).strip()
        if last and last[2] in BR and pc != last[1] + 2:
            by_mod[last[3]] += 1
            by_name[last[3:5]] += 1
            total += 1
        c = cost(op, arg)
        mod, name = where(bank, pc)
        by_mod[mod] += c
        by_name[(mod, name)] += c
        total += c
        last = (bank, pc, op, mod, name)
    frames = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    print("%d cycles a frame" % (total / frames))
    for mod, c in by_mod.most_common():
        print("%-14s %6d" % (mod, c / frames))
        for (m2, name), c2 in sorted(by_name.items(), key=lambda kv: -kv[1]):
            if m2 == mod and c2 / frames >= 60:
                print("    %-22s %6d" % (name, c2 / frames))


if __name__ == "__main__":
    main()
