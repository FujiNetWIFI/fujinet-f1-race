/*
 * input.c -- the 7800's joystick (the left port) and console switches, and
 * what they are to the screens of words (input.h; the race reads them
 * itself: run.s):
 *
 *   stick               choose
 *   button 1 (left)     the button; a 2600 stick's too
 *   button 2 (right)    RETURN (the name: done)
 *   RESET               ESC: back, leave
 *
 * Two-button mode (CTLSWB bit 2 out, SWCHB 0): the left button is INPT1 bit
 * 7, the right INPT0 bit 7, set while pressed; a 2600 stick's one button
 * shows on INPT4 (bit 7 clear). SWCHA's high nibble is the stick (right,
 * left, down, up; 0 pressed), SWCHB the switches (bit 0 RESET, 1 SELECT; 0
 * pressed). Only RIOT stores: never the TIA (INPTCTRL).
 */
#include <stdint.h>
#include "input.h"
#include "plat.h"

#define SWCHA  (*(volatile uint8_t *)0x0280)
#define CTLSWA (*(volatile uint8_t *)0x0281)
#define SWCHB  (*(volatile uint8_t *)0x0282)
#define CTLSWB (*(volatile uint8_t *)0x0283)
#define INPT0  (*(volatile uint8_t *)0x08)
#define INPT1  (*(volatile uint8_t *)0x09)
#define INPT4  (*(volatile uint8_t *)0x0C)

uint8_t inp_dir, inp_btn, ev_btn, ev_key;
uint8_t inp_hook, inp_hook_dir, inp_hook_btn, inp_hook_key;

#define J_RESET  0x01
#define J_TWO    0x02

static uint8_t was_keys, btn_prev, btn_latch, key_latch;

static uint8_t keys(void)
{
    uint8_t now = ~SWCHB & J_RESET;
    if (INPT0 & 0x80)
        now |= J_TWO;
    return now;
}

void input_init(void)
{
    CTLSWA = 0;                         /* the sticks: inputs */
    CTLSWB = 0x04;                      /* two-button mode */
    SWCHB = 0;
    was_keys = keys();
}

void input_poll(void)
{
    uint8_t now = keys(), dir = (uint8_t)~SWCHA >> 4, btn, down;

    btn = (INPT1 & 0x80) || !(INPT4 & 0x80);
    down = now & ~was_keys;
    was_keys = now;
    if (down & J_TWO)
        key_latch = KEY_RETURN;
    if (down & J_RESET)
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
