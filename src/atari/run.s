;
; run.s -- the race, a frame at a time, with nothing in the way: the stick,
; the cars' steps, the road, the players, the clock and the speed on the
; screen, the server's moments taken apart as they come and our own word
; sent. race_run goes round and round and comes back to C (drive.c) only
; for what is rare: a frame from the server that is not a moment, a moment
; that changes the phase, the lamps, our place or our laps, the green, a
; thing beside the road to hit, ESC, and once a second for the link's
; housekeeping.
;
; A frame, from the moment the beam leaves the road's bottom row
; (road_sync): the road's rows (road.s), which must be written before the
; beam is back at the top one; the players; the words; our word to the
; server; what has come from it; then the stick and the cars' steps for the
; next frame, and the next frame's eye and sky, which wait for the beam.
;
        .export _race_ctl, _race_steps, _race_touched, _race_hold, _race_drawn, _race_mine
        .export _green, _clk_min, _clk_sec, _clk_60, _clk_on, _car_steps, _run_len, _run_heard, _run_every, _run_at
        .import _others_step, _race_ticks, _road_sync, road_pre, spr_think, spr_apply, snd_pitch
.ifdef __ATARI5200__            ; (the rows' code is another bank's: its wrapper, gen far.s)
        .import _w_rows
road_rows = _w_rows
.else
        .import road_rows
.endif
        .import _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        .import _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        .importzp _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck
        .importzp _in_steer, _in_flags
        .importzp ptr1, tmp1, tmp2, tmp3
.ifndef TEST_NO_NET
        .import _ns_frame, _ns_send, _ns_fbuf, _ns_tbuf, _ns_taken, _ns_budget, ns_busy
        .import _snap, _net_bad, _net_credited
.endif
.ifdef RIG_AUTO
        .import _race_auto, _rig_stick
.endif

        .include "hw.inc"
        FARX    _race_run
        FARX    _run_init
        FARX    _run_pose
        FARI    _car_step
        FARI    _own_put
        .include "tables.inc"

