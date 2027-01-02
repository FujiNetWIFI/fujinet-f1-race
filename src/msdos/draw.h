/* draw.h -- what each program's picture gives the race (src/msdos/run.c,
 * race.c): its draw.c has race_enter, race_leave and the words' calls
 * (race.h) too. */
#ifndef DRAW_H
#define DRAW_H

#include <stdint.h>

void draw_picture(void);        /* a picture: the road, the cars, the words */
uint8_t race_kind(uint8_t code, uint8_t words); /* a thing's picture (things[][3]) */

/* run.c */
void run_init(void);
void run_pose(void);            /* a race's screen comes: nothing pending, the steps from now */
#ifdef RIG_AUTO
extern uint8_t race_auto;
void rig_stick(void);           /* src/atari/rigauto.c */
#endif

#endif
