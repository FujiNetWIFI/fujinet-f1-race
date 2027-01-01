; stest.asm -- the rig's (SHAPE = $C0): the scripted drive of
; server/internal/car's test, 6000 steps on a lap of 200 slices whose bend
; the script sets; its sum is left in BSRC, and BSRC+2 = $A5 says it is
; done. (script.inc, from server/cmd/vcsgen: twenty steps an entry: the
; wheel, what is pressed, the bend.)
        CPU     6502
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "sdefs.inc"
        INCLUDE "tail.inc"
        ORG     $1000
        jmp     TGO
DSTART:
TSTEP   EQU     ROWX            ; steps to go at this entry,
TLEFT   EQU     ROWX+1          ;   entries to go (two bytes)
TPTR    EQU     ROWX+3
TBEND   EQU     ROWX+5
TN      EQU     ROWX+6
BSRC    EQU     ROWX+7          ; the sum, and that it is done
TGO:    ldx     #11
        lda     #0
T0:     sta     CSLICE,x
        dex
        bpl     T0
        sta     BSRC
        sta     BSRC+1
        sta     BSRC+2
        lda     #SCRIPT&255
        sta     TPTR
        lda     #SCRIPT>>8
        sta     TPTR+1
        lda     #300&255
        sta     TLEFT
        lda     #300>>8
        sta     TLEFT+1
T1:     ldy     #0
        lda     (TPTR),y
        sta     INSTR
        iny
        lda     (TPTR),y
        sta     INFLG
        iny
        lda     (TPTR),y
        sta     TBEND
        lda     #20
        sta     TSTEP
T2:     jsr     CARSTEP
        lda     #0
        sta     TN
T3:     lda     BSRC            ; the sum times 31, and a byte of the car
        sta     DL
        lda     BSRC+1
        sta     DH
        ldx     #5
T4:     asl     DL
        rol     DH
        dex
        bne     T4
        sec
        lda     DL
        sbc     BSRC
        sta     DL
        lda     DH
        sbc     BSRC+1
        sta     DH
        ldx     TN
        clc
        lda     DL
        adc     CSLICE,x
        sta     BSRC
        lda     DH
        adc     #0
        sta     BSRC+1
        inc     TN
        lda     TN
        cmp     #12
        bne     T3
        lda     INFLG
        and     #IN_GAS+IN_BRAKE
        sta     INFLG
        dec     TSTEP
        bne     T2
        clc
        lda     TPTR
        adc     #3
        sta     TPTR
        bcc     T5
        inc     TPTR+1
T5:     lda     TLEFT
        bne     T6
        dec     TLEFT+1
T6:     dec     TLEFT
        lda     TLEFT
        ora     TLEFT+1
        bne     T1
        lda     #$A5
        sta     BSRC+2
T9:     jmp     T9
CARBEND MACRO
        lda     TBEND
        ENDM
CARLAPC MACRO
        lda     CSLICE
        cmp     #200
        bne     C_X
        ENDM
        INCLUDE "car.inc"
        INCLUDE "script.inc"
        END
