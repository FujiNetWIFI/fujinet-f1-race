;
; engine.s -- the Apple II's picture: hi-res, or (DHGR) double hi-res, two
; pages, one shown while the other is brought up to date. What it is held
; to, byte for byte, is server/internal/look/apple2.go.
;
; Each page keeps what is on it: for a row of road where its middle was, its
; style, the columns of its three pieces; the pictures' place as a range of
; columns on each row they covered; the hills' heights; the clouds'
; columns; the words' cells. So a picture costs what has changed since that
; page was last shown.
;
; think reckons where everything is; draw puts it on the page that is not
; shown, and shows it.
;
; Columns are kept with 8 added: 8 to 47 are on the screen, 0 is off its
; left, 48 off its right.
;
        .include "a2.inc"
        .include "engtab.inc"
        .export _hud_new, _eng_think, _eng_draw, _eng_enter, _eng_reset, _hudrow, KERB
        .export _eng_pose, _eng_turn, _eng_seat, _eng_theme, _eng_made, draw_page
        .export nM, nSt, obj_n
        .assert OWN_SIZE = OWN_H * 8, error, "the player's car is eight columns"
        .import row_lo, row_hi, off_l, off_r, off_rh, off_d, kw21, dash_w, z_lo, z_hi, z_h2, z_f, row_hw, cols, ph3, ncols, nph3, snaps, nsnaps
        .import far_s, far_n, far_m, muls, strip_lo, strip_hi, wi_of, spr_n, spr_h, spr_half, spr_w, spr_p, spr_size, ptr_lo, ptr_hi, third
        .import own_lo, own_hi, hill0, hill1, solids, theme_ink, livery_ink, kerb0, kerb1, cloud, sun, font, lights, line_lo, line_hi
        .import tddx, tddxs, hcol_lo, hcol_hi, PICT, PICTS, own_pics
        .import _road_slices, _things, _thing_n, _clock
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        .importzp _car_slice, _car_frac, _car_lat

RING_AHEAD = AHEAD + 2
OWN_UNITS = 160
FLAG    = $C054                 ; page 1; $C055 page 2

        .segment "ENGBSS"
