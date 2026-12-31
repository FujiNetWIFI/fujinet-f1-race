// Package track is a circuit: what its author drew (a closed line of points
// on a map, and the things beside the road) and what the game drives on (a
// lap of slices, in runs that bend and rise alike).
package track

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"sort"
)

const (
	SliceM   = 8      // a slice of road, metres
	MaxCurve = 7      // a run's bend is -MaxCurve (left) to MaxCurve (right)
	MaxHill  = 7      // and its rise -MaxHill (falls away) to MaxHill (climbs)
	CurveM   = 320.0  // bend 1 is a circle of this radius, metres; bend n a radius of CurveM/n
	HillM    = 6000.0 // rise 1 is a vertical circle of this radius
	MaxSegs  = 255
	MinM     = 400.0  // the shortest lap
	MaxM     = 9000.0 // and the longest
	HalfM    = 5.5    // half the road's width, metres
)

// Point is a point of the line the author drew, metres on the map (y
// down), and the ground's height there.
type Point struct {
	X float64 `json:"x"`
	Y float64 `json:"y"`
	H float64 `json:"h,omitempty"`
}

// Item is a thing, or a row of the same thing, beside the road.
type Item struct {
	Kind  string  `json:"kind"`            // a Kinds name
	At    float64 `json:"at"`              // metres from the line
	Side  int     `json:"side"`            // -1 left, 1 right, 0 both
	Text  string  `json:"text,omitempty"`  // a sign's words
	Count int     `json:"count,omitempty"` // how many (1 if absent)
	Every float64 `json:"every,omitempty"` // metres between them
}

// The kinds of thing.
const (
	KSign   = iota // a board on posts with a few letters on it
	KTree          // a tree
	KPost          // a striped marker
	KStand         // a grandstand
	KArrow         // a board of chevrons before a bend
	KGantry        // the line's gantry, over the road
	NKinds
)

// Kinds is each kind's name in a track's file.
var Kinds = [NKinds]string{"sign", "tree", "post", "stand", "arrow", "gantry"}

// Seg is a run of road that bends and rises alike.
type Seg struct {
	Len   uint8 // slices
	Curve int8
	Hill  int8
}

// Thing is one thing beside the road, where the game wants it.
type Thing struct {
	Slice int
	Side  int8 // -1 left, 1 right; 0 over the road
	Kind  uint8
	Text  string
	Flip  bool // an arrow that points left
}

// Track is a circuit.
type Track struct {
	Name   string  `json:"name"`
	Theme  string  `json:"theme"`
	Points []Point `json:"points"`
	Items  []Item  `json:"items,omitempty"`

	// what Compile makes of it
	Segs   []Seg   `json:"-"`
	Things []Thing `json:"-"`
	Slices int     `json:"-"`
	Line   []Point `json:"-"` // the middle of the road at each slice's start
	curve  []int8
	hill   []int8
	seg    []uint16
}

// Parse reads a track's file and compiles it.
func Parse(data []byte) (*Track, error) {
	t := new(Track)
	if err := json.Unmarshal(data, t); err != nil {
		return nil, err
	}
	if err := t.Compile(); err != nil {
		return nil, err
	}
	return t, nil
}

// spline is the closed curve through the points, a point about every metre.
func (t *Track) spline() []Point {
	n := len(t.Points)
	var out []Point
	for i := 0; i < n; i++ {
		p0, p1, p2, p3 := t.Points[(i+n-1)%n], t.Points[i], t.Points[(i+1)%n], t.Points[(i+2)%n]
		steps := max(4, int(math.Hypot(p2.X-p1.X, p2.Y-p1.Y)))
		for s := 0; s < steps; s++ {
			u := float64(s) / float64(steps)
			out = append(out, Point{cr(p0.X, p1.X, p2.X, p3.X, u), cr(p0.Y, p1.Y, p2.Y, p3.Y, u), cr(p0.H, p1.H, p2.H, p3.H, u)})
		}
	}
	return out
}

func cr(a, b, c, d, u float64) float64 {
	return 0.5 * (2*b + (c-a)*u + (2*a-5*b+4*c-d)*u*u + (3*b-a-3*c+d)*u*u*u)
}

