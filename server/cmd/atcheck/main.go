// atcheck holds the Atari client's picture to the reference, pixel for
// pixel: it writes a script for tools/atarisim/asim that stands the car at
// places round the circuits and takes the screen at each, and then reads
// those screens against what internal/look says they should be.
//
//	atcheck -map build/atari-test/f1.map -script build/check/script.txt
//	atcheck -shots build/check
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strconv"

	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "atcheck:", err)
		os.Exit(1)
	}
}

// place is a place the car is stood: a circuit, a slice and its fraction's
// top byte, and across the road; and the other cars about it.
type place struct {
	track, slice, frac, lat int
	cars                    []look.Car
}

// places: the line, a straight, each sharp bend from before it to its
// middle, the edges of the road and beyond, and every circuit's rises.
func places(all []*track.Track) []place {
	var out []place
	for n, t := range all {
		out = append(out, place{track: n}, place{track: n, slice: t.Slices - 2, frac: 128, lat: 22}, place{track: n, slice: 1, frac: 200, lat: -40})
		for s := 0; s < t.Slices; s++ {
			c, was := t.Curve(s), t.Curve(s-1)
			if c != was && (c >= 4 || c <= -4) && len(out) < 400 {
				out = append(out, place{track: n, slice: (s - 6 + t.Slices) % t.Slices, frac: 77}, place{track: n, slice: (s - 2 + t.Slices) % t.Slices, frac: 13, lat: 30},
					place{track: n, slice: s, frac: 250, lat: -64}, place{track: n, slice: (s + 2) % t.Slices, frac: 131, lat: 100})
			}
			if h, hw := t.Hill(s), t.Hill(s-1); h != hw && h != 0 && s%5 == 0 {
				out = append(out, place{track: n, slice: (s - 5 + t.Slices) % t.Slices, frac: 60, lat: -10}, place{track: n, slice: s})
			}
		}
		for _, lat := range []int{-127, -80, 64, 127} {
			out = append(out, place{track: n, slice: t.Slices / 3, frac: 99, lat: lat})
		}
	}
	// other cars: the player on the road at three places of each circuit,
	// and about it each of these: a car beside it, one just in front
	// (behind the player's own car's lines), a little further, a row of
	// them, two abreast, on the grass, far off, and more than there are
	// players for
	sets := [][][3]int{ // slices and 256ths in front of the player's car, across
		{{0, 40, 40}},
		{{0, 150, -5}},
		{{1, 0, 20}, {2, 128, -30}},
		{{0, 90, -45}, {1, 200, 10}, {4, 0, 0}, {9, 0, 30}},
		{{3, 0, -20}, {3, 60, 20}, {5, 0, 0}, {12, 100, -50}},
		{{0, 20, -60}, {0, 200, 60}, {1, 30, 0}},
		{{2, 0, 0}, {2, 0, 40}, {6, 0, -40}, {7, 0, 10}},
		{{0, 0, 90}, {2, 0, -100}},
		{{0, 60, 0}, {0, 130, 30}, {0, 230, -30}},
		{{1, 100, -50}, {1, 180, 50}, {3, 0, 0}},
	}
	for n, t := range all {
		for k, set := range sets {
			p := place{track: n, slice: (t.Slices/7*(k%3+1) + 3*k) % t.Slices, frac: 40 * k % 256, lat: []int{0, -25, 30}[k%3]}
			for j, c := range set {
				at := (p.slice*256 + p.frac + c[0]*256 + c[1]) % (t.Slices * 256)
				p.cars = append(p.cars, look.Car{Slice: at / 256, Frac: uint8(at), Lat: c[2], Livery: (n + 3*k + j + 1) % 8})
			}
			out = append(out, p)
		}
	}
	return out
}

// field is what the 176 lines under the words should be: 160 colour
// register values a line.
func field(t *track.Track, p place) []uint8 {
	st := &look.State{Track: t, Me: look.Car{Slice: p.slice, Frac: uint8(p.frac), Lat: p.lat}, Cars: p.cars}
	c := look.NewCanvas(look.AtW, look.AtLines)
	sc := look.Build(look.AtariView, st, look.AtLines-1, 0)
	sc.RowH = look.AtRowH
	lines := look.AtariField(c, sc)
	look.AtariSprites(c, sc)
	skyline := look.AtLines - look.AtRowH*len(lines)
	sky, class := look.AtariColours(look.ThemeOf(t.Theme))
	out := make([]uint8, look.AtW*(look.AtLines-look.AtTop))
	for y := look.AtTop; y < look.AtLines; y++ {
		for x := 0; x < look.AtW; x++ {
			cl := c.Pix[y*look.AtW+x]
			v := class[cl]
			if cl == look.CSky0 {
				v = sky[look.AtariSkyStep(y, skyline)]
			}
			out[(y-look.AtTop)*look.AtW+x] = v
		}
	}
	return out
}

