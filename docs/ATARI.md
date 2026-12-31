# FujiNet F1 Racer on the Atari 8-bit

How the Atari client holds sixty frames a second, and what it costs.

## The picture

Nothing is drawn. The road is 48 rows of ANTIC mode D (two scanlines
each); every row is a ready-made strip, one for each of its four pixel
shifts, and a frame is the address in each row's display-list entry.
`server/cmd/atarigen` writes the strips and every table from the server's
own road and car numbers, and `server/internal/look/atari.go` and
`atarispr.go` are the exact model of the screen: the picture gate
(`tools/atarisim/gates.sh`) compares the two pixel for pixel at 255 places.

- **Colours** change down the road with the zones (kerb, grass, tarmac
  shades): a chain of 27-byte interrupt stubs in RAM, each `pha / lda # /
  sta WSYNC / four stores`. The ground, the road and the kerb are in by
  cycle 20 of the line; the centre-line paint, which is mid-road, is the
  fourth store (cycle 27 to 38).
- **Sky**: blank lines (no DMA), clouds and far hills as strips slid with
  HSCROL; a scroll rewrites one byte of each strip's address.
- **One display list, one set of stubs**, written straight in: `road_sync`
  waits for the beam to leave the road's bottom row, and the rows are done
  before it is back at the top one (by line 96 of 127 at worst in the
  gates). What the stick did is on the screen the next frame.
- **The rows** are 48 copies of the same code with each row's numbers in
  it (`ROWN`/`ROWF`, `gen/atari/rowcode.inc`): about 146 cycles a row,
  10,000 a frame.
- **Players**: the player's car is P1+P2 (livery), P3 (white), M2+M3
  (tyres). Over its lines the same players are the three nearest far
  things, handed back by an interrupt on row 21. P0 and M0+M1 are the
  nearest near thing. What is in sight is worked out in the time a frame
  has left over (cars one frame, roadside things the next); putting it up
  is short and comes right after the rows.
- **The start's lamps** are the four players and the four missiles side
  by side over the second row of words, each its own colour.

## Memory: two builds

The strips are 12.3K. On a 64K XL/XE they live in the RAM under the OS
ROM (`$C000-$CFFF`, `$D800-$FC1F`) with the tables only the race reads;
`start.s` loads each chunk at `$4000` and moves it up, and the ROM is
switched out while the race's screen is on (`os_off`: the 6502's vectors
in that RAM point at our NMI entry, which is the OS's cycle for cycle, and
at the serial port's own IRQ).

A 48K 400/800 has its own build (`make atari48`, `src/atari/f148.cfg`,
`ATARI48` in the sources, `look.Atari48K` in the model): everything under
`$C000` with the OS always in. Its sky is plain (no clouds, no hills, no
heading), and its near rows' edges fall on even pixels, so their strips
are in two shifts, not four. Even so it is not all in memory at once: the
screens of the lobby and the waiting room, the appkeys and the start-up's
own code are an overlay, `MENU.OVL`, that has `$8000-$95FF` by turns with
the road's first strips, `RACE.OVL`. `ovl.s` reads either from the game's
disk by its sectors, with the stream standing still: the strips when a
race begins, the screens when the room waits again (about three seconds
each).

One disk has both (`make atari`): `F1.COM`, which picoboot starts, then
`F148.COM` and the two overlays. On a machine with no RAM under its OS,
`F1.COM`'s first chunk moves a small loader to page 5 and loads `F148.COM`
in its place (`start.s`, the segment `CHAIN`).

## The race's loop

`run.s` is the whole of a frame: the stick, the car's steps (`car.s`, the
server's model step for step), the other cars' (`others.s`), the lamps'
countdown, the clock and the speed on the screen, the server's moments
taken apart as they come and our car's word sent. It returns to C
(`drive.c`) only for what is rare. The link (`nstream.s`) decodes a frame
as its bytes arrive, fourteen a frame, and sends one at a stroke.

What a frame has for C (the link's housekeeping once a second, a frame
from the server that is not a moment, a moment that changes the lamps, our
place or our laps) is given in the time the frame would wait for the beam,
before the look for what is in sight, which that frame goes without, and
only in a frame that has enough time left: given at a frame's start, it
cost that frame one time in three. And a frame that is late already (the
players' pictures were long in the painting) takes nothing on: nothing
from the link, no new picture of our own car. A rig's build keeps the last
frames that came late to the wait, and what they had done (`miss_log`).

## Interrupts that an IRQ hides

A 6502 that has begun an IRQ's entry four cycles before an NMI never takes
the NMI. With a byte from the link every half a millisecond, a real machine
would lose a display list interrupt every few seconds (a stub not run, and
every colour under it a stretch late for a frame), and now and then a
vertical blank. ANTIC knows it asked (NMIST), and every handler of ours
answers it (NMIRES: the stubs' tails, the text screen's interrupt; the OS
does for the blank). So an IRQ handler that finds NMIST still set, twice
running, has hidden one, and runs it from there as if interrupted by it
(`nstream.s`: `HIDDEN`): the stub's WSYNC is still on the interrupt's own
line. `tools/atarisim/asim-hw` is the emulator with that way of the
hardware's (`hardware.patch`); `live.sh` on it checks that every one it hid
was run.

## The budget (NTSC, the race's screen on)

19,300 CPU cycles a frame for the program (`calib.s` measures it). The
road takes about 10,000; the car, the other cars and the upkeep 1,500; the
players 1,500 to 2,500; the link what comes (a byte in is 61 cycles of
interrupt and 65 of decoding).

## The gates

    tools/atarisim/gates.sh          the picture, the car, the pace (no server)
    PAL=1 tools/atarisim/gates.sh    ...on a PAL machine
    K48=1 tools/atarisim/gates.sh build/gates-48    ...the 48K build, on an 800
    tools/atarisim/live.sh           a whole evening against a private server
                                     (K48=1: the 48K build; PAL=1)
    tools/atarisim/dlicheck.py -log  where the interrupts' stores land
    tools/atarisim/held.sh           a list with the stick held: steps a second
    A52=1 tools/atarisim/gates.sh build/gates-a52    the 5200's (docs/ATARI5200.md)
