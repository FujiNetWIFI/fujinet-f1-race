/*
 * text.c -- F1VGA.EXE's text cells (text.h): a letter's lit pixels its
 * ink's colour and the rest its ground's (scra.asm's vga_run, through a
 * table of the 16 nibbles' 4 pixels). The screens of words have sixteen
 * colours of their own (gen/msdos/vga's v_text), loaded when one comes: the
 * race's palette is another.
 */
#include <string.h>
#include <i86.h>
#include <dos.h>
#include "plat.h"
#include "msdos.h"
#include "text.h"
#include "vga.h"
#include "vgatab.h"

/* each look's ink and ground */
const uint8_t txt_look[N_LOOKS][2] = {
    { 2, 1 },           /* PAL_TEXT: white on dark blue */
    { 3, 4 },           /* PAL_TITLE: yellow on red */
    { 1, 5 },           /* PAL_HEAD: dark on grey */
    { 0, 3 },           /* PAL_HILITE: black on yellow */
    { 6, 1 },           /* PAL_DIM */
    { 8, 1 }, { 9, 1 }, { 10, 1 }, { 11, 1 },   /* PAL_SEAT + 0..7: each seat's car's */
    { 12, 1 }, { 13, 1 }, { 14, 1 }, { 15, 1 },
};

static uint8_t tab[64], tab_ink = 0xFF, tab_ground = 0xFF;

static void make(uint8_t ink, uint8_t ground)
{
    uint8_t n, x, *t = tab;
    if (ink == tab_ink && ground == tab_ground)
        return;
    tab_ink = ink;
    tab_ground = ground;
    for (n = 0; n < 16; ++n)
        for (x = 8; x; x >>= 1)
            *t++ = n & x ? ink : ground;
}

void txt_cells(uint8_t row, uint8_t col, uint8_t n, uint8_t inv)
{
    const uint8_t *l = txt_look[scr_look(row)];
    if (inv)
        make(l[1], l[0]);
    else
        make(l[0], l[1]);
    vga_run((uint16_t)row * 2560 + col * 8, scr_ch[row] + col, n, tab);
}

void txt_blank(uint8_t row)
{
    _fmemset(MK_FP(0xA000, (uint16_t)row * 2560), txt_look[scr_look(row)][1], 2560);
}

void txt_begin(void)
{
    vga_wipe();
    vga_dac(0, 16, v_text);
}
