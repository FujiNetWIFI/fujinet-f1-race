/*
 * run.c -- the race on the Master System, a frame at a time: the pad, the
 * cars' steps, the rows and the sprites into the set that is being made,
 * the clock and the speed in the words, the server's moments taken apart
 * as they come and our own word sent. race_run goes round and comes back
 * (drive.c) only for what is rare. (The NES's src/nes/run.s, in C: the
 * frame's heavy parts are disp.asm's, road.asm's and sprites.asm's.)
 *
 * A frame's order is for the loop's sake (disp.asm): it does the sums of
 * the set it is given only if it is given before the road's first line,
 * and the blank shows a set only if it is handed over before then too.
 * So the car's steps and the rows' slices come first, then the sprites of
 * the set before; and what can be late without a frame shown twice comes
 * after: what is in sight, the link, the words.
 */
#include <string.h>
#include "race.h"
#include "sms.h"
#include "plat.h"
#include "sound.h"
#ifndef TEST_NO_NET
#include "game.h"
#include "proto.h"
#include "nstrans.h"
extern uint8_t ns_budget, net_bad, net_credited;
extern uint8_t snap[];
uint8_t ns_frame(void);
#endif

#define SAY_EVERY  6            /* steps between our words to the server */
#define LINK_BYTES 32           /* bytes from the server taken apart a frame */
#define TOUCH_LONG 39322u
#define TOUCH_WIDE 22
#define LATMAX     CAR_LATMAX_C

__sfr __at 0xDC PAD_A;          /* 0 = down: up down left right 1 2 */
__sfr __at 0xDD PAD_B;          /* bit 4: Reset, 0 = down */
#define J_UP    0x01
#define J_DOWN  0x02
#define J_LEFT  0x04
#define J_RIGHT 0x08
#define J_1     0x10
#define J_2     0x20
extern volatile uint8_t pause_flag;     /* crt0: the Pause button flips it */

uint8_t race_ctl, race_steps, race_touched, race_hold, race_mine;
uint8_t clk_min, clk_sec, clk_60, clk_on, run_len, run_heard, run_every, auto_gas;
uint16_t race_drawn, green, car_steps, run_spare;
#ifdef RIG_AUTO
extern uint8_t race_auto;
void rig_stick(void);
#endif

static uint8_t pend, fpend, tick_due, tickn, held, paused, hudn, gear, say_in, say_due, seen[3];
static uint16_t at;

/* two digits of 0 to 59, and the hundredths that a sixtieth is */
static uint8_t t10[60], t1[60], h10[60], h1[60];

void run_init(void)
{
    uint8_t n, h = 0, third = 0;
    for (n = 0; n < 60; ++n) {
        t10[n] = '0' + n / 10;
        t1[n] = '0' + n % 10;
        h10[n] = '0' + h / 10;
        h1[n] = '0' + h % 10;
        ++h;                    /* a sixtieth on: a hundredth and two thirds */
        third += 2;
        if (third >= 3) {
            third -= 3;
            ++h;
        }
    }
    run_every = 63;
    auto_gas = 1;
}

void run_pose(void)
{
    tick_due = fpend = pend = 0;
    gear = 0xFF;
    paused = pause_flag;
}

/* Whether ours has run into the back of car i (server/internal/car's
 * Touch: within 0.6 of a slice behind it, within 22 across, and faster):
 * then ours is slowed to seven eighths of the other's speed and knocked 3
 * aside, no further than a car may go. */
uint8_t touch_car(uint8_t i) __z88dk_fastcall
{
    uint16_t of = o_frac_lo[i] | (uint16_t)o_frac_hi[i] << 8, os = o_slice_lo[i] | (uint16_t)o_slice_hi[i] << 8;
    uint16_t d = of - car_frac, ds = os - car_slice, sp;
    int16_t w;
    int8_t lat;
    if (of < car_frac)
        --ds;
    if (ds && (uint16_t)(ds + road_slices))
        return 0;
    if (!d || d >= TOUCH_LONG)
        return 0;
    lat = (int8_t)((uint16_t)car_lat >> 8);
    w = (int16_t)lat - o_lat[i];
    if (w < -TOUCH_WIDE || w >= TOUCH_WIDE)
        return 0;
    if (w == -TOUCH_WIDE && !(uint8_t)car_lat)  /* (22 to the left of it, less a fraction) */
        return 0;
    sp = o_speed_lo[i] | (uint16_t)o_speed_hi[i] << 8;
    if (sp >= car_speed)
        return 0;
    car_speed = sp - (sp >> 3);
    if (w >= 0) {
        if (lat >= 0 && lat >= CAR_LATMAX - 3)
            car_lat = (int16_t)CAR_LATMAX << 8;
        else
            car_lat += 3 << 8;
    } else {
        if (lat < 0 && lat < -CAR_LATMAX + 3)
            car_lat = -((int16_t)CAR_LATMAX << 8);
        else
            car_lat -= 3 << 8;
    }
    return 1;
}

/* the pad: left and right steer; up is a gear down, down a gear up; 1 is
 * the brake, 2 the throttle unless that is on by itself */
