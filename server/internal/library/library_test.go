package library

import (
	"os"
	"testing"
)

func TestPublish(t *testing.T) {
	dir := t.TempDir()
	l, err := Open(dir)
	if err != nil {
		t.Fatal(err)
	}
	if l.Count() != 3 || l.Get(1) == nil || !l.Get(1).BuiltIn {
		t.Fatalf("%d circuits to begin with", l.Count())
	}
	data, _ := os.ReadFile("../../tracks/baud-bowl.json")
	num, key, err := l.Publish(data)
	if err != nil || num != First || len(key) != 24 {
		t.Fatalf("publish: %d %q %v", num, key, err)
	}
	if _, _, err := l.Publish([]byte(`{"name":"X","points":[{"x":0,"y":0},{"x":10,"y":0},{"x":10,"y":10},{"x":0,"y":10}]}`)); err == nil {
		t.Error("a lap of forty metres was taken")
	}
	if err := l.Change(num, "wrong", data); err != ErrKey {
		t.Errorf("a wrong key: %v", err)
	}
	if err := l.Change(1, key, data); err != ErrFixed {
		t.Errorf("changing one that came with the game: %v", err)
	}
	other, _ := os.ReadFile("../../tracks/handshake-park.json")
	if err := l.Change(num, key, other); err != nil {
		t.Fatal(err)
	}
	again, err := Open(dir)
	if err != nil {
		t.Fatal(err)
	}
	if e := again.Get(num); e == nil || e.Track.Name != "HANDSHAKE PARK" || again.Count() != 4 {
		t.Errorf("after opening again: %+v", e)
	}
	if err := again.Change(num, key, data); err != nil {
		t.Errorf("the key after opening again: %v", err)
	}
}
