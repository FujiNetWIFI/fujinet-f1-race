; swords.asm -- the two rows of words under the road: rows 12 and 13 of the
; cartridge's 36-column kernel, entered late (FujiNet Golf's way in:
; src/atari2600/kern.asm there, and the cartridge's fuji_mailbox.h), and the
; one letter of them a frame that is written again, in the overscan.
;
;    LAP 1      TIME 0'00"0
;    245 KM/H                GEAR 4
;
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
K36P1X  EQU     64              ; the 36-column kernel's player 1,
K36MX   EQU     143             ;   and its missiles (the other parity: 4 on)

        ORG     $1000
        jmp     LETTER
        jmp     KWORDS          ; $1003: the road is drawn (thirteen cycles into the line)
DSTART:
; KPOS -- the 36-column kernel's own positioning (Omegamatrix's): object X
; (1 P1, 2 M0, 3 M1) to pixel A. The HMxx store must be the absolute,X form
; for its fifth cycle.
KPOS:   sec
        sta     WSYNC
KPOS1:  sbc     #15
        bcs     KPOS1
        eor     #7
        asl     a
        asl     a
        asl     a
        asl     a
        DB      $9D,HMP0,$00    ; sta HMP0,x, absolute
        sta     RESP0,x
        rts
        IF      (KPOS1>>8) <> ((KPOS1+3)>>8)
        ERROR   "KPOS's divide loop crosses a page"
        ENDIF

KWORDS: lda     #0
        sta     COLUBK          ; 4
        sta     COLUPF          ; 7
        sta     PF0             ; 10
        sta     PF1             ; 13
        sta     PF2             ; 16
        sta     GRP0
        sta     GRP1
        sta     GRP0
        sta     VDELP0
        sta     ENAM0
        sta     ENAM1
        lda     #$30            ; its black border down both edges
        sta     PF0
        lda     #$03            ; three close copies of each player
        sta     NUSIZ0
        sta     NUSIZ1
        lda     #$05            ; the playfield reflected and in front
        sta     CTRLPF
        lda     MFRAME
        lsr     a
        bcs     KW1
; parity 0: row 12 is drawn first line first
        lda     #K36P1X
        ldx     #1
        jsr     KPOS
        lda     #K36MX
        ldx     #2
        jsr     KPOS
        lda     #K36MX
        ldx     #3
        jsr     KPOS
        sta     WSYNC
        sta     HMOVE
        lda     #$60            ; HMP0: LEFT74_14
        sta     HMP0
        lda     #$C0            ; HMM0, HMM1: LEFT74_4
        sta     HMM0
        sta     HMM1
        asl     a               ; HMP1: RIGHT_8
        sta     HMP1
        sta     WSYNC
        lda     #$00        ; 2: the first row of words is white on black
        sta     COLUBK          ; 5
        lda     #$0E        ; 7
        sta     COLUP0          ; 10
        sta     COLUP1          ; 13
        ldy     #8              ; 15
KD0:    dey
        bne     KD0             ; 15 + 5*8 - 1 = 54
        bit     MTMP            ; 57
        nop                     ; 59
        jmp     K36LE0          ; 62: its store and jump end on 69
        IF      (KD0>>8) <> ((*)>>8)
        ERROR   "the late entry's delay crosses a page"
        ENDIF
; parity 1: row 12 is drawn second line first; the kernel's own HMOVE on
; the way in takes player 1 eight left and the missiles four
KW1:    lda     #K36P1X+8
        ldx     #1
        jsr     KPOS
        lda     #K36MX+4
        ldx     #2
        jsr     KPOS
        lda     #K36MX+4
        ldx     #3
        jsr     KPOS
        sta     WSYNC
        sta     HMOVE
        lda     #$60
        sta     HMP0
        lda     #$C0
        sta     HMM0
        sta     HMM1
        asl     a
        sta     HMP1
        sta     WSYNC
        lda     #$00        ; 2
        sta     COLUBK          ; 5
        lda     #$0E        ; 7
        sta     COLUP0          ; 10
        sta     COLUP1          ; 13
        ldx     #ENAM1          ; 15: its pushes begin at ENAM1
        txs                     ; 17
        ldy     #6              ; 19
KD1:    dey
        bne     KD1             ; 19 + 5*6 - 1 = 48
        nop                     ; 50
        nop                     ; 52
        jmp     K36LE1          ; 55: its store and jump end on 62
        IF      (KD1>>8) <> ((*)>>8)
        ERROR   "the late entry's delay crosses a page"
        ENDIF

; the kernel's last line is done: the overscan is the boot bank's
KBACK:  sta     WSYNC
        lda     #2
        sta     VBLANK
        lda     #OSTIM
        sta     TIM64T
        lda     #0
        sta     COLUBK
        sta     PF0
        sta     CTRLPF
        lda     #1
        sta     VDELP0
        lda     #ENOVER
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO

        IFDEF   LINKED
