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

static const uint8_t th_tab[8] = {0, 4, 8, 0xFF, 12, 0xFF, 0xFF, 0xFF};

uint8_t track_end(void)
{
    if (bad || stage != 3 || at != road_slices)
        return 0;
    for (gn = 12; gn && track_name[gn - 1] == ' '; --gn)
        track_name[gn - 1] = 0;
    for (gn = 0; gn < thing_n; ++gn) {
        uint8_t c = things[gn][2], t = 0xFF;

        if (c & 0x30) {
            if ((c & 7) != 3)                   /* what can be hit: beside the road, and no grandstand */
                TRACK[things[gn][0] | (uint16_t)things[gn][1] << 8] |= 0x80;
            /* Which of the pictures' tables is its kind's and side's
             * (sprites.asm: two pages each; the sign's, the tree's, the
             * post's, the arrow's, the arrow's that points left; the right
             * side's, then the left's), in its fourth byte: $FF, none. */
            t = th_tab[c & 7];
            if (t != 0xFF) {
                if (t == 12 && (c & 0x40))
                    t = 16;
                if (c & 0x10)
                    t += 2;
            }
        }
        things[gn][3] = t;
    }
    memcpy(TRACK + at, TRACK, 64);      /* (nothing looks far round the table's end) */
    return 1;
}

/* ---- the picture ---- */
uint16_t road_slices;
uint8_t hud[64], hud_new;

void race_init(void)
{
    run_init();
}

/* ---- the words over the picture: two rows of 32 tiles, on a black bar ----
 *    LAP 1/5     TIME 0'00"00   5TH/8
 *    245 KM/H     *****         GEAR 1
 * They are kept in hud[] as letters (1 and 2: a lamp lit, a lamp out) and
 * written to the map in the blank (disp.asm: all 64 when hud_new is
 * HUD_ALL, once, when a race's screen is put up; else the parts that are
 * marked: all 64 are thirty lines of a frame).
 */
static uint8_t lit_n = 7;       /* the lamps: 0 to 5 red, 6 out, 7 none (a word there, or nothing) */

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = hud + row * 32 + col;
    uint8_t c;
    while ((c = (uint8_t)*s++) != 0)
        *d++ = c;
}

void hud_enter(void)
{
    memset(hud, ' ', 64);
    words(0, 12, "TIME 0'00\"00");
    words(1, 3, "0 KM/H");
    words(1, 25, "GEAR 1");
    lit_n = 7;
    hud_new = HUD_ALL;
}

void hud_lap(uint8_t lap, uint8_t of)
{
    uint8_t *d = hud + 1;
    hud_new |= HUD_LAP;
    if (!of) {
        words(0, 1, "QUALIFYING");
        return;
    }
    words(0, 1, "LAP       ");
    d += 4;
    if (lap >= 10)
        *d++ = '0' + lap / 10;
    *d++ = '0' + lap % 10;
    *d++ = '/';
    if (of >= 10)
        *d++ = '0' + of / 10;
    *d = '0' + of % 10;
}

void hud_place(uint8_t place, uint8_t of)
{
    static const char suffix[] = "STNDRDTH";
    uint8_t *d = hud + 26, k;
    hud_new |= HUD_PLACE;
    if (!place) {
        memset(d, ' ', 5);
        return;
    }
    k = place > 3 ? 6 : (place - 1) * 2;
    d[0] = '0' + place;
    d[1] = suffix[k];
    d[2] = suffix[k + 1];
    d[3] = '/';
    d[4] = '0' + of;
}

/* The start's lamps: five in the middle of the second row, the lit ones
 * red, the rest grey. They go out: there is no green. */
void hud_lamps(uint8_t lit)
{
    if (lit == lit_n)
        return;
    memset(hud + 32 + 10, ' ', 14);
    if (lit < 6) {
        memset(hud + 32 + 14, 2, 5);
        memset(hud + 32 + 14, 1, lit);
    }
    lit_n = lit;
    hud_new |= HUD_MID;
}

void hud_say(const char *s)
{
    uint8_t n;
    lit_n = 7;
    memset(hud + 32 + 10, ' ', 14);
    hud_new |= HUD_MID;
    if (s) {
        n = strlen(s);
        words(1, 10 + (14 - n) / 2, s);
    }
}

/* The race's screen: the chip's memory as a race has it, then a first
 * frame made whole with the display off (its rows' sums here: the loop
 * that does them is not running yet), and the display on. */
void race_enter(void)
{
    disp_off();
    scr_loaded = 0;             /* (the chip's memory is the race's now) */
    disp_race();
    run_pose();
    road_reset();
    cuts_reset();
    ev_init();
    slot2_rom(BANK_SPR);
    spr_reset();
    slot2_ram();
    road_pre();
    road_w();
    road_ev(set_made);
    road_sums();
    disp_first();
    slot2_rom(BANK_SPR);
    spr_look(set_place);
    spr_place();
    road_cuts();
    slot2_ram();
    disp_pub();
    while (disp_busy())
        ;
    disp_on();
}

void race_leave(void)
{
    disp_off();
    disp_text();
}

void calib(void)
{
}