static void stick(void)
{
    uint8_t now = ~PAD_A, fl = 0, down;
    in_steer = now & J_LEFT ? -STEER_MAX : now & J_RIGHT ? STEER_MAX : 0;
    if (auto_gas || (now & J_2))
        fl = DO_GAS;
    if (now & J_1)
        fl = DO_BRAKE;
    down = now & ~held & (J_UP | J_DOWN);
    held = now;
    if (down & J_UP)
        fl |= DO_DOWN;
    if (down & J_DOWN)
        fl |= DO_UP;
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
    if (!n)
        return;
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
        if (car_slice != at) {  /* (race.c marks the slices that have something to hit) */
            at = car_slice;
            if (((const uint8_t *)TRACK_ADDR)[at] & 0x80)
                pend = RUN_HIT;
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

/* the words: the clock every frame, the speed every eighth, the gear when
 * it changes */
static void words(void)
{
    uint8_t n;
    uint16_t v;
    if (clk_on) {
        n = clk_60;
        hud[22] = h10[n];
        hud[23] = h1[n];
        n = clk_sec;
        hud[19] = t10[n];
        hud[20] = t1[n];
        hud[17] = '0' + (clk_min < 10 ? clk_min : 9);
        hud_new |= HUD_CLOCK;
    }
    ++hudn;
    if (!(hudn & 3))
        snd_pitch();            /* (the engine's note, every fourth frame) */
    if (!(hudn & 7)) {          /* km/h: the speed's 27/1024ths (136.5 is a metre a second) */
        v = (uint16_t)(car_speed >> 6) * 27 >> 4;
        hud[35] = '0' + v % 10;
        v /= 10;
        hud[34] = v ? '0' + v % 10 : ' ';
        hud[33] = v >= 10 ? '0' + v / 10 : ' ';
        hud_new |= HUD_SPEED;
    }
    if (car_gear != gear) {
        gear = car_gear;
        hud[62] = '1' + gear;
        hud_new |= HUD_GEAR;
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
static uint8_t moment(void)
{
    const uint8_t *p = nst_buf + 1 + G_CARS;
    uint8_t n, k = 0, ph, c;
    uint16_t g;
    if (run_len < 1 + G_CARS)
        return 0;
    memcpy(snap, nst_buf + 1, G_CARS);
    ph = snap[G_PHASE] >> 4;
    if (ph == PH_QLIGHTS || ph == PH_LIGHTS) {
        g = snap[G_GREEN] | (uint16_t)snap[G_GREEN + 1] << 8;
        if (g < green)
            green = g;
    }
    n = snap[G_NCARS];
    if ((uint8_t)(1 + G_CARS + n * G_CAR) <= run_len) {     /* (cut short: the cars stay as they were) */
        for (; n; --n, p += G_CAR) {
            c = p[0] & 7;
            if (c == race_mine || k >= MAX_CARS)
                continue;
            o_seat[k] = c;
            o_flags[k] = p[0] >> 3;
            o_slice_lo[k] = p[1];
            o_slice_hi[k] = p[2];
            o_frac_lo[k] = 0;
            o_frac_hi[k] = p[3];
            o_lat[k] = p[4];
            o_speed_hi[k] = p[5] >> 2;      /* its speed, a 64th of it */
            o_speed_lo[k] = p[5] << 6;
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
    uint8_t took = 0, was, n;
    for (;;) {
        if (fpend)              /* a frame the caller has not had yet is still in the buffer */
            return;
        if (took >= LINK_BYTES)
            break;
        ns_budget = LINK_BYTES - took;
        was = nst_taken;
        n = ns_frame();
        took += (uint8_t)(nst_taken - was);
        if (!n)
            break;
        if (n == 255) {
            ++net_bad;
            continue;
        }
        run_len = n;
        run_heard = 1;
        if (nst_buf[0] != 'g') {
            fpend = RUN_FRAME;  /* (the caller's: no more is taken until it has had it) */
            return;
        }
        if (moment()) {
            fpend = RUN_PHASE;
            return;
        }
    }
    if ((uint8_t)(nst_taken - net_credited) >= 48) {    /* what we have taken, every 48 bytes */
        nst_tbuf[0] = 'C';
        nst_tbuf[1] = was = nst_taken;
        if (nst_send(2))
            net_credited = was;
    }
}
#endif

/* uint8_t race_run(void): frames, until there is something for the caller */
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
        if (tick_due) {
            tick_due = 0;
            return RUN_TICK;
        }
        /* The loop's sums of the set given to it last, and the set handed
         * over before that on the screen: both waited for, and the link has
         * its turn meanwhile. */
        while (disp_busy()) {
            ++run_spare;
#ifndef TEST_NO_NET
            ns_idle();
#endif
        }
        /* Pause hands the throttle over; with 2 held, or the first console's Reset, it leaves */
        if (!(PAD_B & 0x10))
            return RUN_KEY;
        if (pause_flag != paused) {
            paused = pause_flag;
            if (!(PAD_A & J_2))
                return RUN_KEY;
            auto_gas ^= 1;
            pend = RUN_GAS;
        }
        if (!(++tickn & run_every))
            tick_due = 1;
        stick();
        n = plat_ticks();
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
        if ((race_ctl & RACE_RIDE) && o_n) {    /* watching: from the first of the others */
            car_slice = o_slice_lo[0] | (uint16_t)o_slice_hi[0] << 8;
            car_frac = o_frac_lo[0] | (uint16_t)o_frac_hi[0] << 8;
            car_lat = (int16_t)((uint16_t)(uint8_t)o_lat[0] << 8);
            car_speed = o_speed_lo[0] | (uint16_t)o_speed_hi[0] << 8;
            car_wheel = o_wheel[0];
        }
        upkeep();
        /* The picture, into the set that is being made: the rows' slices,
         * and the slide at the eye; the loop does the sums from there.
         * Then the sprites of the set it did them for last, which is the
         * next frame's; and what is in sight now. */
        road_pre();
        road_w();
        disp_go();
        if (set_place != 0xFF) {
            spr_place();
            road_cuts();
            disp_pub();
        }
        /* (what the set given just now has besides: any time before its turn) */
        road_ev(set_sum);
        spr_look(set_sum);
        ++race_drawn;
#ifndef TEST_NO_NET
        link();
        if (say_due)
            say();
#endif
        words();
    }
}
