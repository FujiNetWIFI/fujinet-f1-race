package look

import (
	"image"
	"math"
	"sort"

	"fujif1/internal/pal"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The Atari 7800, as the client makes the screen (src/atari7800): this is
// what it is held to, pixel for pixel, and where its tables come from
// (cmd/a78gen).
//
// The screen is two rows of words (320A) and 176 lines of picture (160A),
// which are 88 slots of two lines, each a zone of MARIA's with a list of
// its own. The road is 48 rows, a slot each on the flat: a row is a
// ready-made strip, one object (two for the near rows, which are wider
// than an object may be and still go off the screen's left), put where the
// road's left kerb should be. The zone's upper line reads the strip a page
// higher: so the road's width is a line's, 96 of them, and only its lean
// is a row's. Nothing is drawn, and it moves a pixel at a time, sixty
// times a second.
//
// It has no hills: where each row then goes is some three thousand cycles
// a frame, and the road keeps its sixty frames a second instead. The
// ground is the background colour; a row on the other band of ground has
// two objects of that under its strip. The sky is the background too,
// changed a shade every ten lines by an interrupt; the far hills and the
// clouds are objects. Cars and the things beside the road are objects, a
// header in every slot they stand in. The road is one shade of grey: a
// second, for its bands, would be a palette and a store a row.
const (
	A7W      = 160 // the picture's pixels across
	A7N      = 48  // rows of road on the flat
	A7Top    = 16  // the first line under the words
	A7Lines  = 192
	A7Slots  = (A7Lines - A7Top) / 2
	A7Pics   = 60 // the slots from the bottom whose lists may have pictures: the rows', and twelve over them
	A7Hills  = 16  // lines of far hills over the road
	A7CloudY = 10  // the clouds' first line under the words, and how many
	A7CloudN = 14
	A7Back   = 256 // the backdrop comes round every this many pixels
	A7Sky    = 10  // lines a shade of sky
	A7OwnW   = 32  // the player's own car
	A7OwnH   = 29
	A7OwnX   = 64
	A7Things = 45 // things beside the road are drawn out to this row
	A7Look   = 8  // ...and only the first so many from the eye's slice on are looked at
	A7Budget = 36 // slots of pictures a frame has the time for: the things beside the road go first, the farthest cars last
	A7Most   = 6  // pictures in one slot, besides the player's car
	A7SprH   = 56 // a picture is no taller than this
)

// A78View is its road: whole pixels of width, and sums a 6502 does two
// bytes wide.
var A78View = road.NewView(A7W, A7N, 72, 1.15, false).Stepped(1).Coarse()

// A7Cut is a line of road: half its width, a kerb, an edge line and the
// middle dash, pixels.
type A7Cut struct{ HW, Kerb, Edge, Dash int }

func a7Cut(hw int) A7Cut {
	c := A7Cut{HW: hw, Kerb: (hw*28 + 128) >> 8, Edge: (hw*8 + 128) >> 8}
	if hw >= 6 {
		c.Dash = max(1, (hw*10+128)>>8)
	}
	return c
}

// A78Row is row k's two lines: the lower, which is the row's own width,
// and the upper, half a row further off.
func A78Row(k int) (lower, upper A7Cut) {
	hw := int(A78View.HW[k] >> 8)
	up := (72*256*(2*(A7N-k)-2)/(2*A7N-1) + 128) >> 8
	return a7Cut(hw), a7Cut(max(1, min(hw, up)))
}

// A78Bytes is how many bytes row k's strip is wide: it begins at the lower
// line's left kerb.
func A78Bytes(k int) int {
	lo, _ := A78Row(k)
	return (2*lo.HW + 2*lo.Kerb + 3) / 4
}

// A78Seam is how many of them are a near row's left object (0: the row is
// one object): the dash is in the right one.
func A78Seam(k int) int {
	if A78Bytes(k) <= 24 {
		return 0
	}
	lo, _ := A78Row(k)
	return (lo.Kerb + lo.HW - lo.Dash/2) / 4
}

// A78Strip is row k's two lines as inks (0 clear, 1 the road, 2 red, 3
// white), A78Bytes(k) * 4 of them each: with the kerb white or red, with
// the dash or without.
func A78Strip(k int, white, dash bool) (lower, upper []uint8) {
	lo, up := A78Row(k)
	n := A78Bytes(k) * 4
	kerb := uint8(2)
	if white {
		kerb = 3
	}
	line := func(c A7Cut) []uint8 {
		out := make([]uint8, n)
		left := lo.Kerb + lo.HW - c.HW // where this line's road begins
		for x := range out {
			switch d := x - left; {
			case d >= -c.Kerb && d < 0, d >= 2*c.HW && d < 2*c.HW+c.Kerb:
				out[x] = kerb
			case d < 0 || d >= 2*c.HW:
			case d < c.Edge || d >= 2*c.HW-c.Edge:
				out[x] = 3
			case dash && d >= c.HW-c.Dash/2 && d < c.HW-c.Dash/2+c.Dash:
				out[x] = 3
			default:
				out[x] = 1
			}
		}
		return out
	}
	return line(lo), line(up)
}

// A78Slots is the row of road each slot shows, the bottom slot first: as
// many as the road has (the sky is over them).
func A78Slots(sc *Scene) []int {
	out := make([]int, sc.Top)
	for i, r := range sc.Rows {
		for k := 0; k < r.Span; k++ {
			if r.Y+k < sc.Top {
				out[r.Y+k] = i
			}
		}
	}
	return out
}

// A78SkyStep is the shade of sky (0 to 7) on line y of the screen, the
// road having `top` slots: a shade every ten lines, as long as the step
// is over the road's first slot. A step's interrupt has time for one wait
// for the line's end: the shade begins a line sooner than its slot.
func A78SkyStep(y, top int) int {
	step := 0
	for k := 1; k < 8; k++ {
		if A7Sky*k/2 < A7Slots-top && A7Top+A7Sky*k-1 <= y {
			step = k
		}
	}
	return step
}

// A78Hills is the backdrop's hills: A7Hills lines of A7Back pixels, each 0
// (sky), 1 (the far range) or 2 (the nearer).
func A78Hills() [][]uint8 {
	out := make([][]uint8, A7Hills)
	for j := range out {
		out[j] = make([]uint8, A7Back)
		for x := range out[j] {
			up := A7Hills - j
			if up <= int(atFar(1, x)*A7Hills+0.5) {
				out[j][x] = 2
			} else if up <= int(atFar(0, x)*A7Hills+0.5) {
				out[j][x] = 1
			}
		}
	}
	return out
}

// The kinds of picture.
const (
	A7Car    = iota // a car: its body ink 1, its tyres ink 3
	A7Sign          // a board on posts
	A7Tree          // a tree
	A7Post          // a marker
	A7Arrow         // a board of chevrons that point right
	A7ArrowL        // ...and left
	A7Kinds
)

// A7Pic is a picture: H lines of W pixels, inks 0 (clear) to 3.
type A7Pic struct {
	W, H int
	Pix  []uint8
}

// a7Drawing is a kind's drawing, how wide it is for a half width of road
// of 64 (where a car is 32 pixels), the widest it is shown, and what ink
// each class is.
func a7Drawing(kind int) (d *Drawing, at64 float64, most int, ink func(uint8) uint8) {
	const perM = A7OwnW / 2.5 // a car is 2.5 m wide
	switch kind {
	case A7Car:
		return CarArt(0, 0, 0, false), A7OwnW, 32, func(cl uint8) uint8 {
			if cl == CTyre || cl == CDark {
				return 3
			}
			return 1
		}
	case A7Tree: // (five metres: a taller one is too many slots)
		t := TreeArt()
		d = &Drawing{half: t.half, tall: 5}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*5/t.tall, s.y1*5/t.tall
			d.shapes = append(d.shapes, s)
		}
		return d, 2 * d.half * perM, 24, func(cl uint8) uint8 { return map[uint8]uint8{CLeaf: 1, CLeaf2: 2, CTrunk: 3}[cl] }
	case A7Post:
		d = PostArt()
		return d, 2 * d.half * perM, 8, func(cl uint8) uint8 {
			if cl == CKerbA {
				return 2
			}
			return 3
		}
	case A7Sign:
		d, most = SignArt(CBoardW), 24
	default:
		d, most = ArrowArt(), 16
	}
	// a board: white, its posts the road's grey, what is on it red
	return d, 2 * d.half * perM, most, func(cl uint8) uint8 {
		switch cl {
		case CBoardW, CBoardY, CBoardB, CKerbB, CLine:
			return 3
		case CPost:
			return 1
		}
		return 2
	}
}

