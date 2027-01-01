/*
 * sms.h -- the Sega Master System as the client uses it: src/sms/map.asm
 * (slot 2), smsint.asm (the frame). It takes atari.h's place in the files
 * the clients share.
 */
#ifndef SMS_H
#define SMS_H

#include <stdint.h>

#define TRACK_ADDR  0x8000      /* the cartridge's RAM in slot 2 (gen/sms/z80car.inc: TRACK) */
#define TRACK_MAX   1152        /* slices: a lap of 9 km and a little */
#define VIEW_AHEAD  110         /* slices past the eye's that the picture may show */

/* the VDP's register 1: the display on or off, the frame's interrupt on */
#define R1_ON     0xE0
#define R1_OFF    0xA0
void vdp_reg(uint8_t reg, uint8_t val);

void sms_map_init(void);
uint8_t sms_ram_ok(void);
uint8_t sms_pal_probe(void);

#define BANK_SPR   6            /* (sprites.asm, gen/sms/cuts.asm: their code and tables) */
#define BANK_CARS  5            /* (disp.asm: the other cars' tiles; and the screens' letters) */
void slot2_rom(uint8_t bank) __z88dk_fastcall;
void slot2_ram(void);
extern uint8_t scr_loaded;

/* disp.asm: the race's display */
void disp_init(void);
void disp_race(void);
void disp_on(void);
void disp_off(void);
void disp_go(void);
void disp_first(void);
uint8_t disp_busy(void);
void disp_pub(void);
void disp_reset(void);
extern uint8_t set_made, set_place, set_sum;
/* sprites.asm */
void spr_reset(void);
void spr_look(uint8_t set) __z88dk_fastcall;
void spr_place(void);
/* run.c, race.c: the words over the race (disp.asm writes them in the blank) */
void run_init(void);
void run_pose(void);
void snd_pitch(void);
void disp_text(void);
extern uint8_t hud[64], hud_new;
#define HUD_CLOCK 1
#define HUD_SPEED 2
#define HUD_GEAR  4
#define HUD_SECS  8
#define HUD_PLACE 0x10
#define HUD_LAP   0x20
#define HUD_MID   0x40
#define HUD_ALL   0x80
#define CAR_LATMAX 127          /* (gen/sms/z80car.inc) */
/* road.asm: the rows */
void road_reset(void);
void road_pre(void);
void road_w(void);
void road_ev(uint8_t set) __z88dk_fastcall;
void road_sums(void);
void road_cuts(void);
void cuts_reset(void);
void ev_init(void);
extern uint8_t nmi_pal;                 /* a 50 Hz console */
extern volatile uint8_t vbi_count;      /* +1 a frame of the display */

#endif
