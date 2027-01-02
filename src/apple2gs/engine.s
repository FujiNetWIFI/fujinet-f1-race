;
; engine.s -- the race's picture on the Apple IIgs: the 65816's own code, in
; bank 1 (server/internal/look/iigs.go is the picture it is held to).
;
; The road is a hundred lines in the chip's fill mode: a pixel of colour 0
; takes the colour of the one before, so a line of road is the eight places
; where its colour changes, and a frame is those bytes taken from where
; they were and put where they are (rows.inc, written by cmd/gsgen). The
; bands' shades, the kerb's two colours and the dash are palettes, a byte a
; line.
;
; A frame is two calls. think: where the eye is, each row's middle and
; palette (sums.inc), what is in sight and how large. draw: from the
; blank's start, ahead of the beam all the way down: the last frame's
; pictures are taken off; the rows are plotted from the horizon down, and
; each picture is put up as soon as the row its foot is on is there; then
; the player's car (only if something has touched it), the words, the sky.
;
; A picture is its lines' bytes, whole (nothing is seen through it); where
; a line of it ends, the line is given again the colour it has there, or
; the fill would run on with the picture's.
;
        .setcpu "65816"
        .include "gs.inc"
        .include "gstab.inc"
        .include "engtab.inc"

        .import zrow, hwrow, class_wi, widths, ddx, edges
        .import own_at, sky_scb, sun
        .import glyphs : far, livery_map : far, pic_at : far, palettes : far, text_pals : far, same_pal : far
        .import slots : far, ownbuf : far, slot_has : far
        .importzp _car_slice, _car_frac, _car_lat
        .import _vbi_count, _road_slices, _things, _thing_n
        .import _o_n, _o_seat, _o_slice_lo, _o_slice_hi, _o_frac_hi, _o_lat

KSIGN   = 0                     ; a thing's kind (internal/track)
KTREE   = 1
KPOST   = 2
KSTAND  = 3
KARROW  = 4
GCAR    = 0                     ; a picture's (internal/look)
GTREE   = 2
GPOST   = 3
GSIGN   = 4
GARROW  = 7
OBMAX   = 20
LATE_BY = 20                    ; a frame may begin so many lines into the blank
VA      = AHEAD                 ; the ring's last slice

        .segment "B1CODE"
        .a16
        .i16
        jmp     (calls,x)
calls:  .addr   think, draw, race_on, paint_own, cells, text_on, wipe_all, dark, redo, lit

; the blanks since the last look counted (the latch: low.s, clk_init)
vpoll:  sep     #$20
        .a8
        lda     f:$00C046
        and     #$08
        beq     :+
        sta     f:$00C047
        inc     z:VBLS
:       rep     #$20
        .a16
        rts

; the line the beam is on, from the blank's start (line 192): A, 0 to 261
raster: sep     #$20
        .a8
        lda     f:$00C02F       ; (bit 7: V0)
        asl
        lda     f:$00C02E
        rol
        rep     #$20
        .a16
        and     #$FF
        sec
        sbc     #192
        bcs     :+
        adc     #262
:       rts

; ---- what is to be seen -----------------------------------------------------

think:  jsr     vpoll
        ; the eye: 160/256 of a slice behind the car
        sep     #$20
        .a8
        lda     f:$000000+_car_frac+1
        sec
        sbc     #160
        sta     z:EFRAC
        stz     z:EFRAC+1
        rep     #$20
        .a16
        lda     f:$000000+_car_slice
        sbc     #0
        bcs     :+
        adc     f:$000000+_road_slices
:       sta     z:ESLICE
        ; the ring of slices from there on
        cmp     z:RSLICE
        beq     @ring
        sec
        sbc     z:RSLICE
        bcs     :+
        adc     f:$000000+_road_slices
:       cmp     #5
        bcs     @anew
        tax
:       phx
        jsr     ring_on
        plx
        dex
        bne     :-
        bra     @ring
@anew:  jsr     ring_new
@ring:  ; the heading there: HB and the bend times the fraction
        ldx     z:ESLICE
        lda     f:$000000+TRACK,x
        and     #$0F
        sec
        sbc     #7
        beq     @flat
        bmi     @left
        tax
        lda     z:HB
        clc
:       adc     z:EFRAC
        clc
        dex
        bne     :-
        bra     @head
@left:  eor     #$FFFF
        inc
        tax
        lda     z:HB
        sec
:       sbc     z:EFRAC
        sec
        dex
        bne     :-
        bra     @head
@flat:  lda     z:HB
@head:  sta     z:HEAD
        asl
        asl
        xba
        and     #$FF
        sta     z:HSN           ; head >> 6
        lda     z:HEAD
        asl
        xba
        and     #$FF
        sta     z:CSN           ; head >> 7
        lda     z:RBASE
        asl
        asl
        sta     z:EHALF
        lda     f:$000000+_car_lat
        xba
        and     #$FF
        bit     #$80
        beq     :+
        ora     #$FF00
:       sta     z:LAT
        jsr     rows_sum
        jsr     vpoll
        jsr     sight
        jsr     own_look
        jsr     paint_cars
        jsr     vpoll
        jsr     raster
        sta     z:THUNK
        rtl

; the circuit has changed, or the car has been put somewhere: all anew
redo:   lda     #$FFFF
        sta     z:RSLICE
        rtl

; slice A's curve: -7 to 7
curve:  tax
        lda     f:$000000+TRACK,x
        and     #$0F
        sec
        sbc     #7
        rts

; the ring a slice on
ring_on:
        lda     z:RSLICE
        jsr     curve
        xba
        and     #$FF00
        clc
        adc     z:HB
        sta     z:HB
        lda     z:RSLICE
        inc
        cmp     f:$000000+_road_slices
        bcc     :+
        lda     #0              ; round the lap: the heading, and the things, from the start
        sta     z:HB
        stz     z:FIRST
:       sta     z:RSLICE
        lda     z:RBASE
        inc
        and     #127
        sta     z:RBASE
        jsr     first_on
        lda     #VA
        bra     fill

; the ring from ESLICE on, whole
ring_new:
        stz     z:FIRST
        stz     z:RBASE
        stz     z:HB
        lda     z:ESLICE
        beq     @at
        dec
@sum:   pha
        jsr     curve
        clc
        adc     z:HB
        sta     z:HB
        pla
        dec
        bpl     @sum
        lda     z:HB
        xba
        and     #$FF00
        sta     z:HB
@at:    lda     z:ESLICE
        sta     z:RSLICE
        jsr     first_on
        lda     #0
:       pha
        jsr     fill
        pla
        inc
        cmp     #VA+1
        bne     :-
        rts

; the first thing at or past the ring's slice
first_on:
        lda     f:$000000+_thing_n
        and     #$FF
        asl
        asl
        sta     z:TN
        ldx     z:FIRST
:       cpx     z:TN
        bcs     :+
        lda     f:$000000+_things,x
        cmp     z:RSLICE
        bcs     :+
        inx
        inx
        inx
        inx
        bra     :-
:       stx     z:FIRST
        rts

; the ring's slice A (0 the eye's): its two halves' palettes and lean, in
; both of its places
fill:   sta     z:T0
        clc
        adc     z:RBASE
        and     #127
        asl
        asl
        tay
        lda     z:RSLICE
        clc
        adc     z:T0
        cmp     f:$000000+_road_slices
        bcc     :+
        sbc     f:$000000+_road_slices
:       sta     z:T1
        jsr     curve
        clc
        adc     #7
        asl
        tax
        lda     f:ddx,x
        sta     HLEAN,y
        sta     HLEAN+2,y
        sta     HLEAN+512,y
        sta     HLEAN+514,y
        lda     z:T1
        beq     @line
        and     #3              ; (slice >> 1 & 1) << 2 | (slice & 1) << 1
        asl
        bit     #4
        bne     :+
        bra     @zone
