/*
 * rigauto.c -- a rig's build (RIG_AUTO): hands for the car, when race_auto
 * is poked. run.s calls this after its own reading of the stick. (A file
 * of its own: on the 5200 it is in the bank of a frame's work, with run.s.)
 */
#include <stdint.h>
#include "race.h"
#ifdef APPLE2GS                 /* (this folder's own would be found first) */
#include "../apple2gs/atari.h"
#elif defined(__MSDOS__)
#include "msdos.h"
#elif defined(APPLE2)
#include "../apple2/atari.h"
#else
#include "atari.h"
#endif

#define TRACK ((uint8_t *)TRACK_ADDR)

#ifdef RIG_AUTO
/* (a rig's build: hands for the car, when race_auto is poked. run.s calls
 * this after its own reading of the stick.) */
uint8_t race_auto;
static const uint16_t auto_up[3] = { 3400, 6200, 9200 };
static const uint16_t auto_down[3] = { 2800, 5600, 8600 };      /* (600 under each) */
static const uint16_t auto_most[8] = { 12136, 11500, 10000, 8600, 7400, 6400, 5600, 5000 };

/* ...and the other cars about it, when race_pack (how many) is poked: each
 * so far in front, going from side to side; with 128: a bunch of them, as
 * the server's keep together */
uint8_t race_pack;
static uint8_t pack_t;
static const uint8_t pack_gap[7] = { 9, 13, 18, 24, 32, 44, 60 };
static void pack(void)
{
    uint8_t k, n = race_pack & 7;
    uint16_t at;
    ++pack_t;
    for (k = 0; k < n; ++k) {
        at = car_slice + (race_pack & 128 ? 8 + (k >> 2) : pack_gap[k]);
        if (at >= road_slices)
            at -= road_slices;
        o_slice_lo[k] = (uint8_t)at;
        o_slice_hi[k] = at >> 8;
        o_frac_hi[k] = car_frac >> 8;
        o_speed_lo[k] = (uint8_t)car_speed;
        o_speed_hi[k] = car_speed >> 8;
        at = (uint8_t)((pack_t >> 1) + (k << 5));
        o_lat[k] = (at & 128 ? 191 - (int16_t)at : (int16_t)at - 64) / 2;
        if (race_pack & 128)
            o_lat[k] = (k & 1 ? 8 : -27) + (k & 2);
        o_seat[k] = k + 1;
    }
    o_n = n;
}

void rig_stick(void)
{
    int8_t lat = car_lat >> 8, bend = (int8_t)(TRACK[car_slice + 3] & 15) - 7, here = (int8_t)(TRACK[car_slice] & 15) - 7;
    uint8_t hard = bend < 0 ? -bend : bend, f;
    if (race_pack)
        pack();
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
