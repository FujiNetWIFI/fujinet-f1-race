; sproj.asm -- in the sky's lines, once the sums are done: where on the
; screen the other car and the thing beside the road are, and which of
; their pictures. From the boot bank's frame, and back to it.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        IFDEF   LINKED
        INCLUDE "lvars.inc"
        ENDIF
        ORG     $1000
        jmp     PJ
DSTART:
PJ:     lda     MENT
        cmp     #ENPTRS
        beq     PTRS
        IFDEF   LINKED
        cmp     #ENRESUME
        bcs     PJL
        ENDIF
        lda     MFRAME          ; one of the two a frame; the other is as it was
        lsr     a
        bcs     PJA
        jsr     PROJ0
        jmp     PJB
PJA:    jsr     PROJ1
PJB:    lda     #ENSKY
PJC:    sta     MENT
        lda     #BKBOOT
        jmp     MGOTO

        IFDEF   LINKED
PJL:    beq     PJR
        cmp     #ENPIECE
        bne     PJT
        jmp     CPIECE
PJT:    jmp     CTBEG
PJR:    jmp     PRESUME
        ENDIF

; PTRS -- the kernel's pointers, and how wide the two are drawn: their bytes
; by the row each stands on (where OX0, OX1 are 0, none)
PTRS:   lda     #$19
        sta     C0P+1
        lda     #$1A
        sta     P1P+1
        sta     C1P+1
        ldx     #NOCAR
        ldy     #NOLIV
        lda     OX0
        beq     PT2
        ldx     OROW0
        ldy     CSIZE,x
        lda     CNUS,y
        sta     NUSIZ0
        txa
        asl     a
        sta     MTMP
        sec
        lda     CARB,y
        sbc     MTMP
        tax
        ldy     OSEAT
        lda     LIVB,y
        sec
        sbc     MTMP
        tay
PT2:    stx     P0P
        sty     C0P
        lda     #$18
        sta     P0P+1
        lda     OX1
        bne     PT3
        lda     #NOTHG
        sta     P1P
        lda     TCOL
        sec
        sbc     #30
        sta     C1P
        jmp     PT9
PT3:    jsr     THX
        ldy     OROW1
        lda     TSIZE,y
        tay
        lda     TNUS,y
        sta     NUSIZ1
        lda     OROW1
        asl     a
        sta     MTMP
        sty     P1P
        lda     THWIN+2,x
        and     #15
        clc
        adc     P1P
        tay
        sec
        lda     TPIC,y
        sbc     MTMP
        sta     P1P
        lda     THWIN+2,x
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        tay
        sec
        lda     TCOL,y
        sbc     MTMP
        sta     C1P
PT9:    lda     #ENSKY3
        jmp     PJC

; ACROSS -- the clock (XL, DH over it) of a thing ELAT-like A across on row
; X, the road's middle there XL, XH: middle + across * half the road / 64
ACROSS: sta     DL              ; (its sign)
        bpl     AC1
        eor     #$FF
        clc
        adc     #1
AC1:    sta     DH
        ldy     HX,x
        sty     MTMP
        lda     #0
        ldy     #8
        lsr     DH
AC2:    bcc     AC3
        clc
        adc     MTMP
AC3:    ror     a
        ror     DH
        dey
        bne     AC2
        bit     DL
        bmi     AC4
        tay
        clc
        lda     DH
        adc     XL
        sta     XL
        tya
        adc     XH
        jmp     AC5
AC4:    sta     MTMP
        sec
        lda     XL
        sbc     DH
        sta     XL
        lda     XH
        sbc     MTMP
AC5:    ldy     #0              ; to clocks: over 64
        cmp     #$80
        bcc     AC6
        dey
AC6:    sty     DH
        asl     XL
        rol     a
        rol     DH
        asl     XL
        rol     a
        rol     DH
        sta     XL
        rts
; PROJ0 -- the other car: its picture, its colour, where it is set down
PROJ0:  ldx     OROW0
        beq     NONE0
        lda     MID0
        sta     XL
        lda     MID0+1
        sta     XH
        lda     OLAT
        jsr     ACROSS
        ldx     OROW0
        ldy     CSIZE,x
        sec
        lda     XL
        sbc     CHALF,y
        tax
        lda     DH
        sbc     #0
        bne     NONE0           ; (off the screen)
        txa
        beq     NONE0
        cmp     CMOST,y
        bcs     NONE0
        sta     OX0
        lda     CNUS,y
        cmp     #$20
        beq     PJ1
        dec     OX0             ; (a doubled player is drawn a clock right)
        bne     PJ1
        lda     #160            ; (clock 0, and not none)
        sta     OX0
PJ1:    rts
NONE0:  lda     #0
        sta     OX0
        rts
; THX -- X = the place of the thing that is shown
THX:    clc
        lda     HR
        adc     TOFF
        and     #3
        asl     a
        asl     a
        tax
        rts
; PROJ1 -- the thing beside the road
PROJ1:  ldx     OROW1
        beq     NONE1
        lda     MID0
        sta     XL
        lda     MID0+1
        sta     XH
        jsr     THX
        lda     THWIN+3,x
        ldx     OROW1
        cmp     #0              ; (ACROSS looks at its sign)
        jsr     ACROSS
        ldx     OROW1
        ldy     TSIZE,x
        sec
        lda     XL
        sbc     THALF,y
        tax
        lda     DH
        sbc     #0
        bne     NONE1
        txa
        beq     NONE1
        cmp     TMOST,y
        bcs     NONE1
        sta     OX1
        lda     TNUS,y
        cmp     #$20
        beq     PJ2
        dec     OX1
        bne     PJ2
        lda     #160
        sta     OX1
PJ2:    rts
NONE1:  lda     #0
        sta     OX1
        rts
THALF:  DB      2,4,8
TNUS:   DB      $20,$20,$25
TMOST:  DB      160,160,152
        INCLUDE "art.inc"
        IFDEF   LINKED
        INCLUDE "scirc.inc"
        ENDIF
        END
