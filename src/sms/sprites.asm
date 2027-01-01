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
        ; a set's list: the pose, how many; then six bytes each: the row; a
        ; thing's record (a car: which, and 0); where it is across (a thing's
        ; left edge, a car's middle, from the road's middle: the screen's
        ; middle is 128)
        defc    LK_OBJ = 2
        defc    LK_SIZE = LK_OBJ + 6 * (CARS + LOOK)
        defc    SAT_SIZE = 64 + 128 + 1 ; a table: the lines, the places and tiles, how many
        defc    FAR_W = 87
        ; (the end of a page road.asm has the start of)
        defc    bands = $DBC0           ; sprites in each band of eight lines
        defc    slot_tab = $DBE0        ; a car's area, eight bytes each: half its picture's width ($FF: none yet), its first tile, its record

        PUBLIC  _spr_reset, _spr_look, _spr_place, _sat_made, sat_bufs, lk_sets, _liv_tab
        PUBLIC  job_state, job_area, job_cell, job_n, job_src, car_cr
        EXTERN  _set_place, set_of, row_r8, zinv, zrow
        EXTERN  sp_zfar, spr_cars, sp_ownsat, sp_wide, sp_w, sp_hw, car_at, car_cells, car_rec, th_big
        EXTERN  _car_wheel, _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat
        EXTERN  _things, _thing_n, _road_slices, eyeslice, eyefrac

        SECTION bss_user
sat_bufs:   defs 2 * SAT_SIZE
sat_own:    defs 2              ; the pose whose car each table has ($FF: none)
_sat_made:  defs 1              ; which of the two is written next
lk_sets:    defs 3 * LK_SIZE
_liv_tab:   defs 16             ; the theme's liveries: a seat's two colours
lk_at:      defs 2              ; the list being written: its next place,
lk_n:       defs 1              ; and how many it has
lk_from:    defs 2
pl_set:     defs 2
pl_pages:   defs 2
satn:       defs 1
cxx:        defs 2
ctile:      defs 1
ad_nr:      defs 1
ad_rec:     defs 2
ad_cel:     defs 2
ad_y0:      defs 1
ad_sn:      defs 1
ad_tot:     defs 1
ad_un:      defs 1
ad_pv:      defs 1              ; (a picture partly off the screen: the row before's sprites)
ad_log:     defs 2 * 9
left:       defs 1
tv:         defs 1              ; the first thing at or past the eye's slice,
tvs:        defs 2              ; when the eye's slice was this ($FFFF: not looked for)
th_p:       defs 2
th_wrap:    defs 1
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
        ld      (sat_own),hl
        ld      (tvs),hl
        ld      a,h
        ld      (slot_tab),a
        ld      (slot_tab + 8),a
        ld      (slot_tab + 16),a
        ld      (slot_tab + 24),a
        xor     a
        ld      (job_state),a
        ld      (_sat_made),a
        ld      (sat_bufs + SAT_SIZE - 1),a
        ld      (sat_bufs + 2 * SAT_SIZE - 1),a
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
; A car, the server's number n: how far in front of the eye (256ths of a
; slice, round the lap), its row from the table of rows' distances, a
; car's width there, and how far from the road's middle it is on that row:
; its place across times the row's half width, over 64.
MACRO   LKCAR n, in, near, far, row, no
        ld      a,(_o_n)
        cp      n + 1
        jp      c,lk_cars
        ld      de,(eyeslice)
        ld      a,(_o_frac_hi + n)
        ld      hl,eyefrac
        sub     (hl)
        ld      l,a
        ld      a,(_o_slice_lo + n)
        sbc     a,e
        ld      h,a
        ld      a,(_o_slice_hi + n)
        sbc     a,d
        jr      z,in
        call    lk_lap          ; (behind the eye, or over the lap's line from it)
        jp      nz,no
in:     ld      a,h
        cp      Z_CAR / 256 + 1
        jp      nc,no           ; too far to be drawn
        cp      6
        jr      nc,far
        or      a
        jr      nz,near
        ld      a,l
        cp      Z_NEAR
        jp      c,no            ; nearer than the nearest row
near:   ld      bc,zinv - 1     ; its row: the first as far off as it
        add     hl,bc
        ld      c,(hl)
        jr      row
far:    call    lk_frow
row:    ld      b,0
        ld      hl,sp_wide
        add     hl,bc
        ld      a,(hl)
        inc     a
        jp      z,no            ; too small to draw
        dec     a
        ld      (want_wi + n),a
        ld      hl,sp_hw
        add     hl,bc
        ld      a,c
        ex      af,af'          ; (A' = its row)
        ld      c,(hl)
        ld      a,(_o_lat + n)
        call    mul64
        ld      bc,128
        add     hl,bc
        ex      de,hl
        ld      hl,(lk_at)
        ex      af,af'
        ld      (hl),a
        inc     hl
        ld      (hl),n
        inc     hl
        ld      (hl),0
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        inc     hl
        ld      (lk_at),hl
        ld      hl,lk_n
        inc     (hl)
