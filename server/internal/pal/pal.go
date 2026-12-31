// Package pal is the colours each machine can show, as its screen shows
// them, and the nearest of them to a colour that is wanted.
package pal

import "math"

// NES is the picture chip's 64 colours as an NTSC set shows them.
var NES = [64]uint32{
	0x666666, 0x002A88, 0x1412A7, 0x3B00A4, 0x5C007E, 0x6E0040, 0x6C0600, 0x561D00,
	0x333500, 0x0B4800, 0x005200, 0x004F08, 0x00404D, 0x000000, 0x000000, 0x000000,
	0xADADAD, 0x155FD9, 0x4240FF, 0x7527FE, 0xA01ACC, 0xB71E7B, 0xB53120, 0x994E00,
	0x6B6D00, 0x388700, 0x0C9300, 0x008F32, 0x007C8D, 0x000000, 0x000000, 0x000000,
	0xFFFEFF, 0x64B0FF, 0x9290FF, 0xC676FF, 0xF36AFF, 0xFE6ECC, 0xFE8170, 0xEA9E22,
	0xBCBE00, 0x88D800, 0x5CE430, 0x45E082, 0x48CDDE, 0x4F4F4F, 0x000000, 0x000000,
	0xFFFEFF, 0xC0DFFF, 0xD3D2FF, 0xE8C8FF, 0xFBC2FF, 0xFEC4EA, 0xFECCC5, 0xF7D8A5,
	0xE4E594, 0xCFEF96, 0xBDF4AB, 0xB3F3CC, 0xB5EBF2, 0xB8B8B8, 0x000000, 0x000000,
}

// TMS is the TMS9918A's fifteen colours and its clear one (MAME's values).
var TMS = [16]uint32{
	0x000000, 0x000000, 0x21C842, 0x5EDC78, 0x5455ED, 0x7D76FC, 0xD4524D, 0x42EBF5,
	0xFC5554, 0xFF7978, 0xD4C154, 0xE6CE80, 0x21B03B, 0xC95BBA, 0xCCCCCC, 0xFFFFFF,
}

// Intv is the Intellivision's sixteen as jzIntv shows them.
var Intv = [16]uint32{
	0x000000, 0x002DFF, 0xFF3D10, 0xC9CFAB, 0x386B3F, 0x00A756, 0xFAEA50, 0xFFFCFF,
	0xBDACC8, 0x24B8FF, 0xFFB41F, 0x546E00, 0xFF4E57, 0xA496FF, 0x75CC80, 0xB51A58,
}

// O2 is the Odyssey 2's sixteen (MAME's, calibrated to a real Videopac).
var O2 = [16]uint32{
	0x000000, 0x790000, 0x006D07, 0x77670B, 0x1A37BE, 0x94309F, 0x2AAABE, 0xCECECE,
	0x676767, 0xC75151, 0x56C469, 0xC6B86A, 0x5C80F6, 0xDC84E8, 0x77E6EB, 0xFFFFFF,
}

// Arcadia is the Arcadia 2001's eight.
var Arcadia = [8]uint32{0xFFFFFF, 0xFFFF00, 0x00FFFF, 0x00FF00, 0xFF00FF, 0xFF0000, 0x0000FF, 0x000000}

// ChF is the Channel F's four row palettes, four values each (MAME's): a
// pixel is the row's own colour, blue, red or green; the first palette is
// black and white.
var ChF = [4][4]uint32{
	{0x101010, 0xFDFDFD, 0xFDFDFD, 0xFDFDFD},
	{0xCED0FF, 0x4B3FF3, 0xFF3153, 0x02CC5D},
	{0xE0E0E0, 0x4B3FF3, 0xFF3153, 0x02CC5D},
	{0x91FFA6, 0x4B3FF3, 0xFF3153, 0x02CC5D},
}

// Apple2 is the Apple II's sixteen (AppleWin's values), in lo-res order.
var Apple2 = [16]uint32{
	0x000000, 0x9D0966, 0x555500, 0xF25E00, 0x008000, 0x808080, 0x38CB00, 0xD5D51A,
	0x2A2AE5, 0xC734FF, 0xC0C0C0, 0xFF89E5, 0x0DA1FF, 0xAAAAFF, 0x62F699, 0xFFFFFF,
}

// VDG is the MC6847's eight colours (MAME's measured palette): green,
// yellow, blue, red; buff, cyan, magenta, orange.
var VDG = [8]uint32{0x30D200, 0xC1E500, 0x4C3AB4, 0x9A3236, 0xC1C1C1, 0x41AF71, 0xC84EF0, 0xD47F00}

// CGA is the IBM colour card's sixteen.
var CGA = [16]uint32{
	0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xAA5500, 0xAAAAAA,
	0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF,
}

