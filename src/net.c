/*
 * net.c -- the stream protocol (docs/PROTOCOL.md) over the link (nstrans.h).
 *
 * The server keeps three things for us: the ROOM (who sits where, the
 * settings, the circuit's length and sum), the TABLE (the order) and the
 * MOMENT (the lamps, our clock, the other cars), which it sends some eight
 * times a second while a race is on. Nothing is acknowledged: a moment
 * carries the numbers of the room and the table as they now are, and if
 * ours differ we ask for them again. The circuit comes a piece at a time,
 * as we ask, and is unpacked as it comes (race.h: track_feed). We say what
 * we took from the link (credit) so the server never sends more than the
 * ring holds.
 */
#include <string.h>
#include "game.h"
#include "config.h"
#include "nstrans.h"
#include "plat.h"
#include "race.h"

#define PING_EVERY 300          /* frames between keepalives (each is answered) */
#define DEAD_AFTER 540          /* frames without a frame: the link is gone */
#define ASK_AGAIN  60           /* an unanswered HELLO, action or piece: again */
#define AGAIN_GAP  30           /* frames between asking for the room again */
#define QUIET_SAY  60           /* frames of silence before a quiet credit */
#define PIECE      96           /* bytes of the circuit a frame */
#ifndef PLAT_CAPS
#define PLAT_CAPS  0
#endif
/* what we hold is not what the room now is (one who takes the table only on
 * the boards does not ask for it) */
#define STALE() (snap[G_ROOMREV] != room[R_REV] || (!(PLAT_CAPS & CAP_BOARDS) && snap[G_TABLEREV] != table[0]))

uint8_t room[ROOM_BYTES];
uint8_t table[T_ROWS + SEATS * T_ROW];
uint8_t snap[G_CARS + MAX_CARS * G_CAR];
#if defined(__CC65__)
#pragma bss-name (push, "HIGH")
#endif
uint8_t rooms[MAX_ROOMS][ROOM_REC];
#if defined(__CC65__)
#pragma bss-name (pop)
#endif
uint8_t net_err, net_heard, net_wait, trk_ok, trk_bad;
uint8_t net_bad;                        /* (for the rigs: frames that came spoiled) */

#ifdef TEST_NO_NET
uint8_t net_open(void) { return 0; }
void net_hello(void) {}
uint8_t net_poll(void) { return 0; }
uint8_t net_rooms(void) { return 0; }
void net_act(uint8_t act, uint8_t a, uint16_t b) { (void)act; (void)a; (void)b; }
uint8_t net_frame(uint8_t n) { (void)n; return 0; }
uint8_t net_upkeep(uint8_t frames) { (void)frames; return 0; }
void net_close(void) {}
#else
static uint8_t link, joined, seq, again_hold;
uint8_t net_credited;
#define credited net_credited
static uint8_t room_n, room_have;
static uint16_t quiet, q_ping;
static uint8_t q_ask, q_act, q_trk, said_quiet;
static uint8_t last_act[5];
static uint16_t trk_len, trk_sum, trk_have;
static uint8_t trk_s1, trk_s2, trk_asked;
#ifndef NST_SEND
static uint8_t raw[24];
#endif

/* a + b, mod 255, with no division (256 is 1, mod 255) */
static uint8_t add255(uint8_t a, uint8_t b)
{
    a += b;
    if (a < b)
        ++a;
    return a == 255 ? 0 : a;
}

/* A frame: COBS of type, payload, Fletcher-16; then 0. */
#if defined(NST_MAILBOX)
/* A cartridge's mailbox is worked a step at a time, by whoever has the
 * link: what is queued goes only then. So a frame that finds no room
 * waits with a step a frame (ns_idle); and while the race's own loop has
 * the link (net_racing, to the next net_poll) it does not wait at all:
 * there the mailbox may be holding bytes that only the race's loop takes
 * apart, and the wait was a second of no race. What is sent in a race is
 * sent again in its turn. 1: it went (it is queued). */
static uint8_t no_wait;
void net_racing(void)
{
    no_wait = 1;
}

static uint8_t send(uint8_t type, const uint8_t *p, uint8_t n)
{
    uint8_t tries;
    nst_tbuf[0] = type;
    memcpy(nst_tbuf + 1, p, n);
    for (tries = no_wait ? 0 : 60; !nst_send(n + 1); --tries) {     /* (no room: the link is sending) */
        if (!tries)
            return 0;
        frame_wait();
        ns_idle();
    }
    return 1;
}
#elif defined(NST_SEND)
static void send(uint8_t type, const uint8_t *p, uint8_t n)
{
    uint8_t tries;
    nst_tbuf[0] = type;
    memcpy(nst_tbuf + 1, p, n);
    for (tries = 60; !nst_send(n + 1) && tries; --tries)    /* (no room: the link is sending) */
        frame_wait();
}
#else
static void send(uint8_t type, const uint8_t *p, uint8_t n)
{
    uint8_t s1 = 0, s2 = 0, i, from = 0;
    raw[0] = type;
    memcpy(raw + 1, p, n);
    ++n;
    for (i = 0; i < n; ++i) {
        s1 = add255(s1, raw[i]);
        s2 = add255(s2, s1);
    }
    raw[n++] = s1;
    raw[n++] = s2;
    for (i = 0; i <= n; ++i) {
        if (i == n || raw[i] == 0) {
            nst_put(i - from + 1);
            for (; from < i; ++from)
                nst_put(raw[from]);
            ++from;
        }
    }
    nst_put(0);
}
#endif