:       ; (bit 1 of the slice is the band, bit 0 the dash: as they are, a place up)
@zone:  ora     #$20
        sta     HZONE,y
        sta     HZONE+512,y
        inc
        bra     @half
@line:  lda     #$28
        sta     HZONE,y
        sta     HZONE+512,y
        lda     #$21
@half:  sta     HZONE+2,y
        sta     HZONE+514,y
        rts

; the rows' sums: EFRAC, EHALF, LAT
        .assert LATX = 576 .and LATD = 6, error, "the steps across are not what is reckoned here"
rows_sum:
        ; x = X0 - lat * LATX; dx = lat * LATD + bias
        lda     z:LAT
        bpl     :+
        eor     #$FFFF
        inc
:       sta     z:T0
        asl
        sta     z:T1
        asl
        clc
        adc     z:T1
        sta     z:T1            ; lat * 6
        lda     z:T0            ; lat * 576 = lat * 512 + lat * 64
        xba                     ; (under 128: in the high byte)
        lsr
        lsr
        sta     z:T2            ; * 64
        stz     z:T3
        asl
        rol     z:T3
        asl
        rol     z:T3
        asl
        rol     z:T3            ; * 512
        clc
        adc     z:T2
        sta     z:T2
        bcc     :+
        inc     z:T3
:       lda     z:LAT
        bmi     @neg
        lda     #.loword(X0)
        sec
        sbc     z:T2
        sta     z:SX
        lda     #.hiword(X0)
        sbc     z:T3
        sta     z:SX+2
        lda     #LEANBIAS
        clc
        adc     z:T1
        sta     z:SDX
        bra     @go
@neg:   lda     #.loword(X0)
        clc
        adc     z:T2
        sta     z:SX
        lda     #.hiword(X0)
        adc     z:T3
        sta     z:SX+2
        lda     #LEANBIAS
        sec
        sbc     z:T1
        sta     z:SDX
@go:    clc
        .include "sums.inc"
        rts

; a row's word that is not plain (the sums): A its middle and twice its bias
sum_odd:
        lsr
        bcc     :+
        adc     #ROWPHASE-1
:       ora     #$8000
        clc
        rts

; ---- the pictures in sight --------------------------------------------------
; A list of them, the farthest row first; of two on a row, as they were
; found: the things from the nearest, then the cars.
sight:  lda     z:OSET          ; the last frame's list is the one to be taken off
        ldx     z:PSET
        sta     z:PSET
        stx     z:OSET
        lda     z:OBJN
        sta     z:OBJP
        stz     z:OBJN
        stz     z:SEAT
        ; the things, from the first at or past the eye
        lda     z:TN
        bne     *+5
        brl     @cars
        lsr
        lsr
        cmp     #SPR_LOOK
        bcc     :+
        lda     #SPR_LOOK
:       sta     z:SEEN
        ldx     z:FIRST
        cpx     z:TN
        bcc     @thing
        ldx     #0
@thing: stx     z:TH
        lda     f:$000000+_things,x
        sec
        sbc     z:ESLICE
        bcs     :+
        adc     f:$000000+_road_slices
:       cmp     #(Z_THINGS >> 8) + 2
        bcc     *+5
        brl     @cars           ; (out of sight, and so is every one after it)
        xba
        sec
        sbc     z:EFRAC
        bcc     @next
        cmp     #Z_THINGS + 1
        bcs     @cars
        cmp     #Z_NEAR
        bcc     @next
        sta     z:DZ
        lda     f:$000000+_things+2,x ; its kind, its side; which of the signs
        sta     z:T0
        and     #$07
        cmp     #KARROW+1
        bcs     @next
        asl
        tax
        lda     f:kinds,x
        bmi     @next
        sta     z:KIND
        lda     f:classes,x
        sta     z:CLS
        lda     f:lats,x
        sta     z:PLAT
        lda     z:T0
        bit     #$30
        beq     @next
        bit     #$10
        beq     :+
        lda     z:PLAT
        eor     #$FFFF
        inc
        sta     z:PLAT
        lda     z:T0
:       cpx     #KARROW*2
        bne     :+
        bit     #$40
        beq     @put
        inc     z:KIND
        bra     @put
:       cpx     #KSIGN*2
        bne     @put
        xba
        and     #$03
        clc
        adc     z:KIND
        sta     z:KIND
@put:   jsr     place
@next:  dec     z:SEEN
        beq     @cars
        lda     z:TH
        clc
        adc     #4
        tax
        cpx     z:TN
        bcs     *+5
        brl     @thing
        ldx     #0
        brl     @thing
        ; the other cars
@cars:  lda     f:$000000+_o_n
        and     #$FF
        beq     @x
        sta     z:SEEN
        stz     z:TH
@car:   ldx     z:TH
        sep     #$20
        .a8
        lda     f:$000000+_o_frac_hi,x
        sec
        sbc     z:EFRAC
        sta     z:DZ
        lda     f:$000000+_o_slice_hi,x
        xba
        lda     f:$000000+_o_slice_lo,x
        rep     #$20
        .a16
        sbc     z:ESLICE
        bcs     :+
        adc     f:$000000+_road_slices
:       cmp     #(Z_FAR >> 8) + 1
        bcs     @nc
        sep     #$20
        .a8
        sta     z:DZ+1
        rep     #$20
        .a16
        lda     z:DZ
        cmp     #Z_FAR + 1
        bcs     @nc
        cmp     #Z_NEAR
        bcc     @nc
        lda     f:$000000+_o_lat,x
        and     #$FF
        bit     #$80
        beq     :+
        ora     #$FF00
:       sta     z:PLAT
        lda     f:$000000+_o_seat,x
        and     #$07
        sta     z:SEAT
        stz     z:CLS
        stz     z:KIND
        jsr     place
@nc:    inc     z:TH
        dec     z:SEEN
        bne     @car
@x:     rts

        .pushseg
        .segment "B1DATA"
kinds:  .word   GSIGN, GTREE, GPOST, $FFFF, GARROW
classes: .word  300, 100, 200, 0, 400
lats:   .word   98, 124, 98, 0, 98
        .popseg

; A picture into the list: DZ its distance, PLAT across, KIND and CLS, SEAT
; whose car
place:  ; the row: the first as far as it or farther
        ldx     #0
        lda     z:DZ
        dec
.repeat 7, I
        cmp     f:zrow + 2 * ((64 >> I) - 1),x
        bcc     :+
        txa
        clc
        adc     #2 * (64 >> I)
        tax
        lda     z:DZ
        dec
:
.endrepeat
        txa
        lsr
        sta     z:ROWK
        stx     z:T5            ; twice the row
        clc
        adc     z:CLS
        tax
        lda     f:class_wi,x
        and     #$FF
        cmp     #$FF
        bne     :+
        rts
:       asl
        sta     z:WI            ; twice the width's number
        ; its left edge: the road's middle there + lat * half the road's width >> 6 - half its own
        ldx     z:T5
        lda     f:rowoff,x
        tax
        lda     f:ROWDP,x
        asl
        bit     #$1000
        beq     :+
        eor     #$1001
:       sta     z:T4            ; the middle and twice the row's bias
        ldx     z:T5
        lda     f:bias2,x
        sta     z:T3
        lda     f:hwrow,x
        sta     z:T0            ; times |lat|
        lda     z:PLAT
        bpl     :+
        eor     #$FFFF
        inc
:       sta     z:T1
        lda     #0
@mul:   lsr     z:T1
        bcc     :+
        clc
        adc     z:T0
:       asl     z:T0
        ldy     z:T1
        bne     @mul
        ldy     z:PLAT
        bpl     :+
        eor     #$FFFF
        inc
