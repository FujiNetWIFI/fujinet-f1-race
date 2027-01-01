# FujiNet F1 Racer on the NES

`src/nes`, for the FujiNet NES cartridge: MMC3 (mapper 4), 256K PRG, 32K
of CHR-RAM, 8K of RAM, its mailbox at $5000. `make nes` (`TEST=1`: the
rigs' build, no server). The car and the other cars are the Atari's
(`src/atari/car.s`, `others.s`); the picture is the PPU's, and
`server/internal/look/nes.go` is what it is held to.

## The picture

Two rows of words on the sky, then the sky to line 127 and the road from
128 to 239: 56 rows of two lines.

- **The road** is drawn once, straight: name table A has a line of it for
  each of the 56 rows (the far eight, then the other 48 twice: once on
  each band of ground). A frame draws nothing: on every scanline of the
  road a timed loop (`loop.s`) tells the PPU which of those lines to show
  and how far to slide it, so a row's line is shown twice and slid to
  where the road's middle is on that row. Past a screen's width either way
  the slide goes into name table B, which is ground.
- **The kerb's colour and the dash** are tiles: the road's 64 tiles are
  in CHR-RAM six times (kerb red or white, dash or none, the line), and
  the loop gives MMC3 the row's bank in the same blank.
- **The sky** slides with the car's heading at line 24 (MMC3's counter);
  the hills and the clouds are tiles of it.
- **The pictures** are sprites of 8 by 16: the player's car (32 by 21),
  the nearest four other cars (two liveries to a palette), the things
  beside the road. The PPU shows eight on a line and has 64: a picture
  goes in whole or not at all, by a count of each band of eight lines.
  (Two rows of one picture that share a band are never on one line: the
  band counts the more of the two.) The
  player's car is the same sprites every frame for a pose, so each pose is
  made once and copied only when it changes.
- **No hills** (where each row then goes), as the Atari. The ground has no
  bands in the sixteen lines under the horizon: the far rows have one
  source line each.

## The frame

    the blank     the sprites' table, the words that changed, the scroll;
                  MMC3's counter for line 23's end
    line 24       an interrupt: the sky's slide; the counter for line 124
    line 125      an interrupt that sets a third for the line after and
                  waits for it in a run of NOPs, so the third comes with
                  a cycle's doubt
    lines 127-238 the third: the timed loop, 112 lines. Before each line's
                  blank it writes the PPU's address and row; in the blank
                  (dots 257 to 320) the slide, the address's low byte and
                  MMC3's bank, eight cycles apart

A line is 113 2/3 cycles (NTSC, and a Dendy) or 106 9/16 (PAL): the loop
has both patterns, and `tools/nessim/nesrun`'s `events` says where its
writes fall (NTSC dots 261 to 314; PAL 260 to 317; a Dendy 262 to 315).

The loop has the CPU for those 112 lines, and between a line's writes some
seventy cycles to spare. In them it does the sums of a frame to come
(`rowsum.inc`): the program gives a set of tables what each row's slice
says (`road.s`: the source line, the tiles, the bend, from a ring of half
slices kept as the eye goes on) and the slide and lean at the eye; the
loop goes up the road from there, a row a row, every way through its
code the same number of cycles. An NTSC frame leaves the program some
16,500 cycles beside the loop; the rows' sums were half of that.

So a frame's work is in this order (`run.s`): the car's steps and the
rows' slices, and the set is given to the loop; the sprites of the set the
loop did the sums for last, which is handed to the blank; then what may
be late without a frame shown twice: what is in sight, the link, the
words. There are three sets of the rows' tables and two of the sprites'.
A frame is on the screen two blanks after the pad was read for it.

## The screens of words

