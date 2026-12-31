;
; sprites.s -- the cars and the things beside the road: players and
; missiles, a line of the screen a byte. (server/internal/look/atarispr.go
; has the same, and is what this is held to.)
;
; The player's own car is players 1 and 2 (its livery, side by side, each
; dot two clocks wide), player 3 (the white of its wing and helmet, four
; clocks a dot) and missiles 2 and 3 (its tyres: the missiles are a fifth
; player, and black), on its own lines. Over those lines the same three
; players are the three nearest things that stand on road rows FAR_ROW and
; further, and missiles 2 and 3 the tyres of the first of them that is a
; car big enough for tyres: the interrupt on row FAR_ROW hands them all
; back to the car (dsp.s: vown). Player 0 and missiles 0 and 1 are the
; nearest thing on a nearer row; where it would be over the player's car,
; its lines there are left out. Cars come before things; what is left
; over is not drawn.
;
; A thing's place: how far it is from the eye picks its row (the first
; whose distance is not less); the row's left edge and half width give the
; road's middle there, and the thing is across from it by its place across
; the road (64 the edge) times the half width, a 64th of that. Its picture
; is the one of its kind at the width that row has it, its foot on the
; row's lower line.
;
        .export spr_think, spr_apply
        .export own_col
        .import tlivery, tcolours, _palhue
        .import shp_lo, shp_hi, shp_h, wrow, soff, swidth, ssize, styre, stl, str, tthing
        .import ledge, ledhi, ti3, ROWENT
        .import _pm_x, _pm_col, _pm_size, _pm_sizem
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        .import _things, _thing_n, _road_slices, _track_theme
        .importzp eyeslice, eyefrac
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3, tmp4

        .include "hw.inc"
        FARX    _own_put
        FARX    _own_colour
        FARX    _spr_init
        FARX    _spr_reset
        .include "tables.inc"
        .include "osdata.inc"
