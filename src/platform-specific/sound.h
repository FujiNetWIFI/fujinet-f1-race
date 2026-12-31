/* sound.h -- the sound: the engine, the tyres, the lamps, the screens' own. */
#ifndef SOUND_H
#define SOUND_H

#include <stdint.h>

enum { UI_TICK, UI_GO, UI_NO, SND_LAMP, SND_GREEN, SND_BUMP, SND_CRASH, SND_FLAG, SND_CUES };

void snd_init(void);
void __fastcall__ snd_cue(uint8_t cue);
/* the engine and the tyres: on with the race's screen, off with it (the
 * machine's sound takes the car as it is) */
void __fastcall__ snd_race(uint8_t on);

#endif
