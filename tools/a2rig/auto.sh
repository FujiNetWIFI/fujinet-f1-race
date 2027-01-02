#!/usr/bin/env bash
# auto.sh -- the rigs' builds of the Apple II's disk: RIG_AUTO's, with hands
# for the car, to build/a2auto (f1.po, h.lbl, d.lbl, g.lbl), and the test build's
# (r2r/apple2-test); then the one that ships again, in r2r/apple2.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd); cd "$HERE"
mkdir -p build/a2auto
run() { make "$@" > build/a2auto/build.log 2>&1 || { grep -i "error\|overfl" build/a2auto/build.log | head; exit 1; }; }
run apple2 TEST=1 XFLAGS=-DRIG_AUTO
run apple2 XFLAGS=-DRIG_AUTO
cp r2r/apple2/f1.po build/a2auto/; cp build/apple2/h/f1.lbl build/a2auto/h.lbl; cp build/apple2/d/f1.lbl build/a2auto/d.lbl; cp build/apple2gs/f1.lbl build/a2auto/g.lbl
run apple2
grep "left" build/a2auto/build.log
