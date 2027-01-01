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

START:  lda     MENT
        cmp     #ENSKY
        bne     ST0
        jmp     SKY2
ST0:    cmp     #ENFRAME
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
        jsr     EYE
        lda     OROW0
        sta     PR0
        lda     OROW1
        sta     PR1
        ldx     #ROWS-1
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
VB1:    nop                     ; (tools/a26/margins.sh looks at the timer here)
VB1L:   bit     TIMINT
        bpl     VB1L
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
        lda     #BKPROJ         ; what stands on the road (sproj.asm), and back at SKY2
        jmp     MGOTO
SKY2:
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
SKYW:   nop                     ; (tools/a26/margins.sh looks at the timer here)
SKYWL:  bit     TIMINT
        bpl     SKYWL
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
OV1:
OVW:    nop                     ; (tools/a26/margins.sh looks at the timer here)
OVWL:   bit     TIMINT
        bpl     OVWL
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
        sec                     ; (from here they are kept less 39: a step is then a place in a table)
        lda     K0
        sbc     #39
        sta     K0
        sec
        lda     K1
        sbc     #39
        sta     K1
        ldx     #1
KL:     ldy     ROWX,x          ; the left: its place,
        lda     KPLACE,y
        sec
        sbc     K0              ;   how far from the last row's, and 39,
        tay
        clc
        lda     KSTEP,y         ;   as much of that as it can go,
        adc     K0
        sta     K0
        lda     KMOTL,y         ;   and the motion for it
        sta     MTMP
        lda     ROWH,x          ; the right
        KCL
        sec
        sbc     K1
        tay
        clc
        lda     KSTEP,y
        adc     K1
        sta     K1
        lda     KMOTR,y
        ora     MTMP
        sta     ROWH,x
        inx
        cpx     #ROWS
        bne     KL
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
SPLIT   EQU     12
SKYT    EQU     89
        INCLUDE "zrows.inc"
        INCLUDE "sums.inc"
        INCLUDE "kerbs.inc"
        END
