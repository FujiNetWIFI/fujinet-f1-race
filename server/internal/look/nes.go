package look

import (
	"fmt"
	"image"
	"math"
	"sort"

	"fujif1/internal/pal"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The NES, as its client draws it (src/nes): the picture the client is
// held to, pixel for pixel.
//
// The name table has a straight road, drawn once: 56 lines of it, each a
// row of the road at its own width, the road's middle at pixel 128. From
// the horizon down a timed loop tells the PPU on every scanline which of
// those lines to show and how far to slide it, so a row of road is two
// scanlines of one source line, put where the bend and the car's place
// across have it. The table beside it (the two are side by side, 512
// pixels) is ground, so a slide brings ground in, never the road's other
// side. The kerb's colour and the middle dash are a change of the tiles'
// bank; the ground's band is the other copy of the source, with the other
// palette; the far eight rows have one copy and no bands, for the table
// has thirty rows of tiles and no more.
//
// Over the road: sky in two blues that meet on a line of tiles, hills,
// clouds, and the words on the sky. A television's own edges hide the
// top and bottom eight of the PPU's 240 lines: the road goes to the last
// of them, so the loop ends with the frame. Cars and the things beside the road
// are sprites, 8 by 16, the player's own first, then the nearest first:
// the PPU shows eight on a line, so a picture that would make a ninth on
// any of its lines is left out whole. The road is the one colour every
// palette shares.

const (
	NesW      = 256
	NesH      = 240 // the PPU's lines: all of them are drawn
	NesWords  = 8   // the words' first line: two rows of them
	NesSkyLo  = 64  // the lower sky's first line
	NesRoad   = 128 // the road's first line: the loop's work is from here to the frame's end
	NesEnd    = NesH
	NesN      = 56 // rows of road, two lines each
	NesFar    = 8  // the farthest rows, whose ground has no bands
	NesHills  = 24 // lines of hills over the road
	NesCloudY = 38 // the clouds' first line
	NesOwnW   = 32 // the player's own car
	NesOwnH   = 21
	NesOwnX   = (NesW - NesOwnW) / 2
	NesCars   = 4  // the other cars shown: the nearest four
	NesOnLine = 8  // sprites the PPU shows on a line
	NesOAM    = 63 // ...and in all that this client uses (a byte counts their bytes)
	NesThings = 52 // things beside the road are drawn out to this row (nine slices off)
	NesLook   = 8  // ...and only the first so many from the eye's slice on are looked at
	NesSprH   = 48 // a picture is no taller than this: three sprites
)

// NesView is its road: whole pixels of width, and sums a 6502 does two
// bytes wide.
var NesView = road.NewView(NesW, NesN, 115, 1.15, false).Stepped(1).Coarse()

// NesCut is row k of the road: half its width, its kerb, its edge line and
// its dash, pixels.
func NesCut(k int) A7Cut { return a7Cut(int(NesView.HW[k] >> 8)) }

// NesSource is the source line of row k as inks (0 the road, 1 the
// ground, 2 red, 3 white), the road's middle at 128: with the kerb white
// or red, with the dash or without; or, on the line across the road, the
// road white from edge to edge.
func NesSource(k int, white, dash, line bool) (out [NesW]uint8) {
	c := NesCut(k)
	kerb := uint8(2)
	if white {
		kerb = 3
	}
	for x := range out {
		switch d := x - (NesW/2 - c.HW); {
		case d >= -c.Kerb && d < 0, d >= 2*c.HW && d < 2*c.HW+c.Kerb:
			out[x] = kerb
		case d < 0 || d >= 2*c.HW:
			out[x] = 1
		case line, d < c.Edge || d >= 2*c.HW-c.Edge:
			out[x] = 3
		case dash && d >= c.HW-c.Dash/2 && d < c.HW-c.Dash/2+c.Dash:
			out[x] = 3
		}
	}
	return
}

// NesSlide is how far a row's source line is slid to put its road's left
// edge at `left`: the source's pixel at the screen's left edge. 256 is
// the table of ground: all of the road is off the screen.
func NesSlide(k, left int) int {
	s := NesW/2 - NesCut(k).HW - left
	if s <= -NesW || s >= NesW {
		return NesW
	}
	return s & (2*NesW - 1)
}

// NesHillAt is the hills' height, lines, at pixel x of the backdrop (which
// comes round every 256).
func NesHillAt(x int) int { return int(atFar(0, x&(AtBack-1))*NesHills + 0.5) }

// nesDrawing is a kind's drawing, how wide it is where the player's car
// is 32 pixels, the widest it is shown, and what ink each class is. A car
// is its livery (ink 1) and black; the things beside the road have one
// palette between them: green, black and white.
func nesDrawing(kind int) (d *Drawing, at32 float64, most int, ink func(uint8) uint8) {
	const perM = NesOwnW / 2.5 // a car is 2.5 m wide
	switch kind {
	case A7Car:
		return CarArt(0, 0, 0, false), NesOwnW, 32, func(cl uint8) uint8 {
			if cl == CTyre || cl == CDark {
				return 2
			}
			return 1
		}
	case A7Tree: // (five metres, and no wider than two sprites: the sprites' table is 128)
		t := TreeArt()
		d = &Drawing{half: t.half, tall: 5}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*5/t.tall, s.y1*5/t.tall
			d.shapes = append(d.shapes, s)
		}
		return d, 2 * d.half * perM, 16, func(cl uint8) uint8 {
			if cl == CLeaf {
				return 1
			}
			return 2
		}
	case A7Post:
		d = PostArt()
		return d, 2 * d.half * perM, 8, func(cl uint8) uint8 {
			if cl == CKerbA {
				return 2
			}
			return 3
		}
	case A7Sign:
		d, most = SignArt(CBoardW), 16
	default:
		d, most = ArrowArt(), 16
	}
	// a board: white, its posts and what is on it black
	return d, 2 * d.half * perM, most, func(cl uint8) uint8 {
		switch cl {
		case CBoardW, CBoardY, CBoardB, CKerbB, CLine:
			return 3
		}
		return 2
	}
}

