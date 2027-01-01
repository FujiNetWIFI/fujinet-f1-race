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

; KCLAMP -- a kerb's place A (signed) kept to 1..40.
KCLAMP: bmi     KC1
        cmp     #2
        bcc     KC1
        cmp     #40
        bcc     KC9
        lda     #40
        rts
KC1:    lda     #1
KC9:    rts
; HCLAMP -- a step A (signed) kept to what a line's motion can be: -7..8.
HCLAMP: bmi     HC1
        cmp     #9
        bcc     HC9
        lda     #8
        rts
HC1:    cmp     #$F9
        bcs     HC9
        lda     #$F9
HC9:    rts
; KCLOCK -- the clock POS is asked for a kerb at place A.
KCLOCK: cmp     #40
        bcc     KK1
        lda     #0
KK1:    asl     a
        asl     a
        ora     #1
        rts
WTAB:   RWIDE
; the same two, in line (a row's four are 48 cycles of calls otherwise)
KCL     MACRO
        bmi     KCA
        cmp     #2
        bcc     KCA
        cmp     #40
        bcc     KCB
        lda     #40
        bne     KCB
KCA:    lda     #1
KCB:
        ENDM
HCL     MACRO
        bmi     HCA
        cmp     #9
        bcc     HCB
        lda     #8
        bne     HCB
HCA:    cmp     #$F9
        bcs     HCB
        lda     #$F9
HCB:
        ENDM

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
        lda     #$AA            ; a band a row, until a rig says otherwise
        sta     BSRC
        sta     BSRC+1
        sta     BSRC+2

        ; The cartridge's planes: three pages every bank can read, a poke a
        ; byte (the cartridge has one slot: each is waited for). Filled
        ; first, then what differs.
        ldx     #0
        stx     PTR             ; the page
        stx     PTR+1           ; the byte
PL1:    ldy     PTR
        lda     PLFILL,y
        cpy     #2
        bne     PL2
        bit     PTR+1           ; (page 2: the second half is colours)
        bpl     PL2
        lda     #WHITE
PL2:    ldx     PTR+1
        jsr     POKE
        inc     PTR+1
        bne     PL1
        inc     PTR
        lda     PTR
        cmp     #3
        bne     PL1
        lda     #PLN
        sta     K0
PL3:    ldx     K0
        dex
        stx     K0
        lda     PLPAGE,x
        sta     PTR
        tay
        lda     PLVAL,x
        pha
        lda     PLAT,x
        tax
        pla
        jsr     POKE
        lda     K0
        bne     PL3
        ldx     #PINITN-1
PL4:    lda     PINIT,x
        sta     P0P,x
        dex
        bpl     PL4
        lda     #60
        sta     OX0
        lda     #120
        sta     OX1
        lda     #1
        sta     VDELP0
        jmp     FRAME
; POKE -- byte X of plane page Y = A
POKE:   sta     FNRSEL+FH_BSL
        stx     FNRSEL+FH_BDL
        sty     FNRSEL+FH_BDH
        lda     FNBGEN
        sta     MTMP
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
POKE1:  lda     FNBGEN
        cmp     MTMP
        beq     POKE1
        rts
WHITE   EQU     $0E
PLFILL: DB      0,WHITE,0
; the other car: seven bytes, its colours from a byte before it; the sign:
; three rows (a byte in two is read), its colours
PLPAGE: DB      0,0,0,0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2, 2,2,2
PLAT:   DB      40,41,42,43,44,45,46, 39,40,41,42,43,44,45,46, 40,42,44, 168,170,172
PLVAL:  DB      $7E,$18,$3C,$7E,$DB,$DB,$C3, $84,$84,$84,$84,$84,$84,$84,$84, $7E,$7E,$18, $2C,$2C,$2C
PLN     EQU     *-PLVAL
PINIT:  DW      SHAPE0-18,COLS0-18,SHAPE1-10,COLS1-10
PINITN  EQU     *-PINIT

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
        ldx     #2
BCOPY:  lda     BSRC,x
        sta     BAND,x
        dex
        bpl     BCOPY
        ldx     #ROWS
        stx     KEND
        ldx     #ROWS/2
        jsr     KL
        ; the kerbs set down, in the blank (a line each, and one for the
        ; motion that finishes it; an object near the right edge takes two)
        lda     OX0
        ldx     #0
        jsr     POS
        lda     OX1
        ldx     #1
        jsr     POS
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
        lda     #0              ; what the kernel begins with
        sta     GTMP1
        sta     GRP0
        sta     GRP1
        sta     GRP0
        lda     #WHITE
        sta     CTMP0
        sta     CTMP1
        sta     COLUP0
        sta     COLUP1
        lda     #$20
        sta     NUSIZ0
        sta     NUSIZ1
        ldy     #80             ; the sky
SKYL:   sta     WSYNC
        dey
        bne     SKYL
        lda     #2              ;  6 (of the line before the road: the loop's end was four)
        sta     ENAM0           ;  9
        sta     ENAM1           ; 12
        DB      $AE,ROWX,$00    ; 16: ldx ROWX, a cycle more
        ldy     #0              ; 18
        jsr     WAIT12          ; 30
        jsr     WAIT12          ; 42
        jsr     WAIT12          ; 54
        jsr     WAIT12          ; 66
        jmp     KFIRST          ; 76: the road's first row, on its cycle 0

; the road is drawn (thirteen cycles into the line after it)
BACK:   lda     #0
        sta     GRP1
        sta     GRP0
        sta     GRP1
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
        ; The rows' bytes for the next frame, in the overscan: the shape
        ; changes every 64 frames (SHAPE's top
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
        ; The kerbs. A kerb's place is in steps of four clocks: the left
        ; one's is a step left of the road's left edge, the right one's the
        ; road's right edge; under 2 or over 39 it is off the screen and
        ; kept at 1 or 40, which are both under the eight clocks HMOVE
        ; blacks out at the left (40 comes round). A row's byte is the two
        ; motions a line that take them there from the row above: at most
        ; eight clocks right, seven left; what is left over the next row
        ; makes up.
HMS:    lda     ROWX
        sec
        sbc     #RBIAS+1
        jsr     KCLAMP
        sta     K0
        lda     ROWX
        clc
        adc     #W0-RBIAS
        jsr     KCLAMP
        sta     K1
        lda     #0
        sta     ROWH
        ; where they are set down (POS sets a missile down a clock left of
        ; what it is asked; 40 is clock 0)
        lda     K0
        jsr     KCLOCK
        sta     M0X
        lda     K1
        jsr     KCLOCK
        sta     M1X
        ldx     #ROWS/2         ; (the first half of the rows here, the rest in the blank:
        stx     KEND            ;   all of them are more than either has)
        ldx     #1
        jsr     KL
        jmp     OV1
KL:     lda     ROWX,x
        sec
        sbc     #RBIAS+1
        KCL
        sec
        sbc     K0
        HCL
        tay
        clc
        adc     K0
        sta     K0
        tya
        eor     #$FF
        clc
        adc     #1
        asl     a
        asl     a
        asl     a
        asl     a
        sta     ROWH,x
        lda     ROWX,x
        clc
        adc     WTAB,x
        sec
        sbc     #RBIAS
        KCL
        sec
        sbc     K1
        HCL
        tay
        clc
        adc     K1
        sta     K1
        tya
        eor     #$FF
        clc
        adc     #1
        and     #15
        ora     ROWH,x
        sta     ROWH,x
        inx
        cpx     KEND
        beq     KLX
        jmp     KL
KLX:    rts
OV1:    lda     INTIM
        bne     OV1
        jmp     FRAME
        END
