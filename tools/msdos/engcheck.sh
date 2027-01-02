#!/usr/bin/env bash
# engcheck.sh -- the VGA's engine held to its model (server/cmd/vgacheck):
#
#   engcheck.sh pc       every byte of the screen: engdos.exe in DOSBox, by sums
#   engcheck.sh time [W] how long a picture takes on an XT with an 8-bit VGA
#                        (86Box, cycle-exact); W=xt, 86 (an 8 MHz 8086)
#   engcheck.sh prof [W] where it spends its time, by function
set -euo pipefail
cd "$(dirname "$0")/../.."
B=build/msdos; W=$B/eng-${1:-pc}${2:+-$2}; mkdir -p $W
go build -C server -o ../$B/vgacheck ./cmd/vgacheck
defoogi make -s -f tools/msdos/build.mk engdos
case ${1:-pc} in
pc)
    $B/vgacheck -write $W/ORD.BIN -drive ${DRIVE:-300} > /dev/null
    cp $B/engdos.exe $W/ENGDOS.EXE; rm -f $W/SUM.BIN $W/BAND.BIN $W/DONE.TXT
    printf '[dosbox]\nmachine=vgaonly\n[cpu]\ncycles=max\n' > $W/dosbox.conf
    SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout ${SECS:-60} dosbox -noconsole -conf $W/dosbox.conf \
        -c "mount c $W" -c "c:" -c "ENGDOS" -c "exit" > $W/dosbox.log 2>&1
    $B/vgacheck -write $W/ORD.BIN -sums $W/SUM.BIN -bands $W/BAND.BIN ;;
time|prof)
    $B/vgacheck -time $([ $1 = prof ] && echo -prof || true) -drive ${DRIVE:-25} -write $W/ORD.BIN > /dev/null
    VM="$HOME/Vintage/IBM 5150 PC"
    SET="Machine|machine = ibmxt;Machine|mem_size = 256;Video|gfxcard = oti037c"
    [ "${2:-xt}" = 86 ] && SET="Machine|machine = pc2086;Machine|cpu_family = 8086;Machine|cpu_speed = 8000000;Machine|mem_size = 640;Video|gfxcard = internal;Input devices|keyboard_type =;Floppy and CD-ROM drives|fdd_01_type = 525_2dd"
    tools/msdos/box86.sh $W "$VM" "$SET" $B/engdos.exe $W/ORD.BIN
    if [ $1 = prof ]; then
        mcopy -o -n -i $W/boot.img ::PROF.BIN $W/PROF.BIN
        python3 tools/msdos/prof.py $W/PROF.BIN $B/engdos.map
    else
        $B/vgacheck -times $W/SUM.BIN
    fi ;;
esac
