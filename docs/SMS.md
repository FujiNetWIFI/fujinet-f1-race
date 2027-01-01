# FujiNet F1 Racer on the Sega Master System

`src/sms`, for the FujiNet SMS cartridge: a Sega-mapper image of 128K, the
cartridge's RAM and its mailbox in slot 2 (the mailbox at B000h, whatever
is paged in). z88dk (zsdcc and z80asm, in the defoogi container: `make
sms`; `TEST=1`: the rigs' build, no server). The car is the Z80 machines'
(`src/z80/car.asm`, the 6502's step for step; `others.asm`); the picture
is the chip's, and `server/internal/look/sms.go` is what it is held to.

## The picture

Two rows of words on a black bar, the sky to line 95, the road from line
96 to 191: 96 rows of one line each.

- **The road** is drawn once, straight: the tile map has a line of it for
  each of the 96 rows, the road's middle at pixel 128. The chip shows a
  line of the map on the same line of the screen, slid sideways by a
  register it reads once a line: a timed loop writes the slide for every
  line, so a row is one line, put where the road's middle is on that row.
- **The map comes round.** It is as wide as the screen, so what is slid
  off one side would come back on the other. The left eight pixels are
  masked (the chip does that), and where the road would come back its
  tiles are written as ground, a row of tiles (eight lines) at a time,
  from the slides of the first and the last of the eight. Where the eight
  lines' slides differ, a strip beside the mask, as wide as the difference
  at most, is ground where it should be road or road where it should be
  ground: the model has the same strip.
- **The ground's band, the kerb's colour, the dash and the road's own
  colour** are four colours of the palette, side by side. The loop writes
  three of them before every odd line, while the beam is off the screen:
  the first three, or the last three when the road's colour has to change
  (the line across it). A line's colours are its own row's if it is even,
  the next line's if it is odd. The farthest eleven lines are plain: one
  ground, a red kerb, no dash.
- **The sky** (three blues, two ranges of hills, clouds) slides with the
  car's heading; the two rows of words do not slide (the chip keeps them).
- **The pictures** are sprites of 8 by 16, fifteen colours between them:
  the player's car (32 by 21, three poses: the chip cannot turn a sprite
  over), the nearest four other cars, the things beside the road. The
  chip shows eight on a line and has 64: a picture goes in whole or not at
  all, by a count of each band of eight lines. The player's car is a line
  under its row, so that its two rows of sprites fill two bands each and a
  car just in front has room in them.
- **Another car's colours are its own**, and the sprites have one palette:
  so each of the four cars shown has an area of sixteen tiles and two
  colours of the palette. When the width a car needs changes, that
  width's tiles (the image has them four times, a car's two colours in
  each) are loaded into a fifth area, two sprites a blank, while the car
  is shown at the width it had; then the areas change hands.
- **No hills**: a line of the map is where it is.

## The frame

The chip reads the slide 3 cycles before it asks for a line's interrupt,
and 25 cycles after that the line's picture begins; a colour written
while the beam is on the picture shows as a dot there. So from line 94 to
line 191 the processor is in a loop of exactly 228 cycles a line
(`gen/sms/loop.asm`, written by smsgen), in step with the beam: the line
counter's interrupt before line 89 saves the registers and sets the loop
up, then the processor sleeps (HALT) for the next lines' interrupts, which
find it at rest, and goes when the chip says the line is 94. Each pair of
lines: the two slides, the three colours (211, 223 and 235 cycles after
the line's interrupt: the beam is off the screen from 205 to 244), and the
sums of two rows of a frame to come.

Those sums are where the road is on each row: the row's slide on by the
lean, the lean on by the row's bend. The loop does them in the cycles it
has between a line's writes, into a set of the rows' tables; there are
three sets (one on the screen, one being given its sprites, one being
made) and a fourth for the loop when the program has nothing ready.

The program's frame (`run.c`):

1. the pad, the cars' steps, the clock;
2. the eye and the sky (`road_pre`), the rows' bends for the loop's sums
   (`road_w`), and the set is given to the loop (`disp_go`): before line
   89, or the loop's sums are a frame late;
3. the sprites of the set whose sums the last loop did (`spr_place`), the
   tiles to cut for it (`road_cuts`), and it is handed to the blank
   (`disp_pub`): also before line 89;
4. the colours of the set just given (`road_ev`), what is in sight for it
   (`spr_look`), the link, the words.

The blank writes the sprites' table, a car's tiles, the words that
changed, the tiles that are cut or come back.

What the slices say is made by runs: a table says which row is the first
of each slice (and half slice), and a run's bytes are written by a jump
into a row of pushes or stores as long as the run.

## The screens of words

24 rows of 32 in the tile map, written to the chip directly (the blank
has only the clock and the sound while they are up). A tile takes one of
the chip's two palettes and every row wants its own colours, so the 64
letters are in the chip's memory seven times, a form each: white on the
screen's green; white on a bar of one of four colours (with the two
palettes, the eight seats' colours; a title and a heading have the first
two); dim; and the screen's colour on white, for the row the pad is on.

## Banks

| Bank | In slot 2 when | What |
| --- | --- | --- |
| 0-1 | (fixed, 0000h-7FFFh) | the program |
| 2, 3 | the loop runs | the loop, four copies: a set of rows each |
| 4 | the race's screen is put up | the race's tiles, the map, the colours |
| 5 | the blank loads a car's tiles; the screens' letters are made | the other cars' tiles, four times; the letters |
| 6 | the sprites are looked for and placed, the cuts worked out | that code and its tables |

The circuit is in the cartridge's RAM in slot 2 the rest of the time. The
interrupt puts back what the program had there.

## The link

`nsbox.c`: the cartridge's mailbox worked a step at a time, never waited
on in a race (the NES's, in C): a STATUS, a READ of exactly the bytes that
wait, a WRITE of the frames queued. The bytes are taken apart where they
lie in the reply's window, 32 a frame in a race.

## The sound

The console's SN76489 (`snd.asm`). The engine is the noise channel as a
tone: its periodic noise clocked by the third tone channel, which is
silent, is a sixteenth of that channel's note, low enough for an engine;
it has the NES's pitches. The cues (the lamps, the green, a bump, a wreck,
the flag, the menus' own) are notes on the first tone channel or bursts of
white noise, which the engine gives up for them. Every byte to the chip is
the blank's.

## The pad

| | In the race | On the screens of words |
| --- | --- | --- |
| left, right | steer | choose |
| up, down | a gear down, a gear up | choose |
| 1 | the brake | the button |
| 2 | the throttle (when AUTO GAS is off) | |
| Pause | AUTO GAS on or off | RETURN |
| 2 held + Pause, or Reset | leave | back |
