; sid.asm -- who we are and where: the keys the FujiNet keeps (the lobby's:
; creator 1, app 1). Key 0 is the player's name, every game's; key 0x16 is
; "tcp://host:port/?table=room". Each of these asks the FujiNet and waits
; for it; the frames go on (poll.inc).
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
BKSELF  EQU     BKID
KEYNAME EQU     0
KEYROOM EQU     $16
RLEN    EQU     XL              ; a key's value: how long,
RI      EQU     XH              ;   letters taken of it
RKEY    EQU     DL
RMODE   EQU     DH
VAL     EQU     FNRPLY+2
        ORG     $1000
        lda     MENT
        cmp     #ENRESUME
        bne     IE1
        jmp     PRESUME
IE1:    cmp     #ENHOST
        bne     IE2
        ldx     FSS             ; (the link's bank calls for this one)
        txs
        jsr     HOSTP
        lda     #ENFRET
        bne     IEX
DSTART:
IE2:    cmp     #ENFTAB
        bne     IE2A
        ldx     FSS             ; (and for these)
        txs
        jsr     FTABLE
IEF:    lda     #ENFRET
        bne     IEX
IE2A:   cmp     #ENFLIST
        bne     IE2B
        ldx     FSS
        txs
        jsr     FLIST
        jmp     IEF
IE2B:   cmp     #ENRBRD
        bne     IE2C
        ldx     FSS
        txs
        jsr     RBOARD
        lda     #ENFRET
        sta     MENT
        lda     #BKUI
        jmp     MGOTO
IE2C:    cmp     #ENSVN
        bne     IE3
        jsr     SVNAME
        jmp     IE9
IE3:    cmp     #ENSVR
        bne     IE4
        jsr     SVROOM
        jmp     IE9
IE4:    cmp     #ENCLR
        bne     IDENT
        lda     #0
        jsr     SVKEY
IE9:    lda     #ENMAIN
IEX:    sta     MENT
        lda     #BKNET
        jmp     MGOTO

; the start: nothing is known, and no link
IDENT:  ldx     #ROWX+49-ROWX
        lda     #0
ID1:    sta     ROWX,x
        dex
        bpl     ID1
        ldx     #UTM-UBASE
ID2:    sta     UBASE,x
        dex
        bpl     ID2
        sta     JOB
        sta     UCUE
        sta     PHASE
        sta     RPOS
        sta     REND
        sta     RREV
        lda     #NF_WORDS
        sta     NF
        lda     #NS_DEAD
        sta     NSTATE
        sta     PAD
        sta     MYSEAT
        jsr     P3              ; no name, no room, no circuit's name
        ldx     #28
        lda     #0
ID3:    sta     FNRSEL+FH_PATHC
        dex
        bne     ID3
        ldx     #NAMEP&255
        ldy     #28
        jsr     P3OUT
        ; the name: its letters and digits, the first eight, capitals
        lda     #KEYNAME
        jsr     AKREAD
        bcs     ID5
        jsr     P3
        ldx     #0
ID4:    jsr     POLL
        cpx     RLEN
        bcs     ID4A
        lda     VAL,x
        beq     ID4A
        jsr     UPPER
        jsr     TAKE
        inx
        bne     ID4
ID4A:   ldx     #NAMEP&255
        ldy     #1
        jsr     P3NAME
ID5:    ; the room: what is after the '='
        lda     #KEYROOM
        jsr     AKREAD
        bcs     ID8
        jsr     P3
        ldx     #0
ID6:    jsr     POLL
        cpx     RLEN
        bcs     ID8
        lda     VAL,x
        inx
        cmp     #'='
        bne     ID6
ID7:    jsr     POLL
        cpx     RLEN
        bcs     ID7A
        lda     VAL,x
        jsr     TAKE
        bcs     ID7A
        inx
        bne     ID7
ID7A:   ldx     #ROOMP&255
        ldy     #2
        jsr     P3NAME
ID8:    lda     #SN_TITLE
        ldx     BFL
        cpx     #3
        bne     ID9
        lda     #2              ; both: straight in
        sta     LGO
        lda     #NF2_OPEN
        sta     NF2
        lda     #SN_MSG         ; (MSGN 0: calling)
ID9:    sta     SNW
        jmp     IE9

; P3 -- path buffer 3 selected and empty. TAKE -- a letter or a digit, A,
; into it, eight at the most (the carry set: it is neither)
P3:     lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        sta     RI
        rts
TAKE:   cmp     #'0'
        bcc     TK8
        cmp     #'9'+1
        bcc     TK1
        pha
        and     #$DF
        cmp     #'A'
        bcc     TK7
        cmp     #'Z'+1
        bcs     TK7
        pla
TK1:    ldy     RI
        cpy     #8
        bcs     TK9
        sta     FNRSEL+FH_PATHC
        inc     RI
TK9:    clc
        rts
TK7:    pla
TK8:    sec
        rts
UPPER:  cmp     #'a'
        bcc     UP9
        cmp     #'z'+1
        bcs     UP9
        and     #$DF
UP9:    rts
; P3NAME -- what was taken, filled out to eight, to page 0's X; BFL bit Y if
; there was any
P3NAME: lda     RI
        beq     PN9
        tya
        ora     BFL
        sta     BFL
PN1:    lda     RI
        cmp     #8
        bcs     PN2
        lda     #0
        sta     FNRSEL+FH_PATHC
        inc     RI
        bne     PN1
PN2:    ldy     #8
; P3OUT -- Y bytes of it to page 0's X on
P3OUT:  stx     FNRSEL+FH_BDL
        sty     FNRSEL+FH_BCNT
        lda     #0
        sta     FNRSEL+FH_BDH
        sta     FNRSEL+FH_BSL
        sta     FNRSEL+FH_BSH
        ldy     FNBGEN
        lda     #FB_PPOKE
        sta     FNRSEL+FH_BGO
        jmp     LANDED
PN9:    rts

; HOSTP -- "host:port/" into path buffer 3: the key's, or the game's own
HOSTP:  lda     #KEYROOM
        jsr     AKREAD
        bcs     HO8
        lda     RLEN
        cmp     #5
        bcc     HO8
        jsr     P3
        ldx     #0              ; after "://", if there is one
HO1:    jsr     POLL
        cpx     RLEN
        bcs     HO2
        lda     VAL,x
        cmp     #'/'
        bne     HO1A
        cmp     VAL+1,x
        bne     HO1A
        inx
        inx
        bne     HO3
HO1A:   inx
        bne     HO1
HO2:    ldx     #0
HO3:    jsr     POLL
        cpx     RLEN
        bcs     HO5
        lda     VAL,x
        beq     HO5
        cmp     #'/'
        beq     HO5
        cmp     #'?'
        beq     HO5
        cmp     #':'
        bne     HO4
        inc     RI              ; (a port)
HO4:    sta     FNRSEL+FH_PATHC
        inx
        bne     HO3
HO5:    txa
        beq     HO8
        lda     RI
        bne     HO7
        tax
HO6:    lda     DEFPORT,x
        beq     HO7
        sta     FNRSEL+FH_PATHC
        inx
        bne     HO6
HO7:    lda     #'/'
        sta     FNRSEL+FH_PATHC
        rts
HO8:    jsr     P3
        ldx     #0
HO9:    lda     DEFHOST,x
        beq     HO10
        sta     FNRSEL+FH_PATHC
        inx
        bne     HO9
HO10:   rts

; SVNAME -- the name kept
SVNAME: lda     #KEYNAME
        ldx     #AKMWR
        jsr     AKOPEN
        bcs     SVN9
        lda     #FCAKWR
        jsr     AKBEG
        ldx     #0
SVN1:   lda     NAMEP,x
        beq     SVN2
        sta     FNTX
        inx
        cpx     #NAME_LEN
        bne     SVN1
SVN2:   jsr     AKGO
        jmp     AKCLOSE
SVN9:   rts
; SVROOM -- the list's row CUR is our room: its id, and the key
SVROOM: jsr     P3
        lda     CUR
        asl     a
        asl     a
        asl     a
        tax
        ldy     #8
SVR1:   lda     ROOMD,x
        sta     FNRSEL+FH_PATHC
        inx
        dey
        bne     SVR1
        ldx     #ROOMP&255
        ldy     #8
        jsr     P3OUT
        lda     #1
; SVKEY -- the server's key: with the room (A 1), or without (0)
SVKEY:  sta     RI
        pha
        jsr     HOSTP
        lda     #KEYROOM
        ldx     #AKMWR
        jsr     AKOPEN
        pla
        bcs     SVN9
        pha
        lda     #FCAKWR
        jsr     AKBEG
        ldx     #0
SVK1:   lda     URLA,x
        beq     SVK2
        sta     FNTX
        inx
        bne     SVK1
SVK2:   lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_TXRAW
        sta     FNRSEL+FH_PATHO
        pla
        beq     SVN2
        ldx     #0
SVK3:   lda     URLB,x
        beq     SVK4
        sta     FNTX
        inx
        bne     SVK3
SVK4:   ldx     #0
SVK5:   lda     ROOMP,x
        beq     SVN2
        sta     FNTX
        inx
        cpx     #ROOM_LEN
        bne     SVK5
        beq     SVN2
URLA:   DB      "tcp://",0
URLB:   DB      "?table=",0
DEFPORT: DB     ":9918",0

; ---------------- the FujiNet's keys ----------------
; AKREAD -- key A read: its value at VAL, RLEN long. The carry set: there is none
AKREAD: ldx     #AKMRD
        jsr     AKOPEN
        bcs     AR9
        lda     #FCAKRD
        jsr     AKBEG
        jsr     AKGO
        bcs     AR8
        lda     FNRPLY+1
        bne     AR8
        lda     FNRPLY
        beq     AR8
        sta     RLEN
        ; (the close's reply would take its place: it is closed by the next open)
        clc
        rts
AR8:    jsr     AKCLOSE
        sec
AR9:    rts
; AKOPEN -- key A, to read or to write (X). The carry set: no
AKOPEN: sta     RKEY
        stx     RMODE
        lda     #FCAKOPN
        jsr     AKBEG
        lda     #AKCREAT
        sta     FNTX
        lda     #0
        sta     FNTX
        lda     #AKAPP
        sta     FNTX
        lda     RKEY
        sta     FNTX
        lda     RMODE
        sta     FNTX
        lda     #0
        sta     FNTX
        jmp     AKGO
AKCLOSE: lda    #FCAKCLS
        jsr     AKBEG
; AKGO -- off, and its answer waited for, four seconds. The carry set: no good
AKGO:   ldx     FNACKS
        inx
        bne     AG1
        inx
AG1:    stx     FNSEQ
        txa
        ldx     #FR_SEQ
        jsr     RW
        lda     MFRAME
        sta     UTM
AG2:    jsr     POLL
        lda     FNACKS
        cmp     FNSEQ
        beq     AG3
        sec
        lda     MFRAME
        sbc     UTM
        cmp     #240
        bcc     AG2
        rts
AG3:    lda     FNERR
        bne     AG8
        lda     FNRCMD
        cmp     #$06
        bne     AG8
        clc
        rts
AG8:    sec
        rts
; AKBEG -- command A to the FujiNet itself, no parameters
AKBEG:  tay
        lda     #FNDEVF
        ldx     #FR_DEV
        jsr     RW
        tya
        ldx     #FR_CMD
        jsr     RW
        lda     #0
        ldx     #FR_NPAR
        jsr     RW
        lda     #0
        ldx     #FR_DRST
RW:     sta     FNRSEL,x
        sta     FNCMT
        rts
NS_DEAD EQU     $FF
; ---------------- the board and the list of rooms ----------------
; a room that came: which, of how many, its id, its circuit, how many are in
; it, what it is doing
FLIST:  lda     SN
        cmp     #SN_LIST
        beq     FAR3
        jmp     FL9
FAR3:
        jsr     GET
        cmp     #10
        bcc     FAR2
        jmp     FL9
FAR2:
        sta     U2
        jsr     GET
        cmp     #10
        bcc     FL0
        lda     #10
FL0:    sta     WS+1
        lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        clc
        lda     U2
        adc     #ROWS0
        jsr     RBEG
        lda     #' '
        ldx     U2
        cpx     CUR
        bne     FL1
        lda     #'>'
FL1:    jsr     CH
        jsr     SPC
        ldx     #8
FL2:    jsr     GET
        sta     FNRSEL+FH_PATHC
        jsr     CHU
        dex
        bne     FL2
        jsr     SPC
        ldx     #12
FL3:    jsr     GET
        jsr     CHU
        dex
        bne     FL3
        lda     #24
        jsr     PADTO
        jsr     GET
        ora     #'0'
        jsr     CH
        lda     #26
        jsr     PADTO
        jsr     GET
        and     #7
        tax
        lda     PHN,x
        jsr     SAY
        lda     #C_TEXT
        jsr     ROWUP
        lda     U2              ; its id, kept
        asl     a
        asl     a
        asl     a
        adc     #ROOMD&255
        sta     FNRSEL+FH_BDL
        lda     #1
        sta     FNRSEL+FH_BDH
        lda     #0
        sta     FNRSEL+FH_BSL
        sta     FNRSEL+FH_BSH
        lda     #8
        sta     FNRSEL+FH_BCNT
        ldy     FNBGEN
        lda     #FB_PPOKE
        sta     FNRSEL+FH_BGO
        jmp     LANDED
FL9:    rts

RBOARD: ldx     U1
        beq     RB1
        cpx     #2
        bne     RB3
        lda     #W_BHEAD-STR
        jsr     SAY
RB0:    lda     #C_HEAD
        jmp     ROWUP
RB3:    cpx     #12
        beq     FAR4
        jmp     FT9
FAR4:
        lda     #4
        jsr     PADTO
        ldx     #W_TOROOM-STR
        lda     PHASE
        cmp     #PH_RESULTS
        beq     RB00
        ldx     #W_TOGRID-STR
RB00:   txa
        jsr     SAY
        jmp     RB0
RB1:    lda     #13
        jsr     PADTO
        ldx     #W_RESULT-STR
        lda     PHASE
        cmp     #PH_RESULTS
        beq     RB2
        ldx     #W_QUALI-STR
RB2:    txa
        jsr     SAY
        lda     #C_TEXT
        jmp     ROWUP
; a table that came: rev, phase, how many; of each, in order: its seat (bit 7:
; home), laps done, best lap, the whole of it
FTABLE: lda     SN              ; (one comes on joining a room too)
        cmp     #SN_BOARD
        beq     FTA
        rts
FTA:
        jsr     GET
        jsr     GET
        sta     UTM
        jsr     GET
        sta     WS
        lda     #0
        sta     CUR
FT1:    lda     CUR
        cmp     WS
        bcc     FAR6
        jmp     FT9
FAR6:
        adc     #ROWS0
        jsr     RBEG
        clc
        lda     CUR
        adc     #'1'
        jsr     CH
        jsr     SPC
        jsr     GET
        sta     U1              ; (bit 7: home)
        and     #7
        sta     WS+2
        jsr     SEATX
        jsr     NAME
        jsr     GET
        sta     WS+3            ; laps done
        lda     #12
        jsr     TIMEAT          ; the best lap
        lda     #22
        ldx     UTM
        cpx     #PH_QDONE+1
        bcs     FT2
        jsr     GET             ; (qualifying: there is only that)
        jsr     GET
        jsr     GET
        jmp     FT5
FT2:    bit     U1
        bpl     FT3
        jsr     TIMEAT
        jmp     FT5
FT3:    jsr     PADTO
        jsr     GET
        jsr     GET
        jsr     GET
        lda     #W_LAP-STR
        jsr     SAY
        ldx     WS+3
        inx
        txa
        jsr     NUM
FT5:    ldx     #C_TEXT
        stx     U3
        lda     WS+2
        cmp     MYSEAT
        bne     FT6
        lda     #31
        jsr     PADTO
        lda     #W_YOU-STR
        jsr     SAY
        lda     #C_HILITE
        sta     U3
FT6:    lda     U3
        jsr     ROWUP
        inc     CUR
        beq     FAR1
        jmp     FT1
FAR1:
FT9:    lda     #NSETTINGS      ; (the room's cursor: at the start of another)
        sta     CUR
        rts
; TIMEAT -- at column A the next three bytes' hundredths of a second, as
; M'SS"CC
TIMEAT: jsr     PADTO
        jsr     GET
        sta     TV
        jsr     GET
        sta     TV+1
        jsr     GET
        sta     TV+2
        ora     TV
        ora     TV+1
        bne     TI1
        lda     #W_NOTIME-STR
        jmp     SAY
TI1:    ldx     #0
TI2:    jsr     POLL
        ldy     #'0'-1
TI3:    iny
        sec
        lda     TV
        sbc     TENL,x
        pha
        lda     TV+1
        sbc     TENM,x
        pha
        lda     TV+2
        sbc     #0
        bcc     TI4
        sta     TV+2
        pla
        sta     TV+1
        pla
        sta     TV
        jmp     TI3
TI4:    pla
        pla
        tya
        cpx     #0              ; (ten minutes: only if there are)
        bne     TI5
        cmp     #'0'
        beq     TI6
TI5:    jsr     CH
TI6:    lda     TSEP,x
        beq     TI7
        jsr     CH
TI7:    inx
        cpx     #6
        bne     TI2
        rts
TENL:   DB      60000&255,6000&255,1000&255,100,10,1
TENM:   DB      60000>>8,6000>>8,1000>>8,0,0,0
TSEP:   DB      0,39,0,34,0,0

        INCLUDE "poll.inc"
        INCLUDE "get.inc"
        INCLUDE "rows.inc"
        INCLUDE "endpoint.inc"
STR:
W_LAP:  DB      "LAP ",0
W_NOTIME: DB    "-'--",34,"--",0
W_RESULT: DB    "THE RESULT",0
W_TOROOM: DB    "BACK TO THE ROOM IN A MOMENT",0
W_TOGRID: DB    "  TO THE GRID IN A MOMENT",0
W_BHEAD: DB     "  DRIVER    THE LAP   THE RACE",0
W_WAIT: DB      "WAITING",0
W_GRID: DB      "GRID",0
W_RACE: DB      "RACING",0
W_DONE: DB      "FINISHED",0
W_QUALI: DB     "QUALIFYING",0
W_YOU:  DB      "YOU",0
        IF      *-STR > 255
        ERROR   "the words are out of SAY's reach"
        ENDIF
PHN:    DB      W_WAIT-STR,W_QUALI-STR,W_QUALI-STR,W_QUALI-STR,W_GRID-STR,W_RACE-STR,W_RACE-STR,W_DONE-STR
        END
