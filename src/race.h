/*
 * race.h -- the race's screen: the car (the shared model, a step a sixtieth
 * of a second), the circuit, and the picture a frame at a time. Each
 * platform has its own (the Atari's: src/atari/road.s, car.s, race.c).
 */
#ifndef RACE_H
#define RACE_H

#include <stdint.h>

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

/* the circuit: the bytes the server sends (docs/PROTOCOL.md), unpacked for
 * the picture and the car. 0: not a circuit this machine can hold. */
uint8_t track_load(const uint8_t *blob, uint16_t len);
extern uint16_t road_slices;
extern uint8_t track_theme;
extern char track_name[13];

/* the picture */
void race_init(void);           /* once, at start-up */
void race_enter(void);          /* the race's screen on, the car where car_* say */
void race_frame(void);          /* a frame: the stick, the car's steps, the picture */
void race_leave(void);

#endif
