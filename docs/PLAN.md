# FujiNet F1 Racer: plan

## What it is
- A behind-the-car Formula racer for up to 8 on FujiNet. One qualifying lap sets the grid, then a race of the host's chosen laps (1-20). Bots fill empty seats.
- Our own game: the genre's mechanics only. Original tracks, cars, signs, font, sounds; no Namco art, music or voice, no real circuits, teams or sponsors.
- Repo here (`/home/thomc/fujinet-f1-race`), laid out like Golf (`server/`, `src/`, `tools/`, `docs/`), built in defoogi. Local git only until you say push.

## How it differs from Golf
- Golf's server draws every picture. Here each client draws its own road every frame, as well as its hardware can. The server draws nothing.
- Server `f1d` (Go, stdlib only): rooms, lobby, track library, editor, race control (lights, official clock, laps, order), bots, and passing car positions between clients.
- Each client drives its own car on one shared car model: fixed point, tables generated from the Go source, 60 steps a second on every machine whatever its frame rate. No machine has a faster car.
- Link: Golf's framing, credit window, menus and room screens reused. A client sends its car about 10 times a second (place on track, across, speed), gets the other seven the same way and runs them forward in between. Old updates are dropped, never queued.
- Lap times come from the server's clock. Contact: each client judges its own car against the cars it shows, and the car behind loses speed. Signs wreck the car, grass slows it.

## Tracks, editor, viewer
- A track is a closed loop of segments: length, bend, kerbs, signs and scenery each side, a theme. Sent whole; tiny-RAM machines get a rolling window ahead of the car.
- Web editor served by `f1d`, as Golf's: draw the loop on a map, place scenery, test-drive it in the page in any machine's look (the reference renderer built to WASM from the same Go), publish for a number.
- Viewer page: the map, and a lap flown in each machine's look. Three original built-in tracks.

## Controls
- One button: throttle is automatic, the button brakes, up shifts to a lower gear, down to a higher one, left and right steer, the wheel centres itself when let go.
- Analog steering where the machine has it (5200 stick, paddles, Apple II, CoCo and PC joysticks).

## Picture (Golf's 21 machines)
- Road by the scanline at 50/60 fps, cars as hardware sprites in size sets: Atari 800 and 5200 (ANTIC, DLIs, players), 2600 (its own kernel), 7800 (MARIA lists), Master System (line interrupts), NES (timed scroll splits), Apple IIgs (fill mode, a palette a line), PC VGA.
- Bitmap, only the changed edge spans redrawn, stripes by attribute or palette: Apple II HGR and DHGR, CoCo 1/2 and 3, PC CGA and PCjr/Tandy, ZX Spectrum, Adam, ColecoVision, Astrocade, Channel F, Studio II, Arcadia.
- Cards and characters: Intellivision (GRAM edge cards, MOB cars), OSI C1P (ROM blocks, its car characters), H89 (H19 graphics at the terminal's pace), Odyssey 2 (grid, ROM characters, four sprites).
- Every machine shows sky and horizon, striped road and kerbs, signs, up to 7 other cars by size, speed, gear, lap, time, place.

## Sound
- Engine pitch from the revs in each gear (two voices beating where the chip has them), tyre squeal, kerb rumble, crash, start lights, a short original theme.
- Per chip: POKEY, TIA, SN76489, AY and Mockingboard, NES APU, IIgs Ensoniq (sampled engine), CoCo DAC, Astrocade, PC speaker, Tandy, AdLib. One-tone machines get the engine and the beeps.

## Order of work
1. The look: Go reference renderer, `refview` sheets and short clips for each machine's preset. **Checkpoint 1: you approve the look before any client code.**
2. Server: car model, track format, three tracks, bots, race flow, protocol, golden and fuzz tests, a bot client for load.
3. Editor and viewer.
4. Atari 800 and 5200 first. **Checkpoint 2: screens, sounds, feel of the controls.**
5. Ports in three waves (scanline, bitmap, cards and characters), one port at a time, each to its gates.
6. Production, each step on your go-ahead: `f1d` on fujinet.online (staged with `install.sh`, your one ssh line), images on irata, lobby lines, wiki row, public repo, README, PROTOCOL, PORTING.

## Gates for every port
- Car model: a scripted drive matches the Go reference step for step. Road: fixed scenes 0 px from the reference.
- Frame time: a full grid with no dropped frame on scanline machines; guards for late DLIs and video writes during rendering; the cartridge's real answer time modelled on carts.
- A live race on a private server in a netns: title, name, rooms, waiting room, qualifying, 8-car race, results, a second race. Again with 150 ms lag and lost bytes. NTSC and PAL. Lists timed with a held key.
- Hardware traps already in memory applied from the first build (Atari VBI and DLI rules, 5200 pots and bank switch, Coleco controller settle, H89 reply pacing, 2600 cart time). Real hardware is yours; I say what I ran.

## Questions (my default in brackets)
- Settled: 4 gears, one step a push.
- Settled: on two-button machines the second button is the throttle, with AUTO GAS a player setting.
- Settled: hills are drawn where the machine can, flat elsewhere, and never change a car's speed.
- Settled: qualifying is everyone at once, other cars shown but no contact; everyone races, the time only sets the grid.
- Settled: the 21 are Golf's list (Apple IIgs counted), and MSX follows last as a 22nd, on the Adam's code.
- Settled: lobby key 0x16, port 9918, editor at apps.irata.online/f1/.
- Settled: the name stays FujiNet F1 Racer; no Formula One logos, teams or circuits.
