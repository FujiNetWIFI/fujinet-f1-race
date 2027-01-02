/*
 * text.c -- the text screens (scr.h) of F1.EXE and F1JR.EXE: 40 columns by
 * 25 rows in text mode 1, the machine's own letters with any of its sixteen
 * colours (RGBI) for ink and ground. What the game writes goes straight on
 * the screen, which keeps it: a 40-column screen is quick and has no snow.
 */
#include <i86.h>
#include <string.h>
#include "plat.h"
#include "scr.h"
#include "msdos.h"
#include "text.h"
#include "bit.h"

/* each look: its ground * 16 + its ink */
static const uint8_t looks[N_LOOKS] = {
    0x1F,               /* PAL_TEXT: white on blue */
    0x4E,               /* PAL_TITLE: yellow on red */
    0x70,               /* PAL_HEAD: black on grey */
    0xE0,               /* PAL_HILITE: black on yellow */
    0x17,               /* PAL_DIM */
    0x1C, 0x19, 0x1E, 0x1A, 0x16, 0x1F, 0x1D, 0x1B,     /* PAL_SEAT + 0..7: each seat's car's */
};
uint8_t txt_pal[TXT_ROWS];

static uint8_t look(uint8_t row)
{
    return looks[txt_pal[row] < N_LOOKS ? txt_pal[row] : PAL_TEXT];
}

static uint8_t __far *at(uint8_t row, uint8_t col)
{
    return MK_FP(0xB800, (uint16_t)row * (2 * TXT_COLS) + col * 2);
}

void scr_clear_row(uint8_t row)
{
    uint16_t __far *p = (uint16_t __far *)at(row, 0);
    uint16_t v;
    uint8_t n;
    if (row >= TXT_ROWS)
        return;
    v = (uint16_t)look(row) << 8 | ' ';
    for (n = TXT_COLS; n; --n)
        *p++ = v;
}

void scr_init(void)
{
    scr_begin();
}

/* a text screen comes: the picture off, the rows cleared */
void scr_begin(void)
{
    uint8_t r;
    video_words();
    for (r = 0; r < TXT_ROWS; ++r) {
        txt_pal[r] = PAL_TEXT;
        scr_clear_row(r);
    }
}

/* a row's look: its cells keep their letters, and which are turned over */
void scr_row(uint8_t row, uint8_t p)
{
    uint8_t __far *c;
    uint8_t was, now, turned, n;
    if (row >= TXT_ROWS || txt_pal[row] == p)
        return;
    was = look(row);
    turned = was << 4 | was >> 4;
    txt_pal[row] = p;
    now = look(row);
    for (c = at(row, 0) + 1, n = TXT_COLS; n; --n, c += 2)
        *c = *c == turned ? now << 4 | now >> 4 : now;
}

void scr_text(uint8_t row, uint8_t col, const char *s)
{
    uint8_t __far *c;
    uint8_t v;
    if (row >= TXT_ROWS)
        return;
    for (c = at(row, col); (v = *s) != 0 && col < TXT_COLS; ++s, ++col, c += 2)
        *c = v < ' ' || v > 126 ? ' ' : v;
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    uint8_t __far *c;
    if (row >= TXT_ROWS)
        return;
    for (c = at(row, col) + 1; n && col < TXT_COLS; --n, ++col, c += 2)
        *c = *c << 4 | *c >> 4;
}

/* rows row..row+n-1 move a row up or down (the row left behind keeps what
 * it held: the game writes it next) */
void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    uint8_t i, last, from;
    if (n < 2 || row + n > TXT_ROWS)
        return;
    last = (uint8_t)(row + n - 1);
    for (i = up ? row : last; i != (up ? last : row); up ? ++i : --i) {
        from = (uint8_t)(up ? i + 1 : i - 1);
        _fmemcpy(at(i, 0), at(from, 0), 2 * TXT_COLS);
        txt_pal[i] = txt_pal[from];
    }
}

void scr_flush(void)
{
}

void scr_show(void)
{
    frame_wait();
}
