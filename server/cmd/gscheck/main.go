// gscheck holds the Apple IIgs client's picture to the server's model
// (internal/look/iigs.go), pixel for pixel.
//
//	gscheck -rows DIR   screens of the road alone with the rows' words they
//	                    were drawn from: shrN.bin ($E1/2000, 32000 bytes)
//	                    and dpN.bin ($00/2100, 1024 bytes)
//	gscheck -script FILE [-part I/N]
//	                    write tools/gssim/test.sh's script: the test build's
//	                    car stood at each of the places, one after another on
//	                    the same screen (so what each leaves behind is looked
//	                    at too), and a dump of each (pNNN.bin: $E1/2000-9FFF)
//	gscheck -shots DIR [-part I/N] [-only N]
//	                    check those: every line under the words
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
	"fujif1/internal/road"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "gscheck:", err)
		os.Exit(1)
	}
}

// filled is a line of the screen as the chip shows it in fill mode.
func filled(line []byte) (out [look.GsW]uint8) {
	last := uint8(0)
	for x := range out {
		c := line[x/2] >> (4 * (1 - x&1)) & 15
		if c != 0 {
			last = c
		}
		out[x] = last
	}
	return
}

// want is row k of the road with its middle at mid.
func want(k, mid int) (out [look.GsW]uint8) {
	l, d, r := look.GsChanges(k)
	ink, at := uint8(look.GsGround), 0
	for _, g := range [][]look.GsChange{l, d, r} {
		for _, c := range g {
			for ; at < min(mid+c.At, look.GsW); at++ {
				out[at] = ink
			}
			ink = c.Ink
		}
	}
	for ; at < look.GsW; at++ {
		out[at] = ink
	}
	return
}

func rows(dir string) {
	shots, bad := 0, 0
	for n := 0; ; n++ {
		shr, err := os.ReadFile(filepath.Join(dir, fmt.Sprintf("shr%d.bin", n)))
		if err != nil {
			break
		}
		dp, err := os.ReadFile(filepath.Join(dir, fmt.Sprintf("dp%d.bin", n)))
		check(err)
		shots++
		for k := 0; k < look.GsN; k++ {
			i := look.GsN - 1 - k
			at := i/31*256 + i%31*8
			w := int(dp[at+2]) | int(dp[at+3])<<8
			v := w & 0x7FFF
			odd := 0
			if v >= 2048 {
				v, odd = v-2048, 1
			}
			mid := (v-256-6*k)*2 + odd
			y := look.GsH - 1 - k
			got, exp := filled(shr[y*160:y*160+160]), want(k, mid)
			if got != exp {
				if bad++; bad <= 24 {
					x := 0
					for got[x] == exp[x] {
						x++
					}
					l, d, r := look.GsChanges(k)
					fmt.Printf("shot %d row %d mid %d (word %04X): at %d is %d, not %d; %v %v %v\n", n, k, mid, w, x, got[x], exp[x], l, d, r)
				}
			}
		}
	}
	fmt.Printf("%d screens of %d rows: %d rows wrong\n", shots, look.GsN, bad)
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
const nearest = -1 // (a set's car: on the picture's nearest row)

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
		// wheels on the nearest row of all: nothing of the road is left after it
		{{nearest, 0, 35}},
		{{nearest, 0, -35}, {2, 0, 20}},
		// bunches: some hide others
		{{9, 0, -27}, {9, 0, 8}, {9, 0, -25}, {9, 0, 10}, {9, 0, -25}, {9, 0, 8}, {9, 0, -27}},
		{{3, 0, -27}, {3, 9, -24}, {3, 200, -25}, {3, 60, 10}, {2, 240, 12}, {2, 200, 8}, {3, 20, 40}},
		{{20, 0, 0}, {20, 128, 4}, {21, 0, 8}, {21, 128, 12}, {22, 0, 0}, {40, 0, 0}, {41, 0, 3}},
	}
	for n, t := range all {
		for k, set := range sets {
			p := place{track: n, slice: (t.Slices/7*(k%3+1) + 3*k) % t.Slices, frac: 40 * k % 256, lat: []int{0, -25, 30}[k%3]}
			if k == 10 || k == 11 {
				p.slice, p.frac = t.Slices-5+k-10, 0 // (the grid)
			}
			for j, c := range set {
				at := (p.slice*256 + p.frac + c[0]*256 + c[1]) % (t.Slices * 256)
				if c[0] == nearest {
					eye := road.Back(t, p.slice, uint8(p.frac), p.lat)
					at = (eye.Slice*256 + int(eye.Frac) + int(look.GsView.Z[0])) % (t.Slices * 256)
				}
				p.cars = append(p.cars, look.Car{Slice: at / 256, Frac: uint8(at), Lat: c[2], Livery: (n+3*k+j)%7 + 1})
			}
			out = append(out, p)
		}
	}
	return out
}

var view string

const words = 19 // the lines the words have

