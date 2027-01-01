; stail.inc -- the spike's fixed tail: the bank switch, the road's way from
; one bank of rows to the next, the cold stub.
        ORG     MGOTO
; MGOTO -- select bank A and enter it at $1000 with a fresh stack.
        ldx     #$FF
        txs
        clc
        adc     #FH_BANK
        tax
        sta     FNRSEL,x
        jmp     $1000
; KFIRST -- into the road's first bank (its rows begin at $1003).
KFIRST: sta     FNRSEL+FH_BANK+BKROAD0
        jmp     $1003
; KNEXTn -- from a bank of the road's rows to the next, in a row's first
; line: seven cycles, and the jump here three.
KNEXT1: sta     FNRSEL+FH_BANK+BKROAD1
        jmp     $1003
KNEXT2: sta     FNRSEL+FH_BANK+BKROAD2
        jmp     $1003
KNEXT3: sta     FNRSEL+FH_BANK+BKROAD3
        jmp     $1003
KNEXT4: sta     FNRSEL+FH_BANK+BKROAD4
        jmp     $1003
; KDONE -- the road is drawn: the words.
KDONE:  sta     FNRSEL+FH_BANK+BKWORDS
        jmp     $1003
; K36LE0, K36LE1 -- the late way into the 36-column kernel: its last bank of
; a frame parity, which draws its rows 12 and 13. Seven cycles, as its own
; hand-over from bank to bank.
K36LE0: sta     FNRSEL+FH_BANK+K36BK0+K36NBK-1
        jmp     $1000
K36LE1: sta     FNRSEL+FH_BANK+K36BK0+K36NBK+K36NBK-1
        jmp     $1000
MCOLD:  sei
        cld
        ldx     #$FF
        txs
        lda     #ENCOLD
        sta     MENT
        lda     #FNAM1
        sta     FNRSEL+FH_ARM1
        lda     #FNAM2
        sta     FNRSEL+FH_ARM2
        lda     #BKBOOT
        jmp     MGOTO
        ORG     $1FFC
        DW      MCOLD
        DW      MCOLD
