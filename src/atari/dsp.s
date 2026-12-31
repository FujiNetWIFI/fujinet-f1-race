;
; dsp.s -- the display's interrupts. Two kinds of screen:
;
;   text   24 rows of ANTIC 2 (scr.c); each row its own colours from the
;          rw_* tables, loaded by a DLI on the row before
;   race   two rows of words, then 176 lines of picture: the sky, a line at
;          a time, and the road, 48 rows of two lines (road.s makes the
;          display list). The picture's four inks change down the screen:
;          the sky's shades, then the road's zones. A DLI on the line
;          before each change stores the four.
;
; A DLI's stores must fall in the blank between two lines, and the only way
; there is a store to WSYNC, which holds the CPU to the line's end if it
; lands by cycle 103. The interrupt begins at cycle 10 to 16, the OS takes
; 11 cycles to get to the handler and the 5200's BIOS 16, and from cycle 20
; ANTIC has every other cycle for the line's picture: each CPU cycle spent
; before that store costs two. So the store comes first, after a PHA and no
; more than one LDA #; and after it the stores must be done by cycle 24 (a
; store on cycle n shows from colour clock 2n - 1, the picture's first is
; 48). FujiNet Golf's dsp.s found all this out on real machines, and
; tools/atarisim/dlicheck.py holds it.
;
; The race's DLIs are a chain of stubs in RAM, one a change, the inks
; immediate in each, VDSLST moved on by the tail they share. There are two
; display lists and two sets of stubs: road.s fills the pair that is not
; showing and says so (rc_ready), and the vertical blank turns to it. A
; frame that is not ready in time is shown again; nothing is ever half
; made. The last stub of a set winds VDSLST back to the first, so a blank
; that never came (a real Atari loses one now and then) costs nothing.
;
; The VBI stays short: IRQs go back on first unless it came in over an IRQ
; handler; it writes the registers the OS's second stage would copy, and
; skips that stage (CRITIC). When it has come in over the serial port's
; handler it does only what the screen needs at once, and the handler does
; the rest as it leaves (nstream.s: owes), or a byte would be lost.
;
        .export _dsp_init, _dsp_mode, _dsp_dma, _dsp_vwait
        .export _dl_text, _rw_bk, _rw_c1, _rw_c2
        .export _pm_x, _pm_col, _pm_size, _pm_sizem, _vbi_count
        .export rc_ready, rc_back, rc_hs, rc_dl_lo, rc_dl_hi, rc_st_lo, rc_st_hi, rc_rd_lo, rc_rd_hi
        .export vnext, vwrap, vroad
        .export _race_ticks
        .export _vbi_owed, _vbi_rest
        .import _snd_vbi
.ifdef __ATARI5200__
        .import vbi_tail        ; (crt0.s: the clock, the pots, then out)
.else
        .constructor clrlow, 30
.endif

        .include "hw.inc"

ROWS    = 24

_dl_text = DLTEXT

        .segment "PMGFREE"
_rw_bk:  .res ROWS      ; each text row's border, text brightness, background
_rw_c1:  .res ROWS
_rw_c2:  .res ROWS
nx_bk:   .res 1
nx_c1:   .res 1
nx_c2:   .res 1

        .segment "ZEROPAGE"
dli_idx: .res 1         ; the text row the next DLI loads
rc_first: .res 2        ; the first stub of the set that is showing
rc_road:  .res 2        ; ...and the first of its road's

        .segment "BSS2"
_dsp_dma:   .res 1      ; SDMCTL: 0 while a screen is built
_dsp_mode:  .res 1      ; 0 text, 1 race
_pm_x:      .res 8      ; HPOSP0-3, HPOSM0-3
_pm_col:    .res 4      ; COLPM0-3
_pm_size:   .res 4      ; SIZEP0-3
_pm_sizem:  .res 1
_vbi_count: .res 1
_vbi_owed:  .res 1      ; bit 7: the long half of a VBI is still to do
rc_ready:   .res 1      ; the set road.s has just made is whole: turn to it
rc_back:    .res 1      ; the set road.s makes next (0 or 1)
rc_cur:     .res 1      ; the set that is showing
rc_hs:      .res 2      ; each set's fine scroll, for the sky
rc_dl_lo:   .res 2      ; and where its display list begins (road.s: it ends at a fixed place)
rc_dl_hi:   .res 2
rc_rd_lo:   .res 2      ; and its road's first stub (they end at a fixed place too)
rc_rd_hi:   .res 2
ticks:      .res 1      ; sixtieths, counted by the vertical blank
taken:      .res 1      ; ...and those race_ticks has given out
is_pal:     .res 1
fifth:      .res 1
masked:     .res 1
twice:      .res 1

        .rodata
