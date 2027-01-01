;
; car.asm -- the car, for the Z80 machines: server/internal/car's model,
; step for step (src/atari/car.s is the 6502's, and says the same). One
; step is a sixtieth of a second on every machine; the tables are the
; server's own (a machine's gen/.../tables.asm), and its rig's car check
; holds this to the Go.
;
;       gears   up and down, one a push
;       wheel   follows the stick, and comes back faster than it goes
;       speed   the brakes, the gear's pull by speed, the engine's hold
;               over the gear's best, the drag of the ground off the road
;       across  the wheel moves it by the speed (to a point), the bend
;               throws it outward by the speed's square
;       along   the speed
;
; A machine's own file says where the circuit's table is (TRACK) and the
; car's numbers (CAR_*): z80car.inc, on its include path.
;
        INCLUDE "z80car.inc"

        SECTION bss_user
        PUBLIC  _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _car_laps
        PUBLIC  _in_steer, _in_flags
_car_slice: defs 2
_car_frac:  defs 2
_car_speed: defs 2
_car_lat:   defs 2      ; signed: 256ths of a unit, 64 units the road's edge
_car_wheel: defs 1      ; signed, -32 to 32
_car_gear:  defs 1
_car_wreck: defs 1
_car_laps:  defs 1
_in_steer:  defs 1      ; where the wheel is wanted
_in_flags:  defs 1      ; IN_*
bend:   defs 1
rate:   defs 1

        SECTION code_user
        PUBLIC  _car_step
        EXTERN  ctop, caccel, cturn, ccent, _road_slices

        defc    IN_GAS = 1
        defc    IN_BRAKE = 2
        defc    IN_UP = 4
        defc    IN_DOWN = 8

; the speed less A, and no lower than nothing
less:   ld      e,a
        ld      d,0
        ld      hl,(_car_speed)
        or      a
        sbc     hl,de
        jr      nc,less1
        ld      hl,0
less1:  ld      (_car_speed),hl
        ret

; HL = the best speed of the gear the car is in
top:    ld      a,(_car_gear)
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,ctop
        add     hl,de
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ret

; void car_step(void)
_car_step:
        ; the bend of the road where the car is
        ld      hl,(_car_slice)
        ld      de,TRACK
        add     hl,de
        ld      a,(hl)
        and     $0F
        sub     7
        ld      (bend),a
        ; the gears
        ld      a,(_in_flags)
        ld      c,a
        and     IN_UP
        jr      z,nu
        ld      a,(_car_gear)
        cp      3
        jr      nc,nu
        inc     a
        ld      (_car_gear),a
nu:     ld      a,c
        and     IN_DOWN
        jr      z,nd
        ld      a,(_car_gear)
        or      a
        jr      z,nd
        dec     a
        ld      (_car_gear),a
nd:     ; the wheel: 3 a step toward the stick, 4 when that is back toward the middle
        ld      b,3
        ld      a,(_car_wheel)
        ld      d,a             ; D: the wheel
        ld      a,(_in_steer)
        ld      e,a             ; E: the stick
        or      a
        jr      z,four
        jp      m,wl
        ld      a,d             ; the stick is right: back, if the wheel is not
        or      a
        jr      z,four
        jp      m,four
        jr      rated
wl:     ld      a,d             ; the stick is left
        or      a
        jr      z,rated
        jp      m,rated
four:   ld      b,4
rated:  ld      a,d
        sub     e
        jr      z,held
        jp      m,more
        ld      a,d             ; over: down to it, no further
        sub     b
        ld      d,a
        sub     e
        jp      p,wheeled
        jr      at
more:   ld      a,d             ; under: up to it
        add     a,b
        ld      d,a
        sub     e
        jp      m,wheeled
        jr      z,wheeled
at:     ld      d,e
wheeled:
        ld      a,d
        ld      (_car_wheel),a
held:   ; the speed
        ld      a,(_car_wreck)
        or      a
        jr      z,drive
        ld      hl,0            ; a wreck sits
        ld      (_car_speed),hl
        xor     a
        ld      (_car_wheel),a
        ld      a,(_car_wreck)
        dec     a
        ld      (_car_wreck),a
        jr      nz,off
        ld      (_car_lat),hl   ; ...and is put back on the road
        jr      off
drive:  ld      a,c
        and     IN_BRAKE
        jr      z,nb
        ld      a,CAR_BRAKE
        call    less
        jr      off
