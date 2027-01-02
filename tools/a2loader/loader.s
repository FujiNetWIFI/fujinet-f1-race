;
; loader.s -- F1.SYSTEM: ProDOS runs it at $2000; it loads the program for
; this machine and jumps to it. There is one so far: F1G, the Apple IIgs's
; (src/apple2gs). Another Apple II is told so. (From FujiNet Golf's, which
; has three; an Apple II's own will be picked here.)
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
        .setcpu "65816"         ; (only on a IIgs is any of that used)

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
IOBUF   = $2400                 ; (this loader is at $2000-$21FF)

        .segment "LOADER"

start:  jmp     fresh
again:  sec
        jsr     IDROUT
        bcc     :+
        ldx     #needs-msg
        jmp     say
:       jsr     MLI             ; open it (the prefix is the boot volume)
        .byte   OPEN
        .addr   p_open
        bne     no
        lda     p_open+5
        sta     p_read+1
        sta     p_close+1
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
say:    ldy     #0
:       lda     msg,x
        beq     :+
        ora     #$80
        sta     $0400,y
        inx
        iny
        bne     :-
:       sta     $C051
:       lda     KBD
        bpl     :-
        sta     KBDSTRB
        jsr     MLI
        .byte   QUIT
        .addr   p_quit
        brk

piece:  .word   0
at:     .byte   0
dest:   .res    3               ; (these two as the file has them)
count:  .word   0
head:   .res    HEADLEN
msg:    .byte   "CAN'T LOAD F1G", 0
needs:  .byte   "FUJINET F1 RACER NEEDS AN APPLE IIGS", 0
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
