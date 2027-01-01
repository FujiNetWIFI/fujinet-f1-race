# FujiNet F1 Racer stream protocol (version 1)

One TCP connection per client: FujiNet's `N:` device on the 8-bits, a socket
elsewhere. The constants are in `server/internal/proto/`. Multi-byte numbers
are little-endian.

The server draws nothing. Each client holds the circuit, draws its own road
and drives its own car on the shared car model (`server/internal/car`, sixty
steps a second on every machine). It tells the server where its car is about
ten times a second; the server tells it where the others are, runs the lamps
and the clock, counts the laps and keeps the order.

## Framing

Every frame is COBS-encoded and ends in a `0` byte. Decoded, a frame is

    type, payload..., sum1, sum2

`sum1`/`sum2` are Fletcher-16 (mod 255) over type and payload. A decoded
frame is at most 128 bytes, so a payload is at most 125. A receiver that
loses or garbles a byte drops that frame and finds the next at the next `0`.

## Flow control

The server keeps at most 192 encoded bytes on their way to a client. The
client counts every byte it takes from the stream, mod 256, and says so
(`C`) at least every 48 bytes.

The room, the table and the circuit's pieces wait for room in that window.
A moment (`g`) never waits: when one is due and there is room, it is made
fresh; when there is not, it is not sent at all. A client that is behind
gets fewer moments, never old ones.

A byte lost on the way is counted by the server and never by the client, so
the window would stay that much smaller for good. A client that has heard
nothing for a second sends a quiet credit (`C taken, 1`); if the server has
sent nothing for half a second either, it takes the client's count for its
own.

Nothing is acknowledged. What must arrive can always be asked for again:
every moment carries the numbers of the room and the table as they now are,
and a client whose own differ sends `R`. A piece of the circuit that does not
come is asked for again.

A client takes the phase for its screen from a moment only when the
moment's room is the one it holds. The room that begins a race says who is
in it; if that frame came spoiled, a client that went by the moment after
it would go in with the seats it had, and watch its own race.

## Client → server

| type | payload | meaning |
|---|---|---|
| `H` | 22 bytes, below | hello: sit down in a room (or watch) |
| `T` | (1: dev rooms too) | list the rooms |
| `L` | first16 | list the circuits, six from that number |
| `A` | seq, act, a, b16 | an action; seq is never 0, a repeated seq is not taken twice |
| `S` | 10 bytes, below | where my car is |
| `M` | off16, len | send me that piece of the circuit's bytes |
| `R` | — | send the room and the table again |
| `C` | taken (, 1) | credit; with a second byte of 1, a quiet credit |
| `P` | — | keepalive (answered with `p`) |
| `B` | — | leave and hang up |

A client not heard from for thirty seconds is dropped.

### `H` hello

| byte | |
|---|---|
| 0 | version (1) |
| 1 | flags: 1 watch only |
| 2-9 | room id, NUL padded |
| 10-17 | name, NUL padded |
| 18 | platform (`Plat*`) |
| 19 | caps: 1 `CapWindow`, the client holds only a piece of the circuit at a time; 2 `CapBoards`, send the table only while qualifying's times or the result are shown, or when asked (`R`) |
| 20 | how many other cars a moment may hold, 1 to 7 |
| 21 | moments a second it wants, 1 to 15 |

### `S` car

| byte | |
|---|---|
| 0-1 | the client's own count of steps |
| 2-3 | slice |
| 4 | the top eight bits of the fraction of a slice |
| 5 | across, signed: 64 is the road's edge |
| 6-7 | speed |
| 8 | flags: bits 0-1 the gear, 4 braking, 8 wrecked, 16 off the road |
| 9 | the wheel, signed, -32 to 32 |

The server believes a car only as far as the fastest car could have gone in
the time: a tick's worth of the best speed for every tick, thirty ticks of it
kept by for a line that stutters. A car never goes backward.

### Actions

| act | a, b | |
|---|---|---|
| 1 `ActSet` | setting, value | the host changes a setting, in the waiting room |
| 2 `ActStart` | — | the host starts |
| 3 `ActStep` | setting, 1 or 0 | the host takes the circuit after this one in the library (1) or the one before (0), round and round: for a client with no list to pick from |

Settings: 0 the circuit's number, 1 laps (1-20), 2 bots (0-7), 3 their skill
(0-2), 4 a qualifying lap (0, 1).

## Server → client

