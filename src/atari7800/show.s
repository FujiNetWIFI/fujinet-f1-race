;
; show.s -- the 7800's pictures, written into the slots' lists: the end of
; sprites.s's work, in a bank of its own, for it is long. Every slot has
; its own lines of code here (gen/atari7800/slotcode.inc), with the
; slot's addresses in them: a picture going up its slots counts nothing
; and looks nothing up, and a slot of it is some 70 cycles.
;
; spr_frame (sprites.s) has said what this frame shows: `_spr_n` pictures,
; the farthest first (c_row: its row, $FF left out; c_pid: its kind and
; width; c_x: its left edge; c_pal: its header's palette and width;
; c_cut: the first slot it may be in). A slot's list has room for six
; headers after its strip (and the player's car): `fill` counts them, from
; FILL0 by fours to FILL_FULL, whatever set is being made.
;
        .import w_pslots, w_pfirst, w_part_lo, w_part_hi, w_part_n
        .import _spr_n, c_row, c_pid, c_x, c_pal, c_cut
        .import fill, cur_s, cur_n, curc, old_s, old_n, oldc
        .importzp alo, opal, ohp, k, nsl, ocut, pi, sn
        .importzp buf, buf_r
        .importzp tmp1, tmp2

        .include "hw78.inc"
        .include "tables.inc"
        FARX    _spr_show

        .bss
first:  .res 1
rbase:  .res 1
count:  .res 1

        .segment "WRODATA"
runb:   .byte   0, RUNS, 2 * RUNS       ; a set's runs (as sprites.s's)

        .segment "WCODE"
; void spr_show(void): after spr_frame
_spr_show:
        lda     #0
        sta     first
@each:  ldx     first
        cpx     _spr_n
        bcs     @keep
        lda     c_row,x
        bmi     @gone
        jsr     picture
@gone:  inc     first
        bne     @each           ; (always)
        ; this time's runs of slots: for the next time this set is made
        ; (spr_frame ends their lists first); and their slots counted as
        ; empty again, for the next frame
@keep:  ldx     buf
        lda     runb,x
        sta     rbase
        lda     curc
        sta     oldc,x
        beq     @x
        ldy     rbase
        ldx     #0
@copy:  stx     first
        lda     cur_n,x
        sta     old_n,y
        sta     count
        lda     cur_s,x
        sta     old_s,y
        tax
        lda     #FILL0
@rs:    sta     fill,x
        inx
        dec     count
        bne     @rs
        iny
        ldx     first
        inx
        cpx     curc
        bne     @copy
@x:     rts

; A run of slots has something put in its lists: from slot X, A of them.
; (No room for it in the list of runs: the carry set.)
run:    ldy     curc
        cpy     #RUNS
        bcs     @x
        sta     cur_n,y
        txa
        sta     cur_s,y
        inc     curc
        clc
@x:     rts

; Picture X of the list, into the lists of the slots it stands in: from
; its row's slot up, a part at a time, two pages a slot. A slot whose
; list is full does not get it.
picture:
        lda     c_x,x
        sta     ohp
        lda     c_pal,x
        sta     opal
        lda     c_cut,x
        sta     ocut
        ldy     c_pid,x
        lda     w_pfirst,y
        sta     pi
        lda     w_pslots,y
        sta     nsl
        lda     c_row,x
        sta     sn
        clc                     ; no higher than the top slot that has a list
        adc     nsl
        cmp     #PSLOTS + 1
        bcc     @fits
        lda     #PSLOTS
        sbc     sn              ; (the carry is set)
        sta     nsl
@fits:  lda     nsl
        beq     @x
        ldx     sn
        jsr     run
        bcs     @x
@part:  ldy     pi
        lda     w_part_lo,y
        sta     alo
        lda     w_part_n,y      ; this part's slots: no more than are left
        cmp     nsl
        bcc     @all
        lda     nsl
@all:   sta     k
        sec                     ; (what is left after it)
        lda     nsl
        sbc     k
        sta     nsl
        lda     w_part_hi,y
        tay                     ; Y: the page of a slot's lower line
        ldx     sn
        cpx     ocut
        bcs     @go
        ; behind the player's car: not in the car's slots (those under `ocut`)
        sec
        lda     ocut
        sbc     sn              ; so many slots of it are passed by
        cmp     k
        bcc     @some
        clc                     ; (all of this part)
        lda     sn
        adc     k
        sta     sn
        bne     @next           ; (always)
@some:  sta     tmp1
        asl     a               ; (two pages a slot)
        sta     tmp2
        tya
        clc
        adc     tmp2
        tay
        sec
        lda     k
        sbc     tmp1
        sta     k
        ldx     ocut
@go:    clc                     ; slots X to X + k - 1; the next part begins after them
        txa
        adc     k
        sta     sn
        jsr     slots
@next:  lda     nsl
        beq     @x
        inc     pi
        bne     @part           ; (always)
@x:     rts

; k slots from slot X: a header each (alo, opal, page Y and two on a
; slot, ohp), and the list's end after it
slots:  lda     w_hi,x
        pha
        lda     w_lo,x
        pha
        rts

.macro  SLOTCODE slot, at
.ident(.sprintf("w%d", slot)):
        lda     fill + slot
        cmp     #FILL_FULL
        bcs     :+
        adc     #4              ; (the carry is clear, and stays so)
        sta     fill + slot
        adc     buf_r           ; the set's part of the list's address
        tax
        lda     alo
        sta     SLOTS + S_STEP * slot + at - FILL0 - 4,x
        lda     opal
        sta     SLOTS + S_STEP * slot + at - FILL0 - 3,x
        tya
        sta     SLOTS + S_STEP * slot + at - FILL0 - 2,x
        lda     ohp
        sta     SLOTS + S_STEP * slot + at - FILL0 - 1,x
        lda     #0              ; (a header with no width: the list ends)
        sta     SLOTS + S_STEP * slot + at - FILL0 + 1,x
:       iny
        iny
        dec     k
        bne     :+
        rts
:
.endmacro
        .include "slotcode.inc"
        rts

        .segment "WRODATA"
w_lo:
        .repeat PSLOTS, i
        .byte   <(.ident(.sprintf("w%d", i)) - 1)
        .endrepeat
w_hi:
        .repeat PSLOTS, i
        .byte   >(.ident(.sprintf("w%d", i)) - 1)
        .endrepeat
