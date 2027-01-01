; snet.asm -- the link to f1d while no race is on. MAIN goes round: a step
; of the link, then the screens' logic (sui.asm); the frames go on by POLL
; (poll.inc), which everything that takes long calls.
;
; The cartridge does one transaction at a time (FujiNet Golf's rules, in its
; net.asm): what is asked for is posted, and looked at until it is done; a
; READ's bytes stay in the reply's window till the next is posted, so every
; frame in them is done with first. It takes rows of words and blits only
; while no transaction is out: the screens' logic says when it has some
; (NF2_HOLD), and nothing new is posted.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
BKSELF  EQU     BKNET
        INCLUDE "lvars.inc"
NS_CLOSE EQU    5

        ORG     $1000
        lda     MENT
        cmp     #ENRESUME
        bne     NE0
        jmp     PRESUME
NE0:    cmp     #ENFRET
        bne     NE1
        ldx     FSS
        txs
        rts
DSTART:
NE1:    cmp     #ENBACK
        bne     MAIN
        ; a race is over, or the link is: what is held of the circuit is in page 0
NBACK:  ldx     #UTM-UBASE
        lda     #0
NB0:    sta     UBASE,x
        dex
        bpl     NB0
        ldx     #33
NB1:    sta     LV,x
        dex
        bpl     NB1
        ldx     #3
NB2:    lda     PHELD,x
        sta     TLEN,x
        dex
        bpl     NB2
        stx     PAD
        inx
        stx     JOB
        stx     UCUE
        stx     AUDV0
        stx     AUDV1
        lda     #3
        sta     BFL
        lda     #NSETTINGS      ; (the cursor: at the start of another)
        sta     CUR
        lda     #2
        sta     LGO
        lda     #NF2_UP
        sta     NF2
        jsr     PHSCR
        lda     SWCHB           ; RESET: the room is left (sui.asm LEAVE)
        lsr     a
        bcs     NB3
        lda     #ENCLR
        sta     JOB
        lda     #1
        sta     BFL
        sta     LGO
        lda     #NF2_UP+NF2_OPEN
        sta     NF2
        lda     #SN_MSG         ; (MSGN 0: calling)
        sta     SNW
NB3:    lda     NF
        and     #~NF_GO&255
        ora     #NF_WORDS+NF_ROOM
        sta     NF
MAIN:   jsr     POLL
        jsr     STEP
        bcs     MAIN
        bit     NF              ; (a race begins?)
        bmi     MA2
MA1:    jsr     POLL            ; its bank takes the frame in the overscan
        lda     FPH
        bne     MA1
        lda     #ENRACE
        sta     MENT
        lda     #BKINIT
        jmp     MGOTO
MA2:    jsr     POLL
        lda     #ENUI
        sta     MENT
        lda     #BKUI
        jmp     MGOTO
; FAR -- a call to bank A, entry X: back here at ENFRET
FAR:    stx     MENT
        tsx
        stx     FSS
        jmp     MGOTO
; PHSCR -- the screen the room's phase means
PHSCR:  lda     #SN_ROOM
        ldx     PHASE
        cpx     #PH_QDONE
        beq     PH1
        cpx     #PH_RESULTS
        bne     PH2
PH1:    lda     #SN_BOARD
PH2:    sta     SNW
        rts

; ---------------- the mailbox ----------------
BG1     EQU     T1
POLLED  EQU     1
        INCLUDE "link.inc"
        INCLUDE "poll.inc"
        INCLUDE "get.inc"

; STEP -- one thing of the link's. The carry set: there may be more to do now
STEP:   ldx     NSTATE
        bne     FAR3
        jmp     SIDLE
FAR3:
        bpl     ST1
        lda     NF2             ; the link is gone; another is wanted?
        bpl     SNO
        and     #NF2_HOLD
        bne     FAR2
        jmp     SOPEN
FAR2:
SNO:    clc
        rts
ST1:    lda     FNACKS
        cmp     FNSEQ
        beq     SDONE
        lda     LTMO
        cmp     #240
        bcc     SNO
DEAD:   lda     #NS_DEAD
        sta     NSTATE
        clc
        rts
