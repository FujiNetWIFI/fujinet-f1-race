#!/usr/bin/env python3
"""a78sim.py -- the 7800 client in MAME (~/Workspace/mame-a7800, its FujiNet
cartridge), driven by a scenario: a command a line (FujiNet Golf's).

    a78sim.py CART.a78 GAME.map SCENARIO OUTDIR

    wait N                      N frames of the console
    until SYMBOL VALUE [N]      till the byte at SYMBOL is VALUE (N frames at most: 3600)
    over SYMBOL VALUE [N]       ...is VALUE or more
    untilne SYMBOL VALUE [N]    ...is not VALUE
    frames                      how many frames the console has shown
    pad KEYS                    held from now on: u d l r, 1 2 (the buttons), P (PAUSE),
                                R (RESET), S (SELECT), - (none)
    tap KEYS                    ...for six frames
    poke SYMBOL VALUE           (a symbol may have +N after it)
    peek SYMBOL [N]
    snap NAME                   OUTDIR/NAME.png
    trace FILE SYMBOL...        from now on, a line a frame in OUTDIR/FILE: those bytes, in hex
    trace off
    pc                          where the processor is
    watch SYMBOL                the first twelve stores there, and where from
    dbg COMMAND                 a command for MAME's debugger (A78SIM_DEBUG=1; OUT is OUTDIR)
    guard                       how often a slot's list that was on the screen was written to
    dump FROM TO FILE           memory, the addresses in hex

FUJINET_TCP=host:port is a FujiNet's BoIP; A78SIM_THROTTLE=1 real time (a
live server's clock); A78SIM_SYSTEM=a7800p a PAL console; A78WAV=FILE the
sound (MAME's own file comes out silent with no window: take it with
A78SIM_GO=1, which also says how loud the run was). A78SIM_GO=1: FujiNet Go Atari 7800's own core (gorun.c) in place of
MAME (no trace, guard, watch or dbg). No window. Exits 2 when an `until`
ran out or the guard was hit.
"""
import glob
import os
import re
import shutil
import subprocess
import sys

MAME = os.environ.get("MAME", os.path.expanduser("~/Workspace/mame-a7800"))
ROMS = os.environ.get("ROMS", os.path.expanduser("~/Workspace/mame/roms"))
SECS = int(os.environ.get("A78SIM_SECONDS", "900"))

LUA = r"""
local out, steps = "OUTDIR", {
STEPS}
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local shot = manager.machine.video
local num, left, tries, frames = 1, 0, 0, 0
local bad, bad_at = 0, ""
local tracef, traced = nil, {}
local names = { u = "P1 Up", d = "P1 Down", l = "P1 Left", r = "P1 Right", ["1"] = "P1 Button 1", ["2"] = "P1 Button 2",
    P = "Pause", R = "Reset", S = "Select" }
local held = {}
local function pad(keys)
    for _, field in ipairs(held) do field:clear_value() end
    held = {}
    for key in keys:gmatch("[^-]") do
        for _, port in pairs(manager.machine.ioport.ports) do
            for name, field in pairs(port.fields) do
                if name == names[key] then field:set_value(1) held[#held + 1] = field end
            end
        end
    end
end
local function take(name)
    shot:snapshot()
    local file = io.open(out .. "/shots.txt", "a") file:write(name .. "\n") file:close()
end
-- The slots' lists: 192 bytes a slot, three sets 64 apart (58 slots from
-- $4000), then the clouds' (thirty bytes a slot, three sets ten apart). The
-- set that the list of lists last given to MARIA names ($22, $24, $26) is on
-- the screen, or about to be: nothing writes to it while the race is on.
local shown = -1
_G.dpp = mem:install_write_tap(0x2C, 0x2C, "dpp", function(addr, data)
    if data == 0x22 then shown = 0 elseif data == 0x24 then shown = 1 elseif data == 0x26 then shown = 2 else shown = -1 end
end)
_G.guard = mem:install_write_tap(0x4000, 0x6C51, "guard", function(addr)
    local set
    if addr < 0x6B80 then set = ((addr - 0x4000) % 192) // 64 else set = ((addr - 0x6B80) % 30) // 10 end
    if shown >= 0 and set == shown then
        bad = bad + 1
        if bad == 1 then bad_at = string.format("first %04X, frame %d", addr, frames) end
    end
end)
_G.keep = emu.add_machine_frame_notifier(function()
    frames = frames + 1
    if tracef then
        local row = {}
        for idx, addr in ipairs(traced) do row[idx] = string.format("%02x", mem:read_u8(addr)) end
        tracef:write(table.concat(row, ",") .. "\n")
    end
    while true do
        local step = steps[num]
        if left > 0 then left = left - 1 return end
        if step == nil then
            if tracef then tracef:close() end
            manager.machine:exit() return
        end
        local what = step[1]
        if what == "wait" then left = step[2]
        elseif what == "until" or what == "over" or what == "untilne" then
            local val = mem:read_u8(step[2])
            if what == "untilne" and val ~= step[3] or what ~= "untilne" and val == step[3] or what == "over" and val > step[3] then tries = 0
            elseif tries == step[4] then print("SAID ran out: " .. step[5] .. " is " .. val) tries = 0
            else tries = tries + 1 return end
        elseif what == "pad" then pad(step[2])
        elseif what == "poke" then mem:write_u8(step[2], step[3])
        elseif what == "peek" then
            local text = {}
            for idx = 0, step[3] - 1 do text[#text + 1] = string.format("%02X", mem:read_u8(step[2] + idx)) end
            print("SAID " .. step[4] .. " " .. table.concat(text, " "))
        elseif what == "watch" then
            local at, seen = step[2], 0
            _G["w" .. at] = mem:install_write_tap(at, at, "w" .. at, function(addr, data)
                local pc = manager.machine.devices[":maincpu"].state["PC"].value
                if pc >= 0x8000 then seen = seen + 1 end    -- (not the console's own start-up)
                if pc >= 0x8000 and seen <= 12 then
                    print(string.format("SAID write %04X = %02X from %04X, frame %d", addr, data, pc, frames))
                end
            end)
        elseif what == "dbg" then manager.machine.debugger:command(step[2])
        elseif what == "frames" then print("SAID frames " .. frames)
        elseif what == "pc" then
            local cpu = manager.machine.devices[":maincpu"]
            print(string.format("SAID pc %04X sp %02X a %02X", cpu.state["PC"].value, cpu.state["SP"].value & 255, cpu.state["A"].value))
        elseif what == "snap" then take(step[2]) num = num + 1 return
        elseif what == "trace" then
            if tracef then tracef:close() tracef = nil end
            if step[2] ~= "off" then tracef = io.open(out .. "/" .. step[2], "w") traced = step[3] end
        elseif what == "guard" then print("SAID guard: " .. bad .. " stores into lists on show " .. bad_at)
        elseif what == "dump" then
            local file = io.open(out .. "/" .. step[4], "wb")
            for addr = step[2], step[3] do file:write(string.char(mem:read_u8(addr))) end
            file:close()
        end
        num = num + 1
    end
end)
"""


