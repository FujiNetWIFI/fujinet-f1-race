;
; road.s -- the NES's rows: where the road's middle is on each of its 56
; rows, as the timed loop wants it (crt0.s: the tables t_nt to t_bank, a
; set of 56 from the top of the road down; server/internal/look/nes.go is
; what the picture is held to).
;
; As every 6502 client's: from the eye, x is the middle's place across and
; dx its lean a row, both in 256ths of a pixel; going up a row, x += dx and
; dx += the bend's of the slice the row is on. A row's source line in the
; name table has the road's middle at pixel 128, so the slide is 128 less
; x's pixels: nine bits, the ninth the table beside it, which is ground;
; past that either way the whole row is ground. The slice says the rest:
; the kerb's colour and the dash (a bank of tiles), the ground's band
; (which copy of the source line).
;
; Here that is in two: this file's part is the slices' (which half slice a
; row is on, and what that says: t_bank, t_ys, t_ylo, t_ddx, t_ddxs), and
; the slide and lean at the eye (f_s, f_dx); the sums up the road are the
; timed loop's, in the cycles it has to spare (rowsum.inc), a frame on.
;
; What a half slice says is kept in a ring of 256 of them, 128 slices: the
; eye's is at ring0, and the ring is filled as far in front of it as a row
; can be; as the eye goes on a slice, one more is filled.
;
        .export _road_pre, _ovl_road_rows, _road_sums, _road_reset, _road_slices, _shift_new
        .exportzp eyeslice, eyefrac, _f_sl, _f_sm, _f_sh, _f_dxl, _f_dxm
        .import t_nt, t_ys, t_xs, t_lo, t_bank, t_ylo, t_ddx, t_ddxs, tddx
        .importzp _car_slice, _car_frac, _car_lat, _set_made
        .importzp wsl, wsm, wsh, wdxl, wdxm, wdxh
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3

        .include "nes.inc"
        .include "tables.inc"
        .include "rowsum.inc"

OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice
RING_AHEAD = VIEW_AHEAD + 2     ; slices from the eye's that the ring has

        .zeropage
eyeslice: .res 2
eyefrac:  .res 1
_f_sl:  .res 1          ; the slide at the eye: 256ths of a pixel,
_f_sm:  .res 1          ; pixels,
_f_sh:  .res 1          ; and the table beside
_f_dxl: .res 1          ; the lean a row there
_f_dxm: .res 1
ring0:  .res 1          ; the eye's slice's place in the ring
rfill:  .res 1          ; slices of the ring that are filled, from the eye's

        .bss
_road_slices: .res 2    ; the lap's slices
_shift_new: .res 1      ; how far the sky is slid in the set being made
hb:     .res 2          ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:    .res 2
lat:    .res 1
rslice: .res 2          ; the slice ring0 is
rnext:  .res 2          ; the next slice to fill
; the ring: a half slice's
s_zb:   .res 256        ; bank of tiles, and bit 7 for the ground's second colour
s_ddx:  .res 256        ; bend: what the lean gains a row,
s_ddxs: .res 256        ; and its sign

        .segment "CODE2"

; void road_reset(void): a new circuit
_road_reset:
        lda     #0
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        sta     rfill           ; (the ring is empty, and its slice is none)
        lda     #$FF
        sta     rslice
        sta     rslice+1
        rts

; void road_pre(void): the eye, and the sky where its heading has it
_road_pre:
        jsr     eye
        jsr     keep
        ; (on into the heading)

; the heading at the eye, and what it makes the sky's slide: hb is kept
; for the start of slice hbs, and walked on to the eye's
heading: lda    hbs
        cmp     eyeslice
        bne     @walk
        lda     hbs+1
        cmp     eyeslice+1
        beq     @here
@walk:  jsr     bendat          ; the bend of slice hbs
        clc
        adc     hb+1            ; (256ths: a bend is the high byte)
        sta     hb+1
        inc     hbs
        bne     @w
        inc     hbs+1
@w:     lda     hbs
        cmp     _road_slices
        bne     heading
        lda     hbs+1
        cmp     _road_slices+1
        bne     heading
        lda     #0              ; round the lap: it starts again
        sta     hbs
        sta     hbs+1
        sta     hb
        sta     hb+1
        beq     heading
        ; head = hb + bend * eye's fraction; the slide is head >> 6
@here:  jsr     bendat
        sta     tmp1
        lda     hb
        sta     ptr2
        lda     hb+1
        sta     ptr2+1
        lda     tmp1
        beq     @sum
        bpl     @pos
        eor     #$FF
        clc
        adc     #1
