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

// The Apple II, as its two clients draw it (src/apple2): hi-res on any of
// them with 64K, double hi-res on a IIe or IIc with 128K. The pages here
// are the bytes the clients are held to.
//
// The picture is 140 pixels across on both. Two bytes (of each half, in
// double hi-res) are seven pixels, so everything that stands at a pixel is
// kept at seven phases, and everything is whole bytes: a row of road is
// three ready-made pieces (the left kerb, the dash, the right kerb) with
// plain bytes between them, or, far off, one piece. At a megahertz only the
// bytes that change are written, on a page that is not being shown.
//
// Cars and signs are blocks of bytes too, painted out to their bytes' ends
// with the road's colour or the ground's: nothing is read back from the
// screen.

const (
	A2W     = 140
	A2H     = 192
	A2Top   = 16 // the first line under the words
	A2Road  = 96 // the road's first line
	A2N     = 96 // its rows, a line each
	A2Cols  = 40
	A2Bias  = 58 // the road's middle is kept in a byte: pixels from this far off the left
	A2FarHW = 10 // a row whose road is no wider than this to each side is one piece
	A2KerbN = 3  // bytes of a kerb's piece
	A2DashN = 2
)

// A2View is its road: whole pixels of width; a step across is a pixel on
// the bottom row.
var A2View = road.NewView(A2W, A2N, 64, 1.15, false).Stepped(1).Coarse()

// The inks a pixel may have. In hi-res a byte's coloured dots are all of
// one pair, green and violet or orange and blue.
type A2Ink uint8

// A2Set is what a screen has: which of its colours each thing is.
type A2Set struct {
	Double                     bool
	Ground, Road, KerbA, White A2Ink
	Black, Leaf, Trunk         A2Ink
	Far, Near                  A2Ink // the hills
	Sky                        [A2Road]A2Pair
	Body                       [8]A2Pair // the liveries, a line of one and a line of the other
	Dusk                       bool
	day                        *A2Set // (hi-res's sand: the kerbs and the things are the grass's with the other pair of colours, a bit of each byte)
}

// pair turns a piece of the grass's into the sand's.
func pair(m, a []uint8) ([]uint8, []uint8) {
	for i := range m {
		m[i] ^= 0x80
	}
	return m, a
}

// A2Pair is two inks, for even lines and odd.
type A2Pair [2]A2Ink

// Hi-res's inks: the two dots of a pixel, and 4 for the second pair.
const (
	hgK A2Ink = 0
	hgV A2Ink = 1 // violet
	hgG A2Ink = 2 // green
	hgW A2Ink = 3
	hgB A2Ink = 5 // blue
	hgO A2Ink = 6 // orange
)

// A2SetOf is the set for a theme.
func A2SetOf(theme string, double bool) *A2Set {
	th := ThemeOf(theme)
	s := &A2Set{Double: double, Dusk: theme == "dusk"}
	same := func(i A2Ink) A2Pair { return A2Pair{i, i} }
	if double {
		in := nearInks(th, pal.Apple2[:])
		at := func(cl uint8) A2Ink { return A2Ink(in[cl].A) }
		s.Road, s.KerbA, s.White, s.Black, s.Leaf, s.Trunk = 5, 1, 15, 0, 4, 2
		s.Far, s.Near, s.Ground = at(CFar), at(CFar2), at(CGrassA)
		bands := [4]A2Ink{at(CSky0), at(CSky1), at(CSky2), at(CSky3)}
		switch theme {
		case "desert":
		case "dusk":
			s.Ground, s.Leaf = 6, 4
		default:
			s.Ground, s.Far, s.Near = 6, 8, 4
			bands = [4]A2Ink{12, 12, 13, 13}
		}
		if theme == "desert" && (s.Ground == s.Road || s.Ground == 10) {
			s.Ground = 3
		}
		for y := range s.Sky {
			s.Sky[y] = same(bands[max(0, y-A2Top)*4/(A2Road-A2Top)])
		}
		s.Body = [8]A2Pair{same(1), same(8), same(7), same(4), same(3), same(15), same(9), same(14)}
		return s
	}
	s.Ground, s.Road, s.KerbA, s.White, s.Black, s.Leaf, s.Trunk = hgG, hgK, hgV, hgW, hgK, hgK, hgW
	s.Far, s.Near = hgW, hgW
	if theme == "desert" {
		s.Ground, s.KerbA = hgO, hgB
		s.day = A2SetOf("day", false)
	}
	for y := range s.Sky {
		switch b := (y - A2Top) * 4 / (A2Road - A2Top); {
		case !s.Dusk:
			s.Sky[y] = same(hgB)
		case b < 2:
			s.Sky[y] = A2Pair{hgB, hgK}
		case b == 2:
			s.Sky[y] = same(hgB)
		default:
			s.Sky[y] = same(hgO)
		}
	}
	if s.Dusk {
		s.Far, s.Near = hgK, hgK
	}
	s.Body = [8]A2Pair{same(hgO), same(hgB), {hgW, hgO}, same(hgG), {hgO, hgK}, same(hgW), same(hgV), {hgB, hgW}}
	return s
}

