// a2check holds the Apple II's two clients (src/apple2) to the server's
// model of them (internal/look/apple2.go): the program's own code is run
// here, on a 6502 with an Apple's memory, and both of its pages are read
// back a byte at a time.
//
//	a2check [-double] -lbl FILE FILE@ADDR[@aux] ...
//
// FILEs are the program's pieces as the linker leaves them, and where in
// memory each goes.
package main

import (
	"bufio"
	"flag"
	"fmt"
	"image/png"
	"math/rand"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/m6502"
	"fujif1/internal/scenes"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "a2check:", err)
		os.Exit(1)
	}
}

// Apple is the machine: 64K and its auxiliary 64K, and the switches.
type Apple struct {
	m6502.CPU
	main, aux [65536]uint8
	rd, wr    bool // the auxiliary memory is read, written
	page      int  // the page that is shown
	drawing   bool
	lo, hi    uint16 // (and then only from here to there, and the page not shown, may be written)
	lo2, hi2  uint16
	keep      uint16 // where the race's own facts are
	err       error
}

func newApple() *Apple {
	a := &Apple{}
	for i := range a.main {
		a.main[i], a.aux[i] = 0xDB, 0xBD
	}
	for i := 0x80; i < 0x100; i++ {
		a.main[i] = 0 // (the start-up's: no sound, no clock)
	}
	a.S = 0xFF
	a.Read = func(at uint16) uint8 {
		if at >= 0xC000 && at < 0xD000 {
			a.touch(at)
			return 0
		}
		if a.rd && at >= 0x200 && at < 0xC000 {
			return a.aux[at]
		}
		return a.main[at]
	}
	a.Write = func(at uint16, v uint8) {
		if at >= 0xC000 && at < 0xD000 {
			a.touch(at)
			return
		}
		if at >= 0xD000 {
			a.fail("$%04X is written", at)
			return
		}
		if a.drawing && at >= 0x200 && !(at >= 0x400 && at < 0x800 && at&127 < 120 && !a.wr) {
			pg := -1
			if at >= 0x2000 && at < 0x6000 {
				pg = int(at-0x2000) >> 13
			}
			clock := a.PC >= 0x6000 && a.PC < 0xC000 // (a whole program's: it keeps its own count)
			if pg == a.page || pg < 0 && !clock && (a.wr || (at < a.lo || at >= a.hi) && (at < a.lo2 || at >= a.hi2)) {
				a.fail("$%04X is written (page %d is shown)", at, a.page)
			}
			if pg >= 0 && at&127 >= 120 {
				a.fail("$%04X, in a page's hole, is written", at)
			}
		}
		if at >= a.keep && at < a.keep+0x420 && !a.wr {
			a.fail("$%04X, the circuit's or the race's, is written", at)
		}
		if a.wr && at >= 0x200 {
			a.aux[at] = v
			return
		}
		a.main[at] = v
	}
	return a
}

func (a *Apple) fail(f string, v ...any) {
	if a.err == nil {
		a.err = fmt.Errorf("at $%04X: "+f, append([]any{a.PC}, v...)...)
	}
}

func (a *Apple) touch(at uint16) {
	switch at {
	case 0xC002:
		a.rd = false
	case 0xC003:
		a.rd = true
	case 0xC004:
		a.wr = false
	case 0xC005:
		a.wr = true
	case 0xC054:
		a.page = 0
	case 0xC055:
		a.page = 1
	}
}

var labels = map[string]uint16{}

func at(name string) uint16 {
	v, ok := labels[name]
	if !ok {
		check(fmt.Errorf("there is no %s", name))
	}
	return v
}

var prof map[uint16]uint64 // by instruction

