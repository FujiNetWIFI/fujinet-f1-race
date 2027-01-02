/* plat.h -- start-up, the 60 Hz jiffy clock, randomness and quitting. */
#ifndef PLAT_H
#define PLAT_H

#include <stdint.h>

/* On the Apple II the screens' code is where the picture is, by turns
 * (src/apple2/start.s): what only they call, and nothing in a race, is
 * between these. */
#ifdef APPLE2
#define UI_CODE     _Pragma("code-name (push, \"UICODE\")") _Pragma("rodata-name (push, \"UICODE\")")
#define UI_CODE_END _Pragma("code-name (pop)") _Pragma("rodata-name (pop)")
#else
#define UI_CODE
#define UI_CODE_END
#endif

#ifndef __CC65__
#define __fastcall__            /* (cc65's: other compilers pass arguments their own way) */
#endif

void plat_init(void);
void plat_quit(void);

/* Jiffies since boot (60 a second; a 50 Hz machine counts every fifth twice). */
extern uint16_t frame_count;

/* Wait for the next frame. */
void frame_wait(void);
/* Jiffies since this was last asked, six at most: the car's steps. */
uint8_t plat_ticks(void);

uint8_t plat_rand(void);
uint8_t plat_hz(void);          /* 50 or 60: the display's frames a second */
#if defined(__ATARI5200__)
#define NAME_WHEEL              /* no keyboard: the name from a letter wheel (menus.c) */
/* A second button: the throttle, unless it is left to itself (the keypad's
 * #: run.s). The 5200's lower side buttons are its first (TRIG0), the upper
 * its second. */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: TOP BUTTON"
extern uint8_t auto_gas;
#elif defined(__NES__)
#define NAME_WHEEL
/* The pad's B is the throttle, unless it is left to itself (START:
 * src/nes/run.s). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: B"
extern uint8_t auto_gas;
#elif defined(__SMS__)
#define NAME_WHEEL
/* The pad's 2 is the throttle, unless it is left to itself (Pause:
 * src/sms/run.c). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: BUTTON 2"
extern uint8_t auto_gas;
#elif defined(__ATARI7800__)
#define NAME_WHEEL
/* The 7800's second button is the throttle, unless it is left to itself
 * (SELECT: src/atari7800/run.s). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: BUTTON 2"
extern uint8_t auto_gas;
#elif defined(APPLE2GS)
/* The stick's second button, or Option, is the throttle, unless it is left
 * to itself (G: src/apple2gs/run.s). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: OPTION"
#define HAS_QUIT                /* ESC on the title is back to ProDOS */
extern uint8_t auto_gas;
#elif defined(APPLE2)
/* The stick's second button, or Solid-Apple, is the throttle, unless it is
 * left to itself (G: src/apple2gs/run.s). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: BUTTON 2"
extern uint8_t auto_gas;
#elif defined(__MSDOS__)
/* CTRL, or the stick's second button, is the throttle, unless it is left to
 * itself (G: src/msdos/run.c). */
#define TWO_BUTTONS
#define TXT_GAS_BUTTON "GAS: CTRL"
#define HAS_QUIT                /* ESC on the title is back to the FujiNet lobby */
extern uint8_t auto_gas;
#endif
extern volatile uint8_t vbi_count;  /* +1 each display frame */

/* what HELLO says this machine is (server/internal/proto) */
#if defined(__NES__)
#define PLAT_ID   19
#elif defined(__ATARI7800__)
#define PLAT_ID   4
#elif defined(__ATARI5200__)
#define PLAT_ID   2
#elif defined(APPLE2GS)
#define PLAT_ID   6
#elif defined(APPLE2)
#define PLAT_ID   5
#elif defined(__MSDOS__)
#define PLAT_ID   11
#else
#define PLAT_ID   1
#endif
/* ...and what it asks of the server: the table only when it is shown; the
 * three nearest cars (it has players for no more), six times a second (a
 * moment is a thousand cycles of its frame for every eight bytes). The
 * 7800 shows all seven. */
#define PLAT_CAPS CAP_BOARDS
#if defined(__ATARI7800__)
#define MAX_CARS  7
#define SNAP_RATE 6
#elif defined(APPLE2GS)
#define MAX_CARS  7
#define SNAP_RATE 6
#elif defined(__MSDOS__)
#define MAX_CARS  7
#define SNAP_RATE 6
#elif defined(APPLE2)           /* (the nearest four: a picture is an eightieth of a second's work each) */
#define MAX_CARS  4
#define SNAP_RATE 6
#elif defined(__NES__)          /* (the nearest four: two sprite palettes of two liveries) */
#define MAX_CARS  4
#define SNAP_RATE 6
#elif defined(__SMS__)          /* (the nearest four: an area of tiles each) */
#define MAX_CARS  4
#define SNAP_RATE 6
#else
#define MAX_CARS  3
#define SNAP_RATE 6
#endif

#endif