GODESK = os.environ.get("GODESK", os.path.expanduser("~/Workspace/fujinet-go-atari7800-desktop"))


def desktop(cart, out, steps):
    """the steps on FujiNet Go Atari 7800's own core (gorun.c): no trace, guard, watch or dbg"""
    from PIL import Image
    here = os.path.dirname(os.path.abspath(__file__))
    lib = GODESK + "/build-gnome/mame/fngo"
    if not os.path.exists(here + "/gorun78") or os.path.getmtime(here + "/gorun78") < os.path.getmtime(here + "/gorun.c"):
        subprocess.run(["cc", "-O2", "-Wall", "-o", here + "/gorun78", here + "/gorun.c", "-I", GODESK + "/third_party/mame/src/fngo",
                        "-L", lib, "-lmame_fngo", "-lm", "-Wl,-rpath," + lib], check=True)
    lines = []
    for step in steps:
        word = re.findall(r'"([^"]*)"|(-?\d+)', step)
        nums = [num for _, num in word if num]
        text = [txt for txt, num in word if not num]
        if text[0] in ("wait", "until", "over", "untilne", "pad", "poke", "peek", "snap", "frames"):
            lines.append("%s %s %s" % (text[0], " ".join((nums + ["0"] * 3)[:3]), " ".join(text[1:])))
    with open(out + "/steps.txt", "w") as file:
        file.write("\n".join(lines) + "\n")
    shutil.rmtree(out + "/raw", ignore_errors=True)
    os.makedirs(out + "/raw")
    os.makedirs(out + "/data", exist_ok=True)
    os.makedirs(out + "/film", exist_ok=True)
    port = os.environ.get("FUJINET_TCP", "127.0.0.1:1").split(":")[1]
    res = subprocess.run([here + "/gorun78", os.environ.get("A78SIM_SYSTEM", "a7800"), cart if cart == "-" else os.path.abspath(cart), port,
                          out + "/data", out + "/steps.txt", out], capture_output=True, text=True, timeout=SECS + 60)
    said = [line[5:] for line in res.stdout.splitlines() if line.startswith("SAID ")]
    print("\n".join(said))
    shots = sorted(glob.glob(out + "/raw/*.xrgb"))
    names = open(out + "/shots.txt").read().split() if os.path.exists(out + "/shots.txt") else []
    for name, shot in zip(names, shots):
        data = open(shot, "rb").read()
        size = int.from_bytes(data[:4], "little"), int.from_bytes(data[4:8], "little")
        Image.frombytes("RGB", size, data[8:], "raw", "BGRX").save("%s/%s.png" % (out, name), compress_level=1)
    shutil.rmtree(out + "/raw", ignore_errors=True)
    if res.returncode:
        print("gorun78: %d\n%s" % (res.returncode, res.stderr[-600:]))
        sys.exit(1)
    if any("ran out" in line for line in said):
        sys.exit(2)


