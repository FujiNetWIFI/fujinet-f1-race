// Package proto is the stream protocol between FujiNet F1 Racer's server
// and its clients (docs/PROTOCOL.md): the constants, and the frames'
// payloads as the server and the test client build and read them.
package proto

const (
	Version     = 1
	MaxPayload  = 125 // of a decoded frame's 128 bytes
	Window      = 192 // encoded bytes the server keeps in flight to a client
	CreditEvery = 48  // a client says what it has taken at least this often
	Seats       = 8
	NameLen     = 8
	RoomLen     = 8
	TrackName   = 12
	TextLen     = 6 // a sign's letters
)

// Frames from a client.
const (
	CHello  = 'H' // sit down in a room
	CRooms  = 'T' // list the rooms
	CTracks = 'L' // list the circuits
	CAction = 'A' // a setting, the start
	CCar    = 'S' // where my car is
	CTrack  = 'M' // send me a piece of the circuit
	CAgain  = 'R' // send the room and the table again
	CCredit = 'C' // what I have taken
	CPing   = 'P'
	CBye    = 'B'
)

// Frames from the server.
const (
	SWelcome = 'h'
	SError   = 'e'
	SRooms   = 't'
	STracks  = 'l'
	SRoom    = 'r' // the room: phase, settings, who sits where
	STable   = 'q' // the order: qualifying's or the race's
	STrack   = 'm' // a piece of the circuit
	SSnap    = 'g' // the moment: the lamps, the clock, the other cars
	SPong    = 'p'
)

// A room's phases.
const (
	PhLobby   = iota // the waiting room
	PhQLights        // qualifying: the lamps
	PhQualify        // the qualifying lap
	PhQDone          // its times are shown
	PhLights         // the race: the lamps
	PhRace
	PhFlag    // the winner is home; the rest finish their lap
	PhResults // the result is shown
)

// The settings, in the order ActSet numbers them.
const (
	SetTrack   = iota // the circuit's number in the library
	SetLaps           // 1 to 20
	SetBots           // 0 to 7
	SetSkill          // 0 to 2
	SetQualify        // 0 or 1
	NSettings
)

// Actions.
const (
	ActSet   = 1 // args: which setting, its new value (16 bits)
	ActStart = 2 // the host starts
	ActStep  = 3 // args: which setting, 1 (the next) or 0 (the one before): for a client with no list to pick from
)

// Errors.
const (
	ErrVersion = 1
	ErrNoRoom  = 2
	ErrFull    = 3
	ErrNotHost = 4
	ErrBadArg  = 5
	ErrNoTrack = 6
)

// A seat's flags in SRoom.
const (
	SeatUsed   = 1
	SeatBot    = 2
	SeatRacing = 4 // in this race (one who came late waits for the next)
	SeatHost   = 8
)

// A car's flags, in CCar and in SSnap.
const (
	CarGear  = 3 // the gear, 0 to 3
	CarBrake = 4
	CarWreck = 8
	CarOff   = 16
)

// Hello flags and caps.
const (
	HelloWatch = 1 // do not seat me

	CapWindow = 1 // I hold only a piece of the circuit at a time
	CapBoards = 2 // send me the table only when it is shown (qualifying's times, the result), or when I ask
)

// The platforms, for the server's count of who plays on what.
const (
	PlatTest = iota
	PlatAtari
	PlatAtari5200
	PlatAtari2600
	PlatAtari7800
	PlatApple2
	PlatApple2GS
	PlatAdam
	PlatColeco
	PlatMSX
	PlatCoCo
	PlatMSDOS
	PlatIntv
	PlatH89
	PlatAstrocade
	PlatChannelF
	PlatStudio2
	PlatArcadia
	PlatO2
	PlatNES
	PlatSMS
	PlatZX
	PlatOSI
	NPlats
)

func put16(b []byte, v int) []byte { return append(b, byte(v), byte(v>>8)) }
func get16(b []byte) int           { return int(b[0]) | int(b[1])<<8 }