:       clc
        adc     #$8000
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #$0200
        clc
        adc     z:T4
        sec
        sbc     z:T3
        sta     z:T4
        ldx     z:WI
        lda     f:widths,x
        sta     z:T1
        lsr
        sta     z:T2
        lda     z:T4
        sec
        sbc     z:T2
        sta     z:T4            ; x
        stz     z:T2            ; (on a byte's first pixel)
        lda     z:KIND
        bne     @even
        lda     z:T1
        cmp     #EVEN_W
        bcs     @even
        lda     z:T4
        lsr
        bcc     @even
        inc     z:T2
@even:  lda     z:T4
        and     #$FFFE
        ora     z:T2
        bmi     :+
        cmp     #320
        bcc     *+5
        brl     @no
        bra     @in
:       clc                     ; off the left, all of it?
        adc     z:T1
        bpl     *+5
        brl     @no
        bne     @in
        brl     @no
@in:    lda     z:T4            ; its byte across, signed
        cmp     #$8000
        ror
        sta     z:XBYTE
        ; a car that hides one behind it but for a sliver (an eighth of its
        ; width and a little), or is hidden so: the nearer alone is drawn. (The
        ; server's cars keep together: seven in the room of two.)
        lda     z:KIND
        bne     @pic
        lda     z:T1
        clc
        adc     #8
        lsr
        lsr
        lsr
        lsr
        sta     z:T0
        ldy     z:OSET
@hid:   tya
        sec
        sbc     z:OSET
        cmp     z:OBJN
        bcs     @pic
        lda     ob_seat,y
        bmi     @more
        lda     ob_x,y
        sec
        sbc     z:XBYTE
        bpl     :+
        eor     #$FFFF
        inc
:       cmp     z:T0
        beq     :+
        bcs     @more
:       lda     ob_row,y
        sec
        sbc     z:ROWK
        beq     @drop
        bmi     @far
        dec
        bne     @more
@drop:  phy                     ; that one goes: what is after it comes down
        dec     z:OBJN
        dec     z:OBJN
@down:  tya
        sec
        sbc     z:OSET
        cmp     z:OBJN
        bcs     :+
        lda     ob_row+2,y
        sta     ob_row,y
        lda     ob_x+2,y
        sta     ob_x,y
        lda     ob_pic+2,y
        sta     ob_pic,y
        lda     ob_bank+2,y
        sta     ob_bank,y
        lda     ob_seat+2,y
        sta     ob_seat,y
        lda     ob_from+2,y
        sta     ob_from,y
        iny
        iny
        bra     @down
:       ply
        bra     @hid
@far:   inc
        bne     @more
        rts                     ; (a nearer one is over this one)
@more:  iny
        iny
        bra     @hid
        ; the picture
@pic:
        lda     z:KIND
        bne     :+
        lda     z:T2
:       asl                     ; (times the widths' number, times 4)
        tax
        lda     f:kind_pics,x
        clc
        adc     z:WI
        adc     z:WI
        tax
        ; its place in the list: after every one on its row or a farther
        lda     z:OSET
        clc
        adc     z:OBJN
        tay
@sift:  cpy     z:OSET
        beq     @here
        lda     ob_row-2,y
        cmp     z:ROWK
        bcs     @here
        lda     ob_row-2,y
        sta     ob_row,y
        lda     ob_x-2,y
        sta     ob_x,y
        lda     ob_pic-2,y
        sta     ob_pic,y
        lda     ob_bank-2,y
        sta     ob_bank,y
        lda     ob_seat-2,y
        sta     ob_seat,y
        lda     ob_from-2,y
        sta     ob_from,y
        dey
        dey
        bra     @sift
@here:  lda     z:ROWK
        sta     ob_row,y
        lda     z:XBYTE
        sta     ob_x,y
        txa
        sta     ob_from,y
        lda     f:pic_at,x
        sta     ob_pic,y
        lda     f:pic_at+2,x
        sta     ob_bank,y
        lda     z:SEAT
        ldx     z:KIND
        beq     :+
        lda     #$FFFF          ; (not a car)
:       sta     ob_seat,y
        inc     z:OBJN
        inc     z:OBJN
@no:    rts

        .pushseg
        .segment "B1DATA"
; (twice a row's bias, by the row: what the middle has in it)
bias2:
.repeat NROWS, K
        .word   2 * (256 + BIASROW * K)
.endrepeat
; where a row's words are, from ROWDP
rowoff:
.repeat NROWS, K
        .word   ((NROWS - 1 - K) / ROWS_DP) * 256 + ((NROWS - 1 - K) .mod ROWS_DP) * 8
.endrepeat
kind_pics:
.repeat 9, K
        .word   K * NWIDTHS * 4
.endrepeat
        .popseg

; ---- the player's own car ---------------------------------------------------
; It stands where it is, so it is drawn only when it leans another way or
; something has been under it or over it: a kerb, another picture.
own_look:
        stz     z:DIRTY
        lda     z:SHOWN
        cmp     z:POSE
        bne     @yes
        ldx     z:OSET
        lda     z:OBJN
        jsr     own_met
        bcs     @yes
        ldx     z:PSET
        lda     z:OBJP
        jsr     own_met
        bcs     @yes
        ldx     #0
        ; the road a jump away (the car put somewhere else): no kerb need be under it now or then
        lda     f:own_rows,x
        tax
        lda     f:ROWDP,x
        asl
        sta     z:T4
        lda     f:ROWDP+2,x
        asl
        sec
        sbc     z:T4
        and     #$0FFE          ; (half of what it moved, twice; the odd pixel is not looked at)
        clc
        adc     #JUMP
        and     #$0FFE
        cmp     #2 * JUMP
        bcs     @yes
        ldx     #0
@rows:  stx     z:T5
        lda     f:own_rows,x
        tax
        lda     f:ROWDP+2,x     ; where the row is drawn,
        pha
        lda     f:ROWDP,x       ; and where it is to be
        jsr     under
        pla
        bcs     @yes
        jsr     under
        bcs     @yes
        lda     z:T5
        adc     #8
        tax
        cpx     #32
        bcc     @rows
        rts
@yes:   inc     z:DIRTY
        rts

; is a kerb under the car on a row whose word is A? T5: which of own_rows
MARGIN  = 7
JUMP    = 48
OWNL    = OWN_COL * 2 - MARGIN
OWNR    = OWN_COL * 2 + OWN_W + MARGIN
under:  asl
        bit     #$1000
        beq     :+
        eor     #$1001
:       ldx     z:T5
        sec
        sbc     f:own_rows+6,x
        sta     z:T4            ; the road's middle
        ; the left kerb: from the middle - out to the middle - in
        sec
        sbc     f:own_rows+4,x
        cmp     #$8000
        bcs     @right          ; (off the left)
        cmp     #OWNL
        bcc     @right
        lda     z:T4
        sec
        sbc     f:own_rows+2,x
        bmi     @hit
        cmp     #OWNR
        bcc     @hit
@right: lda     z:T4
        clc
        adc     f:own_rows+2,x
        bmi     @clear
        cmp     #OWNL
        bcc     @clear
        lda     z:T4
        clc
        adc     f:own_rows+4,x
        bmi     @hit
        cmp     #OWNR
        bcc     @hit
@clear: clc
        rts
@hit:   sec
        rts

        .pushseg
        .segment "B1DATA"
.macro  ownrow  ROW, OUTER, INNER
        .word   ((NROWS - 1 - ROW) / ROWS_DP) * 256 + ((NROWS - 1 - ROW) .mod ROWS_DP) * 8
        .word   OUTER, INNER, 2 * (256 + BIASROW * ROW)
.endmacro
own_rows:
        ownrow  OWNR0, OWNO0, OWNI0
        ownrow  OWNR1, OWNO1, OWNI1
        ownrow  OWNR2, OWNO2, OWNI2
        ownrow  OWNR3, OWNO3, OWNI3
        .popseg

; does one of the A / 2 pictures from X on meet the player's car? The carry
own_met:
        tay
        beq     @no
@each:  lda     ob_row,x
        cmp     #OWN_ROW + OWN_H
        bcs     @next
        lda     ob_bank,x       ; (its lines are the high byte)
        xba
        and     #$FF
        clc
        adc     ob_row,x
        cmp     #OWN_ROW + 1
        bcc     @next
        lda     ob_x,x
        bmi     @wide
        cmp     #OWN_COL + OWN_W / 2 + 1
        bcs     @next
@wide:  clc                     ; (no picture is wider than 72)
        adc     #OWN_W / 2 + 2
        bmi     @next
        cmp     #OWN_COL
        bcs     @yes
@next:  inx
        inx
        dey
        dey
        bne     @each
@no:    clc
        rts
@yes:   sec
        rts

; ---- the cars' colours ------------------------------------------------------
; A car's picture is kept in two colours that no livery has; each driver has
; a copy of it in their own, made when it is to be another size.
paint_cars:
        ldx     z:OSET
        ldy     z:OBJN
        beq     @x
@each:  lda     ob_seat,x
        bmi     @next
        phy
        asl
        tay
        lda     slot_at,y       ; (where this driver's copy is)
        sta     z:COPY
        lda     ob_from,x
        phx
        tyx
        cmp     f:slot_has,x
        beq     @same
        sta     f:slot_has,x
        tya
        xba
        lsr                     ; the livery's 256
        sta     z:T0
        plx
        phx
        lda     ob_pic,x
        sta     z:PIC
        lda     ob_bank,x
        sta     z:PIC+2
        xba
        and     #$FF
        jsr     paint
@same:  plx
        lda     z:COPY
        sta     ob_pic,x
        lda     ob_bank,x
        and     #$FF00
        ora     #^slots
        sta     ob_bank,x
        ply
@next:  inx
        inx
        dey
        dey
        bne     @each
@x:     rts

        .pushseg
        .segment "B1DATA"
slot_at:
.repeat 8, K
        .word   .loword(slots + K * CAR_MOST)
.endrepeat
        .popseg

; PIC, of A lines, to COPY (bank 0) in the colours of T0 (a livery times 256)
paint:  sta     z:LINES
        stz     z:COPY+2
        asl
        sta     z:NB            ; its lines' two bytes
        ldy     #0
        stz     z:T1
@head:  lda     [PIC],y
        sta     [COPY],y
        xba
        and     #$3F
        clc
        adc     z:T1
        sta     z:T1            ; (its bytes, in all)
        iny
        iny
        cpy     z:NB
        bne     @head
        tya
        clc
        adc     z:T1
        sta     z:T1
        sep     #$20
        .a8
        lda     z:T0+1
        xba
@byte:  lda     [PIC],y
        tax                     ; (the livery in its high byte)
        lda     f:livery_map,x
        sta     [COPY],y
        iny
        cpy     z:T1
        bne     @byte
        rep     #$20
        .a16
        rts

; the player's car: its three pictures in the colours of OWNSEAT
paint_own:
        ldx     #0
@each:  phx
        lda     f:own_to,x
        sta     z:COPY
        txa
        asl
        tax
        lda     f:own_at,x
        sta     z:PIC
        lda     f:own_at+2,x
        sta     z:PIC+2
        lda     z:OWNSEAT
        xba
        and     #$0700
        sta     z:T0
        lda     #OWN_H
        jsr     paint
        plx
        inx
        inx
        cpx     #6
        bne     @each
        rtl

        .pushseg
        .segment "B1DATA"
own_to: .word   .loword(ownbuf), .loword(ownbuf + OWN_MOST), .loword(ownbuf + 2 * OWN_MOST)
        .popseg

; ---- the frame --------------------------------------------------------------

; The beam comes to the road 170 lines after the blank begins, and is at its
; foot a hundred later. So a frame need not begin with the blank: it may
; begin as late as leaves it time to be ahead of the beam all the way down,
; going by how long the last one took. (One that is a little too long for a
; sixtieth then costs the next a little of its wait, not a whole sixtieth.)
draw:   jsr     vpoll
        lda     f:$000000+_vbi_count ; (not two in one blank's time)
        clc
        adc     z:VBLS
        and     #$FF
        cmp     z:BLANK
        beq     @wait
        jsr     raster
        sta     z:BEGUN
        lda     #262 - 14
        sec
        sbc     z:TOOK
        bcs     :+
        lda     #0
:       cmp     #LATE_BY
        bcs     :+
        lda     #LATE_BY
:       cmp     #170 - 30       ; (the first rows are not plotted at once: the pictures are taken off)
        bcc     :+
        lda     #170 - 30
:       cmp     z:BEGUN
        bcs     @now
@wait:  lda     f:$00C019-1     ; the blank
        bmi     @wait
:       lda     f:$00C019-1
        bpl     :-
        stz     z:BEGUN
@now:   jsr     vpoll
        lda     f:$000000+_vbi_count
        clc
        adc     z:VBLS
        and     #$FF
        sta     z:BLANK
        pea     $E1E1
        plb
        plb
        ; the last frame's pictures off
        ldy     z:OBJP
        beq     @off
        ldx     z:PSET
:       phx
        phy
        phx
        jsr     pic_load
        plx                     ; (by the picture's own lines: a car's copy may be of another by now)
        lda     f:ob_from,x
        tax
        lda     f:pic_at,x
        sta     z:PIC
        lda     f:pic_at+2,x
        sta     z:PIC+2
        jsr     wipe
        ply
        plx
        inx
        inx
        dey
        dey
        bne     :-
@off:   lda     z:DIRTY
        beq     @own
        lda     z:SHOWN
        bmi     @own
        jsr     own_load
        jsr     wipe
@own:   ; the rows from the top down, and each picture when its foot's is there
        lda     #NROWS-1
        sta     z:NEXTK
        lda     z:OBJN
        beq     @rest
        tay
        ldx     z:OSET
:       phx
        phy
        lda     f:ob_row,x
        jsr     rows_to
        plx                     ; (the count, a moment)
        ply
        phy
        phx
        tyx
        jsr     pic_load
        jsr     stamp
        ply
        plx
        inx
        inx
        dey
        dey
        bne     :-
@rest:  lda     #0
        jsr     rows_to
        lda     z:DIRTY
        beq     @tyres
        lda     z:POSE
        sta     z:SHOWN
        jsr     own_load
        jsr     stamp
        stz     z:TURNED
@tyres: lda     z:TURN
        cmp     z:TURNED
        beq     @words
        sta     z:TURNED
        lda     z:SHOWN
        asl
        clc
        adc     z:TURNED
        tax
        sep     #$20
        .a8
        jsr     (turns,x)
        rep     #$20
        .a16
@words: jsr     raster
        sec
        sbc     z:BEGUN
        bcs     :+
        adc     #262
:       sta     z:TOOK
        clc
        adc     z:BEGUN
        sta     z:WHEN
        cmp     z:WORST
        bcc     :+
        sta     z:WORST
:       cmp     #268
        bcc     :+
        inc     z:LATES
:       jsr     hud
        jsr     vpoll
        ; the sky, unless the beam is there or nearly: then the next frame's is soon enough
        jsr     raster
        cmp     #70 + 19 - 26
        bcc     @sky
        cmp     #170
        bcs     @sky
        lda     z:PUTOFF
        bne     @sky
        inc     z:PUTOFF
        bra     @nosky
@sky:   stz     z:PUTOFF
        jsr     back
@nosky:
        jsr     raster
        sta     z:BACKT
        inc     z:FRAMES
        pea     $0101
        plb
        plb
        rtl
turns:  .addr   turn_0_0, turn_0_1, turn_1_0, turn_1_1, turn_2_0, turn_2_1
        .a8
        .include "turn.inc"
        .a16

; the rows from NEXTK down to A plotted (none, if they are there)
rows_to:
        bit     z:NEXTK         ; (all of them are there: a car's wheels were on the last)
        bmi     :+
        cmp     z:NEXTK
        beq     :++
        bcc     :++
:       rts
:       sta     z:ROWK
        asl
        beq     @whole          ; (to the last: rows.inc ends by itself)
        tax
        lda     f:row_at-2,x    ; the code of the row after it: a return in its place
        sta     z:PATCH
        tax
        sep     #$20
        .a8
        lda     f:$010000,x
        pha
        lda     #$60
        sta     f:$010000,x
        rep     #$20
        .a16
        jsr     @run
        ldx     z:PATCH
        sep     #$20
        .a8
        pla
        sta     f:$010000,x
        rep     #$20
        .a16
        bra     @done
@whole: jsr     @run
@done:  lda     z:ROWK
        dec
        sta     z:NEXTK
        rts
@run:   lda     z:NEXTK
        asl
        tax
        phd
        lda     f:rowoff,x
        and     #$FF00
        clc
        adc     #ROWDP
        pha
        pld
        sep     #$20
        .a8
        jsr     (row_at,x)
        rep     #$20
        .a16
        pld
        rts

; the picture X of the lists, in hand: PIC, its lines, its first line's
; address and row
pic_load:
        lda     f:ob_pic,x
        sta     z:PIC
        lda     f:ob_bank,x
        sta     z:PIC+2
        xba
        and     #$FF
        sta     z:LINES
        lda     f:ob_x,x
        sta     z:XBYTE
        lda     f:ob_row,x
pic_row:
        clc
        adc     z:LINES
        dec
        asl
        tax                     ; twice its top row
        asl
        asl
        asl
        sta     z:EDGE
        lda     f:row_line,x
        sta     z:LINE0
        lda     f:rowoff,x
        sta     z:ROWO
        rts
own_load:                       ; (the same for the player's: SHOWN)
        ldx     z:SHOWN
        lda     f:own_to,x
        sta     z:PIC
        lda     #^ownbuf
        sta     z:PIC+2
        lda     #OWN_H
        sta     z:LINES
        lda     #OWN_COL
        sta     z:XBYTE
        lda     #OWN_ROW
        bra     pic_row

; a line down
.macro  nextline
        lda     z:LINE0
        clc
        adc     #160
        sta     z:LINE0
        lda     z:EDGE
        sec
        sbc     #16
        sta     z:EDGE
        lda     z:ROWO
        clc
        adc     #8
        sta     z:ROWO
        and     #$F8
        cmp     #$F8
        bne     :+
        lda     z:ROWO
        adc     #7              ; (the carry is set)
        sta     z:ROWO
:
.endmacro

; the picture in hand taken off: its bytes, and the one after them, are
; the fill's again, and its rows are to be plotted whole
wipe:   ldy     #0
w_row:   lda     [PIC],y
        iny
        iny
        sty     z:HY
        sta     z:T0
        and     #$1F
        clc
        adc     z:XBYTE
        sta     z:T1            ; its first byte across
        lda     z:T0
        xba
        and     #$3F
        clc
        adc     z:T1
        bne     *+5
        brl     w_next           ; off the left
        bpl     *+5
        brl     w_next
        inc
        cmp     #161
        bcc     :+
        lda     #160
:       sta     z:T2            ; past its last, and the colour after it
        lda     z:T1
        bpl     :+
        lda     #0
:       cmp     #160
        bcs     w_next           ; off the right
        and     #$FFFE
        sta     z:T1
        sec
        lda     z:T2
        sbc     z:T1
        inc
        lsr                     ; words
        sta     z:T2
        asl
        adc     z:T2            ; (three bytes each in the chain)
        eor     #$FFFF
        sec
        adc     #.loword(wiped)
        sta     z:JMPV
        lda     z:T1
        clc
        adc     z:LINE0
        tax
        jmp     (GDP+JMPV)
.repeat 24, I
        stz     a:46 - 2 * I,x
.endrepeat
wiped:  lda     z:T1
        bne     w_next
        lda     #$0011          ; (a line begins with a colour)
        sep     #$20
        .a8
        sta     a:0,x
        rep     #$20
        .a16
w_next:  ldx     z:ROWO
        lda     #0
        sta     f:ROWDP+4,x
        nextline
        ldy     z:HY
        dec     z:LINES
        beq     :+
        jmp     w_row
:       rts

; the picture in hand put up
stamp:  sep     #$20
        .a8
        lda     z:PIC+2
        sta     f:move1+2
        sta     f:move2+2
        rep     #$20
        .a16
        lda     z:LINES
        asl
        clc
        adc     z:PIC
        sta     z:SRC
        ldy     #0
        lda     z:XBYTE
        dec
        cmp     #160 - OWN_W / 2 - 2
        bcc     whole
        jmp     cut
        ; all of it on the screen
whole:  lda     [PIC],y
        iny
        iny
        sty     z:HY
        tax
        and     #$1F
        clc
        adc     z:XBYTE
        adc     z:LINE0
        sta     z:DSTV
        txa
        xba
        and     #$3F
        sta     z:NB
        adc     z:DSTV
        sta     z:ENDV
        txa
        bmi     s_odd
        ldx     z:ENDV          ; it ends with a byte: the next has the line's colour there, if it has none
        lda     a:0,x
        bit     #$00F0
        bne     s_copy
        lda     z:ENDV
        sec
        sbc     z:LINE0
        asl
        jsr     colour
        and     #$F0
        ldx     z:ENDV
        sep     #$20
        .a8
        ora     a:0,x
        sta     a:0,x
        rep     #$20
        .a16
s_copy:  ldx     z:SRC
        ldy     z:DSTV
        lda     z:NB
        dec
move1:  mvn     #$01, #$E1
        stx     z:SRC
s_next:  nextline
        ldy     z:HY
        dec     z:LINES
        bne     whole
        rts
s_odd:   ldx     z:ENDV          ; ...or with half a byte: the other half has it
        lda     a:$FFFF,x
        and     #$0F
        bne     :+
        lda     z:ENDV
        sec
        sbc     z:LINE0
        asl
        dec
        jsr     colour
        and     #$0F
:       sta     z:RESV
        ldx     z:SRC
        ldy     z:DSTV
        lda     z:NB
        dec
move2:  mvn     #$01, #$E1
        stx     z:SRC
        sep     #$20
        .a8
        dey
        lda     z:RESV
        ora     a:0,y
        sta     a:0,y
        rep     #$20
        .a16
        bra     s_next

        ; some of it past the screen's edge
cut:    lda     [PIC],y
        iny
        iny
        sty     z:HY
        sta     z:T0
        and     #$1F
        clc
        adc     z:XBYTE
        sta     z:T1            ; its first byte across
        lda     z:T0
        xba
        and     #$3F
        sta     z:NB
        clc
        adc     z:SRC
        sta     z:NEXTSRC
        lda     z:NB
        clc
        adc     z:T1
        sta     z:T2            ; past its last
        bne     *+5
        brl     c_skip
        bpl     *+5
        brl     c_skip
        stz     z:START         ; (what the line's first pixel was, if it must stay)
        lda     z:T1
        bmi     c_left
        bne     c_right
        ldx     z:LINE0
        lda     a:0,x
        and     #$F0
        sta     z:START
        bra     c_right
c_left:  lda     z:SRC
        sec
        sbc     z:T1
        sta     z:SRC
        stz     z:T1
c_right: lda     z:T1
        cmp     #160
        bcc     *+5
        brl     c_skip
        adc     z:LINE0
        sta     z:DSTV
        stz     z:RESV
        lda     z:T2
        cmp     #160
        bcc     c_within
        bne     c_past
        bit     z:T0            ; it ends at the screen's own edge: half a byte needs its other half
        bmi     c_half
c_past:  lda     #160
        sta     z:T2
        bra     c_copy
c_within:
        bit     z:T0
        bmi     c_half
        adc     z:LINE0
        sta     z:ENDV
        tax
        lda     a:0,x
        bit     #$00F0
        bne     c_copy
        lda     z:T2
        asl
        jsr     colour
        and     #$F0
        ldx     z:ENDV
        sep     #$20
        .a8
        ora     a:0,x
        sta     a:0,x
        rep     #$20
        .a16
        bra     c_copy
c_half:  lda     z:T2
        clc
        adc     z:LINE0
        tax
        lda     a:$FFFF,x
        and     #$0F
        bne     :+
        lda     z:T2
        asl
        dec
        jsr     colour
        and     #$0F
:       sta     z:RESV
c_copy:  sep     #$20
        .a8
        lda     z:PIC+2
        sta     f:move3+2
        rep     #$20
        .a16
        ldx     z:SRC
        ldy     z:DSTV
        lda     z:T2
        sec
        sbc     z:T1
        dec
move3:  mvn     #$01, #$E1
        sep     #$20
        .a8
        dey
        lda     z:RESV
        ora     a:0,y
        sta     a:0,y
        lda     z:START
        beq     :+
        ldx     z:LINE0
        lda     a:0,x
        bit     #$F0
        bne     :+
        ora     z:START
        sta     a:0,x
:       rep     #$20
        .a16
c_skip:  lda     z:NEXTSRC
        sta     z:SRC
        nextline
        ldy     z:HY
        dec     z:LINES
        beq     :+
        jmp     cut
:       rts

; the road's colour at pixel A of the row in hand, twice over in the low
; byte
colour: clc
        adc     #$4000
        sta     z:T3
        ldx     z:ROWO
        lda     f:ROWDP,x
        asl
        bit     #$1000
        beq     :+
        eor     #$1001
:       sta     z:T4
        lda     z:T3
        sec
        sbc     z:T4
        ldx     z:EDGE
        cmp     f:edges+6,x
        bcs     @right
        cmp     f:edges+4,x
        bcs     @tar
        cmp     f:edges+2,x
        bcs     @white
        cmp     f:edges,x
        bcs     @kerb
@ground: lda    #$11
        rts
@tar:   lda     #$33
        rts
@white: lda     #$55
        rts
@kerb:  lda     #$22
        rts
@right: cmp     f:edges+10,x
        bcc     @mid
        cmp     f:edges+12,x
        bcc     @white
        cmp     f:edges+14,x
        bcc     @kerb
        bra     @ground
@mid:   cmp     f:edges+8,x
        bcs     @tar
        cpx     #OWN_ROW * 16   ; the dash: but there is none about the player's car
        bcc     @dash
        cpx     #(OWN_ROW + OWN_H) * 16
        bcs     @dash
        txa
        lsr
        lsr
        lsr
        tax
        lda     z:T4
        sec
        sbc     f:bias2,x
        sec
        sbc     #160 - NO_DASH + 1
        cmp     #2 * NO_DASH - 1
        bcc     @tar
@dash:  lda     #$44
        rts

; ---- the words --------------------------------------------------------------
; HUD's eighty cells, those that are not on the screen yet
hud:    ldx     #78
@two:   lda     f:HUD,x
        cmp     f:HUDHAVE,x
        bne     @new
@next:  dex
        dex
        bpl     @two
        rts
@new:   pha
        eor     f:HUDHAVE,x
        and     #$FF
        beq     @second
        lda     1,s
        phx
        jsr     cell
        plx
@second: pla
        pha
        eor     f:HUDHAVE,x
        and     #$FF00
        beq     @done
        lda     1,s
        xba
        phx
        inx
        jsr     cell
        plx
@done:  pla
        sta     f:HUDHAVE,x
        bra     @next

; glyph A (its low byte) at cell X
cell:   and     #$FF
        xba
        lsr
        lsr
        lsr
        pha
        txa
        cmp     #40
        bcc     :+
        adc     #9 * 40 - 40 - 1
:       asl
        asl
        clc
        adc     #.loword(SHR) + 160
        tay
        plx
.repeat 8, J
        lda     f:glyphs + 4 * J,x
        sta     a:160 * J,y
        lda     f:glyphs + 4 * J + 2,x
        sta     a:160 * J + 2,y
.endrepeat
        rts

; ---- the sky ----------------------------------------------------------------
; The hills and the clouds are changes of colour too, a list a line: each is
; taken from where it was and put where the heading has it.
back:   lda     z:HSN
        cmp     z:HSO
        bne     :+
        lda     z:CSN
        cmp     z:CSO
        bne     :+
        rts
:       sep     #$20
        .a8
        lda     f:$00C08B       ; the language card's other 4K: that code is there
        lda     f:$00C08B       ; (and is written in)
        rep     #$20
        .a16
        jsl     f:sky
        sep     #$20
        .a8
        lda     f:$00C080
        rep     #$20
        .a16
        rts

        .pushseg
        .segment "SKYCODE"
sky:    lda     z:HSN
        cmp     z:HSO
        beq     :+
        jsr     hill_slide
:       lda     z:CSN
        cmp     z:CSO
        beq     :+
        jsr     cloud_slide
:       rtl

; A part of the sky slid from IS to TO (bytes): its changes off the screen
; from where they are; then, for each change that goes past the left edge on
; the way, the colour its line begins with; then its changes on where they
; are to be. The chains (sky.inc) have the changes in the order of their
; places: only those in sight are run.
.macro  slider  NAME, TO, IS, Y0
        .local  start, go, right, left, puts, edge, done, some, chain, over, to_, run_, go_, back_, place6, times6
.ident(.concat(NAME, "_slide")):
        lda     z:IS
        bpl     go
        ldx     #0              ; nothing of it is there yet: each line's colour, not slid
        ldy     #$2000 + (Y0) * 160
start:  sep     #$20
        .a8
        lda     f:.ident(.concat(NAME, "_start")),x
        beq     :+
        sta     a:0,y
        rep     #$21
        .a16
        tya
        adc     #160
        tay
        inx
        bra     start
:       rep     #$20
        .a16
        stz     z:IS
go:     lda     #.loword(.ident(.concat(NAME, "_cut")))
        sta     z:T3
        ldy     z:IS
        jsr     chain
        ; what goes past the edge: its line begins with the colour after it, or
        ; the other way with the one before it (and a 0 after that: the chain
        ; has taken all there was off)
        ldx     z:TO
        lda     f:.ident(.concat(NAME, "_first")),x
        jsr     place6
        sta     z:T1
        lda     z:TO
        sec
        sbc     z:IS
        and     #$FF
        cmp     #$80
        bcs     left
        ldx     z:IS
        lda     f:.ident(.concat(NAME, "_first")),x
        jsr     place6
        tax
        bra     :++
right:  lda     f:.ident(.concat(NAME, "_past")),x
        tay
        lda     f:.ident(.concat(NAME, "_past"))+2,x
        sta     a:0,y
        txa
        adc     #6              ; (no carry: below)
        cmp     #.ident(.concat(NAME, "_n")) * 6
        bcc     :+
        lda     #0
        clc
:       tax
:       cpx     z:T1
        clc
        bne     right
        bra     puts
left:   ldx     z:IS
        lda     f:.ident(.concat(NAME, "_first"))+1,x
        jsr     place6
        bra     :+
back_:  txa
        bne     *+5
        lda     #.ident(.concat(NAME, "_n")) * 6
        sec
        sbc     #6
        tax
        lda     f:.ident(.concat(NAME, "_past")),x
        tay
        lda     f:.ident(.concat(NAME, "_past"))+4,x
        sta     a:0,y
        txa
:       tax
        cpx     z:T1
        bne     back_
puts:   lda     #.loword(.ident(.concat(NAME, "_put")))
        sta     z:T3
        ldy     z:TO
        sty     z:IS
        jsr     chain
        ; a change at the edge itself: what was before it is not there to run on
        ldx     z:TO
        lda     f:.ident(.concat(NAME, "_first"))+1,x
        and     #$FF
        jsr     times6
        sta     z:T1
        lda     f:.ident(.concat(NAME, "_first")),x
        and     #$FF
        jsr     times6
        tax
edge:   cpx     z:T1
        bcs     done
        lda     f:.ident(.concat(NAME, "_past")),x
        tay
        sep     #$20
        .a8
        lda     a:0,y
        bit     #$F0
        bne     :+
        lda     f:.ident(.concat(NAME, "_past"))+4,x
        and     #$F0
        ora     a:0,y
        sta     a:0,y
:       rep     #$21
        .a16
        txa
        adc     #6
        tax
        bra     edge
done:   rts

place6: and     #$FF            ; change A's place in the table (past the last is the first)
        cmp     #.ident(.concat(NAME, "_n"))
        bcc     times6
        lda     #0
times6: asl
        sta     z:T0
        asl
        adc     z:T0
        rts

; the chain at T3 run for the 160 places from Y on
chain:  sty     z:T2
        tyx
        lda     f:.ident(.concat(NAME, "_first")),x
        jsr     some
        sta     z:JMPV
        lda     #256
        sec
        sbc     z:T2
        tax                     ; (the index of its stores)
        lda     z:T2
        clc
        adc     #160
        cmp     #257
        bcs     over
        phx
        tax
        lda     f:.ident(.concat(NAME, "_first")),x
        jsr     some
        plx
        bra     to_
over:   phx                     ; to its end, and round to its start
        pha
        jsr     run_
        pla
        sec
        sbc     #256
        tax
        lda     f:.ident(.concat(NAME, "_first")),x
        jsr     some
        ldy     z:T3
        sty     z:JMPV
        plx
        pha
        txa
        clc
        adc     #256
        tax
        pla
to_:    tay                     ; the last: a return there
        phx
        tyx
        sep     #$20
        .a8
        lda     f:$010000,x
        sta     z:T4
        lda     #$60
        sta     f:$010000,x
        rep     #$20
        .a16
        txa
        plx
        pha
        jsr     run_
        plx
        sep     #$20
        .a8
        lda     z:T4
        sta     f:$010000,x
        rep     #$20
        .a16
        rts
run_:   sep     #$20
        .a8
        jsr     go_
        rep     #$20
        .a16
        rts
        .a8
go_:    jmp     (GDP+JMPV)
        .a16
; where change A is in the chain at T3: five bytes each to put, three to cut
some:   and     #$FF
        sta     z:T5
        asl
        adc     z:T5
        ldy     z:T3
        cpy     #.loword(.ident(.concat(NAME, "_cut")))
        beq     :+
        clc
        adc     z:T5
        adc     z:T5
:       clc
        adc     z:T3
        rts
.endmacro
        slider  "hill", HSN, HSO, GSROAD - hill_lines
        slider  "cloud", CSN, CSO, cloud_top
GSROAD  = 100
        .a8
        .include "sky.inc"
        .a16
        .popseg

; ---- the screens ------------------------------------------------------------

; the palettes all black
dark:   jsr     black
        rtl
black:  ldx     #510
        lda     #0
:       sta     f:PALS,x
        dex
        dex
        bpl     :-
        rts

; the race's screen: dark, the sky, the road with nothing on it yet; PN the
; theme. (The palettes come with the first frame: lit, below.)
race_on:
        jsr     black
        ldx     #31998
        lda     #0
:       sta     f:SHR,x
        dex
        dex
        bpl     :-
        ldx     #.loword(199*160)
:       lda     #$0011
        sta     f:SHR,x
        txa
        sec
        sbc     #160
        tax
        bcs     :-
        ldx     #18 * 160 + 158 ; the words' lines are the sky's colour, each pixel
        lda     #$1111
:       sta     f:SHR,x
        dex
        dex
        bpl     :-
        sep     #$20
        .a8
        ldx     #199
:       lda     f:sky_scb,x
        cpx     #100
        bcc     :+
        lda     #$20
:       sta     f:SCBS,x
        dex
        bpl     :--
        rep     #$20
        .a16
        ; the rows, as if each were drawn with the road in the middle
        ldx     #1022
        lda     #0
:       sta     f:ROWDP,x
        dex
        dex
        bpl     :-
        ldy     #(NROWS-1)*2
:       tyx
        lda     f:rowoff,x
        pha
        lda     f:bias2,x
        lsr
        clc
        adc     #80
        plx
        sta     f:ROWDP+2,x
        dey
        dey
        bpl     :-
        ldx     #78
        lda     #0
:       sta     f:HUDHAVE,x     ; (spaces)
        dex
        dex
        bpl     :-
        ldx     #14
        lda     #$FFFF
:       sta     f:slot_has,x
        dex
        dex
        bpl     :-
        sta     z:RSLICE
        sta     z:HSO
        sta     z:CSO
        sta     z:SHOWN
        stz     z:OBJN
        stz     z:OBJP
        stz     z:TURNED
        stz     z:OSET
        stz     z:WORST
        stz     z:LATES
        stz     z:TOOK
        stz     z:PUTOFF
        lda     #2 * OBMAX
        sta     z:PSET
        ; the sun at dusk (theme 1): a line of it is two changes
        lda     z:PN
        cmp     #1
        bne     @sky
        ldx     #0
@sun:   lda     f:sun,x
        beq     @sky
        phx
        pha
        lda     f:sun+2,x
        plx
        sep     #$20
        .a8
        sta     f:SHR,x
        rep     #$20
        .a16
        plx
        inx
        inx
        inx
        inx
        bra     @sun
@sky:   rtl                     ; (the first frame slides the sky in from nowhere)

; the theme's palettes (PN): the picture is there
lit:    lda     z:PN            ; (80 words a theme)
        asl
        asl
        adc     z:PN
        asl
        asl
        asl
        asl
        asl
        adc     #.loword(palettes)
        ldx     #10
        ldy     #0
        bra     pals
; sixteen palettes: their first X / 2 colours from A (bank 0) on, the rest
; what they all have
pals:   sta     z:PT
        stz     z:PT+2
        stx     z:T0
        ldx     #0
@pal:   stz     z:T1
@c:     lda     z:T1
        cmp     z:T0
        bcs     @same
        lda     [PT],y
        iny
        iny
        bra     @put
@same:  phx
        tax
        lda     f:same_pal,x
        plx
@put:   sta     f:PALS,x
        inx
        inx
        lda     z:T1
        inc
        inc
        sta     z:T1
        cmp     #32
        bcc     @c
        cpx     #512
        bcc     @pal
        rtl

; ---- the screens of words ---------------------------------------------------

; all of the screen paper
wipe_all:
        ldx     #31998
        lda     #$1111
:       sta     f:SHR,x
        dex
        dex
        bpl     :-
        rtl

; its palettes: sixteen of them down the screen
text_on:
        ldx     #0
        ldy     #0              ; the palette, and its line's sixteenths of 200
        stz     z:T0
@line:  tya
        sep     #$20
        .a8
        sta     f:SCBS,x
        rep     #$20
        .a16
        lda     z:T0
        clc
        adc     #16
        cmp     #200
        bcc     :+
        sbc     #200
        iny
:       sta     z:T0
        inx
        cpx     #200
        bne     @line
        lda     #.loword(text_pals)
        ldx     #10
        ldy     #0
        jmp     pals

; PN glyphs at PT (bank 0) from column PX on, their top line PY: in PINK, on
; PPAPER; a glyph with its top bit set the other way round
cells:  lda     z:PY            ; * 160
        asl
        asl
        adc     z:PY
        asl
        asl
        asl
        asl
        asl
        sta     z:T0
        lda     z:PX
        asl
        asl
        adc     z:T0
        adc     #.loword(SHR)
        sta     z:PIC
        lda     #^SHR
        sta     z:PIC+2
        lda     #$FF00
        sta     z:T5            ; (no map made yet)
@each:  ldx     z:PT
        lda     f:$000000,x
        and     #$FF
        inc     z:PT
        pha
        and     #$80
        cmp     z:T5
        beq     :+
        sta     z:T5
        jsr     map
:       pla
        and     #$7F
        xba
        lsr
        lsr
        lsr
        tax
        ldy     #0
        sep     #$20
        .a8
        lda     #0
        xba
@byte:  lda     f:glyphs,x
        phx
        tax
        lda     f:cmap,x
        plx
        sta     [PIC],y
        inx
        iny
        tya
        and     #3
        bne     @byte
        rep     #$21            ; (and no carry)
        .a16
        tya
        adc     #156
        tay
        sep     #$20
        .a8
        lda     #0
        xba
        cpy     #1280
        bcc     @byte
        rep     #$20
        .a16
        lda     z:PIC
        clc
        adc     #4
        sta     z:PIC
        dec     z:PN
        bne     @each
        rtl

; what each of a glyph's bytes is in these colours
map:    lda     z:PINK
        ldx     z:PPAPER
        ldy     z:T5
        beq     :+
        txa                     ; (the other way round)
        ldx     z:PINK
:       stx     z:T1
        sta     z:T2
        lda     #GBLACK
        sta     z:T3
        sep     #$20
        .a8
.macro  mapped  HI, HV, LO, LV
        lda     z:HV
        asl
        asl
        asl
        asl
        ora     z:LV
        sta     cmap + HI * 16 + LO
.endmacro
        mapped  1, T1, 1, T1
        mapped  1, T1, 5, T2
        mapped  1, T1, 6, T3
        mapped  5, T2, 1, T1
        mapped  5, T2, 5, T2
        mapped  5, T2, 6, T3
        mapped  6, T3, 1, T1
        mapped  6, T3, 5, T2
        mapped  6, T3, 6, T3
        rep     #$20
        .a16
        rts
GBLACK  = 6

; ---- the rows of road (rows.inc) ----------------------------------------------
        .a8
        .include "rows.inc"

; Is a kerb all off the screen? Y the row * 8 (and 4 for the right one), X
; the row's word. off_left: the carry clear if it is; off_right: set.
WX  = $F8                       ; (in every page of the rows' words)
off_left:
off_right:
        stx     z:WX
        rep     #$20
        .a16
        txa
        and     #ROWPHASE-1
        tyx
        cmp     f:off_at,x
        sep     #$20
        .a8
        ldx     z:WX
        rts

; A group of a row's changes, not all of them on the screen: X the row's
; word, Y the row * 8, and 4 for the right kerb. _e puts colour 0 where they are,
; _d draws them; what is left of the screen is the colour of pixel 0. X is
; kept. odd_ does all three groups of a row.
WMID = $E2                      ; (in the rows' last page, past its rows)
WLN = $EA

; a row that is not on the screen at all is ground from side to side: the
; carry clear
off_all:
        stx     z:WX
        rep     #$20
        .a16
        txa
        and     #ROWPHASE-1
        tyx
        cmp     f:off_at+2,x
        bcc     :+
        eor     #$FFFF          ; (the other way round: clear if it is as much or more)
        cmp     f:off_at+6,x
:       sep     #$20
        .a8
        ldx     z:WX
off_x:  rts

; The groups written out: each of a row's eight places has its own code, with
; its colour in it. X the row's edges; M 16 bits. A place past the right of
; the screen ends its group: the rest are farther.
.macro  drawn   N, INK
        .local  odd, left, off, next
        lda     f:edges + N * 2,x
        clc
        adc     z:WMID
        cmp     #320
        bcs     off
        lsr
        bcs     odd
        beq     left
        adc     z:WLN
        tay
        sep     #$20
        .a8
        lda     #INK & $F0
        sta     a:0,y
        rep     #$20
        .a16
        bra     next
odd:    clc
        adc     z:WLN
        tay
        sep     #$20
        .a8
        lda     a:0,y
        and     #$F0
        ora     #INK & $0F
        sta     a:0,y
        rep     #$20
        .a16
        bra     next
off:    bmi     left
        rts
left:   ldy     z:WLN
        sep     #$20
        .a8
        lda     #INK
        sta     a:0,y
        rep     #$20
        .a16
next:
.endmacro
.macro  undrawn N
        .local  left, off, next
        lda     f:edges + N * 2,x
        clc
        adc     z:WMID
        cmp     #320
        bcs     off
        lsr
        beq     left
        clc
        adc     z:WLN
        tay
        sep     #$20
        .a8
        lda     #0
        sta     a:0,y
        rep     #$20
        .a16
        bra     next
off:    bmi     left
        rts
left:   jsr     e_left
next:
.endmacro

        .a16
e_left: ldy     z:WLN
        sep     #$20
        .a8
        lda     #$11
        sta     a:0,y
        rep     #$20
        .a16
        rts
e0:     undrawn 0
        undrawn 1
        undrawn 2
        rts
e1:     lda     f:edges+6,x     ; (a row with no dash?)
        cmp     f:edges+8,x
        beq     :+
        undrawn 3
        undrawn 4
:       rts
e2:     undrawn 5
        undrawn 6
        undrawn 7
        rts
d0:     drawn   0, $22
        drawn   1, $55
        drawn   2, $33
        rts
d1:     lda     f:edges+6,x
        cmp     f:edges+8,x
        bne     :+
        rts
:       drawn   3, $44
        drawn   4, $33
        rts
d2:     drawn   5, $55
        drawn   6, $22
        drawn   7, $11
        rts

; what they go by, of row Y and its word X: for both
part_by:
        txa                     ; the road's middle and twice the row's bias
        asl
        bit     #$1000
        beq     :+
        eor     #$1001
:       clc
        adc     #$C000          ; (the edges have $4000 more)
        sta     z:WMID
        tya
        lsr
        lsr
        and     #$FFFE
        tax
        lda     f:row_line,x
        sta     z:WLN
        tya
        and     #$FFF8
        asl
        tax
        rts

        .a8
.macro  part_   ONE, A0, A1, A2
        .local  done
        phx
        phy
        phd
        pea     ROWDP+768
        pld
        rep     #$20
        .a16
        jsr     part_by
.if ONE
        lda     3,s             ; only the left one, or only the right
        and     #$0004
        bne     :+
        jsr     A0
        bra     done
:       jsr     A2
.else
        jsr     A0
        jsr     A1
        jsr     A2
.endif
done:   sep     #$20
        .a8
        pld
        ply
        plx
        rts
.endmacro
odd_e:  jsr     off_all
        bcc     odd_x
        part_   0, e0, e1, e2
odd_d:  jsr     off_all
        bcs     :+
odd_x:  rts
:       part_   0, d0, d1, d2
part_e: part_   1, e0, e1, e2
part_d: part_   1, d0, d1, d2

        .a16
        .segment "B1DATA"
        .include "chg.inc"
        .export ob_row, ob_x, ob_pic, ob_bank, ob_seat, ob_from       ; (the rigs look)
        .segment "B1BSS"
HZONE:  .res 1024               ; the ring of slices: each half's palette, twice over
HLEAN:  .res 1024               ; ...and lean
ob_row: .res 4 * OBMAX          ; the two lists of pictures: the row its foot is on,
ob_x:   .res 4 * OBMAX          ; the byte it begins at,
ob_pic: .res 4 * OBMAX          ; where it is, and its bank and lines
ob_bank: .res 4 * OBMAX
ob_seat: .res 4 * OBMAX         ; whose car ($FFFF: a thing)
ob_from: .res 4 * OBMAX         ; which picture it is a copy of
cmap:   .res 128
