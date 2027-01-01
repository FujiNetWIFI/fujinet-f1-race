package look

import (
	"fujif1/internal/road"
	"fujif1/internal/track"
)

// The Atari 2600's road as its kernel draws it (src/atari2600,
// tools/a26/mkroad.py): what a frame of it must be, colour clock by colour
// clock. This is the kernel's own arithmetic, from a row's bytes; where the
// rows are is the road's sums (to come).

const (
	VcsRows  = 24 // rows of road, the farthest first
	VcsLines = 4  // scanlines a row
	VcsW     = 160

	// the spike's colours (TIA register values)
	VcsGroundA, VcsGroundB = 0xC6, 0xC8
	VcsTar                 = 0x06
	VcsKerb                = 0x0E
	VcsBar                 = 0x00 // HMOVE on every line: the left eight clocks are black
)

// VcsView is the road's sums for the 2600: its pixel is the playfield's
// step of four clocks, so the top byte of a row's place is a step. A step
// across moves the near road 72 256ths and each row up 3 less, for the
// 6507's multiplying.
var VcsView = func() *road.View {
	v := road.NewView(40, VcsRows, 20, 1.15, false).Coarse()
	v.LatX, v.LatD = 72, 3<<8
	return v
}()

// VcsWidths is each row's width in steps, the farthest row first: two or
// three rows have one width (a width is a page of the kernel's tables;
// tools/a26/mkroad.py has the same groups).
func VcsWidths() (w [VcsRows]int) {
	k := 0
	for _, n := range []int{2, 2, 2, 2, 2, 2, 3, 3, 2, 2, 2} {
		sum := 0
		for j := range n {
			sum += 2 * int(VcsView.HW[VcsRows-1-k-j])
		}
		for range n {
			w[k] = max(2, (sum/n+128)>>8)
			k++
		}
	}
	return
}

// VcsSpan is how far right of a row's left edge its right kerb is: the
// row's own width, where the tar's is its group's.
func VcsSpan() (w [VcsRows]int) {
	for k := range w {
		w[k] = int(2*VcsView.HW[VcsRows-1-k]+128) >> 8
	}
	return
}

// VcsPlain is how many of the farthest rows have no bands: a row there is
// more than a slice from the next.
const VcsPlain = 3

// VcsLight says whether a slice's ground is the lighter green.
func VcsLight(slice int) bool { return slice&2 == 0 }

// VcsPlace is the rows' edges and grounds from an eye.
func VcsPlace(t *track.Track, e road.Eye) (left, right [VcsRows]int, light [VcsRows]bool) {
	rows, _ := VcsView.Rows(t, e)
	for i := range rows {
		k := VcsRows - 1 - i
		left[k] = min(40, max(-20, int(rows[i].X-int32(VcsView.HW[i])+128)>>8))
		right[k] = int(rows[i].X+int32(VcsView.HW[i])+128) >> 8
		light[k] = k < VcsPlain || VcsLight(rows[i].Slice)
	}
	return
}

// The rows the other car and the thing beside the road may be on are above
// VcsFree; the player's car is on the five from VcsOwn.
const (
	VcsFree, VcsOwn    = 16, 18
	VcsBodyX, VcsTyreX = 73, 64
)

// VcsPlayers is what stands on the road, as the kernel reads it: player
// 0's bytes, two scanlines each, and its colours, a row each from the
// row's third line on; player 1's bytes, a row each, and its colours, from
// the row's second line on. A kerb is a missile, and has its player's
// colour.
type VcsPlayers struct {
	X0, X1 int
	// how many clocks a bit of each is
	Zoom0, Zoom1 int
	G0           [2 * VcsRows]uint8
	C0, G1       [VcsRows]uint8
	C1           [VcsRows]uint8
}

