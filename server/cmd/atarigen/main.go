// atarigen writes the Atari client's tables from the server's own: the
// road's rows as ready-made strips, the view's sums, the car model, the
// backdrop, the colours. What the reference draws and what the client
// shows come from the same numbers.
//
//	atarigen -o ../gen/atari -rows 0x8000 [-name rows]
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/car"
	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "atarigen:", err)
		os.Exit(1)
	}
}

func bias(k int) int { return look.AtariBias(k) }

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
}

func (t *table) bytes(name string, vals []int) {
	fmt.Fprintf(&t.b, "%s:\n", name)
	for n := 0; n < len(vals); n += 16 {
		var row []string
		for _, v := range vals[n:min(len(vals), n+16)] {
			row = append(row, fmt.Sprintf("$%02X", v&255))
		}
		fmt.Fprintf(&t.b, "        .byte   %s\n", strings.Join(row, ","))
	}
}

// split writes vals as a table of low bytes and one of high.
func (t *table) split(name string, vals []int) {
	lo, hi := make([]int, len(vals)), make([]int, len(vals))
	for n, v := range vals {
		lo[n], hi[n] = v&255, v>>8&255
	}
	t.bytes(name+"_lo", lo)
	t.bytes(name+"_hi", hi)
}

func (t *table) equ(name string, v int) { fmt.Fprintf(&t.equs, "%-12s = %d\n", name, v) }

// osdata is tables only the race reads: they go after the strips, in the
// RAM under the OS ROM, and the client knows them by their addresses.
type osdata struct {
	at    int
	bytes []byte
	inc   strings.Builder
}

func (o *osdata) put(name string, vals []int) {
	fmt.Fprintf(&o.inc, "%-12s = $%04X\n", name, o.at+len(o.bytes))
	for _, v := range vals {
		o.bytes = append(o.bytes, byte(v))
	}
}

func (o *osdata) split(name string, vals []int) {
	lo, hi := make([]int, len(vals)), make([]int, len(vals))
	for n, v := range vals {
		lo[n], hi[n] = v&255, v>>8&255
	}
	o.put(name+"_lo", lo)
	o.put(name+"_hi", hi)
}