// A2Bytes is pixels as bytes: the first pixel is at a phase (0 to 6) of a
// pair of columns; the bytes are those from the one it begins in, n of
// them, and what the pixels do not cover is the ink before or after.
func (s *A2Set) A2Bytes(pix []A2Ink, phase, n int, before, after A2Ink) (main, aux []uint8) {
	at := func(p int) A2Ink { // pixel p of the pair
		switch {
		case p < phase:
			return before
		case p < phase+len(pix):
			return pix[p-phase]
		}
		return after
	}
	first := A2Col(phase)
	main = make([]uint8, n)
	if s.Double {
		aux = make([]uint8, n)
	}
	for b := 0; b < n; b++ {
		c := first + b
		if s.Double {
			for half := 0; half < 2; half++ {
				var v uint8
				for d := 0; d < 7; d++ {
					dot := c*14 + half*7 + d
					v |= uint8(at(dot/4)) >> (3 - dot%4) & 1 << d
				}
				if half == 0 {
					aux[b] = v
				} else {
					main[b] = v
				}
			}
			continue
		}
		var v uint8
		var pair [2]int
		for d := 0; d < 7; d++ {
			dot := c*7 + d
			i := at(dot / 2)
			v |= uint8(i) >> (dot % 2) & 1 << d
			if i&3 == 1 || i&3 == 2 {
				pair[i>>2]++
			}
		}
		if pair[1] > pair[0] {
			v |= 0x80
		}
		main[b] = v
	}
	return
}

// A2Col is the column a pixel begins in; A2Phase where in a pair it is.
func A2Col(x int) int { return floorDiv(x, 7)*2 + A2Phase(x)*2/7 }

// A2Phase is x's place in its pair of columns.
func A2Phase(x int) int { return x - floorDiv(x, 7)*7 }

func floorDiv(a, b int) int {
	if a < 0 {
		return -((-a + b - 1) / b)
	}
	return a / b
}

// A2Solid is a column of one ink.
func (s *A2Set) A2Solid(i A2Ink, col int) (main, aux uint8) {
	m, a := s.A2Bytes(nil, 0, 2, i, i)
	if s.Double {
		return m[col&1], a[col&1]
	}
	return m[col&1], 0
}

// A2Cut is row k of the road.
func A2Cut(k int) A7Cut {
	c := a7Cut(int(A2View.HW[k] >> 8))
	if c.HW >= 3 {
		c.Kerb = max(1, c.Kerb)
	}
	return c
}

// A2Mid is the middle of a row as a client keeps it: 0 to 255.
func A2Mid(r *road.Row) int {
	return max(0, min(255, int((r.X+128)>>8)+A2Bias))
}

// The bits of a row's style.
const (
	A2White = 1 // the kerbs are white
	A2Dash  = 2
	A2Line  = 4 // the line across the road
)

// A2Style is a place on the lap's.
func A2Style(slice int, frac uint8) int {
	z := AtariZone(slice, frac)
	if z.Line {
		return A2White | A2Dash | A2Line
	}
	n := z.Kerb
	if z.Dash {
		n |= A2Dash
	}
	return n
}

// A2Piece is a ready-made piece of a row at a phase: its bytes.
func (s *A2Set) kerbInk(style int) A2Ink {
	if style&A2White != 0 {
		return s.White
	}
	return s.KerbA
}

