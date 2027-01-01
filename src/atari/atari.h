/*
 * atari.h -- where the Atari client keeps the chips and the graphics
 * (f1.cfg; hw.inc is the assembly's copy).
 */
#if defined(__NES__)            /* (the NES shares rigauto.c and test.c: its own) */
#include "../nes/nes.h"
#elif defined(__ATARI7800__)    /* (the 7800's) */
#include "../atari7800/atari.h"
#elif defined(__SMS__)          /* (the Master System's) */
#include "../sms/sms.h"
#else
#ifndef ATARI_H
#define ATARI_H

#include <stdint.h>

#ifdef __ATARI5200__
#define GTIA_BASE   0xC000
#define POKEY_BASE  0xE800
#define TEXT_ADDR   0x1000
#define PMG_ADDR    0x0800
#define TRACK_ADDR  0x1C00
#define BACK_ADDR   0x2500
#define CHB_ROM_PG  0xF8        /* the BIOS's font */
#define RTCLOK_ADDR 0x02        /* the crt0's clock, its low byte */
#elif defined(ATARI48)          /* a 48K 400 or 800 (f148.cfg) */
#define GTIA_BASE   0xD000
#define POKEY_BASE  0xD200
#define TEXT_ADDR   0x7000
#define PMG_ADDR    0xB800
#define TRACK_ADDR  0xA900
#define CHB_ROM_PG  0xE0
#define RTCLOK_ADDR 0x14
#else
#define GTIA_BASE   0xD000
#define POKEY_BASE  0xD200
#define TEXT_ADDR   0x9200
#define PMG_ADDR    0xA800
#define TRACK_ADDR  0x8C00
#define FONT_ADDR   0xA000
#define CHB_ROM_PG  0xE0        /* the OS font */
#define RTCLOK_ADDR 0x14
#endif
#define HUD_ADDR    (TEXT_ADDR + 960)
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  55          /* slices past the eye's that the picture may show (gen/atari/tables.inc) */

#ifdef __ATARI5200__
#define GTIA_PAL    0x0E        /* (NTSC only) */
#else
#define GTIA_PAL    (*(volatile uint8_t *)(GTIA_BASE + 0x14))
#endif
#define GTIA_GRACTL (*(volatile uint8_t *)(GTIA_BASE + 0x1D))
#define POKEY_RANDOM (*(volatile uint8_t *)(POKEY_BASE + 0x0A))

#endif
#endif
