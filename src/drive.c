/*
 * drive.c -- the race, between the server's moments and the machine's
 * picture (race.h). The machine's own loop (race_run) keeps the frames
 * going: the stick, the cars' steps, the picture, the clock, the other
 * cars as each moment has them, and our car's word to the server ten
 * times a second. This is what it comes back for: a moment that changes
 * the phase, the lamps, our place or our laps; the green; a thing beside
 * the road to hit.
 *
 * The lamps count down in the moments, and our own count of them starts
 * the car: so every machine goes at the same tick whatever its line's
 * delay.
 */
#include <string.h>
#include "game.h"
#include "race.h"
#include "plat.h"
#include "sound.h"
#include "nstrans.h"

static uint8_t phase;           /* the room's, as the last moment had it */
static uint8_t lamps, shown_lap, shown_place, racing, home, field;
static uint16_t at_slice;       /* the slice our car was last looked at on */
static uint8_t tnext;           /* the first thing at or after it */

static uint8_t racers(void)
{
    uint8_t at = R_SEATS, n = 0;        /* (a seat after a seat: no multiplying) */
    do {
        if (room[at] & SEAT_RACING)
            ++n;
        at += R_SEAT;
    } while (at != R_SEATS + SEATS * R_SEAT);
    return n;
}

/* the first thing at or after our slice */
static void things_at(void)
{
    at_slice = car_slice;
    for (tnext = 0; tnext < thing_n && LE16(things[tnext]) < car_slice; ++tnext)
        ;
}

/* our car where the room has put it */
static void placed(const uint8_t *c)
{
    car_slice = LE16(c + 1);
    car_frac = (uint16_t)c[3] << 8;
    car_lat = (int16_t)((uint16_t)c[4] << 8);
    car_speed = 0;
    car_wheel = 0;
    car_gear = car_wreck = 0;
    things_at();
}

/* the clock from the server's hundredths (once: it is two divisions) */
static void clock_from(const uint8_t *t)
{
    uint16_t lo = t[0] | W16(t[1]) << 8, secs;
    if (t[2]) {                 /* (past ten minutes: no race is so long) */
        clk_min = 99;
        clk_sec = clk_60 = 0;
        return;
    }
    secs = lo / 100;
    clk_60 = (uint8_t)(lo % 100) * 3 / 5;
    clk_min = secs / 60;
    clk_sec = secs % 60;
}

static void lit(uint8_t n)
{
    if (n == lamps)
        return;
    if (n >= 1 && n <= 5)
        snd_cue(SND_LAMP);
    else if (n == 6 && lamps <= 5)
        snd_cue(SND_GREEN);
    lamps = n;
    hud_lamps(n);
}

/* A moment has come that the loop could not take by itself. cars: its
 * cars as they were sent (on the lamps ours is the first of them: where
 * the room has put it), or 0. */
static void moment(const uint8_t *cars)
{
    uint8_t ph = snap[G_PHASE] >> 4, n;
    if (ph != phase) {
        if (ph == PH_QLIGHTS || ph == PH_LIGHTS) {
            race_ctl &= ~(RACE_GO | RACE_HOME);
            home = 0;
            clk_min = clk_sec = clk_60 = clk_on = 0;
            if (cars && snap[G_NCARS] && (cars[0] & 7) == my_seat)
                placed(cars);
            hud_say(0);
            shown_lap = shown_place = 0xFF;
        } else if ((ph == PH_QUALIFY || ph == PH_RACE) && racing && !(race_ctl & RACE_GO)) {
            race_ctl |= RACE_GO;        /* (the lamps' last moments never came) */
            green = 0xFFFF;
            clk_on = 1;
        }
        if (ph >= PH_LIGHTS)
            race_ctl |= RACE_TOUCH;
        else
            race_ctl &= ~RACE_TOUCH;
        phase = ph;
    }
    if (ph == PH_QLIGHTS || ph == PH_LIGHTS)
        lit(snap[G_PHASE] & 15);
    /* (What is shown is kept after the call that shows it: zsdcc makes of
     * `if (a != b) { b = a; ...` a subtraction and keeps the difference.
     * tools/z80/subscan.py looks for that in what it wrote.) */
    if (racing && snap[G_LAPS] != shown_lap) {
        n = phase <= PH_QDONE ? 0 : (uint8_t)SETTING(SET_LAPS);
        hud_lap(snap[G_LAPS] < n ? snap[G_LAPS] + 1 : n, n);
        shown_lap = snap[G_LAPS];
    }
    if (racing && snap[G_PLACE] != shown_place) {
        hud_place(snap[G_PLACE], field);
        shown_place = snap[G_PLACE];
    }
    if (racing && !home) {
        /* home: the lap run in qualifying, the laps in the race */
        if (ph == PH_QUALIFY ? snap[G_LAPS] >= 1 : ph >= PH_RACE && snap[G_LAPS] >= (uint8_t)SETTING(SET_LAPS)) {
            home = 1;
            race_ctl |= RACE_HOME;
            clk_on = 0;
            hud_say(ph == PH_QUALIFY ? "YOUR LAP" : "HOME");
            snd_cue(SND_FLAG);
        }
    }
}