func run(i A2Ink, n int) []A2Ink {
	out := make([]A2Ink, n)
	for k := range out {
		out[k] = i
	}
	return out
}

// A2Kerb is a kerb w wide: side 0 the left.
func (s *A2Set) A2Kerb(side, w, style, phase int) (main, aux []uint8) {
	if s.day != nil {
		return pair(s.day.A2Kerb(side, w, style, phase))
	}
	a, b := s.Ground, s.Road
	if side == 1 {
		a, b = b, a
	}
	return s.A2Bytes(run(s.kerbInk(style), w), phase, A2KerbN, a, b)
}

// A2DashBytes is the dash w wide.
func (s *A2Set) A2DashBytes(w, phase int) (main, aux []uint8) {
	if s.day != nil {
		return pair(s.day.A2DashBytes(w, phase))
	}
	return s.A2Bytes(run(s.White, w), phase, A2DashN, s.Road, s.Road)
}

// A2StripN is how many bytes a far row's one piece is.
func A2StripN(c A7Cut) int { return (2*(2*c.HW+2*c.Kerb) + 6 + 6) / 7 }

// A2Strip is a far row's piece.
func (s *A2Set) A2Strip(c A7Cut, style, phase int) (main, aux []uint8) {
	if s.day != nil {
		return pair(s.day.A2Strip(c, style, phase))
	}
	pix := run(s.kerbInk(style), c.Kerb)
	mid := run(s.Road, 2*c.HW)
	if style&A2Dash != 0 {
		for i := 0; i < c.Dash; i++ {
			mid[c.HW-c.Dash/2+i] = s.White
		}
	}
	pix = append(append(pix, mid...), run(s.kerbInk(style), c.Kerb)...)
	return s.A2Bytes(pix, phase, A2StripN(c), s.Ground, s.Ground)
}

// A2Page is a page of the screen: double hi-res has a half in auxiliary
// memory.
type A2Page struct {
	Main, Aux [A2H][A2Cols]uint8
}

func (p *A2Page) put(y, col int, main, aux []uint8) {
	for n := range main {
		if c := col + n; c >= 0 && c < A2Cols {
			p.Main[y][c] = main[n]
			if aux != nil {
				p.Aux[y][c] = aux[n]
			}
		}
	}
}

func (p *A2Page) fill(s *A2Set, y, from, to int, i A2Ink) {
	for c := max(0, from); c < min(A2Cols, to); c++ {
		p.Main[y][c], p.Aux[y][c] = s.A2Solid(i, c)
	}
}

// Row draws row k of the road, its middle at mid (A2Mid's).
func (p *A2Page) Row(s *A2Set, k, mid, style int) {
	y, c, x := A2H-1-k, A2Cut(k), mid-A2Bias
	p.fill(s, y, 0, A2Cols, s.Ground)
	l := x - c.HW - c.Kerb
	if c.HW <= A2FarHW {
		m, a := s.A2Strip(c, style, A2Phase(l))
		p.put(y, A2Col(l), m, a)
		return
	}
	r, d, tar := x+c.HW, x-c.Dash/2, s.Road
	if style&A2Line != 0 {
		tar = s.White
	}
	p.fill(s, y, A2Col(l)+A2KerbN, A2Col(r), tar)
	m, a := s.A2Kerb(0, c.Kerb, style, A2Phase(l))
	p.put(y, A2Col(l), m, a)
	m, a = s.A2Kerb(1, c.Kerb, style, A2Phase(r))
	p.put(y, A2Col(r), m, a)
	if style&A2Dash != 0 {
		m, a = s.A2DashBytes(c.Dash, A2Phase(d))
		p.put(y, A2Col(d), m, a)
	}
}

// ---- over the road ----------------------------------------------------------

const (
	A2Hills  = 14  // lines of hills over the road
	A2Round  = 128 // columns the backdrop comes round after
	A2CloudY = 30
	A2CloudH = 12
	A2CloudN = 10 // columns of a cloud, the sky at each end of it among them
	A2SunCol = 27
	A2SunY   = 58
	A2SunH   = 18
	A2SunN   = 5
)

// A2Hill is how high a range is at a column of the backdrop: 0 the farther.
// (Hi-res has one.)
func A2Hill(layer, col int) int {
	h := GsHill(layer, (col&(A2Round-1))*4)
	return min(A2Hills, (h*A2Hills+GsHills/2)/GsHills)
}

