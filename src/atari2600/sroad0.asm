; sroad0.asm -- the spike: a bank of the road's rows (tools/a26/mkroad.py).
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        jmp     $1000           ; (never entered here)
        INCLUDE "road0.inc"
        INCLUDE "rtab0.inc"
DSTART:
        END
