package look

import (
	"fmt"
	"image"
	"math/bits"
	"os"
	"path/filepath"

	"fujif1/internal/road"
)

// The machines whose screen is characters from a ROM: the Heathkit H89's
// terminal and the Ohio Scientific Challenger 1P. The picture is made in
// dots, and each cell is given the character nearest what it should show.
//
// Neither ROM is in this repository: the pictures are made on a machine
// that has them (where the FujiNet Go desktops keep theirs, or the files
// $H19_FONT and $OSI_CHARROM name). Without one, that preset is left out.

// glyph is a character as dots: up to sixteen rows of eight, bit 7 the
// left one.
type glyph struct {
	code uint8
	rev  bool // shown in reverse video
	rows [16]uint8
}

// charset is the characters a picture may be made of, and all of them for
// the words.
type charset struct {
	w, h   int
	pick   []glyph
	letter [256][16]uint8
}

// A dot of the picture wanted.
const (
	dotDark = iota
	dotLit
	dotTint // the ground: a fine checker, where the machine has one
)

// fit is the glyph of cs.pick nearest each cell of a picture of cols by
// rows cells in dots.
func (cs *charset) fit(dots []uint8, cols, rows int) []glyph {
	out := make([]glyph, cols*rows)
	for cy := 0; cy < rows; cy++ {
		for cx := 0; cx < cols; cx++ {
			var want [16]uint8
			for j := 0; j < cs.h; j++ {
				for i := 0; i < cs.w; i++ {
					x, y := cx*cs.w+i, cy*cs.h+j
					switch dots[y*cols*cs.w+x] {
					case dotLit:
						want[j] |= 0x80 >> i
					case dotTint:
						if (x+y)&1 == 0 {
							want[j] |= 0x80 >> i
						}
					}
				}
			}
			best, least := 0, 1<<30
			for n, g := range cs.pick {
				diff := 0
				for j := 0; j < cs.h; j++ {
					diff += bits.OnesCount8(g.rows[j] ^ want[j])
				}
				if diff < least {
					best, least = n, diff
				}
			}
			out[cy*cols+cx] = cs.pick[best]
		}
	}
	return out
}

// write puts words into cells.
func (cs *charset) write(cells []glyph, cols, col, row int, s string) {
	for n := 0; n < len(s) && col+n < cols; n++ {
		cells[row*cols+col+n] = glyph{code: s[n], rows: cs.letter[s[n]]}
	}
}

// image is the cells as a tube shows them.
func (cs *charset) image(cells []glyph, cols, rows int, lit, dark uint32) *image.RGBA {
	img := image.NewRGBA(image.Rect(0, 0, cols*cs.w, rows*cs.h))
	for n, g := range cells {
		for j := 0; j < cs.h; j++ {
			for i := 0; i < cs.w; i++ {
				v := dark
				if g.rows[j]&(0x80>>i) != 0 {
					v = lit
				}
				img.SetRGBA(n%cols*cs.w+i, n/cols*cs.h+j, rgba(v))
			}
		}
	}
	return img
}

// rom reads a character ROM from the file env names, or from one of the
// places under the home directory.
func rom(env string, places ...string) []byte {
	if name := os.Getenv(env); name != "" {
		places = []string{name}
	} else if home, err := os.UserHomeDir(); err == nil {
		for n := range places {
			places[n] = filepath.Join(home, places[n])
		}
	}
	for _, name := range places {
		if data, err := os.ReadFile(name); err == nil {
			return data
		}
	}
	return nil
}

// dotsOf is a canvas as lit, dark and tinted dots.
func dotsOf(c *Canvas) []uint8 {
	out := make([]uint8, len(c.Pix))
	for n, cl := range c.Pix {
		switch cl {
		case CGrassA, CGrassB:
			out[n] = dotTint
		case CFar, CFar2, CKerbA, CLine, CWing, CHelmet, CTyre, CBoardY, CBoardB, CBoardW, CPost, CLeaf, CTrunk, CLight, CCloud, CHudFg:
			out[n] = dotLit
		default:
			if cl >= CBody {
				out[n] = dotLit
			}
		}
	}
	return out
}

func init() {
	AddH19(rom("H19_FONT", ".local/share/fujinet-go-h89/roms/2716_444-29_h19font.u420"))
	AddOSI(rom("OSI_CHARROM", "Workspace/fujinet-go-osi-desktop/tools/roms/chgsup2.u41", ".local/share/fujinet-go-osi/roms/chgsup2.u41"))
}