var a7Pics [A7Kinds][]*A7Pic

// A78Pic is a kind's picture at width AtWidths[wi] (nil: it is never so
// wide).
func A78Pic(kind, wi int) *A7Pic {
	if a7Pics[kind] == nil {
		a7Pics[kind] = make([]*A7Pic, len(AtWidths))
		d, _, most, ink := a7Drawing(kind)
		linesPerM := A7OwnH / 1.16 * 2.5 / A7OwnW
		for n, w := range AtWidths {
			if w > most {
				break
			}
			h := min(A7SprH, max(1, int(math.Round(d.tall*linesPerM*float64(w)/(2*d.half)))))
			if kind == A7Car {
				h = max(1, (A7OwnH*w+A7OwnW/2)/A7OwnW)
			}
			sp := d.Raster(float64(w)/(2*d.half), float64(h)/d.tall)
			if kind == A7Sign {
				letters(sp, "GO", CBoardW)
			}
			if kind == A7ArrowL {
				sp = sp.Flip()
			}
			p := &A7Pic{W: w, H: h, Pix: make([]uint8, w*h)}
			for i, cl := range sp.Pix {
				if cl != CNone {
					p.Pix[i] = ink(cl)
				}
			}
			a7Pics[kind][n] = p
		}
	}
	return a7Pics[kind][wi]
}

