;
; snd.s -- the NES's sound: the APU's two pulses, its triangle and its
; noise (as src/atari/snd.s has it, with a voice for each part).
;
;   the engine  the triangle, a hum from some 36 Hz at a standstill to
;               122 at the gear's best, and the first pulse an octave
;               over it (the same timer: a pulse's step is half the
;               triangle's), thin and buzzing: louder on the throttle.
;               The pitch is the car's speed as a part of its gear's
;               best: it climbs through a gear and falls back at a
;               change up. snd_pitch works it out, every fourth frame.
;   the tyres   the noise: a squeal with the wheel hard over at speed (its
;               short sequence, which is a tone); a rumble on the kerb; a
;               hiss on the grass
;   cues        the lamps, the green, a bump, a wreck, the flag, and the
;               menus' own: a list of notes each (frames, volume, timer),
;               on the second pulse or the noise, which the tyres give
;               up for the note
;
; snd_vbi is the vertical blank's part: a few stores. A console at 50 Hz
; has a slower clock too (PAL: 1.66 MHz for 1.79): the engine's timer is
; scaled for it; the cues are a semitone flat there and a fifth longer.
;
        .export _snd_init, _snd_vbi, _snd_cue, _snd_race, snd_pitch
        .importzp _car_speed, _car_lat, _car_wheel, _car_gear, _car_wreck, _in_flags, _nes_region
        .importzp tmp1, tmp2, tmp3, tmp4

SQ1_VOL = $4000
SQ1_SWEEP = $4001
SQ1_LO  = $4002
SQ1_HI  = $4003
SQ2_VOL = $4004
SQ2_SWEEP = $4005
SQ2_LO  = $4006
SQ2_HI  = $4007
TRI_LIN = $4008
TRI_LO  = $400A
TRI_HI  = $400B
NOI_VOL = $400C
NOI_LO  = $400E
NOI_HI  = $400F
APU_ON  = $4015

; The engine's timer at a standstill, and what a step of pitch takes off it
; (96 steps and a little to the gear's best: the Atari's AUDF, whose note is
; 4261 Hz / (AUDF + 1); the triangle's is the clock / 32 / (timer + 1)).
T_LOW   = 1561
T_STEP  = 13
T_LOWP  = 1450          ; PAL's clock
T_STEPP = 12
X_MOST  = 96

CONST   = $30           ; a volume that is what it says, and a note that does not run out
DUTY8   = $00           ; a pulse an eighth of its period wide,
DUTY2   = $80           ; and a half

        .zeropage
eng_new: .res 1         ; the engine's timer has changed (eng_t)
racing: .res 1          ; the race's screen is on: the engine runs
cue:    .res 1          ; where the cue is in its list (0: none)
cue_t:  .res 1          ; frames of its note left
cue_n:  .res 1          ; its note is the noise's
beat:   .res 1

        .bss
eng_t:  .res 2          ; the engine's timer, as snd_pitch left it
eng_hi: .res 1          ; ...and the high bits the APU has ($FF: none)
eng_on: .res 1          ; the triangle is sounding

        .segment "RODATA"
; a gear's pitch for its speed: the speed's top eight bits (of fourteen)
; times this, a 128th of that, is how far up from the lowest it is
gearup: .byte   192, 107, 73, 57
; The cues' notes: frames, the volume's register, the timer's low byte, its
; high bits ($FF: the noise, and the low byte is its rate); 0 ends a cue.
; (A pulse's note is the clock / 16 / (timer + 1).)
notes:  .byte   0                       ; (a cue's place in the list is never 0)
n_tick  = * - notes
        .byte   2, CONST | DUTY2 | 6, 212, 0, 0
n_go    = * - notes
        .byte   3, CONST | DUTY2 | 8, 142, 0,  3, CONST | DUTY2 | 8, 107, 0,  0
n_no    = * - notes
        .byte   6, CONST | DUTY2 | 8, <702, >702,  0
n_lamp  = * - notes
        .byte   8, CONST | DUTY2 | 10, 254, 0,  0
n_green = * - notes
        .byte   30, CONST | DUTY2 | 10, 125, 0,  0
n_bump  = * - notes
        .byte   4, CONST | 10, 12, $FF,  0
n_crash = * - notes
        .byte   10, CONST | 15, 9, $FF,  10, CONST | 11, 12, $FF,  20, CONST | 6, 14, $FF,  0
n_flag  = * - notes
        .byte   6, CONST | DUTY2 | 8, 212, 0,  6, CONST | DUTY2 | 8, 167, 0,  14, CONST | DUTY2 | 8, 125, 0,  0
cues:   .byte   n_tick, n_go, n_no, n_lamp, n_green, n_bump, n_crash, n_flag

        .segment "CODE"

; void snd_init(void)
_snd_init:
        lda     #0
        sta     racing
        sta     cue
        sta     cue_t
        sta     cue_n
        sta     eng_new
        sta     eng_on
        lda     #<T_LOW
        sta     eng_t
        lda     #>T_LOW
        sta     eng_t+1
        lda     #$0F            ; the two pulses, the triangle, the noise
        sta     APU_ON
        lda     #$08            ; no sweep (and its adder the other way: a long timer is not silenced)
        sta     SQ1_SWEEP
        sta     SQ2_SWEEP
        ; (on into silence)

; all four, silent
hush:   lda     #CONST
        sta     SQ1_VOL
        sta     SQ2_VOL
        sta     NOI_VOL
        lda     #$80            ; the triangle: its counter is loaded with nothing
        sta     TRI_LIN
        sta     TRI_HI
        lda     #0
        sta     eng_on
        lda     #$FF
        sta     eng_hi
        rts

; void __fastcall__ snd_race(uint8_t on): the engine and the tyres, on or off
_snd_race:
        sta     racing
        cmp     #0
        bne     @x
        lda     #CONST
        sta     SQ1_VOL
        sta     NOI_VOL
        lda     #$80
        sta     TRI_LIN
        sta     TRI_HI
        lda     #0
        sta     eng_on
        lda     #$FF
        sta     eng_hi
@x:     rts

; void __fastcall__ snd_cue(uint8_t which): begin a cue (it takes the place
; of one that is playing)
_snd_cue:
        tax
        lda     #0              ; (the blank leaves a cue alone while its place is none)
        sta     cue
        sta     cue_n
        lda     #1
        sta     cue_t           ; its first note at the next blank
        lda     cues,x
        sta     cue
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
        cmp     #X_MOST
        bcc     @in
@top:   lda     #X_MOST         ; over the gear's best: no higher than a little past it
@in:    sta     tmp1            ; the steps up: times 12 (4 + 8), and once more for 13
        sta     tmp3
        lda     #0
        sta     tmp2
        asl     tmp1
        rol     tmp2
        asl     tmp1
        rol     tmp2            ; 4
        lda     tmp1
        sta     tmp4
        ldx     tmp2
        asl     tmp1
        rol     tmp2            ; 8
        clc
        lda     tmp1
        adc     tmp4
        sta     tmp1
        txa
        adc     tmp2
        sta     tmp2            ; 12
        ldx     _nes_region
        dex
        beq     @pal
        clc
        lda     tmp1
        adc     tmp3
        sta     tmp1
        bcc     @ntsc
        inc     tmp2
@ntsc:  lda     #0              ; (the blank takes the two bytes together or not at all)
        sta     eng_new
        sec
        lda     #<T_LOW
        sbc     tmp1
        sta     eng_t
        lda     #>T_LOW
        sbc     tmp2
        sta     eng_t+1
        inc     eng_new
        rts
@pal:   lda     #0
        sta     eng_new
        sec
        lda     #<T_LOWP
        sbc     tmp1
        sta     eng_t
        lda     #>T_LOWP
        sbc     tmp2
        sta     eng_t+1
        inc     eng_new
        rts

; The vertical blank's part.
_snd_vbi:
        inc     beat
        ; the engine: the triangle, and the first pulse over it
        lda     racing
        beq     @cue
        lda     _car_wreck
        beq     @runs
        lda     eng_on          ; wrecked: it stops
        beq     @cue
        lda     #CONST
        sta     SQ1_VOL
        lda     #$80
        sta     TRI_LIN
        sta     TRI_HI
        lda     #0
        sta     eng_on
        lda     #$FF
        sta     eng_hi
        bne     @cue            ; (always)
@runs:  lda     eng_on
        bne     @note
        lda     #$FF            ; it starts: the triangle's counter never runs out
        sta     TRI_LIN
        sta     eng_hi
        sta     eng_on
        sta     eng_new
@note:  lda     eng_new
        beq     @vol
        lda     #0
        sta     eng_new
        lda     eng_t
        sta     SQ1_LO
        sta     TRI_LO
        lda     eng_t+1         ; the high bits: only when they change (the pulse begins again at a write)
        cmp     eng_hi
        beq     @vol
        sta     eng_hi
        sta     SQ1_HI
        sta     TRI_HI
@vol:   lda     _in_flags
        lsr     a               ; the throttle
        lda     #CONST | DUTY8 | 3
        bcc     @v
        lda     #CONST | DUTY8 | 6
@v:     sta     SQ1_VOL
        ; a cue: the second pulse, or the noise
@cue:   lda     cue
        beq     @tyres
        dec     cue_t
        bne     @held
        tax                     ; its next note
        lda     notes,x
        beq     @end
        sta     cue_t
        lda     notes+3,x
        cmp     #$FF
        beq     @noise
        sta     SQ2_HI
        lda     notes+2,x
        sta     SQ2_LO
        lda     notes+1,x
        sta     SQ2_VOL
        lda     #CONST          ; (the noise is not the cue's, if it was)
        sta     NOI_VOL
        lda     #0
        beq     @next           ; (always)
@noise: lda     notes+1,x
        sta     NOI_VOL
        lda     notes+2,x
        sta     NOI_LO
        lda     #$08
        sta     NOI_HI
        lda     #CONST
        sta     SQ2_VOL
        lda     #1
@next:  sta     cue_n
        txa
        clc
        adc     #4
        sta     cue
@held:  lda     cue_n           ; (the noise is the cue's: no tyres)
        beq     @tyres
        rts
@end:   sta     cue
        sta     cue_n
        lda     #CONST
        sta     SQ2_VOL
        sta     NOI_VOL
        ; the tyres: the noise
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
        lda     beat            ; a squeal, a little unsteady: the short sequence, two rates
        and     #2
        lsr     a
        ora     #$82
        sta     NOI_LO
        lda     #CONST | 5
        bne     @loud           ; (always)
@kerb:  lda     beat            ; a rumble: a low thump every fourth frame
        and     #3
        bne     @quiet
        lda     #13
        sta     NOI_LO
        lda     #CONST | 9
        bne     @loud           ; (always)
@grass: lda     #6
        sta     NOI_LO
        lda     #CONST | 3
@loud:  sta     NOI_VOL
        lda     #$08
        sta     NOI_HI
@x:     rts
@quiet: lda     #CONST
        sta     NOI_VOL
        rts
