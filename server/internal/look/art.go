package look

import "math"

// Sprite is a small picture in classes, clear where CNone.
type Sprite struct {
	W, H int
	Pix  []uint8
}

// shape is a piece of a drawing, in metres: x across from the middle, y up
// from the ground. A box is x0..x1 by y0..y1; an oval is in that box; a
// quad's top edge is tx0..tx1 (a box when they are x0, x1).
type shape struct {
	cl             uint8
	x0, y0, x1, y1 float64
	oval           bool
	quad           bool
	tx0, tx1       float64
}

func box(cl uint8, x0, y0, x1, y1 float64) shape {
	return shape{cl: cl, x0: x0, y0: y0, x1: x1, y1: y1}
}
func oval(cl uint8, x0, y0, x1, y1 float64) shape {
	return shape{cl: cl, x0: x0, y0: y0, x1: x1, y1: y1, oval: true}
}
func quad(cl uint8, x0, x1, y0, tx0, tx1, y1 float64) shape {
	return shape{cl: cl, x0: x0, y0: y0, x1: x1, y1: y1, quad: true, tx0: tx0, tx1: tx1}
}

func (s shape) has(x, y float64) bool {
	if y < s.y0 || y >= s.y1 {
		return false
	}
	switch {
	case s.oval:
		u := (x - (s.x0+s.x1)/2) / ((s.x1 - s.x0) / 2)
		v := (y - (s.y0+s.y1)/2) / ((s.y1 - s.y0) / 2)
		return u*u+v*v <= 1
	case s.quad:
		f := (y - s.y0) / (s.y1 - s.y0)
		return x >= s.x0+(s.tx0-s.x0)*f && x < s.x1+(s.tx1-s.x1)*f
	}
	return x >= s.x0 && x < s.x1
}

// Drawing is a thing's shapes, later ones over earlier, and its size.
type Drawing struct {
	shapes []shape
	half   float64 // half its width, metres
	tall   float64
}

// Raster draws d with sx pixels a metre across and sy up, at least one
// pixel of each. A pixel is the class most of it is.
func (d *Drawing) Raster(sx, sy float64) *Sprite {
	w := max(1, int(math.Round(2*d.half*sx)))
	h := max(1, int(math.Round(d.tall*sy)))
	sp := &Sprite{w, h, make([]uint8, w*h)}
	for j := 0; j < h; j++ {
		for i := 0; i < w; i++ {
			var count [NClasses]uint8
			for sub := 0; sub < 9; sub++ {
				x := (float64(i)+(float64(sub%3)+0.5)/3)/float64(w)*2*d.half - d.half
				y := d.tall - (float64(j)+(float64(sub/3)+0.5)/3)/float64(h)*d.tall
				cl := CNone
				for _, s := range d.shapes {
					if s.has(x, y) {
						cl = s.cl
					}
				}
				count[cl]++
			}
			best := CNone
			if count[CNone] < 5 {
				for cl := 1; cl < int(NClasses); cl++ {
					if count[cl] > count[best] || best == CNone {
						best = uint8(cl)
					}
				}
			}
			sp.Pix[j*w+i] = best
		}
	}
	return sp
}

// CarArt is a racing car from behind: livery 0-7, steer -1 (turned left),
// 0 or 1, and which of two turns of its tyres.
func CarArt(livery, steer, turn int, shadow bool) *Drawing {
	body := CBody + uint8(livery)
	lean := 0.08 * float64(steer)
	d := &Drawing{half: 1.25, tall: 1.16}
	if shadow {
		d.shapes = append(d.shapes, oval(CShadow, -1.14, -0.05, 1.14, 0.10))
	}
	// a front tyre shows on the side the car turns to
	if steer != 0 {
		x := 1.0 * float64(steer)
		d.shapes = append(d.shapes, box(CTyre, math.Min(x, x+0.24*float64(steer)), 0.04, math.Max(x, x+0.24*float64(steer)), 0.56))
	}
	d.shapes = append(d.shapes,
		box(CDark, -0.66, 0.04, 0.66, 0.14), // the floor
		box(body, -0.56, 0.14, 0.56, 0.40),  // the side pods
		box(CDark, -0.30, 0.10, 0.30, 0.36), // the gearbox
		quad(body, -0.34+lean, 0.34+lean, 0.36, -0.20+lean, 0.20+lean, 0.72),
		box(CLight, -0.07, 0.20, 0.07, 0.30),
		box(CTyre, -1.00, 0.00, -0.50, 0.66), box(CTyre, 0.50, 0.00, 1.00, 0.66),
	)
	for _, y := range []float64{0.14, 0.40} {
		y += 0.13 * float64(turn&1)
		d.shapes = append(d.shapes, box(CDark, -0.93, y, -0.57, y+0.07), box(CDark, 0.57, y, 0.93, y+0.07))
	}
	d.shapes = append(d.shapes,
		box(CDark, -0.06+lean, 0.66, 0.06+lean, 0.86), // the wing's post
		box(body, -0.88+lean, 0.52, -0.74+lean, 1.00), box(body, 0.74+lean, 0.52, 0.88+lean, 1.00),
		box(CWing, -0.88+lean, 0.82, 0.88+lean, 0.98),
		oval(CHelmet, -0.15+lean*1.4, 0.94, 0.15+lean*1.4, 1.16),
	)
	return d
}

