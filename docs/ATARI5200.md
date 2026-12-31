# FujiNet F1 Racer on the Atari 5200

The Atari's client (`src/atari`, docs/ATARI.md) with the 5200's own start,
controller and link (`src/atari5200`), as a 128K Super Cart for the FujiNet
5200 cartridge: `make atari5200` (`TEST=1`: the rigs' build, no server).

## Four banks

The console has 16K of RAM, so the road's rows as strips (12.4K) are in
the cartridge, and ANTIC reads them there: the bank that has them must be
in while the road is on the screen, and so must all that runs then.

    bank 3 (S)  the strips; a frame's work in assembly (the car, the other
                cars, the players, the words): in while the road is shown
    bank 2 (W)  the rows' code and tables: in from the road's bottom line
                until the rows are written (by line 94); the sky is in RAM
    bank 1 (X)  the strips again, where bank 3 has them; the race's C
    bank 0 (L)  the lobby's and the rooms' screens, the appkeys, the
                socket's opening, the sky's picture (copied to RAM)
    the core    every bank's, at the same addresses: the interrupts, the
                link, the sound, C's library, and the wrappers

A call across banks is a wrapper in the core (`tools/atari5200/far.txt`,
`mkfar.py`: a call of `far_call` and three bytes); `farcheck.py` fails a
build that calls across without one, and `mkrom.py` copies the core into
every bank and checks the image (no store into the cartridge, no read of
the bank switch from ROM, the mailbox's reads only where they belong). The
switch itself is read from RAM, and while the race is on it waits for a
row's second line, on which ANTIC reads nothing of the cartridge's: an
older cartridge serves nothing for a microsecond as it switches
(`bank.s`).

## The link

The cartridge's mailbox, by hand and never waited on (`nsbox.s`): a
STATUS, a READ of exactly what waits, a WRITE of what is queued; the
bytes are taken apart where they lie in the reply's window, with the
race's ration. The socket's opening and closing and the appkeys are calls
that are waited for (`nsbox.c`). No library.

## The controller

The stick steers by how far it is pushed (a dead zone, then three eighths
of a step: the whole lock at about a hundred of its 114); forward and back
are the gears, a push each. The lower side buttons (TRIG0) brake. The
throttle is the game's own, as on a one-button machine, until `#` gives it
to the upper side buttons, and takes it back. `*` leaves.

## The gates

    A52=1 tools/atarisim/gates.sh build/gates-a52   the picture, the car, the pace
                                                    (asim as a 5200, Atari's BIOS)
    tools/a52sim/live.sh                            a whole evening against a private
                                                    server, on FujiNet Go Atari 5200's core
    tools/atarisim/dlicheck.py -log FILE.dli        where the interrupts' stores land

The BIOS is five cycles longer than the OS in getting to a stub. On the
far hills' lines, which ANTIC has most of, the stub's WSYNC store was
three cycles from being a line late; the sky's nine stubs load their first
ink after it there, and it has seven.
