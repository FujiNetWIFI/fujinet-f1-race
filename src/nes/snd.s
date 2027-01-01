;
; snd.s -- the NES's sound (the APU). For now: nothing (the calls are
; here, and silent).
;
        .export _snd_init, _snd_vbi, _snd_cue, _snd_race, snd_pitch

        .segment "CODE"
_snd_init:
_snd_vbi:
_snd_cue:
_snd_race:
snd_pitch:
        rts
