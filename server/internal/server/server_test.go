package server

import (
	"net"
	"sync"
	"testing"
	"time"

	"fujif1/internal/bot"
	"fujif1/internal/client"
	"fujif1/internal/library"
	"fujif1/internal/proto"
)

// up starts a server on a port of its own, running forty times as fast
// as life.
func up(t *testing.T) (*Server, string) {
	t.Helper()
	lib, err := library.New()
	if err != nil {
		t.Fatal(err)
	}
	s := New(lib)
	s.Rate = 2400
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	stop := make(chan struct{})
	go s.Run(stop)
	go s.Serve(l)
	t.Cleanup(func() {
		close(stop)
		l.Close()
	})
	return s, l.Addr().String()
}

// A whole meeting over the wire: two players and two of the server's
// bots, a qualifying lap, the grid, two laps, the result, and back to
// the waiting room. One player's line spoils a frame in twenty, and loses
// a hundred and fifty bytes once.
func TestMeeting(t *testing.T) {
	s, addr := up(t)
	var wg sync.WaitGroup
	results := make([]proto.Table, 2)
	clients := make([]*client.Client, 2)
	for k := range clients {
		c, err := client.Dial(addr, proto.Hello{Room: "dev1", Name: []string{"ANN", "BOB"}[k], Cars: 7, Rate: 10})
		if err != nil {
			t.Fatal(err)
		}
		c.Driver = bot.Driver{Skill: []int{bot.Hard, bot.Easy}[k], Lane: 12 * k}
		clients[k] = c
	}
	if clients[0].Seat != 0 || clients[1].Seat != 1 {
		t.Fatalf("seats %d and %d", clients[0].Seat, clients[1].Seat)
	}
	count := 0
	clients[1].Garble = func(frame []byte) []byte {
		if count++; count%20 == 0 && len(frame) > 4 {
			frame = append([]byte(nil), frame...)
			frame[2] ^= 0x55
		}
		return frame
	}
	for k, c := range clients {
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer c.Close()
			started, lost := false, false
			var phases []int
			deadline := time.Now().Add(60 * time.Second)
			for time.Now().Before(deadline) {
				if err := c.Drive(); err != nil {
					t.Errorf("%d: %v", k, err)
					return
				}
				if k == 0 && !started && c.Room.Rev != 0 {
					c.Act(proto.ActSet, proto.SetLaps, 2)
					c.Act(proto.ActSet, proto.SetBots, 2)
					c.Act(proto.ActStart, 0, 0)
					started = true
				}
				if k == 1 && !lost && c.Snap.Phase == proto.PhQualify {
					c.Lose(150)
					lost = true
				}
				if len(phases) == 0 || phases[len(phases)-1] != c.Snap.Phase {
					phases = append(phases, c.Snap.Phase)
				}
				if c.Snap.Phase == proto.PhResults && c.Table.Phase == proto.PhResults {
					results[k] = c.Table
				}
				if len(phases) > 3 && c.Snap.Phase == proto.PhLobby {
					want := []int{proto.PhLobby, proto.PhQLights, proto.PhQualify, proto.PhQDone, proto.PhLights, proto.PhRace, proto.PhFlag, proto.PhResults, proto.PhLobby}
					if len(phases) != len(want) {
						t.Errorf("%d: phases %v", k, phases)
					}
					return
				}
			}
			t.Errorf("%d: not done in a minute: phases %v, room %+v", k, phases, c.Room)
		}()
	}
	wg.Wait()
	for k, table := range results {
		if len(table.Rows) != 4 {
			t.Fatalf("client %d: the result has %d rows", k, len(table.Rows))
		}
		for place, r := range table.Rows {
			if !r.Done || r.Laps != 2 || place > 0 && r.Total < table.Rows[place-1].Total {
				t.Errorf("client %d, place %d: %+v", k, place+1, r)
			}
		}
	}
	for place := range results[0].Rows {
		if results[0].Rows[place] != results[1].Rows[place] {
			t.Errorf("the two saw different results: %+v and %+v", results[0].Rows[place], results[1].Rows[place])
		}
	}
	if results[0].Rows[0].Seat == 1 {
		t.Error("the easy driver won")
	}
	if most := s.Flight.Load(); most > proto.Window {
		t.Errorf("%d bytes were on their way to a client at once", most)
	}
	for k, c := range clients {
		if c.Track == nil || c.Track.Name != "BAUD BOWL" {
			t.Errorf("client %d has no circuit", k)
		}
		t.Logf("client %d: %v", k, c.Frames)
	}
	info := s.Rooms(true)[4]
	for tries := 0; info.Humans != 0 && tries < 100; tries++ { // (their going is noticed in its own time)
		time.Sleep(10 * time.Millisecond)
		info = s.Rooms(true)[4]
	}
	if info.ID != "dev1" || info.Humans != 0 {
		t.Errorf("the room after: %+v", info)
	}
}

