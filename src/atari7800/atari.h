/*
 * atari.h -- where the 7800 client keeps things (f1-a78.cfg; hw78.inc is
 * the assembly's copy). Named as the Atari's, whose place it takes in the
 * files the two share.
 */
#ifndef ATARI_H
#define ATARI_H

#include <stdint.h>

#define TEXT_ADDR   0x1800
#define HUD_ADDR    (TEXT_ADDR + 960)
#define TXDL_ADDR   (HUD_ADDR + 80)     /* the text rows' lists, 12 bytes each */
#define HUDDL_ADDR  (TXDL_ADDR + 288)   /* the race's words' lists: two of 24 */
#define TRACK_ADDR  0x6E00
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  55          /* slices past the eye's that the picture may show (gen/atari7800/tables.inc) */

#define POKEY_RANDOM (*(volatile uint8_t *)0x045A)
#define POKEY_AUDCTL (*(volatile uint8_t *)0x0458)
#define POKEY_SKCTL  (*(volatile uint8_t *)0x045F)
#define P0C2 (*(volatile uint8_t *)0x22)        /* (MARIA's, not the TIA's: $20 and up) */
#define P1C2 (*(volatile uint8_t *)0x26)
#define P2C2 (*(volatile uint8_t *)0x2A)
#define P3C2 (*(volatile uint8_t *)0x2E)
#define CHARBASE (*(volatile uint8_t *)0x34)

/* dsp.s */
extern uint8_t dsp_pal, rw_bg[], bordc, hudc[4];
extern volatile uint8_t dsp_ticks;
void __fastcall__ dsp_mode(uint8_t mode);       /* 0 blank, 1 the text screen, 2 the race */
void dsp_vwait(void);
void dsp_detect(void);

#endif
