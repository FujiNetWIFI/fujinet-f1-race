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
extern uint8_t disp_mode, shown, sky_shift, pal_new, made;
#pragma zpsym("disp_mode")
#pragma zpsym("shown")
#pragma zpsym("sky_shift")
#pragma zpsym("pal_new")
#pragma zpsym("made")
extern uint8_t pal[32];
extern volatile uint16_t nes_frames;
void disp_wait(void);

#endif
