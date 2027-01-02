/*
 * plat.c -- the Apple IIgs's start-up, clock and way out. (From FujiNet
 * Golf's.)
 *
 * The screens' loop is one pass a jiffy: when a pass took longer,
 * frame_wait returns at once; a long stall (a SmartPort call, an appkey) is
 * let go rather than raced after. The race has its own (run.s).
 */
#include <stdlib.h>
#include "plat.h"
#include "scr.h"
#include "input.h"
#include "sound.h"
#include "nstrans.h"
#include "gs.h"

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#define MAX_SKIP 4              /* passes without waiting, at most, when behind */

void scr_flush(void);
void snd_stop(void);

static uint16_t seed = 0x1234;

#define DEVCNT   (*(volatile uint8_t *)0xBF31)
#define DEVLST   ((volatile uint8_t *)0xBF32)
#define DEVADR32 (*(volatile uint16_t *)0xBF26)      /* slot 3, drive 2 */
#define NODEV    (*(volatile uint16_t *)0xBF10)

/* ---- start-up, once: a constructor (before main, before BSS is cleared
 * and the language card's code copied: nothing here may write BSS), in
 * the ONCE segment, which BSS takes over after. ----------------------- */
#pragma code-name (push, "ONCE")
#pragma rodata-name (push, "ONCE")
#pragma static-locals (push, off)

/* /RAM lives in bank 1, where the screen and the engine are: unplug it
 * (ProDOS TN #8). */
static void ram_off(void)
{
    uint8_t i, j;
    if (DEVADR32 == NODEV)
        return;
    for (i = DEVCNT + 1; i--;) {
        if ((DEVLST[i] & 0xF0) == 0xB0) {
            for (j = i; j < DEVCNT; ++j)
                DEVLST[j] = DEVLST[j + 1];
            DEVLST[DEVCNT] = 0;
            --DEVCNT;
            DEVADR32 = NODEV;
            return;
        }
    }
}

void plat_boot(void)
{
    ram_off();
    *(volatile uint8_t *)0xC000 = 0;    /* 80STORE off: main memory's own pages */
    *(volatile uint8_t *)0xC054 = 0;
}

#pragma static-locals (pop)
#pragma rodata-name (pop)
#pragma code-name (pop)

void plat_init(void)
{
    clk_pal = vbl_pal();
    clk_init();
    gs_setup();
    snd_init();
    input_init();
    scr_init();
}

void plat_quit(void)
{
#ifndef TEST_NO_NET
    nst_close();
#endif
    snd_stop();
    text_on();
    exit(0);
}

void frame_wait(void)
{
    static uint16_t seen;
    static uint8_t skipped;     /* passes since the last that waited */
    uint16_t d;
    scr_flush();
    frame_tick();
    d = frame_count - seen;
    if (d > CATCH_UP) {         /* a stall: let it go */
        seen = frame_count - 1;
        d = 1;
    }
    seed += frame_count;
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

/* Jiffies since this was last asked (six at most): the car's steps. */
uint8_t plat_ticks(void)
{
    static uint16_t was;
    uint16_t d;
    frame_tick();
    d = frame_count - was;
    was = frame_count;
    return d > 6 ? 6 : (uint8_t)d;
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
