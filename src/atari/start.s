;
; start.s -- the load chunk that runs before the program is loaded
; (f1.cfg: INITAD). It switches BASIC off, makes sure this is a machine
; with RAM under its OS ROM (a 64K XL or XE) and RAM up to $BFFF (no
; cartridge), blanks the screen while the rest loads, and puts MEMTOP under
; the graphics so cc65's C stack starts there. Then, as each of the road's
; two chunks of strips comes in at $4000, it moves it up under the ROM.
; (From M.U.L.E.'s src/atari/start.s.)
;
.ifdef ATARI48
        .export fb_start
        .import __GFX_START__
.else
        .export fb_start, fb_up0, fb_up1
        .import __GFX_START__, __OSSPR_SIZE__
.endif

        .include "tables.inc"

PORTB   = $D301
NMIEN   = $D40E
RAMTOP  = $6A
BASICF  = $03F8
MEMTOP  = $02E5
SDMCTL  = $022F
CIOV    = $E456
STAGE   = $4000
src     = $E0           ; (the floating point's: free while loading)
dst     = $E2
left    = $E4

        .segment "FBSTART"

fb_start:
        lda     PORTB           ; BASIC off (bit 1 set). On an 800 port B
        ora     #$02            ; is the joysticks' and ignores it
        sta     PORTB
        lda     #1
        sta     BASICF          ; ... and off after RESET too
        lda     #$C0
        sta     RAMTOP
        ldx     #$55            ; is $A000-$BFFF RAM?
        stx     $BFFF
        cpx     $BFFF
        bne     no_ram
        ldx     #$AA
        stx     $A000
        cpx     $A000
        bne     no_ram
.ifndef ATARI48
        jsr     rom_off         ; and is there RAM under the OS?
        lda     $C000
        eor     #$FF
        sta     $C000
        cmp     $C000
        php
        eor     #$FF
        sta     $C000
        jsr     rom_on
        plp
        bne     no_ram
.endif
        lda     #0
        sta     SDMCTL
        lda     #<(__GFX_START__ - 1)
        sta     MEMTOP
        lda     #>(__GFX_START__ - 1)
        sta     MEMTOP+1
        rts

no_ram: ldx     #0              ; IOCB 0 (E:): PUT RECORD
        lda     #$09
        sta     $0342
        lda     #<msg
        sta     $0344
        lda     #>msg
        sta     $0345
        lda     #<(msg_end - msg)
        sta     $0348
        lda     #0
        sta     $0349
        jsr     CIOV
hang:   jmp     hang

.ifndef ATARI48
; no interrupt may come while the ROM is out: its vectors are in it
rom_off: sei
        lda     #0
        sta     NMIEN
        lda     PORTB
        and     #$FE
        sta     PORTB
        rts

rom_on: lda     PORTB
        ora     #$01
        sta     PORTB
        lda     #$40
        sta     NMIEN
        cli
        rts

fb_up0: lda     #>ROWS0_AT
        ldx     #<ROWS0_LEN
        ldy     #>ROWS0_LEN
        bne     up              ; (always: the chunk is more than a page)
UP1     = $2420 + __OSSPR_SIZE__        ; (the strips, then the players' tables: blobs.s, f1.cfg)
fb_up1: lda     #>ROWS1_AT
        ldx     #<UP1
        ldy     #>UP1
        .assert <ROWS0_AT = 0 && <ROWS1_AT = 0, error, "the strips' chunks must begin a page"
        .assert >ROWS0_LEN > 0, error, "a branch counts on the chunk being more than a page"
; (A the page it goes to, Y X its length)
up:     sta     dst+1
        stx     left
        sty     left+1
        lda     #0
        sta     src
        sta     dst
        lda     #>STAGE
        sta     src+1
        jsr     rom_off
        ldy     #0
@c:     lda     left
        ora     left+1
        beq     @done
        lda     (src),y
        sta     (dst),y
        iny
        bne     @n
        inc     src+1
        inc     dst+1
@n:     lda     left
        bne     @l
        dec     left+1
@l:     dec     left
        jmp     @c
@done:  jmp     rom_on

.endif

.ifdef ATARI48
msg:    .byte   "FUJINET F1 RACER NEEDS 48K, NO CARTRIDGE", $9B
.else
msg:    .byte   "FUJINET F1 RACER NEEDS A 64K XL OR XE, NO CARTRIDGE", $9B
.endif
msg_end:
