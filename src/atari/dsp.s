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
; immediate in each, VDSLST moved on by the tail they share. road.s writes
; the road's inks into them while the beam is away from the road, and says
; which stub the road's second stretch begins at (rc_n: one byte, so it is
; never half said). The last stub winds VDSLST back to the first, so a
; blank that never came (a real Atari loses one now and then) costs
; nothing.
;
; While the race's screen is on, the OS ROM is switched out (os_off): the
; road's strips are in the RAM under it. The 6502's vectors are then in
; that RAM too, and point here: the NMI's does what the OS's does, in the
; same eleven cycles; the IRQ's is the serial port's own (nstream.s), and
; nothing else may interrupt.
; The vertical blank then ends here, not in the OS.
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
        .export rc_n
        .export _os_off, _os_on
        .export vnext, vwrap, vroad, vown, vownw
        .export _lamp_on, _lamp_col
        .export _palhue
        .import own_col
        .export _race_ticks
        .export _vbi_owed, vbi
.ifndef __ATARI5200__
        .export _vbi_rest
.endif
        .import _snd_vbi
.ifdef __ATARI5200__
        .import vbi_tail        ; (crt0.s: the clock, the pots, then out)
.else
        .constructor clrlow, 30
.endif

        .include "hw.inc"
        .include "tables.inc"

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
dli_idx: .res 1         ; the text row the next DLI is for, and 5: VCOUNT / 4 after it
dli_x:   .res 1         ; (X, while a stub's tail uses it)
rc_n:    .res 1         ; the stub the road's second stretch begins at

        .segment "BSS2"
_dsp_dma:   .res 1      ; SDMCTL: 0 while a screen is built
_dsp_mode:  .res 1      ; 0 text, 1 race
_pm_x:      .res 8      ; HPOSP0-3, HPOSM0-3
_pm_col:    .res 4      ; COLPM0-3
_pm_size:   .res 4      ; SIZEP0-3
_pm_sizem:  .res 1
_vbi_count: .res 1
_vbi_owed:  .res 1      ; bit 7: the long half of a VBI is still to do
ticks:      .res 1      ; sixtieths, counted by the vertical blank
taken:      .res 1      ; ...and those race_ticks has given out
is_pal:     .res 1
fifth:      .res 1
masked:     .res 1
twice:      .res 1
os_gone:    .res 1      ; the OS ROM is switched out
_lamp_on:   .res 1      ; the start's lamps are up: the players are theirs, over the words
_lamp_col:  .res 5      ; ...and each one's colour
lamp_was:   .res 1
os_msk:     .res 1      ; ...and the IRQs it had on

        .rodata
; the stubs (and past the last, the first: a road of one stretch has no second)
stub_lo: .repeat NSTUBS, n
        .byte   <(STUBS + n * STUB)
        .endrepeat
        .byte   <STUBS
stub_hi: .repeat NSTUBS, n
        .byte   >(STUBS + n * STUB)
        .endrepeat
        .byte   >STUBS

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

.ifdef ATARI48                  ; (start-up only: in the overlay)
        .segment "OVLCODE"
.endif
; void dsp_init(void)
_dsp_init:
        lda     #0
        sta     NMIEN
        lda     #<tdli
        sta     VDSLST
        lda     #>tdli
        sta     VDSLST+1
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
.if (.not .defined(__ATARI5200__)) .and (.not .defined(ATARI48))
        sei                     ; the 6502's vectors, in the RAM under the OS
        lda     PORTB
        and     #$FE
        sta     PORTB
        ldx     #5
@v:     lda     ramvec,x
        sta     $FFFA,x
        dex
        bpl     @v
        lda     PORTB
        ora     #$01
        sta     PORTB
        cli
.endif
        lda     #$C0
        sta     NMIEN
        rts

.ifdef ATARI48
        .code
.endif
.if .defined(ATARI48) .or .defined(__ATARI5200__)
; (a 48K machine has no RAM under its OS: it stays in; a 5200 has no OS)
_os_off:
_os_on: rts
.else
        .rodata
ramvec: .word   nmi_ram, reset_ram, irq_ram
        .code

; void os_off(void): the OS ROM out, its RAM in. Only the serial port may
; interrupt from here (the keyboard's IRQ is the OS's to take).
_os_off:
        sei
        lda     #0
        sta     NMIEN
        lda     POKMSK
        sta     os_msk
        and     #$38
        sta     POKMSK
        sta     IRQEN
        lda     PORTB
        and     #$FE
        sta     PORTB
        lda     #1
        sta     os_gone
        lda     #$C0
        sta     NMIEN
        cli
        rts

; void os_on(void): and back
_os_on: sei
        lda     #0
        sta     NMIEN
        sta     os_gone
        lda     PORTB
        ora     #$01
        sta     PORTB
        lda     os_msk          ; (the serial port's as they now are)
        and     #$C7
        sta     os_msk
        lda     POKMSK
        and     #$38
        ora     os_msk
        sta     POKMSK
        sta     IRQEN
        lda     #$FF            ; no key waiting
        sta     CH
        lda     #$C0
        sta     NMIEN
        cli
        rts

; the NMI, as the OS takes it
nmi_ram:
        bit     NMIST
        bpl     @vbi
        jmp     (VDSLST)
@vbi:   cld
        pha
        txa
        pha
        tya
        pha
        sta     NMIRES
        jmp     vbi

.ifdef TEST_NO_NET
; the IRQ (a build with no link: there should be none)
irq_ram:
        pha
        lda     #0
        sta     IRQEN
        lda     POKMSK
        sta     IRQEN
        pla
        rti
.else
        .import irq_ram         ; (nstream.s: the serial port's)
.endif

; RESET with the ROM out (a real machine's RESET puts it back first)
reset_ram:
        lda     PORTB
        ora     #$01
        sta     PORTB
        jmp     ($FFFC)
.endif

; uint8_t __fastcall__ palhue(uint8_t colour): a colour as this machine
; shows it. A PAL GTIA shows a hue about one step on from an NTSC one's:
; it is backed off. (X is kept.)
_palhue:
        ldy     is_pal
        beq     @x
        cmp     #$20
        bcc     @x
        sbc     #$10
@x:     rts

; void dsp_vwait(void): until a vertical blank has passed
_dsp_vwait:
        lda     _vbi_count
@w:     cmp     _vbi_count
        beq     @w
        rts

; ---- the text screen's DLI: the next row's colours, ready since the last --
; Nothing before the WSYNC but the PHA. The three stores are in by cycle 11
; of the row's first line, which ANTIC has to itself from cycle 26.
;
; Which row it is the beam says (VCOUNT), not a count of the interrupts:
; if one is ever lost, the row it was for keeps the colours of the row over
; it, the next is put right a line into itself, and the rest never knew.
tdli:   pha
        sta     WSYNC
        lda     nx_c2
        sta     COLPF2
        lda     nx_bk
        sta     COLBK
        lda     nx_c1
        sta     COLPF1
.ifndef __ATARI5200__
        sta     NMIRES          ; (answered: see the race's, below. The 5200's BIOS has done it)
.endif
        txa
        pha
        lda     VCOUNT          ; 20 + 4r on the line after row r's interrupt
        lsr     a
        lsr     a
        tax
        cpx     dli_idx         ; the row those colours were readied for?
        beq     @ok
        lda     _rw_c2-4,x      ; no (one was lost): this row's own, now
        sta     COLPF2
        lda     _rw_bk-4,x
        sta     COLBK
        lda     _rw_c1-4,x
        sta     COLPF1
@ok:    inx
        stx     dli_idx
        jsr     prep
        pla
        tax
        pla
        rti

; the colours of the row after the one the next interrupt is on (X: that
; interrupt's row and 5)
prep:   lda     _rw_bk-4,x
        sta     nx_bk
        lda     _rw_c1-4,x
        sta     nx_c1
        lda     _rw_c2-4,x
        sta     nx_c2
        rts

; ---- the race's DLIs --------------------------------------------------------
; Where a stub goes on to (road.s copies the stub itself, and its inks):
; the next DLI is the next stub's. The last of a set goes back to the
; first. No CLI in here: this may have interrupted the serial port's IRQ
; handler before it acknowledged its byte, and with IRQs back on the same
; IRQ would be taken again inside, and the byte stored twice.
;
; Each answers ANTIC (NMIRES) as it goes: NMIST then says "an interrupt of
; the display's that nothing has answered" only when one was lost, which is
; how the IRQ handlers find the one they hid (nstream.s: HIDDEN).
vnext:
.ifndef __ATARI5200__           ; (the 5200's BIOS has answered already)
        sta     NMIRES
.endif
        lda     VDSLST
        clc
        adc     #STUB
        sta     VDSLST
        bcc     @x
        inc     VDSLST+1
@x:     pla
        rti

vwrap:
.ifndef __ATARI5200__
        sta     NMIRES
.endif
        lda     #<STUBS
        sta     VDSLST
        lda     #>STUBS
        sta     VDSLST+1
        pla
        rti

; The stub of the stretch under row FAR_ROW goes on here: the three players
; and two missiles that the far things had over this line are the player's
; own car's from here down (sprites.s). Its first line is two lines off.
vown:   jsr     ownregs
        jmp     vnext
vownw:  jsr     ownregs         ; (...and it is the last stub: the chain winds back)
        jmp     vwrap

ownregs:
        lda     #48 + OWN_X
        sta     HPOSP0 + 1
        sta     HPOSP0 + 3
        lda     #48 + OWN_X + 16
        sta     HPOSP0 + 2
        lda     #48 + OWN_X + OWN_TYREL
        sta     HPOSM0 + 2
        lda     #48 + OWN_X + OWN_TYRER
        sta     HPOSM0 + 3
        lda     #1              ; twice as wide
        sta     SIZEP0 + 1
        sta     SIZEP0 + 2
        lda     #3              ; four times
        sta     SIZEP0 + 3
        lda     _pm_sizem
        ora     #$F0
        sta     SIZEM
        lda     own_col
        sta     COLPM0 + 1
        sta     COLPM0 + 2
        lda     #$0E
        sta     COLPM0 + 3
        rts

; the top stretch's stub goes on to the next stretch's, wherever that is
vroad:
.ifndef __ATARI5200__
        sta     NMIRES
.endif
        stx     dli_x
        ldx     rc_n
        lda     stub_lo,x
        sta     VDSLST
        lda     stub_hi,x
        sta     VDSLST+1
        ldx     dli_x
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
.ifndef __ATARI5200__           ; (the OS's first stage puts its shadow of this
        sta     COLOR0+1        ; one back every blank, AltirraOS's and the XL's:
.endif                          ; the shadows say what we do)
        lda     _rw_c2
        sta     COLPF2
.ifndef __ATARI5200__
        sta     COLOR0+2
.endif
        lda     #0
        sta     PRIOR
.ifndef __ATARI5200__
        sta     GPRIOR
        lda     CHBAS           ; (the OS's letters: its second stage would have put them there)
        sta     CHBASE
        lda     #0
.endif
        sta     GRACTL          ; no players on text (they'd keep their last byte)
        ldx     #5              ; row 0's interrupt is the next: row 1's colours
        stx     dli_idx
        jsr     prep
        jmp     @tail
        ; the race
@race:  lda     #<DL0
        sta     DLISTL
        lda     #>DL0
        sta     DLISTL+1
        lda     #<STUBS
        sta     VDSLST
        lda     #>STUBS
        sta     VDSLST+1
        lda     #0              ; the words: white on black
        sta     COLBK
        sta     COLPF2
        sta     COLPF3          ; (the tyres: the missiles are a fifth player)
.ifndef __ATARI5200__
        sta     COLOR0+2        ; (the OS's shadows: see the words' screen above)
.endif
        lda     #$0E
        sta     COLPF1
.ifndef __ATARI5200__
        sta     COLOR0+1
.endif
        lda     #$11            ; players over the picture, the missiles a player of their own
        sta     PRIOR
.ifndef __ATARI5200__
        sta     GPRIOR
.endif
        lda     #3
        sta     GRACTL
.ifdef ATARI48
        lda     CHBAS
        sta     CHBASE
.elseif .not .defined(__ATARI5200__)
        lda     #>FONT          ; (the OS's letters are out with its ROM)
        sta     CHBASE
.endif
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

; The players' places, sizes and colours for the frame to come: the things
; on the road's (sprites.s). While the start's lamps are up, the lamps'
; instead: five of them over the second row of words, the four players and
; the four missiles side by side; then the words' interrupt goes on to
; give the road's things theirs (vlamps), a line under them.
LAMP_X  = 48 + 48               ; the first lamp's left edge; they are 14 apart
players:
        lda     _lamp_on
        cmp     lamp_was
        beq     @same
        sta     lamp_was
        cmp     #0
        beq     @plain
        lda     #<vlamps
        sta     STUBS + 25
        lda     #>vlamps
        bne     @tail           ; (always)
@plain: lda     #<vnext
        sta     STUBS + 25
        lda     #>vnext
@tail:  sta     STUBS + 26
@same:  lda     _lamp_on
        beq     things
        ldx     #3
@l:     lda     lampx,x
        sta     HPOSP0,x
        lda     _lamp_col,x
        sta     COLPM0,x
        lda     #0
        sta     SIZEP0,x
        lda     lampm,x
        sta     HPOSM0,x
        dex
        bpl     @l
        lda     #0
        sta     SIZEM
        lda     _lamp_col+4
        sta     COLPF3
        rts
things: ldx     #7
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

; the words' stub goes on here while the lamps are up
vlamps: stx     dli_x
        jsr     things
        lda     #0
        sta     COLPF3          ; (the tyres again)
        ldx     dli_x
        jmp     vnext

        .rodata
lampx:  .byte   LAMP_X, LAMP_X + 14, LAMP_X + 28, LAMP_X + 42
lampm:  .byte   LAMP_X + 62, LAMP_X + 60, LAMP_X + 58, LAMP_X + 56  ; (missile 3 is the leftmost)
        .code

vbi_leave:
.ifdef __ATARI5200__
        lda     #1              ; the crt0's shadows not copied (see above)
        sta     CRITIC
        jmp     vbi_tail
.else
        lda     os_gone         ; with the OS out, the blank ends here
        beq     @os
        pla
        tay
        pla
        tax
        pla
        rti
@os:    lda     KEYDEL          ; the keyboard's debounce, stage 2's job
        beq     @kd
        dec     KEYDEL
@kd:    lda     #1              ; no stage 2 (see above)
        sta     CRITIC
        jmp     SYSVBV
.endif
