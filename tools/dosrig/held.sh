#!/usr/bin/env bash
# held.sh -- a direction held on a list: how fast it goes. The machine goes
# into dev1 as its host, down to LAPS (3) and holds right until it says 20:
# seventeen steps, each an act the server answers; then left, to 1, where it ends.
# With MAME's own keyboard (the program's INT 9), not the rig's hook.
#
#   tools/dosrig/held.sh [OUTDIR]      (EXTRA, ROOM, RIG: as rig.sh's)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
. "$HERE/tools/dosrig/lib.sh"
OUT=$(realpath -m "${1:-$HERE/build/held-dos-${VER:-vga}}")
mkdir -p "$OUT"
{
    boot; room; tap d
    say "poke inp_hook 0" "wait 10"
    for way in 6:20 4:1; do
        to=${way#*:}
        say "peek frame_count 2" "khold KP ${way%:*}" "until room 6 $to 1800" "peek frame_count 2" khold "wait 40" "snap to$to"
    done
} > "$OUT/held.txt"
SECONDS_MAX=${SECONDS_MAX:-300} "$HERE/tools/dosrig/rig.sh" "$OUT/held.txt" "$OUT" > "$OUT/rig.log" 2>&1 || true
grep -E "TIMEOUT|UNTIL|NOKEY" "$OUT/rig.log" && exit 1
python3 - "$OUT/rig.log" <<'PY'
import re, sys
v = [int(b + a, 16) for a, b in re.findall(r"PEEK frame_count (\w\w) (\w\w)", open(sys.argv[1]).read())]
slow = 0
for what, steps, n in ("right", 17, v[1] - v[0]), ("left", 19, v[3] - v[2]):
    n &= 0xFFFF
    print("%d steps with %s held: %.1f s, %.1f a second" % (steps, what, n / 60, steps * 60 / n))
    slow |= steps * 60 / n < 5
sys.exit(slow)
PY
