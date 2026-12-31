;
; car.s -- the car: server/internal/car's model, step for step. One step is
; a sixtieth of a second on every machine; the tables are the server's own
; (gen/atari/tables.s), and tools/atarisim's check holds this to the Go.
;
;       gears   up and down, one a push
;       wheel   follows the stick, and comes back faster than it goes
;       speed   the brakes, the gear's pull by speed, the engine's hold
;               over the gear's best, the drag of the ground off the road
;       across  the wheel moves it by the speed (to a point), the bend
;               throws it outward by the speed's square
;       along   the speed
;
        .export _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _car_laps
        .export _in_steer, _in_flags
        .import ctop_lo, ctop_hi, caccel, cturn, ccent_lo, ccent_hi
        .import _road_slices
        .importzp ptr1, tmp1, tmp2, tmp3, tmp4

        .include "hw.inc"
        FARX    _car_step
        .include "tables.inc"

IN_GAS   = 1
IN_BRAKE = 2
IN_UP    = 4
IN_DOWN  = 8

        .zeropage
_car_slice: .res 2
_car_frac:  .res 2
_car_speed: .res 2
_car_lat:   .res 2      ; signed: 256ths of a unit, 64 units the road's edge
_car_wheel: .res 1      ; signed, -32 to 32
_car_gear:  .res 1
_car_wreck: .res 1
_car_laps:  .res 1
_in_steer:  .res 1      ; where the wheel is wanted
_in_flags:  .res 1      ; IN_*
bend:   .res 1
d:      .res 2

        SEG_RACE

; v (the speed) -= A, and no lower than nothing
less:   sta     tmp1
        sec
        lda     _car_speed
        sbc     tmp1
        sta     _car_speed
        lda     _car_speed+1
        sbc     #0
        sta     _car_speed+1
        bcs     @x
        lda     #0
        sta     _car_speed
        sta     _car_speed+1
@x:     rts

; void car_step(void)
_car_step:
        ; the bend of the road where the car is
        clc
        lda     _car_slice
        adc     #<TRACK
        sta     ptr1
        lda     _car_slice+1
        adc     #>TRACK
        sta     ptr1+1
        ldy     #0
        lda     (ptr1),y
        and     #$0F
        sec
        sbc     #7
        sta     bend
        ; the gears
        lda     _in_flags
        and     #IN_UP
        beq     @nu
        lda     _car_gear
        cmp     #3
        bcs     @nu
        inc     _car_gear
@nu:    lda     _in_flags
        and     #IN_DOWN
        beq     @nd
        lda     _car_gear
        beq     @nd
        dec     _car_gear
@nd:    ; the wheel: 3 a step toward the stick, 4 when that is back toward the middle
        ldx     #3
        lda     _in_steer
        beq     @four
        bmi     @wl
        lda     _car_wheel      ; the stick is right: back, if the wheel is not
        beq     @four
        bmi     @four
        bpl     @rate
@wl:    lda     _car_wheel      ; the stick is left
        beq     @rate
        bmi     @rate
@four:  ldx     #4
@rate:  stx     tmp1
        lda     _car_wheel
        sec
        sbc     _in_steer
        beq     @held
        bmi     @more
        lda     _car_wheel      ; over: down to it, no further
        sec
        sbc     tmp1
        sta     _car_wheel
        sec
        sbc     _in_steer
        bpl     @held
        bmi     @at
@more:  lda     _car_wheel      ; under: up to it
        clc
        adc     tmp1
        sta     _car_wheel
        sec
        sbc     _in_steer
        bmi     @held
        beq     @held
@at:    lda     _in_steer
        sta     _car_wheel
@held:  ; the speed
        lda     _car_wreck
        beq     @drive
        lda     #0              ; a wreck sits
        sta     _car_speed
        sta     _car_speed+1
        sta     _car_wheel
        dec     _car_wreck
        bne     @off
        sta     _car_lat        ; ...and is put back on the road
        sta     _car_lat+1
        beq     @off
@drive: lda     _in_flags
        and     #IN_BRAKE
        beq     @nb
        lda     #CAR_BRAKE
        jsr     less
        jmp     @off
@nb:    lda     _in_flags
        and     #IN_GAS
        bne     @gas
        lda     #CAR_COAST
        jsr     less
        jmp     @off