// A client that takes the table only on the boards gets none while it
// drives, however the order changes, and the result when the result is
// shown.
func TestBoardsOnly(t *testing.T) {
	_, addr := up(t)
	c, err := client.Dial(addr, proto.Hello{Room: "dev2", Name: "CY", Cars: 4, Rate: 8, Caps: proto.CapBoards})
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	c.Driver = bot.Driver{Skill: bot.Easy}
	started, driving, tables := false, 0, 0
	deadline := time.Now().Add(60 * time.Second)
	for time.Now().Before(deadline) {
		before := c.Frames[proto.STable]
		if err := c.Drive(); err != nil {
			t.Fatal(err)
		}
		if !started && c.Room.Rev != 0 {
			c.Act(proto.ActSet, proto.SetLaps, 1)
			c.Act(proto.ActSet, proto.SetBots, 5)
			c.Act(proto.ActSet, proto.SetQualify, 0)
			c.Act(proto.ActStart, 0, 0)
			started = true
		}
		switch c.Snap.Phase {
		case proto.PhRace, proto.PhFlag:
			driving++
			tables += c.Frames[proto.STable] - before
		case proto.PhResults:
			if c.Table.Phase == proto.PhResults && len(c.Table.Rows) == 6 {
				if driving < 20 || tables > 1 { // (one may be on its way as the race begins)
					t.Errorf("%d tables came in %d moments of the race", tables, driving)
				}
				return
			}
		}
	}
	t.Errorf("no result in a minute: phase %d, table %+v", c.Snap.Phase, c.Table)
}

// The lists, and the answers to those who cannot come in.
func TestDoor(t *testing.T) {
	_, addr := up(t)
	if _, err := client.Dial(addr, proto.Hello{Room: "nowhere", Name: "ANN", Cars: 7, Rate: 10}); err == nil {
		t.Error("a room that is not there let someone in")
	}
	var all []*client.Client
	for n := 0; n < 8; n++ {
		c, err := client.Dial(addr, proto.Hello{Room: "room4", Name: "ANN", Cars: 3, Rate: 5})
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		all = append(all, c)
	}
	if _, err := client.Dial(addr, proto.Hello{Room: "room4", Name: "IDA", Cars: 7, Rate: 10}); err == nil {
		t.Error("a ninth sat down")
	}
	w, err := client.Dial(addr, proto.Hello{Room: "room4", Name: "IDA", Flags: proto.HelloWatch, Cars: 7, Rate: 10})
	if err != nil || w.Seat != 255 {
		t.Fatalf("the watcher: %v, seat %d", err, w.Seat)
	}
	defer w.Close()
	for w.Frames[proto.SRoom] == 0 {
		if _, err := w.Read(); err != nil {
			t.Fatal(err)
		}
	}
	for n, seat := range w.Room.Seats {
		if seat.Flags&proto.SeatUsed == 0 || seat.Name != "ANN" || (seat.Flags&proto.SeatHost != 0) != (n == 0) {
			t.Errorf("seat %d: %+v", n, seat)
		}
	}
	if e := all[3].Act(proto.ActStart, 0, 0); e != nil {
		t.Fatal(e)
	}
	for all[3].Err == 0 {
		if _, err := all[3].Read(); err != nil {
			t.Fatal(err)
		}
	}
	if all[3].Err != proto.ErrNotHost {
		t.Errorf("a guest's start: error %d", all[3].Err)
	}
}
