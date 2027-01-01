package main

// The race's picture, as the client is built from it: the background's
// tiles and the two maps, the palettes, the loop that slides the road (four
// copies of it, a set of rows each), and the tables the road's sums want.
// internal/look/sms.go is the picture they have to make.

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/pal"
	"fujif1/internal/track"
)

// The chip's memory in a race. Sprites' tiles are the first 238 (the
// sprites read the lower 256): the player's car, five areas for the other
// cars' (four shown and one being loaded), the things. The background has
// what is left, some of it in the rows of the maps that are never shown.
const (
	vrMapA   = 0x3800 // the map shown on the words, the sky, and the upper four lines of a row of road
	vrMapB   = 0x3000 // ...and the one for the lower four: only its rows of road are used
	vrSAT    = 0x3F00
	tOwn     = 0  // the player's car: three poses of 16 tiles
	tArea    = 48 // the others' areas: five of 16
	tThings  = 128
	tSprites = 238
	setPairs = 48
	pairSize = 8
	stSize   = setPairs*pairSize + 6
	setLand  = 32                               // before a set's stream: where an interrupt's pushes land while the program fills it with its own
	setSize  = setLand + stSize + look.SmsN + 2 // that, the stream, the rows' pages, two bytes no one reads
	bodyAt   = 96                               // cycles from a line's interrupt to its part of the loop
	inkG     = 9                                // the background's colours that change down the road: ground, kerb, dash, road
)

// bgFree is the tiles the background may use, in the order they are given.
func bgFree() (out []int) {
	add := func(a, b int) {
		for n := a; n <= b; n++ {
			out = append(out, n)
		}
	}
	add(tSprites, 383)
	add(384, 407) // map B's rows 0-11
	add(432, 447) // its rows 24-27, and the 256 bytes after it
	add(496, 503) // map A's rows 24-27
	add(506, 507) // between the two halves of the sprites' table
	return
}

// The background's colours.
var bgClass = []uint8{look.CHudBg, look.CLine, look.CSky1, look.CSky2, look.CSky3, look.CFar, look.CFar2, look.CLight, look.CHudDim}

func bgIndex(cl uint8) uint8 {
	if cl == look.CCloud || cl == look.CHudFg {
		cl = look.CLine
	}
	for n, c := range bgClass {
		if c == cl {
			return uint8(n)
		}
	}
	panic(fmt.Sprint("no background colour for class ", cl))
}

type tile [64]uint8 // colour numbers, a row at a time

func (t tile) flip() (o tile) {
	for y := 0; y < 8; y++ {
		for x := 0; x < 8; x++ {
			o[y*8+x] = t[y*8+7-x]
		}
	}
	return
}

// planes is a tile as the chip keeps it: four bytes a row, a bit plane each.
func planes(t tile) (o [32]byte) {
	for y := 0; y < 8; y++ {
		for x := 0; x < 8; x++ {
			for p := 0; p < 4; p++ {
				if t[y*8+x]>>p&1 != 0 {
					o[y*4+p] |= 0x80 >> x
				}
			}
		}
	}
	return
}

type tileSet struct {
	free  []int
	tiles []tile
	at    map[tile]int // the entry in a map: tile number, and bit 9 for turned over
}

func (s *tileSet) name(t tile) int {
	if e, ok := s.at[t]; ok {
		return e
	}
	if len(s.tiles) == len(s.free) {
		check(fmt.Errorf("the background has more tiles than the %d there is room for", len(s.free)))
	}
	n := s.free[len(s.tiles)]
	s.tiles = append(s.tiles, t)
	s.at[t] = n
	if f := t.flip(); f != t {
		if _, ok := s.at[f]; !ok {
			s.at[f] = n | 0x200
		}
	}
	return n
}

var txtCram, txtFont string

