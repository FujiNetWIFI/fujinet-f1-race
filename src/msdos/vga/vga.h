/* vga.h -- F1VGA.EXE's screen (src/msdos/vga): mode 13h, its DAC */
#ifndef VGA_H
#define VGA_H

#include <stdint.h>

void vga_retrace(void);         /* waits for the vertical retrace's start */
/* DAC entries first.. (n of them) from 6-bit RGB, from the retrace on */
void vga_dac(uint8_t first, uint16_t n, const uint8_t __far *tab);
void vga_wipe(void);            /* all of the screen black, at once */

/* scra.asm: n cells of characters from off, through a 64-byte table of
 * the row's ink and ground (text.c): the 16 nibbles' 4 pixels */
void vga_run(uint16_t off, const uint8_t *chars, uint16_t n, const uint8_t *tab);
#pragma aux vga_run "*_" parm [ax] [dx] [cx] [bx] modify [ax bx cx dx si di es]

#endif
