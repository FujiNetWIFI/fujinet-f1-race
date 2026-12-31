package look

import (
	"fmt"
	"image"

	"fujif1/internal/pal"
)

// Ink is how a machine with a fixed set of colours paints a class: colour
// A of its set, or A and B in a fine checker.
type Ink struct {
	A, B uint8
	Mix  bool // a checker of A and B
	Rows bool // lines of A and B in turn
}

// Inks is a machine's ink for every class.
type Inks [NClasses]Ink

func ink(a uint8) Ink     { return Ink{A: a, B: a} }
func mix(a, b uint8) Ink  { return Ink{A: a, B: b, Mix: true} }
func rows(a, b uint8) Ink { return Ink{A: a, B: b, Rows: true} }

// nearInks gives each class the colour of set nearest the theme's.
func nearInks(th *Theme, set []uint32) *Inks {
	var out Inks
	for cl := range out {
		out[cl] = ink(uint8(pal.Nearest(set, th.RGB[cl])))
	}
	return &out
}

// Index is the canvas in a machine's colours.
func (c *Canvas) Index(inks *Inks) []uint8 {
	out := make([]uint8, len(c.Pix))
	for n, cl := range c.Pix {
		k := inks[cl]
		if k.Mix && (n%c.W+n/c.W)&1 != 0 || k.Rows && n/c.W&1 != 0 {
			out[n] = k.B
		} else {
			out[n] = k.A
		}
	}
	return out
}

// picture is idx as an image, each pixel wide by tall of the image's.
func picture(idx []uint8, w, h int, set []uint32, wide, tall int) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, w*wide, h*tall))
	for y := 0; y < h*tall; y++ {
		for x := 0; x < w*wide; x++ {
			v := set[idx[y/tall*w+x/wide]]
			n := (y*w*wide + x) * 4
			img.Pix[n], img.Pix[n+1], img.Pix[n+2], img.Pix[n+3] = uint8(v>>16), uint8(v>>8), uint8(v), 255
		}
	}
	return img
}

// clash keeps two colours in every cell of cw by ch pixels in the lines y0
// up to y1: the two there is most of (that the machine lets share a cell),
// and the rest become whichever of those is nearer.
func clash(idx []uint8, w, y0, y1, cw, ch int, set []uint32, pair func(a, b uint8) bool) {
	for cy := y0; cy < y1; cy += ch {
		for cx := 0; cx < w; cx += cw {
			var count [256]int
			for y := cy; y < min(y1, cy+ch); y++ {
				for x := cx; x < min(w, cx+cw); x++ {
					count[idx[y*w+x]]++
				}
			}
			first, second := -1, -1
			for v, n := range count {
				if n > 0 && (first < 0 || n > count[first]) {
					first = v
				}
			}
			for v, n := range count {
				if n > 0 && v != first && (pair == nil || pair(uint8(first), uint8(v))) && (second < 0 || n > count[second]) {
					second = v
				}
			}
			if second < 0 {
				second = first
			}
			for y := cy; y < min(y1, cy+ch); y++ {
				for x := cx; x < min(w, cx+cw); x++ {
					v := int(idx[y*w+x])
					if v == first || v == second {
						continue
					}
					if pal.Diff(set[v], set[first]) <= pal.Diff(set[v], set[second]) {
						idx[y*w+x] = uint8(first)
					} else {
						idx[y*w+x] = uint8(second)
					}
				}
			}
		}
	}
}

// Keep is the sprite in k of its classes: those there is most of (a
// livery counts three times), the rest as whichever of them the theme
// paints nearest.
func (s *Sprite) Keep(th *Theme, k int) *Sprite {
	var count [NClasses]int
	for _, cl := range s.Pix {
		if cl != CNone && cl != CShadow {
			count[cl]++
			if cl >= CBody {
				count[cl] += 2
			}
		}
	}
	// with few to choose, the dark parts are the tyres' black and the
	// helmet the wing's colour
	fold := func(cl uint8) uint8 {
		switch {
		case cl == CDark || cl == CText || cl == CLeaf2:
			if count[CTyre] > 0 || cl != CLeaf2 {
				return CTyre
			}
		case cl == CHelmet && count[CWing] > 0:
			return CWing
		case cl == CLight && k < 4:
			for b := CBody; b < NClasses; b++ {
				if count[b] > 0 {
					return b
				}
			}
		}
		return cl
	}
	if k <= 4 {
		for cl := range count {
			if to := fold(uint8(cl)); to != uint8(cl) {
				count[to] += count[cl]
				count[cl] = 0
			}
		}
	}
	var keep []uint8
	for len(keep) < k {
		best := -1
		for cl, n := range count {
			if n > 0 && (best < 0 || n > count[best]) {
				best = cl
			}
		}
		if best < 0 {
			break
		}
		keep = append(keep, uint8(best))
		count[best] = 0
	}
	return s.Map(func(cl uint8) uint8 {
		if cl == CShadow || len(keep) == 0 {
			return CNone
		}
		if k <= 4 {
			cl = fold(cl)
		}
		best := keep[0]
		for _, have := range keep {
			if pal.Diff(th.RGB[cl], th.RGB[have]) < pal.Diff(th.RGB[cl], th.RGB[best]) {
				best = have
			}
		}
		return best
	})
}

