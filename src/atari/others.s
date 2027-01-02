;
; others.s -- the other cars between the server's moments: each goes on at
; the speed the last moment gave it, a step a sixtieth of a second; and
; ours may run into the back of one (server/internal/car's Touch: within
; 0.6 of a slice behind it, within 22 across, and faster: then ours is
; slowed to seven eighths of the other's speed and knocked 3 aside).
;
        .export _others_step
        .export _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        .export _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        .import _road_slices
        .importzp _car_slice, _car_frac, _car_speed, _car_lat, _car_wreck
        .importzp tmp1, tmp2, tmp3, tmp4

        .include "tables.inc"

.if .defined(__ATARI7800__) .or .defined(APPLE2GS)
MAX_CARS = 7
.else
MAX_CARS = 4
.endif
TOUCH_LONG = 39322
TOUCH_WIDE = 22

        .bss
_o_n:        .res 1
_o_seat:     .res MAX_CARS
_o_flags:    .res MAX_CARS
_o_slice_lo: .res MAX_CARS
_o_slice_hi: .res MAX_CARS
_o_frac_lo:  .res MAX_CARS
_o_frac_hi:  .res MAX_CARS
_o_speed_lo: .res MAX_CARS
_o_speed_hi: .res MAX_CARS
_o_lat:      .res MAX_CARS      ; signed: 64 the road's edge
_o_wheel:    .res MAX_CARS
touch:  .res 1
hit:    .res 1

        .include "hw.inc"
        SEG_RACE

; uint8_t __fastcall__ others_step(uint8_t touch)
_others_step:
        sta     touch
        lda     #0
        sta     hit
        ldx     _o_n
        bne     car
        tax
        rts
next:   txa
        bne     car
        lda     hit
        ldx     #0
        rts
car:    dex
        clc
        lda     _o_frac_lo,x
        adc     _o_speed_lo,x
        sta     _o_frac_lo,x
        lda     _o_frac_hi,x
        adc     _o_speed_hi,x
        sta     _o_frac_hi,x
        bcc     @same
        inc     _o_slice_lo,x
        bne     @w
        inc     _o_slice_hi,x
@w:     lda     _o_slice_lo,x
        cmp     _road_slices
        bne     @same
        lda     _o_slice_hi,x
        cmp     _road_slices+1
        bne     @same
        lda     #0              ; round the lap
        sta     _o_slice_lo,x
        sta     _o_slice_hi,x
@same:  lda     touch
        beq     @out
        lda     _car_wreck
        beq     @alive
@out:   jmp     next
@alive:
        sec                     ; (a slice or two from ours at the most: else it is not near, lap's end or no)
        lda     _o_slice_lo,x
        sbc     _car_slice
        cmp     #2
        bcc     @close
        cmp     #$FF
        bcc     @far
@close: jmp     @look
@far:   ; ...unless ours is at the lap's end and it is at its beginning
        lda     _o_slice_hi,x
        ora     _o_slice_lo,x
        beq     @look
        jmp     next
@look:
        ; how far in front of ours it is: its fraction less ours, and its
        ; slice less ours less the borrow, which must be 0 (or the lap)
        sec
        lda     _o_frac_lo,x
        sbc     _car_frac
        sta     tmp1
        lda     _o_frac_hi,x
        sbc     _car_frac+1
        sta     tmp2
        lda     _o_slice_lo,x
        sbc     _car_slice
        sta     tmp3
        lda     _o_slice_hi,x
        sbc     _car_slice+1
        sta     tmp4
        ora     tmp3
        beq     @near
        clc
        lda     tmp3
        adc     _road_slices
        sta     tmp3
        lda     tmp4
        adc     _road_slices+1
        ora     tmp3
        beq     @near
        jmp     next
@near:  lda     tmp1
        ora     tmp2
        beq     @no
        lda     tmp1
        cmp     #<TOUCH_LONG
        lda     tmp2
        sbc     #>TOUCH_LONG
        bcc     @in
@no:    jmp     next
@in:
        ; across: ours less its, under 22 either way
        sec
        lda     _car_lat+1
        sbc     _o_lat,x
        bvs     @no
        sta     tmp3            ; (its sign: which way ours is knocked)
        clc
        adc     #TOUCH_WIDE
        cmp     #2 * TOUCH_WIDE
        bcs     @no
        tay
        bne     @wide
        lda     _car_lat        ; (22 to the left of it, less a fraction)
        beq     @no
@wide:  lda     _o_speed_lo,x   ; and ours the faster
        cmp     _car_speed
        lda     _o_speed_hi,x
        sbc     _car_speed+1
        bcs     @no
        ; ours is slowed to its speed less an eighth
        lda     _o_speed_hi,x
        sta     tmp2
        lda     _o_speed_lo,x
        lsr     tmp2
        ror     a
        lsr     tmp2
        ror     a
        lsr     tmp2
        ror     a
        sta     tmp1
        sec
        lda     _o_speed_lo,x
        sbc     tmp1
        sta     _car_speed
        lda     _o_speed_hi,x
        sbc     tmp2
        sta     _car_speed+1
        ; and knocked aside, no further than the car may go
        lda     tmp3
        bmi     @left
        lda     _car_lat+1
        bmi     @r
        cmp     #CAR_LATMAX - 3
        bcc     @r
        lda     #0
        sta     _car_lat
        lda     #CAR_LATMAX
        bne     @put            ; (always)
@r:     clc
        adc     #3
        bne     @put
@left:  lda     _car_lat+1
        bpl     @l
        cmp     #<(-CAR_LATMAX + 3)
        bcs     @l
        lda     #0
        sta     _car_lat
        lda     #<(-CAR_LATMAX)
        bne     @put            ; (always)
@l:     sec
        sbc     #3
@put:   sta     _car_lat+1
        lda     #1
        sta     hit
        jmp     next
