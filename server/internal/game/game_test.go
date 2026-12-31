package game

import (
	"testing"

	"fujif1/internal/bot"
	"fujif1/internal/car"
	"fujif1/internal/library"
	"fujif1/internal/proto"
)

// player is a person as the game sees one: a car driven on its own
// machine, which says where it is ten times a second.
type player struct {
	seat   int
	car    car.Car
	d      bot.Driver
	phase  int
	laps   int
	lapAt  []int // the ticks, since the green, at which it crossed the line (in 256ths)
	greenT int
}

func (p *player) step(g *Game) {
	t := g.Entry.Track
	if g.Phase != p.phase { // a new phase: the car is where the room put it
		if g.Phase == proto.PhQLights || g.Phase == proto.PhLights {
			p.car = g.Seats[p.seat].Car
			p.laps, p.lapAt = 0, nil
		}
		if g.Phase == proto.PhQualify || g.Phase == proto.PhRace {
			p.greenT = g.Tick
		}
		p.phase = g.Phase
	}
	if g.driving() && !(g.Seats[p.seat].Done && g.Phase == proto.PhQualify) {
		before := p.car
		p.d.Step(t, &p.car, nil, false)
		if p.car.Slice < before.Slice && before.Slice > uint16(t.Slices/2) { // over the line
			past := int(p.car.Frac)
			p.lapAt = append(p.lapAt, (g.Tick+1-p.greenT)*256-past*256/max(1, int(p.car.Speed)))
		}
	}
	if g.Tick%6 == p.seat%6 {
		g.Report(p.seat, proto.Car{Slice: int(p.car.Slice), Frac: int(p.car.Frac >> 8), Lat: int(p.car.Lat >> 8), Speed: int(p.car.Speed), Flags: int(p.car.Gear)})
	}
}

