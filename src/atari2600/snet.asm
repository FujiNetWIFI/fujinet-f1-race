; snet.asm -- the link to f1d, and the frames while no race is on: a black
; picture, whose time is the link's, over the two rows of words.
;
; The cartridge does one transaction at a time (FujiNet Golf's rules, in its
; net.asm): what is asked for is posted, and looked at once a frame until it
; is done; a READ's bytes stay in the reply's window till the next is posted,
; so every frame in them is done with first. A frame that came in two halves
; is lost, and asked for again.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

NS_OPEN EQU     1
NS_STAT EQU     2
NS_READ EQU     3
NS_WRITE EQU    4
NS_DEAD EQU     $FF
CREDIT  EQU     48
PIECE   EQU     32              ; bytes of the circuit asked for at once
        ; no road is made while these frames are on: its rows' bytes are ours
LV      EQU     ROWX
TAT     EQU     LV              ; the circuit: the next byte wanted (two),
TLEN    EQU     LV+2            ;   how many it has,
TSUM    EQU     LV+4            ;   their sums as the room gives them,
TS      EQU     LV+6            ;   and as they are come to
STG     EQU     LV+8            ; the loader: what is coming (0 head, 1 runs, 2 things, 3 the rest)
GN      EQU     LV+9            ;   bytes of it had
GRP     EQU     LV+10           ;   (four)
NRUN    EQU     LV+14           ;   runs still to come
NTH     EQU     LV+15           ;   things
OUTR    EQU     LV+16           ;   runs kept
OUTT    EQU     LV+17           ;   things kept
CURL    EQU     LV+18           ;   a run being put together: its slices,
CURB    EQU     LV+19           ;   its bend
GCNT    EQU     LV+20           ; the decoder: to the next zero,
GPOS    EQU     LV+21           ;   the next byte,
GEND    EQU     LV+22           ;   the frame's zero
GLEN    EQU     LV+23           ; the frame's payload, bytes
MSG     EQU     LV+24           ; the words wanted,
MSGS    EQU     LV+25           ;   and those that are up
TWAIT   EQU     LV+26           ; frames since a piece was asked for
ASEQ    EQU     LV+27
FPREV   EQU     LV+28
SLEN    EQU     LV+29           ; slices (two)
T1      EQU     LV+31
T2      EQU     LV+32
T3      EQU     LV+33
RAW     EQU     ROWX+34         ; a frame going out (its first fourteen bytes)

        ORG     $1000
        jmp     NENTRY
DSTART:
NENTRY: lda     MENT
        cmp     #ENCOLD
        bne     NFRAME
        ; the first time: nothing is held
        ldx     #33
        lda     #0
NE1:    sta     LV,x
        dex
        bpl     NE1
        sta     LCRED
        sta     LCSNT
        sta     RPOS
        sta     REND
        sta     PHASE
        sta     NSTATE
        lda     #$FF
        sta     MSGS
        sta     MYSEAT
        lda     #1
        sta     MSG
        lda     #NF_WORDS
        sta     NF
        lda     #1
        sta     TIM64T
        lda     #0
        ldy     #12
        jsr     ROW
        jsr     OPEN

; a frame: from the overscan's end
NFRAME: bit     TIMINT
        bpl     NFRAME
        lda     #2
        sta     WSYNC
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        lda     #42
        sta     TIM64T
        inc     MFRAME
        inc     LTMO
        inc     LQUIET
        inc     TWAIT
        jsr     BUTTON
        lda     #0
        sta     COLUBK
        sta     GRP0
        sta     GRP1
        sta     GRP0
        sta     PF0
        sta     PF1
        sta     PF2
NF1:    bit     TIMINT
        bpl     NF1
        sta     WSYNC
        lda     #0
        sta     VBLANK
        lda     #193
        sta     TIM64T
NF2:    lda     INTIM           ; the picture's time: steps of the link, until
        cmp     #135            ;   it has to wait or the time is short (the room is 120 ticks)
        bcc     NF3
        jsr     STEP
        bcs     NF2
        jsr     WORDS
NF3:    bit     TIMINT
        bpl     NF3
        bit     NF              ; (a race begins?)
        bpl     NF4
        sta     WSYNC
        jmp     KDONE
NF4:    lda     #ENRACE         ; (sinit.asm: its words, the window)
        sta     MENT
        lda     #BKINIT
        jmp     MGOTO

BUTTON: lda     INPT4           ; pushed: the host starts
        and     #$80
        tax
        eor     FPREV
        beq     BU9
        stx     FPREV
        txa
        bmi     BU9
        lda     NF
        and     #NF_TRACK+NF_HOST
        cmp     #NF_TRACK+NF_HOST
        bne     BU9
        lda     PHASE
        bne     BU9
        lda     NF
        ora     #NF_START
        sta     NF
