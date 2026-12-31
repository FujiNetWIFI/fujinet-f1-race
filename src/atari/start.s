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
        beq     has_ram
        jmp     other           ; a 48K machine: the disk has a program for it
has_ram:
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

.ifndef ATARI48
; ---- a 48K machine ---------------------------------------------------------
; This program is the 64K XL/XE's. A 400 or 800 has its own on the same
; disk, F148.COM: the loader below is moved to page 5, out of the way of
; what it loads, and loads it as DOS would (a binary file: for each stretch
; its first and last address and its bytes; a stretch that sets INITAD is
; called as soon as it is in; at the end, RUNAD). It reads the disk by its
; sectors, as src/atari/ovl.s does.
        .import __CHAIN_LOAD__, __CHAIN_RUN__, __CHAIN_SIZE__
other:  ldx     #0
@c:     lda     __CHAIN_LOAD__,x
        sta     __CHAIN_RUN__,x
        lda     __CHAIN_LOAD__ + $100,x
        sta     __CHAIN_RUN__ + $100,x
        inx
        bne     @c
        .assert __CHAIN_SIZE__ <= $200, error, "the 48K program's loader is more than two pages"
        jmp     __CHAIN_RUN__

        .segment "CHAIN"
DDEVIC  = $0300
DUNIT   = $0301
DCOMND  = $0302
DSTATS  = $0303
DBUFLO  = $0304
DBUFHI  = $0305
DTIMLO  = $0306
DBYTLO  = $0308
DBYTHI  = $0309
DAUX1   = $030A
DAUX2   = $030B
SIOV    = $E459
RUNAD   = $02E0
INITAD  = $02E2
SBUF    = $0400         ; a sector (the cassette's buffer)
from    = $E0           ; (the floating point's: free while loading)
to      = $E2
at      = $E4           ; the next byte of the sector
used    = $E5           ; ...and how many of them are the file's
next    = $E6           ; the sector after it (0: none)
chain:  lda     #<361           ; the directory: the file's first sector
        sta     next
        lda     #>361
        sta     next+1
c_dir:   jsr     sector
        ldx     #0
c_ent:   lda     SBUF,x
        beq     nofile
        bmi     c_no            ; (deleted)
        stx     at
        ldy     #0
c_cmp:   lda     SBUF+5,x
        cmp     name,y
        bne     c_other
        inx
        iny
        cpy     #11
        bne     c_cmp
        ldx     at
        lda     SBUF+3,x
        sta     next
        lda     SBUF+4,x
        sta     next+1
        jmp     c_file
c_other: ldx     at
c_no:    txa
        clc
        adc     #16
        tax
        bpl     c_ent
        inc     next
        lda     next
        cmp     #<369
        bne     c_dir
nofile: jmp     nofile          ; (the disk is not the game's: nothing to be done)
c_file:  lda     #0
        sta     used            ; (no sector yet)
        sta     at
        sta     RUNAD
        sta     RUNAD+1
c_seg:   lda     #0
        sta     INITAD
        sta     INITAD+1
c_addr:  jsr     byte            ; a stretch: from, to ($FFFF before it is only a mark)
        bcs     c_run
        sta     from
        jsr     byte
        sta     from+1
        and     from
        cmp     #$FF
        beq     c_addr           ; (the mark: the address follows)
        jsr     byte
        sta     to
        jsr     byte
        sta     to+1
c_b:     jsr     byte
        ldy     #0
        sta     (from),y
        lda     from
        cmp     to
        bne     c_n
        lda     from+1
        cmp     to+1
        beq     c_in
c_n:     inc     from
        bne     c_b
        inc     from+1
        bne     c_b
c_in:    lda     INITAD          ; a stretch that is to be called at once
        ora     INITAD+1
        beq     c_seg
        jsr     c_init
        jmp     c_seg
c_init:  jmp     (INITAD)
c_run:   jmp     (RUNAD)

; A = the file's next byte; the carry set at its end
byte:   ldx     at
        cpx     used
        bne     @have
        lda     next            ; the next sector
        ora     next+1
        bne     @more
        sec
        rts
@more:  jsr     sector
        lda     SBUF+127
        and     #$7F
        sta     used
        lda     SBUF+125
        and     #$03
        sta     next+1
        lda     SBUF+126
        sta     next
        ldx     #0
        stx     at
        beq     byte            ; (always: an empty sector is passed over)
@have:  lda     SBUF,x
        inc     at
        clc
        rts

; SBUF = sector `next` of drive 1 (a disk that will not be read is tried again)
sector: lda     #$31
        sta     DDEVIC
        lda     #1
        sta     DUNIT
        lda     #'R'
        sta     DCOMND
        lda     #$40
        sta     DSTATS
        lda     #<SBUF
        sta     DBUFLO
        lda     #>SBUF
        sta     DBUFHI
        lda     #7
        sta     DTIMLO
        lda     #128
        sta     DBYTLO
        lda     #0
        sta     DBYTHI
        lda     next
        sta     DAUX1
        lda     next+1
        sta     DAUX2
        jsr     SIOV
        lda     DSTATS
        bmi     sector
        rts
name:   .byte   "F148    COM"
        .segment "FBSTART"
.endif

.ifdef ATARI48
msg:    .byte   "FUJINET F1 RACER NEEDS 48K, NO CARTRIDGE", $9B
.else
msg:    .byte   "FUJINET F1 RACER NEEDS A 64K XL OR XE, NO CARTRIDGE", $9B
.endif
msg_end:
