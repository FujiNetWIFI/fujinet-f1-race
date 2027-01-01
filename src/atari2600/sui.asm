; sui.asm -- what the screens of words do: the stick and the button on each,
; and the rows of them that change. Its turn comes after each step of the
; link's (snet.asm MAIN), and it goes back there. A screen is asked for in
; SNW; its rows in DUE, a bit each, and they are drawn one a turn, when no
; transaction is out (the cartridge takes a row only then).
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
BKSELF  EQU     BKUI
UP      EQU     XL              ; what was pushed
KOK     EQU     36
KDEL    EQU     37

        ORG     $1000
        lda     MENT
        cmp     #ENRESUME
        bne     UE1
        jmp     PRESUME
UE1:    cmp     #ENFRET
        bne     UE2
        ldx     FSS
        txs
        rts
DSTART:
UE2:
UI:     jsr     POLL
        lda     PADE
        sta     UP
        lda     #0
        sta     PADE
        bit     NSTATE          ; the link is gone?
        bpl     UI1
        bit     NF2             ; (and no other is asked for)
        bmi     UI1
        lda     SNW
        cmp     #SN_LIST
        bcc     UI1
        cmp     #SN_MSG
        bne     UI0
        lda     MSGN
        bne     UI1             ; (said already)
        lda     #MS_NOANS
        bne     UI0A
UI0:    lda     #MS_LOST
        ldx     MFRAME
        stx     UTM
UI0A:   jsr     TOMSG
UI1:    lda     UP              ; (what is pushed waits while a transaction is
        beq     UI1A            ;   out: a mark is a cell, which the cartridge
        lda     NSTATE          ;   would not take)
        beq     UI1A
        bmi     UI1A
        lda     UP
        ora     PADE
        sta     PADE
        lda     NF2
        ora     #NF2_HOLD
        sta     NF2
        jmp     UGO
UI1A:   lda     SN              ; the stick, on the screen that is up
        beq     UI2
        cmp     SNW
        bne     UI2
        asl     a
        tax
        lda     DOES-1,x
        pha
        lda     DOES-2,x
        pha
        rts                     ; (and they come back to UI2 by UDID)
UDID:   jsr     POLL
UI2:    lda     SN              ; is there anything to draw?
        cmp     SNW
        bne     UI3
        lda     JOB
        ora     DUE
        ora     DUE+1
        bne     UI3
        lda     NF2             ; no: the link may speak
        and     #~NF2_HOLD&255
        sta     NF2
UGO:    lda     #ENMAIN
        sta     MENT
        lda     #BKNET
        jmp     MGOTO
UI3:    jsr     POLL
        lda     NF2
        ora     #NF2_HOLD
        sta     NF2
        lda     NSTATE          ; (when nothing is out)
        beq     UI4
        bpl     UGO
UI4:    lda     JOB             ; the keys: their bank, which goes on to the link's
        beq     UI5
        ldx     #0
        stx     JOB
        sta     MENT
        lda     #BKID
        jmp     MGOTO
