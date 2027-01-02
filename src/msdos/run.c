/*
 * run.c -- the race on the PC, a picture at a time: the stick, the cars'
 * steps, the picture (draw.c, each program's), the clock and the speed in
 * the words, the server's moments taken apart as they come and our own word
 * sent. race_run goes round and comes back (drive.c) only for what is rare.
 */
#include <string.h>
#include "race.h"
#include "draw.h"
#include "msdos.h"
#include "input.h"
#include "sound.h"
#include "cartab.h"
#ifndef TEST_NO_NET
#include "game.h"
#include "proto.h"
#include "nstrans.h"
extern uint8_t net_bad;
#endif

#define SAY_EVERY  6            /* steps between our words to the server */
#define TICK_EVERY 64           /* jiffies between RUN_TICKs */

uint8_t race_ctl, race_steps, race_touched, race_hold, race_mine, race_livery;
uint8_t clk_min, clk_sec, clk_60, clk_on, run_len, run_heard, run_every, auto_gas;
uint16_t race_drawn, green, car_steps;

static uint8_t pend, fpend, tickn, say_in, say_due;
static uint16_t at;

void run_init(void)
{
    run_every = 63;
    auto_gas = 1;
}

void run_pose(void)
{
    fpend = pend = tickn = say_due = 0;
    say_in = SAY_EVERY;
    at = 0xFFFF;
    plat_ticks();
}

/* left and right steer; up is a gear down, down a gear up */
static void stick(void)
{
    uint8_t fl = 0;
    input_poll();
    in_steer = inp_dir & IN_LEFT ? -STEER_MAX : inp_dir & IN_RIGHT ? STEER_MAX : 0;
    if (auto_gas || inp_btn2)
        fl = DO_GAS;
    if (inp_btn)
        fl = DO_BRAKE;
    if (inp_down & IN_UP)
        fl |= DO_DOWN;
    if (inp_down & IN_DOWN)
        fl |= DO_UP;
    inp_down = 0;
    if (race_ctl & RACE_HOME) { /* its race is run: the brakes */
        in_steer = 0;
        fl = DO_BRAKE;
    }
    in_flags = fl;
#ifdef RIG_AUTO
    if (race_auto)
        rig_stick();
#endif
}

static void upkeep(void)
{
    uint8_t n = race_steps;
    if (!(race_ctl & RACE_GO)) {
        if (green != 0xFFFF) {
            if (green <= n) {
                green = 0xFFFF;
                pend = RUN_GO;
                if (!(race_mine & 0x80)) {
                    race_ctl |= RACE_GO;
                    clk_on = 1;
                }
            } else {
                green -= n;
            }
        }
    } else {
        car_steps += n;
        if (say_in <= n) {
            say_in = SAY_EVERY;
            say_due = 1;
        } else {
            say_in -= n;
        }
        if (car_slice != at) {
            /* every slice since: at speed a slow machine's picture is more than one on */
            if (at == 0xFFFF)
                at = car_slice;
            while (at != car_slice) {
                if (++at >= road_slices)
                    at = 0;
                if (hits[at >> 3] & 1 << (at & 7))
                    pend = RUN_HIT;
            }
        }
    }
    if (clk_on) {
        n += clk_60;
        if (n >= 60) {
            n -= 60;
            if (++clk_sec >= 60) {
                clk_sec = 0;
                ++clk_min;
            }
        }
        clk_60 = n;
    }
}

#ifndef TEST_NO_NET
static void say(void)
{
    uint8_t g = car_gear;
    nst_tbuf[0] = 'S';
    nst_tbuf[1] = (uint8_t)car_steps;
    nst_tbuf[2] = car_steps >> 8;
    nst_tbuf[3] = (uint8_t)car_slice;
    nst_tbuf[4] = car_slice >> 8;
    nst_tbuf[5] = car_frac >> 8;
    nst_tbuf[6] = (uint16_t)car_lat >> 8;
    nst_tbuf[7] = (uint8_t)car_speed;
    nst_tbuf[8] = car_speed >> 8;
    if (car_wreck)
        g |= 0x08;
    if (in_flags & DO_BRAKE)
        g |= 0x04;
    nst_tbuf[9] = g;
    nst_tbuf[10] = car_wheel;
    if (nst_send(11))
        say_due = 0;
}

