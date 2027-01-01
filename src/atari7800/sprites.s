;
; sprites.s -- the 7800's pictures: the player's own car, the other cars
; and the things beside the road, objects in the slots' lists
; (server/internal/look/a78.go has the same, and is what this is held
; to).
;
; A picture is kept a line a page, its last line lowest (gen/atari7800/
; sprtab.s): an object in a slot's list shows two of its lines, the
; slot's lower line from the header's address and its upper from a page
; on. So a picture is a header in every slot it stands in, each two pages
; on from the one under it. The player's car is in its slots' lists for
; good, before anything else: only its pages change, when it leans. The
; rest are put after it, the farthest first, so the nearer is over the
; farther; one that stands behind the player's car and would be over it
; is left out of the car's slots.
;
; A thing's place: how far it is from the eye picks its row (the first
; whose distance is not less); where the row's strip was put gives the
; road's middle there, and the thing is across from it by its place
; across the road (64 the edge) times the half width, a 64th of that. Its
; picture is the one of its kind at the width that row has it, its foot
; on the row's lower line.
;
        .import pw, pwb, pslots, pfirst, pn, part_lo, part_hi, part_n, own_lo, own_hi, wrow, soff
        .import tedge, tedge2, rowof, tfill, tmost, sl_lo, sl_hi
        .import tz_lo, tz_hi, thw, tends_lo, tends_hi
        .import linelo, linehi
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        .import _things, _thing_n, _road_slices, _race_livery
        .importzp eyeslice, eyefrac, dsp_buf
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3, tmp4

        .include "hw78.inc"
        .include "tables.inc"
        FARX    _spr_frame
        FARX    _spr_init
        FARX    _spr_reset

K_CARA  = 0             ; the kinds of picture, sixteen widths each
K_CARB  = 16
K_SIGN  = 32
K_TREE  = 48
K_POST  = 64
K_ARROW = 80
K_ARROWL = 96
AHEAD   = VIEW_AHEAD - 1        ; slices in front of the eye's that anything is drawn on
OWN_TOP = OWN_ROW + OWN_SLOTS   ; the first slot over the player's car
MOST    = 16                    ; pictures a frame
LIST    = 64                    ; slots a frame's pictures may stand in

        .zeropage
p:      .res 2          ; a slot's list
cdz:    .res 2          ; a thing: how far from the eye
ck:     .res 1          ; its row
cwi:    .res 1          ; its width
cx:     .res 2          ; its left edge on the screen
s:      .res 1          ; the slot being written
alo:    .res 1          ; a header: the address,
ahi:    .res 1
opal:   .res 1          ; the palette and the width,
ohp:    .res 1          ; the place across
now:    .res 1          ; this frame's stamp

        .bss
fill:   .res NSLOTS     ; where a slot's list ends, this frame
lim:    .res NSLOTS     ; ...and where its pictures must
stamp:  .res NSLOTS     ; the frame a slot's list last had something put in it
lst0:   .res LIST       ; the slots whose lists had something put in them when each set was last made
lst1:   .res LIST
lstnew: .res LIST       ; ...and this time
lstn:   .res 2
newn:   .res 1
pose:   .res 2          ; how the player's car leans in each set ($FF: not yet)
buf:    .res 1          ; the set being made: 0 or 1
; what is in sight: the farthest first
n:      .res 1
c_row:  .res MOST
c_pid:  .res MOST
c_x:    .res MOST
c_pal:  .res MOST
c_cut:  .res MOST
total:  .res 1
first:  .res 1
cbase:  .res 1
csel:   .res 1          ; a thing: which of soff's four
clat:   .res 1          ; a car: across the road
cpid:   .res 1
cpal:   .res 1
left:   .res 1
count:  .res 1
slot:   .res 1
tv:     .res 1          ; the first thing at or past the eye's slice
tvs:    .res 2          ; ...which was this
tvend:  .res 1          ; the eye is past the last of them
k:      .res 1
pi:     .res 1
nsl:    .res 1
ocut:   .res 1
ba:     .res 2          ; a bar: from here
bb:     .res 2          ; to here, not with it

        SEG_SPRRO
