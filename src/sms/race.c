/*
 * race.c -- the race's screen on the Master System: the circuit unpacked a
 * byte a slice for the road and the car. (The NES's race.c is the same
 * against another display.) For now: the circuit, and nothing drawn.
 */
#include <string.h>
#include "race.h"
#include "sms.h"
#include "plat.h"
#include "sound.h"

#define TRACK ((uint8_t *)TRACK_ADDR)

uint8_t track_theme;
char track_name[13];
uint8_t things[MAX_THINGS][4];
uint8_t thing_n;
uint8_t race_livery;            /* whose car ours is: the seat */

/* The circuit's bytes, as they come: a head of 20, then its runs (slices,
 * bend, rise), then its things (slice, kind and side, which words), then
 * the signs' words, which this machine does not show. A slice here is one
 * byte: the bend + 7 in its low four bits, and its top bit set if
 * something stands beside it that a car can hit. */
static uint8_t head[20], grp[4], gn, runs, nthings, stage, bad;
static uint16_t at;

void track_begin(void)
{
    stage = gn = bad = 0;
    at = 0;
    thing_n = 0;
    track_name[0] = 0;
}

static void run(void)
{
    uint8_t k, v = (uint8_t)(grp[1] + 7);       /* (no rises on this machine: look/nes.go) */
    for (k = grp[0]; k; --k) {
        if (at >= road_slices) {
            bad = 1;
            return;
        }
        TRACK[at++] = v;
    }
}

void __fastcall__ track_feed(const uint8_t *p, uint8_t n)
{
    uint8_t c;
    for (; n; --n) {
        c = *p++;
        switch (stage) {
        case 0:
            head[gn++] = c;
            if (gn == 20) {
                gn = 0;
                road_slices = head[2] | (uint16_t)head[3] << 8;
                if (head[0] != 1 || road_slices > TRACK_MAX || road_slices < 2 * VIEW_AHEAD)
                    bad = 1;
                track_theme = head[1];
                memcpy(track_name, head + 8, 12);
                track_name[12] = 0;
                runs = head[4];
                nthings = head[5];
                stage = runs ? 1 : nthings ? 2 : 3;
            }
            break;
        case 1:
            grp[gn++] = c;
            if (gn == 3) {
                gn = 0;
                if (!bad)
                    run();
                if (!--runs)
                    stage = nthings ? 2 : 3;
            }
            break;
        case 2:
            grp[gn++] = c;
            if (gn == 4) {
                gn = 0;
                memcpy(things[thing_n++], grp, 4);
                if (!--nthings)
                    stage = 3;
            }
            break;
        }
    }
}

uint8_t track_end(void)
{
    if (bad || stage != 3 || at != road_slices)
        return 0;
    for (gn = 12; gn && track_name[gn - 1] == ' '; --gn)
        track_name[gn - 1] = 0;
    for (gn = 0; gn < thing_n; ++gn)            /* what can be hit: beside the road, and no grandstand */
        if ((things[gn][2] & 0x30) && (things[gn][2] & 7) != 3)
            TRACK[things[gn][0] | (uint16_t)things[gn][1] << 8] |= 0x80;
    memcpy(TRACK + at, TRACK, VIEW_AHEAD);      /* (a row never looks round the table's end) */
    return 1;
}

/* ---- the picture ---- */
uint16_t road_slices;
uint8_t race_ctl, race_steps, race_touched, race_hold, run_every;
uint8_t o_n;
uint8_t o_seat[MAX_CARS], o_flags[MAX_CARS];
uint8_t o_slice_lo[MAX_CARS], o_slice_hi[MAX_CARS];
uint8_t o_frac_lo[MAX_CARS], o_frac_hi[MAX_CARS];
uint8_t o_speed_lo[MAX_CARS], o_speed_hi[MAX_CARS];
int8_t o_lat[MAX_CARS], o_wheel[MAX_CARS];

void race_init(void)
{
}

/* The race's screen: the chip's memory as a race has it, then a first
 * frame made whole with the display off (its rows' sums here: the loop
 * that does them is not running yet), and the display on. */
void race_enter(void)
{
    disp_off();
    disp_race();
    road_reset();
    cuts_reset();
    road_pre();
    road_rows();
    road_sums();
    disp_first();
    spr_reset();
    spr_look(set_place);
    road_cuts();
    spr_place();
    disp_pub();
    while (disp_busy())
        ;
    disp_on();
}

void race_leave(void)
{
    disp_off();
}

/* A frame. */
uint8_t race_run(void)
{
    uint8_t n;
    while (disp_busy())
        ;
    n = plat_ticks();
    race_steps = 0;
    if (!race_hold && (race_ctl & RACE_GO))
        for (; n; --n) {
            car_step();
            ++race_steps;
        }
    road_pre();
    road_rows();
    disp_go();
    if (set_place != 0xFF) {
        road_cuts();
        spr_place();
        disp_pub();
    }
    spr_look(set_sum);
    return 0;
}

void snd_init(void)
{
}

void snd_race(uint8_t on)
{
    (void)on;
}

void snd_cue(uint8_t cue)
{
    (void)cue;
}

void calib(void)
{
}
