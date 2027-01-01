/*
 * scr.c -- text screens (scr.h) on the NES: 24 rows of 32, name table B's
 * rows 3 to 26 (crt0.s: the blank writes the rows that have changed from
 * txt; while the display is off, scr_show writes them all).
 *
 * The PPU gives a palette to sixteen lines at a time, two rows of words,
 * and every row here wants its own colours. So the letters are in CHR-RAM
 * four times (gen/nes/text.chr), a form each, and a cell's form says
 * which of the palette's inks it is made of:
 *
 *   0  ink 1 on the screen's own colour    plain words: white on green
 *   1  ink 1 on a bar of ink 2             a title (red); a seat's row
 *   2  ink 1 on a bar of ink 3             a heading (blue); a seat's row
 *   3  the screen's colour on a bar of ink 1   the row the stick is on
 *
 * Ink 1 is white in all four palettes, so forms 0 and 3 are the same
 * whatever their pair of rows has. Inks 2 and 3 are the eight seats'
 * colours, two to a palette: a seat's row sets its pair's palette, and so
 * do a title and a heading (the first seat's red, the second's blue). Two
 * rows that share sixteen lines must want the same palette: the rooms'
 * eight seats are on rows 3 to 10, which pair as the seats do.
 *
 * A television hides the screen's edges: the screens keep their words off
 * the first column and the last (menus.c, room.c: SCR_NARROW).
 */
#include <string.h>
#include "nes.h"
#include "scr.h"
#include "plat.h"

extern const uint8_t tlivery[];         /* gen/nes/tables.s: the seats' colours */

#define KEEP 0xFF
/* PAL_TEXT, TITLE, HEAD, HILITE, DIM: the palette (KEEP: the pair's), the form */
static const uint8_t pal_set[] = { KEEP, 0, 0, KEEP, KEEP };
static const uint8_t pal_form[] = { 0, 1, 2, 3, 0 };

static uint8_t row_form[SCR_ROWS];
static uint8_t shown;

#define GREEN 0x0A
#define WHITE 0x30

/* a seat's colour as a bar under white letters: no lighter than the
 * second row of the PPU's colours, and grey for white */
static uint8_t bar(uint8_t c)
{
    while (c >= 0x20)
        c -= 0x10;
    if (c == 0x10)
        c = 0x00;
    return c;
}

void scr_init(void)
{
    scr_begin();
    scr_show();
}

void scr_begin(void)
{
    uint8_t p, *d = pal;
    disp_mode = 0;
    disp_wait();                /* (the blank turns the display off) */
    for (p = 0; p < 8; p += 2) {
        *d++ = GREEN;
        *d++ = WHITE;
        *d++ = bar(tlivery[p]);
        *d++ = bar(tlivery[p + 1]);
    }
    memset(d, GREEN, 16);       /* (the sprites' first inks are the background's, by the PPU's own wiring) */
    disp_text();
    memset(txt, 0, sizeof(txt));
    memset(row_form, 0, sizeof(row_form));
    memset(txt_attr, 0, 8);
    shown = 0;
}

void scr_show(void)
{
    if (shown)
        return;
    txt_flush();
    shown = 1;
    disp_mode = 1;
}

void scr_row(uint8_t row, uint8_t p)
{
    uint8_t set, form, line, *d, n;
    if (row >= SCR_ROWS)
        return;
    if (p >= PAL_SEAT) {
        p -= PAL_SEAT;
        set = (p >> 1) & 3;
        form = 1 + (p & 1);
    } else {
        set = pal_set[p];
        form = pal_form[p];
    }
    if (form != row_form[row]) {        /* the row's letters, in the new form */
        row_form[row] = form;
        form <<= 6;
        d = txt + row * 32;
        for (n = 32; n; --n, ++d)
            *d = (*d & 0x3F) | form;
        txt_dirty[row] = 1;
    }
    if (set == KEEP)
        return;
    /* the pair's half of its row of the attribute table: the other half as
     * its pair left it */
    line = row + TEXT_ROW;
    p = line >> 2;
    set |= set << 2;
    if (line & 2)
        set = (txt_attr[p] & 0x0F) | set << 4;
    else
        set = (txt_attr[p] & 0xF0) | set;
    if (set != txt_attr[p]) {
        txt_attr[p] = set;
        txt_adirty[p] = 1;
    }
}

/* a character's cell: capitals; what the letters have not is a ? */
static uint8_t cell(char c)
{
    uint8_t ch = (uint8_t)c;
    if (ch >= 'a' && ch <= 'z')
        ch -= 32;
    if (ch < ' ' || ch > '_')
        ch = '?';
    return ch - ' ';
}

void __fastcall__ scr_text(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d, form;
    if (row >= SCR_ROWS)
        return;
    d = txt + row * 32 + col;
    form = row_form[row] << 6;
    for (; *s && col < SCR_COLS; ++s, ++col)
        *d++ = cell(*s) | form;
    txt_dirty[row] = 1;
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    uint8_t *d, own, other;
    if (row >= SCR_ROWS)
        return;
    d = txt + row * 32 + col;
    own = row_form[row] << 6;
    other = own == 0xC0 ? 0 : 0xC0;
    for (; n && col < SCR_COLS; --n, ++col, ++d)
        *d = (*d & 0x3F) | ((*d & 0xC0) == own ? other : own);
    txt_dirty[row] = 1;
}

void __fastcall__ scr_clear_row(uint8_t row)
{
    if (row >= SCR_ROWS)
        return;
    memset(txt + row * 32, row_form[row] << 6, 32);
    txt_dirty[row] = 1;
}

void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    uint8_t *t = txt + row * 32, i;
    if (up) {
        memmove(t, t + 32, (n - 1) * 32);
        memmove(row_form + row, row_form + row + 1, n - 1);
    } else {
        memmove(t + 32, t, (n - 1) * 32);
        memmove(row_form + row + 1, row_form + row, n - 1);
    }
    for (i = 0; i < n; ++i)
        txt_dirty[row + i] = 1;
}
