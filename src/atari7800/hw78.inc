;
; hw78.inc -- the Atari 7800 (the FujiNet cartridge): the chips and the
; memory map (f1-a78.cfg; a78.h is the C side's copy). src/atari/hw.inc
; includes this in the 7800's build, so that the files the 7800 shares
; with the Atari (car.s, others.s, snd.s) find their names here.
;
; MARIA only: never a store to the TIA ($00-$1F rewrites INPTCTRL, which
; the cartridge keeps unlocked). The sound is the cartridge's POKEY.
;
; The cartridge: a 128K SuperGame with 16K of RAM. Bank 7 is at $C000 for
; good: the core, then the pictures MARIA reads (gen/atari7800/fart.bin).
; The window at $8000 takes banks 0-6; each begins with the same 42 pages
; of strips and pictures (repl.bin), so MARIA reads them whichever bank is
; in, and has its own code after.
;
; RAM. The cartridge's: from $4000 the lists of the field's lower 58
; slots, 192 bytes a slot, three sets 64 bytes apart (SLOTS: one is on the
; screen, one ready for it, one being made); the clouds' lists; $6B00 the
; circuit, a byte a slice; then the variables and the C stack. The
; console's: $1800 a text screen's letters, the race's two rows of words,
; their lists; $2200, $2400 and $2600 the race's three lists of lists.
;
BACKGRND = $20
P0C1     = $21          ; palette n's colour c: $20 + 4n + c
P0C2     = $22
P0C3     = $23
P1C1     = $25
P2C1     = $29
P3C1     = $2D
P3C2     = $2E
P3C3     = $2F
P4C1     = $31
P4C2     = $32
P4C3     = $33
P5C1     = $35
P5C2     = $36
P5C3     = $37
P6C1     = $39
P6C2     = $3A
P6C3     = $3B
P7C1     = $3D
P7C2     = $3E
P7C3     = $3F
WSYNC    = $24
MSTAT    = $28          ; bit 7: vertical blank
DPPH     = $2C
DPPL     = $30
CHARBASE = $34
OFFSET   = $38
CTRL     = $3C
INPT0    = $08          ; (read: the right button, two-button mode)
INPT1    = $09          ; (the left)
INPT4    = $0C          ; (a 2600 stick's)
SWCHA    = $0280
CTLSWA   = $0281
SWCHB    = $0282
CTLSWB   = $0283
BANKSEL  = $8000

POKEY    = $0450
AUDF1    = POKEY + $00
AUDC1    = POKEY + $01
AUDCTL   = POKEY + $08
RANDOM   = POKEY + $0A
SKCTL    = POKEY + $0F

CT_TEXT  = $4B          ; DMA on, the border the background's colour, 320A, one-byte characters
CT_PIC   = $48          ; ...160A
CT_OFF   = $7F          ; DMA off

TEXT     = $1800        ; a text screen, 24 x 40
HUD      = TEXT + 960   ; the race's two rows of words
TXDL     = HUD + 80     ; the text rows' lists, 12 bytes each
HUDDL    = TXDL + 288   ; the race's words' lists: two of 24
EMPTY    = HUDDL + 48   ; a list of nothing
DLLT     = EMPTY + 2    ; the text screen's list of lists (96 bytes)
DLL0     = $2200        ; the race's, one for each set of the slots' lists
DLL1     = $2400
DLL2     = $2600
SLOTS    = $4000        ; the lists of the slots that may have pictures (the 48 rows' and ten
S_STEP   = 192          ; over them): slot s, set b (0 to 2) at SLOTS + 192 s + 64 b
PSLOTS   = 58
CLOUDS   = SLOTS + PSLOTS * S_STEP      ; the clouds' seven slots' lists: slot q, set b at CLOUDS + 30 q + 10 b
C_STEP   = 30
C_LEN    = 10
TRACK    = $6D00        ; the circuit, a byte a slice: the bend + 7, bit 7 something to hit

; A slot's list: two objects of the other band of ground (a row on it
; begins here), two objects of road or of far hills or clouds (else here),
; the player's car in the slots it stands in, then what else stands there
; (a slot of plain sky begins there).
S_GRASS  = 0
S_ROAD   = 8
S_OWN    = 16
S_LEN    = 64

RACE_TOP = 16
.ifndef STEER_MAX
DO_GAS_  = 1
.endif

; Where a file's code and tables go: the core is the fixed bank's; the
; rows' code is bank 0's own, a frame's work bank 1's, the pictures' bank
; 2's (f1-a78.cfg; tools/atari7800/far.txt has what is called across).
.macro  SEG_ROWS
        .segment "RCODE"
.endmacro
.macro  SEG_ROWSRO
        .segment "RRODATA"
.endmacro
.macro  SEG_RACE
        .segment "SCODE"
.endmacro
.macro  SEG_RACERO
        .segment "SRODATA"
.endmacro
.macro  SEG_SPR
        .segment "PCODE"
.endmacro
.macro  SEG_SPRRO
        .segment "PRODATA"
.endmacro

; A slot's list has room for six headers of pictures: `fill` (sprites.s, show.s) counts them from
; FILL0 by fours to FILL_FULL.
FILL0   = 40
FILL_FULL = FILL0 + 4 * 6
RUNS    = 24            ; runs of slots a frame's pictures and bars may be

; A routine that other banks call (tools/atari7800/far.txt): its wrapper
; has its name (far.s), and it is the wrapper's _ovl_...
.macro  FARX    name
        .export .ident(.concat("_ovl", .string(name))) := name
.endmacro
; ...and that routine as its own bank calls it: with no wrapper
.macro  FARI    name
        .import .ident(.concat("_ovl", .string(name)))
        name = .ident(.concat("_ovl", .string(name)))
.endmacro
