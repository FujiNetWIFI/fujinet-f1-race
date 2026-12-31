package main

import (
	"fujif1/internal/look"
	"fujif1/internal/track"
)

// run is the first slice of the longest run for which ok holds.
func run(t *track.Track, ok func(s int) bool) (first, length int) {
	for s := 0; s < t.Slices; s++ {
		n := 0
		for n < t.Slices && ok(s+n) {
			n++
		}
		if n > length {
			first, length = s, n
		}
	}
	return
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// car is a car `ahead` slices in front of slice s.
func car(t *track.Track, s, ahead, frac, lat, livery int) look.Car {
	at := ((s+ahead)%t.Slices + t.Slices) % t.Slices
	steer := 0
	if c := t.Curve(at); c >= 3 {
		steer = 1
	} else if c <= -3 {
		steer = -1
	}
	return look.Car{Slice: at, Frac: uint8(frac), Lat: lat, Livery: livery, Steer: steer}
}

// moments is four moments of a race on t: the grid, a straight, a bend and
// a rise (or the sharpest bend, on a flat circuit).
func moments(t *track.Track) []*look.State {
	var out []*look.State
	// the grid, two by two behind the line; we are fifth
	grid := &look.State{Track: t, Me: car(t, 0, -4, 128, 22, 0), Gear: 1, Lap: 1, Laps: 5, Place: 5, Of: 8, Lit: 3, Revs: 55}
	for n, at := range [][3]int{{-1, 128, -22}, {-2, 64, 22}, {-2, 250, -22}, {-3, 190, 22}} {
		grid.Cars = append(grid.Cars, car(t, 0, at[0], at[1], at[2], n+1))
	}
	out = append(out, grid)
	// the longest straight
	s, n := run(t, func(s int) bool { return t.Curve(s) == 0 })
	flat := &look.State{Track: t, Me: car(t, s, n/6, 40, -10, 0), Speed: 302, Gear: 4, Revs: 88, Lap: 2, Laps: 5, Place: 3, Of: 8, Time: 8345, Tick: 7}
	flat.Cars = []look.Car{car(t, flat.Me.Slice, 2, 200, 26, 1), car(t, flat.Me.Slice, 6, 0, -30, 2), car(t, flat.Me.Slice, 13, 0, 8, 3), car(t, flat.Me.Slice, 26, 0, -20, 4)}
	out = append(out, flat)
	// the sharpest bend to the right (or to the left), from just before it
	sharp, at := 0, 0
	for s := 0; s < t.Slices; s++ {
		if c := t.Curve(s); abs(c) > abs(sharp) || abs(c) == abs(sharp) && c > sharp {
			sharp, at = c, s
		}
	}
	for abs(t.Curve(at-1)) >= abs(sharp)-1 && t.Curve(at-1)*sharp > 0 {
		at--
	}
	bend := &look.State{Track: t, Me: car(t, at, -3, 0, -sharp*3, 0), Speed: 148, Gear: 2, Revs: 70, Lap: 3, Laps: 5, Place: 2, Of: 8, Time: 14790, Tick: 4}
	bend.Me.Steer = sharp / max(1, abs(sharp))
	bend.Cars = []look.Car{car(t, bend.Me.Slice, 3, 128, sharp*4, 5), car(t, bend.Me.Slice, 8, 0, -sharp*2, 6)}
	out = append(out, bend)
	// a rise ahead, or failing that the other way's sharpest bend
	s, n = run(t, func(s int) bool { return t.Hill(s) < 0 })
	if n == 0 {
		other := 0
		for k := 0; k < t.Slices; k++ {
			if c := t.Curve(k); c*sharp < 0 && abs(c) > abs(other) {
				other, s = c, k
			}
		}
		if other == 0 {
			s = at + t.Slices/2
		}
	}
	rise := &look.State{Track: t, Me: car(t, s, -5, 0, 6, 0), Speed: 236, Gear: 3, Revs: 80, Lap: 5, Laps: 5, Place: 1, Of: 8, Time: 31208, Tick: 9}
	rise.Cars = []look.Car{car(t, rise.Me.Slice, 4, 0, -18, 7), car(t, rise.Me.Slice, 10, 128, 20, 2)}
	out = append(out, rise)
	return out
}

// drive is `frames` frames of a lap begun on the grid: a car that slows
// for the bends, others around it. step is how many sixtieths a frame is.
func drive(t *track.Track, frames, fps int) []*look.State {
	var out []*look.State
	pos, speed := (t.Slices-2)*65536, 0 // 16.16 slices; 65536ths a sixtieth
	lat := 0
	others := []struct{ ahead, lat int }{{60000, 24}, {190000, -26}, {420000, 6}, {900000, -14}, {1500000, 20}}
	for f := 0; f < frames*60/fps; f++ {
		slice := pos >> 16 % t.Slices
		ahead := 0
		for k := 0; k < 12; k++ {
			ahead = max(ahead, abs(t.Curve(slice+k)))
		}
		want := 12000 - ahead*ahead*170 // 13,600 is 100 m/s
		if f < 90 {
			want = 0
		}
		if speed < want {
			speed += 30
		} else if speed > want {
			speed -= 160
		}
		speed = max(0, speed)
		pos += speed
		bend := t.Curve(slice)
		lat += (-bend*5 - lat) / 8
		if f%(60/fps) != 0 {
			continue
		}
		kmh := speed * 360 / 13600
		st := &look.State{Track: t, Speed: kmh, Gear: min(4, 1+kmh/85), Revs: 30 + kmh%85*70/85, Lap: max(1, pos>>16/t.Slices), Laps: 5,
			Place: 3, Of: 8, Time: max(0, f-90) * 100 / 60, Tick: f, Lit: min(6, f/15)}
		if f > 150 {
			st.Lit = 0
		}
		st.Me = look.Car{Slice: slice, Frac: uint8(pos >> 8), Lat: lat, Livery: 0, Steer: max(-1, min(1, bend/2))}
		for n, o := range others {
			at := pos + o.ahead - f*(40+n*25)*speed/13600
			st.Cars = append(st.Cars, look.Car{Slice: at >> 16 % t.Slices, Frac: uint8(at >> 8), Lat: o.lat, Livery: n + 1})
		}
		out = append(out, st)
	}
	return out
}
