/*
 * eng.c -- the picture of the race on a CGA (mode 4), a PCjr or a Tandy
 * 1000 (mode 8): 80 bytes a line, straight on the screen, and only the
 * lines that are not what they were, between the bytes that may not be.
 *
 * The screen's lines are counted from the lowest, 0. A line of road that is
 * not as it was is written straight through: ground, a kerb's piece, tarmac,
 * the other kerb's piece, ground, and its dash. The pieces are ready-made
 * for the circuit (an 8088 is slower at working out what has moved than at
 * writing it). The player's car stays on the screen: the line passes over
 * it, and its tyres turn by the bytes that change (v_turn). A line that a
 * picture stands on, or stood on, or that shows through the player's car, is
 * put together in memory and then copied, so nothing is seen half drawn. The
 * hills and the clouds are bytes made once for the circuit, and copied as
 * they move.
 *
 * Here: what is in sight. enga.asm has the rows of road and the drawing.
 */
#include <string.h>
#include <i86.h>
#include <dos.h>
#include "eng.h"

#define MAX_OBJS (MAX_CARS + V_LOOK)
#define NONE 0x00FF                     /* a span: its first byte, and past its last * 256 */

uint16_t e_slice;
uint8_t e_frac, e_pose, e_livery, e_lit, e_things;
int8_t e_lat;
const uint8_t *e_track;

/* enga.asm's too */
uint16_t eye;
uint8_t eye_f;
uint16_t n_rf[V_TOP], l_rf[LINES];      /* a line's row of road, and its flags: to be, and on the screen */
int16_t n_mid[V_TOP];                   /* the road's middle on it */
int16_t l_mid[V_TOP];                   /* ...and as it was */
uint16_t n_p[LINES], l_p[LINES];        /* the span of its pictures: to be, and on the screen */
uint16_t row_line[V_ROWS];              /* a row's first line (0xFFFF: behind a crest) */
int16_t row_mid[V_ROWS];
uint8_t shift_h, shift_c, whole_h, whole_c;     /* how far the hills and the clouds are, and whether they have moved */
uint8_t pat[2][N_INKS];                 /* the inks' bytes, on the even lines and on the odd */
uint8_t inkt[16][16];                   /* ...a picture's: [ink][0 even, 1 odd] (a run has its ink in its high four bits) */
uint16_t back_seg;                      /* the backdrop's lines, the hills' and then the clouds' (0: there was no memory for them) */
uint8_t back_row[V_BACK];               /* ...or one of them */
uint8_t is_dusk;
uint8_t own_d[3][V_OWNH][V_OWNB];       /* the player's car's bytes, straight, right and left (its tyres' first turn), */
uint8_t own_m[3][V_OWNH][V_OWNB];       /* and what of them is not the car */
uint8_t (*own_pd)[V_OWNB], (*own_pm)[V_OWNB];
const uint16_t *own_s;           /* the player's car's spans, its lowest line's first */
int16_t own_l[V_OWNH], own_r[V_OWNH];   /* ...in pixels */
int16_t all_l[V_OWNH], all_r[V_OWNH];   /* where nothing shows through it */
const uint16_t *own_all;                /* ...in bytes, a span */
uint8_t own_ok[V_OWNH];                 /* the line's tarmac is all there is round it, on the screen */
uint8_t l_a[V_TOP], l_b[V_TOP];         /* a line's ground is up to this byte of it, and from this */
uint16_t own_c[V_OWNH];                 /* ...and what of them has changed */
uint8_t own_new;                        /* 0: it is as it was, 1: its tyres have turned, 2: it is another picture */
const uint8_t *own_turn;                /* (1) what changes */
/* The kerbs' pieces: to the road's left and its right; on the even lines
 * and the odd; by the ground and the kerb (F_BAND + F_KERB); by how wide the
 * kerb is and how far into a byte it begins: how many bytes, and they. */
uint8_t pieces[2][V_PARS][4][V_KERBS * PPB][8];
uint8_t dashes[V_PARS][V_DASHES * PPB][4];   /* the dash's, so too */
struct { uint8_t *at; uint8_t ground, tar; } styles[2][4];      /* a line's pieces and inks, by its ground and kerb */
uint16_t pix_seg;                       /* the pictures' (v_pix is at its beginning) */

typedef struct {
    int16_t x;
    uint16_t line;                      /* its foot's */
    uint16_t at;                        /* its lowest line's place */
    uint16_t h;
    uint8_t ink[4];                     /* a livery's: its body's on the even lines and the odd, its wings' */
    uint8_t row;
} obj;
static obj objs[MAX_OBJS];
obj *order[MAX_OBJS];                   /* the farthest first */
uint16_t obj_n;
static uint16_t head_at, head_is;       /* which way the car points at the beginning of a slice */
static uint8_t pose_is, livery_is = 0xFF;

