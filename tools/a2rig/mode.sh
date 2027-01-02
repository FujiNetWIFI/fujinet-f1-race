# mode.sh -- sourced by this folder's gates: which Apple II (MODE) and which
# build. MODE: d (a //e, double hi-res, a Mockingboard), h (it, hi-res), n
# (a //e with no Mockingboard, double hi-res), 2 (a II+ with none, hi-res).
# The build is the rigs' (tools/a2rig/auto.sh: hands for the car).
MODE=${MODE:-d}
AUTO=$HERE/build/a2auto
export DISK=${DISK:-$AUTO/f1.po} RIG=${RIG:-$HERE/build/rig-a2$MODE${TAG:-}}
case $MODE in
d|n) export LBL=${LBL:-$AUTO/d.lbl} ;;
*)   export LBL=${LBL:-$AUTO/h.lbl} ;;
esac
case $MODE in
n) export NOMOCK=1 ;;
2) export NOMOCK=1 NODISK2=1 A2MACHINE="Apple ][+" ;;
esac
boot() {        # the disk started: to the first screen
    case $MODE in
    2) echo "wait 120"; for k in 80 82 35 55 13; do echo "key $k"; done ;;
    h) echo "wait 150"; for k in $(seq 15); do echo "key 72"; echo "wait 27"; done ;;
    esac
    echo "wait 1000"
}
tap() { printf 'key %s\nwait %s\n' "$1" "${2:-24}"; }
