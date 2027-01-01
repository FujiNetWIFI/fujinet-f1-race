;
; bank.s -- the NES's far calls: the program's own banks at $8000 (MMC3's
; R6), reached through the wrappers tools/nes/far.txt lists
; (tools/atari7800/mkfar.py writes them).
;
; far_call: a wrapper's (`jsr far_call`, then the bank and the function's
; address less one): the caller's bank kept on the stack, the function's
; put in, the function gone to with the fastcall argument (A, X), the
; caller's bank back, the result (A, X) returned to the wrapper's caller.
; Y is not kept. No interrupt changes R6.
;
        .export far_call
        .importzp _mmc3_sel, _r6_bank
        .include "tables.inc"
        .include "nes.inc"

        .segment "ZEROPAGE"
far_a:  .res 1          ; a far call's fastcall argument, then its result
far_p:  .res 2          ; a wrapper's three bytes

        .segment "CODE"
far_call:
        sta     far_a
        pla                     ; where the wrapper's three bytes are (less one)
        sta     far_p
        pla
        sta     far_p+1
        lda     _r6_bank        ; the bank to come back to
        pha
        lda     #>(back - 1)    ; the function comes back here
        pha
        lda     #<(back - 1)
        pha
        ldy     #3              ; ...and is gone to by an RTS
        lda     (far_p),y
        pha
        dey
        lda     (far_p),y
        pha
        dey
        lda     (far_p),y
        jsr     bank
        lda     far_a
        rts
back:   sta     far_a
        pla
        jsr     bank
        lda     far_a
        rts

; bank A at $8000 (X is kept)
bank:   sta     _r6_bank
        lda     #SEL_CHR | 6
        sta     _mmc3_sel
        sta     MMC3_SEL
        lda     _r6_bank
        sta     MMC3_DATA
        rts
