package look

import (
	"image"

	"fujif1/internal/font"
	"fujif1/internal/pal"
	"fujif1/internal/road"
)

// The machines with a bitmap and no help from the picture chip: the
// program draws the road, and redraws only the spans that changed.

// inksOf is a table of inks from what is given: a class not named is
// black, a livery not named the first.
func inksOf(named map[uint8]Ink, liveries [8]Ink) *Inks {
	var out Inks
	for cl, k := range named {
		out[cl] = k
	}
	for n, k := range liveries {
		out[int(CBody)+n] = k
	}
	return &out
}

// themed is a machine's inks on a circuit of theme th: its own, with what
// it changes for the desert and for dusk.
func themed(base *Inks, th *Theme, desert, dusk map[uint8]Ink) *Inks {
	out := *base
	change := map[string]map[uint8]Ink{"desert": desert, "dusk": dusk}[th.Name]
	for cl, k := range change {
		out[cl] = k
	}
	return &out
}

// pick is k colours of set for a theme: the nearest to each class in
// `order`, until there are k different ones.
func pick(th *Theme, set []uint32, k int, order []uint8) []uint32 {
	var out []uint32
	for _, cl := range order {
		v := set[pal.Nearest(set, th.RGB[cl])]
		have := false
		for _, old := range out {
			have = have || old == v
		}
		if !have && len(out) < k {
			out = append(out, v)
		}
	}
	return out
}

// Font7 is five dots by seven in a cell of seven by eight: the Apple II's
// own shape of letter.
var Font7 = &Font{7, 8, func(ch byte, row int) uint16 {
	if row >= 7 {
		return 0
	}
	return uint16(font.A5x7[upper(ch)-0x20][row]) << 1
}, 7}