no:
ENDM

; void spr_look(uint8_t set) (in L): for the set being made, with the eye
; where road_pre has it: the player's car's pose, the other cars and the
; things, each with its row and where it is across.
_spr_look:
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
        LKCAR   0, lc0i, lc0n, lc0f, lc0r, lc0x
        LKCAR   1, lc1i, lc1n, lc1f, lc1r, lc1x
        LKCAR   2, lc2i, lc2n, lc2f, lc2r, lc2x
        LKCAR   3, lc3i, lc3n, lc3f, lc3r, lc3x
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
lk_cr2: push    iy
        pop     hl
        inc     hl
        inc     hl
        ld      a,(lk_n)
        call    lk_sort         ; the nearest first

        ; ---- the things: from the first at or past the eye's slice, in the
        ; order of their slices (so the nearest first), round the lap's end:
        ; LOOK of them at the most ----
        ld      a,(_thing_n)
        or      a
        jp      z,lk_done
        call    th_first
        ld      a,(_thing_n)
        ld      c,a
        cp      LOOK
        jr      c,lk_t0
        ld      a,LOOK
lk_t0:  ld      (left),a
        ld      a,(tv)
        ld      b,a
        ld      a,c
        sub     b
        ld      (th_wrap),a     ; (so many to the last of them)
        ld      a,b
        call    th_at
        ld      (th_p),hl
        ; a thing: how far in front of the eye: slices (nine and more are
        ; out of sight, and so is every thing after), then 256ths; its row
        ; from the table of rows' distances; then its picture there and
        ; where it stands, from its kind's and side's table (race.c says
        ; which, in the thing's fourth byte: $FF, none)
lk_th:  ld      hl,(th_p)
        ld      de,(eyeslice)
        ld      a,(hl)
        inc     hl
        sub     e
        ld      c,a
        ld      a,(hl)
        inc     hl
        sbc     a,d
        ld      b,a
        inc     hl
        jr      nc,lk_t1
        ld      a,(_road_slices)        ; (over the lap's line from the eye)
        add     a,c
        ld      c,a
        ld      a,(_road_slices+1)
        adc     a,b
        ld      b,a
lk_t1:  ld      a,b
        or      a
        jp      nz,lk_done
        ld      a,c
        cp      9
        jp      nc,lk_done
        ld      b,(hl)
        inc     hl
        ld      (th_p),hl
        inc     b
        jp      z,lk_tn         ; over the road, a grandstand, the gantry: not drawn
        ld      h,a
        ld      a,(eyefrac)
        neg
        ld      l,a
        jr      z,lk_t2
        dec     h
        jp      m,lk_tn         ; on the eye's slice, and the eye is into it: behind
lk_t2:  ld      a,b
        ex      af,af'          ; (A' = its table, and one)
        ld      a,h             ; HL = 256ths on
        cp      6
        jr      nc,lk_t4
        or      a
        jr      nz,lk_t3
        ld      a,l
        cp      Z_NEAR
        jp      c,lk_tn         ; nearer than the nearest row
lk_t3:  ld      bc,zinv - 1     ; its row: the first as far off as it
        add     hl,bc
        ld      l,(hl)
        jr      lk_t5
lk_t4:  ld      bc,Z_THINGS + 1 ; (past the table: row 87 or 88, or out of sight)
        or      a
        sbc     hl,bc
        add     hl,bc
        jp      nc,lk_done
        ld      bc,Z_87 + 1
        or      a
        sbc     hl,bc
        ld      l,FAR_W
        jr      c,lk_t5
        inc     l
lk_t5:  ld      c,l             ; C the row: four bytes a row, two pages a table
        ld      h,0
        add     hl,hl
        add     hl,hl
        ex      af,af'
        add     a,h
        ld      h,a
        ld      de,th_big - 256 + 1     ; (the table's number came with one more)
        add     hl,de
        ld      a,(hl)
        or      a
        jr      z,lk_tn         ; too small to draw
        dec     hl
        ex      de,hl
        ld      hl,(lk_at)
        ld      (hl),c
        inc     hl
        ex      de,hl
        ldi
        ldi
        ldi
        ldi
        inc     de
        ld      (lk_at),de
        ld      hl,lk_n
        inc     (hl)
lk_tn:  ld      hl,left
        dec     (hl)
        jr      z,lk_done
        ld      hl,th_wrap
        dec     (hl)
        jp      nz,lk_th
        ld      hl,_things      ; round the lap
        ld      (th_p),hl
        jp      lk_th
lk_done:
        ld      a,(lk_n)
        ld      (iy+1),a
        ret

; A car behind the eye, or over the lap's line from it (A the top byte of
; how far, not 0): a lap on. Z if it is in front after all, HL the 256ths.
lk_lap: ret     p               ; (256 slices in front and more)
        ld      b,a
        ld      a,(_road_slices)
        add     a,h
        ld      h,a
        ld      a,(_road_slices+1)
        adc     a,b
        ret

; C = the row of what is HL 256ths in front of the eye, 1536 and more (the
; far rows): from the first whose distance's top byte is HL's, the first
; whose distance is HL or more
lk_frow:
        ex      de,hl
        ld      l,d
        ld      h,0
        ld      bc,sp_zfar
        add     hl,bc
        ld      a,(hl)
        ld      l,a
        ld      h,0
        add     hl,hl
        ld      bc,zrow
        add     hl,bc
        ld      c,a
lf_1:   ld      a,(hl)
        inc     hl
        sub     e
        ld      a,(hl)
        inc     hl
        sbc     a,d
        ret     nc
        inc     c
        jr      lf_1

; HL = A * C / 64, rounded down: A signed, C not
mul64:  ld      e,a             ; (its sign)
        or      a
        jp      p,mu_0
        neg
mu_0:   ld      b,0
        ld      h,b
        ld      l,b
        add     a,a
        jr      nc,mu_1
        ld      l,c
mu_1:   add     hl,hl
        add     a,a
        jr      nc,mu_2
        add     hl,bc
mu_2:   add     hl,hl
        add     a,a
        jr      nc,mu_3
        add     hl,bc
mu_3:   add     hl,hl
        add     a,a
        jr      nc,mu_4
        add     hl,bc
mu_4:   add     hl,hl
        add     a,a
        jr      nc,mu_5
        add     hl,bc
mu_5:   add     hl,hl
        add     a,a
        jr      nc,mu_6
        add     hl,bc
mu_6:   add     hl,hl
        add     a,a
        jr      nc,mu_7
        add     hl,bc
mu_7:   add     hl,hl
        add     a,a
        jr      nc,mu_8
        add     hl,bc
mu_8:   bit     7,e
        jr      z,mu_9
        xor     a
        sub     l
        ld      l,a
        sbc     a,a
        sub     h
        ld      h,a
mu_9:   ld      a,h
        rla
        sbc     a,a
        add     hl,hl
        rla
        add     hl,hl
        rla
        ld      l,h
        ld      h,a
        ret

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
ls_in:  ld      d,h
        ld      e,l
        ld      a,l
        sub     6
        ld      l,a
        jr      nc,ls_1
        dec     h               ; the one before
ls_1:   ld      a,(de)          ; this one's row
        cp      (hl)            ; less than the one before's: they change places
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
        ld      hl,$0404
        ld      (bands + OWN_BAND),hl
        ld      (bands + OWN_BAND + 2),hl
        ld      a,8
        ld      (satn),a
        ; The table: the lines, then the places and tiles. The player's car
        ; is the same eight sprites every frame, for a pose, ready-made
        ; (smsgen: sp_ownsat, 24 bytes a pose): copied when the table has
        ; another pose's.
        ld      hl,sat_own
        ld      de,sat_bufs
        ld      a,(_sat_made)
        or      a
        jr      z,sp_1
        inc     hl
        ld      de,sat_bufs + SAT_SIZE
sp_1:   ld      (ad_rec),de
        ld      a,(iy+0)
        cp      (hl)
        jr      z,sp_2
        ld      (hl),a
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
        ex      de,hl
        ld      hl,(ad_rec)
        ld      bc,64
        add     hl,bc
        ex      de,hl
        ld      bc,16
        ldir
sp_2:   ld      hl,(ad_rec)
        ld      de,8
        add     hl,de
        push    hl              ; (the lines, on from the car's)
        ld      de,64 + 16 - 8
        add     hl,de
        push    hl              ; (the places and tiles, on)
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
        ; A picture: where the road's middle is on its row (the row's slide,
        ; and which way it has gone), and the picture from there.
sp_obj: ld      e,(ix+LK_OBJ)
        ld      d,0
        ld      hl,(pl_pages)
        add     hl,de
        ld      b,(hl)
        ld      hl,row_r8
        add     hl,de
        add     hl,de
        ld      a,191
        sub     e
        ex      af,af'          ; (A' = the line its foot is on)
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ld      de,(pl_set)
        add     hl,de
        ld      l,(hl)
        ld      h,b
        ld      e,(ix+LK_OBJ+3)
        ld      d,(ix+LK_OBJ+4)
        add     hl,de
        ex      de,hl           ; DE = its left edge (a car's middle)
        ld      a,(ix+LK_OBJ+2)
        or      a
        jr      z,sp_car
        ld      h,a
        ld      l,(ix+LK_OBJ+1) ; its record
        ld      c,0             ; (a thing's tiles are where they are)
        ; in sight: its left edge on the screen, or its right edge past the
        ; screen's left
sp_see: ld      a,d
        or      a
        jr      nz,sp_edge
sp_add: ex      af,af'
        ld      b,a
        call    add
sp_next:
        ld      de,6
        add     ix,de
        ld      hl,left
        dec     (hl)
        jp      nz,sp_obj
        jr      sp_end
sp_edge:
        inc     a
        jr      nz,sp_next      ; (not -256 to -1)
        dec     hl
        ld      a,(hl)          ; its width (the byte before its record)
        inc     hl
        add     a,e
        jr      nc,sp_next      ; x + width is 0 or less...
        jr      z,sp_next
        jr      sp_add
        ; a car: at the width its area has, from its area's tiles (jobs
        ; keeps slot_tab)
sp_car: ld      a,(ix+LK_OBJ+1)
        add     a,a
        add     a,a
        add     a,a
        or      slot_tab & 255
        ld      l,a
        ld      h,slot_tab / 256
        ld      a,(hl)
        inc     a
        jr      z,sp_next       ; (its area has no picture yet)
        dec     a
        ld      c,a
        ld      a,e
        sub     c
        ld      e,a
        jr      nc,sp_c1
        dec     d
sp_c1:  inc     l
        ld      c,(hl)
        inc     l
        ld      a,(hl)
        inc     l
        ld      h,(hl)
        ld      l,a
        jr      sp_see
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

; A picture into the table, whole or not at all: HL its record (its rows;
; its sprites; each row's sprites; then every sprite's place and tile), DE
; its left edge, B the line its foot is on, C what its tiles' numbers are
; on from. (DE' and HL' are the table's two parts.)
add:    ld      a,d
        or      a
        jp      nz,ad_slow
        ld      a,e
        cp      225
        jp      nc,ad_slow
        ; all of it on the screen (the usual)
        ld      a,(hl)
        dec     a
        jr      nz,ad_rows
        inc     hl
        ld      a,(hl)
        dec     a
        jr      nz,ad_row1
        ; One sprite (the usual for what is far): the bands its sixteen
        ; lines are in, two of them if its top line is a band's first.
        ld      a,(satn)
        cp      64
        ret     nc
        ld      a,b
        sub     15
        ld      b,a             ; its top line
        inc     hl
        inc     hl
        push    hl              ; (its place, its tile)
        rrca
        rrca
        rrca
        and     31
        or      bands & 255
        ld      l,a
        ld      h,bands / 256
        ld      a,(hl)
        cp      8
        jr      nc,ad_o_no
        inc     l
        ld      a,(hl)
        cp      8
        jr      nc,ad_o_no
        ld      a,b
        and     7
        jr      z,ad_o_2
        inc     l
        ld      a,(hl)
        cp      8
        jr      nc,ad_o_no
        inc     (hl)
        dec     l
ad_o_2: inc     (hl)
        dec     l
        inc     (hl)
        ld      hl,satn
        inc     (hl)
        pop     hl
        ld      a,b
        dec     a               ; (the chip shows a sprite on the line after the one it is told)
        exx
        ld      (de),a
        inc     de
        exx
        ld      a,(hl)
        inc     hl
        add     a,e
        exx
        ld      (hl),a
        inc     hl
        exx
        ld      a,(hl)
        add     a,c
        exx
        ld      (hl),a
        inc     hl
        exx
        ret
ad_o_no:
        pop     hl
        ret
        ; More: is there room in the table; then each row's sprites more in
        ; its bands (three, or two if its top line is a band's first: the
        ; next row's first is this one's last but one); then the sprites.
ad_row1:
        dec     hl
ad_rows:
        ld      d,(hl)          ; its rows
        inc     hl
        ld      a,(satn)
        add     a,(hl)
        cp      65
        ret     nc
        ld      (ad_sn),a
        inc     hl
        ld      (ad_rec),hl     ; its rows' counts
        ld      a,e
        exx
        ld      b,a             ; B' = its left edge,
        exx
        ld      a,c
        exx
        ld      c,a             ; C' = what its tiles' numbers are on from
        exx
        ld      a,d
        ld      (ad_nr),a
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        ld      c,a
        ld      a,b
        inc     a
        sub     c
        ld      (ad_y0),a       ; its first row's top line
        ld      b,d
        ex      de,hl           ; DE = the counts
        ld      c,a
        rrca
        rrca
        rrca
        and     31
        or      bands & 255
        ld      l,a
        ld      h,bands / 256
        ld      a,c
        and     7
        jr      z,aa_row
        ; The rows' bands overlap, one between two rows. They are never on
        ; one line there: the band has the more of the two, not both.
        ld      a,(de)
        ld      c,a             ; C = a row's sprites
        add     a,(hl)
        cp      9
        ret     nc
        ld      (hl),a
au_row: inc     l               ; its middle band
        ld      a,(hl)
        add     a,c
        cp      9
        jp      nc,au_f
        ld      (hl),a
        inc     l               ; its last, the next row's first
        inc     de
        djnz    au_nx
        ld      a,(hl)
        add     a,c
        cp      9
        jp      nc,au_f
        ld      (hl),a
        jp      ad_put
au_nx:  ld      a,(de)
        cp      c
        jr      c,au_ls
        ld      c,a             ; (the next has as many or more)
        add     a,(hl)
        cp      9
        jp      nc,au_f
        ld      (hl),a
        jr      au_row
au_ls:  ld      a,(hl)
        add     a,c
        cp      9
        jp      nc,au_f
        ld      (hl),a
        ld      a,(de)
        ld      c,a
        jr      au_row
        ; a band would have a ninth (L: it): those before it back, from the
        ; first again
au_f:   ld      b,l
        ld      a,(ad_y0)
        rrca
        rrca
        rrca
        and     31
        or      bands & 255
        ld      l,a
        ld      de,(ad_rec)
        ld      a,(de)
        ld      c,a
        ld      a,(hl)
        sub     c
        ld      (hl),a
au_u:   inc     l
        ld      a,l
        cp      b
        ret     z
        ld      a,(hl)
        sub     c
        ld      (hl),a
        inc     l
        ld      a,l
        cp      b
        ret     z
        inc     de
        ld      a,(de)
        cp      c
        jr      c,au_ul
        ld      c,a
        ld      a,(hl)
        sub     c
        ld      (hl),a
        jr      au_u
au_ul:  ld      a,(hl)
        sub     c
        ld      (hl),a
        ld      a,(de)
        ld      c,a
        jr      au_u
aa_row: ld      a,(de)
        inc     de
        or      a
        jr      z,aa_z
        ld      c,a
        add     a,(hl)
        cp      9
        jr      nc,aa_f0
        ld      (hl),a
        inc     l
        ld      a,(hl)
        add     a,c
        cp      9
        jr      nc,aa_f1
        ld      (hl),a
        inc     l
        djnz    aa_row
        jr      ad_put
aa_z:   inc     l
        inc     l
        djnz    aa_row
        jr      ad_put
aa_f1:  dec     l
        ld      a,(hl)
        sub     c
        ld      (hl),a
aa_f0:  dec     de
        ld      a,(ad_rec)
        ld      c,a
        ld      a,e
        sub     c
        ret     z
        ld      b,a
aa_u:   dec     de
        dec     l
        dec     l
        ld      a,(de)
        or      a
        jr      z,aa_un
        ld      c,a
        ld      a,(hl)
        sub     c
        ld      (hl),a
        inc     l
        ld      a,(hl)
        sub     c
        ld      (hl),a
        dec     l
aa_un:  djnz    aa_u
        ret
        ; the sprites: the line (the chip shows one on the line after the
        ; one it is told), the place, the tile
ad_put: ld      a,(ad_sn)
        ld      (satn),a
        ex      de,hl           ; HL = the sprites (they are after the counts)
        ld      de,(ad_rec)
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        dec     a
        ld      c,a
ap_row: ld      a,(de)
        inc     de
        or      a
        jr      z,ap_rn
        push    bc
        ld      b,a
ap_c:   ld      a,c
        exx
        ld      (de),a
        inc     de
        exx
        ld      a,(hl)
        inc     hl
        exx
        add     a,b
        ld      (hl),a
        inc     hl
        exx
        ld      a,(hl)
        inc     hl
        exx
        add     a,c
        ld      (hl),a
        inc     hl
        exx
        djnz    ap_c
        pop     bc
ap_rn:  ld      a,c
        add     a,16
        ld      c,a
        djnz    ap_row
        ret
        ; Some of it off the screen: a sprite whose left edge is off it is
        ; none. First how many each row would be, and the bands they are in.
ad_slow:
        ld      (cxx),de
        ld      a,c
        ld      (ctile),a
        ld      a,(hl)
        ld      (ad_nr),a
        inc     hl
        inc     hl
        ld      (ad_rec),hl     ; its rows' counts,
        ld      e,a
        ld      d,0
        add     hl,de
        ld      (ad_cel),hl     ; and its sprites
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        ld      c,a
        ld      a,b
        inc     a
        sub     c
        ld      (ad_y0),a
        ld      c,a
        xor     a
        ld      (ad_un),a
        ld      (ad_tot),a
        ld      (ad_pv),a
        ld      a,(ad_nr)
        ld      b,a
        ld      iy,(ad_rec)
as_row: ld      a,(iy+0)
        inc     iy
        or      a
        jr      z,as_none
        push    bc
        ld      b,a
        ld      e,0
as_cnt: ld      a,(cxx)
        add     a,(hl)
        ld      a,(cxx+1)
        adc     a,0
        jr      nz,as_off       ; (its left edge is not on the screen)
        inc     e
as_off: inc     hl
        inc     hl
        djnz    as_cnt
        pop     bc
        ld      a,e
        or      a
        jr      z,as_none
        ld      a,(ad_tot)
        add     a,e
        ld      (ad_tot),a
        ld      a,c
        rrca
        rrca
        rrca
        and     31
        ld      d,a
        ; (a band shared with the row before has the more of the two: what
        ; this one has more than that)
        ld      a,c
        and     7
        jr      z,as_whole
        ld      a,(ad_pv)
        sub     e
        jr      c,as_more
        xor     a
as_more:
        neg
        push    de
        ld      d,a
        ld      a,e
        ld      (ad_pv),a
        ld      a,d
        pop     de
        push    de
        ld      e,a
        call    ad_band
        pop     de
        jr      as_1
as_none:
        xor     a
        ld      (ad_pv),a
        jr      as_rn
as_whole:
        call    ad_band
as_1:   jr      c,ad_fail
        inc     d
        call    ad_band
        jr      c,ad_fail
        ld      a,c
        and     7
        jr      z,as_rn
        inc     d
        call    ad_band
        jr      c,ad_fail
as_rn:  ld      a,c
        add     a,16
        ld      c,a
        djnz    as_row
        ld      a,(satn)
        ld      hl,ad_tot
        add     a,(hl)
        cp      65
        jr      nc,ad_fail
        ld      (satn),a
        ; then the sprites
        ld      hl,(ad_cel)
        ld      iy,(ad_rec)
        ld      a,(ad_nr)
        ld      b,a
        ld      a,(ad_y0)
        ld      c,a
as_r2:  ld      a,(iy+0)
        inc     iy
        or      a
        jr      z,as_r2n
        push    bc
        ld      b,a
as_c2:  ld      a,(cxx)
        add     a,(hl)
        ld      e,a
        ld      a,(cxx+1)
        adc     a,0
        inc     hl
        jr      nz,as_c2n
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
as_c2n: inc     hl
        djnz    as_c2
        pop     bc
as_r2n: ld      a,c
        add     a,16
        ld      c,a
        djnz    as_r2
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
        ld      b,a             ; (the area that is the car's now)
        ld      a,c
        ld      (spare),a
        ld      hl,slot_wi
        add     hl,de
        ld      a,(job_wi)
        ld      (hl),a
        ; what spr_place wants of the car's area: half its picture's width,
        ; its first tile, its record
        ld      c,a
        ld      a,e
        add     a,a
        add     a,a
        add     a,a
        or      slot_tab & 255
        ld      e,a
        ld      d,slot_tab / 256
        ld      a,b
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        add     a,T_AREA
        ld      b,0
        ld      hl,sp_w
        add     hl,bc
        ex      af,af'
        ld      a,(hl)
        srl     a
        ld      (de),a
        inc     e
        ex      af,af'
        ld      (de),a
        inc     e
        ld      hl,car_rec
        add     hl,bc
        add     hl,bc
        ldi
        ldi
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
