; sdefs.inc -- the road kernel's spike: what its banks agree on.
; EQUATES ONLY: included before the ORG, next to vcs.inc and fujinet.inc.
BKBOOT  EQU     0               ; cold start; the frame
BKROAD0 EQU     1               ; the road's rows, five a bank, the farthest first:
BKROAD1 EQU     2               ;   banks 1 to 5
BKROAD2 EQU     3
BKROAD3 EQU     4
BKROAD4 EQU     5
BKWORK  EQU     7               ; the overscan's work
BKWIN   EQU     11              ; the circuit's window kept filled
BKWORDS EQU     10              ; the words under the road
BKSCR   EQU     13              ; the screens of words, and their frames
BKUI    EQU     14              ; what those screens do
BKID    EQU     8               ; (the live build's: the rig's drive is not in it) the keys: name, room, server
BKNET   EQU     12              ; the link, and the frames without a race
BKPROJ  EQU     9               ; what stands on the road, onto the screen
BKTEST  EQU     8               ; (the rig's: the car's scripted drive)
BKINIT  EQU     6               ; the cartridge's pages filled, once
NBANKS  EQU     15

MGOTO   EQU     FNTAIL          ; the trampoline, first thing in the tail
ENCOLD  EQU     0
ENFRAME EQU     1               ; the boot bank: the road is drawn, the overscan
ENSEEK  EQU     4               ; the init bank: the window filled from the eye's slice on
ENBUSY  EQU     5               ; the words' bank: the cartridge's blit is spoken for
ENPTRS  EQU     6               ; the projection's bank: the kernel's pointers
ENRACE  EQU     8               ; the init bank: a race begins
ENBACK  EQU     9               ; the link's bank: a race is over, or the link is gone
        ; the frames without a race (poll.inc)
ENPOLL  EQU     20              ; the screens' bank: the frame goes on,
ENRESUME EQU    21              ;   and back to who was at work
ENFRET  EQU     22              ; back from a call into another bank
ENMAIN  EQU     23              ; the link's bank: round again
ENUI    EQU     24              ; the screens' logic: its turn,
ENFTAB  EQU     25              ; the keys' bank: a table that came,
ENFLIST EQU     26              ;   a room of the list
ENPAINT EQU     27              ; the screens' bank: screen SNW, all of it
ENPIECE EQU     28              ; the projection's bank: a piece of the circuit,
ENTBEG  EQU     29              ;   a new one begun
ENID    EQU     30              ; the keys' bank: who and where, at the start;
ENHOST  EQU     31              ;   the server, into path buffer 3,
ENSVN   EQU     32              ;   the name kept,
ENSVR   EQU     33              ;   the room picked, kept,
ENRBRD  EQU     35              ;   (and there for room) a row of the board that is no car's
ENCLR   EQU     34              ;   the room left
ENSKY3  EQU     7               ; the boot bank: and back from them
ENOVER  EQU     3               ; the boot bank: the picture is done, the overscan
ENSKY   EQU     2               ; the boot bank: the sky's lines go on

ZPC     SET     $80
VAR     MACRO   name,size
name    EQU     ZPC
ZPC     SET     ZPC+size
        ENDM

        VAR     MTMP,1          ; scratch
        VAR     MENT,1          ; EN*: what the bank entered should do
        VAR     MFRAME,1
        VAR     SHAPE,1         ; the spike's road: which of its shapes
LTURN   EQU     SHAPE           ; (the live build's: the words' letters that are to be drawn again, LT_*)
LT_GEAR EQU     $01             ; (the first in hand goes first)
LT_LAP  EQU     $02
LT_PLC  EQU     $04
LT_SEC  EQU     $08
LT_KM10 EQU     $10
LT_SEC10 EQU    $20
LT_KM100 EQU    $40
LT_KM1  EQU     $80
        VAR     ROWX,24         ; a row's left edge, in steps, and RBIAS
        VAR     ROWH,24         ; its kerbs' motion a line (the high nibble)
        ; Cells that live in a part of the frame, and share their places.
        ; SHARE: the overscan's scratch; then the sums'; then, once the
        ; kerbs are made (the last of the sky), the kernel's four pointers
        ; into the cartridge's pages, by Y: player 0's bytes and colours,
        ; player 1's.
        VAR     SHARE,8