// raceGen writes the race's files.
func raceGen(out, head string) {
	set := &tileSet{free: bgFree(), at: map[tile]int{}}
	var solid = func(c uint8) (t tile) {
		for i := range t {
			t[i] = c
		}
		return
	}
	black := set.name(solid(0))
	ground := set.name(solid(inkG))
	// the words' letters: white on black, a tile each
	const chars = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ/:.-'\""
	var font []int
	for _, ch := range chars {
		c := look.NewCanvas(8, 8)
		c.Rect(0, 0, 8, 8, look.CHudBg)
		c.Text(look.Font8, 0, 0, string(ch), look.CHudFg, look.CNone, 1, 1)
		var t tile
		for i, cl := range c.Pix {
			t[i] = bgIndex(cl)
		}
		font = append(font, set.name(t))
	}
	var lamps [2]int
	for n, cl := range []uint8{look.CHudDim, look.CLight} {
		c := look.NewCanvas(8, 8)
		c.Rect(0, 0, 8, 8, look.CHudBg)
		c.Rect(0, 0, 6, 6, cl)
		var t tile
		for i, k := range c.Pix {
			t[i] = bgIndex(k)
		}
		lamps[n] = set.name(t)
	}
	// map A: the words' bar, the sky; then the road, which map B has too
	mapA := make([]int, 24*32)
	for i := range mapA {
		mapA[i] = black
	}
	for row := 2; row < 12; row++ {
		for col := 0; col < 32; col++ {
			var t tile
			for y := 0; y < 8; y++ {
				for x := 0; x < 8; x++ {
					t[y*8+x] = bgIndex(look.SmsSkyAt(col*8+x, row*8+y))
				}
			}
			mapA[row*32+col] = set.name(t)
		}
	}
	sky := len(set.tiles)
	roadInk := [5]uint8{inkG + 3, inkG, inkG + 1, 1, inkG + 2} // look.SmsInk*: road, ground, kerb, white, dash
	for row := 12; row < 24; row++ {
		var src [8][look.SmsW]uint8
		for y := 0; y < 8; y++ {
			src[y] = look.SmsSource(look.SmsH - 1 - (row*8 + y))
		}
		for col := 0; col < 32; col++ {
			var t tile
			for y := 0; y < 8; y++ {
				for x := 0; x < 8; x++ {
					t[y*8+x] = roadInk[src[y][col*8+x]]
				}
			}
			mapA[row*32+col] = set.name(t)
		}
	}
	fmt.Printf("sms: the background has %d tiles of %d (%d before the road's)\n", len(set.tiles), len(set.free), sky)

	var tiles, names, road []byte
	for _, t := range set.tiles {
		p := planes(t)
		tiles = append(tiles, p[:]...)
	}
	for i, e := range mapA {
		names = append(names, byte(e), byte(e>>8))
		if i >= 12*32 {
			road = append(road, byte(e), byte(e>>8))
		}
	}
	check(os.WriteFile(filepath.Join(out, "bgtiles.bin"), tiles, 0o644))
	check(os.WriteFile(filepath.Join(out, "mapa.bin"), names, 0o644))
	check(os.WriteFile(filepath.Join(out, "roadmap.bin"), road, 0o644))
	// where each row of tiles has something that is not ground: what is cut
	// outside of that changes nothing (cutsGen)
	roadFrom, roadTo = nil, nil
	for g := 0; g < look.SmsN/look.SmsGroup; g++ {
		from, to := 32, 0
		for col := 0; col < 32; col++ {
			if mapA[(12+g)*32+col] != ground {
				from, to = min(from, col), col+1
			}
		}
		if from >= to {
			check(fmt.Errorf("the road's row of tiles %d is all ground", g))
		}
		roadFrom, roadTo = append(roadFrom, from), append(roadTo, to)
	}

	var inc strings.Builder
	inc.WriteString(head)
	def := func(name string, v int) { fmt.Fprintf(&inc, "        defc    %-12s = %d\n", name, v) }
	def("VR_MAPA", vrMapA)
	def("VR_MAPB", vrMapB)
	def("VR_SAT", vrSAT)
	def("T_OWN", tOwn)
	def("T_AREA", tArea)
	def("T_THINGS", tThings)
	def("T_BLACK", black)
	def("T_GROUND", ground)
	def("T_LAMP0", lamps[0])
	def("T_LAMP1", lamps[1])
	def("BG_TILES", len(set.tiles))
	def("SET_PAIRS", setPairs)
	def("SET_ST", setLand)
	def("SET_PAGES", setLand+stSize)
	def("SET_SIZE", setSize)
	def("ROAD_N", look.SmsN)
	def("ROAD_Y", look.SmsRoad)
	def("GROUPS", look.SmsN/look.SmsGroup)
	def("INK_G", inkG)
	def("OWN_ROW", look.SmsOwnRow)
	more := spriteGen(out, head)
	var consts []string
	for name := range more {
		consts = append(consts, name)
	}
	sort.Strings(consts)
	for _, name := range consts {
		def(name, more[name])
	}
	check(os.WriteFile(filepath.Join(out, "race.inc"), []byte(inc.String()), 0o644))

	// the background's tiles as runs: where in the chip's memory, how many bytes
	var d table
	var runs []int
	for n := 0; n < len(set.tiles); {
		m := n
		for m+1 < len(set.tiles) && set.free[m+1] == set.free[m]+1 {
			m++
		}
		runs = append(runs, set.free[n]*32&255, set.free[n]*32>>8, (m+1-n)*32&255, (m+1-n)*32>>8)
		n = m + 1
	}
	runs = append(runs, 0, 0, 0, 0)
	d.bytes("bg_runs", runs)
	var fontTab []int
	for ch := 32; ch < 96; ch++ {
		n := strings.IndexByte(chars, byte(ch))
		if n < 0 {
			n = 0
		}
		fontTab = append(fontTab, font[n]&255, font[n]>>8)
	}

	// the colours: a theme's 32, then what each zone of the road writes.
	// A zone is the slice's two low bits doubled, and its half; 8 is the
	// line across the road. Its eight bytes: the kerb and the dash (a
	// word the loop takes as one), one no one reads and the ground... in
	// the order the program pushes them (src/sms/road.asm).
	themes := track.Themes // (a circuit names its theme by number)
	var cram, zones []int
	for _, name := range themes {
		class := look.SmsColours(look.Themes[name])
		for _, cl := range bgClass {
			cram = append(cram, int(class[cl]))
		}
		cram = append(cram, int(class[look.CGrassA]), int(class[look.CKerbA]), int(class[look.CRoadA]), int(class[look.CRoadA]), 0, 0, 0)
		for _, cl := range []uint8{look.CTyre, look.CTyre, look.CDark, look.CLine, look.CLight, look.CLeaf} {
			cram = append(cram, int(class[cl]))
		}
		for n := 6; n < 16; n++ {
			cram = append(cram, 0)
		}
		for z := 0; z < 9; z++ {
			g, k, dd, r := class[look.CGrassA], class[look.CKerbA], class[look.CRoadA], class[look.CRoadA]
			if z < 8 && z>>2&1 == 1 {
				g = class[look.CGrassB]
			}
			if z < 8 && z&1 == 1 {
				k = class[look.CKerbB]
			}
			if z == 8 || z>>1&1 == 0 {
				dd = class[look.CLine]
			}
			if z == 8 {
				r = class[look.CLine]
			}
			// as it is: the first colour's place (the ground's), ground, kerb, dash;
			// as the road's colour changes: the kerb's place, kerb, dash, road
			zones = append(zones, inkG, int(g), int(k), int(dd), inkG+1, int(k), int(dd), int(r))
		}
	}
	d.bytes("theme_cram", cram)
	d.bytes("theme_zones", zones)
	var liv []int
	for _, name := range themes {
		class := look.SmsColours(look.Themes[name])
		for n := 0; n < 8; n++ {
			liv = append(liv, int(class[look.CBody+uint8(n)]), int(class[look.SmsWing(n)]))
		}
	}
	d.bytes("theme_livery", liv)
	// the screens of words: 64 letters, a bit a pixel (src/sms/scr.c makes
	// seven copies of them in the chip's memory, a form each); and their
	// colours: the screen's green, white, dim; then the eight seats' as
	// bars under white letters, darkened for that
	var txt []int
	for ch := 32; ch < 96; ch++ {
		c := look.NewCanvas(8, 8)
		c.Text(look.Font8, 0, 0, string(rune(ch)), look.CHudFg, look.CNone, 1, 1)
		for y := 0; y < 8; y++ {
			v := 0
			for x := 0; x < 8; x++ {
				if c.Pix[y*8+x] != look.CNone {
					v |= 0x80 >> x
				}
			}
			txt = append(txt, v)
		}
	}
	var tf table
	tf.bytes("_txt_font", txt)
	txtFont = tf.file("CARS") // (the cars' bank has the room)
	cr := []int{0x04, 0x3F, 0x2A}
	for n := 0; n < 8; n++ {
		v := look.Liveries[n]
		dark := (v>>16&255)*3/4<<16 | (v>>8&255)*3/4<<8 | (v&255)*3/4
		c := pal.Nearest(pal.Six2[:], dark)
		if c == 0x3F || c == 0x04 {
			c = 0x2A
		}
		cr = append(cr, c)
	}
	f0 := table{}
	f0.bytes("_txt_cram", cr)
	txtCram = f0.b.String()
	var themeOf []string
	for n, name := range themes {
		themeOf = append(themeOf, fmt.Sprintf("%d %s", n, name))
	}
	fmt.Fprintf(&d.b, "; themes: %s\n", strings.Join(themeOf, ", "))

	// the first row with a distance of d + 1 or more, for d from 0: what
	// the program asks to find where a slice begins on the screen
	v := look.SmsView
	var zinv []int
	for dist := 1; dist <= 1536; dist++ {
		zinv = append(zinv, sort.Search(v.N, func(k int) bool { return int(v.Z[k]) >= dist }))
	}
	var f table
	f.name = append(f.name, "_txt_cram")
	f.b.WriteString(txtCram)
	f.bytes("hud_font", fontTab)
	f.bytes("zinv_pre", make([]int, 128))
	f.bytes("zinv", zinv)
	// the far rows, which are a slice or more apart: their distances
	var zrow []int
	for k := 0; k < v.N; k++ {
		zrow = append(zrow, int(v.Z[k])&255, int(v.Z[k])>>8)
	}
	f.bytes("zrow", zrow)
	var bends []int
	for _, x := range v.DDX {
		bends = append(bends, int(x>>8)&255, int(x>>16)&255)
	}
	f.bytes("tddx", append(bends, 0, 0))
	// each line's place in a set's stream: the road's lines from 96, and a
	// row's (191 less the line)
	var r8 []int
	for k := 0; k < v.N; k++ {
		at := r8At(look.SmsH - 1 - k)
		r8 = append(r8, at&255, at>>8)
	}
	f.bytes("row_r8", r8)
	text := head + "        PUBLIC  bg_tiles, bg_mapa, bg_road\n" + d.file("RDATA") +
		"bg_tiles:\n        BINARY  \"bgtiles.bin\"\nbg_mapa:\n        BINARY  \"mapa.bin\"\n" +
		"        SECTION rodata_user\nbg_road:\n        BINARY  \"roadmap.bin\"\n" + strings.Replace(f.file("rodata_user"), "        SECTION rodata_user\n", "", 1)
	check(os.WriteFile(filepath.Join(out, "racedata.asm"), []byte(text+txtFont), 0o644))
	if setLand%8 != 0 || setSize%8 != 0 || setSize != 520 {
		check(fmt.Errorf("a set is %d bytes, its stream %d in: src/sms/road.asm has the sets where an event's bytes are in one page", setSize, setLand))
	}
	if v.LatX != 477 || v.LatD != 1280 {
		check(fmt.Errorf("the road's numbers are not the ones src/sms/road.asm has: %d, %d", v.LatX, v.LatD))
	}
	loopGen(out, head)
	cutsGen(out, head)
	farGen(out, head)
}

