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
)

// where the spike's cells are (src/atari2600/sdefs.inc)
const (
	cellShape = 0x83
	cellRowX  = 0x84
	bias      = 40
)

type scene struct {
	Left [look.VcsRows]int
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "vcscheck:", err)
		os.Exit(1)
	}
}

// scenes are roads whose middles wander: the first straight, then leans
// and bends of every size the kerbs can follow, the road's middle kept
// inside it and its edges on the screen. (Tried a bounded number of times:
// a rule no road can meet must not hang the tool.)
func scenes(n int) []scene {
	rnd := rand.New(rand.NewSource(1))
	w := look.VcsWidths()
	var out []scene
	for try := 0; len(out) < n && try < 200000; try++ {
		var s scene
		// the nearest row's middle, its lean and its bend, in half steps
		mid, lean, bend := 40+rnd.Intn(5)-2, rnd.Intn(5)-2, rnd.Intn(3)-1
		if len(out) == 0 {
			mid, lean, bend = 40, 0, 0
		}
		ok := true
		for k := look.VcsRows - 1; k >= 0; k-- {
			s.Left[k] = (mid - w[k]) >> 1
			if k < look.VcsRows-1 {
				d := s.Left[k+1] - s.Left[k]
				if d < -7 || d > 7 || d+w[k+1]-w[k] > 7 || d+w[k+1]-w[k] < -7 {
					ok = false
				}
			}
			if s.Left[k] < 1 || s.Left[k] >= 20 || s.Left[k]+w[k] <= 20 || s.Left[k]+w[k] > 39 {
				ok = false
			}
			mid += lean
			if k%4 == 0 {
				lean += bend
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
	switch {
	case *script != "":
		list := scenes(*n)
		var b strings.Builder
		b.WriteString("f10 ctv ")
		fmt.Fprintf(&b, "w%04X=80 ", cellShape)
		for i, s := range list {
			for k, l := range s.Left {
				fmt.Fprintf(&b, "w%04X=%02X ", cellRowX+k, l+bias)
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
		w := look.VcsWidths()
		wrong := 0
		for i, s := range list {
			got, wide, high := ppm(filepath.Join(*shots, fmt.Sprintf("p%03d.ppm", i)))
			want := look.VcsRoad(s.Left, 4*(s.Left[0]-1)+kerbAt, 4*(s.Left[0]+w[0])+kerbAt)
			// the road's first line: the first under the sky that has the bar
			top := -1
			for y := 0; y < high && top < 0; y++ {
				if y > 40 && got[y*wide] == tv[look.VcsBar] && got[y*wide+9] != tv[look.VcsBar] {
					top = y
				}
			}
			if i == *dump && top >= 0 {
				name := func(c uint32) byte {
					switch c {
					case tv[look.VcsGroundA], tv[look.VcsGroundB]:
						return '.'
					case tv[look.VcsTarA], tv[look.VcsTarB]:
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

// kerbAt is where an object set down at clock x by the spike's POS is.
var kerbAt = 0

func init() {
	if v := os.Getenv("KERB"); v != "" {
		fmt.Sscan(v, &kerbAt)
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
