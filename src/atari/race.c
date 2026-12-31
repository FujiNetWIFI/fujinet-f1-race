/*
 * race.c -- the race's screen on the Atari: the circuit unpacked a byte a
 * slice for road.s and car.s, the stick, the words over the picture.
 */
#include <string.h>
#include "race.h"
#include "atari.h"
#include "plat.h"
#include "input.h"
#include "scr.h"

/* road.s */
void road_init(void);
void road_sync(void);
void road_draw(void);
void __fastcall__ road_theme(uint8_t n);
void road_reset(void);
extern uint8_t road_shift;
uint8_t race_ticks(void);       /* dsp.s */
/* sprites.s */
void __fastcall__ own_put(uint8_t pose);
void __fastcall__ own_colour(uint8_t livery);
/* dsp.s */
extern uint8_t dsp_dma, dsp_mode;
extern uint8_t pm_x[8], pm_col[4], pm_size[4], pm_sizem;

#define TRACK ((uint8_t *)TRACK_ADDR)
#define HUDROW ((uint8_t *)HUD_ADDR)

uint8_t track_theme;
char track_name[13];
uint8_t race_hold;              /* (a rig's: 1 and the car stands where it is put) */
uint16_t race_drawn;            /* frames made (the rigs count them against the display's) */

/* The circuit's bytes: a head of 20, then its runs (slices, bend, rise). A
 * slice here is one byte: the bend + 7 in its low four bits, the rise + 7
 * in its high. */
uint8_t track_load(const uint8_t *blob, uint16_t len)
{
    uint16_t at = 0;
    uint8_t runs, n, k, v;
    const uint8_t *p;
    if (len < 20 || blob[0] != 1)
        return 0;
    road_slices = blob[2] | (uint16_t)blob[3] << 8;
    if (road_slices > TRACK_MAX || len < 20 + 3 * (uint16_t)blob[4])
        return 0;
    track_theme = blob[1];
    memcpy(track_name, blob + 8, 12);
    track_name[12] = 0;
    runs = blob[4];
    p = blob + 20;
    for (n = 0; n < runs; ++n, p += 3) {
        v = (uint8_t)(p[1] + 7) | (uint8_t)(p[2] + 7) << 4;
        for (k = p[0]; k; --k) {
            if (at >= road_slices)
                return 0;
            TRACK[at++] = v;
        }
    }
    if (at != road_slices)
        return 0;
    memcpy(TRACK + at, TRACK, VIEW_AHEAD);      /* (a row never looks round the table's end) */
    road_theme(track_theme);
    road_reset();
    return 1;
}

void race_init(void)
{
    road_init();
}

static uint8_t held, pose;
uint8_t race_livery;            /* whose car ours is: the seat */

#define PORTA  (*(volatile uint8_t *)0xD300)
#define TRIG0  (*(volatile uint8_t *)0xD010)

/* The stick: left and right steer, and the wheel comes back by itself; the
 * button brakes, and the throttle is on unless it does; forward is a lower
 * gear, back a higher. (Read here, not through input.c: this is every
 * frame's.) */
static void stick(void)
{
    uint8_t f, dir = ~PORTA & 15;
    in_steer = (dir & IN_LEFT) ? -STEER_MAX : (dir & IN_RIGHT) ? STEER_MAX : 0;
    f = TRIG0 ? DO_GAS : DO_BRAKE;
    if ((dir & IN_UP) && !(held & IN_UP))
        f |= DO_DOWN;
    if ((dir & IN_DOWN) && !(held & IN_DOWN))
        f |= DO_UP;
    held = dir;
    in_flags = f;
}

static void words(uint8_t row, uint8_t col, const char *s)
{
    uint8_t *d = HUDROW + row * 40 + col;
    uint8_t c;
    while ((c = (uint8_t)*s++) != 0)
        *d++ = c < 96 ? c - 32 : c;
}

void race_enter(void)
{
    dsp_dma = 0;
    frame_wait();
    memset(HUDROW, 0, 80);
    words(0, 1, "LAP 1/3");
    words(0, 14, track_name);
    memset((void *)(PMG_ADDR + 0x300), 0, 0x500);   /* missiles, players */
    own_colour(race_livery);
    pose = 1;
    own_put(pose);
    road_reset();
    road_draw();                /* (the screen is off: no beam to wait for) */
    dsp_mode = 1;
    dsp_dma = 0x3E;             /* the picture, players and missiles a line at a time */
}

/* A frame: when the beam has left the road, the stick and the car's steps,
 * then the picture, which is on the screen before the beam is back. */
void race_frame(void)
{
    uint8_t n, p;
    road_sync();
    stick();
    n = race_ticks();
    if (race_hold)
        n = 0;
    while (n) {
        car_step();
        in_flags &= DO_GAS | DO_BRAKE;
        --n;
    }
    p = car_wheel < -8 ? 0 : car_wheel > 8 ? 2 : 1;     /* the car leans into its turns */
    if (p != pose) {
        pose = p;
        own_put(p);
    }
    road_draw();
    ++race_drawn;
}

void race_leave(void)
{
    dsp_dma = 0;
    frame_wait();
    dsp_mode = 0;
}
