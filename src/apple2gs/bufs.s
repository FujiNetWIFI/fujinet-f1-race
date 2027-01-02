;
; bufs.s -- what the engine keeps in bank 0: the cars' pictures in their
; drivers' colours (engine.s: paint), a copy for each of the other drivers
; and the player's three. (The screens of words keep their letters in the
; first: scr.c. There is never one while there is the other.)
;
        .setcpu "65816"
        .include "engtab.inc"
        .export _slots : abs
        .export slots : far, ownbuf : far, slot_has : far
        .segment "BSSG"
_slots:
slots:    .res 8 * CAR_MOST
slot_has: .res 16               ; which picture each copy is of
        .bss
ownbuf:   .res 3 * OWN_MOST
