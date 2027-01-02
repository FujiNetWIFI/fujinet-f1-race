;
; enga.asm -- the rows of road and the drawing for a CGA, a PCjr and a
; Tandy 1000 (eng.c, whose head says how). 8086 only; C calls them through
; #pragma aux.
;
; A line's numbers are words in tables, at twice the line. Its row of road
; and its flags are one word: the row low (SKY: none; 0FEh: what the screen
; shows is not known), the flags high. A span is a word: its first byte on
; the line low, and past its last high; 255 and 0 if there is none, so that
; two are joined by the least of the one and the most of the other.
;
        .8086
        INCLUDE bittab.inc

LINES   =       200 - V_CLIP
SKY     =       0FFh
F_BAND  =       1
F_KERB  =       2                       ; white
F_DASH  =       4
F_LINE  =       8                       ; the line across the road,
F_ODD   =       16                      ;  its squares' other half
OWN0    =       2 * V_OWNROW            ; the player's car's lines
OWN1    =       2 * (V_OWNROW + V_OWNH)
MARGIN  =       64                      ; (bytes) a picture may begin so far off the screen
SCREEN  =       0B800h
HILL0   =       2 * (200 - V_HILLY)     ; the hills' lines
HILL1   =       HILL0 + 2 * V_HILLS
CLOUD0  =       2 * (200 - V_CLOUDY - V_CLOUDN)
CLOUD1  =       CLOUD0 + 2 * V_CLOUDN
SUN0    =       2 * (200 - V_SUNY - V_SUNN)
SUN1    =       SUN0 + 2 * V_SUNN

; an object of eng.c's
O_X     =       0
O_LINE  =       2
O_AT    =       4
O_H     =       6
O_INK   =       8

; BX, a pixel, to its byte
BYTES   MACRO   r
        shr     r, 1
        IF PPB EQ 4
        shr     r, 1
        ENDIF
        ENDM
SBYTES  MACRO   r
        sar     r, 1
        IF PPB EQ 4
        sar     r, 1
        ENDIF
        ENDM
PIXELS  MACRO   r
        shl     r, 1
        IF PPB EQ 4
        shl     r, 1
        ENDIF
        ENDM

DGROUP  GROUP   CONST, CONST2, _DATA, _BSS
CONST   SEGMENT WORD PUBLIC 'DATA'
CONST   ENDS
CONST2  SEGMENT WORD PUBLIC 'DATA'
CONST2  ENDS
_DATA   SEGMENT WORD PUBLIC 'DATA'
flags   DB      F_DASH, 0, F_DASH + F_BAND, F_BAND      ; by the slice's low two bits
        IF PPB EQ 4
lmask   DB      000h, 0C0h, 0F0h, 0FCh  ; a byte's first so many pixels
rmask   DB      0FFh, 03Fh, 00Fh, 003h  ;  and the rest
        ELSE
lmask   DB      000h, 0F0h
rmask   DB      0FFh, 00Fh
        ENDIF
DSZ     =       V_DASHES * PPB * 4      ; (a line's dashes)
SZ      =       V_KERBS * PPB * 8       ; (a set of pieces)
_DATA   ENDS
_BSS    SEGMENT WORD PUBLIC 'BSS'
x_f     DB      ?                       ; rows: the middle's 256ths
k_fl    DB      ?                       ;  the row's flags
y_lo    DW      ?                       ;  the lift, in 65536ths of a line
y_hi    DW      ?
dy_lo   DW      ?
dy_hi   DW      ?
scr     DW      ?                       ; where the line is on the screen
styl    DW      ?                       ; ...its pieces and inks (styles)
dash    DW      ?                       ; ...its dash's pieces
base    DW      ?                       ; what is drawn to: ES:base is the line's byte 0
from    DW      ?                       ; its ground is drawn from here up to the road,
to      DW      ?                       ;  and from the road up to here
pbase   DW      ?
tars    DB      ?
pats    DW      ?                       ; its inks
rf      DW      ?
mid     DW      ?
xa      DW      ?                       ; drawn from this pixel
xb      DW      ?                       ;  up to this
span    DW      ?                       ; ...and in bytes
again   DB      ?                       ; its ground is the same as it was
line    DW      ?
half    DW      ?
count   DW      ?
ink_a   DB      ?
kerb    DB      ?
left    DW      ?
far_at  DW      ?                       ; the farthest of the pictures whose feet are no higher than the line
buf     DB      80 + 2 * MARGIN DUP (?)
_BSS    ENDS

        EXTRN   _eye:WORD, _eye_f:BYTE, _road_slices:WORD, _e_track:WORD, _e_lat:BYTE
        EXTRN   _n_rf:WORD, _l_rf:WORD, _n_mid:WORD, _l_mid:WORD, _n_p:WORD, _l_p:WORD
        EXTRN   _row_line:WORD, _row_mid:WORD, _shift_h:BYTE, _shift_c:BYTE, _whole_h:BYTE, _whole_c:BYTE
        EXTRN   _pat:BYTE, _back_seg:WORD, _back_row:BYTE, _is_dusk:BYTE, _own_l:WORD, _own_r:WORD, _all_l:WORD, _all_r:WORD, _own_ok:BYTE, _own_c:WORD, _own_s:WORD, _own_all:WORD
        EXTRN   _own_pd:WORD, _own_pm:WORD, _inkt:BYTE, _e_pose:BYTE
        EXTRN   _own_new:BYTE, _own_turn:WORD, _l_a:BYTE, _l_b:BYTE, _styles:BYTE, _dashes:BYTE
        EXTRN   _v_pc:WORD, _v_xo:WORD, _v_xi:WORD, _v_dh:WORD, _v_dp:WORD
        EXTRN   _order:WORD, _obj_n:WORD
        EXTRN   _v_z:WORD, _v_hw:BYTE, _v_out:BYTE, _v_dash:BYTE, _v_ddx:WORD, _v_ddy:WORD, _v_sun:BYTE
        EXTRN   _pix_seg:WORD

_TEXT   SEGMENT BYTE PUBLIC 'CODE'
        EXTRN   back_line_:NEAR
        ASSUME  CS:_TEXT, DS:DGROUP, SS:DGROUP

        PUBLIC  road, straight, mem, me_go, fill, stood, fi_sky, ln_next, ln_sky, road_own  ; (for prof.py)

; ---- the rows of road, from the nearest: where each is across and which
; of the screen's lines show it (look.Build, and Bit.Picture's first part)
;   DI the next line to have a row (twice it)   DX the road's middle
;   BP how it moves a row                       SI the row (twice it)
        PUBLIC  rows_
