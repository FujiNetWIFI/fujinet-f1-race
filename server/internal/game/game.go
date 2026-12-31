// Package game is a room's race: who sits where, the qualifying lap, the
// grid, the lamps, the laps and the order. It knows no network and no
// clock of its own: the server calls Tick sixty times a second and hands
// it what the clients say.
package game

import (
	"sort"

	"fujif1/internal/bot"
	"fujif1/internal/car"
	"fujif1/internal/library"
	"fujif1/internal/proto"
)

// How long things take, in ticks.
const (
	LampTicks    = 60       // between one lamp and the next
	GreenAt      = 6 * 60   // the lamps go green this long after the first
	QualifyMost  = 240 * 60 // qualifying ends by then whoever is still out
	QDoneTicks   = 6 * 60
	FlagTicks    = 45 * 60 // the others have this long after the winner
	ResultsTicks = 15 * 60
	LateTicks    = 30 // a car may make up this many ticks of going flat out that it was not heard from
)

// Seat is a place in the room.
type Seat struct {
	Used, Bot bool
	Racing    bool // in the race that is on (one who came late waits)
	Name      string
	Car       car.Car
	Steer     int
	Flags     int // the car's, as its client says (proto.Car*)
	Dist      int // 65,536ths of a slice from the line since the green (the grid is behind it)
	Laps      int
	Done      bool
	Best      int // milliseconds; 0: none
	Lap       int // the qualifying lap, milliseconds
	Total     int // the race, milliseconds
	Grid      int // its place on the grid, 0 the pole

	driver  *bot.Driver
	allow   int // how far it may yet be said to have gone: the best speed there is for every tick, a little kept by
	lapFrom int // when its lap began, milliseconds
}

// Game is a room's race.
type Game struct {
	Set   [proto.NSettings]int
	Phase int
	Seats [proto.Seats]Seat
	Host  int // the seat that may change things (-1: nobody)
	Tick  int // sixtieths since the room was made
	Rev   int // changes with the settings, the seats and the phase
	TRev  int // changes with the table
	Entry *library.Entry

	lib   *library.Library
	since int // the tick the phase began
	green int // the tick the lamps went, or will go, green
	table proto.Table
}

// New is an empty room.
func New(lib *library.Library) *Game {
	g := &Game{lib: lib, Host: -1}
	g.Set = [proto.NSettings]int{proto.SetTrack: 1, proto.SetLaps: 3, proto.SetBots: 3, proto.SetSkill: bot.Medium, proto.SetQualify: 1}
	g.Entry = lib.Get(1)
	return g
}

func (g *Game) changed() { g.Rev = (g.Rev + 1) & 255 }

func (g *Game) lap() int { return g.Entry.Track.Slices << 16 }

// ms is a time in ticks, and 256ths of one, as milliseconds.
func ms(ticks, frac int) int { return (ticks*256 + frac) * 1000 / (60 * 256) }

// Humans is how many people are seated.
func (g *Game) Humans() int {
	n := 0
	for _, s := range g.Seats {
		if s.Used && !s.Bot {
			n++
		}
	}
	return n
}

// Join seats a player, and says where (-1: the room is full).
func (g *Game) Join(name string) int {
	for n := range g.Seats {
		if s := &g.Seats[n]; !s.Used {
			*s = Seat{Used: true, Name: name}
			if g.Host < 0 {
				g.Host = n
			}
			g.changed()
			return n
		}
	}
	// a bot gives up its seat, if the race has not begun
	if g.Phase == proto.PhLobby {
		return -1
	}
	return -1
}

// Leave empties a seat. With nobody left the room goes back to waiting.
func (g *Game) Leave(seat int) {
	if seat < 0 || !g.Seats[seat].Used {
		return
	}
	g.Seats[seat] = Seat{}
	if g.Host == seat {
		g.Host = -1
		for n, s := range g.Seats {
			if s.Used && !s.Bot {
				g.Host = n
				break
			}
		}
	}
	if g.Humans() == 0 {
		g.toLobby()
	}
	g.changed()
	g.rank()
}

