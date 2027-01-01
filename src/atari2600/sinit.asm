; sinit.asm -- once, at the start: the cartridge's three pages that every
; bank can read (the pictures of what stands on the road, and their
; colours), a poke a byte: the cartridge has one slot, so each is waited
; for. Back to the boot bank's frame.
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        lda     MENT
        cmp     #ENRACE
        bne     INR
        jmp     IRACE
INR:
        cmp     #ENSEEK
        bne     IN0
ISEEK:  jsr     SEEK
        IFDEF   LINKED
        jsr     BLAST
        lda     #0              ; (the clock: the stack has been in it)
        sta     CLKF
        sta     CLKS
        sta     CLKMT
        sta     KMHB
        ENDIF
        lda     #ENFRAME
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
DSTART:
IN0:    IFDEF   LINKED
        lda     #2              ; (black, and frames, from the first)
        sta     VBLANK
        lda     #1
        sta     TIM1T
        ENDIF
        lda     #PAGES&255
        sta     PTR
        lda     #PAGES>>8
        sta     PTR+1
IN1:    ldy     #0
        lda     (PTR),y
        bmi     IN9
        sta     K0              ; the page,
        iny
        lda     (PTR),y
        sta     K1              ;   the first byte,
        iny
        lda     (PTR),y
        sta     KEND            ;   how many, and whether they are all the same
        iny
IN2:    jsr     BPOLL
        lda     (PTR),y
        sta     FNRSEL+FH_BSL
        ldx     K1
        stx     FNRSEL+FH_BDL
        ldx     K0
        stx     FNRSEL+FH_BDH
        lda     FNBGEN
        sta     MTMP
        lda     #FB_POKE
        sta     FNRSEL+FH_BGO
IN3:    lda     FNBGEN
        cmp     MTMP
        beq     IN3
        inc     K1
        bit     KEND
        bmi     IN4
        iny
IN4:    dec     KEND
        lda     KEND
        and     #$7F
        bne     IN2
        bit     KEND
        bpl     IN5
        iny
IN5:    tya
        clc
        adc     PTR
        sta     PTR
        bcc     IN1
        inc     PTR+1
        bne     IN1
        ; the 36-column kernel on, and its two rows of words
IN9:    lda     #1
        sta     FNRSEL+FH_BSL
        lda     #$FF
        sta     FNRSEL+FH_BSH
        lda     #0
        sta     FNRSEL+FH_BDL
        sta     FNRSEL+FH_BDH
        sta     FNRSEL+FH_BCNT
        lda     FNBGEN
        sta     MTMP
        lda     #FB_K36
        sta     FNRSEL+FH_BGO
IN10:   jsr     BPOLL
        lda     FNBGEN
        cmp     MTMP
        beq     IN10
        IFNDEF  LINKED
        jsr     LABELS
        ELSE                    ; (the link's build: the circuit is the server's)
        jsr     BLAST
        lda     #ENID
        sta     MENT
        lda     #BKID
        jmp     MGOTO
        ENDIF
        jsr     LOAD
        jsr     SEEK
        lda     #ENFRAME
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
; BPOLL -- blank frames go on while the cartridge is filled: to be come to
; every thousand cycles at least. The long timer is a whole picture; its last
; tick is waited out here, so a frame is 262 lines to the cycle. (A, X kept.)
BPOLL:  IFDEF   LINKED
        pha
        bit     TIMINT
        bmi     BPO2
        lda     INTIM
        beq     BPO1
        cmp     #$40
        bcc     BPO9
        bcs     BPO2
BPO1:   bit     TIMINT
        bpl     BPO1
BPO2:   lda     #2
        sta     WSYNC
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        IFDEF   PAL
        REPT    10
        sta     WSYNC
        ENDM
        lda     #22             ; (296 lines)
        ELSE
        lda     #19             ; (256 lines)
        ENDIF
        sta     T1024T
BPO9:   pla
        ENDIF
        rts
        IFDEF   LINKED
BLAST:  bit     TIMINT          ; the last of them: out, and a frame begins
        bpl     BLAST
        lda     #1              ; (the boot bank's overscan wait)
        sta     TIM1T
        rts
        ENDIF
; LABELS -- the race's two rows of words
LABELS:
        ldx     #0
        lda     #12
IN11:   jsr     BPOLL
        sta     FNRSEL+FH_TROW
        ldy     #36
IN12:   lda     WORDS,x
        sta     FNRSEL+FH_TCHR
        inx
        dey
        bne     IN12
        lda     FNBTXG
        sta     MTMP
        lda     #$0E
        sta     FNRSEL+FH_TEND
IN13:   jsr     BPOLL
        lda     FNBTXG
        eor     MTMP
        bpl     IN13
        lda     #13
        cpx     #72
        bne     IN11
        rts
; the race begins: its two rows of words, the eye, the window from there
IRACE:
        jsr     LABELS
        sec                     ; (what was read and not come to is taken: the
        lda     REND            ;   server counts it)
        sbc     RPOS
        clc
        adc     LCRED
        sta     LCRED
        lda     #0
        sta     RPOS
        sta     REND
        ldx     #CLAPS-CSPEED   ; the car at rest (where it is, is the server's word)
        lda     #0
