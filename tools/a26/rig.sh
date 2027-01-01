#!/usr/bin/env bash
# rig.sh OUTDIR TOKEN... -- the Atari 2600 client live: Stella (the FujiNet
# Go 2600 desktop's core) with its FujiNet in the same process, against a
# private f1d, in a network namespace of their own: nothing of it can reach
# a real server. The tokens are vprobe's (rN: N frames at the television's
# rate; KFN: the button held). Uses build/a26-live/spike.bin (LINKED=1
# OUT=build/a26-live tools/a26/spike.sh). EXTRA: run in the namespace
# first. NAME, ROOM: what the Lobby would have left on the FujiNet (a name, a
# tcp://host:port/?table=room). ALIAS=host: that name is this rig's machine. LAG=INIT,STEP,JOB: the cartridge takes the real one's time, in 6507
# cycles (tools/a26sim/mklag.py; the likely one: LAG=3500,260,40); LAGTXN=MS
# a transaction, LAGOPEN=MS more to open the connection. KEEP=1: the last run's name and room. RT: the FujiNet's runtime (libfujinet.so, data, fnconfig.ini).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$(realpath -m "$1"); shift
RT=${RT:-$HOME/Workspace/fujinet-golf-atari2600/build/st-rt/rt}
ROM=${ROM:-$HERE/build/a26-live/spike.bin}
mkdir -p "$OUT"
( cd "$HERE/server" && go build -o "$OUT/f1d" ./cmd/f1d )
FN=$(mktemp -d "$OUT/fn.XXXXXX")
ln -s "$RT/data" "$FN/data"; ln -s "$RT/libfujinet.so" "$FN/libfujinet.so"; cp "$RT/fnconfig.ini" "$FN/"
mkdir -p "$FN/SD/FujiNet"
# (the name and the room kept by the last run: KEEP=1 leaves them)
[ -n "${KEEP:-}" ] || rm -f "$OUT"/data/fujinet/SD/FujiNet/000101{00,16}.key
K=$OUT/data/fujinet/SD/FujiNet; mkdir -p "$K"
[ -n "${NAME:-}" ] && printf '%s' "$NAME" > "$K/00010100.key"
[ -n "${ROOM:-}" ] && printf '%s' "$ROOM" > "$K/00010116.key"
PROBE=$HERE/tools/a26sim/vprobe
if [ -n "${LAG:-}${LAGTXN:-}${LAGOPEN:-}" ]; then
    PROBE=$PROBE-lag
    IFS=, read -r FNLAG_INIT FNLAG_STEP FNLAG_JOB <<< "${LAG:-0,0,0}"
    export FNLAG_INIT FNLAG_STEP FNLAG_JOB FNLAG_TXN=${LAGTXN:-0} FNLAG_OPEN=${LAGOPEN:-0}
    [ -x "$PROBE" ] || LAG=1 "$HERE/tools/a26sim/build.sh" >/dev/null
fi
export ALIAS=${ALIAS:-} PROBE HERE OUT ROM FN EXTRA=${EXTRA:-}
exec unshare -rn ${ALIAS:+-m} bash -c '
    ip link set lo up
    if [ -n "$ALIAS" ]; then printf "127.0.0.1 localhost %s\n" "$ALIAS" > "$OUT/hosts"; mount --bind "$OUT/hosts" /etc/hosts; fi
    "$OUT/f1d" -stream :9918 > "$OUT/server.log" 2>&1 & srv=$!
    extra=
    trap "kill \$srv \$extra 2>/dev/null; true" EXIT
    for i in $(seq 40); do ss -ltn | grep -q ":9918 " && break; sleep 0.25; done
    if [ -n "$EXTRA" ]; then bash -c "$EXTRA" > "$OUT/extra.log" 2>&1 & extra=$!; fi
    SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy FUJINET_LIB_DIR="$FN" timeout "${SECS:-90}" \
        "$PROBE" "$OUT" "$ROM" "$FN/libfujinet.so" "$FN" -- "$@" > "$OUT/probe.txt" 2>&1
' rig "$@"
