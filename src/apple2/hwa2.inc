; hwa2.inc -- what the files shared with the Atari and the IIgs (car.s,
; others.s, run.s) need of this machine.
TRACK   = $B800                 ; the circuit, a byte a slice (a2.inc has the same)
        .import _hudrow, _hud_new
HUD     = _hudrow
.macro  SEG_RACE
        .segment "LC"
.endmacro
.macro  SEG_RACERO
        .segment "RODATA"
.endmacro
.macro  FARX    name
        .export name
.endmacro
.macro  FARI    name
        .import name
.endmacro
