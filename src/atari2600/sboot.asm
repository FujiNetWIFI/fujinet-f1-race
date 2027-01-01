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

START:  lda     MENT
        cmp     #ENFRAME
        bne     COLD
        jmp     OV1
COLD:   ldx     #0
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

        lda     #1
        sta     VDELP0
        lda     #$18            ; the pages of the four pointers
        sta     P0P+1
        lda     #$19
        sta     C0P+1
        lda     #$1A
        sta     P1P+1
        sta     C1P+1
        jsr     NONE0
        jsr     NONE1
        lda     #12
        sta     OSLICE
        lda     #20
        sta     OLAT
        lda     #(SLICES-4)     ; on the grid, a little short of the line
        sta     CSLICE
        lda     #BKINIT
        jmp     MGOTO           ; (it comes back at FRAME)
WHITE   EQU     $0E

FRAME:  lda     #2
        sta     WSYNC
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        lda     #42             ; the blank: 37 lines
        sta     TIM64T
        ; The rows: the road's sums, the nearest first, most of them in the
        ; blank and the rest in the sky's lines; then the kerbs, from the
        ; farthest. (SHAPE's top bit: the rows are a rig's, left alone.)
        bit     SHAPE
        bmi     RAW
        ldx     #EARLY
        lda     #SPLIT
        jsr     SUMTO
        jmp     VB1
RAW:    ldx     #2
BCOPY:  lda     BSRC,x
        sta     BAND,x
        dex
        bpl     BCOPY
        ldx     #ROWS-1
RAW2:   clc
        lda     ROWX,x
        adc     WTAB,x
        sec
        sbc     #RBIAS
        sta     ROWH,x
        dex
        bpl     RAW2
VB1:    bit     TIMINT
        bpl     VB1
        sta     WSYNC
        lda     #0
        sta     VBLANK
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
        lda     #SKYT
        sta     TIM64T
        bit     SHAPE
        bmi     KERBS
        ldx     #SPLIT
        lda     #0
        jsr     SUMTO
        lda     #$FF
        sta     KEND
        jsr     SUMS
        jsr     PROJ0
        jsr     PROJ1
        lda     BAND            ; (the farthest rows have no bands)
        ora     #$E0
        sta     BAND
KERBS:  jsr     HMS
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
SKYW:   bit     TIMINT
        bpl     SKYW
        ldy     #4
