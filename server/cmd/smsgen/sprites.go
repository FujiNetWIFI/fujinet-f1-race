package main

// The sprites: the player's car and the things beside the road, whose
// tiles are in the chip's memory all race; the other cars', which are
// loaded into an area of tiles as a car comes to need them, and are in the
// image four times over, a slot's colours in each; and what the program
// reads to put a picture on the screen.

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fujif1/internal/look"
	"fujif1/internal/track"
)

// The sprites' colours: 0 is clear.
const (
	sBlack = 1 + iota
	sDark
	sWhite
	sRed
	sLeaf
	sOwnBody
	sOwnWing
	sSlot // a slot's body, then its second colour: two for each of four
)

func sprInk(cl uint8, body, wing uint8) uint8 {
	switch cl {
	case look.CNone:
		return 0
	case look.CTyre:
		return sBlack
	case look.CDark:
		return sDark
	case look.CLine:
		return sWhite
	case look.CLight:
		return sRed
	case look.CLeaf:
		return sLeaf
	case look.CBody:
		return body
	case look.CWing:
		return wing
	}
	panic(fmt.Sprint("no sprite colour for class ", cl))
}

// cellTiles is a cell's two tiles.
func cellTiles(c *look.SmsCell, body, wing uint8) (out []byte) {
	for half := 0; half < 2; half++ {
		var t tile
		for y := 0; y < 8; y++ {
			for x := 0; x < 8; x++ {
				t[y*8+x] = sprInk(c.At(x, half*8+y), body, wing)
			}
		}
		p := planes(t)
		out = append(out, p[:]...)
	}
	return
}

