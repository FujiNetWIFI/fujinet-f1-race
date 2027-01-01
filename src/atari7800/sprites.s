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
        .import tedge, tedge2, rowof, tfill, tmost, sl_lo, sl_hi, sq_lo, sq_hi
        .import tz_lo, tz_hi, thw, tends_lo, tends_hi
        .import linelo, linehi
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        .import _things, _thing_n, _road_slices, _race_livery
        .importzp eyeslice, eyefrac, buf, buf_r
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3, tmp4

        .include "hw78.inc"
        .include "tables.inc"
        FARX    _spr_frame
        FARX    _spr_init
        FARX    _spr_reset
        .export _spr_total := total, _spr_n := n        ; (the rigs': how much a frame had to put up)

K_CARA  = 0             ; the kinds of picture, sixteen widths each
K_CARB  = 16
K_SIGN  = 32
K_TREE  = 48
K_POST  = 64
K_ARROW = 80
K_ARROWL = 96
AHEAD   = VIEW_AHEAD - 1        ; slices in front of the eye's that anything is drawn on
OWN_TOP = OWN_ROW + OWN_SLOTS   ; the first slot over the player's car
        .assert GEN_PSLOTS = PSLOTS, error, "the tables are made for other slots than hw78.inc has"
MOST    = 16                    ; pictures a frame
RUNS    = 24                    ; runs of slots a frame's pictures and bars may be

        .zeropage
p:      .res 2          ; a slot's list
cdz:    .res 2          ; a thing: how far from the eye
ck:     .res 1          ; its row
cwi:    .res 1          ; its width
cx:     .res 2          ; its left edge on the screen
sn:     .res 1          ; the slot being written
alo:    .res 1          ; a header: the address,
ahi:    .res 1
opal:   .res 1          ; the palette and the width,
ohp:    .res 1          ; the place across
k:      .res 1          ; a picture: slots of the part left,
nsl:    .res 1          ; of all of it,
ocut:   .res 1          ; the first slot it may be in,
pi:     .res 1          ; which part

        .bss
fill:   .res PSLOTS     ; where a slot's list ends: where its pictures begin (tfill), if it has none
; the runs of slots that had something put in their lists when each set
; was last made (a run: its first slot, and how many), and this time's
old_s:  .res 3 * RUNS
old_n:  .res 3 * RUNS
oldc:   .res 3
cur_s:  .res RUNS
cur_n:  .res RUNS
curc:   .res 1
rbase:  .res 1          ; where the set being made has its runs
pose:   .res 3          ; how the player's car leans in each set ($FF: not yet)
bufp:   .res 1          ; the set being made: where its part of sl_lo and sl_hi begins
; what is in sight: the farthest first
n:      .res 1
c_row:  .res MOST
c_pid:  .res MOST
c_x:    .res MOST
c_pal:  .res MOST
c_cut:  .res MOST
mi:     .res 1          ; the lists taken together: the next car, the next thing
mj:     .res 1
lbase:  .res 1          ; the list something in sight goes into, and how many it has
lcount: .res 1
; what is in sight, as it was last looked for: the cars, then the things
S_CARS  = 7
S_THINGS = 8
s_row:  .res S_CARS + S_THINGS
s_pid:  .res S_CARS + S_THINGS
s_pal:  .res S_CARS + S_THINGS
s_offl: .res S_CARS + S_THINGS  ; from the road's middle on its row to its left edge
s_offh: .res S_CARS + S_THINGS
s_cars: .res 1
s_things: .res 1
turn:   .res 1          ; whose turn it is to be looked for: the cars' (0), the things' (1); $FF: both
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
ba:     .res 2          ; a bar: from here
bb:     .res 2          ; to here, not with it

        SEG_SPRRO
; the n'th of the other cars, counted in the order of their seats without
; ours: its picture's kind (its livery ink 1, or ink 2) and its palette
; (1, 5, 6, 7: two cars each, and black)
tcark:  .byte   K_CARA, K_CARB, K_CARA, K_CARB, K_CARA, K_CARB, K_CARA, K_CARB
tcarp:  .byte   $20, $20, $A0, $A0, $C0, $C0, $E0, $E0
; a thing's kind (a sign, a tree, a post, a grandstand, an arrow, the
; gantry): its class's part of wrow, its picture, its palette
tclass: .byte   48, 96, 144, $FF, 192, $FF, $FF, $FF
tkind:  .byte   K_SIGN, K_TREE, K_POST, 0, K_ARROW, 0, 0, 0
tpal:   .byte   $00, $40, $00, 0, $00, 0, 0, 0
smul:   .byte   0, 48, 96, 144          ; soff's four parts
runb:   .byte   0, RUNS, 2 * RUNS       ; a set's runs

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
@set:   lda     #$80 | ((-OWN_W / 4) & 31)
        sta     (p),y
        iny
        iny
        lda     #OWN_X
        sta     (p),y
        tya
        clc
        adc     #S_LEN - 2
        tay
        cpy     #3 * S_LEN
        bcc     @set
        dex
        bpl     @slot
        ; (on into the reset)

