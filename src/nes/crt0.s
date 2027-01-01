;
; crt0.s -- FujiNet F1 Racer on the NES: start-up, the frame's interrupts,
; and the race's picture (server/internal/look/nes.go is what it is held
; to).
;
; The race (DM_RACE). Name table A has the sky and, under it, a straight
; road: a line of it for each of the road's 56 rows, in three blocks (the
; far eight rows; the other 48 with the ground's first colour; the same
; with its second). Table B, beside it, is the same sky and ground. A
; frame:
;
;   the blank   the sprites, the words, the scroll to the top of table A,
;               and MMC3's counter set for line 23's end
;   line 24     the first interrupt: the words are done, the sky slides
;               with the car's heading; the counter for line 124's end
;   line 125    the second: it sets a third for the end of the line
;               after, and waits for it in a run of NOPs, so the third
;               comes in with a cycle's doubt where the second had seven
;   line 127-   the third: a timed loop, 112 lines (loop.s). In each
;               line's blank it tells the PPU the line of table A to show
;               (a row's, for both of its lines) and how far to slide it,
;               and MMC3 the road's tiles (the kerb's colour and the dash
;               are tiles: six 1K banks of the same 64): a row's bytes
;               are the tables t_nt to t_bank of the set on the screen.
;
; The loop has the CPU for those 112 lines, and between a line's writes it
; has some seventy cycles to spare: in them it does the sums of a frame to
; come (rowsum.inc). The program (road.s) gives a set of the tables what
; each row's slice says (the source line, the tiles, the bend) and the
; frame's slide and lean at the eye, and says so (disp_go); the loop, as
; it shows another set, goes up the road for that one, a row a row: the
; row's slide, on by the lean, the lean on by the row's bend. Then the
; program has where the road is on every row, puts the sprites there
; (sprites.s) and hands the set to the blank (disp_pub), which shows it
; from the next frame.
;
; So there are three sets of the tables (one on the screen, one handed
; over or being given its sprites, one being made) and a fourth that is
; no one's, for the loop's sums when the program has nothing ready for
; them; and two of the sprites' table. A frame is on the screen two
; blanks after the controller was read for it.
;
; The screens of words (DM_TEXT) are name table B, which the race has as
; ground: disp_text clears it and puts the letters' four forms in as the
; background's tiles; disp_race puts back what the race wants. Their 24
; rows of 32 are kept in txt, and the blank writes the rows that have
; changed (scr.c).
;
; MMC3's select register is shared: whoever writes it notes it in
; mmc3_sel first, and the interrupts put it back.
;
        .export         __STARTUP__ : absolute = 1
        .export         _exit
        .exportzp       _mmc3_sel, _r6_bank, _nes_region, _disp_mode, _shown, _sky_shift, _pal_new, _oam_made
        .exportzp       _set_made, _set_place, _go, _pad_now, _hud_new, _tick_all
        .exportzp       wsl, wsm, wsh, wdxl, wdxm, wdxh, sumy, golatch, zend
        .export         _disp_go, _disp_first, _disp_busy, _disp_pub, _disp_reset, _race_ticks, _hud
        .export         _nes_frames, _prg_r6, _disp_wait, _pal, loop_out
        .export         irq_in := irq           ; (the rigs': where the interrupts' own writes to the PPU are)
        .export         t_nt, t_ys, t_xs, t_lo, t_bank, t_ylo, t_ddx, t_ddxs
        .export         _disp_text, _disp_race, _txt_flush, _txt, _txt_dirty, _txt_attr, _txt_adirty
        .import         __ART3_LOAD__
        .import         loop, _shift_new
        .importzp       _f_sl, _f_sm, _f_sh, _f_dxl, _f_dxm
        .import         initlib, donelib, callmain, zerobss, copydata
        .import         __CSTACK_START__, __CSTACK_SIZE__
        .import         __ART1_LOAD__, __ART2_LOAD__
        .import         _snd_vbi
        .include        "zeropage.inc"
        .include        "nes.inc"
        .include        "tables.inc"
        .include        "rowsum.inc"

