/*
 * room.c -- the waiting room (who sits where, the host's settings, the
 * circuit) and the board (qualifying's times, the race's result).
 */
#include <string.h>
#include "game.h"
#include "scr.h"
#include "input.h"
#include "plat.h"
#include "sound.h"
#include "race.h"

#ifdef ATARI48                  /* (the waiting room is in the overlay with the lobby's screens: main.c) */
#pragma code-name (push, "OVLCODE")
#pragma rodata-name (push, "OVLRODATA")
#endif
#define ROW_SEATS 3
#define ROW_SET   13
#define ROW_START (ROW_SET + NSETTINGS + 1)
#define ROW_HELP  21
#define ROW_SAY   23

static uint8_t cur;                     /* the host's row: a setting, or NSETTINGS for START */
static uint8_t said;

static const char *const set_name[NSETTINGS] = { "CIRCUIT", "LAPS", "OTHER CARS", "THEIR SKILL", "QUALIFYING" };
static const char *const skill_name[] = { "STEADY", "QUICK", "FAST" };

static uint8_t host(void)
{
    return my_seat < SEATS && (SEAT_FLAGS(my_seat) & SEAT_HOST);
}

static void seat_rows(void)
{
    uint8_t s, f, k;
    char line[LINE_BUF], *p;
    for (s = 0; s < SEATS; ++s) {
        f = SEAT_FLAGS(s);
        scr_row(ROW_SEATS + s, f & SEAT_USED ? PAL_SEAT + s : PAL_DIM);
        scr_clear_row(ROW_SEATS + s);
        p = line;
        *p++ = '1' + s;
        *p++ = ' ';
        if (f & SEAT_USED) {
            for (k = 0; k < NAME_LEN && SEAT_NAME(s)[k]; ++k)
                *p++ = SEAT_NAME(s)[k];
            p = pad(p, line + 12);
            p = add(p, f & SEAT_BOT ? "THE GAME'S" : f & SEAT_HOST ? "THE HOST" : "");
            if (s == my_seat) {
                p = pad(p, line + 24);
                p = add(p, "YOU");
            }
        } else {
            p = add(p, "-");
        }
        *p = 0;
        scr_text(ROW_SEATS + s, 4, line);
    }
}

/* A number the host has changed is his at once, here: the stick held goes
 * on from it without waiting for the server to say so (an action is a
 * round trip, and a far server's a slow one). Until our last action is
 * answered, that setting is as we asked. */
static uint8_t want_set = NONE, want;

static uint16_t setting(uint8_t n)
{
    return net_wait && n == want_set ? want : SETTING(n);
}

static uint8_t set_shown[NSETTINGS];     /* each setting as its row has it */

static void set_row(uint8_t n)
{
    uint16_t v = setting(n);
    char line[LINE_BUF], *p;
    set_shown[n] = (uint8_t)v;
    scr_row(ROW_SET + n, n == cur && host() ? PAL_HILITE : PAL_TEXT);
    scr_clear_row(ROW_SET + n);
    p = pad(add(line, set_name[n]), line + 14);
    switch (n) {
    case SET_TRACK:
#ifdef SCR_NARROW
        p = add(p, trk_ok ? track_name : trk_bad ? "TOO LONG" : "...");
#else
        p = add(p, trk_ok ? track_name : trk_bad ? "TOO LONG A LAP" : "...");
#endif
        break;
    case SET_SKILL:
        p = add(p, skill_name[v < 3 ? v : 0]);
        break;
    case SET_QUALIFY:
#ifdef SCR_NARROW
        p = add(p, v ? "A LAP" : "NONE");
#else
        p = add(p, v ? "A LAP FOR THE GRID" : "NONE");
#endif
        break;
    default:
        p = numstr(p, v);
    }
    scr_text(ROW_SET + n, 4, line);
}

