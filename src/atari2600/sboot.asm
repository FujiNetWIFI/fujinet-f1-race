; sboot.asm -- the spike's bank 0: cold start, and a frame: the blank (the
; rows' bytes made for one of four roads), a sky, the kerbs set down, the
; road (banks 1 and 2: tools/a26/mkroad.py), the overscan.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "rdefs.inc"

SHP     EQU     MTMP+0          ; (a pointer: MTMP and MENT, in the blank only)

        ORG     $1000
        jmp     START
        jmp     BACK            ; $1003: the road is drawn
DSTART:
        INCLUDE "shapes.inc"

; POS -- object X (2 missile 0, 3 missile 1) to clock A: a line.
POS:    sec
        sta     WSYNC
POS1:   sbc     #15
        bcs     POS1
        eor     #7
        asl     a
        asl     a
        asl     a
        asl     a
        DB      $9D,HMP0,$00    ; sta HMP0,x, absolute: its fifth cycle
        sta     RESP0,x
WAIT12: rts                     ; (jsr WAIT12: twelve cycles)
        IF      (POS1>>8) <> ((POS1+3)>>8)
        ERROR   "POS's loop crosses a page"
        ENDIF

START:  ldx     #0
        txa
CLR:    sta     0,x
        inx
        bne     CLR
        lda     #$20            ; the missiles: four clocks wide
        sta     NUSIZ0
        sta     NUSIZ1
        lda     #$0E            ; the kerbs: white
        sta     COLUP0
        sta     COLUP1

FRAME:  lda     #2
        sta     WSYNC
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        lda     #43             ; the blank: 37 lines
        sta     TIM64T
        ; the rows' bytes: the shape changes every 64 frames (SHAPE's top
        ; bit: they are a rig's, left as they are)
        bit     SHAPE
        bmi     HMS
        lda     MFRAME
        asl     a
        rol     a
        rol     a
        and     #3
        tax
        lda     SHPLO,x
        sta     SHP
        lda     SHPHI,x
        sta     SHP+1
        ldy     #ROWS-1
ROWL:   lda     (SHP),y
        sta     ROWX,y
        dey
        bpl     ROWL
        ; a row's kerbs move, a line, by its step from the row above (the
        ; other way: an object moves left by its motion)
HMS:    ldx     #ROWS-1
HML:    lda     ROWX-1,x
        sec
        sbc     ROWX,x
        asl     a
        asl     a
        asl     a
        asl     a
        sta     ROWH,x
        dex
        bne     HML
        stx     ROWH            ; (the first row: set down where it is)
        ; where the kerbs are set down: the left one's right edge on the
        ; road's left edge, the right one's left edge on its right
        ; (POS sets a missile down a clock left of what it is asked)
        lda     ROWX
        sec
        sbc     #RBIAS+1
        asl     a
        asl     a
        ora     #1
        sta     M0X
        lda     ROWX
        clc
        adc     #W0-RBIAS
        asl     a
        asl     a
        ora     #1
        sta     M1X
        ; the kerbs set down, in the blank (a line each, and one for the
        ; motion that finishes it; an object near the right edge takes two)
        lda     M0X
        ldx     #2
        jsr     POS
        lda     M1X
        ldx     #3
        jsr     POS
        sta     WSYNC
        sta     HMOVE           ;  3
        jsr     WAIT12          ; 15
        jsr     WAIT12          ; 27 (a motion is not touched while HMOVE's clocks run)
        sta     HMCLR           ; 30
VB1:    lda     INTIM
        bne     VB1
        sta     WSYNC
        sta     VBLANK          ; (A = 0)
        lda     #SKY
        sta     COLUBK
        ldy     #80             ; the sky
SKYL:   sta     WSYNC
        dey
        bne     SKYL
        lda     #2              ;  6 (of the line before the road: the loop's end was four)
        sta     ENAM0           ;  9
        sta     ENAM1           ; 12
        ldx     ROWX            ; 15
        jsr     WAIT12          ; 27
        jsr     WAIT12          ; 39
        jsr     WAIT12          ; 51
        jsr     WAIT12          ; 63
        bit     MTMP            ; 66
        jmp     KFIRST          ; 76: the road's first row, on its cycle 0

; the road is drawn (thirteen cycles into the line after it)
BACK:   lda     #0
        sta     PF0
        sta     PF1
        sta     PF2
        sta     ENAM0
        sta     ENAM1
        lda     #GNDA
        sta     COLUBK
        ldy     #16
BOTL:   sta     WSYNC
        dey
        bne     BOTL
        lda     #2
        sta     WSYNC
        sta     VBLANK
        lda     #35             ; the overscan: 30 lines
        sta     TIM64T
        inc     MFRAME
OV1:    lda     INTIM
        bne     OV1
        jmp     FRAME
        END
