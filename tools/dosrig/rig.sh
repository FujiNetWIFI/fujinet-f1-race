#!/usr/bin/env bash
# rig.sh -- the MS-DOS client live: a private f1d, a fujinet-pc (the RS232
# build) on BoIP, and MAME's IBM PC with a VGA and FUJINET.SYS on its serial
# port, its null modem a socket to that FujiNet (tools/dossim/dossim.py),
# all in a network namespace of their own (unshare -rn). FujiNet Golf's.
#
#   tools/dosrig/rig.sh SCENARIO OUTDIR
#
# Uses build/msdos-auto's programs as built (make msdos AUTO=1; BDIR=
# another folder) and builds the server into RIG (RIG= another for a second
# rig at once). f1d is on 9918; a copy of fujinet-pc-rs232's dist (FNPC;
# never the live one) has the lobby's appkeys seeded: name NAME (DOS), room
# ROOM (tcp://127.0.0.1:9918/?table=TABLE, dev1; ROOM= empty: none). PROG
# names the program dossim watches and AUTOEXEC the line that starts it
# (default the program itself; AUTOEXEC=F1SEL: the disk's own way). BAUD
# (115200) is FUJINET.SYS's and the null modem's. The scenario is
# dossim.py's. EXTRA: a command run in the namespace first (tools/rigs'
# proxies). MAMEX: more MAME arguments (-isa5 sblaster1_0: a game port).
# ALIAS=name: this rig's machine answers to that name too. Never the
# production server or the lobby.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCEN=$(realpath "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-msdos}")
FNPC=${FNPC:-$HOME/Workspace/fujinet-pc-rs232/build/dist}
BOOT=${BOOT:-$HOME/Vintage/IBM 5160 PCXT/fn-dos21.img}
NAME=${NAME-DOS}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9918/?table=$TABLE}
BOIP=${BOIP:-1989}
B=$(realpath "${BDIR:-$HERE/build/msdos-auto}")
mkdir -p "$RIG" "$OUT"
MACHINE=${MACHINE:-ibm5150}
MAMEDIR=${MAME:-$HOME/Workspace/mame}
RAMOPT=
GAME=F1VGA
MAMEARGS="-isa1 vga -isa4 ''"
BAUD=${BAUD:-115200}
PORT=${PORT:-1}
MAMEARGS="$MAMEARGS ${MAMEX:-}"
PROG=${PROG:-$GAME}
prog=$(echo "$PROG" | tr A-Z a-z)
AUTOEXEC=${AUTOEXEC:-$PROG}
( cd "$HERE/server" && go build -o "$RIG/f1d" ./cmd/f1d )

# FujiNet: the binary and its data, a fresh SD with the appkeys, the config
# without the cloud sections, BoIP on our port
mkdir -p "$RIG/fn/SD/FujiNet"
rm -f "$RIG/fn/fujinet"         # (the last run's may still be ending: its file can't be written over)
cp "$FNPC/fujinet" "$RIG/fn/"
cp -a "$FNPC/data" "$RIG/fn/"
python3 - "$FNPC/fnconfig.ini" "$RIG/fn/fnconfig.ini" "$BOIP" "$BAUD" "$RIG/fn/SD/FujiNet" "$NAME" "$ROOM" <<'PY'
import os, re, sys
out, sec = [], ""
for line in open(sys.argv[1]).read().splitlines():
    m = re.match(r"\[(.*)\]", line)
    if m:
        sec = m.group(1)
    if sec in ("GoogleDrive", "S3", "OneDrive") or re.match(r"(Host|Mount)\d", sec):
        continue
    if sec == "General" and line.startswith("configenabled="):
        line = "configenabled=0"
    if sec == "BOIP" and line.startswith("host="):
        line = "host=127.0.0.1"
    if sec == "BOIP" and line.startswith("port="):
        line = "port=" + sys.argv[3]
    if sec == "Serial" and line.startswith("baud="):
        line = "baud=" + sys.argv[4]
    out.append(line)
open(sys.argv[2], "w").write("\n".join(out) + "\n")
# the lobby's appkeys (creator 1, app 1): key 0 the name, key 16h the room
keys = {"00010100.key": sys.argv[6], "00010116.key": sys.argv[7]}
for name, value in keys.items():
    path = os.path.join(sys.argv[5], name)
    if value:
        open(path, "w").write(value)
    elif os.path.exists(path):
        os.unlink(path)
PY

# the boot disk: FUJINET.SYS on the serial port at BAUD
cp "$BOOT" "$RIG/boot.img"
printf 'DEVICE=FUJINET.SYS FUJI_PORT=%s FUJI_BPS=%s\r\n' "$PORT" "$BAUD" > "$RIG/config.sys"
mcopy -o -i "$RIG/boot.img" "$RIG/config.sys" ::CONFIG.SYS

export RIG OUT BAUD BOIP HERE SCEN B GAME PROG prog MAMEARGS MACHINE MAMEDIR RAMOPT AUTOEXEC
export EXTRA=${EXTRA:-} SECONDS_MAX=${SECONDS_MAX:-600} ALIAS=${ALIAS:-}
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
    ( cd "$RIG/fn" && exec ./fujinet > "$OUT/fujinet.log" 2>&1 ) &
    fn=$!
    others=
    trap "kill $srv $fn \$others 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9918 " && ss -ltn | grep -q ":$BOIP " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & others="$!"; fi
    if [ -n "$RAMOPT" ]; then export DOSSIM_RAMOPT=$RAMOPT DOSSIM_RAM=128K; fi
    MAME="$MAMEDIR" DOSSIM_MACHINE=$MACHINE DOSSIM_BOOT="$RIG/boot.img" DOSSIM_FUJINET=127.0.0.1:$BOIP \
    DOSSIM_BAUD=$BAUD DOSSIM_PROG=$PROG DOSSIM_AUTOEXEC="$AUTOEXEC" DOSSIM_MAMEARGS="$MAMEARGS" \
    DOSSIM_SECONDS=$SECONDS_MAX \
    DOSSIM_FILES="$B/f1sel.com" \
        python3 "$HERE/tools/dossim/dossim.py" "$B/$prog.exe" "$B/$prog.map" "$SCEN" "$OUT"
'