rows_   PROC    NEAR
        push    bp
        cld
        mov     al, _e_lat              ; the middle: half the screen less the eye's place
        cbw
        mov     bx, ax
        mov     cx, V_LATX
        imul    cx                      ; (DX:AX, in 256ths)
        mov     cx, W / 2 * 256 + 128   ; (and a half)
        sub     cx, ax
        mov     ax, 0
        sbb     ax, dx
        mov     x_f, cl
        mov     dl, ch
        mov     dh, al
        push    dx
        mov     ax, V_LATD
        imul    bx
        mov     bp, ax
        pop     dx
        xor     ax, ax
        mov     y_lo, ax
        mov     y_hi, ax
        mov     dy_lo, ax
        mov     dy_hi, ax
        mov     si, ax
        mov     di, ax
; Flat so far: row and line are the same one.
fl_row:
        mov     ax, _v_z[si]
        add     al, _eye_f
        adc     ah, 0
        mov     cl, al
        mov     bl, ah
        xor     bh, bh
        add     bx, _eye
        cmp     bx, _road_slices
        jb      fl_lap
        sub     bx, _road_slices
fl_lap: mov     _row_mid[si], dx
        mov     _n_mid[si], dx
        mov     ax, si
        shr     ax, 1
        mov     _row_line[si], ax
        mov     di, bx
        and     di, 3
        mov     ah, flags[di]
        or      cl, cl
        js      fl_white
        or      bx, bx
        jz      fl_start
fl_fl:  add     bx, _e_track
        mov     _n_rf[si], ax
        mov     al, [bx]                ; its bend and its rise, for the next row
        mov     bx, ax
        mov     ax, bp                  ; across
        sar     ax, 1
        sar     ax, 1
        sar     ax, 1
        add     x_f, al
        mov     al, ah
        cbw
        adc     dx, ax
        mov     al, bl
        and     bx, 15
        shl     bx, 1
        add     bp, _v_ddx[bx]
        and     al, 0F0h
        cmp     al, 70h
        jne     fl_rise
        inc     si
        inc     si
        cmp     si, 2 * V_ROWS
        jb      fl_row
        mov     di, si
        jmp     rw_done
fl_white:
        or      ah, F_KERB
        jmp     fl_fl
fl_start:
        or      ah, F_LINE
        test    cl, 40h
        jz      fl_fl
        or      ah, F_ODD
        jmp     fl_fl
fl_rise:                                ; (the line after this one is the first that may not be)
        mov     di, si
        inc     di
        inc     di
        mov     bl, al
        xor     bh, bh
        mov     cl, 4
        shr     bl, cl
        jmp     rw_up
rw_row:
        mov     ax, _v_z[si]
        add     al, _eye_f
        adc     ah, 0
        mov     cl, al                  ; CL how far into the slice
        mov     al, ah
        xor     ah, ah
        add     ax, _eye
        cmp     ax, _road_slices
        jb      rw_lap
        sub     ax, _road_slices
