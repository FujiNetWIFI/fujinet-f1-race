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
OSTIM   EQU     30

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

; LETTER -- the clock on; then one letter of the words, by the frame's
; number: sixteen frames to all of them, the speed's and the clock's last
; twice. A letter is a blit of the cartridge's: one a frame is what it can
; always take.
LETTER: lda     NF              ; the clock runs from the green (off the line:
        lsr     a               ;   from the start's line)
        bcs     LTC
        lda     CLAPS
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
LT9:    lda     #ENFRAME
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
        lda     KMHT,y
        sta     KMHB
        lda     CLKF
        and     #$0F
        ora     KMHH,y
        sta     CLKF
        rts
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