// SignArt is a board on two posts; its letters are put on by the painter.
func SignArt(face uint8) *Drawing {
	return &Drawing{half: 1.9, tall: 3.3, shapes: []shape{
		box(CPost, -1.45, 0, -1.2, 1.6), box(CPost, 1.2, 0, 1.45, 1.6),
		box(CDark, -1.9, 1.4, 1.9, 3.3),
		box(face, -1.78, 1.52, 1.78, 3.18),
	}}
}

// ArrowArt is a board of two chevrons that point right (the painter turns
// it over for a left bend).
func ArrowArt() *Drawing {
	d := &Drawing{half: 1.5, tall: 2.6, shapes: []shape{
		box(CPost, -0.12, 0, 0.12, 1.0),
		box(CDark, -1.5, 0.9, 1.5, 2.6),
		box(CBoardW, -1.4, 1.0, 1.4, 2.5),
	}}
	for _, x := range []float64{-1.1, 0.1} {
		d.shapes = append(d.shapes,
			quad(CLight, x, x+0.5, 1.0, x+0.7, x+1.2, 1.75),
			quad(CLight, x+0.7, x+1.2, 1.75, x, x+0.5, 2.5))
	}
	return d
}

// TreeArt is a tree.
func TreeArt() *Drawing {
	return &Drawing{half: 2.2, tall: 6.8, shapes: []shape{
		box(CTrunk, -0.28, 0, 0.28, 2.6),
		oval(CLeaf2, -2.2, 1.8, 2.2, 6.8),
		oval(CLeaf, -1.7, 2.6, 2.1, 6.8),
	}}
}

// PostArt is a striped marker.
func PostArt() *Drawing {
	return &Drawing{half: 0.22, tall: 1.3, shapes: []shape{
		box(CKerbB, -0.22, 0, 0.22, 1.3), box(CKerbA, -0.22, 0.35, 0.22, 0.65), box(CKerbA, -0.22, 0.95, 0.22, 1.3),
	}}
}

// StandArt is a grandstand, seen end on and a little along.
func StandArt() *Drawing {
	d := &Drawing{half: 7, tall: 7.5, shapes: []shape{
		box(CBoardW, -7, 0, 7, 1.2),
		box(CDark, -7, 1.2, 7, 6.2),
		box(CPost, -7, 6.6, 7, 7.5),
		box(CPost, -6.9, 6.2, -6.6, 6.6), box(CPost, 6.6, 6.2, 6.9, 6.6),
	}}
	// the crowd: rows of heads in the cars' colours
	for row := 0; row < 5; row++ {
		for col := 0; col < 14; col++ {
			x, y := -6.75+float64(col), 1.5+float64(row)*0.92
			d.shapes = append(d.shapes, box(CBody+uint8((row*5+col*3)%8), x, y, x+0.55, y+0.55))
		}
	}
	return d
}

// GantryArt is the gantry over the line, for a road `half` metres to each
// side; lit is how many of its five lamps are red (6: all green).
func GantryArt(half float64, lit int) *Drawing {
	out := half * 1.3
	d := &Drawing{half: out, tall: 6.6, shapes: []shape{
		box(CPost, -out, 0, -out+0.45, 6.6), box(CPost, out-0.45, 0, out, 6.6),
		box(CDark, -out, 5.0, out, 6.6),
		box(CBoardW, -out+0.5, 5.15, -2.6, 6.45), box(CBoardW, 2.6, 5.15, out-0.5, 6.45),
	}}
	for n := 0; n < 5; n++ {
		cl := uint8(CTyre)
		if lit == 6 {
			cl = CGrassA
		} else if n < lit {
			cl = CLight
		}
		x := -2.0 + float64(n)*0.86
		d.shapes = append(d.shapes, oval(cl, x, 5.4, x+0.6, 6.2))
	}
	return d
}

// Flip is the sprite turned left for right.
func (s *Sprite) Flip() *Sprite {
	out := &Sprite{s.W, s.H, make([]uint8, len(s.Pix))}
	for j := 0; j < s.H; j++ {
		for i := 0; i < s.W; i++ {
			out.Pix[j*s.W+i] = s.Pix[j*s.W+s.W-1-i]
		}
	}
	return out
}

// Map is the sprite with each class put through f.
func (s *Sprite) Map(f func(uint8) uint8) *Sprite {
	out := &Sprite{s.W, s.H, make([]uint8, len(s.Pix))}
	for n, cl := range s.Pix {
		if cl != CNone {
			out.Pix[n] = f(cl)
		}
	}
	return out
}
