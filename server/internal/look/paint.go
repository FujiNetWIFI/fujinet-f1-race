package look

import (
	"fmt"
	"image"
	"image/color"
)

// FovUnits is how much heading the picture is wide: 256ths of the
// backdrop's turn (about sixty degrees).
const FovUnits = 43

// BackOpts is how a machine draws the sky and the far hills.
type BackOpts struct {
	Top    int // the canvas line where the sky begins
	Bands  int // shades of sky (1 to 4)
	Hills  int // the far hills' height, lines (0: none)
	Layers int // 1 or 2 ranges of them
	Clouds bool
	Sun    bool
	Step   int // the backdrop moves this many pixels at a time (0: 1)
	Flat   int // the sky's shades are laid over this many lines (0: the sky's own height)
}

// Shift is how many pixels the backdrop has moved for the car's heading.
func (sc *Scene) Shift(step int) int {
	px := sc.Head * sc.V.W / (FovUnits * 256)
	if step > 1 {
		px = px / step * step
		if sc.Head < 0 {
			px -= step
		}
	}
	return px
}

// Backdrop paints the sky, the clouds and the far hills down to where the
// ground begins.
func (sc *Scene) Backdrop(c *Canvas, o BackOpts) {
	w := sc.V.W
	last := sc.Base - sc.Top // the lowest line of sky
	flat := o.Flat
	if flat == 0 {
		flat = sc.Base - sc.V.N - o.Top + 1
	}
	bands := max(1, min(4, o.Bands))
	for y := o.Top; y <= last; y++ {
		b := bands - 1 - (last-y)*bands/max(1, flat)
		cl := CSky1
		if bands > 1 {
			cl = CSky0 + uint8(max(0, b)*3/(bands-1))
		}
		c.HLine(sc.X0, sc.X0+w, y, cl)
	}
	shift := sc.Shift(o.Step)
	at := func(x int) float64 { return float64(x+shift-w/2) * FovUnits / float64(w) }
	if o.Sun {
		cx, r := w*2/3-shift/4%w, max(3, o.Hills*2/3)
		for j := -r; j <= r; j++ {
			for i := -r; i <= r; i++ {
				if i*i+j*j <= r*r && last-o.Hills/2+j <= last && last-o.Hills/2+j >= o.Top {
					c.Set(sc.X0+((cx+i)%w+w)%w, last-o.Hills/2+j, CSun)
				}
			}
		}
	}
	if o.Clouds {
		// six clouds round the sky, each three ovals; they pass at half
		// the hills' pace
		ch := float64(max(3, flat/6))
		for n, u := range []float64{14, 58, 97, 141, 186, 229} {
			cy := float64(o.Top) + float64(flat)*(0.18+0.13*float64(n*5%3))
			cw := float64(w) / 4.5 * (0.7 + 0.15*float64(n%3))
			for x := 0; x < w; x++ {
				du := at(x)/2 - u
				for du > 64 {
					du -= 128
				}
				for du < -64 {
					du += 128
				}
				dx := du * float64(w) / FovUnits * 2
				if dx < -cw || dx > cw {
					continue
				}
				for y := int(cy - ch); y <= int(cy+ch); y++ {
					in := func(ox, oy, rx, ry float64) bool {
						p, q := (dx-ox*cw)/(rx*cw), (float64(y)-cy-oy*ch)/(ry*ch)
						return p*p+q*q <= 1
					}
					if (in(0, 0.25, 0.5, 0.45) || in(-0.16, -0.1, 0.24, 0.5) || in(0.14, -0.2, 0.2, 0.42)) && y >= o.Top && y <= last {
						c.Set(sc.X0+x, y, CCloud)
					}
				}
			}
		}
	}
	for layer := 0; layer < min(2, o.Layers); layer++ {
		cl := CFar
		if layer == 1 {
			cl = CFar2
		}
		for x := 0; x < w; x++ {
			tall := int(far(layer, at(x))*float64(o.Hills) + 0.5)
			for j := 0; j < tall; j++ {
				if last-j >= o.Top {
					c.Set(sc.X0+x, last-j, cl)
				}
			}
		}
	}
}

// RoadOpts is how a machine draws the ground and the road.
type RoadOpts struct {
	Bands   int     // a band of ground is this many slices long (0: the ground is one colour)
	Road2   bool    // the road's two shades go with the bands
	Kerb    float64 // a kerb's width, of half the road's (0: none)
	KerbMin int     // rows whose kerb would be narrower than this have none (0: 1)
	Line    float64 // the edge lines' width (0: none)
	Dash    float64 // the middle dashes' width (0: none)
	Hold    int     // a band may change no sooner than this many rows after the last
	Chequer bool    // the line across the road at the start
	Cell    int     // a kerb reaches out to the next column that is a multiple of this (0: its own width)
}

