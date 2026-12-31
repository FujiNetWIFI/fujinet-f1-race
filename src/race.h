/*
 * race.h -- the race's screen: the car (the shared model, a step a sixtieth
 * of a second), the circuit, the other cars, the words over the picture,
 * and the picture a frame at a time. Each platform has its own (the
 * Atari's: src/atari/run.s, road.s, car.s, others.s, sprites.s, race.c).
 */
#ifndef RACE_H
#define RACE_H

#include <stdint.h>
#include "plat.h"               /* (MAX_CARS: how many other cars this machine takes) */

/* the car's inputs for a step */
#define STEER_MAX 32
#define DO_GAS    1
#define DO_BRAKE  2
#define DO_UP     4     /* a gear up */
#define DO_DOWN   8

/* our car (zero page on the 6502s) */
extern uint16_t car_slice, car_frac, car_speed;
extern int16_t car_lat;
extern int8_t car_wheel, in_steer;
extern uint8_t car_gear, car_wreck, car_laps, in_flags;
#ifdef __CC65__
#pragma zpsym ("car_slice")
#pragma zpsym ("car_frac")
#pragma zpsym ("car_speed")
#pragma zpsym ("car_lat")
#pragma zpsym ("car_wheel")
#pragma zpsym ("car_gear")
#pragma zpsym ("car_wreck")
#pragma zpsym ("car_laps")
#pragma zpsym ("in_steer")
#pragma zpsym ("in_flags")
#endif
void car_step(void);

/* the other cars, as the last moment had them and carried on since at the
 * speeds it gave: the nearest first */
#ifndef MAX_CARS
#define MAX_CARS 4
#endif
extern uint8_t o_n;
extern uint8_t o_seat[MAX_CARS], o_flags[MAX_CARS];
extern uint8_t o_slice_lo[MAX_CARS], o_slice_hi[MAX_CARS];
extern uint8_t o_frac_lo[MAX_CARS], o_frac_hi[MAX_CARS];
extern uint8_t o_speed_lo[MAX_CARS], o_speed_hi[MAX_CARS];
extern int8_t o_lat[MAX_CARS], o_wheel[MAX_CARS];
/* a step for each of them; with touch, ours may run into the back of one
 * (car.Touch): then it is slowed and knocked aside, and this is 1 */
uint8_t __fastcall__ others_step(uint8_t touch);

/* the circuit: the bytes the server sends (docs/PROTOCOL.md), in order, as
 * they come; track_end is 0 if this machine cannot hold it */
void track_begin(void);
void __fastcall__ track_feed(const uint8_t *p, uint8_t n);
uint8_t track_end(void);
extern uint16_t road_slices;
extern uint8_t track_theme;
extern char track_name[13];
/* the things beside the road, in the order of their slices: slice (2), kind
 * | side << 4 | 0x40 turned over, which of the signs' words (255: none) */
#define MAX_THINGS 255
extern uint8_t things[MAX_THINGS][4];
extern uint8_t thing_n;

/* the picture */
#define RACE_GO   1             /* the car may move (else it stands: the lamps) */
#define RACE_HOME 2             /* its race is run: the brakes, whatever the stick says */
#define RACE_RIDE 4             /* we watch from the first of the other cars */
#define RACE_TOUCH 8            /* the cars may touch (the race: not qualifying) */
extern uint8_t race_ctl;
extern uint8_t race_steps;      /* steps the last frame took */
extern uint8_t race_touched;    /* ...and whether ours ran into another in them */
extern uint8_t race_hold;       /* (a rig's: the cars stand) */
extern uint8_t race_livery;     /* whose car ours is: the seat */
extern uint16_t green;          /* steps until the lamps go green (0xFFFF: not counting) */
extern uint8_t clk_min, clk_sec, clk_60, clk_on;        /* our clock, in sixtieths */
extern uint16_t car_steps;      /* our car's steps, in all */
extern uint8_t race_mine;       /* our seat, left out of the moments' cars (0xFF: we watch) */
void race_init(void);           /* once, at start-up */
void race_enter(void);          /* the race's screen on, the car where car_* say */
void race_leave(void);
/* Frames, one after another: the stick, the cars' steps, the picture, the
 * clock and the speed over it, the server's moments taken apart as they
 * come (snap, the other cars) and our car's word sent. It comes back when
 * there is something for the rest of the program: */
#define RUN_FRAME 1             /* a frame from the server that is not a moment: in nst_buf, run_len long */
#define RUN_KEY   2             /* ESC */
#define RUN_TICK  3             /* 64 frames have gone by */
#define RUN_PHASE 4             /* a moment with another phase, lamps, place or laps than the last */
#define RUN_GO    5             /* our count of the lamps has run out: green */
#define RUN_HIT   6             /* our car has come to a slice with something beside it to hit */
#define RUN_GAS   7             /* (a machine with a second button: who has the throttle has changed) */
uint8_t race_run(void);
extern uint8_t run_len, run_heard;
extern uint8_t run_every;       /* RUN_TICK comes when the count of frames has none of these bits */

/* the words over the picture */
void hud_enter(void);
void __fastcall__ hud_lap(uint8_t lap, uint8_t of);     /* of 0: qualifying */
void __fastcall__ hud_place(uint8_t place, uint8_t of);
void __fastcall__ hud_lamps(uint8_t lit);       /* 0 dark, 1 to 5 red, 6 green, 7 none */
void __fastcall__ hud_say(const char *s);       /* a word in the middle (0: none) */

#endif
