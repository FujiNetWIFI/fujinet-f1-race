/*
 * draw.c -- the race's screen in F1VGA.EXE: the eye given to the engine
 * (eng.c), its palette's changes in the retrace, and the words over the
 * sky.
 *
 * The words are two rows of 40 cells, nine lines each, on the sky's own
 * shades with a dark letter behind each: a cell is drawn when what it holds
 * changes. The middle of the second row is the revs', the lamps' or a
 * word's.
 */
#include <string.h>
#include <conio.h>
#include <i86.h>
#include "race.h"
#include "draw.h"
#include "msdos.h"
#include "sound.h"
#include "cartab.h"
#include "vga.h"
#include "eng.h"

static uint8_t hud[2][40], hud_is[2][40], hud_new;
#define MID  12                 /* the middle: its first cell, and how many */
#define MIDS 16
static uint8_t lit_n, revs_on, revs_is, gear_is, sec_is;
static uint16_t kmh_is;
uint8_t race_on;                /* the race is on the screen (the rigs ask) */
static uint8_t tyre;            /* steps, for which way the tyres show */

uint8_t race_kind(uint8_t code, uint8_t words)
{
    switch (code & 7) {
    case 0: return K_SIGN + words;
    case 1: return K_TREE;
    case 2: return K_POST;
    case 3: return K_STAND;
    case 4: return code & 0x40 ? K_ARROWL : K_ARROW;
    case 5: return K_GANTRY;
    }
    return 0xFF;
}

/* ---- the words ---- */
/* a cell: its letter's lines in the ink, the letter's and its left
 * neighbour's shadow a line down and a column right, the sky between */
void hud_cell(uint16_t off, const uint8_t *glyph, const uint8_t *left, const uint8_t *shade, uint16_t ink);
#pragma aux hud_cell "*_" parm [di] [si] [bx] [dx] [ax] modify [ax bx cx dx si di es]

static void cell(uint8_t row, uint8_t col)
{
    uint8_t c = hud[row][col];
    uint8_t y = row ? 10 : 1;
    hud_cell((uint16_t)y * 320 + (uint16_t)col * 8, font8 + (uint16_t)(c - 32) * 8,
             font8 + (uint16_t)((col ? hud[row][col - 1] : ' ') - 32) * 8, v_shade + y,
             !row && col >= 14 && col < 26 ? INK_YELLOW : INK_BRIGHT);
    hud_is[row][col] = c;
}

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = hud[row] + col;
    while (*s)
        *d++ = (uint8_t)*s++;
}

static void box(uint16_t x, uint8_t y, uint8_t w, uint8_t h, uint8_t c)
{
    uint8_t __far *p = MK_FP(0xA000, (uint16_t)y * 320 + x);
    for (; h; --h, p += 320)
        _fmemset(p, c, w);
}

/* the middle as it is to be: nothing of what it was is kept */
static void middle(void)
{
    uint8_t y, n, c;
    for (y = 10; y < 19; ++y)
        box(MID * 8, y, MIDS * 8, 1, v_shade[y]);
    memset(hud_is[1] + MID, ' ', MIDS);
    if (lit_n < 7)
        for (n = 0; n < 5; ++n) {
            c = lit_n == 6 ? INK_GREEN : n < lit_n ? INK_LIGHT : INK_DIM;
            box(140 + n * 8, 10, 6, 8, c);
        }
    else if (revs_on) {
        for (n = 0; n < 12; ++n)
            box(136 + n * 4, 11, 3, 6, INK_DIM);
        revs_is = 0;
    }
}

static void revs(void)
{
    const uint16_t *at = car_revs + 12 * car_gear;
    uint8_t n = 0;
    if (car_speed)
        for (n = 1; n < 12 && car_speed > *at; ++at)
            ++n;
    for (; revs_is < n; ++revs_is)
        box(136 + revs_is * 4, 11, 3, 6, revs_is < 10 ? INK_BRIGHT : INK_LIGHT);
    while (revs_is > n) {
        --revs_is;
        box(136 + revs_is * 4, 11, 3, 6, INK_DIM);
    }
}

static void two(uint8_t *d, uint8_t n)
{
    uint8_t t = '0';
    for (; n >= 10; n -= 10)
        ++t;
    d[0] = t;
    d[1] = '0' + n;
}

