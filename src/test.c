/*
 * test.c -- the test build (TEST=1): no server, the first of the circuits
 * that come with the game, and hooks for the rigs. test_cmd:
 *
 *   1  run the car's check (tools/atarisim/carcheck.py): the scripted
 *      drive of server/internal/car's test, its sum left in test_sum
 *   2  the car stands where the rig puts it (race_hold)
 *   3  the circuit test_track, then as 2
 *   4  the circuit test_track, then driven
 *   5  calib.s's loop of 328,960 cycles with the screen off, and
 *   6  with the race's screen on: how many frames it took (calib_frames,
 *      calib_line) is how many of a frame's cycles the program has
 */
#ifdef TEST_BUILD

#include <string.h>
#include "race.h"
#include "plat.h"
#include "input.h"
#ifdef __MSDOS__
#include "msdos.h"
#else
#include "atari.h"
#endif
#include "sound.h"

extern const uint8_t test_tracks[], test_at_lo[], test_at_hi[], test_len_lo[], test_len_hi[], test_count;
extern uint8_t race_hold;

uint8_t test_cmd, test_done;
#if defined(APPLE2GS) || defined(APPLE2) || defined(__MSDOS__)
#define calib() ((void)0)       /* (its engine times itself: engine.s, WHEN) */
#else
void calib(void);               /* calib.s */
#endif
#ifdef ATARI48
uint8_t __fastcall__ ovl_load(const char *name);
#endif
uint8_t test_track;             /* which circuit (a rig sets it, then test_cmd 3: load it) */
uint16_t test_sum;
uint32_t test_seed;

static uint16_t next(void)
{
    test_seed = test_seed * 1664525UL + 1013904223UL;
    return (uint16_t)(test_seed >> 16);
}

static void mix(uint8_t b)
{
    test_sum = test_sum * 31 + b;
}

/* the drive of car_test.go's script: 6000 steps on a lap of 200 slices
 * whose bend the script itself sets */
static void car_check(void)
{
    uint16_t step, r;
    uint8_t flags = 0;
    int8_t steer = 0;
    road_slices = 200;
    memset((void *)TRACK_ADDR, 7 | 7 << 4, 200);
    car_slice = car_frac = car_speed = 0;
    car_lat = 0;
    car_wheel = 0;
    car_gear = car_wreck = car_laps = 0;
    test_seed = 12345;
    test_sum = 0;
    for (step = 0; step < 6000; ++step) {
        if (step % 20 == 0) {
            r = next();
            steer = (int8_t)((int8_t)(r % 3) - 1) * STEER_MAX;
            flags = 0;
            if ((r >> 2) % 7 == 0)
                flags |= DO_BRAKE;
            if ((r >> 5) % 5 == 0)
                flags |= DO_UP;
            if ((r >> 8) % 11 == 0)
                flags |= DO_DOWN;
            if (!(flags & DO_BRAKE) && (r >> 11) % 9 != 0)
                flags |= DO_GAS;
            if ((r >> 14) % 4 == 0)
                memset((void *)TRACK_ADDR, (uint8_t)(next() % 15) | 7 << 4, 200);
        } else {
            flags &= DO_GAS | DO_BRAKE;
        }
        in_steer = steer;
        in_flags = flags;
        car_step();
        mix((uint8_t)car_slice);
        mix(car_slice >> 8);
        mix((uint8_t)car_frac);
        mix(car_frac >> 8);
        mix((uint8_t)car_speed);
        mix(car_speed >> 8);
        mix((uint8_t)car_lat);
        mix((uint16_t)car_lat >> 8);
        mix((uint8_t)car_wheel);
        mix(car_gear);
        mix(car_wreck);
        mix(car_laps);
    }
}

int main(void)
{
#ifdef ATARI48                  /* (start-up's code, then the road's first strips: files of their own, ovl.s) */
    while (!ovl_load("MENU    OVL"))
        ;
#endif
    plat_init();
    race_init();
#ifdef ATARI48
    while (!ovl_load("RACE    OVL"))
        ;
#endif
    run_every = 0;              /* (a look at the rig's orders every frame) */
    for (;;) {
        if (test_track >= test_count)
            for (;;)
                ;
        {
            const uint8_t *p = test_tracks + (test_at_lo[test_track] | (uint16_t)test_at_hi[test_track] << 8);
            uint16_t len = test_len_lo[test_track] | (uint16_t)test_len_hi[test_track] << 8;
            track_begin();
            for (; len > 96; len -= 96, p += 96)
                track_feed(p, 96);
            track_feed(p, (uint8_t)len);
            if (!track_end())
                for (;;)
                    ;
        }
        if (test_cmd == 3)
            test_cmd = 2;
        else if (test_cmd == 4)
            test_cmd = 0;
        car_slice = 20;
        car_frac = 0;
        car_speed = 0;
        car_lat = 0;
        car_wheel = 0;
        car_gear = car_wreck = car_laps = 0;
        race_ctl = RACE_GO;
#ifdef __MSDOS__
        hud_enter();
        hud_lap(2, 5);
        hud_place(3, 8);
#endif
        race_enter();
        snd_race(1);
        test_done = 0;
        while (test_cmd != 1 && test_cmd != 5 && test_cmd < 3) {
            race_hold = test_cmd == 2;
            race_run();
            if (test_cmd == 6) {        /* (the race's screen on, or off if the rig has poked dsp_dma) */
                calib();
                test_cmd = 0;
                test_done = 1;
            }
        }
        race_leave();
        if (test_cmd == 5) {            /* (the display is off: race_leave) */
            calib();
            test_cmd = 0;
            test_done = 1;
        }
        if (test_cmd == 1) {
            car_check();
            test_cmd = 0;
            test_done = 1;
        }
    }
}

#endif
