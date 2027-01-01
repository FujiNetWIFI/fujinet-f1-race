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

// The Master System, as its client draws it (src/sms): the picture the
// client is held to, pixel for pixel.
//
// The tile map has a straight road, drawn once: 96 lines of it, each a row
// of the road at its own width, the road's middle at pixel 128. The chip
// shows a line of the map on the same line of the screen, slid sideways by
// a register it reads once a line: a timed loop writes the slide for every
// line from the horizon down, so a row of road is one line. The ground's
// band, the kerb's colour, the dash and the road's own colour are four
// colours of the palette, three of them written every second line while
// the beam is off the picture.
//
// The map is as wide as the screen and comes round: what is slid off one
// side would come back on the other. So the left eight pixels are masked
// (the chip does that), and where the road would come back its tiles are
// written as ground: a tile is eight pixels square, so tiles are cut for
// eight lines at a time, from the slides of the first and the last of
// them. Where the eight lines' slides differ, a strip beside the mask, as
// wide as the difference at most, is ground where it should be road or
// road where it should be ground. (Two maps, one for each four lines of a
// row of tiles, would halve the strip: the program has not the time to
// work out twice as many cuts sixty times a second.)
//
// Over the road: the sky in three blues, hills in two ranges, clouds, all
// slid with the heading; and the words on two rows of tiles that stay
// where they are. Cars and the things beside the road are sprites, 8 by
// 16, sixteen colours between them, the player's own first, then the
// nearest first: the chip shows eight on a line, so a picture that would
// make a ninth on any of its lines is left out whole.

const (
	SmsW       = 256
	SmsH       = 192
	SmsMask    = 8  // the left pixels the chip hides
	SmsSky2    = 40 // the sky's second blue begins here, and its third
	SmsSky3    = 64
	SmsRoad    = 96 // the road's first line
	SmsN       = 96 // rows of road, a line each
	SmsGroup   = 8  // lines a row of tiles is: what is cut is cut for all of them
	SmsHills   = 24 // lines of hills over the road
	SmsCloudY  = 44 // the clouds' first line
	SmsOwnW    = 32 // the player's own car
	SmsOwnH    = 21
	SmsOwnX    = (SmsW - SmsOwnW) / 2
	SmsOwnFoot = 183 // its foot's line: a line under its row's, so that its two rows of sprites are two bands of eight lines each, and a car just in front has room in them
	SmsCars    = 4   // the other cars shown: the nearest four
	SmsOnLine  = 8   // sprites the chip shows on a line
	SmsSAT     = 64  // ...and in all
	SmsThings  = 88  // things beside the road are drawn out to this row
	SmsLook    = 8   // ...and only the first so many from the eye's slice on are looked at
	SmsFar     = 85  // rows from here up have no bands, no white kerbs and no dashes: plain colours (the program has not the time for six more half slices a frame)
	SmsSprH    = 48  // a picture is no taller than this: three sprites
)

// SmsView is its road: whole pixels of width, and sums a Z80 does in
// bytes. The half width is the one that makes a step across the road lean
// the rows 5/256 of a pixel each, exactly.
var SmsView = road.NewView(SmsW, SmsN, 119.375, 1.15, false).Stepped(1).Coarse()

// SmsCut is row k of the road: half its width, its kerb, its edge line and
// its dash, pixels.
func SmsCut(k int) A7Cut { return a7Cut(int(SmsView.HW[k] >> 8)) }

// The inks of a line of the map's road.
const (
	SmsInkRoad = iota
	SmsInkGround
	SmsInkKerb
	SmsInkWhite // the line along each edge
	SmsInkDash
)

