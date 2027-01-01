// a78check holds the 7800 client's picture to the reference, pixel for
// pixel: it writes a scenario for tools/a78sim/a78sim.py that stands the
// car at places round the circuits and takes the screen at each, and then
// reads those screens against what internal/look says they should be.
//
//	a78check -script build/check/places.txt
//	a78check -shots build/check
package main

import (
	"flag"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"

	"fujif1/internal/look"
	"fujif1/internal/pal"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "a78check:", err)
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
	}
	for n, t := range all {
		for k, set := range sets {
			p := place{track: n, slice: (t.Slices/7*(k%3+1) + 3*k) % t.Slices, frac: 40 * k % 256, lat: []int{0, -25, 30}[k%3]}
			if k >= 10 {
				p.slice, p.frac = t.Slices-5+k-10, 0 // (the grid)
			}
			for j, c := range set {
				at := (p.slice*256 + p.frac + c[0]*256 + c[1]) % (t.Slices * 256)
				p.cars = append(p.cars, look.Car{Slice: at / 256, Frac: uint8(at), Lat: c[2], Livery: (n + 3*k + j) % 7 + 1})
			}
			out = append(out, p)
		}
	}
	return out
}

// field is what the 176 lines under the words should be: 160 colours a
// line, as MARIA's registers have them.
func field(t *track.Track, p place) []uint8 {
	st := &look.State{Track: t, Me: look.Car{Slice: p.slice, Frac: uint8(p.frac), Lat: p.lat}, Cars: p.cars}
	c := look.NewCanvas(look.A7W, look.A7Lines)
	sc := look.Build(look.A78View, st, look.A7Lines-1, 0)
	top := look.A78Field(c, sc)
	sky, class := look.A78Colours(look.ThemeOf(t.Theme))
	out := make([]uint8, look.A7W*(look.A7Lines-look.A7Top))
	for y := look.A7Top; y < look.A7Lines; y++ {
		for x := 0; x < look.A7W; x++ {
			cl := c.Pix[y*look.A7W+x]
			v := class[cl]
			if cl == look.CSky0 {
				v = sky[look.A78SkyStep(y, top)]
			}
			out[(y-look.A7Top)*look.A7W+x] = v
		}
	}
	return out
}

func main() {
	script := flag.String("script", "", "write a78sim's scenario here")
	shots := flag.String("shots", "", "the folder of a78sim's screens to check")
	dump := flag.Int("dump", -1, "with -shots: print this place's pixels that differ (x, line: got, should be)")
	left := flag.Int("left", 0, "the picture's first pixel in a screen: across,")
	top := flag.Int("top", 16, "and its first line (the words')")
	only := flag.Int("only", -1, "the script for this place alone")
	flag.Parse()
	all, err := tracks.All()
	check(err)
	list := places(all)
	if *script != "" {
		out := "wait 700\n"
		last := -1
		for n, p := range list {
			if *only >= 0 && n != *only {
				continue
			}
			if p.track != last {
				out += fmt.Sprintf("poke test_track %d\npoke test_cmd 3\nwait 40\n", p.track)
				last = p.track
			}
			out += "poke o_n 0\n" // (no cars while they are moved)
			for k, c := range p.cars {
				out += fmt.Sprintf("poke o_seat+%d %d\npoke o_slice_lo+%d %d\npoke o_slice_hi+%d %d\npoke o_frac_hi+%d %d\npoke o_lat+%d %d\n",
					k, c.Livery, k, c.Slice&255, k, c.Slice>>8, k, c.Frac, k, c.Lat&255)
			}
			out += fmt.Sprintf("poke car_slice %d\npoke car_slice+1 %d\npoke car_frac 0\npoke car_frac+1 %d\npoke car_lat 0\npoke car_lat+1 %d\npoke o_n %d\nwait 14\nsnap p%03d\n",
				p.slice&255, p.slice>>8, p.frac, p.lat&255, len(p.cars), n)
		}
		out += "guard\n"
		check(os.WriteFile(*script, []byte(out), 0o644))
		fmt.Printf("%d places\n", len(list))
		return
	}
	// a screen is 320 across, two to a pixel of the picture
	bad := 0
	for n, p := range list {
		if *only >= 0 && n != *only {
			continue
		}
		f, err := os.Open(filepath.Join(*shots, fmt.Sprintf("p%03d.png", n)))
		check(err)
		img, err := png.Decode(f)
		check(err)
		f.Close()
		want := field(all[p.track], p)
		diff, first := 0, ""
		for y := 0; y < look.A7Lines-look.A7Top; y++ {
			for x := 0; x < look.A7W; x++ {
				r, g, b, _ := img.At(*left+2*x, *top+look.A7Top+y).RGBA()
				got := r>>8<<16 | g>>8<<8 | b>>8
				w := pal.MariaNTSC[want[y*look.A7W+x]]
				if got != w {
					if diff == 0 {
						first = fmt.Sprintf(" (first at %d,%d: %06X, should be %06X)", x, y+look.A7Top, got, w)
					}
					if n == *dump {
						if diff < 60 {
							fmt.Printf("  %d,%d: %06X, should be %06X ($%02X)\n", x, y+look.A7Top, got, w, want[y*look.A7W+x])
						}
					}
					diff++
				}
			}
		}
		if n == *dump { // (and the picture as it should be, beside the one that was)
			out := image.NewRGBA(image.Rect(0, 0, 2*look.A7W, look.A7Lines-look.A7Top))
			for k, v := range want {
				x, y := k%look.A7W, k/look.A7W
				c := pal.MariaNTSC[v]
				out.SetRGBA(x, y, color.RGBA{uint8(c >> 16), uint8(c >> 8), uint8(c), 255})
				r, g, b, _ := img.At(*left+2*x, *top+look.A7Top+y).RGBA()
				out.SetRGBA(look.A7W+x, y, color.RGBA{uint8(r >> 8), uint8(g >> 8), uint8(b >> 8), 255})
			}
			of, err := os.Create(filepath.Join(*shots, fmt.Sprintf("want%03d.png", n)))
			check(err)
			check(png.Encode(of, out))
			of.Close()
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
