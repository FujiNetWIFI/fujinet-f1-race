// nesgen makes the NES client's pictures and tables from the server's own
// (internal/look/nes.go, which is what the client is held to):
//
//	road.chr    the road's tiles, 64 of them (1K), six times over: the kerb
//	            red or white, with the dash or without, and the two for the
//	            line across the road. The client switches the 1K as the
//	            timed loop goes down the screen.
//	top.chr     tiles 64 to 255: the words' letters on sky, then the sky's,
//	            the clouds' and the hills'
//	nta.bin     the name table the road is in, with its attributes: sky, the
//	            far eight rows' lines, the rest with one ground, the rest
//	            again with the other
//	ntb.bin     the table beside it: the same sky, and ground
//	tables.s    the colours, a row's source lines, and the rest
//	tables.inc  numbers the assembly wants
//	rowcode.inc a line of numbers for each row of the road (road.s)
//	testtrack.s the circuits that come with the game, for a build with no server
//	scene.s     (-scene S,F,L) a place's rows as the loop wants them: a first
//	            build shows it before it can make its own
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/car"
	"fujif1/internal/font"
	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "nesgen:", err)
		os.Exit(1)
	}
}

type table struct {
	b    strings.Builder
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

func (t *table) file(segment string) string {
	return "        .export " + strings.Join(t.name, ", ") + "\n        .segment \"" + segment + "\"\n" + t.b.String()
}

// tile is eight lines of eight pixels, each 0 to 3, as the PPU has it: a
// plane of low bits, then a plane of high.
type tile [64]uint8

func (t tile) chr() []byte {
	out := make([]byte, 16)
	for y := 0; y < 8; y++ {
		for x := 0; x < 8; x++ {
			v := t[y*8+x]
			out[y] |= (v & 1) << (7 - x)
			out[8+y] |= (v >> 1) << (7 - x)
		}
	}
	return out
}

// Where things are in name table A (rows of tiles), and so on the screen.
const (
	rowFar  = 16 // the far eight rows' source lines
	rowA    = 17 // the other 48, with the ground's first colour: six rows
	rowB    = 24 // ...and with its second
	tFont   = 64 // the first letter's tile (a space)
	tSky    = 128
	roadMax = 64
)

// SourceLine is the line of name table A that has road row k, for the
// ground's band (the far rows have one).
func sourceLine(k, band int) int {
	if k >= look.NesN-look.NesFar {
		return rowFar*8 + look.NesN - 1 - k
	}
	return []int{rowA, rowB}[band]*8 + look.NesN - look.NesFar - 1 - k
}

func main() {
	out := flag.String("o", "../gen/nes", "where the files go")
	seg := flag.String("seg", "RODATA", "the tables' segment")
	scene := flag.String("scene", "", "write scene.s: the car at slice,fraction,across of the first circuit")
	testSeg := flag.String("testseg", "RODATA", "the segment of the test build's circuits")
	sprSeg := flag.String("sprseg", "RACE6", "...of the sprites' tables")
	flag.Parse()
	check(os.MkdirAll(*out, 0o755))

	// ---- the road's tiles: seven rows of 32, each in six variants --------------
	type six [6]tile
	var road []six
	index := map[six]int{}
	find := func(s six) int {
		if n, ok := index[s]; ok {
			return n
		}
		index[s] = len(road)
		road = append(road, s)
		return len(road) - 1
	}
	var ground six
	for v := range ground {
		for i := range ground[v] {
			ground[v][i] = 1
		}
	}
	find(ground) // tile 0: ground
	var cells [7][32]int
	for tr := 0; tr < 7; tr++ {
		for tc := 0; tc < 32; tc++ {
			var s six
			for v := 0; v < 6; v++ {
				for y := 0; y < 8; y++ {
					k := look.NesN - 1 - (tr*8 + y)
					line := look.NesSource(k, v&1 != 0, v&2 != 0 && v < 4, v >= 4)
					copy(s[v][y*8:], line[tc*8:tc*8+8])
				}
			}
			cells[tr][tc] = find(s)
		}
	}
	if len(road) > roadMax {
		check(fmt.Errorf("the road is %d tiles: its bank has %d", len(road), roadMax))
	}
	var chr []byte
	for v := 0; v < 6; v++ {
		bank := make([]byte, 1024)
		for n, s := range road {
			copy(bank[n*16:], s[v].chr())
		}
		chr = append(chr, bank...)
	}
	check(os.WriteFile(filepath.Join(*out, "road.chr"), chr, 0o644))

	// ---- the top: letters on sky, the sky, the clouds, the hills ---------------
	var top []tile
	topIndex := map[tile]int{}
	findTop := func(t tile) int {
		if n, ok := topIndex[t]; ok {
			return n
		}
		topIndex[t] = len(top)
		top = append(top, t)
		return len(top) - 1
	}
	for ch := 0; ch < 64; ch++ { // (the letters are not shared: tile 64 + its code less 32)
		var t tile
		for y := 0; y < 8; y++ {
			for x := 0; x < 8; x++ {
				t[y*8+x] = 1
				if font.F8[ch*8+y]>>(7-x)&1 != 0 {
					t[y*8+x] = 2
				}
			}
		}
		top = append(top, t)
	}
	var sky tile
	for i := range sky {
		sky[i] = 1
	}
	tileSky := findTop(sky) // (a space is the same tile: the sky's is the letter's then)
	lamp := func(ink uint8) int {
		t := sky
		for y := 0; y < 7; y++ {
			for x := 0; x < 6; x++ {
				t[y*8+x] = ink
			}
		}
		return findTop(t)
	}
	lampOn, lampOff := lamp(3), lamp(0)
	// the sky as the model has it with nothing slid: its inks are 1 the sky's
	// blue (either), 2 a cloud's white or a hill's green
	st := &look.State{Track: mustTrack(0)}
	c := look.NewCanvas(look.NesW, look.NesH)
	sc := look.Build(look.NesView, st, look.NesEnd-1, 0)
	sc.Head = 0
	look.NesField(c, sc)
	var skyCells [16][32]int
	for tr := 0; tr < 16; tr++ {
		for tc := 0; tc < 32; tc++ {
			var t tile
			for y := 0; y < 8; y++ {
				for x := 0; x < 8; x++ {
					switch cl := c.At(tc*8+x, tr*8+y); {
					case cl == look.CSky1 && tr < look.NesSkyLo/8, cl == look.CSky3 && tr >= look.NesSkyLo/8:
						t[y*8+x] = 1
					case cl == look.CCloud && tr < look.NesSkyLo/8, cl == look.CFar2 && tr >= look.NesSkyLo/8:
						t[y*8+x] = 2
					default:
						check(fmt.Errorf("the sky's tile at row %d, column %d has a colour its palette has not (class %d)", tr, tc, cl))
					}
				}
			}
			skyCells[tr][tc] = findTop(t)
		}
	}
	if len(top) > 256-tFont {
		check(fmt.Errorf("the top is %d tiles: there are %d", len(top), 256-tFont))
	}
	topChr := make([]byte, (256-tFont)*16)
	for n, t := range top {
		copy(topChr[n*16:], t.chr())
	}
	check(os.WriteFile(filepath.Join(*out, "top.chr"), topChr, 0o644))

	// ---- the screens of words: the letters four ways, a tile's top two bits ----
	// 0: ink 1 on nothing; 1: ink 1 on a bar of ink 2; 2: ink 1 on a bar
	// of ink 3; 3: nothing on a bar of ink 1 (src/nes/scr.c).
	textChr := make([]byte, 4*64*16)
	for form := 0; form < 4; form++ {
		for ch := 0; ch < 64; ch++ {
			var t tile
			for y := 0; y < 8; y++ {
				for x := 0; x < 8; x++ {
					on := font.F8[ch*8+y]>>(7-x)&1 != 0
					ink := [4][2]uint8{{0, 1}, {2, 1}, {3, 1}, {1, 0}}[form]
					t[y*8+x] = ink[0]
					if on {
						t[y*8+x] = ink[1]
					}
				}
			}
			copy(textChr[(form*64+ch)*16:], t.chr())
		}
	}
	check(os.WriteFile(filepath.Join(*out, "text.chr"), textChr, 0o644))

	// ---- the two name tables ---------------------------------------------------
	nta, ntb := make([]byte, 1024), make([]byte, 1024)
	for tr := 0; tr < 30; tr++ {
		for tc := 0; tc < 32; tc++ {
			a, b := 0, 0 // (ground)
			switch {
			case tr < 16:
				a = tFont + skyCells[tr][tc]
				b = a
			case tr == rowFar:
				a = cells[0][tc]
			case tr >= rowA && tr < rowA+6:
				a = cells[1+tr-rowA][tc]
			case tr >= rowB:
				a = cells[1+tr-rowB][tc]
			}
			nta[tr*32+tc], ntb[tr*32+tc] = byte(a), byte(b)
		}
	}
	for n := 0; n < 64; n++ { // a palette for each eight rows of tiles: the sky's two, the ground's two
		v := []byte{0x00, 0x55, 0xAA, 0xFF}[n/16]
		nta[960+n], ntb[960+n] = v, v
	}
	check(os.WriteFile(filepath.Join(*out, "nta.bin"), nta, 0o644))
	check(os.WriteFile(filepath.Join(*out, "ntb.bin"), ntb, 0o644))

	// ---- the tables -------------------------------------------------------------
	t := new(table)
	// the colours, a theme a row: the background's four palettes (the road is
	// the first of each), then the leaf, black and white of the things beside
	// the road
	var cols []int
	for _, name := range track.Themes {
		class := look.NesColours(look.ThemeOf(name))
		road := class[look.CRoadA]
		for _, p := range [][3]uint8{{look.CSky1, look.CLine, look.CKerbA}, {look.CSky3, look.CFar2, look.CLine},
			{look.CGrassA, look.CKerbA, look.CLine}, {look.CGrassB, look.CKerbA, look.CLine}} {
			cols = append(cols, int(road), int(class[p[0]]), int(class[p[1]]), int(class[p[2]]))
		}
		cols = append(cols, int(class[look.CLeaf]), int(class[look.CTyre]), int(class[look.CLine]))
	}
	t.bytes("_tcolours", cols)
	day := look.NesColours(look.ThemeOf("day"))
	var liv []int
	for n := 0; n < 8; n++ {
		liv = append(liv, int(day[int(look.CBody)+n]))
	}
	t.bytes("_tlivery", liv)
	t.bytes("_thud", []int{tFont + lampOn, tFont + lampOff}) // the lamps' tiles: lit, and not
	// a row's source line, for each of the ground's bands: the rows from the
	// top of the road down, as the loop takes them
	var ya, yb []int
	for i := 0; i < look.NesN; i++ {
		k := look.NesN - 1 - i
		ya, yb = append(ya, sourceLine(k, 0)), append(yb, sourceLine(k, 1))
	}
	t.bytes("tline_a", ya)
	t.bytes("tline_b", yb)
	// the road's rows, for road.s's straight-line code (the nearest first: it
	// goes up the screen): the row, its distance's low byte and twice its
	// high, and its source line for each of the ground's bands
	v := look.NesView
	var rc strings.Builder
	rc.WriteString("; GENERATED by cmd/nesgen: NROW row, its distance's low byte, twice its high, its source line for each band.\n")
	var z, hw []int
	for k := 0; k < v.N; k++ {
		z = append(z, int(v.Z[k]))
		hw = append(hw, look.NesCut(k).HW)
		fmt.Fprintf(&rc, "        NROW    %d, $%02X, %d, %d, %d\n", k, z[k]&255, 2*(z[k]>>8), sourceLine(k, 0), sourceLine(k, 1))
	}
	check(os.WriteFile(filepath.Join(*out, "rowcode.inc"), []byte(rc.String()), 0o644))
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
	if v.LatD != 8*256 || v.LatX != 460 {
		check(fmt.Errorf("the view's steps across (%d, %d) are not what road.s has", v.LatX, v.LatD))
	}
	// the car
	var ctop, acc, turn, cent []int
	for g := 0; g < car.Gears; g++ {
		ctop = append(ctop, int(car.Top[g]))
		for _, a := range car.Accel[g] {
			acc = append(acc, int(a))
		}
	}
	for n := range car.Turn {
		turn = append(turn, int(car.Turn[n]))
		cent = append(cent, int(car.Cent[n]))
	}
	t.split("ctop", ctop)
	t.bytes("caccel", acc)
	t.bytes("cturn", turn)
	t.split("ccent", cent)
	// ---- the sprites: eight by sixteen, 128 of them (the 4K at $1000) -------------
	// A cell is two tiles: its sprite's number is twice its place, and one
	// (bit 0: the sprites' own table). Cells that are the same are one.
	type cell [128]uint8
	var cellsAll []cell
	cellAt := map[cell]int{}
	cellOf := func(c *look.NesCell, ink func(uint8) uint8) int {
		var px cell
		for j := 0; j < 16; j++ {
			for i := 0; i < 8; i++ {
				px[j*8+i] = ink(c.At(i, j))
			}
		}
		if n, ok := cellAt[px]; ok {
			return n
		}
		cellAt[px] = len(cellsAll)
		cellsAll = append(cellsAll, px)
		return len(cellsAll) - 1
	}
	same := func(v uint8) uint8 { return v }
	other := func(v uint8) uint8 { // a car's livery as its palette's third colour
		if v == 1 {
			return 3
		}
		return v
	}
	// A picture's rows of cells, the top row first: for each row how many
	// cells, then each cell's place across (its eight pixels' first) and its
	// sprite. pid = kind * 16 + width, as the 7800 has them; a car's second
	// sixteen are the same pictures in the other ink.
	var prow, pnrow, pw, ph []int // a picture's first row, its rows, its pixels across, its lines
	var rfirst, rn []int          // a row's first cell, its cells
	var cdx, ctile []int
	picture := func(p *look.A7Pic, ink func(uint8) uint8) {
		if p == nil {
			prow, pnrow, pw, ph = append(prow, 0), append(pnrow, 0), append(pw, 0), append(ph, 0)
			return
		}
		rows := look.NesCells(p, 0, 255, [4]uint8{}, false)
		prow, pnrow, pw, ph = append(prow, len(rfirst)), append(pnrow, len(rows)), append(pw, p.W), append(ph, p.H)
		for _, row := range rows {
			rfirst, rn = append(rfirst, len(cdx)), append(rn, len(row))
			for n := range row {
				cdx, ctile = append(cdx, row[n].X), append(ctile, 2*cellOf(&row[n], ink)+1)
			}
		}
	}
	kinds := []struct {
		kind int
		ink  func(uint8) uint8
	}{{look.A7Car, same}, {look.A7Car, other}, {look.A7Sign, same}, {look.A7Tree, same}, {look.A7Post, same}, {look.A7Arrow, same}}
	for n, k := range kinds {
		before := len(cellsAll)
		sizes := ""
		for wi := 0; wi < 16; wi++ {
			was := len(cellsAll)
			picture(look.NesPic(k.kind, wi), k.ink)
			if p := look.NesPic(k.kind, wi); p != nil {
				sizes += fmt.Sprintf(" %dx%d:%d", p.W, p.H, len(cellsAll)-was)
			}
		}
		fmt.Printf("  kind %d: %d cells (%s )\n", n, len(cellsAll)-before, sizes)
	}
	ownAt := len(prow) // the player's car: straight, and steered right (left is that turned over)
	before := len(cellsAll)
	for steer := 0; steer <= 1; steer++ {
		picture(look.NesOwn(steer), same)
	}
	fmt.Printf("  the player's car: %d cells\n", len(cellsAll)-before)
	if len(cellsAll) > 128 {
		check(fmt.Errorf("the sprites are %d cells: their table has 128", len(cellsAll)))
	}
	sprChr := make([]byte, 4096)
	for n, px := range cellsAll {
		var a, b tile
		copy(a[:], px[:64])
		copy(b[:], px[64:])
		copy(sprChr[n*32:], a.chr())
		copy(sprChr[n*32+16:], b.chr())
	}
	check(os.WriteFile(filepath.Join(*out, "spr.chr"), sprChr, 0o644))
	fmt.Printf("the sprites: %d cells of 128, in %d rows of %d pictures\n", len(cellsAll), len(rfirst), len(prow))
	sp := new(table)
	sp.bytes("pw", pw)
	sp.bytes("ph", ph)
	sp.bytes("prow", prow)
	sp.bytes("pnrow", pnrow)
	sp.bytes("rfirst", rfirst)
	sp.bytes("rn", rn)
	sp.bytes("cdx", cdx)
	sp.bytes("ctile", ctile)
	// which width a kind is on a row ($FF: not drawn): class * 56 + row, the
	// classes a car, a sign, a tree, a post, an arrow
	var wrow []int
	for _, kind := range []int{look.A7Car, look.A7Sign, look.A7Tree, look.A7Post, look.A7Arrow} {
		for r := 0; r < look.NesN; r++ {
			wrow = append(wrow, look.NesWidth(kind, r)&255)
		}
	}
	sp.bytes("wrow", wrow)
	// how far from the road's middle a thing stands on a row: at 98 across to
	// the right, to the left, at 124 right and left (56 each; how far, not
	// which way: the sum is rounded down either way)
	var soff []int
	for _, lat := range []int{98, -98, 124, -124} {
		for r := 0; r < look.NesN; r++ {
			off := (lat * look.NesCut(r).HW) >> 6
			if off < 0 {
				off = -off
			}
			soff = append(soff, off)
		}
	}
	sp.bytes("soff", soff)
	// the first row no nearer than four times a distance; a quarter of a
	// number's square (a product is two of them)
	var rowof, sq []int
	for d := 0; d < 256; d++ {
		k := 0
		for k < look.NesN-1 && int(look.NesView.Z[k]) < 4*d {
			k++
		}
		rowof = append(rowof, k)
		sq = append(sq, d*d/4)
	}
	sp.bytes("rowof", rowof)
	sp.split("sq", sq)
	if len(rfirst) > 255 || len(cdx) > 255 {
		check(fmt.Errorf("%d rows of %d cells: a byte counts them", len(rfirst), len(cdx)))
	}
	head := "; GENERATED by cmd/nesgen from the server's own tables (internal/look/nes.go).\n"
	check(os.WriteFile(filepath.Join(*out, "sprtab.s"), []byte(head+
		"; A picture is kind*16 + width (a car, the same in its palette's other ink, a sign, a tree, a post, an\n"+
		"; arrow to the right: to the left is that turned over; then the player's car: straight, steered right). pw, ph: its pixels and\n"+
		"; lines (pw 0: there is none); prow, pnrow: its rows of sprites, the top first; rfirst, rn: a row's cells;\n"+
		"; cdx, ctile: a cell's place across in its picture and its sprite. wrow: for a class and a row (class*56\n"+
		"; + row), which width ($FF: not drawn).\n"+sp.file(*sprSeg)), 0o644))
	check(os.WriteFile(filepath.Join(*out, "tables.s"), []byte(head+t.file(*seg)), 0o644))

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
	check(os.WriteFile(filepath.Join(*out, "testtrack.s"), []byte(head+tt.file("RODATA")+tb.file(*testSeg)), 0o644))

	row400 := 0 // the first row four slices off and more
	for k := 0; k < v.N; k++ {
		if v.Z[k] >= 0x400 {
			row400 = k
			break
		}
	}
	var inc strings.Builder
	inc.WriteString("; GENERATED by cmd/nesgen.\n")
	for _, e := range []struct {
		name string
		v    int
	}{{"NES_N", look.NesN}, {"NES_ROAD", look.NesRoad}, {"NES_SKYLO", look.NesSkyLo}, {"NES_WORDS", look.NesWords},
		{"T_FONT", tFont}, {"T_SKY", tFont + tileSky}, {"T_LAMP_ON", tFont + lampOn}, {"T_LAMP_OFF", tFont + lampOff},
		{"ROAD_TILES", len(road)}, {"TOP_TILES", len(top)}, {"THEME_LEN", len(cols) / len(track.Themes)},
		{"OWN_ROW", look.NesOwnRow}, {"OWN_X", look.NesOwnX}, {"OWN_PID", ownAt}, {"NES_CARS", look.NesCars},
		{"VIEW_N", v.N}, {"VIEW_AHEAD", (z[v.N-1]+255)>>8 + 1}, {"LAT_D", int(v.LatD >> 8)}, {"Z_NEAR", z[0]}, {"Z_FAR", z[v.N-1]},
		{"Z_THINGS", z[look.NesThings]}, {"SPR_LOOK", look.NesLook}, {"ROW_400", row400}, {"OWN_FOOT", look.NesEnd - 1 - 2*look.NesOwnRow},
		{"CAR_BRAKE", car.Brake}, {"CAR_COAST", car.Coast}, {"CAR_OVER", car.Over}, {"CAR_OFFTOP", car.OffTop},
		{"CAR_OFFDRAG", car.OffDrag}, {"CAR_WHEEL", car.WheelMax}, {"CAR_WRECK", car.WreckTime}, {"CAR_WRECKV", car.WreckOver},
		{"CAR_OFFEDGE", car.OffEdge >> 8}, {"CAR_LATMAX", car.LatMax >> 8}} {
		fmt.Fprintf(&inc, "%-12s = %d\n", e.name, e.v)
	}
	check(os.WriteFile(filepath.Join(*out, "tables.inc"), []byte(inc.String()), 0o644))
	fmt.Printf("the road: %d tiles of %d; the top: %d of %d (the sky's first is %d)\n", len(road), roadMax, len(top), 256-tFont, tFont+tileSky)

	// ---- a moment, as the loop wants it ------------------------------------------
	if *scene != "" {
		var slice, frac, lat int
		if _, err := fmt.Sscanf(*scene, "%d,%d,%d", &slice, &frac, &lat); err != nil {
			check(fmt.Errorf("-scene %q: %v", *scene, err))
		}
		st := &look.State{Track: mustTrack(0), Me: look.Car{Slice: slice, Frac: uint8(frac), Lat: lat}}
		sc := look.Build(look.NesView, st, look.NesEnd-1, 0)
		slots := look.A78Slots(sc)
		s := new(table)
		var nt, ys, xs, lo, bank []int
		for i := 0; i < look.NesN; i++ {
			k := slots[look.NesN-1-i]
			r := sc.Rows[k]
			z := look.AtariZone(r.Slice, r.Frac)
			left, _ := r.Edges()
			slide := look.NesSlide(k, left)
			band := z.Band
			y := sourceLine(k, band)
			v := z.Kerb
			if z.Dash {
				v |= 2
			}
			if z.Line {
				v = 4 + z.Kerb
			}
			nt = append(nt, slide>>8<<2)
			ys = append(ys, y)
			xs = append(xs, slide&255)
			lo = append(lo, (y&0x38)<<2|(slide&255)>>3)
			bank = append(bank, v)
		}
		s.bytes("_scene_nt", nt)
		s.bytes("_scene_ys", ys)
		s.bytes("_scene_xs", xs)
		s.bytes("_scene_lo", lo)
		s.bytes("_scene_bank", bank)
		s.bytes("_scene_shift", []int{look.AtariShift(sc.Head)})
		check(os.WriteFile(filepath.Join(*out, "scene.s"), []byte(head+s.file(*seg)), 0o644))
	}
}

func mustTrack(n int) *track.Track {
	all, err := tracks.All()
	check(err)
	return all[n]
}
