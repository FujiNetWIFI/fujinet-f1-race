;
; road.asm -- the Master System's rows: what the program gives the loop
; that slides the road (disp.asm; server/internal/look/sms.go is what the
; picture is held to).
;
; As every client's: from the eye, x is the middle's place across and dx
; its lean a row, both in 256ths of a pixel; going up a row, x += dx and dx
; += the bend's of the slice the row is on. A row's line of the tile map
; has the road's middle at pixel 128, so the chip's slide is x's pixels
; less 128: what is kept is x + 128 - 32768 in 256ths, three bytes, whose
; middle byte is the slide and whose top byte says which way the road has
; gone off (0: right, $FF: left; more: all of it).
;
; The sums up the road are the loop's, in the cycles it has to spare, a
; frame on. The program's part is what the slices say: the bend of every
; row's slice (w_ddx, a word a row, which the loop's sums read), and the
; colours of every second line (into the set of rows being made, in the
; order the loop pops them). Both are made by runs: a table says which row
; is the first of each slice, or half slice, and a run's words are pushed.
; While they are pushed the stack pointer is in the table: an interrupt's
; own pushes land on words still to be written, or in the room under the
; table that is there for them.
;
; What a half slice says is kept in a ring of 256 of them, 128 slices: the
; eye's is at ring0, and the ring is filled as far in front of it as a row
; can be; as the eye goes on a slice, one more is filled.
;
        INCLUDE "race.inc"
        INCLUDE "z80car.inc"

        defc    OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice
        defc    RING_AHEAD = 110        ; slices from the eye's that the ring has
        defc    FAR_W = 87              ; rows from here up are a slice apart or more
        defc    FAR_E = 85              ; ...and from here a half slice
        defc    EV_NEAR = 43            ; the colours' events on the rows under FAR_E
        defc    ZONE_LINE = 64          ; the zone of the line across the road (times 8)

        ; the ring, and the zones' colours: a page each, at places of their own
        defc    s_ddx = $D800           ; a half slice's bend: what the lean gains a row,
        defc    s_ddxh = $D900          ; and its top byte
        defc    s_zone = $DA00          ; its zone, times 8
        defc    ztab = $DB00            ; a zone's eight bytes (smsgen: theme_zones)
        defc    _sets = $D800 - 4 * SET_SIZE    ; the four sets of rows (disp.asm): a set's stream begins on a multiple of 8

        PUBLIC  _road_pre, _road_w, _road_ev, _ev_init, _road_sums, _road_reset, _road_cuts, _cuts_reset, _shift_new, _cut_buf, set_of
        PUBLIC  _f_sl, _f_sh, _f_dx, _w_ddx, ztab, set_base, eyeslice, eyefrac, _sets
        EXTERN  _car_slice, _car_frac, _car_lat, _road_slices
        EXTERN  _set_made, _set_place, zinv, zrow, tddx, row_r8, bg_road, cut_groups
        PUBLIC  cut_code, ct_new
        EXTERN  cut_lo, cut_hi

        SECTION bss_user