func main() {
	out := flag.String("o", "../gen/atari", "where the files go")
	where := flag.String("rows", "c000-d000,d800-fc20", "where the rows' strips are kept: FROM-TO in hex, each a stretch of memory")
	under := flag.Int("under", 0x3DA-112*3-5*48-4*48-5*16-5, "bytes under the ROM, after the players' tables, for their pictures")
	k48 := flag.Bool("k48", false, "the 48K 400/800's build: a plain sky, the near rows in two shifts (look.Atari48K)")
	lowSpr := flag.String("low", "512,208,128,128", "bytes in each stretch of low memory they may have (segments SPRLOW, SPRLOW1...; the rest go with the program)")
	farRow := flag.Int("far", 0, "the first of the far rows whose strips are told apart (ROWS_FAR_AT: where they begin; they are the last in memory): the 5200 has them in a second bank too")
	testSeg := flag.String("testseg", "RODATA", "the segment of the test build's circuits (the 5200: the bank that reads them)")
	tabAt := flag.String("tables", "", "the address (hex) of the tables only the race reads, in a file of their own, rowtab.bin (the 5200: another bank than the strips'); none: after the last strips")
	flag.Parse()
	look.Atari48K = *k48
	check(os.MkdirAll(*out, 0o755))
	v := look.AtariView
	type region struct {
		from, to int
		blob     []byte
	}
	var regions []*region
	for _, part := range strings.Split(*where, ",") {
		r := new(region)
		if _, err := fmt.Sscanf(part, "%x-%x", &r.from, &r.to); err != nil || r.to <= r.from {
			check(fmt.Errorf("-rows %q: FROM-TO in hex", part))
		}
		regions = append(regions, r)
	}

	// The strips. A row's is: ground, the left kerb, the road with its
	// dash, the right kerb, ground; its road begins at pixel AtEdge + the
	// shift. The display list points at byte top - (L >> 2) of the strip
	// whose shift is L & 3, for the road's left edge at pixel L, and may
	// do so for any L that leaves some of the road or its kerbs on the
	// screen: so a strip has ground enough before and after for that, the
	// ground after one being the ground before the next, and no strip
	// lies across a 4K line, which ANTIC's counter cannot cross.
	var tops, topn []int
	reg := 0
	put := func(at int, data []byte) { // data at address `at`, the region's bytes grown to hold it
		r := regions[reg]
		for len(r.blob) < at-r.from+len(data) {
			r.blob = append(r.blob, 0)
		}
		copy(r.blob[at-r.from:], data)
	}
	lastEnd, lastSpan := regions[0].from, regions[0].from // where the strip before's road ended, and where its windows do
	farAt := 0
	tops = make([]int, 4*look.AtN)
	for k := 0; k < look.AtN; k++ {
		r := look.AtariRow(k)
		for p := 0; p < 4; p++ {
			if *k48 && bias(k) == 0 && p&1 == 1 { // (a near row's edge is on an even pixel: the shift under it)
				tops[k*4+p] = tops[k*4+p-1]
				topn = append(topn, topn[len(topn)-1])
				continue
			}
			first := (look.AtEdge + p - r.Kerb) / 4                  // the first byte that is not all ground
			end := (look.AtEdge+p+2*r.HW+r.Kerb+3)/4 + 1             // one past the last
			span := look.AtEdge/4 + (2*r.HW+r.Kerb+2)/4 + 1 + 40 + 1 // bytes from the strip's start that a window may reach
			// its ground before is the ground after the last one's road; its
			// road is past where the last one's windows reach
			start := max(lastEnd, lastSpan-first)
			if start>>12 != (start+span-1)>>12 { // a 4K line inside: start on it
				start = (start + span) &^ 0xFFF
			}
			for start+span > regions[reg].to { // no room left in this stretch of memory: the next
				if reg++; reg == len(regions) {
					check(fmt.Errorf("the strips do not fit in -rows %s", *where))
				}
				start = regions[reg].from
			}
			if k == *farRow && p == 0 {
				farAt = start
			}
			put(start+first, pack(look.AtariPixels(k, p, first*4, (end-first)*4)))
			put(start+span-1, []byte{0})
			lastEnd, lastSpan = start+end, start+span
			tops[k*4+p] = start + look.AtEdge/4 + bias(k)/4 + 1
			if bias(k) == 0 {
				topn = append(topn, start+look.AtEdge/4+64)
			}
		}
	}
	t := new(table)
	// Tables that the players' code reads as well as the rows': with the
	// rows' own, in the RAM after the strips; but where the rows' tables
	// are in a bank of their own (-tables: the 5200), in the program,
	// which every bank has.
	var shared []string
	both := func(o *osdata, name string, vals []int, split bool) {
		if *tabAt == "" {
			if split {
				o.split(name, vals)
			} else {
				o.put(name, vals)
			}
			return
		}
		if split {
			t.split(name, vals)
			shared = append(shared, name+"_lo", name+"_hi")
		} else {
			t.bytes(name, vals)
			shared = append(shared, name)
		}
	}
	last := regions[len(regions)-1]
	os_ := &osdata{at: last.from + len(last.blob)}
	if *tabAt != "" {
		if _, err := fmt.Sscanf(*tabAt, "%x", &os_.at); err != nil {
			check(fmt.Errorf("-tables %q: an address in hex", *tabAt))
		}
	}
	os_.split("rowtop1", tops)
	os_.split("rowtopn", topn)
	finish := func() { // the strips' files, the last with the tables after it (or the tables' own)
		fmt.Printf("the race's tables: %d bytes at $%04X-$%04X\n", len(os_.bytes), os_.at, os_.at+len(os_.bytes)-1)
		if *tabAt != "" {
			check(os.WriteFile(filepath.Join(*out, "rowtab.bin"), os_.bytes, 0o644))
			t.equ("ROWTAB_AT", os_.at)
			t.equ("ROWTAB_LEN", len(os_.bytes))
		} else {
			if os_.at+len(os_.bytes) > last.to {
				check(fmt.Errorf("the tables after the strips are %d bytes too many for -rows %s", os_.at+len(os_.bytes)-last.to, *where))
			}
			last.blob = append(last.blob, os_.bytes...)
		}
		for n, r := range regions {
			check(os.WriteFile(filepath.Join(*out, fmt.Sprintf("rows%d.bin", n)), r.blob, 0o644))
			t.equ(fmt.Sprintf("ROWS%d_AT", n), r.from)
			t.equ(fmt.Sprintf("ROWS%d_LEN", n), len(r.blob))
			fmt.Printf("rows%d.bin: %d bytes at $%04X-$%04X (of $%04X)\n", n, len(r.blob), r.from, r.from+len(r.blob)-1, r.to-1)
		}
		t.equ("ROWS_N", len(regions))
		if *farRow > 0 {
			t.equ("ROWS_FAR", *farRow)
			t.equ("ROWS_FAR_AT", farAt)
			fmt.Printf("rows %d and up: their strips from $%04X\n", *farRow, farAt)
		}
		check(os.WriteFile(filepath.Join(*out, "osdata.inc"), []byte(
			"; GENERATED by cmd/atarigen: tables only the race reads, in the RAM under the OS ROM after the road's\n"+
				"; strips (they load with them). rowtop1 is, for a row and a shift (row*4 + shift), one more than the\n"+
				"; address its window is counted back from (the sum there is made with the carry clear), and a quarter\n"+
				"; of the row's bias further on; rowtopn, for the near rows, the address itself and 64 more, for an\n"+
				"; edge left of the screen.\n"+os_.inc.String()), 0o644))
	}

	// the view
	var z, hw, lmax, lmin []int
	for i := 0; i < v.N; i++ {
		r := look.AtariRow(i)
		z = append(z, int(v.Z[i]))
		hw = append(hw, r.HW)
		lmax = append(lmax, look.AtW-1+r.Kerb)   // the edge may be this far right and the kerb still show
		lmin = append(lmin, 256+1-2*r.HW-r.Kerb) // and this far left (its low byte: the high is $FF)
	}
	var rc strings.Builder
	rc.WriteString("; GENERATED by cmd/atarigen: a row's numbers for road.s's straight-line code. A near row (ROWN): the row,\n" +
		"; its distance's low byte and twice its high, its half width, one more than the furthest right its\n" +
		"; edge may be, and the low byte of the furthest left. A far one (ROWF): its half width less its bias,\n" +
		"; in two bytes, and the furthest right with the bias.\n")
	var biases []int
	near := 0
	for i := 0; i < v.N; i++ {
		b := bias(i)
		biases = append(biases, b)
		if b == 0 {
			if near != i {
				check(fmt.Errorf("row %d is near, and row %d was not", i, i-1))
			}
			near++
			fmt.Fprintf(&rc, "        ROWN    %d, $%02X, %d, %d, %d, %d\n", i, z[i]&255, 2*(z[i]>>8), hw[i], lmax[i]+1, lmin[i])
			continue
		}
		name := "ROWF"
		if i == look.AtFarRow { // (it always begins a stretch: look/atari.go)
			name = "ROWZ"
		}
		fmt.Fprintf(&rc, "        %s    %d, $%02X, %d, $%02X, $%02X, %d\n", name, i, z[i]&255, 2*(z[i]>>8), (hw[i]-b)&255, (hw[i]-b)>>8&255, lmax[i]+b+1)
	}
	check(os.WriteFile(filepath.Join(*out, "rowcode.inc"), []byte(rc.String()), 0o644))
	t.equ("NEAR_N", near)
	both(os_, "tbias", biases, false)
	t.equ("VIEW_AHEAD", (z[v.N-1]+255)>>8+1) // slices past the eye's that a row may show
	both(os_, "tz", z, true)
	both(os_, "thw", hw, false)
	var ddx, ddy []int
	for b := 0; b < 15; b++ {
		ddx = append(ddx, int(v.DDX[b]))
		ddy = append(ddy, int(v.DDY[b]))
	}
	t.split("tddx", ddx)
	t.split("tddy", ddy)
	t.equ("VIEW_N", v.N)
	t.equ("VIEW_RISE", v.Rise)
	t.equ("LAT_X", int(v.LatX))
	t.equ("LAT_D", int(v.LatD))
	t.equ("OWN_ROW", ownRow())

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

	// the backdrop: each line its period (64 bytes) and 48 more of it again,
	// for the fetch of a line that scrolls, in 128 bytes: loaded at the
	// start of a page, no line's fetch crosses one, and a scroll changes
	// only the low byte of each line's address. Inks: 1 the far hills, 2
	// the nearer, 3 the clouds.
	var back []byte
	strip := func(lines [][]uint8, ink func(uint8) uint8) {
		for _, line := range lines {
			inks := make([]uint8, look.AtBack)
			for x, v := range line {
				inks[x] = ink(v)
			}
			row := pack(inks)
			back = append(back, row...)
			back = append(back, row[:48]...)
			back = append(back, make([]byte, 128-len(row)-48)...)
		}
	}
	if !*k48 { // (the 48K build's sky is plain)
		strip(look.AtariClouds(), func(v uint8) uint8 { return v * 3 })
		strip(look.AtariHills(), func(v uint8) uint8 { return v })
	}
	check(os.WriteFile(filepath.Join(*out, "back.bin"), back, 0o644))
	t.equ("BACK_LINE", 128)
	t.equ("CLOUD_Y", look.AtCloudY)
	t.equ("CLOUD_N", look.AtCloudN)
	t.equ("HILL_N", look.AtHills)

	// the colours, a theme a row: the sky's eight; the far hills, the
	// nearer, the cloud; the ground's two, the road's two, the kerb's two,
	// the paint; its trees
	var cols []int
	for _, name := range track.Themes {
		sky, class := look.AtariColours(look.ThemeOf(name))
		for _, c := range sky {
			cols = append(cols, int(c))
		}
		for _, cl := range []uint8{look.CFar, look.CFar2, look.CCloud, look.CGrassA, look.CGrassB, look.CRoadA, look.CRoadB, look.CKerbA, look.CKerbB, look.CLine, look.CLeaf2} {
			cols = append(cols, int(class[cl]))
		}
	}
	t.bytes("tcolours", cols)
	t.equ("THEME_LEN", len(cols)/len(track.Themes))

	// the player's own car, steered left, straight and right: a line's
	// player 0, player 1 and player 2, then where its tyres begin
	var own []int
	for steer := -1; steer <= 1; steer++ {
		car := look.AtariOwn(steer)
		for _, v := range car.Livery {
			own = append(own, int(v>>8))
		}
		for _, v := range car.Livery {
			own = append(own, int(v&255))
		}
		for _, v := range car.White {
			own = append(own, int(v))
		}
		t.equ(fmt.Sprintf("OWN_TYRES%d", steer+1), car.Tyres)
	}
	both(os_, "town", own, false)
	t.equ("OWN_H", look.AtOwnH)
	t.equ("OWN_X", look.AtOwnX)
	t.equ("OWN_FOOT", look.AtOwnFoot)
	t.equ("OWN_TYREL", look.AtTyreL)
	t.equ("OWN_TYRER", look.AtTyreR)
	// the eight liveries
	_, classDay := look.AtariColours(look.ThemeOf("day"))
	var liv []int
	for n := 0; n < 8; n++ {
		liv = append(liv, int(classDay[int(look.CBody)+n]))
	}
	t.bytes("tlivery", liv)

	// the other cars and the things beside the road (look/atarispr.go): a
	// picture of each kind at each width it is ever shown, the first of
	// them under the ROM while there is room; where each is, and how tall;
	// which width a kind is on each row; how far across a thing stands
	// from the road's middle on each row; a width's clocks and its size
	// code; a car's tyres at each width
	var sp strings.Builder
	sp.WriteString("; GENERATED by cmd/atarigen: the players' pictures (server/internal/look/atarispr.go). shp_lo, shp_hi\n" +
		"; and shp_h are, for a kind and a width (kind*16 + width), where its picture is and how many lines\n" +
		"; (0: there is none); wrow, for a class and a row (class*48 + row), which width ($FF: not drawn);\n" +
		"; soff, for a row, how far from the road's middle a thing stands: at 98 to the right and to the left,\n" +
		"; at 124 to the right and to the left (each 48); swidth and ssize a width's clocks and its size\n" +
		"; code; styre, stl and str where a car's tyres begin (lines down) and are (clocks across).\n" +
		"        .export shp_lo, shp_hi, shp_h, wrow, soff, swidth, ssize, styre, stl, str, tthing\n")
	var slo, shi, sh []string
	room := *under // bytes left under the ROM for pictures (after these tables)
	var low []int  // ...and in each stretch of low memory they may have
	for _, part := range strings.Split(*lowSpr, ",") {
		var n int
		if _, err := fmt.Sscan(part, &n); err == nil {
			low = append(low, n)
		}
	}
	lowPart := make([]strings.Builder, len(low))
	var osPart, mainPart strings.Builder
	for kind := 0; kind < look.AtKinds; kind++ {
		for wi := range look.AtWidths {
			shape := look.AtariShape(kind, wi)
			if shape == nil || (kind == look.AtKBody && shape.Size == 1) {
				slo, shi, sh = append(slo, "0"), append(shi, "0"), append(sh, "0")
				continue
			}
			label := fmt.Sprintf("s%d_%d", kind, wi)
			slo, shi, sh = append(slo, "<"+label), append(shi, ">"+label), append(sh, fmt.Sprint(shape.H))
			var bytes []string
			for _, b := range shape.Lines {
				bytes = append(bytes, fmt.Sprintf("$%02X", b))
			}
			line := fmt.Sprintf("%s: .byte %s\n", label, strings.Join(bytes, ","))
			placed := false
			if room >= shape.H {
				room -= shape.H
				osPart.WriteString(line)
				placed = true
			}
			for k := range low {
				if !placed && low[k] >= shape.H {
					low[k] -= shape.H
					lowPart[k].WriteString(line)
					placed = true
				}
			}
			if !placed {
				mainPart.WriteString(line)
			}
		}
	}
	list := func(name string, vals []string) {
		fmt.Fprintf(&sp, "%s:\n", name)
		for n := 0; n < len(vals); n += 16 {
			fmt.Fprintf(&sp, "        .byte   %s\n", strings.Join(vals[n:min(len(vals), n+16)], ","))
		}
	}
	nums := func(vals []int) (out []string) {
		for _, v := range vals {
			out = append(out, fmt.Sprintf("$%02X", v&255))
		}
		return
	}
	sp.WriteString("        .segment \"OSSPR\"\n")
	list("shp_lo", slo)
	list("shp_hi", shi)
	list("shp_h", sh)
	var wrow, soff []int
	for class := 0; class < look.AtClasses; class++ {
		for r := 0; r < v.N; r++ {
			wrow = append(wrow, look.AtariWidth(look.AtKindOf(class), r))
		}
	}
	for _, lat := range []int{98, -98, 124, -124} { // (how far, not which way: the sum is rounded down either way)
		for r := 0; r < v.N; r++ {
			off := (lat * look.AtariRow(r).HW) >> 6
			if off < 0 {
				off = -off
			}
			soff = append(soff, off)
		}
	}
	list("wrow", nums(wrow))
	list("soff", nums(soff))
	var sw, ss, st0, stl, str []int
	for wi, w := range look.AtWidths {
		sw = append(sw, w)
		body := look.AtariShape(look.AtKBody, wi)
		ss = append(ss, map[int]int{1: 0, 2: 1, 4: 3}[body.Size])
		st0, stl, str = append(st0, body.Tyre), append(stl, body.TyreL), append(str, body.TyreR)
	}
	list("swidth", nums(sw))
	list("ssize", nums(ss))
	list("styre", nums(st0))
	list("stl", nums(stl))
	list("str", nums(str))
	list("tthing", nums([]int{int(classDay[look.CBoardY]), int(classDay[look.CBoardB]), int(classDay[look.CBoardW]), int(classDay[look.CKerbB]), int(classDay[look.CLight])}))
	sp.WriteString(osPart.String())
	for k := range lowPart {
		name := "SPRLOW"
		if k > 0 {
			name = fmt.Sprintf("SPRLOW%d", k)
		}
		fmt.Fprintf(&sp, "        .segment \"%s\"\n", name)
		sp.WriteString(lowPart[k].String())
	}
	sp.WriteString("        .rodata\n")
	sp.WriteString(mainPart.String())
	check(os.WriteFile(filepath.Join(*out, "spr.s"), []byte(sp.String()), 0o644))
	t.equ("FAR_ROW", look.AtFarRow)
	t.equ("Z_NEAR", int(v.Z[0]))
	t.equ("Z_FAR", int(v.Z[v.N-1]))
	t.equ("Z_ZONE", int(v.Z[look.AtFarRow-1])) // nothing further off than this is on a near row
	t.equ("Z_THINGS", int(v.Z[look.AtThings])) // things beside the road are drawn out to here
	t.equ("SPR_LOOK", look.AtLook)             // ...and so many of them looked at, at the most
	for k := 0; k < v.N; k++ {
		if v.Z[k] >= 0x400 {
			t.equ("ROW_400", k) // the first row 4 slices off and more
			break
		}
	}
	t.equ("SPR_CLASSES", look.AtClasses)

	// the circuits that come with the game, for a build that has no server
	// to ask (TEST=1): their bytes as the server sends them
	all, err := tracks.All()
	check(err)
	tt := new(table)
	var at, lens []int
	var bytesAll []int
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
	tb := new(table)
	tb.bytes("_test_tracks", bytesAll)
	check(os.WriteFile(filepath.Join(*out, "testtrack.s"), []byte(fmt.Sprintf(
		"; GENERATED by cmd/atarigen: the circuits' bytes, for the test build.\n"+
			"        .export _test_tracks, _test_at_lo, _test_at_hi, _test_len_lo, _test_len_hi, _test_count\n        .rodata\n%s_test_count: .byte %d\n        .segment \"%s\"\n%s",
		tt.b.String(), len(all), *testSeg, tb.b.String())), 0o644))

	names := []string{"tddx_lo", "tddx_hi", "tddy_lo", "tddy_hi",
		"ctop_lo", "ctop_hi", "caccel", "cturn", "ccent_lo", "ccent_hi", "tcolours", "tlivery"}
	names = append(names, shared...)
	if len(shared) > 0 {
		t.equ("SHARED_TABLES", 1) // (tbias, tz, thw and town are the program's: import them)
	}
	check(os.WriteFile(filepath.Join(*out, "tables.s"), []byte(
		"; GENERATED by cmd/atarigen from the server's own tables (internal/road, car, look).\n        .export "+strings.Join(names, ", ")+"\n        .rodata\n"+t.b.String()), 0o644))
	finish()
	check(os.WriteFile(filepath.Join(*out, "tables.inc"), []byte("; GENERATED by cmd/atarigen.\n"+t.equs.String()), 0o644))
}

// ownRow is the row the player's own car stands on.
func ownRow() int {
	v := look.AtariView
	for i := 0; i < v.N; i++ {
		if int(v.Z[i]) >= 160 {
			return i
		}
	}
	return 0
}
