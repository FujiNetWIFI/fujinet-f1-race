;
; run.s -- the race on the NES, a frame at a time: the pad, the cars'
; steps, the rows and the sprites into the set that is being made, the
; clock and the speed in the words, the server's moments taken apart as
; they come and our own word sent. race_run goes round and round and comes
; back to C (drive.c) only for what is rare: a frame from the server that
; is not a moment, a moment that changes the phase, the lamps, our place
; or our laps, the green, a thing beside the road to hit, SELECT, and once
; a second for the link's housekeeping. (The 7800's run.s is the same game
; against another display; this is made from it.)
;
; A frame: what has come from the link; the pad and the cars' steps, as
; many as sixtieths of a second have gone by; the eye and the sky, the
; rows (road.s, in its bank), the sprites (sprites.s, in its own), the
; words; then the set is given to the display (crt0.s: the blank's
; interrupt puts it on) and the next is begun in the third set at once.
; The timed loop has the CPU for the road's 112 lines of every frame: the
; program is what is left.
;
        .export _race_ctl, _race_steps, _race_touched, _race_hold, _race_drawn, _race_mine
        .export _green, _clk_min, _clk_sec, _clk_60, _clk_on, _car_steps, _run_len, _run_heard, _run_every
        .export _auto_gas, _run_spare
        .import _race_ticks, _disp_go, _disp_busy, _road_pre, _road_rows, _spr_frame, _hud, snd_pitch
        .importzp _pad_now, _hud_new
        .import _others_step
        .import _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        .import _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        .importzp _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck
        .importzp _in_steer, _in_flags
        .importzp ptr1, tmp1, tmp2, tmp3
.ifndef TEST_NO_NET
        .import _ns_frame, _ns_send, _ns_fbuf, _ns_tbuf, _ns_taken, _ns_budget, _ns_idle
        .import _snap, _net_bad, _net_credited
.endif
.ifdef RIG_AUTO
        .import _race_auto, _rig_stick
.endif

        .include "nes.inc"
        .export _race_run, _run_init, _run_pose
        .import _car_step
        .include "tables.inc"

