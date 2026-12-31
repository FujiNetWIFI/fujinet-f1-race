;
; road.s -- the race's picture, a frame at a time. Nothing is drawn: the
; road's rows are ready-made strips (gen/atari/rows.bin) and the far hills
; and clouds are too (back.bin); a frame is the addresses in a display list
; that points into them, and the inks in the stubs that colour it (dsp.s).
;
; The sums are package road's, whole numbers all (server/internal/road, and
; server/internal/look/atari.go for this screen's own rules). From the eye,
; 5 m behind our car, row 0 at the bottom of the screen and up:
;
;       h     = (eye's fraction + the row's distance) >> 7   (half slices)
;       the road's left edge = (x >> 8) - the row's half width
;       x  += dx >> 8        dx += the slice's bend's
;
; x is in 256ths of a pixel and starts off-centre by where we are across
; the road. A row's colours are its zone's: its slice's two low bits, which
; half of the slice, and whether it is the line (zone 8). Up the screen
; they change where the zone does, but no sooner than two rows after the
; last change: a stretch of rows has the zone of its bottom one. The row
; over a stretch interrupts for it, and the stretch's stub is made as its
; top is found: so the stubs are filled from the last of them back, the top
; stretch's is always the same one (the far hills' last line interrupts for
; it), and that one goes on to wherever the next is (rc_n).
;
; There is one display list and one set of stubs, and the frame is written
; straight into them: begun when the beam has left the road's bottom row
; (road_sync) and done before it comes to the road's top row again, half a
; frame and more later. So nothing is ever shown half made, and what the
; stick did a sixtieth of a second ago is on the screen. A frame that
; cannot begin in time waits for the next one.
;
; The 48 rows are 48 copies of the same code (ROW, with each row's numbers
; in it: gen/atari/rowcode.inc), which is what makes sixty frames a second
; of it: a row is 150 cycles, a change of slice or of zone some 100 more.
;
        .export _road_sync
        .export road_pre, road_rows
        .export _road_slices, _road_shift, _road_spare, _road_end, _road_late, _road_begin
        .export ledge, ledhi, tand3, tdiv4, ti3
        .exportzp eyeslice, eyefrac
        .import tddx_lo, tddx_hi, tcolours
        .importzp rc_n
        .import vnext, vwrap, vroad, vown, vownw, _palhue
        .importzp _car_slice, _car_frac, _car_lat
        .importzp ptr1, ptr2, tmp1, tmp2

        .include "hw.inc"
        .include "tables.inc"
        .include "osdata.inc"
