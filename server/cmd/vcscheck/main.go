// vcscheck holds the Atari 2600 client's road to the server's model of its
// kernel (internal/look/vcs.go), colour clock for colour clock, in Stella
// (tools/a26sim/vprobe).
//
//	vcscheck -script DIR [-n N]   write DIR/scenes.txt (the probe's tokens) and DIR/scenes.json
//	vcscheck -shots DIR           check the frames the probe wrote there
package main

import (
	"bufio"
	"encoding/json"
	"flag"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/road"
	"fujif1/internal/track"
	"fujif1/tracks"
)

// where the spike's cells are (src/atari2600/sdefs.inc)
const (
	cellShape = 0x83
	cellRowX  = 0x84
	cellBand  = 0xBC
	cellP0P   = 0xBF // four pointers: player 0's bytes, its colours, player 1's, its colours
	cellCar   = 0xD6 // another car: slice (two bytes), 256ths, across, which colour; then the next thing's number
	cellEye   = 0xCE // the eye: 256ths, slice (two bytes), across
	bias      = 20
)

type scene struct {
	Left, Right [look.VcsRows]int
	Light       [look.VcsRows]bool
	// another car, which of the seven (the thing beside the road is the lap's own)
	Car  look.VcsObj
	Seat int
	// the eye, if the rows are the client's own sums (OnLap)
	OnLap            bool
	Slice, Frac, Lat int
}

func (s *scene) eye() road.Eye {
	return road.Eye{Slice: s.Slice, Frac: uint8(s.Frac), Lat: s.Lat}
}

// players are what stands on the road.
func (s *scene) players(lap *track.Track) look.VcsPlayers {
	if !s.OnLap {
		return look.VcsOwnCar()
	}
	return look.VcsStand(lap, s.eye(), &s.Car, look.VcsLiveries[s.Seat+1]) // (the player has seat 0)
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "vcscheck:", err)
		os.Exit(1)
	}
}

// scenes are roads whose middles wander: the first straight, then leans
// and bends of every size: a road may be all in one half of the screen or
// off one side of it, and may step further than a kerb can follow in a
// row. (Tried a bounded number of times: a rule no road can
// meet must not hang the tool.)
func scenes(n int) []scene {
	all, err := tracks.All()
	check(err)
	lap := all[0]
	rnd := rand.New(rand.NewSource(1))
	w := look.VcsWidths()
	var out []scene
	for try := 0; len(out) < n && try < 200000; try++ {
		var s scene
		// the nearest row's middle, its lean and its bend, in half steps
		mid, lean, bend := 40+rnd.Intn(121)-60, rnd.Intn(9)-4, rnd.Intn(5)-2
		if len(out) == 0 {
			mid, lean, bend = 40, 0, 0
		}
		ok := true
		for k := look.VcsRows - 1; k >= 0; k-- {
			s.Left[k] = (mid - w[k]) >> 1
			if s.Left[k] < -20 || s.Left[k] > 40 {
				ok = false
			}
			mid += lean
			if k%4 == 0 {
				lean += bend
			}
		}
		for k := range s.Light {
			s.Light[k] = rnd.Intn(2) == 1
		}
		if ok && len(out)%2 == 1 { // every other scene is a place on the lap
			s.OnLap, s.Slice, s.Frac, s.Lat = true, rnd.Intn(lap.Slices), rnd.Intn(256), rnd.Intn(256)-128
			if len(out)%16 == 1 { // over the lap's end
				s.Slice = lap.Slices - 1 - rnd.Intn(28)
			}
			s.Left, s.Right, s.Light = look.VcsPlace(lap, s.eye())
			// another car, anywhere from under the player's to out of sight
			at := (s.Slice*256 + s.Frac + 100 + rnd.Intn(60)*rnd.Intn(60)) % (lap.Slices * 256)
			s.Car, s.Seat = look.VcsObj{Slice: at >> 8, Frac: at & 255, Lat: rnd.Intn(150) - 75}, rnd.Intn(7)
		} else if ok {
			for k, n := range look.VcsSpan() {
				s.Right[k] = s.Left[k] + n
			}
		}
		if ok {
			out = append(out, s)
		}
	}
	if len(out) < n {
		check(fmt.Errorf("only %d roads of %d fit the rules", len(out), n))
	}
	return out
}

