/*
 * video.c -- F1.EXE's and F1JR.EXE's screen. Words are in text mode 1, 40
 * columns with sixteen colours for letters and grounds on any of these
 * machines. The race is in mode 4 (F1: a CGA, or what has its modes), or in
 * the PCjr's and the Tandy 1000's mode 8 (F1JR: 160 across in sixteen
 * colours): 80 bytes a line in two banks at B800h, the 16K the BIOS keeps
 * for the screen. Another machine gets its own program (F1SEL picks it).
 *
 * Mode 4's palette is set through the BIOS: on a CGA and a Tandy INT 10h
 * AH=0Bh, on an EGA, a VGA or a PCjr their palette registers (AH=10h; AH=0Bh
 * there puts CGA's palette 1 back: FujiNet Golf's).
 */
#include <string.h>
#include <dos.h>
#include <i86.h>
#include <conio.h>
#include "plat.h"
#include "msdos.h"
#include "bit.h"
#include "eng.h"

static uint8_t words;           /* the text mode is on */

static void mode(uint8_t m)
{
    union REGS r;
    r.w.ax = m;
    int86(0x10, &r, &r);
}

/* A letter's ground may be any of sixteen: the bit that would have it blink
 * is its light one. */
static void no_blink(void)
{
    union REGS r;
    uint8_t v;
    switch (plat_pal) {
    case PAL_EGA:
        r.w.ax = 0x1003;
        r.w.bx = 0;
        int86(0x10, &r, &r);
        break;
    case PAL_PCJR:              /* the gate array's register 3, bit 1 */
        inp(0x3DA);
        outp(0x3DA, 3);
        outp(0x3DA, 0);
        break;
    default:                    /* the mode register's bit 5, and the BIOS's copy of it */
        v = *(uint8_t __far *)MK_FP(0x40, 0x65) & 0xDF;
        *(uint8_t __far *)MK_FP(0x40, 0x65) = v;
        outp(0x3D8, v);
    }
}

static void cursor_off(void)
{
    union REGS r;
    r.h.ah = 1;
    r.w.cx = 0x2000;
    int86(0x10, &r, &r);
}

void video_words(void)
{
    if (words)
        return;
    words = 1;
    mode(1);
    no_blink();
    cursor_off();
}

#ifdef DOS_CGA
/* light green, light red and yellow on blue */
static void palette(void)
{
    static const uint8_t rgbi[4] = { 1, 10, 12, 14 };
    union REGS r;
    uint8_t i, c;
    if (plat_pal == PAL_CGA || plat_pal == PAL_TANDY) {
        r.w.ax = 0x0B00;
        r.w.bx = 0x0100;
        int86(0x10, &r, &r);
        r.w.ax = 0x0B00;
        r.w.bx = 0x0011;
        int86(0x10, &r, &r);
        return;
    }
    for (i = 0; i < 4; ++i) {
        c = rgbi[i];
        if (plat_pal == PAL_EGA)
            c = c & 7 | (c & 8) << 1;
        r.w.ax = 0x1000;
        r.h.bl = i;
        r.h.bh = c;
        int86(0x10, &r, &r);
    }
    r.w.ax = 0x1001;            /* the border */
    r.h.bh = 1;
    int86(0x10, &r, &r);
}
#endif

void video_race(void)
{
    words = 0;
#ifdef DOS_CGA
    mode(4);
    palette();
#else
    mode(8);
#endif
}

void video_init(void)
{
#ifdef DOS_JR
    if (plat_pal != PAL_PCJR && plat_pal != PAL_TANDY)
        plat_chain("F1SEL");            /* (F1, or F1VGA: never this one again) */
#endif
    video_words();
    eng_init(1);
}
