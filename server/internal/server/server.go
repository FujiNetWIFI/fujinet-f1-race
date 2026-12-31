// Package server runs FujiNet F1 Racer's rooms and speaks the stream
// protocol (docs/PROTOCOL.md) to clients over TCP: FujiNet's N: device on
// the 8-bits.
package server

import (
	"log"
	"net"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"fujif1/internal/game"
	"fujif1/internal/library"
	"fujif1/internal/proto"
)

// RoomInfo is what the lobby and the room list show.
type RoomInfo struct {
	ID, Name string
	Humans   int
	Phase    int
}

// Server holds the rooms.
type Server struct {
	Lib      *library.Library
	OnChange func(RoomInfo) // a room's people changed (the lobby)
	Rate     int            // ticks a second: 60, but for tests that have no time to wait
	Quiet    time.Duration  // a client not heard from for this long is gone
	Flight   atomic.Int64   // the most bytes ever on their way to one client (the tests' check of the window)

	mu    sync.Mutex
	rooms []*Room
}

// Room is one race and the connections in it.
type Room struct {
	ID, Name string
	Dev      bool

	s     *Server
	mu    sync.Mutex
	g     *game.Game
	conns map[*conn]struct{}
	info  RoomInfo
}

var roomDefs = []struct {
	id, name string
	set      [][2]int
}{
	{"room1", "PIT LANE", nil},
	{"room2", "PADDOCK", [][2]int{{proto.SetLaps, 5}}},
	{"room3", "SPRINT", [][2]int{{proto.SetLaps, 2}, {proto.SetQualify, 0}}},
	{"room4", "NO BOTS", [][2]int{{proto.SetBots, 0}}},
}

// New makes a server with the public rooms and the dev rooms dev1 to dev3
// (listed only when asked for).
func New(lib *library.Library) *Server {
	s := &Server{Lib: lib, Rate: 60, Quiet: 30 * time.Second}
	add := func(id, name string, dev bool, set [][2]int) {
		r := &Room{ID: id, Name: name, Dev: dev, s: s, g: game.New(lib), conns: map[*conn]struct{}{}}
		for _, kv := range set {
			r.g.Set[kv[0]] = kv[1]
		}
		r.info = r.infoLocked()
		s.rooms = append(s.rooms, r)
	}
	for _, d := range roomDefs {
		add(d.id, d.name, false, d.set)
	}
	for _, n := range []string{"1", "2", "3"} {
		add("dev"+n, "DEV "+n, true, nil)
	}
	return s
}

func (r *Room) infoLocked() RoomInfo {
	return RoomInfo{ID: r.ID, Name: r.Name, Humans: r.g.Humans(), Phase: r.g.Phase}
}

// Room is the room with id (any case), or nil.
func (s *Server) Room(id string) *Room {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, r := range s.rooms {
		if strings.EqualFold(r.ID, id) {
			return r
		}
	}
	return nil
}

// Rooms lists the rooms (dev: the dev ones too).
func (s *Server) Rooms(dev bool) []RoomInfo {
	s.mu.Lock()
	rooms := append([]*Room(nil), s.rooms...)
	s.mu.Unlock()
	var out []RoomInfo
	for _, r := range rooms {
		if r.Dev && !dev {
			continue
		}
		r.mu.Lock()
		out = append(out, r.infoLocked())
		r.mu.Unlock()
	}
	return out
}

// Game gives f the room's race, held still.
func (r *Room) Game(f func(g *game.Game)) {
	r.mu.Lock()
	defer r.mu.Unlock()
	f(r.g)
}

// noted tells the lobby if the room's people have changed.
func (r *Room) noted() {
	if info := r.infoLocked(); info != r.info {
		r.info = info
		if r.s.OnChange != nil {
			go r.s.OnChange(info)
		}
	}
}

// Run steps the rooms that have anyone in them, Rate times a second,
// until stop closes.
func (s *Server) Run(stop <-chan struct{}) {
	tk := time.NewTicker(4 * time.Millisecond)
	defer tk.Stop()
	start, done := time.Now(), 0
	for {
		select {
		case <-stop:
			return
		case <-tk.C:
		}
		want := int(time.Since(start) * time.Duration(s.Rate) / time.Second)
		if want-done > s.Rate/2 { // we were held up: the time is lost, not made up
			done = want - 1
		}
		for ; done < want; done++ {
			s.Step()
		}
	}
}

// Step is one tick of every room that has anyone in it.
func (s *Server) Step() {
	s.mu.Lock()
	rooms := append([]*Room(nil), s.rooms...)
	s.mu.Unlock()
	now := time.Now()
	for _, r := range rooms {
		r.mu.Lock()
		if len(r.conns) > 0 {
			r.g.Step()
			for c := range r.conns {
				if now.Sub(c.heard) > s.Quiet {
					c.nc.Close() // its reader will tidy up
					continue
				}
				c.flush(now)
			}
			r.noted()
		}
		r.mu.Unlock()
	}
}

// Serve takes connections from l until it is closed.
func (s *Server) Serve(l net.Listener) error {
	for {
		nc, err := l.Accept()
		if err != nil {
			return err
		}
		go s.Handle(nc)
	}
}

func logf(format string, args ...any) { log.Printf(format, args...) }