// nesWide is whether pictures are kept at a width: not at the odd ones
// under eight, nor at fourteen (the sprites' table has 128 places).
func nesWide(w int) bool { return w != 14 && (w >= 8 || w%2 == 0) }

var nesPics [A7Kinds][]*A7Pic

// NesPic is a kind's picture at width AtWidths[wi] (nil: it is never so
// wide).
func NesPic(kind, wi int) *A7Pic {
	if nesPics[kind] == nil {
		nesPics[kind] = make([]*A7Pic, len(AtWidths))
		d, _, most, ink := nesDrawing(kind)
		linesPerM := NesOwnH / 1.16 * 2.5 / NesOwnW
		if kind == A7ArrowL { // (the arrow's own sprites, turned over)
			d, _, most, ink = nesDrawing(A7Arrow)
		}
		for n, w := range AtWidths {
			if w > most {
				break
			}
			if !nesWide(w) {
				continue
			}
			h := min(NesSprH, max(1, int(math.Round(d.tall*linesPerM*float64(w)/(2*d.half)))))
			if kind == A7Car {
				h = max(1, (NesOwnH*w+NesOwnW/2)/NesOwnW)
			}
			sp := d.Raster(float64(w)/(2*d.half), float64(h)/d.tall)
			if kind == A7Sign {
				letters(sp, "GO", CBoardW)
			}
			p := &A7Pic{W: w, H: h, Pix: make([]uint8, w*h)}
			for i, cl := range sp.Pix {
				if cl != CNone {
					p.Pix[i] = ink(cl)
				}
			}
			nesPics[kind][n] = p
		}
	}
	return nesPics[kind][wi]
}

// NesOwnRow is the row the player's car stands on, and NesRef the half
// width of the road there: where a car is 32 pixels wide.
var NesOwnRow = sort.Search(NesN, func(k int) bool { return int(NesView.Z[k]) >= road.OwnUnits })

func nesRef() int { return NesCut(NesOwnRow).HW }

// NesWidth is which of AtWidths a kind is on road row r (-1: too small to
// draw): the nearest to its true width there.
func NesWidth(kind, r int) int {
	_, at32, most, _ := nesDrawing(kind)
	want := at32 * float64(NesCut(r).HW) / float64(nesRef())
	if want < 0.5 {
		return -1
	}
	best := -1
	for n, w := range AtWidths {
		if w <= most && nesWide(w) && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(AtWidths[best])-want)) {
			best = n
		}
	}
	return best
}