void back_line(uint8_t l);
#pragma aux back_line "*_" parm [ax] modify [ax bx cx dx es]  /* (a byte is passed as a word) */
void rows(void);
#pragma aux rows "*_" parm [] modify [ax bx cx dx si di es]
void spans(void);
#pragma aux spans "*_" parm [] modify [ax bx cx dx si di es]
void lines(void);
#pragma aux lines "*_" parm [] modify [ax bx cx dx si di es]

/* ---- the backdrop ---- */
#define BITS (8 / PPB)

/* pixels x0 up to x1 of a line of it in an ink (coming round) */
static void dots(uint8_t *line, uint16_t x0, uint16_t x1, uint8_t ink)
{
    uint8_t m;
    for (; x0 < x1; ++x0) {
        m = (uint8_t)(0xFF00 >> BITS) >> (x0 % PPB * BITS);
        line += x0 / PPB;
        *line = *line & ~m | ink & m;
        line -= x0 / PPB;
    }
}

/* pixels from x on of a piece in an ink */
static void from(uint8_t *p, uint8_t x, uint8_t ink)
{
    uint8_t m = 0xFF >> (x % PPB * BITS), n = x / PPB;
    p[n] = p[n] & ~m | ink & m;
    while (++n < 7)
        p[n] = ink;
}

/* a piece: an ink, from pixel x on another, from y on a third */
static void piece(uint8_t *p, uint8_t a, uint8_t x, uint8_t b, uint8_t y, uint8_t c)
{
    uint8_t line[8];
    memset(line, a, 8);
    from(line, x, b);
    from(line, y, c);
    *p = (uint8_t)(y + PPB - 1) / PPB;
    memcpy(p + 1, line, *p);
}

static void kerbs(void)
{
    uint8_t odd, z, k, x, g, c, t;
    for (odd = 0; odd < V_PARS; ++odd) {
        t = pat[odd][INK_R];
        for (z = 0; z < 4; ++z) {
            g = pat[odd][INK_G + (z & 1)];
            c = pat[odd][INK_K + (z >> 1)];
            styles[odd][z].at = pieces[0][odd][z][0];
            styles[odd][z].ground = g;
            styles[odd][z].tar = t;
            for (k = 0; k < V_KERBS; ++k)
                for (x = 0; x < PPB; ++x) {
                    piece(pieces[0][odd][z][k * PPB + x], g, x, c, x + k, t);
                    piece(pieces[1][odd][z][k * PPB + x], t, x, c, x + k, g);
                }
        }
        for (k = 0; k < V_DASHES; ++k)
            for (x = 0; x < PPB; ++x)
                piece(dashes[odd][k * PPB + x], t, x, pat[odd][INK_LINE], x + k, t);
    }
#if V_PARS == 1
    memcpy(styles[1], styles[0], sizeof styles[0]);
#endif
}

/* A line of the backdrop, from its runs: 0 to V_HILLS the hills', then the
 * clouds', the top one first. */
void back_line(uint8_t l)
{
    uint8_t *d = back_row, *inks = pat[(l < V_HILLS ? V_HILLY - V_HILLS + l : V_CLOUDY + l - V_HILLS) & 1];
    const uint8_t *r = v_back + v_back_at[l];
    uint16_t x = 0, b, e;
    uint8_t c, m;
    while (x < V_BACK * PPB) {
        c = inks[r[1]];
        b = x / PPB;
        if (x % PPB) {
            m = 0xFF >> (x % PPB * BITS);
            d[b] = d[b] & ~m | c & m;
            ++b;
        }
        x += r[0];
        r += 2;
        e = (x + PPB - 1) / PPB;
        if (e > b)
            memset(d + b, c, e - b);
    }
}

void eng_init(uint8_t spare)
{
    unsigned seg;
    back_seg = spare && !_dos_allocmem((V_HILLS + V_CLOUDN) * V_BACK / 16, &seg) ? seg : 0;
}

void eng_theme(uint8_t theme)
{
    uint8_t n;
    memcpy(pat, v_pat + 2 * N_INKS * theme, sizeof pat);
    for (n = 0; n < 16; ++n) {
        inkt[n][0] = pat[0][n];
        inkt[n][1] = pat[1][n];
    }
    is_dusk = theme == 1;
    kerbs();
    if (back_seg)
        for (n = 0; n < V_HILLS + V_CLOUDN; ++n) {
            back_line(n);
            _fmemcpy(MK_FP(back_seg, (uint16_t)n * V_BACK), back_row, V_BACK);
        }
}

void eng_begin(void)
{
    uint8_t n;
    livery_is = 0xFF;
    head_at = head_is = 0;
    memset(l_rf, 0xFE, sizeof l_rf);    /* (no line's: each is drawn whole) */
    for (n = 0; n < LINES; ++n)
        n_p[n] = l_p[n] = NONE;
    for (n = 0; n < V_OWNH; ++n)
        own_c[n] = NONE;
    pose_is = 0xFF;
    pix_seg = FP_SEG(v_pix);
}

