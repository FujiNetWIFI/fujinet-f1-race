; poll.inc -- the frames go on while a bank is at work (no race is on):
; POLL is to be come to every 300 cycles at least. When the part of the
; frame that is running is nearly over the screens' bank takes it from there
; (sscr.asm PFRAME), and this one goes on where it was. BKSELF: this bank.
; All registers kept.
PMIN    EQU     6
POLL:   sta     SAVA
        bit     TIMINT
        bmi     PO1
        lda     INTIM
        cmp     #PMIN
        bcc     PO1
        cmp     #$F0            ; (a black picture's is $ED; run out, $FB at the least)
        bcs     PO0
        lda     SAVA
        rts
PO0:    lda     #1              ; (run out between the two looks, and its latch taken)
        sta     TIM1T
PO1:    stx     SAVX
        sty     SAVY
        tsx
        stx     SAVS
        lda     #BKSELF
        sta     RESB
        lda     #ENPOLL
        sta     MENT
        lda     #BKSCR
        jmp     MGOTO
PRESUME: ldx    SAVS
        txs
        ldx     SAVX
        ldy     SAVY
        lda     SAVA
        rts
; LANDED -- the blit that was sent when FNBGEN was Y has been done
LANDED: jsr     POLL
        cpy     FNBGEN
        beq     LANDED
        rts
