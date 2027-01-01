;
; others.asm -- the other cars between the server's moments, on the Z80
; machines: each goes on at the speed the last moment gave it, a step a
; sixtieth of a second (the 6502s' src/atari/others.s). Whether ours runs
; into the back of one is asked (touch_car, in C: the race's run loop) only
; of a car within a slice or two of ours.
;
        PUBLIC  _others_step
        PUBLIC  _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        PUBLIC  _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        EXTERN  _road_slices, _car_slice, _car_wreck, _touch_car

        defc    MAX_CARS = 4    ; (plat.h has the same)

        SECTION bss_user
_o_n:        defs 1
_o_seat:     defs MAX_CARS
_o_flags:    defs MAX_CARS
_o_slice_lo: defs MAX_CARS
_o_slice_hi: defs MAX_CARS
_o_frac_lo:  defs MAX_CARS
_o_frac_hi:  defs MAX_CARS
_o_speed_lo: defs MAX_CARS
_o_speed_hi: defs MAX_CARS
_o_lat:      defs MAX_CARS      ; signed: 64 the road's edge
_o_wheel:    defs MAX_CARS
touch:  defs 1
hit:    defs 1

        SECTION code_user

; uint8_t others_step(uint8_t touch) (the answer in L)
_others_step:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (touch),a
        xor     a
        ld      (hit),a
        ld      a,(_o_n)
        or      a
        jr      z,os_done
        ld      b,a
os_car: ld      e,b
        dec     e
        ld      d,0
        ; its fraction on by its speed; past a slice's end, the next slice
        ld      hl,_o_speed_lo
        add     hl,de
        ld      c,(hl)
        ld      hl,_o_frac_lo
        add     hl,de
        ld      a,(hl)
        add     a,c
        ld      (hl),a
        ld      hl,_o_speed_hi
        add     hl,de
        ld      c,(hl)
        ld      hl,_o_frac_hi
        add     hl,de
        ld      a,(hl)
        adc     a,c
        ld      (hl),a
        jr      nc,os_same
        ld      hl,_o_slice_lo
        add     hl,de
        inc     (hl)
        ld      c,(hl)
        ld      hl,_o_slice_hi
        add     hl,de
        jr      nz,os_w
        inc     (hl)
os_w:   ld      a,(_road_slices)
        cp      c
        jr      nz,os_same
        ld      a,(_road_slices+1)
        cp      (hl)
        jr      nz,os_same
        ld      (hl),0          ; round the lap
        ld      hl,_o_slice_lo
        add     hl,de
        ld      (hl),0
os_same:
        ld      a,(touch)
        or      a
        jr      z,os_next
        ld      a,(_car_wreck)
        or      a
        jr      nz,os_next
        ; a slice or two from ours at the most, or at the lap's beginning
        ; (ours may be at its end): else it is not near
        ld      hl,_o_slice_lo
        add     hl,de
        ld      a,(hl)
        ld      c,a
        ld      hl,_car_slice
        sub     (hl)
        cp      2
        jr      c,os_look
        cp      $FF
        jr      nc,os_look
        ld      hl,_o_slice_hi
        add     hl,de
        ld      a,(hl)
        or      c
        jr      nz,os_next
os_look:
        push    bc
        ld      l,e
        call    _touch_car
        pop     bc
        ld      a,(hit)
        or      l
        ld      (hit),a
os_next:
        djnz    os_car
os_done:
        ld      a,(hit)
        ld      l,a
        ret
