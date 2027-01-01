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
        jmp     IN0
DSTART:
IN0:    lda     #PAGES&255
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
IN2:    lda     (PTR),y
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
IN9:    lda     #ENFRAME
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO
PAGES:
        INCLUDE "planes.inc"
        END
