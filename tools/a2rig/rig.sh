#!/usr/bin/env bash
# rig.sh -- the Apple II client live: a private f1d and a2rig (AppleWin's core
# with FujiNet in the same process), in a network namespace of their own
# (unshare -rn), so nothing reaches a real server. (FujiNet Golf's.)
#
#   tools/a2rig/rig.sh SCRIPT OUTDIR
#
# Uses DISK (r2r/apple2/f1.po) in FujiNet's first drive; the lobby's appkeys
# are seeded: NAME (A2), ROOM (tcp://127.0.0.1:9918/?table=TABLE, dev1; ROOM=
# empty: none). LBL: a program's names, for @name[+n] in the script.
# A2MACHINE="Apple ][+" NODISK2=1: that machine, not the enhanced //e; the
# script types PR#7. NOMOCK=1: no Mockingboard. FAST=1: flat out (never for
# play). EXTRA: a command run in the namespace first, in the background
# (tools/rigs' proxies, f1bot). ALIAS=host: that name is this rig's own
# machine. RIG= another rig directory for a second rig at once.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT=$(realpath "$1")
OUT=$(realpath -m "$2")
RIG=$(realpath -m "${RIG:-$HERE/build/rig-apple2}")
FNOUT=${FNOUT:-$HOME/Workspace/fujinet-go-apple2-desktop/tools/fujinet/work/out}
DISK=${DISK:-$HERE/r2r/apple2/f1.po}
LBL=${LBL:-/dev/null}
NAME=${NAME-A2}
TABLE=${TABLE:-dev1}
ROOM=${ROOM-tcp://127.0.0.1:9918/?table=$TABLE}
A2RIG=$HERE/tools/a2rig/a2rig
mkdir -p "$RIG" "$OUT"
make -s -C "$HERE/tools/a2rig" a2rig
( cd "$HERE/server" && go build -o "$RIG/f1d" ./cmd/f1d && go build -o "$RIG/f1bot" ./cmd/f1bot )
python3 - "$SCRIPT" "$LBL" > "$OUT/script.txt" <<'PY'
import re, sys
at = {n: int(a, 16) for a, n in re.findall(r"al (\w+) \.(\S+)", open(sys.argv[2]).read())}
def addr(m):
    n = m.group(1)
    return "0x%x" % (at["_" + n if "_" + n in at else n] + int(m.group(2) or "0", 0))
print(re.sub(r"@(\w+)(?:\+(\w+))?", addr, open(sys.argv[1]).read()), end="")
PY

# FujiNet's root: the desktop's runtime tree, booting our disk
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

export RIG OUT A2RIG FNOUT EXTRA FAST NOMOCK ALIAS A2MACHINE NODISK2
exec unshare -rn ${ALIAS:+-m} bash -c '
    ip link set lo up
    if [ -n "${ALIAS:-}" ]; then
        printf "127.0.0.1 localhost %s\n" "$ALIAS" > "$RIG/hosts"
        printf "hosts: files\n" > "$RIG/nsswitch.conf"
        mount --bind "$RIG/hosts" /etc/hosts
        mount --bind "$RIG/nsswitch.conf" /etc/nsswitch.conf
    fi
    "$RIG/f1d" -stream :9918 > "$OUT/server.log" 2>&1 &
    srv=$!
    bots=
    trap "kill $srv \$bots 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9918 " && break; sleep 0.25; done
    if [ -n "${EXTRA:-}" ]; then bash -c "$EXTRA" > "$RIG/extra.log" 2>&1 & bots="$bots $!"; fi
    "$A2RIG" ${FAST:+-fast} -fn "$FNOUT/libfujinet.so" "$RIG/fn" "$OUT/script.txt" "$OUT" \
        > "$OUT/a2rig.log" 2>&1 || true
    echo "a2rig exit $?" >> "$OUT/a2rig.log"
    grep -v "^$" "$OUT/a2rig.log" | tail -${TAIL:-40}
'
