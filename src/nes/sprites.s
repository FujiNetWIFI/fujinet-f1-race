;
; sprites.s -- the NES's pictures: the player's own car, the other cars and
; the things beside the road, sprites of 8 by 16 (server/internal/look/
; nes.go has the same, and is what this is held to).
;
; The PPU's table is 64 sprites, the first in front, and it shows eight on
; a line. So the order is the player's car, the other cars from the
; nearest, the things from the nearest; and a picture goes in whole or not
; at all: the screen is counted in bands of eight lines, and a picture that
; would make a ninth sprite in any band it has lines in, or a 64th in the
; table, is left out. A sprite cannot begin left of the screen: a picture
; part off the left edge loses those columns.
;
; A picture (gen/nes/sprtab.s) is rows of sprites, the top row first; a
; cell is its place across in the picture and its sprite. Turned over (the
; car steered left, an arrow that points left), a cell is as far from the
; picture's right edge as it was from its left.
;
; What is in sight is looked for on alternate frames, the cars one and the
; things the next (it is long, and may be a frame old without harm), and
; put where the road is every frame: a row's slide says where its middle
; is (the set's t_xs, and t_nt for the table it is in: the timed loop has
; done its sums by now). A row that is all ground has no slide: nothing
; that stands on it is shown.
;
        .export _ovl_spr_frame, _ovl_spr_look, _ovl_spr_reset       ; (reached through tools/nes/far.txt's wrappers)
        .import _disp_pub
        .export _spr_n := nspr          ; (the rigs': how many sprites a frame has)
        .import pw, prow, pnrow, rfirst, rn, cdx, ctile, wrow, soff, rowof, sq_lo, sq_hi
        .import tz_lo, tz_hi, thw, t_nt, t_xs, _tlivery
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        .import _things, _thing_n, _road_slices, _pal
        .importzp eyeslice, eyefrac, _oam_made, _set_place, _pal_new, _car_wheel
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3, tmp4

        .include "nes.inc"
        .include "tables.inc"

K_CARA  = 0             ; the kinds of picture, sixteen widths each
K_CARB  = 16
K_SIGN  = 32
K_TREE  = 48
K_POST  = 64
K_ARROW = 80
AHEAD   = VIEW_AHEAD - 1        ; slices in front of the eye's that anything is drawn on
S_CARS  = NES_CARS
S_THINGS = SPR_LOOK
ON_LINE = 8
BANDS   = 33
FLIP    = $40
OWN_MOST = 48                   ; the player's car: its sprites' bytes at the most,
OWN_B0  = (OWN_FOOT - 31) / 8   ; the first band it has lines in,
OWN_BN  = OWN_FOOT / 8 - OWN_B0 + 1     ; and how many

        .zeropage
cdz:    .res 2          ; a thing: how far from the eye
ck:     .res 1          ; its row
cwi:    .res 1          ; its width
cx:     .res 2          ; its left edge, from the road's middle and then on the screen
oy:     .res 1          ; a row of sprites: its top line
oat:    .res 1          ; a sprite's attributes
cn:     .res 1          ; cells of the picture that are on the screen
on:     .res 1          ; where the next sprite goes in the table (four bytes each)

        .segment "BSS2"         ; (the console's own RAM: f1-nes.cfg)
nspr:   .res 1
bands:  .res BANDS      ; sprites in each band of eight lines
last:   .res 2          ; where each of the two tables' sprites ended when it was last made
; the player's car in each pose (straight, steered right, steered left):
own_t:  .res 3 * OWN_MOST       ; its sprites, as they go into the table,
own_on: .res 3                  ; how many bytes of them,
own_b:  .res 3 * OWN_BN         ; and how many each of its bands has
own_in: .res 2                  ; the pose each of the two tables has ($FF: none)
fast:   .res 1                  ; a picture with no cell off the screen
pose:   .res 1                  ; the player's car, as it was when what is in sight was last looked for
; what is in sight: the nearest first
s_row:  .res S_CARS + S_THINGS
s_pid:  .res S_CARS + S_THINGS
s_at:   .res S_CARS + S_THINGS  ; its sprites' attributes
s_offl: .res S_CARS + S_THINGS  ; from the road's middle on its row to its left edge
s_offh: .res S_CARS + S_THINGS
s_cars: .res 1
s_things: .res 1
turn:   .res 1          ; whose turn it is to be looked for: the cars' (0), the things' (1); $FF: both
lbase:  .res 1          ; the list something in sight goes into, and how many it has
lcount: .res 1
cbase:  .res 1          ; a thing's class: which of wrow's tables
csel:   .res 1          ; which of soff's four
clat:   .res 1          ; a car: across the road
cpid:   .res 1
cat:    .res 1
left:   .res 1
count:  .res 1
slot:   .res 1
tv:     .res 1          ; the first thing at or past the eye's slice
tvs:    .res 2          ; ...which was this
tvend:  .res 1          ; the eye is past the last of them
; a picture's cells that are on the screen, a row after a row
tcx:    .res 16
tct:    .res 16
trn:    .res 4          ; ...and how many each row has
trb:    .res 4          ; a row's first band
tr3:    .res 4          ; ...and whether it has lines in a third
trf:    .res 4          ; what it puts in its first (shared with the row over it: what it has more than that one)

        .segment "RACE6"
; the other cars, as the server lists them: the kind of picture (its
; palette's first ink, or its third) and the palette
tcark:  .byte   K_CARA, K_CARB, K_CARA, K_CARB
tcara:  .byte   1, 1, 2, 2
tcarp:  .byte   21, 23, 25, 27          ; ...and where its livery is in the palettes
; a thing's kind (a sign, a tree, a post, a grandstand, an arrow, the
; gantry): its class's table of widths, its picture
tclass: .byte   1, 2, 3, $FF, 4, $FF, $FF, $FF
tkind:  .byte   K_SIGN, K_TREE, K_POST, 0, K_ARROW, 0, 0, 0
wr_lo:  .byte   <wrow, <(wrow + VIEW_N), <(wrow + 2 * VIEW_N), <(wrow + 3 * VIEW_N), <(wrow + 4 * VIEW_N)
wr_hi:  .byte   >wrow, >(wrow + VIEW_N), >(wrow + 2 * VIEW_N), >(wrow + 3 * VIEW_N), >(wrow + 4 * VIEW_N)
so_lo:  .byte   <soff, <(soff + VIEW_N), <(soff + 2 * VIEW_N), <(soff + 3 * VIEW_N)
so_hi:  .byte   >soff, >(soff + VIEW_N), >(soff + 2 * VIEW_N), >(soff + 3 * VIEW_N)

; void spr_reset(void): nothing is in sight, and the things are to be found
; again
_ovl_spr_reset:
        lda     #$FF
        sta     tvs
        sta     tvs+1
        sta     turn
        sta     own_in
        sta     own_in+1
        lda     #0
        sta     tv
        sta     tvend
        sta     s_cars
        sta     s_things
        ; The player's car is the same sprites every frame, for a pose: each
        ; pose's are made here once, in the table being made (the display is
        ; off), and kept.
        ldx     #2
@pose:  stx     slot
        lda     #0
        sta     on
        ldy     #BANDS - 1
@b:     sta     bands,y
        dey
        bpl     @b
        lda     ownpid,x
        sta     cpid
        lda     ownat,x
        sta     oat
        lda     #OWN_X
        sta     cx
        lda     #0
        sta     cx+1
        lda     #OWN_FOOT
        jsr     picture
        ldx     slot
        ldy     on
        tya
        sta     own_on,x
        clc
        adc     toff,x
        tax
@keep:  cpy     #0
        beq     @kept
        dey
        dex
        lda     (ptr1),y
        sta     own_t,x
        jmp     @keep
@kept:  ldx     slot
        ldy     boff,x
        ldx     #0
@kb:    lda     bands + OWN_B0,x
        sta     own_b,y
        iny
        inx
        cpx     #OWN_BN
        bne     @kb
        ldx     slot
        dex
        bpl     @pose
        lda     #$F8            ; both tables: every sprite off the screen
        ldx     #0
@clr:   sta     OAM_A,x
        sta     OAM_A + $100,x
        inx
        inx
        inx
        inx
        bne     @clr
        stx     last
        stx     last+1
        rts
ownpid: .byte   OWN_PID, OWN_PID + 1, OWN_PID + 1
ownat:  .byte   0, 0, FLIP
toff:   .byte   0, OWN_MOST, 2 * OWN_MOST
boff:   .byte   0, OWN_BN, 2 * OWN_BN

; void spr_frame(void): a frame's part of the sprites, in two. First, if
; the loop has done the sums of a set (disp_go said which: set_place), that
; set's sprites, into the table that is not on the screen: what was found
; in sight for it, where the set's slides say the road is; and the set is
; handed to the blank. Then what is in sight now is looked for: it is for
; the set the program has just made.
_ovl_spr_frame:
        lda     _set_place
        cmp     #$FF
        beq     _ovl_spr_look
        jsr     place_all
        jsr     _disp_pub
        ; (on into the look)

; void spr_look(void): what is in sight now, on alternate frames the cars
; and the things (it is long, and may be a frame old without harm); and
; how the player's car is steered.
_ovl_spr_look:
        ; the player's car: straight, or steered (left: turned over)
        ldx     #0
        lda     _car_wheel
        bmi     @neg
        cmp     #9
        bcc     @own
        inx
        bne     @own
@neg:   cmp     #<(-8)
        bcs     @own
        ldx     #2
@own:   stx     pose
        ; the others' liveries: two to a palette
        ldx     _o_n
        beq     @look
        cpx     #NES_CARS + 1
        bcc     @liv
        ldx     #NES_CARS
@liv:   dex
        ldy     _o_seat,x
        lda     _tlivery,y
        ldy     tcarp,x
        cmp     _pal,y
        beq     @same
        sta     _pal,y
        inc     _pal_new
@same:  txa
        bne     @liv
@look:  lda     turn
        eor     #1
        sta     turn
        bmi     @both           ; (nothing has been looked for yet)
        bne     @th
        jmp     cars
@both:  and     #1
        sta     turn
        jsr     cars
@th:    jmp     things

; The sprites of set set_place, from what was found in sight.
place_all:
        lda     #0
        .repeat BANDS, i
        sta     bands + i
        .endrepeat
        ; The player's car: its sprites are the table's first, and are there
        ; already unless the pose has changed since this table was made.
        ldx     pose
        lda     _oam_made
        and     #1
        tay
        txa
        cmp     own_in,y
        beq     @there
        sta     own_in,y
        stx     slot
        lda     _oam_made
        sta     ptr1+1
        lda     #0
        sta     ptr1
        ldy     own_on,x
        clc
        tya
        adc     toff,x
        tax
@copy:  cpy     #0
        beq     @copied
        dey
        dex
        lda     own_t,x
        sta     (ptr1),y
        jmp     @copy
@copied:
        ldx     slot
@there: lda     own_on,x
        sta     on
        ldy     boff,x
        .repeat OWN_BN, i
        lda     own_b + i,y
        sta     bands + OWN_B0 + i
        .endrepeat
        ldx     #0
@pc:    cpx     s_cars
        bcs     @pt
        jsr     shown
        inx
        bne     @pc
@pt:    ldx     #S_CARS
@ptl:   txa
        sec
        sbc     #S_CARS
        cmp     s_things
        bcs     @hide
        jsr     shown
        inx
        bne     @ptl
        ; the table's sprites that were shown when it was last made, and are
        ; not now: off the screen
@hide:  sec
        lda     _oam_made
        sbc     #>OAM_A
        tax
        lda     _oam_made
        sta     ptr1+1
        lda     #0
        sta     ptr1
        lda     last,x
        sta     tmp1
        ldy     on
        lda     #$F8
@off:   cpy     tmp1
        bcs     @done
        sta     (ptr1),y
        iny
        iny
        iny
        iny
        bne     @off
@done:  lda     on
        sta     last,x
        lsr     a
        lsr     a
        sta     nspr
        rts

; List entry X of what is in sight, where the road has it now: its
; picture, if it has room. X is kept.
shown:  stx     count
        sec                     ; the row's place in the set's tables: the top row is first
        lda     #VIEW_N - 1
        sbc     s_row,x
        clc
        adc     _set_place
        tay
        lda     t_nt,y          ; the slide's high byte: 0, or the table beside's -1
        bmi     @none           ; (neither: the row is all ground)
        beq     @high
        lda     #$FF
@high:  sta     cx+1
        sec                     ; the row's middle is 128 less its slide
        lda     #128
        sbc     t_xs,y
        sta     cx
        lda     #0
        sbc     cx+1
        sta     cx+1
        ldy     s_row,x
        clc
        lda     cx
        adc     s_offl,x
        sta     cx
        lda     cx+1
        adc     s_offh,x
        sta     cx+1
        lda     s_pid,x
        sta     cpid
        lda     s_at,x
        sta     oat
        tya                     ; its foot: the row's second line
        asl     a
        eor     #$FF
        sec
        adc     #NES_ROAD + 2 * VIEW_N - 1
        jsr     picture
        ldx     count
@none:  rts

; Picture cpid, its left edge at cx (which may be off the screen), its
; foot's line A, with attributes oat: its sprites, if there is room for all
; of those that are on the screen.
picture:
        ldx     cpid
        ldy     pnrow,x
        bne     @some
        rts
@some:  sty     tmp3            ; its rows
        sec                     ; the first row's top line: sixteen a row up from the line after the foot
        adc     #0              ; (the carry is set: foot + 1)
        sta     oy
        tya
        asl     a
        asl     a
        asl     a
        asl     a
        sta     tmp1
        sec
        lda     oy
        sbc     tmp1
        sta     oy
        lda     prow,x
        sta     tmp4            ; the row of cells
        lda     pw,x
        sta     cwi
        lda     #0
        sta     cn
        sta     tmp2            ; which row
        sta     fast
        ; All of it on the screen, and room either side for a turned cell
        ; to begin before it or a cell to be wider than it: every cell is
        ; shown, and none is looked at here.
        lda     cx+1
        bne     @row
        lda     cx
        cmp     #8
        bcc     @row
        cmp     #225
        bcs     @row
        inc     fast
        ldx     #0
        ldy     tmp4
        clc
@all:   lda     rn,y
        sta     trn,x
        adc     cn
        sta     cn
        iny
        inx
        cpx     tmp3
        bne     @all
        jmp     @counted
        ; the cells that are on the screen, a row at a time
@row:   ldy     tmp4
        lda     rn,y
        sta     tmp1            ; cells to look at
        ldx     rfirst,y
        ldy     tmp2
        lda     #0
        sta     trn,y
        lda     tmp1
        beq     @nextrow
@cell:  lda     cdx,x           ; its place across: as it is, or from the right edge
        bit     oat
        bvc     @at
        eor     #$FF
        sec
        adc     cwi
        sec
        sbc     #8
@at:    clc                     ; (signed: a turned cell of a picture not a sprite's multiple wide may begin before it)
        bpl     @pos
        adc     cx
        tay
        lda     cx+1
        adc     #$FF
        jmp     @hi
@pos:   adc     cx
        tay
        lda     cx+1
        adc     #0
@hi:    bne     @out            ; off the screen, either way
        tya
        ldy     cn
        sta     tcx,y
        lda     ctile,x
        sta     tct,y
        inc     cn
        ldy     tmp2
        lda     trn,y
        clc
        adc     #1
        sta     trn,y
@out:   inx
        dec     tmp1
        bne     @cell
@nextrow:
        inc     tmp4
        inc     tmp2
        lda     tmp2
        cmp     tmp3
        bne     @row
@counted:
        lda     cn
        bne     @any
        rts
@any:   asl     a               ; room in the table? (63 sprites: a byte counts their bytes)
        asl     a
        clc
        adc     on
        bcs     @full
        cmp     #4 * 63 + 1
        bcc     @fits
@full:  rts
@fits:  ; the bands: each row's sprites are in the two its sixteen lines
        ; begin in, and a third if they do not begin on a band's first line
        ldx     #0
        lda     oy
        sta     tmp1
@band:  lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        sta     trb,x
        tay
        lda     tmp1
        and     #7
        sta     tr3,x
        ; (two rows of one picture that share a band are never on one line:
        ; the band has the more of the two, not both)
        beq     @whole
        cpx     #0
        beq     @whole
        sec
        lda     trn,x
        sbc     trn-1,x
        bcs     @first
        lda     #0
        beq     @first          ; (always)
@whole: lda     trn,x
@first: sta     trf,x
        clc
        adc     bands,y
        sta     bands,y
        clc
        lda     bands+1,y
        adc     trn,x
        sta     bands+1,y
        lda     tr3,x
        beq     @two
        clc
        lda     bands+2,y
        adc     trn,x
        sta     bands+2,y
@two:   clc
        lda     tmp1
        adc     #16
        sta     tmp1
        inx
        cpx     tmp3
        bne     @band
        ; more than eight in any of them: it is taken out again
        ldx     #0
@chk:   ldy     trb,x
        lda     bands,y
        cmp     #ON_LINE + 1
        bcs     @undo
        lda     bands+1,y
        cmp     #ON_LINE + 1
        bcs     @undo
        lda     bands+2,y       ; (a band it has no lines in was in order before)
        cmp     #ON_LINE + 1
        bcs     @undo
        inx
        cpx     tmp3
        bne     @chk
        beq     @go
@undo:  ldx     #0
@un:    ldy     trb,x
        sec
        lda     bands,y
        sbc     trf,x
        sta     bands,y
        sec
        lda     bands+1,y
        sbc     trn,x
        sta     bands+1,y
        lda     tr3,x
        beq     @u2
        sec
        lda     bands+2,y
        sbc     trn,x
        sta     bands+2,y
@u2:    inx
        cpx     tmp3
        bne     @un
        rts
        ; into the table: a line up (a sprite shows from the line after its own), its sprite, its attributes, across
@go:    lda     _oam_made
        sta     ptr1+1
        lda     #0
        sta     ptr1
        sta     tmp2            ; the row
        ldy     on
        lda     fast
        beq     @staged
        ; every cell, straight from the picture's table (tmp4 is its row of
        ; cells still); turned over, a cell is as far from the right edge
        sec
        lda     cx
        sbc     #8
        clc
        adc     cwi
        sta     ptr2+1
@frow:  ldx     tmp2
        lda     trn,x
        beq     @fnext
        sta     tmp1
        sec
        lda     oy
        sbc     #1
        sta     ptr2
        ldx     tmp4
        lda     rfirst,x
        tax
        bit     oat
        bvs     @turned
        clc
@fc:    lda     ptr2
        sta     (ptr1),y
        iny
        lda     ctile,x
        sta     (ptr1),y
        iny
        lda     oat
        sta     (ptr1),y
        iny
        lda     cdx,x
        adc     cx              ; (no carry: the picture is all on the screen)
        sta     (ptr1),y
        iny
        inx
        dec     tmp1
        bne     @fc
        beq     @fnext          ; (always)
@turned:
        sec
@tc:    lda     ptr2
        sta     (ptr1),y
        iny
        lda     ctile,x
        sta     (ptr1),y
        iny
        lda     oat
        sta     (ptr1),y
        iny
        lda     ptr2+1
        sbc     cdx,x           ; (no borrow)
        sta     (ptr1),y
        iny
        inx
        dec     tmp1
        bne     @tc
@fnext: clc
        lda     oy
        adc     #16
        sta     oy
        inc     tmp4
        inc     tmp2
        lda     tmp2
        cmp     tmp3
        bne     @frow
        sty     on
        rts
@staged:
        tax                     ; the cell
@orow:  stx     tmp4
        ldx     tmp2
        lda     trn,x
        sta     tmp1
        ldx     tmp4
        lda     tmp1
        beq     @onext
@ocell: sec
        lda     oy
        sbc     #1
        sta     (ptr1),y
        iny
        lda     tct,x
        sta     (ptr1),y
        iny
        lda     oat
        sta     (ptr1),y
        iny
        lda     tcx,x
        sta     (ptr1),y
        iny
        inx
        dec     tmp1
        bne     @ocell
@onext: clc
        lda     oy
        adc     #16
        sta     oy
        inc     tmp2
        lda     tmp2
        cmp     tmp3
        bne     @orow
        sty     on
        rts

; ---- the other cars -------------------------------------------------------------
; Each of the nearest four: how far in front of the eye, and if it is in
; sight, a place in the list.
cars:   lda     #0
        sta     s_cars
        sta     count
        beq     @car            ; (always)
@next:  inc     count
@car:   ldx     count
        cpx     _o_n
        bcs     @x
        cpx     #NES_CARS
        bcc     @one
@x:     rts
@one:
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
        lda     tcark,x
        sta     cpid
        lda     tcara,x
        sta     cat
        lda     #<Z_FAR
        sta     tmp3
        lda     #>Z_FAR
        sta     tmp4
        jsr     place
        bcc     @next
        lda     #0
        sta     lbase
        lda     s_cars
        sta     lcount
        jsr     keep
        inc     s_cars
        jmp     @next

; What was just placed is in sight (ck, cwi, cx; cpid its kind, cat its
; attributes): into its list, which begins at `lbase` and has `lcount`
; already; the list is kept the nearest first, and of two on a row the
; one found first.
keep:   clc
        lda     lbase
        adc     lcount
        tax
@up:    cpx     lbase           ; the farther ones move up one
        beq     @here
        lda     ck
        cmp     s_row - 1,x
        bcs     @here
        lda     s_row - 1,x
        sta     s_row,x
        lda     s_pid - 1,x
        sta     s_pid,x
        lda     s_at - 1,x
        sta     s_at,x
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
        lda     cat
        sta     s_at,x
        inc     lcount
        rts

; ---- the things beside the road ---------------------------------------------------
; From the first at or past the eye's slice, in the order of their slices,
; round the lap's end: SPR_LOOK of them at the most.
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
        lda     tkind,x
        sta     cpid
        lda     #3              ; the things' palette
        cpx     #4              ; an arrow that points left: turned over
        bne     @kind
        bit     tmp4
        bvc     @kind
        lda     #3 | FLIP
@kind:  sta     cat
        lda     #<Z_THINGS
        sta     tmp3
        lda     #>Z_THINGS
        sta     tmp4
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
; cdz: how far off (no farther than tmp4, tmp3). cbase: its class. csel:
; which of soff's four parts it stands by ($FF: a car, clat across). The
; carry is set if it is in sight: then ck is its row, cwi its width, and cx
; how far from the road's middle on that row its left edge is.
place:  lda     cdz             ; in sight?
        cmp     #<Z_NEAR
        lda     cdz+1
        sbc     #>Z_NEAR
        bcc     @no
        lda     tmp3
        cmp     cdz
        lda     tmp4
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
        ldy     cbase
        lda     wr_lo,y
        sta     ptr1
        lda     wr_hi,y
        sta     ptr1+1
        txa
        tay
        lda     (ptr1),y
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
        lda     so_lo,y
        sta     ptr1
        lda     so_hi,y
        sta     ptr1+1
        tya
        lsr     a
        ldy     ck
        lda     (ptr1),y
        bcs     @sub
@add:   sta     cx              ; (cx was nothing)
        jmp     @half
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
        lda     #0
        sta     tmp4            ; (the half width is to 115 here: the 64th may pass a byte)
        lda     clat
        bmi     @neg
        lda     tmp3
        asl     a
        rol     tmp2
        rol     tmp4
        asl     a
        rol     tmp2
        rol     tmp4
        lda     tmp2
        sta     cx
        lda     tmp4
        sta     cx+1
        jmp     @half
@neg:   clc                     ; rounded down, so up in size
        lda     tmp3
        adc     #63
        sta     tmp3
        bcc     @n1
        inc     tmp2
@n1:    lda     tmp3
        asl     a
        rol     tmp2
        rol     tmp4
        asl     a
        rol     tmp2
        rol     tmp4
        sec
        lda     #0
        sbc     tmp2
        sta     cx
        lda     #0
        sbc     tmp4
        sta     cx+1
        ; less half its width
@half:  clc
        lda     cpid
        adc     cwi
        tay
        lda     pw,y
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
