; hwgs.inc -- what the files shared with the Atari (car.s, others.s) need of
; this machine.
        .include "gs.inc"
.macro  SEG_RACE
        .segment "CODE"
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
