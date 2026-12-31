package look

import (
	"fmt"
	"image"

	"fujif1/internal/pal"
	"fujif1/internal/road"
)

// The consoles with little to draw with: a few colours a line, a pixel at
// a time, cards, blocks, one bit.

func init() {
	// The Bally Astrocade: four colours a line, the line's own.
	av := road.NewView(160, 56, 72, 1.15, false)
	astro := pal.Astro[:]
	add(&Machine{
		Name: "astro", Title: "Bally Astrocade", W: 160, H: 86, Aspect: 0.85, FPS: 15,
		Note: "160 by 86 of the 4K that is all its memory. Four colours a line, set by line interrupts: the ground, the road, white, and a fourth that is the kerbs' red " +
			"or, on a car's lines, that car's livery. No sprites: cars are drawn in white and the livery. No hills.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			c := NewCanvas(160, 86)
			sc := Build(av, st, 85, 0)
			sc.Backdrop(c, BackOpts{Top: 12, Bands: 4, Hills: 8, Layers: 2, Clouds: true, Flat: 18})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Dash: 0.04, Chequer: true})
			car := func(cl uint8) uint8 {
				switch cl {
				case CWing, CHelmet:
					return CLine
				case CTyre, CDark, CLight:
					return CHudDim // the livery, when we know which
				}
				return cl
			}
			for _, d := range sc.Draws(SpriteOpts{Aspect: 0.85, Things: true, Only: func(kind uint8) bool { return kind <= 2 || kind == 5 }}) {
				sp := d.Sp
				if d.Kind != DThing {
					livery := CBody
					for _, cl := range sp.Pix {
						if cl >= CBody {
							livery = cl
						}
					}
					sp = sp.Map(func(cl uint8) uint8 {
						if cl = car(cl); cl == CHudDim {
							return livery
						}
						return cl
					})
				}
				c.Put(sp, d.X, d.Y)
			}
			// a line's four: what it has most need of, the rest as near as they go
			for y := 12; y < 86; y++ {
				row := c.Pix[y*160 : y*160+160]
				allowed := []uint8{CLine}
				var fourth uint8
				for _, cl := range row {
					switch {
					case cl >= CSky0 && cl <= CSky3, cl >= CGrassA && cl <= CGrassB, cl >= CRoadA && cl <= CRoadB:
						seen := false
						for _, have := range allowed {
							seen = seen || have == cl
						}
						if !seen {
							allowed = append(allowed, cl)
						}
					case cl >= CBody && fourth < CBody:
						fourth = cl
					}
				}
				if y <= sc.Base-sc.Top {
					allowed = []uint8{row[0], CFar, CFar2, CCloud}
				} else if fourth == 0 {
					fourth = CKerbA
				}
				if fourth != 0 {
					allowed = append(allowed, fourth)
				}
				for x, cl := range row {
					if cl >= CBody || cl == CKerbA || cl == CLight {
						if fourth != 0 {
							row[x] = fourth
							continue
						}
					}
					best := allowed[0]
					for _, have := range allowed {
						if pal.Diff(th.RGB[cl], th.RGB[have]) < pal.Diff(th.RGB[cl], th.RGB[best]) {
							best = have
						}
					}
					row[x] = best
				}
			}
			c.Rect(0, 0, 160, 12, CHudBg)
			hudWide(c, st, Font4, 0, false, 6)
			return c.Image(tint(th, near(astro)))
		},
	})

	// The Fairchild Channel F: a row's ground, and red, green and blue.
	fv := road.NewView(102, 34, 46, 1.15, false)
	add(&Machine{
		Name: "chf", Title: "Fairchild Channel F", W: 102, H: 58, Aspect: 0.76, FPS: 8,
		Note: "102 by 58, a pixel written at a time, so only the pixels where an edge moved are written. A row's ground is its palette's: pale blue for the sky, grey for the road's rows. " +
			"On it there is green (the ground beside the road), red (the kerbs) and blue. No sprites, no hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(102, 58)
			sc := Build(fv, st, 57, 0)
			sc.Backdrop(c, BackOpts{Top: 12, Bands: 1, Hills: 6, Layers: 1, Flat: 12})
			sc.Road(c, RoadOpts{Kerb: 0.12, Chequer: false})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 0.76, Things: true, Only: func(kind uint8) bool { return kind == 2 || kind == 5 }}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			c.Rect(0, 0, 102, 12, CHudBg)
			hudNarrow(c, st, Font3, 1, 0, 25, 6, CHudFg, CHudFg)
			img := image.NewRGBA(image.Rect(0, 0, 102, 58))
			for y := 0; y < 58; y++ {
				zone := 2
				if y < 12 {
					zone = 0
				} else if y <= sc.Base-sc.Top {
					zone = 1
				}
				for x := 0; x < 102; x++ {
					v := 0 // the row's own
					switch cl := c.Pix[y*102+x]; {
					case zone == 0:
						if cl == CHudFg {
							v = 1
						}
					case cl == CGrassA, cl == CGrassB, cl == CFar, cl == CFar2, cl == CLeaf, cl == int8u(CBody+3), cl == int8u(CBody+2), cl == int8u(CBody+7):
						v = 3
					case cl == CKerbA, cl == CLight, cl == int8u(CBody), cl == int8u(CBody+4), cl == int8u(CBody+6):
						v = 2
					case cl == CTyre, cl == CDark, cl == CWing, cl == CPost, cl == CText, cl == CLine, cl == CHelmet, cl >= CBody:
						v = 1
					}
					img.SetRGBA(x, y, rgba(pal.ChF[zone][v]))
				}
			}
			return img
		},
	})

	// The Intellivision: cards of two colours, and eight things that move.
	iv := road.NewView(160, 64, 72, 1.15, false)
	intv := pal.Intv[:]
	in := inksOf(map[uint8]Ink{
		CSky0: ink(9), CSky1: ink(9), CSky2: ink(9), CSky3: ink(9), CCloud: ink(7), CFar: ink(4), CFar2: ink(4), CSun: ink(6),
		CGrassA: ink(5), CGrassB: ink(5), CKerbA: ink(2), CKerbB: ink(7), CRoadA: ink(8), CRoadB: ink(8), CLine: ink(7),
		CTyre: ink(0), CDark: ink(0), CWing: ink(7), CHelmet: ink(7), CLight: ink(2), CPost: ink(7), CText: ink(0),
		CLeaf: ink(4), CLeaf2: ink(0), CTrunk: ink(0), CBoardY: ink(6), CBoardB: ink(1), CBoardW: ink(7),
		CHudBg: ink(0), CHudFg: ink(7), CHudHi: ink(6), CHudDim: ink(8),
	}, [8]Ink{ink(2), ink(1), ink(6), ink(14), ink(10), ink(7), ink(13), ink(15)})
	add(&Machine{
		Name: "intv", Title: "Intellivision", W: 160, H: 96, Aspect: 0.86, FPS: 20,
		Note: "Twenty cards by twelve, each one colour on another. The road's edges are cards redrawn in GRAM as they move, a kerb reaching out to its card's edge. " +
			"Cars are the eight moving objects, which the chip can double in size: the player's own takes four, two colours of two halves. No hills, and the ground is one green.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(160, 96)
			sc := Build(iv, st, 95, 0)
			sc.Backdrop(c, BackOpts{Top: 8, Bands: 1, Hills: 10, Layers: 1, Clouds: true, Flat: 24, Step: 8})
			sc.Road(c, RoadOpts{Kerb: 0.11, KerbMin: 2, Dash: 0.05, Chequer: true, Cell: 8})
			draws := sc.Draws(SpriteOpts{Aspect: 0.86, Things: true, Far: 4800, Keep: 2, KeepT: 2, XStep: 2, Sizes: []int{32, 16, 12, 8, 4}})
			for _, d := range draws {
				if d.Kind == DThing {
					c.Put(d.Sp, d.X, d.Y)
				}
			}
			c.Rect(0, 0, 160, 8, CHudBg)
			c.Text(Font8, 0, 0, fmt.Sprintf("%d/%d %s P%d %3d G%d", st.Lap, st.Laps, Clock(st.Time, true), st.Place, st.Speed, st.Gear), CHudFg, CNone, 1, 1)
			in := themed(in, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(3), CGrassB: ink(3), CFar: ink(2), CFar2: ink(2), CLeaf: ink(5)},
				map[uint8]Ink{CSky0: ink(13), CSky1: ink(13), CSky2: ink(13), CSky3: ink(13), CFar: ink(1), CFar2: ink(1), CGrassA: ink(4), CGrassB: ink(4), CLeaf: ink(0)})
			idx := c.Index(in)
			clash(idx, 160, 8, 96, 8, 8, intv, func(a, b uint8) bool { return a < 8 || b < 8 })
			left := 8 // objects
			for n := len(draws) - 1; n >= 0; n-- {
				d := draws[n]
				if d.Kind == DThing {
					continue
				}
				need := (d.Sp.W + 15) / 16 * d.Sp.classes()
				if need > left {
					d.Sp = d.Sp.Keep(ThemeOf(st.Track.Theme), 1)
					need = (d.Sp.W + 15) / 16
				}
				if need > left {
					continue
				}
				left -= need
				putIdx(idx, 160, 96, d.Sp, d.X, d.Y, in)
			}
			return picture(idx, 160, 96, intv, 1, 1)
		},
	})

	// The RCA Studio II: one bit, and wide dots.
	sv := road.NewView(64, 56, 29, 1.15, false)
	add(&Machine{
		Name: "studio2", Title: "RCA Studio II", W: 64, H: 120, Aspect: 210.0 / 64, FPS: 10,
		Note: "Sixty-four dots across in one bit, drawn by the FujiNet cartridge from what the client tells it. The sky is lit and the road dark; the ground is a tint of dots, the kerbs are lit and dark by turns. No hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(64, 120)
			sc := Build(sv, st, 95, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 1, Hills: 9, Layers: 1, Clouds: false, Flat: 40})
			sc.Road(c, RoadOpts{Kerb: 0.12, Dash: 0.06, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 210.0 / 64, Things: true, Only: func(kind uint8) bool { return kind != 1 && kind != 3 }}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			c.Rect(0, 96, 64, 120, CHudBg)
			hudNarrow(c, st, Font3, 0, 98, 16, 6, CHudFg, CHudFg)
			c.Text(Font3, 0, 110, fmt.Sprintf("%3d KM/H", st.Speed), CHudFg, CNone, 1, 1)
			img := image.NewRGBA(image.Rect(0, 0, 64, 120))
			for y := 0; y < 120; y++ {
				for x := 0; x < 64; x++ {
					lit := false
					switch cl := c.Pix[y*64+x]; cl {
					case CSky0, CSky1, CSky2, CSky3, CCloud, CKerbB, CLine, CWing, CHelmet, CHudFg, CBoardW, CBoardY, CPost, CTyre:
						lit = true
					case CGrassA, CGrassB:
						lit = (x+y)&1 == 0 && y&1 == 0
					case CFar, CFar2:
						lit = (x+y)&1 == 0
					default:
						lit = cl >= CBody
					}
					v := uint32(0x101010)
					if lit {
						v = 0xF0F0F0
					}
					img.SetRGBA(x, y, rgba(v))
				}
			}
			return img
		},
	})

	// The Arcadia 2001: blocks, one ink to a cell on one of two grounds.
	rv := road.NewView(48, 28, 22, 1.15, false)
	add(&Machine{
		Name: "arcadia", Title: "Emerson Arcadia 2001", W: 128, H: 208, Aspect: 13.0 / 6, FPS: 15,
		Note: "No bitmap: sixteen cells by twenty-four of three blocks by two, each cell one ink (black or yellow) on one ground (green or cyan). " +
			"The road is black blocks on green, with yellow marks beside it where a cell has no road in it. Cars are the four sprites, one colour each. No hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(48, 48)
			sc := Build(rv, st, 47, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 1, Hills: 4, Layers: 1, Flat: 20})
			sc.Road(c, RoadOpts{Kerb: 0.2, KerbMin: 1})
			img := image.NewRGBA(image.Rect(0, 0, 128, 208))
			tints := pal.Arcadia
			for cy := 0; cy < 24; cy++ {
				for cx := 0; cx < 16; cx++ {
					green, black, yellow := 0, 0, 0
					for j := 0; j < 2; j++ {
						for i := 0; i < 3; i++ {
							switch c.Pix[(cy*2+j)*48+cx*3+i] {
							case CGrassA, CGrassB, CFar, CFar2, CKerbB:
								green++
							case CRoadA, CRoadB:
								black++
							case CKerbA:
								yellow++
							}
						}
					}
					ground := tints[2]
					if green+black+yellow >= 3 {
						ground = tints[3]
					}
					for j := 0; j < 2; j++ {
						for i := 0; i < 3; i++ {
							v := ground
							switch cl := c.Pix[(cy*2+j)*48+cx*3+i]; {
							case black > 0 && (cl == CRoadA || cl == CRoadB):
								v = tints[7]
							case black == 0 && cl == CKerbA:
								v = tints[1]
							}
							x0 := cx*8 + []int{0, 3, 6}[i]
							for y := (cy*2 + j) * 4; y < (cy*2+j)*4+4; y++ {
								for x := x0; x < cx*8+[]int{3, 6, 8}[i]; x++ {
									img.SetRGBA(x, y, rgba(v))
								}
							}
						}
					}
				}
			}
			// the four sprites: the nearest cars, eight dots or sixteen
			draws := sc.Draws(SpriteOpts{Aspect: 1, Keep: 1, Min: 1})
			left := 4
			for n := len(draws) - 1; n >= 0 && left > 0; n-- {
				d := draws[n]
				size := 8
				if d.Sp.W >= 5 {
					size = 16
				}
				sp := &Sprite{8, 7, make([]uint8, 56)}
				for j, bits := range miniCar {
					for i := 0; i < 8; i++ {
						if bits&(0x80>>i) != 0 {
							sp.Pix[j*8+i] = CBody
						}
					}
				}
				sp = sp.Stretch(size/8, size/8*2)
				livery := uint32(0xFF0000)
				if d.Kind == DCar {
					livery = []uint32{tints[5], tints[6], tints[1], tints[0], tints[4], tints[0], tints[4], tints[2]}[st.Cars[d.Car].Livery]
				}
				cx, foot := (d.X+d.Sp.W/2)*8/3, (d.Y+d.Sp.H)*4
				for j := 0; j < sp.H; j++ {
					for i := 0; i < sp.W; i++ {
						if x, y := cx-sp.W/2+i, foot-sp.H+j; sp.Pix[j*sp.W+i] != CNone && x >= 0 && x < 128 && y >= 0 && y < 192 {
							img.SetRGBA(x, y, rgba(livery))
						}
					}
				}
				left--
			}
			hud := NewCanvas(128, 16)
			hud.Rect(0, 0, 128, 16, CBoardB)
			hudNarrow(hud, st, Font8, 0, 0, 16, 8, CHudFg, CHudFg)
			top := hud.Image(tint(Themes["day"], func(v uint32) uint32 { return v }))
			for y := 0; y < 16; y++ {
				for x := 0; x < 128; x++ {
					img.SetRGBA(x, 192+y, top.RGBAAt(x, y))
				}
			}
			return img
		},
	})
}

func int8u(v uint8) uint8 { return v }
