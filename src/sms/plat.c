/*
 * plat.c -- the Sega Master System (a FujiNet cartridge): start-up and the
 * 60 Hz clock.
 *
 * The clock is the VDP's frame interrupt (smsint.asm): frame_count in
 * sixtieths of a second (a 50 Hz console counts every fifth frame twice).
 */
#include "sms.h"
#include "plat.h"
#include "sound.h"

static uint16_t seed = 0x1234;

__sfr __at 0xBF VDP_CTRL;

/* the VDP's register reg */
void vdp_reg(uint8_t reg, uint8_t val)
{
    VDP_CTRL = val;
    VDP_CTRL = 0x80 | reg;
}

void plat_init(void)
{
    sms_map_init();             /* slots 0-2; the cartridge's RAM, half 0, in slot 2 */
    sms_ram_ok();
    vdp_reg(1, R1_OFF);         /* the display off, its frame's interrupt on */
    sms_int_init();
    nmi_pal = sms_pal_probe();
    snd_init();
}

/* A console has nowhere to go back to: the title stays. */
void plat_quit(void)
{
}

void frame_wait(void)
{
    uint8_t now;
    seed += frame_count;
    now = *(volatile uint8_t *)&frame_count;
    while (*(volatile uint8_t *)&frame_count == now)
        ;
}

/* Jiffies since this was last asked (six at most): the car's steps. */
uint8_t plat_ticks(void)
{
    static uint16_t was;
    uint16_t d = frame_count - was;
    was += d;
    return d > 6 ? 6 : (uint8_t)d;
}

uint8_t plat_rand(void)
{
    seed ^= seed << 7;
    seed ^= seed >> 9;
    seed ^= seed << 8;
    return (uint8_t)seed;
}

uint8_t plat_hz(void)
{
    return nmi_pal ? 50 : 60;
}
