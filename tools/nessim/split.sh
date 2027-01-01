#!/bin/sh
# split.sh MAP -- the code whose writes to the PPU's scroll and address come
# while it draws, and are meant to: the timed loop (the LOOP segment) and
# MMC3's interrupts (irq_in to loop_out: the sky's slide). For nesrun's
# guard: NESRUN_SPLIT=$(tools/nessim/split.sh build/nes/f1.map).
awk '
$1 == "LOOP" && NF >= 4 { lo = $2; hi = $3 }
{ for (i = 1; i < NF; i++) {
      if ($i == "irq_in" && $(i + 1) ~ /^[0-9A-F]+$/) a = $(i + 1)
      if ($i == "loop_out" && $(i + 1) ~ /^[0-9A-F]+$/) b = $(i + 1) } }
END { printf "%s-%s,%s-%s\n", substr(lo, 3), substr(hi, 3), substr(a, 3), substr(b, 3) }' "$1"
