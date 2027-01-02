package look

import (
	"fmt"
	"image"
	"math"
	"slices"
	"sort"

	"fujif1/internal/pal"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The Apple IIgs, as its client draws it (src/apple2gs): the picture the
// client is held to, pixel for pixel.
//
// Super Hi-Res in fill mode: on a line so set, a pixel of colour 0 takes
// the colour of the one before it. So a line of road is the places where
// its colour changes, a byte or so each, and the chip fills between them.
// Nothing else is written: sixty times a second the changes of a hundred
// lines are taken from where they were and put where they are.
//
// A line has one of sixteen palettes. The shades of a band of ground and
// road, the kerb's two colours and the dash are palettes, chosen line by
// line: a stripe that comes nearer is a byte a line.
//
// The hills and the clouds are changes too, slid an even number of pixels
// with the heading. Cars and signs are written over the lines pixel by
// pixel, the farthest first, and where one ends its line is given again
// the colour it had behind it. Every other car is shown.

const (
	GsW    = 320
	GsH    = 200
	GsRoad = 100 // the road's first line
	GsN    = 100 // rows of road, a line each
)

// The colours of a pixel, by number. The first four are the line's own:
// what they are is its palette's affair; the others are the same wherever
// a picture may stand.
const (
	GsFill   = iota
	GsGround // over the road: the sky
	GsKerb   // ...the farther hills
	GsTar    // ...the nearer hills
	GsDash   // ...the sun
	GsWhite
	GsBlack
	GsDark
	GsGrey
	GsRed
	GsBlue
	GsYellow
	GsGreen
	GsOrange
	GsPurple
	GsCyan
)

// The palettes of the road: GsZone's numbers, and the line across it.
const (
	GsPalLine = 8
	GsPalSky  = 9 // the sky's seven shades, the top one first
	GsSkies   = 7
)

// GsView is its road: whole pixels of width, and a bend's lean in 256ths.
var GsView = road.NewView(GsW, GsN, 144, 1.15, false).Stepped(1).Coarse()

// GsCut is row k of the road.
func GsCut(k int) A7Cut { return a7Cut(int(GsView.HW[k] >> 8)) }

// GsChange is a place on a row of road where its colour changes: so many
// pixels from the road's middle, and what it is from there on.
type GsChange struct {
	At  int
	Ink uint8
}

// GsChanges is row k's: the left kerb's (the first three or fewer), the
// dash's, the right kerb's, each a group that is drawn or not as one.
func GsChanges(k int) (left, dash, right []GsChange) {
	c := GsCut(k)
	put := func(l *[]GsChange, at int, ink uint8) {
		if n := len(*l); n > 0 && (*l)[n-1].At == at {
			(*l)[n-1].Ink = ink
			return
		}
		*l = append(*l, GsChange{at, ink})
	}
	if c.Kerb > 0 {
		put(&left, -c.HW-c.Kerb, GsKerb)
	}
	if c.Edge > 0 {
		put(&left, -c.HW, GsWhite)
	}
	put(&left, -c.HW+c.Edge, GsTar)
	if c.Dash > 0 {
		put(&dash, -(c.Dash / 2), GsDash)
		put(&dash, -(c.Dash/2)+c.Dash, GsTar)
	}
	if c.Edge > 0 {
		put(&right, c.HW-c.Edge, GsWhite)
	}
	if c.Kerb > 0 {
		put(&right, c.HW, GsKerb)
	}
	put(&right, c.HW+c.Kerb, GsGround)
	return
}

// GsZone is the palette of a row of road.
func GsZone(r *road.Row) int {
	z := AtariZone(r.Slice, r.Frac)
	if z.Line {
		return GsPalLine
	}
	n := z.Band<<2 | z.Kerb
	if !z.Dash {
		n |= 2
	}
	return n
}

// GsMid is the pixel the middle of the road is at on a row.
func GsMid(r *road.Row) int { return int((r.X + 128) >> 8) }

// ---- over the road ----------------------------------------------------------

const (
	GsBack   = 512 // the backdrop comes round after so many pixels
	GsHills  = 30  // lines of hills over the road
	GsCloudY = 22  // the clouds' first line
	GsCloudN = 24
	GsSunX   = 224 // the sun at dusk stands where it is
	GsSunY   = 57
	GsSunR   = 9
)

// GsHill is how many lines high a range of hills is at pixel x of the
// backdrop: 0 the farther, 1 the nearer.
func GsHill(layer, x int) int {
	a := float64(x&(GsBack-1)) / GsBack * 2 * math.Pi
	h := 0.52 + 0.24*math.Sin(a+1) + 0.14*math.Sin(3*a+2.2) + 0.07*math.Sin(7*a+0.7)
	if layer == 1 {
		h = 0.30 + 0.15*math.Sin(2*a+4) + 0.10*math.Sin(5*a+1.3) + 0.05*math.Sin(11*a+3)
	}
	return int(h*GsHills + 0.5)
}

// GsCloudsAt are the clouds: the middle, the line of it, half the width.
var GsCloudsAt = [3][3]int{{70, 11, 38}, {250, 13, 29}, {404, 10, 34}}

// GsCloud is where cloud n is on a line of theirs: from x0 up to x1.
func GsCloud(n, line int) (x0, x1 int) {
	c := GsCloudsAt[n]
	for x := c[0] - 48; x < c[0]+48; x++ {
		in := func(ox, oy, rx, ry float64) bool {
			w := float64(c[2])
			p, q := (float64(x-c[0])-ox*w)/(rx*w), (float64(line-c[1])-oy*9)/(ry*9)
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

// GsShift is how far the hills have moved, and the clouds at half their
// pace.
func GsShift(head int) (hills, clouds int) {
	return head >> 5 & (GsBack - 1) &^ 1, head >> 6 & (GsBack - 1) &^ 1
}

// GsSkyAt is the colour of a pixel over the road.
func GsSkyAt(x, y, head int, dusk bool) uint8 {
	hs, cs := GsShift(head)
	if up := GsRoad - y; up <= GsHill(1, x+hs) {
		return GsTar
	} else if up <= GsHill(0, x+hs) {
		return GsKerb
	}
	if j := y - GsCloudY; j >= 0 && j < GsCloudN {
		at := (x + cs) & (GsBack - 1)
		for n := range GsCloudsAt {
			if x0, x1 := GsCloud(n, j); at >= x0 && at < x1 {
				return GsWhite
			}
		}
	}
	if dx, dy := x-GsSunX, y-GsSunY; dusk && dx*dx+dy*dy <= GsSunR*GsSunR+GsSunR/2 {
		return GsDash
	}
	return GsGround
}

// ---- the pictures -----------------------------------------------------------

// The kinds of picture.
const (
	GsCar = iota
	GsTree
	GsPost
	GsSign // three of them: the face and the word
	GsSign1
	GsSign2
	GsArrow
	GsArrowL
	GsKinds
)

// Colours a picture has besides the sixteen: whoever's car it is.
const (
	GsBody = 16
	GsWing = 17
)

// GsLivery is the two colours of each seat's car.
var GsLivery = [8][2]uint8{{GsRed, GsWhite}, {GsBlue, GsWhite}, {GsYellow, GsBlack}, {GsGreen, GsWhite},
	{GsOrange, GsBlack}, {GsWhite, GsRed}, {GsPurple, GsWhite}, {GsCyan, GsBlack}}

// GsWidths are the widths a picture is kept at.
var GsWidths = []int{2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20, 22, 25, 28, 31, 35, 39, 44, 49, 55, 62, 72}

const (
	GsOwnW     = 72 // the player's own car
	GsOwnH     = 28
	GsOwnX     = (GsW - GsOwnW) / 2
	GsThings   = 92 // things beside the road are drawn out to this row
	GsLook     = 10 // ...and only the first so many from the eye's slice on are looked at
	GsNoDash   = 44 // on the rows the player's car stands on there is no dash while the road's middle is this near the screen's
	gsLineAsp  = 5.0 / 6
	gsTreeTall = 4.4
	GsEven     = 16 // a car this wide or wider, and every thing, begins on an even pixel
)

// GsOwnRow is the row the player's car stands on.
var GsOwnRow = sort.Search(GsN, func(k int) bool { return int(GsView.Z[k]) >= road.OwnUnits })

// GsPic is a picture: on each of its lines pixels L up to R, all of them
// painted (nothing is seen through a picture).
type GsPic struct {
	W, H int
	L, R []int
	Pix  []uint8
}

// At is its pixel, 0 if it has none there.
func (p *GsPic) At(x, y int) uint8 {
	if x < p.L[y] || x >= p.R[y] {
		return 0
	}
	return p.Pix[y*p.W+x]
}

func gsInk(cl uint8, x, y int) uint8 {
	switch cl {
	case CTyre, CText:
		return GsBlack
	case CDark, CShadow:
		return GsDark
	case CPost:
		return GsGrey
	case CLight, CKerbA:
		return GsRed
	case CBoardY:
		return GsYellow
	case CBoardB:
		return GsBlue
	case CLeaf:
		return GsGreen
	case CLeaf2: // a darker green: every other pixel
		if (x+y)&1 == 0 {
			return GsGreen
		}
		return GsBlack
	case CTrunk:
		return GsDark
	case CWing:
		return GsWing
	}
	if cl >= CBody {
		return GsBody
	}
	return GsWhite
}

// gsPicture is a drawing in the chip's colours, its holes filled: what is
// behind them is what is likely to be.
func gsPicture(sp *Sprite, hole uint8) *GsPic {
	p := &GsPic{W: sp.W, H: sp.H, L: make([]int, sp.H), R: make([]int, sp.H), Pix: make([]uint8, sp.W*sp.H)}
	for y := 0; y < sp.H; y++ {
		p.L[y] = sp.W
		for x := 0; x < sp.W; x++ {
			if cl := sp.Pix[y*sp.W+x]; cl != CNone {
				p.L[y] = min(p.L[y], x)
				p.R[y] = x + 1
				p.Pix[y*sp.W+x] = gsInk(cl, x, y)
			}
		}
		for x := p.L[y]; x < p.R[y]; x++ {
			if p.Pix[y*sp.W+x] == 0 {
				p.Pix[y*sp.W+x] = hole
			}
		}
		if p.R[y] == 0 { // a post too thin for this size: a pixel of it
			p.L[y], p.R[y] = sp.W/2, sp.W/2+1
			p.Pix[y*sp.W+sp.W/2] = GsGrey
		}
	}
	return p
}

// gsDrawing is a kind's drawing, how wide it is where the player's car is
// GsOwnW, and the widest it is shown.
func gsDrawing(kind int) (d *Drawing, own float64, most int) {
	const perM = GsOwnW / 2.5 / 1.25 // (cars are a quarter larger than life)
	most = 55
	switch kind {
	case GsCar:
		return CarArt(0, 0, 0, true), GsOwnW, 62
	case GsTree: // (cut down, so that no top is over the horizon)
		t := TreeArt()
		d = &Drawing{half: t.half, tall: gsTreeTall}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*gsTreeTall/t.tall, s.y1*gsTreeTall/t.tall
			d.shapes = append(d.shapes, s)
		}
		most = 55
	case GsPost:
		d, most = PostArt(), 10
	case GsSign, GsSign1, GsSign2:
		d, most = SignArt([]uint8{CBoardY, CBoardB, CBoardW}[kind-GsSign]), 44
	default:
		d, most = ArrowArt(), 44
	}
	return d, 2 * d.half * perM, most
}

var gsPics [GsKinds][]*GsPic

// GsPicOf is a kind's picture at width GsWidths[wi] (nil: it is never so
// wide).
func GsPicOf(kind, wi int) *GsPic {
	if gsPics[kind] == nil {
		gsPics[kind] = make([]*GsPic, len(GsWidths))
		d, _, most := gsDrawing(kind)
		for n, w := range GsWidths {
			if w > most {
				break
			}
			h := max(1, int(math.Round(d.tall*float64(w)/(2*d.half)*gsLineAsp)))
			sp := d.Raster(float64(w)/(2*d.half), float64(h)/d.tall)
			hole := uint8(GsGround)
			switch kind {
			case GsCar:
				hole = GsTar
			case GsSign:
				letters(sp, "FUJI", CBoardY)
			case GsSign1:
				letters(sp, "TNFS", CBoardB)
				sp = sp.Map(func(cl uint8) uint8 { // (white on blue)
					if cl == CText {
						return CBoardW
					}
					return cl
				})
			case GsSign2:
				letters(sp, "SIO", CBoardW)
			case GsArrowL:
				sp = sp.Flip()
			}
			gsPics[kind][n] = gsPicture(sp, hole)
		}
	}
	return gsPics[kind][wi]
}

// GsOwn is the player's own car: straight (0), steered right (1) or left
// (-1), its tyres in one of two turns.
func GsOwn(steer, turn int) *GsPic {
	art := CarArt(0, steer, turn, true)
	return gsPicture(art.Raster(GsOwnW/(2*art.half), GsOwnH/art.tall), GsTar)
}

// GsWidth is which of GsWidths a kind is on road row r (-1: too small to
// draw): the nearest to its true width there.
func GsWidth(kind, r int) int {
	_, own, most := gsDrawing(kind)
	want := own * float64(GsCut(r).HW) / float64(GsCut(GsOwnRow).HW)
	if want < 1.5 {
		return -1
	}
	best := -1
	for n, w := range GsWidths {
		if w <= most && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(GsWidths[best])-want)) {
			best = n
		}
	}
	return best
}

// GsObj is a picture on the road: its left edge, and the row its foot is
// on.
type GsObj struct {
	Kind, WI, X, Row int
	Livery           int
}

// gsWord is which of the circuit's words a sign has, as a client knows it
// (track.Blob); 0 if it has none.
func gsWord(t *track.Track, text string) int {
	var words []string
	for _, th := range t.Things {
		if th.Text == "" {
			continue
		}
		n := 0
		for n < len(words) && words[n] != th.Text {
			n++
		}
		if n == len(words) {
			words = append(words, th.Text)
		}
		if th.Text == text {
			return n
		}
	}
	return 0
}

// GsObjs is what stands on the road, the farthest first (of two on a row,
// the things first, then the cars in their order).
func GsObjs(sc *Scene) []GsObj {
	t, v, st := sc.St.Track, sc.V, sc.St
	var out []GsObj
	place := func(slice int, frac uint8, lat, kind, livery, most int) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[most]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		wi := GsWidth(kind, r)
		if wi < 0 {
			return
		}
		w := GsWidths[wi]
		x := GsMid(&sc.Rows[r]) + (lat*GsCut(r).HW)>>6 - w/2
		if kind != GsCar || w >= GsEven {
			x &^= 1
		}
		if x <= -w || x >= GsW {
			return
		}
		if kind == GsCar { // (one that hides another but for a sliver: the nearer alone is drawn)
			for n := 0; n < len(out); {
				o := out[n]
				if dx := o.X>>1 - x>>1; o.Kind == GsCar && max(dx, -dx) <= (w+8)>>4 {
					if o.Row == r-1 {
						return
					}
					if o.Row == r || o.Row == r+1 {
						out = slices.Delete(out, n, n+1)
						continue
					}
				}
				n++
			}
		}
		n := len(out) // (after every one on its row or a farther)
		for n > 0 && out[n-1].Row < r {
			n--
		}
		out = slices.Insert(out, n, GsObj{kind, wi, x, r, livery})
	}
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	for n := 0; n < min(len(t.Things), GsLook); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if dz > int(v.Z[GsThings]) { // (out of sight: and so is every one after it)
			break
		}
		if dz < 0 {
			continue
		}
		kind := -1
		switch th.Kind {
		case track.KSign:
			kind = GsSign + gsWord(t, th.Text)%3
		case track.KTree:
			kind = GsTree
		case track.KPost:
			kind = GsPost
		case track.KArrow:
			kind = GsArrow
			if th.Flip {
				kind = GsArrowL
			}
		}
		if kind >= 0 {
			place(th.Slice, 0, int(th.Side)*track.ThingLat(th.Kind), kind, 0, GsThings)
		}
	}
	for _, c := range st.Cars {
		place(c.Slice, c.Frac, c.Lat, GsCar, c.Livery&7, v.N-1)
	}
	return out
}