// Action is a seated player's action; it answers 0 or an error.
func (g *Game) Action(seat, act, a, b int) int {
	if seat != g.Host {
		return proto.ErrNotHost
	}
	if g.Phase != proto.PhLobby {
		return proto.ErrBadArg
	}
	switch act {
	case proto.ActSet:
		limits := [proto.NSettings][2]int{proto.SetTrack: {1, 65535}, proto.SetLaps: {1, 20}, proto.SetBots: {0, 7},
			proto.SetSkill: {0, bot.Skills - 1}, proto.SetQualify: {0, 1}}
		if a < 0 || a >= proto.NSettings || b < limits[a][0] || b > limits[a][1] {
			return proto.ErrBadArg
		}
		if a == proto.SetTrack {
			e := g.lib.Get(b)
			if e == nil {
				return proto.ErrNoTrack
			}
			g.Entry = e
		}
		g.Set[a] = b
		g.changed()
	case proto.ActStep:
		// the circuit after this one in the library, or the one before, round and round
		if a != proto.SetTrack {
			return proto.ErrBadArg
		}
		nums := g.lib.Nums()
		at := 0
		for n, num := range nums {
			if num == g.Set[proto.SetTrack] {
				at = n
			}
		}
		if b != 0 {
			at = (at + 1) % len(nums)
		} else {
			at = (at + len(nums) - 1) % len(nums)
		}
		g.Set[a] = nums[at]
		g.Entry = g.lib.Get(nums[at])
		g.changed()
	case proto.ActStart:
		g.start()
	default:
		return proto.ErrBadArg
	}
	return 0
}

// start fills the free seats with bots and begins qualifying, or the race,
// on the circuit as the library now has it.
func (g *Game) start() {
	if e := g.lib.Get(g.Set[proto.SetTrack]); e != nil && e != g.Entry {
		g.Entry = e
		g.changed()
	}
	bots, grid := 0, 0
	for n := range g.Seats {
		s := &g.Seats[n]
		if !s.Used && bots < g.Set[proto.SetBots] {
			*s = Seat{Used: true, Bot: true, Name: botNames[n], driver: &bot.Driver{Skill: g.Set[proto.SetSkill], Lane: (n%3 - 1) * 18}}
			bots++
		}
		if s.Racing = s.Used; s.Racing {
			s.Grid = grid // (with no qualifying: in the order of the seats)
			grid++
		}
	}
	if g.Set[proto.SetQualify] != 0 {
		g.line(proto.PhQLights)
	} else {
		g.line(proto.PhLights)
	}
}

var botNames = [proto.Seats]string{"ROBO 1", "ROBO 2", "ROBO 3", "ROBO 4", "ROBO 5", "ROBO 6", "ROBO 7", "ROBO 8"}

// line puts the cars where they start from and lights the first lamp: for
// qualifying all on the line, for the race on the grid behind it.
func (g *Game) line(phase int) {
	slices := g.Entry.Track.Slices
	for n := range g.Seats {
		s := &g.Seats[n]
		if !s.Racing {
			continue
		}
		s.Car = car.Car{}
		s.Laps, s.Done, s.Total, s.Flags, s.Steer = 0, false, 0, 0, 0
		if phase == proto.PhQLights {
			s.Best, s.Lap, s.Dist = 0, 0, 0
			s.Car.Lat = int16((n*16 - 56) << 8)
		} else {
			s.Dist = -(s.Grid/2+1)<<16 - (s.Grid%2)<<15
			at := g.lap() + s.Dist
			s.Car.Slice, s.Car.Frac = uint16(at>>16%slices), uint16(at)
			s.Car.Lat = int16((s.Grid%2*2 - 1) * 22 << 8)
		}
	}
	g.to(phase)
	g.green = g.Tick + GreenAt
	g.rank()
}

