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
OV6:    jsr     STICK
        jsr     CARSTEP
        jsr     TOUCH
        jsr     HITS
        ; the eye: 160 256ths of a slice behind the car
        lda     ESLICE
        sta     KLIM
        sec
        lda     CFRAC+1
        sbc     #160
        sta     EFRAC
        lda     CSLICE
        sbc     #0
        sta     ESLICE
        lda     CSLICE+1
        sbc     #0
        sta     ESLICE+1
        bcs     OV2
        lda     PSLEN           ; (the lap's last)
        sbc     #0              ; (the carry is clear: less one)
        sta     ESLICE
        lda     PSLEN+1
        sbc     #0
        sta     ESLICE+1
OV2:    lda     ESLICE          ; a slice on: so is the window
        cmp     KLIM
        beq     OV3
        ldx     EPOS
        inx
        txa
        and     #31
        sta     EPOS
        dec     WAHEAD
OV3:    lda     CLAT+1
        sta     ELAT
        clc                     ; (the other car goes round at 190 km/h)
        lda     OFRAC
        adc     #28
        sta     OFRAC
        bcc     OV7
        ldx     #OSLICE
        jsr     ONSL
        ; The other car's row, or the thing's: one a frame, and it is that
        ; one that is put on the screen again (sproj.asm)
OV7:    lda     MFRAME
        lsr     a
        bcs     OV12
        ldx     OROW0
        lda     OFRAC
        ldy     OSLICE+1
        sty     XL
        ldy     OSLICE
        jsr     FINDR
        cpx     #16
        bcc     OV9
        ldx     #0              ; (too near)
OV9:    stx     OROW0
        jmp     WKDONE
OV12:   clc                     ; the next thing's
        lda     HR
        adc     TOFF
        and     #3
        asl     a
        asl     a
        tax
        lda     THWIN+1,x
        sta     XL
        ldy     THWIN,x
        ldx     OROW1
        lda     #0
        jsr     FINDR
        cpx     #16
        bcc     OV10
        ldx     #0
        lda     WFLG            ; passed: the one after it, if that is fetched
        and     #7
        eor     #3
        cmp     TOFF            ; (three less those to come)
        beq     OV10
        bcc     OV10
        inc     TOFF
OV10:   stx     OROW1
WKDONE: lda     #BKWIN          ; then the window, a letter of the words, and the boot bank's frame
        jmp     MGOTO
; STICK -- what the stick and its button say: left and right steer, up is
; a gear down and down a gear up, a push each; the button brakes, and the
; throttle is on unless it does
STICK:  ldy     #0
        lda     SWCHA
        eor     #$FF
        sta     XL              ; R L D U in its high bits, 1 pressed
        and     #$C0
        beq     SK2
        ldy     #32
        bit     XL
        bmi     SK2
        ldy     #-32
SK2:    sty     INSTR
        ldy     #IN_GAS
        lda     INPT4
        bmi     SK3
        ldy     #IN_BRAKE
SK3:    sty     INFLG
        lda     INHELD
        eor     #$FF
        and     XL              ; (pressed now and not before)
        ldy     XL
        sty     INHELD
        tax
        and     #$20            ; down
        beq     SK4
        lda     INFLG
        ora     #IN_UP
        sta     INFLG
SK4:    txa
        and     #$10            ; up
        beq     SK5
        lda     INFLG
        ora     #IN_DOWN
        sta     INFLG
SK5:    rts

; TOUCH -- into the back of the other car: under its speed, and aside
TOUCH:  lda     CWRECK
        bne     TU9
        sec                     ; how far in front it is, 256ths of a slice
        lda     OFRAC
        sbc     CFRAC+1
        tax
        lda     OSLICE
        sbc     CSLICE
        bne     TU9             ; (a slice or more, or behind)
        lda     OSLICE+1
        sbc     CSLICE+1
        bne     TU9
        txa
        beq     TU9
        cmp     #154            ; a car is 0.6 of a slice long
        bcs     TU9
        sec
        lda     CLAT+1
        sbc     OLAT
        bvs     TU9
        tay
        bpl     TU1
        eor     #$FF
        adc     #0              ; (the carry is clear: less one is near enough)
TU1:    cmp     #22
        bcs     TU9
        lda     CSPEED+1
        cmp     #OTHERV>>8
        bcc     TU9
        lda     #(OTHERV-OTHERV/8)&255
        sta     CSPEED
        lda     #(OTHERV-OTHERV/8)>>8
        sta     CSPEED+1
        tya
        bmi     TU2
        lda     CLAT+1          ; to the right of it: three units further
        cmp     #124
        bpl     TU9
        clc
        adc     #3
        sta     CLAT+1
        rts
TU2:    lda     CLAT+1
        cmp     #-124&255
        bmi     TU9
        sec
        sbc     #3
        sta     CLAT+1
TU9:    rts
OTHERV  EQU     28*256

; HITS -- the things beside the road on the slice the car has come to: one a
; frame (it is four frames on a slice at the least)
HITS:   lda     TOFF            ; (the one shown is further on)
        beq     HT8
        lda     HR
        and     #3
        asl     a
        asl     a
        tax
        sec                     ; how far past it the car is
        lda     CSLICE
        sbc     THWIN,x
        tay
        lda     CSLICE+1
        sbc     THWIN+1,x
        bcs     HT1
        sta     DL              ; (before it, or over the line from it)
        tya
        adc     PSLEN
        tay
        lda     DL
        adc     PSLEN+1
HT1:    bne     HT8
        cpy     #64
        bcs     HT8
        tya
        bne     HT5             ; gone by
        lda     CWRECK
        bne     HT5
        sec                     ; within 12 units of it?
        lda     CLAT+1
        sbc     THWIN+3,x
        bvs     HT5
        clc
        adc     #12
        cmp     #25
        bcs     HT5
        lda     CSPEED          ; fast: a wreck; slow: a stop
        cmp     #1501&255
        lda     CSPEED+1
        sbc     #1501>>8
        bcc     HT3
        lda     #150
        sta     CWRECK
HT3:    lda     #0
        sta     CSPEED
        sta     CSPEED+1
HT5:    inc     HR              ; the next; and one more to be fetched
        dec     TOFF
        inc     WFLG
HT8:    rts

CARBEND MACRO                   ; the eye's slice's, or the next one's
        ldx     EPOS
        lda     CFRAC+1
        cmp     #160
        bcs     CBA
        inx
CBA:    lda     WIN,x
        and     #$0F
        ENDM
CARLAPC MACRO                   ; is CSLICE the lap's end?
        lda     CSLICE
        cmp     PSLEN
        bne     C_X
        lda     CSLICE+1
        cmp     PSLEN+1
        bne     C_X
        ENDM
        INCLUDE "car.inc"
; ONSL -- the slice at X on by one, round the lap
ONSL:   inc     0,x
        bne     ONS1
        inc     1,x
ONS1:   lda     0,x
        cmp     PSLEN
        lda     1,x
        sbc     PSLEN+1
        bcc     ONS2
        lda     #0
        sta     0,x
        sta     1,x
ONS2:   rts
; FINDR -- X = the row a thing stands on, its slice Y and XL, 256ths A: the
; nearest whose distance is as great; 0 too far, 16 too near. X = the row it
; was on: a thing moves a row or two at the most, and is looked for from there
FINDR:  sec
        sbc     EFRAC
        sta     DL
        tya
        sbc     ESLICE
        sta     DH
        lda     XL
        sbc     ESLICE+1
        bcs     FR1
        cmp     #$FF            ; (just behind the eye: gone by,
        bne     FR0
        ldy     DH
        cpy     #$FE
        bcc     FR0
        ldx     #16
        rts
FR0:    clc
        tay                     ;   else a lap on)
        lda     DH
        adc     PSLEN
        sta     DH
        tya
        adc     PSLEN+1
FR1:    bne     FR8
        lda     ZLO,x           ; as far as this row, or not?
        cmp     DL
        lda     ZHI,x
        sbc     DH
        bcc     FR3
FR2:    cpx     #16             ; yes: is the one nearer too?
        bcs     FR9
        lda     ZLO+1,x
        cmp     DL
        lda     ZHI+1,x
        sbc     DH
        bcc     FR9
        inx
        bne     FR2             ; (always)
FR3:    cpx     #0              ; no: the one further, if there is one
        beq     FR9
        dex
        beq     FR9
        lda     ZLO,x
        cmp     DL
        lda     ZHI,x
        sbc     DH
        bcc     FR3
        rts
FR8:    ldx     #0
FR9:    rts
        INCLUDE "zrows.inc"
        END
