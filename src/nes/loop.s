;
; loop.s -- the NES's timed loop: the road's 112 lines (crt0.s has the
; frame; rowsum.inc the sums it does between a line's writes). It is
; entered from MMC3's third interrupt, a cycle's doubt in when, with the
; end of line 126 just gone.
;
; Everything here is counted in cycles: no branch crosses a page, the
; tables' reads do not (a page each, and a set's entries inside it).
;
; A line's blank is dots 257 to 320 of its 341 (a cycle is three dots;
; 3.2 at 50 Hz): the slide's write must come after the line's last pixel
; is out, the tiles' bank before the next line's first tiles are fetched.
; tools/nessim's `events` says where they fall.
;
        .export         loop
        .import         loop_out, t_nt, t_ys, t_xs, t_lo, t_bank, t_ylo, t_ddx, t_ddxs
        .importzp       _shown, _nes_region, wsl, wsm, wsh, wdxl, wdxm, wdxh, sumy, zend
        .include        "nes.inc"
        .include        "tables.inc"
        .include        "rowsum.inc"

.segment "LOOP"
base:

; How long after the third interrupt the loop's first blank is.
LEAD_NTSC = 12
LEAD_PAL  = 3

rts12:  rts                     ; (a JSR here and back: twelve cycles)

; n cycles of nothing (2, or 4 and more... and 3, 5). The carry is kept.
.macro  delay   n
        .if (n) = 1 || (n) < 0
        .error  "a delay of one cycle, or less than none"
        .endif
        .if (n) >= 14
        jsr     rts12
        delay   (n) - 12
        .elseif ((n) & 1) = 1
        bit     $00
        delay   (n) - 3
        .elseif (n) > 0
        nop
        delay   (n) - 2
        .endif
.endmacro

; before a line's blank: what only the PPU's own copy of the address
; hears (16 cycles)
.macro  AHEAD
        lda     t_nt,x
        sta     PPUADDR
        lda     t_ys,x
        sta     PPUSCROLL
.endmacro

; in the blank: the slide and the source line to the PPU, the road's tiles
; to MMC3 (24 cycles: the three writes are eight apart)
.macro  BLANK
        lda     t_xs,x
        sta     PPUSCROLL
        lda     t_lo,x
        sta     PPUADDR
        lda     t_bank,x
        sta     MMC3_DATA
.endmacro

; A row: two lines of l1 and l2 cycles, with the sums of the row Y has
; between their writes, and `after` cycles of the loop's own counting to
; follow. (If the first half of the sums would have a branch across a
; page, it is begun in the next: the jump there is three of the line's
; spare cycles.)
.macro  ROW     l1, l2, after
        .local  over
        AHEAD
        BLANK
        .if ((* - base) & $FF) > $100 - 42 && ((* - base) & $FF) < $100 - 4
        jmp     over
        .res    $100 - ((* - base) & $FF)
over:   SUMS1   1
        delay   (l1) - 40 - SUMS1_CYCLES - 3
        .else
        SUMS1   1
        delay   (l1) - 40 - SUMS1_CYCLES
        .endif
        AHEAD
        BLANK
        SUMS2
        dey
        inx
        delay   (l2) - 40 - SUMS2_CYCLES - 4 - (after)
.endmacro

; The third interrupt: its six bytes on the stack are no one's (the
; second's are the way back).
loop:   tsx                     ; 2
        txa                     ; 2
        clc                     ; 2
        adc     #6              ; 2
        tax                     ; 2
        txs                     ; 2
        sta     MMC3_IRQOFF     ; 4
        lda     #SEL_R2         ; 2
        sta     MMC3_SEL        ; 4
        ldy     sumy            ; 3   the sums' set, from its last entry: the nearest row first
        ldx     _shown          ; 3   the set on the screen, from its first: the top row
        lda     _nes_region     ; 3
        cmp     #1              ; 2
        bne     ntsc            ; 3
        jmp     pal
ntsc:   .assert >* = >(ntsc - 2), error, "the loop: a branch across a page"
        ; NTSC, and a Dendy: a line is 113 2/3 cycles. Six lines, 18 times;
        ; then four.
        clc                     ; 2
        txa                     ; 2
        adc     #54             ; 2
        sta     zend            ; 3
        delay   LEAD_NTSC
six:    ROW     114, 114, 0
        ROW     113, 114, 0
        ROW     114, 113, 8
        cpx     zend            ; 3
        bcs     last            ; 2
        jmp     six             ; 3
last:   .assert >* = >(last - 3), error, "the loop: a branch across a page"
        nop                     ; (the branch taken was 3 where the other way is 5)
        ROW     114, 114, 0
        ROW     113, 114, 0
        jmp     loop_out

        ; PAL: a line is 106 9/16 cycles. Sixteen lines, seven times.
pal:    clc
        txa
        adc     #VIEW_N
        sta     zend
        delay   LEAD_PAL
sixteen:
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     107, 106, 0
        ROW     107, 106, 0
        ROW     107, 106, 0
        ROW     107, 107, 8
        cpx     zend
        bcs     done
        jmp     sixteen
done:   jmp     loop_out
