;
; run.s -- the race on the 7800, a frame at a time: the stick, the cars'
; steps, the road and the pictures into the set of lists that is not on
; the screen, the clock and the speed in the words, the server's moments
; taken apart as they come and our own word sent. race_run goes round and
; round and comes back to C (drive.c) only for what is rare: a frame from
; the server that is not a moment, a moment that changes the phase, the
; lamps, our place or our laps, the green, a thing beside the road to hit,
; RESET, and once a second for the link's housekeeping. (The Atari's
; run.s is the same game against another display.)
;
; A frame: what has come from the link; the stick and the cars' steps, as
; many as sixtieths of a second have gone by; the eye, the backdrop and
; the rows (road.s), the pictures (sprites.s), the words; our word to the
; server; then the set just made is asked for (dsp.s: the frame's
; interrupt puts it on), and C has its turn, if it has one, while that is
; waited for. Nothing is written to a set that is on the screen: a frame
; that is not made in time is the last one, shown again.
;
        .export _race_ctl, _race_steps, _race_touched, _race_hold, _race_drawn, _race_mine
        .export _green, _clk_min, _clk_sec, _clk_60, _clk_on, _car_steps, _run_len, _run_heard, _run_every
        .export _auto_gas, _run_spare
        .import _race_ticks, _flip_req, _road_pre, _road_rows, _spr_frame, snd_pitch
        .import _others_step
        .import _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        .import _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        .importzp _car_slice, _car_frac, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck
        .importzp _in_steer, _in_flags, dsp_buf
        .importzp ptr1, tmp1, tmp2, tmp3
.ifndef TEST_NO_NET
        .import _ns_frame, _ns_send, _ns_fbuf, _ns_tbuf, _ns_taken, _ns_budget, _ns_idle
        .import _snap, _net_bad, _net_credited
.endif
.ifdef RIG_AUTO
        .import _race_auto, _rig_stick
.endif

        .include "hw78.inc"
        FARX    _race_run
        FARX    _run_init
        FARX    _run_pose
        FARI    _car_step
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
LINK_BYTES = 40         ; bytes from the server taken apart a frame
MAX_CARS  = 7           ; (plat.h has the same)
G_PHASE   = 2           ; a moment's bytes (proto.h)
G_GREEN   = 3
G_PLACE   = 8
G_LAPS    = 9
G_NCARS   = 12
G_CARS    = 13
G_CAR     = 7
PH_QLIGHTS = 1
PH_LIGHTS = 4
DIGIT   = '0'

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
owed:   .res 1          ; a set has been asked for: when it is on, the other is the one to write
pend:   .res 1          ; what the frame just made has for C
fpend:  .res 1          ; ...and a frame from the server that is C's: it is in the buffer still
tick_due: .res 1        ; C's once-a-second turn is owed
tickn:  .res 1
left:   .res 1
held:   .res 1
sw:     .res 1          ; the console's switches, as they were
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
        sta     owed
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
frame:  lda     _flip_req       ; the set asked for last is on the screen: the other is ours to write
        beq     @ours
        inc     _run_spare      ; (the rigs': turns of this wait, 17 cycles each, are a frame's time to spare)
        bne     @idle
        inc     _run_spare+1
@idle:
.ifndef TEST_NO_NET
        jsr     _ns_idle        ; (the link has its turn while this is waited for)
.endif
        jmp     frame
@ours:  lda     owed
        beq     link
        lda     #0
        sta     owed
        lda     dsp_buf
        eor     #S_LEN
        sta     dsp_buf

; what has come from the server
link:
.ifndef TEST_NO_NET
        lda     #0
        sta     took
@more:  lda     fpend           ; a frame C has not had yet is still in the buffer
        bne     keys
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
        bne     keys            ; (always)
@mom:   jsr     moment
        bcc     @more
        lda     #RUN_PHASE
        sta     fpend
        bne     keys            ; (always)
        ; what we have taken, every 48 bytes
quiet:  sec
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
        beq     keys            ; (no room: next frame)
        sta     _net_credited
.endif
keys:   lda     SWCHB           ; the console's switches: RESET leaves, SELECT hands the throttle over
        eor     #$FF
        and     #$03
        tax
        eor     sw
        stx     sw
        and     sw              ; (those just pressed)
        lsr     a
        bcc     @sel
        lda     #RUN_KEY
        ldx     #0
        rts
@sel:   lsr     a
        bcc     @no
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

; the picture, into the set that is not on the screen
        jsr     _road_pre
        jsr     _road_rows
        ldx     #1              ; how our car leans
        lda     _car_wheel
        bmi     @neg
        cmp     #9
        bcc     @p
        inx
        bne     @p
@neg:   cmp     #<(-8)
        bcs     @p
        dex
@p:     txa
        jsr     _spr_frame
        jsr     words
        inc     _race_drawn
        bne     @d
        inc     _race_drawn+1
@d:     lda     #1
        sta     owed
        sta     _flip_req
.ifndef TEST_NO_NET
        lda     say_due
        beq     @said
        jsr     say
@said:
.endif
        jmp     _race_run

stick:  lda     SWCHA
        eor     #$FF
        lsr     a
        lsr     a
        lsr     a
        lsr     a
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
        ; the buttons: the left one (or a one-button stick's) is the brake; the
        ; right one the throttle, unless that is on by itself
        ldy     #0
        lda     _auto_gas
        bne     @on
        bit     INPT0
        bpl     @off
@on:    ldy     #DO_GAS
@off:   bit     INPT1
        bmi     @brake
        bit     INPT4
        bmi     @gas
@brake: ldy     #DO_BRAKE
@gas:   sty     tmp1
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
@lead:  lda     #' '            ; no hundreds: a space, and no tens of nothing
        sta     HUD + 41
        tya
        beq     @lt
        ora     #DIGIT
        bne     @lp
@lt:    lda     #' '
@lp:    sta     HUD + 42
@gear:  lda     _car_gear
        cmp     gear
        beq     @x
        sta     gear
        clc
        adc     #DIGIT + 1
        sta     HUD + 40 + 38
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
