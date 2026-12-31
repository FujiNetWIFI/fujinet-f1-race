// Package bot drives a car as a player would: it looks down the road,
// slows for the bends, keeps to a line and goes round the cars in its way.
// The server's bots are these, and so are the test clients.
package bot

import (
	"fujif1/internal/car"
	"fujif1/internal/track"
)

// The skills.
const (
	Easy = iota
	Medium
	Hard
	Skills
)

// grip is how near the car's limit a skill takes a bend, and best how much
// of the car's best speed it uses, both in 256ths.
var grip = [Skills]int{176, 216, 246}
var best = [Skills]int{218, 240, 256}

// safe is the speed a bend of each sharpness can be taken at with the
// wheel hard over and nothing to spare, by speed>>8.
var safe = func() (out [track.MaxCurve + 1]int) {
	out[0] = 63
	for bend := 1; bend <= track.MaxCurve; bend++ {
		for v := 1; v < 64; v++ {
			if bend*int(car.Cent[v]) <= car.WheelMax*int(car.Turn[v])/2 {
				out[bend] = v
			}
		}
	}
	return
}()

// Driver is one bot.
type Driver struct {
	Skill int
	Lane  int // where it likes to be on a straight, across (-24 to 24)
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// Drive is what the bot does this step in car c on t, among others.
func (d *Driver) Drive(t *track.Track, c *car.Car, others []*car.Car) car.Input {
	var in car.Input
	v, slice := int(c.Speed), int(c.Slice)
	if c.Wreck > 0 {
		return in
	}
	// the brakes: for any bend ahead that we could not otherwise be slow
	// enough for by the time we are there
	limit := int(car.Top[car.Gears-1]) * best[d.Skill] >> 8
	brake := v > limit+200
	for k := 0; k < 48 && !brake; k++ {
		ok := min(limit, safe[abs(t.Curve(slice+k))]*grip[d.Skill])
		if v <= ok {
			continue
		}
		steps := 0
		if k > 0 {
			steps = (k<<16 - int(c.Frac)) / max(1, v)
		}
		brake = v-car.Brake*steps*7/8 > ok
	}
	// the line: the inside of a bend, our own lane on a straight
	bend := t.Curve(slice + 1)
	want := d.Lane
	if bend != 0 {
		want = min(4, abs(bend)) * 9
		if bend < 0 {
			want = -want
		}
	}
	// a car in the way: round the side with more room, or wait behind it
	for _, o := range others {
		if o == c || o.Wreck > 0 {
			continue
		}
		gap := c.Ahead(o, t.Slices)
		across := int(o.Lat-c.Lat) >> 8
		if gap <= 0 || gap > 3<<16 || abs(int(o.Lat)>>8-want) > 30 && abs(across) > 28 {
			continue
		}
		side := -1 // pass on its left
		if int(o.Lat) < 0 {
			side = 1
		}
		want = int(o.Lat)>>8 + side*34
		if gap < 1<<16 && abs(across) < 26 && c.Speed > o.Speed {
			brake = true
		}
	}
	want = max(-50, min(50, want))
	turn := int(car.Turn[v>>8])
	if turn > 0 {
		push := bend*int(car.Cent[v>>8]) + (want<<8-int(c.Lat))>>4
		in.Steer = int8(max(-car.WheelMax, min(car.WheelMax, 2*push/turn)))
	}
	in.Brake, in.Gas = brake, !brake
	// the gears: up at the gear's best, down when the engine would bog
	switch g := int(c.Gear); {
	case g < car.Gears-1 && v >= int(car.Top[g])-150:
		in.Up = true
	case g > 0 && v < int(car.Top[g-1])*5/8:
		in.Down = true
	}
	return in
}

// Step drives c one step; with contact, it may run into the others.
func (d *Driver) Step(t *track.Track, c *car.Car, others []*car.Car, contact bool) {
	c.Step(d.Drive(t, c, others), t.Curve(int(c.Slice)), t.Slices)
	if contact {
		for _, o := range others {
			if o != c {
				c.Touch(o, t.Slices)
			}
		}
	}
}