// NesOwn is the player's own car, straight (0) or steered right (left is
// the same sprites turned over): ink 1 its livery, 2 black, 3 white.
func NesOwn(steer int) *A7Pic {
	art := CarArt(0, steer, 0, false)
	sp := art.Raster(NesOwnW/(2*art.half), float64(NesOwnH)/art.tall)
	p := &A7Pic{W: sp.W, H: sp.H, Pix: make([]uint8, len(sp.Pix))}
	for i, cl := range sp.Pix {
		switch cl {
		case CNone:
		case CTyre, CDark:
			p.Pix[i] = 2
		case CWing, CHelmet:
			p.Pix[i] = 3
		default:
			p.Pix[i] = 1
		}
	}
	return p
}

// NesCell is one sprite: eight pixels by sixteen lines of a picture.
type NesCell struct {
	X, Y   int // its left edge and top line on the screen
	Pic    *A7Pic
	PX, PY int      // the picture's pixel at its top left (PY may be under 0: the picture's top is lower)
	Flip   bool     // turned over, left to right
	Inks   [4]uint8 // its inks' classes
}

// NesCells is a picture's sprites, its foot's last line on screen line
// foot and its left edge at x: the top row first, each in the order of
// the picture's own columns; those with nothing in them are none, and so
// are those whose left edge is off the screen (a sprite cannot begin left
// of it). Turned over, a column's sprite is as far from the picture's
// right edge as it was from its left.
func NesCells(p *A7Pic, x, foot int, inks [4]uint8, flip bool) (rows [][]NesCell) {
	nr := (p.H + 15) / 16
	for r := 0; r < nr; r++ {
		var row []NesCell
		py := p.H - 16*(nr-r)
		for cx := 0; 8*cx < p.W; cx++ {
			c := NesCell{X: x + 8*cx, Y: foot + 1 - 16*(nr-r), Pic: p, PX: 8 * cx, PY: py, Flip: flip, Inks: inks}
			if flip {
				c.X = x + p.W - 8 - 8*cx
			}
			if !c.any() || c.X < 0 || c.X >= NesW {
				continue
			}
			row = append(row, c)
		}
		rows = append(rows, row)
	}
	return
}

// At is the ink of the cell's pixel i across on its line j, as the
// sprite's tile has it (not turned over).
func (c *NesCell) At(i, j int) uint8 {
	x, y := c.PX+i, c.PY+j
	if x >= c.Pic.W || y < 0 || y >= c.Pic.H {
		return 0
	}
	return c.Pic.Pix[y*c.Pic.W+x]
}

func (c *NesCell) at(i, j int) uint8 {
	if c.Flip {
		i = 7 - i
	}
	x, y := c.PX+i, c.PY+j
	if x >= c.Pic.W || y < 0 || y >= c.Pic.H {
		return 0
	}
	return c.Pic.Pix[y*c.Pic.W+x]
}

func (c *NesCell) any() bool {
	for j := 0; j < 16; j++ {
		for i := 0; i < 8; i++ {
			if c.at(i, j) != 0 {
				return true
			}
		}
	}
	return false
}

// nesBands is the eight-line bands of the screen a sprite whose top line
// is y has lines in.
func nesBands(y int) []int {
	out := []int{y >> 3, y>>3 + 1}
	if y&7 != 0 {
		out = append(out, y>>3+2)
	}
	return out
}

