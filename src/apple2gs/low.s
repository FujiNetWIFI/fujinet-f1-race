;
; low.s -- the IIgs's hardware under the game: the way to the engine
; (engine.s), the clock, the switches, the paddles. (From FujiNet Golf's.)
; The C runs as it does on every Apple II, in bank 0 with the 65816 as a
; 6502.
;
; The clock: the vertical blank latches ($C046 bit 3) once its interrupt is
; enabled ($C041 bit 3), and the CPU's interrupts are masked, so none is
; ever taken: frame_tick finds the latch set and clears it. A blank that
; comes while the engine draws it counts itself (VBLS), so none is lost
; there. Where the blank comes 50 times a second every fifth one counts two
; jiffies, and vbi_count stays the display's.
;
        .setcpu "65816"
        .include "gs.inc"

        .export _gs_call, _gs_on, _gs_off, _gs_setup
        .export _clk_init, _frame_tick, _vbl_pal, _text_on, _joy_read
        .export _frame_count, _vbi_count, _clk_pal
        .exportzp _joy_x, _joy_y, _btn_latch, _btn_use
        .import _snd_tick
        .importzp tmp1, tmp2, ptr1

ENGINE  = $010200

        .zeropage
_joy_x:     .res 1
_joy_y:     .res 1
_btn_latch: .res 1              ; a button went down since input.c last looked ($80)
_btn_use:   .res 2              ; $80 for each of the two buttons that is one, else 0

        .data                   ; (not BSS: the constructor runs first)
_frame_count: .word 0
_vbi_count:   .byte 0
_clk_pal:     .byte 0           ; the blank is 50 a second
pal_n:        .byte 0
dtmp:         .byte 0
was35:        .byte 0           ; the machine's switches as they were
was36:        .byte 0
was34:        .byte 0
was29:        .byte 0
was41:        .byte 0

        .segment "LOWCODE"
        .a8
        .i8

; void __fastcall__ gs_call(uint8_t what): the engine, in native mode; its
; direct page and its data bank (1) for it, and back
.proc   _gs_call
        php
        sei
        bit     $C080           ; (the language card to be read: the largest pictures are in bank 1's)
        clc
        xce
        rep     #$30
        .a16
        .i16
        and     #$FF
        tax
        phd
        pea     GDP
        pld
        pea     $0101
        plb
        plb
        jsl     ENGINE
        pea     $0000
        plb
        plb
        pld
        sep     #$30
        .a8
        .i8
        sec
        xce
        plp
        rts
.endproc

; void gs_setup(void): the fast clock, and no memory shadowed on the slow
; side: the engine writes the screen where it is (bank $E1)
.proc   _gs_setup
        lda     $0300           ; (the loader has done this already, and says what it was)
        sta     was35
        lda     $C035
        ora     #$3F            ; (not bit 6: the I/O would go too)
        sta     $C035
        lda     $C036
        sta     was36
        ora     #$80
        sta     $C036
        lda     $C034
        sta     was34
        lda     $C029
        sta     was29
        rts
.endproc

; void gs_on(void): Super Hi-Res, in colour, a black border
.proc   _gs_on
        lda     $C034
        and     #$F0            ; (the high half is the clock chip's)
        sta     $C034
        lda     $C029
        and     #$DF
        ora     #$C0
        sta     $C029
        rts
.endproc

; void gs_off(void): everything as it was, the text screen showing
.proc   _gs_off
        lda     was41
        sta     $C041
        sta     $C047
        lda     was29
        and     #$7F
        sta     $C029
        lda     $C034
        and     #$F0
        sta     dtmp
        lda     was34
        and     #$0F
        ora     dtmp
        sta     $C034
        lda     was35
        sta     $C035
        lda     was36
        sta     $C036
        rts
.endproc

; void text_on(void): the 40x24 text page (on the way out)
.proc   _text_on
        jsr     _gs_off
        sta     $C000
        sta     $C00C
        sta     $C054
        sta     $C051
        rts
.endproc

; void clk_init(void)
.proc   _clk_init
        sei
        lda     $C041
        sta     was41
        and     #$F7            ; (never two of them)
        ora     #$08
        sta     $C041
        sta     $C047
        rts
.endproc

; void frame_tick(void): the blanks since the last call counted
_frame_tick:
        lda     $C046
        and     #$08
        beq     :+
        sta     $C047
        inc     GDP+VBLS
:       lda     GDP+VBLS
        beq     buttons
        dec     GDP+VBLS
        inc     _vbi_count      ; a frame of the display: a jiffy, or (50 a
        jsr     tick            ; second) every fifth one two
        lda     _clk_pal
        beq     :-
        inc     pal_n
        lda     pal_n
        cmp     #5
        bcc     :-
        lda     #0
        sta     pal_n
        jsr     tick
        jmp     :-
buttons:
        lda     $C061           ; (a button that is no button is masked: input.c)
        and     _btn_use
        sta     dtmp
        lda     $C062
        and     _btn_use+1
        ora     dtmp
        ora     _btn_latch
        sta     _btn_latch
        rts
tick:   inc     _frame_count
        bne     :+
        inc     _frame_count+1
:       jmp     _snd_tick       ; (snd.s: the sound's sixtieth)

; uint8_t vbl_pal(void): 1 when the blank comes 50 times a second: it is
; then five eighths as long as the picture's 192 lines, else near a third.
; (The passes of a loop through each are counted, so the machine's speed is
; no matter.)
.proc   _vbl_pal
w1:     bit     $C019           ; (bit 7 set in the blank)
        bpl     w1
w2:     bit     $C019
        bmi     w2
w3:     bit     $C019           ; the next blank's start
        bpl     w3
        jsr     zero
p1:     jsr     one             ; through it
        bit     $C019
        bmi     p1
        lda     tmp2
        sta     dtmp
        lda     tmp1
        pha
        jsr     zero
p2:     jsr     one             ; through the picture
        bit     $C019
        bpl     p2
        pla                     ; twice the blank more than the picture?
        asl
        rol     dtmp
        cmp     tmp1
        lda     dtmp
        sbc     tmp2
        lda     #0
        ldx     #0
        rol                     ; (the carry: no borrow)
        rts
zero:   lda     #0
        sta     tmp1
        sta     tmp2
        rts
one:    inc     tmp1
        bne     :+
        inc     tmp2
:       rts
.endproc

; void joy_read(void): both paddle timers in one loop, into joy_x and joy_y
; (timers still running are waited out first), at a 6502's speed
.proc   _joy_read
        lda     $C036
        pha
        and     #$7F
        sta     $C036
        ldy     #0
:       lda     $C064
        ora     $C065
        bpl     :+
        dey
        bne     :-
:       lda     #0
        sta     _joy_x
        sta     _joy_y
        tax
        lda     $C070
loop:   lda     $C064
        bpl     :+
        inc     _joy_x
:       lda     $C065
        bpl     :+
        inc     _joy_y
:       inx
        beq     done
        lda     $C064
        ora     $C065
        bmi     loop
done:   pla
        sta     $C036
        rts
.endproc

; plat.c's plat_boot runs as a constructor: before main, in the ONCE
; segment (BSS takes the room after). First both stacks' free room is
; filled with $A5 (a rig counts what is left of them), and the pages the
; engine and the C share cleared: cc65's start-up knows only of BSS.
        .import         _plat_boot
        .segment "ONCE"
boot:   tsx
        txa
        sec
        sbc     #16
        tax
        lda     #$A5
:       sta     $0100,x
        dex
        bne     :-
        sta     $0100
        ldx     #0
:       sta     $BE00,x
        inx
        cpx     #$E0
        bne     :-
        lda     #>GDP
        sta     ptr1+1
        lda     #0
        sta     ptr1
        tay
        ldx     #$20            ; ($2000-$3FFF)
:       sta     (ptr1),y
        iny
        bne     :-
        inc     ptr1+1
        dex
        bne     :-
        jmp     _plat_boot
        .constructor    boot

; the file's head: how many pieces it has that are not bank 0's, and for
; each where it goes and how long it is (tools/a2loader)
        .import __B1_START__, __B1DATA_RUN__, __B1DATA_SIZE__, __LCB1_START__, __LCB1_LAST__, __E0_START__, __E0_LAST__
        .import __LCB1B_START__, __LCB1B_LAST__
        .segment "HEAD"
        .byte   4
        .faraddr __B1_START__
        .word   .loword(__B1DATA_RUN__ + __B1DATA_SIZE__ - __B1_START__) ; (B1BSS is not in the file)
        .faraddr __LCB1_START__
        .word   .loword(__LCB1_LAST__ - __LCB1_START__)
        .faraddr __LCB1B_START__ + $400000     ; (bank $41: the loader's word for the card's other 4K)
        .word   .loword(__LCB1B_LAST__ - __LCB1B_START__)
        .faraddr __E0_START__
        .word   .loword(__E0_LAST__ - __E0_START__)