// AddH19 makes the Heathkit H89's preset from the H19's character ROM
// (2716, part 444-29: 128 characters of 16 bytes). It reports whether
// those bytes would do.
func AddH19(data []byte) bool {
	if len(data) < 128*16 {
		return false
	}
	{
		cs := &charset{w: 8, h: 10}
		for code := 0; code < 128; code++ {
			copy(cs.letter[code][:10], data[code*16:code*16+10])
		}
		for code := 0; code <= 0x20; code++ { // the graphics, the blank, and each in reverse
			g := glyph{code: uint8(code), rows: cs.letter[code]}
			cs.pick = append(cs.pick, g)
			g.rev = true
			for j := 0; j < 10; j++ {
				g.rows[j] ^= 0xFF
			}
			cs.pick = append(cs.pick, g)
		}
		hv := road.NewView(640, 150, 288, 1.15, false)
		add(&Machine{
			Name: "h19", Title: "Heathkit H89 (CP/M and HDOS)", W: 640, H: 240, Aspect: 0.52, FPS: 8,
			Note: "The H19 terminal's own characters, eighty by twenty-four, sent down a serial line: the road is dark, the ground the checker character, " +
				"the edges the terminal's slopes and halves, some in reverse video. A row moves by inserting and deleting a character, so few bytes are sent. No hills.",
			Draw: func(st *State) *image.RGBA {
				c := NewCanvas(640, 240)
				sc := Build(hv, st, 239, 0)
				sc.Backdrop(c, BackOpts{Top: 20, Bands: 1, Hills: 26, Layers: 1, Flat: 70, Step: 8})
				sc.Road(c, RoadOpts{Kerb: 0.07, Dash: 0.04, Chequer: true})
				for _, d := range sc.Draws(SpriteOpts{Aspect: 0.52, Things: true, Far: 6400, Only: func(kind uint8) bool { return kind != 1 }}) {
					c.Put(d.Sp, d.X, d.Y)
				}
				cells := cs.fit(dotsOf(c), 80, 24)
				for n := 0; n < 160; n++ {
					cells[n] = glyph{code: ' '}
				}
				cs.write(cells, 80, 1, 0, fmt.Sprintf("LAP %d/%d", st.Lap, st.Laps))
				cs.write(cells, 80, 33, 0, "TIME "+Clock(st.Time, false))
				cs.write(cells, 80, 73, 0, fmt.Sprintf("%s/%d", Ordinal(st.Place), st.Of))
				cs.write(cells, 80, 1, 1, fmt.Sprintf("%3d KM/H", st.Speed))
				cs.write(cells, 80, 73, 1, fmt.Sprintf("GEAR %d", st.Gear))
				return cs.image(cells, 80, 24, 0xF0F0F0, 0x101010)
			},
		})
	}

	return true
}

// AddOSI makes the Challenger 1P's two presets from its character ROM
// (256 characters of 8 bytes). It reports whether those bytes would do.
func AddOSI(data []byte) bool {
	if len(data) < 2048 {
		return false
	}
	{
		cs := &charset{w: 8, h: 8}
		for code := 0; code < 256; code++ {
			copy(cs.letter[code][:8], data[code*8:code*8+8])
			if code == 0x20 || code >= 0x80 && code < 0xC0 {
				cs.pick = append(cs.pick, glyph{code: uint8(code), rows: cs.letter[code]})
			}
		}
		osi := func(name, title, note string, cols, rows, top, sky int, aspect float64) {
			n := (rows - top - sky) * 8
			v := road.NewView(cols*8, n, float64(cols*8)*0.45, 1.15, false)
			add(&Machine{
				Name: name, Title: title, W: cols * 8, H: rows * 8, Aspect: aspect, FPS: 12, Note: note,
				Draw: func(st *State) *image.RGBA {
					c := NewCanvas(cols*8, rows*8)
					sc := Build(v, st, rows*8-1, 0)
					sc.Backdrop(c, BackOpts{Top: top * 8, Bands: 1, Hills: sky * 3, Layers: 1, Flat: sky * 8, Step: 8})
					sc.Road(c, RoadOpts{Kerb: 0.08, Dash: 0.05, Chequer: true})
					for _, d := range sc.Draws(SpriteOpts{Aspect: aspect, Things: true, Far: 4800, Only: func(kind uint8) bool { return kind != 1 }}) {
						c.Put(d.Sp, d.X, d.Y)
					}
					cells := cs.fit(dotsOf(c), cols, rows)
					for n := 0; n < cols*top; n++ {
						cells[n] = glyph{code: ' '}
					}
					if cols >= 40 {
						cs.write(cells, cols, 0, 0, fmt.Sprintf("LAP %d/%d  %s  %s/%d  %3d KM/H  GEAR %d", st.Lap, st.Laps, Clock(st.Time, false), Ordinal(st.Place), st.Of, st.Speed, st.Gear))
					} else {
						cs.write(cells, cols, 0, 0, fmt.Sprintf("LAP %d/%d  %s", st.Lap, st.Laps, Clock(st.Time, false)))
						cs.write(cells, cols, 0, 1, fmt.Sprintf("%s/%d  %3d KM/H  G%d", Ordinal(st.Place), st.Of, st.Speed, st.Gear))
					}
					return cs.image(cells, cols, rows, 0xF0F0F0, 0x101010)
				},
			})
		}
		osi("osi", "Ohio Scientific Challenger 1P: 24 by 24", "The character ROM's fills, slopes and checkers, written straight into the screen's memory: the road is dark, the ground a checker, the edges the nearest character to the true edge. No hills.",
			24, 24, 2, 9, 4.0/3)
		osi("osi48", "Ohio Scientific Challenger 1P: 48 by 12", "The same on the wide screen, where a character is a third as wide as it is tall: finer across, coarser down.",
			48, 12, 1, 4, 1.0/3)
	}
	return true
}
