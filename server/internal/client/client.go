// Package client is a client of the server in Go: the tests' and the bot
// program's. It keeps the window's count as a real client must, holds the
// room, the table and the moment as they come, and can drive a car.
package client

import (
	"bufio"
	"errors"
	"fmt"
	"net"
	"time"

	"fujif1/internal/bot"
	"fujif1/internal/car"
	"fujif1/internal/proto"
	"fujif1/internal/track"
)

// Client is a connection to the server.
type Client struct {
	Seat  int // 255: watching
	Room  proto.Room
	Table proto.Table
	Snap  proto.Snap
	Track *track.Track
	Err   int // the last error the server sent

	Car    car.Car
	Driver bot.Driver
	// Garble, when set, is given every frame as it came (still encoded)
	// and may spoil it: a test's bad line.
	Garble func(frame []byte) []byte

	nc     net.Conn
	rd     *bufio.Reader
	taken  uint8 // bytes read from the server, mod 256
	since  int   // and since we last said so
	blob   []byte
	have   int
	seq    int
	phase  int
	tick   int
	steps  int
	High   int // the most bytes a frame's arrival ever left unsaid: a test's check of the window
	Frames map[byte]int
}

// Dial connects and sits down (or watches).
func Dial(addr string, h proto.Hello) (*Client, error) {
	nc, err := net.DialTimeout("tcp", addr, 5*time.Second)
	if err != nil {
		return nil, err
	}
	c := &Client{nc: nc, rd: bufio.NewReader(nc), Seat: 255, phase: -1, Frames: map[byte]int{}}
	h.Version = proto.Version
	if err := c.Send(proto.CHello, h.Bytes()); err != nil {
		return nil, err
	}
	for c.Frames[proto.SWelcome] == 0 {
		if _, err := c.Read(); err != nil {
			return nil, err
		}
		if c.Err != 0 {
			return nil, fmt.Errorf("the server says no: error %d", c.Err)
		}
	}
	return c, nil
}

func (c *Client) Close() {
	c.Send(proto.CBye, nil)
	c.nc.Close()
}

// Send sends a frame.
func (c *Client) Send(typ byte, payload []byte) error {
	_, err := c.nc.Write(proto.Frame(typ, payload))
	return err
}

// Act sends an action.
func (c *Client) Act(act, a, b int) error {
	c.seq = c.seq%255 + 1
	return c.Send(proto.CAction, []byte{byte(c.seq), byte(act), byte(a), byte(b), byte(b >> 8)})
}

// Read takes the next frame, keeps what it says, and tells the server
// what has been taken when enough has.
func (c *Client) Read() (byte, error) {
	for quiet := 0; ; {
		c.nc.SetReadDeadline(time.Now().Add(time.Second))
		raw, err := c.rd.ReadBytes(0)
		if ne, ok := err.(net.Error); ok && ne.Timeout() && quiet < 10 && len(raw) == 0 {
			// a second of nothing: bytes may have been lost on the way,
			// and the server may think we have no room. Tell it.
			quiet++
			if err := c.Send(proto.CCredit, []byte{c.taken, 1}); err != nil {
				return 0, err
			}
			continue
		}
		if err != nil {
			return 0, err
		}
		c.taken += uint8(len(raw))
		c.since += len(raw)
		c.High = max(c.High, c.since)
		if c.since >= proto.CreditEvery {
			c.since = 0
			if err := c.Send(proto.CCredit, []byte{c.taken}); err != nil {
				return 0, err
			}
		}
		if c.Garble != nil {
			raw = c.Garble(raw)
		}
		decoded, ok := proto.COBSDecode(raw[:len(raw)-1])
		if !ok {
			continue
		}
		typ, p, ok := proto.Unframe(decoded)
		if !ok {
			continue
		}
		c.Frames[typ]++
		switch typ {
		case proto.SWelcome:
			if len(p) >= 1 {
				c.Seat = int(p[0])
			}
		case proto.SError:
			if len(p) >= 1 {
				c.Err = int(p[0])
			}
		case proto.SRoom:
			if r, ok := proto.ParseRoom(p); ok {
				if r.TrackSum != c.Room.TrackSum || r.TrackLen != c.Room.TrackLen {
					c.blob, c.have, c.Track = make([]byte, r.TrackLen), 0, nil
				}
				c.Room = r
			}
		case proto.STable:
			if t, ok := proto.ParseTable(p); ok {
				c.Table = t
			}
		case proto.SSnap:
			if s, ok := proto.ParseSnap(p); ok {
				c.Snap = s
				// what we hold is not what the room now is: ask again
				if s.RoomRev != c.Room.Rev || s.TableRev != c.Table.Rev {
					c.Send(proto.CAgain, nil)
				}
			}
		case proto.STrack:
			if len(p) >= 2 {
				if off := int(p[0]) | int(p[1])<<8; off == c.have && off+len(p)-2 <= len(c.blob) {
					copy(c.blob[off:], p[2:])
					c.have += len(p) - 2
				}
			}
		}
		return typ, nil
	}
}

