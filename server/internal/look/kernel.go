package look

import (
	"fmt"
	"image"

	"fujif1/internal/pal"
	"fujif1/internal/road"
)

// The Atari 2600 and the Odyssey 2: machines with no picture memory, whose
// program makes the picture as the beam goes down the tube.

// miniCar is a car of eight dots by seven for a sprite of one colour a
// line: the wing, three lines of body, three of tyres.
var miniCar = [7]uint8{0x7E, 0x18, 0x3C, 0x7E, 0xDB, 0xDB, 0xC3}

// miniLine is which class each of its lines is, for a machine that can
// colour a sprite line by line.
var miniLine = [7]uint8{CLine, CBody, CBody, CBody, CTyre, CTyre, CTyre}

// floor4 is v rounded to the nearest multiple of four.
func floor4(v int) int { return (v+2+4000)/4*4 - 4000 }

func init() {
	// The Atari 2600.
	tia := pal.TIANTSC[:]
	vv := road.NewView(160, 56, 80, 1.15, false)
	add(&Machine{
		Name: "vcs", Title: "Atari 2600", W: 160, H: 192, Aspect: 12.0 / 7, FPS: 60,
		Note: "A kernel of its own, two lines to a row. The road is the playfield, four clocks to a step; the two missiles are the kerbs, placed to the clock, which hides the steps. " +
			"A line's colours are free: the ground and the road band, the kerbs go red and white. The players are the cars: the player's own is one of them for its body and the other, twice, for its tyres. " +
			"A missile is its player's colour, so beside a car a kerb is that car's. No signs, no hills, no middle line; one row of the cartridge's 36 columns for the words.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(160, 96)
			sc := Build(vv, st, 95, 0)
			sc.Backdrop(c, BackOpts{Top: 8, Bands: 4, Hills: 7, Layers: 1, Clouds: true, Flat: 32})
			for y := 8; y < 40; y++ { // the sky's things are playfield: four clocks a step
				for x := 0; x < 160; x++ {
					c.Pix[y*160+x] = c.Pix[y*160+x/4*4]
				}
			}
			edges := sc.Road(c, RoadOpts{Bands: 2, Road2: true})
			var kerbL, kerbR [96]uint8
			for i, e := range edges {
				if !e.Seen {
					continue
				}
				grass, tar := CGrassA+uint8(e.Band), CRoadA+uint8(e.Band)
				c.HLine(0, 160, e.Y, grass)
				c.HLine(max(0, floor4(e.L)), min(160, floor4(e.R)), e.Y, tar)
				if sc.Rows[i].Slice == 0 && sc.Rows[i].Frac < 112 {
					c.HLine(max(0, floor4(e.L)), min(160, floor4(e.R)), e.Y, CLine)
				}
				kerbL[e.Y], kerbR[e.Y] = CKerbA+uint8(e.KerbOn), CKerbA+uint8(e.KerbOn)
			}
			// the player's own car: its body one player, twice as wide; its
			// tyres the other, two of it
			type strip struct {
				x, y, wide int
				bits       uint8
				cl         uint8
			}
			var p0, p1 []strip
			ownY := 95 - sc.Own - 9
			body := []struct {
				bits uint8
				cl   uint8
			}{{0x18, CHelmet}, {0xFF, CWing}, {0x99, CBody}, {0xBD, CBody}, {0x3C, CBody}, {0x7E, CBody}, {0x7E, CBody}, {0xFF, CBody}, {0xFF, CDark}}
			for j, row := range body {
				cl := row.cl
				if cl == CBody {
					cl += uint8(st.Me.Livery)
				}
				p0 = append(p0, strip{72, ownY + j, 2, row.bits, cl})
			}
			for j := 4; j < 10; j++ {
				p1 = append(p1, strip{60, ownY + j, 1, 0xFF, CTyre}, strip{92, ownY + j, 1, 0xFF, CTyre})
			}
			// one more car and one thing beside the road, where the players
			// are free: the nearest of each that is clear of our own car
			draws := sc.Draws(SpriteOpts{Aspect: 6.0 / 7, Things: true, NoOwn: true, Only: func(kind uint8) bool { return false }})
			var car, thing *Draw
			for n := len(draws) - 1; n >= 0; n-- {
				d := &draws[n]
				if d.Y+d.Sp.H > ownY {
					continue
				}
				if d.Kind == DCar && car == nil {
					car = d
				} else if d.Kind == DThing && thing == nil {
					thing = d
				}
			}
			if car != nil {
				wide := 1
				if car.Sp.W >= 14 {
					wide = 2
				}
				tall := max(1, min(2, car.Sp.H/7))
				mid, foot := car.X+car.Sp.W/2, car.Y+car.Sp.H
				for j, bits := range miniCar {
					cl := miniLine[j]
					if cl == CBody {
						cl += uint8(st.Cars[car.Car].Livery)
					}
					if car.Sp.H < 6 && j%2 == 1 {
						continue
					}
					rows := 7
					if car.Sp.H < 6 {
						rows = 4
					}
					for k := 0; k < tall; k++ {
						at := j
						if car.Sp.H < 6 {
							at = j / 2
						}
						p0 = append(p0, strip{mid - 4*wide, foot - (rows-at)*tall + k, wide, bits, cl})
					}
				}
			}
			if thing != nil {
				sp := thing.Sp
				wide := max(1, min(4, (sp.W+4)/8))
				if wide == 3 {
					wide = 2
				}
				for j := 0; j < sp.H; j++ {
					var bits uint8
					var count [NClasses]int
					for i := 0; i < 8; i++ {
						if cl := sp.Pix[j*sp.W+min(sp.W-1, i*sp.W/8)]; cl != CNone {
							bits |= 0x80 >> i
							count[cl]++
						}
					}
					best := CNone
					for cl, n := range count {
						if n > count[best] {
							best = uint8(cl)
						}
					}
					if bits != 0 {
						p1 = append(p1, strip{thing.X + sp.W/2 - 4*wide, thing.Y + j, wide, bits, best})
					}
				}
			}
			// a missile is its player's colour on a player's lines
			for _, s := range p0 {
				if s.y >= 0 && s.y < 96 {
					kerbL[s.y] = s.cl
				}
			}
			for _, s := range p1 {
				if s.y >= 0 && s.y < 96 {
					kerbR[s.y] = s.cl
				}
			}
			for _, e := range edges {
				if !e.Seen {
					continue
				}
				m := 0
				switch half := (e.R - e.L) / 2; {
				case half >= 24:
					m = 8
				case half >= 10:
					m = 4
				case half >= 4:
					m = 2
				}
				c.HLine(max(0, e.L-m/2), min(160, e.L+m/2), e.Y, kerbL[e.Y])
				c.HLine(max(0, e.R-m/2), min(160, e.R+m/2), e.Y, kerbR[e.Y])
			}
			for _, list := range [][]strip{p1, p0} {
				for _, s := range list {
					for i := 0; i < 8; i++ {
						if s.bits&(0x80>>i) != 0 {
							c.HLine(s.x+i*s.wide, s.x+(i+1)*s.wide, s.y, s.cl)
						}
					}
				}
			}
			small := c.Image(tint(th, near(tia)))
			shade(small, c, th, 8, 32, 8, near(tia))
			img := image.NewRGBA(image.Rect(0, 0, 160, 192))
			for y := 16; y < 192; y++ {
				for x := 0; x < 160; x++ {
					img.SetRGBA(x, y, small.RGBAAt(x, y/2))
				}
			}
			hud := NewCanvas(160, 16)
			lamps := ""
			if st.Lit > 0 && st.Lit < 6 {
				lamps = " " + "*****"[:st.Lit]
			}
			text := fmt.Sprintf("L%d/%d %s %s/%d %3dKMH G%d%s", st.Lap, st.Laps, Clock(st.Time, false), Ordinal(st.Place), st.Of, st.Speed, st.Gear, lamps)
			hud.Text(Font4, 8+(36-len(text))/2*4, 2, text, CHudFg, CNone, 1, 2)
			return over(img, hud.Image(tint(Themes["day"], near(tia))))
		},
	})

	// The Odyssey 2.
	o2 := pal.O2[:]
	ov := road.NewView(160, 72, 72, 1.15, false)
	add(&Machine{
		Name: "o2", Title: "Magnavox Odyssey 2", W: 160, H: 120, Aspect: 1, FPS: 30,
		Note: "No bitmap and no letters of its own. The road is the grid's nine columns, lit in bands on the way down the screen: steps of a ninth of the picture. " +
			"The ROM's block character, ten of them, marks the true edges as posts in red and white that come toward you. Cars are the four sprites; the words are the four groups of four characters. No hills.",
		Draw: func(st *State) *image.RGBA {
			idx := make([]uint8, 160*120)
			sc := Build(ov, st, 119, 0)
			sky, ground := uint8(6), uint8(2)
			const tar = 8
			switch st.Track.Theme {
			case "desert":
				ground = 3
			case "dusk":
				sky = 5
			}
			for y := 0; y < 120; y++ {
				v := ground
				if y < 48 {
					v = sky
				}
				for x := 0; x < 160; x++ {
					idx[y*160+x] = v
				}
			}
			edges := sc.Road(NewCanvas(160, 120), RoadOpts{})
			for band := 0; band < 12; band++ { // six rows a band
				e := edges[71-(band*6+3)]
				for col := 0; col < 9; col++ {
					if mid := 8 + col*16 + 8; mid > e.L-4 && mid < e.R+4 {
						for y := 48 + band*6; y < 54+band*6; y++ {
							for x := 8 + col*16; x < 24+col*16; x++ {
								idx[y*160+x] = tar
							}
						}
					}
				}
			}
			block := func(x, y int, v uint8) {
				for j := 0; j < 5; j++ {
					for i := 0; i < 6; i++ {
						if x+i >= 0 && x+i < 160 && y+j >= 48 && y+j < 120 {
							idx[(y+j)*160+x+i] = v
						}
					}
				}
			}
			// the posts: five pairs at rows that stay put, red or white as
			// the kerb there would be, so the colours come toward you
			for _, i := range []int{5, 21, 36, 50, 62} {
				e, r := edges[i], sc.Rows[i]
				v := uint8(15)
				if r.Slice&1 == 0 {
					v = 9
				}
				block(e.L-8, e.Y-4, v)
				block(e.R+2, e.Y-4, v)
			}
			// the sprites: our own car twice the size, three more
			sprite := func(mid, foot, size int, v uint8) {
				for j, bits := range miniCar {
					for i := 0; i < 8; i++ {
						if bits&(0x80>>i) == 0 {
							continue
						}
						for y := foot - (7-j)*size; y < foot-(6-j)*size; y++ {
							for x := mid - 4*size + i*size; x < mid-4*size+(i+1)*size; x++ {
								if x >= 0 && x < 160 && y >= 0 && y < 120 {
									idx[y*160+x] = v
								}
							}
						}
					}
				}
			}
			colours := [8]uint8{9, 12, 11, 10, 3, 15, 13, 14}
			draws := sc.Draws(SpriteOpts{Aspect: 1, Min: 1})
			left := 4
			for n := len(draws) - 1; n >= 0 && left > 0; n-- {
				d := draws[n]
				size, v := 1, colours[st.Me.Livery]
				if d.Sp.W >= 12 {
					size = 2
				}
				if d.Kind == DCar {
					v = colours[st.Cars[d.Car].Livery]
				}
				sprite(d.X+d.Sp.W/2, d.Y+d.Sp.H, size, v)
				left--
			}
			// the words: two groups over the sky, two at its foot
			c := NewCanvas(160, 120)
			quad := func(x, y int, s string) {
				for n := 0; n < len(s) && n < 4; n++ {
					c.Text(Font8, x+n*16, y, s[n:n+1], CHudFg, CNone, 1, 1)
				}
			}
			quad(12, 3, fmt.Sprintf("L%dP%d", st.Lap, st.Place))
			quad(88, 3, fmt.Sprintf("%d.%02d", st.Time/6000, st.Time/100%60))
			quad(12, 14, fmt.Sprintf("%3d", st.Speed))
			quad(88, 14, fmt.Sprintf("  G%d", st.Gear))
			for n, cl := range c.Pix {
				if cl == CHudFg {
					idx[n] = 15
				}
			}
			return picture(idx, 160, 120, o2, 1, 1)
		},
	})
}
