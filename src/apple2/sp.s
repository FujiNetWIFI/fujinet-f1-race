;
; sp.s -- fujinet-lib's way to the SmartPort, and its buffers, in its
; stead (the same names, so its own are not linked): the card's program is
; called with the machine's ROM where our language card's RAM is, and the
; payload is where the ROM's input buffer and ProDOS's loader were, which
; nobody has after the start.
;
        .export _sp_control, _sp_control_nw, _sp_status, _sp_status_nw
        .export sp_dispatch, _sp_dispatch_address
        .export _sp_count, _sp_cmdlist, _sp_dest, _sp_error, _sp_is_init, _sp_nw_unit, _sp_payload : abs
        .import popa

_sp_payload = $0200             ; 512 bytes, as the library has it

        .data
_sp_is_init: .byte 0
_sp_nw_unit: .byte 0
        .bss
_sp_dest:    .res 1
_sp_error:   .res 1
_sp_count:   .res 2
_sp_cmdlist: .res 10

        .code                   ; (under $C000: it changes what is over $D000)
_sp_control:
        ldy     #3
        ldx     #4
        bne     common
_sp_control_nw:
        ldx     #4
        bne     unit
_sp_status_nw:
        ldx     #0
unit:   pha
        lda     _sp_nw_unit
        sta     _sp_cmdlist+5
        pla
        ldy     #4
        bne     common
_sp_status:
        ldy     #3
        ldx     #0
common: sty     _sp_cmdlist
        sta     _sp_cmdlist+4
        jsr     popa            ; (X is kept)
        sta     _sp_cmdlist+1
        lda     #<_sp_payload
        sta     _sp_cmdlist+2
        lda     #>_sp_payload
        sta     _sp_cmdlist+3
sp_dispatch:
        stx     what
        bit     $C082
        jsr     $FFFF
_sp_dispatch_address = *-2
what:   .byte   0
        .addr   _sp_cmdlist
        sei
        cld
        bit     $C083
        bit     $C083
        sta     _sp_error
        stx     _sp_count
        sty     _sp_count+1
        ldx     #0
        lda     _sp_error
        rts
