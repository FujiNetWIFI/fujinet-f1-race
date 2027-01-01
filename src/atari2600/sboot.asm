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
        ; The rows: the road's sums, the nearest first, most of them in the
        ; blank and the rest in the sky's lines; then the kerbs, from the
        ; farthest. (SHAPE's top bit: the rows are a rig's, left alone.)
        bit     SHAPE
        bmi     RAW
        jsr     EYE
        lda     #SPLIT
        sta     KEND
        ldx     #ROWS-1
        jsr     SUMS
        jmp     VB1
RAW:    ldx     #2
BCOPY:  lda     BSRC,x
        sta     BAND,x
        dex
        bpl     BCOPY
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
        lda     #SKYT
        sta     TIM64T
        bit     SHAPE
        bmi     KERBS
        lda     #$FF
        sta     KEND
        ldx     #SPLIT
        jsr     SUMS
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
SKYW:   lda     INTIM
        bne     SKYW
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
        lda     #35             ; the overscan: 30 lines
        sta     TIM64T
        inc     MFRAME
        bit     SHAPE           ; (a rig's: it stays where it is put)
        bmi     OV1
        bvs     OV1
        clc                     ; the spike drives itself: 60 m/s, wandering
        lda     EFRAC
        adc     #32
        sta     EFRAC
        bcc     OV2
        inc     ESLICE
        bne     OV3
        inc     ESLICE+1
OV3:    lda     ESLICE
        cmp     #SLICES&255
        lda     ESLICE+1
        sbc     #SLICES>>8
        bcc     OV2
        lda     #0
        sta     ESLICE
        sta     ESLICE+1
OV2:    lda     MFRAME
        bpl     OV4
        eor     #$FF
OV4:    sec
        sbc     #64
        sta     ELAT
OV1:    lda     INTIM
        bne     OV1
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
SPLIT   EQU     6
SKYT    EQU     90
        INCLUDE "sums.inc"
        END
