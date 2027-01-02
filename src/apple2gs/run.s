;
; run.s -- the race on the IIgs, a frame at a time: the keys and the stick,
; the cars' steps, the picture, the clock and the speed in the words, the
; server's moments taken apart as they come and our own word sent. race_run
; goes round and round and comes back to C (drive.c) only for what is rare:
; a frame from the server that is not a moment, a moment that changes the
; phase, the lamps, our place or our laps, the green, a thing beside the
; road to hit, ESC, and once a second for the link's housekeeping. (The
; Atari's run.s is the same game against another display. This is 6502
; code, as its is; the picture is the engine's, in bank 1.)
;
; A frame: the engine draws, from the blank's start; the words; the link,
; whose calls hold the machine for as long as they last; then the keys and
; the cars' steps, and the engine reckons the next picture.
;
.ifdef APPLE2GS
        .setcpu "65816"
.endif
        .export _race_run, _run_init, _run_pose
        .export _race_ctl, _race_steps, _race_touched, _race_hold, _race_drawn, _race_mine
        .export _green, _clk_min, _clk_sec, _clk_60, _clk_on, _car_steps, _run_len, _run_heard, _run_every
        .export _auto_gas, _revs_on
        .import _car_step, _others_step, _plat_ticks, _joy_read, _joy_on, _joy_cx, _joy_cy, snd_pitch
        .import _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        .import _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel, _frame_count
        .import revs_at
        .importzp _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck
        .importzp _in_steer, _in_flags, _joy_x, _joy_y, _btn_latch, _btn_use
        .importzp ptr1, tmp1, tmp2, tmp3
.ifndef TEST_NO_NET
        .import _nst_poll, _nst_frame, _nst_send, _nst_buf, _nst_tbuf, _nst_taken
        .import _snap, _net_bad, _net_credited
_ns_fbuf = _nst_buf
_ns_tbuf = _nst_tbuf
_ns_send = _nst_send
.endif

; the engine: the next picture reckoned; the one reckoned drawn
.macro  THINK
.ifdef APPLE2GS
        lda     #E_THINK
        jsr     _gs_call
.else
        jsr     _eng_think
.endif
.endmacro
.macro  DRAW
.ifdef APPLE2GS
        lda     #E_DRAW         ; (it waits for the blank)
        jsr     _gs_call
.else
        jsr     _eng_draw
        jsr     clk_worked
.endif
.endmacro
.ifdef RIG_AUTO
        .import _race_auto, _rig_stick
        .export _rig_stop
.endif
.ifdef APPLE2GS
        .import _gs_call
        .include "gs.inc"
.else                           ; (the other Apple IIs: src/apple2)
        .include "hwa2.inc"
        .import _eng_think, _eng_draw, _eng_pose, _eng_turn, draw_page, clk_server, clk_start, clk_worked, _machine, _clk_mode, _frame_tick, rows_done
