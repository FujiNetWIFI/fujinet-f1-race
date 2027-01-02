# FujiNet F1 Racer on the Apple IIgs

`src/apple2gs`: a ProDOS 8 disk that starts by itself, for a IIgs of either
ROM with its own 256K and a FujiNet on the SmartPort. cc65, in the defoogi
container: `make apple2gs`; `TEST=1`: the rigs' build, no server. The C and
the 6502's car (`src/atari/car.s`, `others.s`: step for step the server's)
run in bank 0 in emulation mode; the picture is 65816 code in bank 1, and
`server/internal/look/iigs.go` is what it is held to. The code for the
rows, the pictures, the sky and the tables are written by
`server/cmd/gsgen`.

## The picture

Super Hi-Res, 320 by 200, sixteen colours a line from sixteen palettes.

- **The road is in fill mode**: a pixel of colour 0 is the colour before
  it. A row of road is at most eight changes of colour, a byte each, and
  the machine fills the rest. The ground's band, the kerb's colour and the
  dash are the line's palette, not its pixels: a row whose road has not
  moved costs a byte however fast the car goes.
- **A row's code is its own**, written out: take its old changes off, put
  the new ones on. Where a row stands is a word (the road's middle, and
  which of a byte's two pixels). A row partly off the screen has its eight
  places looked at one by one.
- **The sky** is fill mode too: the hills' and the clouds' changes are two
  chains of stores in the order of their places, and only the part in
  sight is run. What has gone past the left edge is the colour its line
  begins with. Seven palettes are its shades.
- **The cars and the things** are pictures in the ordinary way, their
  lines ending with the colour the row goes on in. The other cars are
  painted in their drivers' colours once for each size they come to. The
  player's car has its front wheels' three positions and its tyres' turn.
- **A car that hides another** but for a sliver is drawn alone: the
  server's cars keep together, and seven of them in the room of two cost
  more than all the rest.
- **No hills in the road.**

## The frame

The engine reckons the next picture, then draws it in the order of the
beam: the last pictures off, the rows from the bottom up, each picture as
soon as the row it stands on is there, the words, the sky. The beam comes
to the road 170 lines after the blank begins, so a picture need not begin
with the blank: it may begin as late as leaves it ahead of the beam all
the way, by how long the last one took. One or two in a hundred
are overtaken and show a seam for a frame.

The car's steps are by the clock, sixty a second, whatever is drawn.

## Memory

`src/apple2gs/f1.cfg` has the map. Bank 0: the C, the rows' words, the
circuit. Bank 1: the engine; its language card the larger pictures, and in
the card's other 4K the sky's chains. Bank $E0's old hi-res pages: more
pictures and the sound's waves. Bank $E1: the screen. The loader
(`tools/a2loader`) reads the one file a piece at a time; it turns the
shadowing off first (bank 0's pages are written through to $E0 otherwise,
over the pictures), and the game puts it back when it leaves.

## The link

`link.s`: FujiNet's network device by SmartPort calls. A call holds the
machine while the bus works, so the stream is asked about only every second
sixtieth, and not for a while after a moment has come; everything that
waits is read at once, and a frame goes out in one write.

## The sound

The Ensoniq: our engine (twelve harmonics, and the same an octave down and
a little sharp), the nearest other car's, the tyres (a squeal, the kerb, the
grass), two voices of cues. A voice is two oscillators, one for each side of
a stereo card.

## The keys

| | In the race | On the screens of words |
| --- | --- | --- |
| left, right, or the stick | steer | choose |
| up, down (A, Z) | a gear down, a gear up | choose |
| Space, Command, button 1 | the brake | the button |
| Option, button 2 | the throttle (when AUTO GAS is off) | the button |
| G | AUTO GAS on or off | |
| ESC | leave | back; from the title, to ProDOS |

## The gates

    tools/gssim/gates.sh             the picture, the car, the pace, sixteen long drives
    tools/gssim/live.sh              a whole evening against a private server (ROMVER=3: the
                                     other ROM; EXTRA: tools/rigs' proxies, for lag and lost
                                     bytes; GSRIG_SPMS=5: a SmartPort call takes 5 ms)
    tools/gssim/lostroom.sh          the room that begins a race comes spoiled
    tools/gssim/held.sh              a list with a direction held: steps a second

The rig is GSplus's core with FujiNet in the same process (`gsrig.c`; the
script's commands are at its top). If the machine runs wild and takes
GSplus down with it, `gsrig.out` has its last steps and the last time it
left bank 1.

## What was measured (GSplus's core; 2027-01-01)

    the picture       305 places, every pixel the model's; in 13 of those with cars
                      side by side, one or two pixels between two cars are not
    the car           the scripted drive's sum is the server's (293d)
    the pace          pictures a second on the three circuits: alone 41 to 53;
                      seven cars about it 30 to 45; the slowest half second 18
    an evening        qualifying, a race, the room, a second race, seven other cars:
                      37, 47 and 47 pictures a second
    ...150 ms of lag, a byte in a hundred frames lost, ROM 03
                      40, 47, 47; 15 spoiled frames, both races won
    ...a SmartPort call 5 ms
                      29, 39, 40 (at 10 ms: about 30, the clock 1% slow)
    the lost room     the car is driven
    a held direction  7.4 steps a second on a list (the stick: 7.6)

Not tried: a 50 Hz machine, and the real one's own timing of its slow
memory.
