/*
 * input.c -- the Master System's control pad 1 (port DCh), its Pause button
 * (the Z80's NMI: z88dk's crt0 flips pause_flag) and the first console's
 * Reset (port DDh), as what they are to the screens of words (input.h; the
 * race reads the pad itself: run.c):
 *
 *   the cross         choose
 *   1                 the button
 *   Pause             RETURN (the name: done)
 *   2 held + Pause    ESC: back, leave
 *   Reset             ESC
 */
#include <stdint.h>
#include "input.h"
#include "plat.h"
#include "sms.h"

__sfr __at 0xDC PAD_A;          /* 0 = down: up down left right 1 2 */
__sfr __at 0xDD PAD_B;          /* bit 4: Reset, 0 = down */
#define J_1     0x10
#define J_2     0x20
#define J_RESET 0x10

extern volatile uint8_t pause_flag;     /* crt0 */

uint8_t inp_dir, inp_btn, ev_btn, ev_key;
uint8_t inp_hook, inp_hook_dir, inp_hook_btn, inp_hook_key;

static uint8_t prev_r, pause_seen, btn_prev, btn_latch, key_latch;

void input_init(void)
{
    prev_r = ~PAD_B & J_RESET;
    pause_seen = pause_flag;
}

void input_poll(void)
{
    uint8_t now = ~PAD_A, reset = ~PAD_B & J_RESET, pause = pause_flag;
    uint8_t dir = now & 15, btn = (now & J_1) != 0;     /* (the port's order is IN_'s) */

    if (pause != pause_seen) {
        pause_seen = pause;
        key_latch = now & J_2 ? KEY_ESC : KEY_RETURN;
    }
    if (reset && !prev_r)
        key_latch = KEY_ESC;
    prev_r = reset;
    if (inp_hook) {
        dir = inp_hook_dir;
        btn = inp_hook_btn;
        if (inp_hook_key) {
            key_latch = inp_hook_key;
            inp_hook_key = 0;
        }
    }
    inp_dir = dir;
    inp_btn = btn;
    if (btn && !btn_prev)
        btn_latch = 1;
    btn_prev = btn;
}

void input_take(void)
{
    ev_btn = btn_latch;
    btn_latch = 0;
    ev_key = key_latch;
    key_latch = KEY_NONE;
}
