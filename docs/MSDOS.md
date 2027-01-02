# FujiNet F1 Racer on the PC (MS-DOS)

`src/msdos`: one program so far, `F1VGA.EXE`, for a VGA or an MCGA on
anything from a 4.77 MHz 8088 up, with DOS 2.1 or later, 256K and
FUJINET.SYS (or the FujiNet card's ROM). Open Watcom, in the defoogi
container: `make msdos` makes `build/msdos/f1.img`, a 360K disk that starts
it (`F1SEL.COM` types the program for the machine); `TEST=1`: no server;
`AUTO=1`: the rigs' build, with hands for the car.

`server/internal/look/pcvga.go` is the picture it is held to, and
`server/cmd/pcgen` writes its tables, pictures and sounds.

## The picture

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

The car keeps its time (60 steps a second) however long a picture takes.

## The link

FUJINET.SYS opens the socket; then the game drives the serial port itself,
by interrupt (`uartisr.asm`, `fbnet.c`), and gives it back when it ends.
A reply is taken whole with the timer held off; the ticks that loses are
counted and made up.

## The sound

An AdLib, or any card with its chip at 388h: the engine in two voices, the
tyres, the cues, noise. With none, the speaker: the engine, by turns with
the tyres, and the cues over it.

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

    tools/msdos/engcheck.sh pc       the picture: every byte and every band the model's, in
                                     DOSBox (610 places, 1,800 pictures driven)
    tools/msdos/engcheck.sh time xt  how long a picture takes (86Box; `86`: an 8 MHz 8086)
    tools/msdos/engcheck.sh prof xt  where the time goes
    tools/dosrig/pace.sh             the car, the pace, the long way (make msdos TEST=1 AUTO=1)
    tools/dosrig/snd.sh              the engine's notes, on the speaker and on an AdLib
    tools/dosrig/live.sh             a whole evening against a private server (make msdos AUTO=1;
                                     EXTRA: tools/rigs' proxies, for lag and lost bytes)
    tools/dosrig/lostroom.sh         the room that begins a race comes spoiled
    tools/dosrig/held.sh             a list with a key held: steps a second

All but `engcheck.sh` run in MAME's IBM PC with a VGA. An MCGA has not been
run: no emulator here has one.
