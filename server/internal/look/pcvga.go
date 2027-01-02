package look

import (
	"image"
	"math"
	"slices"
	"sort"

	"fujif1/internal/pal"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The IBM PC's VGA and MCGA client (src/msdos/vga): mode 13h, a byte a
// pixel, 256 colours from 262,144. This is its picture as it makes it, in
// whole numbers, byte for byte.
//
// The ground and the tarmac of each of the lowest 96 lines are colours of
// that line's own: a band that comes nearer is a change of the palette, not
// of the pixels. The rest is drawn only where it has changed.
const (
	VgaW, VgaH = 320, 200
	VgaN       = 100 // rows of road
	VgaPairs   = 96  // lines with two colours of their own
	VgaTop     = VgaN + VgaN/4
	VgaClip    = 20 // no picture stands over this line: the words are there
	VgaOwnW    = 75 // the player's car
	VgaThings  = 92 // the farthest row a thing is shown on
	VgaLook    = 24 // how many things are looked at
)

// The colours. 0 is the border's, and clear in a picture; line L has 1+2L
// (its ground) and 2+2L (its tarmac).
const (
	VgaLine0 = 1
	VgaFlatG = VgaLine0 + 2*VgaPairs + iota - 1 // the two grounds, for the lines over those
	_
	VgaFlatR
	_
	VgaSky // 32 of them
)
const (
	VgaCloud = VgaSky + 32 + iota
	VgaFar
	VgaFar2
	VgaSun
	VgaRed
	VgaWhite
	VgaBlack
	VgaDark
	VgaLight
	VgaShadow
	VgaPost
	VgaLeaf
	VgaLeaf2
	VgaTrunk
	VgaYellow
	VgaBlue
	VgaDim
	VgaBright
	VgaBody // the liveries' six that are none of those: red, blue, green, orange, violet, cyan
	VgaWing = VgaBody + 6
	VgaInks = VgaWing + 1 // (how many there are)
)

// Inks of a picture that are looked up when it is drawn: the gantry's
// lamps, a car's two colours.
const (
	VgaLamp  = 1 // to 5
	VgaInkB  = 6
	VgaInkW  = 7
	VgaFirst = 8 // from here on an ink is a colour
)

// VgaLivery is each car's two colours.
var VgaLivery = [8][2]uint8{{VgaBody, VgaWhite}, {VgaBody + 1, VgaWhite}, {VgaYellow, VgaWing}, {VgaBody + 2, VgaWhite},
	{VgaBody + 3, VgaWing}, {VgaWhite, VgaBody}, {VgaBody + 4, VgaWhite}, {VgaBody + 5, VgaWing}}

// VgaView is its road: whole pixels of width, leans in 2048ths of a pixel
// and rises in 16,384ths of a line.
var VgaView = func() *road.View {
	v := road.NewView(VgaW, VgaN, 144, 1.15, true).Stepped(1)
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
}()

// VgaCut is the widths of row k: half the road, a kerb, an edge line, the
// dash.
type VgaCut struct{ HW, Kerb, Edge, Dash int }

// VgaCutOf is row k's.
func VgaCutOf(k int) VgaCut {
	hw := int(VgaView.HW[k] >> 8)
	c := VgaCut{HW: hw, Kerb: (hw*28 + 128) >> 8, Edge: (hw*9 + 128) >> 8, Dash: (hw*9 + 128) >> 8}
	if c.Dash == 0 && hw >= 6 {
		c.Dash = 1
	}
	return c
}

// ---- over the road ----------------------------------------------------------

const (
	VgaBack   = 512 // the backdrop comes round after so many pixels
	VgaHills  = 30
	VgaHillY  = VgaH - VgaN // the line under the hills' lowest
	VgaCloudY = 22          // the clouds' first line
	VgaCloudN = 33
	VgaSunX   = 224
	VgaSunY   = 79
	VgaSunR   = 13
)

// VgaHill is how many lines high a range of hills is at pixel x of the
// backdrop: 0 the farther, 1 the nearer.
func VgaHill(layer, x int) int {
	a := float64(x&(VgaBack-1)) / VgaBack * 2 * math.Pi
	h := 0.52 + 0.24*math.Sin(a+1) + 0.14*math.Sin(3*a+2.2) + 0.07*math.Sin(7*a+0.7)
	if layer == 1 {
		h = 0.30 + 0.15*math.Sin(2*a+4) + 0.10*math.Sin(5*a+1.3) + 0.05*math.Sin(11*a+3)
	}
	return max(1, int(h*VgaHills+0.5))
}

// VgaClouds are the clouds: the middle, the line of it, half the width.
var VgaClouds = [3][3]int{{70, 15, 46}, {250, 19, 36}, {404, 14, 42}}

// VgaCloudAt is where cloud n is on a line of theirs: from x0 up to x1
// (x0 == x1: it is not).
func VgaCloudAt(n, line int) (x0, x1 int) {
	c := VgaClouds[n]
	for x := c[0] - 60; x < c[0]+60; x++ {
		in := func(ox, oy, rx, ry float64) bool {
			w := float64(c[2])
			p, q := (float64(x-c[0])-ox*w)/(rx*w), (float64(line-c[1])-oy*13)/(ry*13)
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

// VgaSunAt is half the sun's width on a line (0: it is not there).
func VgaSunAt(y int) int {
	d := y - VgaSunY
	if d < -VgaSunR || d > VgaSunR {
		return 0
	}
	return int(math.Sqrt(float64(VgaSunR*VgaSunR-d*d)) + 0.5)
}

// VgaShift is how far the hills have moved, and the clouds at half their
// pace, for the way the car points.
func VgaShift(head int) (hills, clouds int) { return GsShift(head) }

// VgaShade is a line's sky.
func VgaShade(y int) int { return min(31, y*32/100) }

func vgaSkyAt(x, y, head int, dusk bool) uint8 {
	if y >= VgaHillY {
		return VgaFar2
	}
	hs, cs := VgaShift(head)
	up := VgaHillY - y // (the lowest line of hills is 1)
	if up <= VgaHill(1, x+hs) {
		return VgaFar2
	}
	if up <= VgaHill(0, x+hs) {
		return VgaFar
	}
	if l := y - VgaCloudY; l >= 0 && l < VgaCloudN {
		at := (x + cs) & (VgaBack - 1)
		for n := range VgaClouds {
			if x0, x1 := VgaCloudAt(n, l); at >= x0 && at < x1 {
				return VgaCloud
			}
		}
	}
	if w := VgaSunAt(y); dusk && x >= VgaSunX-w && x < VgaSunX+w {
		return VgaSun
	}
	return VgaSky + uint8(VgaShade(y))
}

// ---- the pictures -----------------------------------------------------------

// VgaWidths are the widths there are pictures of.
var VgaWidths = []int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 16, 18, 20, 23, 26, 29, 33, 37, 42, 47, 53, 60, 67, 75, 84, 92, 106, 122, 140, 162, 188, 216, 250}

// The kinds of picture.
const (
	VgaCar = iota
	VgaTree
	VgaPostK
	VgaArrow
	VgaArrowL
	VgaSign // and the two after it: yellow, blue, white
	VgaSign1
	VgaSign2
	VgaGantry
	VgaStand
	VgaKinds
)

// VgaPic is a picture in the card's colours, 0 where it is clear.
type VgaPic struct {
	W, H int
	Pix  []uint8
}

var vgaInk = map[uint8]uint8{CKerbA: VgaRed, CKerbB: VgaWhite, CTyre: VgaBlack, CText: VgaBlack, CDark: VgaDark, CWing: VgaInkW,
	CHelmet: VgaBright, CLight: VgaLight, CShadow: VgaShadow, CPost: VgaPost, CLeaf: VgaLeaf, CLeaf2: VgaLeaf2, CTrunk: VgaTrunk,
	CBoardY: VgaYellow, CBoardB: VgaBlue, CBoardW: VgaWhite}

func vgaPic(sp *Sprite, crowd bool) *VgaPic {
	p := &VgaPic{sp.W, sp.H, make([]uint8, len(sp.Pix))}
	for n, cl := range sp.Pix {
		switch {
		case cl == CNone:
		case cl >= CBody && crowd:
			p.Pix[n] = VgaLivery[cl-CBody][0]
		case cl >= CBody:
			p.Pix[n] = VgaInkB
		default:
			p.Pix[n] = vgaInk[cl]
		}
	}
	return p
}

// vgaDrawing is a kind's drawing, how wide it is where the player's car is
// VgaOwnW, and the widest it is shown.
func vgaDrawing(kind int) (d *Drawing, own float64, most int) {
	const perM = VgaOwnW / 2.5 / 1.25 // (cars are a quarter larger than life)
	switch kind {
	case VgaCar:
		return CarArt(0, 0, 0, true), VgaOwnW, 84
	case VgaTree:
		d, most = TreeArt(), 106
	case VgaPostK:
		d, most = PostArt(), 12
	case VgaSign, VgaSign1, VgaSign2:
		d, most = SignArt([]uint8{CBoardY, CBoardB, CBoardW}[kind-VgaSign]), 92
	case VgaGantry:
		d, most = GantryArt(track.HalfM, 0), 250
	case VgaStand:
		d, most = StandArt(), 250
	default:
		d, most = ArrowArt(), 80
	}
	return d, 2 * d.half * perM, most
}

var vgaPics [VgaKinds][]*VgaPic

// VgaPicOf is a kind's picture at width VgaWidths[wi] (nil: it is never so
// wide).
func VgaPicOf(kind, wi int) *VgaPic {
	if vgaPics[kind] == nil {
		vgaPics[kind] = make([]*VgaPic, len(VgaWidths))
		d, _, most := vgaDrawing(kind)
		for n, w := range VgaWidths {
			if w > most {
				break
			}
			sx, h := float64(w)/(2*d.half), max(1, int(math.Round(d.tall*float64(w)/(2*d.half)*5/6)))
			sy := float64(h) / d.tall
			sp := d.Raster(sx, sy)
			switch kind {
			case VgaSign:
				letters(sp, "FUJI", CBoardY)
			case VgaSign1:
				letters(sp, "TNFS", CBoardB)
				sp = sp.Map(func(cl uint8) uint8 { // (white on blue)
					if cl == CText {
						return CBoardW
					}
					return cl
				})
			case VgaSign2:
				letters(sp, "SIO", CBoardW)
			case VgaArrowL:
				sp = sp.Flip()
			}
			p := vgaPic(sp, kind == VgaStand)
			if kind == VgaGantry { // (which pixels are which lamp's: those that change when it is lit)
				was := sp
				for lit := 1; lit <= 5; lit++ {
					now := GantryArt(track.HalfM, lit).Raster(sx, sy)
					for i := range now.Pix {
						if now.Pix[i] != was.Pix[i] {
							p.Pix[i] = uint8(VgaLamp + lit - 1)
						}
					}
					was = now
				}
			}
			vgaPics[kind][n] = p
		}
	}
	return vgaPics[kind][wi]
}

// VgaOwnRow is the row the player's car stands on.
var VgaOwnRow = sort.Search(VgaN, func(k int) bool { return int(VgaView.Z[k]) >= road.OwnUnits })

// VgaOwn is the player's own car: straight (0), steered right (1) or left
// (-1), its tyres in one of two turns.
func VgaOwn(steer, turn int) *VgaPic {
	art := CarArt(0, steer, turn, true)
	w := float64(VgaOwnW)
	return vgaPic(art.Raster(w/(2*art.half), math.Round(art.tall*w/(2*art.half)*5/6)/art.tall), false)
}

// VgaWidth is which of VgaWidths a kind is on road row r (-1: too small to
// draw, or too large).
func VgaWidth(kind, r int) int {
	_, own, most := vgaDrawing(kind)
	want := own * float64(VgaCutOf(r).HW) / float64(VgaCutOf(VgaOwnRow).HW)
	if want < 1.5 && kind != VgaPostK || want < 0.6 || want > float64(most)*1.15 {
		return -1
	}
	best := -1
	for n, w := range VgaWidths {
		if w <= most && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(VgaWidths[best])-want)) {
			best = n
		}
	}
	return best
}

// VgaObj is a picture on the road: its left edge, the road row its foot is
// on and the line (from the lowest up) that is at.
type VgaObj struct {
	Kind, WI, X, Row, Line int
	Livery                 int
}

// VgaObjs is what stands on the road, the farthest first (of two on a row,
// the things first, then the cars in their order).
func VgaObjs(sc *Scene) []VgaObj {
	return pcObjs(sc, VgaW, VgaWidths, func(r int) int { return VgaCutOf(r).HW }, VgaWidth)
}

// pcObjs is that for any of the PC's screens: w pixels across, its pictures'
// widths, half the road on a row, and which width a kind is there.
func pcObjs(sc *Scene, screen int, widths []int, half func(r int) int, width func(kind, r int) int) []VgaObj {
	t, v := sc.St.Track, sc.V
	var out []VgaObj
	place := func(slice int, frac uint8, lat, kind, livery, far int) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[far]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		wi := width(kind, r)
		if wi < 0 || sc.Rows[r].Span == 0 {
			return
		}
		w := widths[wi]
		x := GsMid(&sc.Rows[r]) + (lat*half(r))>>6 - w/2
		if x <= -w || x >= screen {
			return
		}
		n := len(out) // (after every one on its row or a farther)
		for n > 0 && out[n-1].Row < r {
			n--
		}
		out = slices.Insert(out, n, VgaObj{kind, wi, x, r, sc.Rows[r].Y, livery})
	}
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	for n := 0; n < min(len(t.Things), VgaLook); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if dz > int(v.Z[VgaThings]) { // (out of sight: and so is every one after it)
			break
		}
		if dz < 0 {
			continue
		}
		kind := VgaStand
		switch th.Kind {
		case track.KSign:
			kind = VgaSign + gsWord(t, th.Text)%3
		case track.KTree:
			kind = VgaTree
		case track.KPost:
			kind = VgaPostK
		case track.KGantry:
			kind = VgaGantry
		case track.KArrow:
			kind = VgaArrow
			if th.Flip {
				kind = VgaArrowL
			}
		}
		place(th.Slice, 0, int(th.Side)*track.ThingLat(th.Kind), kind, 0, VgaThings)
	}
	for _, c := range sc.St.Cars {
		place(c.Slice, c.Frac, c.Lat, VgaCar, c.Livery&7, v.N-1)
	}
	return out
}

