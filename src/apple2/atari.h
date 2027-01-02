/*
 * atari.h -- where the Apple II's client keeps the circuit (a2.inc is the
 * assembly's copy). Named as the Atari's, whose place it takes in the files
 * the clients share.
 */
#ifndef ATARI_H
#define ATARI_H

#include <stdint.h>

#define TRACK_ADDR  0xB800
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  110         /* slices past the eye's that the picture may show (engine.s: RING_AHEAD) */

#endif
