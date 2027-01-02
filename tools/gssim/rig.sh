#!/usr/bin/env bash
# rig.sh -- the Apple IIgs client live: a private f1d and gsrig (GSplus's
# core with FujiNet in the same process), in a network namespace of their
# own (unshare -rn), so nothing reaches a real server.
#
#   tools/gssim/rig.sh SCRIPT OUTDIR
#
# Uses r2r/apple2gs/f1.po as built (DISK= another; LBL= its names), in
# FujiNet's first drive; the lobby's appkeys are seeded: NAME (GS), ROOM
# (tcp://127.0.0.1:9918/?table=TABLE, dev1; ROOM= empty: none, so the title
# and the name). ROMVER=1 (default) or 3; MEM: bytes of expansion memory
# (0: ROM 01's own 256K). The ROMs come from MAMEROMS/apple2gs.zip, into RIG
# alone. EXTRA: a command run in the namespace first, in the background
# (tools/rigs' proxies, f1bot). ALIAS=host: that name is this rig's own
# machine in the namespace. FAST=1: frames flat out (never for play).
# RIG= another rig directory for a second rig at once.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT=$(realpath "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-gs}")
FNOUT=${FNOUT:-$HOME/Workspace/fujinet-go-apple2-desktop/tools/fujinet/work/out}
MAMEROMS=${MAMEROMS:-$HOME/Workspace/mame/roms}
DISK=${DISK:-$HERE/r2r/apple2gs/f1.po}
LBL=${LBL:-$HERE/build/apple2gs/f1.lbl}
NAME=${NAME-GS}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9918/?table=$TABLE}
ROMVER=${ROMVER:-1}
MEM=${MEM:-0}
mkdir -p "$RIG" "$OUT"
[ -x "$HERE/build/gssim/GSplus" ] || make -s -C "$HERE/tools/gssim" gsrig
( cd "$HERE/server" && go build -o "$RIG/f1d" ./cmd/f1d && go build -o "$RIG/f1bot" ./cmd/f1bot )

if [ "$ROMVER" = 3 ]; then
    # (the second chip's halves are the other way round: its high address line)
    { unzip -p "$MAMEROMS/apple2gs.zip" 341-0728
      unzip -p "$MAMEROMS/apple2gs.zip" 341-0748 > "$RIG/half"
      tail -c 65536 "$RIG/half"; head -c 65536 "$RIG/half"; } > "$RIG/rom3"
else
    unzip -p "$MAMEROMS/apple2gs.zip" apple2gsr1/342-0077-b > "$RIG/rom1"
fi
python3 - "$SCRIPT" "$LBL" > "$OUT/script.txt" <<'PY'
import re, sys
at = {n: int(a, 16) for a, n in re.findall(r"al (\w+) \.(\S+)", open(sys.argv[2]).read())}
def addr(m):
    n = m.group(1)
    return "0x%06x" % (at["_" + n if "_" + n in at else n] + int(m.group(2) or "0", 0))
print(re.sub(r"@(\w+)(?:\+(\w+))?", addr, open(sys.argv[1]).read()), end="")
PY

rm -rf "${RIG:?}/fn"; mkdir -p "$RIG/fn/SD/FujiNet"
cp -a "$FNOUT/data" "$RIG/fn/"
python3 - "$FNOUT/fnconfig.ini" "$RIG/fn/fnconfig.ini" <<'PY'
import re, sys
out, sec = [], ""
for line in open(sys.argv[1]).read().splitlines():
    m = re.match(r"\[(.*)\]", line)
    if m:
        sec = m.group(1)
    if sec in ("GoogleDrive", "S3", "OneDrive"):
        continue
    if sec == "General" and line.startswith("configenabled="):
        line = "configenabled=0"
    if sec == "BOIP" and line.startswith("host="):
        line = "host=127.0.0.1"
    if sec == "BOIP" and line.startswith("port="):
        line = "port=1985"
    out.append(line)
out += ["", "[Mount1]", "hostslot=1", "path=/f1.po", "mode=r"]
open(sys.argv[2], "w").write("\n".join(out) + "\n")
PY
cp "$DISK" "$RIG/fn/SD/f1.po"
[ -n "$NAME" ] && printf '%s' "$NAME" > "$RIG/fn/SD/FujiNet/00010100.key"
[ -n "$ROOM" ] && printf '%s' "$ROOM" > "$RIG/fn/SD/FujiNet/00010116.key"
printf 'g_cfg_rom_path = %s\n' "$RIG/rom$ROMVER" > "$RIG/config.txt"

export GSRIG_FN="$FNOUT/libfujinet.so" GSRIG_ROOT="$RIG/fn" GSRIG_SCRIPT="$OUT/script.txt" \
       GSRIG_OUT="$OUT" GSRIG_FAST="${FAST:-}" RIG OUT MEM EXTRA=${EXTRA:-} HERE ALIAS=${ALIAS:-}
exec unshare -rn ${ALIAS:+-m} bash -c '
    ip link set lo up
    if [ -n "$ALIAS" ]; then
        printf "127.0.0.1 localhost %s\n" "$ALIAS" > "$RIG/hosts"
        printf "hosts: files\n" > "$RIG/nsswitch.conf"
        mount --bind "$RIG/hosts" /etc/hosts
        mount --bind "$RIG/nsswitch.conf" /etc/nsswitch.conf
    fi
    "$RIG/f1d" -stream :9918 > "$OUT/server.log" 2>&1 &
    srv=$!
    pids=
    trap "kill $srv \$pids 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9918 " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then setsid bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & pids="$pids -$!"; fi
    cd "$RIG"
    timeout ${LIMIT:-900} "$HERE/build/gssim/GSplus" -config "$RIG/config.txt" -mem "$MEM" > "$OUT/gsrig.log" 2>&1
    echo "gsrig exit $?" >> "$OUT/gsrig.log"
    tail -${TAIL:-60} "$OUT/gsrig.out"
'
