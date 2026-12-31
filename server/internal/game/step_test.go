package game

import (
	"testing"

	"fujif1/internal/library"
	"fujif1/internal/proto"
)

// The host steps through the circuits with no list: round and round, both ways.
func TestStepCircuit(t *testing.T) {
	lib, err := library.New()
	if err != nil {
		t.Fatal(err)
	}
	g := New(lib)
	g.Join("A")
	nums := lib.Nums()
	first := g.Set[proto.SetTrack]
	for n := 1; n <= len(nums); n++ {
		if e := g.Action(0, proto.ActStep, proto.SetTrack, 1); e != 0 {
			t.Fatalf("step: error %d", e)
		}
		if want := nums[n%len(nums)]; g.Set[proto.SetTrack] != want || g.Entry.Num != want {
			t.Fatalf("after %d steps on: circuit %d (entry %d), want %d", n, g.Set[proto.SetTrack], g.Entry.Num, want)
		}
	}
	if g.Set[proto.SetTrack] != first {
		t.Fatalf("round the library: circuit %d, began at %d", g.Set[proto.SetTrack], first)
	}
	g.Action(0, proto.ActStep, proto.SetTrack, 0)
	if want := nums[len(nums)-1]; g.Set[proto.SetTrack] != want {
		t.Fatalf("a step back from the first: circuit %d, want %d", g.Set[proto.SetTrack], want)
	}
	if e := g.Action(0, proto.ActStep, proto.SetLaps, 1); e != proto.ErrBadArg {
		t.Fatalf("a step of the laps: %d, want a bad argument", e)
	}
}
