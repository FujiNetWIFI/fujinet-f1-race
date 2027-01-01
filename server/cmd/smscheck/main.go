// smscheck holds the Master System client's picture to the server's model
// (internal/look/sms.go), pixel for pixel.
//
//	smscheck -script FILE [-model DIR]
//	                             write tools/smssim/smsrun's scenario: the test
//	                             build's car stood at each of the places, and a
//	                             screen taken of each (pNNN.raw: 192 lines of
//	                             256 of the chip's colours)
//	smscheck -shots DIR          check those screens: the lines under the words
//	         [-only N] [-dump N]
//	smscheck -scene S,F,L -raw FILE [-cars SEAT:S:F:L,...] [-sprites=false]
//	                             one place of the first circuit, one screen
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "smscheck:", err)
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
// middle, the edges of the road and beyond; then other cars about the
// player's: beside it, just in front, a row of them, two abreast, on the
// grass, far off, and all seven.
func places(all []*track.Track) []place {
	var out []place
	for n, t := range all {
		out = append(out, place{track: n}, place{track: n, slice: t.Slices - 2, frac: 128, lat: 22}, place{track: n, slice: 1, frac: 200, lat: -40},
			place{track: n, slice: t.Slices - 1, frac: 250, lat: 5}, place{track: n, slice: t.Slices - 4, frac: 30, lat: -15})
		for s := 0; s < t.Slices; s++ {
			c, was := t.Curve(s), t.Curve(s-1)
			if c != was && (c >= 4 || c <= -4) && len(out) < 400 {
				out = append(out, place{track: n, slice: (s - 6 + t.Slices) % t.Slices, frac: 77}, place{track: n, slice: (s - 2 + t.Slices) % t.Slices, frac: 13, lat: 30},
					place{track: n, slice: s, frac: 250, lat: -64}, place{track: n, slice: (s + 2) % t.Slices, frac: 131, lat: 100})
			}
		}
		for _, lat := range []int{-127, -80, 64, 127} {
			out = append(out, place{track: n, slice: t.Slices / 3, frac: 99, lat: lat})
		}
		for k, th := range t.Things { // before a few of the things beside the road
			if k%5 == 0 && len(out) < 400 {
				out = append(out, place{track: n, slice: (th.Slice - 3 + t.Slices) % t.Slices, frac: 50 * k % 256, lat: []int{0, 50, -50}[k/5%3]})
			}
		}
	}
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
		{{1, 0, -30}, {1, 0, 30}, {2, 0, -30}, {2, 0, 30}, {3, 0, -30}, {3, 0, 30}, {4, 0, -30}},
		{{0, 100, -30}, {0, 200, 30}, {1, 60, -30}, {1, 160, 30}, {2, 0, -30}, {2, 100, 30}, {2, 200, -30}},
		// level with it and the next metre or two in front, where two cars'
		// sprites share bands; some partly off the screen
		{{0, 0, 30}, {0, 12, -35}},
		{{0, 22, 50}, {0, 30, -50}},
		{{0, 34, 0}, {1, 20, 25}},
		{{0, 44, -20}, {0, 52, 45}},
		{{0, 5, 110}, {0, 16, -110}, {1, 0, 0}},
		{{0, 26, 75}, {0, 38, -80}, {0, 70, 0}},
	}
	for n, t := range all {
		for k, set := range sets {
			p := place{track: n, slice: (t.Slices/7*(k%3+1) + 3*k) % t.Slices, frac: 40 * k % 256, lat: []int{0, -25, 30}[k%3]}
			if k == 10 || k == 11 {
				p.slice, p.frac = t.Slices-5+k-10, 0 // (the grid)
			}
			for j, c := range set {
				at := (p.slice*256 + p.frac + c[0]*256 + c[1]) % (t.Slices * 256)
				p.cars = append(p.cars, look.Car{Slice: at / 256, Frac: uint8(at), Lat: c[2], Livery: (n+3*k+j)%7 + 1})
			}
			out = append(out, p)
		}
	}
	return out
}

// want is the model's screen in the chip's colours.
func want(st *look.State, sprites bool) []uint8 {
	c := look.NewCanvas(look.SmsW, look.SmsH)
	sc := look.Build(look.SmsView, st, look.SmsH-1, 0)
	if sprites {
		look.SmsField(c, sc)
	} else {
		look.SmsBack(c, sc)
	}
	class := look.SmsColours(look.ThemeOf(st.Track.Theme))
	out := make([]uint8, look.SmsW*look.SmsH)
	for i, cl := range c.Pix {
		out[i] = class[cl]
	}
	return out
}

// differ counts the pixels of a screen that are not the model's, from a
// line down, and prints the first of them if asked.
func differ(got, model []uint8, from int, dump bool) (wrong int, first string) {
	for y := from; y < look.SmsH; y++ {
		for x := 0; x < look.SmsW; x++ {
			if g, w := got[y*look.SmsW+x], model[y*look.SmsW+x]; g != w {
				if wrong == 0 {
					first = fmt.Sprintf(" (first at %d, line %d: %02X, should be %02X)", x, y, g, w)
				}
				if wrong++; dump && wrong <= 60 {
					fmt.Printf("  %d, line %d: %02X, should be %02X\n", x, y, g, w)
				}
			}
		}
	}
	return
}