func (a *Apple) profile(file string, n int) {
	type lab struct {
		name string
		at   uint16
	}
	var ls []lab
	for name, v := range labels {
		if v >= 0x200 && !strings.HasPrefix(name, "__") {
			ls = append(ls, lab{name, v})
		}
	}
	sort.Slice(ls, func(i, j int) bool { return ls[i].at < ls[j].at })
	by := map[string]uint64{}
	for pc, cy := range prof {
		i := sort.Search(len(ls), func(i int) bool { return ls[i].at > pc }) - 1
		by[ls[max(i, 0)].name] += cy
	}
	var names []string
	for name := range by {
		names = append(names, name)
	}
	sort.Slice(names, func(i, j int) bool { return by[names[i]] > by[names[j]] })
	out := ""
	for _, name := range names {
		out += fmt.Sprintf("%7d %s\n", by[name]/uint64(n), name)
	}
	check(os.WriteFile(file, []byte(out), 0o644))
}

func (a *Apple) call(name string, most uint64) uint64 {
	a.keep = at("_road_slices")
	was := a.Cycles
	err := a.Call(at(name), most)
	if a.err != nil {
		err = a.err
	}
	if err == nil && (a.rd || a.wr) {
		err = fmt.Errorf("the auxiliary memory is left switched in")
	}
	if err != nil {
		fmt.Printf("%s: % X; %v\n", name, a.main[at("_eng_made"):at("obj_n")+1], a.main[at("_road_slices"):at("_road_slices")+2])
		fmt.Printf("zero page % X\n", a.main[:0x90])
		check(fmt.Errorf("%s: %v", name, err))
	}
	return a.Cycles - was
}

func (a *Apple) set(name string, v ...int) {
	for i, x := range v {
		a.main[int(at(name))+i] = uint8(x)
	}
}

const trackAt = 0xB800

// circuit puts a circuit where the client keeps it.
func (a *Apple) circuit(t *track.Track) {
	for s := 0; s < t.Slices; s++ {
		a.main[trackAt+s] = uint8(t.Curve(s) + 7)
	}
	a.set("_road_slices", t.Slices, t.Slices>>8)
	a.set("_thing_n", len(t.Things))
	for n, th := range t.Things {
		code := int(th.Kind)
		if th.Side < 0 {
			code |= 0x10
		} else if th.Side > 0 {
			code |= 0x20
		}
		if th.Flip {
			code |= 0x40
		}
		for i, v := range []int{th.Slice, th.Slice >> 8, code, 0} {
			a.main[int(at("_things"))+4*n+i] = uint8(v)
		}
	}
	a.call("_eng_reset", 1e6)
}

func (a *Apple) stand(p scenes.Place) {
	a.set("_car_slice", p.Slice, p.Slice>>8)
	a.set("_car_frac", 0, p.Frac)
	a.set("_car_lat", 0, p.Lat)
	if len(p.Cars) > look.A2Cars { // (as the server sends them: the client has room for no more)
		p.Cars = p.Cars[:look.A2Cars]
	}
	a.set("_o_n", len(p.Cars))
	for k, c := range p.Cars {
		for name, v := range map[string]int{"_o_seat": c.Livery, "_o_slice_lo": c.Slice, "_o_slice_hi": c.Slice >> 8, "_o_frac_hi": int(c.Frac), "_o_lat": c.Lat} {
			a.main[int(at(name))+k] = uint8(v)
		}
	}
}

func lineAt(y int) int { return y&7<<10 + y>>3&7<<7 + y>>6*40 }

func (a *Apple) shown() *look.A2Page {
	p := new(look.A2Page)
	for y := range p.Main {
		l := 0x2000*(1+a.page) + lineAt(y)
		copy(p.Main[y][:], a.main[l:l+look.A2Cols])
		copy(p.Aux[y][:], a.aux[l:l+look.A2Cols])
	}
	return p
}

