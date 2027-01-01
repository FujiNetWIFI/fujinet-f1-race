; rows.inc -- a row of words, letter by letter. SAY's are at STR.
U1      EQU     XH
U2      EQU     DL
TV      EQU     PTR             ; (three) a time, hundredths
U3      EQU     SHARE+7
C_TEXT  EQU     $0E
C_HILITE EQU    $1E
C_HEAD  EQU     $9C
C_DIM   EQU     $06
ROWS0   EQU     3               ; the list's first row, the board's
RBEG:   sta     FNRSEL+FH_TROW
        lda     #0
        sta     ROT
        rts
SPC:    lda     #' '
CH:     jsr     POLL
        sta     FNRSEL+FH_TCHR
        inc     ROT
        rts
; CHU -- a letter of the server's: a zero is a space, small ones capitals
CHU:    cmp     #0
        beq     SPC
        cmp     #'a'
        bcc     CH
        and     #$DF
        bne     CH
; PADTO -- spaces to column A (the carry set after)
PADTO:  cmp     ROT
        beq     PT9
        bcc     PT9
        pha
        jsr     SPC
        pla
        bne     PADTO
PT9:    sec
        rts
; SAY -- the words at STR+A, to their zero
SAY:    tax
SA1:    lda     STR,x
        beq     SA9
        jsr     CH
        inx
        bne     SA1
SA9:    rts
; NUM -- A, under a hundred
NUM:    ldy     #'0'
NU1:    cmp     #10
        bcc     NU2
        sbc     #10
        iny
        bne     NU1
NU2:    ora     #'0'
        cpy     #'0'
        beq     NU3
        pha
        tya
        jsr     CH
        pla
NU3:    jmp     CH
; ROWUP -- the row, in ink A
ROWUP:   ldx     FNBTXG
        stx     MTMP
        sta     FNRSEL+FH_TEND
RE1:    jsr     POLL
        lda     FNBTXG
        eor     MTMP
        bpl     RE1
        rts
SEATX:  sta     MTMP            ; X = seat A's place, nine each
        asl     a
        asl     a
        asl     a
        adc     MTMP
        tax
        rts
; NAME -- the name at seat place X, eight columns
NAME:   ldy     #NAME_LEN
NA1:    lda     RSEATS+1,x
        jsr     CHU
        inx
        dey
        bne     NA1
        rts

