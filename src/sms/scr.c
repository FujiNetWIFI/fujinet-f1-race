/*
 * scr.c -- text screens (scr.h) on the Master System: 24 rows of 32 in the
 * tile map. The race's interrupt work is off while they are up (disp.asm:
 * the blank then has only the clock and the sound), so this writes the
 * chip itself.
 *
 * A tile takes one of the chip's two palettes, and every row here wants
 * its own colours. So the letters are in the chip's memory seven times, a
 * form each, and a form's paper and ink are which of the four bit planes
 * its pixels are written to:
 *
 *   0     white on the screen's colour     plain words
 *   1-4   white on a bar of colour 1, 2,   a title (the first seat's), a
 *         4 or 8                           heading (the second's), a seat's row
 *   5     dim on the screen's colour
 *   6     the screen's colour on white     the row the pad is on
 *
 * Colours 1, 2, 4 and 8 of the background's palette are the first four
 * seats', and of the sprites' palette the other four: a seat's row is one
 * of forms 1 to 4 in one palette or the other. White is colour 15 in both.
 *
 * A television hides the screen's edges: the screens keep their words off
 * the first column and the last (menus.c, room.c: SCR_NARROW).
 */
#include <string.h>
#include "sms.h"
#include "plat.h"
#include "scr.h"

__sfr __at 0xBE VDP_DATA;
__sfr __at 0xBF VDP_CTRL;

extern const uint8_t txt_font[];        /* gen/sms, in the cars' bank: 64 letters, eight bytes each */
extern const uint8_t txt_cram[];        /* the screen's colour, white, dim; the eight seats' bars */

#define MAP   0x3800
#define F_BAR 1
#define F_DIM 5
#define F_INV 6

static const uint8_t f_paper[7] = { 0, 1, 2, 4, 8, 0, 15 };
static const uint8_t f_ink[7] = { 15, 15, 15, 15, 15, 7, 0 };

uint8_t scr_loaded;             /* the letters are in the chip's memory (the race takes it: race.c) */
static uint8_t row_form[SCR_ROWS], row_pal[SCR_ROWS];
static uint8_t line[32];

static void vwrite(uint16_t a)
{
    VDP_CTRL = (uint8_t)a;
    VDP_CTRL = (uint8_t)(a >> 8) | 0x40;
}

static void vread(uint16_t a)
{
    VDP_CTRL = (uint8_t)a;
    VDP_CTRL = (uint8_t)(a >> 8);
}

/* the seven forms of the letters */
static void letters(void)
{
    uint8_t f, p, g, ink, paper;
    uint16_t n;
    const uint8_t *s;
    slot2_rom(BANK_CARS);
    vwrite(0);
    for (f = 0; f < 7; ++f) {
        ink = f_ink[f];
        paper = f_paper[f];
        for (s = txt_font, n = 64 * 8; n; --n, ++s) {
            g = *s;
            for (p = 1; p != 16; p <<= 1)
                VDP_DATA = ((ink & p) ? g : 0) | ((paper & p) ? (uint8_t)~g : 0);
        }
    }
    slot2_ram();
}

void scr_begin(void)
{
    static const uint8_t regs[] = { 0x06, 0xA0, 0xFF, 0xFF, 0xFF, 0xFF, 0xFB, 0xF0, 0x00, 0x00, 0xFF };
    uint16_t n;
    uint8_t i;
    disp_text();
    for (i = 0; i < sizeof regs; ++i)
        vdp_reg(i, regs[i]);
    if (!scr_loaded) {
        letters();
        scr_loaded = 1;
    }
    vwrite(MAP);
    for (n = SCR_ROWS * 32; n; --n) {
        VDP_DATA = 0;
        VDP_DATA = 0;
    }
    vwrite(0x3F00);             /* no sprites */
    VDP_DATA = 0xD0;
    /* the two palettes: the screen's colour, a seat's bar at 1, 2, 4 and 8, dim at 7, white at 15 */
    VDP_CTRL = 0;
    VDP_CTRL = 0xC0;
    for (i = 0; i < 32; ++i) {
        uint8_t k = i & 15, c = txt_cram[0];
        if (k == 15)
            c = txt_cram[1];
        else if (k == 7)
            c = txt_cram[2];
        else if (k == 1 || k == 2 || k == 4 || k == 8)
            c = txt_cram[3 + (i >> 4) * 4 + (k == 1 ? 0 : k == 2 ? 1 : k == 4 ? 2 : 3)];
        VDP_DATA = c;
    }
    memset(row_form, 0, sizeof row_form);
    memset(row_pal, 0, sizeof row_pal);
}

void scr_init(void)
{
    scr_begin();
    scr_show();
}

void scr_show(void)
{
    frame_wait();
    vdp_reg(1, 0xE0);
}

/* a row's letters out of the chip's memory (n of them from col), as they are */
static void take(uint8_t row, uint8_t col, uint8_t n)
{
    uint8_t i;
    vread(MAP + (uint16_t)row * 64 + col * 2);
    for (i = 0; i < n; ++i) {
        line[i] = VDP_DATA & 63;
        (void)VDP_DATA;
    }
}

/* ...and back, in a form and a palette */
static void put(uint8_t row, uint8_t col, uint8_t n, uint8_t form, uint8_t pal)
{
    uint8_t i, lo = (uint8_t)(form << 6), hi = (form >> 2) | (uint8_t)(pal << 3);
    vwrite(MAP + (uint16_t)row * 64 + col * 2);
    for (i = 0; i < n; ++i) {
        VDP_DATA = lo | line[i];
        VDP_DATA = hi;
    }
}

void scr_row(uint8_t row, uint8_t p)
{
    uint8_t form = 0, pal = 0;
    switch (p) {
    case PAL_TEXT:
        break;
    case PAL_TITLE:
        form = F_BAR;           /* (the first seat's colour) */
        break;
    case PAL_HEAD:
        form = F_BAR + 1;       /* (the second's) */
        break;
    case PAL_HILITE:
        form = F_INV;
        break;
    case PAL_DIM:
        form = F_DIM;
        break;
    default:
        p -= PAL_SEAT;
        form = F_BAR + (p & 3);
        pal = (p >> 2) & 1;
    }
    if (form == row_form[row] && pal == row_pal[row])
        return;
    row_form[row] = form;
    row_pal[row] = pal;
    take(row, 0, 32);
    put(row, 0, 32, form, pal);
}

void scr_text(uint8_t row, uint8_t col, const char *s)
{
    uint8_t n = 0, c;
    while ((c = (uint8_t)*s++) != 0 && n < 32) {
        if (c >= 'a' && c <= 'z')
            c -= 32;
        if (c < 32 || c > 95)
            c = ' ';
        line[n++] = c - 32;
    }
    put(row, col, n, row_form[row], row_pal[row]);
}

void scr_inverse(uint8_t row, uint8_t col, uint8_t n)
{
    take(row, col, n);
    put(row, col, n, F_INV, 0);
}

void scr_clear_row(uint8_t row)
{
    memset(line, 0, 32);
    put(row, 0, 32, row_form[row], row_pal[row]);
}

/* rows row..row+n-1 move a row, up or down: each with its form */
void scr_scroll(uint8_t row, uint8_t n, uint8_t up)
{
    uint8_t i, from, to;
    for (i = 1; i < n; ++i) {
        to = up ? row + i - 1 : row + n - i;
        from = up ? to + 1 : to - 1;
        take(from, 0, 32);
        row_form[to] = row_form[from];
        row_pal[to] = row_pal[from];
        put(to, 0, 32, row_form[to], row_pal[to]);
    }
}
