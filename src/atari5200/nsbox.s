;
; nsbox.s -- the link to the server on the 5200: an N: TCP socket on the
; FujiNet cartridge, its mailbox driven by hand and never waited on (as
; FujiNet Golf's src/atari5200/nstrans.c, from FujiBarrage's, FujiBlast's,
; the 7800's and M.U.L.E.'s; in assembly here, for the race's loop: run.s
; calls ns_frame every frame). It has the Atari's link's names
; (src/atari/nstream.s): ns_frame, ns_send, ns_busy.
;
; The mailbox (fujinet-firmware pico/atari-5200/firmware/include/
; fuji_mailbox.h) is over the cart window, and the edge has no R/W:
; register n is set to v by a read of $B500 + n, then of $B600 + v; each
; read of $B700 + b adds b to the request (each parameter its size, then its
; value, low byte first; then the data). Those reads are one `lda base,y`
; each: never a (zp),Y, never an RMW. A sequence number different from the
; last one acknowledged launches it; when ACKSEQ ($B400) has caught up, the
; reply is in the 1K window at $B000, its length at $B404. ANTIC never
; reads there.
;
; A step (one a call of ns_frame, when no bytes wait to be taken apart) is
; one of: what was launched is looked at, and if it is done, taken; a WRITE
; of the frame queued (it goes first); else a STATUS, whose reply says how
; many bytes wait and whether the socket is up, and then a READ of exactly
; that many, 255 at most (never a blind read: a short read drops the bytes
; in older firmware). The bytes are taken apart where they lie, in the
; reply's window: nothing more is launched until they all are.
;
        .export _ns_frame, _ns_send, _ns_fbuf, _ns_tbuf, _ns_taken, _ns_budget, ns_busy
        .export _ns_on, _ns_lost, _ns_garbled, _ns_down, _ns_hold, _ns_reset, _ns_quiet, _ns_zero
        .export _box_reg, _box_tx, _fuji_a5200_config, _ns_idle
        .export st, olen, rlen, rpos, wtries, seq       ; (the rigs look at them)
        .import popa
        .importzp tmp1