RUN_FRAME = 1           ; (race.h has the same)
RUN_KEY   = 2
RUN_TICK  = 3
RUN_PHASE = 4
RUN_GO    = 5
RUN_HIT   = 6
RUN_GAS   = 7           ; (the 5200: # has changed who has the throttle)
TICK_BY   = 86          ; VCOUNT by which C's turn must begin, for it to be done before the beam has
                        ; left the road (112): 52 lines (it has been seen to take 46 on the 5200)
TICK_MOST = 16          ; ...and how many frames it may wait for such a frame
LINK_BY   = 72          ; VCOUNT past which (the road half shown) a frame takes nothing from the link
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
LINK_BYTES = 14         ; bytes from the server taken apart a frame (a moment is 39: it is spread)
MAX_CARS  = 3           ; (plat.h has the same)
G_PHASE   = 2           ; a moment's bytes (proto.h)
G_GREEN   = 3
G_PLACE   = 8
G_LAPS    = 9
G_NCARS   = 12
G_CARS    = 13
G_CAR     = 7
PH_QLIGHTS = 1
PH_LIGHTS = 4
PORTA   = $D300
TRIG0   = GTIA + $10
.ifdef __ATARI5200__
PADDL0  = $11           ; the crt0's copies of the pots
POT_REST = 114
POT_DEAD = 12
POT_LO  = $40           ; forward of this, back of that: a push
POT_HI  = $A4
K_STAR  = 11            ; the keypad's keys, as the crt0 leaves them (and one more)
K_HASH  = 12
        .import _fuji_a5200_key
        .export _auto_gas
.endif
DIGIT   = $10           ; '0' on the screen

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
_run_at:       .res 6   ; (the rigs': VCOUNT when the players were done, the words, the steps, and the beam was waited for)
pend:   .res 1          ; what the frame just made has for C
fpend:  .res 1          ; ...and a frame from the server that is C's (RUN_FRAME, RUN_PHASE): it is in the buffer still
tick_due: .res 1        ; C's once-a-second turn is owed (and for how many frames, less one)
resume: .res 1          ; 1: race_run was left in the middle of a frame (tick_back)
.ifdef __ATARI5200__
_auto_gas: .res 1       ; 1: the throttle is on unless the brake is (as a one-button machine's)
.endif
tickn:  .res 1
left:   .res 1
held:   .res 1
pose:   .res 1
newpose: .res 1
.ifdef RIG_AUTO
_miss_log: .res 32
_miss_i: .res 1
_miss_n: .res 1
        .export _miss_log, _miss_i, _miss_n
.endif
hudn:   .res 1
gear:   .res 1          ; the gear the screen shows
say_in: .res 1
say_due: .res 1
at:     .res 2          ; the slice our car was last seen on
seen:   .res 3          ; the last moment's phase and lamps, place, laps
count:  .res 1
busy:   .res 1          ; this frame has taken a moment apart: what we would send can wait a frame
took:   .res 1          ; bytes from the server taken apart this frame

; two digits of 0 to 59, and the hundredths that a sixtieth is: tables,
; made at start-up
        .segment "HIGH4"
t10:    .res 60
t1:     .res 60
h10:    .res 60
h1:     .res 60

        SEG_RACE

.ifdef ATARI48                  ; (start-up only: in the overlay)
        .segment "OVLCODE"
.endif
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
        rts

.ifdef ATARI48
        .code
.endif
; void run_pose(void): the car has been drawn straight (race.c: the race's screen is put up)
_run_pose:
        lda     #1
        sta     pose
        lda     #0
        sta     resume
        sta     tick_due
        sta     fpend
        rts

; uint8_t race_run(void): frames, until there is something for C (RUN_*)
_race_run:
        lda     resume          ; C has had its turn in the middle of a frame: on with it
        beq     @fresh
        lda     #0
        sta     resume
        jmp     tick_back
@fresh: lda     fpend           ; a frame from the server, still owed to C
        beq     @nof
        ldx     #0
        stx     fpend
        rts
@nof:   lda     pend
        beq     link
        ldx     #0
        stx     pend
        rts

; ---- what has come from the server -----------------------------------------
link:
.ifndef TEST_NO_NET
        lda     fpend           ; a frame C has not had yet is still in the buffer
        bne     @skip
        lda     VCOUNT          ; a frame that is late already (the players' pictures were long in the
        cmp     #LINK_BY        ; painting) leaves what has come for the next: the beam is not waited for twice
        bcc     @take
        cmp     #112
        bcs     @take
@skip:  jmp     keys
@take:  lda     #LINK_BYTES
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
        jmp     link
@got:   sta     _run_len
        lda     #1
        sta     _run_heard
        lda     _ns_fbuf
        cmp     #'g'
        beq     @mom
        lda     #RUN_FRAME      ; (C's, where this frame has the time: no more is taken until it has had it)
        sta     fpend
        bne     keys            ; (always)
@mom:   jsr     moment
        lda     #1
        sta     busy
        bcc     link
        lda     #RUN_PHASE
        sta     fpend
        bne     keys            ; (always)
        ; what we have taken, every 48 bytes
quiet:  lda     busy
        bne     keys
        sec
        lda     _ns_taken
        sbc     _net_credited
        cmp     #48
        bcc     keys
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
        beq     keys            ; (no room in the ring: next frame)
        sta     _net_credited
.endif
keys:
.ifdef __ATARI5200__
        lda     _fuji_a5200_key ; the keypad (the crt0's IRQ leaves a press here, and one more than its key)
        beq     @no
        ldx     #0
        stx     _fuji_a5200_key
        cmp     #K_STAR         ; *: leave
        bne     @hash
        lda     #RUN_KEY
        rts
@hash:  cmp     #K_HASH         ; #: the throttle by itself, or the upper buttons'
        bne     @no
        lda     _auto_gas
        eor     #1
        sta     _auto_gas
        lda     #RUN_GAS
        sta     pend
@no:
.else
        lda     SKSTAT          ; ESC (the keyboard's IRQ is off with the OS: the chip is asked)
        and     #$04
        bne     @no
        lda     KBCODE
        and     #$3F
        cmp     #$1C
        bne     @no
        lda     #RUN_KEY
        ldx     #0
        rts
@no:
.endif
        inc     tickn           ; (C's turn is due: it is given where this frame has time to spare)
        lda     tickn
        and     _run_every
        bne     drive
        inc     tick_due

; ---- the next frame ---------------------------------------------------------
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
        lda     VCOUNT
        sta     _run_at+2
        jsr     road_pre
        ; C's turn (the link's housekeeping, once a second), in the time
        ; this frame would wait for the beam, and before the look for what
        ; is in sight, which such a frame goes without (the last look
        ; stands): if there is not enough of the frame left, the next
        ; frame's will do, or the one after.
        ; ...and so is what this frame has found for C (a moment that
        ; changes the lamps, our place or our laps; a thing to hit): if
        ; there is no time for it now, race_run gives it at its next start.
        lda     fpend
        ora     pend
        beq     @notev
        lda     VCOUNT
        cmp     #TICK_BY
        bcs     @think
        lda     #1
        sta     resume
        ldx     #0
        lda     fpend           ; (a frame from the server first)
        beq     @ev
        stx     fpend
.ifdef RIG_AUTO
        jsr     gave
.endif
        rts
@ev:    lda     pend
        stx     pend
.ifdef RIG_AUTO
        jsr     gave
.endif
        rts
@notev: lda     tick_due
        beq     @think
        lda     _run_every      ; (a test build's rigs are answered every frame: after the look, below)
        beq     @think
        lda     VCOUNT
        cmp     #TICK_BY
        bcc     @tick
        inc     tick_due        ; (waiting: but not for ever)
        lda     tick_due
        cmp     #TICK_MOST
        bcc     @think
@tick:  lda     #0
        sta     tick_due
        lda     #1
        sta     resume          ; (race_run comes back in at the wait for the beam)
        lda     #RUN_TICK
        ldx     #0
.ifdef RIG_AUTO
        jsr     gave
.endif
        rts
@think:
.ifndef NO_THINK
.ifndef TEST_NO_NET
        jsr     ns_busy         ; (a frame with a moment on its way in, or our word to send,
        ora     busy            ; has no time to look for what is in sight: the last look stands)
        ora     say_due
        bne     @nothink
.endif
        jsr     spr_think
@nothink:
.endif
        lda     _run_every
        bne     tick_back
        lda     tick_due
        bne     @tick
tick_back:
        lda     VCOUNT
        sta     _run_at+3
.ifdef RIG_AUTO                 ; (a rig's build: the last eight frames that came too late to the wait,
        cmp     #116            ; and where the beam was at each of their stages)
        bcc     @intime
        cmp     #124
        bcs     @intime
        ldx     _miss_i
        ldy     #0
@ml:    lda     _run_at,y
        sta     _miss_log,x
        inx
        iny
        cpy     #6              ; (the four stages, then what was given to C in the frame, and when)
        bne     @ml
        cpx     #30
        bcc     @mi
        ldx     #0
@mi:    stx     _miss_i
        inc     _miss_n
@intime:
        lda     #0
        sta     _run_at+4
        sta     _run_at+5
.endif
        jsr     _road_sync
        jsr     road_rows
        inc     _race_drawn
        bne     @d
        inc     _race_drawn+1
@d:     jsr     players
        lda     VCOUNT
        sta     _run_at
        jsr     words
        lda     VCOUNT
        sta     _run_at+1
.ifndef TEST_NO_NET
        lda     say_due
        beq     @said
        jsr     ns_busy         ; (a moment is on its way in, or came this frame: our word waits for it,
        ora     busy            ; six frames at the most)
        beq     @now
        inc     say_due
        lda     say_due
        cmp     #8
        bcc     @said
@now:   jsr     say
@said:  lda     #0
        sta     busy
        sta     took
.endif
        jmp     _race_run

; ---- the stick --------------------------------------------------------------
; Left and right steer, and the wheel comes back by itself; the button
; brakes, and the throttle is on unless it does; forward is a lower gear,
; back a higher.
stick:
.ifdef __ATARI5200__
        ; The 5200's stick is two pots (the crt0's blank reads them: 114 at
        ; rest, 0 to 227). The wheel goes where the stick is: three eighths
        ; of a step past a dead zone of twelve either side, the whole lock
        ; at about a hundred. Forward and back are the gears, as a push.
        ; The lower buttons brake; the upper are the throttle, unless it is
        ; left to itself (#).
        sec
        lda     PADDL0
        sbc     #POT_REST
        bcs     @right
        eor     #$FF            ; left: -d
        adc     #1
        jsr     lock
        eor     #$FF
        clc
        adc     #1
        jmp     @steer
@right: jsr     lock
@steer: sta     _in_steer
        ldx     #0              ; 1 forward, 2 back
        lda     PADDL0 + 1
        cmp     #POT_LO
        bcs     @nf5
        inx
@nf5:   cmp     #POT_HI
        bcc     @nb5
        ldx     #2
@nb5:   ldy     #0
        lda     _auto_gas
        bne     @on
        lda     SKSTAT          ; the upper buttons (bit 3 clear: held)
        and     #$08
        bne     @off
@on:    ldy     #DO_GAS
@off:   lda     TRIG0
        bne     @gas
        ldy     #DO_BRAKE
@gas:   sty     tmp1
        txa
.else
        lda     PORTA
        eor     #$FF
        and     #$0F
        tax                     ; 1 forward, 2 back, 4 left, 8 right
        ldy     #0
        and     #$04
        beq     @nl
        ldy     #<(-STEER_MAX)
@nl:    txa
        and     #$08
        beq     @nr
        ldy     #STEER_MAX
@nr:    sty     _in_steer
        ldy     #DO_GAS
        lda     TRIG0
        bne     @gas
        ldy     #DO_BRAKE
@gas:   sty     tmp1
.endif
        txa                     ; a push that was not there the last frame
        eor     held
        stx     held
        and     held
        lsr     a
        bcc     @nf
        pha
        lda     tmp1
        ora     #DO_DOWN
        sta     tmp1
        pla
@nf:    lsr     a
        bcc     @nb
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

.ifdef __ATARI5200__
; A = how far the stick is from its rest (0 to 114): the wheel it asks for
lock:   sec
        sbc     #POT_DEAD
        bcs     @out
        lda     #0
        rts
@out:   lsr     a               ; a half less an eighth
        sta     tmp1
        lsr     a
        lsr     a
        eor     #$FF
        sec
        adc     tmp1
        cmp     #STEER_MAX
        bcc     @x
        lda     #STEER_MAX
@x:     rts
.endif

; ---- what the steps bring ---------------------------------------------------
; The lamps' count (ours: every machine goes at the same tick), the clock,
; the count of our steps, our word's turn, and whether the car has come to
; a slice with something to hit beside it.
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

.ifdef RIG_AUTO
; (a rig's build: A, an event, is given to C now: which, and where the beam is. A and X are kept.)
gave:   sta     _run_at+4
        pha
        lda     VCOUNT
        sta     _run_at+5
        pla
        rts
.endif

; ---- the players ------------------------------------------------------------
; Our car leans into its turns; then the other cars and the things beside
; the road (sprites.s).
players:
        ldx     #1
        lda     _car_wheel
        bmi     @neg
        cmp     #9
        bcc     @p
        inx
        bne     @p
@neg:   cmp     #<(-8)
        bcs     @p
        dex
@p:     lda     VCOUNT          ; (a frame whose rows were done late: nothing is put up, it can wait one)
        cmp     #LATE_ROWS
        bcc     @time
        cmp     #112
        bcc     @late
@time:  stx     newpose
.ifndef NO_APPLY
        jsr     spr_apply
.endif
        ldx     newpose         ; our car's own picture, if it leans another way now: but not in a
        cpx     pose            ; frame that has painted much already (it can lean a frame later)
        beq     @late
        lda     VCOUNT
        cmp     #OWN_BY
        bcc     @own
        cmp     #112
        bcc     @late
@own:   stx     pose
        txa
        jmp     _own_put
@late:  rts
OWN_BY  = 60            ; (VCOUNT: eight lines over the road's top row)
LATE_ROWS = 56          ; (VCOUNT: sixteen lines over the road)

; ---- the words over the picture ---------------------------------------------
; The clock, every frame it runs; the speed, every eighth; the gear, when
; it changes. (race.c has the rest: they change seldom.)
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
@m:     ora     #DIGIT
        sta     HUD + 19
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
        cmp     gear
        beq     @x
        sta     gear
        clc
        adc     #DIGIT + 1
        sta     HUD + 40 + 38
@x:     rts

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
        cmp     #0
        beq     @x              ; (no room in the ring: the next frame)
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