// A2Clouds are the columns of the clouds.
var A2Clouds = [3]int{6, 52, 90}

// A2Shift is how many columns the hills have moved, and the clouds.
func A2Shift(head int) (hills, clouds int) { return head >> 8 & 127, head >> 9 & 127 }

// A2CloudBytes is line j of a cloud that begins on an even column or odd:
// the dots that are white over the sky's.
func (s *A2Set) A2CloudBytes(j, odd int) (main, aux []uint8) {
	pix := run(s.Black, A2CloudN*7/2+4)
	for x := range pix {
		in := func(ox, oy, rx, ry float64) bool {
			p, q := (float64(x)-17-ox*13)/(rx*13), (float64(j)-6.5-oy*5)/(ry*5)
			return p*p+q*q <= 1
		}
		if in(0, 0.3, 1, 0.75) || in(-0.3, -0.3, 0.5, 0.9) || in(0.33, -0.3, 0.42, 0.7) {
			pix[x] = s.White
		}
	}
	return s.A2Bytes(pix, odd*4, A2CloudN, s.Black, s.Black)
}

// A2SunBytes is line j of the sun at dusk, the same way.
func (s *A2Set) A2SunBytes(j int) (main, aux []uint8) {
	pix := run(s.Black, A2SunN*7/2+4)
	for x := range pix {
		dx, dy := (float64(x)-6.5)*64/35, float64(j)-8.5
		if dx*dx+dy*dy <= 80 {
			pix[x] = s.White
		}
	}
	return s.A2Bytes(pix, 4, A2SunN, s.Black, s.Black)
}

// over lays white dots over what is there.
func (p *A2Page) over(y, col int, main, aux []uint8) {
	for n := range main {
		if c := col + n; c >= 0 && c < A2Cols {
			p.Main[y][c] |= main[n]
			if aux != nil {
				p.Aux[y][c] |= aux[n]
			}
		}
	}
}

// Sky draws what is over the road.
func (p *A2Page) Sky(s *A2Set, head int) {
	hills, clouds := A2Shift(head)
	for y := A2Top; y < A2Road; y++ {
		p.fill(s, y, 0, A2Cols, s.Sky[y][y&1])
		if s.Dusk {
			if j := y - A2SunY; j >= 0 && j < A2SunH {
				m, a := s.A2SunBytes(j)
				p.over(y, A2SunCol, m, a)
			}
		} else if j := y - A2CloudY; j >= 0 && j < A2CloudH {
			for _, c := range A2Clouds {
				col := (c-clouds)&127 - 16 // (-16 to 111)
				m, a := s.A2CloudBytes(j, col&1)
				p.over(y, col, m, a)
			}
		}
		up := A2Road - y
		for c := 0; c < A2Cols; c++ {
			if s.Double && up <= A2Hill(1, c+hills) {
				p.fill(s, y, c, c+1, s.Near)
			} else if up <= A2Hill(0, c+hills) {
				p.fill(s, y, c, c+1, s.Far)
			}
		}
	}
}

// ---- the pictures -----------------------------------------------------------

// The kinds of picture.
const (
	A2Car = iota
	A2Tree
	A2Post
	A2Sign
	A2Arrow
	A2ArrowL
	A2Kinds
)

const (
	A2OwnW   = 28
	A2OwnX   = (A2W - A2OwnW) / 2
	A2Cars   = 4  // the nearest so many are shown
	A2Things = 84 // things beside the road are drawn out to this row
	A2Look   = 7  // ...and only the first so many from the eye's slice on are looked at
	A2Snap   = 9  // a car this wide or wider, and every thing, is at one of two phases
	a2Asp    = 64.0 / 35
)

// A2Widths are the widths a picture is kept at.
var A2Widths = []int{2, 3, 4, 5, 6, 7, 9, 11, 14, 17, 21}

// A2OwnRow is the row the player's car stands on.
var A2OwnRow = sort.Search(A2N, func(k int) bool { return int(A2View.Z[k]) >= road.OwnUnits })