@pos:   tax                     ; |bend| times the fraction
@mul:   lda     tmp1
        bmi     @sub
        clc
        lda     ptr2
        adc     eyefrac
        sta     ptr2
        bcc     @nx
        inc     ptr2+1
        bcs     @nx
@sub:   sec
        lda     ptr2
        sbc     eyefrac
        sta     ptr2
        bcs     @nx
        dec     ptr2+1
@nx:    dex
        bne     @mul
@sum:   lda     ptr2            ; (head >> 6) & 255
        asl     a
        rol     ptr2+1
        asl     a
        rol     ptr2+1
        lda     ptr2+1
        sta     _shift_new
        rts

; A = the bend of slice hbs, -7 to 7
bendat: clc
        lda     hbs
        adc     #<TRACK
        sta     ptr1
        lda     hbs+1
        adc     #>TRACK
        sta     ptr1+1
        ldy     #0
        lda     (ptr1),y
        and     #$0F
        sec
        sbc     #7
        rts

; the eye: OWN_UNITS behind the car, on its line across the road
eye:    sec
        lda     _car_frac+1
        sbc     #OWN_UNITS
        sta     eyefrac
        lda     _car_slice
        sbc     #0
        sta     eyeslice
        lda     _car_slice+1
        sbc     #0
        sta     eyeslice+1
        bcs     @in
        clc
        lda     eyeslice
        adc     _road_slices
        sta     eyeslice
        lda     eyeslice+1
        adc     _road_slices+1
        sta     eyeslice+1
@in:    lda     _car_lat+1
        sta     lat
        ; the middle: x = 128.5 pixels - lat * 460;  the lean: dx = lat * 8.
        ; The slide is 128 less x's pixels: kept as $80FF - x, whose pixels
        ; are that, it is $7F + lat * 460.
        bpl     @abs
        eor     #$FF
        clc
        adc     #1
@abs:   sta     tmp1            ; |lat|
        ; p = |lat| * 460 = |lat| * (4 + 8 + 64 + 128 + 256), sixteen bits
        asl     a
        asl     a
        sta     ptr2            ; |lat| * 4 (two bytes: |lat| is under 128)
        lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     ptr2+1
        lda     ptr2
        sta     ptr1
        lda     ptr2+1
        sta     ptr1+1          ; the sum so far: 4
        jsr     @twice          ; 8
        jsr     @more
        jsr     @twice
        jsr     @twice
        jsr     @twice          ; 64
        jsr     @more
        jsr     @twice          ; 128
        jsr     @more
        clc                     ; 256
        lda     ptr1+1
        adc     tmp1
        sta     ptr1+1
        ; d = |lat| * 8
        lda     tmp1
        asl     a
        asl     a
        asl     a
        sta     _f_dxl
        lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     _f_dxm
        lda     lat
        bmi     @left
        ; right of the middle: the slide $7F + p; the lean as it is
        clc
        lda     #$7F
        adc     ptr1
        sta     _f_sl
        lda     #0
        adc     ptr1+1
        sta     _f_sm
        lda     #0
        adc     #0
        sta     _f_sh
        rts
        ; left: $7F - p; the lean negated
@left:  sec
        lda     #$7F
        sbc     ptr1
        sta     _f_sl
        lda     #0
        sbc     ptr1+1
        sta     _f_sm
        lda     #0
        sbc     #0
        sta     _f_sh
        sec
        lda     #0
        sbc     _f_dxl
        sta     _f_dxl
        lda     #0
        sbc     _f_dxm
        sta     _f_dxm
        rts
@twice: asl     ptr2
        rol     ptr2+1
        rts
@more:  clc
        lda     ptr1
        adc     ptr2
        sta     ptr1
        lda     ptr1+1
        adc     ptr2+1
        sta     ptr1+1
        rts

; ---- the ring ------------------------------------------------------------------
; A zone is the slice's two low bits doubled, and the half: the kerb is
; white on a slice's second half, the dash is on every other slice, the
; ground's band changes every second slice. 8: the line itself (the lap's
; first slice's first half): the road white from edge to edge. A zone's
; bank of tiles, and bit 7 for the ground's second colour:
tzb:    .byte   2, 3, 0, 1, $82, $83, $80, $81, 4

; The ring is where the eye is: on as many slices as the eye has gone (if
; that is more than the ring has, or the eye has gone back, it is begun
; again), then filled to RING_AHEAD.
keep:   lda     rslice
        cmp     eyeslice
        bne     @on
        lda     rslice+1
        cmp     eyeslice+1
        beq     @fill