// Stretch is the sprite with every pixel nx wide and ny tall.
func (s *Sprite) Stretch(nx, ny int) *Sprite {
	out := &Sprite{s.W * nx, s.H * ny, make([]uint8, s.W*nx*s.H*ny)}
	for j := 0; j < out.H; j++ {
		for i := 0; i < out.W; i++ {
			out.Pix[j*out.W+i] = s.Pix[j/ny*s.W+i/nx]
		}
	}
	return out
}

// lineLimit takes from the farther things the lines on which the machine
// has no more to draw with: each line has `most`, and a thing costs
// cost(d) of them on each of its lines. Nearest first.
func lineLimit(draws []Draw, h, most int, cost func(d *Draw) int) {
	used := make([]int, h)
	for n := len(draws) - 1; n >= 0; n-- {
		d := &draws[n]
		need := cost(d)
		sp := &Sprite{d.Sp.W, d.Sp.H, append([]uint8(nil), d.Sp.Pix...)}
		for j := 0; j < sp.H; j++ {
			y := d.Y + j
			if y < 0 || y >= h {
				continue
			}
			empty := true
			for i := 0; i < sp.W; i++ {
				if sp.Pix[j*sp.W+i] != CNone {
					empty = false
				}
			}
			if empty {
				continue
			}
			if used[y]+need > most {
				for i := 0; i < sp.W; i++ {
					sp.Pix[j*sp.W+i] = CNone
				}
				continue
			}
			used[y] += need
		}
		d.Sp = sp
	}
}

// classes is how many classes a sprite has.
func (s *Sprite) classes() int {
	var seen [NClasses]bool
	n := 0
	for _, cl := range s.Pix {
		if cl != CNone && !seen[cl] {
			seen[cl], n = true, n+1
		}
	}
	return n
}

// double is img with every pixel twice as wide.
func double(img *image.RGBA) *image.RGBA {
	b := img.Bounds()
	out := image.NewRGBA(image.Rect(0, 0, b.Dx()*2, b.Dy()))
	for y := 0; y < b.Dy(); y++ {
		for x := 0; x < b.Dx()*2; x++ {
			out.SetRGBA(x, y, img.RGBAAt(x/2, y))
		}
	}
	return out
}

// Coarse is the sprite in blocks of n by n pixels (a magnified sprite).
func (s *Sprite) Coarse(n int) *Sprite {
	w, h := max(1, (s.W+n/2)/n), max(1, (s.H+n/2)/n)
	small := &Sprite{w, h, make([]uint8, w*h)}
	for j := 0; j < h; j++ {
		for i := 0; i < w; i++ {
			small.Pix[j*w+i] = s.Pix[min(s.H-1, j*n+n/2)*s.W+min(s.W-1, i*n+n/2)]
		}
	}
	return small.Stretch(n, n)
}

// putIdx draws a sprite on a picture already in a machine's colours.
func putIdx(idx []uint8, w, h int, sp *Sprite, x, y int, inks *Inks) {
	for j := 0; j < sp.H; j++ {
		for i := 0; i < sp.W; i++ {
			cl := sp.Pix[j*sp.W+i]
			if cl == CNone || x+i < 0 || x+i >= w || y+j < 0 || y+j >= h {
				continue
			}
			k := inks[cl]
			v := k.A
			if k.Mix && (x+i+y+j)&1 != 0 || k.Rows && (y+j)&1 != 0 {
				v = k.B
			}
			idx[(y+j)*w+x+i] = v
		}
	}
}

// hudNarrow is the words on a screen of few columns, in two rows: the lap,
// the time and the place; the speed and the gear.
func hudNarrow(c *Canvas, st *State, f *Font, x, y, cols, pitch int, fg, hi uint8) {
	lap := fmt.Sprintf("L%d/%d", st.Lap, st.Laps)
	if st.Qualify {
		lap = "QUAL"
	}
	place := fmt.Sprintf("P%d/%d", st.Place, st.Of)
	clock := Clock(st.Time, cols < 24)
	c.Text(f, x, y, lap, fg, CNone, 1, 1)
	c.Text(f, x+(cols-len(clock))/2*f.W, y, clock, hi, CNone, 1, 1)
	c.Text(f, x+(cols-len(place))*f.W, y, place, fg, CNone, 1, 1)
	speed := fmt.Sprintf("%3d KM/H", st.Speed)
	if cols < 20 {
		speed = fmt.Sprintf("%3d", st.Speed)
	}
	gear := fmt.Sprintf("G%d", st.Gear)
	c.Text(f, x, y+pitch, speed, fg, CNone, 1, 1)
	c.Text(f, x+(cols-len(gear))*f.W, y+pitch, gear, fg, CNone, 1, 1)
}
