// Package road is the road as a screen shows it: where each row of it is,
// how wide, and where a thing beside it stands. It is whole numbers only,
// the sums a client does, so that a client's picture can be held to this
// one's pixel for pixel.
//
// A place on the lap is a slice (8 m) and a fraction of one in 256ths
// (1/32 m). A screen has N rows of road; row 0 is the bottom one. Each row
// has a distance (Z, the same curve on every machine) and a half width
// (HW). The middle of the road, x in 256ths of a pixel, is carried up the
// screen row by row with its lean dx in 65,536ths of a pixel a row:
//
//	x += dx >> 8;  dx += DDX[bend of the slice this row shows]
//
// which is what makes a bend ahead lean the far road before the near.
// Hills are the same sum in rows: a row that would be drawn no higher than
// one before it is behind a crest.
package road

import (
	"sort"

	"fujif1/internal/track"
)

const (
	NearUnits = 144 // the bottom row's distance, 1/32 m (4.5 m)
	LatEdge   = 64  // a car's place across the road: this is the road's edge
	LatMax    = 127
	OwnUnits  = 160 // how far ahead of the eye the player's own car is (5 m)
)

// View is one screen's tables.
type View struct {
	W, N  int
	Hills bool
	Z     []uint16  // a row's distance, 1/32 m
	HW    []uint32  // half the road's width on it, 8.8 pixels
	DDX   [15]int32 // a bend's change of lean a row, 65,536ths of a pixel (index bend+7)
	DDY   [15]int32 // a rise's, 65,536ths of a row
	LatX  int32     // the bottom row's move for one step across, 256ths of a pixel
	LatD  int32     // and how much less each row up moves, 65,536ths
	Rise  int       // rows the road may climb over the flat horizon
}

// NewView makes the tables of a screen w pixels wide with n rows of road,
// the road half0 pixels to each side on the bottom row. lean is how far
// the sharpest bend carries the far road, in screen widths.
func NewView(w, n int, half0, lean float64, hills bool) *View {
	v := &View{W: w, N: n, Hills: hills, Z: make([]uint16, n), HW: make([]uint32, n), Rise: n / 4}
	for i := range v.Z {
		den := 2*(n-i) - 1 // twice the rows under the horizon
		v.Z[i] = uint16(min(65535, (2*NearUnits*n+den/2)/den))
		v.HW[i] = uint32(half0*256*float64(den)/float64(2*n-1) + 0.5)
	}
	for b := -track.MaxCurve; b <= track.MaxCurve; b++ {
		v.DDX[b+7] = int32(float64(b) * lean * 2 / track.MaxCurve * float64(w) / float64(n*n) * 65536)
		if hills {
			v.DDY[b+7] = int32(float64(b) * 0.9 / track.MaxHill / float64(n) * 65536)
		}
	}
	v.LatX = int32(half0 / LatEdge * 256)
	v.LatD = int32(half0 / LatEdge / (float64(n) - 0.5) * 65536)
	return v
}

// Stepped makes the half widths whole pixels, the same for every `rows`
// rows: for a machine whose rows of road are ready-made, a few widths of
// them. It returns v.
func (v *View) Stepped(rows int) *View {
	for i := 0; i < v.N; i += rows {
		mid := v.HW[min(v.N-1, i+rows/2)]
		if rows > 1 && i+rows/2 > 0 {
			mid = (v.HW[min(v.N-1, i+rows/2)] + v.HW[i+rows/2-1]) / 2
		}
		whole := max(1, (mid+128)>>8) << 8
		for k := i; k < min(v.N, i+rows); k++ {
			v.HW[k] = whole
		}
	}
	return v
}

// Coarse makes the sums' steps whole 256ths: a bend's lean a row, a rise's,
// and how much less each row up moves for a step across are then a byte
// each, and the sums two bytes wide, for a machine whose processor adds a
// byte at a time. It returns v.
func (v *View) Coarse() *View {
	round := func(x int32) int32 {
		if x < 0 {
			return -((-x + 128) >> 8 << 8)
		}
		return (x + 128) >> 8 << 8
	}
	for i := range v.DDX {
		v.DDX[i], v.DDY[i] = round(v.DDX[i]), round(v.DDY[i])
	}
	v.LatD = round(v.LatD)
	return v
}

// Row is a row of road.
type Row struct {
	X     int32  // the middle of the road, 256ths of a pixel
	HW    uint32 // half its width, 8.8
	Slice int    // the slice of the lap it shows
	Frac  uint8  // and how far into it, 256ths
	Y     int    // rows above the road's bottom row where it is drawn
	Span  int    // how many rows it fills, upward from Y (0: hidden by a crest)
}

// Eye is where the picture is seen from.
type Eye struct {
	Slice int
	Frac  uint8
	Lat   int // across the road, LatEdge the edge; right is positive
}

// Back is the eye a car at (slice, frac) is watched from: OwnUnits behind it.
func Back(t *track.Track, slice int, frac uint8, lat int) Eye {
	at := slice*256 + int(frac) - OwnUnits
	if at < 0 {
		at += t.Slices * 256
	}
	return Eye{at >> 8, uint8(at), lat}
}

// Rows is the road from eye e, bottom row first, and the row over the top
// of it: where the sky begins.
func (v *View) Rows(t *track.Track, e Eye) ([]Row, int) {
	rows := make([]Row, v.N)
	x := int32(v.W/2)<<8 - int32(e.Lat)*v.LatX
	dx := int32(e.Lat) * v.LatD
	var y, dy int32
	top := 0
	for i := range rows {
		at := int(e.Frac) + int(v.Z[i])
		s := e.Slice + at>>8
		r := &rows[i]
		r.X, r.HW, r.Slice, r.Frac = x, v.HW[i], s%t.Slices, uint8(at)
		r.Y = i + int(y>>16)
		if r.Y >= top {
			r.Y, r.Span = top, r.Y-top+1
			top = r.Y + r.Span
		}
		x += dx >> 8
		dx += v.DDX[t.Curve(s)+7]
		y += dy
		dy += v.DDY[t.Hill(s)+7]
	}
	return rows, min(top, v.N+v.Rise)
}

// Spot is where a thing on the lap is on the screen.
type Spot struct {
	Row   int   // the row its foot is on
	X     int32 // 256ths of a pixel
	HW    uint32
	Y     int  // rows above the road's bottom row
	Seen  bool // in front of the eye, near enough, and not behind a crest
	Units int  // how far off, 1/32 m
}

// Spot places a thing at (slice, frac), lat across (LatEdge the edge).
func (v *View) Spot(t *track.Track, rows []Row, e Eye, slice int, frac uint8, lat int) Spot {
	lap := t.Slices * 256
	dz := ((slice*256+int(frac)-e.Slice*256-int(e.Frac))%lap + lap) % lap
	if dz > lap/2 {
		dz -= lap
	}
	sp := Spot{Units: dz}
	if dz < int(v.Z[0]) || dz > int(v.Z[v.N-1]) {
		return sp
	}
	i := sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dz })
	r := rows[i]
	sp.Row, sp.HW, sp.Y, sp.Seen = i, r.HW, r.Y, r.Span > 0
	sp.X = r.X + int32(lat)*int32(r.HW)>>6 // lat/64 of the half width
	return sp
}

// Edges is the road on a row: it is columns left up to (not with) right.
func (r *Row) Edges() (left, right int) {
	return int((r.X - int32(r.HW) + 128) >> 8), int((r.X + int32(r.HW) + 128) >> 8)
}
