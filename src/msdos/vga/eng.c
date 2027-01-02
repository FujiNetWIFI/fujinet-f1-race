/*
 * eng.c -- the picture of the race on a VGA or an MCGA: mode 13h, drawn
 * straight on the screen, and only where it is not what it was.
 *
 * The screen's lines are counted from the lowest, 0. A line's ground and
 * tarmac are colours of its own (V_PAIRS of them), so the bands that come
 * nearer are the palette's work (dac_line, draw.c's): what is drawn of a
 * line of road is its kerbs, its edge lines and its dash where they have
 * moved, and the ground and the road they have left. The hills and the
 * clouds move the same way. A line that another car or a thing stands on,
 * or stood on, is put together in memory between the two ends of them, and
 * then copied, so nothing is ever seen half drawn. The player's own car
 * stays on the screen: what moves, moves round it, and only its tyres are
 * drawn as they turn, until it steers.
 *
 * Here: what is in sight. enga.asm has the rows of road and the drawing.
 */
#include <string.h>
#include <i86.h>
#include <dos.h>
#include "eng.h"

#define W 320
#define H 200
#define LINES (H - V_CLIP)              /* the lines pictures may stand on */
#define SKY 0xFF                        /* a line's row: no road on it */
#define NEW 0xFE                        /* ...: what is there is not known */
#define MAX_OBJS (MAX_CARS + V_LOOK)

uint16_t e_slice;
uint8_t e_frac, e_pose, e_livery, e_lit, e_dusk, e_things;
int8_t e_lat;
const uint8_t *e_track;
uint16_t *e_head;

/* enga.asm's too (it has these numbers of its own) */
uint16_t eye;
uint8_t eye_f;
uint16_t n_rf[V_TOP], l_rf[V_TOP];      /* a line's row of road, and its flags: to be, and on the screen */
int16_t n_mid[V_TOP], l_mid[V_TOP];     /* the road's middle on it */
uint16_t n_dl[3][LINES], n_dr[3][LINES];        /* between these, pictures: those on the left, in the middle, on the right */
uint16_t l_dl[3][LINES], l_dr[3][LINES];
uint8_t pics[LINES];                    /* which of the three there are on a line (bits 0-2), and were (4-6) */
uint8_t l_band[V_PAIRS], dac_line[V_PAIRS], dac_n;
uint16_t row_line[V_ROWS];              /* a row's first line (0xFFFF: behind a crest) */
int16_t row_mid[V_ROWS];
uint16_t shift_h, shift_c, was_h, was_c;        /* how far the hills and the clouds have moved, and had */
uint8_t know_sky, whole_h, whole_c;
int16_t move_h, move_c;
uint16_t own_l[V_OWNH], own_r[V_OWNH], old_l[V_OWNH], old_r[V_OWNH];   /* the player's car on each line, its lowest first */
uint8_t own_hole[V_OWNH];               /* ...there is road to be seen through it */
uint8_t own_new;                        /* 0: it is as it was, 1: its tyres have turned, 2: it is another picture */
uint16_t own_turn;                      /* (1) what changes */
uint8_t inks[8];                        /* the pictures' inks that are looked up: the lamps, a livery's two */

typedef struct {
    int16_t x;
    uint16_t line;                      /* its foot's */
    uint16_t at, base, seg;             /* its lines' places, in the pictures' segment */
    uint16_t h;
    uint8_t ink_b, ink_w, row;
    uint8_t bit;                        /* 1, 2, 4: on the left, in the middle, on the right */
    uint16_t side;                      /* that one's place in the tables of lines */
} obj;
static obj objs[MAX_OBJS + 1];
obj *order[MAX_OBJS + 1];               /* the farthest first */
uint16_t obj_n;
static uint8_t pose_is, livery_is;

void rows(void);
#pragma aux rows "*_" parm [] modify [ax bx cx dx si di es]
void spans(void);
#pragma aux spans "*_" parm [] modify [ax bx cx dx si di es]
void lines(void);
#pragma aux lines "*_" parm [] modify [ax bx cx dx si di es]

void eng_begin(void)
{
    memset(l_rf, NEW, sizeof l_rf);
    memset(l_band, 0xFF, sizeof l_band);
    memset(pics, 0, sizeof pics);
    know_sky = 0;
    pose_is = 0xFF;
}

/* ---- what stands on it ---- */
static void place(uint16_t slice, uint8_t frac, int16_t lat, uint8_t kind, uint8_t last, uint8_t liv, uint8_t where)
{
    uint16_t d = slice - eye, dz, p;
    uint8_t lo, hi, r, w, n;
    int16_t x;
    obj *o;
    if (slice < eye)
        d += road_slices;
    if (frac < eye_f) {
        if (!d)
            return;
        --d;
    }
    if (d > 255)
        return;
    dz = d << 8 | (uint8_t)(frac - eye_f);
    if (dz < v_z[0] || dz > v_z[last])
        return;
    for (lo = 0, hi = V_ROWS - 1; lo < hi;) {   /* the first row no nearer */
        r = (uint8_t)(lo + hi) >> 1;
        if (v_z[r] >= dz)
            hi = r;
        else
            lo = r + 1;
    }
    r = lo;
    w = v_size[kind][r];
    if (w == 0xFF || row_line[r] == 0xFFFF)
        return;
    p = (uint16_t)kind * V_WIDTHS + w;
    w = v_pic_w[p];
    x = row_mid[r] + (int16_t)((int32_t)lat * v_hw[r] >> 6) - (w >> 1);
    if (x <= -(int16_t)w || x >= W)
        return;
    o = &objs[obj_n];
    for (n = obj_n++; n && order[n - 1]->row < r; --n)
        order[n] = order[n - 1];
    order[n] = o;
    o->x = x;
    o->line = row_line[r];
    o->row = r;
    o->bit = 1 << where;
    o->side = where * sizeof n_dl[0];
    o->h = v_pic_h[p];
    o->base = v_pic_seg[kind] ? FP_OFF(v_pix1) : FP_OFF(v_pix0);
    o->at = o->base + v_pic_at[p];
    o->seg = v_pic_seg[kind] ? FP_SEG(v_pix1) : FP_SEG(v_pix0);
    o->ink_b = v_livery[liv];
    o->ink_w = v_livery[liv + 1];
}