.endif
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
.ifdef APPLE2GS
MAX_CARS  = 7           ; (plat.h has the same)
.else
MAX_CARS  = 4
.endif
G_PHASE   = 2           ; a moment's bytes (proto.h)
G_GREEN   = 3
G_PLACE   = 8
G_LAPS    = 9
G_NCARS   = 12
G_CARS    = 13
G_CAR     = 7
PH_QLIGHTS = 1
PH_LIGHTS = 4
E_THINK = 0             ; (gs.h)
E_DRAW  = 2
KBD     := $C000
KBDSTRB := $C010        ; (bit 7: a key is down)
BUTN0   := $C061
BUTN1   := $C062
JOY_DEAD = 3            ; the stick's rest: so many of its counts either way
G_REVS  = 67
DIGIT   = 16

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
_run_every:    .res 1   ; RUN_TICK comes every 64 sixtieths (0: every frame, for the rigs)
_auto_gas:     .res 1   ; 1: the throttle is on unless the brake is (as a one-button machine's)
_revs_on:      .res 1   ; the revs are shown (no lamps, no word in their place)
pend:   .res 1          ; what the frame just made has for C
fpend:  .res 1          ; ...and a frame from the server that is C's: it is in the buffer still
tickn:  .res 1          ; sixtieths since C's last turn
left:   .res 1
held:   .res 1
hudn:   .res 1
say_in: .res 1
say_due: .res 1
at:     .res 2          ; the slice our car was last seen on
seen:   .res 3          ; the last moment's phase and lamps, place, laps
count:  .res 1
kdir:   .res 1          ; what the keys hold: the wheel,
kbrake: .res 1          ; the brakes,
.ifndef APPLE2GS
akd:    .res 1          ; the machine has said that a key is held
kat:    .res 1          ; when the last was pushed
.endif
kgear:  .res 1          ; a gear pushed this frame (DO_*),
klast:  .res 1          ; and the last key, until every key is let go
jdir:   .res 1          ; the stick's wheel
jgear:  .res 1          ; ...1 forward, 2 back
jskip:  .res 1
.ifdef RIG_AUTO
_rig_stop: .res 1
.endif

; two digits of 0 to 59, and the hundredths that a sixtieth is: tables,
; made at start-up
t10:    .res 60
t1:     .res 60
h10:    .res 60
h1:     .res 60

        .segment "CODE"

; void run_init(void): the digits' tables
_run_init:
        ldx     #0
        ldy     #0              ; the tens
        stx     tmp1            ; the units
        stx     tmp2            ; hundredths: five thirds of a sixtieth
        stx     tmp3            ; ...and the thirds left over
@n:     tya
        clc
        adc     #G_YELLOW
        sta     t10,x
        lda     tmp1
        clc
        adc     #G_YELLOW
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
@u:     clc
        adc     #G_YELLOW
        sta     h1,x
        tya
        clc
        adc     #G_YELLOW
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

; void run_pose(void): the race's screen is put up (race.c): its first
; picture is reckoned
_run_pose:
        lda     #0
        sta     fpend
        sta     pend
        sta     tickn
        sta     kdir
        sta     kbrake
        sta     kgear
        sta     klast
        sta     jdir
        sta     jgear
        jsr     _plat_ticks     ; (what has gone by until now is not the race's)
.ifndef APPLE2GS
        jsr     clk_start
.endif
        jsr     pose
        THINK
        rts

; uint8_t race_run(void): frames, until there is something for C (RUN_*)
_race_run:
        ldx     #0
        lda     fpend           ; a frame from the server first
        beq     :+
        stx     fpend
        rts
:       lda     pend
        beq     frame
        stx     pend
        rts

frame:
.ifdef RIG_AUTO
:       lda     _rig_stop       ; (a rig's build: a whole picture, to be looked at)
        bne     :-
.endif
        DRAW
        inc     _race_drawn
        bne     :+
        inc     _race_drawn+1
:       jsr     words
        jsr     snd_pitch
.ifndef TEST_NO_NET
        lda     say_due
        beq     :+
        jsr     say
:       jsr     _nst_poll       ; (the link's bytes, if it is time to ask for them)
link:   jsr     _nst_frame
        cmp     #0
        beq     quiet
        cmp     #255
        bne     @got
        inc     _net_bad
        jmp     link
@got:   sta     _run_len
        lda     #1
        sta     _run_heard
        lda     _ns_fbuf
        cmp     #'g'
        beq     @mom
        lda     #RUN_FRAME      ; (C's: it is taken before the next is)
        sta     fpend
        bne     keys            ; (always)
@mom:   jsr     moment
        bcc     link
        lda     #RUN_PHASE
        sta     fpend
        bne     keys            ; (always)
        ; what we have taken, every 48 bytes
quiet:  sec
        lda     _nst_taken
        sbc     _net_credited
        cmp     #48
        bcc     keys
        lda     #'C'
        sta     _ns_tbuf
        lda     _nst_taken
        sta     _ns_tbuf+1
        sta     _net_credited
        lda     #2
        jsr     _ns_send
.endif

; ---- the keys ---------------------------------------------------------------
; The arrows are the stick: left and right steer while they are held, up is
; a lower gear, down a higher, a push each. The chip says which key was
; pressed last and whether any is down still: so a gear pushed with the
; wheel held over leaves it there. Space brakes, as the button does (and
; Command, which is the button to the machine); G is who has the throttle.
keys:   lda     #0
        sta     kgear
        lda     KBD
        bmi     :+
        jmp     @none
:       bit     KBDSTRB
        and     #$7F
        cmp     #'a'
        bcc     :+
        cmp     #'z'+1
        bcs     :+
        and     #$DF
:       cmp     #27
        bne     :+
        lda     #RUN_KEY
        ldx     #0
        rts
:       tay
        cmp     #8
        bne     :+
        lda     #<(-STEER_MAX)
        bne     @wheel          ; (always)
:       cmp     #21
        bne     @nowh
        lda     #STEER_MAX
@wheel:
.ifndef APPLE2GS
        ldx     _machine        ; (a II cannot say that a key is let go: the other arrow does)
        bne     @wh
        ldx     kdir
        beq     @wh
        cmp     kdir
        beq     @wh
        lda     #0
@wh:
.endif
        sta     kdir
        jmp     @took
@nowh:  cmp     #' '
        bne     :+
        sta     kbrake
        beq     @took
        bne     @took
:
.ifndef APPLE2GS
        ldx     _machine
        bne     @iie
        stx     kbrake
@iie:
.endif
        cpy     klast           ; (the keyboard's own repeat is not a push)
        beq     @took
        ldx     #DO_DOWN
        cmp     #11
        beq     @gear
        cmp     #'A'
        beq     @gear
        ldx     #DO_UP
        cmp     #10
        beq     @gear
        cmp     #'Z'
        beq     @gear
        cmp     #'G'
        bne     @took
        lda     _auto_gas
        eor     #1
        sta     _auto_gas
        lda     #RUN_GAS
        sta     pend
        bne     @took           ; (always)
@gear:  stx     kgear
@took:  sty     klast
.ifndef APPLE2GS
        lda     _frame_count
        sta     kat
.endif
        jmp     stick
@none:
.ifndef APPLE2GS
        lda     _machine
        bne     @akd
        sta     klast           ; (a II's key is a push each time; Space's brakes are on till another)
        jmp     stick
@akd:   lda     KBDSTRB
        bpl     @up
        sta     akd
        jmp     stick
@up:    lda     akd             ; (a machine that never says a key is held, as emulators' may
        bne     @off            ;  not: a push lasts a fifth of a second)
        sec
        lda     _frame_count
        sbc     kat
        cmp     #12
        bcc     stick
@off:
.else
        lda     KBDSTRB
        bmi     stick
.endif
        lda     #0              ; every key let go
        sta     kdir
        sta     kbrake
        sta     klast

; ---- the stick --------------------------------------------------------------
; The wheel goes where the stick is, from a dead zone about its rest to the
; whole lock; forward and back are the gears. Its timers take the machine
; up to three thousandths of a second to read, so they are every second
; frame.
stick:  lda     _joy_on
        beq     @nojoy
.ifdef APPLE2GS
        lda     jskip
        eor     #1
        sta     jskip
        bne     @nojoy
.endif
        jsr     _joy_read
        sec
        lda     _joy_x
        sbc     _joy_cx
        bcs     @right
        eor     #$FF
        adc     #1
        jsr     lock
        eor     #$FF
        clc
        adc     #1
        jmp     @set
@right: jsr     lock
@set:   sta     jdir
        ldx     #0
        lda     _joy_cy
        lsr     a
        cmp     _joy_y          ; forward: under half its rest
        bcc     :+
        ldx     #1
        bne     @fb
:       clc
        adc     _joy_cy
        cmp     _joy_y          ; back: half as much again
        bcs     @fb
        ldx     #2
@fb:    stx     jgear
@nojoy: lda     kdir
        bne     :+
        lda     jdir
:       sta     _in_steer
        ldy     #DO_GAS
        lda     _auto_gas
        bne     :+
        lda     BUTN1
        and     _btn_use+1
        bmi     :+
        ldy     #0
:       lda     BUTN0
        and     _btn_use
        bmi     @brake
        lda     _auto_gas       ; (with the throttle left to itself either button brakes)
        beq     :+
        lda     BUTN1
        and     _btn_use+1
        bmi     @brake
:       lda     kbrake
        beq     :+
@brake: ldy     #DO_BRAKE
:       tya
        ora     kgear
        sta     tmp1
        lda     jgear           ; a push that was not there the last frame
        tax
        eor     held
        stx     held
        and     held
        lsr     a
        bcc     :+
        pha
        lda     tmp1
        ora     #DO_DOWN
        sta     tmp1
        pla
:       lsr     a
        bcc     :+
        lda     tmp1
        ora     #DO_UP
        sta     tmp1
:       lda     _race_ctl       ; its race is run: the brakes
        and     #RACE_HOME
        beq     :+
        lda     #0
        sta     _in_steer
        lda     #DO_BRAKE
        sta     tmp1
:       lda     tmp1
        sta     _in_flags
.ifdef RIG_AUTO
        lda     _race_auto      ; (a rig's build: hands for the car)
        beq     :+
        jsr     _rig_stick
:
.endif
        jmp     drive

; A = how far the stick is from its rest: the wheel it asks for
lock:   sec
        sbc     #JOY_DEAD
        bcs     :+
        lda     #0
:       cmp     #STEER_MAX
        bcc     :+
        lda     #STEER_MAX
:       rts

; ---- the next frame ---------------------------------------------------------
drive:  jsr     _plat_ticks
        ldx     _race_hold
        beq     :+
        lda     #0
:       sta     _race_steps
        sta     left
        lda     #0
        sta     _race_touched
        lda     left
        beq     @stood
@step:
.ifndef APPLE2GS
        lda     _clk_mode       ; (the blank's flag is a //e's clock: looked at often)
        bne     :+
        jsr     _frame_tick
:       cmp     #4              ; (and the clock that counts the work counts this)
        bne     :+
        lda     rows_done
        adc     #3-1            ; (the carry is set)
        bcs     :+
        sta     rows_done
:
.endif
        lda     _race_ctl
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
        jsr     pose
        THINK
        jmp     _race_run

; how the car leans, and its tyres' turn, for the engine
pose:   ldx     #2
        lda     _car_wheel
        bmi     @neg
        cmp     #9
        bcc     @p
        ldx     #4
        bne     @p
@neg:   cmp     #<(-8)
        bcs     @p
        ldx     #0
@p:
.ifdef APPLE2GS
        stx     GDP+POSE
        lda     #0
        ldx     _car_speed+1
        beq     :+
        lda     _frame_count
        and     #2
:       sta     GDP+TURN
.else
        stx     _eng_pose
        lda     #0              ; (a page has its own turn of them: they roll, and neither is drawn again)
        ldx     _car_speed+1
        beq     :+
        lda     draw_page
:       sta     _eng_turn
.endif
        rts

; ---- what the steps bring ---------------------------------------------------
; The lamps' count (ours: every machine goes at the same tick), the clock,
; the count of our steps, our word's turn, and whether the car has come to
; a slice with something to hit beside it.
upkeep: lda     _run_every
        beq     @turn
        clc
        lda     tickn
        adc     _race_steps
        sta     tickn
        cmp     #64
        bcc     @count
@turn:  lda     #0
        sta     tickn
        lda     pend            ; (what else there is for C goes first: its turn is a frame later)
        beq     :+
        lda     #63
        sta     tickn
        bne     @count          ; (always)
:       lda     #RUN_TICK
        sta     pend
@count: lda     _race_steps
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

; ---- the words over the picture ---------------------------------------------
; The clock and the gear every frame, the speed and the revs every fourth:
; the engine writes only what has changed. (race.c has the rest.)
words:  lda     _clk_on
        beq     @speed
        ldx     _clk_60
        lda     h10,x
        sta     HUD + 24
        lda     h1,x
        sta     HUD + 25
        ldx     _clk_sec
        lda     t10,x
        sta     HUD + 21
        lda     t1,x
        sta     HUD + 22
        lda     _clk_min
        cmp     #10
        bcc     @m
        lda     #9
@m:     clc
        adc     #G_YELLOW
        sta     HUD + 19
.ifndef APPLE2GS
        lda     #3              ; (a row that has changed is said to have: a bit for each page)
        sta     _hud_new
.endif
@speed: inc     hudn
        lda     hudn
        and     #3
        beq     :+
        jmp     @gear
:
.ifndef APPLE2GS
        lda     #3
        sta     _hud_new+1
.endif
        ; km/h: the speed's 27/1024ths (136.5 is a metre a second): its top
        ; ten bits, times 27, a sixteenth of that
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
        sta     HUD + 43
        txa
        beq     @lead
        ora     #DIGIT
        sta     HUD + 41
        tya
        ora     #DIGIT
        sta     HUD + 42
        bne     @gear           ; (always)
@lead:  sta     HUD + 41        ; no hundreds: a space, and no tens of nothing
        tya
        beq     @lt
        ora     #DIGIT
@lt:    sta     HUD + 42
@gear:  lda     _car_gear
        clc
        adc     #DIGIT + 1
.ifndef APPLE2GS
        cmp     HUD + 40 + 38
        beq     :+
        ldx     #3
        stx     _hud_new+1
:
.endif
        sta     HUD + 40 + 38
        lda     hudn
        and     #3
        cmp     #2
        bne     @x
        lda     _revs_on
        bne     revs
@x:     rts

; The revs: twelve lights, two to a cell, by the speed in this gear
revs:
.ifndef APPLE2GS
        lda     #3
        sta     _hud_new+1
.endif
        lda     _car_gear       ; times 24
        asl     a
        asl     a
        asl     a
        sta     tmp1
        asl     a
        adc     tmp1
        tay
        ldx     #0
:       lda     _car_speed
        cmp     revs_at,y
        lda     _car_speed+1
        sbc     revs_at+1,y
        bcc     :+
        iny
        iny
        inx
        cpx     #12
        bne     :-
:       stx     tmp1
        ldx     #0
@cell:  lda     tmp1
        cmp     #2
        bcc     :+
        lda     #2
:       sta     tmp2
        lda     tmp1
        sec
        sbc     tmp2
        sta     tmp1
        lda     tmp2
        cpx     #5              ; (the last two are red)
        bcc     :+
        beq     @red
:       clc
@put:   adc     #G_REVS
        sta     HUD + 40 + 17,x
        inx
        cpx     #6
        bne     @cell
        rts
@red:   cmp     #0
        beq     :-
        clc
        adc     #2
        bne     @put            ; (always)

.ifndef TEST_NO_NET
; ---- our word to the server -------------------------------------------------
; Where our car is: the count of its steps, its slice, the top of its
; fraction, across, its speed, its gear and whether it brakes or is
; wrecked, the wheel.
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
        lda     #0
        sta     say_due
@x:     rts

; ---- a moment ---------------------------------------------------------------
; Its thirteen bytes are kept for C (snap); the lamps' count is taken, the
; least seen (a moment that came late does not put the start back); the
; other cars are set where it has them. The carry is set if C must look:
; another phase, other lamps, another place or lap for us.
moment: lda     _run_len
        cmp     #1 + G_CARS
        bcs     @ok
        clc
        rts
@ok:
.ifndef APPLE2GS
        lda     _ns_fbuf+1      ; (the server's count of sixtieths: the clock is put right by it)
        jsr     clk_server
.endif
        ldx     #G_CARS - 1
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
        ; (all of them here? 1 + 13 + 7 a car)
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
