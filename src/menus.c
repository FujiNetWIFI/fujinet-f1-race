/*
 * menus.c -- the lobby's screens: the title, the name, the room list, and
 * whether to race or to watch. (On the 48K Atari these and the appkeys are
 * an overlay: they are in memory only while no room is: main.c, ovl.s.)
 */
#include <string.h>
#include "game.h"
#include "scr.h"
#include "input.h"
#include "plat.h"
#include "sound.h"

#ifdef ATARI48
#pragma code-name ("OVLCODE")
#pragma rodata-name ("OVLRODATA")
#endif

void title(void)
{
    uint8_t r;
    scr_begin();
    for (r = 3; r < 8; ++r)
        scr_row(r, PAL_TITLE);
    centre(4, "F U J I N E T   F 1   R A C E R");
    centre(6, "EIGHT DRIVERS, ANY MACHINE");
    centre(10, "A QUALIFYING LAP FOR THE GRID,");
    centre(11, "THEN THE RACE.");
#if defined(__ATARI5200__)
    centre(13, "STICK: STEER.  LOWER BUTTONS: BRAKE.");
    centre(14, "UP: A LOWER GEAR.  DOWN: A HIGHER.");
    centre(15, "#: THE GAS BY HAND (UPPER BUTTONS).");
#elif defined(__ATARI7800__)
    centre(13, "STICK: STEER.  BUTTON 1: BRAKE.");
    centre(14, "UP: A LOWER GEAR.  DOWN: A HIGHER.");
    centre(15, "SELECT: THE GAS BY HAND (BUTTON 2).");
#else
    centre(14, "STICK: STEER.  FIRE: BRAKE.");
    centre(15, "FORWARD: A LOWER GEAR.  BACK: A HIGHER.");
#endif
    centre(17, "CIRCUITS BY EVERYONE: DRAW YOUR OWN.");
    scr_row(20, PAL_HILITE);
    centre(20, "PRESS " TXT_FIRE);
    scr_show();
    do {
        tick();
    } while (!ev_btn && ev_key == KEY_NONE);
    snd_cue(UI_GO);
}

#ifdef NAME_WHEEL
/* no keyboard: a letter wheel. The stick's up and down turn it, right or
   the button takes the letter, left takes one back; START is done. */
