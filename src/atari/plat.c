/*
 * plat.c -- start-up, the 60 Hz clock and quitting (from M.U.L.E.).
 *
 * The clock is RTCLOK, which the OS counts in the vertical blank even while
 * SIO is busy. On a PAL machine (50 Hz) every fifth blank counts twice, so
 * the game's 60 jiffies a second hold.
 *
 * The game's loop is one pass a jiffy, and a pass with four players and the
 * link can take two or three. When frame_wait finds the game behind the
 * clock it returns at once: that pass is logic only (walking, timers), so
 * our player walks at 60 steps a second as the server's bots do. Every
 * MAX_SKIP passes it draws all the same.
 */
#if defined(__ATARI__) || defined(__ATARI5200__)

#include "plat.h"
#include "scr.h"
#include "input.h"
#include "sound.h"
#include "nstrans.h"
#include "atari.h"
#ifdef __ATARI5200__
void fuji_a5200_config(void);   /* src/atari5200/nsbox.s: back to the cartridge's CONFIG */
#endif

#define RTCLOK (*(volatile uint8_t *)RTCLOK_ADDR)
#define PAL    GTIA_PAL
#define RANDOM POKEY_RANDOM
#define SOUNDR (*(volatile uint8_t *)0x41)

#define CATCH_UP 30             /* jiffies behind: past this (a stall), let them go */
#define MAX_SKIP 4              /* passes without drawing, at most, when behind */

uint16_t frame_count;
static uint8_t last_rt, pal_n, is_pal;

#ifdef ATARI48                  /* (start-up, or the lobby's: in the overlay) */
#pragma code-name (push, "OVLCODE")
#pragma rodata-name (push, "OVLRODATA")
#endif
void plat_init(void)
{
    is_pal = (PAL & 0x0E) == 0;         /* GTIA: 1 on NTSC, 0 on PAL */
#ifndef __ATARI5200__
    SOUNDR = 0;                         /* SIO quiet: no beeps over the game */
#endif
    last_rt = RTCLOK;
    snd_init();
    input_init();
    scr_init();
}

#ifdef ATARI48
#pragma rodata-name (pop)
#pragma code-name (pop)
#endif
void plat_quit(void)
{
#ifndef TEST_NO_NET
    nst_close();
#endif
#ifdef __ATARI5200__
#ifndef TEST_NO_NET
    fuji_a5200_config();                /* the cart's CONFIG */
#endif
    for (;;)
        ;
#else
    asm("jmp $E477");                   /* COLDSV */
#endif
}

static void catch_up(void)
{
    uint8_t now = RTCLOK, d = now - last_rt;
    last_rt = now;
    while (d--) {
        ++frame_count;
        if (is_pal && ++pal_n == 5) {
            pal_n = 0;
            ++frame_count;
        }
    }
}

void frame_wait(void)
{
    static uint16_t seen;
    static uint8_t skipped;     /* passes since the last drawn */
    uint16_t d;
    catch_up();
    d = frame_count - seen;
    if (d > CATCH_UP) {         /* a stall (SIO, an appkey): let it go */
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
    return RANDOM;
}

uint8_t plat_hz(void)
{
    return is_pal ? 50 : 60;
}

#endif