// SmsSource is the map's line of row k, the road's middle at 128. (On the
// nearest rows the kerbs' outer pixels are past the map's ends: they are
// not there.)
func SmsSource(k int) (out [SmsW]uint8) {
	c := SmsCut(k)
	for x := range out {
		switch d := x - (SmsW/2 - c.HW); {
		case d >= -c.Kerb && d < 0, d >= 2*c.HW && d < 2*c.HW+c.Kerb:
			out[x] = SmsInkKerb
		case d < 0 || d >= 2*c.HW:
			out[x] = SmsInkGround
		case d < c.Edge || d >= 2*c.HW-c.Edge:
			out[x] = SmsInkWhite
		case c.Dash > 0 && d >= c.HW-c.Dash/2 && d < c.HW-c.Dash/2+c.Dash:
			out[x] = SmsInkDash
		}
	}
	return
}

// SmsSlide is how far row k's line of the map is slid: the pixel its
// road's middle is at, less 128. The chip has its low byte.
func SmsSlide(sc *Scene, k int) int {
	left, _ := sc.Rows[k].Edges()
	return left + SmsCut(k).HW - SmsW/2
}

// smsCount is how many columns of tiles a line's slide would cut, and from
// which side: the left if the road is slid left.
func smsCount(d int) (n int, left bool) {
	switch page := d >> 8; {
	case page == 0:
		return d & 255 >> 3, false
	case page == -1:
		return 32 - d&255>>3, true
	case page > 0:
		return 32, false
	}
	return 32, true
}

// SmsCuts is the columns of tiles that are ground in each row of tiles'
// eight lines, the top group first: so many from the left, so many from the
// right. They are made from the group's first and last lines: if either is
// slid left, the larger of what those would cut from the left; if not, the
// smaller of what the two would cut from the right.
func SmsCuts(sc *Scene) (out [SmsN / SmsGroup][2]int) {
	for g := range out {
		top := SmsN - 1 - SmsGroup*g // the row on the group's first line
		na, la := smsCount(SmsSlide(sc, top))
		nb, lb := smsCount(SmsSlide(sc, top-SmsGroup+1))
		switch {
		case la && lb:
			out[g][0] = max(na, nb)
		case la:
			out[g][0] = na
		case lb:
			out[g][0] = nb
		default:
			out[g][1] = min(na, nb)
		}
	}
	return
}

// SmsInks is the class of each of the road's four changing inks (the
// ground, the kerb, the dash, the road) on each of its lines, the top
// first. The client writes them before every odd line, for that line and
// the one after, as the zone of the second has them; and only three that
// are side by side in the palette at a time: the first three, or the last
// three when the road's own colour has to change (the line across it is
// the road, the dash and the kerbs' line all white), and then the ground
// waits a turn. Each frame begins with the first ground and a grey road.
// The farthest rows (SmsFar and up: eleven lines) are plain: the first
// ground, a red kerb, no dash.
func SmsInks(sc *Scene) (out [SmsN][4]uint8) {
	now := [4]uint8{CGrassA, CKerbA, CRoadA, CRoadA}
	for y := SmsRoad - 1; y < SmsH; y += 2 {
		k := SmsH - 1 - min(y+1, SmsH-1)
		r := sc.Rows[k]
		z := AtariZone(r.Slice, r.Frac)
		want := [4]uint8{CGrassA + uint8(z.Band), CKerbA, CRoadA, CRoadA}
		if z.Kerb == 1 {
			want[1] = CKerbB
		}
		if z.Dash {
			want[2] = CLine
		}
		if z.Line {
			want[2], want[3] = CLine, CLine
		}
		if k >= SmsFar {
			want = [4]uint8{CGrassA, CKerbA, CRoadA, CRoadA}
		}
		if want[3] != now[3] {
			now[1], now[2], now[3] = want[1], want[2], want[3]
		} else {
			now[0], now[1], now[2] = want[0], want[1], want[2]
		}
		for l := y; l <= y+1; l++ {
			if l >= SmsRoad && l < SmsH {
				out[l-SmsRoad] = now
			}
		}
	}
	return
}