// A2Pic is a picture: for each phase it is kept at, its lines (the foot's
// first) of N bytes: what is on the screen is Main | Body & the livery.
type A2Pic struct {
	W, H, N int
	Phases  []int
	Main    [][]uint8 // by phase
	Aux     [][]uint8
	BMain   [][]uint8 // (a car's)
	BAux    [][]uint8
}

// a2Snapped is where a picture snapped to two phases is, for its true
// place.
func a2Snapped(x int) int {
	p := A2Phase(x + 1)
	x = x + 1 - p
	if p >= 3 {
		x += 4
	}
	return x
}

func a2Drawing(kind int) (d *Drawing, own float64, most int) {
	const perM = A2OwnW / 2.5 / 1.25
	switch kind {
	case A2Car:
		return CarArt(0, 0, 0, false), A2OwnW, 21
	case A2Tree:
		t := TreeArt()
		d = &Drawing{half: t.half, tall: gsTreeTall}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*gsTreeTall/t.tall, s.y1*gsTreeTall/t.tall
			d.shapes = append(d.shapes, s)
		}
		most = 17
	case A2Post:
		d, most = PostArt(), 4
	case A2Sign:
		d, most = SignArt(CBoardW), 14
	default:
		d, most = ArrowArt(), 14
	}
	return d, 2 * d.half * perM, most
}

// a2Ink is a class's ink in a picture; body is whether it is the livery's.
func (s *A2Set) a2Ink(cl uint8, x, y int) (i A2Ink, body bool) {
	white := s.White
	switch cl {
	case CTyre:
		if !s.Double && y&1 == 0 { // (black on a black road: every other line is white)
			return white, false
		}
		return s.Black, false
	case CDark, CText, CShadow:
		return s.Black, false
	case CLeaf:
		if !s.Double && y&1 == 0 {
			return s.Ground, false
		}
		return s.Leaf, false
	case CLeaf2:
		return s.Black, false
	case CTrunk:
		return s.Trunk, false
	case CKerbA, CBoardB:
		return s.KerbA, false
	case CLight:
		if s.Double {
			return 3, false
		}
		return s.Black, false
	case CPost:
		if s.Double {
			return s.Black, false
		}
		return white, false
	}
	if cl >= CBody {
		return s.Black, true
	}
	return white, false
}

// a2Picture is a drawing's lines at the phases given, padded with pad.
func (s *A2Set) a2Picture(sp *Sprite, phases []int, pad A2Ink, car bool) *A2Pic {
	p := &A2Pic{W: sp.W, H: sp.H, Phases: phases}
	for _, ph := range phases {
		first, last := A2Col(ph), (2*(ph+sp.W)-1)/7
		p.N = max(p.N, last-first+1)
	}
	for _, ph := range phases {
		var m, a, bm, ba []uint8
		for y := sp.H - 1; y >= 0; y-- {
			pix, body := make([]A2Ink, sp.W), make([]A2Ink, sp.W)
			for x := range pix {
				cl := sp.Pix[y*sp.W+x]
				if cl == CNone {
					pix[x] = pad
					continue
				}
				i, b := s.a2Ink(cl, x, sp.H-1-y)
				pix[x] = i
				if b {
					pix[x] = 0
					body[x] = 15
				}
			}
			d, x := s.A2Bytes(pix, ph, p.N, pad, pad)
			m, a = append(m, d...), append(a, x...)
			if car {
				if !s.Double {
					for n := range body {
						body[n] &= 3
					}
				}
				d, x = s.A2Bytes(body, ph, p.N, 0, 0)
				if !s.Double { // (the pair is the livery's wherever it has a dot)
					for n := range d {
						if d[n] != 0 {
							d[n] |= 0x80
						}
					}
				}
				bm, ba = append(bm, d...), append(ba, x...)
			}
		}
		p.Main, p.Aux, p.BMain, p.BAux = append(p.Main, m), append(p.Aux, a), append(p.BMain, bm), append(p.BAux, ba)
	}
	return p
}

var all7, two = []int{0, 1, 2, 3, 4, 5, 6}, []int{0, 4}

