; sscr.asm -- the screens of words: fourteen rows of 36 on the cartridge's
; 36-column kernel (Omegamatrix's, used with his permission: FujiNet Golf's
; src/atari2600/scr.asm), the frames they are shown in, and what of each
; screen never changes.
;
; A bank at work calls POLL (poll.inc); when the frame wants something it
; comes here: the overscan's end and VSYNC, and back to work in the blank;
; the picture, and back to work in the overscan. With no screen up (SN 0)
; the picture is black and its time is work's too.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
BKSELF  EQU     BKSCR
KGO     EQU     MGOTO+3         ; the same switch, the stack left alone
K36P1X  EQU     64
K36MX   EQU     143
K36VB   EQU     26              ; the blank, the overscan, ticks,
K36OS   EQU     35
K36KP   EQU     9               ;   and the kernel's set-up
BPIC    EQU     237             ; a black picture
C_TEXT  EQU     $0E
C_HILITE EQU    $1E
C_HEAD  EQU     $9C
C_STRIP EQU     $42
LSTP    EQU     XL              ; (two)
LINK    EQU     DL              ; a row's ink
REPT1   EQU     24              ; a direction held: after so many frames,
REPT2   EQU     6               ;   and then every so many

CU_TICK EQU     1
CU_GO   EQU     4
CU_NO   EQU     11
CU_FLAG EQU     18
        ORG     $1000
        lda     MENT
        cmp     #ENPOLL
        beq     PFRAME
        cmp     #ENRESUME
        bne     SC1
        jmp     PRESUME
SC1:    jmp     PAINT
DSTART:

PFRAME: ldx     SAVS            ; (the one at work has its returns on the stack: on from there)
        txs
        lda     FPH
        beq     PQ0
        cmp     #1
        beq     PQ1
        ; a black picture is over
PQ2:    bit     TIMINT
        bpl     PQ2
        ldx     #7              ; (and the lines its timer has no room for)
PQ2A:   sta     WSYNC
        dex
        bne     PQ2A
        jmp     POVER
        ; the overscan is: VSYNC, the blank
PQ0:    bit     TIMINT
        bpl     PQ0
        lda     #2
        sta     WSYNC
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        lda     #2
        sta     VBLANK
        inc     FPH             ; (20 cycles: it runs out well inside a line, not at the end of one)
        inc     MFRAME
        inc     LTMO
        lda     #K36VB
        sta     TIM64T
        inc     LQUIET
        bne     PQ0A
        dec     LQUIET
PQ0A:   inc     TWAIT
        jsr     STICK
        ldx     UCUE            ; a sound, a step a frame
        beq     PQC
        lda     CUEF,x
        sta     AUDF1
        lda     #12
        sta     AUDC1
        lda     CUEV,x
        sta     AUDV1
        bne     PQB
        ldx     #$FF
PQB:    inx
        stx     UCUE
PQC:
PBACK:  lda     #ENRESUME
        sta     MENT
        lda     RESB
        jmp     MGOTO
