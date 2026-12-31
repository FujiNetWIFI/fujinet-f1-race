;
; sprites.s -- the cars: players and missiles, a line of the screen a byte
; (server/internal/look/atari.go has the same, and is what this is held
; to). The player's own car: players 0 and 1 side by side for the livery,
; each dot two clocks wide; player 2, four times as wide, for the white of
; the wing and the helmet; missiles 0 and 1, four times as wide, for the
; tyres (the missiles are a fifth player, and black).
;
        .export _own_put, _own_colour
        .import tlivery
        .import _pm_x, _pm_col, _pm_size, _pm_sizem
        .importzp ptr1, tmp1

        .include "hw.inc"
        .include "tables.inc"
        .include "osdata.inc"

PM_TOP  = 32                    ; the players' line of the screen's first
OWN_AT  = PM_TOP + OWN_FOOT - OWN_H + 1

        .rodata
tyres:  .byte   OWN_TYRES0, OWN_TYRES1, OWN_TYRES2

        .code

; void __fastcall__ own_colour(uint8_t livery): whose car it is
_own_colour:
        tax
        lda     tlivery,x
        sta     _pm_col
        sta     _pm_col+1
        lda     #$0E
        sta     _pm_col+2
        rts

; void __fastcall__ own_put(uint8_t pose): the player's own car, steered
; left (0), straight (1) or right (2), into the players' memory, and where
; its players and missiles go
_own_put:
        tax
        lda     tyres,x
        sta     tmp1
        lda     #<town
        sta     ptr1
        lda     #>town
        sta     ptr1+1
        cpx     #0
        beq     @at
@pose:  clc
        lda     ptr1
        adc     #3 * OWN_H
        sta     ptr1
        bcc     @n
        inc     ptr1+1
@n:     dex
        bne     @pose
@at:    ldx     #0
        ldy     #0
@p0:    lda     (ptr1),y
        sta     PLAYERS + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p0
        ldx     #0
@p1:    lda     (ptr1),y
        sta     PLAYERS + $100 + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p1
        ldx     #0
@p2:    lda     (ptr1),y
        sta     PLAYERS + $200 + OWN_AT,x
        iny
        inx
        cpx     #OWN_H
        bne     @p2
        ldx     #0              ; the tyres: missiles 0 and 1, from their first line down
@m:     lda     MISSILES + OWN_AT,x
        and     #$F0
        cpx     tmp1
        bcc     @none
        ora     #$0F
@none:  sta     MISSILES + OWN_AT,x
        inx
        cpx     #OWN_H
        bne     @m
        lda     #48 + OWN_X
        sta     _pm_x
        sta     _pm_x+2
        lda     #48 + OWN_X + 16
        sta     _pm_x+1
        lda     #48 + OWN_X + OWN_TYREL
        sta     _pm_x+4
        lda     #48 + OWN_X + OWN_TYRER
        sta     _pm_x+5
        lda     #1              ; twice as wide
        sta     _pm_size
        sta     _pm_size+1
        lda     #3              ; four times
        sta     _pm_size+2
        lda     _pm_sizem
        ora     #$0F
        sta     _pm_sizem
        rts