; the n'th of the other cars, counted in the order of their seats without
; ours: its picture's kind and its palette
tcark:  .byte   K_CARA, K_CARB, K_CARA, K_CARB, K_CARA, K_CARB, K_CARB, K_CARB
tcarp:  .byte   $A0, $A0, $C0, $C0, $E0, $E0, $60, $60
; a thing's kind (a sign, a tree, a post, a grandstand, an arrow, the
; gantry): its class's part of wrow, its picture, its palette
tclass: .byte   48, 96, 144, $FF, 192, $FF, $FF, $FF
tkind:  .byte   K_SIGN, K_TREE, K_POST, 0, K_ARROW, 0, 0, 0
tpal:   .byte   $00, $40, $00, 0, $00, 0, 0, 0
smul:   .byte   0, 48, 96, 144          ; soff's four parts

        SEG_SPR

; void spr_init(void): the player's car's headers, in both sets (its
; pages: spr_frame). Once, after road_init.
_spr_init:
        ldx     #OWN_SLOTS - 1
@slot:  txa
        clc
        adc     #OWN_ROW
        tay
        lda     sl_hi,y
        sta     p+1
        lda     sl_lo,y
        sta     p
        ldy     #S_OWN + 1
        lda     #$80 | ((-OWN_W / 4) & 31)
        sta     (p),y
        ldy     #S_OWN + 3
        lda     #OWN_X
        sta     (p),y
        ldy     #S_OWN + S_LEN + 1
        lda     #$80 | ((-OWN_W / 4) & 31)
        sta     (p),y
        ldy     #S_OWN + S_LEN + 3
        lda     #OWN_X
        sta     (p),y
        dex
        bpl     @slot
        ; (on into the reset)

; void spr_reset(void): nothing is in the lists, and the things are to be
; found again
_spr_reset:
        lda     #$FF
        sta     pose
        sta     pose+1
        sta     tvs
        sta     tvs+1
        lda     #0
        sta     tv
        sta     tvend
        ; every slot's list ends where its pictures would begin, in both sets
        ldx     #NSLOTS - 1
@end:   lda     sl_hi,x
        sta     p+1
        lda     sl_lo,x
        sta     p
        ldy     tfill,x
        iny
        lda     #0
        sta     (p),y
        tya
        clc
        adc     #S_LEN
        tay
        lda     #0
        sta     (p),y
        sta     stamp,x
        dex
        bpl     @end
        sta     lstn
        sta     lstn+1
        lda     #1
        sta     now
        rts

; void __fastcall__ spr_frame(uint8_t pose): the pictures, into the set
; of lists being made (after road_rows: the rows' strips say where the
; road is). pose: the player's car steered left (0), straight, or right.
_spr_frame:
        ldx     #0
        ldy     dsp_buf
        beq     @set
        inx
@set:   stx     buf
        cmp     pose,x
        bne     @lean
        jmp     @leant
@lean:  sta     pose,x
        asl     a               ; its fifteen slots' pages, that way
        asl     a
        asl     a
        asl     a
        sec
        sbc     pose,x
        tay
        ldx     dsp_buf
        .repeat OWN_SLOTS, i
        lda     own_lo + i,y
        sta     SLOTS + 128 * (OWN_ROW + i) + S_OWN,x
        lda     own_hi + i,y
        sta     SLOTS + 128 * (OWN_ROW + i) + S_OWN + 2,x
        .endrepeat
@leant: inc     now
        bne     @stamp
        inc     now             ; (never 0: a list that has never had anything)
@stamp: lda     #0
        sta     newn
        sta     n
        jsr     bars
        jsr     cars
        jsr     things
        ; no more slots of pictures than a frame has time for: the farthest go
        lda     #0
        sta     first
        sta     total
        ldx     n
        beq     @stale