// A78Width is which of AtWidths a kind is on road row r (-1: too small to
// draw): the nearest to its true width there.
func A78Width(kind, r int) int {
	_, at64, most, _ := a7Drawing(kind)
	lo, _ := A78Row(r)
	want := at64 * float64(lo.HW) / 64
	if want < 0.5 {
		return -1
	}
	best := 0
	for n, w := range AtWidths {
		if w <= most && math.Abs(float64(w)-want) < math.Abs(float64(AtWidths[best])-want) {
			best = n
		}
	}
	return best
}

// A78Own is the player's own car, steered left (-1), straight or right:
// ink 1 its livery, 2 black, 3 white.
func A78Own(steer int) *A7Pic {
	art := CarArt(0, steer, 0, false)
	sp := art.Raster(A7OwnW/(2*art.half), float64(A7OwnH)/art.tall)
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

// A7Obj is a picture on the screen.
type A7Obj struct {
	Kind, WI int
	X        int      // its left edge (it may be off the screen's)
	Slot     int      // the slot its last line is the lower line of
	Row      int      // the road row it stands on
	Inks     [4]uint8 // its inks' classes
	Cut      int      // it is not put in slots under this one
	Car      int      // which of the other cars, counted without ours (-1: a thing)
}

// Slots is how many slots the picture stands in.
func (o *A7Obj) Slots() int { return (A78Pic(o.Kind, o.WI).H + 1) / 2 }

// A78CarInks is the inks of any of the other cars: its livery (ink 1 in
// its picture; the client has it as ink 1 or 2, two cars to a palette)
// and black tyres.
func A78CarInks(livery int) (inks [4]uint8) {
	inks[1], inks[3] = CBody+uint8(livery), CTyre
	return
}

// A78Objects is what stands on the road, as the client shows it: the
// farthest first, which is the order they are put in the lists.
func A78Objects(sc *Scene) []*A7Obj {
	t, v, st := sc.St.Track, sc.V, sc.St
	var objs []*A7Obj
	place := func(slice int, frac uint8, lat, kind int, inks [4]uint8, car int) bool {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[v.N-1]) || car < 0 && dz > int(v.Z[A7Things]) {
			return false
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		row := sc.Rows[r]
		wi := A78Width(kind, r)
		if wi < 0 || row.Span == 0 || row.Y >= sc.Top {
			return false
		}
		left, _ := row.Edges()
		lo, _ := A78Row(r)
		if e := left - lo.Kerb; e >= A7W || e+4*A78Bytes(r) <= 0 { // (its strip is off the screen: the client does not know where)
			return false
		}
		w := AtWidths[wi]
		x := left + lo.HW + (lat*lo.HW)>>6 - w/2
		if x <= -w || x >= A7W {
			return false
		}
		o := &A7Obj{Kind: kind, WI: wi, X: x, Slot: row.Y, Row: r, Inks: inks, Car: car}
		if r > sc.Own && x < A7OwnX+A7OwnW && x+w > A7OwnX { // the player's car is in front of it
			o.Cut = sc.Own + (A7OwnH+1)/2
		}
		objs = append(objs, o)
		return true
	}
	for n, c := range st.Cars {
		place(c.Slice, c.Frac, c.Lat, A7Car, A78CarInks(c.Livery), n)
	}
	// The things, from the first at or past the eye's slice, in the order
	// of their slices, round the lap's end: A7Look of them at most.
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	tree := [4]uint8{0, CGrassB, CLeaf2, CTrunk}
	board := [4]uint8{0, CRoadA, CKerbA, CLine}
	for n := 0; n < min(len(t.Things), A7Look); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if ds >= v.N+6 || dz > int(v.Z[A7Things]) { // (out of sight: and so is every one after it)
			break
		}
		if dz < 0 {
			continue
		}
		lat := int(th.Side) * track.ThingLat(th.Kind)
		switch th.Kind {
		case track.KSign:
			place(th.Slice, 0, lat, A7Sign, board, -1)
		case track.KTree:
			place(th.Slice, 0, lat, A7Tree, tree, -1)
		case track.KPost:
			place(th.Slice, 0, lat, A7Post, board, -1)
		case track.KArrow:
			kind := A7Arrow
			if th.Flip {
				kind = A7ArrowL
			}
			place(th.Slice, 0, lat, kind, board, -1)
		}
	}
	sort.SliceStable(objs, func(a, b int) bool { return objs[a].Row > objs[b].Row })
	// No more slots of pictures than a frame has time for. The cars come
	// first: if they alone are too many, the farthest go. Then the things,
	// the nearest first, each if there is room for it still.
	cars := 0
	for _, o := range objs {
		if o.Car >= 0 {
			cars += o.Slots()
		}
	}
	keep := make([]bool, len(objs))
	for n, o := range objs {
		if o.Car >= 0 {
			if cars > A7Budget {
				cars -= o.Slots()
				continue
			}
			keep[n] = true
		}
	}
	left := A7Budget - cars
	for n := len(objs) - 1; n >= 0; n-- {
		if o := objs[n]; o.Car < 0 && o.Slots() <= left {
			left -= o.Slots()
			keep[n] = true
		}
	}
	var out []*A7Obj
	for n, o := range objs {
		if keep[n] {
			out = append(out, o)
		}
	}
	return out
}

