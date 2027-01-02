#!/usr/bin/env bash
# test.sh SCRIPT OUT -- the Apple IIgs's test build on the rig's chip, no
# FujiNet (tools/gssim/gsrig.c has the script's commands; @name[+n] in it is
# an address by its name). MEM: bytes of expansion memory; ROM: a ROM file;
# DISK, LBL: another build's.
set -e
cd "$(dirname "$0")/../.."
mkdir -p "$2"
DISK=${DISK:-r2r/apple2gs-test/f1.po}
ROM=${ROM:-$PWD/build/gssim/rom1}
[ -x build/gssim/GSplus ] || make -s -C tools/gssim gsrig
[ -s "$ROM" ] || unzip -p "${MAMEROMS:-$HOME/Workspace/mame/roms}/apple2gs.zip" apple2gsr1/342-0077-b > "$ROM"
printf 'g_cfg_rom_path = %s\ns7d1 = %s\n' "$ROM" "$PWD/$DISK" > "$2/config.txt"
python3 - "$1" "${LBL:-build/apple2gs-test/f1.lbl}" > "$2/script.txt" <<'PY'
import re, sys
at = {n: int(a, 16) for a, n in re.findall(r"al (\w+) \.(\S+)", open(sys.argv[2]).read())}
def addr(m):
    n = m.group(1)
    return "0x%06x" % (at["_" + n if "_" + n in at else n] + int(m.group(2) or "0", 0))
print(re.sub(r"@(\w+)(?:\+(\w+))?", addr, open(sys.argv[1]).read()), end="")
PY
GSRIG_FN= GSRIG_SCRIPT="$2/script.txt" GSRIG_OUT="$2" GSRIG_FAST="${FAST:-1}" \
    timeout "${LIMIT:-300}" build/gssim/GSplus -config "$2/config.txt" -mem "${MEM:-0}" > "$2/log" 2>&1 || true
cat "$2/gsrig.out"