rw_lap: mov     _row_mid[si], dx
        mov     bx, ax
        and     bx, 3
        mov     ch, flags[bx]
        test    cl, 80h
        jnz     rw_white
        or      ax, ax
        jnz     rw_fl
        or      ch, F_LINE              ; (the line, in the lap's first slice)
        test    cl, 40h
        jz      rw_fl
        or      ch, F_ODD
        jmp     short rw_fl
rw_white:
        or      ch, F_KERB
rw_fl:  mov     k_fl, ch
        mov     bx, _e_track
        add     bx, ax
        push    word ptr [bx]           ; (its bend and its rise, for the next row)
        mov     cx, si                  ; the line it comes to
        add     cx, y_hi
        add     cx, y_hi
        mov     bx, 0FFFFh
        cmp     cx, di
        jl      rw_hid
        mov     bx, di
        shr     bx, 1
rw_hid: mov     _row_line[si], bx
        inc     bx
        jz      rw_next
rw_line:
        cmp     di, 2 * V_TOP
        jae     rw_next
        mov     _n_mid[di], dx
        mov     ax, si
        shr     ax, 1
        mov     ah, k_fl
        mov     _n_rf[di], ax
        inc     di
        inc     di
        cmp     di, cx
        jle     rw_line
rw_next:
        mov     ax, bp                  ; across
        sar     ax, 1
        sar     ax, 1
        sar     ax, 1
        add     x_f, al
        mov     al, ah
        cbw
        adc     dx, ax
        pop     ax
        mov     bx, ax
        and     bx, 15
        shl     bx, 1
        add     bp, _v_ddx[bx]
        mov     bl, al                  ; the rise
        mov     cl, 4
        shr     bl, cl
rw_up:  shl     bx, 1
        mov     ax, dy_lo
        add     y_lo, ax
        mov     ax, dy_hi
        adc     y_hi, ax
        mov     ax, _v_ddy[bx]
        push    dx
        cwd
        shl     ax, 1                   ; (16384ths: four times it)
        rcl     dx, 1
        shl     ax, 1
        rcl     dx, 1
        add     dy_lo, ax
        adc     dy_hi, dx
        pop     dx
        inc     si
        inc     si
        cmp     si, 2 * V_ROWS
        jae     rw_done
        jmp     rw_row
rw_done:
        mov     ax, SKY                 ; over the road
        mov     cx, 2 * V_TOP
        sub     cx, di
        jbe     rw_x
        shr     cx, 1
        push    ds
        pop     es
        add     di, OFFSET DGROUP:_n_rf
        rep     stosw
rw_x:   pop     bp
        ret
rows_   ENDP

; ---- the span of the pictures on each line (the player's car's is eng.c's)
        PUBLIC  spans_
spans_  PROC    NEAR
        push    bp
        mov     es, _pix_seg
        mov     cx, _obj_n
        mov     si, OFFSET DGROUP:_order
        jcxz    sp_out
sp_obj: push    cx
        lodsw
        push    si
        mov     di, ax
        mov     cx, [di + O_H]
        mov     bp, [di + O_X]
        mov     si, [di + O_AT]
        mov     bx, [di + O_LINE]
        mov     ax, LINES
        sub     ax, bx                  ; no line over the last
        jbe     sp_next
        cmp     cx, ax
        jbe     sp_all
        mov     cx, ax
sp_all: shl     bx, 1
sp_line:
        mov     di, es:[si]
        inc     si
        inc     si
        mov     ax, es:[di]             ; AL where it begins, AH where it ends
        cmp     al, ah
        je      sp_none
        mov     dl, ah
        xor     ah, ah
        xor     dh, dh
        add     ax, bp
        jns     sp_l
        xor     ax, ax
sp_l:   add     dx, bp
        jle     sp_none
        cmp     ax, W
        jge     sp_none
        cmp     dx, W
        jle     sp_r
        mov     dx, W
sp_r:   BYTES   ax
        add     dx, PPB - 1
        BYTES   dx
        mov     ah, dl
        mov     dx, _n_p[bx]
        cmp     al, dl
        jbe     sp_a
        mov     al, dl
sp_a:   cmp     ah, dh
        jae     sp_b
        mov     ah, dh
sp_b:   mov     _n_p[bx], ax
sp_none:
        inc     bx
        inc     bx
        loop    sp_line
sp_next:
        pop     si
        pop     cx
        loop    sp_obj
sp_out: pop     bp
        ret
spans_  ENDP

; ---- a line put together, from the left, from byte DI on, at the line's
; base BP (ES:BP is its byte 0). AL the byte at DI so far, DL the ink now.

; the next ink, DH, is from pixel BX on
EDGE    MACRO
        LOCAL   e1, e2, e3, e4, e5
        cmp     bx, xa
        jge     e1
        mov     bx, xa
e1:     cmp     bx, xb
        jle     e2
        mov     bx, xb
e2:     mov     si, bx
        and     si, PPB - 1
        BYTES   bx
        add     bx, bp
        sub     bx, di
        jz      e5
        stosb
        mov     al, dl
        dec     bx
        jz      e5
        mov     ah, dl
        mov     cx, bx
        shr     cx, 1
        rep     stosw
        jnc     e5
        stosb
e5:     and     al, lmask[si]
        mov     dl, dh
        and     dh, rmask[si]
        or      al, dh
        ENDM

; ---- a line of road straight through
;   DX the road's middle (on the screen)   BX its row, twice   AH its flags
;   BP the line's byte 0 in ES   from, to what of the ground is drawn
; OWN: between own_l and own_r is the player's car, and nothing is drawn.

; AX, a pixel: BX's piece of it at SI, AX its byte
AT      MACRO
        mov     si, ax
        and     si, PPB - 1
        shl     si, 1
        shl     si, 1
        shl     si, 1
        add     si, _v_pc[bx]
        add     si, pbase
        SBYTES  ax
        ENDM
; CX bytes of AL, which is AH too
FILLW    MACRO
        LOCAL   s1
        shr     cx, 1
        rep     stosw
        jnc     s1
        stosb
s1:
        ENDM

THROUGH MACRO   OWN
        LOCAL   t1, t2, t3, t4, t5, t6, t7, t8
        mov     al, ah
        and     ax, F_BAND + F_KERB
        shl     ax, 1
        shl     ax, 1
        add     ax, styl
        mov     si, ax
        mov     ax, [si]
        mov     pbase, ax
        mov     cx, [si + 2]
        mov     tars, ch
        mov     ax, dx                  ; the left kerb
        sub     ax, _v_xo[bx]
        AT
        or      ax, ax
        js      t2
        mov     di, from                ; the ground, from there or from the kerb
        cmp     di, ax
        jbe     t1
        mov     di, ax
t1:     sub     ax, di
        add     di, bp
        xchg    ax, cx                  ; (AL the ground)
        mov     ah, al
        FILLW
        mov     cl, [si]
        inc     si
        rep     movsb
        jmp     short t4
t2:     neg     ax                      ; some of it is off the screen
        mov     di, bp
        xor     ch, ch
        mov     cl, [si]
        sub     cx, ax
        jbe     t4
        add     si, ax
        inc     si
        rep     movsb
t4:     mov     ax, dx                  ; the right one
        add     ax, _v_xi[bx]
        add     pbase, 4 * SZ * V_PARS
        AT
        cmp     ax, 80                  ; (none of it: the tarmac goes on to the end)
        jl      t5
        mov     ax, 80
t5:     push    ax
        IF OWN
        push    bx
        mov     bx, line
        mov     cx, _own_l[bx - OWN0]
        BYTES   cx
        add     cx, bp
        sub     cx, di
        xchg    ax, bx                  ; (AX the line, BX where it ends)
        push    ax
        mov     al, tars
        mov     ah, al
        FILLW
        pop     di
        mov     di, _own_r[di - OWN0]
        mov     cx, bx
        pop     bx
        BYTES   di
        sub     cx, di
        add     di, bp
        ELSE
        mov     cx, ax
        add     cx, bp
        sub     cx, di
        ENDIF
        mov     al, tars
        mov     ah, al
        FILLW
        pop     ax
        cmp     ax, 80
        jge     t8
        mov     cl, [si]
        inc     si
        add     ax, cx
        cmp     ax, 80
        jbe     t6
        sub     cx, ax
        add     cx, 80
t6:     rep     movsb
        mov     cx, to                  ; and the ground
        add     cx, bp
        sub     cx, di
        jbe     t8
        mov     si, styl
        mov     al, byte ptr rf + 1
        and     ax, F_BAND
        shl     ax, 1
        shl     ax, 1
        add     si, ax
        mov     al, [si + 2]
        mov     ah, al
        FILLW
t8:
        ENDM

; its dash: on the tarmac
DASHED  MACRO
        mov     ax, dx
        sub     ax, _v_dh[bx]
        mov     si, ax
        and     si, PPB - 1
        shl     si, 1
        shl     si, 1
        add     si, _v_dp[bx]
        add     si, dash
        SBYTES  ax
        mov     di, ax
        add     di, bp
        xor     ch, ch
        mov     cl, [si]
        inc     si
        rep     movsb
        ENDM

; What goes with the line's being an even one or an odd one 
PARITY  MACRO
        LOCAL   p1, p2
        test    byte ptr scr + 1, 20h
        jz      p1
        mov     pats, OFFSET DGROUP:_pat + N_INKS
        mov     styl, OFFSET DGROUP:_styles + 16
        mov     dash, OFFSET DGROUP:_dashes + DSZ * (V_PARS - 1)
        jmp     short p2
p1:     mov     pats, OFFSET DGROUP:_pat
        mov     styl, OFFSET DGROUP:_styles
        mov     dash, OFFSET DGROUP:_dashes
p2:
        ENDM

; ---- the screen
;   SI the line, twice
        PUBLIC  lines_
lines_  PROC    NEAR
        push    bp
        cld
        mov     scr, 99 * 80 + 2000h    ; (the lowest line is an odd one)
        mov     ax, SCREEN
        mov     es, ax
        mov     bx, _obj_n
        shl     bx, 1
        add     bx, OFFSET DGROUP:_order
        mov     far_at, bx
        xor     si, si
ln_line:
        mov     bx, 000FFh              ; the pictures there are, and were
        cmp     _n_p[si], bx
        jne     ln_some
        cmp     _l_p[si], bx
        jne     ln_some
        cmp     si, 2 * V_TOP
        jae     ln_sky
        mov     ax, _n_rf[si]
        cmp     al, SKY
        je      ln_sky
        mov     dx, _n_mid[si]
        mov     cx, _l_rf[si]
        cmp     ax, cx
        jne     ln_road
        cmp     dx, _l_mid[si]
        jne     ln_road
ln_own: cmp     si, OWN0                ; the player's car, if it is another picture
        jb      ln_next
        cmp     si, OWN1
        jae     ln_next
        mov     bx, _own_c[si - OWN0]
        cmp     bl, bh
        jae     ln_next
        jmp     mem
ln_road:
        jmp     road
ln_some:
        jmp     pictures
        ; a line over the road
ln_sky: mov     ax, SKY
        cmp     al, byte ptr _l_rf[si]
        mov     _l_rf[si], ax
        jne     ln_whole
        cmp     si, CLOUD0
        jae     ln_cloud
        cmp     si, HILL0
        jb      ln_own
        cmp     si, HILL1
        jae     ln_own
        cmp     _whole_h, 0
        je      ln_own
        jmp     short ln_whole
ln_cloud:
        cmp     si, CLOUD1
        jae     ln_own
        cmp     _whole_c, 0
        je      ln_own
ln_whole:
        cmp     si, OWN0
        jb      ln_w1
        cmp     si, OWN1
        jae     ln_w1
        mov     bx, 80 * 256
        mov     again, 0
        jmp     mem
ln_w1:  mov     rf, ax
        call    whole
ln_next:
        mov     ax, scr                 ; the line over it
        xor     ah, 20h
        test    ah, 20h
        jz      ln_even
        sub     ax, 80
ln_even:
        mov     scr, ax
        inc     si
        inc     si
        cmp     si, 2 * LINES
        jae     ln_turn
        jmp     ln_line
ln_turn:
        cmp     _own_new, 1
        je      ln_t0
        test    _e_pose, 1              ; (the lines put together have the first)
        jz      ln_x
ln_t0:
        mov     si, _own_turn           ; its tyres have turned: the bytes that change
ln_t:   lodsw
        cmp     ax, 0FFFFh
        je      ln_x
        mov     di, ax
        movsb
        jmp     ln_t
ln_x:   pop     bp
        ret
lines_  ENDP

; ---- all of the line (rf) on the screen, by fill
whole   PROC    NEAR
        PARITY
        mov     line, si
        mov     span, 80 * 256
        mov     xa, 0
        mov     xb, W
        mov     di, scr
        mov     bp, di
        call    fill
        mov     si, line
        ret
whole   ENDP

; ---- a line of road that is not as it was, with no pictures: AX its row and
; flags, DX its middle, CX its row and flags as it was
road    PROC    NEAR
        mov     _l_rf[si], ax
        mov     _l_mid[si], dx
        mov     line, si
        mov     rf, ax
        PARITY
        mov     bl, al
        xor     bh, bh
        shl     bx, 1
        cmp     si, OWN0
        jb      rw_1
        cmp     si, OWN1
        jb      road_own
rw_1:   test    ah, F_LINE              ; (the line across, or too narrow, or off the screen: the long way)
        jnz     rd_long
        cmp     al, V_FAR
        jae     rd_long
        cmp     dx, 2 * PPB
        jl      rd_long
        cmp     dx, W - 2 * PPB
        jge     rd_long
        mov     from, 0
        mov     to, 80
        cmp     cl, 0FEh
        jae     rw_2
        xor     ch, ah
        test    ch, F_BAND
        jnz     rw_2
        mov     di, line                ; (the same ground as it was: from where it was)
        shr     di, 1
        mov     cl, _l_a[di]
        mov     byte ptr from, cl
        mov     cl, _l_b[di]
        mov     byte ptr to, cl
rw_2:   mov     bp, scr
        call    straight
        mov     si, line
        jmp     ln_next
rd_long:
        mov     di, si
        shr     di, 1
        mov     _l_a[di], 0
        mov     _l_b[di], 80
        call    whole
        jmp     ln_next
road    ENDP

; ---- THROUGH, DASHED and what they leave behind: where the road is
straight PROC   NEAR
        THROUGH 0
        test    byte ptr rf + 1, F_DASH
        jz      sr_x
        DASHED
sr_x:
where_: mov     di, line                ; (from and to, for the next time)
        shr     di, 1
        mov     ax, dx
        sub     ax, _v_xo[bx]
        jns     sr_1
        xor     ax, ax
sr_1:   BYTES   ax
        mov     _l_a[di], al
        mov     ax, dx
        add     ax, _v_xo[bx]
        add     ax, PPB - 1
        BYTES   ax
        cmp     ax, 80
        jbe     sr_2
        mov     ax, 80
sr_2:   mov     _l_b[di], al
        ret
straight ENDP

; ---- ...on a line the player's car is on: round it, if there is but tarmac
; to be seen round it, and was
road_own PROC   NEAR
        mov     di, _own_c[si - OWN0]
        cmp     di, 000FFh
        jne     ro_mem
        mov     di, si
        shr     di, 1
        cmp     _own_ok[di - V_OWNROW], 0
        je      ro_mem
        call    round
        jc      ro_mem
        mov     from, 0
        mov     to, 80
        mov     bp, scr
        push    di                      ; (is its dash to be seen?)
        mov     ah, byte ptr rf + 1
        THROUGH 1
        pop     di
        or      di, di
        jz      ro_x
        DASHED
ro_x:   call    where_
        mov     si, line
        jmp     ln_next
ro_mem: mov     bx, 80 * 256
        jmp     mem
road_own ENDP

; ---- is there but tarmac round the player's car on line SI, its row BX, its
; middle DX? no carry if so, and DI 0 if its dash is not to be drawn
round   PROC    NEAR
        test    byte ptr rf + 1, F_LINE
        jnz     rn_no
        cmp     dx, 2 * PPB
        jl      rn_no
        cmp     dx, W - 2 * PPB
        jge     rn_no
        mov     ax, dx
        sub     ax, _v_xi[bx]
        cmp     ax, _own_l[si - OWN0]
        jg      rn_no
        mov     ax, dx
        add     ax, _v_xi[bx]
        cmp     ax, _own_r[si - OWN0]
        jl      rn_no
        xor     di, di
        test    byte ptr rf + 1, F_DASH
        jz      rn_ok
        mov     ax, dx                  ; the dash, from AX up to CX
        sub     ax, _v_dh[bx]
        mov     cx, ax
        add     cx, _v_dh[bx]
        add     cx, _v_dh[bx]
        inc     cx                      ; (or one less)
        cmp     ax, _all_l[si - OWN0]   ; all behind it
        jl      rn_1
        cmp     cx, _all_r[si - OWN0]
        jle     rn_ok
rn_1:   inc     di                      ; all beside it, and not in its bytes
        cmp     cx, _own_l[si - OWN0]
        jle     rn_ok
        cmp     ax, _own_r[si - OWN0]
        jge     rn_ok
rn_no:  stc
        ret
rn_ok:  clc
        ret
round   ENDP

; ---- a line pictures are on, or were
pictures:
        mov     again, 0
        mov     ax, _n_p[si]
        mov     dx, _l_p[si]
        mov     _l_p[si], ax
        mov     _n_p[si], bx
        mov     bx, ax                  ; BX both
        cmp     bl, dl
        jbe     pi_1
        mov     bl, dl
pi_1:   cmp     bh, dh
        jae     pi_2
        mov     bh, dh
pi_2:   mov     ax, SKY
        cmp     si, 2 * V_TOP
        jae     pi_sky
        mov     ax, _n_rf[si]
        cmp     al, SKY
        je      pi_sky
        mov     dx, _n_mid[si]
        mov     cx, _l_rf[si]
        cmp     ax, cx
        jne     pi_all
        cmp     dx, _l_mid[si]
        je      pi_own
pi_all: mov     _l_rf[si], ax
        mov     _l_mid[si], dx
        cmp     cl, 0FEh
        jae     pi_whole
        xor     ch, ah
        test    ch, F_BAND
        jnz     pi_whole
        mov     di, si                  ; (the same ground: what the road was, and will be, and the pictures)
        shr     di, 1
        mov     al, _l_a[di]
        mov     ah, _l_b[di]
        cmp     bl, al
        jbe     pi_4
        mov     bl, al
pi_4:   cmp     bh, ah
        jae     pi_5
        mov     bh, ah
pi_5:   mov     again, 1
        jmp     pi_own
pi_whole:
        mov     bx, 80 * 256
        jmp     mem
pi_sky: mov     again, 0
        cmp     al, byte ptr _l_rf[si]
        mov     _l_rf[si], ax
        jne     pi_whole
        cmp     si, CLOUD0
        jae     pi_cloud
        cmp     si, HILL0
        jb      pi_own
        cmp     si, HILL1
        jae     pi_own
        cmp     _whole_h, 0
        jne     pi_whole
        jmp     short pi_own
pi_cloud:
        cmp     si, CLOUD1
        jae     pi_own
        cmp     _whole_c, 0
        jne     pi_whole
pi_own: cmp     si, OWN0
        jb      mem_
        cmp     si, OWN1
        jae     mem_
        mov     ax, _own_c[si - OWN0]
        cmp     bl, al
        jbe     pi_3
        mov     bl, al
pi_3:   cmp     bh, ah
        jae     mem_
        mov     bh, ah
mem_:   jmp     mem

; ---- the span BX of the line (l_rf, l_mid say what it is now), put together
; in memory with what stands on it, and then copied
mem:    mov     line, si
        mov     span, bx
        PARITY
        push    ds
        pop     es
        mov     bp, OFFSET DGROUP:buf + MARGIN
        mov     ax, _l_rf[si]
        mov     rf, ax
        cmp     al, SKY
        je      me_fill
        mov     dx, _l_mid[si]
        mov     bl, al
        xor     bh, bh
        shl     bx, 1
        cmp     si, OWN0                ; (is it but tarmac round the player's car now?)
        jb      me_1
        cmp     si, OWN1
        jae     me_1
        call    round
        mov     di, si
        mov     ax, 1                   ; (the carry stays)
        jnc     me_ok
        xor     ax, ax
me_ok:  shr     di, 1
        mov     _own_ok[di - V_OWNROW], al
me_1:   test    byte ptr rf + 1, F_LINE
        jnz     me_long
        cmp     byte ptr rf, V_FAR
        jae     me_long
        cmp     dx, 2 * PPB
        jl      me_long
        cmp     dx, W - 2 * PPB
        jge     me_long
        mov     from, 0
        mov     to, 80
        mov     ah, byte ptr rf + 1
        call    straight
        cmp     again, 0
        je      me_go
        mov     al, _l_a[di]            ; (DI is straight's)
        mov     ah, _l_b[di]
        mov     bx, span
        cmp     bl, al
        jbe     me_2
        mov     bl, al
me_2:   cmp     bh, ah
        jae     me_3
        mov     bh, ah
me_3:   mov     span, bx
        jmp     short me_go
me_long:
        mov     di, si
        shr     di, 1
        mov     _l_a[di], 0
        mov     _l_b[di], 80
        mov     span, 80 * 256
me_fill:
        mov     bx, span
        xor     ah, ah
        mov     al, bl
        mov     di, bp
        add     di, ax
        PIXELS  ax
        mov     xa, ax
        mov     al, bh
        xor     ah, ah
        PIXELS  ax
        mov     xb, ax
        call    fill
me_go:  call    stood
        mov     ax, SCREEN
        mov     es, ax
        mov     bx, span
        mov     al, bl
        xor     ah, ah
        mov     di, scr
        add     di, ax
        mov     si, OFFSET DGROUP:buf + MARGIN
        add     si, ax
        mov     cl, bh
        sub     cl, bl
        xor     ch, ch
        shr     cx, 1
        rep     movsw
        jnc     me_x
        movsb
me_x:   mov     si, line
        jmp     ln_next

inks    PROC    NEAR                    ; the line's ground and its kerbs
        mov     bx, pats
        mov     al, byte ptr rf + 1
        and     ax, F_BAND
        mov     si, ax
        mov     al, [bx + si + INK_G]
        mov     ink_a, al
        mov     al, byte ptr rf + 1
        shr     al, 1
        and     ax, 1
        mov     si, ax
        mov     al, [bx + si + INK_K]
        mov     kerb, al
        ret
inks    ENDP

; ---- what is behind the pictures on the line: from DI up to xb
fill    PROC    NEAR
        mov     bx, rf
        cmp     bl, SKY
        jne     fi_road
        jmp     fi_sky
fi_road:
        mov     si, line
        mov     dx, _n_mid[si]
        mov     mid, dx
        push    bx
        call    inks
        pop     bx
        mov     dl, ink_a
        mov     dh, kerb
        xor     bh, bh
        mov     cl, _v_hw[bx]
        xor     ch, ch
        mov     half, cx
        mov     cl, _v_out[bx]
        mov     bx, mid
        sub     bx, cx
        mov     al, dl
        EDGE
        mov     bx, mid
        sub     bx, half
        mov     si, pats
        mov     dh, [si + INK_R]
        EDGE
        test    byte ptr rf + 1, F_DASH + F_LINE
        jz      fi_far
        jmp     fi_dash
fi_far: mov     bx, mid
        add     bx, half
        mov     dh, kerb
        EDGE
        mov     bl, byte ptr rf
        xor     bh, bh
        mov     bl, _v_out[bx]
        add     bx, mid
        mov     dh, ink_a
        EDGE
fi_end: mov     bx, xb                  ; the last byte so far, and on to the end
        BYTES   bx
        add     bx, bp
        sub     bx, di
        jbe     fi_x
        stosb
        dec     bx
        jz      fi_x
        mov     al, dl
        mov     cx, bx
        rep     stosb
fi_x:   ret
fi_dash:
        test    byte ptr rf + 1, F_LINE
        jnz     fi_line
        mov     bl, byte ptr rf
        xor     bh, bh
        mov     cl, _v_dash[bx]
        xor     ch, ch
        mov     count, cx
        shr     cx, 1
        mov     bx, mid
        sub     bx, cx
        mov     si, pats
        mov     dh, [si + INK_LINE]
        push    bx
        EDGE
        pop     bx
        add     bx, count
        mov     si, pats
        mov     dh, [si + INK_R]
        EDGE
        jmp     fi_far
        ; the line across: twelve squares, each from the first pixel that is
        ; so many sixths of half the road along
fi_line:
        mov     count, 0
fi_sq:  push    ax
        push    dx
        mov     ax, count
        mul     half
        add     ax, 5
        mov     cx, 6
        xor     dx, dx
        div     cx
        mov     bx, mid
        sub     bx, half
        add     bx, ax
        pop     dx
        mov     si, pats
        mov     dh, [si + INK_LINE]
        mov     al, byte ptr rf + 1
        mov     cl, 4
        shr     al, cl                  ; (F_ODD)
        add     al, byte ptr count
        test    al, 1
        jz      fi_wh
        mov     dh, [si + INK_R]
fi_wh:  pop     ax
        EDGE
        inc     count
        cmp     count, 12
        jb      fi_sq
        jmp     fi_far

        ; over the road: a piece of the backdrop, or one ink
fi_sky: mov     si, line
        cmp     si, CLOUD0
        jae     fi_cl
        cmp     si, HILL0
        jb      fi_low
        cmp     si, HILL1
        jae     fi_one
        mov     ax, HILL1 - 2
        sub     ax, si
        shr     ax, 1
        mov     dl, _shift_h
        jmp     short fi_back
fi_cl:  cmp     si, CLOUD1
        jae     fi_one
        mov     ax, CLOUD1 - 2 + 2 * V_HILLS
        sub     ax, si
        shr     ax, 1
        mov     dl, _shift_c
fi_back:                                ; AL the backdrop's line, DL how far it has moved
        cmp     _back_seg, 0
        jne     fi_made
        push    dx
        push    es                      ; (C's memset has it)
        call    back_line_
        pop     es
        pop     dx
        mov     ax, OFFSET DGROUP:_back_row
        mov     cx, ds
        jmp     short fi_b0
fi_made:
        mov     cl, 7                   ; (V_BACK)
        shl     ax, cl
        mov     cx, _back_seg
fi_b0:  push    ds
        mov     si, ax
        mov     bx, span
        mov     ds, cx
        mov     cl, bh
        sub     cl, bl                  ; CX how many
        xor     ch, ch
        add     dl, bl
        and     dl, V_BACK - 1          ; DX the first of them
        xor     dh, dh
        add     si, dx
        mov     bx, V_BACK
        sub     bx, dx                  ; BX up to where it comes round
        cmp     cx, bx
        jbe     fi_b2
        sub     cx, bx
        xchg    cx, bx
        shr     cx, 1
        rep     movsw
        jnc     fi_b1
        movsb
fi_b1:  sub     si, V_BACK
        mov     cx, bx
fi_b2:  shr     cx, 1
        rep     movsw
        jnc     fi_b3
        movsb
fi_b3:  pop     ds
        ret
fi_low: mov     bx, INK_FAR2            ; (under the hills, over a road that dips)
        add     bx, pats
        mov     dl, [bx]
        jmp     short fi_d
fi_one: mov     ax, si                  ; the sky's ink: a quarter of it each
        shr     ax, 1
        neg     ax
        add     ax, 199
        mov     cl, 25
        div     cl
        xor     ah, ah
        mov     bx, ax
        add     bx, pats
        mov     dl, [bx + INK_SKY]
        cmp     _is_dusk, 0
        je      fi_d
        cmp     si, SUN0
        jb      fi_d
        cmp     si, SUN1
        jb      fi_sun
fi_d:   mov     al, dl
        jmp     fi_end
fi_sun: mov     bx, SUN1 - 2
        sub     bx, si
        shr     bx, 1
        mov     cl, _v_sun[bx]
        xor     ch, ch
        mov     half, cx
        mov     bx, V_SUNX
        sub     bx, cx
        mov     ink_a, dl
        mov     si, pats
        mov     dh, [si + INK_SUN]
        mov     al, dl
        EDGE
        mov     bx, V_SUNX
        add     bx, half
        mov     dh, ink_a
        EDGE
        jmp     fi_end
fill    ENDP

; ---- the pictures on the line, over what is at BP, the farthest first, and
; then the player's car
stood   PROC    NEAR
        mov     es, _pix_seg
        mov     ax, line
        shr     ax, 1
        mov     si, far_at              ; (the nearest are the last, and have the lowest feet)
st_far: cmp     si, OFFSET DGROUP:_order
        je      st_win
        mov     di, [si - 2]
        cmp     [di + O_LINE], ax
        ja      st_win
        dec     si
        dec     si
        jmp     st_far
st_win: mov     far_at, si
        xor     ch, ch                  ; CH 1 on the odd lines
        test    byte ptr scr + 1, 20h
        jz      st_obj
        inc     ch
st_obj: mov     di, _obj_n              ; (past the last that is not done)
        shl     di, 1
        add     di, OFFSET DGROUP:_order
        cmp     si, di
        jae     st_own
        mov     di, [si]
        inc     si
        inc     si
        mov     ax, line
        shr     ax, 1
        sub     ax, [di + O_LINE]
        cmp     ax, [di + O_H]
        jb      st_on
        mov     di, _obj_n              ; (the last one, and done: no more of it)
        shl     di, 1
        add     di, OFFSET DGROUP:_order
        cmp     si, di
        jne     st_obj
        dec     _obj_n
st_own: jmp     me
st_no:  jmp     st_obj
st_on:  push    si
        mov     bl, ch                  ; a car's two inks
        xor     bh, bh
        mov     dl, [di + bx + O_INK]
        mov     _inkt[bx + INK_B * 16], dl
        mov     dl, [di + bx + O_INK + 2]
        mov     _inkt[bx + INK_W * 16], dl
        mov     si, [di + O_AT]
        shl     ax, 1
        add     si, ax
        mov     si, es:[si]
        mov     al, es:[si]
        xor     ah, ah
        inc     si
        inc     si
        add     ax, [di + O_X]          ; its first pixel: DI its byte, DL how far into it
        mov     dl, al
        and     dl, PPB - 1
        SBYTES  ax
        mov     di, ax
        add     di, bp
        mov     ah, [di]                ; AH that byte so far: what is left of DL is done
st_run: mov     bl, es:[si]
        inc     si
        mov     al, bl
        and     al, 15                  ; AL how long
        jz      st_end
        and     bl, 0F0h
        jz      st_clear
        or      bl, ch
        mov     dh, _inkt[bx]           ; DH its ink
        mov     bl, dl
        and     ah, lmask[bx]
        mov     cl, dh
        and     cl, rmask[bx]
        or      ah, cl
        add     dl, al
st_more:
        cmp     dl, PPB
        jb      st_run
        mov     [di], ah
        inc     di
        mov     ah, dh
        sub     dl, PPB
        jmp     st_more
st_clear:
        mov     bl, dl
        and     ah, lmask[bx]
        mov     cl, [di]
        and     cl, rmask[bx]
        or      ah, cl
        mov     [di], ah
        add     al, dl
        mov     dl, al
        and     dl, PPB - 1
        BYTES   al
        xor     ah, ah
        add     di, ax
        mov     ah, [di]
        jmp     st_run
st_end: mov     bl, dl
        and     ah, lmask[bx]
        mov     cl, [di]
        and     cl, rmask[bx]
        or      ah, cl
        mov     [di], ah
        pop     si
        jmp     st_no

me:     mov     bx, line                ; the player's: its bytes are made
        sub     bx, OWN0
        cmp     bx, OWN1 - OWN0
        jae     me_no
        push    ds
        pop     es
        mov     ax, bx
        shr     ax, 1
        mov     cl, V_OWNB
        mul     cl
        mov     si, ax
        mov     di, _own_s
        mov     dx, [di + bx]           ; DL its first byte, DH past its last
        mov     di, _own_all
        mov     bx, [di + bx]           ; BL, BH: nothing but it between them
        cmp     bl, bh
        jb      me_all
        mov     bl, dh                  ; (there is no such)
        mov     bh, dh
me_all: mov     al, dl
        xor     ah, ah
        mov     di, bp
        add     di, ax                  ; DI where it goes
        mov     ax, si
        add     si, _own_pd             ; SI its bytes
        mov     bp, _own_pm
        add     bp, ax                  ; BP what shows round them
        mov     cl, bl
        sub     cl, dl
        xor     ch, ch
        sub     dh, bh
        sub     bh, bl                  ; BH of it alone
        jcxz    me_b
me_a:   mov     al, [bp]
        and     al, [di]
        or      al, [si]
        stosb
        inc     si
        inc     bp
        loop    me_a
me_b:   mov     cl, bh
        add     bp, cx
        rep     movsb
        mov     cl, dh
        jcxz    me_no
me_c:   mov     al, [bp]
        and     al, [di]
        or      al, [si]
        stosb
        inc     si
        inc     bp
        loop    me_c
me_no:  ret
stood   ENDP

_TEXT   ENDS
        END
