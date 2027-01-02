;
; drawa.asm -- F1VGA.EXE's words over the sky and its palette's changes
; (draw.c). 8086 only; C calls them through #pragma aux.
;
        .8086
        INCLUDE vgatab.inc

DGROUP  GROUP   CONST, _DATA, _BSS
CONST   SEGMENT WORD PUBLIC 'DATA'
CONST   ENDS
_DATA   SEGMENT WORD PUBLIC 'DATA'
_DATA   ENDS
_BSS    SEGMENT WORD PUBLIC 'BSS'
shades  DW      ?                       ; the lines' shades of sky
ink     DB      ?
lines   DB      ?
under   DB      ?                       ; the letter's line above, and its left neighbour's
under_l DB      ?
lefts   DW      ?
_BSS    ENDS

BLACK   =       INK_BLACK

_TEXT   SEGMENT BYTE PUBLIC 'CODE'
        ASSUME  CS:_TEXT, DS:DGROUP, SS:DGROUP

; hud_cell: DI the cell's offset, SI its letter's eight lines, BX its left
; neighbour's, DX the nine lines' shades, AX the ink
        PUBLIC  hud_cell_
hud_cell_ PROC  NEAR
        push    bp
        cld
        mov     lefts, bx
        mov     shades, dx
        mov     ink, al
        mov     ax, 0A000h
        mov     es, ax
        xor     ax, ax
        mov     word ptr under, ax
        mov     lines, 9
hc_line:
        mov     bx, shades
        inc     shades
        mov     ah, [bx]                ; AH the sky
        ; the shadow: the line above, a column right
        mov     dl, under
        mov     dh, under_l
        shr     dh, 1
        rcr     dl, 1                   ; DL: shadow (the neighbour's last column first)
        xor     dh, dh                  ; DH the letter's own line (none on the ninth)
        cmp     lines, 1
        je      hc_last
        mov     dh, [si]
        inc     si
        mov     bx, lefts
        inc     lefts
        mov     bl, [bx]
        mov     under, dh
        mov     under_l, bl
hc_last:
        mov     cx, 8
        mov     bh, ink
hc_px:  mov     al, ah
        shl     dl, 1
        jnc     hc_ns
        mov     al, BLACK
hc_ns:  shl     dh, 1
        jnc     hc_nl
        mov     al, bh
hc_nl:  stosb
        loop    hc_px
        add     di, 312
        dec     lines
        jnz     hc_line
        pop     bp
        ret
hud_cell_ ENDP

; dac_lines: SI the lines, DI each line's band (DGROUP, a byte a line), CX
; how many, BX the two bands' ground and tarmac, six bytes each. Line L's
; ground is colour 1 + 2 L, its tarmac the next.
        PUBLIC  dac_lines_
dac_lines_ PROC NEAR
        push    bp
        cld
        mov     bp, bx
        mov     dx, 3C8h
dl_line:
        lodsb
        xor     bx, bx
        mov     bl, al
        mov     ah, [bx + di]           ; its band
        shl     al, 1
        inc     al
        mov     bx, bp
        or      ah, ah
        jz      dl_first
        add     bx, 6
dl_first:
        out     dx, al
        inc     dx
        xchg    si, bx
        lodsb
        out     dx, al
        lodsb
        out     dx, al
        lodsb
        out     dx, al
        lodsb
        out     dx, al
        lodsb
        out     dx, al
        lodsb
        out     dx, al
        mov     si, bx
        dec     dx
        loop    dl_line
        pop     bp
        ret
dac_lines_ ENDP

_TEXT   ENDS
        END
