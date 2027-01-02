package main

import (
	"fmt"
	"sort"
	"strings"

	"fujif1/internal/font"
	"fujif1/internal/look"
	"fujif1/internal/road"
)

// bit is the tables of one of the two screens of src/msdos/bit.
func bit(b *look.Bit) {
	c, h := new(text), new(text)
	c.p(head)
	c.p("#include \"bittab.h\"")
	h.p(head)
	h.p("#include <stdint.h>")
	def := func(n string, v int) { h.p("#define %s %d", n, v) }
	arr := func(kind, name string, vals []int) {
		h.p("extern const %s %s[%d];", kind, name, len(vals))
		c.list(fmt.Sprintf("const %s %s[%d]", kind, name, len(vals)), vals)
	}
	v := b.V
	def("W", b.W)
	def("PPB", b.PPB)
	def("V_ROWS", look.BitN)
	def("V_TOP", look.BitTop)
	def("V_CLIP", look.BitClip)
	def("V_THINGS", look.BitThings)
	def("V_LOOK", look.VgaLook)
	def("V_LATX", int(v.LatX))
	def("V_LATD", int(v.LatD)/32)
	def("V_OWNROW", look.VgaOwnRow)
	def("V_OWNUNITS", road.OwnUnits)
	def("V_OWNW", b.OwnW)
	ownH := b.Own(0, 0).H
	def("V_OWNH", ownH)
	def("V_HILLY", look.BitHillY)
	def("V_HILLS", look.BitHills)
	def("V_LAYERS", b.Layers)
	def("V_CLOUDY", look.BitCloudY)
	def("V_CLOUDN", look.BitCloudN)
	def("V_BACK", look.BitBack)
	def("V_SUNX", b.SunX())
	def("V_SUNY", look.BitSunY-look.BitSunR)
	def("V_SUNN", 2*look.BitSunR+1)
	def("N_INKS", look.BitInks)
	var names []string
	for n, k := range map[string]int{"INK_LAMP": look.BitLamp, "INK_B": look.BitInkB, "INK_W": look.BitInkW, "INK_G": look.BitG0, "INK_K": look.BitK0,
		"INK_R": look.BitR0, "INK_LINE": look.BitLine, "INK_CLOUD": look.BitCloud, "INK_FAR": look.BitFar, "INK_FAR2": look.BitFar2,
		"INK_SUN": look.BitSun, "INK_SKY": look.BitSky,
		"K_CAR": look.VgaCar, "K_TREE": look.VgaTree, "K_POST": look.VgaPostK, "K_ARROW": look.VgaArrow, "K_ARROWL": look.VgaArrowL,
		"K_SIGN": look.VgaSign, "K_GANTRY": look.VgaGantry, "K_STAND": look.VgaStand} {
		names = append(names, fmt.Sprintf("#define %s %d", n, k))
	}
	sort.Strings(names)
	h.p("%s", strings.Join(names, "\n"))
	full := func(colour uint8) int { return int(b.Pattern(look.Ink{A: colour, B: colour}, 0)) }
	def("HUD_SKY", full(b.Text[0]))
	def("HUD_FG", full(b.Text[1]))
	def("HUD_HI", full(b.Text[2]))
	dim, dim2 := full(b.Text[3]), full(b.Text[3])
	if b.PPB == 4 { // (dots of it: a whole green one would say go)
		dim, dim2 = dim&0xCC|full(b.Text[0])&0x33, dim&0x33|full(b.Text[0])&0xCC
	}
	def("HUD_DIM", dim)
	def("HUD_DIM2", dim2) // the odd lines'
	def("HUD_RED", full(b.Red.A))
	def("HUD_GREEN", full(b.Green.A))
	def("LAMP_OFF", full(b.Dark.A))

	var z, hw, outer, dash, ddx, ddy []int
	for k := 0; k < look.BitN; k++ {
		cut := b.Cut(k)
		z, hw, outer, dash = append(z, int(v.Z[k])), append(hw, cut.HW), append(outer, cut.HW+cut.Kerb), append(dash, cut.Dash)
	}
	for k := range v.DDX {
		ddx, ddy = append(ddx, int(v.DDX[k])/32), append(ddy, int(v.DDY[k])/4)
	}
	arr("uint16_t", "v_z", z)
	arr("uint8_t", "v_hw", hw)
	arr("uint8_t", "v_out", outer)
	arr("uint8_t", "v_dash", dash)
	// A kerb's pieces (eng.c's eng_theme makes them): where a row's are, by
	// how wide it is.
	most := 0
	var pc []int
	for k := range hw {
		most = max(most, outer[k]-hw[k])
		pc = append(pc, (outer[k]-hw[k])*b.PPB*8)
	}
	if (most+2*b.PPB-2)/b.PPB > 7 {
		check(fmt.Errorf("%s: a kerb is more than seven bytes", b.Name))
	}
	def("V_KERBS", most+1)
	arr("uint16_t", "v_pc", pc)
	// ...and for the line's way straight through: words, by twice the row; the
	// dash's half, and where its pieces are; the first row too narrow for it.
	var half, dp []int
	wide, far := 0, 0
	for k := range hw {
		half, dp = append(half, dash[k]/2), append(dp, dash[k]*b.PPB*4)
		wide = max(wide, dash[k])
		if hw[k] >= b.PPB+1 {
			far = k + 1
		}
	}
	if (wide+2*b.PPB-2)/b.PPB > 3 {
		check(fmt.Errorf("%s: the dash is more than three bytes", b.Name))
	}
	def("V_DASHES", wide+1)
	def("V_FAR", far)
	arr("uint16_t", "v_xo", outer)
	arr("uint16_t", "v_xi", hw)
	arr("uint16_t", "v_dh", half)
	arr("uint16_t", "v_dp", dp)
	arr("int16_t", "v_ddx", ddx)
	arr("int16_t", "v_ddy", ddy)

	// Are the odd lines' bytes the even ones'?
	pars := 1
	for _, name := range []string{"day", "dusk", "desert"} {
		for _, k := range b.Inks(name) {
			if b.Pattern(k, 0) != b.Pattern(k, 1) {
				pars = 2
			}
		}
	}
	def("V_PARS", pars)
	// The inks' bytes: a theme's on the even lines, then on the odd.
	var pats, liv []int
	for _, name := range []string{"day", "dusk", "desert"} {
		inks := b.Inks(name)
		for odd := 0; odd < 2; odd++ {
			for _, k := range inks {
				pats = append(pats, int(b.Pattern(k, odd)))
			}
		}
	}
	arr("uint8_t", "v_pat", pats)
	for _, l := range b.Livery { // a car's: its body's even and odd, its wings'
		for _, k := range l {
			liv = append(liv, int(b.Pattern(k, 0)), int(b.Pattern(k, 1)))
		}
	}
	arr("uint8_t", "v_livery", liv)

	// The backdrop, a line at a time, the hills' and then the clouds': runs of
	// an ink, each how many pixels (at most 255) and which, all the way round.
	var back, backAt, sun []int
	row := func(ink func(x int) int) {
		backAt = append(backAt, len(back))
		for x := 0; x < look.BitBack*b.PPB; {
			n := x
			for n < look.BitBack*b.PPB && n-x < 255 && ink(n) == ink(x) {
				n++
			}
			back = append(back, n-x, ink(x))
			x = n
		}
	}
	for l := 0; l < look.BitHills; l++ {
		row(func(x int) int {
			ink := look.BitSky + (look.BitHillY-look.BitHills+l)/25
			for n := 0; n < b.Layers; n++ {
				if b.Hill(n, x) >= look.BitHills-l {
					ink = look.BitFar + n
				}
			}
			return ink
		})
	}
	for l := 0; l < look.BitCloudN; l++ {
		row(func(x int) int {
			for n := range look.VgaClouds {
				if x0, x1 := b.CloudAt(n, l); x >= x0 && x < x1 {
					return look.BitCloud
				}
			}
			return look.BitSky + (look.BitCloudY+l)/25
		})
	}
	for n := 0; n < 2*look.BitSunR+1; n++ {
		sun = append(sun, b.SunAt(look.BitSunY-look.BitSunR+n))
	}
	arr("uint8_t", "v_back", back)
	arr("uint16_t", "v_back_at", backAt)
	arr("uint8_t", "v_sun", sun)

	// The pictures: for each its lines' places, the lowest line's first; a
	// line: how many pixels are clear before it and where it ends, then its
	// runs, each a byte, its length + its ink * 16 (0: clear), a 0 last. A
	// line that is another's is there once.
	var seg []int
	have := map[string]int{}
	pack := func(p *look.VgaPic) int {
		base := len(seg)
		seg = append(seg, make([]int, 2*p.H)...)
		for j := 0; j < p.H; j++ {
			row := p.Pix[j*p.W : j*p.W+p.W]
			l, r := 0, p.W
			for l < p.W && row[l] == 0 {
				l++
			}
			for r > l && row[r-1] == 0 {
				r--
			}
			if l == p.W {
				l, r = 0, 0
			}
			rec := []int{l, r}
			for x := l; x < r; {
				n := x
				for n < r && row[n] == row[x] && n-x < 15 {
					n++
				}
				rec = append(rec, n-x|int(row[x])<<4)
				x = n
			}
			rec = append(rec, 0)
			key := fmt.Sprint(rec)
			o, ok := have[key]
			if !ok {
				o = len(seg)
				have[key] = o
				seg = append(seg, rec...)
			}
			k := base + 2*(p.H-1-j)
			seg[k], seg[k+1] = o&255, o>>8
		}
		return base
	}
	var pw, ph, po, wi []int
	for k := 0; k < look.VgaKinds; k++ {
		for n := range b.Widths {
			if p := b.PicOf(k, n); p != nil {
				pw, ph, po = append(pw, p.W), append(ph, p.H), append(po, pack(p))
			} else {
				pw, ph, po = append(pw, 0), append(ph, 0), append(po, 0)
			}
		}
		for r := 0; r < look.BitN; r++ {
			wi = append(wi, b.Width(k, r)&255)
		}
	}
	def("V_WIDTHS", len(b.Widths))
	arr("uint8_t", "v_pic_w", pw)
	arr("uint8_t", "v_pic_h", ph)
	arr("uint16_t", "v_pic_at", po)
	arr("uint8_t", "v_size", wi)

	// The player's own: straight, right, left; then for each of the three, its lowest line first, between which
	// bytes of the screen it is, and between which there is nothing but it (a
	// word: from, and to * 256; 255 and 0: nowhere); and for each of the six,
	// the bytes that are others than in its tyres' other turn.
	var own, span, all, tat []int
	turn := []int{}
	x0 := b.OwnX()
	day := b.Inks("day")
	for _, s := range []int{0, 1, -1} {
		p, q := b.Own(s, 0), b.Own(s, 1)
		own = append(own, pack(p))                   // (the other turn is v_turn's)
		at := func(p *look.VgaPic, j, x int) uint8 { // (x on the screen)
			if x < x0 || x >= x0+p.W {
				return 0
			}
			return p.Pix[j*p.W+x-x0]
		}
		for j := p.H - 1; j >= 0; j-- {
			a, e := 999, 0              // where it is
			best, from, to := 0, 255, 0 // the longest run of bytes that are all car
			run := 0
			for n := 0; n < 80; n++ {
				some, whole := false, true
				for x := n * b.PPB; x < (n+1)*b.PPB; x++ {
					some = some || at(p, j, x) != 0
					whole = whole && at(p, j, x) != 0
				}
				if some {
					a, e = min(a, n), n+1
				}
				if run++; !whole {
					run = 0
				}
				if run > best {
					best, from, to = run, n+1-run, n+1
				}
			}
			if e == 0 {
				a = 255
			}
			span, all = append(span, a|e<<8), append(all, from|to<<8)
		}
		for turned, pic := range []*look.VgaPic{p, q} { // to this turn: each byte's place on the screen, and it
			other := []*look.VgaPic{q, p}[turned]
			tat = append(tat, len(turn))
			for j := 0; j < p.H; j++ {
				y := look.BitH - look.VgaOwnRow - p.H + j
				for n := 0; n < 80; n++ {
					v, diff := 0, false
					for x := n * b.PPB; x < (n+1)*b.PPB; x++ {
						diff = diff || at(pic, j, x) != at(other, j, x)
						v <<= 8 / b.PPB
						if k := at(pic, j, x); k >= look.BitFirst {
							v |= int(b.Pattern(day[k], y&1)) >> ((b.PPB - 1 - x%b.PPB) * 8 / b.PPB) & (1<<(8/b.PPB) - 1)
						}
					}
					if diff {
						o := y&1<<13 + y>>1*80 + n
						turn = append(turn, o&255, o>>8, v)
					}
				}
			}
			turn = append(turn, 255, 255)
		}
	}
	for _, theme := range []string{"dusk", "desert"} { // (one table for all of them)
		for k := look.BitFirst; k < 16; k++ {
			if k <= look.BitFirst+1 && b.Inks(theme)[k] != day[k] {
				check(fmt.Errorf("%s: the tyres' inks are another on %s", b.Name, theme))
			}
		}
	}
	wide = 0
	for _, s := range span {
		wide = max(wide, s>>8-s&255)
	}
	def("V_OWNB", wide)
	arr("uint16_t", "v_own_at", own)
	arr("uint16_t", "v_own_s", span)
	arr("uint16_t", "v_own_all", all)
	arr("uint16_t", "v_turn_at", tat)
	arr("uint8_t", "v_turn", turn)
	if b.PPB == 2 { // the words' letters: six lines of four dots, a line a byte's low half
		var f []int
		for ch := 0; ch < 96; ch++ {
			at := ch
			if at >= 64 {
				at -= 32
			}
			for y := 0; y < 6; y++ {
				f = append(f, int(font.A4x6[at][y]>>4))
			}
		}
		arr("uint8_t", "v_font", f)
	}
	if len(seg) > 65520 {
		check(fmt.Errorf("%s: the pictures are %d bytes", b.Name, len(seg)))
	}
	h.p("extern const uint8_t __far v_pix[];")
	c.list(fmt.Sprintf("const uint8_t __far v_pix[%d]", len(seg)), seg)
	fmt.Printf("pcgen: %s's pictures: %d bytes\n", b.Name, len(seg))
	dir := b.Name + "/"
	write(dir+"bittab.c", c)
	write(dir+"bittab.h", h)
	i := new(text) // the numbers alone, for the assembly
	i.p("; GENERATED by server/cmd/pcgen.")
	for _, l := range strings.Split(h.String(), "\n") {
		if f := strings.Fields(l); len(f) == 3 && f[0] == "#define" {
			i.p("%s = %s", f[1], f[2])
		}
	}
	write(dir+"bittab.inc", i)
}
