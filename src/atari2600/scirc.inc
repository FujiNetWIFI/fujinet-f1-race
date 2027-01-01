; scirc.inc -- the circuit as it comes from the server, a piece at a time,
; into the cartridge's path buffers and page 1 (win.inc reads it there).
; In the projection's bank, which no frame without a race has a use for.
BKSELF  EQU     BKPROJ
        IFNDEF  RUNMAX
RUNMAX  EQU     128             ; (a rig's may be fewer)
        ENDIF
        INCLUDE "poll.inc"
        INCLUDE "get.inc"
CPIECE: ldx     FSS
        txs
        jsr     FPIECE
CRET:   lda     #ENFRET
        sta     MENT
        lda     #BKNET
        jmp     MGOTO
CTBEG:  ldx     FSS
        txs
        jsr     TBEGIN
        jmp     CRET

TBEGIN: jsr     POLL
        ldx     #0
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
        lda     #FP_SEL0        ; (the buffers are others' too: the one it goes on in)
        ldx     STG
        cpx     #2
        bcc     FP0
        lda     #FP_SEL1
        bit     OUTT
        bvc     FP0
        lda     #FP_SEL2
FP0:    sta     FNRSEL+FH_PATHO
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
        lda     DUE             ; (its name's row)
        ora     #$80
        sta     DUE
        lda     OUTR
        cmp     #RUNMAX+1
        bcs     FP9
        jsr     TDONE
        lda     NF
        ora     #NF_TRACK
        sta     NF
        rts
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
FE1:    cpx     #1              ; (its theme: into the top bits of its name's first two)
        bne     FE1B
        sta     CURB
FE1B:   cpx     #8              ; (its name)
        bcc     FE1A
        lsr     CURB
        bcc     FE1C
        ora     #$80
FE1C:
        sta     FNRSEL+FH_BSL
        txa
        clc
        adc     #(TRKNM-8)&255
        sta     FNRSEL+FH_BDL
        lda     #0
        sta     FNRSEL+FH_BDH
        ldy     FNBGEN
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
        jsr     LANDED
FE1A:   inc     GN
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
        bmi     FL8             ; (128 runs)
        sta     FNRSEL+FH_PATHC
        lda     CURB
        sta     FNRSEL+FH_PATHC
        inc     OUTR
FL9:    rts
FL8:    inc     OUTR            ; (more: too long a lap for here)
        rts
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
        jsr     LANDED
        dex
        bpl     TD1
        ldx     #3              ; and what the room calls it, for after a race
TD3:    lda     TLEN,x
        sta     FNRSEL+FH_BSL
        txa
        clc
        adc     #PHELD&255
        sta     FNRSEL+FH_BDL
        lda     #0
        sta     FNRSEL+FH_BDH
        ldy     FNBGEN
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
        jsr     LANDED
        dex
        bpl     TD3
        rts
SIZEAT: DB      SLEN,SLEN+1,OUTT,OUTR

        INCLUDE "kinds.inc"