/* A moment: its head kept (snap), the lamps' count taken if it is the
 * sooner, the other cars (ours left out); 1 if its phase, our place or our
 * laps are not the last one's. */
static uint8_t snap_take(void)
{
    static uint8_t seen[3];
    const uint8_t *p = nst_buf + 1;
    uint8_t ph, n, i, k;
    uint16_t g;
    if (run_len < 1 + G_CARS)
        return 0;
    memcpy(snap, p, G_CARS);
    ph = snap[G_PHASE] >> 4;
    if (ph == PH_QLIGHTS || ph == PH_LIGHTS) {
        g = snap[G_GREEN] | (uint16_t)snap[G_GREEN + 1] << 8;
        if (g < green)
            green = g;
    }
    n = snap[G_NCARS];
    if (n <= MAX_CARS + 1 && run_len >= 1 + G_CARS + n * G_CAR) {   /* (cut short: they stay as they were) */
        p += G_CARS;
        for (i = k = 0; i < n && k < MAX_CARS; ++i, p += G_CAR) {
            if ((p[0] & 7) == race_mine)
                continue;
            o_seat[k] = p[0] & 7;
            o_flags[k] = p[0] >> 3;
            o_slice_lo[k] = p[1];
            o_slice_hi[k] = p[2];
            o_frac_lo[k] = 0;
            o_frac_hi[k] = p[3];
            o_lat[k] = p[4];
            o_speed_lo[k] = p[5] << 6;
            o_speed_hi[k] = p[5] >> 2;
            o_wheel[k] = p[6];
            ++k;
        }
        o_n = k;
    }
    if (snap[G_PHASE] == seen[0] && snap[G_PLACE] == seen[1] && snap[G_LAPS] == seen[2])
        return 0;
    seen[0] = snap[G_PHASE];
    seen[1] = snap[G_PLACE];
    seen[2] = snap[G_LAPS];
    return 1;
}

/* what has come from the server */
static void link(void)
{
    uint8_t n;
    while (!fpend && (n = nst_frame()) != 0) {
        if (n == 255) {
            ++net_bad;
            continue;
        }
        run_len = n;
        run_heard = 1;
        if (nst_buf[0] != 'g')
            fpend = RUN_FRAME;  /* (the caller's: no more is taken until it has had it) */
        else if (snap_take())
            fpend = RUN_PHASE;
    }
    if ((uint8_t)(nst_taken - net_credited) >= 48) {    /* what we have taken, every 48 bytes */
        nst_tbuf[0] = 'C';
        nst_tbuf[1] = n = nst_taken;
        if (nst_send(2))
            net_credited = n;
    }
}
#endif

/* pictures, until there is something for the caller */
uint8_t race_run(void)
{
    uint8_t n;
    for (;;) {
        if (fpend) {
            n = fpend;
            fpend = 0;
            return n;
        }
        if (pend) {
            n = pend;
            pend = 0;
            return n;
        }
        if (tickn > run_every) {
            tickn = 0;
            return RUN_TICK;
        }
        stick();
        input_take();
        if (ev_key == KEY_ESC)
            return RUN_KEY;
        if (ev_key == 'G') {
            auto_gas ^= 1;
            pend = RUN_GAS;
        }
        do                      /* (a picture a jiffy at most) */
            n = plat_ticks();
        while (!n);
        tickn += n;
        if (race_hold)
            n = 0;
        race_steps = n;
        race_touched = 0;
        for (; n; --n) {
            if (race_ctl & RACE_GO)
                car_step();
            race_touched |= others_step(race_ctl & RACE_TOUCH);
            in_flags &= DO_GAS | DO_BRAKE;
        }
        if (race_touched)
            snd_cue(SND_BUMP);
        if ((race_ctl & RACE_RIDE) && o_n) {    /* watching: from the first of the others */
            car_slice = o_slice_lo[0] | (uint16_t)o_slice_hi[0] << 8;
            car_frac = o_frac_lo[0] | (uint16_t)o_frac_hi[0] << 8;
            car_lat = (int16_t)((uint16_t)(uint8_t)o_lat[0] << 8);
            car_speed = o_speed_lo[0] | (uint16_t)o_speed_hi[0] << 8;
            car_wheel = o_wheel[0];
            race_livery = o_seat[0];
        }
        upkeep();
        snd_tick();
        draw_picture();
        ++race_drawn;
#ifndef TEST_NO_NET
        link();
        if (say_due)
            say();
#endif
    }
}
