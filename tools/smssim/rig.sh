#!/usr/bin/env bash
# rig.sh -- the Master System client live: a private f1d, FujiNet-PC (the rs232
# build: the cartridge's bus over BoIP) and FujiNet Go SMS's core
# (tools/smssim/smsrun, in real time), all in a network namespace of their
# own (unshare -rn), so nothing reaches a real server. (The 7800's
# tools/a78sim/rig.sh.)
#
#   tools/smssim/rig.sh SCENARIO OUTDIR
#
# Uses r2r/sms/f1.sms as built (a playable build: no TEST=1) and
# r2r/sms/f1.map. Starts f1d on 9918, a copy of fujinet-pc-rs232 (BoIP
# 9989, web 8019) with the lobby's appkeys seeded: name NAME (default SMS),
# server tcp://127.0.0.1:9918/?table=TABLE (default dev1; ROOM= overrides,
# ROOM= empty: none, so the title and the name). SMSRUN_MODEL=smspal: a 50 Hz console. (
# dendy): a 50 Hz console. EXTRA: a command run in the namespace first, in
# the background (a proxy in front of the server: tools/rigs; other
# clients: f1bot). RIG= another rig directory for a second rig at once
# (give it its own OUTDIR). ALIAS=host: that name is this rig's own machine
# in the namespace (an image built for a server there is tried against the
# rig's, and can reach no other).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCEN=$(realpath "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-sms}")
NAME=${NAME-SMS}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9918/?table=$TABLE}
ROM=${ROM:-$HERE/r2r/sms/f1.sms}
MAP=${MAP:-$HERE/r2r/sms/f1.map}
FNPC_DIST=${FNPC_DIST:-$HOME/Workspace/fujinet-pc-rs232/build/dist}
mkdir -p "$RIG" "$OUT"
( cd "$HERE/server" && go build -o "$RIG/f1d" ./cmd/f1d && go build -o "$RIG/f1bot" ./cmd/f1bot )
[ -x "$HERE/tools/smssim/smsrun" ] || "$HERE/tools/smssim/build.sh"

rm -rf "$RIG/fn"; mkdir -p "$RIG/fn/SD/FujiNet"
cp -a "$FNPC_DIST/fujinet" "$FNPC_DIST/run-fujinet" "$FNPC_DIST/data" "$RIG/fn/"
python3 - "$FNPC_DIST/fnconfig.ini" "$RIG/fn/fnconfig.ini" <<'PY'
import re, sys
out, sec = [], ""
for line in open(sys.argv[1]).read().splitlines():
    line = line.rstrip("\r")
    m = re.match(r"\[(.*)\]", line)
    if m:
        sec = m.group(1)
    if sec in ("GoogleDrive", "S3", "OneDrive"):
        continue
    if sec == "General" and line.startswith("configenabled="):
        line = "configenabled=0"
    if sec == "BOIP" and line.startswith("port="):
        line = "port=9989"
    if sec == "BOIP" and line.startswith("enabled="):
        line = "enabled=1"
    out.append(line)
open(sys.argv[2], "w").write("\n".join(out) + "\n")
PY
[ -n "$NAME" ] && printf '%s' "$NAME" > "$RIG/fn/SD/FujiNet/00010100.key"
[ -n "$ROOM" ] && printf '%s' "$ROOM" > "$RIG/fn/SD/FujiNet/00010116.key"

export RIG OUT HERE SCEN ROM MAP EXTRA=${EXTRA:-} TAIL=${TAIL:-60} ALIAS=${ALIAS:-}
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
    ( cd "$RIG/fn" && exec setsid ./run-fujinet -u http://127.0.0.1:8019 -c fnconfig.ini -s SD ) \
        > "$OUT/fn.log" 2>&1 &
    fn=$!
    pids=
    trap "kill -- -$fn $srv \$pids 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9918 " && break; sleep 0.25; done
    for i in $(seq 40); do ss -ltn | grep -q ":9989 " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then setsid bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & pids="$pids -$!"; fi
    sleep 1
    SMSRUN_BOIP=127.0.0.1:9989 SMSRUN_THROTTLE=1 "$HERE/tools/smssim/smsrun" "$ROM" "$MAP" "$SCEN" "$OUT" 2>&1 | tail -"$TAIL"
'
