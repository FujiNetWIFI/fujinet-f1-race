/*
 * main.c -- FujiNet F1 Racer: a race for up to eight on FujiNet.
 *
 * The appkeys (the lobby's, or our own from last time) say who we are and
 * which room; without them, the title, the name and the list of rooms. In
 * a room the server's phase says which screen to show: the waiting room,
 * the race, the board (qualifying's times, the result). Leaving a room
 * goes back to the rooms.
 */
#include <string.h>
#include "game.h"
#include "scr.h"
#include "input.h"
#include "plat.h"
#include "sound.h"
#include "race.h"

#define JOIN_WAIT 900           /* frames for the room before giving up */

enum { S_NONE, S_WAIT, S_RACE, S_BOARD };

uint8_t my_seat = NONE;
uint8_t watching;

#ifdef ATARI48
/* The 48K build has no room for all of itself at once: the screens of the
 * lobby and the waiting room (menus.c, appkey.c, the first part of room.c)
 * and the road's first strips have the same stretch of memory, by turns,
 * each read again from the disk when it is wanted (src/atari/ovl.s): the
 * strips when a race begins, the screens when the room is waiting again.
 * The stream stands still meanwhile. */
uint8_t __fastcall__ ovl_load(const char *name);
#include "nstrans.h"
static uint8_t ovl_has;         /* 1: the strips are there */

static void overlay(uint8_t race)
{
    if (ovl_has == race)
        return;
    message("ONE MOMENT", "", 1);
    nst_pause();
    while (!ovl_load(race ? "RACE    OVL" : "MENU    OVL")) {
        nst_resume();
        message("THE GAME'S DISK IS NEEDED", "PUT IT BACK, AND PRESS " TXT_FIRE, 0);
        nst_pause();
    }
    nst_resume();
    ovl_has = race;
}
#else
#define overlay(race)
#endif

/* the screen the room's phase means (the race's only when its circuit is here) */
static uint8_t screen_for(uint8_t phase)
{
    switch (phase) {
    case PH_LOBBY:
        return S_WAIT;
    case PH_QDONE:
    case PH_RESULTS:
        return S_BOARD;
    }
    return trk_ok ? S_RACE : S_WAIT;
}

/* Race in srv_table. 1: come back to it (the link dropped); 0: we left, or
 * it would not have us. */
static uint8_t play_room(void)
{
    uint8_t r, ev, shown = S_NONE, want, phase = PH_LOBBY, board = 0xFF;
    uint16_t t = 0;

    message("GOING INTO", srv_table, 1);
    if (!net_open()) {
        message("NO ANSWER FROM", srv_host, 0);
        return 0;
    }
    net_hello();
    for (;;) {
        if (shown == S_RACE) {
            ev_btn = 0;
            ev_key = KEY_NONE;
            r = 0;
            switch (ev = race_run()) {  /* (frames, until there is something to do) */
            case RUN_FRAME:
                r = net_frame(run_len);
                break;
            case RUN_KEY:
                ev_key = KEY_ESC;
                break;
            case RUN_PHASE:
                r = NET_SNAP;
                drive_event(ev);
                break;
            case RUN_TICK:
                r = net_upkeep(64);
                /* fall through */
            default:
                drive_event(ev);
            }
        } else {
            tick();
            r = net_poll();
        }
        if (r & NET_ERROR) {
            if (shown == S_RACE)
                drive_leave();
            net_close();
            message("THE SERVER SAID NO", net_err == ERR_VERSION ? "UPDATE FUJINET F1 RACER" :
                    net_err == ERR_FULL ? "THE ROOM IS FULL" : "NO SUCH ROOM", 0);
            return 0;
        }
        if (r & NET_LOST) {
            if (shown == S_RACE)
                drive_leave();
            message("CONNECTION LOST", "TRYING AGAIN", 120);
            return 1;
        }
        if (ev_key == KEY_ESC) {
            if (shown == S_RACE)
                drive_leave();
            net_close();
            return 0;
        }
        if (!net_heard || room[R_REV] == 0xFF) {
            if (++t > JOIN_WAIT) {
                net_close();
                message("NO ANSWER FROM", srv_host, 0);
                return 0;
            }
            continue;
        }
        if (r & NET_ROOM)
            phase = room[R_PHASE];
        /* (a snapshot of a room that is not the one we hold, its room spoiled
         * on the way, says nothing of the screen: who is in the race is in
         * the room, which is asked for again; to go by the snapshot would
         * be to watch our own race) */
        if ((r & NET_SNAP) && snap[G_ROOMREV] == room[R_REV])
            phase = snap[G_PHASE] >> 4;
        want = screen_for(phase);
        if (want != shown || (want == S_BOARD && phase != board)) {
            if (shown == S_RACE)
                drive_leave();
            shown = want;
            board = phase;
            switch (want) {
            case S_WAIT:
                overlay(0);
                wait_enter();
                break;
            case S_RACE:
                overlay(1);
                net_racing();
                drive_enter();
                break;
            default:
                board_enter(phase == PH_RESULTS);
            }
            continue;
        }
        switch (shown) {
        case S_WAIT:
            if (r & NET_ROOM)
                wait_room();
            wait_frame();
            break;
        case S_RACE:
            break;
        default:
            if (r & (NET_TABLE | NET_ROOM))
                board_table();
            board_frame();
        }
    }
}

int main(void)
{
    uint8_t asked = 0;
#ifdef ATARI48                  /* (the start-up's own code is in the overlay) */
    while (!ovl_load("MENU    OVL"))
        ;
#endif
    plat_init();
    race_init();
    appkey_load();
    if (!my_name[0] || !srv_table[0]) {
        title();
        if (!my_name[0]) {
            name_entry();
            appkey_save_name();
        }
    }
    for (;;) {
        while (!srv_table[0]) {
            asked = 0;
            if (room_list()) {
                net_close();
                appkey_save_room();
            } else {                    /* no rooms, or ESC: the title */
                net_close();
                title();
            }
        }
        if (!asked) {                   /* (once: a link that dropped comes back as it was) */
            if (!ask_play()) {
                appkey_clear_room();
                continue;
            }
            asked = 1;
        }
        while (play_room())             /* (1: the link dropped: back into it) */
            ;
        overlay(0);
        appkey_clear_room();            /* left, or not let in */
    }
}
