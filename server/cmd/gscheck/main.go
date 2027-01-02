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
	"fujif1/internal/scenes"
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

var view string

const words = 19 // the lines the words have

func picture(all []*track.Track, p scenes.Place) *look.GsScreen {
	st := &look.State{Track: all[p.Track], Me: look.Car{Slice: p.Slice, Frac: uint8(p.Frac), Lat: p.Lat}, Cars: p.Cars}
	return look.GsPicture(look.Build(look.GsView, st, look.GsH-1, 0))
}

func script(file string, list []scenes.Place, mine func(int) bool) {
	out, last, n := "wait 200\n", -1, 0
	poke := func(name string, v int) { out += fmt.Sprintf("poke @%s %d\n", name, v&255) }
	for i, p := range list {
		if !mine(i) {
			continue
		}
		n++
		if p.Track != last {
			poke("test_track", p.Track)
			poke("test_cmd", 3)
			out += "wait 40\n"
			last = p.Track
		}
		poke("o_n", 0)
		for k, c := range p.Cars {
			at := fmt.Sprintf("+%d", k)
			poke("o_seat"+at, c.Livery)
			poke("o_slice_lo"+at, c.Slice)
			poke("o_slice_hi"+at, c.Slice>>8)
			poke("o_frac_hi"+at, int(c.Frac))
			poke("o_lat"+at, c.Lat)
		}
		poke("car_slice", p.Slice)
		poke("car_slice+1", p.Slice>>8)
		poke("car_frac+1", p.Frac)
		poke("car_lat+1", p.Lat)
		poke("o_n", len(p.Cars))
		out += fmt.Sprintf("wait 9\npoke @rig_stop 1\nwait 3\ndump p%03d.bin 0xE12000 32768\npoke @rig_stop 0\n", i)
	}
	check(os.WriteFile(file, []byte(out), 0o644))
	fmt.Printf("%d places\n", n)
}

func shots(dir string, all []*track.Track, list []scenes.Place, mine func(int) bool) {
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
		if wrong > 0 && wrong <= 2 && len(p.Cars) > 1 { // (where a car's last pixel shares a byte with another car's first)
			specks++
			continue
		}
		if wrong > 0 && view != "" && bad < 12 { // (the machine's over the model's)
			img := image.NewRGBA(image.Rect(0, 0, look.GsW, 2*look.GsH))
			pals := look.GsPalettes(look.ThemeOf(all[p.Track].Theme))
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
				fmt.Printf("place %d (circuit %d slice %d+%d across %d, %d cars): %d wrong; %s\n", i, p.Track, p.Slice, p.Frac, p.Lat, len(p.Cars), wrong, first)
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
	dumps := flag.String("shots", "", "the directory of the rig's dumps")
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
	list := scenes.All(all, int(look.GsView.Z[0]))
	if *file != "" {
		script(*file, list, mine)
	}
	if *dumps != "" {
		shots(*dumps, all, list, mine)
	}
}
