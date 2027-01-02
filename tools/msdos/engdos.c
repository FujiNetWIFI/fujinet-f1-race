/*
 * engdos.c -- a screen's engine (src/msdos/vga, src/msdos/bit) as it is on a
 * PC, for server/cmd/vgacheck: its orders, from ORD.BIN; for each
 * picture (P) eight bytes to SUM.BIN: a sum of the screen's memory (16
 * bits), a second, and how long it took (32 bits, the PIT's counts of 838
 * ns), and to BAND.BIN the band that each line's two colours show, as the
 * palette was told (dac_line). Q: a picture whose screen is not summed (the sums are 0).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <conio.h>
#include <dos.h>
#include <i86.h>
#include "eng.h"
#ifdef DOS_VGA
#define SEG 0xA000
#define SIZE 64000u
#define MODE 0x13
#else
#define SEG SCREEN
#define SIZE 16384u
#define MODE (PPB == 4 ? 4 : 8)
#define V_PAIRS 1
static uint8_t dac_n, dac_line[1], l_band[1];
#endif

uint16_t road_slices;
uint8_t things[256][4];
uint8_t o_n, o_seat[7], o_slice_lo[7], o_slice_hi[7], o_frac_hi[7];
int8_t o_lat[7];
static uint8_t track[1152];
static uint16_t head[1152];
static FILE *in, *out, *bands;
static uint8_t shown[V_PAIRS];

static unsigned b(void)
{
    return getc(in) & 255;
}

static unsigned w(void)
{
    unsigned l = b();
    return l | b() << 8;
}

static uint32_t now(void)
{
    volatile uint16_t __far *t = MK_FP(0x40, 0x6C);
    uint16_t a, c;
    do {
        a = *t;
        outp(0x43, 0);
        c = inp(0x40);
        c |= inp(0x40) << 8;
    } while (a != *t);
    return ((uint32_t)a << 16) + (uint16_t)-c;
}

void sum(uint16_t *r, uint16_t seg, uint16_t words);
#pragma aux sum = "push ds" "mov ds, ax" "xor si, si" "xor bx, bx" "xor dx, dx" "cld" \
    "s1: lodsw" "rol bx, 1" "add bx, ax" "add dx, bx" "loop s1" "pop ds" "mov [di], bx" "mov 2[di], dx" \
    parm [di] [ax] [cx] modify [ax bx cx dx si]

/* H: from here on, where the processor is, 1,193 times a second (PROF.BIN: a
 * count for each 16 bytes of our code; the times are not to be read then) */
static uint16_t hist[4096];
static uint16_t prof, code;
static void (__interrupt __far *old8)(void);
static void __interrupt __far tick(union INTPACK r)
{
    if (r.w.cs == code)
        ++hist[r.w.ip >> 4];
    outp(0x20, 0x20);
}

static void profile(void)
{
    struct SREGS s;
    segread(&s);
    code = s.cs;
    prof = 1;
    old8 = _dos_getvect(8);
    _dos_setvect(8, (void (__interrupt __far *)())tick);
    outp(0x43, 0x34);
    outp(0x40, 1000 & 255);
    outp(0x40, 1000 >> 8);
}

int main(int argc, char **argv)
{
    unsigned n, i;
    uint16_t h;
    int c;
    union REGS r;
    uint32_t t;
    uint8_t rec[8];
    int look = argc > 1 ? atoi(argv[1]) : 0;     /* (the picture to look at: SCR.BIN) */
    static uint8_t line[320];
#ifndef DOS_VGA
    eng_init(argc < 3);         /* (ENGCGA 0 N: as if there were no memory to spare) */
#endif
    in = fopen("ORD.BIN", "rb");
    out = fopen("SUM.BIN", "wb");
    bands = fopen("BAND.BIN", "wb");
    if (!in || !out)
        return 1;
    r.w.ax = MODE;
    int86(0x10, &r, &r);
    outp(0x43, 0x34);           /* (mode 2: its count is a clock) */
    outp(0x40, 0);
    outp(0x40, 0);
    while ((c = getc(in)) != EOF)
        switch (c) {
        case 'T':
            road_slices = w();
            for (h = n = 0; n < road_slices; ++n) {
                track[n] = b();
                head[n] = h;
                h += ((track[n] & 15) - 7) * 256;
            }
            e_things = b();
            for (n = 0; n < e_things; ++n)
                for (i = 0; i < 4; ++i)
                    things[n][i] = b();
#ifdef DOS_VGA
            e_dusk = b() == 1;
#else
            eng_theme(b());
#endif
            e_track = track;
#ifdef DOS_VGA
            e_head = head;
#endif
            break;
        case 'H':
            profile();
            break;
        case 'B':
            _fmemset(MK_FP(SEG, 0), 0xEE, SIZE);
#ifndef DOS_VGA                 /* (what the engine leaves alone: the words' lines, the banks' last bytes) */
            for (n = 0; n < 2; ++n) {
                _fmemset(MK_FP(SEG, n << 13), 0, 800);
                _fmemset(MK_FP(SEG, (n << 13) + 8000), 0, 192);
            }
#endif
            eng_begin();
            break;
        case 'P':
        case 'Q':
            e_slice = w();
            e_frac = b();
            e_lat = (int8_t)b();
            e_pose = b();
            e_livery = b() << 1;
            e_lit = b();
            o_n = b();
            for (n = 0; n < o_n; ++n) {
                o_slice_lo[n] = b();
                o_slice_hi[n] = b();
                o_frac_hi[n] = b();
                o_lat[n] = (int8_t)b();
                o_seat[n] = b();
            }
            t = now();
            eng_think();
            eng_draw();
            t = now() - t;
            memset(rec, 0, 8);
            if (c == 'P')
                sum((uint16_t *)rec, SEG, SIZE / 2);
            memcpy(rec + 4, &t, 4);
            fwrite(rec, 1, 8, out);
            for (n = 0; n < dac_n; ++n)
                shown[dac_line[n]] = l_band[dac_line[n]];
            if (c == 'P')
                fwrite(shown, 1, V_PAIRS, bands);
            if (c == 'P' && !look--) {
                FILE *f = fopen("SCR.BIN", "wb");
                for (n = 0; n < SIZE / 320; ++n) {
                    _fmemcpy(line, MK_FP(SEG, n * 320), 320);
                    fwrite(line, 1, 320, f);
                }
                fclose(f);
            }
        }
    fclose(out);
    fclose(bands);
    if (prof) {
        outp(0x43, 0x34);
        outp(0x40, 0);
        outp(0x40, 0);
        _dos_setvect(8, old8);
        out = fopen("PROF.BIN", "wb");
        fwrite(hist, 2, 4096, out);
        fclose(out);
    }
    out = fopen("DONE.TXT", "wb");
    fclose(out);
    r.w.ax = 3;
    int86(0x10, &r, &r);
    return 0;
}