// farGen writes the parts of road_rows that are a row at a time, each row
// with its own distance: the bends of rows 94 down to 87 (wfar.inc), and
// the colours of rows 85 to 95, every second one (efar.inc). They are
// included in the middle of road_rows: the stack pointer is in a table
// there, so nothing is called.
func farGen(out, head string) {
	v := look.SmsView
	var w, e strings.Builder
	w.WriteString(head)
	e.WriteString(head)
	for k := look.SmsN - 2; k >= 87; k-- {
		fmt.Fprintf(&w, "        ld      a,c\n        add     a,%d\n        ld      a,%d\n        adc     a,0\n        add     a,a\n        add     a,b\n"+
			"        ld      l,a\n        ld      h,s_ddx / 256\n        ld      e,(hl)\n        inc     h\n        ld      d,(hl)\n        push    de\n", int(v.Z[k])&255, int(v.Z[k])>>8)
	}
	for k := 85; k < look.SmsN; k += 2 {
		at := pairSize * ((look.SmsN - 1 - k) / 2) // its event's place in the stream (IY)
		fmt.Fprintf(&e, "        ld      a,(eyefrac)\n        add     a,%d\n        ld      l,a\n        ld      a,%d\n        adc     a,0\n        ld      h,a\n        add     hl,hl\n"+
			"        ld      a,(ring0)\n        add     a,h\n        ld      l,a\n        ld      h,s_zone / 256\n        ld      a,(hl)\n        cp      ZONE_LINE\n        jr      nz,ef%dz\n", int(v.Z[k])&255, int(v.Z[k])>>8, k)
		fmt.Fprintf(&e, "        ld      hl,line_seen\n        ld      a,(hl)\n        or      a\n        jr      nz,ef%dl\n        inc     (hl)\n        push    iy\n        pop     hl\n        ld      de,%d\n        add     hl,de\n        ld      (line_hi),hl\n"+
			"ef%dl:  ld      hl,line_n\n        inc     (hl)\n        ld      a,ZONE_LINE\n", k, at+6, k)
		fmt.Fprintf(&e, "ef%dz:  ld      l,a\n        ld      h,ztab / 256\n        inc     l\n        ld      a,(hl)\n        ld      (iy+%d),a\n"+
			"        inc     l\n        ld      a,(hl)\n        ld      (iy+%d),a\n        inc     l\n        ld      a,(hl)\n        ld      (iy+%d),a\n", k, at+3, at+4, at+5)
	}
	check(os.WriteFile(filepath.Join(out, "wfar.inc"), []byte(w.String()), 0o644))
	check(os.WriteFile(filepath.Join(out, "efar.inc"), []byte(e.String()), 0o644))
}

