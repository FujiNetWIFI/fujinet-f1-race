/*
 * rigauto.c -- a rig's build (RIG_AUTO): hands for the car, when race_auto
 * is poked. run.s calls this after its own reading of the stick. (A file
 * of its own: on the 5200 it is in the bank of a frame's work, with run.s.)
 */
#include <stdint.h>
#include "race.h"
#include "atari.h"

#define TRACK ((uint8_t *)TRACK_ADDR)

#ifdef RIG_AUTO
/* (a rig's build: hands for the car, when race_auto is poked. run.s calls
 * this after its own reading of the stick.) */
uint8_t race_auto;
static const uint16_t auto_up[3] = { 3400, 6200, 9200 };
static const uint16_t auto_down[3] = { 2800, 5600, 8600 };      /* (600 under each) */
static const uint16_t auto_most[8] = { 12136, 11500, 10000, 8600, 7400, 6400, 5600, 5000 };

void rig_stick(void)
{
    int8_t lat = car_lat >> 8, bend = (int8_t)(TRACK[car_slice + 3] & 15) - 7, here = (int8_t)(TRACK[car_slice] & 15) - 7;
    uint8_t hard = bend < 0 ? -bend : bend, f;
    if (race_ctl & RACE_HOME)
        return;
    lat += here * 2;                    /* (hold to the inside of a bend) */
    in_steer = lat > 4 ? -STEER_MAX : lat < -4 ? STEER_MAX : lat > 0 ? -10 : lat < 0 ? 10 : 0;
    f = car_speed > auto_most[hard] ? DO_BRAKE : DO_GAS;
    if (car_gear < 3 && car_speed > auto_up[car_gear])
        f |= DO_UP;
    else if (car_gear && car_speed < auto_down[car_gear - 1])
        f |= DO_DOWN;
    in_flags = f;
}
#endif