/* (race.h) */
extern uint8_t o_n, o_seat[], o_slice_lo[], o_slice_hi[], o_frac_hi[];
extern int8_t o_lat[];
static const uint8_t lat_of[8] = { 98, 124, 98, 174, 98, 0, 0, 0 };     /* by the circuit's kind: track.ThingLat */

static uint8_t first;                   /* the first thing at or past the eye */

static void sight(void)
{
    uint8_t n, i, c;
    uint16_t s, d;
    obj_n = 0;
    if (e_things) {
#define AT(i) (*(const uint16_t *)things[i])
        if (first >= e_things || (first && AT(first - 1) >= eye))
            first = 0;
        while (first < e_things && AT(first) < eye)
            ++first;
        i = first == e_things ? 0 : first;
        for (n = e_things < V_LOOK ? e_things : V_LOOK; n; --n) {
            s = AT(i);
            d = s - eye;
            if (s < eye)
                d += road_slices;
            if (d > 255 || (d && (uint16_t)((d << 8) - eye_f) > v_z[V_THINGS]))
                break;
            c = things[i][3];
            if (c != 0xFF) {
                uint8_t side = things[i][2] & 0x30;
                int16_t lat = side == 0 ? 0 : lat_of[things[i][2] & 7];
                place(s, 0, side == 0x10 ? -lat : lat, c, V_THINGS, 0, side == 0x10 ? 0 : side ? 2 : 1);
            }
            if (++i == e_things)
                i = 0;
        }
    }
    for (n = 0; n < o_n; ++n)
        place(o_slice_lo[n] | (uint16_t)o_slice_hi[n] << 8, o_frac_hi[n], o_lat[n], K_CAR, V_ROWS - 1, (o_seat[n] & 7) << 1, 1);
}

/* the player's own, over all the rest */
static void own(void)
{
    obj *o = &objs[obj_n];
    const uint8_t __far *p;
    const uint8_t __far *q;
    uint8_t j;
    order[obj_n] = o;
    if (e_pose == pose_is && e_livery == livery_is) {
        own_new = 0;
    } else if (pose_is != 0xFF && e_pose == (pose_is ^ 1) && e_livery == livery_is) {
        own_new = 1;
        own_turn = v_turn_at[pose_is];
    } else {
        own_new = 2;
    }
    pose_is = e_pose;
    livery_is = e_livery;
    o->x = W / 2 - V_OWNW / 2;
    o->line = V_OWNROW;
    o->h = V_OWNH;
    o->base = FP_OFF(v_pix0);
    o->at = o->base + v_own_at[e_pose];
    o->seg = FP_SEG(v_pix0);
    o->ink_b = v_livery[e_livery];
    o->ink_w = v_livery[e_livery + 1];
    if (own_new < 2)
        return;
    memcpy(old_l, own_l, sizeof old_l);
    memcpy(old_r, own_r, sizeof old_r);
    p = v_pix0 + v_own_at[e_pose] + 2 * V_OWNH;
    for (j = 0; j < V_OWNH; ++j) {
        p -= 2;
        q = v_pix0 + (p[0] | (uint16_t)p[1] << 8);
        own_l[j] = o->x + q[0];
        own_r[j] = o->x + q[1];
        own_hole[j] = 0;
        for (q += 2; q[0]; q += 2)
            if (!q[1])
                own_hole[j] = 1;
    }
}

/* how far the backdrop has gone, and whether that is too far to be moved */
static int16_t gone(uint16_t now, uint16_t was, uint8_t *whole)
{
    int16_t d = (int16_t)((now - was) << 7) >> 7;
    *whole = !know_sky || d > 90 || d < -90;
    return d;
}

void eng_think(void)
{
    uint16_t h;
    uint8_t n;
    eye = e_slice;
    eye_f = e_frac - (uint8_t)V_OWNUNITS;
    if (e_frac < (uint8_t)V_OWNUNITS)
        eye = (eye ? eye : road_slices) - 1;
    rows();
    h = e_head[eye] + (uint16_t)(((e_track[eye] & 15) - 7) * (int16_t)eye_f);
    was_h = shift_h;
    was_c = shift_c;
    shift_h = h >> 5 & 510;
    shift_c = h >> 6 & 510;
    move_h = gone(shift_h, was_h, &whole_h);
    move_c = gone(shift_c, was_c, &whole_c);
    for (n = 0; n < 5; ++n)
        inks[LAMP0 + n] = e_lit == 6 ? INK_GREEN : n < e_lit ? INK_LIGHT : INK_BLACK;
    sight();
    spans();
    own();
}

void eng_draw(void)
{
    lines();
    know_sky = 1;
}
