/* text.h -- the text cells each program draws (src/msdos/vga: text.c and
 * scra.asm), under the shared text screens of src/msdos/scr.c: 25 rows of
 * 40 cells of 8x8 pixels. */
#ifndef TEXT_H
#define TEXT_H

#include <stdint.h>
#include "scr.h"

#define TXT_ROWS 25
#define TXT_COLS 40

/* a row's look: PAL_TEXT .. PAL_DIM (scr.h), PAL_SEAT + seat (eight) */
#define N_LOOKS  (PAL_SEAT + 8)

extern uint8_t txt_pal[TXT_ROWS];   /* each row's look */
extern uint8_t scr_ch[TXT_ROWS][TXT_COLS];  /* what each cell holds */

/* Each program's (its text.c). A look is an ink and a ground, in the
 * program's own colour numbers. */
extern const uint8_t txt_look[N_LOOKS][2];
void txt_cells(uint8_t row, uint8_t col, uint8_t n, uint8_t inv);  /* scr_ch[row][col..]'s n cells drawn */
void txt_blank(uint8_t row);        /* the row all its ground */
void txt_begin(void);               /* a text screen comes: its colours */

/* scr.c */
uint8_t scr_look(uint8_t row);      /* the row's index in txt_look */
void scr_flush(void);               /* what was written since the last, drawn (frame_wait) */

/* same.asm: how many of n characters at s the cells at cp hold already */
uint8_t txt_same(const uint8_t *cp, const uint8_t *s, uint16_t n);
#pragma aux txt_same "*_" parm [ax] [dx] [cx] value [al] modify [ax bx cx si di es]

#endif
