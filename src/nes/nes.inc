;
; nes.inc -- the NES's registers and this client's numbers. The cartridge
; is FujiNet's: MMC3 (mapper 4), 256K PRG, 32K of CHR-RAM, 8K of RAM at
; $6000, its mailbox at $5000.
;
PPUCTRL   = $2000
PPUMASK   = $2001
PPUSTATUS = $2002
OAMADDR   = $2003
PPUSCROLL = $2005
PPUADDR   = $2006
PPUDATA   = $2007
OAMDMA    = $4014
MMC3_SEL  = $8000
MMC3_DATA = $8001
MMC3_MIRROR = $A000
MMC3_RAM  = $A001
MMC3_LATCH = $C000
MMC3_RELOAD = $C001
MMC3_IRQOFF = $E000
MMC3_IRQON = $E001

; MMC3's select: CHR's two 2K banks (R0, R1) at $1000, the sprites'; its
; four 1K banks (R2 to R5) at $0000, the background's. PRG: R6 at $8000,
; R7 at $A000, the last two banks fixed.
SEL_CHR   = $80
SEL_R2    = SEL_CHR | 2

CTRL_RACE = $A8                 ; NMI, sprites 8 by 16 from $1000, the background from $0000
CTRL_TEXT = $89                 ; ...and name table B: the screens of words
MASK_ALL  = $1E                 ; background and sprites, no clipping
MASK_TEXT = $0A                 ; the background alone

; CHR-RAM's 1K banks
CHR_ROAD  = 0                   ; the road's tiles, six times (gen/nes/road.chr)
CHR_TOP   = 6                   ; tiles 64 to 255: the letters, the sky (top.chr)
CHR_SPR   = 12                  ; the sprites' 4K
CHR_TEXT  = 16                  ; the screens of words: the letters' four forms (text.chr)

PRG_ART1  = 1                   ; the banks at $8000: the pictures (start-up's),
PRG_ART2  = 2
PRG_RACE  = 3                   ; the sprites' code and tables,
PRG_ROWS  = 4                   ; the rows' code,
PRG_ART3  = 5                   ; the letters; then the program's own (tools/nes/far.txt)

TEXT_ROW  = 3                   ; the words' first row in the name table (24 rows of its 30)

HUD_CLOCK = $01                 ; hud_new: the words that have changed (the blank writes them)
HUD_SPEED = $02
HUD_GEAR  = $04
HUD_ALL   = $80

DM_OFF    = 0
DM_TEXT   = 1
DM_RACE   = 2

; The race's interrupts: MMC3's counter, loaded in the vertical blank with
; N, goes off at the end of line N - 1; loaded in an interrupt, so many
; lines later, less one.
IRQ_WORDS = 24                  ; at the end of line 23: the words are done, the sky slides
IRQ_ARM   = NES_ROAD - 4 - 23 - 1       ; at the end of line 124: it sets one for line 126's end, the loop's

ROWS_SET  = 64                  ; the rows' tables: a set's entries (three sets, and one that is no one's)

OAM_A     = $0200               ; the sprites' two tables, a page each

PAD_A     = $80                 ; the controller, as the blank reads it
PAD_B     = $40
PAD_SELECT = $20
PAD_START = $10
PAD_UP    = $08
PAD_DOWN  = $04
PAD_LEFT  = $02
PAD_RIGHT = $01

TRACK     = $7A00               ; the circuit, a byte a slice: the bend + 7, bit 7 something to hit

; Where a file's code and tables go, for the files the 6502 clients share
; (src/atari/car.s, others.s): a frame's work is in the bank at $A000,
; which is never switched, so nothing of it is called through a wrapper.
.macro  SEG_RACE
        .segment "CODE2"
.endmacro
.macro  SEG_RACERO
        .segment "CODE2"
.endmacro
.macro  SEG_SPR
        .segment "CODE2"
.endmacro
.macro  SEG_SPRRO
        .segment "CODE2"
.endmacro
.macro  FARX    name
        .export name
.endmacro
.macro  FARI    name
.endmacro
