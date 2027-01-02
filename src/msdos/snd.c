/*
 * snd.c -- the sound (sound.h) on the PC: an AdLib (or a card with its FM
 * chip at 388h) if there is one, else the speaker.
 *
 *   our engine   the pitch is the car's speed as a part of its gear's best:
 *                it climbs through a gear and falls back at a change up, a
 *                quarter of the way each time, so a change is heard as one.
 *                On the AdLib two voices, the second an octave lower and a
 *                little off, louder on the throttle; on the speaker a tone
 *   the tyres    a squeal with the wheel hard over at speed, a hiss off the
 *                road: on the speaker by turns with the engine
 *   the cues     the lamps, the green, a bump, a wreck, the flag, the
 *                screens' own: a list of steps (gen/msdos/cartab.c)
 *
 * snd_tick counts the jiffies gone since the last. What the speaker sounds
 * is put on it by the timer's interrupt (timer.asm), SND_SUB times a jiffy.
 */
#include <conio.h>
#include <i86.h>
#include "plat.h"
#include "race.h"
#include "sound.h"
#include "msdos.h"
#include "cartab.h"

/* what the timer's interrupt puts on the speaker (timer.asm EXTRNs them) */
volatile uint16_t spk_div[2];     /* the voices' divisors, by turns */
volatile uint16_t spk_mask[2];    /* a noise's wander (0: a tone) */
volatile uint8_t spk_n;           /* how many there are; 0: silence */
volatile uint8_t spk_on, mute_all, turn;
uint16_t sounded, rnd = 0xACE1;

static uint8_t adlib, racing, pitch;
static const uint16_t *step;    /* a cue's next (0: it is over) */
static uint8_t left;            /* jiffies left of the one that sounds */
static uint16_t c_div, c_fm;
static uint8_t c_noise, c_loud;
static uint8_t last;            /* frame_count's low byte at the last tick */

/* ---- the AdLib ---- */
enum { V_ENG, V_ENG2, V_TYRE, V_CUE, V_NOISE, VOICES };
static uint8_t b_is[VOICES];    /* each voice's register B0h... */
static uint16_t f_is[VOICES];
static uint8_t vol_is[VOICES];
static const uint8_t op_at[VOICES] = { 0, 1, 2, 8, 9 }; /* (a voice's first operator; its second is 3 on) */

static void fm(uint8_t reg, uint8_t val)
{
    uint8_t n;
    outp(0x388, reg);
    for (n = 6; n; --n)
        inp(0x388);             /* (3.3 us for the chip) */
    outp(0x389, val);
    for (n = 35; n; --n)
        inp(0x388);             /* (23) */
}

/* the FM chip's own way to be found: its timer runs out when told to */
static uint8_t adlib_there(void)
{
    uint8_t a, b;
    uint16_t n;
    fm(4, 0x60);
    fm(4, 0x80);
    a = inp(0x388);
    fm(2, 0xFF);
    fm(4, 0x21);
    for (n = 200; n; --n)
        b = inp(0x388);
    fm(4, 0x60);
    fm(4, 0x80);
    return !(a & 0xE0) && (b & 0xE0) == 0xC0;
}

/* a voice's note (0: none) and how loud, 0 to 63 */
static void voice(uint8_t v, uint16_t note, uint8_t loud)
{
    uint8_t b;
    if (note && vol_is[v] != loud) {
        vol_is[v] = loud;
        fm(0x43 + op_at[v], 63 - loud);
    }
    if (note == f_is[v])
        return;
    if ((uint8_t)note != (uint8_t)f_is[v] && note)
        fm(0xA0 + v, (uint8_t)note);
    f_is[v] = note;
    b = note ? 0x20 | note >> 8 : b_is[v] & 0x1F;
    if (b != b_is[v])
        fm(0xB0 + v, b_is[v] = b);
}

