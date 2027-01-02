;
; hw.inc -- the chips and the graphics memory (f1.cfg; atari.h has the same
; for C).
;
.ifdef APPLE2GS                 ; (the Apple IIgs shares car.s and others.s: its own names)
        .include "hwgs.inc"
.else
.ifdef APPLE2                   ; (and the other Apple IIs)
        .include "hwa2.inc"
.else
.ifdef __NES__                  ; (the NES shares car.s and others.s: its own names)
        .include "nes.inc"
.else
.ifdef __ATARI7800__            ; (the 7800 shares car.s, others.s and snd.s: its own names)
        .include "hw78.inc"
.else
.ifdef __ATARI5200__
; the 5200 (src/atari5200, f1-a52.cfg): the same ANTIC, GTIA and POKEY at
; other addresses, the graphics in its 16K of RAM, the crt0's shadows in
; zero page where the OS's were; the strips in the cartridge
GTIA    = $C000
POKEY   = $E800
PMG     = $0800         ; PMBASE (single-line)
TEXT    = $1000         ; a text screen, 24 x 40
DLS     = $1600         ; the race's display list
STUBS   = $1800         ; the interrupts' stubs
TRACK   = $1C00         ; the circuit, a byte a slice
BACK    = $2500         ; the clouds and the far hills (a copy of the cartridge's: f1-a52.cfg)
.elseif .defined(ATARI48)
; a 48K 400 or 800 (f148.cfg): everything under $C000, the OS always in
GTIA    = $D000
POKEY   = $D200
TRACK   = $A900         ; the circuit, a byte a slice
TEXT    = $7000         ; a text screen, 24 x 40 (it must not lie across a 4K line: ANTIC cannot)
DLS     = $7600         ; the race's display list
STUBS   = $7800         ; the interrupts' stubs
PMG     = $B800         ; PMBASE (single-line)
.else
; a 64K XL/XE (f1.cfg). The road's strips are in the RAM under the OS ROM
; ($C000-$CFFF, $D800-$FFF9), which is switched out while the race's
; screen is on.
GTIA    = $D000
POKEY   = $D200
TRACK   = $8C00         ; the circuit, a byte a slice
TEXT    = $9200         ; a text screen, 24 x 40
DLS     = $9800         ; the race's display list
STUBS   = $9A00         ; the interrupts' stubs
FONT    = $A000         ; the race's letters (the OS's, copied: its ROM is out)
PMG     = $A800         ; PMBASE (single-line)
BACK    = $B100         ; the clouds and the far hills (gen/atari/back.bin)
.endif
HUD     = TEXT + 960    ; the race's two rows of words
NOTHING = HUD + 80      ; a line of nothing, 48 bytes
DLTEXT  = NOTHING + 64  ; the text screen's display list
DL0     = DLS           ; the race's (it must not cross a 1K line)
ANTIC   = $D400
PORTB   = $D301
MISSILES = PMG + $0300
PLAYERS = PMG + $0400

HPOSP0  = GTIA + $00
HPOSM0  = GTIA + $04
SIZEP0  = GTIA + $08
SIZEM   = GTIA + $0C
GRAFM   = GTIA + $11
COLPM0  = GTIA + $12
COLPF0  = GTIA + $16
COLPF1  = GTIA + $17
COLPF2  = GTIA + $18
COLPF3  = GTIA + $19
COLBK   = GTIA + $1A
PRIOR   = GTIA + $1B
GRACTL  = GTIA + $1D
PAL     = GTIA + $14     ; (read) $0E on NTSC, $00 on PAL

DMACTL  = ANTIC + $00
DLISTL  = ANTIC + $02
HSCROL  = ANTIC + $04
PMBASE  = ANTIC + $07
CHBASE  = ANTIC + $09
WSYNC   = ANTIC + $0A
VCOUNT  = ANTIC + $0B
NMIEN   = ANTIC + $0E
NMIRES  = ANTIC + $0F
NMIST   = ANTIC + $0F

AUDF1   = POKEY + $00
AUDC1   = POKEY + $01
AUDCTL  = POKEY + $08
SKCTL   = POKEY + $0F
SKSTAT  = POKEY + $0F
KBCODE  = POKEY + $09
IRQEN   = POKEY + $0E
IRQST   = POKEY + $0E

.ifdef __ATARI5200__
; the crt0's (src/atari5200/crt0.s) vectors and zero-page shadows
VVBLKI  = $0202
VDSLST  = $0206
CRITIC  = $03
ATRACT  = $04
SDLSTL  = $05
SDMCTL  = $07
PCOLR0  = $08
COLOR0  = $0C
COLOR4  = $10
RTCLOK  = $02           ; (its low byte; $01 the high)
.else
VDSLST  = $0200
VSERIN  = $020A
VSEROR  = $020C
VSEROC  = $020E
VIMIRQ  = $0216
VVBLKI  = $0222
POKMSK  = $0010
CH      = $02FC
SDMCTL  = $022F
SDLSTL  = $0230
GPRIOR  = $026F
PCOLR0  = $02C0
COLOR0  = $02C4
COLOR4  = $02C8
CHBAS   = $02F4
ATRACT  = $004D
RTCLOK  = $0014
CRITIC  = $0042
KEYDEL  = $02F1
SSKCTL  = $0232
SETVBV  = $E45C
XITVBV  = $E462
SYSVBV  = $E45F
.endif

; The race's screen: two rows of words, then 176 lines; the road's rows are
; two lines each.
RACE_TOP  = 16          ; the first line under the words
RACE_END  = 192
STUB      = 27          ; an interrupt's stub, bytes
NSTUBS    = 37          ; of them: the words', the sky's seven, the road's 29

; Where a file's code and tables go. On the 5200 the program is the four
; banks of a Super Cart (src/atari5200/f1-a52.cfg): the rows' code is in
; the bank that is in between the road's bottom line and the rows' end (W),
; the rest of a frame's work in a bank with the strips (S), which is in
; while the road is on the screen. Elsewhere there is one program.
.macro  SEG_ROWS
.ifdef __ATARI5200__
        .segment "WCODE"
.else
        .code
.endif
.endmacro
.macro  SEG_ROWSRO
.ifdef __ATARI5200__
        .segment "WRODATA"
.else
        .rodata
.endif
.endmacro
.macro  SEG_RACE
.ifdef __ATARI5200__
        .segment "SCODE"
.else
        .code
.endif
.endmacro
.macro  SEG_RACERO
.ifdef __ATARI5200__
        .segment "SRODATA"
.else
        .rodata
.endif
.endmacro

; A routine that other banks call on the 5200 (tools/atari5200/far.txt):
; there its wrapper has its name (gen/atari5200/far.s), and it is the
; wrapper's _ovl_... (in its own file the plain name is still its own).
.macro  FARX    name
.ifdef __ATARI5200__
        .export .ident(.concat("_ovl", .string(name))) := name
.else
        .export name
.endif
.endmacro

; ...and that routine as its own bank calls it: with no wrapper
.macro  FARI    name
.ifdef __ATARI5200__
        .import .ident(.concat("_ovl", .string(name)))
        name = .ident(.concat("_ovl", .string(name)))
.else
        .import name
.endif
.endmacro

; The players' code is a frame's work too (on the 5200: with the strips).
.macro  SEG_SPR
        SEG_RACE
.endmacro
.macro  SEG_SPRRO
        SEG_RACERO
.endmacro
.endif
.endif
.endif
.endif