.ifdef SHARED_TABLES            ; (the 5200: these are the program's, not the rows' bank's: atarigen)
        .import tbias
.endif
        FARX    _road_init
        FARX    _road_draw
        FARX    _road_theme
        FARX    _road_reset
        FARX    _road_pre
.ifdef __ATARI5200__            ; (run.s calls the rows through their wrapper)
        .export _ovl_w_rows := road_rows
.endif

        .assert LAT_X = 288, error, "the eye's sums are written for LAT_X 288"
        .assert LAT_D = 1552, error, "the eye's sums are written for LAT_D 1552"
        .assert <TRACK = 0, error, "the circuit's table must begin a page"
.ifndef ATARI48
        .assert <BACK = 0, error, "the backdrop must begin a page"
        .assert BACK_LINE = 128, error, "the backdrop's lines are two to a page"
.endif

OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice
S_BK    = 2             ; where a stub's inks are, in the order they are stored: the ground
.ifdef __ATARI5200__    ; (...and in the sky's stubs, the first nine: on the 5200 they load the
S_BKF   = 5             ; first ink after the WSYNC: stubf)
.else
S_BKF   = S_BK
.endif
S_P0    = 10            ; (COLBK), the road (COLPF0), the kerb (COLPF1), and last the paint
S_P1    = 15            ; (COLPF2), which is in the middle of the road: the fourth store
S_P2    = 20            ; lands some thirty pixels into the line
S_TAIL  = 25            ; ...and where it goes on to
SEGS    = NSTUBS - 8    ; stretches of road a frame may have
TOPSTUB = STUBS + 8 * STUB      ; the top stretch's stub
SYNC_AT = 112           ; VCOUNT with the road's bottom row behind the beam
.ifdef __ATARI5200__    ; ...and where it is too late to begin a frame. (The 5200's rows are not
SYNC_TO = 116           ; interrupted by the link: begun at 115, they are done by line 104.)
.else                   ; (begun at 115, with a whole moment's bytes coming in over the rows, a frame
SYNC_TO = 114           ; was not done when the beam came back: 1 in 14,000)
.endif
LATE_AT = 62            ; a frame not done by here was shown half made

; the sky: 80 lines over the road
SKY_N   = RACE_END - RACE_TOP - 2 * VIEW_N
CLOUD_0 = CLOUD_Y - RACE_TOP            ; the clouds' first line of it
HILL_0  = SKY_N - HILL_N                ; the hills'
DL_SKY  = DL0 + 7                       ; the list: the sky's lines begin here
.ifdef ATARI48                          ; (the 48K build's sky is plain: a byte a line)
ROWENT  = DL_SKY + SKY_N                ; row 47's entry; row 0's is the last
.else
DL_CLOUD = DL_SKY + CLOUD_0
DL_HILL = DL_CLOUD + 3 * CLOUD_N + (HILL_0 - CLOUD_0 - CLOUD_N)
ROWENT  = DL_HILL + 3 * HILL_N          ; row 47's entry; row 0's is the last
.endif
        .export ROWENT
DL_END  = ROWENT + 3 * VIEW_N

        .zeropage
eyeslice: .res 2
eyefrac:  .res 1
rx:     .res 3          ; the road's middle, 256ths of a pixel (and a half pixel, for rounding)
rdx:    .res 4
ddx:    .res 3          ; the slice's bend's (the third byte its sign)
lasth:  .res 1          ; the last row's half slice ($FF: look again)
lastk:  .res 1          ; ...and its slice, counted from the eye's
lastv:  .res 1          ; ...and that slice's byte in the circuit's table
tp0:    .res 2          ; the eye's slice in the table
linek:  .res 1          ; the line's slice, counted from the eye's ($FF: out of sight)
zb0:    .res 1          ; the eye's slice's two low bits
half:   .res 1
zs:     .res 1          ; the row's zone, less the half's bit
zline:  .res 1          ; 8 on the line's slice
zone:   .res 1
cur:    .res 1          ; the zone of the stretch being walked
under:  .res 1          ; ...and of the one under it
lastb:  .res 1          ; its bottom row
nseg:   .res 1          ; stretches done
stp:    .res 2          ; the next stub to fill
savex:  .res 1
force:  .res 1          ; this row begins a stretch whatever its zone
ownp:   .res 2          ; the stub that hands the players back to the player's car

; an edge's shift, and its byte: tables, made at start-up
        .segment "MIDBSS"
tand3:  .res 256
        .segment "HIGH3"
tdiv4:  .res 256

        .segment "PMGFREE"
_road_slices: .res 2    ; the lap's slices
_road_shift:  .res 1    ; how far the backdrop has moved, pixels
_road_spare:  .res 2    ; (the rigs': turns of the wait for the beam, in all)
_road_begin:  .res 1    ; (VCOUNT when the last frame was begun,
_road_end:    .res 1    ; and when it was done)
_road_late:   .res 2    ; (frames that were not done in time)
ledge:  .res VIEW_N     ; each row's left edge and its bias (tbias), the low byte: the players' sums
ledhi:  .res NEAR_N     ; ...and for the near rows, which have no bias, the high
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
hb:      .res 2         ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:     .res 2
coarse:  .res 1
fine:    .res 1
lat:     .res 1
shown:   .res 1         ; the coarse scroll the list was last written for

        .rodata                 ; (on the 5200 the core: the players' code, in another bank, reads it too)
; where a row's entry is, from row 47's
ti3:    .repeat VIEW_N, n
        .byte   3 * (VIEW_N - 1 - n)
        .endrepeat
        SEG_ROWSRO

.ifdef ATARI48
        .segment "OVLRODATA"
.endif
; The display list. The words; the sky, a blank line for each plain line of
; it (ANTIC fetches nothing for one, and the program has the cycles) and a
; strip for each line of cloud and of far hill, the line before each of the
; seven shades interrupting, and the last for the road; the road's rows.
.macro  SKYLINE n
        .local  i
        .if ((n .mod 10 = 9) .and (n < 70)) .or (n = SKY_N - 1)
        i .set $80
        .else
        i .set 0
        .endif
.ifdef ATARI48
        .byte   i
.else
        .if (n >= CLOUD_0) .and (n < CLOUD_0 + CLOUD_N)
        .byte   $5E | i
        .word   BACK + BACK_LINE * (n - CLOUD_0)
        .elseif n >= HILL_0
        .byte   $5E | i
        .word   BACK + BACK_LINE * (CLOUD_N + n - HILL_0)
        .else
        .byte   i
        .endif
.endif
.endmacro
dlimg:  .byte   $70, $70, $70, $42, <HUD, >HUD, $82
        .repeat SKY_N, n
        SKYLINE n
        .endrepeat
        .assert * - dlimg = ROWENT - DL0, error, "the rows' entries are not where ROWENT says"
        .repeat VIEW_N
        .byte   $4D, <NOTHING, >NOTHING
        .endrepeat
        .byte   $41, <DL0, >DL0
DL_LEN  = * - dlimg
        .assert DL_LEN < 512, error, "the list's copy is written for less than 512 bytes"
.ifdef ATARI48
        .assert DL_LEN <= 256, error, "the 48K build's list has a page (f148.cfg: HIGH is after it)"
.endif

; a stub, its inks 0
stub:   pha
        lda     #0
        sta     WSYNC
        sta     COLBK
        lda     #0
        sta     COLPF0
        lda     #0
        sta     COLPF1
        lda     #0
        sta     COLPF2
        jmp     vnext
        .assert * - stub = STUB, error, "the stub is not STUB bytes"
.ifdef __ATARI5200__
; The 5200's BIOS is five cycles longer than the OS in getting to a stub,
; and on a line of the far hills, which ANTIC has most of, the WSYNC store
; was three cycles from being a line late. So the sky's stubs (the words',
; the seven shades', the road's top stretch's: two of them are on those
; lines) load their first ink after the WSYNC there. Their inks go in two
; cycles later: the sky's shade is still in before the line is, the hills'
; two do not change, and the top stretch's kerb is at the screen's left edge
; only with the road's far end there.
stubf9: .repeat 9
        pha
        sta     WSYNC
        lda     #0
        sta     COLBK
        lda     #0
        sta     COLPF0
        lda     #0
        sta     COLPF1
        lda     #0
        sta     COLPF2
        jmp     vnext
        .endrepeat
        .assert * - stubf9 = 9 * STUB, error, "the sky's stubs are not nine of STUB bytes"
        .assert 9 * STUB < 256, error, "the sky's stubs are copied with one index"
.endif

        SEG_ROWS

.ifdef ATARI48                  ; (start-up only: with the lobby's screens, in the overlay)
        .segment "OVLCODE"
.endif
; void road_init(void): the list, the stubs, the line of nothing
_road_init:
        ldx     #47
        lda     #0
@n:     sta     NOTHING,x
        dex
        bpl     @n
        ldx     #0
@t:     txa
        and     #3
        sta     tand3,x
        txa
        lsr     a
        lsr     a
        sta     tdiv4,x
        inx
        bne     @t
@d:     lda     dlimg,x
        sta     DL0,x
        inx
        bne     @d
@e:     lda     dlimg + 256,x
        sta     DL0 + 256,x
        inx
        cpx     #<DL_LEN
        bne     @e
        lda     #<STUBS
        sta     stp
        lda     #>STUBS
        sta     stp+1
        ldx     #NSTUBS
@st:    ldy     #STUB-1
@c:     lda     stub,y
        sta     (stp),y
        dey
        bpl     @c
        jsr     stnext
        dex
        bne     @st
.ifdef __ATARI5200__
        ldx     #9 * STUB - 1   ; the sky's nine: their own form
@sf:    lda     stubf9,x
        sta     STUBS,x
        dex
        cpx     #$FF
        bne     @sf
.endif
        lda     #<vwrap         ; the last stub winds the chain back,
        sta     STUBS + (NSTUBS - 1) * STUB + S_TAIL
        lda     #>vwrap
        sta     STUBS + (NSTUBS - 1) * STUB + S_TAIL + 1
        lda     #<vroad         ; and the top stretch's goes on to wherever the next is
        sta     TOPSTUB + S_TAIL
        lda     #>vroad
        sta     TOPSTUB + S_TAIL + 1
        lda     #NSTUBS - 1
        sta     rc_n
        lda     #$FF
        sta     shown
        lda     #0
        sta     ownp+1
        sta     force
        rts

.ifdef ATARI48
        .code
.endif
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
        sty     savex
        jsr     _palhue
        ldy     savex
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
        ; the sky's stubs: the words', then a shade each
        lda     #<STUBS
        sta     stp
        lda     #>STUBS
        sta     stp+1
        ldx     #0
@st:    ldy     #S_P2
        lda     theme+T_CLOUD
        sta     (stp),y
        ldy     #S_BKF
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
        rts

; void road_reset(void): the heading is to be found again (the car has been
; put somewhere)
_road_reset:
        lda     #0
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        rts

; void road_sync(void): wait for the beam to leave the road's bottom row.
; (A turn of the wait is 18 cycles: the rigs count them. It is kept in one
; page, where a branch costs what it should: f1.cfg aligns its segment.)
        .segment "SYNC"
        .align  32
_road_sync:
@w:     lda     VCOUNT
        cmp     #SYNC_AT
        bcc     @spin
        cmp     #SYNC_TO
        bcc     @go
@spin:  inc     _road_spare
        bne     @w
        inc     _road_spare+1
        jmp     @w
@go:    rts
        SEG_ROWS

; ---- the rows ----------------------------------------------------------------
; On up the screen: x += dx >> 8, dx += the bend's. (The 48K build has no
; room for 48 copies of it: there it is a call, twelve cycles a row.)
.macro  ROWNEXT
.ifdef ATARI48
        jsr     rownext
.else
        ROWSUMS
.endif
.endmacro

.macro  ROWSUMS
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

; A row. zlo and zhi2 are its distance (the low byte, twice the high). Its
; half slice: if that is the last row's, its entry is a plain one; else
; `change` says. Then the strip: the edge's low two bits choose which of
; the row's four, and the rest how far back into it the window is.
.macro  ROWHEAD r, zlo, zhi2
        .local  same
        clc
        lda     eyefrac
        adc     #zlo
        rol     a               ; (the sum's top two bits, nine in all)
        and     #1
        rol     a
        adc     #zhi2
        cmp     lasth
        beq     same
        ldx     #r
        jsr     change          ; A: the row's instruction; the carry set
        .byte   $2C             ; (BIT: over the next two bytes)
same:   lda     #$4D
        sta     ROWENT + 3 * (VIEW_N - 1 - r)
.endmacro

; A near row: hw its half width, lmax1 one more than the furthest right its
; edge may be with some of it still to see, lmin the low byte of the
; furthest left. Its edge is left of the screen as often as on it: then
; the window is 64 bytes further on.
.macro  ROWN    r, zlo, zhi2, hw, lmax1, lmin
        .local  on, gone, next
        ROWHEAD r, zlo, zhi2
        lda     rx+1
        sbc     #hw
.ifdef ATARI48
        and     #$FE            ; (its strips are in two shifts: the edge is on an even pixel)
.endif
        tax
        stx     ledge + r
        lda     rx+2
        sbc     #0
        sta     ledhi + r
        beq     on
        cmp     #$FF
        bne     gone
        cpx     #lmin
        bcc     gone
        ldy     tand3,x
        lda     rowtopn_lo + 4 * r,y
        sbc     tdiv4,x
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 1
        lda     rowtopn_hi + 4 * r,y
        sbc     #0
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 2
        bcs     next            ; (always)
gone:   lda     #<NOTHING
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 1
        lda     #>NOTHING
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 2
        bne     next            ; (always)
on:     cpx     #lmax1
        bcs     gone
        ldy     tand3,x
        lda     rowtop1_lo + 4 * r,y
        sbc     tdiv4,x         ; (the carry is clear: the table is one more)
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 1
        lda     rowtop1_hi + 4 * r,y
        sbc     #0
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 2
next:   ROWNEXT
.endmacro
        .assert >NOTHING <> 0, error, "a branch counts on NOTHING not being in page 0"

; Row FAR_ROW: a far row that always begins a stretch (its interrupt hands
; the players back to the player's own car: sprites.s), so `change` always
; has it.
.macro  ROWZ    r, zlo, zhi2, hwlo, hwhi, lmax1
.ifdef NO_FORCE
        ROWHEAD r, zlo, zhi2
        ROWEDGE r, hwlo, hwhi, lmax1
        .exitmacro
.endif
        clc
        lda     eyefrac
        adc     #zlo
        rol     a
        and     #1
        rol     a
        adc     #zhi2
        ldx     #r
        inc     force
        jsr     change
        sta     ROWENT + 3 * (VIEW_N - 1 - r)
        ROWEDGE r, hwlo, hwhi, lmax1
.endmacro

; A far row: its edge has a bias added (hwlo, hwhi: its half width less
; the bias), so that it is never under 0 while any of the row shows; lmax1
; is one more than the furthest right, with the bias.
.macro  ROWF    r, zlo, zhi2, hwlo, hwhi, lmax1
        ROWHEAD r, zlo, zhi2
        ROWEDGE r, hwlo, hwhi, lmax1
.endmacro

.macro  ROWEDGE r, hwlo, hwhi, lmax1
        .local  on, vis, gone, next
        lda     rx+1
        sbc     #hwlo
        tax
        stx     ledge + r
        lda     rx+2
        sbc     #hwhi
        beq     on
gone:   lda     #<NOTHING
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 1
        lda     #>NOTHING
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 2
        bne     next            ; (always)
on:     cpx     #lmax1
        bcs     gone
        ldy     tand3,x
        lda     rowtop1_lo + 4 * r,y
        sbc     tdiv4,x         ; (the carry is clear: the table is one more)
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 1
        lda     rowtop1_hi + 4 * r,y
        sbc     #0
        sta     ROWENT + 3 * (VIEW_N - 1 - r) + 2
next:   ROWNEXT
.endmacro

.ifdef ATARI48
rownext: ROWSUMS
        rts
.endif

; ---- a frame ----------------------------------------------------------------
; void road_draw(void): a frame, whole (with the screen off)
_road_draw:
.ifndef __ATARI5200__           ; (the 5200's road_pre is in another bank: race.c calls it first)
        jsr     road_pre
.endif
        ; (and on into the rows)

; What may be written only with the beam under the road (after road_sync):
; the sky's scroll, then the rows and their stubs.
road_rows:
        lda     VCOUNT
        sta     _road_begin
.ifndef ATARI48
        ; the sky: its fine scroll, and its strips' addresses if the byte has changed
        lda     fine
        sta     HSCROL
        lda     coarse
        cmp     shown
        beq     @sky
        sta     shown
        .repeat CLOUD_N, n      ; (the backdrop's even lines begin a page, its odd ones half of one)
        .if (n .mod 2) = 0
        sta     DL_CLOUD + 3 * n + 1
        .endif
        .endrepeat
        .repeat HILL_N, n
        .if ((CLOUD_N + n) .mod 2) = 0
        sta     DL_HILL + 3 * n + 1
        .endif
        .endrepeat
        ora     #$80
        .repeat CLOUD_N, n
        .if (n .mod 2) = 1
        sta     DL_CLOUD + 3 * n + 1
        .endif
        .endrepeat
        .repeat HILL_N, n
        .if ((CLOUD_N + n) .mod 2) = 1
        sta     DL_HILL + 3 * n + 1
        .endif
        .endrepeat
.endif
@sky:
        ; the rows
        lda     #$FF
        sta     lasth
        sta     lastk
        sta     lastv
        sta     cur
        lda     #0
        sta     lastb
        sta     nseg
        clc
        lda     eyeslice
        sta     tp0
        and     #3
        sta     zb0
        lda     eyeslice+1
        adc     #>TRACK
        sta     tp0+1
        ldx     #0              ; the line: slices from the eye's
        lda     eyeslice
        ora     eyeslice+1
        beq     @line
        sec
        lda     _road_slices
        sbc     eyeslice
        tax
        lda     _road_slices+1
        sbc     eyeslice+1
        beq     @near
        ldx     #$FF
@near:  cpx     #VIEW_AHEAD + 1
        bcc     @line
        ldx     #$FF
@line:  stx     linek
        ldy     #S_TAIL         ; last frame's hand-back stub goes on as the others do
        lda     ownp+1
        beq     @first
        cmp     #>(STUBS + (NSTUBS - 1) * STUB)
        bne     @plain
        lda     ownp
        cmp     #<(STUBS + (NSTUBS - 1) * STUB)
        bne     @plain
        lda     #<vwrap
        sta     (ownp),y
        iny
        lda     #>vwrap
        bne     @back           ; (always)
@plain: lda     #<vnext
        sta     (ownp),y
        iny
        lda     #>vnext
@back:  sta     (ownp),y
@first: lda     #0
        sta     force
        lda     #<(STUBS + (NSTUBS - 1) * STUB)
        sta     stp
        lda     #>(STUBS + (NSTUBS - 1) * STUB)
        sta     stp+1
        .include "rowcode.inc"
        ; the top stretch: if it is too short, and there is one under it, it
        ; is that one. Its stub is the far hills' own.
        sec
        lda     #VIEW_N
        sbc     lastb
        cmp     #2
        bcs     @ok
        lda     nseg
        beq     @ok
        ldx     lastb
        ldy     ti3,x
        lda     #$4D
        sta     ROWENT,y
        lda     under
        sta     cur
        dec     nseg
@ok:    ldx     cur
        lda     zc_p2,x
        sta     TOPSTUB + S_P2
        lda     zc_bk,x
        sta     TOPSTUB + S_BKF
        lda     zc_p1,x
        sta     TOPSTUB + S_P1
        lda     zc_p0,x
        sta     TOPSTUB + S_P0
        sec
        lda     #NSTUBS
        sbc     nseg
        sta     rc_n
        lda     VCOUNT          ; (was it in time?)
        sta     _road_end
        cmp     #LATE_AT
        bcc     @x
        cmp     #SYNC_AT
        bcs     @x
        inc     _road_late
        bne     @x
        inc     _road_late+1
@x:     rts

; What a frame needs before the beam is waited for: where the eye is, and
; which way it looks. (Nothing the screen shows is written. On the 5200
; this runs with the road on the screen: the strips' bank.)
        SEG_RACE
_road_pre:
road_pre:
.ifdef ATARI48
        ; (and no heading: its sky is plain)
.else
        jsr     eye
        jmp     heading
.endif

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

.ifndef ATARI48                 ; (the 48K build's sky is plain: it has no heading)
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

.endif

        SEG_ROWS
; Row X is in another half slice than the row under it (A): on another
; slice, that slice's bend and its zone's bits; then the row's zone, and
; whether a stretch ends under it. Back with the row's instruction in A,
; the carry set, X spent.
change: sta     lasth
        lsr     a
        tay                     ; the slice, counted from the eye's
        lda     #0
        rol     a
        sta     half
        cpy     lastk
        beq     @zone
        sty     lastk
        lda     (tp0),y
        cmp     lastv
        beq     @bits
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
        ldy     lastk
@bits:  lda     #0
        sta     zline
        cpy     linek
        bcc     @before
        bne     @past
        lda     #8
        sta     zline
@past:  tya                     ; past the line the slices count from it
        sbc     linek
        bcs     @two            ; (always)
@before: tya
        adc     zb0
@two:   and     #3
        asl     a
        sta     zs
@zone:  lda     half
        bne     @or
        lda     zline
@or:    ora     zs
        ldy     cur
        bpl     @have
        sta     cur             ; (the bottom row: its zone is the first stretch's)
@have:  sta     zone
        ldy     force           ; row FAR_ROW: a stretch begins, whatever its zone
        bne     @forced
        cmp     cur
        beq     @plain
        cpx     #FAR_ROW - 1    ; (the row under it may not begin one: there must be two rows to a stretch)
        beq     @soon
        ldy     #SEGS-1         ; no stub for another: the rest is this stretch
        cpx     #FAR_ROW        ; (and under row FAR_ROW one is kept for it)
        bcs     @cap
        dey
@cap:   cpy     nseg
        bcc     @plain
        beq     @plain
        txa
        sec
        sbc     lastb
        cmp     #2
        bcc     @soon
        bcs     @begin          ; (always)
@forced: lda    #0
        sta     force
        ; the stub that is about to be made is the one that runs on this row:
        ; it goes on to hand the players back (the last of them winds the chain too)
        lda     stp
        sta     ownp
        lda     stp+1
        sta     ownp+1
        ldy     #S_TAIL
        lda     nseg
        bne     @mid
        lda     #<vownw
        sta     (stp),y
        iny
        lda     #>vownw
        bne     @tail           ; (always)
@mid:   lda     #<vown
        sta     (stp),y
        iny
        lda     #>vown
@tail:  sta     (stp),y
@begin: lda     cur
        sta     under
        stx     lastb
        tax                     ; the stretch that has ended takes its stub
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
        bcs     @s
        dec     stp+1
@s:     inc     nseg
        lda     zone
        sta     cur
        lda     #$CD
        sec
        rts
@soon:  lda     #$FF            ; too soon after the last change: the next row looks again
        sta     lasth
@plain: lda     #$4D
        sec
        rts
