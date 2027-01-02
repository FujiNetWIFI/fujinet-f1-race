/* nstrans.h -- the byte link to the server: a stream of COBS frames (on the
 * Atari, FujiNet netstream: src/atari/nstream.s, nsatari.c). */
#ifndef NSTRANS_H
#define NSTRANS_H

#include <stdint.h>

#if defined(__ATARI__) || defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__) || defined(__SMS__)
#define nst_buf   ns_fbuf     /* nstream.s; the 5200's, the 7800's and the NES's nsbox.s */
#define nst_taken ns_taken
#define nst_tbuf  ns_tbuf
#define NST_SEND              /* the link frames what we send itself */
#endif
#if defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__) || defined(__SMS__)
/* The link is a cartridge's mailbox, which the program works a step at a
 * time: what is queued to send goes only as the race's loop, or a screen's
 * tick, turns (the Atari's goes by its interrupts). */
#define NST_MAILBOX
void ns_idle(void);             /* the mailbox's next step, if no bytes wait to be taken apart */
#endif

#if defined(APPLE2GS) || defined(APPLE2)
#define NST_SEND
/* Each look at the link holds the machine, so the loop says when: a look,
 * if it is time for one (src/apple2gs/link.s). */
#define NST_POLL
void nst_poll(void);
#endif

#ifdef __MSDOS__
#define NST_SEND
#endif

#ifndef __CC65__
#define __fastcall__
#endif

uint8_t nst_open(const char *host, uint16_t port);  /* 1: the stream is on */
void nst_close(void);                               /* stream off (goodbye first) */
void __fastcall__ nst_put(uint8_t c);
/* Take bytes up to a frame's end: 0 none yet, 255 a bad one, else its
 * length (type and payload) in nst_buf. */
uint8_t nst_frame(void);
extern uint8_t nst_buf[];
extern uint8_t nst_taken;       /* bytes taken from the link, mod 256 */
#ifdef NST_SEND
/* Send the frame in nst_tbuf (n bytes: type, payload; at most 24). 0: the
 * link has no room for it now (or is gone): nothing of it was sent. */
extern uint8_t nst_tbuf[];
uint8_t __fastcall__ nst_send(uint8_t n);
#endif
uint8_t nst_lost(void);         /* the link stopped taking bytes */
uint8_t nst_garbled(void);      /* bytes were lost or garbled (clears) */
void nst_pause(void);           /* other bus traffic (appkeys) between these */
void nst_resume(void);

#endif