// SmsHillAt is which range of hills (0: sky) is on line y at pixel x of
// the backdrop, which comes round every 256.
func SmsHillAt(x, y int) int {
	up := SmsRoad - y
	switch {
	case up > SmsHills || up <= 0:
		return 0
	case up <= int(atFar(1, x&(AtBack-1))*SmsHills+0.5):
		return 2
	case up <= int(atFar(0, x&(AtBack-1))*SmsHills+0.5):
		return 1
	}
	return 0
}

// SmsSkyAt is the class of the backdrop at its pixel x on line y (the
// lines under the words to the road).
func SmsSkyAt(x, y int) uint8 {
	x &= AtBack - 1
	switch SmsHillAt(x, y) {
	case 1:
		return CFar
	case 2:
		return CFar2
	}
	if j := y - SmsCloudY; j >= 0 && j < AtCloudN && smsClouds[j][x] != 0 {
		return CCloud
	}
	switch {
	case y >= SmsSky3:
		return CSky3
	case y >= SmsSky2:
		return CSky2
	}
	return CSky1
}

var smsClouds = AtariClouds()

// ---- the pictures -----------------------------------------------------------

// SmsPic is a picture: H lines of W pixels, a class each (CNone: clear). A
// car's body is CBody and its second colour CWing, whoever's it is.
type SmsPic struct {
	W, H int
	Pix  []uint8
}

// smsClass is the class a drawing's class is painted as: the sprites have
// fifteen colours between them.
func smsClass(cl uint8) uint8 {
	switch {
	case cl >= CBody:
		return CBody
	case cl == CLeaf2:
		return CLeaf
	case cl == CTrunk, cl == CPost, cl == CShadow:
		return CDark
	case cl == CText:
		return CTyre
	case cl == CHelmet, cl == CKerbB, cl == CBoardW, cl == CBoardY, cl == CBoardB:
		return CLine
	case cl == CKerbA:
		return CLight
	}
	return cl
}

// smsDrawing is a kind's drawing, how wide it is where the player's car is
// 32 pixels, and the widest it is shown.
func smsDrawing(kind int) (d *Drawing, at32 float64, most int) {
	const perM = SmsOwnW / 2.5 // a car is 2.5 m wide
	switch kind {
	case A7Car:
		return CarArt(0, 0, 0, false), SmsOwnW, 32
	case A7Tree: // (five metres)
		t := TreeArt()
		d = &Drawing{half: t.half, tall: 5}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*5/t.tall, s.y1*5/t.tall
			d.shapes = append(d.shapes, s)
		}
		return d, 2 * d.half * perM, 16
	case A7Post:
		d = PostArt()
		return d, 2 * d.half * perM, 8
	case A7Sign:
		d = SignArt(CBoardW)
		return d, 2 * d.half * perM, 16
	}
	d = ArrowArt()
	return d, 2 * d.half * perM, 16
}

// smsWide is whether a kind's pictures are kept at a width. A car's are at
// all of them: its tiles are loaded as it needs them. The things' tiles
// are all in the chip's memory at once, so they have fewer: not the odd
// widths under eight, nor fourteen.
func smsWide(kind, w int) bool { return kind == A7Car || nesWide(w) }

var smsPics [A7Kinds][]*SmsPic

// SmsPicOf is a kind's picture at width AtWidths[wi] (nil: it is never so
// wide).
func SmsPicOf(kind, wi int) *SmsPic {
	if smsPics[kind] == nil {
		smsPics[kind] = make([]*SmsPic, len(AtWidths))
		from := kind
		if kind == A7ArrowL { // (the arrow, turned over: the chip cannot)
			from = A7Arrow
		}
		d, _, most := smsDrawing(from)
		linesPerM := SmsOwnH / 1.16 * 2.5 / SmsOwnW
		for n, w := range AtWidths {
			if w > most {
				break
			}
			if !smsWide(kind, w) {
				continue
			}
			h := min(SmsSprH, max(1, int(math.Round(d.tall*linesPerM*float64(w)/(2*d.half)))))
			if kind == A7Car {
				h = max(1, (SmsOwnH*w+SmsOwnW/2)/SmsOwnW)
			}
			sp := d.Raster(float64(w)/(2*d.half), float64(h)/d.tall)
			if kind == A7Sign {
				letters(sp, "GO", CBoardW)
			}
			if kind == A7ArrowL {
				sp = sp.Flip()
			}
			p := &SmsPic{W: w, H: h, Pix: make([]uint8, w*h)}
			for i, cl := range sp.Pix {
				p.Pix[i] = smsClass(cl)
			}
			smsPics[kind][n] = p
		}
	}
	return smsPics[kind][wi]
}

