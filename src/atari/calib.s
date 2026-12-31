;
; calib.s -- (the test build's) a loop of a known length, for the rigs to
; learn how many of a frame's cycles the 6502 has: 65,536 turns of DEY, BNE
; (5 cycles a turn, one less each 256th, and 5 more for the outer loop's):
; 328,960 cycles.
;
        .export _calib
        .import _vbi_count
        .export _calib_frames, _calib_line
        .include "hw.inc"

        .bss
_calib_frames: .res 1
_calib_line:   .res 2

        .code
_calib: lda     VCOUNT
        sta     _calib_line
        lda     _vbi_count
        sta     _calib_frames
        ldx     #0
        ldy     #0
@l:     dey
        bne     @l
        dex
        bne     @l
        sec
        lda     _vbi_count
        sbc     _calib_frames
        sta     _calib_frames
        lda     VCOUNT
        sta     _calib_line+1
        rts