; ---------------------------------------------------------------------------
; The header: NES 2.0, mapper 4, 256K PRG, 32K CHR-RAM, 8K PRG-RAM.
.segment "HEADER"
        .byte   "NES", $1A
        .byte   16              ; PRG: 16 x 16K
        .byte   0               ; CHR-ROM: none (RAM)
        .byte   $40             ; mapper 4 (low); MMC3 sets the mirroring
        .byte   $08             ; NES 2.0
        .byte   0, 0            ; mapper high, submapper; ROM size high
        .byte   $07             ; PRG-RAM 64 << 7 = 8K
        .byte   $09             ; CHR-RAM 64 << 9 = 32K
        .byte   0, 0, 0, 0

.segment "ZEROPAGE"
_mmc3_sel:   .res 1             ; the program's bank select
_r6_bank:    .res 1             ; and R6's bank
_nes_region: .res 1             ; 0 NTSC, 1 PAL, 2 a Dendy (50 Hz, NTSC's lines)
_disp_mode:  .res 1             ; DM_*
_shown:      .res 1             ; the set of the rows' tables on the screen: 0, ROWS_SET or twice that
_set_made:   .res 1             ; ...and the one being made,
set_sum:     .res 1             ; the one the loop does the sums for, or has done ($FF: none),
_set_place:  .res 1             ; the one whose sums are done: its sprites are next ($FF: none)
pub:         .res 1             ; ...and one handed over, for the blank to show ($FF: none),
pub_oam:     .res 1             ; with its sprites' table
_go:         .res 1             ; the program's part of the set being made is done: the loop's sums are wanted
golatch:     .res 1             ; ...as the loop found it when it began
sumy:        .res 1             ; the last entry of the set the loop's sums are for
_sky_shift:  .res 1             ; how far the sky has slid
_pal_new:    .res 1             ; the palettes have changed: written in the next blank
_oam_made:   .res 1             ; the sprites' table being made (its page)
oam_shown:   .res 1
_pad_now:        .res 1             ; the controller: PAD_*
_hud_new:    .res 1             ; the words have changed: HUD_* (nes.inc)
_tick_all:   .res 1             ; sixtieths of a second, counted by the blank
tick_seen:   .res 1
pal5:        .res 1             ; (50 Hz: frames to the fifth, which is two sixtieths)
irq_step:    .res 1
zend:        .res 1             ; the loop's last row
nes_count:   .res 2
src:         .res 2
cnt:         .res 2
nsrc:        .res 2             ; (the blank's own)
ncnt:        .res 1
; the loop's sums (rowsum.inc)
wsl:         .res 1             ; a row's slide: 256ths of a pixel,
wsm:         .res 1             ; pixels,
wsh:         .res 1             ; and the table beside (or neither)
wdxl:        .res 1             ; the lean a row,
wdxm:        .res 1
wdxh:        .res 1             ; ...and its sign

.segment "BSS"
_nes_frames: .res 2             ; every vertical blank
_pal:        .res 32            ; the palettes: the background's four, the sprites' four
_hud:        .res 64            ; the words: two rows of tiles (name table A's rows 1 and 2)
shifts:      .res 3             ; each set's slide of the sky
; the screens of words
_txt:        .res 24 * 32       ; a cell: its letter less 32, and its form in the top two bits
_txt_dirty:  .res 24            ; a row has changed: the blank writes it
_txt_attr:   .res 8             ; the attribute table's rows: a byte each (all eight of a row are the same)
_txt_adirty: .res 8

.segment "OAM"
_oam:        .res 512           ; (two tables: OAM_A and the page after it)

; The rows' tables, a page each: a set's 56 entries from 0, ROWS_SET and
; twice that, the top row of the road first; and from three times, no
; one's.
.segment "ROWTAB"
t_nt:        .res 256           ; the first write to PPUADDR: the table's bit ($84: the row is all ground)
t_ys:        .res 256           ; the source line
t_xs:        .res 256           ; the slide's low eight bits
t_lo:        .res 256           ; the second write to PPUADDR
t_bank:      .res 256           ; the road's tiles' bank
t_ylo:       .res 256           ; the source line's part of t_lo
t_ddx:       .res 256           ; the bend of the row's slice: what the lean gains there,
t_ddxs:      .res 256           ; and its sign

; ---------------------------------------------------------------------------
.segment "STARTUP"

start:
        sei
        cld
        ldx     #$FF
        txs
        inx
        stx     PPUCTRL         ; NMI off
        stx     PPUMASK
        stx     $4010           ; no DMC interrupt
        lda     #$40
        sta     $4017           ; no APU frame interrupt
        stx     MMC3_IRQOFF
        bit     PPUSTATUS
@v1:    bit     PPUSTATUS
        bpl     @v1

        ; MMC3: the background's four 1K banks at $0000, the sprites' two
        ; 2K at $1000; PRG: $8000 R6, $A000 R7, $C000 fixed
        ldy     #0
@mm:    tya
        ora     #SEL_CHR
        sta     MMC3_SEL
        lda     mmc3_init,y
        sta     MMC3_DATA
        iny
        cpy     #8
        bne     @mm
        lda     #$80
        sta     MMC3_RAM        ; the cartridge's RAM on, writable
        lda     #0
        sta     MMC3_MIRROR     ; the two name tables side by side

        lda     #0              ; the cartridge's 8K: all of it zero
        sta     $00
        tay
        ldx     #$60
@wram:  stx     $01
@wb:    sta     ($00),y
        iny
        bne     @wb
        inx
        cpx     #$80
        bne     @wram
        lda     #0              ; ...and the console's (nothing is on the stack yet)
        tax
@clr:   sta     $00,x
        sta     $0100,x
        sta     $0200,x
        sta     $0300,x
        sta     $0400,x
        sta     $0500,x
        sta     $0600,x
        sta     $0700,x
        inx
        bne     @clr
        lda     #SEL_CHR | 6
        sta     _mmc3_sel
        sta     MMC3_SEL
        lda     mmc3_init+6
        sta     _r6_bank
        lda     #$F8            ; the sprites all off the screen
@ofs:   sta     OAM_A,x
        sta     OAM_A + $100,x
        inx
        bne     @ofs
        jsr     _disp_reset
        lda     #5
        sta     pal5

@v2:    bit     PPUSTATUS
        bpl     @v2
        ; the console: a loop's passes (12 cycles each) from this vertical
        ; blank to the next: NTSC ~2482 ($9xx), PAL ~2771 ($Axx), a Dendy
        ; (50 Hz, NTSC's lines) ~2955 ($Bxx); a blank missed: again
@reg:   bit     PPUSTATUS
@rf:    bit     PPUSTATUS
        bpl     @rf
        ldx     #0
        ldy     #0
@rc:    inx
        bne     @rb
        iny
@rb:    bit     PPUSTATUS
        bpl     @rc
        .assert >@rc = >*, error, "the console's count: a branch across a page"
        stx     nes_count
        sty     nes_count+1
        cpy     #$0C
        bcs     @reg
        lda     #0              ; NTSC
        cpy     #$0A
        bcc     @rs
        lda     #1              ; PAL
        cpy     #$0B
        bcc     @rs
        lda     #2              ; a Dendy
@rs:    sta     _nes_region

        jsr     pictures        ; CHR-RAM and the name tables, from the cartridge
        jsr     zerobss
        jsr     copydata
        lda     #<(__CSTACK_START__ + __CSTACK_SIZE__)
        ldx     #>(__CSTACK_START__ + __CSTACK_SIZE__)
        sta     c_sp
        stx     c_sp+1
        lda     #CTRL_RACE
        sta     PPUCTRL         ; the frame's clock
        cli
        jsr     initlib
        jsr     callmain
_exit:  jsr     donelib
        jmp     start

mmc3_init:
        .byte   CHR_SPR, CHR_SPR + 2                            ; R0, R1: the sprites
        .byte   CHR_ROAD, CHR_TOP, CHR_TOP + 1, CHR_TOP + 2     ; R2 to R5: the background
        .byte   1, 0                                            ; R6, R7

; ---------------------------------------------------------------------------
.segment "CODE"

; void __fastcall__ prg_r6(uint8_t bank): the window at $8000 gets PRG bank A.
_prg_r6:
        ldx     #SEL_CHR | 6
        stx     _mmc3_sel
        sta     _r6_bank
        stx     MMC3_SEL
        sta     MMC3_DATA
        rts

; void disp_go(void): the program's part of the set being made is done
; (the tables t_bank, t_ys, t_ylo, t_ddx, t_ddxs; f_s and f_dx): the loop
; that begins after this does its sums, and then disp_busy says no. The
; set given to the loop before it has its sums: its sprites are next
; (set_place). The next set is the one to make.
_disp_go:
        jsr     given
        lda     set_sum
        sta     _set_place
        stx     set_sum
        lda     #1
        sta     _go
.ifdef RIG_AUTO
        lda     #$80            ; (a rig's mark: when in the frame this was. The register has this already.)
        sta     MMC3_RAM
.endif
        rts

; void disp_first(void): with the display off, a race's first frame: the
; set being made has its sums too (road_sums): its sprites are next.
_disp_first:
        jsr     given
        stx     _set_place
        lda     #$FF
        sta     set_sum
        rts

; the set being made is given up (X), its slide of the sky with it; the
; next is the one to make
given:  lda     _set_made
        asl     a
        rol     a
        rol     a
        and     #3
        tax
        lda     _shift_new
        sta     shifts,x
        ldx     _set_made
        txa
        clc
        adc     #ROWS_SET
        cmp     #3 * ROWS_SET
        bcc     @set
        lda     #0
@set:   sta     _set_made
        rts

; uint8_t disp_busy(void): the loop has not done the sums yet, or the set
; handed over before is not on the screen yet (its sprites' table is the
; one to write next, and its rows' the next set to make).
_disp_busy:
        ldx     #0
        lda     _go
        bne     @yes
        lda     pub
        eor     #$FF
@yes:   rts

; void disp_pub(void): the sprites of set_place are made: it is on the
; screen from the next blank. The other table of sprites is the one to
; write next.
_disp_pub:
        lda     _oam_made
        sta     pub_oam
        eor     #1
        sta     _oam_made
        lda     _set_place
        sta     pub
        lda     #$FF
        sta     _set_place
.ifdef RIG_AUTO
        lda     #0              ; (a rig's mark)
        sta     MMC3_MIRROR
.endif
        rts
        .assert >OAM_A = 2, error, "the sprites' two tables: pages 2 and 3"

; void disp_reset(void): with the display off: nothing is made or waiting
_disp_reset:
        lda     #$FF
        sta     pub
        lda     #0
        sta     _go
        sta     golatch
        sta     _set_made
        lda     #$FF
        sta     set_sum
        sta     _set_place
        lda     #2 * ROWS_SET
        sta     _shown
        lda     #>OAM_A + 1
        sta     oam_shown
        lda     #>OAM_A
        sta     _oam_made
        rts

; uint8_t race_ticks(void): sixtieths of a second since it was last asked
_race_ticks:
        lda     _tick_all
        sec
        sbc     tick_seen
        pha
        clc
        adc     tick_seen
        sta     tick_seen
        pla
        cmp     #7              ; (six at most: a stall is let go)
        bcc     @few
        lda     #6
@few:   ldx     #0
        rts

; void disp_wait(void): until the next vertical blank has been and gone
_disp_wait:
        lda     _nes_frames
@w:     cmp     _nes_frames
        beq     @w
        rts

; A of CHR-RAM's 1K banks from (src), into bank X and on: each is put at
; $0000 through R2 and written there.
chr:    sta     cnt
@bank:  lda     #SEL_R2
        sta     MMC3_SEL
        stx     MMC3_DATA
        lda     #0
        sta     PPUADDR
        sta     PPUADDR
        jsr     k1
        inx
        dec     cnt
        bne     @bank
        rts

; 1K from (src) to the PPU, where it is pointed; src moves on
k1:     ldy     #0
        lda     #4
        sta     cnt+1
@b:     lda     (src),y
        sta     PPUDATA
        iny
        bne     @b
        inc     src+1
        dec     cnt+1
        bne     @b
        rts

; The pictures, with the display off: the road's tiles and the two name
; tables (bank 1), the letters and the sky (bank 2).
pictures:
        lda     #1
        jsr     _prg_r6
        lda     #<__ART1_LOAD__
        sta     src
        lda     #>__ART1_LOAD__
        sta     src+1
        ldx     #CHR_ROAD
        lda     #6
        jsr     chr
        lda     #$20            ; table A, then B after it
        sta     PPUADDR
        lda     #0
        sta     PPUADDR
        jsr     k1
        jsr     k1
        lda     #2
        jsr     _prg_r6
        lda     #<__ART2_LOAD__
        sta     src
        lda     #>__ART2_LOAD__
        sta     src+1
        ldx     #CHR_TOP
        lda     #3
        jsr     chr
        ldx     #CHR_SPR        ; (the sprites follow the top's tiles in the bank)
        lda     #4
        jsr     chr
        lda     #PRG_ART3       ; the screens' letters
        jsr     _prg_r6
        lda     #<__ART3_LOAD__
        sta     src
        lda     #>__ART3_LOAD__
        sta     src+1
        ldx     #CHR_TEXT
        lda     #4
        jsr     chr
        lda     #SEL_R2         ; (R2: the road's tiles again)
        sta     MMC3_SEL
        lda     #CHR_ROAD
        sta     MMC3_DATA
        lda     _mmc3_sel
        sta     MMC3_SEL
        rts

; ---- the screens of words ---------------------------------------------------
; R2 to R5: CHR's bank A and the three after it
tiles:  ldx     #2
@t:     pha
        txa
        ora     #SEL_CHR
        sta     _mmc3_sel
        sta     MMC3_SEL
        pla
        sta     MMC3_DATA
        clc
        adc     #1
        inx
        cpx     #6
        bne     @t
        lda     #SEL_CHR | 6
        sta     _mmc3_sel
        sta     MMC3_SEL
        rts

; void disp_text(void): with the display off (DM_OFF, and a blank gone by):
; the letters are the background's tiles, name table B is empty, the
; palettes are pal's.
_disp_text:
        lda     #CHR_TEXT
        jsr     tiles
        bit     PPUSTATUS
        lda     #$24
        sta     PPUADDR
        lda     #0
        sta     PPUADDR
        tay
        ldx     #4
@z:     sta     PPUDATA
        iny
        bne     @z
        dex
        bne     @z
        lda     #$3F
        sta     PPUADDR
        stx     PPUADDR
@p:     lda     _pal,x
        sta     PPUDATA
        inx
        cpx     #32
        bne     @p
        lda     #0              ; (off the palettes: the screen, while it is off, is the colour the address is at)
        sta     PPUADDR
        sta     PPUADDR
        sta     _pal_new
        rts

; void disp_race(void): with the display off: the background's tiles and
; name table B as the race has them (the cartridge's copies).
_disp_race:
        lda     #CHR_TOP - 1    ; (R2 is the road's: the loop picks its bank a line)
        jsr     tiles
        lda     #SEL_R2
        sta     _mmc3_sel
        sta     MMC3_SEL
        lda     #CHR_ROAD
        sta     MMC3_DATA
        lda     _r6_bank
        pha
        lda     #PRG_ART1
        jsr     _prg_r6
        lda     #<(__ART1_LOAD__ + $1C00)
        sta     src
        lda     #>(__ART1_LOAD__ + $1C00)
        sta     src+1
        bit     PPUSTATUS
        lda     #$24
        sta     PPUADDR
        lda     #0
        sta     PPUADDR
        jsr     k1
        lda     #0
        sta     PPUADDR
        sta     PPUADDR
        pla
        jmp     _prg_r6

; void txt_flush(void): with the display off: all of the words' screen
_txt_flush:
        bit     PPUSTATUS
        lda     #>($2400 + TEXT_ROW * 32)
        sta     PPUADDR
        lda     #<($2400 + TEXT_ROW * 32)
        sta     PPUADDR
        lda     #<_txt
        sta     src
        lda     #>_txt
        sta     src+1
        ldx     #3
        ldy     #0
@c:     lda     (src),y
        sta     PPUDATA
        iny
        bne     @c
        inc     src+1
        dex
        bne     @c
        ldx     #23
        lda     #0
@d:     sta     _txt_dirty,x
        dex
        bpl     @d
        lda     #$27
        sta     PPUADDR
        lda     #$C0
        sta     PPUADDR
        ldx     #0
@a:     lda     #0
        sta     _txt_adirty,x
        lda     _txt_attr,x
        ldy     #8
@w:     sta     PPUDATA
        dey
        bne     @w
        inx
        cpx     #8
        bne     @a
        lda     #0
        sta     PPUADDR
        sta     PPUADDR
        rts

; a row of the words: where it is in name table B, and in txt
trow_lo: .repeat 24, r
        .byte   <($2400 + (r + TEXT_ROW) * 32)
        .endrepeat
trow_hi: .repeat 24, r
        .byte   >($2400 + (r + TEXT_ROW) * 32)
        .endrepeat
tbuf_lo: .repeat 24, r
        .byte   <(_txt + r * 32)
        .endrepeat
tbuf_hi: .repeat 24, r
        .byte   >(_txt + r * 32)
        .endrepeat

; The blank's part of them: three rows that have changed, at the most,
; and the attributes' rows.
words:  bit     PPUSTATUS
        lda     #3
        sta     ncnt
        ldx     #0
@scan:  lda     _txt_dirty,x
        bne     @row
@next:  inx
        cpx     #24
        bne     @scan
        jmp     @attrs
@row:   lda     #0              ; (first: a change from here on marks it again)
        sta     _txt_dirty,x
        lda     trow_hi,x
        sta     PPUADDR
        lda     trow_lo,x
        sta     PPUADDR
        lda     tbuf_lo,x
        sta     nsrc
        lda     tbuf_hi,x
        sta     nsrc+1
        ldy     #0
        .repeat 32
        lda     (nsrc),y
        sta     PPUDATA
        iny
        .endrepeat
        dec     ncnt
        beq     @attrs
        jmp     @next
@attrs: ldx     #7
@a:     lda     _txt_adirty,x
        beq     @an
        lda     #0
        sta     _txt_adirty,x
        lda     #$27
        sta     PPUADDR
        txa
        asl     a
        asl     a
        asl     a
        ora     #$C0
        sta     PPUADDR
        lda     _txt_attr,x
        .repeat 8
        sta     PPUDATA
        .endrepeat
@an:    dex
        bpl     @a
        lda     #CTRL_TEXT
        sta     PPUCTRL
        lda     #0
        sta     PPUSCROLL
        sta     PPUSCROLL
        lda     #MASK_TEXT
        sta     PPUMASK
        rts

; ---------------------------------------------------------------------------
; The vertical blank.
nmi:    pha
        txa
        pha
        tya
        pha
        inc     _nes_frames
        bne     @f
        inc     _nes_frames+1
@f:     inc     _tick_all       ; a sixtieth of a second; at 50 Hz every fifth frame is two
        lda     _nes_region
        beq     @t
        dec     pal5
        bne     @t
        lda     #5
        sta     pal5
        inc     _tick_all
@t:     lda     #1              ; the controller: A, B, SELECT, START, up, down, left, right
        sta     $4016
        sta     _pad_now
        lsr     a
        sta     $4016
@p:     lda     $4016
        lsr     a
        rol     _pad_now
        bcc     @p
        lda     _disp_mode
        cmp     #DM_RACE
        beq     @race
        cmp     #DM_OFF         ; the display off: nothing is drawn
        bne     @text
        sta     PPUMASK
        sta     MMC3_IRQOFF
        jmp     @x
@text:  sta     MMC3_IRQOFF     ; the screens of words
        jsr     words
        jmp     @x
@race:  bit     PPUSTATUS
        lda     pub             ; a set handed over: its rows, its sky, its sprites
        cmp     #$FF            ; (a set is 0, 64 or 128: not the sign)
        beq     @kept
        sta     _shown
        asl     a
        rol     a
        rol     a
        and     #3
        tax
        lda     shifts,x
        sta     _sky_shift
        lda     pub_oam
        sta     oam_shown
        lda     #$FF
        sta     pub
@kept:  lda     #0
        sta     OAMADDR
        lda     oam_shown
        sta     OAMDMA
        lda     _pal_new
        beq     @same
        lda     #$3F
        sta     PPUADDR
        lda     #0
        sta     PPUADDR
        sta     _pal_new
        tax
@pal:   lda     _pal,x
        sta     PPUDATA
        inx
        cpx     #32
        bne     @pal
        beq     @worded         ; (the words wait a frame: the blank is short)
@same:  lda     _hud_new
        beq     @worded
        bpl     @some
        lda     #$20            ; all of them
        sta     PPUADDR
        sta     PPUADDR
        ldx     #0
@w:     lda     _hud,x
        sta     PPUDATA
        inx
        cpx     #64
        bne     @w
        beq     @wdone          ; (always)
@some:  lsr     a               ; the clock's seven
        bcc     @nclk
        tay
        lda     #$20
        sta     PPUADDR
        lda     #$20 + 17
        sta     PPUADDR
        ldx     #17
@clk:   lda     _hud,x
        sta     PPUDATA
        inx
        cpx     #24
        bne     @clk
        tya
@nclk:  lsr     a               ; the speed's three
        bcc     @nspd
        tay
        lda     #$20
        sta     PPUADDR
        lda     #$20 + 33
        sta     PPUADDR
        lda     _hud + 33
        sta     PPUDATA
        lda     _hud + 34
        sta     PPUDATA
        lda     _hud + 35
        sta     PPUDATA
        tya
@nspd:  lsr     a               ; the gear
        bcc     @wdone
        lda     #$20
        sta     PPUADDR
        lda     #$20 + 62
        sta     PPUADDR
        lda     _hud + 62
        sta     PPUDATA
@wdone: lda     #0
        sta     _hud_new
@worded:
        lda     #CTRL_RACE
        sta     PPUCTRL
        lda     #0
        sta     PPUSCROLL
        sta     PPUSCROLL
        lda     #MASK_ALL
        sta     PPUMASK
        lda     #IRQ_WORDS      ; the first interrupt
        sta     MMC3_LATCH
        sta     MMC3_RELOAD
        sta     MMC3_IRQOFF
        sta     MMC3_IRQON
        lda     #0
        sta     irq_step
@x:     jsr     _snd_vbi
        lda     _mmc3_sel
        sta     MMC3_SEL
        pla
        tay
        pla
        tax
        pla
        rti

; ---------------------------------------------------------------------------
; MMC3's counter. (The way to the third is the same every time: its cycles
; are counted.)
irq:    pha                     ; 3
        txa                     ; 2
        pha                     ; 3
        tya                     ; 2
        pha                     ; 3
        ldx     irq_step        ; 3
        beq     @words          ; 2
        dex                     ; 2
        beq     @arm            ; 2
        jmp     loop            ; 3
        ; line 24: the sky's slide; the next at line 124's end
@words: sta     MMC3_IRQOFF
        lda     _sky_shift
        sta     PPUSCROLL
        lda     #0
        sta     PPUSCROLL
        lda     #IRQ_ARM
        sta     MMC3_LATCH
        sta     MMC3_RELOAD
        sta     MMC3_IRQON
        inc     irq_step
        lda     _mmc3_sel
        sta     MMC3_SEL
        pla
        tay
        pla
        tax
        pla
        rti
        ; line 125: one more at the end of the line after this (the counter
        ; is loaded with 1 at this line's end: loaded with 0, some MMC3s
        ; would not go off), met in a run of NOPs. Before them: the set the
        ; loop's sums are for (the one being made, if the program's part of
        ; it is done; or the one that is no one's), and where they begin.
@arm:   sta     MMC3_IRQOFF
        lda     #1
        sta     MMC3_LATCH
        sta     MMC3_RELOAD
        sta     MMC3_IRQON
        inc     irq_step
        lda     #3 * ROWS_SET
        ldx     _go
        stx     golatch
        beq     @none
        lda     set_sum
@none:  clc
        adc     #VIEW_N - 1     ; (the nearest row is the set's last)
        sta     sumy
        PARAMS
        cli
        .repeat 110
        nop
        .endrepeat
        ; (it never came: the frame goes without its road)

; the loop's way out: if it had a set to do the sums for, they are done
loop_out:
        bit     PPUSTATUS       ; (the address's two writes are in step again)
        lda     golatch
        beq     @no
        lda     #0
        sta     golatch
        sta     _go
@no:    lda     _mmc3_sel       ; (the road's tiles stay as the last row has them: its line is still to show)
        sta     MMC3_SEL
        pla
        tay
        pla
        tax
        pla
        rti

.segment "VECTORS"
        .word   nmi
        .word   start
        .word   irq

.segment "CLAIM"
        .byte   "FUJI"
