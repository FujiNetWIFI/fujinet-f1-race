/*
 * a2.h -- what the Apple II's assembly gives its C: the engine that draws
 * (engine.s), the clock and the switches (low.s).
 */
#ifndef A2_H
#define A2_H

#include <stdint.h>

/* engine.s */
void eng_reset(void);           /* a new circuit */
void eng_enter(void);           /* the race's screen made (it shows) */
void eng_draw(void);
extern uint8_t eng_seat, eng_theme;
extern uint8_t hud_new[2];      /* a row of the words has changed: a bit a page */

/* the race's two rows of words: a glyph a cell (look/apple2.go: a character
 * less 32; then these) */
extern uint8_t hudrow[];
#define HUDROW  hudrow
#define HUD_NEW() (hud_new[0] = hud_new[1] = 3)
#define G_DARK  64              /* the lamps */
#define G_RED   65
#define G_GREEN 66
#define G_REVS  67

/* low.s */
void text_on(void);             /* the 40x24 text page, cleared */
void ui_back(void);             /* the screens' code, where the picture was */
void clk_setup(void);           /* which clock there is */
void frame_tick(void);
uint8_t vbl_pal(void);
void joy_read(void);
void jiffy(void);
extern uint8_t clk_pal, clk_mode, machine;      /* machine: 0 a II or II+, 1 a //e, 2 a //c */
extern uint8_t joy_x, joy_y, btn_latch, btn_use[2];
#pragma zpsym ("joy_x")
#pragma zpsym ("joy_y")
#pragma zpsym ("btn_latch")
#pragma zpsym ("btn_use")
/* input.c: a stick was there at start-up, and where it rests */
extern uint8_t joy_on, joy_cx, joy_cy;
/* run.s */
void run_init(void);
void run_pose(void);
/* txt.s */
void __fastcall__ txt_put(const char *s);
extern uint8_t *txt_dst;
extern uint8_t txt_max, txt_inv;
#pragma zpsym ("txt_dst")
#pragma zpsym ("txt_max")
#pragma zpsym ("txt_inv")

#endif