// cutsGen writes road_cuts' middle: each group of four lines' slides read
// where they are in the set (IX its stream, moved on every seven groups;
// IY its rows' top bytes, the farthest row's), the lesser of the first
// line's and the last's, what that cuts, and the group's job if it is not
// what the maps have (src/sms/road.asm: ct_new).
// roadFrom and roadTo are, for each row of the road's tiles (the farthest
// first), the columns that have something of the road.
var roadFrom, roadTo []int

// cutsGen writes the code that says, for each row of the road's tiles (a
// group of eight lines), how many of its columns are ground now: so many
// of the road's own columns from its right end, or ($80 more) from its
// left. A column that is ground anyway is not counted: nothing is written
// for it. The lesser of the group's first and last lines' slides (sixteen
// bits, signed) is the one that says.
func cutsGen(out, head string) {
	var b strings.Builder
	b.WriteString(head + "        PUBLIC  cut_groups, cut_lo, cut_hi\n        EXTERN  cut_code, ct_new\n        SECTION SPRB\ncut_groups:\n")
	const pitch = 4 * look.SmsGroup // a group's bytes of the stream: four a line
	const per = 96 / pitch          // groups to a place of IX: the last's second slide is a group's bytes on
	for g := 0; g < look.SmsN/look.SmsGroup; g++ {
		if g > 0 && g%per == 0 {
			fmt.Fprintf(&b, "        ld      de,%d\n        add     ix,de\n", pitch*per)
		}
		at := pitch * (g % per)
		from, to := roadFrom[g], roadTo[g]
		fmt.Fprintf(&b, "        ld      d,(iy%+d)\n        ld      e,(ix+%d)\n        ld      b,(iy%+d)\n        ld      c,(ix+%d)\n", -look.SmsGroup*g, at+6, -look.SmsGroup*g-look.SmsGroup+1, at+pitch)
		fmt.Fprintf(&b, "        ld      a,e\n        sub     c\n        ld      a,d\n        sbc     a,b\n        jp      po,cg%da\n        xor     $80\ncg%da:  jp      m,cg%db\n        ld      d,b\n        ld      e,c\n", g, g, g)
		// another page: all of the road's columns, that way
		fmt.Fprintf(&b, "cg%db:  ld      a,d\n        or      a\n        jr      z,cg%dr\n        inc     a\n        jr      z,cg%dl\n        ld      a,d\n        and     $80\n        or      %d\n        jr      cg%dc\n", g, g, g, to-from, g)
		// from the right: the slide's columns, less those right of the road
		fmt.Fprintf(&b, "cg%dr:  ld      a,e\n        rrca\n        rrca\n        rrca\n        and     31\n        sub     %d\n        jr      nc,cg%dm\n        xor     a\ncg%dm:  cp      %d\n        jr      c,cg%dc\n        ld      a,%d\n        jr      cg%dc\n", g, 32-to, g, g, to-from+1, g, to-from, g)
		// from the left: 32 less the slide's columns, less those left of the road
		fmt.Fprintf(&b, "cg%dl:  ld      a,e\n        rrca\n        rrca\n        rrca\n        and     31\n        ld      b,a\n        ld      a,%d\n        sub     b\n        jr      c,cg%dz\n        jr      z,cg%dc\n        cp      %d\n        jr      c,cg%dn\n        ld      a,%d\ncg%dn:  or      $80\n        jr      cg%dc\ncg%dz:  xor     a\n", g, 32-from, g, g, to-from+1, g, to-from, g, g, g)
		fmt.Fprintf(&b, "cg%dc:  ld      hl,cut_code+%d\n        cp      (hl)\n        ld      c,%d\n        call    nz,ct_new\n", g, g, g)
	}
	b.WriteString("        ret\n")
	var t table
	t.bytes("cut_lo", roadFrom)
	t.bytes("cut_hi", roadTo)
	b.WriteString(t.b.String())
	check(os.WriteFile(filepath.Join(out, "cuts.asm"), []byte(b.String()), 0o644))
}

