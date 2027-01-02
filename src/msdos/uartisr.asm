; uartisr.asm -- the serial port's interrupt, for the link's packets
; (src/msdos/fbport.c, fbnet.c). From M.U.L.E.'s src/msdos/uartisr.asm.
;
; FUJINET.SYS polls the UART inside each INT F5h call, so the game stops
; until the FujiNet's reply is in. Instead the game puts a request in
; _fb_tring and goes on; this handler sends it a byte at a time as the
; transmitter empties and keeps what comes back in _fb_rring, which the
; game reads on the frames after. The receiving ring is 256 bytes with a
; byte index (it wraps by itself), the sending one 64 (the index masked);
; the game owns _fb_thead and _fb_rtail,
; this handler _fb_ttail and _fb_rhead.
;
; An 8250 holds only one byte, and on a 4.77 MHz 8088 an interrupt a byte
; costs about 100 us: at 115200 bps a byte comes every 87 us, and 86Box
; hands its serial port a byte every bit time (104 us at "9600"). The
; timer's interrupt holds this one off as long again. So after a byte the
; handler waits for the next one itself (POLL_N looks at the line status,
; about 190 us on an 8088), and takes a whole reply in one interrupt.
; When the wait runs out (a slow line: 1.04 ms a byte at 9600) it stops
; waiting until the next request (_fb_poll, set by fb_sent): one wasted
; wait a reply. A whole reply so is up to 11 ms with the timer held off,
; of whose ticks (4 ms) only one is kept waiting: what the bytes took beyond
; a tick goes into _fb_late, and the timer's interrupt makes it up. _fb_ovr counts bytes the UART lost (tools/dossim).

.8086
                NAME    uartisr

DGROUP          GROUP   _BSS

_BSS            SEGMENT WORD PUBLIC 'BSS'
                PUBLIC  _fb_base, _fb_rhead, _fb_rtail, _fb_thead, _fb_ttail
                PUBLIC  _fb_lsr, _fb_rring, _fb_tring, _fb_poll, _fb_ovr, _fb_nrx
                PUBLIC  _fb_txpoll, _fb_late, _fb_btime
                EXTRN   _pit_tick:WORD
IFDEF STATS
                PUBLIC  _fb_isrt
ENDIF
_fb_base         DW      ?               ; the UART (0: none)
_fb_late         DW      ?               ; PIT counts of ticks lost in here
_fb_btime        DW      ?               ; PIT counts a byte takes on the line
_fb_nrx          DW      ?               ; bytes received (tools/dosrig)
IFDEF STATS
_fb_isrt         DD      ?               ; PIT ticks spent in here (tools/dosrig)
ENDIF
_fb_rhead        DB      ?
_fb_rtail        DB      ?
_fb_thead        DB      ?
_fb_ttail        DB      ?
_fb_lsr          DB      ?               ; line errors seen (ring full: 2)
_fb_poll         DB      ?               ; wait for the next byte after one
_fb_txpoll       DB      ?               ; send the next byte without an interrupt
_fb_ovr          DB      ?               ; bytes the UART lost
                DB      ?
_fb_rring        DB      256 DUP (?)
_fb_tring        DB      64 DUP (?)

POLL_N          EQU     20              ; looks at the line for the next byte

; The PCjr's keyboard (kb_nmi, at the end)
SIDE            EQU     16
side            DB      SIDE DUP (?)    ; bytes its handler took from the UART
side_n          DW      ?               ; ...how many, not yet in the ring
kb_lsr          DW      ?               ; the UART's line status (0: it is not ours just now)
                PUBLIC  _kb_q, _kb_head, _kb_tail
_kb_q           DB      8 DUP (?)       ; keys' codes the timer's interrupt is to pass on
_kb_head        DB      ?
_kb_tail        DB      ?
_BSS            ENDS