// SmsOwnRow is the row the player's car stands on.
var SmsOwnRow = sort.Search(SmsN, func(k int) bool { return int(SmsView.Z[k]) >= road.OwnUnits })

func smsRef() int { return SmsCut(SmsOwnRow).HW }

// SmsWidth is which of AtWidths a kind is on road row r (-1: too small to
// draw): the nearest to its true width there.
func SmsWidth(kind, r int) int {
	_, at32, most := smsDrawing(kind)
	want := at32 * float64(SmsCut(r).HW) / float64(smsRef())
	if want < 0.5 {
		return -1
	}
	best := -1
	for n, w := range AtWidths {
		if w <= most && smsWide(kind, w) && (best < 0 || math.Abs(float64(w)-want) < math.Abs(float64(AtWidths[best])-want)) {
			best = n
		}
	}
	return best
}

// SmsOwn is the player's own car: straight (0), steered right (1) or left
// (-1).
func SmsOwn(steer int) *SmsPic {
	art := CarArt(0, steer, 0, false)
	sp := art.Raster(SmsOwnW/(2*art.half), float64(SmsOwnH)/art.tall)
	p := &SmsPic{W: sp.W, H: sp.H, Pix: make([]uint8, len(sp.Pix))}
	for i, cl := range sp.Pix {
		p.Pix[i] = smsClass(cl)
	}
	return p
}

// SmsWing is the class a livery's second colour is nearest: white, black
// or the first livery's red.
func SmsWing(livery int) uint8 {
	switch Wings[livery&7] {
	case 0xF0F0F0:
		return CLine
	case 0x202020:
		return CTyre
	}
	return CBody
}

// SmsCell is one sprite: eight pixels by sixteen lines of a picture.
type SmsCell struct {
	X, Y   int // its left edge and top line on the screen
	Pic    *SmsPic
	PX, PY int   // the picture's pixel at its top left (PY may be under 0: the picture's top is lower)
	Body   uint8 // what CBody and CWing are painted as
	Wing   uint8
	Slot   int // whose tiles: -1 the player's car, 0-3 another car's, 4 a thing
}

// SmsCells is a picture's sprites, its foot's last line on screen line
// foot and its left edge at x: the top row first, each in the order of the
// picture's own columns; those with nothing in them are none, and so are
// those whose left edge is off the screen.
func SmsCells(p *SmsPic, x, foot int, body, wing uint8, slot int) (rows [][]SmsCell) {
	nr := (p.H + 15) / 16
	for r := 0; r < nr; r++ {
		var row []SmsCell
		for cx := 0; 8*cx < p.W; cx++ {
			c := SmsCell{X: x + 8*cx, Y: foot + 1 - 16*(nr-r), Pic: p, PX: 8 * cx, PY: p.H - 16*(nr-r), Body: body, Wing: wing, Slot: slot}
			if !c.Any() || c.X < 0 || c.X >= SmsW {
				continue
			}
			row = append(row, c)
		}
		rows = append(rows, row)
	}
	return
}

// At is the class of the cell's pixel i across on its line j, as the
// picture has it.
func (c *SmsCell) At(i, j int) uint8 {
	x, y := c.PX+i, c.PY+j
	if x >= c.Pic.W || y < 0 || y >= c.Pic.H {
		return 0
	}
	return c.Pic.Pix[y*c.Pic.W+x]
}

