/*
 * boot.c -- the Apple II's start-up, once (it is among the screens' code:
 * start.s).
 */
#include "plat.h"
#include "scr.h"
#include "input.h"
#include "sound.h"
#include "a2.h"

void plat_init(void)
{
    text_on();
    clk_setup();
    if (machine == 1)
        clk_pal = vbl_pal();
    snd_init();
    input_init();
    scr_init();
}