func TestRace(t *testing.T) {
	lib, err := library.New()
	if err != nil {
		t.Fatal(err)
	}
	g := New(lib)
	ann := &player{seat: g.Join("ANN"), d: bot.Driver{Skill: bot.Hard}}
	bob := &player{seat: g.Join("BOB"), d: bot.Driver{Skill: bot.Easy, Lane: 16}}
	if g.Host != ann.seat {
		t.Fatalf("the host is seat %d", g.Host)
	}
	if e := g.Action(bob.seat, proto.ActStart, 0, 0); e != proto.ErrNotHost {
		t.Errorf("a guest's start: %d", e)
	}
	for _, set := range [][2]int{{proto.SetLaps, 2}, {proto.SetBots, 2}, {proto.SetSkill, bot.Medium}} {
		if e := g.Action(ann.seat, proto.ActSet, set[0], set[1]); e != 0 {
			t.Fatalf("setting %d: %d", set[0], e)
		}
	}
	if e := g.Action(ann.seat, proto.ActSet, proto.SetLaps, 21); e != proto.ErrBadArg {
		t.Errorf("21 laps: %d", e)
	}
	if e := g.Action(ann.seat, proto.ActStart, 0, 0); e != 0 || g.Phase != proto.PhQLights {
		t.Fatalf("start: %d, phase %d", e, g.Phase)
	}
	var phases []int
	var qualified proto.Table
	late := -1
	for g.Tick < 60*60*15 && !(g.Phase == proto.PhLobby && len(phases) > 0) {
		if len(phases) == 0 || phases[len(phases)-1] != g.Phase {
			phases = append(phases, g.Phase)
			if g.Phase == proto.PhQDone {
				qualified = g.Table()
			}
			if g.Phase == proto.PhRace {
				late = g.Join("CAT")
			}
		}
		ann.step(g)
		bob.step(g)
		if lit, left := g.Lamps(); (g.Phase == proto.PhLights || g.Phase == proto.PhQLights) && (lit < 1 || lit > 5 || left > GreenAt) {
			t.Fatalf("lamps %d, %d ticks to green", lit, left)
		}
		g.Step()
		if g.Phase == proto.PhResults && len(phases) > 0 && phases[len(phases)-1] != proto.PhResults {
			final := g.Table()
			if len(final.Rows) != 4 {
				t.Fatalf("the result has %d rows", len(final.Rows))
			}
			for n, r := range final.Rows {
				t.Logf("%d: seat %d (%s) laps %d best %d.%02d total %d.%02d", n+1, r.Seat, g.Seats[r.Seat].Name, r.Laps, r.Best/100, r.Best%100, r.Total/100, r.Total%100)
				if !r.Done || r.Laps != 2 {
					t.Errorf("place %d: done %v, %d laps", n+1, r.Done, r.Laps)
				}
				if n > 0 && r.Total < final.Rows[n-1].Total {
					t.Errorf("place %d was home before place %d", n+1, n)
				}
			}
			if final.Rows[0].Seat == bob.seat {
				t.Error("the easy driver won")
			}
			// the room's time for a person's race is the time that person's own machine counted
			for _, p := range []*player{ann, bob} {
				if len(p.lapAt) < 3 {
					t.Fatalf("seat %d crossed the line %d times", p.seat, len(p.lapAt))
				}
				own := ms(0, p.lapAt[len(p.lapAt)-1])
				if diff := g.Seats[p.seat].Total - own; diff < -20 || diff > 20 {
					t.Errorf("seat %d: the room says %d ms, the car %d", p.seat, g.Seats[p.seat].Total, own)
				}
			}
		}
	}
	want := []int{proto.PhQLights, proto.PhQualify, proto.PhQDone, proto.PhLights, proto.PhRace, proto.PhFlag, proto.PhResults}
	if len(phases) != len(want) {
		t.Fatalf("phases %v", phases)
	}
	for n := range want {
		if phases[n] != want[n] {
			t.Fatalf("phases %v", phases)
		}
	}
	if len(qualified.Rows) != 4 {
		t.Fatalf("qualifying has %d rows", len(qualified.Rows))
	}
	for n, r := range qualified.Rows {
		if !r.Done || r.Total < 3000 || r.Total > 6000 || n > 0 && r.Total < qualified.Rows[n-1].Total {
			t.Errorf("qualifying place %d: %+v", n+1, r)
		}
	}
	if late < 0 || !g.Seats[late].Used || g.Seats[late].Racing {
		t.Errorf("the late comer: seat %d %+v", late, g.Seats[max(0, late)])
	}
	for n, s := range g.Seats {
		if s.Bot || s.Racing {
			t.Errorf("seat %d after the race: %+v", n, s)
		}
	}
}

func TestEmptyRoom(t *testing.T) {
	lib, _ := library.New()
	g := New(lib)
	a := g.Join("ANN")
	g.Action(a, proto.ActSet, proto.SetQualify, 0)
	g.Action(a, proto.ActStart, 0, 0)
	if g.Phase != proto.PhLights {
		t.Fatalf("phase %d", g.Phase)
	}
	for n := 0; n < 600; n++ {
		g.Step()
	}
	g.Leave(a)
	if g.Phase != proto.PhLobby || g.Host != -1 {
		t.Errorf("phase %d, host %d", g.Phase, g.Host)
	}
	for n, s := range g.Seats {
		if s.Used {
			t.Errorf("seat %d is taken", n)
		}
	}
}

// A car cannot be said to be further on than the fastest car could be.
func TestNoTeleport(t *testing.T) {
	lib, _ := library.New()
	g := New(lib)
	a := g.Join("ANN")
	g.Action(a, proto.ActSet, proto.SetQualify, 0)
	g.Action(a, proto.ActSet, proto.SetBots, 0)
	g.Action(a, proto.ActStart, 0, 0)
	for g.Phase != proto.PhRace {
		g.Step()
	}
	slices := g.Entry.Track.Slices
	for n := 0; n < 60; n++ {
		g.Step()
		g.Report(a, proto.Car{Slice: (slices/2 + n*10) % slices, Speed: 12000})
	}
	if g.Seats[a].Laps != 0 || g.Seats[a].Dist > 61*int(car.Top[3]) {
		t.Errorf("laps %d, dist %d", g.Seats[a].Laps, g.Seats[a].Dist)
	}
}
