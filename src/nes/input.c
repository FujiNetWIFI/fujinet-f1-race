/*
 * input.c -- the NES's pad (the first), and what it is to the screens of
 * words (input.h; the race reads it itself: run.s):
 *
 *   the cross   choose
 *   A           the button
 *   START       RETURN (the name: done)
 *   SELECT      ESC: back, leave
 *
 * The blank reads the pad (crt0.s: pad_now).
 */
#include <stdint.h>
#include "input.h"
#include "plat.h"
#include "nes.h"

uint8_t inp_dir, inp_btn, ev_btn, ev_key;
uint8_t inp_hook, inp_hook_dir, inp_hook_btn, inp_hook_key;

static uint8_t was, btn_prev, btn_latch, key_latch;

void input_init(void)
{
    was = pad_now;
}

void input_poll(void)
{
    uint8_t now = pad_now, dir = 0, btn, down;

    down = now & ~was;
    was = now;
    if (now & PAD_UP)
        dir |= IN_UP;
    if (now & PAD_DOWN)
        dir |= IN_DOWN;
    if (now & PAD_LEFT)
        dir |= IN_LEFT;
    if (now & PAD_RIGHT)
        dir |= IN_RIGHT;
    btn = (now & PAD_A) != 0;
    if (down & PAD_START)
        key_latch = KEY_RETURN;
    if (down & PAD_SELECT)
        key_latch = KEY_ESC;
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
