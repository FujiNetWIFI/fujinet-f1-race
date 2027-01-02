;
; start.s -- the Apple II client's start: the loader (tools/a2loader) has
; put every piece where it goes, ProDOS's memory among it, and jumps here
; with the machine in A (0 a II or II+, 1 a //e, 2 a //c). There is no way
; back to ProDOS: a program that is left is a machine turned off, as a
; game's is.
;
; The screens of words have their code packed, out of the way (tools/a2pack:
; the most of it in the language card's other 4K), and run it from where
; the picture's pages are; ui_back puts it there again after a race.
;
        .export __STARTUP__ : absolute = 1
        .export _ui_back, _machine, ui_rest
        .import _main, _frame_tick, __LOWBSS_START__, __LOWBSS_LAST__, __TOPBSS_START__, __TOPBSS_LAST__
        .importzp c_sp

UI      = $2000
STACKTOP = $C000

        .zeropage
src:    .res 2
dst:    .res 2
bits:   .res 1
len:    .res 2
off:    .res 2
from:   .res 2
        .segment "STARTUP"
start:  sei
        cld
        ldx     #$FF
        txs
        sta     _machine
        bit     $C083
        bit     $C083
        lda     #$A5            ; (a rig counts what is left of the stacks)
        ldx     #$F0
:       sta     a:$00FF,x
        dex
        bne     :-
        lda     #0
        ldx     #$6F
:       sta     $80,x
        dex
        bpl     :-
        lda     #>__LOWBSS_START__      ; what is kept, zeroed
        ldx     #<__LOWBSS_LAST__
        ldy     #>__LOWBSS_LAST__
        jsr     zero
        lda     #>__TOPBSS_START__
        ldx     #<__TOPBSS_LAST__
        ldy     #>__TOPBSS_LAST__
        jsr     zero
        lda     #$A5
        ldx     #0
:       sta     $BF00,x
        inx
        bne     :-
        lda     #<STACKTOP
        sta     c_sp
        lda     #>STACKTOP
        sta     c_sp+1
        jsr     _ui_back
        jsr     _main
:       jmp     :-

; zeroed: one of the two stretches (A: its first page) up to Y, X
zero:   stx     dst
        sty     dst+1
        sta     src+1
        lda     #<__LOWBSS_START__
        ldy     src+1
        cpy     #>__TOPBSS_START__
        bne     :+
        lda     #<__TOPBSS_START__
:       sta     src
        ldy     #0
:       lda     src
        cmp     dst
        lda     src+1
        sbc     dst+1
        bcs     :+
        tya
        sta     (src),y
        inc     src
        bne     :-
        inc     src+1
        bne     :-              ; (always)
:       rts

; The packed code (cmd/a2pack, which is ZX0's way of it): a bit 0 and a
; count: so many bytes as they are; then a bit: 0 a copy from as far back
; as the last, 1 from a new place; after a copy, 0: bytes as they are, 1: a
; copy from a new place. A count is Elias's gamma, its bits by turns with
; one that says whether there are more.
        .data
_machine: .byte 0
ui_rest: .addr  0               ; where the rest of it is (cmd/a2pack writes it)
        .code
_ui_back:
        lda     #<$D000
        sta     src
        sta     dst
        lda     #>$D000
        sta     src+1
        lda     #>UI
        sta     dst+1
        lda     #$80
        sta     bits
        bit     $C088           ; the card's other 4K, to be read
        ; bytes as they are
lits:   jsr     count
        ldy     #0
:       jsr     byte
        sta     (dst),y
        inc     dst
        bne     :+
        inc     dst+1
:       jsr     less
        bne     :--
        jsr     bit1
        bcs     new
        jsr     count           ; from as far back
        jsr     copy
        jsr     bit1
        bcc     lits
new:    jsr     count           ; the place's pages and one; 256 is the end
        lda     len+1
        bne     done
        ldx     len
        dex
        stx     off+1
        jsr     byte
        sta     off
        jsr     count
        inc     len             ; (two at the least)
        bne     :+
        inc     len+1
:       jsr     copy
        jsr     bit1
        bcs     new
        bcc     lits            ; (always)
done:   bit     $C083
        bit     $C083
        jmp     _frame_tick

copy:   clc                     ; off and one back
        lda     dst
        sbc     off
        sta     from
        lda     dst+1
        sbc     off+1
        sta     from+1
        ldy     #0
:       lda     (from),y
        sta     (dst),y
        inc     from
        bne     :+
        inc     from+1
:       inc     dst
        bne     :+
        inc     dst+1
:       jsr     less
        bne     :---
        rts
less:   lda     len
        bne     :+
        dec     len+1
:       dec     len
        lda     len
        ora     len+1
        rts
count:  lda     #1
        sta     len
        lda     #0
        sta     len+1
:       jsr     bit1
        bcc     :+
        jsr     bit1
        rol     len
        rol     len+1
        jmp     :-
:       rts
bit1:   asl     bits
        bne     :+
        jsr     byte
        sec
        rol     a
        sta     bits
:       rts
byte:   ldy     #0
        lda     (src),y
        inc     src
        bne     :+
        inc     src+1
        ldy     src+1
        cpy     #$E0
        bne     :+
        bit     $C083           ; past the 4K: the rest is under the picture's pages' end
        bit     $C083
        ldy     ui_rest
        sty     src
        ldy     ui_rest+1
        sty     src+1
:       ldy     #0
        rts
