// a78gen writes the Atari 7800 client's tables from the server's own: the
// road's rows as ready-made strips, the pictures of the cars and of what
// stands beside the road, the backdrop, the letters, the view's sums, the
// car model, the colours. What the reference draws (internal/look/a78.go)
// and what the client shows come from the same numbers.
//
// MARIA reads a zone's line n (of h, from the top) at a header's address
// and h-1-n pages on: so everything it shows is kept a line a page, its
// last line lowest, in "columns" of a block of pages. The packer here
// finds each picture its columns.
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"fujif1/internal/car"
	"fujif1/internal/font"
	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "a78gen:", err)
		os.Exit(1)
	}
}

// pack is inks, four to a byte, the first in the top two bits.
func pack(inks []uint8) []byte {
	out := make([]byte, (len(inks)+3)/4)
	for n, v := range inks {
		out[n/4] |= v << (6 - 2*(n%4))
	}
	return out
}

type table struct {
	b    strings.Builder
	equs strings.Builder
	name []string
}

func (t *table) bytes(name string, vals []int) {
	t.name = append(t.name, name)
	fmt.Fprintf(&t.b, "%s:\n", name)
	for n := 0; n < len(vals); n += 16 {
		var row []string
		for _, v := range vals[n:min(len(vals), n+16)] {
			row = append(row, fmt.Sprintf("$%02X", v&255))
		}
		fmt.Fprintf(&t.b, "        .byte   %s\n", strings.Join(row, ","))
	}
}

func (t *table) split(name string, vals []int) {
	lo, hi := make([]int, len(vals)), make([]int, len(vals))
	for n, v := range vals {
		lo[n], hi[n] = v&255, v>>8&255
	}
	t.bytes(name+"_lo", lo)
	t.bytes(name+"_hi", hi)
}

func (t *table) equ(name string, v int) { fmt.Fprintf(&t.equs, "%-12s = %d\n", name, v) }

func (t *table) file(segment string) string {
	return "        .export " + strings.Join(t.name, ", ") + "\n        .segment \"" + segment + "\"\n" + t.b.String()
}

// A block of pages that MARIA may read, 256 columns across.
type block struct {
	name        string
	base, pages int
	used, most  [256]int // pages taken in each column, and how many it has
	blob        []byte
	cells       int
}

func newBlock(name string, base, pages int) *block {
	b := &block{name: name, base: base, pages: pages, blob: make([]byte, pages*256)}
	for c := range b.most {
		b.most[c] = pages
	}
	return b
}

// An item is w columns of h pages: rows[0] is its last line (the lowest
// page).
type item struct {
	rows  [][]byte
	at    int // the address of its last line's first byte
	align int // its lowest page is a multiple of this (0: any)
}

func (it *item) key() string {
	var sb strings.Builder
	for _, r := range it.rows {
		sb.Write(r)
		sb.WriteByte('|')
	}
	fmt.Fprint(&sb, it.align)
	return sb.String()
}

// put finds the item columns where it lies lowest, at column col if that
// is not negative, its lowest page a multiple of the item's align; false
// if the block has none.
func (b *block) put(it *item, col int) bool {
	w, h := len(it.rows[0]), len(it.rows)
	align := max(1, it.align)
	best, bestTop, bestWaste := -1, 1<<30, 1<<30
	for c := 0; c+w <= 256; c++ {
		if col >= 0 && c != col {
			continue
		}
		top, room := 0, 1<<30
		for k := c; k < c+w; k++ {
			top, room = max(top, b.used[k]), min(room, b.most[k])
		}
		top = (b.base+top+align-1)/align*align - b.base
		waste := 0 // cells under it that nothing can have after
		for k := c; k < c+w; k++ {
			waste += top - b.used[k]
		}
		if top+h <= room && (waste < bestWaste || waste == bestWaste && top < bestTop) {
			best, bestTop, bestWaste = c, top, waste
		}
	}
	if best < 0 {
		return false
	}
	for k := best; k < best+w; k++ {
		b.used[k] = bestTop + h
	}
	for p, row := range it.rows {
		copy(b.blob[(bestTop+p)*256+best:], row)
	}
	it.at = (b.base+bestTop)<<8 | best
	b.cells += w * h
	return true
}

