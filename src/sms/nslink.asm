;
; nslink.asm -- the link's steps that a race's frame runs (nsbox.c has what
; is waited for: the socket opened and shut, the appkeys; and says what the
; mailbox is).
;
; A step (one a call of ns_frame, when no bytes wait to be taken apart) is
; one of: what was launched is looked at, and if it is done, taken; a WRITE
; of the frames queued (it goes first); else a STATUS, whose reply says how
; many bytes wait and whether the socket is up, and then a READ of exactly
; that many, 255 at most. The bytes are taken apart where they lie, in the
; reply's window: nothing more is launched until they all are.
;
        PUBLIC  _ns_fbuf, _ns_tbuf, _ns_taken, _ns_budget, _ns_on, _ns_hold, _ns_lost, _ns_down, _ns_garbled
        PUBLIC  _ns_reset, _ns_quiet, _ns_idle, _ns_zero, _ns_send, _ns_frame
        EXTERN  _frame_count

        defc    MB_REPLY = $B000
        defc    MB_ACKSEQ = $B400
        defc    MB_ERR = $B402
        defc    MB_REPLYCMD = $B403
        defc    MB_RXLEN = $B404
        defc    MB_REG = $B500
        defc    MB_TX = $B700
        defc    R_DEVICE = $00
        defc    R_CMD = $01
        defc    R_NPARAM = $02
        defc    R_DATA_RST = $05
        defc    R_SEQ = $10
        defc    DEV_NET = $71           ; N1:
        defc    C_STATUS = $53
        defc    C_READ = $52
        defc    C_WRITE = $57
        defc    ACK = $06
        defc    WAIT_MAX = 240          ; frames for a reply (four seconds)
        defc    WRITE_TRIES = 10
        defc    FMAX = 136              ; a frame from the server, at most (its sum too)
        defc    TMAX = 24               ; ...and one of ours
        defc    QMAX = 96               ; frames of ours as they go, waiting to be written
        defc    T_IDLE = 0
        defc    T_STATUS = 1
        defc    T_READ = 2
        defc    T_WRITE = 3

        SECTION bss_user
_ns_fbuf:   defs FMAX           ; the frame coming in, decoded
_ns_tbuf:   defs TMAX + 2       ; the frame going out: type, payload (ns_send adds its sum)
_ns_taken:  defs 1              ; bytes taken apart, mod 256
_ns_budget: defs 1              ; ns_frame takes at most this many bytes a call
_ns_on:     defs 1
_ns_hold:   defs 1
_ns_lost:   defs 1              ; a write was given up
_ns_down:   defs 1              ; statuses running that said the socket is shut
_ns_garbled: defs 1             ; a read failed: its bytes are gone
st:         defs 1
seq:        defs 1
stale:      defs 1
started:    defs 1
polled:     defs 1
wtries:     defs 1
rlen:       defs 1              ; the read's bytes in the reply's window,
rpos:       defs 1              ; and how many are taken apart
dlen:       defs 1              ; the frame being decoded
drem:       defs 1
dzero:      defs 1
dbad:       defs 1
qbuf:       defs QMAX           ; frames queued,
qlen:       defs 1
tlen:       defs 1              ; and how many of their bytes the write going has
nleft:      defs 1
seen:       defs 3              ; the last moment's phase, place and laps

        SECTION code_user
; A request launched: A its command; B not 0: a parameter of two bytes, C
; its low byte; then E bytes of data from HL. (Each parameter its size,
; then its value, low byte first; then the data.)
request:
        ld      d,a
        xor     a
        ld      (MB_REG + R_DATA_RST),a
        ld      a,DEV_NET
        ld      (MB_REG + R_DEVICE),a
        ld      a,d
        ld      (MB_REG + R_CMD),a
        xor     a
        ld      (MB_REG + R_NPARAM),a
        or      b
        jr      z,rq_1
        ld      a,2
        ld      (MB_TX),a
        ld      a,c
        ld      (MB_TX),a
        xor     a
        ld      (MB_TX),a
        inc     a
        ld      (MB_REG + R_NPARAM),a
rq_1:   ld      a,e
        or      a
        jr      z,rq_3
        ld      b,e