@on:    lda     rfill
        beq     @again
        dec     rfill
        inc     ring0
        inc     ring0
        inc     rslice
        bne     @lap
        inc     rslice+1
@lap:   lda     rslice
        cmp     _road_slices
        bne     keep
        lda     rslice+1
        cmp     _road_slices+1
        bne     keep
        lda     #0
        sta     rslice
        sta     rslice+1
        beq     keep
@again: lda     eyeslice
        sta     rslice
        sta     rnext
        lda     eyeslice+1
        sta     rslice+1
        sta     rnext+1
@fill:  lda     rfill
        cmp     #RING_AHEAD
        bcs     @done
        jsr     slice
        jmp     @fill
@done:  rts

; Slice rnext into the ring, after those it has: its two halves.
slice:  lda     rfill
        asl     a               ; (under 128: the carry is clear)
        adc     ring0
        tax
        clc
        lda     rnext+1
        adc     #>TRACK
        sta     ptr1+1
        lda     #0
        sta     ptr1
        ldy     rnext
        lda     (ptr1),y
        and     #$0F
        tay
        lda     tddx,y
        sta     s_ddx,x
        sta     s_ddx+1,x
        asl     a               ; its sign, a byte of it
        lda     #0
        sbc     #0
        eor     #$FF
        sta     s_ddxs,x
        sta     s_ddxs+1,x
        lda     rnext
        and     #3
        asl     a
        tay
        lda     tzb,y
        sta     s_zb,x
        lda     tzb+1,y
        sta     s_zb+1,x
        lda     rnext
        ora     rnext+1
        bne     @no
        lda     tzb+8           ; the line
        sta     s_zb,x
@no:    inc     rfill
        inc     rnext
        bne     @lap
        inc     rnext+1
@lap:   lda     rnext
        cmp     _road_slices
        bne     @x
        lda     rnext+1
        cmp     _road_slices+1
        bne     @x
        lda     #0
        sta     rnext
        sta     rnext+1
@x:     rts
        .assert <TRACK = 0, error, "the circuit's table begins a page"

; void road_sums(void): the loop's sums for the set being made, here and
; now: a race's first frame, with the display off.
_road_sums:
        PARAMS
        clc
        lda     _set_made
        adc     #VIEW_N - 1
        tay
        ldx     #VIEW_N
sumrow: SUMS1
        SUMS2
        dey
        dex
        bne     sumrow
        rts

; ---- the rows -----------------------------------------------------------------
; (A bank of their own at $8000, PRG_ROWS: each row has its own lines of
; code.)
        .segment "ROWS6"

; A row, the nearest first: its half slice (the eye's fraction and the
; row's distance, 256ths of a slice: the sum's top nine bits), and from the
; ring what that says, into the set's tables at the row's place from the
; top.
.macro  NROW    r, zlo, zhi2, ya, yb
        .local  bb, done
        clc
        lda     eyefrac
        adc     #zlo
        rol     a               ; (the sum's top two bits, nine in all)
        and     #1
        rol     a
        adc     #zhi2
        adc     ring0           ; (no carry: a row is 129 half slices on at most)
        tay
        lda     s_ddx,y
        sta     t_ddx + VIEW_N - 1 - r,x
        lda     s_ddxs,y
        sta     t_ddxs + VIEW_N - 1 - r,x
        lda     s_zb,y
        .if (ya) = (yb)
        and     #$7F
        sta     t_bank + VIEW_N - 1 - r,x
        .else
        bmi     bb
        sta     t_bank + VIEW_N - 1 - r,x
        lda     #ya
        sta     t_ys + VIEW_N - 1 - r,x
        lda     #((ya) & $38) << 2
        sta     t_ylo + VIEW_N - 1 - r,x
        jmp     done
bb:     and     #$7F
        sta     t_bank + VIEW_N - 1 - r,x
        .endif
        lda     #yb
        sta     t_ys + VIEW_N - 1 - r,x
        lda     #((yb) & $38) << 2
        sta     t_ylo + VIEW_N - 1 - r,x
done:
        .assert (zhi2) + 3 < 2 * RING_AHEAD, error, "a row past the ring's slices"
.endmacro

; void road_rows(void): the 56 rows' slices, into the set of tables being
; made (after road_pre: the eye, the ring)
_ovl_road_rows:               ; (reached through tools/nes/far.txt's wrapper)
        ldx     _set_made
        .include "rowcode.inc"
        rts
