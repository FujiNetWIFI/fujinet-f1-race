;
; road.s -- the 7800's road (server/internal/look/a78.go has the same, and
; is what this is held to): the lists of lists and the slots' lists as
; they are at the start, and each frame the eye, the backdrop and the 48
; rows, into the set of lists that is not on the screen.
;
; A row is slot `row` of the field. Its list: two objects of the other
; band of ground; its strip, one object or (a near row) two; the player's
; car where it stands; then what else stands there. Each frame a row's
; strip is told where it is (the object's place across), which of its four
; it is (the kerb's colour, the dash: a page of the strips' address) and
; its palette (the road's band); the list of lists is told whether the
; row begins with the ground's objects. Everything else is as road_init
; left it.
;
; The sums (package road, whole 256ths: look.A78View): the road's middle x,
; 256ths of a pixel and a half pixel for rounding, goes up the screen a
; row at a time with its lean dx: x += dx, dx += the slice's bend's.
;
        .export _road_slices, _road_shift, linelo, linehi
        .exportzp eyeslice, eyefrac, dllp
        .import tddx, tcolours, tcloud_lo, tcloud_hi, tcloudx, tcloudw, s1lo, s2lo, s1w, s2w, _thud, tlivery
        .import _skyc, _grassc, _racec, _hudc, _bordc, _dsp_pal, _pend_n
        .importzp _car_slice, _car_frac, _car_lat, buf, buf_r
        .importzp ptr1, ptr2, tmp1, tmp2, tmp3, tmp4

        .include "hw78.inc"
        .include "tables.inc"
        FARX    _road_init
        FARX    _road_theme
        FARX    _road_reset
        FARX    _road_pre
        FARX    _road_rows
        FARX    _road_static

        .assert LAT_D = 6, error, "the eye's sums are written for a step of 6"
        .assert <TRACK = 0 && <SLOTS = 0, error, "the circuit's table and the slots begin a page"
        .assert S_STEP = 192 && S_LEN = 64, error, "a slot's lists are three of 64 bytes"
        .assert <HILLS_AT + 105 <= 256, error, "a line of hills does not cross a page"
        .assert VIEW_N = 48 && NSLOTS = 88, error, "the lists of lists are written for 48 rows in 88 slots"

OWN_UNITS = 160         ; our car is this far in front of the eye, 256ths of a slice
DLLB    = DLLT + 96
W20     = $0C           ; an object of 20 bytes, as a header has it
W21     = $0B
INLINE  = 29             ; the far rows whose sums are in line
HILL0   = VIEW_N        ; the far hills' lowest slot, and the clouds' lowest
CLOUD0  = NSLOTS - CLOUD_SLOT - CLOUD_SLOTS

        .segment "ZEROPAGE"
eyeslice: .res 2
eyefrac:  .res 1
xl:     .res 1          ; the road's middle: 256ths of a pixel,
xm:     .res 1          ; pixels,
xh:     .res 1          ; and whether it is off the screen's left or right
dxl:    .res 1          ; its lean a row
dxm:    .res 1
ddx:    .res 1          ; the slice's bend's
ddxs:   .res 1
lasth:  .res 1          ; the last row's half slice ($FF: look again)
lastk:  .res 1          ; ...and its slice, counted from the eye's
lastv:  .res 1          ; ...and that slice's byte in the circuit's table
tp0:    .res 2          ; the eye's slice in the table
linek:  .res 1          ; the line's slice, counted from the eye's ($FF: out of sight)
zb0:    .res 1          ; the eye's slice's two low bits
half:   .res 1
zs:     .res 1          ; the row's zone, less the half's bit
zline:  .res 1          ; 8 on the line's slice
zhi:    .res 1          ; the zone: twice its set of strips,
zhik:   .res 1          ; ...twice its kerb's alone (a near row's left object),
zdl:    .res 1          ; and where its lists begin, with the set's own 64
dllp:   .res 2          ; row 47's entry in the list of lists being made
crow:   .res 1          ; the row `change` is called for

        .bss
_road_slices: .res 2    ; the lap's slices
_road_shift:  .res 1    ; how far the backdrop has moved, pixels
hb:     .res 2          ; the heading at the start of slice hbs, 256ths of a bend-slice
hbs:    .res 2
lat:    .res 1
linelo: .res 1          ; the rows that show the line: from this one ($FF: none)
linehi: .res 1          ; up to this one, not with it
inline: .res 1
field:  .res 1          ; where the slots' entries begin in a list of lists
theme:  .res THEME_LEN

        .segment "RRODATA"
; a zone (the line 8, the band 4, an odd slice 2, the far half 1): twice
; its set (the kerb white in the far half * 2 + the dash on an even
; slice), twice its kerb's alone, and 8 where its list begins after the
; ground's objects
tzhi:   .byte   2, 6, 0, 4, 2, 6, 0, 4, 2, 6, 0, 4, 2, 6, 0, 4
tzhk:   .byte   0, 2, 0, 2, 0, 2, 0, 2, 0, 2, 0, 2, 0, 2, 0, 2
tzdl:   .byte   8, 8, 8, 8, 0, 0, 0, 0, 8, 8, 8, 8, 0, 0, 0, 0
dllhi:  .byte   >DLL0, >DLL1, >DLL2

        .segment "TCODE"        ; (start-up's own: bank 6)

; ---- at the start -----------------------------------------------------------
; A = a zone of Y+1 lines with list ptr2, into the list of lists at ptr1
; (which goes on three)
entry:  sty     tmp1
        ora     tmp1
        ldy     #0
        sta     (ptr1),y
        iny
        lda     ptr2+1
        sta     (ptr1),y
        iny
        lda     ptr2
        sta     (ptr1),y
        clc
        lda     ptr1
        adc     #3
        sta     ptr1
        bcc     @x
        inc     ptr1+1
@x:     rts

; the zones of nothing over a screen (the carry clear) or under it (set:
; the first has the frame's interrupt)
border: lda     #<EMPTY
        sta     ptr2
        lda     #>EMPTY
        sta     ptr2+1
        bcs     @under
        lda     _dsp_pal
        beq     @n
        lda     #0              ; a 50 Hz console: 50 lines
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #1
        jmp     entry
@n:     lda     #0              ; 25
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #8
        jmp     entry
@under: lda     #$80
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #15
        jsr     entry
        lda     #0
        ldy     #15
        jmp     entry

; ptr2 = slot X's list (a slot under PSLOTS) in set tmp3 (0 to 2): 64
; bytes each, a slot's three side by side. X is kept.
cell:   txa
        asl     a
        sta     tmp4
        txa
        clc
        adc     tmp4
        adc     tmp3            ; three times the slot, and the set
        sta     tmp4
        lsr     a
        lsr     a
        clc
        adc     #>SLOTS
        sta     ptr2+1
        lda     tmp4
        and     #3
        tay
        lda     sixty4,y
        sta     ptr2
        rts
sixty4: .byte   0, 64, 128, 192

; ptr2 = the list of the clouds' slot A (0 the lowest) in set tmp3: ten
; bytes each, a slot's three side by side
ccell:  sta     tmp4
        asl     a
        clc
        adc     tmp4
        adc     tmp3            ; three times the slot, and the set: ten bytes each
        sta     tmp4
        asl     a
        asl     a
        clc
        adc     tmp4
        asl     a
        clc
        adc     #<CLOUDS
        sta     ptr2
        lda     #>CLOUDS
        adc     #0
        sta     ptr2+1
        rts
        .assert CLOUD_SLOTS * C_STEP < 256, error, "the clouds' lists are under a page"

; void road_init(void): the lists of lists and the slots' lists. Once, at
; start-up, with the display off.
_road_init:
        lda     #FONT_PAGE
        sta     CHARBASE
        ; a list of nothing
        lda     #0
        sta     EMPTY
        sta     EMPTY+1
        ; the text screen's rows' lists: two objects of twenty letters
        lda     #<TXDL
        sta     ptr1
        lda     #>TXDL
        sta     ptr1+1
        lda     #<TEXT
        sta     ptr2
        lda     #>TEXT
        sta     ptr2+1
        ldx     #24
@trow:  lda     #0
        jsr     letters
        lda     #80
        jsr     letters
        ldy     #1
        lda     #0
        sta     (ptr1),y
        clc
        lda     ptr1
        adc     #2
        sta     ptr1
        bcc     @t1
        inc     ptr1+1
@t1:    dex
        bne     @trow
        ; its list of lists, and the blank screen's
        lda     #<DLLT
        sta     ptr1
        lda     #>DLLT
        sta     ptr1+1
        clc
        jsr     border
        lda     #<TXDL
        sta     ptr2
        lda     #>TXDL
        sta     ptr2+1
        ldx     #24
@tz:    lda     #$80
        ldy     #7
        jsr     entry
        clc
        lda     ptr2
        adc     #12
        sta     ptr2
        bcc     @tz1
        inc     ptr2+1
@tz1:   dex
        bne     @tz
        sec
        jsr     border
        lda     #<DLLB
        sta     ptr1
        lda     #>DLLB
        sta     ptr1+1
        clc
        jsr     border
        ldx     #12
@bz:    lda     #0
        ldy     #15
        jsr     entry
        dex
        bne     @bz
        sec
        jsr     border
        ; the race's three, and the slots' lists in each set
        lda     #12
        ldx     _dsp_pal
        beq     @fo
        lda     #18
@fo:    sta     field
        lda     #2
        sta     tmp3
@set:   ldx     tmp3
        lda     dllpg,x
        jsr     racell
        jsr     cells
        dec     tmp3
        bpl     @set
        rts
dllpg:  .byte   >DLL0, >DLL1, >DLL2

; the slots' lists of set tmp3
cells:  ldx     #PSLOTS - 1
@slot:  jsr     cell
        ldy     #63             ; nothing, then what it is
        lda     #0
@clr:   sta     (ptr2),y
        dey
        bpl     @clr
        cpx     #VIEW_N
        bcs     @sky
        ; a row: the other ground, twice; its strips' addresses' low bytes and widths
        ldy     #S_GRASS
        lda     #0
        jsr     ground
        lda     #80
        jsr     ground
        lda     s1lo,x
        ldy     #S_ROAD
        sta     (ptr2),y
        iny
        lda     s1w,x           ; (palette 0: the road, red, white)
        sta     (ptr2),y
        cpx     #NEAR_N
        bcs     @far
        lda     s2lo,x
        ldy     #S_ROAD + 4
        sta     (ptr2),y
        iny
        lda     s2w,x
        sta     (ptr2),y
        bne     @next           ; (its headers' pages and places: every frame)
@far:   cpx     #OWN_ROW + OWN_SLOTS    ; a far row that the player's car stands in: an object of nothing
        bcs     @next                   ; in the second's place, so that the car's is where it is
        ldy     #S_ROAD + 5
        lda     #$1F
        sta     (ptr2),y
        iny
        lda     #>GRASS_AT
        sta     (ptr2),y
        iny
        lda     #160
        sta     (ptr2),y
        bne     @next
        ; the far hills: two objects of a line of them (their addresses'
        ; low bytes and their places: each frame); over them, nothing
@sky:   cpx     #HILL0 + HILL_SLOTS
        bcs     @next
        txa
        sec
        sbc     #HILL0
        asl     a
        adc     #>HILLS_AT      ; (the carry is clear: the slot's lower line is two pages a slot up)
        pha
        ldy     #S_ROAD + 1
        lda     #$60 | W21
        sta     (ptr2),y
        iny
        pla
        pha
        sta     (ptr2),y
        ldy     #S_ROAD + 5
        lda     #$60 | W20
        sta     (ptr2),y
        iny
        pla
        sta     (ptr2),y
@next:  dex
        bmi     @clouds
        jmp     @slot
        ; the clouds' slots: two objects of the clouds' lines (their places: each frame)
@clouds: ldx    #CLOUD_SLOTS - 1
@cl:    txa
        jsr     ccell
        txa
        asl     a
        sta     tmp1
        ldy     #0
        lda     tcloud_lo
        sta     (ptr2),y
        iny
        lda     tcloudw
        sta     (ptr2),y
        iny
        clc
        lda     tcloud_hi
        adc     tmp1
        sta     (ptr2),y
        ldy     #4
        lda     tcloud_lo+1
        sta     (ptr2),y
        iny
        lda     tcloudw+1
        sta     (ptr2),y
        iny
        clc
        lda     tcloud_hi+1
        adc     tmp1
        sta     (ptr2),y
        ldy     #8
        lda     #0
        sta     (ptr2),y
        iny
        sta     (ptr2),y
        dex
        bpl     @cl
        rts
        .assert >GRASS_AT <> 0 && >HILLS_AT <> 0, error, "a branch counts on these"
        .assert HILL0 + HILL_SLOTS <= PSLOTS, error, "the far hills' slots have lists"
        .assert C_LEN = 10, error, "a cloud slot's list is two objects and its end"

; an object of the other ground at A across, into (ptr2),y on
ground: pha
        lda     #<GRASS_AT
        sta     (ptr2),y
        iny
        lda     #$40 | W20
        sta     (ptr2),y
        iny
        lda     #>GRASS_AT
        sta     (ptr2),y
        iny
        pla
        sta     (ptr2),y
        iny
        rts

; a text row's object: twenty letters at (ptr2) on, A across, into (ptr1)
; on; both go on
letters: pha
        ldy     #0
        lda     ptr2
        sta     (ptr1),y
        iny
        lda     #$60            ; letters: one of them to each byte there
        sta     (ptr1),y
        iny
        lda     ptr2+1
        sta     (ptr1),y
        iny
        lda     #W20
        sta     (ptr1),y
        iny
        pla
        sta     (ptr1),y
        clc
        lda     ptr1
        adc     #5
        sta     ptr1
        bcc     @a
        inc     ptr1+1
@a:     clc
        lda     ptr2
        adc     #20
        sta     ptr2
        bcc     @b
        inc     ptr2+1
@b:     rts

; the race's list of lists at page A, for set tmp3: the words' two rows,
; the 88 slots (the top one first), the frame's. A slot's entry has an
; interrupt if it is the first (the words are over), a step of the sky's
; shade, or the road's top row. The sky's slots have a list of nothing,
; but for the clouds'.
racell: sta     ptr1+1
        lda     #0
        sta     ptr1
        clc
        jsr     border
        lda     #<HUDDL
        sta     ptr2
        lda     #>HUDDL
        sta     ptr2+1
        lda     #0
        ldy     #7
        jsr     entry
        lda     #<(HUDDL + 24)
        sta     ptr2
        lda     #0
        ldy     #7
        jsr     entry
        ldx     #NSLOTS - 1
        lda     #SKY_STEP
        sta     tmp2            ; slots to the next step of the sky
@slot:  cpx     #PSLOTS
        bcs     @sky
        jsr     cell            ; a row, the far hills: from its road's objects; over them: from the pictures
        lda     #S_ROAD
        cpx     #HILL0 + HILL_SLOTS
        bcc     @from
        lda     #S_OWN
@from:  clc
        adc     ptr2
        sta     ptr2
        bne     @at             ; (always)
@sky:   lda     #<EMPTY
        sta     ptr2
        lda     #>EMPTY
        sta     ptr2+1
        cpx     #CLOUD0
        bcc     @at
        cpx     #CLOUD0 + CLOUD_SLOTS
        bcs     @at
        txa
        sec
        sbc     #CLOUD0
        jsr     ccell
@at:    lda     #0
        cpx     #NSLOTS - 1
        beq     @int
        cpx     #VIEW_N - 1
        beq     @int
        bcc     @plain
        dec     tmp2
        bne     @plain
        ldy     #SKY_STEP
        sty     tmp2
@int:   lda     #$80
@plain: ldy     #1
        jsr     entry
        dex
        bpl     @slot
        sec
        jmp     border
        .assert <EMPTY <> 0, error, "a branch counts on the list of nothing not beginning a page"

; void __fastcall__ road_theme(uint8_t n): the circuit's colours
_road_theme:
        tax
        lda     #0
        cpx     #0
        beq     @at
@mul:   clc
        adc     #THEME_LEN
        dex
        bne     @mul
@at:    tax
        ldy     #0
@copy:  lda     tcolours,x
        jsr     hue
        sta     theme,y
        inx
        iny
        cpy     #THEME_LEN
        bne     @copy
        rts

; A = a colour as this console shows it (a 50 Hz one's hues are one on)
hue:    pha
        lda     _dsp_pal
        beq     @same
        pla
        cmp     #$10
        bcc     @x
        clc
        adc     #$10
        bcc     @x
        ora     #$10            ; (past the last: the first)
@x:     rts
@same:  pla
        rts

; void road_static(void): the race's colours to the chip and to the
; interrupts (the theme's; the cars' by their seats: race.c's race_livery
; is ours). With the display off or a text screen on.
        .import _race_livery
_road_static:
        ldx     #7
@sky:   lda     theme,x
        sta     _skyc,x
        dex
        bpl     @sky
        lda     theme+8         ; the ground
        sta     _grassc
        lda     theme+9         ; palette 0: the road, red, white
        sta     P0C1
        lda     theme+11
        sta     P0C2
        lda     theme+12
        sta     P0C3
        sta     P4C3
        lda     theme+13        ; palette 2: the other ground, the dark leaf, the trunk
        sta     P2C1
        lda     theme+14
        sta     P2C1+1
        lda     theme+15
        sta     P2C1+2
        lda     theme+16        ; palette 3: the far hills, the nearer
        sta     P3C1
        lda     theme+17
        sta     P3C3
        ; palette 4: ours, black, white; 1 and 5 to 7: two cars each and black
        ldx     _race_livery
        lda     tlivery,x
        jsr     hue
        sta     P4C1
        lda     _thud+3
        sta     _racec
        sta     P1C1+2
        sta     P5C3
        sta     P6C3
        sta     P7C3
        ldx     #0              ; the others, in the order of their seats
        ldy     #0
@seat:  cpx     _race_livery
        beq     @skip
        lda     tlivery,x
        jsr     hue
        sta     cars,y
        iny
@skip:  inx
        cpx     #8
        bne     @seat
        lda     _thud+3         ; (an eighth, when ours is none of them: black)
        sta     cars,y
        lda     cars
        sta     P1C1
        lda     cars+1
        sta     P1C1+1
        lda     cars+2
        sta     P5C1
        lda     cars+3
        sta     _racec+1
        lda     cars+4
        sta     P6C1
        lda     cars+5
        sta     _racec+2
        lda     cars+6
        sta     P7C1
        lda     cars+7
        sta     _racec+3
        ldx     #2              ; the words': white, the time's yellow, the dark lamps' (the fourth
@hud:   lda     _thud,x         ; is the lit lamps': race.c)
        sta     _hudc,x
        dex
        bpl     @hud
        lda     #7              ; the sky's steps
        sta     _pend_n
        lda     #0
        sta     _bordc
        rts
        .bss
cars:   .res 9
        .segment "TCODE"
; void road_reset(void): a circuit has come, or the car is somewhere else
_road_reset:
        lda     #0
        sta     hb
        sta     hb+1
        sta     hbs
        sta     hbs+1
        rts

; ---- a frame ----------------------------------------------------------------
; void road_pre(void): the eye, and the backdrop where its heading has it
_road_pre:
        jsr     eye
        jsr     heading
        ldx     buf_r
        ; the far hills: a window of 41 bytes on each line, in two objects
        lda     _road_shift
        lsr     a
        lsr     a
        clc
        adc     #<HILLS_AT
        .repeat HILL_SLOTS, n
        sta     SLOTS + S_STEP * (HILL0 + n) + S_ROAD,x
        .endrepeat
        adc     #21             ; (the carry is clear: a line does not cross a page)
        .repeat HILL_SLOTS, n
        sta     SLOTS + S_STEP * (HILL0 + n) + S_ROAD + 4,x
        .endrepeat
        lda     _road_shift     ; ...the first as far left of the screen as the window's byte begins
        and     #3
        eor     #$FF
        clc
        adc     #1
        .repeat HILL_SLOTS, n
        sta     SLOTS + S_STEP * (HILL0 + n) + S_ROAD + 3,x
        .endrepeat
        clc
        adc     #84
        .repeat HILL_SLOTS, n
        sta     SLOTS + S_STEP * (HILL0 + n) + S_ROAD + 7,x
        .endrepeat
        ; the clouds: each where it is in the backdrop, less the scroll
        ldx     buf
        ldy     ten,x
        sec
        lda     tcloudx
        sbc     _road_shift
        .repeat CLOUD_SLOTS, n
        sta     CLOUDS + C_STEP * n + 3,y
        .endrepeat
        sec
        lda     tcloudx+1
        sbc     _road_shift
        .repeat CLOUD_SLOTS, n
        sta     CLOUDS + C_STEP * n + 7,y
        .endrepeat
        rts
ten:    .byte   0, C_LEN, 2 * C_LEN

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
        ; x = 80.5 pixels - lat * 288;  dx = lat * 6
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
        ; d = |lat| * 6
        lda     tmp1
        asl     a
        sta     dxl
        lda     #0
        rol     a
        sta     dxm             ; |lat| * 2
        lda     dxl
        asl     a
        sta     tmp2
        lda     dxm
        rol     a
        sta     tmp3            ; |lat| * 4
        clc
        lda     dxl
        adc     tmp2
        sta     dxl
        lda     dxm
        adc     tmp3
        sta     dxm
        lda     lat
        bmi     @left
        ; right of the middle: x = $5080 - p; dx as it is
        sec
        lda     #$80
        sbc     ptr2
        sta     xl
        lda     #$50
        sbc     ptr2+1
        sta     xm
        lda     #0
        sbc     #0
        sta     xh
        rts
        ; left: x = $5080 + p; dx negated
@left:  clc
        lda     #$80
        adc     ptr2
        sta     xl
        lda     #$50
        adc     ptr2+1
        sta     xm
        lda     #0
        adc     #0
        sta     xh
        sec
        lda     #0
        sbc     dxl
        sta     dxl
        lda     #0
        sbc     dxm
        sta     dxm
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

        SEG_ROWS

; ---- the rows -----------------------------------------------------------------
; Row `crow` is in another half slice than the row under it (A): on another
; slice, that slice's bend and its zone's bits; then the row's zone, as
; the rows' stores want it. X is kept.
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
        lda     tddx,y
        sta     ddx
        asl     a               ; its sign, a byte of it
        lda     #0
        sbc     #0
        eor     #$FF
        sta     ddxs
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
        tay
        lda     tzhi,y
        sta     zhi
        lda     tzhk,y
        sta     zhik
        lda     tzdl,y
        ora     buf_r
        sta     zdl
        cpy     #8              ; the line: its rows are noted (the pictures' code paints it)
        bcs     @line
        lda     inline
        beq     @x
        lda     #0
        sta     inline
        lda     crow
        sta     linehi
@x:     rts
@line:  lda     inline
        bne     @x
        inc     inline
        lda     crow
        sta     linelo
        lda     #VIEW_N
        sta     linehi
        rts

; on up the screen: x += dx, dx += the bend's. (The lean is two bytes,
; signed: x's top byte moves when the sum of the low two carries and the
; lean is not negative, or does not and it is.)
.macro  ROWSUMS
        .local  neg, done
        clc
        lda     xl
        adc     dxl
        sta     xl
        lda     xm
        adc     dxm
        sta     xm
        lda     dxm
        bmi     neg
        bcc     done
        inc     xh
        bcs     done            ; (always)
neg:    bcs     done
        dec     xh
done:   clc
        lda     dxl
        adc     ddx
        sta     dxl
        lda     dxm
        adc     ddxs
        sta     dxm
.endmacro
rownext:
        ROWSUMS
        rts

; A row's half slice: if that is the last row's, nothing; else `change`.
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
        ldy     #r
        sty     crow
        jsr     change
same:
.endmacro

; An object of a row's strip: it begins `edge` pixels left of the road's
; middle, is w bytes wide as a header has it, and may begin as far left
; as lmin (the low byte: the high is $FF) with some of it still on the
; screen. Its place across and its strips' page with the zone's set (zp:
; which) into the header at `at`; off the screen, it is put at 160, where
; nothing of it shows.
.macro  ROWOBJ  at, edge, lmin, w, base, zp
        .local  on, gone, put
        sec
        lda     xm
        sbc     #edge
        tay
        lda     xh
        sbc     #0
        beq     on
        cmp     #$FF
        bne     gone
        cpy     #lmin
        bcs     put
gone:   ldy     #160
        bne     put
on:     cpy     #160
        bcs     gone
put:    tya
        sta     at + 3,x
        lda     zp
        ora     #>(base)
        sta     at + 2,x
        .assert (>(base) & 7) = 0 || ((>(base) & 3) = 0 && .xmatch(zp, zhik)), error, "a row's strips' page must have room for the set"
.endmacro

; whether the row's list begins with the other ground, in the list of lists
.macro  ROWBAND r
        lda     zdl
        clc
        adc     #<(SLOTS + S_STEP * r)
        ldy     #3 * (VIEW_N - 1 - r) + 2
        sta     (dllp),y
.endmacro

; on up the screen: in line for the far rows (the bank has no room for 48
; of it), a call for the rest
.macro  ROWNEXT r
.if r >= VIEW_N - INLINE
        ROWSUMS
.else
        jsr     rownext
.endif
.endmacro

.macro  ROWF    r, zlo, zhi2, edge, lmin, w, base
        ROWHEAD r, zlo, zhi2
        ROWOBJ  SLOTS + S_STEP * r + S_ROAD, edge, lmin, w, base, zhi
        ROWBAND r
        ROWNEXT r
.endmacro

.macro  ROWN    r, zlo, zhi2, edge, lmin, w, base, edge2, lmin2, w2, base2
        ROWHEAD r, zlo, zhi2
        ROWOBJ  SLOTS + S_STEP * r + S_ROAD, edge, lmin, w, base, zhik
        ROWOBJ  SLOTS + S_STEP * r + S_ROAD + 4, edge2, lmin2, w2, base2, zhi
        ROWBAND r
        ROWNEXT r
.endmacro

; void road_rows(void): the 48 rows, into the set of lists being made
_road_rows:
        lda     #$FF
        sta     lasth
        sta     lastk
        sta     lastv
        sta     linelo
        lda     #0
        sta     inline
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
        clc                     ; row 47's entry in this set's list of lists
        lda     field
        adc     #3 * (NSLOTS - VIEW_N)
        sta     dllp
        ldx     buf
        lda     dllhi,x
        sta     dllp+1
        ldx     buf_r
        .include "rowcode.inc"
        rts