rq_2:   ld      a,(hl)
        inc     hl
        ld      (MB_TX),a
        djnz    rq_2
        ; the cartridge's sequence, not ours; never the number of one that
        ; timed out (its reply may yet come, and would be taken for this one's)
rq_3:   ld      a,(MB_ACKSEQ)
        inc     a
        jr      nz,rq_4
        inc     a
rq_4:   ld      hl,stale
        cp      (hl)
        jr      nz,rq_5
        inc     a
        jr      nz,rq_5
        inc     a
rq_5:   ld      (seq),a
        ld      (MB_REG + R_SEQ),a
        ld      a,(_frame_count)
        ld      (started),a
        ret

; A = 0 not done yet, 1 an ACK, 2 failed (or no answer in time)
collect:
        ld      a,(seq)
        ld      hl,MB_ACKSEQ
        cp      (hl)
        jr      z,co_1
        ld      a,(_frame_count)
        ld      hl,started
        sub     (hl)
        cp      WAIT_MAX
        ld      a,0
        ret     c
        ld      a,(seq)
        ld      (stale),a
        ld      a,2
        ret
co_1:   ld      a,(MB_ERR)
        or      a
        ld      a,2
        ret     nz
        ld      a,(MB_REPLYCMD)
        cp      ACK
        ld      a,2
        ret     nz
        dec     a
        ret

; One look at the mailbox: what finished is taken, and the next begun.
step:   ld      a,(st)
        or      a
        jr      z,sp_idle
        call    collect
        or      a
        ret     z
        ld      c,a             ; C = how it went
        ld      a,(st)
        ld      b,a
        xor     a
        ld      (st),a
        ld      a,b
        dec     a
        jp      z,sp_status
        dec     a
        jp      z,sp_read
        ; a write: failed, the same again, ten times; then its frames are lost
        ld      a,c
        dec     a
        jr      z,sp_wok
        ld      a,(_ns_hold)
        or      a
        jr      nz,sp_wlost
        ld      hl,wtries
        inc     (hl)
        ld      a,(hl)
        cp      WRITE_TRIES
        jp      c,start_write
sp_wlost:
        ld      a,1
        ld      (_ns_lost),a
sp_wok: ld      a,(tlen)        ; (frames queued meanwhile stay)
        ld      e,a
        ld      d,0
        ld      hl,qbuf
        add     hl,de
        ld      a,(qlen)
        sub     e
        ld      (qlen),a
        jr      z,sp_w2
        ld      c,a
        ld      b,d
        ld      de,qbuf
        ldir
sp_w2:  xor     a
        ld      (tlen),a
sp_idle:
        ld      a,(_ns_hold)
        or      a
        ret     nz
        ld      a,(qlen)
        or      a
        jr      z,sp_poll
        ld      (tlen),a
        xor     a
        ld      (wtries),a
start_write:
        ld      a,(tlen)
        ld      c,a
        ld      e,a
        ld      b,1
        ld      hl,qbuf
        ld      a,C_WRITE
        call    request
        ld      a,T_WRITE
        ld      (st),a
        ret
sp_poll:
        ld      a,(_frame_count)
        ld      hl,polled
        cp      (hl)
        ret     z               ; once a frame at most
        ld      (hl),a
        ld      a,C_STATUS
        ld      b,0
        ld      e,b
        call    request
        ld      a,T_STATUS
        ld      (st),a
        ret
        ; a status: is the socket up; how many bytes wait: a read of so many
sp_status:
        ld      a,c
        dec     a
        jr      nz,sp_idle
        ld      a,(MB_REPLY + 2)
        or      a
        jr      z,sp_s1
        xor     a
        ld      (_ns_down),a
        jr      sp_s2
sp_s1:  ld      hl,_ns_down
        ld      a,(hl)
        inc     a
        jr      z,sp_s2
        ld      (hl),a
sp_s2:  ld      a,(MB_REPLY + 1)
        or      a
        ld      a,255
        jr      nz,sp_s3
        ld      a,(MB_REPLY)
        or      a
        jr      z,sp_idle
sp_s3:  ld      c,a
        ld      a,(_ns_hold)
        or      a
        jr      nz,sp_idle
        ld      a,C_READ
        ld      b,1
        ld      e,0
        call    request
        ld      a,T_READ
        ld      (st),a
        ret
        ; a read: its bytes are in the reply's window (the bytes first:
        ; nothing is begun)
sp_read:
        ld      a,c
        dec     a
        jr      nz,sp_r1
        ld      a,(MB_RXLEN + 1)
        or      a
        ld      a,255
        jr      nz,sp_r0
        ld      a,(MB_RXLEN)
sp_r0:  ld      (rlen),a
        xor     a
        ld      (rpos),a
        ret
sp_r1:  ld      a,1             ; (the bytes are gone: the credit goes short)
        ld      (_ns_garbled),a
        ret

