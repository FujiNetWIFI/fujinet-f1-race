package look

import (
	"image"
	"math"

	"fujif1/internal/pal"
	"fujif1/internal/road"
)

// The Atari 400/800/XL/XE and the 5200, as the client makes the screen
// (src/atari): this is what it is held to, pixel for pixel, and where its
// tables come from (cmd/atarigen).
//
// The screen is two rows of words and 176 lines of picture. The road is
// 48 rows of ANTIC mode D, two lines each: a row is a ready-made strip,
// one of 48 widths in four pixel shifts, and the display list points into
// it where the road's left edge should be. Nothing is drawn, so the road
// moves a pixel at a time, sixty times a second. The colours are the
// row's: the ground, the road, the kerb and the middle dashes, changed by
// display list interrupts two rows apart or more. Over the road the sky is
// mode E, a line at a time: the far hills and the clouds are strips too,
// slid by the fine scroll.
const (
	AtW      = 160 // the picture's pixels across
	AtN      = 48  // rows of road on the flat
	AtRowH   = 2   // lines a row
	AtTop    = 16  // the first line under the words
	AtLines  = 192
	AtHills  = 15 // lines of far hills over the road
	AtCloudY = 26 // the clouds' first line, and how many
	AtCloudN = 14
	AtBack   = 256 // the backdrop comes round every this many pixels: four to a unit of heading
	AtApart  = 2   // rows from one change of colours to the next, at least
	AtStubs  = 29  // stretches of road a frame may have: an interrupt's stub each
	AtEdge   = 168 // where a ready-made row's road begins, pixels into its ground
)

// AtariView is its road. It has no hills: a rise in view costs the 6502
// some five thousand cycles a frame for where each row then goes, and the
// road keeps its sixty frames a second instead.
var AtariView = road.NewView(AtW, AtN, 72, 1.15, false).Stepped(1)

// AtRow is a width of road: half of it, its kerbs and its dashes, pixels.
type AtRow struct{ HW, Kerb, Dash int }

// AtariRow is row k's (0 the nearest).
func AtariRow(k int) AtRow {
	hw := int(AtariView.HW[k] >> 8)
	r := AtRow{HW: hw, Kerb: (hw*28 + 128) >> 8}
	if hw >= 6 {
		r.Dash = max(1, (hw*10+128)>>8)
	}
	return r
}

// The four inks of a mode E pixel.
const (
	AtBK  = iota // the ground
	AtPF0        // the road
	AtPF1        // the kerb
	AtPF2        // the dashes
)

// AtariPixels is a ready-made row: width k, moved p pixels (0 to 3), as
// inks from pixel `from` on, n of them. The road begins at pixel AtEdge+p.
func AtariPixels(k, p, from, n int) []uint8 {
	r := AtariRow(k)
	out := make([]uint8, n)
	left := AtEdge + p
	for i := range out {
		switch x := from + i - left; {
		case x >= -r.Kerb && x < 0, x >= 2*r.HW && x < 2*r.HW+r.Kerb:
			out[i] = AtPF1
		case x >= r.HW-r.Dash/2 && x < r.HW-r.Dash/2+r.Dash:
			out[i] = AtPF2
		case x >= 0 && x < 2*r.HW:
			out[i] = AtPF0
		}
	}
	return out
}

// AtZone is the colours a stretch of road has: which band of ground and
// road, which of the kerb's two, whether the dashes are painted, and
// whether it is the line.
type AtZone struct {
	Band, Kerb int
	Dash, Line bool
}

// AtariZone is the zone of a place on the lap: a slice and the top bit of
// its fraction.
func AtariZone(slice int, frac uint8) AtZone {
	half := int(frac >> 7)
	return AtZone{Band: slice >> 1 & 1, Kerb: (slice*2 + half) & 1, Dash: slice&1 == 0, Line: slice == 0 && half == 0}
}

// AtLine is a row of the screen that shows road.
type AtLine struct {
	Y    int    // its upper line on the screen
	Row  int    // the row of road it shows
	L    int    // the road's left edge, pixels (it may be off the screen)
	Zone AtZone // its colours, as the interrupts leave them
	DLI  bool   // it interrupts, for the colours of the rows under it
}