// Lose makes the client's count n bytes short, as if that many had been
// lost between the server and it.
func (c *Client) Lose(n int) { c.taken -= uint8(n) }

// Fetch gets the room's circuit, a piece at a time.
func (c *Client) Fetch() error {
	for c.Room.TrackLen == 0 {
		if _, err := c.Read(); err != nil {
			return err
		}
	}
	for c.Track == nil {
		if c.have >= len(c.blob) {
			s1, s2 := proto.Fletcher16(c.blob)
			if int(s1)|int(s2)<<8 != c.Room.TrackSum {
				return errors.New("the circuit's sum is wrong")
			}
			t, err := track.FromBlob(c.blob)
			if err != nil {
				return err
			}
			c.Track = t
			break
		}
		want := c.have
		if err := c.Send(proto.CTrack, []byte{byte(want), byte(want >> 8), 96}); err != nil {
			return err
		}
		for tries := 0; c.have == want; tries++ {
			if tries > 200 {
				return errors.New("no piece of the circuit came")
			}
			if _, err := c.Read(); err != nil {
				return err
			}
		}
	}
	return nil
}

// Drive takes one frame and, when it is a moment, drives the car up to
// it: the bot's hands, a step for each of the server's ticks, and a word
// to the server of where the car is. It keeps the circuit fetched.
func (c *Client) Drive() error {
	typ, err := c.Read()
	if err != nil || typ != proto.SSnap {
		return err
	}
	if c.Track == nil {
		if err := c.Fetch(); err != nil {
			return err
		}
	}
	s := c.Snap
	if s.Phase != c.phase { // a new phase: on the lamps the car is where the room puts it
		if (s.Phase == proto.PhQLights || s.Phase == proto.PhLights) && c.Seat < proto.Seats {
			c.Car = car.Car{}
			if s.Phase == proto.PhQLights {
				c.Car.Lat = int16((c.Seat*16 - 56) << 8)
			} else {
				grid := 0
				for place, row := range c.Table.Rows {
					if row.Seat == c.Seat {
						grid = place
					}
				}
				at := c.Track.Slices<<16 - (grid/2+1)<<16 - (grid%2)<<15
				c.Car.Slice, c.Car.Frac = uint16(at>>16), uint16(at)
				c.Car.Lat = int16((grid%2*2 - 1) * 22 << 8)
			}
		}
		c.phase, c.tick = s.Phase, s.Tick
	}
	ticks := (s.Tick - c.tick) & 0xFFFF
	c.tick = s.Tick
	driving := s.Phase == proto.PhQualify || s.Phase == proto.PhRace || s.Phase == proto.PhFlag
	if !driving || c.Seat >= proto.Seats || c.Room.Seats[c.Seat].Flags&proto.SeatRacing == 0 {
		return nil
	}
	var others []*car.Car
	for _, o := range s.Cars {
		others = append(others, &car.Car{Slice: uint16(o.Slice), Frac: uint16(o.Frac << 8), Lat: int16(o.Lat << 8), Speed: uint16(o.Speed)})
	}
	for n := 0; n < min(ticks, 30); n++ {
		c.Driver.Step(c.Track, &c.Car, others, s.Phase != proto.PhQualify)
		c.steps++
	}
	flags := int(c.Car.Gear)
	if c.Car.Wreck > 0 {
		flags |= proto.CarWreck
	}
	return c.Send(proto.CCar, proto.CarBytes(c.steps, proto.Car{Slice: int(c.Car.Slice), Frac: int(c.Car.Frac >> 8), Lat: int(c.Car.Lat >> 8),
		Speed: int(c.Car.Speed), Flags: flags, Steer: int(c.Car.Wheel)}))
}