// ---- the screen -------------------------------------------------------------

// GsScreen is the screen: a colour a pixel, a palette a line.
type GsScreen struct {
	Pix [GsH][GsW]uint8
	Pal [GsH]uint8
}

// put writes a picture over it. (A byte is two pixels: where a picture
// begins on the second of them, the first is written as no change, so if
// there was one there it is lost.)
func (s *GsScreen) put(p *GsPic, x, y int, livery [2]uint8) {
	for j := 0; j < p.H; j++ {
		if y+j < 0 || y+j >= GsH || p.L[j] == p.R[j] {
			continue
		}
		line := &s.Pix[y+j]
		if l := x + p.L[j]; l&1 == 1 && l > 2 && l < GsW {
			line[l-1] = line[l-2]
		}
		for i := p.L[j]; i < p.R[j]; i++ {
			if x+i < 0 || x+i >= GsW {
				continue
			}
			ink := p.Pix[j*p.W+i]
			if ink >= GsBody {
				ink = livery[ink-GsBody]
			}
			line[x+i] = ink
		}
	}
}

// GsPicture is the screen for a scene, without the words.
func GsPicture(sc *Scene) *GsScreen {
	s := new(GsScreen)
	dusk := sc.St.Track.Theme == "dusk"
	for y := 0; y < GsRoad; y++ {
		s.Pal[y] = uint8(GsPalSky + y*GsSkies/GsRoad)
		for x := 0; x < GsW; x++ {
			s.Pix[y][x] = GsSkyAt(x, y, sc.Head, dusk)
		}
	}
	for y := GsRoad; y < GsH; y++ {
		k := GsH - 1 - y
		r := &sc.Rows[k]
		s.Pal[y] = uint8(GsZone(r))
		mid := GsMid(r)
		left, dash, right := GsChanges(k)
		if k >= GsOwnRow && k < GsOwnRow+GsOwnH && mid > GsW/2-GsNoDash && mid < GsW/2+GsNoDash {
			dash = nil
		}
		ink, at := uint8(GsGround), 0
		paint := func(to int, next uint8) {
			for ; at < min(to, GsW); at++ {
				s.Pix[y][at] = ink
			}
			ink = next
		}
		for _, g := range [][]GsChange{left, dash, right} {
			for _, c := range g {
				paint(mid+c.At, c.Ink)
			}
		}
		paint(GsW, 0)
	}
	for _, o := range GsObjs(sc) {
		p := GsPicOf(o.Kind, o.WI)
		s.put(p, o.X, GsH-o.Row-p.H, GsLivery[o.Livery])
	}
	turn := 0
	if sc.St.Speed > 0 {
		turn = sc.St.Tick / 2 & 1
	}
	s.put(GsOwn(sc.St.Me.Steer, turn), GsOwnX, GsH-GsOwnRow-GsOwnH, GsLivery[sc.St.Me.Livery&7])
	return s
}

