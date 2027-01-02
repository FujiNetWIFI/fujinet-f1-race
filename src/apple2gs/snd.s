;
; snd.s -- the IIgs's sound: its Ensoniq chip, a voice two oscillators (put).
;
;   0, 1  our engine: a wave of twelve harmonics, and the same a little
;         sharp of its octave below, so that they beat. The pitch is the
;         car's speed as a part of its gear's best: it climbs through a
;         gear and falls back at a change up; louder on the throttle. The
;         pitch goes a quarter of the way to where it should be each
;         sixtieth, so a change of gear is heard as one.
;   2     the nearest other car's engine: the louder the nearer
;   3     the tyres: a squeal with the wheel hard over at speed; a rumble on
;         the kerb; a hiss on the grass
;   4, 5  the cues: the lamps, the green, a bump, a wreck, the flag, the
;         menus' own: each a list of steps (cmd/gsgen/sound.go)
;
; snd_tick (the clock's, every sixtieth) moves them all on. snd_pitch is
; asked by the race's loop, every frame. The chip is behind the sound GLU:
; $C03C its control (bit 7 busy, bit 6 its memory rather than its registers,
; bit 5 the address moves on, 0-3 the volume), $C03D the data, $C03E and
; $C03F the address. Its memory holds five waves of 256 bytes, then 2K of
; noise.
;
        .setcpu "65816"
        .export _snd_init, _snd_cue, _snd_stop, _snd_race, _snd_tick, snd_pitch
        .import snd_waves : far, cue_a, cue_b, SQUEAL_F, KERB_F, GRASS_F, ENG_LOW
        .import _o_n, _o_slice_lo, _o_slice_hi, _o_speed_lo, _o_speed_hi, _road_slices
        .importzp _car_slice, _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _in_flags
        .importzp ptr1, tmp1, tmp2, tmp3

CTL     := $C03C
DATA    := $C03D
ADRL    := $C03E
ADRH    := $C03F
SYSVOL  := $E100CA              ; the control panel's volume

V_ENG   = 0
V_ENG2  = 1
V_NEAR  = 2
V_TYRE  = 3
V_CUE   = 4
VOICES  = 6
W_ENGINE = 1
W_SQUEAL = 2
W_BASS  = 4
W_NOISE = 5
WAVES   = 5
NPAGE   = 8                     ; the noise's page in the chip's memory
ENDS    = $FF
NEAR    = 14                    ; slices: as far as another car is heard
TOP     = 96                    ; the engine's pitch, at the gear's best and a little past it

        .zeropage
sptr:   .res 3

        .bss
racing: .res 1
beat:   .res 1
level:  .res 1
pitch:  .res 1                  ; the engine's, 0 to TOP
eng_f:  .res 2                  ; ...as it sounds now
near_d: .res 1                  ; the nearest car: slices off ($FF: none is near)
near_f: .res 2
tyres:  .res 1                  ; what they are at: 0 nothing, 1 a squeal, 2 the kerb, 3 the grass
s_lo:   .res 2                  ; a cue's voice: its next step (s_hi 0: silent)
s_hi:   .res 2
s_left: .res 2                  ; sixtieths left of this one
v_vol:  .res 2
v_dvol: .res 2
v_flo:  .res 2
v_fhi:  .res 2
v_dlo:  .res 2
v_dhi:  .res 2
random: .res 2

        .segment "CODE"
        .a8
        .i8

; the chip's register X takes A
put1:   bit     CTL
        bmi     put1
        stx     ADRL
        sta     DATA
        rts
; ...and so does its twin's, TWIN oscillators on: a voice is two, one for
; each side of a stereo card, each at half the volume (with no card the
; machine has the sum of them)
TWIN    = 8
put:    cpx     #$40
        bcc     @both
        cpx     #$60
        bcs     :+
        lsr
        bra     @both
:       cpx     #$A0
        bcc     @both
        cpx     #$C0
        bcs     @both
        jsr     put1            ; (its control has the side in it)
        ora     #$10
        bra     @twin
@both:  jsr     put1
@twin:  pha
        txa
        clc
        adc     #TWIN
        tax
        pla
        bra     put1

; void snd_init(void): the waves into its memory, every oscillator halted
.proc   _snd_init
        lda     f:SYSVOL
        and     #$0F
        sta     level
        jsr     regs
        ldx     #$A0            ; all 32 halted
        lda     #1
:       jsr     put1
        inx
        cpx     #$C0
        bne     :-
        ldx     #$E1            ; all 32 enabled: 26320 samples a second
        lda     #$3E
        jsr     put1
:       bit     CTL
        bmi     :-
        lda     level
        ora     #$60            ; its memory, moving on
        sta     CTL
        lda     #0
        sta     ADRL
        sta     ADRH
        lda     #<.loword(snd_waves)
        sta     sptr
        lda     #>.loword(snd_waves)
        sta     sptr+1
        lda     #^snd_waves
        sta     sptr+2
        ldx     #WAVES
        ldy     #0
@wave:  lda     [sptr],y
        jsr     store
        iny
        bne     @wave
        inc     sptr+1
        dex
        bne     @wave
        lda     #NPAGE
        sta     ADRH
        lda     #0
        sta     ADRL
        lda     #$E1            ; the noise: a 16-bit shift register's bytes
        sta     random
        sta     random+1
        ldx     #8
        ldy     #0
@noise: lda     random+1
        lsr
        ror     random
        bcc     :+
        eor     #$B4
:       sta     random+1
        eor     random
        bne     :+
        lda     #1              ; (a 0 would stop it)
:       jsr     store
        iny
        bne     @noise
        dex
        bne     @noise
        jsr     regs
        jmp     _snd_stop
store:  bit     CTL
        bmi     store
        sta     DATA
        rts
regs:   bit     CTL
        bmi     regs
        lda     level           ; its registers, one at a time
        sta     CTL
        lda     #0
        sta     ADRH
        rts
.endproc

; void snd_stop(void): silence
.proc   _snd_stop
        lda     #0
        sta     racing
        ldy     #VOICES-1
:       jsr     halt
        dey
        bpl     :-
        rts
.endproc

; voice Y silent, and stopped
halt:   cpy     #V_CUE
        bcc     :+
        lda     #0
        sta     s_hi-V_CUE,y
:       tya
        ora     #$40
        tax
        lda     #0
        jsr     put
        tya
        ora     #$A0
        tax
        lda     #1
        jmp     put

; voice Y begins on wave A, from its start, with the volume it has
begin:  pha
        tya
        ora     #$A0            ; (halted while it changes)
        tax
        lda     #1
        jsr     put
        pla
        cmp     #W_NOISE
        php
        pha
        tya
        ora     #$80
        tax
        pla
        plp
        bne     :+
        lda     #NPAGE
        jsr     put             ; the noise's 2K, a byte at the same pace
        tya
        ora     #$C0
        tax
        lda     #$1B
        bne     @size           ; (always)
:       jsr     put             ; the wave's page: its number,
        tya
        ora     #$C0
        tax
        lda     #0              ; 256 bytes
@size:  jsr     put
        tya
        ora     #$A0
        tax
        lda     #0              ; running
        jmp     put

; voice Y's volume A
vol:    pha
        tya
        ora     #$40
        tax
        pla
        jmp     put
; voice Y's frequency: tmp1, tmp2
freq:   tya
        tax
        lda     tmp1
        jsr     put
        tya
        ora     #$20
        tax
        lda     tmp2
        jmp     put

; void __fastcall__ snd_race(uint8_t on): the engines and the tyres, on or off
.proc   _snd_race
        cmp     #0
        beq     @off
        sta     racing
        lda     #0
        sta     pitch
        sta     tyres
        lda     #$FF
        sta     near_d
        lda     #<ENG_LOW
        sta     eng_f
        lda     #>ENG_LOW
        sta     eng_f+1
        ldy     #V_NEAR
:       lda     #0
        jsr     vol
        lda     #W_ENGINE
        jsr     begin
        dey
        bpl     :-
        rts
@off:   sta     racing
        ldy     #V_TYRE
:       jsr     halt
        dey
        bpl     :-
        rts
.endproc

; void __fastcall__ snd_cue(uint8_t which): begin a cue (it takes the place
; of one that is playing)
.proc   _snd_cue
        asl
        tax
        lda     cue_a,x
        sta     s_lo
        lda     cue_a+1,x
        sta     s_hi
        lda     cue_b,x
        sta     s_lo+1
        lda     cue_b+1,x
        sta     s_hi+1
        lda     #0
        sta     s_left
        sta     s_left+1
        rts
.endproc

; The engine's pitch for the car as it is, and how near the nearest of the
; others is.
snd_pitch:
        lda     _car_speed
        asl
        sta     tmp1
        lda     _car_speed+1
        rol
        asl     tmp1
        rol                     ; the speed >> 6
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
@s:     ror
        dex
        bne     @m
        asl                     ; (a 128th of the product)
        bcs     @top
        cmp     #TOP
        bcc     @in
@top:   lda     #TOP
@in:    sta     pitch
        ; the nearest
        lda     _o_n
        beq     @none
        sec
        lda     _o_slice_lo
        sbc     _car_slice
        tax
        lda     _o_slice_hi
        sbc     _car_slice+1
        beq     @ahead
        cmp     #$FF
        bne     @none           ; (across the line, for a moment: none)
        txa
        eor     #$FF
        tax
@ahead: cpx     #NEAR
        bcs     @none
        stx     near_d
        lda     _o_speed_hi     ; its pitch: by its speed alone, as if in its last gear but one
        lsr
        lsr
        lsr
        sta     near_f+1
        lda     _o_speed_hi
        asl
        asl
        asl
        asl
        asl
        ora     #$40
        sta     near_f
        inc     near_f+1
        rts
@none:  lda     #$FF
        sta     near_d
        rts

        .segment "RODATA"
; a gear's pitch for its speed: the speed's top eight bits (of fourteen)
; times this, a 128th of that
gearup: .byte   192, 107, 73, 57

        .segment "CODE"

; void snd_tick(void): a sixtieth has passed
_snd_tick:
        inc     beat
        ldy     #V_CUE+1
@cue:   lda     s_hi-V_CUE,y
        beq     :+
        jsr     cue
:       dey
        cpy     #V_CUE
        bcs     @cue
        lda     racing
        bne     :+
        rts
        ; where the engine should be: ENG_LOW and twenty times the pitch
:       lda     pitch
        asl
        asl
        sta     tmp1            ; 4p (under 400: nine bits)
        lda     #0
        rol
        sta     tmp2
        lda     pitch
        sta     tmp3
        lda     #0
        asl     tmp3
        rol
        asl     tmp3
        rol
        asl     tmp3
        rol
        asl     tmp3
        rol                     ; 16p
        tax
        clc
        lda     tmp3
        adc     tmp1
        sta     tmp1
        txa
        adc     tmp2
        sta     tmp2
        clc
        lda     tmp1
        adc     #<ENG_LOW
        sta     tmp1
        lda     tmp2
        adc     #>ENG_LOW
        sta     tmp2
        sec                     ; a quarter of the way there
        lda     tmp1
        sbc     eng_f
        sta     tmp1
        lda     tmp2
        sbc     eng_f+1
        cmp     #$80
        ror
        ror     tmp1
        cmp     #$80
        ror
        ror     tmp1
        tax
        clc
        lda     tmp1
        adc     eng_f
        sta     eng_f
        sta     tmp1
        txa
        adc     eng_f+1
        sta     eng_f+1
        sta     tmp2
        ldy     #V_ENG
        jsr     freq
        lsr     tmp2            ; its octave below, and a little sharp of it
        ror     tmp1
        clc
        lda     tmp1
        adc     #5
        sta     tmp1
        bcc     :+
        inc     tmp2
:       ldy     #V_ENG2
        jsr     freq
        lda     _car_wreck
        bne     @still
        lda     _in_flags
        lsr                     ; the throttle
        lda     #92
        bcc     :+
        lda     #150
:       .byte   $2C
@still: lda     #0
        pha
        ldy     #V_ENG2
        jsr     vol
        pla
        sta     tmp1
        lsr
        adc     #0
        ldy     #V_ENG
        jsr     vol
        ; the nearest car
        ldy     #V_NEAR
        lda     near_d
        bmi     @far
        eor     #$FF            ; NEAR - 1 less it, times eight
        sec
        adc     #NEAR
        asl
        asl
        asl
        jsr     vol
        lda     near_f
        sta     tmp1
        lda     near_f+1
        sta     tmp2
        jsr     freq
        jmp     @tyres
@far:   lda     #0
        jsr     vol
        ; the tyres
@tyres: ldx     #0
        lda     _car_speed+1
        cmp     #6              ; (too slow for any of it)
        bcc     @is
        lda     _car_lat+1
        bpl     :+
        eor     #$FF
:       ldx     #3
        cmp     #72
        bcs     @is
        dex
        cmp     #60
        bcs     @is
        ldx     #0
        lda     _car_speed+1    ; the wheel hard over, at speed
        cmp     #28
        bcc     @is
        lda     _car_wheel
        bpl     :+
        eor     #$FF
:       cmp     #30
        bcc     @is
        inx
@is:    ldy     #V_TYRE
        cpx     tyres
        beq     @same
        stx     tyres
        lda     #0
        jsr     vol
        ldx     tyres
        beq     @x
        lda     waves-1,x
        jsr     begin
        ldx     tyres
@same:  cpx     #0
        beq     @x
        lda     tf_lo-1,x
        sta     tmp1
        lda     tf_hi-1,x
        sta     tmp2
        cpx     #1              ; the squeal is a little unsteady
        bne     @f
        lda     beat
        and     #6
        asl
        asl
        asl
        adc     tmp1
        sta     tmp1
        bcc     @f
        inc     tmp2
@f:     jsr     freq
        ldx     tyres
        lda     t_vol-1,x
        cpx     #2              ; the kerb: thump, thump
        bne     @v
        lda     beat
        and     #4
        beq     @v
        lda     #200
@v:     jsr     vol
@x:     rts

        .segment "RODATA"
waves:  .byte   W_SQUEAL, W_BASS, W_NOISE
tf_lo:  .byte   <SQUEAL_F, <KERB_F, <GRASS_F
tf_hi:  .byte   >SQUEAL_F, >KERB_F, >GRASS_F
t_vol:  .byte   70, 0, 120

        .segment "CODE"

; voice Y's cue, a sixtieth on
cue:    lda     s_left-V_CUE,y
        beq     @load
        tyx
        dec     s_left-V_CUE,x
        beq     @load
        lda     v_dvol-V_CUE,y  ; the volume on, from 0 to 255
        bmi     @down
        clc
        adc     v_vol-V_CUE,y
        bcc     @vol
        lda     #$FF
        bra     @vol
@down:  clc
        adc     v_vol-V_CUE,y
        bcs     @vol
        lda     #0
@vol:   sta     v_vol-V_CUE,y
        lda     v_flo-V_CUE,y
        clc
        adc     v_dlo-V_CUE,y
        sta     v_flo-V_CUE,y
        lda     v_fhi-V_CUE,y
        adc     v_dhi-V_CUE,y
        sta     v_fhi-V_CUE,y
@sound: lda     v_flo-V_CUE,y
        sta     tmp1
        lda     v_fhi-V_CUE,y
        sta     tmp2
        jsr     freq
        lda     v_vol-V_CUE,y
        jmp     vol
@load:  lda     s_lo-V_CUE,y
        sta     sptr
        lda     s_hi-V_CUE,y
        sta     sptr+1
        lda     (sptr)
        cmp     #ENDS
        bne     :+
        jmp     halt
:       pha
        phy
        tyx
        ldy     #1
        lda     (sptr),y
        sta     v_vol-V_CUE,x
        iny
        lda     (sptr),y
        sta     v_dvol-V_CUE,x
        iny
        lda     (sptr),y
        sta     v_flo-V_CUE,x
        iny
        lda     (sptr),y
        sta     v_fhi-V_CUE,x
        iny
        lda     (sptr),y
        sta     v_dlo-V_CUE,x
        iny
        lda     (sptr),y
        sta     v_dhi-V_CUE,x
        iny
        lda     (sptr),y
        sta     s_left-V_CUE,x
        clc
        lda     sptr
        adc     #8
        sta     s_lo-V_CUE,x
        lda     sptr+1
        adc     #0
        sta     s_hi-V_CUE,x
        ply
        jsr     @sound
        pla
        jmp     begin
