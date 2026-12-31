package look

import (
	"math"
	"sort"

	"fujif1/internal/road"
	"fujif1/internal/track"
)

// Car is a car on the lap.
type Car struct {
	Slice  int
	Frac   uint8
	Lat    int // across the road, road.LatEdge the edge
	Livery int
	Steer  int // -1, 0, 1
}

// State is a moment of a race, as one player's screen has to show it.
type State struct {
	Track       *track.Track
	Me          Car
	Cars        []Car
	Speed, Gear int // km/h; 1-4
	Revs        int // 0-100
	Lap, Laps   int
	Place, Of   int
	Time        int // hundredths of a second
	Tick        int // frames since the start
	Lit         int // the gantry's lamps: 0 dark, 1-5 red, 6 green
	Qualify     bool
}

// Scene is a State from behind the player's car on one screen.
type Scene struct {
	St   *State
	V    *road.View
	Eye  road.Eye
	Rows []road.Row
	Top  int // rows of road and ground: the sky begins over them
	Head int // which way the car points: 256ths of a bend-slice, about 64,300 a turn
	Base int // the canvas's line of road row 0
	X0   int // the canvas's column of the picture's column 0
	Own  int // the road row the player's own car stands on
	RowH int // canvas lines a row of road is tall (0: 1)
}

// Build makes the scene on a view whose road's bottom row is canvas line base.
func Build(v *road.View, st *State, base, x0 int) *Scene {
	t := st.Track
	sc := &Scene{St: st, V: v, Base: base, X0: x0}
	sc.Eye = road.Back(t, st.Me.Slice, st.Me.Frac, st.Me.Lat)
	sc.Rows, sc.Top = v.Rows(t, sc.Eye)
	for s := 0; s < sc.Eye.Slice; s++ {
		sc.Head += t.Curve(s) * 256
	}
	sc.Head += t.Curve(sc.Eye.Slice) * int(sc.Eye.Frac)
	sc.Own = sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= road.OwnUnits })
	return sc
}

// The kinds of Draw.
const (
	DThing = iota
	DCar
	DOwn
)

// Draw is a thing to put on the picture.
type Draw struct {
	Sp    *Sprite
	X, Y  int // its left top corner on the canvas
	Kind  int
	Row   int // the road row its foot is on
	Car   int // which of St.Cars (-1: not one)
	Thing uint8
}

// SpriteOpts is how a machine wants the things drawn.
type SpriteOpts struct {
	Aspect float64 // a pixel's width over its height
	Shadow bool
	Big    float64               // cars larger than life by this much (0: 1.25)
	Sizes  []int                 // the widths a car may be, largest first (nil: any)
	Min    int                   // a car no narrower than this is still drawn (0: 2)
	Things bool                  // signs, trees and the rest
	Far    int                   // things farther off than this many 1/32 m are left out (0: all)
	XStep  int                   // a sprite's dot is this many pixels wide (0: 1)
	Keep   int                   // classes a car may have (0: all)
	KeepT  int                   // and a thing
	KeepMe int                   // and the player's own car (0: as Keep)
	NoOwn  bool                  // the player's own car is not in the list
	Only   func(kind uint8) bool // which kinds of thing (nil: all)
	MaxW   int                   // a thing wider than this is not drawn (0: any)
}

// carSprite is a car's picture sx pixels a metre.
func carSprite(o *SpriteOpts, livery, steer, turn int, sx float64) *Sprite {
	d := CarArt(livery, steer, turn, o.Shadow)
	if o.Sizes != nil {
		want := 2 * d.half * sx
		pick := o.Sizes[len(o.Sizes)-1]
		for _, w := range o.Sizes {
			if float64(w) <= want*1.2 {
				pick = w
				break
			}
		}
		sx = float64(pick) / (2 * d.half)
	}
	step := max(1, o.XStep)
	return d.Raster(sx/float64(step), sx*o.Aspect).Stretch(step, 1)
}