SDONE:  jsr     POLL
        lda     #0
        sta     NSTATE
        cpx     #NS_CLOSE       ; closed: whatever it says
        beq     SYES
        lda     FNERR
        bne     DEAD
        lda     FNRCMD
        cmp     #$06
        bne     DEAD
        dex
        beq     SD1
        dex
        beq     SD2
        dex
        bne     SYES            ; written
        stx     RPOS            ; read: its bytes
        lda     FNRXLO
        ldx     FNRXHI
        beq     SD0
        lda     #255
SD0:    sta     REND
SYES:   sec
        rts
SD1:    lda     NF2             ; opened: say hello, or show the list
        ora     #NF2_UP
        sta     NF2
        lda     LGO
        cmp     #2
        beq     SD1A
        lda     #SN_LIST
        sta     SNW
        bne     SYES
SD1A:   lda     NF
        ora     #NF_HELLO
        sta     NF
        bne     SYES
SD2:    lda     FNRPLY+NSAVHI   ; a status: what is waiting is read, though the server
        beq     SD3             ;   has hung up since (it says why)
        lda     #255
        bne     SD4
SD3:    lda     FNRPLY+NSAVLO
        bne     SD4
        lda     FNRPLY+NSDEVST  ; (1, or the socket is gone)
        cmp     #1
        bne     DEAD
        beq     SNO
SD4:    sta     T2
        lda     #NCREAD
        ldx     #1
        jsr     BEGIN
        lda     T2
        jsr     PW
        lda     #NS_READ
        jmp     GO

; a new connection: the old one's end first; the server (path buffer 3);
; what was under way is not
SOPEN:  lda     NF2
        and     #NF2_UP
        bne     SBYE
        ldx     #ENHOST
        lda     #BKID
        jsr     FAR
        lda     NF2
        and     #~(NF2_OPEN+NF2_LIST)&255
        sta     NF2
        lda     NF
        and     #NF_WORDS+NF_TRACK
        sta     NF
        lda     #0
        sta     LCRED
        sta     LCSNT
        sta     LQUIET
        sta     RPOS
        sta     REND
        sta     ASEQ
        sta     PHASE
        lda     #NCOPEN
        ldx     #2
        jsr     BEGIN
        lda     #NMRDWR
        jsr     PB
        lda     #NTRNONE
        jsr     PB
        ldx     #0
OP1:    lda     SPEC,x
        beq     OP2
        sta     FNTX
        inx
        bne     OP1
OP2:    lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_TXRAW
        sta     FNRSEL+FH_PATHO
        lda     #0
        sta     FNTX
        lda     #NS_OPEN
        jmp     GO
SBYE:   lda     NF2
        and     #~(NF2_BYE+NF2_UP)&255
        sta     NF2
        lda     #NCCLOSE
        ldx     #0
        jsr     BEGIN
        lda     #NS_CLOSE
        jmp     GO
SPEC:   DB      "N:TCP://",0

SIDLE:  jsr     POLL
        lda     RPOS
        cmp     REND
        bcs     SI0
        jsr     FRAME
        sec
        rts
