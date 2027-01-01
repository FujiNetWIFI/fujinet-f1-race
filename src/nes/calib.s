;
; calib.s -- the test build's measure of a frame's cycles (src/test.c: not
; made for the NES yet: the timed loop's share is known, 112 lines).
;
        .export _calib
        .segment "CODE"
_calib: rts
