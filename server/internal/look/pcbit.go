package look

import (
	"image"
	"math"

	"fujif1/internal/pal"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The IBM PC's CGA client and the PCjr's and the Tandy 1000's
// (src/msdos/bit): mode 4, four colours, 320 across, and mode 8, sixteen,
// 160 across. Both are 80 bytes a line in two banks of 8K, so the one
// program draws both; a byte is four pixels of the one and two of the other.
// This is its picture as it makes it, in whole numbers, pixel for pixel.
//
// An ink is a pattern of a byte, one on the even lines and one on the odd:
// that makes the dots that stand for the colours the CGA has not.
const (
	BitH      = 200
	BitN      = 100 // rows of road
	BitTop    = BitN + BitN/4
	BitClip   = 20  // no picture stands over this line: the words are there
	BitThings = 92  // the farthest row a thing is shown on
	BitBack   = 128 // the backdrop comes round after so many bytes
	BitHills  = 30
	BitHillY  = BitH - BitN // the line under the hills' lowest
	BitCloudY = 22          // the clouds' first line
	BitCloudN = 24
	BitSunY   = 57 // (over the hills: it stands still, and they move)
	BitSunR   = 11
)

// The inks: 0 is clear in a picture.
const (
	BitLamp  = 1 // to 5: the gantry's lamps, looked up when it is drawn
	BitInkB  = 6 // a car's two, the same
	BitInkW  = 7
	BitFirst = 8 // from here on an ink is a colour, to 15 a picture's
	BitG0    = 16 + iota - 4
	BitG1
	BitK0
	BitK1
	BitR0
	BitR1
	BitLine
	BitCloud
	BitFar
	BitFar2
	BitSun
	BitSky // four of them, 25 lines each
	_
	_
	_
	BitInks
)

// Bit is one of the two machines.
type Bit struct {
	Name   string
	W, PPB int // pixels across, and in a byte
	OwnW   int // the player's car
	Tall   float64
	Layers int // ranges of hills
	V      *road.View
	Widths []int
	Set    []uint32
	ink    map[uint8]uint8      // a class's ink in a picture
	crowd  [8]uint8             // ...and a livery's, in the stand
	pat    [16]Ink              // 8 to 15: the picture's inks' colours
	road   [BitInks - BitG0]Ink // and the rest's
	themes map[string]map[int]Ink
	Livery [8][2]Ink
	Red    Ink // the lamps'
	Green  Ink
	Dark   Ink
	Text   [4]uint8 // the words': the sky, the ink, the clock's, the dim
	pics   [VgaKinds][]*VgaPic
}

func bitView(w int, half float64) *road.View {
	v := road.NewView(w, BitN, half, 1.15, true).Stepped(1)
	round := func(x, to int32) int32 {
		if x < 0 {
			return -((-x + to/2) / to * to)
		}
		return (x + to/2) / to * to
	}
	for i := range v.DDX {
		v.DDX[i], v.DDY[i] = round(v.DDX[i], 32), round(v.DDY[i], 4)
	}
	v.LatD = round(v.LatD, 32)
	return v
}

func bitWidths(most int) (out []int) {
	for w := 1.0; int(w) <= most; w = math.Max(w+1, w*1.2) {
		out = append(out, int(w))
	}
	return
}

// BitCga is the CGA's: bright green, red and yellow on blue.
var BitCga = &Bit{
	Name: "cga", W: 320, PPB: 4, OwnW: 75, Tall: 5.0 / 6, Layers: 1, V: bitView(320, 144), Widths: bitWidths(250),
	Set: []uint32{pal.CGA[1], pal.CGA[10], pal.CGA[12], pal.CGA[14]},
	ink: map[uint8]uint8{CTyre: 8, CDark: 14, CShadow: 8, CText: 8, CLeaf2: 8, CHelmet: 9, CPost: 9, CBoardY: 9, CBoardW: 9, CKerbB: 9,
		CLight: 10, CKerbA: 10, CLeaf: 11, CTrunk: 12, CBoardB: 13},
	crowd: [8]uint8{10, 8, 9, 11, 15, 13, 12, 14},
	pat:   [16]Ink{8: ink(0), 9: ink(3), 10: ink(2), 11: ink(1), 12: mix(2, 0), 13: mix(1, 3), 14: mix(0, 3), 15: mix(2, 3)},
	road: [BitInks - BitG0]Ink{ink(1), mix(1, 3), ink(2), ink(3), mix(0, 3), mix(0, 3), ink(3), mix(3, 0), mix(1, 0), mix(1, 0), ink(3),
		ink(0), ink(0), ink(0), ink(0)},
	themes: map[string]map[int]Ink{
		"desert": {BitG0: ink(3), BitG1: mix(3, 2), BitFar: mix(2, 0), BitFar2: mix(2, 0), BitK1: ink(1), BitLine: ink(1)},
		"dusk":   {BitG1: mix(1, 0), BitFar: mix(2, 0), BitFar2: mix(2, 0), BitCloud: mix(2, 0)}},
	Livery: [8][2]Ink{{ink(2), ink(3)}, {ink(0), ink(3)}, {ink(3), ink(2)}, {ink(1), ink(3)}, {mix(2, 3), ink(3)}, {mix(3, 1), ink(3)},
		{mix(2, 0), ink(3)}, {mix(1, 0), ink(3)}},
	Red: ink(2), Green: ink(1), Dark: ink(0), Text: [4]uint8{0, 3, 3, 1},
}

// BitJr is the PCjr's and the Tandy 1000's.
var BitJr = &Bit{
	Name: "jr", W: 160, PPB: 2, OwnW: 38, Tall: 5.0 / 3, Layers: 2, V: bitView(160, 72), Widths: bitWidths(125),
	Set: pal.CGA[:],
	ink: map[uint8]uint8{CTyre: 8, CText: 8, CLeaf2: 8, CDark: 9, CShadow: 9, CPost: 9, CHelmet: 10, CBoardW: 10, CKerbB: 10,
		CLight: 11, CKerbA: 11, CLeaf: 12, CTrunk: 13, CBoardY: 14, CBoardB: 15},
	crowd: [8]uint8{11, 15, 14, 12, 13, 10, 9, 15},
	pat:   [16]Ink{8: ink(0), 9: ink(8), 10: ink(15), 11: ink(12), 12: ink(10), 13: ink(6), 14: ink(14), 15: ink(9)},
	road: [BitInks - BitG0]Ink{ink(10), ink(2), ink(12), ink(15), ink(7), ink(7), ink(15), ink(15), ink(3), ink(2), ink(14),
		ink(9), ink(9), ink(11), ink(11)},
	themes: map[string]map[int]Ink{
		"desert": {BitG0: ink(14), BitG1: ink(6), BitFar: ink(6), BitFar2: ink(4)},
		"dusk": {BitSky: ink(1), BitSky + 1: ink(1), BitSky + 2: ink(5), BitSky + 3: ink(12), BitFar: ink(5), BitFar2: ink(1),
			BitG0: ink(2), BitG1: ink(2), BitCloud: ink(13)}},
	Livery: [8][2]Ink{{ink(12), ink(15)}, {ink(9), ink(15)}, {ink(14), ink(12)}, {ink(10), ink(15)}, {ink(6), ink(15)}, {ink(15), ink(12)},
		{ink(13), ink(15)}, {ink(11), ink(15)}},
	Red: ink(12), Green: ink(10), Dark: ink(0), Text: [4]uint8{9, 15, 14, 8},
}

// Inks is every ink on a circuit of a theme (those that are looked up are
// not in it).
func (b *Bit) Inks(theme string) (out [BitInks]Ink) {
	copy(out[:], b.pat[:])
	copy(out[BitG0:], b.road[:])
	for n, k := range b.themes[theme] {
		out[n] = k
	}
	return
}

// Pattern is an ink's byte on the even lines (0) or the odd (1).
func (b *Bit) Pattern(k Ink, odd int) (out uint8) {
	for x := 0; x < b.PPB; x++ {
		out = out<<(8/b.PPB) | k.at(x, odd)
	}
	return
}

func (k Ink) at(x, y int) uint8 {
	if k.Mix && (x+y)&1 != 0 {
		return k.B
	}
	return k.A
}

// Cut is the widths of row k: no edge lines.
func (b *Bit) Cut(k int) VgaCut {
	hw := int(b.V.HW[k] >> 8)
	c := VgaCut{HW: hw, Kerb: (hw*28 + 128) >> 8, Dash: (hw*9 + 128) >> 8}
	if c.Dash == 0 && hw >= 24/b.PPB {
		c.Dash = 1
	}
	return c
}

// Hill is how many lines high a range of hills is at pixel x.
func (b *Bit) Hill(layer, x int) int { return VgaHill(layer, x*4/b.PPB) }

// CloudAt is where cloud n is on a line of theirs, from x0 up to x1.
func (b *Bit) CloudAt(n, line int) (x0, x1 int) {
	c := VgaClouds[n]
	cy, w, tall := float64(c[1])*BitCloudN/VgaCloudN, float64(c[2])*float64(b.PPB)/4, 13.0*BitCloudN/VgaCloudN
	cx := float64(c[0]*b.PPB) / 4
	for x := 0; x < BitBack*b.PPB; x++ {
		in := func(ox, oy, rx, ry float64) bool {
			p, q := (float64(x)-cx-ox*w)/(rx*w), (float64(line)-cy-oy*tall)/(ry*tall)
			return p*p+q*q <= 1
		}
		if in(0, 0.3, 1, 0.75) || in(-0.3, -0.3, 0.5, 0.9) || in(0.33, -0.3, 0.42, 0.7) {
			if x1 == 0 {
				x0 = x
			}
			x1 = x + 1
		}
	}
	return
}

// SunAt is half the sun's width on a line (0: it is not there).
func (b *Bit) SunAt(y int) int {
	d := y - BitSunY
	if d < -BitSunR || d > BitSunR {
		return 0
	}
	return int(math.Sqrt(float64(BitSunR*BitSunR-d*d))*float64(b.PPB)/4 + 0.5)
}

// SunX is its middle.
func (b *Bit) SunX() int { return 56 * b.PPB }

// BitShift is how many bytes the hills have moved, and the clouds.
func BitShift(head int) (hills, clouds int) {
	return head >> 7 & (BitBack - 1), head >> 8 & (BitBack - 1)
}

func (b *Bit) skyAt(x, y, head int, dusk bool) uint8 {
	if y >= BitHillY {
		return BitFar2
	}
	hs, cs := BitShift(head)
	around := BitBack*b.PPB - 1
	up := BitHillY - y
	if b.Layers > 1 && up <= b.Hill(1, (x+hs*b.PPB)&around) {
		return BitFar2
	}
	if up <= b.Hill(0, (x+hs*b.PPB)&around) {
		return BitFar
	}
	if l := y - BitCloudY; l >= 0 && l < BitCloudN {
		for n := range VgaClouds {
			if x0, x1 := b.CloudAt(n, l); (x+cs*b.PPB)&around >= x0 && (x+cs*b.PPB)&around < x1 {
				return BitCloud
			}
		}
	}
	if w := b.SunAt(y); dusk && x >= b.SunX()-w && x < b.SunX()+w {
		return BitSun
	}
	return BitSky + uint8(y/25)
}

func (b *Bit) pic(sp *Sprite, crowd bool) *VgaPic {
	p := &VgaPic{sp.W, sp.H, make([]uint8, len(sp.Pix))}
	for n, cl := range sp.Pix {
		switch {
		case cl == CNone:
		case cl >= CBody && crowd:
			p.Pix[n] = b.crowd[cl-CBody]
		case cl >= CBody:
			p.Pix[n] = BitInkB
		case cl == CWing:
			p.Pix[n] = BitInkW
		default:
			p.Pix[n] = b.ink[cl]
		}
	}
	return p
}

func (b *Bit) drawing(kind int) (d *Drawing, own float64, most int) {
	d, own, most = vgaDrawing(kind)
	return d, own * float64(b.OwnW) / VgaOwnW, most * b.PPB / 4
}

// PicOf is a kind's picture at width Widths[wi] (nil: it is never so wide).
func (b *Bit) PicOf(kind, wi int) *VgaPic {
	if b.pics[kind] == nil {
		pics := make([]*VgaPic, len(b.Widths))
		d, _, most := b.drawing(kind)
		for n, w := range b.Widths {
			if w > most {
				break
			}
			sx := float64(w) / (2 * d.half)
			sy := float64(max(1, int(math.Round(d.tall*sx*b.Tall)))) / d.tall
			sp := d.Raster(sx, sy)
			switch kind {
			case VgaSign:
				letters(sp, "FUJI", CBoardY)
			case VgaSign1:
				letters(sp, "TNFS", CBoardB)
				if b.PPB == 2 {
					sp = sp.Map(func(cl uint8) uint8 { // (white on blue)
						if cl == CText {
							return CBoardW
						}
						return cl
					})
				}
			case VgaSign2:
				letters(sp, "SIO", CBoardW)
			case VgaArrowL:
				sp = sp.Flip()
			}
			p := b.pic(sp, kind == VgaStand)
			if kind == VgaGantry { // (which pixels are which lamp's)
				was := sp
				for lit := 1; lit <= 5; lit++ {
					now := GantryArt(track.HalfM, lit).Raster(sx, sy)
					for i := range now.Pix {
						if now.Pix[i] != was.Pix[i] {
							p.Pix[i] = uint8(BitLamp + lit - 1)
						}
					}
					was = now
				}
			}
			pics[n] = p
		}
		b.pics[kind] = pics
	}
	return b.pics[kind][wi]
}

// Own is the player's own car. Its tyres' other turn changes only the bytes
// of the screen that are all tyre: they can be written there as they are.
func (b *Bit) Own(steer, turn int) *VgaPic {
	raw := func(turn int) *VgaPic {
		art := CarArt(0, steer, turn, true)
		sx := float64(b.OwnW) / (2 * art.half)
		return b.pic(art.Raster(sx, math.Round(art.tall*sx*b.Tall)/art.tall), false)
	}
	p := raw(0)
	if turn == 0 {
		return p
	}
	q := raw(1)
	for j := 0; j < p.H; j++ {
		for x := b.OwnX() / b.PPB * b.PPB; x < b.OwnX()+p.W; x += b.PPB {
			fixed := false
			for i := x - b.OwnX(); i < x-b.OwnX()+b.PPB; i++ {
				fixed = fixed || i < 0 || i >= p.W || p.Pix[j*p.W+i] < BitFirst || q.Pix[j*p.W+i] < BitFirst
			}
			for i := max(0, x-b.OwnX()); fixed && i < min(p.W, x-b.OwnX()+b.PPB); i++ {
				q.Pix[j*p.W+i] = p.Pix[j*p.W+i]
			}
		}
	}
	return q
}

// OwnX is its left edge.
func (b *Bit) OwnX() int { return b.W/2 - b.OwnW/2 }

// Width is which of Widths a kind is on road row r (-1: it is not drawn).
func (b *Bit) Width(kind, r int) int {
	_, own, most := b.drawing(kind)
	want := own * float64(b.Cut(r).HW) / float64(b.Cut(VgaOwnRow).HW)
	if want < 1.5 && kind != VgaPostK || want < 0.6 || want > float64(most)*1.15 {
		return -1
	}
	best := -1
	for n, w := range b.Widths {
		if w <= most && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(b.Widths[best])-want)) {
			best = n
		}
	}
	return best
}