// A2PicOf is a kind's picture at width A2Widths[wi] (nil: it is never so
// wide).
func (s *A2Set) A2PicOf(kind, wi int) *A2Pic {
	if s.day != nil && kind != A2Car {
		p := s.day.A2PicOf(kind, wi)
		for n := 0; p != nil && n < len(p.Main); n++ {
			pair(p.Main[n], nil)
		}
		return p
	}
	d, _, most := a2Drawing(kind)
	w := A2Widths[wi]
	if w > most {
		return nil
	}
	h := max(1, int(math.Round(d.tall*float64(w)/(2*d.half)*a2Asp)))
	sp := d.Raster(float64(w)/(2*d.half), float64(h)/d.tall)
	phases, pad := two, s.Ground
	if kind == A2Car {
		pad = s.Road
		if w < A2Snap {
			phases = all7
		}
	}
	if kind == A2ArrowL {
		sp = sp.Flip()
	}
	return s.a2Picture(sp, phases, pad, kind == A2Car)
}

// A2Own is the player's own car: straight (0), steered right (1) or left
// (-1), its tyres in one of two turns.
func (s *A2Set) A2Own(steer, turn int) *A2Pic {
	art := CarArt(0, steer, turn, false)
	h := int(math.Round(art.tall * A2OwnW / (2 * art.half) * a2Asp))
	return s.a2Picture(art.Raster(A2OwnW/(2*art.half), float64(h)/art.tall), []int{A2Phase(A2OwnX)}, s.Road, true)
}

// A2Width is which of A2Widths a kind is on row r (-1: too small to draw).
func A2Width(kind, r int) int {
	_, own, most := a2Drawing(kind)
	want := own * float64(A2Cut(r).HW) / float64(A2Cut(A2OwnRow).HW)
	if want < 1.5 {
		return -1
	}
	best := -1
	for n, w := range A2Widths {
		if w <= most && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(A2Widths[best])-want)) {
			best = n
		}
	}
	return best
}

// A2Obj is a picture on the road: the pixel it begins at, and the row its
// foot is on.
type A2Obj struct {
	Kind, WI, X, Row int
	Livery           int
}

// A2Objs is what stands on the road, the farthest first (of two on a row,
// the things first, then the cars in their order).
func A2Objs(sc *Scene) []A2Obj {
	t, v, st := sc.St.Track, sc.V, sc.St
	var out []A2Obj
	place := func(slice int, frac uint8, lat, kind, livery, most int) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[most]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		wi := A2Width(kind, r)
		if wi < 0 {
			return
		}
		w := A2Widths[wi]
		x := A2Mid(&sc.Rows[r]) - A2Bias + (lat*A2Cut(r).HW)>>6 - w/2
		if x <= -w || x >= A2W {
			return
		}
		if kind != A2Car || w >= A2Snap {
			x = a2Snapped(x)
		}
		n := len(out)
		for n > 0 && out[n-1].Row < r {
			n--
		}
		out = append(out, A2Obj{})
		copy(out[n+1:], out[n:])
		out[n] = A2Obj{kind, wi, x, r, livery}
	}
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	for n := 0; n < min(len(t.Things), A2Look); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		dz := ((th.Slice-sc.Eye.Slice)%t.Slices+t.Slices)%t.Slices*256 - int(sc.Eye.Frac)
		if dz > int(v.Z[A2Things]) {
			break
		}
		if dz < 0 {
			continue
		}
		kind := -1
		switch th.Kind {
		case track.KSign:
			kind = A2Sign
		case track.KTree:
			kind = A2Tree
		case track.KPost:
			kind = A2Post
		case track.KArrow:
			kind = A2Arrow
			if th.Flip {
				kind = A2ArrowL
			}
		}
		if kind >= 0 {
			place(th.Slice, 0, int(th.Side)*track.ThingLat(th.Kind), kind, 0, A2Things)
		}
	}
	for n, c := range st.Cars {
		if n < A2Cars {
			place(c.Slice, c.Frac, c.Lat, A2Car, c.Livery&7, v.N-1)
		}
	}
	return out
}

