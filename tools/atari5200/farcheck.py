#!/usr/bin/env python3
"""farcheck.py -- no call across the 5200's banks but through a far wrapper
(tools/atari5200/far.txt, mkfar.py).

    farcheck.py NAME OBJS -- NAME OBJS -- ... -- core OBJS

A bank's own code is only in that bank: a symbol one of its objects exports
(code, or read-only data) may be imported only by that bank's objects and by
far.s.o, whose wrappers pick the bank. od65 lists each object's imports and
exports. An object's variables are in RAM, so anyone's: those are told from
the rest by their segment in the map... which is not there yet when this
runs, so they are named here (RAM_OK), and the build fails on a new one
until it is.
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
_road_slices _road_shift _road_spare _road_end _road_late _road_begin ledge ledhi tand3 tdiv4
eyeslice eyefrac own_col _race_ctl _race_steps _race_touched _race_hold _race_drawn _race_mine
_green _clk_min _clk_sec _clk_60 _clk_on _car_steps _run_len _run_heard _run_every _run_at _auto_gas
_car_slice _car_frac _car_speed _car_lat _car_wheel _car_gear _car_wreck _in_steer _in_flags
_o_n _o_seat _o_flags _o_slice_lo _o_slice_hi _o_frac_lo _o_frac_hi _o_speed_lo _o_speed_hi _o_lat _o_wheel
_things _thing_n _track_theme _track_name _race_livery _race_auto _lamp_on _lamp_col
_car_laps _car_lap _car_best _car_last _car_seat ROWENT
_my_name _srv_host _srv_port _srv_table _miss_log _miss_i _miss_n
""".split())

# road.s is the rows' (W) but for road_pre and road_sync, which run with
# the road on the screen and are in the strips' bank (SEG_RACE: hw.inc):
# this check, an object at a time, cannot tell them apart.
# (and its ti3 is in the core's RODATA)
TWO_BANKS = {("*", "road_pre"), ("*", "_ovl_road_pre"), ("*", "_road_sync"), ("*", "ti3")}

if __name__ == "__main__":
    main()