| type | payload | meaning |
|---|---|---|
| `h` | seat (255: watching), tick16 | welcome |
| `e` | code | an error: 1 version, 2 no such room, 3 full, 4 not the host, 5 a bad argument |
| `t` | which, of how many, id (8), name (12), people, phase | a room of the list: a frame each |
| `l` | total16, first16, n, then n of: number16, slices16, theme, name (12) | the circuits |
| `r` | below | the room |
| `q` | rev, phase, n, then n rows of 8 | the table, in order of place |
| `m` | off16, bytes | a piece of the circuit |
| `g` | below | a moment |
| `p` | — | answer to `P` |

### `r` room

| byte | |
|---|---|
| 0 | rev: changes whenever anything here does |
| 1 | phase |
| 2 | your seat (255: watching) |
| 3 | the seq of your last action that was looked at |
| 4-13 | the five settings, 16 bits each |
| 14-15 | the circuit's length in bytes |
| 16-17 | the circuit's Fletcher sum |
| 18- | eight seats of 9: flags (1 taken, 2 a bot, 4 in this race, 8 the host), name (8) |

A circuit whose length or sum is not the one a client holds is fetched again.

Phases: 0 the waiting room, 1 qualifying's lamps, 2 the qualifying lap, 3 its
times shown, 4 the race's lamps, 5 the race, 6 the winner is home and the
rest finish their lap, 7 the result.

### `q` a row of the table

| byte | |
|---|---|
| 0 | seat; bit 7: home |
| 1 | laps done |
| 2-4 | best lap, hundredths of a second (0: none) |
| 5-7 | qualifying: the lap; the race: the whole of it, once home |

### `g` a moment

| byte | |
|---|---|
| 0-1 | the server's count of sixtieths |
| 2 | phase << 4 \| lamps (0 dark, 1-5 red, 6 green) |
| 3-4 | sixtieths until the lamps go green (FFFFh: not counting) |
| 5-7 | your clock, hundredths of a second |
| 8 | your place, 1-8 (0: not in the race) |
| 9 | your laps done |
| 10 | the room's rev |
| 11 | the table's rev |
| 12 | n, the cars that follow: the others, nearest first |
| 13- | n of 7: seat \| flags << 3, slice16, fraction (top 8 bits), across, speed >> 6, wheel |

The lamps count down in the moments so that every client starts its own car
at the same tick whatever its line's delay: a client sets its own clock by
"sixtieths until green" and goes when that runs out.

Between moments a client carries the other cars forward at the speeds it was
told. A watcher is sent the cars nearest the leader.

While the lamps are lit, the first car of a seated client's list is its own
(its seat is the client's): where the room has put it, on the line for
qualifying or on the grid. That is where the client's car starts from; it
works out no grid of its own.

## The circuit's bytes

| byte | |
|---|---|
| 0 | 1 (the form of what follows) |
| 1 | theme: 0 day, 1 dusk, 2 desert |
| 2-3 | slices in a lap (a slice is 8 m) |
| 4 | runs |
| 5 | things beside the road |
| 6 | signs' words |
| 8-19 | name, padded with spaces |
| then | a run's three bytes each: slices, bend (-7 left to 7 right), rise (-7 to 7) |
| then | a thing's four: slice16, kind \| side << 4 \| 40h if turned over, which words (255: none) |
| then | the words, six letters each, padded with spaces |

Kinds: 0 a sign, 1 a tree, 2 a post, 3 a grandstand, 4 an arrow board, 5 the
line's gantry. Sides: 0 over the road, 1 left, 2 right.

## The race

- **Qualifying.** Everyone starts on the line at once, six seconds after the
  first lamp. Cars do not touch. A car's lap is from the green to its next
  pass of the line; qualifying ends when every person is home, or after four
  minutes. The times are shown for six seconds.
- **The grid.** Two by two behind the line in the order of the laps, the
  pole on the left, each row a slice behind the last and the right-hand car
  half a slice back.
- **The race.** The laps the host chose. Lap times are the server's: the
  tick a car's word put it over the line, less the time it took to come as
  far past the line as it then was. When the winner is home the rest finish
  the lap they are on, or forty-five seconds pass. The result is shown for
  fifteen seconds, and the room goes back to waiting; the bots leave.
- **Contact** is each client's own to judge, against the cars as it shows
  them (`car.Touch`): running into the back of a car slows the car behind
  and knocks it aside. A thing beside the road wrecks a car that hits it
  (`car.Hit`): it sits for two and a half seconds and is put back on the
  road.
- One who sits down while a race is on watches it and is in the next.
