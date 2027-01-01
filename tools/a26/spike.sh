#!/usr/bin/env bash
# spike.sh -- the road kernel's spike: build/a26-spike/spike.bin (32K:
# fifteen 2K banks at $1000, then the fixed half). Macroassembler AS
# (~/asl), as FujiNet Golf's tools/a26/build.sh.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
AS=$HOME/asl/asl P2BIN=$HOME/asl/p2bin
OUT=build/a26-spike
SRC=src/atari2600
mkdir -p "$OUT"
( cd server && go run ./cmd/vcsgen "$ROOT/$OUT" )
python3 tools/a26/mkroad.py "$OUT"
assemble() {   # NAME
    ( cd "$SRC" && "$AS" -q -L -i . -i "$ROOT/$OUT" "$1.asm" )
    mv "$SRC/$1.p" "$OUT/$1.p"
    mv -f "$SRC/$1.lst" "$OUT/$1.lst"
}
assemble smtail
python3 tools/a26/mktail.py "$OUT/smtail.lst" KFIRST,KNEXT1,KNEXT2,KNEXT3,KNEXT4,KDONE,K36LE0,K36LE1 > "$OUT/tail.inc"
parts=()
for b in sboot sroad0 sroad1 sroad2 sroad3 sroad4 sinit swork stest sproj swords swin sstub; do
    assemble "$b"
    python3 tools/a26/checkbanks.py "$OUT/$b.lst" $((0x1800)) "$b"
    "$P2BIN" "$OUT/$b.p" "$OUT/$b.bin" -r '$1000-$17FF' -l 0 >/dev/null
done
parts=("$OUT/sboot.bin" "$OUT/sroad0.bin" "$OUT/sroad1.bin" "$OUT/sroad2.bin" "$OUT/sroad3.bin" "$OUT/sroad4.bin" "$OUT/sinit.bin" "$OUT/swork.bin" "$OUT/stest.bin" "$OUT/sproj.bin" "$OUT/swords.bin" "$OUT/swin.bin")
for n in $(seq 12 14); do parts+=("$OUT/sstub.bin"); done
"$P2BIN" "$OUT/smtail.p" "$OUT/smtail.bin" -r '$1800-$1FFF' -l 0 >/dev/null
cat "${parts[@]}" "$OUT/smtail.bin" > "$OUT/spike.bin"
size=$(stat -c%s "$OUT/spike.bin")
printf 'FUJI' | dd of="$OUT/spike.bin" bs=1 seek=$((size - 0x800 + 0x0710)) conv=notrunc status=none
echo "$OUT/spike.bin: $size bytes"
