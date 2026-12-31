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
- **Clients** (`src/`): to come, the Atari first. The machines: Atari
  400/800/XL/XE, 5200, 2600 and 7800; Apple II (hi-res, double hi-res) and
  IIgs; Coleco Adam, ColecoVision and MSX; Color Computer 1, 2 and 3; IBM PC
  (CGA, PCjr and Tandy, VGA); ZX Spectrum; Intellivision; NES; Master System;
  Astrocade; Channel F; Arcadia 2001; Odyssey 2; Studio II; Heathkit H89;
  Challenger 1P.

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

    make test       the server's tests
    make f1d        build/f1d, the server
    make look       docs/look: every machine's sheet, clip and the index page
    make run        the server on 127.0.0.1:9918 with three bot players racing

`build/f1bot -addr HOST:9918 -room dev1 -n 4 -laps 2` seats four players
that are not people and races them: for trying a server, and for loading
one.

docs/PROTOCOL.md is the stream between a client and the server;
docs/PLAN.md is the plan this is built to.
