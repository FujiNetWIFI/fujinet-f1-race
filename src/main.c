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
        if (r & NET_SNAP)
            phase = snap[G_PHASE] >> 4;
        want = screen_for(phase);
        if (want != shown || (want == S_BOARD && phase != board)) {
            if (shown == S_RACE)
                drive_leave();
            shown = want;
            board = phase;
            switch (want) {
            case S_WAIT:
                wait_enter();
                break;
            case S_RACE:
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

void test_check(void);

int main(void)
{
    uint8_t asked = 0;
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
        if (!play_room())               /* left, or not let in */
            appkey_clear_room();
    }
}
