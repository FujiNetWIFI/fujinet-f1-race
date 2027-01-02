/*
 * eng.h -- the picture of the race on a VGA or an MCGA (eng.c, enga.asm),
 * held to server/internal/look/pcvga.go byte for byte
 * (tools/msdos/engcheck.sh).
 */
#ifndef ENG_H
#define ENG_H

#include <stdint.h>
#include "vgatab.h"
#ifndef MAX_CARS
#define MAX_CARS 7
#endif

/* what is to be drawn: the eye's car and the others, race.h's */
extern uint16_t e_slice, road_slices;
extern uint8_t e_frac;                  /* (the fraction's top byte) */
extern int8_t e_lat;
extern uint8_t e_pose;                  /* the player's car: 0 straight, 2 right, 4 left, + its tyres' turn */
extern uint8_t e_livery;                /* (the seat, doubled) */
extern uint8_t e_lit, e_dusk;
extern uint8_t e_things;                /* how many there are (things: race.h) */
extern const uint8_t *e_track;          /* a byte a slice: the bend + 7, the rise + 7 << 4 */
extern uint16_t *e_head;                /* a word a slice: the way the car points at its beginning */
extern uint8_t things[][4];             /* the fourth byte: which of our kinds (255: none) */

void eng_begin(void);                   /* nothing on the screen is known: all of it is drawn */
void eng_think(void);                   /* what the next picture is, and the palette's changes for it */
void eng_draw(void);                    /* ...drawn */

/* eng_think's for the card: the lines whose two colours are to change */
extern uint8_t dac_line[V_PAIRS], dac_n;
extern uint8_t l_band[V_PAIRS];         /* ...to the band's first (0) or second (1) */

#endif
