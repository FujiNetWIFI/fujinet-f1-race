; link.inc -- what the two banks with a part of the link agree on.
NS_OPEN EQU     1               ; (NSTATE) a transaction is out:
NS_STAT EQU     2
NS_READ EQU     3
NS_WRITE EQU    4
NS_D1   EQU     $10             ; (a race: steps of ours, nothing out) a moment: its phase,
NS_D2   EQU     $11             ;   the lamps' count, our place,
NS_D3   EQU     $12             ;   how many cars,
NS_D4   EQU     $13             ;   the car;
NS_SKIP EQU     $14             ;   on to a frame's end;
NS_S2   EQU     $15             ; our car's word: its sums,
NS_S2B  EQU     $16             ;   the other half of them,
NS_S3   EQU     $17             ;   the transaction,
NS_S4   EQU     $18             ;   its bytes, a few at a time
NS_DEAD EQU     $FF
CREDIT  EQU     48

RW:     sta     FNRSEL,x        ; register X = A
        sta     FNCMT
        rts
BEGIN:  tay                     ; a transaction with N1: command A, X parameters
        stx     BG1
        lda     #NETDEV
        ldx     #FR_DEV
        jsr     RW
        tya
        ldx     #FR_CMD
        jsr     RW
        lda     BG1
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
        clc
        rts
POSTST: lda     #NCSTAT
        ldx     #2
        jsr     BEGIN
        lda     #0
        jsr     PB
        lda     #0
        jsr     PB
        lda     #NS_STAT
        jmp     GO
