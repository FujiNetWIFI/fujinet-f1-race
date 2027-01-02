/*
 * draw.c -- the race's screen in F1.EXE and F1JR.EXE: the eye given to the
 * engine (eng.c), and the words over the sky.
 *
 * The words are two rows of 40 cells on the sky's one colour there, each
 * cell two bytes wide on either screen: a CGA's letters are eight dots by
 * eight, a PCjr's four by six with a dark one behind each. A cell is drawn
 * when what it holds changes. The middle of the second row is the revs', the
 * lamps' or a word's.
 */
#include <string.h>
#include <i86.h>
#include "race.h"
#include "draw.h"
#include "msdos.h"
#include "sound.h"
#include "cartab.h"
#include "bit.h"
#include "eng.h"

static uint8_t hud[2][40], hud_is[2][40], hud_new;
#if PPB == 4
#define PITCH 9                 /* a row's lines, and the letters' of them */
#define TALL  8
#define LAMPS 7                 /* how tall the lamps are, and the revs */
#define REVS  5
#else
#define PITCH 7
#define TALL  6
#define LAMPS 5
#define REVS  4
#endif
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
static uint8_t __far *at(uint8_t y, uint8_t x)
{
    return MK_FP(SCREEN, (y & 1 ? 0x2000 : 0) + (y >> 1) * 80 + x);
}

#if PPB == 4
static const uint8_t wide[16] = {       /* four dots as a byte's pixels */
    0x00, 0x03, 0x0C, 0x0F, 0x30, 0x33, 0x3C, 0x3F, 0xC0, 0xC3, 0xCC, 0xCF, 0xF0, 0xF3, 0xFC, 0xFF,
};
#else
static const uint8_t wide[4] = { 0x00, 0x0F, 0xF0, 0xFF };      /* two */
#endif

static void cell(uint8_t row, uint8_t col)
{
    uint8_t c = hud[row][col], l, g, m, ink = !row && col >= 14 && col < 26 ? HUD_HI : HUD_FG;
    uint8_t y = 1 + (row ? PITCH : 0);
    uint8_t __far *p;
#if PPB == 4
    const uint8_t *s = font8 + (uint16_t)(c - 32) * 8;
    for (l = 0; l < TALL; ++l, ++y) {
        g = *s++;
        p = at(y, col << 1);
        m = wide[g >> 4];
        p[0] = m & ink | ~m & HUD_SKY;
        m = wide[g & 15];
        p[1] = m & ink | ~m & HUD_SKY;
    }
#else
    const uint8_t *s = v_font + (uint16_t)(c - 32) * 6, *q = v_font + (uint16_t)((col ? hud[row][col - 1] : ' ') - 32) * 6;
    uint8_t dark = 0, d;                /* the line above's, a dot to the right */
    for (l = 0; l <= TALL; ++l, ++y) {
        g = l < TALL ? *s++ : 0;
        p = at(y, col << 1);
        m = wide[g >> 2];
        d = wide[dark >> 2];
        p[0] = m & ink | ~m & ~d & HUD_SKY;
        m = wide[g & 3];
        d = wide[dark & 3];
        p[1] = m & ink | ~m & ~d & HUD_SKY;
        dark = g >> 1 | (l < TALL ? *q++ & 1 : 0) << 3;
    }
#endif
    hud_is[row][col] = c;
}

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = hud[row] + col;
    while (*s)
        *d++ = (uint8_t)*s++;
}

/* a box w pixels wide from byte x on */
static void box(uint8_t x, uint8_t y, uint8_t w, uint8_t h, uint8_t c)
{
    uint8_t __far *p;
    uint8_t n, dim = c == HUD_DIM;
    for (; h; --h, ++y) {
        p = at(y, x);
        if (dim)
            c = y & 1 ? HUD_DIM2 : HUD_DIM;
        for (n = w; n >= PPB; n -= PPB)
            *p++ = c;
        if (n)
            *p = c & ~(0xFF >> n * (8 / PPB)) | HUD_SKY & 0xFF >> n * (8 / PPB);
    }
}

/* the middle as it is to be: nothing of what it was is kept */
#define LAMP_AT ((W - 40) / 2 / PPB)
#define REV_AT  ((W - 48) / 2 / PPB)
static void middle(void)
{
    uint8_t n, c;
    for (n = 0; n < PITCH; ++n)
        _fmemset(at(1 + PITCH + n, MID * 2), HUD_SKY, MIDS * 2);
    memset(hud_is[1] + MID, ' ', MIDS);
    if (lit_n < 7)
        for (n = 0; n < 5; ++n) {
            c = lit_n == 6 ? HUD_GREEN : n < lit_n ? HUD_RED : HUD_DIM;
            box(LAMP_AT + n * (8 / PPB), 1 + PITCH, 6, LAMPS, c);
        }
    else if (revs_on) {
        for (n = 0; n < 12; ++n)
            box(REV_AT + n * (4 / PPB), 2 + PITCH, 3, REVS, HUD_DIM);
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
        box(REV_AT + revs_is * (4 / PPB), 2 + PITCH, 3, REVS, revs_is < 10 ? HUD_FG : HUD_RED);
    while (revs_is > n) {
        --revs_is;
        box(REV_AT + revs_is * (4 / PPB), 2 + PITCH, 3, REVS, HUD_DIM);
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
void draw_picture(void)
{
    e_slice = car_slice;
    e_frac = car_frac >> 8;
    e_lat = (uint16_t)car_lat >> 8;
    tyre += race_steps;
    e_pose = (car_wheel > 8 ? 2 : car_wheel < -8 ? 4 : 0) + (car_speed && (tyre & 4) ? 1 : 0);
    e_livery = (race_livery & 7) << 1;
    e_lit = lit_n == 7 ? 0 : lit_n;
    eng_think();
    eng_draw();
    hud_draw();
}

void race_enter(void)
{
    eng_theme(track_theme);     /* (the words stay until it is made) */
    video_race();
    _fmemset(MK_FP(SCREEN, 0), HUD_SKY, V_CLIP / 2 * 80);       /* (the words' lines) */
    _fmemset(MK_FP(SCREEN, 0x2000), HUD_SKY, V_CLIP / 2 * 80);
    e_things = thing_n;
    e_track = track;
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