func main() {
	double := flag.Bool("double", false, "double hi-res")
	lbl := flag.String("lbl", "", "the linker's labels")
	view := flag.String("view", "", "pictures of the first that differ, here")
	only := flag.Int("only", -1, "this place alone")
	drive := flag.Int("drive", 300, "pictures of a drive round each circuit")
	profTo := flag.String("prof", "", "what the drive spends where, here")
	ticksTo := flag.String("ticks", "", "a drive picture's looks at the clock, and its cycles, here (low.s: clk_worked)")
	flag.Parse()
	f, err := os.Open(*lbl)
	check(err)
	for sc := bufio.NewScanner(f); sc.Scan(); {
		w := strings.Fields(sc.Text())
		v, err := strconv.ParseUint(w[1], 16, 32)
		check(err)
		labels[strings.TrimPrefix(w[2], ".")] = uint16(v)
	}
	a := newApple()
	for _, arg := range flag.Args() {
		w := strings.Split(arg, "@")
		b, err := os.ReadFile(w[0])
		check(err)
		v, err := strconv.ParseUint(w[1], 0, 16)
		check(err)
		if len(w) > 2 {
			copy(a.aux[v:], b)
		} else {
			copy(a.main[v:], b)
		}
	}
	a.lo, a.hi = at("__ENGBSS_RUN__"), at("__ENGBSS_RUN__")+at("__ENGBSS_SIZE__")
	all, err := tracks.All()
	check(err)
	rnd := rand.New(rand.NewSource(1))
	set := look.A2SetOf("day", *double)
	var cells [80]int
	pose, tyres := 0, 0
	bad, n := 0, 0
	compare := func(what string, p scenes.Place) {
		n++
		st := &look.State{Track: all[p.Track], Me: look.Car{Slice: p.Slice, Frac: uint8(p.Frac), Lat: p.Lat, Steer: pose}, Cars: p.Cars, Speed: 1, Tick: 2 * tyres}
		if len(st.Cars) > look.A2Cars {
			st.Cars = st.Cars[:look.A2Cars]
		}
		exp := look.A2Picture(look.Build(look.A2View, st, look.A2H-1, 0), *double)
		for i, g := range cells {
			for j := 0; j < 8; j++ {
				exp.Main[i/40*8+j][i%40], exp.Aux[i/40*8+j][i%40] = set.A2Glyph(g, j, i%40)
			}
		}
		got := a.shown()
		wrong, first := 0, ""
		for y := range exp.Main {
			for c := range exp.Main[y] {
				if got.Main[y][c] != exp.Main[y][c] || *double && got.Aux[y][c] != exp.Aux[y][c] {
					if wrong++; wrong == 1 {
						first = fmt.Sprintf("line %d (row %d) column %d: %02X %02X, not %02X %02X", y, look.A2H-1-y, c, got.Main[y][c], got.Aux[y][c], exp.Main[y][c], exp.Aux[y][c])
					}
				}
			}
		}
		if wrong == 0 {
			return
		}
		if bad++; bad > 20 {
			return
		}
		fmt.Printf("%s, page %d (circuit %d slice %d+%d across %d, %d cars): %d wrong; %s\n", what, a.page, p.Track, p.Slice, p.Frac, p.Lat, len(p.Cars), wrong, first)
		if *view != "" {
			for name, pg := range map[string]*look.A2Page{"got": got, "want": exp} {
				f, err := os.Create(filepath.Join(*view, fmt.Sprintf("d%02d-%s.png", bad, name)))
				check(err)
				check(png.Encode(f, pg.Image(*double)))
				f.Close()
			}
		}
	}
	last := -1
	var most, sum, thinks, think uint64
	frame := func() uint64 {
		tyres ^= 1
		if rnd.Intn(8) == 0 {
			pose = rnd.Intn(3) - 1
		}
		a.set("_eng_pose", 2*pose+2)
		a.set("_eng_turn", tyres)
		t := a.call("_eng_think", 2e6)
		think = max(think, t)
		thinks += t
		a.drawing = true
		d := a.call("_eng_draw", 4e6)
		a.drawing = false
		return t + d
	}
	circuit := func(n int) {
		if n == last {
			return
		}
		last = n
		a.circuit(all[n])
		a.set("_eng_theme", map[string]int{"day": 0, "desert": 1, "dusk": 2}[look.ThemeOf(all[n].Theme).Name])
		a.set("_eng_seat", 0)
		a.set("_eng_pose", 2)
		a.set("_eng_turn", 0)
		fmt.Printf("circuit %d: entered in %d cycles\n", n, a.call("_eng_enter", 2e7))
	}
	for i, p := range scenes.All(all, int(look.A2View.Z[0])) {
		if *only >= 0 && i != *only {
			continue
		}
		circuit(p.Track)
		for k := range cells {
			if rnd.Intn(4) == 0 {
				cells[k] = rnd.Intn(look.A2Glyphs)
			}
		}
		a.set("_hudrow", cells[:]...)
		a.set("_hud_new", 3, 3)
		a.stand(p)
		for pg := 0; pg < 2; pg++ {
			frame()
			compare(fmt.Sprintf("place %d", i), p)
		}
	}
	fmt.Printf("%d pictures of places, %d wrong\n", n, bad)
	// a drive: what a race costs, every picture of it looked at
	if *only < 0 {
		if *profTo != "" {
			prof = map[uint16]uint64{}
			a.Trace = func(pc uint16, cy uint64) { prof[pc] += cy }
		}
		var looks int
		counting := false
		var tf *os.File
		if *ticksTo != "" {
			tf, err = os.Create(*ticksTo)
			check(err)
			var since uint64
			var from uint16
			gaps := map[[2]uint16]uint64{}
			a.Trace = func(pc uint16, cy uint64) {
				since += cy
				look := a.main[pc] == 0xAD && a.main[pc+1] == 0x19 && a.main[pc+2] == 0xC0
				if look {
					looks++
				}
				if look || pc == at("_clock") { // (a blank is some 4500 cycles: none goes unseen under that)
					if since > 3500 && counting {
						gaps[[2]uint16{from, pc}] = max(gaps[[2]uint16{from, pc}], since)
					}
					since, from = 0, pc
				}
			}
			defer func() {
				for g, n := range gaps {
					fmt.Printf("from $%04X to $%04X the clock is not looked at for %d cycles\n", g[0], g[1], n)
				}
			}()
		}
		for c, t := range all {
			circuit(c)
			for _, others := range []int{0, 4} {
				was, n0 := bad, n
				sum, most, thinks, think = 0, 0, 0, 0
				at, lat := 0, 0.0
				for f := 0; f < *drive; f++ {
					at = (at + 110 + f%50) % (t.Slices * 256) // (a top speed's step at some fourteen pictures a second)
					lat += float64(rnd.Intn(9)-4) - lat/40
					p := scenes.Place{Track: c, Slice: at / 256, Frac: at & 255, Lat: int(lat)}
					for k := 0; k < others; k++ {
						o := (at + 200 + k*330 + f*(k-1)) % (t.Slices * 256)
						p.Cars = append(p.Cars, look.Car{Slice: o / 256, Frac: uint8(o), Lat: 30 - 25*k, Livery: k + 1})
					}
					a.stand(p)
					looks, counting = 0, f > 2 // (not the whole of a page the first time)
					cy := frame()
					counting = false
					sum += cy
					if tf != nil {
						fmt.Fprintln(tf, looks, cy)
					}
					most = max(most, cy)
					compare(fmt.Sprintf("drive %d", f), p)
				}
				fmt.Printf("circuit %d, %d others: %d cycles a picture (%.1f a second), at most %d; of them reckoning %d; %d of %d wrong\n", c, others, sum/uint64(*drive), 1020484/(float64(sum)/float64(*drive)), most, thinks/uint64(*drive), bad-was, n-n0)
			}
		}
	}
	if *profTo != "" {
		a.profile(*profTo, 6**drive)
	}
	if bad > 0 {
		defer os.Exit(1)
	}
}
