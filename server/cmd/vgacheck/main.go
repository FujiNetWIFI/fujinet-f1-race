// Command vgacheck holds a PC client's engine, as it runs on a PC
// (tools/msdos/engdos.c), to its model: the VGA's (src/msdos/vga,
// look/pcvga.go), or with -m cga or -m jr that of src/msdos/bit
// (look/pcbit.go). Every byte of the screen and every line's band, at the places of internal/scenes, each
// from a screen not known and from the last one, and along drives.
//
// -write ORD.BIN writes the orders, and the sums and the bands they should
// have (ORD.BIN.sum, ORD.BIN.band); -sums SUM.BIN with -bands BAND.BIN holds
// what the PC wrote to them; -time writes a drive alone, its screens not
// summed, and -times says how long each of its pictures took.
package main

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"flag"
	"fmt"
	"math/rand"
	"os"
	"sort"
	"sync"

	"fujif1/internal/look"
	"fujif1/internal/scenes"
	"fujif1/internal/track"
	"fujif1/tracks"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "vgacheck:", err)
		os.Exit(1)
	}
}

// Kinds gives a thing the picture it has on this machine, as the client
// does when the circuit has come (src/msdos/race.c).
func Kinds(t *track.Track) (out [][4]uint8) {
	words := map[string]int{}
	for _, th := range t.Things {
		code, kind := th.Kind, look.VgaStand
		switch {
		case th.Side < 0:
			code |= 0x10
		case th.Side > 0:
			code |= 0x20
		}
		switch th.Kind {
		case track.KSign:
			if _, ok := words[th.Text]; !ok {
				words[th.Text] = len(words)
			}
			kind = look.VgaSign + words[th.Text]%3
		case track.KTree:
			kind = look.VgaTree
		case track.KPost:
			kind = look.VgaPostK
		case track.KGantry:
			kind = look.VgaGantry
		case track.KArrow:
			kind = look.VgaArrow
			if th.Flip {
				kind = look.VgaArrowL
				code |= 0x40
			}
		}
		out = append(out, [4]uint8{uint8(th.Slice), uint8(th.Slice >> 8), code, uint8(kind)})
	}
	return
}

func main() {
	drive := flag.Int("drive", 300, "pictures of each drive")
	orders := flag.String("write", "", "write the orders to this file, for a PC")
	sums := flag.String("sums", "", "the sums the PC wrote for them")
	bands := flag.String("bands", "", "the bands the PC wrote for them")
	timed := flag.Bool("time", false, "only the drives, for their times")
	prof := flag.Bool("prof", false, "ask the PC where it spends its time")
	times := flag.String("times", "", "say the times in this file")
	which := flag.String("m", "vga", "the screen: vga, cga or jr")
	dump := flag.Int("dump", -1, "write this picture of a CGA's or a PCjr's as it should be too (ORD.BIN.scr)")
	flag.Parse()
	b := map[string]*look.Bit{"cga": look.BitCga, "jr": look.BitJr}[*which]
	if *sums != "" {
		compare(*orders, *sums, *bands)
		return
	}
	if *times != "" {
		tell(*times)
		return
	}
	in, err := os.Create(*orders)
	check(err)
	type sum struct {
		a, b uint16
		band [look.VgaPairs]uint8
	}
	var want []*sum
	var wg sync.WaitGroup
	room := make(chan int, 12)
	w := bufio.NewWriter(in)
	all, err := tracks.All()
	check(err)
	cur, n := -1, 0
	circuit := func(c int) {
		if c == cur {
			return
		}
		cur = c
		t := all[c]
		w.Write([]byte{'T', uint8(t.Slices), uint8(t.Slices >> 8)})
		for s := 0; s < t.Slices; s++ {
			w.WriteByte(uint8(t.Curve(s)+7) | uint8(t.Hill(s)+7)<<4)
		}
		ks := Kinds(t)
		w.WriteByte(uint8(len(ks)))
		for _, k := range ks {
			w.Write(k[:])
		}
		w.WriteByte(map[string]uint8{"dusk": 1, "desert": 2}[t.Theme])
		w.WriteByte('B')
	}
	rnd := rand.New(rand.NewSource(1))
	driving, steer, lit := false, 0, 0
	picture := func(p scenes.Place) {
		circuit(p.Track)
		order := uint8('P')
		if *timed {
			order = 'Q'
		}
		if !driving || rnd.Intn(12) == 0 { // (on a drive the car keeps its looks, but for its tyres, most of the time)
			steer, lit = rnd.Intn(3)-1, rnd.Intn(7)
		}
		turn, livery := rnd.Intn(2), n%8
		if driving {
			livery = p.Track + 3
		}
		st := &look.State{Track: all[p.Track], Me: look.Car{Slice: p.Slice, Frac: uint8(p.Frac), Lat: p.Lat, Livery: livery, Steer: steer},
			Cars: p.Cars, Speed: 100, Tick: 2 * turn, Lit: lit}
		w.Write([]byte{order, uint8(p.Slice), uint8(p.Slice >> 8), uint8(p.Frac), uint8(p.Lat), uint8([]int{4, 0, 2}[steer+1] + turn), uint8(livery), uint8(lit), uint8(len(p.Cars))})
		for _, c := range p.Cars {
			w.Write([]byte{uint8(c.Slice), uint8(c.Slice >> 8), c.Frac, uint8(c.Lat), uint8(c.Livery)})
		}
		mine := n == *dump
		n++
		if *timed {
			return
		}
		slot := new(sum)
		want = append(want, slot)
		room <- 1
		wg.Add(1)
		go func() {
			defer func() { <-room; wg.Done() }()
			add := func(lo, hi uint8) {
				slot.a = slot.a<<1 | slot.a>>15
				slot.a += uint16(lo) | uint16(hi)<<8
				slot.b += slot.a
			}
			if b != nil {
				pic := b.Picture(look.Build(b.V, st, look.BitH-1, 0))
				for y := 0; y < look.BitClip; y++ {
					clear(pic.Pix[y])
				}
				mem := pic.Bytes()
				if mine {
					check(os.WriteFile(*orders+".scr", mem, 0o644))
				}
				for n := 0; n < len(mem); n += 2 {
					add(mem[n], mem[n+1])
				}
				for n := range slot.band {
					slot.band[n] = 2
				}
				return
			}
			pic := look.VgaPicture(look.Build(look.VgaView, st, look.VgaH-1, 0))
			for y := range pic.Pix {
				for x := 0; x < look.VgaW; x += 2 {
					add(pic.Pix[y][x], pic.Pix[y][x+1])
				}
			}
			slot.band = pic.Band
		}()
	}
	for k := 0; k < look.VgaKinds; k++ { // (the model makes its pictures as they are asked for: all, before many hands ask)
		for n := range look.VgaWidths {
			look.VgaPicOf(k, n)
		}
		if b != nil {
			b.PicOf(k, 0)
		}
	}
	for s := -1; s < 2; s++ {
		look.VgaOwn(s, 0)
		look.VgaOwn(s, 1)
	}
	if *prof {
		w.WriteByte('H')
	}
	places := scenes.All(all, int(look.VgaView.Z[0]))
	if *timed {
		places = nil
	}
	for _, p := range places {
		circuit(p.Track)
		w.WriteByte('B')
		picture(p)
	}
	for _, p := range places {
		picture(p)
	}
	driving = true
	for c, t := range all {
		for _, others := range []int{0, 7} {
			at, lat := 0, 0.0
			for f := 0; f < *drive; f++ {
				step := 60 + f%50
				if *timed { // (an XT at full speed is a slice on by its next)
					step = 200 + f%80
				}
				at = (at + step) % (t.Slices * 256)
				lat += float64(rnd.Intn(9)-4) - lat/40
				p := scenes.Place{Track: c, Slice: at / 256, Frac: at & 255, Lat: int(lat)}
				for k := 0; k < others; k++ {
					o := (at + 200 + k*330 + f*(k-1) + t.Slices*256) % (t.Slices * 256)
					p.Cars = append(p.Cars, look.Car{Slice: o / 256, Frac: uint8(o), Lat: 30 - 15*k, Livery: k + 1})
				}
				picture(p)
			}
		}
	}
	check(w.Flush())
	check(in.Close())
	wg.Wait()
	var sb, bd []byte
	for _, v := range want {
		sb = append(sb, uint8(v.a), uint8(v.a>>8), uint8(v.b), uint8(v.b>>8))
		bd = append(bd, v.band[:]...)
	}
	check(os.WriteFile(*orders+".sum", sb, 0o644))
	check(os.WriteFile(*orders+".band", bd, 0o644))
}

