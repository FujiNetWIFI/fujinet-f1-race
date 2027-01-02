/* input.h -- the joystick and keyboard, for the screens of words (the race
 * reads its own: race.h). input_poll() runs once a frame. */
#ifndef INPUT_H
#define INPUT_H

#include <stdint.h>

/* inp_dir bits */
#define IN_UP    1
#define IN_DOWN  2
#define IN_LEFT  4
#define IN_RIGHT 8

#define KEY_NONE   0
#define KEY_RETURN 13
#define KEY_ESC    27
#define KEY_BACK   8

/* What this machine's screens call them (a machine with no keyboard has
 * stand-ins: its input.c says which). */
#if defined(__ATARI5200__)
#define TXT_ESC    "*"
#define TXT_RETURN "START"
#elif defined(__ATARI7800__)
#define TXT_ESC    "RESET"
#define TXT_RETURN "BUTTON 2"
#elif defined(__NES__)
#define TXT_ESC    "SELECT"
#define TXT_RETURN "START"
#elif defined(__SMS__)
#define TXT_ESC    "2+PAUSE"
#define TXT_RETURN "PAUSE"
#elif defined(__MSDOS__)
#define TXT_ESC    "ESC"
#define TXT_RETURN "ENTER"
#else
#define TXT_ESC    "ESC"
#define TXT_RETURN "RETURN"
#endif
#if defined(__NES__)
#define TXT_FIRE   "A"
#define TXT_STICK  "PAD"
#elif defined(__SMS__)
#define TXT_FIRE   "1"
#define TXT_STICK  "PAD"
#elif defined(APPLE2GS) || defined(APPLE2) || defined(__MSDOS__)
#define TXT_FIRE   "SPACE"
#define TXT_STICK  "ARROWS"
#else
#define TXT_FIRE   "FIRE"
#define TXT_STICK  "STICK"
#endif

extern uint8_t inp_dir;         /* the stick now */
extern uint8_t inp_btn;         /* the button now */
extern uint8_t ev_btn;          /* the button went down since the last input_take */
extern uint8_t ev_key;          /* a key since then, in capitals (KEY_NONE: none) */
/* (for the rigs: with inp_hook set, the stick, the button and a key come from these) */
extern uint8_t inp_hook, inp_hook_dir, inp_hook_btn, inp_hook_key;

void input_init(void);
void input_poll(void);
void input_take(void);

#endif