static const char wheel[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
#endif

void name_entry(void)
{
    uint8_t n = 0;
#ifdef NAME_WHEEL
    uint8_t w = 0;
    char c[2];
    c[1] = 0;
#endif
    scr_begin();
    scr_row(8, PAL_HEAD);
    centre(8, "WHAT'S YOUR NAME?");
    scr_row(11, PAL_HILITE);
#ifdef NAME_WHEEL
    centre(16, "UP/DOWN: LETTER  " TXT_FIRE ": TAKE IT");
    centre(18, "LEFT: BACK  " TXT_RETURN ": DONE");
#else
    centre(16, "TYPE IT, THEN " TXT_RETURN);
#endif
    scr_show();
    for (;;) {
        scr_clear_row(11);
        scr_text(11, (SCR_COLS - NAME_LEN) / 2, my_name);
#ifdef NAME_WHEEL
        if (n < NAME_LEN) {
            c[0] = wheel[w];
            scr_text(11, (SCR_COLS - NAME_LEN) / 2 + n, c);
        }
#endif
        scr_inverse(11, (SCR_COLS - NAME_LEN) / 2 + n, 1);
        tick();
#ifdef NAME_WHEEL
        ev_key = ev_key == KEY_RETURN || ev_key == 'S' ? KEY_RETURN : KEY_NONE;
        if (ev_key == KEY_RETURN && n)
            break;
        if (pressed(IN_UP))
            w = w ? w - 1 : sizeof(wheel) - 2;
        else if (pressed(IN_DOWN))
            w = w < sizeof(wheel) - 2 ? w + 1 : 0;
        else if ((pressed(IN_RIGHT) || ev_btn) && n < NAME_LEN)
            ev_key = wheel[w];
        else if (pressed(IN_LEFT))
            ev_key = KEY_BACK;
        tick_dir();
#else
        if (ev_key == KEY_RETURN && n)
            break;
#endif
        if (ev_key == KEY_BACK && n)
            my_name[--n] = 0;
        else if (n < NAME_LEN && ((ev_key >= 'A' && ev_key <= 'Z') || (ev_key >= '0' && ev_key <= '9'))) {
            my_name[n++] = ev_key;
            my_name[n] = 0;
            snd_cue(UI_TICK);
        }
    }
    snd_cue(UI_GO);
}

static const char *const phase_name[] = { "WAITING", "QUALIFYING", "QUALIFYING", "QUALIFYING", "ON THE GRID", "RACING", "RACING", "FINISHED" };

/* The rooms: the stick picks, FIRE goes in. 0: no rooms, or ESC. */
uint8_t room_list(void)
{
    uint8_t n, i, k, cur = 0;
    char line[LINE_BUF], *p;
    message("LOOKING FOR", srv_host, 1);
    n = net_rooms();
    if (!n) {
        message("NO ANSWER FROM", srv_host, 0);
        return 0;
    }
    scr_begin();
    scr_row(1, PAL_TITLE);
    centre(1, "PICK A ROOM");
    scr_row(4, PAL_HEAD);
    scr_text(4, 2, "ROOM      CIRCUIT       IN  ");
    centre(22, TXT_STICK ", THEN " TXT_FIRE "     " TXT_ESC ": BACK");
    scr_show();
    for (;;) {
        for (i = 0; i < n; ++i) {
            scr_row(6 + i, i == cur ? PAL_HILITE : PAL_TEXT);
            scr_clear_row(6 + i);
            memset(line, ' ', 26);
            for (k = 0; k < ROOM_LEN && rooms[i][k]; ++k)
                line[k] = rooms[i][k];
            for (k = 0; k < TRACK_NAME && rooms[i][ROOM_LEN + k]; ++k)
                line[10 + k] = rooms[i][ROOM_LEN + k];
            p = numstr(line + 24, rooms[i][ROOM_LEN + TRACK_NAME]);
            p = pad(p, line + 28);
            add(p, phase_name[rooms[i][ROOM_LEN + TRACK_NAME + 1] & 7]);
            scr_text(6 + i, 2, line);
        }
        do {
            tick();
            if (net_poll() & NET_LOST)
                return 0;
            if (ev_key == KEY_ESC)
                return 0;
            if (ev_btn || ev_key == KEY_RETURN) {
                for (k = 0; k < ROOM_LEN && rooms[cur][k]; ++k)
                    srv_table[k] = rooms[cur][k] >= 'A' && rooms[cur][k] <= 'Z' ? rooms[cur][k] + 32 : rooms[cur][k];
                srv_table[k] = 0;
                snd_cue(UI_GO);
                return 1;
            }
            i = cur;
            if (pressed(IN_UP) && cur)
                --cur;
            if (pressed(IN_DOWN) && cur + 1 < n)
                ++cur;
            tick_dir();
        } while (i == cur);
        snd_cue(UI_TICK);
    }
}

/* Going into a room: to race, or to watch? The stick picks, FIRE takes. */
uint8_t ask_play(void)
{
    uint8_t i;
    scr_begin();
    scr_row(5, PAL_TITLE);
    centre(5, "GOING INTO");
    centre(7, srv_table);
    centre(14, TXT_STICK ", THEN " TXT_FIRE);
    centre(16, TXT_ESC ": BACK");
    scr_show();
    for (;;) {
        scr_row(9, watching ? PAL_TEXT : PAL_HILITE);
        centre(9, "RACE");
        scr_row(11, watching ? PAL_HILITE : PAL_TEXT);
        centre(11, "WATCH");
        do {
            tick();
            if (ev_key == KEY_ESC)
                return 0;
            if (ev_btn || ev_key == KEY_RETURN) {
                snd_cue(UI_GO);
                return 1;
            }
            i = pressed(IN_DOWN) || pressed(IN_RIGHT) ? 1 : pressed(IN_UP) || pressed(IN_LEFT) ? 0 : watching;
            tick_dir();
        } while (i == watching);
        watching = i;
        snd_cue(UI_TICK);
    }
}
