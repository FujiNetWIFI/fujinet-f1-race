;
; snd.asm -- the Master System's sound: the SN76489 in the console.
;
;   the engine  the noise channel, as a tone: its periodic noise clocked by
;               the third tone channel (which is silent) is a sixteenth of
;               that channel's note, low enough for an engine. The pitch
;               rises through a gear and falls at the change up, the same
;               notes as the NES's triangle (snd_pitch works the period
;               out, every fourth frame; the blank writes it).
;   cues        the lamps, the green, a bump, a wreck, the flag, and the
;               menus' own: a list of notes each (frames, loudness,
;               period), on the first tone channel, or the noise, which
;               the engine gives up for the note.
;
; Every byte to the chip is the blank's (snd_frame): a note is two bytes,
; and the program's must not come between the interrupt's.
;
        PUBLIC  _snd_init, _snd_cue, _snd_race, _snd_pitch, snd_frame
        EXTERN  _car_speed, _car_gear

        defc    PSG = $7F
        defc    N_LOW = 195             ; the engine's period at a standstill (36 Hz), and a step of pitch is 13/8 off it
        defc    NOISE = $FF             ; a note's period: the noise, and the byte before is its rate

        SECTION bss_user
racing: defs 1                  ; the race's screen is on: the engine runs
eng_n:  defs 1                  ; the engine's period, as snd_pitch left it,
eng_was: defs 1                 ; and as the chip has it
cue:    defs 2                  ; where the cue is in its list (0: none)
cue_t:  defs 1                  ; frames of its note left
cue_n:  defs 1                  ; its note is the noise's
new_cue: defs 1                 ; a cue asked for (its number and 1)

        SECTION rodata_user
; a gear's pitch for its speed: the speed's top eight bits (of fourteen)
; times this, a 128th of that, is how far up from the lowest it is
gearup: defb    192, 107, 73, 57
; The cues' notes: frames, loudness (15 the most), the period's low byte,
; its high bits (NOISE: the noise, and the low byte is its rate); 0 ends.
n_tick: defb    2, 6, 213, 0, 0
n_go:   defb    3, 8, 143, 0,  3, 8, 108, 0,  0
n_no:   defb    6, 8, 703 & 255, 703 / 256,  0
n_lamp: defb    8, 10, 255, 0,  0
n_green: defb   30, 10, 126, 0,  0
n_bump: defb    4, 10, 6, NOISE,  0
n_crash: defb   10, 15, 5, NOISE,  10, 11, 6, NOISE,  20, 6, 6, NOISE,  0
n_flag: defb    6, 8, 213, 0,  6, 8, 168, 0,  14, 8, 126, 0,  0
cues:   defw    n_tick, n_go, n_no, n_lamp, n_green, n_bump, n_crash, n_flag

        SECTION code_user

; void snd_init(void): all four channels silent
_snd_init:
        di
        xor     a
        ld      (racing),a
        ld      (new_cue),a
        ld      (cue_t),a
        ld      (cue_n),a
        ld      h,a
        ld      l,a
        ld      (cue),hl
        call    quiet
        ei
        ret
quiet:  ld      a,$9F
        out     (PSG),a
        ld      a,$BF
        out     (PSG),a
        ld      a,$DF
        out     (PSG),a
        ld      a,$FF
        out     (PSG),a
        ret

; void snd_cue(uint8_t cue): the blank begins it
_snd_cue:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        inc     a
        ld      (new_cue),a
        ret

; void snd_race(uint8_t on): the engine with the race's screen
_snd_race:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (racing),a
        ld      a,N_LOW
        ld      (eng_n),a
        xor     a
        ld      (eng_was),a
        ret

; void snd_pitch(void): the engine's period for the car's speed and gear
_snd_pitch:
        ld      hl,(_car_speed)
        add     hl,hl
        add     hl,hl
        ld      e,h             ; the speed's top eight bits
        ld      a,(_car_gear)
        and     3
        ld      c,a
        ld      b,0
        ld      hl,gearup
        add     hl,bc
        ld      a,(hl)
        ld      d,b
        ld      h,b
        ld      l,b
        ld      b,8
sp_1:   add     hl,hl
        rla
        jr      nc,sp_2
        add     hl,de
sp_2:   djnz    sp_1
        add     hl,hl           ; a 128th of it: how far up
        ld      a,h
        cp      112
        jr      c,sp_3
        ld      a,112
sp_3:   ld      l,a             ; 13/8 of that off the lowest's period
        ld      h,0
        ld      d,h
        ld      e,l
        add     hl,hl
        add     hl,de
        add     hl,hl
        add     hl,hl
        add     hl,de
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        ld      a,N_LOW
        sub     l
        ld      (eng_n),a
        ret

; the blank's part
snd_frame:
        ; a cue asked for: its first note
        ld      a,(new_cue)
        or      a
        jr      z,sf_note
        dec     a
        add     a,a
        ld      e,a
        ld      d,0
        xor     a
        ld      (new_cue),a
        ld      hl,cues
        add     hl,de
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        jr      sf_next
sf_note:
        ld      a,(cue_t)
        or      a
        jr      z,sf_eng
        dec     a
        ld      (cue_t),a
        jr      nz,sf_eng
        ld      hl,(cue)
sf_next:
        ld      a,(hl)          ; frames (0: the cue is over)
        or      a
        jr      nz,sf_on
        ld      h,a
        ld      l,a
        ld      (cue),hl
        ld      a,$9F           ; the tone off; the noise is the engine's again
        out     (PSG),a
        ld      a,(cue_n)
        or      a
        jr      z,sf_eng
        xor     a
        ld      (cue_n),a
        ld      (eng_was),a
        ld      a,$FF
        out     (PSG),a
        jr      sf_eng
sf_on:  ld      (cue_t),a
        inc     hl
        ld      a,(hl)          ; how loud
        cpl
        and     15
        ld      c,a
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      a,(hl)
        inc     hl
        ld      (cue),hl
        cp      NOISE
        jr      z,sf_noise
        ld      d,a             ; a tone: its period's low four bits, then the rest
        ld      a,e
        and     15
        or      $80
        out     (PSG),a
        ld      a,e
        srl     d
        rra
        srl     d
        rra
        rrca
        rrca
        and     63
        out     (PSG),a
        ld      a,c
        or      $90
        out     (PSG),a
        jr      sf_eng
sf_noise:
        ld      a,1
        ld      (cue_n),a
        ld      a,e             ; white noise, at one of its own three rates
        and     3
        or      $E4
        out     (PSG),a
        ld      a,c
        or      $F0
        out     (PSG),a
        ; the engine: its period when it has changed
sf_eng: ld      a,(racing)
        or      a
        jr      z,sf_off
        ld      a,(cue_n)
        or      a
        ret     nz
        ld      a,(eng_was)
        or      a
        jr      nz,sf_per
        ld      a,$E3           ; (once: the noise as a tone, at the third channel's rate)
        out     (PSG),a
        ld      a,$F4
        out     (PSG),a
sf_per: ld      a,(eng_n)
        ld      hl,eng_was
        cp      (hl)
        ret     z
        ld      (hl),a
        ld      e,a
        and     15
        or      $C0
        out     (PSG),a
        ld      a,e
        rrca
        rrca
        rrca
        rrca
        and     15
        out     (PSG),a
        ret
sf_off: ld      a,(eng_was)
        or      a
        ret     z
        xor     a
        ld      (eng_was),a
        ld      a,(cue_n)
        or      a
        ret     nz
        ld      a,$FF
        out     (PSG),a
        ret