; LETTER -- the clock on; then one letter of the words: the first of those
; that have changed (LTURN), or, if none has, one by the frame's number, the
; tenths mostly. A letter is a blit of the cartridge's: one a frame is what
; it can take, and none while a transaction is out.
LETTER: lda     NF              ; the clock runs from the green (off the line:
        lsr     a               ;   from the start's line)
        bcs     LTC
        lda     CLAPS
        bne     LTC
        sta     CLKS            ; (held at nought)
        sta     CLKMT
        beq     LT2
LTC:    inc     CLKF
        lda     CLKF
        and     #7
        cmp     #TENTH
        bne     LT2
        lda     CLKF            ; a tenth on
        and     #$F8
        sta     CLKF
        inc     CLKMT
        lda     CLKMT
        and     #$0F
        cmp     #10
        bne     LT2
        lda     CLKMT
        and     #$F0
        sta     CLKMT
        ldx     #LT_SEC
        sed
        clc
        lda     CLKS
        adc     #1
        cld
        bit     L0F
        bne     LT1
        ldx     #LT_SEC+LT_SEC10
        cmp     #$60
        bne     LT1
        lda     CLKF            ; (bit 3: the minutes' digit)
        ora     #8
        sta     CLKF
        clc
        lda     CLKMT
        adc     #$10
        sta     CLKMT
        lda     #0
LT1:    sta     CLKS
        txa
        ora     LTURN
        sta     LTURN
LT2:    jsr     TLEFT
        cmp     #4
        bcs     FAR4
        jmp     LT9B
FAR4:
        lda     MFRAME          ; the sound and a letter, or a letter and the sound
        lsr     a
        bcs     LT2A
        jsr     SNDT
LT2A:   jsr     TLEFT
        cmp     #8
        bcc     LT3
        jsr     KMH
LT3:    jsr     TLEFT
        cmp     #6
        bcc     LTNO
        lda     MENT            ; (the window had the frame's blit)
        cmp     #ENBUSY
        beq     LTNO
        lda     PHASE
        beq     LTP
        lda     NF              ; the lamps: while they hold the car a lamp a frame
        lsr     a
        bcs     LTG
        lda     MFRAME
        lsr     a
        and     #7
        cmp     #5
        bcs     LTP
        tay
        adc     #R13+13
        sta     FNRSEL+FH_BDL
        lda     PLACE
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     XL
        lda     #'.'
        cpy     XL
        bcs     LTM
        lda     #'*'
        bne     LTM
LTNO:   jmp     LT9
LTG:    lda     PLACE           ;   then they are wiped, one in two of the letters
        and     #$F0
        beq     LTP
        lda     MFRAME
        lsr     a
        lsr     a
        bcs     LTP
        lda     PLACE
        sbc     #$0F            ; (the carry is clear: less $10)
        sta     PLACE
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        clc
        adc     #R13+13
        sta     FNRSEL+FH_BDL
        lda     #' '
LTM:    ldx     #1
        stx     FNRSEL+FH_BDH
        bne     LTS
LTP:    ldx     #0              ; the first that has changed
        lda     LTURN
        beq     LTQ
LTP1:   lsr     a
        bcs     LTP2
        inx
        bne     LTP1
LTP2:   lda     LBITS,x
        eor     LTURN
        sta     LTURN
        lda     LWHICH,x
        bpl     LTR
LTQ:    lda     CLKF            ; the minutes'
        and     #8
        beq     LTQ1
        eor     CLKF
        sta     CLKF
        ldx     #7
        bne     LTR1
LTQ1:   lda     MFRAME          ; none: all of them in turn
        lsr     a
        and     #15
        tax
        lda     LREST,x
LTR:    tax
LTR1:
        ELSE
; LETTER -- the clock on; then one letter of the words, in turn (the rig's:
; by the frame's number): sixteen to all of them, the speed's and the
; clock's last twice. A letter is a blit of the cartridge's: one a frame is what it can
; always take.
LETTER: lda     NF              ; the clock runs from the green (off the line:
        lsr     a               ;   from the start's line)
        bcs     LTC
        lda     CLAPS
        bne     LTC
        sta     CLKS            ; (held at nought)
        sta     CLKMT
        beq     LT2
LTC:
        inc     CLKF
        lda     CLKF
        and     #7
        cmp     #6
        bne     LT2
        lda     CLKF            ; a tenth on
        and     #$F0
        sta     CLKF
        lda     CLKMT
        and     #$0F
        cmp     #9
        beq     LT0
        inc     CLKMT
        bne     LT2
LT0:    lda     CLKMT
        and     #$F0
        sta     CLKMT
        sed
        clc
        lda     CLKS
        adc     #1
        cmp     #$60
        bne     LT1
        clc
        lda     CLKMT
        adc     #$10
        sta     CLKMT
        lda     #0
LT1:    sta     CLKS
        cld
LT2:    lda     MFRAME
        and     #15
        tax
        and     #7
        bne     LT3
        bit     TIMINT          ; (if there is the time: if not, the last ones stay)
        bpl     FAR2
        jmp     LT9
FAR2:
        lda     INTIM
        cmp     #8
        bcs     FAR1
        jmp     LT9
LT9L:   lda     #1              ; (run out between the two looks, which took the
        sta     TIM1T           ;   latch: put back)
        jmp     LT9
FAR1:   cmp     #$40
        bcs     LT9L
        jsr     KMH             ; (all three of its digits from one speed)
LT3:    bit     TIMINT          ; (no time left)
        bpl     FAR3
        jmp     LT9
FAR3:
        lda     INTIM
        cmp     #5
        bcc     LT9
        cmp     #$40
        bcs     LT9L
        lda     MENT            ; (the window had the frame's blit)
        cmp     #ENBUSY
        beq     LT9
        lda     PHASE           ; the lamps, while they hold the car and for a
        beq     LTW             ;   second after: a lamp a frame
        lda     NF
        lsr     a
        bcc     LTL
        lda     CLKS
        ora     CLKMT
        bne     LTW
LTL:    txa
        and     #7
        cmp     #5
        bcs     LTW
        tay
        adc     #R13+13
        sta     FNRSEL+FH_BDL
        lda     NF
        lsr     a
        lda     #' '
        bcs     LTM
        lda     PLACE
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     XL
        lda     #'.'
        cpy     XL
        bcs     LTM
        lda     #'*'
LTM:    ldx     #1
        stx     FNRSEL+FH_BDH
        bne     LTS
        ENDIF
LTW:
        lda     WCELL,x
        sta     FNRSEL+FH_BDL
        lda     #1
        sta     FNRSEL+FH_BDH
        ldy     WHAT,x          ; the cell its digit is in, and which half
        lda     0,y
        ldy     WHIGH,x
        beq     LT5
        lsr     a
        lsr     a
        lsr     a
        lsr     a
LT5:    and     #$0F
        cpx     #4
        beq     LT6
        cpx     #12
        bne     LT7
LT6:    clc                     ; (the gears are from 1)
        adc     #1
LT7:    clc
        adc     #'0'
LTS:    sta     FNRSEL+FH_BSL
        lda     #0
        sta     FNRSEL+FH_BSH
        lda     #FB_TCELL
        sta     FNRSEL+FH_BGO
LT9:
        IFDEF   LINKED
        lda     MFRAME
        lsr     a
        bcc     LT9A
        jsr     SNDT
LT9A:
        ENDIF
LT9B:   lda     #ENFRAME
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
; its speed, kilometres an hour, in tens and units (KMHB) and hundreds
; (CLKF's high half), from a table of CSPEED over 64. Keeps X.
KMH:    lda     CSPEED+1
        sta     DL
        lda     CSPEED
        asl     a
        rol     DL
        asl     a
        rol     DL
        ldy     DL
        IFDEF   LINKED
        lda     KMHT,y
        eor     KMHB
        beq     KM3
        ldx     #LT_KM10
        cmp     #$10
        bcs     KM1
        ldx     #LT_KM1
        bne     KM2
KM1:    and     #$0F
        beq     KM2
        ldx     #LT_KM10+LT_KM1
KM2:    txa
        ora     LTURN
        sta     LTURN
KM3:    lda     CLKF
        eor     KMHH,y
        and     #$F0
        beq     KM4
        lda     #LT_KM100
        ora     LTURN
        sta     LTURN
KM4:
        ENDIF
        lda     KMHT,y
        sta     KMHB
        lda     CLKF
        and     #$0F
        ora     KMHH,y
        sta     CLKF
        rts
        IFDEF   LINKED
; TLEFT -- A = the overscan's ticks left, nought if it has run out
TLEFT:  bit     TIMINT
        bmi     TI0
        lda     INTIM
        cmp     #$40
        bcs     TI1
        rts
TI1:    lda     #1              ; (run out between the two looks, which took the
        sta     TIM1T           ;   latch: put back)
TI0:    lda     #0
        rts
L0F:    DB      $0F
LBITS:  DB      1,2,4,8,16,32,64,128
LWHICH: DB      4,13,14,5,1,6,0,2       ; (as LT_*: of the tables below)
LREST:  DB      3,0,3,1,3,2,3,7,3,4,3,5,3,6,13,14
        ENDIF
        IFDEF   LINKED
; SOUND -- the race's two voices, a frame each by turns, from what the car
; and the lamps are at: there is no cell for a tune. Voice 0 is the engine:
; its pitch is the speed as a part of its gear's best. Voice 1: a wreck, the
; lamps, the green, the grass, the kerb, the tyres, the first of them there is.
SNDT:   jsr     TLEFT           ; (it takes four ticks, and the way home one)
        cmp     #6
        bcs     SOUND
        rts
SOUND:  lda     MFRAME
        lsr     a
        lsr     a
        bcs     SV1
        ldx     #0
        lda     CWRECK
        bne     SE2
        ldx     #7
        bit     INPT4
        bmi     SE1
        ldx     #4              ; (the brake)
SE1:    ldy     CGEAR
        lda     ENGB,y
        clc
        adc     CSPEED+1
        tay
        lda     ENGF,y
        sta     AUDF0
        lda     #1
        sta     AUDC0
SE2:    stx     AUDV0
        rts
SV1:    lda     CWRECK
        beq     SV2
        lsr     a
        lsr     a
        lsr     a
        tax
        eor     #31
        tay
        txa
        lsr     a
        clc
        adc     #2
        ldx     #8
        bne     SVX
SV2:    lda     NF
        lsr     a
        bcs     SV4
        lda     GREEN           ; the lamps, thirty of it apart: a note as each comes on
        cmp     #181
        bcs     SVQ
        cmp     #55
        bcc     SVQ
SV3:    sbc     #30
        bcs     SV3
        cmp     #-5&255
        bcc     SVQ
        ldy     #11
        bne     SVN
SV4:    lda     CLKS            ; the green: half a second
        bne     SV5
        lda     CLKMT
        cmp     #5
        bcs     SV5
        ldy     #5
SVN:    ldx     #12
        lda     #10
        bne     SVX
SV5:    lda     CSPEED+1        ; (too slow for any of these)
        cmp     #6
        bcc     SVQ
        lda     CLAT+1
        bpl     SV6
        eor     #$FF
SV6:    cmp     #72
        bcs     SVG
        cmp     #60
        bcs     SVK
        lda     CSPEED+1        ; the wheel hard over, at speed
        cmp     #28
        bcc     SVQ
        lda     CWHEEL
        bpl     SV7
        eor     #$FF
SV7:    cmp     #30
        bcc     SVQ
        lda     MFRAME          ; a squeal, a little unsteady
        lsr     a
        and     #1
        adc     #5              ; (the carry is set: an odd frame)
        tay
        ldx     #4
        txa
        bne     SVX
SVG:    ldy     #31             ; the grass: a hiss
        ldx     #8
        lda     #4
        bne     SVX
SVK:    lda     MFRAME          ; the kerb: a thump every eighth frame
        and     #6
        bne     SVQ
        ldy     #7
        ldx     #6
        lda     #8
SVX:    sty     AUDF1
        stx     AUDC1
        sta     AUDV1
        rts
SVQ:    lda     #0
        sta     AUDV1
        rts
ENGB:   DB      0,50,100,150
ENGF:                           ; AUDF, by the gear and CSPEED's high byte
        DB      31,29,28,27,26,24,23,22,21,20,18,17,16,13,13,13,13,12,12,12,12,12,12,12,12
        DB      12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12
        DB      31,30,29,29,28,27,27,26,25,25,24,23,23,22,21,21,20,19,19,18,17,16,16,15,14
        DB      14,14,14,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12,12
        DB      31,30,30,29,29,28,28,28,27,27,26,26,25,25,24,24,23,23,23,22,22,21,21,20,20
        DB      19,19,18,18,17,17,17,16,16,15,15,14,14,14,14,12,12,12,12,12,12,12,12,12,12
        DB      31,30,30,30,29,29,29,28,28,28,27,27,27,26,26,25,25,25,24,24,24,23,23,23,22
        DB      22,21,21,21,20,20,20,19,19,19,18,18,18,17,17,16,16,16,15,15,15,14,14,14,14
        ENDIF
; the letters' places (past 256); the cells of their digits, and whether a
; digit is its cell's high half
WCELL:  DB      R13+3,R13+4,R13+5,R12+30,R13+25,R12+28,R12+27,R12+25
        DB      R13+3,R13+4,R13+5,R12+30,R13+25,R12+7,R13+31,R12+28
R12     EQU     12*36-256
R13     EQU     13*36-256
WHAT:   DB      CLKF,KMHB,KMHB,CLKMT,CGEAR,CLKS,CLKS,CLKMT
        DB      CLKF,KMHB,KMHB,CLKMT,CGEAR,CLAPS,PLACE,CLKS
WHIGH:  DB      1,1,0,0,0,0,1,1, 1,1,0,0,0,0,0,0
        INCLUDE "kmh.inc"
        IF      * > K36BACK
        ERROR   "the words' bank runs into the kernel's way back"
        ENDIF
        ORG     K36BACK
        jmp     KBACK
        END
