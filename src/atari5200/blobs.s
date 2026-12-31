;
; blobs.s -- the 5200's pictures and tables, each in its bank (f1-a52.cfg):
; the road's rows as strips, which ANTIC reads (S, and X); the tables only
; the rows' code reads (W); the sky's picture (L), copied once to RAM,
; where the display list has it: the sky is on the screen whichever bank
; is in.
;
        .export _ovl_back_copy
        .importzp ptr1, ptr2

        .include "hw.inc"
        .include "tables.inc"

        .assert ROWS_N = 1, error, "the 5200's strips are one stretch of the cartridge"
        .assert ROWS0_AT = $4000, error, "the 5200's strips begin their bank"
        .assert ROWTAB_AT = $4000, error, "the 5200's row tables begin their bank"

        .segment "STRIPS"
        .incbin "rows0.bin"

        .segment "ROWTAB"
        .incbin "rowtab.bin"

; The strips again, at the same addresses, in the bank of the race's C: the
; road is on the screen while that runs.
        .segment "STRIPSX"
        .incbin "rows0.bin"

        .segment "BACKIMG"
back:   .incbin "back.bin"
BACK_LEN = * - back

; void back_copy(void): the sky's picture to RAM (with this bank in:
; tools/atari5200/far.txt)
        .segment "LCODE"
_ovl_back_copy:
        lda     #<back
        sta     ptr1
        lda     #>back
        sta     ptr1+1
        lda     #<BACK
        sta     ptr2
        lda     #>BACK
        sta     ptr2+1
        ldx     #>BACK_LEN
        ldy     #0
@c:     lda     (ptr1),y
        sta     (ptr2),y
        iny
        bne     @c
        inc     ptr1+1
        inc     ptr2+1
        dex
        bpl     @c              ; (whole pages, and the last one whole too: the RAM after it is the variables', not yet used)
        rts
        .assert BACK + (>BACK_LEN + 1) * 256 <= $3400, error, "the sky's copy runs into the variables"
