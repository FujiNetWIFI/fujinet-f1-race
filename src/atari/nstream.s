;
; nstream.s -- FujiNet netstream on the Atari: the serial port as a raw link
; to the server's socket (stream mode, docs/PROTOCOL.md; nsnet.c above it).
;
; The serial engine is cut down from the FujiNet netstream handler
; (github.com/mozzwald/fujinet-atari-netstream, handler/mads), itself cut
; down from Altirra's replacement 850 firmware:
;
;   Altirra - Atari 800/800XL/5200 emulator
;   Replacement 850 Interface Firmware - R: Device Handler
;   Copyright (C) 2008-2017 Avery Lee
;
;   Copying and distribution of this file, with or without modification,
;   are permitted in any medium without royalty provided the copyright
;   notice and this notice are preserved.  This file is offered as-is,
;   without any warranty.
;
; While the stream is on, the motor line is asserted and POKEY's channels 3
; and 4 clock the serial port (so the sound keeps to voices 1 and 2,
; snd.s). ns_end drops the motor: FujiNet goes back to plain SIO (the
; disk, appkeys) and holds the socket's data until ns_begin.
;
; Receiving is the serial input IRQ into a 256-byte ring; ns_frame takes
; the bytes out as they come and decodes them as it goes (COBS,
; 0-terminated, a Fletcher-16 at the end), so a long frame's work is spread
; over the frames it took to arrive. Sending goes through a 64-byte ring
; and the output-ready IRQ; ns_send puts a whole frame there, or none of
; it.
;
; While the race's screen is on, the OS ROM is out (dsp.s) and the IRQ
; comes straight to irq_ram here: a byte in is 61 cycles.
;
        .export _ns_begin, _ns_end, _ns_reset, _ns_put, _ns_frame, _ns_send, _ns_tbuf, ns_busy
.if (.not .defined(__ATARI5200__)) .and (.not .defined(ATARI48))
        .export irq_ram
.endif
        .export _ns_on, _ns_audf3, _ns_skctl, _ns_err, _ns_taken, _ns_fbuf, _ns_budget
        .importzp ptr1

RTCLOK  = $14           ; the OS's jiffy clock (low byte)
VSERIN  = $020A         ; VSERIN, VSEROR, VSEROC
VIMIRQ  = $0216
POKMSK  = $10
SSKCTL  = $0232
PACTL   = $D302
AUDF1   = $D200
AUDF3   = $D204
AUDF4   = $D206
AUDCTL  = $D208
SKRES   = $D20A
SEROUT  = $D20D
SERIN   = $D20D
IRQEN   = $D20E
IRQST   = $D20E
SKCTL   = $D20F
SKSTAT  = $D20F

TXSIZE  = 64
TMAX    = 24            ; a frame we send, before its sum
FMAX    = 136           ; a frame, encoded (STREAM_MAX_FRAME 128 + COBS)

        .segment "PMGFREE"      ; cleared by gfx_init
fpad:     .res 2                ; (two nothings before it: the sum runs two bytes behind)
_ns_fbuf: .res FMAX             ; the frame coming in, decoded
_ns_tbuf: .res TMAX + 2         ; the frame going out: type, payload (ns_send adds its sum)

        .segment "BSS2"         ; cleared at start-up
_ns_on:   .res 1        ; 1 while the stream is on
_ns_audf3: .res 1       ; the baud rate (AUDF3; AUDF4 is 0)
_ns_skctl: .res 1       ; SKCTL's clock bits
_ns_err:  .res 1        ; sticky: $40 a framing error or an overrun, $20 sending stalled, $10 ring full
.ifdef LINK_STATS
_ns_framing: .res 1
_ns_overs: .res 1
        .export _ns_framing, _ns_overs
.endif
        .import _vbi_owed, _vbi_rest
_ns_taken: .res 1       ; bytes taken from the ring, mod 256 (SC_CREDIT)
_ns_hid:  .res 1        ; (the rigs': interrupts of the display's that an IRQ hid, and ran)
        .export _ns_hid
