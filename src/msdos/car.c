/*
 * car.c -- our car and the others on the PC: server/internal/car's model,
 * step for step (a rig's test build holds it to the Go: src/test.c).
 */
#include "race.h"
#include "msdos.h"
#include "cartab.h"

#define OFF_EDGE ((int16_t)(72 << 8))
#define LAT_MAX  ((int16_t)(127 << 8))
#define BRAKE    58
#define COAST    10
#define OVER     30
#define OFF_TOP  3000
#define OFF_DRAG 90
#define TOUCH_LONG 39322u
#define TOUCH_WIDE (22 << 8)

uint16_t car_slice, car_frac, car_speed;
int16_t car_lat;
int8_t car_wheel, in_steer;
uint8_t car_gear, car_wreck, car_laps, in_flags;

uint8_t o_n;
uint8_t o_seat[MAX_CARS], o_flags[MAX_CARS];
uint8_t o_slice_lo[MAX_CARS], o_slice_hi[MAX_CARS];
uint8_t o_frac_lo[MAX_CARS], o_frac_hi[MAX_CARS];
uint8_t o_speed_lo[MAX_CARS], o_speed_hi[MAX_CARS];
int8_t o_lat[MAX_CARS], o_wheel[MAX_CARS];

void car_step(void)
{
    uint8_t f = in_flags, t;
    int8_t want = in_steer, w = car_wheel, rate;
    uint16_t v = car_speed, top;
    int32_t lat;
    if ((f & DO_UP) && car_gear < 3)
        ++car_gear;
    if ((f & DO_DOWN) && car_gear)
        --car_gear;
    /* the wheel follows the stick, and comes back faster than it goes */
    if (w != want) {
        rate = !want || (want > 0) != (w > 0) ? 4 : 3;
        if (w < want) {
            w += rate;
            if (w > want)
                w = want;
        } else {
            w -= rate;
            if (w < want)
                w = want;
        }
    }
    top = car_top[car_gear];
    if (car_wreck) {
        v = 0;
        w = 0;
        if (!--car_wreck)
            car_lat = 0;
    } else if (f & DO_BRAKE) {
        v = v > BRAKE ? v - BRAKE : 0;
    } else if (f & DO_GAS) {
        if (v < top) {
            v += car_accel[car_gear << 4 | (uint8_t)(v >> 10)];
            if (v > top)
                v = top;
        } else {
            v -= OVER;
        }
    } else {
        v = v > COAST ? v - COAST : 0;
    }
    if (v > OFF_TOP && (car_lat > OFF_EDGE || car_lat < -OFF_EDGE))
        v -= OFF_DRAG;
    car_speed = v;
    car_wheel = w;
    t = v >> 8;
    lat = (int32_t)car_lat + ((int16_t)w * (int16_t)car_turn[t] >> 1)
        - (int16_t)((track[car_slice] & 15) - 7) * (int16_t)car_cent[t];
    car_lat = lat > LAT_MAX ? LAT_MAX : lat < -LAT_MAX ? -LAT_MAX : (int16_t)lat;
    car_frac += v;
    if (car_frac < v && ++car_slice >= road_slices) {
        car_slice = 0;
        ++car_laps;
    }
}

/* Whether ours has run into the back of car i (server/internal/car's
 * Touch: within 0.6 of a slice behind it, within 22 across, and faster):
 * then ours is slowed to seven eighths of the other's speed and knocked 3
 * aside, no further than a car may go. */
static uint8_t touch_car(uint8_t i)
{
    uint16_t of = o_frac_lo[i] | (uint16_t)o_frac_hi[i] << 8, os = o_slice_lo[i] | (uint16_t)o_slice_hi[i] << 8;
    uint16_t d = of - car_frac, ds = os - car_slice, sp;
    int32_t w;
    if (of < car_frac)
        --ds;
    if (ds && (uint16_t)(ds + road_slices))
        return 0;
    if (!d || d >= TOUCH_LONG)
        return 0;
    w = (int32_t)car_lat - (int16_t)((uint16_t)o_lat[i] << 8);
    if (w >= TOUCH_WIDE || w <= -TOUCH_WIDE)
        return 0;
    sp = o_speed_lo[i] | (uint16_t)o_speed_hi[i] << 8;
    if (sp >= car_speed)
        return 0;
    car_speed = sp - (sp >> 3);
    if (w >= 0)
        car_lat = car_lat > LAT_MAX - (3 << 8) ? LAT_MAX : car_lat + (3 << 8);
    else
        car_lat = car_lat < -LAT_MAX + (3 << 8) ? -LAT_MAX : car_lat - (3 << 8);
    return 1;
}

uint8_t others_step(uint8_t touch)
{
    uint8_t i, hit = 0;
    uint16_t f, v, s;
    for (i = 0; i < o_n; ++i) {
        v = o_speed_lo[i] | (uint16_t)o_speed_hi[i] << 8;
        f = (o_frac_lo[i] | (uint16_t)o_frac_hi[i] << 8) + v;
        o_frac_lo[i] = (uint8_t)f;
        o_frac_hi[i] = f >> 8;
        if (f < v) {
            s = (o_slice_lo[i] | (uint16_t)o_slice_hi[i] << 8) + 1;
            if (s >= road_slices)
                s = 0;
            o_slice_lo[i] = (uint8_t)s;
            o_slice_hi[i] = s >> 8;
        }
        if (touch && !car_wreck)
            hit |= touch_car(i);
    }
    return hit;
}
