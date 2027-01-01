; swin.asm -- in the overscan: what is due of the circuit's window, a blit a
; frame; the words' letter waits if there was one.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        bit     TIMINT          ; (a full frame: the window can wait for the next, and
        bmi     WN0             ;   so can the letter)
        lda     INTIM
        cmp     #WINT
        bcs     WN2
WN0:    lda     #ENBUSY
        bne     WN1
WN2:    jsr     WINSTEP
        lda     #ENBUSY
        bcs     WN1
        lda     #ENFRAME
WN1:    sta     MENT
        lda     #BKWORDS
        jmp     MGOTO
WINT    EQU     7               ; the ticks they take, and the way home
DSTART:
        INCLUDE "win.inc"
        END