// Put draws a picture, its first pixel at x, its foot on line y.
func (p *A2Page) Put(s *A2Set, pic *A2Pic, x, y, livery int) {
	n := 0
	for n < len(pic.Phases)-1 && pic.Phases[n] != A2Phase(x) {
		n++
	}
	col := A2Col(x)
	for j := 0; j < pic.H && y-j >= A2Top; j++ {
		for b := 0; b < pic.N; b++ {
			i := j*pic.N + b
			c := col + b
			if c < 0 || c >= A2Cols {
				continue
			}
			m, a := pic.Main[n][i], uint8(0)
			if s.Double {
				a = pic.Aux[n][i]
			}
			if len(pic.BMain[n]) > 0 {
				lm, la := s.A2Solid(s.Body[livery][(y-j)&1], c)
				m |= pic.BMain[n][i] & lm
				if s.Double {
					a |= pic.BAux[n][i] & la
				}
			}
			p.Main[y-j][c], p.Aux[y-j][c] = m, a
		}
	}
}

// A2Picture is the page for a scene, without the words.
func A2Picture(sc *Scene, double bool) *A2Page {
	p, s := new(A2Page), A2SetOf(sc.St.Track.Theme, double)
	p.Sky(s, sc.Head)
	for k := 0; k < A2N; k++ {
		r := &sc.Rows[k]
		p.Row(s, k, A2Mid(r), A2Style(r.Slice, r.Frac))
	}
	for _, o := range A2Objs(sc) {
		p.Put(s, s.A2PicOf(o.Kind, o.WI), o.X, A2H-1-o.Row, o.Livery)
	}
	turn := 0
	if sc.St.Speed > 0 {
		turn = sc.St.Tick / 2 & 1
	}
	p.Put(s, s.A2Own(sc.St.Me.Steer, turn), A2OwnX, A2H-1-A2OwnRow, sc.St.Me.Livery&7)
	return p
}

// ---- the words ----------------------------------------------------------------

// The glyphs of the two rows of words that are no letters.
const (
	A2GLamp  = 64 // a lamp: dark, red, green
	A2GRevs  = 67 // the revs, two lights a cell: none, one, both; then red, one and both
	A2Glyphs = 72
)

// A2Glyph is line j of a glyph on a column: double hi-res has each dot
// twice.
func (s *A2Set) A2Glyph(g, j, col int) (main, aux uint8) {
	if g < 64 {
		var v uint8
		row := Font7.Glyph(uint8(g+32), j)
		for i := 0; i < 7; i++ {
			v |= uint8(row>>(7-i)&1) << i
		}
		if !s.Double {
			return v, 0
		}
		var w uint16
		for i := 0; i < 7; i++ {
			w |= uint16(v>>i&1) * 3 << (2 * i)
		}
		return uint8(w >> 7), uint8(w & 127)
	}
	if j == 7 {
		return 0, 0
	}
	red, green := hgO, hgG
	if s.Double {
		red, green = 3, 6
	}
	mask, ink := uint16(0), s.White
	switch g {
	case A2GLamp: // a dark lamp: its outline
		mask = 0x0FFC
		if j > 0 && j < 6 {
			mask = 0x0C0C
		}
	case A2GLamp + 1:
		mask, ink = 0x0FFC, red
	case A2GLamp + 2:
		mask, ink = 0x0FFC, green
	case A2GRevs, A2GRevs + 1, A2GRevs + 2, A2GRevs + 3, A2GRevs + 4:
		n := g - A2GRevs
		if n > 2 {
			n, ink = n-2, red
		}
		if j > 0 && j < 6 {
			mask = [3]uint16{0, 0x003C, 0x1E3C}[n]
		} else if j == 6 {
			mask = 0x1E3C
			ink = s.White
		}
	}
	m, a := s.A2Solid(ink, col)
	if s.Double {
		return m & uint8(mask>>7), a & uint8(mask&127)
	}
	var v uint8
	for i := 0; i < 7; i++ {
		v |= uint8(mask>>(2*i)&1) << i
	}
	return m & (v | 0x80), 0
}

