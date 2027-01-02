/* bit.h -- F1.EXE's and F1JR.EXE's screen (src/msdos/bit): words in the
 * 40-column text mode, the race in the machine's own colours */
#ifndef BIT_H
#define BIT_H

#include <stdint.h>

void video_words(void);         /* the text mode, if the race's is on */
void video_race(void);          /* the race's mode: all of it its first colour */

#endif
