/* sound.h -- the sound: the engine, the tyres, the lamps, the screens' own. */
#ifndef SOUND_H
#define SOUND_H

#include <stdint.h>

enum { UI_TICK, UI_GO, UI_NO, SND_LAMP, SND_GREEN, SND_BUMP, SND_CRASH, SND_FLAG, SND_CUES };

void snd_init(void);
void __fastcall__ snd_cue(uint8_t cue);
/* the engine: its revs (0 to 255 at the gear's best) and the gear; 0xFF, 0: off */
void __fastcall__ snd_engine(uint8_t revs, uint8_t gear);
/* the tyres: 0 quiet, 1 squealing, 2 on the kerb, 3 on the grass */
void __fastcall__ snd_tyres(uint8_t what);

#endif