@sum:   dex
        ldy     c_pid,x
        clc
        lda     total
        adc     pslots,y
        sta     total
        txa
        bne     @sum
@over:  lda     total
        cmp     #SPR_BUDGET + 1
        bcc     @put
        ldx     first
        ldy     c_pid,x
        sec
        sbc     pslots,y
        sta     total
        inc     first
        bne     @over           ; (always)
@put:   ldx     first
@each:  cpx     n
        bcs     @stale
        stx     count
        jsr     picture
        ldx     count
        inx
        bne     @each
        ; a list that had something when this set was last made, and has
        ; nothing now: it ends where its pictures would begin
@stale: ldx     buf
        ldy     lstn,x
        beq     @keep
@old:   dey
        sty     count
        ldx     buf
        bne     @one
        ldx     lst0,y
        jmp     @which
@one:   ldx     lst1,y
@which: lda     stamp,x
        cmp     now
        beq     @nx
        lda     sl_hi,x
        sta     p+1
        lda     sl_lo,x
        ora     dsp_buf
        sta     p
        ldy     tfill,x
        iny
        lda     #0
        sta     (p),y
@nx:    ldy     count
        bne     @old
@keep:  ldx     buf             ; the slots that have something now: for the next time
        lda     newn
        sta     lstn,x
        tay
        beq     @x
        txa
        bne     @c1
@c0:    lda     lstnew - 1,y
        sta     lst0 - 1,y
        dey
        bne     @c0
        rts
@c1:    lda     lstnew - 1,y
        sta     lst1 - 1,y
        dey
        bne     @c1
@x:     rts