RUN_FRAME = 1           ; (race.h has the same)
RUN_KEY   = 2
RUN_TICK  = 3
RUN_PHASE = 4
RUN_GO    = 5
RUN_HIT   = 6
RUN_GAS   = 7
RACE_GO   = 1
RACE_HOME = 2
RACE_RIDE = 4
RACE_TOUCH = 8
DO_GAS    = 1
DO_BRAKE  = 2
DO_UP     = 4
DO_DOWN   = 8
STEER_MAX = 32
SAY_EVERY = 6           ; steps between our words to the server
LINK_BYTES = 32         ; bytes from the server taken apart a frame: a moment of four cars is 44, so two frames.
                        ; (It is after the frame is made, and until a read's bytes are all taken apart
                        ; the mailbox launches nothing, our own frames' write with the rest.)
MAX_CARS  = 4           ; (plat.h has the same)
G_PHASE   = 2           ; a moment's bytes (proto.h)
G_GREEN   = 3
G_PLACE   = 8
G_LAPS    = 9
G_NCARS   = 12
G_CARS    = 13
G_CAR     = 7
PH_QLIGHTS = 1
PH_LIGHTS = 4
DIGIT   = '0' + 32      ; a digit's tile (the font is at 64: gen/nes)
SPACE   = ' ' + 32

        .bss
_race_ctl:     .res 1   ; RACE_*
_race_steps:   .res 1   ; steps the last frame took
_race_touched: .res 1   ; ...and whether ours ran into another in them
_race_hold:    .res 1   ; (a rig's: the cars stand)
_race_drawn:   .res 2   ; frames made (the rigs count them against the display's)
_race_mine:    .res 1   ; our seat, left out of the moments' cars ($FF: we watch)
_green:        .res 2   ; steps until the lamps go green ($FFFF: not counting)
_clk_min:      .res 1   ; our clock
_clk_sec:      .res 1
_clk_60:       .res 1
_clk_on:       .res 1
_car_steps:    .res 2   ; our car's steps, in all
_run_len:      .res 1   ; RUN_FRAME: the frame's length
_run_heard:    .res 1   ; a frame has come since C last asked
_run_every:    .res 1   ; RUN_TICK comes when the count of frames has none of these bits (63: every 64th)
_auto_gas:     .res 1   ; 1: the throttle is on unless the brake is (as a one-button machine's)
_run_spare: .res 2      ; (the rigs': turns of the wait for the set to be shown, in all)
pend:   .res 1          ; what the frame just made has for C
fpend:  .res 1          ; ...and a frame from the server that is C's: it is in the buffer still
tick_due: .res 1        ; C's once-a-second turn is owed
tickn:  .res 1
left:   .res 1
held:   .res 1
sw:     .res 1          ; START and SELECT, as they were
hudn:   .res 1
gear:   .res 1          ; the gear the screen shows
say_in: .res 1
say_due: .res 1
at:     .res 2          ; the slice our car was last seen on
seen:   .res 3          ; the last moment's phase and lamps, place, laps
count:  .res 1
took:   .res 1          ; bytes from the server taken apart this frame
; two digits of 0 to 59, and the hundredths that a sixtieth is: tables,
; made at start-up
t10:    .res 60
t1:     .res 60
h10:    .res 60
h1:     .res 60

        SEG_RACE

; void run_init(void): the digits' tables
_run_init:
        ldx     #0
        ldy     #0              ; the tens
        stx     tmp1            ; the units
        stx     tmp2            ; hundredths: five thirds of a sixtieth
        stx     tmp3            ; ...and the thirds left over
@n:     tya
        ora     #DIGIT
        sta     t10,x
        lda     tmp1
        ora     #DIGIT
        sta     t1,x
        txa
        pha
        tya
        pha
        lda     tmp2            ; the hundredths' two digits
        ldy     #0
@d:     cmp     #10
        bcc     @u
        sbc     #10
        iny
        bne     @d
@u:     ora     #DIGIT
        sta     h1,x
        tya
        ora     #DIGIT
        sta     h10,x
        pla
        tay
        pla
        tax
        inc     tmp1
        lda     tmp1
        cmp     #10
        bcc     @h
        lda     #0
        sta     tmp1
        iny
@h:     inc     tmp2            ; a sixtieth on: a hundredth and two thirds
        clc
        lda     tmp3
        adc     #2
        cmp     #3
        bcc     @f
        sbc     #3
        inc     tmp2
@f:     sta     tmp3
        inx
        cpx     #60
        bne     @n
        lda     #63
        sta     _run_every
        lda     #1
        sta     _auto_gas
        rts

; void run_pose(void): the race's screen is put up (race.c)
_run_pose:
        lda     #0
        sta     tick_due
        sta     fpend
        sta     pend
        lda     #$FF
        sta     gear
        rts

; uint8_t race_run(void): frames, until there is something for C (RUN_*)
_race_run:
        lda     fpend           ; a frame from the server, still owed to C
        beq     @nof
        ldx     #0
        stx     fpend
        rts
@nof:   lda     pend
        beq     @not
        ldx     #0
        stx     pend
        rts
@not:   lda     tick_due        ; (its once-a-second turn)
        beq     frame
        lda     #0
        sta     tick_due
        lda     #RUN_TICK
        ldx     #0
        rts

; ---- a frame -----------------------------------------------------------------
; A frame's work is in this order for the timed loop's sake: it does the
; sums of the set it is given only if it is given before the road's first
; line, and the blank shows a set only if it is handed over before then
; too. So the car's steps and the rows' slices come first, then the
; sprites of the set before; and what can be late without a frame shown
; twice comes after: what is in sight, the link, the words.
frame:
        ; The loop's sums of the set given to it last, and the set handed
        ; over before that on the screen: both waited for, and the link has
        ; its turn meanwhile.
wait:   jsr     _disp_busy
        beq     keys
        inc     _run_spare      ; (the rigs': turns of this wait are a frame's time to spare)
        bne     @idle
        inc     _run_spare+1
@idle:
.ifndef TEST_NO_NET
        jsr     _ns_idle
.endif
        jmp     wait

keys:   lda     _pad_now            ; SELECT leaves, START hands the throttle over
        and     #PAD_SELECT | PAD_START
        tax
        eor     sw
        stx     sw
        and     sw              ; (those just pressed)
        tax
        and     #PAD_SELECT
        beq     @sel
        lda     #RUN_KEY
        ldx     #0
        rts
@sel:   txa
        beq     @no
        lda     _auto_gas
        eor     #1
        sta     _auto_gas
        lda     #RUN_GAS
        sta     pend
@no:    inc     tickn           ; (C's turn is due: it is given when the frame is made)
        lda     tickn
        and     _run_every
        bne     drive
        inc     tick_due

; the stick, and the cars' steps
drive:  jsr     stick
        jsr     _race_ticks
        ldx     _race_hold
        beq     @n
        lda     #0
@n:     sta     _race_steps
        sta     left
        lda     #0
        sta     _race_touched
        lda     left
        beq     @stood
@step:  lda     _race_ctl
        lsr     a               ; RACE_GO
        bcc     @stand
        jsr     _car_step
@stand: lda     _race_ctl
        and     #RACE_TOUCH
        jsr     _others_step
        ora     _race_touched
        sta     _race_touched
        lda     _in_flags
        and     #DO_GAS | DO_BRAKE
        sta     _in_flags
        dec     left
        bne     @step
@stood: lda     _race_ctl       ; watching: from the first of the others
        and     #RACE_RIDE
        beq     @own
        lda     _o_n
        beq     @own
        lda     _o_slice_lo
        sta     _car_slice
        lda     _o_slice_hi
        sta     _car_slice+1
        lda     _o_frac_lo
        sta     _car_frac
        lda     _o_frac_hi
        sta     _car_frac+1
        lda     #0
        sta     _car_lat
        lda     _o_lat
        sta     _car_lat+1
        lda     _o_speed_lo
        sta     _car_speed
        lda     _o_speed_hi
        sta     _car_speed+1
        lda     _o_wheel
        sta     _car_wheel
@own:   jsr     upkeep

; The picture, into the set that is being made: the rows' slices, and the
; slide at the eye; the timed loop does the sums from there. Then the
; sprites of the set it did them for last, which is the next frame's; and
; what is in sight now (sprites.s).
        jsr     _road_pre
        jsr     _road_rows      ; (in a bank of its own: tools/nes/far.txt)
        jsr     _disp_go
        jsr     _spr_frame      ; (in a bank of its own)
        inc     _race_drawn
        bne     link
        inc     _race_drawn+1

; what has come from the server
link:
.ifndef TEST_NO_NET
        lda     #0
        sta     took
@more:  lda     fpend           ; a frame C has not had yet is still in the buffer
        bne     linked
        lda     #LINK_BYTES
        sec
        sbc     took
        bcc     quiet
        beq     quiet
        sta     _ns_budget
        lda     _ns_taken
        pha
        jsr     _ns_frame
        tay
        pla                     ; (count what this call took against the frame's ration)
        eor     #$FF
        sec
        adc     _ns_taken
        clc
        adc     took
        sta     took
        tya
        cmp     #0
        beq     quiet
        cmp     #255
        bne     @got
        inc     _net_bad
        jmp     @more
@got:   sta     _run_len
        lda     #1
        sta     _run_heard
        lda     _ns_fbuf
        cmp     #'g'
        beq     @mom
        lda     #RUN_FRAME      ; (C's: no more is taken until it has had it)
        sta     fpend
        bne     linked            ; (always)
@mom:   jsr     moment
        bcc     @more
        lda     #RUN_PHASE
        sta     fpend
        bne     linked            ; (always)
        ; what we have taken, every 48 bytes
quiet:  sec
        lda     _ns_taken
        sbc     _net_credited
        cmp     #48
        bcc     linked
        lda     #'C'
        sta     _ns_tbuf
        lda     _ns_taken
        sta     _ns_tbuf+1
        pha
        lda     #2
        jsr     _ns_send
        tax
        pla
        cpx     #0
        beq     linked            ; (no room: next frame)
        sta     _net_credited
.endif
linked:
.ifndef TEST_NO_NET
        lda     say_due
        beq     @said
        jsr     say
@said:
.endif
        jsr     words
        jmp     _race_run

stick:  lda     _pad_now
        and     #PAD_UP | PAD_DOWN | PAD_LEFT | PAD_RIGHT
        tax                     ; 8 up, 4 down, 2 left, 1 right
        ldy     #0
        and     #PAD_LEFT
        beq     @nl
        ldy     #<(-STEER_MAX)
@nl:    txa
        and     #PAD_RIGHT
        beq     @nr
        ldy     #STEER_MAX
@nr:    sty     _in_steer
        ; the buttons: A is the brake; B the throttle, unless that is on by itself
        ldy     #0
        lda     _auto_gas
        bne     @on
        bit     _pad_now
        bvc     @off            ; (PAD_B)
@on:    ldy     #DO_GAS
@off:   bit     _pad_now
        bpl     @gas            ; (PAD_A)
        ldy     #DO_BRAKE
@gas:   sty     tmp1
        txa                     ; a push that was not there the last frame: up is a gear down, down a gear up
        eor     held
        stx     held
        and     held
        tax
        and     #PAD_UP
        beq     @nf
        lda     tmp1
        ora     #DO_DOWN
        sta     tmp1
@nf:    txa
        and     #PAD_DOWN
        beq     @nb
        lda     tmp1
        ora     #DO_UP
        sta     tmp1
@nb:    lda     _race_ctl       ; its race is run: the brakes
        and     #RACE_HOME
        beq     @free
        lda     #0
        sta     _in_steer
        lda     #DO_BRAKE
        sta     tmp1
@free:  lda     tmp1
        sta     _in_flags
.ifdef RIG_AUTO
        lda     _race_auto      ; (a rig's build: hands for the car)
        beq     @x
        jsr     _rig_stick
@x:
.endif
        rts

upkeep: lda     _race_steps
        bne     @some
        rts
@some:  lda     _race_ctl
        lsr     a
        bcs     @going
        lda     _green
        and     _green+1
        cmp     #$FF
        bne     :+
        jmp     @clock
:       sec
        lda     _green
        sbc     _race_steps
        sta     _green
        lda     _green+1
        sbc     #0
        sta     _green+1
        bcc     @go
        ora     _green
        bne     @clock
@go:    lda     #$FF
        sta     _green
        sta     _green+1
        lda     #RUN_GO
        sta     pend
        lda     _race_mine
        bmi     @clock          ; (we watch)
        lda     _race_ctl
        ora     #RACE_GO
        sta     _race_ctl
        lda     #1
        sta     _clk_on
        bne     @clock          ; (always)
@going: clc
        lda     _car_steps
        adc     _race_steps
        sta     _car_steps
        bcc     @say
        inc     _car_steps+1
@say:   sec
        lda     say_in
        sbc     _race_steps
        sta     say_in
        beq     @due
        bcs     @thing
@due:   lda     #SAY_EVERY
        sta     say_in
        lda     #1
        sta     say_due
@thing: lda     _car_slice
        cmp     at
        bne     @moved
        lda     _car_slice+1
        cmp     at+1
        beq     @clock
@moved: lda     _car_slice      ; (race.c marks the slices that have something to hit)
        sta     at
        sta     ptr1
        clc
        lda     _car_slice+1
        sta     at+1
        adc     #>TRACK
        sta     ptr1+1
        ldy     #0
        lda     (ptr1),y
        bpl     @clock
        lda     #RUN_HIT
        sta     pend
@clock: lda     _clk_on
        beq     @x
        clc
        lda     _clk_60
        adc     _race_steps
        cmp     #60
        bcc     @c
        sbc     #60
        inc     _clk_sec
        ldx     _clk_sec
        cpx     #60
        bcc     @c
        ldx     #0
        stx     _clk_sec
        inc     _clk_min
@c:     sta     _clk_60
@x:     rts
        .assert <TRACK = 0, error, "the circuit's table must begin a page"

; the words: the clock every frame, the speed every eighth, the gear when
; it changes
words:  lda     _clk_on
        beq     @speed
        ldx     _clk_60
        lda     h10,x
        sta     _hud + 22
        lda     h1,x
        sta     _hud + 23
        ldx     _clk_sec
        lda     t10,x
        sta     _hud + 19
        lda     t1,x
        sta     _hud + 20
        lda     _clk_min
        cmp     #10
        bcc     @m
        lda     #9
@m:     ora     #DIGIT
        sta     _hud + 17
        lda     _hud_new        ; (the clock's digits: the blank writes them)
        ora     #HUD_CLOCK
        sta     _hud_new
@speed: inc     hudn
        lda     hudn
        and     #3
        bne     :+
        jsr     snd_pitch       ; (the engine's note, every fourth frame)
:       lda     hudn
        and     #7
        beq     :+
        jmp     @gear
:       ; km/h: the speed's 27/1024ths (136.5 is a metre a second): its top
        lda     _car_speed
        asl     a
        sta     tmp1
        lda     _car_speed+1
        rol     a
        asl     tmp1
        rol     a               ; the speed >> 6: under 190
        sta     tmp1            ; n
        lda     #0
        sta     tmp2
        lda     tmp1
        asl     a
        rol     tmp2
        sta     tmp3            ; 2n
        clc
        adc     tmp1
        sta     ptr1            ; 3n
        lda     tmp2
        adc     #0
        sta     ptr1+1
        lda     tmp3            ; 8n
        asl     a
        rol     tmp2
        asl     a
        rol     tmp2
        sta     tmp3
        clc
        adc     ptr1
        sta     ptr1            ; 11n
        lda     tmp2
        adc     ptr1+1
        sta     ptr1+1
        asl     tmp3            ; 16n
        rol     tmp2
        clc
        lda     tmp3
        adc     ptr1
        sta     ptr1            ; 27n
        lda     tmp2
        adc     ptr1+1
        lsr     a
        ror     ptr1
        lsr     a
        ror     ptr1
        lsr     a
        ror     ptr1
        lsr     a
        ror     ptr1
        tay                     ; (the ninth bit)
        lda     ptr1
        ldx     #0              ; hundreds
        cpy     #0
        beq     @h
        clc                     ; 256 and more: two hundreds, and 56 over
        adc     #56
        ldx     #2
@h:     cmp     #100
        bcc     @t
        sbc     #100
        inx
        bne     @h
@t:     ldy     #0              ; tens
@t1:    cmp     #10
        bcc     @o
        sbc     #10
        iny
        bne     @t1
@o:     ora     #DIGIT
        sta     _hud + 35
        lda     _hud_new
        ora     #HUD_SPEED
        sta     _hud_new
        txa
        beq     @lead
        ora     #DIGIT
        sta     _hud + 33
        tya
        ora     #DIGIT
        sta     _hud + 34
        bne     @gear           ; (always)
@lead:  lda     #SPACE          ; no hundreds: a space, and no tens of nothing
        sta     _hud + 33
        tya
        beq     @lt
        ora     #DIGIT
        bne     @lp
@lt:    lda     #SPACE
@lp:    sta     _hud + 34
@gear:  lda     _car_gear
        cmp     gear
        beq     @x
        sta     gear
        clc
        adc     #DIGIT + 1
        sta     _hud + 62
        lda     _hud_new
        ora     #HUD_GEAR
        sta     _hud_new
@x:     rts

.ifndef TEST_NO_NET
say:    lda     #'S'
        sta     _ns_tbuf
        lda     _car_steps
        sta     _ns_tbuf+1
        lda     _car_steps+1
        sta     _ns_tbuf+2
        lda     _car_slice
        sta     _ns_tbuf+3
        lda     _car_slice+1
        sta     _ns_tbuf+4
        lda     _car_frac+1
        sta     _ns_tbuf+5
        lda     _car_lat+1
        sta     _ns_tbuf+6
        lda     _car_speed
        sta     _ns_tbuf+7
        lda     _car_speed+1
        sta     _ns_tbuf+8
        lda     _car_gear
        ldx     _car_wreck
        beq     @nw
        ora     #$08
@nw:    tax
        lda     _in_flags
        and     #DO_BRAKE
        beq     @nb
        txa
        ora     #$04
        tax
@nb:    stx     _ns_tbuf+9
        lda     _car_wheel
        sta     _ns_tbuf+10
        lda     #11
        jsr     _ns_send
        cmp     #0
        beq     @x              ; (no room: the next frame)
        lda     #0
        sta     say_due
@x:     rts

moment: lda     _run_len
        cmp     #1 + G_CARS
        bcs     @ok
        clc
        rts
@ok:    ldx     #G_CARS - 1
@h:     lda     _ns_fbuf+1,x
        sta     _snap,x
        dex
        bpl     @h
        lda     _snap+G_PHASE
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        cmp     #PH_QLIGHTS
        beq     @lamps
        cmp     #PH_LIGHTS
        bne     @cars
@lamps: lda     _snap+G_GREEN
        cmp     _green
        lda     _snap+G_GREEN+1
        sbc     _green+1
        bcs     @cars
        lda     _snap+G_GREEN
        sta     _green
        lda     _snap+G_GREEN+1
        sta     _green+1
@cars:  lda     _snap+G_NCARS
        sta     count
        asl     a
        asl     a
        asl     a
        sec
        sbc     count
        clc
        adc     #1 + G_CARS
        cmp     _run_len
        beq     @all
        bcc     @all
        jmp     @changed        ; cut short: the cars stay as they were
@all:   ldx     #0
        ldy     #0
@car:   dec     count
        bmi     @set
        lda     _ns_fbuf+1+G_CARS,y
        and     #$07
        cmp     _race_mine
        beq     @skip
        cpx     #MAX_CARS
        bcs     @skip
        sta     _o_seat,x
        lda     _ns_fbuf+1+G_CARS,y
        lsr     a
        lsr     a
        lsr     a
        sta     _o_flags,x
        lda     _ns_fbuf+1+G_CARS+1,y
        sta     _o_slice_lo,x
        lda     _ns_fbuf+1+G_CARS+2,y
        sta     _o_slice_hi,x
        lda     #0
        sta     _o_frac_lo,x
        sta     tmp1
        lda     _ns_fbuf+1+G_CARS+3,y
        sta     _o_frac_hi,x
        lda     _ns_fbuf+1+G_CARS+4,y
        sta     _o_lat,x
        lda     _ns_fbuf+1+G_CARS+5,y   ; its speed, a 64th of it
        lsr     a
        ror     tmp1
        lsr     a
        ror     tmp1
        sta     _o_speed_hi,x
        lda     tmp1
        sta     _o_speed_lo,x
        lda     _ns_fbuf+1+G_CARS+6,y
        sta     _o_wheel,x
        inx
@skip:  tya
        clc
        adc     #G_CAR
        tay
        bne     @car            ; (always)
@set:   stx     _o_n
@changed:
        lda     _snap+G_PHASE
        cmp     seen
        bne     @new
        lda     _snap+G_PLACE
        cmp     seen+1
        bne     @new
        lda     _snap+G_LAPS
        cmp     seen+2
        bne     @new
        clc
        rts
@new:   lda     _snap+G_PHASE
        sta     seen
        lda     _snap+G_PLACE
        sta     seen+1
        lda     _snap+G_LAPS
        sta     seen+2
        sec
        rts
.endif
