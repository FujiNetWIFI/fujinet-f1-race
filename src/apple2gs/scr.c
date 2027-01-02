/*
 * scr.c -- text screens (scr.h) on the Apple IIgs: 24 rows of 40 letters
 * drawn in Super Hi-Res, four lines over them and four under, on a paper
 * that goes down the screen from blue to nearly black (sixteen palettes:
 * cmd/gsgen). (From FujiNet Golf's.)
 *
 * The letters are kept here (cells), and what the screen has of them
 * (glass): a screen is made unseen (scr_begin to scr_show), and only what
 * is different is drawn, once a pass (scr_flush, from frame_wait): a row
 * cleared and written again never shows empty. Coming from the picture the
 * screen goes black while it is made.
 */
#include <string.h>
#include "scr.h"
#include "plat.h"
#include "gs.h"

#define TEXT_TOP 4              /* the first row's line */
/* the colours of these screens' palettes (cmd/gsgen: text_pals) */
#define WS_PAPER 1
#define WS_BAR   2
#define WS_BAND  3
#define WS_GOLD  4
#define WS_INK   5
extern const uint8_t seat_ink[8];       /* cmd/gsgen: a seat's colour, and then grey */
extern const uint8_t grey_ink;

uint8_t gs_shows;

/* They are where the race has its cars (bufs.s): a screen of words is made
 * from nothing when there has been a race. */
extern uint8_t slots[];
#define cells ((uint8_t (*)[SCR_COLS])slots)
#define glass ((uint8_t (*)[SCR_COLS])(slots + SCR_ROWS * SCR_COLS))
#define CELLS (SCR_ROWS * SCR_COLS)
uint8_t cell_pal[SCR_ROWS];
static uint8_t glass_pal[SCR_ROWS];
static uint8_t shown;                   /* what is written goes to the screen */
static uint8_t todo[SCR_ROWS];          /* rows written since */
static uint8_t some;                    /* ...there are some */

void scr_init(void)
{
    scr_begin();
    scr_show();
}

static void mark(uint8_t row)
{
    todo[row] = some = 1;
}

/* a row's cells that are not on the screen yet */
static void flush(uint8_t row)
{
    uint8_t *c = cells[row], *g = glass[row];
    uint8_t k, from = 0, upto = SCR_COLS, pal = cell_pal[row];
    uint8_t ink = WS_INK, paper = WS_PAPER;
    if (pal == glass_pal[row]) {
        while (from < SCR_COLS && c[from] == g[from])
            ++from;
        if (from == SCR_COLS)
            return;
        while (c[upto - 1] == g[upto - 1])
            --upto;
    }
    glass_pal[row] = pal;
    switch (pal) {
    case PAL_TEXT:
        break;
    case PAL_TITLE:
        ink = WS_GOLD;
        paper = WS_BAND;
        for (k = 0; k < SCR_COLS && !c[k]; ++k)
            ;
        if (k == SCR_COLS && (!row || cell_pal[row - 1] != PAL_TITLE || cell_pal[row + 1] != PAL_TITLE)) {
            ink = WS_INK;               /* the band's edges: a chequered flag's squares */
            memset(c, G_FLAG, SCR_COLS);
        }
        break;
    case PAL_HEAD:
        ink = WS_GOLD;
        break;
    case PAL_HILITE:
        paper = WS_BAR;
        break;
    case PAL_DIM:
        ink = grey_ink;
        break;
    default:
        ink = seat_ink[(pal - PAL_SEAT) & 7];
    }
    memcpy(g + from, c + from, upto - from);
    gp_t = (uint16_t)(c + from);
    gp_n = upto - from;
    gp_x = from;
    gp_y = TEXT_TOP + (row << 3);
    gp_ink = ink;
    gp_paper = paper;
    gs_call(GS_CELLS);
    frame_tick();
}

void scr_begin(void)
{
    shown = 0;
    memset(slots, 0, CELLS);
    memset(cell_pal, PAL_TEXT, sizeof(cell_pal));
}

void scr_row(uint8_t row, uint8_t p)
{
    cell_pal[row] = p;
    mark(row);
}

void __fastcall__ scr_text(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *c = cells[row];
    uint8_t k;
    for (; *s && col < SCR_COLS; ++s, ++col) {
        k = (uint8_t)*s - 32;
        c[col] = k < 64 ? k : k - 32;   /* (capitals alone) */
    }
    mark(row);
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    uint8_t *c = cells[row];
    for (; n && col < SCR_COLS; --n, ++col)
        c[col] ^= 0x80;
    mark(row);
}

void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    uint8_t i;
    if (n < 2)
        return;
    if (up) {
        for (i = row; i < row + n - 1; ++i) {
            memcpy(cells[i], cells[i + 1], SCR_COLS);
            cell_pal[i] = cell_pal[i + 1];
        }
    } else {
        for (i = row + n - 1; i > row; --i) {
            memcpy(cells[i], cells[i - 1], SCR_COLS);
            cell_pal[i] = cell_pal[i - 1];
        }
    }
    for (i = row; i < row + n; ++i)
        mark(i);
}

void __fastcall__ scr_clear_row(uint8_t row)
{
    memset(cells[row], 0, SCR_COLS);
    mark(row);
}

/* what was written since the last pass, if a text screen is up */
void scr_flush(void)
{
    uint8_t row;
    if (!some || !shown || gs_shows != 1)
        return;
    some = 0;
    for (row = 0; row < SCR_ROWS; ++row)
        if (todo[row]) {
            todo[row] = 0;
            flush(row);
        }
}

void scr_show(void)
{
    uint8_t row, from = gs_shows != 1;
    if (from) {                         /* the picture is there (or nothing yet) */
        gs_call(GS_DARK);
        gs_call(GS_WIPE);
        frame_tick();
        memset(slots + CELLS, 0, CELLS);
        memset(glass_pal, PAL_TEXT, sizeof(glass_pal));
    }
    for (row = 0; row < SCR_ROWS; ++row)
        flush(row);
    if (from) {
        gs_call(GS_TEXT_ON);
        gs_shows = 1;
        gs_on();
    }
    shown = 1;
}
