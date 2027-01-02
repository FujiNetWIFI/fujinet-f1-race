/*
 * gs.h -- what the IIgs's assembly gives its C: the engine that draws
 * (engine.s, the 65816 in bank 1), the clock and the switches (low.s). The
 * C runs in emulation mode in bank 0, as every Apple II's does; gs_call
 * goes over to the engine.
 */
#ifndef GS_H
#define GS_H

#include <stdint.h>

/* the engine's calls (engine.s's table: twice the number) */
enum { GS_THINK = 0, GS_DRAW = 2, GS_RACE_ON = 4, GS_PAINT_OWN = 6, GS_CELLS = 8, GS_TEXT_ON = 10,
       GS_WIPE = 12, GS_DARK = 14, GS_REDO = 16, GS_LIT = 18 };
void __fastcall__ gs_call(uint8_t what);

/* what goes with a call: the engine's direct page (gs.inc) */
#define GP(at)  (*(uint16_t *)(0x2000 + (at)))
#define gp_t    GP(0x20)
#define gp_n    GP(0x22)
#define gp_x    GP(0x24)
#define gp_y    GP(0x26)
#define gp_ink  GP(0x28)
#define gp_paper GP(0x2A)
#define gp_own  GP(0x9A)

/* low.s */
void gs_setup(void);
void gs_on(void);               /* Super Hi-Res shows, black round it */
void gs_off(void);              /* ...and the machine as it was */
void text_on(void);
void clk_init(void);
void frame_tick(void);
uint8_t vbl_pal(void);
void joy_read(void);
extern uint8_t clk_pal;
extern uint8_t joy_x, joy_y, btn_latch, btn_use[2];
#pragma zpsym ("joy_x")
#pragma zpsym ("joy_y")
#pragma zpsym ("btn_latch")
#pragma zpsym ("btn_use")
/* input.c: a stick was there at start-up, and where it rests */
extern uint8_t joy_on, joy_cx, joy_cy;
/* scr.c: what the screen is set for: 0 nothing, 1 words, 2 the race */
extern uint8_t gs_shows;
/* run.s */
void run_init(void);
void run_pose(void);

/* the race's two rows of words: a glyph a cell (cmd/gsgen: a character less
 * 32; then these) */
#define HUDROW  ((uint8_t *)0x2500)
#define G_DARK  64              /* the lamps */
#define G_RED   65
#define G_GREEN 66
#define G_REVS  67
#define G_YEL   72              /* the clock's digits, ' and ", TIME */
#define G_FLAG  88

#endif
