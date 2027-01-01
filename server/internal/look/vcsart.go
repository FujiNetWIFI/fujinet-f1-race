package look

import (
	"fmt"
	"math/rand"
	"sort"

	"fujif1/internal/road"
	"fujif1/internal/track"
)

// What stands on the 2600's road above the player's car: another car
// (player 0) and a thing beside the road (player 1). Each has a few sizes,
// one for each row it can stand on, in pages of the cartridge's memory the
// kernel reads through pointers: a picture is where its rows are by where
// its pointer starts, so what is round it in the page must be empty
// (VcsPages finds such places).

// vcsPic is a picture: its bytes from the top, and how many clocks a bit
// is.
type vcsPic struct {
	wide  int // in clocks
	zoom  int
	bytes []uint8
}

// vcsCars, the smallest first: two scanlines a byte.
var vcsCars = []vcsPic{
	{3, 1, []uint8{0xE0}},
	{4, 1, []uint8{0xF0, 0x90}},
	{6, 1, []uint8{0x78, 0xFC}},
	{8, 1, []uint8{0x7E, 0xDB, 0xDB}},
	{10, 2, []uint8{0xF8, 0x70, 0xF8, 0xD8}},
	{12, 2, []uint8{0xFC, 0x30, 0xFC, 0xCC}},
	{14, 2, []uint8{0xFE, 0x38, 0xFE, 0xD6, 0xC6}},
	{16, 2, []uint8{0xFF, 0x18, 0xFF, 0xDB, 0xDB, 0xC3}},
}

// vcsThings: a board, a tree, a post; four scanlines a byte.
var vcsThings = [3][3]vcsPic{
	{{4, 1, []uint8{0xF0}}, {8, 1, []uint8{0xFF, 0x18}}, {16, 2, []uint8{0xFF, 0xFF, 0x18}}},
	{{4, 1, []uint8{0xF0}}, {8, 1, []uint8{0x7E, 0x18}}, {16, 2, []uint8{0x3C, 0x7E, 0x18}}},
	{{4, 1, []uint8{0x60}}, {8, 1, []uint8{0x18, 0x18}}, {16, 2, []uint8{0x18, 0x18, 0x18}}},
}

// VcsThing is a thing's picture and its colour (0 white, 1 red, 2 green);
// false: it is not drawn.
func VcsThing(kind uint8) (pic, colour int, ok bool) {
	switch kind {
	case track.KSign:
		return 0, 0, true
	case track.KArrow:
		return 0, 1, true
	case track.KTree:
		return 1, 2, true
	case track.KPost:
		return 2, 1, true
	}
	return 0, 0, false
}

var (
	VcsLiveries    = [8]uint8{0x44, 0x84, 0x1C, 0xC4, 0x28, 0x5A, 0x64, 0xA8}
	VcsThingColour = [3]uint8{VcsKerb, 0x42, 0xC2}
)

// VcsPage1 is how much of page 1 is the pictures'.
const VcsPage1 = 168

const (
	vcsLast    = VcsFree - 1 // the nearest row another thing stands on
	vcsCarRun  = 7           // bytes of a car's colour, its foot's the last
	vcsThngRun = 4           // rows of a thing's
)

// VcsCarSize and VcsThingSize are which picture is for a row.
func VcsCarSize(k int) int {
	want := 2 * int(VcsView.HW[VcsRows-1-k]) * 4 * 22 / 100 // clocks, 256ths
	best := 0
	for n, p := range vcsCars {
		if abs(p.wide*256-want) < abs(vcsCars[best].wide*256-want) {
			best = n
		}
	}
	return best
}

