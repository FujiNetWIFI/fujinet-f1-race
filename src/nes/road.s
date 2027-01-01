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
        .export _road_pre, _road_rows, _road_reset, _road_slices, _shift_new, rsl, rsh
        .exportzp eyeslice, eyefrac
        .import t_nt, t_ys, t_xs, t_lo, t_bank, tddx
        .importzp _car_slice, _car_frac, _car_lat, _shown
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3

        .include "nes.inc"
        .include "tables.inc"

OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice

        .zeropage
eyeslice: .res 2
eyefrac:  .res 1
xl:     .res 1          ; the road's middle: 256ths of a pixel,
xm:     .res 1          ; pixels,
xh:     .res 1          ; and whether it is off the screen's left or right
dxl:    .res 1          ; its lean a row
dxm:    .res 1
ddx:    .res 1          ; the slice's bend's
ddxs:   .res 1
lasth:  .res 1          ; the last row's half slice ($FF: look again)
lastk:  .res 1          ; ...and its slice, counted from the eye's
lastv:  .res 1          ; ...and that slice's byte in the circuit's table
tp0:    .res 2          ; the eye's slice in the table
linek:  .res 1          ; the line's slice, counted from the eye's ($FF: out of sight)
zb0:    .res 1          ; the eye's slice's two low bits
half:   .res 1
zs:     .res 1          ; the row's zone, less the half's bit
zline:  .res 1          ; 8 on the line's slice
zbank:  .res 1          ; the zone's bank of tiles,
zband:  .res 1          ; ...and bit 7 set for the ground's second colour

        .bss
_road_slices: .res 2    ; the lap's slices
_shift_new: .res 1      ; how far the sky is slid in the set being made
hb:     .res 2          ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:    .res 2
lat:    .res 1
rsl:    .res VIEW_N     ; a row's slide, all sixteen bits of it (sprites.s: where the road's middle is)
rsh:    .res VIEW_N

        .segment "CODE2"

; void road_reset(void): a new circuit
_road_reset:
        lda     #0
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        rts

; void road_pre(void): the eye, and the sky where its heading has it
_road_pre:
        jsr     eye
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
        ; x = 128.5 pixels - lat * 460;  dx = lat * 8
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
        sta     dxl
        lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     dxm
        lda     lat
        bmi     @left
        ; right of the middle: x = $8080 - p; dx as it is
        sec
        lda     #$80
        sbc     ptr1
        sta     xl
        lda     #$80
        sbc     ptr1+1
        sta     xm
        lda     #0
        sbc     #0
        sta     xh
        rts
        ; left: x = $8080 + p; dx negated
@left:  clc
        lda     #$80
        adc     ptr1
        sta     xl
        lda     #$80
        adc     ptr1+1
        sta     xm
        lda     #0
        adc     #0
        sta     xh
        sec
        lda     #0
        sbc     dxl
        sta     dxl
        lda     #0
        sbc     dxm
        sta     dxm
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

; ---- the rows -----------------------------------------------------------------
; (A bank of their own at $8000, PRG_ROWS: each row has its own lines of
; code, and they are most of 8K.)
        .segment "ROWS6"

