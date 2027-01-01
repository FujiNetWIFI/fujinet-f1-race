package look

// The Atari 2600's road as its kernel draws it (src/atari2600,
// tools/a26/mkroad.py): what a frame of it must be, colour clock by colour
// clock. This is the kernel's own arithmetic, from a row's bytes; where the
// rows are is the road's sums (to come).

const (
	VcsRows    = 24 // rows of road, the farthest first
	VcsLines   = 4  // scanlines a row
	VcsW       = 160
	VcsPerBank = 6 // rows in a bank of the kernel: a bank's first row has its colours a line late

	// the spike's colours (TIA register values)
	VcsGroundA, VcsGroundB = 0xC6, 0xC8
	VcsTarA, VcsTarB       = 0x04, 0x06
	VcsKerb                = 0x0E
	VcsBar                 = 0x00 // HMOVE on every line: the left eight clocks are black
)

// VcsWidths is each row's width in the playfield's steps of four clocks
// (the spike's: a straight line from 2 to 38; tools/a26/mkroad.py has the
// same).
func VcsWidths() (w [VcsRows]int) {
	for k := range w {
		w[k] = 2 + (36*k+VcsRows/2)/(VcsRows-1)
	}
	return
}

// VcsRoad is the road's scanlines for rows whose left edges are left[k]
// (steps; 0 the screen's left). A row's tar is the playfield: the left
// half from its left edge to the middle, the right half from the middle to
// its right edge. The missiles are the kerbs, four clocks wide: the left
// one a step left of the road's left edge, the right one at its right
// edge. A kerb moves every line, by the row's step from the row above: at
// most eight clocks right and seven left a line (what is left over the
// next row makes up). One whose place is off the screen is kept under the
// eight clocks HMOVE blacks out at the left.
func VcsRoad(left [VcsRows]int) [][]uint8 {
	w := VcsWidths()
	var out [][]uint8
	ground, tar := uint8(VcsGroundB), uint8(VcsTarB)
	var kerb0, kerb1 int
	for k := 0; k < VcsRows; k++ {
		want0, want1 := vcsKerb(left[k]-1), vcsKerb(left[k]+w[k])
		step0, step1 := 0, 0
		if k == 0 {
			kerb0, kerb1 = want0, want1
		} else {
			step0, step1 = min(8, max(-7, want0-kerb0)), min(8, max(-7, want1-kerb1))
		}
		for j := 0; j < VcsLines; j++ {
			if (k%VcsPerBank != 0 || k == 0) && j == 0 || k%VcsPerBank == 0 && k > 0 && j == 1 {
				ground, tar = VcsGroundB, VcsTarB
				if k&1 == 1 {
					ground, tar = VcsGroundA, VcsTarA
				}
			}
			line := make([]uint8, VcsW)
			for x := range line {
				p := x / 4
				on := p < 20 && p >= left[k] || p >= 20 && p < left[k]+w[k]
				line[x] = ground
				if on {
					line[x] = tar
				}
			}
			// (a place is four clocks; a line's motion a quarter of the row's step)
			at0, at1 := 4*kerb0+(j+1)*step0, 4*kerb1+(j+1)*step1
			for i := 0; i < 4; i++ {
				line[((at0+i)%VcsW+VcsW)%VcsW] = VcsKerb
				line[((at1+i)%VcsW+VcsW)%VcsW] = VcsKerb
			}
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