@gas:   ldx     _car_gear
        lda     _car_speed
        cmp     ctop_lo,x
        lda     _car_speed+1
        sbc     ctop_hi,x
        bcc     @pull
        lda     #CAR_OVER       ; over the gear's best: the engine holds it back
        jsr     less
        jmp     @off
@pull:  lda     _car_speed+1    ; the gear's pull at this speed
        lsr     a
        lsr     a
        sta     tmp1
        txa
        asl     a
        asl     a
        asl     a
        asl     a
        ora     tmp1
        tay
        clc
        lda     _car_speed
        adc     caccel,y
        sta     _car_speed
        bcc     @top
        inc     _car_speed+1
@top:   lda     _car_speed      ; and no more than the gear's best
        cmp     ctop_lo,x
        lda     _car_speed+1
        sbc     ctop_hi,x
        bcc     @off
        lda     ctop_lo,x
        sta     _car_speed
        lda     ctop_hi,x
        sta     _car_speed+1
        ; off the road, the ground holds a fast car back
@off:   lda     _car_lat+1
        bmi     @left
        cmp     #CAR_OFFEDGE+1
        bcs     @drag
        cmp     #CAR_OFFEDGE
        bne     @on
        lda     _car_lat
        beq     @on
        bne     @drag
@left:  cmp     #256-CAR_OFFEDGE
        bcs     @on
@drag:  lda     #<CAR_OFFTOP
        cmp     _car_speed
        lda     #>CAR_OFFTOP
        sbc     _car_speed+1
        bcs     @on
        lda     #CAR_OFFDRAG
        jsr     less
@on:    ; across: d = wheel * turn[v >> 8] >> 1 - bend * cent[v >> 8]
        ldy     _car_speed+1
        lda     cturn,y
        sta     tmp2
        lda     #0
        sta     d
        sta     d+1
        lda     _car_wheel
        bpl     @wp
        eor     #$FF
        clc
        adc     #1
@wp:    beq     @half
        sta     tmp1            ; |wheel| times turn, a bit of the wheel at a time
        lda     #0
        sta     tmp3
        ldx     #6
@wm:    lsr     tmp1
        bcc     @wn
        clc
        lda     d
        adc     tmp2
        sta     d
        lda     d+1
        adc     tmp3
        sta     d+1
@wn:    asl     tmp2
        rol     tmp3
        dex
        bne     @wm
        lda     _car_wheel
        bpl     @half
        sec
        lda     #0
        sbc     d
        sta     d
        lda     #0
        sbc     d+1
        sta     d+1
@half:  lda     d+1             ; halved, the sign kept
        cmp     #$80
        ror     d+1
        ror     d
        lda     bend
        beq     @sum
        bpl     @bp
        eor     #$FF
        clc
        adc     #1
@bp:    tax
@bm:    lda     bend
        bmi     @add
        sec                     ; a bend to the right throws the car left
        lda     d
        sbc     ccent_lo,y
        sta     d
        lda     d+1
        sbc     ccent_hi,y
        sta     d+1
        jmp     @bn
@add:   clc
        lda     d
        adc     ccent_lo,y
        sta     d
        lda     d+1
        adc     ccent_hi,y
        sta     d+1
@bn:    dex
        bne     @bm
@sum:   clc
        lda     _car_lat
        adc     d
        sta     tmp1
        lda     _car_lat+1
        adc     d+1
        bvc     @fits
        lda     _car_lat+1      ; past what sixteen bits hold: the far edge on that side
        bmi     @low
        bpl     @high
@fits:  cmp     #$7F
        bne     @n
        ldx     tmp1
        beq     @n
@high:  lda     #0              ; no further right than CAR_LATMAX
        sta     tmp1
        lda     #CAR_LATMAX
        bne     @n
@low:   lda     #$80
@n:     cmp     #$80
        bne     @lat
        lda     #0              ; nor left
        sta     tmp1
        lda     #256-CAR_LATMAX
@lat:   sta     _car_lat+1
        lda     tmp1
        sta     _car_lat
        ; along
        clc
        lda     _car_frac
        adc     _car_speed
        sta     _car_frac
        lda     _car_frac+1
        adc     _car_speed+1
        sta     _car_frac+1
        bcc     @x
        inc     _car_slice
        bne     @s
        inc     _car_slice+1
@s:     lda     _car_slice
        cmp     _road_slices
        bne     @x
        lda     _car_slice+1
        cmp     _road_slices+1
        bne     @x
        lda     #0
        sta     _car_slice
        sta     _car_slice+1
        inc     _car_laps
@x:     rts
