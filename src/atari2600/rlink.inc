; rlink.inc -- the link while a race is on: one step an overscan, each short
; enough for what the road has left. A moment from the server is taken apart
; in two steps (its first ten bytes, then the rest), our car's word goes in
; two. Its sums are not gone over here: neither the cartridge's mailbox nor
; TCP loses a byte; a frame whose lengths do not fit is skipped to its zero.
; RSTEP -- the carry set: the cartridge's blit, or a transaction: no letter now
BG1     EQU     XL
BUF     EQU     ROWX            ; (free till the next frame's sums)
RSTEP:  inc     LQUIET
        bne     RS0
        dec     LQUIET
RS0:    lda     NF
        lsr     a
        bcc     RS1
        inc     GREEN
        bne     RS1
        dec     GREEN
RS1:    ldx     NSTATE
        lda     MFRAME          ; (a frame in so many is a letter's whatever the road
        and     #LTEVERY-1      ;   and the line want, if nothing is out)
        cmp     #1
        bne     RS2
        cpx     #0
        beq     RSN
        cpx     #$10
        bcc     RS2
RSN:    clc
        rts
        IFDEF   PAL
LTEVERY EQU     4
        ELSE
LTEVERY EQU     8
        ENDIF
RS2:    cpx     #0
        bne     FAR1
        jmp     RIDLE
FAR1:
        cpx     #$10
        bcs     RLOC
        lda     FNACKS          ; something is out
        cmp     FNSEQ
        beq     RDONE
        inc     LTMO
        bne     RBUSY
RLOST:  lda     #NS_DEAD        ; (four seconds)
        sta     NSTATE
RLEAVE: lda     #0
        sta     RPOS
        sta     REND
        bit     NSTATE
        bmi     RL1
        sta     NSTATE
RL1:    lda     #ENBACK
        sta     MENT
        lda     #BKNET
        jmp     MGOTO
RBUSY:  sec
        rts
RLOC:   bit     WBLT            ; (the window before anything of the link's)
        bmi     RLB
        lda     WFLG
        and     #7
        bne     RLW
        lda     WAHEAD
        cmp     #31
        bcs     RLN
RLW:    jsr     WINSTEP
        ldx     NSTATE
        bcc     RLN
        lda     #$80            ; a blit: what only looks and adds may still go
        sta     WBLT            ;   in this frame (the time is looked at again),
        cpx     #NS_S3          ;   what is for the cartridge not
        rts
RLB:    cpx     #NS_S3
        bcs     RBUSY
RLN:    lda     RTLO-$10,x      ; the step that is next
        sta     XL
        lda     RTHI-$10,x
        sta     XH
        jmp     (XL)
RTLO:   DB      RD1&255,RD2&255,RD3&255,RD4&255,RSKIP&255,RSAY2&255,RSAY2B&255,RSAY3&255,RSAY4&255
RTHI:   DB      RD1>>8,RD2>>8,RD3>>8,RD4>>8,RSKIP>>8,RSAY2>>8,RSAY2B>>8,RSAY3>>8,RSAY4>>8

RDONE:  lda     FNERR
        bne     RLOST
        lda     FNRCMD
        cmp     #$06
        bne     RLOST
        lda     #0
        sta     NSTATE
        cpx     #NS_STAT
        bne     RE1
        lda     FNRPLY+NSDEVST
        cmp     #1
        bne     RLOST
        lda     FNRPLY+NSAVLO
        ldx     FNRPLY+NSAVHI
        beq     RE0
        lda     #255
RE0:    cmp     #0
        beq     RBUSY
        sta     XH
        lda     #NCREAD
        ldx     #1
        jsr     BEGIN
        lda     XH
        jsr     PW
        lda     #NS_READ
        jsr     GO
        sec
        rts
RE1:    cpx     #NS_READ
        beq     FAR2
        lda     #WENT
        sta     LTMO
        jmp     RBUSY
FAR2:
        lda     #0
        sta     RPOS
        lda     FNRXLO
        ldx     FNRXHI
        beq     RE2
        lda     #255
RE2:    sta     REND
        clc                     ; (all of them will be taken)
        adc     LCRED
        sta     LCRED
        lda     #NS_D1
        sta     NSTATE
        sec
        rts

; nothing out, nothing in hand: the window, if it is behind; our word; the
; bytes taken; and then by turns a letter of the words and a look at the
; socket
RIDLE:  lda     SWCHB           ; RESET: out of it (snet.asm NBACK looks too)
        lsr     a
        bcs     RIA
        jmp     RLEAVE
RIA:    lda     WFLG
        and     #7
        bne     RI1
        lda     WAHEAD
        cmp     #31
        bcs     RI2
RI1:    jmp     WINSTEP
; (after a word of ours the count may go, and then there is a look at the
; socket before another word: a slow line would have us talk and never listen)
RI2:    lda     LTMO
        cmp     #WENT
        beq     RI3
        lda     LQUIET
        cmp     #9
        bcc     RI3
        jmp     RSAY1           ; our word
RI3:
        sec
        lda     LCRED
        sbc     LCSNT
        ldx     #0
        stx     QUIET
        cmp     #CREDIT
        bcs     RCRED
        lda     NF              ; nothing for a second and a half: a quiet one
        lsr     a
        bcc     RI3A
        lda     GREEN
        cmp     #90
        bcc     RI3A
        dec     QUIET
        stx     GREEN
        bcs     RCRED
RI3A:   lda     LTMO
        cmp     #WENT
        beq     RI4
        inc     LTMO
        lda     LTMO
        lsr     a
        bcc     RI4
        jmp     WINSTEP         ; (its last slice, if it wants one; or a letter's turn)
RI4:    jsr     POSTST
        sec
        rts

; the bytes taken: C and the count, and a 1 if nothing has come for a second
; (GREEN, once the lamps have gone, counts that), with their sums. Where one
; of them would be a zero a byte fewer is said to be taken, which is as true
; and keeps it one block. It is never put off: the server may be waiting.
RCRED:  lda     LCRED
        sta     XH
RC1:    lda     XH
        beq     RC2
        clc                     ; the first sum,
        adc     #C_CREDIT
        adc     #0
        sta     DL
        adc     #C_CREDIT       ;   the second
        adc     #0
        sta     DH
        bit     QUIET
        bpl     RC3
        lda     DL              ; (and the 1)
        adc     #1
        adc     #0
        sta     DL
        adc     DH
        adc     #0
        sta     DH
RC3:    lda     DL              ; (255 is a zero too)
        beq     RC2
        cmp     #$FF
        beq     RC2
        lda     DH
        beq     RC2
        cmp     #$FF
        bne     RC4
RC2:    dec     XH
        jmp     RC1
RC4:    lda     #NCWRITE
        ldx     #1
        jsr     BEGIN
        lda     #6
        bit     QUIET
        bpl     RC5
        lda     #7
RC5:    pha
        jsr     PW
        pla
        sec
        sbc     #1
        sta     FNTX
        lda     #C_CREDIT
        sta     FNTX
        lda     XH
        sta     FNTX
        sta     LCSNT
        bit     QUIET
        bpl     RC6
        lda     #1
        sta     FNTX
RC6:    lda     DL
        sta     FNTX
        lda     DH
        sta     FNTX
        lda     #0
        sta     FNTX
        lda     #NS_WRITE
        jsr     GO
        sec
        rts
WENT    EQU     $FE             ; (LTMO, nothing out)
WBLT    EQU     PTR+1           ; (and) bit 7: the frame's blit is used
QUIET   EQU     PTR             ; (the overscan's scratch: bit 7, a quiet credit)

; Our word: S, two zeros (the count of steps, which the server does not look
; at), eight bytes of the car, the sums: fifteen bytes as they go. In five
; steps: the eight of one moment, through the last path buffer into page 0;
; their sums (RPOS, REND: nothing is in hand); the transaction begun; the
; blocks, as far as the fifth byte; the rest, and off.
RSAY1:  lda     #FP_SEL3
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     CSLICE
        sta     FNRSEL+FH_PATHC
        lda     CSLICE+1
        sta     FNRSEL+FH_PATHC
        lda     CFRAC+1
        sta     FNRSEL+FH_PATHC
        lda     CLAT+1
        sta     FNRSEL+FH_PATHC
        lda     CSPEED
        sta     FNRSEL+FH_PATHC
        lda     CSPEED+1
        sta     FNRSEL+FH_PATHC
        lda     CGEAR
        ldx     CWRECK
        beq     RY1
        ora     #CAR_WRECK
RY1:    sta     FNRSEL+FH_PATHC
        lda     CWHEEL
        sta     FNRSEL+FH_PATHC
        lda     #NS_S2
        sta     NSTATE
        lda     #0              ; (page 0)
        sta     FNRSEL+FH_BDH
        sta     FNRSEL+FH_BSL
        sta     FNRSEL+FH_BSH
        lda     #PCAR&255
        sta     FNRSEL+FH_BDL
        lda     #8
        sta     FNRSEL+FH_BCNT
        lda     #FB_PPOKE
        sta     FNRSEL+FH_BGO
        sec
        rts
RSAY2:  lda     #C_CAR          ; (S, 0, 0: the sums so far)
        sta     RPOS
        lda     #3*C_CAR
        sta     REND
        ldx     #0
        jsr     RY1A
        jmp     RY4A
RSAY2B: ldx     #4
        jsr     RY1A
        ldx     REND            ; (255 is a zero)
        inx
        bne     RY3
        stx     REND
RY3:    ldx     RPOS
        inx
        bne     RY4A
        stx     RPOS
RY4A:   inc     NSTATE
        clc                     ; (a letter may go)
        rts
RY1A:   ldy     #4              ; four bytes more into the two sums
RY2:    clc
        lda     PCAR,x
        adc     RPOS
        adc     #0
        sta     RPOS
        adc     REND
        adc     #0
        sta     REND
        inx
        dey
        bne     RY2
        rts

RSAY3:  lda     #NCWRITE
        ldx     #1
        jsr     BEGIN
        lda     #15
        jsr     PW
        lda     #2
        sta     FNTX
        lda     #C_CAR
        sta     FNTX
        lda     #1
        sta     FNTX
        inc     NSTATE
        lda     #0
        sta     LTMO
        clc
        rts
; the ten (the eight, the two sums): LTMO is which is next, and its top bit
; whether a block is open. A block's count is what is before its zero, or the
; end, and one; four of its bytes at the most a step.
RSAY4:  lda     LTMO
        bmi     RYO
        tay                     ; a block begins: how long?
        ldx     #1
RYC:    cpy     #8
        bcs     RYC8            ; (the sums are never zeros, but one time in a
        lda     PCAR,y          ;   hundred: that word is lost, and the next is not)
        beq     RYD
        iny
        inx
        bne     RYC
RYC8:   inx
        inx
RYD:    stx     FNTX
        lda     LTMO
        ora     #$80
        sta     LTMO
RYO:    and     #$7F
        tay
        ldx     #4
RYP:    cpy     #8
        bcs     RYS
        lda     PCAR,y
        beq     RYZ             ; its zero: over it, and the next block
        sta     FNTX
        iny
        dex
        bne     RYP
        tya
        ora     #$80
        sta     LTMO
        clc
        rts
RYZ:    iny
        sty     LTMO
        clc
        rts
RYS:    lda     RPOS            ; the sums, the zero, and off
        sta     FNTX
        lda     REND
        sta     FNTX
        lda     #0
        sta     FNTX
        sta     LQUIET
        sta     RPOS
        sta     REND
        lda     #NS_WRITE
        jsr     GO
        sec
        rts

; TAKE -- X bytes of the frame, its zeros put back, into BUF; where it is and
; what is left of its block are kept (RPOS, LTMO)
TAKE:   stx     XL
        ldy     RPOS
        ldx     #0
TK1:    dec     LTMO
        beq     TK3
        lda     FNRPLY,y
        iny
TK2:    sta     BUF,x
        inx
        cpx     XL
        bne     TK1
        sty     RPOS
        rts
TK3:    lda     FNRPLY,y
        iny
        sta     LTMO
        lda     #0
        beq     TK2

RD1:    ldy     RPOS
        cpy     REND
        bcs     RD9
        lda     FNRPLY,y
        beq     RD8             ; (a stray zero)
        sta     LTMO
        lda     REND            ; (half of one, which TCP may do: no; and with two
        sbc     RPOS            ;   or more here this one is old: over it)
        inc     RPOS
        cmp     #16
        bcc     RD9
        cmp     #40
        bcc     FAR3
        jmp     RSKIP
FAR3:
        ldx     #4
        jsr     TAKE
        lda     BUF
        cmp     #S_SNAP
        bne     RDX
        lda     NF
        lsr     a
        bcc     RD1A
        lda     #0
        sta     GREEN
RD1A:
        lda     NF              ; the lamps (past the green its count is of those to be
        lsr     a               ;   wiped: swords.asm)
        bcs     RD1B
        lda     BUF+3
        asl     a
        asl     a
        asl     a
        asl     a
        sta     XH
        lda     PLACE
        and     #15
        ora     XH
        sta     PLACE
RD1B:   lda     BUF+3
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        tax
        lda     PHGOES,x        ; 0 the race is off; 1 the lamps; 2 it is on
        bne     RD1C
        cpx     PHASE           ; (off: two that say so, for one may be spoiled)
        stx     PHASE
        beq     RDOFF
        bne     RDX
RD1C:   stx     PHASE
        cmp     #2
        bne     RDN
        lda     NF              ; (their last moments never came, if they did not)
        lsr     a
        bcs     RDN
        inc     NF
        lda     PLACE
        and     #$0F
        ora     #$50
        sta     PLACE
RDN:    inc     NSTATE
        clc
        rts
RDOFF:  jmp     RLEAVE
RDX:    lda     #NS_SKIP
        sta     NSTATE
        clc
        rts
RD8:    inc     RPOS
        clc
        rts
RD9:    lda     #0
        sta     NSTATE
        clc
        rts
RD2:    ldx     #6              ; the lamps' count, our clock, our place
        jsr     TAKE
        lda     BUF+5
        eor     PLACE
        and     #15
        beq     RD2A
        eor     PLACE
        sta     PLACE
        lda     #LT_PLC
        ora     LTURN
        sta     LTURN
RD2A:
        lda     NF
        lsr     a
        bcs     RDN
        lda     BUF+1           ; the sooner
        lsr     a
        lda     BUF
        ror     a
        cmp     GREEN
        bcs     RDN
        sta     GREEN
        bcc     RDN
PHGOES: DB      0,1,2,0,1,2,2,0,0,0,0,0,0,0,0,0

RD3:    ldx     #4              ; our laps, two counts, how many cars
        jsr     TAKE
        lda     BUF+3
        bne     RD3A
        lda     #$7F            ; none: nowhere
        sta     OSLICE+1
        lda     #0
        sta     OSPD
        beq     RDX
RD3A:   ldx     #1
        jsr     TAKE
        lda     BUF             ; its seat: its colour; the first seat's is our own
        and     #7              ;   car's here, so that one has our seat's
        bne     RD4S
        lda     MYSEAT
RD4S:   sec
        sbc     #1
        and     #7
        cmp     #7
        bne     RD4A
        lda     #6
RD4A:   sta     OSEAT
        jmp     RDN
RD4:    ldx     #5              ; where it is, all in one frame
        jsr     TAKE
        lda     BUF
        sta     OSLICE
        lda     BUF+1
        sta     OSLICE+1
        lda     BUF+2
        sta     OFRAC
        lda     BUF+3
        sta     OLAT
        lda     BUF+4
        sta     OSPD
        sec                     ; (the sums and the zero: three bytes more; and is
        lda     REND            ;   there another behind it?)
        sbc     RPOS
        cmp     #19
        bcc     FAR5
        jmp     RDX
FAR5:
        bcs     FAR4
        jmp     RD9
FAR4:
; RSKIP -- on to the frame's zero, from block to block (LTMO: what is left of
; the one RPOS is in, and one), six of them at the most
RSKIP:  ldx     #6
        ldy     RPOS
SK1:    tya
        clc
        adc     LTMO
        bcs     SK8
        tay
        dey
        cpy     REND
        bcs     SK8
        lda     FNRPLY,y
        beq     SK7
        sta     LTMO
        iny
        dex
        bne     SK1
        sty     RPOS
        lda     #NS_SKIP
        sta     NSTATE
        clc
        rts
SK7:    iny
        sty     RPOS
        lda     #NS_D1
        sta     NSTATE
        clc
        rts
SK8:    lda     #0
        sta     NSTATE
        clc
        rts