func main() {
	script := flag.String("script", "", "write smsrun's scenario here")
	model := flag.String("model", "", "with -script: write the model's own screens here too (mNNN.raw: the chip's colours), for another emulator's pictures (tools/smssim/mamecheck.py)")
	shots := flag.String("shots", "", "the folder of smsrun's screens to check")
	only := flag.Int("only", -1, "this place alone")
	dumpN := flag.Int("dump", -1, "with -shots: print this place's pixels that differ")
	scene := flag.String("scene", "", "one place: the car at slice,fraction,across of the first circuit")
	raw := flag.String("raw", "", "...and the screen smsrun wrote of it")
	from := flag.Int("from", 16, "the first line looked at (the words are over it)")
	sprites := flag.Bool("sprites", true, "the sprites are there")
	cars := flag.String("cars", "", "with -scene: the other cars, the nearest first: seat:slice:fraction:across, with commas between")
	flag.Parse()
	all, err := tracks.All()
	check(err)
	if *scene != "" {
		var slice, frac, lat int
		if _, err := fmt.Sscanf(*scene, "%d,%d,%d", &slice, &frac, &lat); err != nil {
			check(fmt.Errorf("-scene %q: %v", *scene, err))
		}
		st := &look.State{Track: all[0], Me: look.Car{Slice: slice, Frac: uint8(frac), Lat: lat}}
		if *cars != "" {
			for _, one := range strings.Split(*cars, ",") {
				var c look.Car
				var f int
				if _, err := fmt.Sscanf(one, "%d:%d:%d:%d", &c.Livery, &c.Slice, &f, &c.Lat); err != nil {
					check(fmt.Errorf("-cars %q: %v", one, err))
				}
				c.Frac = uint8(f)
				st.Cars = append(st.Cars, c)
			}
		}
		got, err := os.ReadFile(*raw)
		check(err)
		if len(got) != look.SmsW*look.SmsH {
			check(fmt.Errorf("%s: %d bytes, not a screen's %d", *raw, len(got), look.SmsW*look.SmsH))
		}
		wrong, first := differ(got, want(st, *sprites), *from, *dumpN >= 0)
		fmt.Printf("%d pixels wrong%s\n", wrong, first)
		if wrong != 0 {
			os.Exit(1)
		}
		return
	}
	list := places(all)
	for n := range list { // (the client shows the nearest four)
		if len(list[n].cars) > look.SmsCars {
			list[n].cars = list[n].cars[:look.SmsCars]
		}
	}
	if *script != "" {
		out := "wait 60\n"
		last := -1
		for n, p := range list {
			if *only >= 0 && n != *only {
				continue
			}
			if p.track != last {
				out += fmt.Sprintf("poke _test_track %d\npoke _test_cmd 3\nwait 40\n", p.track)
				last = p.track
			}
			out += "poke _o_n 0\n" // (no cars while they are moved)
			for k, c := range p.cars {
				out += fmt.Sprintf("poke _o_seat+%d %d\npoke _o_slice_lo+%d %d\npoke _o_slice_hi+%d %d\npoke _o_frac_hi+%d %d\npoke _o_lat+%d %d\n",
					k, c.Livery, k, c.Slice&255, k, c.Slice>>8, k, c.Frac, k, c.Lat&255)
			}
			out += fmt.Sprintf("poke _car_slice %d %d\npoke _car_frac 0 %d\npoke _car_lat 0 %d\npoke _o_n %d\nwait %d\nraw p%03d.raw\n",
				p.slice&255, p.slice>>8, p.frac, p.lat&255, len(p.cars), 24+30*min(1, len(p.cars)), n)
			if *model != "" {
				st := &look.State{Track: all[p.track], Me: look.Car{Slice: p.slice, Frac: uint8(p.frac), Lat: p.lat}, Cars: p.cars}
				check(os.WriteFile(filepath.Join(*model, fmt.Sprintf("m%03d.raw", n)), want(st, true), 0o644))
			}
		}
		check(os.WriteFile(*script, []byte(out), 0o644))
		fmt.Printf("%d places\n", len(list))
		return
	}
	bad := 0
	for n, p := range list {
		if *only >= 0 && n != *only {
			continue
		}
		got, err := os.ReadFile(filepath.Join(*shots, fmt.Sprintf("p%03d.raw", n)))
		check(err)
		st := &look.State{Track: all[p.track], Me: look.Car{Slice: p.slice, Frac: uint8(p.frac), Lat: p.lat}, Cars: p.cars}
		if diff, first := differ(got, want(st, *sprites), *from, n == *dumpN); diff > 0 {
			bad++
			fmt.Printf("place %d (circuit %d slice %d+%d across %d, %d cars): %d pixels differ%s\n", n, p.track, p.slice, p.frac, p.lat, len(p.cars), diff, first)
		}
	}
	fmt.Printf("%d places, %d wrong\n", len(list), bad)
	if bad != 0 {
		os.Exit(1)
	}
}
