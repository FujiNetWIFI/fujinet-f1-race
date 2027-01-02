#!/usr/bin/env bash
# snd.sh -- what the PC sounds: the test build in MAME, its car held still
# and told it goes at three speeds, then with the wheel hard over, then off
# the road; recorded, and the engine's note measured against the table it is
# made from (gen/msdos/cartab.c). On the speaker, and on an AdLib;
# VER=jr: on the PCjr's own chip (an octave up).
#
#   tools/dosrig/snd.sh [OUTDIR]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd); cd "$HERE"
OUT=$(realpath -m "${1:-$HERE/build/snd-dos-${VER:-vga}}"); mkdir -p "$OUT"
RIG=$OUT; RAM=${RAM:-640K}
. tools/dosrig/machine.sh
B=build/msdos-test
export DOSSIM_NOFN=1 DOSSIM_SECONDS=400 DOSSIM_MACHINE=$MACHINE MAME="$MAMEDIR" DOSSIM_PROG=$GAME
[ -z "$RAMOPT" ] || export DOSSIM_RAMOPT=$RAMOPT DOSSIM_RAM=$RAM
cards="speaker adlib"; [ $GAME != F1JR ] || cards=psg
speed() { printf 'poke car_speed %d\npoke car_speed+1 %d\n' $(($1 & 255)) $(($1 >> 8)); }
{
    printf 'wait 30\npoke test_cmd 2\nwait 30\n'
    for v in 1500 2500 3300; do speed $v; printf 'wait 40\npeek car_speed 2\nwait 60\n'; done
    printf 'poke car_gear 3\n'; speed 10000; printf 'wait 40\npeek car_speed 2\nwait 60\n'
    printf 'poke car_wheel 40\nwait 40\npeek car_wheel 1\nwait 60\npoke car_wheel 0\npoke car_lat+1 90\nwait 40\npeek car_lat 2\nwait 60\n'
} > "$OUT/snd.txt"
for c in $cards; do
    a=$MAMEARGS; [ $c != adlib ] || a="$a -isa5 adlib"
    DOSWAV="$OUT/$c.wav" DOSSIM_MAMEARGS="$a" python3 tools/dossim/dossim.py $B/$game.exe $B/$game.map "$OUT/snd.txt" "$OUT/$c" > "$OUT/$c.log" 2>&1 &
done
wait
python3 - "$OUT" $cards <<'PY'
import re, sys
import numpy as np, wave
src = open("gen/msdos/cartab.c").read()
def tab(n):
    return [int(x, 0) for x in re.search(r"\b%s\[\d+\]\s*=\s*\{([^}]*)\}" % n, src).group(1).replace("\n", " ").split(",") if x.strip()]
div, rise, fmn = tab("eng_div"), tab("eng_rise"), tab("eng_fm")
fail = 0
for card in sys.argv[2:]:
    w = wave.open("%s/%s.wav" % (sys.argv[1], card)); rate = w.getframerate()
    x = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels()).astype(float).sum(1)
    marks = [float(f) for f in re.findall(r"PEEK .* at ([\d.]+)", open("%s/%s.log" % (sys.argv[1], card)).read())]
    print("%s: %d marks, loudest %d" % (card, len(marks), abs(x).max()))
    fail |= len(marks) != 6
    for i, f in enumerate(marks):
        at = int(f * rate); s = x[at:at + int(.7 * rate)]; s = s - s.mean()
        sp = abs(np.fft.rfft(s * np.hanning(len(s)))); fr = np.fft.rfftfreq(len(s), 1 / rate)
        tops = [fr[k] for k in sorted(np.argsort(sp)[::-1][:400], key=lambda k: -sp[k])]
        seen = []
        for t in tops:
            if t > 20 and all(abs(t - u) > 6 for u in seen): seen.append(t)
        line = "  %-14s rms %5.0f  peaks %s" % (("1500", "2500", "3300", "10000 in 4th", "wheel over", "on the grass")[i], s.std(), " ".join("%.0f" % t for t in seen[:5]))
        if i < 4:
            p = min((1500, 2500, 3300, 10000)[i] * rise[0 if i < 3 else 3] >> 16, 100)
            want = 1193182 / div[p] if card == "speaker" else 3579545 / 32 / (div[p] * 3 >> 6) if card == "psg" else (fmn[p] & 1023) * 49716 / 2 ** (20 - (fmn[p] >> 10 & 7))
            ok = any(abs(t - want) < want * .03 for t in seen[:6]); fail |= not ok
            line += "   (wanted %.0f: %s)" % (want, "there" if ok else "NOT THERE")
        fail |= s.std() < 20
        print(line)
sys.exit(int(fail))
PY