; void ns_reset(void)
_ns_reset:
        xor     a
        ld      (st),a
        ld      (rlen),a
        ld      (rpos),a
        ld      (dlen),a
        ld      (drem),a
        ld      (dzero),a
        ld      (dbad),a
        ld      (qlen),a
        ld      (tlen),a
        ld      (_ns_down),a
        ld      (_ns_lost),a
        ld      (_ns_garbled),a
        ld      (_ns_hold),a
        ld      (_ns_taken),a
        dec     a
        ld      (_ns_budget),a
        ld      a,(_frame_count)
        dec     a
        ld      (polled),a
        ret

; uint8_t ns_quiet(void): nothing is launched
_ns_quiet:
        ld      a,(st)
        ld      l,1
        or      a
        ret     z
        dec     l
        ret

; void ns_idle(void): the mailbox's next step, if no bytes wait to be taken apart
_ns_idle:
        ld      a,(_ns_on)
        or      a
        ret     z
        ld      a,(rpos)
        ld      hl,rlen
        cp      (hl)
        ret     c
        jp      step

; void ns_zero(void): a 0 by itself: it ends whatever came before
_ns_zero:
        ld      a,(qlen)
        cp      QMAX
        ret     nc
        ld      e,a
        ld      d,0
        ld      hl,qbuf
        add     hl,de
        ld      (hl),d
        inc     a
        ld      (qlen),a
        ret

; uint8_t ns_send(uint8_t n) (in L): the frame in ns_tbuf (n bytes: type,
; payload): its Fletcher sum after it, the whole in COBS, a 0 to end it,
; into the queue. 0: no room now (or the link is gone): nothing of it is
; queued.
_ns_send:
        ld      a,(_ns_on)
        or      a
        jr      z,sn_no
        ld      a,l
        cp      TMAX + 1
        jr      nc,sn_no
        ld      c,a
        ld      a,(qlen)
        add     a,c
        add     a,4
        cp      QMAX + 1
        jr      nc,sn_no
        ; the sum: two bytes, each with its carry added back (255 is 0)
        ld      hl,_ns_tbuf
        ld      de,0
        ld      a,c
        or      a
        jr      z,sn_2
        ld      b,c
sn_1:   ld      a,d
        add     a,(hl)
        adc     a,0
        ld      d,a
        add     a,e
        adc     a,0
        ld      e,a
        inc     hl
        djnz    sn_1
sn_2:   ld      a,d
        inc     a
        jr      z,sn_3
        dec     a
sn_3:   ld      (hl),a
        inc     hl
        ld      a,e
        inc     a
        jr      z,sn_4
        dec     a
sn_4:   ld      (hl),a
        ; into the queue, a byte on: then each 0 is how many bytes to the
        ; next 0, and the first byte how many to the first
        ld      a,(qlen)
        ld      e,a
        ld      d,0
        ld      hl,qbuf
        add     hl,de
        push    hl
        inc     hl
        ex      de,hl
        ld      hl,_ns_tbuf
        ld      a,c
        add     a,2
        ld      c,a
        ld      b,0
        push    bc
        ldir
        pop     bc
        pop     de              ; where the count in hand goes
        ld      h,d
        ld      l,e
        inc     hl
        ld      b,1
sn_5:   ld      a,(hl)
        or      a
        jr      nz,sn_6
        ld      a,b
        ld      (de),a
        ld      d,h
        ld      e,l
        ld      b,0
sn_6:   inc     b
        inc     hl
        dec     c
        jr      nz,sn_5
        ld      a,b
        ld      (de),a
        ld      (hl),0
        ld      a,l
        sub     qbuf & 255
        inc     a
        ld      (qlen),a
        ld      l,1
        ret
sn_no:  ld      l,0
        ret

; the frame's end: its sum checked; A its length, or 255
frame_end:
        ld      a,(dbad)
        ld      hl,drem
        or      (hl)
        jr      nz,fe_bad
        ld      a,(dlen)
        cp      3
        jr      c,fe_bad
        sub     2
        ld      b,a
        ld      c,a
        ld      hl,_ns_fbuf
        ld      de,0
fe_1:   ld      a,d
        add     a,(hl)
        adc     a,0
        ld      d,a
        add     a,e
        adc     a,0
        ld      e,a
        inc     hl
        djnz    fe_1
        ld      a,d
        inc     a
        jr      z,fe_2
        dec     a
fe_2:   cp      (hl)
        jr      nz,fe_bad
        inc     hl
        ld      a,e
        inc     a
        jr      z,fe_3
        dec     a
