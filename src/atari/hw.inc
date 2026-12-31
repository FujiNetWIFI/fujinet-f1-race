;
; hw.inc -- the chips and the graphics memory (f1.cfg; atari.h has the same
; for C).
;
.ifdef __ATARI5200__
; the 5200 (src/atari5200, f1-a52.cfg): the same ANTIC, GTIA and POKEY at
; other addresses, the graphics in its 16K of RAM, the crt0's shadows in
; zero page where the OS's were
GTIA    = $C000
POKEY   = $E800
TEXT    = $1000         ; a text screen, 24 x 40
PMG     = $1800         ; PMBASE (single-line)
DLS     = $2400         ; the race's display lists
STUBS   = $2800         ; the interrupts' stubs
TRACK   = $3000         ; the circuit, a byte a slice
BACK    = $A000         ; the clouds and the far hills (in the cartridge)
.else
GTIA    = $D000
POKEY   = $D200
TEXT    = $6300         ; a text screen, 24 x 40
PMG     = $7000         ; PMBASE (single-line)
DLS     = $6800         ; the race's display lists, a 1K block each
STUBS   = $7800         ; the interrupts' stubs, two sets
TRACK   = $5D00         ; the circuit, a byte a slice
BACK    = $B100         ; the clouds and the far hills (gen/atari/back.bin)
.endif
HUD     = TEXT + 960    ; the race's two rows of words
NOTHING = HUD + 80      ; a line of nothing, 48 bytes
DLTEXT  = NOTHING + 64  ; the text screen's display list
DL0     = DLS           ; the race's two, each inside a 1K block
DL1     = DLS + $400
ANTIC   = $D400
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
NMIEN   = ANTIC + $0E

AUDF1   = POKEY + $00
AUDC1   = POKEY + $01
AUDCTL  = POKEY + $08
SKCTL   = POKEY + $0F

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
SLOTS     = 60          ; rows of road the screen can hold (VIEW_N + VIEW_RISE)
STUB      = 27          ; an interrupt's stub, bytes
NSTUBS    = 37          ; a set of them: the words', the sky's seven, the road's