func VcsThingSize(k int) int {
	switch {
	case k <= 4:
		return 0
	case k <= 9:
		return 1
	}
	return 2
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// VcsObj is a thing on the lap: where, and across.
type VcsObj struct {
	Slice, Frac, Lat int
}

// vcsSpot is the row a thing stands on and its middle, clocks; false: on
// none of the rows it may be on.
func vcsSpot(t *track.Track, e road.Eye, rows []road.Row, o VcsObj) (k, x int, ok bool) {
	dz := vcsAhead(t, e, o)
	i := sort.Search(VcsRows, func(i int) bool { return int(VcsView.Z[i]) >= dz })
	k = VcsRows - 1 - i
	if k < 1 || k > vcsLast {
		return
	}
	return k, int(rows[i].X+int32(o.Lat)*int32(VcsView.HW[i]>>6)) >> 6, true
}

func vcsAhead(t *track.Track, e road.Eye, o VcsObj) int {
	lap := t.Slices * 256
	return ((o.Slice*256+o.Frac-e.Slice*256-int(e.Frac))%lap + lap) % lap
}

// VcsNext is the thing beside the road that is shown: the first the
// player's car has not come too near to. -1: the lap has none.
func VcsNext(t *track.Track, e road.Eye) int {
	best, at := -1, 0
	for n, th := range t.Things {
		if _, _, ok := VcsThing(th.Kind); !ok {
			continue
		}
		dz := vcsAhead(t, e, VcsObj{Slice: th.Slice})
		if dz <= int(VcsView.Z[VcsRows-1-vcsLast-1]) {
			continue
		}
		if best < 0 || dz < at {
			best, at = n, dz
		}
	}
	return best
}

// VcsStand is the player's own car and what else is on the road: another
// car (nil: none; its colour) and the next thing beside it.
func VcsStand(t *track.Track, e road.Eye, car *VcsObj, colour uint8) VcsPlayers {
	p := VcsOwnCar()
	rows, _ := VcsView.Rows(t, e)
	on := func(x int, pic vcsPic) (int, bool) {
		x -= pic.wide / 2
		return x, x >= 1 && x < 168-8*pic.zoom
	}
	if car != nil {
		if k, x, ok := vcsSpot(t, e, rows, *car); ok {
			pic := vcsCars[VcsCarSize(k)]
			if x, ok := on(x, pic); ok {
				p.X0, p.Zoom0 = x, pic.zoom
				copy(p.G0[2*k+2-len(pic.bytes):], pic.bytes)
				for j := range VcsFree {
					if at := 2*j + 1; at > 2*k+1-vcsCarRun && at <= 2*k+1 {
						p.C0[j] = colour
					}
				}
			}
		}
	}
	if n := VcsNext(t, e); n >= 0 {
		th := t.Things[n]
		which, col, _ := VcsThing(th.Kind)
		if k, x, ok := vcsSpot(t, e, rows, VcsObj{Slice: th.Slice, Lat: int(th.Side) * track.ThingLat(th.Kind)}); ok {
			pic := vcsThings[which][VcsThingSize(k)]
			if x, ok := on(x, pic); ok && k+1 >= len(pic.bytes) {
				p.X1, p.Zoom1 = x, pic.zoom
				copy(p.G1[k+1-len(pic.bytes):], pic.bytes)
				for j := max(0, k+1-vcsThngRun); j <= k; j++ {
					p.C1[j] = VcsThingColour[col]
				}
			}
		}
	}
	return p
}

// VcsTables is the three pages and where in them each thing is: a pointer
// is its number here less twice the row it stands on.
type VcsTables struct {
	Pages                    [3][256]uint8
	Car                      []int     // a size's bytes (page 0)
	Livery                   [7]int    // (page 1) the other seats' colours, in their order
	Thing                    [3][3]int // (page 2)
	Colour                   [3]int    // (page 2)
	NoCar, NoLivery, NoThing int       // (less nothing)
	CarWide, CarZoom         []int
}

// run is bytes to be found a place for: every step'th; for each row in
// rows the kernel reads at place + more - 2 row + y, for each y of ys.
type vcsRun struct {
	bytes []uint8
	step  int
	rows  []int
	more  int
	ys    []int
	at    *int
}

// VcsPAL puts the pictures' colours into a PAL console's: the nearest it has.
func VcsPAL() {
	to := map[uint8]uint8{0x44: 0x64, 0x84: 0xD2, 0x1C: 0x2C, 0xC4: 0x54, 0x28: 0x48, 0x5A: 0x88, 0x64: 0xA4, 0xA8: 0x96, 0x42: 0x62, 0xC2: 0x32}
	for n, c := range VcsLiveries {
		VcsLiveries[n] = to[c]
	}
	for n, c := range VcsThingColour[1:] {
		VcsThingColour[n+1] = to[c]
	}
}

// vcsPack finds the places of some runs in page[lo:hi], so that no run is
// read but by its own pointers, and no pointer's reading leaves the page.
func vcsPack(page []uint8, lo, hi int, runs []vcsRun) {
	rnd := rand.New(rand.NewSource(1))
	empty := append([]uint8(nil), page...)
	for range 20000 { // (in the order given, then in others)
		if vcsPackOnce(page, lo, hi, runs) {
			return
		}
		copy(page, empty)
		rnd.Shuffle(len(runs), func(a, b int) { runs[a], runs[b] = runs[b], runs[a] })
	}
	panic(fmt.Sprintf("vcs: no room for %d runs", len(runs)))
}

func vcsPackOnce(page []uint8, lo, hi int, runs []vcsRun) bool {
	owner := make([]int, 256)
	reads := make([]map[int]bool, 256)
	for n := range reads {
		reads[n] = map[int]bool{}
	}
	for n, r := range runs {
		found := false
	place:
		for s := lo; s < hi && !found; s++ {
			for j := range r.bytes {
				at := s + j*r.step
				if at >= hi || owner[at] != 0 || len(reads[at]) > 0 {
					continue place
				}
			}
			seen := map[int]bool{}
			for _, k := range r.rows {
				base := s + r.more - 2*k
				if base < 0 {
					continue place
				}
				for _, y := range r.ys {
					if base+y < lo || base+y >= hi || owner[base+y] != 0 {
						continue place
					}
					seen[base+y] = true
				}
			}
			for at := range seen {
				reads[at][n] = true
			}
			for j, b := range r.bytes {
				owner[s+j*r.step] = n + 1
				page[s+j*r.step] = b
			}
			*r.at, found = s+r.more, true
		}
		if !found {
			return false
		}
	}
	return true
}

// VcsPages makes the tables; own is the player's seat, whose colour no
// other car has.
func VcsPages(own int) (t VcsTables) {
	for n := range t.Pages[1] {
		t.Pages[1][n] = VcsKerb
		if n >= 128 {
			t.Pages[2][n] = VcsKerb
		}
	}
	ys := func(from, to, step int) (out []int) {
		for y := from; y <= to; y += step {
			out = append(out, y)
		}
		return
	}
	var all []int
	sizes, tsizes := make([][]int, len(vcsCars)), make([][]int, 3)
	for k := 1; k <= vcsLast; k++ {
		all = append(all, k)
		sizes[VcsCarSize(k)] = append(sizes[VcsCarSize(k)], k)
		tsizes[VcsThingSize(k)] = append(tsizes[VcsThingSize(k)], k)
	}
	none := []int{0}
	t.Car = make([]int, len(vcsCars))
	runs := []vcsRun{}
	for n := len(vcsCars) - 1; n >= 0; n-- {
		p := vcsCars[n]
		runs = append(runs, vcsRun{p.bytes, 1, sizes[n], len(p.bytes) - 2, ys(1, 31, 1), &t.Car[n]})
	}
	runs = append(runs, vcsRun{nil, 1, none, 0, ys(1, 31, 1), &t.NoCar})
	vcsPack(t.Pages[0][:], 0, 256, runs)
	for _, c := range vcsCars {
		t.CarWide, t.CarZoom = append(t.CarWide, c.wide), append(t.CarZoom, c.zoom)
	}

	runs = nil
	for n, seat := 0, 0; seat < 8; seat++ {
		if seat == own {
			continue
		}
		run := make([]uint8, (vcsCarRun+1)/2) // (the kernel reads every other byte)
		for j := range run {
			run[j] = VcsLiveries[seat]
		}
		runs = append(runs, vcsRun{run, 2, all, vcsCarRun - 2, ys(1, 31, 2), &t.Livery[n]})
		n++
	}
	runs = append(runs, vcsRun{nil, 1, none, 0, ys(1, 31, 2), &t.NoLivery})
	vcsPack(t.Pages[1][:], 0, VcsPage1, runs) // (the client has the rest: win.inc)

	runs = nil
	for size := 2; size >= 0; size-- {
		for kind := range vcsThings {
			p := vcsThings[kind][size]
			if kind == 1 && size == 0 { // (the board's)
				continue
			}
			runs = append(runs, vcsRun{p.bytes, 2, tsizes[size], 2*len(p.bytes) - 2, ys(2, 30, 2), &t.Thing[kind][size]})
		}
	}
	runs = append(runs, vcsRun{nil, 2, none, 0, ys(2, 30, 2), &t.NoThing})
	vcsPack(t.Pages[2][:], 0, 128, runs)
	t.Thing[1][0] = t.Thing[0][0]
	runs = nil
	for n := 2; n >= 1; n-- {
		run := make([]uint8, vcsThngRun)
		for j := range run {
			run[j] = VcsThingColour[n]
		}
		runs = append(runs, vcsRun{run, 2, all, 2*vcsThngRun - 2, ys(0, 30, 2), &t.Colour[n]})
	}
	runs = append(runs, vcsRun{nil, 2, all, 30, ys(0, 30, 2), &t.Colour[0]})
	vcsPack(t.Pages[2][:], 128, 256, runs)
	return
}
