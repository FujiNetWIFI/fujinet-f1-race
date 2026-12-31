/*
 * race.c -- the race's screen on the Atari: the circuit unpacked a byte a
 * slice for road.s and car.s, the stick, the words over the picture.
 */
#include <string.h>
#include "race.h"
#include "atari.h"
#include "plat.h"
#include "input.h"
#include "scr.h"

/* road.s */
void road_init(void);
void road_sync(void);
void road_draw(void);
#ifdef __ATARI5200__
void road_pre(void);            /* (road.s: there it is in another bank than road_draw, which does not call it) */
#else
#define road_pre()
#endif
void __fastcall__ road_theme(uint8_t n);
void road_reset(void);
void run_init(void);            /* run.s */
void run_pose(void);
#ifdef __ATARI5200__
void back_copy(void);           /* src/atari5200/blobs.s */
#endif
void spr_init(void);            /* sprites.s */
void spr_reset(void);
extern uint8_t road_shift;
uint8_t race_ticks(void);       /* dsp.s */
/* sprites.s */
void __fastcall__ own_put(uint8_t pose);
void __fastcall__ own_colour(uint8_t livery);
/* dsp.s */
void os_off(void);
void os_on(void);
extern uint8_t dsp_dma, dsp_mode;
extern uint8_t pm_x[8], pm_col[4], pm_size[4], pm_sizem;

#define CHBAS  (*(volatile uint8_t *)0x02F4)
#define SKSTAT (*(volatile uint8_t *)0xD20F)
#define KBCODE (*(volatile uint8_t *)0xD209)
void dsp_vwait(void);
#define TRACK ((uint8_t *)TRACK_ADDR)
#define HUDROW ((uint8_t *)HUD_ADDR)

uint8_t track_theme;
char track_name[13];

#pragma bss-name (push, "HIGH2")
uint8_t things[MAX_THINGS][4];
#pragma bss-name (pop)
uint8_t thing_n;

/* The circuit's bytes, as they come: a head of 20, then its runs (slices,
 * bend, rise), then its things (slice, kind and side, which words), then
 * the signs' words, which this machine has no letters small enough for.
 * A slice here is one byte: the bend + 7 in its low four bits, and its
 * top bit set if something stands beside it that a car can hit. */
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
    uint8_t k, v = (uint8_t)(grp[1] + 7);       /* (no rises on this machine: look/atari.go) */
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
                grp[3] = grp[3] == 255 ? 0 : grp[3] % 3;       /* (a sign's face: one of three, by its words) */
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
    road_theme(track_theme);
    road_reset();
    return 1;
}

#ifdef ATARI48                  /* (start-up, or the lobby's: in the overlay) */
#pragma code-name (push, "OVLCODE")
#pragma rodata-name (push, "OVLRODATA")
#endif
void race_init(void)
{
    /* the race's letters: the OS's, which will be out with its ROM */
#if !defined(ATARI48) && !defined(__ATARI5200__)
    memcpy((void *)FONT_ADDR, (void *)((uint16_t)CHBAS << 8), 0x200);    /* (its first sixty-four) */
#endif
#ifdef __ATARI5200__
    back_copy();                /* the sky's picture, to RAM (f1-a52.cfg) */
    auto_gas = 1;
#endif
    road_init();
    run_init();
    os_off();                   /* (the rows' distances are under the ROM) */
    spr_init();
    os_on();
}

#ifdef ATARI48
#pragma rodata-name (pop)
#pragma code-name (pop)
#endif
uint8_t race_livery;            /* whose car ours is: the seat */

#ifdef RIG_AUTO
/* (a rig's build: hands for the car, when race_auto is poked. run.s calls
 * this after its own reading of the stick.) */
uint8_t race_auto;
static const uint16_t auto_up[3] = { 3400, 6200, 9200 };
static const uint16_t auto_most[8] = { 12136, 11500, 10000, 8600, 7400, 6400, 5600, 5000 };

void rig_stick(void)
{
    int8_t lat = car_lat >> 8, bend = (int8_t)(TRACK[car_slice + 3] & 15) - 7, here = (int8_t)(TRACK[car_slice] & 15) - 7;
    uint8_t hard = bend < 0 ? -bend : bend, f;
    if (race_ctl & RACE_HOME)
        return;
    lat += here * 2;                    /* (hold to the inside of a bend) */
    in_steer = lat > 4 ? -STEER_MAX : lat < -4 ? STEER_MAX : lat > 0 ? -10 : lat < 0 ? 10 : 0;
    f = car_speed > auto_most[hard] ? DO_BRAKE : DO_GAS;
    if (car_gear < 3 && car_speed > auto_up[car_gear])
        f |= DO_UP;
    else if (car_gear && car_speed < auto_up[car_gear - 1] - 600)
        f |= DO_DOWN;
    in_flags = f;
}
#endif

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = HUDROW + row * 40 + col;
    uint8_t c;
    while ((c = (uint8_t)*s++) != 0)
        *d++ = c < 96 ? c - 32 : c;
}

