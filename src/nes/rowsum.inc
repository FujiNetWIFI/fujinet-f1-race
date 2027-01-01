;
; rowsum.inc -- a row's sums, for a set of the rows' tables whose slices'
; part is done (road.s): the set's entry is Y, the nearest row's first
; (the set's last). They are done by the timed loop between a line's
; writes to the PPU (loop.s), and once in a plain loop for a race's first
; frame (road.s): so every way through them is the same number of cycles,
; and nothing here touches X.
;
; ws is the row's slide, 24 bits: pixels in its middle byte, and its top
; byte says which table they are in (0: the road's; $FF: the one beside
; it; anything else: the row is all ground). wdx is the lean a row, with
; its sign in a byte of its own. Up a row, the slide is less by the lean,
; and the lean more by the bend of the row's slice.
;
; SUMS1: the slide into t_nt and t_xs, and t_lo from it and t_ylo; then the
; first byte of `the slide less the lean`. SUMS2: the other two; the lean
; on by the row's bend (t_ddx, t_ddxs). The carry goes from the one to the
; other: nothing between them may change it.
;
SUMS1_CYCLES = 54
SUMS1_BYTES  = 64
SUMS2_CYCLES = 51

; the frame's slide and lean at the eye, as the program left them (road.s)
.macro  PARAMS
        lda     _f_sl
        sta     wsl
        lda     _f_sm
        sta     wsm
        lda     _f_sh
        sta     wsh
        lda     _f_dxl
        sta     wdxl
        lda     _f_dxm
        sta     wdxm
        asl     a               ; its sign, a byte of it
        lda     #0
        sbc     #0
        eor     #$FF
        sta     wdxh
.endmacro

.macro  SUMS1   timed
        .local  ta, tb, join, n1, n2, first
first:  lda     wsh             ; 3
        beq     ta              ; 2
n1:     cmp     #$FF            ; 2
        beq     tb              ; 2
n2:     lda     #$84            ; 2   all ground: the table beside, not slid (and bit 7 to say so)
        sta     t_nt,y          ; 5
        lda     #0              ; 2
        sta     t_xs,y          ; 5
        nop                     ; 2
        jmp     join            ; 3   (28)
tb:     lda     #4              ; 2
        sta     t_nt,y          ; 5
        lda     wsm             ; 3
        sta     t_xs,y          ; 5
        jmp     join            ; 3   (28)
ta:     sta     t_nt,y          ; 5   (A is 0)
        lda     wsm             ; 3
        sta     t_xs,y          ; 5
        nop                     ; 9 of nothing (A is the slide still)
        nop
        nop
        bit     $00             ;     (28)
join:   lsr     a               ; 2
        lsr     a               ; 2
        lsr     a               ; 2
        ora     t_ylo,y         ; 4
        sta     t_lo,y          ; 5   (43)
        sec                     ; 2
        lda     wsl             ; 3
        sbc     wdxl            ; 3
        sta     wsl             ; 3   (54)
        .ifnblank timed
        .assert >n1 = >ta, error, "a row's sums: a branch across a page"
        .assert >n2 = >tb, error, "a row's sums: a branch across a page"
        .endif
        .assert * - first = SUMS1_BYTES, error, "a row's sums: SUMS1_BYTES"
.endmacro

.macro  SUMS2
        lda     wsm             ; 3
        sbc     wdxm            ; 3
        sta     wsm             ; 3
        lda     wsh             ; 3
        sbc     wdxh            ; 3
        sta     wsh             ; 3   (18)
        clc                     ; 2
        lda     wdxl            ; 3
        adc     t_ddx,y         ; 4
        sta     wdxl            ; 3
        lda     wdxm            ; 3
        adc     t_ddxs,y        ; 4
        sta     wdxm            ; 3   (40)
        asl     a               ; 2   its sign, a byte of it
        lda     #0              ; 2
        sbc     #0              ; 2
        eor     #$FF            ; 2
        sta     wdxh            ; 3   (51)
.endmacro
