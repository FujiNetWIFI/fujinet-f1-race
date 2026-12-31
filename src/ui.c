/*
 * ui.c -- the little things every screen of words uses: a frame's tick,
 * messages, numbers.
 */
#include <string.h>
#include "game.h"
#include "scr.h"
#include "input.h"
#include "plat.h"
#include "sound.h"

/* A direction held goes on by itself: after REP_AFTER frames, every
 * REP_EVERY (ten a second at 60 Hz): a list, a number or the name's wheel
 * is not a push for every step. The frames are the clock's, not the turns
 * of a screen's loop (a turn that draws takes more than one). */
#define REP_AFTER 24
#define REP_EVERY 6
static uint8_t prev_dir;
static uint8_t due;             /* frames until it goes on again (0: on this turn) */
static uint8_t at;              /* the clock at the last turn */

void tick(void)
{
    frame_wait();
    input_poll();
    input_take();
}

uint8_t pressed(uint8_t bit)
{
    if (!(inp_dir & bit))
        return 0;
    return !(prev_dir & bit) || !due;
}

void tick_dir(void)
{
    uint8_t d = (uint8_t)frame_count - at;
    at += d;
    if (inp_dir != prev_dir || !inp_dir)
        due = REP_AFTER;
    else if (!due)
        due = REP_EVERY;
    else
        due = d >= due ? 0 : due - d;
    prev_dir = inp_dir;
}

void centre(uint8_t row, const char *s)
{
    uint8_t n = strlen(s);
    scr_text(row, n < SCR_COLS ? (SCR_COLS - n) / 2 : 0, s);
}

char *add(char *p, const char *s)
{
    while (*s)
        *p++ = *s++;
    *p = 0;
    return p;
}

/* v in decimal at out; returns the end (a 0 there) */
char *numstr(char *out, uint16_t v)
{
    char b[6], *q = b + 5;
    *q = 0;
    do {
        *--q = '0' + v % 10;
        v /= 10;
    } while (v);
    return add(out, q);
}

char *addnum(char *p, const char *s, uint16_t v)
{
    return numstr(add(p, s), v);
}

char *pad(char *p, char *end)
{
    while (p < end)
        *p++ = ' ';
    *p = 0;
    return p;
}

/* three bytes of hundredths of a second, as M'SS"CC (0: dashes) */
char *addtime(char *p, const uint8_t *t)
{
    uint16_t lo = t[0] | W16(t[1]) << 8, secs = 0;
    uint8_t hi = t[2], cc;
    if (!(lo | hi))
        return add(p, "-'--\"--");
    /* hundredths to seconds and hundredths: 65,536 hundredths are 655 s
     * and 36 over */
    while (hi) {
        --hi;
        secs += 655;
        if (lo >= 65500u) {             /* (lo + 36 would pass 65,535) */
            lo -= 64;
            ++secs;
        }
        lo += 36;
    }
    secs += lo / 100;
    cc = lo % 100;
    p = numstr(p, secs / 60);
    *p++ = '\'';
    lo = secs % 60;
    *p++ = '0' + (uint8_t)lo / 10;
    *p++ = '0' + (uint8_t)lo % 10;
    *p++ = '"';
    *p++ = '0' + cc / 10;
    *p++ = '0' + cc % 10;
    *p = 0;
    return p;
}

void message(const char *a, const char *b, uint8_t frames)
{
    scr_begin();
    scr_row(10, PAL_HEAD);
    scr_row(11, PAL_HEAD);
    scr_row(12, PAL_HEAD);
    centre(10, a);
    centre(12, b);
    scr_show();
    if (!frames) {
        do {
            tick();
        } while (!ev_btn && ev_key == KEY_NONE);
        return;
    }
    while (frames--)
        tick();
}