// ---- the screen -------------------------------------------------------------

// VgaScreen is the card's memory, and for each of the lowest lines whether
// its two colours are the band's first or second (2: there is no road).
type VgaScreen struct {
	Pix  [VgaH][VgaW]uint8
	Band [VgaPairs]uint8
}

func (s *VgaScreen) put(p *VgaPic, x, line int, inks [VgaFirst]uint8) {
	for j := 0; j < p.H; j++ {
		y := VgaH - line - p.H + j
		if y < VgaClip || y >= VgaH {
			continue
		}
		for i := 0; i < p.W; i++ {
			ink := p.Pix[j*p.W+i]
			if ink == 0 || x+i < 0 || x+i >= VgaW {
				continue
			}
			if ink < VgaFirst {
				ink = inks[ink]
			}
			s.Pix[y][x+i] = ink
		}
	}
}

// vgaInks is what the looked-up inks are: lit, the lamps; a car's livery.
func vgaInks(lit, livery int) (out [VgaFirst]uint8) {
	for n := 0; n < 5; n++ {
		out[VgaLamp+n] = VgaBlack
		if lit == 6 {
			out[VgaLamp+n] = VgaBody + 2
		} else if n < lit {
			out[VgaLamp+n] = VgaLight
		}
	}
	out[VgaInkB], out[VgaInkW] = VgaLivery[livery&7][0], VgaLivery[livery&7][1]
	return
}

