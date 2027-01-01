; win.inc -- the circuit's window. The circuit is in the cartridge's path
; buffers, which only a blit can read: its runs of bends in the first, two
; bytes each (slices, bend and 7), its things in the next two, four bytes
; each. What the road's sums read is the next 32 slices, a byte each, in a
; page every bank can: written twice, 32 apart, so that the reading never
; has to come round. WINSTEP does one blit of what is due; the carry is set
; if it did. (X, Y, A; DL, DH.)
WINSTEP:
        lda     WAHEAD
        cmp     #32
        bcc     WS0
        jmp     WS5
WS0:    lda     RLEFT
        bne     WS2
        bit     WFLG            ; the run is out: the next,
        bvs     WS1
        lda     RIDX            ;   fetched,
        asl     a               ; (128 runs at the most)
        tax
        ldy     #2
        lda     #FP_SEL0
        sta     FNRSEL+FH_PATHO
        lda     WFLG
        ora     #WF_RUN
        sta     WFLG
        lda     #RUNW&255
        jmp     FETCH
WS1:    lda     WFLG            ;   and taken up
        and     #~WF_RUN&255
        sta     WFLG
        lda     RUNW
        sta     RLEFT
        lda     RUNW+1
        sta     RBEND
        lda     RIDX
        bne     WS1A
        sta     FSL             ; (the lap's first)
WS1A:   inc     RIDX
        lda     RIDX
        cmp     PNRUN
        bcc     WS2
        lda     #0
        sta     RIDX
WS2:    clc                     ; a slice, in its two places
        lda     EPOS
        adc     WAHEAD
        and     #31
        bit     WFLG
        bpl     WS3
        ora     #32
WS3:    clc
        adc     #WIN&255
        tay
        lda     FSL
        and     #2
        bne     WS4             ; (the lighter ground)
        lda     #$80
        bne     WS4A
WS4:    lda     #0
WS4A:   ora     RBEND
        tax
        lda     WFLG
        eor     #WF_HALF
        sta     WFLG
        bmi     WS4B
        inc     WAHEAD          ; both are written
        inc     FSL
        dec     RLEFT
WS4B:   stx     FNRSEL+FH_BSL
        sty     FNRSEL+FH_BDL
        lda     #WIN>>8-$18
        sta     FNRSEL+FH_BDH
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
        sec
        rts
WS5:    lda     WFLG            ; a thing
        and     #7
        beq     WS9
        sta     DL
        lda     HR              ; its place: the ring's four, less those to come
        sec
        sbc     DL
        and     #3
        asl     a
        asl     a
        adc     #THWIN&255
        sta     DL
        lda     TNEXT           ; (64 of them a buffer)
        and     #$3F
        asl     a
        asl     a
        tax
        lda     TNEXT
        asl     a
        rol     a
        rol     a
        and     #1
        clc
        adc     #FP_SEL1
        sta     FNRSEL+FH_PATHO
        inc     TNEXT
        lda     TNEXT
        cmp     PNTH
        bcc     WS6
        lda     #0
        sta     TNEXT
WS6:    dec     WFLG
        ldy     #4
        lda     DL
; FETCH -- Y bytes from the path buffer's X on, to page 1's A on
FETCH:  sta     FNRSEL+FH_BDL
        stx     FNRSEL+FH_BSL
        sty     FNRSEL+FH_BCNT
        lda     #0
        sta     FNRSEL+FH_BSH
        lda     #1
        sta     FNRSEL+FH_BDH
        lda     #FB_PPOKE
        sta     FNRSEL+FH_BGO
        sec
        rts
WS9:    clc
        rts
