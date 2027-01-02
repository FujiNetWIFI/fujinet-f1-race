; a2.inc -- where the Apple II's assembly keeps its own, and its switches.
; (The zero page under $80 is the engine's between its calls' beginning and
; end only: a SmartPort card's own program uses some of it too.)
        .ifndef A2INC
A2INC   = 1

; ---- the engine's scratch ----
p       = $02                   ; a line of the screen, less the columns' eight
q       = $04
s       = $06
rf      = $08                   ; what the road is filled with: a byte a column
cl      = $0A                   ; the row's pieces: their columns,
cd      = $0B
cr      = $0C
kl      = $0D                   ; ...and where in their pages they are
kd      = $0E
kr      = $0F
row     = $10
sx      = $11                   ; ...in the page's own tables
m       = $12
st      = $13
t0      = $14
t1      = $15
t2      = $16
t3      = $17
fn      = $18
b       = $1A                   ; a car's livery's dots
d       = $1C                   ; a picture
c0      = $50                   ; the livery: this line's even column and odd, the other lines'
c1      = $51
c2      = $52
c3      = $53
n       = $54                   ; columns
h       = $55                   ; lines
cmi     = $56                   ; the column less the place in the picture
col     = $58
half    = $59
xl      = $5A                   ; the sums: the middle
xm      = $5B
xh      = $5C
dxl     = $5D                   ; the lean
dxm     = $5E
dxh     = $5F
dz      = $60
lat     = $62
hwk     = $63
cls     = $64
pad     = $66
i0      = $67
i1      = $68
i2      = $69
i3      = $6A
pgeor   = $6B                   ; the bits the page's lines' addresses differ by from page 1's (here, as it is
                                ; read while the auxiliary memory is)
k0      = $6C
k1      = $6D
k2      = $6E
k3      = $6F

TRACK   = $B800                 ; the circuit, a byte a slice (atari.h: TRACK_ADDR)

; the auxiliary memory's switches (double hi-res): written, read
.macro  WAUX
        sta     $C005
.endmacro
.macro  WMAIN
        sta     $C004
.endmacro
.macro  RAUX
        sta     $C003
.endmacro
.macro  RMAIN
        sta     $C002
.endmacro

; the blank's flag looked at, for the //e's clock (low.s): at every row of
; road, every line of a picture, so that no blank goes unseen. (Main memory
; only: A is lost, X and Y are not.) On a II or II+ any look at $C010-$C01F
; takes the keyboard's key away, so there every one of these is made to count
; itself instead (low.s: unlook).
        .globalzp vlast, rows_done, spk, spkadd
        .global _vedge
.macro  TICK
        lda     $C019
        eor     vlast
        bpl     *+5             ; (no label: it would end the cheap ones about it)
        jsr     _vedge
.endmacro
        .endif