// VgaPicture is the screen for a scene, without the words.
func VgaPicture(sc *Scene) *VgaScreen {
	s := new(VgaScreen)
	for l := range s.Band {
		s.Band[l] = 2 // (no road on it)
	}
	dusk := sc.St.Track.Theme == "dusk"
	for y := 0; y < VgaH-sc.Top; y++ {
		for x := 0; x < VgaW; x++ {
			s.Pix[y][x] = vgaSkyAt(x, y, sc.Head, dusk)
		}
	}
	for k := range sc.Rows {
		r, c := &sc.Rows[k], VgaCutOf(k)
		z := AtariZone(r.Slice, r.Frac)
		mid := GsMid(r)
		for line := r.Y; line < min(r.Y+r.Span, sc.Top); line++ {
			ground, tar := uint8(VgaFlatG+z.Band), uint8(VgaFlatR+z.Band)
			if line < VgaPairs {
				ground, tar = uint8(VgaLine0+2*line), uint8(VgaLine0+2*line+1)
				s.Band[line] = uint8(z.Band)
			}
			for x := 0; x < VgaW; x++ {
				at, ink := x-mid, ground
				switch {
				case at < -c.HW-c.Kerb || at >= c.HW+c.Kerb:
				case at < -c.HW || at >= c.HW:
					ink = uint8(VgaRed + z.Kerb)
				case at < -c.HW+c.Edge || at >= c.HW-c.Edge:
					ink = VgaWhite
				default:
					ink = tar
					if z.Line { // twelve squares across, and two deep
						if (((at+c.HW)*6/c.HW)+int(r.Frac>>6))&1 == 0 {
							ink = VgaWhite
						}
					} else if d := at + c.Dash/2; z.Dash && d >= 0 && d < c.Dash {
						ink = VgaWhite
					}
				}
				s.Pix[VgaH-1-line][x] = ink
			}
		}
	}
	for _, o := range VgaObjs(sc) {
		s.put(VgaPicOf(o.Kind, o.WI), o.X, o.Line, vgaInks(sc.St.Lit, o.Livery))
	}
	turn := 0
	if sc.St.Speed > 0 {
		turn = sc.St.Tick / 2 & 1
	}
	s.put(VgaOwn(sc.St.Me.Steer, turn), VgaW/2-VgaOwnW/2, VgaOwnRow, vgaInks(0, sc.St.Me.Livery))
	return s
}