/* ---- the words over the picture: two rows of forty ----
 *    LAP 1/5      TIME 0'00"00       5TH/8
 *    245 KM/H        *****          GEAR 1
 */
#define DIGIT 0x10              /* '0' on the screen */

void hud_enter(void)
{
    memset(HUDROW, 0, 80);
    words(0, 14, "TIME 0'00\"00");
    words(1, 3, "0 KM/H");
    words(1, 33, "GEAR 1");
}

void __fastcall__ hud_lap(uint8_t lap, uint8_t of)
{
    uint8_t *d = HUDROW + 1;
    if (!of) {
        words(0, 1, "QUALIFYING");
        return;
    }
    words(0, 1, "LAP       ");
    d += 4;
    if (lap >= 10)
        *d++ = DIGIT + lap / 10;
    *d++ = DIGIT + lap % 10;
    *d++ = '/' - 32;
    if (of >= 10)
        *d++ = DIGIT + of / 10;
    *d = DIGIT + of % 10;
}

void __fastcall__ hud_place(uint8_t place, uint8_t of)
{
    static const char suffix[] = "STNDRDTH";
    uint8_t *d = HUDROW + 33, k;
    if (!place) {
        memset(d, 0, 6);
        return;
    }
    k = place > 3 ? 6 : (place - 1) * 2;
    d[0] = DIGIT + place;
    d[1] = suffix[k] - 32;
    d[2] = suffix[k + 1] - 32;
    d[3] = '/' - 32;
    d[4] = DIGIT + of;
}

static uint8_t said;

/* The start's lamps: five of them over the second row of words, each its
 * own player (the fifth the four missiles side by side), so each has its
 * own colour: dark, red, and all green (dsp.s gives the chip their places
 * while lamp_on is set, and the road's things theirs a line lower). */
#define LAMP_AT  (32 + 8)       /* the players' line of the second row of words */
#define LAMP_RED   0x46
#define LAMP_DARK  0x04
#define LAMP_GREEN 0xC8
extern uint8_t lamp_on, lamp_col[5];
uint8_t __fastcall__ palhue(uint8_t colour);    /* dsp.s */
static const uint8_t lamp[8] = { 0x3C, 0x7E, 0xFF, 0xFF, 0xFF, 0xFF, 0x7E, 0x3C };

static void lamp_lines(uint8_t on)
{
    uint8_t n, k;
    for (n = 0; n < 8; ++n) {
        k = on ? lamp[n] : 0;
        *(uint8_t *)(PMG_ADDR + 0x300 + LAMP_AT + n) = k;
        *(uint8_t *)(PMG_ADDR + 0x400 + LAMP_AT + n) = k;
        *(uint8_t *)(PMG_ADDR + 0x500 + LAMP_AT + n) = k;
        *(uint8_t *)(PMG_ADDR + 0x600 + LAMP_AT + n) = k;
        *(uint8_t *)(PMG_ADDR + 0x700 + LAMP_AT + n) = k;
    }
}

void __fastcall__ hud_lamps(uint8_t lit)
{
    uint8_t n;
    if (lit == 7) {
        if (lamp_on) {
            lamp_lines(0);
            lamp_on = 0;
        }
        return;
    }
    for (n = 0; n < 5; ++n)
        lamp_col[n] = palhue(lit == 6 ? LAMP_GREEN : n < lit ? LAMP_RED : LAMP_DARK);
    if (!lamp_on) {
        lamp_on = 1;
        dsp_vwait();            /* (the chip has their places before their lines are there) */
        lamp_lines(1);
    }
}

void __fastcall__ hud_say(const char *s)
{
    uint8_t n;
    memset(HUDROW + 40 + 12, 0, 16);
    said = s != 0;
    if (said) {
        n = strlen(s);
        words(1, 12 + (16 - n) / 2, s);
    }
}

void race_enter(void)
{
    dsp_dma = 0;
    dsp_vwait();
    memset((void *)(PMG_ADDR + 0x300), 0, 0x500);   /* missiles, players */
    os_off();                   /* (the car's picture and the road's tables are under the ROM) */
    memset(pm_x, 0, 8);
    pm_sizem = 0;
    lamp_on = 0;
    spr_reset();
    own_colour(race_livery);
    own_put(1);
    run_pose();
    road_reset();
    road_pre();
    road_draw();                /* (the screen is off: no beam to wait for) */
    dsp_mode = 1;
    dsp_dma = 0x3E;             /* the picture, players and missiles a line at a time */
}

void race_leave(void)
{
    dsp_dma = 0;
    dsp_vwait();
    dsp_mode = 0;
    os_on();
}
