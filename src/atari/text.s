;
; text.s -- the text screen's letters (scr.c has the rest): a string to a
; row, a row cleared. In C these were a frame's work for a few rows.
;
        .export _scr_text, _scr_clear_row
        .import incsp2
        .importzp c_sp, ptr1, ptr2, tmp1

        .include "hw.inc"

ROWS    = 24
COLS    = 40

        .rodata
rowlo:  .repeat ROWS, n
        .byte   <(TEXT + n * COLS)
        .endrepeat
rowhi:  .repeat ROWS, n
        .byte   >(TEXT + n * COLS)
        .endrepeat

        .code

; void __fastcall__ scr_text(uint8_t row, uint8_t col, const char *s):
; s on row `row` from column `col`, as far as the row goes. Small letters
; are shown as capitals; a code under 32 is a space.
_scr_text:
        sta     ptr1
        stx     ptr1+1
        ldy     #1
        lda     (c_sp),y
        tax                     ; the row
        dey
        lda     (c_sp),y        ; the column
        cmp     #COLS
        bcs     @x
        clc
        adc     rowlo,x
        sta     ptr2
        lda     rowhi,x
        adc     #0
        sta     ptr2+1
        sec
        lda     #COLS
        sbc     (c_sp),y
        sta     tmp1            ; how many letters the row still has room for
@l:     lda     (ptr1),y
        beq     @x
        cmp     #'a'
        bcc     @up
        cmp     #'z' + 1
        bcs     @up
        sbc     #31             ; (the carry is clear: 32 off)
@up:    cmp     #32
        bcs     @code
        lda     #32
@code:  cmp     #96             ; ASCII 32-95 are the screen's 0-63
        bcs     @put
        sbc     #31             ; (the carry is clear)
@put:   sta     (ptr2),y
        iny
        cpy     tmp1
        bne     @l
@x:     jmp     incsp2

; void __fastcall__ scr_clear_row(uint8_t row)
_scr_clear_row:
        tax
        lda     rowlo,x
        sta     ptr2
        lda     rowhi,x
        sta     ptr2+1
        lda     #0
        ldy     #COLS - 1
@c:     sta     (ptr2),y
        dey
        bpl     @c
        rts
