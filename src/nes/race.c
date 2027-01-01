/*
 * race.c -- the race's screen on the NES: the circuit unpacked a byte a
 * slice for road.s and car.s, the colours. (The Atari's race.c is the same
 * against another display.)
 */
#include <string.h>
#include "race.h"
#include "nes.h"
#include "plat.h"

void road_reset(void);          /* road.s */
void road_pre(void);
void road_rows(void);
void road_sums(void);
void run_init(void);            /* run.s */
void run_pose(void);
void spr_reset(void);           /* sprites.s */
void spr_frame(void);
void spr_look(void);
extern const uint8_t tcolours[], tlivery[], thud[];     /* gen/nes/tables.s */

#define TRACK ((uint8_t *)TRACK_ADDR)
#define THEME_LEN 19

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

/* The colours: the background's four palettes are the theme's; the
 * sprites' are the player's car (its livery, black, white), two for the
 * other cars (race_cars), and the things beside the road's. */
void __fastcall__ road_theme(uint8_t n)
{
    const uint8_t *t = tcolours + (uint16_t)n * THEME_LEN;
    memcpy(pal, t, 16);
    pal[16] = pal[20] = pal[24] = pal[28] = pal[0];
    pal[17] = tlivery[race_livery & 7];
    pal[18] = pal[22] = pal[26] = pal[30] = t[17];
    pal[19] = pal[31] = t[18];
    pal[29] = t[16];
    pal_new = 1;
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
}

/* ---- the words over the picture: two rows of 32 tiles, on the sky ----
 *    LAP 1/5     TIME 0'00"00   5TH/8
 *    245 KM/H     *****         GEAR 1
 * They are kept in hud[] and written to the name table in the vertical
 * blank (crt0.s: all 64 when hud_new is HUD_ALL; the clock's digits, the
 * speed's or the gear's alone when run.s has marked them). A letter's
 * tile is its code and 32.
 */
static uint8_t lit_n = 7;       /* the lamps: 0 to 5 red, 6 out, 7 none (a word there, or nothing) */

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = hud + row * 32 + col;
    uint8_t c;
    while ((c = (uint8_t)*s++) != 0)
        *d++ = TILE(c);
    hud_new = HUD_ALL;
}

void hud_enter(void)
{
    memset(hud, TILE(' '), 64);
    words(0, 12, "TIME 0'00\"00");
    words(1, 3, "0 KM/H");
    words(1, 25, "GEAR 1");
    lit_n = 7;
}

void __fastcall__ hud_lap(uint8_t lap, uint8_t of)
{
    uint8_t *d = hud + 1;
    if (!of) {
        words(0, 1, "QUALIFYING");
        return;
    }
    words(0, 1, "LAP       ");
    d += 4;
    if (lap >= 10)
        *d++ = TILE('0') + lap / 10;
    *d++ = TILE('0') + lap % 10;
    *d++ = TILE('/');
    if (of >= 10)
        *d++ = TILE('0') + of / 10;
    *d = TILE('0') + of % 10;
}

void __fastcall__ hud_place(uint8_t place, uint8_t of)
{
    static const char suffix[] = "STNDRDTH";
    uint8_t *d = hud + 26, k;
    hud_new = HUD_ALL;
    if (!place) {
        memset(d, TILE(' '), 5);
        return;
    }
    k = place > 3 ? 6 : (place - 1) * 2;
    d[0] = TILE('0') + place;
    d[1] = TILE(suffix[k]);
    d[2] = TILE(suffix[k + 1]);
    d[3] = TILE('/');
    d[4] = TILE('0') + of;
}

/* The start's lamps: five in the middle of the second row, the lit ones
 * red, the rest the road's grey. They go out: there is no green. */
void __fastcall__ hud_lamps(uint8_t lit)
{
    if (lit == lit_n)
        return;
    memset(hud + 32 + 10, TILE(' '), 14);
    if (lit < 6) {
        memset(hud + 32 + 14, thud[1], 5);
        memset(hud + 32 + 14, thud[0], lit);
    }
    lit_n = lit;
    hud_new = HUD_ALL;
}

void __fastcall__ hud_say(const char *s)
{
    uint8_t n;
    lit_n = 7;
    memset(hud + 32 + 10, TILE(' '), 14);
    hud_new = HUD_ALL;
    if (s) {
        n = strlen(s);
        words(1, 10 + (14 - n) / 2, s);
    }
}

void race_enter(void)
{
    disp_mode = 0;
    disp_wait();                /* (the blank turns the display off) */
    disp_reset();
    disp_race();                /* (the screens of words had name table B and the tiles) */
    road_theme(track_theme);    /* the race's colours (the player's car: by race_livery) */
    spr_reset();
    run_pose();
    road_reset();
    road_pre();                 /* a first picture: the sums the timed loop does are done here */
    road_rows();
    road_sums();
    disp_first();
    spr_look();                 /* what is in sight, and then its sprites */
    spr_frame();
    disp_mode = 2;
}

void race_leave(void)
{
    disp_mode = 0;
    disp_wait();
}