UI5:    lda     SN
        cmp     SNW
        beq     UI6
        lda     #ENPAINT        ; the screen
        sta     MENT
        jsr     UFAR
        ldx     SN              ; its rows, and what it begins with
        lda     DUE0-1,x
        sta     DUE
        lda     DUE1-1,x
        sta     DUE+1
        lda     #0
        cpx     #SN_ROOM
        bne     UI5C
        ldy     CUR             ; (where it was, but for the board's count)
        cpy     #NSETTINGS+1
        bcc     UI5A
        sta     CUR
        bcs     UI5A
UI5C:   sta     CUR
        cpx     #SN_LIST
        bne     UI5B
        sta     WS+1
        lda     NF2
        ora     #NF2_LIST
        sta     NF2
        bne     UGO
UI5B:   cpx     #SN_BOARD       ; (the names and the table, asked for)
        bne     UGO
UI5A:   lda     NF
        ora     #NF_ROOM
        sta     NF
        jmp     UGO
UFAR:   lda     #BKSCR
UFAR1:  tsx
        stx     FSS
        jmp     MGOTO
; a row
UI6:    ldx     #0
        lda     DUE
        bne     UI7
        ldx     #8
        lda     DUE+1
UI7:    lsr     a
        bcs     UI8
        inx
        bne     UI7
UI8:    stx     U1
        cpx     #8
        bcs     UI9
        lda     BITS,x
        eor     DUE
        sta     DUE
        bcc     UI10
UI9:    lda     BITS-8,x
        eor     DUE+1
        sta     DUE+1
UI10:   lda     U1
        jsr     RBEG
        lda     SN
        cmp     #SN_ROOM
        beq     UI11
        cmp     #SN_NAME
        beq     UI12
        cmp     #SN_BOARD
        beq     UI13
        jmp     UGO
UI11:   jsr     RROOM
        jmp     UGO
UI12:   jsr     RNAME
        jmp     UGO
UI13:   lda     #ENRBRD         ; (the board's are in the keys' bank)
        sta     MENT
        lda     #BKID
        jsr     UFAR1
        jmp     UGO
DOES:   DW      DTITLE-1,DNAME-1,DLIST-1,DROOM-1,DBOARD-1,DMSG-1
DUE0:   DB      0,$08,0,$BD,$05,0
DUE1:   DB      0,0,0,$1F,$10,0
BITS:   DB      1,2,4,8,16,32,64,128

TOMSG:  sta     MSGN
        lda     #SN_MSG
        sta     SNW
        lda     #0
        sta     SN
        sta     DUE
        sta     DUE+1
        rts
; CONN -- a connection is wanted, for the list (A 1) or the room (2)
CONN:   sta     LGO
        lda     NF2
        ora     #NF2_OPEN
        sta     NF2
        lda     #MS_CONN
        beq     TOMSG
; LEAVE -- the room is left: no key for it, no connection
LEAVE:  lda     #ENCLR
        sta     JOB
        lda     BFL
        and     #1
        sta     BFL
        lda     #1
        jmp     CONN

; ---------------------------------------------------------------- the title
DTITLE: lda     UP
        and     #PI_F
        beq     DT9
        lda     BFL
        lsr     a
        bcs     DT1
        lda     #SN_NAME
        sta     SNW
DT9:    jmp     UDID
DT1:    jsr     DGO
        jmp     UDID
DGO:    lda     BFL             ; the room, if it is known, or the list
        and     #2
        bne     DG1
        lda     #1
DG1:    jmp     CONN

; ---------------------------------------------------------------- a message
DMSG:   lda     MSGN
        beq     DM8             ; (calling)
        cmp     #MS_LOST
        bne     DM1
        sec                     ; two seconds, and again
        lda     MFRAME
        sbc     UTM
        cmp     #120
        bcc     DM8
        lda     LGO
        bne     DM2
DM1:    lda     UP
        and     #PI_F
        beq     DM8
        lda     MSGN
        cmp     #MS_NOROOM
        bcc     DM3
        jsr     LEAVE           ; (that room will not do)
        jmp     UDID
DM2:    jsr     CONN
        jmp     UDID
DM3:    jsr     DGO
        jmp     UDID
DM8:    lda     UP
        and     #PI_X
        beq     DM9
        jsr     LEAVE
DM9:    jmp     UDID

; ---------------------------------------------------------------- the list
DLIST:  lda     UP
        and     #PI_X
        beq     DL1
        lda     NF2
        ora     #NF2_BYE
        sta     NF2
        lda     #SN_TITLE
        sta     SNW
        jmp     UDID
DL1:    lda     WS+1
        beq     DL9
DL2:    lda     UP
        and     #PI_F
        bne     DL5
        ldx     CUR
        lda     UP
        lsr     a
        bcc     DL3
        dex
        bpl     DL4
DL3:    lsr     a
        bcc     DL9
        ldx     CUR
        inx
        cpx     WS+1
        bcs     DL9
DL4:    txa
        pha
        lda     #' '
        jsr     LMARK
        pla
        sta     CUR
        lda     #'>'
        jsr     LMARK
DL9:    jmp     UDID
DL5:    lda     #ENSVR          ; that one: its key, and in
        sta     JOB
        lda     BFL
        ora     #2
        sta     BFL
        lda     #2
        sta     LGO
        lda     NF
        ora     #NF_HELLO
        sta     NF
        lda     #MS_CONN
        jsr     TOMSG
        jmp     UDID
; LMARK -- character A before the list's row CUR
LMARK:  pha
        clc
        lda     CUR
        adc     #ROWS0
        tax
        pla
        ldy     #0
; CELL -- character A at row X, column Y
CELL:   sta     FNRSEL+FH_BSL
        lda     #0
        sta     FNRSEL+FH_BSH
        sta     FNRSEL+FH_BCNT
        tya
        clc
        adc     T36L,x
        sta     FNRSEL+FH_BDL
        lda     #0
        adc     T36H,x
        sta     FNRSEL+FH_BDH
        ldy     FNBGEN
        lda     #FB_TCELL
        sta     FNRSEL+FH_BGO
        jmp     LANDED
T36L:   DB      0,36,72,108,144,180,216,252,288&255,324&255,360&255,396&255,432&255,468&255
T36H:   DB      0,0,0,0,0,0,0,0,1,1,1,1,1,1

; ---------------------------------------------------------------- the name
; 36 keys and OK and DEL: the stick goes about them, the button takes one
DNAME:  lda     CUR             ; (the mark goes up with the name's row)
        sta     U2
        lda     UP
        and     #PI_F
        bne     DN5
        ldx     U2
        lda     UP
        lsr     a
        bcs     DNU
        lsr     a
        bcs     DND
        lsr     a
        bcs     DNL
        lsr     a
        bcc     DN9
        cpx     #KDEL           ; right
        bcs     DN9
        inx
        bcc     DN3
DNL:    dex
        bpl     DN3
        bmi     DN9
DNU:    txa
        sec
        sbc     #12
        bcs     DN2
        bcc     DN9
DND:    txa
        cmp     #KOK
        bcs     DN9
        adc     #12
        cmp     #KOK
        bcc     DN2
        lda     #KOK
DN2:    tax
DN3:    txa
        pha
        lda     #' '
        jsr     NMARKS
        pla
        sta     CUR
        lda     #1
        jsr     NMARKS
DN9:    jmp     UDID
DN5:    ldx     #0              ; the name's length
DN6:    lda     NAMEP,x
        beq     DN7
        inx
        cpx     #NAME_LEN
        bne     DN6
DN7:    lda     U2
        cmp     #KOK
        beq     DNOK
        cmp     #KDEL
        bne     DN8
        dex
        bmi     DN9
        lda     #0
        beq     DNP
DN8:    cpx     #NAME_LEN
        bcs     DN9
        tay
        lda     KCHARS,y
DNP:    sta     FNRSEL+FH_BSL
        txa
        clc
        adc     #NAMEP&255
        sta     FNRSEL+FH_BDL
        lda     #0
        sta     FNRSEL+FH_BDH
        ldy     FNBGEN
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
        jsr     LANDED
        lda     #8
        sta     DUE
        bne     DN9
DNOK:   cpx     #1
        bcc     DN9
        lda     #ENSVN
        sta     JOB
        lda     BFL
        ora     #1
        sta     BFL
        jsr     DGO
        jmp     DN9
; NMARKS -- key CUR's marks: A ' ', or brackets (1)
NMARKS: sta     U3
        lda     CUR
        cmp     #KOK
        bcs     NM3
        ldx     #5
NM1:    cmp     #12
        bcc     NM2
        sbc     #12
        inx
        inx
        bne     NM1
NM2:    sta     U2              ; (three columns a key)
        asl     a
        adc     U2
        tay
        lda     #2
        bne     NM4
NM3:    beq     NM3B
        ldx     #11
        ldy     #17
        lda     #4
        bne     NM4
NM3B:   ldx     #11
        ldy     #11
        lda     #3
NM4:    sta     U2
        sty     TV
        stx     TV+1
        lda     #'['
        jsr     NM5
        clc
        lda     TV
        adc     U2
        sta     TV
        lda     #']'
NM5:    ldx     U3
        cpx     #' '
        bne     NM6
        txa
NM6:    ldy     TV
        ldx     TV+1
        jmp     CELL
RNAME:  lda     #14
        jsr     PADTO
        ldx     #0
RN1:    lda     NAMEP,x
        bne     RN2
        lda     #'-'
RN2:    jsr     CH
        inx
        cpx     #NAME_LEN
        bne     RN1
        lda     #C_HILITE
        jsr     ROWUP
        lda     #1
        jmp     NMARKS
KCHARS: DB      "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

; ---------------------------------------------------------------- the room
DROOM:  lda     UP
        and     #PI_X
        beq     DR1
DRX:    jsr     LEAVE
        jmp     UDID
DR1:    lda     PHASE           ; (a race is on: nothing to do here)
        bne     DR9
        lda     NF
        and     #NF_HOST
        beq     DR9
        lda     UP
        beq     DR9
        ldx     CUR
        lsr     a
        bcc     DR2
        dex
        bpl     DR3
        bmi     DR9
DR2:    lsr     a
        bcc     DR4
        inx
        cpx     #NSETTINGS+1
        bcs     DR9
DR3:    stx     U1              ; to another row: both again
        ldx     CUR
        jsr     RAGAIN
        ldx     U1
        stx     CUR
        jsr     RAGAIN
DR9:    jmp     UDID
DR4:    lda     ACTN            ; (an action waits to go still)
        bne     DR9
        cpx     #NSETTINGS
        beq     DRGO
        cpx     #SET_TRACK
        beq     DRTR
        lda     UP
        and     #PI_L
        bne     DR6
        lda     WS,x            ; more; past the most the button begins again
        cmp     MOST,x
        bcc     DR5
        lda     UP
        and     #PI_F
        beq     DR9
        lda     LEAST,x
        bcs     DR7
DR5:    adc     #1
        bne     DR7
DR6:    lda     LEAST,x
        cmp     WS,x
        bcs     DR9
        lda     WS,x
        sbc     #0              ; (the carry is clear: less one)
DR7:    sta     WS,x
        sta     ACTB
        stx     ACTA
        lda     #ACT_SET
        sta     ACTN
        jsr     RAGAIN
        jmp     UDID
DRTR:   ldy     #1              ; the circuit after this one, or the one before
        lda     UP
        and     #PI_L
        beq     DRT1
        dey
DRT1:   sty     ACTB
        stx     ACTA
        lda     #ACT_STEP
        sta     ACTN
        bne     DR9
DRGO:   lda     UP
        and     #PI_F
        beq     DR9
        lda     NF
        and     #NF_TRACK
        beq     DR9
        lda     #ACT_START
        sta     ACTN
        bne     DR9
MOST:   DB      0,20,7,2,1
LEAST:  DB      0,1,0,0,0
; RAGAIN -- setting X's row is due
RAGAIN: cpx     #0
        bne     RA1
        lda     DUE
        ora     #$80
        sta     DUE
        rts
RA1:    lda     BITS-1,x
        ora     DUE+1
        sta     DUE+1
        rts

; row U1 of the room
RROOM:  lda     U1
        bne     RR1
        lda     #W_TITLE-STR
        jsr     SAY
        lda     #27
        jsr     PADTO
        ldx     #0
RR0:    lda     ROOMP,x
        beq     RR0A
        jsr     CHU
        inx
        cpx     #ROOM_LEN
        bne     RR0
RR0A:   lda     #C_TEXT
        jmp     ROWUP
RR1:    sec
        sbc     #2
        cmp     #4
        bcs     RR3
        pha                     ; two seats
        jsr     SEAT
        lda     #18
        jsr     PADTO
        pla
        adc     #3              ; (PADTO leaves the carry set)
        jsr     SEAT
        lda     #C_TEXT
        jmp     ROWUP
RR3:    sbc     #5              ; a setting (0-4), or the start
        sta     U2
        tax
        ldy     #C_TEXT
        lda     NF
        and     #NF_HOST
        beq     RR4
        cpx     CUR
        bne     RR4
        ldy     #C_HILITE
RR4:    sty     U3
        cpx     #NSETTINGS
        beq     RR10
        lda     #' '
        cpy     #C_HILITE
        bne     RR5
        lda     #'>'
RR5:    jsr     CH
        jsr     SPC
        ldx     U2
        lda     SETN,x
        jsr     SAYB
        lda     #16
        jsr     PADTO
        ldx     U2
        beq     RTRK
        lda     WS,x
        cpx     #SET_SKILL
        beq     RSKL
        cpx     #SET_QUALIFY
        beq     RQUAL
        jsr     NUM
RR9:    lda     U3
        jmp     ROWUP
RSKL:   tax
        lda     SKN,x
        bne     RR8B
RQUAL:  tax
        lda     QN,x
RR8B:   jsr     SAYB
        jmp     RR9
RR8:    jsr     SAY
        jmp     RR9
RTRK:   lda     NF
        and     #NF_TRACK
        bne     RT1
        lda     #W_DOTS-STR
        ldx     TATV            ; (all of it is here, and it is not held: too long)
        cpx     TLENV
        bne     RR8
        ldx     TATV+1
        cpx     TLENV+1
        bne     RR8
        lda     #W_LONG-STR
        bne     RR8
RT1:    ldx     #0
RT2:    lda     TRKNM,x
        and     #$7F
        jsr     CHU
        inx
        cpx     #TRACK_NAME
        bne     RT2
        beq     RR9
RR10:   lda     PHASE           ; the last: start, or who does
        bne     RR12
        lda     NF
        and     #NF_HOST
        beq     RR11
        lda     #11
        jsr     PADTO
        lda     #W_START-STR
        bne     RR8
RR11:   lda     #5
        jsr     PADTO
        lda     #W_HOSTS-STR
        bne     RR8
RR12:   lda     #3
        jsr     PADTO
        lda     #W_ISON-STR
        bne     RR8
TATV    EQU     ROWX            ; (lvars.inc's TAT, TLEN)
TLENV   EQU     ROWX+2

; SEAT -- seat A: its number, its name, what it is
SEAT:   sta     U2
        clc
        adc     #'1'
        jsr     CH
        jsr     SPC
        lda     U2
        jsr     SEATX
        lda     RSEATS,x
        lsr     a
        bcs     SE1
        lda     #'-'
        jmp     CH
SE1:    sta     U3              ; (its flags, one down)
        jsr     NAME
        lda     ROT
        cmp     #18
        lda     #11
        bcc     SE2
        lda     #29
SE2:    jsr     PADTO
        ldx     #W_YOU-STR
        lda     U2
        cmp     MYSEAT
        beq     SE3
        ldx     #W_HOST-STR
        lda     U3
        and     #SEAT_HOST/2
        bne     SE3
        ldx     #W_BOT-STR
        lda     U3
        and     #SEAT_BOT/2
        beq     SE9
SE3:    txa
        jmp     SAY
SE9:    rts
; ---------------------------------------------------------------- the board
DBOARD: lda     UP
        and     #PI_X
        beq     DB9
        jmp     DRX
DB9:    jmp     UDID
; ---------------------------------------------------------------- a row
SAYB:   tax                     ; (and at STRB+A)
SB1:    lda     STRB,x
        beq     SB9
        jsr     CH
        inx
        bne     SB1
SB9:    rts
        INCLUDE "poll.inc"
        INCLUDE "rows.inc"
STR:
W_TITLE: DB     "FUJINET F1 RACER      ROOM",0
W_DOTS: DB      "...",0
W_LONG: DB      "TOO LONG A LAP",0
W_YOU:  DB      "YOU",0
W_HOST: DB      "HOST",0
W_BOT:  DB      "GAME",0
W_START: DB     "START THE RACE",0
W_HOSTS: DB     "THE HOST STARTS THE RACE",0
W_ISON: DB      "A RACE IS ON: YOU'RE IN THE NEXT",0
        IF      *-STR > 255
        ERROR   "the words are out of SAY's reach"
        ENDIF
STRB:
W_CIRC: DB      "CIRCUIT",0
W_LAPS: DB      "LAPS",0
W_CARS: DB      "OTHER CARS",0
W_SKILL: DB     "THEIR SKILL",0
W_QLAP: DB      "QUALIFYING",0
W_STEAD: DB     "STEADY",0
W_QUICK: DB     "QUICK",0
W_FAST: DB      "FAST",0
W_QNO:  DB      "NONE",0
W_QYES: DB      "A LAP FOR THE GRID",0
SETN:   DB      W_CIRC-STRB,W_LAPS-STRB,W_CARS-STRB,W_SKILL-STRB,W_QLAP-STRB
SKN:    DB      W_STEAD-STRB,W_QUICK-STRB,W_FAST-STRB
QN:     DB      W_QNO-STRB,W_QYES-STRB
        END
