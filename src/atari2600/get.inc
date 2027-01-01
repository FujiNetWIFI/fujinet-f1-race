; get.inc -- a frame that came, byte by byte, the zeros put back: GBEGIN at
; its start, GET the next (snet.asm's cells; A, and Y is lost).
GCNT    EQU     ROWX+20         ; to the next zero,
GPOS    EQU     ROWX+21         ;   the next byte
GLEN    EQU     ROWX+23         ; the payload, bytes
GET:    jsr     POLL
        dec     GCNT
        beq     GE1
        ldy     GPOS
        inc     GPOS
        lda     FNRPLY,y
        rts
GE1:    ldy     GPOS            ; (a count: a zero stood there)
        inc     GPOS
        lda     FNRPLY,y
        sta     GCNT
        lda     #0
        rts