// r8At is where line y's slide is in a set (from the set's start).
func r8At(y int) int {
	if y&1 == 1 {
		return setLand + pairSize*((y-95)/2)
	}
	return setLand + pairSize*((y-96)/2) + 6
}

// loopGen writes the loop: four copies, each with the addresses of the set
// its sums are for. Two lines are 456 cycles:
//
//	  0  the first line's slide; where the three colours go
//	104  the three colours, 12 cycles apart: written 211, 223 and 235
//	     cycles after the line's interrupt, while the beam is off
//	144  a row's sums
//	260  the second line's slide; on every second pair, which map
//	     (written 215 cycles after that line's interrupt)
//	     ...and a row's sums about it
//
// A row's sums: the slide (IX, and B its top byte) on by the lean (DE, its
// sign in C); where that is, into the set; the lean on by the row's bend.
func loopGen(out, head string) {
	var b strings.Builder
	b.WriteString(head)
	b.WriteString("        EXTERN  _sets, _w_ddx, loop_out\n")
	sum1 := func(set, n int) string { // to the carry's use
		return "        exx\n        add     ix,de\n"
	}
	sum2 := func(set, n int) string {
		page, r8 := fmt.Sprintf("_sets+%d", set*setSize+setLand+stSize+look.SmsN), fmt.Sprintf("_sets+%d", set*setSize+setLand+stSize+look.SmsN+1)
		if n+1 < look.SmsN {
			page = fmt.Sprintf("_sets+%d", set*setSize+setLand+stSize+n+1)
			r8 = fmt.Sprintf("_sets+%d", set*setSize+r8At(look.SmsH-2-n))
		}
		return "        ld      a,b\n        adc     a,c\n        ld      b,a\n" +
			"        ld      (" + page + "),a\n        ld      a,ixh\n        ld      (" + r8 + "),a\n" +
			fmt.Sprintf("        ld      hl,(_w_ddx+%d)\n", 2*n) +
			"        add     hl,de\n        ex      de,hl\n        ld      a,d\n        rla\n        sbc     a,a\n        ld      c,a\n        exx\n"
	}
	even := "        pop     hl\n        out     (c),l\n        out     (c),b\n        pop     de\n        out     (c),e\n        ld      a,$C0\n        out     (c),a\n" +
		"        pop     hl\n        dec     c\n        ld      a,0\n        nop\n        nop\n" +
		"        out     (c),d\n        out     (c),l\n        out     (c),h\n        inc     c\n"
	for set := 0; set < 4; set++ {
		if set%2 == 0 {
			fmt.Fprintf(&b, "        SECTION LOOP%c\n", 'A'+set/2)
		}
		fmt.Fprintf(&b, "        PUBLIC  loop%d\nloop%d:\n", set, set)
		for j := 0; j < setPairs; j++ {
			b.WriteString(even)
			b.WriteString(sum1(set, 2*j) + sum2(set, 2*j))
			b.WriteString("        pop     hl\n        out     (c),l\n        out     (c),b\n")
			two := false // (one map: nothing to change down the road; the cycles are the same)
			// which map the line after next is shown from: the upper four
			// lines of a row of tiles from A, the lower from B
			if two {
				which := 0xFF
				if j/2%2 == 1 {
					which = 0xFD
				}
				fmt.Fprintf(&b, "        ld      a,$%02X\n        out     (c),a\n", which)
			} else {
				b.WriteString("        ld      a,0\n        jr      ASMPC+2\n")
			}
			b.WriteString(sum1(set, 2*j+1))
			b.WriteString("        exx\n        ld      a,$82\n")
			if two {
				b.WriteString("        out     (c),a\n")
			} else {
				b.WriteString("        jr      ASMPC+2\n")
			}
			b.WriteString("        exx\n" + sum2(set, 2*j+1))
		}
		b.WriteString(even + "        jp      loop_out\n")
	}
	check(os.WriteFile(filepath.Join(out, "loop.asm"), []byte(b.String()), 0o644))
	_ = pal.Six2
}
