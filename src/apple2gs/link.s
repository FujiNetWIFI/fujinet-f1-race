;
; link.s -- the link while it is open: what the FujiNet has for us asked for
; and taken, the server's frames found in it, ours framed and sent.
;
; A SmartPort call holds the machine until it is over, and the race with it,
; so there are as few as can be. The status (how much is waiting) is asked
; every POLL_EVERY sixtieths, and not for a while after a moment has come
; (the next is ten sixtieths behind it); then one read takes all there is.
; The bytes go into a ring; nst_frame takes them up to a frame's end, undoes
; the COBS and checks the Fletcher sum. Every byte taken from the ring is
; counted (nst_taken): the server sends no more than 192 that we have not
; said we took, so the ring can't overflow.
;
.ifdef APPLE2GS
        .setcpu "65816"
.endif
        .export _nst_poll, _nst_frame, _nst_send, _nst_reset
        .export _nst_buf, _nst_tbuf, _nst_taken, _nst_is_open, _nst_gone, _nst_garble
        .export _nst_calls
        .import _sp_status_nw, _sp_read_nw, _sp_write_nw, _sp_network, _sp_payload, _sp_count
        .import _frame_count, _frame_tick
        .import pusha
        .importzp tmp1, tmp2, tmp3

POLL_EVERY = 2
POLL_AFTER = 7          ; ...and after a moment
FMAX    = 136           ; a frame, at most

        .bss
