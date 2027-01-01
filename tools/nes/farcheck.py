#!/usr/bin/env python3
"""farcheck.py -- no call across the NES's banks at $8000 but through a far
wrapper (tools/nes/far.txt, tools/atari7800/mkfar.py).

    farcheck.py NAME OBJS -- NAME OBJS -- ... -- core OBJS

A bank's own code is only in that bank: a symbol one of its objects exports
(code, or read-only data) may be imported only by that bank's objects and by
far.s.o, whose wrappers pick the bank. od65 lists each object's imports and
exports. An object's variables are in RAM, so anyone's: they are named here
(RAM_OK), and the build fails on a new one until it is. (As the 7800's
tools/atari7800/farcheck.py.)
"""
import re
import subprocess
import sys


def dump(obj, what):
    out = subprocess.run(["od65", "--dump-" + what, obj], capture_output=True, text=True, check=True).stdout
    return set(re.findall(r'Name:\s+"([^"]+)"', out))


def main():
    groups, cur = {}, None
    for a in sys.argv[1:]:
        if a == "--":
            cur = None
        elif cur is None:
            cur = groups.setdefault(a, [])
        else:
            cur.append(a)
    owner = {}
    for g, objs in groups.items():
        if g == "core":
            continue
        for o in objs:
            for s in dump(o, "exports"):
                owner[s] = (g, o)
    bad = []
    for g, objs in groups.items():
        for o in objs:
            if o.endswith("far.s.o"):
                continue
            for s in dump(o, "imports"):
                if (s in owner and owner[s][0] != g and s not in RAM_OK and not s.startswith("__")
                        and (o.split("/")[-1], s) not in TWO_BANKS and ("*", s) not in TWO_BANKS):
                    bad.append("%s (%s) uses %s from bank %s's own (%s): add it to far.txt, or to farcheck's RAM_OK if it is a variable"
                               % (o, g, s, owner[s][0], owner[s][1]))
    for b in sorted(bad):
        print("farcheck: " + b, file=sys.stderr)
    if bad:
        sys.exit(1)


# variables (in RAM, or the zero page) that a bank's own objects export
RAM_OK = set("""
_road_slices _track_theme _track_name _things _thing_n _race_livery _race_auto
_car_laps _car_lap _car_best _car_last _car_seat
_my_name _srv_host _srv_port _srv_table
_spr_n
""".split())

TWO_BANKS = set()

if __name__ == "__main__":
    main()