static void send_credit(void)
{
    credited = nst_taken;
    send(C_CREDIT, &credited, 1);
}

UI_CODE
uint8_t net_open(void)
{
    if (link)
        return 1;
    joined = 0;
    credited = 0;
    quiet = q_ping = q_ask = 0;
    link = nst_open(srv_host, srv_port);
    return link;
}

static void hello_frame(void)
{
    uint8_t h[22];
    memset(h, 0, sizeof(h));
    h[0] = PROTO_VERSION;
    h[1] = watching ? HELLO_WATCH : 0;
    strncpy((char *)h + 2, srv_table, ROOM_LEN);
    strncpy((char *)h + 2 + ROOM_LEN, my_name, NAME_LEN);
    h[18] = PLAT_ID;
    h[19] = PLAT_CAPS;
    h[20] = MAX_CARS;
    h[21] = SNAP_RATE;
    send(C_HELLO, h, 22);
}

void net_hello(void)
{
    joined = 1;
    net_heard = net_err = net_wait = 0;
    quiet = q_ping = q_ask = 0;
    trk_ok = trk_bad = 0;
    trk_len = trk_have = 0;
    trk_sum = 0xFFFF;
    memset(room, 0, sizeof(room));
    memset(table, 0, sizeof(table));
    memset(snap, 0, sizeof(snap));
    room[R_REV] = table[0] = 0xFF;      /* (not the server's first: it sends both anyway) */
    hello_frame();
}

UI_CODE_END
static void drop(void)
{
    nst_close();
    link = joined = 0;
}

/* the next piece of the circuit */
static void ask_piece(void)
{
    uint8_t m[3];
    m[0] = (uint8_t)trk_have;
    m[1] = trk_have >> 8;
    m[2] = PIECE;
    send(C_TRACK, m, 3);
    trk_asked = 1;
    q_trk = 0;
}

/* one frame, in nst_buf (n bytes: type, payload) */
uint8_t net_frame(uint8_t n)
{
    uint8_t *p = nst_buf + 1;
    uint8_t i, len;
    --n;                                /* the payload's bytes */
    switch (nst_buf[0]) {
    case S_WELCOME:
        net_heard = 1;
        break;
    case S_ERROR:
        net_err = p[0];
        return NET_ERROR;
    case S_ROOMS:
        if (n >= 2 + ROOM_REC && p[0] < MAX_ROOMS) {
            memcpy(rooms[p[0]], p + 2, ROOM_REC);
            room_have |= 1 << p[0];
        }
        if (n >= 2)
            room_n = p[1] > MAX_ROOMS ? MAX_ROOMS : p[1];
        break;
    case S_ROOM:
        if (n < ROOM_BYTES || !joined)
            break;
        memcpy(room, p, ROOM_BYTES);
        net_heard = 1;
        my_seat = room[R_YOU];
        if (room[R_ACK] == seq)
            net_wait = 0;
        if (ROOM16(R_TRACKLEN) != trk_len || ROOM16(R_TRACKSUM) != trk_sum) {
            trk_len = ROOM16(R_TRACKLEN);       /* another circuit: from its start */
            trk_sum = ROOM16(R_TRACKSUM);
            trk_have = 0;
            trk_s1 = trk_s2 = 0;
            trk_ok = trk_bad = 0;
            track_begin();
            ask_piece();
        }
        return NET_ROOM;
    case S_TABLE:
        if (n < T_ROWS || p[2] > SEATS || n < T_ROWS + p[2] * T_ROW)
            break;
        memcpy(table, p, T_ROWS + p[2] * T_ROW);
        return NET_TABLE;
    case S_TRACK:
        if (n < 2 || trk_ok || LE16(p) != trk_have)
            break;
        n -= 2;
        p += 2;
        if (trk_have + n > trk_len)
            break;
        for (i = 0; i < n; ++i) {
            trk_s1 = add255(trk_s1, p[i]);
            trk_s2 = add255(trk_s2, trk_s1);
        }
        track_feed(p, n);
        trk_have += n;
        if (trk_have < trk_len) {
            ask_piece();
        } else if ((trk_s1 | W16(trk_s2) << 8) != trk_sum) {
            trk_have = 0;               /* spoiled on the way: again */
            trk_s1 = trk_s2 = 0;
            track_begin();
            ask_piece();
        } else {
            trk_asked = 0;
            if (track_end())
                trk_ok = 1;
            else
                trk_bad = 1;
        }
        break;
    case S_SNAP:
        if (n < G_CARS || !joined)
            break;
        len = p[G_NCARS];
        if (len > MAX_CARS)
            len = p[G_NCARS] = MAX_CARS;
        if (n < G_CARS + len * G_CAR)
            break;
        memcpy(snap, p, G_CARS + len * G_CAR);
        return NET_SNAP;
    }
    return 0;
}

