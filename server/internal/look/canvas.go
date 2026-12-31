package look

import "fujif1/internal/font"

// Canvas is a picture in classes.
type Canvas struct {
	W, H int
	Pix  []uint8
}

func NewCanvas(w, h int) *Canvas { return &Canvas{w, h, make([]uint8, w*h)} }

func (c *Canvas) At(x, y int) uint8 {
	if x < 0 || y < 0 || x >= c.W || y >= c.H {
		return CNone
	}
	return c.Pix[y*c.W+x]
}

func (c *Canvas) Set(x, y int, cl uint8) {
	if x >= 0 && y >= 0 && x < c.W && y < c.H {
		c.Pix[y*c.W+x] = cl
	}
}

// HLine paints row y from x0 up to (not with) x1.
func (c *Canvas) HLine(x0, x1, y int, cl uint8) {
	if y < 0 || y >= c.H {
		return
	}
	for x := max(0, x0); x < min(c.W, x1); x++ {
		c.Pix[y*c.W+x] = cl
	}
}

func (c *Canvas) Rect(x0, y0, x1, y1 int, cl uint8) {
	for y := y0; y < y1; y++ {
		c.HLine(x0, x1, y, cl)
	}
}

// Put draws sprite s with its left top corner at (x, y); clear stays.
func (c *Canvas) Put(s *Sprite, x, y int) {
	for j := 0; j < s.H; j++ {
		for i := 0; i < s.W; i++ {
			if cl := s.Pix[j*s.W+i]; cl != CNone {
				c.Set(x+i, y+j, cl)
			}
		}
	}
}

// Font is a set of letters.
type Font struct {
	W, H   int // a letter's cell
	Glyph  func(ch byte, row int) uint16
	GlyphW int // dots in a row of a glyph (bit GlyphW-1 the leftmost)
}

func upper(ch byte) byte {
	if ch >= 'a' && ch <= 'z' {
		ch -= 32
	}
	if ch < 0x20 || ch > 0x5F {
		ch = '?'
	}
	return ch
}

// The fonts: eight by eight, five by seven in a cell of six by eight, four
// by six (five rows drawn) in a cell of four by six, three by five in four
// by six.
var (
	Font8 = &Font{8, 8, func(ch byte, row int) uint16 { return uint16(font.F8[int(upper(ch)-0x20)*8+row]) }, 8}
	Font6 = &Font{6, 8, func(ch byte, row int) uint16 {
		if row >= 7 {
			return 0
		}
		return uint16(font.A5x7[upper(ch)-0x20][row]) << 1
	}, 6}
	Font4 = &Font{4, 6, func(ch byte, row int) uint16 { return uint16(font.A4x6[upper(ch)-0x20][row] >> 4) }, 4}
	Font3 = &Font{4, 6, func(ch byte, row int) uint16 {
		if row >= 5 {
			return 0
		}
		return uint16(font.A3x5[upper(ch)-0x20][row]) << 1
	}, 4}
)

// Text writes s at (x, y) in font f: fg on bg (bg CNone leaves what is
// there), each dot wide by tall pixels.
func (c *Canvas) Text(f *Font, x, y int, s string, fg, bg uint8, wide, tall int) {
	for n := 0; n < len(s); n++ {
		for row := 0; row < f.H; row++ {
			bits := f.Glyph(s[n], row)
			for col := 0; col < f.W; col++ {
				cl := bg
				if col < f.GlyphW && bits>>(f.GlyphW-1-col)&1 != 0 {
					cl = fg
				}
				if cl == CNone {
					continue
				}
				c.Rect(x+(n*f.W+col)*wide, y+row*tall, x+(n*f.W+col+1)*wide, y+(row+1)*tall, cl)
			}
		}
	}
}
