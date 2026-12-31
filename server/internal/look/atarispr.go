package look

import (
	"math"
	"os"
	"sort"

	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The Atari's other cars and the things beside its road are players, one
// each, a dot one, two or four colour clocks wide: so a picture is 1 to 8,
// 10 to 16 by twos or 20 to 32 by fours wide, in one colour, and of each
// kind there is one ready-made at every width it is ever shown. A car's
// tyres are two missiles, black, when it has them; a small car far off is
// drawn whole in its colour.
//
// The player's own car is players 1 and 2 (its livery), player 3 (the
// white of its wing and helmet) and missiles 2 and 3 (its tyres), on its
// own lines. Over those lines the same three players are the three
// nearest things that stand on road rows AtFarRow and further (an interrupt
// on row AtFarRow hands them back to the car), and missiles 2 and 3 the
// tyres of the first of them that is a car big enough for tyres. Player 0
// and missiles 0 and 1 are the nearest thing on a row nearer than that: it
// may stand beside the player's car, and where it would be over it the
// car hides its lines. Cars come before things; what is left over is not
// drawn.
const (
	AtFarRow  = 21 // road rows from here up share the car's three players
	AtSprH    = 56 // a picture is no taller than this
	AtThings  = 45 // things beside the road are drawn out to this row (17 slices off: a tree there is 4 clocks wide)
	AtLook    = 8  // ...and only the first so many from the eye's slice on are looked at (a frame has no time for more)
	AtOwnTop  = AtOwnFoot - AtOwnH + 1
	AtOwnLeft = AtOwnX
)

// AtWidths is the widths a picture may be, in colour clocks.
var AtWidths = []int{1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 20, 24, 28, 32}

// The kinds of picture.
const (
	AtKCar    = iota // a car, tyres and all
	AtKBody          // a car without its tyres: they are missiles
	AtKSign          // a board on posts
	AtKTree          // a tree
	AtKPost          // a marker
	AtKArrow         // a board of chevrons that point right
	AtKArrowL        // ...and left
	AtKinds
)

// AtShape is a picture: a byte a line, the left dot its top bit.
type AtShape struct {
	W, Size, Dots, H int
	Lines            []uint8
	Tyre             int // AtKBody: its first line with tyres (H: none)
	TyreL, TyreR     int // ...and where they are from its left edge, colour clocks
}

// atDrawing is a kind's drawing, how wide it is in colour clocks for a
// half width of road of 64 (the row the player's own car stands on, where
// a car is AtOwnW wide), and the widest it is ever shown.
func atDrawing(kind int) (d *Drawing, at64 float64, most int) {
	perM := AtOwnW / 2.5 // a car is 2.5 m wide
	switch kind {
	case AtKCar, AtKBody:
		return CarArt(0, 0, 0, false), AtOwnW, 32
	case AtKSign:
		d = SignArt(CBoardW)
		return d, 2 * d.half * perM, 24
	case AtKTree: // (the tree of the other machines is too tall for 56 lines: this one is 5 m)
		t := TreeArt()
		d = &Drawing{half: t.half, tall: 5}
		for _, s := range t.shapes {
			s.y0, s.y1 = s.y0*5/t.tall, s.y1*5/t.tall
			d.shapes = append(d.shapes, s)
		}
		return d, 2 * d.half * perM, 24
	case AtKPost:
		d = PostArt()
		return d, 2 * d.half * perM, 8
	default:
		d = ArrowArt()
	}
	return d, 2 * d.half * perM, 24
}

var atShapes [AtKinds][]*AtShape

// AtariShape is a kind's picture at width AtWidths[wi] (nil: it is never
// so wide).
func AtariShape(kind, wi int) *AtShape {
	if atShapes[kind] == nil {
		atShapes[kind] = make([]*AtShape, len(AtWidths))
		d, _, most := atDrawing(kind)
		linesPerM := AtOwnH / 1.16 * 2.5 / AtOwnW // lines a metre, for a picture a metre a clock
		for n, w := range AtWidths {
			if w > most {
				break
			}
			sh := &AtShape{W: w, Size: 1}
			if w > 16 {
				sh.Size = 4
			} else if w > 8 {
				sh.Size = 2
			}
			sh.Dots = w / sh.Size
			sh.H = min(AtSprH, max(1, int(math.Round(d.tall*linesPerM*float64(w)/(2*d.half)))))
			if kind == AtKCar || kind == AtKBody {
				sh.H = max(1, (AtOwnH*w+AtOwnW/2)/AtOwnW)
			}
			sp := d.Raster(float64(sh.Dots)/(2*d.half), float64(sh.H)/d.tall)
			sh.Tyre = sh.H
			sh.TyreL, sh.TyreR = (AtTyreL*w+AtOwnW/2)/AtOwnW, (AtTyreR*w+AtOwnW/2)/AtOwnW
			for j := 0; j < sh.H; j++ {
				var b uint8
				for i := 0; i < sh.Dots; i++ {
					cl := sp.Pix[j*sp.W+i]
					on := cl != CNone
					switch kind {
					case AtKCar:
						on = cl >= CBody || cl == CLight || cl == CWing || cl == CHelmet || cl == CTyre
					case AtKBody:
						on = cl >= CBody || cl == CLight || cl == CWing || cl == CHelmet
						if cl == CTyre && j < sh.Tyre {
							sh.Tyre = j
						}
					case AtKPost:
						on = cl == CKerbB
					case AtKArrow, AtKArrowL:
						on = cl != CNone && cl != CLight
					}
					if on {
						if kind == AtKArrowL {
							b |= 0x80 >> (sh.Dots - 1 - i)
						} else {
							b |= 0x80 >> i
						}
					}
				}
				sh.Lines = append(sh.Lines, b)
			}
			atShapes[kind][n] = sh
		}
	}
	return atShapes[kind][wi]
}

// AtClasses is how many kinds there are for a row's width (a car with or
// without tyres is one, the two arrows are one): AtClassOf.
const AtClasses = 5

// AtClassOf is a kind's class.
func AtClassOf(kind int) int {
	switch kind {
	case AtKCar, AtKBody:
		return 0
	case AtKSign:
		return 1
	case AtKTree:
		return 2
	case AtKPost:
		return 3
	}
	return 4
}

// AtKindOf is a class's kind (the first of them).
func AtKindOf(class int) int { return []int{AtKCar, AtKSign, AtKTree, AtKPost, AtKArrow}[class] }

// AtariWidth is which of AtWidths a kind is on road row r (-1: too small to
// draw): the nearest to its true width there.
func AtariWidth(kind, r int) int {
	_, at64, most := atDrawing(kind)
	want := at64 * float64(AtariRow(r).HW) / 64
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

// AtariRowShown is whether a row whose road's left edge is at pixel l has
// any of its road or kerbs on the screen (if not, the client does not know
// where it is, and nothing is drawn on it).
func AtariRowShown(k, l int) bool {
	r := AtariRow(k)
	return l <= AtW-1+r.Kerb && l >= 1-2*r.HW-r.Kerb
}

// AtSprite is a player's picture on the screen.
type AtSprite struct {
	Kind, WI int
	X        int   // its left edge, colour clocks (it may be off the screen's)
	Foot     int   // its last line
	Class    uint8 // its colour
	Tyres    bool  // its tyres are missiles
	Cut      int   // its lines from here down are hidden (AtLines: none)
	Units    int   // how far off it is
	Car      bool
}

// AtariThings is what stands on the road, as the client shows it: the near
// one (nil: none) and the far ones, nearest first, three at most.
func AtariThings(sc *Scene) (near *AtSprite, far []*AtSprite) {
	t, v := sc.St.Track, sc.V
	if os.Getenv("F1_ATARI_BARE") != "" { // (a check of the road alone, while the players are being made)
		return nil, nil
	}
	var cars, things []*AtSprite
	place := func(slice int, frac uint8, lat int, kind int, class uint8, car bool) {
		lap := t.Slices * 256
		dz := ((slice*256+int(frac)-sc.Eye.Slice*256-int(sc.Eye.Frac))%lap + lap) % lap
		if dz < int(v.Z[0]) || dz > int(v.Z[v.N-1]) || !car && dz > int(v.Z[AtThings]) {
			return
		}
		r := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
		left, _ := sc.Rows[r].Edges()
		left = AtariEdge(r, left)
		wi := AtariWidth(kind, r)
		if wi < 0 || !AtariRowShown(r, left) {
			return
		}
		hw := AtariRow(r).HW
		w := AtWidths[wi]
		x := left + hw + (lat*hw)>>6 - w/2
		if x <= -w || x >= AtW {
			return
		}
		s := &AtSprite{Kind: kind, WI: wi, X: x, Foot: AtLines - 1 - AtRowH*r, Class: class, Cut: AtLines, Units: dz, Car: car}
		if car {
			cars = append(cars, s)
		} else {
			things = append(things, s)
		}
	}
	for _, c := range sc.St.Cars {
		place(c.Slice, c.Frac, c.Lat, AtKCar, CBody+uint8(c.Livery), true)
	}
	// the signs' words' numbers, as the circuit's bytes have them
	words := map[string]int{}
	index := make([]int, len(t.Things))
	for n, th := range t.Things {
		index[n] = 255
		if th.Text != "" {
			if _, ok := words[th.Text]; !ok {
				words[th.Text] = len(words)
			}
			index[n] = words[th.Text]
		}
	}
	// The things, from the first at or past the eye's slice, in the order of
	// their slices, round the lap's end: AtLook of them at most, and no
	// further once the far three are found and no near one can come.
	first := 0
	for n, th := range t.Things {
		if th.Slice >= sc.Eye.Slice {
			first = n
			break
		}
	}
	nearThing := false
	for n := 0; n < min(len(t.Things), AtLook); n++ {
		at := (first + n) % len(t.Things)
		th := t.Things[at]
		ds := ((th.Slice-sc.Eye.Slice)%t.Slices + t.Slices) % t.Slices
		dz := ds*256 - int(sc.Eye.Frac)
		if ds >= v.N+6 || dz > int(v.Z[AtThings]) { // (out of sight: and so is every one after it)
			break
		}
		if dz < 0 {
			continue
		}
		if len(things)-b2i(nearThing) >= 3 && (nearThing || dz > int(v.Z[AtFarRow-1])) {
			break
		}
		lat := int(th.Side) * track.ThingLat(th.Kind)
		before := len(things)
		switch th.Kind {
		case track.KSign:
			place(th.Slice, 0, lat, AtKSign, []uint8{CBoardY, CBoardB, CBoardW}[index[at]%3], false)
		case track.KTree:
			place(th.Slice, 0, lat, AtKTree, CLeaf2, false)
		case track.KPost:
			place(th.Slice, 0, lat, AtKPost, CKerbB, false)
		case track.KArrow:
			kind := AtKArrow
			if th.Flip {
				kind = AtKArrowL
			}
			place(th.Slice, 0, lat, kind, CLight, false)
		}
		if len(things) > before { // it is on the screen: the near one, or one of the far three (the rest are let go)
			s := things[len(things)-1]
			row := (AtLines - 1 - s.Foot) / AtRowH
			switch {
			case row < AtFarRow && !nearThing:
				nearThing = true
			case row < AtFarRow, len(things)-b2i(nearThing) > 3:
				things = things[:len(things)-1]
			}
		}
	}
	byNear := func(l []*AtSprite) {
		sort.SliceStable(l, func(a, b int) bool { return l[a].Units < l[b].Units })
	}
	byNear(cars)
	byNear(things)
	tyres := false
	for _, s := range append(cars, things...) {
		row := (AtLines - 1 - s.Foot) / AtRowH
		switch {
		case row < AtFarRow && near == nil:
			near = s
			if s.Car && AtariShape(AtKBody, s.WI).Size > 1 {
				s.Kind, s.Tyres = AtKBody, true
			}
			if s.X < AtOwnLeft+AtOwnW && s.X+AtWidths[s.WI] > AtOwnLeft {
				s.Cut = AtOwnTop // the player's car is in front of it
			}
		case row >= AtFarRow && len(far) < 3:
			far = append(far, s)
			if s.Car && !tyres && AtariShape(AtKBody, s.WI).Size > 1 {
				s.Kind, s.Tyres, tyres = AtKBody, true, true
			}
		}
	}
	return near, far
}

// put paints a picture on the canvas.
func (s *AtSprite) put(c *Canvas) {
	sh := AtariShape(s.Kind, s.WI)
	top := s.Foot - sh.H + 1
	if s.Tyres { // (the missiles: under every player)
		for j := sh.Tyre; j < sh.H && top+j < s.Cut; j++ {
			c.HLine(s.X+sh.TyreL, s.X+sh.TyreL+2*sh.Size, top+j, CTyre)
			c.HLine(s.X+sh.TyreR, s.X+sh.TyreR+2*sh.Size, top+j, CTyre)
		}
	}
}

func (s *AtSprite) body(c *Canvas) {
	sh := AtariShape(s.Kind, s.WI)
	top := s.Foot - sh.H + 1
	for j := 0; j < sh.H && top+j < s.Cut; j++ {
		for i := 0; i < sh.Dots; i++ {
			if sh.Lines[j]&(0x80>>i) != 0 {
				c.HLine(s.X+i*sh.Size, s.X+(i+1)*sh.Size, top+j, s.Class)
			}
		}
	}
}

// AtariSprites puts the players and missiles on the field: the things on
// the road, then the player's own car (ride: there is none, the screen is
// a watcher's).
func AtariSprites(c *Canvas, sc *Scene) {
	st := sc.St
	near, far := AtariThings(sc)
	// the missiles are under the players, and a player with a lower
	// number is over one with a higher
	own := AtariOwn(st.Me.Steer)
	for j := own.Tyres; j < AtOwnH; j++ {
		y := AtOwnTop + j
		c.HLine(AtOwnX+AtTyreL, AtOwnX+AtTyreL+AtTyreW, y, CTyre)
		c.HLine(AtOwnX+AtTyreR, AtOwnX+AtTyreR+AtTyreW, y, CTyre)
	}
	for _, s := range far {
		s.put(c)
	}
	if near != nil {
		near.put(c)
	}
	livery := CBody + uint8(st.Me.Livery)
	for j := 0; j < AtOwnH; j++ {
		y := AtOwnTop + j
		for i := 0; i < 8; i++ {
			if own.White[j]&(0x80>>i) != 0 {
				c.HLine(AtOwnX+4*i, AtOwnX+4*i+4, y, CLine)
			}
		}
		for i := 0; i < 16; i++ {
			if own.Livery[j]&(0x8000>>i) != 0 {
				c.HLine(AtOwnX+2*i, AtOwnX+2*i+2, y, livery)
			}
		}
	}
	for n := len(far) - 1; n >= 0; n-- {
		far[n].body(c)
	}
	if near != nil {
		near.body(c)
	}
}

func b2i(b bool) int {
	if b {
		return 1
	}
	return 0
}

var _ = road.OwnUnits
