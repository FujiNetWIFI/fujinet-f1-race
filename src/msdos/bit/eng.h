/*
 * eng.h -- the picture of the race on a CGA, a PCjr or a Tandy 1000 (eng.c,
 * enga.asm), held to server/internal/look/pcbit.go pixel for pixel
 * (tools/msdos/engcheck.sh).
 */
#ifndef ENG_H
#define ENG_H

#include <stdint.h>
#include "bittab.h"
#ifndef MAX_CARS
#define MAX_CARS 7
#endif

#define H 200
#define LINES (H - V_CLIP)              /* the lines pictures may stand on */
#define SCREEN 0xB800                   /* the screen's segment: 80 bytes a line, the odd lines 8K on */

/* what is to be drawn: the eye's car and the others, race.h's */
extern uint16_t e_slice, road_slices;
extern uint8_t e_frac;                  /* (the fraction's top byte) */
extern int8_t e_lat;
extern uint8_t e_pose;                  /* the player's car: 0 straight, 2 right, 4 left, + its tyres' turn */
extern uint8_t e_livery;                /* (the seat, doubled) */
extern uint8_t e_lit;
extern uint8_t e_things;                /* how many there are (things: race.h) */
extern const uint8_t *e_track;          /* a byte a slice: the bend + 7, the rise + 7 << 4 */
extern uint8_t things[][4];             /* the fourth byte: which of our kinds (255: none) */

void eng_init(uint8_t spare);           /* once: the backdrop's memory is DOS's spare, if it may be and there is some */
void eng_theme(uint8_t theme);          /* a circuit's: 0 day, 1 dusk, 2 desert: the inks, the backdrop */
void eng_begin(void);                   /* nothing on the screen is known: all of it is drawn */
void eng_think(void);                   /* what the next picture is */
void eng_draw(void);                    /* ...drawn */

#endif
