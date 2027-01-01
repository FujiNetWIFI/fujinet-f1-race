;
; smsint.asm -- the Master System's frame: the VDP's interrupt (IM 1:
; z88dk's crt0 reads the status and calls the handlers in raster_procs;
; sms_frame is the only one). From FujiNet Golf's src/sms/smsint.asm.
;
;   vbi_count     +1 a frame of the display
;   frame_count   +1 a sixtieth of a second (a 50 Hz console counts every
;                 fifth frame twice)
;
        SECTION code_user

        PUBLIC  _sms_int_init, _sms_pal_probe
        PUBLIC  _frame_count, _vbi_count, _nmi_pal
        EXTERN  raster_procs

_sms_int_init:
        di
        xor     a
        ld      (_nmi_pal),a
        ld      hl,sms_frame
        ld      (raster_procs),hl
        ld      a,5
        ld      (hz50_n),a
        ei
        ret

; 1 (in L) on a 50 Hz console: a frame there is 71364 Z80 cycles, on a
; 60 Hz one 59736, so the passes of a 25-cycle loop between two frames
; are about 2850 or 2390.
_sms_pal_probe:
        ld      hl,_vbi_count
        ld      a,(hl)
probe_w:
        cp      (hl)                    ; a frame begins
        jr      z,probe_w
        ld      a,(hl)
        ld      bc,0
probe_n:
        inc     bc                      ; 6
        cp      (hl)                    ; 7
        jr      z,probe_n               ; 12
        ld      hl,2620
        or      a
        sbc     hl,bc
        ld      l,0
        ret     nc
        inc     l
        ret

sms_frame:
        ld      hl,_vbi_count
        inc     (hl)
        ld      hl,(_frame_count)
        inc     hl
        ld      a,(_nmi_pal)
        or      a
        jr      z,sf_count
        ld      a,(hz50_n)
        dec     a
        jr      nz,sf_five
        inc     hl                      ; the fifth fiftieth: two sixtieths
        ld      a,5
sf_five:
        ld      (hz50_n),a
sf_count:
        ld      (_frame_count),hl
        ret

        SECTION bss_user
_frame_count:   defs 2
_vbi_count:     defs 1
_nmi_pal:       defs 1
hz50_n:         defs 1
