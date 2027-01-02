;
; enga.asm -- the VGA's engine's rows of road and its drawing (eng.c, whose
; head says how). 8086 only; C calls them through #pragma aux.
;
; A line's numbers are words in tables, at twice the line (BX). A line's
; row of road and its flags are one word: the row low (SKY: none; NEW: the
; screen's is not known), the flags high. The flags have the band only on
; the lines that have no colours of their own (V_PAIRS on): on the rest it
; is the palette's.
;
        .8086
        INCLUDE vgatab.inc

W       =       320
LINES   =       200 - V_CLIP
SKY     =       0FFh
NEW     =       0FEh
F_BAND  =       1
F_KERB  =       2                       ; white
F_DASH  =       4
F_LINE  =       8                       ; the line across the road,
F_ODD   =       16                      ;  its squares' other half
OWN0    =       2 * V_OWNROW            ; the player's car's lines
OWN1    =       2 * (V_OWNROW + V_OWNH)
MARGIN  =       256                     ; a picture may begin so far off the screen

; an object of eng.c's
O_X     =       0
O_LINE  =       2
O_AT    =       4
O_BASE  =       6
O_SEG   =       8
O_H     =       10
O_INKS  =       12
O_BIT   =       15                      ; 1, 2, 4: on the left, in the middle, on the right
O_SIDE  =       16                      ; that one's tables' place
SPANS   =       2 * LINES               ; (a table's size)

DGROUP  GROUP   CONST, CONST2, _DATA, _BSS
CONST   SEGMENT WORD PUBLIC 'DATA'
CONST   ENDS
CONST2  SEGMENT WORD PUBLIC 'DATA'
CONST2  ENDS
_DATA   SEGMENT WORD PUBLIC 'DATA'
flags   DB      F_DASH, 0, F_DASH + F_BAND, F_BAND      ; by the slice's low two bits
_DATA   ENDS
_BSS    SEGMENT WORD PUBLIC 'BSS'
x_f     DB      ?                       ; rows: the middle's 256ths
k_fl    DB      ?                       ;  the row's flags
y_lo    DW      ?                       ;  the lift, in 65536ths of a line
y_hi    DW      ?
dy_lo   DW      ?
dy_hi   DW      ?
ground  DB      ?                       ; the line's colours
tar     DB      ?
kc      DB      ?
line    DW      ?                       ; twice the line
mid     DW      ?
half    DW      ?
ll      DW      ?                       ; the road on the line: its kerbs' far edges,
lr      DW      ?                       ;  its edge lines' near ones
rl      DW      ?
rr      DW      ?
oll     DW      ?                       ; ...and as it was
olr     DW      ?
orl     DW      ?
orr     DW      ?
side    DW      ?
bit     DB      ?
count   DW      ?
; What of the line is put together in memory, or stays, from the left: each
; from and to where, and 1 if it is put together. (A last one is at W.)
CUT     =       6
cuts    DW      4 * 3 DUP (?)
cuts_at DW      ?                       ; past the last
d_abs   DW      ?
near_at DW      ?                       ; the first of the pictures whose feet are no higher than the line
far_end DW      ?                       ; past the last but the player's
ba      DW      ?                       ; buf is being made from ba up to bb
bb      DW      ?
sq      DW      ?
left    DW      ?
tint    DB      ?
yy      DW      ?
e_at    DW      ?                       ; a line's changes of colour: the first,
e_end   DW      ?                       ;  past the last
buf     DB      W + 2 * MARGIN DUP (?)
_BSS    ENDS

        EXTRN   _eye:WORD, _eye_f:BYTE, _road_slices:WORD, _e_track:WORD, _e_lat:BYTE, _e_dusk:BYTE
        EXTRN   _n_rf:WORD, _l_rf:WORD, _n_mid:WORD, _l_mid:WORD
        EXTRN   _n_dl:WORD, _n_dr:WORD, _l_dl:WORD, _l_dr:WORD
        EXTRN   _l_band:BYTE, _dac_line:BYTE, _dac_n:BYTE, _row_line:WORD, _row_mid:WORD
        EXTRN   _shift_h:WORD, _shift_c:WORD, _was_h:WORD, _was_c:WORD, _move_h:WORD, _move_c:WORD
        EXTRN   _know_sky:BYTE, _whole_h:BYTE, _whole_c:BYTE
        EXTRN   _own_l:WORD, _own_r:WORD, _old_l:WORD, _old_r:WORD, _own_hole:BYTE, _own_new:BYTE, _own_turn:WORD
        EXTRN   _inks:BYTE, _order:WORD, _obj_n:WORD
        EXTRN   _v_z:WORD, _v_hw:BYTE, _v_out:BYTE, _v_in:BYTE, _v_edge:BYTE, _v_dash:BYTE
        EXTRN   _v_ddx:WORD, _v_ddy:WORD, _v_edges:WORD, _v_edge_at:WORD, _v_edge_n:BYTE, _v_shade:BYTE, _v_sun:BYTE
        EXTRN   _v_turn:BYTE, _pics:BYTE

_TEXT   SEGMENT BYTE PUBLIC 'CODE'
        ASSUME  CS:_TEXT, DS:DGROUP, SS:DGROUP

; ---- the rows of road, from the nearest: where each is across and which
; of the screen's lines show it (look.Build, and VgaPicture's first part)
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
        mov     _dac_n, al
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
        cmp     si, 2 * V_PAIRS
        jae     fl_put
        mov     di, si                  ; the band is the palette's
        shr     di, 1
        mov     cl, ah
        and     cl, F_BAND
        sub     ah, cl
        cmp     cl, _l_band[di]
        je      fl_put
        mov     _l_band[di], cl
        mov     cl, _dac_n
        xor     ch, ch
        mov     di, cx
        mov     _dac_line[di], al
        inc     _dac_n
fl_put: mov     _n_rf[si], ax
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
        cmp     di, 2 * V_PAIRS
        jae     rw_put
        mov     bx, di
        shr     bx, 1
        and     ah, F_BAND              ; its colours are the palette's
        cmp     ah, _l_band[bx]
        je      rw_same
        mov     _l_band[bx], ah
        mov     al, bl
        mov     bl, _dac_n
        xor     bh, bh
        mov     _dac_line[bx], al
        inc     _dac_n
        mov     ax, si
        shr     ax, 1
rw_same:
        mov     ah, k_fl
        and     ah, NOT F_BAND
rw_put: mov     _n_rf[di], ax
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

; ---- the lines each picture is on, and between which columns (n_dl, n_dr,
; the left ones', the middle ones' and the right ones' apart: a table each),
; with a bit in the line's pics for each of the three
        PUBLIC  spans_
spans_  PROC    NEAR
        push    bp
        mov     cx, _obj_n
        mov     si, OFFSET DGROUP:_order
        or      cx, cx
        jnz     sp_obj
        pop     bp
        ret
sp_obj: push    cx
        push    si
        mov     di, [si]
        mov     cx, [di + O_H]
        mov     count, cx
        mov     bp, [di + O_X]
        mov     bx, [di + O_LINE]
        add     bx, cx
        shl     bx, 1                   ; twice the line over its top
        mov     si, [di + O_AT]
        mov     dx, [di + O_BASE]
        mov     es, [di + O_SEG]
        mov     ax, [di + O_SIDE]
        mov     side, ax
        mov     al, [di + O_BIT]
        mov     bit, al
sp_line:
        dec     bx
        dec     bx
        cmp     bx, 2 * LINES
        jae     sp_next
        mov     di, es:[si]
        add     di, dx
        mov     ax, es:[di]             ; AL where it begins, AH where it ends
        cmp     al, ah
        je      sp_next
        mov     di, ax
        xor     ah, ah
        add     ax, bp                  ; AX from
        xchg    ax, di
        mov     al, ah
        xor     ah, ah
        add     ax, bp                  ; AX to, DI from
        cmp     ax, 0
        jle     sp_next
        cmp     di, W
        jge     sp_next
        or      di, di
        jns     sp_l
        xor     di, di
sp_l:   cmp     ax, W
        jle     sp_r
        mov     ax, W
sp_r:   push    bx
        shr     bx, 1
        mov     cl, bit
        test    _pics[bx], cl
        jnz     sp_old
        or      _pics[bx], cl
        pop     bx
        push    bx
        add     bx, side
        mov     _n_dl[bx], di
        mov     _n_dr[bx], ax
        jmp     short sp_done
sp_old: pop     bx
        push    bx
        add     bx, side
        cmp     di, _n_dl[bx]
        jge     sp_o1
        mov     _n_dl[bx], di
sp_o1:  cmp     ax, _n_dr[bx]
        jle     sp_done
        mov     _n_dr[bx], ax
sp_done:
        pop     bx
sp_next:
        inc     si
        inc     si
        dec     count
        jnz     sp_line
        pop     si
        pop     cx
        inc     si
        inc     si
        dec     cx
        jz      sp_out
        jmp     sp_obj
sp_out: pop     bp
        ret
spans_  ENDP

; ---- fills: columns DI up to CX in AL, on the line at BP
; (they change AX CX DI, and the second DX)
FAST    MACRO                           ; all of it on the screen
        LOCAL   no
        sub     cx, di
        jle     no
        add     di, bp
        mov     ah, al
        shr     cx, 1
        rep     stosw
        adc     cx, cx
        rep     stosb
no:
        ENDM

SLOW    MACRO                           ; what is on the screen, less the cut
        call    fill_cut
        ENDM

        PUBLIC  fill_cut
fill_cut PROC   NEAR
        or      di, di
        jns     fc_1
        xor     di, di
fc_1:   cmp     cx, W
        jle     fc_2
        mov     cx, W
fc_2:   cmp     cx, di
        jle     fc_x
        cmp     cuts_at, OFFSET DGROUP:cuts
        je      fc_all
        push    si
        mov     si, OFFSET DGROUP:cuts
fc_cut: cmp     cx, [si]
        jle     fc_rest
        cmp     di, [si]
        jge     fc_3
        push    cx                      ; before the cut
        push    di
        mov     cx, [si]
        FAST
        pop     di
        pop     cx
fc_3:   cmp     di, [si + 2]
        jge     fc_4
        mov     di, [si + 2]            ; and on after it
        cmp     di, cx
        jge     fc_out
fc_4:   add     si, CUT
        cmp     si, cuts_at
        jb      fc_cut
fc_rest:
        pop     si
fc_all: FAST
fc_x:   ret
fc_out: pop     si
        ret
fill_cut ENDP

; ---- a line of road that was road: what has moved
MOVED   MACRO   FILL            ; (another row's than it was: a crest)
        LOCAL   d3, d4, g1, g2, t1, t2, nodash, kerbs
        mov     si, _l_rf[bx]
        ; the dash that was, where there is road now
        test    byte ptr _l_rf[bx + 1], F_DASH
        jz      nodash
        mov     ax, si
        xor     ah, ah
        mov     si, ax
        mov     al, _v_dash[si]
        mov     di, _l_mid[bx]
        mov     cx, ax
        shr     ax, 1
        sub     di, ax
        add     cx, di
        cmp     di, lr
        jge     d3
        mov     di, lr
d3:     cmp     cx, rl
        jle     d4
        mov     cx, rl
d4:     mov     al, tar
        FILL
nodash: ; the ground it has left on the left
        mov     di, oll
        mov     cx, ll
        cmp     cx, orr
        jle     g1
        mov     cx, orr
g1:     mov     al, ground
        FILL
        mov     di, lr                  ; the road
        mov     cx, olr
        cmp     cx, rl
        jle     t1
        mov     cx, rl
t1:     mov     al, tar
        FILL
        mov     di, orl
        mov     cx, rl
        cmp     di, lr
        jge     t2
        mov     di, lr
t2:     mov     al, tar
        FILL
        mov     cx, orr                 ; the ground on the right
        mov     di, rr
        cmp     di, oll
        jge     g2
        mov     di, oll
g2:     mov     al, ground
        FILL
        test    byte ptr _n_rf[bx + 1], F_DASH
        jz      kerbs
        call    dash_at
        mov     al, INK_WHITE
        FILL
kerbs:  mov     di, ll
        mov     cx, mid
        sub     cx, half
        push    cx
        mov     al, kc
        FILL
        pop     di
        mov     cx, lr
        mov     al, INK_WHITE
        FILL
        mov     di, rl
        mov     cx, mid
        add     cx, half
        push    cx
        mov     al, INK_WHITE
        FILL
        pop     di
        mov     cx, rr
        mov     al, kc
        FILL
        ENDM

; DI up to CX the dash of the line
        PUBLIC  dash_at
dash_at PROC    NEAR
        mov     al, byte ptr _n_rf[bx]
        xor     ah, ah
        mov     si, ax
        mov     al, _v_dash[si]
        mov     di, mid
        mov     cx, ax
        shr     ax, 1
        sub     di, ax
        add     cx, di
        ret
dash_at ENDP

        PUBLIC  move_cut
move_cut PROC   NEAR
        MOVED   SLOW
        ret
move_cut ENDP

; The same row as it was, on a line that is all on the screen and has no
; pictures (F is FAST), or not (SLOW): each of the places where its colour
; changes has gone AX columns (not 0), and left the one or the other colour
; behind it: in order from the right as they go right, else from the left.
;   DX the column the middle was at (and the line's first byte: FAST)
EDGE    MACRO   SIGN, TABLE, COLOUR, F, BACK
        LOCAL   no
        mov     al, TABLE[si]
        xor     ah, ah
        mov     di, dx
        SIGN    di, ax
IF BACK
        sub     di, d_abs
ENDIF
        mov     al, COLOUR
IFIDN <F>, <FAST>
        mov     cx, d_abs
        rep     stosb
ELSE
        mov     cx, di
        add     cx, d_abs
        call    fill_cut
ENDIF
        ENDM
; (the dash's two: its left end is half its width to the left, rounded down)
DASHES  MACRO   F, BACK
        LOCAL   no
        test    byte ptr _n_rf[bx + 1], F_DASH
        jz      no
        test    byte ptr _l_rf[bx + 1], F_DASH
        jz      no
        mov     al, _v_dash[si]
        xor     ah, ah
        or      al, al
        jz      no
        mov     di, dx
        mov     cx, ax
        shr     ax, 1
        sub     di, ax                  ; DI its left end, CX its width
IF BACK
        sub     di, d_abs
        push    di
        push    cx
        mov     al, INK_WHITE
        STRIP   F
        pop     cx
        pop     di
        add     di, cx
        mov     al, tar
        STRIP   F
ELSE
        push    di
        add     di, cx
        mov     al, INK_WHITE
        STRIP   F
        pop     di
        mov     al, tar
        STRIP   F
ENDIF
no:
        ENDM
STRIP   MACRO   F                       ; d_abs columns from DI in AL
IFIDN <F>, <FAST>
        mov     cx, d_abs
        rep     stosb
ELSE
        mov     cx, di
        add     cx, d_abs
        call    fill_cut
ENDIF
        ENDM
SHIFTED MACRO   F, DASH                 ; (1: its dash too)
        LOCAL   lefts, fin
        or      ax, ax
        js      lefts
        mov     d_abs, ax
        EDGE    add, _v_out, kc, F, 0
        EDGE    add, _v_hw, INK_WHITE, F, 0
        EDGE    add, _v_in, tar, F, 0
IF DASH
        DASHES  F, 0
ENDIF
        EDGE    sub, _v_in, INK_WHITE, F, 0
        EDGE    sub, _v_hw, kc, F, 0
        EDGE    sub, _v_out, ground, F, 0
        jmp     fin
lefts:  neg     ax
        mov     d_abs, ax
        EDGE    sub, _v_out, kc, F, 1
        EDGE    sub, _v_hw, INK_WHITE, F, 1
        EDGE    sub, _v_in, tar, F, 1
IF DASH
        DASHES  F, 1
ENDIF
        EDGE    add, _v_in, INK_WHITE, F, 1
        EDGE    add, _v_hw, kc, F, 1
        EDGE    add, _v_out, ground, F, 1
fin:
        ENDM

shift_cut PROC  NEAR
        SHIFTED SLOW, 1
        ret
shift_cut ENDP

; the dash's ends alone (d_abs is as the edges left it)
shift_dash PROC NEAR
        cmp     dx, mid
        jg      sd_left
        DASHES  SLOW, 0
        ret
sd_left:
        DASHES  SLOW, 1
        ret
shift_dash ENDP

; CF: a cut is on the way of the road's kerbs or edge lines, as they go from
; the column DX to mid, or they go too far to be drawn apart from the dash
; (kept: BX DX SI)
apart   PROC    NEAR
        push    bp
        push    bx
        mov     bx, dx                  ; BX up to BP: where the middle goes
        mov     bp, mid
        cmp     bx, bp
        jle     ap_1
        xchg    bx, bp
ap_1:   mov     al, _v_in[si]           ; (so far that the dash would be in the edges' way?)
        sub     al, _v_dash[si]
        xor     ah, ah
        mov     cx, bp
        sub     cx, bx
        cmp     cx, ax
        jge     ap_no
        mov     di, OFFSET DGROUP:cuts
ap_cut: mov     al, _v_out[si]
        xor     ah, ah
        mov     cx, bx
        sub     cx, ax
        cmp     [di + 2], cx            ; left of it all?
        jle     ap_ok
        mov     cx, bp
        add     cx, ax
        cmp     [di], cx                ; right of it all?
        jge     ap_ok
        mov     al, _v_in[si]
        mov     cx, bp
        sub     cx, ax
        cmp     [di], cx                ; on the road, between its edge lines?
        jl      ap_no
        mov     cx, bx
        add     cx, ax
        cmp     [di + 2], cx
        jg      ap_no
ap_ok:  add     di, CUT
        cmp     di, cuts_at
        jb      ap_cut
        clc
        pop     bx
        pop     bp
        ret
ap_no:  stc
        pop     bx
        pop     bp
        ret
apart   ENDP

; What has changed of a line on the same row besides its place: a dash come
; or gone (SI the row, AL the flags that differ)
CHANGED MACRO   F
        LOCAL   kerb, white, d1, d2, fin
        test    al, F_DASH
        jz      kerb
        push    ax
        test    byte ptr _n_rf[bx + 1], F_DASH
        jnz     white
        mov     al, _v_dash[si]         ; gone: where it was, as far as there is road
        xor     ah, ah
        mov     di, _l_mid[bx]
        mov     cx, ax
        shr     ax, 1
        sub     di, ax
        add     cx, di
        mov     al, _v_in[si]
        xor     ah, ah
        mov     dx, mid
        sub     dx, ax
        cmp     di, dx
        jge     d1
        mov     di, dx
d1:     add     dx, ax
        add     dx, ax
        cmp     cx, dx
        jle     d2
        mov     cx, dx
d2:     mov     al, tar
        F
        pop     ax
        jmp     short kerb
white:  call    dash_at
        mov     al, INK_WHITE
        F
        pop     ax
kerb:   test    al, F_KERB
        jz      fin
        mov     al, _v_out[si]
        xor     ah, ah
        mov     di, mid
        mov     cx, di
        sub     di, ax
        sub     cx, half
        mov     al, kc
        F
        mov     al, _v_out[si]
        xor     ah, ah
        mov     cx, mid
        mov     di, cx
        add     cx, ax
        add     di, half
        mov     al, kc
        F
fin:
        ENDM

change_cut PROC NEAR
        CHANGED SLOW
        ret
change_cut ENDP

; the line's colours, its middle and its half width (BX the line, SI its row)
        PUBLIC  colours
colours PROC    NEAR
        mov     al, byte ptr _n_rf[bx]
        xor     ah, ah
        mov     si, ax
        mov     al, _v_hw[si]
        mov     half, ax
        mov     ax, _n_mid[bx]
        mov     mid, ax
        mov     ah, byte ptr _n_rf[bx + 1]
        mov     al, INK_RED
        test    ah, F_KERB
        jz      cl_k
        mov     al, INK_WHITE
cl_k:   mov     kc, al
        mov     al, bl
        inc     al
        cmp     bx, 2 * V_PAIRS
        jb      cl_own
        and     ah, F_BAND
        mov     al, INK_FLATG
        add     al, ah
        mov     ground, al
        add     al, INK_FLATR - INK_FLATG
        mov     tar, al
        ret
cl_own: mov     ground, al
        inc     al
        mov     tar, al
        ret
colours ENDP

; ---- the drawing: every line, from the lowest
        PUBLIC  lines_
lines_  PROC    NEAR
        push    bp
        cld
        mov     ax, 0A000h
        mov     es, ax
        mov     bp, 199 * W
        mov     ax, _obj_n
        shl     ax, 1
        add     ax, OFFSET DGROUP:_order
        mov     far_end, ax
        mov     near_at, ax
        xor     bx, bx
ln_line:
        mov     line, bx
        mov     cuts_at, OFFSET DGROUP:cuts
        cmp     bx, OWN1                ; the player's car
        jae     ln_pc
        cmp     bx, OWN0
        jae     ln_cuts
ln_pc:  mov     si, bx
        shr     si, 1
        cmp     _pics[si], 0            ; where pictures are, or were
        je      ln_cut
ln_cuts:
        call    find_cuts
ln_cut: cmp     bx, 2 * V_TOP
        jae     ln_sky
        mov     ax, _n_rf[bx]
        cmp     al, SKY
        jne     ln_road
ln_sky: call    sky_line
        jmp     ln_next
ln_all: xor     ax, ax                  ; all of the line
        mov     dx, W
        call    compose
        jmp     ln_keep
ln_road:
        mov     cx, _l_rf[bx]
        cmp     cl, NEW
        jae     ln_all
        mov     dh, ah
        or      dh, ch
        test    dh, F_LINE
        jnz     ln_all
        cmp     ax, cx
        jne     ln_moved
        mov     dx, _n_mid[bx]
        cmp     dx, _l_mid[bx]
        jne     ln_moved
        jmp     ln_still
ln_moved:
        cmp     bx, 2 * V_PAIRS
        jb      ln_mv
        xor     ch, ah                  ; (a line with no colours of its own, its band another)
        test    ch, F_BAND
        jnz     ln_all
ln_mv:  call    colours
        mov     al, byte ptr _l_rf[bx]
        cmp     al, byte ptr _n_rf[bx]
        je      ln_same
        jmp     ln_other
ln_same:                                ; the same row: is all of it on the screen, and no picture there?
        mov     dx, _l_mid[bx]
        mov     al, _v_out[si]
        xor     ah, ah
        mov     cx, mid
        cmp     cx, ax
        jl      ln_slow
        cmp     dx, ax
        jl      ln_slow
        mov     di, W
        sub     di, ax
        cmp     cx, di
        jg      ln_slow
        cmp     dx, di
        jg      ln_slow
        cmp     cuts_at, OFFSET DGROUP:cuts
        je      ln_fast
        call    apart
        jc      ln_slow
        mov     ax, mid                 ; the edges at once, what is between them with care
        sub     ax, dx
        jz      ln_ss
        add     dx, bp
        push    dx
        SHIFTED FAST, 0
        pop     dx
        sub     dx, bp
        jmp     ln_dash
ln_fast:
        mov     ax, cx
        sub     ax, dx
        jz      ln_sf
        add     dx, bp
        SHIFTED FAST, 1
ln_sf:  mov     al, byte ptr _n_rf[bx + 1]
        xor     al, byte ptr _l_rf[bx + 1]
        jz      ln_keep
        CHANGED FAST
        jmp     ln_keep
ln_dash:
        call    shift_dash
        jmp     short ln_ss
ln_slow:
        mov     ax, mid
        sub     ax, dx
        jz      ln_ss
        call    shift_cut
ln_ss:  mov     al, byte ptr _n_rf[bx + 1]
        xor     al, byte ptr _l_rf[bx + 1]
        jz      ln_still
        call    change_cut
        jmp     ln_still
ln_other:
        ; the road's four places, and the four it had
        xor     dh, dh
        mov     ax, mid
        mov     dl, _v_out[si]
        mov     cx, ax
        sub     cx, dx
        mov     ll, cx
        mov     di, ax
        add     di, dx
        mov     rr, di
        mov     dl, _v_in[si]
        sub     ax, dx
        mov     lr, ax
        add     ax, dx
        add     ax, dx
        mov     rl, ax
        mov     al, byte ptr _l_rf[bx]
        xor     ah, ah
        mov     si, ax
        mov     ax, _l_mid[bx]
        mov     dl, _v_in[si]
        sub     ax, dx
        mov     olr, ax
        add     ax, dx
        add     ax, dx
        mov     orl, ax
        sub     ax, dx
        mov     dl, _v_out[si]
        mov     si, ax
        sub     ax, dx
        mov     oll, ax
        add     si, dx
        mov     orr, si
        call    move_cut
ln_still:
        call    ln_pics
ln_keep:
        mov     ax, _n_mid[bx]
        mov     _l_mid[bx], ax
ln_next:
        cmp     bx, 2 * V_TOP
        jae     ln_n2
        mov     ax, _n_rf[bx]
        mov     _l_rf[bx], ax
ln_n2:  sub     bp, W
        inc     bx
        inc     bx
        cmp     bx, 2 * LINES
        jae     ln_done
        jmp     ln_line
ln_done:
        cmp     _know_sky, 0            ; (the words' lines, once)
        jne     ln_x
        mov     cuts_at, OFFSET DGROUP:cuts
ln_top: mov     line, bx
        xor     ax, ax
        mov     dx, W
        call    compose
        sub     bp, W
        inc     bx
        inc     bx
        cmp     bx, 2 * 200
        jb      ln_top
ln_x:   pop     bp
        ret
lines_  ENDP

; The line's cuts: of each of the three (left, middle, right) where there
; are pictures or were, and with the middle one the player's car. What is
; now is the next picture's `was'.
        PUBLIC  find_cuts
find_cuts PROC  NEAR
        mov     si, bx
        shr     si, 1
        mov     al, _pics[si]
        push    ax
        mov     cl, 4
        shl     al, cl                  ; (the high four: those that were)
        mov     _pics[si], al
        pop     ax
        mov     di, bx
        call    a_cut                   ; the left ones'
        add     di, SPANS
        shr     al, 1
        cmp     bx, OWN0
        jb      ct_mid
        cmp     bx, OWN1
        jae     ct_mid
        call    own_cut
        jmp     short ct_right
ct_mid: call    a_cut
ct_right:
        add     di, SPANS
        shr     al, 1
        ; (falls through)
a_cut:                                  ; AL bit 0: there are, bit 4: there were; DI the tables' place
        test    al, 11h
        jz      ac_x
        call    both
        mov     ah, 1
add_cut:                                ; DX up to CX, put together or not (AH)
        mov     si, cuts_at
ac_1:   cmp     si, OFFSET DGROUP:cuts
        je      ac_put
        cmp     dx, [si - CUT + 2]      ; over the one before: one of the two
        jge     ac_put
        sub     si, CUT
        mov     ah, 1
        cmp     dx, [si]
        jle     ac_2
        mov     dx, [si]
ac_2:   cmp     cx, [si + 2]
        jge     ac_1
        mov     cx, [si + 2]
        jmp     ac_1
ac_put: mov     [si], dx
        mov     [si + 2], cx
        mov     [si + 4], ah
        add     si, CUT
        mov     cuts_at, si
ac_x:   ret
find_cuts ENDP

; DX up to CX where there are some and there were (AL as above); what is now
; is what was
both    PROC    NEAR
        test    al, 1
        jz      bo_was
        mov     dx, _n_dl[di]
        mov     cx, _n_dr[di]
        test    al, 10h
        jz      bo_now
        push    dx
        push    cx
        cmp     dx, _l_dl[di]
        jle     bo_1
        mov     dx, _l_dl[di]
bo_1:   cmp     cx, _l_dr[di]
        jge     bo_2
        mov     cx, _l_dr[di]
bo_2:   pop     _l_dr[di]
        pop     _l_dl[di]
        ret
bo_now: mov     _l_dl[di], dx
        mov     _l_dr[di], cx
        ret
bo_was: mov     dx, _l_dl[di]
        mov     cx, _l_dr[di]
        ret
both    ENDP

; the middle ones' with the player's car, on a line of its
own_cut PROC    NEAR
        mov     si, bx
        sub     si, OWN0
        test    al, 11h
        jz      oc_none
        call    both
        jmp     short oc_with
oc_none:
        mov     dx, _own_l[si]
        mov     cx, _own_r[si]
        mov     ah, 0
        cmp     _own_new, 2
        jne     add_cut                 ; alone, and as it was: it stays
oc_with:
        cmp     dx, _own_l[si]
        jle     oc_1
        mov     dx, _own_l[si]
oc_1:   cmp     cx, _own_r[si]
        jge     oc_2
        mov     cx, _own_r[si]
oc_2:   mov     ah, 1
        cmp     _own_new, 2
        jne     oc_x
        cmp     _old_r[si], 0
        je      oc_x
        cmp     dx, _old_l[si]
        jle     oc_3
        mov     dx, _old_l[si]
oc_3:   cmp     cx, _old_r[si]
        jge     oc_x
        mov     cx, _old_r[si]
oc_x:   jmp     add_cut
own_cut ENDP

; what stands on the line, put together; the player's car, where it stays,
; has its tyres turned
        PUBLIC  ln_pics
ln_pics PROC    NEAR
        mov     si, OFFSET DGROUP:cuts
lp_cut: cmp     si, cuts_at
        je      lp_x
        cmp     byte ptr [si + 4], 0
        jne     lp_make
        mov     di, bx
        sub     di, OWN0
        shr     di, 1
        cmp     _own_hole[di], 0
        jne     lp_make
        cmp     _own_new, 0
        je      lp_next
        push    si
        call    turn
        pop     si
        jmp     short lp_next
lp_make:
        mov     ax, [si]
        mov     dx, [si + 2]
        push    si
        call    compose
        pop     si
lp_next:
        add     si, CUT
        jmp     lp_cut
lp_x:   ret
ln_pics ENDP

turn    PROC    NEAR                    ; the tyres, on the car's line DI
        mov     si, V_OWNH - 1
        sub     si, di
        shl     si, 1
        add     si, _own_turn
        mov     si, word ptr _v_turn[si]
        or      si, si
        jz      lt_x
        add     si, OFFSET DGROUP:_v_turn
        mov     di, bp
        add     di, W / 2 - V_OWNW / 2
        xor     ah, ah
        xor     ch, ch
lt_run: lodsb
        or      al, al
        jz      lt_x
        mov     cl, al
        lodsb
        add     di, ax
        lodsb
        rep     stosb
        jmp     lt_run
lt_x:   ret
turn    ENDP

; ---- a line put together in buf, from column AX up to DX, and copied
        PUBLIC  compose
compose PROC    NEAR
        mov     ba, ax
        mov     bb, dx
        push    ds
        pop     es
        cmp     bx, 2 * V_TOP
        jae     co_sky
        cmp     byte ptr _n_rf[bx], SKY
        je      co_sky
        call    colours
        call    road_buf
        jmp     short co_pics
        PUBLIC  co_sky, co_pics, co_run, co_copy, co_end, ln_mv, ln_slow, ln_moved, ln_other, ln_keep, apart, shift_dash, shift_cut, change_cut, turn, own_cut, a_cut, both
co_sky: call    sky_buf
co_pics:
        mov     bx, line
        cmp     bx, 2 * LINES
        jae     co_copy
        mov     si, near_at             ; the pictures, the farthest first, then the player's: those
        mov     ax, bx                  ;  whose feet are no higher than this (they only come nearer in
        shr     ax, 1                   ;  order, and the lines go up)
co_from:
        cmp     si, OFFSET DGROUP:_order
        je      co_n
        mov     di, [si - 2]
        cmp     [di + O_LINE], ax
        ja      co_n
        dec     si
        dec     si
        jmp     co_from
co_n:   mov     near_at, si
        mov     cx, far_end
        cmp     bx, OWN0
        jb      co_n1
        cmp     bx, OWN1
        jae     co_n1
        inc     cx
        inc     cx
co_n1:  sub     cx, si
        shr     cx, 1
        jcxz    co_copy
        mov     bx, ax
co_obj: mov     di, [si]
        inc     si
        inc     si
        mov     ax, bx
        sub     ax, [di + O_LINE]
        cmp     ax, [di + O_H]
        jb      co_on
        loop    co_obj
        jmp     short co_copy
co_on:  push    bx
        push    cx
        push    si
        mov     bx, [di + O_H]          ; its line: they are kept from the top
        dec     bx
        sub     bx, ax
        shl     bx, 1
        add     bx, [di + O_AT]
        mov     ax, [di + O_INKS]
        mov     word ptr _inks[INK_B], ax
        mov     si, [di + O_BASE]
        mov     ax, [di + O_X]
        mov     ds, [di + O_SEG]
        ASSUME  DS:NOTHING
        add     si, [bx]
        mov     di, ax
        xor     ah, ah
        lodsb
        add     di, ax
        add     di, OFFSET DGROUP:buf + MARGIN
        inc     si
        mov     bx, OFFSET DGROUP:_inks
        xor     ch, ch
co_run: lodsb
        or      al, al
        jz      co_end
        mov     cl, al
        lodsb
        cmp     al, INK_FIRST
        jb      co_ink
        rep     stosb
        jmp     co_run
co_ink: or      al, al
        jz      co_gap
        xlat    byte ptr ss:[bx]
        rep     stosb
        jmp     co_run
co_gap: add     di, cx
        jmp     co_run
co_end: push    ss
        pop     ds
        ASSUME  DS:DGROUP
        pop     si
        pop     cx
        pop     bx
        loop    co_obj
co_copy:
        mov     ax, 0A000h
        mov     es, ax
        mov     si, ba
        mov     cx, bb
        sub     cx, si
        mov     di, bp
        add     di, si
        add     si, OFFSET DGROUP:buf + MARGIN
        shr     cx, 1
        rep     movsw
        adc     cx, cx
        rep     movsb
        mov     bx, line
        ret
compose ENDP

; columns DI up to CX of buf in AL, as far as it is being made
        PUBLIC  bfill
bfill   PROC    NEAR
        cmp     di, ba
        jge     bf_1
        mov     di, ba
bf_1:   cmp     cx, bb
        jle     bf_2
        mov     cx, bb
bf_2:   sub     cx, di
        jle     bf_x
        add     di, OFFSET DGROUP:buf + MARGIN
        mov     ah, al
        shr     cx, 1
        rep     stosw
        adc     cx, cx
        rep     stosb
bf_x:   ret
bfill   ENDP

; a line of road in buf (colours' numbers; SI its row)
        PUBLIC  road_buf
road_buf PROC   NEAR
        mov     al, _v_out[si]
        xor     ah, ah
        mov     di, mid
        mov     cx, di
        sub     di, ax
        add     cx, ax
        cmp     di, bb                  ; (beside the road: the ground alone)
        jge     rb_side
        cmp     cx, ba
        jle     rb_side
        mov     al, _v_in[si]
        mov     di, mid
        mov     cx, di
        sub     di, ax
        add     cx, ax
        cmp     ba, di                  ; (on it: no kerbs)
        jl      rb_all
        cmp     bb, cx
        jg      rb_all
        mov     di, ba
        mov     cx, bb
        mov     al, tar
        call    bfill
        jmp     rb_marks
rb_side:
        mov     di, ba
        mov     cx, bb
        mov     al, ground
        jmp     bfill
rb_all: mov     di, ba
        mov     cx, bb
        mov     al, ground
        call    bfill
        mov     al, _v_out[si]
        xor     ah, ah
        mov     di, mid
        mov     cx, di
        sub     di, ax
        add     cx, ax
        mov     al, kc
        call    bfill
        mov     di, mid
        mov     cx, di
        sub     di, half
        add     cx, half
        mov     al, INK_WHITE
        call    bfill
        mov     al, _v_in[si]
        xor     ah, ah
        mov     di, mid
        mov     cx, di
        sub     di, ax
        add     cx, ax
        mov     al, tar
        call    bfill
rb_marks:
        mov     al, byte ptr _n_rf[bx + 1]
        test    al, F_LINE
        jnz     rb_line
        test    al, F_DASH
        jz      rb_x
        call    dash_at
        mov     al, INK_WHITE
        call    bfill
rb_x:   ret
; The line: twelve squares across, every other one white: square n ends at
; ((n + 1) * half + 5) / 6 from the left
rb_line:
        mov     dl, 0                   ; DL: this one is white
        test    al, F_ODD
        jnz     rl_1
        inc     dl
rl_1:   mov     sq, 1
        mov     left, 0
        push    bx
rl_sq:  mov     ax, sq
        push    dx
        mul     half
        add     ax, 5
        xor     dx, dx
        mov     bx, 6
        div     bx
        pop     dx
        mov     bx, ax                  ; BX its end
        or      dl, dl
        jz      rl_next
        mov     di, left
        mov     al, _v_edge[si]
        xor     ah, ah
        cmp     di, ax
        jge     rl_2
        mov     di, ax
rl_2:   mov     cx, half
        shl     cx, 1
        sub     cx, ax
        cmp     cx, bx
        jle     rl_3
        mov     cx, bx
rl_3:   mov     ax, mid
        sub     ax, half
        add     di, ax
        add     cx, ax
        mov     al, INK_WHITE
        call    bfill
rl_next:
        mov     left, bx
        xor     dl, 1
        inc     sq
        cmp     sq, 12
        jbe     rl_sq
        pop     bx
        ret
road_buf ENDP

; ---- over the road
; which of the line's changes are at hand: SI the first, e_end past the
; last, and CF: there are none
        PUBLIC  edges
edges   PROC    NEAR
        mov     si, yy
        mov     cl, _v_edge_n[si]
        or      cl, cl
        jz      ed_no
        xor     ch, ch
        shl     si, 1
        mov     si, _v_edge_at[si]
        shl     si, 1
        shl     si, 1
        add     si, OFFSET DGROUP:_v_edges
        mov     e_at, si
        shl     cx, 1
        shl     cx, 1
        add     cx, si
        mov     e_end, cx
        clc
        ret
ed_no:  stc
        ret
edges   ENDP

; a line over the road, in buf (BX the line)
        PUBLIC  sky_buf
sky_buf PROC    NEAR
        mov     ax, 199
        shr     bx, 1
        sub     ax, bx
        mov     yy, ax
        mov     si, ax
        cmp     ax, V_HILLY
        mov     al, INK_FAR2
        jb      sb_sky
        mov     di, ba
        mov     cx, bb
        jmp     bfill
sb_sky: mov     al, _v_shade[si]
        mov     di, ba
        mov     cx, bb
        call    bfill
        cmp     _e_dusk, 0
        je      sb_edges
        mov     al, _v_sun[si]
        or      al, al
        jz      sb_edges
        xor     ah, ah
        mov     di, V_SUNX
        mov     cx, di
        sub     di, ax
        add     cx, ax
        mov     al, INK_SUN
        call    bfill
sb_edges:
        call    edges
        jc      sb_x
        mov     dx, _shift_h
        cmp     yy, V_HILLY - 40
        jae     sb_1
        mov     dx, _shift_c
sb_1:   add     dx, ba
        and     dx, 511                 ; DX the backdrop's place at ba
        mov     si, e_end               ; the last change at or before it, or the last of all
sb_2:   sub     si, 4
        cmp     [si], dx
        jbe     sb_3
        cmp     si, e_at
        ja      sb_2
        mov     si, e_end
        sub     si, 4
sb_3:   mov     bx, ba                  ; BX the column it has come to (begun where the change is)
        mov     ax, dx
        sub     ax, [si]
        and     ax, 511
        sub     bx, ax
sb_run: mov     al, [si + 2]
        mov     tint, al
        mov     dx, [si]
        add     si, 4
        cmp     si, e_end
        jb      sb_4
        mov     si, e_at
sb_4:   mov     cx, [si]                ; how far on the next is (itself: all the way round)
        sub     cx, dx
        and     cx, 511
        jnz     sb_5
        mov     cx, 512
sb_5:   mov     di, bx
        add     cx, di
        mov     bx, cx
        mov     al, tint
        or      al, al
        jz      sb_6
        call    bfill
sb_6:   cmp     bx, bb
        jl      sb_run
sb_x:   ret
sky_buf ENDP

; a line over the road: BX (line)
        PUBLIC  sky_line
sky_line PROC   NEAR
        mov     ax, 199
        mov     si, bx
        shr     si, 1
        sub     ax, si
        mov     yy, ax
        cmp     bx, 2 * V_TOP           ; is what is there known to be sky?
        jae     sl_high
        cmp     byte ptr _l_rf[bx], SKY
        jne     sl_all
        jmp     short sl_known
sl_high:
        cmp     _know_sky, 0
        je      sl_all
sl_known:
        cmp     ax, V_HILLY
        jae     sl_pics
        mov     si, ax
        cmp     _v_edge_n[si], 0
        je      sl_pics
        mov     cx, _was_h
        mov     dx, _move_h
        cmp     ax, V_HILLY - 40
        mov     al, _whole_h
        jae     sl_1
        mov     cx, _was_c
        mov     dx, _move_c
        mov     al, _whole_c
sl_1:   or      al, al
        jnz     sl_all
        or      dx, dx
        jz      sl_pics
        call    sky_moves
sl_pics:
        jmp     ln_pics
sl_all: xor     ax, ax
        mov     dx, W
        jmp     compose
sky_line ENDP

; The line's backdrop, DX on from CX: each place where its colour changes
; has gone so many pixels, and left the one or the other colour behind it.
        PUBLIC  sky_moves
sky_moves PROC  NEAR
        push    bx
        push    dx
        push    cx
        call    edges
        pop     ax                      ; (edges takes CX)
        pop     dx
        mov     left, dx
        or      dx, dx
        js      sm_back
        ; to the left: in order from the left, the first change at or past the left end
        mov     si, e_at
sm_1:   cmp     [si], ax
        jae     sm_2
        add     si, 4
        cmp     si, e_end
        jb      sm_1
        mov     si, e_at
sm_2:   mov     bx, ax
        mov     sq, si                  ; (where it began)
sm_run: mov     cx, [si]
        sub     cx, bx
        and     cx, 511                 ; where it was
        mov     di, cx
        sub     di, left
        cmp     di, W
        jge     sm_x
        mov     al, [si + 2]
        call    sky_fill
        add     si, 4
        cmp     si, e_end
        jb      sm_3
        mov     si, e_at
sm_3:   cmp     si, sq
        jne     sm_run
sm_x:   pop     bx
        ret
        ; to the right: in order from the right
sm_back:
        neg     left
        mov     bx, ax                  ; BX where the left end is now
        sub     bx, left
        and     bx, 511
        mov     si, e_end               ; the last change before it, and on down, round
sm_4:   sub     si, 4
        cmp     [si], bx
        jb      sm_5
        cmp     si, e_at
        ja      sm_4
        mov     si, e_end
        sub     si, 4
sm_5:   mov     sq, si
sm_run2:
        mov     cx, [si]
        sub     cx, bx
        and     cx, 511                 ; where it is
        mov     di, cx
        sub     di, left
        mov     dx, si
        cmp     si, e_at                ; what is to the left of it: the change before's
        ja      sm_6
        mov     si, e_end
sm_6:   sub     si, 4
        cmp     di, W
        jge     sm_7
        mov     al, [si + 2]
        call    sky_fill
sm_7:   cmp     si, sq
        jne     sm_run2
        pop     bx
        ret
sky_moves ENDP

; columns DI up to CX of the screen in AL, or the sky (0)
        PUBLIC  sky_fill
sky_fill PROC   NEAR
        or      al, al
        jz      sf_sky
        jmp     fill_cut
sf_sky: push    si
        mov     si, yy
        mov     al, _v_shade[si]
        cmp     _e_dusk, 0
        je      sf_1
        cmp     _v_sun[si], 0
        je      sf_1
        push    cx
        push    di
        call    fill_cut
        pop     di
        pop     cx
        mov     al, _v_sun[si]
        xor     ah, ah
        mov     dx, V_SUNX
        sub     dx, ax
        cmp     di, dx
        jge     sf_2
        mov     di, dx
sf_2:   add     dx, ax
        add     dx, ax
        cmp     cx, dx
        jle     sf_3
        mov     cx, dx
sf_3:   mov     al, INK_SUN
sf_1:   pop     si
        jmp     fill_cut
sky_fill ENDP

_TEXT   ENDS
        END