.ifdef SHARED_TABLES            ; (the 5200: these are the program's, not the rows' bank's: atarigen)
        .import tbias, tz_lo, tz_hi, thw, town
.endif

PM_TOP  = 32                    ; the players' line of the screen's first
OWN_AT  = PM_TOP + OWN_FOOT - OWN_H + 1
P0      = PLAYERS
K_CAR   = 0                     ; the kinds of picture, sixteen widths each
K_BODY  = 16
K_SIGN  = 32
K_TREE  = 48
K_POST  = 64
K_ARROW = 80
K_ARROWL = 96
T_TREE  = 18                    ; a theme's colour for its trees
AHEAD   = VIEW_AHEAD - 1        ; slices in front of the eye's that anything is drawn on

        .zeropage
cdz:    .res 2          ; a thing: how far from the eye
ck:     .res 1          ; its row
cwi:    .res 1          ; its width
cx:     .res 2          ; its left edge on the screen, colour clocks
src:    .res 2
dst:    .res 2

        .bss
own_col: .res 1         ; the player's livery (vown: dsp.s)
; What is in sight, as spr_think last found it: the cars (the near one,
; then four far ones at most, nearest first) and the things (the near one,
; then three far)
LCARS   = 0
LTHINGS = 5
LN      = 9
c_kind: .res LN         ; kind + width ($FF: none)
c_hpos: .res LN
c_end:  .res LN         ; one past its last line, in the players' memory
c_col:  .res LN
c_dzl:  .res LN         ; how far
c_dzh:  .res LN
c_cut:  .res LN         ; (a near one) it is behind the player's car
ncars:  .res 1          ; far cars
nthings: .res 1         ; far things
lb:     .res 1          ; the list being made
turn:   .res 1          ; whose turn it is: the cars' frame, the things'
; the four pictures chosen this frame: the near one, then the far
n_kind: .res 4
n_hpos: .res 4
n_end:  .res 4
n_col:  .res 4
n_car:  .res 4          ; it is a car
n_cut:  .res 1          ; the near one is behind the player's car
; what is in the players' memory now
o_kind: .res 4
o_top:  .res 4
o_end:  .res 4
; ...and the missiles': the near pair, the far pair
m_top:  .res 2
m_end:  .res 2
w_top:  .res 2          ; (as wanted)
w_end:  .res 2
w_x1:   .res 2
w_x2:   .res 2
w_size: .res 2
tv:     .res 1          ; the first thing at or past the eye's slice
tvs:    .res 2          ; ...which was this
tvend:  .res 1          ; the eye is past the last of them
tree:   .res 1
slot:   .res 1
cbase:  .res 1
ccol:   .res 1
ckind:  .res 1
csel:   .res 1          ; a thing: which of soff's four
clat:   .res 1          ; a car: across the road
left:   .res 1
count:  .res 1

        .segment "PMGFREE"
rowof:  .res 256        ; the first row no nearer than four times this (under 4 slices)

        SEG_SPRRO
tyres:  .byte   OWN_TYRES0, OWN_TYRES1, OWN_TYRES2
smul:   .byte   0, 48, 96, 144          ; soff's four parts

        SEG_SPR

.ifdef ATARI48                  ; (start-up only: in the overlay)
        .segment "OVLCODE"
.endif
; void spr_init(void): the table of rows by distance (with the OS ROM out:
; the rows' distances are under it)
_spr_init:
        ldx     #0              ; the row
        ldy     #0              ; four times this is the distance
        sty     tmp1
        sty     tmp2
@d:     lda     tz_lo,x         ; is this row no nearer?
        cmp     tmp1
        lda     tz_hi,x
        sbc     tmp2
        bcs     @is
        inx
        bne     @d
@is:    txa
        sta     rowof,y
        clc
        lda     tmp1
        adc     #4
        sta     tmp1
        bcc     @n
        inc     tmp2
@n:     iny
        bne     @d
        rts

.ifdef ATARI48
        .code
.endif
; void spr_reset(void): nothing is in the players' memory (it has been
; cleared), and the things are to be found again
_spr_reset:
        ldx     #3
        lda     #0
@c:     sta     o_top,x
        sta     o_end,x
        sta     n_hpos,x
        dex
        bpl     @c
        sta     m_top
        sta     m_top+1
        sta     m_end
        sta     m_end+1
        sta     ncars
        sta     nthings
        sta     tvend
        lda     #$FF
        sta     tvs+1
        ldx     #3
@k:     sta     o_kind,x
        dex
        bpl     @k
        ldx     #LN - 1
@l:     sta     c_kind,x
        dex
        bpl     @l
        ldx     _track_theme    ; its trees' colour
        lda     #T_TREE
        cpx     #0
        beq     @t
@m:     clc
        adc     #THEME_LEN
        dex
        bne     @m
@t:     tax
        lda     tcolours,x
        jsr     _palhue
        sta     tree
        rts

; void __fastcall__ own_colour(uint8_t livery): whose car it is
_own_colour:
        tax
        lda     tlivery,x
        jsr     _palhue
        sta     own_col
        rts

; void __fastcall__ own_put(uint8_t pose): the player's own car, steered
; left (0), straight (1) or right (2), into the players' memory
_own_put:
        tax
        lda     tyres,x
        sta     tmp1
        lda     #<town
        sta     ptr1
        lda     #>town
        sta     ptr1+1
        cpx     #0
        beq     @at
@pose:  clc
        lda     ptr1
        adc     #3 * OWN_H
        sta     ptr1
        bcc     @n
        inc     ptr1+1
@n:     dex
        bne     @pose
@at:    ldx     #0
        ldy     #0
@p1:    lda     (ptr1),y
        sta     P0 + $100 + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p1
        ldx     #0
@p2:    lda     (ptr1),y
        sta     P0 + $200 + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p2
        ldx     #0
@p3:    lda     (ptr1),y
        sta     P0 + $300 + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p3
        ldx     #0              ; the tyres: missiles 2 and 3, from their first line down
@m:     lda     MISSILES + OWN_AT,x
        and     #$0F
        cpx     tmp1
        bcc     @none
        ora     #$F0
@none:  sta     MISSILES + OWN_AT,x
        inx
        cpx     #OWN_H
        bne     @m
        rts

; ---- a frame's players -------------------------------------------------------
; spr_think: what is in sight, and where. It is long, and what it finds may
; be a frame old without harm: so it is done in the time a frame has left
; over, before the beam is waited for, the cars one frame and the things
; the next, and not at all when the beam is nearly there.
spr_think:
        lda     turn
        lsr     a
        lda     VCOUNT
        bcc     @tc             ; (the turn after this one is the things')
        cmp     #CARS_BY
        bcc     @time
        bcs     @late           ; (always)
@tc:    cmp     #THINGS_BY
        bcc     @time
@late:  cmp     #THINK_FROM
        bcc     @x              ; (the beam is in the road's last lines: no time)
@time:  inc     turn
        lda     turn
        lsr     a
        bcs     @things
        lda     #$FF
        ldx     #LTHINGS - 1
@c:     sta     c_kind + LCARS,x
        dex
        bpl     @c
        lda     #0
        sta     ncars
        sta     lb
        jsr     cars
        jmp     sorted
@things: lda    #$FF
        ldx     #LN - LTHINGS - 1
@t:     sta     c_kind + LTHINGS,x
        dex
        bpl     @t
        lda     #0
        sta     nthings
        lda     #LTHINGS
        sta     lb
        jmp     things
@x:     rts
THINK_FROM = 112        ; (VCOUNT: the beam under the road)
CARS_BY    = 96         ; ...and too near that to begin on the cars (30 lines' work at the most),
THINGS_BY  = 86         ; or on the things (50)

; spr_apply: the four that are shown, of what spr_think found: the near car,
; or else the near thing; the far cars, nearest first, then the far things,
; three in all. Their pictures into the players' memory where they are not
; there already, and where they are, to the chip. It is short, and comes
; right after the road's rows, with the beam still over everything.
spr_apply:
        ldx     #LCARS          ; the near one
        lda     c_kind + LCARS
        bpl     @near
        ldx     #LTHINGS
@near:  ldy     #0
        lda     c_kind,x
        bpl     @is
        sta     n_kind          ; (nothing near)
        sty     _pm_x
        sty     n_cut
        beq     @fars           ; (always)
@is:    jsr     chosen
        lda     c_cut,x
        sta     n_cut
@fars:
        ldy     #1              ; the far: cars, then things
        ldx     #LCARS + 1
@fc:    cpy     #4
        bcs     @full
        lda     c_kind,x
        bmi     @ft
        jsr     chosen
        iny
        inx
        cpx     #LTHINGS
        bcc     @fc
@ft:    ldx     #LTHINGS + 1
@f2:    cpy     #4
        bcs     @full
        lda     c_kind,x
        bmi     @rest
        jsr     chosen
        iny
        inx
        cpx     #LN
        bcc     @f2
@rest:  cpy     #4              ; and no more
        bcs     @full
        lda     #$FF
        sta     n_kind,y
        lda     #0
        sta     _pm_x,y
        iny
        bne     @rest
@full:  jsr     tyred
        ldx     #3
@s:     stx     slot
        jsr     paint
        ldx     slot
        dex
        bpl     @s
        jsr     missiles
        jmp     regs

; slot Y is list entry X: its picture, and where, how wide and what colour
; (as the vertical blank gives them to the chip each frame)
chosen: lda     c_hpos,x
        sta     n_hpos,y
        sta     _pm_x,y
        lda     c_end,x
        sta     n_end,y
        lda     c_col,x
        sta     _pm_col,y
        lda     #0
        cpx     #LTHINGS
        bcs     @thing
        lda     #1
@thing: sta     n_car,y
        lda     c_kind,x
        sta     n_kind,y
        stx     tmp1
        and     #$0F
        tax
        lda     ssize,x
        sta     _pm_size,y
        ldx     tmp1
        rts

; ---- the cars ---------------------------------------------------------------
; Each of the others: how far in front of the eye, and if it is in sight,
; a place among the four.
cars:   ldx     _o_n
        bne     @car
        rts
@next:  ldx     count
        bne     @car
        rts
@car:   dex
        stx     count
        sec                     ; slices in front of the eye's, round the lap
        lda     _o_slice_lo,x
        sbc     eyeslice
        sta     tmp1
        lda     _o_slice_hi,x
        sbc     eyeslice+1
        bcs     @in
        tay
        clc
        lda     tmp1
        adc     _road_slices
        sta     tmp1
        tya
        adc     _road_slices+1
@in:    bne     @next
        lda     tmp1
        cmp     #AHEAD + 1
        bcs     @next
        sec
        lda     _o_frac_hi,x
        sbc     eyefrac
        sta     cdz
        lda     tmp1
        sbc     #0
        sta     cdz+1
        bcc     @next           ; behind the eye
        lda     #0
        sta     cbase
        lda     _o_lat,x
        sta     clat
        lda     #$FF
        sta     csel
        jsr     place
        bcc     @next
        ldx     count
        ldy     _o_seat,x
        lda     tlivery,y
        jsr     _palhue
        sta     ccol
        lda     #K_CAR
        sta     ckind
        jsr     take
        jmp     @next

; ---- the things beside the road ----------------------------------------------
; From the first at or past the eye's slice, in the order of their slices
; (which is the order of their distances), round the lap's end, until the
; far three are found and none nearer can come, or the sight's end.
things: lda     _thing_n
        bne     @some
        rts
@some:  lda     eyeslice        ; the first of them: found again when the eye's slice moves
        cmp     tvs
        bne     @find
        lda     eyeslice+1
        cmp     tvs+1
        beq     @have
@find:  lda     eyeslice        ; on from where it was, if the eye has gone forward; else from the first
        cmp     tvs
        lda     eyeslice+1
        sbc     tvs+1
        ldx     #0
        bcc     @from
        lda     tvs+1
        cmp     #$FF            ; (never found)
        beq     @from
        lda     tvend           ; (past the last of them already: it still is)
        bne     @past
        ldx     tv
@from:  lda     #0
        sta     tvend
        jsr     tat
@f:     cpx     _thing_n
        bcs     @none
        ldy     #0
        lda     (ptr2),y
        cmp     eyeslice
        iny
        lda     (ptr2),y
        sbc     eyeslice+1
        bcs     @found
        jsr     tnext
        inx
        bne     @f
@none:  inc     tvend           ; (none: the lap's first is the next)
        ldx     #0
@found: stx     tv
@past:  lda     eyeslice
        sta     tvs
        lda     eyeslice+1
        sta     tvs+1
@have:  ldx     tv
        stx     slot            ; (which thing)
        lda     _thing_n        ; SPR_LOOK of them at the most: a frame has no time for more
        cmp     #SPR_LOOK
        bcc     @few
        lda     #SPR_LOOK
@few:   sta     left
        jsr     tat
@thing: ldy     #0
        sec
        lda     (ptr2),y
        sbc     eyeslice
        sta     tmp1
        iny
        lda     (ptr2),y
        sbc     eyeslice+1
        bcs     @in
        tax
        clc
        lda     tmp1
        adc     _road_slices
        sta     tmp1
        txa
        adc     _road_slices+1
@in:    beq     @near
@done:  rts
@near:  lda     tmp1
        cmp     #AHEAD + 1
        bcs     @done
        sec
        lda     #0
        sbc     eyefrac
        sta     cdz
        lda     tmp1
        sbc     #0
        sta     cdz+1
        bcs     @front
        jmp     @skip           ; behind the eye
@front: lda     #<Z_THINGS      ; too far off to draw (and so is every one after it)
        cmp     cdz
        lda     #>Z_THINGS
        sbc     cdz+1
        bcs     @sight
        rts
@sight: lda     nthings         ; the far three are found: can a near one still come?
        cmp     #3
        bcc     @look
        lda     c_kind + LTHINGS
        bpl     @done
        lda     #<Z_ZONE
        cmp     cdz
        lda     #>Z_ZONE
        sbc     cdz+1
        bcc     @done
@look:  ldy     #2
        lda     (ptr2),y        ; its kind, its side, turned over
        sta     tmp4
        and     #$30
        bne     @side
        jmp     @skip           ; over the road
@side:  ldx     #0              ; soff's part: 98 or 124 across, right or left
        lda     tmp4
        and     #$07
        cmp     #1
        bne     @nt
        ldx     #2
@nt:    lda     tmp4
        and     #$10
        beq     @right
        inx
@right: stx     csel
        lda     tmp4
        and     #$07
        tax
        lda     tclass,x
        cmp     #$FF
        bne     @class
        jmp     @skip           ; a grandstand: too wide for a player
@class: sta     cbase
        lda     tkind,x
        sta     ckind
        cpx     #4              ; an arrow that points left
        bne     @col
        lda     tmp4
        and     #$40
        beq     @col
        lda     #K_ARROWL
        sta     ckind
@col:   lda     tcol,x
        bpl     @fixed
        cmp     #$FE
        beq     @leaf
        ldy     #3              ; a sign: its face is one of three
        lda     (ptr2),y
        tay
        lda     tthing,y
        jsr     _palhue
        jmp     @c
@leaf:  lda     tree
        jmp     @c
@fixed: tay
        lda     tthing,y
        jsr     _palhue
@c:     sta     ccol
        jsr     place
        bcc     @skip
        jsr     take
@skip:  dec     left
        beq     @x
        jsr     tnext
        inc     slot
        lda     slot
        cmp     _thing_n
        beq     @lap
        jmp     @thing
@lap:   lda     #0              ; round the lap
        sta     slot
        lda     #<_things
        sta     ptr2
        lda     #>_things
        sta     ptr2+1
        jmp     @thing
@x:     rts

; ptr2 = thing X's four bytes
tat:    lda     #0
        sta     ptr2+1
        txa
        asl     a
        rol     ptr2+1
        asl     a
        rol     ptr2+1
        clc
        adc     #<_things
        sta     ptr2
        lda     ptr2+1
        adc     #>_things
        sta     ptr2+1
        rts

tnext:  clc
        lda     ptr2
        adc     #4
        sta     ptr2
        bcc     @x
        inc     ptr2+1
@x:     rts

        SEG_SPRRO
; a thing's kind (a sign, a tree, a post, a grandstand, an arrow, the
; gantry): its class's part of wrow, its picture, and its colour (a place
; in tthing; $FF: by its words; $FE: the theme's trees)
tclass: .byte   48, 96, 144, $FF, 192, $FF, $FF, $FF
tkind:  .byte   K_SIGN, K_TREE, K_POST, 0, K_ARROW, 0, 0, 0
tcol:   .byte   $FF, $FE, 3, 0, 4, 0, 0, 0
        SEG_SPR

; ---- a thing's place ---------------------------------------------------------
; cdz: how far off. cbase: its class's part of wrow. csel: which of soff's
; four parts it stands by ($FF: a car, clat across). The carry is set if it
; is on the screen: then ck is its row, cwi its width, cx its left edge.
place:  lda     cdz             ; in sight?
        cmp     #<Z_NEAR
        lda     cdz+1
        sbc     #>Z_NEAR
        bcc     @no
        lda     #<Z_FAR
        cmp     cdz
        lda     #>Z_FAR
        sbc     cdz+1
        bcc     @no
        ; its row: the first no nearer
        ldx     #ROW_400
        lda     cdz+1
        cmp     #4
        bcs     @up
        lsr     a
        sta     tmp1
        lda     cdz
        ror     a
        lsr     tmp1
        ror     a
        tay
        ldx     rowof,y
@up:    lda     tz_lo,x
        cmp     cdz
        lda     tz_hi,x
        sbc     cdz+1
        bcs     @row
        inx
        bne     @up
@row:   stx     ck
        ldy     ti3,x           ; is the row's road on the screen?
        lda     ROWENT + 2,y
        cmp     #>NOTHING
        beq     @no
        txa
        clc
        adc     cbase
        tay
        lda     wrow,y
        bpl     @wide
@no:    clc
        rts
@wide:  sta     cwi
        ; the road's middle there: its left edge (less the bias a far row has) and its half width
        cpx     #NEAR_N
        bcs     @far
        lda     ledhi,x
        sta     cx+1
        lda     ledge,x
        jmp     @mid
@far:   sec
        lda     ledge,x
        sbc     tbias,x
        ldy     #0
        bcs     @pos
        dey
@pos:   sty     cx+1
@mid:   clc
        adc     thw,x
        sta     cx
        bcc     @off
        inc     cx+1
@off:   ldy     csel
        bmi     @car
        ; a thing: so far to the right, or to the left
        tya
        lsr     a
        php
        lda     smul,y
        clc
        adc     ck
        tay
        lda     soff,y
        plp
        bcs     @sub
@add:   clc
        adc     cx
        sta     cx
        bcc     @half
        inc     cx+1
        bcs     @half           ; (always)
@sub:   sta     tmp1
        sec
        lda     cx
        sbc     tmp1
        sta     cx
        bcs     @half
        dec     cx+1
        jmp     @half
        ; a car: across by clat (64 the edge) times the half width, a 64th of that, rounded down
@car:   lda     clat
        bpl     @abs
        eor     #$FF
        clc
        adc     #1
@abs:   sta     tmp1            ; |lat| times the half width
        lda     thw,x
        sta     tmp2
        lda     #0
        sta     tmp3
        ldy     #8
@mul:   lsr     tmp2
        bcc     @sk
        clc
        adc     tmp1
@sk:    ror     a
        ror     tmp3
        dey
        bne     @mul
        ; A, tmp3: the product. A 64th of it: two shifts left, and the top two bytes
        sta     tmp2
        lda     clat
        bmi     @neg
        lda     tmp3
        asl     a
        rol     tmp2
        asl     a
        rol     tmp2            ; (under 256: |lat| is under 128, the half width under 128)
        lda     tmp2
        jmp     @add
@neg:   clc                     ; rounded down, so up in size
        lda     tmp3
        adc     #63
        sta     tmp3
        bcc     @n1
        inc     tmp2
@n1:    lda     tmp3
        asl     a
        rol     tmp2
        asl     a
        rol     tmp2
        lda     tmp2
        jmp     @sub
        ; less half its width
@half:  ldy     cwi
        lda     swidth,y
        lsr     a
        sta     tmp1
        sec
        lda     cx
        sbc     tmp1
        sta     cx
        bcs     @seen
        dec     cx+1
        ; on the screen? under 160, and some of it past 0
@seen:  lda     cx+1
        beq     @right
        cmp     #$FF
        bne     @out
        clc
        lda     cx
        adc     swidth,y
        bcc     @out
        beq     @out
        sec
        rts
@right: lda     cx
        cmp     #160
        bcs     @out
        sec
        rts
@out:   clc
        rts

; ---- a place in the list ------------------------------------------------------
; The thing just placed (ck, cwi, cx, cdz; ckind, ccol), into the list being
; made (lb): the near one if it is on a near row and nearer than the one
; that is there; else one of the far, while there is room.
take:   ldx     lb
        lda     ck
        cmp     #FAR_ROW
        bcs     @far
        lda     c_kind,x
        bmi     @set            ; none yet
        lda     cdz
        cmp     c_dzl,x
        lda     cdz+1
        sbc     c_dzh,x
        bcs     @x
@set:   jsr     put
        ; behind the player's car, if it is over it at all
        lda     #0
        sta     c_cut,x
        lda     cx+1
        bmi     @x              ; (left of the screen: no part of it is so far right)
        lda     cx
        cmp     #OWN_X + 32
        bcs     @x
        ldy     cwi
        clc
        adc     swidth,y
        cmp     #OWN_X + 1
        bcc     @x
        inc     c_cut,x
@x:     rts
@far:   cpx     #LTHINGS
        bcs     @thing
        ldy     ncars
        cpy     #4
        bcs     @x
        inc     ncars
        bne     @at             ; (always)
@thing: ldy     nthings
        cpy     #3
        bcs     @x
        inc     nthings
@at:    iny                     ; (the far ones come after the near one's entry)
        tya
        clc
        adc     lb
        tax
        ; (fall into put)

; list entry X is the thing just placed
put:    lda     ckind
        clc
        adc     cwi
        sta     c_kind,x
        clc
        lda     cx
        adc     #48
        sta     c_hpos,x
        lda     ck              ; its foot: the row's lower line
        asl     a
        eor     #$FF
        sec
        adc     #PM_TOP + RACE_END
        sta     c_end,x         ; (one past it)
        lda     ccol
        sta     c_col,x
        lda     cdz
        sta     c_dzl,x
        lda     cdz+1
        sta     c_dzh,x
        lda     #0
        sta     c_cut,x
        rts

; The far cars in the order of their distances (there may be four, and the
; screen has room for three: the furthest goes).
sorted: lda     ncars
        cmp     #2
        bcc     @x
@pass:  ldy     #0              ; (a bubble: so few)
        ldx     #LCARS + 1
@cmp:   lda     c_dzl+1,x
        cmp     c_dzl,x
        lda     c_dzh+1,x
        sbc     c_dzh,x
        bcs     @ok
        jsr     swap
        iny
@ok:    inx
        cpx     ncars           ; (entries 1 to ncars: compare each with the next)
        bcc     @cmp
        tya
        bne     @pass
@x:     rts

; list entries X and X+1 change places
swap:   lda     c_kind,x
        pha
        lda     c_kind+1,x
        sta     c_kind,x
        pla
        sta     c_kind+1,x
        lda     c_hpos,x
        pha
        lda     c_hpos+1,x
        sta     c_hpos,x
        pla
        sta     c_hpos+1,x
        lda     c_end,x
        pha
        lda     c_end+1,x
        sta     c_end,x
        pla
        sta     c_end+1,x
        lda     c_col,x
        pha
        lda     c_col+1,x
        sta     c_col,x
        pla
        sta     c_col+1,x
        lda     c_dzl,x
        pha
        lda     c_dzl+1,x
        sta     c_dzl,x
        pla
        sta     c_dzl+1,x
        lda     c_dzh,x
        pha
        lda     c_dzh+1,x
        sta     c_dzh,x
        pla
        sta     c_dzh+1,x
        rts

; The cars that have tyres: the near one, and the first of the far that is
; big enough (its dots are more than a clock wide). Their pictures are the
; ones without; where the tyres go is noted for `missiles`.
tyred:  lda     #0
        sta     w_top
        sta     w_end
        sta     w_top+1
        sta     w_end+1
        ldx     #0
        lda     n_kind
        bmi     @far
        lda     n_car
        beq     @far
        ldy     #0
        jsr     @one
@far:   ldx     #1
@f:     cpx     #4
        bcs     @x
        lda     n_kind,x
        bmi     @nf
        lda     n_car,x
        beq     @nf
        lda     n_kind,x
        and     #$0F
        tay
        lda     ssize,y
        beq     @nf
        ldy     #1
        jmp     @one
@nf:    inx
        bne     @f
@x:     rts
; slot X's car has tyres: pair Y (0 the near missiles, 1 the far)
@one:   lda     n_kind,x
        and     #$0F
        sta     tmp1            ; its width
        ora     #K_BODY
        sta     n_kind,x
        stx     tmp2
        ldx     tmp1
        lda     ssize,x
        sta     w_size,y
        ldx     tmp2
        lda     n_end,x
        sta     w_end,y
        ldx     tmp1            ; the picture's top, and down to its tyres
        sec
        sbc     shp_h + K_BODY,x
        clc
        adc     styre,x
        sta     w_top,y
        ldx     tmp2
        lda     n_hpos,x
        ldx     tmp1
        clc
        adc     stl,x
        sta     w_x1,y
        ldx     tmp2
        lda     n_hpos,x
        ldx     tmp1
        clc
        adc     str,x
        sta     w_x2,y
        ldx     tmp2
        rts

; ---- into the players' memory -------------------------------------------------
; Slot `slot`: if its picture is not the one that is there, where it is
; there, the old one is taken out and the new one put in.
paint:  ldx     slot
        lda     #0
        sta     dst
        clc
        txa
        adc     #>P0
        sta     dst+1
        lda     n_kind,x
        bpl     @new
        lda     #0              ; none: what is there goes
        sta     tmp1
        sta     tmp2
        beq     @same
@new:   tay
        lda     n_end,x
        sta     tmp2            ; where it ends,
        sec
        sbc     shp_h,y
        sta     tmp1            ; and begins
        cpx     #0
        bne     @same
        lda     n_cut           ; (the near one, behind the player's car: its lines end over it)
        beq     @same
        lda     tmp2
        cmp     #OWN_AT
        bcc     @same
        lda     #OWN_AT
        sta     tmp2
        cmp     tmp1
        bcs     @same
        sta     tmp1
@same:  lda     n_kind,x
        cmp     o_kind,x
        bne     @draw
        lda     tmp1
        cmp     o_top,x
        bne     @draw
        lda     tmp2
        cmp     o_end,x
        beq     @x
@draw:  ldy     o_top,x         ; the old one's lines out, where the new one has none
        lda     o_end,x
        sta     tmp3
        lda     #0
@c1:    cpy     tmp3            ; (those over it)
        bcs     @c2
        cpy     tmp1
        bcs     @c2
        sta     (dst),y
        iny
        bne     @c1
@c2:    cpy     tmp2            ; (and those under it)
        bcs     @c3
        ldy     tmp2
@c3:    cpy     tmp3
        bcs     @in
        sta     (dst),y
        iny
        bne     @c3
@in:    lda     n_kind,x
        sta     o_kind,x
        lda     tmp1
        sta     o_top,x
        lda     tmp2
        sta     o_end,x
        lda     n_kind,x
        bmi     @x
        tay                     ; its lines, from the picture's first
        sec
        lda     shp_lo,y
        sbc     tmp1
        sta     src
        lda     shp_hi,y
        sbc     #0
        sta     src+1
        ldy     tmp1
@put:   cpy     tmp2
        bcs     @x
        lda     (src),y
        sta     (dst),y
        iny
        bne     @put
@x:     rts

; The missiles: each pair's lines (the near pair is missiles 0 and 1, the
; far 2 and 3; the player's own tyres are the far pair too, lower down).
missiles:
        ldx     #1
@pair:  lda     w_top,x
        cmp     m_top,x
        bne     @draw
        lda     w_end,x
        cmp     m_end,x
        beq     @next
@draw:  ldy     m_top,x
@clr:   tya
        cmp     m_end,x
        bcs     @in
        lda     MISSILES,y
        and     mkeep,x
        sta     MISSILES,y
        iny
        bne     @clr
@in:    cpx     #0              ; (the near pair, behind the player's car)
        bne     @on
        lda     n_cut
        beq     @on
        lda     w_end
        cmp     #OWN_AT
        bcc     @on
        lda     #OWN_AT
        sta     w_end
        cmp     w_top
        bcs     @on
        sta     w_top
@on:    lda     w_top,x
        sta     m_top,x
        tay
        lda     w_end,x
        sta     m_end,x
@set:   tya
        cmp     m_end,x
        bcs     @next
        lda     MISSILES,y
        ora     mbits,x
        sta     MISSILES,y
        iny
        bne     @set
@next:  dex
        bpl     @pair
        rts

        SEG_SPRRO
mkeep:  .byte   $F0, $0F
mbits:  .byte   $0F, $F0
        SEG_SPR

; ---- where they are, how wide, what colour ------------------------------------
; To the chip, and to what the vertical blank gives it again each frame
; (the player's own car has the far three from row FAR_ROW down).
regs:   ldx     #1
@m:     txa
        asl     a
        tay                     ; the pair's first missile
        lda     w_x1,x
        sta     _pm_x+4,y
        lda     w_x2,x
        sta     _pm_x+5,y
        dex
        bpl     @m
        lda     w_size+1        ; all four missiles' sizes
        asl     a
        asl     a
        ora     w_size+1
        asl     a
        asl     a
        ora     w_size
        asl     a
        asl     a
        ora     w_size
        sta     _pm_sizem
        ; to the chip now, unless the beam is so far down that the player's
        ; own car has them (the vertical blank will: a frame late)
        lda     VCOUNT
        cmp     #REGS_BY
        bcs     @late
        .repeat 8, n
        lda     _pm_x + n
        sta     HPOSP0 + n
        .endrepeat
        .repeat 4, n
        lda     _pm_col + n
        sta     COLPM0 + n
        lda     _pm_size + n
        sta     SIZEP0 + n
        .endrepeat
        lda     _pm_sizem
        sta     SIZEM
@late:  rts
REGS_BY = (32 + RACE_END - 2 * FAR_ROW - 8) / 2 ; (VCOUNT: four lines over row FAR_ROW's interrupt)
