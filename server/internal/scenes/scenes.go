// Package scenes is the places a client's picture is held to its model at.
package scenes

import (
	"fujif1/internal/look"
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// Place is a place the car is stood: a circuit, a slice and its fraction's
// top byte, and across the road; and the other cars about it.
type Place struct {
	Track, Slice, Frac, Lat int
	Cars                    []look.Car
}

// All is the places: the line, a straight, each sharp bend from before it to its
// middle, the edges of the road and beyond; then other cars about the
// player's: beside it, just in front, a row of them, two abreast, on the
// grass, far off, and all seven.
func All(all []*track.Track, near int) []Place {
	var out []Place
	for n, t := range all {
		out = append(out, Place{Track: n}, Place{Track: n, Slice: t.Slices - 2, Frac: 128, Lat: 22}, Place{Track: n, Slice: 1, Frac: 200, Lat: -40},
			Place{Track: n, Slice: t.Slices - 1, Frac: 250, Lat: 5}, Place{Track: n, Slice: t.Slices - 4, Frac: 30, Lat: -15})
		for s := 0; s < t.Slices; s++ {
			c, was := t.Curve(s), t.Curve(s-1)
			if c != was && (c >= 4 || c <= -4) && len(out) < 400 {
				out = append(out, Place{Track: n, Slice: (s - 6 + t.Slices) % t.Slices, Frac: 77}, Place{Track: n, Slice: (s - 2 + t.Slices) % t.Slices, Frac: 13, Lat: 30},
					Place{Track: n, Slice: s, Frac: 250, Lat: -64}, Place{Track: n, Slice: (s + 2) % t.Slices, Frac: 131, Lat: 100})
			}
		}
		for _, lat := range []int{-127, -80, 64, 127} {
			out = append(out, Place{Track: n, Slice: t.Slices / 3, Frac: 99, Lat: lat})
		}
		for k, th := range t.Things { // before a few of the things beside the road
			if k%5 == 0 && len(out) < 400 {
				out = append(out, Place{Track: n, Slice: (th.Slice - 3 + t.Slices) % t.Slices, Frac: 50 * k % 256, Lat: []int{0, 50, -50}[k/5%3]})
			}
		}
	}
	const nearest = -1  // (a set's car: on the picture's nearest row, which is near from the eye)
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
			p := Place{Track: n, Slice: (t.Slices/7*(k%3+1) + 3*k) % t.Slices, Frac: 40 * k % 256, Lat: []int{0, -25, 30}[k%3]}
			if k == 10 || k == 11 {
				p.Slice, p.Frac = t.Slices-5+k-10, 0 // (the grid)
			}
			for j, c := range set {
				at := (p.Slice*256 + p.Frac + c[0]*256 + c[1]) % (t.Slices * 256)
				if c[0] == nearest {
					eye := road.Back(t, p.Slice, uint8(p.Frac), p.Lat)
					at = (eye.Slice*256 + int(eye.Frac) + near) % (t.Slices * 256)
				}
				p.Cars = append(p.Cars, look.Car{Slice: at / 256, Frac: uint8(at), Lat: c[2], Livery: (n+3*k+j)%7 + 1})
			}
			out = append(out, p)
		}
	}
	return out
}
