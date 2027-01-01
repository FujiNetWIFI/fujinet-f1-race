/*
 * nes.h -- where the NES client keeps things (f1-nes.cfg; nes.inc is the
 * assembly's copy). It takes atari.h's place in the files the 6502
 * clients share.
 */
#ifndef NES_H
#define NES_H

#include <stdint.h>

#define TRACK_ADDR  0x7A00
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  64          /* slices past the eye's that the picture may show (gen/nes/tables.inc) */

/* crt0.s */
extern uint8_t disp_mode, pal_new, hud_new, pad_now, nes_region;
#pragma zpsym("disp_mode")
#pragma zpsym("pal_new")
#pragma zpsym("hud_new")
#pragma zpsym("pad_now")
#pragma zpsym("nes_region")
extern uint8_t pal[32];
extern uint8_t hud[64];         /* the words over the race: two rows of tiles */
extern volatile uint16_t nes_frames;
extern volatile uint8_t tick_all;       /* sixtieths of a second */
#pragma zpsym("tick_all")
void disp_wait(void);
void disp_first(void);
#define HUD_ALL 0x80            /* hud_new: every word is written again */
void disp_reset(void);
void disp_race(void);           /* the display off: the tiles and name table B as the race has them, */
void disp_text(void);           /* ...and as the screens of words do */
void __fastcall__ prg_r6(uint8_t bank);

/* the screens of words (scr.c; the blank writes what has changed) */
#define TEXT_ROW 3
extern uint8_t txt[24 * 32], txt_dirty[24], txt_attr[8], txt_adirty[8];
void txt_flush(void);

#define PAD_A      0x80
#define PAD_B      0x40
#define PAD_SELECT 0x20
#define PAD_START  0x10
#define PAD_UP     0x08
#define PAD_DOWN   0x04
#define PAD_LEFT   0x02
#define PAD_RIGHT  0x01
#define TILE(c) ((c) + 32)      /* a letter's tile (gen/nes: the font is at 64) */

#endif