// GsPalettes is the chip's sixteen palettes for a theme, in its 4096
// colours.
func GsPalettes(th *Theme) (out [16][16]uint32) {
	four := func(v uint32) uint32 { return pal.Four4(v) }
	fixed := [16]uint32{GsWhite: 0xF0F0F0, GsBlack: 0x101010, GsDark: 0x404040, GsGrey: 0x989898, GsRed: 0xE02828, GsBlue: 0x2868E8,
		GsYellow: 0xF0D020, GsGreen: 0x209030, GsOrange: 0xF08020, GsPurple: 0xA848D8, GsCyan: 0x20C0D0}
	for n := range out {
		for c := GsWhite; c < 16; c++ {
			out[n][c] = four(fixed[c])
		}
		out[n][GsFill] = four(0)
		switch {
		case n < GsPalLine:
			band := uint8(n >> 2)
			out[n][GsGround], out[n][GsTar] = four(th.RGB[CGrassA+band]), four(th.RGB[CRoadA+band])
			out[n][GsKerb] = four(th.RGB[CKerbA+uint8(n&1)])
			out[n][GsDash] = four(th.RGB[CLine])
			if n&2 != 0 {
				out[n][GsDash] = out[n][GsTar]
			}
		case n == GsPalLine:
			white := four(th.RGB[CLine])
			out[n][GsGround], out[n][GsKerb], out[n][GsTar], out[n][GsDash] = four(th.RGB[CGrassA]), white, white, white
		default:
			out[n][GsGround] = four(gsSky(th, n-GsPalSky))
			out[n][GsKerb], out[n][GsTar], out[n][GsDash] = four(th.RGB[CFar]), four(th.RGB[CFar2]), four(th.RGB[CSun])
		}
	}
	return
}