/* ---- what stands on it ---- */
static void place(uint16_t slice, uint8_t frac, int16_t lat, uint8_t kind, uint8_t last, uint8_t liv)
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
    w = v_size[(uint16_t)kind * V_ROWS + r];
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
    o->h = v_pic_h[p];
    o->at = v_pic_at[p];
    *(uint32_t *)o->ink = *(const uint32_t *)(v_livery + liv);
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
                place(s, 0, side == 0x10 ? -lat : lat, c, V_THINGS, 0);
            }
            if (++i == e_things)
                i = 0;
        }
    }
    for (n = 0; n < o_n; ++n)
        place(o_slice_lo[n] | (uint16_t)o_slice_hi[n] << 8, o_frac_hi[n], o_lat[n], K_CAR, V_ROWS - 1, (o_seat[n] & 7) << 2);
}

/* the player's car's bytes, in its livery */
static void own_make(void)
{
    uint8_t p, j, odd, k, ink;
    uint16_t x, s;
    const uint8_t __far *q;
    for (p = 0; p < 3; ++p)
        for (j = 0; j < V_OWNH; ++j) {
            odd = ~(V_OWNROW + j) & 1;
            s = (uint8_t)v_own_s[p * V_OWNH + j] * PPB;
            memset(own_d[p][j], 0, V_OWNB);
            memset(own_m[p][j], 0xFF, V_OWNB);
            q = v_pix + v_own_at[p] + 2 * j;
            q = v_pix + (q[0] | (uint16_t)q[1] << 8);
            if (q[0] == q[1])
                continue;
            x = W / 2 - V_OWNW / 2 + q[0] - s;
            for (q += 2; (k = *q) != 0; ++q) {
                ink = k >> 4;
                k &= 15;
                if (ink) {
                    dots(own_m[p][j], x, x + k, 0);
                    dots(own_d[p][j], x, x + k, ink == INK_B ? v_livery[(e_livery << 1) + odd]
                         : ink == INK_W ? v_livery[(e_livery << 1) + 2 + odd] : pat[odd][ink]);
                }
                x += k;
            }
        }
}

/* the player's own, over all the rest */
static void own(void)
{
    uint8_t n;
    const uint16_t *s;
    uint16_t a, b;
    if (own_new == 2)
        for (n = 0; n < V_OWNH; ++n)
            own_c[n] = NONE;
    own_new = 0;
    if (e_pose == pose_is && e_livery == livery_is)
        return;
    own_new = 1;
    if (e_livery != livery_is)
        own_make();
    own_turn = v_turn + v_turn_at[e_pose];
    if (pose_is != 0xFF && e_pose == (pose_is ^ 1) && e_livery == livery_is) {
        pose_is = e_pose;
        return;
    }
    own_new = 2;
    s = v_own_s + (e_pose >> 1) * V_OWNH;
    for (n = 0; n < V_OWNH; ++n) {
        a = s[n];
        if (pose_is != 0xFF) {
            b = own_s[n];
            if ((uint8_t)b < (uint8_t)a)
                a = a & 0xFF00 | (uint8_t)b;
            if (b >> 8 > a >> 8)
                a = (uint8_t)a | b & 0xFF00;
        }
        own_c[n] = a;
    }
    for (n = 0; n < V_OWNH; ++n) {
        own_l[n] = (uint8_t)s[n] * PPB;
        own_r[n] = (s[n] >> 8) * PPB;
        b = v_own_all[(e_pose >> 1) * V_OWNH + n];
        all_l[n] = (uint8_t)b * PPB;
        all_r[n] = (b >> 8) * PPB;
    }
    own_s = s;
    own_all = v_own_all + (e_pose >> 1) * V_OWNH;
    own_pd = own_d[e_pose >> 1];
    own_pm = own_m[e_pose >> 1];
    pose_is = e_pose;
    livery_is = e_livery;
}

void eng_think(void)
{
    uint16_t h;
    uint8_t n, c;
    eye = e_slice;
    eye_f = e_frac - (uint8_t)V_OWNUNITS;
    if (e_frac < (uint8_t)V_OWNUNITS)
        eye = (eye ? eye : road_slices) - 1;
    rows();
    if (eye < head_at)                  /* (a lap is done) */
        head_at = head_is = 0;
    for (; head_at < eye; ++head_at)
        head_is += (uint16_t)((e_track[head_at] & 15) - 7) << 8;
    h = head_is + (uint16_t)(((e_track[eye] & 15) - 7) * (int16_t)eye_f);
    n = h >> 7 & (V_BACK - 1);
    whole_h = n != shift_h;
    shift_h = n;
    n = h >> 8 & (V_BACK - 1);
    whole_c = n != shift_c;
    shift_c = n;
    for (n = 0; n < 5; ++n) {
        c = e_lit == 6 ? HUD_GREEN : n < e_lit ? HUD_RED : LAMP_OFF;
        inkt[INK_LAMP + n][0] = inkt[INK_LAMP + n][1] = c;
    }
    sight();
    spans();
    own();
}

void eng_draw(void)
{
    lines();
}
