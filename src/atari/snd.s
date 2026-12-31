;
; snd.s -- the sound. POKEY's voices 3 and 4 clock the serial port while
; the stream is on (nstream.s), so there are two: voice 1 is the engine,
; voice 2 everything else, one thing at a time (a cue over the tyres).
;
;   the engine  a buzz (the 4-bit polynomial) whose pitch is the car's
;               speed as a part of its gear's best: it climbs through a
;               gear and falls back at a change up. Louder on the
;               throttle. snd_pitch works it out, every fourth frame.
;   the tyres   a squeal with the wheel hard over at speed; a rumble on the
;               kerb; a hiss on the grass
;   cues        the lamps, the green, a bump, a wreck, the flag, and the
;               menus' own: a list of notes each (frames, pitch, voice)
;
; snd_vbi is the vertical blank's part: a few stores.
;
        .export _snd_init, _snd_vbi, _snd_cue, _snd_race, snd_pitch
        .importzp _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _in_flags
        .importzp tmp1, tmp2

        .include "hw.inc"

AUDF2   = POKEY + $02
AUDC2   = POKEY + $03
F_LOW   = 118           ; the engine's pitch at a standstill (AUDF: the more, the lower),
F_HIGH  = 34            ; and at the gear's best

        .bss
racing: .res 1          ; the race's screen is on: the engine runs
eng_f:  .res 1
cue:    .res 1          ; where the cue is in its list (0: none)
cue_t:  .res 1          ; frames of its note left
beat:   .res 1

        .rodata
; a gear's pitch for its speed: the speed's top eight bits (of fourteen)
; times this, a 128th of that, is how far up from F_LOW it is
gearup: .byte   192, 107, 73, 57
; the cues' notes: frames, AUDF, AUDC; 0 ends a cue
notes:
n_tick  = * - notes
        .byte   2, 60, $A6, 0
n_go    = * - notes
        .byte   3, 40, $A8, 3, 30, $A8, 0
n_no    = * - notes
        .byte   6, 200, $A8, 0
n_lamp  = * - notes
        .byte   8, 72, $AA, 0
n_green = * - notes
        .byte   30, 35, $AA, 0
n_bump  = * - notes
        .byte   4, 30, $86, 0
n_crash = * - notes
        .byte   10, 40, $8C, 10, 80, $88, 20, 160, $84, 0
n_flag  = * - notes
        .byte   6, 60, $A8, 6, 47, $A8, 14, 35, $A8, 0
cues:   .byte   n_tick, n_go, n_no, n_lamp, n_green, n_bump, n_crash, n_flag

        .code

; void snd_init(void)
_snd_init:
        lda     #0
        sta     racing
        sta     cue
        sta     cue_t
        sta     AUDC1
        sta     AUDC2
        lda     #F_LOW
        sta     eng_f
        rts

; void __fastcall__ snd_race(uint8_t on): the engine and the tyres, on or off
_snd_race:
        sta     racing
        cmp     #0
        bne     @x
        sta     AUDC1
        ldx     cue
        bne     @x
        sta     AUDC2
@x:     rts

; void __fastcall__ snd_cue(uint8_t which): begin a cue (it takes the place
; of one that is playing)
_snd_cue:
        tax
        lda     cues,x
        php
        sei
        sta     cue
        lda     #1
        sta     cue_t           ; (its first note at the next blank)
        plp
        rts

; The engine's pitch for the car as it is (run.s: every fourth frame).
snd_pitch:
        lda     _car_speed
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
        asl     a               ; (a 128th of the product: its top byte, doubled)
        bcs     @top
        cmp     #F_LOW - F_HIGH + 12
        bcc     @in
@top:   lda     #F_LOW - F_HIGH + 12    ; over the gear's best: no higher than a little past it
@in:    eor     #$FF
        sec
        adc     #F_LOW
        sta     eng_f
        rts

; The vertical blank's part.
_snd_vbi:
        inc     beat
        ; voice 1: the engine
        lda     racing
        beq     @two
        lda     eng_f
        sta     AUDF1
        lda     _car_wreck
        bne     @off
        lda     _in_flags
        lsr     a               ; the throttle
        lda     #$C5
        bcc     @v
        lda     #$C8
@v:     .byte   $2C
@off:   lda     #0
        sta     AUDC1
        ; voice 2: a cue, or the tyres
@two:   lda     cue
        beq     @tyres
        dec     cue_t
        bne     @x
        tax                     ; its next note
        lda     notes,x
        beq     @end
        sta     cue_t
        lda     notes+1,x
        sta     AUDF2
        lda     notes+2,x
        sta     AUDC2
        txa
        clc
        adc     #3
        sta     cue
@x:     rts
@end:   sta     cue
        sta     AUDC2
        rts
@tyres: lda     racing
        beq     @x
        lda     _car_speed+1
        cmp     #6              ; (too slow for any of it)
        bcc     @quiet
        lda     _car_lat+1
        bpl     @abs
        eor     #$FF
@abs:   cmp     #72
        bcs     @grass
        cmp     #60
        bcs     @kerb
        lda     _car_speed+1    ; the wheel hard over, at speed
        cmp     #28
        bcc     @quiet
        lda     _car_wheel
        bpl     @w
        eor     #$FF
@w:     cmp     #30
        bcc     @quiet
        lda     beat            ; a squeal, a little unsteady
        and     #2
        lsr     a
        adc     #13
        sta     AUDF2
        lda     #$A4
        sta     AUDC2
        rts
@kerb:  lda     beat            ; a rumble: a low thump every fourth frame
        and     #3
        bne     @quiet
        lda     #220
        sta     AUDF2
        lda     #$C8
        sta     AUDC2
        rts
@grass: lda     #90
        sta     AUDF2
        lda     #$83
        sta     AUDC2
        rts
@quiet: lda     #0
        sta     AUDC2
        rts
