/*
 * video.c -- F1VGA.EXE's screen: mode 13h, 320x200 in 256 colours, on a VGA
 * or an MCGA. The colours are written to the DAC's own ports (3C8h, 3C9h),
 * which both have.
 */
#include <string.h>
#include <dos.h>
#include <i86.h>
#include <conio.h>
#include "plat.h"
#include "msdos.h"
#include "vga.h"

/* The vertical retrace's start (3DAh bit 3): colours changed from there on
 * are in place before the beam comes to what they colour. (Bounded: a card
 * that never says.) */
void vga_retrace(void)
{
    uint16_t n = 0;
    while ((inp(0x3DA) & 8) && --n)
        ;
    while (!(inp(0x3DA) & 8) && --n)
        ;
}

void vga_dac(uint8_t first, uint16_t n, const uint8_t __far *tab)
{
    vga_retrace();
    outp(0x3C8, first);
    for (n *= 3; n; --n)
        outp(0x3C9, *tab++);
}

void vga_wipe(void)
{
    _fmemset(MK_FP(0xA000, 0), 0, 64000u);
}

/* A VGA or an MCGA: INT 10h AX=1A00h answers AL=1Ah, the display in BL
 * (07h/08h a VGA, 0Bh/0Ch an MCGA). */
static uint8_t vga(void)
{
    union REGS r;
    r.w.ax = 0x1A00;
    int86(0x10, &r, &r);
    return r.h.al == 0x1A && (r.h.bl == 7 || r.h.bl == 8 || r.h.bl == 0x0B || r.h.bl == 0x0C);
}

void video_init(void)
{
    union REGS r;
    if (!vga())
        plat_chain(plat_pal == PAL_PCJR || plat_pal == PAL_TANDY ? "F1JR" : "F1");
    r.w.ax = 0x0013;            /* 320x200, 256 colours */
    int86(0x10, &r, &r);
}
