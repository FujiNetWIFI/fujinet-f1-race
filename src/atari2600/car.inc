; car.inc -- the car: server/internal/car's model, step for step
; (src/atari/car.s, in this assembler). A step is a sixtieth of a second.
; The bank that has it gives CARBEND (a macro: A = the bend where the car
; is, 0 to 14) and CARLAPC (to C_X if CSLICE is not the lap's length). XL, XH, KLIM, DL and DH are
; its scratch.
IN_GAS  EQU     1
IN_BRAKE EQU    2
IN_UP   EQU     4
IN_DOWN EQU     8

; v (the speed) -= A, and no lower than nothing
CLESS:   sta     XL
        sec
        lda     CSPEED
        sbc     XL
        sta     CSPEED
        lda     CSPEED+1
        sbc     #0
        sta     CSPEED+1
        bcs     CLX
        lda     #0
        sta     CSPEED
        sta     CSPEED+1
CLX:    rts

; CARSTEP -- a step
CARSTEP:
        ; the bend of the road where the car is
        CARBEND                 ; A = its bend, 0 to 14
        sec
        sbc     #7
        sta     CBEND
        ; the gears
        lda     INFLG
        and     #IN_UP
        beq     C_NU
        lda     CGEAR
        cmp     #3
        bcs     C_NU
        inc     CGEAR
        IFDEF   LINKED
        lda     #LT_GEAR
        ora     LTURN
        sta     LTURN
        ENDIF
C_NU:    lda     INFLG
        and     #IN_DOWN
        beq     C_ND
        lda     CGEAR
        beq     C_ND
        dec     CGEAR
        IFDEF   LINKED
        lda     #LT_GEAR
        ora     LTURN
        sta     LTURN
        ENDIF
C_ND:    ; the wheel: 3 a step toward the stick, 4 when that is back toward the middle
        ldx     #3
        lda     INSTR
        beq     C_FOUR
        bmi     C_WL
        lda     CWHEEL      ; the stick is right: back, if the wheel is not
        beq     C_FOUR
        bmi     C_FOUR
        bpl     C_RATE
C_WL:    lda     CWHEEL      ; the stick is left
        beq     C_RATE
        bmi     C_RATE
C_FOUR:  ldx     #4
C_RATE:  stx     XL
        lda     CWHEEL
        sec
        sbc     INSTR
        beq     C_HELD
        bmi     C_MORE
        lda     CWHEEL      ; over: down to it, no further
        sec
        sbc     XL
        sta     CWHEEL
        sec
        sbc     INSTR
        bpl     C_HELD
        bmi     C_AT
C_MORE:  lda     CWHEEL      ; under: up to it
        clc
        adc     XL
        sta     CWHEEL
        sec
        sbc     INSTR
        bmi     C_HELD
        beq     C_HELD
C_AT:    lda     INSTR
        sta     CWHEEL
C_HELD:  ; the speed
        lda     CWRECK
        beq     C_DRIVE
        lda     #0              ; a wreck sits
        sta     CSPEED
        sta     CSPEED+1
        sta     CWHEEL
        dec     CWRECK
        bne     C_OFF
        sta     CLAT        ; ...and is put back on the road
        sta     CLAT+1
        beq     C_OFF
C_DRIVE: lda     INFLG
        and     #IN_BRAKE
        beq     C_NB
        lda     #CAR_BRAKE
        jsr     CLESS
        jmp     C_OFF
C_NB:    lda     INFLG
        and     #IN_GAS
        bne     C_GAS
        lda     #CAR_COAST
        jsr     CLESS
        jmp     C_OFF
C_GAS:   ldx     CGEAR
        lda     CSPEED
        cmp     CTOPLO,x
        lda     CSPEED+1
        sbc     CTOPHI,x
        bcc     C_PULL
        lda     #CAR_OVER       ; over the gear's best: the engine holds it back
        jsr     CLESS
        jmp     C_OFF
C_PULL:  lda     CSPEED+1    ; the gear's pull at this speed
        lsr     a
        lsr     a
        sta     XL
        txa
        asl     a
        asl     a
        asl     a
        asl     a
        ora     XL
        tay
        clc
        lda     CSPEED
        adc     CACCEL,y
        sta     CSPEED
        bcc     C_TOP
        inc     CSPEED+1
C_TOP:   lda     CSPEED      ; and no more than the gear's best
        cmp     CTOPLO,x
        lda     CSPEED+1
        sbc     CTOPHI,x
        bcc     C_OFF
        lda     CTOPLO,x
        sta     CSPEED
        lda     CTOPHI,x
        sta     CSPEED+1
        ; off the road, the ground holds a fast car back
C_OFF:   lda     CLAT+1
        bmi     C_LEFT
        cmp     #CAR_OFFEDGE+1
        bcs     C_DRAG
        cmp     #CAR_OFFEDGE
        bne     C_ON
        lda     CLAT
        beq     C_ON
        bne     C_DRAG
C_LEFT:  cmp     #256-CAR_OFFEDGE
        bcs     C_ON
C_DRAG:  lda     #CAR_OFFTOP&255
        cmp     CSPEED
        lda     #CAR_OFFTOP>>8
        sbc     CSPEED+1
        bcs     C_ON
        lda     #CAR_OFFDRAG
        jsr     CLESS
C_ON:    ; across: d = wheel * turn[v >> 8] >> 1 - bend * cent[v >> 8]
        ldy     CSPEED+1        ; |wheel| times turn: two numbers' product is the
        lda     #0              ;   quarter squares of their sum and difference,
        sta     DL              ;   one less the other
        sta     DH
        lda     CWHEEL
        beq     C_HALF
        bpl     C_WP
        eor     #$FF
        clc
        adc     #1
C_WP:   sta     XL
        clc
        adc     CTURN,y
        tax
        sec
        lda     XL
        sbc     CTURN,y
        bcs     C_WQ
        eor     #$FF
        adc     #1
C_WQ:   tay
        sec
        lda     CQSLO,x
        sbc     CQSLO,y
        sta     DL
        lda     CQSHI,x
        sbc     CQSHI,y
        sta     DH
        ldy     CSPEED+1
        lda     CWHEEL
        bpl     C_HALF
        sec
        lda     #0
        sbc     DL
        sta     DL
        lda     #0
        sbc     DH
        sta     DH
C_HALF:  lda     DH             ; halved, the sign kept
        cmp     #$80
        ror     DH
        ror     DL
        lda     CBEND           ; the bend times what it throws at this speed
        beq     C_SUM           ;   (XL, XH), three bits of it
        bpl     C_BP
        eor     #$FF
        clc
        adc     #1
C_BP:   sta     KLIM
        lda     #0
        sta     XL
        sta     XH
        lsr     KLIM
        bcc     C_B1
        lda     CCENTLO,y
        sta     XL
        lda     CCENTHI,y
        sta     XH
C_B1:   lda     CCENTLO,y       ; (twice it, then four times, in A and X)
        asl     a
        pha
        lda     CCENTHI,y
        rol     a
        tax
        pla
        lsr     KLIM
        bcc     C_B2
        pha
        clc
        adc     XL
        sta     XL
        txa
        adc     XH
        sta     XH
        pla
C_B2:   lsr     KLIM
        bcc     C_B3
        asl     a
        tay
        txa
        rol     a
        tax
        tya
        clc
        adc     XL
        sta     XL
        txa
        adc     XH
        sta     XH
C_B3:   lda     CBEND
        bmi     C_ADD
        sec                     ; a bend to the right throws the car left
        lda     DL
        sbc     XL
        sta     DL
        lda     DH
        sbc     XH
        sta     DH
        jmp     C_SUM
C_ADD:  clc
        lda     DL
        adc     XL
        sta     DL
        lda     DH
        adc     XH
        sta     DH
C_SUM:   clc
        lda     CLAT
        adc     DL
        sta     XL
        lda     CLAT+1
        adc     DH
        bvc     C_FITS
        lda     CLAT+1      ; past what sixteen bits hold: the far edge on that side
        bmi     C_LOW
        bpl     C_HIGH
C_FITS:  cmp     #$7F
        bne     C_N
        ldx     XL
        beq     C_N
C_HIGH:  lda     #0              ; no further right than CAR_LATMAX
        sta     XL
        lda     #CAR_LATMAX
        bne     C_N
C_LOW:   lda     #$80
C_N:     cmp     #$80
        bne     C_LAT
        lda     #0              ; nor left
        sta     XL
        lda     #256-CAR_LATMAX
C_LAT:   sta     CLAT+1
        lda     XL
        sta     CLAT
        ; along
        clc
        lda     CFRAC
        adc     CSPEED
        sta     CFRAC
        lda     CFRAC+1
        adc     CSPEED+1
        sta     CFRAC+1
        bcc     C_X
        inc     CSLICE
        bne     C_S
        inc     CSLICE+1
C_S:
        CARLAPC
        lda     #0
        sta     CSLICE
        sta     CSLICE+1
        inc     CLAPS
        IFDEF   LINKED
        lda     #LT_LAP
        ora     LTURN
        sta     LTURN
        ENDIF
C_X:     rts

        INCLUDE "cartab.inc"