static void set_rows(void)
{
    uint8_t n, h = host();
    for (n = 0; n < NSETTINGS; ++n)
        set_row(n);
    scr_row(ROW_START, h && cur == NSETTINGS ? PAL_HILITE : PAL_TEXT);
    scr_clear_row(ROW_START);
    scr_clear_row(ROW_HELP);
    if (h) {
        centre(ROW_START, "START");
#ifdef SCR_NARROW
        centre(ROW_HELP, TXT_STICK ": CHANGE  " TXT_ESC ": LEAVE");
    } else {
        centre(ROW_HELP, my_seat == NONE ? "WATCHING.  " TXT_ESC ": LEAVE" : "HOST STARTS.  " TXT_ESC ": LEAVE");
#else
        centre(ROW_HELP, TXT_STICK ": PICK, CHANGE     " TXT_ESC ": LEAVE");
    } else {
        centre(ROW_HELP, my_seat == NONE ? "WATCHING.   " TXT_ESC ": LEAVE" : "THE HOST STARTS THE RACE.   " TXT_ESC ": LEAVE");
#endif
    }
}

static uint8_t drawn[ROOM_BYTES];        /* the room as the screen has it */

static void say(const char *s)
{
    scr_clear_row(ROW_SAY);
    centre(ROW_SAY, s);
    said = 120;
}

void wait_enter(void)
{
    char line[LINE_BUF];
    scr_begin();
    scr_row(0, PAL_TITLE);
#ifdef SCR_NARROW
    add(add(line, "FUJINET F1 RACER ROOM "), srv_table);
    scr_text(0, 1, line);
#else
    add(add(line, "FUJINET F1 RACER      ROOM "), srv_table);
    scr_text(0, 2, line);
#endif
    scr_row(ROW_SEATS - 1, PAL_HEAD);
    scr_text(ROW_SEATS - 1, 2, "ON THE GRID");
    scr_row(ROW_SET - 1, PAL_HEAD);
    scr_text(ROW_SET - 1, 2, "THE RACE");
    seat_rows();
    set_rows();
    memcpy(drawn, room, ROOM_BYTES);
    scr_show();
}

/* The room has come again (every action is answered with it): what has
 * changed in it is drawn again, and no more: the seats; the settings. */
void wait_room(void)
{
    uint8_t n;
    if (cur > NSETTINGS)
        cur = 0;
    if (memcmp(drawn + R_SEATS, room + R_SEATS, ROOM_BYTES - R_SEATS) || drawn[R_YOU] != room[R_YOU]) {
        memcpy(drawn, room, ROOM_BYTES);
        seat_rows();
        set_rows();             /* (who the host is may have changed) */
        return;
    }
    for (n = 0; n < NSETTINGS; ++n)
        if (n != SET_TRACK && (uint8_t)setting(n) != set_shown[n])
            set_row(n);
}

void wait_frame(void)
{
    static uint8_t had_trk;
    static const uint8_t most[NSETTINGS] = { 0, 20, 7, 2, 1 };
    static const uint8_t least[NSETTINGS] = { 0, 1, 0, 0, 0 };
    uint8_t was = cur;
    uint16_t v;
    if (said && !--said)
        scr_clear_row(ROW_SAY);
    if ((trk_ok | trk_bad << 1) != had_trk) {   /* the circuit has come: its name */
        had_trk = trk_ok | trk_bad << 1;
        set_rows();
    }
    if (!host()) {
        tick_dir();
        return;
    }
    if (pressed(IN_UP) && cur)
        --cur;
    if (pressed(IN_DOWN) && cur < NSETTINGS)
        ++cur;
    if (cur != was) {
        snd_cue(UI_TICK);
        set_rows();
    }
    if (cur == NSETTINGS) {
        if (ev_btn || ev_key == KEY_RETURN) {
            if (!trk_ok) {
                snd_cue(UI_NO);
#ifdef SCR_NARROW
                say(trk_bad ? "THAT CIRCUIT IS TOO LONG HERE" : "THE CIRCUIT IS STILL COMING");
#else
                say(trk_bad ? "THIS MACHINE CANNOT HOLD THAT CIRCUIT" : "THE CIRCUIT IS STILL COMING");
#endif
            } else {
                want_set = NONE;
                net_act(ACT_START, 0, 0);
                snd_cue(UI_GO);
            }
        }
    } else if (cur == SET_TRACK) {      /* the circuit after this one, or the one before */
        if (!net_wait && (ev_btn || pressed(IN_LEFT) || pressed(IN_RIGHT))) {
            want_set = NONE;
            net_act(ACT_STEP, SET_TRACK, !pressed(IN_LEFT));
            snd_cue(UI_TICK);
        }
    } else {
        v = was = setting(cur);
        if ((pressed(IN_RIGHT) || ev_btn) && v < most[cur])
            ++v;
        else if (pressed(IN_LEFT) && v > least[cur])
            --v;
        else if (ev_btn)                        /* (round to the least) */
            v = least[cur];
        if (v != was) {
            want_set = cur;
            want = v;
            net_act(ACT_SET, cur, v);
            snd_cue(UI_TICK);
            set_row(cur);
        }
    }
    tick_dir();
}

