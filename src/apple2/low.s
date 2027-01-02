;
; low.s -- the Apple II's hardware under the game: the clock, the switches,
; the paddles. (From FujiNet Golf's.)
;
; The clock: the game counts 60ths of a second (frame_count; vbi_count is
; the display's frames). Nothing interrupts the program, so the clock is
; looked at often and what has passed is counted:
;   3  a Mockingboard: its first 6522's timer 1 counts down every cycle,
;      unasked, so the cycles since the last look are known exactly (17030
;      a jiffy) if looks come less than 65536 cycles apart;
;   0  a //e: the vertical blank's flag ($C019), polled: a jiffy is lost
;      when no look falls in a blank, so the picture's every row looks
;      (a2.inc: TICK; _vedge here when the flag has changed);
;   2  a //c: the flag latches (read through IOUDIS), so none is lost;
;   4  none of them (a II or II+ with no Mockingboard): the race counts what
;      it has drawn (clk_worked), a screen of words its passes (plat.c).
; In the race the server's own count, which is in every moment, says what
; was lost (or how far off a guess was), and it is put right: clk_server.
; Where the blank comes 50 times a second (clk_pal) every fifth one counts
; two jiffies.
;
        .include "a2.inc"
        .export _clk_setup, _frame_tick, _clock, _vedge, _vbl_pal, _jiffy
        .export _text_on, _joy_read, _spin
        .export _frame_count, _vbi_count, _clk_pal, _mb_slot, _clk_mode
        .export clk_server, clk_start, clk_worked
        .exportzp _joy_x, _joy_y, _btn_latch, _btn_use, vlast, rows_done, spk, spkadd
        .import _snd_tick, _machine, __ENGINE_RUN__, __ENGINE_SIZE__
        .importzp tmp1, tmp2

RDVBLBAR  := $C019
PTRIG     := $C070
PADDL0    := $C064
PADDL1    := $C065
BUTN0     := $C061
BUTN1     := $C062
IOUDISON  := $C07E
IOUDISOFF := $C07F
ENVBL     := $C05B
JIFFY     = 17030               ; cycles

        .zeropage
_joy_x:     .res 1
_joy_y:     .res 1
_btn_latch: .res 1              ; a button went down since input.c last looked ($80)
_btn_use:   .res 2              ; $80 for each of the two buttons that is one, else 0
vlast:      .res 1              ; the blank's flag as last seen
rows_done:  .res 1              ; how much was drawn, for the clock that has nothing else
spk:        .res 1              ; the speaker's engine: a click when this goes over
spkadd:     .res 1
mbp:        .res 2

        .data
_frame_count: .word 0
_vbi_count:   .byte 0
_clk_pal:     .byte 0           ; the blank is 50 a second
_clk_mode:    .byte 4
_mb_slot:     .byte 0           ; the Mockingboard's page ($C1-$C7), 0 none
pal_n:        .byte 0
t1last:       .word 0           ; timer 1 as last read
acc:          .word 0           ; cycles counted towards the next jiffy
dtmp:         .byte 0
ref:          .byte 0           ; the server's count less ours
most:         .byte 0           ; ...the most it has been lately
looks:        .byte 0           ; moments until it is acted on ($80: the first)
base:         .byte 51, 118     ; what a picture costs besides (clk_worked), 256 cycles each: the car standing; driving
moved:        .byte 0           ; which of the two the last one was

        .code

; void clk_setup(void): a Mockingboard looked for, and the clock there is
_clk_setup:
        sei
        jsr     mb_detect
        cmp     #0
        beq     @no
        sta     t1h+2
        sta     t1l+2
        sta     t1h2+2
        sta     t1l2+2
        jsr     t1read
        sta     t1last
        stx     t1last+1
        lda     #3
        bne     @set            ; (always)
@no:    ldx     _machine
        lda     modes,x
@set:   sta     _clk_mode
        lda     _machine        ; a II: the picture's looks at the flag are at nothing (a2.inc)
        bne     :+
        jsr     unlook
        lda     _clk_mode
:
        cmp     #2
        bne     :+
        sta     IOUDISOFF       ; the //c's flag: latched, its interrupt masked by ours
        bit     ENVBL
        sta     IOUDISON
        bit     PTRIG
:       rts
modes:  .byte   4, 0, 2

; A, X = timer 1's count (low, high), read so a carry between the bytes
; can't tear it
t1read:
t1h:    ldx     $C405
t1l:    lda     $C404
t1h2:   cpx     $C405
        beq     :+
t1l2:   lda     $C404           ; (the high byte moved: the low again, with it)
        dex
:       rts

; The blank's flag is not as it was (a2.inc: TICK; X and Y are kept). A //e:
; a blank has begun, or is over; a //c: one has been, and the flag waits to
; be read; a Mockingboard: as good a time as any to look at its timer, which
; must not go round twice between looks.
_vedge: lda     vlast
        eor     #$80
        sta     vlast
        lda     _clk_mode
        cmp     #4
        beq     @x
        cmp     #2
        beq     @go
        bit     vlast
        bmi     @x
@go:    txa
        pha
        tya
        pha
        lda     _clk_mode
        beq     @iie
        jsr     _frame_tick
        jmp     @on
@iie:   jsr     blank
@on:    pla
        tay
        pla
        tax
@x:     rts

; void frame_tick(void): the jiffies since the last look counted
_clock:
_frame_tick:
        lda     _clk_mode
        beq     iie
        cmp     #3
        bne     :+
        jmp     mb
:       cmp     #2
        beq     iic
        bne     buttons         ; (no clock)
iie:    lda     RDVBLBAR
        eor     vlast
        bpl     buttons
        jsr     _vedge
        jmp     buttons
iic:    bit     RDVBLBAR
        bpl     buttons
        bit     PTRIG
        lda     #0
        sta     vlast
        jsr     blank
buttons:
        lda     BUTN0           ; (a button that is no button is masked: input.c)
        and     _btn_use
        sta     dtmp
        lda     BUTN1
        and     _btn_use+1
        ora     dtmp
        ora     _btn_latch
        sta     _btn_latch
        rts
blank:  inc     _vbi_count      ; a frame of the display: a jiffy, or (50 a
        jsr     tick            ; second) every fifth one two
        lda     _clk_pal
        beq     @x
        inc     pal_n
        lda     pal_n
        cmp     #5
        bcc     @x
        lda     #0
        sta     pal_n
        jmp     tick
@x:     rts
mb:     jsr     t1read          ; the cycles since: last - now (it counts down)
        sta     mbp
        stx     mbp+1
        sec
        lda     t1last
        sbc     mbp
        tay
        lda     t1last+1
        sbc     mbp+1
        tax
        lda     mbp
        sta     t1last
        lda     mbp+1
        sta     t1last+1
        tya                     ; acc += them (17 bits: a carry is a jiffy's worth)
        clc
        adc     acc
        sta     acc
        txa
        adc     acc+1
        sta     acc+1
        bcc     jiffies
        lda     acc             ; (past 65535: 65536 - 17030 left over, and the
        clc                     ;  jiffy it held)
        adc     #<(65536-JIFFY)
        sta     acc
        lda     acc+1
        adc     #>(65536-JIFFY)
        sta     acc+1
        jsr     _jiffy
jiffies:
        lda     acc+1           ; each 17030 a jiffy
        cmp     #>JIFFY
        bcc     @b
        bne     @s
        lda     acc
        cmp     #<JIFFY
        bcs     @s
@b:     jmp     buttons
@s:     lda     acc
        sec
        sbc     #<JIFFY
        sta     acc
        lda     acc+1
        sbc     #>JIFFY
        sta     acc+1
        jsr     _jiffy
        jmp     jiffies

; void jiffy(void): a sixtieth and a frame of the display (the clocks that
; are not the blank's: one is the other)
_jiffy: inc     _vbi_count
tick:   inc     _frame_count
        bne     :+
        inc     _frame_count+1
:       jmp     _snd_tick       ; (snd.s: the sound's sixtieth)

; The clock that has nothing else: a picture is done, and what it cost is
; reckoned: some 384 cycles for each time the picture would have looked at the
; blank's flag (rows_done: unlook), and `base` (256 each) for the rest. That is
; within a twentieth; the server's count says what is left (clk_server).
clk_worked:
        lda     _clk_mode
        cmp     #4
        bne     @x
        lda     #0
        sta     tmp2
        ldx     #0              ; little was drawn: it is another kind of picture
        lda     rows_done
        cmp     #64
        bcc     :+
        inx
:       stx     moved
        ; (in 128s: three each)
        asl     a
        rol     tmp2
        clc
        adc     rows_done
        bcc     :+
        inc     tmp2
:       clc
        adc     base,x          ; (two each)
        bcc     :+
        inc     tmp2
        clc
:       adc     base,x
        bcc     :+
        inc     tmp2
        clc
:       adc     acc
        sta     acc
        lda     tmp2
        adc     #0
        sta     acc+1
@j:     sec                     ; a jiffy is 133 of them
        lda     acc
        sbc     #JIFFY / 128
        tax
        lda     acc+1
        sbc     #0
        bcc     @d
        stx     acc
        sta     acc+1
        jsr     _jiffy
        jmp     @j
@d:     lda     #0
        sta     rows_done
@x:     rts

; the race begins: the server's count is not known yet
clk_start:
        lda     #$80
        sta     looks
        lda     #0
        sta     rows_done
        rts

; A moment has come, the server's count in A (its low byte). How late it is
; changes from one to the next, so the least late of eight is what counts:
; the jiffies we have lost are given back, and the clock that guesses is told
; which way it was wrong.
clk_server:
        sec
        sbc     _frame_count
        sec
        sbc     ref
        bit     looks
        bvs     @on
        bpl     @on
        clc                     ; the first: from here on
        adc     ref
        sta     ref
        lda     #0
        sta     most
        lda     #7
        sta     looks
        rts
@on:    ldx     looks
        cpx     #7
        beq     @new            ; (of these eight the first)
        sec                     ; (signed)
        sta     dtmp
        sbc     most
        bvc     :+
        eor     #$80
:       bmi     @less
        lda     dtmp
@new:   sta     most
@less:  dec     looks
        bpl     @x
        lda     #7
        sta     looks
        lda     most
        beq     @x
        bmi     @fast
        ldx     _clk_mode       ; lost: so many more
        cpx     #4
        bne     :+
        ldx     moved           ; (and a picture costs more than was thought:
        cmp     #8              ; by no more than so much at a time)
        bcc     @few
        lda     #8
        clc
@few:   asl     a
        adc     base,x
        bcs     @big
        sta     base,x
@big:   lda     most
:       cmp     #30
        bcc     :+
        lda     #30
:       sta     most
:       jsr     _jiffy
        dec     most
        bne     :-
@x:     rts
@fast:  ldx     _clk_mode       ; ahead of it: only a guess can be
        cpx     #4
        bne     @x
        ldx     moved           ; (negative: less)
        cmp     #<(-8)
        bcs     @some
        lda     #<(-8)
@some:  asl     a
        clc
        adc     base,x
        bcc     :+
        sta     base,x
:       lda     most            ; (the steps taken are taken)
        clc
        adc     ref
        sta     ref
        rts

; uint8_t vbl_pal(void): 1 when the blank comes 50 times a second (a //e's).
; A frame's picture is 192 lines either way, its blank 70 of 262 at 60 a
; second and 120 of 312 at 50: twice the blank is more than the picture only
; at 50, however fast the processor runs.
        .segment "UICODE"
unlook: lda     #<__ENGINE_RUN__        ; every `lda RDVBLBAR` of the engine's
        sta     mbp
        lda     #>__ENGINE_RUN__
        sta     mbp+1
        ldx     #>(__ENGINE_SIZE__ + 255)
        ldy     #0
@each:  lda     (mbp),y
        cmp     #$AD
        bne     @next
        iny
        lda     (mbp),y
        cmp     #<RDVBLBAR
        bne     @not
        iny
        lda     (mbp),y
        cmp     #>RDVBLBAR
        bne     @not2
        ldy     #6              ; counted in its place (rows_done: 255 at the most)
:       lda     @count,y
        sta     (mbp),y
        dey
        bpl     :-
        ldy     #2
@not2:  dey
@not:   dey
@next:  inc     mbp
        bne     @each
        inc     mbp+1
        dex
        bne     @each
        rts
@count: inc     rows_done       ; (and over the jsr)
        bne     *+8
        dec     rows_done
        nop

.proc   _vbl_pal
w1:     bit     RDVBLBAR        ; the picture, then a blank's start
        bpl     w1
w2:     bit     RDVBLBAR
        bmi     w2
        jsr     zero
p1:     jsr     one             ; through the blank
        bit     RDVBLBAR
        bpl     p1
        lda     tmp1            ; twice it
        asl
        sta     mbp
        lda     tmp2
        rol
        sta     mbp+1
        jsr     zero
p2:     jsr     one             ; through the picture
        bit     RDVBLBAR
        bmi     p2
        ldx     #0
        lda     tmp1
        cmp     mbp
        lda     tmp2
        sbc     mbp+1
        lda     #0
        bcs     :+
        lda     #1
:       rts
zero:   lda     #0
        sta     tmp1
        sta     tmp2
        rts
one:    inc     tmp1
        bne     :+
        inc     tmp2
:       rts
.endproc

; A = the Mockingboard's slot page ($C1-$C7) or 0. A 6522's data direction
; register reads back what is written to it (an empty slot reads the
; floating bus, a card's ROM itself), and its timer 1 counts down every
; cycle: two reads 109 cycles apart differ by about that (emulators' timers
; move in steps). It is left running: the clock's.
        .code
.proc   mb_detect
        lda     #$C7
@slot:  sta     mbp+1
        lda     #0
        sta     mbp
        ldy     #3              ; DDRA
        lda     #$55
        sta     (mbp),y
        cmp     (mbp),y
        bne     @no
        lda     #$AA
        sta     (mbp),y
        cmp     (mbp),y
        bne     @no
        lda     #0
        sta     (mbp),y         ; port A's pins inputs again
        ldy     #4              ; start timer 1 (emulators' 6522s don't count
        lda     #$FF            ; until it is; a real one always does)
        sta     (mbp),y
        iny
        sta     (mbp),y
        dey
        lda     (mbp),y         ; (5 cycles: read on the last)
        sta     dtmp            ; 4
        ldx     #20             ; 2
:       dex                     ; 20 x 5 - 1 = 99
        bne     :-
        lda     (mbp),y         ; 5: about 109 cycles after
        eor     #$FF            ; dtmp - A, the cycles it counted
        sec
        adc     dtmp
        sec
        sbc     #100            ; 100..120: a 6522 counting
        cmp     #21
        bcs     @no
        lda     mbp+1
        sta     _mb_slot
        rts
@no:    lda     mbp+1
        sec
        sbc     #1
        cmp     #$C0
        bne     @slot
        lda     #0
        sta     _mb_slot
        rts
.endproc

; void text_on(void): the 40x24 text page 1, cleared (the race keeps its
; tables in it; the holes in it are the cards' own, and are left alone)
.proc   _text_on
        lda     #$A0
        ldx     #119
:       .repeat 8, I
        sta     $0400 + I * 128,x
        .endrepeat
        dex
        bpl     :-
        sta     $C000           ; 80STORE off
        sta     $C00C           ; 40 columns
        bit     $C054
        bit     $C051           ; text
        rts
.endproc

; void joy_read(void): both paddle timers in one loop, into joy_x and joy_y
; (timers still running are waited out first)
.proc   _joy_read
        jsr     _frame_tick     ; (the timers' trigger is what clears a //c's flag)
        ldy     #0
:       lda     PADDL0
        ora     PADDL1
        bpl     :+
        dey
        bne     :-
:       lda     #0
        sta     _joy_x
        sta     _joy_y
        tax
        lda     PTRIG
loop:   lda     PADDL0
        bpl     :+
        inc     _joy_x
:       lda     PADDL1
        bpl     :+
        inc     _joy_y
:       inx
        beq     done
        lda     PADDL0
        ora     PADDL1
        bmi     loop
done:   rts
.endproc

; void __fastcall__ spin(uint8_t n): n times 256 cycles go by (a machine
; with no clock paces its passes with it: plat.c)
.proc   _spin
        tax
        beq     done
outer:  ldy     #50             ; 50 x 5 - 1, and 7 around it
:       dey
        bne     :-
        dex
        bne     outer
done:   rts
.endproc

; the machine's vectors: nothing interrupts the program (but RESET, which is
; the ROM's)
        .segment "VECTORS"
        .addr   none, none, none
        .segment "LC"
none:   rti