func main() {
	mapFile := flag.String("map", "", "the client's map file, for the script")
	script := flag.String("script", "", "write asim's script here")
	shots := flag.String("shots", "", "the folder of asim's screens to check")
	dump := flag.Int("dump", -1, "with -shots: print this place's pixels that differ (x, line: got, should be)")
	k48 := flag.Bool("k48", false, "the 48K 400/800's build (look.Atari48K)")
	palTV := flag.Bool("pal", false, "with -shots: a PAL machine's screens (its hues are a step back: dsp.s's palhue)")
	flag.Parse()
	look.Atari48K = *k48
	all, err := tracks.All()
	check(err)
	list := places(all)
	if *script != "" {
		text, err := os.ReadFile(*mapFile)
		check(err)
		sym := func(name string) int {
			m := regexp.MustCompile(`(?m)\b` + name + `\s+([0-9A-F]{6})\s`).FindSubmatch(text)
			if m == nil {
				check(fmt.Errorf("no %s in %s", name, *mapFile))
			}
			v, _ := strconv.ParseInt(string(m[1]), 16, 32)
			return int(v)
		}
		cmd, tr, slice, frac, lat := sym("_test_cmd"), sym("_test_track"), sym("_car_slice"), sym("_car_frac"), sym("_car_lat")
		on, oseat, osl, osh, ofr, olat := sym("_o_n"), sym("_o_seat"), sym("_o_slice_lo"), sym("_o_slice_hi"), sym("_o_frac_hi"), sym("_o_lat")
		out := "wait 300\n"
		last := -1
		for n, p := range list {
			if p.track != last {
				out += fmt.Sprintf("poke %x %x\npoke %x 3\nwait 30\n", tr, p.track, cmd)
				last = p.track
			}
			out += fmt.Sprintf("poke %x 0\n", on) // (no cars while they are moved)
			for k, c := range p.cars {
				out += fmt.Sprintf("poke %x %x\npoke %x %x\npoke %x %x\npoke %x %x\npoke %x %x\n",
					oseat+k, c.Livery, osl+k, c.Slice&255, osh+k, c.Slice>>8, ofr+k, c.Frac, olat+k, c.Lat&255)
			}
			out += fmt.Sprintf("poke %x %x\npoke %x %x\npoke %x 0\npoke %x %x\npoke %x 0\npoke %x %x\npoke %x %x\nwait 14\nshot p%03d\n",
				slice, p.slice&255, slice+1, p.slice>>8, frac, frac+1, p.frac, lat, lat+1, p.lat&255, on, len(p.cars), n)
		}
		check(os.WriteFile(*script, []byte(out), 0o644))
		fmt.Printf("%d places\n", len(list))
		return
	}
	// asim's screen is 384 by 240, two to a colour clock: the picture's
	// first pixel is at (32, 40) of it
	const left, top = 32, 24 + look.AtTop
	bad := 0
	for n, p := range list {
		scr, err := os.ReadFile(filepath.Join(*shots, fmt.Sprintf("p%03d.scr", n)))
		check(err)
		want := field(all[p.track], p)
		if *palTV {
			for k, v := range want {
				if v >= 0x20 {
					want[k] = v - 0x10
				}
			}
		}
		diff, first := 0, ""
		for y := 0; y < look.AtLines-look.AtTop; y++ {
			for x := 0; x < look.AtW; x++ {
				got := scr[(top+y)*384+left+2*x] &^ 1
				if w := want[y*look.AtW+x] &^ 1; got != w {
					if diff == 0 {
						first = fmt.Sprintf(" (first at %d,%d: $%02X, should be $%02X)", x, y+look.AtTop, got, w)
					}
					if n == *dump {
						fmt.Printf("  %d,%d: $%02X, should be $%02X\n", x, y+look.AtTop, got, w)
					}
					diff++
				}
			}
		}
		if diff > 0 {
			bad++
			fmt.Printf("place %d (circuit %d slice %d+%d across %d, %d cars): %d pixels differ%s\n", n, p.track, p.slice, p.frac, p.lat, len(p.cars), diff, first)
		}
	}
	fmt.Printf("%d places, %d wrong\n", len(list), bad)
	if bad > 0 {
		os.Exit(1)
	}
}
