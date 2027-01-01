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
;   the blank   the sprites, the scroll to the top of table A, and MMC3's
;               counter set for line 23's end
;   line 24     the first interrupt: the words are done, the sky slides
;               with the car's heading; the counter for line 125's end
;   line 125    the second: it only sets a third for the end of the line
;               after, and waits for it in a run of NOPs, so the third
;               comes in with a cycle's doubt where the second had seven
;   line 127-   the third: a timed loop, 112 lines. In each line's blank
;               it tells the PPU the line of table A to show (a row's, for
;               both of its lines) and how far to slide it, and MMC3 the
;               road's tiles (the kerb's colour and the dash are tiles:
;               six 1K banks of the same 64). The four bytes a row and
;               the bank are the tables t_nt to t_bank, made by road.s.
;
; Three sets of those tables, and three of the sprites' (their pages): one
; is on the screen, one made and waiting for the next frame, one being
; made (disp_made; the blank's interrupt takes the waiting one). So a
; frame that takes a little longer than the screen's is shown at the
; screen's next all the same: it costs a frame shown twice, not half the
; pace.
;
; The loop is the CPU's for those 112 lines; the program has the rest of
; the frame, and is only interrupted by it.
;
; MMC3's select register is shared: whoever writes it notes it in
; mmc3_sel first, and the interrupts put it back.
;
        .export         __STARTUP__ : absolute = 1
        .export         _exit
        .exportzp       _mmc3_sel, _r6_bank, _nes_region, _disp_mode, _shown, _sky_shift, _pal_new, _oam_made
        .exportzp       _set_made, _disp_ready, _pad, _hud_new
        .import         _snd_vbi
        .export         _disp_made, _disp_reset, _race_ticks, _hud, _tick_all
        .import         _shift_new
        .export         _nes_frames, _oam, _prg_r6, _disp_wait, _pal
        .export         t_nt, t_ys, t_xs, t_lo, t_bank
        .export         _t_nt := t_nt, _t_ys := t_ys, _t_xs := t_xs, _t_lo := t_lo, _t_bank := t_bank
        .import         initlib, donelib, callmain, zerobss, copydata
        .import         __CSTACK_START__, __CSTACK_SIZE__
        .import         __ART1_LOAD__, __ART2_LOAD__
        .include        "zeropage.inc"
        .include        "nes.inc"
        .include        "tables.inc"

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
_shown:      .res 1             ; the set of the rows' tables on the screen: 0 or ROWS_SET
_sky_shift:  .res 1             ; how far the sky has slid
_pal_new:    .res 1             ; the palettes have changed: written in the next blank
_set_made:   .res 1             ; the set being made: 0, ROWS_SET or twice that
_disp_ready: .res 1             ; the set made and waiting for the next frame ($FF: none)
_oam_made:   .res 1             ; the sprites' table being made (its page)
oam_shown:   .res 1
_pad:        .res 1             ; the controller: PAD_*
_hud_new:    .res 1             ; the words have changed: 1 the clock's digits, 2 and over all of them
tick_all:    .res 1             ; sixtieths of a second, counted by the blank
_tick_all = tick_all
tick_seen:   .res 1
pal5:        .res 1             ; (50 Hz: frames to the fifth, which is two sixtieths)
irq_step:    .res 1
groups:      .res 1
nes_count:   .res 2
src:         .res 2
cnt:         .res 2

.segment "BSS"
_nes_frames: .res 2             ; every vertical blank
_pal:        .res 32            ; the palettes: the background's four, the sprites' four
_hud:        .res 64            ; the words: two rows of tiles (name table A's rows 1 and 2)
shifts:      .res 3             ; each set's slide of the sky

.segment "OAM"
_oam:        .res 768           ; (three tables: OAM_A and the two pages after it)

; the rows' tables, a page each: a set's 56 entries from 0 and from ROWS_SET
.segment "ROWTAB"
t_nt:        .res 256           ; the first write to PPUADDR: the table's bit
t_ys:        .res 256           ; the source line
t_xs:        .res 256           ; the slide's low eight bits
t_lo:        .res 256           ; the second write to PPUADDR
t_bank:      .res 256           ; the road's tiles' bank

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
        sta     OAM_A + $200,x
        inx
        bne     @ofs
        lda     #>OAM_A
        sta     oam_shown
        lda     #>OAM_A + 1
        sta     _oam_made
        lda     #ROWS_SET
        sta     _set_made
        lda     #$FF
        sta     _disp_ready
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

; void disp_made(void): the set being made is whole: it is on the screen
; from the next frame, and the third set is the one to make now. (If the
; set made before has not had its turn yet, that is waited for: a caller
; with something better to do looks at disp_ready itself first.)
_disp_made:
        lda     _disp_ready
        cmp     #$FF            ; (a set is 0, 64 or 128: not the sign)
        bne     _disp_made
        lda     _set_made       ; its slide of the sky goes with it
        asl     a
        rol     a
        rol     a
        and     #3
        tax
        lda     _shift_new
        sta     shifts,x
        sec                     ; the set that is neither on the screen nor this one
        lda     #3 * ROWS_SET
        sbc     _shown
        sbc     _set_made
        tax
        lda     _set_made
        stx     _set_made
        sta     _disp_ready
        txa
        asl     a
        rol     a
        rol     a
        and     #3
        clc
        adc     #>OAM_A
        sta     _oam_made
        rts

; void disp_reset(void): with the display off: nothing is made or waiting
_disp_reset:
        lda     #$FF
        sta     _disp_ready
        lda     #0
        sta     _shown
        lda     #ROWS_SET
        sta     _set_made
        lda     #>OAM_A
        sta     oam_shown
        lda     #>OAM_A + 1
        sta     _oam_made
        rts

; uint8_t race_ticks(void): sixtieths of a second since it was last asked
_race_ticks:
        lda     tick_all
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
        lda     #SEL_R2         ; (R2: the road's tiles again)
        sta     MMC3_SEL
        lda     #CHR_ROAD
        sta     MMC3_DATA
        lda     _mmc3_sel
        sta     MMC3_SEL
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
@f:     inc     tick_all        ; a sixtieth of a second; at 50 Hz every fifth frame is two
        lda     _nes_region
        beq     @t
        dec     pal5
        bne     @t
        lda     #5
        sta     pal5
        inc     tick_all
@t:     lda     #1              ; the controller: A, B, SELECT, START, up, down, left, right
        sta     $4016
        sta     _pad
        lsr     a
        sta     $4016
@p:     lda     $4016
        lsr     a
        rol     _pad
        bcc     @p
        lda     _disp_mode
        cmp     #DM_RACE
        beq     @race
        cmp     #DM_OFF         ; the display off: nothing is drawn
        bne     @other
        sta     PPUMASK
        sta     MMC3_IRQOFF
@other: jmp     @x
@race:  bit     PPUSTATUS
        lda     _disp_ready     ; a frame that is made: its rows, its sky, its sprites
        cmp     #$FF
        beq     @kept
        sta     _shown
        asl     a
        rol     a
        rol     a
        and     #3
        tax
        lda     shifts,x
        sta     _sky_shift
        txa
        clc
        adc     #>OAM_A
        sta     oam_shown
        lda     #$FF
        sta     _disp_ready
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
        cmp     #2
        bcs     @all
        lda     #$20            ; the clock's seven
        sta     PPUADDR
        lda     #$20 + 17
        sta     PPUADDR
        ldx     #17
@clk:   lda     _hud,x
        sta     PPUDATA
        inx
        cpx     #24
        bne     @clk
        beq     @wdone          ; (always)
@all:   lda     #$20
        sta     PPUADDR
        sta     PPUADDR
        ldx     #0
@w:     lda     _hud,x
        sta     PPUDATA
        inx
        cpx     #64
        bne     @w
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
        ; line 24: the sky's slide; the next at line 125's end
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
        ; would not go off), met in a run of NOPs
@arm:   sta     MMC3_IRQOFF
        lda     #1
        sta     MMC3_LATCH
        sta     MMC3_RELOAD
        sta     MMC3_IRQON
        inc     irq_step
        cli
        .repeat 110
        nop
        .endrepeat
        jmp     loop_out        ; (it never came: the frame goes without its road)

; ---------------------------------------------------------------------------
; The timed loop. Everything here is counted in cycles: no branch crosses
; a page (the segment is a page's), the tables' reads do not (a page each).
.segment "LOOP"

; How long after the third interrupt the loop's first blank is: found with
; tools/nessim's `events` (the three writes fall in dots 257 to 320).
LEAD_NTSC = 16
LEAD_PAL  = 7

rts12:  rts                     ; (a JSR here and back: twelve cycles)

; n cycles of nothing (2, or 4 and more... and 3, 5)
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

; in a line's blank: the slide and the source line to the PPU, the road's
; tiles to MMC3 (16 cycles; Y and A hold the first two)
.macro  BLANK
        sty     PPUSCROLL
        sta     PPUADDR
        lda     t_bank,x
        sta     MMC3_DATA
.endmacro

; before it: what only the PPU's own copy of the address hears, and the
; two for the blank (24 cycles)
.macro  AHEAD
        lda     t_nt,x
        sta     PPUADDR
        lda     t_ys,x
        sta     PPUSCROLL
        ldy     t_xs,x
        lda     t_lo,x
.endmacro

; A row: two lines of l1 and l2 cycles, and `after` cycles of the loop's own
; counting that follow it.
.macro  ROW     l1, l2, after
        BLANK
        AHEAD
        delay   (l1) - 40
        BLANK
        inx
        AHEAD
        delay   (l2) - 42 - (after)
.endmacro

; The third interrupt: the first two left seven bytes on the stack that no
; one will come back for but the first's three registers and its return.
loop:   tsx                     ; 2
        txa                     ; 2
        clc                     ; 2
        adc     #6              ; 2
        tax                     ; 2
        txs                     ; 2
        sta     MMC3_IRQOFF     ; 4
        lda     #SEL_R2         ; 2
        sta     MMC3_SEL        ; 4
        ldx     _shown          ; 3
        lda     _nes_region     ; 3
        cmp     #1              ; 2
        bne     @ntsc           ; 3
        jmp     pal
@ntsc:  .assert >* = >(@ntsc - 2), error, "the loop: a branch across a page"
        ; NTSC, and a Dendy: a line is 113 2/3 cycles. Six lines, 18 times;
        ; then four.
        lda     #18             ; 2
        sta     groups          ; 3
        AHEAD                   ; 24
        delay   LEAD_NTSC
@six:   ROW     114, 114, 0
        ROW     113, 114, 0
        ROW     114, 113, 10
        dec     groups          ; 5
        beq     @last           ; 2
        jmp     @six            ; 3
@last:  .assert >* = >(@last - 3), error, "the loop: a branch across a page"
        nop                     ; (the branch taken was 3 where the other way is 5)
        ROW     114, 114, 0
        BLANK
        AHEAD
        delay   113 - 40
        BLANK
        jmp     loop_out

        ; PAL: a line is 106 9/16 cycles. Sixteen lines, seven times.
pal:    lda     #7
        sta     groups
        AHEAD
        delay   LEAD_PAL
@sixteen:
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     106, 107, 0
        ROW     107, 106, 0
        ROW     107, 106, 0
        ROW     107, 106, 0
        ROW     107, 107, 10
        dec     groups
        beq     @done
        jmp     @sixteen
@done:  jmp     loop_out

.segment "CODE"

; the loop's way out, and the missed interrupt's
loop_out:
        bit     PPUSTATUS       ; (the address's two writes are in step again)
        lda     _mmc3_sel       ; (the road's tiles stay as the last row has them: its line is still to show)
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