; void spr_reset(void): nothing is in the lists, and the things are to be
; found again
_spr_reset:
        lda     #$FF
        sta     pose
        sta     pose+1
        sta     pose+2
        sta     tvs
        sta     tvs+1
        lda     #0
        sta     tv
        sta     tvend
        ; every slot's list ends where its pictures would begin, in every set
        ldx     #PSLOTS - 1
@end:   lda     sl_hi,x
        sta     p+1
        lda     sl_lo,x
        sta     p
        ldy     tfill,x
        tya
        sta     fill,x
        iny
@three: lda     #0
        sta     (p),y
        tya
        clc
        adc     #S_LEN
        tay
        cpy     #3 * S_LEN
        bcc     @three
        dex
        bpl     @end
        lda     #0
        sta     oldc
        sta     oldc+1
        sta     oldc+2
        sta     s_cars
        sta     s_things
        lda     #$FF
        sta     turn
        rts

; p = slot X's list in the set being made
.macro  CELL
        clc
        lda     sl_lo,x
        adc     buf_r
        sta     p
        lda     sl_hi,x
        adc     #0
        sta     p+1
.endmacro

; void __fastcall__ spr_frame(uint8_t pose): the pictures, into the set
; of lists being made (after road_rows: the rows' strips say where the
; road is). pose: the player's car steered left (0), straight, or right.
_spr_frame:
        ldx     buf
        cmp     pose,x
        bne     @lean
        jmp     @fresh
@lean:  sta     pose,x
        asl     a               ; its fifteen slots' pages, that way
        asl     a
        asl     a
        asl     a
        sec
        sbc     pose,x
        tay
        ldx     buf_r
        .repeat OWN_SLOTS, i
        lda     own_lo + i,y
        sta     SLOTS + S_STEP * (OWN_ROW + i) + S_OWN,x
        lda     own_hi + i,y
        sta     SLOTS + S_STEP * (OWN_ROW + i) + S_OWN + 2,x
        .endrepeat
@fresh: lda     #0
        sta     curc
        sta     n
        jsr     bars
        ; What is in sight is looked for on alternate frames, the cars one
        ; and the things beside the road the next (it is long, and may be a
        ; frame old without harm); where each is across is the road's own
        ; this frame.
        lda     turn
        eor     #1
        sta     turn
        bmi     @both           ; (nothing has been looked for yet)
        bne     @th
        jsr     cars
        jmp     @up
@both:  and     #1
        sta     turn
        jsr     cars
@th:    jsr     things
        ; The two lists are each in order, the farthest first: this frame's
        ; pictures are the two taken together in that order (of two on a
        ; row, the car is the farther).
@up:    lda     #0
        sta     mi
        sta     total
        lda     #S_CARS
        sta     mj
@merge: ldx     mi
        cpx     s_cars
        bcs     @thg            ; (no more cars)
        lda     mj
        sec
        sbc     #S_CARS
        cmp     s_things
        bcs     @car            ; (no more things)
        ldy     mj
        lda     s_row,x
        cmp     s_row,y
        bcs     @car
        tya
        tax
@tk:    inc     mj
        jsr     shown
        jmp     @merge
@car:   inc     mi
        jsr     shown
        jmp     @merge