uartisr_TEXT    SEGMENT BYTE PUBLIC 'CODE'
                ASSUME  CS:uartisr_TEXT, DS:DGROUP
                PUBLIC  _fb_isr

_fb_isr          PROC    FAR
                push    ax
                push    bx
                push    cx
                push    dx
                push    ds
                push    bp
                mov     ax, DGROUP
                mov     ds, ax
                xor     bp, bp          ; bytes, in and out
IFDEF STATS
                xor     al, al          ; the PIT's count now (it counts down)
                out     43h, al
                in      al, 40h
                mov     ah, al
                in      al, 40h
                xchg    al, ah
                push    ax
ENDIF
                xor     bh, bh
isr_next:       cmp     side_n, 0       ; (the PCjr's keyboard's handler took some)
                jne     isr_side
isr_next2:      mov     dx, _fb_base
                add     dx, 2           ; IIR
                in      al, dx
                test    al, 1
                jnz     isr_done        ; nothing (more) pending
                and     al, 6
                cmp     al, 4
                je      isr_rx          ; data (or a 16550's timeout)
                cmp     al, 2
                je      isr_tx          ; the transmitter is empty
                cmp     al, 6
                je      isr_line
                add     dx, 4           ; modem status: MSR (base+6) clears it
                in      al, dx
                jmp     isr_next
isr_side:       call    merge
                jmp     isr_next2
isr_line:       add     dx, 3           ; LSR (base+5)
                in      al, dx
                or      _fb_lsr, al
                jmp     isr_next
isr_rx:         add     dx, 3           ; LSR (base+5)
                in      al, dx
                test    al, 1           ; (kb_nmi may have taken it since)
                jz      isr_next
isr_chk:        test    al, 2           ; overrun: one was lost before this
                jz      isr_rd
                inc     _fb_ovr
isr_rd:         sub     dx, 5           ; RBR
isr_in:         in      al, dx
                inc     _fb_nrx
                inc     bp
                mov     bl, _fb_rhead
                mov     _fb_rring[bx], al
                inc     bl
                cmp     bl, _fb_rtail
                je      isr_full
                mov     _fb_rhead, bl
isr_more:       cmp     _fb_poll, 0
                je      isr_next
                add     dx, 5           ; LSR: the next byte, a short while
                mov     cx, POLL_N
isr_poll:       in      al, dx
                test    al, 1
                jnz     isr_chk
                loop    isr_poll
isr_slow:       mov     _fb_poll, 0     ; a slow line: not again this reply
                jmp     isr_next
isr_full:       or      _fb_lsr, 2       ; (the byte is lost)
                jmp     isr_more
isr_done:
IFDEF STATS
                pop     bx
                xor     al, al
                out     43h, al
                in      al, 40h
                mov     ah, al
                in      al, 40h
                xchg    al, ah
                sub     bx, ax          ; ticks since the start
                jnc     isr_t
                add     bx, 19886       ; (the count wrapped)
isr_t:          add     WORD PTR _fb_isrt, bx
                adc     WORD PTR _fb_isrt + 2, 0
ENDIF
                cmp     bp, 32          ; (fewer are no tick at any speed that is waited for)
                jb      isr_eoi
                mov     ax, bp
                mul     _fb_btime
                sub     ax, _pit_tick
                jbe     isr_eoi
                add     _fb_late, ax
isr_eoi:        mov     al, 20h         ; EOI
                out     20h, al
isr_last:       cmp     side_n, 0       ; (from here on kb_nmi does it itself)
                je      isr_pop
                call    merge
isr_pop:        pop     bp
                pop     ds
                pop     dx
                pop     cx
                pop     bx
                pop     ax
                iret
isr_tx:         mov     dx, _fb_base
isr_tx2:        mov     bl, _fb_ttail
                cmp     bl, _fb_thead
                je      isr_txoff
                mov     al, _fb_tring[bx]
                inc     bl
                and     bl, 3Fh
                mov     _fb_ttail, bl
                out     dx, al          ; THR
                inc     bp
                ; a fast line: the next byte as soon as the transmitter
                ; takes it, not an interrupt a byte (_fb_txpoll goes off
                ; for good the first time it isn't that quick)
                cmp     _fb_txpoll, 0
                je      isr_next
                add     dx, 5           ; LSR
                mov     cx, POLL_N
isr_txw:        in      al, dx
                test    al, 20h
                jnz     isr_txgo
                loop    isr_txw
                mov     _fb_txpoll, 0
                jmp     isr_next
isr_txgo:       sub     dx, 5
                jmp     isr_tx2
isr_txoff:      mov     dx, _fb_base
                inc     dx              ; IER: the receiver only
                mov     al, 1
                out     dx, al
                jmp     isr_next
_fb_isr          ENDP

; what kb_nmi took goes into the ring, in its order
merge           PROC    NEAR
                push    si
                xor     si, si
                xor     bh, bh
mg_next:        mov     al, side[si]
                inc     si
                mov     bl, _fb_rhead
                mov     _fb_rring[bx], al
                inc     bl
                cmp     bl, _fb_rtail
                je      mg_full
                mov     _fb_rhead, bl
mg_on:          cmp     si, side_n
                jb      mg_next
                mov     side_n, 0
                pop     si
                ret
mg_full:        or      _fb_lsr, 2
                jmp     mg_on
merge           ENDP

; kb_nmi -- the PCjr's keyboard. Its codes come down a wire, each bit in two
; halves of 220 us, the first the bit and the second its opposite, and the
; BIOS's NMI handler looks at them one by one: 4 ms with interrupts off, in
; which a UART at 9600 bps loses four bytes, for each code of a held key. This
; one keeps the BIOS's times (timer 1, which counts two each 0.84 us) and
; gives the code to INT 48h as it does, but takes the UART's bytes while it
; waits for the next half. They go in the ring here; if it was our own
; handler above that was stopped, that puts them there itself (where it was
; about to read a byte we have taken, it starts again). And INT 48h puts
; interrupts on: a code that came while they were off waits for the timer's.
T_FIRST         EQU     220h            ; from the start bit's middle to just into the first half
T_HALF          EQU     20Eh

                PUBLIC  _kb_nmi
_kb_nmi         PROC    FAR
                push    si
                push    di
                push    bp
                push    ax
                push    bx
                push    cx
                push    dx
                push    ds
                push    es
                mov     ax, DGROUP
                mov     ds, ax
                mov     cx, 5           ; the start bit, high: three looks of five
                xor     ah, ah
kn_start:       in      al, 62h
                test    al, 40h
                jz      kn_low
                inc     ah
kn_low:         loop    kn_start
                cmp     ah, 3
                jb      kn_bad
                mov     cx, 50          ; ...and its middle, where it falls
kn_edge:        in      al, 62h
                test    al, 40h
                jz      kn_fell
                loop    kn_edge
kn_bad:         jmp     kn_out
kn_fell:        mov     al, 40h
                out     43h, al
                jmp     short $+2
                in      al, 41h
                mov     ah, al
                in      al, 41h
                xchg    ah, al
                mov     di, ax          ; DI when (it counts down)
                mov     cx, 4
kn_sure:        in      al, 62h
                test    al, 40h
                jnz     kn_bad
                loop    kn_sure
                mov     dx, _fb_base    ; the UART, while a request of ours is out
                or      dx, dx
                jz      kn_port
                inc     dx              ; (IER: 0 when it is FUJINET.SYS's)
                in      al, dx
                add     dx, 4
                test    al, 1
                jnz     kn_port
                xor     dx, dx
kn_port:        mov     kb_lsr, dx
                mov     si, 8
                mov     bp, T_FIRST
kn_bit:         call    half
                mov     bp, T_HALF
                shr     bh, 1
                or      bh, al          ; BH the code, its low bit first
                mov     bl, al
                call    half
                cmp     al, bl
                je      kn_bad          ; (two halves the same: noise)
                dec     si
                jnz     kn_bit
                call    half            ; the parity: only that it is a bit
                mov     bl, al
                call    half
                cmp     al, bl
                je      kn_bad
                mov     bp, sp          ; (nine words, then IP, CS, the flags)
                xor     ch, ch
                mov     cl, _kb_head
                test    byte ptr [bp + 23], 2
                jz      kn_keep         ; interrupts were off: they stay off, and the timer's
                cmp     cl, _kb_tail    ; passes it on (or after one that waits)
                jne     kn_keep
                call    kn_ring
                mov     al, bh
                sti
                int     48h
                cli
                mov     ax, DGROUP
                mov     ds, ax
                jmp     short kn_out
kn_keep:        mov     si, cx
                mov     _kb_q[si], bh
                inc     cl
                and     cl, 7
                mov     _kb_head, cl
kn_out:         mov     bp, sp
                call    kn_who
                je      kn_ours
                call    kn_ring
                jmp     short kn_end
kn_ours:        cmp     side_n, 0       ; our handler: has it looked at the UART and not read it?
                je      kn_end
                cmp     ax, OFFSET isr_rx
                jb      kn_end
                cmp     ax, OFFSET isr_in
                jbe     kn_again
                cmp     ax, OFFSET isr_more
                jb      kn_end
                cmp     ax, OFFSET isr_slow
                ja      kn_end
kn_again:       mov     word ptr [bp + 18], OFFSET isr_next
kn_end:         pop     es
                pop     ds
                pop     dx
                pop     cx
                pop     bx
                in      al, 0A0h        ; the latch: ready for the next
                pop     ax
                pop     bp
                pop     di
                pop     si
                iret
_kb_nmi         ENDP

; equal: our serial handler, at work. AX its IP
kn_who          PROC    NEAR
                mov     ax, cs
                cmp     [bp + 20], ax
                mov     ax, [bp + 18]
                jne     kw_x
                cmp     ax, OFFSET isr_last
                jb      kw_ours
                cmp     ax, OFFSET isr_tx
                jb      kw_x            ; (done, and told the 8259 so: not equal)
kw_ours:        cmp     ax, ax
kw_x:           ret
kn_who          ENDP

kn_ring         PROC    NEAR
                cmp     side_n, 0
                je      kr_x
                push    bx
                call    merge
                pop     bx
kr_x:           ret
kn_ring         ENDP

; a half: AL 80h if the line is high there. BP how long after DI, which
; moves on to it. Meanwhile, the UART.
half            PROC    NEAR
hf_wait:        mov     dx, kb_lsr
                or      dx, dx
                jz      hf_time
                in      al, dx
                test    al, 1
                jz      hf_time
                test    al, 2
                jz      hf_take
                inc     _fb_ovr
hf_take:        sub     dx, 5
                in      al, dx
                inc     _fb_nrx
                push    bx
                mov     bx, side_n
                cmp     bx, SIDE
                jae     hf_full
                mov     side[bx], al
                inc     side_n
hf_full:        pop     bx
hf_time:        mov     al, 40h
                out     43h, al
                jmp     short $+2
                in      al, 41h
                mov     ah, al
                in      al, 41h
                xchg    ah, al
                mov     cx, di
                sub     cx, ax
                cmp     cx, bp
                jb      hf_wait
                sub     di, bp          ; (from where it should have been)
                mov     cx, 3
                xor     ah, ah
hf_look:        in      al, 62h
                test    al, 40h
                jz      hf_low
                inc     ah
hf_low:         loop    hf_look
                xor     al, al
                cmp     ah, 2
                jb      hf_x
                mov     al, 80h
hf_x:           ret
half            ENDP

uartisr_TEXT    ENDS
                END