nb:     ld      a,c
        and     IN_GAS
        jr      nz,gas
        ld      a,CAR_COAST
        call    less
        jr      off
gas:    call    top             ; HL: the gear's best
        ex      de,hl
        ld      hl,(_car_speed)
        or      a
        sbc     hl,de
        jr      c,pull
        ld      a,CAR_OVER      ; over the gear's best: the engine holds it back
        call    less
        jr      off
pull:   push    de              ; (the gear's best)
        ld      a,(_car_speed+1)        ; the gear's pull at this speed
        srl     a
        srl     a
        ld      e,a
        ld      a,(_car_gear)
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        or      e
        ld      e,a
        ld      d,0
        ld      hl,caccel
        add     hl,de
        ld      e,(hl)
        ld      hl,(_car_speed)
        add     hl,de
        pop     de              ; and no more than the gear's best
        push    hl
        or      a
        sbc     hl,de
        pop     hl
        jr      c,pulled
        ex      de,hl
pulled: ld      (_car_speed),hl
        ; off the road, the ground holds a fast car back
off:    ld      hl,(_car_lat)
        ld      a,h
        or      a
        jp      m,left
        cp      CAR_OFFEDGE+1
        jr      nc,drag
        cp      CAR_OFFEDGE
        jr      nz,on
        ld      a,l
        or      a
        jr      z,on
        jr      drag
left:   cp      256-CAR_OFFEDGE
        jr      nc,on
drag:   ld      hl,CAR_OFFTOP
        ld      de,(_car_speed)
        or      a
        sbc     hl,de
        jr      nc,on
        ld      a,CAR_OFFDRAG
        call    less
on:     ; across: d = wheel * turn[v >> 8] >> 1 - bend * cent[v >> 8]
        ld      a,(_car_speed+1)
        ld      c,a             ; C: the speed's high byte
        ld      e,a
        ld      d,0
        ld      hl,cturn
        add     hl,de
        ld      e,(hl)          ; DE: the turn at this speed
        ld      hl,0
        ld      a,(_car_wheel)
        or      a
        jp      p,wp
        neg
wp:     jr      z,half
        ld      b,6             ; |wheel| times turn, a bit of the wheel at a time
wm:     srl     a
        jr      nc,wn
        add     hl,de
wn:     sla     e
        rl      d
        djnz    wm
        ld      a,(_car_wheel)
        or      a
        jp      p,half
        ex      de,hl
        ld      hl,0
        or      a
        sbc     hl,de
half:   sra     h               ; halved, the sign kept
        rr      l
        ld      a,(bend)
        or      a
        jr      z,sum
        push    hl
        ld      e,c             ; DE: the throw of a bend at this speed
        ld      d,0
        ld      hl,ccent
        add     hl,de
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        pop     hl
        ld      a,(bend)
        or      a
        jp      m,adds
        ld      b,a             ; a bend to the right throws the car left
bm:     or      a
        sbc     hl,de
        djnz    bm
        jr      sum
adds:   neg
        ld      b,a
ba:     add     hl,de
        djnz    ba
sum:    ex      de,hl           ; DE: d
        ld      hl,(_car_lat)
        ld      a,h             ; (which side it was on, if the sum is past sixteen bits)
        or      a
        adc     hl,de
        jp      pe,past
        ld      a,h
        cp      $7F
        jr      nz,side
        ld      a,l
        or      a
        jr      z,side
high:   ld      hl,CAR_LATMAX*256       ; no further right than CAR_LATMAX
        jr      side
past:   or      a
        jp      p,high
        ld      h,$80
side:   ld      a,h
        cp      $80
        jr      nz,lat
        ld      hl,(256-CAR_LATMAX)*256 ; nor left
lat:    ld      (_car_lat),hl
        ; along
        ld      hl,(_car_frac)
        ld      de,(_car_speed)
        add     hl,de
        ld      (_car_frac),hl
        ret     nc
        ld      hl,(_car_slice)
        inc     hl
        ld      de,(_road_slices)
        or      a
        sbc     hl,de
        jr      z,lap
        add     hl,de
        ld      (_car_slice),hl
        ret
lap:    ld      (_car_slice),hl ; (nothing: the lap's first)
        ld      hl,_car_laps
        inc     (hl)
        ret