@thg:   lda     mj
        tax
        sec
        sbc     #S_CARS
        cmp     s_things
        bcc     @tk
        ; No more slots of pictures than a frame has time for (`total` is the
        ; cars' slots: `shown` adds them up). The cars come first: if they
        ; alone are too many, the farthest go. Then the things, the nearest
        ; first, each if there is room for it still.
        ldx     n
        bne     @some
        jmp     @stale
@some:  ldx     #0
@over:  lda     total
        cmp     #SPR_BUDGET + 1
        bcc     @fit
@far:   ldy     c_pid,x         ; the next car, from the far end: it goes
        inx
        cpy     #K_SIGN
        bcs     @far
        sec
        sbc     pslots,y
        sta     total
        lda     #$FF
        sta     c_row - 1,x
        bne     @over           ; (always)
@fit:   ldx     n               ; the things, from the near end
@thing: dex
        bmi     @put
        ldy     c_pid,x
        cpy     #K_SIGN
        bcc     @thing
        clc
        lda     total
        adc     pslots,y
        cmp     #SPR_BUDGET + 1
        bcs     @none
        sta     total
        bcc     @thing          ; (always)
@none:  lda     #$FF            ; (no room for it)
        sta     c_row,x
        bne     @thing          ; (always)
@put:   lda     #0
        sta     first
@each:  ldx     first
        cpx     n
        bcs     @stale
        lda     c_row,x
        bmi     @gone
        jsr     picture
@gone:  inc     first
        bne     @each           ; (always)
        ; a list that had something when this set was last made, and has
        ; nothing now: it ends where its pictures would begin
@stale: ldx     buf
        lda     runb,x
        sta     rbase
        clc
        adc     oldc,x
        tay
@old:   cpy     rbase
        beq     @keep
        dey
        sty     k
        ldx     old_s,y
        lda     old_n,y
        sta     count
@os:    lda     fill,x
        cmp     tfill,x
        bne     @has
        CELL                    ; (nothing now)
        ldy     tfill,x
        iny
        lda     #0
        sta     (p),y
@has:   inx
        dec     count
        bne     @os
        ldy     k
        jmp     @old
        ; this time's runs: for the next time this set is made; and the
        ; lists' ends as they are with nothing, for the next frame
@keep:  ldx     buf
        lda     curc
        sta     oldc,x
        beq     @x
        sta     k
        ldy     rbase
        ldx     #0
@copy:  lda     cur_s,x
        sta     old_s,y
        lda     cur_n,x
        sta     old_n,y
        sta     count
        stx     nsl
        lda     cur_s,x
        tax
@rs:    lda     tfill,x
        sta     fill,x
        inx
        dec     count
        bne     @rs
        ldx     nsl
        iny
        inx
        cpx     k
        bne     @copy
@x:     rts

; List entry X of what is in sight: if any of it is on the screen, it is
; one of this frame's pictures. X is kept.
shown:  stx     count
        lda     s_row,x
        sta     ck
        jsr     middle
        bcc     @x
        ldx     count
        clc
        lda     cx
        adc     s_offl,x
        sta     cx
        lda     cx+1
        adc     s_offh,x
        sta     cx+1
        lda     s_pal,x
        sta     cpal
        lda     s_pid,x
        sta     cpid
        tay
        jsr     seen
        bcc     @x
        jsr     take
@x:     ldx     count
        rts

; A run of slots is to have something put in its lists: from slot X, A of
; them. (No room for it in the list of runs: the carry set.)
run:    ldy     curc
        cpy     #RUNS
        bcs     @x
        sta     cur_n,y
        txa
        sta     cur_s,y
        inc     curc
        clc
@x:     rts

; A header into slot X's list: alo, opal, ahi, ohp; the list ends after
; it. (Its run is noted by whoever calls; X is kept.)
header: CELL
        ldy     fill,x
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
        tya
        sta     fill,x
        iny
        lda     #0
        sta     (p),y
        rts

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
        lda     #1
        jsr     run
        bcc     @noted
        jmp     @next
@noted: ldx     ck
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
cars:   lda     #0
        sta     s_cars
        ldx     _o_n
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
        lda     #0
        sta     lbase
        lda     s_cars
        sta     lcount
        jsr     keep
        inc     s_cars
        jmp     @next

; What was just placed is in sight (ck, cwi, cx; cpid its kind, cpal its
; palette): into its list, which begins at `lbase` and has `lcount`
; already; the list is kept the farthest first, and of two on a row the
; one found first.
keep:   clc
        lda     lbase
        adc     lcount
        tax
@up:    cpx     lbase           ; the nearer ones move up one
        beq     @here
        lda     s_row - 1,x
        cmp     ck
        bcs     @here
        sta     s_row,x
        lda     s_pid - 1,x
        sta     s_pid,x
        lda     s_pal - 1,x
        sta     s_pal,x
        lda     s_offl - 1,x
        sta     s_offl,x
        lda     s_offh - 1,x
        sta     s_offh,x
        dex
        bpl     @up             ; (always)
@here:  lda     ck
        sta     s_row,x
        lda     cx
        sta     s_offl,x
        lda     cx+1
        sta     s_offh,x
        clc
        lda     cpid
        adc     cwi
        sta     s_pid,x
        tay
        lda     pwb,y
        ora     cpal
        sta     s_pal,x
        inc     lcount
        rts

; ---- the things beside the road ----------------------------------------------
; From the first at or past the eye's slice, in the order of their slices
; (which is the order of their distances), round the lap's end: SPR_LOOK
; of them at the most, and no further than the sight's end.
things: lda     #0
        sta     s_things
        lda     _thing_n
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
        lda     s_things
        cmp     #S_THINGS
        bcs     @skip
        sta     lcount
        lda     #S_CARS         ; (the things' part of the lists)
        sta     lbase
        jsr     keep
        inc     s_things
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
        CELL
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
; is in sight: then ck is its row, cwi its width, and cx how far from the
; road's middle on that row its left edge is.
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
        bpl     @wide
@no:    clc
        rts
@wide:  sta     cwi
        lda     #0              ; from the road's middle there:
        sta     cx
        sta     cx+1
        ldy     csel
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
@abs:   sta     tmp1            ; |lat| times the half width: a quarter of the square of their sum,
        clc                     ; less a quarter of the square of their difference
        adc     thw,x
        tay
        sec
        lda     tmp1
        sbc     thw,x
        bcs     @dif
        eor     #$FF
        adc     #1              ; (the carry is clear)
@dif:   tax
        sec
        lda     sq_lo,y
        sbc     sq_lo,x
        sta     tmp3
        lda     sq_hi,y
        sbc     sq_hi,x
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
        bcs     @placed
        dec     cx+1
@placed: sec
        rts

; cx: a picture's left edge, Y its kind and width. On the screen (the
; carry set)? Under 160, and some of it past 0.
seen:   lda     cx+1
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