_nst_is_open: .res 1
_nst_gone:    .res 1            ; the socket is closed
_nst_garble:  .res 1            ; a read failed
_nst_taken:   .res 1
_nst_calls:   .res 2            ; (the rigs': SmartPort calls made)
polled: .res 1                  ; when the status was last asked
wait:   .res 1                  ; sixtieths from then to the next
rhead:  .res 1
rtail:  .res 1
dlen:   .res 1                  ; the frame being taken apart: its bytes so far,
drem:   .res 1                  ; the block's left,
dzero:  .res 1                  ; a 0 is due before the next block,
dbad:   .res 1                  ; it is too long: wait for the next 0
_nst_buf:  .res FMAX
_nst_tbuf: .res 32
ring:   .res 256

        .segment "CODE"

; void nst_reset(void)
_nst_reset:
        ldx     #dbad - _nst_is_open
        lda     #0
:       sta     _nst_is_open,x
        dex
        bpl     :-
        rts

; void nst_poll(void): the ring filled, if it is time to ask
_nst_poll:
        lda     _nst_is_open
        beq     @x
        sec
        lda     _frame_count
        sbc     polled
        cmp     wait
        bcs     :+
@x:     rts
:       lda     _frame_count
        sta     polled
        lda     #POLL_EVERY
        sta     wait
        inc     _nst_calls
        bne     :+
        inc     _nst_calls+1
:       lda     _sp_network
        jsr     pusha
        lda     #'S'
        jsr     _sp_status_nw
        cmp     #0
        bne     @x
        lda     _sp_payload
        ora     _sp_payload+1
        bne     @some
        lda     _sp_payload+2   ; nothing, and no connection: it is over
        bne     @x
        inc     _nst_gone
        rts
@some:  clc                     ; the ring's room: 255 less what is in it
        lda     rhead
        sbc     rtail           ; (one less: n - 1)
        eor     #$FF            ; 255 - (n - 1) - 1 = 255 - n
        sec
        sbc     #1
        beq     @x
        ldx     _sp_payload+1
        bne     @part
        cmp     _sp_payload
        bcc     @part
        lda     _sp_payload
        bne     @read           ; (always)
@part:  ldx     #0              ; more than it holds: again at once
        stx     wait
@read:  sta     tmp3
        inc     _nst_calls
        bne     :+
        inc     _nst_calls+1
:       pha
        jsr     _frame_tick     ; (on a slow bus the two calls are more than a frame: no blank goes uncounted)
        lda     _sp_network
        jsr     pusha
        pla
        pha
        ldx     #0
        jsr     _sp_read_nw
        cmp     #0
        beq     :+
        pla
        inc     _nst_garble
        rts
:       pla
        sta     tmp3
        lda     _sp_count+1     ; only what it says it brought
        bne     @copy
        lda     _sp_count
        beq     @copy
        cmp     tmp3
        bcs     @copy
        sta     tmp3
@copy:  ldx     #0
        ldy     rhead
:       lda     _sp_payload,x
        sta     ring,y
        iny
        inx
        cpx     tmp3
        bne     :-
        sty     rhead
        jmp     _frame_tick

; uint8_t nst_frame(void): bytes up to a frame's end: 0 none yet, 255 a bad
; one, else its length. A code byte n says n-1 bytes follow, then a 0
; (unless n is $FF, or the frame ends).
_nst_frame:
        ldy     rtail
        ldx     dlen
@next:  cpy     rhead
        beq     @none
        inc     _nst_taken
        lda     ring,y
        beq     @end
        iny
        sta     tmp1
        cpx     #FMAX - 1
        bcs     @long
        lda     drem
        bne     @byte
        lda     dzero
        beq     :+
        lda     #0
        sta     _nst_buf,x
        inx
:       lda     #1
        sta     dzero
        dec     tmp1
        lda     tmp1
        sta     drem
        cmp     #$FE
        bne     @next
        lda     #0
        sta     dzero
        beq     @next           ; (always)
@byte:  lda     tmp1
        sta     _nst_buf,x
        inx
        dec     drem
        jmp     @next
@long:  lda     #1
        sta     dbad
        bne     @next           ; (always)
@none:  sty     rtail
        stx     dlen
        lda     #0
        tax
        rts
@end:   iny
        txa
        ora     drem
        ora     dbad
        beq     @next           ; (a 0 after a 0)
        sty     rtail
        stx     tmp3
        lda     drem
        ora     dbad
        sta     tmp1
        lda     #0
        sta     dlen
        sta     drem
        sta     dzero
        sta     dbad
        lda     tmp1
        bne     @bad
        cpx     #3
        bcc     @bad
        dex
        dex
        stx     tmp3
        jsr     sum
        lda     tmp1
        cmp     _nst_buf,y
        bne     @bad
        lda     tmp2
        cmp     _nst_buf+1,y
        bne     @bad
        lda     _nst_buf
        cmp     #'g'
        bne     :+
        lda     #POLL_AFTER     ; a moment: the next is not for a while
        sta     wait
:       lda     tmp3
        ldx     #0
        rts
@bad:   lda     #255
        ldx     #0
        rts

; the Fletcher sum (mod 255) of _nst_buf's tmp3 bytes: tmp1, tmp2; Y = tmp3
sum:    ldy     #0
        sty     tmp1
        sty     tmp2
:       clc
        lda     tmp1
        adc     _nst_buf,y
        adc     #0              ; (256 is 1, mod 255)
        cmp     #$FF
        bne     :+
        lda     #0
:       sta     tmp1
        clc
        adc     tmp2
        adc     #0
        cmp     #$FF
        bne     :+
        lda     #0
:       sta     tmp2
        iny
        cpy     tmp3
        bne     :---
        rts

; uint8_t nst_send(uint8_t n): the frame in nst_tbuf, its n bytes of type
; and payload, with its sum and in its COBS, in one write (n 0: a 0 alone)
_nst_send:
        tax
        lda     _nst_is_open
        bne     :+
        jmp     @no
:
        cpx     #0
        bne     :+
        stx     _sp_payload
        inx
        bne     @write          ; (always)
:       stx     tmp3
        ldx     #0
        stx     tmp1
        stx     tmp2
:       clc
        lda     tmp1
        adc     _nst_tbuf,x
        adc     #0
        cmp     #$FF
        bne     :+
        lda     #0
:       sta     tmp1
        clc
        adc     tmp2
        adc     #0
        cmp     #$FF
        bne     :+
        lda     #0
:       sta     tmp2
        inx
        cpx     tmp3
        bne     :---
        lda     tmp1
        sta     _nst_tbuf,x
        lda     tmp2
        sta     _nst_tbuf+1,x
        inx
        inx
        stx     tmp3
        ldx     #0              ; X: the next byte; Y: where its code byte is to be
        ldy     #0
@block: sty     tmp2
        lda     #1
        sta     tmp1
@put:   cpx     tmp3
        beq     @last
        lda     _nst_tbuf,x
        inx
        iny
        cmp     #0
        beq     @zero
        sta     _sp_payload,y
        inc     tmp1
        bne     @put            ; (always)
@zero:  jsr     code
        jmp     @block
@last:  iny
        jsr     code
        lda     #0
        sta     _sp_payload,y
        iny
        tya
        tax
@write: inc     _nst_calls
        bne     :+
        inc     _nst_calls+1
:       txa
        pha
        lda     _sp_network
        jsr     pusha
        pla
        ldx     #0
        jsr     _sp_write_nw
        cmp     #0
        beq     :+
        inc     _nst_gone
:       lda     #1
@no:    ldx     #0
        rts
code:   tya
        pha
        ldy     tmp2
        lda     tmp1
        sta     _sp_payload,y
        pla
        tay
        rts
