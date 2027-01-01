; swin.asm -- in the overscan: what is due of the circuit's window and, on the
; line, of the link: one of them a frame, for the cartridge does one thing
; at a time; the words' letter waits if it was the cartridge's blit.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        ORG     $1000
        IFDEF   LINKED
        lda     #0
        sta     WBLT
SW1:    ldx     NSTATE          ; the ticks the next step takes, and the way home
        ldy     #0
        cpx     #$10
        bcc     SW2
        cpx     #NS_DEAD
        beq     SW2
        txa
        and     #$0F
        tay
        iny
SW2:    bit     TIMINT
        bmi     WNT
        lda     MFRAME          ; (more than one of them, in a frame whose letter
        and     WBLT            ;   comes before its sound: that much is left)
        lsr     a
        lda     INTIM
        bcc     SW3
        IFDEF   PAL             ; (there the other frames have time for all of it)
        bcs     WNT
        ELSE
        sbc     #8
        bcc     WNT
        ENDIF
SW3:    cmp     WNEED,y
        bcc     WNT
        cmp     #$40            ; (run out between the two looks: this one took the
        bcs     WNL             ;   latch the frame waits for, so it is put back)
        jsr     RSTEP
        bcs     WN0             ; (the cartridge has something of ours to do)
        ldx     NSTATE          ; more of our own, if there is the time
        cpx     #$10
        bcc     SW4
        lda     WBLT            ; (bit 0: one is done)
        ora     #1
        sta     WBLT
        bne     SW1
SW4:    bit     WBLT
        bmi     WN0
        lda     #ENFRAME
        bne     WN1
WN0:    lda     #ENBUSY
        bne     WN1
WNL:    lda     #1
        sta     TIM1T
WNT:    lda     NSTATE          ; no time for it: a letter may still go, if nothing
        and     #$0F            ;   is out
        cmp     NSTATE
        bne     WNU
        cmp     #0
        bne     WN0
        bit     WBLT
        bmi     WN0
WNU:    lda     #ENFRAME
        bne     WN1
        ELSE
        bit     TIMINT          ; (a full frame: it can wait for the next, and so
        bmi     WN0             ;   can the letter)
        lda     INTIM
        cmp     #7
        bcc     WN0
        jsr     WINSTEP
        lda     #ENFRAME
        bcc     WN1
WN0:    lda     #ENBUSY
        ENDIF
WN1:    sta     MENT
        lda     #BKWORDS
        jmp     MGOTO
WNEED:  DB      10,10,11,9,10,11,8,8,9,10    ; (tools/a26/cost.sh: a step and the way home)
DSTART:
        INCLUDE "win.inc"
        IFDEF   LINKED
        INCLUDE "link.inc"
        INCLUDE "rlink.inc"
        ENDIF
        END
