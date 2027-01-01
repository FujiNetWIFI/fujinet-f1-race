;
; bank.s -- the 7800's SuperGame window ($8000-$BFFF): a store anywhere in
; it picks the bank, and this is the only code that stores there
; (tools/atari7800/mkrom.py checks). Every bank begins with the same 42
; pages, which MARIA reads (the road's strips, the pictures): so a switch
; at any moment shows nothing. The rest is the bank's own, reached through
; the wrappers tools/atari7800/far.txt lists.
;
; far_call: a wrapper's (`jsr far_call`, then the bank and the function's
; address less one): the caller's bank kept on the stack, the function's
; put in, the function gone to with the fastcall argument (A, X), the
; caller's bank back, the result (A, X) returned to the wrapper's caller.
; Y is not kept. No interrupt switches banks or runs in the window.
;
        .export far_call, far_bank, bank_set
        .exportzp far_a

        .include "hw78.inc"

        .segment "ZEROPAGE"
far_a:  .res 1          ; a far call's fastcall argument, then its result
far_p:  .res 2          ; a wrapper's three bytes

        .data
far_bank: .byte 0       ; the bank that is in

        .code
; bank A in the window
bank_set:
        sta     far_bank
        sta     BANKSEL
        rts

far_call:
        sta     far_a
        pla                     ; where the wrapper's three bytes are (less one)
        sta     far_p
        pla
        sta     far_p+1
        lda     far_bank        ; the bank to come back to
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
        sta     far_bank
        sta     BANKSEL
        lda     far_a
        rts
back:   sta     far_a
        pla
        sta     far_bank
        sta     BANKSEL
        lda     far_a
        rts                     ; (to the wrapper's caller)
