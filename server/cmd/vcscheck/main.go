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
	"regexp"
	"strconv"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/road"
	"fujif1/internal/track"
	"fujif1/tracks"
)

// cells are the client's zero page cells, by the assembler's listing.
var cells = map[string]int{}

func cell(name string) int {
	at, ok := cells[name]
	if !ok {
		check(fmt.Errorf("no cell %s in the listing", name))
	}
	return at
}

func listing(path string) {
	raw, err := os.ReadFile(path)
	check(err)
	for _, hit := range regexp.MustCompile(`\b([A-Z][A-Z0-9]*) : +([0-9A-F]{1,2}) -`).FindAllStringSubmatch(string(raw), -1) {
		v, _ := strconv.ParseInt(hit[2], 16, 32)
		cells[hit[1]] = int(v)
	}
}

type scene struct {
	Left, Right [look.VcsRows]int
	Light       [look.VcsRows]bool
	// another car, which of the seven (the thing beside the road is the lap's own)
	Car  look.VcsObj
	Seat int
	// the eye
	Slice, Frac, Lat int
}

func (s *scene) eye() road.Eye {
	return road.Eye{Slice: s.Slice, Frac: uint8(s.Frac), Lat: s.Lat}
}

// players are what stands on the road.
func (s *scene) players(lap *track.Track) look.VcsPlayers {
	return look.VcsStand(lap, s.eye(), &s.Car, look.VcsLiveries[s.Seat+1]) // (the player has seat 0)
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "vcscheck:", err)
		os.Exit(1)
	}
}

// scenes are places on the lap, one in eight over its end, the car
// anywhere across; and another car somewhere before it.
func scenes(lap *track.Track, n int, seed int64) (out []scene) {
	rnd := rand.New(rand.NewSource(seed))
	for i := range n {
		s := scene{Slice: rnd.Intn(lap.Slices), Frac: rnd.Intn(256), Lat: rnd.Intn(256) - 128}
		if i%8 == 1 {
			s.Slice = lap.Slices - 1 - rnd.Intn(28)
		}
		s.Left, s.Right, s.Light = look.VcsPlace(lap, s.eye())
		at := (s.Slice*256 + s.Frac + 100 + rnd.Intn(60)*rnd.Intn(60)) % (lap.Slices * 256)
		s.Car, s.Seat = look.VcsObj{Slice: at >> 8, Frac: at & 255, Lat: rnd.Intn(150) - 75}, rnd.Intn(7)
		out = append(out, s)
	}
	return
}

func main() {
	script := flag.String("script", "", "the folder to write the probe's tokens and the scenes in")
	shots := flag.String("shots", "", "the folder of the probe's frames to check")
	n := flag.Int("n", 40, "with -script: how many roads")
	dump := flag.Int("dump", -1, "with -shots: print this road's lines that differ (. ground, # tar, K a kerb)")
	lst := flag.String("lst", "build/a26-spike/sboot.lst", "with -script: the listing that says where the cells are")
	which := flag.Int("track", 0, "the circuit (the image's: CIRCUIT=n when it was built)")
	seed := flag.Int64("seed", 1, "with -script: other places")
	flag.Parse()
	all, err := tracks.All()
	check(err)
	lap := all[*which]
	switch {
	case *script != "":
		listing(*lst)
		list := scenes(lap, *n, *seed)
		var b strings.Builder
		b.WriteString("f10 ctv ")
		for i, s := range list {
			put := func(name string, vals ...int) {
				for j, v := range vals {
					fmt.Fprintf(&b, "w%04X=%02X ", cell(name)+j, v&255)
				}
			}
			put("SHAPE", 0x60) // (the eye is held, and the window filled from it)
			put("EFRAC", s.Frac)
			put("ESLICE", s.Slice, s.Slice>>8)
			put("ELAT", s.Lat)
			put("OSLICE", s.Car.Slice, s.Car.Slice>>8)
			put("OFRAC", s.Car.Frac)
			put("OLAT", s.Car.Lat)
			put("OSEAT", s.Seat)
			fmt.Fprintf(&b, "f40 sp%03d ", i)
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
