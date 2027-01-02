package look

import "fmt"

// hudWide is the words over the sky on a screen with forty columns or
// more: the lap, the time and the place on the first line, the speed and
// the gear on the second.
//
// shadow: each letter has a dark one behind it (for words over a sky);
// pitch: lines from one row of words to the next.
func hudWide(c *Canvas, st *State, f *Font, y int, shadow bool, pitch int) {
	cols := c.W / f.W
	put := func(row, col int, s string, cl uint8) {
		if shadow {
			c.Text(f, col*f.W+1, y+row*pitch+1, s, CTyre, CNone, 1, 1)
		}
		c.Text(f, col*f.W, y+row*pitch, s, cl, CNone, 1, 1)
	}
	lap := fmt.Sprintf("LAP %d/%d", st.Lap, st.Laps)
	if st.Qualify {
		lap = "QUALIFY"
	}
	put(0, 1, lap, CHudFg)
	clock := "TIME " + Clock(st.Time, false)
	put(0, (cols-len(clock))/2, clock, CHudHi)
	place := fmt.Sprintf("%s/%d", Ordinal(st.Place), st.Of)
	put(0, cols-1-len(place), place, CHudFg)
	put(1, 1, fmt.Sprintf("%3d KM/H", st.Speed), CHudFg)
	gear := fmt.Sprintf("GEAR %d", st.Gear)
	put(1, cols-1-len(gear), gear, CHudFg)
	// the lamps, while they count: five under the clock, red and then green
	if st.Lit > 0 {
		x := (c.W - 5*8) / 2
		for n := 0; n < 5; n++ {
			cl := CHudDim
			if st.Lit == 6 {
				cl = CGrassA
			} else if n < st.Lit {
				cl = CLight
			}
			c.Rect(x+n*8, y+pitch, x+n*8+6, y+pitch+f.H-1, cl)
		}
		return
	}
	// the revs: a bar of twelve under the clock
	x := (c.W - 12*4) / 2
	for n := 0; n < 12; n++ {
		cl := CHudDim
		if n*100 < st.Revs*12 {
			cl = CHudFg
			if n >= 10 {
				cl = CLight
			}
		}
		c.Rect(x+n*4, y+pitch+1, x+n*4+3, y+pitch+f.H-2, cl)
	}
}
