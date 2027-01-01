; stext.asm -- the two rows of words of the frames without a race.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
TP      EQU     XL              ; (two bytes)
TG      EQU     DL
        ORG     $1000
        lda     #TITLE&255
        ldx     #TITLE>>8
        ldy     #12
        jsr     ROW
        ldy     MSGS
        lda     MSGLO,y
        ldx     MSGHI,y
        ldy     #13
        jsr     ROW
        lda     #BKNET          ; (MENT is ENTEXT still)
        jmp     MGOTO
DSTART:
MSGS    EQU     ROWX+25         ; (snet.asm's)
; ROW -- row Y of the words: the twenty letters at X, A in its middle
ROW:    sty     FNRSEL+FH_TROW
        sta     TP
        stx     TP+1
        jsr     PAD8
        ldy     #0
RO1:    lda     (TP),y
        sta     FNRSEL+FH_TCHR
        iny
        cpy     #20
        bne     RO1
        jsr     PAD8
        lda     FNBTXG
        sta     TG
        lda     #$0E
        sta     FNRSEL+FH_TEND
RO2:    lda     FNBTXG
        eor     TG
        bpl     RO2
        rts
PAD8:   ldx     #8
        lda     #' '
PA1:    sta     FNRSEL+FH_TCHR
        dex
        bne     PA1
        rts
MSGLO:  DB      M0&255,M1&255,M2&255,M3&255,M4&255,M5&255
MSGHI:  DB      M0>>8,M1>>8,M2>>8,M3>>8,M4>>8,M5>>8
TITLE:  DB      "  FUJINET F1 RACER  "
M0:     DB      "     CONNECTING     "
M1:     DB      "     CONNECTING     "
M2:     DB      " THE SERVER IS GONE "
M3:     DB      "FETCHING THE CIRCUIT"
M4:     DB      "FIRE: START THE RACE"
M5:     DB      "WAITING FOR THE HOST"
        END