func picture(all []*track.Track, p place) *look.GsScreen {
	st := &look.State{Track: all[p.track], Me: look.Car{Slice: p.slice, Frac: uint8(p.frac), Lat: p.lat}, Cars: p.cars}
	return look.GsPicture(look.Build(look.GsView, st, look.GsH-1, 0))
}

func script(file string, list []place, mine func(int) bool) {
	out, last, n := "wait 200\n", -1, 0
	poke := func(name string, v int) { out += fmt.Sprintf("poke @%s %d\n", name, v&255) }
	for i, p := range list {
		if !mine(i) {
			continue
		}
		n++
		if p.track != last {
			poke("test_track", p.track)
			poke("test_cmd", 3)
			out += "wait 40\n"
			last = p.track
		}
		poke("o_n", 0)
		for k, c := range p.cars {
			at := fmt.Sprintf("+%d", k)
			poke("o_seat"+at, c.Livery)
			poke("o_slice_lo"+at, c.Slice)
			poke("o_slice_hi"+at, c.Slice>>8)
			poke("o_frac_hi"+at, int(c.Frac))
			poke("o_lat"+at, c.Lat)
		}
		poke("car_slice", p.slice)
		poke("car_slice+1", p.slice>>8)
		poke("car_frac+1", p.frac)
		poke("car_lat+1", p.lat)
		poke("o_n", len(p.cars))
		out += fmt.Sprintf("wait 9\npoke @rig_stop 1\nwait 3\ndump p%03d.bin 0xE12000 32768\npoke @rig_stop 0\n", i)
	}
	check(os.WriteFile(file, []byte(out), 0o644))
	fmt.Printf("%d places\n", n)
}

func shots(dir string, all []*track.Track, list []place, mine func(int) bool) {
	bad, n, specks := 0, 0, 0
	for i, p := range list {
		if !mine(i) {
			continue
		}
		n++
		got, err := os.ReadFile(filepath.Join(dir, fmt.Sprintf("p%03d.bin", i)))
		check(err)
		exp := picture(all, p)
		wrong, first := 0, ""
		for y := words; y < look.GsH; y++ {
			scb := got[0x7D00+y]
			if scb&15 != exp.Pal[y] || scb&0xF0 != 0x20 {
				if wrong++; wrong == 1 {
					first = fmt.Sprintf("line %d: palette %02X, not %d", y, scb, exp.Pal[y])
				}
			}
			line := filled(got[y*160 : y*160+160])
			for x := range line {
				if line[x] != exp.Pix[y][x] {
					if wrong++; wrong == 1 {
						first = fmt.Sprintf("line %d at %d: %d, not %d", y, x, line[x], exp.Pix[y][x])
					}
				}
			}
		}
		if wrong > 0 && wrong <= 2 && len(p.cars) > 1 { // (where a car's last pixel shares a byte with another car's first)
			specks++
			continue
		}
		if wrong > 0 && view != "" && bad < 12 { // (the machine's over the model's)
			img := image.NewRGBA(image.Rect(0, 0, look.GsW, 2*look.GsH))
			pals := look.GsPalettes(look.ThemeOf(all[p.track].Theme))
			for y := 0; y < look.GsH; y++ {
				line := filled(got[y*160 : y*160+160])
				for x := range line {
					for h, c := range [2]uint8{line[x], exp.Pix[y][x]} {
						v := pals[exp.Pal[y]][c]
						img.Set(x, y+h*look.GsH, color.RGBA{uint8(v >> 16), uint8(v >> 8), uint8(v), 255})
					}
				}
			}
			f, err := os.Create(filepath.Join(view, fmt.Sprintf("d%03d.png", i)))
			check(err)
			check(png.Encode(f, img))
			f.Close()
		}
		if wrong > 0 {
			if bad++; bad <= 30 {
				fmt.Printf("place %d (circuit %d slice %d+%d across %d, %d cars): %d wrong; %s\n", i, p.track, p.slice, p.frac, p.lat, len(p.cars), wrong, first)
			}
		}
	}
	fmt.Printf("%d places, %d wrong, %d with a pixel or two between cars\n", n, bad, specks)
	if bad > 0 {
		os.Exit(1)
	}
}

func main() {
	dir := flag.String("rows", "", "the directory")
	file := flag.String("script", "", "write the rig's script here")
	look := flag.String("shots", "", "the directory of the rig's dumps")
	part := flag.String("part", "0/1", "only every Nth place, from the Ith")
	only := flag.Int("only", -1, "this place alone")
	flag.StringVar(&view, "view", "", "with -shots: a picture of each of the first that differ here")
	flag.Parse()
	if *dir != "" {
		rows(*dir)
		return
	}
	var i, n int
	if _, err := fmt.Sscanf(*part, "%d/%d", &i, &n); err != nil || n < 1 {
		check(fmt.Errorf("-part %q", *part))
	}
	mine := func(k int) bool { return *only == k || *only < 0 && k%n == i }
	all, err := tracks.All()
	check(err)
	list := places(all)
	if *file != "" {
		script(*file, list, mine)
	}
	if *look != "" {
		shots(*look, all, list, mine)
	}
}