_hudrow:  .res 80               ; the two rows of words wanted
_hud_new: .res 2               ; a bit a page: this row of them has changed
hudhave:  .res 160              ; ...and as each page has them
_eng_pose:  .res 1              ; the player's car: 0 left, 2 straight, 4 right
_eng_turn:  .res 1              ; its tyres: 0 or 1
_eng_seat:  .res 1              ; whose livery it has
_eng_theme: .res 1
_eng_made:  .res 2              ; pictures made
draw_page:  .res 1              ; the page to draw on: 0 or 1
pgx:    .res 1                  ; ...times PGROWS,
pg40:   .res 1                  ; times 40
pg80:   .res 1                  ; times 80
eye:    .res 2
efrac:  .res 1
ring0:  .res 1                  ; the eye's slice's place in the ring
rfill:  .res 1
rslice: .res 2
rnext:  .res 2
hb:     .res 2                  ; the heading at the start of slice hbs
hbs:    .res 2
head:   .res 2
tfirst: .res 1                  ; the first thing at or past the eye
seen:   .res 1
tcur:   .res 1
toff:   .res 1                  ; the things are so many pages on, for this circuit's ground
obj_n:  .res 1
ownf:   .res OWN_H               ; the lines of the player's car to be drawn again
ownp:   .res 2                  ; which of its pictures each page has
nM:     .res ROWS
nSt:    .res ROWS
; What each page has on it, a row: page 2's so many after page 1's (sx). Four
; of them are in the text page, a row of its for each (it is not shown
; then, and its last eight bytes of each 128 are the cards').
PGROWS  = 128
oM      = $0400                 ; where its middle was
oSt     = $0500                 ; its style
ocl     = $0600                 ; its left kerb's column,
ocd     = $0700                 ; its dash's
ocr:    .res ROWS               ; its right kerb's
o_id:   .res MOST_OBJ           ; (what stands on the road: in the room between)
o_col:  .res MOST_OBJ
        .res PGROWS - ROWS - 2 * MOST_OBJ
        .res ROWS
dl:     .res ROWS               ; the columns pictures have covered: from, up to (0: none)
o_ph:   .res MOST_OBJ
o_row:  .res MOST_OBJ
        .res PGROWS - ROWS - 2 * MOST_OBJ
        .res ROWS
dr:     .res ROWS
o_liv:  .res MOST_OBJ
ord:    .res MOST_OBJ
        .res PGROWS - ROWS - 2 * MOST_OBJ
        .res ROWS
oh0:    .res 80
.ifdef DHGR
oh1:    .res 80
.endif
oshift: .res 2                  ; how far the page's hills have,
ocloud: .res 2                  ; how far its clouds have gone
clouds: .res 1                  ; there are some
s_sky:  .res 4                  ; the hills' sky, the hills: even and odd columns, main and auxiliary
s_far:  .res 4
s_near: .res 4
s_cloud: .res 4
GNDT:   .res 50                 ; a byte a column: the ground, the road, the line
ROADT:  .res 50
WHITET: .res 50
.ifdef DHGR
GNDX:   .res 50
ROADX:  .res 50
WHITEX: .res 50
        .assert ROADX - ROADT = 150 .and WHITEX - WHITET = 150, error, "the two halves' fills"
.endif
AUXT    = 150
s_ddx:  .res 256                ; the ring: for each half slice what its bend adds to the lean,
s_ddxs: .res 256                ; the sign of that,
s_st:   .res 256                ; and its style
.ifdef DHGR
        .segment "KERBBUF"
KERB:   .res KPAGES * 512       ; the kerbs this circuit has (both halves)
.else
KERB    = kerb0
        .import kerb2
.endif
KLA     = KERB
KLB     = KERB + 256
KRA     = KERB + 512
KRB     = KERB + 768
KD      = KERB + DASHPAGE * 256
KX      = KPAGES * 256

        .segment "ENGINE"

; ---- a new circuit ------------------------------------------------------------
_eng_reset:
        lda     #0
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        sta     rfill
        sta     ring0           ; (even)
        sta     tfirst
        lda     #$FF
        sta     rslice
        sta     rslice+1
        rts

; ---- where everything is ------------------------------------------------------
_eng_think:
        TICK
        jsr     the_eye
        jsr     keep
        jsr     heading
        jsr     sums
        TICK
        jmp     sight

; the eye: OWN_UNITS behind the car
the_eye:
        sec
        lda     _car_frac+1
        sbc     #OWN_UNITS
        sta     efrac
        lda     _car_slice
        sbc     #0
        sta     eye
        lda     _car_slice+1
        sbc     #0
        sta     eye+1
        bcs     :+
        clc
        lda     eye
        adc     _road_slices
        sta     eye
        lda     eye+1
        adc     _road_slices+1
        sta     eye+1
:       rts

; the heading at the eye: hb is kept for the start of slice hbs, and walked
; on to the eye's
heading:
        lda     hbs
        cmp     eye
        bne     @walk
        lda     hbs+1
        cmp     eye+1
        beq     @here
@walk:  jsr     bendat
        clc
        adc     hb+1
        sta     hb+1
        inc     hbs
        bne     :+
        inc     hbs+1
:       lda     hbs
        cmp     _road_slices
        bne     heading
        lda     hbs+1
        cmp     _road_slices+1
        bne     heading
        lda     #0
        sta     hbs
        sta     hbs+1
        sta     hb
        sta     hb+1
        beq     heading
@here:  jsr     bendat          ; head = hb + bend * the eye's fraction
        sta     t0
        ldx     hb
        stx     head
        ldx     hb+1
        stx     head+1
        tax
        beq     @x
        bpl     @pos
        eor     #$FF
        tax
        inx
@neg:   sec
        lda     head
        sbc     efrac
        sta     head
        bcs     :+
        dec     head+1
:       dex
        bne     @neg
        rts
@pos:   clc
        lda     head
        adc     efrac
        sta     head
        bcc     :+
        inc     head+1
:       dex
        bne     @pos
@x:     rts
bendat: lda     hbs
        sta     s
        clc
        lda     hbs+1
        adc     #>TRACK
        sta     s+1
        ldy     #0
        lda     (s),y
        and     #$0F
        sec
        sbc     #7
        rts
        .assert <TRACK = 0, error, "the circuit's table begins a page"

; The ring is where the eye is: on as many slices as the eye has gone (if
; that is more than the ring has, or the eye has gone back, it is begun
; again), then filled to RING_AHEAD.
keep:   lda     rslice
        cmp     eye
        bne     @on
        lda     rslice+1
        cmp     eye+1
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
@again: lda     eye
        sta     rslice
        sta     rnext
        lda     eye+1
        sta     rslice+1
        sta     rnext+1
@fill:  lda     rfill
        cmp     #RING_AHEAD
        bcs     @done
        jsr     slice
        jmp     @fill
@done:  rts

; slice rnext into the ring, after those it has: its two halves
slice:  lda     rfill
        asl     a
        adc     ring0
        tax
        clc
        lda     rnext+1
        adc     #>TRACK
        sta     s+1
        lda     #0
        sta     s
        ldy     rnext
        lda     (s),y
        and     #$0F
        tay
        lda     tddx,y
        sta     s_ddx,x
        sta     s_ddx+1,x
        lda     tddxs,y
        sta     s_ddxs,x
        sta     s_ddxs+1,x
        lda     rnext           ; the dash on every other slice; the kerb white on a slice's second half
        and     #1
        eor     #1
        asl     a
        sta     s_st,x
        ora     #1
        sta     s_st+1,x
        lda     rnext
        ora     rnext+1
        bne     :+
        lda     #7              ; the line
        sta     s_st,x
:       inc     rfill
        inc     rnext
        bne     :+
        inc     rnext+1
:       lda     rnext
        cmp     _road_slices
        bne     :+
        lda     rnext+1
        cmp     _road_slices+1
        bne     :+
        lda     #0
        sta     rnext
        sta     rnext+1
:       rts

; The rows, the nearest first. The middle is kept with 58 pixels added, so
; that it is a byte while any of the row shows; past that either way it is
; 0 or 255. x = 128 less the place across (and a half); up a row, x += dx
; and dx += the bend's of the slice the row is on.
sums:   lda     #$80
        sta     xl
        sec
        sbc     _car_lat+1
        sta     xm
        lda     #0
        sta     xh
        lda     _car_lat+1      ; the lean: three for each step across
        sta     dxl
        asl     a
        lda     #0
        sbc     #0
        eor     #$FF
        sta     dxm
        sta     t1              ; (the sign)
        lda     dxl
        asl     a
        rol     dxm             ; twice
        clc
        adc     dxl
        sta     dxl
        lda     dxm
        adc     t1
        sta     dxm
        asl     a
        lda     #0
        sbc     #0
        eor     #$FF
        sta     dxh
        lda     efrac           ; the eye's half slice's place in the ring, and how far it is in it
        asl     a
        sta     t2
        lda     #0
        adc     ring0
        sta     t3
        ldy     #0
@some:  TICK                    ; (sixteen rows at a time)
        tya
        clc
        adc     #16
        sta     col
@row:   clc
        lda     z_f,y           ; its half slice
        adc     t2
        lda     z_h2,y
        adc     t3
        tax
        lda     s_st,x
        sta     nSt,y
        lda     xh
        bne     @off
        lda     xm
@put:   sta     nM,y
        clc
        lda     xl
        adc     dxl
        sta     xl
        lda     xm
        adc     dxm
        sta     xm
        lda     xh
        adc     dxh
        sta     xh
        lda     s_ddx,x
        beq     @str
        clc
        adc     dxl
        sta     dxl
        lda     dxm
        adc     s_ddxs,x
        sta     dxm
        asl     a
        lda     #0
        sbc     #0
        eor     #$FF
        sta     dxh
@str:   iny
        cpy     col
        bne     @row
        cpy     #ROWS
        bne     @some
        rts
@off:   asl     a               ; (past it: 0 to the left, 255 to the right)
        lda     #255
        adc     #0
        jmp     @put
        .assert ROWS & 15 = 0, error, "sums takes the rows by sixteen"

; ---- what stands on the road --------------------------------------------------
; A list, the farthest row first; of two on a row the things first (the
; nearest of them), then the cars.
K_SIGN  = 0                     ; (track.go)
K_TREE  = 1
K_POST  = 2
K_ARROW = 4

sight:  lda     #0
        sta     obj_n
        lda     _thing_n
        bne     :+
        jmp     cars
:       ; the first thing at or past the eye
@find:  ldx     tfirst
        beq     @fwd
        dex                     ; (the one before it is behind the eye, or it is begun again)
        txa
        jsr     thing
        jsr     behind
        bcc     @fwd
        lda     #0
        sta     tfirst
@fwd:   lda     tfirst
        cmp     _thing_n
        beq     @none
        jsr     thing
        jsr     behind
        bcs     @have
        inc     tfirst
        jmp     @fwd
@none:  lda     #0              ; (all are behind: the lap's first is next; looked for anew each time)
        beq     :+
@have:  lda     tfirst
:       sta     tcur
        lda     #SPR_LOOK
        cmp     _thing_n
        bcc     :+
        lda     _thing_n
:       sta     seen
@thing: TICK
        lda     tcur
        jsr     thing
        ldy     #0              ; how far in front of the eye
        sec
        lda     (s),y
        sbc     eye
        sta     dz+1
        iny
        lda     (s),y
        sbc     eye+1
        bcs     :+
        tax
        lda     dz+1
        adc     _road_slices
        sta     dz+1
        txa
        adc     _road_slices+1
:       bne     cars            ; (out of sight, and so is every one after it)
        sec
        lda     #0
        sbc     efrac
        sta     dz
        lda     dz+1
        sbc     #0
        sta     dz+1
        bcc     @next           ; (beside the eye)
        cmp     #>(Z_THINGS+1)
        bcc     :+
        bne     cars
        lda     dz
        cmp     #<(Z_THINGS+1)
        bcs     cars
:       ldy     #2
        lda     (s),y
        sta     t3
        and     #7
        tax
        cpx     #K_ARROW+1
        bcs     @next
        ldy     clsof,x
        bmi     @next
        sty     cls
        ldy     latof,x
        lda     t3
        and     #$30
        beq     @next
        and     #$10
        beq     :+
        tya
        eor     #$FF
        tay
        iny
:       sty     lat
        lda     #0
        cpx     #K_ARROW
        bne     :+
        bit     t3
        bvc     :+
        lda     #NBOARDS        ; (turned the other way)
:       sta     pad
        lda     #$80            ; no livery
        sta     t3
        jsr     place
@next:  dec     seen
        beq     cars
        ldx     tcur
        inx
        cpx     _thing_n
        bne     :+
        ldx     #0
:       stx     tcur
        jmp     @thing

cars:   lda     #0
        sta     tcur
        sta     cls
        sta     pad
@car:   TICK
        ldx     tcur
        cpx     _o_n
        bcs     @done
        cpx     #4
        bcs     @done
        lda     _o_seat,x
        and     #7
        sta     t3
        lda     _o_lat,x
        sta     lat
        sec
        lda     _o_frac_hi,x
        sbc     efrac
        sta     dz
        lda     _o_slice_lo,x
        sbc     eye
        sta     dz+1
        lda     _o_slice_hi,x
        sbc     eye+1
        bcs     :+
        tay
        lda     dz+1
        adc     _road_slices
        sta     dz+1
        tya
        adc     _road_slices+1
:       bne     @next
        jsr     place
@next:  inc     tcur
        bne     @car            ; (always)
@done:  rts

; s = thing A
thing:  sta     s
        lda     #0
        asl     s
        rol     a
        asl     s
        rol     a
        tax
        clc
        lda     s
        adc     #<_things
        sta     s
        txa
        adc     #>_things
        sta     s+1
        rts
; the carry: is its slice at the eye's or past it?
behind: ldy     #0
        lda     (s),y
        cmp     eye
        iny
        lda     (s),y
        sbc     eye+1
        rts

; signs, trees, posts, stands (none), arrows: the page of wi_of, times 96
clsof:  .byte   3, 1, 2, $FF, 4
latof:  .byte   98, 124, 98, 0, 98
cls_lo: .byte   <wi_of, <(wi_of+96), <(wi_of+192), <(wi_of+288), <(wi_of+384)
cls_hi: .byte   >wi_of, >(wi_of+96), >(wi_of+192), >(wi_of+288), >(wi_of+384)

; A picture of class cls (and pad more) at dz, lat across, livery t3: into
; the list, if it shows.
place:  lda     dz              ; nearer than the nearest row, farther than the last
        cmp     #<Z_NEAR
        lda     dz+1
        sbc     #>Z_NEAR
        bcc     @no
        lda     #<Z_FAR
        cmp     dz
        lda     #>Z_FAR
        sbc     dz+1
        bcs     @near
@no:    rts
@near:  ldx     #0              ; the first row as far off as it is: halves of the 96
        ldy     #64
@half:  sty     t0
        txa
        clc
        adc     t0
        tay                     ; (row x + step - 1 nearer: on past it)
        cpy     #ROWS+1
        bcs     @less
        lda     z_lo-1,y
        cmp     dz
        lda     z_hi-1,y
        sbc     dz+1
        bcs     @less
        tya
        tax
@less:  lda     t0
        lsr     a
        tay
        bne     @half
        stx     row
        ldy     cls
        lda     cls_lo,y
        sta     q
        lda     cls_hi,y
        sta     q+1
        ldy     row
        lda     (q),y
        cmp     #255
        beq     @no
        clc
        adc     pad
        sta     i0              ; the picture
        ; across: lat * the row's half width, a 64th of it
        lda     row_hw,y
        sta     hwk
        lda     lat
        bpl     :+
        eor     #$FF
        clc
        adc     #1
:       sta     t0
        lda     #0
        sta     t1
        ldx     #7              ; (the half width is under 128)
@mul:   asl     a
        rol     t1
        asl     hwk
        bit     hwk             ; (its bits from the seventh down)
        bpl     :+
        clc
        adc     t0
        bcc     :+
        inc     t1
:       dex
        bne     @mul
        bit     lat
        bpl     :+
        eor     #$FF            ; negative: the product is
        clc
        adc     #1
        tax
        lda     t1
        eor     #$FF
        adc     #0
        sta     t1
        txa
:       asl     a               ; its top byte after two places up: a 64th
        rol     t1
        asl     a
        rol     t1
        ldx     row
        ldy     #0
        lda     lat             ; (nine bits: its sign is lat's)
        bpl     :+
        dey
:       lda     t1
        clc
        adc     nM,x
        sta     t0
        tya
        adc     #0
        sta     t1
        ldx     i0              ; less half its width (and the 58)
        sec
        lda     t0
        sbc     spr_half,x
        sta     t0
        tay
        lda     t1
        sbc     #0
        bmi     @neg
        bne     @out
        cpy     #140
        bcs     @out
        cpx     #SNAPPED
        bcs     @snap
        lda     cols,y
        sta     col
        ldx     ph3,y
        lda     third,x
        jmp     @in
@snap:  lda     snaps,y
        sta     col
        and     #1
        jmp     @in
@out:   rts
@neg:   cmp     #$FF
        bne     @out
        tya                     ; (any of it on the screen?)
        clc
        adc     spr_w,x
        bcc     @out
        beq     @out
        cpx     #SNAPPED
        bcs     @nsnap
        lda     ncols-224,y
        sta     col
        ldx     nph3-224,y
        lda     third,x
        jmp     @in
@nsnap: lda     nsnaps-224,y
        sta     col
        and     #1
@in:    ldx     obj_n
        sta     o_ph,x
        lda     col
        sta     o_col,x
        lda     i0
        sta     o_id,x
        lda     t3
        sta     o_liv,x
        lda     row
        sta     o_row,x
        ldy     obj_n           ; after every one on its row or a farther
@shift: tya
        beq     @at
        ldx     ord-1,y
        lda     o_row,x
        cmp     row
        bcs     @at
        txa
        sta     ord,y
        dey
        jmp     @shift
@at:    lda     obj_n
        sta     ord,y
        inc     obj_n
        rts

; ---- the page -------------------------------------------------------------------
_eng_draw:
        TICK
        jsr     pages
        jsr     sky
        TICK
        jsr     road
        jsr     pics
        jsr     words
        ldx     draw_page       ; it is shown
        sta     FLAG,x
        txa
        eor     #1
        sta     draw_page
        inc     _eng_made
        bne     :+
        inc     _eng_made+1
:       rts

pages:  ldx     #0
        stx     pgx
        stx     pgeor
        stx     pg40
        stx     pg80
        lda     draw_page
        beq     :+
        lda     #PGROWS
        sta     pgx
        lda     #$60
        sta     pgeor
        lda     #40
        sta     pg40
        lda     #80
        sta     pg80
:       rts

; ---- the road ---------------------------------------------------------------------
; A piece of three columns from page src (x: where) at column cc
.macro  PIECE   src, cc, count
        .local  clip, done, c1, c2, c3
        ldy     cc
        cpy     #8
        bcc     clip
        cpy     #49 - count
        bcs     clip
        lda     src,x
        sta     (p),y
        iny
        lda     src+1,x
        sta     (p),y
        .if     count = 3
        iny
        lda     src+2,x
        sta     (p),y
        .endif
.ifdef DHGR
        WAUX
        .if     count = 3
        lda     src+KX+2,x
        sta     (p),y
        dey
        .endif
        lda     src+KX+1,x
        sta     (p),y
        dey
        lda     src+KX,x
        sta     (p),y
        WMAIN
.endif
        jmp     done
clip:   lda     #>src
        sta     s+1
        lda     #count
        jsr     clipped
done:
.endmacro

road:   lda     #<ROADT
        sta     rf
        lda     #>ROADT
        sta     rf+1
        lda     #ROWS-1
        sta     row
        clc
        adc     pgx
        sta     sx
rowsc:  jsr     _clock          ; (the clock is asked every sixteen rows)
rowl:   lda     spkadd          ; (the speaker's engine: snd.s)
        beq     :+
        clc
        adc     spk
        sta     spk
        bcc     :+
        bit     $C030
:
        ldy     row
        ldx     sx
        lda     nM,y
        cmp     oM,x
        bne     go
        lda     nSt,y
        cmp     oSt,x
        bne     go
        lda     dr,x
        bne     go
next:   dec     sx
        lda     row
        dec     row
        and     #15
        bne     rowl
        lda     row
        bpl     rowsc
        rts

go:     TICK
        lda     row_lo,y
        sta     p
        lda     row_hi,y
        eor     pgeor
        sta     p+1
        lda     nSt,y
        sta     st
        eor     oSt,x
        and     #4              ; (the line is on it, or was: all of it is done)
        sta     t1
        lda     st
        sta     oSt,x
        lda     nM,y
        sta     m
        sta     oM,x
        cpy     #FAR0
        bcc     near
        jmp     far

; where a piece is, M being A, at the offset in tab: its column, and where in
; its page (its phase's, and its width's in wid) it is
.macro  WHERE   tab, wid, cc, kk
        .local  on, have
        clc
        adc     tab,y
        tax
        bcs     on
        jsr     offleft
        sta     cc
        txa
        bpl     have            ; (always)
on:     lda     cols,x
        sta     cc
        lda     ph3,x
have:   clc
        adc     wid,y
        sta     kk
.endmacro

; the columns from Y up to cc, each from tab (and its auxiliary half)
.macro  FILL    tab, cc
.ifdef DHGR
        sty     t3
.endif
:       lda     tab,y
        sta     (p),y
        iny
        cpy     cc
        bne     :-
.ifdef DHGR
        ldy     t3
        WAUX
:       lda     tab+AUXT,y
        sta     (p),y
        iny
        cpy     cc
        bne     :-
        WMAIN
.endif
.endmacro

near:   WHERE   off_l, kw21, cl, kl
        lda     m
        clc
        adc     off_r,y
        tax
        lda     off_rh,y
        adc     #0
        beq     n_rc
        jmp     n_ro
n_rc:   lda     cols,x
        sta     cr
        lda     ph3,x
n_rj:   clc
        adc     kw21,y
        sta     kr
        ldx     #48             ; the dash, if it has one
        stx     cd
        lda     st
        and     #2
        beq     n_nd
        lda     m
        WHERE   off_d, dash_w, cd, kd
n_nd:   ldx     sx
        sec
        tya
        sbc     #OWN_ROW
        cmp     #OWN_H
        bcs     :+
        jmp     n_own
:
n_oo:
        lda     t1
        ora     st
        and     #4
        beq     :+
        jmp     n_whole
:
        ; the dash that was there is taken off
        ldy     ocd,x
        cpy     cd
        beq     n_dd
        cpy     #47
        bcs     n_dc
        cpy     #8
        bcc     n_dc
        lda     ROADT,y
        sta     (p),y
        iny
        lda     ROADT,y
        sta     (p),y
.ifdef DHGR
        WAUX
        lda     ROADX,y
        sta     (p),y
        dey
        lda     ROADX,y
        sta     (p),y
        WMAIN
.endif
n_ds:   lda     cd
        sta     ocd,x
n_dd:
        ; the left kerb goes right: ground where it was; left: road
        ldy     ocl,x
        cpy     cl
        bne     :+
        jmp     n_ld
:
        bcs     n_ll
        cpy     #8
        bcc     n_lg
        lda     cl
        cmp     #49
        bcs     n_lg
        FILL    GNDT, cl
        jmp     n_ls
n_dc:   jmp     n_dcc
n_ll:   lda     cl
        cmp     #5
        bcc     n_lr
        cpy     #46
        bcs     n_lr
        iny
        iny
        iny
        sty     t2
        adc     #3
        tay
        FILL    ROADT, t2
        jmp     n_ls
        ; (some of it is off the screen)
n_lg:   lda     cl
        jsr     fillg
        jmp     n_lx
n_lr:   tya
        clc
        adc     #3
        pha
        lda     cl
        adc     #3
        tay
        pla
        jsr     fillr
n_lx:   ldx     sx
n_ls:   lda     cl
        sta     ocl,x
n_ld:
        ; the right kerb goes right: road; left: ground
        ldy     ocr,x
        cpy     cr
        bne     :+
        jmp     n_rd
:
        bcs     n_rl
        cpy     cl
        bcs     :+
        ldy     cl              ; (the left one went by where it was)
        cpy     cr              ; (both are off the right)
        beq     n_rs
:       cpy     #8
        bcc     n_rr
        FILL    ROADT, cr
        jmp     n_rs
n_rl:   lda     cr
        cmp     #5
        bcc     n_rg
        cpy     #46
        bcs     n_rg
        iny
        iny
        iny
        sty     t2
        adc     #3
        tay
        FILL    GNDT, t2
        jmp     n_rs
n_dcc:  tya
        clc
        adc     #2
        jsr     fillr
        ldx     sx
        jmp     n_ds
n_rr:   lda     cr
        jsr     fillr
        jmp     n_rx
n_rg:   tya
        clc
        adc     #3
        pha
        lda     cr
        adc     #3
        tay
        pla
        jsr     fillg
n_rx:   ldx     sx
n_rs:   lda     cr
        sta     ocr,x
n_rd:   lda     dr,x
        bne     :+
        jmp     pieces
:
        jsr     mend
        jmp     pieces

; A row with the player's car on it, and it is still there from the last
; time: a dash all behind it is not drawn at all, and the car's line is drawn
; again only if something else is (ownf).
n_own:  sta     t0
        lda     cd
        cmp     #OWN_COL
        bcc     :+
        cmp     #OWN_COL+7
        bcs     :+
        lda     #48
        sta     cd
:       lda     cl
        cmp     #OWN_COL-2
        bcs     @on
        lda     ocl,x
        cmp     #OWN_COL-2
        bcs     @on
        lda     cr
        cmp     #OWN_COL+8
        bcc     @on
        lda     ocr,x
        cmp     #OWN_COL+8
        bcc     @on
        lda     cd
        cmp     #OWN_COL-1
        beq     @on
        cmp     #OWN_COL+7
        beq     @on
        lda     ocd,x
        cmp     #OWN_COL-1
        beq     @on
        cmp     #OWN_COL+7
        beq     @on
        lda     t1              ; (the line; a picture to be taken off)
        ora     dr,x
        bne     @on
        lda     st
        and     #4
        beq     @off
@on:    ldy     t0
        lda     #1
        sta     ownf,y
@off:   jmp     n_oo

; the right kerb is off the right, or starts off the left
n_ro:   bmi     :+
        lda     #48
        sta     cr
        lda     #0
        jmp     n_rj
:       jsr     offleft
        sta     cr
        txa
        jmp     n_rj

; the line is on the row, or was: the whole of it
n_whole:
        lda     #8
        sta     dl,x
        lda     #48
        sta     dr,x
        lda     cl
        sta     ocl,x
        lda     cd
        sta     ocd,x
        lda     cr
        sta     ocr,x
        lda     st
        and     #4
        beq     :+
        lda     #<WHITET
        sta     rf
        lda     #>WHITET
        sta     rf+1
:       ldx     sx
        jsr     mend
        lda     #<ROADT
        sta     rf
        lda     #>ROADT
        sta     rf+1

pieces:
        lda     st
        lsr     a
        bcc     pc_ka
        jmp     pc_kb
pc_ka:    ldx     kl
        PIECE   KLA, cl, 3
        ldx     kr
        PIECE   KRA, cr, 3
        jmp     pc_kd
pc_kb:    ldx     kl
        PIECE   KLB, cl, 3
        ldx     kr
        PIECE   KRB, cr, 3
pc_kd:    lda     cd
        cmp     #48
        bcs     pc_nx
        ldx     kd
        PIECE   KD, cd, 2
pc_nx:    jmp     next

; X: a pixel off the left, less 256: A its column, X its phase times three
offleft:
        cpx     #224
        bcc     :+
        lda     ncols-224,x
        pha
        lda     nph3-224,x
        tax
        pla
        rts
:       lda     #0
        tax
        rts

; A columns of a piece, those on the screen: s+1 its page, x where in it
; (so many pages on is the auxiliary half)
clipped:
        cpy     #48             ; (none of it is)
        beq     @o
        cpy     #0
        beq     @o
        sta     t0
        stx     s
        sty     t1
        jsr     @one
.ifdef DHGR
        clc
        lda     s+1
        adc     #KPAGES
        sta     s+1
        WAUX
        jsr     @one
        WMAIN
.endif
@o:  rts
@one:   ldy     #0
@c:     lda     (s),y
        pha
        tya
        clc
        adc     t1
        sty     t2
        tay
        pla
        cpy     #8
        bcc     :+
        cpy     #48
        bcs     :+
        sta     (p),y
:       ldy     t2
        iny
        cpy     t0
        bne     @c
        rts

; columns Y up to A, those on the screen: the ground, or what rf has
fillg:  cmp     #48
        bcc     :+
        lda     #48
:       sta     t2
        cpy     #8
        bcs     :+
        ldy     #8
:       cpy     t2
        bcs     @x
.ifdef DHGR
        sty     t3
.endif
:       lda     GNDT,y
        sta     (p),y
        iny
        cpy     t2
        bcc     :-
.ifdef DHGR
        ldy     t3
        WAUX
:       lda     GNDX,y
        sta     (p),y
        iny
        cpy     t2
        bcc     :-
        WMAIN
.endif
@x:     rts

fillr:  cmp     #48
        bcc     :+
        lda     #48
:       sta     t2
        cpy     #8
        bcs     :+
        ldy     #8
:       cpy     t2
        bcs     @x
.ifdef DHGR
        sty     t3
.endif
:       lda     (rf),y
        sta     (p),y
        iny
        cpy     t2
        bcc     :-
.ifdef DHGR
        lda     rf
        pha
        clc
        adc     #AUXT
        sta     rf
        lda     rf+1
        pha
        adc     #0
        sta     rf+1
        ldy     t3
        WAUX
:       lda     (rf),y
        sta     (p),y
        iny
        cpy     t2
        bcc     :-
        WMAIN
        pla
        sta     rf+1
        pla
        sta     rf
.endif
@x:     rts

; What a picture covered (dl up to dr) is as if there had been none: the
; ground and the road between the pieces, which are put on after.
mend:   lda     dr,x
        sta     i1
        lda     dl,x
        sta     i0
        lda     #0
        sta     dr,x
        lda     cl              ; the ground to the left,
        cmp     i1
        bcc     :+
        lda     i1
:       ldy     i0
        jsr     fillg
        lda     cl              ; the road,
        clc
        adc     #3
        cmp     i0
        bcs     :+
        lda     i0
:       tay
        lda     cr
        cmp     i1
        bcc     :+
        lda     i1
:       jsr     fillr
        lda     cr              ; the ground to the right
        clc
        adc     #3
        cmp     i0
        bcs     :+
        lda     i0
:       tay
        lda     i1
        jmp     fillg

; a far row: one piece
far:    clc
        adc     off_l,y
        tax
        bcc     @n
        lda     cols,x
        sta     cl
        lda     ph3,x
        tax
        bpl     @j              ; (always)
@n:     jsr     offleft
        sta     cl
@j:     ldy     row
        lda     far_n-FAR0,y
        sta     fn
        txa                     ; the phase times its length
        clc
        adc     far_m-FAR0,y
        tax
        lda     muls,x
        sta     t0
        lda     st
        and     #3
        ora     far_s-FAR0,y
        tax
        clc
        lda     strip_lo,x
        adc     t0
        sta     s
        lda     strip_hi,x
        adc     #0
        sta     s+1
        sec                     ; (less the column: one index for both)
        lda     s
        sbc     cl
        sta     s
        bcs     :+
        dec     s+1
:       ldx     sx
        lda     cl
        cmp     ocl,x
        beq     @k
        bcc     @l
        ldy     ocl,x
        jsr     fillg
        jmp     @k2
@l:     adc     fn
        tay
        lda     ocl,x
        clc
        adc     fn
        jsr     fillg
@k2:    ldx     sx
@k:     lda     cl
        sta     ocl,x
        lda     dr,x
        beq     @clean
        sta     i1
        lda     dl,x
        sta     i0
        lda     #0
        sta     dr,x
        lda     cl
        cmp     i1
        bcc     :+
        lda     i1
:       ldy     i0
        jsr     fillg
        lda     cl
        clc
        adc     fn
        cmp     i0
        bcs     :+
        lda     i0
:       tay
        lda     i1
        jsr     fillg
@clean: lda     cl
        clc
        adc     fn
        cmp     #49
        bcs     @clip
        tay
        dey
        lda     cl
        cmp     #8
        bcc     @clip
.ifdef DHGR
        sty     t0
.endif
:       lda     (s),y
        sta     (p),y
        dey
        cpy     cl
        bcs     :-
.ifdef DHGR
        ldy     t0
        clc
        lda     s+1
        adc     #KPAGES
        sta     s+1
        WAUX
:       lda     (s),y
        sta     (p),y
        dey
        cpy     cl
        bcs     :-
        WMAIN
.endif
        jmp     next
@clip:  jsr     @part
.ifdef DHGR
        clc
        lda     s+1
        adc     #KPAGES
        sta     s+1
        WAUX
        jsr     @part
        WMAIN
.endif
        jmp     next
@part:  lda     cl
        clc
        adc     fn
        sta     t0
        ldy     cl
@c:     cpy     #8
        bcc     :+
        cpy     #48
        bcs     :++
        lda     (s),y
        sta     (p),y
:       iny
        cpy     t0
        bcc     @c
:       rts

; ---- the cars and the signs ----------------------------------------------------
pics:   lda     #0
        sta     i3
@next:  ldx     i3
        cpx     obj_n
        bcs     own
        jsr     _clock
        ldx     i3
        lda     ord,x
        tax
        jsr     picture
        inc     i3
        bne     @next           ; (always)

; The player's own: whole lines of eight columns, those that are not there.
own:    jsr     _clock
        lda     _eng_pose
        ora     _eng_turn
        tax
        ldy     draw_page
        cmp     ownp,y
        beq     @same
        sta     ownp,y
        ldy     #OWN_H-1        ; another picture: all of them
        lda     #1
:       sta     ownf,y
        dey
        bpl     :-
@same:  lda     own_lo,x
        sta     d
        lda     own_hi,x
        sta     d+1
        lda     #OWN_ROW
        sta     row
        clc
        adc     pgx
        sta     sx
        ldx     #0
@line:  ldy     sx
        lda     dr,y            ; (a picture is over it)
        ora     ownf,x
        beq     @next
        lda     #0
        sta     ownf,x
        TICK
        stx     h
        ldx     row
        lda     row_lo,x
        clc
        adc     #OWN_COL
        sta     p
        lda     row_hi,x
        adc     #0
        eor     pgeor
        sta     p+1
        ldy     #7
.ifdef DHGR
        clc
        lda     d
        adc     #<(2 * OWN_SIZE)
        sta     q
        lda     d+1
        adc     #>(2 * OWN_SIZE)
        sta     q+1
        RAUX
.endif
:       lda     (d),y
        sta     (p),y
        dey
        bpl     :-
.ifdef DHGR
        ldy     #7
        WAUX
:       lda     (q),y
        sta     (p),y
        dey
        bpl     :-
        WMAIN
        RMAIN
.endif
        ldx     h
@next:  clc
        lda     d
        adc     #8
        sta     d
        bcc     :+
        inc     d+1
:       inc     row
        inc     sx
        inx
        cpx     #OWN_H
        bcc     @line
        rts

; picture X of the list
picture:
        ldy     o_id,x
        lda     spr_n,y
        sta     n
        lda     spr_h,y
        sta     h
        lda     spr_size,y
        sta     pad
        lda     o_col,x
        sta     col
        lda     o_row,x
        sta     row
        lda     o_liv,x
        sta     t3
        lda     o_ph,x
        clc
        adc     spr_p,y
        tay
        lda     ptr_lo,y
        sta     d
        lda     ptr_hi,y
        sta     d+1
        ; the rows it covers, and what of them
        lda     col
        clc
        adc     n
        cmp     #48
        bcc     :+
        lda     #48
:       sta     t1
        lda     col
        cmp     #8
        bcs     :+
        lda     #8
:       sta     t0
        lda     row
        clc
        adc     pgx
        tax
        ldy     h
@mark:  lda     dr,x
        bne     @more
        lda     t0
        sta     dl,x
        lda     t1
        sta     dr,x
        inx
        dey
        bne     @mark
        beq     @marked
@more:  cmp     t1
        bcs     :+
        lda     t1
        sta     dr,x
:       lda     t0
        cmp     dl,x
        bcs     :+
        sta     dl,x
:       inx
        dey
        bne     @mark
@marked:
        TICK
        bit     t3
        bpl     @car
        ; a thing
        clc
        lda     d+1
        adc     toff
        sta     d+1
.ifdef DHGR
        RAUX
        jsr     blit
        jsr     by_pad
        RMAIN
        TICK
        RAUX
        WAUX
        jsr     blit
        WMAIN
        RMAIN
        rts
.else
        jmp     blit
.endif
@car:   clc                     ; its livery's dots are after it
        lda     d
        adc     pad
        sta     b
        lda     d+1
        adc     #0
        sta     b+1
        lda     t3
        asl     a
        tax
        lda     livery_ink+1,x
        pha
        lda     livery_ink,x
        asl     a
        asl     a
        tax                     ; an even line's, from its first column
        pla
        asl     a
        asl     a
        tay
        lda     row             ; (row 0 is line 191: the foot's line is even when its row is odd)
        lsr     a
        bcs     :+
        stx     t0              ; an even row: an odd line first
        tya
        tax
        ldy     t0
:       lda     col
        lsr     a
        bcs     @odd
        lda     solids,x
        sta     c0
        lda     solids+1,x
        sta     c1
        lda     solids,y
        sta     c2
        lda     solids+1,y
        sta     c3
.ifdef DHGR
        lda     solids+2,x
        sta     k0
        lda     solids+3,x
        sta     k1
        lda     solids+2,y
        sta     k2
        lda     solids+3,y
        sta     k3
.endif
        jmp     @go
@odd:   lda     solids+1,x
        sta     c0
        lda     solids,x
        sta     c1
        lda     solids+1,y
        sta     c2
        lda     solids,y
        sta     c3
.ifdef DHGR
        lda     solids+3,x
        sta     k0
        lda     solids+2,x
        sta     k1
        lda     solids+3,y
        sta     k2
        lda     solids+2,y
        sta     k3
.endif
@go:
.ifdef DHGR
        RAUX
        jsr     blitc
        RMAIN
        TICK
        RAUX
        ldx     #3
:       lda     k0,x
        sta     c0,x
        dex
        bpl     :-
        jsr     by_pad
        jsr     by_pad
        lda     b
        clc
        adc     pad
        bcc     :+
        inc     b+1
        clc
:       adc     pad
        bcc     :+
        inc     b+1
:       sta     b
        WAUX
        jsr     blitc
        WMAIN
        RMAIN
        rts
.else
        jmp     blitc
.endif
.ifdef DHGR
by_pad: clc
        lda     d
        adc     pad
        sta     d
        bcc     :+
        inc     d+1
:       rts
.endif

; h lines of n columns from d, the lowest first, at row and col: whole
; bytes. Y is the place in the picture all the way: the line's address is
; less by it.
.macro  LINES   inner, clipped
        .local  line, part, wide, pl, pc, px
        ldx     row
        stx     half
        lda     h
        sta     t2
        lda     col
        sta     cmi
        lda     #0
        sta     cmi+1
        tay
        lda     col             ; all of it on the screen?
        cmp     #8
        bcc     wide
        clc
        adc     n
        cmp     #49
        bcs     wide
line:
.ifndef DHGR
        TICK
.endif
        ldx     half
        inc     half
        clc
        lda     row_lo,x
        adc     cmi
        sta     p
        lda     row_hi,x
        eor     pgeor
        adc     cmi+1
        sta     p+1
        ldx     n
        inner
        sec
        lda     cmi
        sbc     n
        sta     cmi
        bcs     :+
        dec     cmi+1
:       dec     t2
        bne     line
        rts
wide:   ; some of it is not
pl:
.ifndef DHGR
        TICK
.endif
        ldx     half
        inc     half
        clc
        lda     row_lo,x
        adc     cmi
        sta     p
        lda     row_hi,x
        eor     pgeor
        adc     cmi+1
        sta     p+1
        lda     n
        sta     t1
        ldx     col
pc:     clipped
        iny
        inx
        dec     t1
        bne     pc
        sec
        lda     cmi
        sbc     n
        sta     cmi
        bcs     :+
        dec     cmi+1
:       dec     t2
        bne     pl
        rts
.endmacro

.macro  PLAIN
:       lda     (d),y
        sta     (p),y
        iny
        dex
        bne     :-
.endmacro
.macro  PLAINC
        cpx     #8
        bcc     :+
        cpx     #48
        bcs     :+
        lda     (d),y
        sta     (p),y
:
.endmacro
blit:   LINES   PLAIN, PLAINC

; a car: the livery where its dots are. c0 and c1 are this line's columns',
; c2 and c3 the next's.
.macro  LIVERY
:       lda     (b),y
        and     c0
        ora     (d),y
        sta     (p),y
        iny
        dex
        beq     :+
        lda     (b),y
        and     c1
        ora     (d),y
        sta     (p),y
        iny
        dex
        bne     :-
:       jsr     turnabout
.endmacro
.macro  LIVERYC
        txa                     ; (which of the two: by how far it is from the first)
        eor     col
        lsr     a
        lda     (b),y
        bcs     :+
        and     c0
        bcc     :++             ; (always)
:       and     c1
:       ora     (d),y
        cpx     #8
        bcc     :+
        cpx     #48
        bcs     :+
        sta     (p),y
:       lda     t1
        cmp     #1
        bne     :+
        jsr     turnabout
:
.endmacro
blitc:  LINES   LIVERY, LIVERYC
turnabout:
        lda     c0
        ldx     c2
        sta     c2
        stx     c0
        lda     c1
        ldx     c3
        sta     c3
        stx     c1
        rts

; ---- over the road ----------------------------------------------------------------
sky:    ; the hills: a column whose heights are not what the page has
        lda     head+1
        and     #127
        ldx     draw_page
        cmp     oshift,x
        bne     :+
        jmp     @clouds
:       sta     oshift,x
        clc
        adc     #39
        and     #127
        tay                     ; Y: the column's place in the hills' round, X: what the page has there
        clc
        lda     pg40
        sta     h
        adc     #39
        tax
@hill:  lda     hill0,y
        cmp     oh0,x
        bne     @do
.ifdef DHGR
        lda     hill1,y
        cmp     oh1,x
        bne     @do
.endif
@on:    dey
        bpl     :+
        ldy     #127
:       cpx     h
        beq     @hx
        dex
        jmp     @hill
@hx:    jmp     @clouds
@do:    sty     n
        stx     half
        txa
        sec
        sbc     h
        sta     col
        lsr     a               ; (even or odd)
        lda     #0
        rol     a
        sta     i3
        TICK
        ldy     n
        ldx     half
.ifdef DHGR
        ; how many of the lowest lines are to be sky, far hills, near ones
        ; (either may be the higher)
        lda     hill1,y
        sta     i2
        lda     oh0,x
        cmp     oh1,x
        bcs     :+
        lda     oh1,x
:       sta     i0
        lda     hill0,y
        cmp     i2
        bcs     :+
        lda     i2
:       cmp     i0              ; lower than they were: sky down to them
        bcc     @all
        lda     #0
        sta     i0
        sta     i1
        lda     hill0,y
        cmp     oh0,x
        bne     @all
        lda     i2              ; (the near ones over them alone have changed, and are no lower)
        cmp     oh1,x
        bcs     @have
@all:   lda     hill0,y
        sta     i1
@have:  lda     hill0,y
        sta     oh0,x
        lda     i2
        sta     oh1,x
        ldx     i3
        jsr     @three
        WAUX
        ldx     i3
        inx
        inx
        jsr     @three
        WMAIN
.else
        lda     oh0,x           ; (one range: what it has gained or lost)
        sta     i2
        lda     hill0,y
        sta     oh0,x
        sta     i1
        ldy     i3
        cmp     i2
        bcs     @up
        lda     s_sky,y         ; lower: sky down to it, then it again
        sta     k0
        lda     i2
        jsr     column
        ldy     i3
@up:    lda     s_far,y
        sta     k0
        lda     i1
        jsr     column
.endif
        ldy     n
        ldx     half
        jmp     @on
.ifdef DHGR
@three: stx     t3
        lda     i0
        beq     :+
        lda     s_sky,x
        sta     k0
        lda     i0
        jsr     column
        ldx     t3
:       lda     i1
        beq     :+
        lda     s_far,x
        sta     k0
        lda     i1
        jsr     column
        ldx     t3
:       lda     s_near,x
        sta     k0
        lda     i2
        jmp     column
.endif
@clouds:
        lda     clouds          ; the clouds, if they have moved: sky over them all, then them
        beq     @x
        lda     head+1          ; (head >> 9)
        lsr     a
        ldy     draw_page
        cmp     ocloud,y
        beq     @x
        ldx     ocloud,y
        stx     t3
        sta     ocloud,y
        sta     i3
        ldx     #2
@wipe:  stx     half
        ldy     t3
        jsr     place0          ; where it was,
        sta     i1
        ldx     half
        ldy     i3
        jsr     place0          ; and is to be (with 16 added: 24 is the screen's left)
        sta     i0
        jsr     wipe
        ldx     half
        dex
        bpl     @wipe
        ldx     #2
@cloud: stx     half
        ldy     i3
        jsr     place0
        sta     i0
        jsr     cloudy
        ldx     half
        dex
        bpl     @cloud
@x:     rts
place0: cpy     #$80            ; (a new page has none)
        bcs     @none
        sty     t0
        sec
        lda     cloud0,x
        sbc     t0
        and     #127
        rts
@none:  lda     #112
        rts
cloud0: .byte   CLOUD0, CLOUD1, CLOUD2

; the lowest A lines of the hills' at column col take k0
column: ldx     draw_page
        beq     :+
        clc
        adc     #HILLS+1
:       tay
        lda     hcol_lo,y
        sta     q
        lda     hcol_hi,y
        sta     q+1
        ldx     col
        lda     k0
        jmp     (q)

; The sky about the clouds, for columns from t0 on: k0 and k1 by turns (k2
; and k3 in the auxiliary half).
skies:  lda     t0
        and     #1
        tax
        lda     s_cloud,x
        sta     k0
.ifdef DHGR
        lda     s_cloud+2,x
        sta     k2
.endif
        txa
        eor     #1
        tax
        lda     s_cloud,x
        sta     k1
.ifdef DHGR
        lda     s_cloud+2,x
        sta     k3
.endif
        rts
; columns t0 up to t1 of the line: one and the other by turns, and dots over them
.macro  CLOUDS  one, other, dots
        .local  two, done
        ldy     t0
two:    lda     one
        .ifnblank dots
        ora     (dots),y
        .endif
        sta     (p),y
        iny
        cpy     t1
        bcs     done
        lda     other
        .ifnblank dots
        ora     (dots),y
        .endif
        sta     (p),y
        iny
        cpy     t1
        bcc     two
done:
.endmacro

; A cloud goes from i1 to i0: sky where it was and will not be, then it.
; (Places are with 16 added: 16 - 8 is the difference from our columns.)
wipe:   lda     i1
        sec
        sbc     i0
        bcs     @left
        eor     #$FF            ; to the right by so many
        adc     #1
        cmp     #CLOUD_N
        bcc     :+
        lda     #CLOUD_N
:       ldx     i1
        jmp     @wipe
@left:  cmp     #CLOUD_N
        bcc     :+
        lda     #CLOUD_N
:       sta     t0              ; the last so many columns of the old
        lda     i1
        clc
        adc     #CLOUD_N
        sec
        sbc     t0
        tax
        lda     t0
@wipe:  sta     n
        txa
        jsr     clip
        bcc     clipx
        jsr     skies
        lda     #0
        sta     h
wl:     jsr     cline
        CLOUDS  k0, k1
.ifdef DHGR
        WAUX
        CLOUDS  k2, k3
        WMAIN
.endif
        inc     h
        lda     h
        cmp     #CLOUD_H
        bcc     wl
clipx:  rts
cloudy: lda     #CLOUD_N
        sta     n
        lda     i0
        jsr     clip
        bcc     clipx
        jsr     skies
        lda     #0
        sta     h
        ; where its dots are: by the parity of its column
        lda     i0
        lsr     a
        lda     #<cloud
        ldx     #>cloud
        bcc     :+
        lda     #<(cloud + CLOUD_ODD)
        ldx     #>(cloud + CLOUD_ODD)
:       sec                     ; (less its column: one index)
        sbc     i0
        bcs     :+
        dex
:       clc
        adc     #8
        bcc     :+
        inx
:       sta     s
        stx     s+1
cdl:    jsr     cline
        CLOUDS  k0, k1, s
.ifdef DHGR
        clc
        lda     s
        adc     #CLOUD_N * CLOUD_H
        sta     q
        lda     s+1
        adc     #0
        sta     q+1
        WAUX
        CLOUDS  k2, k3, q
        WMAIN
.endif
        clc
        lda     s
        adc     #CLOUD_N
        sta     s
        bcc     :+
        inc     s+1
:       inc     h
        lda     h
        cmp     #CLOUD_H
        bcc     cdl
        rts
; n columns from A (with 16): t0 up to t1 of our columns; the carry is
; clear if none is on the screen
clip:   cmp     #16
        bcs     :+
        sta     t0
        clc
        adc     n
        cmp     #17
        bcc     @none
        sbc     #8
        sta     t1
        lda     #8
        sta     t0
        sec
        rts
:       sbc     #8              ; (the carry is set)
        cmp     #48
        bcs     @none
        sta     t0
        adc     n
        cmp     #48
        bcc     :+
        lda     #48
:       sta     t1
        sec
        rts
@none:  clc
        rts
cline:  TICK
        ldx     h
        lda     line_lo + CLOUD_Y - 16,x
        sta     p
        lda     line_hi + CLOUD_Y - 16,x
        eor     pgeor
        sta     p+1
        rts
.ifdef DHGR
CLOUD_ODD = 2 * CLOUD_N * CLOUD_H
.else
CLOUD_ODD = CLOUD_N * CLOUD_H
.endif

; ---- the words --------------------------------------------------------------------
bits:   .byte   1, 2
words:  TICK
        ldy     draw_page       ; a row that is as this page has it is not looked at
        lda     bits,y
        ldx     #79
        bit     _hud_new+1
        beq     :+
        pha
        eor     _hud_new+1
        sta     _hud_new+1
        lda     #39
        jsr     @row
        pla
:       ldx     #39
        bit     _hud_new
        beq     @x
        eor     _hud_new
        sta     _hud_new
        lda     #$FF
@row:   sta     i1
@c:     txa
        clc
        adc     pg80
        tay
        lda     _hudrow,x
        cmp     hudhave,y
        bne     @do
@on:    dex
        cpx     i1
        bne     @c
@x:     rts
@do:    sta     hudhave,y
        stx     i0
        cmp     #64
        bcs     @light
        sta     s               ; eight bytes each
        lda     #0
        asl     s
        rol     a
        asl     s
        rol     a
        asl     s
        rol     a
        tay
        clc
        lda     s
        adc     #<font
        sta     s
        tya
        adc     #>font
        sta     s+1
.ifdef DHGR
        clc
        lda     s
        sta     q
        lda     s+1
        adc     #2
        sta     q+1
.endif
        jmp     @put
@light: sbc     #64             ; sixteen, by the column's parity
        sta     s
        txa
        lsr     a
        rol     s
        lda     s
        asl     a
        asl     a
        asl     a
        clc
        adc     #<lights
        sta     s
        lda     #>lights
        adc     #0
        sta     s+1
.ifdef DHGR
        clc
        lda     s
        adc     #128
        sta     q
        lda     s+1
        adc     #0
        sta     q+1
.endif
@put:   lda     i0              ; row 0: lines 0 to 7; row 1: 8 to 15
        cmp     #40
        bcc     :+
        sbc     #40
        ora     #$80
:       sta     p
        lda     #$20
        eor     pgeor
        sta     p+1
        ldy     #0
        ldx     #8
@l:     lda     (s),y
        sta     t0
        tya
        pha
        ldy     #0
        lda     t0
        sta     (p),y
        pla
        tay
.ifdef DHGR
        lda     (q),y
        WAUX
        sta     t0
        tya
        pha
        ldy     #0
        lda     t0
        sta     (p),y
        pla
        tay
        WMAIN
.endif
        iny
        clc
        lda     p+1
        adc     #4
        sta     p+1
        dex
        bne     @l
        ldx     i0
        jmp     @on

; ---- the race's screen ---------------------------------------------------------------
; void eng_enter(void): the circuit's colours, the player's car's livery,
; and both pages made from nothing.
_eng_enter:
        jsr     black
        lda     _eng_theme
        cmp     #3
        bcc     :+
        lda     #0
:       sta     t3
        asl     a
        asl     a
        asl     a
        asl     a
        sta     i0              ; its sixteen inks
        ; the kerbs and the things on this ground
.ifdef DHGR
        lda     #0
        sta     s
        sta     q
        sta     toff
        lda     #>kerb0
        ldx     t3
        dex
        bne     :+
        lda     #>(PICTS - PICT)
        sta     toff
        lda     #>kerb1
:       sta     s+1
        lda     #>KERB
        sta     q+1
        ldx     #2 * KPAGES
        ldy     #0
        RAUX
:       lda     (s),y
        sta     (q),y
        iny
        bne     :-
        inc     s+1
        inc     q+1
        dex
        bne     :-
        RMAIN
.else
        lda     #0
        sta     toff
        ldx     t3
        dex
        bne     :+
        lda     #$80            ; the other pair of colours
:       and     #$80
        cmp     pair
        beq     @asis
        sta     pair
        lda     #<kerb0
        ldx     #>kerb0
        ldy     #KPAGES0
        jsr     flip
        lda     #<kerb2
        ldx     #>kerb2
        ldy     #KPAGES - KPAGES0
        jsr     flip
        lda     #<PICT
        ldx     #>PICT
        ldy     #TPAGES
        jsr     flip
@asis:
.endif
        ; the fills
        ldx     i0
        lda     theme_ink,x
        ldy     #<GNDT
        ldx     #>GNDT
        jsr     fills
        lda     #TAR
        ldy     #<ROADT
        ldx     #>ROADT
        jsr     fills
        lda     #WHITE
        ldy     #<WHITET
        ldx     #>WHITET
        jsr     fills
        ; the sky's, the hills'
        ldx     i0
        lda     theme_ink+1,x
        ldy     #s_far - s_sky
        jsr     four
        ldx     i0
        lda     theme_ink+2,x
        ldy     #s_near - s_sky
        jsr     four
        ldx     i0
        lda     theme_ink+3+6,x ; (the lowest band)
        ldy     #0
        jsr     four
        ldx     i0
        lda     theme_ink+3+(CLOUD_Y-16)/20*2,x
        ldy     #s_cloud - s_sky
        jsr     four
        ldx     #1
        lda     t3
        cmp     #2              ; (dusk has a sun and no clouds)
        bne     :+
        dex
:       stx     clouds
        ; the player's livery
        jsr     paint
        ; the pages: page 2 made while page 1 shows, black; then page 1 while page 2 does
        lda     #1
        sta     draw_page
@page:  jsr     pages
        jsr     blank
        sta     FLAG+1          ; (page 2, both times)
        dec     draw_page
        bpl     @page
        inc     draw_page
        rts

; The picture's pages are shown: the first, black.
black:  lda     #0
        sta     p
        sta     $C000           ; (80STORE off)
        ldx     #$20
        stx     p+1
        tay
:       sta     (p),y
.ifdef DHGR
        WAUX
        sta     (p),y
        WMAIN
.endif
        iny
        bne     :-
        inc     p+1
        txa
        and     #3
        bne     :+
        txa                     ; (the clock keeps neither)
        pha
        jsr     _clock
        pla
        tax
        ldy     #0
:       lda     #0
        dex
        bne     :--
        sta     FLAG
.ifdef DHGR
        sta     $C00D           ; 80 columns, and the annunciator off: double hi-res
        sta     $C05E
.else
        sta     $C00C
        sta     $C05F
.endif
        sta     $C057           ; hi-res,
        sta     $C052           ; all of the screen,
        sta     $C050           ; graphics
        rts

.ifndef DHGR
        .data
pair:   .byte   0               ; the pair of colours the kerbs and things have now
        .segment "ENGINE"
flip:   sta     s
        stx     s+1
        sty     t0
        ldy     #0
:       lda     (s),y
        eor     #$80
        sta     (s),y
        iny
        bne     :-
        inc     s+1
        dec     t0
        bne     :-
        jmp     _clock
.endif

; ink A's four bytes to s_sky+Y
four:   asl     a
        asl     a
        tax
        lda     solids,x
        sta     s_sky,y
        lda     solids+1,x
        sta     s_sky+1,y
        lda     solids+2,x
        sta     s_sky+2,y
        lda     solids+3,x
        sta     s_sky+3,y
        rts

; ink A, a byte a column, into the table at Y, X
fills:  sty     s
        stx     s+1
        asl     a
        asl     a
        tax
        ldy     #0
:       lda     solids,x
        sta     (s),y
        iny
        lda     solids+1,x
        sta     (s),y
        iny
        cpy     #50
        bcc     :-
.ifdef DHGR
        clc
        lda     s
        adc     #AUXT
        sta     s
        bcc     :+
        inc     s+1
:       ldy     #0
:       lda     solids+2,x
        sta     (s),y
        iny
        lda     solids+3,x
        sta     (s),y
        iny
        cpy     #50
        bcc     :-
.endif
        rts

; The player's car's six pictures in its livery: where its dots are, they
; are the livery's (so it can be done again in another).
paint:  lda     _eng_seat
        asl     a
        tax
        lda     livery_ink,x
        asl     a
        asl     a
        sta     k0              ; an even line's
        lda     livery_ink+1,x
        asl     a
        asl     a
        sta     k1
        ldx     #5
@pic:   stx     i3
        lda     own_lo,x
        sta     d
        lda     own_hi,x
        sta     d+1
        jsr     @one
.ifdef DHGR
        inc     k0
        inc     k0
        inc     k1
        inc     k1
        lda     b               ; (the auxiliary half is after it)
        clc
        adc     #<OWN_SIZE
        sta     d
        lda     b+1
        adc     #>OWN_SIZE
        sta     d+1
        jsr     @one
        dec     k0
        dec     k0
        dec     k1
        dec     k1
.endif
        ldx     i3
        dex
        bpl     @pic
        rts
@one:   clc
        lda     d
        adc     #<OWN_SIZE
        sta     b
        lda     d+1
        adc     #>OWN_SIZE
        sta     b+1
        jsr     _clock
.ifdef DHGR
        RAUX
        WAUX
.endif
        ldy     #0
@b:     tya                     ; its line: eight bytes each, the first an even one (its row is odd)
        and     #8
        beq     :+
        lda     #1
:       tax
        lda     k0,x
        sta     t0
        tya
        and     #1
        ora     t0
        tax
        lda     (b),y
        and     solids,x
        sta     t1
        lda     (b),y
        eor     #$FF
        and     (d),y
        ora     t1
        sta     (d),y
        iny
        cpy     #OWN_SIZE
        bcc     @b
.ifdef DHGR
        WMAIN
        RMAIN
.endif
        rts
        .assert OWN_ROW & 1 = 1, error, "the player's car's foot is on an even line"

; a page from nothing: black under the words, the sky, the ground, and
; everything on it to be drawn
blank:  lda     #0              ; lines 0 to 191
        sta     row
@line:  jsr     _clock
        lda     row
        cmp     #16
        bcs     @sky
        and     #7              ; (the words' sixteen)
        asl     a
        asl     a
        ora     #$20
        eor     pgeor
        sta     p+1
        lda     row
        and     #8
        beq     :+
        lda     #$80
:       sta     p
        ldy     #39
        lda     #0
:       sta     (p),y
        dey
        bpl     :-
.ifdef DHGR
        WAUX
        ldy     #39
:       sta     (p),y
        dey
        bpl     :-
        WMAIN
.endif
        jmp     @nx
@sky:   cmp     #96
        bcs     @gnd
        sbc     #15             ; (the carry is clear: less 16)
        tax
        lda     line_lo,x
        sta     p
        lda     line_hi,x
        eor     pgeor
        sta     p+1
        txa                     ; its band: twenty lines each
        ldy     #$FF
        sec
:       iny
        sbc     #20
        bcs     :-
        tya
        asl     a
        sta     t0
        lda     row
        and     #1
        ora     t0
        ora     i0
        tax
        lda     theme_ink+3,x
        asl     a
        asl     a
        tax
        ldy     #8
:       lda     solids,x
        sta     (p),y
        iny
        lda     solids+1,x
        sta     (p),y
        iny
        cpy     #48
        bcc     :-
.ifdef DHGR
        WAUX
        ldy     #8
:       lda     solids+2,x
        sta     (p),y
        iny
        lda     solids+3,x
        sta     (p),y
        iny
        cpy     #48
        bcc     :-
        WMAIN
.endif
        jmp     @nx
@gnd:   sec
        lda     #191
        sbc     row
        tax
        lda     row_lo,x
        sta     p
        lda     row_hi,x
        eor     pgeor
        sta     p+1
        ldy     #8
        lda     #48
        jsr     fillg
@nx:    inc     row
        lda     row
        cmp     #192
        bcs     :+
        jmp     @line
:       lda     clouds          ; the sun
        bne     @nosun
        lda     #<sun
        sta     s
        lda     #>sun
        sta     s+1
        ldx     #0
@sl:    stx     h
        lda     line_lo + SUN_Y - 16,x
        clc
        adc     #SUN_COL
        sta     p
        lda     line_hi + SUN_Y - 16,x
        adc     #0
        eor     pgeor
        sta     p+1
        ldy     #SUN_N-1
:       lda     (p),y
        ora     (s),y
        sta     (p),y
        dey
        bpl     :-
.ifdef DHGR
        clc
        lda     s
        adc     #<(SUN_N * SUN_H)
        sta     q
        lda     s+1
        adc     #>(SUN_N * SUN_H)
        sta     q+1
        RAUX
        WAUX
        ldy     #SUN_N-1
:       lda     (p),y
        ora     (q),y
        sta     (p),y
        dey
        bpl     :-
        WMAIN
        RMAIN
.endif
        clc
        lda     s
        adc     #SUN_N
        sta     s
        bcc     :+
        inc     s+1
:       ldx     h
        inx
        cpx     #SUN_H
        bcc     @sl
@nosun:
        lda     #3
        sta     _hud_new
        sta     _hud_new+1
        ; what it has: no row of road (all to the right), no hills
        ldx     pgx
        ldy     #ROWS
:       lda     #48
        sta     ocl,x
        sta     ocd,x
        sta     ocr,x
        lda     #$F0            ; (no style: every row is done)
        sta     oSt,x
        lda     #0
        sta     oM,x
        sta     dr,x
        inx
        dey
        bne     :-
        ldx     pg40
        ldy     #40
:       lda     #0
        sta     oh0,x
.ifdef DHGR
        sta     oh1,x
.endif
        inx
        dey
        bne     :-
        ldx     draw_page
        lda     #$FF            ; (no clouds)
        sta     ocloud,x
        sta     oshift,x
        sta     ownp,x
        ldx     pg80
        ldy     #80
        lda     #0              ; (spaces are there)
:       sta     hudhave,x
        inx
        dey
        bne     :-
        rts
