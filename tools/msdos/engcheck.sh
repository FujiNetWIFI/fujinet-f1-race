#!/usr/bin/env bash
# engcheck.sh -- a screen's engine held to its model (server/cmd/vgacheck):
# M=vga (or none), cga or jr.
#
#   engcheck.sh pc       every byte of the screen: engdos.exe in DOSBox, by sums
#                        (N=7: ...and where that picture of a CGA's or a PCjr's is another)
#                        (TIGHT=1: as on a machine with no memory to spare)
#   engcheck.sh time [W] how long a picture takes on an XT with an 8-bit VGA
#                        (86Box, cycle-exact); W=xt, 86 (an 8 MHz 8086)
#   engcheck.sh prof [W] where it spends its time, by function
set -euo pipefail
cd "$(dirname "$0")/../.."
M=${M:-vga}; B=build/msdos; W=$B/eng-$M-${1:-pc}${TIGHT:+-tight}${2:+-$2}; mkdir -p $W
go build -C server -o ../$B/vgacheck ./cmd/vgacheck
defoogi make -s -f tools/msdos/build.mk engdos
case ${1:-pc} in
pc)
    $B/vgacheck -m $M -write $W/ORD.BIN -drive ${DRIVE:-300} ${N:+-dump $N} > /dev/null
    cp $B/eng$M.exe $W/ENGDOS.EXE; rm -f $W/SUM.BIN $W/BAND.BIN $W/DONE.TXT
    printf '[dosbox]\nmachine=%s\n[cpu]\ncycles=max\n' $(case $M in vga) echo vgaonly ;; cga) echo cga ;; jr) echo ${JR:-tandy} ;; esac) > $W/dosbox.conf
    SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout ${SECS:-60} dosbox -noconsole -conf $W/dosbox.conf \
        -c "mount c $W" -c "c:" -c "ENGDOS ${N:-0} ${TIGHT:+N}" -c "exit" > $W/dosbox.log 2>&1 || { echo "engcheck: DOSBox ended with $? (124: not done in SECS=${SECS:-60})"; exit 1; }
    $B/vgacheck -m $M -write $W/ORD.BIN -sums $W/SUM.BIN -bands $W/BAND.BIN || { [ -z "${N:-}" ] || python3 tools/msdos/engcmp.py $W; exit 1; } ;;
time|prof)
    $B/vgacheck -m $M -time $([ $1 = prof ] && echo -prof || true) -drive ${DRIVE:-25} -write $W/ORD.BIN > /dev/null
    VM="$HOME/Vintage/IBM 5150 PC"
    SET="Machine|machine = ibmxt;Machine|mem_size = 256;Video|gfxcard = oti037c"
    [ "${2:-xt}" = 86 ] && SET="Machine|machine = pc2086;Machine|cpu_family = 8086;Machine|cpu_speed = 8000000;Machine|mem_size = 640;Video|gfxcard = internal;Input devices|keyboard_type =;Floppy and CD-ROM drives|fdd_01_type = 525_2dd"
    if [ $M != vga ]; then SET="Machine|machine = ibmxt;Machine|mem_size = 256;Video|gfxcard = cga"; fi
    if [ $M = jr ]; then VM="$HOME/Vintage/IBM 4860 PCjr"; SET="Machine|mem_size = 128"; fi     # (a stock PCjr)
    if [ $M = jr ] && [ "${2:-}" = tandy ]; then SET="Machine|machine = tandy1000sx;Machine|cpu_family = 8088;Machine|cpu_speed = 7159092;Machine|mem_size = 384;Video|gfxcard = internal"; fi
    tools/msdos/box86.sh $W "$VM" "$SET" $B/eng$M.exe $W/ORD.BIN
    if [ $1 = prof ]; then
        mcopy -o -n -i $W/boot.img ::PROF.BIN $W/PROF.BIN
        python3 tools/msdos/prof.py $W/PROF.BIN $B/eng$M.map
    else
        $B/vgacheck -m $M -times $W/SUM.BIN
    fi ;;
esac