; Slot X's list is to have something put in it: Y = where (the carry set:
; there is no room), and p is the list. The first time in a frame, the
; list begins again where its pictures do.
room:   lda     sl_hi,x
        sta     p+1
        lda     sl_lo,x
        ora     dsp_buf
        sta     p
        lda     stamp,x
        cmp     now
        beq     @have
        ldy     newn            ; (noted, for the set's next making)
        cpy     #LIST
        bcs     @full
        lda     now
        sta     stamp,x
        txa
        sta     lstnew,y
        inc     newn
        lda     tmost,x
        sta     lim,x
        lda     tfill,x
        bne     @at             ; (always)
@have:  lda     fill,x
@at:    cmp     lim,x
        bcs     @full
        tay
        adc     #4              ; (the carry is clear)
        sta     fill,x
        clc
        rts
@full:  sec
        rts

; A header into slot X's list: alo, opal, ahi, ohp; the list ends after
; it. (The carry set: there was no room.)
header: jsr     room
        bcs     @x
        lda     alo
        sta     (p),y
        iny
        lda     opal
        sta     (p),y
        iny
        lda     ahi
        sta     (p),y
        iny
        lda     ohp
        sta     (p),y
        iny
        iny
        lda     #0
        sta     (p),y
        clc
@x:     rts

; ---- the line -----------------------------------------------------------------
; The rows that show the line across the road (road.s: linelo, linehi)
; have it painted over their road: objects of white from the road's left
; edge to its right; where the player's car stands, beside it only.
bars:   ldx     linelo
        bpl     @row
@x:     rts
@row:   cpx     linehi
        bcs     @x
        stx     ck
        jsr     middle
        bcs     @known
        jmp     @next
@known: ldx     ck
        sec                     ; from the middle less the half width, twice that far
        lda     cx
        sbc     thw,x
        sta     ba
        lda     cx+1
        sbc     #0
        sta     ba+1
        clc
        lda     cx
        adc     thw,x
        sta     bb
        lda     cx+1
        adc     #0
        sta     bb+1
        ; on the screen only
        lda     ba+1
        bpl     @l
        lda     #0
        sta     ba
        sta     ba+1
@l:     lda     bb+1
        bmi     @next
        bne     @wide
        lda     bb
        cmp     #160
        bcc     @r
@wide:  lda     #160
        sta     bb
        lda     #0
        sta     bb+1
@r:     lda     ba+1
        bne     @next           ; (its left edge is off the right)
        lda     ba
        cmp     bb
        bcs     @next
        ldx     ck
        cpx     #OWN_ROW
        bcc     @whole
        cpx     #OWN_TOP
        bcs     @whole
        lda     bb              ; beside the player's car: left of it, then right
        pha
        cmp     #OWN_X
        bcc     @lp
        lda     #OWN_X
        sta     bb
@lp:    jsr     bar
        pla
        sta     bb
        lda     ba
        cmp     #OWN_X + OWN_W
        bcs     @whole
        lda     #OWN_X + OWN_W
        sta     ba
@whole: jsr     bar
@next:  ldx     ck
        inx
        jmp     @row

; white from ba up to bb (both on the screen), in row ck's slot: runs of
; twenty bytes at the most, then a byte of one, two or three pixels
bar:    lda     #0
        sta     opal            ; (palette 0: its third colour is white)
@run:   sec
        lda     bb
        sbc     ba
        bcc     @x
        beq     @x
        cmp     #4
        bcc     @end
        lsr     a
        lsr     a
        cmp     #21
        bcc     @n
        lda     #20
@n:     sta     tmp1            ; bytes
        eor     #$FF
        clc
        adc     #1
        and     #31
        sta     opal
        lda     #<WHITE_AT
        sta     alo
        lda     #>WHITE_AT
        sta     ahi
        lda     ba
        sta     ohp
        ldx     ck
        jsr     header
        lda     tmp1
        asl     a
        asl     a
        clc
        adc     ba
        sta     ba
        bne     @run            ; (always: the screen's right edge is 160)
@end:   tax                     ; one, two or three pixels
        lda     tends_lo - 1,x
        sta     alo
        lda     tends_hi - 1,x
        sta     ahi
        lda     #$1F
        sta     opal
        lda     ba
        sta     ohp
        ldx     ck
        jmp     header
@x:     rts

; ---- the other cars -------------------------------------------------------------
; Each of the others: how far in front of the eye, and if it is in sight,
; a place in the list.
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
        lda     _o_seat,x       ; which of the others it is, by its seat
        cmp     _race_livery
        bcc     @idx
        beq     @idx
        sbc     #1              ; (the carry is set)
@idx:   tay
        lda     tcark,y
        sta     cpid
        lda     tcarp,y
        sta     cpal
        jsr     place
        bcc     @next
        jsr     take
        jmp     @next

; ---- the things beside the road ----------------------------------------------
; From the first at or past the eye's slice, in the order of their slices
; (which is the order of their distances), round the lap's end: SPR_LOOK
; of them at the most, and no further than the sight's end.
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
        lda     _thing_n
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
        bcc     @skip           ; behind the eye
        lda     #<Z_THINGS      ; too far off to draw (and so is every one after it)
        cmp     cdz
        lda     #>Z_THINGS
        sbc     cdz+1
        bcc     @done
        ldy     #2
        lda     (ptr2),y        ; its kind, its side, turned over
        sta     tmp4
        and     #$30
        beq     @skip           ; over the road
        ldx     #0              ; soff's part: 98 or 124 across, right or left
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
        beq     @skip           ; a grandstand, the gantry: not drawn
        sta     cbase
        lda     tpal,x
        sta     cpal
        lda     tkind,x
        cpx     #4              ; an arrow that points left
        bne     @kind
        bit     tmp4
        bvc     @kind
        lda     #K_ARROWL
@kind:  sta     cpid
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

; ---- a thing's place ---------------------------------------------------------
; cx = the road's middle on row ck, from where its strip was put in the
; set being made (the carry clear: the strip is off the screen, and so
; nothing is known). X is the row after.
middle: ldx     ck
        lda     sl_hi,x
        sta     p+1
        lda     sl_lo,x
        ora     dsp_buf
        sta     p
        ldy     #S_ROAD + 3
        lda     (p),y
        cmp     #160
        beq     @second
        clc
        adc     tedge,x
        sta     cx
        lda     (p),y
        jmp     @hi
@second: cpx    #NEAR_N
        bcs     @no
        ldy     #S_ROAD + 7     ; a near row whose left object is off the screen: by its right one
        lda     (p),y
        cmp     #160
        beq     @no
        clc
        adc     tedge2,x
        sta     cx
        lda     (p),y
@hi:    ; A: the object's place (not 160). Under 160 it is on the screen; over, left of it.
        pha
        lda     #0
        rol     a               ; (the carry of the sum)
        sta     cx+1
        pla
        cmp     #160
        bcc     @yes
        dec     cx+1
@yes:   sec
        rts
@no:    clc
        rts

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
        txa
        clc
        adc     cbase
        tay
        lda     wrow,y
        bmi     @no
        sta     cwi
        jsr     middle          ; the road's middle there
        bcs     @mid
@no:    clc
        rts
@mid:   ldy     csel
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
        lda     pw,y            ; (a car's widths are every kind's)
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
        adc     pw,y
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

; The thing just placed (ck, cwi, cx; cpid its kind, cpal its palette)
; into the list, which is kept the farthest first: after those on its own
; row and beyond.
take:   ldx     n
        cpx     #MOST
        bcs     @x
@shift: txa                     ; the nearer ones move up one
        beq     @here
        lda     c_row - 1,x
        cmp     ck
        bcs     @here
        sta     c_row,x
        lda     c_pid - 1,x
        sta     c_pid,x
        lda     c_x - 1,x
        sta     c_x,x
        lda     c_pal - 1,x
        sta     c_pal,x
        lda     c_cut - 1,x
        sta     c_cut,x
        dex
        bpl     @shift          ; (always)
@here:  lda     ck
        sta     c_row,x
        clc
        lda     cpid
        adc     cwi
        sta     c_pid,x
        tay
        lda     cx
        sta     c_x,x
        lda     pwb,y
        ora     cpal
        sta     c_pal,x
        ; behind the player's car, and over it: not in the car's slots
        lda     #0
        sta     c_cut,x
        lda     ck
        cmp     #OWN_ROW + 1
        bcc     @in
        lda     cx+1
        bmi     @neg
        lda     cx
        cmp     #OWN_X + OWN_W
        bcs     @in
@neg:   clc                     ; (its left edge is left of the car's right: is its right past the car's left?)
        lda     cx
        adc     pw,y
        bcs     @wrap
        ldy     cx+1
        bmi     @in             ; (all of it is off the left)
        cmp     #OWN_X + 1
        bcc     @in
        bcs     @cut
@wrap:  ldy     cx+1
        bpl     @cut            ; (past 255)
        cmp     #OWN_X + 1
        bcc     @in
@cut:   lda     #OWN_TOP
        sta     c_cut,x
@in:    inc     n
@x:     rts

; Picture X of the list, into the lists of the slots it stands in: from
; its row's slot up, a part at a time, two pages a slot.
picture:
        lda     c_row,x
        sta     s
        lda     c_x,x
        sta     ohp
        lda     c_pal,x
        sta     opal
        lda     c_cut,x
        sta     ocut
        ldy     c_pid,x
        lda     pslots,y
        sta     nsl
        lda     pfirst,y
        sta     pi
@part:  ldy     pi
        lda     part_lo,y
        sta     alo
        lda     part_hi,y
        sta     ahi
        lda     part_n,y
        sta     k
@slot:  ldx     s
        cpx     #NSLOTS
        bcs     @x
        cpx     ocut
        bcc     @next
        jsr     header
@next:  inc     s
        dec     nsl
        beq     @x
        inc     ahi
        inc     ahi
        dec     k
        bne     @slot
        inc     pi
        bne     @part           ; (always)
@x:     rts