Name table B, 24 rows of 32 (`scr.c`; the race has that table as ground:
`disp_text`, `disp_race` put each back). The PPU gives a palette to two
rows of words at a time, and a row here wants its own colours: the
letters are in CHR-RAM four times, a form each (white on the screen's
colour; white on a bar of the palette's second ink, or its third; the
screen's colour on white), and the eight seats' colours are the four
palettes' inks. Rows that share sixteen lines must want the same palette;
the screens are laid out so. The words keep off the first and last
columns, which a television hides.

## Banks

    fixed, $C000    the core: interrupts, the display, the link, the
                    sound, the screens, C's library, the wrappers
    0, at $A000     a frame's work (run.s, the car, the others, the eye)
                    and the timed loop: never switched
    at $8000:
      1, 2, 5       the pictures: copied to CHR-RAM and the name tables at
                    start-up
      3             the sprites' code and tables
      4             the rows' code
      6 (X)         the race's C, the socket, the appkeys' calls
      7 (L)         the lobby's and the rooms' screens

A call across the banks at $8000 is a wrapper in the core
(`tools/nes/far.txt`, the 7800's `mkfar.py`); `tools/nes/farcheck.py`
fails a build that calls across without one.

## The link

The cartridge's mailbox, by hand and never waited on (`nsbox.s`, the
7800's for the NES's addresses): a STATUS, a READ of exactly what waits, a
WRITE of what is queued; the bytes are taken apart where they lie in the
reply's window, 32 a frame at the most, after the frame is made. The
socket's opening and closing and the appkeys are calls that are waited
for (`nsbox.c`). No library.

## The sound

The engine is the triangle, 36 Hz at a standstill to 122 at the gear's
best, and the first pulse an octave over it on the same timer; the tyres
are the noise; the cues the second pulse, or the noise for a bump and a
wreck (`snd.s`). PAL's slower clock has its own scale for the engine.

## The pad

The cross steers; up and down are the gears, a push each. A brakes. The
throttle is the game's own until START gives it to B, and takes it back.
SELECT leaves. On the screens of words: A takes, START is done (the name
is a wheel of letters), SELECT goes back.

## The gates

    tools/nessim/gates.sh            the picture (290 places, every pixel), the car,
                                     the pace (four cars lapped): NTSC, PAL, a Dendy
    tools/nessim/live.sh             a whole evening against a private server
                                     (EXTRA: tools/rigs' proxies, for lag and lost bytes;
                                     NESRUN_REGION=pal)
    tools/nessim/lostroom.sh         the room that begins a race comes spoiled
    tools/nessim/held.sh             a list with the pad held: steps a second
    tools/nessim/mamecheck.py        the picture in MAME's NES, as a second opinion
    tools/nessim/prof.py             where a frame's cycles go (nesrun's `prof`)

`nesrun` is FujiNet Go NES's core (MesenCE with the cartridge's board),
stepped a frame at a time. Its guard reads the emulator's record of every
register write: none to the PPU while it draws but the loop's own
(`tools/nessim/split.sh` says which code that is). A rig's build marks
when in the frame a set is given to the loop and handed to the blank
(`NESRUN_MARK=1`).

## What was measured (FujiNet Go NES's core, and MAME's NES; 2027-01-01)

    the picture       290 places, every pixel the model's, on NTSC, PAL and a Dendy;
                      no write the PPU could not take; in MAME 68 places each on
                      its NTSC and PAL consoles, every pixel
    the car           the scripted drive's sum is the server's (293d)
    the pace          four cars lapped for 6000 frames on each circuit: 6000 made,
                      on all three consoles
    an evening        qualifying, a race, the room, a second race, seven other cars:
                      NTSC 99.7%, 99.7%, 99.7% of frames made; PAL 99.8%, 99.8%, 99.7%
    ...150 ms of lag, a byte in a hundred frames lost
                      99.5%, 99.7%, 99.7%; 12 spoiled frames, both races won
    the lost room     the car is driven
    a held pad        6.3 steps a second on a list (PAL 7.8)
    the sound         the engine's note 46 to 116 Hz through first gear and down
                      again at each change; the cues' pitches as written

A frame that is not made in time is shown again: never a torn one. In a
race the set is given to the loop some 65 lines after the loop's end and
handed to the blank some 85 (both must be before 147). No NES cartridge
for FujiNet has been built: this is all emulation.