// VgaPalette is a circuit's colours, those of the lines' own all as the
// band's first.
func VgaPalette(th *Theme) (out [256]uint32) {
	set := func(n int, cl uint8) { out[n] = pal.Six6(th.RGB[cl]) }
	for l := 0; l < VgaPairs; l++ {
		set(VgaLine0+2*l, CGrassA)
		set(VgaLine0+2*l+1, CRoadA)
	}
	set(VgaFlatG, CGrassA)
	set(VgaFlatG+1, CGrassB)
	set(VgaFlatR, CRoadA)
	set(VgaFlatR+1, CRoadB)
	for n := 0; n < 32; n++ {
		at := n * 3 * 256 / 31
		k := min(2, at/256)
		a, b, f := th.RGB[CSky0+uint8(k)], th.RGB[CSky0+uint8(k)+1], at-k*256
		v := uint32(0)
		for sh := 0; sh <= 16; sh += 8 {
			p, q := int(a>>sh&255), int(b>>sh&255)
			v |= uint32(p+(q-p)*f/256) << sh
		}
		out[VgaSky+n] = pal.Six6(v)
	}
	for n, cl := range map[int]uint8{VgaCloud: CCloud, VgaFar: CFar, VgaFar2: CFar2, VgaSun: CSun, VgaRed: CKerbA, VgaWhite: CKerbB, VgaBlack: CTyre,
		VgaDark: CDark, VgaLight: CLight, VgaShadow: CShadow, VgaPost: CPost, VgaLeaf: CLeaf, VgaLeaf2: CLeaf2, VgaTrunk: CTrunk, VgaYellow: CBoardY,
		VgaBlue: CBoardB, VgaDim: CHudDim, VgaBright: CHudFg, VgaBody: CBody, VgaBody + 1: CBody + 1, VgaBody + 2: CBody + 3, VgaBody + 3: CBody + 4,
		VgaBody + 4: CBody + 6, VgaBody + 5: CBody + 7} {
		set(n, cl)
	}
	out[VgaWing] = pal.Six6(Wings[2])
	return
}