const partLines = 12 // a picture's part is no taller (and a whole number of slots)

// parts cuts a picture (lines of bytes, the top one first) into parts from
// the bottom up; a part with an odd number of lines has a clear one over
// it, which its top slot's upper line reads.
func parts(lines [][]byte) []*item {
	var out []*item
	for end := len(lines); end > 0; end -= partLines {
		it := new(item)
		for j := end - 1; j >= max(0, end-partLines); j-- {
			it.rows = append(it.rows, lines[j])
		}
		if len(it.rows)%2 == 1 {
			it.rows = append(it.rows, make([]byte, len(lines[0])))
		}
		out = append(out, it)
	}
	return out
}

func picLines(p *look.A7Pic, body uint8) [][]byte {
	var out [][]byte
	for j := 0; j < p.H; j++ {
		inks := append([]uint8(nil), p.Pix[j*p.W:(j+1)*p.W]...)
		for i, v := range inks {
			if v == 1 {
				inks[i] = body
			}
		}
		out = append(out, pack(inks))
	}
	return out
}

func main() {
	out := flag.String("o", "../gen/atari7800", "where the files go")
	replAt := flag.Int("repl", 0x80, "the first page of the race's banks' block (repl.bin)")
	replPages := flag.Int("replpages", 42, "...and how many pages it is")
	fixAt := flag.Int("fixed", 0xE8, "the first page of the fixed bank's block (fart.bin)")
	fixPages := flag.Int("fixedpages", 23, "...and how many")
	rowSeg := flag.String("rowseg", "ROWRO", "the segment of the rows' tables")
	sprSeg := flag.String("sprseg", "SPRRO", "...of the pictures' tables")
	showSeg := flag.String("showseg", "WRODATA", "...of the tables of the bank the pictures are written from")
	testSeg := flag.String("testseg", "RODATA", "...of the test build's circuits")
	flag.Parse()
	check(os.MkdirAll(*out, 0o755))
	v := look.A78View
	repl, fixed := newBlock("repl", *replAt, *replPages), newBlock("fixed", *fixAt, *fixPages)
	seen := map[string]*item{}
	var queue []*item
	var queued []string
	want := func(it *item, what string) *item { // (placed later, the tallest first; the same bytes once)
		if have, ok := seen[it.key()]; ok {
			return have
		}
		seen[it.key()] = it
		queue = append(queue, it)
		queued = append(queued, what)
		return it
	}
	t := new(table)
	rt := new(table)
	st := new(table)

	// the letters: MARIA reads a character's line at CHARBASE and the
	// zone's offset, the character's code the low byte. Codes 32 to 95
	// are the letters' own; 96 is a block (a lamp); each with 128 more is
	// the letter the other way about.
	glyphs, inverse := &item{}, &item{}
	for row := 7; row >= 0; row-- {
		line, inv := make([]byte, 65), make([]byte, 65)
		for c := range line {
			if c < 64 {
				line[c] = font.F8[c*8+row]
			} else if row >= 1 && row <= 6 {
				line[c] = 0x7E
			}
			inv[c] = ^line[c]
		}
		glyphs.rows, inverse.rows = append(glyphs.rows, line), append(inverse.rows, inv)
	}
	if !fixed.put(glyphs, 32) || !fixed.put(inverse, 160) || glyphs.at>>8 != inverse.at>>8 {
		check(fmt.Errorf("no room for the letters"))
	}
	t.equ("FONT_PAGE", glyphs.at>>8)

	// The strips: a row's two lines, the lower a page under the upper; its
	// four sets (the kerb white * 2 + the dash) one over another, so a
	// strip's address is the row's own with twice the set in its page. A
	// near row's is two objects; only the right one has the dash, and the
	// left one's two sets are the kerb's.
	near := 0
	var s1, s2 []*item
	var rc strings.Builder
	rc.WriteString("; GENERATED by cmd/a78gen: a row's numbers for road.s's straight-line code. A far row (ROWF): the row, its\n" +
		"; distance's low byte and twice its high; from the road's middle back to its strip's start; the low byte\n" +
		"; of the furthest left the strip may begin and still show; its width as a header has it; its strips'\n" +
		"; page (the set's is added). A near row (ROWN): the same for its left object, and again for its right.\n")
	var hw, w1, w2 []int
	for k := 0; k < v.N; k++ {
		lo, _ := look.A78Row(k)
		n, seam := look.A78Bytes(k), look.A78Seam(k)
		one, two := &item{align: 8}, &item{align: 8}
		if seam > 0 {
			if near != k {
				check(fmt.Errorf("row %d is near, and row %d was not", k, k-1))
			}
			near++
			one.align = 4
		}
		for set := 0; set < 4; set++ {
			lower, upper := look.A78Strip(k, set&2 != 0, set&1 != 0)
			lb, ub := pack(lower), pack(upper)
			switch {
			case seam == 0:
				one.rows = append(one.rows, lb, ub)
			default:
				if set&1 == 0 {
					one.rows = append(one.rows, lb[:seam], ub[:seam])
				}
				two.rows = append(two.rows, lb[seam:], ub[seam:])
			}
		}
		first := n
		if seam > 0 {
			first = seam
		}
		if first > 24 || n-first > 24 {
			check(fmt.Errorf("row %d: an object of %d bytes and one of %d: 24 at most", k, first, n-first))
		}
		s1 = append(s1, want(one, "strip"))
		w1 = append(w1, -first&31)
		if seam > 0 {
			w2 = append(w2, -(n-first)&31)
		}
		z := int(v.Z[k])
		hw = append(hw, lo.HW)
		if seam == 0 {
			fmt.Fprintf(&rc, "        ROWF    %d, $%02X, %d, %d, %d, %d, S1_%d\n", k, z&255, 2*(z>>8), lo.HW+lo.Kerb, 256-4*n+1, -n&31, k)
			continue
		}
		s2 = append(s2, want(two, "strip"))
		fmt.Fprintf(&rc, "        ROWN    %d, $%02X, %d, %d, %d, %d, S1_%d, %d, %d, %d, S2_%d\n", k, z&255, 2*(z>>8),
			lo.HW+lo.Kerb, 256-4*first+1, -first&31, k, lo.HW+lo.Kerb-4*first, 256-4*(n-first)+1, -(n-first)&31, k)
	}

	// the backdrop: the far hills, a window of 41 bytes on a line that
	// comes round every 64, so each line is kept with 41 of itself again;
	// the clouds, an object each
	hills := &item{}
	hl := look.A78Hills()
	for j := look.A7Hills - 1; j >= 0; j-- {
		inks := make([]uint8, look.A7Back)
		for x, c := range hl[j] {
			inks[x] = []uint8{0, 1, 3}[c] // (the far range ink 1, the nearer ink 3)
		}
		row := pack(inks)
		hills.rows = append(hills.rows, append(row, row[:41]...))
	}
	want(hills, "hills")
	cl := look.AtariClouds()
	var clouds []*item
	var cloudX, cloudW []int
	for x := 0; x < look.A7Back; {
		any := func(x int) bool {
			for j := range cl {
				if cl[j][x] != 0 {
					return true
				}
			}
			return false
		}
		if !any(x) {
			x++
			continue
		}
		end := x
		for end < look.A7Back && any(end) {
			end++
		}
		it := &item{}
		for j := look.A7CloudN - 1; j >= 0; j-- {
			inks := make([]uint8, (end-x+3)&^3)
			for i := x; i < end; i++ {
				inks[i-x] = cl[j][i] * 3
			}
			it.rows = append(it.rows, pack(inks))
		}
		clouds = append(clouds, want(it, "cloud"))
		cloudX, cloudW = append(cloudX, x), append(cloudW, -len(it.rows[0])&31)
		x = end
	}
	if len(clouds) != 2 {
		check(fmt.Errorf("%d clouds: the lists have room for two", len(clouds)))
	}
	fill := func(b byte, n int) *item {
		row := make([]byte, n)
		for i := range row {
			row[i] = b
		}
		return want(&item{rows: [][]byte{row, row}}, "fill")
	}
	grass := fill(0x55, 20)
	white := fill(0xFF, 20)
	ends := []*item{fill(0xC0, 1), fill(0xF0, 1), fill(0xFC, 1)}

	// the pictures: the player's own car three ways, then a kind at each
	// width it is shown (a car twice: its livery ink 1, and ink 2)
	type pic struct {
		w, h  int
		parts []*item
	}
	var own [3][]*item
	for steer := -1; steer <= 1; steer++ {
		for _, it := range parts(picLines(look.A78Own(steer), 1)) {
			own[steer+1] = append(own[steer+1], want(it, "own"))
		}
	}
	const kinds = look.A7Kinds + 1 // (kind 0 the car with ink 1, 1 with ink 2, then the others)
	pics := make([]*pic, kinds*16)
	for kind := 0; kind < kinds; kind++ {
		for wi := range look.AtWidths {
			from, body := kind-1, uint8(1)
			if kind == 0 {
				from = 0
			} else if kind == 1 {
				from, body = 0, 2
			}
			p := look.A78Pic(from, wi)
			if p == nil {
				continue
			}
			pc := &pic{w: p.W, h: p.H}
			for _, it := range parts(picLines(p, body)) {
				pc.parts = append(pc.parts, want(it, []string{"car", "car", "sign", "tree", "post", "arrow", "arrow"}[kind]))
			}
			pics[kind*16+wi] = pc
		}
	}

	// Everything finds its columns: the strips first (their pages are
	// counted in eights and fours), in the race's banks' block; then the
	// rest, the tallest first, the tall ones in the fixed bank's block
	// while it has room.
	order := make([]int, len(queue))
	for n := range order {
		order[n] = n
	}
	sort.SliceStable(order, func(a, b int) bool {
		ia, ib := queue[order[a]], queue[order[b]]
		if (ia.align > 0) != (ib.align > 0) {
			return ia.align > 0
		}
		if len(ia.rows) != len(ib.rows) {
			return len(ia.rows) > len(ib.rows)
		}
		return len(ia.rows[0]) > len(ib.rows[0])
	})
	cells := map[string]int{}
	need := 0
	for _, it := range queue {
		need += len(it.rows) * len(it.rows[0])
	}
	fmt.Printf("%d items, %d bytes; the blocks have %d\n", len(queue), need, (repl.pages+fixed.pages)*256-2*len(glyphs.rows)*len(glyphs.rows[0]))
	for _, n := range order {
		it := queue[n]
		first, second := repl, fixed
		if it.align == 0 && len(it.rows) > 16 {
			first, second = fixed, repl
		}
		if !first.put(it, -1) && !second.put(it, -1) {
			check(fmt.Errorf("no room for a %s of %d columns by %d pages (%d of %d placed)", queued[n], len(it.rows[0]), len(it.rows), len(cells), len(queue)))
		}
		cells[queued[n]] += len(it.rows[0]) * len(it.rows)
	}
	for _, b := range []*block{repl, fixed} {
		top := 0
		for _, u := range b.used {
			top = max(top, u)
		}
		fmt.Printf("%s: $%04X, %d of %d pages, %d of %d bytes\n", b.name, b.base<<8, top, b.pages, b.cells, b.pages*256)
	}
	fmt.Printf("bytes: %v\n", cells)
	check(os.WriteFile(filepath.Join(*out, "repl.bin"), repl.blob, 0o644))
	check(os.WriteFile(filepath.Join(*out, "fart.bin"), fixed.blob, 0o644))

	// the rows' tables
	var z []int
	for i := 0; i < v.N; i++ {
		z = append(z, int(v.Z[i]))
	}
	addr := func(items []*item) (out []int) {
		for _, it := range items {
			out = append(out, it.at)
		}
		return
	}
	for k, it := range s1 {
		fmt.Fprintf(&rc, "S1_%d = $%04X\n", k, it.at)
	}
	for k, it := range s2 {
		fmt.Fprintf(&rc, "S2_%d = $%04X\n", k, it.at)
	}
	check(os.WriteFile(filepath.Join(*out, "rowcode.inc"), []byte(rc.String()), 0o644))
	rt.bytes("s1lo", addr(s1))
	rt.bytes("s2lo", addr(s2))
	rt.bytes("s1w", w1)
	rt.bytes("s2w", w2)
	t.split("tz", z)
	t.bytes("thw", hw)
	var ddx []int
	for b := 0; b < 15; b++ {
		if v.DDX[b]&255 != 0 || v.DDX[b]>>8 > 127 || v.DDX[b]>>8 < -127 {
			check(fmt.Errorf("a bend's lean of %d is not a byte of 256ths", v.DDX[b]))
		}
		ddx = append(ddx, int(v.DDX[b]>>8))
	}
	t.bytes("tddx", ddx)
	if v.LatD&255 != 0 || v.LatX != 288 {
		check(fmt.Errorf("the view's steps across (%d, %d) are not what road.s has", v.LatX, v.LatD))
	}
	own0 := 0
	for i := 0; i < v.N; i++ {
		if int(v.Z[i]) >= 160 {
			own0 = i
			break
		}
	}
	for name, val := range map[string]int{
		"VIEW_N": v.N, "VIEW_AHEAD": (z[v.N-1]+255)>>8 + 1, "LAT_D": int(v.LatD >> 8), "OWN_ROW": own0,
		"NEAR_N": near, "NSLOTS": look.A7Slots, "GEN_PSLOTS": look.A7Pics, "OWN_SLOTS": (look.A7OwnH + 1) / 2, "OWN_X": look.A7OwnX,
		"OWN_W": look.A7OwnW, "Z_NEAR": z[0], "Z_FAR": z[v.N-1], "Z_THINGS": z[look.A7Things], "SPR_LOOK": look.A7Look,
		"SPR_BUDGET": look.A7Budget, "SPR_MOST": look.A7Most, "HILL_SLOTS": look.A7Hills / 2, "CLOUD_SLOT": look.A7CloudY / 2,
		"CLOUD_SLOTS": look.A7CloudN / 2, "SKY_STEP": look.A7Sky / 2,
	} {
		t.equ(name, val)
	}
	for k := 0; k < v.N; k++ {
		if v.Z[k] >= 0x400 {
			t.equ("ROW_400", k) // the first row 4 slices off and more
			break
		}
	}
	t.equ("HILLS_AT", hills.at)
	t.equ("GRASS_AT", grass.at)
	t.equ("WHITE_AT", white.at)
	t.split("tends", addr(ends))
	t.split("tcloud", addr(clouds))
	t.bytes("tcloudx", cloudX)
	t.bytes("tcloudw", cloudW)

	// the car
	var top, acc, turn, cent []int
	for g := 0; g < car.Gears; g++ {
		top = append(top, int(car.Top[g]))
		for _, a := range car.Accel[g] {
			acc = append(acc, int(a))
		}
	}
	for n := range car.Turn {
		turn = append(turn, int(car.Turn[n]))
		cent = append(cent, int(car.Cent[n]))
	}
	t.split("ctop", top)
	t.bytes("caccel", acc)
	t.bytes("cturn", turn)
	t.split("ccent", cent)
	for name, val := range map[string]int{"CAR_BRAKE": car.Brake, "CAR_COAST": car.Coast, "CAR_OVER": car.Over, "CAR_OFFTOP": car.OffTop,
		"CAR_OFFDRAG": car.OffDrag, "CAR_WHEEL": car.WheelMax, "CAR_WRECK": car.WreckTime, "CAR_WRECKV": car.WreckOver,
		"CAR_OFFEDGE": car.OffEdge >> 8, "CAR_LATMAX": car.LatMax >> 8} {
		t.equ(name, val)
	}

	// the colours, a theme a row: the sky's eight; the ground; the road's
	// two, red, white; the other ground, the dark leaf, the trunk; the
	// far hills and the nearer. Then the eight liveries, and the words'.
	var cols []int
	for _, name := range track.Themes {
		sky, class := look.A78Colours(look.ThemeOf(name))
		for _, c := range sky {
			cols = append(cols, int(c))
		}
		for _, c := range []uint8{look.CGrassA, look.CRoadA, look.CRoadB, look.CKerbA, look.CLine, look.CGrassB, look.CLeaf2, look.CTrunk, look.CFar, look.CFar2} {
			cols = append(cols, int(class[c]))
		}
	}
	t.bytes("tcolours", cols)
	t.equ("THEME_LEN", len(cols)/len(track.Themes))
	_, day := look.A78Colours(look.ThemeOf("day"))
	var liv []int
	for n := 0; n < 8; n++ {
		liv = append(liv, int(day[int(look.CBody)+n]))
	}
	t.bytes("tlivery", liv)
	t.bytes("_thud", []int{int(day[look.CHudFg]), int(day[look.CHudHi]), int(day[look.CHudDim]), int(day[look.CTyre]), int(day[look.CLight]), int(day[look.CGrassA])})

	// the pictures' tables
	var pw, pwb, pslots, pfirst, pn, plo, phi, pps []int
	for _, pc := range pics {
		if pc == nil {
			pw, pwb, pslots, pfirst, pn = append(pw, 0), append(pwb, 0), append(pslots, 0), append(pfirst, 0), append(pn, 0)
			continue
		}
		pw, pwb = append(pw, pc.w), append(pwb, -((pc.w+3)/4)&31)
		pslots, pfirst, pn = append(pslots, (pc.h+1)/2), append(pfirst, len(plo)), append(pn, len(pc.parts))
		for _, it := range pc.parts {
			plo, phi, pps = append(plo, it.at&255), append(phi, it.at>>8), append(pps, len(it.rows)/2)
		}
	}
	if len(plo) > 255 {
		check(fmt.Errorf("%d parts of pictures: a byte counts them", len(plo)))
	}
	st.bytes("pw", pw)
	st.bytes("pwb", pwb)
	st.bytes("pslots", pslots)
	st.bytes("pfirst", pfirst)
	st.bytes("pn", pn)
	st.bytes("part_lo", plo)
	st.bytes("part_hi", phi)
	st.bytes("part_n", pps)
	wt := new(table) // the same, where the pictures are written from (show.s: another bank)
	wt.bytes("w_pslots", pslots)
	wt.bytes("w_pfirst", pfirst)
	wt.bytes("w_part_lo", plo)
	wt.bytes("w_part_hi", phi)
	wt.bytes("w_part_n", pps)
	var ownLo, ownHi []int // the player's car: each way, each of its slots from the foot up
	for _, list := range own {
		n := 0
		for _, it := range list {
			for k := 0; k < len(it.rows)/2; k++ {
				ownLo, ownHi = append(ownLo, it.at&255), append(ownHi, it.at>>8+2*k)
				n++
			}
		}
		if n != (look.A7OwnH+1)/2 {
			check(fmt.Errorf("the player's car is %d slots", n))
		}
	}
	st.bytes("own_lo", ownLo)
	st.bytes("own_hi", ownHi)
	var wrow, soff []int
	for _, kind := range []int{look.A7Car, look.A7Sign, look.A7Tree, look.A7Post, look.A7Arrow} {
		for r := 0; r < v.N; r++ {
			wrow = append(wrow, look.A78Width(kind, r))
		}
	}
	for _, lat := range []int{98, -98, 124, -124} { // (how far, not which way: the sum is rounded down either way)
		for r := 0; r < v.N; r++ {
			off := (lat * hw[r]) >> 6
			if off < 0 {
				off = -off
			}
			soff = append(soff, off)
		}
	}
	st.bytes("wrow", wrow)
	st.bytes("soff", soff)
	// a row's strip: from its start to the road's middle (a near row: from
	// its right object's too), and the row's first no nearer than four
	// times a distance; a slot's list: where its pictures begin, and end
	var edge, edge2, rowof, begin, slo, shi []int
	for k := 0; k < v.N; k++ {
		lo, _ := look.A78Row(k)
		edge = append(edge, lo.HW+lo.Kerb)
		if seam := look.A78Seam(k); seam > 0 {
			edge2 = append(edge2, lo.HW+lo.Kerb-4*seam)
		}
	}
	for d := 0; d < 256; d++ {
		k := 0
		for k < v.N-1 && int(v.Z[k]) < 4*d {
			k++
		}
		rowof = append(rowof, k)
	}
	for s := 0; s < look.A7Pics; s++ {
		at := 16
		switch {
		case s >= own0 && s < own0+(look.A7OwnH+1)/2:
			at = 20
		case s >= near && s < v.N:
			at = 12
		}
		begin = append(begin, at)
		slo, shi = append(slo, s*192&255), append(shi, 0x40+s*192>>8)
	}
	for kind := 0; kind < look.A7Kinds; kind++ { // (no picture stands higher than the slots that have lists)
		for r := 0; r < v.N; r++ {
			if wi := look.A78Width(kind, r); wi >= 0 && look.A78Pic(kind, wi) != nil {
				if top := r + (look.A78Pic(kind, wi).H+1)/2; top > look.A7Pics {
					fmt.Printf("a picture of kind %d on row %d would stand to slot %d: it is cut at %d\n", kind, r, top, look.A7Pics)
				}
			}
		}
	}
	var sq []int // a quarter of a number's square: a product is two of them (sprites.s)
	for n := 0; n < 256; n++ {
		sq = append(sq, n*n/4)
	}
	st.split("sq", sq)
	st.bytes("tedge", edge)
	st.bytes("tedge2", edge2)
	st.bytes("rowof", rowof)
	st.bytes("tfill", begin)
	// a slot's own lines of the code that is written out a slot at a time (sprites.s: the lists' ends;
	// show.s: a picture's header): the slot, and where its list has its pictures
	var sc strings.Builder
	sc.WriteString("; GENERATED by cmd/a78gen: SLOTCODE slot, where its list has its pictures.\n")
	for s, at := range begin {
		fmt.Fprintf(&sc, "        SLOTCODE %d, %d\n", s, at)
	}
	check(os.WriteFile(filepath.Join(*out, "slotcode.inc"), []byte(sc.String()), 0o644))
	st.bytes("sl_lo", slo)
	st.bytes("sl_hi", shi)

	// the circuits that come with the game, for a build that has no server
	// to ask (TEST=1): their bytes as the server sends them
	all, err := tracks.All()
	check(err)
	tt, tb := new(table), new(table)
	var at, lens, bytesAll []int
	for _, tr := range all {
		at = append(at, len(bytesAll))
		blob := tr.Blob()
		lens = append(lens, len(blob))
		for _, b := range blob {
			bytesAll = append(bytesAll, int(b))
		}
	}
	tt.split("_test_at", at)
	tt.split("_test_len", lens)
	tt.bytes("_test_count", []int{len(all)})
	tb.bytes("_test_tracks", bytesAll)
	head := "; GENERATED by cmd/a78gen from the server's own tables (internal/road, car, look).\n"
	check(os.WriteFile(filepath.Join(*out, "testtrack.s"), []byte(head+tt.file("RODATA")+tb.file(*testSeg)), 0o644))
	check(os.WriteFile(filepath.Join(*out, "tables.s"), []byte(head+t.file("RODATA")), 0o644))
	check(os.WriteFile(filepath.Join(*out, "rowtab.s"), []byte(head+
		"; s1lo and s2lo: the low byte of a row's strips' address (a near row's left object's, and its right's);\n"+
		"; s1w and s2w: their widths as a header has them.\n"+rt.file(*rowSeg)), 0o644))
	check(os.WriteFile(filepath.Join(*out, "sprtab.s"), []byte(head+
		"; A picture is kind*16 + width (kind 0 a car with its livery ink 1, 1 with ink 2, then a sign, a tree,\n"+
		"; a post, an arrow to the right, to the left). pw: its pixels (0: there is none); pwb: its width as a\n"+
		"; header has it; pslots: the slots it stands in; pfirst, pn: its parts, from the foot up, each part_n\n"+
		"; slots at part_lo, part_hi. own_lo, own_hi: the player's car each way (0 left), a slot each. wrow, for\n"+
		"; a class and a row (class*48 + row): which width ($FF: not drawn). soff, for a row: how far from the\n"+
		"; road's middle a thing stands, at 98 right and left, at 124 right and left (each 48). tedge: from a\n"+
		"; row's strip's start to the road's middle (tedge2: from a near row's right object's). rowof: the first\n"+
		"; row no nearer than four times a distance. tfill: where a slot's list has its pictures (six of them\n"+
		"; at the most, the line's bars among them). sl_lo, sl_hi: a slot's list (set 0).\n"+st.file(*sprSeg)), 0o644))
	check(os.WriteFile(filepath.Join(*out, "showtab.s"), []byte(head+
		"; sprtab.s's pslots, pfirst, part_lo, part_hi and part_n again, in the bank the pictures are written from.\n"+wt.file(*showSeg)), 0o644))
	check(os.WriteFile(filepath.Join(*out, "tables.inc"), []byte("; GENERATED by cmd/a78gen.\n"+t.equs.String()), 0o644))
}