rc_st_lo:   .byte <STUBS, <(STUBS + $400)
rc_st_hi:   .byte >STUBS, >(STUBS + $400)

        .code

.ifndef __ATARI5200__          ; (the 5200's crt0 clears all its RAM)
; Low memory ($0480-$09FF: LOWBSS, BSS2) holds variables cc65 doesn't
; clear; picoboot used part of it while loading.
clrlow: lda     #0
        tax
@a:     sta     $0480,x
        sta     $0580,x
        sta     $0680,x
        sta     $0780,x
        sta     $0880,x
        inx
        bne     @a
        ldx     #$7F
@b:     sta     $0980,x
        dex
        bpl     @b
        rts
.endif

; void dsp_init(void)
_dsp_init:
        lda     #0
        sta     NMIEN
        lda     #<tdli
        sta     VDSLST
        lda     #>tdli
        sta     VDSLST+1
        lda     #<STUBS
        sta     rc_first
        lda     #>STUBS
        sta     rc_first+1
        lda     #1
        sta     rc_back
        lda     #5
        sta     fifth
        lda     #0
        sta     is_pal
.ifndef __ATARI5200__
        lda     PAL
        and     #$0E
        bne     @ntsc
        inc     is_pal
@ntsc:
.endif
.ifdef __ATARI5200__
        lda     #$F8            ; the BIOS's font (the crt0 left CHBASE 0)
        sta     CHBASE
        lda     #<vbi
        sta     VVBLKI
        lda     #>vbi
        sta     VVBLKI+1
.else
        lda     #6              ; immediate VBI
        ldy     #<vbi
        ldx     #>vbi
        jsr     SETVBV
.endif
        lda     #$C0
        sta     NMIEN
        rts

; void dsp_vwait(void): until a vertical blank has passed
_dsp_vwait:
        lda     _vbi_count
@w:     cmp     _vbi_count
        beq     @w
        rts

; ---- the text screen's DLI: the next row's colours, ready since the last --
; Nothing before the WSYNC but the PHA. The three stores are in by cycle 11
; of the row's first line, which ANTIC has to itself from cycle 26.
tdli:   pha
        sta     WSYNC
        lda     nx_c2
        sta     COLPF2
        lda     nx_bk
        sta     COLBK
        lda     nx_c1
        sta     COLPF1
        txa
        pha
        jsr     prep
        pla
        tax
        pla
        rti

prep:   ldx     dli_idx
        inx
        stx     dli_idx
        cpx     #ROWS
        bcc     @ok
        ldx     #ROWS-1
@ok:    lda     _rw_bk,x
        sta     nx_bk
        lda     _rw_c1,x
        sta     nx_c1
        lda     _rw_c2,x
        sta     nx_c2
        rts

; ---- the race's DLIs --------------------------------------------------------
; Where a stub goes on to (road.s copies the stub itself, and its inks):
; the next DLI is the next stub's. The last of a set goes back to the
; first. No CLI in here: this may have interrupted the serial port's IRQ
; handler before it acknowledged its byte, and with IRQs back on the same
; IRQ would be taken again inside, and the byte stored twice.
vnext:  lda     VDSLST
        clc
        adc     #STUB
        sta     VDSLST
        bcc     @x
        inc     VDSLST+1
@x:     pla
        rti

vwrap:  lda     rc_first
        sta     VDSLST
        lda     rc_first+1
        sta     VDSLST+1
        pla
        rti

; the sky's last stub goes on to the road's first, wherever that is
vroad:  lda     rc_road
        sta     VDSLST
        lda     rc_road+1
        sta     VDSLST+1
        pla
        rti

; uint8_t race_ticks(void): sixtieths of a second since this was last
; asked, six at most: the car's steps. (A 50 Hz machine's blank counts
; every fifth one twice.)
_race_ticks:
        lda     ticks
        tax
        sec
        sbc     taken
        stx     taken
        cmp     #7
        bcc     @x
        lda     #6