// ZX is the Spectrum's eight hues, plain and BRIGHT (index 8 and up).
var ZX = func() (all [16]uint32) {
	for n := range all {
		level := uint32(0xD7)
		if n >= 8 {
			level = 0xFF
		}
		var v uint32
		if n&1 != 0 {
			v |= level
		}
		if n&2 != 0 {
			v |= level << 16
		}
		if n&4 != 0 {
			v |= level << 8
		}
		all[n] = v
	}
	return
}()

// Six2 is a palette of two bits a gun (the Master System's 64, the GIME's
// RGB 64): index = blue<<4 | green<<2 | red.
var Six2 = func() (all [64]uint32) {
	for n := range all {
		lev := func(v int) uint32 { return uint32(v&3) * 85 }
		all[n] = lev(n)<<16 | lev(n>>2)<<8 | lev(n>>4)
	}
	return
}()

// Astro is the Astrocade's 256 as MAME shows them: a hue in the high five
// bits, one of eight luminances in the low three.
var Astro = func() (all [256]uint32) {
	for value := range all {
		hue, luma := value>>3, 2*(value&7)
		angle := float64(hue) / 32 * 2 * math.Pi
		var redDiff, blueDiff float32
		if hue != 0 {
			redDiff, blueDiff = float32(0.75*math.Sin(angle)), float32(1.15*math.Cos(angle))
		}
		level := float32(luma) / 15
		clamp := func(v float32) uint32 { return uint32(max(0, min(255, int(v*255)))) }
		red := clamp(redDiff + level)
		green := clamp((level - 0.299*(redDiff+level) - 0.114*(blueDiff+level)) / 0.587)
		blue := clamp(blueDiff + level)
		all[value] = red<<16 | green<<8 | blue
	}
	return
}()

// Four4 is a colour of four bits a gun (the Apple IIgs): the nearest to rgb.
func Four4(rgb uint32) uint32 {
	q := func(v uint32) uint32 { return ((v&255)*15 + 127) / 255 * 17 }
	return q(rgb>>16)<<16 | q(rgb>>8)<<8 | q(rgb)
}

// Six6 is VGA's colour of six bits a gun nearest to rgb.
func Six6(rgb uint32) uint32 {
	q := func(v uint32) uint32 { return ((v&255)*63 + 127) / 255 * 255 / 63 }
	return q(rgb>>16)<<16 | q(rgb>>8)<<8 | q(rgb)
}

// lab is a colour in OKLab, where distances are close to how different two
// colours look.
type lab struct{ l, a, b float64 }

func toLab(rgb uint32) lab {
	lin := func(v uint32) float64 {
		c := float64(v&255) / 255
		if c <= 0.04045 {
			return c / 12.92
		}
		return math.Pow((c+0.055)/1.055, 2.4)
	}
	red, green, blue := lin(rgb>>16), lin(rgb>>8), lin(rgb)
	long := math.Cbrt(0.4122214708*red + 0.5363325363*green + 0.0514459929*blue)
	mid := math.Cbrt(0.2119034982*red + 0.6806995451*green + 0.1073969566*blue)
	short := math.Cbrt(0.0883024619*red + 0.2817188376*green + 0.6299787005*blue)
	return lab{
		l: 0.2104542553*long + 0.7936177850*mid - 0.0040720468*short,
		a: 1.9779984951*long - 2.4285922050*mid + 0.4505937099*short,
		b: 0.0259040371*long + 0.7827717662*mid - 0.8086757660*short,
	}
}

// Diff is how different two colours look: about 2 is the least anyone sees
// side by side.
func Diff(one, two uint32) float64 {
	p, q := toLab(one), toLab(two)
	return 100 * math.Sqrt((p.l-q.l)*(p.l-q.l)+(p.a-q.a)*(p.a-q.a)+(p.b-q.b)*(p.b-q.b))
}

// Nearest is the index in set of the colour that looks most like rgb. A
// colour with no hue in it (a grey, a black) is not given one: OKLab alone
// would take a dark brown for a dark grey.
func Nearest(set []uint32, rgb uint32) int {
	want := toLab(rgb)
	weight := 1.0
	if want.a*want.a+want.b*want.b < 0.03*0.03 {
		weight = 6
	}
	best, at := math.MaxFloat64, 0
	for n, have := range set {
		q := toLab(have)
		d := (want.l-q.l)*(want.l-q.l) + weight*((want.a-q.a)*(want.a-q.a)+(want.b-q.b)*(want.b-q.b))
		if d < best {
			best, at = d, n
		}
	}
	return at
}

// Mix is the colour halfway between two (what a fine checker of them looks
// like from a chair).
func Mix(one, two uint32) uint32 {
	h := func(shift uint) uint32 {
		lin := func(v uint32) float64 { return math.Pow(float64(v>>shift&255)/255, 2.2) }
		return uint32(math.Pow((lin(one)+lin(two))/2, 1/2.2)*255+0.5) << shift
	}
	return h(16) | h(8) | h(0)
}
