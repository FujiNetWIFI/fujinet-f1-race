package server

import (
	"bufio"
	"net"
	"time"

	"fujif1/internal/proto"
	"fujif1/internal/track"
)

// conn is a client. What it is sent is kept inside a window: the server
// has at most proto.Window encoded bytes on their way to it that it has
// not said it has taken. The room, the table and the circuit's pieces
// wait for room in the window; the moments do not wait, they are made
// fresh when there is room and one is due.
type conn struct {
	s     *Server
	nc    net.Conn
	room  *Room
	seat  int // -1: watching
	hello proto.Hello
	heard time.Time

	// under the room's lock
	sent, taken uint8     // encoded bytes sent, and taken by the client, mod 256
	last        time.Time // of the last send
	queue       [][]byte  // frames that wait for room
	roomRev     int       // the room and the table it was last sent (-1: none)
	tableRev    int
	ack         int
	due         int // the tick its next moment is due
}

// room says whether n more bytes fit the window.
func (c *conn) fits(n int) bool { return int(c.sent-c.taken)+n <= proto.Window }

func (c *conn) write(frame []byte, now time.Time) {
	c.nc.SetWriteDeadline(now.Add(2 * time.Second))
	if _, err := c.nc.Write(frame); err != nil {
		c.nc.Close()
	}
	c.sent += uint8(len(frame))
	c.last = now
	for flight := int64(c.sent - c.taken); ; {
		most := c.s.Flight.Load()
		if flight <= most || c.s.Flight.CompareAndSwap(most, flight) {
			break
		}
	}
}

// send queues a frame that must arrive.
func (c *conn) send(typ byte, payload []byte) { c.queue = append(c.queue, proto.Frame(typ, payload)) }

// flush sends what is waiting and what is due, as far as the window lets
// it. The room's lock is held.
func (c *conn) flush(now time.Time) {
	for len(c.queue) > 0 && c.fits(len(c.queue[0])) {
		c.write(c.queue[0], now)
		c.queue = c.queue[1:]
	}
	if len(c.queue) > 0 || c.room == nil {
		return
	}
	g := c.room.g
	if c.roomRev != g.Rev {
		you := c.seat
		if you < 0 {
			you = 255
		}
		f := proto.Frame(proto.SRoom, g.Room(you, c.ack).Bytes())
		if !c.fits(len(f)) {
			return
		}
		c.write(f, now)
		c.roomRev = g.Rev
	}
	// (a client that shows the order only on the boards is spared it while
	// it drives: every change of place in the race would be a long frame)
	boards := g.Phase == proto.PhQDone || g.Phase == proto.PhResults || c.tableRev < 0
	if c.tableRev != g.TRev && (c.hello.Caps&proto.CapBoards == 0 || boards) {
		f := proto.Frame(proto.STable, g.Table().Bytes())
		if !c.fits(len(f)) {
			return
		}
		c.write(f, now)
		c.tableRev = g.TRev
	}
	if g.Tick >= c.due {
		f := proto.Frame(proto.SSnap, g.Snap(c.seat, c.hello.Cars).Bytes())
		if c.fits(len(f)) {
			c.write(f, now)
			c.due = g.Tick + 60/c.hello.Rate
		}
	}
}

// Handle serves one client until it goes.
func (s *Server) Handle(nc net.Conn) {
	c := &conn{s: s, nc: nc, seat: -1, heard: time.Now(), roomRev: -1, tableRev: -1}
	defer c.leave()
	rd := bufio.NewReader(nc)
	for {
		nc.SetReadDeadline(time.Now().Add(s.Quiet))
		raw, err := rd.ReadBytes(0)
		if err != nil {
			return
		}
		decoded, ok := proto.COBSDecode(raw[:len(raw)-1])
		if !ok {
			continue
		}
		typ, p, ok := proto.Unframe(decoded)
		if !ok {
			continue
		}
		if !c.frame(typ, p) {
			return
		}
	}
}

// locked runs f with the room's lock (or with none, before the client is
// in a room), and sends what f queued.
func (c *conn) locked(f func()) {
	if c.room != nil {
		c.room.mu.Lock()
		defer c.room.mu.Unlock()
	}
	f()
	c.flush(time.Now())
}

func (c *conn) leave() {
	c.nc.Close()
	if c.room == nil {
		return
	}
	r := c.room
	r.mu.Lock()
	delete(r.conns, c)
	if c.seat >= 0 {
		r.g.Leave(c.seat)
	}
	r.noted()
	r.mu.Unlock()
}