; A zone is the slice's two low bits (counted from the line) doubled, and
; the half: the kerb is white on a slice's second half, the dash is on
; every other slice, the ground's band changes every second slice. 8: the
; line itself (its slice's first half): the road white from edge to edge.
tzbank: .byte   2, 3, 0, 1, 2, 3, 0, 1, 4, 3, 0, 1, 2, 3, 0, 1
tzband: .byte   0, 0, 0, 0, $80, $80, $80, $80, 0, 0, 0, 0, $80, $80, $80, $80

; A row is in another half slice than the row under it (A): on another
; slice, that slice's bend and its zone's bits; then the zone, as the rows'
; stores want it. X is kept.
change: sta     lasth
        lsr     a
        tay                     ; the slice, counted from the eye's
        lda     #0
        rol     a
        sta     half
        cpy     lastk
        beq     @zone
        sty     lastk
        lda     (tp0),y
        cmp     lastv
        beq     @bits
        sta     lastv
        and     #$0F
        tay
        lda     tddx,y
        sta     ddx
        asl     a               ; its sign, a byte of it
        lda     #0
        sbc     #0
        eor     #$FF
        sta     ddxs
        ldy     lastk
@bits:  lda     #0
        sta     zline
        cpy     linek
        bcc     @before
        bne     @past
        lda     #8
        sta     zline
@past:  tya                     ; past the line the slices count from it
        sbc     linek
        bcs     @two            ; (always)
@before: tya
        adc     zb0
@two:   and     #3
        asl     a
        sta     zs
@zone:  lda     half
        bne     @or
        lda     zline
@or:    ora     zs
        tay
        lda     tzbank,y
        sta     zbank
        lda     tzband,y
        sta     zband
        rts

; A row, the nearest first: its slice's half (if that is the last row's,
; nothing new), the slide and the rest into the set's tables at the row's
; place from the top, then on up the screen: x += dx, dx += the bend's.
; (The lean is two bytes, signed: x's top byte moves when the sum of the
; low two carries and the lean is not negative, or does not and it is.)
.macro  NROW    r, zlo, zhi2, ya, yb
        .local  same, ta, tb, bb, ys, neg, done
        clc
        lda     eyefrac
        adc     #zlo
        rol     a               ; (the sum's top two bits, nine in all)
        and     #1
        rol     a
        adc     #zhi2
        cmp     lasth
        beq     same
        jsr     change
same:   sec                     ; the slide: 128 less the middle's pixels
        lda     #128
        sbc     xm
        tay
        sty     rsl + r
        lda     #0
        sbc     xh
        sta     rsh + r
        beq     ta
        cmp     #$FF
        beq     tb
        ldy     #0              ; (all of the road is off the screen: the table of ground)
tb:     lda     #4
ta:     sta     t_nt + VIEW_N - 1 - r,x
        tya
        sta     t_xs + VIEW_N - 1 - r,x
        lsr     a
        lsr     a
        lsr     a
        bit     zband
        bmi     bb
        ora     #((ya) & $38) << 2
        sta     t_lo + VIEW_N - 1 - r,x
        lda     #ya
        bne     ys              ; (always: no source line is the table's first)
bb:     ora     #((yb) & $38) << 2
        sta     t_lo + VIEW_N - 1 - r,x
        lda     #yb
ys:     sta     t_ys + VIEW_N - 1 - r,x
        lda     zbank
        sta     t_bank + VIEW_N - 1 - r,x
        clc
        lda     xl
        adc     dxl
        sta     xl
        lda     xm
        adc     dxm
        sta     xm
        lda     dxm
        bmi     neg
        bcc     done
        inc     xh
        bcs     done            ; (always)
neg:    bcs     done
        dec     xh
done:   clc
        lda     dxl
        adc     ddx
        sta     dxl
        lda     dxm
        adc     ddxs
        sta     dxm
.endmacro

; void road_rows(void): the 56 rows, into the set of tables that is not on
; the screen
_road_rows:
        lda     #$FF
        sta     lasth
        sta     lastk
        sta     lastv
        clc
        lda     eyeslice
        sta     tp0
        and     #3
        sta     zb0
        lda     eyeslice+1
        adc     #>TRACK
        sta     tp0+1
        ldx     #0              ; the line: slices from the eye's
        lda     eyeslice
        ora     eyeslice+1
        beq     @line
        sec
        lda     _road_slices
        sbc     eyeslice
        tax
        lda     _road_slices+1
        sbc     eyeslice+1
        beq     @near
        ldx     #$FF
@near:  cpx     #VIEW_AHEAD + 1
        bcc     @line
        ldx     #$FF
@line:  stx     linek
        lda     _shown
        eor     #ROWS_SET
        tax
        .include "rowcode.inc"
        rts
        .assert <TRACK = 0, error, "the circuit's table begins a page (road_rows adds only its high byte)"