// Image is the screen in colour.
func (s *VgaScreen) Image(th *Theme) *image.RGBA {
	img, p := image.NewRGBA(image.Rect(0, 0, VgaW, VgaH)), VgaPalette(th)
	for y := range s.Pix {
		for x, v := range s.Pix[y] {
			if l := (int(v) - VgaLine0) >> 1; v >= VgaLine0 && l < VgaPairs && s.Band[l] == 1 {
				v = uint8(VgaFlatG + 1 + 2*((int(v)-VgaLine0)&1))
			}
			img.SetRGBA(x, y, rgba(p[v]))
		}
	}
	return img
}

func init() {
	add(&Machine{
		Name: "vga", Title: "IBM PC: VGA and MCGA", W: VgaW, H: VgaH, Aspect: 5.0 / 6, FPS: 35,
		Note: "Mode 13h, 256 colours. The bands of the road are the palette's; the program draws only what has moved.",
		Draw: func(st *State) *image.RGBA {
			sc := Build(VgaView, st, VgaH-1, 0)
			s := VgaPicture(sc)
			s.Words(st)
			return s.Image(ThemeOf(st.Track.Theme))
		},
	})
}

// Words are the words over the sky (hudWide's), in the card's colours.
func (s *VgaScreen) Words(st *State) {
	c := NewCanvas(VgaW, VgaH)
	hudWide(c, st, Font8, 1, true, 9)
	ink := map[uint8]uint8{CTyre: VgaBlack, CHudFg: VgaBright, CHudHi: VgaYellow, CHudDim: VgaDim, CLight: VgaLight, CGrassA: VgaBody + 2}
	for n, cl := range c.Pix {
		if cl != CNone {
			s.Pix[n/VgaW][n%VgaW] = ink[cl]
		}
	}
}