// Compile makes the lap from the drawing.
func (t *Track) Compile() error {
	if len(t.Points) < 4 {
		return errors.New("track: a circuit needs four points or more")
	}
	fine := t.spline()
	var total float64
	along := make([]float64, len(fine)+1)
	for i := range fine {
		q := fine[(i+1)%len(fine)]
		total += math.Hypot(q.X-fine[i].X, q.Y-fine[i].Y)
		along[i+1] = total
	}
	if total < MinM || total > MaxM {
		return fmt.Errorf("track: a lap of %.0f m (%d to %d is the range)", total, int(MinM), int(MaxM))
	}
	n := int(total/SliceM + 0.5)
	step := total / float64(n)
	line := make([]Point, n)
	for i, at := 0, 0; i < n; i++ {
		want := float64(i) * step
		for along[at+1] < want {
			at++
		}
		p, q := fine[at], fine[(at+1)%len(fine)]
		u := (want - along[at]) / math.Max(1e-9, along[at+1]-along[at])
		line[i] = Point{p.X + (q.X-p.X)*u, p.Y + (q.Y-p.Y)*u, p.H + (q.H-p.H)*u}
	}
	// each slice's heading and slope, then how fast they change
	head := make([]float64, n)
	slope := make([]float64, n)
	for i := range line {
		q := line[(i+1)%n]
		head[i] = math.Atan2(q.Y-line[i].Y, q.X-line[i].X)
		slope[i] = (q.H - line[i].H) / step
	}
	bend := make([]float64, n)
	rise := make([]float64, n)
	for i := range line {
		d := head[(i+1)%n] - head[i]
		for d > math.Pi {
			d -= 2 * math.Pi
		}
		for d < -math.Pi {
			d += 2 * math.Pi
		}
		bend[i] = d / step * CurveM
		rise[i] = (slope[(i+1)%n] - slope[i]) / step * HillM
	}
	smooth := func(v []float64, width int) []float64 {
		out := make([]float64, n)
		for i := range v {
			var sum float64
			for k := -width; k <= width; k++ {
				sum += v[((i+k)%n+n)%n]
			}
			out[i] = sum / float64(2*width+1)
		}
		return out
	}
	bend, rise = smooth(bend, 1), smooth(rise, 2)
	t.curve = make([]int8, n)
	t.hill = make([]int8, n)
	for i := range line {
		t.curve[i] = int8(math.Max(-MaxCurve, math.Min(MaxCurve, math.Round(bend[i]))))
		t.hill[i] = int8(math.Max(-MaxHill, math.Min(MaxHill, math.Round(rise[i]))))
	}
	// a run of one slice between two alike joins them
	for i := range line {
		before, after := ((i-1)%n+n)%n, (i+1)%n
		if t.curve[before] == t.curve[after] && t.curve[i] != t.curve[before] && abs(int(t.curve[i]-t.curve[before])) == 1 {
			t.curve[i] = t.curve[before]
		}
	}
	t.Slices, t.Line = n, line
	t.Segs = t.Segs[:0]
	t.seg = make([]uint16, n)
	for i := 0; i < n; {
		j := i
		for j < n && j-i < 255 && t.curve[j] == t.curve[i] && t.hill[j] == t.hill[i] {
			j++
		}
		for k := i; k < j; k++ {
			t.seg[k] = uint16(len(t.Segs))
		}
		t.Segs = append(t.Segs, Seg{uint8(j - i), t.curve[i], t.hill[i]})
		i = j
	}
	if len(t.Segs) > MaxSegs {
		return fmt.Errorf("track: %d runs of road (%d at most): fewer, gentler bends", len(t.Segs), MaxSegs)
	}
	return t.place()
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// place turns the items into things at slices, and adds the line's gantry
// and the arrows before the sharp bends.
func (t *Track) place() error {
	t.Things = t.Things[:0]
	add := func(slice int, side int8, kind uint8, text string, flip bool) {
		slice = (slice%t.Slices + t.Slices) % t.Slices
		t.Things = append(t.Things, Thing{slice, side, kind, text, flip})
	}
	add(0, 0, KGantry, "", false)
	for _, it := range t.Items {
		kind := -1
		for k, name := range Kinds {
			if name == it.Kind {
				kind = k
			}
		}
		if kind < 0 || kind == KGantry {
			return fmt.Errorf("track: no such thing as a %q", it.Kind)
		}
		count := max(1, it.Count)
		if count > 64 {
			return errors.New("track: a row of 64 at most")
		}
		for c := 0; c < count; c++ {
			slice := int((it.At + float64(c)*it.Every) / SliceM)
			if it.Side <= 0 {
				add(slice, -1, uint8(kind), it.Text, false)
			}
			if it.Side >= 0 {
				add(slice, 1, uint8(kind), it.Text, false)
			}
		}
	}
	// arrows: on the outside, 60 and 30 m before a bend of 4 or more begins
	for i := 0; i < t.Slices; i++ {
		c, was := t.curve[i], t.curve[(i-1+t.Slices)%t.Slices]
		if abs(int(c)) >= 4 && abs(int(was)) < 4 {
			side := int8(-1)
			if c < 0 {
				side = 1
			}
			add(i-8, side, KArrow, "", c < 0)
			add(i-4, side, KArrow, "", c < 0)
		}
	}
	sort.SliceStable(t.Things, func(a, b int) bool { return t.Things[a].Slice < t.Things[b].Slice })
	if len(t.Things) > 255 {
		return errors.New("track: 255 things beside the road at most")
	}
	return nil
}

// Curve and Hill are slice s's bend and rise; SegAt the run it is in.
func (t *Track) Curve(s int) int { return int(t.curve[t.wrap(s)]) }
func (t *Track) Hill(s int) int  { return int(t.hill[t.wrap(s)]) }
func (t *Track) SegAt(s int) int { return int(t.seg[t.wrap(s)]) }

func (t *Track) wrap(s int) int { return (s%t.Slices + t.Slices) % t.Slices }

// Metres is the lap's length.
func (t *Track) Metres() int { return t.Slices * SliceM }

// The themes, by the number a circuit's bytes carry.
var Themes = []string{"day", "dusk", "desert"}

// Blob is the circuit as a client is sent it:
//
//	0      1 (the form of what follows)
//	1      theme (Themes)
//	2-3    slices
//	4      runs; 5 things; 6 signs' words
//	8-19   name, padded with spaces
//	then a run's three bytes each: slices, bend, rise
//	then a thing's four: slice (two), kind | side<<4 | 0x40 if it is
//	turned over (side 0 over the road, 1 left, 2 right), which words (255: none)
//	then the words, six letters each, padded with spaces
func (t *Track) Blob() []byte {
	theme := 0
	for n, name := range Themes {
		if name == t.Theme {
			theme = n
		}
	}
	var words []string
	index := func(text string) byte {
		if text == "" {
			return 255
		}
		for n, have := range words {
			if have == text {
				return byte(n)
			}
		}
		words = append(words, text)
		return byte(len(words) - 1)
	}
	var things []byte
	for _, th := range t.Things {
		side := byte(0)
		if th.Side < 0 {
			side = 1
		} else if th.Side > 0 {
			side = 2
		}
		code := th.Kind | side<<4
		if th.Flip {
			code |= 0x40
		}
		things = append(things, byte(th.Slice), byte(th.Slice>>8), code, index(th.Text))
	}
	b := []byte{1, byte(theme), byte(t.Slices), byte(t.Slices >> 8), byte(len(t.Segs)), byte(len(t.Things)), byte(len(words)), 0}
	name := make([]byte, 12)
	for n := range name {
		name[n] = ' '
	}
	copy(name, t.Name)
	b = append(b, name...)
	for _, s := range t.Segs {
		b = append(b, s.Len, byte(s.Curve), byte(s.Hill))
	}
	b = append(b, things...)
	for _, w := range words {
		six := []byte("      ")
		copy(six, w)
		b = append(b, six...)
	}
	return b
}

// FromBlob is the circuit a client makes of those bytes: what the game
// drives on, without the drawing.
func FromBlob(b []byte) (*Track, error) {
	if len(b) < 20 || b[0] != 1 {
		return nil, errors.New("track: not a circuit's bytes")
	}
	t := &Track{Theme: Themes[int(b[1])%len(Themes)], Slices: int(b[2]) | int(b[3])<<8}
	segs, things, words := int(b[4]), int(b[5]), int(b[6])
	if len(b) < 20+3*segs+4*things+6*words {
		return nil, errors.New("track: the circuit's bytes are short")
	}
	trim := func(s []byte) string {
		for len(s) > 0 && s[len(s)-1] == ' ' {
			s = s[:len(s)-1]
		}
		return string(s)
	}
	t.Name = trim(b[8:20])
	at := 20
	for n := 0; n < segs; n++ {
		sg := Seg{b[at], int8(b[at+1]), int8(b[at+2])}
		for k := 0; k < int(sg.Len); k++ {
			t.curve, t.hill, t.seg = append(t.curve, sg.Curve), append(t.hill, sg.Hill), append(t.seg, uint16(n))
		}
		t.Segs = append(t.Segs, sg)
		at += 3
	}
	if len(t.curve) != t.Slices {
		return nil, errors.New("track: the runs do not make the lap")
	}
	texts := at + 4*things
	for n := 0; n < things; n++ {
		th := Thing{Slice: int(b[at]) | int(b[at+1])<<8, Kind: b[at+2] & 15, Flip: b[at+2]&0x40 != 0}
		switch b[at+2] >> 4 & 3 {
		case 1:
			th.Side = -1
		case 2:
			th.Side = 1
		}
		if w := int(b[at+3]); w < words {
			th.Text = trim(b[texts+6*w : texts+6*w+6])
		}
		t.Things = append(t.Things, th)
		at += 4
	}
	return t, nil
}

// ThingLat is how far from the middle of the road a kind of thing stands
// (64 is the road's edge).
func ThingLat(kind uint8) int {
	switch kind {
	case KStand:
		return 174
	case KTree:
		return 124
	case KGantry:
		return 0
	}
	return 98
}
