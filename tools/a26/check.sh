#!/usr/bin/env bash
# check.sh [N] [CIRCUIT] -- the picture at N places of the lap (240) in
# Stella, held to the server's model, every clock. Four parts at once.
# (CIRCUIT: the one the image was built with, spike.sh's.)
set -uo pipefail
cd "$(dirname "$0")/../.."
( cd server && go build -o ../build/a26-spike/vcscheck ./cmd/vcscheck ) || exit 1
n=$(( (${1:-240} + 3) / 4 )) c=${2:-0}
for p in 1 2 3 4; do
    D=build/a26-spike/chk$p; rm -rf "$D"; mkdir -p "$D"
    ( build/a26-spike/vcscheck -script "$D" -n "$n" -seed "$p" -track "$c"
      LINES=262 timeout 150 tools/a26sim/vprobe "$D" build/a26-spike/spike.bin -- $(cat "$D/scenes.txt") > "$D/log" 2>&1
      build/a26-spike/vcscheck -shots "$D" -track "$c" | tail -n 4 ) &
done
wait
