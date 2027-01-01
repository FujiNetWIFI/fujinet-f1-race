#!/usr/bin/env bash
# check.sh [N] -- the spike's road and what stands on it, N scenes of it
# (120) in Stella, held to the server's model, every clock; every frame 262
# lines.
set -euo pipefail
cd "$(dirname "$0")/../.."
D=build/a26-spike/chk
rm -rf "$D"; mkdir -p "$D"
( cd server && go build -o ../build/a26-spike/vcscheck ./cmd/vcscheck )
build/a26-spike/vcscheck -script "$D" -n "${1:-120}"
LINES=262 timeout 120 tools/a26sim/vprobe "$D" build/a26-spike/spike.bin -- $(cat "$D/scenes.txt") > "$D/log" 2>&1 || true
tail -n 1 "$D/log"
build/a26-spike/vcscheck -shots "$D"
