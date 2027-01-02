;
; snd.s -- the sound: a Mockingboard's two AY-3-8910s, both the same (one is
; the left side, one the right), or the machine's speaker.
;
; The Mockingboard: voice A is the engine, a tone whose pitch is the car's
; speed as a part of its gear's best: it climbs through a gear and falls
; back at a change up; louder on the throttle. Voice C is its octave below,
; a little off it, so that they beat; or the tyres: a squeal with the wheel
; hard over at speed, a rumble on the kerb, a hiss on the grass. Voice B is
; the cues': the lamps, the green, a bump, a wreck, the flag, the screens'
; own: steps of three bytes (sixtieths, a period's low byte; its high
; nibble, or with $80 a noise's, and a volume over it). The clock's tick
; (low.s) moves them on. Each 6522's timer 1 is left alone: the first is
; the clock.
;
; The speaker: the engine is a click whenever a count goes over, added to
; at every row of road the picture looks at (engine.s: TICK), so it is
; rough, as an engine is; a cue is a few runs of clicks, each under three
; thousandths of a second (the clock may be the blank's flag, which a
; longer one would sleep through), played at once.
;
        .export _snd_init, _snd_cue, _snd_race, _snd_tick, snd_pitch
        .import _mb_slot, _clk_mode, _frame_tick
        .importzp _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _in_flags
        .importzp tmp1, tmp2, spkadd

SPKR    := $C030
UP_MOST = 100                   ; the engine's pitch, a little past its gear's best
LOW     = 1180                  ; its period (16 cycles each) at a standstill: 54 a second,
                                ; less 8 for each step up: 168 at the gear's best
        .zeropage
sptr:   .res 2

        .bss
racing: .res 1
up:     .res 1                  ; the engine's pitch: 0 to UP_MOST
eng:    .res 2                  ; ...its period
tyres:  .res 1                  ; 0 none, 1 a squeal, 2 the kerb, 3 the grass
beat:   .res 1
cue:    .res 1                  ; where the cue is in its list (0: none)
cue_t:  .res 1
was:    .res 14                 ; what the chips' registers have
n:      .res 1
dly:    .res 1

        .rodata
; a gear's pitch for its speed (the Atari's: src/atari/snd.s)
gearup: .byte   192, 107, 73, 57
NOISE   = $80
.macro  STEP    t, period, vol
        .byte   t, <(period), (>(period)) | (vol << 4)
.endmacro
.macro  HISS    t, period, vol  ; (a noise's: the volume is halved to leave room for the mark)
        .byte   t | $80, period, vol << 4
.endmacro
notes:  .byte   0
n_tick: STEP    2, 72, 9
        .byte   0
n_go:   STEP    3, 97, 11
        STEP    3, 72, 11
        .byte   0
n_no:   STEP    7, 450, 11
        .byte   0
n_lamp: STEP    9, 145, 13
        .byte   0
n_green: STEP   30, 72, 13
        .byte   0
n_bump: HISS    4, 12, 13
        .byte   0
n_crash: HISS   10, 10, 15
        HISS    10, 20, 13
        HISS    20, 31, 9
        .byte   0
n_flag: STEP    6, 122, 12
        STEP    6, 97, 12
        STEP    16, 72, 12
        .byte   0
cues:   .byte   n_tick-notes, n_go-notes, n_no-notes, n_lamp-notes, n_green-notes, n_bump-notes, n_crash-notes, n_flag-notes
; the speaker's: a click's length (times 14 cycles) and how many, runs of them
s_tick: .byte   36, 5, 0
s_go:   .byte   48, 4, 48, 4, 36, 5, 36, 5, 0
s_no:   .byte   200, 1, 200, 1, 200, 1, 200, 1, 200, 1, 200, 1, 0
s_lamp: .byte   83, 2, 83, 2, 83, 2, 83, 2, 83, 2, 83, 2, 83, 2, 83, 2, 0
s_green: .byte  41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 41, 4, 0
s_bump: .byte   210, 1, 90, 2, 0
s_crash: .byte  150, 1, 40, 3, 211, 1, 70, 2, 190, 1, 30, 3, 240, 1, 120, 1, 250, 1, 90, 2, 255, 1, 255, 1, 0
s_flag: .byte   61, 3, 61, 3, 61, 3, 48, 4, 48, 4, 48, 4, 36, 5, 36, 5, 36, 5, 36, 5, 36, 5, 0
spk_lo: .byte   <s_tick, <s_go, <s_no, <s_lamp, <s_green, <s_bump, <s_crash, <s_flag
spk_hi: .byte   >s_tick, >s_go, >s_no, >s_lamp, >s_green, >s_bump, >s_crash, >s_flag

        .code
; the chips' register X takes A, if it has not got it (port B: 7 latch the
; address, 6 write, 4 neither)
ayw:    cmp     was,x
        beq     aywx
        sta     was,x
        .repeat 2, I