func padded(s string, n int) []byte {
	out := make([]byte, n)
	copy(out, s)
	return out
}

func text(b []byte) string {
	for len(b) > 0 && (b[len(b)-1] == 0 || b[len(b)-1] == ' ') {
		b = b[:len(b)-1]
	}
	return string(b)
}

// Hello is a client's first frame.
type Hello struct {
	Version  int
	Flags    int
	Room     string
	Name     string
	Platform int
	Caps     int
	Cars     int // how many other cars a snapshot may hold (1 to 7)
	Rate     int // snapshots a second it wants (1 to 15)
}

func (h Hello) Bytes() []byte {
	b := []byte{byte(h.Version), byte(h.Flags)}
	b = append(b, padded(h.Room, RoomLen)...)
	b = append(b, padded(h.Name, NameLen)...)
	return append(b, byte(h.Platform), byte(h.Caps), byte(h.Cars), byte(h.Rate))
}

func ParseHello(b []byte) (h Hello, ok bool) {
	if len(b) < 2+RoomLen+NameLen+4 {
		return h, false
	}
	h.Version, h.Flags = int(b[0]), int(b[1])
	h.Room, h.Name = text(b[2:2+RoomLen]), text(b[2+RoomLen:2+RoomLen+NameLen])
	rest := b[2+RoomLen+NameLen:]
	h.Platform, h.Caps, h.Cars, h.Rate = int(rest[0]), int(rest[1]), int(rest[2]), int(rest[3])
	return h, true
}

// Car is where a car is, as CCar says it and as SSnap passes it on.
type Car struct {
	Seat  int
	Slice int
	Frac  int // the top eight bits of the car's fraction
	Lat   int // -127 to 127, 64 the road's edge
	Speed int // CCar: the car's own; SSnap: to the nearest 64
	Flags int
	Steer int // the wheel, -32 to 32
}

// CarBytes is CCar's payload: the client's own count of steps, then the car.
func CarBytes(step int, c Car) []byte {
	b := put16(nil, step)
	b = put16(b, c.Slice)
	b = append(b, byte(c.Frac), byte(int8(c.Lat)))
	b = put16(b, c.Speed)
	return append(b, byte(c.Flags), byte(int8(c.Steer)))
}

func ParseCar(b []byte) (step int, c Car, ok bool) {
	if len(b) < 10 {
		return 0, c, false
	}
	step = get16(b)
	c.Slice, c.Frac, c.Lat, c.Speed = get16(b[2:]), int(b[4]), int(int8(b[5])), get16(b[6:])
	c.Flags, c.Steer = int(b[8]), int(int8(b[9]))
	return step, c, true
}

// Room is SRoom's payload.
type Room struct {
	Rev      int // changes whenever anything here does
	Phase    int
	You      int // the seat of the client this was sent to (255: watching)
	Ack      int // the last action of that client's that was taken
	Set      [NSettings]int
	TrackLen int // the circuit's bytes, and their sum
	TrackSum int
	Seats    [Seats]struct {
		Flags int
		Name  string
	}
}

func (r Room) Bytes() []byte {
	b := []byte{byte(r.Rev), byte(r.Phase), byte(r.You), byte(r.Ack)}
	for _, v := range r.Set {
		b = put16(b, v)
	}
	b = put16(b, r.TrackLen)
	b = put16(b, r.TrackSum)
	for _, s := range r.Seats {
		b = append(b, byte(s.Flags))
		b = append(b, padded(s.Name, NameLen)...)
	}
	return b
}

func ParseRoom(b []byte) (r Room, ok bool) {
	if len(b) < 4+2*NSettings+4+Seats*(1+NameLen) {
		return r, false
	}
	r.Rev, r.Phase, r.You, r.Ack = int(b[0]), int(b[1]), int(b[2]), int(b[3])
	b = b[4:]
	for n := range r.Set {
		r.Set[n] = get16(b[2*n:])
	}
	b = b[2*NSettings:]
	r.TrackLen, r.TrackSum = get16(b), get16(b[2:])
	b = b[4:]
	for n := range r.Seats {
		r.Seats[n].Flags, r.Seats[n].Name = int(b[0]), text(b[1:1+NameLen])
		b = b[1+NameLen:]
	}
	return r, true
}

