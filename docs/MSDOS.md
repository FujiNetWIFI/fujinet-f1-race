# FujiNet F1 Racer on the PC (MS-DOS)

`src/msdos`: three programs on one 360K disk, and `F1SEL.COM`, which looks
at the machine and types the right one's name. Each hands over to another
if it is typed on a machine that is not its own.

| | For | The race |
| --- | --- | --- |
| `F1VGA.EXE` | a VGA or an MCGA, 256K | mode 13h, 320 by 200 in 256 colours |
| `F1JR.EXE` | a PCjr of 128K, a Tandy 1000 | mode 8, 160 by 200 in 16 colours |
| `F1.EXE` | anything else: a CGA, an EGA, 192K | mode 4, 320 by 200 in 4 colours |

All want DOS 2.1 or later and FUJINET.SYS (or the FujiNet card's ROM), and
run from a 4.77 MHz 8088 up. Open Watcom, in the defoogi container: `make
msdos` makes `build/msdos/f1.img`, which starts the game; `TEST=1`: no
server; `AUTO=1`: the rigs' build, with hands for the car.

`server/internal/look/pcvga.go` and `pcbit.go` are the pictures they are held
to, and `server/cmd/pcgen` writes their tables, pictures and sounds.

## The VGA's picture

Mode 13h, 320 by 200 in 256 colours, written straight to the screen: an
MCGA has no second page, and an XT no time to copy one.

- **The bands are the palette's.** Each of the lowest 96 lines has its own
  ground and its own tarmac. A band that moves on changes colours, in the
  retrace, and no byte of the screen.
- **Only what moved is written.** A road that shifts two columns is six
  strips two columns wide a line.
- **Cars, signs and trees** are put together with the road behind them in
  memory, between their ends, and copied once. Nothing flickers.
- **The player's car stays on the screen**: the road is drawn round it.
- **The backdrop** turns with the road and does not move with the hills.
- **The hills in the road** are drawn.

How long a picture takes, in 86Box, on a hard drive of 150 pictures, half
of them with seven cars in sight:

| | The middle | The mean |
| --- | --- | --- |
| IBM XT, 4.77 MHz 8088, 8-bit VGA | 176 ms | 215 ms |
| 8 MHz 8086 with its own VGA | 79 ms | 98 ms |

## The CGA's and the PCjr's picture

One engine (`src/msdos/bit`) for both: each has 80 bytes a line in two banks
of 8K, four pixels a byte or two. A CGA's greys, hills and light grass are
dots of two colours, other ones on the odd lines.

- **A road line is written in one go** from ready-made pieces of kerb and
  line, and ground is written only where its colour or its edge moved.
- **Lines with pictures on them** are put together in memory and copied.
  The player's car stays: the road is drawn round it.
- **The hills and clouds** are unpacked once a race into memory DOS has to
  spare (4.6K), and copied as the road turns. With none to spare they are
  unpacked a line at a time.
- **Words are the text mode's**, 40 columns in 16 colours.

| | The middle | The mean |
| --- | --- | --- |
| IBM XT, 4.77 MHz 8088, CGA | 161 ms | 198 ms |
| PCjr, 128K | 220 ms | 266 ms |
| Tandy 1000 SX | 90 ms | 108 ms |

`tools/msdos/memcheck.py` says what each program takes, and stops the build
if F1JR would not load on a PCjr of 128K.

The car keeps its time (60 steps a second) however long a picture takes.

## The link

FUJINET.SYS opens the socket; then the game drives the serial port itself,
by interrupt (`uartisr.asm`, `fbnet.c`), and gives it back when it ends.
A reply is taken whole with the timer held off; the ticks that loses are
counted and made up.

A PCjr's keyboard is read bit by bit, 4 ms a code with interrupts off, and a
held key sends codes all the time: with the BIOS's own routine the serial
port loses bytes each time, and a race steered with the keys loses its link.
The game's own (`uartisr.asm`'s `kb_nmi`) has the same timing and takes the
serial port's bytes between the bits.

## The sound

F1VGA and F1: an AdLib, or any card with its chip at 388h: the engine in two voices, the
tyres, the cues, noise. With none, the speaker: the engine, by turns with
the tyres, and the cues over it. F1JR: the machine's own SN76496, the engine
in two voices that beat, the cues in the third, and its noise.

## The keys

| | In the race | On the screens of words |
| --- | --- | --- |
| left, right, or joystick A | steer | choose |
| up, down (or A, Z) | a gear down, a gear up | choose |
| Space, button 1 | the brake | the button |
| Ctrl, button 2 | the throttle (when AUTO GAS is off) | |
| G | AUTO GAS on or off | |
| ESC | leave | back; from the title, to the FujiNet lobby |

## The gates

    M=cga, jr or vga (engcheck), VER= the same (the rigs): which program; vga if none is said
    tools/msdos/engcheck.sh pc       the picture: every byte and every band the model's, in
                                     DOSBox (610 places, 1,800 pictures driven); TIGHT=1: as
                                     with no memory to spare
    tools/msdos/engcheck.sh time xt  how long a picture takes (86Box; `86`: an 8 MHz 8086)
    tools/msdos/engcheck.sh prof xt  where the time goes
    tools/dosrig/pace.sh             the car, the pace, the long way (make msdos TEST=1 AUTO=1)
    tools/dosrig/snd.sh              the engine's notes, on the speaker and on an AdLib
    tools/dosrig/live.sh             a whole evening against a private server (make msdos AUTO=1;
                                     EXTRA: tools/rigs' proxies, for lag and lost bytes)
    tools/dosrig/lostroom.sh         the room that begins a race comes spoiled
    tools/dosrig/held.sh             a list with a key held: steps a second
    KEY=F5 tools/dosrig/live.sh      the evening with a key held all through (the PCjr's keyboard)

All but `engcheck.sh` run in MAME: an IBM PC with a CGA or a VGA, or a PCjr
of 128K (`pace.sh` and `snd.sh`: 640K, for the circuits in the test build).
An MCGA has not been run: no emulator here has one. `VER=tandy`: a Tandy 1000 SX, for `pace.sh` and
`snd.sh`.