@x:     ldx     #0
        rts

; ---- the VBI ----------------------------------------------------------------
vbi:
.ifdef __ATARI5200__
        pha                     ; (the 5200's BIOS pushes nothing: as the OS does)
        txa
        pha
        tya
        pha
.endif
        tsx                     ; the stack: Y X A P PCL PCH
        lda     $0104,x
        and     #$04
.ifdef __ATARI5200__
        bne     @irq
.else
        sta     masked
        bne     @irq
        lda     _vbi_owed       ; (the last one's, if no serial IRQ came to do it)
        sta     twice
        lda     #0
        sta     _vbi_owed
.endif
        cli
@irq:   lda     #0
        sta     ATRACT
        sta     dli_idx
        inc     _vbi_count
        inc     ticks
        lda     is_pal
        beq     @sixty
        dec     fifth
        bne     @sixty
        lda     #5
        sta     fifth
        inc     ticks
@sixty: lda     _dsp_dma
        sta     SDMCTL
        sta     DMACTL
        lda     _dsp_mode
        bne     @race
        ; text: row 0's colours, the DLI from row 1 on
        lda     #<_dl_text
        sta     DLISTL
        lda     #>_dl_text
        sta     DLISTL+1
        lda     #<tdli
        sta     VDSLST
        lda     #>tdli
        sta     VDSLST+1
        lda     _rw_bk
        sta     COLBK
        lda     _rw_c1
        sta     COLPF1
        lda     _rw_c2
        sta     COLPF2
        lda     #0
        sta     PRIOR
.ifndef __ATARI5200__
        sta     GPRIOR
.endif
        sta     GRACTL          ; no players on text (they'd keep their last byte)
        jsr     prep
        jmp     @tail
        ; the race: turn to the set road.s has made, if it has made one
@race:  lda     rc_ready
        beq     @keep
        lda     #0
        sta     rc_ready
        lda     rc_back
        sta     rc_cur
        eor     #1
        sta     rc_back
@keep:  ldx     rc_cur
        lda     rc_dl_lo,x
        sta     DLISTL
        lda     rc_dl_hi,x
        sta     DLISTL+1
        lda     rc_st_lo,x
        sta     VDSLST
        sta     rc_first
        lda     rc_st_hi,x
        sta     VDSLST+1
        sta     rc_first+1
        lda     rc_rd_lo,x
        sta     rc_road
        lda     rc_rd_hi,x
        sta     rc_road+1
        lda     rc_hs,x
        sta     HSCROL
        lda     #0              ; the words: white on black
        sta     COLBK
        sta     COLPF2
        sta     COLPF3          ; (the tyres: the missiles are a fifth player)
        lda     #$0E
        sta     COLPF1
        lda     #$11            ; players over the picture, the missiles a player of their own
        sta     PRIOR
.ifndef __ATARI5200__
        sta     GPRIOR
.endif
        lda     #3
        sta     GRACTL
.ifdef __ATARI5200__
        jsr     players
@tail:  jsr     _snd_vbi
.else
@tail:  lda     masked
        beq     @now
        lda     #$80            ; over the serial handler: it does the rest
        sta     _vbi_owed
        bne     @out
@now:   lda     twice
        beq     @once
        jsr     _snd_vbi
@once:  jsr     _vbi_rest
@out:
.endif
        jmp     vbi_leave

.ifndef __ATARI5200__
_vbi_rest:
        lda     _dsp_mode
        beq     @snd
        jsr     players
@snd:   jmp     _snd_vbi
.endif

players:
        ldx     #7
@hp:    lda     _pm_x,x
        sta     HPOSP0,x
        dex
        bpl     @hp
        ldx     #3
@pc:    lda     _pm_col,x
        sta     COLPM0,x
        lda     _pm_size,x
        sta     SIZEP0,x
        dex
        bpl     @pc
        lda     _pm_sizem
        sta     SIZEM
        rts

vbi_leave:
.ifdef __ATARI5200__
        lda     #1              ; the crt0's shadows not copied (see above)
        sta     CRITIC
        jmp     vbi_tail
.else
        lda     KEYDEL          ; the keyboard's debounce, stage 2's job
        beq     @kd
        dec     KEYDEL
@kd:    lda     #1              ; no stage 2 (see above)
        sta     CRITIC
        jmp     SYSVBV
.endif