// AtariLines is the road's rows on the screen, top first, for a scene on
// AtariView.
// Atari48K is set for the 48K 400/800's build of the client, which has no
// room for all of the picture: its sky is plain (no clouds, no far hills),
// and its near rows' edges are on even pixels (their strips are kept in
// two shifts, not four).
var Atari48K bool

// AtariBias is what the client adds to a row's left edge so that it is
// never less than 0 while any of the row shows: a multiple of 4 (the
// edge's low two bits choose the strip), and small enough that the
// furthest right the edge may be is still under 256. The nearest rows are
// too wide for one (0): their edge is left of the screen as often as not,
// and the client has both cases.
func AtariBias(k int) int {
	r := AtariRow(k)
	b := (2*r.HW + r.Kerb - 1 + 3) &^ 3
	if AtW-1+r.Kerb+b > 255 {
		return 0
	}
	return b
}

// AtariEdge is where the client has row k's left edge, for the true one.
func AtariEdge(k, left int) int {
	if Atari48K && AtariBias(k) == 0 {
		return left &^ 1
	}
	return left
}

func AtariLines(sc *Scene) []AtLine {
	var lines []AtLine
	for i := len(sc.Rows) - 1; i >= 0; i-- {
		r := sc.Rows[i]
		for k := r.Span - 1; k >= 0; k-- {
			if r.Y+k >= sc.Top {
				continue
			}
			left, _ := r.Edges()
			lines = append(lines, AtLine{Y: AtLines - AtRowH*(r.Y+k+1), Row: i, L: AtariEdge(i, left), Zone: AtariZone(r.Slice, r.Frac)})
		}
	}
	// The colours change where the zone does, counted up from the bottom
	// row: but no sooner than AtApart rows after the last change (far off,
	// zones run together), no more often than there are stubs for, and
	// never so as to leave fewer than AtApart rows over the last change.
	// A stretch has the zone of its bottom row; the interrupt that sets
	// it is on the row over its top one. Row AtFarRow always begins a
	// stretch, whatever its zone: its interrupt hands the players back to
	// the player's own car (atarispr.go). So the row under it never does,
	// and the rows under that leave it a stub.
	n := len(lines)
	last, changes, under := n-1, 0, -1 // the bottom row of the stretch being walked; the stretch under it
	for i := n - 2; i >= 0; i-- {      // (lines is top first: n-1 is the bottom row)
		row := lines[i].Row
		most := AtStubs - 1
		if row < AtFarRow {
			most--
		}
		begins := lines[i].Zone != lines[last].Zone && row != AtFarRow-1 && last-i >= AtApart && changes < most
		if begins || row == AtFarRow {
			lines[i].DLI = true // (the row over a stretch interrupts for it)
			under, last = last, i
			changes++
		} else {
			lines[i].Zone = lines[last].Zone
		}
	}
	if under >= 0 && last+1 < AtApart { // the top stretch is too short: it is the one under it
		lines[last].DLI = false
		for i := 0; i <= last; i++ {
			lines[i].Zone = lines[under].Zone
		}
	}
	return lines
}

// AtariSkyStep is the shade of sky (0 to 7) on line y, with the road's
// first line at skyline: the sky darkens upward a step every ten lines,
// but a step that would fall within three lines of the road's own
// interrupt is not taken.
func AtariSkyStep(y, skyline int) int {
	step := 0
	for k := 1; k < 8; k++ {
		if at := AtTop + 10*k; at <= y && at <= skyline-3 {
			step = k
		}
	}
	return step
}

// atFar is the far hills' height (0 to 1) at pixel x of the backdrop,
// which comes round every AtBack pixels.
func atFar(layer, x int) float64 {
	a := float64(x) / AtBack * 2 * math.Pi
	if layer == 0 {
		return 0.52 + 0.24*math.Sin(a+1) + 0.14*math.Sin(2*a+2.2) + 0.08*math.Sin(4*a+0.7)
	}
	return 0.30 + 0.16*math.Sin(a+4) + 0.10*math.Sin(3*a+1.3) + 0.05*math.Sin(7*a+3)
}

// AtariHills is the backdrop's hills: AtHills lines of AtBack pixels,
// each 0 (sky), 1 (the far range) or 2 (the nearer).
func AtariHills() [][]uint8 {
	out := make([][]uint8, AtHills)
	for j := range out {
		out[j] = make([]uint8, AtBack)
		for x := range out[j] {
			up := AtHills - j // lines from the foot
			if up <= int(atFar(1, x)*AtHills+0.5) {
				out[j][x] = 2
			} else if up <= int(atFar(0, x)*AtHills+0.5) {
				out[j][x] = 1
			}
		}
	}
	return out
}

