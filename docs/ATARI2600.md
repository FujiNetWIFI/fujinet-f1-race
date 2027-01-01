# FujiNet F1 Racer on the Atari 2600

`src/atari2600`, for the FujiNet 2600 cartridge: 32K, fifteen banks of 2K
and a fixed half bank, with the cartridge's planes, mailbox and 36-column
words. All assembly (`make atari2600`: Macroassembler AS, in `~/asl`): one
image for an NTSC console, `f1.bin`, one for a PAL one, `f1-pal.bin`. What
the picture is held to is `server/internal/look/vcs.go` and `vcsart.go`.

## Playing it

One joystick, one button. The throttle is always on.

    left, right     steer; let go, it centres
    button          brake
    up, down        a lower gear, a higher gear
    RESET           leave: the race, the room, the list

On the screens: the stick picks (held, it repeats), left and right change,
the button takes, RESET goes back. The name and the room are kept on the
FujiNet, and a room picked in the Lobby is gone to at once. Someone who
comes while a race is on is not shown it: they wait in the room.

## The picture

The sky, 24 rows of road of four lines each, two rows of words.

- **The road** is the playfield, four colour clocks to a step; the kerbs
  are the two missiles, put to the clock on every row, which hides the
  steps. The ground's bands are the background's colour, a row at a time.
- **The kernels** are written by `tools/a26/mkroad.py`, five banks of them:
  each store is put on its cycle by the script, which fails if one cannot
  be. The player's car is part of them (a player for the body, the other
  twice for its tyres), so it costs no time.
- **One other car** (the nearest; where the rest are is the P in the words) and **one thing beside the road** (the
  nearest sign or tree) are the same two players, above the car's rows.
  Where both would be on one row the nearer has it. A missile is its
  player's colour, so a kerb beside a car is that car's for those rows.
- **Three skies**: a circuit's theme (day, dusk, desert) picks the sky's and
  the ground's colours. The theme is kept in the top bits of the first two
  letters of the circuit's name: there was nowhere else.
- No hills, no line down the middle, no gantry: the lamps are in the words.

## The frame

    NTSC: 262 lines   the blank (the road's first sums, the places), the sky
                      (more of them), the road, the words, the overscan (the
                      car, the link, the window, a letter, the sound)
    PAL: 312 lines    the same, the blank and the overscan longer

The car takes sixty steps a second on both, as the server's: every fifth
PAL frame takes two. The road is drawn again every frame.

- **Memory**: 128 bytes, the stack's six with them. Most cells are used
  twice, by parts of the frame that do not meet (`sdefs.inc`: SHARE).
- **The circuit** is fetched into the cartridge: runs of bend and things.
  The console sees a window of it that moves with the car, a write a frame.
  A circuit of more than 128 runs does not fit: the room says TOO LONG A
  LAP and a start is refused.
- **The link** in a race is a step a frame: the bytes waiting, a read, a
  piece of a moment decoded, our own word. In a race nothing waits for the
  cartridge.
- **The words** are the cartridge's 36 columns. In a race its kernel's last
  bank is entered late (firmware #2863 keeps the cycle), and one letter is
  written a frame, those that changed first.
- **Without a race** whatever bank is at work calls POLL at least every 300
  cycles, and the frame is taken from there (`poll.inc`, `sscr.asm`), so a
  slow answer, or a slow cartridge, never holds the picture.

## The sound

Voice 0 is the engine, its note by gear and speed, dropping at each change
up. Voice 1 is the nearest thing to hear: the wreck, the five lamps and the
green, the grass, the kerb, the tyres; and the menus' cues.

## The gates

    tools/a26/spike.sh         an image (LINKED=1: the client; without, the rig's
                               that drives itself; PAL=1)
    tools/a26/check.sh N       N places of the lap in Stella against the model,
                               every clock
    tools/a26/drive.sh N       the stick wiggled, a wreck, a bump, the car's script
    tools/a26/margins.sh       the time left at each wait, at the least
    tools/a26/evening.sh DIR   a whole evening against a private server (PAL=1
                               LINES=312; EXTRA: tools/rigs' proxies; LAG: below)
    tools/a26/walk.sh DIR ...  screens by hand, to a sheet
    tools/a26/rate.sh          how often our word goes and a moment comes

Everything runs in Stella, FujiNet Go 2600's core with its FujiNet in the
same process. Stella's cartridge does a job inside the store that asks for
it; the real one takes its time. `LAG=3500,260,40` (and `LAGTXN`,
`LAGOPEN`) gives Stella's the real one's likely times
(`tools/a26sim/mklag.py`).

