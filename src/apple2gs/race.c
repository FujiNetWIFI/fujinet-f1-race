/*
 * race.c -- the race's screen on the Apple IIgs: the circuit unpacked a byte
 * a slice for the engine (engine.s) and car.s, and the words over the
 * picture. (The Atari's race.c is the same against another display.)
 */
#include <string.h>
#include "race.h"
#include "atari.h"
#ifdef APPLE2GS
#include "gs.h"
#define HUD_NEW()
#else                           /* (the other Apple IIs: src/apple2) */
#include "a2.h"
#include "sound.h"
#endif
#include "plat.h"

#define TRACK ((uint8_t *)TRACK_ADDR)

uint8_t track_theme;
uint16_t road_slices;
char track_name[13];
uint8_t things[MAX_THINGS][4];
uint8_t thing_n;
uint8_t race_livery;            /* whose car ours is: the seat */

/* The circuit's bytes, as they come: a head of 20, then its runs (slices,
 * bend, rise), then its things (slice, kind and side, which words), then
 * the signs' words, which are this machine's own (it has pictures of three signs). A
 * slice here is one byte: the bend + 7 in its low four bits, and its top bit set if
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
    uint8_t k, v = (uint8_t)(grp[1] + 7);       /* (no rises on this machine: look/iigs.go) */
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
                while (grp[3] >= 3)             /* (the engine has three signs: look/iigs.go) */
                    grp[3] -= 3;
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
#ifdef APPLE2GS
    gs_call(GS_REDO);
#else
    eng_reset();
#endif
    return 1;
}

UI_CODE
void race_init(void)
{
    run_init();
}

/* ---- the words over the picture: two rows of forty cells, on the sky ----
 *    LAP 1/5      TIME 0'00"00       5TH/8
 *    245 KM/H        [revs]         GEAR 1
 * They are kept in HUDROW, a glyph a cell, and the engine writes what has
 * changed in the blank. The middle of the second row is the revs', the
 * lamps' or a word's (revs_on, run.s).
 */
extern uint8_t revs_on;
#define MID 12                  /* the middle: its first cell, and how many */
#define MIDS 16

UI_CODE_END
static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = HUDROW + (row ? 40 : 0) + col;
    while (*s)
        *d++ = (uint8_t)*s++ - 32;
}

UI_CODE
void hud_enter(void)
{
    memset(HUDROW, 0, 80);
#ifdef APPLE2GS
    HUDROW[14] = G_YEL + 12;            /* TIME 0'00"00 */
    HUDROW[15] = G_YEL + 13;
    HUDROW[16] = G_YEL + 14;
    HUDROW[17] = G_YEL + 15;
    memset(HUDROW + 19, G_YEL, 7);
    HUDROW[20] = G_YEL + 10;
    HUDROW[23] = G_YEL + 11;
#else
    words(0, 14, "TIME 0'00\"00");
#endif
    words(1, 3, "0 KM/H");
    words(1, 33, "GEAR 1");
    revs_on = 1;
    HUD_NEW();
}

UI_CODE_END
void __fastcall__ hud_lap(uint8_t lap, uint8_t of)
{
    uint8_t *d = HUDROW + 1;
    HUD_NEW();
    if (!of) {
        words(0, 1, "QUALIFYING");
        return;
    }
    words(0, 1, "LAP       ");
    d += 4;
    if (lap >= 10)
        *d++ = 16 + lap / 10;
    *d++ = 16 + lap % 10;
    *d++ = '/' - 32;
    if (of >= 10)
        *d++ = 16 + of / 10;
    *d = 16 + of % 10;
}

void __fastcall__ hud_place(uint8_t place, uint8_t of)
{
    static const char suffix[] = "STNDRDTH";
    uint8_t *d = HUDROW + 34, k;
    HUD_NEW();
    if (!place) {
        memset(d, 0, 5);
        return;
    }
    k = place > 3 ? 6 : (place - 1) * 2;
    d[0] = 16 + place;
    d[1] = suffix[k] - 32;
    d[2] = suffix[k + 1] - 32;
    d[3] = '/' - 32;
    d[4] = 16 + of;
}

/* The start's lamps: 0 to 5 of them red, 6 all green, 7 none (the revs). */
void __fastcall__ hud_lamps(uint8_t lit)
{
    uint8_t n;
    if (lit == 7) {
        if (HUDROW[40 + 17] >= G_DARK && HUDROW[40 + 17] <= G_GREEN)
            hud_say(0);
        return;
    }
    revs_on = 0;
    HUD_NEW();
    memset(HUDROW + 40 + MID, 0, MIDS);
    for (n = 0; n < 5; ++n)
        HUDROW[40 + 17 + n] = lit == 6 ? G_GREEN : n < lit ? G_RED : G_DARK;
}

void __fastcall__ hud_say(const char *s)
{
    HUD_NEW();
    memset(HUDROW + 40 + MID, 0, MIDS);
    revs_on = !s;
    if (s)
        words(1, MID + (MIDS - strlen(s)) / 2, s);
}

#ifdef APPLE2GS
void race_enter(void)
{
    gs_call(GS_DARK);
    gp_own = race_livery & 7;
    gs_call(GS_PAINT_OWN);
    frame_tick();
    gp_n = track_theme;
    gs_call(GS_RACE_ON);
    frame_tick();
    gs_call(GS_REDO);
    gs_shows = 2;
    run_pose();                         /* a first picture, and only then its colours */
    gs_call(GS_DRAW);
    gp_n = track_theme;
    gs_call(GS_LIT);
    gs_on();
}

void race_leave(void)
{
    gs_call(GS_DARK);
}
#else
void race_enter(void)
{
    eng_seat = race_livery & 7;
    eng_theme = track_theme;
    eng_enter();                        /* (the screens' code is gone from here: start.s) */
    run_pose();
    eng_draw();
    run_pose();
}

void race_leave(void)
{
    text_on();
    ui_back();
}
#endif