// NesSprites is the frame's sprites in the order the PPU has them, the
// first in front: the player's car, the other cars from the nearest, the
// things beside the road from the nearest. A picture goes in whole or not
// at all: not if a band of the screen it has lines in would have more
// than eight sprites, or the PPU's table more than 64.
func NesSprites(sc *Scene) []NesCell {
	t, v, st := sc.St.Track, sc.V, sc.St
	var out []NesCell
	var count [NesH/8 + 3]int
	add := func(rows [][]NesCell) {
		n := 0
		var own [len(count)]int // what the picture has in each band: the more of two rows that share it
		for _, row := range rows {
			n += len(row)
			if len(row) == 0 {
				continue
			}
			for _, b := range nesBands(row[0].Y) {
				if b >= 0 && b < len(own) {
					own[b] = max(own[b], len(row))
				}
			}
		}
		with := count
		for b := range with {
			if with[b] += own[b]; own[b] > 0 && with[b] > NesOnLine {
				return
			}
		}
		if len(out)+n > NesOAM {
			return
		}
		count = with
		for _, row := range rows {
			out = append(out, row...)
		}
	}
	foot := func(r int) int { return NesEnd - 1 - 2*r }
	own := st.Me.Steer
	if own < 0 {
		own = 1
	}
	add(NesCells(NesOwn(own), NesOwnX, foot(sc.Own), [4]uint8{0, CBody + uint8(st.Me.Livery), CTyre, CHelmet}, st.Me.Steer < 0))

	type obj struct {
		kind, wi, x, row int
		inks             [4]uint8
	}
	place := func(list *[]obj, slice int, frac uint8, lat, kind int, inks [4]uint8, most int) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[most]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		wi := NesWidth(kind, r)
		if wi < 0 {
			return
		}
		left, _ := sc.Rows[r].Edges()
		if NesSlide(r, left) == NesW { // (a row that is all ground has no slide: the client shows nothing on it)
			return
		}
		hw, w := NesCut(r).HW, AtWidths[wi]
		x := left + hw + (lat*hw)>>6 - w/2
		if x <= -w || x >= NesW {
			return
		}
		*list = append(*list, obj{kind, wi, x, r, inks})
	}
	put := func(list []obj) {
		sort.SliceStable(list, func(a, b int) bool { return list[a].row < list[b].row })
		for _, o := range list {
			add(NesCells(NesPic(o.kind, o.wi), o.x, foot(o.row), o.inks, o.kind == A7ArrowL))
		}
	}
	// the others: the nearest four as the server lists them, two to a
	// palette (its ink 1 and its ink 3), black between
	var cars []obj
	for n, c := range st.Cars {
		if n == NesCars {
			break
		}
		inks := [4]uint8{0, CBody + uint8(c.Livery), CTyre, 0}
		place(&cars, c.Slice, c.Frac, c.Lat, A7Car, inks, v.N-1)
	}
	put(cars)
	// The things, from the first at or past the eye's slice, in the order
	// of their slices, round the lap's end: NesLook of them at most.
	var things []obj
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	ink := [4]uint8{0, CLeaf, CTyre, CLine}
	for n := 0; n < min(len(t.Things), NesLook); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if ds >= v.N+6 || dz > int(v.Z[NesThings]) { // (out of sight: and so is every one after it)
			break
		}
		if dz < 0 {
			continue
		}
		lat := int(th.Side) * track.ThingLat(th.Kind)
		kind := -1
		switch th.Kind {
		case track.KSign:
			kind = A7Sign
		case track.KTree:
			kind = A7Tree
		case track.KPost:
			kind = A7Post
		case track.KArrow:
			kind = A7Arrow
			if th.Flip {
				kind = A7ArrowL
			}
		}
		if kind >= 0 {
			place(&things, th.Slice, 0, lat, kind, ink, NesThings)
		}
	}
	put(things)
	return out
}

// NesField paints the PPU's 240 lines as the client makes them, in
// classes, but for the words (their lines are sky here).
func NesField(c *Canvas, sc *Scene) {
	NesBack(c, sc)
	// the sprites: on a line the first eight that have it, the first of
	// those with ink on a pixel
	cells := NesSprites(sc)
	for y := 0; y < NesH; y++ {
		var on []*NesCell
		for n := range cells {
			if cl := &cells[n]; y >= cl.Y && y < cl.Y+16 && len(on) < NesOnLine {
				on = append(on, cl)
			}
		}
		for n := len(on) - 1; n >= 0; n-- {
			cl := on[n]
			for i := 0; i < 8; i++ {
				if ink := cl.at(i, y-cl.Y); ink != 0 {
					c.Set(cl.X+i, y, cl.Inks[ink])
				}
			}
		}
	}
}

