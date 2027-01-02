/*
 * plat.c -- the Apple II's clock for the screens, and randomness. (From
 * FujiNet Golf's; its start-up is boot.c.)
 *
 * The screens' loop is one pass a jiffy: when a pass took longer,
 * frame_wait returns at once; a long stall (a SmartPort call, an appkey) is
 * let go rather than raced after. The race has its own loop (run.s).
 */
#include "plat.h"
#include "a2.h"

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#define MAX_SKIP 4              /* passes without waiting, at most, when behind */
#define MOST_STEPS 12           /* a picture may take so many sixtieths: double hi-res, a full road */

static uint16_t seed = 0x1234;

void __fastcall__ spin(uint8_t n);

void frame_wait(void)
{
    static uint16_t seen;
    static uint8_t skipped;     /* passes since the last that waited */
    uint16_t d;
    frame_tick();
    seed += frame_count;
    if (clk_mode == 4) {        /* no clock: about a jiffy, the pass's own work among it */
        spin(50);
        jiffy();
        return;
    }
    d = frame_count - seen;
    if (d > CATCH_UP) {         /* a stall: let it go */
        seen = frame_count - 1;
        d = 1;
    }
    if (d >= 2 && skipped < MAX_SKIP) {
        ++skipped;
        ++seen;                 /* behind: a pass with no waiting */
        return;
    }
    skipped = 0;
    while (frame_count == seen)
        frame_tick();
    ++seen;
}

/* Jiffies since this was last asked (MOST_STEPS at most): the car's steps. */
uint8_t plat_ticks(void)
{
    static uint16_t was;
    uint16_t d;
    frame_tick();
    d = frame_count - was;
    was = frame_count;
    return d > MOST_STEPS ? MOST_STEPS : (uint8_t)d;
}

uint8_t plat_rand(void)
{
    seed ^= seed << 7;
    seed ^= seed >> 9;
    seed ^= seed << 8;
    return (uint8_t)seed;
}

uint8_t plat_hz(void)
{
    return clk_pal ? 50 : 60;
}
