# FujiNet F1 Racer on the Atari 7800

`src/atari7800`, for the FujiNet 7800 cartridge: a 128K SuperGame with the
cartridge's 16K of RAM and its POKEY. `make atari7800` (`TEST=1`: the
rigs' build, no server). The car, the other cars and the sound are the
Atari's (`src/atari/car.s`, `others.s`, `snd.s`); the picture is MARIA's,
and `server/internal/look/a78.go` is what it is held to.

## The picture

Two rows of words (320A), then 176 lines of 160A: 88 zones of two lines,
"slots", each with a display list of its own.

- **The road** is 48 rows, a slot each. A row is a ready-made strip (kerb,
  edge line, road, dash, road, edge line, kerb), one object, put where the
  left kerb should be; a near row, wider than an object can be and still
  go off the screen's left edge, is two. A zone's upper line reads its
  objects a page higher: so a strip is two lines, and the road's width is
  a line's, 96 of them; only its lean is a row's. A row's four sets of
  strips (the kerb red or white, the dash or none) are one over another,
  two pages apart: a header's page is the row's with the set in it, its
  low byte never changes. Nothing is drawn: a frame stores where each
  strip is and which, 48 times, in straight-line code
  (`gen/atari7800/rowcode.inc`).
- **The ground** is the background colour; a row on the other band of
  ground begins its list eight bytes sooner, with two objects of that.
- **The sky** is the background too: seven steps of shade and the ground's
  colour are interrupts. The far hills are two objects a slot, a window on
  a line that comes round every 256 pixels; the clouds an object each.
- **The pictures**: everything MARIA shows is kept a line a page, its last
  line lowest, so an object in a slot shows two of its lines and is two
  pages on in the slot above. The player's car is in its fifteen slots'
  lists for good (only its pages change when it leans). The other cars
  (all seven, a livery and black each: two to a palette) and the things
  beside the road are put after it, the farthest first; 30 slots of them a
  frame at the most, the cars before the things. What is in sight is
  looked for on alternate frames (cars, then things), and put where the
  road is every frame. A picture going up its slots is the frame's
  longest work after the rows, so every slot has its own lines of code
  for it, with the slot's addresses in them (`show.s`,
  `gen/atari7800/slotcode.inc`): some 70 cycles a slot, nothing counted
  or looked up. A car the frame had no room for is not looked for again
  for three of the cars' turns: a field abreast at the start of
  qualifying would be most of a frame's time otherwise, for cars that are
  not drawn.
- **No hills**, as the Atari: where each row then goes is some three
  thousand cycles of a frame that has none to spare. One grey of road: a
  second would be a palette and a store a row. No gantry: the lamps are in
  the words.

## Three sets of lists

A slot has three lists, 64 bytes each: one set is on the screen, one made
and waiting for the next frame, one being made (`dsp.s`: `dsp_made`; the
frame's interrupt gives MARIA the waiting set's list of lists). Nothing
is ever written to what is on the screen, and a frame that takes a little
longer than the screen's is shown at the screen's next all the same: it
costs a frame shown twice, not half the pace.

## Banks

    every bank but 4   $8000-$A9FF: the strips and the small pictures, the
                       same in each, so MARIA reads them whichever is in
      0 (R)            the rows' code
      1 (S)            a frame's work: the race's loop, the car, the others
      2 (P)            the pictures: what is in sight, and where
      5 (W)            ...and their headers written into the lists
      3 (X)            the race's C
      6 (T)            start-up's lists, the colours, the eye, the backdrop
    4 (L)              the lobby's and the rooms' screens, all 16K: it is
                       only in while a screen of words is on
    7, at $C000        the core (interrupts, link, sound, text, C's
                       library, the wrappers), then the tall pictures and
                       the letters

A call across banks is a wrapper in the core (`tools/atari7800/far.txt`,
`mkfar.py`); `farcheck.py` fails a build that calls across without one;
`mkrom.py` copies the strips into the banks, checks the image (no store
to the TIA's addresses, which would rewrite INPTCTRL; none into the
window but the switch's own; no read-modify-write of the mailbox) and
writes the `.a78`.

## The link

The cartridge's mailbox, by hand and never waited on (`nsbox.s`): a
STATUS, a READ of exactly what waits, a WRITE of what is queued; the
bytes are taken apart where they lie in the reply's window, twenty a
frame at the most (a byte is some hundred cycles; a moment of seven cars
is 65 of them). The socket's
opening and closing and the appkeys are calls that are waited for
(`nsbox.c`). No library.

## The controller

The stick steers; forward and back are the gears, a push each. Button 1
(a one-button stick's too) brakes. The throttle is the game's own until
SELECT gives it to button 2, and takes it back. RESET leaves. The name is
a wheel of letters: button 2 when it is done.

## The gates

    tools/a78sim/gates.sh            the picture (272 places, every pixel), the car,
                                     the pace (seven cars lapped), in MAME
    A78SIM_SYSTEM=a7800p ...         the car and the pace on a PAL console
    tools/a78sim/live.sh             a whole evening against a private server
                                     (EXTRA: tools/rigs' proxies, for lag and lost bytes;
                                     A78SIM_GO=1: on FujiNet Go Atari 7800's own core)
    tools/a78sim/lostroom.sh         the room that begins a race comes spoiled
    tools/a78sim/held.sh             a list with the stick held: steps a second
    tools/a78sim/profile.py          where a frame's cycles go, from a trace of MAME's

MAME's 7800 counts MARIA's time a line: 16 cycles, 8 or 10 a header, 3 a
byte, 6 more on a zone's last line; the 6502 has what is left of 454, a
quarter of them each. A frame of the race is about 22,000 cycles of the
program's, of which the rows are 9,400.

## What was measured (MAME's 7800 and FujiNet Go Atari 7800's core, 2026-12-31)

    the picture       272 places, every pixel the reference's; nothing written to a list on show
    the car           the scripted drive's sum is the server's (293d), NTSC and PAL
    the pace          seven cars lapped for 6000 frames on each circuit:
                      NTSC 5997, 5999, 5996 made; PAL 5999 each
    an evening        qualifying, a race, the room, a second race, seven other cars:
                      NTSC 98.2%, 99.6%, 99.6% of frames made; PAL 99.4%, 99.8%, 99.8%;
                      the Go core 98.0%, 99.6%, 99.6%
    ...150 ms of lag, a byte in a hundred frames lost
                      98.3%, 99.7%, 99.6%; 17 spoiled frames, both races won
    the lost room     the car is driven
    a held stick      7.4 steps a second on a list (PAL 8.0)

A frame that is not made in time is shown again: never a torn one. The
qualifying's are its first thirteen seconds, when all eight cars are
abreast on the line. No 7800 cartridge for FujiNet has been built: this
is all emulation.
