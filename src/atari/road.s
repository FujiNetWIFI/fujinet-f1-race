;
; road.s -- the race's picture, a frame at a time. Nothing is drawn: the
; road's rows are ready-made strips (gen/atari/rows.bin) and the far hills
; and clouds are too (back.bin); a frame is a display list that points into
; them, and the stubs that colour it (dsp.s).
;
; The sums are package road's, whole numbers all (server/internal/road, and
; server/internal/look/atari.go for this screen's own rules). From the eye,
; 5 m behind our car, row 0 at the bottom of the screen and up:
;
;       at    = eye's fraction + the row's distance     (256ths of a slice)
;       slice = eye's slice + at >> 8
;       the road's left edge = (x >> 8) - the row's half width
;       x  += dx >> 8        dx += the slice's bend's
;       y  += dy             dy += the slice's rise's
;
; x is in 256ths of a pixel and starts off-centre by where we are across
; the road; y is how many rows the road has climbed, in 65,536ths. A row
; goes where it stands plus y, on the first row not yet taken: one that
; would go lower is behind a crest and not shown, and one that goes higher
; fills the rows between.
;
; A row's colours are its zone's: the slice's two low bits, the top bit of
; the fraction, and whether it is the line (zone 8). Up the screen they
; change where the zone does, but no sooner than two rows after the last
; change: a stretch of rows has the zone of its bottom one. The row over a
; stretch interrupts for it, and the stretch's stub is made as its top is
; found: so the road's stubs are filled from the last of the set back, and
; the sky's last stub goes on to wherever the road's first is.
;
; A display list is in two parts. Its end is at a fixed place in its 1K
; block: the jump back, before it sixty rows' entries, the bottom row's
; last, and before the top row's the far hills' fifteen lines. So a row's
; entry is where it is whatever the frame, and the rows' pass writes each
; strip's address straight into it. Its head is at the block's start: the
; words, then the sky's lines, which are always the same (ten plain, the
; clouds' fourteen strips, then plain ones, each a blank line: ANTIC
; fetches nothing for it, and the program has the cycles), with the
; interrupts for the sky's shades where they always are. Where the plain
; lines have run long enough for this frame's road, a jump goes to the
; hills. So a frame whose road is as high as the last one's costs the sky
; nothing; a change of height moves the jump and the hills, and a turn of
; the backdrop's byte rewrites the 29 strips' addresses.
;
        .export _road_init, _road_draw, _road_theme, _road_reset, _road_track
        .export _road_slices, _road_hilly, _road_top, _road_shift
        .exportzp eyeslice, eyefrac
        .import tz_lo, tz_hi, thw, tlmax, tlmin, tddx_lo, tddx_hi, tddy_lo, tddy_hi, tcolours
        .import rowtop_lo, rowtop_hi, rowtopn_lo, rowtopn_hi
        .import rc_ready, rc_back, rc_hs, rc_dl_lo, rc_dl_hi, rc_st_lo, rc_st_hi, rc_rd_lo, rc_rd_hi
        .import vnext, vwrap, vroad
        .export _road_spare
        .importzp _car_slice, _car_frac, _car_lat
        .importzp ptr1, ptr2, tmp1, tmp2

        .include "hw.inc"
        .include "tables.inc"

        .assert LAT_X = 288, error, "the eye's sums are written for LAT_X 288"
        .assert LAT_D = 1552, error, "the eye's sums are written for LAT_D 1552"

OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice
S_P2    = 2             ; where a stub's inks are: COLPF2, COLBK, COLPF1, COLPF0
S_BK    = 10
S_P1    = 15
S_P0    = 20
S_TAIL  = 25            ; ...and where it goes on to

        .zeropage
eyeslice: .res 2
eyefrac:  .res 1
rx:     .res 3          ; the road's middle, 256ths of a pixel (and a half pixel, for rounding)
rdx:    .res 4
ry:     .res 3          ; rows climbed, 65,536ths
rdy:    .res 3
ddx:    .res 3          ; the slice's bend's (the third byte its sign)
ddy:    .res 3
atlo:   .res 1
lasthi: .res 1
sp:     .res 2          ; the row's slice
zs:     .res 1          ; its zone, less the fraction's bit
zline:  .res 1          ; 8 on the line's slice
zone:   .res 1
top:    .res 1          ; the first row of the screen not yet taken
ll:     .res 1
alo:    .res 1
ahi:    .res 1
rowi:   .res 1
dle:    .res 2          ; the rows' entries in the list being made: row 59's
tp:     .res 2          ; the row's slice, in the circuit's table
lastv:  .res 1          ; ...and its byte there
instr:  .res 1
lastb:  .res 1          ; the bottom row of the stretch being walked
under:  .res 1          ; the zone of the stretch under it
nseg:   .res 1          ; stretches done
climb:  .res 1          ; a rise has come into view: the rows from here are not where they stand
dlp:    .res 2          ; into the sky's part of it
stp:    .res 2          ; into the stubs
cur:    .res 1
since:  .res 1
nsky:   .res 1
count:  .res 1
tens:   .res 1
steps:  .res 1          ; the sky's shades that fit
si:     .res 1          ; the stub being filled
savex:  .res 1
savey:  .res 1

        .segment "PMGFREE"
        .bss