func main() {
	script := flag.String("script", "", "the folder to write the probe's tokens and the scenes in")
	shots := flag.String("shots", "", "the folder of the probe's frames to check")
	n := flag.Int("n", 40, "with -script: how many roads")
	dump := flag.Int("dump", -1, "with -shots: print this road's lines that differ (. ground, # tar, K a kerb)")
	flag.Parse()
	all, err := tracks.All()
	check(err)
	lap := all[0]
	switch {
	case *script != "":
		list := scenes(*n)
		var b strings.Builder
		b.WriteString("f10 ctv ")
		for i, s := range list {
			if s.OnLap {
				fmt.Fprintf(&b, "w%04X=40 w%04X=%02X w%04X=%02X w%04X=%02X w%04X=%02X ", cellShape, cellEye, s.Frac,
					cellEye+1, s.Slice&255, cellEye+2, s.Slice>>8, cellEye+3, s.Lat&255)
			} else {
				fmt.Fprintf(&b, "w%04X=80 ", cellShape)
			}
			for k, l := range s.Left {
				if s.OnLap {
					break
				}
				fmt.Fprintf(&b, "w%04X=%02X ", cellRowX+k, l+bias)
			}
			var band [3]int
			for k, l := range s.Light {
				if l {
					band[k/8] |= 0x80 >> (k % 8)
				}
			}
			for n, v := range band {
				fmt.Fprintf(&b, "w%04X=%02X ", cellBand+n, v)
			}
			if s.OnLap {
				// the thing's number among those that are drawn
				n, next := 0, look.VcsNext(lap, s.eye())
				for j := range next {
					if _, _, ok := look.VcsThing(lap.Things[j].Kind); ok {
						n++
					}
				}
				for j, v := range []int{s.Car.Slice, s.Car.Slice >> 8, s.Car.Frac, s.Car.Lat, s.Seat, n} {
					fmt.Fprintf(&b, "w%04X=%02X ", cellCar+j, v&255)
				}
			} else {
				art := look.VcsPages(0)
				for j, v := range []int{art.NoCar, art.NoLivery, art.NoThing, art.Colour[0] - 30} {
					fmt.Fprintf(&b, "w%04X=%02X ", cellP0P+2*j, v)
				}
			}
			fmt.Fprintf(&b, "f3 sp%03d ", i)
		}
		check(os.WriteFile(filepath.Join(*script, "scenes.txt"), []byte(b.String()+"\n"), 0o644))
		js, _ := json.Marshal(list)
		check(os.WriteFile(filepath.Join(*script, "scenes.json"), js, 0o644))
	case *shots != "":
		var list []scene
		js, err := os.ReadFile(filepath.Join(*shots, "scenes.json"))
		check(err)
		check(json.Unmarshal(js, &list))
		tv := palette(filepath.Join(*shots, "tv.pal"))
		wrong := 0
		for i, s := range list {
			got, wide, high := ppm(filepath.Join(*shots, fmt.Sprintf("p%03d.ppm", i)))
			want := look.VcsRoad(s.Left, s.Right, s.Light, s.players(lap))
			// the road's first line: the first under the sky that has the bar
			top := -1
			for y := 0; y < high && top < 0; y++ {
				if y > 40 && got[y*wide] == tv[look.VcsBar] && got[y*wide+9] != tv[look.VcsBar] {
					top = y + 1 // (the line before the road has the bar too)
				}
			}
			if i == *dump && top >= 0 {
				name := func(c uint32) byte {
					switch c {
					case tv[look.VcsGroundA], tv[look.VcsGroundB]:
						return '.'
					case tv[look.VcsTar]:
						return '#'
					case tv[look.VcsKerb]:
						return 'K'
					case tv[look.VcsBar]:
						return ' '
					}
					return '?'
				}
				for y, line := range want {
					a, b, differ := make([]byte, wide), make([]byte, wide), false
					for x, c := range line {
						a[x], b[x] = name(tv[c]), name(got[(top+y)*wide+x])
						differ = differ || tv[c] != got[(top+y)*wide+x]
					}
					if differ {
						fmt.Printf("%2d want %s\n   got  %s\n", y, a, b)
					}
				}
			}
			bad, first := 0, ""
			for y, line := range want {
				for x, c := range line {
					if top < 0 || got[(top+y)*wide+x] != tv[c] {
						if bad == 0 {
							first = fmt.Sprintf("line %d (row %d line %d) clock %d", y, y/look.VcsLines, y%look.VcsLines, x)
						}
						bad++
					}
				}
			}
			if bad != 0 {
				wrong++
				if wrong <= 8 {
					fmt.Printf("road %d: %d clocks differ, the first at %s (the road from line %d)\n", i, bad, first, top)
				}
			}
		}
		fmt.Printf("%d roads, %d wrong\n", len(list), wrong)
		if wrong != 0 {
			os.Exit(1)
		}
	default:
		flag.Usage()
		os.Exit(2)
	}
}

// palette is Stella's colour for each register value (the probe's cNAME).
func palette(path string) (tv [256]uint32) {
	fh, err := os.Open(path)
	check(err)
	defer fh.Close()
	sc := bufio.NewScanner(fh)
	for i := 0; sc.Scan(); i++ {
		var v uint32
		fmt.Sscanf(sc.Text(), "%x", &v)
		tv[2*i], tv[2*i+1] = v, v
	}
	return
}

// ppm is a P6 file's pixels as RRGGBB.
func ppm(path string) (pix []uint32, wide, high int) {
	raw, err := os.ReadFile(path)
	check(err)
	var most int
	var at int
	if _, err := fmt.Sscanf(string(raw[:min(len(raw), 32)]), "P6\n%d %d\n%d\n", &wide, &high, &most); err != nil {
		check(fmt.Errorf("%s: %v", path, err))
	}
	at = len(raw) - 3*wide*high
	for i := 0; i < wide*high; i++ {
		pix = append(pix, uint32(raw[at+3*i])<<16|uint32(raw[at+3*i+1])<<8|uint32(raw[at+3*i+2]))
	}
	return
}