fe_3:   cp      (hl)
        jr      nz,fe_bad
        ld      a,c
        ret
fe_bad: ld      a,255
        ret

; uint8_t ns_frame(void): bytes up to a frame's end (ns_budget of them at
; most), the COBS undone as they come: 0 none yet, 255 a bad one, else its
; length (type and payload) in ns_fbuf. With no bytes waiting, the
; mailbox's step.
;
; A count says how many bytes follow before the next 0 stood; those bytes
; are taken in a run. Any 0 is a frame's end, where it should be or not
; (bytes lost on the way): what was gathered is then a bad frame.
_ns_frame:
        ld      a,(rpos)
        ld      hl,rlen
        cp      (hl)
        jr      c,nf_0
        ld      a,(_ns_on)
        or      a
        call    nz,step
        ld      a,(rpos)
        ld      hl,rlen
        cp      (hl)
        jr      c,nf_0
        ld      l,0
        ret
nf_0:   ld      a,(_ns_budget)
        ld      (nleft),a       ; bytes it may take,
        ld      a,(rlen)
        ld      c,a             ; C = where the read's end,
        ld      a,(rpos)
        ld      l,a
        ld      h,MB_REPLY / 256        ; HL = the next byte,
        ld      a,(dlen)
        add     a,_ns_fbuf & 255
        ld      e,a
        ld      a,_ns_fbuf / 256
        adc     a,0
        ld      d,a             ; DE = where the frame's next byte goes
nf_loop:
        ld      a,(drem)
        or      a
        jr      nz,nf_run
        ; a count, or a frame's end
nf_code:
        ld      a,l
        cp      c
        jp      nc,nf_out
        ld      a,(nleft)
        or      a
        jp      z,nf_out
        dec     a
        ld      (nleft),a
        ld      a,(hl)
        inc     l
        or      a
        jr      z,nf_zero
        ld      b,a
        ld      a,(dbad)
        or      a
        jr      nz,nf_code      ; (a frame too long: on to its end)
        ld      a,(dzero)
        add     a,e
        sub     _ns_fbuf & 255
        add     a,b             ; what the frame would have with this count's bytes
        jr      c,nf_long
        cp      FMAX + 1
        jr      nc,nf_long
        ld      a,(dzero)       ; a 0 stood where the last count was, unless that was 255
        or      a
        jr      z,nf_c1
        xor     a
        ld      (de),a
        inc     de
nf_c1:  ld      a,b
        dec     a
        ld      (drem),a
        cp      $FE
        ld      a,0
        adc     a,a
        ld      (dzero),a
        jr      nf_loop
nf_long:
        ld      a,1
        ld      (dbad),a
        jr      nf_code
        ; a run: as many as are owed, are here, and may be taken
nf_run: ld      b,a
        ld      a,c
        sub     l
        jr      z,nf_out
        cp      b
        jr      nc,nf_r1
        ld      b,a
nf_r1:  ld      a,(nleft)
        or      a
        jr      z,nf_out
        cp      b
        jr      nc,nf_r2
        ld      b,a
nf_r2:  ld      a,(nleft)
        sub     b
        ld      (nleft),a
        ld      a,(drem)
        sub     b
        ld      (drem),a
nf_r3:  ld      a,(hl)
        or      a
        jr      z,nf_early
        ld      (de),a
        inc     l
        inc     de
        djnz    nf_r3
        jr      nf_loop
nf_early:                       ; (a 0 where a byte was owed: those not taken are owed still, and not counted)
        ld      a,(drem)
        add     a,b
        ld      (drem),a
        ld      a,(nleft)
        add     a,b
        ld      (nleft),a
        jp      nf_code
        ; a frame's end (if a frame there was)
nf_zero:
        push    hl
        ld      a,e
        sub     _ns_fbuf & 255
        ld      (dlen),a
        ld      hl,drem
        or      (hl)
        ld      hl,dbad
        or      (hl)
        call    nz,frame_end
        ld      e,a
        xor     a
        ld      (dlen),a
        ld      (drem),a
        ld      (dzero),a
        ld      (dbad),a
        ld      a,(rlen)
        ld      c,a
        ld      a,e
        ld      de,_ns_fbuf
        pop     hl
        or      a
        jp      z,nf_code
        jr      nf_got
nf_out: ld      a,e
        sub     _ns_fbuf & 255
        ld      (dlen),a
        xor     a
