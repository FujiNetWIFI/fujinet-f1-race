package look

import (
	"fmt"
	"image"

	"fujif1/internal/pal"
	"fujif1/internal/road"
)

func init() {
	v := road.NewView(320, 100, 144, 1.15, true)
	add(&Machine{
		Name: "vga", Title: "IBM PC: VGA and MCGA", W: 320, H: 200, Aspect: 5.0 / 6, FPS: 30,
		Note: "Mode 13h, 256 colours. Everything is drawn by the program: the road's rows, then the cars and signs over them.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(320, 200)
			sc := Build(v, st, 199, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 4, Hills: 30, Layers: 2, Clouds: true, Sun: th.Name == "dusk", Flat: 100})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Line: 0.035, Dash: 0.035, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 5.0 / 6, Shadow: true, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font8, 1, true, 9)
			img := c.Image(tint(th, pal.Six6))
			shade(img, c, th, 0, 100, 32, pal.Six6)
			return img
		},
	})
}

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