func (g *Game) to(phase int) {
	g.Phase, g.since = phase, g.Tick
	g.changed()
}

func (g *Game) toLobby() {
	for n := range g.Seats {
		if s := &g.Seats[n]; s.Bot {
			*s = Seat{}
		} else {
			s.Racing = false
		}
	}
	g.to(proto.PhLobby)
}

// driving says whether the cars may move.
func (g *Game) driving() bool {
	return g.Phase == proto.PhQualify || g.Phase == proto.PhRace || g.Phase == proto.PhFlag
}

// Lamps is the gantry's lamps now (0 dark, 1 to 5 red, 6 green), and the
// ticks until they go green (0xFFFF: they are not counting).
func (g *Game) Lamps() (lit, left int) {
	switch g.Phase {
	case proto.PhQLights, proto.PhLights:
		return min(5, 1+(g.Tick-g.since)/LampTicks), max(0, g.green-g.Tick)
	case proto.PhQualify, proto.PhRace:
		if g.Tick-g.since < 2*60 {
			return 6, 0xFFFF
		}
	}
	return 0, 0xFFFF
}

// Report is a client's word of where its car is.
func (g *Game) Report(seat int, c proto.Car) {
	s := &g.Seats[seat]
	if !s.Used || s.Bot {
		return
	}
	s.Flags, s.Steer = c.Flags, c.Steer
	if !s.Racing || !g.driving() || s.Done && g.Phase == proto.PhQualify {
		return
	}
	slices := g.Entry.Track.Slices
	now := car.Car{Slice: uint16(c.Slice % slices), Frac: uint16(c.Frac << 8), Lat: int16(c.Lat << 8), Speed: uint16(min(c.Speed, int(car.Top[car.Gears-1]))),
		Gear: uint8(c.Flags & proto.CarGear)}
	if c.Flags&proto.CarWreck != 0 {
		now.Wreck = 1
	}
	moved := s.Car.Ahead(&now, slices)
	// no car goes backward, and none faster than the best there is
	if moved < 0 {
		moved = 0
		now.Slice, now.Frac = s.Car.Slice, s.Car.Frac
	} else if moved > s.allow {
		moved = s.allow
		at := int(s.Car.Slice)<<16 + int(s.Car.Frac) + moved
		now.Slice, now.Frac = uint16(at>>16%slices), uint16(at)
	}
	s.allow -= moved
	s.Car = now
	g.advance(seat, moved, 0)
}

// advance moves a seat's car `moved` along and counts its laps. late is
// how long ago, in 256ths of a tick, the car was where it is now said to be.
func (g *Game) advance(seat, moved, late int) {
	s := &g.Seats[seat]
	s.Dist += moved
	for !s.Done && s.Dist >= (s.Laps+1)*g.lap() {
		s.Laps++
		// when it crossed: now, less the time it took to come this far past
		past := s.Dist - s.Laps*g.lap()
		back := min(256*LateTicks, past*256/max(1, int(s.Car.Speed))+late)
		at := ms(g.Tick-g.green, -back)
		if lap := at - s.lapFrom; s.Best == 0 || lap < s.Best {
			s.Best = lap
		}
		s.lapFrom = at
		switch {
		case g.Phase == proto.PhQualify:
			s.Lap, s.Done = at, true
		case s.Laps >= g.Set[proto.SetLaps] || g.Phase == proto.PhFlag:
			s.Total, s.Done = at, true
			if g.Phase == proto.PhRace {
				g.to(proto.PhFlag)
			}
		}
		g.rank()
	}
}