eyeslice:   defs 2
eyefrac:    defs 1
lat:        defs 1
_f_sl:      defs 2              ; the slide at the eye: 256ths of a pixel, pixels,
_f_sh:      defs 1              ; and which way it has gone off
_f_dx:      defs 2              ; the lean a row there
ring0:      defs 1              ; the eye's slice's place in the ring
rfill:      defs 1              ; slices of the ring that are filled, from the eye's
rslice:     defs 2              ; the slice ring0 is
rnext:      defs 2              ; the next slice to fill
hb:         defs 2              ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:        defs 2
_shift_new: defs 1              ; how far the sky is slid in the set being made
fill_sp:    defs 2
ev_n:       defs 1
ev_fix:     defs 4 * 4          ; a set's two events whose colours go elsewhere (0: none)
ev_fixat:   defs 2
line_seen:  defs 1              ; the line across the road is in sight:
line_n:     defs 1              ; on so many of the colours' events,
line_hi:    defs 2              ; the nearest of them from here down
st_end:     defs 2
cut_code:   defs GROUPS             ; columns of the road's own that are ground now in each row of tiles: so many from its right end, or ($80 more) from its left (cuts.asm)
cut_at:     defs 2
cut_g:      defs 1
cut_l:      defs 1              ; the group's road: its first column,
cut_h:      defs 1              ; and the one after its last
cut_new:    defs 2
cut_old:    defs 2
_cut_buf:   defs 2 * GROUPS * 5 + 2     ; what the blank is to write: where (0: the end), how many tiles, from where (0: ground)
            defs 32             ; (where an interrupt's pushes land)
_w_ddx:     defs 2 * ROAD_N     ; a row's bend: what the lean gains on it

        SECTION code_user

; void road_reset(void): a new circuit
_road_reset:
        ld      hl,0
        ld      (hb),hl
        ld      (hbs),hl
        xor     a
        ld      (rfill),a
        dec     hl
        ld      (rslice),hl     ; (the ring is empty, and its slice is none)
        ret

; void road_pre(void): the eye, the ring, and the sky where the heading has it
_road_pre:
        call    eye
        call    keep
        ; (on into the heading)

; the heading at the eye, and what it makes the sky's slide: hb is kept
; for the start of slice hbs, and walked on to the eye's
heading:
        ld      hl,(hbs)
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        jr      z,hd_here
        call    bendat
        ld      hl,hb+1
        add     a,(hl)          ; (256ths: a bend is the high byte)
        ld      (hl),a
        ld      hl,(hbs)
        inc     hl
        ld      de,(_road_slices)
        or      a
        sbc     hl,de
        add     hl,de
        jr      nz,hd_on
        ld      hl,0            ; round the lap: it starts again
        ld      (hb),hl
hd_on:  ld      (hbs),hl
        jr      heading
        ; head = hb + bend * the eye's fraction; the slide is head >> 6
hd_here:
        call    bendat
        ld      hl,(hb)
        or      a
        jr      z,hd_sum
        ld      b,a
        jp      p,hd_pos
        neg
hd_pos: ld      c,a
        ld      a,(eyefrac)
        ld      e,a
        ld      d,0
hd_mul: bit     7,b
        jr      nz,hd_sub
        add     hl,de
        jr      hd_nx
hd_sub: or      a
        sbc     hl,de
hd_nx:  dec     c
        jr      nz,hd_mul
hd_sum: add     hl,hl
        add     hl,hl
        ld      a,h
        ld      (_shift_new),a
        ret

; A = the bend of slice hbs, -7 to 7
bendat: ld      hl,(hbs)
        ld      bc,TRACK
        add     hl,bc
        ld      a,(hl)
        and     $0F
        sub     7
        ret

; the eye: OWN_UNITS behind the car, on its line across the road
eye:    ld      a,(_car_frac+1)
        sub     OWN_UNITS
        ld      (eyefrac),a
        ld      hl,(_car_slice)
        jr      nc,eye_in
        dec     hl
        bit     7,h
        jr      z,eye_in
        ld      de,(_road_slices)
        add     hl,de
eye_in: ld      (eyeslice),hl
        ld      a,(_car_lat+1)
        ld      (lat),a
        or      a
        jp      p,eye_abs
        neg
        ; p = |lat| * 477 (1 + 4 + 8 + 16 + 64 + 128 + 256); the lean is |lat| * 5
eye_abs:
        ld      l,a
        ld      h,0
        ld      c,a
        ld      b,h
        ld      d,h
        ld      e,l             ; the sum: 1
        add     hl,hl
        add     hl,hl           ; 4
        push    hl
        call    eye_more
        add     hl,hl           ; 8
        call    eye_more
        add     hl,hl           ; 16
        call    eye_more
        add     hl,hl
        add     hl,hl           ; 64
        call    eye_more
        add     hl,hl           ; 128
        call    eye_more
        ld      a,d             ; 256
        add     a,c
        ld      d,a
        pop     hl
        add     hl,bc           ; the lean
        ld      a,(lat)
        or      a
        jp      m,eye_left
        ; right of the middle: $80 - p; the lean as it is
        ld      (_f_dx),hl
        ld      hl,$0080
        or      a
        sbc     hl,de
        ld      (_f_sl),hl
        sbc     a,a
        ld      (_f_sh),a
        ret
        ; left: $80 + p; the lean the other way
eye_left:
        ex      de,hl
        ld      bc,$0080
        add     hl,bc
        ld      (_f_sl),hl
        xor     a
        ld      (_f_sh),a
        ld      h,a
        ld      l,a
        sbc     hl,de
        ld      (_f_dx),hl
        ret
eye_more:
        ex      de,hl
        add     hl,de
        ex      de,hl
        ret

; ---- the ring ------------------------------------------------------------------
; The ring is where the eye is: on as many slices as the eye has gone (if
; that is more than the ring has, or the eye has gone back, it is begun
; again), then filled to RING_AHEAD.
keep:   ld      hl,(rslice)
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        jr      z,kp_fill
        ld      a,(rfill)
        or      a
        jr      z,kp_again
        dec     a
        ld      (rfill),a
        ld      a,(ring0)
        add     a,2
        ld      (ring0),a
        ld      hl,(rslice)
        inc     hl
        ld      de,(_road_slices)
        or      a
        sbc     hl,de
        add     hl,de
        jr      nz,kp_lap
        ld      hl,0
kp_lap: ld      (rslice),hl
        jr      keep
kp_again:
        ld      hl,(eyeslice)
        ld      (rslice),hl
        ld      (rnext),hl
kp_fill:
        ld      a,(rfill)
        cp      RING_AHEAD
        ret     nc
        call    slice
        jr      kp_fill

; Slice rnext into the ring, after those it has: its two halves. A zone is
; the slice's two low bits doubled, and the half; 8 is the lap's first
; half slice, the line.
slice:  ld      a,(rfill)
        add     a,a
        ld      hl,ring0
        add     a,(hl)
        ld      e,a
        ld      hl,(rnext)
        ld      bc,TRACK
        add     hl,bc
        ld      a,(hl)
        and     $0F
        add     a,a
        ld      c,a
        ld      b,0
        ld      hl,tddx
        add     hl,bc
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        ld      d,s_ddx / 256
        ld      a,c
        ld      (de),a
        inc     e
        ld      (de),a
        dec     e
        inc     d
        ld      a,b
        ld      (de),a
        inc     e
        ld      (de),a
        dec     e
        inc     d
        ld      hl,(rnext)
        ld      a,l
        and     3
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        ld      c,a
        ld      a,h
        or      l
        ld      a,c
        jr      nz,sl_no
        ld      a,ZONE_LINE
sl_no:  ld      (de),a
        inc     e
        ld      a,c
        add     a,8
        ld      (de),a
        ld      hl,rfill
        inc     (hl)
        ld      hl,(rnext)
        inc     hl
        ld      de,(_road_slices)
        or      a
        sbc     hl,de
        add     hl,de
        jr      nz,sl_lap
        ld      hl,0
sl_lap: ld      (rnext),hl
        ret

; HL = the set being made
set_base:
        ld      a,(_set_made)
set_of: add     a,a
        ld      e,a
        ld      d,0
        ld      hl,set_tab
        add     hl,de
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ret
set_tab:
        defw    _sets, _sets + SET_SIZE, _sets + 2 * SET_SIZE, _sets + 3 * SET_SIZE

; void road_w(void): what the loop's sums want of the set being made
; (after road_pre), so before it is given to the loop: every row's bend,
; and the nearest row, which is where the eye is.
_road_w:
        push    ix
        ; ---- the bends: w_ddx, from the farthest row down ----
        ld      (fill_sp),sp
        ld      sp,_w_ddx + 2 * (ROAD_N - 1)
        ld      a,(eyefrac)
        ld      c,a
        ld      a,(ring0)
        ld      b,a
        ; rows 94 to FAR_W, one by one: (the eye's fraction + the row's
        ; distance) >> 8 slices on from the eye's
        INCLUDE "wfar.inc"
        ; the rest by runs: slice m on from the eye's begins on row
        ; zinv[256 m - 1 - the eye's fraction], and the eye's own on row 0
        ld      iyh,FAR_W
        ld      iyl,6
wf_run: ld      a,iyl
        or      a
        jr      z,wf_k
        ld      d,a
        ld      a,c
        cpl
        ld      e,a
        ld      hl,zinv - 256
        add     hl,de
        ld      a,(hl)
wf_k:   ld      e,a
        ld      a,iyh
        sub     e               ; rows in the run
        ld      iyh,e
        jr      z,wf_none
        neg
        ld      e,a
        ld      d,$FF
        ld      ix,wf_end
        add     ix,de
        ld      a,iyl
        add     a,a
        add     a,b
        ld      l,a
        ld      h,s_ddx / 256
        ld      e,(hl)
        inc     h
        ld      d,(hl)
        jp      (ix)
        defs    FAR_W, $D5      ; (push de)
wf_end:
wf_none:
        dec     iyl
        jp      p,wf_run

        ld      sp,(fill_sp)
        pop     ix
        ; the nearest row is where the eye is; and the line over the road
        ; has the sky's slide
        call    set_base
        ld      de,SET_ST
        add     hl,de
        ld      a,(_shift_new)
        neg
        ld      (hl),a
        ld      de,8 * SET_PAIRS
        add     hl,de
        ld      a,(_f_sl+1)
        ld      (hl),a
        ld      de,SET_PAGES - SET_ST - 8 * SET_PAIRS
        add     hl,de
        ld      a,(_f_sh)
        ld      (hl),a
        ret

; void road_ev(uint8_t set) (in L): the colours of every second line of a
; set, as the eye was when road_pre was last called: any time before the
; set is shown. They are four bytes of every eight of its stream (where
; the three go, and the three); the other four are the two lines' slides,
; which the loop's sums write when they will. From the nearest event up,
; a run for each half slice: a table says which row is its first.
_road_ev:
        ld      a,l
        push    af
        add     a,a
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,ev_fix
        add     hl,de
        ld      (ev_fixat),hl
        ld      b,2             ; the two events the line had otherwise, when this set was last filled
ev_un:  ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,d
        or      e
        jr      z,ev_un1
        ld      a,INK_G
        ld      (de),a
        dec     hl
        xor     a
        ld      (hl),a
        dec     hl
        ld      (hl),a
        inc     hl
        inc     hl
ev_un1: djnz    ev_un
        pop     af
        call    set_of
        ld      de,SET_ST + 8 * SET_PAIRS + 6
        add     hl,de
        ld      (st_end),hl
        xor     a
        ld      (line_seen),a
        ld      (line_n),a
        dec     hl              ; the nearest event's last byte
        exx
        ld      hl,zinv + 127
        ld      a,(eyefrac)
        ld      e,a
        ld      d,0
        or      a
        sbc     hl,de           ; the next half slice's first row, and 128 on each time
        ld      de,128
        ld      a,(ring0)
        ld      b,a
        ld      c,0             ; events done
ef_run: ld      a,(hl)
        add     hl,de
        cp      FAR_E
        jr      c,ef_in
        ld      a,FAR_E
ef_in:  or      a               ; events on the rows under row k: row 0's, and every odd row's
        jr      z,ef_cnt
        srl     a
        inc     a
ef_cnt: sub     c               ; ...so this half slice has so many
        jp      z,ef_next
        ld      (ev_n),a
        push    hl
        ld      l,a
        add     a,c
        ld      c,a
        ld      h,0
        add     hl,hl
        ld      d,h
        ld      e,l
        add     hl,hl
        add     hl,de           ; six bytes of stores an event
        ex      de,hl
        ld      hl,ef_end
        or      a
        sbc     hl,de
        ld      de,128
        ex      (sp),hl         ; (the way into the stores is on the stack)
        ld      a,b             ; the half slice's place in the ring
        exx
        push    hl
        ld      l,a
        ld      h,s_zone / 256
        ld      a,(hl)
        cp      ZONE_LINE
        jr      nz,ef_zone
        ld      hl,line_seen
        ld      a,(hl)
        or      a
        jr      nz,ef_ln
        inc     (hl)
        pop     hl
        push    hl
        inc     hl
        ld      (line_hi),hl
ef_ln:  ld      hl,line_n
        ld      a,(ev_n)
        add     a,(hl)
        ld      (hl),a
        ld      a,ZONE_LINE
ef_zone:
        ld      l,a
        ld      h,ztab / 256
        inc     l
        ld      d,(hl)          ; the three colours (they go where the ground's is)
        inc     l
        ld      e,(hl)
        inc     l
        ld      a,(hl)
        pop     hl
        ld      bc,-6
        ret                     ; (into the stores)
        ; (An event's eight bytes are in one page: the sets are where they
        ; are for that. Where its colours go is written once, ev_init, and
        ; again after the line has had it otherwise.)
        REPT    EV_NEAR
        ld      (hl),a
        dec     l
        ld      (hl),e
        dec     l
        ld      (hl),d
        add     hl,bc
        ENDR
ef_end: exx
ef_next:
        inc     b
        ld      a,c
        cp      EV_NEAR
        jp      c,ef_run
        exx
        ; (The far six, rows FAR_E to 95, are plain, and written once: ev_init.)

        ; The line across the road: its farthest event changes the road's
        ; own colour, so it writes the kerb, the dash and the road (the
        ; zone's other four bytes); and so does the event after its
        ; nearest, which puts the grey back: its own kerb and dash, a place
        ; on.
        ld      a,(line_seen)
        or      a
        ret     z
        ld      hl,(line_hi)
        ld      de,(st_end)
        or      a
        sbc     hl,de
        add     hl,de
        jr      z,rr_far        ; (the nearest event of all: none after it)
        inc     hl
        inc     hl
        inc     hl
        inc     hl              ; the event after: where its colours go
        ld      (hl),INK_G + 1
        ex      de,hl
        ld      hl,(ev_fixat)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        ex      de,hl
        inc     hl
        inc     hl
        ld      a,(hl)          ; its kerb,
        dec     hl
        ld      (hl),a
        inc     hl
        inc     hl
        ld      a,(hl)          ; its dash,
        dec     hl
        ld      (hl),a
        inc     hl
        ld      a,(ztab + 7)    ; the road's grey
        ld      (hl),a
rr_far: ld      a,(line_n)
        add     a,a
        add     a,a
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,(line_hi)
        or      a
        sbc     hl,de
        inc     hl
        inc     hl
        inc     hl
        inc     hl              ; the farthest: 8 n - 2 under, then its third byte
        ex      de,hl
        ld      hl,(ev_fixat)
        inc     hl
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
        ld      hl,ztab + ZONE_LINE + 4
        ld      bc,4
        ldir
        ret

; void ev_init(void): a race's first frame: every event of every set sends
; its colours where the ground's is
_ev_init:
        ld      hl,ev_fix
        ld      b,16
ei_1:   ld      (hl),0
        inc     hl
        djnz    ei_1
        ld      hl,_sets + SET_ST + 2
        ld      c,4
ei_2:   ld      b,SET_PAIRS + 1
        ld      de,8
ei_3:   ld      (hl),INK_G
        add     hl,de
        djnz    ei_3
        ld      de,SET_SIZE - 8 * (SET_PAIRS + 1)
        add     hl,de
        dec     c
        jr      nz,ei_2
        ; and the far six of each are the plain zone's colours for the race
        ; (the first ground, a red kerb, no dash: zone 2)
        ld      hl,_sets + SET_ST + 3
        ld      c,4
ei_4:   ld      b,(ROAD_N - FAR_E + 1) / 2
ei_5:   ld      a,(ztab + 17)
        ld      (hl),a
        inc     hl
        ld      a,(ztab + 18)
        ld      (hl),a
        inc     hl
        ld      a,(ztab + 19)
        ld      (hl),a
        ld      de,6
        add     hl,de
        djnz    ei_5
        ld      de,SET_SIZE - 8 * ((ROAD_N - FAR_E + 1) / 2)
        add     hl,de
        dec     c
        jr      nz,ei_4
        ret

; void road_sums(void): the loop's sums for the set being made, here and
; now: a race's first frame, with the display off.
_road_sums:
        push    ix
        call    set_base
        push    hl
        pop     iy              ; the set
        ld      bc,SET_PAGES + 1
        add     hl,bc
        push    hl              ; row 1's page
        ld      ix,(_f_sl)
        ld      a,(_f_sh)
        ld      b,a
        ld      de,(_f_dx)
        ld      a,d
        rla
        sbc     a,a
        ld      c,a
        exx
        pop     de              ; the pages
        ld      hl,row_r8 + 2   ; where row 1's slide goes
        ld      bc,_w_ddx
        exx
        ld      a,ROAD_N - 1
rs_row: push    af
        add     ix,de
        ld      a,b
        adc     a,c
        ld      b,a
        exx
        ld      (de),a
        inc     de
        push    de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        push    hl
        push    iy
        pop     hl
        add     hl,de
        ld      a,ixh
        ld      (hl),a
        ld      a,(bc)
        ld      e,a
        inc     bc
        ld      a,(bc)
        ld      d,a
        inc     bc
        pop     hl
        push    de
        exx
        pop     hl              ; the row's bend
        add     hl,de
        ex      de,hl
        ld      a,d
        rla
        sbc     a,a
        ld      c,a
        exx
        pop     de
        exx
        pop     af
        dec     a
        jr      nz,rs_row
        pop     ix
        ret

; ---- the tiles that come round -----------------------------------------------
; void cuts_reset(void): the maps are as they were loaded: nothing is cut
_cuts_reset:
        ld      hl,cut_code
        ld      de,cut_code + 1
        ld      bc,GROUPS - 1
        ld      (hl),0
        ldir
        ld      hl,0
        ld      (_cut_buf),hl
        ret

; void road_cuts(void): for the set whose sums are done (set_place): the
; columns of tiles to be ground in each row of tiles' eight lines, from its
; first and last lines' slides, and what the blank must write to make the
; maps so (cut_buf). A line slid right (its top byte 0) would cut slide/8
; columns from the right; slid left ($FF), 32 less that from the left; gone
; altogether, all 32 that way. If either line is slid left, the group has
; the larger of such lines' from the left; if neither, the smaller of the
; two from the right.
_road_cuts:
        push    ix
        ld      a,(_set_place)
        call    set_of
        push    hl
        ld      de,SET_ST
        add     hl,de
        push    hl
        pop     ix              ; the group's slides: +6 its first line's, +16 its last's
        pop     hl
        ld      de,SET_PAGES + ROAD_N - 1
        add     hl,de
        push    hl
        pop     iy              ; its rows' top bytes: +0 and -3
        ld      hl,_cut_buf
        ld      (cut_at),hl
        ; The lesser of a group's two lines' slides (sixteen bits, signed)
        ; is the one that says: a line slid further left cuts more from the
        ; left, one slid less far right fewer from the right. (smsgen
        ; writes the 24 groups' code, each with its own places: cuts.asm.)
        call    cut_groups
        ld      hl,(cut_at)
        ld      (hl),0
        inc     hl
        ld      (hl),0
        pop     ix
        ret

; group C has another cut than it had: A the new, (HL) the old
ct_new: ld      e,a             ; the new, the old: each as so many from the left, so many from the right
        ld      a,c
        ld      (cut_g),a
        push    hl              ; the road's columns in this row of tiles: from cut_l to cut_h
        ld      b,0
        ld      hl,cut_lo
        add     hl,bc
        ld      a,(hl)
        ld      (cut_l),a
        ld      hl,cut_hi
        add     hl,bc
        ld      a,(hl)
        ld      (cut_h),a
        pop     hl
        ; The usual: both from the right, or both from the left: a column
        ; or two more, or fewer.
        ld      a,(hl)
        xor     e
        jp      m,ct_both
        ld      a,(hl)
        ld      (hl),e
        bit     7,e
        jr      nz,ct_fl
        sub     e               ; from the right: old less new
        jr      c,ct_frg
        ld      d,a             ; fewer: so many come back, from the road's last column less the old
        add     a,e
        ld      e,d
        ld      d,a
        ld      a,(cut_h)
        sub     d
        scf
        jp      ct_emit
ct_frg: neg                     ; more: ground from the road's last column less the new
        ld      d,a
        ld      a,(cut_h)
        sub     e
        ld      e,d
        or      a
        jp      ct_emit
ct_fl:  res     7,e             ; from the left
        and     $7F
        sub     e               ; old less new
        jr      c,ct_flg
        ld      d,a             ; fewer: they come back, from the new count's column
        ld      a,(cut_l)
        add     a,e
        ld      e,d
        scf
        jp      ct_emit
ct_flg: neg                     ; more: ground from the old count's column
        ld      d,a
        ld      a,e
        sub     d
        ld      e,d
        ld      hl,cut_l
        add     a,(hl)
        or      a
        jp      ct_emit
ct_both:
        ld      a,(hl)
        ld      (hl),e
        call    ct_lr
        ld      (cut_old),hl
        ld      a,e
        call    ct_lr
        ld      (cut_new),hl
        ex      de,hl           ; (D the left's, E the right's)
        ; first what comes back: on the left, the columns from the new count to the old
        ld      a,(cut_old+1)
        sub     d
        jr      c,ct_2
        jr      z,ct_2
        ld      e,a
        ld      a,(cut_l)
        add     a,d
        scf
        call    ct_emit
        ; on the right, from the road's last less the old to its last less the new
ct_2:   ld      de,(cut_new)
        ld      a,(cut_old)
        ld      b,a
        sub     e
        jr      c,ct_3
        jr      z,ct_3
        ld      e,a
        ld      a,(cut_h)
        sub     b
        scf
        call    ct_emit
        ; then what is ground now: on the left, from the old count to the new
ct_3:   ld      de,(cut_new)
        ld      a,(cut_old+1)
        ld      b,a
        ld      a,d
        sub     b
        jr      c,ct_4
        jr      z,ct_4
        ld      e,a
        ld      a,(cut_l)
        add     a,b
        or      a
        call    ct_emit
        ; on the right, from the road's last less the new to its last less the old
ct_4:   ld      de,(cut_new)
        ld      a,(cut_old)
        ld      b,a
        ld      a,e
        sub     b
        jr      c,ct_5
        jr      z,ct_5
        ld      b,a
        ld      a,(cut_h)
        sub     e
        ld      e,b
        or      a
        jp      ct_emit
ct_5:   ret
; a cut as H from the left, L from the right
ct_lr:  ld      h,0
        ld      l,a
        bit     7,a
        ret     z
        and     $7F
        ld      h,a
        ld      l,0
        ret

; One of the blank's jobs: E tiles from column A of group cut_g's row, what
; the road has there (the carry set) or ground.
ct_emit:
        push    af
        add     a,a
        ld      c,a             ; two bytes a column
        ld      a,(cut_g)
        ld      l,a
        ld      h,0
        add     hl,hl
        ld      a,e
        ld      de,ct_rows
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)          ; where the group's row is in the chip's memory
        ld      b,a
        ld      a,e
        add     a,c
        ld      e,a             ; (a row does not cross a page's end: 64 bytes from a multiple of 64)
        ld      hl,(cut_at)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      (hl),b
        inc     hl
        pop     af
        jr      c,ct_back
        ld      (hl),0
        inc     hl
        ld      (hl),0
        jr      ct_done
ct_back:
        push    hl
        ld      a,(cut_g)       ; the row of tiles: 64 bytes of bg_road each
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      b,0
        add     hl,bc
        ld      bc,bg_road
        add     hl,bc
        ex      de,hl
        pop     hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
ct_done:
        inc     hl
        ld      (cut_at),hl
        ret
; a group's row of tiles in the map
ct_rows:
        defw    VR_MAPA + $4000 + 12 * 64, VR_MAPA + $4000 + 13 * 64, VR_MAPA + $4000 + 14 * 64, VR_MAPA + $4000 + 15 * 64
        defw    VR_MAPA + $4000 + 16 * 64, VR_MAPA + $4000 + 17 * 64, VR_MAPA + $4000 + 18 * 64, VR_MAPA + $4000 + 19 * 64
        defw    VR_MAPA + $4000 + 20 * 64, VR_MAPA + $4000 + 21 * 64, VR_MAPA + $4000 + 22 * 64, VR_MAPA + $4000 + 23 * 64
