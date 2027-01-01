;
; dsp.s -- the 7800's display: which of MARIA's lists of lists is on, the
; interrupts that go with it, the clock.
;
;   blank  nothing (a text screen being built), but the frame's interrupt
;   text   24 rows of 320A words, each its own paper (an interrupt a row)
;          and ink (its lists' palette)
;   race   two rows of words, then the picture's 88 slots of 160A, in one
;          of three sets of lists: one is on the screen, one made and
;          waiting for the next frame (dsp_made; the frame's interrupt
;          puts it on), one being made (run.s). So a frame that takes a
;          little longer than the screen's is shown at the next one all
;          the same, and nothing is written to what is on the screen.
;
; An interrupt on a zone's entry comes as MARIA ends the read of the last
; line of the zone above, and that line is shown on the next: a store
; after one WSYNC changes that line, after two the zone's own first line.
; The store must be the first thing after the WSYNC (MARIA stops the CPU
; seven cycles into the line): so what it stores is loaded first.
;
;   a text row   its paper, a line early: the row above's last line (clear
;                in every letter) is the row's
;   the race     under the words: 160A on the words' last line (clear),
;                the sky's top shade on the picture's first, the cars'
;                colours
;                a shade of sky every ten lines, a line early
;                the ground's colour on the road's first line
;   the frame    under the screen: the other set of lists if it is asked
;                for, the words' colours and 320A, the clock, the sound
;
; The clock: ticks counts sixtieths of a second (a 50 Hz console's frame
; counts every fifth one twice), vbi_count frames.
;
        .export _nmi, _irq, _dsp_mode, _dsp_vwait, _dsp_pal, _race_ticks, _vbi_count
        .export _dsp_detect, _dsp_ticks
        .export _dsp_now := mode        ; (the rigs': the screen that is on: 0 none, 1 words, 2 the race)
        .export _rw_bg, _dsp_ready, _dsp_shown, _pend_n, _dsp_flips
        .export _skyc, _grassc, _racec, _hudc, _bordc
        .exportzp buf, buf_r
        .import _snd_vbi

        .include "hw78.inc"
        .include "tables.inc"

ROWS    = 24
M_BLANK = 0
M_TEXT  = 1
M_RACE  = 2
DLLB    = DLLT + 96     ; the blank screen's list of lists

        .segment "ZEROPAGE"
nmivec: .res 2          ; the next interrupt's handler
nextbg: .res 1          ; what it stores
trow:   .res 1          ; a text screen: the row the next interrupt is for
stepi:  .res 1          ; the race: the shade of sky the next interrupt brings, and how many are to come
stepn:  .res 1
buf:    .res 1          ; the set of lists being made: 0 to 2,
buf_r:  .res 1          ; ...and where it is in a slot's 192 bytes

        .segment "CONSBSS"      ; (console RAM: what the interrupts read)
_rw_bg: .res ROWS + 1   ; each text row's paper, and the border's
_skyc:  .res 8          ; the sky's eight shades
_grassc: .res 1
_racec: .res 4          ; palettes 4 to 7's second colour under the words: the cars'
_hudc:  .res 4          ; ...and in them
_bordc: .res 1
mode:   .res 1
started: .res 1         ; the display has been put on
live_n: .res 1          ; shades of sky after the first, in the set shown
_pend_n: .res 1         ; ...and in the set asked for
_dsp_ready: .res 1      ; the set that is made and waits for the next frame ($FF: none)
_dsp_shown: .res 1      ; the set on the screen
_dsp_flips: .res 2      ; frames that began with a set just made (the rigs count them)
_vbi_count: .res 1
_dsp_ticks: .res 1
taken:  .res 1
_dsp_pal: .res 1        ; 1: a 50 Hz console
fifth:  .res 1

        .code

_irq:   rti
_nmi:   jmp     (nmivec)

; ---- a text screen ------------------------------------------------------------
t_row:  pha
        lda     nextbg
        sta     WSYNC
        sta     BACKGRND
        txa
        pha
        ldx     trow
        cpx     #ROWS           ; (that was the border's, under the last row)
        beq     t_end
        inx
        stx     trow
        lda     _rw_bg,x
        sta     nextbg
        pla
        tax
        pla
        rti
t_end:  tya
        pha
        ldx     #0
        stx     trow
        lda     _rw_bg
        sta     nextbg
        jmp     clock

; ---- the blank screen: the frame's interrupt only ---------------------------------
b_end:  pha
        txa
        pha
        tya
        pha
        jmp     clock

; ---- the race -------------------------------------------------------------------
r_hud:  pha
        lda     #CT_PIC
        sta     WSYNC
        sta     CTRL
        lda     _skyc
        sta     WSYNC
        sta     BACKGRND
        lda     _racec
        sta     P4C2
        lda     _racec+1
        sta     P5C2
        lda     _racec+2
        sta     P6C2
        lda     _racec+3
        sta     P7C2
        lda     #0
        sta     stepi
        lda     live_n
        sta     stepn
        beq     r_last
        lda     #<r_step
        sta     nmivec
        lda     #>r_step
        sta     nmivec+1
        pla
        rti
r_step: pha
        txa
        pha
        inc     stepi
        ldx     stepi
        lda     _skyc,x
        sta     WSYNC
        sta     BACKGRND
        pla
        tax
        dec     stepn
        bne     r_out
r_last: lda     #<r_hor
        sta     nmivec
        lda     #>r_hor
        sta     nmivec+1
r_out:  pla
        rti
r_hor:  pha
        lda     _grassc
        sta     WSYNC
        sta     WSYNC
        sta     BACKGRND
        lda     #<r_end
        sta     nmivec
        lda     #>r_end
        sta     nmivec+1
        pla
        rti
r_end:  pha
        lda     #0
        sta     WSYNC
        sta     WSYNC
        sta     BACKGRND
        lda     #CT_TEXT
        sta     CTRL
        txa
        pha
        tya
        pha
        lda     _hudc           ; the words' colours
        sta     P4C2
        lda     _hudc+1
        sta     P5C2
        lda     _hudc+2
        sta     P6C2
        lda     _hudc+3
        sta     P7C2
        ldx     _dsp_ready      ; a set is made: its list of lists, from the next frame
        bmi     @same
        lda     dllhi,x
        sta     DPPH
        lda     #<DLL0
        sta     DPPL
        stx     _dsp_shown
        lda     _pend_n
        sta     live_n
        lda     #$FF
        sta     _dsp_ready
        inc     _dsp_flips
        bne     @same
        inc     _dsp_flips+1
@same:  lda     #<r_hud
        sta     nmivec
        lda     #>r_hud
        sta     nmivec+1
        ; (on into the clock)

; the clock and the sound: every screen's last interrupt (A, X and Y are on the stack)
clock:  inc     _vbi_count
        inc     _dsp_ticks
        lda     _dsp_pal
        beq     @sixty
        dec     fifth
        bne     @sixty
        lda     #5
        sta     fifth
        inc     _dsp_ticks
@sixty: jsr     _snd_vbi
        pla
        tay
        pla
        tax
        pla
        rti
        .assert <DLL0 = 0 && <DLL1 = 0 && <DLL2 = 0, error, "the lists of lists begin a page"

; void dsp_vwait(void): the next frame's interrupt has been
_dsp_vwait:
        lda     _vbi_count
@w:     cmp     _vbi_count
        beq     @w
        rts

; void __fastcall__ dsp_mode(uint8_t mode): that screen, from the next
; frame (0 blank, 1 the text screen, 2 the race in the set of lists
; buf names; then buf is the next)
_dsp_mode:
        ldx     mode            ; (the display is not on yet, at start-up: nothing to wait for)
        bmi     @on
        ldx     started
        beq     @on
        pha
        jsr     _dsp_vwait      ; (the blank has just begun: the frame's own things are done)
        pla
@on:    ldx     #1
        stx     started
        sta     mode
        tax
        beq     @blank
        dex
        beq     @text
        ; the race: the set just made is on; the next is the one to make
        lda     _pend_n
        sta     live_n
        ldx     buf
        stx     _dsp_shown
        lda     dllhi,x
        sta     DPPH
        lda     #<DLL0
        sta     DPPL
        lda     #$FF
        sta     _dsp_ready
        inx
        cpx     #3
        bcc     @set
        ldx     #0
@set:   stx     buf
        lda     bufr,x
        sta     buf_r
        lda     #<r_hud
        ldx     #>r_hud
        bne     @vec            ; (always)
@text:  lda     #>DLLT
        sta     DPPH
        lda     #<DLLT
        sta     DPPL
        lda     #0
        sta     trow
        lda     _rw_bg
        sta     nextbg
        lda     #<t_row
        ldx     #>t_row
        bne     @vec
@blank: lda     #>DLLB
        sta     DPPH
        lda     #<DLLB
        sta     DPPL
        lda     #<b_end
        ldx     #>b_end
@vec:   sta     nmivec
        stx     nmivec+1
        lda     _bordc
        sta     BACKGRND
        lda     #CT_TEXT
        sta     CTRL
        rts

; void dsp_made(void): the set of lists just made is shown from the next
; frame (when the one made before it has had its turn: that is waited for),
; and the third is the one to make.
        .export _dsp_made
_dsp_made:
        lda     _dsp_ready
        bpl     _dsp_made
        ldx     buf
        lda     #3              ; the third: neither the one on the screen nor this one
        sec
        sbc     _dsp_shown
        sec
        sbc     buf
        stx     _dsp_ready
        sta     buf
        tax
        lda     bufr,x
        sta     buf_r
        rts

        .rodata
dllhi:  .byte   >DLL0, >DLL1, >DLL2
bufr:   .byte   0, 64, 128
        .code

; uint8_t race_ticks(void): sixtieths of a second since this was last
; asked, six at most: the car's steps
_race_ticks:
        lda     _dsp_ticks
        tax
        sec
        sbc     taken
        stx     taken
        cmp     #7
        bcc     @x
        lda     #6
@x:     ldx     #0
        rts

; void dsp_detect(void): 50 or 60 Hz, by the lines from one blank to the
; next (FujiBlast's). At start-up, with the display off.
_dsp_detect:
        bit     MSTAT
        bpl     _dsp_detect
@e:     bit     MSTAT
        bmi     @e
        ldx     #0
        ldy     #0
@l:     sta     WSYNC
        inx
        bne     @n
        iny
@n:     bit     MSTAT
        bpl     @l
        lda     #0
        cpy     #1              ; fewer than 267: 60 Hz
        bcc     @set
        cpx     #<267
        bcc     @set
        lda     #1
@set:   sta     _dsp_pal
        lda     #5
        sta     fifth
        rts