// BitScreen is the picture, a colour a pixel.
type BitScreen struct {
	B   *Bit
	Pix [BitH][]uint8
}

func (s *BitScreen) put(p *VgaPic, x, line int, inks *[BitInks]Ink) {
	for j := 0; j < p.H; j++ {
		y := BitH - line - p.H + j
		if y < BitClip || y >= BitH {
			continue
		}
		for i := 0; i < p.W; i++ {
			if k := p.Pix[j*p.W+i]; k != 0 && x+i >= 0 && x+i < s.B.W {
				s.Pix[y][x+i] = inks[k].at(x+i, y)
			}
		}
	}
}

// Picture is the screen for a scene, without the words.
func (b *Bit) Picture(sc *Scene) *BitScreen {
	s := &BitScreen{B: b}
	theme := sc.St.Track.Theme
	inks := b.Inks(theme)
	for n := 0; n < 5; n++ {
		inks[BitLamp+n] = b.Dark
		if sc.St.Lit == 6 {
			inks[BitLamp+n] = b.Green
		} else if n < sc.St.Lit {
			inks[BitLamp+n] = b.Red
		}
	}
	for y := range s.Pix {
		s.Pix[y] = make([]uint8, b.W)
		if y < BitH-sc.Top {
			for x := range s.Pix[y] {
				s.Pix[y][x] = inks[b.skyAt(x, y, sc.Head, theme == "dusk")].at(x, y)
			}
		}
	}
	for k := range sc.Rows {
		r, c := &sc.Rows[k], b.Cut(k)
		z := AtariZone(r.Slice, r.Frac)
		mid := GsMid(r)
		for line := r.Y; line < min(r.Y+r.Span, sc.Top); line++ {
			y := BitH - 1 - line
			for x := 0; x < b.W; x++ {
				at, k := x-mid, BitG0+z.Band
				switch {
				case at < -c.HW-c.Kerb || at >= c.HW+c.Kerb:
				case at < -c.HW || at >= c.HW:
					k = BitK0 + z.Kerb
				default:
					k = BitR0 + z.Band
					if z.Line { // twelve squares across, and two deep
						if (((at+c.HW)*6/c.HW)+int(r.Frac>>6))&1 == 0 {
							k = BitLine
						}
					} else if d := at + c.Dash/2; z.Dash && d >= 0 && d < c.Dash {
						k = BitLine
					}
				}
				s.Pix[y][x] = inks[k].at(x, y)
			}
		}
	}
	liv := func(n int) {
		inks[BitInkB], inks[BitInkW] = b.Livery[n&7][0], b.Livery[n&7][1]
	}
	for _, o := range pcObjs(sc, b.W, b.Widths, func(r int) int { return b.Cut(r).HW }, b.Width) {
		liv(o.Livery)
		s.put(b.PicOf(o.Kind, o.WI), o.X, o.Line, &inks)
	}
	turn := 0
	if sc.St.Speed > 0 {
		turn = sc.St.Tick / 2 & 1
	}
	liv(sc.St.Me.Livery)
	s.put(b.Own(sc.St.Me.Steer, turn), b.OwnX(), VgaOwnRow, &inks)
	return s
}

