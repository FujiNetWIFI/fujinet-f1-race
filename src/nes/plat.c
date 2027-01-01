/*
 * plat.c -- the NES: start-up, the frame clock (plat.h).
 */
#include "plat.h"
#include "sound.h"
#include "nes.h"

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#define MAX_SKIP 4              /* passes without drawing, at most, when behind */

uint16_t frame_count;
static uint8_t last_rt;

void plat_init(void)
{
    last_rt = tick_all;
    snd_init();
}

/* A console has nowhere to go back to: the title stays. */
void plat_quit(void)
{
}

static void catch_up(void)
{
    uint8_t now = tick_all;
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
    static uint8_t seed = 0x5A;
    seed = (uint8_t)(seed * 5 + 1 + (uint8_t)nes_frames + tick_all);
    return seed;
}

uint8_t plat_hz(void)
{
    return nes_region ? 50 : 60;
}