func init() {
	// The PCjr and the Tandy 1000: sixteen colours, 160 across.
	jv := road.NewView(160, 100, 72, 1.15, true)
	jr := inksOf(map[uint8]Ink{
		CSky0: ink(9), CSky1: ink(9), CSky2: ink(11), CSky3: ink(11), CCloud: ink(15), CFar: ink(3), CFar2: ink(2), CSun: ink(14),
		CGrassA: ink(10), CGrassB: ink(2), CKerbA: ink(12), CKerbB: ink(15), CRoadA: ink(7), CRoadB: ink(7), CLine: ink(15),
		CTyre: ink(0), CDark: ink(8), CWing: ink(15), CHelmet: ink(15), CLight: ink(12), CShadow: ink(8), CPost: ink(8), CText: ink(0),
		CLeaf: ink(2), CLeaf2: ink(0), CTrunk: ink(6), CBoardY: ink(14), CBoardB: ink(9), CBoardW: ink(15),
		CHudBg: ink(0), CHudFg: ink(15), CHudHi: ink(14), CHudDim: ink(8),
	}, [8]Ink{ink(12), ink(9), ink(14), ink(10), ink(6), ink(15), ink(13), ink(11)})
	add(&Machine{
		Name: "pcjr", Title: "IBM PCjr and Tandy 1000", W: 160, H: 200, Aspect: 5.0 / 3, FPS: 20,
		Note: "160 by 200 in the machine's sixteen colours: few enough bytes that the whole road is drawn again every frame, bands and all, with the cars and signs over it.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(160, 200)
			sc := Build(jv, st, 199, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 4, Hills: 30, Layers: 2, Clouds: true, Flat: 100})
			sc.Road(c, RoadOpts{Bands: 2, Kerb: 0.11, Dash: 0.04, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 5.0 / 3, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font4, 1, true, 7)
			inks := themed(jr, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(14), CGrassB: ink(6), CFar: ink(6), CFar2: ink(4), CLeaf: ink(2)},
				map[uint8]Ink{CSky0: ink(1), CSky1: ink(1), CSky2: ink(5), CSky3: ink(12), CFar: ink(5), CFar2: ink(1), CGrassA: ink(2), CGrassB: ink(2), CCloud: ink(13)})
			return picture(c.Index(inks), 160, 200, pal.CGA[:], 1, 1)
		},
	})

	// CGA: four colours, of which one is the background's.
	cv := road.NewView(320, 100, 144, 1.15, true)
	cgaSet := []uint32{pal.CGA[1], pal.CGA[10], pal.CGA[12], pal.CGA[14]}
	cga := inksOf(map[uint8]Ink{
		CSky0: ink(0), CSky1: ink(0), CSky2: ink(0), CSky3: ink(0), CCloud: mix(3, 0), CFar: mix(1, 0), CFar2: mix(1, 0), CSun: ink(3),
		CGrassA: ink(1), CGrassB: mix(1, 3), CKerbA: ink(2), CKerbB: ink(3), CRoadA: mix(0, 3), CRoadB: mix(0, 3), CLine: ink(3),
		CTyre: ink(0), CDark: ink(0), CWing: ink(3), CHelmet: ink(3), CLight: ink(2), CShadow: ink(0), CPost: ink(3), CText: ink(0),
		CLeaf: mix(1, 0), CLeaf2: ink(0), CTrunk: mix(2, 0), CBoardY: ink(3), CBoardB: mix(1, 3), CBoardW: ink(3),
		CHudBg: ink(0), CHudFg: ink(3), CHudHi: ink(3), CHudDim: mix(0, 3),
	}, [8]Ink{ink(2), ink(0), ink(3), ink(1), mix(2, 3), mix(3, 1), mix(2, 0), mix(1, 0)})
	add(&Machine{
		Name: "cga", Title: "IBM PC: CGA", W: 320, H: 200, Aspect: 5.0 / 6, FPS: 20,
		Note: "Mode 4, the bright green-red-yellow palette on a blue background. Blue is the sky and the tyres; blue and yellow dots make the road's grey; " +
			"the kerbs are red and yellow. The whole road is drawn again every frame.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(320, 200)
			sc := Build(cv, st, 199, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 1, Hills: 30, Layers: 1, Clouds: true, Flat: 100})
			sc.Road(c, RoadOpts{Bands: 2, Kerb: 0.11, Dash: 0.035, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 5.0 / 6, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font8, 1, false, 9)
			inks := themed(cga, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(3), CGrassB: mix(3, 2), CFar: mix(2, 0), CFar2: mix(2, 0), CKerbB: ink(1), CLine: ink(1), CLeaf: ink(1)},
				map[uint8]Ink{CFar: mix(2, 0), CFar2: mix(2, 0), CCloud: mix(2, 0), CGrassB: mix(1, 0)})
			return picture(c.Index(inks), 320, 200, cgaSet, 1, 1)
		},
	})

	// The Apple II, double hi-res: sixteen colours, 140 across.
	dv := road.NewView(140, 96, 63, 1.15, false)
	a2 := pal.Apple2[:]
	add(&Machine{
		Name: "a2dhgr", Title: "Apple IIe and IIc: double hi-res", W: 560, H: 192, Aspect: 32.0 / 70, FPS: 10,
		Note: "140 by 192 in sixteen colours. At one megahertz only what changed is drawn: the spans where an edge of the road moved, the kerbs' stripes, the cars. " +
			"The ground is one green. No hills.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			inks := nearInks(th, a2)
			inks[CKerbA], inks[int(CBody)] = ink(1), ink(1)
			if th.Name == "day" {
				inks[CSky0], inks[CSky1], inks[CSky2], inks[CSky3] = ink(12), ink(12), ink(13), ink(13)
				inks[CFar], inks[CFar2], inks[CGrassA], inks[CRoadA] = ink(8), ink(4), ink(6), ink(5)
			}
			c := NewCanvas(140, 192)
			sc := Build(dv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 2, Hills: 14, Layers: 2, Clouds: true, Flat: 80})
			sc.Road(c, RoadOpts{Kerb: 0.11, Dash: 0.045, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 64.0 / 35, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			img := picture(c.Index(inks), 140, 192, a2, 4, 1)
			hud := NewCanvas(560, 16)
			hudWide(hud, st, Font7, 0, false, 8)
			return over(img, hud.Image(tint(Themes["day"], near(a2))))
		},
	})

	// The Apple II, hi-res: six colours, and a byte's seven dots are all
	// of one pair of them.
	hgr := []uint32{0x000000, 0xFFFFFF, pal.Apple2[6], pal.Apple2[9], pal.Apple2[3], pal.Apple2[12]}
	const hBlack, hWhite, hGreen, hViolet, hOrange, hBlue = 0, 1, 2, 3, 4, 5
	hi := inksOf(map[uint8]Ink{
		CSky0: ink(hBlue), CSky1: ink(hBlue), CSky2: ink(hBlue), CSky3: ink(hBlue), CCloud: ink(hWhite), CFar: ink(hWhite), CFar2: rows(hWhite, hBlue), CSun: ink(hOrange),
		CGrassA: ink(hGreen), CGrassB: ink(hGreen), CKerbA: ink(hViolet), CKerbB: ink(hWhite), CRoadA: ink(hBlack), CRoadB: ink(hBlack), CLine: ink(hWhite),
		CTyre: rows(hWhite, hBlack), CDark: ink(hBlack), CWing: ink(hWhite), CHelmet: ink(hWhite), CLight: ink(hOrange), CPost: ink(hWhite), CText: ink(hBlack),
		CLeaf: rows(hGreen, hBlack), CLeaf2: ink(hBlack), CTrunk: ink(hOrange), CBoardY: ink(hWhite), CBoardB: ink(hBlue), CBoardW: ink(hWhite),
		CHudBg: ink(hBlack), CHudFg: ink(hWhite), CHudHi: ink(hWhite), CHudDim: ink(hWhite),
	}, [8]Ink{ink(hOrange), ink(hBlue), rows(hWhite, hOrange), ink(hGreen), rows(hOrange, hBlack), ink(hWhite), ink(hViolet), rows(hBlue, hWhite)})
	add(&Machine{
		Name: "a2hgr", Title: "Apple II, II+ and up: hi-res", W: 280, H: 192, Aspect: 32.0 / 35, FPS: 12,
		Note: "Hi-res: black, white, green and violet, or orange and blue, a pair to each byte of seven dots. The road is black, the ground green, the kerbs violet and white, " +
			"so nothing by the road mixes the pairs; a car in orange or blue turns the green beside it for a byte. Only what changed is drawn. No hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(140, 192)
			sc := Build(dv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 1, Hills: 12, Layers: 1, Clouds: true, Flat: 80})
			sc.Road(c, RoadOpts{Kerb: 0.11, Dash: 0.045, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 64.0 / 35, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			idx := c.Index(themed(hi, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(hOrange), CGrassB: ink(hOrange), CKerbA: ink(hBlue), CLeaf: rows(hOrange, hBlack), int8u(CBody): ink(hBlue), int8u(CBody + 1): rows(hBlue, hWhite)},
				map[uint8]Ink{CSky0: rows(hBlue, hBlack), CSky1: rows(hBlue, hBlack), CSky2: ink(hBlue), CSky3: ink(hOrange), CFar: ink(hBlack), CCloud: ink(hOrange)}))
			dots := make([]uint8, 280*192)
			for y := 0; y < 192; y++ {
				for b := 0; b < 40; b++ {
					var count [2]int
					for x := 7 * b; x < 7*b+7; x++ {
						if v := idx[y*140+x/2]; v >= hGreen {
							count[(v-hGreen)/2]++
						}
					}
					minor := -1
					if count[0] > 0 && count[1] > 0 {
						minor = 1
						if count[0] < count[1] {
							minor = 0
						}
					}
					for x := 7 * b; x < 7*b+7; x++ {
						v := idx[y*140+x/2]
						if v >= hGreen && int(v-hGreen)/2 == minor {
							v = v + 2 - 4*uint8(minor)
						}
						dots[y*280+x] = v
					}
				}
			}
			img := picture(dots, 280, 192, hgr, 1, 1)
			hud := NewCanvas(280, 16)
			hudWide(hud, st, Font7, 0, false, 8)
			return over(img, hud.Image(tint(Themes["day"], near(hgr))))
		},
	})

	// The Color Computer 3: sixteen of the GIME's sixty-four.
	six := pal.Six2[:]
	add(&Machine{
		Name: "coco3", Title: "Tandy Color Computer 3", W: 320, H: 200, Aspect: 5.0 / 6, FPS: 20,
		Note: "320 by 200 in sixteen of the GIME's sixty-four colours, chosen for the circuit. The 6809 at 1.8 MHz fills the road's rows through the stack, so the whole road, bands and all, is drawn again every frame.",
		Draw: func(st *State) *image.RGBA {
			th := ThemeOf(st.Track.Theme)
			set := pick(th, six, 16, []uint8{CSky1, CSky3, CGrassA, CRoadA, CKerbA, CLine, CTyre, CFar, CFar2, CGrassB, CRoadB,
				CBody + 1, CBody + 2, CBody + 4, CBody + 6, CBody + 7, CDark, CTrunk})
			c := NewCanvas(320, 200)
			sc := Build(cv, st, 199, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 2, Hills: 30, Layers: 2, Clouds: true, Flat: 100})
			sc.Road(c, RoadOpts{Bands: 2, Road2: true, Kerb: 0.11, Line: 0.03, Dash: 0.035, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 5.0 / 6, Things: true, Shadow: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font8, 1, true, 9)
			return picture(c.Index(nearInks(th, set)), 320, 200, set, 1, 1)
		},
	})

	// The Color Computer 1 and 2: PMODE 3, green, yellow, blue and red.
	kv := road.NewView(128, 96, 58, 1.15, false)
	vdg := pal.VDG[:4]
	co := inksOf(map[uint8]Ink{
		CSky0: ink(2), CSky1: ink(2), CSky2: ink(2), CSky3: ink(2), CCloud: ink(1), CFar: mix(0, 2), CFar2: mix(0, 2), CSun: ink(1),
		CGrassA: ink(0), CGrassB: mix(0, 1), CKerbA: ink(3), CKerbB: ink(1), CRoadA: mix(2, 1), CRoadB: mix(2, 1), CLine: ink(1),
		CTyre: ink(2), CDark: ink(2), CWing: ink(1), CHelmet: ink(1), CLight: ink(3), CShadow: ink(2), CPost: ink(1), CText: ink(2),
		CLeaf: mix(0, 2), CLeaf2: ink(2), CTrunk: ink(3), CBoardY: ink(1), CBoardB: ink(2), CBoardW: ink(1),
		CHudBg: ink(2), CHudFg: ink(1), CHudHi: ink(1), CHudDim: ink(0),
	}, [8]Ink{ink(3), ink(2), ink(1), ink(0), mix(3, 1), mix(1, 0), mix(3, 2), mix(0, 2)})
	add(&Machine{
		Name: "coco2", Title: "TRS-80 Color Computer 1 and 2", W: 128, H: 192, Aspect: 2, FPS: 15,
		Note: "PMODE 3: green, yellow, blue and red, 128 across. Blue is the sky and the tyres, blue and yellow dots the road, red and yellow the kerbs. " +
			"Thirty-two bytes a line: the whole road is drawn again every frame. No hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(128, 192)
			sc := Build(kv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 0, Bands: 1, Hills: 14, Layers: 1, Clouds: true, Flat: 96})
			sc.Road(c, RoadOpts{Bands: 2, Kerb: 0.11, Dash: 0.05, Chequer: true})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 2, Things: true}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			hudWide(c, st, Font4, 1, false, 7)
			inks := themed(co, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(1), CGrassB: mix(1, 3), CFar: mix(3, 1), CFar2: mix(3, 1), CKerbB: ink(2), CLine: ink(0), CLeaf: ink(0)},
				map[uint8]Ink{CSky0: ink(2), CSky1: ink(2), CSky2: mix(2, 3), CSky3: mix(2, 3), CFar: mix(2, 3), CFar2: mix(2, 3), CCloud: ink(3)})
			return picture(c.Index(inks), 128, 192, vdg, 1, 1)
		},
	})

	// The ZX Spectrum: two colours to a cell of eight by eight.
	zv := road.NewView(256, 96, 115, 1.15, false)
	zxSet := pal.ZX[:]
	zx := inksOf(map[uint8]Ink{
		CSky0: ink(13), CSky1: ink(13), CSky2: ink(13), CSky3: ink(13), CCloud: ink(15), CFar: ink(12), CFar2: ink(12), CSun: ink(14),
		CGrassA: ink(12), CGrassB: ink(12), CKerbA: ink(10), CKerbB: ink(15), CRoadA: ink(8), CRoadB: ink(8), CLine: ink(15),
		CTyre: ink(9), CDark: ink(8), CWing: ink(15), CHelmet: ink(15), CLight: ink(10), CPost: ink(15), CText: ink(8),
		CLeaf: ink(12), CLeaf2: ink(8), CTrunk: ink(8), CBoardY: ink(14), CBoardB: ink(13), CBoardW: ink(15),
		CHudBg: ink(8), CHudFg: ink(15), CHudHi: ink(14), CHudDim: ink(15),
	}, [8]Ink{ink(10), ink(13), ink(14), ink(12), ink(14), ink(15), ink(11), ink(13)})
	add(&Machine{
		Name: "zx", Title: "ZX Spectrum, 48K and up", W: 256, H: 192, Aspect: 1, FPS: 12,
		Note: "Two colours to each cell of eight by eight, so the road is black, the ground green, and a kerb reaches out to the cell's edge: no cell by the road holds three. " +
			"A car takes its cells' ink, as the Spectrum's do. Only what changed is drawn. No hills, and the ground is one green.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(256, 192)
			sc := Build(zv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 1, Hills: 20, Layers: 1, Clouds: true, Flat: 80, Step: 2})
			sc.Road(c, RoadOpts{Kerb: 0.11, KerbMin: 3, Dash: 0.04, Chequer: true, Cell: 8})
			for _, d := range sc.Draws(SpriteOpts{Aspect: 1, Things: true, Far: 9000}) {
				c.Put(d.Sp, d.X, d.Y)
			}
			c.Rect(0, 0, 256, 16, CHudBg)
			hudWide(c, st, Font8, 0, false, 8)
			idx := c.Index(themed(zx, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(14), CGrassB: ink(14), CFar: ink(10), CFar2: ink(10), CLeaf: ink(12), int8u(CBody + 2): ink(12)},
				map[uint8]Ink{CSky0: ink(9), CSky1: ink(9), CSky2: ink(9), CSky3: ink(9), CFar: ink(11), CFar2: ink(11), CCloud: ink(11), CSun: ink(14)}))
			clash(idx, 256, 0, 192, 8, 8, zxSet, func(a, b uint8) bool { return a>>3 == b>>3 || a&7 == 0 || b&7 == 0 })
			return picture(idx, 256, 192, zxSet, 1, 1)
		},
	})

	// The TMS9918A: the Adam, the ColecoVision, MSX.
	tmsSet := pal.TMS[:]
	tms := inksOf(map[uint8]Ink{
		CSky0: ink(5), CSky1: ink(5), CSky2: ink(7), CSky3: ink(7), CCloud: ink(15), CFar: ink(4), CFar2: ink(12), CSun: ink(11),
		CGrassA: ink(2), CGrassB: ink(12), CKerbA: ink(8), CKerbB: ink(15), CRoadA: ink(14), CRoadB: ink(14), CLine: ink(15),
		CTyre: ink(1), CDark: ink(1), CWing: ink(15), CHelmet: ink(15), CLight: ink(8), CPost: ink(15), CText: ink(1),
		CLeaf: ink(12), CLeaf2: ink(1), CTrunk: ink(6), CBoardY: ink(11), CBoardB: ink(5), CBoardW: ink(15),
		CHudBg: ink(1), CHudFg: ink(15), CHudHi: ink(11), CHudDim: ink(14),
	}, [8]Ink{ink(6), ink(4), ink(10), ink(3), ink(9), ink(15), ink(13), ink(7)})
	add(&Machine{
		Name: "tms", Title: "Coleco Adam, ColecoVision and MSX", W: 256, H: 192, Aspect: 8.0 / 7, FPS: 15,
		Note: "The TMS9918A's bitmap: two colours to each eight dots of a line, so a kerb reaches out to its byte's edge. " +
			"Cars are sprites, one colour each and four to a line: the player's own is three laid over each other, magnified; another car is a livery and black. Signs are drawn in the bitmap. No hills.",
		Draw: func(st *State) *image.RGBA {
			c := NewCanvas(256, 192)
			sc := Build(zv, st, 191, 0)
			sc.Backdrop(c, BackOpts{Top: 16, Bands: 2, Hills: 20, Layers: 2, Clouds: true, Flat: 80, Step: 2})
			sc.Road(c, RoadOpts{Bands: 2, Kerb: 0.11, KerbMin: 2, Dash: 0.04, Chequer: true, Cell: 8})
			draws := sc.Draws(SpriteOpts{Aspect: 8.0 / 7, Things: true, Far: 6400, Keep: 2, KeepMe: 3, KeepT: 2, Sizes: []int{40, 20, 16, 12, 8, 6, 4}})
			for _, d := range draws {
				if d.Kind == DThing {
					c.Put(d.Sp, d.X, d.Y)
				}
			}
			c.Rect(0, 0, 256, 16, CHudBg)
			hudWide(c, st, Font8, 0, false, 8)
			inks := themed(tms, ThemeOf(st.Track.Theme),
				map[uint8]Ink{CGrassA: ink(11), CGrassB: ink(10), CFar: ink(9), CFar2: ink(6), CLeaf: ink(2)},
				map[uint8]Ink{CSky0: ink(4), CSky1: ink(4), CSky2: ink(13), CSky3: ink(9), CFar: ink(13), CFar2: ink(1), CCloud: ink(9), CGrassA: ink(12), CGrassB: ink(12)})
			idx := c.Index(inks)
			clash(idx, 256, 0, 192, 8, 1, tmsSet, nil)
			var cars []Draw
			for _, d := range draws {
				if d.Kind != DThing {
					if d.Sp.W > 20 {
						d.Sp = d.Sp.Coarse(2)
					}
					cars = append(cars, d)
				}
			}
			lineLimit(cars, 192, 4, func(d *Draw) int { return d.Sp.classes() })
			for _, d := range cars {
				putIdx(idx, 256, 192, d.Sp, d.X, d.Y, inks)
			}
			return picture(idx, 256, 192, tmsSet, 1, 1)
		},
	})
}