static void hud_draw(void)
{
    uint8_t row, col, *w, *s;
    uint16_t k;
    k = (uint16_t)((uint32_t)car_speed * KMH_MUL >> 16);
    if (k != kmh_is) {
        kmh_is = k;
        w = hud[1] + 1;
        row = '0';
        for (; k >= 100; k -= 100)
            ++row;
        two(w + 1, (uint8_t)k);
        w[0] = row;
        if (row == '0') {
            w[0] = ' ';
            if (w[1] == '0')
                w[1] = ' ';
        }
    }
    if (car_gear != gear_is)
        hud[1][38] = '1' + (gear_is = car_gear);
    w = hud[0] + 19;
    if (clk_sec != sec_is) {
        sec_is = clk_sec;
        two(w + 2, clk_sec);
        if (clk_min >= 10) {
            two(w - 1, clk_min);
            w[-1] = hud[0][18];
        } else
            w[0] = '0' + clk_min;
    }
    two(w + 5, (uint8_t)((clk_60 * 5 + 2) / 3));
    if (hud_new) {
        hud_new = 0;
        middle();
    }
    for (row = 0; row < 2; ++row) {
        w = hud[row];
        s = hud_is[row];
        for (col = 0; col < 40; ++col)
            if (w[col] != s[col])
                cell(row, col);
    }
    if (lit_n == 7 && revs_on)
        revs();
}

void hud_enter(void)
{
    memset(hud, ' ', sizeof hud);
    words(0, 14, "TIME 0'00\"00");
    words(1, 3, "0 KM/H");
    words(1, 33, "GEAR 1");
    lit_n = 7;
    revs_on = 1;
    hud_new = 1;
    kmh_is = 0xFFFF;
    gear_is = sec_is = 0xFF;
}

void hud_lap(uint8_t lap, uint8_t of)
{
    uint8_t *d = hud[0] + 1;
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
    uint8_t *d = hud[0] + 34, k;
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

/* The start's lamps: 0 to 5 of them red, 6 all green, 7 none (the revs). */
void hud_lamps(uint8_t lit)
{
    if (lit == lit_n)
        return;
    lit_n = lit;
    memset(hud[1] + MID, ' ', MIDS);
    revs_on = 1;
    hud_new = 1;
}

void hud_say(const char *s)
{
    lit_n = 7;
    memset(hud[1] + MID, ' ', MIDS);
    revs_on = !s;
    hud_new = 1;
    if (s)
        words(1, MID + (MIDS - strlen(s)) / 2, s);
}

/* ---- the picture ---- */
static void look(void)
{
    e_slice = car_slice;
    e_frac = car_frac >> 8;
    e_lat = (uint16_t)car_lat >> 8;
    tyre += race_steps;
    e_pose = (car_wheel > 8 ? 2 : car_wheel < -8 ? 4 : 0) + (car_speed && (tyre & 4) ? 1 : 0);
    e_livery = (race_livery & 7) << 1;
    e_lit = lit_n == 7 ? 0 : lit_n;
    eng_think();
}

/* The lines whose two colours have changed (eng.h), in the retrace: the
 * first bands' ground and tarmac, or the second's. */
static uint8_t dac_band[2][6];
void dac_lines(const uint8_t *lines, const uint8_t *band, uint16_t n, const uint8_t *cols);
#pragma aux dac_lines "*_" parm [si] [di] [cx] [bx] modify [ax bx cx dx si di]

static void colours(void)
{
    uint8_t n = dac_n;
    if (!n)
        return;
    vga_retrace();
    dac_lines(dac_line, l_band, n, dac_band[0]);
}

void draw_picture(void)
{
    look();
    colours();
    eng_draw();
    hud_draw();
}

void race_enter(void)
{
    const uint8_t __far *p = v_dac[track_theme];
    uint8_t n;
    vga_wipe();
    for (n = 0; n < 6; ++n) {
        dac_band[0][n] = p[3 * INK_FLATG + n % 3 + (n < 3 ? 0 : 3 * (INK_FLATR - INK_FLATG))];
        dac_band[1][n] = p[3 * INK_FLATG + 3 + n % 3 + (n < 3 ? 0 : 3 * (INK_FLATR - INK_FLATG))];
    }
    vga_dac(0, 256, p);
    e_things = thing_n;
    e_track = track;
    e_head = headings;
    e_dusk = track_theme == 1;
    memset(hud_is, ' ', sizeof hud_is);
    hud_new = 1;
    eng_begin();
    run_pose();
    draw_picture();
    plat_ticks();
    race_on = 1;
}

void race_leave(void)
{
    race_on = 0;
}
