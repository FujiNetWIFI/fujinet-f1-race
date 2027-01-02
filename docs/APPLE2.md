# FujiNet F1 Racer on the Apple II

`src/apple2`: two programs on the same ProDOS disk as the IIgs's
(docs/APPLE2GS.md), for every other Apple II with 64K and a FujiNet on the
SmartPort. cc65, in the defoogi container: `make apple2` builds all three
and the disk, `r2r/apple2/f1.po`; `TEST=1`: the rigs' build, no server.

| Machine | What the disk starts |
| --- | --- |
| IIgs | the IIgs's own, in Super Hi-Res |
| IIe with 128K, IIc | double hi-res; **H** held or pressed while it starts: hi-res, which is faster and has less color |
| II, II+, IIe with 64K | hi-res |

The C and the 6502's car (`src/atari/car.s`, `others.s`: step for step the
server's) are shared; `server/internal/look/apple2.go` is the picture they
are held to, and `server/cmd/a2gen` writes its tables, pictures and rows.

## The picture

Seven pixels a byte, two pages: one is shown while the other is drawn.

- **Only what has changed is drawn.** Each page remembers, for every row of
  road, where its kerbs, its dash and its colours stood. A row whose kerb
  has gone right gets ground where it was; gone left, road.
- **A kerb is a piece three bytes wide** from a table: each of a byte's
  places, each width, each colour. So is a dash.
- **The cars and the things** are pictures, one for each place in a byte,
  the cars' with their drivers' colours put in as they are drawn. The rows they stood on are mended, no others.
- **Hi-res** has the eye's own six colours: the road is black, its kerbs
  violet and white, the ground green. **Double hi-res** has the sixteen: a
  grey road, red kerbs, two ranks of hills. Both halves of a line are
  written, the auxiliary memory's and the main.
- **The signs have no letters**, and the clock's word is white.
- **No hills in the road.**

## The time

The car's steps are by the clock, sixty a second, whatever is drawn. An
Apple II has no clock, so the program takes what it finds (`low.s`):

- a IIe: the blank's flag, looked at all through the drawing (`TICK`);
- a IIc: its blank's latch;
- a Mockingboard in any of them: its timer;
- a II or II+ with none: the work done is counted and its time reckoned;
  the server's count corrects it. Standing and driving are reckoned apart.

On a II or II+ any look at $C010 to $C01F takes the key that was pressed.
So there the looks at the blank's flag are written over when the program
starts (`unlook`), with the count of the work.

## The sound

A Mockingboard, looked for in every slot: the engine, its octave below or
the tyres (a squeal, the kerb, the grass), the cues. With none, the
speaker: the engine is a click at a time between the rows, and a cue a few
short runs of them.

## The keys

| | In the race | On the screens of words |
| --- | --- | --- |
| left, right, or the stick | steer | choose |
| up, down (A, Z on a II+) | a gear down, a gear up | choose |
| Space, Open Apple, button 1 | the brake | the button |
| Solid Apple, button 2 | the throttle (when AUTO GAS is off) | the button |
| G | AUTO GAS on or off | |
| ESC | leave | back; from the title, to ProDOS |

A II or II+ cannot say that a key is still down: there an arrow holds until
the other one, and the brake until another key. A stick is better.

## Memory

`src/apple2/f1h.cfg` and `f1d.cfg` have the maps. The words' screens and
the two pages of the race take turns in the same memory: the code of the
screens is packed (`server/cmd/a2pack`) in the language card's other 4K and
at the end of the main memory, and unpacked over the pages when a race ends
(1.2 seconds). Double hi-res has its pictures in the auxiliary memory.

## The gates

    tools/a2rig/auto.sh              the rigs' builds (before the others)
    tools/a2rig/gates.sh             the picture, the car, the pace, the long way: no server
    tools/a2rig/live.sh              a whole evening against a private server (EXTRA:
                                     tools/rigs' proxies, for lag and lost bytes)
    tools/a2rig/lostroom.sh          the room that begins a race comes spoiled
    tools/a2rig/held.sh              a list with a direction held: steps a second

MODE is the machine: `d` a IIe in double hi-res with a Mockingboard, `h` it
in hi-res, `n` double hi-res with no Mockingboard, `2` a II+ with none. The
rig is FujiNet Go Apple II's core with FujiNet in the same process
(`a2rig.c`; the script's commands are at its top).

## What was measured (FujiNet Go Apple II's core; 2027-01-01)

    the picture       610 places and 1800 pictures driven, both programs as they ship:
                      every byte the model's
    the car           the scripted drive's sum is the server's (293d), on all four
    the pace          pictures a second on the three circuits, alone; four cars in a bunch
      d               7.1, 10.3, 7.7; 6.3, 9.2, 7.0
      n               7.2, 10.8, 7.9; 6.5, 9.5, 7.2
      h               10.8, 13.2, 10.6; 9.3, 11.6, 9.6
      2               10.8, 13.4, 11.0; 9.4, 11.8, 9.8
    the clock         a IIe's or a Mockingboard's within 1%; double hi-res with no
                      Mockingboard up to 3% slow with cars about; a II+ with none, in a
                      race the server corrects, 2 to 6% fast, most of it standing
    an evening        qualifying, a race, the room, a second race, seven other cars: on all four
    ...150 ms of lag, a byte in a hundred frames lost
                      d and h: 8 and 6 spoiled frames, both races finished
    the lost room     the car is driven (d, h, 2)
    a held direction  8.5 steps a second on a list (the stick 7.3); the II+ 6.2

Not tried: a IIc, a 50 Hz machine, a IIe with 64K, real hardware's own
timing. The core never says that a key is held down ($C010), so in it a key
lasts a fifth of a second and the rig presses it again.
