;
; loader.s -- F1.SYSTEM: ProDOS runs it at $2000; it loads the program for
; this machine and jumps to it: F1G on an Apple IIgs (src/apple2gs); F1D, in
; double hi-res, on a //e of 128K or a //c, unless H is pressed for the
; faster hi-res; F1H, in that, on any other (src/apple2). (From FujiNet
; Golf's.)
;
; The program is beside it, wherever that is: ProDOS leaves the path it was
; started by at $0280, and that less the name is the prefix. (Booted, the
; prefix is the disk already; from GS/OS's Finder or a folder it need not
; be.)
;
; F1G is the memory it runs in: how many pieces it has that are not bank
; 0's, and where each goes (three bytes) and how long it is (two); those
; pieces; then bank 0's $0803-$1FFF, and $4000 up to its end
; (src/apple2gs/f1.cfg). This loader and its I/O buffer are
; where that leaves a hole. A program may run to $BE00 (the C stack is
; above).
;
; F1H and F1D are as server/cmd/a2pack makes them: how many pieces there are
; for memory the rest does not go in, and a page and a count of pages for
; each (sixteen bytes); those, F1D's for the auxiliary memory; $6000-$B7FF;
; the language card's other 4K, and the card's 12K. Those last are where
; ProDOS is, so they wait in the picture's pages until the file is closed;
; then ProDOS is no more.
;
        .setcpu "65816"         ; (only on a IIgs is any of that used)
ROMID   := $FBB3                ; $06: a //e or a //c
ROMID2  := $FBC0                ; $00: a //c
MACHID  := $BF98                ; bits 4 and 5: 128K
WMAIN   := $C004
WAUX    := $C005
CARD1   = $0800                 ; the card's pieces wait here
CARD2   = $2C00
PROG    = $6000
PROGLEN = $5800

MLI     := $BF00
KBD     := $C000
KBDSTRB := $C010
IDROUT  := $FE1F                ; the ROM: called with the carry set, clear is a IIgs
PATH    := $0280                ; a length, then the name
PREFIX  = $C6
OPEN    = $C8
READ    = $CA
CLOSE   = $CC
QUIT    = $65
LOW     = $0803
HIGH    = $4000
TOP     = $BE00
HEADLEN = 21                    ; four pieces
CHUNK   = $6000
WAS35   = $0300
IOBUF   = $2800                 ; (this loader is at $2000-$27FF)

        .segment "LOADER"

start:  jmp     fresh
again:  sec
        jsr     IDROUT
        bcc     :+
        jmp     older
:       jsr     open
        bcs     bad1
        lda     $C035           ; nothing written to bank 0 is to be copied to bank $E0 from here on:
        sta     WAS35           ; (what it was: src/apple2gs/low.s puts it back)
        ora     #$3F            ; there are pictures where the old hi-res pages are
        sta     $C035
        jsr     pieces
        bcs     no
        lda     #<LOW           ; $0803-$1FFF
        ldx     #>LOW
        jsr     to
        lda     #<($2000 - LOW)
        ldx     #>($2000 - LOW)
        jsr     get
        bcs     no
        lda     #<HIGH          ; $4000 up (the file ends where it ends)
        ldx     #>HIGH
        jsr     to
        lda     #<(TOP - HIGH)
        ldx     #>(TOP - HIGH)
        jsr     get
        bcs     no
        jsr     MLI
        .byte   CLOSE
        .addr   p_close
        jmp     LOW
bad1:   jmp     bad
no:     lda     WAS35           ; (the text page shows what is written to it again)
        sta     $C035
        jmp     bad

; started by ProDOS: the prefix, if the path has one (not a bare name)
fresh:  ldx     PATH
@look:  beq     @go
        lda     PATH,x
        and     #$7F
        cmp     #'/'
        beq     @set
        dex
        jmp     @look
@set:   stx     PATH
        jsr     MLI
        .byte   PREFIX
        .addr   p_pref
@go:    jmp     again

; the program opened (the prefix is the boot volume); the carry: it can't be
open:   jsr     MLI
        .byte   OPEN
        .addr   p_open
        sec
        bne     :+
        lda     p_open+5
        sta     p_read+1
        sta     p_close+1
        clc
:       rts

; ---- an Apple II that is no IIgs ----
older:  ldx     #119            ; (the holes in the screen are the cards')
        lda     #$A0
:       .repeat 8, I
        sta     $0400 + I * 128,x
        .endrepeat
        dex
        bpl     :-
        lda     ROMID           ; which
        cmp     #$06
        bne     @hires
        inc     mach
        lda     ROMID2
        bne     :+
        inc     mach
:       lda     MACHID
        and     #$30
        cmp     #$30
        bne     @hires
        ldx     #ask-msg        ; two seconds to say so
        jsr     show
        lda     #6
        sta     piece
        ldx     #0
        ldy     #0
@wait:  lda     KBD
        bmi     @key
        dey
        bne     @wait
        dex
        bne     @wait
        dec     piece
        bne     @wait
        beq     @double         ; (always)
@key:   sta     KBDSTRB
        and     #$5F
        cmp     #'H'
        beq     @hires
@double: lda    #'D'
        ldx     #$20            ; (bne: to auxiliary memory)
        bne     @have           ; (always)
@hires: lda     #'H'
        ldx     #0
@have:  sta     name+3
        sta     msg+13
        stx     toaux
        ldx     #wait-msg
        jsr     show
        jsr     open
        bcs     @no
        lda     #<head
        ldx     #>head
        jsr     to
        lda     #16
        ldx     #0
        jsr     get
        bcs     @no
@piece: dec     head            ; the pieces: one by way of CARD2
        bmi     @rest
        lda     #<CARD2
        ldx     #>CARD2
        jsr     to
        ldy     at
        lda     head+1,y
        sta     @to+2
        lda     head+2,y
        sta     count+1
        iny
        iny
        sty     at
        tax
        lda     #0
        jsr     get
        bcs     @no
        lda     #>CARD2
        sta     @from+2
@page:  ldy     #0
        lda     toaux           ; (only while the page is copied: what is changed here is in main memory)
        beq     @from
        sta     WAUX
@from:  lda     CARD2,y
@to:    sta     $0800,y
        iny
        bne     @from
        sta     WMAIN
        inc     @from+2
        inc     @to+2
        dec     count+1
        bne     @page
        jmp     @piece
@no:    jmp     bad
@rest:  lda     #<PROG
        ldx     #>PROG
        jsr     to
        lda     #<PROGLEN
        ldx     #>PROGLEN
        jsr     get
        bcs     @no
        lda     #<CARD1
        ldx     #>CARD1
        jsr     to
        lda     #0
        ldx     #$10
        jsr     get
        bcs     @no
        lda     #<CARD2
        ldx     #>CARD2
        jsr     to
        lda     #0
        ldx     #$30
        jsr     get
        bcs     @no
        jsr     MLI
        .byte   CLOSE
        .addr   p_close
        sei
        bit     $C08B           ; the card's other 4K
        bit     $C08B
        ldx     #>CARD1
        lda     #$10
        jsr     @card
        bit     $C083           ; the card
        bit     $C083
        ldx     #>CARD2
        lda     #$30
        jsr     @card
        lda     mach
        jmp     PROG
@card:  sta     count+1
        stx     @f+2
        lda     #$D0
        sta     @t+2
        ldy     #0
@f:     lda     CARD1,y
@t:     sta     $D000,y
        iny
        bne     @f
        inc     @f+2
        inc     @t+2
        dec     count+1
        bne     @f
        rts

; the next A, X bytes of the file to where `to` said; the carry: it can't
get:    sta     p_read+4
        stx     p_read+5
        jsr     MLI
        .byte   READ
        .addr   p_read
        clc
        beq     :+
        cmp     #$4C            ; (end of file: fine)
        clc
        beq     :+
        sec
:       rts
to:     sta     p_read+2
        stx     p_read+3
        rts

; the pieces of the other banks, by way of $4000, CHUNK bytes at a time
pieces: lda     #<head
        ldx     #>head
        jsr     to
        lda     #HEADLEN
        ldx     #0
        jsr     get
        bcs     @no
        lda     #0
        sta     at
@each:  ldy     at              ; the next one: where, how long
        ldx     #0
:       lda     head+1,y
        sta     dest,x
        iny
        inx
        cpx     #5
        bne     :-
        sty     at
        jmp     @more
@no:    rts
@more:  lda     #<HIGH
        ldx     #>HIGH
        jsr     to
        lda     count+1         ; what is left, CHUNK at the most
        cmp     #>CHUNK
        ldx     count
        bcc     @less
        ldx     #0
        lda     #>CHUNK
@less:  stx     piece
        sta     piece+1
        ora     piece
        bne     :+
        jmp     @done
:       lda     piece
        ldx     piece+1
        jsr     get
        bcs     @out
        php
        sei
        bit     $C083           ; the language card's RAM, to be written (bank 1 has one too)
        bit     $C083
        lda     dest+2
        cmp     #$41            ; (its other 4K)
        bne     :+
        lda     #$01
        bit     $C08B
        bit     $C08B
:       sta     @to+1
        clc
        xce
        rep     #$30
        .a16
        .i16
        lda     count
        sec
        sbc     piece
        sta     count
        lda     piece
        dec
        ldx     #HIGH
        ldy     dest
        phb
@to:    .byte   $54, $01, $00   ; mvn: bank 0 to the piece's
        plb
        sty     dest
        sep     #$30
        .a8
        .i8
        sec
        xce
        bit     $C082           ; the ROM again
        plp
        jmp     @more
@done:  dec     head
        beq     :+
        jmp     @each
:       clc
@out:   rts

bad:    ldx     #0              ; say so, wait for a key, back to ProDOS
        jsr     show
:       lda     KBD
        bpl     :-
        sta     KBDSTRB
        jsr     MLI
        .byte   QUIT
        .addr   p_quit
        brk

show:   ldy     #0              ; words, on the first line
:       lda     msg,x
        beq     :+
        ora     #$80
        sta     $0400,y
        inx
        iny
        bne     :-
:       sta     $C051
        rts

mach:   .byte   0
toaux:  .byte   0
piece:  .word   0
at:     .byte   0
dest:   .res    3               ; (these two as the file has them)
count:  .word   0
head:   .res    HEADLEN
msg:    .byte   "CAN'T LOAD F1G", 0
ask:    .byte   "PRESS H FOR HI-RES: FASTER, LESS COLOR", 0
wait:   .byte   "LOADING FUJINET F1 RACER               ", 0
name:   .byte   3, "F1G"
p_pref: .byte   1
        .addr   PATH
p_open: .byte   3
        .addr   name, IOBUF
        .byte   0
p_read: .byte   4, 0
        .addr   0
        .word   0, 0
p_close: .byte  1, 0
p_quit: .byte   4, 0
        .word   0
        .byte   0
        .word   0