; A picture that is on the screen (ck its row, cx its left edge, cpid its
; kind and width, cpal its header's palette and width) at the end of this
; frame's list, which is made the farthest first. A car's slots are
; added to `total`.
take:   ldx     n
        cpx     #MOST
        bcc     @room
        rts
@room:  lda     ck
        sta     c_row,x
        lda     cpid
        sta     c_pid,x
        tay
        cmp     #K_SIGN
        bcs     @thing
        clc
        lda     total
        adc     pslots,y
        sta     total
@thing: lda     cx
        sta     c_x,x
        lda     cpal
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
        rts

; Picture X of the list, into the lists of the slots it stands in: from
; its row's slot up, a part at a time, two pages a slot. A slot's list
; that is full does not get it.
picture:
        lda     c_x,x
        sta     ohp
        lda     c_pal,x
        sta     opal
        lda     c_cut,x
        sta     ocut
        ldy     c_pid,x
        lda     pfirst,y
        sta     pi
        lda     pslots,y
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
@fits:  ldx     sn
        lda     nsl
        jsr     run
        bcs     @x
        ldx     sn
        CELL
@part:  ldy     pi
        lda     part_lo,y
        sta     alo
        lda     part_hi,y
        sta     ahi
        lda     part_n,y
        sta     k
@slot:  ldx     sn
        cpx     ocut
        bcc     @cut            ; (behind the player's car: not in its slots)
        lda     fill,x
        cmp     tmost,x
        bcs     @full
        tay
        lda     alo
        sta     (p),y
        iny
        lda     opal
        sta     (p),y
        iny
        lda     ahi
        sta     (p),y
        adc     #2              ; (the carry is clear: the next slot's lines are two pages on)
        sta     ahi
        iny
        lda     ohp
        sta     (p),y
        iny
        tya
        sta     fill,x
        iny
        lda     #0
        sta     (p),y
@next:  dec     nsl
        beq     @x
        inc     sn
        clc                     ; the next slot's list
        lda     p
        adc     #S_STEP
        sta     p
        bcc     @same
        inc     p+1
@same:  dec     k
        bne     @slot
        inc     pi
        bne     @part           ; (always)
@x:     rts
@cut:
@full:  inc     ahi
        inc     ahi
        bne     @next           ; (always: a page is never 0)