// AtariClouds is the backdrop's clouds: AtCloudN lines of AtBack pixels, 1
// where there is cloud.
func AtariClouds() [][]uint8 {
	out := make([][]uint8, AtCloudN)
	for j := range out {
		out[j] = make([]uint8, AtBack)
		for x := range out[j] {
			for _, c := range [][3]float64{{52, 7, 20}, {182, 8, 15}} { // middle, line, half width
				in := func(ox, oy, rx, ry float64) bool {
					p, q := (float64(x)-c[0]-ox*c[2])/(rx*c[2]), (float64(j)-c[1]-oy*5)/(ry*5)
					return p*p+q*q <= 1
				}
				if in(0, 0.3, 1, 0.9) || in(-0.35, -0.3, 0.5, 1.0) || in(0.3, -0.4, 0.42, 0.8) {
					out[j][x] = 1
				}
			}
		}
	}
	return out
}

// AtariShift is how far the backdrop has moved, pixels, for a heading.
func AtariShift(head int) int { return head >> 6 & (AtBack - 1) }

// AtariField paints the 176 lines under the words as the client's display
// list and interrupts make them, in classes, on a canvas of 160 by 192;
// the sky's lines are CSky0 and are coloured by AtariSkyStep.
func AtariField(c *Canvas, sc *Scene) []AtLine {
	lines := AtariLines(sc)
	skyline := AtLines - AtRowH*len(lines) // the first line of road
	shift := AtariShift(sc.Head)
	hills, clouds := AtariHills(), AtariClouds()
	for y := AtTop; y < skyline; y++ {
		for x := 0; x < AtW; x++ {
			cl := CSky0
			bx := (x + shift) & (AtBack - 1)
			if j := y - AtCloudY; !Atari48K && j >= 0 && j < AtCloudN && clouds[j][bx] != 0 {
				cl = CCloud
			}
			if j := y - (skyline - AtHills); !Atari48K && j >= 0 && j < AtHills && hills[j][bx] != 0 {
				cl = CFar + hills[j][bx] - 1
			}
			c.Set(x, y, cl)
		}
	}
	for _, ln := range lines {
		set := AtariRow(ln.Row)
		z := ln.Zone
		grass, tar, kerb := CGrassA+uint8(z.Band), CRoadA+uint8(z.Band), CKerbA+uint8(z.Kerb)
		dash := tar
		if z.Line {
			tar = CLine
		}
		if z.Dash {
			dash = CLine
		}
		for y := ln.Y; y < ln.Y+AtRowH; y++ {
			c.HLine(0, AtW, y, grass)
			c.HLine(max(0, ln.L-set.Kerb), min(AtW, ln.L), y, kerb)
			c.HLine(max(0, ln.L), min(AtW, ln.L+2*set.HW), y, tar)
			c.HLine(max(0, ln.L+set.HW-set.Dash/2), min(AtW, ln.L+set.HW-set.Dash/2+set.Dash), y, dash)
			c.HLine(max(0, ln.L+2*set.HW), min(AtW, ln.L+2*set.HW+set.Kerb), y, kerb)
		}
	}
	return lines
}

// The player's own car: two players side by side for the livery, each dot
// two clocks wide; a third four times as wide for the white of the wing
// and the helmet; two missiles, four times as wide and black (the missiles
// are a fifth player), for the tyres. It stands where it stands: in the
// middle, its foot on row OwnRow's lower line. (atarispr.go: which players,
// and the other cars.)
const (
	AtOwnW    = 32  // clocks across
	AtOwnH    = 29  // lines
	AtOwnX    = 64  // its left edge
	AtOwnFoot = 181 // its last line
	AtTyreW   = 8   // a tyre's width, and where the two are from the left edge
	AtTyreL   = 3
	AtTyreR   = 21
)

// AtCar is the car's three layers: a line's sixteen dots of livery (the
// left one bit 15), its eight of white (the left one bit 7), and the lines
// from Tyres down that have tyres.
type AtCar struct {
	Livery [AtOwnH]uint16
	White  [AtOwnH]uint8
	Tyres  int
}

