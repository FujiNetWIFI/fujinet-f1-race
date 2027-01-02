/*
 * race.c -- the circuit on the PC, unpacked as its bytes come: a byte a
 * slice for the car and the picture (the bend + 7, and the rise + 7 in the
 * high four bits), which way the road points at each, and a bit for each
 * where there is something a car can hit.
 */
#include <string.h>
#include "race.h"
#include "msdos.h"
#include "draw.h"

uint8_t track[TRACK_MAX], hits[TRACK_MAX / 8];
#ifdef DOS_VGA                  /* (the others' eng.c adds them up as it goes) */
uint16_t headings[TRACK_MAX];
#endif
uint8_t track_theme;
uint16_t road_slices;
char track_name[13];
uint8_t things[MAX_THINGS][4];
uint8_t thing_n;

/* A head of 20, then its runs (slices, bend, rise), then its things (slice,
 * kind and side, which words), then the signs' words, which are this
 * machine's own (it has pictures of three signs). */
static uint8_t head[20], grp[4], gn, runs, nthings, stage, bad;
static uint16_t at, heading;

void track_begin(void)
{
    stage = gn = bad = 0;
    at = heading = 0;
    thing_n = 0;
    track_name[0] = 0;
    memset(hits, 0, sizeof hits);
}

static void run(void)
{
    uint8_t k, v = (uint8_t)(grp[1] + 7) | (uint8_t)((grp[2] + 7) << 4);
    int16_t turn = (int16_t)(int8_t)grp[1] * 256;
    for (k = grp[0]; k; --k) {
        if (at >= road_slices) {
            bad = 1;
            return;
        }
#ifdef DOS_VGA
        headings[at] = heading;
#endif
        heading += turn;
        track[at++] = v;
    }
}

void track_feed(const uint8_t *p, uint8_t n)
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
                track_theme = head[1] < 3 ? head[1] : 0;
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
    uint8_t n, c, k;
    uint16_t s;
    if (bad || stage != 3 || at != road_slices)
        return 0;
    for (n = 12; n && track_name[n - 1] == ' '; --n)
        track_name[n - 1] = 0;
    for (n = 0; n < thing_n; ++n) {
        c = things[n][2];
        s = things[n][0] | (uint16_t)things[n][1] << 8;
        if ((c & 0x30) && (c & 7) != 3 && s < TRACK_MAX)        /* (a grandstand is too far out to hit) */
            hits[s >> 3] |= 1 << (s & 7);
        /* which of the pictures it is, in place of its words' number */
        k = things[n][3];
        things[n][3] = race_kind(c, k == 255 ? 0 : k % 3);
    }
    return 1;
}

void race_init(void)
{
    run_init();
}