// Step is one tick of the room.
func (g *Game) Step() {
	g.Tick++
	switch g.Phase {
	case proto.PhQLights, proto.PhLights:
		if g.Tick >= g.green {
			for n := range g.Seats {
				g.Seats[n].lapFrom, g.Seats[n].allow = 0, 0
			}
			g.to(g.Phase + 1)
		} else if (g.Tick-g.since)%LampTicks == 0 {
			g.changed()
		}
	case proto.PhQualify:
		g.bots(false)
		if g.allDone(true) || g.Tick-g.since > QualifyMost {
			g.grid()
			g.to(proto.PhQDone)
		}
	case proto.PhQDone:
		if g.Tick-g.since > QDoneTicks {
			g.line(proto.PhLights)
		}
	case proto.PhRace:
		g.bots(true)
		if g.Tick%30 == 0 {
			g.rank()
		}
	case proto.PhFlag:
		g.bots(true)
		if g.allDone(false) || g.Tick-g.since > FlagTicks {
			g.to(proto.PhResults)
			g.rank()
		}
	case proto.PhResults:
		if g.Tick-g.since > ResultsTicks {
			g.toLobby()
		}
	}
}

// bots drives the bots a step, and lets the people's cars have gone that
// much further.
func (g *Game) bots(contact bool) {
	t := g.Entry.Track
	for n := range g.Seats {
		s := &g.Seats[n]
		s.allow = min(s.allow+int(car.Top[car.Gears-1]), LateTicks*int(car.Top[car.Gears-1]))
	}
	var field []*car.Car
	for n := range g.Seats {
		if s := &g.Seats[n]; s.Racing && !(s.Done && g.Phase == proto.PhQualify) {
			field = append(field, &s.Car)
		}
	}
	for n := range g.Seats {
		s := &g.Seats[n]
		if !s.Racing || !s.Bot || s.Done && g.Phase == proto.PhQualify {
			continue
		}
		before := s.Car
		if s.Done { // home: it rolls to a stop
			s.Car.Step(car.Input{Brake: true}, t.Curve(int(s.Car.Slice)), t.Slices)
		} else {
			s.driver.Step(t, &s.Car, field, contact)
		}
		s.Flags = int(s.Car.Gear)
		s.Steer = int(s.Car.Wheel)
		g.advance(n, before.Ahead(&s.Car, t.Slices), 0)
	}
}

// allDone says whether everyone is home (people only: the bots do not
// keep people waiting).
func (g *Game) allDone(people bool) bool {
	for _, s := range g.Seats {
		if s.Racing && !s.Done && !(people && s.Bot) {
			return false
		}
	}
	return true
}

// order is the racing seats, best first: by qualifying lap, or by who is
// home and then by how far they have come.
func (g *Game) order() []int {
	var seats []int
	for n, s := range g.Seats {
		if s.Racing {
			seats = append(seats, n)
		}
	}
	qualifying := g.Phase == proto.PhQLights || g.Phase == proto.PhQualify || g.Phase == proto.PhQDone
	sort.SliceStable(seats, func(a, b int) bool {
		p, q := &g.Seats[seats[a]], &g.Seats[seats[b]]
		switch {
		case qualifying && p.Done != q.Done:
			return p.Done
		case qualifying && p.Done:
			return p.Lap < q.Lap
		case qualifying:
			return p.Dist > q.Dist
		case p.Done && q.Done && p.Laps == q.Laps:
			return p.Total < q.Total
		case p.Laps != q.Laps && (p.Done || q.Done):
			return p.Laps > q.Laps
		case p.Done != q.Done:
			return p.Done
		}
		return p.Dist > q.Dist
	})
	return seats
}

// grid gives each seat its place for the race from qualifying.
func (g *Game) grid() {
	for place, seat := range g.order() {
		g.Seats[seat].Grid = place
	}
	g.rank()
}

// rank makes the table again.
func (g *Game) rank() {
	t := proto.Table{Phase: g.Phase}
	for _, seat := range g.order() {
		s := &g.Seats[seat]
		total := s.Total
		if g.Phase <= proto.PhQDone {
			total = s.Lap
		}
		t.Rows = append(t.Rows, proto.Row{Seat: seat, Laps: s.Laps, Done: s.Done, Best: s.Best / 10, Total: total / 10})
	}
	same := len(t.Rows) == len(g.table.Rows) && t.Phase == g.table.Phase
	for n := 0; same && n < len(t.Rows); n++ {
		same = t.Rows[n] == g.table.Rows[n]
	}
	if !same {
		g.TRev = (g.TRev + 1) & 255
		t.Rev = g.TRev
		g.table = t
	}
}

