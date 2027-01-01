/*
 * scr.c -- text screens (scr.h) on the 7800: 24 rows of 320A in the
 * game's own letters, each row's paper from dsp.s's row table and its ink
 * from its lists' palette (road.s made the lists).
 */
#include <string.h>
#include "atari.h"
#include "scr.h"
#include "plat.h"

void road_init(void);           /* road.s */

/* the seats' colours (the rooms' rows) */
static const uint8_t seat_col[8] = { 0x36, 0x86, 0xC8, 0x1C, 0x58, 0xAC, 0x2A, 0x4C };

#define TEXT ((uint8_t *)TEXT_ADDR)
#define TXDL ((uint8_t *)TXDL_ADDR)
#define W20  0x0C               /* twenty letters, as a header has it */

/* A 50 Hz console shows a hue one on from a 60 Hz one's. */
static uint8_t hue(uint8_t c)
{
    if (dsp_pal && c >= 0x10) {
        c += 0x10;
        if (c < 0x10)
            c |= 0x10;
    }
    return c;
}

/* paper, which palette's ink (0 white, 1 black, 2 dim) */
static const uint8_t pal[][2] = {
    { 0xC2, 0 },                /* TEXT: white on green */
    { 0x34, 0 },                /* TITLE: white on red */
    { 0x06, 0 },                /* HEAD: white on grey */
    { 0x1C, 1 },                /* HILITE: black on yellow */
    { 0xC2, 2 },                /* DIM */
};

void scr_init(void)
{
    road_init();                /* (every screen's lists, and where the letters are) */
    scr_begin();
    scr_show();
}

void scr_begin(void)
{
    uint8_t r;
    dsp_mode(0);
    memset(TEXT, ' ', SCR_ROWS * SCR_COLS);
    for (r = 0; r < SCR_ROWS; ++r)
        scr_row(r, PAL_TEXT);
}

void scr_row(uint8_t row, uint8_t p)
{
    uint8_t ink = 0, *d = TXDL + row * 12;
    if (p >= PAL_SEAT) {
        rw_bg[row] = hue(seat_col[(p - PAL_SEAT) & 7]) & 0xF4;  /* darker, for white text */
    } else {
        rw_bg[row] = hue(pal[p][0]);
        ink = pal[p][1] << 5;
    }
    d[3] = ink | W20;
    d[8] = ink | W20;
}

/* (scr_text, scr_clear_row: text.s) */

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    uint8_t *d = TEXT + row * SCR_COLS + col;
    while (n--)
        *d++ ^= 0x80;
}

void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    uint8_t *t = TEXT + row * SCR_COLS;
    if (up)
        memmove(t, t + SCR_COLS, (n - 1) * SCR_COLS);
    else
        memmove(t + SCR_COLS, t, (n - 1) * SCR_COLS);
}

void scr_show(void)
{
    rw_bg[SCR_ROWS] = bordc = hue(0xC0);
    P0C2 = 0x0F;
    P1C2 = 0x00;
    P2C2 = 0x08;
    dsp_mode(1);
}
