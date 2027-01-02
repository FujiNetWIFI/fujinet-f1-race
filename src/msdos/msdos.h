/*
 * msdos.h -- what src/msdos's files share. The PC's client is a program for
 * each kind of screen from this one tree (tools/msdos/build.mk):
 *
 *   F1.EXE       src/msdos/bit   CGA's mode 4: what has nothing better
 *   F1JR.EXE     src/msdos/bit   the PCjr's and the Tandy 1000's mode 8
 *   F1VGA.EXE    src/msdos/vga   VGA's and MCGA's mode 13h
 *
 * F1SEL.COM (tools/msdos/f1sel.asm) types the right one's name, and each
 * hands over to another where it is not the one (plat_chain).
 */
#ifndef MSDOS_H
#define MSDOS_H

#include <stdint.h>

#define TRACK_MAX 1152          /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD 64           /* slices, as far as the picture looks */
extern uint8_t track[TRACK_MAX];        /* a slice: the bend + 7, the rise + 7 << 4 */
extern uint16_t headings[TRACK_MAX];    /* which way the road points at its beginning */
extern uint8_t hits[TRACK_MAX / 8];     /* a bit a slice: something a car can hit */
#define TRACK_ADDR track        /* (test.c) */

/* plat.c: the machine */
extern uint8_t plat_pcjr;       /* F000:FFFE is FDh */
enum { PAL_CGA, PAL_EGA, PAL_PCJR, PAL_TANDY };
extern uint8_t plat_pal;        /* whose way a screen's colours are set (PAL_EGA: a VGA's too) */
uint8_t plat_net_probe(void);   /* something answers INT F5h: FUJINET.SYS,
                                 * or the FujiNet card's ROM */
/* (tools/dossim) our PSP, the paragraph our block of memory ends at, -, the
 * largest block left after us */
extern uint16_t plat_mem[4];
void plat_restore(void);
void plat_chain(const char *prog);      /* ends, and DOS runs that one */

/* video.c (each program's): the screen */
void video_init(void);          /* the mode (plat_init) */

/* The timer ticks SND_SUB times a jiffy (plat.c, timer.asm), and each tick
 * puts the speaker's voice on PIT channel 2 (snd.c's spk_* variables): a
 * noise is a new divisor each tick. */
#ifndef SND_SUB
#define SND_SUB 4
#endif

/* snd.c */
void snd_tick(void);            /* the jiffies since: the sounds' steps */
void snd_off(void);

/* input.c */
void input_restore(void);
extern uint8_t inp_btn2, inp_down;

/* nstrans.c, fbnet.c, fbport.c: the link.
 *
 * Two ways to the FujiNet. FUJINET.SYS's serial port, found and driven by
 * its interrupt (fbport.c): a request is written and its reply gathered on
 * the passes that follow, and fb_busy says one is on its way. Or, where no
 * UART answers (the FujiNet card's ROM on an ISA or PCjr sidecar bus),
 * fujinet-lib's calls through INT F5h, each one waited on: nt_blocking. */
void nst_close_quiet(void);     /* the socket closed, before quitting */
void fb_off(void);              /* the serial port given back to FUJINET.SYS */
uint8_t fb_busy(void);          /* a reply is on its way (our own wire) */
uint8_t nt_blocking(void);      /* the link's calls are fujinet-lib's: each waits */

/* lobby.c */
void lobby_return(void);
void type_in(const char *k);

#endif