static void adlib_init(void)
{
    /* each voice's two operators: 20h, 40h, 60h, 80h, E0h; then C0h */
    static const uint8_t patch[VOICES][11] = {
        /* the modulator               the carrier */
        { 0x21, 0x12, 0xF0, 0x0F, 2,  0x21, 0x3F, 0xF0, 0x0F, 0,  0x0C },
        { 0x21, 0x16, 0xF0, 0x0F, 2,  0x21, 0x3F, 0xF0, 0x0F, 0,  0x0A },
        { 0x22, 0x18, 0xF0, 0x0F, 0,  0x21, 0x3F, 0xF0, 0x0F, 0,  0x0E },
        { 0x21, 0x20, 0xF0, 0x0F, 0,  0x21, 0x3F, 0xF0, 0x0F, 0,  0x06 },
        { 0x2E, 0x00, 0xF0, 0x0F, 3,  0x20, 0x3F, 0xF0, 0x0F, 0,  0x0E },
    };
    uint8_t v, k, o;
    uint16_t n;
    for (n = 0; n < 9; ++n)
        fm(0xB0 + (uint8_t)n, 0);
    fm(1, 0x20);                /* (the waves can be chosen) */
    fm(8, 0);
    fm(0xBD, 0);
    for (v = 0; v < VOICES; ++v) {
        for (k = 0; k < 2; ++k) {
            const uint8_t *p = patch[v] + 5 * k;
            o = op_at[v] + 3 * k;
            fm(0x20 + o, p[0]);
            fm(0x40 + o, p[1]);
            fm(0x60 + o, p[2]);
            fm(0x80 + o, p[3]);
            fm(0xE0 + o, p[4]);
        }
        fm(0xC0 + v, patch[v][10]);
        b_is[v] = 0;
        f_is[v] = 0;
        vol_is[v] = 0;
    }
}

/* ---- what sounds ---- */
/* the biggest 2^n - 1 not past a divisor: how far a noise of it wanders */
static uint16_t wander(uint16_t d)
{
    uint16_t m;
    for (m = 0xFFFF; m > d; m >>= 1)
        ;
    return m;
}

static void next(void)
{
    if (!step || !*step) {
        step = 0;
        left = 0;
        return;
    }
    left = (uint8_t)step[0];
    c_loud = (uint8_t)step[1];
    c_noise = (uint8_t)step[2];
    c_div = step[3];
    c_fm = step[4];
    step += 5;
}

void snd_init(void)
{
    adlib = adlib_there();
    if (adlib)
        adlib_init();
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
    uint8_t now = (uint8_t)*(volatile uint16_t *)&frame_count, n = now - last, ty = 0, want, k = 0;
    uint16_t d[2], m[2];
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
    }
    if (adlib) {
        want = in_flags & DO_GAS ? 52 : 44;
        voice(V_ENG, racing ? eng_fm[pitch] : 0, want);
        voice(V_ENG2, racing ? eng_fm2[pitch] : 0, want);
        voice(V_TYRE, ty == 1 ? 0x12B0 : 0, 40);
        voice(V_CUE, left && !c_noise ? c_fm : 0, c_loud);
        if (left && c_noise)
            voice(V_NOISE, c_fm, c_loud);
        else
            voice(V_NOISE, ty == 2 ? 0x0D80 : 0, 44);
        return;
    }
    if (left) {
        d[0] = c_div;
        m[0] = c_noise ? wander(c_div) : 0;
        k = 1;
    } else if (racing) {
        d[0] = eng_div[pitch];
        m[0] = 0;
        k = 1;
        if (ty) {
            d[1] = ty == 1 ? 900 : 2400;
            m[1] = ty == 1 ? 63 : 2047;
            k = 2;
        }
    }
    _disable();
    spk_div[0] = d[0];
    spk_mask[0] = m[0];
    spk_div[1] = d[1];
    spk_mask[1] = m[1];
    spk_n = k;
    _enable();
}

/* quitting: silence (the interrupt is unhooked after this) */
void snd_off(void)
{
    uint8_t v;
    _disable();
    spk_n = 0;
    _enable();
    outp(0x61, inp(0x61) & 0xFC);
    spk_on = 0;
    if (adlib)
        for (v = 0; v < 9; ++v)
            fm(0xB0 + v, 0);
}
