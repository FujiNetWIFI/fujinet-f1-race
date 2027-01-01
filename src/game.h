/*
 * game.h -- FujiNet F1 Racer's client, platform neutral: what the server
 * says (net.c: the room, the table, the moment), the screens, the race.
 */
#ifndef GAME_H
#define GAME_H

#include <stdint.h>
#include "proto.h"
#include "scr.h"
#include "plat.h"

#define NONE 0xFF

/* CMOC (the CoCo's compiler) works a byte and a byte out in a byte, where
 * C's rule is an int: W16 widens one of them first. */
#ifdef _CMOC_VERSION_
#define W16(x)      ((uint16_t)(x))
#else
#define W16(x)      (x)
#endif
#ifdef __CC65__                 /* (low byte first, as it is sent) */
#define LE16(p)     (*(const uint16_t *)(p))
#else
#define LE16(p)     ((p)[0] | W16((p)[1]) << 8)
#endif

extern char my_name[NAME_LEN + 1];
extern char srv_host[61];
extern uint16_t srv_port;
extern char srv_table[ROOM_LEN + 1];
extern uint8_t my_seat;             /* NONE: watching */
extern uint8_t watching;            /* we mean to watch, not race */

/* net.c: net_poll's answer is these, any of them together */
#define NET_ROOM   1                /* the room came (or came again) */
#define NET_TABLE  2
#define NET_SNAP   4                /* a moment */
#define NET_ERROR  8                /* the server said no: net_err */
#define NET_LOST   16               /* the link is gone */

#ifndef MAX_CARS
#define MAX_CARS   4                /* other cars a moment may hold (this machine's: plat.h) */
#endif
#ifndef SNAP_RATE
#define SNAP_RATE  8                /* moments a second */
#endif
#define MAX_ROOMS  8

extern uint8_t room[ROOM_BYTES];                    /* the room, as it was last sent (proto.h: R_*) */
extern uint8_t table[T_ROWS + SEATS * T_ROW];       /* the order */
extern uint8_t snap[G_CARS + MAX_CARS * G_CAR];     /* the moment */
extern uint8_t rooms[MAX_ROOMS][ROOM_REC];
extern uint8_t net_err, net_heard;
extern uint8_t net_wait;            /* our last action is not answered yet */
extern uint8_t trk_ok;              /* the room's circuit is here, whole */
extern uint8_t trk_bad;             /* ...or it came and this machine cannot hold it */

#define ROOM16(o)   LE16(room + (o))
#define SETTING(n)  ROOM16(R_SET + 2 * (n))
#define SEAT_FLAGS(s) room[R_SEATS + (s) * R_SEAT]
#define SEAT_NAME(s)  ((const char *)room + R_SEATS + (s) * R_SEAT + 1)

uint8_t net_open(void);
void net_hello(void);
uint8_t net_poll(void);             /* a frame's worth: what has come, the link's housekeeping */
uint8_t net_frame(uint8_t n);       /* the frame in nst_buf (n bytes): what it was */
uint8_t net_upkeep(uint8_t frames); /* the housekeeping alone, for that many frames gone by */
#if defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__) || defined(__SMS__)
void net_racing(void);              /* the race's loop has the link from here (a cartridge's mailbox: nstrans.h) */
#else
#define net_racing()
#endif
extern uint8_t net_credited;        /* the last count of bytes taken that we told the server */
uint8_t net_rooms(void);            /* count, 0: none or no answer */
void net_act(uint8_t act, uint8_t a, uint16_t b);
void net_close(void);

/* menus.c */
void title(void);
void name_entry(void);
uint8_t room_list(void);            /* 1: srv_table picked */
uint8_t ask_play(void);             /* race or watch? (watching); 0: neither, ESC */

/* room.c: the waiting room, the times and the result */
void wait_enter(void);
void wait_room(void);               /* the room came */
void wait_frame(void);
void board_enter(uint8_t race);     /* the result (else qualifying's times) */
void board_table(void);             /* the table came */
void board_frame(void);

/* drive.c: the race */
void drive_enter(void);
void drive_event(uint8_t ev);       /* what race_run came back with */
void drive_leave(void);

/* screens */
void tick(void);                    /* a frame: wait, input */
uint8_t pressed(uint8_t bit);       /* the stick pushed this frame */
void tick_dir(void);
void centre(uint8_t row, const char *s);
void message(const char *a, const char *b, uint8_t frames);
char *numstr(char *out, uint16_t v);    /* returns the end */
char *add(char *p, const char *s);
char *addnum(char *p, const char *s, uint16_t v);   /* s, then v */
char *pad(char *p, char *end);          /* spaces up to end */
char *addtime(char *p, const uint8_t *t);   /* three bytes of hundredths as M'SS"CC */

/* appkey.c */
void appkey_load(void);
void appkey_save_name(void);
void appkey_save_room(void);
void appkey_clear_room(void);

#endif