uint8_t net_poll(void)
{
    uint8_t n, r = 0;
#ifdef NST_MAILBOX
    no_wait = 0;
#endif
    if (!link)
        return NET_LOST;
#ifdef NST_POLL
    nst_poll();
#endif
    while ((n = nst_frame()) != 0) {
        quiet = q_ping = 0;
        said_quiet = 0;
        if (n == 255) {
            ++net_bad;
            continue;
        }
        r |= net_frame(n);
        if (r & NET_ERROR)
            return r;
    }
    if ((uint8_t)(nst_taken - credited) >= 48)
        send_credit();
    /* what we hold is not what the room now is: ask for it again */
    if ((r & NET_SNAP) && !again_hold && STALE()) {
        send(C_AGAIN, 0, 0);
        again_hold = AGAIN_GAP;
    }
    return r | net_upkeep(1);
}

/* The link's housekeeping, `frames` frames since the last. */
uint8_t net_upkeep(uint8_t frames)
{
    if (!link)
        return NET_LOST;
    if (nst_lost()) {
        drop();
        return NET_LOST;
    }
    if (nst_garbled())
        ++net_bad;
    again_hold = again_hold > frames ? again_hold - frames : 0;
#ifdef NST_MAILBOX
    if (frames > 1)
        no_wait = 1;
#endif
    if (frames > 1) {                   /* (the race's loop: it takes the frames itself) */
        if (run_heard) {
            run_heard = 0;
            quiet = q_ping = 0;
            said_quiet = 0;
        }
        if (!again_hold && STALE()) {
            send(C_AGAIN, 0, 0);
            again_hold = AGAIN_GAP;
        }
    }
    quiet += frames;
    /* Nothing for a second: say so. A byte lost on the way was counted by
     * the server and never by us; told the link is quiet, the server takes
     * our count for its own (or the window would stay that much smaller). */
    if (quiet >= QUIET_SAY && !said_quiet) {
        uint8_t c[2];
#ifdef NST_MAILBOX
        c[0] = nst_taken;
        c[1] = 1;
        if (send(C_CREDIT, c, 2)) {     /* (not sent: said at the next turn) */
            said_quiet = 1;
            credited = c[0];
        }
#else
        said_quiet = 1;
        c[0] = credited = nst_taken;
        c[1] = 1;
        send(C_CREDIT, c, 2);
#endif
    }
    if ((q_ping += frames) >= PING_EVERY) {
        q_ping = 0;
        send(C_PING, 0, 0);
    }
    if (joined && !net_heard && (q_ask += frames) >= ASK_AGAIN) {
        q_ask = 0;
        hello_frame();
    }
    if (net_wait && (q_act += frames) >= ASK_AGAIN) {   /* our action was lost, or its answer */
        q_act = 0;                                      /* (the server knows it by its seq) */
        send(C_ACTION, last_act, 5);
    }
    if (trk_asked && (q_trk += frames) >= ASK_AGAIN)    /* a piece was lost */
        ask_piece();
    if (quiet > DEAD_AFTER) {
        drop();
        return NET_LOST;
    }
    return 0;
}

#ifdef ATARI48                  /* (start-up, or the lobby's: in the overlay) */
#pragma code-name (push, "OVLCODE")
#pragma rodata-name (push, "OVLRODATA")
#endif
UI_CODE
/* The room list (blocking): asked again until it comes. */
uint8_t net_rooms(void)
{
    uint16_t t;
    uint8_t want;
    if (!net_open())
        return 0;
    room_n = 0xFF;
    room_have = 0;
    for (t = 0; t < 600; ++t) {
        if (room_n == 0xFF && t % ASK_AGAIN == 0)
            send(C_ROOMS, 0, 0);
        frame_wait();
        if (net_poll() & NET_LOST)
            return 0;
        if (room_n != 0xFF) {
            want = (uint8_t)((1 << room_n) - 1);
            if ((room_have & want) == want)
                return room_n;
        }
    }
    return 0;
}

#ifdef ATARI48
#pragma rodata-name (pop)
#pragma code-name (pop)
#endif
void net_act(uint8_t act, uint8_t a, uint16_t b)
{
    if (++seq == 0)
        seq = 1;
    last_act[0] = seq;
    last_act[1] = act;
    last_act[2] = a;
    last_act[3] = (uint8_t)b;
    last_act[4] = b >> 8;
    q_act = 0;
    net_wait = 1;
    send(C_ACTION, last_act, 5);
}

UI_CODE_END
void net_close(void)
{
    if (link) {
        if (joined)
            send(C_BYE, 0, 0);
        drop();
    }
}
#endif
