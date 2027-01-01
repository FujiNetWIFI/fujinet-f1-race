/*
 * race.c -- the race's screen on the 7800: the circuit unpacked a byte a
 * slice for road.s and car.s, the words over the picture and their
 * lists. (The Atari's race.c is the same against another display.)
 */
#include <string.h>
#include "race.h"
#include "atari.h"
#include "plat.h"
#include "input.h"
#include "scr.h"

/* road.s */
void road_init(void);
void road_pre(void);
void road_rows(void);
void __fastcall__ road_theme(uint8_t n);
void road_reset(void);
void road_static(void);
void run_init(void);            /* run.s */
void run_pose(void);
void spr_init(void);            /* sprites.s */
void spr_reset(void);
void __fastcall__ spr_frame(uint8_t pose);
void spr_show(void);            /* show.s */
extern const uint8_t thud[];    /* gen/atari7800/tables.s: the words' colours, then black, a lit lamp's red, its green */

#define TRACK ((uint8_t *)TRACK_ADDR)
#define HUDROW ((uint8_t *)HUD_ADDR)
#define HUDDL ((uint8_t *)HUDDL_ADDR)

uint8_t track_theme;
char track_name[13];

#pragma bss-name (push, "HIGH2")
uint8_t things[MAX_THINGS][4];
#pragma bss-name (pop)
uint8_t thing_n;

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
    uint8_t k, v = (uint8_t)(grp[1] + 7);       /* (no rises on this machine: look/a78.go) */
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
    road_theme(track_theme);
    road_reset();
    return 1;
}

void race_init(void)
{
    run_init();
    spr_init();
}

uint8_t race_livery;            /* whose car ours is: the seat */

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = HUDROW + row * 40 + col;
    uint8_t c;
    while ((c = (uint8_t)*s++) != 0)
        *d++ = c;
}

/* ---- the words over the picture: two rows of forty ----
 *    LAP 1/5      TIME 0'00"00       5TH/8
 *    245 KM/H        *****          GEAR 1
 * Each row is a few objects of letters, so that the time can be yellow
 * and the lamps their own colours, and so that MARIA reads only the
 * letters that are there (forty a row would be a thousand cycles of the
 * frame): an object is five bytes (where its
 * letters are, that they are letters, its palette and how many, where it
 * is across, four pixels a letter), and a list ends with a byte of 0 in
 * the place of a header's second.
 */
#define DIGIT '0'
#define LAMP  0x60              /* the letters' block */
#define WHITE 0x80              /* palette 4 */
#define YELLOW 0xA0
#define DARK  0xC0
#define LIT   0xE0

static uint8_t *obj(uint8_t *d, uint8_t row, uint8_t col, uint8_t n, uint8_t pal)
{
    uint16_t a = HUD_ADDR + row * 40 + col;
    if (!n)
        return d;
    d[0] = (uint8_t)a;
    d[1] = 0x60;
    d[2] = a >> 8;
    d[3] = pal | (-n & 31);
    d[4] = col << 2;
    d[6] = 0;                   /* (the list ends after it, until the next is there) */
    return d + 5;
}

static uint8_t lit_n = 7;       /* the lamps: 0 to 5 red, 6 green, 7 none (words there, or nothing) */
static uint8_t said_n;          /* the letters of the word there: from column 12 */

/* the second row's lists: the speed, the lamps or a word, the gear */
static void row2(void)
{
    uint8_t *d = HUDDL + 24, n;
    d[1] = 0;
    d = obj(d, 1, 1, 8, WHITE);
    if (lit_n == 7) {
        d = obj(d, 1, 12, said_n, WHITE);       /* (a word: as long as it is) */
    } else {
        n = lit_n == 6 ? 5 : lit_n;
        d = obj(d, 1, 17, n, LIT);
        d = obj(d, 1, 17 + n, 5 - n, DARK);
    }
    obj(d, 1, 33, 6, WHITE);
}

void hud_enter(void)
{
    uint8_t *d = HUDDL;
    memset(HUDROW, ' ', 80);
    words(0, 14, "TIME 0'00\"00");
    words(1, 3, "0 KM/H");
    words(1, 33, "GEAR 1");
    d[1] = 0;
    d = obj(d, 0, 1, 10, WHITE);
    d = obj(d, 0, 14, 12, YELLOW);
    obj(d, 0, 33, 5, WHITE);
    lit_n = 7;
    said_n = 0;
    row2();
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
    *d++ = '/';
    if (of >= 10)
        *d++ = DIGIT + of / 10;
    *d = DIGIT + of % 10;
}

void __fastcall__ hud_place(uint8_t place, uint8_t of)
{
    static const char suffix[] = "STNDRDTH";
    uint8_t *d = HUDROW + 33, k;
    if (!place) {
        memset(d, ' ', 6);
        return;
    }
    k = place > 3 ? 6 : (place - 1) * 2;
    d[0] = DIGIT + place;
    d[1] = suffix[k];
    d[2] = suffix[k + 1];
    d[3] = '/';
    d[4] = DIGIT + of;
}

/* The start's lamps: five blocks in the middle of the second row, the lit
 * ones in the lamps' palette (red, or all green), the rest dark. */
void __fastcall__ hud_lamps(uint8_t lit)
{
    if (lit == lit_n)
        return;
    if (lit != 7) {
        memset(HUDROW + 40 + 12, ' ', 16);
        memset(HUDROW + 40 + 17, LAMP, 5);
        hudc[3] = thud[lit == 6 ? 5 : 4];
    } else if (lit_n != 7) {
        memset(HUDROW + 40 + 12, ' ', 16);
    }
    lit_n = lit;
    row2();
}

void __fastcall__ hud_say(const char *s)
{
    uint8_t n;
    if (lit_n != 7)
        hud_lamps(7);
    memset(HUDROW + 40 + 12, ' ', 16);
    said_n = 0;
    if (s) {
        n = strlen(s);
        words(1, 12 + (16 - n) / 2, s);
        said_n = 16;
    }
    row2();
}

void race_enter(void)
{
    dsp_mode(0);
    road_static();              /* the race's colours (the cars': by race_livery) */
    spr_reset();
    run_pose();
    road_reset();
    road_pre();                 /* a first picture, in the set that is then shown */
    road_rows();
    spr_frame(1);
    spr_show();
    dsp_mode(2);
}

void race_leave(void)
{
    dsp_mode(0);
}
