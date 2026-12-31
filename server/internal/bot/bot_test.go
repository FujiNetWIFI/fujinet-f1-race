package bot

import (
	"testing"

	"fujif1/internal/car"
	"fujif1/tracks"
)

// Every skill gets round every circuit that comes with the game, on the
// road, and the better the skill the quicker.
func TestLaps(t *testing.T) {
	all, err := tracks.All()
	if err != nil {
		t.Fatal(err)
	}
	for _, tr := range all {
		last := 1 << 30
		for skill := 0; skill < Skills; skill++ {
			d := &Driver{Skill: skill}
			var c car.Car
			steps, off, top := 0, 0, 0
			for ; c.Laps < 2 && steps < 60*600; steps++ {
				d.Step(tr, &c, nil, false)
				if c.Off() {
					off++
				}
				top = max(top, c.KMH())
			}
			if c.Laps < 2 {
				t.Fatalf("%s skill %d: not round in ten minutes (slice %d, %d km/h)", tr.Name, skill, c.Slice, c.KMH())
			}
			t.Logf("%-15s skill %d: two laps in %5.1f s, best %d km/h, %d steps off the road", tr.Name, skill, float64(steps)/60, top, off)
			if off > 0 {
				t.Errorf("%s skill %d: %d steps off the road", tr.Name, skill, off)
			}
			if steps >= last {
				t.Errorf("%s skill %d: no quicker than the skill below", tr.Name, skill)
			}
			last = steps
		}
	}
}

// A field of eight sorts itself out without anyone leaving the road for
// long or stopping.
func TestField(t *testing.T) {
	all, _ := tracks.All()
	tr := all[0]
	cars := make([]*car.Car, 8)
	bots := make([]*Driver, 8)
	for n := range cars {
		cars[n] = &car.Car{Slice: uint16(tr.Slices - 1 - n/2), Lat: int16((n%2*2 - 1) * 22 << 8)}
		bots[n] = &Driver{Skill: n % Skills, Lane: (n%3 - 1) * 20}
	}
	off, touches := 0, 0
	for step := 0; step < 60*120; step++ {
		for n, c := range cars {
			before := c.Speed
			bots[n].Step(tr, c, cars, true)
			if c.Off() {
				off++
			}
			if c.Speed+200 < before && c.Speed > 0 {
				touches++
			}
		}
	}
	for n, c := range cars {
		if c.Laps < 3 {
			t.Errorf("car %d: %d laps in two minutes", n, c.Laps)
		}
	}
	t.Logf("%d car-steps off the road, about %d bumps", off, touches)
	if off > 600 {
		t.Errorf("%d car-steps off the road", off)
	}
}
