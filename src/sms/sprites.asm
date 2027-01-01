;
; sprites.asm -- the Master System's sprites: the player's car, the other
; cars and the things beside the road, 8 by 16 (server/internal/look/
; sms.go: SmsSprites is what this has to make).
;
; In two parts, a frame apart, as the rows are: when a set of rows is made
; the program looks for what is in sight (spr_look: each thing's row, its
; width there and how far from the road's middle it stands, kept with the
; set); when the loop has done the set's sums and the road's place on
; every row is known, they are put there (spr_place), into one of two
; tables the blank copies to the chip.
;
; The chip shows eight sprites on a line: a picture goes in whole or not at
; all, and not if a band of eight lines it has lines in would have more
; than eight, or the table more than 64. The order is the model's: the
; player's car, the other cars from the nearest, the things from the
; nearest.
;
; The chip's sprites have one palette of sixteen and cannot be turned
; over. The player's car and the things have their tiles in the chip's
; memory all race. Another car's colours are its own, so its tiles are
; too: each of the four cars shown has an area of sixteen tiles, and when
; the width it needs changes, that width's tiles (the image has them four
; times, a slot's two colours in each) are loaded into a fifth area, two
; sprites a blank, while the car is shown at the width it had; then the
; areas change hands.
;
        INCLUDE "race.inc"

        defc    CARS = 4                ; the other cars shown: the nearest four
        defc    LOOK = 8                ; things looked at from the eye's slice on
        defc    LK_OBJ = 2              ; a set's list: the pose, how many; then six bytes each
        defc    LK_CR = LK_OBJ + 6 * (CARS + LOOK)      ; the four cars' two colours each
        defc    LK_SIZE = LK_CR + 2 * CARS
        defc    SAT_SIZE = 64 + 128 + 1 ; a table: the lines, the places and tiles, how many
        defc    FAR_W = 87

        PUBLIC  _spr_reset, _spr_look, _spr_place, _sat_made, sat_bufs, lk_sets, _liv_tab
        PUBLIC  job_state, job_area, job_cell, job_n, job_src, car_cr
        EXTERN  _set_place, set_of, row_r8, zinv, zrow
        EXTERN  sp_zfar, spr_cars, sp_ownsat, sp_recs, sp_own, sp_ptr, sp_wide, sp_w, sp_hw, sp_r98, sp_l98, sp_r124, sp_l124, car_at, car_cells
        EXTERN  _car_wheel, _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        EXTERN  _things, _thing_n, _road_slices, eyeslice, eyefrac

        SECTION bss_user