nf_got: ld      c,a
        ld      a,(rpos)
        ld      d,a
        ld      a,l
        ld      (rpos),a
        sub     d
        ld      hl,_ns_taken
        add     a,(hl)
        ld      (hl),a
        ld      l,c
        ret

; uint8_t snap_take(void): a moment has come (in ns_fbuf, run_len bytes of
; it): its head kept (snap), the lamps' count taken if it is the sooner,
; the other cars (ours left out, four at the most). L = 1 if its phase, our
; place or our laps are not the last one's.
MACRO   STCAR k, loop, take
loop:   ld      a,b
        or      a
        ld      a,k
        jp      z,st_n
        ld      a,(ix+0)
        and     7
        ld      e,a
        ld      a,(_race_mine)
        cp      e
        jr      nz,take
        ld      e,G_CAR         ; (ours)
        add     ix,de
        dec     b
        jr      loop
take:   ld      a,e
        ld      (_o_seat + k),a
        ld      a,(ix+0)
        rrca
        rrca
        rrca
        and     31
        ld      (_o_flags + k),a
        ld      a,(ix+1)
        ld      (_o_slice_lo + k),a
        ld      a,(ix+2)
        ld      (_o_slice_hi + k),a
        xor     a
        ld      (_o_frac_lo + k),a
        ld      a,(ix+3)
        ld      (_o_frac_hi + k),a
        ld      a,(ix+4)
        ld      (_o_lat + k),a
        ld      a,(ix+5)        ; its speed, a 64th of it
        ld      e,a
        rrca
        rrca
        and     $3F
        ld      (_o_speed_hi + k),a
        ld      a,e
        rrca
        rrca
        and     $C0
        ld      (_o_speed_lo + k),a
        ld      a,(ix+6)
        ld      (_o_wheel + k),a
        ld      e,G_CAR
        add     ix,de
        dec     b
ENDM
        PUBLIC  _snap_take
        EXTERN  _snap, _run_len, _green, _race_mine
        EXTERN  _o_n, _o_seat, _o_flags, _o_slice_lo, _o_slice_hi, _o_frac_lo, _o_frac_hi
        EXTERN  _o_speed_lo, _o_speed_hi, _o_lat, _o_wheel
        defc    G_PHASE = 2
        defc    G_GREEN = 3
        defc    G_PLACE = 8
        defc    G_LAPS = 9
        defc    G_NCARS = 12
        defc    G_CARS = 13
        defc    G_CAR = 7
        defc    PH_QLIGHTS = 1
        defc    PH_LIGHTS = 4
_snap_take:
        ld      a,(_run_len)
        cp      1 + G_CARS
        ld      l,0
        ret     c
        ld      hl,_ns_fbuf + 1
        ld      de,_snap
        ld      bc,G_CARS
        ldir
        ; on the lamps: how long till the green, if this says sooner
        ld      a,(_snap + G_PHASE)
        rrca
        rrca
        rrca
        rrca
        and     15
        cp      PH_QLIGHTS
        jr      z,st_g
        cp      PH_LIGHTS
        jr      nz,st_c
st_g:   ld      hl,(_snap + G_GREEN)
        ld      de,(_green)
        or      a
        sbc     hl,de
        jr      nc,st_c
        add     hl,de
        ld      (_green),hl
        ; the cars, unless the frame was cut short (they stay as they were)
st_c:   ld      a,(_snap + G_NCARS)
        ld      b,a
        add     a,a
        add     a,a
        add     a,a
        sub     b
        add     a,1 + G_CARS
        ld      c,a
        ld      a,(_run_len)
        cp      c
        jp      c,st_seen
        push    ix
        ld      ix,_ns_fbuf + 1 + G_CARS
        ld      d,0
        STCAR   0, st_0, st_0t
        STCAR   1, st_1, st_1t
        STCAR   2, st_2, st_2t
        STCAR   3, st_3, st_3t
        ld      a,4             ; (the rest are further off)
st_n:   ld      (_o_n),a
        pop     ix
st_seen:
        ld      hl,seen
        ld      c,0
        ld      a,(_snap + G_PHASE)
        cp      (hl)
        jr      z,st_s1
        ld      (hl),a
        inc     c
st_s1:  inc     hl
        ld      a,(_snap + G_PLACE)
        cp      (hl)
        jr      z,st_s2
        ld      (hl),a
        ld      c,1
st_s2:  inc     hl
        ld      a,(_snap + G_LAPS)
        cp      (hl)
        jr      z,st_s3
        ld      (hl),a
        ld      c,1
st_s3:  ld      l,c
        ret
