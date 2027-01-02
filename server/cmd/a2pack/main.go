// a2pack makes an Apple II program's file (tools/a2loader loads it) of the
// pieces the linker left. The screens' code runs where the picture's pages
// are, and is unpacked there again after every race (src/apple2/start.s), so
// it is kept packed: the first 4K of it in the language card's other bank,
// the rest at the end of the main piece.
//
//	a2pack -lbl FILE -main FILE -lc FILE -ui FILE -o FILE [FILE@ADDR ...]
//
// The others are for auxiliary memory. The file: sixteen bytes (how many
// of those there are, and a page and a count of pages for each), those, the
// main piece ($6000), the card's other 4K, the card.
package main

import (
	"bufio"
	"flag"
	"fmt"
	"os"
	"strconv"
	"strings"
)

const (
	mainAt, mainSize = 0x6000, 0x5800
	lc1Size, lcSize  = 0x1000, 0x3000
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "a2pack:", err)
		os.Exit(1)
	}
}

// bits is a stream of bits among its bytes: each eight are in a byte that
// comes where the first of them is wanted.
type bits struct {
	out []byte
	at  int
	n   int
}

func (b *bits) bit(v int) {
	if b.n == 0 {
		b.at, b.n = len(b.out), 8
		b.out = append(b.out, 0)
	}
	b.n--
	b.out[b.at] |= byte(v << b.n)
}

func (b *bits) gamma(v int) {
	top := 0
	for v>>(top+1) != 0 {
		top++
	}
	for i := top - 1; i >= 0; i-- {
		b.bit(1)
		b.bit(v >> i & 1)
	}
	b.bit(0)
}

func gammaCost(v int) int {
	n := 1
	for v > 1 {
		v >>= 1
		n += 2
	}
	return n
}

// pack is start.s's packing: the least of it that is found looking at every
// place and every length, a last place known for each.
func pack(in []byte) []byte {
	type node struct {
		cost, off  int // (to here; the last place copied from)
		from, kind int // kind: 0 bytes as they are, 1 a copy from the last place, 2 from a new one
		afterLit   bool
		used       bool
	}
	const inf = 1 << 30
	n := len(in)
	// two states a byte: after bytes as they are, after a copy
	st := make([][2]node, n+1)
	for i := range st {
		st[i][0].cost, st[i][1].cost = inf, inf
	}
	st[0][1] = node{cost: -1, off: 0, used: true} // (the first bytes' bit is not written)
	for i := 0; i < n; i++ {
		if a := st[i][1]; a.cost < inf { // bytes as they are, after a copy
			for l := 1; i+l <= n && l <= 512; l++ {
				c := a.cost + 1 + gammaCost(l) + 8*l
				if c < st[i+l][0].cost {
					st[i+l][0] = node{cost: c, off: a.off, from: i, kind: 0}
				}
			}
		}
		if i == 0 {
			continue
		}
		for s := 0; s < 2; s++ {
			a := st[i][s]
			if a.cost >= inf {
				continue
			}
			if s == 0 && a.off > 0 && i-a.off >= 0 { // from the last place
				for l := 1; i+l <= n && in[i+l-1] == in[i+l-1-a.off]; l++ {
					c := a.cost + 1 + gammaCost(l)
					if c < st[i+l][1].cost {
						st[i+l][1] = node{cost: c, off: a.off, from: i, kind: 1, afterLit: true}
					}
				}
			}
		}
		best := 0
		if st[i][1].cost < st[i][0].cost {
			best = 1
		}
		a := st[i][best]
		if a.cost >= inf {
			continue
		}
		longest := 1
		for off := 1; off <= i && off <= 255*256; off++ { // the nearest place for each length
			l := 0
			for i+l < n && in[i+l] == in[i+l-off] {
				l++
			}
			for ; longest < l; longest++ {
				k := longest + 1
				c := a.cost + 1 + gammaCost((off-1)>>8+1) + 8 + gammaCost(k-1)
				if c < st[i+k][1].cost {
					st[i+k][1] = node{cost: c, off: off, from: i, kind: 2, afterLit: best == 0}
				}
			}
			// (a shorter copy from a nearer place is found before; one of the same length is never cheaper)
		}
	}
	type step struct {
		kind, from, to, off int
	}
	var steps []step
	for i, s := n, 0; i > 0; {
		if len(steps) == 0 && st[n][1].cost < st[n][0].cost {
			s = 1
		}
		a := st[i][s]
		steps = append(steps, step{a.kind, a.from, i, a.off})
		switch {
		case a.kind == 0:
			s = 1
		case a.afterLit:
			s = 0
		default:
			s = 1
		}
		i = a.from
	}
	b := &bits{}
	for k := len(steps) - 1; k >= 0; k-- {
		s := steps[k]
		first := k == len(steps)-1
		switch s.kind {
		case 0:
			if !first {
				b.bit(0)
			}
			b.gamma(s.to - s.from)
			b.out = append(b.out, in[s.from:s.to]...)
		case 1:
			b.bit(0)
			b.gamma(s.to - s.from)
		case 2:
			b.bit(1)
			b.gamma((s.off-1)>>8 + 1)
			b.out = append(b.out, byte(s.off-1))
			b.gamma(s.to - s.from - 1)
		}
	}
	b.bit(1)
	b.gamma(256)
	return b.out
}

