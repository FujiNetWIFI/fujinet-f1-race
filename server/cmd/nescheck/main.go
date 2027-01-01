// nescheck holds the NES client's picture to the server's model
// (internal/look/nes.go), pixel for pixel.
//
//	nescheck -scene S,F,L -raw FILE    one place of the first circuit (the car at
//	                                   slice, fraction, across) against a screen
//	                                   tools/nessim/nesrun wrote with `raw`: 240
//	                                   lines of 256 of the PPU's colours
//	         [-cars SEAT:S:F:L,...] [-from LINE] [-sprites=false] [-dump]
package main

import (
	"flag"
	"fmt"
	"os"
	"strings"

	"fujif1/internal/look"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "nescheck:", err)
		os.Exit(1)
	}
}

// want is the model's screen in the PPU's colours.
func want(st *look.State, sprites bool) []uint8 {
	c := look.NewCanvas(look.NesW, look.NesH)
	sc := look.Build(look.NesView, st, look.NesEnd-1, 0)
	if sprites {
		look.NesField(c, sc)
	} else {
		look.NesBack(c, sc)
	}
	class := look.NesColours(look.ThemeOf(st.Track.Theme))
	out := make([]uint8, look.NesW*look.NesH)
	for i, cl := range c.Pix {
		out[i] = class[cl]
	}
	return out
}

func main() {
	scene := flag.String("scene", "", "the car at slice,fraction,across of the first circuit")
	raw := flag.String("raw", "", "the screen nesrun wrote")
	from := flag.Int("from", look.NesWords+16, "the first line looked at (the words are over it)")
	sprites := flag.Bool("sprites", true, "the sprites are there (false: a build that has none yet)")
	dump := flag.Bool("dump", false, "print the pixels that differ")
	cars := flag.String("cars", "", "the other cars, the nearest first: seat:slice:fraction:across, with commas between")
	flag.Parse()
	all, err := tracks.All()
	check(err)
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
	if len(got) != look.NesW*look.NesH {
		check(fmt.Errorf("%s: %d bytes, not a screen's %d", *raw, len(got), look.NesW*look.NesH))
	}
	model := want(st, *sprites)
	wrong, lines := 0, map[int]int{}
	for y := *from; y < look.NesH; y++ {
		for x := 0; x < look.NesW; x++ {
			if g, w := got[y*look.NesW+x]&63, model[y*look.NesW+x]; g != w {
				wrong++
				lines[y]++
				if *dump && wrong <= 60 {
					fmt.Printf("  %d, line %d: %02X, should be %02X\n", x, y, g, w)
				}
			}
		}
	}
	fmt.Printf("%d pixels wrong on %d lines\n", wrong, len(lines))
	if wrong != 0 {
		first, last := look.NesH, 0
		for y := range lines {
			first, last = min(first, y), max(last, y)
		}
		fmt.Printf("  lines %d to %d\n", first, last)
		os.Exit(1)
	}
}