// A78Field paints the 176 lines under the words as the client's lists
// make them, in classes, on a canvas of 160 by 192; the sky's lines are
// CSky0 and are coloured by A78SkyStep. It returns how many slots the
// road has.
func A78Field(c *Canvas, sc *Scene) int {
	slots := A78Slots(sc)
	top := len(slots)
	skyline := A7Lines - 2*top // the first line of road
	shift := AtariShift(sc.Head)
	hills, clouds := A78Hills(), AtariClouds()
	for y := A7Top; y < skyline; y++ {
		for x := 0; x < A7W; x++ {
			cl := CSky0
			bx := (x + shift) & (A7Back - 1)
			if j := y - A7Top - A7CloudY; j >= 0 && j < A7CloudN && clouds[j][bx] != 0 {
				cl = CCloud
			}
			if j := y - (skyline - A7Hills); j >= 0 && hills[j][bx] != 0 {
				cl = CFar + hills[j][bx] - 1
			}
			c.Set(x, y, cl)
		}
	}
	bars := make([]int, A7Slots)
	for s, k := range slots {
		r := sc.Rows[k]
		z := AtariZone(r.Slice, r.Frac)
		left, _ := r.Edges()
		lo, _ := A78Row(k)
		lower, upper := A78Strip(k, z.Kerb == 1, z.Dash)
		for n, line := range [][]uint8{upper, lower} {
			y := A7Lines - 2 - 2*s + n
			c.HLine(0, A7W, y, CGrassA+uint8(z.Band))
			for i, ink := range line {
				switch ink {
				case 1:
					c.Set(left-lo.Kerb+i, y, CRoadA)
				case 2:
					c.Set(left-lo.Kerb+i, y, CKerbA)
				case 3:
					c.Set(left-lo.Kerb+i, y, CLine)
				}
			}
			if z.Line { // white bars over the road: where the player's car stands, beside it only
				a, b := max(0, left), min(A7W, left+2*lo.HW)
				if s >= sc.Own && s < sc.Own+(A7OwnH+1)/2 {
					c.HLine(a, min(b, A7OwnX), y, CLine)
					bars[s] += a78Bars(a, min(b, A7OwnX)) * n
					a = max(a, A7OwnX+A7OwnW)
				}
				c.HLine(a, b, y, CLine)
				bars[s] += a78Bars(a, b) * n // (counted on the slot's lower line)
			}
		}
	}
	// the pictures: the player's own car, then the rest, the farthest first
	put := func(p *A7Pic, x, slot int, inks [4]uint8, from int, count []int) {
		for n := 0; 2*n < p.H && slot+n < A7Pics; n++ {
			s := slot + n
			if s < from {
				continue
			}
			if count != nil {
				if count[s] == A7Most {
					continue
				}
				count[s]++
			}
			for l := 0; l < 2; l++ { // the slot's lower line, then its upper
				j := p.H - 1 - 2*n - l
				if j < 0 {
					break
				}
				for i := 0; i < p.W; i++ {
					if ink := p.Pix[j*p.W+i]; ink != 0 {
						c.Set(x+i, A7Lines-1-2*s-l, inks[ink])
					}
				}
			}
		}
	}
	st := sc.St
	put(A78Own(st.Me.Steer), A7OwnX, sc.Own, [4]uint8{0, CBody + uint8(st.Me.Livery), CTyre, CHelmet}, 0, nil)
	count := bars // (a slot's list holds A7Most headers: the line's are among them)
	for _, o := range A78Objects(sc) {
		put(A78Pic(o.Kind, o.WI), o.X, o.Slot, o.Inks, o.Cut, count)
	}
	return top
}