// Edge is a row of road as it was painted: for those who must know.
type Edge struct {
	Y      int // the canvas line (the lowest, of Span)
	L, R   int // the road is L up to (not with) R, picture columns
	Kerb   int // each kerb's width
	Band   int // 0 or 1
	KerbOn int // 0: red, 1: white
	Dash   bool
	Seen   bool
}

// Road paints the ground and the road, and says where each row went.
func (sc *Scene) Road(c *Canvas, o RoadOpts) []Edge {
	w, x0 := sc.V.W, sc.X0
	edges := make([]Edge, len(sc.Rows))
	band, since := -1, 1<<30
	limit := sc.Base - sc.Top // lines at or over this are sky
	for i, r := range sc.Rows {
		e := &edges[i]
		want := 0
		if o.Bands > 0 {
			want = r.Slice / o.Bands & 1
		}
		if band < 0 || want != band && since >= o.Hold {
			band, since = want, 0
		}
		since++
		e.Band = band
		e.L = int((r.X - int32(r.HW)<<8 + 0x8000) >> 16)
		e.R = int((r.X + int32(r.HW)<<8 + 0x8000) >> 16)
		e.Kerb = (int(r.HW)*int(o.Kerb*256) + 128<<8) >> 16
		if e.Kerb < max(1, o.KerbMin) {
			e.Kerb = 0
		}
		e.KerbOn = (r.Slice*2 + int(r.Frac>>7)) & 1
		e.Dash = r.Slice&1 == 0
		e.Y = sc.Base - r.Y
		if r.Span == 0 {
			continue
		}
		e.Seen = true
		grass, tar, kerb := CGrassA+uint8(band), CRoadA, CKerbA+uint8(e.KerbOn)
		if o.Road2 {
			tar += uint8(band)
		}
		line := (int(r.HW)*int(o.Line*256) + 128<<8) >> 16
		dash := (int(r.HW)*int(o.Dash*256) + 128<<8) >> 16
		if o.Dash > 0 && dash == 0 && r.HW >= 6<<8 {
			dash = 1
		}
		mid := int((r.X + 0x8000) >> 16)
		for k := 0; k < r.Span; k++ {
			y := e.Y - k
			if y <= limit {
				break
			}
			c.HLine(x0, x0+w, y, grass)
			kl, kr := e.L-e.Kerb, e.R+e.Kerb
			if o.Cell > 0 && e.Kerb > 0 {
				kl = (kl+o.Cell*64)/o.Cell*o.Cell - o.Cell*64
				kr = (kr+o.Cell-1+o.Cell*64)/o.Cell*o.Cell - o.Cell*64
			}
			c.HLine(x0+max(0, kl), x0+min(w, e.L), y, kerb)
			c.HLine(x0+max(0, e.R), x0+min(w, kr), y, kerb)
			c.HLine(x0+max(0, e.L), x0+min(w, e.R), y, tar)
			if line > 0 {
				c.HLine(x0+max(0, e.L), x0+min(w, e.L+line), y, CLine)
				c.HLine(x0+max(0, e.R-line), x0+min(w, e.R), y, CLine)
			}
			if e.Dash && dash > 0 {
				c.HLine(x0+max(0, mid-dash/2), x0+min(w, mid-dash/2+dash), y, CLine)
			}
			if o.Chequer && r.Slice == 0 && r.Frac < 112 && e.R > e.L {
				for x := max(0, e.L); x < min(w, e.R); x++ {
					if ((x-e.L)*12/(e.R-e.L)+int(r.Frac/56))&1 == 0 {
						c.Set(x0+x, y, CLine)
					}
				}
			}
		}
	}
	return edges
}

// Clock is the time as M'SS"HH or, short, M:SS.
func Clock(hundredths int, short bool) string {
	if short {
		return fmt.Sprintf("%d:%02d", hundredths/6000, hundredths/100%60)
	}
	return fmt.Sprintf("%d'%02d\"%02d", hundredths/6000, hundredths/100%60, hundredths%100)
}

// Ordinal is 1ST, 2ND, 3RD, 4TH...
func Ordinal(n int) string {
	suffix := "TH"
	switch {
	case n%10 == 1 && n != 11:
		suffix = "ST"
	case n%10 == 2 && n != 12:
		suffix = "ND"
	case n%10 == 3 && n != 13:
		suffix = "RD"
	}
	return fmt.Sprintf("%d%s", n, suffix)
}

func rgba(v uint32) color.RGBA { return color.RGBA{uint8(v >> 16), uint8(v >> 8), uint8(v), 255} }

// Image is the canvas in the colours rgb gives each class.
func (c *Canvas) Image(rgb *[NClasses]uint32) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, c.W, c.H))
	for n, cl := range c.Pix {
		v := rgb[cl]
		img.Pix[n*4], img.Pix[n*4+1], img.Pix[n*4+2], img.Pix[n*4+3] = uint8(v>>16), uint8(v>>8), uint8(v), 255
	}
	return img
}