SI0:    lda     NF2             ; (the screen's rows, and the keys, first)
        and     #NF2_HOLD
        bne     SINO
        lda     NF2
        and     #NF2_BYE
        beq     SI00
        lda     NF2
        and     #NF2_UP
        bne     SBYE
        lda     NF2
        and     #~NF2_BYE&255
        sta     NF2
SI00:   bit     NF2
        bpl     FAR1
        jmp     SOPEN
FAR1:
        lda     NF2             ; (no socket: nothing to say)
        and     #NF2_UP
        beq     SINO
        bit     NF2
        bvc     SI1
        lda     NF2
        and     #~NF2_LIST&255
        sta     NF2
        lda     #C_ROOMS
        sta     RAW
        ldx     #1
        IFDEF   DEVROOMS
        stx     RAW+1
        inx
        ENDIF
        jmp     SEND
SINO:   clc
        rts
SI1:    jsr     POLL            ; what is to be said, one frame a WRITE
        bit     NF
        bvc     SI2
        lda     #~NF_HELLO&255
        jsr     DID
        jmp     HELLO
SI2:    lda     ACTN
        beq     SI3
        inc     ASEQ
        bne     SI2A
        inc     ASEQ
SI2A:   lda     #C_ACTION
        sta     RAW
        lda     ASEQ
        sta     RAW+1
        lda     ACTN
        sta     RAW+2
        lda     ACTA
        sta     RAW+3
        lda     ACTB
        sta     RAW+4
        lda     #0
        sta     RAW+5
        sta     ACTN
        ldx     #6
        jmp     SEND
SI3:    lda     NF
        and     #NF_ROOM
        beq     SI4
        lda     #~NF_ROOM&255
        jsr     DID
        lda     #C_AGAIN
        sta     RAW
        ldx     #1
        jmp     SEND
SI4:    lda     NF
        and     #NF_PIECE
        beq     SI5
        lda     #~NF_PIECE&255
        jsr     DID
        lda     #0
        sta     TWAIT
        lda     #C_TRACK
        sta     RAW
        lda     TAT
        sta     RAW+1
        lda     TAT+1
        sta     RAW+2
        lda     #PIECE
        sta     RAW+3
        ldx     #4
        jmp     SEND
SI5:    sec
        lda     LCRED
        sbc     LCSNT
        cmp     #CREDIT
        bcs     SI6
        lda     LQUIET          ; (and every two seconds of saying nothing)
        cmp     #120
        bcc     SI7
        lda     SNW             ; (still calling, and the bytes taken said since:
        cmp     #SN_MSG         ;   the hello was lost. Not before: the server may
        bne     SI6             ;   have only its answer held back, and hangs up on
        lda     MSGN            ;   a second one)
        bne     SI6
        lda     LGO
        cmp     #2
        bne     SI6
        lda     LCRED
        cmp     LCSNT
        bne     SI6
        jmp     HELLO
SI6:    lda     #C_CREDIT
        sta     RAW
        lda     LCRED
        sta     RAW+1
        sta     LCSNT
        ldx     #2
        lda     LQUIET
        cmp     #120
        bcc     SI6A
        lda     #1              ; a quiet one
        sta     RAW+2
        inx
SI6A:   jmp     SEND
SI7:    lda     TLEN            ; a piece that has not come: again
        ora     TLEN+1
        beq     SI8
        lda     NF
        and     #NF_TRACK
        bne     SI8
        lda     TWAIT
        cmp     #90
        bcc     SI8
        lda     NF
        ora     #NF_PIECE
        sta     NF
        lda     #120            ; (what we have taken first: if a word of that was lost
        sta     LQUIET          ;   the server holds the piece back, and asking for
        bne     SI6             ;   it alone would put the next such word off for ever)
SI8:    jmp     POSTST
DID:    and     NF
        sta     NF
        rts

; SEND -- the frame in RAW, X bytes: its sums, COBS, a 0
SEND:   stx     T2
        lda     #0
        sta     LQUIET
        sta     T1
        sta     T3
        ldx     #0
SN1:    jsr     POLL
        lda     RAW,x
        jsr     SUM
        inx
        cpx     T2
        bne     SN1
        jsr     SUMS2
        sta     RAW+1,x
        tya
        sta     RAW,x
        inx
        inx
        stx     T2
        lda     #NCWRITE
        pha
        txa
        pha
        ldx     #1
        pla
        sta     T3
        pla
        jsr     BEGIN
        clc
        lda     T3
        adc     #2              ; (the first count, and the 0)
        jsr     PW
        ldy     #0
SN2:    jsr     POLL
        sty     T1              ; a block: to its zero, or the end
        ldx     #1
SN3:    cpy     T3
        beq     SN4
        lda     RAW,y
        beq     SN4
        iny
        inx
        bne     SN3
SN4:    stx     FNTX
        ldx     T1
        sty     T1
SN5:    cpx     T1
        beq     SN6
        lda     RAW,x
        sta     FNTX
        inx
        bne     SN5
SN6:    cpy     T3
        beq     SN7
        iny
        bne     SN2             ; (always)
SN7:    lda     #0
        sta     FNTX
        lda     #NS_WRITE
        jmp     GO
; SUM -- a byte into the two sums (T1, T3), each with its carry added back
SUM:    clc
        adc     T1
        adc     #0
        sta     T1
        adc     T3
        adc     #0
        sta     T3
        rts
; SUMS2 -- Y, A = the two (255 is 0)
SUMS2:  ldy     T1
        iny
        beq     SU1
        dey
SU1:    lda     T3
        cmp     #$FF
        bne     SU2
        lda     #0
SU2:    rts

; HELLO -- too long for RAW: its bytes as they are asked for, twice
HELLO:  ldx     LCRED           ; (the next quiet word is of the bytes taken)
        dex
        stx     LCSNT
        lda     #0
        sta     LQUIET
        sta     T1
        sta     T3
        tax