// NesBack is the background alone: the sky and the road.
func NesBack(c *Canvas, sc *Scene) {
	shift := AtariShift(sc.Head)
	clouds := AtariClouds()
	for y := 0; y < NesRoad; y++ {
		for x := 0; x < NesW; x++ {
			cl := CSky1
			if y >= NesSkyLo {
				cl = CSky3
			}
			bx := (x + shift) & (AtBack - 1)
			if j := y - NesCloudY; j >= 0 && j < len(clouds) && clouds[j][bx] != 0 {
				cl = CCloud
			}
			if NesRoad-y <= NesHillAt(bx) {
				cl = CFar2
			}
			c.Set(x, y, cl)
		}
	}
	slots := A78Slots(sc)
	row := func(s, y int) {
		k := slots[s]
		r := sc.Rows[k]
		z := AtariZone(r.Slice, r.Frac)
		left, _ := r.Edges()
		src := NesSource(k, z.Kerb == 1, z.Dash, z.Line)
		slide := NesSlide(k, left)
		ground := CGrassA
		if k < NesN-NesFar {
			ground += uint8(z.Band)
		}
		for x := 0; x < NesW; x++ {
			ink := uint8(1)
			if sx := (x + slide) & (2*NesW - 1); sx < NesW {
				ink = src[sx]
			}
			c.Set(x, y, [4]uint8{CRoadA, ground, CKerbA, CLine}[ink])
		}
	}
	for s := range slots {
		row(s, NesEnd-2-2*s)
		row(s, NesEnd-1-2*s)
	}
}

// NesWordsOn writes the words as the client has them: two rows of tiles on
// the sky, white; the lamps under the clock while they count, red or the
// road's grey (they go out: there is no green).
func NesWordsOn(c *Canvas, st *State) {
	put := func(row, col int, s string) { c.Text(Font8, col*8, NesWords+8*row, s, CHudFg, CNone, 1, 1) }
	lap := fmt.Sprintf("LAP %d/%d", st.Lap, st.Laps)
	if st.Qualify {
		lap = "QUALIFYING"
	}
	put(0, 1, lap)
	put(0, 12, "TIME "+Clock(st.Time, false))
	place := fmt.Sprintf("%s/%d", Ordinal(st.Place), st.Of)
	put(0, 31-len(place), place)
	put(1, 1, fmt.Sprintf("%3d KM/H", st.Speed))
	put(1, 25, fmt.Sprintf("GEAR %d", st.Gear))
	if st.Lit >= 1 && st.Lit <= 5 {
		for n := 0; n < 5; n++ {
			cl := CHudDim
			if n < st.Lit {
				cl = CLight
			}
			c.Rect(8*(14+n), NesWords+8, 8*(14+n)+6, NesWords+8+6, cl)
		}
	}
}

// NesColours is a theme in the PPU's colours, a class each. (By day the
// nearest of its blues are violets: the sky's are named.)
func NesColours(th *Theme) (class [NClasses]uint8) {
	set := append([]uint32(nil), pal.NES[:]...)
	for _, n := range []int{0x0D, 0x0E, 0x1D, 0x1E, 0x2E, 0x3E, 0x1F, 0x2F, 0x3F} {
		set[n] = set[0x0F] // the blacks: one will do
	}
	rgb := th.RGB
	if th.Name == "day" {
		rgb[CSky1], rgb[CSky3], rgb[CFar2] = 0x64B0FF, 0xC0DFFF, 0x007C8D
	}
	for cl, v := range rgb {
		class[cl] = uint8(pal.Nearest(set, v))
	}
	class[CKerbB], class[CCloud], class[CHelmet], class[CHudFg], class[CHudHi] = class[CLine], class[CLine], class[CLine], class[CLine], class[CLine] // (one white)
	class[CHudDim], class[CLight] = class[CRoadA], class[CKerbA]                                                                                      // (a lamp is the kerb's red, or the road's grey)
	return
}

func init() {
	add(&Machine{
		Name: "nes", Title: "Nintendo Entertainment System", W: NesW, H: NesH, Aspect: 8.0 / 7, FPS: 60,
		Note: "A straight road in the name table, a line of it for each row; a timed loop picks the line and the slide on every scanline from the horizon down, so a row is two scanlines. " +
			"The kerb's colour and the dash are a change of the tiles' bank, the ground's band the source's other copy with the other palette; the far sixteen lines have no bands. " +
			"The road's grey is the one colour all the palettes share. Cars and the things beside the road are sprites, eight to a line: what would make a ninth is left out whole. " +
			"The nearest four of the other cars, each a livery and black; the player's own has white too. No hills, as the Ataris.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(NesW, NesH)
			sc := Build(NesView, st, NesEnd-1, 0)
			NesField(c, sc)
			NesWordsOn(c, st)
			class := NesColours(th)
			var rgb [NClasses]uint32
			for cl, v := range class {
				rgb[cl] = pal.NES[v]
			}
			return c.Image(&rgb)
		},
	})
}
