package look

import "testing"

// The colours fit, and the pictures' size is told.
func TestVgaColours(t *testing.T) {
	if VgaInks > 256 || VgaFlatG != 193 || VgaFlatR != 195 || VgaSky != 197 {
		t.Fatal("the colours", VgaFlatG, VgaFlatR, VgaSky, VgaInks)
	}
	runs := 0
	for k := 0; k < VgaKinds; k++ {
		n, px := 0, 0
		for wi := range VgaWidths {
			p := VgaPicOf(k, wi)
			if p == nil {
				continue
			}
			px += p.W * p.H
			for j := 0; j < p.H; j++ {
				last := uint8(0)
				for i := 0; i < p.W; i++ {
					if v := p.Pix[j*p.W+i]; i == 0 || v != last {
						n++
						last = v
					}
				}
			}
		}
		t.Logf("kind %d: %d pixels, %d runs", k, px, n)
		runs += n
	}
	t.Log("in all", runs, "runs; the player's car on row", VgaOwnRow, "inks", VgaInks)
}