#ifdef ATARI48
#pragma rodata-name (pop)
#pragma code-name (pop)
#endif

/* ---- the board: qualifying's times, the race's result ---- */
static const char *const nth[] = { "1ST", "2ND", "3RD", "4TH", "5TH", "6TH", "7TH", "8TH" };

static uint8_t race;

/* the board's columns: the best lap, the race, YOU */
#ifdef SCR_NARROW
#define B_COL  1
#define B_BEST 13
#define B_RACE 21
#define B_YOU  29
#define B_HEAD_RACE "    DRIVER   BEST    RACE"
#define B_HEAD_LAP  "    DRIVER   THE LAP"
#else
#define B_COL  2
#define B_BEST 15
#define B_RACE 25
#define B_YOU  34
#define B_HEAD_RACE "     DRIVER       BEST LAP  THE RACE"
#define B_HEAD_LAP  "     DRIVER       THE LAP"
#endif

static void board_rows(void)
{
    uint8_t i, k, s, n = table[2];
    const uint8_t *r = table + T_ROWS;
    char line[LINE_BUF], *p;
    for (i = 0; i < SEATS; ++i, r += T_ROW) {
        scr_clear_row(5 + 2 * i);
        if (i >= n) {
            scr_row(5 + 2 * i, PAL_TEXT);
            continue;
        }
        s = r[0] & 7;
        scr_row(5 + 2 * i, PAL_SEAT + s);
        p = add(line, nth[i]);
        *p++ = ' ';
#ifndef SCR_NARROW
        *p++ = ' ';
#endif
        for (k = 0; k < NAME_LEN && SEAT_NAME(s)[k]; ++k)
            *p++ = SEAT_NAME(s)[k];
        p = pad(p, line + B_BEST);
        p = addtime(p, r + 2);                  /* the best lap */
        p = pad(p, line + B_RACE);
        if (race) {
            if (r[0] & 0x80)
                p = addtime(p, r + 5);
            else
                p = addnum(p, "LAP ", r[1] + 1);
        }
        if (s == my_seat) {
            p = pad(p, line + B_YOU);
#ifdef SCR_NARROW
            p = add(p, "<");    /* (no room for the word) */
#else
            p = add(p, "YOU");
#endif
        }
        scr_text(5 + 2 * i, B_COL, line);
    }
}

void board_enter(uint8_t r)
{
    race = r;
    scr_begin();
    scr_row(1, PAL_TITLE);
    centre(1, race ? "THE RESULT" : "QUALIFYING");
    scr_row(3, PAL_HEAD);
    scr_text(3, B_COL, race ? B_HEAD_RACE : B_HEAD_LAP);
    board_rows();
    centre(22, race ? "BACK TO THE ROOM IN A MOMENT" : "TO THE GRID IN A MOMENT");
    scr_show();
}

void board_table(void)
{
    board_rows();
}

void board_frame(void)
{
    tick_dir();
}