HE1:    jsr     HGET
        jsr     SUM
        inx
        cpx     #HTABN
        bne     HE1
        jsr     SUMS2
        sta     GRP+1
        sty     GRP
        lda     #NCWRITE
        ldx     #1
        jsr     BEGIN
        lda     #HTABN+4
        jsr     PW
        ldx     #0
HE2:    stx     GPOS
        ldy     #1
HE3:    cpx     #HTABN+2
        beq     HE4
        jsr     HGET
        beq     HE4
        inx
        iny
        bne     HE3
HE4:    sty     FNTX
        stx     GEND
        ldx     GPOS
HE5:    cpx     GEND
        beq     HE6
        jsr     HGET
        sta     FNTX
        inx
        bne     HE5
HE6:    cpx     #HTABN+2
        beq     HE7
        inx
        bne     HE2
HE7:    lda     #0
        sta     FNTX
        lda     #NS_WRITE
        jmp     GO
; the version, no flags; the room, the name; the platform, what it can
; (CAP_BOARDS), one other car a moment, six moments a second; the sums
HGET:   jsr     POLL
        cpx     #3
        bcc     HG2
        cpx     #11
        bcc     HG3
        cpx     #19
        bcc     HG4
        cpx     #HTABN
        bcs     HG1
        lda     HTAB-16,x
        rts
HG1:    lda     GRP-HTABN,x
        rts
HG2:    lda     HTAB,x
        rts
HG3:    lda     ROOMP-3,x
        rts
HG4:    lda     NAMEP-11,x
        rts
HTAB:   DB      C_HELLO,PROTO_VERSION,0
        DB      3,CAP_BOARDS,1,6
HTABN   EQU     23

; ---------------- a frame that came ----------------
GBEGIN: ldy     RPOS
        lda     FNRPLY,y
        sta     GCNT
        iny
        sty     GPOS
        rts

FRAME:  ldy     RPOS            ; to its zero
FR1:    jsr     POLL
        cpy     REND
        beq     FR2
        lda     FNRPLY,y
        beq     FR3
        iny
        bne     FR1
FR2:    jsr     TOOK            ; no zero: half a frame. Done without.
        sty     RPOS
        rts
FR3:    sty     GEND
        tya
        sec
        sbc     RPOS
        cmp     #4              ; (a count, a type, two sums)
        bcc     FR8
        sbc     #3
        sta     GLEN            ; type and payload
        jsr     GBEGIN
        lda     #0
        sta     T1
        sta     T3
        ldx     GLEN
FR4:    jsr     GET
        jsr     SUM
        dex
        bne     FR4
        jsr     SUMS2
        pha
        sty     T2
        jsr     GET
        cmp     T2
        bne     FR7
        jsr     GET
        sta     T2
        pla
        cmp     T2
        bne     FR8
        jsr     GBEGIN
        jsr     GET
        dec     GLEN
        cmp     #S_WELCOME
        beq     FWELC
        cmp     #S_SNAP
        beq     FSNAP
        cmp     #S_ERROR
        beq     FERR
        cmp     #S_ROOM
        bne     FR5
        jsr     FROOM
        jmp     FR8
FR5:    cmp     #S_TRACK
        bne     FR6
        ldx     #ENPIECE
        lda     #BKPROJ
        bne     FR6B
FR6:    ldx     #ENFLIST        ; the list's and the table's: the keys' bank's
        cmp     #S_ROOMS
        beq     FR6A
        ldx     #ENFTAB
        cmp     #S_TABLE
        bne     FR8
FR6A:   lda     #BKID
FR6B:   jsr     FAR
        jmp     FR8
FR7:    pla
FR8:    ldy     GEND
        iny
        jsr     TOOK
        sty     RPOS
        rts
; TOOK -- the stream's bytes up to Y are taken
TOOK:   tya
        sec
        sbc     RPOS
        clc
        adc     LCRED
        sta     LCRED
        rts

FWELC:  jsr     GET
        sta     MYSEAT
        jmp     FR8
FERR:   jsr     GET             ; no: another version, no such room, full
        cmp     #ERR_FULL+1
        bcs     FER9
        tax
        lda     ERRMS-1,x
        sta     MSGN
        lda     #SN_MSG
        sta     SNW
        lda     #0
        sta     SN
        sta     LGO
        lda     NF2
        ora     #NF2_BYE
        sta     NF2