TWAIT   EQU     ROWX+26         ; (snet.asm's)

        ; the blank is: the picture
PQ1:    bit     TIMINT
        bpl     PQ1
        lda     SN
        bne     PQ3
        lda     #BPIC
        sta     TIM64T
        inc     FPH
        bne     PBACK
PQ3:    lda     #K36KP
        sta     TIM64T
        lda     #K36P1X
        ldx     #1
        jsr     KPOS
        lda     MFRAME
        and     #1
        asl     a
        asl     a
        adc     #K36MX
        tay
        inx
        jsr     KPOS
        tya
        inx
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
PQ4:    bit     TIMINT
        bpl     PQ4
        sta     WSYNC
        lda     #0
        sta     VBLANK
        sta     WSYNC
        ldx     #ENAM1
        txs
        lda     MFRAME
        lsr     a
        lda     #K36BK0
        bcc     PQ5
        lda     #K36BK0+K36NBK
PQ5:    jmp     KGO             ; the kernel comes back at $17FD
DLBACK: sta     WSYNC
POVER:  lda     #2
        sta     VBLANK
        lda     #K36OS
        sta     TIM64T
        lda     #0
        sta     COLUBK
        sta     FPH
        jmp     PBACK

        IF      ((*+3)&$FF)>=$FC
        DS      4
        ENDIF
KPOS:   sec
        sta     WSYNC
KPOS1:  sbc     #15
        bcs     KPOS1
        IF      (KPOS1>>8)<>((KPOS1+3)>>8)
        ERROR   "KPOS's divide loop crosses a page"
        ENDIF
        eor     #7
        asl     a
        asl     a
        asl     a
        asl     a
        DB      $9D,HMP0,$00
        sta     RESP0,x
        rts

; STICK -- PAD as it is now; what was pushed, and what goes on being held,
; into PADE till it is asked about
CUEV:
        DB      0,6,6,0,8,8,8,8,8,8,0,8,8,8,8,8,8,0,8,8,8,8,8,8
        DB      8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,0
CUEF:
        DB      0,9,9,0,6,6,6,4,4,4,0,31,31,31,31,31,31,0,9,9,9,9,9,9
        DB      7,7,7,7,7,7,5,5,5,5,5,5,5,5,5,5,5,5,5,5,0

STICK:  lda     SWCHB           ; RESET
        lsr     a
        lda     #PI_X
        bcc     ST1
        lda     #0
ST1:    bit     INPT4
        bmi     ST2
        ora     #PI_F
ST2:    sta     MENT            ; (set again on the way back)
        lda     SWCHA
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        eor     #$0F            ; (low is pushed: R L D U)
        ora     MENT
        tay
        lda     PAD
        eor     #$FF
        sty     PAD
        and     PAD             ; pushed
        tax
        ora     PADE
        sta     PADE
        txa
        beq     ST2A
        ldy     #CU_TICK
        and     #PI_F+PI_X
        beq     ST2B
        ldy     #CU_GO
        and     #PI_F
        bne     ST2B
        ldy     #CU_NO
ST2B:   sty     UCUE
        bne     ST3
ST2A:
        lda     PAD
        and     #PI_U+PI_D+PI_L+PI_R
        beq     ST3
        inc     REP
        ldx     REP
        cpx     #REPT1
        bcc     ST4
        ora     PADE
        sta     PADE
        lda     #CU_TICK
        sta     UCUE
        lda     #REPT1-REPT2
        bne     ST5
ST3:    lda     #0
ST5:    sta     REP
ST4:    rts

; ---------------------------------------------------------------- a screen
; PAINT -- screen SNW: black, the kernel off and on again (it starts blank),
; the rows that never change, and it is up. Called from the screens' logic.
PAINT:  ldx     FSS
        txs
        lda     SNW
        cmp     #SN_BOARD
        bne     PAC
        lda     #CU_FLAG
        sta     UCUE
PAC:
        lda     #0
        sta     SN
PA0:    jsr     POLL            ; (the picture that is up is done with first)
        lda     FPH
        bne     PA0
        sta     VDELP0
        sta     VDELP1
        sta     GRP0
        sta     GRP1
        sta     PF1
        sta     PF2
        sta     COLUPF
        sta     COLUBK
        sta     ENAM0
        sta     ENAM1
        sta     ENABL
        sta     RESMP0
        sta     RESMP1
        sta     REFP0
        sta     REFP1
        sta     AUDV0
        sta     AUDV1
        sta     HMCLR
        lda     #$30
        sta     PF0
        lda     #$03
        sta     NUSIZ0
        sta     NUSIZ1
        lda     #$05
        sta     CTRLPF
        lda     #0
        jsr     K36SET
        lda     #1
        jsr     K36SET
        ldx     SNW
        lda     #SN_MSG
        cmp     SNW
        bne     PA1
        lda     MSGN
        clc
        adc     #SN_MSG
        tax
PA1:    lda     SCRL-1,x
        sta     LSTP
        lda     SCRH-1,x
        sta     LSTP+1
        lda     #0              ; the first row's strip
        ldx     #C_STRIP
        jsr     KBG
PA2:    ldy     #0
        lda     (LSTP),y        ; the row ($FF: no more)
        bmi     PA9
        sta     FNRSEL+FH_TROW
        iny
        lda     (LSTP),y        ; its column
        tax
        beq     PA4
PA3:    lda     #' '
        sta     FNRSEL+FH_TCHR
        jsr     POLL
        dex
        bne     PA3
PA4:    iny
        lda     (LSTP),y        ; its ink
        sta     LINK
PA5:    jsr     POLL
        iny
        lda     (LSTP),y
        beq     PA6
        sta     FNRSEL+FH_TCHR
        bne     PA5
PA6:    iny
        tya
        clc
        adc     LSTP
        sta     LSTP
        bcc     PA7
        inc     LSTP+1
PA7:    lda     FNBTXG
        sta     MTMP
        lda     LINK
        sta     FNRSEL+FH_TEND
PA8:    jsr     POLL
        lda     FNBTXG
        eor     MTMP
        bpl     PA8
        bmi     PA2
PA9:    lda     FPH             ; up, from a blank's start
        beq     PA10
        jsr     POLL
        jmp     PA9
PA10:   lda     SNW
        sta     SN
        lda     #0
        sta     PADE
        lda     #ENFRET
        sta     MENT
        lda     #BKUI
        jmp     MGOTO

; K36SET -- the kernel on (A 1) or off (0). KBG -- row A's background X
K36SET: sta     FNRSEL+FH_BSL
        lda     #$FF
        sta     FNRSEL+FH_BSH
        ldx     #0
        txa
        ldy     #FB_K36
        bne     KB1
KBG:    ldy     #FB_K36BG
KB1:    sta     FNRSEL+FH_BDL
        stx     FNRSEL+FH_BCNT
        lda     #0
        sta     FNRSEL+FH_BDH
        tya
        ldy     FNBGEN
        sta     FNRSEL+FH_BGO
        jmp     LANDED

        INCLUDE "poll.inc"
SCRL:   DB      R_TITLE&255,R_NAME&255,R_LIST&255,R_ROOM&255,R_BOARD&255
        DB      M_CONN&255,M_LOST&255,M_NOANS&255,M_NOROOM&255,M_FULL&255,M_VER&255,M_NONE&255
SCRH:   DB      R_TITLE>>8,R_NAME>>8,R_LIST>>8,R_ROOM>>8,R_BOARD>>8
        DB      M_CONN>>8,M_LOST>>8,M_NOANS>>8,M_NOROOM>>8,M_FULL>>8,M_VER>>8,M_NONE>>8
R_TITLE: DB     0,2,C_TEXT,"F U J I N E T   F 1   R A C E R",0
        DB      2,5,C_HEAD,"EIGHT DRIVERS, ANY MACHINE",0
        DB      4,3,C_TEXT,"A QUALIFYING LAP FOR THE GRID,",0
        DB      5,11,C_TEXT,"THEN THE RACE.",0
        DB      7,3,C_TEXT,"STICK: STEER.  BUTTON: BRAKE.",0
        DB      8,1,C_TEXT,"UP: A LOWER GEAR.  DOWN: A HIGHER.",0
        DB      9,7,C_TEXT,"THE GAS IS ALWAYS ON.",0
        DB      12,10,C_HILITE,"PRESS THE BUTTON",0
        DB      $FF
R_NAME: DB      0,9,C_TEXT,"WHAT'S YOUR NAME?",0
        DB      5,0,C_TEXT," A  B  C  D  E  F  G  H  I  J  K  L",0
        DB      7,0,C_TEXT," M  N  O  P  Q  R  S  T  U  V  W  X",0
        DB      9,0,C_TEXT," Y  Z  0  1  2  3  4  5  6  7  8  9",0
        DB      11,12,C_TEXT,"OK    DEL",0
        DB      13,1,C_HEAD,"STICK: PICK A LETTER  BUTTON: TAKE",0
        DB      $FF
R_LIST: DB      0,12,C_TEXT,"PICK A ROOM",0
        DB      2,2,C_HEAD,"ROOM     CIRCUIT      IN",0
        DB      13,2,C_HEAD,"STICK, THEN BUTTON   RESET: BACK",0
        DB      $FF
R_ROOM: DB      13,0,C_HEAD,"STICK: PICK, CHANGE   RESET: LEAVE",0
        DB      $FF
R_BOARD: DB     $FF
M_CONN: DB      0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,9,C_HEAD,"CALLING THE SERVER",0
        DB      $FF
M_LOST: DB      0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,10,C_HEAD,"CONNECTION LOST",0
        DB      8,11,C_TEXT,"TRYING AGAIN",0
        DB      $FF
M_NOANS: DB     0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,5,C_HEAD,"NO ANSWER FROM THE SERVER",0
        DB      12,10,C_HILITE,"PRESS THE BUTTON",0
        DB      $FF
M_NOROOM: DB    0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,11,C_HEAD,"NO SUCH ROOM",0
        DB      12,10,C_HILITE,"PRESS THE BUTTON",0
        DB      $FF
M_FULL: DB      0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,10,C_HEAD,"THE ROOM IS FULL",0
        DB      12,10,C_HILITE,"PRESS THE BUTTON",0
        DB      $FF
M_VER:  DB      0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,4,C_HEAD,"THIS GAME IS TOO OLD FOR THE",0
        DB      7,8,C_HEAD,"SERVER: UPDATE IT",0
        DB      12,10,C_HILITE,"PRESS THE BUTTON",0
        DB      $FF
M_NONE: DB      0,10,C_TEXT,"FUJINET F1 RACER",0
        DB      6,11,C_HEAD,"ONE MOMENT",0
        DB      $FF
        IF      * > K36BACK
        ERROR   "the bank runs into $17FD, where the kernel comes back"
        ENDIF
        ORG     K36BACK
        jmp     DLBACK
        END