// Bytes are the card's 16K: the even lines, then from 8K on the odd.
func (s *BitScreen) Bytes() []uint8 {
	out := make([]uint8, 16384)
	for y, row := range s.Pix {
		for x, v := range row {
			n := y&1<<13 + y>>1*80 + x/s.B.PPB
			out[n] = out[n]<<(8/s.B.PPB) | v
		}
	}
	return out
}

// Words are the words over the sky.
func (s *BitScreen) Words(st *State) {
	c := NewCanvas(s.B.W, BitH)
	if s.B.PPB == 4 {
		hudWide(c, st, Font8, 1, false, 9)
	} else {
		hudWide(c, st, Font4, 1, true, 7)
	}
	t := s.B.Text
	colour := map[uint8]uint8{CTyre: 0, CHudFg: t[1], CHudHi: t[2], CHudDim: t[3], CLight: s.B.Red.A, CGrassA: s.B.Green.A}
	for n, cl := range c.Pix {
		if cl != CNone {
			s.Pix[n/s.B.W][n%s.B.W] = colour[cl]
		}
	}
}

func init() {
	for _, m := range []struct {
		b           *Bit
		name, title string
		note        string
	}{
		{BitJr, "pcjr", "IBM PCjr and Tandy 1000", "160 by 200 in the machine's sixteen colours. The bands, the kerbs and the cars are drawn where they have changed, each line finished before it is shown."},
		{BitCga, "cga", "IBM PC: CGA", "Mode 4, the bright green-red-yellow palette on a blue background. Blue is the sky and the tyres; blue and yellow dots make the road's grey; the kerbs are red and yellow."},
	} {
		b := m.b
		add(&Machine{
			Name: m.name, Title: m.title, W: b.W, H: BitH, Aspect: b.Tall, FPS: 10, Note: m.note,
			Draw: func(st *State) *image.RGBA {
				s := b.Picture(Build(b.V, st, BitH-1, 0))
				s.Words(st)
				var idx []uint8
				for _, row := range s.Pix {
					idx = append(idx, row...)
				}
				return picture(idx, b.W, BitH, b.Set, 1, 1)
			},
		})
	}
}
