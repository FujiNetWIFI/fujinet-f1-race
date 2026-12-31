package car

import (
	"hash/fnv"
	"testing"
)

// script is a drive that is the same every time: a stick wiggled by a
// little generator of numbers, on a road whose bends it also makes.
func script(steps int, each func(step int, c *Car)) {
	var c Car
	seed := uint32(12345)
	next := func() uint32 {
		seed = seed*1664525 + 1013904223
		return seed >> 16
	}
	var in Input
	curve := 0
	for step := 0; step < steps; step++ {
		if step%20 == 0 {
			r := next()
			in = Input{Steer: int8(int(r%3)-1) * WheelMax, Brake: r>>2%7 == 0, Up: r>>5%5 == 0, Down: r>>8%11 == 0}
			in.Gas = !in.Brake && r>>11%9 != 0
			if r>>14%4 == 0 {
				curve = int(next()%15) - 7
			}
		} else {
			in.Up, in.Down = false, false
		}
		c.Step(in, curve, 200)
		each(step, &c)
	}
}

// The model is what the clients are held to: a change to it changes this
// sum, and must be meant.
func TestGolden(t *testing.T) {
	h := fnv.New64a()
	script(6000, func(_ int, c *Car) {
		h.Write([]byte{byte(c.Slice), byte(c.Slice >> 8), byte(c.Frac), byte(c.Frac >> 8), byte(c.Speed), byte(c.Speed >> 8),
			byte(c.Lat), byte(uint16(c.Lat) >> 8), byte(c.Wheel), c.Gear, c.Wreck, c.Laps})
	})
	const want = 0x38bd63734d84d4b4
	if got := h.Sum64(); got != want {
		t.Errorf("the drive's sum is %#x, not %#x", got, uint64(want))
	}
}

// Whatever the driver does, the car stays inside what its numbers hold.
func TestBounds(t *testing.T) {
	script(200000, func(step int, c *Car) {
		if c.Speed > Top[Gears-1] || c.Lat > LatMax || c.Lat < -LatMax || c.Slice >= 200 || c.Gear >= Gears || c.Wheel > WheelMax || c.Wheel < -WheelMax {
			t.Fatalf("step %d: %+v", step, *c)
		}
	})
}

func TestTouchAndHit(t *testing.T) {
	a := Car{Slice: 10, Speed: 9000}
	b := Car{Slice: 10, Frac: 30000, Speed: 5000}
	if !a.Touch(&b, 200) || a.Speed >= b.Speed {
		t.Errorf("no bump: %+v", a)
	}
	if b.Touch(&a, 200) {
		t.Error("the car in front was bumped")
	}
	c := Car{Lat: 98 << 8, Speed: 6000}
	if !c.Hit(98) || c.Wreck != WreckTime || c.Speed != 0 {
		t.Errorf("no wreck: %+v", c)
	}
	for c.Wreck > 0 {
		c.Step(Input{Gas: true}, 0, 200)
	}
	if c.Lat != 0 {
		t.Errorf("not put back on the road: %+v", c)
	}
}

// ScriptSum is the drive's sum as a small machine can keep it: sixteen bits,
// times 31 and a byte for every byte of the car after every step. The
// clients' own cars, driven the same way, must come to the same.
func scriptSum() uint16 {
	var sum uint16
	script(6000, func(_ int, c *Car) {
		for _, b := range []byte{byte(c.Slice), byte(c.Slice >> 8), byte(c.Frac), byte(c.Frac >> 8), byte(c.Speed), byte(c.Speed >> 8),
			byte(c.Lat), byte(uint16(c.Lat) >> 8), byte(c.Wheel), c.Gear, c.Wreck, c.Laps} {
			sum = sum*31 + uint16(b)
		}
	})
	return sum
}

func TestScriptSum(t *testing.T) {
	const want = 0x293d // (tools/atarisim/gates.sh expects the same of the Atari's car)
	if got := scriptSum(); got != want {
		t.Errorf("the drive's small sum is %#04x, not %#04x", got, want)
	}
}
