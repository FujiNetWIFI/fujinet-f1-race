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
        IFNDEF  PAL
        inc     MFRAME
        ELSE
        ldx     MFRAME          ; (kept under 80: fives are looked for in it)
        inx
        cpx     #80
        bcc     WO1
        ldx     #0
WO1:    stx     MFRAME
        ENDIF
        IFNDEF  LINKED
        bit     SHAPE           ; (a rig's: it stays where it is put)
        bpl     OV5
        jmp     WKDONE
OV5:    bvc     OV6
        jmp     OV7
        ENDIF
OV6:    jsr     STICK
        lda     PHASE           ; (off the line: no lamps)
        beq     OVGO
        lda     NF
        lsr     a
        bcs     OVGO
        lda     GREEN           ; the lamps' count, a thirtieth a step; gone:
        beq     OVG1            ;   off we go
        cmp     #$FF
        beq     OVG2
        lda     MFRAME
        lsr     a
        bcc     OVG2
        dec     GREEN
OVG2:   jmp     OV2A
OVG1:   lda     PLACE           ; (the lamps are to be wiped: five)
        and     #$0F
        ora     #$50
        sta     PLACE
        inc     NF              ; (NF_GO; GREEN is the link's from here: rlink.inc)
OVGO:
        IFDEF   RIGAUTO
        jsr     HANDS
        ENDIF
        jsr     CARSTEP
        lda     MFRAME          ; the other car's back; the things beside the road: by turns
        lsr     a
        bcc     OVT1
        jsr     TOUCH
        jmp     OVT2
OVT1:   jsr     HITS
OVT2:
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
OV2A:   lda     OSPD            ; the other car goes on at its speed: a 64th of it,
        sta     XL              ;   so 256ths of a slice are a quarter of that
        lda     #0
        lsr     XL
        ror     a
        lsr     XL
        ror     a
        clc
        adc     OFRLO
        sta     OFRLO
        lda     OFRAC
        adc     XL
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
WKDONE:
        IFDEF   PAL             ; fifty frames, sixty steps: every fifth does two
        lda     NF
        and     #NF_ACT         ; (a race has no other use for it)
        bne     WD2
        lda     MFRAME
        sec
WD1:    sbc     #5
        bcs     WD1
        cmp     #-5&255
        bne     WD3
        lda     NF
        ora     #NF_ACT
        sta     NF
        jmp     OV6
WD2:    eor     NF
        sta     NF
WD3:
        ENDIF
        lda     #BKWIN          ; then the window, a letter of the words, and the boot bank's frame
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

        IFDEF   RIGAUTO
; HANDS -- a rig's: to the road's middle, a little to the inside of a bend;
; the brakes by the bend three slices on; the gears by the speed
HANDS:  ldx     EPOS
        lda     WIN+4,x
        and     #$0F
        sec
        sbc     #7
        bpl     HA1
        eor     #$FF
        adc     #1
HA1:    tay
        lda     CSPEED+1
        ldx     #IN_GAS
        cmp     HAMOST,y
        bcc     HA2
        ldx     #IN_BRAKE
HA2:    stx     INFLG
        ldx     CGEAR
        cmp     HAUP,x
        bcc     HA3
        lda     #IN_UP
        bne     HA4
HA3:    cmp     HADOWN,x
        bcs     HA5
        lda     #IN_DOWN
HA4:    ora     INFLG
        sta     INFLG
HA5:    ldy     #0
        lda     CLAT+1
        bmi     HA6
        cmp     #4
        bcc     HA7
        ldy     #-32
        cmp     #14
        bcs     HA7
        ldy     #-10
        bne     HA7
HA6:    cmp     #-4&255
        bcs     HA7
        ldy     #32
        cmp     #-14&255
        bcc     HA7
        ldy     #10
HA7:    sty     INSTR
        rts
HAMOST: DB      47,44,39,33,28,24,21,19
HAUP:   DB      13,24,36,255
HADOWN: DB      0,11,22,33
        ENDIF

; TOUCH -- into the back of the other car: under its speed, and aside
TOUCH:  lda     CWRECK
        bne     TU9
        lda     PHASE           ; (qualifying: no car touches another)
        beq     TU0
        cmp     #4              ; (PH_LIGHTS)
        bcc     TU9
TU0:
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
        lda     OSPD            ; its speed's top byte; slower than ours?
        lsr     a
        lsr     a
        sta     XL
        cmp     CSPEED+1
        bcs     TU9
        lsr     a               ; an eighth under it, then
        lsr     a
        lsr     a
        sta     XH
        sec
        lda     XL
        sbc     XH
        sta     CSPEED+1
        lda     #0
        sta     CSPEED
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