// Any is whether the cell has anything in it.
func (c *SmsCell) Any() bool {
	for j := 0; j < 16; j++ {
		for i := 0; i < 8; i++ {
			if c.At(i, j) != 0 {
				return true
			}
		}
	}
	return false
}

// SmsObj is a picture on the road.
type SmsObj struct {
	Kind, WI, X, Row int
	Body, Wing       uint8
	Slot             int
}

// SmsSprites is the frame's sprites in the order the chip has them, the
// first in front: the player's car, the other cars from the nearest, the
// things beside the road from the nearest. A picture goes in whole or not
// at all: not if a band of the screen it has lines in would have more than
// eight sprites, or the chip's table more than 64.
func SmsSprites(sc *Scene) []SmsCell {
	t, v, st := sc.St.Track, sc.V, sc.St
	var out []SmsCell
	var count [SmsH/8 + 3]int
	add := func(rows [][]SmsCell) {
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
			if with[b] += own[b]; own[b] > 0 && with[b] > SmsOnLine {
				return
			}
		}
		if len(out)+n > SmsSAT {
			return
		}
		count = with
		for _, row := range rows {
			out = append(out, row...)
		}
	}
	foot := func(r int) int { return SmsH - 1 - r }
	add(SmsCells(SmsOwn(st.Me.Steer), SmsOwnX, SmsOwnFoot, CBody+uint8(st.Me.Livery&7), SmsWing(st.Me.Livery), -1))

	place := func(list *[]SmsObj, slice int, frac uint8, lat, kind int, o SmsObj, most int) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[most]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		wi := SmsWidth(kind, r)
		if wi < 0 {
			return
		}
		hw, w := SmsCut(r).HW, AtWidths[wi]
		x := SmsSlide(sc, r) + SmsW/2 + (lat*hw)>>6 - w/2
		if x <= -w || x >= SmsW {
			return
		}
		o.Kind, o.WI, o.X, o.Row = kind, wi, x, r
		*list = append(*list, o)
	}
	put := func(list []SmsObj) {
		sort.SliceStable(list, func(a, b int) bool { return list[a].Row < list[b].Row })
		for _, o := range list {
			add(SmsCells(SmsPicOf(o.Kind, o.WI), o.X, foot(o.Row), o.Body, o.Wing, o.Slot))
		}
	}
	// the others: the nearest four as the server lists them, a slot of
	// tiles and two colours each
	var cars []SmsObj
	for n, c := range st.Cars {
		if n == SmsCars {
			break
		}
		place(&cars, c.Slice, c.Frac, c.Lat, A7Car, SmsObj{Body: CBody + uint8(c.Livery&7), Wing: SmsWing(c.Livery), Slot: n}, v.N-1)
	}
	put(cars)
	// The things, from the first at or past the eye's slice, in the order
	// of their slices, round the lap's end: SmsLook of them at most.
	var things []SmsObj
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	for n := 0; n < min(len(t.Things), SmsLook); n++ {
		th := t.Things[(first+n)%len(t.Things)]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if dz > int(v.Z[SmsThings]) { // (out of sight: and so is every one after it)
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
			place(&things, th.Slice, 0, lat, kind, SmsObj{Slot: 4}, SmsThings)
		}
	}
	put(things)
	return out
}

// SmsField paints the chip's 192 lines as the client makes them, in
// classes, but for the words (their lines are the bar they stand on).
func SmsField(c *Canvas, sc *Scene) {
	SmsBack(c, sc)
	cells := SmsSprites(sc)
	for y := 0; y < SmsH; y++ {
		var on []*SmsCell
		for n := range cells {
			if cl := &cells[n]; y >= cl.Y && y < cl.Y+16 && len(on) < SmsOnLine {
				on = append(on, cl)
			}
		}
		for n := len(on) - 1; n >= 0; n-- {
			cl := on[n]
			for i := 0; i < 8; i++ {
				switch ink := cl.At(i, y-cl.Y); ink {
				case CNone:
				case CBody:
					c.Set(cl.X+i, y, cl.Body)
				case CWing:
					c.Set(cl.X+i, y, cl.Wing)
				default:
					c.Set(cl.X+i, y, ink)
				}
			}
		}
	}
	smsMask(c)
}

