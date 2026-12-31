// Package car is the car every player drives: one model, in whole numbers
// an 8-bit machine can do, stepped sixty times a second on every machine
// whatever its picture's rate. The clients' copies are held to this one
// step for step (their tables are written from it), so no machine has a
// faster car.
//
// A place on the lap is a slice (8 m) and a fraction of one in 65,536ths.
// Speed is fractions a step: one metre a second is 136.5, and the car's
// best is 12,136 (320 km/h). Across the road a car is at Lat, in 256ths of
// a unit of which 64 is the road's edge (5.5 m from its middle).
package car

const (
	Steps = 60 // steps a second
	Gears = 4

	Edge    = 64 << 8  // the road's edge
	OffEdge = 72 << 8  // past this the car is on the ground beside the road
	LatMax  = 127 << 8 // and it goes no further out than this

	Brake   = 58   // speed lost a step on the brakes
	Coast   = 10   // with neither the throttle nor the brakes
	Over    = 30   // over the gear's best: the engine holds it back
	OffTop  = 3000 // the most the ground beside the road lets a car keep (79 km/h)
	OffDrag = 90

	WheelMax  = 32   // the wheel hard over
	WreckTime = 150  // steps a wrecked car sits (2.5 s)
	WreckOver = 1500 // hitting a thing faster than this wrecks the car (40 km/h)

	TouchLong = 39322 // a car is this long: 0.6 of a slice
	TouchWide = 22 << 8
)

// PerMS is the speed of one metre a second.
const PerMS = 65536.0 / 8 / Steps

// Top is each gear's best speed: 95, 170, 250 and 320 km/h.
var Top = [Gears]uint16{3603, 6447, 9481, 12136}

// Accel is the speed gained a step on the throttle, by gear and by
// speed>>10. A gear pulls best in its own band: under it the engine bogs,
// and it tails off toward the gear's best.
var Accel = func() (t [Gears][16]uint8) {
	pull := [Gears]float64{30, 22, 14, 7}
	for g := range t {
		low := 0.0
		if g > 0 {
			low = 0.6 * float64(Top[g-1])
		}
		for i := range t[g] {
			v := float64(i*1024 + 512)
			a := pull[g]
			switch {
			case v < low:
				a *= 0.3 + 0.7*v/low
			case v > 0.85*float64(Top[g]):
				a *= 0.7
			}
			t[g][i] = uint8(a + 0.5)
		}
	}
	return
}()

// Turn is how far the wheel, hard over, moves the car across in a step,
// by speed>>8 (halved in use): more the faster it goes, up to a point.
// Cent is how far a bend of 1 throws it outward: the square of the speed.
var Turn, Cent = func() (turn, cent [64]uint16) {
	for v := range turn {
		turn[v] = uint16(min(v, 40))
		cent[v] = uint16(v * v * 45 >> 8)
	}
	return
}()

// Car is a car.
type Car struct {
	Slice uint16
	Frac  uint16
	Speed uint16
	Lat   int16
	Wheel int8  // -WheelMax (hard left) to WheelMax
	Gear  uint8 // 0 to 3
	Wreck uint8 // steps left to sit wrecked (0: driving)
	Laps  uint8 // times it has passed the line
}

// Input is what the driver does in a step.
type Input struct {
	Steer    int8 // where the wheel is wanted: a stick gives -WheelMax, 0 or WheelMax
	Gas      bool
	Brake    bool
	Up, Down bool // a gear change (the stick moved this step)
}

// Step drives the car one step on road that bends `curve` here, on a lap
// of `slices`.
func (c *Car) Step(in Input, curve, slices int) {
	if in.Up && c.Gear < Gears-1 {
		c.Gear++
	}
	if in.Down && c.Gear > 0 {
		c.Gear--
	}
	// the wheel follows the stick, and comes back faster than it goes
	want, w := int(in.Steer), int(c.Wheel)
	rate := 3
	if want == 0 || want > 0 != (w > 0) {
		rate = 4
	}
	if w < want {
		w = min(want, w+rate)
	} else if w > want {
		w = max(want, w-rate)
	}
	v := int(c.Speed)
	switch {
	case c.Wreck > 0:
		v, w = 0, 0
		if c.Wreck--; c.Wreck == 0 {
			c.Lat = 0
		}
	case in.Brake:
		v -= Brake
	case in.Gas && v < int(Top[c.Gear]):
		v = min(int(Top[c.Gear]), v+int(Accel[c.Gear][v>>10]))
	case in.Gas:
		v -= Over
	default:
		v -= Coast
	}
	if (c.Lat > OffEdge || c.Lat < -OffEdge) && v > OffTop {
		v -= OffDrag
	}
	v = max(0, v)
	c.Speed, c.Wheel = uint16(v), int8(w)
	lat := int(c.Lat) + w*int(Turn[v>>8])>>1 - curve*int(Cent[v>>8])
	c.Lat = int16(max(-LatMax, min(LatMax, lat)))
	if at := int(c.Frac) + v; at >= 65536 {
		if c.Slice++; int(c.Slice) >= slices {
			c.Slice = 0
			c.Laps++
		}
		c.Frac = uint16(at)
	} else {
		c.Frac = uint16(at)
	}
}

// Revs is the engine's turning, 0 to 255 at the gear's best.
func (c *Car) Revs() int { return min(255, int(c.Speed)*255/int(Top[c.Gear])) }

// KMH is the speed in kilometres an hour.
func (c *Car) KMH() int { return int(float64(c.Speed)/PerMS*3.6 + 0.5) }

// Off and Kerb say where the car is across the road.
func (c *Car) Off() bool { return c.Lat > OffEdge || c.Lat < -OffEdge }
func (c *Car) Kerb() bool {
	return !c.Off() && (c.Lat > Edge-8<<8 || c.Lat < -(Edge-8<<8))
}

// Ahead is how far o is in front of c, in 65,536ths of a slice, on a lap
// of `slices` (negative: behind).
func (c *Car) Ahead(o *Car, slices int) int {
	lap := slices << 16
	d := ((int(o.Slice)<<16+int(o.Frac)-int(c.Slice)<<16-int(c.Frac))%lap + lap) % lap
	if d > lap/2 {
		d -= lap
	}
	return d
}

// Touch is what running into the back of another car does to this one: it
// is slowed to under the other's speed and knocked aside. It reports
// whether they touched.
func (c *Car) Touch(o *Car, slices int) bool {
	d := c.Ahead(o, slices)
	across := int(c.Lat) - int(o.Lat)
	if d <= 0 || d >= TouchLong || across >= TouchWide || across <= -TouchWide || c.Speed <= o.Speed || c.Wreck > 0 {
		return false
	}
	c.Speed = o.Speed - o.Speed>>3
	if across >= 0 {
		c.Lat = int16(min(LatMax, int(c.Lat)+3<<8))
	} else {
		c.Lat = int16(max(-LatMax, int(c.Lat)-3<<8))
	}
	return true
}

// Hit is what a thing beside the road, at `at` across, does to a car that
// has just come to its slice: a wreck, or a stop if it was slow. It
// reports whether the car hit it.
func (c *Car) Hit(at int) bool {
	if lat := int(c.Lat) >> 8; lat < at-12 || lat > at+12 || c.Wreck > 0 {
		return false
	}
	if c.Speed > WreckOver {
		c.Wreck = WreckTime
	}
	c.Speed = 0
	return true
}