_road_slices: .res 2    ; the lap's slices
_road_hilly:  .res 1    ; the circuit has rises
_road_top:    .res 1    ; rows of road in the frame just made
_road_shift:  .res 1    ; how far the backdrop has moved, pixels
_road_spare:  .res 2    ; (the rigs': turns of the wait for the last frame to be shown, in all)
tend:   .res 2          ; the end of the circuit's table
theme:  .res THEME_LEN  ; the colours: the sky's eight, the far hills, the nearer, the cloud,
T_FAR   = 8             ; the ground's two, the road's two, the kerb's two, the paint
T_FAR2  = 9
T_CLOUD = 10
T_GRASS = 11
T_ROAD  = 13
T_KERB  = 15
T_PAINT = 17
zc_bk:  .res 16         ; a zone's four inks
zc_p0:  .res 16
zc_p1:  .res 16
zc_p2:  .res 16
bf_top:  .res 2         ; each set: the sky it was made for (its rows of road, its coarse scroll)
bf_co:   .res 2
bf_jmp:  .res 2         ; where its jump to the hills is, in the plain lines
bf_st:   .res 2         ; and how many shades its stubs were chained for
hb:      .res 2         ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:     .res 2
coarse:  .res 1
fine:    .res 1
lat:     .res 1

        .rodata
; the backdrop's lines: the clouds', then the hills'
bk_lo:  .repeat CLOUD_N + HILL_N, n
        .byte   <(BACK + n * BACK_LINE)
        .endrepeat
bk_hi:  .repeat CLOUD_N + HILL_N, n
        .byte   >(BACK + n * BACK_LINE)
        .endrepeat
; where a row's entry is, from row 59's
ti3:    .repeat SLOTS, n
        .byte   3 * (SLOTS - 1 - n)
        .endrepeat
; a shift's part of the strips' table
toff:   .byte   0, VIEW_N, 2 * VIEW_N, 3 * VIEW_N
; the lists' ends (their jumps back), and row 59's entries
END0    = DL0 + $3FD
END1    = DL1 + $3FD
dl_lo:  .byte   <DL0, <DL1
dl_hi:  .byte   >DL0, >DL1
end_lo: .byte   <END0, <END1
end_hi: .byte   >END0, >END1
ent_lo: .byte   <(END0 - 3 * SLOTS), <(END1 - 3 * SLOTS)
ent_hi: .byte   >(END0 - 3 * SLOTS), >(END1 - 3 * SLOTS)
head:   .byte   $70, $70, $70, $42, <HUD, >HUD, $82
H_FIRST = 7                             ; the head: the first ten lines of sky,
H_CLOUD = H_FIRST + CLOUD_Y - RACE_TOP  ; the clouds' strips,
H_PLAIN = H_CLOUD + 3 * CLOUD_N         ; the plain lines after them
PLAIN_0 = CLOUD_Y - RACE_TOP + CLOUD_N  ; ...of which the first is this line of the sky
N_PLAIN = 140                           ; and there are never more than this
        .assert CLOUD_Y - RACE_TOP = 10, error, "the head is written for ten lines over the clouds"
SEGS    = 29            ; stretches of road a frame may have
        .assert <TRACK = 0, error, "the circuit's table must begin a page"

; a stub, its inks 0
stub:   pha
        lda     #0
        sta     WSYNC
        sta     COLPF2
        lda     #0
        sta     COLBK
        lda     #0
        sta     COLPF1
        lda     #0
        sta     COLPF0
        jmp     vnext
        .assert * - stub = STUB, error, "the stub is not STUB bytes"

        .code

; void road_init(void): the stubs, the lists' heads and jumps back, the
; line of nothing
_road_init:
        ldx     #47
        lda     #0
@n:     sta     NOTHING,x
        dex
        bpl     @n
        ldx     #1
@set:   lda     end_lo,x
        sta     dlp
        lda     end_hi,x
        sta     dlp+1
        ldy     #0              ; the end jumps back to the head
        lda     #$41
        sta     (dlp),y
        iny
        lda     dl_lo,x
        sta     (dlp),y
        sta     rc_dl_lo,x
        sta     dlp
        iny
        lda     dl_hi,x
        sta     (dlp),y
        sta     rc_dl_hi,x
        sta     dlp+1
        ldy     #H_FIRST-1      ; the head: the words
@h:     lda     head,y
        sta     (dlp),y
        dey
        bpl     @h
        ; every line of sky a blank line, each tenth (the line before a
        ; shade) one that interrupts, seven shades in all
        ldy     #H_FIRST
        lda     #10
        sta     tens
        lda     #7
        sta     si
@pl:    lda     #0
        dec     tens
        bne     @b
        ldx     #10
        stx     tens
        ldx     si
        beq     @b
        dec     si
        lda     #$80
@b:     cpy     #H_CLOUD
        bcc     @one
        cpy     #H_PLAIN
        bcs     @one
        ora     #$5E            ; a cloud's strip: its address is the scroll's to give
        sta     (dlp),y
        iny
        iny
@one:   sta     (dlp),y
        iny
        cpy     #H_PLAIN + N_PLAIN
        bcc     @pl
        ldx     rc_back         ; (X was spent on the tens: which set is it?)
        lda     dlp+1
        cmp     dl_hi
        bne     @x1
        ldx     #0
        beq     @stubs
@x1:    ldx     #1
@stubs: lda     rc_st_lo,x
        sta     stp
        lda     rc_st_hi,x
        sta     stp+1
        lda     #NSTUBS
        sta     count
@st:    ldy     #STUB-1
@c:     lda     stub,y
        sta     (stp),y
        dey
        bpl     @c
        jsr     stnext
        dec     count
        bne     @st
        sec                     ; (stp is past the last: back to it)
        lda     stp
        sbc     #STUB
        sta     stp
        bcs     @l
        dec     stp+1
@l:     ldy     #S_TAIL         ; the last stub winds the chain back
        lda     #<vwrap
        sta     (stp),y
        iny
        lda     #>vwrap
        sta     (stp),y
        lda     #$FF
        sta     bf_top,x
        sta     bf_co,x
        sta     bf_jmp,x
        sta     bf_st,x
        dex
        bmi     @done
        jmp     @set
@done:  rts

stnext: lda     stp
        clc
        adc     #STUB
        sta     stp
        bcc     @x
        inc     stp+1
@x:     rts

; void __fastcall__ road_theme(uint8_t n): the colours of theme n, and what
; they make each zone
_road_theme:
        tax
        lda     #0
        cpx     #0
        beq     @at
@m:     clc
        adc     #THEME_LEN
        dex
        bne     @m
@at:    tax
        ldy     #0
@c:     lda     tcolours,x
        sta     theme,y
        inx
        iny
        cpy     #THEME_LEN
        bne     @c
        ldx     #15
@z:     txa
        and     #1
        tay
        lda     theme+T_KERB,y
        sta     zc_p1,x
        txa
        lsr     a
        lsr     a
        and     #1
        tay
        lda     theme+T_GRASS,y
        sta     zc_bk,x
        lda     theme+T_ROAD,y
        cpx     #8
        bcc     @road
        lda     theme+T_PAINT   ; the line
@road:  sta     zc_p0,x
        sta     zc_p2,x
        txa
        and     #2
        bne     @no             ; (no dash on an odd slice)
        lda     theme+T_PAINT
        sta     zc_p2,x
@no:    dex
        bpl     @z
        ; the sky's stubs, both sets': the words', then a shade each
        ldx     #1
@set:   lda     rc_st_lo,x
        sta     stp
        lda     rc_st_hi,x
        sta     stp+1
        stx     savex
        ldx     #0
@st:    ldy     #S_P2
        lda     theme+T_CLOUD
        sta     (stp),y
        ldy     #S_BK
        lda     theme,x
        sta     (stp),y
        ldy     #S_P1
        lda     theme+T_FAR2
        sta     (stp),y
        ldy     #S_P0
        lda     theme+T_FAR
        sta     (stp),y
        jsr     stnext
        inx
        cpx     #8
        bne     @st
        ldx     savex
        dex
        bpl     @set
        rts

; void road_track(void): the circuit's table has been filled: where it ends
_road_track:
        clc
        lda     _road_slices
        adc     #<TRACK
        sta     tend
        lda     _road_slices+1
        adc     #>TRACK
        sta     tend+1
        rts

; void road_reset(void): the heading is to be found again (the car has been
; put somewhere), and no frame is waiting to be shown (the race's screen is
; not on)
_road_reset:
        lda     #0
        sta     rc_ready
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        rts

; ---- a frame ----------------------------------------------------------------
; void road_draw(void)
_road_draw:
@wait:  lda     rc_ready        ; the last one made is not yet showing
        beq     @go
        inc     _road_spare
        bne     @wait
        inc     _road_spare+1
        bne     @wait
        beq     @wait
@go:    ldx     rc_back
        lda     ent_lo,x
        sta     dle
        lda     ent_hi,x
        sta     dle+1
        clc                     ; the road's stubs: from the set's last, back
        lda     rc_st_lo,x
        adc     #<((NSTUBS - 1) * STUB)
        sta     stp
        lda     rc_st_hi,x
        adc     #>((NSTUBS - 1) * STUB)
        sta     stp+1
        jsr     eye
        jsr     heading
        jsr     rows
        jsr     list
        ldx     rc_back
        lda     fine
        sta     rc_hs,x
        lda     #1
        sta     rc_ready
        rts

; the eye: OWN_UNITS behind the car, on its line across the road
eye:    sec
        lda     _car_frac+1
        sbc     #OWN_UNITS
        sta     eyefrac
        lda     _car_slice
        sbc     #0
        sta     eyeslice
        lda     _car_slice+1
        sbc     #0
        sta     eyeslice+1
        bcs     @in
        clc
        lda     eyeslice
        adc     _road_slices
        sta     eyeslice
        lda     eyeslice+1
        adc     _road_slices+1
        sta     eyeslice+1
@in:    lda     _car_lat+1
        sta     lat
        ; x = 80.5 pixels - lat * 288;  dx = lat * 1552
        bpl     @abs
        eor     #$FF
        clc
        adc     #1
@abs:   sta     tmp1            ; |lat|
        ; p = |lat| * 288 = |lat| << 8 + |lat| << 5, sixteen bits
        lsr     a
        lsr     a
        lsr     a
        clc
        adc     tmp1
        sta     ptr2+1
        lda     tmp1
        asl     a
        asl     a
        asl     a
        asl     a
        asl     a
        sta     ptr2
        ; d = |lat| * 1552 = (|lat| * 6) << 8 + |lat| << 4
        lda     tmp1
        asl     a
        sta     rdx+1
        lda     #0
        rol     a
        sta     rdx+2           ; |lat| * 2
        lda     tmp1
        asl     a
        asl     a
        sta     tmp2            ; |lat| * 4, low
        lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     rdx+3           ; |lat| * 4, high
        clc
        lda     rdx+1
        adc     tmp2
        sta     rdx+1
        lda     rdx+2
        adc     rdx+3
        sta     rdx+2           ; |lat| * 6
        lda     tmp1
        asl     a
        asl     a
        asl     a
        asl     a
        sta     rdx             ; |lat| << 4, low
        lda     tmp1
        lsr     a
        lsr     a
        lsr     a
        lsr     a               ; its high
        clc
        adc     rdx+1
        sta     rdx+1
        lda     rdx+2
        adc     #0
        sta     rdx+2
        lda     #0
        sta     rdx+3
        lda     lat
        bmi     @left
        ; right of the middle: x = $5080 - p; dx as it is
        sec
        lda     #$80
        sbc     ptr2
        sta     rx
        lda     #$50
        sbc     ptr2+1
        sta     rx+1
        lda     #0
        sbc     #0
        sta     rx+2
        rts
        ; left: x = $5080 + p; dx negated
@left:  clc
        lda     #$80
        adc     ptr2
        sta     rx
        lda     #$50
        adc     ptr2+1
        sta     rx+1
        lda     #0
        adc     #0
        sta     rx+2
        sec
        ldx     #0
        ldy     #4
@neg:   lda     #0
        sbc     rdx,x
        sta     rdx,x
        inx
        dey
        bne     @neg
        rts

; the heading at the eye, and what it makes the backdrop's scroll: hb is
; kept for the start of slice hbs, and walked on to the eye's
heading: lda    hbs
        cmp     eyeslice
        bne     @walk
        lda     hbs+1
        cmp     eyeslice+1
        beq     @here
@walk:  jsr     bendat          ; the bend of slice hbs
        clc
        adc     hb+1            ; (256ths: a bend is the high byte)
        sta     hb+1
        inc     hbs
        bne     @w
        inc     hbs+1
@w:     lda     hbs
        cmp     _road_slices
        bne     heading
        lda     hbs+1
        cmp     _road_slices+1
        bne     heading
        lda     #0              ; round the lap: it starts again
        sta     hbs
        sta     hbs+1
        sta     hb
        sta     hb+1
        beq     heading
        ; head = hb + bend * eye's fraction; the scroll is head >> 6
@here:  jsr     bendat
        sta     tmp1
        lda     hb
        sta     ptr2
        lda     hb+1
        sta     ptr2+1
        lda     tmp1
        beq     @sum
        bpl     @pos
        eor     #$FF
        clc
        adc     #1
@pos:   tax                     ; |bend| times the fraction
@mul:   lda     tmp1
        bmi     @sub
        clc
        lda     ptr2
        adc     eyefrac
        sta     ptr2
        bcc     @nx
        inc     ptr2+1
        bcs     @nx
@sub:   sec
        lda     ptr2
        sbc     eyefrac
        sta     ptr2
        bcs     @nx
        dec     ptr2+1
@nx:    dex
        bne     @mul
@sum:   lda     ptr2            ; (head >> 6) & 255
        asl     a
        rol     ptr2+1
        asl     a
        rol     ptr2+1
        lda     ptr2+1
        sta     _road_shift
        ; the fine scroll is -shift & 3; the strip starts (shift + fine) / 4 + 60 bytes in, mod 64
        eor     #$FF
        clc
        adc     #1
        and     #3
        sta     fine
        clc
        adc     _road_shift
        ror     a               ; (nine bits)
        lsr     a
        clc
        adc     #60
        and     #63
        sta     coarse
        rts

; A = the bend of slice hbs, -7 to 7
bendat: clc
        lda     hbs
        adc     #<TRACK
        sta     ptr1
        lda     hbs+1
        adc     #>TRACK
        sta     ptr1+1
        ldy     #0
        lda     (ptr1),y
        and     #$0F
        sec
        sbc     #7
        rts

; ---- the rows ----------------------------------------------------------------
; X is the row. The slice it shows, and on a change of slice its bend and
; its zone's bits; then its zone.
.macro  ROWHEAD
        clc
        lda     eyefrac
        adc     tz_lo,x
        sta     atlo
        lda     tz_hi,x
        adc     #0
        cmp     lasthi
        beq     :+
        jsr     slice
:       lda     atlo
        asl     a
        lda     zs
        bcs     :+
        ora     zline
        bcc     :++             ; (always)
:       ora     #1
:       sta     zone
.endmacro

; Row X of the screen shows zone `zone`: its instruction, which interrupts
; if a stretch ends under it (then that stretch's stub is made).
.macro  ZONEAT
        .local  same, done
        lda     zone
        ldy     cur
        bpl     :+              ; (the first row: its zone is the stretch's)
        sta     cur
:       cmp     cur
        beq     same
        txa
        sec
        sbc     lastb
        cmp     #2
        bcc     same
        lda     nseg
        cmp     #SEGS-1
        bcs     same
        lda     cur
        sta     under
        jsr     stretch
        lda     zone
        sta     cur
        stx     lastb
        lda     #$CD
        bne     done            ; (always)
same:   lda     #$4D
done:   sta     instr
.endmacro

; The row's strip: alo, ahi. The road's left edge is (x >> 8) less the half
; width; the window into the strip is counted back from the strip's top by
; the edge's place, a quarter of it bytes, the rest the shift.
.macro  ROWEDGE
        .local  right, gone, have
        sec
        lda     rx+1
        sbc     thw,x
        sta     ll
        lda     rx+2
        sbc     #0
        beq     right
        cmp     #$FF
        bne     gone
        lda     ll              ; left of the screen: is any of it on?
        cmp     tlmin,x
        bcc     gone
        and     #3
        tay
        txa
        clc
        adc     toff,y
        tay
        lda     ll
        lsr     a
        lsr     a
        sta     tmp1
        sec
        lda     rowtopn_lo,y
        sbc     tmp1
        sta     alo
        lda     rowtopn_hi,y
        sbc     #0
        sta     ahi
        bne     have            ; (always)
right:  lda     tlmax,x
        cmp     ll
        bcc     gone
        lda     ll
        and     #3
        tay
        txa
        clc
        adc     toff,y
        tay
        lda     ll
        lsr     a
        lsr     a
        sta     tmp1
        sec
        lda     rowtop_lo,y
        sbc     tmp1
        sta     alo
        lda     rowtop_hi,y
        sbc     #0
        sta     ahi
        bne     have            ; (always)
gone:   lda     #<NOTHING
        sta     alo
        lda     #>NOTHING
        sta     ahi
have:
.endmacro

; Row X of the screen's entry in the list: instr, alo, ahi.
.macro  ROWPUT
        ldy     ti3,x
        lda     instr
        sta     (dle),y
        iny
        lda     alo
        sta     (dle),y
        iny
        lda     ahi
        sta     (dle),y
.endmacro

; On up the screen: x += dx >> 8, dx += the bend's.
.macro  ROWNEXT
        clc
        lda     rx
        adc     rdx+1
        sta     rx
        lda     rx+1
        adc     rdx+2
        sta     rx+1
        lda     rx+2
        adc     rdx+3
        sta     rx+2
        clc
        lda     rdx
        adc     ddx
        sta     rdx
        lda     rdx+1
        adc     ddx+1
        sta     rdx+1
        lda     rdx+2
        adc     ddx+2
        sta     rdx+2
        lda     rdx+3
        adc     ddx+2
        sta     rdx+3
.endmacro

; A = slices ahead of the eye, more than the last row's: on to that slice
; of the circuit's table, round its end; its bend and rise if they are not
; the last slice's, and its zone's bits. X is kept.
slice:  tay
        sec
        sbc     lasthi
        sty     lasthi
        clc
        adc     tp
        sta     tp
        bcc     @w
        inc     tp+1
@w:     lda     tp
        cmp     tend
        lda     tp+1
        sbc     tend+1
        bcc     slice0
        lda     tp              ; (carry set)
        sbc     _road_slices
        sta     tp
        lda     tp+1
        sbc     _road_slices+1
        sta     tp+1
        bcs     @w              ; (always)
slice0: ldy     #0
        lda     (tp),y
        cmp     lastv
        beq     @zone
        sta     lastv
        and     #$0F
        tay
        lda     tddx_lo,y
        sta     ddx
        lda     tddx_hi,y
        sta     ddx+1
        asl     a               ; its sign, a byte of it
        lda     #0
        sbc     #0
        eor     #$FF
        sta     ddx+2
        lda     _road_hilly
        beq     @zone
        lda     lastv
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        tay
        lda     tddy_lo,y
        sta     ddy
        lda     tddy_hi,y
        sta     ddy+1
        asl     a
        lda     #0
        sbc     #0
        eor     #$FF
        sta     ddy+2
        lda     ddy
        ora     ddy+1
        beq     @zone
        lda     climb           ; a rise: from this row on (unless one came sooner)
        bne     @zone
        inc     climb
@zone:  lda     tp
        and     #3
        asl     a
        sta     zs
        ldy     #0
        lda     tp
        bne     @nl
        lda     tp+1
        cmp     #>TRACK
        bne     @nl
        ldy     #8
@nl:    sty     zline
        rts

; The stretch that has just ended takes its stub: zone cur's inks, at stp,
; which goes back one. X is kept.
stretch: stx    savex
        ldx     cur
        ldy     #S_P2
        lda     zc_p2,x
        sta     (stp),y
        ldy     #S_BK
        lda     zc_bk,x
        sta     (stp),y
        ldy     #S_P1
        lda     zc_p1,x
        sta     (stp),y
        ldy     #S_P0
        lda     zc_p0,x
        sta     (stp),y
        sec
        lda     stp
        sbc     #STUB
        sta     stp
        bcs     @x
        dec     stp+1
@x:     inc     nseg
        ldx     savex
        rts

; each row's entry in the list (its strip, and whether it interrupts), and
; the road's stubs. Until a rise comes into view a row is where it stands;
; from there on, where it stands and what the road has climbed, on the
; first row of the screen not taken: one that would be lower is behind a
; crest, one that would be higher fills the rows between.
rows:   lda     #0
        sta     top
        sta     lasthi
        sta     lastb
        sta     nseg
        sta     climb
        sta     ry
        sta     ry+1
        sta     ry+2
        sta     rdy
        sta     rdy+1
        sta     rdy+2
        sta     ddy
        sta     ddy+1
        sta     ddy+2
        lda     #$FF
        sta     cur
        sta     lastv
        clc                     ; the eye's slice in the table
        lda     eyeslice
        adc     #<TRACK
        sta     tp
        lda     eyeslice+1
        adc     #>TRACK
        sta     tp+1
        jsr     slice0
        ldx     #0
frow:   ROWHEAD
        lda     climb
        beq     :+
        jmp     hjoin
:       ZONEAT
        ROWEDGE
        ROWPUT
        ROWNEXT
        inx
        cpx     #VIEW_N
        beq     fdone
        jmp     frow
fdone:  stx     top
        jmp     rdone

hrow:   ROWHEAD
hjoin:  lda     climb           ; (the first row of the rise: the rows under it are as they stood)
        bmi     @on
        stx     top
        lda     #$FF
        sta     climb
@on:    ROWEDGE
        txa
        clc
        adc     ry+2
        bvs     hnext           ; (out of all reason)
        sec
        sbc     top
        bmi     hnext           ; behind a crest
        sta     count           ; rows it fills, less one
        inc     count
        stx     rowi
        ldx     top
hfill:  cpx     #SLOTS
        bcs     hfull
        ZONEAT
        ROWPUT
hfull:  inx
        dec     count
        beq     hfilled
        jmp     hfill
hfilled: stx    top
        ldx     rowi
hnext:  ROWNEXT
        clc
        lda     ry
        adc     rdy
        sta     ry
        lda     ry+1
        adc     rdy+1
        sta     ry+1
        lda     ry+2
        adc     rdy+2
        sta     ry+2
        lda     ddy             ; (a slice with no rise of its own: dy stays)
        ora     ddy+1
        beq     hup
        clc
        lda     rdy
        adc     ddy
        sta     rdy
        lda     rdy+1
        adc     ddy+1
        sta     rdy+1
        lda     rdy+2
        adc     ddy+2
        sta     rdy+2
hup:    inx
        cpx     #VIEW_N
        beq     hdone
        jmp     hrow
hdone:  lda     top
        cmp     #SLOTS
        bcc     rdone
        lda     #SLOTS
        sta     top
        ; the top stretch: if it is too short, and there is one under it,
        ; it is that one; then its stub, the road's first
rdone:  lda     top
        sta     _road_top
        sec
        sbc     lastb
        cmp     #2
        bcs     @ok
        lda     nseg
        beq     @ok
        ldx     lastb
        ldy     ti3,x
        lda     #$4D
        sta     (dle),y
        clc
        lda     stp
        adc     #STUB
        sta     stp
        bcc     @a
        inc     stp+1
@a:     lda     under
        sta     cur
        dec     nseg
@ok:    jsr     stretch
        ldx     rc_back
        clc
        lda     stp
        adc     #STUB
        sta     rc_rd_lo,x
        lda     stp+1
        adc     #0
        sta     rc_rd_hi,x
        rts

; ---- the sky ----------------------------------------------------------------
; What of the sky's part of the list has changed since this set was last
; made: the road's height (the jump to the hills, the hills, the stubs'
; chain) and the backdrop's byte (the strips' addresses).
list:   ldx     rc_back
        sec                     ; the sky's lines: 176 less two a row of road
        lda     #RACE_END - RACE_TOP
        sbc     top
        sbc     top
        sta     nsky
        lda     top
        cmp     bf_top,x
        beq     @scroll
        sta     bf_top,x
        jsr     height
        jsr     hills
        lda     coarse
        cmp     bf_co,x
        beq     @x
        sta     bf_co,x
        jmp     clouds
@scroll: lda    coarse
        cmp     bf_co,x
        beq     @x
        sta     bf_co,x
        jsr     hillat          ; the hills' addresses alone: their lines are as they were
        ldx     #0
        ldy     #1
@h:     clc
        lda     bk_lo + CLOUD_N,x
        adc     coarse
        sta     (dlp),y
        iny
        lda     bk_hi + CLOUD_N,x
        adc     #0
        sta     (dlp),y
        iny
        iny
        inx
        cpx     #HILL_N
        bne     @h
        ldx     rc_back
        jmp     clouds
@x:     rts

; the clouds' strips' addresses (X the set)
clouds: clc
        lda     dl_lo,x
        adc     #H_CLOUD + 1
        sta     dlp
        lda     dl_hi,x
        adc     #0
        sta     dlp+1
        ldx     #0
        ldy     #0
@c:     clc
        lda     bk_lo,x
        adc     coarse
        sta     (dlp),y
        iny
        lda     bk_hi,x
        adc     #0
        sta     (dlp),y
        iny
        iny
        inx
        cpx     #CLOUD_N
        bne     @c
        ldx     rc_back
        rts

; dlp = where the hills' fifteen lines are: before the top row's entry
hillat: ldy     top
        dey
        clc
        lda     ti3,y
        adc     dle
        sta     dlp
        lda     dle+1
        adc     #0
        sta     dlp+1
        sec
        lda     dlp
        sbc     #3 * HILL_N
        sta     dlp
        bcs     @x
        dec     dlp+1
@x:     rts

; the hills' lines (X the set): strips, the last of which interrupts for
; the road; one before a shade that still fits interrupts for that
hills:  jsr     hillat
        ; the first of them is line nsky - HILL_N of the sky: lines to the next tenth
        sec
        lda     nsky
        sbc     #HILL_N
        sta     count           ; (its line)
        ldy     #0
        ldx     #0
@h:     lda     #$5E
        sta     tmp1
        ; does line count + 1 begin a shade that fits (ten times a shade's number, no nearer the road than three)?
        lda     count
        clc
        adc     #1
        sta     tmp2            ; the line after
        cmp     #71             ; (seven shades: no line past 70 begins one)
        bcs     @no
        sec
@ten:   sbc     #10
        beq     @is
        bcs     @ten
        bcc     @no
@is:    lda     nsky
        sec
        sbc     #3
        cmp     tmp2
        bcc     @no
        lda     #$DE
        sta     tmp1
@no:    lda     tmp2
        cmp     nsky
        bne     @put
        lda     #$DE            ; the last line: the road's interrupt
        sta     tmp1
@put:   lda     tmp1
        sta     (dlp),y
        iny
        clc
        lda     bk_lo + CLOUD_N,x
        adc     coarse
        sta     (dlp),y
        iny
        lda     bk_hi + CLOUD_N,x
        adc     #0
        sta     (dlp),y
        iny
        inc     count
        inx
        cpx     #HILL_N
        bne     @h
        ldx     rc_back
        rts

; The road is at another height (X the set): the jump to the hills moves
; (the plain line it took the place of is put back), and the sky's stubs
; are chained for the shades that now fit.
height: lda     dl_lo,x
        sta     ptr1
        lda     dl_hi,x
        sta     ptr1+1
        ldy     bf_jmp,x
        cpy     #$FF
        beq     @new
        ; the three bytes the old jump took: plain lines, the tenths interrupting
        lda     #3
        sta     count
@old:   sty     tmp1
        tya                     ; this byte's line of the sky: PLAIN_0 + (y - H_PLAIN)
        sec
        sbc     #H_PLAIN - PLAIN_0 - 1  ; (the line after it)
        ldy     #0
        cmp     #71
        bcs     @w
        sec
@ten:   sbc     #10
        beq     @is
        bcs     @ten
        bcc     @w
@is:    ldy     #$80
@w:     tya
        ldy     tmp1
        sta     (ptr1),y
        iny
        dec     count
        bne     @old
        ; the new one: the plain lines are nsky - PLAIN_0 - HILL_N, the last of them the jump's
@new:   sec
        lda     nsky
        sbc     #PLAIN_0 + HILL_N + 1
        clc
        adc     #H_PLAIN
        sta     bf_jmp,x
        tay
        jsr     hillat          ; (Y is spent)
        ldy     bf_jmp,x
        lda     #$01
        sta     (ptr1),y
        iny
        lda     dlp
        sta     (ptr1),y
        iny
        lda     dlp+1
        sta     (ptr1),y
        ; the shades that fit: one every ten lines, none within three of the road
        sec
        lda     nsky
        sbc     #3
        ldy     #0
@t:     cmp     #10
        bcc     @fit
        sbc     #10
        iny
        cpy     #7
        bcc     @t
@fit:   tya
        cmp     bf_st,x
        beq     @x
        pha
        lda     bf_st,x         ; the stub that went on to the road's goes on to the next
        cmp     #$FF
        beq     @first
        jsr     stubat
        ldy     #S_TAIL
        lda     #<vnext
        sta     (ptr1),y
        iny
        lda     #>vnext
        sta     (ptr1),y
@first: pla
        sta     bf_st,x
        jsr     stubat          ; and the last shade's goes on to the road's
        ldy     #S_TAIL
        lda     #<vroad
        sta     (ptr1),y
        iny
        lda     #>vroad
        sta     (ptr1),y
@x:     rts

; ptr1 = stub A of set X
stubat: tay
        lda     rc_st_lo,x
        sta     ptr1
        lda     rc_st_hi,x
        sta     ptr1+1
        tya
        beq     @x
@a:     clc
        lda     ptr1
        adc     #STUB
        sta     ptr1
        bcc     @n
        inc     ptr1+1
@n:     dey
        bne     @a
@x:     rts