REPLY   = $B000         ; the mailbox: the reply,
ACKSEQ  = $B400         ; the sequence number it answers,
ERR     = $B402         ; whether it went (0),
REPLYCMD = $B403        ; and how the device took it (ACK)
RXLEN   = $B404
ARMED   = $B41C
REGSEL  = $B500
REGDATA = $B600
TXDATA  = $B700
STUB    = $B5F0
R_DEVICE = $00
R_CMD   = $01
R_NPARAM = $02
R_DATA_RST = $05
R_SEQ   = $10
R_CONFIG = $14
CONFIG_MAGIC = $C5
DEV_NET = $71           ; N1:
C_STATUS = $53
C_READ  = $52
C_WRITE = $57
ACK     = $06
RTCLOK  = $02           ; the crt0's clock, its low byte
WAIT_MAX = 240          ; frames for a reply (four seconds)
WRITE_TRIES = 10
FMAX    = 136           ; a frame from the server, at most (its sum too)
TMAX    = 24            ; ...and one of ours
OMAX    = 96            ; frames of ours as they go (their sums, COBS's bytes, their 0s), waiting to be written

GTIA    = $C000
GRACTL  = $C01D
ANTIC   = $D400
DMACTL  = $D400
VCOUNT  = $D40B
NMIEN   = $D40E
NMIRES  = $D40F
POKEY   = $E800
IRQEN   = $E80E

        .bss
fpad:     .res 2                ; (two nothings before it: the sum runs two bytes behind)
_ns_fbuf: .res FMAX             ; the frame coming in, decoded
_ns_tbuf: .res TMAX + 2         ; the frame going out: type, payload (ns_send adds its sum)
obuf:     .res OMAX             ; ...and frames as they go, queued
_ns_on:   .res 1        ; 1 while the socket is open
_ns_lost: .res 1        ; a frame of ours could not be written
_ns_garbled: .res 1     ; a read failed: its bytes are gone
_ns_down: .res 1        ; statuses running that said the socket is shut
_ns_hold: .res 1        ; nothing new is launched (the mailbox is wanted for something else)
_ns_taken: .res 1       ; bytes taken apart, mod 256
_ns_budget: .res 1      ; ns_frame takes at most this many bytes a call
st:     .res 1          ; what is launched: 0 nothing, 1 a STATUS, 2 a READ, 3 a WRITE
seq:    .res 1
started: .res 1
polled: .res 1          ; the frame of the last STATUS
wtries: .res 1
olen:   .res 1          ; bytes in obuf, to write
wlen:   .res 1          ; ...and how many of them the WRITE that is launched has
rlen:   .res 1          ; bytes in the reply's window, of a READ
rpos:   .res 1          ; ...and how many of them are taken
limit:  .res 1
flen:   .res 1          ; bytes in _ns_fbuf
fover:  .res 1          ; the frame overflowed: skip to its 0
code:   .res 1          ; bytes still to come of this block of the frame
blk:    .res 1          ; ...and the block's first byte ($FF: a full one, no 0 after it)
begun:  .res 1          ; a block of this frame has come
s1:     .res 1
s2:     .res 1
tn:     .res 1
t1:     .res 1
t2:     .res 1
bs:     .res 1
be:     .res 1
cmd:    .res 1
pcount: .res 1          ; a request's count (its one parameter)
dlen:   .res 1

        .code

; void ns_reset(void): nothing launched, nothing come, nothing to go
_ns_reset:
        lda     #0
        sta     _ns_lost
        sta     _ns_garbled
        sta     _ns_down
        sta     _ns_hold
        sta     _ns_taken
        sta     st
        sta     olen
        sta     wlen
        sta     rlen
        sta     rpos
        sta     wtries
        sec
        lda     RTCLOK
        sbc     #1
        sta     polled
        jmp     nf_clear

; uint8_t ns_quiet(void): 1 when nothing is launched (ns_hold set, and
; ns_frame called until this says so, leaves the mailbox free)
_ns_quiet:
        ldx     #0
        lda     st
        beq     @yes
        txa
        rts
@yes:   lda     #1
        rts

; void ns_zero(void): a 0 to the server, which ends whatever came before:
; our first frame comes clean
_ns_zero:
        lda     #0
        sta     obuf
        lda     #1
        sta     olen
        rts

; ---- a frame from the server -------------------------------------------------
; uint8_t ns_frame(void): take what bytes have come (ns_budget of them at
; most: the race's loop spreads a long frame's work over its own frames),
; up to a frame's end. 0: no whole frame yet; 255: a bad one (dropped);
; else the frame is in _ns_fbuf (type, payload) and this is its length,
; the sum left off. (COBS and the sum: as src/atari/nstream.s.)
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
        lda     rpos
        cmp     rlen
        bcc     nf_take
        jsr     step            ; the mailbox: what is done is taken, the next thing launched
        lda     rpos
        cmp     rlen
        bcc     nf_take
        lda     #0
        tax
        rts
nf_take:
        sec                     ; how far this time: what there is, or the budget's worth of it
        lda     rlen
        sbc     rpos
        cmp     _ns_budget
        bcc     :+
        lda     _ns_budget
:       clc
        adc     rpos
        sta     limit
        ldx     rpos
        ldy     flen
        jmp     nf_next
nf_none:  stx     rpos
        sty     flen
        lda     #0
        tax
        rts
nf_next:  cpx     limit
        beq     nf_none
        lda     REPLY,x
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
        stx     rpos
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
        ldx     rpos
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

norm:   cmp     #255            ; 255 is 0 mod 255
        bne     @n
        lda     #0
@n:     rts

; A is not 0 while a frame is on its way in: bytes not yet taken apart, or
; some of a frame taken already. (run.s: its own sending waits.)
ns_busy:
        lda     rpos
        eor     rlen
        ora     flen
        ora     begun
        rts

; ---- a frame to the server ---------------------------------------------------
; uint8_t __fastcall__ ns_send(uint8_t n): send the frame in _ns_tbuf (n
; bytes: type, payload): its sum, COBS, a 0, queued for the next WRITE. 0:
; no room for it (what is queued has not gone), or the link is not there:
; nothing of it is sent.
_ns_send:
        sta     tn
        lda     _ns_on
        beq     @no
        lda     _ns_lost
        bne     @no
        clc                     ; room for it? (its bytes, the sum's two, COBS's one or two, the 0)
        lda     olen
        adc     tn
        cmp     #OMAX - 5 + 1
        bcc     @go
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
        jsr     out
        ldy     bs
@d:     cpy     be
        beq     @dn
        lda     _ns_tbuf,y
        jsr     out
        iny
        bne     @d
@dn:    ldx     be
        cpx     tn
        beq     @end            ; (it ended with the frame; else with a 0: on past it)
        inx
        bne     @blk
@end:   lda     #0
        jsr     out
        lda     #1
        ldx     #0
        rts

; A to the frame going out (X is spent)
out:    ldx     olen
        sta     obuf,x
        inc     olen
        rts

; ---- the mailbox ---------------------------------------------------------------
; void ns_idle(void): the mailbox's next step, if no bytes wait to be taken
; apart (net.c: what is queued goes while it waits for room)
_ns_idle:
        lda     rpos
        cmp     rlen
        bcc     idled
        jmp     step
idled:  rts

step:   lda     st
        bne     @going
        jmp     idle
@going: lda     ACKSEQ
        cmp     seq
        beq     @done
        sec                     ; not yet: for how long?
        lda     RTCLOK
        sbc     started
        cmp     #WAIT_MAX
        bcs     @bad
        rts
@bad:   jmp     @failed
@done:  lda     ERR
        bne     @bad
        lda     REPLYCMD
        cmp     #ACK
        bne     @bad
        ldx     st
        dex
        bne     @notst
        ; a STATUS: how many bytes wait, and whether the socket is up
        stx     st
        lda     REPLY+2
        beq     @shut
        stx     _ns_down
        beq     @up             ; (always)
@shut:  inc     _ns_down
        bne     @up
        dec     _ns_down        ; (it stays at 255)
@up:    lda     REPLY+1
        beq     @few
        lda     #255
        bne     @want           ; (always)
@few:   lda     REPLY
        beq     @x              ; none: the next status is the next frame's
@want:  sta     pcount
        lda     _ns_hold
        bne     @x
        lda     #0
        sta     dlen
        lda     #C_READ
        sec
        jsr     launch
        lda     #2
        sta     st
@x:     rts
@notst: dex
        bne     @wrote
        ; a READ: its bytes are in the window
        stx     st
        stx     rpos
        lda     RXLEN+1
        beq     @len
        lda     #255
        bne     @got            ; (always)
@len:   lda     RXLEN
@got:   sta     rlen
        rts
@wrote: lda     #0              ; a WRITE: its frames have gone; what was queued meanwhile moves down
        sta     st
        sta     wtries
        ldx     #0
        ldy     wlen
@mv:    cpy     olen
        beq     @mvd
        lda     obuf,y
        sta     obuf,x
        inx
        iny
        bne     @mv
@mvd:   stx     olen
        jmp     idle
@failed:
        ldx     st
        lda     #0
        sta     st
        cpx     #2
        bcc     @x2             ; a STATUS: the next frame's will do
        bne     @wfail
        lda     #1              ; a READ: its bytes are gone
        sta     _ns_garbled
@x2:    rts
@wfail: inc     wtries
        lda     wtries
        cmp     #WRITE_TRIES
        bcs     @gone
        jmp     idle            ; the same again
@gone:  lda     #1
        sta     _ns_lost
        lda     #0
        sta     olen
        rts

idle:   lda     _ns_on
        beq     @x
        lda     _ns_hold
        bne     @x
        lda     olen
        beq     @status
        sta     wlen
        sta     pcount
        sta     dlen
        lda     #C_WRITE
        sec
        jsr     launch
        lda     #3
        sta     st
@x:     rts
@status:
        lda     RTCLOK          ; once a frame at most
        cmp     polled
        beq     @x
        sta     polled
        lda     #0
        sta     dlen
        lda     #C_STATUS
        clc
        jsr     launch
        lda     #1
        sta     st
        rts

; A request: command A to N1:, with the count in pcount as its one
; parameter if the carry is set, then dlen bytes of obuf; and its launch.
launch: sta     cmd
        lda     REGSEL + R_DATA_RST
        lda     REGDATA
        lda     REGSEL + R_DEVICE
        lda     REGDATA + DEV_NET
        lda     REGSEL + R_CMD
        ldy     cmd
        lda     REGDATA,y
        lda     REGSEL + R_NPARAM
        lda     REGDATA
        bcc     @data
        lda     TXDATA + 2      ; a parameter of two bytes: the count, low first
        ldy     pcount
        lda     TXDATA,y
        lda     TXDATA
        lda     REGSEL + R_NPARAM
        lda     REGDATA + 1
@data:  ldx     #0
@d:     cpx     dlen
        beq     @go
        ldy     obuf,x
        lda     TXDATA,y
        inx
        bne     @d
@go:    ldy     ACKSEQ          ; the cart's sequence, not ours: a console Reset doesn't reset it
        iny
        bne     :+
        iny
:       sty     seq
        lda     REGSEL + R_SEQ
        lda     REGDATA,y
        lda     RTCLOK
        sta     started
        rts

; ---- C's names for these (src/platform-specific/nstrans.h) -------------------
        .export _nst_frame, _nst_send, _nst_lost, _nst_garbled
DOWN_AFTER = 60         ; statuses running that said the socket is shut

; uint8_t nst_frame(void): all that has come (only the race's loop rations it)
_nst_frame:
        lda     #255
        sta     _ns_budget
        jmp     _ns_frame

_nst_send = _ns_send

; uint8_t nst_lost(void): the link stopped taking bytes, or the socket is shut
_nst_lost:
        ldx     #0
        lda     _ns_on
        beq     @x
        lda     _ns_lost
        bne     @yes
        lda     _ns_down
        cmp     #DOWN_AFTER
        bcs     @yes
        txa
@x:     rts
@yes:   lda     #1
        rts

; uint8_t nst_garbled(void): bytes were lost (and it is forgotten)
_nst_garbled:
        ldx     #0
        lda     _ns_garbled
        stx     _ns_garbled
        rts

; ---- for C's own calls (nsbox.c: open, close, the appkeys) -------------------
; void __fastcall__ box_tx(uint8_t b): b to the request
_box_tx:
        tay
        lda     TXDATA,y
        rts

; void __fastcall__ box_reg(uint8_t reg, uint8_t val): the mailbox's register
_box_reg:
        sta     tmp1
        jsr     popa
        tax
        lda     REGSEL,x
        ldy     tmp1
        lda     REGDATA,y
        rts

; void fuji_a5200_config(void): back to the cartridge's CONFIG (it is asked
; to stage it; when it says it has, the machine is made as a power-on
; leaves it and the cartridge's stub is jumped to, whose JMP ($FFFC) is the
; last cartridge read before the BIOS's reset code: the read of its last
; byte swaps the images). It comes back only if the cartridge never said
; so. (fujinet-lib's bus/atari5200/fuji_atari5200_go.s.)
_fuji_a5200_config:
        lda     REGSEL + R_CONFIG
        ldy     #CONFIG_MAGIC
        lda     REGDATA,y
        ldx     #120
        lda     RTCLOK
        sta     tmp1
@wait:  lda     ARMED
        bne     @armed
        lda     RTCLOK
        cmp     tmp1
        beq     @wait
        sta     tmp1
        dex
        bne     @wait
        rts
@armed: sei
        lda     #0
        sta     NMIEN           ; first: a pending NMI would run through $0202
        sta     NMIRES
        sta     DMACTL          ; no display-list fetch may reach the new image
        sta     GRACTL
        sta     IRQEN
@vbl:   lda     VCOUNT          ; let the frame's DMA finish
        cmp     #124
        bcc     @vbl
        lda     #0
        tax
@chips: sta     POKEY,x
        sta     GTIA,x
        sta     ANTIC,x
        inx
        bne     @chips
@ramlo: .repeat 32, I           ; (two halves: one is past a branch's reach)
        sta     I * $100,x
        .endrepeat
        inx
        bne     @ramlo
@ramhi: .repeat 32, I
        sta     $2000 + I * $100,x
        .endrepeat
        inx
        bne     @ramhi
        clc                     ; the flags as the BIOS's own start leaves them
        jmp     STUB
