/*
 * sn.c -- the sound (sound.h) on the PCjr's and the Tandy 1000's SN76496
 * (port C0h): F1JR.EXE's. What sounds, and when, is snd.c's:
 *
 *   our engine   tones 1 and 2, the second a little off the first and
 *                quieter: they beat. The pitch is the car's speed as a part
 *                of its gear's best
 *   the tyres    a squeal: tone 2 high and wandering; off the road: a hiss
 *   the cues     tone 3, or the noise
 *
 * On the PCjr the chip is switched to the sound output (port 61h, bits 5
 * and 6) while the game runs: FujiNet Golf's.
 */
#include <conio.h>
#include <i86.h>
#include "plat.h"
#include "race.h"
#include "sound.h"
#include "msdos.h"
#include "cartab.h"

#define PSG 0xC0

/* the speaker's, which the timer's interrupt looks at (timer.asm): silent */
volatile uint16_t spk_div[2], spk_mask[2];
volatile uint8_t spk_n, spk_on, mute_all, turn;
uint16_t sounded, rnd = 0xACE1;

static uint8_t racing, pitch, last, old61;
static const uint16_t *step;    /* a cue's next (0: it is over) */
static uint8_t left;            /* jiffies left of the one that sounds */
static uint16_t c_per;
static uint8_t c_noise, c_att;
static uint16_t per_is[3];      /* what each voice is, as written */
static uint8_t att_is[4], shape_is;

/* voice v's loudness: 0 the most, 15 none */
static void att(uint8_t v, uint8_t a)
{
    if (att_is[v] == a)
        return;
    att_is[v] = a;
    outp(PSG, 0x90 | v << 5 | a);
}

static void tone(uint8_t v, uint16_t per, uint8_t a)
{
    if (per_is[v] != per) {
        per_is[v] = per;
        outp(PSG, 0x80 | v << 5 | (uint8_t)per & 15);
        outp(PSG, (uint8_t)(per >> 4) & 0x3F);
    }
    att(v, a);
}

/* a hiss: 0 the brightest, to 2 */
static void noise(uint8_t n, uint8_t a)
{
    if (shape_is != n) {        /* (writing it starts its shifting again) */
        shape_is = n;
        outp(PSG, 0xE4 | n);
    }
    att(3, a);
}

static void next(void)
{
    if (!step || !*step) {
        step = 0;
        left = 0;
        return;
    }
    left = (uint8_t)step[0];
    c_att = (uint8_t)(63 - step[1]) >> 2;
    c_noise = (uint8_t)step[2];
    /* (the speaker's divisor to the chip's: 3/32 of it; a noise's to one of its three) */
    c_per = c_noise ? step[3] < 1000 ? 0 : step[3] < 2000 ? 1 : 2 : (uint16_t)((uint32_t)step[3] * 3 >> 5);
    step += 5;
}

void snd_init(void)
{
    uint8_t v;
    for (v = 0; v < 4; ++v) {
        att_is[v] = 0xFF;
        att(v, 15);
    }
    shape_is = 0xFF;
    if (plat_pcjr) {
        old61 = (uint8_t)inp(0x61);
        outp(0x61, old61 & 0x9C | 0x60);
    }
    last = (uint8_t)frame_count;
}

void snd_cue(uint8_t cue)
{
    if (cue >= SND_CUES)
        return;
    step = cue_steps + cue_at[cue];
    next();
}

void snd_race(uint8_t on)
{
    racing = on;
    pitch = 0;
}

/* The tyres: 0 nothing, 1 a squeal, 2 the ground beside the road. */
static uint8_t tyres(void)
{
    int8_t lat = (uint16_t)car_lat >> 8;
    if (car_speed < 1500 || car_wreck)
        return 0;
    if (lat > 64 || lat < -64)
        return 2;
    return car_speed > 7000 && (car_wheel > 28 || car_wheel < -28) ? 1 : 0;
}

void snd_tick(void)
{
    uint8_t now = (uint8_t)*(volatile uint16_t *)&frame_count, n = now - last, ty = 0, want;
    uint16_t per;
    if (!n)
        return;
    last = now;
    while (left && n >= left) {
        n -= left;
        next();
    }
    if (left)
        left -= n;
    if (racing) {
        want = (uint8_t)((uint32_t)car_speed * eng_rise[car_gear] >> 16);
        if (want > ENG_TOP + 4)
            want = ENG_TOP + 4;
        pitch = want > pitch ? pitch + ((want - pitch + 3) >> 2) : pitch - ((pitch - want + 3) >> 2);
        ty = tyres();
        per = (uint16_t)((uint32_t)eng_div[pitch] * 3 >> 6);    /* (an octave over the speaker's) */
        want = in_flags & DO_GAS ? 4 : 7;
        tone(0, per, want);
        if (ty == 1) {
            rnd = rnd * 5 + 77;
            tone(1, 84 + (rnd >> 8 & 7), 7);
        } else
            tone(1, per + (per >> 6) + 1, want + 2);
    } else {
        att(0, 15);
        att(1, 15);
    }
    if (left && !c_noise)
        tone(2, c_per, c_att);
    else
        att(2, 15);
    if (left && c_noise)
        noise((uint8_t)c_per, c_att);
    else if (ty == 2)
        noise(2, 6);
    else
        att(3, 15);
}

/* quitting: silence */
void snd_off(void)
{
    uint8_t v;
    for (v = 0; v < 4; ++v)
        att(v, 15);
    if (plat_pcjr)
        outp(0x61, old61);
}