sat_bufs:   defs 2 * SAT_SIZE
_sat_made:  defs 1              ; which of the two is written next
lk_sets:    defs 3 * LK_SIZE
_liv_tab:   defs 16             ; the theme's liveries: a seat's two colours
lk_at:      defs 2              ; the list being written: its next place,
lk_n:       defs 1              ; and how many it has
lk_from:    defs 2
pl_set:     defs 2
pl_pages:   defs 2
pl_zmax:    defs 2
bands:      defs 28             ; sprites in each band of eight lines
satn:       defs 1
cdz:        defs 2
ccls:       defs 1
crow:       defs 1
cwi:        defs 1
cm:         defs 2
cslot:      defs 1
cxx:        defs 2
cfoot:      defs 1
ctile:      defs 1
ad_nr:      defs 1
ad_rec:     defs 2
ad_y0:      defs 1
ad_tot:     defs 1
ad_un:      defs 1
ad_log:     defs 2 * 9
left:       defs 1
tv:         defs 1              ; the first thing at or past the eye's slice,
tvs:        defs 2              ; when the eye's slice was this ($FFFF: not looked for)
tvi:        defs 1
th_p:       defs 2
slot_wi:    defs CARS           ; the width each car's area has ($FF: none)
slot_area:  defs CARS           ; which area is each car's,
spare:      defs 1              ; and the one that is no one's
want_wi:    defs CARS
seat_was:   defs CARS           ; the seats car_cr was made for
car_cr:     defs 2 * CARS       ; the four cars' two colours each
job_state:  defs 1              ; 0 none; 1 the blank is loading; 2 loaded; 3 the areas have changed hands
job_slot:   defs 1
job_wi:     defs 1
job_area:   defs 1
job_cell:   defs 1
job_n:      defs 1
job_src:    defs 2

        SECTION SPRB            ; (a bank of slot 2's: run.c has it in while these run)

; void spr_reset(void): a race's first frame: nothing loaded, nothing looked for
_spr_reset:
        ld      hl,slot_wi
        ld      b,CARS
sr_1:   ld      (hl),$FF
        inc     hl
        djnz    sr_1
        xor     a
sr_2:   ld      (hl),a          ; areas 0 to 3, and the spare is 4
        inc     hl
        inc     a
        cp      CARS + 1
        jr      c,sr_2
        ld      hl,want_wi
        ld      b,CARS
sr_3:   ld      (hl),$FF
        inc     hl
        djnz    sr_3
        ld      hl,$FFFF
        ld      (seat_was),hl
        ld      (seat_was+2),hl
        xor     a
        ld      (job_state),a
        ld      (_sat_made),a
        ld      (sat_bufs + SAT_SIZE - 1),a
        ld      (sat_bufs + 2 * SAT_SIZE - 1),a
        ld      hl,$FFFF
        ld      (tvs),hl
        ret

; IY = set A's list
lk_of:  ld      iy,lk_sets
        or      a
        ret     z
        ld      de,LK_SIZE
lo_1:   add     iy,de
        dec     a
        jr      nz,lo_1
        ret

; ---- what is in sight ----------------------------------------------------------
; void spr_look(uint8_t set) (in L): for the set being made, with the eye
; where road_pre has it: the player's car's pose, the other cars and the
; things, each with its row, its width there and how far right of the
; road's middle it stands.
_spr_look:
        push    ix
        ld      a,l
        call    lk_of
        ; the player's car: straight, or steered
        ld      c,0
        ld      a,(_car_wheel)
        or      a
        jp      m,lk_neg
        cp      9
        jr      c,lk_own
        inc     c
        jr      lk_own
lk_neg: cp      -8
        jr      nc,lk_own
        ld      c,2
lk_own: ld      (iy+0),c
        push    iy
        pop     hl
        inc     hl
        inc     hl
        ld      (lk_at),hl
        xor     a
        ld      (lk_n),a

        ; ---- the other cars: the nearest four, as the server lists them ----
        ld      hl,Z_FAR
        ld      (pl_zmax),hl
        xor     a
        ld      (ccls),a
        ld      ix,0            ; (which car: IXL)
lk_car: ld      a,(_o_n)
        cp      CARS
        jr      c,lk_c1
        ld      a,CARS
lk_c1:  ld      b,a
        ld      a,ixl
        cp      b
        jp      nc,lk_cars
        ld      e,a             ; DE: which car
        ld      d,0
        ; how far in front of the eye: slices (109 and more are past the
        ; farthest row), then 256ths
        ld      hl,_o_slice_lo
        add     hl,de
        ld      c,(hl)
        ld      hl,_o_slice_hi
        add     hl,de
        ld      b,(hl)
        ld      hl,(eyeslice)
        ld      a,c
        sub     l
        ld      c,a
        ld      a,b
        sbc     a,h
        ld      b,a
        jr      nc,lk_c2
        ld      hl,(_road_slices)
        add     hl,bc
        ld      b,h
        ld      c,l
lk_c2:  ld      a,b
        or      a
        jp      nz,lk_cn
        ld      a,c
        cp      109
        jp      nc,lk_cn
        ld      b,a
        ld      hl,_o_frac_hi
        add     hl,de
        ld      a,(hl)
        ld      hl,eyefrac
        sub     (hl)
        ld      l,a
        jr      nc,lk_c3
        dec     b
        jp      m,lk_cn         ; behind the eye
lk_c3:  ld      h,b             ; HL: 256ths on
        ld      a,h
        or      a
        jr      nz,lk_c4
        ld      a,l
        cp      Z_NEAR
        jp      c,lk_cn         ; nearer than the nearest row
        xor     a
lk_c4:  cp      6
        jr      nc,lk_c5
        ld      bc,zinv - 1     ; its row: the first as far off as it
        add     hl,bc
        ld      c,(hl)
        jr      lk_c7
        ; the far rows: from the first whose distance's top byte is this
        ; one's, the first whose distance is this or more
lk_c5:  push    de
        ex      de,hl           ; DE: the distance
        ld      l,d
        ld      h,0
        ld      bc,sp_zfar
        add     hl,bc
        ld      c,(hl)
        ld      l,c
        ld      h,0
        add     hl,hl
        ld      a,c
        ld      bc,zrow
        add     hl,bc
        ld      c,a
lk_c6:  ld      a,(hl)
        inc     hl
        sub     e
        ld      a,(hl)
        inc     hl
        sbc     a,d
        jr      nc,lk_c6a
        inc     c
        jr      lk_c6
lk_c6a: pop     de
lk_c7:  ld      b,0             ; C the row: a car's width there
        ld      hl,sp_wide
        add     hl,bc
        ld      a,(hl)
        cp      $FF
        jr      z,lk_cn         ; too small to draw
        ld      hl,want_wi
        add     hl,de
        ld      (hl),a
        ; into the list: a car, its row, its width
        ld      hl,(lk_at)
        ld      (hl),b          ; (0: a car)
        inc     hl
        ld      (hl),c
        inc     hl
        ld      (hl),a
        inc     hl
        push    hl
        ; across: its place times the row's half width, over 64
        ld      hl,sp_hw
        add     hl,bc
        ld      a,(hl)
        ld      hl,_o_lat
        add     hl,de
        ld      c,(hl)
        push    de
        ld      e,a
        ld      a,c
        call    mul64
        pop     de
        ld      b,h
        ld      c,l
        pop     hl
        ld      (hl),c
        inc     hl
        ld      (hl),b
        inc     hl
        ld      (hl),e          ; which car
        inc     hl
        ld      (lk_at),hl
        ld      hl,lk_n
        inc     (hl)
lk_cn:  inc     ixl
        jp      lk_car
lk_cars:
        ; the four cars' two colours each, as their seats have them: made
        ; again when a seat is another's (the blank writes them: car_cr)
        ld      hl,(_o_seat)
        ld      de,(seat_was)
        or      a
        sbc     hl,de
        jr      nz,lk_cr0
        ld      hl,(_o_seat+2)
        ld      de,(seat_was+2)
        or      a
        sbc     hl,de
        jr      z,lk_cr2
lk_cr0: ld      hl,(_o_seat)
        ld      (seat_was),hl
        ld      hl,(_o_seat+2)
        ld      (seat_was+2),hl
        ld      de,car_cr
        ld      hl,_o_seat
        ld      b,CARS
lk_cr1: ld      a,(hl)
        inc     hl
        push    hl
        and     7
        add     a,a
        add     a,_liv_tab & 255
        ld      l,a
        ld      a,_liv_tab / 256
        adc     a,0
        ld      h,a
        ldi
        ldi
        inc     bc
        inc     bc
        pop     hl
        djnz    lk_cr1
lk_cr2:
        push    iy
        pop     hl
        inc     hl
        inc     hl
        ld      a,(lk_n)
        call    lk_sort
        ld      a,(lk_n)
        ld      (tvi),a         ; (the things' part begins here)

        ; ---- the things: from the first at or past the eye's slice, in the
        ; order of their slices, round the lap's end: LOOK of them at the most ----
        ld      a,(_thing_n)
        or      a
        jp      z,lk_done
        call    th_first
        ld      a,(_thing_n)
        cp      LOOK
        jr      c,lk_t0
        ld      a,LOOK
lk_t0:  ld      (left),a
        ld      a,(tv)
        ld      ixl,a
        call    th_at
        ld      (th_p),hl
        ; a thing: how far in front of the eye (slices, then 256ths), its
        ; row from the table of rows' distances, its kind's width there, how
        ; far from the road's middle it stands on that row
lk_th:  ld      hl,(th_p)
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      c,(hl)          ; its kind, its side, turned over
        ; first what is cheap to say: over the road, or a kind not drawn
        ld      a,c
        and     $30
        jp      z,lk_far        ; over the road (it is still asked how far: one out of sight ends the looking)
        ld      a,c
        and     7
        ld      l,a
        ld      h,0
        ld      a,c
        ld      bc,th_class
        add     hl,bc
        ld      c,a
        ld      a,(hl)
        cp      $FF
        jp      z,lk_far        ; a grandstand, the gantry
        cp      4
        jr      nz,lk_t0a
        bit     6,c
        jr      z,lk_t0a
        inc     a               ; an arrow that points left
lk_t0a: ld      b,a             ; B its kind as a picture's
        ; how far in front of the eye: slices (nine and more are out of
        ; sight, and so is every thing after), then 256ths
        ex      de,hl
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        jr      nc,lk_t1
        ld      de,(_road_slices)
        add     hl,de
lk_t1:  ld      a,h
        or      a
        jp      nz,lk_done
        ld      a,l
        cp      9
        jp      nc,lk_done
        ld      h,a
        ld      a,(eyefrac)
        neg
        ld      l,a
        jr      z,lk_t2
        dec     h
        jp      m,lk_tn         ; on the eye's slice, and the eye is into it: behind
lk_t2:  ld      a,h             ; HL = 256ths on
        cp      6
        jr      nc,lk_t4
        or      a
        jr      nz,lk_t3
        ld      a,l
        cp      Z_NEAR
        jp      c,lk_tn         ; nearer than the nearest row
lk_t3:  ld      de,zinv - 1     ; its row: the first as far off as it
        add     hl,de
        ld      e,(hl)
        jr      lk_t5
lk_t4:  ld      de,Z_THINGS + 1 ; (past the table: row 87 or 88, or out of sight)
        or      a
        sbc     hl,de
        add     hl,de
        jp      nc,lk_done
        ld      de,Z_87 + 1
        or      a
        sbc     hl,de
        ld      e,FAR_W
        jr      c,lk_t5
        inc     e
lk_t5:  ld      d,0             ; E the row: the kind's width there
        ld      a,b
        add     a,a
        ld      l,a
        ld      h,d
        push    bc
        ld      bc,pr_tab
        add     hl,bc
        pop     bc
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        add     hl,de
        ld      a,(hl)
        cp      $FF
        jr      z,lk_tn         ; too small to draw
        ; into the list: its kind, row, width
        ld      hl,(lk_at)
        ld      (hl),b
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),a
        inc     hl
        push    hl
        ; across: 98 or 124 sixty-fourths of the half width (a tree's), right or left
        ld      hl,sp_r98
        ld      a,b
        cp      2
        jr      nz,lk_t7
        ld      hl,sp_r124
lk_t7:  bit     4,c
        jr      z,lk_t8
        ld      a,e
        add     a,ROAD_N        ; (the left's table is after the right's)
        ld      e,a
lk_t8:  add     hl,de
        ld      e,(hl)
        bit     4,c
        jr      z,lk_t9
        xor     a
        sub     e
        ld      e,a
        sbc     a,a
        ld      d,a             ; (to the left: less than nothing; D was 0)
lk_t9:  pop     hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      (hl),c
        inc     hl
        ld      (lk_at),hl
        ld      hl,lk_n
        inc     (hl)
lk_tn:  ld      hl,left
        dec     (hl)
        jr      z,lk_done
        ld      hl,(th_p)
        ld      de,4
        add     hl,de
        inc     ixl
        ld      a,(_thing_n)
        cp      ixl
        jr      nz,lk_t10
        ld      ixl,0           ; round the lap
        ld      hl,_things
lk_t10: ld      (th_p),hl
        jp      lk_th
        ; not to be drawn: but nine slices on and it ends the looking
lk_far: ex      de,hl
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        jr      nc,lk_f1
        ld      de,(_road_slices)
        add     hl,de
lk_f1:  ld      a,h
        or      a
        jr      nz,lk_done
        ld      a,l
        cp      9
        jr      c,lk_tn
lk_done:
        ; the things, the nearest first
        ld      a,(tvi)
        ld      e,a
        add     a,a
        add     a,e
        add     a,a             ; six bytes each
        add     a,LK_OBJ
        ld      e,a
        ld      d,0
        push    iy
        pop     hl
        add     hl,de
        ld      a,(tvi)
        ld      e,a
        ld      a,(lk_n)
        sub     e
        call    lk_sort
        ld      a,(lk_n)
        ld      (iy+1),a
        pop     ix
        ret
; a thing's kind (a sign, a tree, a post, a grandstand, an arrow, the
; gantry) as a picture's: 1 a sign, 2 a tree, 3 a post, 4 an arrow
th_class:
        defb    1, 2, 3, $FF, 4, $FF, $FF, $FF

; HL = thing A
th_at:  ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        ld      de,_things
        add     hl,de
        ret

; tv = the first thing at or past the eye's slice (the first of all, if
; none is): found again when the eye's slice has changed
th_first:
        ld      hl,(tvs)
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        ret     z
        ; the eye a slice or more on (the usual): from the one it had; else
        ; (the lap's end, a jump) from the first of all
        ld      a,(tv)
        jr      nc,tf_0
        ld      hl,(tvs)
        inc     hl
        ld      a,h
        or      l
        ld      a,(tv)
        jr      nz,tf_go        ; (tvs was not $FFFF: the eye has gone on)
tf_0:   xor     a
tf_go:  ld      (tvs),de
tf_1:   ld      (tv),a
        call    th_at
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ld      de,(eyeslice)
        or      a
        sbc     hl,de
        ret     nc
        ld      a,(tv)
        inc     a
        ld      hl,_thing_n
        cp      (hl)
        jr      c,tf_1
        xor     a
        ld      (tv),a
        ret

; The row a thing cdz := HL in front of the eye stands on (crow), and its
; kind's width there (cwi); the carry set if it is not to be drawn: nearer
; than the nearest row, farther than pl_zmax, or too small.
pl_row: ld      (cdz),hl
        ld      de,Z_NEAR
        or      a
        sbc     hl,de
        ret     c
        ld      hl,(pl_zmax)
        ld      de,(cdz)
        or      a
        sbc     hl,de
        ret     c
        ld      hl,1536
        or      a
        sbc     hl,de
        jr      c,pr_far
        ld      hl,zinv - 1
        add     hl,de
        ld      a,(hl)
        jr      pr_row
        ; the far rows: from the first whose distance's top byte is this
        ; one's, the first whose distance is this or more
pr_far: ld      l,d
        ld      h,0
        ld      bc,sp_zfar
        add     hl,bc
        ld      b,(hl)
        ld      l,b
        ld      h,0
        add     hl,hl
        push    bc
        ld      bc,zrow
        add     hl,bc
        pop     bc
pr_1:   ld      a,(hl)
        inc     hl
        sub     e
        ld      a,(hl)
        inc     hl
        sbc     a,d
        jr      nc,pr_2
        inc     b
        jr      pr_1
pr_2:   ld      a,b
pr_row: ld      (crow),a
        ld      e,a
        ld      d,0
        ld      a,(ccls)        ; the kind's widths, a row each
        add     a,a
        ld      l,a
        ld      h,d
        ld      bc,pr_tab
        add     hl,bc
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        add     hl,de
        ld      a,(hl)
        ld      (cwi),a
        cp      $FF
        ccf
        ret     nz              ; (the carry is clear: it is under $FF)
        scf
        ret
pr_tab: defw    sp_wide, sp_wide + ROAD_N, sp_wide + 2 * ROAD_N, sp_wide + 3 * ROAD_N, sp_wide + 4 * ROAD_N, sp_wide + 5 * ROAD_N

; HL = A * E / 64, rounded down: A signed, E not
mul64:  ld      c,a             ; (its sign)
        or      a
        jp      p,mu_1
        neg
mu_1:   ld      d,0
        ld      h,d
        ld      l,d
        ld      b,8
mu_2:   add     hl,hl
        rla
        jr      nc,mu_3
        add     hl,de
mu_3:   djnz    mu_2
        bit     7,c
        jr      z,mu_4
        ex      de,hl
        ld      hl,0
        or      a
        sbc     hl,de
mu_4:   ld      a,h
        rla
        sbc     a,a
        add     hl,hl
        rla
        add     hl,hl
        rla
        ld      l,h
        ld      h,a
        ret

; the thing just looked at into the list: its kind, row, width, place
; across, and (a car's) which
lk_put: ld      hl,(lk_at)
        ld      a,(ccls)
        ld      (hl),a
        inc     hl
        ld      a,(crow)
        ld      (hl),a
        inc     hl
        ld      a,(cwi)
        ld      (hl),a
        inc     hl
        ld      de,(cm)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      a,(cslot)
        ld      (hl),a
        inc     hl
        ld      (lk_at),hl
        ld      hl,lk_n
        inc     (hl)
        ret

; A entries of six bytes from HL into the order of their rows, the nearest
; (the lowest row) first; those of one row stay as they were
lk_sort:
        cp      2
        ret     c
        ld      (lk_from),hl
        ld      c,a
        ld      b,1             ; entries in order so far
ls_out: ld      a,b
        cp      c
        ret     nc
        push    bc
        ; entry B goes down while the one before it has a higher row
        ld      l,b
        ld      h,0
        ld      d,h
        ld      e,l
        add     hl,hl
        add     hl,de
        add     hl,hl
        ld      de,(lk_from)
        add     hl,de           ; entry B
ls_in:  push    hl
        ld      de,-6
        add     hl,de           ; the one before
        pop     de
        inc     hl
        inc     de
        ld      a,(de)          ; this one's row
        cp      (hl)            ; less than the one before's: they change places
        dec     hl
        dec     de
        jr      nc,ls_next
        push    hl
        push    bc
        ld      b,6
ls_sw:  ld      a,(de)
        ld      c,(hl)
        ld      (hl),a
        ld      a,c
        ld      (de),a
        inc     hl
        inc     de
        djnz    ls_sw
        pop     bc
        pop     hl
        dec     b
        jr      nz,ls_in
ls_next:
        pop     bc
        inc     b
        jr      ls_out

; ---- onto the screen -----------------------------------------------------------
; void spr_place(void): the sprites of the set whose sums are done
; (set_place), into the table being made.
_spr_place:
        push    ix
        ld      a,(_set_place)
        push    af
        call    set_of
        ld      (pl_set),hl
        ld      de,SET_PAGES
        add     hl,de
        ld      (pl_pages),hl
        pop     af
        call    lk_of
        call    jobs
        ; the bands: none has a sprite, but the player's car's four
        ld      hl,0
        ld      (bands),hl
        ld      (bands+2),hl
        ld      (bands+4),hl
        ld      (bands+6),hl
        ld      (bands+8),hl
        ld      (bands+10),hl
        ld      (bands+12),hl
        ld      (bands+14),hl
        ld      (bands+16),hl
        ld      (bands+18),hl
        ld      (bands+20),hl
        ld      (bands+22),hl
        ld      (bands+24),hl
        ld      (bands+26),hl
        ld      hl,bands + OWN_BAND
        ld      a,4
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        ld      a,8
        ld      (satn),a
        ; The table: the lines, then the places and tiles. The player's car
        ; is the same eight sprites every frame, for a pose, ready-made
        ; (smsgen: sp_ownsat, 24 bytes a pose).
        ld      de,sat_bufs
        ld      a,(_sat_made)
        or      a
        jr      z,sp_1
        ld      de,sat_bufs + SAT_SIZE
sp_1:   ld      (ad_rec),de
        ld      a,(iy+0)
        ld      l,a
        add     a,a
        add     a,l
        add     a,a
        add     a,a
        add     a,a
        ld      l,a
        ld      h,0
        ld      bc,sp_ownsat
        add     hl,bc
        ld      bc,8
        ldir
        push    de              ; (the lines, on from the car's)
        ex      de,hl
        ld      hl,(ad_rec)
        ld      bc,64
        add     hl,bc
        ex      de,hl
        ld      bc,16
        ldir
        push    de              ; (the places and tiles, on)
        exx
        pop     hl
        pop     de
        exx
        ; the list
        ld      a,(iy+1)
        or      a
        jp      z,sp_end
        ld      (left),a
        push    iy
        pop     ix
sp_obj: ld      a,(ix+LK_OBJ)
        ld      (ccls),a
        ld      a,(ix+LK_OBJ+2)
        ld      (cwi),a
        xor     a
        ld      (ctile),a
        ld      a,(ccls)
        or      a
        jr      nz,sp_pic
        ; a car: at the width its area has, from its area's tiles
        ld      e,(ix+LK_OBJ+5)
        ld      d,0
        ld      hl,slot_wi
        add     hl,de
        ld      a,(hl)
        cp      $FF
        jp      z,sp_next
        ld      (cwi),a
        ld      hl,slot_area
        add     hl,de
        ld      a,(hl)
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        add     a,T_AREA
        ld      (ctile),a
        ; the picture's left edge: the road's middle on the row, and the
        ; thing's place from it, less half its width
sp_pic: ld      e,(ix+LK_OBJ+1)
        ld      d,0
        ld      a,191
        sub     e
        ld      (cfoot),a
        ld      hl,(pl_pages)
        add     hl,de
        ld      b,(hl)          ; which way the row has gone,
        ld      hl,row_r8
        add     hl,de
        add     hl,de
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ld      de,(pl_set)
        add     hl,de
        ld      l,(hl)          ; its slide
        ld      h,b
        ld      de,128
        add     hl,de
        ld      e,(ix+LK_OBJ+3)
        ld      d,(ix+LK_OBJ+4)
        add     hl,de
        ex      de,hl
        ld      a,(cwi)
        ld      c,a
        ld      b,0
        ld      hl,sp_w
        add     hl,bc
        ld      a,(hl)
        ld      c,a             ; its width
        srl     a
        ld      l,a
        ld      h,b
        ex      de,hl
        or      a
        sbc     hl,de
        ld      (cxx),hl
        ; in sight: its right edge past the screen's left, its left edge on the screen
        ld      a,h
        or      a
        jr      z,sp_in         ; 0 to 255
        inc     a
        jr      nz,sp_next      ; (not -256 to -1)
        ld      a,l
        add     a,c
        jr      nc,sp_next      ; x + width is 0 or less...
        jr      z,sp_next
sp_in:  ; its record
        ld      a,(ccls)
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        ld      hl,cwi
        add     a,(hl)
        ld      l,a
        ld      h,0
        add     hl,hl
        ld      de,sp_ptr
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      hl,sp_recs
        add     hl,de
        call    add
sp_next:
        ld      de,6
        add     ix,de
        ld      hl,left
        dec     (hl)
        jp      nz,sp_obj
sp_end: ; the table's end, and how many it has
        ld      a,(satn)
        cp      64
        jr      nc,sp_full
        exx
        ld      a,$D0
        ld      (de),a
        exx
sp_full:
        ld      hl,sat_bufs + SAT_SIZE - 1
        ld      a,(_sat_made)
        or      a
        jr      z,sp_3
        ld      hl,sat_bufs + 2 * SAT_SIZE - 1
sp_3:   ld      a,(satn)
        ld      (hl),a
        pop     ix
        ret

; A picture into the table, whole or not at all: HL its record, cxx its
; left edge, cfoot the line its foot is on, ctile what its tiles' numbers
; are on from. (DE' and HL' are the table's two parts.)
add:    ld      a,(hl)
        inc     hl
        ld      (ad_nr),a
        ld      (ad_rec),hl
        ld      b,a
        ld      a,(cfoot)
        inc     a
ad_1:   sub     16
        djnz    ad_1
        ld      (ad_y0),a       ; its first row's top line
        xor     a
        ld      (ad_un),a
        ld      (ad_tot),a
        ; all of it on the screen (the usual): a row's sprites are all its cells
        ld      a,(cxx+1)
        or      a
        jp      nz,ad_slow
        ld      a,(cxx)
        cp      225
        jp      nc,ad_slow
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        ld      c,a
        ld      d,0             ; rows whose bands are counted
af_row: ld      a,(hl)
        inc     hl
        or      a
        jr      z,af_rn
        ld      e,a
        add     a,a
        add     a,l
        ld      l,a
        jr      nc,af_1
        inc     h
af_1:   push    hl
        ld      a,(ad_tot)
        add     a,e
        ld      (ad_tot),a
        call    af_band         ; the band its top line is in; the next; and a third if it is not on a band's first line
        ld      a,(hl)
        add     a,e
        cp      9
        jr      nc,af_n0
        ld      (hl),a
        inc     hl
        ld      a,(hl)
        add     a,e
        cp      9
        jr      nc,af_n1
        ld      (hl),a
        ld      a,c
        and     7
        jr      z,af_2
        inc     hl
        ld      a,(hl)
        add     a,e
        cp      9
        jr      nc,af_n2
        ld      (hl),a
af_2:   pop     hl
af_rn:  inc     d
        ld      a,c
        add     a,16
        ld      c,a
        djnz    af_row
        jr      af_ok
        ; a band would have a ninth: this row's bands back, then those of
        ; the rows before it
af_n2:  dec     hl
        ld      a,(hl)
        sub     e
        ld      (hl),a
af_n1:  dec     hl
        ld      a,(hl)
        sub     e
        ld      (hl),a
af_n0:  pop     hl
        ld      a,d
        or      a
        ret     z
        ld      b,a
        ld      hl,(ad_rec)
        ld      a,(ad_y0)
        ld      c,a
af_u:   ld      a,(hl)
        inc     hl
        or      a
        jr      z,af_un
        ld      e,a
        add     a,a
        add     a,l
        ld      l,a
        jr      nc,af_u1
        inc     h
af_u1:  push    hl
        call    af_band
        ld      a,(hl)
        sub     e
        ld      (hl),a
        inc     hl
        ld      a,(hl)
        sub     e
        ld      (hl),a
        ld      a,c
        and     7
        jr      z,af_u2
        inc     hl
        ld      a,(hl)
        sub     e
        ld      (hl),a
af_u2:  pop     hl
af_un:  ld      a,c
        add     a,16
        ld      c,a
        djnz    af_u
        ret
; HL = the band line C is in
af_band:
        ld      a,c
        rrca
        rrca
        rrca
        and     31
        ld      hl,bands
        add     a,l
        ld      l,a
        ret     nc
        inc     h
        ret
af_ok:
        ld      a,(satn)
        ld      hl,ad_tot
        add     a,(hl)
        cp      65
        jr      c,af_room
        ld      a,(ad_nr)       ; (no room in the table: every row's bands back)
        ld      d,a
        push    hl
        jr      af_n0
af_room:
        ld      (satn),a
        ld      hl,(ad_rec)
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        dec     a
        ld      c,a             ; (the chip shows a sprite on the line after the one it is told)
        ld      a,(cxx)
        ld      d,a
        ld      a,(ctile)
        ld      e,a
af_r2:  ld      a,(hl)
        inc     hl
        or      a
        jr      z,af_r2n
        push    bc
        ld      b,a
af_c:   ld      a,c
        exx
        ld      (de),a
        inc     de
        exx
        ld      a,(hl)
        inc     hl
        add     a,d
        exx
        ld      (hl),a
        inc     hl
        exx
        ld      a,(hl)
        inc     hl
        add     a,e
        exx
        ld      (hl),a
        inc     hl
        exx
        djnz    af_c
        pop     bc
af_r2n: ld      a,c
        add     a,16
        ld      c,a
        djnz    af_r2
        ret
ad_slow:
        ; first: how many sprites each row would be, and the bands they are in
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        ld      c,a
ad_row: ld      a,(hl)
        inc     hl
        or      a
        jr      z,ad_rn
        push    bc
        ld      b,a
        ld      e,0
ad_cnt: ld      a,(cxx)
        add     a,(hl)
        ld      a,(cxx+1)
        adc     a,0
        jr      nz,ad_off       ; (its left edge is not on the screen)
        inc     e
ad_off: inc     hl
        inc     hl
        djnz    ad_cnt
        pop     bc
        ld      a,e
        or      a
        jr      z,ad_rn
        ld      a,(ad_tot)
        add     a,e
        ld      (ad_tot),a
        ld      a,c
        rrca
        rrca
        rrca
        and     31
        ld      d,a
        call    ad_band
        jr      c,ad_fail
        inc     d
        call    ad_band
        jr      c,ad_fail
        ld      a,c
        and     7
        jr      z,ad_rn
        inc     d
        call    ad_band
        jr      c,ad_fail
ad_rn:  ld      a,c
        add     a,16
        ld      c,a
        djnz    ad_row
        ld      a,(satn)
        ld      hl,ad_tot
        add     a,(hl)
        cp      65
        jr      nc,ad_fail
        ld      (satn),a
        ; then the sprites: the line (the chip shows one on the line after
        ; the one it is told), the place, the tile
        ld      hl,(ad_rec)
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        ld      c,a
ad_r2:  ld      a,(hl)
        inc     hl
        or      a
        jr      z,ad_r2n
        push    bc
        ld      b,a
ad_c2:  ld      a,(cxx)
        add     a,(hl)
        ld      e,a
        ld      a,(cxx+1)
        adc     a,0
        inc     hl
        jr      nz,ad_c2n
        ld      a,c
        dec     a
        exx
        ld      (de),a
        inc     de
        exx
        ld      a,e
        exx
        ld      (hl),a
        inc     hl
        exx
        ld      a,(ctile)
        add     a,(hl)
        exx
        ld      (hl),a
        inc     hl
        exx
ad_c2n: inc     hl
        djnz    ad_c2
        pop     bc
ad_r2n: ld      a,c
        add     a,16
        ld      c,a
        djnz    ad_r2
        ret
        ; not all of it: the bands as they were
ad_fail:
        ld      a,(ad_un)
        or      a
        ret     z
        ld      b,a
        ld      hl,ad_log
ad_f1:  ld      e,(hl)
        inc     hl
        ld      a,(hl)
        inc     hl
        push    hl
        ld      d,0
        ld      hl,bands
        add     hl,de
        ld      d,a
        ld      a,(hl)
        sub     d
        ld      (hl),a
        pop     hl
        djnz    ad_f1
        ret

; band D has E more sprites; the carry set if that is more than eight
ad_band:
        push    hl
        push    de
        ld      a,e
        ld      e,d
        ld      d,0
        ld      hl,bands
        add     hl,de
        add     a,(hl)
        cp      9
        jr      nc,ab_no
        ld      (hl),a
        pop     de
        ld      a,(ad_un)
        add     a,a
        ld      l,a
        ld      h,0
        push    de
        ld      de,ad_log
        add     hl,de
        pop     de
        ld      (hl),d
        inc     hl
        ld      (hl),e
        ld      hl,ad_un
        inc     (hl)
        pop     hl
        or      a
        ret
ab_no:  pop     de
        pop     hl
        scf
        ret

; ---- the cars' tiles -----------------------------------------------------------
; A job done: the loaded area is the car's, and the car's old one is no
; one's (once the set now being placed is on the screen: a job is not
; begun until the next time round). None in hand: the first car shown
; whose area has not the width it wants is the next job.
jobs:   ld      a,(job_state)
        cp      1
        ret     z
        cp      2
        jr      nz,jb_3
        ld      a,(job_slot)
        ld      e,a
        ld      d,0
        ld      hl,slot_area
        add     hl,de
        ld      a,(spare)
        ld      c,(hl)
        ld      (hl),a
        ld      a,c
        ld      (spare),a
        ld      hl,slot_wi
        add     hl,de
        ld      a,(job_wi)
        ld      (hl),a
        ld      a,3
        ld      (job_state),a
        ret
jb_3:   xor     a
        ld      (job_state),a
        ld      de,0
jb_4:   ld      a,(_o_n)
        cp      e
        ret     z
        ld      hl,want_wi
        add     hl,de
        ld      a,(hl)
        cp      $FF
        jr      z,jb_5
        ld      hl,slot_wi
        add     hl,de
        cp      (hl)
        jr      nz,jb_go
jb_5:   inc     e
        ld      a,e
        cp      CARS
        jr      c,jb_4
        ret
        ; car E wants width A: its tiles are the slot's copy (CAR_SLOT_LEN
        ; bytes a slot), from the width's place in it
jb_go:  ld      (job_wi),a
        ld      c,a
        ld      a,e
        ld      (job_slot),a
        ld      b,0
        ld      hl,car_cells
        add     hl,bc
        ld      a,(hl)
        ld      (job_n),a
        ld      hl,car_at
        add     hl,bc
        add     hl,bc
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ld      bc,spr_cars
        add     hl,bc
        ld      a,e
        or      a
        jr      z,jb_7
        ld      bc,CAR_SLOT_LEN
jb_6:   add     hl,bc
        dec     a
        jr      nz,jb_6
jb_7:   ld      (job_src),hl
        ld      a,(spare)
        ld      (job_area),a
        xor     a
        ld      (job_cell),a
        inc     a
        ld      (job_state),a
        ret
