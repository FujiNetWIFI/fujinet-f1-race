#!/usr/bin/env python3
"""mamecheck.py -- a second opinion on the NES client's picture: the test
build in MAME's NES with its FujiNet cartridge (~/Workspace/mame), the car
stood at some of the gate's places (server/cmd/nescheck's), each screen
against the server's model from the words down. MAME's colours are its own:
each of the model's must be one of them, everywhere, and no two of the
model's the same one.

    mamecheck.py [-n PLACES] [--machine nespal] [OUTDIR]

(tools/nessim/gates.sh is the gate, in FujiNet Go NES's core: every place,
every pixel. This is that the timed loop's writes fall where another
emulator's PPU wants them too.)
"""
import argparse
import glob
import os
import re
import shutil
import subprocess
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MAME = os.environ.get("MAME", os.path.expanduser("~/Workspace/mame/mame"))
FROM = 24
LUA = r"""
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local ops, at, wait = OPS, 1, 0
_G.keep = emu.add_machine_frame_notifier(function()
    if wait > 0 then wait = wait - 1 return end
    while at <= #ops do
        local op = ops[at]
        at = at + 1
        if op[1] == "w" then wait = op[2] return end
        if op[1] == "p" then for i = 3, #op do mem:write_u8(op[2] + i - 3, op[i]) end end
        if op[1] == "s" then manager.machine.video:snapshot() end
    end
    manager.machine:exit()
end)
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-n", type=int, default=34)
    ap.add_argument("--machine", default="nes")
    ap.add_argument("out", nargs="?", default=os.path.join(ROOT, "build", "mame-nes"))
    arg = ap.parse_args()
    out = os.path.join(os.path.abspath(arg.out), arg.machine)
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    subprocess.run(["go", "run", "./cmd/nescheck", "-script", out + "/places.txt", "-model", out],
                   cwd=os.path.join(ROOT, "server"), check=True, capture_output=True)
    syms = dict(re.findall(r"(_\w+)\s+([0-9A-F]{6}) ", open(os.path.join(ROOT, "build", "nes-test", "f1.map")).read()))

    def addr(name):
        base, _, plus = name.partition("+")
        return int(syms[base], 16) + int(plus or 0)

    # the scenario's places, every so-manieth kept (a circuit's change is always kept)
    lines = open(out + "/places.txt").read().split("\n")
    blocks, cur = [], []
    for line in lines:
        cur.append(line)
        if line.startswith("raw "):
            blocks.append(cur)
            cur = []
    keep = set(range(0, len(blocks), max(1, len(blocks) // arg.n)))
    ops, shots = [], []
    for n, block in enumerate(blocks):
        for line in block:
            f = line.split()
            if not f:
                continue
            if f[0] == "poke" and (n in keep or f[1] in ("_test_track", "_test_cmd")):
                ops.append('{"p",%d,%s}' % (addr(f[1]), ",".join(f[2:])))
            elif f[0] == "wait" and (n in keep or int(f[1]) > 14):
                ops.append('{"w",%d}' % int(f[1]))
            elif f[0] == "raw" and n in keep:
                ops.append('{"s"}')
                shots.append(int(f[1][1:4]))
    with open(out + "/run.lua", "w") as fh:
        fh.write(LUA.replace("OPS", "{" + ",".join(ops) + "}"))
    # (a network of its own: the cartridge finds no FujiNet, which the test build doesn't ask)
    res = subprocess.run(["unshare", "-rn", MAME, arg.machine, "-rompath", os.path.dirname(MAME) + "/roms", "-nes_slot", "fujinet",
                          "-cart", os.path.join(ROOT, "r2r", "nes-test", "f1.nes"), "-nothrottle", "-video", "none", "-sound", "none",
                          "-joystickprovider", "none", "-skip_gameinfo", "-autoboot_delay", "0", "-autoboot_script", out + "/run.lua",
                          "-snapshot_directory", out, "-snapview", "native", "-cfg_directory", out, "-nvram_directory", out,
                          "-seconds_to_run", "600"],
                         cwd=out, capture_output=True, text=True, timeout=900)
    pngs = sorted(glob.glob(out + "/**/*.png", recursive=True))
    if len(pngs) != len(shots):
        sys.exit("mamecheck: %d pictures of %d: %s" % (len(pngs), len(shots), res.stderr[-600:]))
    wrong = pixels = 0
    for png, place in zip(pngs, shots):
        got = Image.open(png).convert("RGB")
        if got.size != (256, 240):
            sys.exit("mamecheck: a picture of %dx%d" % got.size)
        want = open(out + "/m%03d.raw" % place, "rb").read()
        hues, bad = {}, []
        for idx, (rgb, ink) in enumerate(zip(got.get_flattened_data() if hasattr(got, 'get_flattened_data') else got.getdata(), want)):
            if idx >= FROM * 256:
                hues.setdefault(ink, {}).setdefault(rgb, []).append(idx)
        first = {}
        for ink, seen in sorted(hues.items()):
            most = max(seen, key=lambda rgb: len(seen[rgb]))
            bad += [idx for rgb, where in seen.items() if rgb != most for idx in where]
            # (and two of the model's colours are two of MAME's: but the PPU's blacks, which are one)
            if most in first and not (ink & 15 >= 13 and first[most] & 15 >= 13):
                bad += seen[most]
            first.setdefault(most, ink)
        if bad:
            wrong += 1
            pixels += len(bad)
            if wrong <= 6:
                print("place %d: %d pixels, lines %d-%d, columns %d-%d (%s)" % (
                    place, len(bad), min(bad) // 256, max(bad) // 256, min(b % 256 for b in bad), max(b % 256 for b in bad), png))
    print("mamecheck %s: %d places, %d wrong, %d pixels" % (arg.machine, len(shots), wrong, pixels))
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