FER9:   jmp     FR8
ERRMS:  DB      MS_VER,MS_NOROOM,MS_FULL

; a moment: the phase; the lamps' first takes us to the race
FSNAP:  jsr     GET
        jsr     GET
        jsr     GET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     T3
        jsr     GET             ; (the lamps' count, over two)
        sta     T2
        jsr     GET
        lsr     a
        lda     T2
        ror     a
        sta     GREEN
        ldx     #5              ; the clock, our place, our laps
FS1:    jsr     GET
        dex
        bne     FS1
        jsr     GET             ; the room's count: another than ours, asked for
        cmp     RREV
        beq     FS2
        lda     NF
        ora     #NF_ROOM
        sta     NF
        jmp     FR8
FS2:    lda     LGO
        cmp     #2
        bne     FS9
        lda     T3
        sta     PHASE
        jsr     PHSCR
        lda     PHASE
        cmp     #PH_QLIGHTS
        beq     FS3
        cmp     #PH_LIGHTS
        bne     FS9
FS3:    lda     NF
        and     #NF_TRACK
        beq     FS9
        jsr     GET             ; (the table's)
        jsr     GET             ; the cars: the first is ours
        beq     FS9
        jsr     GET
        and     #7
        cmp     MYSEAT
        bne     FS9
        jsr     GET
        sta     CSLICE
        jsr     GET
        sta     CSLICE+1
        jsr     GET
        sta     CFRAC+1
        jsr     GET
        sta     CLAT+1
        lda     NF              ; off we go, when this frame is done
        and     #~NF_WORDS&255
        sta     NF
FS9:    jmp     FR8

; the room: its settings and its seats to the cartridge's page, where the
; screens' logic reads them
FROOM:  jsr     GET
        sta     RREV
        jsr     GET
        sta     PHASE
        jsr     GET
        sta     MYSEAT
        jsr     GET             ; our last action: if it is this one, the
        ldx     ASEQ            ;   settings are as the host has them
        bne     FO0B
        sta     ASEQ            ; (none of ours yet: on from there)
FO0B:   ldx     ACTN
        bne     FO0
        cmp     ASEQ
FO0:    php
        lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #0
FO1:    jsr     GET
        sta     FNRSEL+FH_PATHC
        plp
        php
        bne     FO1A
        sta     WS,x
FO1A:   jsr     GET
        inx
        cpx     #5
        bne     FO1
        plp
        ldx     #0              ; the circuit: its length and its sums, those held?
        stx     T2
FO2:    jsr     GET
        cmp     TLEN,x
        beq     FO3
        sta     TLEN,x
        inc     T2
FO3:    inx
        cpx     #4
        bne     FO2
        lda     NF              ; the seats, and our own one's flags
        and     #~NF_HOST&255
        sta     NF
        ldx     #0
        stx     T3              ; (which)
FO5:    jsr     GET
        sta     FNRSEL+FH_PATHC
        and     #SEAT_HOST
        beq     FO6
        lda     T3
        cmp     MYSEAT
        bne     FO6
        lda     NF
        ora     #NF_HOST
        sta     NF
FO6:    ldx     #8
FO7:    jsr     GET
        sta     FNRSEL+FH_PATHC
        dex
        bne     FO7
        inc     T3
        lda     T3
        cmp     #8
        bne     FO5
        stx     FNRSEL+FH_BSL
        stx     FNRSEL+FH_BSH
        lda     #ROOMD&255
        sta     FNRSEL+FH_BDL
        lda     #1
        sta     FNRSEL+FH_BDH
        lda     #77
        sta     FNRSEL+FH_BCNT
        ldy     FNBGEN
        lda     #FB_PPOKE
        sta     FNRSEL+FH_BGO
        jsr     LANDED
        lda     LGO
        cmp     #2
        bne     FO8
        jsr     PHSCR
FO8:    jsr     POLL
        lda     SN
        cmp     #SN_ROOM
        bne     FO8A
        lda     #$BD            ; its rows
        sta     DUE
        lda     #$1F
        sta     DUE+1
FO8A:   lda     T2
        beq     FO9
        ldx     #ENTBEG
        lda     #BKPROJ
        jmp     FAR
FO9:    rts
        END