.ident(.sprintf("a%d", I)):
        stx     $C401 + I * $80
        ldy     #$07
        sty     $C400 + I * $80
        ldy     #$04
        sty     $C400 + I * $80
        sta     $C401 + I * $80
        ldy     #$06
        sty     $C400 + I * $80
        ldy     #$04
        sty     $C400 + I * $80
        .endrepeat
aywx:   rts

; void snd_init(void): (clk_setup has looked for the card)
        .segment "UICODE"
_snd_init:
        lda     _mb_slot
        beq     @x
        .repeat 2, I            ; the slot's page into every store
        .repeat 2, J
        sta     .ident(.sprintf("a%d", I)) + 2 + J * 13
        sta     .ident(.sprintf("a%d", I)) + 7 + J * 13
        sta     .ident(.sprintf("a%d", I)) + 12 + J * 13
        .endrepeat
        .endrepeat
        sta     sptr+1
        lda     #0
        jsr     @chip
        lda     #$80
        jsr     @chip
        ldx     #13
        lda     #$FF            ; (they have nothing we know of)
:       sta     was,x
        dex
        bpl     :-
        jmp     quiet
@chip:  sta     sptr
        ldy     #3              ; port A out, port B's three lines out
        lda     #$FF
        sta     (sptr),y
        dey
        lda     #$07
        sta     (sptr),y
        ldy     #0              ; reset, then idle
        tya
        sta     (sptr),y
        lda     #$04
        sta     (sptr),y
@x:     rts

        .code
quiet:  lda     #0
        ldx     #8
        jsr     ayw
        ldx     #9
        jsr     ayw
        ldx     #10
        jsr     ayw
        lda     #$38            ; the three tones, no noise
        ldx     #7
        jmp     ayw

; void __fastcall__ snd_race(uint8_t on): the engine and the tyres
_snd_race:
        sta     racing
        cmp     #0
        bne     @x
        sta     spkadd
        sta     up
        sta     tyres
        ldx     _mb_slot
        beq     @x
        jmp     quiet
@x:     rts

; void __fastcall__ snd_cue(uint8_t which): begin a cue (in the place of one
; that is playing)
_snd_cue:
        tax
        lda     _mb_slot
        beq     speaker
        lda     cues,x
        sta     cue
        lda     #1
        sta     cue_t           ; (its first step at the next tick)
        rts
speaker:
        lda     spk_lo,x
        sta     sptr
        lda     spk_hi,x
        sta     sptr+1
        ldy     #0
@run:   lda     (sptr),y        ; the length, then the clicks: a wave is two
        beq     @x
        sta     dly
        iny
        lda     (sptr),y
        asl     a
        sta     n
        iny
@click: bit     SPKR
        ldx     dly
:       pha                     ; 14 cycles a turn
        pla
        nop
        dex
        bne     :-
        dec     n
        bne     @click
        tya
        pha
        jsr     _frame_tick     ; (the clock, between runs)
        pla
        tay
        bne     @run            ; (always)
@x:     rts

; The engine's pitch for the car as it is, and the tyres (run.s: every
; picture).
snd_pitch:
        lda     racing
        bne     :+
        rts
:       lda     _car_speed
        asl     a
        sta     tmp1
        lda     _car_speed+1
        rol     a
        asl     tmp1
        rol     a               ; the speed >> 6
        sta     tmp1
        ldx     _car_gear
        lda     gearup,x
        sta     tmp2
        lda     #0              ; tmp1 times tmp2: its top byte and a bit
        ldx     #8
@m:     lsr     tmp2
        bcc     @s
        clc
        adc     tmp1
@s:     ror     a
        dex
        bne     @m
        asl     a               ; (a 128th of the product)
        bcs     @top
        cmp     #UP_MOST
        bcc     @in