// gsSky is one of the sky's shades, through the theme's four.
func gsSky(th *Theme, n int) uint32 {
	at := n * 3 * 256 / (GsSkies - 1)
	k := min(2, at/256)
	a, b, f := th.RGB[CSky0+uint8(k)], th.RGB[CSky0+uint8(k)+1], at-k*256
	mix := func(shift uint) uint32 {
		p, q := int(a>>shift&255), int(b>>shift&255)
		return uint32(p+(q-p)*f/256) << shift
	}
	return mix(16) | mix(8) | mix(0)
}

// The words: two rows of forty letters over the sky, on lines GsWordY and
// GsWordY + GsWordP.
const (
	GsWordY = 1
	GsWordP = 9
)

// GsGlyph is a letter of the words, its shadow in its own cell: 0 the sky,
// 1 the letter, 2 the shadow.
func GsGlyph(ch byte) (out [8][8]uint8) {
	for j := range out {
		for i := range out[j] {
			if Font8.Glyph(ch, j)>>(7-i)&1 != 0 {
				out[j][i] = 1
				if i < 7 && j < 7 && Font8.Glyph(ch, j+1)>>(6-i)&1 == 0 {
					out[j+1][i+1] = 2
				}
			}
		}
	}
	for j := range out { // (a shadow under a letter's dot is the dot's)
		for i := range out[j] {
			if Font8.Glyph(ch, j)>>(7-i)&1 != 0 {
				out[j][i] = 1
			}
		}
	}
	return
}

