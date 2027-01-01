/*
 * plat.c -- the 7800: start-up, the frame clock (plat.h).
 */
#include "plat.h"
#include "scr.h"
#include "input.h"
#include "sound.h"
#include "nstrans.h"
#include "atari.h"

void road_init(void);           /* road.s */

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#define MAX_SKIP 4              /* passes without drawing, at most, when behind */

uint16_t frame_count;
static uint8_t last_rt;

void plat_init(void)
{
    dsp_detect();
    POKEY_SKCTL = 3;
    POKEY_AUDCTL = 0;
    last_rt = dsp_ticks;
    snd_init();
    input_init();
    scr_init();
}

/* A console has nowhere to go back to: the title stays. */
void plat_quit(void)
{
#ifndef TEST_NO_NET
    nst_close();
#endif
}

static void catch_up(void)
{
    uint8_t now = dsp_ticks;
    frame_count += (uint8_t)(now - last_rt);
    last_rt = now;
}

void frame_wait(void)
{
    static uint16_t seen;
    static uint8_t skipped;     /* passes since the last drawn */
    uint16_t d;
    catch_up();
    d = frame_count - seen;
    if (d > CATCH_UP) {         /* a stall: let it go */
        seen = frame_count - 1;
        d = 1;
    }
    if (d >= 2 && skipped < MAX_SKIP) {
        ++skipped;
        ++seen;                 /* behind: a pass with no drawing */
        return;
    }
    skipped = 0;
    while (frame_count == seen)
        catch_up();
    ++seen;
}

/* Jiffies since this was last asked (six at most): the car's steps. */
uint8_t plat_ticks(void)
{
    static uint16_t was;
    uint16_t d;
    catch_up();
    d = frame_count - was;
    was = frame_count;
    return d > 6 ? 6 : (uint8_t)d;
}

uint8_t plat_rand(void)
{
    return POKEY_RANDOM;
}

uint8_t plat_hz(void)
{
    return dsp_pal ? 50 : 60;
}