// a78Bars is how many objects paint white from a up to b: runs of twenty
// bytes at the most, and a byte of the odd pixels.
func a78Bars(a, b int) int {
	if b <= a {
		return 0
	}
	n := ((b-a)/4 + 19) / 20
	if (b-a)%4 != 0 {
		n++
	}
	return n
}

// a78Sky is the sky's eight shades, top to horizon, and A78Colours a
// theme in MARIA's colours: the sky's eight, then each class's.
func A78Colours(th *Theme) (sky [8]uint8, class [NClasses]uint8) {
	maria := pal.MariaNTSC[:]
	for n, rgb := range atariSky(th, func(v uint32) uint32 { return v }) {
		sky[n] = uint8(pal.Nearest(maria, rgb))
	}
	for cl, rgb := range th.RGB {
		class[cl] = uint8(pal.Nearest(maria, rgb))
	}
	class[CKerbB], class[CCloud], class[CHelmet] = class[CLine], class[CLine], class[CLine] // (one white)
	return
}

func init() {
	maria := pal.MariaNTSC[:]
	add(&Machine{
		Name: "a78", Title: "Atari 7800", W: 320, H: 192, Aspect: 109.0 / 128, FPS: 60,
		Note: "MARIA, 160A: the picture is 88 zones of two lines, each with a list of its own. A row of road is a ready-made strip, an object put where the kerb should be; " +
			"the zone's second line reads it a page higher, so the road's width is a line's and only its lean a row's. Every row has its own colours, to the horizon. No hills, as the Atari. " +
			"Cars and the things beside the road are objects: the player's car in three colours, the others a livery and black. The road is one grey. " +
			"No gantry: the lamps are in the words, which are 320A.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(A7W, A7Lines)
			sc := Build(A78View, st, A7Lines-1, 0)
			top := A78Field(c, sc)
			sky, class := A78Colours(th)
			var rgb [NClasses]uint32
			for cl, v := range class {
				rgb[cl] = maria[v]
			}
			img := c.Image(&rgb)
			for y := A7Top; y < A7Lines; y++ {
				for x := 0; x < A7W; x++ {
					if c.Pix[y*A7W+x] == CSky0 {
						img.SetRGBA(x, y, rgba(maria[sky[A78SkyStep(y, top)]]))
					}
				}
			}
			hud := NewCanvas(320, 16)
			hudWide(hud, st, Font8, 0, false, 8)
			return over(double(img), hud.Image(tint(Themes["day"], near(maria))))
		},
	})
}