IR1:    sta     CSPEED,x
        dex
        bpl     IR1
        sta     CFRAC
        sta     OSPD
        sta     LTMO
        sta     AUDV0
        sta     AUDV1
        lda     #$FF            ; (all the words' letters)
        sta     LTURN
        lda     #$7F            ; (no other car yet)
        sta     OSLICE+1
        lda     NF
        and     #~NF_GO&255
        sta     NF
        sec
        lda     CFRAC+1
        sbc     #160
        sta     EFRAC
        lda     CSLICE
        sbc     #0
        sta     ESLICE
        lda     CSLICE+1
        sbc     #0
        sta     ESLICE+1
        bcs     RA1
        lda     PSLEN
        sbc     #0
        sta     ESLICE
        lda     PSLEN+1
        sbc     #0
        sta     ESLICE+1
RA1:    lda     CLAT+1
        sta     ELAT
        jmp     ISEEK

; LOAD -- the circuit (the spike's: from here) into the path buffers, and
; its sizes into page 1
LOAD:   lda     #CRUNS&255
        sta     PTR
        lda     #CRUNS>>8
        sta     PTR+1
        lda     #FP_SEL0
        ldx     #NRUNS*2&255
        jsr     LD1
        lda     #CTHINGS&255
        sta     PTR
        lda     #CTHINGS>>8
        sta     PTR+1
        lda     #FP_SEL1
        ldx     #NTHNGS1
        jsr     LD1
        inc     PTR+1
        lda     #FP_SEL2
        ldx     #NTHNGS2        ; (none: a circuit of 64 things and fewer)
        beq     LD0
        jsr     LD1
LD0:
        ldx     #3
LD3:    lda     SIZES,x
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
        bpl     LD3
        rts
SIZES:  DW      SLICES
        DB      NTHINGS,NRUNS
LD1:    sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldy     #0
LD2:    lda     (PTR),y
        sta     FNRSEL+FH_PATHC
        iny
        dex
        bne     LD2
        rts
; LANDED -- the blit is done: FNBGEN is not Y
LANDED: jsr     BPOLL           ; (the real cartridge takes its time)
        cpy     FNBGEN
        beq     LANDED
        rts

; SEEK -- the window from the eye's slice on: the run that slice is in, the
; first thing at it or past it
SEEK:   lda     #0
        sta     RIDX
        sta     WFLG
        sta     EPOS
        sta     WAHEAD
        sta     HR
        sta     TOFF
        sta     TNEXT
        lda     ESLICE
        sta     FSL
        sta     XL
        lda     ESLICE+1
        sta     XH
SE1:    jsr     BPOLL
        lda     RIDX            ; run by run
        asl     a
        tax
        ldy     FNBGEN
        sty     K0
        lda     #FP_SEL0
        sta     FNRSEL+FH_PATHO
        ldy     #2
        lda     #RUNW&255
        jsr     FETCH
        ldy     K0
        jsr     LANDED
        inc     RIDX
        sec
        lda     XL
        sbc     RUNW
        tay
        lda     XH
        sbc     #0
        bcc     SE2
        sta     XH
        sty     XL
        bcs     SE1
SE2:    sec
        lda     RUNW
        sbc     XL
        sta     RLEFT
        lda     RUNW+1
        sta     RBEND
        lda     RIDX
        cmp     PNRUN
        bcc     SE3
        lda     #0
        sta     RIDX
SE3:    jsr     BPOLL
        ldy     FNBGEN
        sty     K0
        jsr     WINSTEP
        ldy     K0
        jsr     LANDED
        lda     WAHEAD
        cmp     #32
        bcc     SE3
SE4:    jsr     BPOLL
        lda     #1              ; the things, one by one into the ring's first place
        sta     WFLG
        sta     HR
        lda     TNEXT
        sta     K1
        ldy     FNBGEN
        sty     K0
        jsr     WINSTEP
        ldy     K0
        jsr     LANDED
        lda     THWIN
        cmp     ESLICE
        lda     THWIN+1
        sbc     ESLICE+1
        bcs     SE5
        lda     TNEXT           ; (none before the line: the lap's first)
        bne     SE4
        beq     SE4A
SE5:    lda     K1
        sta     TNEXT
SE4A:   lda     #4
        sta     WFLG
        lda     #0
        sta     HR
SE6:    jsr     BPOLL
        ldy     FNBGEN
        sty     K0
        jsr     WINSTEP
        bcc     SE7
        ldy     K0
        jsr     LANDED
        jmp     SE6
SE7:    rts
        INCLUDE "win.inc"
        INCLUDE "circuit.inc"
WORDS:  DB      "   LAP 0            TIME 0'00\"0     "
        DB      "   000 KM/H         GEAR 1    P1    "
PAGES:
        INCLUDE "planes.inc"
        END