@top:   lda     #UP_MOST
@in:    sta     up
        ldx     _mb_slot
        bne     @card
        lsr     a               ; the speaker: 12 to 45
        lsr     a
        clc
        adc     #14
        ldx     _car_wreck
        beq     :+
        lda     #0
:       sta     spkadd
        rts
@card:  sta     tmp1            ; LOW - 8 up
        lda     #0
        asl     tmp1
        rol     a
        asl     tmp1
        rol     a
        asl     tmp1
        rol     a
        sta     tmp2
        sec
        lda     #<LOW
        sbc     tmp1
        sta     eng
        lda     #>LOW
        sbc     tmp2
        sta     eng+1
        ; the tyres
        ldx     #0
        lda     _car_speed+1
        cmp     #6              ; (too slow for any of it)
        bcc     @t
        lda     _car_lat+1
        bpl     :+
        eor     #$FF
:       ldx     #3
        cmp     #72
        bcs     @t
        dex
        cmp     #60
        bcs     @t
        ldx     #0
        lda     _car_speed+1    ; the wheel hard over, at speed
        cmp     #28
        bcc     @t
        lda     _car_wheel
        bpl     :+
        eor     #$FF
:       cmp     #30
        bcc     @t
        ldx     #1
@t:     stx     tyres
        rts

; void snd_tick(void): a sixtieth has passed (low.s's clock calls it)
_snd_tick:
        lda     _mb_slot
        bne     :+
        rts
:       inc     beat
        lda     racing
        bne     :+
        jmp     @cues
:       ; the engine
        lda     eng
        ldx     #0
        jsr     ayw
        lda     eng+1
        ldx     #1
        jsr     ayw
        lda     #0
        ldx     _car_wreck
        bne     @ev
        lda     _in_flags
        lsr     a               ; the throttle
        lda     #9
        bcc     @ev
        lda     #12
@ev:    ldx     #8
        jsr     ayw
        ; the octave below, or the tyres
        ldx     tyres
        beq     @sub
        dex
        beq     @sq
        dex
        beq     @kerb
        lda     #14             ; the grass: a hiss
        ldy     #10
        bne     @hiss           ; (always)
@kerb:  lda     beat            ; a rumble: a low thump every fourth sixtieth
        and     #2
        beq     :+
        lda     #11
:       tay
        lda     #31
@hiss:  sty     tmp1
        ldy     cue             ; (there is one noise, and a wreck's has it)
        bne     @sub
        ldx     #6
        jsr     ayw
        lda     #$1C            ; its noise, no tone
        ldx     #7
        jsr     ayw
        lda     tmp1
        jmp     @cv
@sq:    lda     beat            ; a squeal, a little unsteady
        and     #2
        asl     a
        adc     #86
        ldx     #4
        jsr     ayw
        lda     #0
        ldx     #5
        jsr     ayw
        ldy     #8
        bne     @tone           ; (always)
@sub:   lda     eng             ; twice its period, and a little
        asl     a
        sta     tmp1
        lda     eng+1
        rol     a
        sta     tmp2
        lda     tmp1
        ora     #7
        ldx     #4
        jsr     ayw
        lda     tmp2
        ldx     #5
        jsr     ayw
        ldy     #10
        lda     _car_wreck
        beq     @tone
        ldy     #0
@tone:  sty     tmp1
        lda     cue
        bne     :+              ; (the cue has the mixer)
        lda     #$38
        ldx     #7
        jsr     ayw
:       lda     tmp1
@cv:    ldx     #10
        jsr     ayw
        ; a cue
@cues:  ldx     cue
        beq     @x
        dec     cue_t
        bne     @x
        lda     notes,x         ; its next step
        beq     @end
        pha
        and     #$7F
        sta     cue_t
        lda     notes+1,x
        sta     tmp1
        lda     notes+2,x
        sta     tmp2
        txa
        clc
        adc     #3
        sta     cue
        pla
        bmi     @noise
        lda     tmp1
        ldx     #2
        jsr     ayw
        lda     tmp2
        and     #$0F
        ldx     #3
        jsr     ayw
        lda     #$38
        bne     @mix            ; (always)
@noise: lda     tmp1
        ldx     #6
        jsr     ayw
        lda     #$2A            ; B's noise, A's and C's tones
@mix:   ldx     #7
        jsr     ayw
        lda     tmp2
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        bpl     @bv             ; (always)
@end:   sta     cue
@bv:    ldx     #9
        jmp     ayw
@x:     rts
