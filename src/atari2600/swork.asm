; swork.asm -- the overscan's work: where the eye, the other car and the
; next thing beside the road are, and the rows they stand on. Entered from
; the boot bank once the picture is done, and back to it.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        jmp     WORK
DSTART:
WORK:
        inc     MFRAME
        bit     SHAPE           ; (a rig's: it stays where it is put)
        bpl     OV5
        jmp     WKDONE
OV5:    bvc     OV6
        jmp     OV7
OV6:    clc                     ; the spike drives itself: 60 m/s, wandering;
        lda     EFRAC
        adc     #32
        sta     EFRAC
        bcc     OV2
        ldx     #ESLICE
        jsr     ONSL
OV2:    clc                     ; the other car 53
        lda     OFRAC
        adc     #28
        sta     OFRAC
        bcc     OV8
        ldx     #OSLICE
        jsr     ONSL
OV8:    lda     MFRAME
        bpl     OV4
        eor     #$FF
OV4:    sec
        sbc     #64
        sta     ELAT
OV7:    ldx     #0              ; the other car's row
        lda     OFRAC
        ldy     OSLICE+1
        sty     XL
        ldy     OSLICE
        jsr     FINDR
        cpx     #16
        bcc     OV9
        ldx     #0              ; (too near)
OV9:    stx     OROW0
        lda     TI              ; the next thing's
        asl     a
        asl     a
        tax
        lda     THINGS+2,x      ; its picture and colour, and how far across
        sta     TKIND
        lda     THINGS+3,x
        sta     TLAT
        lda     THINGS+1,x
        sta     XL
        ldy     THINGS,x
        lda     #0
        jsr     FINDR
        cpx     #16
        bcc     OV10
        inc     TI              ; passed: the one after it, next time
        ldx     TI
        cpx     #NTHINGS
        bcc     OV11
        ldx     #0
        stx     TI
OV11:   ldx     #0
OV10:   stx     OROW1
WKDONE: lda     #ENFRAME
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
; ONSL -- the slice at X on by one, round the lap
ONSL:   inc     0,x
        bne     ONS1
        inc     1,x
ONS1:   lda     0,x
        cmp     #SLICES&255
        lda     1,x
        sbc     #SLICES>>8
        bcc     ONS2
        lda     #0
        sta     0,x
        sta     1,x
ONS2:   rts
; FINDR -- X = the row a thing stands on, its slice Y and XL, 256ths A: the
; nearest whose distance is as great; 0 too far, 16 too near
FINDR:  sec
        sbc     EFRAC
        sta     DL
        tya
        sbc     ESLICE
        sta     DH
        lda     XL
        sbc     ESLICE+1
        bcs     FR1
        tay                     ; (behind the eye: a lap on)
        lda     DH
        adc     #SLICES&255
        sta     DH
        tya
        adc     #SLICES>>8
FR1:    bne     FR8
        ldx     #16
FR2:    lda     ZLO,x
        cmp     DL
        lda     ZHI,x
        sbc     DH
        bcs     FR9
        dex
        bne     FR2
FR8:    ldx     #0
FR9:    rts
        INCLUDE "zrows.inc"
        INCLUDE "things.inc"
        END
