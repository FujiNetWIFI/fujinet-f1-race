;
; bank.s -- the 5200's banks (f1-a52.cfg): a read of $BFD0 + 4n picks bank
; n of the Super Cart, any read of $BFE0-$BFFF bank 3, and the console
; starts in bank 3. The core is the same in every bank; what is a bank's
; own is called through a wrapper (far.s, written by
; tools/atari5200/mkfar.py from far.txt), which picks the bank with far_go
; and puts the caller's back.
;
; The read that switches runs in RAM (far_sw, a part of DATA): the real
; cartridge has taken about a microsecond to switch (core1 redoes its page
; table) and serves nothing meanwhile, so a cartridge read in the next
; cycle or two gets a stale byte (an opcode fetched from ROM right after
; the switch read ran $FF). The RTS's own reads are RAM's, and the first
; cartridge read is six cycles on. No code in ROM reads $BFC0-$BFFF
; (tools/atari5200/mkrom.py checks it).
;
; ANTIC reads the cartridge too: the road's rows are strips in banks 3 and
; 1. While the race's screen is on, far_go therefore switches on the
; second line of a row (rows are two lines, and ANTIC reads a row's strip
; on its first): from 3 to 1 and back the strips are the same bytes, but
; in the microsecond of the switch there may be none. The rows' own bank
; (2) has no strips: it goes in and out with far_fast, by run.s, only
; between the road's bottom line and the sky.
;
; Interrupts never switch banks: all they run is the core's.
;
        .export far_go, far_fast, far_call, far_bank
        .exportzp far_a
        .import _dsp_mode

VCOUNT  = $D40B

        .segment "ZEROPAGE"
far_a:  .res 1          ; a far call's fastcall argument, then its result
far_x:  .res 1
far_p:  .res 2          ; a wrapper's three bytes

        .data
far_bank: .byte 3       ; the bank that is in (the console starts in 3)
far_sw: lda     $BFD0,y
        rts

        .code
; A wrapper (far.s) calls this, with after the call the bank and the
; function's address less one: the function is called with its bank in and
; A and X as they came, and the caller's bank is in again when it is back,
; with A and X as it left them.
far_call:
        sta     far_a
        pla                     ; where the wrapper's three bytes are (less one)
        sta     far_p
        pla
        sta     far_p+1
        lda     far_bank        ; the bank to come back to
        pha
        lda     #>(@back - 1)   ; the function comes back here
        pha
        lda     #<(@back - 1)
        pha
        ldy     #3              ; ...and is gone to by an RTS
        lda     (far_p),y
        pha
        dey
        lda     (far_p),y
        pha
        dey
        lda     (far_p),y
        jsr     far_go
        lda     far_a
        rts
@back:  sta     far_a
        pla
        jsr     far_go
        lda     far_a
        rts                     ; (to the wrapper's caller)

; bank A in, and noted (X kept)
far_go: cmp     far_bank
        beq     same            ; (it is in already)
        sta     far_bank
        asl
        asl
        tay
        lda     _dsp_mode
        bne     @race
        jmp     far_sw          ; a screen of words: ANTIC reads nothing of the cartridge's
@race:  stx     far_x
@again: ldx     VCOUNT          ; the beam at the start of a pair of lines: if they are a row of
@edge:  cpx     VCOUNT          ; the road's, the first of them
        beq     @edge
        lda     #20             ; a hundred cycles: over that line, some way into the next
        sec
@wait:  sbc     #1
        bne     @wait
        inx
        cpx     VCOUNT
        bne     @again          ; (an interrupt has taken longer: the next pair)
        ldx     far_x
        jmp     far_sw

; bank A in at once (X kept): only where ANTIC reads nothing of the
; cartridge's whatever the screen
far_fast:
        cmp     far_bank
        beq     same
        sta     far_bank
        asl
        asl
        tay
        jmp     far_sw
same:   rts