// unpack is start.s's.
func unpack(in []byte) (out []byte) {
	at, have, n := 0, 0, 0
	bit := func() int {
		if n == 0 {
			have, n = int(in[at]), 8
			at++
		}
		n--
		return have >> n & 1
	}
	gamma := func() int {
		v := 1
		for bit() == 1 {
			v = v<<1 | bit()
		}
		return v
	}
	off := 0
	copyOf := func(l int) {
		for ; l > 0; l-- {
			out = append(out, out[len(out)-off])
		}
	}
	for {
		for l := gamma(); l > 0; l-- {
			out = append(out, in[at])
			at++
		}
		next := bit()
		if next == 0 {
			copyOf(gamma())
			next = bit()
		}
		for next == 1 {
			p := gamma()
			if p == 256 {
				return
			}
			off = (p-1)<<8 + int(in[at]) + 1
			at++
			copyOf(gamma() + 1)
			next = bit()
		}
	}
}

func main() {
	lbl := flag.String("lbl", "", "the linker's labels")
	mainF := flag.String("main", "", "the main piece")
	lcF := flag.String("lc", "", "the language card's")
	uiF := flag.String("ui", "", "the screens' code")
	out := flag.String("o", "", "the program")
	flag.Parse()
	at := map[string]int{}
	f, err := os.Open(*lbl)
	check(err)
	for sc := bufio.NewScanner(f); sc.Scan(); {
		if w := strings.Fields(sc.Text()); len(w) == 3 {
			v, err := strconv.ParseUint(w[1], 16, 32)
			check(err)
			at[strings.TrimPrefix(w[2], ".")] = int(v)
		}
	}
	read := func(name string, size int) []byte {
		b, err := os.ReadFile(name)
		check(err)
		if size > 0 && len(b) != size {
			check(fmt.Errorf("%s is %d bytes, not %d", name, len(b), size))
		}
		return b
	}
	mn, lc, ui := read(*mainF, mainSize), read(*lcF, lcSize), read(*uiF, 0)
	pk := pack(ui)
	if string(unpack(pk)) != string(ui) {
		check(fmt.Errorf("what is packed is not what comes out"))
	}
	lc1 := make([]byte, lc1Size)
	rest := pk[min(len(pk), copy(lc1, pk)):]
	end := at["__MAIN_LAST__"]
	where := mainAt + mainSize - len(rest)
	if end == 0 || end > where {
		check(fmt.Errorf("the main piece ends at $%04X, and the screens' code packed (%d bytes) needs from $%04X", end, len(pk), where))
	}
	copy(mn[where-mainAt:], rest)
	r, ok := at["ui_rest"]
	if !ok {
		check(fmt.Errorf("there is no ui_rest"))
	}
	mn[r-mainAt], mn[r-mainAt+1] = byte(where), byte(where>>8)
	head := make([]byte, 16)
	var aux []byte
	for _, arg := range flag.Args() {
		name, a, _ := strings.Cut(arg, "@")
		to, err := strconv.ParseUint(a, 0, 16)
		check(err)
		b := read(name, 0)
		for len(b)&255 != 0 {
			b = append(b, 0)
		}
		if to&255 != 0 || head[0] == 7 {
			check(fmt.Errorf("%s", arg))
		}
		head[1+2*head[0]], head[2+2*head[0]] = byte(to>>8), byte(len(b)>>8)
		head[0]++
		aux = append(aux, b...)
	}
	var all []byte
	for _, b := range [][]byte{head, aux, mn, lc1, lc} {
		all = append(all, b...)
	}
	check(os.WriteFile(*out, all, 0o644))
	fmt.Printf("%s: %d bytes; the screens' code %d, packed %d; main memory has %d bytes left\n", *out, len(all), len(ui), len(pk), where-end)
}
