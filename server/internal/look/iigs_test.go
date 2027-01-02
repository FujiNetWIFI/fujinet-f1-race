package look

import "testing"

// The client's engine draws no picture over the horizon, nor one whose left
// edge moves off a byte by itself: what it goes by is held here.
func TestGsPictures(t *testing.T) {
	for kind := 0; kind < GsKinds; kind++ {
		for r := 0; r < GsN; r++ {
			if kind != GsCar && r > GsThings {
				break
			}
			wi := GsWidth(kind, r)
			if wi < 0 {
				continue
			}
			p := GsPicOf(kind, wi)
			if top := GsH - r - p.H; top < GsRoad {
				t.Errorf("kind %d on row %d, %d wide, is %d lines over the horizon", kind, r, p.W, GsRoad-top)
			}
			for y := 0; y < p.H; y++ {
				if p.L[y] == p.R[y] {
					t.Errorf("kind %d, %d wide: nothing on line %d", kind, p.W, y)
				}
			}
		}
	}
	for steer := -1; steer <= 1; steer++ {
		a, b := GsOwn(steer, 0), GsOwn(steer, 1)
		n := 0
		for y := 0; y < a.H; y++ {
			if a.L[y] != b.L[y] || a.R[y] != b.R[y] {
				t.Errorf("the tyres' turn moves an edge: steer %d line %d", steer, y)
			}
			for x := 0; x < a.W; x++ {
				if p, q := a.At(x, y), b.At(x, y); p != q {
					n++
					if p >= GsBody || q >= GsBody {
						t.Errorf("the tyres' turn changes the paint: steer %d at %d, %d", steer, x, y)
					}
				}
			}
		}
		t.Logf("steer %d: the turn is %d pixels", steer, n)
	}
}