// Words writes them.
func (s *GsScreen) Words(st *State) {
	put := func(row, col int, text string, ink uint8) {
		for n := 0; n < len(text); n++ {
			g := GsGlyph(text[n])
			for j := 0; j < 8; j++ {
				for i := 0; i < 8; i++ {
					s.Pix[GsWordY+row*GsWordP+j][(col+n)*8+i] = [3]uint8{GsGround, ink, GsBlack}[g[j][i]]
				}
			}
		}
	}
	box := func(x, w, y0, y1 int, ink uint8) {
		for y := y0; y < y1; y++ {
			for i := 0; i < w; i++ {
				s.Pix[y][x+i] = ink
			}
		}
	}
	lap := fmt.Sprintf("LAP %d/%d", st.Lap, st.Laps)
	if st.Qualify {
		lap = "QUALIFYING"
	}
	put(0, 1, lap, GsWhite)
	put(0, 14, "TIME "+Clock(st.Time, false), GsYellow)
	place := fmt.Sprintf("%s/%d", Ordinal(st.Place), st.Of)
	put(0, 39-len(place), place, GsWhite)
	put(1, 1, fmt.Sprintf("%3d KM/H", st.Speed), GsWhite)
	put(1, 33, fmt.Sprintf("GEAR %d", st.Gear), GsWhite)
	y := GsWordY + GsWordP
	if st.Lit > 0 {
		for n := 0; n < 5; n++ {
			ink := uint8(GsDark)
			if st.Lit == 6 {
				ink = GsGreen
			} else if n < st.Lit {
				ink = GsRed
			}
			box(137+n*8, 6, y, y+7, ink)
		}
		return
	}
	for n := 0; n < 12; n++ {
		ink := uint8(GsDark)
		if n*100 < st.Revs*12 {
			ink = GsWhite
			if n >= 10 {
				ink = GsRed
			}
		}
		box(136+n*4, 2, y+1, y+6, ink)
	}
}

// Image is the screen as the monitor shows it.
func (s *GsScreen) Image(th *Theme) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, GsW, GsH))
	pals := GsPalettes(th)
	for y := 0; y < GsH; y++ {
		for x := 0; x < GsW; x++ {
			v := pals[s.Pal[y]][s.Pix[y][x]]
			n := (y*GsW + x) * 4
			img.Pix[n], img.Pix[n+1], img.Pix[n+2], img.Pix[n+3] = uint8(v>>16), uint8(v>>8), uint8(v), 255
		}
	}
	return img
}

func init() {
	add(&Machine{
		Name: "a2gs", Title: "Apple IIgs", W: GsW, H: GsH, Aspect: gsLineAsp, FPS: 60,
		Note: "Super Hi-Res in fill mode: a line of road is the eight places where its colour changes, and the chip fills between them. A palette a line gives each band its shades. " +
			"Hills and clouds are changes too. Cars and signs are written by the program in sixteen colours. Sixty pictures a second on a steady road, thirty where all of it turns at once.",
		Draw: func(st *State) *image.RGBA {
			s := GsPicture(Build(GsView, st, GsH-1, 0))
			s.Words(st)
			return s.Image(ThemeOf(st.Track.Theme))
		},
	})
}