// Table is the order now.
func (g *Game) Table() proto.Table { return g.table }

// Room is the room as seat `you` is told it (255: a watcher).
func (g *Game) Room(you, ack int) proto.Room {
	r := proto.Room{Rev: g.Rev, Phase: g.Phase, You: you, Ack: ack, Set: g.Set, TrackLen: len(g.Entry.Blob), TrackSum: g.Entry.Sum}
	for n, s := range g.Seats {
		flags := 0
		if s.Used {
			flags |= proto.SeatUsed
		}
		if s.Bot {
			flags |= proto.SeatBot
		}
		if s.Racing {
			flags |= proto.SeatRacing
		}
		if n == g.Host {
			flags |= proto.SeatHost
		}
		r.Seats[n].Flags, r.Seats[n].Name = flags, s.Name
	}
	return r
}

// Snap is the moment as seat `you` is told it (-1: a watcher, who sees
// the race from the leader's car), with at most `most` other cars.
func (g *Game) Snap(you, most int) proto.Snap {
	lit, left := g.Lamps()
	sn := proto.Snap{Tick: g.Tick & 0xFFFF, Phase: g.Phase, Lamps: lit, Green: left, RoomRev: g.Rev, TableRev: g.TRev}
	from := you
	if from < 0 || !g.Seats[from].Racing {
		from = -1
		if len(g.table.Rows) > 0 {
			from = g.table.Rows[0].Seat
		}
	}
	if you >= 0 && g.Seats[you].Racing {
		s := &g.Seats[you]
		sn.Laps = s.Laps
		for place, row := range g.table.Rows {
			if row.Seat == you {
				sn.Place = place + 1
			}
		}
		switch {
		case s.Done && g.Phase <= proto.PhQDone:
			sn.Clock = s.Lap / 10
		case s.Done:
			sn.Clock = s.Total / 10
		case g.driving():
			sn.Clock = ms(g.Tick-g.green, 0) / 10
		}
	}
	if from < 0 {
		return sn
	}
	slices := g.Entry.Track.Slices
	var near []int
	for n, s := range g.Seats {
		if n != you && s.Racing && !(s.Done && g.Phase == proto.PhQualify) {
			near = append(near, n)
		}
	}
	// on the lamps a client's own car is the first of the list: where the
	// room has put it, which is where it starts from
	if lights := g.Phase == proto.PhQLights || g.Phase == proto.PhLights; lights && you >= 0 && g.Seats[you].Racing {
		s := &g.Seats[you]
		sn.Cars = append(sn.Cars, proto.Car{Seat: you, Slice: int(s.Car.Slice), Frac: int(s.Car.Frac >> 8), Lat: int(s.Car.Lat >> 8)})
		most = max(1, most-1)
	}
	me := &g.Seats[from].Car
	gap := func(n int) int {
		d := me.Ahead(&g.Seats[n].Car, slices)
		if d < 0 {
			return -4 * d // one behind matters less than one in front
		}
		return d
	}
	sort.SliceStable(near, func(a, b int) bool { return gap(near[a]) < gap(near[b]) })
	for _, n := range near[:min(len(near), most)] {
		s := &g.Seats[n]
		flags := s.Flags &^ proto.CarWreck
		if s.Car.Wreck > 0 {
			flags |= proto.CarWreck
		}
		sn.Cars = append(sn.Cars, proto.Car{Seat: n, Slice: int(s.Car.Slice), Frac: int(s.Car.Frac >> 8), Lat: int(s.Car.Lat >> 8),
			Speed: int(s.Car.Speed), Flags: flags, Steer: s.Steer})
	}
	return sn
}