.ifdef __ATARI5200__
rxhead: .res 1          ; the IRQ writes here
.else
rxhead  = irq_put + 1   ; the IRQ writes here (it is the low byte of where: the ring begins a page)
.endif
_ns_budget: .res 1      ; ns_frame takes at most this many bytes a call
limit:  .res 1
rxtail: .res 1          ; ns_frame reads here
txhead: .res 1
txtail: .res 1
txn:    .res 1          ; bytes in the send ring
txidle: .res 1          ; bit 7: the output is idle
txt0:   .res 1          ; RTCLOK when ns_put found the send ring full
flen:   .res 1          ; bytes in _ns_fbuf
fover:  .res 1          ; the frame overflowed: skip to its 0
code:   .res 1          ; bytes still to come of this block of the frame
blk:    .res 1          ; ...and the block's first byte ($FF: a full one, no 0 after it)
begun:  .res 1          ; a block of this frame has come
irqx:   .res 1
tn:     .res 1
t1:     .res 1
t2:     .res 1
bs:     .res 1
be:     .res 1
vsave:  .res 6
txring: .res TXSIZE
s1:     .res 1
s2:     .res 1

        .segment "MIDBSS"
rxring: .res 256
        .assert <rxring = 0, error, "the ring must begin a page"

        .code

; void ns_reset(void): empty the rings (a new connection)
_ns_reset:
        lda     #0
        sta     rxhead
        sta     rxtail
        sta     txhead
        sta     txtail
        sta     txn
        sta     flen
        sta     fover
        sta     code
        sta     begun
        sta     s1
        sta     s2
        sta     fpad
        sta     fpad+1
        sta     _ns_taken
        sta     _ns_err
        lda     #255
        sta     _ns_budget
        rts

; void ns_begin(void): stream on -- POKEY, vectors, IRQs, motor
_ns_begin:
        lda     _ns_on
        bne     @x
        lda     #$80
        sta     txidle
        lda     txhead          ; what wasn't sent is dropped
        sta     txtail
        lda     #0
        sta     txn
        ldx     #8
@z:     sta     AUDF1,x         ; voices off, AUDCTL 0
        dex
        bpl     @z
        lda     _ns_audf3
        sta     AUDF3
        lda     #0
        sta     AUDF4
        lda     #$28            ; 1.79 MHz, 3+4 joined
        sta     AUDCTL
        sei
        lda     #1
        sta     _ns_on
        lda     #$34            ; motor on
        sta     PACTL
        ldx     #5
@v:     lda     VSERIN,x
        sta     vsave,x
        lda     vecs,x
        sta     VSERIN,x
        dex
        bpl     @v
        jsr     swapirq
        lda     SSKCTL
        and     #$0F
        ora     _ns_skctl
        sta     SSKCTL
        sta     SKCTL
        sta     SKRES
        lda     POKMSK
        ora     #$30            ; serial in, output ready
        sta     POKMSK
        sta     IRQEN
        cli
@x:     rts

; void ns_end(void): stream off, once the send ring is out
_ns_end:
        lda     _ns_on
        beq     @x
        ldx     #0
        ldy     #16
@w:     lda     txn             ; wait for the ring (bounded)
        bne     @d
        bit     txidle
        bmi     @off
@d:     dex
        bne     @w
        dey
        bne     @w
@off:   php
        sei
        lda     POKMSK
        and     #$C7
        sta     POKMSK
        sta     IRQEN
        ldx     #5
@r:     lda     vsave,x
        sta     VSERIN,x
        dex
        bpl     @r
        jsr     swapirq
        lda     #$3C            ; motor off
        sta     PACTL
        lda     #0
        sta     _ns_on
        plp
@x:     rts

; void __fastcall__ ns_put(uint8_t c): send a byte (waits while the ring is
; full). FujiNet clocks the bits out: should it stop (the stream gone at
; its end), the ring never empties, so after half a second the byte, and
; every one after it, is dropped and ns_err says so (nsnet.c drops the
; link); with the stream off, it is dropped at once.
_ns_put:
        ldx     _ns_on
        beq     @drop
        tax
        lda     #$20
        bit     _ns_err
        bne     @drop
        lda     RTCLOK
        sta     txt0
@full:  ldy     txn
        cpy     #TXSIZE
        bne     @room           ; the IRQ empties it
        lda     RTCLOK
        sec
        sbc     txt0
        cmp     #30
        bcc     @full
        lda     #$20
        ora     _ns_err
        sta     _ns_err