// Row is a line of the table: a seat, in order of place.
type Row struct {
	Seat  int
	Laps  int
	Done  bool
	Best  int // hundredths of a second; 0: no lap yet
	Total int // qualifying: the lap; the race: the whole of it, once done
}

// Table is STable's payload.
type Table struct {
	Rev   int
	Phase int // the phase it is the order of
	Rows  []Row
}

func (t Table) Bytes() []byte {
	b := []byte{byte(t.Rev), byte(t.Phase), byte(len(t.Rows))}
	for _, r := range t.Rows {
		flags := r.Seat
		if r.Done {
			flags |= 0x80
		}
		b = append(b, byte(flags), byte(r.Laps), byte(r.Best), byte(r.Best>>8), byte(r.Best>>16), byte(r.Total), byte(r.Total>>8), byte(r.Total>>16))
	}
	return b
}

func ParseTable(b []byte) (t Table, ok bool) {
	if len(b) < 3 || len(b) < 3+8*int(b[2]) {
		return t, false
	}
	t.Rev, t.Phase = int(b[0]), int(b[1])
	for n := 0; n < int(b[2]); n++ {
		r := b[3+8*n:]
		t.Rows = append(t.Rows, Row{Seat: int(r[0] & 0x7F), Done: r[0]&0x80 != 0, Laps: int(r[1]),
			Best: int(r[2]) | int(r[3])<<8 | int(r[4])<<16, Total: int(r[5]) | int(r[6])<<8 | int(r[7])<<16})
	}
	return t, true
}

// Snap is SSnap's payload: a moment.
type Snap struct {
	Tick     int // the server's count of sixtieths, low sixteen bits
	Phase    int
	Lamps    int // 0 dark, 1 to 5 red, 6 green
	Green    int // sixtieths until the lamps go green (0xFFFF: not counting)
	Clock    int // this client's clock, hundredths of a second
	Place    int // 1 to 8; 0: not in the race
	Laps     int // laps this client has done
	RoomRev  int // the room and the table as they now are: ask again if yours differ
	TableRev int
	Cars     []Car // the others, nearest first
}

func (s Snap) Bytes() []byte {
	b := put16(nil, s.Tick)
	b = append(b, byte(s.Phase<<4|s.Lamps))
	b = put16(b, s.Green)
	b = append(b, byte(s.Clock), byte(s.Clock>>8), byte(s.Clock>>16), byte(s.Place), byte(s.Laps), byte(s.RoomRev), byte(s.TableRev), byte(len(s.Cars)))
	for _, c := range s.Cars {
		b = append(b, byte(c.Seat|c.Flags<<3))
		b = put16(b, c.Slice)
		b = append(b, byte(c.Frac), byte(int8(c.Lat)), byte(c.Speed>>6), byte(int8(c.Steer)))
	}
	return b
}

func ParseSnap(b []byte) (s Snap, ok bool) {
	if len(b) < 13 || len(b) < 13+7*int(b[12]) {
		return s, false
	}
	s.Tick, s.Phase, s.Lamps, s.Green = get16(b), int(b[2]>>4), int(b[2]&15), get16(b[3:])
	s.Clock = int(b[5]) | int(b[6])<<8 | int(b[7])<<16
	s.Place, s.Laps, s.RoomRev, s.TableRev = int(b[8]), int(b[9]), int(b[10]), int(b[11])
	for n := 0; n < int(b[12]); n++ {
		c := b[13+7*n:]
		s.Cars = append(s.Cars, Car{Seat: int(c[0] & 7), Flags: int(c[0] >> 3), Slice: get16(c[1:]), Frac: int(c[3]),
			Lat: int(int8(c[4])), Speed: int(c[5]) << 6, Steer: int(int8(c[6]))})
	}
	return s, true
}