BU9:    rts

; ---------------- the mailbox ----------------
RW:     sta     FNRSEL,x        ; register X = A
        sta     FNCMT
        rts
BEGIN:  tay                     ; a transaction with N1: command A, X parameters
        stx     T1
        lda     #NETDEV
        ldx     #FR_DEV
        jsr     RW
        tya
pla
        ldx     #FR_CMD
        jsr     RW
        lda     T1
        ldx     #FR_NPAR
        jsr     RW
        lda     #0
        ldx     #FR_DRST
        jmp     RW
PB:     ldx     #1              ; a parameter of a byte
        stx     FNTX
        sta     FNTX
        rts
PW:     ldx     #2              ; of two: A, 0
        stx     FNTX
        sta     FNTX
        lda     #0
        sta     FNTX
        rts
GO:     sta     NSTATE          ; off it goes: A = NS_*
        lda     #0
        sta     LTMO
        ldx     FNACKS          ; (the cartridge's count, not ours)
        inx
        bne     GO1
        inx
GO1:    stx     FNSEQ
        txa
        ldx     #FR_SEQ
        jsr     RW
        clc                     ; (nothing more this frame)
        rts

OPEN:   lda     #NCOPEN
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
OP2:    lda     #NS_OPEN
        bne     GO

; STEP -- one thing of the link's. The carry set: there may be more to do now
STEP:   ldx     NSTATE
        beq     SIDLE
        bmi     SNO             ; (dead)
        lda     FNACKS
        cmp     FNSEQ
        beq     SDONE
        lda     LTMO
        cmp     #240
        bcc     SNO
DEAD:   lda     #NS_DEAD
        sta     NSTATE
        lda     #2
        sta     MSG
SNO:    clc
        rts
SDONE:  lda     FNERR
        bne     DEAD
        lda     FNRCMD
        cmp     #$06
        bne     DEAD
        lda     #0
        sta     NSTATE
        dex
        beq     SD1             ; opened: say hello
        dex
        beq     SD2
        dex
        bne     SYES            ; written
        sta     RPOS            ; read: its bytes
        lda     FNRXLO
        ldx     FNRXHI
        beq     SD0
        lda     #255
SD0:    sta     REND
        bcs     SYES
SYES:   sec
        rts
SD1:    lda     NF
        ora     #NF_HELLO
        sta     NF
        bne     SYES
SD2:    lda     FNRPLY+NSDEVST  ; a status: 1, or the socket is gone
        cmp     #1
        bne     DEAD
        lda     FNRPLY+NSAVHI
        beq     SD3
        lda     #255
        bne     SD4
SD3:    lda     FNRPLY+NSAVLO
        beq     SNO
SD4:    sta     T2
        lda     #NCREAD
        ldx     #1
        jsr     BEGIN
        lda     T2
        jsr     PW
        lda     #NS_READ
        jmp     GO

SIDLE:  lda     RPOS
        cmp     REND
        bcs     SI1
        jsr     FRAME
        sec
        rts
SI1:    ; what is to be said, one frame a WRITE
        bit     NF
        bvc     SI2
        lda     #~NF_HELLO&255
        jsr     DID
        jmp     HELLO
SI2:    lda     NF
        and     #NF_START
        beq     SI3
        lda     #~NF_START&255
        jsr     DID
        inc     ASEQ
        bne     SI2A
        inc     ASEQ
SI2A:   lda     #C_ACTION
        sta     RAW
        lda     ASEQ
        sta     RAW+1
        lda     #ACT_START
        sta     RAW+2
        lda     #0
        sta     RAW+3
        sta     RAW+4
        sta     RAW+5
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
        bne     SI4
SI8:    lda     #NCSTAT
        ldx     #2
        jsr     BEGIN
        lda     #0
        jsr     PB
        lda     #0
        jsr     PB
        lda     #NS_STAT
        jmp     GO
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
SN1:    lda     RAW,x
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
SN2:    sty     T1              ; a block: to its zero, or the end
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

; HELLO -- too long for RAW: its bytes from a table, twice
HELLO:  lda     #0
        sta     LQUIET
        sta     T1
        sta     T3
        tax
HE1:    lda     HTAB,x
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
HGET:   cpx     #HTABN
        bcs     HG1
        lda     HTAB,x
        rts
HG1:    lda     GRP-HTABN,x
        rts

; ---------------- a frame that came ----------------
; GET -- its next byte; the decoder begins at GPOS
GET:    dec     GCNT
        beq     GE1
        ldy     GPOS
        inc     GPOS
        lda     FNRPLY,y
        rts
GE1:    ldy     GPOS            ; (a count: a zero stood there)
        inc     GPOS
        lda     FNRPLY,y
        sta     GCNT
        lda     #0
        rts
GBEGIN: ldy     RPOS
        lda     FNRPLY,y
        sta     GCNT
        iny
        sty     GPOS
        rts

FRAME:  ldy     RPOS            ; to its zero
FR1:    cpy     REND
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
        bne     FR8
        jsr     FPIECE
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
        lda     #3
        sta     MSG
        jmp     FR8
FERR:   lda     #2
        sta     MSG
        jmp     FR8

; a moment: the phase; the lamps' first takes us to the race
FSNAP:  jsr     GET
        jsr     GET
        jsr     GET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     PHASE
        jsr     GET
        sta     GREEN
        jsr     GET
        sta     GREEN+1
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
FS2:    lda     PHASE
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

; the room
FROOM:  jsr     GET
        sta     RREV
        jsr     GET
        sta     PHASE
        jsr     GET
        sta     MYSEAT
        ldx     #11             ; our last action, the settings
FO1:    jsr     GET
        dex
        bne     FO1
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
        lda     T2
        beq     FO4
        jsr     TBEGIN
FO4:    lda     NF              ; our seat's flags
        and     #~NF_HOST&255
        sta     NF
        ldx     MYSEAT
        cpx     #8
        bcs     FO9
FO5:    jsr     GET
        dex
        bmi     FO7
        ldy     #8
        sty     T2
FO6:    jsr     GET
        dec     T2
        bne     FO6
        beq     FO5
FO7:    and     #SEAT_HOST
        beq     FO8
        lda     NF
        ora     #NF_HOST
        sta     NF
FO8:    lda     NF
        and     #NF_TRACK
        beq     FO9
        jsr     READY
FO9:    rts
READY:  lda     #5              ; "fire: start", or "wait for the host"
        sta     MSG
        lda     NF
        and     #NF_HOST
        beq     RE1
        dec     MSG
RE1:    rts

; ---------------- the circuit ----------------
TBEGIN: ldx     #0
        stx     TAT
        stx     TAT+1
        stx     TS
        stx     TS+1
        stx     STG
        stx     GN
        stx     OUTR
        stx     OUTT
        stx     CURL
        lda     #FP_SEL1        ; the buffers, empty; the runs' left selected
        ldx     #FP_SEL0
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #FP_SEL2
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        stx     FNRSEL+FH_PATHO
        sta     FNRSEL+FH_PATHO
        lda     NF
        and     #~NF_TRACK&255
        ora     #NF_PIECE
        sta     NF
        lda     #3
        sta     MSG
        rts

; a piece: where it is from, its bytes
FPIECE: jsr     GET
        sta     T2
        jsr     GET
        cmp     TAT+1
        bne     FP9             ; (not the one that was asked for)
        lda     T2
        cmp     TAT
        bne     FP9
        dec     GLEN
        dec     GLEN
FP1:    lda     GLEN
        beq     FP2
        dec     GLEN
        jsr     GET
        pha
        clc                     ; the whole circuit's sums
        adc     TS
        adc     #0
        sta     TS
        adc     TS+1
        adc     #0
        sta     TS+1
        pla
        jsr     FEED
        inc     TAT
        bne     FP1
        inc     TAT+1
        jmp     FP1
FP2:    lda     TAT
        cmp     TLEN
        bne     FP3
        lda     TAT+1
        cmp     TLEN+1
        bne     FP3
        jsr     SAME            ; all of it: is it what the room has?
        bne     FP4
        jsr     TDONE
        lda     NF
        ora     #NF_TRACK
        sta     NF
        jmp     READY
FP4:    jmp     TBEGIN          ; no: again
FP3:    lda     NF
        ora     #NF_PIECE
        sta     NF
FP9:    rts
SAME:   ldx     #1
SA1:    lda     TS,x
        cmp     #$FF
        bne     SA2
        lda     #0
SA2:    cmp     TSUM,x
        bne     SA3
        dex
        bpl     SA1
        lda     #0
SA3:    rts

; FEED -- a byte of it, A: the head of 20, runs of three, things of four
FEED:   ldx     STG
        bne     FE2
        ldx     GN              ; the head: the slices, how many runs and things
        cpx     #2
        bcc     FE1
        cpx     #6
        bcs     FE1
        sta     GRP-2,x
FE1:    inc     GN
        cpx     #19
        bne     FE9
        lda     GRP
        sta     SLEN
        lda     GRP+1
        sta     SLEN+1
        lda     GRP+2
        sta     NRUN
        lda     GRP+3
        sta     NTH
        ldx     #0
        stx     GN
        inc     STG
FE9:    rts
FE2:    dex
        bne     FE5
        ldx     GN              ; a run: slices, bend, rise
        sta     GRP,x
        inx
        stx     GN
        cpx     #3
        bne     FE9
        lda     #0
        sta     GN
        clc
        lda     GRP+1
        adc     #7
        cmp     CURB            ; as the one in hand, and both in a byte?
        bne     FE3
        lda     CURL
        clc
        adc     GRP
        bcs     FE3
        sta     CURL
        bcc     FE4
FE3:    jsr     FLUSH
        lda     GRP
        sta     CURL
        clc
        lda     GRP+1
        adc     #7
        sta     CURB
FE4:    dec     NRUN
        bne     FE9
        jsr     FLUSH
        inc     STG
        lda     #FP_SEL1
        sta     FNRSEL+FH_PATHO
        lda     NTH
        bne     FE9
        inc     STG
        rts
FE5:    dex
        bne     FE9
        ldx     GN              ; a thing: slice, kind and side, words
        sta     GRP,x
        inx
        stx     GN
        cpx     #4
        bne     FE9
        lda     #0
        sta     GN
        lda     GRP+2
        and     #7
        tax
        lda     TKINDS,x
        bmi     FE8             ; (not one that is drawn)
        sta     T2
        lda     GRP+2
        and     #$30
        beq     FE8             ; (over the road)
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        tay
        lda     TLATS,x
        dey
        bne     FE6             ; 2: right
        eor     #$FF
        clc
        adc     #1
FE6:    tay
        lda     OUTT
        bmi     FE8             ; (128 is what there is room for)
        cmp     #64
        bne     FE7
        lda     #FP_SEL2
        sta     FNRSEL+FH_PATHO
FE7:    lda     GRP
        sta     FNRSEL+FH_PATHC
        lda     GRP+1
        sta     FNRSEL+FH_PATHC
        lda     T2
        sta     FNRSEL+FH_PATHC
        sty     FNRSEL+FH_PATHC
        inc     OUTT
FE8:    dec     NTH
        bne     FEX
        inc     STG
FEX:    rts
FLUSH:  lda     CURL
        beq     FL9
        ldx     OUTR
        bmi     FL9             ; (128 runs)
        sta     FNRSEL+FH_PATHC
        lda     CURB
        sta     FNRSEL+FH_PATHC
        inc     OUTR
FL9:    rts
; TDONE -- its sizes, where the window's code reads them
TDONE:  ldx     #3
TD1:    lda     SIZEAT,x
        tay
        lda     0,y
        sta     FNRSEL+FH_BSL
        txa
        clc
        adc     #PSLEN&255
        sta     FNRSEL+FH_BDL
        lda     #1
        sta     FNRSEL+FH_BDH
        ldy     FNBGEN
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
TD2:    cpy     FNBGEN
        beq     TD2
        dex
        bpl     TD1
        rts
SIZEAT: DB      SLEN,SLEN+1,OUTT,OUTR

; ---------------- the words ----------------
; WORDS -- the second row's, when they are to be others (between the
; transactions: the cartridge takes a row then)
WORDS:  lda     MSG
        cmp     MSGS
        beq     WO9
        lda     NSTATE
        beq     WO1
        bpl     WO9