// compare holds the sums and the bands the PC wrote to the model's (a band
// of 2: no road is on the line).
func compare(orders, sums, bands string) {
	var f [4][]byte
	for n, name := range []string{orders + ".sum", sums, orders + ".band", bands} {
		var err error
		f[n], err = os.ReadFile(name)
		check(err)
	}
	a, b, want, got := f[0], f[1], f[2], f[3]
	bad, badBands := 0, 0
	for n := 0; n < len(a)/4; n++ {
		if 8*n+4 > len(b) || !bytes.Equal(a[4*n:4*n+4], b[8*n:8*n+4]) {
			if bad++; bad < 10 {
				fmt.Printf("picture %d is wrong\n", n)
			}
		}
		for l := n * look.VgaPairs; l < (n+1)*look.VgaPairs; l++ {
			if want[l] != 2 && (l >= len(got) || got[l] != want[l]) {
				if badBands++; badBands < 10 {
					fmt.Printf("picture %d: line %d's band is wrong\n", n, l%look.VgaPairs)
				}
				break
			}
		}
	}
	fmt.Printf("on the PC: %d pictures of %d, %d wrong, %d with a wrong band\n", len(b)/8, len(a)/4, bad, badBands)
	if bad+badBands > 0 {
		os.Exit(1)
	}
}

// tell says how long a PC's pictures took.
func tell(name string) {
	b, err := os.ReadFile(name)
	check(err)
	var ms []float64
	sum := 0.0
	for n := 0; n+8 <= len(b); n += 8 {
		t := float64(binary.LittleEndian.Uint32(b[n+4:])) / 1193.182
		ms, sum = append(ms, t), sum+t
	}
	fmt.Printf("%d pictures:", len(ms))
	for n := 0; n < len(ms); n += 10 {
		t := 0.0
		for _, v := range ms[n:min(len(ms), n+10)] {
			t += v
		}
		fmt.Printf(" %.0f", t/float64(min(len(ms), n+10)-n))
	}
	sort.Float64s(ms)
	fmt.Printf("\nms a picture: %.1f in the mean, %.1f at the middle, %.1f the worst\n", sum/float64(len(ms)), ms[len(ms)/2], ms[len(ms)-1])
}