// AtariOwn is the player's own car, steered left (-1), straight or right.
func AtariOwn(steer int) AtCar {
	var car AtCar
	art := CarArt(0, steer, 0, false)
	fine := art.Raster(16/(2*art.half), float64(AtOwnH)/art.tall)
	wide := art.Raster(8/(2*art.half), float64(AtOwnH)/art.tall)
	car.Tyres = AtOwnH
	for j := 0; j < AtOwnH; j++ {
		for i := 0; i < 16; i++ {
			switch cl := fine.Pix[j*fine.W+i]; {
			case cl >= CBody, cl == CLight:
				car.Livery[j] |= 0x8000 >> i
			case cl == CTyre && j < car.Tyres:
				car.Tyres = j
			}
		}
		for i := 0; i < 8; i++ {
			if cl := wide.Pix[j*wide.W+i]; cl == CWing || cl == CHelmet {
				car.White[j] |= 0x80 >> i
			}
		}
	}
	return car
}

// atariSky is the sky's eight shades, top to horizon, in the machine's
// colours.
func atariSky(th *Theme, quant func(uint32) uint32) (out [8]uint32) {
	for step := range out {
		at := step * 3 * 256 / 7
		k := min(2, at/256)
		a, b, f := th.RGB[CSky0+uint8(k)], th.RGB[CSky0+uint8(k)+1], at-k*256
		mix := func(shift uint) uint32 {
			p, q := int(a>>shift&255), int(b>>shift&255)
			return uint32(p+(q-p)*f/256) << shift
		}
		out[step] = quant(mix(16) | mix(8) | mix(0))
	}
	return
}

// AtariColours is a theme in the colour registers' values: the sky's
// eight, then each class's.
func AtariColours(th *Theme) (sky [8]uint8, class [NClasses]uint8) {
	gtia := pal.TIANTSC[:]
	for n, rgb := range atariSky(th, func(v uint32) uint32 { return v }) {
		sky[n] = uint8(pal.Nearest(gtia, rgb) << 1)
	}
	for cl, rgb := range th.RGB {
		class[cl] = uint8(pal.Nearest(gtia, rgb) << 1)
	}
	return
}

func init() {
	gtia := pal.TIANTSC[:]
	add(&Machine{
		Name: "atari", Title: "Atari 400/800/XL/XE and Atari 5200", W: 320, H: 192, Aspect: 109.0 / 128, FPS: 60,
		Note: "The road is 48 rows of ANTIC mode D, two lines each: a row is a ready-made strip of its own width, and the display list points into it where the road should be, " +
			"so nothing is drawn and it moves sixty times a second: to keep that, the road has no hills. Four colours a row (ground, road, kerb, dashes), changed by interrupts two rows apart or more: far off, the stripes run together. " +
			"Cars and signs are players and missiles, a car in three colours: the player's own, one more beside it, two on the lines above; a third on a line flickers. " +
			"A player is 32 clocks wide at most, so there is no gantry and no grandstand: the lamps are in the words.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(AtW, AtLines)
			sc := Build(AtariView, st, AtLines-1, 0)
			sc.RowH = AtRowH
			lines := AtariField(c, sc)
			skyline := AtLines - AtRowH*len(lines)
			// (the other cars and the signs: as the client will have them, not yet as it has)
			draws := sc.Draws(SpriteOpts{Aspect: 109.0 / 64, Things: true, XStep: 2, Keep: 3, KeepT: 2, MaxW: 32, NoOwn: true,
				Only: func(kind uint8) bool { return kind <= 2 || kind == 4 }})
			lineLimit(draws, AtLines, 4, func(d *Draw) int { return 2 })
			for _, d := range draws {
				c.Put(d.Sp, d.X, d.Y)
			}
			AtariSprites(c, sc)
			img := c.Image(tint(th, near(gtia)))
			sky := atariSky(th, near(gtia))
			for y := AtTop; y < AtLines; y++ {
				for x := 0; x < AtW; x++ {
					if c.Pix[y*AtW+x] == CSky0 {
						img.SetRGBA(x, y, rgba(sky[AtariSkyStep(y, skyline)]))
					}
				}
			}
			hud := NewCanvas(320, 16)
			hudWide(hud, st, Font8, 0, false, 8)
			return over(double(img), hud.Image(tint(Themes["day"], near(gtia))))
		},
	})
}