// smsMask hides the left pixels, under the words too.
func smsMask(c *Canvas) {
	for y := 0; y < SmsH; y++ {
		for x := 0; x < SmsMask; x++ {
			c.Set(x, y, CHudBg)
		}
	}
}

// SmsBack is the background alone: the words' bar, the sky and the road.
func SmsBack(c *Canvas, sc *Scene) {
	shift := AtariShift(sc.Head)
	for y := 0; y < SmsRoad; y++ {
		for x := 0; x < SmsW; x++ {
			if y < 16 {
				c.Set(x, y, CHudBg)
			} else {
				c.Set(x, y, SmsSkyAt(x+shift, y))
			}
		}
	}
	inks, cuts := SmsInks(sc), SmsCuts(sc)
	for y := SmsRoad; y < SmsH; y++ {
		k := SmsH - 1 - y
		src := SmsSource(k)
		d := SmsSlide(sc, k)
		cut := cuts[(y-SmsRoad)/SmsGroup]
		ink := inks[y-SmsRoad]
		for x := 0; x < SmsW; x++ {
			m := (x - d) & 255
			cl := ink[0]
			if col := m >> 3; col >= cut[0] && col < 32-cut[1] {
				switch src[m] {
				case SmsInkRoad:
					cl = ink[3]
				case SmsInkKerb:
					cl = ink[1]
				case SmsInkWhite:
					cl = CLine
				case SmsInkDash:
					cl = ink[2]
				}
			}
			c.Set(x, y, cl)
		}
	}
	smsMask(c)
}

// SmsWordsOn writes the words as the client has them: two rows of tiles on
// a black bar, white; the lamps between while they count, red or grey.
func SmsWordsOn(c *Canvas, st *State) {
	put := func(row, col int, s string) { c.Text(Font8, col*8, 8*row, s, CHudFg, CNone, 1, 1) }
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
			c.Rect(8*(14+n), 8, 8*(14+n)+6, 8+6, cl)
		}
	}
}

// SmsColours is a theme in the chip's 64 colours, a class each.
func SmsColours(th *Theme) (class [NClasses]uint8) {
	for cl, v := range th.RGB {
		class[cl] = uint8(pal.Nearest(pal.Six2[:], v))
	}
	white := class[CLine]
	class[CKerbB], class[CCloud], class[CHelmet], class[CHudFg], class[CBoardW] = white, white, white, white, white
	class[CHudBg], class[CLight], class[CHudDim] = class[CTyre], class[CKerbA], class[CRoadA]
	return
}

func init() {
	add(&Machine{
		Name: "sms", Title: "Sega Master System", W: SmsW, H: SmsH, Aspect: 8.0 / 7, FPS: 60,
		Note: "A straight road in the tile map, a line of it for each row, slid sideways line by line by a timed loop; the ground's band, the kerb and the dash are colour writes while the beam is off the picture, every second line. " +
			"The map comes round, so the left eight pixels are masked and the tiles that would come back are written as ground, a row of tiles at a time: a strip a few pixels wide beside the mask can be wrong. " +
			"Cars and the things beside the road are sprites in fifteen colours, eight to a line: what would make a ninth is left out whole. The nearest four of the other cars, each in its two colours. No hills.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(SmsW, SmsH)
			sc := Build(SmsView, st, SmsH-1, 0)
			SmsField(c, sc)
			SmsWordsOn(c, st)
			class := SmsColours(th)
			var rgb [NClasses]uint32
			for cl, v := range class {
				rgb[cl] = pal.Six2[v]
			}
			return c.Image(&rgb)
		},
	})
}
