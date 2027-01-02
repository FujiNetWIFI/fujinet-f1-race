# machine.sh -- which of the three programs a rig runs, and MAME's machine for
# it (sourced; RIG is a folder it may use):
#   VER=cga    F1.EXE on an IBM PC, 4.77 MHz, with a CGA
#   VER=jr     F1JR.EXE on a PCjr of 128K (RAM=640K: with more). The newer
#              MAME's PCjr does not boot: ~/Workspace/mame/mamed (0.263),
#              through a folder of links. FUJINET.SYS on its port 2, 9600
#   VER=tandy  F1JR.EXE on a Tandy 1000 SX, 7.16 MHz (the same MAME)
#   VER=vga    F1VGA.EXE (the default) on the PC with an 8-bit VGA
VER=${VER:-vga}
MACHINE=ibm5150
MAMEDIR=${MAME:-$HOME/Workspace/mame}
RAMOPT=
case "$VER" in
cga) GAME=F1; MAMEARGS="-isa4 ''" ;;
vga) GAME=F1VGA; MAMEARGS="-isa1 vga -isa4 ''" ;;
jr|tandy)
     GAME=F1JR; MAMEARGS=; MACHINE=ibmpcjr
     if [ $VER = jr ]; then BAUD=${BAUD:-9600}; PORT=${PORT:-2}; else MACHINE=t1000sx; fi
     if [ -z "${MAME:-}" ]; then
         mkdir -p "$RIG/mamed"
         ln -sfn "$HOME/Workspace/mame/mamed" "$RIG/mamed/mame"
         ln -sfn "$HOME/Workspace/mame/roms" "$RIG/mamed/roms"
         MAMEDIR=$RIG/mamed
         [ $VER = tandy ] || RAMOPT=-ramsize
     fi ;;
*)   echo "VER=cga, jr, tandy or vga" >&2; exit 2 ;;
esac
RAM=${RAM:-128K}
BAUD=${BAUD:-115200}
PORT=${PORT:-1}
MAMEARGS="$MAMEARGS ${MAMEX:-}"
game=$(echo "$GAME" | tr A-Z a-z)