// spriteGen writes the sprites' files; it returns what race.inc wants.
func spriteGen(out, head string) map[string]int {
	var art []byte // the tiles from T_OWN on: the player's car, then (at T_THINGS) the things
	var tab table
	var recs []int      // the pictures' records, one after another
	at := map[int]int{} // a picture's record: kind*32 + width
	// a record: the picture's width; then (where its address points) its
	// rows, its sprites, each row's sprites; then every sprite, a row after
	// another: how far right of the picture's left edge it is and its tile
	// (for a car: its place in the slot's area)
	record := func(p *look.SmsPic, w int, tileAt func(n int) int) (cells []look.SmsCell) {
		rows := look.SmsCells(p, 64, 100, 0, 0, 0) // (all of it on the screen)
		n := 0
		for _, row := range rows {
			n += len(row)
		}
		recs = append(recs, w, len(rows), n)
		for _, row := range rows {
			recs = append(recs, len(row))
		}
		for _, row := range rows {
			for k := range row {
				if row[k].X-64 > 30 {
					check(fmt.Errorf("a sprite %d to the right of its picture's edge (src/sms/sprites.asm: all of a picture is on the screen when its edge is left of 225)", row[k].X-64))
				}
				recs = append(recs, row[k].X-64, tileAt(len(cells)))
				cells = append(cells, row[k])
			}
		}
		return
	}
	// the player's car: straight, right, left; and its eight sprites as
	// they go into the table: their lines (the chip is told the line
	// before), then each one's place and tile
	var ownSAT []int
	for n, steer := range []int{0, 1, -1} {
		cells := look.SmsCells(look.SmsOwn(steer), look.SmsOwnX, look.SmsOwnFoot, 0, 0, -1)
		var ys, xs []int
		k := 0
		for _, row := range cells {
			for _, c := range row {
				ys = append(ys, c.Y-1)
				xs = append(xs, c.X, tOwn+16*n+2*k)
				k++
			}
		}
		if k != 8 || (look.SmsOwnFoot+1)%8 != 0 {
			check(fmt.Errorf("the player's car: %d sprites, its foot on line %d (src/sms/sprites.asm has eight, in four whole bands)", k, look.SmsOwnFoot))
		}
		ownSAT = append(append(ownSAT, ys...), xs...)
		for _, c := range record(look.SmsOwn(steer), look.SmsOwn(steer).W, func(k int) int { return tOwn + 16*n + 2*k }) {
			art = append(art, cellTiles(&c, sOwnBody, sOwnWing)...)
		}
		art = append(art, make([]byte, (n+1)*16*32-len(art))...)
	}
	if len(art) != (tArea-tOwn)*32 {
		check(fmt.Errorf("the player's car is %d bytes of tiles", len(art)))
	}
	// the things
	var things []byte
	for _, kind := range []int{look.A7Sign, look.A7Tree, look.A7Post, look.A7Arrow, look.A7ArrowL} {
		for wi := range look.AtWidths {
			p := look.SmsPicOf(kind, wi)
			used := false
			for r := 0; r < look.SmsN; r++ {
				used = used || look.SmsWidth(kind, r) == wi
			}
			if p == nil || !used {
				continue
			}
			at[kind*32+wi] = len(recs) + 1
			base := tThings + len(things)/32
			for _, c := range record(p, look.AtWidths[wi], func(k int) int { return base + 2*k }) {
				things = append(things, cellTiles(&c, 0, 0)...)
			}
		}
	}
	if len(things) > (tSprites-tThings)*32 {
		check(fmt.Errorf("the things are %d tiles: %d is the room", len(things)/32, tSprites-tThings))
	}
	fmt.Printf("sms: the things' tiles: %d of %d\n", len(things)/32, tSprites-tThings)
	// the cars: the records once, the tiles a slot at a time
	var cars [4][]byte
	var carAt, carCells []int
	most := 0
	for wi := range look.AtWidths {
		p := look.SmsPicOf(look.A7Car, wi)
		at[look.A7Car*32+wi] = len(recs) + 1
		cells := record(p, look.AtWidths[wi], func(k int) int { return 2 * k })
		most = max(most, len(cells))
		carAt = append(carAt, len(cars[0])&255, len(cars[0])>>8)
		carCells = append(carCells, len(cells))
		for s := range cars {
			for _, c := range cells {
				cars[s] = append(cars[s], cellTiles(&c, uint8(sSlot+2*s), uint8(sSlot+2*s+1))...)
			}
		}
	}
	if most > 8 {
		check(fmt.Errorf("a car of %d cells: an area has 8", most))
	}
	check(os.WriteFile(filepath.Join(out, "sprown.bin"), art, 0o644))
	check(os.WriteFile(filepath.Join(out, "sprthings.bin"), things, 0o644))
	var all []byte
	for s := range cars {
		all = append(all, cars[s]...)
	}
	check(os.WriteFile(filepath.Join(out, "sprcars.bin"), all, 0o644))

	tab.bytes("sp_recs", recs)
	tab.bytes("sp_ownsat", ownSAT)
	v := look.SmsView
	// a car: its width on each row ($FF: too small), the widths, each
	// width's record, and half the road's width on each row; and the last
	// row a car is drawn on
	var wide, w, hw []int
	carRow := -1
	for r := 0; r < look.SmsN; r++ {
		wide = append(wide, look.SmsWidth(look.A7Car, r)&255)
		hw = append(hw, int(v.HW[r]>>8))
		if look.SmsWidth(look.A7Car, r) >= 0 {
			carRow = r
		}
	}
	if carRow < 6 || carRow >= look.SmsN-1 || int(v.Z[carRow+1])-int(v.Z[carRow]) < 256 || int(v.Z[carRow]) < 1536 {
		check(fmt.Errorf("the last row a car is drawn on is %d (src/sms/sprites.asm: a far row, and not the last)", carRow))
	}
	tab.bytes("sp_wide", wide)
	for _, x := range look.AtWidths {
		w = append(w, x)
	}
	tab.bytes("sp_w", w)
	tab.bytes("sp_hw", hw)
	var carRec strings.Builder
	carRec.WriteString("        PUBLIC  car_rec, th_big\ncar_rec:\n")
	for wi := range look.AtWidths {
		fmt.Fprintf(&carRec, "        defw    sp_recs+%d\n", at[look.A7Car*32+wi])
	}
	// The things: for a kind and a side (the sign, the tree, the post, the
	// arrow, the arrow that points left; right, then left), two pages: on
	// each row the record of its picture there (0: too small) and where its
	// left edge is from the road's middle, the screen's middle being 128:
	// 98 or 124 sixty-fourths of the half width (a tree's) less half its
	// own width.
	carRec.WriteString("th_big:\n")
	for _, th := range []struct {
		kind int
		k    uint8
	}{{look.A7Sign, track.KSign}, {look.A7Tree, track.KTree}, {look.A7Post, track.KPost}, {look.A7Arrow, track.KArrow}, {look.A7ArrowL, track.KArrow}} {
		for _, side := range []int{1, -1} {
			for r := 0; r < 128; r++ {
				wi := -1
				if r < look.SmsN {
					wi = look.SmsWidth(th.kind, r)
				}
				if wi < 0 {
					carRec.WriteString("        defw    0,0\n")
					continue
				}
				x := look.SmsW/2 + (side*track.ThingLat(th.k)*int(v.HW[r]>>8))>>6 - look.AtWidths[wi]/2
				fmt.Fprintf(&carRec, "        defw    sp_recs+%d,$%04X\n", at[th.kind*32+wi], x&0xFFFF)
			}
		}
	}
	// the far rows (87 and up), by the top byte of a distance: the first
	// row whose distance's top byte is that or more (the program looks on
	// from there: a row or two at the most)
	var zfar []int
	for hi := 0; hi <= int(v.Z[look.SmsN-1])>>8; hi++ {
		r := 87
		for r < look.SmsN-1 && int(v.Z[r])>>8 < hi {
			r++
		}
		zfar = append(zfar, r)
	}
	tab.bytes("sp_zfar", zfar)
	tab.bytes("car_at", carAt)
	tab.bytes("car_cells", carCells)
	text := head + tab.file("SPRB") + carRec.String() +
		"        PUBLIC  spr_own, spr_things, spr_cars\n        SECTION RDATA\nspr_own:\n        BINARY  \"sprown.bin\"\nspr_things:\n        BINARY  \"sprthings.bin\"\n" +
		"        SECTION CARS\nspr_cars:\n        BINARY  \"sprcars.bin\"\n"
	check(os.WriteFile(filepath.Join(out, "sprites.asm"), []byte(text), 0o644))
	return map[string]int{"SPR_THINGS_LEN": len(things), "CAR_SLOT_LEN": len(cars[0]), "Z_NEAR": int(v.Z[0]), "Z_THINGS": int(v.Z[look.SmsThings]),
		"Z_FAR": int(v.Z[look.SmsN-1]), "Z_87": int(v.Z[87]), "Z_CAR": int(v.Z[carRow]), "OWN_FOOT": look.SmsOwnFoot, "OWN_BAND": (look.SmsOwnFoot + 1 - 32) >> 3, "OWN_X": look.SmsOwnX}
}