@drop:  rts
@room:  txa
        php
        sei
        bit     txidle
        bpl     @q
        sta     SEROUT          ; idle: straight out
        lsr     txidle
        plp
        rts
@q:     ldx     txhead
        sta     txring,x
        inx
        txa
        and     #TXSIZE-1
        sta     txhead
        inc     txn
        plp
        rts

; uint8_t ns_frame(void): take what bytes have come (ns_budget of them at
; most: the race's loop spreads a long frame's work over its own frames),
; up to a frame's end. 0: no whole frame yet; 255: a bad one (dropped);
; else the frame is in _ns_fbuf (type, payload) and this is its length,
; the sum left off.
;
; COBS: a block's first byte is one more than the bytes that follow it
; before the next 0 of the data (or its end); so the bytes are stored as
; they come, and a 0 between blocks (but not after a block of 254). The
; sum's two (ones' complement: mod 255) run two bytes behind, since the
; frame's last two bytes are the sum itself.
.macro  EMIT
        .local  over, done
        cpy     #FMAX
        bcs     over
        sta     _ns_fbuf,y
        iny
        lda     _ns_fbuf-3,y
        clc
        adc     s1
        adc     #0
        sta     s1
        clc
        adc     s2
        adc     #0
        sta     s2
        jmp     done
over:   lda     #1
        sta     fover
done:
.endmacro

_ns_frame:
        sec                     ; how far this time: what has come, or the budget's worth of it
        lda     rxhead
        sbc     rxtail
        cmp     _ns_budget
        bcc     :+
        lda     _ns_budget
:       clc
        adc     rxtail
        sta     limit
        ldx     rxtail
        ldy     flen
        jmp     nf_next
nf_none:  stx     rxtail
        sty     flen
        lda     #0
        tax
        rts
nf_next:  cpx     limit
        beq     nf_none
        lda     rxring,x
        bne     :+
        jmp     nf_end
:       inx
        inc     _ns_taken
        dec     code
        bmi     nf_code
        EMIT
        jmp     nf_next
