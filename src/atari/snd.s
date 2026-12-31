;
; snd.s -- the sound (sound.h). Not yet: the hooks only.
;
        .export _snd_init, _snd_vbi, _snd_cue, _snd_engine, _snd_tyres
        .code
_snd_init:
_snd_vbi:
_snd_cue:
_snd_tyres:
        rts
_snd_engine:
        jmp     popa
        .import popa
