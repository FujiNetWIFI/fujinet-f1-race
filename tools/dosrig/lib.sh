# lib.sh -- what the PC's rigs' scripts say (sourced): dossim.py's lines
say() { printf '%s\n' "$@"; }
tap() { say "hold $1" "wait 8" "hold none" "wait ${2:-16}"; }       # u d l r
fire() { say press "wait ${1:-16}"; }
boot() { say "wait 60"; }
room() { fire 1; say "until trk_ok 0 1 3000" "wait 30"; }           # into the room: its circuit is here
