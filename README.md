# FujiNet F1 Racer

A Formula race for up to eight on FujiNet, on whatever machines they have:
a qualifying lap for the grid, then a race of the host's laps, seen from
behind your own car.

Every client draws its own road, as well as its machine can, and drives its
own car on one shared car model. The server draws nothing: it runs the
rooms, the lamps and the clock, counts the laps, drives the bots and tells
each client where the other cars are.

- **Server** (`server/`, Go, standard library only): `f1d`.
- **The look** (`server/internal/look`, `docs/look/`): the reference
  renderer. It draws a race the way each machine's client would, within that
  machine's means, and is what the clients are held to. `docs/look/index.html`
  is every machine's sheet.
- **Circuit editor and viewer** (`server/internal/web`): pages `f1d` serves.
  Draw a closed line of points on a map, put signs and trees beside the
  road, and drive it at once as any machine would show it: the pages run
  the reference renderer, the track compiler and the car model themselves,
  built for the browser. A published circuit gets a number a room's host
  can pick, and an address that lets its author change it.
- **Clients** (`src/`): the Atari 400/800/XL/XE (one disk: a 64K XL or XE
  and a 48K 400 or 800 each get their own build from it), the Atari 5200
  (a 128K Super Cart), the Atari 7800 (a 128K SuperGame), the NES (MMC3),
  the Sega Master System (a 128K cartridge), the Atari 2600 (the FujiNet
  cartridge's 32K, NTSC and PAL), the Apple IIgs and every other Apple II with 64K (one
  ProDOS disk: Super Hi-Res, double hi-res, hi-res), and the PC with a VGA or an MCGA are here and play: docs/ATARI.md, docs/ATARI5200.md, docs/ATARI7800.md, docs/NES.md,
  docs/SMS.md, docs/ATARI2600.md, docs/APPLE2GS.md, docs/APPLE2.md, docs/MSDOS.md.
  To come: Coleco Adam, ColecoVision and MSX; Color Computer 1, 2 and 3; IBM
  PC (CGA, PCjr and Tandy); ZX Spectrum; Intellivision; Astrocade;
  Channel F; Arcadia 2001; Odyssey 2; Studio II; Heathkit H89; Challenger
  1P.

## Playing

The server is `fujinet.online:9918`, and the game is in the FujiNet Lobby
(lobby key 0x16), a line for each room. The images:

    tnfs://apps.irata.online/fujinet-f1/atari/f1.atr
    tnfs://apps.irata.online/fujinet-f1/atari5200/f1.a52
    tnfs://apps.irata.online/fujinet-f1/atari7800/f1.a78
    tnfs://apps.irata.online/fujinet-f1/nes/f1.nes
    tnfs://apps.irata.online/fujinet-f1/sms/f1.sms
    tnfs://apps.irata.online/fujinet-f1/atari2600/f1.bin   (f1-pal.bin for a PAL console)
    tnfs://apps.irata.online/fujinet-f1/apple2/f1.po       (an Apple II, II+, IIe, IIc or IIgs)

A room's host picks the circuit, the laps, how many of the other cars the
server drives and how well, and whether a qualifying lap sets the grid.
No FujiNet cartridge for the 7800, the NES or the Master System has been
built yet: their clients have run in emulators only (FujiNet Go Atari
7800, NES and SMS, MAME). The 2600's has been tested
in FujiNet Go 2600's Stella only, the IIgs's in GSplus, the other
Apple IIs' in FujiNet Go Apple II's core, the PC's in MAME, DOSBox and 86Box.

The game is our own: the mechanics are the genre's (a road seen from behind
the car, a qualifying lap, gears), the circuits, the cars, the signs, the
words and the sounds are original. No real circuit, team or sponsor is in it.

## Driving

Four gears. With one button: the throttle is on unless you brake, the
button brakes, up shifts down a gear and down shifts up, left and right
steer, and the wheel comes back to the middle when let go. With two
buttons the second is the throttle (or leave it to the car: AUTO GAS).

A gear pulls best in its own band: change up at its top, and down again
before a slow bend or the engine bogs. A bend throws the car outward by the
square of its speed, so slow for the sharp ones. The ground beside the road
is slow; a sign or a tree wrecks the car for two and a half seconds.

## Building

    make atari      r2r/atari/f1.atr (the 64K and the 48K builds on one disk)
    make atari5200  r2r/atari5200/f1.a52
    make atari7800  r2r/atari7800/f1.a78
    make nes        r2r/nes/f1.nes
    make sms        r2r/sms/f1.sms
    make atari2600  r2r/atari2600/f1.bin and f1-pal.bin (Macroassembler AS in ~/asl)
    make apple2     r2r/apple2/f1.po (the IIgs's program too)
    make msdos      build/msdos/f1.img
                    (SERVER=host:port: the server an image asks for with no
                    room from the Lobby; TEST=1: a rig's build with no server)
    make test       the server's tests
    make f1d        build/f1d, the server
    make look       docs/look: every machine's sheet, clip and the index page
    make editor-test  the editor and the viewer in a headless Firefox
    make run        the server on 127.0.0.1:9918 with three bot players racing

`build/f1d -stream :9918 -web 127.0.0.1:9919 -data DIR` serves the editor too
(behind a proxy, under any path: its addresses are relative), and keeps
published circuits in DIR. `-roms DIR` is a folder with `h19.bin` and
`osi.bin`, the two character ROMs, for the looks that need them; they are
not in this repository.

`build/f1bot -addr HOST:9918 -room dev1 -n 4 -laps 2` seats four players
that are not people and races them: for trying a server, and for loading
one.

`server/f1d.service` and `server/install.sh` put the server on a host;
`go run ./cmd/f1ping HOST:9918` (in `server/`) lists a server's rooms.

docs/PROTOCOL.md is the stream between a client and the server;
docs/PLAN.md is the plan this is built to. The clients' builds need cc65
(the Makefile runs it through `defoogi`, FujiNet's Docker toolchain).