WO1:    lda     MSG
        sta     MSGS
        ldy     #13
; ROW -- row Y of the words = the 36 letters of message A
ROW:    sty     FNRSEL+FH_TROW
        tax
        lda     MSGLO,x
        sta     T1
        lda     MSGHI,x
        sta     T2
        jsr     PAD8            ; (twenty letters in the middle of the row)
        ldy     #0
WO2:    lda     (T1),y
        sta     FNRSEL+FH_TCHR
        iny
        cpy     #20
        bne     WO2
        jsr     PAD8
        lda     FNBTXG
        sta     T3
        lda     #$0E
        sta     FNRSEL+FH_TEND
WO3:    lda     FNBTXG
        eor     T3
        bpl     WO3
WO9:    rts
PAD8:   ldx     #8
        lda     #' '
PA1:    sta     FNRSEL+FH_TCHR
        dex
        bne     PA1
        rts

MSGLO:  DB      M0&255,M1&255,M2&255,M3&255,M4&255,M5&255
MSGHI:  DB      M0>>8,M1>>8,M2>>8,M3>>8,M4>>8,M5>>8
M0:     DB      "  FUJINET F1 RACER  "
M1:     DB      "     CONNECTING     "
M2:     DB      " THE SERVER IS GONE "
M3:     DB      "FETCHING THE CIRCUIT"
M4:     DB      "FIRE: START THE RACE"
M5:     DB      "WAITING FOR THE HOST"
; the hello: the version, no flags, the room, the name, the platform, what it
; can (CAP_BOARDS), one other car a moment, six moments a second
HTAB:   DB      C_HELLO,PROTO_VERSION,0
        DB      "dev1",0,0,0,0,"VCS",0,0,0,0,0
        DB      3,CAP_BOARDS,1,6
HTABN   EQU     *-HTAB
        INCLUDE "endpoint.inc"
        INCLUDE "kinds.inc"
        END