XL      EQU     SHARE           ; the sums: a row's middle, 256ths of a step,
XH      EQU     SHARE+1
DL      EQU     SHARE+2         ;   and its lean
DH      EQU     SHARE+3
PTR     EQU     SHARE+4
KEND    EQU     SHARE+6
CBEND   EQU     SHARE+6         ; (car.inc's)
INSTR   EQU     SHARE+4         ; (the overscan's) where the wheel is wanted,
INFLG   EQU     SHARE+5         ;   IN_*
PR0     EQU     SHARE+7         ; the row a thing stands on, still to be come to by the sums
K0      EQU     SHARE+7         ; (then) the left kerb's place as the rows are gone down
P0P     EQU     SHARE
C0P     EQU     SHARE+2
P1P     EQU     SHARE+4
C1P     EQU     SHARE+6
        ; SHARE2: the sums' again; then the kerbs'; then the kernel's
        VAR     SHARE2,3
KLIM    EQU     SHARE2
MID0    EQU     SHARE2+1        ; the road's middle on that row
K1      EQU     SHARE2          ; the right kerb's place
M0X     EQU     SHARE2+1        ; where the kerbs are set down, clocks
M1X     EQU     SHARE2+2
GTMP1   EQU     SHARE2          ; player 1's byte, and the two colours to come
CTMP0   EQU     SHARE2+1
CTMP1   EQU     SHARE2+2
        VAR     BAND,3          ; the rows' bands, a bit each, the farthest first (the kernel shifts them out)
        ; what stands on the road above the player's car
        VAR     OX0,1           ; where the two are, clocks
        VAR     OX1,1
        VAR     EFRAC,1         ; the eye: 256ths of its slice,
        VAR     ESLICE,2        ;   its slice
        VAR     ELAT,1          ;   across the road
        VAR     OSLICE,2        ; another car: its slice,
        VAR     OFRAC,1         ;   256ths of it,
        VAR     OLAT,1          ;   across,
        VAR     OFRLO,1         ;   (and 65536ths)
        VAR     OSPD,1          ;   its speed, over 64
        VAR     OSEAT,1         ;   which of the seven other colours
        VAR     OROW0,1          ; the rows the two stand on (0: not to be seen)
        VAR     OROW1,1
        ; the circuit's window (win.inc)
        VAR     EPOS,1          ; the eye's slice's place in it, 0 to 31
        VAR     WAHEAD,1        ; how many slices it has from there
        VAR     RIDX,1          ; the next run of bends to be fetched,
        VAR     RLEFT,1         ;   slices left of the one in hand,
        VAR     RBEND,1         ;   its bend
        VAR     FSL,1           ; the next slice's number, its low byte
        VAR     WFLG,1          ; things to be fetched (0-4); WF_*
        VAR     HR,1            ; the ring's place of the thing the car comes to next
        VAR     TOFF,1          ; the thing shown: so many after that
        VAR     TNEXT,1         ; the next thing to be fetched
        ; the link (snet.asm)
        VAR     FNSEQ,1         ; the sequence a transaction waits for
        VAR     NSTATE,1        ; NS_*: what is out (0: nothing)
        VAR     LTMO,1          ; frames it has been
        VAR     LCRED,1         ; bytes taken from the stream, mod 256,
        VAR     LCSNT,1         ;   as last told to the server
        VAR     LQUIET,1        ; frames since anything was sent
        VAR     RPOS,1          ; the reply's bytes: the next,
        VAR     REND,1          ;   and the end
        VAR     NF,1            ; NF_*
        VAR     PHASE,1         ; the room's
        VAR     MYSEAT,1
        VAR     RREV,1          ; the room held
        VAR     GREEN,1         ; thirtieths till the lamps go green ($FF: not counting)
        VAR     PLACE,1         ; our place; the lamps lit, in its high half
        ; the player's car (car.inc)
        VAR     CSLICE,2
        VAR     CFRAC,2
        VAR     CLAT,2          ; signed: 256ths of a unit, 64 units the road's edge
        VAR     CSPEED,2        ; (from here on: the stack's, while no race is on)
        VAR     CWHEEL,1
        VAR     CGEAR,1
        VAR     CWRECK,1
        VAR     CLAPS,1
        VAR     INHELD,1        ; the stick's up and down, as last seen
        ; the words
        VAR     CLKF,1          ; the clock: sixtieths to the next tenth; (the high half: the speed's hundreds)
        VAR     CLKS,1          ;   seconds, two digits
        VAR     CLKMT,1         ;   minutes, and tenths
        VAR     KMHB,1          ; the speed's tens and units

        ; while no race is on (snet.asm, sui.asm, sscr.asm)
UBASE   EQU     BAND
SN      EQU     UBASE           ; the screen that is up (0: none, black),
SNW     EQU     UBASE+1         ;   and the one that is wanted: SN_*
DUE     EQU     UBASE+2         ; its rows to be drawn again, a bit each
CUR     EQU     UBASE+4         ; its cursor
PAD     EQU     UBASE+5         ; the stick and the switches, IN_*: as they are,
PADE    EQU     UBASE+6         ;   and pushed since they were last asked about
REP     EQU     UBASE+7         ; frames a direction is held
FPH     EQU     UBASE+8         ; the frame: 0 its overscan, 1 its blank, 2 a black picture
SAVS    EQU     UBASE+9         ; who was at work: the stack, the registers, the bank
SAVA    EQU     UBASE+10
SAVX    EQU     UBASE+11
SAVY    EQU     UBASE+12
RESB    EQU     UBASE+13
FSS     EQU     UBASE+14        ; the caller's stack, in a call to another bank
MSGN    EQU     UBASE+15        ; which message: MS_*
WS      EQU     UBASE+16        ; the settings as the host has them (the list: WS, how many rooms)
ACTN    EQU     UBASE+21        ; an action to be sent, and its two
ACTA    EQU     UBASE+22
ACTB    EQU     UBASE+23
LGO     EQU     UBASE+24        ; what the connection is for: 1 the list, 2 the room
NF2     EQU     UBASE+25        ; NF2_*
BFL     EQU     UBASE+26        ; known: 1 a name, 2 a room
UTM     EQU     UBASE+27
JOB     EQU     SHARE2          ; for the keys' bank, when the link is idle: EN*
ROT     EQU     SHARE2+1        ; a row's column as it is written
UCUE    EQU     SHARE2+2        ; a sound of the screens', where it is at (0: none): CU_*
SN_TITLE EQU    1
SN_NAME EQU     2
SN_LIST EQU     3
SN_ROOM EQU     4
SN_BOARD EQU    5
SN_MSG  EQU     6
MS_CONN EQU     0
MS_LOST EQU     1
MS_NOANS EQU    2
MS_NOROOM EQU   3
MS_FULL EQU     4
MS_VER  EQU     5
MS_NONE EQU     6
NF2_OPEN EQU    $80             ; a connection is wanted,
NF2_LIST EQU    $40             ;   the list of rooms,
NF2_BYE EQU     $20             ;   the end of it
NF2_HOLD EQU    $10             ; nothing is to be sent: the screen has rows to draw
NF2_UP  EQU     $08             ; the socket is open
PI_U    EQU     $01             ; (PAD)
PI_D    EQU     $02
PI_L    EQU     $04
PI_R    EQU     $08
PI_F    EQU     $10
PI_X    EQU     $20             ; RESET
NF_WORDS EQU    $80             ; no race's picture: the link's frame (snet.asm)
NF_HELLO EQU    $40             ; to be sent: a hello,
NF_ROOM EQU     $20             ;   the room asked for again,
NF_PIECE EQU    $10             ;   a piece of the circuit asked for,
NF_ACT  EQU     $08             ;   an action (ACTN)
NF_TRACK EQU    $04             ; the circuit is held
NF_HOST EQU     $02             ; we are the host
NF_GO   EQU     $01             ; the lamps have gone green

TAR     EQU     $06             ; the road's grey
; ---------------- the television ----------------
; A PAL console's frame is 312 lines, fifty a second, and its colours are
; others. SKYS, GNDS: by the circuit's theme (day, dusk, desert); the
; ground's darker green, and one: the kernel adds a band's bit to it.
        IFDEF   PAL
VBTIM   EQU     70              ; the race: the blank, ticks of 64 cycles,
OSTIM   EQU     60              ;   the overscan
K36VB   EQU     57              ; the screens of words
K36OS   EQU     63
REPT1   EQU     20              ; a direction held: after so many frames,
REPT2   EQU     5               ;   and then every so many
TENTH   EQU     5               ; frames
C_HILITE EQU    $2E
C_HEAD  EQU     $BA
C_STRIP EQU     $62
C_OWN   EQU     $64
C_BAR   EQU     $B2
SKYS    MACRO
        DB      $B8,$66,$9A
        ENDM
GNDS    MACRO
        DB      $57,$35,$29
        ENDM
        ELSE
VBTIM   EQU     41
OSTIM   EQU     30
K36VB   EQU     26
K36OS   EQU     35
REPT1   EQU     24
REPT2   EQU     6
TENTH   EQU     6
C_HILITE EQU    $1E
C_HEAD  EQU     $9C
C_STRIP EQU     $42
C_OWN   EQU     $44
C_BAR   EQU     $82
SKYS    MACRO
        DB      $9A,$48,$9E
        ENDM
GNDS    MACRO
        DB      $C7,$D5,$2B
        ENDM
        ENDIF
C_TEXT  EQU     $0E


; page 1's end: 88 bytes no pointer of the kernel reads
WIN     EQU     $19A8           ; the next slices, twice 32: a bend and 7, the ground in bit 7
THWIN   EQU     WIN+64          ; the next four things: slice (two bytes), picture and colour, across
RUNW    EQU     THWIN+16        ; a run as it was fetched: slices, bend and 7
PSLEN   EQU     RUNW+4          ; the lap's slices (two bytes),
PNTH    EQU     PSLEN+2         ;   its things,
PNRUN   EQU     PSLEN+3         ;   its runs
PCAR    EQU     $18DC           ; (and) our car, as it is told to the server
NAMEP   EQU     $18E4           ; (and) our name, eight letters,
ROOMP   EQU     $18EC           ;   the room,
TRKNM   EQU     $18F4           ;   the circuit's name, twelve
ROOMD   EQU     WIN             ; while no race is on: the room's five settings,
RSEATS  EQU     WIN+5           ;   its eight seats of nine (or the list's rooms, eight letters each)
PHELD   EQU     $18D8           ; (page 0, past the pictures) the circuit's length and sums
WF_HALF EQU     $80             ; the slice in hand is written once of twice
WF_RUN  EQU     $40             ; RUNW has the next run