// VcsOwnCar is an empty road but for the player's own car: player 0, twice
// as wide, its body; player 1, four times, its tyres.
func VcsOwnCar() (p VcsPlayers) {
	for k := range p.C0 {
		p.C0[k], p.C1[k] = VcsKerb, VcsKerb
	}
	copy(p.G0[2*VcsOwn:], []uint8{0x18, 0xFF, 0x99, 0xBD, 0x3C, 0x7E, 0x7E, 0xFF, 0xFF})
	copy(p.G1[VcsOwn+2:], []uint8{0xC3, 0xC3, 0xC3})
	copy(p.C0[VcsOwn-1:], []uint8{0x1C, VcsKerb, 0x44, 0x44, 0x44})
	copy(p.C1[VcsOwn+1:], []uint8{2, 2, 2, 2})
	return
}

// VcsRoad is the road's scanlines for rows whose left edges are left[k]
// (steps; 0 the screen's left). A row's tar is the playfield, from its
// left edge for its width. The missiles are the kerbs, four clocks wide: the left
// one a step left of the road's left edge, the right one at its right
// edge. A kerb moves every line, by the row's step from the row above: at
// most eight clocks right and seven left a line (what is left over the
// next row makes up). One whose place is off the screen is kept under the
// eight clocks HMOVE blacks out at the left.
//
// right is where their right kerbs are, which the tar, its group's width,
// may pass or not reach by a step. light says which rows' ground is the lighter green.
func VcsRoad(left [VcsRows]int, right [VcsRows]int, light [VcsRows]bool, pl VcsPlayers) [][]uint8 {
	w := VcsWidths()
	var out [][]uint8
	ground := uint8(VcsGroundB)
	var kerb0, kerb1 int
	col0, col1 := uint8(VcsKerb), uint8(VcsKerb)
	for k := 0; k < VcsRows; k++ {
		want0, want1 := vcsKerb(left[k]-1), vcsKerb(right[k])
		step0, step1 := 0, 0
		if k == 0 {
			kerb0, kerb1 = want0, want1
		} else {
			step0, step1 = min(8, max(-7, want0-kerb0)), min(8, max(-7, want1-kerb1))
		}
		for j := 0; j < VcsLines; j++ {
			if j == 1 { // (a band begins a line under its row's top)
				ground = VcsGroundA
				if light[k] {
					ground = VcsGroundB
				}
			}
			line := make([]uint8, VcsW)
			for x := range line {
				p := x / 4
				on := p >= left[k] && p < left[k]+w[k]
				line[x] = ground
				if on {
					line[x] = VcsTar
				}
			}
			// (a place is four clocks; a line's motion a quarter of the row's step)
			at0, at1 := 4*kerb0+(j+1)*step0, 4*kerb1+(j+1)*step1
			if j == 1 {
				col1 = pl.C1[k]
			}
			if j == 2 {
				col0 = pl.C0[k]
			}
			dots := func(at, n int, c uint8) {
				for i := range n {
					line[((at+i)%VcsW+VcsW)%VcsW] = c
				}
			}
			player := func(at, wide int, bits, c uint8) {
				for i := range 8 {
					if bits&(0x80>>i) != 0 {
						dots(at+i*wide, wide, c)
					}
				}
			}
			x0, x1, wide0, wide1 := pl.X0, pl.X1, max(1, pl.Zoom0), max(1, pl.Zoom1)
			if k > VcsFree {
				x0, x1, wide0, wide1 = VcsBodyX, VcsTyreX, 2, 4
			}
			// (player 0 and its kerb are in front of player 1 and its own)
			dots(at1, 4, col1)
			player(x1, wide1, pl.G1[k], col1)
			dots(at0, 4, col0)
			player(x0, wide0, pl.G0[2*k+j/2], col0)
			for x := 0; x < 8; x++ {
				line[x] = VcsBar
			}
			out = append(out, line)
		}
		kerb0, kerb1 = kerb0+step0, kerb1+step1
	}
	return out
}

// vcsKerb is a kerb's place, in steps of four clocks, kept on the screen
// or under the bar: 1 at the left, 40 (which comes round to clock 0) at
// the right.
func vcsKerb(at int) int {
	return min(40, max(1, at))
}