nf_code:  sta     code            ; (the block's first byte: one more than its bytes)
        lda     begun
        beq     nf_first
        lda     blk
        cmp     #$FF
        beq     nf_first
        lda     #0
        EMIT
nf_first: lda     #1
        sta     begun
        lda     code
        sta     blk
        dec     code
        jmp     nf_next
nf_end:   inx
        stx     rxtail
        inc     _ns_taken
        lda     begun
        beq     nf_nothing        ; an empty frame: nothing
        lda     fover
        ora     code            ; (a block cut short)
        bne     nf_bad
        cpy     #3
        bcc     nf_bad
        lda     s1
        jsr     norm
        cmp     _ns_fbuf-2,y
        bne     nf_bad
        lda     s2
        jsr     norm
        cmp     _ns_fbuf-1,y
        bne     nf_bad
        dey
        dey
        tya
        pha
        jsr     nf_clear
        pla
        ldx     #0
        rts
nf_bad:   jsr     nf_clear
        lda     #255
        ldx     #0
        rts
nf_nothing: jsr   nf_clear
        ldx     rxtail
        ldy     #0
        jmp     nf_next
nf_clear: lda     #0
        sta     flen
        sta     fover
        sta     code
        sta     begun
        sta     s1
        sta     s2
        rts

; A is not 0 while a frame is on its way in: bytes in the ring, or some of
; one taken apart already. (run.s: its own sending waits.)
ns_busy:
        lda     rxhead
        eor     rxtail
        ora     flen
        ora     begun
        rts

; uint8_t __fastcall__ ns_send(uint8_t n): send the frame in _ns_tbuf (n
; bytes: type, payload): its sum, COBS, a 0. All of it goes into the ring
; at once, or (0) none: the ring has no room, or the stream is off.
_ns_send:
        sta     tn
        lda     _ns_on
        beq     @no
        lda     #$20
        bit     _ns_err
        bne     @no
        lda     #TXSIZE - 5     ; its bytes, the sum's two, COBS's one or two, the 0
        sec
        sbc     txn
        bcc     @no
        cmp     tn
        bcs     @go
@no:    lda     #0
        tax
        rts
@go:    ldx     #0
        stx     t1
        stx     t2
@s:     lda     _ns_tbuf,x
        clc
        adc     t1
        adc     #0
        sta     t1
        clc
        adc     t2
        adc     #0
        sta     t2
        inx
        cpx     tn
        bne     @s
        lda     t1
        jsr     norm
        sta     _ns_tbuf,x
        inx
        lda     t2
        jsr     norm
        sta     _ns_tbuf,x
        inx
        stx     tn
        ldx     #0
@blk:   stx     bs              ; a block: how far to the next 0, or the end
        ldy     #1
@scan:  cpx     tn
        beq     @put
        lda     _ns_tbuf,x
        beq     @put
        inx
        iny
        bne     @scan
@put:   stx     be
        tya
        jsr     ring
        ldy     bs
@d:     cpy     be
        beq     @dn
        lda     _ns_tbuf,y
        jsr     ring
        iny
        bne     @d
@dn:    ldx     be
        cpx     tn
        beq     @end            ; (it ended with the frame; else with a 0: on past it)
        inx
        bne     @blk
@end:   lda     #0
        jsr     ring
        php                     ; (IRQs are held off a byte at a time: a byte coming in must not wait long)
        sei
        bit     txidle          ; idle: the first byte straight out
        bpl     @x
        ldx     txtail
        lda     txring,x
        sta     SEROUT
        inx
        txa
        and     #TXSIZE-1
        sta     txtail
        dec     txn
        lsr     txidle
@x:     plp
        lda     #1
        ldx     #0
        rts

; A into the send ring (X is spent)
ring:   php
        sei
        ldx     txhead
        sta     txring,x
        inx
        txa
        and     #TXSIZE-1
        sta     txhead
        inc     txn
        plp
        rts

norm:   cmp     #255            ; 255 is 0 mod 255
        bne     @n
        lda     #0
@n:     rts

; ---- an interrupt of the display's that an IRQ hid -------------------------
; A 6502 that has begun an IRQ's entry four cycles before an NMI comes never
; takes the NMI (the Altirra Hardware Reference Manual: missed NMIs). With
; a byte from the link every half a millisecond and an interrupt of the
; display's on every few lines, a real machine would lose one every few
; seconds: a stub not run, and every colour under it a stretch late for a
; frame; or a vertical blank not counted.
;
; ANTIC knows it asked (NMIST), and every handler of ours answers it
; (NMIRES: the OS's for the blank, dsp.s's stubs for theirs). So an IRQ
; handler that finds NMIST set, twice running (an NMI that was only about
; to be taken has been by the second look, and answered), has hidden one:
; it runs it from here, as if it had been interrupted by it. The stub's
; WSYNC is still on the interrupt's own line: nothing shows.
.ifndef __ATARI5200__
        .import vbi
NMIST   = $D40F
NMIRES  = $D40F
VDSLST  = $0200
.macro  HIDDEN  dli, blank       ; (eight cycles when there is none)
        bit     NMIST
        bmi     dli
        bvs     blank
.endmacro
; ...and out of the way, what is done about one: dli, blank as above; go: on
; with the IRQ
.macro  HIDDEN_FAR dli, blank, go
dli:    bit     NMIST           ; an interrupt of the list's?
        bpl     go
        inc     _ns_hid
        lda     #>go            ; as if it had interrupted us there
        pha
        lda     #<go
        pha
        php
        jmp     (VDSLST)
blank:  bit     NMIST           ; the vertical blank?
        bvc     go
        inc     _ns_hid
        lda     #>go
        pha
        lda     #<go
        pha
        php
        pha                     ; (as the OS comes to the blank's code: A, X and Y pushed,
        txa                     ; ANTIC answered)
        pha
        tya
        pha
        sta     NMIRES
        jmp     vbi
.endmacro
.endif

; ---- the IRQs ------------------------------------------------------------
; The OS's IRQ handler pushed A and jumps here through VSERIN / VSEROR.

serin:  lda     SKSTAT          ; a framing error (bit 7 clear) or the serial
        eor     #$FF            ; input overrun (bit 5 clear; bit 6 is the
        and     #$A0            ; keyboard's): a byte is damaged or gone
        beq     @ok
        sta     SKRES
.ifdef LINK_STATS
        bpl     @ov             ; (counted: overruns, framing errors)
        inc     _ns_framing
        jmp     @co
@ov:    inc     _ns_overs
@co:
.endif
        lda     #$40
        ora     _ns_err
        sta     _ns_err
@ok:    txa
        pha
        ldx     rxhead
        lda     SERIN
        sta     rxring,x
        inx
        cpx     rxtail
        beq     @full           ; ring full: the byte is lost
        stx     rxhead
        bit     _vbi_owed
        bmi     owes
        pla
        tax
        pla
        rti
@full:  lda     #$10
        ora     _ns_err
        sta     _ns_err
        pla
        tax
        pla
        rti

serout: lda     txn
        beq     @idle
        dec     txn
        txa
        pha
        ldx     txtail
        lda     txring,x
        sta     SEROUT
        inx
        txa
        and     #TXSIZE-1
        sta     txtail
        bit     _vbi_owed
        bmi     owes
        pla
        tax
        pla
        rti
@idle:  lda     #$80
        sta     txidle
sercomp: bit    _vbi_owed
        bmi     @owe
        pla
        rti
@owe:   txa
        pha
; A VBI came while a handler ran, and left its longer half to it (dsp.s): the
; byte is safe by now, so IRQs may come again. The stack: X A P PCL PCH.
owes:   tya
        pha
        lda     #0
        sta     _vbi_owed
        cli
        jsr     _vbi_rest
        pla
        tay
        pla
        tax
        pla
        rti

; The Break key's IRQ is acknowledged here; the rest go on to the OS.
; IRQEN is rewritten first. On a POKEY that changes nothing, but atari800
; (cycle-exact builds, FujiNet Go's too) can raise an IRQ with no source: the
; OS acknowledges an IRQ by writing IRQEN with every other bit set, a timer
; IRQ scheduled in those few cycles fires after IRQEN is restored, and only an
; IRQEN write lowers the line, so the OS's handler finds nothing and the IRQ
; repeats forever once no serial byte comes to end it.
irq:    pha
.ifndef __ATARI5200__
        HIDDEN  irq_d, irq_v
irq_go: lda     #$20            ; (a byte in: the quick way, without the OS)
        bit     IRQST
        beq     in_fast
.endif
        lda     POKMSK
        sta     IRQEN
        bit     IRQST
        bpl     brkirq
        pla
        jmp     irq
irqnext = * - 2
brkirq: lda     POKMSK          ; not #$7F: that enables the timers too
        and     #$7F
        sta     IRQEN
        lda     POKMSK
        sta     IRQEN
        pla
        rti

.ifndef __ATARI5200__
; A byte in, the quick way (61 cycles from the IRQ to its end): acknowledged,
; into the ring through this store's own operand, which is the ring's head.
in_fast: lda    #$DF
        sta     IRQEN
        lda     POKMSK
        sta     IRQEN
        lda     SERIN
irq_put: sta    rxring          ; (rxhead is this store's low byte)
        inc     rxhead
        bit     _vbi_owed
        bmi     in_owe
        pla
        rti
in_owe: txa
        pha
        jmp     owes
        HIDDEN_FAR irq_d, irq_v, irq_go
.endif

.if (.not .defined(__ATARI5200__)) .and (.not .defined(ATARI48))
; The IRQ while the OS ROM is out (dsp.s: the 6502's vector is in the RAM
; under it): the serial port's byte in; its byte out; its last byte gone.
; Nothing else is enabled.
irq_ram:
        pha
        HIDDEN  ram_d, ram_v
ram_go: lda     #$20
        bit     IRQST
        beq     in_fast
        lda     #$10
        bit     IRQST
        bne     ir_done
        lda     #$EF
        sta     IRQEN
        lda     POKMSK
        sta     IRQEN
        jmp     serout
ir_done: lda    POKMSK
        and     #$08
        beq     ir_none
        bit     IRQST
        bne     ir_none
        lda     POKMSK
        and     #$F7
        sta     POKMSK
        sta     IRQEN
        jmp     sercomp
ir_none: lda    #0
        sta     IRQEN
        lda     POKMSK
        sta     IRQEN
        pla
        rti
        HIDDEN_FAR ram_d, ram_v, ram_go
.endif

swapirq: ldx     #1
@s:     lda     VIMIRQ,x
        pha
        lda     irqnext,x
        sta     VIMIRQ,x
        pla
        sta     irqnext,x
        dex
        bpl     @s
        rts

        .rodata
vecs:   .word   serin, serout, sercomp
