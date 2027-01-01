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
extern const uint8_t tcolours[], tlivery[];     /* gen/nes/tables.s */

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