void drive_enter(void)
{
    racing = my_seat < SEATS && (SEAT_FLAGS(my_seat) & SEAT_RACING);
    phase = 0xFF;
    lamps = 7;
    green = 0xFFFF;
    o_n = 0;
    home = 0;
    shown_lap = shown_place = 0xFF;
    run_every = 63;
    race_ctl = racing ? 0 : RACE_RIDE;
    race_mine = racing ? my_seat : 0xFF;
    race_livery = racing ? my_seat : 0;
    field = racers();
    clk_on = 0;
    clock_from(snap + G_CLOCK);
    if (racing) {                       /* (till the moment says where: the line) */
        car_slice = 0;
        car_frac = 0;
        car_lat = 0;
        car_speed = 0;
        car_wheel = 0;
        car_gear = car_wreck = 0;
    }
    things_at();
    hud_enter();
    if (!racing)
        hud_say("WATCHING");
    race_enter();
    snd_race(1);
    moment(0);
    hud_lamps(lamps);
}

/* our car has come to a slice with something beside it (car.Hit: within 12
 * of it, a wreck, or a stop if it was slow) */
static void things_hit(void)
{
    uint8_t code;
    int8_t at, lat;
    if (car_slice < at_slice)           /* round the lap */
        tnext = 0;
    at_slice = car_slice;
    while (tnext < thing_n && LE16(things[tnext]) < car_slice)
        ++tnext;
    for (; tnext < thing_n && LE16(things[tnext]) == car_slice; ++tnext) {
        code = things[tnext][2];
        if (!(code & 0x30) || (code & 7) == 3 || car_wreck)
            continue;                   /* (over the road, or a grandstand: too far out) */
        at = (code & 7) == 1 ? 124 : 98;
        if (code & 0x10)
            at = -at;
        lat = car_lat >> 8;
        if ((int16_t)lat < (int16_t)at - 12 || (int16_t)lat > (int16_t)at + 12)
            continue;
        if (car_speed > 1500)
            car_wreck = 150;
        car_speed = 0;
        snd_cue(SND_CRASH);
    }
}

/* what race_run came back with (RUN_PHASE, RUN_GO, RUN_HIT, RUN_TICK) */
void drive_event(uint8_t ev)
{
    switch (ev) {
    case RUN_PHASE:
        moment(nst_buf + 1 + G_CARS);
        break;
    case RUN_GO:
        lit(6);
        break;
    case RUN_HIT:
        things_hit();
        break;
#ifdef TWO_BUTTONS
    case RUN_GAS:
        hud_say(auto_gas ? "AUTO GAS" : TXT_GAS_BUTTON);
        break;
#endif
    case RUN_TICK:
        racing = my_seat < SEATS && (SEAT_FLAGS(my_seat) & SEAT_RACING);
        field = racers();
        if (lamps != 7 && (clk_min || clk_sec >= 2))    /* the green has been seen (or its word was lost) */
            lit(7);
        break;
    }
}

void drive_leave(void)
{
    snd_race(0);
    race_leave();
}