def main():
    cart, mapfile, scenario, out = sys.argv[1:5]
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    if os.path.exists(out + "/shots.txt"):
        os.remove(out + "/shots.txt")
    text = open(mapfile).read().split("Exports list by name:")[1].split("Exports list by value:")[0]
    syms = {name: int(addr, 16) for name, addr in re.findall(r"(\S+)\s+([0-9A-F]{6})\s+\S+", text)}

    def sym(name):
        name, _, more = name.partition("+")
        if re.fullmatch(r"\$[0-9A-Fa-f]+", name):
            return int(name[1:], 16) + int(more or "0", 0)
        return syms["_" + name if "_" + name in syms else name] + int(more or "0", 0)

    steps = []
    for line in open(scenario):
        word = line.split("#")[0].split()
        if not word:
            continue
        what = word[0]
        if what == "wait":
            steps.append('{"wait", %d}' % int(word[1]))
        elif what in ("until", "over", "untilne"):
            steps.append('{"%s", %d, %d, %d, "%s"}' % (what, sym(word[1]), int(word[2], 0), int((word + ["3600"])[3]), " ".join(word)))
        elif what == "pad":
            steps.append('{"pad", "%s"}' % word[1])
        elif what == "tap":
            steps += ['{"pad", "%s"}' % word[1], '{"wait", 6}', '{"pad", "-"}', '{"wait", 2}']
        elif what == "poke":
            steps.append('{"poke", %d, %d}' % (sym(word[1]), int(word[2], 0) & 255))
        elif what == "peek":
            steps.append('{"peek", %d, %d, "%s"}' % (sym(word[1]), int((word + ["1"])[2]), word[1]))
        elif what == "snap":
            steps.append('{"snap", "%s"}' % word[1])
        elif what == "trace":
            steps.append('{"trace", "%s", {%s}}' % (word[1], ", ".join(str(sym(w)) for w in word[2:])))
        elif what == "watch":
            steps.append('{"watch", %d}' % sym(word[1]))
        elif what == "dbg":
            steps.append('{"dbg", [[%s]]}' % line.split(None, 1)[1].strip().replace("OUT", out))
        elif what in ("guard", "pc", "frames"):
            steps.append('{"%s"}' % what)
        elif what == "dump":
            steps.append('{"dump", %d, %d, "%s"}' % (int(word[1], 16), int(word[2], 16), word[3]))
        else:
            sys.exit("what is " + line)
    if os.environ.get("A78SIM_GO"):
        return desktop(cart, out, steps)
    lua = LUA.replace("OUTDIR", out).replace("STEPS", ",\n".join(steps))
    with open(out + "/run.lua", "w") as file:
        file.write(lua)
    raw = out + "/raw"
    shutil.rmtree(raw, ignore_errors=True)
    system = os.environ.get("A78SIM_SYSTEM", "a7800")
    cmd = ["./a7800", system, "-rompath", ROMS, "-cartslot", "fujinet", "-video", "none",
           "-joystickprovider", "none", "-snapshot_directory", raw, "-snapview", "native", "-cfg_directory", out + "/cfg",
           "-nvram_directory", out + "/cfg", "-autoboot_delay", "0", "-autoboot_script", out + "/run.lua", "-skip_gameinfo",
           "-seconds_to_run", str(SECS)]
    if cart != "-":
        cmd += ["-cart", os.path.abspath(cart)]
    if not os.environ.get("A78SIM_THROTTLE"):
        cmd.append("-nothrottle")
    if os.environ.get("A78SIM_DEBUG"):     # (for `dbg`: MAME's debugger, with no window, let go at once)
        with open(out + "/go.dbg", "w") as file:
            file.write("go\n")
        cmd += ["-debug", "-debugger", "none", "-debugscript", out + "/go.dbg"]
    if os.environ.get("A78WAV"):        # (with no sound module MAME writes a silent file: SDL's dummy driver takes it)
        cmd += ["-wavwrite", os.path.abspath(os.environ["A78WAV"])]
    else:
        cmd += ["-sound", "none"]
    env = dict(os.environ, SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy")
    env.pop("WAYLAND_DISPLAY", None)
    env.setdefault("FUJINET_TCP", "127.0.0.1:1")
    res = subprocess.run(cmd, cwd=MAME, capture_output=True, text=True, timeout=SECS * 2 + 60, env=env)
    said = [line[5:] for line in res.stdout.splitlines() if line.startswith("SAID ")]
    errors = [line for line in (res.stdout + res.stderr).splitlines() if "LUA ERROR" in line or "rror" in line and "lua" in line.lower()]
    print("\n".join(said + errors[:3]))
    names = open(out + "/shots.txt").read().split() if os.path.exists(out + "/shots.txt") else []
    shots = sorted(glob.glob(raw + "/**/*.png", recursive=True))
    for name, shot in zip(names, shots):
        os.replace(shot, "%s/%s.png" % (out, name))
    shutil.rmtree(raw, ignore_errors=True)
    if res.returncode or errors or len(names) != len(shots):
        print("a78sim: MAME %d, %d pictures of %d\n%s" % (res.returncode, len(shots), len(names), (res.stdout + res.stderr)[-900:]))
        sys.exit(1)
    if any("ran out" in line or line.startswith("guard:") and not line.startswith("guard: 0 ") for line in said):
        sys.exit(2)


if __name__ == "__main__":
    main()
