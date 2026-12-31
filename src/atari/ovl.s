;
; ovl.s -- (the 48K build) what is in the stretch of memory at OVL: the
; lobby's screens (MENU.OVL) while no room is, the road's first strips
; (RACE.OVL) while one is. Each is a file on the disk the game came from,
; read by its sectors: DOS 2's directory (sectors 361 to 368, sixteen bytes
; a file: its flags, its length, its first sector, its name) and each
; sector's last three bytes (the next sector's number, ten bits of it, and
; how many of the sector's bytes are the file's).
;
; The stream is off when this is called (no room is open): it is plain SIO.
;
        .export _ovl_load
        .importzp ptr1, ptr2, tmp1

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
BUF     = $0400         ; a sector (the cassette's buffer: nothing else uses it)
OVL     = $8000
DIR     = 361

        .bss
sector: .res 2

        .code

; uint8_t __fastcall__ ovl_load(const char *name): the file of that name
; (eleven letters: eight and three, padded with spaces) to OVL. 0: it is
; not on the disk, or the disk cannot be read.
_ovl_load:
        sta     ptr1
        stx     ptr1+1
        lda     #<DIR
        sta     sector
        lda     #>DIR
        sta     sector+1
@dir:   jsr     read
        bcs     @fail
        ldx     #0
@ent:   lda     BUF,x
        beq     @fail           ; the directory's end
        and     #$C0
        cmp     #$40            ; (in use, and not deleted)
        bne     @next
        stx     tmp1
        ldy     #0
@cmp:   lda     BUF+5,x
        cmp     (ptr1),y
        bne     @other
        inx
        iny
        cpy     #11
        bne     @cmp
        ldx     tmp1
        lda     BUF+3,x
        sta     sector
        lda     BUF+4,x
        sta     sector+1
        jmp     @file
@other: ldx     tmp1
@next:  txa
        clc
        adc     #16
        tax
        bpl     @ent
        inc     sector
        lda     sector
        cmp     #<(DIR + 8)
        bne     @dir
@fail:  lda     #0
        tax
        rts
@file:  lda     #<OVL
        sta     ptr2
        lda     #>OVL
        sta     ptr2+1
@sect:  jsr     read
        bcs     @fail
        lda     BUF+127         ; how many of its bytes
        and     #$7F
        beq     @link
        sta     tmp1
        ldy     #0
@copy:  lda     BUF,y
        sta     (ptr2),y
        iny
        cpy     tmp1
        bne     @copy
        tya
        clc
        adc     ptr2
        sta     ptr2
        bcc     @link
        inc     ptr2+1
@link:  lda     BUF+125         ; the next sector (0: that was the last)
        and     #$03
        sta     sector+1
        lda     BUF+126
        sta     sector
        ora     sector+1
        bne     @sect
        lda     #1
        ldx     #0
        rts

; BUF = sector `sector` of drive 1. The carry is set if it would not come.
read:   lda     #$31
        sta     DDEVIC
        lda     #1
        sta     DUNIT
        lda     #'R'
        sta     DCOMND
        lda     #$40
        sta     DSTATS
        lda     #<BUF
        sta     DBUFLO
        lda     #>BUF
        sta     DBUFHI
        lda     #7
        sta     DTIMLO
        lda     #128
        sta     DBYTLO
        lda     #0
        sta     DBYTHI
        lda     sector
        sta     DAUX1
        lda     sector+1
        sta     DAUX2
        jsr     SIOV
        lda     DSTATS
        asl     a               ; (128 and over: an error)
        rts