SKYL:   sta     WSYNC
        dey
        bne     SKYL
        sta     WSYNC           ; the line before the road
        sta     HMOVE           ;  3 (what was set down, finished: its black edge joins the road's)
        lda     #2              ;  5
        sta     ENAM0           ;  8
        sta     ENAM1           ; 11
        ldx     ROWX            ; 14
        ldy     #0              ; 16
        jsr     WAIT12          ; 28
        sta     HMCLR           ; 31 (a motion is not touched while HMOVE's clocks run)
        jsr     WAIT12          ; 43
        jsr     WAIT12          ; 55
        bit     MTMP            ; 58
        nop                     ; 60
        nop                     ; 62
        nop                     ; 64
        nop                     ; 66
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
        lda     #34             ; the overscan: 30 lines
        sta     TIM64T
        lda     SHAPE           ; (the rig's drive)
        cmp     #$C0
        bne     OV0
        lda     #BKTEST
        jmp     MGOTO
OV0:    lda     #BKWORK         ; the overscan's work (swork.asm), which comes back at OV1
        jmp     MGOTO
OV1:    bit     SHAPE           ; the next frame's sums begun
        bmi     OVW
        jsr     EYE
        lda     OROW0
        sta     PR0
        lda     OROW1
        sta     PR1
        ldx     #ROWS-1
        lda     #EARLY
        jsr     SUMTO
OVW:    bit     TIMINT
        bpl     OVW
        jmp     FRAME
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
        lda     ROWH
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
        ldx     #ROWS
        stx     KEND
        ldx     #1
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
        sta     MTMP
        lda     ROWH,x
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
        ora     MTMP
        sta     ROWH,x
        inx
        cpx     KEND
        beq     KLX
        jmp     KL
KLX:    rts
; EYE -- the sums' start, from the eye: the nearest row's middle (20 steps,
; less 72 256ths for each of ELAT), its lean (3 for each), and where its
; slices begin
EYE:    clc
        lda     ESLICE
        adc     #BENDS&255
        sta     PTR
        lda     ESLICE+1
        adc     #BENDS>>8
        sta     PTR+1
        ldy     #0              ; 3 of it, sixteen bits
        lda     ELAT
        sta     XL
        bpl     EY1
        dey
EY1:    sty     XH
        asl     a
        sta     DL
        tya
        rol     a
        sta     DH
        clc
        lda     DL
        adc     XL
        sta     DL
        lda     DH
        adc     XH
        sta     DH
        ; 72 of it: three times that, times 24
        lda     DL
        asl     a
        sta     XL
        lda     DH
        rol     a
        sta     XH
        clc
        lda     XL
        adc     DL
        sta     XL
        lda     XH
        adc     DH
        asl     XL
        rol     a
        asl     XL
        rol     a
        asl     XL
        rol     a
        sta     XH
        sec
        lda     #0
        sbc     XL
        sta     XL
        lda     #20
        sbc     XH
        sta     XH
        rts
; SUMTO -- rows X down to A + 1; the road's middle is kept on the rows the
; two things stand on, as they are come to
SUMTO:  sta     KLIM
ST1:    lda     PR0
        cmp     PR1
        bcs     ST2
        lda     PR1
ST2:    cmp     KLIM
        bcs     ST3
        lda     KLIM
ST3:    sta     KEND
        cpx     KEND
        beq     ST4
        jsr     SUMS
ST4:    lda     KEND
        beq     ST7             ; (row 0: nothing stands there)
        cmp     PR0
        bne     ST5
        ldy     XL
        sty     MID0
        ldy     XH
        sty     MID0+1
        ldy     #0
        sty     PR0
ST5:    cmp     PR1
        bne     ST6
        ldy     XL
        sty     MID1
        ldy     XH
        sty     MID1+1
        ldy     #0
        sty     PR1
ST6:    cmp     KLIM
        bne     ST1
ST7:    rts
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
        sta     NUSIZ0
        cmp     #$20
        beq     PJ1
        dec     OX0             ; (a doubled player is drawn a clock right)
PJ1:    lda     OROW0
        asl     a
        sta     DL
        sec
        lda     CARB,y
        sbc     DL
        sta     P0P
        ldy     OSEAT
        lda     LIVB,y
        sec
        sbc     DL
        sta     C0P
        rts
NONE0:  lda     #NOCAR
        sta     P0P
        lda     #NOLIV
        sta     C0P
        rts
; PROJ1 -- the thing beside the road
PROJ1:  ldx     OROW1
        beq     NONE1
        lda     MID1
        sta     XL
        lda     MID1+1
        sta     XH
        lda     TLAT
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
        sta     NUSIZ1
        cmp     #$20
        beq     PJ2
        dec     OX1
PJ2:    lda     OROW1
        asl     a
        sta     DL
        tya
        sta     DH
        lda     TKIND
        and     #15
        clc
        adc     DH
        tay
        sec
        lda     TPIC,y
        sbc     DL
        sta     P1P
        lda     TKIND
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        tay
        sec
        lda     TCOL,y
        sbc     DL
        sta     C1P
        rts
NONE1:  lda     #NOTHG
        sta     P1P
        lda     TCOL
        sec
        sbc     #30
        sta     C1P
        rts
THALF:  DB      2,4,8
TNUS:   DB      $20,$20,$25
TMOST:  DB      160,160,152
; SUMS -- rows X down to KEND + 1: where each is, its band; then on by the
; lean, and the lean on by the bend of the slice it shows
SUMS:   clc
        lda     EFRAC
        adc     ZLO,x
        lda     ZHI,x
        adc     #0
        tay
        lda     (PTR),y
        asl     a               ; its band to the carry,
        tay                     ; its bend's place in DDX
        ror     BAND
        ror     BAND+1
        ror     BAND+2
        clc
        lda     XL
        adc     CLO,x
        lda     XH
        adc     CHI,x
        bmi     SU1
        cmp     #61
        bcc     SU2
        lda     #60
        bne     SU2
SU1:    lda     #0
SU2:    sta     ROWX,x
        clc                     ; its right edge, kept where the kerbs' motions will be
        lda     XL
        adc     RLO,x
        lda     XH
        adc     RHI,x
        sta     ROWH,x
        clc
        lda     XL
        adc     DL
        sta     XL
        lda     XH
        adc     DH
        sta     XH
        clc
        lda     DL
        adc     DDX,y
        sta     DL
        lda     DH
        adc     DDX+1,y
        sta     DH
        dex
        cpx     KEND
        bne     SUMS
        rts
EARLY   EQU     21
SPLIT   EQU     4
SKYT    EQU     89
        INCLUDE "zrows.inc"
        INCLUDE "sums.inc"
        END