// frame takes one frame from the client; false ends the connection.
func (c *conn) frame(typ byte, p []byte) bool {
	now := time.Now()
	switch typ {
	case proto.CHello:
		h, ok := proto.ParseHello(p)
		if !ok || c.room != nil {
			return false
		}
		if h.Version != proto.Version {
			c.locked(func() { c.send(proto.SError, []byte{proto.ErrVersion}) })
			return false
		}
		r := c.s.Room(h.Room)
		if r == nil {
			c.locked(func() { c.send(proto.SError, []byte{proto.ErrNoRoom}) })
			return false
		}
		h.Cars, h.Rate = max(1, min(proto.Seats-1, h.Cars)), max(1, min(15, h.Rate))
		c.hello = h
		r.mu.Lock()
		if h.Flags&proto.HelloWatch == 0 {
			if c.seat = r.g.Join(h.Name); c.seat < 0 {
				r.mu.Unlock()
				c.locked(func() { c.send(proto.SError, []byte{proto.ErrFull}) })
				return false
			}
		}
		c.room, c.heard = r, now
		r.conns[c] = struct{}{}
		seat := c.seat
		if seat < 0 {
			seat = 255
		}
		c.send(proto.SWelcome, []byte{byte(seat), byte(r.g.Tick), byte(r.g.Tick >> 8)})
		c.flush(now)
		r.noted()
		r.mu.Unlock()
	case proto.CRooms:
		dev := len(p) > 0 && p[0] == 1
		c.locked(func() { // a room a frame: which of how many, then the room
			list := c.s.Rooms0(dev, c.room)
			for n, info := range list {
				id, name := make([]byte, proto.RoomLen), make([]byte, proto.TrackName)
				copy(id, info.ID)
				copy(name, info.Name)
				b := []byte{byte(n), byte(len(list))}
				c.send(proto.SRooms, append(append(append(b, id...), name...), byte(info.Humans), byte(info.Phase)))
			}
		})
	case proto.CTracks:
		first := 1
		if len(p) >= 2 {
			first = max(1, int(p[0])|int(p[1])<<8)
		}
		c.locked(func() {
			nums := c.s.Lib.Nums()
			b := []byte{byte(len(nums)), byte(len(nums) >> 8), byte(first), byte(first >> 8), 0}
			for at := first - 1; at < len(nums) && b[4] < 6; at++ {
				n := nums[at]
				t := c.s.Lib.Get(n).Track
				name := []byte("            ")
				copy(name, t.Name)
				theme := 0
				for k, have := range track.Themes {
					if have == t.Theme {
						theme = k
					}
				}
				b = append(b, byte(n), byte(n>>8), byte(t.Slices), byte(t.Slices>>8), byte(theme))
				b = append(b, name...)
				b[4]++
			}
			c.send(proto.STracks, b)
		})
	case proto.CPing:
		c.locked(func() { c.send(proto.SPong, nil) })
	case proto.CBye:
		return false
	default:
		if c.room == nil {
			return true // nothing else means anything before the hello
		}
		c.locked(func() { c.inRoom(typ, p, now) })
	}
	return true
}

// inRoom takes a frame from a client that is in a room, whose lock is held.
func (c *conn) inRoom(typ byte, p []byte, now time.Time) {
	c.heard = now
	g := c.room.g
	switch typ {
	case proto.CCredit:
		if len(p) < 1 {
			return
		}
		c.taken = p[0]
		// a quiet credit: bytes were lost on the way, and the client's
		// count is the true one if nothing of ours is on its way
		if len(p) > 1 && p[1] == 1 && now.Sub(c.last) > 500*time.Millisecond {
			c.sent = c.taken
		}
	case proto.CCar:
		if _, car, ok := proto.ParseCar(p); ok && c.seat >= 0 {
			g.Report(c.seat, car)
		}
	case proto.CAction:
		if len(p) < 5 || c.seat < 0 {
			return
		}
		if p[0] != byte(c.ack) || c.ack == 0 { // (a repeated action is not taken twice)
			if e := g.Action(c.seat, int(p[1]), int(p[2]), int(p[3])|int(p[4])<<8); e != 0 {
				c.send(proto.SError, []byte{byte(e)})
			}
		}
		c.ack, c.roomRev = int(p[0]), -1
	case proto.CTrack:
		if len(p) < 3 {
			return
		}
		blob := g.Entry.Blob
		off, n := int(p[0])|int(p[1])<<8, min(int(p[2]), proto.MaxPayload-2)
		if off > len(blob) {
			off = len(blob)
		}
		c.send(proto.STrack, append([]byte{p[0], p[1]}, blob[off:min(len(blob), off+n)]...))
	case proto.CAgain:
		c.roomRev, c.tableRev = -1, -1
	}
}

// Rooms0 is Rooms for a client that may itself be in a room whose lock it
// holds.
func (s *Server) Rooms0(dev bool, held *Room) []RoomInfo {
	s.mu.Lock()
	rooms := append([]*Room(nil), s.rooms...)
	s.mu.Unlock()
	var out []RoomInfo
	for _, r := range rooms {
		if r.Dev && !dev {
			continue
		}
		if r == held {
			out = append(out, r.infoLocked())
			continue
		}
		r.mu.Lock()
		out = append(out, r.infoLocked())
		r.mu.Unlock()
	}
	return out
}