// Draws is everything that stands on the road, farthest first.
func (sc *Scene) Draws(o SpriteOpts) []Draw {
	if o.Big == 0 {
		o.Big = 1.25
	}
	if o.Min == 0 {
		o.Min = 2
	}
	t, v, st := sc.St.Track, sc.V, sc.St
	th := ThemeOf(t.Theme)
	var out []Draw
	place := func(sp *Sprite, spot road.Spot, d Draw) {
		keep := o.Keep
		if d.Kind == DThing {
			keep = o.KeepT
		} else if d.Kind == DOwn && o.KeepMe > 0 {
			keep = o.KeepMe
		}
		if keep > 0 {
			sp = sp.Keep(th, keep)
		} else if !o.Shadow {
			sp = sp.Map(func(cl uint8) uint8 {
				if cl == CShadow {
					return CNone
				}
				return cl
			})
		}
		d.Sp = sp
		d.X = sc.X0 + int((spot.X+128)>>8) - sp.W/2
		d.Y = sc.Base - spot.Y*max(1, sc.RowH) + 1 - sp.H
		d.Row = spot.Row
		out = append(out, d)
	}
	perM := func(hw uint32) float64 { return float64(hw) / 256 / track.HalfM }
	if o.Things {
		for _, th := range t.Things {
			lat := int(th.Side) * track.ThingLat(th.Kind)
			spot := v.Spot(t, sc.Rows, sc.Eye, th.Slice, 0, 0)
			if !spot.Seen || o.Far > 0 && spot.Units > o.Far || o.Only != nil && !o.Only(th.Kind) {
				continue
			}
			sx, sy := perM(spot.HW)/float64(max(1, o.XStep)), perM(spot.HW)*o.Aspect
			spot.X += int32(lat) * int32(spot.HW) >> 6
			var sp *Sprite
			switch th.Kind {
			case track.KGantry:
				sp = GantryArt(track.HalfM, st.Lit).Raster(sx, sy)
			case track.KSign:
				face := []uint8{CBoardY, CBoardB, CBoardW}[len(th.Text)%3]
				sp = SignArt(face).Raster(sx, sy)
				letters(sp, th.Text, face)
			case track.KArrow:
				sp = ArrowArt().Raster(sx, sy)
				if th.Flip {
					sp = sp.Flip()
				}
			case track.KTree:
				sp = TreeArt().Raster(sx, sy)
			case track.KPost:
				sp = PostArt().Raster(sx, sy)
			case track.KStand:
				sp = StandArt().Raster(sx, sy)
			}
			if sp.W < 2 && th.Kind != track.KPost || sp.H < 2 {
				continue
			}
			sp = sp.Stretch(max(1, o.XStep), 1)
			if o.MaxW > 0 && sp.W > o.MaxW {
				continue
			}
			place(sp, spot, Draw{Kind: DThing, Car: -1, Thing: th.Kind})
		}
	}
	for n, car := range st.Cars {
		spot := v.Spot(t, sc.Rows, sc.Eye, car.Slice, car.Frac, car.Lat-sc.Eye.Lat*0)
		if !spot.Seen {
			continue
		}
		// the eye is behind the player's car: the road was already moved
		// across for it, so a car's place is its own
		sp := carSprite(&o, car.Livery, car.Steer, st.Tick/3+n, perM(spot.HW)*o.Big)
		if sp.W < o.Min {
			continue
		}
		place(sp, spot, Draw{Kind: DCar, Car: n})
	}
	own := road.Spot{Row: sc.Own, X: int32(v.W/2) << 8, HW: v.HW[sc.Own], Y: sc.Own}
	turn := 0
	if st.Speed > 0 {
		turn = st.Tick / 2
	}
	if !o.NoOwn {
		place(carSprite(&o, st.Me.Livery, st.Me.Steer, turn, perM(own.HW)*o.Big), own, Draw{Kind: DOwn, Car: -1})
	}
	sort.SliceStable(out, func(a, b int) bool { return out[a].Row > out[b].Row })
	return out
}

// letters writes a sign's words on its face, as large as fits; where they
// would not fit, a bar or two stands for them.
func letters(sp *Sprite, text string, face uint8) {
	x0, x1, y0, y1 := sp.W, -1, sp.H, -1
	for j := 0; j < sp.H; j++ {
		for i := 0; i < sp.W; i++ {
			if sp.Pix[j*sp.W+i] == face {
				x0, x1, y0, y1 = min(x0, i), max(x1, i), min(y0, j), max(y1, j)
			}
		}
	}
	w, h := x1-x0+1, y1-y0+1
	if w < 3 || h < 3 || text == "" {
		return
	}
	c := &Canvas{sp.W, sp.H, sp.Pix}
	need := len(text)*4 - 1
	if k := min(w/(need+1), h/6); k >= 1 {
		c.Text(Font3, x0+(w-need*k+1)/2, y0+(h-5*k+1)/2, text, CText, CNone, k, k)
		return
	}
	if h >= 5 {
		c.HLine(x0+1, x1, y0+h/3, CText)
		c.HLine(x0+1, x1-w/4, y0+2*h/3, CText)
	} else {
		c.HLine(x0+1, x1, y0+h/2, CText)
	}
}

// far is the far hills' height (0 to 1) at heading u (256 a turn of the
// backdrop) in layer 0 (the farther) or 1.
func far(layer int, u float64) float64 {
	a := u / 256 * 2 * math.Pi
	if layer == 0 {
		return 0.52 + 0.24*math.Sin(3*a+1) + 0.14*math.Sin(7*a+2.2) + 0.08*math.Sin(17*a+0.7)
	}
	return 0.30 + 0.16*math.Sin(5*a+4) + 0.10*math.Sin(11*a+1.3) + 0.05*math.Sin(29*a+3)
}