// Words writes the two rows of forty cells.
func (p *A2Page) Words(s *A2Set, st *State) {
	var cells [2][A2Cols]int
	put := func(row, col int, text string) {
		for n := 0; n < len(text); n++ {
			cells[row][col+n] = int(text[n]) - 32
		}
	}
	lap := fmt.Sprintf("LAP %d/%d", st.Lap, st.Laps)
	if st.Qualify {
		lap = "QUALIFYING"
	}
	put(0, 1, lap)
	put(0, 14, "TIME "+Clock(st.Time, false))
	place := fmt.Sprintf("%s/%d", Ordinal(st.Place), st.Of)
	put(0, 39-len(place), place)
	put(1, 1, fmt.Sprintf("%3d KM/H", st.Speed))
	put(1, 33, fmt.Sprintf("GEAR %d", st.Gear))
	if st.Lit > 0 {
		for n := 0; n < 5; n++ {
			cells[1][17+n] = A2GLamp
			if st.Lit == 6 {
				cells[1][17+n] = A2GLamp + 2
			} else if n < st.Lit {
				cells[1][17+n] = A2GLamp + 1
			}
		}
	} else {
		lights := 0
		for lights < 12 && lights*100 < st.Revs*12 {
			lights++
		}
		for n := 0; n < 6; n++ {
			g := max(0, min(2, lights-2*n))
			if n == 5 && g > 0 {
				g += 2
			}
			cells[1][17+n] = A2GRevs + g
		}
	}
	for row := range cells {
		for c, g := range cells[row] {
			for j := 0; j < 8; j++ {
				p.Main[row*8+j][c], p.Aux[row*8+j][c] = s.A2Glyph(g, j, c)
			}
		}
	}
}

// Image is the page as a monitor shows it.
func (p *A2Page) Image(double bool) *image.RGBA {
	if double {
		idx := make([]uint8, 560*A2H)
		for y := 0; y < A2H; y++ {
			bit := func(d int) uint8 {
				if d < 0 || d >= 560 {
					return 0
				}
				c := d / 14
				if d%14 < 7 {
					return p.Aux[y][c] >> (d % 7) & 1
				}
				return p.Main[y][c] >> (d % 7) & 1
			}
			for d := 0; d < 560; d++ {
				q := d / 4 * 4
				if y < A2Top { // (the letters: a television shows their dots)
					if bit(d) == 1 {
						idx[y*560+d] = 15
					}
					continue
				}
				idx[y*560+d] = bit(q)<<3 | bit(q+1)<<2 | bit(q+2)<<1 | bit(q+3)
			}
		}
		return picture(idx, 560, A2H, pal.Apple2[:], 1, 1)
	}
	set := []uint32{0x000000, 0xFFFFFF, pal.Apple2[9], pal.Apple2[6], pal.Apple2[12], pal.Apple2[3]}
	idx := make([]uint8, 280*A2H)
	for y := 0; y < A2H; y++ {
		bit := func(x int) uint8 {
			if x < 0 || x > 279 {
				return 0
			}
			return p.Main[y][x/7] >> (x % 7) & 1
		}
		for x := 0; x < 280; x++ {
			hi := p.Main[y][x/7] >> 7
			on, side := bit(x), bit(x-1)|bit(x+1)
			switch {
			case on == 1 && side == 1:
				idx[y*280+x] = 1
			case on == 1 || bit(x-1) == 1 && bit(x+1) == 1:
				odd := uint8(x) & 1
				if on == 0 {
					odd ^= 1
				}
				idx[y*280+x] = 2 + odd + 2*hi
			}
		}
	}
	return picture(idx, 280, A2H, set, 1, 1)
}

func init() {
	for _, double := range []bool{true, false} {
		m := &Machine{
			Name: "a2hgr", Title: "Apple II, II+ and up: hi-res", W: 280, H: A2H, Aspect: 32.0 / 35, FPS: 12,
			Note: "Hi-res: black, white, green and violet, or orange and blue, a pair to each byte of seven dots. The road is black, the ground green, the kerbs violet and white. " +
				"Everything is whole bytes, ready-made at seven phases, and only what changed is written, on the page that is not shown.",
		}
		if double {
			m.Name, m.Title, m.W, m.Aspect, m.FPS = "a2dhgr", "Apple IIe and IIc: double hi-res", 560, 32.0/70, 10
			m.Note = "140 by 192 in sixteen colours, a half of each page in auxiliary memory. The ground is one green: the kerbs' stripes and the dashes have the speed. " +
				"Everything is whole bytes, ready-made at seven phases, and only what changed is written, on the page that is not shown."
		}
		m.Draw = func(st *State) *image.RGBA {
			p := A2Picture(Build(A2View, st, A2H-1, 0), double)
			p.Words(A2SetOf(st.Track.Theme, double), st)
			return p.Image(double)
		}
		add(m)
	}
}
