; sstub.asm -- a bank with nothing in it.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        lda     #ENCOLD
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
DSTART:
        END
