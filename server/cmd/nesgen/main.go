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
//	gen.inc     numbers the assembly wants
//	scene.s     (-scene S,F,L) a place's rows as the loop wants them: a first
//	            build shows it before it can make its own
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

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
	// a row's source line, for each of the ground's bands: the rows from the
	// top of the road down, as the loop takes them
	var ya, yb []int
	for i := 0; i < look.NesN; i++ {
		k := look.NesN - 1 - i
		ya, yb = append(ya, sourceLine(k, 0)), append(yb, sourceLine(k, 1))
	}
	t.bytes("tline_a", ya)
	t.bytes("tline_b", yb)
	head := "; GENERATED by cmd/nesgen from the server's own tables (internal/look/nes.go).\n"
	check(os.WriteFile(filepath.Join(*out, "tables.s"), []byte(head+t.file(*seg)), 0o644))

	var inc strings.Builder
	inc.WriteString("; GENERATED by cmd/nesgen.\n")
	for _, e := range []struct {
		name string
		v    int
	}{{"NES_N", look.NesN}, {"NES_ROAD", look.NesRoad}, {"NES_SKYLO", look.NesSkyLo}, {"NES_WORDS", look.NesWords},
		{"T_FONT", tFont}, {"T_SKY", tFont + tileSky}, {"T_LAMP_ON", tFont + lampOn}, {"T_LAMP_OFF", tFont + lampOff},
		{"ROAD_TILES", len(road)}, {"TOP_TILES", len(top)}, {"THEME_LEN", len(cols) / len(track.Themes)},
		{"OWN_ROW", look.NesOwnRow}, {"OWN_X", look.NesOwnX}} {
		fmt.Fprintf(&inc, "%-12s = %d\n", e.name, e.v)
	}
	check(os.WriteFile(filepath.Join(*out, "gen.inc"), []byte(inc.String()), 0o644))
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
