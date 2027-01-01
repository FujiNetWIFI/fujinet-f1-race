/*
 * nestest.c -- a first build's main: the picture of one place, from the
 * generator's own rows (gen/nes/scene.s), to set the timed loop by.
 */
#include <stdint.h>
#include <string.h>

extern uint8_t t_nt[], t_ys[], t_xs[], t_lo[], t_bank[];
extern const uint8_t scene_nt[], scene_ys[], scene_xs[], scene_lo[], scene_bank[], scene_shift[];
extern const uint8_t tcolours[], tlivery[];
extern uint8_t pal[32];
extern uint8_t disp_mode, shown, sky_shift, pal_new;
#pragma zpsym("disp_mode")
#pragma zpsym("shown")
#pragma zpsym("sky_shift")
#pragma zpsym("pal_new")
void disp_wait(void);

void main(void)
{
    memcpy(t_nt, scene_nt, 56);
    memcpy(t_ys, scene_ys, 56);
    memcpy(t_xs, scene_xs, 56);
    memcpy(t_lo, scene_lo, 56);
    memcpy(t_bank, scene_bank, 56);
    memcpy(pal, tcolours, 16);
    pal[16] = pal[0];           /* the player's car: its livery, black, white */
    pal[17] = tlivery[0];
    pal[18] = tcolours[17];
    pal[19] = tcolours[18];
    pal[29] = tcolours[16];     /* the things beside the road */
    pal[30] = tcolours[17];
    pal[31] = tcolours[18];
    sky_shift = scene_shift[0];
    shown = 0;
    pal_new = 1;
    disp_mode = 2;
    for (;;)
        disp_wait();
}
