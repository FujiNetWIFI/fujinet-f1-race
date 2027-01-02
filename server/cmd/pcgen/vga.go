package main

import (
	"fmt"
	"sort"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/road"
)

// vga is the tables of the VGA's picture.
func vga() {
	c, h := new(text), new(text)
	c.p(head)
	c.p("#include \"vgatab.h\"")
	h.p(head)
	h.p("#include <stdint.h>")
	h.p("#ifndef FAR")
	h.p("#define FAR __far")
	h.p("#endif")
	def := func(n string, v int) { h.p("#define %s %d", n, v) }
	arr := func(kind, name string, vals []int) {
		h.p("extern const %s %s[%d];", kind, name, len(vals))
		c.list(fmt.Sprintf("const %s %s[%d]", kind, name, len(vals)), vals)
	}
	v := look.VgaView
	def("V_ROWS", look.VgaN)
	def("V_TOP", look.VgaTop)
	def("V_PAIRS", look.VgaPairs)
	def("V_CLIP", look.VgaClip)
	def("V_THINGS", look.VgaThings)
	def("V_LOOK", look.VgaLook)
	def("V_LATX", int(v.LatX))
	def("V_LATD", int(v.LatD)/32)
	def("V_OWNROW", look.VgaOwnRow)
	def("V_OWNUNITS", road.OwnUnits)
	def("INK_FIRST", look.VgaFirst)
	def("V_OWNW", look.VgaOwnW)
	def("V_OWNH", look.VgaOwn(0, 0).H)
	def("V_HILLY", look.VgaHillY)
	def("V_SUNX", look.VgaSunX)
	var names []string
	for n, k := range map[string]int{"INK_LINE0": look.VgaLine0, "INK_FLATG": look.VgaFlatG, "INK_FLATR": look.VgaFlatR, "INK_SKY": look.VgaSky,
		"INK_CLOUD": look.VgaCloud, "INK_FAR": look.VgaFar, "INK_FAR2": look.VgaFar2, "INK_SUN": look.VgaSun, "INK_RED": look.VgaRed,
		"INK_WHITE": look.VgaWhite, "INK_BLACK": look.VgaBlack, "INK_LIGHT": look.VgaLight, "INK_GREEN": look.VgaBody + 2, "INK_DIM": look.VgaDim,
		"INK_BRIGHT": look.VgaBright, "INK_YELLOW": look.VgaYellow, "LAMP0": look.VgaLamp, "INK_B": look.VgaInkB, "INK_W": look.VgaInkW,
		"K_CAR": look.VgaCar, "K_TREE": look.VgaTree, "K_POST": look.VgaPostK, "K_ARROW": look.VgaArrow, "K_ARROWL": look.VgaArrowL,
		"K_SIGN": look.VgaSign, "K_GANTRY": look.VgaGantry, "K_STAND": look.VgaStand} {
		names = append(names, fmt.Sprintf("#define %s %d", n, k))
	}
	sort.Strings(names)
	h.p("%s", strings.Join(names, "\n"))
	var z, hw, kerb, edge, dash, ddx, ddy []int
	for k := 0; k < look.VgaN; k++ {
		cut := look.VgaCutOf(k)
		z, hw, kerb, edge, dash = append(z, int(v.Z[k])), append(hw, cut.HW), append(kerb, cut.Kerb), append(edge, cut.Edge), append(dash, cut.Dash)
	}
	for b := range v.DDX {
		ddx, ddy = append(ddx, int(v.DDX[b])/32), append(ddy, int(v.DDY[b])/4)
	}
	arr("uint16_t", "v_z", z)
	arr("uint8_t", "v_hw", hw)
	arr("uint8_t", "v_kerb", kerb)
	arr("uint8_t", "v_edge", edge)
	arr("uint8_t", "v_dash", dash)
	var outer, inner []int // from the road's middle to its kerbs' far edges, and to its edge lines' near ones
	for k := range hw {
		outer, inner = append(outer, hw[k]+kerb[k]), append(inner, hw[k]-edge[k])
	}
	arr("uint8_t", "v_out", outer)
	arr("uint8_t", "v_in", inner)
	arr("int16_t", "v_ddx", ddx)
	arr("int16_t", "v_ddy", ddy)
	var liv []int
	for _, l := range look.VgaLivery {
		liv = append(liv, int(l[0]), int(l[1]))
	}
	arr("uint8_t", "v_livery", liv)

	// What changes along the lines over the road: for each of the screen's
	// lines down to the hills' last, where in v_edges its changes are (0xFFFF:
	// it has none) and how many: a place in the backdrop, and what is from
	// there on (0 the sky, else a colour), in order.
	var edges, at, n, shade, sun []int
	for y := 0; y < look.VgaHillY; y++ {
		shade = append(shade, look.VgaSky+look.VgaShade(y))
		sun = append(sun, look.VgaSunAt(y))
		ink := func(x int) int {
			if up := look.VgaHillY - y; up <= look.VgaHill(1, x) {
				return look.VgaFar2
			} else if up <= look.VgaHill(0, x) {
				return look.VgaFar
			}
			if l := y - look.VgaCloudY; l >= 0 && l < look.VgaCloudN {
				for k := range look.VgaClouds {
					if x0, x1 := look.VgaCloudAt(k, l); x >= x0 && x < x1 {
						return look.VgaCloud
					}
				}
			}
			return 0
		}
		first := len(edges) / 2
		for x := 0; x < look.VgaBack; x++ {
			if i := ink(x); i != ink((x+look.VgaBack-1)%look.VgaBack) {
				edges = append(edges, x, i)
			}
		}
		k := len(edges)/2 - first
		if k == 0 && ink(0) != 0 { // (one colour all along: one change, to itself)
			edges = append(edges, 0, ink(0))
			k = 1
		}
		if k == 0 {
			first = 0xFFFF
		}
		at, n = append(at, first), append(n, k)
	}
	arr("uint16_t", "v_edges", edges)
	arr("uint16_t", "v_edge_at", at)
	arr("uint8_t", "v_edge_n", n)
	arr("uint8_t", "v_shade", shade)
	arr("uint8_t", "v_sun", sun)

	// The palettes: the themes', six bits a colour; then the words' screens'.
	var dac []int
	for _, name := range []string{"day", "dusk", "desert"} {
		p := look.VgaPalette(look.ThemeOf(name))
		for _, rgb := range p {
			dac = append(dac, int(rgb>>18&63), int(rgb>>10&63), int(rgb>>2&63))
		}
	}
	h.p("extern const uint8_t FAR v_dac[3][768];")
	c.p("const uint8_t FAR v_dac[3][768] = {")
	for n := 0; n < 3; n++ {
		s := ""
		for _, b := range dac[n*768 : n*768+768] {
			s += fmt.Sprint(b, ",")
		}
		c.p("  {%s},", s)
	}
	c.p("};")

	// The screens of words' sixteen (src/msdos/vga/text.c).
	day := look.VgaPalette(look.ThemeOf("day"))
	words := []uint32{0x000000, 0x0C1838, 0xFFFFFF, 0xFFE040, 0xB01020, 0xC8C8D0, 0x8890A8, 0x000000}
	for _, l := range look.VgaLivery {
		words = append(words, day[l[0]])
	}
	var wd []int
	for _, rgb := range words {
		wd = append(wd, int(rgb>>18&63), int(rgb>>10&63), int(rgb>>2&63))
	}
	arr("uint8_t", "v_text", wd)

	// The pictures: for each its lines' places; a line: how many pixels are
	// clear before it and where it ends, then its runs, each a length and an
	// ink (0: clear), a length of 0 last.
	var seg [2][]int
	pack := func(s int, p *look.VgaPic) int {
		base := len(seg[s])
		seg[s] = append(seg[s], make([]int, 2*p.H)...)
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
			o := len(seg[s])
			seg[s][base+2*j], seg[s][base+2*j+1] = o&255, o>>8
			seg[s] = append(seg[s], l, r)
			for x := l; x < r; {
				n := x
				for n < r && row[n] == row[x] {
					n++
				}
				seg[s] = append(seg[s], n-x, int(row[x]))
				x = n
			}
			seg[s] = append(seg[s], 0)
		}
		return base
	}
	kindSeg := []int{0, 1, 0, 0, 0, 0, 0, 0, 1, 1}
	var pw, ph, po, wi []int
	widths := len(look.VgaWidths)
	for k := 0; k < look.VgaKinds; k++ {
		for n := 0; n < widths; n++ {
			p := look.VgaPicOf(k, n)
			if p == nil {
				pw, ph, po = append(pw, 0), append(ph, 0), append(po, 0)
				continue
			}
			pw, ph, po = append(pw, p.W), append(ph, p.H), append(po, pack(kindSeg[k], p))
		}
		for r := 0; r < look.VgaN; r++ {
			wi = append(wi, look.VgaWidth(k, r)&255)
		}
	}
	def("V_WIDTHS", widths)
	arr("uint8_t", "v_pic_w", pw)
	arr("uint8_t", "v_pic_h", ph)
	arr("uint16_t", "v_pic_at", po)
	arr("uint8_t", "v_pic_seg", kindSeg)
	var own []int // straight, right, left; each in two turns of its tyres
	for _, s := range []int{0, 1, -1} {
		for turn := 0; turn < 2; turn++ {
			own = append(own, pack(0, look.VgaOwn(s, turn)))
		}
	}
	arr("uint16_t", "v_own_at", own)
	// ...and from each of them to the other turn of its tyres, what changes:
	// for each line, its place here (0: nothing), then how many pixels (0: no
	// more), how many are passed over before them, and their ink.
	turned := []int{0}
	var tat []int
	for _, s := range []int{0, 1, -1} {
		for turn := 0; turn < 2; turn++ {
			a, b := look.VgaOwn(s, turn), look.VgaOwn(s, turn^1)
			base := len(turned)
			tat = append(tat, base)
			turned = append(turned, make([]int, 2*a.H)...)
			for j := 0; j < a.H; j++ {
				ra, rb := a.Pix[j*a.W:j*a.W+a.W], b.Pix[j*b.W:j*b.W+b.W]
				from, any := 0, false
				for x := 0; x < a.W; {
					if ra[x] == rb[x] {
						x++
						continue
					}
					n := x
					for n < a.W && ra[n] != rb[n] && rb[n] == rb[x] {
						if ra[n] == 0 || rb[n] == 0 || rb[n] < 8 {
							check(fmt.Errorf("the player's car: a turn of its tyres changes its outline"))
						}
						n++
					}
					if !any {
						any = true
						o := len(turned)
						turned[base+2*j], turned[base+2*j+1] = o&255, o>>8
					}
					turned = append(turned, n-x, x-from, int(rb[x]))
					from, x = n, n
				}
				if any {
					turned = append(turned, 0)
				}
			}
		}
	}
	arr("uint16_t", "v_turn_at", tat)
	arr("uint8_t", "v_turn", turned)
	h.p("extern const uint8_t v_size[%d][%d];", look.VgaKinds, look.VgaN)
	c.p("const uint8_t v_size[%d][%d] = {", look.VgaKinds, look.VgaN)
	for k := 0; k < look.VgaKinds; k++ {
		s := ""
		for _, b := range wi[k*look.VgaN : (k+1)*look.VgaN] {
			s += fmt.Sprint(b, ",")
		}
		c.p("  {%s},", s)
	}
	c.p("};")
	for n := range seg {
		if len(seg[n]) > 65520 {
			check(fmt.Errorf("the pictures of segment %d are %d bytes", n, len(seg[n])))
		}
		h.p("extern const uint8_t FAR v_pix%d[];", n)
		c.list(fmt.Sprintf("const uint8_t FAR v_pix%d[%d]", n, len(seg[n])), seg[n])
		fmt.Printf("pcgen: pictures %d: %d bytes\n", n, len(seg[n]))
	}
	write("vga/vgatab.c", c)
	write("vga/vgatab.h", h)
	i := new(text) // the numbers alone, for the assembly
	i.p("; GENERATED by server/cmd/pcgen.")
	for _, l := range strings.Split(h.String(), "\n") {
		if f := strings.Fields(l); len(f) == 3 && f[0] == "#define" && f[1] != "FAR" {
			i.p("%s = %s", f[1], f[2])
		}
	}
	write("vga/vgatab.inc", i)
}
