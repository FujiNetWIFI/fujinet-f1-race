/*
 * atari.h -- where the Apple IIgs's client keeps the circuit (gs.inc is the
 * assembly's copy). Named as the Atari's, whose place it takes in the files
 * the clients share.
 */
#ifdef APPLE2                   /* (a source of the two: src/apple2 has its own) */
#include "../apple2/atari.h"
#else
#ifndef ATARI_H
#define ATARI_H

#include <stdint.h>

#define TRACK_ADDR  0x2600
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  113         /* slices past the eye's that the picture may show (engtab.inc: AHEAD) */

#endif
#endif
